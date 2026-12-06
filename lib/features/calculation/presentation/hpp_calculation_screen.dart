import 'package:allamanda_hpp/core/errors/app_failure.dart';
import 'package:allamanda_hpp/core/formatters/currency_formatter.dart';
import 'package:allamanda_hpp/core/period/period_provider.dart';
import 'package:allamanda_hpp/core/router/app_router.dart';
import 'package:allamanda_hpp/core/theme/app_colors.dart';
import 'package:allamanda_hpp/core/widgets/accent_title.dart';
import 'package:allamanda_hpp/core/widgets/app_buttons.dart';
import 'package:allamanda_hpp/core/widgets/bracket_card.dart';
import 'package:allamanda_hpp/core/widgets/editorial_primitives.dart';
import 'package:allamanda_hpp/core/widgets/editorial_selector.dart';
import 'package:allamanda_hpp/core/widgets/state_views.dart';
import 'package:allamanda_hpp/core/widgets/status_badge.dart';
import 'package:allamanda_hpp/features/auth/domain/auth_models.dart';
import 'package:allamanda_hpp/features/auth/presentation/auth_providers.dart';
import 'package:allamanda_hpp/features/calculation/domain/calculation_models.dart';
import 'package:allamanda_hpp/features/calculation/presentation/calculation_providers.dart';
import 'package:allamanda_hpp/features/products/domain/product_models.dart';
import 'package:allamanda_hpp/features/products/presentation/product_providers.dart';
import 'package:allamanda_hpp/features/readiness/presentation/readiness_providers.dart';
import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

/// Hitung HPP screen (US-502).
///
/// Calls `rpc('hpp_calculate')` and only DISPLAYS the server result. No cost formula lives
/// here and the displayed numbers (decoded to `double` by postgrest) are never reused for
/// calculation or storage. Saving history / pricing belongs to FASE 6.
class HppCalculationScreen extends ConsumerStatefulWidget {
  const HppCalculationScreen({super.key, this.initialProductId});

  final String? initialProductId;

  @override
  ConsumerState<HppCalculationScreen> createState() =>
      _HppCalculationScreenState();
}

class _HppCalculationScreenState extends ConsumerState<HppCalculationScreen> {
  String? _selectedProductId;

  void _goToFix(HppFailureAction action, String productId) {
    final route = switch (action) {
      HppFailureAction.completeRecipe => AppRoutes.productRecipe(productId),
      HppFailureAction.allocateCosts => AppRoutes.resourceCosts,
      HppFailureAction.fillCapacity => AppRoutes.activityCapacity,
      HppFailureAction.fillVolume => AppRoutes.productionVolumes,
      HppFailureAction.none => null,
    };
    if (route != null) context.go(route);
  }

  @override
  Widget build(BuildContext context) {
    final productsAsync = ref.watch(productsProvider);
    final period = ref.watch(selectedPeriodProvider);
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        leading: const EditorialBackButton(),
        title: const Text('Hitung HPP'),
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(1),
          child: Divider(height: 1),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
        children: [
          const AccentTitle(prefix: 'Hasil ', accentWord: 'HPP'),
          const SizedBox(height: 4),
          Text(
            'Pilih menu dan bulan untuk melihat rincian biaya bahan, tenaga kerja, '
            'dan operasional per produk.',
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
                      'Tambahkan menu dan resepnya terlebih dahulu sebelum menghitung HPP.',
                  actionLabel: 'Ke Tab Resep',
                  onAction: () => context.go(AppRoutes.resep),
                );
              }
              final wanted = _selectedProductId ?? widget.initialProductId;
              final product = active.firstWhere(
                (p) => p.id == wanted,
                orElse: () => active.first,
              );
              return _Body(
                products: active,
                product: product,
                period: period,
                onProductChanged: (id) =>
                    setState(() => _selectedProductId = id),
                onFix: (action) => _goToFix(action, product.id),
              );
            },
          ),
        ],
      ),
    );
  }
}

class _Body extends ConsumerWidget {
  const _Body({
    required this.products,
    required this.product,
    required this.period,
    required this.onProductChanged,
    required this.onFix,
  });

  final List<Product> products;
  final Product product;
  final DateTime period;
  final ValueChanged<String> onProductChanged;
  final ValueChanged<HppFailureAction> onFix;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final workspace = ref.watch(activeWorkspaceProvider);
    final mode = workspace?.capacityMode ?? CapacityMode.capacity;
    final resultAsync = ref.watch(
      hppCalculationProvider((productId: product.id, period: period)),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        EditorialSelectorField<String>(
          key: const Key('hpp_product_selector'),
          value: product.id,
          labelText: 'Menu',
          sheetTitle: 'Pilih Menu untuk Dihitung HPP',
          searchHint: 'Cari menu kopi, non-kopi, atau makanan...',
          leadingIcon: Icons.restaurant_menu_rounded,
          options: [
            for (final p in products)
              EditorialOption<String>(
                value: p.id,
                label: p.name,
                subtitle: 'Hasil per batch: ${p.yieldDisplay}',
                badge: (p.category?.trim().isNotEmpty ?? false)
                    ? p.category!.trim()
                    : null,
              ),
          ],
          onChanged: (value) {
            if (value != null) onProductChanged(value);
          },
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            StatusBadge.active(label: mode.label),
            StatusBadge.inactive(
              label: 'Hasil per batch: ${product.yieldDisplay}',
            ),
          ],
        ),
        const SizedBox(height: 16),
        resultAsync.when(
          loading: () =>
              const AppLoadingView(message: 'Menghitung HPP di server...'),
          error: (error, _) {
            final failure = AppErrorMapper.map(error);
            final action = classifyHppFailure(failure.message, mode);
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                InlineErrorBanner(
                  key: const Key('hpp_failure_banner'),
                  message: failure.message,
                  actionHint: failure.actionHint,
                ),
                const SizedBox(height: AppSpacing.md),
                if (action != HppFailureAction.none)
                  PrimaryButton(
                    key: const Key('hpp_fix_button'),
                    label: switch (action) {
                      HppFailureAction.completeRecipe => 'Lengkapi Resep',
                      HppFailureAction.allocateCosts => 'Atur Alokasi 100%',
                      HppFailureAction.fillCapacity => 'Isi Kapasitas Driver',
                      HppFailureAction.fillVolume => 'Isi Volume Produksi',
                      HppFailureAction.none => '',
                    },
                    onPressed: () => onFix(action),
                  ),
                const SizedBox(height: AppSpacing.sm),
                SecondaryButton(
                  key: const Key('hpp_retry_button'),
                  label: 'Hitung Ulang',
                  onPressed: () => ref.invalidate(
                    hppCalculationProvider(
                      (productId: product.id, period: period),
                    ),
                  ),
                ),
              ],
            );
          },
          data: (result) => _ResultView(result: result, product: product),
        ),
        const SizedBox(height: 20),
        Text(
          'Angka di layar ini adalah pratinjau langsung dari server. '
          'Lanjutkan ke Rekomendasi Harga Jual untuk menentukan harga jual dan menyimpan riwayat resmi.',
          style: theme.textTheme.bodySmall,
        ),
      ],
    );
  }
}

String _rp(Decimal v) => CurrencyFormatter.formatRupiah(v);

String _num(Decimal v, {int digits = 4}) =>
    CurrencyFormatter.formatDecimal(v, maxFractionDigits: digits);

String _share(Decimal part, Decimal whole) {
  if (whole <= Decimal.zero) return '0%';
  final pct = (part / whole).toDecimal(scaleOnInfinitePrecision: 4) *
      Decimal.fromInt(100);
  return '${_num(pct, digits: 1)}%';
}

/// Sentence explaining an ingredient line, e.g. `18 g × Rp300/g = Rp5.400`.
String describeIngredientLine(HppIngredientLine line) {
  final qty = '${_num(line.qtyBase)} ${line.unit}';
  final unitCost = 'Rp${_num(line.unitCost)}/${line.unit}';
  if (line.wastePct > Decimal.zero) {
    final waste = _num(line.wastePct * Decimal.fromInt(100), digits: 2);
    return '$qty ÷ (100% − $waste%) × $unitCost = ${_rp(line.cost)}';
  }
  return '$qty × $unitCost = ${_rp(line.cost)}';
}

/// Sentence explaining an activity line, e.g. `Rp300/shot espresso × 1 = Rp300`.
String describeActivityLine(HppActivityLine line) {
  return 'Rp${_num(line.rate, digits: 2)}/${line.driver} × '
      '${_num(line.usagePerBatch)} = ${_rp(line.cost)}';
}

class _ResultView extends ConsumerWidget {
  const _ResultView({required this.result, required this.product});

  final HppResult result;
  final Product product;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final readiness = ref.watch(dataReadinessProvider).asData?.value;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        BracketCard(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SectionMicroLabel('HPP per ${product.yieldLabel}'),
              const SizedBox(height: 6),
              Text(
                _rp(result.unitCost),
                key: const Key('hpp_unit_cost'),
                style: theme.textTheme.displayLarge?.copyWith(
                  color: AppColors.accent,
                ),
              ),
              if (result.yieldQty != Decimal.one) ...[
                const SizedBox(height: 4),
                Text(
                  'Biaya per batch (${_num(result.yieldQty)} ${product.yieldLabel}): ${_rp(result.batchCost)}',
                  key: const Key('hpp_batch_cost'),
                  style: theme.textTheme.bodySmall,
                ),
              ],
              const SizedBox(height: 12),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  if (readiness != null && readiness.estimateInputs > 0)
                    StatusBadge.estimate(
                      label:
                          '${readiness.estimateInputs}/${readiness.totalInputs} estimasi',
                    ),
                  StatusBadge.inactive(
                    label: 'Versi rumus ${result.formulaVersion}',
                  ),
                ],
              ),
            ],
          ),
        ),
        if (readiness != null && readiness.estimateInputs > 0) ...[
          const SizedBox(height: 12),
          Container(
            key: const Key('hpp_estimate_notice'),
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: AppColors.warningSurface,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: AppColors.warningBorder),
            ),
            child: Text(
              '${readiness.estimateInputs} dari ${readiness.totalInputs} masukan masih berstatus estimasi, '
              'sehingga HPP ini juga bersifat perkiraan.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: AppColors.warningText,
              ),
            ),
          ),
        ],
        if (result.warnings.isNotEmpty) ...[
          const SizedBox(height: 12),
          for (final warning in result.warnings)
            Container(
              key: const Key('hpp_warning'),
              width: double.infinity,
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: AppColors.warningSurface,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: AppColors.warningBorder),
              ),
              child: Text(
                warning,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: AppColors.warningText,
                ),
              ),
            ),
        ],
        const SizedBox(height: 22),
        const SectionMicroLabel('Komponen biaya per batch'),
        const SizedBox(height: 4),
        KeyValueLine(
          key: const Key('hpp_component_material'),
          label: 'Bahan baku',
          value: _rp(result.materialCost),
          trailingDetail: _share(result.materialCost, result.batchCost),
        ),
        KeyValueLine(
          key: const Key('hpp_component_labor'),
          label: 'Tenaga kerja',
          value: _rp(result.laborCost),
          trailingDetail: _share(result.laborCost, result.batchCost),
        ),
        KeyValueLine(
          key: const Key('hpp_component_overhead'),
          label: 'Overhead',
          value: _rp(result.overheadCost),
          trailingDetail: _share(result.overheadCost, result.batchCost),
          showDivider: false,
        ),
        const SizedBox(height: 22),
        const SectionMicroLabel('Rincian bahan baku'),
        const SizedBox(height: 4),
        for (var i = 0; i < result.ingredients.length; i++)
          KeyValueLine(
            label: result.ingredients[i].ingredient,
            subtitle: describeIngredientLine(result.ingredients[i]),
            value: _rp(result.ingredients[i].cost),
            showDivider: i < result.ingredients.length - 1,
          ),
        if (result.laborLines.isNotEmpty) ...[
          const SizedBox(height: 22),
          const SectionMicroLabel('Rincian tenaga kerja'),
          const SizedBox(height: 4),
          for (var i = 0; i < result.laborLines.length; i++)
            KeyValueLine(
              label: result.laborLines[i].activity,
              subtitle: describeActivityLine(result.laborLines[i]),
              value: _rp(result.laborLines[i].cost),
              showDivider: i < result.laborLines.length - 1,
            ),
        ],
        if (result.overheadLines.isNotEmpty) ...[
          const SizedBox(height: 22),
          const SectionMicroLabel('Rincian overhead'),
          const SizedBox(height: 4),
          for (var i = 0; i < result.overheadLines.length; i++)
            KeyValueLine(
              label: result.overheadLines[i].activity,
              subtitle: describeActivityLine(result.overheadLines[i]),
              value: _rp(result.overheadLines[i].cost),
              showDivider: i < result.overheadLines.length - 1,
            ),
        ],
        const SizedBox(height: 24),
        PrimaryButton(
          key: const Key('hpp_to_pricing_button'),
          label: 'Tentukan Harga Jual',
          icon: Icons.sell_outlined,
          onPressed: () => context.push(
            AppRoutes.pricing(productId: product.id),
          ),
        ),
      ],
    );
  }
}
