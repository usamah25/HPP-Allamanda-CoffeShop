import 'dart:async';

import 'package:allamanda_hpp/app.dart';
import 'package:allamanda_hpp/core/errors/app_failure.dart';
import 'package:allamanda_hpp/features/abc_inputs/data/abc_input_repository.dart';
import 'package:allamanda_hpp/features/abc_inputs/domain/abc_input_models.dart';
import 'package:allamanda_hpp/features/abc_inputs/presentation/abc_input_providers.dart';
import 'package:allamanda_hpp/features/activities/data/activity_repository.dart';
import 'package:allamanda_hpp/features/activities/domain/activity_models.dart';
import 'package:allamanda_hpp/features/activities/presentation/activity_providers.dart';
import 'package:allamanda_hpp/features/auth/data/auth_repository.dart';
import 'package:allamanda_hpp/features/auth/data/workspace_repository.dart';
import 'package:allamanda_hpp/features/auth/domain/auth_models.dart';
import 'package:allamanda_hpp/features/auth/presentation/auth_providers.dart';
import 'package:allamanda_hpp/features/costs/data/cost_repository.dart';
import 'package:allamanda_hpp/features/costs/domain/cost_models.dart';
import 'package:allamanda_hpp/features/costs/presentation/cost_providers.dart';
import 'package:allamanda_hpp/features/expenses/presentation/expense_providers.dart';
import 'package:allamanda_hpp/features/history/data/calculation_history_repository.dart';
import 'package:allamanda_hpp/features/history/domain/calculation_history_models.dart';
import 'package:allamanda_hpp/features/history/presentation/history_providers.dart';
import 'package:allamanda_hpp/features/ingredients/data/ingredient_repository.dart';
import 'package:allamanda_hpp/features/pricing/domain/pricing_models.dart';
import 'package:allamanda_hpp/features/ingredients/domain/ingredient_models.dart';
import 'package:allamanda_hpp/features/ingredients/presentation/ingredient_providers.dart';
import 'package:allamanda_hpp/features/products/data/product_repository.dart';
import 'package:allamanda_hpp/features/products/domain/product_models.dart';
import 'package:allamanda_hpp/features/products/presentation/product_providers.dart';
import 'package:allamanda_hpp/features/readiness/presentation/readiness_providers.dart';
import 'package:allamanda_hpp/features/reconciliation/data/reconciliation_repository.dart';
import 'package:allamanda_hpp/features/reconciliation/domain/reconciliation_models.dart';
import 'package:allamanda_hpp/features/reconciliation/presentation/reconciliation_providers.dart';
import 'package:decimal/decimal.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/stub_readiness_repository.dart';
import '../../expenses/fake_expense_repository.dart';

class _FakeAuthRepository implements AuthRepository {
  _FakeAuthRepository({AuthUser? initialUser, this.signInError})
      : _currentUser = initialUser;

  final _controller = StreamController<AuthUser?>.broadcast();
  AuthUser? _currentUser;
  AppFailure? signInError;
  int signOutCalls = 0;

  @override
  AuthUser? get currentUser => _currentUser;

  @override
  Stream<AuthUser?> authStateChanges() => _controller.stream;

  @override
  Future<AuthUser> signInWithPassword({
    required String email,
    required String password,
  }) async {
    if (signInError != null) {
      throw signInError!;
    }
    final user = AuthUser(id: 'user-1', email: email.trim());
    _currentUser = user;
    _controller.add(user);
    return user;
  }

  @override
  Future<void> signOut() async {
    signOutCalls++;
    _currentUser = null;
    _controller.add(null);
  }

  Future<void> dispose() => _controller.close();
}

class _EmptyHistoryRepo implements CalculationHistoryRepository {
  @override
  Future<List<CalculationRecord>> listCalculations({
    required String workspaceId,
    DateTime? period,
    String? productId,
    int limit = 200,
  }) async =>
      const [];

  @override
  Future<CalculationRecord> getCalculation({required String id}) =>
      throw UnimplementedError();

  @override
  Future<String> saveCalculation({
    required String productId,
    required DateTime period,
    required PricingMethod method,
    required Decimal percent,
  }) async =>
      'id';
}

class _FakeWorkspaceRepository implements WorkspaceRepository {
  _FakeWorkspaceRepository({
    List<Workspace>? initialWorkspaces,
    this.listError,
    this.createError,
  }) : _workspaces = List.of(initialWorkspaces ?? const []);

  final List<Workspace> _workspaces;
  AppFailure? listError;
  AppFailure? createError;
  String? lastCreatedName;

  @override
  Future<List<Workspace>> listMyWorkspaces() async {
    if (listError != null) {
      throw listError!;
    }
    return List.unmodifiable(_workspaces);
  }

  @override
  Future<Workspace> createWorkspace({required String name}) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      throw const ValidationFailure(message: 'Nama usaha wajib diisi.');
    }
    if (createError != null) {
      throw createError!;
    }
    lastCreatedName = trimmed;
    final created = Workspace(
      id: 'ws-new',
      name: trimmed,
      role: WorkspaceRole.owner,
      roundingStep: 1,
      capacityMode: CapacityMode.capacity,
      createdAt: DateTime.utc(2026, 11, 29),
    );
    _workspaces.insert(0, created);
    return created;
  }

  @override
  Future<Workspace> updateCapacityMode({
    required String workspaceId,
    required CapacityMode capacityMode,
  }) async {
    final idx = _workspaces.indexWhere((w) => w.id == workspaceId);
    final old = _workspaces[idx];
    final updated = Workspace(
      id: old.id,
      name: old.name,
      role: old.role,
      roundingStep: old.roundingStep,
      capacityMode: capacityMode,
      createdAt: old.createdAt,
    );
    _workspaces[idx] = updated;
    return updated;
  }

  @override
  Future<Workspace> updateRoundingStep({
    required String workspaceId,
    required int roundingStep,
  }) async {
    final idx = _workspaces.indexWhere((w) => w.id == workspaceId);
    final old = _workspaces[idx];
    final updated = Workspace(
      id: old.id,
      name: old.name,
      role: old.role,
      roundingStep: roundingStep,
      capacityMode: old.capacityMode,
      createdAt: old.createdAt,
    );
    _workspaces[idx] = updated;
    return updated;
  }
}

class _EmptyIngredientRepo implements IngredientRepository {
  @override
  Future<List<IngredientCategory>> listCategories({required String workspaceId}) async =>
      const [];

  @override
  Future<IngredientCategory> createCategory({
    required String workspaceId,
    required String name,
  }) =>
      throw UnimplementedError();

  @override
  Future<IngredientCategory> updateCategory({
    required String id,
    required String name,
  }) =>
      throw UnimplementedError();

  @override
  Future<void> deleteCategory({required String id}) =>
      throw UnimplementedError();

  @override
  Future<List<Ingredient>> listIngredients({
    required String workspaceId,
    bool includeArchived = true,
  }) async =>
      const [];

  @override
  Future<Ingredient> getIngredient({required String id}) =>
      throw UnimplementedError();

  @override
  Future<Ingredient> createIngredient({
    required String workspaceId,
    required IngredientInput input,
  }) =>
      throw UnimplementedError();

  @override
  Future<Ingredient> updateIngredient({
    required String id,
    required IngredientInput input,
  }) =>
      throw UnimplementedError();

  @override
  Future<Ingredient> setArchived({
    required String id,
    required bool isArchived,
  }) =>
      throw UnimplementedError();

  @override
  Future<void> deleteIngredient({required String id}) =>
      throw UnimplementedError();

  @override
  Future<bool> isUsedInRecipes({required String ingredientId}) async => false;

  @override
  Future<List<IngredientPriceEntry>> listPriceHistory({
    required String ingredientId,
  }) async =>
      const [];
}

class _EmptyProductRepo implements ProductRepository {
  @override
  Future<List<Product>> listProducts({required String workspaceId}) async =>
      const [];

  @override
  Future<Product> getProduct({required String id}) =>
      throw UnimplementedError();

  @override
  Future<bool> hasCalculationHistory({required String productId}) async => false;

  @override
  Future<ProductSaveResult> createProduct({
    required String workspaceId,
    required ProductInput input,
    Uint8List? rawPhotoBytes,
  }) =>
      throw UnimplementedError();

  @override
  Future<ProductSaveResult> updateProduct({
    required String id,
    required ProductInput input,
    Uint8List? rawPhotoBytes,
    bool removePhoto = false,
  }) =>
      throw UnimplementedError();

  @override
  Future<Product> setActive({required String id, required bool isActive}) =>
      throw UnimplementedError();

  @override
  Future<void> deleteProduct({required String id}) =>
      throw UnimplementedError();

  @override
  Future<String> getSignedPhotoUrl({required String photoPath}) =>
      throw UnimplementedError();
}

class _EmptyActivityRepo implements ActivityRepository {
  @override
  Future<List<Activity>> listActivities({required String workspaceId}) async =>
      const [];

  @override
  Future<Activity> createActivity({
    required String workspaceId,
    required ActivityInput input,
  }) =>
      throw UnimplementedError();

  @override
  Future<Activity> updateActivity({
    required String id,
    required ActivityInput input,
  }) =>
      throw UnimplementedError();

  @override
  Future<ActivityDependencyCounts> getDependencies({
    required String activityId,
  }) async =>
      const ActivityDependencyCounts(
        allocationsCount: 0,
        usagesCount: 0,
        capacitiesCount: 0,
      );

  @override
  Future<void> deleteActivity({required String id}) =>
      throw UnimplementedError();
}

class _EmptyCostRepo implements CostRepository {
  @override
  Future<List<ResourceCost>> listResourceCosts({
    required String workspaceId,
    required DateTime period,
  }) async =>
      const [];

  @override
  Future<ResourceCost> getResourceCost({required String id}) =>
      throw UnimplementedError();

  @override
  Future<ResourceCost> createResourceCost({
    required String workspaceId,
    required DateTime period,
    required ResourceCostInput input,
  }) =>
      throw UnimplementedError();

  @override
  Future<ResourceCost> updateResourceCost({
    required String id,
    required ResourceCostInput input,
  }) =>
      throw UnimplementedError();

  @override
  Future<void> deleteResourceCost({required String id}) =>
      throw UnimplementedError();

  @override
  Future<void> saveAllocations({
    required String resourceCostId,
    required List<AllocationDraftItem> items,
  }) =>
      throw UnimplementedError();
}

class _EmptyAbcInputRepo implements AbcInputRepository {
  @override
  Future<List<ActivityCapacityEntry>> listCapacities({
    required String workspaceId,
    required DateTime period,
  }) async =>
      const [];

  @override
  Future<ActivityCapacityEntry> upsertCapacity({
    required String workspaceId,
    required DateTime period,
    required ActivityCapacityInput input,
  }) =>
      throw UnimplementedError();

  @override
  Future<List<ProductActivityUsageEntry>> listUsagesForProduct({
    required String productId,
  }) async =>
      const [];

  @override
  Future<ProductActivityUsageEntry> upsertUsage({
    required String workspaceId,
    required ProductActivityUsageInput input,
  }) =>
      throw UnimplementedError();

  @override
  Future<List<ProductionVolumeEntry>> listVolumes({
    required String workspaceId,
    required DateTime period,
  }) async =>
      const [];

  @override
  Future<ProductionVolumeEntry> upsertVolume({
    required String workspaceId,
    required DateTime period,
    required ProductionVolumeInput input,
  }) =>
      throw UnimplementedError();
}

class _EmptyReconciliationRepo implements ReconciliationRepository {
  @override
  Future<PeriodReconciliation> getReconciliation({
    required String workspaceId,
    required DateTime period,
  }) async =>
      PeriodReconciliation(
        period: period,
        resourceTotal: Decimal.zero,
        allocatedTotal: Decimal.zero,
        unallocatedTotal: Decimal.zero,
        absorbedTotal: Decimal.zero,
        unusedTotal: Decimal.zero,
        activities: const [],
      );
}

void main() {
  group('Auth & Workspace Flow (US-201, US-202, 5-tab Shell)', () {
    testWidgets('unauthenticated user is redirected to LoginScreen and validates inputs', (
      tester,
    ) async {
      final fakeAuth = _FakeAuthRepository();
      final fakeWs = _FakeWorkspaceRepository();
      addTearDown(fakeAuth.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authRepositoryProvider.overrideWithValue(fakeAuth),
            workspaceRepositoryProvider.overrideWithValue(fakeWs),
          ],
          child: const AllamandaApp(useGoogleFonts: false),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('login_email_field')), findsOneWidget);
      expect(find.byKey(const Key('login_password_field')), findsOneWidget);

      // Submit empty form -> inline Indonesian validation errors
      await tester.tap(find.byKey(const Key('login_submit_button')));
      await tester.pumpAndSettle();
      expect(find.text('Email wajib diisi'), findsOneWidget);
      expect(find.text('Kata sandi wajib diisi'), findsOneWidget);

      // Invalid email format
      await tester.enterText(find.byKey(const Key('login_email_field')), 'bukan-email');
      await tester.enterText(find.byKey(const Key('login_password_field')), '123');
      await tester.tap(find.byKey(const Key('login_submit_button')));
      await tester.pumpAndSettle();
      expect(find.text('Format email tidak valid'), findsOneWidget);
      expect(find.text('Kata sandi minimal 6 karakter'), findsOneWidget);
    });

    testWidgets('shows clear Indonesian error banner on failed sign-in', (
      tester,
    ) async {
      final fakeAuth = _FakeAuthRepository(
        signInError: const AuthFailure(
          message: 'Email atau kata sandi salah.',
          actionHint: 'Periksa kembali email dan kata sandi Anda.',
        ),
      );
      final fakeWs = _FakeWorkspaceRepository();
      addTearDown(fakeAuth.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authRepositoryProvider.overrideWithValue(fakeAuth),
            workspaceRepositoryProvider.overrideWithValue(fakeWs),
          ],
          child: const AllamandaApp(useGoogleFonts: false),
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('login_email_field')),
        'owner@allamanda.id',
      );
      await tester.enterText(
        find.byKey(const Key('login_password_field')),
        'rahasia123',
      );
      await tester.tap(find.byKey(const Key('login_submit_button')));
      await tester.pumpAndSettle();

      expect(find.text('Email atau kata sandi salah.'), findsOneWidget);
      expect(
        find.text('Periksa kembali email dan kata sandi Anda.'),
        findsOneWidget,
      );
    });

    testWidgets(
      'first-run login -> CreateWorkspaceScreen -> 5-tab AppShell -> tab switch -> logout',
      (tester) async {
        final fakeAuth = _FakeAuthRepository();
        final fakeWs = _FakeWorkspaceRepository();
        addTearDown(fakeAuth.dispose);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              authRepositoryProvider.overrideWithValue(fakeAuth),
              workspaceRepositoryProvider.overrideWithValue(fakeWs),
              readinessRepositoryProvider.overrideWithValue(StubReadinessRepository()),
              ingredientRepositoryProvider.overrideWithValue(_EmptyIngredientRepo()),
              productRepositoryProvider.overrideWithValue(_EmptyProductRepo()),
              activityRepositoryProvider.overrideWithValue(_EmptyActivityRepo()),
              costRepositoryProvider.overrideWithValue(_EmptyCostRepo()),
              expenseRepositoryProvider.overrideWithValue(FakeExpenseRepository()),
              calculationHistoryRepositoryProvider.overrideWithValue(_EmptyHistoryRepo()),
              abcInputRepositoryProvider.overrideWithValue(_EmptyAbcInputRepo()),
              reconciliationRepositoryProvider
                  .overrideWithValue(_EmptyReconciliationRepo()),
            ],
            child: const AllamandaApp(useGoogleFonts: false),
          ),
        );
        await tester.pumpAndSettle();

        // Step 1: Sign in
        await tester.enterText(
          find.byKey(const Key('login_email_field')),
          'owner@allamanda.id',
        );
        await tester.enterText(
          find.byKey(const Key('login_password_field')),
          'rahasia123',
        );
        await tester.tap(find.byKey(const Key('login_submit_button')));
        await tester.pumpAndSettle();

        // Step 2: Redirected to CreateWorkspaceScreen (0 workspaces)
        expect(find.byKey(const Key('workspace_name_field')), findsOneWidget);

        // Blank submit rejected inline
        await tester.tap(find.byKey(const Key('workspace_submit_button')));
        await tester.pumpAndSettle();
        expect(find.text('Nama usaha wajib diisi'), findsOneWidget);

        // Valid workspace creation calls repository & transitions to 5-tab shell
        await tester.enterText(
          find.byKey(const Key('workspace_name_field')),
          'Allamanda Kopi Bintaro',
        );
        await tester.tap(find.byKey(const Key('workspace_submit_button')));
        await tester.pumpAndSettle();

        expect(fakeWs.lastCreatedName, 'Allamanda Kopi Bintaro');
        expect(find.text('Allamanda Kopi Bintaro'), findsOneWidget);
        expect(find.text('Peran: Pemilik'), findsOneWidget);

        // Verify all 5 bottom navigation tabs exist and switch cleanly
        expect(find.byKey(const Key('nav_tab_beranda')), findsOneWidget);
        expect(find.byKey(const Key('nav_tab_bahan')), findsOneWidget);
        expect(find.byKey(const Key('nav_tab_resep')), findsOneWidget);
        expect(find.byKey(const Key('nav_tab_abc')), findsOneWidget);
        expect(find.byKey(const Key('nav_tab_laporan')), findsOneWidget);

        await tester.tap(find.byKey(const Key('nav_tab_bahan')));
        await tester.pumpAndSettle();
        expect(find.text('Belum ada bahan baku'), findsOneWidget);

        await tester.tap(find.byKey(const Key('nav_tab_resep')));
        await tester.pumpAndSettle();
        expect(find.text('Belum ada menu'), findsOneWidget);

        await tester.tap(find.byKey(const Key('nav_tab_abc')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('costs_segment_expenses')), findsOneWidget);
        expect(find.byKey(const Key('expense_add_button')), findsOneWidget);
        await tester.tap(find.byKey(const Key('costs_segment_production')));
        await tester.pumpAndSettle();
        expect(find.textContaining('Produksi'), findsWidgets);

        await tester.tap(find.byKey(const Key('nav_tab_laporan')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('reports_tab_expenses')), findsOneWidget);
        expect(find.text('Belum ada pengeluaran pada bulan ini'), findsOneWidget);

        // Step 3: Logout via AppBar button + confirmation dialog
        await tester.tap(find.byKey(const Key('shell_logout_button')));
        await tester.pumpAndSettle();
        expect(find.text('Keluar dari akun?'), findsOneWidget);

        await tester.tap(find.widgetWithText(ElevatedButton, 'Keluar'));
        await tester.pumpAndSettle();

        expect(fakeAuth.signOutCalls, 1);
        expect(find.byKey(const Key('login_email_field')), findsOneWidget);
      },
    );

    testWidgets('network error fetching workspaces shows retryable error instead of CreateWorkspaceScreen', (
      tester,
    ) async {
      final fakeAuth = _FakeAuthRepository(
        initialUser: const AuthUser(id: 'u-1', email: 'owner@allamanda.id'),
      );
      final fakeWs = _FakeWorkspaceRepository(
        listError: const NetworkFailure(
          message: 'Tidak dapat terhubung ke server.',
          actionHint: 'Periksa koneksi internet Anda lalu coba lagi.',
        ),
      );
      addTearDown(fakeAuth.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authRepositoryProvider.overrideWithValue(fakeAuth),
            workspaceRepositoryProvider.overrideWithValue(fakeWs),
          ],
          child: const AllamandaApp(useGoogleFonts: false),
        ),
      );
      await tester.pumpAndSettle();

      // Must NOT falsely show CreateWorkspaceScreen during network failure
      expect(find.byKey(const Key('workspace_name_field')), findsNothing);
      expect(find.text('Tidak dapat terhubung ke server.'), findsOneWidget);
      expect(find.text('Coba lagi'), findsOneWidget);
    });

    testWidgets('CreateWorkspaceScreen displays error banner when RPC fails', (
      tester,
    ) async {
      final fakeAuth = _FakeAuthRepository(
        initialUser: const AuthUser(id: 'u-1', email: 'owner@allamanda.id'),
      );
      final fakeWs = _FakeWorkspaceRepository(
        createError: const DatabaseFailure(
          message: 'Gagal membuat workspace di server.',
          actionHint: 'Periksa koneksi Anda lalu coba kembali.',
        ),
      );
      addTearDown(fakeAuth.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authRepositoryProvider.overrideWithValue(fakeAuth),
            workspaceRepositoryProvider.overrideWithValue(fakeWs),
          ],
          child: const AllamandaApp(useGoogleFonts: false),
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('workspace_name_field')),
        'Allamanda Kopi Bintaro',
      );
      await tester.tap(find.byKey(const Key('workspace_submit_button')));
      await tester.pumpAndSettle();

      expect(find.text('Gagal membuat workspace di server.'), findsOneWidget);
      expect(
        find.text('Periksa koneksi Anda lalu coba kembali.'),
        findsOneWidget,
      );
    });
  });
}
