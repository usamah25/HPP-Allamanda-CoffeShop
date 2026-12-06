import 'dart:typed_data';

import 'package:allamanda_hpp/core/errors/app_failure.dart';
import 'package:allamanda_hpp/core/formatters/currency_formatter.dart';
import 'package:allamanda_hpp/core/formatters/indonesian_number_parser.dart';
import 'package:allamanda_hpp/core/period/period_provider.dart';
import 'package:allamanda_hpp/core/router/app_router.dart';
import 'package:allamanda_hpp/core/theme/app_colors.dart';
import 'package:allamanda_hpp/core/widgets/app_buttons.dart';
import 'package:allamanda_hpp/core/widgets/editorial_primitives.dart';
import 'package:allamanda_hpp/core/widgets/editorial_selector.dart';
import 'package:allamanda_hpp/core/widgets/state_views.dart';
import 'package:allamanda_hpp/features/expenses/domain/expense_models.dart';
import 'package:allamanda_hpp/features/expenses/presentation/expense_providers.dart';
import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';

/// Fast, practical Add/Edit Expense screen with only 4 primary fields:
/// 1. Kategori
/// 2. Nominal (Rp)
/// 3. Tanggal
/// 4. Catatan (opsional)
///
/// Extra options (metode bayar, dampak HPP, status perkiraan/aktual, lampiran struk)
/// stay neatly tucked inside a collapsed `Opsi tambahan` section.
class ExpenseFormScreen extends ConsumerStatefulWidget {
  const ExpenseFormScreen({super.key, this.expenseId});

  final String? expenseId;

  bool get isEdit => expenseId != null;

  @override
  ConsumerState<ExpenseFormScreen> createState() => _ExpenseFormScreenState();
}

class _ExpenseFormScreenState extends ConsumerState<ExpenseFormScreen> {
  final _formKey = GlobalKey<FormState>();
  final _amountController = TextEditingController();
  final _noteController = TextEditingController();

  bool _initialized = false;
  bool _isSaving = false;
  AppFailure? _error;

  String? _categoryId;
  ExpenseClassification _classification = ExpenseClassification.abcOverhead;
  PaymentMethod _paymentMethod = PaymentMethod.bankTransfer;
  DateTime _transactionDate = DateTime.now();
  DateTime _period = normalizePeriod(DateTime.now());
  bool _isEstimate = false;

  String? _existingReceiptPath;
  bool _removeExistingReceipt = false;
  Uint8List? _newReceiptBytes;
  String? _newReceiptLabel;

  @override
  void dispose() {
    _amountController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  void _initCreateDefaults(List<ExpenseCategory> categories) {
    if (_initialized || widget.isEdit) return;
    _initialized = true;
    final selectedPeriod = ref.read(selectedPeriodProvider);
    _period = normalizePeriod(selectedPeriod);
    final now = DateTime.now();
    if (now.year == selectedPeriod.year && now.month == selectedPeriod.month) {
      _transactionDate = DateTime(now.year, now.month, now.day);
    } else {
      _transactionDate = DateTime(selectedPeriod.year, selectedPeriod.month, 1);
    }
    final activeCats = categories.where((c) => c.isActive).toList();
    if (activeCats.isNotEmpty) {
      _categoryId = activeCats.first.id;
      _classification = activeCats.first.defaultClassification;
    }
  }

  void _initFromRecord(ExpenseRecord rec) {
    if (_initialized) return;
    _initialized = true;
    _amountController.text = CurrencyFormatter.formatDecimal(rec.amount);
    _noteController.text = rec.name;
    _categoryId = rec.categoryId;
    _classification = rec.classification;
    _paymentMethod = rec.paymentMethod;
    _transactionDate = rec.transactionDate;
    _period = normalizePeriod(rec.period);
    _isEstimate = rec.isEstimate;
    _existingReceiptPath = rec.receiptPath;
  }

  Future<void> _pickTransactionDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _transactionDate,
      firstDate: DateTime(2020, 1, 1),
      lastDate: DateTime(2035, 12, 31),
    );
    if (picked == null) return;
    setState(() {
      _transactionDate = picked;
      _period = normalizePeriod(picked);
    });
  }

  Future<void> _pickReceipt() async {
    try {
      final picker = ImagePicker();
      final file = await picker.pickImage(source: ImageSource.gallery);
      if (file == null) return;
      final bytes = await file.readAsBytes();
      if (!mounted) return;
      setState(() {
        _newReceiptBytes = bytes;
        _newReceiptLabel = file.name;
        _removeExistingReceipt = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = AppErrorMapper.map(error));
    }
  }

  Future<void> _openQuickCreateCategory() async {
    final nameCtrl = TextEditingController();
    var cls = ExpenseClassification.abcOverhead;
    final created = await showDialog<ExpenseCategory>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          backgroundColor: AppColors.background,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.card),
          ),
          title: const Text('Kategori Baru'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  key: const Key('quick_cat_name_field'),
                  controller: nameCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Nama kategori',
                    hintText: 'Mis. Parkir & Ongkir',
                  ),
                ),
                const SizedBox(height: 12),
                EditorialSelectorField<ExpenseClassification>(
                  value: cls,
                  labelText: 'Jenis biaya',
                  sheetTitle: 'Pilih Jenis Biaya',
                  options: [
                    for (final c in ExpenseClassification.values)
                      EditorialOption(
                        value: c,
                        label: c.shortLabel,
                        subtitle: c.explanation,
                        badge: c.isAbcEligible ? 'HPP' : 'Non-HPP',
                        badgeAccent: c.isAbcEligible,
                      ),
                  ],
                  onChanged: (v) {
                    if (v != null) setDialogState(() => cls = v);
                  },
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Batal', style: TextStyle(color: AppColors.muted)),
            ),
            ElevatedButton(
              key: const Key('quick_cat_save_button'),
              onPressed: () async {
                final text = nameCtrl.text.trim();
                if (text.isEmpty) return;
                try {
                  final cat = await ref
                      .read(expenseCategoriesProvider.notifier)
                      .create(
                        ExpenseCategoryInput(
                          name: text,
                          defaultClassification: cls,
                        ),
                      );
                  if (dialogContext.mounted) {
                    Navigator.of(dialogContext).pop(cat);
                  }
                } catch (e) {
                  if (mounted) {
                    setState(() => _error = AppErrorMapper.map(e));
                  }
                }
              },
              child: const Text('Simpan'),
            ),
          ],
        ),
      ),
    );
    nameCtrl.dispose();
    if (created != null && mounted) {
      setState(() {
        _categoryId = created.id;
        _classification = created.defaultClassification;
      });
    }
  }

  Future<void> _submit(ExpenseCategory? selectedCategory) async {
    setState(() => _error = null);
    if (!(_formKey.currentState?.validate() ?? false)) return;

    if (_categoryId == null || _categoryId!.isEmpty || selectedCategory == null) {
      setState(() {
        _error = const ValidationFailure(
          message: 'Pilih kategori pengeluaran terlebih dahulu.',
        );
      });
      return;
    }

    final amount = IndonesianNumberParser.tryParse(_amountController.text);
    if (amount == null || amount <= Decimal.zero) {
      setState(() {
        _error = const ValidationFailure(
          message: 'Nominal pengeluaran harus lebih dari Rp0.',
        );
      });
      return;
    }

    final rawNote = _noteController.text.trim();
    // Keep entry effortless: optional note defaults name to category + short month.
    final resolvedName = rawNote.isNotEmpty
        ? rawNote
        : '${selectedCategory.name} (${formatPeriodShortIndonesian(_period)})';
    final resolvedSourceNote = rawNote.isNotEmpty
        ? rawNote
        : (_isEstimate ? 'Perkiraan bulanan' : 'Dicatat pengguna');

    setState(() => _isSaving = true);
    try {
      final input = ExpenseInput(
        id: widget.expenseId,
        categoryId: _categoryId!,
        name: resolvedName,
        classification: _classification,
        amount: amount,
        transactionDate: _transactionDate,
        period: _period,
        paymentMethod: _paymentMethod,
        notes: rawNote.isEmpty ? null : rawNote,
        receiptPath: _removeExistingReceipt ? null : _existingReceiptPath,
        includeReceiptPath: _removeExistingReceipt,
        isEstimate: _isEstimate,
        sourceNote: resolvedSourceNote,
        allocationMode: ExpenseAllocationMode.categoryPool,
      );

      await ref.read(periodExpensesProvider.notifier).saveExpense(
            input,
            newReceiptBytes: _newReceiptBytes,
          );
      if (!mounted) return;
      final activePeriod = ref.read(selectedPeriodProvider);
      if (normalizePeriod(activePeriod) != normalizePeriod(_period)) {
        ref.read(selectedPeriodProvider.notifier).setPeriod(_period);
      }
      context.pop();
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = AppErrorMapper.map(error));
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final categoriesAsync = ref.watch(expenseCategoriesProvider);

    if (widget.isEdit) {
      final detailAsync = ref.watch(expenseDetailProvider(widget.expenseId!));
      return detailAsync.when(
        loading: () => Scaffold(
          appBar: AppBar(
            leading: const EditorialBackButton(),
            title: const Text('Ubah Pengeluaran'),
          ),
          body: const AppLoadingView(message: 'Memuat transaksi...'),
        ),
        error: (err, _) {
          final f = AppErrorMapper.map(err);
          return Scaffold(
            appBar: AppBar(
              leading: const EditorialBackButton(),
              title: const Text('Ubah Pengeluaran'),
            ),
            body: AppErrorView(
              message: f.message,
              actionHint: f.actionHint,
              onRetry: () =>
                  ref.invalidate(expenseDetailProvider(widget.expenseId!)),
            ),
          );
        },
        data: (rec) {
          if (rec == null) {
            return Scaffold(
              appBar: AppBar(
                leading: const EditorialBackButton(),
                title: const Text('Ubah Pengeluaran'),
              ),
              body: AppEmptyView(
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
              ),
            );
          }
          _initFromRecord(rec);
          return _buildScaffold(context, categoriesAsync);
        },
      );
    }

    final categories = categoriesAsync.asData?.value ?? const [];
    if (categories.isNotEmpty) {
      _initCreateDefaults(categories);
    }
    return _buildScaffold(context, categoriesAsync);
  }

  Widget _buildScaffold(
    BuildContext context,
    AsyncValue<List<ExpenseCategory>> categoriesAsync,
  ) {
    final theme = Theme.of(context);
    final categories = categoriesAsync.asData?.value ?? const [];
    final selectable = categories
        .where((c) => c.isActive || c.id == _categoryId)
        .toList(growable: false);
    final selectedCategory = selectable
        .where((c) => c.id == _categoryId)
        .cast<ExpenseCategory?>()
        .firstOrNull;

    return Scaffold(
      appBar: AppBar(
        leading: const EditorialBackButton(),
        title: Text(widget.isEdit ? 'Ubah Pengeluaran' : 'Catat Pengeluaran'),
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(1),
          child: Divider(height: 1),
        ),
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 32),
          children: [
            if (_error != null) ...[
              InlineErrorBanner(
                key: const Key('expense_form_error'),
                message: _error!.message,
                actionHint: _error!.actionHint,
              ),
              const SizedBox(height: 14),
            ],
            if (!categoriesAsync.isLoading && selectable.isEmpty) ...[
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(AppRadius.card),
                  border: Border.all(color: AppColors.line),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Belum ada kategori pengeluaran.',
                      style: theme.textTheme.titleMedium,
                    ),
                    const SizedBox(height: 6),
                    SecondaryButton(
                      key: const Key('expense_form_seed_categories'),
                      label: 'Muat Kategori Bawaan Kedai Kopi',
                      onPressed: () async {
                        await ref
                            .read(expenseCategoriesProvider.notifier)
                            .seedDefaults();
                      },
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
            ],
            // 1. Kategori
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: EditorialSelectorField<String>(
                    key: ValueKey('expense_cat_$_categoryId'),
                    value: selectedCategory?.id,
                    labelText: 'Kategori',
                    sheetTitle: 'Pilih Kategori Pengeluaran',
                    sheetSubtitle:
                        'Cari kategori atau buat kategori baru sesuai kebutuhan kedai.',
                    hintText: 'Pilih kategori...',
                    leadingIcon: Icons.category_outlined,
                    searchHint: 'Cari gas, listrik, sewa, gaji...',
                    addNewLabel: 'Tambah kategori baru',
                    onAddNew: () async {
                      await _openQuickCreateCategory();
                      return _categoryId;
                    },
                    options: [
                      for (final cat in selectable)
                        EditorialOption<String>(
                          value: cat.id,
                          label: cat.isActive
                              ? cat.name
                              : '${cat.name} (Arsip)',
                          subtitle: (cat.description?.trim().isNotEmpty ?? false)
                              ? cat.description!.trim()
                              : cat.defaultClassification.shortLabel,
                          badge: cat.defaultClassification.isAbcEligible
                              ? 'HPP'
                              : 'Non-HPP',
                          badgeAccent: cat.defaultClassification.isAbcEligible,
                        ),
                    ],
                    onChanged: (value) {
                      if (value == null) return;
                      final match = selectable.firstWhere((c) => c.id == value);
                      setState(() {
                        _categoryId = match.id;
                        if (!widget.isEdit) {
                          _classification = match.defaultClassification;
                        }
                      });
                    },
                    validator: (value) =>
                        (value == null || value.isEmpty) ? 'Wajib dipilih' : null,
                  ),
                ),
                const SizedBox(width: 8),
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: IconButton(
                    key: const Key('expense_form_add_category_btn'),
                    tooltip: 'Tambah kategori baru',
                    onPressed: _openQuickCreateCategory,
                    style: IconButton.styleFrom(
                      backgroundColor: AppColors.surface,
                      side: const BorderSide(color: AppColors.line),
                      minimumSize: const Size(48, 48),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(AppRadius.button),
                      ),
                    ),
                    icon: const Icon(Icons.add, size: 20),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            // 2. Nominal
            TextFormField(
              key: const Key('expense_amount_field'),
              controller: _amountController,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(
                labelText: 'Nominal (Rp)',
                prefixText: 'Rp ',
                hintText: 'Mis. 1.250.000',
              ),
              validator: (v) {
                final parsed = IndonesianNumberParser.tryParse(v ?? '');
                if (parsed == null || parsed <= Decimal.zero) {
                  return 'Nominal harus lebih dari 0';
                }
                return null;
              },
            ),
            const SizedBox(height: 14),
            // 3. Tanggal
            InkWell(
              key: const Key('expense_date_picker'),
              onTap: _pickTransactionDate,
              borderRadius: BorderRadius.circular(AppRadius.button),
              child: InputDecorator(
                decoration: const InputDecoration(
                  labelText: 'Tanggal',
                  suffixIcon: Icon(Icons.calendar_today_outlined, size: 17),
                ),
                child: Text(formatDateIndonesian(_transactionDate)),
              ),
            ),
            const SizedBox(height: 14),
            // 4. Catatan (opsional)
            TextFormField(
              key: const Key('expense_name_field'),
              controller: _noteController,
              maxLines: 2,
              decoration: const InputDecoration(
                labelText: 'Catatan (opsional)',
                hintText:
                    'Mis. Token listrik PLN, isi ulang gas LPG, atau slip gaji',
              ),
            ),
            const SizedBox(height: 12),
            // Concise single-line explanation of HPP effect (anti-double-counting without jargon)
            Container(
              key: const Key('expense_anti_double_count_banner'),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: AppColors.line),
              ),
              child: Text(
                '${_classification.shortLabel}: ${_classification.explanation}',
                style: theme.textTheme.bodySmall?.copyWith(fontSize: 11.5),
              ),
            ),
            const SizedBox(height: 12),
            // Collapsed optional settings (keeps primary form to 4 simple fields!)
            Theme(
              data: theme.copyWith(dividerColor: Colors.transparent),
              child: ExpansionTile(
                key: const Key('expense_more_options_tile'),
                tilePadding: EdgeInsets.zero,
                childrenPadding: const EdgeInsets.only(top: 6, bottom: 8),
                title: Text(
                  'Opsi tambahan (opsional)',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: AppColors.ink,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                subtitle: Text(
                  '${_paymentMethod.label} · ${_isEstimate ? 'Perkiraan' : 'Aktual'} · ${formatPeriodShortIndonesian(_period)}',
                  style: theme.textTheme.bodySmall?.copyWith(fontSize: 11),
                ),
                children: [
                  EditorialSelectorField<ExpenseClassification>(
                    key: const Key('expense_class_dropdown'),
                    value: _classification,
                    labelText: 'Pengelompokan biaya',
                    sheetTitle: 'Pengelompokan Biaya',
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
                      if (v != null) setState(() => _classification = v);
                    },
                  ),
                  const SizedBox(height: 12),
                  EditorialSelectorField<PaymentMethod>(
                    value: _paymentMethod,
                    labelText: 'Cara bayar',
                    sheetTitle: 'Pilih Cara Bayar',
                    leadingIcon: Icons.payments_outlined,
                    options: [
                      for (final m in PaymentMethod.values)
                        EditorialOption(value: m, label: m.label),
                    ],
                    onChanged: (v) {
                      if (v != null) setState(() => _paymentMethod = v);
                    },
                  ),
                  const SizedBox(height: 10),
                  SwitchListTile(
                    key: const Key('expense_estimate_switch'),
                    contentPadding: EdgeInsets.zero,
                    value: _isEstimate,
                    activeThumbColor: AppColors.accent,
                    title: const Text('Tandai sebagai nilai perkiraan'),
                    subtitle: Text(
                      'Aktifkan jika nominal belum final dan akan diperbarui nanti.',
                      style: theme.textTheme.bodySmall?.copyWith(fontSize: 11),
                    ),
                    onChanged: (v) => setState(() => _isEstimate = v),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: SecondaryButton(
                          key: const Key('expense_pick_receipt_btn'),
                          label: _newReceiptLabel != null
                              ? 'Ganti Foto ($_newReceiptLabel)'
                              : (_existingReceiptPath != null &&
                                      !_removeExistingReceipt)
                                  ? 'Ganti Foto Nota'
                                  : 'Lampirkan Foto Nota',
                          onPressed: _pickReceipt,
                        ),
                      ),
                      if (_newReceiptBytes != null ||
                          (_existingReceiptPath != null &&
                              !_removeExistingReceipt))
                        IconButton(
                          tooltip: 'Hapus lampiran',
                          onPressed: () => setState(() {
                            _newReceiptBytes = null;
                            _newReceiptLabel = null;
                            _removeExistingReceipt = true;
                          }),
                          icon: const Icon(
                            Icons.delete_outline,
                            color: AppColors.danger,
                          ),
                        ),
                    ],
                  ),
                  if (_newReceiptBytes != null) ...[
                    const SizedBox(height: 8),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: Image.memory(
                        _newReceiptBytes!,
                        height: 140,
                        width: double.infinity,
                        fit: BoxFit.cover,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 18),
            PrimaryButton(
              key: const Key('expense_save_button'),
              label: widget.isEdit ? 'Simpan Perubahan' : 'Simpan Pengeluaran',
              isLoading: _isSaving,
              onPressed: _isSaving ? null : () => _submit(selectedCategory),
            ),
          ],
        ),
      ),
    );
  }
}
