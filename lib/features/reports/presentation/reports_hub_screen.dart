import 'package:allamanda_hpp/core/theme/app_colors.dart';
import 'package:allamanda_hpp/core/widgets/accent_title.dart';
import 'package:allamanda_hpp/features/history/presentation/calculation_history_tab.dart';
import 'package:allamanda_hpp/features/reconciliation/presentation/period_reconciliation_screen.dart';
import 'package:allamanda_hpp/features/reports/presentation/cost_trends_tab.dart';
import 'package:allamanda_hpp/features/reports/presentation/expense_report_tab.dart';
import 'package:allamanda_hpp/features/reports/presentation/period_export_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Sub-sections of Tab 5 (`Laporan`).
///
/// `reconciliation` enum value is retained for internal backwards compatibility
/// with existing tests, while the user-facing bar shows 3 clean, jargon-free tabs:
/// `Pengeluaran`, `Riwayat HPP`, and `Analisis`.
enum ReportsHubTab { expenses, history, analytics, reconciliation }

/// Tab 5 (`Laporan`): Simple, plain-Indonesian business reports & PDF/Excel export.
class ReportsHubScreen extends ConsumerStatefulWidget {
  const ReportsHubScreen({
    super.key,
    this.initialTab = ReportsHubTab.expenses,
  });

  final ReportsHubTab initialTab;

  @override
  ConsumerState<ReportsHubScreen> createState() => _ReportsHubScreenState();
}

class _ReportsHubScreenState extends ConsumerState<ReportsHubScreen> {
  late ReportsHubTab _activeTab;

  @override
  void initState() {
    super.initState();
    _activeTab = widget.initialTab;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    final (accentWord, subtitle) = switch (_activeTab) {
      ReportsHubTab.expenses => (
          'Pengeluaran',
          'Ringkasan biaya bulanan, perbandingan antarbulan, HPP menu, serta unduh PDF dan Excel.',
        ),
      ReportsHubTab.history => (
          'Riwayat HPP',
          'Arsip perhitungan HPP, harga jual, dan margin per menu yang tersimpan.',
        ),
      ReportsHubTab.analytics => (
          'Analisis',
          'Komposisi biaya per menu, tren HPP bulanan, serta ekspor PDF dan Excel.',
        ),
      ReportsHubTab.reconciliation => (
          'Biaya',
          'Ringkasan pembagian biaya operasional ke seluruh menu bulan ini.',
        ),
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AccentTitle(prefix: 'Laporan ', accentWord: accentWord),
              const SizedBox(height: 4),
              Text(subtitle, style: theme.textTheme.bodySmall),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: _TabPill(
                      key: const Key('reports_tab_expenses'),
                      label: 'Pengeluaran',
                      selected: _activeTab == ReportsHubTab.expenses,
                      onTap: () =>
                          setState(() => _activeTab = ReportsHubTab.expenses),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: _TabPill(
                      key: const Key('reports_tab_history'),
                      label: 'Riwayat HPP',
                      selected: _activeTab == ReportsHubTab.history,
                      onTap: () =>
                          setState(() => _activeTab = ReportsHubTab.history),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: _TabPill(
                      key: const Key('reports_tab_analytics'),
                      label: 'Analisis',
                      selected: _activeTab == ReportsHubTab.analytics,
                      onTap: () =>
                          setState(() => _activeTab = ReportsHubTab.analytics),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const Divider(height: 1),
        Expanded(
          child: switch (_activeTab) {
            ReportsHubTab.expenses => const ExpenseReportTab(),
            ReportsHubTab.history => const CalculationHistoryTab(),
            ReportsHubTab.analytics => CostTrendsTab(
                exportSectionBuilder: (context, period, periodRecords) =>
                    PeriodExportCard(
                  period: period,
                  periodRecords: periodRecords,
                ),
              ),
            ReportsHubTab.reconciliation =>
              const PeriodReconciliationScreen(embedded: true),
          },
        ),
      ],
    );
  }
}

class _TabPill extends StatelessWidget {
  const _TabPill({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(AppRadius.button),
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 40),
        child: Container(
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
          decoration: BoxDecoration(
            color: selected ? AppColors.ink : AppColors.background,
            borderRadius: BorderRadius.circular(AppRadius.button),
            border: Border.all(
              color: selected ? AppColors.ink : AppColors.line,
            ),
          ),
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  fontSize: 12,
                  color: selected ? AppColors.background : AppColors.ink,
                  fontWeight: FontWeight.w500,
                ),
          ),
        ),
      ),
    );
  }
}
