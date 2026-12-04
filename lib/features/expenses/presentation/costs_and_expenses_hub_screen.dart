import 'package:allamanda_hpp/core/theme/app_colors.dart';
import 'package:allamanda_hpp/features/abc_inputs/presentation/production_volumes_screen.dart';
import 'package:allamanda_hpp/features/expenses/presentation/expenses_overview_tab.dart';
import 'package:flutter/material.dart';

/// Sub-sections of Tab 4 (`Biaya` / `/abc`).
enum CostsHubSegment { expenses, production }

/// Tab 4 container uniting daily Operational Expenses (`Pengeluaran`) and
/// simple monthly Production Volume (`Produksi`) — zero accounting jargon.
class CostsAndExpensesHubScreen extends StatefulWidget {
  const CostsAndExpensesHubScreen({
    super.key,
    this.initialSegment = CostsHubSegment.expenses,
    this.initialCategoryFilter,
  });

  final CostsHubSegment initialSegment;
  final String? initialCategoryFilter;

  @override
  State<CostsAndExpensesHubScreen> createState() =>
      _CostsAndExpensesHubScreenState();
}

class _CostsAndExpensesHubScreenState extends State<CostsAndExpensesHubScreen> {
  late CostsHubSegment _segment;

  @override
  void initState() {
    super.initState();
    _segment = widget.initialSegment;
  }

  @override
  void didUpdateWidget(covariant CostsAndExpensesHubScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialSegment != widget.initialSegment) {
      _segment = widget.initialSegment;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 10),
          child: Row(
            children: [
              Expanded(
                child: _SegmentPill(
                  key: const Key('costs_segment_expenses'),
                  label: 'Pengeluaran',
                  selected: _segment == CostsHubSegment.expenses,
                  onTap: () =>
                      setState(() => _segment = CostsHubSegment.expenses),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _SegmentPill(
                  key: const Key('costs_segment_production'),
                  label: 'Produksi Bulanan',
                  selected: _segment == CostsHubSegment.production,
                  onTap: () =>
                      setState(() => _segment = CostsHubSegment.production),
                ),
              ),
            ],
          ),
        ),
        const Divider(height: 1),
        Expanded(
          child: _segment == CostsHubSegment.expenses
              ? ExpensesOverviewTab(
                  initialCategoryFilter: widget.initialCategoryFilter,
                )
              : const ProductionVolumesScreen(embedded: true),
        ),
      ],
    );
  }
}

class _SegmentPill extends StatelessWidget {
  const _SegmentPill({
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
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            color: selected ? AppColors.ink : AppColors.background,
            borderRadius: BorderRadius.circular(AppRadius.button),
            border: Border.all(
              color: selected ? AppColors.ink : AppColors.line,
            ),
          ),
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: selected ? AppColors.background : AppColors.ink,
                  fontWeight: FontWeight.w500,
                ),
          ),
        ),
      ),
    );
  }
}
