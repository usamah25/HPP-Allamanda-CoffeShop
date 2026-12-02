import 'package:allamanda_hpp/core/errors/app_failure.dart';
import 'package:allamanda_hpp/core/period/period_provider.dart';
import 'package:allamanda_hpp/features/abc_inputs/domain/abc_input_models.dart';
import 'package:decimal/decimal.dart';
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Repository abstraction for Stage-2 ABC inputs (US-404 & US-405):
/// `activity_capacity`, `product_activity_usage`, and `production_volumes`.
abstract interface class AbcInputRepository {
  Future<List<ActivityCapacityEntry>> listCapacities({
    required String workspaceId,
    required DateTime period,
  });

  Future<ActivityCapacityEntry> upsertCapacity({
    required String workspaceId,
    required DateTime period,
    required ActivityCapacityInput input,
  });

  Future<List<ProductActivityUsageEntry>> listUsagesForProduct({
    required String productId,
  });

  Future<ProductActivityUsageEntry> upsertUsage({
    required String workspaceId,
    required ProductActivityUsageInput input,
  });

  Future<List<ProductionVolumeEntry>> listVolumes({
    required String workspaceId,
    required DateTime period,
  });

  Future<ProductionVolumeEntry> upsertVolume({
    required String workspaceId,
    required DateTime period,
    required ProductionVolumeInput input,
  });
}

class SupabaseAbcInputRepository implements AbcInputRepository {
  const SupabaseAbcInputRepository(this._client);

  final SupabaseClient _client;

  static const _capacitySelect =
      'workspace_id, activity_id, period, capacity_qty, is_estimate, source_note';
  static const _usageSelect =
      'workspace_id, product_id, activity_id, driver_qty_per_batch, is_estimate, source_note';
  static const _volumeSelect =
      'workspace_id, product_id, period, units_produced, is_estimate, source_note';

  @override
  Future<List<ActivityCapacityEntry>> listCapacities({
    required String workspaceId,
    required DateTime period,
  }) async {
    try {
      final rows = await _client
          .from('activity_capacity')
          .select(_capacitySelect)
          .eq('workspace_id', workspaceId)
          .eq('period', formatPeriodSql(period));
      return rows.map(mapCapacityRow).toList(growable: false);
    } catch (error) {
      throw AppErrorMapper.map(error);
    }
  }

  @override
  Future<ActivityCapacityEntry> upsertCapacity({
    required String workspaceId,
    required DateTime period,
    required ActivityCapacityInput input,
  }) async {
    final payload = buildCapacityPayload(
      workspaceId: workspaceId,
      period: period,
      input: input,
    );
    try {
      final row = await _client
          .from('activity_capacity')
          .upsert(payload, onConflict: 'activity_id,period')
          .select(_capacitySelect)
          .single();
      return mapCapacityRow(row);
    } catch (error) {
      throw AppErrorMapper.map(error);
    }
  }

  @override
  Future<List<ProductActivityUsageEntry>> listUsagesForProduct({
    required String productId,
  }) async {
    try {
      final rows = await _client
          .from('product_activity_usage')
          .select(_usageSelect)
          .eq('product_id', productId);
      return rows.map(mapUsageRow).toList(growable: false);
    } catch (error) {
      throw AppErrorMapper.map(error);
    }
  }

  @override
  Future<ProductActivityUsageEntry> upsertUsage({
    required String workspaceId,
    required ProductActivityUsageInput input,
  }) async {
    final payload = buildUsagePayload(
      workspaceId: workspaceId,
      input: input,
    );
    try {
      final row = await _client
          .from('product_activity_usage')
          .upsert(payload, onConflict: 'product_id,activity_id')
          .select(_usageSelect)
          .single();
      return mapUsageRow(row);
    } catch (error) {
      throw AppErrorMapper.map(error);
    }
  }

  @override
  Future<List<ProductionVolumeEntry>> listVolumes({
    required String workspaceId,
    required DateTime period,
  }) async {
    try {
      final rows = await _client
          .from('production_volumes')
          .select(_volumeSelect)
          .eq('workspace_id', workspaceId)
          .eq('period', formatPeriodSql(period));
      return rows.map(mapVolumeRow).toList(growable: false);
    } catch (error) {
      throw AppErrorMapper.map(error);
    }
  }

  @override
  Future<ProductionVolumeEntry> upsertVolume({
    required String workspaceId,
    required DateTime period,
    required ProductionVolumeInput input,
  }) async {
    final payload = buildVolumePayload(
      workspaceId: workspaceId,
      period: period,
      input: input,
    );
    try {
      final row = await _client
          .from('production_volumes')
          .upsert(payload, onConflict: 'product_id,period')
          .select(_volumeSelect)
          .single();
      return mapVolumeRow(row);
    } catch (error) {
      throw AppErrorMapper.map(error);
    }
  }

  static String _requireSourceNote({
    required bool isEstimate,
    required String sourceNote,
  }) {
    final trimmed = sourceNote.trim();
    if (trimmed.isEmpty) {
      throw ValidationFailure(
        message: isEstimate
            ? 'Catatan sumber wajib diisi meski berstatus Estimasi.'
            : 'Data berstatus Aktual wajib menyertakan catatan bukti/sumber.',
        actionHint:
            'Isi catatan sumber (mis. Perkiraan awal, Stopwatch, atau Wawancara karyawan).',
      );
    }
    return trimmed;
  }

  /// Validates [ActivityCapacityInput] (`capacityQty > 0` + D-19 mandatory source note).
  @visibleForTesting
  static Map<String, dynamic> buildCapacityPayload({
    required String workspaceId,
    required DateTime period,
    required ActivityCapacityInput input,
  }) {
    if (input.activityId.trim().isEmpty) {
      throw const ValidationFailure(message: 'Aktivitas wajib dipilih.');
    }
    if (input.capacityQty <= Decimal.zero) {
      throw const ValidationFailure(
        message: 'Kapasitas driver harus lebih dari 0.',
        actionHint: 'Masukkan kapasitas normal aktivitas dalam satu bulan (> 0).',
      );
    }
    final note = _requireSourceNote(
      isEstimate: input.isEstimate,
      sourceNote: input.sourceNote,
    );
    return <String, dynamic>{
      'workspace_id': workspaceId,
      'activity_id': input.activityId,
      'period': formatPeriodSql(period),
      'capacity_qty': input.capacityQty.toString(),
      'is_estimate': input.isEstimate,
      'source_note': note,
    };
  }

  /// Validates [ProductActivityUsageInput] (`driverQtyPerBatch >= 0` + D-19 mandatory source note).
  @visibleForTesting
  static Map<String, dynamic> buildUsagePayload({
    required String workspaceId,
    required ProductActivityUsageInput input,
  }) {
    if (input.productId.trim().isEmpty || input.activityId.trim().isEmpty) {
      throw const ValidationFailure(message: 'Menu dan aktivitas wajib dipilih.');
    }
    if (input.driverQtyPerBatch < Decimal.zero) {
      throw const ValidationFailure(
        message: 'Pemakaian driver tidak boleh negatif.',
        actionHint: 'Masukkan 0 jika menu tidak menggunakan aktivitas ini, atau nilai positif.',
      );
    }
    final note = _requireSourceNote(
      isEstimate: input.isEstimate,
      sourceNote: input.sourceNote,
    );
    return <String, dynamic>{
      'workspace_id': workspaceId,
      'product_id': input.productId,
      'activity_id': input.activityId,
      'driver_qty_per_batch': input.driverQtyPerBatch.toString(),
      'is_estimate': input.isEstimate,
      'source_note': note,
    };
  }

  /// Validates [ProductionVolumeInput] (`unitsProduced >= 0` + D-19 mandatory source note).
  @visibleForTesting
  static Map<String, dynamic> buildVolumePayload({
    required String workspaceId,
    required DateTime period,
    required ProductionVolumeInput input,
  }) {
    if (input.productId.trim().isEmpty) {
      throw const ValidationFailure(message: 'Menu wajib dipilih.');
    }
    if (input.unitsProduced < Decimal.zero) {
      throw const ValidationFailure(
        message: 'Volume produksi tidak boleh negatif.',
        actionHint: 'Masukkan 0 atau jumlah unit yang diproduksi pada bulan ini.',
      );
    }
    final note = _requireSourceNote(
      isEstimate: input.isEstimate,
      sourceNote: input.sourceNote,
    );
    return <String, dynamic>{
      'workspace_id': workspaceId,
      'product_id': input.productId,
      'period': formatPeriodSql(period),
      'units_produced': input.unitsProduced.toString(),
      'is_estimate': input.isEstimate,
      'source_note': note,
    };
  }

  @visibleForTesting
  static ActivityCapacityEntry mapCapacityRow(Map<String, dynamic> row) {
    return ActivityCapacityEntry(
      workspaceId: row['workspace_id'] as String,
      activityId: row['activity_id'] as String,
      period: DateTime.parse(row['period'] as String),
      capacityQty: Decimal.parse(row['capacity_qty'].toString()),
      isEstimate: (row['is_estimate'] as bool?) ?? true,
      sourceNote: row['source_note'] as String?,
    );
  }

  @visibleForTesting
  static ProductActivityUsageEntry mapUsageRow(Map<String, dynamic> row) {
    return ProductActivityUsageEntry(
      workspaceId: row['workspace_id'] as String,
      productId: row['product_id'] as String,
      activityId: row['activity_id'] as String,
      driverQtyPerBatch: Decimal.parse(row['driver_qty_per_batch'].toString()),
      isEstimate: (row['is_estimate'] as bool?) ?? true,
      sourceNote: row['source_note'] as String?,
    );
  }

  @visibleForTesting
  static ProductionVolumeEntry mapVolumeRow(Map<String, dynamic> row) {
    return ProductionVolumeEntry(
      workspaceId: row['workspace_id'] as String,
      productId: row['product_id'] as String,
      period: DateTime.parse(row['period'] as String),
      unitsProduced: Decimal.parse(row['units_produced'].toString()),
      isEstimate: (row['is_estimate'] as bool?) ?? true,
      sourceNote: row['source_note'] as String?,
    );
  }
}
