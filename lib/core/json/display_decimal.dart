import 'package:allamanda_hpp/core/errors/app_failure.dart';
import 'package:decimal/decimal.dart';

/// Converts a number taken from an RPC `jsonb` payload into a [Decimal] **for display only**.
///
/// WARNING (verified in `test/core/json/jsonb_precision_test.dart`): `postgrest` decodes the
/// response with `dart:convert`, so a fractional JSON number is already an IEEE-754 `double`
/// (~15-17 significant digits) when it reaches this function. This helper can therefore only
/// recover the shortest round-trip representation of that `double`, NOT the exact PostgreSQL
/// `NUMERIC` value. Never feed the result into a calculation that is persisted or compared
/// against the exact oracle. Exact math lives in PostgreSQL (`NUMERIC`).
///
/// Strings are parsed exactly (used by RPCs that return numerics as TEXT).
Decimal parseDisplayDecimal(Object? raw, {required String field}) {
  try {
    if (raw is String) return Decimal.parse(raw);
    if (raw is int) return Decimal.fromInt(raw);
    if (raw is double) {
      if (raw.isNaN || raw.isInfinite) {
        throw const FormatException('non-finite number');
      }
      return Decimal.parse(raw.toString());
    }
  } on FormatException {
    // fall through to the explicit failure below
  }
  throw DatabaseFailure(
    message: 'Format angka dari server tidak dikenali (kolom $field).',
    actionHint: 'Muat ulang halaman atau hubungi pengembang bila berulang.',
  );
}

/// Nullable variant of [parseDisplayDecimal] for optional numeric `jsonb` fields
/// (e.g., `capacity_qty` or `rate` when driver capacity/volume has not been set).
Decimal? parseOptionalDisplayDecimal(Object? raw, {required String field}) {
  if (raw == null) return null;
  return parseDisplayDecimal(raw, field: field);
}
