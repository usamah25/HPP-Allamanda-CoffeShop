import 'package:allamanda_hpp/core/errors/app_failure.dart';
import 'package:allamanda_hpp/features/pricing/domain/pricing_math.dart';
import 'package:allamanda_hpp/features/pricing/domain/pricing_models.dart';
import 'package:decimal/decimal.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final tol = Decimal.parse('0.000001');

  group('PricingMath golden parity with public.price_suggest (docs/02 & golden_abc.sql)', () {
    test('T1–T7: matches all 7 golden price_suggest test vectors exactly', () {
      // 1. 20000 markup 25% step 1 -> 25000
      final v1 = PricingMath.suggest(
        unitCost: Decimal.fromInt(20000),
        method: PricingMethod.markup,
        percent: Decimal.fromInt(25),
        roundingStep: 1,
      );
      expect(v1.suggestedPrice, Decimal.fromInt(25000));
      expect(v1.rawPrice, Decimal.fromInt(25000));
      expect(v1.profitPerUnit, Decimal.fromInt(5000));
      expect(v1.actualMarginPct, Decimal.fromInt(20));

      // 2. 20000 margin 20% step 1 -> 25000 (proves margin 20% == markup 25%)
      final v2 = PricingMath.suggest(
        unitCost: Decimal.fromInt(20000),
        method: PricingMethod.margin,
        percent: Decimal.fromInt(20),
        roundingStep: 1,
      );
      expect(v2.suggestedPrice, Decimal.fromInt(25000));
      expect(v2.rawPrice, Decimal.fromInt(25000));
      expect(v2.equivalentMarkupPct, Decimal.fromInt(25));
      expect(v1.equivalentMarginPct, Decimal.fromInt(20));

      // 3. 20000 margin 25% step 1 -> 26667 (raw 26666.666666666667)
      final v3 = PricingMath.suggest(
        unitCost: Decimal.fromInt(20000),
        method: PricingMethod.margin,
        percent: Decimal.fromInt(25),
        roundingStep: 1,
      );
      expect(v3.suggestedPrice, Decimal.fromInt(26667));
      expect((v3.rawPrice - Decimal.parse('26666.666667')).abs() <= tol, isTrue);

      // 4. 20000 margin 25% step 100 -> 26700
      final v4 = PricingMath.suggest(
        unitCost: Decimal.fromInt(20000),
        method: PricingMethod.margin,
        percent: Decimal.fromInt(25),
        roundingStep: 100,
      );
      expect(v4.suggestedPrice, Decimal.fromInt(26700));
      expect((v4.rawPrice - Decimal.parse('26666.666667')).abs() <= tol, isTrue);

      // 5. FX-01 Es Kopi 12405 markup 80% step 1 -> 22329
      final v5 = PricingMath.suggest(
        unitCost: Decimal.fromInt(12405),
        method: PricingMethod.markup,
        percent: Decimal.fromInt(80),
        roundingStep: 1,
      );
      expect(v5.suggestedPrice, Decimal.fromInt(22329));
      expect(v5.rawPrice, Decimal.fromInt(22329));
      expect(v5.profitPerUnit, Decimal.fromInt(9924));

      // 6. FX-01 Es Kopi 12405 margin 55% step 1 -> 27567 (raw 27566.666667)
      final v6 = PricingMath.suggest(
        unitCost: Decimal.fromInt(12405),
        method: PricingMethod.margin,
        percent: Decimal.fromInt(55),
        roundingStep: 1,
      );
      expect(v6.suggestedPrice, Decimal.fromInt(27567));
      expect((v6.rawPrice - Decimal.parse('27566.666667')).abs() <= tol, isTrue);

      // 7. FX-01 Es Kopi 12405 margin 55% step 500 -> 28000
      final v7 = PricingMath.suggest(
        unitCost: Decimal.fromInt(12405),
        method: PricingMethod.margin,
        percent: Decimal.fromInt(55),
        roundingStep: 500,
      );
      expect(v7.suggestedPrice, Decimal.fromInt(28000));
      expect(v7.profitPerUnit, Decimal.fromInt(15595));
      expect(v7.actualMarginPct >= Decimal.fromInt(55), isTrue);
    });

    test('distinguishes markup 80% from margin 80% cleanly', () {
      final markup80 = PricingMath.suggest(
        unitCost: Decimal.fromInt(12405),
        method: PricingMethod.markup,
        percent: Decimal.fromInt(80),
        roundingStep: 1,
      );
      final margin80 = PricingMath.suggest(
        unitCost: Decimal.fromInt(12405),
        method: PricingMethod.margin,
        percent: Decimal.fromInt(80),
        roundingStep: 1,
      );
      expect(markup80.suggestedPrice, Decimal.fromInt(22329));
      expect(margin80.suggestedPrice, Decimal.fromInt(62025));
    });

    test('enforces D-10 1e-6 rounding boundary without falsely stepping up', () {
      // Exact multiple + 0.0000004 (within 1e-6 -> rounds to exact integer multiple)
      final withinTolerance = PricingMath.suggest(
        unitCost: Decimal.parse('25000.0000004'),
        method: PricingMethod.markup,
        percent: Decimal.zero,
        roundingStep: 1,
      );
      expect(withinTolerance.suggestedPrice, Decimal.fromInt(25000));

      // Exact multiple + 0.000002 (exceeds 1e-6 -> rounds UP to next step)
      final aboveTolerance = PricingMath.suggest(
        unitCost: Decimal.parse('25000.000002'),
        method: PricingMethod.markup,
        percent: Decimal.zero,
        roundingStep: 1,
      );
      expect(aboveTolerance.suggestedPrice, Decimal.fromInt(25001));
    });

    test('handles zero HPP and zero percent safely without division by zero', () {
      final zeroCost = PricingMath.suggest(
        unitCost: Decimal.zero,
        method: PricingMethod.margin,
        percent: Decimal.fromInt(30),
        roundingStep: 500,
      );
      expect(zeroCost.suggestedPrice, Decimal.zero);
      expect(zeroCost.profitPerUnit, Decimal.zero);
      expect(zeroCost.actualMarginPct, Decimal.zero);
      expect(zeroCost.actualMarkupPct, Decimal.zero);

      final zeroPct = PricingMath.suggest(
        unitCost: Decimal.fromInt(12405),
        method: PricingMethod.markup,
        percent: Decimal.zero,
        roundingStep: 100,
      );
      expect(zeroPct.suggestedPrice, Decimal.fromInt(12500));
    });

    test('rejects invalid inputs with exact Indonesian messages from docs/02 §5', () {
      expect(
        () => PricingMath.suggest(
          unitCost: Decimal.fromInt(20000),
          method: PricingMethod.margin,
          percent: Decimal.fromInt(100),
        ),
        throwsA(
          isA<ValidationFailure>().having(
            (e) => e.message,
            'message',
            contains('Margin harus di bawah 100 persen'),
          ),
        ),
      );

      expect(
        () => PricingMath.suggest(
          unitCost: Decimal.fromInt(20000),
          method: PricingMethod.margin,
          percent: Decimal.fromInt(125),
        ),
        throwsA(
          isA<ValidationFailure>().having(
            (e) => e.message,
            'message',
            contains('Margin harus di bawah 100 persen'),
          ),
        ),
      );

      expect(
        () => PricingMath.suggest(
          unitCost: Decimal.fromInt(20000),
          method: PricingMethod.markup,
          percent: Decimal.fromInt(-1),
        ),
        throwsA(
          isA<ValidationFailure>().having(
            (e) => e.message,
            'message',
            contains('Persentase tidak boleh negatif'),
          ),
        ),
      );

      expect(
        () => PricingMath.suggest(
          unitCost: Decimal.fromInt(-100),
          method: PricingMethod.markup,
          percent: Decimal.fromInt(25),
        ),
        throwsA(
          isA<ValidationFailure>().having(
            (e) => e.message,
            'message',
            'HPP tidak valid',
          ),
        ),
      );

      expect(
        () => PricingMath.suggest(
          unitCost: Decimal.fromInt(10000),
          method: PricingMethod.markup,
          percent: Decimal.fromInt(25),
          roundingStep: 0,
        ),
        throwsA(
          isA<ValidationFailure>().having(
            (e) => e.message,
            'message',
            contains('Langkah pembulatan minimal 1'),
          ),
        ),
      );
    });
  });
}
