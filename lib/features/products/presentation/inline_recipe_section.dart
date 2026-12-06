import 'package:allamanda_hpp/core/formatters/currency_formatter.dart';
import 'package:allamanda_hpp/core/formatters/indonesian_number_parser.dart';
import 'package:allamanda_hpp/core/theme/app_colors.dart';
import 'package:allamanda_hpp/core/units/unit_converter.dart';
import 'package:allamanda_hpp/core/widgets/app_buttons.dart';
import 'package:allamanda_hpp/core/widgets/editorial_selector.dart';
import 'package:allamanda_hpp/features/ingredients/domain/ingredient_models.dart';
import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';

/// Immutable draft recipe ingredient line edited directly inside `ProductFormScreen`.
@immutable
class DraftRecipeIngredient {
  const DraftRecipeIngredient({
    this.recipeItemId,
    required this.ingredientId,
    required this.ingredientName,
    required this.baseUnit,
    required this.qtyInput,
    required this.inputUnit,
    required this.unitCostPerBase,
    required this.wastePct,
  });

  final String? recipeItemId;
  final String ingredientId;
  final String ingredientName;
  final BaseUnit baseUnit;
  final Decimal qtyInput;
  final InputUnit inputUnit;
  final Decimal unitCostPerBase;
  final Decimal wastePct;

  Decimal get qtyBase =>
      UnitConverter.toBaseUnit(quantity: qtyInput, fromUnit: inputUnit)
          .quantityBase;

  /// Display-only exact `Decimal` preview matching `qty / (1 - waste) * unitCost`.
  /// Official HPP is always computed server-side by `public.hpp_calculate()`.
  Decimal get previewCost {
    final denom = Decimal.one - wastePct;
    if (denom <= Decimal.zero) return Decimal.zero;
    final grossQty = (qtyBase / denom).toDecimal(scaleOnInfinitePrecision: 8);
    return grossQty * unitCostPerBase;
  }

  DraftRecipeIngredient copyWith({
    Decimal? qtyInput,
    InputUnit? inputUnit,
  }) {
    return DraftRecipeIngredient(
      recipeItemId: recipeItemId,
      ingredientId: ingredientId,
      ingredientName: ingredientName,
      baseUnit: baseUnit,
      qtyInput: qtyInput ?? this.qtyInput,
      inputUnit: inputUnit ?? this.inputUnit,
      unitCostPerBase: unitCostPerBase,
      wastePct: wastePct,
    );
  }
}

/// Inline recipe builder displayed inside `Tambah Menu` / `Ubah Menu`.
class InlineRecipeSection extends StatelessWidget {
  const InlineRecipeSection({
    super.key,
    required this.lines,
    required this.allIngredients,
    required this.yieldQty,
    required this.yieldLabel,
    required this.enabled,
    required this.onAddLine,
    required this.onEditLine,
    required this.onRemoveLine,
  });

  final List<DraftRecipeIngredient> lines;
  final List<Ingredient> allIngredients;
  final Decimal yieldQty;
  final String yieldLabel;
  final bool enabled;
  final ValueChanged<DraftRecipeIngredient> onAddLine;
  final void Function(int index, DraftRecipeIngredient updated) onEditLine;
  final ValueChanged<int> onRemoveLine;

  Future<void> _openPicker(
    BuildContext context, {
    int? editIndex,
  }) async {
    final existing = editIndex != null ? lines[editIndex] : null;
    final usedIds = lines.map((l) => l.ingredientId).toSet();
    final candidates = existing != null
        ? allIngredients
            .where((i) => i.id == existing.ingredientId)
            .toList(growable: false)
        : allIngredients
            .where((i) => !i.isArchived && !usedIds.contains(i.id))
            .toList(growable: false);

    if (existing == null && candidates.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Semua bahan aktif sudah masuk resep, atau tambahkan bahan baru terlebih dahulu di tab Bahan.',
          ),
        ),
      );
      return;
    }

    final picked = await showDialog<DraftRecipeIngredient>(
      context: context,
      builder: (_) => _InlineRecipeLineDialog(
        candidates: candidates,
        existing: existing,
      ),
    );
    if (picked == null) return;
    if (editIndex != null) {
      onEditLine(editIndex, picked);
    } else {
      onAddLine(picked);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final activeCount = allIngredients.where((i) => !i.isArchived).length;
    final totalBatch = lines.fold<Decimal>(
      Decimal.zero,
      (sum, l) => sum + l.previewCost,
    );
    final safeYield = yieldQty > Decimal.zero ? yieldQty : Decimal.one;
    final perUnit =
        (totalBatch / safeYield).toDecimal(scaleOnInfinitePrecision: 4);
    final safeLabel =
        yieldLabel.trim().isEmpty ? 'unit' : yieldLabel.trim();

    return Container(
      key: const Key('product_inline_recipe_section'),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.menu_book_outlined,
                size: 18,
                color: AppColors.accent,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Resep & Komposisi Bahan',
                  style: theme.textTheme.titleMedium,
                ),
              ),
              if (lines.isNotEmpty)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.accentSurface,
                    borderRadius: BorderRadius.circular(99),
                    border: Border.all(
                      color: AppColors.accent.withValues(alpha: 0.3),
                    ),
                  ),
                  child: Text(
                    '${lines.length} bahan',
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: AppColors.accent,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'Langsung isi takaran bahan menu (mis. kopi 18 g, susu 120 ml, atau cireng 150 g). '
            'Harga terhubung otomatis ke tab Bahan.',
            style: theme.textTheme.bodySmall?.copyWith(fontSize: 11.5),
          ),
          if (lines.isNotEmpty) ...[
            const SizedBox(height: 12),
            Container(
              decoration: BoxDecoration(
                color: AppColors.background,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: AppColors.line),
              ),
              child: Column(
                children: [
                  for (var i = 0; i < lines.length; i++)
                    Container(
                      key: Key('inline_recipe_row_${lines[i].ingredientId}'),
                      padding: const EdgeInsets.fromLTRB(12, 9, 4, 9),
                      decoration: BoxDecoration(
                        border: i < lines.length - 1
                            ? const Border(
                                bottom: BorderSide(color: AppColors.line),
                              )
                            : null,
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  lines[i].ingredientName,
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                                const SizedBox(height: 1),
                                Text(
                                  '${CurrencyFormatter.formatDecimal(lines[i].qtyInput, maxFractionDigits: 4)} ${lines[i].inputUnit.symbol}'
                                  '${lines[i].wastePct > Decimal.zero ? ' · susut ${CurrencyFormatter.formatDecimal(IndonesianNumberParser.wasteFractionToPercent(lines[i].wastePct))}%' : ''}',
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    fontSize: 11.5,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Text(
                            CurrencyFormatter.formatRupiah(
                              lines[i].previewCost,
                            ),
                            style: theme.textTheme.bodyMedium?.copyWith(
                              fontWeight: FontWeight.w600,
                              color: AppColors.ink,
                            ),
                          ),
                          IconButton(
                            tooltip: 'Ubah takaran',
                            constraints: const BoxConstraints(
                              minWidth: 34,
                              minHeight: 34,
                            ),
                            padding: EdgeInsets.zero,
                            onPressed: enabled
                                ? () => _openPicker(context, editIndex: i)
                                : null,
                            icon: const Icon(
                              Icons.edit_outlined,
                              size: 16,
                              color: AppColors.muted,
                            ),
                          ),
                          IconButton(
                            key: Key(
                              'inline_recipe_remove_${lines[i].ingredientId}',
                            ),
                            tooltip: 'Hapus bahan',
                            constraints: const BoxConstraints(
                              minWidth: 34,
                              minHeight: 34,
                            ),
                            padding: EdgeInsets.zero,
                            onPressed: enabled ? () => onRemoveLine(i) : null,
                            icon: const Icon(
                              Icons.close_rounded,
                              size: 17,
                              color: AppColors.danger,
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  safeYield == Decimal.one
                      ? 'Pratinjau bahan / $safeLabel'
                      : 'Pratinjau bahan / $safeLabel (batch ${CurrencyFormatter.formatRupiah(totalBatch)})',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: AppColors.ink,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                Text(
                  CurrencyFormatter.formatRupiah(perUnit),
                  key: const Key('inline_recipe_preview_total'),
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: AppColors.accent,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ],
          const SizedBox(height: 10),
          if (activeCount == 0 && lines.isEmpty)
            Text(
              'Belum ada data bahan baku. Anda tetap bisa menyimpan menu dulu, '
              'lalu tambahkan bahan di tab Bahan kapan saja.',
              style: theme.textTheme.bodySmall?.copyWith(
                fontSize: 11.5,
                fontStyle: FontStyle.italic,
              ),
            )
          else
            SecondaryButton(
              key: const Key('product_inline_recipe_add_btn'),
              label: lines.isEmpty
                  ? '+ Tambah Bahan ke Resep'
                  : '+ Tambah Bahan Lain',
              onPressed: enabled ? () => _openPicker(context) : null,
            ),
        ],
      ),
    );
  }
}

class _InlineRecipeLineDialog extends StatefulWidget {
  const _InlineRecipeLineDialog({
    required this.candidates,
    this.existing,
  });

  final List<Ingredient> candidates;
  final DraftRecipeIngredient? existing;

  @override
  State<_InlineRecipeLineDialog> createState() =>
      _InlineRecipeLineDialogState();
}

class _InlineRecipeLineDialogState extends State<_InlineRecipeLineDialog> {
  final _formKey = GlobalKey<FormState>();
  final _qtyController = TextEditingController();

  String? _selectedIngredientId;
  late BaseUnit _baseUnit;
  late InputUnit _inputUnit;

  @override
  void initState() {
    super.initState();
    final ex = widget.existing;
    if (ex != null) {
      _selectedIngredientId = ex.ingredientId;
      _baseUnit = ex.baseUnit;
      _inputUnit = ex.inputUnit;
      _qtyController.text = CurrencyFormatter.formatDecimal(
        ex.qtyInput,
        maxFractionDigits: 4,
      );
    } else {
      final first = widget.candidates.first;
      _selectedIngredientId = first.id;
      _baseUnit = first.baseUnit;
      _inputUnit = _defaultUnit(first.baseUnit);
    }
  }

  @override
  void dispose() {
    _qtyController.dispose();
    super.dispose();
  }

  InputUnit _defaultUnit(BaseUnit b) => switch (b) {
        BaseUnit.g => InputUnit.g,
        BaseUnit.ml => InputUnit.ml,
        BaseUnit.pcs => InputUnit.pcs,
      };

  Ingredient? get _selectedIngredient {
    for (final c in widget.candidates) {
      if (c.id == _selectedIngredientId) return c;
    }
    return null;
  }

  void _submit() {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final qty = IndonesianNumberParser.tryParse(_qtyController.text);
    if (qty == null || qty <= Decimal.zero) return;

    final ex = widget.existing;
    if (ex != null) {
      Navigator.of(context).pop(
        ex.copyWith(qtyInput: qty, inputUnit: _inputUnit),
      );
      return;
    }

    final ing = _selectedIngredient;
    if (ing == null) return;
    Navigator.of(context).pop(
      DraftRecipeIngredient(
        ingredientId: ing.id,
        ingredientName: ing.name,
        baseUnit: ing.baseUnit,
        qtyInput: qty,
        inputUnit: _inputUnit,
        unitCostPerBase: ing.unitCostPerBase,
        wastePct: ing.wastePct,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ex = widget.existing;
    final ing = _selectedIngredient;
    final allowedUnits = InputUnit.values
        .where((u) => u.baseUnit == _baseUnit)
        .toList(growable: false);
    final parsedQty = IndonesianNumberParser.tryParse(_qtyController.text);
    final unitCost = ex?.unitCostPerBase ?? ing?.unitCostPerBase ?? Decimal.zero;
    final waste = ex?.wastePct ?? ing?.wastePct ?? Decimal.zero;

    String? costCaption;
    if (parsedQty != null && parsedQty > Decimal.zero) {
      final conv = UnitConverter.toBaseUnit(
        quantity: parsedQty,
        fromUnit: _inputUnit,
      );
      final denom = Decimal.one - waste;
      final gross = denom > Decimal.zero
          ? (conv.quantityBase / denom).toDecimal(scaleOnInfinitePrecision: 8)
          : conv.quantityBase;
      final est = gross * unitCost;
      costCaption =
          '≈ ${CurrencyFormatter.formatRupiah(est)} '
          '(${CurrencyFormatter.formatDecimal(conv.quantityBase, maxFractionDigits: 4)} ${conv.baseUnit.dbValue})';
    }

    return AlertDialog(
      backgroundColor: AppColors.background,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: Text(ex == null ? 'Tambah Bahan Resep' : 'Ubah Takaran'),
      content: SizedBox(
        width: 380,
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (ex != null)
                Text(ex.ingredientName, style: theme.textTheme.titleMedium)
              else
                EditorialSelectorField<String>(
                  key: const Key('inline_recipe_ingredient_selector'),
                  value: _selectedIngredientId,
                  labelText: 'Bahan baku',
                  sheetTitle: 'Pilih Bahan Baku',
                  searchHint: 'Cari kopi, susu, gula, cireng...',
                  leadingIcon: Icons.inventory_2_outlined,
                  options: [
                    for (final c in widget.candidates)
                      EditorialOption<String>(
                        value: c.id,
                        label: c.name,
                        subtitle:
                            '${CurrencyFormatter.formatRupiah(c.unitCostPerBase, decimalDigits: c.unitCostPerBase.isInteger ? 0 : 2)} / ${c.baseUnit.dbValue}',
                        badge: c.categoryName,
                      ),
                  ],
                  onChanged: (val) {
                    if (val == null) return;
                    final chosen = widget.candidates
                        .firstWhere((c) => c.id == val);
                    setState(() {
                      _selectedIngredientId = chosen.id;
                      _baseUnit = chosen.baseUnit;
                      _inputUnit = _defaultUnit(chosen.baseUnit);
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
                      key: const Key('inline_recipe_qty_field'),
                      controller: _qtyController,
                      autofocus: ex != null,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      onChanged: (_) => setState(() {}),
                      decoration: const InputDecoration(
                        labelText: 'Takaran',
                        hintText: 'Mis. 18 atau 120',
                      ),
                      validator: (v) {
                        final p = IndonesianNumberParser.tryParse(v ?? '');
                        if (p == null || p <= Decimal.zero) {
                          return 'Harus > 0';
                        }
                        return null;
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    flex: 2,
                    child: EditorialSelectorField<InputUnit>(
                      key: const Key('inline_recipe_unit_selector'),
                      value: _inputUnit,
                      labelText: 'Satuan',
                      sheetTitle: 'Satuan Takaran',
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
                      onChanged: (v) {
                        if (v != null) setState(() => _inputUnit = v);
                      },
                    ),
                  ),
                ],
              ),
              if (costCaption != null) ...[
                const SizedBox(height: 10),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.accentSurface,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    'Pratinjau biaya: $costCaption',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: AppColors.accent,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Batal', style: TextStyle(color: AppColors.muted)),
        ),
        ElevatedButton(
          key: const Key('inline_recipe_save_btn'),
          onPressed: _submit,
          child: Text(ex == null ? 'Tambahkan' : 'Simpan'),
        ),
      ],
    );
  }
}
