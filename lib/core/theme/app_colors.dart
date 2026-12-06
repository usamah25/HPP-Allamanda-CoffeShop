import 'package:flutter/material.dart';

/// Final editorial color tokens from `docs/05-UI-GUIDE.md` and HTML UI reference.
///
/// Do not replace with dark themes, dominant pastels, or alternate palettes.
abstract final class AppColors {
  static const Color accent = Color(0xFFF26A1B);
  static const Color accentSurface = Color(0xFFFFF5EF);
  static const Color ink = Color(0xFF111111);
  static const Color muted = Color(0xFF777777);
  static const Color navInactive = Color(0xFF9A9A9A);
  static const Color inactive = navInactive;
  static const Color line = Color(0xFFEBEBEB);
  static const Color surface = Color(0xFFF6F6F6);
  static const Color background = Color(0xFFFFFFFF);

  static const Color disabledBg = Color(0xFFD9D9D9);
  static const Color disabledFg = Color(0xFF8A8A8A);

  static const Color danger = Color(0xFFC0392B);
  static const Color dangerText = Color(0xFF8C2A20);
  static const Color dangerSurface = Color(0xFFFDECEA);
  static const Color dangerBorder = Color(0xFFF3C3BD);

  static const Color success = Color(0xFF2E7D4F);
  static const Color successSurface = Color(0xFFEDF7F1);

  static const Color warning = Color(0xFFB7791F);
  static const Color warningText = Color(0xFF7A5410);
  static const Color warningSurface = Color(0xFFFFF6E5);
  static const Color warningBorder = Color(0xFFF1D9A6);
}

abstract final class AppRadius {
  static const double button = 5;
  static const double input = 8;
  static const double card = 10;
  static const double bracket = 14;
}

abstract final class AppSpacing {
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 14;
  static const double lg = 20;
  static const double xl = 28;
}
