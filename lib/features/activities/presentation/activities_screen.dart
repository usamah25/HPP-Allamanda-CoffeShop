import 'package:allamanda_hpp/core/errors/app_failure.dart';
import 'package:allamanda_hpp/core/theme/app_colors.dart';
import 'package:allamanda_hpp/core/widgets/accent_title.dart';
import 'package:allamanda_hpp/core/widgets/app_buttons.dart';
import 'package:allamanda_hpp/core/widgets/state_views.dart';
import 'package:allamanda_hpp/core/widgets/status_badge.dart';
import 'package:allamanda_hpp/features/activities/data/activity_repository.dart';
import 'package:allamanda_hpp/features/activities/domain/activity_models.dart';
import 'package:allamanda_hpp/features/activities/presentation/activity_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Manage ABC activities and cost drivers (US-402).
///
/// Deletion of an activity that still has allocations, product usages, or
/// capacities is explicitly blocked (zero silent cascade).
class ActivitiesScreen extends ConsumerStatefulWidget {
  const ActivitiesScreen({super.key});

  @override
  ConsumerState<ActivitiesScreen> createState() => _ActivitiesScreenState();
}

class _ActivitiesScreenState extends ConsumerState<ActivitiesScreen> {
  bool _isMutating = false;
  AppFailure? _actionError;

  Future<void> _openFormDialog({Activity? existing}) async {
    final input = await showDialog<ActivityInput>(
      context: context,
      builder: (_) => _ActivityFormDialog(existing: existing),
    );
    if (input == null) return;

    setState(() {
      _isMutating = true;
      _actionError = null;
    });
    try {
      final controller = ref.read(activitiesProvider.notifier);
      if (existing == null) {
        await controller.create(input);
      } else {
        await controller.updateItem(existing.id, input);
      }
    } catch (error) {
      if (!mounted) return;
      setState(() => _actionError = AppErrorMapper.map(error));
    } finally {
      if (mounted) {
        setState(() => _isMutating = false);
      }
    }
  }

  Future<void> _handleDelete(Activity activity) async {
    setState(() {
      _isMutating = true;
      _actionError = null;
    });

    try {
      final deps = await ref
          .read(activitiesProvider.notifier)
          .getDependencies(activity.id);

      if (!mounted) return;

      if (deps.hasDependencies) {
        setState(() {
          _actionError =
              SupabaseActivityRepository.buildBlockedDeleteFailure(deps);
        });
        return;
      }

      setState(() => _isMutating = false);

      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          backgroundColor: AppColors.background,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.card),
          ),
          title: const Text('Hapus aktivitas?'),
          content: Text(
            'Aktivitas "${activity.name}" akan dihapus permanen karena belum '
            'terhubung dengan alokasi, pemakaian menu, maupun kapasitas.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Batal', style: TextStyle(color: AppColors.muted)),
            ),
            ElevatedButton(
              key: const Key('activity_delete_confirm_button'),
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('Hapus'),
            ),
          ],
        ),
      );
      if (confirmed != true) return;

      setState(() => _isMutating = true);
      await ref.read(activitiesProvider.notifier).deleteSafe(activity.id);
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
    final activitiesAsync = ref.watch(activitiesProvider);
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Aktivitas & Cost Driver'),
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(1),
          child: Divider(height: 1),
        ),
      ),
      body: RefreshIndicator(
        color: AppColors.accent,
        onRefresh: () => ref.read(activitiesProvider.notifier).reload(),
        child: ListView(
          padding: const EdgeInsets.all(AppSpacing.lg),
          children: [
            const AccentTitle(prefix: 'Daftar ', accentWord: 'Aktivitas'),
            const SizedBox(height: AppSpacing.xs),
            Text(
              'Aktivitas adalah pekerjaan atau proses produksi di kedai '
              '(mis. Persiapan bahan, Mesin kopi, Pembuatan minuman, Pengemasan).',
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: AppSpacing.md),
            PrimaryButton(
              key: const Key('activity_add_button'),
              label: 'Tambah Aktivitas',
              isLoading: _isMutating,
              onPressed: () => _openFormDialog(),
            ),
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
                  return AppEmptyView(
                    icon: Icons.tune_outlined,
                    title: 'Belum ada aktivitas',
                    description:
                        'Tambahkan aktivitas kerja beserta satuan pemicunya '
                        '(contoh: Mesin kopi dengan pemicu shot espresso).',
                    actionLabel: 'Tambah Aktivitas Pertama',
                    onAction: () => _openFormDialog(),
                  );
                }

                return Column(
                  children: [
                    for (final activity in activities) ...[
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      activity.name,
                                      style: theme.textTheme.titleMedium,
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      'Pemicu biaya: ${activity.driverName}',
                                      style: theme.textTheme.bodySmall,
                                    ),
                                    const SizedBox(height: 8),
                                    StatusBadge(
                                      label: activity.costClass.label,
                                      foregroundColor:
                                          activity.costClass == CostClass.labor
                                              ? AppColors.accent
                                              : AppColors.ink,
                                      backgroundColor:
                                          activity.costClass == CostClass.labor
                                              ? AppColors.warningSurface
                                              : AppColors.surface,
                                      borderColor:
                                          activity.costClass == CostClass.labor
                                              ? AppColors.accent
                                                  .withValues(alpha: 0.4)
                                              : AppColors.line,
                                    ),
                                  ],
                                ),
                              ),
                              IconButton(
                                key: Key('activity_edit_${activity.id}'),
                                tooltip: 'Ubah aktivitas',
                                constraints: const BoxConstraints(
                                  minWidth: 44,
                                  minHeight: 44,
                                ),
                                onPressed: _isMutating
                                    ? null
                                    : () => _openFormDialog(existing: activity),
                                icon: const Icon(Icons.edit_outlined, size: 20),
                              ),
                              IconButton(
                                key: Key('activity_delete_${activity.id}'),
                                tooltip: 'Hapus aktivitas',
                                constraints: const BoxConstraints(
                                  minWidth: 44,
                                  minHeight: 44,
                                ),
                                onPressed: _isMutating
                                    ? null
                                    : () => _handleDelete(activity),
                                icon: const Icon(
                                  Icons.delete_outline,
                                  size: 20,
                                  color: AppColors.danger,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                    ],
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

class _ActivityFormDialog extends StatefulWidget {
  const _ActivityFormDialog({this.existing});

  final Activity? existing;

  @override
  State<_ActivityFormDialog> createState() => _ActivityFormDialogState();
}

class _ActivityFormDialogState extends State<_ActivityFormDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late final TextEditingController _driverController;
  late CostClass _costClass;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.existing?.name ?? '');
    _driverController =
        TextEditingController(text: widget.existing?.driverName ?? '');
    _costClass = widget.existing?.costClass ?? CostClass.labor;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _driverController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AlertDialog(
      backgroundColor: AppColors.background,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.card),
      ),
      title: Text(
        widget.existing == null ? 'Tambah Aktivitas' : 'Ubah Aktivitas',
      ),
      content: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextFormField(
                key: const Key('activity_name_field'),
                controller: _nameController,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'Nama aktivitas',
                  hintText: 'Mis. Mesin kopi, Pembuatan minuman',
                ),
                validator: (value) {
                  if ((value?.trim() ?? '').isEmpty) {
                    return 'Nama aktivitas wajib diisi';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 12),
              Text('Kelompok biaya', style: theme.textTheme.bodySmall),
              const SizedBox(height: 6),
              DropdownButtonFormField<CostClass>(
                key: const Key('activity_class_dropdown'),
                initialValue: _costClass,
                items: const [
                  DropdownMenuItem(
                    value: CostClass.labor,
                    child: Text('Tenaga Kerja (labor)'),
                  ),
                  DropdownMenuItem(
                    value: CostClass.overhead,
                    child: Text('Overhead (mesin/listrik/sewa)'),
                  ),
                ],
                onChanged: (value) {
                  if (value != null) setState(() => _costClass = value);
                },
              ),
              const SizedBox(height: 12),
              TextFormField(
                key: const Key('activity_driver_field'),
                controller: _driverController,
                decoration: const InputDecoration(
                  labelText: 'Satuan pemicu biaya (cost driver)',
                  hintText: 'Mis. menit barista, shot espresso, unit kemasan',
                ),
                validator: (value) {
                  if ((value?.trim() ?? '').isEmpty) {
                    return 'Satuan pemicu biaya wajib diisi';
                  }
                  return null;
                },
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
          key: const Key('activity_save_button'),
          onPressed: () {
            if (!(_formKey.currentState?.validate() ?? false)) return;
            Navigator.of(context).pop(
              ActivityInput(
                name: _nameController.text,
                costClass: _costClass,
                driverName: _driverController.text,
              ),
            );
          },
          child: const Text('Simpan'),
        ),
      ],
    );
  }
}
