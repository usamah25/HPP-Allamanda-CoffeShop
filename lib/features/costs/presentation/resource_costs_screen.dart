import 'package:allamanda_hpp/core/errors/app_failure.dart';
import 'package:allamanda_hpp/core/formatters/currency_formatter.dart';
import 'package:allamanda_hpp/core/period/period_provider.dart';
import 'package:allamanda_hpp/core/router/app_router.dart';
import 'package:allamanda_hpp/core/theme/app_colors.dart';
import 'package:allamanda_hpp/core/widgets/accent_title.dart';
import 'package:allamanda_hpp/core/widgets/app_buttons.dart';
import 'package:allamanda_hpp/core/widgets/bracket_card.dart';
import 'package:allamanda_hpp/core/widgets/state_views.dart';
import 'package:allamanda_hpp/core/widgets/status_badge.dart';
import 'package:allamanda_hpp/features/costs/domain/cost_models.dart';
import 'package:allamanda_hpp/features/costs/presentation/cost_providers.dart';
import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

/// Monthly resource costs and 100% allocation status list (US-403).
class ResourceCostsScreen extends ConsumerStatefulWidget {
  const ResourceCostsScreen({super.key});

  @override
  ConsumerState<ResourceCostsScreen> createState() =>
      _ResourceCostsScreenState();
}

class _ResourceCostsScreenState extends ConsumerState<ResourceCostsScreen> {
  bool _isMutating = false;
  AppFailure? _actionError;

  Future<void> _confirmDelete(ResourceCost cost) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppColors.background,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.card),
        ),
        title: const Text('Hapus biaya sumber daya?'),
        content: Text(
          'Biaya "${cost.name}" beserta alokasi persentasenya untuk periode ini akan dihapus. '
          'Riwayat perhitungan HPP yang sudah tersimpan tidak berubah.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Batal', style: TextStyle(color: AppColors.muted)),
          ),
          ElevatedButton(
            key: const Key('cost_delete_confirm_button'),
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
      await ref.read(resourceCostsProvider.notifier).deleteItem(cost.id);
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
    final costsAsync = ref.watch(resourceCostsProvider);
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Biaya Sumber Daya'),
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(1),
          child: Divider(height: 1),
        ),
      ),
      body: RefreshIndicator(
        color: AppColors.accent,
        onRefresh: () => ref.read(resourceCostsProvider.notifier).reload(),
        child: ListView(
          padding: const EdgeInsets.all(AppSpacing.lg),
          children: [
            const AccentTitle(prefix: 'Biaya ', accentWord: 'Bulanan'),
            const SizedBox(height: AppSpacing.xs),
            Text(
              'Catat biaya operasional bulanan (gaji, listrik, sewa, penyusutan), '
              'lalu alokasikan tepat 100% ke aktivitas.',
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: AppSpacing.md),
            const PeriodSelectorBar(),
            const SizedBox(height: AppSpacing.md),
            PrimaryButton(
              key: const Key('cost_add_button'),
              label: 'Tambah Biaya Sumber Daya',
              isLoading: _isMutating,
              onPressed: () => context.push(AppRoutes.resourceCostCreate),
            ),
            if (_actionError != null) ...[
              const SizedBox(height: AppSpacing.md),
              InlineErrorBanner(
                message: _actionError!.message,
                actionHint: _actionError!.actionHint,
              ),
            ],
            const SizedBox(height: AppSpacing.lg),
            costsAsync.when(
              loading: () =>
                  const AppLoadingView(message: 'Memuat biaya bulanan...'),
              error: (error, _) {
                final failure = AppErrorMapper.map(error);
                return AppErrorView(
                  message: failure.message,
                  actionHint: failure.actionHint,
                  onRetry: () =>
                      ref.read(resourceCostsProvider.notifier).reload(),
                );
              },
              data: (costs) {
                if (costs.isEmpty) {
                  return AppEmptyView(
                    icon: Icons.payments_outlined,
                    title: 'Belum ada biaya sumber daya',
                    description:
                        'Tambahkan biaya bulanan pertama (mis. Gaji barista, Listrik, '
                        'Penyusutan mesin, Sewa & kebersihan).',
                    actionLabel: 'Tambah Biaya Pertama',
                    onAction: () => context.push(AppRoutes.resourceCostCreate),
                  );
                }

                final totalMonthly = costs.fold(
                  Decimal.zero,
                  (sum, c) => sum + c.amount,
                );
                final unallocatedCount =
                    costs.where((c) => !c.isAllocated100).length;

                return Column(
                  children: [
                    BracketCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Total biaya sumber daya bulan ini',
                            style: theme.textTheme.bodySmall,
                          ),
                          const SizedBox(height: 4),
                          Text(
                            CurrencyFormatter.formatRupiah(totalMonthly),
                            style: theme.textTheme.displayMedium?.copyWith(
                              color: AppColors.accent,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            unallocatedCount == 0
                                ? 'Semua ${costs.length} biaya sudah teralokasi tepat 100%.'
                                : '$unallocatedCount dari ${costs.length} biaya belum dialokasikan ke aktivitas.',
                            style: theme.textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    for (final cost in costs) ...[
                      _ResourceCostCard(
                        cost: cost,
                        onAllocate: () => context.push(
                          AppRoutes.resourceCostAllocate(cost.id),
                        ),
                        onEdit: () => context.push(
                          AppRoutes.resourceCostEdit(cost.id),
                        ),
                        onDelete: () => _confirmDelete(cost),
                      ),
                      const SizedBox(height: 10),
                    ],
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _ResourceCostCard extends StatelessWidget {
  const _ResourceCostCard({
    required this.cost,
    required this.onAllocate,
    required this.onEdit,
    required this.onDelete,
  });

  final ResourceCost cost;
  final VoidCallback onAllocate;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Text(cost.name, style: theme.textTheme.titleMedium),
                ),
                Text(
                  CurrencyFormatter.formatRupiah(cost.amount),
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: AppColors.accent,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                cost.isAllocated100
                    ? StatusBadge(
                        label: 'Teralokasi 100%',
                        foregroundColor: AppColors.success,
                        backgroundColor: AppColors.successSurface,
                        borderColor: AppColors.success.withValues(alpha: 0.35),
                      )
                    : StatusBadge(
                        label: 'Belum dialokasikan',
                        foregroundColor: AppColors.danger,
                        backgroundColor: AppColors.dangerSurface,
                        borderColor: AppColors.danger.withValues(alpha: 0.35),
                      ),
                cost.isEstimate ? StatusBadge.estimate() : StatusBadge.actual(),
              ],
            ),
            if (cost.allocations.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                cost.allocations
                    .map(
                      (a) =>
                          '${a.activityName ?? a.activityId}: ${CurrencyFormatter.formatDecimal(a.sharePct)}%',
                    )
                    .join(' · '),
                style: theme.textTheme.bodySmall,
              ),
            ],
            if (cost.sourceNote != null && cost.sourceNote!.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                'Sumber: ${cost.sourceNote!}',
                style: theme.textTheme.bodySmall,
              ),
            ],
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: SecondaryButton(
                    key: Key('cost_allocate_${cost.id}'),
                    label: cost.isAllocated100
                        ? 'Ubah Alokasi 100%'
                        : 'Atur Alokasi 100%',
                    onPressed: onAllocate,
                  ),
                ),
                const SizedBox(width: 4),
                IconButton(
                  key: Key('cost_edit_${cost.id}'),
                  tooltip: 'Ubah biaya',
                  constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
                  onPressed: onEdit,
                  icon: const Icon(Icons.edit_outlined, size: 20),
                ),
                IconButton(
                  key: Key('cost_delete_${cost.id}'),
                  tooltip: 'Hapus biaya',
                  constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
                  onPressed: onDelete,
                  icon: const Icon(
                    Icons.delete_outline,
                    size: 20,
                    color: AppColors.danger,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
