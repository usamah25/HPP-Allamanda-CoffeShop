import 'package:allamanda_hpp/core/theme/app_colors.dart';
import 'package:flutter/material.dart';

/// Uppercase editorial micro-label matching `.lb` (`10.5px`, `letterSpacing: 0.85`).
class SectionMicroLabel extends StatelessWidget {
  const SectionMicroLabel(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text.toUpperCase(),
      style: Theme.of(context).textTheme.labelSmall,
    );
  }
}

/// Full-width hairline-separated key-value row matching `.ln` in the HTML UI reference.
class KeyValueLine extends StatelessWidget {
  const KeyValueLine({
    super.key,
    required this.label,
    required this.value,
    this.subtitle,
    this.trailingDetail,
    this.valueColor,
    this.showDivider = true,
  });

  final String label;
  final String value;
  final String? subtitle;
  final String? trailingDetail;
  final Color? valueColor;
  final bool showDivider;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 10),
      decoration: BoxDecoration(
        border: showDivider
            ? const Border(bottom: BorderSide(color: AppColors.line))
            : null,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: subtitle != null ? AppColors.ink : AppColors.muted,
                    fontWeight:
                        subtitle != null ? FontWeight.w500 : FontWeight.w400,
                  ),
                ),
                if (subtitle != null) ...[
                  const SizedBox(height: 2),
                  Text(subtitle!, style: theme.textTheme.bodySmall),
                ],
              ],
            ),
          ),
          const SizedBox(width: 12),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                value,
                style: theme.textTheme.titleMedium?.copyWith(
                  color: valueColor ?? AppColors.ink,
                ),
              ),
              if (trailingDetail != null) ...[
                const SizedBox(height: 1),
                Text(trailingDetail!, style: theme.textTheme.bodySmall),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

/// Horizontal 5 px editorial progress bar matching `.bar` in the HTML UI reference.
class EditorialProgressBar extends StatelessWidget {
  const EditorialProgressBar({
    super.key,
    required this.progress,
    this.color = AppColors.accent,
  });

  /// Visual progress fraction clamped between `0.0` and `1.0`.
  final double progress;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final clamped = progress.clamp(0.0, 1.0);
    return ClipRRect(
      borderRadius: BorderRadius.circular(9),
      child: SizedBox(
        height: 5,
        width: double.infinity,
        child: Stack(
          children: [
            const ColoredBox(
              color: Color(0xFFEEEEEE),
              child: SizedBox.expand(),
            ),
            FractionallySizedBox(
              widthFactor: clamped,
              child: ColoredBox(
                color: color,
                child: const SizedBox.expand(),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Solid 26 × 26 circular status icon matching `.st` (`done` green, `missing` red, `warning` amber).
class EditorialStatusCircle extends StatelessWidget {
  const EditorialStatusCircle({
    super.key,
    required this.color,
    required this.icon,
  });

  factory EditorialStatusCircle.done() => const EditorialStatusCircle(
        color: AppColors.success,
        icon: Icons.check,
      );

  factory EditorialStatusCircle.missing() => const EditorialStatusCircle(
        color: AppColors.danger,
        icon: Icons.priority_high,
      );

  factory EditorialStatusCircle.warning() => const EditorialStatusCircle(
        color: AppColors.warning,
        icon: Icons.priority_high,
      );

  final Color color;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 26,
      height: 26,
      decoration: BoxDecoration(
        color: color,
        shape: BoxShape.circle,
      ),
      alignment: Alignment.center,
      child: Icon(icon, size: 15, color: AppColors.background),
    );
  }
}

/// Editorial 34 × 34 bordered back button inside a >= 44 px tap target matching `.bt2`.
class EditorialBackButton extends StatelessWidget {
  const EditorialBackButton({super.key, this.onPressed});

  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: MaterialLocalizations.of(context).backButtonTooltip,
      constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
      onPressed: onPressed ?? () => Navigator.of(context).maybePop(),
      icon: Container(
        width: 34,
        height: 34,
        decoration: BoxDecoration(
          color: AppColors.background,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: AppColors.line),
        ),
        alignment: Alignment.center,
        child: const Icon(
          Icons.chevron_left,
          size: 20,
          color: AppColors.ink,
        ),
      ),
    );
  }
}
