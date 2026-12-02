import 'package:allamanda_hpp/core/errors/app_failure.dart';
import 'package:allamanda_hpp/core/period/period_provider.dart';
import 'package:allamanda_hpp/core/router/app_router.dart';
import 'package:allamanda_hpp/core/theme/app_colors.dart';
import 'package:allamanda_hpp/core/widgets/accent_title.dart';
import 'package:allamanda_hpp/core/widgets/app_buttons.dart';
import 'package:allamanda_hpp/core/widgets/bracket_card.dart';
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
        padding: const EdgeInsets.all(AppSpacing.lg),
        children: [
          const AccentTitle(prefix: 'Kesiapan ', accentWord: 'Data'),
          const SizedBox(height: AppSpacing.xs),
          Text(
            'Lengkapi langkah masukan berikut secara bertahap sebelum menghitung HPP.',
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
          if (_infoMessage != null) ...[
            const SizedBox(height: AppSpacing.md),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.successSurface,
                borderRadius: BorderRadius.circular(AppRadius.input),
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
          const SizedBox(height: AppSpacing.md),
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

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Capacity mode bar (Owner can toggle with confirmation; non-owner sees badge only)
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Mode tarif ABC', style: theme.textTheme.bodySmall),
                      const SizedBox(height: 4),
                      StatusBadge(
                        key: const Key('readiness_capacity_mode_badge'),
                        label: readiness.capacityMode.label,
                        foregroundColor: AppColors.ink,
                        backgroundColor: AppColors.surface,
                        borderColor: AppColors.line,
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
        ),
        const SizedBox(height: AppSpacing.md),
        // Readiness Gate Summary Card
        BracketCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  StatRing(
                    valueText:
                        '${readiness.requiredDoneCount}/${readiness.requiredTotalCount}',
                    label: 'Langkah wajib',
                    progress: readiness.requiredProgressFraction,
                    size: 84,
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        readiness.ready
                            ? StatusBadge.actual(
                                key: const Key('readiness_status_badge'),
                              )
                            : StatusBadge.estimate(
                                key: const Key('readiness_status_badge'),
                              ),
                        const SizedBox(height: 6),
                        Text(
                          readiness.ready
                              ? 'Data siap untuk Hitung HPP'
                              : 'Hitung HPP masih dikunci',
                          style: theme.textTheme.titleLarge,
                        ),
                        const SizedBox(height: 4),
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
              const SizedBox(height: AppSpacing.md),
              PrimaryButton(
                key: const Key('readiness_calculate_button'),
                label: readiness.ready
                    ? 'Data Siap — Hitung HPP (FASE 5)'
                    : 'Hitung HPP Dikunci (Lengkapi Data)',
                onPressed: readiness.ready
                    ? () {
                        setState(() {
                          _infoMessage =
                              'Seluruh syarat data sudah lengkap. Layar Hitung HPP (US-502) akan dibuka pada FASE 5.';
                        });
                      }
                    : null,
              ),
            ],
          ),
        ),
        // US-407 Demo data loader (ONLY on empty workspace)
        if (readiness.isWorkspaceEmpty) ...[
          const SizedBox(height: AppSpacing.md),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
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
                  const SizedBox(height: AppSpacing.md),
                  SecondaryButton(
                    key: const Key('readiness_seed_demo_button'),
                    label: 'Muat Data Contoh (FX-01)',
                    isLoading: _isMutating,
                    onPressed: _confirmSeedDemo,
                  ),
                ],
              ),
            ),
          ),
        ],
        const SizedBox(height: AppSpacing.lg),
        Text('Daftar langkah pengisian', style: theme.textTheme.titleLarge),
        const SizedBox(height: AppSpacing.sm),
        for (final step in readiness.steps) ...[
          _ReadinessStepCard(
            step: step,
            onTap: _routeForStep(step.key) == null
                ? null
                : () => context.go(_routeForStep(step.key)!),
          ),
          const SizedBox(height: 10),
        ],
      ],
    );
  }
}

class _ReadinessStepCard extends StatelessWidget {
  const _ReadinessStepCard({
    required this.step,
    required this.onTap,
  });

  final ReadinessStep step;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final badge = switch (step.status) {
      ReadinessStepStatus.done => StatusBadge(
          label: step.status.label,
          foregroundColor: AppColors.success,
          backgroundColor: AppColors.successSurface,
          borderColor: AppColors.success.withValues(alpha: 0.35),
        ),
      ReadinessStepStatus.missing => StatusBadge(
          label: step.status.label,
          foregroundColor: AppColors.danger,
          backgroundColor: AppColors.dangerSurface,
          borderColor: AppColors.danger.withValues(alpha: 0.35),
        ),
      ReadinessStepStatus.warning => StatusBadge(
          label: step.status.label,
          foregroundColor: AppColors.warning,
          backgroundColor: AppColors.warningSurface,
          borderColor: AppColors.warning.withValues(alpha: 0.35),
        ),
    };

    return Card(
      child: InkWell(
        key: Key('readiness_step_${step.key}'),
        borderRadius: BorderRadius.circular(AppRadius.card),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(step.label, style: theme.textTheme.titleMedium),
                        badge,
                        StatusBadge.inactive(
                          label: step.required ? 'Wajib' : 'Opsional',
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(step.detail, style: theme.textTheme.bodySmall),
                  ],
                ),
              ),
              if (onTap != null) ...[
                const SizedBox(width: 8),
                const Padding(
                  padding: EdgeInsets.only(top: 10),
                  child: Icon(
                    Icons.chevron_right,
                    size: 20,
                    color: AppColors.muted,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
