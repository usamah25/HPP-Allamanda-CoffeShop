import 'package:allamanda_hpp/core/errors/app_failure.dart';
import 'package:allamanda_hpp/core/period/period_provider.dart';
import 'package:allamanda_hpp/core/supabase/supabase_provider.dart';
import 'package:allamanda_hpp/features/abc_inputs/presentation/abc_input_providers.dart';
import 'package:allamanda_hpp/features/activities/presentation/activity_providers.dart';
import 'package:allamanda_hpp/features/auth/domain/auth_models.dart';
import 'package:allamanda_hpp/features/auth/presentation/auth_providers.dart';
import 'package:allamanda_hpp/features/costs/presentation/cost_providers.dart';
import 'package:allamanda_hpp/features/ingredients/presentation/ingredient_providers.dart';
import 'package:allamanda_hpp/features/products/presentation/product_providers.dart';
import 'package:allamanda_hpp/features/readiness/data/readiness_repository.dart';
import 'package:allamanda_hpp/features/readiness/domain/readiness_models.dart';
import 'package:allamanda_hpp/features/reconciliation/presentation/reconciliation_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final readinessRepositoryProvider = Provider<ReadinessRepository>((ref) {
  final client = ref.watch(supabaseClientProvider);
  return SupabaseReadinessRepository(client);
});

final dataReadinessProvider =
    AsyncNotifierProvider<DataReadinessController, DataReadiness>(
  DataReadinessController.new,
);

class DataReadinessController extends AsyncNotifier<DataReadiness> {
  @override
  Future<DataReadiness> build() async {
    final workspace = ref.watch(activeWorkspaceProvider);
    final period = ref.watch(selectedPeriodProvider);
    if (workspace == null) {
      throw const AuthFailure(message: 'Workspace aktif tidak ditemukan.');
    }
    final repo = ref.watch(readinessRepositoryProvider);
    return repo.getDataReadiness(
      workspaceId: workspace.id,
      period: period,
    );
  }

  Future<void> reload() async {
    final workspace = ref.read(activeWorkspaceProvider);
    final period = ref.read(selectedPeriodProvider);
    if (workspace == null) return;
    state = const AsyncLoading();
    final repo = ref.read(readinessRepositoryProvider);
    state = await AsyncValue.guard(
      () => repo.getDataReadiness(
        workspaceId: workspace.id,
        period: period,
      ),
    );
  }

  Future<void> seedDemoData() async {
    final workspace = ref.read(activeWorkspaceProvider);
    final period = ref.read(selectedPeriodProvider);
    if (workspace == null) {
      throw const AuthFailure(message: 'Workspace aktif tidak ditemukan.');
    }
    final repo = ref.read(readinessRepositoryProvider);
    await repo.seedDemoData(workspaceId: workspace.id, period: period);

    // Refresh readiness and all catalog/ABC providers after demo seed loads.
    ref.invalidate(ingredientsProvider);
    ref.invalidate(ingredientCategoriesProvider);
    ref.invalidate(productsProvider);
    ref.invalidate(activitiesProvider);
    ref.invalidate(resourceCostsProvider);
    ref.invalidate(activityCapacitiesProvider);
    ref.invalidate(productUsagesProvider);
    ref.invalidate(productionVolumesProvider);
    ref.invalidate(periodReconciliationProvider);
    await reload();
  }

  Future<void> changeCapacityMode(CapacityMode nextMode) async {
    final workspace = ref.read(activeWorkspaceProvider);
    if (workspace == null) {
      throw const AuthFailure(message: 'Workspace aktif tidak ditemukan.');
    }
    await ref.read(myWorkspacesProvider.notifier).updateCapacityMode(
          workspaceId: workspace.id,
          capacityMode: nextMode,
        );
    await reload();
  }
}
