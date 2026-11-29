import 'package:allamanda_hpp/core/formatters/indonesian_number_parser.dart';
import 'package:allamanda_hpp/core/utils/uuid_generator.dart';
import 'package:decimal/decimal.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('IndonesianNumberParser.tryParse', () {
    test('parses thousand-grouped Indonesian Rupiah strings exactly', () {
      expect(IndonesianNumberParser.tryParse('300.000'), Decimal.parse('300000'));
      expect(
        IndonesianNumberParser.tryParse('Rp 1.500.000'),
        Decimal.parse('1500000'),
      );
      expect(
        IndonesianNumberParser.tryParse('Rp1.250,75'),
        Decimal.parse('1250.75'),
      );
    });

    test('parses fractional quantities with comma or dot', () {
      expect(IndonesianNumberParser.tryParse('0,5'), Decimal.parse('0.5'));
      expect(IndonesianNumberParser.tryParse('0.5'), Decimal.parse('0.5'));
      expect(IndonesianNumberParser.tryParse('18,25'), Decimal.parse('18.25'));
      expect(IndonesianNumberParser.tryParse('1.000'), Decimal.parse('1000'));
      expect(IndonesianNumberParser.tryParse('1000'), Decimal.parse('1000'));
    });

    test('rejects invalid or ambiguous strings', () {
      expect(IndonesianNumberParser.tryParse(''), isNull);
      expect(IndonesianNumberParser.tryParse('   '), isNull);
      expect(IndonesianNumberParser.tryParse('abc'), isNull);
      expect(IndonesianNumberParser.tryParse('12.34.56'), isNull);
      expect(IndonesianNumberParser.tryParse('1,2,3'), isNull);
    });
  });

  group('IndonesianNumberParser waste fraction conversion', () {
    test('converts percent to exact Decimal fraction without double', () {
      expect(
        IndonesianNumberParser.tryParseWasteFraction('0'),
        Decimal.zero,
      );
      expect(
        IndonesianNumberParser.tryParseWasteFraction('5'),
        Decimal.parse('0.05'),
      );
      expect(
        IndonesianNumberParser.tryParseWasteFraction('12,5'),
        Decimal.parse('0.125'),
      );
      expect(
        IndonesianNumberParser.wasteFractionToPercent(Decimal.parse('0.05')),
        Decimal.parse('5'),
      );
    });

    test('rejects waste percentages < 0 or >= 100', () {
      expect(IndonesianNumberParser.tryParseWasteFraction('-1'), isNull);
      expect(IndonesianNumberParser.tryParseWasteFraction('100'), isNull);
      expect(IndonesianNumberParser.tryParseWasteFraction('150'), isNull);
    });
  });

  group('generateUuidV4', () {
    test('produces RFC-4122 version 4 UUID strings that are unique', () {
      final pattern = RegExp(
        r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
      );
      final a = generateUuidV4();
      final b = generateUuidV4();
      expect(pattern.hasMatch(a), isTrue);
      expect(pattern.hasMatch(b), isTrue);
      expect(a, isNot(b));
    });
  });
}
