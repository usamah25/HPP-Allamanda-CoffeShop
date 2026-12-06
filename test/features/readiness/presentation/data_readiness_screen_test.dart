import 'package:allamanda_hpp/core/period/period_provider.dart';
import 'package:allamanda_hpp/core/theme/app_theme.dart';
import 'package:allamanda_hpp/features/abc_inputs/data/abc_input_repository.dart';
import 'package:allamanda_hpp/features/abc_inputs/domain/abc_input_models.dart';
import 'package:allamanda_hpp/features/abc_inputs/presentation/abc_input_providers.dart';
import 'package:allamanda_hpp/features/auth/domain/auth_models.dart';
import 'package:allamanda_hpp/features/auth/presentation/auth_providers.dart';
import 'package:allamanda_hpp/features/expenses/domain/expense_models.dart';
import 'package:allamanda_hpp/features/expenses/presentation/expense_providers.dart';
import 'package:allamanda_hpp/features/history/data/calculation_history_repository.dart';
import 'package:allamanda_hpp/features/history/domain/calculation_history_models.dart';
import 'package:allamanda_hpp/features/history/presentation/history_providers.dart';
import 'package:allamanda_hpp/features/pricing/domain/pricing_models.dart';
import 'package:allamanda_hpp/features/products/data/product_repository.dart';
import 'package:allamanda_hpp/features/products/domain/product_models.dart';
import 'package:allamanda_hpp/features/products/presentation/product_providers.dart';
import 'package:allamanda_hpp/features/readiness/presentation/data_readiness_screen.dart';
import 'package:allamanda_hpp/features/readiness/presentation/readiness_providers.dart';
import 'package:decimal/decimal.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/stub_readiness_repository.dart';
import '../../expenses/fake_expense_repository.dart';

class _StubAbcInputRepo implements AbcInputRepository {
  _StubAbcInputRepo(this.volumes);
  final List<ProductionVolumeEntry> volumes;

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
      volumes;

  @override
  Future<ProductionVolumeEntry> upsertVolume({
    required String workspaceId,
    required DateTime period,
    required ProductionVolumeInput input,
  }) =>
      throw UnimplementedError();
}

class _StubProductRepo implements ProductRepository {
  _StubProductRepo(this.items);
  final List<Product> items;

  @override
  Future<List<Product>> listProducts({required String workspaceId}) async =>
      items;

  @override
  Future<Product> getProduct({required String id}) async =>
      items.firstWhere((p) => p.id == id);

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
  Future<Product> setActive({
    required String id,
    required bool isActive,
  }) =>
      throw UnimplementedError();

  @override
  Future<void> deleteProduct({required String id}) async {}

  @override
  Future<String> getSignedPhotoUrl({required String photoPath}) async => '';
}

class _StubHistoryRepo implements CalculationHistoryRepository {
  _StubHistoryRepo(this.items);
  final List<CalculationRecord> items;

  @override
  Future<List<CalculationRecord>> listCalculations({
    required String workspaceId,
    DateTime? period,
    String? productId,
    int limit = 200,
  }) async =>
      items;

  @override
  Future<CalculationRecord> getCalculation({required String id}) async =>
      items.firstWhere((e) => e.id == id);

  @override
  Future<String> saveCalculation({
    required String productId,
    required DateTime period,
    required PricingMethod method,
    required Decimal percent,
  }) async =>
      'id';
}

class _FixedPeriod extends SelectedPeriodController {
  _FixedPeriod(this._value);
  final DateTime _value;

  @override
  DateTime build() => _value;
}

final _mainWs = Workspace(
  id: 'ws-main',
  name: 'Allamanda Kopi Bintaro',
  role: WorkspaceRole.owner,
  roundingStep: 500,
  capacityMode: CapacityMode.capacity,
  createdAt: DateTime(2026, 10, 1),
  isDemo: false,
);

void main() {
  testWidgets('Beranda dashboard shows clean summary, menu HPP list, subtle seed note, and zero demo/ABC jargon', (
    tester,
  ) async {
    final expenseRepo = FakeExpenseRepository(
      categories: const [
        ExpenseCategory(
          id: 'c-gaji',
          workspaceId: 'ws-main',
          name: 'Gaji Barista',
          defaultClassification: ExpenseClassification.abcLabor,
        ),
      ],
      expenses: [
        ExpenseRecord(
          id: 'e-nov-1',
          workspaceId: 'ws-main',
          categoryId: 'c-gaji',
          categoryName: 'Gaji Barista',
          name: 'Gaji Nov',
          classification: ExpenseClassification.abcLabor,
          amount: Decimal.fromInt(8850000),
          transactionDate: DateTime(2026, 11, 25),
          period: DateTime(2026, 11, 1),
          paymentMethod: PaymentMethod.bankTransfer,
          isEstimate: true,
          sourceType: RecordSourceType.seedSimulation,
        ),
      ],
    );

    final products = [
      Product(
        id: 'p-1',
        workspaceId: 'ws-main',
        name: 'Es Kopi Gula Aren',
        isActive: true,
        yieldQty: Decimal.one,
        yieldLabel: 'gelas',
        createdAt: DateTime(2026, 10, 1),
      ),
    ];

    final snapshots = [
      CalculationRecord(
        id: 'calc-1',
        workspaceId: 'ws-main',
        productId: 'p-1',
        productName: 'Es Kopi Gula Aren',
        period: DateTime(2026, 11, 1),
        calculatedAt: DateTime(2026, 11, 30),
        createdBy: 'owner',
        yieldQty: Decimal.one,
        materialCost: Decimal.fromInt(10000),
        laborCost: Decimal.fromInt(2000),
        overheadCost: Decimal.fromInt(2440),
        totalCost: Decimal.fromInt(14440),
        unitCost: Decimal.fromInt(14440),
        capacityMode: CapacityMode.capacity,
        pricingMethod: PricingMethod.margin,
        pricingPercent: Decimal.fromInt(50),
        suggestedPrice: Decimal.fromInt(29000),
        formulaVersion: 1,
        ingredients: const [],
        activities: const [],
        warnings: const [],
      ),
    ];

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          activeWorkspaceProvider.overrideWithValue(_mainWs),
          selectedPeriodProvider.overrideWith(
            () => _FixedPeriod(DateTime(2026, 11, 1)),
          ),
          readinessRepositoryProvider.overrideWithValue(StubReadinessRepository()),
          expenseRepositoryProvider.overrideWithValue(expenseRepo),
          productRepositoryProvider.overrideWithValue(_StubProductRepo(products)),
          abcInputRepositoryProvider.overrideWithValue(
            _StubAbcInputRepo([
              ProductionVolumeEntry(
                workspaceId: 'ws-main',
                productId: 'p-1',
                period: DateTime(2026, 11, 1),
                unitsProduced: Decimal.fromInt(1520),
                isEstimate: true,
              ),
            ]),
          ),
          calculationHistoryRepositoryProvider
              .overrideWithValue(_StubHistoryRepo(snapshots)),
        ],
        child: MaterialApp(
          theme: AppTheme.light(useGoogleFonts: false),
          home: const Scaffold(body: DataReadinessScreen()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('dashboard_hero_card')), findsOneWidget);
    expect(find.text('Rp8.850.000'), findsOneWidget);
    expect(find.text('1.520 unit'), findsOneWidget);
    expect(find.text('Catat Pengeluaran'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('Es Kopi Gula Aren'),
      200,
    );
    expect(find.text('Es Kopi Gula Aren'), findsOneWidget);
    expect(find.text('Rp29.000'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.byKey(const Key('dashboard_seed_note')),
      200,
    );
    expect(find.byKey(const Key('dashboard_seed_note')), findsOneWidget);

    // Zero demo reset / switcher buttons and zero ABC jargon
    expect(find.textContaining('DEMO'), findsNothing);
    expect(find.textContaining('Cost Driver'), findsNothing);
    expect(find.textContaining('Cost Pool'), findsNothing);
    expect(find.textContaining('Reset'), findsNothing);
  });

  testWidgets('Empty future month (Dec 2026) encourages actual entry with NO Salin Bulan Lalu or seed note', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          activeWorkspaceProvider.overrideWithValue(_mainWs),
          selectedPeriodProvider.overrideWith(
            () => _FixedPeriod(DateTime(2026, 12, 1)),
          ),
          readinessRepositoryProvider.overrideWithValue(StubReadinessRepository()),
          expenseRepositoryProvider.overrideWithValue(FakeExpenseRepository()),
          productRepositoryProvider.overrideWithValue(_StubProductRepo(const [])),
          abcInputRepositoryProvider.overrideWithValue(_StubAbcInputRepo(const [])),
          calculationHistoryRepositoryProvider
              .overrideWithValue(_StubHistoryRepo(const [])),
        ],
        child: MaterialApp(
          theme: AppTheme.light(useGoogleFonts: false),
          home: const Scaffold(body: DataReadinessScreen()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('dashboard_empty_period_hint')), findsOneWidget);
    expect(find.byKey(const Key('readiness_add_expense_button')), findsOneWidget);
    expect(find.textContaining('Salin'), findsNothing);
    expect(find.byKey(const Key('dashboard_copy_prev_btn')), findsNothing);
    expect(find.byKey(const Key('dashboard_seed_note')), findsNothing);
  });
}
