import 'package:allamanda_hpp/core/errors/app_failure.dart';
import 'package:allamanda_hpp/core/formatters/currency_formatter.dart';
import 'package:allamanda_hpp/core/formatters/indonesian_number_parser.dart';
import 'package:allamanda_hpp/core/period/period_provider.dart';
import 'package:allamanda_hpp/core/theme/app_colors.dart';
import 'package:allamanda_hpp/core/widgets/accent_title.dart';
import 'package:allamanda_hpp/core/widgets/app_buttons.dart';
import 'package:allamanda_hpp/core/widgets/editorial_primitives.dart';
import 'package:allamanda_hpp/core/widgets/source_note_field.dart';
import 'package:allamanda_hpp/core/widgets/state_views.dart';
import 'package:allamanda_hpp/features/costs/domain/cost_models.dart';
import 'package:allamanda_hpp/features/costs/presentation/cost_providers.dart';
import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

/// Add / edit monthly resource cost screen with mandatory D-19 source note (US-403).
class ResourceCostFormScreen extends ConsumerStatefulWidget {
  const ResourceCostFormScreen({
    super.key,
    this.costId,
  });

  final String? costId;

  bool get isEditing => costId != null;

  @override
  ConsumerState<ResourceCostFormScreen> createState() =>
      _ResourceCostFormScreenState();
}

class _ResourceCostFormScreenState
    extends ConsumerState<ResourceCostFormScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _amountController = TextEditingController();
  final _sourceNoteController = TextEditingController();

  bool _isEstimate = true;
  bool _initialized = false;
  bool _isSubmitting = false;
  AppFailure? _failure;

  @override
  void dispose() {
    _nameController.dispose();
    _amountController.dispose();
    _sourceNoteController.dispose();
    super.dispose();
  }

  void _populate(ResourceCost existing) {
    if (_initialized) return;
    _initialized = true;
    _nameController.text = existing.name;
    _amountController.text = CurrencyFormatter.formatDecimal(
      existing.amount,
      maxFractionDigits: 2,
    );
    _isEstimate = existing.isEstimate;
    _sourceNoteController.text = existing.sourceNote ?? '';
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    FocusScope.of(context).unfocus();

    final amount = IndonesianNumberParser.tryParse(_amountController.text);
    if (amount == null || amount < Decimal.zero) {
      setState(() {
        _failure = const ValidationFailure(
          message: 'Nominal biaya harus nol atau lebih.',
        );
      });
      return;
    }

    setState(() {
      _isSubmitting = true;
      _failure = null;
    });

    final input = ResourceCostInput(
      name: _nameController.text,
      amount: amount,
      isEstimate: _isEstimate,
      sourceNote: _sourceNoteController.text,
    );

    try {
      final controller = ref.read(resourceCostsProvider.notifier);
      if (widget.isEditing) {
        await controller.updateItem(widget.costId!, input);
      } else {
        await controller.create(input);
      }
      if (!mounted) return;
      context.pop();
    } catch (error) {
      if (!mounted) return;
      setState(() => _failure = AppErrorMapper.map(error));
    } finally {
      if (mounted) {
        setState(() => _isSubmitting = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.isEditing) {
      final detailAsync = ref.watch(resourceCostDetailProvider(widget.costId!));
      return detailAsync.when(
        loading: () => Scaffold(
          appBar: AppBar(title: const Text('Ubah Biaya')),
          body: const AppLoadingView(message: 'Memuat data biaya...'),
        ),
        error: (error, _) {
          final failure = AppErrorMapper.map(error);
          return Scaffold(
            appBar: AppBar(title: const Text('Ubah Biaya')),
            body: AppErrorView(
              message: failure.message,
              actionHint: failure.actionHint,
              onRetry: () =>
                  ref.invalidate(resourceCostDetailProvider(widget.costId!)),
            ),
          );
        },
        data: (existing) {
          _populate(existing);
          return _buildForm(context, existing.period);
        },
      );
    }

    final period = ref.watch(selectedPeriodProvider);
    return _buildForm(context, period);
  }

  Widget _buildForm(BuildContext context, DateTime period) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        leading: const EditorialBackButton(),
        title: Text(widget.isEditing ? 'Ubah Biaya' : 'Tambah Biaya'),
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(1),
          child: Divider(height: 1),
        ),
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(AppSpacing.lg),
          children: [
            AccentTitle(
              prefix: widget.isEditing ? 'Perbarui ' : 'Biaya ',
              accentWord: formatPeriodIndonesian(period),
            ),
            const SizedBox(height: AppSpacing.lg),
            Text('Nama biaya sumber daya', style: theme.textTheme.titleMedium),
            const SizedBox(height: AppSpacing.xs),
            TextFormField(
              key: const Key('cost_name_field'),
              controller: _nameController,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                hintText: 'Mis. Gaji barista, Listrik, Sewa & kebersihan',
              ),
              validator: (value) {
                if ((value?.trim() ?? '').isEmpty) {
                  return 'Nama biaya sumber daya wajib diisi';
                }
                return null;
              },
            ),
            const SizedBox(height: AppSpacing.md),
            Text('Nominal bulanan (Rp)', style: theme.textTheme.titleMedium),
            const SizedBox(height: AppSpacing.xs),
            TextFormField(
              key: const Key('cost_amount_field'),
              controller: _amountController,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(
                prefixText: 'Rp ',
                hintText: 'Mis. 1.500.000',
              ),
              validator: (value) {
                final parsed = IndonesianNumberParser.tryParse(value ?? '');
                if (parsed == null || parsed < Decimal.zero) {
                  return 'Masukkan nominal 0 atau lebih';
                }
                return null;
              },
            ),
            const SizedBox(height: AppSpacing.lg),
            SourceNoteSection(
              isEstimate: _isEstimate,
              onEstimateChanged: (v) {
                if (!_isSubmitting) setState(() => _isEstimate = v);
              },
              controller: _sourceNoteController,
              estimateKey: const Key('cost_status_estimate'),
              actualKey: const Key('cost_status_actual'),
              fieldKey: const Key('cost_source_note_field'),
            ),
            if (_failure != null) ...[
              const SizedBox(height: AppSpacing.md),
              InlineErrorBanner(
                message: _failure!.message,
                actionHint: _failure!.actionHint,
              ),
            ],
            const SizedBox(height: AppSpacing.lg),
            PrimaryButton(
              key: const Key('cost_submit_button'),
              label: widget.isEditing ? 'Simpan Perubahan' : 'Simpan Biaya',
              isLoading: _isSubmitting,
              onPressed: _submit,
            ),
          ],
        ),
      ),
    );
  }
}
