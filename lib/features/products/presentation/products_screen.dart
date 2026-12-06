import 'package:allamanda_hpp/core/errors/app_failure.dart';
import 'package:allamanda_hpp/core/router/app_router.dart';
import 'package:allamanda_hpp/core/theme/app_colors.dart';
import 'package:allamanda_hpp/core/widgets/accent_title.dart';
import 'package:allamanda_hpp/core/widgets/app_buttons.dart';
import 'package:allamanda_hpp/core/widgets/state_views.dart';
import 'package:allamanda_hpp/core/widgets/status_badge.dart';
import 'package:allamanda_hpp/features/products/domain/product_models.dart';
import 'package:allamanda_hpp/features/products/presentation/product_photo_box.dart';
import 'package:allamanda_hpp/features/products/presentation/product_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

enum _ProductStatusFilter {
  active('Aktif'),
  inactive('Nonaktif'),
  all('Semua');

  const _ProductStatusFilter(this.label);
  final String label;
}

/// Tab 3 (`Resep`): Menu/product catalog for US-303.
///
/// Recipe item editing (US-401) is deferred to FASE 4.
class ProductsScreen extends ConsumerStatefulWidget {
  const ProductsScreen({super.key});

  @override
  ConsumerState<ProductsScreen> createState() => _ProductsScreenState();
}

class _ProductsScreenState extends ConsumerState<ProductsScreen> {
  final _searchController = TextEditingController();
  String _searchQuery = '';
  _ProductStatusFilter _statusFilter = _ProductStatusFilter.active;
  String? _selectedCategory;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final productsAsync = ref.watch(productsProvider);

    return RefreshIndicator(
      color: AppColors.accent,
      onRefresh: () => ref.read(productsProvider.notifier).reload(),
      child: ListView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        children: [
          const AccentTitle(prefix: 'Daftar ', accentWord: 'Menu'),
          const SizedBox(height: AppSpacing.xs),
          Text(
            'Kelola seluruh menu kopi, non-kopi, maupun makanan beserta resep dan hasil per batch.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: AppSpacing.md),
          PrimaryButton(
            key: const Key('products_add_button'),
            label: 'Tambah Menu',
            onPressed: () => context.push(AppRoutes.productCreate),
          ),
          const SizedBox(height: AppSpacing.md),
          TextField(
            key: const Key('products_search_field'),
            controller: _searchController,
            onChanged: (value) =>
                setState(() => _searchQuery = value.trim().toLowerCase()),
            decoration: InputDecoration(
              hintText: 'Cari nama atau kategori menu...',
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
          Row(
            children: [
              for (final filter in _ProductStatusFilter.values) ...[
                _StatusFilterChip(
                  key: Key('products_filter_${filter.name}'),
                  label: filter.label,
                  selected: _statusFilter == filter,
                  onTap: () => setState(() => _statusFilter = filter),
                ),
                if (filter != _ProductStatusFilter.values.last)
                  const SizedBox(width: AppSpacing.sm),
              ],
            ],
          ),
          const SizedBox(height: AppSpacing.md),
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
            data: (items) {
              if (items.isEmpty) {
                return AppEmptyView(
                  icon: Icons.menu_book_outlined,
                  title: 'Belum ada menu',
                  description:
                      'Mulai dari kondisi kosong dengan menambahkan menu pertama '
                      '(mis. Es Kopi Gula Aren, 1 gelas atau 10 botol per batch).',
                  actionLabel: 'Tambah Menu Pertama',
                  onAction: () => context.push(AppRoutes.productCreate),
                );
              }

              final distinctCategories = <String>[];
              final seenCat = <String>{};
              for (final item in items) {
                final c = item.category?.trim();
                if (c != null && c.isNotEmpty && seenCat.add(c.toLowerCase())) {
                  distinctCategories.add(c);
                }
              }
              final activeCatFilter = _selectedCategory != null &&
                      distinctCategories.any(
                        (c) =>
                            c.toLowerCase() ==
                            _selectedCategory!.toLowerCase(),
                      )
                  ? _selectedCategory
                  : null;

              final filtered = items.where((item) {
                switch (_statusFilter) {
                  case _ProductStatusFilter.active:
                    if (!item.isActive) return false;
                  case _ProductStatusFilter.inactive:
                    if (item.isActive) return false;
                  case _ProductStatusFilter.all:
                    break;
                }
                if (activeCatFilter != null &&
                    (item.category?.trim().toLowerCase() ?? '') !=
                        activeCatFilter.toLowerCase()) {
                  return false;
                }
                if (_searchQuery.isNotEmpty) {
                  final matchesName =
                      item.name.toLowerCase().contains(_searchQuery);
                  final matchesCategory = (item.category ?? '')
                      .toLowerCase()
                      .contains(_searchQuery);
                  if (!matchesName && !matchesCategory) return false;
                }
                return true;
              }).toList(growable: false);

              final categoryBar = distinctCategories.length > 1
                  ? Padding(
                      padding: const EdgeInsets.only(bottom: AppSpacing.md),
                      child: SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            _StatusFilterChip(
                              key: const Key('products_cat_filter_all'),
                              label: 'Semua kategori',
                              selected: activeCatFilter == null,
                              onTap: () =>
                                  setState(() => _selectedCategory = null),
                            ),
                            for (final cat in distinctCategories) ...[
                              const SizedBox(width: AppSpacing.sm),
                              _StatusFilterChip(
                                key: Key('products_cat_filter_$cat'),
                                label: cat,
                                selected: activeCatFilter?.toLowerCase() ==
                                    cat.toLowerCase(),
                                onTap: () => setState(() {
                                  _selectedCategory =
                                      activeCatFilter?.toLowerCase() ==
                                              cat.toLowerCase()
                                          ? null
                                          : cat;
                                }),
                              ),
                            ],
                          ],
                        ),
                      ),
                    )
                  : const SizedBox.shrink();

              if (filtered.isEmpty) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    categoryBar,
                    const AppEmptyView(
                      icon: Icons.filter_list_off_outlined,
                      title: 'Tidak ada menu yang cocok',
                      description:
                          'Ubah kata kunci pencarian atau pilih filter lain.',
                    ),
                  ],
                );
              }

              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  categoryBar,
                  for (var i = 0; i < filtered.length; i++)
                    _ProductRow(
                      product: filtered[i],
                      showDivider: i < filtered.length - 1,
                      onTap: () => context.push(
                        AppRoutes.productDetail(filtered[i].id),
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

class _ProductRow extends StatelessWidget {
  const _ProductRow({
    required this.product,
    required this.showDivider,
    required this.onTap,
  });

  final Product product;
  final bool showDivider;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return InkWell(
      key: Key('product_card_${product.id}'),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14),
        decoration: BoxDecoration(
          border: showDivider
              ? const Border(bottom: BorderSide(color: AppColors.line))
              : null,
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            ProductPhotoBox(
              photoPath: product.photoPath,
              width: 56,
              height: 56,
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(
                        child: Text(
                          product.name,
                          style: theme.textTheme.titleMedium,
                        ),
                      ),
                      const SizedBox(width: 8),
                      product.isActive
                          ? StatusBadge.active()
                          : StatusBadge.inactive(),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    'Hasil: ${product.yieldDisplay}',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: AppColors.accent,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  if (product.category != null &&
                      product.category!.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      product.category!,
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 6),
            const Icon(
              Icons.chevron_right,
              size: 18,
              color: AppColors.inactive,
            ),
          ],
        ),
      ),
    );
  }
}

class _StatusFilterChip extends StatelessWidget {
  const _StatusFilterChip({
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
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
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
