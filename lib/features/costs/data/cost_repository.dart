import 'package:allamanda_hpp/core/errors/app_failure.dart';
import 'package:allamanda_hpp/core/period/period_provider.dart';
import 'package:allamanda_hpp/features/costs/domain/cost_models.dart';
import 'package:decimal/decimal.dart';
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Repository abstraction for monthly resource costs & atomic allocations (US-403).
///
/// HARD RULE: Allocations MUST ONLY be mutated atomically via `saveAllocations`
/// (`rpc('save_allocations')`), never by inserting/deleting rows one by one.
abstract interface class CostRepository {
  Future<List<ResourceCost>> listResourceCosts({
    required String workspaceId,
    required DateTime period,
  });

  Future<ResourceCost> getResourceCost({required String id});

  Future<ResourceCost> createResourceCost({
    required String workspaceId,
    required DateTime period,
    required ResourceCostInput input,
  });

  Future<ResourceCost> updateResourceCost({
    required String id,
    required ResourceCostInput input,
  });

  Future<void> deleteResourceCost({required String id});

  /// Replaces ALL allocations of one resource cost atomically via `save_allocations()`.
  Future<void> saveAllocations({
    required String resourceCostId,
    required List<AllocationDraftItem> items,
  });
}

class SupabaseCostRepository implements CostRepository {
  const SupabaseCostRepository(this._client);

  final SupabaseClient _client;

  static const _select =
      'id, workspace_id, period, name, amount, is_estimate, source_note, '
      'source_type, expense_category_id, source_expense_id, '
      'resource_allocations(resource_cost_id, activity_id, share_pct, activities(name))';

  @override
  Future<List<ResourceCost>> listResourceCosts({
    required String workspaceId,
    required DateTime period,
  }) async {
    try {
      final rows = await _client
          .from('resource_costs')
          .select(_select)
          .eq('workspace_id', workspaceId)
          .eq('period', formatPeriodSql(period))
          .order('name', ascending: true);
      return rows.map(mapResourceCostRow).toList(growable: false);
    } catch (error) {
      throw AppErrorMapper.map(error);
    }
  }

  @override
  Future<ResourceCost> getResourceCost({required String id}) async {
    try {
      final row = await _client
          .from('resource_costs')
          .select(_select)
          .eq('id', id)
          .single();
      return mapResourceCostRow(row);
    } catch (error) {
      throw AppErrorMapper.map(error);
    }
  }

  @override
  Future<ResourceCost> createResourceCost({
    required String workspaceId,
    required DateTime period,
    required ResourceCostInput input,
  }) async {
    final payload = buildWritePayload(input)
      ..['workspace_id'] = workspaceId
      ..['period'] = formatPeriodSql(period);

    try {
      final row = await _client
          .from('resource_costs')
          .insert(payload)
          .select(_select)
          .single();
      return mapResourceCostRow(row);
    } catch (error) {
      throw AppErrorMapper.map(error);
    }
  }

  @override
  Future<ResourceCost> updateResourceCost({
    required String id,
    required ResourceCostInput input,
  }) async {
    final payload = buildWritePayload(input);
    try {
      final row = await _client
          .from('resource_costs')
          .update(payload)
          .eq('id', id)
          .select(_select)
          .single();
      return mapResourceCostRow(row);
    } catch (error) {
      throw AppErrorMapper.map(error);
    }
  }

  @override
  Future<void> deleteResourceCost({required String id}) async {
    try {
      await _client.from('resource_costs').delete().eq('id', id);
    } catch (error) {
      throw AppErrorMapper.map(error);
    }
  }

  @override
  Future<void> saveAllocations({
    required String resourceCostId,
    required List<AllocationDraftItem> items,
  }) async {
    final rpcItems = AllocationMath.buildRpcItems(items);
    try {
      await _client.rpc<void>(
        'save_allocations',
        params: {
          'p_resource_cost': resourceCostId,
          'p_items': rpcItems,
        },
      );
    } catch (error) {
      throw AppErrorMapper.map(error);
    }
  }

  /// Validates [ResourceCostInput] (including D-19 mandatory `source_note`) as exact numeric strings.
  @visibleForTesting
  static Map<String, dynamic> buildWritePayload(ResourceCostInput input) {
    final name = input.name.trim();
    if (name.isEmpty) {
      throw const ValidationFailure(message: 'Nama biaya sumber daya wajib diisi.');
    }
    if (input.amount < Decimal.zero) {
      throw const ValidationFailure(
        message: 'Nominal biaya tidak boleh negatif.',
        actionHint: 'Masukkan jumlah biaya nol atau lebih.',
      );
    }
    final note = input.sourceNote.trim();
    if (note.isEmpty) {
      throw ValidationFailure(
        message: input.isEstimate
            ? 'Catatan sumber wajib diisi meski berstatus Estimasi.'
            : 'Data berstatus Aktual wajib menyertakan catatan bukti/sumber.',
        actionHint:
            'Isi catatan sumber (mis. Perkiraan awal, Tagihan, atau Wawancara karyawan).',
      );
    }

    return <String, dynamic>{
      'name': name,
      'amount': input.amount.toString(),
      'is_estimate': input.isEstimate,
      'source_note': note,
    };
  }

  @visibleForTesting
  static ResourceCost mapResourceCostRow(Map<String, dynamic> row) {
    final rawAllocs =
        (row['resource_allocations'] as List<dynamic>? ?? const <dynamic>[]);
    final allocations = rawAllocs.map((entry) {
      final map = Map<String, dynamic>.from(entry as Map);
      final act = map['activities'];
      final actName =
          act is Map<String, dynamic> ? act['name'] as String? : null;
      return ResourceAllocation(
        resourceCostId:
            (map['resource_cost_id'] as String?) ?? (row['id'] as String),
        activityId: map['activity_id'] as String,
        activityName: actName,
        sharePct: Decimal.parse(map['share_pct'].toString()),
      );
    }).toList(growable: false);

    return ResourceCost(
      id: row['id'] as String,
      workspaceId: row['workspace_id'] as String,
      period: DateTime.parse(row['period'] as String),
      name: row['name'] as String,
      amount: Decimal.parse(row['amount'].toString()),
      isEstimate: (row['is_estimate'] as bool?) ?? true,
      sourceNote: row['source_note'] as String?,
      allocations: allocations,
      sourceType: ResourceCostSource.fromDbValue(row['source_type'] as String?),
      expenseCategoryId: row['expense_category_id'] as String?,
      sourceExpenseId: row['source_expense_id'] as String?,
    );
  }
}
