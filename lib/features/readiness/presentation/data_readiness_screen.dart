import 'package:allamanda_hpp/core/errors/app_failure.dart';
import 'package:allamanda_hpp/core/period/period_provider.dart';
import 'package:allamanda_hpp/core/router/app_router.dart';
import 'package:allamanda_hpp/core/theme/app_colors.dart';
import 'package:allamanda_hpp/core/widgets/accent_title.dart';
import 'package:allamanda_hpp/core/widgets/app_buttons.dart';
import 'package:allamanda_hpp/core/widgets/bracket_card.dart';
import 'package:allamanda_hpp/core/widgets/editorial_primitives.dart';
import 'package:allamanda_hpp/core/widgets/stat_ring.dart';
import 'package:allamanda_hpp/core/widgets/state_views.dart';
import 'package:allamanda_hpp/core/widgets/status_badge.dart';
import 'package:allamanda_hpp/features/auth/domain/auth_models.dart';
import 'package:allamanda_hpp/features/auth/presentation/auth_providers.dart';
import 'package:allamanda_hpp/features/readiness/domain/readiness_models.dart';
import 'package:allamanda_hpp/features/readiness/presentation/readiness_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

/// Tab 1 (`Beranda`): Guided Data Readiness (US-406) & FX-01 Demo Loader (US-407).
///
/// Serves as the temporary Home screen while US-203 Dashboard remains deferred.
class DataReadinessScreen extends ConsumerStatefulWidget {
  const DataReadinessScreen({super.key});

  @override
  ConsumerState<DataReadinessScreen> createState() =>
      _DataReadinessScreenState();
}

class _DataReadinessScreenState extends ConsumerState<DataReadinessScreen> {
  bool _isMutating = false;
  AppFailure? _actionError;
  String? _infoMessage;

  Future<void> _confirmSeedDemo() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppColors.background,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.card),
        ),
        title: const Text('Muat data contoh FX-01?'),
        content: const Text(
          'Data contoh FX-01 (6 bahan, 3 menu, resep, 4 aktivitas, biaya bulanan, '
          'kapasitas, dan volume) akan dimuat ke workspace kosong ini untuk demo.\n\n'
          'Semua angka ditandai sebagai Estimasi dengan catatan sumber "Data contoh" '
          'dan bukan data nyata Allamanda Kopi Bintaro.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Batal', style: TextStyle(color: AppColors.muted)),
          ),
          ElevatedButton(
            key: const Key('readiness_seed_confirm_button'),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Muat Data Contoh'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    setState(() {
      _isMutating = true;
      _actionError = null;
      _infoMessage = null;
    });
    try {
      await ref.read(dataReadinessProvider.notifier).seedDemoData();
      if (!mounted) return;
      setState(() {
        _infoMessage =
            'Data contoh FX-01 berhasil dimuat (seluruh masukan bertanda Estimasi: "Data contoh").';
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _actionError = AppErrorMapper.map(error));
    } finally {
      if (mounted) {
        setState(() => _isMutating = false);
      }
    }
  }

  Future<void> _confirmChangeCapacityMode(CapacityMode currentMode) async {
    final nextMode = currentMode == CapacityMode.capacity
        ? CapacityMode.absorbAll
        : CapacityMode.capacity;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppColors.background,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.card),
        ),
        title: const Text('Ubah mode tarif ABC?'),
        content: Text(
          'Mode tarif akan diubah dari "${currentMode.label}" menjadi "${nextMode.label}".\n\n'
          '${nextMode == CapacityMode.capacity ? 'Mode Kapasitas Normal mewajibkan kapasitas driver per aktivitas; kapasitas menganggur dilaporkan terpisah.' : 'Mode Serap Semua Biaya mewajibkan volume produksi bulanan; seluruh pool biaya aktivitas terserap oleh menu.'}\n\n'
          'Perubahan ini hanya berlaku untuk perhitungan baru. '
          'Seluruh riwayat perhitungan HPP yang sudah tersimpan tidak akan berubah.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Batal', style: TextStyle(color: AppColors.muted)),
          ),
          ElevatedButton(
            key: const Key('readiness_mode_confirm_button'),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Ubah Mode'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    setState(() {
      _isMutating = true;
      _actionError = null;
      _infoMessage = null;
    });
    try {
      await ref.read(dataReadinessProvider.notifier).changeCapacityMode(nextMode);
      if (!mounted) return;
      setState(() {
        _infoMessage =
            'Mode tarif diubah ke ${nextMode.label}. Riwayat perhitungan tersimpan tetap tidak berubah.';
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _actionError = AppErrorMapper.map(error));
    } finally {
      if (mounted) {
        setState(() => _isMutating = false);
      }
    }
  }

  String? _routeForStep(String stepKey) {
    return switch (stepKey) {
      'bahan' => AppRoutes.bahan,
      'menu' || 'resep' => AppRoutes.resep,
      'aktivitas' => AppRoutes.activities,
      'sumber_daya' || 'alokasi' => AppRoutes.resourceCosts,
      'kapasitas' => AppRoutes.activityCapacity,
      'pemakaian' => AppRoutes.productActivityUsage,
      'volume' => AppRoutes.productionVolumes,
      _ => null,
    };
  }

  @override
  Widget build(BuildContext context) {
    final workspace = ref.watch(activeWorkspaceProvider);
    final readinessAsync = ref.watch(dataReadinessProvider);
    final theme = Theme.of(context);
    final isOwner = workspace?.role == WorkspaceRole.owner;

    return RefreshIndicator(
      color: AppColors.accent,
      onRefresh: () => ref.read(dataReadinessProvider.notifier).reload(),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
        children: [
          const PeriodSelectorBar(),
          if (_actionError != null) ...[
            const SizedBox(height: 12),
            InlineErrorBanner(
              message: _actionError!.message,
              actionHint: _actionError!.actionHint,
            ),
          ],
          if (_infoMessage != null) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: AppColors.successSurface,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: AppColors.success.withValues(alpha: 0.35),
                ),
              ),
              child: Text(
                _infoMessage!,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: AppColors.ink,
                ),
              ),
            ),
          ],
          const SizedBox(height: 14),
          readinessAsync.when(
            loading: () => const AppLoadingView(
              message: 'Memeriksa kelengkapan data periode ini...',
            ),
            error: (error, _) {
              final failure = AppErrorMapper.map(error);
              return AppErrorView(
                message: failure.message,
                actionHint: failure.actionHint,
                onRetry: () => ref.read(dataReadinessProvider.notifier).reload(),
              );
            },
            data: (readiness) => _buildReadyBody(
              context,
              readiness: readiness,
              isOwner: isOwner,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildReadyBody(
    BuildContext context, {
    required DataReadiness readiness,
    required bool isOwner,
  }) {
    final theme = Theme.of(context);

    final StatusBadge readinessBadge;
    if (!readiness.ready) {
      readinessBadge = StatusBadge.missing(
        key: const Key('readiness_status_badge'),
        label: 'Belum lengkap',
      );
    } else if (readiness.estimateInputs > 0) {
      readinessBadge = StatusBadge.estimate(
        key: const Key('readiness_status_badge'),
        label: '${readiness.estimateInputs}/${readiness.totalInputs} estimasi',
      );
    } else {
      readinessBadge = StatusBadge.ready(
        key: const Key('readiness_status_badge'),
        label: 'Siap Hitung',
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Readiness Hero inside signature orange L-bracket card (`.bk` + `.rc`)
        BracketCard(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  StatRing(
                    valueText:
                        '${readiness.requiredDoneCount}/${readiness.requiredTotalCount}',
                    label: 'wajib',
                    progress: readiness.requiredProgressFraction,
                    size: 86,
                    showStar: false,
                    labelInside: true,
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const AccentTitle(
                          prefix: 'Kesiapan ',
                          accentWord: 'Data',
                        ),
                        const SizedBox(height: 6),
                        readinessBadge,
                        const SizedBox(height: 6),
                        Text(
                          readiness.ready
                              ? 'Data siap untuk Hitung HPP'
                              : 'Hitung HPP masih dikunci',
                          style: theme.textTheme.titleMedium?.copyWith(
                            color: readiness.ready
                                ? AppColors.ink
                                : AppColors.muted,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          readiness.totalInputs == 0
                              ? 'Belum ada data masukan pada periode ini.'
                              : '${readiness.estimateInputs} dari ${readiness.totalInputs} masukan berstatus estimasi'
                                  '${readiness.missingSourceNotes > 0 ? ' (${readiness.missingSourceNotes} tanpa catatan sumber)' : ''}.',
                          style: theme.textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              PrimaryButton(
                key: const Key('readiness_calculate_button'),
                icon: readiness.ready
                    ? Icons.calculate_outlined
                    : Icons.lock_outline,
                label: readiness.ready
                    ? 'Data Siap — Hitung HPP'
                    : 'Hitung HPP Dikunci (Lengkapi Data)',
                onPressed: readiness.ready
                    ? () => context.push(AppRoutes.hppCalculation())
                    : null,
              ),
              const SizedBox(height: 8),
              SecondaryButton(
                key: const Key('readiness_add_expense_button'),
                label: 'Catat Pengeluaran Operasional',
                onPressed: () => context.push(AppRoutes.expenseCreate),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        // Compact capacity mode row (Owner can toggle with confirmation; admin sees badge only)
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: AppColors.line),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SectionMicroLabel('Mode tarif ABC'),
                    const SizedBox(height: 5),
                    StatusBadge.active(
                      key: const Key('readiness_capacity_mode_badge'),
                      label: readiness.capacityMode.label,
                    ),
                  ],
                ),
              ),
              if (isOwner)
                SecondaryButton(
                  key: const Key('readiness_change_mode_button'),
                  label: 'Ubah Mode',
                  expand: false,
                  isLoading: _isMutating,
                  onPressed: () =>
                      _confirmChangeCapacityMode(readiness.capacityMode),
                ),
            ],
          ),
        ),
        // US-407 Demo data loader (ONLY on empty workspace)
        if (readiness.isWorkspaceEmpty) ...[
          const SizedBox(height: 14),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: AppColors.line),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Ingin mencoba alur aplikasi lebih cepat?',
                  style: theme.textTheme.titleMedium,
                ),
                const SizedBox(height: 4),
                Text(
                  'Workspace masih kosong. Anda dapat memuat data ilustrasi FX-01 '
                  '(seluruhnya bertanda Estimasi "Data contoh") untuk demo.',
                  style: theme.textTheme.bodySmall,
                ),
                const SizedBox(height: 14),
                SecondaryButton(
                  key: const Key('readiness_seed_demo_button'),
                  label: 'Muat Data Contoh (FX-01)',
                  isLoading: _isMutating,
                  onPressed: _confirmSeedDemo,
                ),
                const SizedBox(height: 8),
                SecondaryButton(
                  key: const Key('readiness_create_demo_oct_nov_button'),
                  label: 'Buat Workspace Demo Okt–Nov 2026',
                  isLoading: _isMutating,
                  onPressed: () async {
                    setState(() {
                      _isMutating = true;
                      _actionError = null;
                      _infoMessage = null;
                    });
                    try {
                      await ref
                          .read(myWorkspacesProvider.notifier)
                          .createDemoWorkspaceOctNov2026();
                      ref
                          .read(selectedPeriodProvider.notifier)
                          .setPeriod(DateTime(2026, 11, 1));
                    } catch (error) {
                      if (mounted) {
                        setState(() => _actionError = AppErrorMapper.map(error));
                      }
                    } finally {
                      if (mounted) setState(() => _isMutating = false);
                    }
                  },
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 22),
        const SectionMicroLabel('Daftar langkah pengisian'),
        const SizedBox(height: 6),
        for (var i = 0; i < readiness.steps.length; i++)
          _ReadinessStepRow(
            step: readiness.steps[i],
            showDivider: i < readiness.steps.length - 1,
            onTap: _routeForStep(readiness.steps[i].key) == null
                ? null
                : () => context.go(_routeForStep(readiness.steps[i].key)!),
          ),
      ],
    );
  }
}

class _ReadinessStepRow extends StatelessWidget {
  const _ReadinessStepRow({
    required this.step,
    required this.showDivider,
    required this.onTap,
  });

  final ReadinessStep step;
  final bool showDivider;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final circle = switch (step.status) {
      ReadinessStepStatus.done => EditorialStatusCircle.done(),
      ReadinessStepStatus.missing => EditorialStatusCircle.missing(),
      ReadinessStepStatus.warning => EditorialStatusCircle.warning(),
    };

    final statusBadge = switch (step.status) {
      ReadinessStepStatus.done => StatusBadge.ready(label: step.status.label),
      ReadinessStepStatus.missing =>
        StatusBadge.missing(label: step.status.label),
      ReadinessStepStatus.warning =>
        StatusBadge.estimate(label: step.status.label),
    };

    return InkWell(
      key: Key('readiness_step_${step.key}'),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 13),
        decoration: BoxDecoration(
          border: showDivider
              ? const Border(bottom: BorderSide(color: AppColors.line))
              : null,
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            circle,
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          step.label,
                          style: theme.textTheme.titleMedium,
                        ),
                      ),
                      if (!step.required) ...[
                        const SizedBox(width: 6),
                        Text(
                          '· Opsional',
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(step.detail, style: theme.textTheme.bodySmall),
                ],
              ),
            ),
            const SizedBox(width: 10),
            statusBadge,
            if (onTap != null) ...[
              const SizedBox(width: 4),
              const Icon(
                Icons.chevron_right,
                size: 18,
                color: AppColors.inactive,
              ),
            ],
          ],
        ),
      ),
    );
  }
}
