import 'package:allamanda_hpp/core/errors/app_failure.dart';
import 'package:allamanda_hpp/core/formatters/currency_formatter.dart';
import 'package:allamanda_hpp/core/period/period_provider.dart';
import 'package:allamanda_hpp/core/router/app_router.dart';
import 'package:allamanda_hpp/core/theme/app_colors.dart';
import 'package:allamanda_hpp/core/widgets/app_buttons.dart';
import 'package:allamanda_hpp/core/widgets/bracket_card.dart';
import 'package:allamanda_hpp/core/widgets/editorial_primitives.dart';
import 'package:allamanda_hpp/core/widgets/state_views.dart';
import 'package:allamanda_hpp/core/widgets/status_badge.dart';
import 'package:allamanda_hpp/features/expenses/domain/expense_models.dart';
import 'package:allamanda_hpp/features/expenses/presentation/expense_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

/// Clean, jargon-free detail view for a single operational expense transaction.
class ExpenseDetailScreen extends ConsumerStatefulWidget {
  const ExpenseDetailScreen({super.key, required this.expenseId});

  final String expenseId;

  @override
  ConsumerState<ExpenseDetailScreen> createState() =>
      _ExpenseDetailScreenState();
}

class _ExpenseDetailScreenState extends ConsumerState<ExpenseDetailScreen> {
  bool _isDeleting = false;
  AppFailure? _error;

  Future<void> _confirmDelete(ExpenseRecord record) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppColors.background,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.card),
        ),
        title: const Text('Hapus pengeluaran?'),
        content: Text(
          'Pengeluaran "${record.name}" sebesar '
          '${CurrencyFormatter.formatRupiah(record.amount)} akan dihapus.'
          '${record.classification.isAbcEligible ? '\n\nPerhitungan HPP untuk ${formatPeriodIndonesian(record.period)} akan diperbarui otomatis.' : ''}'
          '\n\nPeriode bulan lain tidak terpengaruh.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Batal', style: TextStyle(color: AppColors.muted)),
          ),
          ElevatedButton(
            key: const Key('expense_delete_confirm_button'),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    setState(() {
      _isDeleting = true;
      _error = null;
    });
    try {
      await ref.read(periodExpensesProvider.notifier).deleteExpense(record.id);
      if (!mounted) return;
      if (context.canPop()) {
        context.pop();
      } else {
        context.go(AppRoutes.abc);
      }
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = AppErrorMapper.map(error));
    } finally {
      if (mounted) setState(() => _isDeleting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final detailAsync = ref.watch(expenseDetailProvider(widget.expenseId));
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        leading: const EditorialBackButton(),
        title: const Text('Detail Pengeluaran'),
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(1),
          child: Divider(height: 1),
        ),
      ),
      body: detailAsync.when(
        loading: () =>
            const AppLoadingView(message: 'Memuat detail pengeluaran...'),
        error: (err, _) {
          final f = AppErrorMapper.map(err);
          return AppErrorView(
            message: f.message,
            actionHint: f.actionHint,
            onRetry: () =>
                ref.invalidate(expenseDetailProvider(widget.expenseId)),
          );
        },
        data: (record) {
          if (record == null) {
            return AppEmptyView(
              icon: Icons.receipt_long_outlined,
              title: 'Transaksi tidak ditemukan',
              description:
                  'Pengeluaran ini mungkin sudah dihapus atau tidak lagi tersedia.',
              actionLabel: 'Kembali',
              onAction: () {
                if (context.canPop()) {
                  context.pop();
                } else {
                  context.go(AppRoutes.abc);
                }
              },
            );
          }
          return ListView(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 32),
            children: [
              BracketCard(
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SectionMicroLabel(record.classification.shortLabel),
                    const SizedBox(height: 6),
                    Text(record.name, style: theme.textTheme.titleLarge),
                    const SizedBox(height: 8),
                    Text(
                      CurrencyFormatter.formatRupiah(record.amount),
                      key: const Key('expense_detail_amount'),
                      style: theme.textTheme.displayMedium?.copyWith(
                        color: record.classification.isAbcEligible
                            ? AppColors.accent
                            : AppColors.ink,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        StatusBadge(
                          label: record.isEstimate ? 'Perkiraan' : 'Aktual',
                          foregroundColor: record.isEstimate
                              ? AppColors.warning
                              : AppColors.success,
                          backgroundColor: AppColors.background,
                          borderColor: record.isEstimate
                              ? AppColors.warning
                              : AppColors.success,
                        ),
                        StatusBadge(
                          label: record.paymentMethod.label,
                          foregroundColor: AppColors.ink,
                          backgroundColor: AppColors.surface,
                          borderColor: AppColors.line,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: 14),
                InlineErrorBanner(
                  message: _error!.message,
                  actionHint: _error!.actionHint,
                ),
              ],
              const SizedBox(height: 20),
              const SectionMicroLabel('Rincian'),
              const SizedBox(height: 4),
              KeyValueLine(
                label: 'Kategori',
                value: record.categoryName ?? '-',
              ),
              KeyValueLine(
                label: 'Tanggal',
                value: formatDateIndonesian(record.transactionDate),
              ),
              KeyValueLine(
                label: 'Bulan',
                value: formatPeriodIndonesian(record.period),
              ),
              KeyValueLine(
                label: 'Cara bayar',
                value: record.paymentMethod.label,
              ),
              KeyValueLine(
                label: 'Masuk hitungan HPP',
                value: record.classification.isAbcEligible ? 'Ya' : 'Tidak',
                subtitle: record.classification.explanation,
              ),
              KeyValueLine(
                label: 'Asal pencatatan',
                value: record.isSeedSimulation
                    ? 'Simulasi awal'
                    : 'Dicatat pengguna',
                subtitle: record.isSeedSimulation
                    ? 'Data awal Oktober–November 2026; dapat diubah atau dihapus.'
                    : null,
                showDivider: record.notes != null && record.notes!.trim().isNotEmpty,
              ),
              if (record.notes != null && record.notes!.trim().isNotEmpty)
                KeyValueLine(
                  label: 'Keterangan',
                  value: record.notes!,
                  showDivider: false,
                ),
              if (record.hasReceipt) ...[
                const SizedBox(height: 20),
                const SectionMicroLabel('Foto nota / struk'),
                const SizedBox(height: 8),
                _ReceiptPreview(path: record.receiptPath!),
              ],
              const SizedBox(height: 24),
              PrimaryButton(
                key: const Key('expense_detail_edit_button'),
                label: 'Ubah Pengeluaran',
                icon: Icons.edit_outlined,
                onPressed: _isDeleting
                    ? null
                    : () => context.push(AppRoutes.expenseEdit(record.id)),
              ),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  key: const Key('expense_detail_delete_button'),
                  onPressed: _isDeleting ? null : () => _confirmDelete(record),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.danger,
                    side: BorderSide(
                      color: AppColors.danger.withValues(alpha: 0.45),
                    ),
                    minimumSize: const Size(0, 48),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(AppRadius.button),
                    ),
                  ),
                  icon: const Icon(Icons.delete_outline, size: 18),
                  label: Text(_isDeleting ? 'Menghapus...' : 'Hapus Pengeluaran'),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _ReceiptPreview extends ConsumerWidget {
  const _ReceiptPreview({required this.path});

  final String path;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final urlAsync = ref.watch(expenseReceiptUrlProvider(path));
    return urlAsync.when(
      loading: () => const SizedBox(
        height: 120,
        child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
      ),
      error: (_, _) => const Text('Lampiran tersimpan, pratinjau tidak tersedia.'),
      data: (url) {
        if (url == null) {
          return Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(AppRadius.card),
              border: Border.all(color: AppColors.line),
            ),
            child: Text(
              'Lampiran tersimpan: $path',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          );
        }
        return ClipRRect(
          borderRadius: BorderRadius.circular(AppRadius.card),
          child: Container(
            decoration: BoxDecoration(
              border: Border.all(color: AppColors.line),
            ),
            child: Image.network(
              url,
              height: 220,
              width: double.infinity,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => Padding(
                padding: const EdgeInsets.all(16),
                child: Text('Gagal memuat foto nota ($path).'),
              ),
            ),
          ),
        );
      },
    );
  }
}
