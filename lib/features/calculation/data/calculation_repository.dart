import 'package:allamanda_hpp/core/errors/app_failure.dart';
import 'package:allamanda_hpp/core/json/display_decimal.dart';
import 'package:allamanda_hpp/core/period/period_provider.dart';
import 'package:allamanda_hpp/features/auth/domain/auth_models.dart';
import 'package:allamanda_hpp/features/calculation/domain/calculation_models.dart';
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Read-only access to `public.hpp_calculate` (US-502). No cost formula lives in Dart.
abstract interface class CalculationRepository {
  Future<HppResult> calculate({
    required String productId,
    required DateTime period,
  });
}

class SupabaseCalculationRepository implements CalculationRepository {
  const SupabaseCalculationRepository(this._client);

  final SupabaseClient _client;

  @override
  Future<HppResult> calculate({
    required String productId,
    required DateTime period,
  }) async {
    final dynamic raw;
    try {
      raw = await _client.rpc(
        'hpp_calculate',
        params: {
          'p_product': productId,
          'p_period': formatPeriodSql(period),
        },
      );
    } catch (error) {
      throw AppErrorMapper.map(error);
    }
    return mapResultJson(raw);
  }

  /// Maps the server `jsonb` to display-only [HppResult].
  @visibleForTesting
  static HppResult mapResultJson(Object? raw) {
    if (raw is! Map) {
      throw const DatabaseFailure(
        message: 'Respons perhitungan dari server tidak dikenali.',
        actionHint: 'Muat ulang halaman atau hubungi pengembang bila berulang.',
      );
    }
    final json = Map<String, dynamic>.from(raw);

    List<Map<String, dynamic>> list(String key) {
      final value = json[key];
      if (value is! List) return const [];
      return value
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList(growable: false);
    }

    final mode = (json['capacity_mode'] as String?) == 'absorb_all'
        ? CapacityMode.absorbAll
        : CapacityMode.capacity;

    return HppResult(
      formulaVersion: (json['formula_version'] as num?)?.toInt() ?? 0,
      productId: json['product_id'] as String,
      productName: json['product_name'] as String,
      period: DateTime.parse(json['period'] as String),
      yieldQty: parseDisplayDecimal(json['yield_qty'], field: 'yield_qty'),
      capacityMode: mode,
      ingredients: list('ingredients')
          .map(
            (i) => HppIngredientLine(
              ingredient: i['ingredient'] as String,
              qtyBase: parseDisplayDecimal(i['qty_base'], field: 'qty_base'),
              unit: i['unit'] as String,
              wastePct:
                  parseDisplayDecimal(i['waste_pct'], field: 'waste_pct'),
              unitCost:
                  parseDisplayDecimal(i['unit_cost'], field: 'unit_cost'),
              cost: parseDisplayDecimal(i['cost'], field: 'cost'),
            ),
          )
          .toList(growable: false),
      activities: list('activities')
          .map(
            (a) => HppActivityLine(
              activity: a['activity'] as String,
              costClass: a['cost_class'] as String,
              driver: a['driver'] as String,
              rate: parseDisplayDecimal(a['rate'], field: 'rate'),
              usagePerBatch: parseDisplayDecimal(
                a['usage_per_batch'],
                field: 'usage_per_batch',
              ),
              cost: parseDisplayDecimal(a['cost'], field: 'cost'),
            ),
          )
          .toList(growable: false),
      materialCost:
          parseDisplayDecimal(json['material_cost'], field: 'material_cost'),
      laborCost: parseDisplayDecimal(json['labor_cost'], field: 'labor_cost'),
      overheadCost:
          parseDisplayDecimal(json['overhead_cost'], field: 'overhead_cost'),
      batchCost: parseDisplayDecimal(json['batch_cost'], field: 'batch_cost'),
      unitCost: parseDisplayDecimal(json['unit_cost'], field: 'unit_cost'),
      warnings: (json['warnings'] as List? ?? const [])
          .map((e) => e.toString())
          .toList(growable: false),
    );
  }
}
