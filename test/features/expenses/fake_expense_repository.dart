import 'dart:typed_data';

import 'package:allamanda_hpp/core/errors/app_failure.dart';
import 'package:allamanda_hpp/core/period/period_provider.dart';
import 'package:allamanda_hpp/features/costs/domain/cost_models.dart';
import 'package:allamanda_hpp/features/expenses/data/expense_repository.dart';
import 'package:allamanda_hpp/features/expenses/domain/expense_models.dart';
import 'package:decimal/decimal.dart';

/// Deterministic in-memory [ExpenseRepository] for widget and integration tests.
class FakeExpenseRepository implements ExpenseRepository {
  FakeExpenseRepository({
    List<ExpenseCategory>? categories,
    List<ExpenseRecord>? expenses,
    List<RecurringExpenseTemplate>? templates,
    Decimal? manualResourceCostTotal,
    Decimal? absorbedTotal,
    Decimal? unusedTotal,
    Decimal? theoreticalRecipeMaterial,
  })  : categories = List.of(categories ?? const []),
        expenses = List.of(expenses ?? const []),
        templates = List.of(templates ?? const []),
        manualResourceCostTotal = manualResourceCostTotal ?? Decimal.zero,
        absorbedTotal = absorbedTotal ?? Decimal.zero,
        unusedTotal = unusedTotal ?? Decimal.zero,
        theoreticalRecipeMaterial = theoreticalRecipeMaterial ?? Decimal.zero;

  final List<ExpenseCategory> categories;
  final List<ExpenseRecord> expenses;
  final List<RecurringExpenseTemplate> templates;
  final Decimal manualResourceCostTotal;
  final Decimal absorbedTotal;
  final Decimal unusedTotal;
  final Decimal theoreticalRecipeMaterial;

  int _seq = 1;
  int seedCalls = 0;
  int applyRecurringCalls = 0;
  ExpenseInput? lastSavedInput;
  String? lastDeletedId;
  List<AllocationDraftItem>? lastSavedDefaultAllocations;

  @override
  Future<List<ExpenseCategory>> listCategories({
    required String workspaceId,
    bool includeInactive = true,
  }) async {
    return categories
        .where(
          (c) =>
              c.workspaceId == workspaceId && (includeInactive || c.isActive),
        )
        .toList(growable: false);
  }

  @override
  Future<int> seedDefaultCategories({required String workspaceId}) async {
    seedCalls += 1;
    final presets = <(String, ExpenseClassification)>[
      ('Gaji & Upah Barista', ExpenseClassification.abcLabor),
      ('Gaji Admin & Non-Produksi', ExpenseClassification.periodExpense),
      ('Listrik (PLN)', ExpenseClassification.abcOverhead),
      ('Air (PDAM & Sanitasi)', ExpenseClassification.abcOverhead),
      ('Gas (LPG Dapur/Oven)', ExpenseClassification.abcOverhead),
      ('Sewa Area Produksi', ExpenseClassification.abcOverhead),
      ('Sewa Area Non-Produksi', ExpenseClassification.periodExpense),
      ('Kebersihan & Sanitasi', ExpenseClassification.abcOverhead),
      ('Perawatan Mesin Rutin', ExpenseClassification.abcOverhead),
      ('Perlengkapan Operasional Non-Resep', ExpenseClassification.abcOverhead),
      ('Penyusutan Peralatan', ExpenseClassification.abcOverhead),
      ('Internet & Wi-Fi', ExpenseClassification.periodExpense),
      ('Pembelian Bahan Baku & Kemasan Resep', ExpenseClassification.directMaterial),
      ('Pemasaran, Admin & Bank', ExpenseClassification.periodExpense),
      ('Pengeluaran Tak Terduga & Lain-lain', ExpenseClassification.unexpectedExpense),
    ];
    var inserted = 0;
    for (var i = 0; i < presets.length; i++) {
      final (name, cls) = presets[i];
      if (categories.any((c) => c.workspaceId == workspaceId && c.name == name)) {
        continue;
      }
      categories.add(
        ExpenseCategory(
          id: 'cat-preset-${_seq++}',
          workspaceId: workspaceId,
          name: name,
          defaultClassification: cls,
          isSystemPreset: true,
          sortOrder: (i + 1) * 10,
        ),
      );
      inserted += 1;
    }
    return inserted;
  }

  @override
  Future<ExpenseCategory> createCategory({
    required String workspaceId,
    required ExpenseCategoryInput input,
  }) async {
    final trimmed = input.name.trim();
    if (trimmed.isEmpty) {
      throw const ValidationFailure(message: 'Nama kategori wajib diisi.');
    }
    final created = ExpenseCategory(
      id: 'cat-${_seq++}',
      workspaceId: workspaceId,
      name: trimmed,
      defaultClassification: input.defaultClassification,
      description: input.description,
    );
    categories.add(created);
    return created;
  }

  @override
  Future<ExpenseCategory> updateCategory({
    required String categoryId,
    required ExpenseCategoryInput input,
  }) async {
    final idx = categories.indexWhere((c) => c.id == categoryId);
    if (idx < 0) {
      throw const ValidationFailure(message: 'Kategori pengeluaran tidak ditemukan.');
    }
    final old = categories[idx];
    final updated = ExpenseCategory(
      id: old.id,
      workspaceId: old.workspaceId,
      name: input.name.trim(),
      defaultClassification: input.defaultClassification,
      description: input.description,
      isSystemPreset: old.isSystemPreset,
      isActive: old.isActive,
      sortOrder: old.sortOrder,
      defaultAllocations: old.defaultAllocations,
    );
    categories[idx] = updated;
    return updated;
  }

  @override
  Future<ExpenseCategory> setCategoryActive({
    required String categoryId,
    required bool isActive,
  }) async {
    final idx = categories.indexWhere((c) => c.id == categoryId);
    if (idx < 0) {
      throw const ValidationFailure(message: 'Kategori pengeluaran tidak ditemukan.');
    }
    final old = categories[idx];
    final updated = ExpenseCategory(
      id: old.id,
      workspaceId: old.workspaceId,
      name: old.name,
      defaultClassification: old.defaultClassification,
      description: old.description,
      isSystemPreset: old.isSystemPreset,
      isActive: isActive,
      sortOrder: old.sortOrder,
      defaultAllocations: old.defaultAllocations,
    );
    categories[idx] = updated;
    return updated;
  }

  @override
  Future<void> saveCategoryDefaultAllocations({
    required String categoryId,
    required List<AllocationDraftItem> items,
  }) async {
    if (items.isNotEmpty) {
      AllocationMath.buildRpcItems(items);
    }
    lastSavedDefaultAllocations = List.of(items);
    final idx = categories.indexWhere((c) => c.id == categoryId);
    if (idx < 0) return;
    final old = categories[idx];
    categories[idx] = ExpenseCategory(
      id: old.id,
      workspaceId: old.workspaceId,
      name: old.name,
      defaultClassification: old.defaultClassification,
      description: old.description,
      isSystemPreset: old.isSystemPreset,
      isActive: old.isActive,
      sortOrder: old.sortOrder,
      defaultAllocations: items
          .map(
            (i) => CategoryDefaultAllocation(
              categoryId: categoryId,
              activityId: i.activityId,
              sharePct: i.sharePct,
            ),
          )
          .toList(growable: false),
    );
  }

  @override
  Future<List<ExpenseRecord>> listExpenses({
    required String workspaceId,
    required DateTime period,
    String? categoryId,
    ExpenseClassification? classification,
    String? search,
  }) async {
    final norm = normalizePeriod(period);
    final q = search?.trim().toLowerCase() ?? '';
    return expenses
        .where(
          (e) =>
              e.workspaceId == workspaceId &&
              normalizePeriod(e.period) == norm &&
              (categoryId == null || e.categoryId == categoryId) &&
              (classification == null || e.classification == classification) &&
              (q.isEmpty || e.name.toLowerCase().contains(q)),
        )
        .toList()
      ..sort((a, b) => b.transactionDate.compareTo(a.transactionDate));
  }

  @override
  Future<List<ExpenseRecord>> listAllExpenses({
    required String workspaceId,
  }) async {
    return expenses
        .where((e) => e.workspaceId == workspaceId)
        .toList(growable: false);
  }

  @override
  Future<ExpenseRecord> getExpense({required String id}) async {
    return expenses.firstWhere(
      (e) => e.id == id,
      orElse: () => throw const ValidationFailure(
        message: 'Transaksi pengeluaran tidak ditemukan.',
      ),
    );
  }

  @override
  Future<ExpenseRecord> saveExpense({
    required String workspaceId,
    required ExpenseInput input,
    Uint8List? newReceiptBytes,
  }) async {
    ExpenseAggregator.buildSaveExpensePayload(
      workspaceId: workspaceId,
      input: input,
    );
    lastSavedInput = input;
    final cat = categories.where((c) => c.id == input.categoryId).firstOrNull;
    final id = input.id ?? 'exp-${_seq++}';
    final rcId = input.classification.isAbcEligible
        ? (input.allocationMode == ExpenseAllocationMode.individual
            ? 'rc-ind-$id'
            : 'rc-cat-${input.categoryId}-${formatPeriodSql(input.period)}')
        : null;
    final saved = ExpenseRecord(
      id: id,
      workspaceId: workspaceId,
      categoryId: input.categoryId,
      categoryName: cat?.name ?? 'Kategori',
      name: input.name.trim(),
      classification: input.classification,
      amount: input.amount,
      transactionDate: input.transactionDate,
      period: normalizePeriod(input.period),
      paymentMethod: input.paymentMethod,
      notes: input.notes,
      receiptPath: newReceiptBytes != null
          ? '$workspaceId/mock-receipt.webp'
          : (input.includeReceiptPath ? input.receiptPath : null),
      isEstimate: input.isEstimate,
      sourceNote: input.sourceNote.trim(),
      allocationMode: input.classification.isAbcEligible
          ? input.allocationMode
          : ExpenseAllocationMode.categoryPool,
      resourceCostId: rcId,
      recurringTemplateId: input.recurringTemplateId,
      sourceType: RecordSourceType.userEntry,
      createdAt: DateTime.now(),
    );
    final idx = expenses.indexWhere((e) => e.id == id);
    if (idx >= 0) {
      expenses[idx] = saved;
    } else {
      expenses.add(saved);
    }
    return saved;
  }

  @override
  Future<void> deleteExpense({required String id}) async {
    lastDeletedId = id;
    expenses.removeWhere((e) => e.id == id);
  }

  @override
  Future<String?> createReceiptSignedUrl(String receiptPath) async => null;

  @override
  Future<List<RecurringExpenseTemplate>> listRecurringTemplates({
    required String workspaceId,
  }) async {
    return templates
        .where((t) => t.workspaceId == workspaceId)
        .toList(growable: false);
  }

  @override
  Future<RecurringExpenseTemplate> createRecurringTemplate({
    required String workspaceId,
    required RecurringExpenseInput input,
  }) async {
    SupabaseExpenseRepository.buildTemplatePayload(input);
    final cat = categories.where((c) => c.id == input.categoryId).firstOrNull;
    final created = RecurringExpenseTemplate(
      id: 'tpl-${_seq++}',
      workspaceId: workspaceId,
      categoryId: input.categoryId,
      categoryName: cat?.name,
      name: input.name.trim(),
      classification: input.classification,
      defaultAmount: input.defaultAmount,
      paymentMethod: input.paymentMethod,
      dayOfMonth: input.dayOfMonth,
      allocationMode: input.allocationMode,
      isEstimateDefault: input.isEstimateDefault,
      sourceNoteDefault: input.sourceNoteDefault,
      notes: input.notes,
      isActive: input.isActive,
    );
    templates.add(created);
    return created;
  }

  @override
  Future<RecurringExpenseTemplate> updateRecurringTemplate({
    required String templateId,
    required RecurringExpenseInput input,
  }) async {
    SupabaseExpenseRepository.buildTemplatePayload(input);
    final idx = templates.indexWhere((t) => t.id == templateId);
    final old = templates[idx];
    final cat = categories.where((c) => c.id == input.categoryId).firstOrNull;
    final updated = RecurringExpenseTemplate(
      id: old.id,
      workspaceId: old.workspaceId,
      categoryId: input.categoryId,
      categoryName: cat?.name,
      name: input.name.trim(),
      classification: input.classification,
      defaultAmount: input.defaultAmount,
      paymentMethod: input.paymentMethod,
      dayOfMonth: input.dayOfMonth,
      allocationMode: input.allocationMode,
      isEstimateDefault: input.isEstimateDefault,
      sourceNoteDefault: input.sourceNoteDefault,
      notes: input.notes,
      isActive: input.isActive,
    );
    templates[idx] = updated;
    return updated;
  }

  @override
  Future<void> deleteRecurringTemplate({required String templateId}) async {
    templates.removeWhere((t) => t.id == templateId);
  }

  @override
  Future<int> applyRecurringExpenses({
    required String workspaceId,
    required DateTime period,
    List<String>? templateIds,
  }) async {
    applyRecurringCalls += 1;
    final norm = normalizePeriod(period);
    var created = 0;
    for (final tpl in templates) {
      if (tpl.workspaceId != workspaceId || !tpl.isActive) continue;
      if (templateIds != null && !templateIds.contains(tpl.id)) continue;
      final alreadyExists = expenses.any(
        (e) => e.recurringTemplateId == tpl.id && normalizePeriod(e.period) == norm,
      );
      if (alreadyExists) continue;
      await saveExpense(
        workspaceId: workspaceId,
        input: ExpenseInput(
          categoryId: tpl.categoryId,
          name: tpl.name,
          classification: tpl.classification,
          amount: tpl.defaultAmount,
          transactionDate: DateTime(norm.year, norm.month, tpl.dayOfMonth),
          period: norm,
          paymentMethod: tpl.paymentMethod,
          isEstimate: tpl.isEstimateDefault,
          sourceNote: tpl.sourceNoteDefault,
          allocationMode: tpl.allocationMode,
          recurringTemplateId: tpl.id,
        ),
      );
      created += 1;
    }
    return created;
  }

  @override
  Future<ExpensePeriodSummary> getPeriodSummary({
    required String workspaceId,
    required DateTime period,
  }) async {
    final map = {
      for (final c in categories.where((c) => c.workspaceId == workspaceId))
        c.id: c,
    };
    return ExpenseAggregator.summarizePeriod(
      period: period,
      allRecords: expenses.where((e) => e.workspaceId == workspaceId).toList(),
      categoriesById: map,
    );
  }

  @override
  Future<FullCostReconciliation> getFullCostReconciliation({
    required String workspaceId,
    required DateTime period,
  }) async {
    final summary = await getPeriodSummary(
      workspaceId: workspaceId,
      period: period,
    );
    final resourceTotal = summary.abcEligibleTotal + manualResourceCostTotal;
    return FullCostReconciliation(
      period: normalizePeriod(period),
      expenseSummary: summary,
      abcEligibleExpenseTotal: summary.abcEligibleTotal,
      syncedResourceCostTotal: summary.abcEligibleTotal,
      manualResourceCostTotal: manualResourceCostTotal,
      syncGap: Decimal.zero,
      resourceTotal: resourceTotal,
      allocatedTotal: resourceTotal,
      unallocatedTotal: Decimal.zero,
      absorbedTotal: absorbedTotal,
      unusedTotal: unusedTotal > Decimal.zero
          ? unusedTotal
          : (resourceTotal - absorbedTotal),
      directMaterialInvoices: summary.directMaterialTotal,
      theoreticalRecipeMaterial: theoreticalRecipeMaterial,
      materialPurchaseVariance:
          summary.directMaterialTotal - theoreticalRecipeMaterial,
    );
  }

  @override
  Future<int> copyExpensesToPeriod({
    required String workspaceId,
    required DateTime targetPeriod,
    required List<CopyExpenseItemInput> items,
  }) async {
    final norm = normalizePeriod(targetPeriod);
    final lastDay = DateTime(norm.year, norm.month + 1, 0).day;
    var inserted = 0;
    for (final item in items) {
      final exists = expenses.any(
        (e) =>
            e.workspaceId == workspaceId &&
            e.copiedFromExpenseId == item.sourceExpenseId &&
            normalizePeriod(e.period) == norm,
      );
      if (exists) continue;
      final cat = categories.where((c) => c.id == item.categoryId).firstOrNull;
      final day = item.dayOfMonth.clamp(1, lastDay);
      final id = 'exp-copy-${_seq++}';
      expenses.add(
        ExpenseRecord(
          id: id,
          workspaceId: workspaceId,
          categoryId: item.categoryId,
          categoryName: cat?.name ?? 'Kategori',
          name: item.name.trim(),
          classification: item.classification,
          amount: item.amount,
          transactionDate: DateTime(norm.year, norm.month, day),
          period: norm,
          paymentMethod: item.paymentMethod,
          notes: item.notes,
          isEstimate: true,
          sourceNote: 'Salinan bulan sebelumnya (nilai awal — silakan sesuaikan)',
          sourceType: RecordSourceType.userEntry,
          copiedFromExpenseId: item.sourceExpenseId,
          createdAt: DateTime.now(),
        ),
      );
      inserted += 1;
    }
    return inserted;
  }

  @override
  Future<PeriodDataOrigin> getPeriodDataOrigin({
    required String workspaceId,
    required DateTime period,
  }) async {
    final norm = normalizePeriod(period);
    final list = expenses.where(
      (e) => e.workspaceId == workspaceId && normalizePeriod(e.period) == norm,
    );
    var seedCnt = 0;
    var userCnt = 0;
    for (final e in list) {
      if (e.isSeedSimulation) {
        seedCnt += 1;
      } else {
        userCnt += 1;
      }
    }
    return PeriodDataOrigin(
      period: norm,
      expenseSeedCount: seedCnt,
      expenseUserCount: userCnt,
      calcSeedCount: 0,
      calcUserCount: 0,
    );
  }
}
