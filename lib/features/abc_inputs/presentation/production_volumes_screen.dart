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
import 'package:allamanda_hpp/core/widgets/status_badge.dart';
import 'package:allamanda_hpp/features/abc_inputs/domain/abc_input_models.dart';
import 'package:allamanda_hpp/features/abc_inputs/presentation/abc_input_providers.dart';
import 'package:allamanda_hpp/features/auth/domain/auth_models.dart';
import 'package:allamanda_hpp/features/auth/presentation/auth_providers.dart';
import 'package:allamanda_hpp/features/products/domain/product_models.dart';
import 'package:allamanda_hpp/features/products/presentation/product_providers.dart';
import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Monthly production volumes per active menu (US-405).
class ProductionVolumesScreen extends ConsumerStatefulWidget {
  const ProductionVolumesScreen({super.key, this.embedded = false});

  final bool embedded;

  @override
  ConsumerState<ProductionVolumesScreen> createState() =>
      _ProductionVolumesScreenState();
}

class _ProductionVolumesScreenState
    extends ConsumerState<ProductionVolumesScreen> {
  bool _isMutating = false;
  AppFailure? _actionError;

  Future<void> _openEditDialog({
    required Product product,
    ProductionVolumeEntry? existing,
  }) async {
    final input = await showDialog<ProductionVolumeInput>(
      context: context,
      builder: (_) => _VolumeEditDialog(
        product: product,
        existing: existing,
      ),
    );
    if (input == null) return;

    setState(() {
      _isMutating = true;
      _actionError = null;
    });
    try {
      await ref.read(productionVolumesProvider.notifier).upsert(input);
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
    final workspace = ref.watch(activeWorkspaceProvider);
    final productsAsync = ref.watch(productsProvider);
    final volumesAsync = ref.watch(productionVolumesProvider);
    final theme = Theme.of(context);
    final isAbsorbAll =
        (workspace?.capacityMode ?? CapacityMode.capacity) ==
            CapacityMode.absorbAll;

    final body = RefreshIndicator(
      color: AppColors.accent,
      onRefresh: () async {
        await Future.wait([
          ref.read(productsProvider.notifier).reload(),
          ref.read(productionVolumesProvider.notifier).reload(),
        ]);
      },
      child: ListView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        children: [
          const AccentTitle(prefix: 'Produksi ', accentWord: 'Bulanan'),
          const SizedBox(height: AppSpacing.xs),
          Text(
            isAbsorbAll
                ? 'Masukkan jumlah gelas/porsi yang diproduksi bulan ini untuk '
                    'membagi biaya operasional ke setiap menu.'
                : 'Masukkan jumlah gelas/porsi yang diproduksi bulan ini untuk '
                    'membantu perhitungan biaya operasional per produk.',
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: AppSpacing.md),
          const PeriodSelectorBar(),
            if (_actionError != null) ...[
              const SizedBox(height: AppSpacing.md),
              InlineErrorBanner(
                message: _actionError!.message,
                actionHint: _actionError!.actionHint,
              ),
            ],
            const SizedBox(height: AppSpacing.lg),
            productsAsync.when(
              loading: () =>
                  const AppLoadingView(message: 'Memuat daftar menu...'),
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
                    icon: Icons.bar_chart_outlined,
                    title: 'Belum ada menu aktif',
                    description:
                        'Tambahkan menu aktif terlebih dahulu di tab Resep sebelum '
                        'mengisi volume produksi bulanan.',
                  );
                }

                return volumesAsync.when(
                  loading: () => const AppLoadingView(
                    message: 'Memuat volume produksi periode ini...',
                  ),
                  error: (error, _) {
                    final failure = AppErrorMapper.map(error);
                    return AppErrorView(
                      message: failure.message,
                      actionHint: failure.actionHint,
                      onRetry: () => ref
                          .read(productionVolumesProvider.notifier)
                          .reload(),
                    );
                  },
                  data: (volumes) {
                    return Column(
                      children: [
                        for (final product in activeProducts) ...[
                          _VolumeRowCard(
                            product: product,
                            entry: volumes[product.id],
                            isMutating: _isMutating,
                            onEdit: () => _openEditDialog(
                              product: product,
                              existing: volumes[product.id],
                            ),
                          ),
                          const SizedBox(height: 10),
                        ],
                      ],
                    );
                  },
                );
              },
            ),
          ],
        ),
      );

    if (widget.embedded) {
      return body;
    }

    return Scaffold(
      appBar: AppBar(
        leading: const EditorialBackButton(),
        title: const Text('Produksi Bulanan'),
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(1),
          child: Divider(height: 1),
        ),
      ),
      body: body,
    );
  }
}

class _VolumeRowCard extends StatelessWidget {
  const _VolumeRowCard({
    required this.product,
    required this.entry,
    required this.isMutating,
    required this.onEdit,
  });

  final Product product;
  final ProductionVolumeEntry? entry;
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
                      Text(product.name, style: theme.textTheme.titleMedium),
                      const SizedBox(height: 2),
                      Text(
                        'Satuan: ${product.yieldLabel} / bulan',
                        style: theme.textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                if (currentEntry != null)
                  Text(
                    CurrencyFormatter.formatDecimal(
                      currentEntry.unitsProduced,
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
                if (product.category != null && product.category!.isNotEmpty)
                  StatusBadge.inactive(label: product.category!),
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
              key: Key('volume_edit_${product.id}'),
              label: currentEntry == null ? 'Isi Volume' : 'Ubah Volume',
              onPressed: isMutating ? null : onEdit,
            ),
          ],
        ),
      ),
    );
  }
}

class _VolumeEditDialog extends StatefulWidget {
  const _VolumeEditDialog({
    required this.product,
    this.existing,
  });

  final Product product;
  final ProductionVolumeEntry? existing;

  @override
  State<_VolumeEditDialog> createState() => _VolumeEditDialogState();
}

class _VolumeEditDialogState extends State<_VolumeEditDialog> {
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
              widget.existing!.unitsProduced,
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
      title: Text('Volume: ${widget.product.name}'),
      content: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextFormField(
                key: const Key('volume_qty_field'),
                controller: _qtyController,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(
                  labelText: 'Jumlah diproduksi per bulan',
                  suffixText: widget.product.yieldLabel,
                  hintText: 'Mis. 1.200',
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
                estimateKey: const Key('volume_status_estimate'),
                actualKey: const Key('volume_status_actual'),
                fieldKey: const Key('volume_source_note_field'),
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
          key: const Key('volume_save_button'),
          onPressed: () {
            if (!(_formKey.currentState?.validate() ?? false)) return;
            final qty = IndonesianNumberParser.tryParse(_qtyController.text)!;
            Navigator.of(context).pop(
              ProductionVolumeInput(
                productId: widget.product.id,
                unitsProduced: qty,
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
