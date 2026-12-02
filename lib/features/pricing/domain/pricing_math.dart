import 'package:allamanda_hpp/core/errors/app_failure.dart';
import 'package:allamanda_hpp/features/pricing/domain/pricing_models.dart';
import 'package:decimal/decimal.dart';

/// Pure exact-[Decimal] mirror of `public.price_suggest` (`0001_init.sql:366-383`,
/// `docs/02-CALCULATION-SPEC.md` §2 & §4) used exclusively for interactive slider preview.
///
/// Rules:
/// - Zero `double` anywhere on the calculation path.
/// - `markup`: `raw = unitCost * (1 + percent / 100)`, `percent >= 0`.
/// - `margin`: `raw = unitCost / (1 - percent / 100)`, `0 <= percent < 100`.
/// - Rounding: `ceil(round(raw / step, 6)) * step` (`D-06`, `D-10`: values within `1e-6`
///   of an integer multiple of `step` are treated as that multiple).
/// - Authoritative persisted pricing is always recomputed server-side inside
///   `public.save_calculation(...)`.
abstract final class PricingMath {
  static final Decimal _hundred = Decimal.fromInt(100);

  /// Preset quick-pick rounding steps documented in `docs/08-DECISIONS-AND-OPEN-QUESTIONS.md` `D-06`.
  /// System default remains `1` (`0001_init.sql:13`).
  static const List<int> presetRoundingSteps = <int>[1, 100, 500, 1000];

  static PriceSuggestion suggest({
    required Decimal unitCost,
    required PricingMethod method,
    required Decimal percent,
    int roundingStep = 1,
  }) {
    if (unitCost < Decimal.zero) {
      throw const ValidationFailure(message: 'HPP tidak valid');
    }
    if (roundingStep < 1) {
      throw const ValidationFailure(message: 'Langkah pembulatan minimal 1');
    }
    if (percent < Decimal.zero) {
      throw const ValidationFailure(
        message: 'Persentase tidak boleh negatif',
        actionHint: 'Masukkan persentase 0% atau lebih besar.',
      );
    }

    final Decimal rawPrice;
    final Decimal stepDec = Decimal.fromInt(roundingStep);
    final Decimal ratio;

    if (method == PricingMethod.markup) {
      final factor = Decimal.one + (percent / _hundred).toDecimal();
      rawPrice = unitCost * factor;
      ratio = (rawPrice / stepDec).toDecimal(scaleOnInfinitePrecision: 12);
    } else {
      if (percent >= _hundred) {
        throw const ValidationFailure(
          message: 'Margin harus di bawah 100 persen',
          actionHint: 'Gunakan target profit margin di bawah 100% (mis. 20% hingga 60%).',
        );
      }
      final denom = Decimal.one - (percent / _hundred).toDecimal();
      final exactRational = unitCost / denom;
      rawPrice = exactRational.toDecimal(scaleOnInfinitePrecision: 12);
      // Divide exact rational by step before rounding to 6 decimal places to match Postgres NUMERIC.
      final ratioRational = exactRational / stepDec.toRational();
      ratio = ratioRational.toDecimal(scaleOnInfinitePrecision: 12);
    }

    // Mirrors Postgres `ceil(round(v_raw / p_step, 6)) * p_step` (D-10: 1e-6 tolerance).
    final roundedRatio = ratio.round(scale: 6);
    final suggestedPrice = roundedRatio.ceil() * stepDec;
    final profitPerUnit = suggestedPrice - unitCost;

    return PriceSuggestion(
      method: method,
      percent: percent,
      unitCost: unitCost,
      rawPrice: rawPrice,
      roundingStep: roundingStep,
      suggestedPrice: suggestedPrice,
      profitPerUnit: profitPerUnit,
    );
  }
}
