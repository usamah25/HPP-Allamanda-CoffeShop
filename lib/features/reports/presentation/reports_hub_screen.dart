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
enum ReportsHubTab { reconciliation, expenses, history, analytics }

/// Tab 5 (`Laporan`) container uniting Rekonsiliasi (US-503), Riwayat (US-602),
/// and Analisis & Ekspor (US-603 / US-604).
class ReportsHubScreen extends ConsumerStatefulWidget {
  const ReportsHubScreen({
    super.key,
    this.initialTab = ReportsHubTab.reconciliation,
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
      ReportsHubTab.reconciliation => (
          'Rekonsiliasi',
          'Audit aliran biaya operasional periode ini: setiap rupiah terlacak '
              'sebagai terserap menu, kapasitas menganggur, atau belum dialokasikan.',
        ),
      ReportsHubTab.expenses => (
          'Pengeluaran',
          'Ringkasan pengeluaran bulanan, komposisi kategori, tren MoM, '
              'rekonsiliasi 3-lapis, dan perbandingan HPP antar periode.',
        ),
      ReportsHubTab.history => (
          'Riwayat',
          'Arsip permanen perhitungan HPP dan rekomendasi harga jual yang disimpan server.',
        ),
      ReportsHubTab.analytics => (
          'Analisis',
          'Komposisi biaya per menu, tren HPP bulanan, serta ekspor PDF dan Excel.',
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
                      key: const Key('reports_tab_reconciliation'),
                      label: 'Rekonsiliasi',
                      selected: _activeTab == ReportsHubTab.reconciliation,
                      onTap: () => setState(
                        () => _activeTab = ReportsHubTab.reconciliation,
                      ),
                    ),
                  ),
                  const SizedBox(width: 5),
                  Expanded(
                    child: _TabPill(
                      key: const Key('reports_tab_expenses'),
                      label: 'Pengeluaran',
                      selected: _activeTab == ReportsHubTab.expenses,
                      onTap: () =>
                          setState(() => _activeTab = ReportsHubTab.expenses),
                    ),
                  ),
                  const SizedBox(width: 5),
                  Expanded(
                    child: _TabPill(
                      key: const Key('reports_tab_history'),
                      label: 'Riwayat',
                      selected: _activeTab == ReportsHubTab.history,
                      onTap: () =>
                          setState(() => _activeTab = ReportsHubTab.history),
                    ),
                  ),
                  const SizedBox(width: 5),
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
            ReportsHubTab.reconciliation =>
              const PeriodReconciliationScreen(embedded: true),
            ReportsHubTab.expenses => const ExpenseReportTab(),
            ReportsHubTab.history => const CalculationHistoryTab(),
            ReportsHubTab.analytics => CostTrendsTab(
                exportSectionBuilder: (context, period, periodRecords) =>
                    PeriodExportCard(
                  period: period,
                  periodRecords: periodRecords,
                ),
              ),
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
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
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
                  fontSize: 11,
                  color: selected ? AppColors.background : AppColors.ink,
                  fontWeight: FontWeight.w500,
                ),
          ),
        ),
      ),
    );
  }
}
