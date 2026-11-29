import 'dart:math' as math;

import 'package:allamanda_hpp/core/theme/app_colors.dart';
import 'package:flutter/material.dart';

/// Signature editorial statistic ring with light-gray track, orange arc, and top star accent.
class StatRing extends StatelessWidget {
  const StatRing({
    super.key,
    required this.valueText,
    required this.label,
    required this.progress,
    this.size = 92,
  });

  final String valueText;
  final String label;

  /// Visual fill fraction clamped between `0.0` and `1.0`.
  final double progress;
  final double size;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final clamped = progress.clamp(0.0, 1.0);

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const CustomPaint(
          size: Size(10, 10),
          painter: _FourPointStarPainter(color: AppColors.accent),
        ),
        const SizedBox(height: 6),
        SizedBox(
          width: size,
          height: size,
          child: CustomPaint(
            painter: _RingPainter(
              progress: clamped,
              trackColor: AppColors.line,
              progressColor: AppColors.accent,
              strokeWidth: 4,
            ),
            child: Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    valueText,
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w300,
                      color: AppColors.ink,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          label,
          textAlign: TextAlign.center,
          style: theme.textTheme.bodySmall,
        ),
      ],
    );
  }
}

class _RingPainter extends CustomPainter {
  const _RingPainter({
    required this.progress,
    required this.trackColor,
    required this.progressColor,
    required this.strokeWidth,
  });

  final double progress;
  final Color trackColor;
  final Color progressColor;
  final double strokeWidth;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (math.min(size.width, size.height) - strokeWidth) / 2;

    final trackPaint = Paint()
      ..color = trackColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth;

    final progressPaint = Paint()
      ..color = progressColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;

    canvas.drawCircle(center, radius, trackPaint);
    if (progress > 0) {
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        -math.pi / 2,
        2 * math.pi * progress,
        false,
        progressPaint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _RingPainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.trackColor != trackColor ||
        oldDelegate.progressColor != progressColor ||
        oldDelegate.strokeWidth != strokeWidth;
  }
}

class _FourPointStarPainter extends CustomPainter {
  const _FourPointStarPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.fill;

    final cx = size.width / 2;
    final cy = size.height / 2;
    final r = size.width / 2;
    final inner = r * 0.28;

    final path = Path()
      ..moveTo(cx, cy - r)
      ..quadraticBezierTo(cx + inner, cy - inner, cx + r, cy)
      ..quadraticBezierTo(cx + inner, cy + inner, cx, cy + r)
      ..quadraticBezierTo(cx - inner, cy + inner, cx - r, cy)
      ..quadraticBezierTo(cx - inner, cy - inner, cx, cy - r)
      ..close();

    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _FourPointStarPainter oldDelegate) =>
      oldDelegate.color != color;
}
