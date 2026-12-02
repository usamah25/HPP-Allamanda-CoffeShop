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
import 'package:allamanda_hpp/features/activities/domain/activity_models.dart';
import 'package:allamanda_hpp/features/activities/presentation/activity_providers.dart';
import 'package:allamanda_hpp/features/auth/domain/auth_models.dart';
import 'package:allamanda_hpp/features/auth/presentation/auth_providers.dart';
import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Monthly driver capacity per activity (US-404a).
class ActivityCapacityScreen extends ConsumerStatefulWidget {
  const ActivityCapacityScreen({super.key});

  @override
  ConsumerState<ActivityCapacityScreen> createState() =>
      _ActivityCapacityScreenState();
}

class _ActivityCapacityScreenState
    extends ConsumerState<ActivityCapacityScreen> {
  bool _isMutating = false;
  AppFailure? _actionError;

  Future<void> _openEditDialog({
    required Activity activity,
    ActivityCapacityEntry? existing,
  }) async {
    final input = await showDialog<ActivityCapacityInput>(
      context: context,
      builder: (_) => _CapacityEditDialog(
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
      await ref.read(activityCapacitiesProvider.notifier).upsert(input);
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
    final activitiesAsync = ref.watch(activitiesProvider);
    final capacitiesAsync = ref.watch(activityCapacitiesProvider);
    final theme = Theme.of(context);
    final isCapacityMode =
        (workspace?.capacityMode ?? CapacityMode.capacity) ==
            CapacityMode.capacity;

    return Scaffold(
      appBar: AppBar(
        leading: const EditorialBackButton(),
        title: const Text('Kapasitas Driver Bulanan'),
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(1),
          child: Divider(height: 1),
        ),
      ),
      body: RefreshIndicator(
        color: AppColors.accent,
        onRefresh: () async {
          await Future.wait([
            ref.read(activitiesProvider.notifier).reload(),
            ref.read(activityCapacitiesProvider.notifier).reload(),
          ]);
        },
        child: ListView(
          padding: const EdgeInsets.all(AppSpacing.lg),
          children: [
            const AccentTitle(prefix: 'Kapasitas ', accentWord: 'Aktivitas'),
            const SizedBox(height: AppSpacing.xs),
            Text(
              isCapacityMode
                  ? 'Wajib diisi pada mode Kapasitas Normal: tentukan kapasitas wajar '
                      'tiap aktivitas dalam satu bulan (> 0).'
                  : 'Opsional pada mode Serap Semua Biaya, namun berguna untuk memantau '
                      'utilisasi kapasitas bulanan.',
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
            activitiesAsync.when(
              loading: () =>
                  const AppLoadingView(message: 'Memuat daftar aktivitas...'),
              error: (error, _) {
                final failure = AppErrorMapper.map(error);
                return AppErrorView(
                  message: failure.message,
                  actionHint: failure.actionHint,
                  onRetry: () => ref.read(activitiesProvider.notifier).reload(),
                );
              },
              data: (activities) {
                if (activities.isEmpty) {
                  return const AppEmptyView(
                    icon: Icons.speed_outlined,
                    title: 'Belum ada aktivitas',
                    description:
                        'Tambahkan aktivitas dan satuan pemicu biaya terlebih dahulu '
                        'sebelum mengisi kapasitas bulanan.',
                  );
                }

                return capacitiesAsync.when(
                  loading: () => const AppLoadingView(
                    message: 'Memuat kapasitas periode ini...',
                  ),
                  error: (error, _) {
                    final failure = AppErrorMapper.map(error);
                    return AppErrorView(
                      message: failure.message,
                      actionHint: failure.actionHint,
                      onRetry: () => ref
                          .read(activityCapacitiesProvider.notifier)
                          .reload(),
                    );
                  },
                  data: (capacities) {
                    return Column(
                      children: [
                        for (final activity in activities) ...[
                          _CapacityRowCard(
                            activity: activity,
                            entry: capacities[activity.id],
                            isMutating: _isMutating,
                            onEdit: () => _openEditDialog(
                              activity: activity,
                              existing: capacities[activity.id],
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
      ),
    );
  }
}

class _CapacityRowCard extends StatelessWidget {
  const _CapacityRowCard({
    required this.activity,
    required this.entry,
    required this.isMutating,
    required this.onEdit,
  });

  final Activity activity;
  final ActivityCapacityEntry? entry;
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
                        'Satuan: ${activity.driverName} / bulan',
                        style: theme.textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                if (currentEntry != null)
                  Text(
                    CurrencyFormatter.formatDecimal(
                      currentEntry.capacityQty,
                      maxFractionDigits: 4,
                    ),
                    style: theme.textTheme.titleLarge?.copyWith(
                      color: AppColors.accent,
                    ),
                  )
                else
                  StatusBadge(
                    label: 'Belum diisi',
                    foregroundColor: AppColors.danger,
                    backgroundColor: AppColors.dangerSurface,
                    borderColor: AppColors.danger.withValues(alpha: 0.35),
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
              key: Key('capacity_edit_${activity.id}'),
              label: currentEntry == null ? 'Isi Kapasitas' : 'Ubah Kapasitas',
              onPressed: isMutating ? null : onEdit,
            ),
          ],
        ),
      ),
    );
  }
}

class _CapacityEditDialog extends StatefulWidget {
  const _CapacityEditDialog({
    required this.activity,
    this.existing,
  });

  final Activity activity;
  final ActivityCapacityEntry? existing;

  @override
  State<_CapacityEditDialog> createState() => _CapacityEditDialogState();
}

class _CapacityEditDialogState extends State<_CapacityEditDialog> {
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
              widget.existing!.capacityQty,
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
      title: Text('Kapasitas: ${widget.activity.name}'),
      content: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextFormField(
                key: const Key('capacity_qty_field'),
                controller: _qtyController,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(
                  labelText: 'Kapasitas per bulan',
                  suffixText: widget.activity.driverName,
                  hintText: 'Mis. 4.000',
                ),
                validator: (value) {
                  final parsed = IndonesianNumberParser.tryParse(value ?? '');
                  if (parsed == null || parsed <= Decimal.zero) {
                    return 'Kapasitas harus lebih dari 0';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 14),
              SourceNoteSection(
                isEstimate: _isEstimate,
                onEstimateChanged: (v) => setState(() => _isEstimate = v),
                controller: _noteController,
                estimateKey: const Key('capacity_status_estimate'),
                actualKey: const Key('capacity_status_actual'),
                fieldKey: const Key('capacity_source_note_field'),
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
          key: const Key('capacity_save_button'),
          onPressed: () {
            if (!(_formKey.currentState?.validate() ?? false)) return;
            final qty = IndonesianNumberParser.tryParse(_qtyController.text)!;
            Navigator.of(context).pop(
              ActivityCapacityInput(
                activityId: widget.activity.id,
                capacityQty: qty,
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
