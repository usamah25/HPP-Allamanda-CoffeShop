import 'package:allamanda_hpp/core/errors/app_failure.dart';
import 'package:allamanda_hpp/core/formatters/currency_formatter.dart';
import 'package:allamanda_hpp/core/period/period_provider.dart';
import 'package:allamanda_hpp/core/router/app_router.dart';
import 'package:allamanda_hpp/core/theme/app_colors.dart';
import 'package:allamanda_hpp/core/widgets/accent_title.dart';
import 'package:allamanda_hpp/core/widgets/app_buttons.dart';
import 'package:allamanda_hpp/core/widgets/bracket_card.dart';
import 'package:allamanda_hpp/core/widgets/editorial_primitives.dart';
import 'package:allamanda_hpp/core/widgets/state_views.dart';
import 'package:allamanda_hpp/core/widgets/status_badge.dart';
import 'package:allamanda_hpp/features/auth/domain/auth_models.dart';
import 'package:allamanda_hpp/features/auth/presentation/auth_providers.dart';
import 'package:allamanda_hpp/features/ingredients/presentation/ingredient_providers.dart';
import 'package:allamanda_hpp/features/readiness/presentation/readiness_providers.dart';
import 'package:allamanda_hpp/features/reconciliation/domain/reconciliation_models.dart';
import 'package:allamanda_hpp/features/reconciliation/presentation/reconciliation_providers.dart';
import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

/// Tab 5 (`Laporan`): Period Reconciliation Report & Data Quality Indicators (US-503).
///
/// Structured modularly so FASE 6 can add Riwayat & Ekspor PDF/Excel sections
/// under `/laporan` without breaking navigation.
class PeriodReconciliationScreen extends ConsumerWidget {
  const PeriodReconciliationScreen({
    super.key,
    this.embedded = false,
  });

  /// When embedded inside [ReportsHubScreen], omits the outer title and FASE 6 placeholder strip.
  final bool embedded;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final workspace = ref.watch(activeWorkspaceProvider);
    final mode = workspace?.capacityMode ?? CapacityMode.capacity;
    final reconAsync = ref.watch(periodReconciliationProvider);
    final theme = Theme.of(context);

    return RefreshIndicator(
      color: AppColors.accent,
      onRefresh: () async {
        ref.invalidate(periodReconciliationProvider);
        ref.invalidate(dataReadinessProvider);
      },
      child: ListView(
        padding: EdgeInsets.fromLTRB(20, embedded ? 12 : 16, 20, 28),
        children: [
          if (!embedded) ...[
            const AccentTitle(prefix: 'Laporan ', accentWord: 'Rekonsiliasi'),
            const SizedBox(height: 4),
            Text(
              'Audit aliran biaya operasional periode ini: setiap rupiah terlacak '
              'sebagai terserap menu, kapasitas menganggur, atau belum dialokasikan.',
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                const StatusBadge(
                  label: 'Rekonsiliasi',
                  foregroundColor: AppColors.background,
                  backgroundColor: AppColors.ink,
                  borderColor: AppColors.ink,
                ),
                StatusBadge.active(label: mode.label),
              ],
            ),
            const SizedBox(height: 14),
          ] else ...[
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                StatusBadge.active(label: mode.label),
              ],
            ),
            const SizedBox(height: 10),
          ],
          const PeriodSelectorBar(),
          const SizedBox(height: 16),
          reconAsync.when(
            loading: () => const AppLoadingView(
              message: 'Memuat laporan rekonsiliasi dari server...',
            ),
            error: (error, _) {
              final failure = AppErrorMapper.map(error);
              return AppErrorView(
                message: failure.message,
                actionHint: failure.actionHint,
                onRetry: () => ref.invalidate(periodReconciliationProvider),
              );
            },
            data: (recon) {
              if (recon.isEmpty) {
                return AppEmptyView(
                  icon: Icons.bar_chart_outlined,
                  title: 'Belum ada data biaya periode ini',
                  description:
                      'Tambahkan biaya sumber daya dan alokasi 100% pada periode ini '
                      'agar laporan rekonsiliasi dapat ditampilkan.',
                  actionLabel: 'Isi Biaya Sumber Daya',
                  onAction: () => context.go(AppRoutes.resourceCosts),
                );
              }
              return _ReconciliationBody(recon: recon, mode: mode);
            },
          ),
        ],
      ),
    );
  }
}

String _rp(Decimal v) => CurrencyFormatter.formatRupiah(v);

String _num(Decimal v, {int digits = 2}) =>
    CurrencyFormatter.formatDecimal(v, maxFractionDigits: digits);

/// Plain-Indonesian explanation of an activity's rate formula (`docs/05-UI-GUIDE.md`).
String describeActivityRateFormula(
  ActivityReconciliationItem item,
  CapacityMode mode,
) {
  final rate = item.rate;
  if (rate == null) {
    return mode == CapacityMode.absorbAll
        ? 'Tarif belum dapat dihitung — volume produksi periode ini masih 0'
        : 'Tarif belum dapat dihitung — kapasitas bulanan belum diisi';
  }
  final denom = mode == CapacityMode.absorbAll
      ? '${_num(item.consumedQty, digits: 4)} ${item.driverName} terpakai'
      : '${_num(item.capacityQty ?? Decimal.zero, digits: 4)} ${item.driverName}';
  return '${_rp(item.pool)} ÷ $denom = Rp${_num(rate, digits: 2)}/${item.driverName}';
}

class _ReconciliationBody extends ConsumerWidget {
  const _ReconciliationBody({
    required this.recon,
    required this.mode,
  });

  final PeriodReconciliation recon;
  final CapacityMode mode;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final readiness = ref.watch(dataReadinessProvider).asData?.value;
    final ingredients = ref.watch(ingredientsProvider).asData?.value ?? const [];
    final staleIngredients = ingredients
        .where((i) => !i.isArchived && i.isPriceStale())
        .toList(growable: false);

    final statusTitle = recon.isFullyReconciled
        ? 'Seimbang'
        : recon.hasUnallocated
            ? 'Belum teralokasi semua'
            : 'Periksa rekonsiliasi';
    final statusColor =
        recon.isFullyReconciled ? AppColors.success : AppColors.danger;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Signature status card matching Screen 11 in HTML UI reference (`.bk`)
        BracketCard(
          padding: const EdgeInsets.all(18),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SectionMicroLabel('Status'),
                    const SizedBox(height: 4),
                    Text(
                      statusTitle,
                      key: const Key('recon_balance_badge'),
                      style: theme.textTheme.headlineMedium?.copyWith(
                        fontSize: 22,
                        fontWeight: FontWeight.w600,
                        color: statusColor,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              recon.isFullyReconciled
                  ? StatusBadge.ready(
                      label: 'Selisih ${_rp(recon.unallocatedTotal)}',
                    )
                  : StatusBadge.missing(
                      label: 'Belum ${_rp(recon.unallocatedTotal)}',
                    ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        // Full-width hairline-separated summary lines (`.ln`)
        KeyValueLine(
          key: const Key('recon_resource_total'),
          label: 'Total biaya sumber daya',
          value: _rp(recon.resourceTotal),
        ),
        KeyValueLine(
          key: const Key('recon_allocated_total'),
          label: 'Teralokasi ke aktivitas',
          value: _rp(recon.allocatedTotal),
        ),
        KeyValueLine(
          key: const Key('recon_unallocated_total'),
          label: 'Belum teralokasi',
          value: _rp(recon.unallocatedTotal),
          valueColor: recon.hasUnallocated ? AppColors.danger : AppColors.ink,
        ),
        KeyValueLine(
          key: const Key('recon_absorbed_total'),
          label: 'Terserap oleh menu',
          value: _rp(recon.absorbedTotal),
        ),
        KeyValueLine(
          key: const Key('recon_unused_total'),
          label: 'Kapasitas menganggur',
          value:
              '${_rp(recon.unusedTotal)} (${_num(recon.unusedPercentOfPool, digits: 1)}%)',
          valueColor: recon.unusedTotal > Decimal.zero
              ? AppColors.warning
              : AppColors.ink,
          showDivider: false,
        ),
        const SizedBox(height: 6),
        Text(
          'Identitas aliran biaya: sumber daya = teralokasi + belum teralokasi; '
          'teralokasi = terserap + menganggur.',
          style: theme.textTheme.bodySmall,
        ),
        if (recon.hasUnallocated) ...[
          const SizedBox(height: 14),
          InlineErrorBanner(
            key: const Key('recon_unallocated_warning'),
            message:
                'Ada ${_rp(recon.unallocatedTotal)} biaya sumber daya yang belum dialokasikan ke aktivitas.',
            actionHint:
                'Atur alokasi 100% pada seluruh biaya sumber daya periode ini.',
          ),
          const SizedBox(height: 10),
          PrimaryButton(
            key: const Key('recon_fix_unallocated_button'),
            label: 'Atur Alokasi 100%',
            onPressed: () => context.go(AppRoutes.resourceCosts),
          ),
        ],
        if (recon.isUnusedHigh) ...[
          const SizedBox(height: 14),
          _WarningBox(
            boxKey: const Key('recon_unused_high_warning'),
            text:
                'Biaya kapasitas menganggur sebesar ${_num(recon.unusedPercentOfPool, digits: 1)}% '
                'melebihi batas perhatian 20%. Periksa apakah kapasitas normal terlalu besar '
                'atau volume produksi belum terisi lengkap.',
          ),
        ],
        const SizedBox(height: 24),
        const SectionMicroLabel('Utilisasi & tarif per aktivitas'),
        const SizedBox(height: 6),
        for (var i = 0; i < recon.activities.length; i++)
          _ActivityReconciliationRow(
            item: recon.activities[i],
            mode: mode,
            showDivider: i < recon.activities.length - 1,
            onFixDenominator: () => context.go(
              mode == CapacityMode.absorbAll
                  ? AppRoutes.productionVolumes
                  : AppRoutes.activityCapacity,
            ),
          ),
        const SizedBox(height: 24),
        const SectionMicroLabel('Indikator kualitas data'),
        const SizedBox(height: 8),
        Container(
          key: const Key('recon_data_quality_card'),
          width: double.infinity,
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: AppColors.line),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (readiness != null) ...[
                Text(
                  readiness.totalInputs == 0
                      ? 'Belum ada data masukan pada periode ini.'
                      : '${readiness.estimateInputs} dari ${readiness.totalInputs} masukan '
                          'masih berstatus estimasi'
                          '${readiness.missingSourceNotes > 0 ? ' (${readiness.missingSourceNotes} tanpa catatan sumber)' : ''}.',
                  style: theme.textTheme.bodyMedium,
                ),
                const SizedBox(height: 4),
                Text(
                  'Kelengkapan langkah wajib: '
                  '${readiness.requiredDoneCount} dari ${readiness.requiredTotalCount} selesai.',
                  style: theme.textTheme.bodySmall,
                ),
                const Divider(height: 20),
              ],
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Usia harga bahan baku',
                          style: theme.textTheme.titleMedium,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          staleIngredients.isEmpty
                              ? 'Semua harga bahan aktif diperbarui dalam 30 hari terakhir.'
                              : '${staleIngredients.length} bahan aktif memiliki harga > 30 hari belum diperbarui.',
                          key: const Key('recon_stale_ingredients_text'),
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: staleIngredients.isEmpty
                                ? AppColors.muted
                                : AppColors.warning,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (staleIngredients.isNotEmpty) ...[
                    const SizedBox(width: 8),
                    SecondaryButton(
                      key: const Key('recon_review_ingredients_button'),
                      label: 'Periksa',
                      expand: false,
                      onPressed: () => context.go(AppRoutes.bahan),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _WarningBox extends StatelessWidget {
  const _WarningBox({required this.text, this.boxKey});

  final String text;
  final Key? boxKey;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: boxKey,
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.warningSurface,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.warningBorder),
      ),
      child: Text(
        text,
        style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: AppColors.warningText,
            ),
      ),
    );
  }
}

class _ActivityReconciliationRow extends StatelessWidget {
  const _ActivityReconciliationRow({
    required this.item,
    required this.mode,
    required this.showDivider,
    required this.onFixDenominator,
  });

  final ActivityReconciliationItem item;
  final CapacityMode mode;
  final bool showDivider;
  final VoidCallback onFixDenominator;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final utilPct = item.utilizationPercent;
    final pctText = utilPct == null ? '—' : '${_num(utilPct, digits: 0)}%';
    final barProgress = utilPct == null || utilPct <= Decimal.zero
        ? 0.0
        : (utilPct >= Decimal.fromInt(100)
            ? 1.0
            : (utilPct / Decimal.fromInt(100))
                .toDecimal(scaleOnInfinitePrecision: 4)
                .toDouble());

    final barColor = item.isOverUtilized
        ? AppColors.danger
        : item.isUnderUtilized
            ? AppColors.warning
            : AppColors.accent;

    return Container(
      key: Key('recon_activity_${item.activityId}'),
      padding: const EdgeInsets.symmetric(vertical: 14),
      decoration: BoxDecoration(
        border: showDivider
            ? const Border(bottom: BorderSide(color: AppColors.line))
            : null,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      item.activityName,
                      style: theme.textTheme.titleMedium,
                    ),
                    item.isLabor
                        ? StatusBadge.labor()
                        : StatusBadge.overhead(),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text(
                pctText,
                style: theme.textTheme.titleMedium?.copyWith(
                  color: item.isOverUtilized
                      ? AppColors.danger
                      : item.isUnderUtilized
                          ? AppColors.warning
                          : AppColors.ink,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          EditorialProgressBar(progress: barProgress, color: barColor),
          const SizedBox(height: 8),
          Text(
            describeActivityRateFormula(item, mode),
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: 4),
          Text(
            'Terserap ${_rp(item.absorbed)}  ·  Menganggur ${_rp(item.unused)}',
            style: theme.textTheme.bodySmall?.copyWith(
              color: AppColors.ink,
              fontWeight: FontWeight.w500,
            ),
          ),
          if (item.isRateMissing) ...[
            const SizedBox(height: 10),
            InlineErrorBanner(
              message: mode == CapacityMode.absorbAll
                  ? 'Volume produksi untuk aktivitas ini masih 0 sehingga tarif belum tersedia.'
                  : 'Kapasitas bulanan aktivitas ini belum diisi sehingga tarif belum tersedia.',
            ),
            const SizedBox(height: 8),
            SecondaryButton(
              key: Key('recon_fix_rate_${item.activityId}'),
              label: mode == CapacityMode.absorbAll
                  ? 'Isi Volume Produksi'
                  : 'Isi Kapasitas Driver',
              onPressed: onFixDenominator,
            ),
          ] else if (item.isOverUtilized) ...[
            const SizedBox(height: 10),
            _WarningBox(
              boxKey: Key('recon_over_util_${item.activityId}'),
              text:
                  'Pemakaian melebihi kapasitas (${_num(utilPct!, digits: 1)}%) — '
                  'periksa ulang kapasitas bulanan atau pemakaian driver per menu.',
            ),
          ] else if (item.isUnderUtilized) ...[
            const SizedBox(height: 10),
            _WarningBox(
              boxKey: Key('recon_under_util_${item.activityId}'),
              text:
                  'Utilisasi rendah (${_num(utilPct!, digits: 1)}% < 60%) — '
                  'periksa apakah kapasitas bulanan terlalu besar atau volume belum lengkap.',
            ),
          ],
        ],
      ),
    );
  }
}
