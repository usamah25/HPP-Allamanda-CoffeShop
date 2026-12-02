import 'package:allamanda_hpp/core/errors/app_failure.dart';
import 'package:allamanda_hpp/core/supabase/supabase_provider.dart';
import 'package:allamanda_hpp/features/activities/data/activity_repository.dart';
import 'package:allamanda_hpp/features/activities/domain/activity_models.dart';
import 'package:allamanda_hpp/features/auth/presentation/auth_providers.dart';
import 'package:allamanda_hpp/features/readiness/presentation/readiness_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final activityRepositoryProvider = Provider<ActivityRepository>((ref) {
  final client = ref.watch(supabaseClientProvider);
  return SupabaseActivityRepository(client);
});

final activitiesProvider =
    AsyncNotifierProvider<ActivitiesController, List<Activity>>(
  ActivitiesController.new,
);

class ActivitiesController extends AsyncNotifier<List<Activity>> {
  @override
  Future<List<Activity>> build() async {
    final workspace = ref.watch(activeWorkspaceProvider);
    if (workspace == null) return const [];
    final repo = ref.watch(activityRepositoryProvider);
    return repo.listActivities(workspaceId: workspace.id);
  }

  Future<void> reload() async {
    final workspace = ref.read(activeWorkspaceProvider);
    if (workspace == null) return;
    state = const AsyncLoading();
    final repo = ref.read(activityRepositoryProvider);
    state = await AsyncValue.guard(
      () => repo.listActivities(workspaceId: workspace.id),
    );
  }

  Future<Activity> create(ActivityInput input) async {
    final workspace = ref.read(activeWorkspaceProvider);
    if (workspace == null) {
      throw const AuthFailure(message: 'Workspace aktif tidak ditemukan.');
    }
    final repo = ref.read(activityRepositoryProvider);
    final created = await repo.createActivity(
      workspaceId: workspace.id,
      input: input,
    );
    await reload();
    ref.invalidate(dataReadinessProvider);
    return created;
  }

  Future<Activity> updateItem(String id, ActivityInput input) async {
    final repo = ref.read(activityRepositoryProvider);
    final updated = await repo.updateActivity(id: id, input: input);
    await reload();
    ref.invalidate(dataReadinessProvider);
    return updated;
  }

  Future<ActivityDependencyCounts> getDependencies(String activityId) {
    final repo = ref.read(activityRepositoryProvider);
    return repo.getDependencies(activityId: activityId);
  }

  Future<void> deleteSafe(String id) async {
    final repo = ref.read(activityRepositoryProvider);
    await repo.deleteActivity(id: id);
    await reload();
    ref.invalidate(dataReadinessProvider);
  }
}
