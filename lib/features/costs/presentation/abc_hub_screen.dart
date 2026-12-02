import 'package:allamanda_hpp/core/period/period_provider.dart';
import 'package:allamanda_hpp/core/router/app_router.dart';
import 'package:allamanda_hpp/core/theme/app_colors.dart';
import 'package:allamanda_hpp/core/widgets/accent_title.dart';
import 'package:allamanda_hpp/core/widgets/status_badge.dart';
import 'package:allamanda_hpp/features/abc_inputs/presentation/abc_input_providers.dart';
import 'package:allamanda_hpp/features/activities/presentation/activity_providers.dart';
import 'package:allamanda_hpp/features/costs/presentation/cost_providers.dart';
import 'package:allamanda_hpp/features/products/presentation/product_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

/// Tab 4 (`ABC`): Guided hub for Stage 1 & Stage 2 ABC inputs (US-402..US-405).
class AbcHubScreen extends ConsumerWidget {
  const AbcHubScreen({
    super.key,
    this.enableStage2Inputs = true,
  });

  final bool enableStage2Inputs;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final activitiesCount =
        ref.watch(activitiesProvider).asData?.value.length ?? 0;
    final costs = ref.watch(resourceCostsProvider).asData?.value ?? const [];
    final allocatedCount = costs.where((c) => c.isAllocated100).length;
    final capacitiesCount = enableStage2Inputs
        ? (ref.watch(activityCapacitiesProvider).asData?.value.length ?? 0)
        : 0;
    final activeProductsCount = enableStage2Inputs
        ? (ref
                .watch(productsProvider)
                .asData
                ?.value
                .where((p) => p.isActive)
                .length ??
            0)
        : 0;
    final volumesCount = enableStage2Inputs
        ? (ref.watch(productionVolumesProvider).asData?.value.length ?? 0)
        : 0;
    final theme = Theme.of(context);

    return ListView(
      padding: const EdgeInsets.all(AppSpacing.lg),
      children: [
        const AccentTitle(prefix: 'Biaya ', accentWord: 'ABC'),
        const SizedBox(height: AppSpacing.xs),
        Text(
          'Ikuti urutan di bawah untuk mengalokasikan biaya operasional ke aktivitas '
          'dan membebankannya ke tiap menu secara akurat.',
          style: theme.textTheme.bodySmall,
        ),
        const SizedBox(height: AppSpacing.md),
        const PeriodSelectorBar(),
        const SizedBox(height: AppSpacing.lg),
        Text('Tahap 1 — Sumber Daya ke Aktivitas', style: theme.textTheme.titleLarge),
        const SizedBox(height: AppSpacing.sm),
        _HubStepTile(
          key: const Key('abc_hub_activities'),
          stepNumber: '1',
          title: 'Aktivitas & Cost Driver',
          subtitle: '$activitiesCount aktivitas terdaftar',
          badge: _stepStatusBadge(done: activitiesCount > 0),
          onTap: () => context.push(AppRoutes.activities),
        ),
        const SizedBox(height: 10),
        _HubStepTile(
          key: const Key('abc_hub_costs'),
          stepNumber: '2',
          title: 'Biaya Sumber Daya & Alokasi 100%',
          subtitle: costs.isEmpty
              ? 'Belum ada biaya bulanan'
              : '$allocatedCount dari ${costs.length} biaya teralokasi 100%',
          badge: _stepStatusBadge(
            done: costs.isNotEmpty && allocatedCount == costs.length,
          ),
          onTap: () => context.push(AppRoutes.resourceCosts),
        ),
        const SizedBox(height: AppSpacing.lg),
        Text('Tahap 2 — Aktivitas ke Menu', style: theme.textTheme.titleLarge),
        const SizedBox(height: AppSpacing.sm),
        _HubStepTile(
          key: const Key('abc_hub_capacity'),
          stepNumber: '3',
          title: 'Kapasitas Driver Bulanan',
          subtitle: enableStage2Inputs
              ? (activitiesCount == 0
                  ? 'Isi kapasitas normal tiap aktivitas (wajib di mode Kapasitas Normal)'
                  : '$capacitiesCount dari $activitiesCount aktivitas memiliki kapasitas bulan ini')
              : 'Segera diaktifkan pada langkah berikutnya (US-404)',
          badge: enableStage2Inputs
              ? _stepStatusBadge(
                  done: activitiesCount > 0 && capacitiesCount >= activitiesCount,
                )
              : null,
          onTap: enableStage2Inputs
              ? () => context.push(AppRoutes.activityCapacity)
              : null,
        ),
        const SizedBox(height: 10),
        _HubStepTile(
          key: const Key('abc_hub_usage'),
          stepNumber: '4',
          title: 'Pemakaian Aktivitas per Menu',
          subtitle: enableStage2Inputs
              ? 'Isi jumlah driver per batch pada setiap menu aktif'
              : 'Segera diaktifkan pada langkah berikutnya (US-404)',
          onTap: enableStage2Inputs
              ? () => context.push(AppRoutes.productActivityUsage)
              : null,
        ),
        const SizedBox(height: 10),
        _HubStepTile(
          key: const Key('abc_hub_volumes'),
          stepNumber: '5',
          title: 'Volume Produksi Bulanan',
          subtitle: enableStage2Inputs
              ? (activeProductsCount == 0
                  ? 'Isi jumlah unit terjual/diproduksi per menu bulan ini'
                  : '$volumesCount dari $activeProductsCount menu aktif memiliki volume bulan ini')
              : 'Segera diaktifkan pada langkah berikutnya (US-405)',
          badge: enableStage2Inputs
              ? _stepStatusBadge(
                  done: activeProductsCount > 0 &&
                      volumesCount >= activeProductsCount,
                )
              : null,
          onTap: enableStage2Inputs
              ? () => context.push(AppRoutes.productionVolumes)
              : null,
        ),
      ],
    );
  }

  Widget _stepStatusBadge({required bool done}) {
    return StatusBadge(
      label: done ? 'Terisi' : 'Perlu diisi',
      foregroundColor: done ? AppColors.success : AppColors.warning,
      backgroundColor:
          done ? AppColors.successSurface : AppColors.warningSurface,
      borderColor:
          (done ? AppColors.success : AppColors.warning).withValues(alpha: 0.35),
    );
  }
}

class _HubStepTile extends StatelessWidget {
  const _HubStepTile({
    super.key,
    required this.stepNumber,
    required this.title,
    required this.subtitle,
    this.badge,
    required this.onTap,
  });

  final String stepNumber;
  final String title;
  final String subtitle;
  final Widget? badge;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadius.card),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: onTap != null ? AppColors.ink : AppColors.surface,
                  borderRadius: BorderRadius.circular(AppRadius.button),
                  border: Border.all(
                    color: onTap != null ? AppColors.ink : AppColors.line,
                  ),
                ),
                alignment: Alignment.center,
                child: Text(
                  stepNumber,
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: onTap != null ? AppColors.background : AppColors.muted,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: theme.textTheme.titleMedium),
                    const SizedBox(height: 2),
                    Text(subtitle, style: theme.textTheme.bodySmall),
                    if (badge != null) ...[
                      const SizedBox(height: 6),
                      badge!,
                    ],
                  ],
                ),
              ),
              if (onTap != null)
                const Icon(Icons.chevron_right, size: 20, color: AppColors.muted),
            ],
          ),
        ),
      ),
    );
  }
}
