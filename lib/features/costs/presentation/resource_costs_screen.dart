import 'package:allamanda_hpp/core/errors/app_failure.dart';
import 'package:allamanda_hpp/core/formatters/currency_formatter.dart';
import 'package:allamanda_hpp/core/period/period_provider.dart';
import 'package:allamanda_hpp/core/router/app_router.dart';
import 'package:allamanda_hpp/core/theme/app_colors.dart';
import 'package:allamanda_hpp/core/widgets/accent_title.dart';
import 'package:allamanda_hpp/core/widgets/app_buttons.dart';
import 'package:allamanda_hpp/core/widgets/bracket_card.dart';
import 'package:allamanda_hpp/core/widgets/editorial_primitives.dart';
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
        leading: const EditorialBackButton(),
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
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
          children: [
            const AccentTitle(prefix: 'Biaya ', accentWord: 'Bulanan'),
            const SizedBox(height: 4),
            Text(
              'Catat biaya operasional bulanan (gaji, listrik, sewa, penyusutan), '
              'lalu alokasikan tepat 100% ke aktivitas.',
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: 14),
            const PeriodSelectorBar(),
            const SizedBox(height: 14),
            PrimaryButton(
              key: const Key('cost_add_button'),
              label: 'Tambah Biaya Sumber Daya',
              isLoading: _isMutating,
              onPressed: () => context.push(AppRoutes.resourceCostCreate),
            ),
            if (_actionError != null) ...[
              const SizedBox(height: 14),
              InlineErrorBanner(
                message: _actionError!.message,
                actionHint: _actionError!.actionHint,
              ),
            ],
            const SizedBox(height: 18),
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
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    BracketCard(
                      padding: const EdgeInsets.all(18),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const SectionMicroLabel(
                            'Total biaya sumber daya bulan ini',
                          ),
                          const SizedBox(height: 6),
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
                    const SizedBox(height: 18),
                    const SectionMicroLabel('Daftar biaya operasional'),
                    const SizedBox(height: 4),
                    for (var i = 0; i < costs.length; i++)
                      _ResourceCostRow(
                        cost: costs[i],
                        showDivider: i < costs.length - 1,
                        onAllocate: () => context.push(
                          AppRoutes.resourceCostAllocate(costs[i].id),
                        ),
                        onEdit: () => context.push(
                          AppRoutes.resourceCostEdit(costs[i].id),
                        ),
                        onDelete: () => _confirmDelete(costs[i]),
                        onViewExpenses: () => context.go(AppRoutes.abc),
                      ),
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

class _ResourceCostRow extends StatelessWidget {
  const _ResourceCostRow({
    required this.cost,
    required this.showDivider,
    required this.onAllocate,
    required this.onEdit,
    required this.onDelete,
    required this.onViewExpenses,
  });

  final ResourceCost cost;
  final bool showDivider;
  final VoidCallback onAllocate;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  final VoidCallback onViewExpenses;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isLocked = cost.isFromExpenseLedger;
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
                child: Text(cost.name, style: theme.textTheme.titleMedium),
              ),
              const SizedBox(width: 8),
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
                  ? StatusBadge.ready(label: 'Teralokasi 100%')
                  : StatusBadge.missing(label: 'Belum dialokasikan'),
              cost.isEstimate ? StatusBadge.estimate() : StatusBadge.actual(),
              if (isLocked)
                StatusBadge(
                  key: Key('cost_ledger_badge_${cost.id}'),
                  label: 'Dari Pengeluaran',
                  foregroundColor: AppColors.ink,
                  backgroundColor: AppColors.surface,
                  borderColor: AppColors.line,
                ),
            ],
          ),
          if (cost.allocations.isNotEmpty) ...[
            const SizedBox(height: 6),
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
            const SizedBox(height: 3),
            Text(
              'Sumber: ${cost.sourceNote!}',
              style: theme.textTheme.bodySmall,
            ),
          ],
          if (isLocked) ...[
            const SizedBox(height: 4),
            Text(
              'Nominal tersinkron otomatis dari buku Pengeluaran Operasional.',
              style: theme.textTheme.bodySmall?.copyWith(fontSize: 11.5),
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
              if (isLocked) ...[
                const SizedBox(width: 8),
                SecondaryButton(
                  key: Key('cost_view_expenses_${cost.id}'),
                  label: 'Lihat Transaksi',
                  expand: false,
                  onPressed: onViewExpenses,
                ),
              ] else ...[
                const SizedBox(width: 4),
                IconButton(
                  key: Key('cost_edit_${cost.id}'),
                  tooltip: 'Ubah biaya',
                  constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
                  onPressed: onEdit,
                  icon: const Icon(Icons.edit_outlined, size: 19),
                ),
                IconButton(
                  key: Key('cost_delete_${cost.id}'),
                  tooltip: 'Hapus biaya',
                  constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
                  onPressed: onDelete,
                  icon: const Icon(
                    Icons.delete_outline,
                    size: 19,
                    color: AppColors.danger,
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}
