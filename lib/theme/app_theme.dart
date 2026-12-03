import 'package:flutter/material.dart';

class AppLightColors {
  AppLightColors._();

  static const Color primary = Color(0xFF5D1E33);
  static const Color onPrimary = Color(0xFFFFFFFF);
  static const Color primaryContainer = Color(0xFFFFECEF);
  static const Color onPrimaryContainer = Color(0xFF5D1E33);

  static const Color secondary = Color(0xFFB7D1EA);
  static const Color onSecondary = Color(0xFF011E30);
  static const Color secondaryContainer = Color(0xFFE7F2FF);
  static const Color onSecondaryContainer = Color(0xFF193346);

  static const Color surface = Color(0xFFFFFFFF);
  static const Color surfaceContainerLow = Color(0xFFF8FAFC);
  static const Color surfaceContainer = Color(0xFFF1F5F9);
  static const Color surfaceContainerHigh = Color(0xFFE2E8F0);
  static const Color onSurface = Color(0xFF0F172A);
  static const Color onSurfaceVariant = Color(0xFF475569);

  static const Color outline = Color(0xFF64748B);
  static const Color outlineVariant = Color(0xFFE2E8F0);

  static const Color positive = Color(0xFF006E2D);
  static const Color positiveContainer = Color(0xFFDCFCE7);
  static const Color onPositiveContainer = Color(0xFF003914);

  static const Color negative = Color(0xFFBF0715);
  static const Color negativeContainer = Color(0xFFFFEDEA);
  static const Color onNegativeContainer = Color(0xFF690005);

  static const Color warning = Color(0xFFB45309);
  static const Color warningContainer = Color(0xFFFEF3C7);
  static const Color onWarningContainer = Color(0xFF78350F);
}

class AppDarkColors {
  AppDarkColors._();

  static const Color primary = Color(0xFF7B2744);
  static const Color primaryAccent = Color(0xFFF29AB4);
  static const Color onPrimary = Color(0xFFFFFFFF);
  static const Color primaryContainer = Color(0xFF451627);
  static const Color onPrimaryContainer = Color(0xFFFFD9E2);

  static const Color secondary = Color(0xFF8AB4DC);
  static const Color onSecondary = Color(0xFF071929);
  static const Color secondaryContainer = Color(0xFF17283D);
  static const Color onSecondaryContainer = Color(0xFFD3E6FA);

  static const Color surface = Color(0xFF0B1120);
  static const Color surfaceContainerLow = Color(0xFF131C31);
  static const Color surfaceContainer = Color(0xFF1B263B);
  static const Color surfaceContainerHigh = Color(0xFF26334D);
  static const Color onSurface = Color(0xFFF1F5F9);
  static const Color onSurfaceVariant = Color(0xFF94A3B8);

  static const Color outline = Color(0xFF94A3B8);
  static const Color outlineVariant = Color(0xFF273449);

  static const Color positive = Color(0xFF34D399);
  static const Color positiveContainer = Color(0xFF064E3B);
  static const Color onPositiveContainer = Color(0xFFA7F3D0);

  static const Color negative = Color(0xFFFB7185);
  static const Color negativeContainer = Color(0xFF4C0519);
  static const Color onNegativeContainer = Color(0xFFFECDD3);

  static const Color warning = Color(0xFFFBBF24);
  static const Color warningContainer = Color(0xFF451A03);
  static const Color onWarningContainer = Color(0xFFFDE68A);
}

class AppColors {
  AppColors._();

  static bool isDark = false;

  static Color get primary =>
      isDark ? AppDarkColors.primary : AppLightColors.primary;
  static Color get primaryAccent =>
      isDark ? AppDarkColors.primaryAccent : AppLightColors.primary;
  static Color get onPrimary =>
      isDark ? AppDarkColors.onPrimary : AppLightColors.onPrimary;
  static Color get primaryContainer =>
      isDark ? AppDarkColors.primaryContainer : AppLightColors.primaryContainer;
  static Color get onPrimaryContainer => isDark
      ? AppDarkColors.onPrimaryContainer
      : AppLightColors.onPrimaryContainer;

  static Color get secondary =>
      isDark ? AppDarkColors.secondary : AppLightColors.secondary;
  static Color get onSecondary =>
      isDark ? AppDarkColors.onSecondary : AppLightColors.onSecondary;
  static Color get secondaryContainer => isDark
      ? AppDarkColors.secondaryContainer
      : AppLightColors.secondaryContainer;
  static Color get onSecondaryContainer => isDark
      ? AppDarkColors.onSecondaryContainer
      : AppLightColors.onSecondaryContainer;

  static Color get surface =>
      isDark ? AppDarkColors.surface : AppLightColors.surface;
  static Color get surfaceContainerLow => isDark
      ? AppDarkColors.surfaceContainerLow
      : AppLightColors.surfaceContainerLow;
  static Color get surfaceContainer =>
      isDark ? AppDarkColors.surfaceContainer : AppLightColors.surfaceContainer;
  static Color get surfaceContainerHigh => isDark
      ? AppDarkColors.surfaceContainerHigh
      : AppLightColors.surfaceContainerHigh;
  static Color get onSurface =>
      isDark ? AppDarkColors.onSurface : AppLightColors.onSurface;
  static Color get onSurfaceVariant =>
      isDark ? AppDarkColors.onSurfaceVariant : AppLightColors.onSurfaceVariant;

  static Color get outline =>
      isDark ? AppDarkColors.outline : AppLightColors.outline;
  static Color get outlineVariant =>
      isDark ? AppDarkColors.outlineVariant : AppLightColors.outlineVariant;

  static Color get positive =>
      isDark ? AppDarkColors.positive : AppLightColors.positive;
  static Color get positiveContainer => isDark
      ? AppDarkColors.positiveContainer
      : AppLightColors.positiveContainer;
  static Color get onPositiveContainer => isDark
      ? AppDarkColors.onPositiveContainer
      : AppLightColors.onPositiveContainer;

  static Color get negative =>
      isDark ? AppDarkColors.negative : AppLightColors.negative;
  static Color get negativeContainer => isDark
      ? AppDarkColors.negativeContainer
      : AppLightColors.negativeContainer;
  static Color get onNegativeContainer => isDark
      ? AppDarkColors.onNegativeContainer
      : AppLightColors.onNegativeContainer;

  static Color get warning =>
      isDark ? AppDarkColors.warning : AppLightColors.warning;
  static Color get warningContainer =>
      isDark ? AppDarkColors.warningContainer : AppLightColors.warningContainer;
  static Color get onWarningContainer => isDark
      ? AppDarkColors.onWarningContainer
      : AppLightColors.onWarningContainer;

  static const Color mayaAccent = Color(0xFF2CE574);
  static const Color bdoStripe = Color(0xFFCE1126);
  static const Color cashBorder = Color(0xFFD6CEBE);
}

class AppTheme {
  AppTheme._();

  static ThemeData get lightTheme {
    return ThemeData(
      useMaterial3: true,
      scaffoldBackgroundColor: AppLightColors.surface,
      colorScheme: const ColorScheme.light(
        primary: AppLightColors.primary,
        onPrimary: AppLightColors.onPrimary,
        primaryContainer: AppLightColors.primaryContainer,
        onPrimaryContainer: AppLightColors.onPrimaryContainer,
        secondary: AppLightColors.secondary,
        onSecondary: AppLightColors.onSecondary,
        secondaryContainer: AppLightColors.secondaryContainer,
        onSecondaryContainer: AppLightColors.onSecondaryContainer,
        surface: AppLightColors.surface,
        onSurface: AppLightColors.onSurface,
        onSurfaceVariant: AppLightColors.onSurfaceVariant,
        outline: AppLightColors.outline,
        outlineVariant: AppLightColors.outlineVariant,
        error: AppLightColors.negative,
      ),
      fontFamily: 'Plus Jakarta Sans',
      dividerColor: AppLightColors.outlineVariant,
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppLightColors.surface,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AppLightColors.outlineVariant),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AppLightColors.outlineVariant),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AppLightColors.primary, width: 1.5),
        ),
      ),
    );
  }

  static ThemeData get darkTheme {
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      scaffoldBackgroundColor: AppDarkColors.surface,
      colorScheme: const ColorScheme.dark(
        primary: AppDarkColors.primary,
        onPrimary: AppDarkColors.onPrimary,
        primaryContainer: AppDarkColors.primaryContainer,
        onPrimaryContainer: AppDarkColors.onPrimaryContainer,
        secondary: AppDarkColors.secondary,
        onSecondary: AppDarkColors.onSecondary,
        secondaryContainer: AppDarkColors.secondaryContainer,
        onSecondaryContainer: AppDarkColors.onSecondaryContainer,
        surface: AppDarkColors.surface,
        onSurface: AppDarkColors.onSurface,
        onSurfaceVariant: AppDarkColors.onSurfaceVariant,
        outline: AppDarkColors.outline,
        outlineVariant: AppDarkColors.outlineVariant,
        error: AppDarkColors.negative,
      ),
      fontFamily: 'Plus Jakarta Sans',
      dividerColor: AppDarkColors.outlineVariant,
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppDarkColors.surfaceContainerLow,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AppDarkColors.outlineVariant),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AppDarkColors.outlineVariant),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(
            color: AppDarkColors.primaryAccent,
            width: 1.5,
          ),
        ),
      ),
    );
  }
}
