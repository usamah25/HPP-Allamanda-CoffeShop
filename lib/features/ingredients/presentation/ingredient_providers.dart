import 'package:allamanda_hpp/core/errors/app_failure.dart';
import 'package:allamanda_hpp/core/supabase/supabase_provider.dart';
import 'package:allamanda_hpp/features/auth/presentation/auth_providers.dart';
import 'package:allamanda_hpp/features/ingredients/data/ingredient_repository.dart';
import 'package:allamanda_hpp/features/ingredients/domain/ingredient_models.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final ingredientRepositoryProvider = Provider<IngredientRepository>((ref) {
  final client = ref.watch(supabaseClientProvider);
  return SupabaseIngredientRepository(client);
});

final ingredientCategoriesProvider =
    AsyncNotifierProvider<IngredientCategoriesController, List<IngredientCategory>>(
  IngredientCategoriesController.new,
);

class IngredientCategoriesController
    extends AsyncNotifier<List<IngredientCategory>> {
  @override
  Future<List<IngredientCategory>> build() async {
    final workspace = ref.watch(activeWorkspaceProvider);
    if (workspace == null) return const [];
    final repo = ref.watch(ingredientRepositoryProvider);
    return repo.listCategories(workspaceId: workspace.id);
  }

  Future<void> reload() async {
    final workspace = ref.read(activeWorkspaceProvider);
    if (workspace == null) return;
    state = const AsyncLoading();
    final repo = ref.read(ingredientRepositoryProvider);
    state = await AsyncValue.guard(
      () => repo.listCategories(workspaceId: workspace.id),
    );
  }

  Future<IngredientCategory> create(String name) async {
    final workspace = ref.read(activeWorkspaceProvider);
    if (workspace == null) {
      throw const AuthFailure(message: 'Workspace aktif tidak ditemukan.');
    }
    final repo = ref.read(ingredientRepositoryProvider);
    final created = await repo.createCategory(
      workspaceId: workspace.id,
      name: name,
    );
    await reload();
    return created;
  }

  Future<IngredientCategory> rename(String id, String name) async {
    final repo = ref.read(ingredientRepositoryProvider);
    final updated = await repo.updateCategory(id: id, name: name);
    await reload();
    ref.invalidate(ingredientsProvider);
    return updated;
  }

  Future<void> remove(String id) async {
    final repo = ref.read(ingredientRepositoryProvider);
    await repo.deleteCategory(id: id);
    await reload();
    ref.invalidate(ingredientsProvider);
  }
}

final ingredientsProvider =
    AsyncNotifierProvider<IngredientsController, List<Ingredient>>(
  IngredientsController.new,
);

class IngredientsController extends AsyncNotifier<List<Ingredient>> {
  @override
  Future<List<Ingredient>> build() async {
    final workspace = ref.watch(activeWorkspaceProvider);
    if (workspace == null) return const [];
    final repo = ref.watch(ingredientRepositoryProvider);
    return repo.listIngredients(workspaceId: workspace.id, includeArchived: true);
  }

  Future<void> reload() async {
    final workspace = ref.read(activeWorkspaceProvider);
    if (workspace == null) return;
    state = const AsyncLoading();
    final repo = ref.read(ingredientRepositoryProvider);
    state = await AsyncValue.guard(
      () => repo.listIngredients(workspaceId: workspace.id, includeArchived: true),
    );
  }

  Future<Ingredient> create(IngredientInput input) async {
    final workspace = ref.read(activeWorkspaceProvider);
    if (workspace == null) {
      throw const AuthFailure(message: 'Workspace aktif tidak ditemukan.');
    }
    final repo = ref.read(ingredientRepositoryProvider);
    final created = await repo.createIngredient(
      workspaceId: workspace.id,
      input: input,
    );
    await reload();
    return created;
  }

  Future<Ingredient> updateItem(String id, IngredientInput input) async {
    final repo = ref.read(ingredientRepositoryProvider);
    final updated = await repo.updateIngredient(id: id, input: input);
    await reload();
    ref.invalidate(ingredientDetailProvider(id));
    ref.invalidate(ingredientPriceHistoryProvider(id));
    return updated;
  }

  Future<Ingredient> setArchived(String id, {required bool isArchived}) async {
    final repo = ref.read(ingredientRepositoryProvider);
    final updated = await repo.setArchived(id: id, isArchived: isArchived);
    await reload();
    ref.invalidate(ingredientDetailProvider(id));
    return updated;
  }

  Future<void> deletePermanent(String id) async {
    final repo = ref.read(ingredientRepositoryProvider);
    await repo.deleteIngredient(id: id);
    await reload();
  }
}

final ingredientDetailProvider =
    FutureProvider.family<Ingredient, String>((ref, id) async {
  final repo = ref.watch(ingredientRepositoryProvider);
  return repo.getIngredient(id: id);
});

final ingredientPriceHistoryProvider =
    FutureProvider.family<List<IngredientPriceEntry>, String>((ref, id) async {
  final repo = ref.watch(ingredientRepositoryProvider);
  return repo.listPriceHistory(ingredientId: id);
});

final ingredientUsedInRecipesProvider =
    FutureProvider.family<bool, String>((ref, id) async {
  final repo = ref.watch(ingredientRepositoryProvider);
  return repo.isUsedInRecipes(ingredientId: id);
});
