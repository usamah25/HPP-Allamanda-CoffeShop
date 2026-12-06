import 'package:allamanda_hpp/core/errors/app_failure.dart';
import 'package:allamanda_hpp/core/formatters/currency_formatter.dart';
import 'package:allamanda_hpp/core/formatters/indonesian_number_parser.dart';
import 'package:allamanda_hpp/core/period/period_provider.dart';
import 'package:allamanda_hpp/core/theme/app_colors.dart';
import 'package:allamanda_hpp/core/units/unit_converter.dart';
import 'package:allamanda_hpp/core/widgets/app_buttons.dart';
import 'package:allamanda_hpp/core/widgets/editorial_selector.dart';
import 'package:allamanda_hpp/core/widgets/state_views.dart';
import 'package:allamanda_hpp/features/ingredients/data/ingredient_purchase_repository.dart';
import 'package:allamanda_hpp/features/ingredients/domain/ingredient_models.dart';
import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Opens a clean, fast modal to record a repeat ingredient purchase.
///
/// Updates the ingredient's active latest price automatically when the purchase
/// date is on or after its current `purchasedAt`, without touching operational expenses.
Future<bool> showRecordIngredientPurchaseSheet(
  BuildContext context, {
  required List<Ingredient> ingredients,
  Ingredient? initialIngredient,
}) async {
  final active = ingredients
      .where((i) => !i.isArchived || i.id == initialIngredient?.id)
      .toList(growable: false);
  if (active.isEmpty) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Tambahkan minimal 1 bahan baku terlebih dahulu.'),
      ),
    );
    return false;
  }

  final isWide = MediaQuery.sizeOf(context).width >= 640;
  final bool? result;
  if (isWide) {
    result = await showDialog<bool>(
      context: context,
      builder: (_) => Dialog(
        backgroundColor: AppColors.background,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: const BorderSide(color: AppColors.line),
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: _RecordPurchaseBody(
            ingredients: active,
            initialIngredient: initialIngredient,
            lockIngredient: initialIngredient != null,
          ),
        ),
      ),
    );
  } else {
    result = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.background,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (sheetCtx) => Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(sheetCtx).bottom,
        ),
        child: SafeArea(
          top: false,
          child: _RecordPurchaseBody(
            ingredients: active,
            initialIngredient: initialIngredient,
            lockIngredient: initialIngredient != null,
            showHandle: true,
          ),
        ),
      ),
    );
  }
  return result == true;
}

class _RecordPurchaseBody extends ConsumerStatefulWidget {
  const _RecordPurchaseBody({
    required this.ingredients,
    this.initialIngredient,
    required this.lockIngredient,
    this.showHandle = false,
  });

  final List<Ingredient> ingredients;
  final Ingredient? initialIngredient;
  final bool lockIngredient;
  final bool showHandle;

  @override
  ConsumerState<_RecordPurchaseBody> createState() =>
      _RecordPurchaseBodyState();
}

class _RecordPurchaseBodyState extends ConsumerState<_RecordPurchaseBody> {
  final _formKey = GlobalKey<FormState>();
  final _qtyController = TextEditingController();
  final _totalPriceController = TextEditingController();
  final _noteController = TextEditingController();

  late String _ingredientId;
  late InputUnit _unit;
  late DateTime _purchasedAt;
  bool _isSaving = false;
  AppFailure? _error;

  Ingredient get _selected =>
      widget.ingredients.firstWhere((i) => i.id == _ingredientId);

  @override
  void initState() {
    super.initState();
    final init = widget.initialIngredient ?? widget.ingredients.first;
    _ingredientId = init.id;
    _unit = init.effectiveInputUnit;
    final activePeriod = ref.read(selectedPeriodProvider);
    final now = DateTime.now();
    if (now.year == activePeriod.year && now.month == activePeriod.month) {
      _purchasedAt = DateTime(now.year, now.month, now.day);
    } else {
      _purchasedAt = DateTime(activePeriod.year, activePeriod.month, 1);
    }
  }

  @override
  void dispose() {
    _qtyController.dispose();
    _totalPriceController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _purchasedAt,
      firstDate: DateTime(2020),
      lastDate: DateTime(2035),
    );
    if (picked != null && mounted) {
      setState(() => _purchasedAt = picked);
    }
  }

  Future<void> _submit() async {
    setState(() => _error = null);
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final qty = IndonesianNumberParser.tryParse(_qtyController.text);
    final total = IndonesianNumberParser.tryParse(_totalPriceController.text);
    if (qty == null || qty <= Decimal.zero || total == null || total < Decimal.zero) {
      return;
    }

    setState(() => _isSaving = true);
    try {
      await ref.read(ingredientPurchaseActionsProvider).record(
            IngredientPurchaseInput(
              ingredientId: _ingredientId,
              qtyInput: qty,
              unitInput: _unit,
              totalPrice: total,
              purchasedAt: _purchasedAt,
              isEstimate: false,
              sourceNote: _noteController.text.trim().isEmpty
                  ? 'Pembelian bahan baku'
                  : _noteController.text.trim(),
            ),
          );
      if (!mounted) return;
      final activePeriod = ref.read(selectedPeriodProvider);
      final targetPeriod = DateTime(_purchasedAt.year, _purchasedAt.month, 1);
      if (normalizePeriod(activePeriod) != targetPeriod) {
        ref.read(selectedPeriodProvider.notifier).setPeriod(targetPeriod);
      }
      Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = AppErrorMapper.map(e));
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  String _fmtDate(DateTime d) {
    final dd = d.day.toString().padLeft(2, '0');
    final mm = d.month.toString().padLeft(2, '0');
    return '$dd/$mm/${d.year}';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ing = _selected;
    final allowedUnits = InputUnit.values
        .where((u) => u.baseUnit == ing.baseUnit)
        .toList(growable: false);
    if (!allowedUnits.contains(_unit)) {
      _unit = allowedUnits.first;
    }

    final qty = IndonesianNumberParser.tryParse(_qtyController.text);
    final total = IndonesianNumberParser.tryParse(_totalPriceController.text);
    Decimal? newUnitCost;
    Decimal? delta;
    if (qty != null && qty > Decimal.zero && total != null && total >= Decimal.zero) {
      final conv = UnitConverter.toBaseUnit(quantity: qty, fromUnit: _unit);
      newUnitCost = computeDisplayUnitCost(total, conv.quantityBase);
      delta = newUnitCost - ing.unitCostPerBase;
    }

    final isBackdated = ing.purchasedAt != null &&
        DateTime(_purchasedAt.year, _purchasedAt.month, _purchasedAt.day)
            .isBefore(
          DateTime(
            ing.purchasedAt!.year,
            ing.purchasedAt!.month,
            ing.purchasedAt!.day,
          ),
        );

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 22),
      child: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (widget.showHandle)
              Center(
                child: Container(
                  width: 38,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFDCDCDC),
                    borderRadius: BorderRadius.circular(99),
                  ),
                ),
              ),
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Catat Pembelian Bahan',
                        style: theme.textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Masuk ke riwayat tab Bahan; harga terbaru otomatis dipakai menghitung HPP.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontSize: 11.5,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Tutup',
                  onPressed:
                      _isSaving ? null : () => Navigator.of(context).pop(false),
                  icon: const Icon(Icons.close_rounded, size: 20),
                ),
              ],
            ),
            const SizedBox(height: 14),
            if (_error != null) ...[
              InlineErrorBanner(
                message: _error!.message,
                actionHint: _error!.actionHint,
              ),
              const SizedBox(height: 12),
            ],
            if (widget.lockIngredient)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 11,
                ),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(11),
                  border: Border.all(color: AppColors.line),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.inventory_2_outlined,
                      size: 18,
                      color: AppColors.accent,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            ing.name,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          Text(
                            'Harga aktif: ${CurrencyFormatter.formatRupiah(ing.unitCostPerBase, decimalDigits: ing.unitCostPerBase.isInteger ? 0 : 2)} / ${ing.baseUnit.dbValue}',
                            style: theme.textTheme.bodySmall?.copyWith(
                              fontSize: 11,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              )
            else
              EditorialSelectorField<String>(
                key: const Key('purchase_ingredient_selector'),
                value: _ingredientId,
                labelText: 'Bahan baku',
                sheetTitle: 'Pilih Bahan yang Dibeli',
                searchHint: 'Cari susu, kopi, cireng, cup...',
                leadingIcon: Icons.inventory_2_outlined,
                options: [
                  for (final item in widget.ingredients)
                    EditorialOption<String>(
                      value: item.id,
                      label: item.name,
                      subtitle:
                          'Harga aktif: ${CurrencyFormatter.formatRupiah(item.unitCostPerBase, decimalDigits: item.unitCostPerBase.isInteger ? 0 : 2)} / ${item.baseUnit.dbValue}',
                      badge: item.categoryName,
                    ),
                ],
                onChanged: (val) {
                  if (val == null) return;
                  final chosen =
                      widget.ingredients.firstWhere((i) => i.id == val);
                  setState(() {
                    _ingredientId = chosen.id;
                    _unit = chosen.effectiveInputUnit;
                  });
                },
              ),
            const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  flex: 3,
                  child: TextFormField(
                    key: const Key('purchase_qty_field'),
                    controller: _qtyController,
                    enabled: !_isSaving,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    onChanged: (_) => setState(() {}),
                    decoration: const InputDecoration(
                      labelText: 'Jumlah dibeli',
                      hintText: 'Mis. 10',
                    ),
                    validator: (v) {
                      final p = IndonesianNumberParser.tryParse(v ?? '');
                      if (p == null || p <= Decimal.zero) return 'Harus > 0';
                      return null;
                    },
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 2,
                  child: EditorialSelectorField<InputUnit>(
                    key: const Key('purchase_unit_selector'),
                    value: _unit,
                    labelText: 'Satuan',
                    sheetTitle: 'Satuan Beli',
                    searchable: false,
                    compact: true,
                    options: [
                      for (final u in allowedUnits)
                        EditorialOption<InputUnit>(
                          value: u,
                          label: u.symbol,
                          subtitle: u.label,
                        ),
                    ],
                    onChanged: _isSaving
                        ? null
                        : (v) {
                            if (v != null) setState(() => _unit = v);
                          },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            TextFormField(
              key: const Key('purchase_total_price_field'),
              controller: _totalPriceController,
              enabled: !_isSaving,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(
                labelText: 'Total bayar (Rp)',
                prefixText: 'Rp ',
                hintText: 'Mis. 240.000',
              ),
              validator: (v) {
                final p = IndonesianNumberParser.tryParse(v ?? '');
                if (p == null || p < Decimal.zero) {
                  return 'Masukkan nominal yang valid';
                }
                return null;
              },
            ),
            if (newUnitCost != null) ...[
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 9,
                ),
                decoration: BoxDecoration(
                  color: AppColors.accentSurface,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: AppColors.accent.withValues(alpha: 0.25),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Harga satuan: ${CurrencyFormatter.formatRupiah(newUnitCost, decimalDigits: newUnitCost.isInteger ? 0 : 2)} / ${ing.baseUnit.dbValue}',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: AppColors.accent,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (delta != null && delta != Decimal.zero)
                      Text(
                        delta > Decimal.zero
                            ? 'Naik +${CurrencyFormatter.formatRupiah(delta, decimalDigits: delta.isInteger ? 0 : 2)}/${ing.baseUnit.dbValue} dari harga aktif'
                            : 'Turun -${CurrencyFormatter.formatRupiah(delta.abs(), decimalDigits: delta.isInteger ? 0 : 2)}/${ing.baseUnit.dbValue} dari harga aktif',
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontSize: 11,
                          color: delta > Decimal.zero
                              ? AppColors.danger
                              : AppColors.success,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 12),
            InkWell(
              key: const Key('purchase_date_button'),
              borderRadius: BorderRadius.circular(10),
              onTap: _isSaving ? null : _pickDate,
              child: InputDecorator(
                decoration: const InputDecoration(
                  labelText: 'Tanggal beli',
                  suffixIcon: Icon(
                    Icons.calendar_today_outlined,
                    size: 17,
                    color: AppColors.muted,
                  ),
                ),
                child: Text(_fmtDate(_purchasedAt)),
              ),
            ),
            if (isBackdated) ...[
              const SizedBox(height: 6),
              Text(
                'Tanggal lebih lama dari pembelian terakhir (${_fmtDate(ing.purchasedAt!)}). '
                'Tercatat di riwayat belanja tanpa menimpa harga terbaru untuk HPP.',
                style: theme.textTheme.bodySmall?.copyWith(
                  fontSize: 11,
                  color: AppColors.warningText,
                ),
              ),
            ],
            const SizedBox(height: 12),
            TextFormField(
              key: const Key('purchase_note_field'),
              controller: _noteController,
              enabled: !_isSaving,
              decoration: const InputDecoration(
                labelText: 'Catatan / supplier (opsional)',
                hintText: 'Mis. Agen Susu Bintaro / Nota #12',
              ),
            ),
            const SizedBox(height: 16),
            PrimaryButton(
              key: const Key('purchase_submit_button'),
              label: 'Simpan Pembelian',
              icon: Icons.check_rounded,
              isLoading: _isSaving,
              onPressed: _submit,
            ),
          ],
        ),
      ),
    );
  }
}
