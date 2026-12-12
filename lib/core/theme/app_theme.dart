import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// SUST SWE Society design tokens — exact match to desgin.zip & Unslop Protocol.
class AppColors {
  AppColors._();
  static const primary = Color(0xFFE5191D);
  static const ink = Color(0xFF231F20);
  static const background = Color(0xFFF8F8F8);
  static const surface = Color(0xFFFFFFFF);
  static const surfaceSubtle = Color(0xFFEFEFEF);
  static const textSecondary = Color(0xFF5E5A5B);
  static const divider = Color(0xFFD3D3D3);
  static const pendingBg = Color(0xFFFFF4DB);
  static const pendingText = Color(0xFF8A5A00);
}

class AppSpacing {
  AppSpacing._();
  static const double xs = 4, sm = 8, md = 12, lg = 16, xl = 24, xxl = 32;
}

class AppRadius {
  AppRadius._();
  static const double sm = 8, md = 12, full = 999;
}

class AppMotion {
  AppMotion._();
  static const stateChange = Duration(milliseconds: 100);
  static const enter = Duration(milliseconds: 250);
  static const exit = Duration(milliseconds: 150);
  static const curve = Curves.easeOut;
}

class AppTheme {
  AppTheme._();

  static const tabular = TextStyle(fontFeatures: [FontFeature.tabularFigures()]);

  static TextStyle mono([double size = 15, FontWeight weight = FontWeight.w500]) =>
      GoogleFonts.jetBrainsMono(fontSize: size, fontWeight: weight, color: AppColors.ink)
          .merge(tabular);

  static ThemeData light() {
    final bn = GoogleFonts.notoSansBengali().fontFamily;
    final fb = [?bn, 'sans-serif'];

    TextStyle t(double s, FontWeight w, Color c, {double? h, double ls = 0}) =>
        GoogleFonts.inter(fontSize: s, fontWeight: w, color: c, height: h, letterSpacing: ls)
            .copyWith(fontFamilyFallback: fb);

    final textTheme = GoogleFonts.interTextTheme().copyWith(
      headlineLarge: t(28, FontWeight.w600, AppColors.ink, h: 1.21, ls: -0.3),
      headlineMedium: t(22, FontWeight.w600, AppColors.ink, h: 1.27, ls: -0.2),
      titleMedium: t(17, FontWeight.w600, AppColors.ink, h: 1.4),
      titleSmall: t(15, FontWeight.w600, AppColors.ink, h: 1.33),
      bodyLarge: t(17, FontWeight.w400, AppColors.ink, h: 1.41),
      bodyMedium: t(15, FontWeight.w400, AppColors.ink, h: 1.47),
      bodySmall: t(13, FontWeight.w400, AppColors.textSecondary, h: 1.38),
      labelLarge: t(15, FontWeight.w600, AppColors.ink, h: 1.33),
      labelMedium: t(13, FontWeight.w600, AppColors.ink, h: 1.38),
      labelSmall: t(13, FontWeight.w400, AppColors.textSecondary, h: 1.38),
    );

    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(AppRadius.sm),
      borderSide: const BorderSide(color: AppColors.divider),
    );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      scaffoldBackgroundColor: AppColors.surface,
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
        titleTextStyle: t(22, FontWeight.w600, AppColors.ink, ls: -0.2),
        iconTheme: const IconThemeData(color: AppColors.ink, size: 24),
        shape: const Border(bottom: BorderSide(color: AppColors.divider)),
      ),
      dividerTheme: const DividerThemeData(color: AppColors.divider, thickness: 1, space: 1),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.primary,
          foregroundColor: Colors.white,
          disabledBackgroundColor: AppColors.surfaceSubtle,
          disabledForegroundColor: AppColors.textSecondary,
          minimumSize: const Size(48, 48),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          elevation: 0,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.sm)),
          textStyle: t(15, FontWeight.w600, Colors.white),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.ink,
          backgroundColor: AppColors.surface,
          minimumSize: const Size(48, 48),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          side: const BorderSide(color: AppColors.divider),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.sm)),
          textStyle: t(15, FontWeight.w600, AppColors.ink),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: AppColors.ink,
          minimumSize: const Size(48, 48),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.sm)),
          textStyle: t(15, FontWeight.w600, AppColors.ink),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.surface,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        hintStyle: t(15, FontWeight.w400, AppColors.textSecondary),
        labelStyle: t(15, FontWeight.w400, AppColors.textSecondary),
        border: border,
        enabledBorder: border,
        focusedBorder: border.copyWith(borderSide: const BorderSide(color: AppColors.ink, width: 1.5)),
        errorBorder: border.copyWith(borderSide: const BorderSide(color: AppColors.primary, width: 1.5)),
        focusedErrorBorder: border.copyWith(borderSide: const BorderSide(color: AppColors.primary, width: 1.5)),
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
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.sm)),
      ),
    );
  }
}
