import 'package:decimal/decimal.dart';

/// Exact Rupiah and decimal formatter backed solely by [Decimal] (never `double`).
///
/// Format standard (AGENTS.md §3.9): `Rp13.315` with `.` thousand separator and
/// `,` decimal separator.
abstract final class CurrencyFormatter {
  /// Formats [amount] as Indonesian Rupiah using half-up rounding only at display time.
  static String formatRupiah(
    Decimal amount, {
    int decimalDigits = 0,
  }) {
    if (decimalDigits < 0) {
      throw ArgumentError.value(decimalDigits, 'decimalDigits', 'Must be >= 0');
    }

    final rounded = amount.round(scale: decimalDigits);
    final isNegative = rounded < Decimal.zero;
    final absValue = rounded.abs();

    final formattedNumber = _formatUnsignedDecimal(
      absValue,
      fixedFractionDigits: decimalDigits,
    );

    return isNegative ? '-Rp$formattedNumber' : 'Rp$formattedNumber';
  }

  /// Formats a [Decimal] quantity or percentage using Indonesian separators
  /// (`.` thousands, `,` decimal) without trailing decimal zeros.
  static String formatDecimal(
    Decimal value, {
    int maxFractionDigits = 2,
  }) {
    if (maxFractionDigits < 0) {
      throw ArgumentError.value(
        maxFractionDigits,
        'maxFractionDigits',
        'Must be >= 0',
      );
    }

    final rounded = value.round(scale: maxFractionDigits);
    final isNegative = rounded < Decimal.zero;
    final absValue = rounded.abs();
    final formatted = _formatUnsignedDecimal(
      absValue,
      trimTrailingZeros: true,
    );

    return isNegative ? '-$formatted' : formatted;
  }

  static String _formatUnsignedDecimal(
    Decimal value, {
    int? fixedFractionDigits,
    bool trimTrailingZeros = false,
  }) {
    final raw = value.toString();
    final parts = raw.split('.');
    final intPart = _groupThousands(parts[0]);
    var fracPart = parts.length > 1 ? parts[1] : '';

    if (fixedFractionDigits != null) {
      if (fixedFractionDigits == 0) {
        return intPart;
      }
      if (fracPart.length < fixedFractionDigits) {
        fracPart = fracPart.padRight(fixedFractionDigits, '0');
      } else if (fracPart.length > fixedFractionDigits) {
        fracPart = fracPart.substring(0, fixedFractionDigits);
      }
      return '$intPart,$fracPart';
    }

    if (trimTrailingZeros && fracPart.isNotEmpty) {
      fracPart = fracPart.replaceFirst(RegExp(r'0+$'), '');
    }

    return fracPart.isEmpty ? intPart : '$intPart,$fracPart';
  }

  static String _groupThousands(String digits) {
    final buffer = StringBuffer();
    final len = digits.length;
    for (var i = 0; i < len; i++) {
      if (i > 0 && (len - i) % 3 == 0) {
        buffer.write('.');
      }
      buffer.write(digits[i]);
    }
    return buffer.toString();
  }
}
