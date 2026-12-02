import 'package:allamanda_hpp/core/errors/app_failure.dart';
import 'package:allamanda_hpp/core/formatters/currency_formatter.dart';
import 'package:allamanda_hpp/core/formatters/indonesian_number_parser.dart';
import 'package:allamanda_hpp/core/theme/app_colors.dart';
import 'package:allamanda_hpp/core/widgets/accent_title.dart';
import 'package:allamanda_hpp/core/widgets/app_buttons.dart';
import 'package:allamanda_hpp/core/widgets/bracket_card.dart';
import 'package:allamanda_hpp/core/widgets/editorial_primitives.dart';
import 'package:allamanda_hpp/core/widgets/state_views.dart';
import 'package:allamanda_hpp/features/activities/domain/activity_models.dart';
import 'package:allamanda_hpp/features/activities/presentation/activity_providers.dart';
import 'package:allamanda_hpp/features/costs/domain/cost_models.dart';
import 'package:allamanda_hpp/features/costs/presentation/cost_providers.dart';
import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

class _DraftAllocationRow {
  _DraftAllocationRow({
    required this.activityId,
    required String initialPct,
  }) : controller = TextEditingController(text: initialPct);

  String activityId;
  final TextEditingController controller;

  void dispose() => controller.dispose();
}

/// Atomic 100% resource cost allocation screen (US-403).
///
/// HARD RULES:
/// - Last row automatically calculates exact remaining percentage (`100 - sum(preceding)`).
/// - Displays green "Total 100%" when valid, red otherwise.
/// - Save button is disabled whenever total != 100, any share <= 0, or duplicate activity exists.
/// - Only saves via `save_allocations()` RPC with `share_pct` serialized as exact Decimal STRING.
class ResourceAllocationScreen extends ConsumerStatefulWidget {
  const ResourceAllocationScreen({
    super.key,
    required this.resourceCostId,
  });

  final String resourceCostId;

  @override
  ConsumerState<ResourceAllocationScreen> createState() =>
      _ResourceAllocationScreenState();
}

class _ResourceAllocationScreenState
    extends ConsumerState<ResourceAllocationScreen> {
  final List<_DraftAllocationRow> _rows = [];
  bool _initialized = false;
  bool _autoBalanceLastRow = true;
  bool _isSubmitting = false;
  AppFailure? _failure;

  @override
  void dispose() {
    for (final row in _rows) {
      row.dispose();
    }
    super.dispose();
  }

  void _initializeRows(ResourceCost cost, List<Activity> activities) {
    if (_initialized || activities.isEmpty) return;
    _initialized = true;

    if (cost.allocations.isNotEmpty) {
      for (final alloc in cost.allocations) {
        _rows.add(
          _DraftAllocationRow(
            activityId: alloc.activityId,
            initialPct: CurrencyFormatter.formatDecimal(
              alloc.sharePct,
              maxFractionDigits: 4,
            ),
          ),
        );
      }
    } else {
      _rows.add(
        _DraftAllocationRow(
          activityId: activities.first.id,
          initialPct: '100',
        ),
      );
    }
  }

  void _recomputeLastRowRemainder() {
    if (!_autoBalanceLastRow || _rows.isEmpty) return;
    if (_rows.length == 1) {
      _rows.first.controller.text = '100';
      return;
    }

    final preceding = <Decimal>[];
    for (var i = 0; i < _rows.length - 1; i++) {
      final parsed = IndonesianNumberParser.tryParse(_rows[i].controller.text);
      preceding.add(parsed ?? Decimal.zero);
    }
    final remaining = AllocationMath.remainingForLastRow(preceding);
    _rows.last.controller.text = CurrencyFormatter.formatDecimal(
      remaining,
      maxFractionDigits: 4,
    );
  }

  void _addRow(List<Activity> activities) {
    final used = _rows.map((r) => r.activityId).toSet();
    final nextActivity = activities.cast<Activity?>().firstWhere(
          (a) => a != null && !used.contains(a.id),
          orElse: () => null,
        );
    if (nextActivity == null) return;

    setState(() {
      _failure = null;
      _autoBalanceLastRow = true;
      if (_rows.length == 1) {
        // Sensible starter split when expanding from 1 row to 2 rows.
        _rows.first.controller.text = '50';
      }
      _rows.add(_DraftAllocationRow(activityId: nextActivity.id, initialPct: '0'));
      _recomputeLastRowRemainder();
    });
  }

  void _removeRow(int index) {
    if (_rows.length <= 1) return;
    setState(() {
      _failure = null;
      _rows[index].dispose();
      _rows.removeAt(index);
      _autoBalanceLastRow = true;
      _recomputeLastRowRemainder();
    });
  }

  List<AllocationDraftItem>? _tryBuildDraftItems() {
    final items = <AllocationDraftItem>[];
    for (final row in _rows) {
      final parsed = IndonesianNumberParser.tryParse(row.controller.text);
      if (parsed == null) return null;
      items.add(AllocationDraftItem(activityId: row.activityId, sharePct: parsed));
    }
    return items;
  }

  Decimal _currentTotal() {
    var sum = Decimal.zero;
    for (final row in _rows) {
      final parsed = IndonesianNumberParser.tryParse(row.controller.text);
      if (parsed != null) sum += parsed;
    }
    return sum;
  }

  bool _hasDuplicateActivity() {
    final seen = <String>{};
    for (final row in _rows) {
      if (!seen.add(row.activityId)) return true;
    }
    return false;
  }

  bool _hasNonPositiveRow() {
    for (final row in _rows) {
      final parsed = IndonesianNumberParser.tryParse(row.controller.text);
      if (parsed == null || parsed <= Decimal.zero) return true;
    }
    return false;
  }

  Future<void> _save() async {
    final items = _tryBuildDraftItems();
    if (items == null || !AllocationMath.isValidDraft(items)) return;

    setState(() {
      _isSubmitting = true;
      _failure = null;
    });
    try {
      await ref.read(resourceCostsProvider.notifier).saveAllocations(
            resourceCostId: widget.resourceCostId,
            items: items,
          );
      if (!mounted) return;
      context.pop();
    } catch (error) {
      if (!mounted) return;
      setState(() => _failure = AppErrorMapper.map(error));
    } finally {
      if (mounted) {
        setState(() => _isSubmitting = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final costAsync = ref.watch(resourceCostDetailProvider(widget.resourceCostId));
    final activitiesAsync = ref.watch(activitiesProvider);
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        leading: const EditorialBackButton(),
        title: const Text('Alokasi Biaya 100%'),
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(1),
          child: Divider(height: 1),
        ),
      ),
      body: costAsync.when(
        loading: () => const AppLoadingView(message: 'Memuat data biaya...'),
        error: (error, _) {
          final failure = AppErrorMapper.map(error);
          return AppErrorView(
            message: failure.message,
            actionHint: failure.actionHint,
            onRetry: () =>
                ref.invalidate(resourceCostDetailProvider(widget.resourceCostId)),
          );
        },
        data: (cost) => activitiesAsync.when(
          loading: () =>
              const AppLoadingView(message: 'Memuat daftar aktivitas...'),
          error: (error, _) {
            final failure = AppErrorMapper.map(error);
            return AppErrorView(
              message: failure.message,
              actionHint: failure.actionHint,
              onRetry: () => ref.read(activitiesProvider.notifier).reload(),
            );
          },
          data: (activities) {
            if (activities.isEmpty) {
              return const Padding(
                padding: EdgeInsets.all(AppSpacing.lg),
                child: AppEmptyView(
                  icon: Icons.tune_outlined,
                  title: 'Belum ada aktivitas',
                  description:
                      'Buat minimal satu aktivitas terlebih dahulu sebelum '
                      'mengalokasikan biaya sumber daya.',
                ),
              );
            }

            _initializeRows(cost, activities);

            final total = _currentTotal();
            final hasDup = _hasDuplicateActivity();
            final hasNonPos = _hasNonPositiveRow();
            final isExact100 = total == AllocationMath.hundred && !hasDup && !hasNonPos;
            final canAddMore = _rows.length < activities.length;

            final totalLabel =
                'Total ${CurrencyFormatter.formatDecimal(total, maxFractionDigits: 4)}%';

            return ListView(
              padding: const EdgeInsets.all(AppSpacing.lg),
              children: [
                AccentTitle(prefix: 'Alokasi ', accentWord: cost.name),
                const SizedBox(height: AppSpacing.sm),
                BracketCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Nominal biaya bulanan', style: theme.textTheme.bodySmall),
                      const SizedBox(height: 4),
                      Text(
                        CurrencyFormatter.formatRupiah(cost.amount),
                        style: theme.textTheme.displayMedium?.copyWith(
                          color: AppColors.accent,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Container(
                        key: const Key('allocation_total_indicator'),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: isExact100
                              ? AppColors.successSurface
                              : AppColors.dangerSurface,
                          borderRadius: BorderRadius.circular(AppRadius.button),
                          border: Border.all(
                            color: isExact100
                                ? AppColors.success
                                : AppColors.danger,
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              isExact100
                                  ? Icons.check_circle_outline
                                  : Icons.error_outline,
                              size: 18,
                              color: isExact100
                                  ? AppColors.success
                                  : AppColors.danger,
                            ),
                            const SizedBox(width: 8),
                            Text(
                              totalLabel,
                              style: theme.textTheme.titleMedium?.copyWith(
                                color: isExact100
                                    ? AppColors.success
                                    : AppColors.danger,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (hasDup) ...[
                        const SizedBox(height: 8),
                        Text(
                          'Aktivitas tidak boleh dobel dalam satu alokasi.',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: AppColors.danger,
                          ),
                        ),
                      ] else if (hasNonPos) ...[
                        const SizedBox(height: 8),
                        Text(
                          'Setiap baris alokasi harus memiliki persentase lebih dari 0%.',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: AppColors.danger,
                          ),
                        ),
                      ] else if (total != AllocationMath.hundred) ...[
                        const SizedBox(height: 8),
                        Text(
                          'Total alokasi biaya harus tepat 100 persen agar dapat disimpan.',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: AppColors.danger,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                Text(
                  'Baris terakhir otomatis menghitung sisa persentase menuju 100%.',
                  style: theme.textTheme.bodySmall,
                ),
                const SizedBox(height: AppSpacing.md),
                for (var i = 0; i < _rows.length; i++) ...[
                  _AllocationRowCard(
                    index: i,
                    isLast: i == _rows.length - 1,
                    row: _rows[i],
                    activities: activities,
                    resourceAmount: cost.amount,
                    canRemove: _rows.length > 1,
                    onActivityChanged: (actId) {
                      setState(() {
                        _rows[i].activityId = actId;
                        _failure = null;
                      });
                    },
                    onPercentChanged: (value) {
                      setState(() {
                        _failure = null;
                        if (i == _rows.length - 1) {
                          // User edited last row manually -> disable auto-overwrite so user sees exact sum/red warning
                          _autoBalanceLastRow = false;
                        } else {
                          _autoBalanceLastRow = true;
                          _recomputeLastRowRemainder();
                        }
                      });
                    },
                    onRemove: () => _removeRow(i),
                  ),
                  const SizedBox(height: 10),
                ],
                if (canAddMore) ...[
                  SecondaryButton(
                    key: const Key('allocation_add_row_button'),
                    label: 'Tambah Baris Aktivitas',
                    onPressed: _isSubmitting ? null : () => _addRow(activities),
                  ),
                  const SizedBox(height: AppSpacing.md),
                ],
                if (_failure != null) ...[
                  InlineErrorBanner(
                    message: _failure!.message,
                    actionHint: _failure!.actionHint,
                  ),
                  const SizedBox(height: AppSpacing.md),
                ],
                PrimaryButton(
                  key: const Key('allocation_save_button'),
                  label: 'Simpan Alokasi 100%',
                  isLoading: _isSubmitting,
                  onPressed: isExact100 ? _save : null,
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _AllocationRowCard extends StatelessWidget {
  const _AllocationRowCard({
    required this.index,
    required this.isLast,
    required this.row,
    required this.activities,
    required this.resourceAmount,
    required this.canRemove,
    required this.onActivityChanged,
    required this.onPercentChanged,
    required this.onRemove,
  });

  final int index;
  final bool isLast;
  final _DraftAllocationRow row;
  final List<Activity> activities;
  final Decimal resourceAmount;
  final bool canRemove;
  final ValueChanged<String> onActivityChanged;
  final ValueChanged<String> onPercentChanged;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final parsedPct = IndonesianNumberParser.tryParse(row.controller.text);
    final indicative = (parsedPct != null && parsedPct > Decimal.zero)
        ? AllocationMath.indicativeAmount(
            resourceAmount: resourceAmount,
            sharePct: parsedPct,
          )
        : null;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<String>(
                    key: Key('allocation_activity_$index'),
                    initialValue: row.activityId,
                    decoration: InputDecoration(
                      labelText: isLast
                          ? 'Aktivitas (baris sisa otomatis)'
                          : 'Aktivitas',
                    ),
                    items: [
                      for (final act in activities)
                        DropdownMenuItem(
                          value: act.id,
                          child: Text(act.name),
                        ),
                    ],
                    onChanged: (value) {
                      if (value != null) onActivityChanged(value);
                    },
                  ),
                ),
                if (canRemove) ...[
                  const SizedBox(width: 4),
                  IconButton(
                    key: Key('allocation_remove_$index'),
                    tooltip: 'Hapus baris',
                    constraints:
                        const BoxConstraints(minWidth: 44, minHeight: 44),
                    onPressed: onRemove,
                    icon: const Icon(
                      Icons.close,
                      size: 20,
                      color: AppColors.muted,
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: TextFormField(
                    key: Key('allocation_pct_$index'),
                    controller: row.controller,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    onChanged: onPercentChanged,
                    decoration: const InputDecoration(
                      labelText: 'Porsi (%)',
                      suffixText: '%',
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text('Perkiraan porsi', style: theme.textTheme.bodySmall),
                      const SizedBox(height: 2),
                      Text(
                        indicative == null
                            ? '-'
                            : CurrencyFormatter.formatRupiah(indicative),
                        style: theme.textTheme.titleMedium?.copyWith(
                          color: AppColors.ink,
                        ),
                      ),
                    ],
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
