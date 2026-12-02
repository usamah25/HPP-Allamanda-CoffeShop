import 'dart:typed_data';

import 'package:allamanda_hpp/core/theme/app_theme.dart';
import 'package:allamanda_hpp/features/abc_inputs/data/abc_input_repository.dart';
import 'package:allamanda_hpp/features/abc_inputs/domain/abc_input_models.dart';
import 'package:allamanda_hpp/features/abc_inputs/presentation/abc_input_providers.dart';
import 'package:allamanda_hpp/features/abc_inputs/presentation/activity_capacity_screen.dart';
import 'package:allamanda_hpp/features/abc_inputs/presentation/product_activity_usage_screen.dart';
import 'package:allamanda_hpp/features/abc_inputs/presentation/production_volumes_screen.dart';
import 'package:allamanda_hpp/features/activities/data/activity_repository.dart';
import 'package:allamanda_hpp/features/activities/domain/activity_models.dart';
import 'package:allamanda_hpp/features/activities/presentation/activity_providers.dart';
import 'package:allamanda_hpp/features/auth/domain/auth_models.dart';
import 'package:allamanda_hpp/features/auth/presentation/auth_providers.dart';
import 'package:allamanda_hpp/features/products/data/product_repository.dart';
import 'package:allamanda_hpp/features/products/domain/product_models.dart';
import 'package:allamanda_hpp/features/products/presentation/product_providers.dart';
import 'package:allamanda_hpp/features/readiness/presentation/readiness_providers.dart';
import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/stub_readiness_repository.dart';

final _workspace = Workspace(
  id: 'ws-1',
  name: 'Allamanda Kopi Bintaro',
  role: WorkspaceRole.owner,
  roundingStep: 1,
  capacityMode: CapacityMode.capacity,
  createdAt: DateTime.utc(2026, 11, 29),
);

const _activities = [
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
    name: 'Pembuatan minuman',
    costClass: CostClass.labor,
    driverName: 'menit barista',
  ),
];

final _products = [
  Product(
    id: 'prod-1',
    workspaceId: 'ws-1',
    name: 'Es Kopi Gula Aren',
    category: 'Kopi',
    isActive: true,
    yieldQty: Decimal.one,
    yieldLabel: 'gelas',
    createdAt: DateTime.utc(2026, 11, 29),
  ),
];

class _StubActivityRepo implements ActivityRepository {
  @override
  Future<List<Activity>> listActivities({required String workspaceId}) async =>
      _activities;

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

class _StubProductRepo implements ProductRepository {
  @override
  Future<List<Product>> listProducts({required String workspaceId}) async =>
      _products;

  @override
  Future<Product> getProduct({required String id}) async => _products.first;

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

class _FakeAbcInputRepo implements AbcInputRepository {
  final Map<String, ActivityCapacityEntry> _capacities = {};
  final Map<String, ProductActivityUsageEntry> _usages = {};
  final Map<String, ProductionVolumeEntry> _volumes = {};

  @override
  Future<List<ActivityCapacityEntry>> listCapacities({
    required String workspaceId,
    required DateTime period,
  }) async =>
      _capacities.values.toList(growable: false);

  @override
  Future<ActivityCapacityEntry> upsertCapacity({
    required String workspaceId,
    required DateTime period,
    required ActivityCapacityInput input,
  }) async {
    SupabaseAbcInputRepository.buildCapacityPayload(
      workspaceId: workspaceId,
      period: period,
      input: input,
    );
    final entry = ActivityCapacityEntry(
      workspaceId: workspaceId,
      activityId: input.activityId,
      period: period,
      capacityQty: input.capacityQty,
      isEstimate: input.isEstimate,
      sourceNote: input.sourceNote.trim(),
    );
    _capacities[input.activityId] = entry;
    return entry;
  }

  @override
  Future<List<ProductActivityUsageEntry>> listUsagesForProduct({
    required String productId,
  }) async =>
      _usages.values
          .where((u) => u.productId == productId)
          .toList(growable: false);

  @override
  Future<ProductActivityUsageEntry> upsertUsage({
    required String workspaceId,
    required ProductActivityUsageInput input,
  }) async {
    SupabaseAbcInputRepository.buildUsagePayload(
      workspaceId: workspaceId,
      input: input,
    );
    final entry = ProductActivityUsageEntry(
      workspaceId: workspaceId,
      productId: input.productId,
      activityId: input.activityId,
      driverQtyPerBatch: input.driverQtyPerBatch,
      isEstimate: input.isEstimate,
      sourceNote: input.sourceNote.trim(),
    );
    _usages['${input.productId}:${input.activityId}'] = entry;
    return entry;
  }

  @override
  Future<List<ProductionVolumeEntry>> listVolumes({
    required String workspaceId,
    required DateTime period,
  }) async =>
      _volumes.values.toList(growable: false);

  @override
  Future<ProductionVolumeEntry> upsertVolume({
    required String workspaceId,
    required DateTime period,
    required ProductionVolumeInput input,
  }) async {
    SupabaseAbcInputRepository.buildVolumePayload(
      workspaceId: workspaceId,
      period: period,
      input: input,
    );
    final entry = ProductionVolumeEntry(
      workspaceId: workspaceId,
      productId: input.productId,
      period: period,
      unitsProduced: input.unitsProduced,
      isEstimate: input.isEstimate,
      sourceNote: input.sourceNote.trim(),
    );
    _volumes[input.productId] = entry;
    return entry;
  }
}

void main() {
  group('Stage 2 ABC Input Screens (US-404, US-405)', () {
    testWidgets('ActivityCapacityScreen validates > 0 & D-19 source note, then saves capacity', (
      tester,
    ) async {
      final abcRepo = _FakeAbcInputRepo();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            activeWorkspaceProvider.overrideWithValue(_workspace),
            activityRepositoryProvider.overrideWithValue(_StubActivityRepo()),
            abcInputRepositoryProvider.overrideWithValue(abcRepo),
            readinessRepositoryProvider.overrideWithValue(StubReadinessRepository()),
          ],
          child: MaterialApp(
            theme: AppTheme.light(useGoogleFonts: false),
            home: const ActivityCapacityScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Mesin kopi'), findsOneWidget);
      await tester.tap(find.byKey(const Key('capacity_edit_act-1')));
      await tester.pumpAndSettle();

      // Reject 0 capacity
      await tester.enterText(find.byKey(const Key('capacity_qty_field')), '0');
      await tester.tap(find.byKey(const Key('capacity_save_button')));
      await tester.pumpAndSettle();
      expect(find.text('Kapasitas harus lebih dari 0'), findsOneWidget);

      // Valid capacity + quick chip "Perkiraan awal"
      await tester.enterText(find.byKey(const Key('capacity_qty_field')), '4.000');
      final chip = find.byKey(const Key('source_chip_Perkiraan awal'));
      await tester.ensureVisible(chip);
      await tester.tap(chip);
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('capacity_save_button')));
      await tester.pumpAndSettle();

      expect(find.text('4.000'), findsOneWidget);
      expect(find.text('Sumber: Perkiraan awal'), findsOneWidget);
    });

    testWidgets('ProductActivityUsageScreen saves fractional & zero driver usage with D-19 chip', (
      tester,
    ) async {
      final abcRepo = _FakeAbcInputRepo();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            activeWorkspaceProvider.overrideWithValue(_workspace),
            activityRepositoryProvider.overrideWithValue(_StubActivityRepo()),
            productRepositoryProvider.overrideWithValue(_StubProductRepo()),
            abcInputRepositoryProvider.overrideWithValue(abcRepo),
            readinessRepositoryProvider.overrideWithValue(StubReadinessRepository()),
          ],
          child: MaterialApp(
            theme: AppTheme.light(useGoogleFonts: false),
            home: const ProductActivityUsageScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Hasil per batch: 1 gelas'), findsOneWidget);

      // Set zero usage 0 on act-1 with Wawancara karyawan chip
      final editAct1 = find.byKey(const Key('usage_edit_act-1'));
      await tester.ensureVisible(editAct1);
      await tester.pumpAndSettle();
      await tester.tap(editAct1);
      await tester.pumpAndSettle();

      await tester.enterText(find.byKey(const Key('usage_qty_field')), '0');
      final chip1 = find.byKey(const Key('source_chip_Wawancara karyawan'));
      await tester.ensureVisible(chip1);
      await tester.tap(chip1);
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('usage_save_button')));
      await tester.pumpAndSettle();
      expect(find.text('0'), findsOneWidget);

      // Set fractional usage 2,5 on act-2 with Stopwatch chip
      final editBtn = find.byKey(const Key('usage_edit_act-2'));
      await tester.ensureVisible(editBtn);
      await tester.pumpAndSettle();
      await tester.tap(editBtn);
      await tester.pumpAndSettle();

      await tester.enterText(find.byKey(const Key('usage_qty_field')), '2,5');
      final chip = find.byKey(const Key('source_chip_Stopwatch'));
      await tester.ensureVisible(chip);
      await tester.tap(chip);
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('usage_save_button')));
      await tester.pumpAndSettle();

      expect(find.text('2,5'), findsOneWidget);
      expect(find.text('Sumber: Stopwatch'), findsOneWidget);
    });

    testWidgets('ProductionVolumesScreen saves monthly volume with D-19 source note chip', (
      tester,
    ) async {
      final abcRepo = _FakeAbcInputRepo();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            activeWorkspaceProvider.overrideWithValue(_workspace),
            productRepositoryProvider.overrideWithValue(_StubProductRepo()),
            abcInputRepositoryProvider.overrideWithValue(abcRepo),
            readinessRepositoryProvider.overrideWithValue(StubReadinessRepository()),
          ],
          child: MaterialApp(
            theme: AppTheme.light(useGoogleFonts: false),
            home: const ProductionVolumesScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Es Kopi Gula Aren'), findsOneWidget);
      await tester.tap(find.byKey(const Key('volume_edit_prod-1')));
      await tester.pumpAndSettle();

      await tester.enterText(find.byKey(const Key('volume_qty_field')), '1.200');
      final chip = find.byKey(const Key('source_chip_Wawancara karyawan'));
      await tester.ensureVisible(chip);
      await tester.tap(chip);
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('volume_save_button')));
      await tester.pumpAndSettle();

      expect(find.text('1.200'), findsOneWidget);
      expect(find.text('Sumber: Wawancara karyawan'), findsOneWidget);
    });
  });
}
