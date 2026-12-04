import 'package:allamanda_hpp/core/errors/app_failure.dart';
import 'package:allamanda_hpp/core/formatters/currency_formatter.dart';
import 'package:allamanda_hpp/core/formatters/indonesian_number_parser.dart';
import 'package:allamanda_hpp/core/period/period_provider.dart';
import 'package:allamanda_hpp/core/theme/app_colors.dart';
import 'package:allamanda_hpp/core/widgets/accent_title.dart';
import 'package:allamanda_hpp/core/widgets/app_buttons.dart';
import 'package:allamanda_hpp/core/widgets/editorial_primitives.dart';
import 'package:allamanda_hpp/core/widgets/state_views.dart';
import 'package:allamanda_hpp/features/expenses/domain/expense_models.dart';
import 'package:allamanda_hpp/features/expenses/presentation/expense_providers.dart';
import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

/// Simple checklist to copy selected previous-month expenses into the active month
/// as editable starting values (`is_estimate = true`, `source_type = 'user_entry'`).
///
/// Smart defaults:
/// - Routine operational & non-HPP costs (`abc_labor`, `abc_overhead`, `period_expense`)
///   are checked automatically.
/// - Unexpected expenses (`unexpected_expense`) and raw material invoices (`direct_material`)
///   are unchecked by default so one-off costs or varying restocks aren't copied blindly.
class CopyPreviousMonthScreen extends ConsumerStatefulWidget {
  const CopyPreviousMonthScreen({super.key});

  @override
  ConsumerState<CopyPreviousMonthScreen> createState() =>
      _CopyPreviousMonthScreenState();
}

class _CopyPreviousMonthScreenState
    extends ConsumerState<CopyPreviousMonthScreen> {
  final List<_CopyRowDraft> _rows = [];
  DateTime? _initializedForPeriod;
  bool _isSaving = false;
  AppFailure? _error;

  @override
  void dispose() {
    for (final row in _rows) {
      row.amountController.dispose();
    }
    super.dispose();
  }

  void _initDrafts(
    DateTime targetPeriod,
    List<ExpenseRecord> prevRecords,
    List<ExpenseRecord> currentRecords,
  ) {
    if (_initializedForPeriod == targetPeriod && _rows.isNotEmpty) return;
    for (final row in _rows) {
      row.amountController.dispose();
    }
    _rows.clear();
    _initializedForPeriod = targetPeriod;

    final alreadyCopiedIds = currentRecords
        .map((e) => e.copiedFromExpenseId)
        .whereType<String>()
        .toSet();

    for (final rec in prevRecords) {
      final isAlreadyCopied = alreadyCopiedIds.contains(rec.id);
      final defaultChecked = !isAlreadyCopied &&
          rec.classification != ExpenseClassification.unexpectedExpense &&
          rec.classification != ExpenseClassification.directMaterial;
      _rows.add(
        _CopyRowDraft(
          source: rec,
          selected: defaultChecked,
          alreadyCopied: isAlreadyCopied,
          amountController: TextEditingController(
            text: CurrencyFormatter.formatDecimal(rec.amount),
          ),
        ),
      );
    }
  }

  Decimal get _selectedTotal {
    var total = Decimal.zero;
    for (final row in _rows) {
      if (!row.selected || row.alreadyCopied) continue;
      final amt = IndonesianNumberParser.tryParse(row.amountController.text);
      if (amt != null && amt > Decimal.zero) {
        total += amt;
      }
    }
    return total;
  }

  int get _selectedCount =>
      _rows.where((r) => r.selected && !r.alreadyCopied).length;

  Future<void> _submit(DateTime targetPeriod) async {
    setState(() => _error = null);
    final toCopy = <CopyExpenseItemInput>[];
    for (final row in _rows) {
      if (!row.selected || row.alreadyCopied) continue;
      final amt = IndonesianNumberParser.tryParse(row.amountController.text);
      if (amt == null || amt <= Decimal.zero) {
        setState(() {
          _error = ValidationFailure(
            message: 'Nominal "${row.source.name}" harus lebih dari Rp0.',
          );
        });
        return;
      }
      toCopy.add(
        CopyExpenseItemInput(
          sourceExpenseId: row.source.id,
          categoryId: row.source.categoryId,
          name: row.source.name,
          classification: row.source.classification,
          amount: amt,
          dayOfMonth: row.source.transactionDate.day,
          paymentMethod: row.source.paymentMethod,
          notes: row.source.notes,
        ),
      );
    }

    if (toCopy.isEmpty) {
      setState(() {
        _error = const ValidationFailure(
          message: 'Pilih minimal satu pos biaya untuk disalin.',
        );
      });
      return;
    }

    setState(() => _isSaving = true);
    try {
      final inserted = await ref
          .read(periodExpensesProvider.notifier)
          .copyFromPreviousMonth(toCopy);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            inserted > 0
                ? '$inserted biaya disalin sebagai nilai awal ${formatPeriodIndonesian(targetPeriod)}.'
                : 'Semua biaya yang dipilih sudah pernah disalin ke bulan ini.',
          ),
        ),
      );
      context.pop(inserted);
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = AppErrorMapper.map(e));
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final targetPeriod = ref.watch(selectedPeriodProvider);
    final prevPeriod = DateTime(targetPeriod.year, targetPeriod.month - 1, 1);
    final prevAsync = ref.watch(previousPeriodExpensesProvider);
    final currentRecords =
        ref.watch(periodExpensesProvider).asData?.value ?? const [];
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        leading: const EditorialBackButton(),
        title: const Text('Salin Biaya Bulan Lalu'),
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(1),
          child: Divider(height: 1),
        ),
      ),
      body: prevAsync.when(
        loading: () =>
            const AppLoadingView(message: 'Memuat daftar biaya bulan lalu...'),
        error: (err, _) {
          final f = AppErrorMapper.map(err);
          return AppErrorView(
            message: f.message,
            actionHint: f.actionHint,
            onRetry: () => ref.invalidate(previousPeriodExpensesProvider),
          );
        },
        data: (prevRecords) {
          if (prevRecords.isEmpty) {
            return ListView(
              padding: const EdgeInsets.all(20),
              children: [
                AppEmptyView(
                  icon: Icons.content_copy_outlined,
                  title:
                      'Belum ada biaya di ${formatPeriodIndonesian(prevPeriod)}',
                  description:
                      'Pilih bulan lain atau catat pengeluaran baru secara langsung.',
                ),
              ],
            );
          }

          _initDrafts(targetPeriod, prevRecords, currentRecords);
          final routineRows = _rows
              .where(
                (r) =>
                    r.source.classification !=
                        ExpenseClassification.unexpectedExpense &&
                    r.source.classification !=
                        ExpenseClassification.directMaterial,
              )
              .toList();
          final materialRows = _rows
              .where(
                (r) =>
                    r.source.classification ==
                    ExpenseClassification.directMaterial,
              )
              .toList();
          final unexpectedRows = _rows
              .where(
                (r) =>
                    r.source.classification ==
                    ExpenseClassification.unexpectedExpense,
              )
              .toList();

          return Column(
            children: [
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
                  children: [
                    AccentTitle(
                      prefix: 'Salin ke ',
                      accentWord: formatPeriodShortIndonesian(targetPeriod),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Dari ${formatPeriodIndonesian(prevPeriod)}. Centang pos yang ingin '
                      'dibawa dan ubah nominal jika ada penyesuaian.',
                      style: theme.textTheme.bodySmall,
                    ),
                    const SizedBox(height: 12),
                    Container(
                      key: const Key('copy_month_notice'),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppColors.surface,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: AppColors.line),
                      ),
                      child: Text(
                        'Disimpan sebagai nilai awal (perkiraan) yang bebas Anda edit '
                        'kapan saja — bukan transaksi aktual otomatis.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: AppColors.ink,
                        ),
                      ),
                    ),
                    if (_error != null) ...[
                      const SizedBox(height: 12),
                      InlineErrorBanner(
                        message: _error!.message,
                        actionHint: _error!.actionHint,
                      ),
                    ],
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        _QuickSelectBtn(
                          key: const Key('copy_select_routine'),
                          label: 'Pilih rutin saja',
                          onTap: () => setState(() {
                            for (final r in _rows) {
                              if (r.alreadyCopied) continue;
                              r.selected = r.source.classification !=
                                      ExpenseClassification.unexpectedExpense &&
                                  r.source.classification !=
                                      ExpenseClassification.directMaterial;
                            }
                          }),
                        ),
                        _QuickSelectBtn(
                          key: const Key('copy_select_none'),
                          label: 'Kosongkan semua',
                          onTap: () => setState(() {
                            for (final r in _rows) {
                              r.selected = false;
                            }
                          }),
                        ),
                      ],
                    ),
                    if (routineRows.isNotEmpty) ...[
                      const SizedBox(height: 16),
                      SectionMicroLabel(
                        'Biaya operasional & usaha (${routineRows.length})',
                      ),
                      const SizedBox(height: 4),
                      for (final row in routineRows)
                        _CopyRowTile(
                          row: row,
                          onChanged: () => setState(() {}),
                        ),
                    ],
                    if (materialRows.isNotEmpty) ...[
                      const SizedBox(height: 16),
                      SectionMicroLabel(
                        'Belanja bahan baku — opsional (${materialRows.length})',
                      ),
                      const SizedBox(height: 4),
                      for (final row in materialRows)
                        _CopyRowTile(
                          row: row,
                          onChanged: () => setState(() {}),
                        ),
                    ],
                    if (unexpectedRows.isNotEmpty) ...[
                      const SizedBox(height: 16),
                      SectionMicroLabel(
                        'Biaya tak terduga — tidak dicentang otomatis (${unexpectedRows.length})',
                      ),
                      const SizedBox(height: 4),
                      for (final row in unexpectedRows)
                        _CopyRowTile(
                          row: row,
                          onChanged: () => setState(() {}),
                        ),
                    ],
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
                decoration: const BoxDecoration(
                  color: AppColors.background,
                  border: Border(top: BorderSide(color: AppColors.line)),
                ),
                child: SafeArea(
                  top: false,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            '$_selectedCount pos dipilih',
                            key: const Key('copy_selected_count'),
                            style: theme.textTheme.bodySmall,
                          ),
                          Text(
                            CurrencyFormatter.formatRupiah(_selectedTotal),
                            key: const Key('copy_selected_total'),
                            style: theme.textTheme.titleMedium?.copyWith(
                              color: AppColors.accent,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      PrimaryButton(
                        key: const Key('copy_month_submit_btn'),
                        label: _selectedCount == 0
                            ? 'Pilih Biaya untuk Disalin'
                            : 'Salin $_selectedCount Biaya sebagai Nilai Awal',
                        isLoading: _isSaving,
                        onPressed: _isSaving || _selectedCount == 0
                            ? null
                            : () => _submit(targetPeriod),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _CopyRowDraft {
  _CopyRowDraft({
    required this.source,
    required this.selected,
    required this.alreadyCopied,
    required this.amountController,
  });

  final ExpenseRecord source;
  bool selected;
  final bool alreadyCopied;
  final TextEditingController amountController;
}

class _CopyRowTile extends StatelessWidget {
  const _CopyRowTile({required this.row, required this.onChanged});

  final _CopyRowDraft row;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 8),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: AppColors.line)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Checkbox(
            key: Key('copy_check_${row.source.id}'),
            value: row.alreadyCopied ? false : row.selected,
            activeColor: AppColors.ink,
            onChanged: row.alreadyCopied
                ? null
                : (v) {
                    row.selected = v ?? false;
                    onChanged();
                  },
          ),
          Expanded(
            flex: 3,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  row.source.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w500,
                    color: row.alreadyCopied ? AppColors.muted : AppColors.ink,
                  ),
                ),
                Text(
                  row.alreadyCopied
                      ? 'Sudah disalin ke bulan ini'
                      : '${row.source.categoryName ?? ''} · tgl ${row.source.transactionDate.day}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(fontSize: 11),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          SizedBox(
            width: 112,
            child: TextField(
              key: Key('copy_amount_${row.source.id}'),
              controller: row.amountController,
              enabled: row.selected && !row.alreadyCopied,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              textAlign: TextAlign.right,
              style: theme.textTheme.bodySmall?.copyWith(
                color: row.selected && !row.alreadyCopied
                    ? AppColors.ink
                    : AppColors.muted,
                fontWeight: FontWeight.w600,
              ),
              onChanged: (_) => onChanged(),
              decoration: const InputDecoration(
                prefixText: 'Rp',
                isDense: true,
                contentPadding:
                    EdgeInsets.symmetric(horizontal: 8, vertical: 8),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _QuickSelectBtn extends StatelessWidget {
  const _QuickSelectBtn({
    super.key,
    required this.label,
    required this.onTap,
  });

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppRadius.button),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(AppRadius.button),
          border: Border.all(color: AppColors.line),
        ),
        child: Text(
          label,
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: AppColors.ink,
                fontWeight: FontWeight.w500,
              ),
        ),
      ),
    );
  }
}
