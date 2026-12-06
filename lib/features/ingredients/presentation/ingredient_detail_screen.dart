import 'package:allamanda_hpp/core/errors/app_failure.dart';
import 'package:allamanda_hpp/core/formatters/currency_formatter.dart';
import 'package:allamanda_hpp/core/formatters/indonesian_number_parser.dart';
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

/// Ingredient detail and append-only price history screen (US-301 & US-302).
class IngredientDetailScreen extends ConsumerStatefulWidget {
  const IngredientDetailScreen({
    super.key,
    required this.ingredientId,
  });

  final String ingredientId;

  @override
  ConsumerState<IngredientDetailScreen> createState() =>
      _IngredientDetailScreenState();
}

class _IngredientDetailScreenState
    extends ConsumerState<IngredientDetailScreen> {
  bool _isMutating = false;
  AppFailure? _actionError;

  Future<void> _toggleArchive(Ingredient ingredient) async {
    final nextArchived = !ingredient.isArchived;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppColors.background,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.card),
        ),
        title: Text(nextArchived ? 'Arsipkan bahan?' : 'Aktifkan kembali bahan?'),
        content: Text(
          nextArchived
              ? 'Bahan "${ingredient.name}" disembunyikan dari daftar aktif, '
                  'namun seluruh riwayat harga dan riwayat HPP tetap utuh.'
              : 'Bahan "${ingredient.name}" akan tampil kembali di daftar aktif.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Batal', style: TextStyle(color: AppColors.muted)),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(nextArchived ? 'Arsipkan' : 'Aktifkan'),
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
          .read(ingredientsProvider.notifier)
          .setArchived(ingredient.id, isArchived: nextArchived);
    } catch (error) {
      if (!mounted) return;
      setState(() => _actionError = AppErrorMapper.map(error));
    } finally {
      if (mounted) {
        setState(() => _isMutating = false);
      }
    }
  }

  Future<void> _confirmPermanentDelete(Ingredient ingredient) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppColors.background,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.card),
        ),
        title: const Text('Hapus permanen bahan?'),
        content: Text(
          'Bahan "${ingredient.name}" akan dihapus permanen. Tindakan ini tidak dapat dibatalkan.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Batal', style: TextStyle(color: AppColors.muted)),
          ),
          ElevatedButton(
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
      await ref.read(ingredientsProvider.notifier).deletePermanent(ingredient.id);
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

  Future<void> _recordPurchase(Ingredient ingredient) async {
    final saved = await showRecordIngredientPurchaseSheet(
      context,
      ingredients: [ingredient],
      initialIngredient: ingredient,
    );
    if (saved && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Pembelian dicatat. Harga terbaru otomatis dipakai untuk menghitung HPP.',
          ),
        ),
      );
    }
  }

  Future<void> _deletePurchase(IngredientPurchaseRecord rec) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        backgroundColor: AppColors.background,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.card),
        ),
        title: const Text('Hapus catatan pembelian?'),
        content: Text(
          'Pembelian ${CurrencyFormatter.formatDecimal(rec.qtyInput, maxFractionDigits: 4)} ${rec.unitInput} '
          '(${CurrencyFormatter.formatRupiah(rec.totalPrice)}) pada ${_formatDate(rec.purchasedAt)} akan dihapus.',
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
    setState(() {
      _isMutating = true;
      _actionError = null;
    });
    try {
      await ref.read(ingredientPurchaseActionsProvider).delete(
            purchaseId: rec.id,
            ingredientId: rec.ingredientId,
          );
    } catch (error) {
      if (!mounted) return;
      setState(() => _actionError = AppErrorMapper.map(error));
    } finally {
      if (mounted) setState(() => _isMutating = false);
    }
  }

  String _formatDate(DateTime d) {
    final dd = d.day.toString().padLeft(2, '0');
    final mm = d.month.toString().padLeft(2, '0');
    return '$dd/$mm/${d.year}';
  }

  @override
  Widget build(BuildContext context) {
    final detailAsync = ref.watch(ingredientDetailProvider(widget.ingredientId));
    final historyAsync =
        ref.watch(ingredientPriceHistoryProvider(widget.ingredientId));
    final usedAsync =
        ref.watch(ingredientUsedInRecipesProvider(widget.ingredientId));

    return Scaffold(
      appBar: AppBar(
        leading: const EditorialBackButton(),
        title: const Text('Detail Bahan'),
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(1),
          child: Divider(height: 1),
        ),
      ),
      body: detailAsync.when(
        loading: () => const AppLoadingView(message: 'Memuat detail bahan...'),
        error: (error, _) {
          final failure = AppErrorMapper.map(error);
          return AppErrorView(
            message: failure.message,
            actionHint: failure.actionHint,
            onRetry: () =>
                ref.invalidate(ingredientDetailProvider(widget.ingredientId)),
          );
        },
        data: (ingredient) {
          final theme = Theme.of(context);
          final unitCostStr = CurrencyFormatter.formatRupiah(
            ingredient.unitCostPerBase,
            decimalDigits: ingredient.unitCostPerBase.isInteger ? 0 : 2,
          );
          final wastePercent = IndonesianNumberParser.wasteFractionToPercent(
            ingredient.wastePct,
          );
          final historyList = historyAsync.asData?.value;
          final usedInRecipes = usedAsync.asData?.value ?? true;
          final canDeletePermanently =
              historyList != null && historyList.isEmpty && !usedInRecipes;

          return RefreshIndicator(
            color: AppColors.accent,
            onRefresh: () async {
              ref.invalidate(ingredientDetailProvider(widget.ingredientId));
              ref.invalidate(
                ingredientPurchasesByItemProvider(widget.ingredientId),
              );
              ref.invalidate(
                ingredientPriceHistoryProvider(widget.ingredientId),
              );
              ref.invalidate(
                ingredientUsedInRecipesProvider(widget.ingredientId),
              );
            },
            child: ListView(
              padding: const EdgeInsets.all(AppSpacing.lg),
              children: [
                Text(
                  ingredient.name,
                  style: theme.textTheme.headlineMedium,
                ),
                const SizedBox(height: AppSpacing.sm),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    ingredient.isEstimate
                        ? StatusBadge.estimate()
                        : StatusBadge.actual(),
                    if (ingredient.categoryName != null)
                      StatusBadge.inactive(label: ingredient.categoryName!),
                    if (ingredient.isArchived)
                      StatusBadge.inactive(label: 'Terarsip'),
                  ],
                ),
                const SizedBox(height: AppSpacing.md),
                BracketCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Harga per satuan dasar',
                        style: theme.textTheme.bodySmall,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '$unitCostStr / ${ingredient.baseUnit.dbValue}',
                        style: theme.textTheme.displayMedium?.copyWith(
                          color: AppColors.accent,
                        ),
                      ),
                      const SizedBox(height: 12),
                      _InfoRow(
                        label: 'Harga beli kemasan',
                        value: CurrencyFormatter.formatRupiah(
                          ingredient.purchasePrice,
                        ),
                      ),
                      _InfoRow(
                        label: 'Isi kemasan (satuan dasar)',
                        value:
                            '${CurrencyFormatter.formatDecimal(ingredient.purchaseQtyBase, maxFractionDigits: 4)} ${ingredient.baseUnit.dbValue}',
                      ),
                      _InfoRow(
                        label: 'Susut bahan',
                        value:
                            '${CurrencyFormatter.formatDecimal(wastePercent)}%',
                      ),
                      if (ingredient.purchasedAt != null)
                        _InfoRow(
                          label: 'Tanggal beli',
                          value: _formatDate(ingredient.purchasedAt!),
                        ),
                      if (ingredient.sourceNote != null &&
                          ingredient.sourceNote!.isNotEmpty)
                        _InfoRow(
                          label: 'Bukti / sumber',
                          value: ingredient.sourceNote!,
                        ),
                    ],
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
                PrimaryButton(
                  key: const Key('ingredient_record_purchase_button'),
                  icon: Icons.add_shopping_cart_rounded,
                  label: 'Catat Pembelian Baru',
                  onPressed:
                      _isMutating ? null : () => _recordPurchase(ingredient),
                ),
                const SizedBox(height: AppSpacing.sm),
                SecondaryButton(
                  key: const Key('ingredient_edit_button'),
                  label: 'Ubah Bahan / Perbarui Harga',
                  onPressed: _isMutating
                      ? null
                      : () => context.push(
                            AppRoutes.ingredientEdit(ingredient.id),
                          ),
                ),
                const SizedBox(height: AppSpacing.sm),
                SecondaryButton(
                  key: const Key('ingredient_archive_button'),
                  label: ingredient.isArchived
                      ? 'Aktifkan Kembali'
                      : 'Arsipkan Bahan',
                  isLoading: _isMutating,
                  onPressed: () => _toggleArchive(ingredient),
                ),
                if (canDeletePermanently) ...[
                  const SizedBox(height: AppSpacing.sm),
                  TextButton(
                    key: const Key('ingredient_delete_button'),
                    onPressed: _isMutating
                        ? null
                        : () => _confirmPermanentDelete(ingredient),
                    child: const Text(
                      'Hapus Permanen',
                      style: TextStyle(color: AppColors.danger),
                    ),
                  ),
                ] else ...[
                  const SizedBox(height: AppSpacing.sm),
                  Text(
                    'Bahan yang sudah memiliki riwayat harga atau dipakai pada resep '
                    'tidak dapat dihapus permanen. Gunakan Arsipkan agar audit tetap terjaga.',
                    style: theme.textTheme.bodySmall,
                  ),
                ],
                const SizedBox(height: AppSpacing.xl),
                const AccentTitle(prefix: 'Riwayat ', accentWord: 'Pembelian'),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  'Setiap kali belanja ulang bahan ini, catat di sini. Total belanja tersimpan rapi '
                  'dan harga pembelian terbaru otomatis dipakai menghitung HPP.',
                  style: theme.textTheme.bodySmall,
                ),
                const SizedBox(height: AppSpacing.sm),
                Builder(
                  builder: (context) {
                    final purchases = ref
                            .watch(
                              ingredientPurchasesByItemProvider(
                                widget.ingredientId,
                              ),
                            )
                            .asData
                            ?.value ??
                        const <IngredientPurchaseRecord>[];
                    if (purchases.isEmpty) {
                      return Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: AppColors.surface,
                          borderRadius: BorderRadius.circular(AppRadius.card),
                          border: Border.all(color: AppColors.line),
                        ),
                        child: Text(
                          'Belum ada catatan pembelian berulang. Tekan "Catat Pembelian Baru" '
                          'saat membeli bahan ini lagi.',
                          style: theme.textTheme.bodySmall,
                        ),
                      );
                    }
                    final totalSpent = purchases.fold<Decimal>(
                      Decimal.zero,
                      (sum, p) => sum + p.totalPrice,
                    );
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SectionMicroLabel(
                          '${purchases.length} pembelian · Total ${CurrencyFormatter.formatRupiah(totalSpent)}',
                        ),
                        const SizedBox(height: 6),
                        for (final p in purchases)
                          Card(
                            margin: const EdgeInsets.only(bottom: 8),
                            child: Padding(
                              padding: const EdgeInsets.fromLTRB(14, 11, 6, 11),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          '${_formatDate(p.purchasedAt)} · '
                                          '${CurrencyFormatter.formatDecimal(p.qtyInput, maxFractionDigits: 4)} ${p.unitInput}',
                                          style: theme.textTheme.titleMedium,
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          '${CurrencyFormatter.formatRupiah(p.unitCostPerBase, decimalDigits: p.unitCostPerBase.isInteger ? 0 : 2)} / ${ingredient.baseUnit.dbValue}'
                                          '${(p.sourceNote?.trim().isNotEmpty ?? false) ? ' · ${p.sourceNote!.trim()}' : ''}',
                                          style: theme.textTheme.bodySmall,
                                        ),
                                      ],
                                    ),
                                  ),
                                  Text(
                                    CurrencyFormatter.formatRupiah(
                                      p.totalPrice,
                                    ),
                                    style:
                                        theme.textTheme.titleMedium?.copyWith(
                                      color: AppColors.accent,
                                    ),
                                  ),
                                  IconButton(
                                    tooltip: 'Hapus pembelian',
                                    onPressed: _isMutating
                                        ? null
                                        : () => _deletePurchase(p),
                                    icon: const Icon(
                                      Icons.delete_outline,
                                      size: 18,
                                      color: AppColors.muted,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                      ],
                    );
                  },
                ),
                const SizedBox(height: AppSpacing.xl),
                const AccentTitle(prefix: 'Riwayat ', accentWord: 'Harga'),
                const SizedBox(height: AppSpacing.sm),
                Text(
                  'Tercatat otomatis oleh sistem setiap harga, kemasan, tanggal, '
                  'atau status bukti berubah. Riwayat lama tidak dapat diubah.',
                  style: theme.textTheme.bodySmall,
                ),
                const SizedBox(height: AppSpacing.md),
                historyAsync.when(
                  loading: () =>
                      const AppLoadingView(message: 'Memuat riwayat harga...'),
                  error: (error, _) {
                    final failure = AppErrorMapper.map(error);
                    return AppErrorView(
                      message: failure.message,
                      actionHint: failure.actionHint,
                      onRetry: () => ref.invalidate(
                        ingredientPriceHistoryProvider(widget.ingredientId),
                      ),
                    );
                  },
                  data: (entries) {
                    if (entries.isEmpty) {
                      return const AppEmptyView(
                        icon: Icons.history_outlined,
                        title: 'Belum ada riwayat harga',
                        description:
                            'Riwayat harga akan tercatat otomatis saat harga bahan diperbarui.',
                      );
                    }

                    return Column(
                      children: List.generate(entries.length, (index) {
                        final entry = entries[index];
                        final older = index + 1 < entries.length
                            ? entries[index + 1]
                            : null;
                        final delta = older == null
                            ? null
                            : entry.unitCostPerBase - older.unitCostPerBase;

                        return Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: _PriceHistoryCard(
                            entry: entry,
                            baseUnitSymbol: ingredient.baseUnit.dbValue,
                            dateLabel: _formatDate(entry.purchasedAt),
                            deltaUnitCost: delta,
                          ),
                        );
                      }),
                    );
                  },
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({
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

class _PriceHistoryCard extends StatelessWidget {
  const _PriceHistoryCard({
    required this.entry,
    required this.baseUnitSymbol,
    required this.dateLabel,
    this.deltaUnitCost,
  });

  final IngredientPriceEntry entry;
  final String baseUnitSymbol;
  final String dateLabel;
  final Decimal? deltaUnitCost;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final unitCostStr = CurrencyFormatter.formatRupiah(
      entry.unitCostPerBase,
      decimalDigits: entry.unitCostPerBase.isInteger ? 0 : 2,
    );
    final packStr =
        '${CurrencyFormatter.formatRupiah(entry.purchasePrice)} / '
        '${CurrencyFormatter.formatDecimal(entry.purchaseQtyBase)} $baseUnitSymbol';

    String? deltaText;
    Color? deltaColor;
    if (deltaUnitCost != null && deltaUnitCost != Decimal.zero) {
      final isUp = deltaUnitCost! > Decimal.zero;
      final absFormatted = CurrencyFormatter.formatRupiah(
        deltaUnitCost!.abs(),
        decimalDigits: deltaUnitCost!.isInteger ? 0 : 2,
      );
      deltaText = isUp ? '+$absFormatted/$baseUnitSymbol' : '-$absFormatted/$baseUnitSymbol';
      deltaColor = isUp ? AppColors.danger : AppColors.success;
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(dateLabel, style: theme.textTheme.titleMedium),
                const SizedBox(width: 8),
                entry.isEstimate
                    ? StatusBadge.estimate()
                    : StatusBadge.actual(),
                const Spacer(),
                Text(
                  '$unitCostStr / $baseUnitSymbol',
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: AppColors.accent,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                Expanded(
                  child: Text(packStr, style: theme.textTheme.bodySmall),
                ),
                if (deltaText != null)
                  Text(
                    deltaText,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: deltaColor,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
              ],
            ),
            if (entry.sourceNote != null && entry.sourceNote!.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                'Bukti: ${entry.sourceNote!}',
                style: theme.textTheme.bodySmall?.copyWith(color: AppColors.ink),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
