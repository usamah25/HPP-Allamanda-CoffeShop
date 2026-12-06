import 'package:allamanda_hpp/core/errors/app_failure.dart';
import 'package:allamanda_hpp/core/formatters/currency_formatter.dart';
import 'package:allamanda_hpp/core/formatters/indonesian_number_parser.dart';
import 'package:allamanda_hpp/core/theme/app_colors.dart';
import 'package:allamanda_hpp/core/units/unit_converter.dart';
import 'package:allamanda_hpp/core/widgets/accent_title.dart';
import 'package:allamanda_hpp/core/widgets/app_buttons.dart';
import 'package:allamanda_hpp/core/widgets/bracket_card.dart';
import 'package:allamanda_hpp/core/widgets/editorial_primitives.dart';
import 'package:allamanda_hpp/core/widgets/editorial_selector.dart';
import 'package:allamanda_hpp/core/widgets/state_views.dart';
import 'package:allamanda_hpp/core/widgets/status_badge.dart';
import 'package:allamanda_hpp/features/ingredients/domain/ingredient_models.dart';
import 'package:allamanda_hpp/features/ingredients/presentation/ingredient_providers.dart';
import 'package:allamanda_hpp/features/recipes/domain/recipe_models.dart';
import 'package:allamanda_hpp/features/recipes/presentation/recipe_providers.dart';
import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Menu recipe editor with server-side material cost preview (US-401).
///
/// Zero cost arithmetic is performed in Dart; every cost comes directly from
/// `public.recipe_material_breakdown()` and is labeled explicitly as "Pratinjau".
class RecipeEditorScreen extends ConsumerStatefulWidget {
  const RecipeEditorScreen({
    super.key,
    required this.productId,
  });

  final String productId;

  @override
  ConsumerState<RecipeEditorScreen> createState() => _RecipeEditorScreenState();
}

class _RecipeEditorScreenState extends ConsumerState<RecipeEditorScreen> {
  bool _isMutating = false;
  AppFailure? _actionError;

  Future<void> _openItemDialog({
    required RecipeMaterialBreakdown breakdown,
    required List<Ingredient> allIngredients,
    RecipeLineCost? editingLine,
  }) async {
    final existingIds = breakdown.items.map((e) => e.ingredientId).toSet();
    final availableIngredients = editingLine != null
        ? allIngredients
            .where((i) => i.id == editingLine.ingredientId)
            .toList(growable: false)
        : allIngredients
            .where((i) => !i.isArchived && !existingIds.contains(i.id))
            .toList(growable: false);

    if (editingLine == null && availableIngredients.isEmpty) {
      setState(() {
        _actionError = const ValidationFailure(
          message: 'Tidak ada bahan aktif tambahan yang tersedia.',
          actionHint:
              'Tambahkan bahan baru pada tab Bahan jika ingin melengkapi resep ini.',
        );
      });
      return;
    }

    final result = await showDialog<_RecipeDialogResult>(
      context: context,
      builder: (_) => _RecipeItemDialog(
        availableIngredients: availableIngredients,
        editingLine: editingLine,
      ),
    );
    if (result == null) return;

    setState(() {
      _isMutating = true;
      _actionError = null;
    });
    try {
      await ref.read(recipeMutationsProvider).upsertItem(
            input: RecipeItemInput(
              productId: widget.productId,
              ingredientId: result.ingredientId,
              qtyInput: result.qtyInput,
              inputUnit: result.inputUnit,
            ),
            expectedBaseUnit: result.baseUnit,
          );
    } catch (error) {
      if (!mounted) return;
      setState(() => _actionError = AppErrorMapper.map(error));
    } finally {
      if (mounted) {
        setState(() => _isMutating = false);
      }
    }
  }

  Future<void> _confirmDeleteLine(RecipeLineCost line) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppColors.background,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.card),
        ),
        title: const Text('Hapus bahan dari resep?'),
        content: Text(
          'Bahan "${line.ingredientName}" akan dihapus dari resep menu ini. '
          'Riwayat perhitungan HPP lama tidak berubah.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Batal', style: TextStyle(color: AppColors.muted)),
          ),
          ElevatedButton(
            key: const Key('recipe_delete_confirm_button'),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    setState(() {
      _isMutating = true;
      _actionError = null;
    });
    try {
      await ref.read(recipeMutationsProvider).deleteItem(
            productId: widget.productId,
            ingredientId: line.ingredientId,
            recipeItemId: line.id,
          );
    } catch (error) {
      if (!mounted) return;
      setState(() => _actionError = AppErrorMapper.map(error));
    } finally {
      if (mounted) {
        setState(() => _isMutating = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final breakdownAsync = ref.watch(recipeBreakdownProvider(widget.productId));
    final ingredientsAsync = ref.watch(ingredientsProvider);
    final allIngredients =
        ingredientsAsync.asData?.value ?? const <Ingredient>[];

    return Scaffold(
      appBar: AppBar(
        leading: const EditorialBackButton(),
        title: const Text('Resep Menu'),
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(1),
          child: Divider(height: 1),
        ),
      ),
      body: breakdownAsync.when(
        loading: () => const AppLoadingView(message: 'Memuat pratinjau resep...'),
        error: (error, _) {
          final failure = AppErrorMapper.map(error);
          return AppErrorView(
            message: failure.message,
            actionHint: failure.actionHint,
            onRetry: () =>
                ref.invalidate(recipeBreakdownProvider(widget.productId)),
          );
        },
        data: (breakdown) {
          final theme = Theme.of(context);
          final yieldFormatted = CurrencyFormatter.formatDecimal(
            breakdown.yieldQty,
            maxFractionDigits: 4,
          );

          return RefreshIndicator(
            color: AppColors.accent,
            onRefresh: () async {
              ref.invalidate(recipeBreakdownProvider(widget.productId));
            },
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
              children: [
                AccentTitle(
                  prefix: 'Resep ',
                  accentWord: breakdown.productName,
                ),
                const SizedBox(height: 14),
                BracketCard(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      StatusBadge.overhead(
                        key: const Key('recipe_preview_badge'),
                        label: 'Pratinjau biaya bahan (server)',
                      ),
                      const SizedBox(height: 10),
                      SectionMicroLabel(
                        'Pratinjau biaya bahan per ${breakdown.yieldLabel}',
                      ),
                      const SizedBox(height: 4),
                      Text(
                        CurrencyFormatter.formatRupiah(
                          breakdown.materialPerUnit,
                          decimalDigits:
                              breakdown.materialPerUnit.isInteger ? 0 : 2,
                        ),
                        key: const Key('recipe_preview_per_unit'),
                        style: theme.textTheme.displayMedium?.copyWith(
                          color: AppColors.accent,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Total bahan per batch ($yieldFormatted ${breakdown.yieldLabel}): '
                        '${CurrencyFormatter.formatRupiah(breakdown.materialTotal, decimalDigits: breakdown.materialTotal.isInteger ? 0 : 2)}',
                        key: const Key('recipe_preview_batch_total'),
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Angka pratinjau dihitung langsung oleh server Postgres (termasuk susut bahan) '
                        'dan belum mencakup biaya tenaga kerja maupun overhead ABC.',
                        style: theme.textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                if (_actionError != null) ...[
                  const SizedBox(height: 14),
                  InlineErrorBanner(
                    message: _actionError!.message,
                    actionHint: _actionError!.actionHint,
                  ),
                ],
                const SizedBox(height: 14),
                PrimaryButton(
                  key: const Key('recipe_add_ingredient_button'),
                  label: 'Tambah Bahan ke Resep',
                  isLoading: _isMutating,
                  onPressed: () => _openItemDialog(
                    breakdown: breakdown,
                    allIngredients: allIngredients,
                  ),
                ),
                const SizedBox(height: 22),
                if (breakdown.isEmpty)
                  const AppEmptyView(
                    icon: Icons.receipt_long_outlined,
                    title: 'Resep masih kosong',
                    description:
                        'Resep minimal memiliki 1 bahan baku agar HPP menu ini dapat dihitung.',
                  )
                else ...[
                  SectionMicroLabel(
                    'Daftar takaran (${breakdown.items.length} bahan)',
                  ),
                  const SizedBox(height: 4),
                  for (var i = 0; i < breakdown.items.length; i++)
                    _RecipeLineRow(
                      line: breakdown.items[i],
                      showDivider: i < breakdown.items.length - 1,
                      onEdit: _isMutating
                          ? null
                          : () => _openItemDialog(
                                breakdown: breakdown,
                                allIngredients: allIngredients,
                                editingLine: breakdown.items[i],
                              ),
                      onDelete: _isMutating
                          ? null
                          : () => _confirmDeleteLine(breakdown.items[i]),
                    ),
                ],
              ],
            ),
          );
        },
      ),
    );
  }
}

class _RecipeLineRow extends StatelessWidget {
  const _RecipeLineRow({
    required this.line,
    required this.showDivider,
    required this.onEdit,
    required this.onDelete,
  });

  final RecipeLineCost line;
  final bool showDivider;
  final VoidCallback? onEdit;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final qtyText =
        '${CurrencyFormatter.formatDecimal(line.qtyBase, maxFractionDigits: 4)} ${line.baseUnit.dbValue}';
    final wastePercent = IndonesianNumberParser.wasteFractionToPercent(
      line.wastePct,
    );
    final unitCostText = CurrencyFormatter.formatRupiah(
      line.unitCost,
      decimalDigits: line.unitCost.isInteger ? 0 : 2,
    );
    final lineCostText = CurrencyFormatter.formatRupiah(
      line.lineCost,
      decimalDigits: line.lineCost.isInteger ? 0 : 2,
    );

    return Container(
      padding: const EdgeInsets.symmetric(vertical: 14),
      decoration: BoxDecoration(
        border: showDivider
            ? const Border(bottom: BorderSide(color: AppColors.line))
            : null,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(line.ingredientName, style: theme.textTheme.titleMedium),
                    const SizedBox(height: 2),
                    Text(
                      '$qtyText  ·  $unitCostText/${line.baseUnit.dbValue}',
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              Text(
                lineCostText,
                style: theme.textTheme.titleMedium?.copyWith(
                  color: AppColors.accent,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    if (wastePercent > Decimal.zero)
                      StatusBadge.inactive(
                        label:
                            'Susut ${CurrencyFormatter.formatDecimal(wastePercent)}%',
                      ),
                    line.isEstimate
                        ? StatusBadge.estimate()
                        : StatusBadge.actual(),
                    if (line.isArchived)
                      StatusBadge.inactive(label: 'Bahan terarsip'),
                  ],
                ),
              ),
              IconButton(
                key: Key('recipe_edit_${line.ingredientId}'),
                tooltip: 'Ubah takaran',
                constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
                onPressed: onEdit,
                icon: const Icon(Icons.edit_outlined, size: 19),
              ),
              IconButton(
                key: Key('recipe_delete_${line.ingredientId}'),
                tooltip: 'Hapus bahan dari resep',
                constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
                onPressed: onDelete,
                icon: const Icon(
                  Icons.delete_outline,
                  size: 19,
                  color: AppColors.danger,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

@immutable
class _RecipeDialogResult {
  const _RecipeDialogResult({
    required this.ingredientId,
    required this.baseUnit,
    required this.qtyInput,
    required this.inputUnit,
  });

  final String ingredientId;
  final BaseUnit baseUnit;
  final Decimal qtyInput;
  final InputUnit inputUnit;
}

class _RecipeItemDialog extends StatefulWidget {
  const _RecipeItemDialog({
    required this.availableIngredients,
    this.editingLine,
  });

  final List<Ingredient> availableIngredients;
  final RecipeLineCost? editingLine;

  @override
  State<_RecipeItemDialog> createState() => _RecipeItemDialogState();
}

class _RecipeItemDialogState extends State<_RecipeItemDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _qtyController;
  late String _selectedIngredientId;
  late BaseUnit _selectedBaseUnit;
  late InputUnit _selectedInputUnit;

  @override
  void initState() {
    super.initState();
    final editing = widget.editingLine;
    if (editing != null) {
      _selectedIngredientId = editing.ingredientId;
      _selectedBaseUnit = editing.baseUnit;
      _selectedInputUnit = _defaultInputUnitFor(editing.baseUnit);
      _qtyController = TextEditingController(
        text: CurrencyFormatter.formatDecimal(
          editing.qtyBase,
          maxFractionDigits: 4,
        ),
      );
    } else {
      final first = widget.availableIngredients.first;
      _selectedIngredientId = first.id;
      _selectedBaseUnit = first.baseUnit;
      _selectedInputUnit = _defaultInputUnitFor(first.baseUnit);
      _qtyController = TextEditingController();
    }
  }

  @override
  void dispose() {
    _qtyController.dispose();
    super.dispose();
  }

  InputUnit _defaultInputUnitFor(BaseUnit base) {
    return switch (base) {
      BaseUnit.g => InputUnit.g,
      BaseUnit.ml => InputUnit.ml,
      BaseUnit.pcs => InputUnit.pcs,
    };
  }

  List<InputUnit> _compatibleUnits(BaseUnit base) {
    return switch (base) {
      BaseUnit.g => const [InputUnit.g, InputUnit.kg],
      BaseUnit.ml => const [InputUnit.ml, InputUnit.l],
      BaseUnit.pcs => const [InputUnit.pcs],
    };
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final editing = widget.editingLine;
    final units = _compatibleUnits(_selectedBaseUnit);
    final parsedQty = IndonesianNumberParser.tryParse(_qtyController.text);
    final convertedCaption = (parsedQty != null && parsedQty > Decimal.zero)
        ? (() {
            final conv = UnitConverter.toBaseUnit(
              quantity: parsedQty,
              fromUnit: _selectedInputUnit,
            );
            return 'Tersimpan sebagai: '
                '${CurrencyFormatter.formatDecimal(conv.quantityBase, maxFractionDigits: 4)} '
                '${conv.baseUnit.dbValue}';
          })()
        : null;

    return AlertDialog(
      backgroundColor: AppColors.background,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.card),
      ),
      title: Text(editing == null ? 'Tambah Bahan Resep' : 'Ubah Takaran'),
      content: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (editing != null)
                Text(editing.ingredientName, style: theme.textTheme.titleMedium)
              else ...[
                Text('Pilih bahan baku', style: theme.textTheme.bodySmall),
                const SizedBox(height: 6),
                EditorialSelectorField<String>(
                  key: const Key('recipe_ingredient_dropdown'),
                  value: _selectedIngredientId,
                  labelText: 'Pilih bahan baku',
                  sheetTitle: 'Pilih Bahan untuk Resep',
                  searchHint: 'Cari kopi, susu, gula, cireng...',
                  leadingIcon: Icons.inventory_2_outlined,
                  options: [
                    for (final ing in widget.availableIngredients)
                      EditorialOption<String>(
                        value: ing.id,
                        label: '${ing.name} (${ing.baseUnit.dbValue})',
                        subtitle:
                            '${CurrencyFormatter.formatRupiah(ing.unitCostPerBase, decimalDigits: ing.unitCostPerBase.isInteger ? 0 : 2)} / ${ing.baseUnit.dbValue}',
                        badge: ing.categoryName,
                      ),
                  ],
                  onChanged: (value) {
                    if (value == null) return;
                    final chosen = widget.availableIngredients
                        .firstWhere((i) => i.id == value);
                    setState(() {
                      _selectedIngredientId = chosen.id;
                      _selectedBaseUnit = chosen.baseUnit;
                      _selectedInputUnit = _defaultInputUnitFor(chosen.baseUnit);
                    });
                  },
                ),
              ],
              const SizedBox(height: 12),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    flex: 3,
                    child: TextFormField(
                      key: const Key('recipe_qty_field'),
                      controller: _qtyController,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      onChanged: (_) => setState(() {}),
                      decoration: const InputDecoration(
                        labelText: 'Takaran',
                        hintText: 'Mis. 18 atau 0,5',
                      ),
                      validator: (value) {
                        final parsed =
                            IndonesianNumberParser.tryParse(value ?? '');
                        if (parsed == null || parsed <= Decimal.zero) {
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
                      key: const Key('recipe_unit_dropdown'),
                      value: _selectedInputUnit,
                      labelText: 'Satuan',
                      sheetTitle: 'Pilih Satuan Takaran',
                      searchable: false,
                      compact: true,
                      options: [
                        for (final unit in units)
                          EditorialOption<InputUnit>(
                            value: unit,
                            label: unit.symbol,
                            subtitle: unit.label,
                          ),
                      ],
                      onChanged: (value) {
                        if (value != null) {
                          setState(() => _selectedInputUnit = value);
                        }
                      },
                    ),
                  ),
                ],
              ),
              if (convertedCaption != null) ...[
                const SizedBox(height: 8),
                Text(convertedCaption, style: theme.textTheme.bodySmall),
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
          key: const Key('recipe_save_button'),
          onPressed: () {
            if (!(_formKey.currentState?.validate() ?? false)) return;
            final qty = IndonesianNumberParser.tryParse(_qtyController.text)!;
            Navigator.of(context).pop(
              _RecipeDialogResult(
                ingredientId: _selectedIngredientId,
                baseUnit: _selectedBaseUnit,
                qtyInput: qty,
                inputUnit: _selectedInputUnit,
              ),
            );
          },
          child: const Text('Simpan'),
        ),
      ],
    );
  }
}
