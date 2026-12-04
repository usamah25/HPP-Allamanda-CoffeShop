import 'dart:typed_data';

import 'package:allamanda_hpp/core/period/period_provider.dart';
import 'package:allamanda_hpp/core/theme/app_theme.dart';
import 'package:allamanda_hpp/features/auth/data/workspace_repository.dart';
import 'package:allamanda_hpp/features/auth/domain/auth_models.dart';
import 'package:allamanda_hpp/features/auth/presentation/auth_providers.dart';
import 'package:allamanda_hpp/features/expenses/presentation/expense_providers.dart';
import 'package:allamanda_hpp/features/history/data/calculation_history_repository.dart';
import 'package:allamanda_hpp/features/history/domain/calculation_history_models.dart';
import 'package:allamanda_hpp/features/history/presentation/calculation_detail_screen.dart';
import 'package:allamanda_hpp/features/history/presentation/history_providers.dart';
import 'package:allamanda_hpp/features/pricing/domain/pricing_models.dart';
import 'package:allamanda_hpp/features/readiness/presentation/readiness_providers.dart';
import 'package:allamanda_hpp/features/reconciliation/data/reconciliation_repository.dart';
import 'package:allamanda_hpp/features/reconciliation/domain/reconciliation_models.dart';
import 'package:allamanda_hpp/features/reconciliation/presentation/reconciliation_providers.dart';
import 'package:allamanda_hpp/features/reports/data/report_file_exporter.dart';
import 'package:allamanda_hpp/features/reports/presentation/report_export_providers.dart';
import 'package:allamanda_hpp/features/reports/presentation/reports_hub_screen.dart';
import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/fx01_hpp_json.dart';
import '../../../helpers/stub_readiness_repository.dart';
import '../../expenses/fake_expense_repository.dart';

class _RecordingExporter implements ReportFileExporter {
  final List<({String filename, Uint8List bytes})> pdfExports = [];
  final List<({String filename, Uint8List bytes})> excelExports = [];

  @override
  Future<void> exportPdf({
    required Uint8List bytes,
    required String filename,
  }) async {
    pdfExports.add((filename: filename, bytes: bytes));
  }

  @override
  Future<void> exportExcel({
    required Uint8List bytes,
    required String filename,
  }) async {
    excelExports.add((filename: filename, bytes: bytes));
  }
}

class _StubWorkspaceRepo implements WorkspaceRepository {
  final Workspace _ws = Workspace(
    id: 'ws-1',
    name: 'Allamanda Kopi Bintaro',
    role: WorkspaceRole.owner,
    roundingStep: 500,
    capacityMode: CapacityMode.capacity,
    createdAt: DateTime.utc(2026, 11, 29),
  );

  @override
  Future<List<Workspace>> listMyWorkspaces() async => [_ws];

  @override
  Future<Workspace> createWorkspace({required String name}) async => _ws;

  @override
  Future<Workspace> updateCapacityMode({
    required String workspaceId,
    required CapacityMode capacityMode,
  }) async => _ws;

  @override
  Future<Workspace> updateRoundingStep({
    required String workspaceId,
    required int roundingStep,
  }) async => _ws;
}

class _StubHistoryRepo implements CalculationHistoryRepository {
  _StubHistoryRepo(this.records);
  final List<CalculationRecord> records;

  @override
  Future<CalculationRecord> getCalculation({required String id}) async =>
      records.firstWhere((r) => r.id == id);

  @override
  Future<List<CalculationRecord>> listCalculations({
    required String workspaceId,
    DateTime? period,
    String? productId,
    int limit = 200,
  }) async => records;

  @override
  Future<String> saveCalculation({
    required String productId,
    required DateTime period,
    required PricingMethod method,
    required Decimal percent,
  }) async => 'new';
}

class _StubReconRepo implements ReconciliationRepository {
  @override
  Future<PeriodReconciliation> getReconciliation({
    required String workspaceId,
    required DateTime period,
  }) async => PeriodReconciliation(
        period: normalizePeriod(period),
        resourceTotal: Decimal.zero,
        allocatedTotal: Decimal.zero,
        unallocatedTotal: Decimal.zero,
        absorbedTotal: Decimal.zero,
        unusedTotal: Decimal.zero,
        activities: const [],
      );
}

CalculationRecord _fx01RecordForPeriod(DateTime period) {
  final snapshot = Map<String, dynamic>.from(fx01EsKopiJson());
  snapshot['pricing'] = <String, dynamic>{
    'method': 'margin',
    'percent': 55.0,
    'raw_price': 27566.666667,
    'rounding_step': 500,
    'suggested_price': 28000.0,
    'profit_per_unit': 15595.0,
  };
  return SupabaseCalculationHistoryRepository.mapRow({
    'id': 'calc-fx01',
    'workspace_id': 'ws-1',
    'product_id': 'prod-aren',
    'product_name': 'Es Kopi Gula Aren',
    'period': formatPeriodSql(period),
    'calculated_at': '2026-12-02T08:00:00Z',
    'created_by': 'u-1',
    'yield_qty': 1.0,
    'material_cost': 11115.0,
    'labor_cost': 950.0,
    'overhead_cost': 340.0,
    'total_cost': 12405.0,
    'unit_cost': 12405.0,
    'capacity_mode': 'capacity',
    'pricing_method': 'margin',
    'pricing_percent': 55.0,
    'suggested_price': 28000.0,
    'formula_version': 1,
    'snapshot': snapshot,
  });
}

void main() {
  group('PDF & Excel Export UI Flow (US-604)', () {
    testWidgets('PeriodExportCard disables actions on empty data and exports valid PDF + XLSX when data exists', (
      tester,
    ) async {
      final exporter = _RecordingExporter();
      final nowPeriod = normalizePeriod(DateTime.now());

      // Empty state -> buttons disabled
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authStateProvider.overrideWith(
              (_) => Stream.value(
                const AuthUser(id: 'u-1', email: 'owner@allamanda.id'),
              ),
            ),
            workspaceRepositoryProvider.overrideWithValue(_StubWorkspaceRepo()),
            calculationHistoryRepositoryProvider.overrideWithValue(
              _StubHistoryRepo(const []),
            ),
            reconciliationRepositoryProvider.overrideWithValue(_StubReconRepo()),
            expenseRepositoryProvider.overrideWithValue(FakeExpenseRepository()),
            readinessRepositoryProvider.overrideWithValue(
              StubReadinessRepository(),
            ),
            reportFileExporterProvider.overrideWithValue(exporter),
          ],
          child: MaterialApp(
            theme: AppTheme.light(useGoogleFonts: false),
            home: const Scaffold(
              body: ReportsHubScreen(initialTab: ReportsHubTab.analytics),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('export_period_pdf_button')));
      await tester.tap(find.byKey(const Key('export_period_excel_button')));
      await tester.pumpAndSettle();
      expect(exporter.pdfExports, isEmpty);
      expect(exporter.excelExports, isEmpty);

      // Populated period -> both PDF & Excel succeed
      final record = _fx01RecordForPeriod(nowPeriod);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authStateProvider.overrideWith(
              (_) => Stream.value(
                const AuthUser(id: 'u-1', email: 'owner@allamanda.id'),
              ),
            ),
            workspaceRepositoryProvider.overrideWithValue(_StubWorkspaceRepo()),
            calculationHistoryRepositoryProvider.overrideWithValue(
              _StubHistoryRepo([record]),
            ),
            reconciliationRepositoryProvider.overrideWithValue(_StubReconRepo()),
            expenseRepositoryProvider.overrideWithValue(FakeExpenseRepository()),
            readinessRepositoryProvider.overrideWithValue(
              StubReadinessRepository(),
            ),
            reportFileExporterProvider.overrideWithValue(exporter),
          ],
          child: MaterialApp(
            theme: AppTheme.light(useGoogleFonts: false),
            home: const Scaffold(
              body: ReportsHubScreen(initialTab: ReportsHubTab.analytics),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('export_period_pdf_button')));
      await tester.pumpAndSettle();
      expect(exporter.pdfExports.length, 1);
      expect(exporter.pdfExports.first.filename, endsWith('.pdf'));
      expect(exporter.pdfExports.first.bytes.sublist(0, 4), [0x25, 0x50, 0x44, 0x46]);

      await tester.tap(find.byKey(const Key('export_period_excel_button')));
      await tester.pumpAndSettle();
      expect(exporter.excelExports.length, 1);
      expect(exporter.excelExports.first.filename, endsWith('.xlsx'));
      expect(exporter.excelExports.first.bytes.sublist(0, 2), [0x50, 0x4B]);
    });

    testWidgets('CalculationDetailScreen exports Single Snapshot PDF & Excel with sanitized filenames', (
      tester,
    ) async {
      final exporter = _RecordingExporter();
      final record = _fx01RecordForPeriod(DateTime(2026, 12, 1));

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authStateProvider.overrideWith(
              (_) => Stream.value(
                const AuthUser(id: 'u-1', email: 'owner@allamanda.id'),
              ),
            ),
            workspaceRepositoryProvider.overrideWithValue(_StubWorkspaceRepo()),
            calculationHistoryRepositoryProvider.overrideWithValue(
              _StubHistoryRepo([record]),
            ),
            reportFileExporterProvider.overrideWithValue(exporter),
          ],
          child: MaterialApp(
            theme: AppTheme.light(useGoogleFonts: false),
            home: const CalculationDetailScreen(calculationId: 'calc-fx01'),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final pdfBtn = find.byKey(const Key('export_snapshot_pdf_button'));
      await tester.scrollUntilVisible(
        pdfBtn,
        250,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(pdfBtn);
      await tester.pumpAndSettle();

      expect(exporter.pdfExports.length, 1);
      expect(
        exporter.pdfExports.first.filename,
        'Rincian_HPP_Es_Kopi_Gula_Aren_2026-12.pdf',
      );
      expect(exporter.pdfExports.first.bytes.sublist(0, 4), [0x25, 0x50, 0x44, 0x46]);

      await tester.tap(find.byKey(const Key('export_snapshot_excel_button')));
      await tester.pumpAndSettle();
      expect(exporter.excelExports.length, 1);
      expect(
        exporter.excelExports.first.filename,
        'Rincian_HPP_Es_Kopi_Gula_Aren_2026-12.xlsx',
      );
      expect(exporter.excelExports.first.bytes.sublist(0, 2), [0x50, 0x4B]);
    });
  });
}
