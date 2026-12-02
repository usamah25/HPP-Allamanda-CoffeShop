import 'package:allamanda_hpp/core/errors/app_failure.dart';
import 'package:allamanda_hpp/core/formatters/currency_formatter.dart';
import 'package:allamanda_hpp/core/formatters/indonesian_number_parser.dart';
import 'package:allamanda_hpp/core/router/app_router.dart';
import 'package:allamanda_hpp/core/theme/app_colors.dart';
import 'package:allamanda_hpp/core/widgets/accent_title.dart';
import 'package:allamanda_hpp/core/widgets/app_buttons.dart';
import 'package:allamanda_hpp/core/widgets/state_views.dart';
import 'package:allamanda_hpp/core/widgets/status_badge.dart';
import 'package:allamanda_hpp/features/ingredients/domain/ingredient_models.dart';
import 'package:allamanda_hpp/features/ingredients/presentation/ingredient_providers.dart';
import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

/// Tab 2 (`Bahan`): Ingredient catalog with search, category/archive filters (US-301).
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

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ingredientsAsync = ref.watch(ingredientsProvider);
    final categoriesAsync = ref.watch(ingredientCategoriesProvider);
    final categories = categoriesAsync.asData?.value ?? const <IngredientCategory>[];

    return RefreshIndicator(
      color: AppColors.accent,
      onRefresh: () async {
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
          const SizedBox(height: AppSpacing.md),
          PrimaryButton(
            key: const Key('ingredients_add_button'),
            label: 'Tambah Bahan Baku',
            onPressed: () => context.push(AppRoutes.ingredientCreate),
          ),
          const SizedBox(height: AppSpacing.md),
          TextField(
            key: const Key('ingredients_search_field'),
            controller: _searchController,
            onChanged: (value) => setState(() => _searchQuery = value.trim().toLowerCase()),
            decoration: InputDecoration(
              hintText: 'Cari nama bahan...',
              prefixIcon: const Icon(Icons.search, size: 20, color: AppColors.muted),
              suffixIcon: _searchQuery.isEmpty
                  ? null
                  : IconButton(
                      tooltip: 'Hapus pencarian',
                      constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
                      onPressed: () {
                        _searchController.clear();
                        setState(() => _searchQuery = '');
                      },
                      icon: const Icon(Icons.close, size: 18, color: AppColors.muted),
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
                    onTap: () => setState(() => _selectedCategoryId = category.id),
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
            loading: () => const AppLoadingView(message: 'Memuat daftar bahan...'),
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
