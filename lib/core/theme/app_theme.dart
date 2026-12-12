import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// SUST SWE Society design tokens — Unslop Protocol compliant.
/// Clean off-white surfaces, charcoal typography, single crimson accent (#E5191D).
class AppColors {
  AppColors._();

  // Brand palette
  static const Color primary = Color(0xFFE5191D); // Crimson red — primary CTAs, active tab, FAB, Society label, links
  static const Color ink = Color(0xFF231F20); // Deep charcoal — headings, body, destructive text
  static const Color background = Color(0xFFF8F8F8); // Off-white app background
  static const Color surface = Color(0xFFFFFFFF); // Sheets, inputs, Member ID card
  static const Color surface2 = Color(0xFFEFEFEF); // Pinned post, segmented track, chips
  static const Color textSecondary = Color(0xFF5E5A5B); // Secondary meta text (>= 4.5:1 on white)
  static const Color divider = Color(0xFFD3D3D3); // Hairline border / divider
  static const Color hairline = Color(0x14231F20); // rgba(35,31,32,0.08)

  // Status tokens (never use red for status — red is brand accent)
  static const Color pendingText = Color(0xFF8A5A00);
  static const Color pendingBg = Color(0xFFFFF4DB);
}

class AppSpacing {
  AppSpacing._();
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 24;
  static const double xxl = 32;
}

class AppRadius {
  AppRadius._();
  static const double sm = 8; // Inputs, chips, square thumbs
  static const double md = 12; // Cards, sheets, images
  static const double full = 999; // Avatars, pills
}

class AppMotion {
  AppMotion._();
  static const Duration fast = Duration(milliseconds: 150);
  static const Duration normal = Duration(milliseconds: 200);
  static const Curve easeOut = Curves.easeOut;
}

class AppTheme {
  AppTheme._();

  static const TextStyle tabular = TextStyle(
    fontFeatures: [FontFeature.tabularFigures()],
  );

  static TextStyle mono({
    double fontSize = 15,
    FontWeight fontWeight = FontWeight.w400,
    Color color = AppColors.ink,
  }) =>
      GoogleFonts.jetBrainsMono(
        fontSize: fontSize,
        fontWeight: fontWeight,
        color: color,
      ).merge(tabular);

  static ThemeData light() {
    final baseText = GoogleFonts.interTextTheme();
    final bengaliFont = GoogleFonts.notoSansBengali().fontFamily;
    final fallback = [?bengaliFont, 'sans-serif'];

    TextStyle t(double size, FontWeight weight, Color color, {double? height}) {
      return GoogleFonts.inter(
        fontSize: size,
        fontWeight: weight,
        color: color,
        height: height,
      ).copyWith(fontFamilyFallback: fallback);
    }

    final textTheme = baseText.copyWith(
      headlineLarge: t(28, FontWeight.w600, AppColors.ink, height: 34 / 28)
          .copyWith(letterSpacing: -0.3),
      headlineMedium: t(22, FontWeight.w600, AppColors.ink, height: 28 / 22)
          .copyWith(letterSpacing: -0.2),
      titleMedium: t(17, FontWeight.w600, AppColors.ink, height: 24 / 17),
      titleSmall: t(15, FontWeight.w600, AppColors.ink, height: 20 / 15),
      bodyLarge: t(17, FontWeight.w400, AppColors.ink, height: 24 / 17),
      bodyMedium: t(15, FontWeight.w400, AppColors.ink, height: 22 / 15),
      bodySmall: t(13, FontWeight.w400, AppColors.textSecondary, height: 18 / 13),
      labelLarge: t(15, FontWeight.w600, AppColors.ink, height: 20 / 15),
      labelMedium: t(13, FontWeight.w600, AppColors.ink, height: 18 / 13),
      labelSmall: t(13, FontWeight.w400, AppColors.textSecondary, height: 18 / 13),
    );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      scaffoldBackgroundColor: AppColors.background,
      colorScheme: const ColorScheme.light(
        primary: AppColors.primary,
        onPrimary: Colors.white,
        secondary: AppColors.ink,
        onSecondary: Colors.white,
        surface: AppColors.surface,
        onSurface: AppColors.ink,
        error: AppColors.ink,
        onError: Colors.white,
        outline: AppColors.divider,
      ),
      textTheme: textTheme,
      appBarTheme: AppBarTheme(
        backgroundColor: AppColors.surface,
        foregroundColor: AppColors.ink,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: t(22, FontWeight.w600, AppColors.ink, height: 28 / 22)
            .copyWith(letterSpacing: -0.2),
        iconTheme: const IconThemeData(color: AppColors.ink, size: 24),
        shape: const Border(
          bottom: BorderSide(color: AppColors.divider, width: 1),
        ),
      ),
      dividerTheme: const DividerThemeData(
        color: AppColors.divider,
        thickness: 1,
        space: 1,
      ),
      cardTheme: CardThemeData(
        color: AppColors.surface,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
          side: const BorderSide(color: AppColors.divider, width: 1),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.primary,
          foregroundColor: Colors.white,
          disabledBackgroundColor: AppColors.surface2,
          disabledForegroundColor: AppColors.textSecondary,
          minimumSize: const Size(48, 48),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.sm),
          ),
          textStyle: t(15, FontWeight.w600, Colors.white),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.ink,
          minimumSize: const Size(48, 48),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          side: const BorderSide(color: AppColors.divider, width: 1),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.sm),
          ),
          textStyle: t(15, FontWeight.w600, AppColors.ink),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: AppColors.ink,
          minimumSize: const Size(48, 48),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.sm),
          ),
          textStyle: t(15, FontWeight.w600, AppColors.ink),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.surface,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        hintStyle: t(15, FontWeight.w400, AppColors.textSecondary),
        labelStyle: t(15, FontWeight.w400, AppColors.textSecondary),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.sm),
          borderSide: const BorderSide(color: AppColors.divider),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.sm),
          borderSide: const BorderSide(color: AppColors.divider),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.sm),
          borderSide: const BorderSide(color: AppColors.ink, width: 1.5),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.sm),
          borderSide: const BorderSide(color: AppColors.primary, width: 1.5),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.sm),
          borderSide: const BorderSide(color: AppColors.primary, width: 1.5),
        ),
      ),
      floatingActionButtonTheme: const FloatingActionButtonThemeData(
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        elevation: 0,
        focusElevation: 0,
        hoverElevation: 0,
        highlightElevation: 0,
        shape: CircleBorder(),
      ),
      bottomNavigationBarTheme: BottomNavigationBarThemeData(
        backgroundColor: AppColors.surface,
        selectedItemColor: AppColors.primary,
        unselectedItemColor: AppColors.textSecondary,
        type: BottomNavigationBarType.fixed,
        elevation: 0,
        selectedLabelStyle: t(12, FontWeight.w600, AppColors.primary),
        unselectedLabelStyle: t(12, FontWeight.w400, AppColors.textSecondary),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: AppColors.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 8,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.md)),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: AppColors.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
          side: const BorderSide(color: AppColors.divider),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: AppColors.ink,
        contentTextStyle: t(14, FontWeight.w400, Colors.white),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.sm),
        ),
      ),
    );
  }
}
