import 'package:allamanda_hpp/core/errors/app_failure.dart';
import 'package:allamanda_hpp/core/formatters/currency_formatter.dart';
import 'package:allamanda_hpp/core/router/app_router.dart';
import 'package:allamanda_hpp/core/theme/app_colors.dart';
import 'package:allamanda_hpp/core/widgets/app_buttons.dart';
import 'package:allamanda_hpp/core/widgets/bracket_card.dart';
import 'package:allamanda_hpp/core/widgets/editorial_primitives.dart';
import 'package:allamanda_hpp/core/widgets/state_views.dart';
import 'package:allamanda_hpp/core/widgets/status_badge.dart';
import 'package:allamanda_hpp/features/products/domain/product_models.dart';
import 'package:allamanda_hpp/features/products/presentation/product_photo_box.dart';
import 'package:allamanda_hpp/features/products/presentation/product_providers.dart';
import 'package:allamanda_hpp/features/recipes/presentation/recipe_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

/// Menu/product detail screen with status guard and confirmed deletion (US-303).
class ProductDetailScreen extends ConsumerStatefulWidget {
  const ProductDetailScreen({
    super.key,
    required this.productId,
  });

  final String productId;

  @override
  ConsumerState<ProductDetailScreen> createState() =>
      _ProductDetailScreenState();
}

class _ProductDetailScreenState extends ConsumerState<ProductDetailScreen> {
  bool _isMutating = false;
  AppFailure? _actionError;

  Future<void> _toggleActive(Product product) async {
    final nextActive = !product.isActive;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppColors.background,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.card),
        ),
        title: Text(
          nextActive ? 'Aktifkan kembali menu?' : 'Nonaktifkan menu?',
        ),
        content: Text(
          nextActive
              ? 'Menu "${product.name}" akan tampil kembali pada daftar aktif.'
              : 'Menu "${product.name}" disembunyikan dari daftar aktif, '
                  'namun seluruh riwayat perhitungan HPP tetap tersimpan utuh.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Batal', style: TextStyle(color: AppColors.muted)),
          ),
          ElevatedButton(
            key: const Key('product_toggle_confirm_button'),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(nextActive ? 'Aktifkan' : 'Nonaktifkan'),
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
      await ref
          .read(productsProvider.notifier)
          .setActive(product.id, isActive: nextActive);
    } catch (error) {
      if (!mounted) return;
      setState(() => _actionError = AppErrorMapper.map(error));
    } finally {
      if (mounted) {
        setState(() => _isMutating = false);
      }
    }
  }

  Future<void> _confirmDelete(Product product) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppColors.background,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.card),
        ),
        title: const Text('Hapus permanen menu?'),
        content: Text(
          'Menu "${product.name}" akan dihapus permanen. '
          'Tindakan ini tidak dapat dibatalkan.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Batal', style: TextStyle(color: AppColors.muted)),
          ),
          ElevatedButton(
            key: const Key('product_delete_confirm_button'),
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
      await ref.read(productsProvider.notifier).deletePermanent(product.id);
      if (!mounted) return;
      context.pop();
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
    final detailAsync = ref.watch(productDetailProvider(widget.productId));
    final historyAsync = ref.watch(productHasHistoryProvider(widget.productId));
    final recipeAsync = ref.watch(recipeBreakdownProvider(widget.productId));

    return Scaffold(
      appBar: AppBar(
        leading: const EditorialBackButton(),
        title: const Text('Detail Menu'),
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(1),
          child: Divider(height: 1),
        ),
      ),
      body: detailAsync.when(
        loading: () => const AppLoadingView(message: 'Memuat detail menu...'),
        error: (error, _) {
          final failure = AppErrorMapper.map(error);
          return AppErrorView(
            message: failure.message,
            actionHint: failure.actionHint,
            onRetry: () =>
                ref.invalidate(productDetailProvider(widget.productId)),
          );
        },
        data: (product) {
          final theme = Theme.of(context);
          final hasHistory = historyAsync.asData?.value ?? true;
          final canDeletePermanently =
              historyAsync.hasValue && !hasHistory;

          return RefreshIndicator(
            color: AppColors.accent,
            onRefresh: () async {
              ref.invalidate(productDetailProvider(widget.productId));
              ref.invalidate(productHasHistoryProvider(widget.productId));
              ref.invalidate(recipeBreakdownProvider(widget.productId));
            },
            child: ListView(
              padding: const EdgeInsets.all(AppSpacing.lg),
              children: [
                if (product.hasPhoto) ...[
                  ProductPhotoBox(
                    photoPath: product.photoPath,
                    width: double.infinity,
                    height: 200,
                    borderRadius: AppRadius.card,
                  ),
                  const SizedBox(height: AppSpacing.md),
                ],
                Text(
                  product.name,
                  style: theme.textTheme.headlineMedium,
                ),
                const SizedBox(height: AppSpacing.sm),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    product.isActive
                        ? StatusBadge.active()
                        : StatusBadge.inactive(),
                    if (product.category != null &&
                        product.category!.isNotEmpty)
                      StatusBadge.inactive(label: product.category!),
                  ],
                ),
                const SizedBox(height: AppSpacing.md),
                BracketCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Hasil per batch',
                        style: theme.textTheme.bodySmall,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        product.yieldDisplay,
                        style: theme.textTheme.displayMedium?.copyWith(
                          color: AppColors.accent,
                        ),
                      ),
                      const SizedBox(height: 12),
                      _DetailInfoRow(
                        label: 'Kategori',
                        value: (product.category == null ||
                                product.category!.isEmpty)
                            ? 'Belum diisi'
                            : product.category!,
                      ),
                      _DetailInfoRow(
                        label: 'Status',
                        value: product.isActive ? 'Aktif' : 'Nonaktif',
                      ),
                      if (product.description != null &&
                          product.description!.isNotEmpty) ...[
                        const Divider(height: 20),
                        Text('Deskripsi', style: theme.textTheme.bodySmall),
                        const SizedBox(height: 4),
                        Text(
                          product.description!,
                          style: theme.textTheme.bodyMedium,
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Icon(
                              Icons.menu_book_outlined,
                              size: 20,
                              color: AppColors.accent,
                            ),
                            const SizedBox(width: 8),
                            Text(
                              'Resep & Pratinjau Bahan',
                              style: theme.textTheme.titleMedium,
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        recipeAsync.when(
                          loading: () => Text(
                            'Memuat pratinjau resep dari server...',
                            style: theme.textTheme.bodySmall,
                          ),
                          error: (_, _) => Text(
                            'Pratinjau resep belum dapat dimuat.',
                            style: theme.textTheme.bodySmall,
                          ),
                          data: (breakdown) => Text(
                            breakdown.isEmpty
                                ? 'Resep masih kosong (minimal 1 bahan baku agar HPP bisa dihitung).'
                                : '${breakdown.items.length} bahan  ·  Pratinjau bahan: '
                                    '${CurrencyFormatter.formatRupiah(breakdown.materialPerUnit, decimalDigits: breakdown.materialPerUnit.isInteger ? 0 : 2)} / ${breakdown.yieldLabel}',
                            style: theme.textTheme.bodySmall,
                          ),
                        ),
                        const SizedBox(height: 12),
                        SecondaryButton(
                          key: const Key('product_manage_recipe_button'),
                          label: 'Kelola Resep',
                          onPressed: _isMutating
                              ? null
                              : () => context.push(
                                    AppRoutes.productRecipe(product.id),
                                  ),
                        ),
                      ],
                    ),
                  ),
                ),
                if (_actionError != null) ...[
                  const SizedBox(height: AppSpacing.md),
                  InlineErrorBanner(
                    message: _actionError!.message,
                    actionHint: _actionError!.actionHint,
                  ),
                ],
                const SizedBox(height: AppSpacing.md),
                if (product.isActive) ...[
                  SecondaryButton(
                    key: const Key('product_calculate_hpp_button'),
                    label: 'Hitung HPP Menu Ini',
                    onPressed: _isMutating
                        ? null
                        : () => context.push(
                              AppRoutes.hppCalculation(productId: product.id),
                            ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                ],
                PrimaryButton(
                  key: const Key('product_edit_button'),
                  label: 'Ubah Menu',
                  onPressed: _isMutating
                      ? null
                      : () => context.push(AppRoutes.productEdit(product.id)),
                ),
                const SizedBox(height: AppSpacing.sm),
                SecondaryButton(
                  key: const Key('product_toggle_active_button'),
                  label: product.isActive
                      ? 'Nonaktifkan Menu'
                      : 'Aktifkan Kembali',
                  isLoading: _isMutating,
                  onPressed: () => _toggleActive(product),
                ),
                if (canDeletePermanently) ...[
                  const SizedBox(height: AppSpacing.sm),
                  TextButton(
                    key: const Key('product_delete_button'),
                    onPressed: _isMutating
                        ? null
                        : () => _confirmDelete(product),
                    child: const Text(
                      'Hapus Permanen',
                      style: TextStyle(color: AppColors.danger),
                    ),
                  ),
                ] else if (historyAsync.hasValue && hasHistory) ...[
                  const SizedBox(height: AppSpacing.sm),
                  Text(
                    'Menu yang sudah memiliki riwayat perhitungan HPP tidak dapat '
                    'dihapus permanen. Gunakan Nonaktifkan Menu agar riwayat tetap utuh.',
                    style: theme.textTheme.bodySmall,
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

class _DetailInfoRow extends StatelessWidget {
  const _DetailInfoRow({
    required this.label,
    required this.value,
  });

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            flex: 2,
            child: Text(label, style: theme.textTheme.bodySmall),
          ),
          const SizedBox(width: 8),
          Expanded(
            flex: 3,
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
