import 'package:allamanda_hpp/core/period/period_provider.dart';
import 'package:allamanda_hpp/core/theme/app_theme.dart';
import 'package:allamanda_hpp/features/auth/data/workspace_repository.dart';
import 'package:allamanda_hpp/features/auth/domain/auth_models.dart';
import 'package:allamanda_hpp/features/auth/presentation/auth_providers.dart';
import 'package:allamanda_hpp/features/calculation/data/calculation_repository.dart';
import 'package:allamanda_hpp/features/calculation/domain/calculation_models.dart';
import 'package:allamanda_hpp/features/calculation/presentation/calculation_providers.dart';
import 'package:allamanda_hpp/features/history/data/calculation_history_repository.dart';
import 'package:allamanda_hpp/features/history/domain/calculation_history_models.dart';
import 'package:allamanda_hpp/features/history/presentation/calculation_detail_screen.dart';
import 'package:allamanda_hpp/features/history/presentation/history_providers.dart';
import 'package:allamanda_hpp/features/pricing/domain/pricing_math.dart';
import 'package:allamanda_hpp/features/pricing/domain/pricing_models.dart';
import 'package:allamanda_hpp/features/pricing/presentation/pricing_screen.dart';
import 'package:allamanda_hpp/features/products/data/product_repository.dart';
import 'package:allamanda_hpp/features/products/domain/product_models.dart';
import 'package:allamanda_hpp/features/products/presentation/product_providers.dart';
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

import '../../../helpers/fx01_hpp_json.dart';
import '../../../helpers/stub_readiness_repository.dart';

class _InMemoryHistoryRepo implements CalculationHistoryRepository {
  _InMemoryHistoryRepo({required this.calcRepo, this.roundingStep = 500});

  final _MutableCalcRepo calcRepo;
  final int roundingStep;
  final List<CalculationRecord> records = <CalculationRecord>[];
  final List<Map<String, Object>> saveCalls = <Map<String, Object>>[];
  int _seq = 0;

  @override
  Future<String> saveCalculation({
    required String productId,
    required DateTime period,
    required PricingMethod method,
    required Decimal percent,
  }) async {
    saveCalls.add({
      'p_product': productId,
      'p_period': formatPeriodSql(period),
      'p_method': method.dbValue,
      'p_percent': percent.toString(),
    });
    final hpp = await calcRepo.calculate(productId: productId, period: period);
    final pricing = PricingMath.suggest(
      unitCost: hpp.unitCost,
      method: method,
      percent: percent,
      roundingStep: roundingStep,
    );
    _seq += 1;
    final id = 'calc-$_seq';
    records.insert(
      0,
      CalculationRecord(
        id: id,
        workspaceId: 'ws-1',
        productId: productId,
        productName: hpp.productName,
        period: normalizePeriod(period),
        calculatedAt: DateTime.utc(2026, 12, 2, 8, _seq),
        createdBy: 'u-1',
        yieldQty: hpp.yieldQty,
        materialCost: hpp.materialCost,
        laborCost: hpp.laborCost,
        overheadCost: hpp.overheadCost,
        totalCost: hpp.batchCost,
        unitCost: hpp.unitCost,
        capacityMode: hpp.capacityMode,
        pricingMethod: method,
        pricingPercent: percent,
        suggestedPrice: pricing.suggestedPrice,
        formulaVersion: hpp.formulaVersion,
        ingredients: hpp.ingredients,
        activities: hpp.activities,
        warnings: hpp.warnings,
        pricingSnapshot: CalculationPricingSnapshot(
          method: method,
          percent: percent,
          rawPrice: pricing.rawPrice,
          roundingStep: roundingStep,
          suggestedPrice: pricing.suggestedPrice,
          profitPerUnit: pricing.profitPerUnit,
        ),
      ),
    );
    return id;
  }

  @override
  Future<List<CalculationRecord>> listCalculations({
    required String workspaceId,
    DateTime? period,
    String? productId,
    int limit = 200,
  }) async {
    return records.where((r) {
      if (r.workspaceId != workspaceId) return false;
      if (period != null && r.periodKey != _key(period)) return false;
      if (productId != null && r.productId != productId) return false;
      return true;
    }).toList(growable: false);
  }

  @override
  Future<CalculationRecord> getCalculation({required String id}) async {
    return records.firstWhere((r) => r.id == id);
  }

  String _key(DateTime dt) =>
      '${dt.year.toString().padLeft(4, '0')}-${dt.month.toString().padLeft(2, '0')}';
}

class _MutableCalcRepo implements CalculationRepository {
  Decimal coffeePriceBump = Decimal.zero;

  @override
  Future<HppResult> calculate({
    required String productId,
    required DateTime period,
  }) async {
    final json = fx01EsKopiJson();
    if (coffeePriceBump > Decimal.zero) {
      final bump = coffeePriceBump.toDouble();
      json['material_cost'] = (json['material_cost'] as num).toDouble() + bump;
      json['batch_cost'] = (json['batch_cost'] as num).toDouble() + bump;
      json['unit_cost'] = (json['unit_cost'] as num).toDouble() + bump;
    }
    return SupabaseCalculationRepository.mapResultJson(json);
  }
}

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

class _StubProductRepo implements ProductRepository {
  @override
  Future<List<Product>> listProducts({required String workspaceId}) async => [
        Product(
          id: 'prod-aren',
          workspaceId: 'ws-1',
          name: 'Es Kopi Gula Aren',
          isActive: true,
          yieldQty: Decimal.one,
          yieldLabel: 'gelas',
          createdAt: DateTime.utc(2026, 11, 29),
        ),
      ];

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

class _StubReconRepo implements ReconciliationRepository {
  @override
  Future<PeriodReconciliation> getReconciliation({
    required String workspaceId,
    required DateTime period,
  }) async {
    return PeriodReconciliation(
      period: normalizePeriod(period),
      resourceTotal: Decimal.zero,
      allocatedTotal: Decimal.zero,
      unallocatedTotal: Decimal.zero,
      absorbedTotal: Decimal.zero,
      unusedTotal: Decimal.zero,
      activities: const [],
    );
  }
}

Future<void> _pumpApp(
  WidgetTester tester, {
  required _InMemoryHistoryRepo historyRepo,
  required _MutableCalcRepo calcRepo,
  String initialLocation = '/hitung/harga?productId=prod-aren',
  ReportsHubTab initialReportsTab = ReportsHubTab.history,
}) async {
  final router = GoRouter(
    initialLocation: initialLocation,
    routes: [
      GoRoute(
        path: '/hitung/harga',
        builder: (_, s) => PricingScreen(
          initialProductId: s.uri.queryParameters['productId'],
        ),
      ),
      GoRoute(
        path: '/laporan',
        builder: (_, _) => Scaffold(
          body: ReportsHubScreen(initialTab: initialReportsTab),
        ),
        routes: [
          GoRoute(
            path: 'riwayat/:id',
            builder: (_, s) => CalculationDetailScreen(
              calculationId: s.pathParameters['id']!,
            ),
          ),
        ],
      ),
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
        productRepositoryProvider.overrideWithValue(_StubProductRepo()),
        calculationRepositoryProvider.overrideWithValue(calcRepo),
        calculationHistoryRepositoryProvider.overrideWithValue(historyRepo),
        reconciliationRepositoryProvider.overrideWithValue(_StubReconRepo()),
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
  group('Immutable History Flow (US-602)', () {
    testWidgets(
      'saves server-side snapshot -> prompts confirmation on identical outcome (P6-06) -> preserves immutable snapshot even after live cost rises',
      (tester) async {
        final calcRepo = _MutableCalcRepo();
        final historyRepo = _InMemoryHistoryRepo(
          calcRepo: calcRepo,
          roundingStep: 500,
        );

        await _pumpApp(
          tester,
          historyRepo: historyRepo,
          calcRepo: calcRepo,
        );

        // Choose Profit Margin 55% -> FX-01 Rp28.000
        await tester.tap(find.byKey(const Key('pricing_method_margin')));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const Key('pricing_percent_field')),
          '55',
        );
        await tester.pumpAndSettle();

        // Scroll to Save button and save 1st snapshot
        final saveBtn = find.byKey(const Key('pricing_save_button'));
        await tester.scrollUntilVisible(
          saveBtn,
          250,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        await tester.tap(saveBtn);
        await tester.pumpAndSettle();

        expect(historyRepo.saveCalls.length, 1);
        expect(historyRepo.saveCalls.first.keys.toSet(), {
          'p_product',
          'p_period',
          'p_method',
          'p_percent',
        });
        expect(find.byKey(const Key('pricing_saved_banner')), findsOneWidget);

        // Tap Save again with identical parameters -> P6-06 confirmation dialog appears
        // (success banner pushed the button further down)
        await tester.scrollUntilVisible(
          saveBtn,
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        await tester.tap(saveBtn);
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('pricing_duplicate_dialog')), findsOneWidget);

        // Cancel keeps only 1 row
        await tester.tap(find.byKey(const Key('pricing_duplicate_cancel')));
        await tester.pumpAndSettle();
        expect(historyRepo.records.length, 1);

        // Confirm adds 2nd immutable revision without overwriting 1st
        await tester.scrollUntilVisible(
          saveBtn,
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        await tester.tap(saveBtn);
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('pricing_duplicate_confirm')));
        await tester.pumpAndSettle();
        expect(historyRepo.records.length, 2);

        // Simulate live ingredient price increase (+Rp2.000)
        calcRepo.coffeePriceBump = Decimal.fromInt(2000);

        // Open saved detail -> MUST still show frozen Rp12.405 / Rp28.000 and ZERO edit/delete buttons
        final detailBtn = find.byKey(const Key('pricing_open_saved_detail'));
        await tester.scrollUntilVisible(
          detailBtn,
          -150,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        await tester.tap(detailBtn);
        await tester.pumpAndSettle();

        expect(
          tester.widget<Text>(find.byKey(const Key('detail_unit_cost'))).data,
          'Rp12.405',
        );
        expect(
          tester
              .widget<Text>(find.byKey(const Key('detail_suggested_price')))
              .data,
          'Rp28.000',
        );
        expect(find.text('Riwayat Permanen'), findsOneWidget);
        expect(find.text('Hapus'), findsNothing);
        expect(find.text('Ubah'), findsNothing);
      },
    );

    testWidgets(
      'ReportsHubScreen Riwayat tab lists revisions with badges and opens immutable detail on tap',
      (tester) async {
        final calcRepo = _MutableCalcRepo();
        final historyRepo = _InMemoryHistoryRepo(
          calcRepo: calcRepo,
          roundingStep: 500,
        );
        final period = normalizePeriod(DateTime.now());
        await historyRepo.saveCalculation(
          productId: 'prod-aren',
          period: period,
          method: PricingMethod.markup,
          percent: Decimal.fromInt(80),
        );
        await historyRepo.saveCalculation(
          productId: 'prod-aren',
          period: period,
          method: PricingMethod.margin,
          percent: Decimal.fromInt(55),
        );

        await _pumpApp(
          tester,
          historyRepo: historyRepo,
          calcRepo: calcRepo,
          initialLocation: '/laporan',
          initialReportsTab: ReportsHubTab.history,
        );

        expect(find.text('2 RIWAYAT TERSIMPAN'), findsOneWidget);
        expect(find.text('Revisi #2'), findsOneWidget);
        expect(find.text('Revisi #1'), findsOneWidget);

        await tester.tap(find.byKey(const Key('history_item_calc-2')));
        await tester.pumpAndSettle();

        expect(find.text('Detail Riwayat HPP'), findsOneWidget);
        expect(
          tester
              .widget<Text>(find.byKey(const Key('detail_suggested_price')))
              .data,
          'Rp28.000',
        );
      },
    );

    testWidgets(
      'ReportsHubScreen Riwayat tab shows empty state when no snapshots exist',
      (tester) async {
        final calcRepo = _MutableCalcRepo();
        final historyRepo = _InMemoryHistoryRepo(calcRepo: calcRepo);

        await _pumpApp(
          tester,
          historyRepo: historyRepo,
          calcRepo: calcRepo,
          initialLocation: '/laporan',
          initialReportsTab: ReportsHubTab.history,
        );

        expect(find.text('Belum ada riwayat di periode ini'), findsOneWidget);
        expect(find.text('Hitung HPP'), findsOneWidget);
      },
    );
  });
}
