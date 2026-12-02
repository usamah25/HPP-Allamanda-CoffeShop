import 'package:decimal/decimal.dart';
import 'package:flutter/foundation.dart';

/// Cost composition summary for one menu in one period, sourced strictly from its
/// latest immutable `calculations` snapshot (`US-603`).
///
/// DISPLAY ONLY: parsed from PostgREST JSONB/NUMERIC snapshots (`D-20`).
@immutable
class CostCompositionItem {
  const CostCompositionItem({
    required this.recordId,
    required this.productGroupKey,
    required this.productName,
    required this.period,
    required this.calculatedAt,
    required this.materialCost,
    required this.laborCost,
    required this.overheadCost,
    required this.totalCost,
    required this.unitCost,
    required this.suggestedPrice,
    required this.materialPct,
    required this.laborPct,
    required this.overheadPct,
    required this.revisionCount,
  });

  final String recordId;
  final String productGroupKey;
  final String productName;
  final DateTime period;
  final DateTime calculatedAt;
  final Decimal materialCost;
  final Decimal laborCost;
  final Decimal overheadCost;
  final Decimal totalCost;
  final Decimal unitCost;
  final Decimal suggestedPrice;
  final Decimal materialPct;
  final Decimal laborPct;
  final Decimal overheadPct;
  final int revisionCount;
}

/// One chronological month point in a menu's HPP trend series (`US-603`).
@immutable
class MonthlyTrendPoint {
  const MonthlyTrendPoint({
    required this.recordId,
    required this.period,
    required this.unitCost,
    required this.suggestedPrice,
    required this.materialCost,
    required this.laborCost,
    required this.overheadCost,
    required this.revisionCount,
  });

  final String recordId;
  final DateTime period;
  final Decimal unitCost;
  final Decimal suggestedPrice;
  final Decimal materialCost;
  final Decimal laborCost;
  final Decimal overheadCost;
  final int revisionCount;
}

/// Period-over-period HPP delta between the two most recent periods in a trend series.
@immutable
class PeriodDelta {
  const PeriodDelta({
    required this.previousPeriod,
    required this.currentPeriod,
    required this.previousUnitCost,
    required this.currentUnitCost,
    required this.deltaRupiah,
    required this.deltaPct,
  });

  final DateTime previousPeriod;
  final DateTime currentPeriod;
  final Decimal previousUnitCost;
  final Decimal currentUnitCost;
  final Decimal deltaRupiah;

  /// Null when [previousUnitCost] is 0 (percentage change undefined).
  final Decimal? deltaPct;
}

/// Chronological monthly trend series for one menu across saved periods.
@immutable
class ProductTrendSeries {
  const ProductTrendSeries({
    required this.productGroupKey,
    required this.productName,
    required this.points,
    required this.latestDelta,
  });

  final String productGroupKey;
  final String productName;
  final List<MonthlyTrendPoint> points;
  final PeriodDelta? latestDelta;

  bool get hasMultiPeriodTrend => points.length >= 2;
}
