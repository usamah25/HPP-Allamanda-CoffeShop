import 'package:allamanda_hpp/core/errors/app_failure.dart';
import 'package:allamanda_hpp/core/formatters/currency_formatter.dart';
import 'package:allamanda_hpp/core/period/period_provider.dart';
import 'package:allamanda_hpp/core/router/app_router.dart';
import 'package:allamanda_hpp/core/theme/app_colors.dart';
import 'package:allamanda_hpp/core/widgets/accent_title.dart';
import 'package:allamanda_hpp/core/widgets/app_buttons.dart';
import 'package:allamanda_hpp/core/widgets/bracket_card.dart';
import 'package:allamanda_hpp/core/widgets/editorial_primitives.dart';
import 'package:allamanda_hpp/core/widgets/state_views.dart';
import 'package:allamanda_hpp/core/widgets/status_badge.dart';
import 'package:allamanda_hpp/features/expenses/domain/expense_models.dart';
import 'package:allamanda_hpp/features/expenses/presentation/expense_providers.dart';
import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

/// Main operational expense ledger & overview inside Tab 4 (`Biaya` → `Pengeluaran`).
class ExpensesOverviewTab extends ConsumerStatefulWidget {
  const ExpensesOverviewTab({
    super.key,
    this.initialCategoryFilter,
  });

  final String? initialCategoryFilter;

  @override
  ConsumerState<ExpensesOverviewTab> createState() =>
      _ExpensesOverviewTabState();
}

class _ExpensesOverviewTabState extends ConsumerState<ExpensesOverviewTab> {
  final _searchController = TextEditingController();
  ExpenseClassification? _selectedClass;
  String? _selectedCategoryId;

  @override
  void initState() {
    super.initState();
    _selectedCategoryId = widget.initialCategoryFilter;
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<ExpenseRecord> _filterRecords(List<ExpenseRecord> records) {
    final query = _searchController.text.trim().toLowerCase();
    return records.where((r) {
      if (_selectedClass != null && r.classification != _selectedClass) {
        return false;
      }
      if (_selectedCategoryId != null &&
          _selectedCategoryId!.isNotEmpty &&
          r.categoryId != _selectedCategoryId) {
        return false;
      }
      if (query.isNotEmpty) {
        final hay = [
          r.name,
          r.categoryName ?? '',
          r.sourceNote ?? '',
          r.notes ?? '',
        ].join(' ').toLowerCase();
        if (!hay.contains(query)) return false;
      }
      return true;
    }).toList(growable: false);
  }

  Future<void> _refresh() async {
    ref.invalidate(expenseSummaryProvider);
    ref.invalidate(allExpensesProvider);
    await ref.read(periodExpensesProvider.notifier).reload();
  }

  @override
  Widget build(BuildContext context) {
    final summaryAsync = ref.watch(expenseSummaryProvider);
    final expensesAsync = ref.watch(periodExpensesProvider);
    final categories =
        ref.watch(expenseCategoriesProvider).asData?.value ?? const [];
    final allExpenses =
        ref.watch(allExpensesProvider).asData?.value ?? const [];
    final trends = ExpenseAggregator.buildMonthlyTrends(allExpenses);
    final theme = Theme.of(context);

    final activeFilterCategory = _selectedCategoryId != null &&
            categories.any((c) => c.id == _selectedCategoryId)
        ? _selectedCategoryId
        : null;

    return RefreshIndicator(
      color: AppColors.accent,
      onRefresh: _refresh,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 32),
        children: [
          const AccentTitle(prefix: 'Pengeluaran ', accentWord: 'Operasional'),
          const SizedBox(height: 4),
          Text(
            'Catat seluruh pengeluaran kedai di satu tempat. Biaya Tenaga Kerja & '
            'Overhead produksi otomatis tersinkron ke pool ABC tanpa hitung ganda.',
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: 12),
          const PeriodSelectorBar(),
          const SizedBox(height: 12),
          PrimaryButton(
            key: const Key('expense_add_button'),
            label: 'Catat Pengeluaran',
            icon: Icons.add,
            onPressed: () => context.push(AppRoutes.expenseCreate),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: SecondaryButton(
                  key: const Key('expense_categories_button'),
                  label: 'Kategori (${categories.where((c) => c.isActive).length})',
                  onPressed: () => context.push(AppRoutes.expenseCategories),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: SecondaryButton(
                  key: const Key('expense_recurring_button'),
                  label: 'Pos Rutin',
                  onPressed: () => context.push(AppRoutes.expenseRecurring),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          summaryAsync.when(
            loading: () => const SizedBox.shrink(),
            error: (err, _) {
              final f = AppErrorMapper.map(err);
              return Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: InlineErrorBanner(
                  message: f.message,
                  actionHint: f.actionHint,
                ),
              );
            },
            data: (summary) => _SummaryHeroCard(
              summary: summary,
              trendCount: trends.length,
            ),
          ),
          const SizedBox(height: 18),
          summaryAsync.whenOrNull(
                data: (summary) {
                  if (summary.byCategory.isEmpty) return null;
                  final topCategories = summary.byCategory.take(5).toList();
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const SectionMicroLabel('Kategori terbesar bulan ini'),
                            if (summary.byCategory.length > 5)
                              Text(
                                'Top 5 dari ${summary.byCategory.length}',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  fontSize: 11,
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        for (final cat in topCategories)
                          _CategoryBarRow(
                            item: cat,
                            grandTotal: summary.totalAll,
                            selected: activeFilterCategory == cat.categoryId,
                            onTap: () => setState(() {
                              _selectedCategoryId =
                                  _selectedCategoryId == cat.categoryId
                                      ? null
                                      : cat.categoryId;
                            }),
                          ),
                      ],
                    ),
                  );
                },
              ) ??
              const SizedBox.shrink(),
          const SectionMicroLabel('Daftar transaksi'),
          const SizedBox(height: 8),
          TextField(
            key: const Key('expense_search_field'),
            controller: _searchController,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              hintText: 'Cari nama transaksi, kategori, atau bukti...',
              prefixIcon: const Icon(Icons.search, size: 19),
              suffixIcon: _searchController.text.isNotEmpty
                  ? IconButton(
                      tooltip: 'Hapus pencarian',
                      onPressed: () {
                        _searchController.clear();
                        setState(() {});
                      },
                      icon: const Icon(Icons.close, size: 18),
                    )
                  : null,
            ),
          ),
          const SizedBox(height: 10),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _FilterChipPill(
                  key: const Key('expense_filter_all'),
                  label: 'Semua',
                  selected: _selectedClass == null,
                  onTap: () => setState(() => _selectedClass = null),
                ),
                for (final cls in ExpenseClassification.values) ...[
                  const SizedBox(width: 6),
                  _FilterChipPill(
                    key: Key('expense_filter_${cls.dbValue}'),
                    label: cls.shortLabel,
                    selected: _selectedClass == cls,
                    onTap: () => setState(
                      () => _selectedClass = _selectedClass == cls ? null : cls,
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (categories.isNotEmpty) ...[
            const SizedBox(height: 10),
            DropdownButtonFormField<String?>(
              key: ValueKey('cat_filter_$activeFilterCategory'),
              initialValue: activeFilterCategory,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'Filter kategori',
                contentPadding:
                    EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              ),
              items: [
                const DropdownMenuItem<String?>(
                  value: null,
                  child: Text('Semua kategori'),
                ),
                for (final cat in categories)
                  DropdownMenuItem<String?>(
                    value: cat.id,
                    child: Text(
                      cat.isActive ? cat.name : '${cat.name} (Arsip)',
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
              ],
              onChanged: (value) => setState(() => _selectedCategoryId = value),
            ),
          ],
          const SizedBox(height: 12),
          expensesAsync.when(
            loading: () =>
                const AppLoadingView(message: 'Memuat transaksi pengeluaran...'),
            error: (err, _) {
              final f = AppErrorMapper.map(err);
              return AppErrorView(
                message: f.message,
                actionHint: f.actionHint,
                onRetry: _refresh,
              );
            },
            data: (records) {
              if (records.isEmpty) {
                return AppEmptyView(
                  icon: Icons.receipt_long_outlined,
                  title: 'Belum ada pengeluaran bulan ini',
                  description:
                      'Catat pengeluaran seperti gaji barista, listrik PLN, air, '
                      'sewa, atau terapkan pos rutin bulanan.',
                  actionLabel: 'Catat Pengeluaran Pertama',
                  onAction: () => context.push(AppRoutes.expenseCreate),
                );
              }

              final filtered = _filterRecords(records);
              if (filtered.isEmpty) {
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 28),
                  child: Column(
                    children: [
                      Text(
                        'Tidak ada transaksi yang cocok dengan filter.',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: AppColors.muted,
                        ),
                      ),
                      const SizedBox(height: 8),
                      TextButton(
                        onPressed: () {
                          _searchController.clear();
                          setState(() {
                            _selectedClass = null;
                            _selectedCategoryId = null;
                          });
                        },
                        child: const Text('Reset filter'),
                      ),
                    ],
                  ),
                );
              }

              final filteredTotal = filtered.fold(
                Decimal.zero,
                (sum, r) => sum + r.amount,
              );

              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Menampilkan ${filtered.length} dari ${records.length} transaksi',
                        style: theme.textTheme.bodySmall,
                      ),
                      Text(
                        CurrencyFormatter.formatRupiah(filteredTotal),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: AppColors.ink,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  const Divider(height: 1),
                  for (var i = 0; i < filtered.length; i++)
                    _ExpenseListRow(
                      record: filtered[i],
                      showDivider: i < filtered.length - 1,
                      onTap: () => context.push(
                        AppRoutes.expenseDetail(filtered[i].id),
                      ),
                    ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

class _SummaryHeroCard extends StatelessWidget {
  const _SummaryHeroCard({
    required this.summary,
    required this.trendCount,
  });

  final ExpensePeriodSummary summary;
  final int trendCount;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final deltaPct = summary.deltaPercentVsPrevious;
    final hasPrev = summary.previousPeriodTotal > Decimal.zero;

    return BracketCard(
      key: const Key('expense_summary_card'),
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: SectionMicroLabel('Total pengeluaran bulan ini'),
              ),
              if (hasPrev && deltaPct != null)
                StatusBadge(
                  label:
                      '${summary.deltaVsPrevious >= Decimal.zero ? '+' : ''}${CurrencyFormatter.formatDecimal(deltaPct, maxFractionDigits: 1)}% MoM',
                  foregroundColor: summary.deltaVsPrevious > Decimal.zero
                      ? AppColors.warning
                      : AppColors.success,
                  backgroundColor: AppColors.background,
                  borderColor: summary.deltaVsPrevious > Decimal.zero
                      ? AppColors.warning
                      : AppColors.success,
                ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            CurrencyFormatter.formatRupiah(summary.totalAll),
            key: const Key('expense_summary_total'),
            style: theme.textTheme.displayMedium?.copyWith(
              color: AppColors.accent,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '${summary.transactionCount} transaksi · Kas: ${CurrencyFormatter.formatRupiah(summary.totalCash)}'
            '${summary.totalNonCash > Decimal.zero ? ' · Non-kas: ${CurrencyFormatter.formatRupiah(summary.totalNonCash)}' : ''}',
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: 14),
          const Divider(height: 1),
          const SizedBox(height: 12),
          LayoutBuilder(
            builder: (context, constraints) {
              final tileWidth = (constraints.maxWidth - 10) / 2;
              return Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  _MiniMetricTile(
                    width: tileWidth,
                    label: 'Masuk ABC / HPP',
                    value: CurrencyFormatter.formatRupiah(
                      summary.abcEligibleTotal,
                    ),
                    accent: true,
                  ),
                  _MiniMetricTile(
                    width: tileWidth,
                    label: 'Bahan Baku (Nota)',
                    value: CurrencyFormatter.formatRupiah(
                      summary.directMaterialTotal,
                    ),
                  ),
                  _MiniMetricTile(
                    width: tileWidth,
                    label: 'Operasional Non-HPP',
                    value: CurrencyFormatter.formatRupiah(
                      summary.periodExpenseTotal,
                    ),
                  ),
                  _MiniMetricTile(
                    width: tileWidth,
                    label: 'Tak Terduga',
                    value: CurrencyFormatter.formatRupiah(
                      summary.unexpectedExpenseTotal,
                    ),
                  ),
                ],
              );
            },
          ),
          if (trendCount >= 2) ...[
            const SizedBox(height: 10),
            Text(
              'Perbandingan tren $trendCount bulan tersedia di tab Laporan → Pengeluaran.',
              style: theme.textTheme.bodySmall?.copyWith(fontSize: 11.5),
            ),
          ],
        ],
      ),
    );
  }
}

class _MiniMetricTile extends StatelessWidget {
  const _MiniMetricTile({
    required this.width,
    required this.label,
    required this.value,
    this.accent = false,
  });

  final double width;
  final String label;
  final String value;
  final bool accent;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SizedBox(
      width: width,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(
            color: accent
                ? AppColors.accent.withValues(alpha: 0.35)
                : AppColors.line,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(fontSize: 11),
            ),
            const SizedBox(height: 2),
            Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.titleMedium?.copyWith(
                fontSize: 13.5,
                color: accent ? AppColors.accent : AppColors.ink,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CategoryBarRow extends StatelessWidget {
  const _CategoryBarRow({
    required this.item,
    required this.grandTotal,
    required this.selected,
    required this.onTap,
  });

  final CategoryExpenseBreakdown item;
  final Decimal grandTotal;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final pct = item.sharePercentOf(grandTotal);
    // Display-only bar fill ratio (0..1); monetary figures stay exact Decimal.
    final ratio = grandTotal > Decimal.zero
        ? (item.totalAmount.toDouble() / grandTotal.toDouble()).clamp(0.0, 1.0)
        : 0.0;

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(6),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 6),
        decoration: BoxDecoration(
          color: selected ? AppColors.surface : Colors.transparent,
          borderRadius: BorderRadius.circular(6),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    item.categoryName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: AppColors.ink,
                      fontWeight:
                          selected ? FontWeight.w600 : FontWeight.w500,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  '${CurrencyFormatter.formatRupiah(item.totalAmount)} (${CurrencyFormatter.formatDecimal(pct, maxFractionDigits: 1)}%)',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: AppColors.ink,
                    fontSize: 11.5,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            EditorialProgressBar(
              progress: ratio,
              color: item.classification.isAbcEligible
                  ? AppColors.accent
                  : AppColors.ink,
            ),
          ],
        ),
      ),
    );
  }
}

class _FilterChipPill extends StatelessWidget {
  const _FilterChipPill({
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
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
        decoration: BoxDecoration(
          color: selected ? AppColors.ink : AppColors.surface,
          borderRadius: BorderRadius.circular(AppRadius.button),
          border: Border.all(
            color: selected ? AppColors.ink : AppColors.line,
          ),
        ),
        child: Text(
          label,
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                fontSize: 11.5,
                color: selected ? AppColors.background : AppColors.ink,
                fontWeight: FontWeight.w500,
              ),
        ),
      ),
    );
  }
}

class _ExpenseListRow extends StatelessWidget {
  const _ExpenseListRow({
    required this.record,
    required this.showDivider,
    required this.onTap,
  });

  final ExpenseRecord record;
  final bool showDivider;
  final VoidCallback onTap;

  StatusBadge _classificationBadge() {
    return switch (record.classification) {
      ExpenseClassification.abcLabor =>
        StatusBadge.labor(label: 'Tenaga Kerja ABC'),
      ExpenseClassification.abcOverhead =>
        StatusBadge.overhead(label: 'Overhead ABC'),
      ExpenseClassification.directMaterial => const StatusBadge(
          label: 'Bahan Baku',
          foregroundColor: AppColors.ink,
          backgroundColor: AppColors.surface,
          borderColor: AppColors.line,
        ),
      ExpenseClassification.periodExpense => StatusBadge.inactive(
          label: 'Non-HPP',
        ),
      ExpenseClassification.unexpectedExpense => StatusBadge.missing(
          label: 'Tak Terduga',
        ),
    };
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return InkWell(
      key: Key('expense_row_${record.id}'),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(
          border: showDivider
              ? const Border(bottom: BorderSide(color: AppColors.line))
              : null,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Text(
                    record.name,
                    style: theme.textTheme.titleMedium?.copyWith(fontSize: 14.5),
                  ),
                ),
                const SizedBox(width: 10),
                Text(
                  CurrencyFormatter.formatRupiah(record.amount),
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontSize: 14.5,
                    color: record.classification.isAbcEligible
                        ? AppColors.accent
                        : AppColors.ink,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${formatDateIndonesian(record.transactionDate)} · '
                    '${record.categoryName ?? 'Kategori'} · '
                    '${record.paymentMethod.label}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(fontSize: 11.5),
                  ),
                ),
                if (record.hasReceipt) ...[
                  const SizedBox(width: 6),
                  const Icon(
                    Icons.attachment_outlined,
                    size: 14,
                    color: AppColors.muted,
                  ),
                ],
              ],
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: [
                _classificationBadge(),
                record.isEstimate
                    ? StatusBadge.estimate()
                    : StatusBadge.actual(),
                if (record.allocationMode == ExpenseAllocationMode.individual &&
                    record.classification.isAbcEligible)
                  const StatusBadge(
                    label: 'Alokasi Khusus',
                    foregroundColor: AppColors.accent,
                    backgroundColor: AppColors.background,
                    borderColor: AppColors.accent,
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
