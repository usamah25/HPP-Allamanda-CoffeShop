import 'package:allamanda_hpp/core/errors/app_failure.dart';
import 'package:allamanda_hpp/core/json/display_decimal.dart';
import 'package:allamanda_hpp/core/period/period_provider.dart';
import 'package:allamanda_hpp/features/auth/domain/auth_models.dart';
import 'package:allamanda_hpp/features/calculation/domain/calculation_models.dart';
import 'package:allamanda_hpp/features/history/domain/calculation_history_models.dart';
import 'package:allamanda_hpp/features/pricing/domain/pricing_models.dart';
import 'package:decimal/decimal.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Immutable calculation history repository (`US-602`).
///
/// Write path is strictly server-side via `rpc('save_calculation')`.
/// There are intentionally NO direct `INSERT`, `UPDATE`, or `DELETE` methods.
abstract interface class CalculationHistoryRepository {
  /// Recomputes HPP & suggested price on PostgreSQL and inserts an immutable snapshot row.
  ///
  /// Client sends ONLY `(productId, period, method, percent)` — never client-computed HPP or price.
  Future<String> saveCalculation({
    required String productId,
    required DateTime period,
    required PricingMethod method,
    required Decimal percent,
  });

  Future<List<CalculationRecord>> listCalculations({
    required String workspaceId,
    DateTime? period,
    String? productId,
    int limit = 200,
  });

  Future<CalculationRecord> getCalculation({required String id});
}

class SupabaseCalculationHistoryRepository
    implements CalculationHistoryRepository {
  const SupabaseCalculationHistoryRepository(this._client);

  final SupabaseClient _client;

  @override
  Future<String> saveCalculation({
    required String productId,
    required DateTime period,
    required PricingMethod method,
    required Decimal percent,
  }) async {
    try {
      final raw = await _client.rpc<dynamic>(
        'save_calculation',
        params: {
          'p_product': productId,
          'p_period': formatPeriodSql(period),
          'p_method': method.dbValue,
          'p_percent': percent.toString(),
        },
      );
      if (raw is String && raw.isNotEmpty) {
        return raw;
      }
      throw const UnknownFailure(
        message: 'Server tidak mengembalikan ID riwayat perhitungan.',
      );
    } catch (error) {
      throw AppErrorMapper.map(error);
    }
  }

  @override
  Future<List<CalculationRecord>> listCalculations({
    required String workspaceId,
    DateTime? period,
    String? productId,
    int limit = 200,
  }) async {
    try {
      var query = _client
          .from('calculations')
          .select()
          .eq('workspace_id', workspaceId);
      if (period != null) {
        query = query.eq('period', formatPeriodSql(period));
      }
      if (productId != null) {
        query = query.eq('product_id', productId);
      }
      final rows = await query
          .order('calculated_at', ascending: false)
          .limit(limit);
      return [
        for (final row in rows) mapRow(Map<String, dynamic>.from(row)),
      ];
    } catch (error) {
      throw AppErrorMapper.map(error);
    }
  }

  @override
  Future<CalculationRecord> getCalculation({required String id}) async {
    try {
      final row = await _client
          .from('calculations')
          .select()
          .eq('id', id)
          .single();
      return mapRow(Map<String, dynamic>.from(row));
    } catch (error) {
      throw AppErrorMapper.map(error);
    }
  }

  /// Parses one `public.calculations` row + its frozen `snapshot` JSONB payload.
  static CalculationRecord mapRow(Map<String, dynamic> row) {
    final snapshot = row['snapshot'] is Map
        ? Map<String, dynamic>.from(row['snapshot'] as Map)
        : const <String, dynamic>{};

    final ingredientsRaw = (snapshot['ingredients'] as List<dynamic>?) ?? const [];
    final activitiesRaw = (snapshot['activities'] as List<dynamic>?) ?? const [];
    final warningsRaw = (snapshot['warnings'] as List<dynamic>?) ?? const [];

    final ingredients = <HppIngredientLine>[
      for (final item in ingredientsRaw)
        if (item is Map)
          HppIngredientLine(
            ingredient: (item['ingredient'] as String?) ?? '',
            qtyBase: parseDisplayDecimal(item['qty_base'], field: 'qty_base'),
            unit: (item['unit'] as String?) ?? '',
            wastePct: parseDisplayDecimal(item['waste_pct'], field: 'waste_pct'),
            unitCost: parseDisplayDecimal(item['unit_cost'], field: 'unit_cost'),
            cost: parseDisplayDecimal(item['cost'], field: 'cost'),
          ),
    ];

    final activities = <HppActivityLine>[
      for (final item in activitiesRaw)
        if (item is Map)
          HppActivityLine(
            activity: (item['activity'] as String?) ?? '',
            costClass: (item['cost_class'] as String?) ?? 'overhead',
            driver: (item['driver'] as String?) ?? '',
            rate: parseDisplayDecimal(item['rate'], field: 'rate'),
            usagePerBatch: parseDisplayDecimal(
              item['usage_per_batch'],
              field: 'usage_per_batch',
            ),
            cost: parseDisplayDecimal(item['cost'], field: 'cost'),
          ),
    ];

    CalculationPricingSnapshot? pricingSnapshot;
    if (snapshot['pricing'] is Map) {
      final p = Map<String, dynamic>.from(snapshot['pricing'] as Map);
      pricingSnapshot = CalculationPricingSnapshot(
        method: PricingMethod.fromDbValue((p['method'] as String?) ?? 'markup'),
        percent: parseDisplayDecimal(p['percent'], field: 'pricing.percent'),
        rawPrice: parseDisplayDecimal(
          p['raw_price'],
          field: 'pricing.raw_price',
        ),
        roundingStep: (p['rounding_step'] as num?)?.toInt() ?? 1,
        suggestedPrice: parseDisplayDecimal(
          p['suggested_price'],
          field: 'pricing.suggested_price',
        ),
        profitPerUnit: parseDisplayDecimal(
          p['profit_per_unit'],
          field: 'pricing.profit_per_unit',
        ),
      );
    }

    final periodRaw = row['period'] as String?;
    final parsedPeriod = periodRaw == null
        ? DateTime(DateTime.now().year, DateTime.now().month, 1)
        : DateTime.parse(periodRaw);
    final calculatedAtRaw = row['calculated_at'] as String?;
    final calculatedAt = calculatedAtRaw == null
        ? DateTime.now()
        : DateTime.parse(calculatedAtRaw).toLocal();

    return CalculationRecord(
      id: row['id'] as String,
      workspaceId: row['workspace_id'] as String,
      productId: row['product_id'] as String?,
      productName: (row['product_name'] as String?) ?? '',
      period: DateTime(parsedPeriod.year, parsedPeriod.month, 1),
      calculatedAt: calculatedAt,
      createdBy: row['created_by'] as String?,
      yieldQty: parseOptionalDisplayDecimal(
            row['yield_qty'],
            field: 'yield_qty',
          ) ??
          Decimal.one,
      materialCost: parseDisplayDecimal(
        row['material_cost'],
        field: 'material_cost',
      ),
      laborCost: parseDisplayDecimal(row['labor_cost'], field: 'labor_cost'),
      overheadCost: parseDisplayDecimal(
        row['overhead_cost'],
        field: 'overhead_cost',
      ),
      totalCost: parseDisplayDecimal(row['total_cost'], field: 'total_cost'),
      unitCost: parseDisplayDecimal(row['unit_cost'], field: 'unit_cost'),
      capacityMode: CapacityMode.fromDbValue(
        (row['capacity_mode'] as String?) ?? 'capacity',
      ),
      pricingMethod: PricingMethod.fromDbValue(
        (row['pricing_method'] as String?) ?? 'markup',
      ),
      pricingPercent: parseDisplayDecimal(
        row['pricing_percent'],
        field: 'pricing_percent',
      ),
      suggestedPrice: parseDisplayDecimal(
        row['suggested_price'],
        field: 'suggested_price',
      ),
      formulaVersion: (row['formula_version'] as num?)?.toInt() ?? 1,
      ingredients: ingredients,
      activities: activities,
      warnings: warningsRaw.map((w) => w.toString()).toList(growable: false),
      pricingSnapshot: pricingSnapshot,
    );
  }
}
