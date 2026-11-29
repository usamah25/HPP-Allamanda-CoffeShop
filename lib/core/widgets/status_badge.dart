import 'package:allamanda_hpp/core/theme/app_colors.dart';
import 'package:flutter/material.dart';

/// Compact editorial status badge for Estimate/Actual and Active/Archived states.
class StatusBadge extends StatelessWidget {
  const StatusBadge({
    super.key,
    required this.label,
    required this.foregroundColor,
    required this.backgroundColor,
    this.borderColor,
  });

  factory StatusBadge.estimate({Key? key}) {
    return StatusBadge(
      key: key,
      label: 'Estimasi',
      foregroundColor: AppColors.warning,
      backgroundColor: AppColors.warningSurface,
      borderColor: AppColors.warning.withValues(alpha: 0.35),
    );
  }

  factory StatusBadge.actual({Key? key}) {
    return StatusBadge(
      key: key,
      label: 'Aktual',
      foregroundColor: AppColors.success,
      backgroundColor: AppColors.successSurface,
      borderColor: AppColors.success.withValues(alpha: 0.35),
    );
  }

  factory StatusBadge.active({Key? key}) {
    return StatusBadge(
      key: key,
      label: 'Aktif',
      foregroundColor: AppColors.ink,
      backgroundColor: AppColors.surface,
      borderColor: AppColors.line,
    );
  }

  factory StatusBadge.inactive({Key? key, String label = 'Nonaktif'}) {
    return StatusBadge(
      key: key,
      label: label,
      foregroundColor: AppColors.muted,
      backgroundColor: AppColors.surface,
      borderColor: AppColors.line,
    );
  }

  final String label;
  final Color foregroundColor;
  final Color backgroundColor;
  final Color? borderColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: borderColor ?? Colors.transparent),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: foregroundColor,
              fontWeight: FontWeight.w500,
              fontSize: 11,
            ),
      ),
    );
  }
}
