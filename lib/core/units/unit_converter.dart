import 'package:decimal/decimal.dart';

/// Canonical database base units (AGENTS.md §3.6).
enum BaseUnit {
  g('g', 'Gram'),
  ml('ml', 'Mililiter'),
  pcs('pcs', 'Buah / Pcs');

  const BaseUnit(this.dbValue, this.label);

  final String dbValue;
  final String label;

  static BaseUnit fromDbValue(String value) {
    return BaseUnit.values.firstWhere(
      (u) => u.dbValue == value,
      orElse: () => throw ArgumentError.value(value, 'value', 'Satuan dasar tidak dikenali'),
    );
  }
}

/// Supported purchase/input units mapped cleanly to a single [BaseUnit].
enum InputUnit {
  g('g', 'Gram (g)', BaseUnit.g, 1),
  kg('kg', 'Kilogram (kg)', BaseUnit.g, 1000),
  ml('ml', 'Mililiter (ml)', BaseUnit.ml, 1),
  l('L', 'Liter (L)', BaseUnit.ml, 1000),
  pcs('pcs', 'Buah / Pcs', BaseUnit.pcs, 1);

  const InputUnit(this.symbol, this.label, this.baseUnit, this.multiplierToBase);

  final String symbol;
  final String label;
  final BaseUnit baseUnit;
  final int multiplierToBase;
}

class UnitConversionResult {
  const UnitConversionResult({
    required this.quantityBase,
    required this.baseUnit,
  });

  final Decimal quantityBase;
  final BaseUnit baseUnit;
}

/// Single authoritative unit converter (`kg -> g`, `L -> ml`, `g/ml/pcs`) using [Decimal].
abstract final class UnitConverter {
  static UnitConversionResult toBaseUnit({
    required Decimal quantity,
    required InputUnit fromUnit,
  }) {
    if (quantity <= Decimal.zero) {
      throw ArgumentError.value(
        quantity,
        'quantity',
        'Jumlah harus lebih besar dari nol',
      );
    }

    final factor = Decimal.fromInt(fromUnit.multiplierToBase);
    return UnitConversionResult(
      quantityBase: quantity * factor,
      baseUnit: fromUnit.baseUnit,
    );
  }
}
