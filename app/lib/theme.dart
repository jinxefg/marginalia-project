import 'package:flutter/material.dart';

/// Marginalia palette — cream, terracotta, sage (Allysa's brief, 2026-07-09).
/// Uncluttered, warm, readable on both a phone and a desktop window.
abstract final class MPalette {
  static const cream = Color(0xFFF7F1E6); // page background
  static const creamDeep = Color(0xFFEFE6D5); // cards / sheets
  static const terracotta = Color(0xFFC2683F); // primary actions
  static const terracottaDark = Color(0xFF9E4F2C);
  static const sage = Color(0xFF8FA382); // secondary / accents
  static const sageDeep = Color(0xFF6E8563);
  static const ink = Color(0xFF3B3028); // primary text, warm near-black
  static const inkSoft = Color(0xFF6F6156); // secondary text
  static const line = Color(0xFFDDD2BE); // hairline borders
}

ThemeData marginaliaTheme() {
  const scheme = ColorScheme(
    brightness: Brightness.light,
    primary: MPalette.terracotta,
    onPrimary: MPalette.cream,
    primaryContainer: Color(0xFFEED9CC),
    onPrimaryContainer: MPalette.terracottaDark,
    secondary: MPalette.sage,
    onSecondary: MPalette.cream,
    secondaryContainer: Color(0xFFDDE5D5),
    onSecondaryContainer: MPalette.sageDeep,
    tertiary: MPalette.sageDeep,
    onTertiary: MPalette.cream,
    error: Color(0xFFA84B3D),
    onError: MPalette.cream,
    surface: MPalette.cream,
    onSurface: MPalette.ink,
    surfaceContainerHighest: MPalette.creamDeep,
    onSurfaceVariant: MPalette.inkSoft,
    outline: MPalette.line,
    outlineVariant: MPalette.line,
    shadow: Color(0x22000000),
    scrim: Color(0x66000000),
    inverseSurface: MPalette.ink,
    onInverseSurface: MPalette.cream,
    inversePrimary: Color(0xFFE8B49A),
  );

  final base = ThemeData(useMaterial3: true, colorScheme: scheme);

  return base.copyWith(
    scaffoldBackgroundColor: MPalette.cream,
    appBarTheme: const AppBarTheme(
      backgroundColor: MPalette.cream,
      foregroundColor: MPalette.ink,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: TextStyle(
        fontFamily: 'Lora',
        fontSize: 26,
        fontWeight: FontWeight.w600,
        color: MPalette.ink,
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: MPalette.creamDeep,
      indicatorColor: scheme.secondaryContainer,
      iconTheme: WidgetStatePropertyAll(
        const IconThemeData(color: MPalette.ink),
      ),
      labelTextStyle: const WidgetStatePropertyAll(
        TextStyle(fontSize: 12, color: MPalette.ink),
      ),
    ),
    cardTheme: CardThemeData(
      color: MPalette.creamDeep,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: MPalette.line),
      ),
      margin: EdgeInsets.zero,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: MPalette.terracotta,
        foregroundColor: MPalette.cream,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
      ),
    ),
    floatingActionButtonTheme: const FloatingActionButtonThemeData(
      backgroundColor: MPalette.terracotta,
      foregroundColor: MPalette.cream,
    ),
    chipTheme: base.chipTheme.copyWith(
      backgroundColor: MPalette.creamDeep,
      side: const BorderSide(color: MPalette.line),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: MPalette.creamDeep,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: MPalette.line),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: MPalette.line),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: MPalette.sageDeep, width: 1.5),
      ),
    ),
    dividerTheme: const DividerThemeData(color: MPalette.line, thickness: 1),
  );
}

/// Serif style for quote text — the heart of the app.
const quoteTextStyle = TextStyle(
  fontFamily: 'Lora',
  fontStyle: FontStyle.italic,
  fontSize: 17,
  height: 1.45,
  color: MPalette.ink,
);

const quoteAttributionStyle = TextStyle(
  fontFamily: 'Lora',
  fontSize: 13.5,
  color: MPalette.inkSoft,
);
