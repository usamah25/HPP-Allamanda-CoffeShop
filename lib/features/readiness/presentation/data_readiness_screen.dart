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
import 'package:allamanda_hpp/features/abc_inputs/presentation/abc_input_providers.dart';
import 'package:allamanda_hpp/features/expenses/presentation/expense_providers.dart';
import 'package:allamanda_hpp/features/history/domain/calculation_history_models.dart';
import 'package:allamanda_hpp/features/history/presentation/history_providers.dart';
import 'package:allamanda_hpp/features/products/presentation/product_providers.dart';
import 'package:allamanda_hpp/features/readiness/presentation/readiness_providers.dart';
import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

/// Tab 1 (`Beranda`): Clean, practical, jargon-free coffee shop dashboard.
///
/// Gives the owner an immediate view of monthly expenses, production volume,
/// menu HPP & margins, and 1-tap shortcuts without dense accounting checklists.
class DataReadinessScreen extends ConsumerWidget {
  const DataReadinessScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final period = ref.watch(selectedPeriodProvider);
    final summaryAsync = ref.watch(expenseSummaryProvider);
    final origin = ref.watch(periodDataOriginProvider).asData?.value;
    final volumes =
        ref.watch(productionVolumesProvider).asData?.value ?? const {};
    final products = ref.watch(productsProvider).asData?.value ?? const [];
    final periodCalcs =
        ref.watch(periodCalculationsProvider).asData?.value ?? const [];
    final readiness = ref.watch(dataReadinessProvider).asData?.value;
    final theme = Theme.of(context);

    final activeProducts = products.where((p) => p.isActive).toList();
    final totalUnits = volumes.values.fold<Decimal>(
      Decimal.zero,
      (sum, v) => sum + v.unitsProduced,
    );

    // Pick latest saved snapshot per menu for this period.
    final latestByMenu = <String, CalculationRecord>{};
    for (final rec in periodCalcs) {
      final key = rec.productId ?? rec.productName;
      final existing = latestByMenu[key];
      if (existing == null || rec.calculatedAt.isAfter(existing.calculatedAt)) {
        latestByMenu[key] = rec;
      }
    }
    final menuSnapshots = latestByMenu.values.toList()
      ..sort((a, b) => a.productName.compareTo(b.productName));

    return RefreshIndicator(
      color: AppColors.accent,
      onRefresh: () async {
        ref.invalidate(expenseSummaryProvider);
        ref.invalidate(periodDataOriginProvider);
        ref.invalidate(periodCalculationsProvider);
        await Future.wait([
          ref.read(dataReadinessProvider.notifier).reload(),
          ref.read(productionVolumesProvider.notifier).reload(),
        ]);
      },
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
        children: [
          const AccentTitle(prefix: 'Ringkasan ', accentWord: 'Usaha'),
          const SizedBox(height: 4),
          Text(
            'Pantau pengeluaran bulanan, jumlah produksi, serta HPP dan margin menu.',
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: 12),
          const PeriodSelectorBar(),
          const SizedBox(height: 14),
          summaryAsync.when(
            loading: () => const AppLoadingView(
              message: 'Memuat ringkasan bulan ini...',
            ),
            error: (err, _) {
              final f = AppErrorMapper.map(err);
              return AppErrorView(
                message: f.message,
                actionHint: f.actionHint,
                onRetry: () => ref.invalidate(expenseSummaryProvider),
              );
            },
            data: (summary) {
              final hasPrev = summary.previousPeriodTotal > Decimal.zero;
              final deltaPct = summary.deltaPercentVsPrevious;
              final canCalculate =
                  (readiness?.ready ?? false) || activeProducts.isNotEmpty;

              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  BracketCard(
                    key: const Key('dashboard_hero_card'),
                    padding: const EdgeInsets.all(18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: SectionMicroLabel(
                                'Pengeluaran ${formatPeriodShortIndonesian(period)}',
                              ),
                            ),
                            if (hasPrev &&
                                deltaPct != null &&
                                summary.totalAll > Decimal.zero)
                              StatusBadge(
                                label:
                                    '${summary.deltaVsPrevious >= Decimal.zero ? '+' : ''}${CurrencyFormatter.formatDecimal(deltaPct, maxFractionDigits: 1)}% MoM',
                                foregroundColor:
                                    summary.deltaVsPrevious > Decimal.zero
                                        ? AppColors.warning
                                        : AppColors.success,
                                backgroundColor: AppColors.background,
                                borderColor:
                                    summary.deltaVsPrevious > Decimal.zero
                                        ? AppColors.warning
                                        : AppColors.success,
                              ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          CurrencyFormatter.formatRupiah(summary.totalAll),
                          key: const Key('dashboard_total_expense'),
                          style: theme.textTheme.displayMedium?.copyWith(
                            color: AppColors.accent,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          summary.transactionCount == 0
                              ? 'Belum ada pengeluaran dicatat pada bulan ini.'
                              : '${summary.transactionCount} transaksi · Operasional HPP ${CurrencyFormatter.formatRupiah(summary.abcEligibleTotal)}',
                          style: theme.textTheme.bodySmall,
                        ),
                        const SizedBox(height: 12),
                        const Divider(height: 1),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Expanded(
                              child: _CompactMetric(
                                label: 'Produksi Bulanan',
                                value: totalUnits > Decimal.zero
                                    ? '${CurrencyFormatter.formatDecimal(totalUnits, maxFractionDigits: 0)} unit'
                                    : 'Belum diisi',
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: _CompactMetric(
                                label: 'Menu Aktif',
                                value: '${activeProducts.length} menu',
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        PrimaryButton(
                          key: const Key('readiness_add_expense_button'),
                          icon: Icons.add,
                          label: 'Catat Pengeluaran',
                          onPressed: () => context.push(AppRoutes.expenseCreate),
                        ),
                        const SizedBox(height: 8),
                        SecondaryButton(
                          key: const Key('readiness_calculate_button'),
                          label: 'Hitung HPP & Harga Jual',
                          onPressed: canCalculate
                              ? () => context.push(AppRoutes.hppCalculation())
                              : null,
                        ),
                      ],
                    ),
                  ),
                  if (summary.isEmpty) ...[
                    const SizedBox(height: 14),
                    Container(
                      key: const Key('dashboard_copy_prev_card'),
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: AppColors.surface,
                        borderRadius: BorderRadius.circular(AppRadius.card),
                        border: Border.all(color: AppColors.line),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Mulai ${formatPeriodIndonesian(period)} lebih cepat',
                            style: theme.textTheme.titleMedium,
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Salin pos biaya bulan lalu sebagai nilai awal yang dapat '
                            'Anda edit sesuai tagihan aktual bulan ini.',
                            style: theme.textTheme.bodySmall,
                          ),
                          const SizedBox(height: 10),
                          SecondaryButton(
                            key: const Key('dashboard_copy_prev_btn'),
                            label: 'Salin Biaya Bulan Lalu',
                            onPressed: () =>
                                context.push(AppRoutes.expenseCopyPrevious),
                          ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: _ShortcutTile(
                          key: const Key('dashboard_shortcut_volume'),
                          icon: Icons.local_cafe_outlined,
                          title: 'Produksi Bulanan',
                          subtitle: 'Atur jumlah gelas/porsi',
                          onTap: () =>
                              context.go('${AppRoutes.abc}?tab=produksi'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _ShortcutTile(
                          key: const Key('dashboard_shortcut_reports'),
                          icon: Icons.download_outlined,
                          title: 'Laporan & Unduh',
                          subtitle: 'PDF & Excel bulanan',
                          onTap: () => context.go(AppRoutes.laporan),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 22),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      SectionMicroLabel(
                        'HPP & margin menu (${menuSnapshots.length})',
                      ),
                      if (menuSnapshots.isNotEmpty)
                        InkWell(
                          onTap: () => context.go(AppRoutes.laporan),
                          child: Text(
                            'Semua →',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: AppColors.accent,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  if (menuSnapshots.isEmpty)
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: AppColors.surface,
                        borderRadius: BorderRadius.circular(AppRadius.card),
                        border: Border.all(color: AppColors.line),
                      ),
                      child: Text(
                        'Belum ada riwayat HPP tersimpan untuk ${formatPeriodIndonesian(period)}. '
                        'Tekan "Hitung HPP & Harga Jual" untuk menghitung menu.',
                        style: theme.textTheme.bodySmall,
                      ),
                    )
                  else
                    for (var i = 0; i < menuSnapshots.length; i++)
                      InkWell(
                        key: Key('dashboard_menu_${menuSnapshots[i].id}'),
                        onTap: () => context.push(
                          AppRoutes.calculationDetail(menuSnapshots[i].id),
                        ),
                        child: KeyValueLine(
                          label: menuSnapshots[i].productName,
                          subtitle:
                              'HPP ${CurrencyFormatter.formatRupiah(menuSnapshots[i].unitCost)} · '
                              'Margin ${CurrencyFormatter.formatDecimal(menuSnapshots[i].actualMarginPct, maxFractionDigits: 1)}%',
                          value: CurrencyFormatter.formatRupiah(
                            menuSnapshots[i].suggestedPrice,
                          ),
                          trailingDetail:
                              'Laba ${CurrencyFormatter.formatRupiah(menuSnapshots[i].profitPerUnit)}',
                          showDivider: i < menuSnapshots.length - 1,
                        ),
                      ),
                  if (origin?.subtleNote != null) ...[
                    const SizedBox(height: 18),
                    Text(
                      origin!.subtleNote!,
                      key: const Key('dashboard_seed_note'),
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontSize: 11.5,
                        color: AppColors.muted,
                      ),
                    ),
                  ],
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

class _CompactMetric extends StatelessWidget {
  const _CompactMetric({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: theme.textTheme.bodySmall?.copyWith(fontSize: 11)),
        const SizedBox(height: 2),
        Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.titleMedium?.copyWith(fontSize: 14.5),
        ),
      ],
    );
  }
}

class _ShortcutTile extends StatelessWidget {
  const _ShortcutTile({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppRadius.card),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(AppRadius.card),
          border: Border.all(color: AppColors.line),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 19, color: AppColors.accent),
            const SizedBox(height: 6),
            Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.titleMedium?.copyWith(fontSize: 13.5),
            ),
            const SizedBox(height: 2),
            Text(
              subtitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(fontSize: 11),
            ),
          ],
        ),
      ),
    );
  }
}
