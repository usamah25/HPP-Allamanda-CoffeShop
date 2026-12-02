import 'package:allamanda_hpp/core/errors/app_failure.dart';
import 'package:allamanda_hpp/core/json/display_decimal.dart';
import 'package:allamanda_hpp/features/pricing/domain/pricing_models.dart';
import 'package:decimal/decimal.dart';
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Access to server `public.price_suggest(...)` (`US-601`).
///
/// Interactive slider preview uses pure-Decimal [PricingMath], while this repository
/// allows explicit server parity calls without duplicating business formulas.
abstract interface class PricingRepository {
  Future<PriceSuggestion> suggestFromServer({
    required Decimal unitCost,
    required PricingMethod method,
    required Decimal percent,
    required int roundingStep,
  });
}

class SupabasePricingRepository implements PricingRepository {
  const SupabasePricingRepository(this._client);

  final SupabaseClient _client;

  @override
  Future<PriceSuggestion> suggestFromServer({
    required Decimal unitCost,
    required PricingMethod method,
    required Decimal percent,
    required int roundingStep,
  }) async {
    final dynamic raw;
    try {
      raw = await _client.rpc(
        'price_suggest',
        params: {
          'p_unit_cost': unitCost.toString(),
          'p_method': method.dbValue,
          'p_percent': percent.toString(),
          'p_step': roundingStep,
        },
      );
    } catch (error) {
      throw AppErrorMapper.map(error);
    }
    return mapSuggestionJson(raw, unitCost: unitCost);
  }

  /// Maps `price_suggest()` JSONB payload to [PriceSuggestion] (display only, `D-20`).
  @visibleForTesting
  static PriceSuggestion mapSuggestionJson(
    Object? raw, {
    required Decimal unitCost,
  }) {
    if (raw is! Map) {
      throw const DatabaseFailure(
        message: 'Respons rekomendasi harga dari server tidak dikenali.',
        actionHint: 'Muat ulang halaman atau coba lagi.',
      );
    }
    final json = Map<String, dynamic>.from(raw);
    return PriceSuggestion(
      method: PricingMethod.fromDbValue((json['method'] as String?) ?? 'markup'),
      percent: parseDisplayDecimal(json['percent'], field: 'percent'),
      unitCost: unitCost,
      rawPrice: parseDisplayDecimal(json['raw_price'], field: 'raw_price'),
      roundingStep: (json['rounding_step'] as num?)?.toInt() ?? 1,
      suggestedPrice: parseDisplayDecimal(
        json['suggested_price'],
        field: 'suggested_price',
      ),
      profitPerUnit: parseDisplayDecimal(
        json['profit_per_unit'],
        field: 'profit_per_unit',
      ),
    );
  }
}
