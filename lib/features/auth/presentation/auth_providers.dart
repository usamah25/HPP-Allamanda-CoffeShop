import 'package:allamanda_hpp/core/supabase/supabase_provider.dart';
import 'package:allamanda_hpp/features/auth/data/auth_repository.dart';
import 'package:allamanda_hpp/features/auth/data/workspace_repository.dart';
import 'package:allamanda_hpp/features/auth/domain/auth_models.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final authRepositoryProvider = Provider<AuthRepository>((ref) {
  final client = ref.watch(supabaseClientProvider);
  return SupabaseAuthRepository(client.auth);
});

final workspaceRepositoryProvider = Provider<WorkspaceRepository>((ref) {
  final client = ref.watch(supabaseClientProvider);
  return SupabaseWorkspaceRepository(client);
});

/// Emits the current user immediately and tracks subsequent auth session changes.
final authStateProvider = StreamProvider<AuthUser?>((ref) async* {
  final repository = ref.watch(authRepositoryProvider);
  yield repository.currentUser;
  yield* repository.authStateChanges();
});

/// Handles login and logout actions with explicit [AsyncValue] state.
final authControllerProvider = AsyncNotifierProvider<AuthController, void>(
  AuthController.new,
);

class AuthController extends AsyncNotifier<void> {
  @override
  Future<void> build() async {}

  Future<bool> signIn({
    required String email,
    required String password,
  }) async {
    state = const AsyncLoading();
    final repository = ref.read(authRepositoryProvider);
    final result = await AsyncValue.guard(() async {
      await repository.signInWithPassword(email: email, password: password);
    });
    state = result;
    return !result.hasError;
  }

  Future<void> signOut() async {
    state = const AsyncLoading();
    final repository = ref.read(authRepositoryProvider);
    state = await AsyncValue.guard(() async {
      await repository.signOut();
    });
  }
}

/// Loads workspaces for the authenticated user and supports first-run creation (US-202).
final myWorkspacesProvider =
    AsyncNotifierProvider<MyWorkspacesController, List<Workspace>>(
  MyWorkspacesController.new,
);

class MyWorkspacesController extends AsyncNotifier<List<Workspace>> {
  @override
  Future<List<Workspace>> build() async {
    final user = await ref.watch(authStateProvider.future);
    if (user == null) {
      return const [];
    }
    final repository = ref.watch(workspaceRepositoryProvider);
    return repository.listMyWorkspaces();
  }

  Future<void> reload() async {
    state = const AsyncLoading();
    final repository = ref.read(workspaceRepositoryProvider);
    state = await AsyncValue.guard(repository.listMyWorkspaces);
  }

  Future<Workspace?> createWorkspace({required String name}) async {
    final repository = ref.read(workspaceRepositoryProvider);
    final created = await repository.createWorkspace(name: name);
    final previous = state.asData?.value ?? const <Workspace>[];
    state = AsyncData([created, ...previous.where((w) => w.id != created.id)]);
    return created;
  }

  Future<Workspace> updateCapacityMode({
    required String workspaceId,
    required CapacityMode capacityMode,
  }) async {
    final repository = ref.read(workspaceRepositoryProvider);
    final updated = await repository.updateCapacityMode(
      workspaceId: workspaceId,
      capacityMode: capacityMode,
    );
    final previous = state.asData?.value ?? const <Workspace>[];
    state = AsyncData([
      for (final ws in previous) ws.id == updated.id ? updated : ws,
    ]);
    return updated;
  }

  Future<Workspace> updateRoundingStep({
    required String workspaceId,
    required int roundingStep,
  }) async {
    final repository = ref.read(workspaceRepositoryProvider);
    final updated = await repository.updateRoundingStep(
      workspaceId: workspaceId,
      roundingStep: roundingStep,
    );
    final previous = state.asData?.value ?? const <Workspace>[];
    state = AsyncData([
      for (final ws in previous) ws.id == updated.id ? updated : ws,
    ]);
    return updated;
  }
}

/// Currently active workspace (first workspace in the user's memberships).
final activeWorkspaceProvider = Provider<Workspace?>((ref) {
  final workspaces = ref.watch(myWorkspacesProvider).asData?.value;
  if (workspaces == null || workspaces.isEmpty) return null;
  return workspaces.first;
});
