import 'package:allamanda_hpp/core/errors/app_failure.dart';
import 'package:allamanda_hpp/core/period/period_provider.dart';
import 'package:allamanda_hpp/features/costs/domain/cost_models.dart';
import 'package:decimal/decimal.dart';
import 'package:flutter/foundation.dart';

/// Formats a calendar date as SQL `YYYY-MM-DD`.
String formatDateSql(DateTime dt) {
  final year = dt.year.toString().padLeft(4, '0');
  final month = dt.month.toString().padLeft(2, '0');
  final day = dt.day.toString().padLeft(2, '0');
  return '$year-$month-$day';
}

const List<String> _monthsShort = <String>[
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'Mei',
  'Jun',
  'Jul',
  'Agu',
  'Sep',
  'Okt',
  'Nov',
  'Des',
];

/// Formats a calendar date compactly in Indonesian, e.g. `14 Okt 2026`.
String formatDateIndonesian(DateTime dt) =>
    '${dt.day} ${_monthsShort[dt.month - 1]} ${dt.year}';

/// Data provenance enum `public.record_source_type` (migration 0010).
///
/// Clearly distinguishes initial seeded simulation rows from user-entered rows
/// inside the single unified primary workspace.
enum RecordSourceType {
  seedSimulation('seed_simulation', 'Simulasi awal'),
  userEntry('user_entry', 'Dicatat pengguna');

  const RecordSourceType(this.dbValue, this.label);

  final String dbValue;
  final String label;

  static RecordSourceType fromDbValue(String? value) {
    return RecordSourceType.values.firstWhere(
      (item) => item.dbValue == value,
      orElse: () => RecordSourceType.userEntry,
    );
  }
}

/// Database enum `public.expense_classification` (migration 0007).
///
/// Plain Indonesian labels for coffee shop owners (no technical accounting jargon),
/// while preserving exact anti-double-counting allocation semantics on the server.
enum ExpenseClassification {
  abcLabor(
    dbValue: 'abc_labor',
    label: 'Gaji & Tenaga Kerja (Masuk HPP)',
    shortLabel: 'Tenaga Kerja',
    explanation:
        'Dihitung otomatis dalam HPP produk (mis. gaji pokok & lembur barista).',
    isAbcEligible: true,
    isDirect: false,
  ),
  abcOverhead(
    dbValue: 'abc_overhead',
    label: 'Operasional Produksi (Masuk HPP)',
    shortLabel: 'Operasional',
    explanation:
        'Dibagikan otomatis ke HPP produk (listrik, air, gas, sewa bar, perawatan, penyusutan).',
    isAbcEligible: true,
    isDirect: false,
  ),
  directMaterial(
    dbValue: 'direct_material',
    label: 'Belanja Bahan Baku & Kemasan',
    shortLabel: 'Bahan Baku',
    explanation:
        'Tercatat di total belanja bulanan. Tidak dihitung ulang ke biaya operasional karena sudah masuk lewat resep menu.',
    isAbcEligible: false,
    isDirect: true,
  ),
  periodExpense(
    dbValue: 'period_expense',
    label: 'Biaya Usaha Lainnya (Non-HPP)',
    shortLabel: 'Non-HPP',
    explanation:
        'Biaya rutin di luar pembuatan menu (Wi-Fi pelanggan, promosi, admin bank, sewa area duduk).',
    isAbcEligible: false,
    isDirect: false,
  ),
  unexpectedExpense(
    dbValue: 'unexpected_expense',
    label: 'Biaya Tak Terduga',
    shortLabel: 'Tak Terduga',
    explanation:
        'Pengeluaran darurat/mendadak (perbaikan alat rusak, denda) agar harga jual menu tetap stabil.',
    isAbcEligible: false,
    isDirect: false,
  );

  const ExpenseClassification({
    required this.dbValue,
    required this.label,
    required this.shortLabel,
    required this.explanation,
    required this.isAbcEligible,
    required this.isDirect,
  });

  final String dbValue;
  final String label;
  final String shortLabel;
  final String explanation;
  final bool isAbcEligible;
  final bool isDirect;

  static ExpenseClassification fromDbValue(String? value) {
    return ExpenseClassification.values.firstWhere(
      (item) => item.dbValue == value,
      orElse: () => ExpenseClassification.abcOverhead,
    );
  }
}

/// Database enum `public.payment_method` (migration 0007).
enum PaymentMethod {
  cash('cash', 'Tunai', true),
  bankTransfer('bank_transfer', 'Transfer Bank', true),
  qrisEwallet('qris_ewallet', 'QRIS / E-Wallet', true),
  card('card', 'Kartu Debit/Kredit', true),
  nonCash('non_cash', 'Non-Kas (Penyusutan)', false);

  const PaymentMethod(this.dbValue, this.label, this.isCash);

  final String dbValue;
  final String label;
  final bool isCash;

  static PaymentMethod fromDbValue(String? value) {
    return PaymentMethod.values.firstWhere(
      (item) => item.dbValue == value,
      orElse: () => PaymentMethod.bankTransfer,
    );
  }
}

/// Database enum `public.expense_allocation_mode` (migration 0007).
enum ExpenseAllocationMode {
  categoryPool(
    'category_pool',
    'Gabung ke Pool Kategori',
    'Seluruh transaksi bulan ini pada kategori yang sama digabung menjadi 1 biaya sumber daya ABC.',
  ),
  individual(
    'individual',
    'Alokasi Khusus Transaksi Ini',
    'Membuat 1 biaya sumber daya ABC terpisah dengan pembagian aktivitas khusus transaksi ini.',
  );

  const ExpenseAllocationMode(this.dbValue, this.label, this.description);

  final String dbValue;
  final String label;
  final String description;

  static ExpenseAllocationMode fromDbValue(String? value) {
    return ExpenseAllocationMode.values.firstWhere(
      (item) => item.dbValue == value,
      orElse: () => ExpenseAllocationMode.categoryPool,
    );
  }
}

/// Default Stage-1 allocation line on an expense category (`expense_category_default_allocations`).
@immutable
class CategoryDefaultAllocation {
  const CategoryDefaultAllocation({
    required this.categoryId,
    required this.activityId,
    this.activityName,
    required this.sharePct,
  });

  final String categoryId;
  final String activityId;
  final String? activityName;
  final Decimal sharePct;
}

/// Immutable operational expense category (`public.expense_categories`).
@immutable
class ExpenseCategory {
  const ExpenseCategory({
    required this.id,
    required this.workspaceId,
    required this.name,
    required this.defaultClassification,
    this.description,
    this.isSystemPreset = false,
    this.isActive = true,
    this.sortOrder = 100,
    this.defaultAllocations = const [],
  });

  final String id;
  final String workspaceId;
  final String name;
  final ExpenseClassification defaultClassification;
  final String? description;
  final bool isSystemPreset;
  final bool isActive;
  final int sortOrder;
  final List<CategoryDefaultAllocation> defaultAllocations;

  Decimal get defaultAllocatedPercent =>
      defaultAllocations.fold(Decimal.zero, (sum, a) => sum + a.sharePct);

  bool get hasValidDefaultAllocation =>
      defaultAllocations.isNotEmpty &&
      defaultAllocatedPercent == Decimal.fromInt(100);
}

@immutable
class ExpenseCategoryInput {
  const ExpenseCategoryInput({
    required this.name,
    required this.defaultClassification,
    this.description,
  });

  final String name;
  final ExpenseClassification defaultClassification;
  final String? description;
}

/// Immutable single operational expense transaction (`public.expenses`).
@immutable
class ExpenseRecord {
  const ExpenseRecord({
    required this.id,
    required this.workspaceId,
    required this.categoryId,
    this.categoryName,
    required this.name,
    required this.classification,
    required this.amount,
    required this.transactionDate,
    required this.period,
    required this.paymentMethod,
    this.notes,
    this.receiptPath,
    required this.isEstimate,
    this.sourceNote,
    this.allocationMode = ExpenseAllocationMode.categoryPool,
    this.resourceCostId,
    this.recurringTemplateId,
    this.sourceType = RecordSourceType.userEntry,
    this.copiedFromExpenseId,
    this.createdAt,
  });

  final String id;
  final String workspaceId;
  final String categoryId;
  final String? categoryName;
  final String name;
  final ExpenseClassification classification;
  final Decimal amount;
  final DateTime transactionDate;
  final DateTime period;
  final PaymentMethod paymentMethod;
  final String? notes;
  final String? receiptPath;
  final bool isEstimate;
  final String? sourceNote;
  final ExpenseAllocationMode allocationMode;
  final String? resourceCostId;
  final String? recurringTemplateId;
  final RecordSourceType sourceType;
  final String? copiedFromExpenseId;
  final DateTime? createdAt;

  bool get isSeedSimulation => sourceType == RecordSourceType.seedSimulation;

  bool get isAbcSynced =>
      classification.isAbcEligible && resourceCostId != null;

  bool get hasReceipt =>
      receiptPath != null && receiptPath!.trim().isNotEmpty;
}

/// Checked & editable previous-month expense row submitted to `copy_expenses_to_period()`.
@immutable
class CopyExpenseItemInput {
  const CopyExpenseItemInput({
    required this.sourceExpenseId,
    required this.categoryId,
    required this.name,
    required this.classification,
    required this.amount,
    required this.dayOfMonth,
    required this.paymentMethod,
    this.notes,
  });

  final String sourceExpenseId;
  final String categoryId;
  final String name;
  final ExpenseClassification classification;
  final Decimal amount;
  final int dayOfMonth;
  final PaymentMethod paymentMethod;
  final String? notes;

  Map<String, dynamic> toRpcJson() => <String, dynamic>{
        'source_expense_id': sourceExpenseId,
        'category_id': categoryId,
        'name': name.trim(),
        'classification': classification.dbValue,
        'amount': amount.toString(),
        'day_of_month': dayOfMonth,
        'payment_method': paymentMethod.dbValue,
        if (notes != null && notes!.trim().isNotEmpty) 'notes': notes!.trim(),
      };
}

/// Provenance summary for a single month returned by `period_data_origin()`.
@immutable
class PeriodDataOrigin {
  const PeriodDataOrigin({
    required this.period,
    required this.expenseSeedCount,
    required this.expenseUserCount,
    required this.calcSeedCount,
    required this.calcUserCount,
  });

  factory PeriodDataOrigin.empty(DateTime period) => PeriodDataOrigin(
        period: normalizePeriod(period),
        expenseSeedCount: 0,
        expenseUserCount: 0,
        calcSeedCount: 0,
        calcUserCount: 0,
      );

  final DateTime period;
  final int expenseSeedCount;
  final int expenseUserCount;
  final int calcSeedCount;
  final int calcUserCount;

  bool get hasSeedSimulation => (expenseSeedCount + calcSeedCount) > 0;

  bool get isAllSeedSimulation =>
      hasSeedSimulation && (expenseUserCount + calcUserCount) == 0;

  /// Understated disclosure text for reports/detail views (returns null for pure user periods).
  String? get subtleNote {
    if (!hasSeedSimulation) return null;
    if (isAllSeedSimulation) {
      return 'Data ${formatPeriodIndonesian(period)} merupakan simulasi awal untuk referensi presentasi dan dapat diubah atau dihapus kapan saja.';
    }
    return 'Sebagian data ${formatPeriodIndonesian(period)} ($expenseSeedCount transaksi) masih berasal dari simulasi awal dan dapat disesuaikan dengan nota aktual.';
  }
}

/// Validated draft submitted to atomic `public.save_expense(jsonb)`.
@immutable
class ExpenseInput {
  const ExpenseInput({
    this.id,
    required this.categoryId,
    required this.name,
    required this.classification,
    required this.amount,
    required this.transactionDate,
    required this.period,
    required this.paymentMethod,
    this.notes,
    this.receiptPath,
    this.includeReceiptPath = false,
    required this.isEstimate,
    required this.sourceNote,
    this.allocationMode = ExpenseAllocationMode.categoryPool,
    this.recurringTemplateId,
    this.inlineAllocations,
  });

  final String? id;
  final String categoryId;
  final String name;
  final ExpenseClassification classification;
  final Decimal amount;
  final DateTime transactionDate;
  final DateTime period;
  final PaymentMethod paymentMethod;
  final String? notes;
  final String? receiptPath;
  final bool includeReceiptPath;
  final bool isEstimate;
  final String sourceNote;
  final ExpenseAllocationMode allocationMode;
  final String? recurringTemplateId;
  final List<AllocationDraftItem>? inlineAllocations;
}

/// Immutable recurring expense template (`public.recurring_expense_templates`).
@immutable
class RecurringExpenseTemplate {
  const RecurringExpenseTemplate({
    required this.id,
    required this.workspaceId,
    required this.categoryId,
    this.categoryName,
    required this.name,
    required this.classification,
    required this.defaultAmount,
    required this.paymentMethod,
    required this.dayOfMonth,
    this.allocationMode = ExpenseAllocationMode.categoryPool,
    this.isEstimateDefault = true,
    this.sourceNoteDefault = 'Perkiraan rutin bulanan',
    this.notes,
    this.isActive = true,
  });

  final String id;
  final String workspaceId;
  final String categoryId;
  final String? categoryName;
  final String name;
  final ExpenseClassification classification;
  final Decimal defaultAmount;
  final PaymentMethod paymentMethod;
  final int dayOfMonth;
  final ExpenseAllocationMode allocationMode;
  final bool isEstimateDefault;
  final String sourceNoteDefault;
  final String? notes;
  final bool isActive;
}

@immutable
class RecurringExpenseInput {
  const RecurringExpenseInput({
    required this.categoryId,
    required this.name,
    required this.classification,
    required this.defaultAmount,
    required this.paymentMethod,
    required this.dayOfMonth,
    this.allocationMode = ExpenseAllocationMode.categoryPool,
    this.isEstimateDefault = true,
    required this.sourceNoteDefault,
    this.notes,
    this.isActive = true,
  });

  final String categoryId;
  final String name;
  final ExpenseClassification classification;
  final Decimal defaultAmount;
  final PaymentMethod paymentMethod;
  final int dayOfMonth;
  final ExpenseAllocationMode allocationMode;
  final bool isEstimateDefault;
  final String sourceNoteDefault;
  final String? notes;
  final bool isActive;
}

/// Category total line returned by `expense_period_summary`.
@immutable
class CategoryExpenseBreakdown {
  const CategoryExpenseBreakdown({
    required this.categoryId,
    required this.categoryName,
    required this.classification,
    required this.transactionCount,
    required this.totalAmount,
    required this.abcAmount,
    required this.cashAmount,
  });

  final String categoryId;
  final String categoryName;
  final ExpenseClassification classification;
  final int transactionCount;
  final Decimal totalAmount;
  final Decimal abcAmount;
  final Decimal cashAmount;

  Decimal sharePercentOf(Decimal grandTotal) {
    if (grandTotal <= Decimal.zero) return Decimal.zero;
    return ((totalAmount * Decimal.fromInt(100)) / grandTotal)
        .toDecimal(scaleOnInfinitePrecision: 2);
  }
}

/// Exact monthly expense summary parsed from `expense_period_summary()` TEXT numerics.
@immutable
class ExpensePeriodSummary {
  const ExpensePeriodSummary({
    required this.period,
    required this.previousPeriod,
    required this.transactionCount,
    required this.estimateCount,
    required this.totalAll,
    required this.totalCash,
    required this.totalNonCash,
    required this.directMaterialTotal,
    required this.abcLaborTotal,
    required this.abcOverheadTotal,
    required this.abcEligibleTotal,
    required this.periodExpenseTotal,
    required this.unexpectedExpenseTotal,
    required this.previousPeriodTotal,
    required this.deltaVsPrevious,
    this.byCategory = const [],
  });

  factory ExpensePeriodSummary.empty(DateTime period) {
    final normalized = normalizePeriod(period);
    final prev = DateTime(normalized.year, normalized.month - 1, 1);
    return ExpensePeriodSummary(
      period: normalized,
      previousPeriod: prev,
      transactionCount: 0,
      estimateCount: 0,
      totalAll: Decimal.zero,
      totalCash: Decimal.zero,
      totalNonCash: Decimal.zero,
      directMaterialTotal: Decimal.zero,
      abcLaborTotal: Decimal.zero,
      abcOverheadTotal: Decimal.zero,
      abcEligibleTotal: Decimal.zero,
      periodExpenseTotal: Decimal.zero,
      unexpectedExpenseTotal: Decimal.zero,
      previousPeriodTotal: Decimal.zero,
      deltaVsPrevious: Decimal.zero,
    );
  }

  final DateTime period;
  final DateTime previousPeriod;
  final int transactionCount;
  final int estimateCount;
  final Decimal totalAll;
  final Decimal totalCash;
  final Decimal totalNonCash;
  final Decimal directMaterialTotal;
  final Decimal abcLaborTotal;
  final Decimal abcOverheadTotal;
  final Decimal abcEligibleTotal;
  final Decimal periodExpenseTotal;
  final Decimal unexpectedExpenseTotal;
  final Decimal previousPeriodTotal;
  final Decimal deltaVsPrevious;
  final List<CategoryExpenseBreakdown> byCategory;

  bool get isEmpty => transactionCount == 0 && totalAll == Decimal.zero;

  int get actualCount => transactionCount - estimateCount;

  /// Indirect expenses = everything except direct raw material purchases.
  Decimal get indirectTotal =>
      abcLaborTotal + abcOverheadTotal + periodExpenseTotal + unexpectedExpenseTotal;

  /// Non-ABC expenses = direct materials + period + unexpected.
  Decimal get nonAbcTotal =>
      directMaterialTotal + periodExpenseTotal + unexpectedExpenseTotal;

  /// Percentage change vs previous month (`null` when previous period is 0).
  Decimal? get deltaPercentVsPrevious {
    if (previousPeriodTotal <= Decimal.zero) return null;
    return ((deltaVsPrevious * Decimal.fromInt(100)) / previousPeriodTotal)
        .toDecimal(scaleOnInfinitePrecision: 2);
  }
}

/// Three-tier Expense → ABC Pool → Absorbed/Unused reconciliation (`full_cost_reconciliation`).
@immutable
class FullCostReconciliation {
  const FullCostReconciliation({
    required this.period,
    required this.expenseSummary,
    required this.abcEligibleExpenseTotal,
    required this.syncedResourceCostTotal,
    required this.manualResourceCostTotal,
    required this.syncGap,
    required this.resourceTotal,
    required this.allocatedTotal,
    required this.unallocatedTotal,
    required this.absorbedTotal,
    required this.unusedTotal,
    required this.directMaterialInvoices,
    required this.theoreticalRecipeMaterial,
    required this.materialPurchaseVariance,
  });

  final DateTime period;
  final ExpensePeriodSummary expenseSummary;
  final Decimal abcEligibleExpenseTotal;
  final Decimal syncedResourceCostTotal;
  final Decimal manualResourceCostTotal;
  final Decimal syncGap;
  final Decimal resourceTotal;
  final Decimal allocatedTotal;
  final Decimal unallocatedTotal;
  final Decimal absorbedTotal;
  final Decimal unusedTotal;
  final Decimal directMaterialInvoices;
  final Decimal theoreticalRecipeMaterial;
  final Decimal materialPurchaseVariance;

  bool get syncIdentityHolds => syncGap == Decimal.zero;

  bool get resourceIdentityHolds =>
      (allocatedTotal + unallocatedTotal - resourceTotal).abs() <=
      Decimal.parse('0.01');

  bool get poolIdentityHolds =>
      (absorbedTotal + unusedTotal - allocatedTotal).abs() <=
      Decimal.parse('0.01');

  Decimal? get materialVariancePercent {
    if (theoreticalRecipeMaterial <= Decimal.zero) return null;
    return ((materialPurchaseVariance * Decimal.fromInt(100)) /
            theoreticalRecipeMaterial)
        .toDecimal(scaleOnInfinitePrecision: 2);
  }
}

/// Aggregated point for multi-month operational expense trend charts (no `double`).
@immutable
class MonthlyExpenseTrendPoint {
  const MonthlyExpenseTrendPoint({
    required this.period,
    required this.totalAll,
    required this.totalCash,
    required this.abcEligibleTotal,
    required this.directMaterialTotal,
    required this.periodExpenseTotal,
    required this.unexpectedExpenseTotal,
    required this.transactionCount,
  });

  final DateTime period;
  final Decimal totalAll;
  final Decimal totalCash;
  final Decimal abcEligibleTotal;
  final Decimal directMaterialTotal;
  final Decimal periodExpenseTotal;
  final Decimal unexpectedExpenseTotal;
  final int transactionCount;
}

/// Pure-Decimal helper functions for validating payloads & building multi-month trends.
abstract final class ExpenseAggregator {
  /// Validates [ExpenseInput] and serializes exact numeric strings for `save_expense(jsonb)`.
  static Map<String, dynamic> buildSaveExpensePayload({
    required String workspaceId,
    required ExpenseInput input,
  }) {
    final trimmedName = input.name.trim();
    if (trimmedName.isEmpty) {
      throw const ValidationFailure(
        message: 'Nama pengeluaran wajib diisi.',
        actionHint: 'Masukkan nama transaksi (mis. Token Listrik PLN atau Gaji Barista).',
      );
    }
    if (input.categoryId.trim().isEmpty) {
      throw const ValidationFailure(
        message: 'Kategori pengeluaran wajib dipilih.',
      );
    }
    if (input.amount <= Decimal.zero) {
      throw const ValidationFailure(
        message: 'Nominal pengeluaran harus lebih dari 0.',
        actionHint: 'Masukkan nominal pengeluaran yang lebih besar dari Rp0.',
      );
    }
    final trimmedSource = input.sourceNote.trim();
    if (trimmedSource.isEmpty) {
      throw ValidationFailure(
        message: input.isEstimate
            ? 'Catatan sumber wajib diisi meski berstatus Estimasi.'
            : 'Data berstatus Aktual wajib menyertakan catatan bukti/sumber.',
        actionHint:
            'Isi catatan sumber (mis. Nota, Struk PLN, Slip gaji, atau Perkiraan awal).',
      );
    }

    final normalizedPeriod = normalizePeriod(input.period);
    final payload = <String, dynamic>{
      if (input.id != null && input.id!.trim().isNotEmpty) 'id': input.id,
      'workspace_id': workspaceId,
      'category_id': input.categoryId,
      'name': trimmedName,
      'classification': input.classification.dbValue,
      'amount': input.amount.toString(),
      'transaction_date': formatDateSql(input.transactionDate),
      'period': formatPeriodSql(normalizedPeriod),
      'payment_method': input.paymentMethod.dbValue,
      'notes': (input.notes?.trim().isEmpty ?? true) ? null : input.notes!.trim(),
      'is_estimate': input.isEstimate,
      'source_note': trimmedSource,
      'allocation_mode': input.classification.isAbcEligible
          ? input.allocationMode.dbValue
          : ExpenseAllocationMode.categoryPool.dbValue,
      if (input.recurringTemplateId != null &&
          input.recurringTemplateId!.trim().isNotEmpty)
        'recurring_template_id': input.recurringTemplateId,
      if (input.includeReceiptPath) 'receipt_path': input.receiptPath,
    };

    if (input.classification.isAbcEligible &&
        input.inlineAllocations != null &&
        input.inlineAllocations!.isNotEmpty) {
      payload['allocations'] =
          AllocationMath.buildRpcItems(input.inlineAllocations!);
    }

    return payload;
  }

  /// Groups a list of [ExpenseRecord] chronologically by month using exact [Decimal].
  static List<MonthlyExpenseTrendPoint> buildMonthlyTrends(
    List<ExpenseRecord> records,
  ) {
    final buckets = <DateTime, List<ExpenseRecord>>{};
    for (final rec in records) {
      final key = normalizePeriod(rec.period);
      buckets.putIfAbsent(key, () => <ExpenseRecord>[]).add(rec);
    }
    final sortedKeys = buckets.keys.toList()..sort();
    return sortedKeys.map((period) {
      final list = buckets[period]!;
      var total = Decimal.zero;
      var cash = Decimal.zero;
      var abc = Decimal.zero;
      var direct = Decimal.zero;
      var periodExp = Decimal.zero;
      var unexp = Decimal.zero;
      for (final e in list) {
        total += e.amount;
        if (e.paymentMethod.isCash) cash += e.amount;
        switch (e.classification) {
          case ExpenseClassification.abcLabor:
          case ExpenseClassification.abcOverhead:
            abc += e.amount;
          case ExpenseClassification.directMaterial:
            direct += e.amount;
          case ExpenseClassification.periodExpense:
            periodExp += e.amount;
          case ExpenseClassification.unexpectedExpense:
            unexp += e.amount;
        }
      }
      return MonthlyExpenseTrendPoint(
        period: period,
        totalAll: total,
        totalCash: cash,
        abcEligibleTotal: abc,
        directMaterialTotal: direct,
        periodExpenseTotal: periodExp,
        unexpectedExpenseTotal: unexp,
        transactionCount: list.length,
      );
    }).toList(growable: false);
  }

  /// Computes exact [ExpensePeriodSummary] from an in-memory record list (for previews/tests).
  static ExpensePeriodSummary summarizePeriod({
    required DateTime period,
    required List<ExpenseRecord> allRecords,
    required Map<String, ExpenseCategory> categoriesById,
  }) {
    final norm = normalizePeriod(period);
    final prev = DateTime(norm.year, norm.month - 1, 1);
    final current = allRecords.where((e) => normalizePeriod(e.period) == norm);
    final previous = allRecords.where((e) => normalizePeriod(e.period) == prev);

    var total = Decimal.zero;
    var cash = Decimal.zero;
    var nonCash = Decimal.zero;
    var direct = Decimal.zero;
    var abcLabor = Decimal.zero;
    var abcOvh = Decimal.zero;
    var periodExp = Decimal.zero;
    var unexp = Decimal.zero;
    var txCnt = 0;
    var estCnt = 0;

    final byCatAcc = <String, _CatAcc>{};

    for (final e in current) {
      txCnt += 1;
      if (e.isEstimate) estCnt += 1;
      total += e.amount;
      if (e.paymentMethod.isCash) {
        cash += e.amount;
      } else {
        nonCash += e.amount;
      }
      switch (e.classification) {
        case ExpenseClassification.directMaterial:
          direct += e.amount;
        case ExpenseClassification.abcLabor:
          abcLabor += e.amount;
        case ExpenseClassification.abcOverhead:
          abcOvh += e.amount;
        case ExpenseClassification.periodExpense:
          periodExp += e.amount;
        case ExpenseClassification.unexpectedExpense:
          unexp += e.amount;
      }

      final cat = categoriesById[e.categoryId];
      final acc = byCatAcc.putIfAbsent(
        e.categoryId,
        () => _CatAcc(
          categoryId: e.categoryId,
          categoryName: cat?.name ?? e.categoryName ?? 'Kategori',
          classification: cat?.defaultClassification ?? e.classification,
        ),
      );
      acc.count += 1;
      acc.total += e.amount;
      if (e.classification.isAbcEligible) acc.abc += e.amount;
      if (e.paymentMethod.isCash) acc.cash += e.amount;
    }

    var prevTotal = Decimal.zero;
    for (final e in previous) {
      prevTotal += e.amount;
    }

    final breakdown = byCatAcc.values
        .map(
          (a) => CategoryExpenseBreakdown(
            categoryId: a.categoryId,
            categoryName: a.categoryName,
            classification: a.classification,
            transactionCount: a.count,
            totalAmount: a.total,
            abcAmount: a.abc,
            cashAmount: a.cash,
          ),
        )
        .toList()
      ..sort((a, b) {
        final cmp = b.totalAmount.compareTo(a.totalAmount);
        return cmp != 0 ? cmp : a.categoryName.compareTo(b.categoryName);
      });

    return ExpensePeriodSummary(
      period: norm,
      previousPeriod: prev,
      transactionCount: txCnt,
      estimateCount: estCnt,
      totalAll: total,
      totalCash: cash,
      totalNonCash: nonCash,
      directMaterialTotal: direct,
      abcLaborTotal: abcLabor,
      abcOverheadTotal: abcOvh,
      abcEligibleTotal: abcLabor + abcOvh,
      periodExpenseTotal: periodExp,
      unexpectedExpenseTotal: unexp,
      previousPeriodTotal: prevTotal,
      deltaVsPrevious: total - prevTotal,
      byCategory: List.unmodifiable(breakdown),
    );
  }
}

class _CatAcc {
  _CatAcc({
    required this.categoryId,
    required this.categoryName,
    required this.classification,
  });

  final String categoryId;
  final String categoryName;
  final ExpenseClassification classification;
  int count = 0;
  Decimal total = Decimal.zero;
  Decimal abc = Decimal.zero;
  Decimal cash = Decimal.zero;
}
