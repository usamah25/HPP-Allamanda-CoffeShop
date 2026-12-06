import 'package:allamanda_hpp/core/errors/app_failure.dart';
import 'package:allamanda_hpp/core/formatters/currency_formatter.dart';
import 'package:allamanda_hpp/core/period/period_provider.dart';
import 'package:allamanda_hpp/core/router/app_router.dart';
import 'package:allamanda_hpp/core/theme/app_colors.dart';
import 'package:allamanda_hpp/core/widgets/bracket_card.dart';
import 'package:allamanda_hpp/core/widgets/editorial_primitives.dart';
import 'package:allamanda_hpp/core/widgets/editorial_selector.dart';
import 'package:allamanda_hpp/core/widgets/state_views.dart';
import 'package:allamanda_hpp/core/widgets/status_badge.dart';
import 'package:allamanda_hpp/features/history/domain/calculation_history_models.dart';
import 'package:allamanda_hpp/features/history/presentation/history_providers.dart';
import 'package:allamanda_hpp/features/readiness/presentation/readiness_providers.dart';
import 'package:allamanda_hpp/features/reports/domain/report_aggregator.dart';
import 'package:allamanda_hpp/features/reports/domain/report_models.dart';
import 'package:decimal/decimal.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

/// Sub-tab inside Tab 5 (`Laporan`): Cost Composition & Monthly HPP Trends (`US-603`).
///
/// Visualizes exclusively immutable server snapshots from `public.calculations` via `fl_chart`.
/// Never fabricates dummy data when snapshots are missing or only one period exists.
class CostTrendsTab extends ConsumerStatefulWidget {
  const CostTrendsTab({
    super.key,
    this.exportSectionBuilder,
  });

  /// Optional slot injected by US-604 for Period Report PDF/Excel export controls.
  final Widget Function(
    BuildContext context,
    DateTime period,
    List<CalculationRecord> periodRecords,
  )? exportSectionBuilder;

  @override
  ConsumerState<CostTrendsTab> createState() => _CostTrendsTabState();
}

class _CostTrendsTabState extends ConsumerState<CostTrendsTab> {
  String? _selectedProductKey;

  @override
  Widget build(BuildContext context) {
    final period = ref.watch(selectedPeriodProvider);
    final allAsync = ref.watch(allCalculationsProvider);
    final readiness = ref.watch(dataReadinessProvider).asData?.value;
    final theme = Theme.of(context);

    return RefreshIndicator(
      color: AppColors.accent,
      onRefresh: () async {
        ref.invalidate(allCalculationsProvider);
        ref.invalidate(periodCalculationsProvider);
        ref.invalidate(dataReadinessProvider);
      },
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
        children: [
          const PeriodSelectorBar(),
          if (readiness != null && readiness.estimateInputs > 0) ...[
            const SizedBox(height: 12),
            Container(
              key: const Key('analytics_estimate_notice'),
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: AppColors.warningSurface,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: AppColors.warningBorder),
              ),
              child: Text(
                'Status data periode ini: ${readiness.estimateInputs} dari '
                '${readiness.totalInputs} masukan masih berstatus estimasi.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: AppColors.warningText,
                ),
              ),
            ),
          ],
          const SizedBox(height: 16),
          allAsync.when(
            loading: () => const AppLoadingView(
              message: 'Memuat data analisis dari riwayat HPP...',
            ),
            error: (error, _) {
              final failure = AppErrorMapper.map(error);
              return AppErrorView(
                message: failure.message,
                actionHint: failure.actionHint,
                onRetry: () => ref.invalidate(allCalculationsProvider),
              );
            },
            data: (allRecords) {
              final composition = ReportAggregator.buildCostComposition(
                records: allRecords,
                period: period,
              );
              final trends = ReportAggregator.buildMonthlyTrends(allRecords);
              final periodRecords = ReportAggregator.latestSnapshotsForPeriod(
                records: allRecords,
                period: period,
              );

              final effectiveProductKey = trends.any(
                (s) => s.productGroupKey == _selectedProductKey,
              )
                  ? _selectedProductKey
                  : (trends.isNotEmpty ? trends.first.productGroupKey : null);
              final selectedSeries = effectiveProductKey == null
                  ? null
                  : trends.firstWhere(
                      (s) => s.productGroupKey == effectiveProductKey,
                    );

              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (widget.exportSectionBuilder != null) ...[
                    widget.exportSectionBuilder!(context, period, periodRecords),
                    const SizedBox(height: 20),
                  ],
                  const SectionMicroLabel('Komposisi biaya per menu'),
                  const SizedBox(height: 4),
                  Text(
                    'Proporsi Bahan Baku, Tenaga Kerja, dan Overhead dari snapshot '
                    'terakhir setiap menu pada ${formatPeriodIndonesian(period)}.',
                    style: theme.textTheme.bodySmall,
                  ),
                  const SizedBox(height: 12),
                  if (composition.isEmpty)
                    AppEmptyView(
                      icon: Icons.bar_chart_outlined,
                      title: 'Belum ada riwayat pada ${formatPeriodIndonesian(period)}',
                      description:
                          'Simpan minimal 1 perhitungan HPP pada periode ini untuk '
                          'melihat grafik komposisi biaya.',
                      actionLabel: 'Hitung HPP',
                      onAction: () => context.push(AppRoutes.hppCalculation()),
                    )
                  else
                    _CostCompositionSection(items: composition),
                  const SizedBox(height: 24),
                  const SectionMicroLabel('Tren HPP bulanan'),
                  const SizedBox(height: 4),
                  Text(
                    'Pergerakan HPP dan harga jual antar periode berdasarkan riwayat permanen.',
                    style: theme.textTheme.bodySmall,
                  ),
                  const SizedBox(height: 12),
                  if (selectedSeries == null)
                    AppEmptyView(
                      icon: Icons.show_chart_outlined,
                      title: 'Belum ada data tren bulanan',
                      description:
                          'Simpan riwayat HPP di dua periode berbeda untuk memantau '
                          'perubahan biaya dari bulan ke bulan.',
                      actionLabel: 'Hitung HPP',
                      onAction: () => context.push(AppRoutes.hppCalculation()),
                    )
                  else ...[
                    if (trends.length > 1) ...[
                      EditorialSelectorField<String>(
                        key: const Key('trend_product_selector'),
                        value: selectedSeries.productGroupKey,
                        labelText: 'Pilih Menu untuk Tren',
                        sheetTitle: 'Pilih Menu untuk Tren HPP',
                        leadingIcon: Icons.show_chart_rounded,
                        searchHint: 'Cari menu...',
                        compact: true,
                        options: [
                          for (final s in trends)
                            EditorialOption<String>(
                              value: s.productGroupKey,
                              label: s.productName,
                            ),
                        ],
                        onChanged: (value) =>
                            setState(() => _selectedProductKey = value),
                      ),
                      const SizedBox(height: 14),
                    ],
                    _MonthlyTrendSection(series: selectedSeries),
                  ],
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

String _rp(Decimal v) => CurrencyFormatter.formatRupiah(v);

String _pct(Decimal v) =>
    '${CurrencyFormatter.formatDecimal(v, maxFractionDigits: 1)}%';

String _compactRp(double value) {
  if (value >= 1000000) {
    return '${(value / 1000000).toStringAsFixed(1)}jt';
  }
  if (value >= 1000) {
    return '${(value / 1000).toStringAsFixed(0)}rb';
  }
  return value.toStringAsFixed(0);
}

class _CostCompositionSection extends StatelessWidget {
  const _CostCompositionSection({required this.items});

  final List<CostCompositionItem> items;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    var maxTotal = 0.0;
    for (final item in items) {
      final total = item.totalCost.toDouble();
      if (total > maxTotal) maxTotal = total;
    }
    final chartMaxY = maxTotal <= 0 ? 1000.0 : (maxTotal * 1.15);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Wrap(
          spacing: 14,
          runSpacing: 6,
          children: [
            _LegendDot(color: AppColors.ink, label: 'Bahan baku'),
            _LegendDot(color: AppColors.accent, label: 'Tenaga kerja'),
            _LegendDot(color: AppColors.navInactive, label: 'Overhead'),
          ],
        ),
        const SizedBox(height: 12),
        Container(
          key: const Key('cost_composition_chart'),
          height: 220,
          padding: const EdgeInsets.fromLTRB(8, 16, 12, 8),
          decoration: BoxDecoration(
            color: AppColors.background,
            borderRadius: BorderRadius.circular(AppRadius.card),
            border: Border.all(color: AppColors.line),
          ),
          child: BarChart(
            BarChartData(
              alignment: BarChartAlignment.spaceAround,
              maxY: chartMaxY,
              gridData: FlGridData(
                show: true,
                drawVerticalLine: false,
                getDrawingHorizontalLine: (_) => const FlLine(
                  color: AppColors.line,
                  strokeWidth: 1,
                ),
              ),
              borderData: FlBorderData(show: false),
              barTouchData: BarTouchData(
                touchTooltipData: BarTouchTooltipData(
                  getTooltipColor: (_) => AppColors.ink,
                  getTooltipItem: (group, groupIndex, rod, rodIndex) {
                    final item = items[group.x];
                    return BarTooltipItem(
                      '${item.productName}\nHPP ${_rp(item.unitCost)}',
                      const TextStyle(
                        color: AppColors.background,
                        fontSize: 11,
                        fontWeight: FontWeight.w500,
                      ),
                    );
                  },
                ),
              ),
              titlesData: FlTitlesData(
                topTitles: const AxisTitles(
                  sideTitles: SideTitles(showTitles: false),
                ),
                rightTitles: const AxisTitles(
                  sideTitles: SideTitles(showTitles: false),
                ),
                leftTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    reservedSize: 44,
                    getTitlesWidget: (value, meta) {
                      if (value == meta.max) return const SizedBox.shrink();
                      return Text(
                        _compactRp(value),
                        style: theme.textTheme.bodySmall?.copyWith(fontSize: 10),
                      );
                    },
                  ),
                ),
                bottomTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    reservedSize: 32,
                    getTitlesWidget: (value, _) {
                      final idx = value.toInt();
                      if (idx < 0 || idx >= items.length) {
                        return const SizedBox.shrink();
                      }
                      final name = items[idx].productName;
                      final shortName = name.length > 12
                          ? '${name.substring(0, 11)}…'
                          : name;
                      return Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Text(
                          shortName,
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontSize: 10,
                            color: AppColors.ink,
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),
              barGroups: [
                for (var i = 0; i < items.length; i++) _buildBarGroup(i, items[i]),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        for (var i = 0; i < items.length; i++)
          InkWell(
            key: Key('composition_row_${items[i].recordId}'),
            onTap: () =>
                context.push(AppRoutes.calculationDetail(items[i].recordId)),
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 10),
              decoration: BoxDecoration(
                border: i < items.length - 1
                    ? const Border(bottom: BorderSide(color: AppColors.line))
                    : null,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          items[i].productName,
                          style: theme.textTheme.titleMedium,
                        ),
                      ),
                      Text(
                        _rp(items[i].unitCost),
                        style: theme.textTheme.titleMedium?.copyWith(
                          color: AppColors.accent,
                          fontWeight: FontWeight.w600,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Bahan ${_rp(items[i].materialCost)} (${_pct(items[i].materialPct)}) · '
                    'Tenaga ${_rp(items[i].laborCost)} (${_pct(items[i].laborPct)}) · '
                    'Overhead ${_rp(items[i].overheadCost)} (${_pct(items[i].overheadPct)})',
                    style: theme.textTheme.bodySmall,
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  BarChartGroupData _buildBarGroup(int index, CostCompositionItem item) {
    final m = item.materialCost.toDouble();
    final l = item.laborCost.toDouble();
    final o = item.overheadCost.toDouble();
    final total = m + l + o;
    return BarChartGroupData(
      x: index,
      barRods: [
        BarChartRodData(
          toY: total,
          width: 24,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(4)),
          rodStackItems: [
            BarChartRodStackItem(0, m, AppColors.ink),
            BarChartRodStackItem(m, m + l, AppColors.accent),
            BarChartRodStackItem(m + l, total, AppColors.navInactive),
          ],
        ),
      ],
    );
  }
}

class _MonthlyTrendSection extends StatelessWidget {
  const _MonthlyTrendSection({required this.series});

  final ProductTrendSeries series;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    if (!series.hasMultiPeriodTrend) {
      final only = series.points.first;
      return BracketCard(
        key: const Key('trend_single_period_card'),
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(series.productName, style: theme.textTheme.titleMedium),
            const SizedBox(height: 4),
            Text(
              'Baru tersedia 1 periode (${formatPeriodIndonesian(only.period)}): '
              'HPP ${_rp(only.unitCost)} · Harga jual ${_rp(only.suggestedPrice)}.',
              style: theme.textTheme.bodyMedium,
            ),
            const SizedBox(height: 8),
            Text(
              'Simpan riwayat HPP pada periode lain untuk menampilkan grafik garis tren bulanan.',
              style: theme.textTheme.bodySmall,
            ),
          ],
        ),
      );
    }

    final points = series.points;
    final delta = series.latestDelta!;
    var minY = double.infinity;
    var maxY = 0.0;
    for (final p in points) {
      final u = p.unitCost.toDouble();
      final s = p.suggestedPrice.toDouble();
      if (u < minY) minY = u;
      if (s < minY) minY = s;
      if (u > maxY) maxY = u;
      if (s > maxY) maxY = s;
    }
    if (!minY.isFinite) minY = 0;
    final chartMinY = (minY * 0.85).floorToDouble().clamp(0.0, double.infinity);
    final chartMaxY = maxY <= chartMinY ? chartMinY + 1000 : (maxY * 1.12);

    final isIncrease = delta.deltaRupiah > Decimal.zero;
    final isDecrease = delta.deltaRupiah < Decimal.zero;
    final sign = isIncrease ? '+' : '';
    final pctPart = delta.deltaPct == null
        ? ''
        : ' ($sign${CurrencyFormatter.formatDecimal(delta.deltaPct!, maxFractionDigits: 1)}%)';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            const _LegendDot(color: AppColors.accent, label: 'HPP per unit'),
            const _LegendDot(color: AppColors.ink, label: 'Harga jual'),
            StatusBadge(
              label:
                  'Perubahan terakhir: $sign${_rp(delta.deltaRupiah)}$pctPart',
              foregroundColor: isIncrease
                  ? AppColors.danger
                  : (isDecrease ? AppColors.success : AppColors.ink),
              backgroundColor: isIncrease
                  ? AppColors.dangerSurface
                  : (isDecrease ? AppColors.successSurface : AppColors.surface),
              borderColor: isIncrease
                  ? AppColors.dangerBorder
                  : (isDecrease
                      ? AppColors.success.withValues(alpha: 0.35)
                      : AppColors.line),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Container(
          key: const Key('monthly_trend_chart'),
          height: 220,
          padding: const EdgeInsets.fromLTRB(8, 16, 16, 8),
          decoration: BoxDecoration(
            color: AppColors.background,
            borderRadius: BorderRadius.circular(AppRadius.card),
            border: Border.all(color: AppColors.line),
          ),
          child: LineChart(
            LineChartData(
              minX: 0,
              maxX: (points.length - 1).toDouble(),
              minY: chartMinY,
              maxY: chartMaxY,
              gridData: FlGridData(
                show: true,
                drawVerticalLine: false,
                getDrawingHorizontalLine: (_) => const FlLine(
                  color: AppColors.line,
                  strokeWidth: 1,
                ),
              ),
              borderData: FlBorderData(show: false),
              lineTouchData: LineTouchData(
                touchTooltipData: LineTouchTooltipData(
                  getTooltipColor: (_) => AppColors.ink,
                  getTooltipItems: (spots) {
                    return [
                      for (final spot in spots)
                        LineTooltipItem(
                          spot.barIndex == 0
                              ? 'HPP ${_rp(points[spot.x.toInt()].unitCost)}'
                              : 'Harga ${_rp(points[spot.x.toInt()].suggestedPrice)}',
                          TextStyle(
                            color: spot.barIndex == 0
                                ? AppColors.accent
                                : AppColors.background,
                            fontSize: 11,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                    ];
                  },
                ),
              ),
              titlesData: FlTitlesData(
                topTitles: const AxisTitles(
                  sideTitles: SideTitles(showTitles: false),
                ),
                rightTitles: const AxisTitles(
                  sideTitles: SideTitles(showTitles: false),
                ),
                leftTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    reservedSize: 44,
                    getTitlesWidget: (value, meta) {
                      if (value == meta.max || value == meta.min) {
                        return const SizedBox.shrink();
                      }
                      return Text(
                        _compactRp(value),
                        style: theme.textTheme.bodySmall?.copyWith(fontSize: 10),
                      );
                    },
                  ),
                ),
                bottomTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    interval: 1,
                    reservedSize: 28,
                    getTitlesWidget: (value, _) {
                      final idx = value.toInt();
                      if (idx < 0 ||
                          idx >= points.length ||
                          value != idx.toDouble()) {
                        return const SizedBox.shrink();
                      }
                      return Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Text(
                          formatPeriodShortIndonesian(points[idx].period),
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontSize: 10,
                            color: AppColors.ink,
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
                    for (var i = 0; i < points.length; i++)
                      FlSpot(i.toDouble(), points[i].unitCost.toDouble()),
                  ],
                  isCurved: false,
                  color: AppColors.accent,
                  barWidth: 2.5,
                  dotData: const FlDotData(show: true),
                ),
                LineChartBarData(
                  spots: [
                    for (var i = 0; i < points.length; i++)
                      FlSpot(i.toDouble(), points[i].suggestedPrice.toDouble()),
                  ],
                  isCurved: false,
                  color: AppColors.ink,
                  barWidth: 1.8,
                  dashArray: const [5, 4],
                  dotData: const FlDotData(show: true),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        for (var i = 0; i < points.length; i++)
          KeyValueLine(
            label: formatPeriodIndonesian(points[i].period),
            subtitle:
                'Harga jual ${_rp(points[i].suggestedPrice)}'
                '${points[i].revisionCount > 1 ? ' · ${points[i].revisionCount} revisi' : ''}',
            value: _rp(points[i].unitCost),
            showDivider: i < points.length - 1,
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
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        const SizedBox(width: 5),
        Text(label, style: Theme.of(context).textTheme.bodySmall),
      ],
    );
  }
}
