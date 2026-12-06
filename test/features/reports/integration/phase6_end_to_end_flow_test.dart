import 'dart:typed_data';

import 'package:allamanda_hpp/core/period/period_provider.dart';
import 'package:allamanda_hpp/core/theme/app_theme.dart';
import 'package:allamanda_hpp/features/auth/data/workspace_repository.dart';
import 'package:allamanda_hpp/features/auth/domain/auth_models.dart';
import 'package:allamanda_hpp/features/auth/presentation/auth_providers.dart';
import 'package:allamanda_hpp/features/calculation/data/calculation_repository.dart';
import 'package:allamanda_hpp/features/calculation/domain/calculation_models.dart';
import 'package:allamanda_hpp/features/calculation/presentation/calculation_providers.dart';
import 'package:allamanda_hpp/features/calculation/presentation/hpp_calculation_screen.dart';
import 'package:allamanda_hpp/features/expenses/presentation/expense_providers.dart';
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
import 'package:allamanda_hpp/features/reports/data/report_file_exporter.dart';
import 'package:allamanda_hpp/features/reports/presentation/report_export_providers.dart';
import 'package:allamanda_hpp/features/reports/presentation/reports_hub_screen.dart';
import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../../helpers/fx01_hpp_json.dart';
import '../../../helpers/stub_readiness_repository.dart';
import '../../expenses/fake_expense_repository.dart';

class _E2eWorkspaceRepo implements WorkspaceRepository {
  Workspace _ws = Workspace(
    id: 'ws-1',
    name: 'Allamanda Kopi Bintaro',
    role: WorkspaceRole.owner,
    roundingStep: 1,
    capacityMode: CapacityMode.capacity,
    createdAt: DateTime.utc(2026, 11, 29),
  );

  int get currentStep => _ws.roundingStep;

  @override
  Future<List<Workspace>> listMyWorkspaces() async => [_ws];

  @override
  Future<Workspace> createWorkspace({required String name}) async => _ws;

  @override
  Future<Workspace> updateCapacityMode({
    required String workspaceId,
    required CapacityMode capacityMode,
  }) async {
    _ws = Workspace(
      id: _ws.id,
      name: _ws.name,
      role: _ws.role,
      roundingStep: _ws.roundingStep,
      capacityMode: capacityMode,
      createdAt: _ws.createdAt,
    );
    return _ws;
  }

  @override
  Future<Workspace> updateRoundingStep({
    required String workspaceId,
    required int roundingStep,
  }) async {
    _ws = Workspace(
      id: _ws.id,
      name: _ws.name,
      role: _ws.role,
      roundingStep: roundingStep,
      capacityMode: _ws.capacityMode,
      createdAt: _ws.createdAt,
    );
    return _ws;
  }
}

class _E2eProductRepo implements ProductRepository {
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

class _E2eCalcRepo implements CalculationRepository {
  int liveCoffeeBump = 0;

  @override
  Future<HppResult> calculate({
    required String productId,
    required DateTime period,
  }) async {
    final json = fx01EsKopiJson();
    if (liveCoffeeBump > 0) {
      json['material_cost'] = (json['material_cost'] as num).toDouble() + liveCoffeeBump;
      json['batch_cost'] = (json['batch_cost'] as num).toDouble() + liveCoffeeBump;
      json['unit_cost'] = (json['unit_cost'] as num).toDouble() + liveCoffeeBump;
    }
    return SupabaseCalculationRepository.mapResultJson(json);
  }
}

class _E2eHistoryRepo implements CalculationHistoryRepository {
  _E2eHistoryRepo({
    required this.workspaceRepo,
    required this.calcRepo,
    required List<CalculationRecord> initialRecords,
  }) : records = List<CalculationRecord>.from(initialRecords);

  final _E2eWorkspaceRepo workspaceRepo;
  final _E2eCalcRepo calcRepo;
  final List<CalculationRecord> records;
  int _seq = 10;

  @override
  Future<String> saveCalculation({
    required String productId,
    required DateTime period,
    required PricingMethod method,
    required Decimal percent,
  }) async {
    final hpp = await calcRepo.calculate(productId: productId, period: period);
    final step = workspaceRepo.currentStep;
    final suggestion = PricingMath.suggest(
      unitCost: hpp.unitCost,
      method: method,
      percent: percent,
      roundingStep: step,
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
        calculatedAt: DateTime.utc(period.year, period.month, 2, 10, _seq),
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
        suggestedPrice: suggestion.suggestedPrice,
        formulaVersion: hpp.formulaVersion,
        ingredients: hpp.ingredients,
        activities: hpp.activities,
        warnings: hpp.warnings,
        pricingSnapshot: CalculationPricingSnapshot(
          method: method,
          percent: percent,
          rawPrice: suggestion.rawPrice,
          roundingStep: step,
          suggestedPrice: suggestion.suggestedPrice,
          profitPerUnit: suggestion.profitPerUnit,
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
      if (period != null &&
          (r.period.year != period.year || r.period.month != period.month)) {
        return false;
      }
      if (productId != null && r.productId != productId) return false;
      return true;
    }).toList(growable: false);
  }

  @override
  Future<CalculationRecord> getCalculation({required String id}) async =>
      records.firstWhere((r) => r.id == id);
}

class _E2eReconRepo implements ReconciliationRepository {
  @override
  Future<PeriodReconciliation> getReconciliation({
    required String workspaceId,
    required DateTime period,
  }) async => PeriodReconciliation(
        period: normalizePeriod(period),
        resourceTotal: Decimal.fromInt(10000000),
        allocatedTotal: Decimal.fromInt(10000000),
        unallocatedTotal: Decimal.zero,
        absorbedTotal: Decimal.fromInt(8800000),
        unusedTotal: Decimal.fromInt(1200000),
        activities: const [],
      );
}

class _E2eExporter implements ReportFileExporter {
  final List<({String filename, Uint8List bytes})> pdfs = [];
  final List<({String filename, Uint8List bytes})> excels = [];

  @override
  Future<void> exportPdf({
    required Uint8List bytes,
    required String filename,
  }) async => pdfs.add((filename: filename, bytes: bytes));

  @override
  Future<void> exportExcel({
    required Uint8List bytes,
    required String filename,
  }) async => excels.add((filename: filename, bytes: bytes));
}

void main() {
  testWidgets(
    'Phase 6 End-to-End: Hitung HPP -> Harga Jual (margin 55%, step 500 = Rp28.000) -> Simpan -> live price rises -> Snapshot Detail immutable + PDF/Excel export -> Reports Hub charts + Period PDF/Excel export',
    (tester) async {
      final nowPeriod = normalizePeriod(DateTime.now());
      final prevPeriod = DateTime(nowPeriod.year, nowPeriod.month - 1, 1);

      final wsRepo = _E2eWorkspaceRepo();
      final calcRepo = _E2eCalcRepo();
      final exporter = _E2eExporter();

      // Seed one prior-month snapshot so monthly LineChart renders multi-period trend
      final prevSnapshot = CalculationRecord(
        id: 'calc-prev',
        workspaceId: 'ws-1',
        productId: 'prod-aren',
        productName: 'Es Kopi Gula Aren',
        period: prevPeriod,
        calculatedAt: DateTime.utc(prevPeriod.year, prevPeriod.month, 15, 9, 0),
        createdBy: 'u-1',
        yieldQty: Decimal.one,
        materialCost: Decimal.fromInt(10615),
        laborCost: Decimal.fromInt(950),
        overheadCost: Decimal.fromInt(340),
        totalCost: Decimal.fromInt(11905),
        unitCost: Decimal.fromInt(11905),
        capacityMode: CapacityMode.capacity,
        pricingMethod: PricingMethod.margin,
        pricingPercent: Decimal.fromInt(55),
        suggestedPrice: Decimal.fromInt(26500),
        formulaVersion: 1,
        ingredients: const [],
        activities: const [],
        warnings: const [],
      );
      final historyRepo = _E2eHistoryRepo(
        workspaceRepo: wsRepo,
        calcRepo: calcRepo,
        initialRecords: [prevSnapshot],
      );

      late final GoRouter router;
      router = GoRouter(
        initialLocation: '/hitung',
        routes: [
          GoRoute(
            path: '/hitung',
            builder: (_, s) => HppCalculationScreen(
              initialProductId: s.uri.queryParameters['productId'],
            ),
          ),
          GoRoute(
            path: '/hitung/harga',
            builder: (_, s) => PricingScreen(
              initialProductId: s.uri.queryParameters['productId'],
            ),
          ),
          GoRoute(
            path: '/laporan',
            builder: (_, _) => const Scaffold(body: ReportsHubScreen()),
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
            workspaceRepositoryProvider.overrideWithValue(wsRepo),
            productRepositoryProvider.overrideWithValue(_E2eProductRepo()),
            calculationRepositoryProvider.overrideWithValue(calcRepo),
            calculationHistoryRepositoryProvider.overrideWithValue(historyRepo),
            reconciliationRepositoryProvider.overrideWithValue(_E2eReconRepo()),
            expenseRepositoryProvider.overrideWithValue(FakeExpenseRepository()),
            readinessRepositoryProvider.overrideWithValue(
              StubReadinessRepository(),
            ),
            reportFileExporterProvider.overrideWithValue(exporter),
          ],
          child: MaterialApp.router(
            theme: AppTheme.light(useGoogleFonts: false),
            routerConfig: router,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // 1. Hitung HPP shows FX-01 Rp12.405 -> tap Tentukan Harga Jual
      expect(find.text('Rp12.405'), findsOneWidget);
      final toPricing = find.byKey(const Key('hpp_to_pricing_button'));
      await tester.scrollUntilVisible(
        toPricing,
        250,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(toPricing);
      await tester.pumpAndSettle();

      // 2. Select Profit Margin 55% + Owner step Rp500 -> Rp28.000
      await tester.tap(find.byKey(const Key('pricing_method_margin')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('pricing_percent_field')), '55');
      await tester.pumpAndSettle();
      final step500 = find.byKey(const Key('pricing_step_500'));
      await tester.scrollUntilVisible(
        step500,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(step500);
      await tester.pumpAndSettle();
      expect(wsRepo.currentStep, 500);

      // 3. Save to immutable history
      final saveBtn = find.byKey(const Key('pricing_save_button'));
      await tester.scrollUntilVisible(
        saveBtn,
        250,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(saveBtn);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('pricing_saved_banner')), findsOneWidget);

      // 4. Live ingredient price increases (+Rp2.500), then open saved detail
      calcRepo.liveCoffeeBump = 2500;
      final openDetail = find.byKey(const Key('pricing_open_saved_detail'));
      await tester.scrollUntilVisible(
        openDetail,
        -150,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(openDetail);
      await tester.pumpAndSettle();

      // Saved snapshot remains frozen at Rp12.405 / Rp28.000
      expect(
        tester.widget<Text>(find.byKey(const Key('detail_unit_cost'))).data,
        'Rp12.405',
      );
      expect(
        tester.widget<Text>(find.byKey(const Key('detail_suggested_price'))).data,
        'Rp28.000',
      );

      // 5. Export Single Snapshot PDF & Excel from detail screen
      final snapPdf = find.byKey(const Key('export_snapshot_pdf_button'));
      await tester.scrollUntilVisible(
        snapPdf,
        250,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(snapPdf);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('export_snapshot_excel_button')));
      await tester.pumpAndSettle();
      expect(exporter.pdfs.length, 1);
      expect(exporter.excels.length, 1);

      // 6. Navigate to Reports Hub -> Analisis -> verify charts + Period PDF/Excel export
      router.go('/laporan');
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('reports_tab_analytics')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('cost_composition_chart')), findsOneWidget);
      await tester.tap(find.byKey(const Key('export_period_pdf_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('export_period_excel_button')));
      await tester.pumpAndSettle();
      expect(exporter.pdfs.length, 2);
      expect(exporter.excels.length, 2);

      await tester.scrollUntilVisible(
        find.byKey(const Key('monthly_trend_chart')),
        250,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('monthly_trend_chart')), findsOneWidget);
    },
  );
}
