import 'package:allamanda_hpp/core/errors/app_failure.dart';
import 'package:allamanda_hpp/features/auth/domain/auth_models.dart';
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Abstraction hiding Supabase queries and `create_workspace` RPC details.
abstract interface class WorkspaceRepository {
  Future<List<Workspace>> listMyWorkspaces();

  Future<Workspace> createWorkspace({required String name});

  Future<Workspace> updateCapacityMode({
    required String workspaceId,
    required CapacityMode capacityMode,
  });

  Future<Workspace> updateRoundingStep({
    required String workspaceId,
    required int roundingStep,
  });
}

class SupabaseWorkspaceRepository implements WorkspaceRepository {
  const SupabaseWorkspaceRepository(this._client);

  final SupabaseClient _client;

  @override
  Future<List<Workspace>> listMyWorkspaces() async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) {
      return const [];
    }

    try {
      final rows = await _client
          .from('workspace_members')
          .select(
            'role, workspaces!inner(id, name, rounding_step, capacity_mode, created_at)',
          )
          .eq('user_id', userId);

      return rows.map(mapMemberRow).toList(growable: false);
    } catch (error) {
      throw AppErrorMapper.map(error);
    }
  }

  @override
  Future<Workspace> createWorkspace({required String name}) async {
    final trimmedName = name.trim();
    if (trimmedName.isEmpty) {
      throw const ValidationFailure(
        message: 'Nama usaha wajib diisi.',
        actionHint: 'Masukkan nama kedai atau usaha Anda terlebih dahulu.',
      );
    }

    final userId = _client.auth.currentUser?.id;
    if (userId == null) {
      throw const AuthFailure(
        message: 'Sesi login Anda tidak aktif.',
        actionHint: 'Silakan masuk kembali sebelum membuat workspace.',
      );
    }

    try {
      final workspaceId = await _client.rpc<String>(
        'create_workspace',
        params: {'p_name': trimmedName},
      );

      final row = await _client
          .from('workspace_members')
          .select(
            'role, workspaces!inner(id, name, rounding_step, capacity_mode, created_at)',
          )
          .eq('workspace_id', workspaceId)
          .eq('user_id', userId)
          .single();

      return mapMemberRow(row);
    } catch (error) {
      throw AppErrorMapper.map(error);
    }
  }

  @override
  Future<Workspace> updateCapacityMode({
    required String workspaceId,
    required CapacityMode capacityMode,
  }) async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) {
      throw const AuthFailure(
        message: 'Sesi login Anda tidak aktif.',
        actionHint: 'Silakan masuk kembali untuk mengubah pengaturan workspace.',
      );
    }

    try {
      await _client
          .from('workspaces')
          .update({'capacity_mode': capacityMode.dbValue})
          .eq('id', workspaceId);

      final row = await _client
          .from('workspace_members')
          .select(
            'role, workspaces!inner(id, name, rounding_step, capacity_mode, created_at)',
          )
          .eq('workspace_id', workspaceId)
          .eq('user_id', userId)
          .single();

      return mapMemberRow(row);
    } catch (error) {
      throw AppErrorMapper.map(error);
    }
  }

  @override
  Future<Workspace> updateRoundingStep({
    required String workspaceId,
    required int roundingStep,
  }) async {
    if (roundingStep < 1) {
      throw const ValidationFailure(
        message: 'Langkah pembulatan minimal 1',
        actionHint: 'Pilih langkah pembulatan minimal Rp1 (mis. Rp1, Rp100, Rp500, atau Rp1.000).',
      );
    }

    final userId = _client.auth.currentUser?.id;
    if (userId == null) {
      throw const AuthFailure(
        message: 'Sesi login Anda tidak aktif.',
        actionHint: 'Silakan masuk kembali untuk mengubah pengaturan workspace.',
      );
    }

    try {
      await _client
          .from('workspaces')
          .update({'rounding_step': roundingStep})
          .eq('id', workspaceId);

      final row = await _client
          .from('workspace_members')
          .select(
            'role, workspaces!inner(id, name, rounding_step, capacity_mode, created_at)',
          )
          .eq('workspace_id', workspaceId)
          .eq('user_id', userId)
          .single();

      return mapMemberRow(row);
    } catch (error) {
      throw AppErrorMapper.map(error);
    }
  }

  @visibleForTesting
  static Workspace mapMemberRow(Map<String, dynamic> row) {
    final ws = row['workspaces'] as Map<String, dynamic>;
    return Workspace(
      id: ws['id'] as String,
      name: ws['name'] as String,
      role: WorkspaceRole.fromDbValue(row['role'] as String),
      roundingStep: (ws['rounding_step'] as num).toInt(),
      capacityMode: CapacityMode.fromDbValue(ws['capacity_mode'] as String),
      createdAt: DateTime.parse(ws['created_at'] as String),
    );
  }
}
