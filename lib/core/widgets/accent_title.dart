import 'package:allamanda_hpp/core/theme/app_colors.dart';
import 'package:flutter/material.dart';

/// Editorial heading (`fontWeight: 300`) that highlights one key word in `#F26A1B` (`w500`).
class AccentTitle extends StatelessWidget {
  const AccentTitle({
    super.key,
    required this.prefix,
    required this.accentWord,
    this.suffix = '',
    this.style,
  });

  final String prefix;
  final String accentWord;
  final String suffix;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    final baseStyle = style ?? Theme.of(context).textTheme.headlineMedium;

    return Text.rich(
      TextSpan(
        style: baseStyle,
        children: [
          if (prefix.isNotEmpty) TextSpan(text: prefix),
          TextSpan(
            text: accentWord,
            style: baseStyle?.copyWith(
              color: AppColors.accent,
              fontWeight: FontWeight.w500,
            ),
          ),
          if (suffix.isNotEmpty) TextSpan(text: suffix),
        ],
      ),
    );
  }
}
