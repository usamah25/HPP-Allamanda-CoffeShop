import 'package:allamanda_hpp/core/theme/app_theme.dart';
import 'package:allamanda_hpp/core/units/unit_converter.dart';
import 'package:allamanda_hpp/features/auth/domain/auth_models.dart';
import 'package:allamanda_hpp/features/auth/presentation/auth_providers.dart';
import 'package:allamanda_hpp/features/ingredients/data/ingredient_repository.dart';
import 'package:allamanda_hpp/features/ingredients/domain/ingredient_models.dart';
import 'package:allamanda_hpp/features/ingredients/presentation/ingredient_providers.dart';
import 'package:allamanda_hpp/features/readiness/presentation/readiness_providers.dart';
import 'package:allamanda_hpp/features/reconciliation/data/reconciliation_repository.dart';
import 'package:allamanda_hpp/features/reconciliation/domain/reconciliation_models.dart';
import 'package:allamanda_hpp/features/reconciliation/presentation/period_reconciliation_screen.dart';
import 'package:allamanda_hpp/features/reconciliation/presentation/reconciliation_providers.dart';
import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../../helpers/stub_readiness_repository.dart';

final _workspace = Workspace(
  id: 'ws-1',
  name: 'Allamanda Kopi Bintaro',
  role: WorkspaceRole.owner,
  roundingStep: 1,
  capacityMode: CapacityMode.capacity,
  createdAt: DateTime.utc(2026, 11, 29),
);

class _FakeReconciliationRepo implements ReconciliationRepository {
  _FakeReconciliationRepo(this.result);

  final PeriodReconciliation result;

  @override
  Future<PeriodReconciliation> getReconciliation({
    required String workspaceId,
    required DateTime period,
  }) async =>
      result;
}

class _StubIngredientRepo implements IngredientRepository {
  _StubIngredientRepo(this.items);

  final List<Ingredient> items;

  @override
  Future<List<Ingredient>> listIngredients({
    required String workspaceId,
    bool includeArchived = true,
  }) async =>
      items;

  @override
  Future<List<IngredientCategory>> listCategories({
    required String workspaceId,
  }) async =>
      const [];

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

Future<void> _pumpScreen(
  WidgetTester tester, {
  required PeriodReconciliation recon,
  List<Ingredient> ingredients = const [],
}) async {
  final router = GoRouter(
    initialLocation: '/laporan',
    routes: [
      GoRoute(
        path: '/laporan',
        builder: (_, _) => const Scaffold(body: PeriodReconciliationScreen()),
      ),
      GoRoute(path: '/abc/sumber-daya', builder: (_, _) => const Text('COSTS_PAGE')),
      GoRoute(path: '/abc/kapasitas', builder: (_, _) => const Text('CAP_PAGE')),
      GoRoute(path: '/bahan', builder: (_, _) => const Text('BAHAN_PAGE')),
    ],
  );
  addTearDown(router.dispose);

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        activeWorkspaceProvider.overrideWithValue(_workspace),
        reconciliationRepositoryProvider
            .overrideWithValue(_FakeReconciliationRepo(recon)),
        readinessRepositoryProvider.overrideWithValue(StubReadinessRepository()),
        ingredientRepositoryProvider
            .overrideWithValue(_StubIngredientRepo(ingredients)),
      ],
      child: MaterialApp.router(
        theme: AppTheme.light(useGoogleFonts: false),
        routerConfig: router,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  group('PeriodReconciliationScreen (US-503)', () {
    testWidgets('shows FX-01 balanced reconciliation Rp10.000.000 (Rp8.800.000 absorbed, Rp1.200.000 unused 12%)', (
      tester,
    ) async {
      final recon = PeriodReconciliation(
        period: DateTime.utc(2026, 4, 1),
        resourceTotal: Decimal.parse('10000000'),
        allocatedTotal: Decimal.parse('10000000'),
        unallocatedTotal: Decimal.zero,
        absorbedTotal: Decimal.parse('8800000'),
        unusedTotal: Decimal.parse('1200000'),
        activities: [
          ActivityReconciliationItem(
            activityId: 'act-machine',
            activityName: 'Mesin kopi',
            costClass: 'overhead',
            driverName: 'shot espresso',
            pool: Decimal.parse('2400000'),
            capacityQty: Decimal.parse('8000'),
            consumedQty: Decimal.parse('7500'),
            rate: Decimal.parse('300'),
            absorbed: Decimal.parse('2250000'),
            unused: Decimal.parse('150000'),
          ),
        ],
      );

      await _pumpScreen(tester, recon: recon);

      expect(find.text('Seimbang'), findsOneWidget);
      expect(find.byKey(const Key('recon_resource_total')), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const Key('recon_absorbed_total')),
          matching: find.text('Rp8.800.000'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('recon_unused_total')),
          matching: find.text('Rp1.200.000 (12%)'),
        ),
        findsOneWidget,
      );
      expect(find.byKey(const Key('recon_unused_high_warning')), findsNothing);
      expect(
        find.text('Rp2.400.000 ÷ 8.000 shot espresso = Rp300/shot espresso'),
        findsOneWidget,
      );
    });

    testWidgets('highlights unallocated costs, high unused (>20%), low/over utilization, and stale prices (>30d)', (
      tester,
    ) async {
      final recon = PeriodReconciliation(
        period: DateTime.utc(2026, 4, 1),
        resourceTotal: Decimal.parse('10000000'),
        allocatedTotal: Decimal.parse('8000000'),
        unallocatedTotal: Decimal.parse('2000000'),
        absorbedTotal: Decimal.parse('5000000'),
        unusedTotal: Decimal.parse('3000000'),
        activities: [
          ActivityReconciliationItem(
            activityId: 'act-low',
            activityName: 'Persiapan bahan',
            costClass: 'labor',
            driverName: 'menit',
            pool: Decimal.parse('4000000'),
            capacityQty: Decimal.parse('10000'),
            consumedQty: Decimal.parse('4000'),
            rate: Decimal.parse('400'),
            absorbed: Decimal.parse('1600000'),
            unused: Decimal.parse('2400000'),
          ),
          ActivityReconciliationItem(
            activityId: 'act-over',
            activityName: 'Mesin kopi',
            costClass: 'overhead',
            driverName: 'shot',
            pool: Decimal.parse('4000000'),
            capacityQty: Decimal.parse('1000'),
            consumedQty: Decimal.parse('1200'),
            rate: Decimal.parse('4000'),
            absorbed: Decimal.parse('4800000'),
            unused: Decimal.parse('-800000'),
          ),
        ],
      );

      final oldIngredient = Ingredient(
        id: 'ing-old',
        workspaceId: 'ws-1',
        name: 'Kopi Arabika',
        baseUnit: BaseUnit.g,
        purchasePrice: Decimal.parse('300000'),
        purchaseQtyBase: Decimal.parse('1000'),
        wastePct: Decimal.zero,
        isArchived: false,
        isEstimate: false,
        sourceNote: 'Nota lama',
        purchasedAt: DateTime.now().subtract(const Duration(days: 45)),
        createdAt: DateTime.utc(2026, 1, 1),
      );

      await _pumpScreen(tester, recon: recon, ingredients: [oldIngredient]);

      expect(find.text('Belum teralokasi semua'), findsOneWidget);
      expect(find.byKey(const Key('recon_unallocated_warning')), findsOneWidget);
      expect(find.byKey(const Key('recon_unused_high_warning')), findsOneWidget);

      final scrollable = find.byType(Scrollable).first;
      await tester.scrollUntilVisible(
        find.byKey(const Key('recon_under_util_act-low')),
        200,
        scrollable: scrollable,
      );
      expect(find.byKey(const Key('recon_under_util_act-low')), findsOneWidget);

      await tester.scrollUntilVisible(
        find.byKey(const Key('recon_over_util_act-over')),
        200,
        scrollable: scrollable,
      );
      expect(find.byKey(const Key('recon_over_util_act-over')), findsOneWidget);

      await tester.scrollUntilVisible(
        find.byKey(const Key('recon_stale_ingredients_text')),
        200,
        scrollable: scrollable,
      );
      expect(
        find.text('1 bahan aktif memiliki harga > 30 hari belum diperbarui.'),
        findsOneWidget,
      );
    });

    testWidgets('shows empty state with CTA when period has no costs or activities', (
      tester,
    ) async {
      final emptyRecon = PeriodReconciliation(
        period: DateTime.utc(2026, 4, 1),
        resourceTotal: Decimal.zero,
        allocatedTotal: Decimal.zero,
        unallocatedTotal: Decimal.zero,
        absorbedTotal: Decimal.zero,
        unusedTotal: Decimal.zero,
        activities: const [],
      );

      await _pumpScreen(tester, recon: emptyRecon);

      expect(find.text('Belum ada data biaya periode ini'), findsOneWidget);
      await tester.tap(find.text('Isi Biaya Sumber Daya'));
      await tester.pumpAndSettle();
      expect(find.text('COSTS_PAGE'), findsOneWidget);
    });
  });
}
