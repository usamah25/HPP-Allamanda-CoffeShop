import 'dart:typed_data';

import 'package:allamanda_hpp/core/errors/app_failure.dart';
import 'package:allamanda_hpp/core/period/period_provider.dart';
import 'package:allamanda_hpp/core/supabase/supabase_provider.dart';
import 'package:allamanda_hpp/features/auth/presentation/auth_providers.dart';
import 'package:allamanda_hpp/features/calculation/presentation/calculation_providers.dart';
import 'package:allamanda_hpp/features/costs/domain/cost_models.dart';
import 'package:allamanda_hpp/features/costs/presentation/cost_providers.dart';
import 'package:allamanda_hpp/features/expenses/data/expense_repository.dart';
import 'package:allamanda_hpp/features/expenses/domain/expense_models.dart';
import 'package:allamanda_hpp/features/readiness/presentation/readiness_providers.dart';
import 'package:allamanda_hpp/features/reconciliation/presentation/reconciliation_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final expenseRepositoryProvider = Provider<ExpenseRepository>((ref) {
  final client = ref.watch(supabaseClientProvider);
  return SupabaseExpenseRepository(client);
});

/// Categories for the active workspace (including archived so filter/CRUD stays complete).
final expenseCategoriesProvider =
    AsyncNotifierProvider<ExpenseCategoriesController, List<ExpenseCategory>>(
  ExpenseCategoriesController.new,
);

class ExpenseCategoriesController extends AsyncNotifier<List<ExpenseCategory>> {
  @override
  Future<List<ExpenseCategory>> build() async {
    final workspace = ref.watch(activeWorkspaceProvider);
    if (workspace == null) return const [];
    final repo = ref.watch(expenseRepositoryProvider);
    return repo.listCategories(workspaceId: workspace.id);
  }

  Future<void> reload() async {
    final workspace = ref.read(activeWorkspaceProvider);
    if (workspace == null) return;
    state = const AsyncLoading();
    final repo = ref.read(expenseRepositoryProvider);
    state = await AsyncValue.guard(
      () => repo.listCategories(workspaceId: workspace.id),
    );
  }

  Future<int> seedDefaults() async {
    final workspace = ref.read(activeWorkspaceProvider);
    if (workspace == null) {
      throw const AuthFailure(message: 'Workspace aktif tidak ditemukan.');
    }
    final repo = ref.read(expenseRepositoryProvider);
    final inserted = await repo.seedDefaultCategories(workspaceId: workspace.id);
    await reload();
    return inserted;
  }

  Future<ExpenseCategory> create(ExpenseCategoryInput input) async {
    final workspace = ref.read(activeWorkspaceProvider);
    if (workspace == null) {
      throw const AuthFailure(message: 'Workspace aktif tidak ditemukan.');
    }
    final repo = ref.read(expenseRepositoryProvider);
    final created = await repo.createCategory(
      workspaceId: workspace.id,
      input: input,
    );
    await reload();
    return created;
  }

  Future<ExpenseCategory> updateItem(
    String categoryId,
    ExpenseCategoryInput input,
  ) async {
    final repo = ref.read(expenseRepositoryProvider);
    final updated = await repo.updateCategory(
      categoryId: categoryId,
      input: input,
    );
    await reload();
    ref.invalidate(periodExpensesProvider);
    ref.invalidate(expenseSummaryProvider);
    return updated;
  }

  Future<ExpenseCategory> setActive(String categoryId, bool isActive) async {
    final repo = ref.read(expenseRepositoryProvider);
    final updated = await repo.setCategoryActive(
      categoryId: categoryId,
      isActive: isActive,
    );
    await reload();
    return updated;
  }

  Future<void> saveDefaultAllocations({
    required String categoryId,
    required List<AllocationDraftItem> items,
  }) async {
    final repo = ref.read(expenseRepositoryProvider);
    await repo.saveCategoryDefaultAllocations(
      categoryId: categoryId,
      items: items,
    );
    await reload();
  }
}

/// Expenses for the currently active workspace + `selectedPeriodProvider`.
final periodExpensesProvider =
    AsyncNotifierProvider<PeriodExpensesController, List<ExpenseRecord>>(
  PeriodExpensesController.new,
);

class PeriodExpensesController extends AsyncNotifier<List<ExpenseRecord>> {
  @override
  Future<List<ExpenseRecord>> build() async {
    final workspace = ref.watch(activeWorkspaceProvider);
    final period = ref.watch(selectedPeriodProvider);
    if (workspace == null) return const [];
    final repo = ref.watch(expenseRepositoryProvider);
    return repo.listExpenses(workspaceId: workspace.id, period: period);
  }

  Future<void> reload() async {
    final workspace = ref.read(activeWorkspaceProvider);
    final period = ref.read(selectedPeriodProvider);
    if (workspace == null) return;
    state = const AsyncLoading();
    final repo = ref.read(expenseRepositoryProvider);
    state = await AsyncValue.guard(
      () => repo.listExpenses(workspaceId: workspace.id, period: period),
    );
  }

  Future<ExpenseRecord> saveExpense(
    ExpenseInput input, {
    Uint8List? newReceiptBytes,
  }) async {
    final workspace = ref.read(activeWorkspaceProvider);
    if (workspace == null) {
      throw const AuthFailure(message: 'Workspace aktif tidak ditemukan.');
    }
    final repo = ref.read(expenseRepositoryProvider);
    final saved = await repo.saveExpense(
      workspaceId: workspace.id,
      input: input,
      newReceiptBytes: newReceiptBytes,
    );
    _invalidateDependentProviders(saved.id);
    await reload();
    return saved;
  }

  Future<void> deleteExpense(String id) async {
    final repo = ref.read(expenseRepositoryProvider);
    await repo.deleteExpense(id: id);
    _invalidateDependentProviders(id);
    await reload();
  }

  Future<int> copyFromPreviousMonth(List<CopyExpenseItemInput> items) async {
    final workspace = ref.read(activeWorkspaceProvider);
    final period = ref.read(selectedPeriodProvider);
    if (workspace == null) {
      throw const AuthFailure(message: 'Workspace aktif tidak ditemukan.');
    }
    final repo = ref.read(expenseRepositoryProvider);
    final inserted = await repo.copyExpensesToPeriod(
      workspaceId: workspace.id,
      targetPeriod: period,
      items: items,
    );
    _invalidateDependentProviders('');
    await reload();
    return inserted;
  }

  void _invalidateDependentProviders(String expenseId) {
    if (expenseId.isNotEmpty) {
      ref.invalidate(expenseDetailProvider(expenseId));
    }
    ref.invalidate(allExpensesProvider);
    ref.invalidate(previousPeriodExpensesProvider);
    ref.invalidate(periodDataOriginProvider);
    ref.invalidate(expenseSummaryProvider);
    ref.invalidate(fullCostReconciliationProvider);
    ref.invalidate(resourceCostsProvider);
    ref.invalidate(dataReadinessProvider);
    ref.invalidate(periodReconciliationProvider);
    ref.invalidate(hppCalculationProvider);
  }
}

/// Expenses from the calendar month immediately preceding `selectedPeriodProvider`.
final previousPeriodExpensesProvider =
    FutureProvider<List<ExpenseRecord>>((ref) async {
  final workspace = ref.watch(activeWorkspaceProvider);
  final period = ref.watch(selectedPeriodProvider);
  if (workspace == null) return const [];
  final prev = DateTime(period.year, period.month - 1, 1);
  final repo = ref.watch(expenseRepositoryProvider);
  return repo.listExpenses(workspaceId: workspace.id, period: prev);
});

/// Provenance summary (`seed_simulation` vs `user_entry`) for the selected period.
final periodDataOriginProvider = FutureProvider<PeriodDataOrigin>((ref) async {
  final workspace = ref.watch(activeWorkspaceProvider);
  final period = ref.watch(selectedPeriodProvider);
  if (workspace == null) return PeriodDataOrigin.empty(period);
  final repo = ref.watch(expenseRepositoryProvider);
  return repo.getPeriodDataOrigin(workspaceId: workspace.id, period: period);
});

/// All workspace expenses across periods for multi-month trend comparisons.
final allExpensesProvider = FutureProvider<List<ExpenseRecord>>((ref) async {
  final workspace = ref.watch(activeWorkspaceProvider);
  if (workspace == null) return const [];
  final repo = ref.watch(expenseRepositoryProvider);
  return repo.listAllExpenses(workspaceId: workspace.id);
});

final expenseDetailProvider =
    FutureProvider.family<ExpenseRecord, String>((ref, id) {
  final repo = ref.watch(expenseRepositoryProvider);
  return repo.getExpense(id: id);
});

final expenseReceiptUrlProvider =
    FutureProvider.autoDispose.family<String?, String>((ref, path) {
  final repo = ref.watch(expenseRepositoryProvider);
  return repo.createReceiptSignedUrl(path);
});

/// Exact period expense summary from server RPC `expense_period_summary`.
final expenseSummaryProvider =
    FutureProvider<ExpensePeriodSummary>((ref) async {
  final workspace = ref.watch(activeWorkspaceProvider);
  final period = ref.watch(selectedPeriodProvider);
  if (workspace == null) return ExpensePeriodSummary.empty(period);
  final repo = ref.watch(expenseRepositoryProvider);
  return repo.getPeriodSummary(workspaceId: workspace.id, period: period);
});

/// Exact 3-tier reconciliation from server RPC `full_cost_reconciliation`.
final fullCostReconciliationProvider =
    FutureProvider<FullCostReconciliation?>((ref) async {
  final workspace = ref.watch(activeWorkspaceProvider);
  final period = ref.watch(selectedPeriodProvider);
  if (workspace == null) return null;
  final repo = ref.watch(expenseRepositoryProvider);
  return repo.getFullCostReconciliation(
    workspaceId: workspace.id,
    period: period,
  );
});

/// Recurring expense templates for monthly idempotent generation.
final recurringTemplatesProvider = AsyncNotifierProvider<
    RecurringTemplatesController, List<RecurringExpenseTemplate>>(
  RecurringTemplatesController.new,
);

class RecurringTemplatesController
    extends AsyncNotifier<List<RecurringExpenseTemplate>> {
  @override
  Future<List<RecurringExpenseTemplate>> build() async {
    final workspace = ref.watch(activeWorkspaceProvider);
    if (workspace == null) return const [];
    final repo = ref.watch(expenseRepositoryProvider);
    return repo.listRecurringTemplates(workspaceId: workspace.id);
  }

  Future<void> reload() async {
    final workspace = ref.read(activeWorkspaceProvider);
    if (workspace == null) return;
    state = const AsyncLoading();
    final repo = ref.read(expenseRepositoryProvider);
    state = await AsyncValue.guard(
      () => repo.listRecurringTemplates(workspaceId: workspace.id),
    );
  }

  Future<RecurringExpenseTemplate> create(RecurringExpenseInput input) async {
    final workspace = ref.read(activeWorkspaceProvider);
    if (workspace == null) {
      throw const AuthFailure(message: 'Workspace aktif tidak ditemukan.');
    }
    final repo = ref.read(expenseRepositoryProvider);
    final created = await repo.createRecurringTemplate(
      workspaceId: workspace.id,
      input: input,
    );
    await reload();
    return created;
  }

  Future<RecurringExpenseTemplate> updateItem(
    String templateId,
    RecurringExpenseInput input,
  ) async {
    final repo = ref.read(expenseRepositoryProvider);
    final updated = await repo.updateRecurringTemplate(
      templateId: templateId,
      input: input,
    );
    await reload();
    return updated;
  }

  Future<void> deleteItem(String templateId) async {
    final repo = ref.read(expenseRepositoryProvider);
    await repo.deleteRecurringTemplate(templateId: templateId);
    await reload();
  }

  Future<int> applyForSelectedPeriod({List<String>? templateIds}) async {
    final workspace = ref.read(activeWorkspaceProvider);
    final period = ref.read(selectedPeriodProvider);
    if (workspace == null) {
      throw const AuthFailure(message: 'Workspace aktif tidak ditemukan.');
    }
    final repo = ref.read(expenseRepositoryProvider);
    final created = await repo.applyRecurringExpenses(
      workspaceId: workspace.id,
      period: period,
      templateIds: templateIds,
    );
    ref.invalidate(periodExpensesProvider);
    ref.invalidate(allExpensesProvider);
    ref.invalidate(expenseSummaryProvider);
    ref.invalidate(fullCostReconciliationProvider);
    ref.invalidate(resourceCostsProvider);
    ref.invalidate(dataReadinessProvider);
    ref.invalidate(periodReconciliationProvider);
    ref.invalidate(hppCalculationProvider);
    return created;
  }
}
