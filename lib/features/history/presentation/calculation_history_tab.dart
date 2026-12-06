import 'package:allamanda_hpp/core/errors/app_failure.dart';
import 'package:allamanda_hpp/core/formatters/currency_formatter.dart';
import 'package:allamanda_hpp/core/period/period_provider.dart';
import 'package:allamanda_hpp/core/router/app_router.dart';
import 'package:allamanda_hpp/core/theme/app_colors.dart';
import 'package:allamanda_hpp/core/widgets/editorial_primitives.dart';
import 'package:allamanda_hpp/core/widgets/editorial_selector.dart';
import 'package:allamanda_hpp/core/widgets/state_views.dart';
import 'package:allamanda_hpp/core/widgets/status_badge.dart';
import 'package:allamanda_hpp/features/history/domain/calculation_history_models.dart';
import 'package:allamanda_hpp/features/history/presentation/history_providers.dart';
import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

/// Filter scope for the immutable HPP calculation history tab (`US-602`).
enum HistoryScope { periodOnly, allPeriods }

/// Sub-tab inside Tab 5 (`Laporan`): Immutable HPP calculation snapshots (`US-602`).
class CalculationHistoryTab extends ConsumerStatefulWidget {
  const CalculationHistoryTab({super.key});

  @override
  ConsumerState<CalculationHistoryTab> createState() =>
      _CalculationHistoryTabState();
}

class _CalculationHistoryTabState extends ConsumerState<CalculationHistoryTab> {
  HistoryScope _scope = HistoryScope.periodOnly;
  String? _selectedProductKey;

  @override
  Widget build(BuildContext context) {
    final recordsAsync = _scope == HistoryScope.periodOnly
        ? ref.watch(periodCalculationsProvider)
        : ref.watch(allCalculationsProvider);
    final theme = Theme.of(context);

    return RefreshIndicator(
      color: AppColors.accent,
      onRefresh: () async {
        ref.invalidate(periodCalculationsProvider);
        ref.invalidate(allCalculationsProvider);
      },
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
        children: [
          Row(
            children: [
              Expanded(
                child: _ScopePill(
                  key: const Key('history_scope_period'),
                  label: 'Periode Ini',
                  selected: _scope == HistoryScope.periodOnly,
                  onTap: () => setState(() {
                    _scope = HistoryScope.periodOnly;
                    _selectedProductKey = null;
                  }),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _ScopePill(
                  key: const Key('history_scope_all'),
                  label: 'Semua Periode',
                  selected: _scope == HistoryScope.allPeriods,
                  onTap: () => setState(() {
                    _scope = HistoryScope.allPeriods;
                    _selectedProductKey = null;
                  }),
                ),
              ),
            ],
          ),
          if (_scope == HistoryScope.periodOnly) ...[
            const SizedBox(height: 12),
            const PeriodSelectorBar(),
          ],
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: AppColors.line),
            ),
            child: Row(
              children: [
                const Icon(Icons.lock_outline, size: 16, color: AppColors.ink),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Riwayat HPP bersifat permanen dan terkunci. Perubahan harga bahan '
                    'di masa depan tidak akan mengubah angka yang sudah disimpan.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: AppColors.ink,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          recordsAsync.when(
            loading: () => const AppLoadingView(
              message: 'Memuat riwayat perhitungan dari server...',
            ),
            error: (error, _) {
              final failure = AppErrorMapper.map(error);
              return AppErrorView(
                message: failure.message,
                actionHint: failure.actionHint,
                onRetry: () {
                  ref.invalidate(periodCalculationsProvider);
                  ref.invalidate(allCalculationsProvider);
                },
              );
            },
            data: (records) {
              if (records.isEmpty) {
                return AppEmptyView(
                  icon: Icons.history_outlined,
                  title: _scope == HistoryScope.periodOnly
                      ? 'Belum ada riwayat di periode ini'
                      : 'Belum ada riwayat perhitungan',
                  description:
                      'Hitung HPP menu lalu simpan rekomendasi harga jual untuk '
                      'mencatat snapshot permanen.',
                  actionLabel: 'Hitung HPP',
                  onAction: () => context.push(AppRoutes.hppCalculation()),
                );
              }

              // Distinct menu options for optional filter
              final productOptions = <String, String>{};
              for (final r in records) {
                productOptions.putIfAbsent(r.productGroupKey, () => r.productName);
              }
              final effectiveFilter = productOptions.containsKey(_selectedProductKey)
                  ? _selectedProductKey
                  : null;
              final filtered = effectiveFilter == null
                  ? records
                  : records
                      .where((r) => r.productGroupKey == effectiveFilter)
                      .toList(growable: false);

              final revisions = computeRevisionInfo(records);

              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (productOptions.length > 1) ...[
                    EditorialSelectorField<String?>(
                      key: const Key('history_product_filter'),
                      value: effectiveFilter,
                      labelText: 'Filter Menu',
                      sheetTitle: 'Filter Riwayat HPP per Menu',
                      leadingIcon: Icons.tune_rounded,
                      searchHint: 'Cari nama menu...',
                      compact: true,
                      options: [
                        const EditorialOption<String?>(
                          value: null,
                          label: 'Semua menu',
                        ),
                        for (final entry in productOptions.entries)
                          EditorialOption<String?>(
                            value: entry.key,
                            label: entry.value,
                          ),
                      ],
                      onChanged: (value) =>
                          setState(() => _selectedProductKey = value),
                    ),
                    const SizedBox(height: 14),
                  ],
                  SectionMicroLabel(
                    '${filtered.length} riwayat tersimpan',
                  ),
                  const SizedBox(height: 6),
                  for (var i = 0; i < filtered.length; i++)
                    _HistoryRow(
                      record: filtered[i],
                      revision: revisions[filtered[i].id],
                      showPeriod: _scope == HistoryScope.allPeriods,
                      showDivider: i < filtered.length - 1,
                      onTap: () => context.push(
                        AppRoutes.calculationDetail(filtered[i].id),
                      ),
                    ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

class _HistoryRow extends StatelessWidget {
  const _HistoryRow({
    required this.record,
    required this.revision,
    required this.showPeriod,
    required this.showDivider,
    required this.onTap,
  });

  final CalculationRecord record;
  final CalculationRevisionInfo? revision;
  final bool showPeriod;
  final bool showDivider;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final pctText = CurrencyFormatter.formatDecimal(
      record.pricingPercent,
      maxFractionDigits: 1,
    );

    return InkWell(
      key: Key('history_item_${record.id}'),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(
          border: showDivider
              ? const Border(bottom: BorderSide(color: AppColors.line))
              : null,
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        record.productName,
                        style: theme.textTheme.titleMedium,
                      ),
                      if (revision != null && revision!.hasMultipleRevisions)
                        StatusBadge.inactive(
                          label: 'Revisi #${revision!.revisionNumber}',
                        ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${record.pricingMethod.label} $pctText% · '
                    '${showPeriod ? '${formatPeriodIndonesian(record.period)} · ' : ''}'
                    '${formatTimestampIndonesian(record.calculatedAt)}',
                    style: theme.textTheme.bodySmall,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  CurrencyFormatter.formatRupiah(record.suggestedPrice),
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: AppColors.accent,
                    fontWeight: FontWeight.w600,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'HPP ${CurrencyFormatter.formatRupiah(record.unitCost)}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: AppColors.ink,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
            const SizedBox(width: 4),
            const Padding(
              padding: EdgeInsets.only(top: 2),
              child: Icon(
                Icons.chevron_right,
                size: 18,
                color: AppColors.muted,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ScopePill extends StatelessWidget {
  const _ScopePill({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(AppRadius.button),
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 40),
        child: Container(
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: selected ? AppColors.ink : AppColors.background,
            borderRadius: BorderRadius.circular(AppRadius.button),
            border: Border.all(
              color: selected ? AppColors.ink : AppColors.line,
            ),
          ),
          child: Text(
            label,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: selected ? AppColors.background : AppColors.ink,
                  fontWeight: FontWeight.w500,
                ),
          ),
        ),
      ),
    );
  }
}

/// Share formatter used in calculation detail & history cards.
String formatComponentShare(Decimal part, Decimal total) {
  if (total <= Decimal.zero) return '0%';
  final pct = (part / total).toDecimal(scaleOnInfinitePrecision: 4) *
      Decimal.fromInt(100);
  return '${CurrencyFormatter.formatDecimal(pct, maxFractionDigits: 1)}%';
}
