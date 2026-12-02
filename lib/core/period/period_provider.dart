import 'package:allamanda_hpp/core/theme/app_colors.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Canonical Indonesian month names (1-indexed: 1 = Januari .. 12 = Desember).
const List<String> _indonesianMonths = <String>[
  'Januari',
  'Februari',
  'Maret',
  'April',
  'Mei',
  'Juni',
  'Juli',
  'Agustus',
  'September',
  'Oktober',
  'November',
  'Desember',
];

/// Normalizes any [DateTime] to the 1st day of its month (local date, time 00:00).
DateTime normalizePeriod(DateTime dt) => DateTime(dt.year, dt.month, 1);

/// Formats a normalized period as SQL `YYYY-MM-01`.
String formatPeriodSql(DateTime dt) {
  final normalized = normalizePeriod(dt);
  final year = normalized.year.toString().padLeft(4, '0');
  final month = normalized.month.toString().padLeft(2, '0');
  return '$year-$month-01';
}

/// Short Indonesian month names for compact timestamps and chart axes.
const List<String> _indonesianMonthsShort = <String>[
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'Mei',
  'Jun',
  'Jul',
  'Agu',
  'Sep',
  'Okt',
  'Nov',
  'Des',
];

/// Formats a normalized period for Indonesian UI, e.g. `Desember 2026`.
String formatPeriodIndonesian(DateTime dt) {
  final normalized = normalizePeriod(dt);
  return '${_indonesianMonths[normalized.month - 1]} ${normalized.year}';
}

/// Formats a normalized period compactly for chart axes, e.g. `Des 26`.
String formatPeriodShortIndonesian(DateTime dt) {
  final normalized = normalizePeriod(dt);
  final yr = (normalized.year % 100).toString().padLeft(2, '0');
  return '${_indonesianMonthsShort[normalized.month - 1]} $yr';
}

/// Formats a local timestamp cleanly without locale initialization dependencies,
/// e.g. `2 Des 2026, 15:20`.
String formatTimestampIndonesian(DateTime dt) {
  final local = dt.toLocal();
  final hh = local.hour.toString().padLeft(2, '0');
  final mm = local.minute.toString().padLeft(2, '0');
  return '${local.day} ${_indonesianMonthsShort[local.month - 1]} ${local.year}, $hh:$mm';
}

/// Shared selected accounting period across Beranda (Readiness) and ABC screens.
final selectedPeriodProvider =
    NotifierProvider<SelectedPeriodController, DateTime>(
  SelectedPeriodController.new,
);

class SelectedPeriodController extends Notifier<DateTime> {
  @override
  DateTime build() => normalizePeriod(DateTime.now());

  void previousMonth() {
    state = DateTime(state.year, state.month - 1, 1);
  }

  void nextMonth() {
    state = DateTime(state.year, state.month + 1, 1);
  }

  void setPeriod(DateTime period) {
    state = normalizePeriod(period);
  }
}

/// Editorial month switcher bar (`‹ Desember 2026 ›`) matching `.pb` with >= 44 px touch targets.
class PeriodSelectorBar extends ConsumerWidget {
  const PeriodSelectorBar({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final period = ref.watch(selectedPeriodProvider);
    final controller = ref.read(selectedPeriodProvider.notifier);
    final theme = Theme.of(context);

    return Container(
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.line),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
      child: Row(
        children: [
          IconButton(
            key: const Key('period_prev_button'),
            tooltip: 'Bulan sebelumnya',
            constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
            onPressed: controller.previousMonth,
            icon: const Icon(
              Icons.chevron_left,
              size: 20,
              color: AppColors.ink,
            ),
          ),
          Expanded(
            child: Text(
              formatPeriodIndonesian(period),
              key: const Key('period_label'),
              textAlign: TextAlign.center,
              style: theme.textTheme.titleMedium?.copyWith(
                fontSize: 14,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          IconButton(
            key: const Key('period_next_button'),
            tooltip: 'Bulan berikutnya',
            constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
            onPressed: controller.nextMonth,
            icon: const Icon(
              Icons.chevron_right,
              size: 20,
              color: AppColors.ink,
            ),
          ),
        ],
      ),
    );
  }
}
