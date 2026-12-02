import 'package:allamanda_hpp/app.dart';
import 'package:allamanda_hpp/core/errors/app_failure.dart';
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
import 'package:allamanda_hpp/features/readiness/data/readiness_repository.dart';
import 'package:allamanda_hpp/features/readiness/domain/readiness_models.dart';
import 'package:allamanda_hpp/features/readiness/presentation/data_readiness_screen.dart';
import 'package:allamanda_hpp/features/readiness/presentation/readiness_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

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

class _FakeWorkspaceRepo implements WorkspaceRepository {
  _FakeWorkspaceRepo({required this.role});

  final WorkspaceRole role;
  CapacityMode mode = CapacityMode.capacity;

  @override
  Future<List<Workspace>> listMyWorkspaces() async => [
        Workspace(
          id: 'ws-1',
          name: 'Allamanda Kopi Bintaro',
          role: role,
          roundingStep: 1,
          capacityMode: mode,
          createdAt: DateTime.utc(2026, 11, 29),
        ),
      ];

  @override
  Future<Workspace> createWorkspace({required String name}) =>
      throw UnimplementedError();

  @override
  Future<Workspace> updateCapacityMode({
    required String workspaceId,
    required CapacityMode capacityMode,
  }) async {
    mode = capacityMode;
    return (await listMyWorkspaces()).first;
  }

  @override
  Future<Workspace> updateRoundingStep({
    required String workspaceId,
    required int roundingStep,
  }) async =>
      (await listMyWorkspaces()).first;
}

class _FakeReadinessRepo implements ReadinessRepository {
  _FakeReadinessRepo({
    required _FakeWorkspaceRepo workspaceRepo,
    this.seeded = false,
    this.loadError,
  }) : _workspaceRepo = workspaceRepo;

  final _FakeWorkspaceRepo _workspaceRepo;
  bool seeded;
  AppFailure? loadError;
  int seedCalls = 0;

  @override
  Future<DataReadiness> getDataReadiness({
    required String workspaceId,
    required DateTime period,
  }) async {
    if (loadError != null) throw loadError!;
    final mode = _workspaceRepo.mode;
    if (!seeded) {
      return DataReadiness(
        ready: false,
        period: period,
        capacityMode: mode,
        estimateInputs: 0,
        totalInputs: 0,
        missingSourceNotes: 0,
        steps: [
          const ReadinessStep(
            key: 'bahan',
            label: 'Bahan baku',
            required: true,
            status: ReadinessStepStatus.missing,
            detail: '0 bahan',
          ),
          const ReadinessStep(
            key: 'menu',
            label: 'Menu',
            required: true,
            status: ReadinessStepStatus.missing,
            detail: '0 menu aktif',
          ),
          const ReadinessStep(
            key: 'aktivitas',
            label: 'Aktivitas dan cost driver',
            required: true,
            status: ReadinessStepStatus.missing,
            detail: '0 aktivitas',
          ),
          const ReadinessStep(
            key: 'sumber_daya',
            label: 'Biaya sumber daya bulan ini',
            required: true,
            status: ReadinessStepStatus.missing,
            detail: '0 biaya',
          ),
          const ReadinessStep(
            key: 'kualitas',
            label: 'Kualitas data',
            required: false,
            status: ReadinessStepStatus.warning,
            detail: 'Belum ada data masukan',
          ),
        ],
      );
    }

    return DataReadiness(
      ready: true,
      period: period,
      capacityMode: mode,
      estimateInputs: 29,
      totalInputs: 29,
      missingSourceNotes: 0,
      steps: [
        const ReadinessStep(
          key: 'bahan',
          label: 'Bahan baku',
          required: true,
          status: ReadinessStepStatus.done,
          detail: '6 bahan',
        ),
        const ReadinessStep(
          key: 'menu',
          label: 'Menu',
          required: true,
          status: ReadinessStepStatus.done,
          detail: '3 menu aktif',
        ),
        const ReadinessStep(
          key: 'kualitas',
          label: 'Kualitas data',
          required: false,
          status: ReadinessStepStatus.warning,
          detail: '29 dari 29 masukan berstatus estimasi; 0 tanpa catatan sumber',
        ),
      ],
    );
  }

  @override
  Future<void> seedDemoData({
    required String workspaceId,
    required DateTime period,
  }) async {
    seedCalls++;
    seeded = true;
  }
}

class _StubIngredientRepo implements IngredientRepository {
  @override
  Future<List<IngredientCategory>> listCategories({required String workspaceId}) async =>
      const [];

  @override
  Future<List<Ingredient>> listIngredients({
    required String workspaceId,
    bool includeArchived = true,
  }) async =>
      const [];

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

class _StubProductRepo implements ProductRepository {
  @override
  Future<List<Product>> listProducts({required String workspaceId}) async =>
      const [];

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

void main() {
  Widget buildApp({
    required _FakeWorkspaceRepo wsRepo,
    required _FakeReadinessRepo readinessRepo,
  }) {
    return ProviderScope(
      overrides: [
        authRepositoryProvider.overrideWithValue(_StubAuthRepo()),
        workspaceRepositoryProvider.overrideWithValue(wsRepo),
        readinessRepositoryProvider.overrideWithValue(readinessRepo),
        ingredientRepositoryProvider.overrideWithValue(_StubIngredientRepo()),
        productRepositoryProvider.overrideWithValue(_StubProductRepo()),
      ],
      child: const AllamandaApp(useGoogleFonts: false),
    );
  }

  group('Data Readiness & Demo Loader UI (US-406, US-407)', () {
    testWidgets(
      'empty workspace locks Hitung HPP, shows Muat Data Contoh FX-01, and unlocks after seeding',
      (tester) async {
        final wsRepo = _FakeWorkspaceRepo(role: WorkspaceRole.owner);
        final readinessRepo = _FakeReadinessRepo(workspaceRepo: wsRepo);

        await tester.pumpWidget(
          buildApp(wsRepo: wsRepo, readinessRepo: readinessRepo),
        );
        await tester.pumpAndSettle();

        expect(find.text('Hitung HPP masih dikunci'), findsOneWidget);
        final calcBtn = tester.widget<ElevatedButton>(
          find.descendant(
            of: find.byKey(const Key('readiness_calculate_button')),
            matching: find.byType(ElevatedButton),
          ),
        );
        expect(calcBtn.onPressed, isNull);

        // Demo loader button visible on empty workspace
        final scroll = find
            .descendant(
              of: find.byType(DataReadinessScreen),
              matching: find.byType(Scrollable),
            )
            .first;
        await tester.scrollUntilVisible(
          find.byKey(const Key('readiness_seed_demo_button')),
          150,
          scrollable: scroll,
        );
        await tester.ensureVisible(
          find.byKey(const Key('readiness_seed_demo_button')),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Muat Data Contoh (FX-01)'));
        await tester.pumpAndSettle();
        expect(find.text('Muat data contoh FX-01?'), findsOneWidget);

        await tester.tap(find.byKey(const Key('readiness_seed_confirm_button')));
        await tester.pumpAndSettle();

        expect(readinessRepo.seedCalls, 1);
        expect(find.text('Data siap untuk Hitung HPP'), findsOneWidget);
        expect(
          find.textContaining('29 dari 29 masukan berstatus estimasi'),
          findsWidgets,
        );
        // Demo loader disappears once workspace is non-empty
        expect(
          find.byKey(const Key('readiness_seed_demo_button')),
          findsNothing,
        );
      },
    );

    testWidgets(
      'owner can toggle capacity_mode with immutable-history warning',
      (tester) async {
        final ownerWs = _FakeWorkspaceRepo(role: WorkspaceRole.owner);
        final ownerReadiness = _FakeReadinessRepo(
          workspaceRepo: ownerWs,
          seeded: true,
        );

        await tester.pumpWidget(
          buildApp(wsRepo: ownerWs, readinessRepo: ownerReadiness),
        );
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('readiness_change_mode_button')), findsOneWidget);
        expect(find.text('Kapasitas Normal'), findsOneWidget);

        await tester.tap(find.byKey(const Key('readiness_change_mode_button')));
        await tester.pumpAndSettle();
        expect(
          find.textContaining('riwayat perhitungan HPP yang sudah tersimpan tidak akan berubah'),
          findsOneWidget,
        );

        await tester.tap(find.byKey(const Key('readiness_mode_confirm_button')));
        await tester.pumpAndSettle();
        expect(ownerWs.mode, CapacityMode.absorbAll);
        expect(find.text('Serap Semua Biaya'), findsOneWidget);
      },
    );

    testWidgets(
      'non-owner (admin) sees capacity_mode badge only without toggle button',
      (tester) async {
        final adminWs = _FakeWorkspaceRepo(role: WorkspaceRole.admin);
        final adminReadiness = _FakeReadinessRepo(
          workspaceRepo: adminWs,
          seeded: true,
        );
        await tester.pumpWidget(
          buildApp(wsRepo: adminWs, readinessRepo: adminReadiness),
        );
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('readiness_change_mode_button')), findsNothing);
        expect(find.byKey(const Key('readiness_capacity_mode_badge')), findsOneWidget);
      },
    );

    testWidgets('shows retryable Indonesian error view when data_readiness RPC fails', (
      tester,
    ) async {
      final wsRepo = _FakeWorkspaceRepo(role: WorkspaceRole.owner);
      final readinessRepo = _FakeReadinessRepo(
        workspaceRepo: wsRepo,
        loadError: const NetworkFailure(
          message: 'Tidak dapat terhubung ke server.',
          actionHint: 'Periksa koneksi internet Anda lalu coba lagi.',
        ),
      );

      await tester.pumpWidget(
        buildApp(wsRepo: wsRepo, readinessRepo: readinessRepo),
      );
      await tester.pumpAndSettle();

      expect(find.text('Tidak dapat terhubung ke server.'), findsOneWidget);
      expect(find.text('Coba lagi'), findsOneWidget);

      // Clearing error & retrying recovers cleanly
      readinessRepo.loadError = null;
      await tester.tap(find.text('Coba lagi'));
      await tester.pumpAndSettle();
      expect(find.text('Hitung HPP masih dikunci'), findsOneWidget);
    });
  });
}
