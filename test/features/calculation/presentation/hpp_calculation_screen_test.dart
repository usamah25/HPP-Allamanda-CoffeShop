import 'package:allamanda_hpp/core/errors/app_failure.dart';
import 'package:allamanda_hpp/core/theme/app_theme.dart';
import 'package:allamanda_hpp/features/auth/domain/auth_models.dart';
import 'package:allamanda_hpp/features/auth/presentation/auth_providers.dart';
import 'package:allamanda_hpp/features/calculation/data/calculation_repository.dart';
import 'package:allamanda_hpp/features/calculation/domain/calculation_models.dart';
import 'package:allamanda_hpp/features/calculation/presentation/calculation_providers.dart';
import 'package:allamanda_hpp/features/calculation/presentation/hpp_calculation_screen.dart';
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

Workspace _workspace(CapacityMode mode) => Workspace(
      id: 'ws-1',
      name: 'Allamanda Kopi Bintaro',
      role: WorkspaceRole.owner,
      roundingStep: 1,
      capacityMode: mode,
      createdAt: DateTime.utc(2026, 11, 29),
    );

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
  _StubCalcRepo({this.failure});

  final AppFailure? failure;
  final calls = <String>[];

  @override
  Future<HppResult> calculate({
    required String productId,
    required DateTime period,
  }) async {
    calls.add(productId);
    if (failure != null) throw failure!;
    return SupabaseCalculationRepository.mapResultJson(
      productId == 'prod-latte' ? fx01LatteJson() : fx01EsKopiJson(),
    );
  }
}

Future<void> _pump(
  WidgetTester tester, {
  required _StubCalcRepo calcRepo,
  CapacityMode mode = CapacityMode.capacity,
}) async {
  final router = GoRouter(
    initialLocation: '/hitung',
    routes: [
      GoRoute(path: '/hitung', builder: (_, _) => const HppCalculationScreen()),
      GoRoute(
        path: '/resep/menu/:id/resep',
        builder: (_, s) => Text('RECIPE_${s.pathParameters['id']}'),
      ),
      GoRoute(path: '/abc/kapasitas', builder: (_, _) => const Text('CAPACITY_SCREEN')),
      GoRoute(path: '/abc/volume', builder: (_, _) => const Text('VOLUME_SCREEN')),
      GoRoute(path: '/abc/sumber-daya', builder: (_, _) => const Text('COST_SCREEN')),
    ],
  );
  addTearDown(router.dispose);

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        activeWorkspaceProvider.overrideWithValue(_workspace(mode)),
        productRepositoryProvider.overrideWithValue(_StubProductRepo()),
        calculationRepositoryProvider.overrideWithValue(calcRepo),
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
  group('HppCalculationScreen (US-502)', () {
    testWidgets('shows FX-01 Es Kopi Rp12.405 with component split and transparent sentences, then Cafe Latte Rp20.353', (
      tester,
    ) async {
      final calcRepo = _StubCalcRepo();
      await _pump(tester, calcRepo: calcRepo);

      expect(find.text('Rp12.405'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const Key('hpp_component_material')),
          matching: find.text('Rp11.115'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('hpp_component_labor')),
          matching: find.text('Rp950'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('hpp_component_overhead')),
          matching: find.text('Rp340'),
        ),
        findsOneWidget,
      );
      expect(find.text('18 g × Rp300/g = Rp5.400'), findsOneWidget);
      expect(find.text('Rp300/shot espresso × 1 = Rp300'), findsOneWidget);
      expect(find.byKey(const Key('hpp_warning')), findsNothing);

      await tester.tap(find.byKey(const Key('hpp_product_selector')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cafe Latte').last);
      await tester.pumpAndSettle();

      expect(calcRepo.calls, containsAll(['prod-aren', 'prod-latte']));
      expect(find.text('Rp20.353'), findsOneWidget);
      expect(find.text('10 ml ÷ (100% − 5%) × Rp120/ml = Rp1.263'), findsOneWidget);
      // non-blocking server warning is shown verbatim
      expect(find.text('Pemakaian driver melebihi kapasitas pada: Mesin kopi'), findsOneWidget);
    });

    testWidgets('fail-loudly: empty recipe is shown verbatim with a button to the recipe editor', (
      tester,
    ) async {
      await _pump(
        tester,
        calcRepo: _StubCalcRepo(
          failure: const ValidationFailure(message: 'Resep minimal 1 bahan baku'),
        ),
      );

      expect(find.text('Resep minimal 1 bahan baku'), findsOneWidget);
      expect(find.byKey(const Key('hpp_unit_cost')), findsNothing);
      expect(find.text('Lengkapi Resep'), findsOneWidget);

      await tester.tap(find.byKey(const Key('hpp_fix_button')));
      await tester.pumpAndSettle();
      expect(find.text('RECIPE_prod-aren'), findsOneWidget);
    });

    testWidgets('fail-loudly: missing driver data sends user to capacity (mode capacity)', (
      tester,
    ) async {
      await _pump(
        tester,
        calcRepo: _StubCalcRepo(
          failure: const ValidationFailure(
            message:
                'Kapasitas atau volume driver belum diisi untuk aktivitas: Mesin kopi (periode 2026-04-01)',
          ),
        ),
      );

      expect(find.text('Isi Kapasitas Driver'), findsOneWidget);
      await tester.tap(find.byKey(const Key('hpp_fix_button')));
      await tester.pumpAndSettle();
      expect(find.text('CAPACITY_SCREEN'), findsOneWidget);
    });

    testWidgets('fail-loudly: missing driver data sends user to volume (mode absorb_all)', (
      tester,
    ) async {
      await _pump(
        tester,
        mode: CapacityMode.absorbAll,
        calcRepo: _StubCalcRepo(
          failure: const ValidationFailure(
            message:
                'Kapasitas atau volume driver belum diisi untuk aktivitas: Mesin kopi (periode 2026-04-01)',
          ),
        ),
      );

      expect(find.text('Isi Volume Produksi'), findsOneWidget);
      await tester.tap(find.byKey(const Key('hpp_fix_button')));
      await tester.pumpAndSettle();
      expect(find.text('VOLUME_SCREEN'), findsOneWidget);
    });

    testWidgets('unallocated costs failure offers allocation screen and retry', (tester) async {
      await _pump(
        tester,
        calcRepo: _StubCalcRepo(
          failure: const ValidationFailure(
            message:
                'Ada biaya sumber daya periode 2026-04-01 yang belum dialokasikan ke aktivitas',
          ),
        ),
      );

      expect(find.text('Atur Alokasi 100%'), findsOneWidget);
      expect(find.byKey(const Key('hpp_retry_button')), findsOneWidget);
      await tester.tap(find.byKey(const Key('hpp_fix_button')));
      await tester.pumpAndSettle();
      expect(find.text('COST_SCREEN'), findsOneWidget);
    });
  });
}
