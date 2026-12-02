import 'package:allamanda_hpp/core/theme/app_colors.dart';
import 'package:flutter/material.dart';

/// Compact editorial outlined status badge matching `.bd` in the HTML UI reference.
class StatusBadge extends StatelessWidget {
  const StatusBadge({
    super.key,
    required this.label,
    required this.foregroundColor,
    required this.backgroundColor,
    this.borderColor,
  });

  factory StatusBadge.estimate({Key? key, String label = 'Estimasi'}) {
    return StatusBadge(
      key: key,
      label: label,
      foregroundColor: AppColors.warning,
      backgroundColor: AppColors.background,
      borderColor: AppColors.warning,
    );
  }

  factory StatusBadge.actual({Key? key, String label = 'Aktual'}) {
    return StatusBadge(
      key: key,
      label: label,
      foregroundColor: AppColors.success,
      backgroundColor: AppColors.background,
      borderColor: AppColors.success,
    );
  }

  factory StatusBadge.ready({Key? key, String label = 'Siap'}) {
    return StatusBadge(
      key: key,
      label: label,
      foregroundColor: AppColors.success,
      backgroundColor: AppColors.background,
      borderColor: AppColors.success,
    );
  }

  factory StatusBadge.missing({Key? key, String label = 'Belum lengkap'}) {
    return StatusBadge(
      key: key,
      label: label,
      foregroundColor: AppColors.danger,
      backgroundColor: AppColors.background,
      borderColor: AppColors.danger,
    );
  }

  factory StatusBadge.overhead({Key? key, String label = 'Overhead'}) {
    return StatusBadge(
      key: key,
      label: label,
      foregroundColor: AppColors.accent,
      backgroundColor: AppColors.background,
      borderColor: AppColors.accent,
    );
  }

  factory StatusBadge.labor({Key? key, String label = 'Tenaga Kerja'}) {
    return StatusBadge(
      key: key,
      label: label,
      foregroundColor: AppColors.ink,
      backgroundColor: AppColors.background,
      borderColor: AppColors.ink,
    );
  }

  factory StatusBadge.active({Key? key, String label = 'Aktif'}) {
    return StatusBadge(
      key: key,
      label: label,
      foregroundColor: AppColors.ink,
      backgroundColor: AppColors.background,
      borderColor: AppColors.ink,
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
              fontWeight: FontWeight.w600,
              fontSize: 10.5,
              height: 1.2,
            ),
      ),
    );
  }
}
