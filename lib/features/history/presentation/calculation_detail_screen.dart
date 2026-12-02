import 'package:allamanda_hpp/core/errors/app_failure.dart';
import 'package:allamanda_hpp/core/formatters/currency_formatter.dart';
import 'package:allamanda_hpp/core/period/period_provider.dart';
import 'package:allamanda_hpp/core/theme/app_colors.dart';
import 'package:allamanda_hpp/core/widgets/accent_title.dart';
import 'package:allamanda_hpp/core/widgets/bracket_card.dart';
import 'package:allamanda_hpp/core/widgets/editorial_primitives.dart';
import 'package:allamanda_hpp/core/widgets/state_views.dart';
import 'package:allamanda_hpp/core/widgets/status_badge.dart';
import 'package:allamanda_hpp/features/calculation/presentation/hpp_calculation_screen.dart';
import 'package:allamanda_hpp/features/history/domain/calculation_history_models.dart';
import 'package:allamanda_hpp/features/history/presentation/calculation_history_tab.dart';
import 'package:allamanda_hpp/features/history/presentation/history_providers.dart';
import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Read-only detail view of one immutable saved calculation snapshot (`US-602`).
///
/// Intentionally exposes ZERO edit or delete controls — snapshots are permanent audit records.
class CalculationDetailScreen extends ConsumerWidget {
  const CalculationDetailScreen({
    super.key,
    required this.calculationId,
  });

  final String calculationId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final recordAsync = ref.watch(calculationDetailProvider(calculationId));

    return Scaffold(
      appBar: AppBar(
        leading: const EditorialBackButton(),
        title: const Text('Detail Riwayat HPP'),
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(1),
          child: Divider(height: 1),
        ),
      ),
      body: recordAsync.when(
        loading: () => const AppLoadingView(
          message: 'Memuat rincian snapshot riwayat...',
        ),
        error: (error, _) {
          final failure = AppErrorMapper.map(error);
          return AppErrorView(
            message: failure.message,
            actionHint: failure.actionHint,
            onRetry: () =>
                ref.invalidate(calculationDetailProvider(calculationId)),
          );
        },
        data: (record) => _CalculationDetailBody(record: record),
      ),
    );
  }
}

String _rp(Decimal v) => CurrencyFormatter.formatRupiah(v);

String _num(Decimal v, {int digits = 4}) =>
    CurrencyFormatter.formatDecimal(v, maxFractionDigits: digits);

class _CalculationDetailBody extends StatelessWidget {
  const _CalculationDetailBody({required this.record});

  final CalculationRecord record;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final pctLabel = CurrencyFormatter.formatDecimal(
      record.pricingPercent,
      maxFractionDigits: 2,
    );
    final marginLabel = CurrencyFormatter.formatDecimal(
      record.actualMarginPct,
      maxFractionDigits: 1,
    );

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
      children: [
        AccentTitle(prefix: '', accentWord: record.productName),
        const SizedBox(height: 6),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            StatusBadge.active(label: 'Riwayat Permanen'),
            StatusBadge.inactive(label: record.capacityMode.label),
            StatusBadge.inactive(
              label: 'Versi rumus ${record.formulaVersion}',
            ),
          ],
        ),
        const SizedBox(height: 16),
        BracketCard(
          padding: const EdgeInsets.all(20),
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
                        const SectionMicroLabel('HPP tersimpan'),
                        const SizedBox(height: 4),
                        Text(
                          _rp(record.unitCost),
                          key: const Key('detail_unit_cost'),
                          style: theme.textTheme.displayMedium?.copyWith(
                            color: AppColors.ink,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        const SectionMicroLabel('Harga jual'),
                        const SizedBox(height: 4),
                        Text(
                          _rp(record.suggestedPrice),
                          key: const Key('detail_suggested_price'),
                          style: theme.textTheme.displayMedium?.copyWith(
                            color: AppColors.accent,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              const Divider(height: 1),
              const SizedBox(height: 10),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Laba ${_rp(record.profitPerUnit)} / unit',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: AppColors.success,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  Text(
                    'Margin aktual $marginLabel%',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: AppColors.ink,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        if (record.warnings.isNotEmpty) ...[
          const SizedBox(height: 12),
          for (final warning in record.warnings)
            Container(
              width: double.infinity,
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: AppColors.warningSurface,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: AppColors.warningBorder),
              ),
              child: Text(
                warning,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: AppColors.warningText,
                ),
              ),
            ),
        ],
        const SizedBox(height: 20),
        const SectionMicroLabel('Metadata snapshot'),
        const SizedBox(height: 4),
        KeyValueLine(
          label: 'Periode akuntansi',
          value: formatPeriodIndonesian(record.period),
        ),
        KeyValueLine(
          label: 'Waktu simpan',
          value: formatTimestampIndonesian(record.calculatedAt),
        ),
        KeyValueLine(
          label: 'Hasil per batch',
          value: '${_num(record.yieldQty)} unit',
        ),
        KeyValueLine(
          label: 'Metode harga',
          value: '${record.pricingMethod.label} $pctLabel%',
        ),
        KeyValueLine(
          label: 'Harga sebelum bulat',
          value: CurrencyFormatter.formatRupiah(
            record.rawPrice,
            decimalDigits: record.rawPrice.isInteger ? 0 : 2,
          ),
        ),
        KeyValueLine(
          label: 'Kelipatan pembulatan',
          value: _rp(Decimal.fromInt(record.roundingStep)),
          showDivider: false,
        ),
        const SizedBox(height: 22),
        const SectionMicroLabel('Komponen biaya per batch'),
        const SizedBox(height: 4),
        KeyValueLine(
          key: const Key('detail_component_material'),
          label: 'Bahan baku',
          value: _rp(record.materialCost),
          trailingDetail: formatComponentShare(
            record.materialCost,
            record.totalCost,
          ),
        ),
        KeyValueLine(
          key: const Key('detail_component_labor'),
          label: 'Tenaga kerja',
          value: _rp(record.laborCost),
          trailingDetail: formatComponentShare(
            record.laborCost,
            record.totalCost,
          ),
        ),
        KeyValueLine(
          key: const Key('detail_component_overhead'),
          label: 'Overhead',
          value: _rp(record.overheadCost),
          trailingDetail: formatComponentShare(
            record.overheadCost,
            record.totalCost,
          ),
        ),
        KeyValueLine(
          label: 'Total biaya batch',
          value: _rp(record.totalCost),
          showDivider: false,
        ),
        if (record.ingredients.isNotEmpty) ...[
          const SizedBox(height: 22),
          const SectionMicroLabel('Rincian bahan baku tersimpan'),
          const SizedBox(height: 4),
          for (var i = 0; i < record.ingredients.length; i++)
            KeyValueLine(
              label: record.ingredients[i].ingredient,
              subtitle: describeIngredientLine(record.ingredients[i]),
              value: _rp(record.ingredients[i].cost),
              showDivider: i < record.ingredients.length - 1,
            ),
        ],
        if (record.laborLines.isNotEmpty) ...[
          const SizedBox(height: 22),
          const SectionMicroLabel('Rincian tenaga kerja tersimpan'),
          const SizedBox(height: 4),
          for (var i = 0; i < record.laborLines.length; i++)
            KeyValueLine(
              label: record.laborLines[i].activity,
              subtitle: describeActivityLine(record.laborLines[i]),
              value: _rp(record.laborLines[i].cost),
              showDivider: i < record.laborLines.length - 1,
            ),
        ],
        if (record.overheadLines.isNotEmpty) ...[
          const SizedBox(height: 22),
          const SectionMicroLabel('Rincian overhead tersimpan'),
          const SizedBox(height: 4),
          for (var i = 0; i < record.overheadLines.length; i++)
            KeyValueLine(
              label: record.overheadLines[i].activity,
              subtitle: describeActivityLine(record.overheadLines[i]),
              value: _rp(record.overheadLines[i].cost),
              showDivider: i < record.overheadLines.length - 1,
            ),
        ],
        const SizedBox(height: 20),
        Text(
          'Catatan: Snapshot ini disimpan oleh server PostgreSQL dan dikunci permanen. '
          'Angka tidak dapat diubah maupun dihapus agar jejak audit tetap utuh.',
          style: theme.textTheme.bodySmall,
        ),
      ],
    );
  }
}
