import 'package:allamanda_hpp/features/auth/domain/auth_models.dart';
import 'package:decimal/decimal.dart';
import 'package:flutter/foundation.dart';

/// One ingredient line of `hpp_calculate().ingredients` (display only).
@immutable
class HppIngredientLine {
  const HppIngredientLine({
    required this.ingredient,
    required this.qtyBase,
    required this.unit,
    required this.wastePct,
    required this.unitCost,
    required this.cost,
  });

  final String ingredient;
  final Decimal qtyBase;
  final String unit;

  /// Fraction `0 <= wastePct < 1` (`0.05` = 5%).
  final Decimal wastePct;
  final Decimal unitCost;
  final Decimal cost;
}

/// One activity line of `hpp_calculate().activities` (display only).
@immutable
class HppActivityLine {
  const HppActivityLine({
    required this.activity,
    required this.costClass,
    required this.driver,
    required this.rate,
    required this.usagePerBatch,
    required this.cost,
  });

  final String activity;
  final String costClass; // `labor` | `overhead`
  final String driver;
  final Decimal rate;
  final Decimal usagePerBatch;
  final Decimal cost;

  bool get isLabor => costClass == 'labor';
}

/// Result of `rpc('hpp_calculate')`.
///
/// DISPLAY ONLY: numbers come from a `jsonb` payload that `postgrest` has already decoded to
/// `double` (see `docs/10-FASE5-PLAN.md` §2). They must never be used as input for calculations,
/// sent back to the server, or stored. Exact math and history live in PostgreSQL `NUMERIC`.
@immutable
class HppResult {
  const HppResult({
    required this.formulaVersion,
    required this.productId,
    required this.productName,
    required this.period,
    required this.yieldQty,
    required this.capacityMode,
    required this.ingredients,
    required this.activities,
    required this.materialCost,
    required this.laborCost,
    required this.overheadCost,
    required this.batchCost,
    required this.unitCost,
    required this.warnings,
  });

  final int formulaVersion;
  final String productId;
  final String productName;
  final DateTime period;
  final Decimal yieldQty;
  final CapacityMode capacityMode;
  final List<HppIngredientLine> ingredients;
  final List<HppActivityLine> activities;
  final Decimal materialCost;
  final Decimal laborCost;
  final Decimal overheadCost;
  final Decimal batchCost;
  final Decimal unitCost;
  final List<String> warnings;

  /// Always true: values are for presentation only.
  bool get isDisplayOnly => true;

  List<HppActivityLine> get laborLines =>
      activities.where((a) => a.isLabor).toList(growable: false);

  List<HppActivityLine> get overheadLines =>
      activities.where((a) => !a.isLabor).toList(growable: false);
}

/// Where a "fail loudly" message from `hpp_calculate` should send the user.
enum HppFailureAction {
  completeRecipe,
  allocateCosts,
  fillCapacity,
  fillVolume,
  none,
}

/// Classifies the exact server messages documented in `docs/02-CALCULATION-SPEC.md` §5.
HppFailureAction classifyHppFailure(String message, CapacityMode mode) {
  final text = message.toLowerCase();
  if (text.contains('resep minimal')) return HppFailureAction.completeRecipe;
  if (text.contains('belum dialokasikan') ||
      text.contains('tepat 100 persen')) {
    return HppFailureAction.allocateCosts;
  }
  if (text.contains('kapasitas atau volume driver')) {
    return mode == CapacityMode.absorbAll
        ? HppFailureAction.fillVolume
        : HppFailureAction.fillCapacity;
  }
  return HppFailureAction.none;
}
