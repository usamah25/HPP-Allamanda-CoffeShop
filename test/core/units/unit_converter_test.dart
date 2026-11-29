import 'package:allamanda_hpp/core/units/unit_converter.dart';
import 'package:decimal/decimal.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('UnitConverter.toBaseUnit', () {
    test('converts kg to g and L to ml using exact Decimal arithmetic', () {
      final coffeePack = UnitConverter.toBaseUnit(
        quantity: Decimal.parse('1'),
        fromUnit: InputUnit.kg,
      );
      expect(coffeePack.baseUnit, BaseUnit.g);
      expect(coffeePack.quantityBase, Decimal.parse('1000'));

      final quarterKg = UnitConverter.toBaseUnit(
        quantity: Decimal.parse('0.25'),
        fromUnit: InputUnit.kg,
      );
      expect(quarterKg.baseUnit, BaseUnit.g);
      expect(quarterKg.quantityBase, Decimal.parse('250'));

      final milkBottle = UnitConverter.toBaseUnit(
        quantity: Decimal.parse('1.5'),
        fromUnit: InputUnit.l,
      );
      expect(milkBottle.baseUnit, BaseUnit.ml);
      expect(milkBottle.quantityBase, Decimal.parse('1500'));
    });

    test('preserves base units g, ml, and pcs unchanged', () {
      final gRes = UnitConverter.toBaseUnit(
        quantity: Decimal.parse('18'),
        fromUnit: InputUnit.g,
      );
      expect(gRes.baseUnit, BaseUnit.g);
      expect(gRes.quantityBase, Decimal.parse('18'));

      final mlRes = UnitConverter.toBaseUnit(
        quantity: Decimal.parse('50'),
        fromUnit: InputUnit.ml,
      );
      expect(mlRes.baseUnit, BaseUnit.ml);
      expect(mlRes.quantityBase, Decimal.parse('50'));

      final pcsRes = UnitConverter.toBaseUnit(
        quantity: Decimal.parse('100'),
        fromUnit: InputUnit.pcs,
      );
      expect(pcsRes.baseUnit, BaseUnit.pcs);
      expect(pcsRes.quantityBase, Decimal.parse('100'));
    });

    test('rejects zero or negative quantities', () {
      expect(
        () => UnitConverter.toBaseUnit(
          quantity: Decimal.zero,
          fromUnit: InputUnit.g,
        ),
        throwsArgumentError,
      );
      expect(
        () => UnitConverter.toBaseUnit(
          quantity: Decimal.parse('-5'),
          fromUnit: InputUnit.kg,
        ),
        throwsArgumentError,
      );
    });

    test('parses canonical BaseUnit values from database', () {
      expect(BaseUnit.fromDbValue('g'), BaseUnit.g);
      expect(BaseUnit.fromDbValue('ml'), BaseUnit.ml);
      expect(BaseUnit.fromDbValue('pcs'), BaseUnit.pcs);
      expect(() => BaseUnit.fromDbValue('kg'), throwsArgumentError);
    });
  });
}
