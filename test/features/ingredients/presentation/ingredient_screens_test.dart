import 'dart:async';

import 'package:allamanda_hpp/app.dart';
import 'package:allamanda_hpp/features/auth/data/auth_repository.dart';
import 'package:allamanda_hpp/features/auth/data/workspace_repository.dart';
import 'package:allamanda_hpp/features/auth/domain/auth_models.dart';
import 'package:allamanda_hpp/features/auth/presentation/auth_providers.dart';
import 'package:allamanda_hpp/features/ingredients/data/ingredient_repository.dart';
import 'package:allamanda_hpp/features/ingredients/domain/ingredient_models.dart';
import 'package:allamanda_hpp/features/ingredients/presentation/ingredient_providers.dart';
import 'package:allamanda_hpp/features/readiness/presentation/readiness_providers.dart';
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
    createdAt: DateTime.utc(2026, 11, 1),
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

class _FakeIngredientRepository implements IngredientRepository {
  _FakeIngredientRepository({
    List<IngredientCategory>? categories,
    List<Ingredient>? ingredients,
    Map<String, List<IngredientPriceEntry>>? priceHistory,
    Set<String>? usedInRecipes,
  })  : _categories = List.of(categories ?? const []),
        _ingredients = List.of(ingredients ?? const []),
        _priceHistory = Map.of(priceHistory ?? const {}),
        _usedInRecipes = Set.of(usedInRecipes ?? const {});

  final List<IngredientCategory> _categories;
  final List<Ingredient> _ingredients;
  final Map<String, List<IngredientPriceEntry>> _priceHistory;
  final Set<String> _usedInRecipes;
  int _seq = 1;

  @override
  Future<List<IngredientCategory>> listCategories({
    required String workspaceId,
  }) async =>
      List.unmodifiable(_categories);

  @override
  Future<IngredientCategory> createCategory({
    required String workspaceId,
    required String name,
  }) async {
    final created = IngredientCategory(
      id: 'cat-${_seq++}',
      workspaceId: workspaceId,
      name: name.trim(),
    );
    _categories.add(created);
    return created;
  }

  @override
  Future<IngredientCategory> updateCategory({
    required String id,
    required String name,
  }) async {
    final idx = _categories.indexWhere((c) => c.id == id);
    final updated = IngredientCategory(
      id: id,
      workspaceId: _categories[idx].workspaceId,
      name: name.trim(),
    );
    _categories[idx] = updated;
    return updated;
  }

  @override
  Future<void> deleteCategory({required String id}) async {
    _categories.removeWhere((c) => c.id == id);
  }

  @override
  Future<List<Ingredient>> listIngredients({
    required String workspaceId,
    bool includeArchived = true,
  }) async =>
      List.unmodifiable(_ingredients);

  @override
  Future<Ingredient> getIngredient({required String id}) async =>
      _ingredients.firstWhere((i) => i.id == id);

  @override
  Future<Ingredient> createIngredient({
    required String workspaceId,
    required IngredientInput input,
  }) async {
    final conv = input.conversion;
    final id = 'ing-${_seq++}';
    final created = Ingredient(
      id: id,
      workspaceId: workspaceId,
      categoryId: input.categoryId,
      categoryName: _categories
          .where((c) => c.id == input.categoryId)
          .map((c) => c.name)
          .firstOrNull,
      name: input.name.trim(),
      baseUnit: conv.baseUnit,
      purchasePrice: input.purchasePrice,
      purchaseQtyBase: conv.quantityBase,
      purchaseQtyInput: input.purchaseQtyInput,
      purchaseUnitInput: input.purchaseUnit.symbol,
      purchasedAt: input.purchasedAt,
      wastePct: input.wastePct,
      isArchived: false,
      isEstimate: input.isEstimate,
      sourceNote: input.sourceNote?.trim(),
      createdAt: DateTime.utc(2026, 11, 29),
    );
    _ingredients.add(created);
    _priceHistory[id] = [
      IngredientPriceEntry(
        id: 'ph-${_seq++}',
        workspaceId: workspaceId,
        ingredientId: id,
        purchasePrice: created.purchasePrice,
        purchaseQtyBase: created.purchaseQtyBase,
        purchasedAt: created.purchasedAt ?? DateTime.utc(2026, 11, 29),
        isEstimate: created.isEstimate,
        sourceNote: created.sourceNote,
        createdAt: created.createdAt,
      ),
    ];
    return created;
  }

  @override
  Future<Ingredient> updateIngredient({
    required String id,
    required IngredientInput input,
  }) async {
    final idx = _ingredients.indexWhere((i) => i.id == id);
    final old = _ingredients[idx];
    final conv = input.conversion;
    final updated = Ingredient(
      id: id,
      workspaceId: old.workspaceId,
      categoryId: input.categoryId,
      categoryName: old.categoryName,
      name: input.name.trim(),
      baseUnit: conv.baseUnit,
      purchasePrice: input.purchasePrice,
      purchaseQtyBase: conv.quantityBase,
      purchaseQtyInput: input.purchaseQtyInput,
      purchaseUnitInput: input.purchaseUnit.symbol,
      purchasedAt: input.purchasedAt,
      wastePct: input.wastePct,
      isArchived: old.isArchived,
      isEstimate: input.isEstimate,
      sourceNote: input.sourceNote?.trim(),
      createdAt: old.createdAt,
    );
    _ingredients[idx] = updated;
    return updated;
  }

  @override
  Future<Ingredient> setArchived({
    required String id,
    required bool isArchived,
  }) async {
    final idx = _ingredients.indexWhere((i) => i.id == id);
    final old = _ingredients[idx];
    final updated = Ingredient(
      id: old.id,
      workspaceId: old.workspaceId,
      categoryId: old.categoryId,
      categoryName: old.categoryName,
      name: old.name,
      baseUnit: old.baseUnit,
      purchasePrice: old.purchasePrice,
      purchaseQtyBase: old.purchaseQtyBase,
      purchaseQtyInput: old.purchaseQtyInput,
      purchaseUnitInput: old.purchaseUnitInput,
      purchasedAt: old.purchasedAt,
      wastePct: old.wastePct,
      isArchived: isArchived,
      isEstimate: old.isEstimate,
      sourceNote: old.sourceNote,
      createdAt: old.createdAt,
    );
    _ingredients[idx] = updated;
    return updated;
  }

  @override
  Future<void> deleteIngredient({required String id}) async {
    _ingredients.removeWhere((i) => i.id == id);
  }

  @override
  Future<bool> isUsedInRecipes({required String ingredientId}) async =>
      _usedInRecipes.contains(ingredientId);

  @override
  Future<List<IngredientPriceEntry>> listPriceHistory({
    required String ingredientId,
  }) async =>
      List.unmodifiable(_priceHistory[ingredientId] ?? const []);
}

void main() {
  Widget buildApp(_FakeIngredientRepository repo) {
    return ProviderScope(
      overrides: [
        authRepositoryProvider.overrideWithValue(_StubAuthRepo()),
        workspaceRepositoryProvider.overrideWithValue(_StubWorkspaceRepo()),
        readinessRepositoryProvider.overrideWithValue(StubReadinessRepository()),
        ingredientRepositoryProvider.overrideWithValue(repo),
      ],
      child: const AllamandaApp(useGoogleFonts: false),
    );
  }

  group('Ingredients & Price History UI (US-301, US-302)', () {
    testWidgets(
      'empty state -> add ingredient with live Rp300/g preview & Actual proof validation -> view price history',
      (tester) async {
        final repo = _FakeIngredientRepository();
        await tester.pumpWidget(buildApp(repo));
        await tester.pumpAndSettle();

        // Navigate to Tab Bahan
        await tester.tap(find.byKey(const Key('nav_tab_bahan')));
        await tester.pumpAndSettle();
        expect(find.text('Belum ada bahan baku'), findsOneWidget);

        // Open Add Ingredient form
        await tester.tap(find.byKey(const Key('ingredients_add_button')));
        await tester.pumpAndSettle();

        await tester.enterText(
          find.byKey(const Key('ingredient_name_field')),
          'Kopi Arabika',
        );
        await tester.enterText(
          find.byKey(const Key('ingredient_price_field')),
          '300000',
        );
        await tester.enterText(
          find.byKey(const Key('ingredient_qty_field')),
          '1',
        );
        await tester.pumpAndSettle();

        // Default unit is kg -> 1 kg = 1.000 g -> Rp300.000 ÷ 1.000 g = Rp300 / g
        expect(
          find.text('Rp300.000 ÷ 1.000 g = Rp300 / g'),
          findsOneWidget,
        );

        // Expand optional accuracy panel, then switch to Aktual without source_note -> form must reject
        final formScrollable = find.byType(Scrollable).last;
        await tester.scrollUntilVisible(
          find.byKey(const Key('ingredient_more_options_tile')),
          200,
          scrollable: formScrollable,
        );
        await tester.tap(find.byKey(const Key('ingredient_more_options_tile')));
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(
          find.byKey(const Key('ingredient_status_actual')),
          200,
          scrollable: formScrollable,
        );
        await tester.tap(find.byKey(const Key('ingredient_status_actual')));
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(
          find.byKey(const Key('ingredient_submit_button')),
          200,
          scrollable: formScrollable,
        );
        await tester.tap(find.byKey(const Key('ingredient_submit_button')));
        await tester.pumpAndSettle();
        expect(
          find.text('Data Aktual wajib menyertakan catatan bukti/sumber'),
          findsOneWidget,
        );

        // Supply proof note -> save succeeds
        await tester.enterText(
          find.byKey(const Key('ingredient_source_note_field')),
          'Nota Kopi Jaya 29/11',
        );
        await tester.scrollUntilVisible(
          find.byKey(const Key('ingredient_submit_button')),
          200,
          scrollable: formScrollable,
        );
        await tester.tap(find.byKey(const Key('ingredient_submit_button')));
        await tester.pumpAndSettle();

        // Back on list: ingredient appears with Rp300 / g and Aktual badge
        expect(find.text('Kopi Arabika'), findsOneWidget);
        expect(find.text('Rp300 / g'), findsOneWidget);
        expect(find.text('Aktual'), findsOneWidget);

        // Open detail screen -> price history is shown and permanent delete is hidden
        await tester.tap(find.text('Kopi Arabika'));
        await tester.pumpAndSettle();
        expect(find.text('Detail Bahan'), findsOneWidget);

        final detailScrollable = find.byType(Scrollable).last;
        await tester.scrollUntilVisible(
          find.byKey(const Key('ingredient_archive_button')),
          200,
          scrollable: detailScrollable,
        );
        expect(find.byKey(const Key('ingredient_archive_button')), findsOneWidget);
        expect(find.byKey(const Key('ingredient_delete_button')), findsNothing);

        await tester.scrollUntilVisible(
          find.text('Bukti: Nota Kopi Jaya 29/11'),
          200,
          scrollable: detailScrollable,
        );
        expect(find.text('Bukti: Nota Kopi Jaya 29/11'), findsOneWidget);
      },
    );

    testWidgets('manages ingredient categories (add category)', (tester) async {
      final repo = _FakeIngredientRepository();
      await tester.pumpWidget(buildApp(repo));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('nav_tab_bahan')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('ingredients_categories_button')));
      await tester.pumpAndSettle();
      expect(find.text('Belum ada kategori bahan'), findsOneWidget);

      await tester.tap(find.byKey(const Key('category_add_button')));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('category_name_field')),
        'Biji Kopi',
      );
      await tester.tap(find.byKey(const Key('category_save_button')));
      await tester.pumpAndSettle();

      expect(find.text('Biji Kopi'), findsOneWidget);
    });
  });
}
