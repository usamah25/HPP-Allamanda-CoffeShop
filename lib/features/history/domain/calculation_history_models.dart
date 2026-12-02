import 'package:allamanda_hpp/features/auth/domain/auth_models.dart';
import 'package:allamanda_hpp/features/calculation/domain/calculation_models.dart';
import 'package:allamanda_hpp/features/pricing/domain/pricing_models.dart';
import 'package:decimal/decimal.dart';
import 'package:flutter/foundation.dart';

/// Frozen pricing breakdown stored inside `calculations.snapshot['pricing']`.
///
/// DISPLAY ONLY: parsed from JSONB (`D-20`). Never resend to server.
@immutable
class CalculationPricingSnapshot {
  const CalculationPricingSnapshot({
    required this.method,
    required this.percent,
    required this.rawPrice,
    required this.roundingStep,
    required this.suggestedPrice,
    required this.profitPerUnit,
  });

  final PricingMethod method;
  final Decimal percent;
  final Decimal rawPrice;
  final int roundingStep;
  final Decimal suggestedPrice;
  final Decimal profitPerUnit;
}

/// Immutable saved HPP + pricing snapshot from `public.calculations` (`US-602`).
///
/// DISPLAY ONLY: values come from server `NUMERIC` / `JSONB` columns decoded by PostgREST (`D-20`).
/// Historical rows can never be updated or deleted directly (`trg_calc_immutable`, `trg_calc_no_delete`).
@immutable
class CalculationRecord {
  const CalculationRecord({
    required this.id,
    required this.workspaceId,
    required this.productId,
    required this.productName,
    required this.period,
    required this.calculatedAt,
    required this.createdBy,
    required this.yieldQty,
    required this.materialCost,
    required this.laborCost,
    required this.overheadCost,
    required this.totalCost,
    required this.unitCost,
    required this.capacityMode,
    required this.pricingMethod,
    required this.pricingPercent,
    required this.suggestedPrice,
    required this.formulaVersion,
    required this.ingredients,
    required this.activities,
    required this.warnings,
    this.pricingSnapshot,
  });

  final String id;
  final String workspaceId;

  /// Nullable because `products` deletion sets `product_id = null` while preserving snapshot history.
  final String? productId;
  final String productName;
  final DateTime period;
  final DateTime calculatedAt;
  final String? createdBy;
  final Decimal yieldQty;
  final Decimal materialCost;
  final Decimal laborCost;
  final Decimal overheadCost;
  final Decimal totalCost;
  final Decimal unitCost;
  final CapacityMode capacityMode;
  final PricingMethod pricingMethod;
  final Decimal pricingPercent;
  final Decimal suggestedPrice;
  final int formulaVersion;
  final List<HppIngredientLine> ingredients;
  final List<HppActivityLine> activities;
  final List<String> warnings;
  final CalculationPricingSnapshot? pricingSnapshot;

  /// Always true: values are server snapshots for display, charts, and export only.
  bool get isDisplayOnly => true;

  Decimal get profitPerUnit =>
      pricingSnapshot?.profitPerUnit ?? (suggestedPrice - unitCost);

  Decimal get rawPrice => pricingSnapshot?.rawPrice ?? suggestedPrice;

  int get roundingStep => pricingSnapshot?.roundingStep ?? 1;

  /// Actual gross margin as a percentage of [suggestedPrice].
  Decimal get actualMarginPct {
    if (suggestedPrice <= Decimal.zero) return Decimal.zero;
    return ((profitPerUnit * Decimal.fromInt(100)) / suggestedPrice)
        .toDecimal(scaleOnInfinitePrecision: 4);
  }

  List<HppActivityLine> get laborLines =>
      activities.where((a) => a.isLabor).toList(growable: false);

  List<HppActivityLine> get overheadLines =>
      activities.where((a) => !a.isLabor).toList(growable: false);

  /// Normalized YYYY-MM key for grouping revisions within the same period.
  String get periodKey =>
      '${period.year.toString().padLeft(4, '0')}-${period.month.toString().padLeft(2, '0')}';

  /// Stable grouping key for product revisions even if `product_id` was later set to null.
  String get productGroupKey => productId ?? 'name:$productName';

  /// Checks whether this snapshot has the exact same financial outcome as a candidate save (`P6-06`).
  bool matchesOutcome({
    required Decimal unitCost,
    required PricingMethod method,
    required Decimal percent,
    required Decimal suggestedPrice,
  }) {
    return this.unitCost == unitCost &&
        pricingMethod == method &&
        pricingPercent == percent &&
        this.suggestedPrice == suggestedPrice;
  }
}

/// Revision metadata for a [CalculationRecord] within its `(product, period)` group (`P6-06`).
@immutable
class CalculationRevisionInfo {
  const CalculationRevisionInfo({
    required this.revisionNumber,
    required this.totalRevisions,
  });

  final int revisionNumber;
  final int totalRevisions;

  bool get hasMultipleRevisions => totalRevisions > 1;
}

/// Computes deterministic 1-based revision numbers per `(product, period)` ordered by `calculatedAt` ASC.
Map<String, CalculationRevisionInfo> computeRevisionInfo(
  List<CalculationRecord> records,
) {
  final groups = <String, List<CalculationRecord>>{};
  for (final record in records) {
    final key = '${record.productGroupKey}|${record.periodKey}';
    groups.putIfAbsent(key, () => <CalculationRecord>[]).add(record);
  }

  final result = <String, CalculationRevisionInfo>{};
  for (final group in groups.values) {
    group.sort((a, b) {
      final cmp = a.calculatedAt.compareTo(b.calculatedAt);
      return cmp != 0 ? cmp : a.id.compareTo(b.id);
    });
    final total = group.length;
    for (var i = 0; i < total; i++) {
      result[group[i].id] = CalculationRevisionInfo(
        revisionNumber: i + 1,
        totalRevisions: total,
      );
    }
  }
  return result;
}
