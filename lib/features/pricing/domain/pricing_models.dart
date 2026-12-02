import 'package:decimal/decimal.dart';
import 'package:flutter/foundation.dart';

/// Database enum `public.pricing_method` (`0001_init.sql:7`).
enum PricingMethod {
  markup('markup', 'Markup'),
  margin('margin', 'Profit Margin');

  const PricingMethod(this.dbValue, this.label);

  final String dbValue;
  final String label;

  static PricingMethod fromDbValue(String value) {
    return PricingMethod.values.firstWhere(
      (m) => m.dbValue == value,
      orElse: () => PricingMethod.markup,
    );
  }
}

/// Recommended selling price breakdown (`US-601`).
///
/// Computed either via pure [PricingMath] (exact [Decimal] mirror for interactive slider
/// preview) or mapped from server `rpc('price_suggest')`. Never sent to `save_calculation`:
/// server always recomputes authoritative `NUMERIC` values during `save_calculation`.
@immutable
class PriceSuggestion {
  const PriceSuggestion({
    required this.method,
    required this.percent,
    required this.unitCost,
    required this.rawPrice,
    required this.roundingStep,
    required this.suggestedPrice,
    required this.profitPerUnit,
  });

  final PricingMethod method;
  final Decimal percent;
  final Decimal unitCost;
  final Decimal rawPrice;
  final int roundingStep;
  final Decimal suggestedPrice;
  final Decimal profitPerUnit;

  /// Actual realized profit margin percentage `(profit / suggestedPrice) * 100`.
  /// Returns `0` safely when `suggestedPrice <= 0`.
  Decimal get actualMarginPct {
    if (suggestedPrice <= Decimal.zero) return Decimal.zero;
    return (profitPerUnit / suggestedPrice)
            .toDecimal(scaleOnInfinitePrecision: 6) *
        Decimal.fromInt(100);
  }

  /// Actual realized markup percentage `(profit / unitCost) * 100`.
  /// Returns `0` safely when `unitCost <= 0`.
  Decimal get actualMarkupPct {
    if (unitCost <= Decimal.zero) return Decimal.zero;
    return (profitPerUnit / unitCost).toDecimal(scaleOnInfinitePrecision: 6) *
        Decimal.fromInt(100);
  }

  /// Theoretical markup equivalent of `percent` when `method == margin`,
  /// or `percent` itself when `method == markup` (`docs/02 §2`: `g / (100 - g) * 100`).
  Decimal get equivalentMarkupPct {
    if (method == PricingMethod.markup) return percent;
    final denom = Decimal.fromInt(100) - percent;
    if (denom <= Decimal.zero) return Decimal.zero;
    return (percent / denom).toDecimal(scaleOnInfinitePrecision: 6) *
        Decimal.fromInt(100);
  }

  /// Theoretical margin equivalent of `percent` when `method == markup`,
  /// or `percent` itself when `method == margin` (`m / (100 + m) * 100`).
  Decimal get equivalentMarginPct {
    if (method == PricingMethod.margin) return percent;
    final denom = Decimal.fromInt(100) + percent;
    if (denom <= Decimal.zero) return Decimal.zero;
    return (percent / denom).toDecimal(scaleOnInfinitePrecision: 6) *
        Decimal.fromInt(100);
  }
}
