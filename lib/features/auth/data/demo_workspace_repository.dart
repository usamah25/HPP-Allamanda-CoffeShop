import 'package:allamanda_hpp/core/errors/app_failure.dart';
import 'package:allamanda_hpp/features/auth/data/workspace_repository.dart';
import 'package:allamanda_hpp/features/auth/domain/auth_models.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Repository for creating and safely deleting isolated demo workspaces (`is_demo = true`).
///
/// Kept separate from [WorkspaceRepository] to avoid coupling existing auth flows
/// with demo seeding RPCs while keeping every database call typed and mapped.
abstract interface class DemoWorkspaceRepository {
  Future<Workspace> createDemoWorkspaceOctNov2026({
    String name = 'Allamanda Kopi — Demo Okt–Nov 2026',
  });

  Future<void> deleteDemoWorkspace({required String workspaceId});
}

class SupabaseDemoWorkspaceRepository implements DemoWorkspaceRepository {
  const SupabaseDemoWorkspaceRepository(this._client);

  final SupabaseClient _client;

  static const _selectMember =
      'role, workspaces!inner(id, name, rounding_step, capacity_mode, is_demo, created_at)';

  @override
  Future<Workspace> createDemoWorkspaceOctNov2026({
    String name = 'Allamanda Kopi — Demo Okt–Nov 2026',
  }) async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) {
      throw const AuthFailure(
        message: 'Sesi login Anda tidak aktif.',
        actionHint: 'Silakan masuk kembali sebelum membuat workspace demo.',
      );
    }

    final trimmed = name.trim().isEmpty
        ? 'Allamanda Kopi — Demo Okt–Nov 2026'
        : name.trim();

    try {
      final workspaceId = await _client.rpc<String>(
        'create_and_seed_demo_oct_nov_2026',
        params: {'p_name': trimmed},
      );

      final row = await _client
          .from('workspace_members')
          .select(_selectMember)
          .eq('workspace_id', workspaceId)
          .eq('user_id', userId)
          .single();

      return SupabaseWorkspaceRepository.mapMemberRow(row);
    } catch (error) {
      throw AppErrorMapper.map(error);
    }
  }

  @override
  Future<void> deleteDemoWorkspace({required String workspaceId}) async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) {
      throw const AuthFailure(
        message: 'Sesi login Anda tidak aktif.',
        actionHint: 'Silakan masuk kembali sebelum menghapus workspace demo.',
      );
    }

    try {
      await _client.rpc<void>(
        'delete_demo_workspace',
        params: {'p_workspace': workspaceId},
      );
    } catch (error) {
      throw AppErrorMapper.map(error);
    }
  }
}
