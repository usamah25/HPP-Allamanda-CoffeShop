import 'package:allamanda_hpp/app.dart';
import 'package:allamanda_hpp/core/units/unit_converter.dart';
import 'package:allamanda_hpp/features/auth/data/auth_repository.dart';
import 'package:allamanda_hpp/features/auth/data/workspace_repository.dart';
import 'package:allamanda_hpp/features/auth/domain/auth_models.dart';
import 'package:allamanda_hpp/features/auth/presentation/auth_providers.dart';
import 'package:allamanda_hpp/features/ingredients/data/ingredient_repository.dart';
import 'package:allamanda_hpp/features/ingredients/domain/ingredient_models.dart';
import 'package:allamanda_hpp/features/ingredients/presentation/ingredient_providers.dart';
import 'package:allamanda_hpp/features/products/data/product_repository.dart';
import 'package:allamanda_hpp/features/products/domain/product_models.dart';
import 'package:allamanda_hpp/features/products/presentation/product_providers.dart';
import 'package:allamanda_hpp/features/readiness/presentation/readiness_providers.dart';
import 'package:allamanda_hpp/features/recipes/data/recipe_repository.dart';
import 'package:allamanda_hpp/features/recipes/domain/recipe_models.dart';
import 'package:allamanda_hpp/features/recipes/presentation/recipe_providers.dart';
import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/stub_readiness_repository.dart';

class _StubAuthRepo implements AuthRepository {
  final _user = const AuthUser(id: 'u-1', email: 'owner@allamanda.id');

  @override
  AuthUser? get currentUser => _user;

  @override
  Stream<AuthUser?> authStateChanges() => const Stream.empty();

  @override
  Future<AuthUser> signInWithPassword({
    required String email,
    required String password,
  }) async =>
      _user;

  @override
  Future<void> signOut() async {}
}

class _StubWorkspaceRepo implements WorkspaceRepository {
  final _ws = Workspace(
    id: 'ws-1',
    name: 'Allamanda Kopi Bintaro',
    role: WorkspaceRole.owner,
    roundingStep: 1,
    capacityMode: CapacityMode.capacity,
    createdAt: DateTime.utc(2026, 11, 29),
  );

  @override
  Future<List<Workspace>> listMyWorkspaces() async => [_ws];

  @override
  Future<Workspace> createWorkspace({required String name}) async => _ws;

  @override
  Future<Workspace> updateCapacityMode({
    required String workspaceId,
    required CapacityMode capacityMode,
  }) async =>
      _ws;

  @override
  Future<Workspace> updateRoundingStep({
    required String workspaceId,
    required int roundingStep,
  }) async =>
      _ws;
}

class _StubIngredientRepo implements IngredientRepository {
  _StubIngredientRepo(this._items);

  final List<Ingredient> _items;

  @override
  Future<List<Ingredient>> listIngredients({
    required String workspaceId,
    bool includeArchived = true,
  }) async =>
      _items;

  @override
  Future<List<IngredientCategory>> listCategories({
    required String workspaceId,
  }) async =>
      const [];

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

class _StubProductRepo implements ProductRepository {
  _StubProductRepo(this._product);

  final Product _product;

  @override
  Future<List<Product>> listProducts({required String workspaceId}) async =>
      [_product];

  @override
  Future<Product> getProduct({required String id}) async => _product;

  @override
  Future<bool> hasCalculationHistory({required String productId}) async => false;

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

class _FakeRecipeRepo implements RecipeRepository {
  _FakeRecipeRepo(this._product, this._ingredients);

  final Product _product;
  final List<Ingredient> _ingredients;
  final Map<String, ({String id, Decimal qtyBase})> _items = {};
  int _seq = 0;

  @override
  Future<RecipeMaterialBreakdown> getMaterialBreakdown({
    required String productId,
  }) async {
    final lines = <RecipeLineCost>[];
    var total = Decimal.zero;

    for (final entry in _items.entries) {
      final ing = _ingredients.firstWhere((i) => i.id == entry.key);
      // Simulates Postgres server response for test fixture only.
      final unitCost = ing.unitCostPerBase;
      final divisor = Decimal.one - ing.wastePct;
      final lineCost = ((entry.value.qtyBase / divisor) *
              unitCost.toRational())
          .toDecimal(scaleOnInfinitePrecision: 12);
      total += lineCost;
      lines.add(
        RecipeLineCost(
          id: entry.value.id,
          ingredientId: ing.id,
          ingredientName: ing.name,
          qtyBase: entry.value.qtyBase,
          baseUnit: ing.baseUnit,
          wastePct: ing.wastePct,
          unitCost: unitCost,
          lineCost: lineCost,
          isEstimate: ing.isEstimate,
          isArchived: ing.isArchived,
        ),
      );
    }

    final perUnit = (total / _product.yieldQty).toDecimal(
      scaleOnInfinitePrecision: 12,
    );
    return RecipeMaterialBreakdown(
      isPreview: true,
      productId: _product.id,
      productName: _product.name,
      yieldQty: _product.yieldQty,
      yieldLabel: _product.yieldLabel,
      items: lines,
      materialTotal: total,
      materialPerUnit: perUnit,
    );
  }

  @override
  Future<void> upsertRecipeItem({
    required String workspaceId,
    required RecipeItemInput input,
    required BaseUnit expectedBaseUnit,
  }) async {
    final payload = SupabaseRecipeRepository.buildUpsertPayload(
      workspaceId: workspaceId,
      input: input,
      expectedBaseUnit: expectedBaseUnit,
    );
    final qtyBase = Decimal.parse(payload['qty_base'] as String);
    final existing = _items[input.ingredientId];
    _items[input.ingredientId] = (
      id: existing?.id ?? 'ri-${++_seq}',
      qtyBase: qtyBase,
    );
  }

  @override
  Future<void> deleteRecipeItem({required String recipeItemId}) async {
    _items.removeWhere((_, v) => v.id == recipeItemId);
  }
}

void main() {
  testWidgets(
    'RecipeEditorScreen shows empty warning -> adds ingredient -> displays server Pratinjau cost -> deletes with confirmation',
    (tester) async {
      final product = Product(
        id: 'prod-1',
        workspaceId: 'ws-1',
        name: 'Es Kopi Gula Aren',
        isActive: true,
        yieldQty: Decimal.one,
        yieldLabel: 'gelas',
        createdAt: DateTime.utc(2026, 11, 29),
      );
      final kopi = Ingredient(
        id: 'ing-kopi',
        workspaceId: 'ws-1',
        name: 'Kopi',
        baseUnit: BaseUnit.g,
        purchasePrice: Decimal.parse('300000'),
        purchaseQtyBase: Decimal.parse('1000'),
        wastePct: Decimal.zero,
        isArchived: false,
        isEstimate: true,
        sourceNote: 'Perkiraan awal',
        createdAt: DateTime.utc(2026, 11, 29),
      );
      final recipeRepo = _FakeRecipeRepo(product, [kopi]);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authRepositoryProvider.overrideWithValue(_StubAuthRepo()),
            workspaceRepositoryProvider.overrideWithValue(_StubWorkspaceRepo()),
            readinessRepositoryProvider
                .overrideWithValue(StubReadinessRepository()),
            ingredientRepositoryProvider
                .overrideWithValue(_StubIngredientRepo([kopi])),
            productRepositoryProvider
                .overrideWithValue(_StubProductRepo(product)),
            recipeRepositoryProvider.overrideWithValue(recipeRepo),
          ],
          child: const AllamandaApp(useGoogleFonts: false),
        ),
      );
      await tester.pumpAndSettle();

      // Open Tab Resep -> ProductDetail -> Kelola Resep
      await tester.tap(find.byKey(const Key('nav_tab_resep')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Es Kopi Gula Aren'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('product_manage_recipe_button')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('recipe_preview_badge')), findsOneWidget);
      expect(find.text('Resep masih kosong'), findsOneWidget);

      // Add 18 g Kopi -> Rp5.400 preview from server
      await tester.tap(find.byKey(const Key('recipe_add_ingredient_button')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('recipe_qty_field')), '18');
      await tester.tap(find.byKey(const Key('recipe_save_button')));
      await tester.pumpAndSettle();

      expect(find.text('Rp5.400'), findsWidgets);
      expect(find.text('Kopi'), findsOneWidget);

      // Delete ingredient with confirmation
      await tester.ensureVisible(
        find.byKey(const Key('recipe_delete_ing-kopi')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('recipe_delete_ing-kopi')));
      await tester.pumpAndSettle();
      expect(find.text('Hapus bahan dari resep?'), findsOneWidget);
      await tester.tap(find.byKey(const Key('recipe_delete_confirm_button')));
      await tester.pumpAndSettle();

      expect(find.text('Resep masih kosong'), findsOneWidget);
    },
  );
}
