import 'package:flutter/material.dart';

/// Colors sampled from the PLN Indonesia Power logo: blue #28A8E0, yellow #F7E82E, red #E62A2B.
/// `blue`/`navy`/`red` are darker shades of the logo hues so white text keeps >= 4.5:1 contrast.
class PlnColors {
  static const cyan = Color(0xFF28A8E0); // logo blue: accents, never behind white text
  static const blue = Color(0xFF1479B8);
  static const navy = Color(0xFF0D4A73);
  static const yellow = Color(0xFFF7E82E); // logo yellow: pair with navy text
  static const red = Color(0xFFD42425);
  static const background = Color(0xFFF3F6FA);
  static const border = Color(0xFFE1E7EF);
  static const ink = Color(0xFF12171C); // headings and nav text on white bars
  static const muted = Color(0xFF5F6B7A); // inactive nav items

  // Status colors always accompany a text label and icon (PRD 4.3).
  static const success = Color(0xFF1E8E3E);
  static const warning = Color(0xFFB26A00);
  static const neutral = Color(0xFF5F6B7A);
}

ThemeData buildTheme() {
  final scheme = ColorScheme.fromSeed(
    seedColor: PlnColors.blue,
    primary: PlnColors.blue,
    secondary: PlnColors.yellow,
    onSecondary: PlnColors.navy,
    tertiary: PlnColors.cyan,
    error: PlnColors.red,
    surface: Colors.white,
  );
  final rounded = RoundedRectangleBorder(borderRadius: BorderRadius.circular(12));
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: PlnColors.background,
    // White bars with a hairline border, same as the warehouse-inventory shell.
    appBarTheme: const AppBarTheme(
      backgroundColor: Colors.white,
      foregroundColor: PlnColors.ink,
      elevation: 0,
      scrolledUnderElevation: 0,
      surfaceTintColor: Colors.transparent,
      shape: Border(bottom: BorderSide(color: PlnColors.border)),
      titleTextStyle: TextStyle(fontSize: 17, fontWeight: FontWeight.w600, color: PlnColors.ink),
    ),
    cardTheme: CardThemeData(
      color: Colors.white,
      elevation: 0,
      margin: const EdgeInsets.symmetric(vertical: 6),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: PlnColors.border),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(minimumSize: const Size(64, 48), shape: rounded),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(minimumSize: const Size(64, 44), shape: rounded),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Colors.white,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
    ),
    chipTheme: ChipThemeData(shape: rounded),
    floatingActionButtonTheme: const FloatingActionButtonThemeData(
      backgroundColor: PlnColors.yellow,
      foregroundColor: PlnColors.navy,
    ),
  );
}
