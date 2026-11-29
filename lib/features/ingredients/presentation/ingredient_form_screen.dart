import 'package:allamanda_hpp/core/errors/app_failure.dart';
import 'package:allamanda_hpp/core/formatters/currency_formatter.dart';
import 'package:allamanda_hpp/core/formatters/indonesian_number_parser.dart';
import 'package:allamanda_hpp/core/theme/app_colors.dart';
import 'package:allamanda_hpp/core/units/unit_converter.dart';
import 'package:allamanda_hpp/core/widgets/accent_title.dart';
import 'package:allamanda_hpp/core/widgets/app_buttons.dart';
import 'package:allamanda_hpp/core/widgets/bracket_card.dart';
import 'package:allamanda_hpp/core/widgets/state_views.dart';
import 'package:allamanda_hpp/features/ingredients/domain/ingredient_models.dart';
import 'package:allamanda_hpp/features/ingredients/presentation/ingredient_providers.dart';
import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

/// Add / edit ingredient screen with live Decimal unit-cost preview (US-301).
class IngredientFormScreen extends ConsumerStatefulWidget {
  const IngredientFormScreen({
    super.key,
    this.ingredientId,
  });

  final String? ingredientId;

  bool get isEditing => ingredientId != null;

  @override
  ConsumerState<IngredientFormScreen> createState() =>
      _IngredientFormScreenState();
}

class _IngredientFormScreenState extends ConsumerState<IngredientFormScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _priceController = TextEditingController();
  final _qtyController = TextEditingController();
  final _wasteController = TextEditingController(text: '0');
  final _sourceNoteController = TextEditingController();

  String? _selectedCategoryId;
  InputUnit _selectedUnit = InputUnit.kg;
  DateTime _purchasedAt = DateTime.now();
  bool _isEstimate = true;
  bool _isSubmitting = false;
  bool _initializedFromExisting = false;
  AppFailure? _failure;

  @override
  void dispose() {
    _nameController.dispose();
    _priceController.dispose();
    _qtyController.dispose();
    _wasteController.dispose();
    _sourceNoteController.dispose();
    super.dispose();
  }

  void _populateFromExisting(Ingredient existing) {
    if (_initializedFromExisting) return;
    _initializedFromExisting = true;
    _nameController.text = existing.name;
    _priceController.text = CurrencyFormatter.formatDecimal(
      existing.purchasePrice,
      maxFractionDigits: 2,
    );
    _selectedUnit = existing.effectiveInputUnit;
    final qtyDisplay = existing.purchaseQtyInput ?? existing.purchaseQtyBase;
    _qtyController.text = CurrencyFormatter.formatDecimal(
      qtyDisplay,
      maxFractionDigits: 4,
    );
    _wasteController.text = CurrencyFormatter.formatDecimal(
      IndonesianNumberParser.wasteFractionToPercent(existing.wastePct),
      maxFractionDigits: 2,
    );
    _selectedCategoryId = existing.categoryId;
    _purchasedAt = existing.purchasedAt ?? DateTime.now();
    _isEstimate = existing.isEstimate;
    _sourceNoteController.text = existing.sourceNote ?? '';
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _purchasedAt,
      firstDate: DateTime(2020),
      lastDate: DateTime(2035),
    );
    if (picked != null) {
      setState(() => _purchasedAt = picked);
    }
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    FocusScope.of(context).unfocus();

    final price = IndonesianNumberParser.tryParse(_priceController.text);
    final qty = IndonesianNumberParser.tryParse(_qtyController.text);
    final waste = IndonesianNumberParser.tryParseWasteFraction(
      _wasteController.text.trim().isEmpty ? '0' : _wasteController.text,
    );

    if (price == null || qty == null || waste == null) {
      setState(() {
        _failure = const ValidationFailure(
          message: 'Periksa kembali angka harga, isi kemasan, dan susut.',
        );
      });
      return;
    }

    setState(() {
      _isSubmitting = true;
      _failure = null;
    });

    final input = IngredientInput(
      name: _nameController.text,
      categoryId: _selectedCategoryId,
      purchasePrice: price,
      purchaseQtyInput: qty,
      purchaseUnit: _selectedUnit,
      purchasedAt: _purchasedAt,
      wastePct: waste,
      isEstimate: _isEstimate,
      sourceNote: _sourceNoteController.text,
    );

    try {
      final controller = ref.read(ingredientsProvider.notifier);
      if (widget.isEditing) {
        await controller.updateItem(widget.ingredientId!, input);
      } else {
        await controller.create(input);
      }
      if (!mounted) return;
      context.pop();
    } catch (error) {
      if (!mounted) return;
      setState(() => _failure = AppErrorMapper.map(error));
    } finally {
      if (mounted) {
        setState(() => _isSubmitting = false);
      }
    }
  }

  String? _buildLiveUnitCostSentence() {
    final price = IndonesianNumberParser.tryParse(_priceController.text);
    final qty = IndonesianNumberParser.tryParse(_qtyController.text);
    if (price == null || price < Decimal.zero || qty == null || qty <= Decimal.zero) {
      return null;
    }
    final converted = UnitConverter.toBaseUnit(
      quantity: qty,
      fromUnit: _selectedUnit,
    );
    final unitCost = computeDisplayUnitCost(price, converted.quantityBase);
    final unitCostStr = CurrencyFormatter.formatRupiah(
      unitCost,
      decimalDigits: unitCost.isInteger ? 0 : 2,
    );
    final priceStr = CurrencyFormatter.formatRupiah(price);
    final qtyBaseStr = CurrencyFormatter.formatDecimal(
      converted.quantityBase,
      maxFractionDigits: 4,
    );
    final baseSymbol = converted.baseUnit.dbValue;
    return '$priceStr ÷ $qtyBaseStr $baseSymbol = $unitCostStr / $baseSymbol';
  }

  String _formatDateId(DateTime d) {
    final dd = d.day.toString().padLeft(2, '0');
    final mm = d.month.toString().padLeft(2, '0');
    return '$dd/$mm/${d.year}';
  }

  @override
  Widget build(BuildContext context) {
    final categories =
        ref.watch(ingredientCategoriesProvider).asData?.value ??
            const <IngredientCategory>[];

    if (widget.isEditing) {
      final detailAsync = ref.watch(ingredientDetailProvider(widget.ingredientId!));
      final usedAsync =
          ref.watch(ingredientUsedInRecipesProvider(widget.ingredientId!));

      return Scaffold(
        appBar: AppBar(
          title: const Text('Ubah Bahan'),
          bottom: const PreferredSize(
            preferredSize: Size.fromHeight(1),
            child: Divider(height: 1),
          ),
        ),
        body: detailAsync.when(
          loading: () => const AppLoadingView(message: 'Memuat data bahan...'),
          error: (error, _) {
            final failure = AppErrorMapper.map(error);
            return AppErrorView(
              message: failure.message,
              actionHint: failure.actionHint,
              onRetry: () =>
                  ref.invalidate(ingredientDetailProvider(widget.ingredientId!)),
            );
          },
          data: (existing) {
            _populateFromExisting(existing);
            final isUsedInRecipes = usedAsync.asData?.value ?? false;
            return _buildFormBody(
              context,
              categories: categories,
              lockedBaseUnit: isUsedInRecipes ? existing.baseUnit : null,
            );
          },
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Tambah Bahan'),
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(1),
          child: Divider(height: 1),
        ),
      ),
      body: _buildFormBody(context, categories: categories, lockedBaseUnit: null),
    );
  }

  Widget _buildFormBody(
    BuildContext context, {
    required List<IngredientCategory> categories,
    required BaseUnit? lockedBaseUnit,
  }) {
    final theme = Theme.of(context);
    final allowedUnits = lockedBaseUnit == null
        ? InputUnit.values
        : InputUnit.values
            .where((u) => u.baseUnit == lockedBaseUnit)
            .toList(growable: false);
    if (!allowedUnits.contains(_selectedUnit)) {
      _selectedUnit = allowedUnits.first;
    }

    final validCategoryId =
        categories.any((c) => c.id == _selectedCategoryId)
            ? _selectedCategoryId
            : null;
    final previewSentence = _buildLiveUnitCostSentence();

    return SingleChildScrollView(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AccentTitle(
              prefix: widget.isEditing ? 'Ubah ' : 'Tambah ',
              accentWord: 'Bahan Baku',
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(
              'Kemasan langsung (cup, tutup, sedotan) dicatat sebagai bahan bersatuan pcs agar tidak terhitung ganda.',
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: AppSpacing.lg),
            Text('Nama bahan', style: theme.textTheme.titleMedium),
            const SizedBox(height: AppSpacing.sm),
            TextFormField(
              key: const Key('ingredient_name_field'),
              controller: _nameController,
              enabled: !_isSubmitting,
              decoration: const InputDecoration(hintText: 'Mis. Kopi Arabika'),
              validator: (value) =>
                  (value?.trim() ?? '').isEmpty ? 'Nama bahan wajib diisi' : null,
            ),
            const SizedBox(height: AppSpacing.md),
            Text('Kategori (opsional)', style: theme.textTheme.titleMedium),
            const SizedBox(height: AppSpacing.sm),
            DropdownButtonFormField<String?>(
              key: const Key('ingredient_category_field'),
              initialValue: validCategoryId,
              items: [
                const DropdownMenuItem<String?>(
                  value: null,
                  child: Text('Tanpa kategori'),
                ),
                for (final cat in categories)
                  DropdownMenuItem<String?>(
                    value: cat.id,
                    child: Text(cat.name),
                  ),
              ],
              onChanged: _isSubmitting
                  ? null
                  : (value) => setState(() => _selectedCategoryId = value),
            ),
            const SizedBox(height: AppSpacing.md),
            Text('Harga beli per kemasan (Rp)', style: theme.textTheme.titleMedium),
            const SizedBox(height: AppSpacing.sm),
            TextFormField(
              key: const Key('ingredient_price_field'),
              controller: _priceController,
              enabled: !_isSubmitting,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(
                hintText: '300000',
                prefixText: 'Rp ',
              ),
              validator: (value) {
                final parsed = IndonesianNumberParser.tryParse(value ?? '');
                if (parsed == null) return 'Masukkan angka harga yang valid';
                if (parsed < Decimal.zero) return 'Harga tidak boleh negatif';
                return null;
              },
            ),
            const SizedBox(height: AppSpacing.md),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  flex: 3,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Isi kemasan', style: theme.textTheme.titleMedium),
                      const SizedBox(height: AppSpacing.sm),
                      TextFormField(
                        key: const Key('ingredient_qty_field'),
                        controller: _qtyController,
                        enabled: !_isSubmitting,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        onChanged: (_) => setState(() {}),
                        decoration: const InputDecoration(hintText: '1'),
                        validator: (value) {
                          final parsed =
                              IndonesianNumberParser.tryParse(value ?? '');
                          if (parsed == null || parsed <= Decimal.zero) {
                            return 'Harus > 0';
                          }
                          return null;
                        },
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  flex: 3,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Satuan', style: theme.textTheme.titleMedium),
                      const SizedBox(height: AppSpacing.sm),
                      DropdownButtonFormField<InputUnit>(
                        key: const Key('ingredient_unit_field'),
                        initialValue: _selectedUnit,
                        items: [
                          for (final unit in allowedUnits)
                            DropdownMenuItem<InputUnit>(
                              value: unit,
                              child: Text(unit.label),
                            ),
                        ],
                        onChanged: _isSubmitting
                            ? null
                            : (value) {
                                if (value != null) {
                                  setState(() => _selectedUnit = value);
                                }
                              },
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (lockedBaseUnit != null) ...[
              const SizedBox(height: 6),
              Text(
                'Satuan dasar (${lockedBaseUnit.dbValue}) terkunci karena bahan sudah dipakai pada resep.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: AppColors.warning,
                ),
              ),
            ],
            if (previewSentence != null) ...[
              const SizedBox(height: AppSpacing.md),
              BracketCard(
                key: const Key('ingredient_unit_cost_preview'),
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Harga per satuan dasar (otomatis)',
                      style: theme.textTheme.bodySmall,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      previewSentence,
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: AppColors.accent,
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: AppSpacing.md),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Susut bahan (%)', style: theme.textTheme.titleMedium),
                      const SizedBox(height: AppSpacing.sm),
                      TextFormField(
                        key: const Key('ingredient_waste_field'),
                        controller: _wasteController,
                        enabled: !_isSubmitting,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: const InputDecoration(
                          hintText: '0',
                          suffixText: '%',
                        ),
                        validator: (value) {
                          final raw = value?.trim() ?? '';
                          if (raw.isEmpty) return null;
                          final frac =
                              IndonesianNumberParser.tryParseWasteFraction(raw);
                          if (frac == null) return 'Antara 0 dan < 100';
                          return null;
                        },
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Tanggal beli', style: theme.textTheme.titleMedium),
                      const SizedBox(height: AppSpacing.sm),
                      InkWell(
                        key: const Key('ingredient_date_button'),
                        borderRadius: BorderRadius.circular(AppRadius.input),
                        onTap: _isSubmitting ? null : _pickDate,
                        child: InputDecorator(
                          decoration: const InputDecoration(
                            suffixIcon: Icon(
                              Icons.calendar_today_outlined,
                              size: 18,
                              color: AppColors.muted,
                            ),
                          ),
                          child: Text(_formatDateId(_purchasedAt)),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.lg),
            Text('Status keakuratan data', style: theme.textTheme.titleMedium),
            const SizedBox(height: AppSpacing.sm),
            Row(
              children: [
                Expanded(
                  child: _StatusChoiceTile(
                    key: const Key('ingredient_status_estimate'),
                    label: 'Estimasi',
                    subtitle: 'Perkiraan awal',
                    selected: _isEstimate,
                    onTap: _isSubmitting
                        ? null
                        : () => setState(() => _isEstimate = true),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _StatusChoiceTile(
                    key: const Key('ingredient_status_actual'),
                    label: 'Aktual',
                    subtitle: 'Ada nota / bukti',
                    selected: !_isEstimate,
                    onTap: _isSubmitting
                        ? null
                        : () => setState(() => _isEstimate = false),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            Text(
              _isEstimate
                  ? 'Catatan sumber / bukti (opsional)'
                  : 'Catatan sumber / bukti (wajib untuk Aktual)',
              style: theme.textTheme.titleMedium,
            ),
            const SizedBox(height: AppSpacing.sm),
            TextFormField(
              key: const Key('ingredient_source_note_field'),
              controller: _sourceNoteController,
              enabled: !_isSubmitting,
              maxLines: 2,
              decoration: const InputDecoration(
                hintText: 'Mis. Nota Toko Kopi Jaya, 29 Nov 2026',
              ),
              validator: (value) {
                if (!_isEstimate && (value?.trim() ?? '').isEmpty) {
                  return 'Data Aktual wajib menyertakan catatan bukti/sumber';
                }
                return null;
              },
            ),
            if (_failure != null) ...[
              const SizedBox(height: AppSpacing.md),
              InlineErrorBanner(
                message: _failure!.message,
                actionHint: _failure!.actionHint,
              ),
            ],
            const SizedBox(height: AppSpacing.lg),
            PrimaryButton(
              key: const Key('ingredient_submit_button'),
              label: widget.isEditing ? 'Simpan Perubahan' : 'Simpan Bahan',
              isLoading: _isSubmitting,
              onPressed: _submit,
            ),
          ],
        ),
      ),
    );
  }
}

class _StatusChoiceTile extends StatelessWidget {
  const _StatusChoiceTile({
    super.key,
    required this.label,
    required this.subtitle,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final String subtitle;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return InkWell(
      borderRadius: BorderRadius.circular(AppRadius.input),
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 54),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: selected ? AppColors.ink : AppColors.surface,
            borderRadius: BorderRadius.circular(AppRadius.input),
            border: Border.all(
              color: selected ? AppColors.ink : AppColors.line,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: theme.textTheme.titleMedium?.copyWith(
                  color: selected ? AppColors.background : AppColors.ink,
                ),
              ),
              Text(
                subtitle,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: selected
                      ? AppColors.background.withValues(alpha: 0.75)
                      : AppColors.muted,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
