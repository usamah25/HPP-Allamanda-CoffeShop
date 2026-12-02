import 'package:allamanda_hpp/core/theme/app_colors.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Editorial light theme matching `docs/05-UI-GUIDE.md` and the Allamanda HTML UI reference.
abstract final class AppTheme {
  static ThemeData light({bool useGoogleFonts = true}) {
    final base = ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      scaffoldBackgroundColor: AppColors.background,
      colorScheme: const ColorScheme.light(
        primary: AppColors.ink,
        onPrimary: AppColors.background,
        secondary: AppColors.accent,
        onSecondary: AppColors.background,
        surface: AppColors.background,
        onSurface: AppColors.ink,
        error: AppColors.danger,
        onError: AppColors.background,
        outline: AppColors.line,
      ),
      dividerColor: AppColors.line,
    );

    final outfitBase = (useGoogleFonts
            ? GoogleFonts.outfitTextTheme(base.textTheme)
            : base.textTheme)
        .apply(
      bodyColor: AppColors.ink,
      displayColor: AppColors.ink,
    );

    final textTheme = outfitBase.copyWith(
      displayLarge: outfitBase.displayLarge?.copyWith(
        fontSize: 42,
        fontWeight: FontWeight.w300,
        letterSpacing: -1.4,
        height: 1.05,
        color: AppColors.ink,
      ),
      displayMedium: outfitBase.displayMedium?.copyWith(
        fontSize: 34,
        fontWeight: FontWeight.w300,
        letterSpacing: -1.0,
        height: 1.08,
        color: AppColors.ink,
      ),
      headlineMedium: outfitBase.headlineMedium?.copyWith(
        fontSize: 26,
        fontWeight: FontWeight.w300,
        letterSpacing: -0.7,
        height: 1.15,
        color: AppColors.ink,
      ),
      titleLarge: outfitBase.titleLarge?.copyWith(
        fontSize: 17,
        fontWeight: FontWeight.w500,
        letterSpacing: -0.2,
        color: AppColors.ink,
      ),
      titleMedium: outfitBase.titleMedium?.copyWith(
        fontSize: 14,
        fontWeight: FontWeight.w500,
        color: AppColors.ink,
      ),
      bodyLarge: outfitBase.bodyLarge?.copyWith(
        fontSize: 14.5,
        fontWeight: FontWeight.w400,
        color: AppColors.ink,
        height: 1.45,
      ),
      bodyMedium: outfitBase.bodyMedium?.copyWith(
        fontSize: 13.5,
        fontWeight: FontWeight.w400,
        color: AppColors.ink,
        height: 1.45,
      ),
      bodySmall: outfitBase.bodySmall?.copyWith(
        fontSize: 12,
        fontWeight: FontWeight.w400,
        color: AppColors.muted,
        height: 1.45,
      ),
      labelLarge: outfitBase.labelLarge?.copyWith(
        fontSize: 13.5,
        fontWeight: FontWeight.w500,
        letterSpacing: 0.1,
      ),
      labelSmall: outfitBase.labelSmall?.copyWith(
        fontSize: 10.5,
        fontWeight: FontWeight.w500,
        letterSpacing: 0.85,
        color: AppColors.muted,
      ),
    );

    return base.copyWith(
      textTheme: textTheme,
      appBarTheme: AppBarTheme(
        backgroundColor: AppColors.background,
        foregroundColor: AppColors.ink,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleSpacing: 16,
        titleTextStyle: textTheme.titleLarge?.copyWith(fontSize: 18),
        surfaceTintColor: Colors.transparent,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.background,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 12,
          vertical: 12,
        ),
        labelStyle: textTheme.bodySmall?.copyWith(
          color: AppColors.muted,
          letterSpacing: 0.4,
        ),
        hintStyle: textTheme.bodyMedium?.copyWith(color: AppColors.muted),
        errorStyle: textTheme.bodySmall?.copyWith(color: AppColors.danger),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.input),
          borderSide: const BorderSide(color: AppColors.line),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.input),
          borderSide: const BorderSide(color: AppColors.line),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.input),
          borderSide: const BorderSide(color: AppColors.ink, width: 1.2),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.input),
          borderSide: const BorderSide(color: AppColors.danger, width: 1.2),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.input),
          borderSide: const BorderSide(color: AppColors.danger, width: 1.5),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.ink,
          foregroundColor: AppColors.background,
          disabledBackgroundColor: AppColors.disabledBg,
          disabledForegroundColor: AppColors.disabledFg,
          elevation: 0,
          minimumSize: const Size(48, 48),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.button),
          ),
          textStyle: textTheme.labelLarge,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          backgroundColor: AppColors.background,
          foregroundColor: AppColors.ink,
          disabledForegroundColor: AppColors.muted,
          minimumSize: const Size(48, 48),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
          side: const BorderSide(color: AppColors.ink, width: 1),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.button),
          ),
          textStyle: textTheme.labelLarge,
        ),
      ),
      cardTheme: CardThemeData(
        color: AppColors.background,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.card),
          side: const BorderSide(color: AppColors.line),
        ),
      ),
      dividerTheme: const DividerThemeData(
        color: AppColors.line,
        thickness: 1,
        space: 1,
      ),
    );
  }
}
