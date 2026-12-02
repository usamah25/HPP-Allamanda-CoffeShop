import 'package:allamanda_hpp/core/errors/app_failure.dart';
import 'package:allamanda_hpp/core/formatters/currency_formatter.dart';
import 'package:allamanda_hpp/core/formatters/indonesian_number_parser.dart';
import 'package:allamanda_hpp/core/theme/app_colors.dart';
import 'package:allamanda_hpp/core/widgets/accent_title.dart';
import 'package:allamanda_hpp/core/widgets/app_buttons.dart';
import 'package:allamanda_hpp/core/widgets/bracket_card.dart';
import 'package:allamanda_hpp/core/widgets/editorial_primitives.dart';
import 'package:allamanda_hpp/core/widgets/source_note_field.dart';
import 'package:allamanda_hpp/core/widgets/state_views.dart';
import 'package:allamanda_hpp/core/widgets/status_badge.dart';
import 'package:allamanda_hpp/features/abc_inputs/domain/abc_input_models.dart';
import 'package:allamanda_hpp/features/abc_inputs/presentation/abc_input_providers.dart';
import 'package:allamanda_hpp/features/activities/domain/activity_models.dart';
import 'package:allamanda_hpp/features/activities/presentation/activity_providers.dart';
import 'package:allamanda_hpp/features/products/domain/product_models.dart';
import 'package:allamanda_hpp/features/products/presentation/product_providers.dart';
import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Driver consumption per batch for each active menu (US-404b).
class ProductActivityUsageScreen extends ConsumerStatefulWidget {
  const ProductActivityUsageScreen({super.key});

  @override
  ConsumerState<ProductActivityUsageScreen> createState() =>
      _ProductActivityUsageScreenState();
}

class _ProductActivityUsageScreenState
    extends ConsumerState<ProductActivityUsageScreen> {
  String? _selectedProductId;
  bool _isMutating = false;
  AppFailure? _actionError;

  Future<void> _openEditDialog({
    required Product product,
    required Activity activity,
    ProductActivityUsageEntry? existing,
  }) async {
    final input = await showDialog<ProductActivityUsageInput>(
      context: context,
      builder: (_) => _UsageEditDialog(
        product: product,
        activity: activity,
        existing: existing,
      ),
    );
    if (input == null) return;

    setState(() {
      _isMutating = true;
      _actionError = null;
    });
    try {
      await ref.read(productUsageActionsProvider).upsert(input);
    } catch (error) {
      if (!mounted) return;
      setState(() => _actionError = AppErrorMapper.map(error));
    } finally {
      if (mounted) {
        setState(() => _isMutating = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final productsAsync = ref.watch(productsProvider);
    final activitiesAsync = ref.watch(activitiesProvider);
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        leading: const EditorialBackButton(),
        title: const Text('Pemakaian Aktivitas per Menu'),
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(1),
          child: Divider(height: 1),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        children: [
          const AccentTitle(prefix: 'Pemakaian ', accentWord: 'Aktivitas'),
          const SizedBox(height: AppSpacing.xs),
          Text(
            'Tentukan berapa banyak satuan driver yang dipakai setiap 1 batch menu. '
            'Isi 0 jika menu tidak menggunakan aktivitas tersebut (mis. non-kopi tidak memakai mesin espresso).',
            style: theme.textTheme.bodySmall,
          ),
          if (_actionError != null) ...[
            const SizedBox(height: AppSpacing.md),
            InlineErrorBanner(
              message: _actionError!.message,
              actionHint: _actionError!.actionHint,
            ),
          ],
          const SizedBox(height: AppSpacing.md),
          productsAsync.when(
            loading: () => const AppLoadingView(message: 'Memuat daftar menu...'),
            error: (error, _) {
              final failure = AppErrorMapper.map(error);
              return AppErrorView(
                message: failure.message,
                actionHint: failure.actionHint,
                onRetry: () => ref.read(productsProvider.notifier).reload(),
              );
            },
            data: (products) {
              final activeProducts =
                  products.where((p) => p.isActive).toList(growable: false);
              if (activeProducts.isEmpty) {
                return const AppEmptyView(
                  icon: Icons.coffee_outlined,
                  title: 'Belum ada menu aktif',
                  description:
                      'Tambahkan menu aktif terlebih dahulu di tab Resep sebelum '
                      'mengisi pemakaian aktivitas.',
                );
              }

              final currentProduct = activeProducts.firstWhere(
                (p) => p.id == _selectedProductId,
                orElse: () => activeProducts.first,
              );

              return activitiesAsync.when(
                loading: () =>
                    const AppLoadingView(message: 'Memuat daftar aktivitas...'),
                error: (error, _) {
                  final failure = AppErrorMapper.map(error);
                  return AppErrorView(
                    message: failure.message,
                    actionHint: failure.actionHint,
                    onRetry: () =>
                        ref.read(activitiesProvider.notifier).reload(),
                  );
                },
                data: (activities) {
                  if (activities.isEmpty) {
                    return const AppEmptyView(
                      icon: Icons.tune_outlined,
                      title: 'Belum ada aktivitas',
                      description:
                          'Buat aktivitas dan cost driver terlebih dahulu sebelum '
                          'mengisi pemakaian per menu.',
                    );
                  }

                  final usagesAsync =
                      ref.watch(productUsagesProvider(currentProduct.id));

                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Pilih menu aktif', style: theme.textTheme.titleMedium),
                      const SizedBox(height: AppSpacing.xs),
                      DropdownButtonFormField<String>(
                        key: const Key('usage_product_selector'),
                        initialValue: currentProduct.id,
                        items: [
                          for (final product in activeProducts)
                            DropdownMenuItem(
                              value: product.id,
                              child: Text(product.name),
                            ),
                        ],
                        onChanged: (value) {
                          if (value != null) {
                            setState(() {
                              _selectedProductId = value;
                              _actionError = null;
                            });
                          }
                        },
                      ),
                      const SizedBox(height: AppSpacing.md),
                      BracketCard(
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    currentProduct.name,
                                    style: theme.textTheme.titleLarge,
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    'Hasil per batch: ${currentProduct.yieldDisplay}',
                                    style: theme.textTheme.bodySmall,
                                  ),
                                ],
                              ),
                            ),
                            StatusBadge.inactive(label: 'Per batch'),
                          ],
                        ),
                      ),
                      const SizedBox(height: AppSpacing.md),
                      usagesAsync.when(
                        loading: () => const AppLoadingView(
                          message: 'Memuat pemakaian aktivitas menu...',
                        ),
                        error: (error, _) {
                          final failure = AppErrorMapper.map(error);
                          return AppErrorView(
                            message: failure.message,
                            actionHint: failure.actionHint,
                            onRetry: () => ref.invalidate(
                              productUsagesProvider(currentProduct.id),
                            ),
                          );
                        },
                        data: (usages) {
                          return Column(
                            children: [
                              for (final activity in activities) ...[
                                _UsageRowCard(
                                  product: currentProduct,
                                  activity: activity,
                                  entry: usages[activity.id],
                                  isMutating: _isMutating,
                                  onEdit: () => _openEditDialog(
                                    product: currentProduct,
                                    activity: activity,
                                    existing: usages[activity.id],
                                  ),
                                ),
                                const SizedBox(height: 10),
                              ],
                            ],
                          );
                        },
                      ),
                    ],
                  );
                },
              );
            },
          ),
        ],
      ),
    );
  }
}

class _UsageRowCard extends StatelessWidget {
  const _UsageRowCard({
    required this.product,
    required this.activity,
    required this.entry,
    required this.isMutating,
    required this.onEdit,
  });

  final Product product;
  final Activity activity;
  final ProductActivityUsageEntry? entry;
  final bool isMutating;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final currentEntry = entry;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(activity.name, style: theme.textTheme.titleMedium),
                      const SizedBox(height: 2),
                      Text(
                        '${activity.driverName} per ${product.yieldDisplay}',
                        style: theme.textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                if (currentEntry != null)
                  Text(
                    CurrencyFormatter.formatDecimal(
                      currentEntry.driverQtyPerBatch,
                      maxFractionDigits: 4,
                    ),
                    style: theme.textTheme.titleLarge?.copyWith(
                      color: AppColors.accent,
                    ),
                  )
                else
                  StatusBadge(
                    label: 'Belum diisi',
                    foregroundColor: AppColors.warning,
                    backgroundColor: AppColors.warningSurface,
                    borderColor: AppColors.warning.withValues(alpha: 0.35),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                StatusBadge.inactive(label: activity.costClass.label),
                if (currentEntry != null)
                  currentEntry.isEstimate
                      ? StatusBadge.estimate()
                      : StatusBadge.actual(),
              ],
            ),
            if (currentEntry?.sourceNote != null &&
                currentEntry!.sourceNote!.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                'Sumber: ${currentEntry.sourceNote!}',
                style: theme.textTheme.bodySmall,
              ),
            ],
            const SizedBox(height: 10),
            SecondaryButton(
              key: Key('usage_edit_${activity.id}'),
              label: currentEntry == null ? 'Isi Pemakaian' : 'Ubah Pemakaian',
              onPressed: isMutating ? null : onEdit,
            ),
          ],
        ),
      ),
    );
  }
}

class _UsageEditDialog extends StatefulWidget {
  const _UsageEditDialog({
    required this.product,
    required this.activity,
    this.existing,
  });

  final Product product;
  final Activity activity;
  final ProductActivityUsageEntry? existing;

  @override
  State<_UsageEditDialog> createState() => _UsageEditDialogState();
}

class _UsageEditDialogState extends State<_UsageEditDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _qtyController;
  late final TextEditingController _noteController;
  late bool _isEstimate;

  @override
  void initState() {
    super.initState();
    _qtyController = TextEditingController(
      text: widget.existing == null
          ? ''
          : CurrencyFormatter.formatDecimal(
              widget.existing!.driverQtyPerBatch,
              maxFractionDigits: 4,
            ),
    );
    _noteController =
        TextEditingController(text: widget.existing?.sourceNote ?? '');
    _isEstimate = widget.existing?.isEstimate ?? true;
  }

  @override
  void dispose() {
    _qtyController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: AppColors.background,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.card),
      ),
      title: Text('${widget.activity.name} — ${widget.product.name}'),
      content: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextFormField(
                key: const Key('usage_qty_field'),
                controller: _qtyController,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(
                  labelText: 'Pemakaian per ${widget.product.yieldDisplay}',
                  suffixText: widget.activity.driverName,
                  hintText: 'Mis. 0, 1, atau 2,5',
                ),
                validator: (value) {
                  final parsed = IndonesianNumberParser.tryParse(value ?? '');
                  if (parsed == null || parsed < Decimal.zero) {
                    return 'Masukkan angka 0 atau lebih';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 14),
              SourceNoteSection(
                isEstimate: _isEstimate,
                onEstimateChanged: (v) => setState(() => _isEstimate = v),
                controller: _noteController,
                estimateKey: const Key('usage_status_estimate'),
                actualKey: const Key('usage_status_actual'),
                fieldKey: const Key('usage_source_note_field'),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Batal', style: TextStyle(color: AppColors.muted)),
        ),
        ElevatedButton(
          key: const Key('usage_save_button'),
          onPressed: () {
            if (!(_formKey.currentState?.validate() ?? false)) return;
            final qty = IndonesianNumberParser.tryParse(_qtyController.text)!;
            Navigator.of(context).pop(
              ProductActivityUsageInput(
                productId: widget.product.id,
                activityId: widget.activity.id,
                driverQtyPerBatch: qty,
                isEstimate: _isEstimate,
                sourceNote: _noteController.text,
              ),
            );
          },
          child: const Text('Simpan'),
        ),
      ],
    );
  }
}
