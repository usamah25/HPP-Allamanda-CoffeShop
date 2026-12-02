import 'package:allamanda_hpp/core/errors/app_failure.dart';
import 'package:allamanda_hpp/core/period/period_provider.dart';
import 'package:allamanda_hpp/core/supabase/supabase_provider.dart';
import 'package:allamanda_hpp/features/auth/presentation/auth_providers.dart';
import 'package:allamanda_hpp/features/costs/data/cost_repository.dart';
import 'package:allamanda_hpp/features/costs/domain/cost_models.dart';
import 'package:allamanda_hpp/features/readiness/presentation/readiness_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final costRepositoryProvider = Provider<CostRepository>((ref) {
  final client = ref.watch(supabaseClientProvider);
  return SupabaseCostRepository(client);
});

final resourceCostsProvider =
    AsyncNotifierProvider<ResourceCostsController, List<ResourceCost>>(
  ResourceCostsController.new,
);

class ResourceCostsController extends AsyncNotifier<List<ResourceCost>> {
  @override
  Future<List<ResourceCost>> build() async {
    final workspace = ref.watch(activeWorkspaceProvider);
    final period = ref.watch(selectedPeriodProvider);
    if (workspace == null) return const [];
    final repo = ref.watch(costRepositoryProvider);
    return repo.listResourceCosts(workspaceId: workspace.id, period: period);
  }

  Future<void> reload() async {
    final workspace = ref.read(activeWorkspaceProvider);
    final period = ref.read(selectedPeriodProvider);
    if (workspace == null) return;
    state = const AsyncLoading();
    final repo = ref.read(costRepositoryProvider);
    state = await AsyncValue.guard(
      () => repo.listResourceCosts(workspaceId: workspace.id, period: period),
    );
  }

  Future<ResourceCost> create(ResourceCostInput input) async {
    final workspace = ref.read(activeWorkspaceProvider);
    final period = ref.read(selectedPeriodProvider);
    if (workspace == null) {
      throw const AuthFailure(message: 'Workspace aktif tidak ditemukan.');
    }
    final repo = ref.read(costRepositoryProvider);
    final created = await repo.createResourceCost(
      workspaceId: workspace.id,
      period: period,
      input: input,
    );
    await reload();
    ref.invalidate(dataReadinessProvider);
    return created;
  }

  Future<ResourceCost> updateItem(String id, ResourceCostInput input) async {
    final repo = ref.read(costRepositoryProvider);
    final updated = await repo.updateResourceCost(id: id, input: input);
    await reload();
    ref.invalidate(resourceCostDetailProvider(id));
    ref.invalidate(dataReadinessProvider);
    return updated;
  }

  Future<void> deleteItem(String id) async {
    final repo = ref.read(costRepositoryProvider);
    await repo.deleteResourceCost(id: id);
    await reload();
    ref.invalidate(dataReadinessProvider);
  }

  Future<void> saveAllocations({
    required String resourceCostId,
    required List<AllocationDraftItem> items,
  }) async {
    final repo = ref.read(costRepositoryProvider);
    await repo.saveAllocations(
      resourceCostId: resourceCostId,
      items: items,
    );
    await reload();
    ref.invalidate(resourceCostDetailProvider(resourceCostId));
    ref.invalidate(dataReadinessProvider);
  }
}

final resourceCostDetailProvider =
    FutureProvider.family<ResourceCost, String>((ref, id) {
  final repo = ref.watch(costRepositoryProvider);
  return repo.getResourceCost(id: id);
});
