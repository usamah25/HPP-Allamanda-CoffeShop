import 'package:allamanda_hpp/core/errors/app_failure.dart';
import 'package:allamanda_hpp/core/period/period_provider.dart';
import 'package:allamanda_hpp/core/supabase/supabase_provider.dart';
import 'package:allamanda_hpp/features/abc_inputs/data/abc_input_repository.dart';
import 'package:allamanda_hpp/features/abc_inputs/domain/abc_input_models.dart';
import 'package:allamanda_hpp/features/auth/presentation/auth_providers.dart';
import 'package:allamanda_hpp/features/readiness/presentation/readiness_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final abcInputRepositoryProvider = Provider<AbcInputRepository>((ref) {
  final client = ref.watch(supabaseClientProvider);
  return SupabaseAbcInputRepository(client);
});

/// Monthly capacities keyed by `activityId` for the active workspace & selected period.
final activityCapacitiesProvider = AsyncNotifierProvider<
    ActivityCapacitiesController, Map<String, ActivityCapacityEntry>>(
  ActivityCapacitiesController.new,
);

class ActivityCapacitiesController
    extends AsyncNotifier<Map<String, ActivityCapacityEntry>> {
  @override
  Future<Map<String, ActivityCapacityEntry>> build() async {
    final workspace = ref.watch(activeWorkspaceProvider);
    final period = ref.watch(selectedPeriodProvider);
    if (workspace == null) return const {};
    final repo = ref.watch(abcInputRepositoryProvider);
    final items = await repo.listCapacities(
      workspaceId: workspace.id,
      period: period,
    );
    return {for (final item in items) item.activityId: item};
  }

  Future<void> reload() async {
    final workspace = ref.read(activeWorkspaceProvider);
    final period = ref.read(selectedPeriodProvider);
    if (workspace == null) return;
    state = const AsyncLoading();
    final repo = ref.read(abcInputRepositoryProvider);
    state = await AsyncValue.guard(() async {
      final items = await repo.listCapacities(
        workspaceId: workspace.id,
        period: period,
      );
      return {for (final item in items) item.activityId: item};
    });
  }

  Future<ActivityCapacityEntry> upsert(ActivityCapacityInput input) async {
    final workspace = ref.read(activeWorkspaceProvider);
    final period = ref.read(selectedPeriodProvider);
    if (workspace == null) {
      throw const AuthFailure(message: 'Workspace aktif tidak ditemukan.');
    }
    final repo = ref.read(abcInputRepositoryProvider);
    final saved = await repo.upsertCapacity(
      workspaceId: workspace.id,
      period: period,
      input: input,
    );
    final current = Map<String, ActivityCapacityEntry>.of(
      state.asData?.value ?? const {},
    );
    current[saved.activityId] = saved;
    state = AsyncData(Map.unmodifiable(current));
    ref.invalidate(dataReadinessProvider);
    return saved;
  }
}

/// Product activity usage entries keyed by `activityId` for one [productId].
final productUsagesProvider = FutureProvider.family<
    Map<String, ProductActivityUsageEntry>, String>((ref, productId) async {
  final repo = ref.watch(abcInputRepositoryProvider);
  final items = await repo.listUsagesForProduct(productId: productId);
  return {for (final item in items) item.activityId: item};
});

/// Mutation helper for product activity usages (keeps `dataReadinessProvider` in sync).
final productUsageActionsProvider = Provider<ProductUsageActions>((ref) {
  return ProductUsageActions(ref);
});

class ProductUsageActions {
  const ProductUsageActions(this._ref);

  final Ref _ref;

  Future<ProductActivityUsageEntry> upsert(
    ProductActivityUsageInput input,
  ) async {
    final workspace = _ref.read(activeWorkspaceProvider);
    if (workspace == null) {
      throw const AuthFailure(message: 'Workspace aktif tidak ditemukan.');
    }
    final repo = _ref.read(abcInputRepositoryProvider);
    final saved = await repo.upsertUsage(
      workspaceId: workspace.id,
      input: input,
    );
    _ref.invalidate(productUsagesProvider(input.productId));
    _ref.invalidate(dataReadinessProvider);
    return saved;
  }
}

/// Monthly production volumes keyed by `productId` for the active workspace & selected period.
final productionVolumesProvider = AsyncNotifierProvider<
    ProductionVolumesController, Map<String, ProductionVolumeEntry>>(
  ProductionVolumesController.new,
);

class ProductionVolumesController
    extends AsyncNotifier<Map<String, ProductionVolumeEntry>> {
  @override
  Future<Map<String, ProductionVolumeEntry>> build() async {
    final workspace = ref.watch(activeWorkspaceProvider);
    final period = ref.watch(selectedPeriodProvider);
    if (workspace == null) return const {};
    final repo = ref.watch(abcInputRepositoryProvider);
    final items = await repo.listVolumes(
      workspaceId: workspace.id,
      period: period,
    );
    return {for (final item in items) item.productId: item};
  }

  Future<void> reload() async {
    final workspace = ref.read(activeWorkspaceProvider);
    final period = ref.read(selectedPeriodProvider);
    if (workspace == null) return;
    state = const AsyncLoading();
    final repo = ref.read(abcInputRepositoryProvider);
    state = await AsyncValue.guard(() async {
      final items = await repo.listVolumes(
        workspaceId: workspace.id,
        period: period,
      );
      return {for (final item in items) item.productId: item};
    });
  }

  Future<ProductionVolumeEntry> upsert(ProductionVolumeInput input) async {
    final workspace = ref.read(activeWorkspaceProvider);
    final period = ref.read(selectedPeriodProvider);
    if (workspace == null) {
      throw const AuthFailure(message: 'Workspace aktif tidak ditemukan.');
    }
    final repo = ref.read(abcInputRepositoryProvider);
    final saved = await repo.upsertVolume(
      workspaceId: workspace.id,
      period: period,
      input: input,
    );
    final current = Map<String, ProductionVolumeEntry>.of(
      state.asData?.value ?? const {},
    );
    current[saved.productId] = saved;
    state = AsyncData(Map.unmodifiable(current));
    ref.invalidate(dataReadinessProvider);
    return saved;
  }
}
