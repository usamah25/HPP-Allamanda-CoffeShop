import 'dart:convert';

import 'package:allamanda_hpp/core/period/period_provider.dart';
import 'package:allamanda_hpp/core/theme/app_theme.dart';
import 'package:allamanda_hpp/features/auth/domain/auth_models.dart';
import 'package:allamanda_hpp/features/auth/presentation/auth_providers.dart';
import 'package:allamanda_hpp/features/expenses/domain/expense_models.dart';
import 'package:allamanda_hpp/features/expenses/presentation/expense_providers.dart';
import 'package:allamanda_hpp/features/history/data/calculation_history_repository.dart';
import 'package:allamanda_hpp/features/history/domain/calculation_history_models.dart';
import 'package:allamanda_hpp/features/history/presentation/history_providers.dart';
import 'package:allamanda_hpp/features/pricing/domain/pricing_models.dart';
import 'package:allamanda_hpp/features/reconciliation/data/reconciliation_repository.dart';
import 'package:allamanda_hpp/features/reconciliation/domain/reconciliation_models.dart';
import 'package:allamanda_hpp/features/reconciliation/presentation/reconciliation_providers.dart';
import 'package:allamanda_hpp/features/reports/data/excel_report_builder.dart';
import 'package:allamanda_hpp/features/reports/data/pdf_report_builder.dart';
import 'package:allamanda_hpp/features/reports/presentation/expense_report_tab.dart';
import 'package:decimal/decimal.dart';
import 'package:excel/excel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../expenses/fake_expense_repository.dart';

class _StubHistoryRepo implements CalculationHistoryRepository {
  @override
  Future<List<CalculationRecord>> listCalculations({
    required String workspaceId,
    DateTime? period,
    String? productId,
    int limit = 200,
  }) async =>
      const [];

  @override
  Future<CalculationRecord> getCalculation({required String id}) =>
      throw UnimplementedError();

  @override
  Future<String> saveCalculation({
    required String productId,
    required DateTime period,
    required PricingMethod method,
    required Decimal percent,
  }) async =>
      'id';
}

class _StubReconRepo implements ReconciliationRepository {
  @override
  Future<PeriodReconciliation> getReconciliation({
    required String workspaceId,
    required DateTime period,
  }) async =>
      PeriodReconciliation(
        period: period,
        resourceTotal: Decimal.zero,
        allocatedTotal: Decimal.zero,
        unallocatedTotal: Decimal.zero,
        absorbedTotal: Decimal.zero,
        unusedTotal: Decimal.zero,
        activities: const [],
      );
}

class _FixedPeriod extends SelectedPeriodController {
  _FixedPeriod(this._value);
  final DateTime _value;

  @override
  DateTime build() => _value;
}

void main() {
  test('PDF & Excel Period Reports include Pengeluaran sheet and summary when supplied', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final expenses = [
      ExpenseRecord(
        id: 'e-1',
        workspaceId: 'ws-1',
        categoryId: 'c-gaji',
        categoryName: 'Gaji & Upah Barista',
        name: 'Gaji Barista Nov',
        classification: ExpenseClassification.abcLabor,
        amount: Decimal.fromInt(8850000),
        transactionDate: DateTime(2026, 11, 28),
        period: DateTime(2026, 11, 1),
        paymentMethod: PaymentMethod.bankTransfer,
        isEstimate: false,
        sourceNote: 'Slip gaji Nov',
        resourceCostId: 'rc-1',
      ),
      ExpenseRecord(
        id: 'e-2',
        workspaceId: 'ws-1',
        categoryId: 'c-mat',
        categoryName: 'Pembelian Bahan Baku',
        name: 'Biji Kopi Arabika 20kg',
        classification: ExpenseClassification.directMaterial,
        amount: Decimal.fromInt(6400000),
        transactionDate: DateTime(2026, 11, 3),
        period: DateTime(2026, 11, 1),
        paymentMethod: PaymentMethod.bankTransfer,
        isEstimate: false,
        sourceNote: 'Nota roastery',
      ),
    ];

    final summary = ExpensePeriodSummary(
      period: DateTime(2026, 11, 1),
      previousPeriod: DateTime(2026, 10, 1),
      transactionCount: 2,
      estimateCount: 0,
      totalAll: Decimal.fromInt(15250000),
      totalCash: Decimal.fromInt(15250000),
      totalNonCash: Decimal.zero,
      directMaterialTotal: Decimal.fromInt(6400000),
      abcLaborTotal: Decimal.fromInt(8850000),
      abcOverheadTotal: Decimal.zero,
      abcEligibleTotal: Decimal.fromInt(8850000),
      periodExpenseTotal: Decimal.zero,
      unexpectedExpenseTotal: Decimal.zero,
      previousPeriodTotal: Decimal.fromInt(14000000),
      deltaVsPrevious: Decimal.fromInt(1250000),
    );

    final fullRecon = FullCostReconciliation(
      period: DateTime(2026, 11, 1),
      expenseSummary: summary,
      abcEligibleExpenseTotal: Decimal.fromInt(8850000),
      syncedResourceCostTotal: Decimal.fromInt(8850000),
      manualResourceCostTotal: Decimal.zero,
      syncGap: Decimal.zero,
      resourceTotal: Decimal.fromInt(8850000),
      allocatedTotal: Decimal.fromInt(8850000),
      unallocatedTotal: Decimal.zero,
      absorbedTotal: Decimal.fromInt(7500000),
      unusedTotal: Decimal.fromInt(1350000),
      directMaterialInvoices: Decimal.fromInt(6400000),
      theoreticalRecipeMaterial: Decimal.fromInt(6300000),
      materialPurchaseVariance: Decimal.fromInt(100000),
    );

    final pdfBytes = await PdfReportBuilder.buildPeriodReportPdf(
      workspaceName: 'Allamanda Demo',
      period: DateTime(2026, 11, 1),
      snapshots: const [],
      expenseSummary: summary,
      expenses: expenses,
      fullReconciliation: fullRecon,
      fonts: await PdfFontBundle.loadBundled(allowFallback: false),
    );
    expect(ascii.decode(pdfBytes.take(5).toList()), '%PDF-');
    expect(pdfBytes.length, greaterThan(1500));

    final xlsxBytes = ExcelReportBuilder.buildPeriodReportExcel(
      workspaceName: 'Allamanda Demo',
      period: DateTime(2026, 11, 1),
      snapshots: const [],
      expenseSummary: summary,
      expenses: expenses,
      fullReconciliation: fullRecon,
    );
    final decoded = Excel.decodeBytes(xlsxBytes);
    expect(decoded.tables.keys, containsAll(['Ringkasan', 'Riwayat_HPP', 'Rekonsiliasi', 'Pengeluaran']));
    final expSheet = decoded.tables['Pengeluaran']!;
    expect(expSheet.rows.length, 3); // header + 2 expenses
    expect(expSheet.rows[1][2]?.value.toString(), 'Gaji Barista Nov');
    expect(expSheet.rows[2][5]?.value.toString(), 'Tidak');
  });

  testWidgets('ExpenseReportTab renders multi-month summary and 3-tier reconciliation', (
    tester,
  ) async {
    final ws = Workspace(
      id: 'ws-1',
      name: 'Allamanda Demo',
      role: WorkspaceRole.owner,
      roundingStep: 500,
      capacityMode: CapacityMode.capacity,
      createdAt: DateTime(2026, 10, 1),
      isDemo: true,
    );
    final repo = FakeExpenseRepository(
      categories: const [
        ExpenseCategory(
          id: 'c-gaji',
          workspaceId: 'ws-1',
          name: 'Gaji & Upah Barista',
          defaultClassification: ExpenseClassification.abcLabor,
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
          id: 'e-oct',
          workspaceId: 'ws-1',
          categoryId: 'c-gaji',
          categoryName: 'Gaji & Upah Barista',
          name: 'Gaji Okt',
          classification: ExpenseClassification.abcLabor,
          amount: Decimal.fromInt(8400000),
          transactionDate: DateTime(2026, 10, 28),
          period: DateTime(2026, 10, 1),
          paymentMethod: PaymentMethod.bankTransfer,
          isEstimate: false,
          sourceNote: 'Slip Okt',
          resourceCostId: 'rc-oct',
        ),
        ExpenseRecord(
          id: 'e-nov',
          workspaceId: 'ws-1',
          categoryId: 'c-gaji',
          categoryName: 'Gaji & Upah Barista',
          name: 'Gaji Nov',
          classification: ExpenseClassification.abcLabor,
          amount: Decimal.fromInt(8850000),
          transactionDate: DateTime(2026, 11, 28),
          period: DateTime(2026, 11, 1),
          paymentMethod: PaymentMethod.bankTransfer,
          isEstimate: false,
          sourceNote: 'Slip Nov',
          resourceCostId: 'rc-nov',
        ),
      ],
      absorbedTotal: Decimal.fromInt(7500000),
      unusedTotal: Decimal.fromInt(1350000),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          activeWorkspaceProvider.overrideWithValue(ws),
          selectedPeriodProvider.overrideWith(
            () => _FixedPeriod(DateTime(2026, 11, 1)),
          ),
          expenseRepositoryProvider.overrideWithValue(repo),
          calculationHistoryRepositoryProvider
              .overrideWithValue(_StubHistoryRepo()),
          reconciliationRepositoryProvider.overrideWithValue(_StubReconRepo()),
        ],
        child: MaterialApp(
          theme: AppTheme.light(useGoogleFonts: false),
          home: const Scaffold(body: ExpenseReportTab()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('expense_report_hero_card')), findsOneWidget);
    expect(find.text('Rp8.850.000'), findsWidgets);
    await tester.scrollUntilVisible(
      find.text('PERBANDINGAN BIAYA ANTARBULAN'),
      250,
    );
    expect(find.text('PERBANDINGAN BIAYA ANTARBULAN'), findsOneWidget);
    // Subtle note absent on pure user_entry period
    expect(find.byKey(const Key('report_seed_origin_note')), findsNothing);
  });

  testWidgets('ExpenseReportTab displays understated simulation note only when period contains seed_simulation', (
    tester,
  ) async {
    final ws = Workspace(
      id: 'ws-1',
      name: 'Allamanda Kopi Bintaro',
      role: WorkspaceRole.owner,
      roundingStep: 500,
      capacityMode: CapacityMode.capacity,
      createdAt: DateTime(2026, 10, 1),
    );
    final repo = FakeExpenseRepository(
      categories: const [
        ExpenseCategory(
          id: 'c-gaji',
          workspaceId: 'ws-1',
          name: 'Gaji & Upah Barista',
          defaultClassification: ExpenseClassification.abcLabor,
        ),
      ],
      expenses: [
        ExpenseRecord(
          id: 'e-oct-seed',
          workspaceId: 'ws-1',
          categoryId: 'c-gaji',
          categoryName: 'Gaji & Upah Barista',
          name: 'Gaji Okt',
          classification: ExpenseClassification.abcLabor,
          amount: Decimal.fromInt(8400000),
          transactionDate: DateTime(2026, 10, 28),
          period: DateTime(2026, 10, 1),
          paymentMethod: PaymentMethod.bankTransfer,
          isEstimate: true,
          sourceNote: 'Simulasi awal',
          sourceType: RecordSourceType.seedSimulation,
        ),
      ],
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          activeWorkspaceProvider.overrideWithValue(ws),
          selectedPeriodProvider.overrideWith(
            () => _FixedPeriod(DateTime(2026, 10, 1)),
          ),
          expenseRepositoryProvider.overrideWithValue(repo),
          calculationHistoryRepositoryProvider
              .overrideWithValue(_StubHistoryRepo()),
          reconciliationRepositoryProvider.overrideWithValue(_StubReconRepo()),
        ],
        child: MaterialApp(
          theme: AppTheme.light(useGoogleFonts: false),
          home: const Scaffold(body: ExpenseReportTab()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('report_seed_origin_note')), findsOneWidget);
    expect(find.textContaining('simulasi awal'), findsOneWidget);
  });
}
