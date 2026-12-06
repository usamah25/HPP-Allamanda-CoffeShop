import 'package:allamanda_hpp/core/errors/app_failure.dart';
import 'package:allamanda_hpp/core/theme/app_colors.dart';
import 'package:allamanda_hpp/core/widgets/accent_title.dart';
import 'package:allamanda_hpp/core/widgets/app_buttons.dart';
import 'package:allamanda_hpp/core/widgets/editorial_primitives.dart';
import 'package:allamanda_hpp/core/widgets/editorial_selector.dart';
import 'package:allamanda_hpp/core/widgets/state_views.dart';
import 'package:allamanda_hpp/core/widgets/status_badge.dart';
import 'package:allamanda_hpp/features/expenses/domain/expense_models.dart';
import 'package:allamanda_hpp/features/expenses/presentation/expense_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Simple expense category manager (no technical ABC allocation jargon).
///
/// Any new operational category automatically receives a balanced 100% server-side
/// default allocation behind the scenes via `ensure_default_category_allocation()`.
class ExpenseCategoriesScreen extends ConsumerStatefulWidget {
  const ExpenseCategoriesScreen({super.key});

  @override
  ConsumerState<ExpenseCategoriesScreen> createState() =>
      _ExpenseCategoriesScreenState();
}

class _ExpenseCategoriesScreenState
    extends ConsumerState<ExpenseCategoriesScreen> {
  bool _isBusy = false;
  AppFailure? _error;
  String? _info;

  Future<void> _seedDefaults() async {
    setState(() {
      _isBusy = true;
      _error = null;
      _info = null;
    });
    try {
      final count =
          await ref.read(expenseCategoriesProvider.notifier).seedDefaults();
      if (!mounted) return;
      setState(() {
        _info = count > 0
            ? '$count kategori bawaan berhasil ditambahkan.'
            : 'Semua kategori bawaan sudah tersedia.';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = AppErrorMapper.map(e));
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _openEditor([ExpenseCategory? existing]) async {
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final descCtrl = TextEditingController(text: existing?.description ?? '');
    var cls =
        existing?.defaultClassification ?? ExpenseClassification.abcOverhead;

    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          backgroundColor: AppColors.background,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.card),
          ),
          title: Text(existing == null ? 'Tambah Kategori' : 'Ubah Kategori'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  key: const Key('cat_dialog_name_field'),
                  controller: nameCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Nama kategori',
                    hintText: 'Mis. Listrik (PLN) atau Pengiriman',
                  ),
                ),
                const SizedBox(height: 12),
                EditorialSelectorField<ExpenseClassification>(
                  key: const Key('cat_dialog_class_dropdown'),
                  value: cls,
                  labelText: 'Pengelompokan biaya',
                  sheetTitle: 'Pilih Pengelompokan Biaya',
                  options: [
                    for (final c in ExpenseClassification.values)
                      EditorialOption(
                        value: c,
                        label: c.label,
                        subtitle: c.explanation,
                        badge: c.isAbcEligible ? 'HPP' : 'Non-HPP',
                        badgeAccent: c.isAbcEligible,
                      ),
                  ],
                  onChanged: (v) {
                    if (v != null) setDialogState(() => cls = v);
                  },
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: descCtrl,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'Keterangan (opsional)',
                    hintText: 'Contoh pengeluaran dalam kategori ini',
                  ),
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
              key: const Key('cat_dialog_save_button'),
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('Simpan'),
            ),
          ],
        ),
      ),
    );

    if (saved == true) {
      final input = ExpenseCategoryInput(
        name: nameCtrl.text.trim(),
        defaultClassification: cls,
        description: descCtrl.text.trim(),
      );
      setState(() {
        _isBusy = true;
        _error = null;
        _info = null;
      });
      try {
        if (existing == null) {
          await ref.read(expenseCategoriesProvider.notifier).create(input);
        } else {
          await ref
              .read(expenseCategoriesProvider.notifier)
              .updateItem(existing.id, input);
        }
      } catch (e) {
        if (mounted) setState(() => _error = AppErrorMapper.map(e));
      } finally {
        if (mounted) setState(() => _isBusy = false);
      }
    }

    nameCtrl.dispose();
    descCtrl.dispose();
  }

  Future<void> _toggleActive(ExpenseCategory cat) async {
    setState(() {
      _isBusy = true;
      _error = null;
      _info = null;
    });
    try {
      await ref
          .read(expenseCategoriesProvider.notifier)
          .setActive(cat.id, !cat.isActive);
    } catch (e) {
      if (mounted) setState(() => _error = AppErrorMapper.map(e));
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final categoriesAsync = ref.watch(expenseCategoriesProvider);
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        leading: const EditorialBackButton(),
        title: const Text('Kategori Pengeluaran'),
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(1),
          child: Divider(height: 1),
        ),
      ),
      body: RefreshIndicator(
        color: AppColors.accent,
        onRefresh: () => ref.read(expenseCategoriesProvider.notifier).reload(),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
          children: [
            const AccentTitle(prefix: 'Kategori ', accentWord: 'Biaya'),
            const SizedBox(height: 4),
            Text(
              'Kelompokkan pengeluaran usaha agar pencatatan cepat dan laporan rapi. '
              'Kategori lama dapat diarsipkan tanpa menghapus riwayat.',
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: 14),
            PrimaryButton(
              key: const Key('expense_cat_add_btn'),
              label: 'Tambah Kategori',
              icon: Icons.add,
              isLoading: _isBusy,
              onPressed: _isBusy ? null : () => _openEditor(),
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
                padding: const EdgeInsets.all(10),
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
            categoriesAsync.when(
              loading: () =>
                  const AppLoadingView(message: 'Memuat kategori...'),
              error: (err, _) {
                final f = AppErrorMapper.map(err);
                return AppErrorView(
                  message: f.message,
                  actionHint: f.actionHint,
                  onRetry: () =>
                      ref.read(expenseCategoriesProvider.notifier).reload(),
                );
              },
              data: (categories) {
                if (categories.isEmpty) {
                  return AppEmptyView(
                    icon: Icons.category_outlined,
                    title: 'Belum ada kategori pengeluaran',
                    description:
                        'Muat 15 kategori bawaan kedai kopi (gaji, listrik, air, '
                        'internet, gas, sewa, perawatan, bahan baku, dll).',
                    actionLabel: 'Muat Kategori Bawaan',
                    onAction: _seedDefaults,
                  );
                }

                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SectionMicroLabel('${categories.length} kategori'),
                    const SizedBox(height: 4),
                    for (var i = 0; i < categories.length; i++)
                      Container(
                        padding: const EdgeInsets.symmetric(vertical: 11),
                        decoration: BoxDecoration(
                          border: i < categories.length - 1
                              ? const Border(
                                  bottom: BorderSide(color: AppColors.line),
                                )
                              : null,
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    categories[i].name,
                                    style:
                                        theme.textTheme.titleMedium?.copyWith(
                                      color: categories[i].isActive
                                          ? AppColors.ink
                                          : AppColors.muted,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Wrap(
                                    spacing: 6,
                                    runSpacing: 4,
                                    children: [
                                      categories[i]
                                              .defaultClassification
                                              .isAbcEligible
                                          ? StatusBadge.overhead(
                                              label:
                                                  '${categories[i].defaultClassification.shortLabel} · HPP',
                                            )
                                          : StatusBadge.inactive(
                                              label: categories[i]
                                                  .defaultClassification
                                                  .shortLabel,
                                            ),
                                      if (!categories[i].isActive)
                                        StatusBadge.inactive(label: 'Arsip'),
                                    ],
                                  ),
                                  if (categories[i].description != null &&
                                      categories[i]
                                          .description!
                                          .trim()
                                          .isNotEmpty) ...[
                                    const SizedBox(height: 4),
                                    Text(
                                      categories[i].description!,
                                      style: theme.textTheme.bodySmall,
                                    ),
                                  ],
                                ],
                              ),
                            ),
                            IconButton(
                              key: Key('cat_edit_${categories[i].id}'),
                              tooltip: 'Ubah kategori',
                              onPressed: () => _openEditor(categories[i]),
                              icon: const Icon(Icons.edit_outlined, size: 18),
                            ),
                            IconButton(
                              key: Key('cat_toggle_${categories[i].id}'),
                              tooltip: categories[i].isActive
                                  ? 'Arsipkan'
                                  : 'Aktifkan kembali',
                              onPressed: () => _toggleActive(categories[i]),
                              icon: Icon(
                                categories[i].isActive
                                    ? Icons.archive_outlined
                                    : Icons.unarchive_outlined,
                                size: 18,
                                color: AppColors.muted,
                              ),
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
