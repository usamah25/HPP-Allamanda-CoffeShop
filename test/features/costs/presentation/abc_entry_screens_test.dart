import 'package:allamanda_hpp/core/theme/app_theme.dart';
import 'package:allamanda_hpp/features/activities/data/activity_repository.dart';
import 'package:allamanda_hpp/features/activities/domain/activity_models.dart';
import 'package:allamanda_hpp/features/activities/presentation/activities_screen.dart';
import 'package:allamanda_hpp/features/activities/presentation/activity_providers.dart';
import 'package:allamanda_hpp/features/auth/domain/auth_models.dart';
import 'package:allamanda_hpp/features/auth/presentation/auth_providers.dart';
import 'package:allamanda_hpp/features/costs/data/cost_repository.dart';
import 'package:allamanda_hpp/features/costs/domain/cost_models.dart';
import 'package:allamanda_hpp/features/costs/presentation/cost_providers.dart';
import 'package:allamanda_hpp/features/costs/presentation/resource_allocation_screen.dart';
import 'package:allamanda_hpp/features/costs/presentation/resource_cost_form_screen.dart';
import 'package:allamanda_hpp/features/readiness/presentation/readiness_providers.dart';
import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../../helpers/stub_readiness_repository.dart';

final _testWorkspace = Workspace(
  id: 'ws-1',
  name: 'Allamanda Kopi Bintaro',
  role: WorkspaceRole.owner,
  roundingStep: 1,
  capacityMode: CapacityMode.capacity,
  createdAt: DateTime.utc(2026, 11, 29),
);

class _FakeActivityRepository implements ActivityRepository {
  _FakeActivityRepository({
    List<Activity>? initial,
    Map<String, ActivityDependencyCounts>? dependencies,
  })  : _items = List.of(initial ?? const []),
        _deps = Map.of(dependencies ?? const {});

  final List<Activity> _items;
  final Map<String, ActivityDependencyCounts> _deps;
  int deleteCalls = 0;

  @override
  Future<List<Activity>> listActivities({required String workspaceId}) async =>
      List.unmodifiable(_items);

  @override
  Future<Activity> createActivity({
    required String workspaceId,
    required ActivityInput input,
  }) async {
    final created = Activity(
      id: 'act-${_items.length + 1}',
      workspaceId: workspaceId,
      name: input.name.trim(),
      costClass: input.costClass,
      driverName: input.driverName.trim(),
    );
    _items.add(created);
    return created;
  }

  @override
  Future<Activity> updateActivity({
    required String id,
    required ActivityInput input,
  }) async {
    final idx = _items.indexWhere((a) => a.id == id);
    final updated = Activity(
      id: id,
      workspaceId: _items[idx].workspaceId,
      name: input.name.trim(),
      costClass: input.costClass,
      driverName: input.driverName.trim(),
    );
    _items[idx] = updated;
    return updated;
  }

  @override
  Future<ActivityDependencyCounts> getDependencies({
    required String activityId,
  }) async =>
      _deps[activityId] ??
      const ActivityDependencyCounts(
        allocationsCount: 0,
        usagesCount: 0,
        capacitiesCount: 0,
      );

  @override
  Future<void> deleteActivity({required String id}) async {
    final deps = await getDependencies(activityId: id);
    if (deps.hasDependencies) {
      throw SupabaseActivityRepository.buildBlockedDeleteFailure(deps);
    }
    deleteCalls++;
    _items.removeWhere((a) => a.id == id);
  }
}

class _FakeCostRepository implements CostRepository {
  _FakeCostRepository({List<ResourceCost>? initial})
      : _items = List.of(initial ?? const []);

  final List<ResourceCost> _items;
  ResourceCostInput? lastCreatedInput;
  List<AllocationDraftItem>? lastSavedAllocations;
  String? lastSavedCostId;

  @override
  Future<List<ResourceCost>> listResourceCosts({
    required String workspaceId,
    required DateTime period,
  }) async =>
      List.unmodifiable(_items);

  @override
  Future<ResourceCost> getResourceCost({required String id}) async =>
      _items.firstWhere((c) => c.id == id);

  @override
  Future<ResourceCost> createResourceCost({
    required String workspaceId,
    required DateTime period,
    required ResourceCostInput input,
  }) async {
    SupabaseCostRepository.buildWritePayload(input);
    lastCreatedInput = input;
    final created = ResourceCost(
      id: 'rc-${_items.length + 1}',
      workspaceId: workspaceId,
      period: period,
      name: input.name.trim(),
      amount: input.amount,
      isEstimate: input.isEstimate,
      sourceNote: input.sourceNote.trim(),
    );
    _items.add(created);
    return created;
  }

  @override
  Future<ResourceCost> updateResourceCost({
    required String id,
    required ResourceCostInput input,
  }) async {
    SupabaseCostRepository.buildWritePayload(input);
    final idx = _items.indexWhere((c) => c.id == id);
    final old = _items[idx];
    final updated = ResourceCost(
      id: old.id,
      workspaceId: old.workspaceId,
      period: old.period,
      name: input.name.trim(),
      amount: input.amount,
      isEstimate: input.isEstimate,
      sourceNote: input.sourceNote.trim(),
      allocations: old.allocations,
    );
    _items[idx] = updated;
    return updated;
  }

  @override
  Future<void> deleteResourceCost({required String id}) async {
    _items.removeWhere((c) => c.id == id);
  }

  @override
  Future<void> saveAllocations({
    required String resourceCostId,
    required List<AllocationDraftItem> items,
  }) async {
    AllocationMath.buildRpcItems(items);
    lastSavedCostId = resourceCostId;
    lastSavedAllocations = List.unmodifiable(items);
  }
}

void main() {
  group('ActivitiesScreen (US-402)', () {
    testWidgets('adds activity, blocks deletion when dependencies exist, and deletes unused activity', (
      tester,
    ) async {
      final actRepo = _FakeActivityRepository(
        initial: const [
          Activity(
            id: 'act-used',
            workspaceId: 'ws-1',
            name: 'Mesin kopi',
            costClass: CostClass.overhead,
            driverName: 'shot espresso',
          ),
          Activity(
            id: 'act-free',
            workspaceId: 'ws-1',
            name: 'Pengemasan',
            costClass: CostClass.labor,
            driverName: 'unit kemasan',
          ),
        ],
        dependencies: const {
          'act-used': ActivityDependencyCounts(
            allocationsCount: 1,
            usagesCount: 2,
            capacitiesCount: 1,
          ),
        },
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            activeWorkspaceProvider.overrideWithValue(_testWorkspace),
            activityRepositoryProvider.overrideWithValue(actRepo),
            readinessRepositoryProvider.overrideWithValue(StubReadinessRepository()),
          ],
          child: MaterialApp(
            theme: AppTheme.light(useGoogleFonts: false),
            home: const ActivitiesScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // 1. Add a new activity
      await tester.tap(find.byKey(const Key('activity_add_button')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('activity_name_field')),
        'Pembuatan minuman',
      );
      await tester.enterText(
        find.byKey(const Key('activity_driver_field')),
        'menit barista',
      );
      await tester.tap(find.byKey(const Key('activity_save_button')));
      await tester.pumpAndSettle();

      expect(find.text('Pembuatan minuman'), findsOneWidget);

      // 2. Attempt to delete activity with dependencies -> blocked, zero delete call
      await tester.tap(find.byKey(const Key('activity_delete_act-used')));
      await tester.pumpAndSettle();

      expect(
        find.text('Ubah atau hapus alokasi/pemakaian aktivitas ini terlebih dahulu.'),
        findsOneWidget,
      );
      expect(
        find.textContaining('1 alokasi biaya, 2 pemakaian menu, 1 data kapasitas'),
        findsOneWidget,
      );
      expect(actRepo.deleteCalls, 0);

      // 3. Delete unused activity -> confirmation dialog -> succeeds
      final deleteFreeFinder = find.byKey(const Key('activity_delete_act-free'));
      await tester.ensureVisible(deleteFreeFinder);
      await tester.tap(deleteFreeFinder);
      await tester.pumpAndSettle();

      expect(find.text('Hapus aktivitas?'), findsOneWidget);
      await tester.tap(find.byKey(const Key('activity_delete_confirm_button')));
      await tester.pumpAndSettle();

      expect(actRepo.deleteCalls, 1);
      expect(find.text('Pengemasan'), findsNothing);
    });
  });

  group('ResourceCostFormScreen & ResourceAllocationScreen (US-403)', () {
    testWidgets('ResourceCostFormScreen enforces D-19 source note and quick chip selection', (
      tester,
    ) async {
      final costRepo = _FakeCostRepository();
      final router = GoRouter(
        initialLocation: '/form',
        routes: [
          GoRoute(
            path: '/',
            builder: (_, _) => const Scaffold(body: Text('LIST')),
            routes: [
              GoRoute(
                path: 'form',
                builder: (_, _) => const ResourceCostFormScreen(),
              ),
            ],
          ),
        ],
      );
      addTearDown(router.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            activeWorkspaceProvider.overrideWithValue(_testWorkspace),
            costRepositoryProvider.overrideWithValue(costRepo),
            readinessRepositoryProvider.overrideWithValue(StubReadinessRepository()),
          ],
          child: MaterialApp.router(
            theme: AppTheme.light(useGoogleFonts: false),
            routerConfig: router,
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(find.byKey(const Key('cost_name_field')), 'Listrik');
      await tester.enterText(find.byKey(const Key('cost_amount_field')), '1.500.000');

      // Submit without source_note -> blocked by D-19 validation even for Estimasi
      final scrollable = find.byType(Scrollable).first;
      final submitFinder = find.byKey(const Key('cost_submit_button'));
      await tester.scrollUntilVisible(submitFinder, 200, scrollable: scrollable);
      await tester.ensureVisible(submitFinder);
      await tester.pumpAndSettle();
      await tester.tap(submitFinder);
      await tester.pumpAndSettle();
      expect(costRepo.lastCreatedInput, isNull);
      expect(find.textContaining('Catatan sumber wajib diisi'), findsOneWidget);

      // Tap quick chip "Tagihan" -> populates source_note and submits cleanly
      final chipFinder = find.byKey(const Key('source_chip_Tagihan'));
      await tester.scrollUntilVisible(chipFinder, -200, scrollable: scrollable);
      await tester.ensureVisible(chipFinder);
      await tester.pumpAndSettle();
      await tester.tap(chipFinder);
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(submitFinder, 200, scrollable: scrollable);
      await tester.ensureVisible(submitFinder);
      await tester.pumpAndSettle();
      await tester.tap(submitFinder);
      await tester.pumpAndSettle();

      expect(costRepo.lastCreatedInput?.name, 'Listrik');
      expect(costRepo.lastCreatedInput?.amount, Decimal.parse('1500000'));
      expect(costRepo.lastCreatedInput?.sourceNote, 'Tagihan');
    });

    testWidgets(
      'ResourceAllocationScreen auto-balances last row, disables Save when != 100%, and saves atomically',
      (tester) async {
        final actRepo = _FakeActivityRepository(
          initial: const [
            Activity(
              id: 'act-1',
              workspaceId: 'ws-1',
              name: 'Mesin kopi',
              costClass: CostClass.overhead,
              driverName: 'shot espresso',
            ),
            Activity(
              id: 'act-2',
              workspaceId: 'ws-1',
              name: 'Persiapan bahan',
              costClass: CostClass.labor,
              driverName: 'menit kerja',
            ),
          ],
        );
        final costRepo = _FakeCostRepository(
          initial: [
            ResourceCost(
              id: 'rc-1',
              workspaceId: 'ws-1',
              period: DateTime.utc(2026, 4, 1),
              name: 'Listrik',
              amount: Decimal.parse('1500000'),
              isEstimate: true,
              sourceNote: 'Tagihan',
            ),
          ],
        );

        final router = GoRouter(
          initialLocation: '/alloc',
          routes: [
            GoRoute(
              path: '/',
              builder: (_, _) => const Scaffold(body: Text('DONE')),
              routes: [
                GoRoute(
                  path: 'alloc',
                  builder: (_, _) =>
                      const ResourceAllocationScreen(resourceCostId: 'rc-1'),
                ),
              ],
            ),
          ],
        );
        addTearDown(router.dispose);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              activeWorkspaceProvider.overrideWithValue(_testWorkspace),
              activityRepositoryProvider.overrideWithValue(actRepo),
              costRepositoryProvider.overrideWithValue(costRepo),
              readinessRepositoryProvider
                  .overrideWithValue(StubReadinessRepository()),
            ],
            child: MaterialApp.router(
              theme: AppTheme.light(useGoogleFonts: false),
              routerConfig: router,
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Starts with 1 row at 100%
        expect(find.text('Total 100%'), findsOneWidget);

        // Add 2nd row -> auto-splits 50 / 50
        final addRowBtn = find.byKey(const Key('allocation_add_row_button'));
        await tester.ensureVisible(addRowBtn);
        await tester.tap(addRowBtn);
        await tester.pumpAndSettle();

        // Change row 0 to 80 -> row 1 auto-computes 20 -> Total 100% & Save enabled
        await tester.enterText(find.byKey(const Key('allocation_pct_0')), '80');
        await tester.pumpAndSettle();
        final row1Field = tester.widget<TextFormField>(
          find.byKey(const Key('allocation_pct_1')),
        );
        expect(row1Field.controller?.text, '20');
        expect(find.text('Total 100%'), findsOneWidget);

        // Manually change last row to 10 -> Total 90% (red) & Save button disabled
        await tester.enterText(find.byKey(const Key('allocation_pct_1')), '10');
        await tester.pumpAndSettle();
        expect(find.text('Total 90%'), findsOneWidget);

        final saveBtnFinder = find.byKey(const Key('allocation_save_button'));
        await tester.ensureVisible(saveBtnFinder);
        final disabledBtn = tester.widget<ElevatedButton>(
          find.descendant(
            of: saveBtnFinder,
            matching: find.byType(ElevatedButton),
          ),
        );
        expect(disabledBtn.onPressed, isNull);

        // Fix last row back to 20 -> Total 100% -> Save enabled & invokes saveAllocations
        await tester.enterText(find.byKey(const Key('allocation_pct_1')), '20');
        await tester.pumpAndSettle();
        expect(find.text('Total 100%'), findsOneWidget);

        await tester.ensureVisible(saveBtnFinder);
        await tester.tap(saveBtnFinder);
        await tester.pumpAndSettle();

        expect(costRepo.lastSavedCostId, 'rc-1');
        expect(costRepo.lastSavedAllocations?.length, 2);
        expect(costRepo.lastSavedAllocations?[0].activityId, 'act-1');
        expect(costRepo.lastSavedAllocations?[0].sharePct, Decimal.parse('80'));
        expect(costRepo.lastSavedAllocations?[1].activityId, 'act-2');
        expect(costRepo.lastSavedAllocations?[1].sharePct, Decimal.parse('20'));
      },
    );
  });
}
