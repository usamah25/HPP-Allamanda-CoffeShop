import 'package:flutter/material.dart';

/// Final editorial color tokens from `docs/05-UI-GUIDE.md`.
///
/// Do not replace with dark themes, dominant pastels, or alternate palettes.
abstract final class AppColors {
  static const Color accent = Color(0xFFF26A1B);
  static const Color ink = Color(0xFF111111);
  static const Color muted = Color(0xFF777777);
  static const Color line = Color(0xFFEBEBEB);
  static const Color surface = Color(0xFFF6F6F6);
  static const Color background = Color(0xFFFFFFFF);

  static const Color danger = Color(0xFFC62828);
  static const Color dangerSurface = Color(0xFFFDECEC);
  static const Color success = Color(0xFF1B5E20);
  static const Color successSurface = Color(0xFFEDF7EE);
  static const Color warning = Color(0xFFB45309);
  static const Color warningSurface = Color(0xFFFFF7ED);
}

abstract final class AppRadius {
  static const double button = 5;
  static const double input = 8;
  static const double card = 10;
}

abstract final class AppSpacing {
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 16;
  static const double lg = 24;
  static const double xl = 32;
}
