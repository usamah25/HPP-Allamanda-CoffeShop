import 'package:allamanda_hpp/core/period/period_provider.dart';
import 'package:allamanda_hpp/features/history/domain/calculation_history_models.dart';
import 'package:allamanda_hpp/features/reports/domain/report_models.dart';
import 'package:decimal/decimal.dart';

/// Pure-Decimal aggregator transforming immutable [CalculationRecord] snapshots
/// into cost composition breakdowns and chronological monthly trend series (`US-603`).
///
/// Rules:
/// - Zero `double` anywhere on financial arithmetic.
/// - Never recalculates HPP from live prices — uses saved snapshot values exclusively.
/// - When multiple revisions exist for the same `(product, period)`, selects the
///   latest revision (`calculatedAt` DESC, tie-break `id` DESC) and records `revisionCount`.
abstract final class ReportAggregator {
  static final Decimal _hundred = Decimal.fromInt(100);

  /// Returns the latest immutable snapshot per menu for [period], sorted by menu name.
  static List<CalculationRecord> latestSnapshotsForPeriod({
    required List<CalculationRecord> records,
    required DateTime period,
  }) {
    final normalized = normalizePeriod(period);
    final periodKey =
        '${normalized.year.toString().padLeft(4, '0')}-${normalized.month.toString().padLeft(2, '0')}';

    final byProduct = <String, List<CalculationRecord>>{};
    for (final r in records) {
      if (r.periodKey != periodKey) continue;
      byProduct.putIfAbsent(r.productGroupKey, () => <CalculationRecord>[]).add(r);
    }

    final latest = <CalculationRecord>[
      for (final group in byProduct.values) _pickLatest(group),
    ];
    latest.sort(
      (a, b) => a.productName.toLowerCase().compareTo(b.productName.toLowerCase()),
    );
    return latest;
  }

  /// Builds cost composition items for every menu with saved snapshots in [period].
  static List<CostCompositionItem> buildCostComposition({
    required List<CalculationRecord> records,
    required DateTime period,
  }) {
    final normalized = normalizePeriod(period);
    final periodKey =
        '${normalized.year.toString().padLeft(4, '0')}-${normalized.month.toString().padLeft(2, '0')}';

    final byProduct = <String, List<CalculationRecord>>{};
    for (final r in records) {
      if (r.periodKey != periodKey) continue;
      byProduct.putIfAbsent(r.productGroupKey, () => <CalculationRecord>[]).add(r);
    }

    final items = <CostCompositionItem>[];
    for (final entry in byProduct.entries) {
      final latest = _pickLatest(entry.value);
      final total = latest.totalCost;
      items.add(
        CostCompositionItem(
          recordId: latest.id,
          productGroupKey: entry.key,
          productName: latest.productName,
          period: latest.period,
          calculatedAt: latest.calculatedAt,
          materialCost: latest.materialCost,
          laborCost: latest.laborCost,
          overheadCost: latest.overheadCost,
          totalCost: total,
          unitCost: latest.unitCost,
          suggestedPrice: latest.suggestedPrice,
          materialPct: _sharePct(latest.materialCost, total),
          laborPct: _sharePct(latest.laborCost, total),
          overheadPct: _sharePct(latest.overheadCost, total),
          revisionCount: entry.value.length,
        ),
      );
    }

    items.sort(
      (a, b) => a.productName.toLowerCase().compareTo(b.productName.toLowerCase()),
    );
    return items;
  }

  /// Builds chronological monthly HPP trend series per menu across all saved snapshots.
  static List<ProductTrendSeries> buildMonthlyTrends(
    List<CalculationRecord> allRecords,
  ) {
    final byProduct = <String, List<CalculationRecord>>{};
    for (final r in allRecords) {
      byProduct.putIfAbsent(r.productGroupKey, () => <CalculationRecord>[]).add(r);
    }

    final seriesList = <ProductTrendSeries>[];
    for (final entry in byProduct.entries) {
      final byPeriod = <String, List<CalculationRecord>>{};
      for (final r in entry.value) {
        byPeriod.putIfAbsent(r.periodKey, () => <CalculationRecord>[]).add(r);
      }

      final points = <MonthlyTrendPoint>[];
      for (final periodGroup in byPeriod.values) {
        final latest = _pickLatest(periodGroup);
        points.add(
          MonthlyTrendPoint(
            recordId: latest.id,
            period: latest.period,
            unitCost: latest.unitCost,
            suggestedPrice: latest.suggestedPrice,
            materialCost: latest.materialCost,
            laborCost: latest.laborCost,
            overheadCost: latest.overheadCost,
            revisionCount: periodGroup.length,
          ),
        );
      }
      points.sort((a, b) => a.period.compareTo(b.period));

      final overallLatest = _pickLatest(entry.value);
      PeriodDelta? delta;
      if (points.length >= 2) {
        final prev = points[points.length - 2];
        final curr = points.last;
        final diff = curr.unitCost - prev.unitCost;
        final Decimal? pct = prev.unitCost > Decimal.zero
            ? ((diff * _hundred) / prev.unitCost)
                .toDecimal(scaleOnInfinitePrecision: 4)
            : null;
        delta = PeriodDelta(
          previousPeriod: prev.period,
          currentPeriod: curr.period,
          previousUnitCost: prev.unitCost,
          currentUnitCost: curr.unitCost,
          deltaRupiah: diff,
          deltaPct: pct,
        );
      }

      seriesList.add(
        ProductTrendSeries(
          productGroupKey: entry.key,
          productName: overallLatest.productName,
          points: points,
          latestDelta: delta,
        ),
      );
    }

    seriesList.sort(
      (a, b) => a.productName.toLowerCase().compareTo(b.productName.toLowerCase()),
    );
    return seriesList;
  }

  static CalculationRecord _pickLatest(List<CalculationRecord> group) {
    var best = group.first;
    for (var i = 1; i < group.length; i++) {
      final candidate = group[i];
      final cmp = candidate.calculatedAt.compareTo(best.calculatedAt);
      if (cmp > 0 || (cmp == 0 && candidate.id.compareTo(best.id) > 0)) {
        best = candidate;
      }
    }
    return best;
  }

  static Decimal _sharePct(Decimal part, Decimal total) {
    if (total <= Decimal.zero) return Decimal.zero;
    return ((part * _hundred) / total).toDecimal(scaleOnInfinitePrecision: 4);
  }
}
