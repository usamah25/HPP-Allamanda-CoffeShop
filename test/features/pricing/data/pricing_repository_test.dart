import 'package:allamanda_hpp/core/errors/app_failure.dart';
import 'package:allamanda_hpp/features/pricing/data/pricing_repository.dart';
import 'package:allamanda_hpp/features/pricing/domain/pricing_models.dart';
import 'package:decimal/decimal.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _MockSupabaseClient extends Mock implements SupabaseClient {}

void main() {
  group('SupabasePricingRepository (US-601)', () {
    test('mapSuggestionJson parses FX-01 server payload accurately', () {
      final suggestion = SupabasePricingRepository.mapSuggestionJson(
        {
          'method': 'margin',
          'percent': 55,
          'raw_price': 27566.666667,
          'rounding_step': 500,
          'suggested_price': 28000,
          'profit_per_unit': 15595,
        },
        unitCost: Decimal.fromInt(12405),
      );

      expect(suggestion.method, PricingMethod.margin);
      expect(suggestion.percent, Decimal.fromInt(55));
      expect(suggestion.roundingStep, 500);
      expect(suggestion.suggestedPrice, Decimal.fromInt(28000));
      expect(suggestion.profitPerUnit, Decimal.fromInt(15595));
    });

    test('suggestFromServer maps PostgrestException margin >= 100 to ValidationFailure', () async {
      final client = _MockSupabaseClient();
      when(
        () => client.rpc<dynamic>(
          'price_suggest',
          params: {
            'p_unit_cost': '20000',
            'p_method': 'margin',
            'p_percent': '100',
            'p_step': 1,
          },
        ),
      ).thenThrow(
        const PostgrestException(
          message: 'Margin harus di bawah 100 persen',
          code: 'P0001',
        ),
      );

      final repo = SupabasePricingRepository(client);
      await expectLater(
        repo.suggestFromServer(
          unitCost: Decimal.fromInt(20000),
          method: PricingMethod.margin,
          percent: Decimal.fromInt(100),
          roundingStep: 1,
        ),
        throwsA(
          isA<ValidationFailure>().having(
            (e) => e.message,
            'message',
            'Margin harus di bawah 100 persen',
          ),
        ),
      );
    });
  });
}
