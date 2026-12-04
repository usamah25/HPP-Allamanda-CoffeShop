import 'dart:typed_data';

import 'package:allamanda_hpp/core/errors/app_failure.dart';
import 'package:allamanda_hpp/core/formatters/currency_formatter.dart';
import 'package:allamanda_hpp/core/formatters/indonesian_number_parser.dart';
import 'package:allamanda_hpp/core/period/period_provider.dart';
import 'package:allamanda_hpp/core/theme/app_colors.dart';
import 'package:allamanda_hpp/core/widgets/app_buttons.dart';
import 'package:allamanda_hpp/core/widgets/editorial_primitives.dart';
import 'package:allamanda_hpp/core/widgets/source_note_field.dart';
import 'package:allamanda_hpp/core/widgets/state_views.dart';
import 'package:allamanda_hpp/features/activities/presentation/activity_providers.dart';
import 'package:allamanda_hpp/features/costs/domain/cost_models.dart';
import 'package:allamanda_hpp/features/costs/presentation/cost_providers.dart';
import 'package:allamanda_hpp/features/expenses/domain/expense_models.dart';
import 'package:allamanda_hpp/features/expenses/presentation/expense_providers.dart';
import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';

/// Add/Edit Operational Expense screen backed by atomic `save_expense()` RPC.
class ExpenseFormScreen extends ConsumerStatefulWidget {
  const ExpenseFormScreen({super.key, this.expenseId});

  final String? expenseId;

  bool get isEdit => expenseId != null;

  @override
  ConsumerState<ExpenseFormScreen> createState() => _ExpenseFormScreenState();
}

class _ExpenseFormScreenState extends ConsumerState<ExpenseFormScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _amountController = TextEditingController();
  final _sourceNoteController = TextEditingController();
  final _notesController = TextEditingController();

  bool _initialized = false;
  bool _isSaving = false;
  AppFailure? _error;

  String? _categoryId;
  ExpenseClassification _classification = ExpenseClassification.abcOverhead;
  PaymentMethod _paymentMethod = PaymentMethod.bankTransfer;
  ExpenseAllocationMode _allocationMode = ExpenseAllocationMode.categoryPool;
  DateTime _transactionDate = DateTime.now();
  DateTime _period = normalizePeriod(DateTime.now());
  bool _isEstimate = false;

  String? _existingReceiptPath;
  bool _removeExistingReceipt = false;
  Uint8List? _newReceiptBytes;
  String? _newReceiptLabel;

  bool _useInlineAllocations = false;
  final List<_InlineAllocRow> _allocRows = [];

  @override
  void dispose() {
    _nameController.dispose();
    _amountController.dispose();
    _sourceNoteController.dispose();
    _notesController.dispose();
    for (final row in _allocRows) {
      row.controller.dispose();
    }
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
    _nameController.text = rec.name;
    _amountController.text = CurrencyFormatter.formatDecimal(rec.amount);
    _sourceNoteController.text = rec.sourceNote ?? '';
    _notesController.text = rec.notes ?? '';
    _categoryId = rec.categoryId;
    _classification = rec.classification;
    _paymentMethod = rec.paymentMethod;
    _allocationMode = rec.allocationMode;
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
    var cls = _classification;
    final created = await showDialog<ExpenseCategory>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          backgroundColor: AppColors.background,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.card),
          ),
          title: const Text('Kategori Pengeluaran Baru'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  key: const Key('quick_cat_name_field'),
                  controller: nameCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Nama kategori',
                    hintText: 'Mis. Parkir & Pengiriman',
                  ),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<ExpenseClassification>(
                  initialValue: cls,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Klasifikasi default',
                  ),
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

  void _addAllocRow(String? defaultActivityId) {
    setState(() {
      final preceding = _allocRows
          .map((r) => IndonesianNumberParser.tryParse(r.controller.text) ?? Decimal.zero)
          .toList();
      final remaining = AllocationMath.remainingForLastRow(preceding);
      final initial = remaining > Decimal.zero ? remaining : Decimal.zero;
      _allocRows.add(
        _InlineAllocRow(
          activityId: defaultActivityId,
          controller: TextEditingController(
            text: initial > Decimal.zero
                ? CurrencyFormatter.formatDecimal(initial)
                : '',
          ),
        ),
      );
    });
  }

  void _autoBalanceLastRow() {
    if (_allocRows.isEmpty) return;
    final preceding = <Decimal>[];
    for (var i = 0; i < _allocRows.length - 1; i++) {
      preceding.add(
        IndonesianNumberParser.tryParse(_allocRows[i].controller.text) ??
            Decimal.zero,
      );
    }
    final remaining = AllocationMath.remainingForLastRow(preceding);
    setState(() {
      _allocRows.last.controller.text = remaining > Decimal.zero
          ? CurrencyFormatter.formatDecimal(remaining)
          : '0';
    });
  }

  Decimal get _inlineAllocSum {
    return AllocationMath.sum(
      _allocRows
          .map(
            (r) =>
                IndonesianNumberParser.tryParse(r.controller.text) ??
                Decimal.zero,
          )
          .toList(),
    );
  }

  Future<void> _submit() async {
    setState(() => _error = null);
    if (!(_formKey.currentState?.validate() ?? false)) return;

    if (_categoryId == null || _categoryId!.isEmpty) {
      setState(() {
        _error = const ValidationFailure(
          message: 'Pilih kategori pengeluaran terlebih dahulu.',
          actionHint: 'Atau buat kategori baru menggunakan tombol + Kategori.',
        );
      });
      return;
    }

    final amount = IndonesianNumberParser.tryParse(_amountController.text);
    if (amount == null || amount <= Decimal.zero) {
      setState(() {
        _error = const ValidationFailure(
          message: 'Nominal pengeluaran harus berupa angka lebih dari 0.',
        );
      });
      return;
    }

    List<AllocationDraftItem>? inlineAllocs;
    if (_classification.isAbcEligible &&
        _useInlineAllocations &&
        _allocRows.isNotEmpty) {
      final drafts = <AllocationDraftItem>[];
      for (final row in _allocRows) {
        final share = IndonesianNumberParser.tryParse(row.controller.text);
        if (row.activityId == null || share == null) {
          setState(() {
            _error = const ValidationFailure(
              message: 'Lengkapi aktivitas dan persentase pada semua baris alokasi.',
            );
          });
          return;
        }
        drafts.add(AllocationDraftItem(activityId: row.activityId!, sharePct: share));
      }
      if (!AllocationMath.isValidDraft(drafts)) {
        setState(() {
          _error = ValidationFailure(
            message:
                'Total alokasi aktivitas harus tepat 100% (sekarang ${CurrencyFormatter.formatDecimal(_inlineAllocSum)}%).',
            actionHint: 'Gunakan tombol "Genapkan 100%" pada baris terakhir.',
          );
        });
        return;
      }
      inlineAllocs = drafts;
    }

    setState(() => _isSaving = true);
    try {
      final input = ExpenseInput(
        id: widget.expenseId,
        categoryId: _categoryId!,
        name: _nameController.text.trim(),
        classification: _classification,
        amount: amount,
        transactionDate: _transactionDate,
        period: _period,
        paymentMethod: _paymentMethod,
        notes: _notesController.text.trim(),
        receiptPath: _removeExistingReceipt ? null : _existingReceiptPath,
        includeReceiptPath: _removeExistingReceipt,
        isEstimate: _isEstimate,
        sourceNote: _sourceNoteController.text.trim(),
        allocationMode: _allocationMode,
        inlineAllocations: inlineAllocs,
      );

      await ref.read(periodExpensesProvider.notifier).saveExpense(
            input,
            newReceiptBytes: _newReceiptBytes,
          );
      if (!mounted) return;
      // Align active period if the user saved into a different month.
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
    final activities =
        ref.watch(activitiesProvider).asData?.value ?? const [];
    final resourceCosts =
        ref.watch(resourceCostsProvider).asData?.value ?? const [];
    final hasManualCosts = resourceCosts.any((c) => !c.isFromExpenseLedger);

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
          _initFromRecord(rec);
          return _buildScaffold(
            context,
            categoriesAsync: categoriesAsync,
            activities: activities
                .map((a) => (id: a.id, name: a.name))
                .toList(growable: false),
            hasManualCosts: hasManualCosts,
          );
        },
      );
    }

    final categories = categoriesAsync.asData?.value ?? const [];
    if (categories.isNotEmpty) {
      _initCreateDefaults(categories);
    }

    return _buildScaffold(
      context,
      categoriesAsync: categoriesAsync,
      activities: activities
          .map((a) => (id: a.id, name: a.name))
          .toList(growable: false),
      hasManualCosts: hasManualCosts,
    );
  }

  Widget _buildScaffold(
    BuildContext context, {
    required AsyncValue<List<ExpenseCategory>> categoriesAsync,
    required List<({String id, String name})> activities,
    required bool hasManualCosts,
  }) {
    final theme = Theme.of(context);
    final categories = categoriesAsync.asData?.value ?? const [];
    final selectableCategories = categories
        .where((c) => c.isActive || c.id == _categoryId)
        .toList(growable: false);
    final selectedCategory = selectableCategories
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
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
          children: [
            if (_error != null) ...[
              InlineErrorBanner(
                key: const Key('expense_form_error'),
                message: _error!.message,
                actionHint: _error!.actionHint,
              ),
              const SizedBox(height: 14),
            ],
            if (categoriesAsync.isLoading)
              const Padding(
                padding: EdgeInsets.only(bottom: 12),
                child: LinearProgressIndicator(minHeight: 2),
              ),
            if (!categoriesAsync.isLoading && selectableCategories.isEmpty) ...[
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
                    const SizedBox(height: 4),
                    Text(
                      'Muat 15 kategori bawaan kedai kopi (gaji, listrik, air, '
                      'internet, sewa, bahan baku, dll) agar pencatatan cepat.',
                      style: theme.textTheme.bodySmall,
                    ),
                    const SizedBox(height: 10),
                    SecondaryButton(
                      key: const Key('expense_form_seed_categories'),
                      label: 'Buat 15 Kategori Bawaan',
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
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: DropdownButtonFormField<String>(
                    key: ValueKey('expense_cat_$_categoryId'),
                    initialValue: selectedCategory?.id,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Kategori pengeluaran',
                    ),
                    items: [
                      for (final cat in selectableCategories)
                        DropdownMenuItem(
                          value: cat.id,
                          child: Text(
                            cat.isActive ? cat.name : '${cat.name} (Arsip)',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                    onChanged: (value) {
                      if (value == null) return;
                      final match = selectableCategories.firstWhere(
                        (c) => c.id == value,
                      );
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
            TextFormField(
              key: const Key('expense_name_field'),
              controller: _nameController,
              decoration: const InputDecoration(
                labelText: 'Nama pengeluaran / keterangan',
                hintText: 'Mis. Token Listrik PLN #1 atau Gaji Barista Nov',
              ),
              validator: (v) =>
                  (v?.trim().isEmpty ?? true) ? 'Nama wajib diisi' : null,
            ),
            const SizedBox(height: 14),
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
            Row(
              children: [
                Expanded(
                  child: InkWell(
                    key: const Key('expense_date_picker'),
                    onTap: _pickTransactionDate,
                    borderRadius: BorderRadius.circular(AppRadius.button),
                    child: InputDecorator(
                      decoration: const InputDecoration(
                        labelText: 'Tanggal transaksi',
                        suffixIcon: Icon(Icons.calendar_today_outlined, size: 17),
                      ),
                      child: Text(formatDateIndonesian(_transactionDate)),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: InputDecorator(
                    decoration: const InputDecoration(
                      labelText: 'Periode bulan',
                    ),
                    child: Row(
                      children: [
                        InkWell(
                          onTap: () => setState(
                            () => _period = DateTime(
                              _period.year,
                              _period.month - 1,
                              1,
                            ),
                          ),
                          child: const Icon(Icons.chevron_left, size: 18),
                        ),
                        Expanded(
                          child: Text(
                            formatPeriodShortIndonesian(_period),
                            textAlign: TextAlign.center,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        InkWell(
                          onTap: () => setState(
                            () => _period = DateTime(
                              _period.year,
                              _period.month + 1,
                              1,
                            ),
                          ),
                          child: const Icon(Icons.chevron_right, size: 18),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            const SectionMicroLabel('Metode pembayaran'),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final method in PaymentMethod.values)
                  ChoiceChip(
                    key: Key('expense_method_${method.dbValue}'),
                    label: Text(method.label),
                    selected: _paymentMethod == method,
                    selectedColor: AppColors.ink,
                    backgroundColor: AppColors.surface,
                    labelStyle: TextStyle(
                      fontSize: 12,
                      color: _paymentMethod == method
                          ? AppColors.background
                          : AppColors.ink,
                    ),
                    onSelected: (_) => setState(() => _paymentMethod = method),
                  ),
              ],
            ),
            const SizedBox(height: 18),
            const SectionMicroLabel('Klasifikasi & dampak ke HPP'),
            const SizedBox(height: 8),
            for (final cls in ExpenseClassification.values)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: InkWell(
                  key: Key('expense_class_${cls.dbValue}'),
                  borderRadius: BorderRadius.circular(8),
                  onTap: () => setState(() => _classification = cls),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: _classification == cls
                          ? AppColors.surface
                          : AppColors.background,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: _classification == cls
                            ? (cls.isAbcEligible
                                ? AppColors.accent
                                : AppColors.ink)
                            : AppColors.line,
                        width: _classification == cls ? 1.4 : 1,
                      ),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          _classification == cls
                              ? Icons.radio_button_checked
                              : Icons.radio_button_off,
                          size: 18,
                          color: _classification == cls
                              ? (cls.isAbcEligible
                                  ? AppColors.accent
                                  : AppColors.ink)
                              : AppColors.muted,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                cls.label,
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                cls.explanation,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  fontSize: 11.5,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            const SizedBox(height: 8),
            _AntiDoubleCountingBanner(
              classification: _classification,
              hasManualCosts: hasManualCosts,
              categoryHasDefaultAllocation:
                  selectedCategory?.hasValidDefaultAllocation ?? false,
            ),
            if (_classification.isAbcEligible) ...[
              const SizedBox(height: 16),
              const SectionMicroLabel('Mode alokasi ke pool ABC'),
              const SizedBox(height: 8),
              Row(
                children: [
                  for (final mode in ExpenseAllocationMode.values)
                    Expanded(
                      child: Padding(
                        padding: EdgeInsets.only(
                          right: mode == ExpenseAllocationMode.categoryPool
                              ? 8
                              : 0,
                        ),
                        child: InkWell(
                          key: Key('expense_alloc_mode_${mode.dbValue}'),
                          onTap: () => setState(() => _allocationMode = mode),
                          borderRadius: BorderRadius.circular(8),
                          child: Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: _allocationMode == mode
                                  ? AppColors.ink
                                  : AppColors.surface,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: _allocationMode == mode
                                    ? AppColors.ink
                                    : AppColors.line,
                              ),
                            ),
                            child: Text(
                              mode.label,
                              textAlign: TextAlign.center,
                              style: theme.textTheme.bodySmall?.copyWith(
                                fontSize: 11.5,
                                color: _allocationMode == mode
                                    ? AppColors.background
                                    : AppColors.ink,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                _allocationMode.description,
                style: theme.textTheme.bodySmall?.copyWith(fontSize: 11.5),
              ),
              if (activities.isNotEmpty) ...[
                const SizedBox(height: 10),
                CheckboxListTile(
                  key: const Key('expense_inline_alloc_toggle'),
                  contentPadding: EdgeInsets.zero,
                  value: _useInlineAllocations,
                  title: Text(
                    'Atur pembagian aktivitas 100% langsung di sini (opsional)',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: AppColors.ink,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  subtitle: Text(
                    selectedCategory?.hasValidDefaultAllocation == true
                        ? 'Jika tidak dicentang, alokasi default kategori (100%) dipakai otomatis.'
                        : 'Anda juga bisa mengaturnya nanti melalui ABC → Biaya Sumber Daya.',
                    style: theme.textTheme.bodySmall?.copyWith(fontSize: 11),
                  ),
                  onChanged: (val) {
                    setState(() {
                      _useInlineAllocations = val ?? false;
                      if (_useInlineAllocations && _allocRows.isEmpty) {
                        _addAllocRow(activities.first.id);
                      }
                    });
                  },
                ),
                if (_useInlineAllocations) ...[
                  for (var i = 0; i < _allocRows.length; i++)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Row(
                        children: [
                          Expanded(
                            flex: 3,
                            child: DropdownButtonFormField<String>(
                              initialValue: _allocRows[i].activityId,
                              isExpanded: true,
                              decoration: const InputDecoration(
                                labelText: 'Aktivitas',
                                contentPadding: EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 8,
                                ),
                              ),
                              items: [
                                for (final a in activities)
                                  DropdownMenuItem(
                                    value: a.id,
                                    child: Text(
                                      a.name,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                              ],
                              onChanged: (v) =>
                                  setState(() => _allocRows[i].activityId = v),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            flex: 2,
                            child: TextFormField(
                              controller: _allocRows[i].controller,
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                decimal: true,
                              ),
                              onChanged: (_) => setState(() {}),
                              decoration: const InputDecoration(
                                labelText: 'Porsi',
                                suffixText: '%',
                                contentPadding: EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 8,
                                ),
                              ),
                            ),
                          ),
                          IconButton(
                            tooltip: 'Hapus baris',
                            onPressed: () {
                              setState(() {
                                _allocRows[i].controller.dispose();
                                _allocRows.removeAt(i);
                              });
                            },
                            icon: const Icon(Icons.close, size: 18),
                          ),
                        ],
                      ),
                    ),
                  Row(
                    children: [
                      Text(
                        'Total: ${CurrencyFormatter.formatDecimal(_inlineAllocSum)}%',
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontWeight: FontWeight.w600,
                          color: _inlineAllocSum == AllocationMath.hundred
                              ? AppColors.success
                              : AppColors.danger,
                        ),
                      ),
                      const Spacer(),
                      TextButton(
                        onPressed: _autoBalanceLastRow,
                        child: const Text('Genapkan 100%'),
                      ),
                      TextButton(
                        onPressed: () {
                          final used = _allocRows
                              .map((r) => r.activityId)
                              .whereType<String>()
                              .toSet();
                          final next = activities
                              .where((a) => !used.contains(a.id))
                              .firstOrNull;
                          _addAllocRow(next?.id ?? activities.first.id);
                        },
                        child: const Text('+ Baris'),
                      ),
                    ],
                  ),
                ],
              ],
            ],
            const SizedBox(height: 18),
            SourceNoteSection(
              isEstimate: _isEstimate,
              onEstimateChanged: (v) => setState(() => _isEstimate = v),
              controller: _sourceNoteController,
              estimateKey: const Key('expense_estimate_btn'),
              actualKey: const Key('expense_actual_btn'),
              fieldKey: const Key('expense_source_note_field'),
              suggestions: const [
                'Nota',
                'Struk PLN',
                'Slip gaji',
                'Tagihan',
                'Mutasi bank',
                'Perkiraan awal',
              ],
            ),
            const SizedBox(height: 16),
            TextFormField(
              key: const Key('expense_notes_field'),
              controller: _notesController,
              maxLines: 2,
              decoration: const InputDecoration(
                labelText: 'Catatan tambahan (opsional)',
                hintText: 'Detail pemasok, nomor meter, atau keterangan shift',
              ),
            ),
            const SizedBox(height: 16),
            const SectionMicroLabel('Lampiran struk / nota (opsional, maks 200 KB)'),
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
                            ? 'Ganti Foto Struk Tersimpan'
                            : 'Unggah Foto Struk / Nota',
                    onPressed: _pickReceipt,
                  ),
                ),
                if (_newReceiptBytes != null ||
                    (_existingReceiptPath != null && !_removeExistingReceipt))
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
            const SizedBox(height: 24),
            PrimaryButton(
              key: const Key('expense_save_button'),
              label: widget.isEdit ? 'Simpan Perubahan' : 'Simpan Pengeluaran',
              isLoading: _isSaving,
              onPressed: _isSaving ? null : _submit,
            ),
          ],
        ),
      ),
    );
  }
}

class _InlineAllocRow {
  _InlineAllocRow({required this.activityId, required this.controller});

  String? activityId;
  final TextEditingController controller;
}

class _AntiDoubleCountingBanner extends StatelessWidget {
  const _AntiDoubleCountingBanner({
    required this.classification,
    required this.hasManualCosts,
    required this.categoryHasDefaultAllocation,
  });

  final ExpenseClassification classification;
  final bool hasManualCosts;
  final bool categoryHasDefaultAllocation;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final (String title, String body, Color borderColor) =
        switch (classification) {
      ExpenseClassification.directMaterial => (
          'Anti hitung ganda: tidak masuk pool ABC',
          'Pembelian bahan baku & kemasan resep tetap tercatat di total pengeluaran '
              'bulanan dan dibandingkan dengan konsumsi resep di Laporan. Harga satuan '
              'untuk HPP tetap diambil dari tab Bahan.',
          AppColors.ink.withValues(alpha: 0.25),
        ),
      ExpenseClassification.periodExpense => (
          'Biaya periode di luar HPP menu',
          'Biaya ini dicatat pada laporan pengeluaran operasional, namun tidak '
              'dibebankan ke HPP per gelas/porsi.',
          AppColors.line,
        ),
      ExpenseClassification.unexpectedExpense => (
          'Dipisahkan agar HPP tetap stabil',
          'Pengeluaran insidental/darurat tampil terpisah di laporan bulanan '
              'sehingga lonjakan sementara tidak mendistorsi saran harga jual.',
          AppColors.warning.withValues(alpha: 0.45),
        ),
      ExpenseClassification.abcLabor || ExpenseClassification.abcOverhead => (
          hasManualCosts
              ? 'Periksa biaya manual di ABC agar tidak dobel'
              : 'Otomatis tersinkron ke Biaya Sumber Daya ABC',
          hasManualCosts
              ? 'Periode ini masih memiliki biaya sumber daya manual. Pastikan pos yang '
                  'sama tidak dicatat dua kali (di Pengeluaran dan di input manual ABC).'
              : (categoryHasDefaultAllocation
                  ? 'Nominal langsung ditambahkan ke pool ABC periode ini beserta alokasi default 100% kategori.'
                  : 'Nominal langsung masuk pool ABC periode ini. Setelah simpan, pastikan alokasi 100% ke aktivitas sudah diatur.'),
          hasManualCosts
              ? AppColors.warning
              : AppColors.success.withValues(alpha: 0.4),
        ),
    };

    return Container(
      key: const Key('expense_anti_double_count_banner'),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: theme.textTheme.bodySmall?.copyWith(
              color: AppColors.ink,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 3),
          Text(body, style: theme.textTheme.bodySmall?.copyWith(fontSize: 11.5)),
        ],
      ),
    );
  }
}
