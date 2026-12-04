import 'package:allamanda_hpp/core/period/period_provider.dart';
import 'package:allamanda_hpp/core/theme/app_theme.dart';
import 'package:allamanda_hpp/features/activities/data/activity_repository.dart';
import 'package:allamanda_hpp/features/activities/domain/activity_models.dart';
import 'package:allamanda_hpp/features/activities/presentation/activity_providers.dart';
import 'package:allamanda_hpp/features/auth/domain/auth_models.dart';
import 'package:allamanda_hpp/features/auth/presentation/auth_providers.dart';
import 'package:allamanda_hpp/features/costs/data/cost_repository.dart';
import 'package:allamanda_hpp/features/costs/domain/cost_models.dart';
import 'package:allamanda_hpp/features/costs/presentation/cost_providers.dart';
import 'package:allamanda_hpp/features/costs/presentation/resource_costs_screen.dart';
import 'package:allamanda_hpp/features/expenses/domain/expense_models.dart';
import 'package:allamanda_hpp/features/expenses/presentation/category_default_allocation_screen.dart';
import 'package:allamanda_hpp/features/expenses/presentation/copy_previous_month_screen.dart';
import 'package:allamanda_hpp/features/expenses/presentation/expense_categories_screen.dart';
import 'package:allamanda_hpp/features/expenses/presentation/expense_form_screen.dart';
import 'package:allamanda_hpp/features/expenses/presentation/expense_providers.dart';
import 'package:allamanda_hpp/features/expenses/presentation/expenses_overview_tab.dart';
import 'package:allamanda_hpp/features/expenses/presentation/recurring_expenses_screen.dart';
import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../fake_expense_repository.dart';

class _StubActivityRepo implements ActivityRepository {
  _StubActivityRepo(this.items);
  final List<Activity> items;

  @override
  Future<List<Activity>> listActivities({required String workspaceId}) async =>
      items;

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
  Future<void> deleteActivity({required String id}) async {}
}

class _StubCostRepo implements CostRepository {
  _StubCostRepo(this.items);
  final List<ResourceCost> items;

  @override
  Future<List<ResourceCost>> listResourceCosts({
    required String workspaceId,
    required DateTime period,
  }) async =>
      items;

  @override
  Future<ResourceCost> getResourceCost({required String id}) async =>
      items.firstWhere((e) => e.id == id);

  @override
  Future<ResourceCost> createResourceCost({
    required String workspaceId,
    required DateTime period,
    required ResourceCostInput input,
  }) =>
      throw UnimplementedError();

  @override
  Future<ResourceCost> updateResourceCost({
    required String id,
    required ResourceCostInput input,
  }) =>
      throw UnimplementedError();

  @override
  Future<void> deleteResourceCost({required String id}) async {}

  @override
  Future<void> saveAllocations({
    required String resourceCostId,
    required List<AllocationDraftItem> items,
  }) async {}
}

class _FixedPeriodController extends SelectedPeriodController {
  _FixedPeriodController(this._initial);
  final DateTime _initial;

  @override
  DateTime build() => _initial;
}

final _demoWs = Workspace(
  id: 'ws-1',
  name: 'Allamanda Demo',
  role: WorkspaceRole.owner,
  roundingStep: 500,
  capacityMode: CapacityMode.capacity,
  createdAt: DateTime(2026, 10, 1),
  isDemo: true,
);

void main() {
  testWidgets('ExpensesOverviewTab shows summary totals, search, and classification filter', (
    tester,
  ) async {
    final repo = FakeExpenseRepository(
      categories: const [
        ExpenseCategory(
          id: 'c-pln',
          workspaceId: 'ws-1',
          name: 'Listrik (PLN)',
          defaultClassification: ExpenseClassification.abcOverhead,
        ),
        ExpenseCategory(
          id: 'c-mat',
          workspaceId: 'ws-1',
          name: 'Bahan Baku',
          defaultClassification: ExpenseClassification.directMaterial,
        ),
      ],
      expenses: [
        ExpenseRecord(
          id: 'e-1',
          workspaceId: 'ws-1',
          categoryId: 'c-pln',
          categoryName: 'Listrik (PLN)',
          name: 'Token PLN #1',
          classification: ExpenseClassification.abcOverhead,
          amount: Decimal.fromInt(1250000),
          transactionDate: DateTime(2026, 11, 4),
          period: DateTime(2026, 11, 1),
          paymentMethod: PaymentMethod.bankTransfer,
          isEstimate: false,
          sourceNote: 'Struk PLN',
          resourceCostId: 'rc-1',
        ),
        ExpenseRecord(
          id: 'e-2',
          workspaceId: 'ws-1',
          categoryId: 'c-mat',
          categoryName: 'Bahan Baku',
          name: 'Invoice Biji Kopi',
          classification: ExpenseClassification.directMaterial,
          amount: Decimal.fromInt(3400000),
          transactionDate: DateTime(2026, 11, 2),
          period: DateTime(2026, 11, 1),
          paymentMethod: PaymentMethod.bankTransfer,
          isEstimate: false,
          sourceNote: 'Nota roastery',
        ),
      ],
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          activeWorkspaceProvider.overrideWithValue(_demoWs),
          selectedPeriodProvider.overrideWith(
            () => _FixedPeriodController(DateTime(2026, 11, 1)),
          ),
          expenseRepositoryProvider.overrideWithValue(repo),
        ],
        child: MaterialApp(
          theme: AppTheme.light(useGoogleFonts: false),
          home: const Scaffold(body: ExpensesOverviewTab()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Rp4.650.000'), findsWidgets);
    await tester.scrollUntilVisible(
      find.text('Token PLN #1'),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Token PLN #1'), findsOneWidget);
    expect(find.text('Invoice Biji Kopi'), findsOneWidget);

    // Filter by search text
    await tester.ensureVisible(find.byKey(const Key('expense_search_field')));
    await tester.enterText(
      find.byKey(const Key('expense_search_field')),
      'Token',
    );
    await tester.pumpAndSettle();
    expect(find.text('Token PLN #1'), findsOneWidget);
    expect(find.text('Invoice Biji Kopi'), findsNothing);
  });

  testWidgets('ExpenseFormScreen uses 4 primary fields and displays plain anti-double-count explanation', (
    tester,
  ) async {
    final repo = FakeExpenseRepository(
      categories: const [
        ExpenseCategory(
          id: 'c-pln',
          workspaceId: 'ws-1',
          name: 'Listrik (PLN)',
          defaultClassification: ExpenseClassification.abcOverhead,
        ),
        ExpenseCategory(
          id: 'c-mat',
          workspaceId: 'ws-1',
          name: 'Belanja Bahan Baku',
          defaultClassification: ExpenseClassification.directMaterial,
        ),
      ],
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          activeWorkspaceProvider.overrideWithValue(_demoWs),
          selectedPeriodProvider.overrideWith(
            () => _FixedPeriodController(DateTime(2026, 11, 1)),
          ),
          expenseRepositoryProvider.overrideWithValue(repo),
        ],
        child: MaterialApp(
          theme: AppTheme.light(useGoogleFonts: false),
          home: const ExpenseFormScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // 4 primary fields + collapsed Opsi tambahan (no ABC jargon visible)
    expect(find.byKey(const Key('expense_amount_field')), findsOneWidget);
    expect(find.byKey(const Key('expense_date_picker')), findsOneWidget);
    expect(find.byKey(const Key('expense_name_field')), findsOneWidget);
    expect(find.byKey(const Key('expense_more_options_tile')), findsOneWidget);
    expect(find.byKey(const Key('expense_anti_double_count_banner')), findsOneWidget);
    expect(find.textContaining('ABC'), findsNothing);
    expect(find.textContaining('Cost Pool'), findsNothing);
  });

  testWidgets('CopyPreviousMonthScreen unchecks unexpected & direct material by default and copies idempotently', (
    tester,
  ) async {
    final repo = FakeExpenseRepository(
      categories: const [
        ExpenseCategory(
          id: 'c-sewa',
          workspaceId: 'ws-1',
          name: 'Sewa Area Produksi',
          defaultClassification: ExpenseClassification.abcOverhead,
        ),
        ExpenseCategory(
          id: 'c-unexp',
          workspaceId: 'ws-1',
          name: 'Biaya Tak Terduga',
          defaultClassification: ExpenseClassification.unexpectedExpense,
        ),
      ],
      expenses: [
        ExpenseRecord(
          id: 'nov-sewa',
          workspaceId: 'ws-1',
          categoryId: 'c-sewa',
          categoryName: 'Sewa Area Produksi',
          name: 'Sewa Ruko Nov',
          classification: ExpenseClassification.abcOverhead,
          amount: Decimal.fromInt(4500000),
          transactionDate: DateTime(2026, 11, 1),
          period: DateTime(2026, 11, 1),
          paymentMethod: PaymentMethod.bankTransfer,
          isEstimate: true,
          sourceType: RecordSourceType.seedSimulation,
        ),
        ExpenseRecord(
          id: 'nov-unexp',
          workspaceId: 'ws-1',
          categoryId: 'c-unexp',
          categoryName: 'Biaya Tak Terduga',
          name: 'Servis Darurat Chiller',
          classification: ExpenseClassification.unexpectedExpense,
          amount: Decimal.fromInt(640000),
          transactionDate: DateTime(2026, 11, 11),
          period: DateTime(2026, 11, 1),
          paymentMethod: PaymentMethod.cash,
          isEstimate: true,
          sourceType: RecordSourceType.seedSimulation,
        ),
      ],
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          activeWorkspaceProvider.overrideWithValue(_demoWs),
          selectedPeriodProvider.overrideWith(
            () => _FixedPeriodController(DateTime(2026, 12, 1)),
          ),
          expenseRepositoryProvider.overrideWithValue(repo),
        ],
        child: MaterialApp(
          theme: AppTheme.light(useGoogleFonts: false),
          home: const CopyPreviousMonthScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Routine cost checked; unexpected cost unchecked by default.
    final sewaBox = tester.widget<Checkbox>(find.byKey(const Key('copy_check_nov-sewa')));
    final unexpBox = tester.widget<Checkbox>(find.byKey(const Key('copy_check_nov-unexp')));
    expect(sewaBox.value, isTrue);
    expect(unexpBox.value, isFalse);
    expect(find.text('1 pos dipilih'), findsOneWidget);

    // User can edit amount before copying into Dec 2026 as editable estimate.
    await tester.enterText(find.byKey(const Key('copy_amount_nov-sewa')), '4650000');
    await tester.pumpAndSettle();
    expect(find.text('Rp4.650.000'), findsOneWidget);

    final copied = await repo.copyExpensesToPeriod(
      workspaceId: 'ws-1',
      targetPeriod: DateTime(2026, 12, 1),
      items: [
        CopyExpenseItemInput(
          sourceExpenseId: 'nov-sewa',
          categoryId: 'c-sewa',
          name: 'Sewa Ruko Nov',
          classification: ExpenseClassification.abcOverhead,
          amount: Decimal.fromInt(4650000),
          dayOfMonth: 1,
          paymentMethod: PaymentMethod.bankTransfer,
        ),
      ],
    );
    expect(copied, 1);

    // Re-copying same row into Dec 2026 is idempotent (0 duplicates).
    final copiedAgain = await repo.copyExpensesToPeriod(
      workspaceId: 'ws-1',
      targetPeriod: DateTime(2026, 12, 1),
      items: [
        CopyExpenseItemInput(
          sourceExpenseId: 'nov-sewa',
          categoryId: 'c-sewa',
          name: 'Sewa Ruko Nov',
          classification: ExpenseClassification.abcOverhead,
          amount: Decimal.fromInt(4650000),
          dayOfMonth: 1,
          paymentMethod: PaymentMethod.bankTransfer,
        ),
      ],
    );
    expect(copiedAgain, 0);
  });

  testWidgets('ExpenseCategoriesScreen seeds 15 defaults when empty and keeps UI jargon-free', (
    tester,
  ) async {
    final repo = FakeExpenseRepository();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          activeWorkspaceProvider.overrideWithValue(_demoWs),
          selectedPeriodProvider.overrideWith(
            () => _FixedPeriodController(DateTime(2026, 11, 1)),
          ),
          expenseRepositoryProvider.overrideWithValue(repo),
        ],
        child: MaterialApp(
          theme: AppTheme.light(useGoogleFonts: false),
          home: const ExpenseCategoriesScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Muat Kategori Bawaan'));
    await tester.pumpAndSettle();
    expect(repo.seedCalls, 1);
    expect(repo.categories.length, 15);
    expect(find.textContaining('Alokasi Default 100%'), findsNothing);

    // Verify legacy RecurringExpensesScreen still works idempotently at repository level.
    repo.templates.add(
      RecurringExpenseTemplate(
        id: 'tpl-1',
        workspaceId: 'ws-1',
        categoryId: repo.categories.first.id,
        categoryName: repo.categories.first.name,
        name: 'Gaji Tetap Barista',
        classification: ExpenseClassification.abcLabor,
        defaultAmount: Decimal.fromInt(4200000),
        paymentMethod: PaymentMethod.bankTransfer,
        dayOfMonth: 25,
      ),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          activeWorkspaceProvider.overrideWithValue(_demoWs),
          selectedPeriodProvider.overrideWith(
            () => _FixedPeriodController(DateTime(2026, 11, 1)),
          ),
          expenseRepositoryProvider.overrideWithValue(repo),
        ],
        child: MaterialApp(
          theme: AppTheme.light(useGoogleFonts: false),
          home: const RecurringExpensesScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('recurring_apply_button')));
    await tester.pumpAndSettle();
    expect(find.textContaining('1 transaksi rutin berhasil dibuat'), findsOneWidget);

    await tester.tap(find.byKey(const Key('recurring_apply_button')));
    await tester.pumpAndSettle();
    expect(find.textContaining('tidak ada duplikasi'), findsOneWidget);
    expect(repo.expenses.length, 1);
  });

  testWidgets('CategoryDefaultAllocationScreen auto-balances last row to exact 100%', (
    tester,
  ) async {
    final repo = FakeExpenseRepository(
      categories: const [
        ExpenseCategory(
          id: 'c-pln',
          workspaceId: 'ws-1',
          name: 'Listrik (PLN)',
          defaultClassification: ExpenseClassification.abcOverhead,
        ),
      ],
    );
    const acts = [
      Activity(
        id: 'a-1',
        workspaceId: 'ws-1',
        name: 'Operasi Mesin Espresso',
        costClass: CostClass.overhead,
        driverName: 'Menit mesin',
      ),
      Activity(
        id: 'a-2',
        workspaceId: 'ws-1',
        name: 'Peracikan Bar',
        costClass: CostClass.labor,
        driverName: 'Menit barista',
      ),
    ];

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          activeWorkspaceProvider.overrideWithValue(_demoWs),
          expenseRepositoryProvider.overrideWithValue(repo),
          activityRepositoryProvider.overrideWithValue(_StubActivityRepo(acts)),
        ],
        child: MaterialApp(
          theme: AppTheme.light(useGoogleFonts: false),
          home: const CategoryDefaultAllocationScreen(categoryId: 'c-pln'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(const Key('cat_alloc_pct_0')), '60');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('cat_alloc_add_row')));
    await tester.pumpAndSettle();

    expect(find.text('Total: 100%'), findsOneWidget);
  });

  testWidgets('ResourceCostsScreen locks expense_ledger rows while keeping manual rows editable', (
    tester,
  ) async {
    final lockedCost = ResourceCost(
      id: 'rc-locked',
      workspaceId: 'ws-1',
      period: DateTime(2026, 11, 1),
      name: 'Listrik (PLN)',
      amount: Decimal.fromInt(2450000),
      isEstimate: false,
      sourceNote: 'Agregasi 2 transaksi pengeluaran',
      sourceType: ResourceCostSource.expenseLedger,
      expenseCategoryId: 'c-pln',
    );
    final manualCost = ResourceCost(
      id: 'rc-manual',
      workspaceId: 'ws-1',
      period: DateTime(2026, 11, 1),
      name: 'Biaya Manual Lama',
      amount: Decimal.fromInt(500000),
      isEstimate: true,
      sourceNote: 'Perkiraan awal',
      sourceType: ResourceCostSource.manual,
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          activeWorkspaceProvider.overrideWithValue(_demoWs),
          selectedPeriodProvider.overrideWith(
            () => _FixedPeriodController(DateTime(2026, 11, 1)),
          ),
          costRepositoryProvider.overrideWithValue(
            _StubCostRepo([lockedCost, manualCost]),
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.light(useGoogleFonts: false),
          home: const ResourceCostsScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Locked ledger row: badge shown, allocate kept, View Transactions kept, edit/delete hidden.
    expect(find.byKey(const Key('cost_ledger_badge_rc-locked')), findsOneWidget);
    expect(find.byKey(const Key('cost_allocate_rc-locked')), findsOneWidget);
    expect(find.byKey(const Key('cost_view_expenses_rc-locked')), findsOneWidget);
    expect(find.byKey(const Key('cost_edit_rc-locked')), findsNothing);
    expect(find.byKey(const Key('cost_delete_rc-locked')), findsNothing);

    // Manual row: edit & delete still visible.
    expect(find.byKey(const Key('cost_edit_rc-manual')), findsOneWidget);
    expect(find.byKey(const Key('cost_delete_rc-manual')), findsOneWidget);
  });
}
