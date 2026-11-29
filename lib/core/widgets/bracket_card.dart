import 'package:allamanda_hpp/core/theme/app_colors.dart';
import 'package:flutter/material.dart';

/// Signature editorial card with 1.5 px orange brackets at top-left and bottom-right.
class BracketCard extends StatelessWidget {
  const BracketCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(20),
    this.bracketLength = 16,
    this.backgroundColor = AppColors.background,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final double bracketLength;
  final Color backgroundColor;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      foregroundPainter: _CornerBracketPainter(
        color: AppColors.accent,
        strokeWidth: 1.5,
        bracketLength: bracketLength,
        radius: AppRadius.card,
      ),
      child: Container(
        width: double.infinity,
        decoration: BoxDecoration(
          color: backgroundColor,
          borderRadius: BorderRadius.circular(AppRadius.card),
          border: Border.all(color: AppColors.line),
        ),
        padding: padding,
        child: child,
      ),
    );
  }
}

class _CornerBracketPainter extends CustomPainter {
  const _CornerBracketPainter({
    required this.color,
    required this.strokeWidth,
    required this.bracketLength,
    required this.radius,
  });

  final Color color;
  final double strokeWidth;
  final double bracketLength;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = strokeWidth
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.square;

    final inset = strokeWidth / 2;
    final len = bracketLength;
    final r = radius;

    // Top-left orange bracket
    final topLeft = Path()
      ..moveTo(inset, inset + len)
      ..lineTo(inset, inset + r)
      ..quadraticBezierTo(inset, inset, inset + r, inset)
      ..lineTo(inset + len, inset);

    // Bottom-right orange bracket
    final right = size.width - inset;
    final bottom = size.height - inset;
    final bottomRight = Path()
      ..moveTo(right - len, bottom)
      ..lineTo(right - r, bottom)
      ..quadraticBezierTo(right, bottom, right, bottom - r)
      ..lineTo(right, bottom - len);

    canvas.drawPath(topLeft, paint);
    canvas.drawPath(bottomRight, paint);
  }

  @override
  bool shouldRepaint(covariant _CornerBracketPainter oldDelegate) {
    return oldDelegate.color != color ||
        oldDelegate.strokeWidth != strokeWidth ||
        oldDelegate.bracketLength != bracketLength ||
        oldDelegate.radius != radius;
  }
}
