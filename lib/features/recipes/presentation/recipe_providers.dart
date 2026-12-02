import 'package:allamanda_hpp/core/errors/app_failure.dart';
import 'package:allamanda_hpp/core/supabase/supabase_provider.dart';
import 'package:allamanda_hpp/core/units/unit_converter.dart';
import 'package:allamanda_hpp/features/auth/presentation/auth_providers.dart';
import 'package:allamanda_hpp/features/ingredients/presentation/ingredient_providers.dart';
import 'package:allamanda_hpp/features/readiness/presentation/readiness_providers.dart';
import 'package:allamanda_hpp/features/recipes/data/recipe_repository.dart';
import 'package:allamanda_hpp/features/recipes/domain/recipe_models.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final recipeRepositoryProvider = Provider<RecipeRepository>((ref) {
  final client = ref.watch(supabaseClientProvider);
  return SupabaseRecipeRepository(client);
});

final recipeBreakdownProvider =
    FutureProvider.family<RecipeMaterialBreakdown, String>((ref, productId) {
  final repo = ref.watch(recipeRepositoryProvider);
  return repo.getMaterialBreakdown(productId: productId);
});

final recipeMutationsProvider = Provider<RecipeMutations>((ref) {
  return RecipeMutations(ref);
});

class RecipeMutations {
  const RecipeMutations(this._ref);

  final Ref _ref;

  Future<void> upsertItem({
    required RecipeItemInput input,
    required BaseUnit expectedBaseUnit,
  }) async {
    final workspace = _ref.read(activeWorkspaceProvider);
    if (workspace == null) {
      throw const AuthFailure(message: 'Workspace aktif tidak ditemukan.');
    }
    final repo = _ref.read(recipeRepositoryProvider);
    await repo.upsertRecipeItem(
      workspaceId: workspace.id,
      input: input,
      expectedBaseUnit: expectedBaseUnit,
    );
    _ref.invalidate(recipeBreakdownProvider(input.productId));
    _ref.invalidate(ingredientUsedInRecipesProvider(input.ingredientId));
    _ref.invalidate(dataReadinessProvider);
  }

  Future<void> deleteItem({
    required String productId,
    required String ingredientId,
    required String recipeItemId,
  }) async {
    final repo = _ref.read(recipeRepositoryProvider);
    await repo.deleteRecipeItem(recipeItemId: recipeItemId);
    _ref.invalidate(recipeBreakdownProvider(productId));
    _ref.invalidate(ingredientUsedInRecipesProvider(ingredientId));
    _ref.invalidate(dataReadinessProvider);
  }
}
