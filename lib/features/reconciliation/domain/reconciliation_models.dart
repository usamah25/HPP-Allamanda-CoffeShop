import 'package:decimal/decimal.dart';
import 'package:flutter/foundation.dart';

/// Display tolerance (`0.000001` rupiah) for UI-level reconciliation checks on JSONB values
/// that passed through `postgrest`'s `double` decoder (`docs/10-FASE5-PLAN.md` §2).
final Decimal displayReconciliationTolerance = Decimal.parse('0.000001');

/// One activity row of `period_reconciliation().activities` (display only).
@immutable
class ActivityReconciliationItem {
  const ActivityReconciliationItem({
    required this.activityId,
    required this.activityName,
    required this.costClass,
    required this.driverName,
    required this.pool,
    required this.capacityQty,
    required this.consumedQty,
    required this.rate,
    required this.absorbed,
    required this.unused,
  });

  final String activityId;
  final String activityName;
  final String costClass; // `labor` | `overhead`
  final String driverName;
  final Decimal pool;
  final Decimal? capacityQty;
  final Decimal consumedQty;
  final Decimal? rate;
  final Decimal absorbed;
  final Decimal unused;

  bool get isLabor => costClass == 'labor';

  /// Display-only utilization percentage `consumed / capacity * 100` (`null` if capacity unset).
  Decimal? get utilizationPercent {
    final cap = capacityQty;
    if (cap == null || cap <= Decimal.zero) return null;
    return (consumedQty / cap).toDecimal(scaleOnInfinitePrecision: 4) *
        Decimal.fromInt(100);
  }

  /// `docs/09 §3`: warn when utilization < 60% (only meaningful if capacity is set & pool > 0).
  bool get isUnderUtilized {
    final pct = utilizationPercent;
    return pct != null && pool > Decimal.zero && pct < Decimal.fromInt(60);
  }

  /// `docs/09 §3`: warn when utilization > 100% (consumed exceeds normal capacity).
  bool get isOverUtilized {
    final pct = utilizationPercent;
    return pct != null && pct > Decimal.fromInt(100);
  }

  /// Missing rate when the activity carries cost (`pool > 0`) but denominator is missing/zero.
  bool get isRateMissing => pool > Decimal.zero && rate == null;
}

/// Result of `rpc('period_reconciliation')` (US-503).
///
/// DISPLAY ONLY (`D-20`): decoded from `jsonb` through `postgrest` (`double` for fractional
/// values). Never reuse these values for persisted math; exact calculations live in PostgreSQL.
///
/// Universal reconciliation identities (`docs/10-FASE5-PLAN.md` §1, `D-21`):
/// - `resource_total  = allocated_total + unallocated_total`
/// - `allocated_total = absorbed_total  + unused_total`
@immutable
class PeriodReconciliation {
  const PeriodReconciliation({
    required this.period,
    required this.resourceTotal,
    required this.allocatedTotal,
    required this.unallocatedTotal,
    required this.absorbedTotal,
    required this.unusedTotal,
    required this.activities,
  });

  final DateTime period;
  final Decimal resourceTotal;
  final Decimal allocatedTotal;
  final Decimal unallocatedTotal;
  final Decimal absorbedTotal;
  final Decimal unusedTotal;
  final List<ActivityReconciliationItem> activities;

  /// Always true: JSONB responses are for presentation only.
  bool get isDisplayOnly => true;

  bool get isEmpty => resourceTotal == Decimal.zero && activities.isEmpty;

  /// Universal identity 1: `resource_total = allocated_total + unallocated_total` (within display tolerance).
  bool get resourceIdentityHolds =>
      (resourceTotal - (allocatedTotal + unallocatedTotal)).abs() <=
      displayReconciliationTolerance;

  /// Universal identity 2: `allocated_total = absorbed_total + unused_total` (within display tolerance).
  bool get poolIdentityHolds =>
      (allocatedTotal - (absorbedTotal + unusedTotal)).abs() <=
      displayReconciliationTolerance;

  /// Both universal conservation identities hold.
  bool get identitiesHold => resourceIdentityHolds && poolIdentityHolds;

  bool get hasUnallocated => unallocatedTotal > displayReconciliationTolerance;

  /// Fully reconciled & zero unallocated costs.
  bool get isFullyReconciled => identitiesHold && !hasUnallocated;

  /// Display-only share of unused capacity (`unused_total / allocated_total * 100`).
  Decimal get unusedPercentOfPool {
    if (allocatedTotal <= Decimal.zero) return Decimal.zero;
    return (unusedTotal / allocatedTotal)
            .toDecimal(scaleOnInfinitePrecision: 4) *
        Decimal.fromInt(100);
  }

  /// `docs/09 §3`: warn when unused capacity cost > 20% of allocated pool.
  bool get isUnusedHigh =>
      allocatedTotal > Decimal.zero && unusedPercentOfPool > Decimal.fromInt(20);
}
