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
import 'package:allamanda_hpp/core/widgets/state_views.dart';
import 'package:allamanda_hpp/core/widgets/status_badge.dart';
import 'package:allamanda_hpp/features/ingredients/data/ingredient_purchase_repository.dart';
import 'package:allamanda_hpp/features/ingredients/domain/ingredient_models.dart';
import 'package:allamanda_hpp/features/ingredients/presentation/ingredient_providers.dart';
import 'package:allamanda_hpp/features/ingredients/presentation/record_purchase_sheet.dart';
import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

enum _BahanSegment { catalog, purchases }

/// Tab 2 (`Bahan`): Ingredient catalog + repeat ingredient purchase log.
class IngredientsScreen extends ConsumerStatefulWidget {
  const IngredientsScreen({super.key});

  @override
  ConsumerState<IngredientsScreen> createState() => _IngredientsScreenState();
}

class _IngredientsScreenState extends ConsumerState<IngredientsScreen> {
  final _searchController = TextEditingController();
  String _searchQuery = '';
  String? _selectedCategoryId;
  bool _showArchived = false;
  _BahanSegment _segment = _BahanSegment.catalog;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _openRecordPurchase(List<Ingredient> items) async {
    final saved = await showRecordIngredientPurchaseSheet(
      context,
      ingredients: items,
    );
    if (saved && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Pembelian bahan dicatat. Harga terbaru otomatis dipakai untuk HPP.',
          ),
        ),
      );
    }
  }

  Future<void> _confirmDeletePurchase(IngredientPurchaseRecord rec) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        backgroundColor: AppColors.background,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.card),
        ),
        title: const Text('Hapus catatan pembelian?'),
        content: Text(
          'Pembelian ${rec.ingredientName ?? 'bahan'} '
          '(${CurrencyFormatter.formatDecimal(rec.qtyInput, maxFractionDigits: 4)} ${rec.unitInput}, '
          '${CurrencyFormatter.formatRupiah(rec.totalPrice)}) akan dihapus dari riwayat belanja.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogCtx).pop(false),
            child: const Text('Batal', style: TextStyle(color: AppColors.muted)),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(dialogCtx).pop(true),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await ref.read(ingredientPurchaseActionsProvider).delete(
            purchaseId: rec.id,
            ingredientId: rec.ingredientId,
          );
    } catch (e) {
      if (!mounted) return;
      final f = AppErrorMapper.map(e);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(f.message)),
      );
    }
  }

  String _fmtDate(DateTime d) {
    final dd = d.day.toString().padLeft(2, '0');
    final mm = d.month.toString().padLeft(2, '0');
    return '$dd/$mm/${d.year}';
  }

  @override
  Widget build(BuildContext context) {
    final ingredientsAsync = ref.watch(ingredientsProvider);
    final categoriesAsync = ref.watch(ingredientCategoriesProvider);
    final categories = categoriesAsync.asData?.value ?? const <IngredientCategory>[];
    final allIngredients = ingredientsAsync.asData?.value ?? const <Ingredient>[];
    final activeIngredients =
        allIngredients.where((i) => !i.isArchived).toList(growable: false);
    final period = ref.watch(selectedPeriodProvider);
    final purchaseSummary =
        ref.watch(periodIngredientPurchaseSummaryProvider).asData?.value;

    return RefreshIndicator(
      color: AppColors.accent,
      onRefresh: () async {
        ref.invalidate(periodIngredientPurchasesProvider);
        ref.invalidate(periodIngredientPurchaseSummaryProvider);
        await Future.wait([
          ref.read(ingredientsProvider.notifier).reload(),
          ref.read(ingredientCategoriesProvider.notifier).reload(),
        ]);
      },
      child: ListView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              const Expanded(
                child: AccentTitle(prefix: 'Daftar ', accentWord: 'Bahan'),
              ),
              SecondaryButton(
                key: const Key('ingredients_categories_button'),
                label: 'Kategori',
                expand: false,
                onPressed: () => context.push(AppRoutes.ingredientCategories),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          // 2-segment toggle: Daftar Bahan | Riwayat Belanja
          Row(
            children: [
              Expanded(
                child: _SegmentPill(
                  key: const Key('ingredients_seg_catalog'),
                  label: 'Daftar Bahan (${activeIngredients.length})',
                  selected: _segment == _BahanSegment.catalog,
                  onTap: () => setState(() => _segment = _BahanSegment.catalog),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _SegmentPill(
                  key: const Key('ingredients_seg_purchases'),
                  label: purchaseSummary != null &&
                          purchaseSummary.purchaseCount > 0
                      ? 'Riwayat Belanja (${purchaseSummary.purchaseCount})'
                      : 'Riwayat Belanja',
                  selected: _segment == _BahanSegment.purchases,
                  onTap: () =>
                      setState(() => _segment = _BahanSegment.purchases),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          if (_segment == _BahanSegment.purchases) ...[
            const PeriodSelectorBar(),
            const SizedBox(height: 12),
            BracketCard(
              key: const Key('ingredients_purchase_summary_card'),
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SectionMicroLabel(
                    'Belanja bahan ${formatPeriodShortIndonesian(period)}',
                  ),
                  const SizedBox(height: 6),
                  Text(
                    CurrencyFormatter.formatRupiah(
                      purchaseSummary?.totalSpent ?? Decimal.zero,
                    ),
                    key: const Key('ingredients_purchase_total'),
                    style: Theme.of(context).textTheme.displayMedium?.copyWith(
                          color: AppColors.accent,
                        ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    purchaseSummary == null || purchaseSummary.isEmpty
                        ? 'Belum ada pembelian bahan dicatat pada bulan ini.'
                        : '${purchaseSummary.purchaseCount} pembelian · ${purchaseSummary.distinctIngredients} jenis bahan · Terpisah dari biaya operasional',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            PrimaryButton(
              key: const Key('ingredients_record_purchase_button'),
              icon: Icons.add_shopping_cart_rounded,
              label: 'Catat Pembelian Bahan',
              onPressed: activeIngredients.isEmpty
                  ? null
                  : () => _openRecordPurchase(allIngredients),
            ),
            const SizedBox(height: 16),
            _buildPurchasesList(context, period, allIngredients),
          ] else ...[
            PrimaryButton(
              key: const Key('ingredients_add_button'),
              label: 'Tambah Bahan Baku',
              icon: Icons.add,
              onPressed: () => context.push(AppRoutes.ingredientCreate),
            ),
            if (activeIngredients.isNotEmpty) ...[
              const SizedBox(height: 8),
              SecondaryButton(
                key: const Key('ingredients_record_purchase_button'),
                label: 'Catat Pembelian (Restock)',
                onPressed: () => _openRecordPurchase(allIngredients),
              ),
            ],
            const SizedBox(height: AppSpacing.md),
            TextField(
              key: const Key('ingredients_search_field'),
              controller: _searchController,
              onChanged: (value) =>
                  setState(() => _searchQuery = value.trim().toLowerCase()),
              decoration: InputDecoration(
                hintText: 'Cari nama bahan...',
                prefixIcon:
                    const Icon(Icons.search, size: 20, color: AppColors.muted),
                suffixIcon: _searchQuery.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'Hapus pencarian',
                        constraints:
                            const BoxConstraints(minWidth: 44, minHeight: 44),
                        onPressed: () {
                          _searchController.clear();
                          setState(() => _searchQuery = '');
                        },
                        icon: const Icon(
                          Icons.close,
                          size: 18,
                          color: AppColors.muted,
                        ),
                      ),
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  _FilterChipButton(
                    label: 'Semua',
                    selected: _selectedCategoryId == null,
                    onTap: () => setState(() => _selectedCategoryId = null),
                  ),
                  for (final category in categories) ...[
                    const SizedBox(width: AppSpacing.sm),
                    _FilterChipButton(
                      label: category.name,
                      selected: _selectedCategoryId == category.id,
                      onTap: () =>
                          setState(() => _selectedCategoryId = category.id),
                    ),
                  ],
                  const SizedBox(width: AppSpacing.sm),
                  _FilterChipButton(
                    key: const Key('ingredients_archived_filter'),
                    label: _showArchived ? 'Sembunyikan Arsip' : 'Tampilkan Arsip',
                    selected: _showArchived,
                    onTap: () => setState(() => _showArchived = !_showArchived),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            ingredientsAsync.when(
              loading: () =>
                  const AppLoadingView(message: 'Memuat daftar bahan...'),
              error: (error, _) {
                final failure = AppErrorMapper.map(error);
                return AppErrorView(
                  message: failure.message,
                  actionHint: failure.actionHint,
                  onRetry: () => ref.read(ingredientsProvider.notifier).reload(),
                );
              },
              data: (items) {
                if (items.isEmpty) {
                  return AppEmptyView(
                    icon: Icons.inventory_2_outlined,
                    title: 'Belum ada bahan baku',
                    description:
                        'Mulai dari kondisi kosong dengan menambahkan bahan pertama '
                        '(mis. Kopi biji, Susu, Gula aren, atau Cup satuan pcs).',
                    actionLabel: 'Tambah Bahan Pertama',
                    onAction: () => context.push(AppRoutes.ingredientCreate),
                  );
                }

                final filtered = items.where((item) {
                  if (!_showArchived && item.isArchived) return false;
                  if (_selectedCategoryId != null &&
                      item.categoryId != _selectedCategoryId) {
                    return false;
                  }
                  if (_searchQuery.isNotEmpty &&
                      !item.name.toLowerCase().contains(_searchQuery)) {
                    return false;
                  }
                  return true;
                }).toList(growable: false);

                if (filtered.isEmpty) {
                  return const AppEmptyView(
                    icon: Icons.filter_list_off_outlined,
                    title: 'Tidak ada bahan yang cocok',
                    description:
                        'Ubah kata kunci pencarian, kategori, atau aktifkan tampilan arsip.',
                  );
                }

                return Column(
                  children: [
                    for (var i = 0; i < filtered.length; i++)
                      _IngredientRow(
                        ingredient: filtered[i],
                        showDivider: i < filtered.length - 1,
                        onTap: () => context.push(
                          AppRoutes.ingredientDetail(filtered[i].id),
                        ),
                      ),
                  ],
                );
              },
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildPurchasesList(
    BuildContext context,
    DateTime period,
    List<Ingredient> allIngredients,
  ) {
    final theme = Theme.of(context);
    final purchasesAsync = ref.watch(periodIngredientPurchasesProvider);
    return purchasesAsync.when(
      loading: () =>
          const AppLoadingView(message: 'Memuat riwayat belanja bahan...'),
      error: (err, _) {
        final f = AppErrorMapper.map(err);
        return AppErrorView(
          message: f.message,
          actionHint: f.actionHint,
          onRetry: () => ref.invalidate(periodIngredientPurchasesProvider),
        );
      },
      data: (rows) {
        if (rows.isEmpty) {
          return AppEmptyView(
            icon: Icons.shopping_bag_outlined,
            title: 'Belum ada pembelian bahan',
            description:
                'Catat setiap kali Anda belanja susu, kopi, cireng, atau kemasan '
                'di ${formatPeriodIndonesian(period)}. Harga terbaru otomatis memperbarui HPP.',
            actionLabel: allIngredients.any((i) => !i.isArchived)
                ? 'Catat Pembelian'
                : null,
            onAction: allIngredients.any((i) => !i.isArchived)
                ? () => _openRecordPurchase(allIngredients)
                : null,
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SectionMicroLabel('${rows.length} catatan pembelian'),
            const SizedBox(height: 6),
            for (var i = 0; i < rows.length; i++)
              Container(
                key: Key('purchase_row_${rows[i].id}'),
                padding: const EdgeInsets.symmetric(vertical: 12),
                decoration: BoxDecoration(
                  border: i < rows.length - 1
                      ? const Border(bottom: BorderSide(color: AppColors.line))
                      : null,
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            rows[i].ingredientName ?? 'Bahan baku',
                            style: theme.textTheme.titleMedium,
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${_fmtDate(rows[i].purchasedAt)} · '
                            '${CurrencyFormatter.formatDecimal(rows[i].qtyInput, maxFractionDigits: 4)} ${rows[i].unitInput} '
                            '(${CurrencyFormatter.formatRupiah(rows[i].unitCostPerBase, decimalDigits: rows[i].unitCostPerBase.isInteger ? 0 : 2)}/${rows[i].baseUnit.dbValue})',
                            style: theme.textTheme.bodySmall,
                          ),
                          if (rows[i].sourceNote != null &&
                              rows[i].sourceNote!.trim().isNotEmpty) ...[
                            const SizedBox(height: 2),
                            Text(
                              rows[i].sourceNote!,
                              style: theme.textTheme.bodySmall?.copyWith(
                                fontSize: 11.5,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          CurrencyFormatter.formatRupiah(rows[i].totalPrice),
                          style: theme.textTheme.titleMedium?.copyWith(
                            color: AppColors.accent,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        IconButton(
                          tooltip: 'Hapus pembelian',
                          constraints: const BoxConstraints(
                            minWidth: 32,
                            minHeight: 32,
                          ),
                          padding: EdgeInsets.zero,
                          onPressed: () => _confirmDeletePurchase(rows[i]),
                          icon: const Icon(
                            Icons.delete_outline,
                            size: 17,
                            color: AppColors.muted,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
          ],
        );
      },
    );
  }
}

class _SegmentPill extends StatelessWidget {
  const _SegmentPill({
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
      borderRadius: BorderRadius.circular(8),
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
        decoration: BoxDecoration(
          color: selected ? AppColors.ink : AppColors.background,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: selected ? AppColors.ink : AppColors.line,
          ),
        ),
        alignment: Alignment.center,
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: selected ? Colors.white : AppColors.ink,
                fontWeight: FontWeight.w500,
              ),
        ),
      ),
    );
  }
}

class _IngredientRow extends StatelessWidget {
  const _IngredientRow({
    required this.ingredient,
    required this.showDivider,
    required this.onTap,
  });

  final Ingredient ingredient;
  final bool showDivider;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final unitCostText = CurrencyFormatter.formatRupiah(
      ingredient.unitCostPerBase,
      decimalDigits: ingredient.unitCostPerBase.isInteger ? 0 : 2,
    );
    final packText =
        '${CurrencyFormatter.formatRupiah(ingredient.purchasePrice)} / '
        '${CurrencyFormatter.formatDecimal(ingredient.purchaseQtyBase)} '
        '${ingredient.baseUnit.dbValue}';
    final wastePct = IndonesianNumberParser.wasteFractionToPercent(
      ingredient.wastePct,
    );

    return InkWell(
      key: Key('ingredient_card_${ingredient.id}'),
      onTap: onTap,
      child: Container(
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
                      Text(
                        ingredient.name,
                        style: theme.textTheme.titleMedium,
                      ),
                      if (ingredient.categoryName != null) ...[
                        const SizedBox(height: 2),
                        Text(
                          ingredient.categoryName!,
                          style: theme.textTheme.bodySmall,
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      '$unitCostText / ${ingredient.baseUnit.dbValue}',
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: AppColors.accent,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(packText, style: theme.textTheme.bodySmall),
                  ],
                ),
                const SizedBox(width: 4),
                const Padding(
                  padding: EdgeInsets.only(top: 2),
                  child: Icon(
                    Icons.chevron_right,
                    size: 18,
                    color: AppColors.inactive,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                ingredient.isEstimate
                    ? StatusBadge.estimate()
                    : StatusBadge.actual(),
                if (ingredient.isArchived)
                  StatusBadge.inactive(label: 'Terarsip'),
                if (wastePct > Decimal.zero)
                  StatusBadge.inactive(
                    label:
                        'Susut ${CurrencyFormatter.formatDecimal(wastePct)}%',
                  ),
                if (ingredient.isPriceStale())
                  StatusBadge.estimate(label: 'Harga > 30 hari'),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _FilterChipButton extends StatelessWidget {
  const _FilterChipButton({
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
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: selected ? AppColors.ink : AppColors.surface,
            borderRadius: BorderRadius.circular(AppRadius.button),
            border: Border.all(
              color: selected ? AppColors.ink : AppColors.line,
            ),
          ),
          alignment: Alignment.center,
          child: Text(
            label,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: selected ? AppColors.background : AppColors.ink,
                  fontWeight: FontWeight.w500,
                ),
          ),
        ),
      ),
    );
  }
}
