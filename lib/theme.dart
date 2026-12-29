import 'package:flutter/material.dart';

/// Screen edge insets — use for list/form page left & right padding.
class AppInsets {
  AppInsets._();

  static const double pageH = 10;
  static const double pageHMedium = 12;
}

class AppColors {
  /// Deep maroon
  static const header = Color(0xFF7B1717);
  static const headerDeep = Color(0xFF5C1010);

  /// Gold
  static const accent = Color(0xFFD4A017);

  /// Cream
  static const paper = Color(0xFFFFF1D0);
  static const box = Color(0xFFF8E6B0);

  static const ink = Color(0xFF2A1212);
  static const muted = Color(0xFF7A5240);
}

ThemeData buildAppTheme() {
  final base = ColorScheme.fromSeed(
    seedColor: AppColors.header,
    brightness: Brightness.light,
    primary: AppColors.header,
    secondary: AppColors.accent,
    surface: AppColors.paper,
  );

  return ThemeData(
    colorScheme: base,
    brightness: Brightness.light,
    useMaterial3: true,
    scaffoldBackgroundColor: const Color(0xFFF5E6C4),
    appBarTheme: const AppBarTheme(
      backgroundColor: AppColors.header,
      foregroundColor: Colors.white,
      centerTitle: true,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: AppColors.header,
        foregroundColor: Colors.white,
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
    ),
    floatingActionButtonTheme: const FloatingActionButtonThemeData(
      backgroundColor: AppColors.accent,
      foregroundColor: Color(0xFF2A1212),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Colors.white,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: AppColors.accent, width: 2),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
    ),
  );
}
