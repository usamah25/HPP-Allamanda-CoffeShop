import 'package:allamanda_hpp/core/errors/app_failure.dart';
import 'package:allamanda_hpp/core/period/period_provider.dart';
import 'package:allamanda_hpp/core/theme/app_colors.dart';
import 'package:allamanda_hpp/core/widgets/app_buttons.dart';
import 'package:allamanda_hpp/core/widgets/editorial_primitives.dart';
import 'package:allamanda_hpp/core/widgets/state_views.dart';
import 'package:allamanda_hpp/features/auth/presentation/auth_providers.dart';
import 'package:allamanda_hpp/features/expenses/domain/expense_models.dart';
import 'package:allamanda_hpp/features/expenses/presentation/expense_providers.dart';
import 'package:allamanda_hpp/features/history/domain/calculation_history_models.dart';
import 'package:allamanda_hpp/features/readiness/presentation/readiness_providers.dart';
import 'package:allamanda_hpp/features/reconciliation/presentation/reconciliation_providers.dart';
import 'package:allamanda_hpp/features/reports/data/excel_report_builder.dart';
import 'package:allamanda_hpp/features/reports/data/pdf_report_builder.dart';
import 'package:allamanda_hpp/features/reports/data/report_filename.dart';
import 'package:allamanda_hpp/features/reports/presentation/report_export_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Export card inside Tab 5 (`Analisis`) for downloading/sharing Period Reports
/// in PDF or Excel format (`US-604`, `P6-05`).
class PeriodExportCard extends ConsumerStatefulWidget {
  const PeriodExportCard({
    super.key,
    required this.period,
    required this.periodRecords,
  });

  final DateTime period;
  final List<CalculationRecord> periodRecords;

  @override
  ConsumerState<PeriodExportCard> createState() => _PeriodExportCardState();
}

class _PeriodExportCardState extends ConsumerState<PeriodExportCard> {
  String? _busyKind; // 'pdf' | 'excel'
  String? _successMessage;
  AppFailure? _error;

  String _dataStatusLabel() {
    final readiness = ref.read(dataReadinessProvider).asData?.value;
    if (readiness != null && readiness.estimateInputs > 0) {
      return 'Terdapat Estimasi (${readiness.estimateInputs}/${readiness.totalInputs} masukan)';
    }
    return 'Data Aktual';
  }

  Future<void> _export(String kind) async {
    if (_busyKind != null) return;
    setState(() {
      _busyKind = kind;
      _successMessage = null;
      _error = null;
    });

    try {
      final workspaceName =
          ref.read(activeWorkspaceProvider)?.name ?? 'Allamanda Kopi Bintaro';
      final recon = ref.read(periodReconciliationProvider).asData?.value;
      final ExpensePeriodSummary? expSummary =
          ref.read(expenseSummaryProvider).asData?.value;
      final List<ExpenseRecord> expList =
          ref.read(periodExpensesProvider).asData?.value ?? const [];
      final FullCostReconciliation? fullRecon =
          ref.read(fullCostReconciliationProvider).asData?.value;
      final statusLabel = _dataStatusLabel();
      final exporter = ref.read(reportFileExporterProvider);

      if (kind == 'pdf') {
        final filename = buildPeriodReportFilename(
          workspaceName: workspaceName,
          period: widget.period,
          extension: 'pdf',
        );
        final bytes = await PdfReportBuilder.buildPeriodReportPdf(
          workspaceName: workspaceName,
          period: widget.period,
          snapshots: widget.periodRecords,
          reconciliation: recon,
          expenseSummary: expSummary,
          expenses: expList,
          fullReconciliation: fullRecon,
          dataStatusLabel: statusLabel,
        );
        await exporter.exportPdf(bytes: bytes, filename: filename);
        if (!mounted) return;
        setState(() => _successMessage = 'Laporan PDF siap: $filename');
      } else {
        final filename = buildPeriodReportFilename(
          workspaceName: workspaceName,
          period: widget.period,
          extension: 'xlsx',
        );
        final bytes = ExcelReportBuilder.buildPeriodReportExcel(
          workspaceName: workspaceName,
          period: widget.period,
          snapshots: widget.periodRecords,
          reconciliation: recon,
          expenseSummary: expSummary,
          expenses: expList,
          fullReconciliation: fullRecon,
          dataStatusLabel: statusLabel,
        );
        await exporter.exportExcel(bytes: bytes, filename: filename);
        if (!mounted) return;
        setState(() => _successMessage = 'Laporan Excel siap: $filename');
      }
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = AppErrorMapper.map(error));
    } finally {
      if (mounted) {
        setState(() => _busyKind = null);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final recon = ref.watch(periodReconciliationProvider).asData?.value;
    final expSummary = ref.watch(expenseSummaryProvider).asData?.value;
    final hasExportableData = widget.periodRecords.isNotEmpty ||
        (recon != null && !recon.isEmpty) ||
        (expSummary != null && !expSummary.isEmpty);
    final theme = Theme.of(context);

    return Container(
      key: const Key('period_export_card'),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: Border.all(color: AppColors.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SectionMicroLabel('Ekspor laporan periode'),
          const SizedBox(height: 4),
          Text(
            hasExportableData
                ? 'Unduh atau bagikan ringkasan rekonsiliasi, pengeluaran operasional, & snapshot HPP '
                    '${formatPeriodIndonesian(widget.period)} dalam format PDF atau Excel (.xlsx).'
                : 'Belum ada data rekonsiliasi, pengeluaran, maupun snapshot HPP pada '
                    '${formatPeriodIndonesian(widget.period)} untuk diekspor.',
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: PrimaryButton(
                  key: const Key('export_period_pdf_button'),
                  label: _busyKind == 'pdf' ? 'Menyiapkan...' : 'Ekspor PDF',
                  icon: Icons.picture_as_pdf_outlined,
                  isLoading: _busyKind == 'pdf',
                  onPressed: hasExportableData && _busyKind == null
                      ? () => _export('pdf')
                      : null,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: SecondaryButton(
                  key: const Key('export_period_excel_button'),
                  label: _busyKind == 'excel' ? 'Menyiapkan...' : 'Ekspor Excel',
                  onPressed: hasExportableData && _busyKind == null
                      ? () => _export('excel')
                      : null,
                ),
              ),
            ],
          ),
          if (_error != null) ...[
            const SizedBox(height: 10),
            InlineErrorBanner(
              key: const Key('export_period_error'),
              message: _error!.message,
              actionHint: _error!.actionHint,
            ),
          ],
          if (_successMessage != null) ...[
            const SizedBox(height: 10),
            Text(
              _successMessage!,
              key: const Key('export_period_success'),
              style: theme.textTheme.bodySmall?.copyWith(
                color: AppColors.success,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
