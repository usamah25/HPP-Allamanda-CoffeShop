import 'package:decimal/decimal.dart';

/// Strict Indonesian number parser returning exact [Decimal] values (never `double`).
///
/// Supports:
/// - Rupiah / thousand-grouped integers: `300.000` -> `300000`, `Rp 300.000` -> `300000`
/// - Indonesian decimal comma: `0,5` -> `0.5`, `1.250,75` -> `1250.75`
/// - Plain dot decimals: `0.5` -> `0.5`, `18.25` -> `18.25`
abstract final class IndonesianNumberParser {
  static final _rupiahPrefix = RegExp(r'^rp\.?\s*', caseSensitive: false);
  static final _groupedIndonesian = RegExp(r'^\d{1,3}(\.\d{3})+(,\d+)?$');
  static final _commaDecimal = RegExp(r'^\d+,\d+$');
  static final _dotDecimal = RegExp(r'^\d+(\.\d+)?$');

  /// Parses an Indonesian monetary or quantity string into an exact [Decimal],
  /// or returns `null` when the input cannot be parsed unambiguously.
  static Decimal? tryParse(String raw) {
    final cleaned = raw
        .trim()
        .replaceFirst(_rupiahPrefix, '')
        .replaceAll(' ', '');
    if (cleaned.isEmpty) return null;

    var negative = false;
    var body = cleaned;
    if (body.startsWith('-')) {
      negative = true;
      body = body.substring(1);
    } else if (body.startsWith('+')) {
      body = body.substring(1);
    }
    if (body.isEmpty) return null;

    String? normalized;
    if (_groupedIndonesian.hasMatch(body)) {
      normalized = body.replaceAll('.', '').replaceAll(',', '.');
    } else if (_commaDecimal.hasMatch(body)) {
      normalized = body.replaceAll(',', '.');
    } else if (_dotDecimal.hasMatch(body)) {
      normalized = body;
    }

    if (normalized == null) return null;
    final parsed = Decimal.tryParse(negative ? '-$normalized' : normalized);
    return parsed;
  }

  /// Converts a user-entered percentage (`0`..`< 100`, e.g. `5` for 5%) into
  /// the database fraction (`0`..`< 1`, e.g. `0.05`) using exact [Decimal] shift.
  static Decimal? tryParseWasteFraction(String rawPercent) {
    final percent = tryParse(rawPercent);
    if (percent == null) return null;
    if (percent < Decimal.zero || percent >= Decimal.fromInt(100)) {
      return null;
    }
    return percent.shift(-2);
  }

  /// Converts a stored database waste fraction (`0.05`) back to percentage (`5`).
  static Decimal wasteFractionToPercent(Decimal fraction) {
    return fraction.shift(2);
  }
}
