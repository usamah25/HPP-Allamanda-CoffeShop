import 'package:allamanda_hpp/core/errors/app_failure.dart';
import 'package:allamanda_hpp/core/formatters/currency_formatter.dart';
import 'package:allamanda_hpp/core/period/period_provider.dart';
import 'package:allamanda_hpp/core/theme/app_colors.dart';
import 'package:allamanda_hpp/core/widgets/bracket_card.dart';
import 'package:allamanda_hpp/core/widgets/editorial_primitives.dart';
import 'package:allamanda_hpp/core/widgets/state_views.dart';
import 'package:allamanda_hpp/core/widgets/status_badge.dart';
import 'package:allamanda_hpp/features/expenses/domain/expense_models.dart';
import 'package:allamanda_hpp/features/expenses/presentation/expense_providers.dart';
import 'package:allamanda_hpp/features/history/domain/calculation_history_models.dart';
import 'package:allamanda_hpp/features/history/presentation/history_providers.dart';
import 'package:allamanda_hpp/features/reports/presentation/period_export_card.dart';
import 'package:decimal/decimal.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Clean, jargon-free Monthly Expense Report inside Tab 5 (`Laporan` → `Pengeluaran`).
///
/// Displays monthly totals, MoM comparison, category breakdown, trend chart,
/// menu HPP comparison across months, subtle data-origin note (when applicable),
/// and PDF/Excel export.
class ExpenseReportTab extends ConsumerWidget {
  const ExpenseReportTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final period = ref.watch(selectedPeriodProvider);
    final summaryAsync = ref.watch(expenseSummaryProvider);
    final origin = ref.watch(periodDataOriginProvider).asData?.value;
    final allExpenses =
        ref.watch(allExpensesProvider).asData?.value ?? const [];
    final allHistory =
        ref.watch(allCalculationsProvider).asData?.value ?? const [];
    final periodSnapshots = allHistory
        .where((r) => normalizePeriod(r.period) == normalizePeriod(period))
        .toList(growable: false);
    final trends = ExpenseAggregator.buildMonthlyTrends(allExpenses);
    final theme = Theme.of(context);

    return RefreshIndicator(
      color: AppColors.accent,
      onRefresh: () async {
        ref.invalidate(expenseSummaryProvider);
        ref.invalidate(periodDataOriginProvider);
        ref.invalidate(allExpensesProvider);
      },
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 32),
        children: [
          const PeriodSelectorBar(),
          if (origin?.subtleNote != null) ...[
            const SizedBox(height: 10),
            Container(
              key: const Key('report_seed_origin_note'),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: AppColors.line),
              ),
              child: Text(
                'Catatan: ${origin!.subtleNote!}',
                style: theme.textTheme.bodySmall?.copyWith(fontSize: 11.5),
              ),
            ),
          ],
          const SizedBox(height: 14),
          summaryAsync.when(
            loading: () =>
                const AppLoadingView(message: 'Menyusun laporan pengeluaran...'),
            error: (err, _) {
              final f = AppErrorMapper.map(err);
              return AppErrorView(
                message: f.message,
                actionHint: f.actionHint,
                onRetry: () {
                  ref.invalidate(expenseSummaryProvider);
                  ref.invalidate(periodDataOriginProvider);
                },
              );
            },
            data: (summary) {
              if (summary.isEmpty) {
                return Column(
                  children: [
                    const AppEmptyView(
                      icon: Icons.receipt_long_outlined,
                      title: 'Belum ada pengeluaran pada bulan ini',
                      description:
                          'Catat transaksi atau salin biaya bulan lalu melalui tab Biaya '
                          'untuk melihat ringkasan dan perbandingan antarbulan.',
                    ),
                    const SizedBox(height: 16),
                    PeriodExportCard(
                      period: period,
                      periodRecords: periodSnapshots,
                    ),
                  ],
                );
              }

              final deltaPct = summary.deltaPercentVsPrevious;
              final hasPrev = summary.previousPeriodTotal > Decimal.zero;

              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  BracketCard(
                    key: const Key('expense_report_hero_card'),
                    padding: const EdgeInsets.all(18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: SectionMicroLabel(
                                'Total pengeluaran ${formatPeriodIndonesian(summary.period)}',
                              ),
                            ),
                            if (hasPrev && deltaPct != null)
                              StatusBadge(
                                label:
                                    '${summary.deltaVsPrevious >= Decimal.zero ? '+' : ''}${CurrencyFormatter.formatDecimal(deltaPct, maxFractionDigits: 1)}%',
                                foregroundColor:
                                    summary.deltaVsPrevious > Decimal.zero
                                        ? AppColors.warning
                                        : AppColors.success,
                                backgroundColor: AppColors.background,
                                borderColor:
                                    summary.deltaVsPrevious > Decimal.zero
                                        ? AppColors.warning
                                        : AppColors.success,
                              ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          CurrencyFormatter.formatRupiah(summary.totalAll),
                          style: theme.textTheme.displayMedium?.copyWith(
                            color: AppColors.accent,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          '${summary.transactionCount} transaksi · '
                          'Kas keluar ${CurrencyFormatter.formatRupiah(summary.totalCash)}'
                          '${summary.totalNonCash > Decimal.zero ? ' · Penyusutan ${CurrencyFormatter.formatRupiah(summary.totalNonCash)}' : ''}',
                          style: theme.textTheme.bodySmall,
                        ),
                        if (hasPrev) ...[
                          const SizedBox(height: 4),
                          Text(
                            'Dibanding ${formatPeriodShortIndonesian(summary.previousPeriod)} '
                            '(${CurrencyFormatter.formatRupiah(summary.previousPeriodTotal)}): '
                            '${summary.deltaVsPrevious >= Decimal.zero ? '+' : ''}${CurrencyFormatter.formatRupiah(summary.deltaVsPrevious)}',
                            style: theme.textTheme.bodySmall,
                          ),
                        ],
                        const SizedBox(height: 12),
                        const Divider(height: 1),
                        KeyValueLine(
                          label: 'Belanja bahan baku & kemasan',
                          value: CurrencyFormatter.formatRupiah(
                            summary.directMaterialTotal,
                          ),
                          trailingDetail: _pctText(
                            summary.directMaterialTotal,
                            summary.totalAll,
                          ),
                        ),
                        KeyValueLine(
                          label: 'Gaji & tenaga kerja (masuk HPP)',
                          value: CurrencyFormatter.formatRupiah(
                            summary.abcLaborTotal,
                          ),
                          valueColor: AppColors.accent,
                          trailingDetail: _pctText(
                            summary.abcLaborTotal,
                            summary.totalAll,
                          ),
                        ),
                        KeyValueLine(
                          label: 'Operasional produksi (masuk HPP)',
                          value: CurrencyFormatter.formatRupiah(
                            summary.abcOverheadTotal,
                          ),
                          valueColor: AppColors.accent,
                          trailingDetail: _pctText(
                            summary.abcOverheadTotal,
                            summary.totalAll,
                          ),
                        ),
                        KeyValueLine(
                          label: 'Biaya usaha lainnya (non-HPP)',
                          value: CurrencyFormatter.formatRupiah(
                            summary.periodExpenseTotal,
                          ),
                          trailingDetail: _pctText(
                            summary.periodExpenseTotal,
                            summary.totalAll,
                          ),
                        ),
                        KeyValueLine(
                          label: 'Biaya tak terduga',
                          value: CurrencyFormatter.formatRupiah(
                            summary.unexpectedExpenseTotal,
                          ),
                          trailingDetail: _pctText(
                            summary.unexpectedExpenseTotal,
                            summary.totalAll,
                          ),
                          showDivider: false,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 22),
                  SectionMicroLabel(
                    'Rincian per kategori (${summary.byCategory.length})',
                  ),
                  const SizedBox(height: 8),
                  for (final cat in summary.byCategory)
                    _ReportCategoryRow(
                      item: cat,
                      grandTotal: summary.totalAll,
                    ),
                  const SizedBox(height: 22),
                  const SectionMicroLabel('Perbandingan biaya antarbulan'),
                  const SizedBox(height: 8),
                  _MonthlyTrendSection(trends: trends),
                  if (_hasMultiMonthSnapshots(allHistory)) ...[
                    const SizedBox(height: 22),
                    _HppPeriodComparisonSection(allHistory: allHistory),
                  ],
                  const SizedBox(height: 22),
                  PeriodExportCard(
                    period: period,
                    periodRecords: periodSnapshots,
                  ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  static String _pctText(Decimal part, Decimal total) {
    if (total <= Decimal.zero) return '0%';
    final pct = ((part * Decimal.fromInt(100)) / total)
        .toDecimal(scaleOnInfinitePrecision: 1);
    return '${CurrencyFormatter.formatDecimal(pct, maxFractionDigits: 1)}%';
  }

  static bool _hasMultiMonthSnapshots(List<CalculationRecord> records) {
    final periods = records.map((r) => normalizePeriod(r.period)).toSet();
    return periods.length >= 2;
  }
}

class _ReportCategoryRow extends StatelessWidget {
  const _ReportCategoryRow({required this.item, required this.grandTotal});

  final CategoryExpenseBreakdown item;
  final Decimal grandTotal;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final pct = item.sharePercentOf(grandTotal);
    final ratio = grandTotal > Decimal.zero
        ? (item.totalAmount.toDouble() / grandTotal.toDouble()).clamp(0.0, 1.0)
        : 0.0;

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '${item.categoryName} (${item.transactionCount})',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: AppColors.ink,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '${CurrencyFormatter.formatRupiah(item.totalAmount)} · ${CurrencyFormatter.formatDecimal(pct, maxFractionDigits: 1)}%',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: AppColors.ink,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          EditorialProgressBar(
            progress: ratio,
            color: item.classification.isAbcEligible
                ? AppColors.accent
                : AppColors.ink,
          ),
        ],
      ),
    );
  }
}

class _MonthlyTrendSection extends StatelessWidget {
  const _MonthlyTrendSection({required this.trends});

  final List<MonthlyExpenseTrendPoint> trends;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (trends.length < 2) {
      return Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(AppRadius.card),
          border: Border.all(color: AppColors.line),
        ),
        child: Text(
          'Catat minimal 2 bulan pengeluaran untuk melihat perbandingan tren bulanan.',
          style: theme.textTheme.bodySmall,
        ),
      );
    }

    final maxY = trends.fold<double>(
      0,
      (m, p) => p.totalAll.toDouble() > m ? p.totalAll.toDouble() : m,
    );

    return Column(
      children: [
        Container(
          height: 175,
          padding: const EdgeInsets.fromLTRB(16, 18, 18, 10),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(AppRadius.card),
            border: Border.all(color: AppColors.line),
          ),
          child: LineChart(
            LineChartData(
              minY: 0,
              maxY: maxY * 1.15,
              gridData: const FlGridData(show: true, drawVerticalLine: false),
              borderData: FlBorderData(show: false),
              titlesData: FlTitlesData(
                leftTitles:
                    const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                rightTitles:
                    const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                topTitles:
                    const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                bottomTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    interval: 1,
                    reservedSize: 24,
                    getTitlesWidget: (val, _) {
                      final i = val.round();
                      if (i < 0 ||
                          i >= trends.length ||
                          (val - i).abs() > 0.01) {
                        return const SizedBox.shrink();
                      }
                      return Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Text(
                          formatPeriodShortIndonesian(trends[i].period),
                          style: const TextStyle(
                            fontSize: 10.5,
                            color: AppColors.muted,
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),
              lineBarsData: [
                LineChartBarData(
                  spots: [
                    for (var i = 0; i < trends.length; i++)
                      FlSpot(i.toDouble(), trends[i].totalAll.toDouble()),
                  ],
                  isCurved: false,
                  color: AppColors.ink,
                  barWidth: 2.4,
                  dotData: const FlDotData(show: true),
                ),
                LineChartBarData(
                  spots: [
                    for (var i = 0; i < trends.length; i++)
                      FlSpot(
                        i.toDouble(),
                        trends[i].abcEligibleTotal.toDouble(),
                      ),
                  ],
                  isCurved: false,
                  color: AppColors.accent,
                  barWidth: 2.4,
                  dotData: const FlDotData(show: true),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 8),
        const Row(
          children: [
            _LegendDot(color: AppColors.ink, label: 'Total Pengeluaran'),
            SizedBox(width: 14),
            _LegendDot(color: AppColors.accent, label: 'Biaya Operasional HPP'),
          ],
        ),
        const SizedBox(height: 8),
        for (var i = 0; i < trends.length; i++)
          KeyValueLine(
            label:
                '${formatPeriodIndonesian(trends[i].period)} (${trends[i].transactionCount} tx)',
            value: CurrencyFormatter.formatRupiah(trends[i].totalAll),
            trailingDetail:
                'HPP Ops: ${CurrencyFormatter.formatRupiah(trends[i].abcEligibleTotal)}',
            showDivider: i < trends.length - 1,
          ),
      ],
    );
  }
}

class _LegendDot extends StatelessWidget {
  const _LegendDot({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 9,
          height: 9,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 5),
        Text(
          label,
          style: Theme.of(context).textTheme.bodySmall?.copyWith(fontSize: 11.5),
        ),
      ],
    );
  }
}

class _HppPeriodComparisonSection extends StatelessWidget {
  const _HppPeriodComparisonSection({required this.allHistory});

  final List<CalculationRecord> allHistory;

  @override
  Widget build(BuildContext context) {
    final periods = allHistory
        .map((r) => normalizePeriod(r.period))
        .toSet()
        .toList()
      ..sort();
    final older = periods[periods.length - 2];
    final newer = periods.last;

    Map<String, CalculationRecord> latestByProduct(DateTime p) {
      final map = <String, CalculationRecord>{};
      for (final r in allHistory) {
        if (normalizePeriod(r.period) != p) continue;
        final key = r.productId ?? r.productName;
        final cur = map[key];
        if (cur == null || r.calculatedAt.isAfter(cur.calculatedAt)) {
          map[key] = r;
        }
      }
      return map;
    }

    final oldMap = latestByProduct(older);
    final newMap = latestByProduct(newer);
    final commonIds = oldMap.keys.where(newMap.containsKey).toList()
      ..sort(
        (a, b) => oldMap[a]!.productName.compareTo(oldMap[b]!.productName),
      );
    if (commonIds.isEmpty) return const SizedBox.shrink();

    final theme = Theme.of(context);
    return Column(
      key: const Key('hpp_period_comparison_section'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionMicroLabel(
          'Perubahan HPP menu (${formatPeriodShortIndonesian(older)} → ${formatPeriodShortIndonesian(newer)})',
        ),
        const SizedBox(height: 6),
        for (var i = 0; i < commonIds.length; i++)
          Builder(
            builder: (context) {
              final o = oldMap[commonIds[i]]!;
              final n = newMap[commonIds[i]]!;
              final diff = n.unitCost - o.unitCost;
              final pct = o.unitCost > Decimal.zero
                  ? ((diff * Decimal.fromInt(100)) / o.unitCost)
                      .toDecimal(scaleOnInfinitePrecision: 1)
                  : Decimal.zero;
              return KeyValueLine(
                label: n.productName,
                subtitle:
                    '${CurrencyFormatter.formatRupiah(o.unitCost)} → ${CurrencyFormatter.formatRupiah(n.unitCost)} '
                    '· Harga jual ${CurrencyFormatter.formatRupiah(n.suggestedPrice)}',
                value:
                    '${diff >= Decimal.zero ? '+' : ''}${CurrencyFormatter.formatRupiah(diff)}',
                valueColor: diff > Decimal.zero
                    ? AppColors.warning
                    : AppColors.success,
                trailingDetail:
                    '${diff >= Decimal.zero ? '+' : ''}${CurrencyFormatter.formatDecimal(pct, maxFractionDigits: 1)}%',
                showDivider: i < commonIds.length - 1,
              );
            },
          ),
        const SizedBox(height: 4),
        Text(
          'Membandingkan hasil HPP terbaru tiap menu pada dua bulan terakhir.',
          style: theme.textTheme.bodySmall?.copyWith(fontSize: 11),
        ),
      ],
    );
  }
}
