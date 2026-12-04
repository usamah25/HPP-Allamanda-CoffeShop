import 'package:allamanda_hpp/core/errors/app_failure.dart';
import 'package:allamanda_hpp/core/formatters/currency_formatter.dart';
import 'package:allamanda_hpp/core/formatters/indonesian_number_parser.dart';
import 'package:allamanda_hpp/core/period/period_provider.dart';
import 'package:allamanda_hpp/core/theme/app_colors.dart';
import 'package:allamanda_hpp/core/widgets/accent_title.dart';
import 'package:allamanda_hpp/core/widgets/app_buttons.dart';
import 'package:allamanda_hpp/core/widgets/editorial_primitives.dart';
import 'package:allamanda_hpp/core/widgets/state_views.dart';
import 'package:allamanda_hpp/core/widgets/status_badge.dart';
import 'package:allamanda_hpp/features/expenses/domain/expense_models.dart';
import 'package:allamanda_hpp/features/expenses/presentation/expense_providers.dart';
import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Recurring monthly expense templates with idempotent `apply_recurring_expenses()` action.
class RecurringExpensesScreen extends ConsumerStatefulWidget {
  const RecurringExpensesScreen({super.key});

  @override
  ConsumerState<RecurringExpensesScreen> createState() =>
      _RecurringExpensesScreenState();
}

class _RecurringExpensesScreenState
    extends ConsumerState<RecurringExpensesScreen> {
  bool _isBusy = false;
  AppFailure? _error;
  String? _info;

  Future<void> _applyAll() async {
    final period = ref.read(selectedPeriodProvider);
    setState(() {
      _isBusy = true;
      _error = null;
      _info = null;
    });
    try {
      final created = await ref
          .read(recurringTemplatesProvider.notifier)
          .applyForSelectedPeriod();
      if (!mounted) return;
      setState(() {
        _info = created > 0
            ? '$created transaksi rutin berhasil dibuat untuk ${formatPeriodIndonesian(period)} '
                'dan biaya ABC otomatis tersinkron.'
            : 'Semua pos rutin aktif sudah diterapkan pada ${formatPeriodIndonesian(period)} (tidak ada duplikasi).';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = AppErrorMapper.map(e));
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _openEditor(
    List<ExpenseCategory> categories, [
    RecurringExpenseTemplate? existing,
  ]) async {
    final activeCats = categories
        .where((c) => c.isActive || c.id == existing?.categoryId)
        .toList();
    if (activeCats.isEmpty) {
      setState(() {
        _error = const ValidationFailure(
          message: 'Buat kategori pengeluaran terlebih dahulu.',
          actionHint: 'Buka menu Kategori untuk memuat 15 kategori bawaan.',
        );
      });
      return;
    }

    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final amountCtrl = TextEditingController(
      text: existing != null
          ? CurrencyFormatter.formatDecimal(existing.defaultAmount)
          : '',
    );
    final dayCtrl = TextEditingController(
      text: (existing?.dayOfMonth ?? 5).toString(),
    );
    final sourceCtrl = TextEditingController(
      text: existing?.sourceNoteDefault ?? 'Perkiraan rutin bulanan',
    );
    var catId = existing?.categoryId ?? activeCats.first.id;
    var cls = existing?.classification ?? activeCats.first.defaultClassification;
    var method = existing?.paymentMethod ?? PaymentMethod.bankTransfer;
    var isEstimate = existing?.isEstimateDefault ?? true;
    var isActive = existing?.isActive ?? true;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          backgroundColor: AppColors.background,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.card),
          ),
          title: Text(existing == null ? 'Pos Rutin Baru' : 'Ubah Pos Rutin'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<String>(
                  initialValue: catId,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Kategori'),
                  items: [
                    for (final c in activeCats)
                      DropdownMenuItem(
                        value: c.id,
                        child: Text(c.name, overflow: TextOverflow.ellipsis),
                      ),
                  ],
                  onChanged: (v) {
                    if (v == null) return;
                    final match = activeCats.firstWhere((c) => c.id == v);
                    setDialogState(() {
                      catId = v;
                      if (existing == null) cls = match.defaultClassification;
                    });
                  },
                ),
                const SizedBox(height: 10),
                TextField(
                  key: const Key('rec_name_field'),
                  controller: nameCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Nama pos rutin',
                    hintText: 'Mis. Sewa Area Produksi Bulanan',
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  key: const Key('rec_amount_field'),
                  controller: amountCtrl,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(
                    labelText: 'Nominal default (Rp)',
                    prefixText: 'Rp ',
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  key: const Key('rec_day_field'),
                  controller: dayCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Tanggal rutin (1–28)',
                  ),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<ExpenseClassification>(
                  initialValue: cls,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Klasifikasi'),
                  items: [
                    for (final c in ExpenseClassification.values)
                      DropdownMenuItem(
                        value: c,
                        child: Text(
                          c.shortLabel,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: (v) {
                    if (v != null) setDialogState(() => cls = v);
                  },
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<PaymentMethod>(
                  initialValue: method,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Metode bayar'),
                  items: [
                    for (final m in PaymentMethod.values)
                      DropdownMenuItem(
                        value: m,
                        child: Text(m.label, overflow: TextOverflow.ellipsis),
                      ),
                  ],
                  onChanged: (v) {
                    if (v != null) setDialogState(() => method = v);
                  },
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: sourceCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Catatan sumber default',
                  ),
                ),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  value: isEstimate,
                  title: const Text('Tandai sebagai Estimasi saat dibuat'),
                  onChanged: (v) => setDialogState(() => isEstimate = v ?? true),
                ),
                if (existing != null)
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    value: isActive,
                    title: const Text('Pos rutin aktif'),
                    onChanged: (v) =>
                        setDialogState(() => isActive = v ?? true),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Batal', style: TextStyle(color: AppColors.muted)),
            ),
            ElevatedButton(
              key: const Key('rec_save_button'),
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('Simpan'),
            ),
          ],
        ),
      ),
    );

    if (confirmed == true) {
      final parsedAmount = IndonesianNumberParser.tryParse(amountCtrl.text);
      final parsedDay = int.tryParse(dayCtrl.text.trim()) ?? 0;
      if (parsedAmount == null || parsedAmount <= Decimal.zero) {
        setState(() {
          _error = const ValidationFailure(
            message: 'Nominal default harus lebih dari 0.',
          );
        });
      } else {
        setState(() {
          _isBusy = true;
          _error = null;
          _info = null;
        });
        try {
          final input = RecurringExpenseInput(
            categoryId: catId,
            name: nameCtrl.text.trim(),
            classification: cls,
            defaultAmount: parsedAmount,
            paymentMethod: method,
            dayOfMonth: parsedDay,
            isEstimateDefault: isEstimate,
            sourceNoteDefault: sourceCtrl.text.trim(),
            isActive: isActive,
          );
          if (existing == null) {
            await ref.read(recurringTemplatesProvider.notifier).create(input);
          } else {
            await ref
                .read(recurringTemplatesProvider.notifier)
                .updateItem(existing.id, input);
          }
        } catch (e) {
          if (mounted) setState(() => _error = AppErrorMapper.map(e));
        } finally {
          if (mounted) setState(() => _isBusy = false);
        }
      }
    }

    nameCtrl.dispose();
    amountCtrl.dispose();
    dayCtrl.dispose();
    sourceCtrl.dispose();
  }

  Future<void> _deleteTemplate(RecurringExpenseTemplate tpl) async {
    setState(() {
      _isBusy = true;
      _error = null;
    });
    try {
      await ref.read(recurringTemplatesProvider.notifier).deleteItem(tpl.id);
    } catch (e) {
      if (mounted) setState(() => _error = AppErrorMapper.map(e));
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final templatesAsync = ref.watch(recurringTemplatesProvider);
    final categories =
        ref.watch(expenseCategoriesProvider).asData?.value ?? const [];
    final period = ref.watch(selectedPeriodProvider);
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        leading: const EditorialBackButton(),
        title: const Text('Pengeluaran Rutin'),
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(1),
          child: Divider(height: 1),
        ),
      ),
      body: RefreshIndicator(
        color: AppColors.accent,
        onRefresh: () => ref.read(recurringTemplatesProvider.notifier).reload(),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
          children: [
            const AccentTitle(prefix: 'Pos ', accentWord: 'Rutin Bulanan'),
            const SizedBox(height: 4),
            Text(
              'Simpan daftar tagihan tetap (sewa, gaji, internet, penyusutan), '
              'lalu terapkan sekaligus ke bulan terpilih. Aman ditekan ulang tanpa duplikasi.',
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: 12),
            const PeriodSelectorBar(),
            const SizedBox(height: 12),
            PrimaryButton(
              key: const Key('recurring_apply_button'),
              label: 'Terapkan ke ${formatPeriodShortIndonesian(period)}',
              icon: Icons.bolt_outlined,
              isLoading: _isBusy,
              onPressed: _isBusy ? null : _applyAll,
            ),
            const SizedBox(height: 8),
            SecondaryButton(
              key: const Key('recurring_add_button'),
              label: 'Tambah Pos Rutin Baru',
              onPressed: _isBusy ? null : () => _openEditor(categories),
            ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              InlineErrorBanner(
                message: _error!.message,
                actionHint: _error!.actionHint,
              ),
            ],
            if (_info != null) ...[
              const SizedBox(height: 12),
              Container(
                key: const Key('recurring_info_banner'),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.successSurface,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: AppColors.success.withValues(alpha: 0.35),
                  ),
                ),
                child: Text(_info!, style: theme.textTheme.bodySmall),
              ),
            ],
            const SizedBox(height: 18),
            templatesAsync.when(
              loading: () =>
                  const AppLoadingView(message: 'Memuat pos rutin...'),
              error: (err, _) {
                final f = AppErrorMapper.map(err);
                return AppErrorView(
                  message: f.message,
                  actionHint: f.actionHint,
                  onRetry: () =>
                      ref.read(recurringTemplatesProvider.notifier).reload(),
                );
              },
              data: (templates) {
                if (templates.isEmpty) {
                  return AppEmptyView(
                    icon: Icons.repeat_outlined,
                    title: 'Belum ada pos pengeluaran rutin',
                    description:
                        'Tambahkan template seperti gaji tetap, sewa tempat, Wi-Fi, '
                        'atau penyusutan bulanan agar tidak perlu mengetik ulang setiap bulan.',
                    actionLabel: 'Tambah Pos Rutin',
                    onAction: () => _openEditor(categories),
                  );
                }

                final totalActive = templates
                    .where((t) => t.isActive)
                    .fold(Decimal.zero, (s, t) => s + t.defaultAmount);

                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        SectionMicroLabel('${templates.length} template'),
                        Text(
                          'Aktif: ${CurrencyFormatter.formatRupiah(totalActive)}/bln',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: AppColors.ink,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    for (var i = 0; i < templates.length; i++)
                      Container(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        decoration: BoxDecoration(
                          border: i < templates.length - 1
                              ? const Border(
                                  bottom: BorderSide(color: AppColors.line),
                                )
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
                                    templates[i].name,
                                    style: theme.textTheme.titleMedium,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  CurrencyFormatter.formatRupiah(
                                    templates[i].defaultAmount,
                                  ),
                                  style: theme.textTheme.titleMedium?.copyWith(
                                    color: templates[i]
                                            .classification
                                            .isAbcEligible
                                        ? AppColors.accent
                                        : AppColors.ink,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Tiap tgl ${templates[i].dayOfMonth} · '
                              '${templates[i].categoryName ?? 'Kategori'} · '
                              '${templates[i].paymentMethod.label}',
                              style: theme.textTheme.bodySmall,
                            ),
                            const SizedBox(height: 6),
                            Row(
                              children: [
                                Expanded(
                                  child: Wrap(
                                    spacing: 6,
                                    runSpacing: 4,
                                    children: [
                                      templates[i].classification.isAbcEligible
                                          ? StatusBadge.overhead(
                                              label: templates[i]
                                                  .classification
                                                  .shortLabel,
                                            )
                                          : StatusBadge.inactive(
                                              label: templates[i]
                                                  .classification
                                                  .shortLabel,
                                            ),
                                      if (!templates[i].isActive)
                                        StatusBadge.inactive(label: 'Nonaktif'),
                                    ],
                                  ),
                                ),
                                IconButton(
                                  tooltip: 'Ubah',
                                  onPressed: () =>
                                      _openEditor(categories, templates[i]),
                                  icon: const Icon(Icons.edit_outlined, size: 18),
                                ),
                                IconButton(
                                  tooltip: 'Hapus',
                                  onPressed: () =>
                                      _deleteTemplate(templates[i]),
                                  icon: const Icon(
                                    Icons.delete_outline,
                                    size: 18,
                                    color: AppColors.danger,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}
