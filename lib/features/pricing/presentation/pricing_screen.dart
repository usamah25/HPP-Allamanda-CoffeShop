import 'package:allamanda_hpp/core/errors/app_failure.dart';
import 'package:allamanda_hpp/core/formatters/currency_formatter.dart';
import 'package:allamanda_hpp/core/formatters/indonesian_number_parser.dart';
import 'package:allamanda_hpp/core/period/period_provider.dart';
import 'package:allamanda_hpp/core/router/app_router.dart';
import 'package:allamanda_hpp/core/theme/app_colors.dart';
import 'package:allamanda_hpp/core/widgets/accent_title.dart';
import 'package:allamanda_hpp/core/widgets/app_buttons.dart';
import 'package:allamanda_hpp/core/widgets/bracket_card.dart';
import 'package:allamanda_hpp/core/widgets/editorial_primitives.dart';
import 'package:allamanda_hpp/core/widgets/editorial_selector.dart';
import 'package:allamanda_hpp/core/widgets/stat_ring.dart';
import 'package:allamanda_hpp/core/widgets/state_views.dart';
import 'package:allamanda_hpp/core/widgets/status_badge.dart';
import 'package:allamanda_hpp/features/auth/domain/auth_models.dart';
import 'package:allamanda_hpp/features/auth/presentation/auth_providers.dart';
import 'package:allamanda_hpp/features/calculation/domain/calculation_models.dart';
import 'package:allamanda_hpp/features/calculation/presentation/calculation_providers.dart';
import 'package:allamanda_hpp/features/history/domain/calculation_history_models.dart';
import 'package:allamanda_hpp/features/history/presentation/history_providers.dart';
import 'package:allamanda_hpp/features/pricing/domain/pricing_math.dart';
import 'package:allamanda_hpp/features/pricing/domain/pricing_models.dart';
import 'package:allamanda_hpp/features/products/domain/product_models.dart';
import 'package:allamanda_hpp/features/products/presentation/product_providers.dart';
import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

/// Selling Price Recommendation screen (`US-601`).
///
/// Uses pure-Decimal [PricingMath] for zero-latency interactive slider preview matching
/// `public.price_suggest` (`docs/02-CALCULATION-SPEC.md` §2 & §4). Rounding step follows
/// `workspaces.rounding_step` (editable only by `owner`, read-only for `admin` per RLS).
class PricingScreen extends ConsumerStatefulWidget {
  const PricingScreen({super.key, this.initialProductId});

  final String? initialProductId;

  @override
  ConsumerState<PricingScreen> createState() => _PricingScreenState();
}

class _PricingScreenState extends ConsumerState<PricingScreen> {
  String? _selectedProductId;
  PricingMethod _method = PricingMethod.markup;
  final TextEditingController _percentController = TextEditingController(
    text: '50',
  );
  bool _isUpdatingStep = false;
  AppFailure? _stepError;
  bool _isSaving = false;
  AppFailure? _saveError;
  String? _lastSavedCalculationId;

  @override
  void dispose() {
    _percentController.dispose();
    super.dispose();
  }

  void _setMethod(PricingMethod next) {
    if (next == _method) return;
    setState(() {
      _method = next;
      _saveError = null;
      _lastSavedCalculationId = null;
    });
  }

  void _setPercentFromSlider(double rawSliderValue) {
    final roundedInt = rawSliderValue.round();
    final formatted = roundedInt.toString();
    if (_percentController.text != formatted) {
      _percentController.value = TextEditingValue(
        text: formatted,
        selection: TextSelection.collapsed(offset: formatted.length),
      );
    }
    setState(() {
      _saveError = null;
      _lastSavedCalculationId = null;
    });
  }

  Future<void> _saveToHistory({
    required Product product,
    required DateTime period,
    required PriceSuggestion suggestion,
  }) async {
    if (_isSaving) return;

    // P6-06: detect identical outcome against latest saved revision in same period.
    final existing = ref.read(periodCalculationsProvider).asData?.value ??
        const <CalculationRecord>[];
    final sameProduct = existing
        .where((r) => r.productId == product.id)
        .toList(growable: false);
    if (sameProduct.isNotEmpty) {
      final latest = sameProduct.first;
      if (latest.matchesOutcome(
        unitCost: suggestion.unitCost,
        method: suggestion.method,
        percent: suggestion.percent,
        suggestedPrice: suggestion.suggestedPrice,
      )) {
        final confirmed = await showDialog<bool>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            key: const Key('pricing_duplicate_dialog'),
            title: const Text('Simpan revisi identik?'),
            content: Text(
              'Hasil HPP (${_rp(suggestion.unitCost)}) dan harga jual '
              '(${_rp(suggestion.suggestedPrice)}) untuk ${product.name} pada '
              '${formatPeriodIndonesian(period)} sama persis dengan riwayat terakhir.\n\n'
              'Riwayat lama tetap terkunci permanen dan baris revisi baru akan ditambahkan.',
            ),
            actions: [
              TextButton(
                key: const Key('pricing_duplicate_cancel'),
                onPressed: () => Navigator.of(dialogContext).pop(false),
                child: const Text('Batal'),
              ),
              TextButton(
                key: const Key('pricing_duplicate_confirm'),
                onPressed: () => Navigator.of(dialogContext).pop(true),
                child: const Text('Tetap Simpan'),
              ),
            ],
          ),
        );
        if (confirmed != true) return;
      }
    }

    setState(() {
      _isSaving = true;
      _saveError = null;
      _lastSavedCalculationId = null;
    });

    try {
      final newId = await ref
          .read(calculationHistoryRepositoryProvider)
          .saveCalculation(
            productId: product.id,
            period: period,
            method: suggestion.method,
            percent: suggestion.percent,
          );
      ref.invalidate(periodCalculationsProvider);
      ref.invalidate(allCalculationsProvider);
      if (!mounted) return;
      setState(() => _lastSavedCalculationId = newId);
    } catch (error) {
      if (!mounted) return;
      setState(() => _saveError = AppErrorMapper.map(error));
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  Future<void> _updateWorkspaceRoundingStep(
    Workspace workspace,
    int nextStep,
  ) async {
    if (workspace.roundingStep == nextStep || _isUpdatingStep) return;
    setState(() {
      _isUpdatingStep = true;
      _stepError = null;
    });
    try {
      await ref.read(myWorkspacesProvider.notifier).updateRoundingStep(
            workspaceId: workspace.id,
            roundingStep: nextStep,
          );
    } catch (error) {
      if (!mounted) return;
      setState(() => _stepError = AppErrorMapper.map(error));
    } finally {
      if (mounted) {
        setState(() => _isUpdatingStep = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final productsAsync = ref.watch(productsProvider);
    final period = ref.watch(selectedPeriodProvider);
    final workspace = ref.watch(activeWorkspaceProvider);
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        leading: const EditorialBackButton(),
        title: const Text('Harga Jual'),
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(1),
          child: Divider(height: 1),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
        children: [
          const AccentTitle(prefix: 'Rekomendasi ', accentWord: 'Harga'),
          const SizedBox(height: 4),
          Text(
            'Simulasikan harga jual berdasarkan Markup atau Target Profit Margin. '
            'Pembulatan mengikuti pengaturan workspace.',
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: 14),
          const PeriodSelectorBar(),
          const SizedBox(height: 14),
          productsAsync.when(
            loading: () => const AppLoadingView(message: 'Memuat daftar menu...'),
            error: (error, _) {
              final failure = AppErrorMapper.map(error);
              return AppErrorView(
                message: failure.message,
                actionHint: failure.actionHint,
                onRetry: () => ref.read(productsProvider.notifier).reload(),
              );
            },
            data: (products) {
              final active =
                  products.where((p) => p.isActive).toList(growable: false);
              if (active.isEmpty) {
                return AppEmptyView(
                  icon: Icons.coffee_outlined,
                  title: 'Belum ada menu aktif',
                  description:
                      'Tambahkan menu dan resepnya terlebih dahulu sebelum menentukan harga jual.',
                  actionLabel: 'Ke Tab Resep',
                  onAction: () => context.go(AppRoutes.resep),
                );
              }
              final wanted = _selectedProductId ?? widget.initialProductId;
              final product = active.firstWhere(
                (p) => p.id == wanted,
                orElse: () => active.first,
              );
              return _PricingBody(
                products: active,
                product: product,
                period: period,
                workspace: workspace,
                method: _method,
                percentController: _percentController,
                isUpdatingStep: _isUpdatingStep,
                stepError: _stepError,
                isSaving: _isSaving,
                saveError: _saveError,
                lastSavedCalculationId: _lastSavedCalculationId,
                onProductChanged: (id) => setState(() {
                  _selectedProductId = id;
                  _saveError = null;
                  _lastSavedCalculationId = null;
                }),
                onMethodChanged: _setMethod,
                onPercentChanged: (_) => setState(() {
                  _saveError = null;
                  _lastSavedCalculationId = null;
                }),
                onSliderChanged: _setPercentFromSlider,
                onStepSelected: (step) {
                  if (workspace != null) {
                    _updateWorkspaceRoundingStep(workspace, step);
                  }
                },
                onSavePressed: (suggestion) => _saveToHistory(
                  product: product,
                  period: period,
                  suggestion: suggestion,
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

class _PricingBody extends ConsumerWidget {
  const _PricingBody({
    required this.products,
    required this.product,
    required this.period,
    required this.workspace,
    required this.method,
    required this.percentController,
    required this.isUpdatingStep,
    required this.stepError,
    required this.isSaving,
    required this.saveError,
    required this.lastSavedCalculationId,
    required this.onProductChanged,
    required this.onMethodChanged,
    required this.onPercentChanged,
    required this.onSliderChanged,
    required this.onStepSelected,
    required this.onSavePressed,
  });

  final List<Product> products;
  final Product product;
  final DateTime period;
  final Workspace? workspace;
  final PricingMethod method;
  final TextEditingController percentController;
  final bool isUpdatingStep;
  final AppFailure? stepError;
  final bool isSaving;
  final AppFailure? saveError;
  final String? lastSavedCalculationId;
  final ValueChanged<String> onProductChanged;
  final ValueChanged<PricingMethod> onMethodChanged;
  final ValueChanged<String> onPercentChanged;
  final ValueChanged<double> onSliderChanged;
  final ValueChanged<int> onStepSelected;
  final ValueChanged<PriceSuggestion> onSavePressed;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Keep period history warm so duplicate-outcome detection (P6-06) has current rows.
    ref.watch(periodCalculationsProvider);
    final hppAsync = ref.watch(
      hppCalculationProvider((productId: product.id, period: period)),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        EditorialSelectorField<String>(
          key: const Key('pricing_product_selector'),
          value: product.id,
          labelText: 'Menu',
          sheetTitle: 'Pilih Menu untuk Harga Jual',
          searchHint: 'Cari menu...',
          leadingIcon: Icons.sell_outlined,
          options: [
            for (final p in products)
              EditorialOption<String>(
                value: p.id,
                label: p.name,
                subtitle: 'Hasil: ${p.yieldDisplay}',
                badge: (p.category?.trim().isNotEmpty ?? false)
                    ? p.category!.trim()
                    : null,
              ),
          ],
          onChanged: (value) {
            if (value != null) onProductChanged(value);
          },
        ),
        const SizedBox(height: 16),
        hppAsync.when(
          loading: () =>
              const AppLoadingView(message: 'Mengambil HPP dari server...'),
          error: (error, _) {
            final failure = AppErrorMapper.map(error);
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                InlineErrorBanner(
                  key: const Key('pricing_hpp_error_banner'),
                  message: failure.message,
                  actionHint: failure.actionHint,
                ),
                const SizedBox(height: 12),
                SecondaryButton(
                  label: 'Kembali ke Hitung HPP',
                  onPressed: () =>
                      context.push(AppRoutes.hppCalculation(productId: product.id)),
                ),
              ],
            );
          },
          data: (hpp) => _PricingCalculatorView(
            hpp: hpp,
            product: product,
            workspace: workspace,
            method: method,
            percentController: percentController,
            isUpdatingStep: isUpdatingStep,
            stepError: stepError,
            isSaving: isSaving,
            saveError: saveError,
            lastSavedCalculationId: lastSavedCalculationId,
            onMethodChanged: onMethodChanged,
            onPercentChanged: onPercentChanged,
            onSliderChanged: onSliderChanged,
            onStepSelected: onStepSelected,
            onSavePressed: onSavePressed,
          ),
        ),
      ],
    );
  }
}

String _rp(Decimal v) => CurrencyFormatter.formatRupiah(v);

String _pct(Decimal v, {int digits = 1}) =>
    '${CurrencyFormatter.formatDecimal(v, maxFractionDigits: digits)}%';

String _describePricingFormula(PriceSuggestion s) {
  final hppStr = _rp(s.unitCost);
  final rawStr = CurrencyFormatter.formatRupiah(
    s.rawPrice,
    decimalDigits: s.rawPrice.isInteger ? 0 : 2,
  );
  final pctStr = CurrencyFormatter.formatDecimal(s.percent, maxFractionDigits: 2);
  final base = s.method == PricingMethod.markup
      ? '$hppStr × (100% + $pctStr%) = $rawStr'
      : '$hppStr ÷ (100% − $pctStr%) = $rawStr';
  if (s.roundingStep > 1 || s.suggestedPrice != s.rawPrice) {
    final stepStr = CurrencyFormatter.formatRupiah(Decimal.fromInt(s.roundingStep));
    return '$base → dibulatkan ke atas kelipatan $stepStr = ${_rp(s.suggestedPrice)}';
  }
  return base;
}

class _PricingCalculatorView extends StatelessWidget {
  const _PricingCalculatorView({
    required this.hpp,
    required this.product,
    required this.workspace,
    required this.method,
    required this.percentController,
    required this.isUpdatingStep,
    required this.stepError,
    required this.isSaving,
    required this.saveError,
    required this.lastSavedCalculationId,
    required this.onMethodChanged,
    required this.onPercentChanged,
    required this.onSliderChanged,
    required this.onStepSelected,
    required this.onSavePressed,
  });

  final HppResult hpp;
  final Product product;
  final Workspace? workspace;
  final PricingMethod method;
  final TextEditingController percentController;
  final bool isUpdatingStep;
  final AppFailure? stepError;
  final bool isSaving;
  final AppFailure? saveError;
  final String? lastSavedCalculationId;
  final ValueChanged<PricingMethod> onMethodChanged;
  final ValueChanged<String> onPercentChanged;
  final ValueChanged<double> onSliderChanged;
  final ValueChanged<int> onStepSelected;
  final ValueChanged<PriceSuggestion> onSavePressed;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final roundingStep = workspace?.roundingStep ?? 1;
    final isOwner = workspace?.role == WorkspaceRole.owner;

    final parsedPercent = IndonesianNumberParser.tryParse(percentController.text);
    PriceSuggestion? suggestion;
    AppFailure? validationFailure;

    if (parsedPercent == null) {
      validationFailure = const ValidationFailure(
        message: 'Persentase harus berupa angka yang valid.',
        actionHint: 'Masukkan angka 0 atau lebih (mis. 50 atau 25,5).',
      );
    } else {
      try {
        suggestion = PricingMath.suggest(
          unitCost: hpp.unitCost,
          method: method,
          percent: parsedPercent,
          roundingStep: roundingStep,
        );
      } on AppFailure catch (failure) {
        validationFailure = failure;
      }
    }

    final sliderMax = method == PricingMethod.markup ? 200.0 : 95.0;
    final sliderValue = parsedPercent == null
        ? 0.0
        : parsedPercent.toDouble().clamp(0.0, sliderMax);

    final marginProgress = suggestion == null ||
            suggestion.actualMarginPct <= Decimal.zero
        ? 0.0
        : (suggestion.actualMarginPct >= Decimal.fromInt(100)
            ? 1.0
            : (suggestion.actualMarginPct / Decimal.fromInt(100))
                .toDecimal(scaleOnInfinitePrecision: 4)
                .toDouble());

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Hero BracketCard matching Screen 9 of HTML UI reference
        BracketCard(
          padding: const EdgeInsets.all(18),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              StatRing(
                valueText: suggestion == null
                    ? '—'
                    : _pct(suggestion.actualMarginPct, digits: 1),
                label: 'margin',
                progress: marginProgress,
                size: 86,
                showStar: false,
                labelInside: true,
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SectionMicroLabel('Harga jual / ${product.yieldLabel}'),
                    const SizedBox(height: 4),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        suggestion == null ? '—' : _rp(suggestion.suggestedPrice),
                        key: const Key('pricing_suggested_price'),
                        style: theme.textTheme.displayLarge?.copyWith(
                          color: suggestion == null
                              ? AppColors.muted
                              : AppColors.accent,
                        ),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      suggestion == null
                          ? 'Perbaiki input persentase untuk melihat rekomendasi.'
                          : 'Laba ${_rp(suggestion.profitPerUnit)} / ${product.yieldLabel}',
                      key: const Key('pricing_hero_profit'),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: AppColors.ink,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        StatusBadge.active(label: method.label),
                        StatusBadge.inactive(
                          label:
                              'Kelipatan ${_rp(Decimal.fromInt(roundingStep))}',
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        const SectionMicroLabel('Metode penetapan harga'),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: _MethodPillButton(
                key: const Key('pricing_method_markup'),
                label: 'Markup',
                selected: method == PricingMethod.markup,
                onTap: () => onMethodChanged(PricingMethod.markup),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _MethodPillButton(
                key: const Key('pricing_method_margin'),
                label: 'Profit Margin',
                selected: method == PricingMethod.margin,
                onTap: () => onMethodChanged(PricingMethod.margin),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          method == PricingMethod.markup
              ? 'Markup menambah persentase di atas HPP (mis. markup 25% dari Rp20.000 = Rp25.000).'
              : 'Profit Margin adalah porsi laba dari harga jual (wajib di bawah 100%; margin 20% = markup 25%).',
          style: theme.textTheme.bodySmall,
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: TextFormField(
                key: const Key('pricing_percent_field'),
                controller: percentController,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                  signed: true,
                ),
                onChanged: onPercentChanged,
                decoration: InputDecoration(
                  labelText: method == PricingMethod.markup
                      ? 'Persentase Markup (%)'
                      : 'Target Profit Margin (%)',
                  suffixText: '%',
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        SliderTheme(
          data: SliderTheme.of(context).copyWith(
            activeTrackColor: AppColors.accent,
            inactiveTrackColor: AppColors.line,
            thumbColor: AppColors.accent,
            overlayColor: AppColors.accent.withValues(alpha: 0.12),
          ),
          child: Slider(
            key: const Key('pricing_percent_slider'),
            value: sliderValue,
            min: 0,
            max: sliderMax,
            divisions: sliderMax.toInt(),
            label: '${sliderValue.round()}%',
            onChanged: onSliderChanged,
          ),
        ),
        if (validationFailure != null) ...[
          const SizedBox(height: 6),
          InlineErrorBanner(
            key: const Key('pricing_error_banner'),
            message: validationFailure.message,
            actionHint: validationFailure.actionHint,
          ),
        ],
        const SizedBox(height: 16),
        const SectionMicroLabel('Kelipatan pembulatan ke atas'),
        const SizedBox(height: 8),
        if (isOwner) ...[
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final step in PricingMath.presetRoundingSteps)
                _StepChip(
                  key: Key('pricing_step_$step'),
                  label: _rp(Decimal.fromInt(step)),
                  selected: roundingStep == step,
                  enabled: !isUpdatingStep,
                  onTap: () => onStepSelected(step),
                ),
            ],
          ),
          if (stepError != null) ...[
            const SizedBox(height: 8),
            InlineErrorBanner(
              message: stepError!.message,
              actionHint: stepError!.actionHint,
            ),
          ],
        ] else ...[
          Container(
            key: const Key('pricing_step_readonly'),
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: AppColors.line),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Kelipatan aktif workspace: ${_rp(Decimal.fromInt(roundingStep))}',
                  style: theme.textTheme.titleMedium,
                ),
                const SizedBox(height: 2),
                Text(
                  'Pengaturan kelipatan pembulatan hanya dapat diubah oleh Pemilik usaha.',
                  style: theme.textTheme.bodySmall,
                ),
              ],
            ),
          ),
        ],
        if (suggestion != null) ...[
          const SizedBox(height: 22),
          const SectionMicroLabel('Rincian rekomendasi harga'),
          const SizedBox(height: 4),
          KeyValueLine(
            key: const Key('pricing_hpp_row'),
            label: 'HPP per ${product.yieldLabel}',
            value: _rp(suggestion.unitCost),
          ),
          KeyValueLine(
            key: const Key('pricing_raw_price_row'),
            label: 'Harga mentah (sebelum bulat)',
            value: CurrencyFormatter.formatRupiah(
              suggestion.rawPrice,
              decimalDigits: suggestion.rawPrice.isInteger ? 0 : 2,
            ),
          ),
          KeyValueLine(
            key: const Key('pricing_final_price_row'),
            label: 'Harga jual disarankan',
            value: _rp(suggestion.suggestedPrice),
            valueColor: AppColors.accent,
          ),
          KeyValueLine(
            key: const Key('pricing_profit_row'),
            label: 'Estimasi laba per ${product.yieldLabel}',
            value: _rp(suggestion.profitPerUnit),
            valueColor: AppColors.success,
          ),
          KeyValueLine(
            key: const Key('pricing_actual_margin_row'),
            label: 'Margin aktual (dari harga jual)',
            value: _pct(suggestion.actualMarginPct, digits: 1),
          ),
          KeyValueLine(
            key: const Key('pricing_equivalence_row'),
            label: method == PricingMethod.markup
                ? 'Setara Profit Margin'
                : 'Setara Markup',
            value: method == PricingMethod.markup
                ? _pct(suggestion.equivalentMarginPct, digits: 1)
                : _pct(suggestion.equivalentMarkupPct, digits: 1),
            showDivider: false,
          ),
          const SizedBox(height: 10),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: AppColors.line),
            ),
            child: Text(
              _describePricingFormula(suggestion),
              key: const Key('pricing_formula_sentence'),
              style: theme.textTheme.bodySmall?.copyWith(color: AppColors.ink),
            ),
          ),
          const SizedBox(height: 18),
          if (saveError != null) ...[
            InlineErrorBanner(
              key: const Key('pricing_save_error_banner'),
              message: saveError!.message,
              actionHint: saveError!.actionHint,
            ),
            const SizedBox(height: 12),
          ],
          if (lastSavedCalculationId != null) ...[
            Container(
              key: const Key('pricing_saved_banner'),
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.successSurface,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: AppColors.success.withValues(alpha: 0.35),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Riwayat HPP tersimpan permanen di server.',
                    style: theme.textTheme.titleMedium?.copyWith(
                      color: AppColors.success,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Snapshot ini terkunci dan tidak akan berubah meskipun harga bahan berubah nanti.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: AppColors.ink,
                    ),
                  ),
                  const SizedBox(height: 10),
                  SecondaryButton(
                    key: const Key('pricing_open_saved_detail'),
                    label: 'Lihat Detail Riwayat',
                    onPressed: () => context.push(
                      AppRoutes.calculationDetail(lastSavedCalculationId!),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
          ],
          PrimaryButton(
            key: const Key('pricing_save_button'),
            label: isSaving ? 'Menyimpan ke Server...' : 'Simpan ke Riwayat',
            icon: Icons.lock_outline,
            isLoading: isSaving,
            onPressed: isSaving ? null : () => onSavePressed(suggestion!),
          ),
          const SizedBox(height: 8),
          Text(
            'Server akan menghitung ulang HPP dan harga jual secara resmi lalu mengunci hasilnya sebagai riwayat permanen.',
            style: theme.textTheme.bodySmall,
          ),
        ],
      ],
    );
  }
}

class _MethodPillButton extends StatelessWidget {
  const _MethodPillButton({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(AppRadius.button),
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 44),
        child: Container(
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: selected ? AppColors.ink : AppColors.background,
            borderRadius: BorderRadius.circular(AppRadius.button),
            border: Border.all(color: selected ? AppColors.ink : AppColors.line),
          ),
          child: Text(
            label,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  color: selected ? AppColors.background : AppColors.ink,
                ),
          ),
        ),
      ),
    );
  }
}

class _StepChip extends StatelessWidget {
  const _StepChip({
    super.key,
    required this.label,
    required this.selected,
    required this.enabled,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(AppRadius.button),
      onTap: enabled ? onTap : null,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 44, minWidth: 68),
        child: Container(
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            color: selected ? AppColors.ink : AppColors.background,
            borderRadius: BorderRadius.circular(AppRadius.button),
            border: Border.all(
              color: selected ? AppColors.ink : AppColors.line,
            ),
          ),
          child: Text(
            label,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: selected ? AppColors.background : AppColors.ink,
                  fontWeight: FontWeight.w500,
                ),
          ),
        ),
      ),
    );
  }
}
