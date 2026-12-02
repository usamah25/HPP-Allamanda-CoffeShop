import 'package:allamanda_hpp/core/errors/app_failure.dart';
import 'package:allamanda_hpp/core/json/display_decimal.dart';
import 'package:allamanda_hpp/core/period/period_provider.dart';
import 'package:allamanda_hpp/features/reconciliation/domain/reconciliation_models.dart';
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Read-only access to `public.period_reconciliation` (US-503).
abstract interface class ReconciliationRepository {
  Future<PeriodReconciliation> getReconciliation({
    required String workspaceId,
    required DateTime period,
  });
}

class SupabaseReconciliationRepository implements ReconciliationRepository {
  const SupabaseReconciliationRepository(this._client);

  final SupabaseClient _client;

  @override
  Future<PeriodReconciliation> getReconciliation({
    required String workspaceId,
    required DateTime period,
  }) async {
    final dynamic raw;
    try {
      raw = await _client.rpc(
        'period_reconciliation',
        params: {
          'p_workspace': workspaceId,
          'p_period': formatPeriodSql(period),
        },
      );
    } catch (error) {
      throw AppErrorMapper.map(error);
    }
    return mapReconciliationJson(raw);
  }

  /// Maps `period_reconciliation()` JSONB payload to display-only [PeriodReconciliation].
  @visibleForTesting
  static PeriodReconciliation mapReconciliationJson(Object? raw) {
    if (raw is! Map) {
      throw const DatabaseFailure(
        message: 'Respons rekonsiliasi dari server tidak dikenali.',
        actionHint: 'Muat ulang halaman atau hubungi pengembang bila berulang.',
      );
    }
    final json = Map<String, dynamic>.from(raw);

    final rawActivities = json['activities'];
    final activities = (rawActivities is List ? rawActivities : const <dynamic>[])
        .map((entry) {
          final a = Map<String, dynamic>.from(entry as Map);
          return ActivityReconciliationItem(
            activityId: a['activity_id'] as String,
            activityName: a['activity_name'] as String,
            costClass: a['cost_class'] as String,
            driverName: a['driver_name'] as String,
            pool: parseDisplayDecimal(a['pool'], field: 'pool'),
            capacityQty: parseOptionalDisplayDecimal(
              a['capacity_qty'],
              field: 'capacity_qty',
            ),
            consumedQty:
                parseDisplayDecimal(a['consumed_qty'], field: 'consumed_qty'),
            rate: parseOptionalDisplayDecimal(a['rate'], field: 'rate'),
            absorbed: parseDisplayDecimal(a['absorbed'], field: 'absorbed'),
            unused: parseDisplayDecimal(a['unused'], field: 'unused'),
          );
        })
        .toList(growable: false);

    return PeriodReconciliation(
      period: DateTime.parse(json['period'] as String),
      resourceTotal:
          parseDisplayDecimal(json['resource_total'], field: 'resource_total'),
      allocatedTotal: parseDisplayDecimal(
        json['allocated_total'],
        field: 'allocated_total',
      ),
      unallocatedTotal: parseDisplayDecimal(
        json['unallocated_total'],
        field: 'unallocated_total',
      ),
      absorbedTotal:
          parseDisplayDecimal(json['absorbed_total'], field: 'absorbed_total'),
      unusedTotal:
          parseDisplayDecimal(json['unused_total'], field: 'unused_total'),
      activities: activities,
    );
  }
}
