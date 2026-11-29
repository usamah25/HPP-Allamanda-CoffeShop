import 'package:allamanda_hpp/core/formatters/currency_formatter.dart';
import 'package:decimal/decimal.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('CurrencyFormatter.formatRupiah', () {
    test('formats standard Rupiah amounts with dot thousands separator', () {
      expect(CurrencyFormatter.formatRupiah(Decimal.zero), 'Rp0');
      expect(CurrencyFormatter.formatRupiah(Decimal.parse('500')), 'Rp500');
      expect(CurrencyFormatter.formatRupiah(Decimal.parse('5400')), 'Rp5.400');
      expect(CurrencyFormatter.formatRupiah(Decimal.parse('12405')), 'Rp12.405');
      expect(CurrencyFormatter.formatRupiah(Decimal.parse('13315')), 'Rp13.315');
      expect(
        CurrencyFormatter.formatRupiah(Decimal.parse('10000000')),
        'Rp10.000.000',
      );
    });

    test('rounds half-up at display time without using double', () {
      expect(
        CurrencyFormatter.formatRupiah(Decimal.parse('20353.157894736842')),
        'Rp20.353',
      );
      expect(
        CurrencyFormatter.formatRupiah(Decimal.parse('27566.666666666667')),
        'Rp27.567',
      );
      expect(
        CurrencyFormatter.formatRupiah(Decimal.parse('100.5')),
        'Rp101',
      );
      expect(
        CurrencyFormatter.formatRupiah(
          Decimal.parse('20353.157894736842'),
          decimalDigits: 2,
        ),
        'Rp20.353,16',
      );
      expect(
        CurrencyFormatter.formatRupiah(
          Decimal.parse('12405'),
          decimalDigits: 2,
        ),
        'Rp12.405,00',
      );
    });

    test('formats negative Rupiah amounts cleanly', () {
      expect(
        CurrencyFormatter.formatRupiah(Decimal.parse('-1200000')),
        '-Rp1.200.000',
      );
      expect(
        CurrencyFormatter.formatRupiah(Decimal.parse('-100.5')),
        '-Rp101',
      );
    });

    test('rejects negative decimalDigits', () {
      expect(
        () => CurrencyFormatter.formatRupiah(Decimal.one, decimalDigits: -1),
        throwsArgumentError,
      );
    });
  });

  group('CurrencyFormatter.formatDecimal', () {
    test('formats Indonesian decimals and strips trailing zeros', () {
      expect(CurrencyFormatter.formatDecimal(Decimal.parse('18.00')), '18');
      expect(
        CurrencyFormatter.formatDecimal(Decimal.parse('1250.50')),
        '1.250,5',
      );
      expect(
        CurrencyFormatter.formatDecimal(Decimal.parse('0.05')),
        '0,05',
      );
      expect(
        CurrencyFormatter.formatDecimal(Decimal.parse('16500')),
        '16.500',
      );
    });
  });
}
