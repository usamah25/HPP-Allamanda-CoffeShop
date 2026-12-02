import 'package:allamanda_hpp/core/errors/app_failure.dart';
import 'package:allamanda_hpp/features/activities/domain/activity_models.dart';
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Repository abstraction for ABC activities (`public.activities`, US-402).
abstract interface class ActivityRepository {
  Future<List<Activity>> listActivities({required String workspaceId});

  Future<Activity> createActivity({
    required String workspaceId,
    required ActivityInput input,
  });

  Future<Activity> updateActivity({
    required String id,
    required ActivityInput input,
  });

  Future<ActivityDependencyCounts> getDependencies({required String activityId});

  /// Blocks deletion whenever the activity has any allocation, usage, or capacity row.
  Future<void> deleteActivity({required String id});
}

class SupabaseActivityRepository implements ActivityRepository {
  const SupabaseActivityRepository(this._client);

  final SupabaseClient _client;

  static const _select = 'id, workspace_id, name, cost_class, driver_name';

  @override
  Future<List<Activity>> listActivities({required String workspaceId}) async {
    try {
      final rows = await _client
          .from('activities')
          .select(_select)
          .eq('workspace_id', workspaceId)
          .order('name', ascending: true);
      return rows.map(mapActivityRow).toList(growable: false);
    } catch (error) {
      throw AppErrorMapper.map(error);
    }
  }

  @override
  Future<Activity> createActivity({
    required String workspaceId,
    required ActivityInput input,
  }) async {
    final payload = buildWritePayload(input)..['workspace_id'] = workspaceId;
    try {
      final row = await _client
          .from('activities')
          .insert(payload)
          .select(_select)
          .single();
      return mapActivityRow(row);
    } catch (error) {
      throw AppErrorMapper.map(error);
    }
  }

  @override
  Future<Activity> updateActivity({
    required String id,
    required ActivityInput input,
  }) async {
    final payload = buildWritePayload(input);
    try {
      final row = await _client
          .from('activities')
          .update(payload)
          .eq('id', id)
          .select(_select)
          .single();
      return mapActivityRow(row);
    } catch (error) {
      throw AppErrorMapper.map(error);
    }
  }

  @override
  Future<ActivityDependencyCounts> getDependencies({
    required String activityId,
  }) async {
    try {
      final results = await Future.wait([
        _client
            .from('resource_allocations')
            .select('resource_cost_id')
            .eq('activity_id', activityId),
        _client
            .from('product_activity_usage')
            .select('product_id')
            .eq('activity_id', activityId),
        _client
            .from('activity_capacity')
            .select('period')
            .eq('activity_id', activityId),
      ]);

      return ActivityDependencyCounts(
        allocationsCount: results[0].length,
        usagesCount: results[1].length,
        capacitiesCount: results[2].length,
      );
    } catch (error) {
      throw AppErrorMapper.map(error);
    }
  }

  @override
  Future<void> deleteActivity({required String id}) async {
    final deps = await getDependencies(activityId: id);
    if (deps.hasDependencies) {
      throw buildBlockedDeleteFailure(deps);
    }
    try {
      await _client.from('activities').delete().eq('id', id);
    } catch (error) {
      throw AppErrorMapper.map(error);
    }
  }

  static ValidationFailure buildBlockedDeleteFailure(
    ActivityDependencyCounts deps,
  ) {
    return ValidationFailure(
      message: 'Ubah atau hapus alokasi/pemakaian aktivitas ini terlebih dahulu.',
      actionHint:
          'Aktivitas ini masih terhubung dengan ${deps.describeIndonesian()}.',
    );
  }

  @visibleForTesting
  static Map<String, dynamic> buildWritePayload(ActivityInput input) {
    final name = input.name.trim();
    if (name.isEmpty) {
      throw const ValidationFailure(message: 'Nama aktivitas wajib diisi.');
    }
    final driver = input.driverName.trim();
    if (driver.isEmpty) {
      throw const ValidationFailure(
        message: 'Nama pemicu biaya (cost driver) wajib diisi.',
        actionHint: 'Misalnya: menit kerja, shot espresso, menit barista, atau unit kemasan.',
      );
    }
    return <String, dynamic>{
      'name': name,
      'cost_class': input.costClass.dbValue,
      'driver_name': driver,
    };
  }

  @visibleForTesting
  static Activity mapActivityRow(Map<String, dynamic> row) {
    return Activity(
      id: row['id'] as String,
      workspaceId: row['workspace_id'] as String,
      name: row['name'] as String,
      costClass: CostClass.fromDbValue(row['cost_class'] as String),
      driverName: row['driver_name'] as String,
    );
  }
}
