import 'package:allamanda_hpp/core/theme/app_theme.dart';
import 'package:allamanda_hpp/features/auth/data/workspace_repository.dart';
import 'package:allamanda_hpp/features/auth/domain/auth_models.dart';
import 'package:allamanda_hpp/features/auth/presentation/auth_providers.dart';
import 'package:allamanda_hpp/features/calculation/data/calculation_repository.dart';
import 'package:allamanda_hpp/features/calculation/domain/calculation_models.dart';
import 'package:allamanda_hpp/features/calculation/presentation/calculation_providers.dart';
import 'package:allamanda_hpp/features/calculation/presentation/hpp_calculation_screen.dart';
import 'package:allamanda_hpp/features/history/data/calculation_history_repository.dart';
import 'package:allamanda_hpp/features/history/domain/calculation_history_models.dart';
import 'package:allamanda_hpp/features/history/presentation/history_providers.dart';
import 'package:allamanda_hpp/features/pricing/domain/pricing_models.dart';
import 'package:allamanda_hpp/features/pricing/presentation/pricing_screen.dart';
import 'package:allamanda_hpp/features/products/data/product_repository.dart';
import 'package:allamanda_hpp/features/products/domain/product_models.dart';
import 'package:allamanda_hpp/features/products/presentation/product_providers.dart';
import 'package:allamanda_hpp/features/readiness/presentation/readiness_providers.dart';
import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../../helpers/fx01_hpp_json.dart';
import '../../../helpers/stub_readiness_repository.dart';

class _StubWorkspaceRepo implements WorkspaceRepository {
  _StubWorkspaceRepo({
    required Workspace initialWorkspace,
  }) : _workspace = initialWorkspace;

  Workspace _workspace;
  final List<int> updatedSteps = <int>[];

  @override
  Future<List<Workspace>> listMyWorkspaces() async => [_workspace];

  @override
  Future<Workspace> createWorkspace({required String name}) async => _workspace;

  @override
  Future<Workspace> updateCapacityMode({
    required String workspaceId,
    required CapacityMode capacityMode,
  }) async {
    _workspace = Workspace(
      id: _workspace.id,
      name: _workspace.name,
      role: _workspace.role,
      roundingStep: _workspace.roundingStep,
      capacityMode: capacityMode,
      createdAt: _workspace.createdAt,
    );
    return _workspace;
  }

  @override
  Future<Workspace> updateRoundingStep({
    required String workspaceId,
    required int roundingStep,
  }) async {
    updatedSteps.add(roundingStep);
    _workspace = Workspace(
      id: _workspace.id,
      name: _workspace.name,
      role: _workspace.role,
      roundingStep: roundingStep,
      capacityMode: _workspace.capacityMode,
      createdAt: _workspace.createdAt,
    );
    return _workspace;
  }
}

Product _product(String id, String name) => Product(
      id: id,
      workspaceId: 'ws-1',
      name: name,
      isActive: true,
      yieldQty: Decimal.one,
      yieldLabel: 'gelas',
      createdAt: DateTime.utc(2026, 11, 29),
    );

class _StubProductRepo implements ProductRepository {
  @override
  Future<List<Product>> listProducts({required String workspaceId}) async => [
        _product('prod-aren', 'Es Kopi Gula Aren'),
        _product('prod-latte', 'Cafe Latte'),
      ];

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

class _StubCalcRepo implements CalculationRepository {
  @override
  Future<HppResult> calculate({
    required String productId,
    required DateTime period,
  }) async {
    return SupabaseCalculationRepository.mapResultJson(
      productId == 'prod-latte' ? fx01LatteJson() : fx01EsKopiJson(),
    );
  }
}

class _EmptyHistoryRepo implements CalculationHistoryRepository {
  @override
  Future<CalculationRecord> getCalculation({required String id}) =>
      throw UnimplementedError();

  @override
  Future<List<CalculationRecord>> listCalculations({
    required String workspaceId,
    DateTime? period,
    String? productId,
    int limit = 200,
  }) async => const [];

  @override
  Future<String> saveCalculation({
    required String productId,
    required DateTime period,
    required PricingMethod method,
    required Decimal percent,
  }) async => 'calc-stub';
}

Future<void> _pumpPricing(
  WidgetTester tester, {
  required _StubWorkspaceRepo workspaceRepo,
  String initialLocation = '/hitung/harga?productId=prod-aren',
}) async {
  final router = GoRouter(
    initialLocation: initialLocation,
    routes: [
      GoRoute(
        path: '/hitung',
        builder: (_, state) => HppCalculationScreen(
          initialProductId: state.uri.queryParameters['productId'],
        ),
      ),
      GoRoute(
        path: '/hitung/harga',
        builder: (_, state) => PricingScreen(
          initialProductId: state.uri.queryParameters['productId'],
        ),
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
        workspaceRepositoryProvider.overrideWithValue(workspaceRepo),
        productRepositoryProvider.overrideWithValue(_StubProductRepo()),
        calculationRepositoryProvider.overrideWithValue(_StubCalcRepo()),
        calculationHistoryRepositoryProvider.overrideWithValue(
          _EmptyHistoryRepo(),
        ),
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
  group('PricingScreen (US-601)', () {
    testWidgets(
      'computes FX-01 markup 80% -> Rp22.329, margin 55% -> Rp27.567, and owner rounding step 500 -> Rp28.000',
      (tester) async {
        final workspaceRepo = _StubWorkspaceRepo(
          initialWorkspace: Workspace(
            id: 'ws-1',
            name: 'Allamanda Kopi Bintaro',
            role: WorkspaceRole.owner,
            roundingStep: 1,
            capacityMode: CapacityMode.capacity,
            createdAt: DateTime.utc(2026, 11, 29),
          ),
        );

        await _pumpPricing(tester, workspaceRepo: workspaceRepo);

        // Default 50% markup on Rp12.405 -> ceil(18607.5) = Rp18.608
        expect(
          find.descendant(
            of: find.byKey(const Key('pricing_suggested_price')),
            matching: find.text('Rp18.608'),
          ),
          findsNothing,
        );
        expect(
          tester.widget<Text>(find.byKey(const Key('pricing_suggested_price'))).data,
          'Rp18.608',
        );

        // Enter Markup 80% -> Rp22.329
        await tester.enterText(find.byKey(const Key('pricing_percent_field')), '80');
        await tester.pumpAndSettle();
        expect(
          tester.widget<Text>(find.byKey(const Key('pricing_suggested_price'))).data,
          'Rp22.329',
        );

        // Switch to Profit Margin and enter 55% -> Rp27.567 (step 1)
        await tester.tap(find.byKey(const Key('pricing_method_margin')));
        await tester.pumpAndSettle();
        await tester.enterText(find.byKey(const Key('pricing_percent_field')), '55');
        await tester.pumpAndSettle();
        expect(
          tester.widget<Text>(find.byKey(const Key('pricing_suggested_price'))).data,
          'Rp27.567',
        );

        // Owner selects rounding step Rp500 -> persists via WorkspaceRepository -> Rp28.000
        await tester.scrollUntilVisible(
          find.byKey(const Key('pricing_step_500')),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('pricing_step_500')));
        await tester.pumpAndSettle();

        expect(workspaceRepo.updatedSteps, [500]);
        await tester.scrollUntilVisible(
          find.byKey(const Key('pricing_suggested_price')),
          -200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        expect(
          tester.widget<Text>(find.byKey(const Key('pricing_suggested_price'))).data,
          'Rp28.000',
        );
        await tester.scrollUntilVisible(
          find.byKey(const Key('pricing_profit_row')),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        expect(
          find.descendant(
            of: find.byKey(const Key('pricing_profit_row')),
            matching: find.text('Rp15.595'),
          ),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'rejects margin >= 100% and negative percent with inline validation banners',
      (tester) async {
        final workspaceRepo = _StubWorkspaceRepo(
          initialWorkspace: Workspace(
            id: 'ws-1',
            name: 'Allamanda Kopi Bintaro',
            role: WorkspaceRole.owner,
            roundingStep: 500,
            capacityMode: CapacityMode.capacity,
            createdAt: DateTime.utc(2026, 11, 29),
          ),
        );

        await _pumpPricing(tester, workspaceRepo: workspaceRepo);

        await tester.tap(find.byKey(const Key('pricing_method_margin')));
        await tester.pumpAndSettle();
        await tester.enterText(find.byKey(const Key('pricing_percent_field')), '100');
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('pricing_error_banner')), findsOneWidget);
        expect(find.text('Margin harus di bawah 100 persen'), findsOneWidget);
        expect(
          tester.widget<Text>(find.byKey(const Key('pricing_suggested_price'))).data,
          '—',
        );

        await tester.enterText(find.byKey(const Key('pricing_percent_field')), '-5');
        await tester.pumpAndSettle();
        expect(find.text('Persentase tidak boleh negatif'), findsOneWidget);
      },
    );

    testWidgets(
      'admin role sees read-only rounding step without owner edit buttons',
      (tester) async {
        final workspaceRepo = _StubWorkspaceRepo(
          initialWorkspace: Workspace(
            id: 'ws-1',
            name: 'Allamanda Kopi Bintaro',
            role: WorkspaceRole.admin,
            roundingStep: 500,
            capacityMode: CapacityMode.capacity,
            createdAt: DateTime.utc(2026, 11, 29),
          ),
        );

        await _pumpPricing(tester, workspaceRepo: workspaceRepo);

        await tester.scrollUntilVisible(
          find.byKey(const Key('pricing_step_readonly')),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('pricing_step_readonly')), findsOneWidget);
        expect(find.byKey(const Key('pricing_step_500')), findsNothing);
        expect(find.textContaining('Rp500'), findsWidgets);
      },
    );

    testWidgets(
      'CTA on HppCalculationScreen navigates to PricingScreen for the active product',
      (tester) async {
        final workspaceRepo = _StubWorkspaceRepo(
          initialWorkspace: Workspace(
            id: 'ws-1',
            name: 'Allamanda Kopi Bintaro',
            role: WorkspaceRole.owner,
            roundingStep: 500,
            capacityMode: CapacityMode.capacity,
            createdAt: DateTime.utc(2026, 11, 29),
          ),
        );

        await _pumpPricing(
          tester,
          workspaceRepo: workspaceRepo,
          initialLocation: '/hitung',
        );

        final cta = find.byKey(const Key('hpp_to_pricing_button'));
        await tester.scrollUntilVisible(
          cta,
          250,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        await tester.tap(cta);
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('pricing_suggested_price')), findsOneWidget);
      },
    );
  });
}
