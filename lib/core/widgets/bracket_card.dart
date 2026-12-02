import 'package:allamanda_hpp/core/theme/app_colors.dart';
import 'package:flutter/material.dart';

/// Signature editorial highlight box with 1.5 px orange L-brackets at top-left (56% × 60%)
/// and bottom-right (56% × 60%), matching the Allamanda HTML UI reference (`.bk`).
class BracketCard extends StatelessWidget {
  const BracketCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.bracketLength,
    this.backgroundColor = AppColors.background,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;

  /// Optional fixed corner length; when null, scales proportionally (56% W × 60% H) like `.bk`.
  final double? bracketLength;
  final Color backgroundColor;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      foregroundPainter: _CornerBracketPainter(
        color: AppColors.accent,
        strokeWidth: 1.5,
        fixedLength: bracketLength,
        radius: AppRadius.bracket,
      ),
      child: Container(
        width: double.infinity,
        color: backgroundColor,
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
    required this.fixedLength,
    required this.radius,
  });

  final Color color;
  final double strokeWidth;
  final double? fixedLength;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = strokeWidth
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.square;

    final inset = strokeWidth / 2;
    final wLen = fixedLength ?? (size.width * 0.56);
    final hLen = fixedLength ?? (size.height * 0.60);
    final r = radius.clamp(0.0, size.height / 2);

    // Top-left orange bracket
    final topLeft = Path()
      ..moveTo(inset, inset + hLen)
      ..lineTo(inset, inset + r)
      ..quadraticBezierTo(inset, inset, inset + r, inset)
      ..lineTo(inset + wLen, inset);

    // Bottom-right orange bracket
    final right = size.width - inset;
    final bottom = size.height - inset;
    final bottomRight = Path()
      ..moveTo(right - wLen, bottom)
      ..lineTo(right - r, bottom)
      ..quadraticBezierTo(right, bottom, right, bottom - r)
      ..lineTo(right, bottom - hLen);

    canvas.drawPath(topLeft, paint);
    canvas.drawPath(bottomRight, paint);
  }

  @override
  bool shouldRepaint(covariant _CornerBracketPainter oldDelegate) {
    return oldDelegate.color != color ||
        oldDelegate.strokeWidth != strokeWidth ||
        oldDelegate.fixedLength != fixedLength ||
        oldDelegate.radius != radius;
  }
}
