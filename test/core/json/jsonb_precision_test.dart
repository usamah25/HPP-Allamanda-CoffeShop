import 'dart:convert';

import 'package:allamanda_hpp/core/errors/app_failure.dart';
import 'package:allamanda_hpp/core/json/display_decimal.dart';
import 'package:decimal/decimal.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestClient;

class _FixedBodyClient extends http.BaseClient {
  _FixedBodyClient(this.body);

  final String body;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    return http.StreamedResponse(
      Stream.value(utf8.encode(body)),
      200,
      headers: {'content-type': 'application/json; charset=utf-8'},
      request: request,
    );
  }
}

void main() {
  // 24 significant digits: more than an IEEE-754 double can carry.
  const exactText = '20353.157894736842123456';

  group('JSONB numeric precision (verifies the decoder actually used by the app)', () {
    test('dart:convert turns fractional JSON numbers into double', () {
      final decoded = jsonDecode('{"v": $exactText, "w": 12405, "x": 12405.000000000000}');
      expect(decoded['v'], isA<double>());
      expect(decoded['w'], isA<int>());
      // trailing zeros force a double as well
      expect(decoded['x'], isA<double>());
    });

    test('PostgrestClient.rpc (real decoder) returns double for NUMERIC jsonb values', () async {
      final client = PostgrestClient(
        'http://localhost/rest/v1',
        httpClient: _FixedBodyClient('{"unit_cost": $exactText, "batch_cost": 12405}'),
      );
      final result = await client.rpc('hpp_calculate', params: {'p_product': 'p'});
      expect(result['unit_cost'], isA<double>(),
          reason: 'numeric jsonb is decoded to double BEFORE app code runs');
      expect(result['batch_cost'], isA<int>());
    });

    test('limitation: Decimal.parse(double.toString()) does NOT recover the exact NUMERIC value', () async {
      final client = PostgrestClient(
        'http://localhost/rest/v1',
        httpClient: _FixedBodyClient('{"unit_cost": $exactText}'),
      );
      final result = await client.rpc('hpp_calculate', params: {'p_product': 'p'});
      final displayValue = parseDisplayDecimal(result['unit_cost'], field: 'unit_cost');
      final exact = Decimal.parse(exactText);

      expect(displayValue == exact, isFalse,
          reason: 'precision beyond ~17 digits is lost; JSONB results are display-only');
      // ...but it is still accurate far below the 1e-6 machine tolerance for display.
      final diff = (displayValue - exact).abs();
      expect(diff < Decimal.parse('0.000001'), isTrue);
    });

    test('values within double precision keep their digits (FX-01 style)', () {
      expect(parseDisplayDecimal(12405, field: 'f'), Decimal.parse('12405'));
      expect(parseDisplayDecimal(12405.0, field: 'f'), Decimal.parse('12405'));
      expect(parseDisplayDecimal('1263.157894736842', field: 'f'), Decimal.parse('1263.157894736842'));
    });

    test('observed in this project: even 17 significant digits shift in the last place', () {
      // Real result of the double round trip: ...842 became ...843 (Dart 3.x, IEEE-754).
      final shown = parseDisplayDecimal(19063.157894736842, field: 'f');
      final exact = Decimal.parse('19063.157894736842');
      expect(shown == exact, isFalse);
      expect((shown - exact).abs() < Decimal.parse('0.000000001'), isTrue);
    });

    test('very small doubles printed in exponent form are still parsed', () {
      expect(parseDisplayDecimal(1e-7, field: 'f'), Decimal.parse('0.0000001'));
    });

    test('rejects null, bool, NaN and infinity with a clear failure', () {
      for (final bad in <Object?>[null, true, double.nan, double.infinity]) {
        expect(
          () => parseDisplayDecimal(bad, field: 'unit_cost'),
          throwsA(
            isA<DatabaseFailure>().having(
              (e) => e.message,
              'message',
              contains('unit_cost'),
            ),
          ),
        );
      }
    });
  });
}
