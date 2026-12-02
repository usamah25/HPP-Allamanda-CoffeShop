import 'package:allamanda_hpp/core/errors/app_failure.dart';
import 'package:allamanda_hpp/core/period/period_provider.dart';
import 'package:allamanda_hpp/features/auth/domain/auth_models.dart';
import 'package:allamanda_hpp/features/readiness/domain/readiness_models.dart';
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Repository abstraction for `data_readiness` (US-406) and `seed_demo_data` (US-407).
abstract interface class ReadinessRepository {
  Future<DataReadiness> getDataReadiness({
    required String workspaceId,
    required DateTime period,
  });

  Future<void> seedDemoData({
    required String workspaceId,
    required DateTime period,
  });
}

class SupabaseReadinessRepository implements ReadinessRepository {
  const SupabaseReadinessRepository(this._client);

  final SupabaseClient _client;

  @override
  Future<DataReadiness> getDataReadiness({
    required String workspaceId,
    required DateTime period,
  }) async {
    try {
      final raw = await _client.rpc<dynamic>(
        'data_readiness',
        params: {
          'p_workspace': workspaceId,
          'p_period': formatPeriodSql(period),
        },
      );
      return mapReadinessJson(Map<String, dynamic>.from(raw as Map));
    } catch (error) {
      throw AppErrorMapper.map(error);
    }
  }

  @override
  Future<void> seedDemoData({
    required String workspaceId,
    required DateTime period,
  }) async {
    try {
      await _client.rpc<void>(
        'seed_demo_data',
        params: {
          'p_workspace': workspaceId,
          'p_period': formatPeriodSql(period),
        },
      );
    } catch (error) {
      throw AppErrorMapper.map(error);
    }
  }

  @visibleForTesting
  static DataReadiness mapReadinessJson(Map<String, dynamic> json) {
    final rawSteps = (json['steps'] as List<dynamic>? ?? const <dynamic>[]);
    final steps = rawSteps.map((entry) {
      final map = Map<String, dynamic>.from(entry as Map);
      return ReadinessStep(
        key: map['key'] as String,
        label: map['label'] as String,
        required: map['required'] as bool,
        status: ReadinessStepStatus.fromDbValue(map['status'] as String),
        detail: map['detail'] as String? ?? '',
      );
    }).toList(growable: false);

    return DataReadiness(
      ready: json['ready'] as bool? ?? false,
      period: DateTime.parse(json['period'] as String),
      capacityMode: CapacityMode.fromDbValue(
        (json['capacity_mode'] as String?) ?? 'capacity',
      ),
      steps: steps,
      estimateInputs: (json['estimate_inputs'] as num?)?.toInt() ?? 0,
      totalInputs: (json['total_inputs'] as num?)?.toInt() ?? 0,
      missingSourceNotes: (json['missing_source_notes'] as num?)?.toInt() ?? 0,
    );
  }
}
