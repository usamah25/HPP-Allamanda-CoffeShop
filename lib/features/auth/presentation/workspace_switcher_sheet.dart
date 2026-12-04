import 'package:allamanda_hpp/core/errors/app_failure.dart';
import 'package:allamanda_hpp/core/period/period_provider.dart';
import 'package:allamanda_hpp/core/theme/app_colors.dart';
import 'package:allamanda_hpp/core/widgets/app_buttons.dart';
import 'package:allamanda_hpp/core/widgets/editorial_primitives.dart';
import 'package:allamanda_hpp/core/widgets/state_views.dart';
import 'package:allamanda_hpp/core/widgets/status_badge.dart';
import 'package:allamanda_hpp/features/auth/domain/auth_models.dart';
import 'package:allamanda_hpp/features/auth/presentation/auth_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Opens the Workspace Switcher bottom sheet for switching between production
/// and isolated demo workspaces (`is_demo = true`), seeding Oct–Nov 2026 demo data,
/// and owner-only safe deletion of demo workspaces.
Future<void> showWorkspaceSwitcherSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.background,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(14)),
    ),
    builder: (_) => const WorkspaceSwitcherSheet(),
  );
}

class WorkspaceSwitcherSheet extends ConsumerStatefulWidget {
  const WorkspaceSwitcherSheet({super.key});

  @override
  ConsumerState<WorkspaceSwitcherSheet> createState() =>
      _WorkspaceSwitcherSheetState();
}

class _WorkspaceSwitcherSheetState
    extends ConsumerState<WorkspaceSwitcherSheet> {
  bool _isBusy = false;
  AppFailure? _error;

  Future<void> _createBlankWorkspace() async {
    final ctrl = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppColors.background,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.card),
        ),
        title: const Text('Workspace Baru'),
        content: TextField(
          key: const Key('ws_new_name_field'),
          controller: ctrl,
          decoration: const InputDecoration(
            labelText: 'Nama usaha / cabang',
            hintText: 'Mis. Allamanda Kopi Bintaro',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Batal', style: TextStyle(color: AppColors.muted)),
          ),
          ElevatedButton(
            key: const Key('ws_new_save_button'),
            onPressed: () => Navigator.of(dialogContext).pop(ctrl.text.trim()),
            child: const Text('Buat'),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (name == null || name.isEmpty) return;

    setState(() {
      _isBusy = true;
      _error = null;
    });
    try {
      await ref.read(myWorkspacesProvider.notifier).createWorkspace(name: name);
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      if (mounted) setState(() => _error = AppErrorMapper.map(e));
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _createDemoOctNov2026() async {
    setState(() {
      _isBusy = true;
      _error = null;
    });
    try {
      await ref
          .read(myWorkspacesProvider.notifier)
          .createDemoWorkspaceOctNov2026();
      // Jump straight to November 2026 so client immediately sees Oct-vs-Nov data.
      ref
          .read(selectedPeriodProvider.notifier)
          .setPeriod(DateTime(2026, 11, 1));
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      if (mounted) setState(() => _error = AppErrorMapper.map(e));
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _confirmDeleteDemo(Workspace ws) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppColors.background,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.card),
        ),
        title: const Text('Hapus workspace demo?'),
        content: Text(
          'Workspace simulasi "${ws.name}" beserta seluruh data demonya akan '
          'dihapus permanen. Workspace produksi Anda tidak tersentuh.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Batal', style: TextStyle(color: AppColors.muted)),
          ),
          ElevatedButton(
            key: const Key('ws_delete_demo_confirm_btn'),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Hapus Demo'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    setState(() {
      _isBusy = true;
      _error = null;
    });
    try {
      await ref
          .read(myWorkspacesProvider.notifier)
          .deleteDemoWorkspace(workspaceId: ws.id);
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      if (mounted) setState(() => _error = AppErrorMapper.map(e));
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final workspaces =
        ref.watch(myWorkspacesProvider).asData?.value ?? const [];
    final active = ref.watch(activeWorkspaceProvider);
    final theme = Theme.of(context);

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppColors.line,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              const SectionMicroLabel('Pilih workspace'),
              const SizedBox(height: 4),
              Text(
                'Pisahkan data produksi Allamanda dari workspace simulasi demo.',
                style: theme.textTheme.bodySmall,
              ),
              if (_error != null) ...[
                const SizedBox(height: 10),
                InlineErrorBanner(
                  message: _error!.message,
                  actionHint: _error!.actionHint,
                ),
              ],
              const SizedBox(height: 12),
              for (final ws in workspaces)
                Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  decoration: BoxDecoration(
                    color: ws.id == active?.id
                        ? AppColors.surface
                        : AppColors.background,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: ws.id == active?.id
                          ? AppColors.ink
                          : AppColors.line,
                    ),
                  ),
                  child: ListTile(
                    key: Key('ws_option_${ws.id}'),
                    onTap: _isBusy
                        ? null
                        : () {
                            ref
                                .read(selectedWorkspaceIdProvider.notifier)
                                .select(ws.id);
                            if (ws.isDemo) {
                              ref
                                  .read(selectedPeriodProvider.notifier)
                                  .setPeriod(DateTime(2026, 11, 1));
                            }
                            Navigator.of(context).pop();
                          },
                    title: Row(
                      children: [
                        Flexible(
                          child: Text(
                            ws.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontSize: 14.5,
                            ),
                          ),
                        ),
                        if (ws.isDemo) ...[
                          const SizedBox(width: 6),
                          StatusBadge.estimate(
                            key: Key('ws_demo_badge_${ws.id}'),
                            label: 'DEMO',
                          ),
                        ],
                      ],
                    ),
                    subtitle: Text(
                      'Peran: ${ws.role.label} · ${ws.capacityMode.label}',
                      style: theme.textTheme.bodySmall?.copyWith(fontSize: 11.5),
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (ws.isDemo && ws.role == WorkspaceRole.owner)
                          IconButton(
                            key: Key('ws_delete_demo_${ws.id}'),
                            tooltip: 'Hapus workspace demo',
                            onPressed:
                                _isBusy ? null : () => _confirmDeleteDemo(ws),
                            icon: const Icon(
                              Icons.delete_outline,
                              size: 19,
                              color: AppColors.danger,
                            ),
                          ),
                        if (ws.id == active?.id)
                          const Icon(
                            Icons.check_circle,
                            size: 20,
                            color: AppColors.accent,
                          ),
                      ],
                    ),
                  ),
                ),
              const SizedBox(height: 10),
              PrimaryButton(
                key: const Key('ws_create_demo_oct_nov_btn'),
                label: 'Buat Demo Okt–Nov 2026',
                icon: Icons.auto_awesome_outlined,
                isLoading: _isBusy,
                onPressed: _isBusy ? null : _createDemoOctNov2026,
              ),
              const SizedBox(height: 8),
              SecondaryButton(
                key: const Key('ws_create_blank_btn'),
                label: 'Buat Workspace Baru (Kosong)',
                onPressed: _isBusy ? null : _createBlankWorkspace,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
