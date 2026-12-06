import 'package:allamanda_hpp/core/period/period_provider.dart';
import 'package:allamanda_hpp/core/theme/app_theme.dart';
import 'package:allamanda_hpp/features/auth/data/workspace_repository.dart';
import 'package:allamanda_hpp/features/auth/domain/auth_models.dart';
import 'package:allamanda_hpp/features/auth/presentation/auth_providers.dart';
import 'package:allamanda_hpp/features/expenses/presentation/expense_providers.dart';
import 'package:allamanda_hpp/features/history/data/calculation_history_repository.dart';
import 'package:allamanda_hpp/features/history/domain/calculation_history_models.dart';
import 'package:allamanda_hpp/features/history/presentation/history_providers.dart';
import 'package:allamanda_hpp/features/pricing/domain/pricing_models.dart';
import 'package:allamanda_hpp/features/readiness/presentation/readiness_providers.dart';
import 'package:allamanda_hpp/features/reconciliation/data/reconciliation_repository.dart';
import 'package:allamanda_hpp/features/reconciliation/domain/reconciliation_models.dart';
import 'package:allamanda_hpp/features/reconciliation/presentation/reconciliation_providers.dart';
import 'package:allamanda_hpp/features/reports/presentation/reports_hub_screen.dart';
import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../../helpers/stub_readiness_repository.dart';
import '../../expenses/fake_expense_repository.dart';

class _StubWorkspaceRepo implements WorkspaceRepository {
  final Workspace _ws = Workspace(
    id: 'ws-1',
    name: 'Allamanda Kopi Bintaro',
    role: WorkspaceRole.owner,
    roundingStep: 500,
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
  }) async => _ws;

  @override
  Future<Workspace> updateRoundingStep({
    required String workspaceId,
    required int roundingStep,
  }) async => _ws;
}

class _StubHistoryRepo implements CalculationHistoryRepository {
  _StubHistoryRepo(this.items);

  final List<CalculationRecord> items;

  @override
  Future<CalculationRecord> getCalculation({required String id}) async =>
      items.firstWhere((e) => e.id == id);

  @override
  Future<List<CalculationRecord>> listCalculations({
    required String workspaceId,
    DateTime? period,
    String? productId,
    int limit = 200,
  }) async => items;

  @override
  Future<String> saveCalculation({
    required String productId,
    required DateTime period,
    required PricingMethod method,
    required Decimal percent,
  }) async => 'new';
}

class _StubReconRepo implements ReconciliationRepository {
  @override
  Future<PeriodReconciliation> getReconciliation({
    required String workspaceId,
    required DateTime period,
  }) async => PeriodReconciliation(
        period: normalizePeriod(period),
        resourceTotal: Decimal.zero,
        allocatedTotal: Decimal.zero,
        unallocatedTotal: Decimal.zero,
        absorbedTotal: Decimal.zero,
        unusedTotal: Decimal.zero,
        activities: const [],
      );
}

CalculationRecord _snapshot({
  required String id,
  required String productId,
  required String productName,
  required DateTime period,
  required int material,
  required int labor,
  required int overhead,
  required int price,
}) {
  final total = material + labor + overhead;
  return CalculationRecord(
    id: id,
    workspaceId: 'ws-1',
    productId: productId,
    productName: productName,
    period: period,
    calculatedAt: DateTime.utc(period.year, period.month, 2, 9, 0),
    createdBy: 'u-1',
    yieldQty: Decimal.one,
    materialCost: Decimal.fromInt(material),
    laborCost: Decimal.fromInt(labor),
    overheadCost: Decimal.fromInt(overhead),
    totalCost: Decimal.fromInt(total),
    unitCost: Decimal.fromInt(total),
    capacityMode: CapacityMode.capacity,
    pricingMethod: PricingMethod.margin,
    pricingPercent: Decimal.fromInt(55),
    suggestedPrice: Decimal.fromInt(price),
    formulaVersion: 1,
    ingredients: const [],
    activities: const [],
    warnings: const [],
  );
}

Future<void> _pumpReports(
  WidgetTester tester, {
  required List<CalculationRecord> records,
  ReportsHubTab initialTab = ReportsHubTab.analytics,
}) async {
  final router = GoRouter(
    initialLocation: '/laporan',
    routes: [
      GoRoute(
        path: '/laporan',
        builder: (_, _) => Scaffold(
          body: ReportsHubScreen(initialTab: initialTab),
        ),
        routes: [
          GoRoute(
            path: 'riwayat/:id',
            builder: (_, s) => Text('DETAIL_${s.pathParameters['id']}'),
          ),
        ],
      ),
      GoRoute(path: '/hitung', builder: (_, _) => const Text('HITUNG_SCREEN')),
    ],
  );
  addTearDown(router.dispose);

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        authStateProvider.overrideWith(
          (_) => Stream.value(
            const AuthUser(id: 'u-1', email: 'owner@allamanda.id'),
          ),
        ),
        workspaceRepositoryProvider.overrideWithValue(_StubWorkspaceRepo()),
        calculationHistoryRepositoryProvider.overrideWithValue(
          _StubHistoryRepo(records),
        ),
        reconciliationRepositoryProvider.overrideWithValue(_StubReconRepo()),
        expenseRepositoryProvider.overrideWithValue(FakeExpenseRepository()),
        readinessRepositoryProvider.overrideWithValue(StubReadinessRepository()),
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
  group('ReportsHubScreen & CostTrendsTab (US-603)', () {
    testWidgets('renders empty state cleanly without dummy data when zero snapshots exist', (
      tester,
    ) async {
      await _pumpReports(tester, records: const []);
      expect(find.byKey(const Key('cost_composition_chart')), findsNothing);
      expect(find.byKey(const Key('monthly_trend_chart')), findsNothing);
      expect(find.text('Belum ada data tren bulanan'), findsOneWidget);
    });

    testWidgets('handles single-period snapshot safely without LineChart crash', (
      tester,
    ) async {
      final nowPeriod = normalizePeriod(DateTime.now());
      await _pumpReports(
        tester,
        records: [
          _snapshot(
            id: 'c-1',
            productId: 'p-aren',
            productName: 'Es Kopi Gula Aren',
            period: nowPeriod,
            material: 11115,
            labor: 950,
            overhead: 340,
            price: 28000,
          ),
        ],
      );

      expect(find.byKey(const Key('cost_composition_chart')), findsOneWidget);
      await tester.scrollUntilVisible(
        find.byKey(const Key('trend_single_period_card')),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('trend_single_period_card')), findsOneWidget);
      expect(find.byKey(const Key('monthly_trend_chart')), findsNothing);
    });

    testWidgets('renders both stacked BarChart and multi-period LineChart with delta badge', (
      tester,
    ) async {
      final nowPeriod = normalizePeriod(DateTime.now());
      final prevPeriod = DateTime(nowPeriod.year, nowPeriod.month - 1, 1);
      await _pumpReports(
        tester,
        records: [
          _snapshot(
            id: 'c-prev',
            productId: 'p-aren',
            productName: 'Es Kopi Gula Aren',
            period: prevPeriod,
            material: 10615,
            labor: 950,
            overhead: 340,
            price: 26500,
          ),
          _snapshot(
            id: 'c-curr',
            productId: 'p-aren',
            productName: 'Es Kopi Gula Aren',
            period: nowPeriod,
            material: 11115,
            labor: 950,
            overhead: 340,
            price: 28000,
          ),
        ],
      );

      expect(find.byKey(const Key('cost_composition_chart')), findsOneWidget);
      await tester.scrollUntilVisible(
        find.byKey(const Key('monthly_trend_chart')),
        250,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('monthly_trend_chart')), findsOneWidget);
      expect(find.textContaining('+Rp500'), findsOneWidget);
    });
  });
}
