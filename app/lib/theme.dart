import 'package:flutter/material.dart';

/// Marginalia palette — airy stardust (Allysa's brief, 2026-07-10).
/// Light, spacious, celestial: moonlit paper, deep-space ink, dusk-blue
/// accents, starlight gold. Deliberately blue-leaning, not violet.
abstract final class MPalette {
  static const bg = Color(0xFFF6F7FC); // page background, moonlit paper
  static const surface = Color(0xFFECEFF8); // cards / sheets
  static const accent = Color(0xFF51629F); // primary actions, dusk blue
  static const accentDeep = Color(0xFF3D4C85);
  static const gold = Color(0xFFC2A05E); // starlight — highlights, earned
  static const goldDeep = Color(0xFF9C7C3F);
  static const ink = Color(0xFF2C3047); // primary text, deep-space navy
  static const inkSoft = Color(0xFF6E7391); // secondary text
  static const line = Color(0xFFDBDFEC); // hairline borders
}

ThemeData marginaliaTheme() {
  const scheme = ColorScheme(
    brightness: Brightness.light,
    primary: MPalette.accent,
    onPrimary: MPalette.bg,
    primaryContainer: Color(0xFFDDE2F4),
    onPrimaryContainer: MPalette.accentDeep,
    secondary: MPalette.gold,
    onSecondary: MPalette.ink,
    secondaryContainer: Color(0xFFF0E6D2),
    onSecondaryContainer: MPalette.goldDeep,
    tertiary: MPalette.accentDeep,
    onTertiary: MPalette.bg,
    error: Color(0xFFA84B3D),
    onError: MPalette.bg,
    surface: MPalette.bg,
    onSurface: MPalette.ink,
    surfaceContainerHighest: MPalette.surface,
    onSurfaceVariant: MPalette.inkSoft,
    outline: MPalette.line,
    outlineVariant: MPalette.line,
    shadow: Color(0x22000000),
    scrim: Color(0x66000000),
    inverseSurface: MPalette.ink,
    onInverseSurface: MPalette.bg,
    inversePrimary: Color(0xFFB4BFE8),
  );

  final base = ThemeData(useMaterial3: true, colorScheme: scheme);

  return base.copyWith(
    scaffoldBackgroundColor: MPalette.bg,
    appBarTheme: const AppBarTheme(
      backgroundColor: MPalette.bg,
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
      backgroundColor: MPalette.surface,
      indicatorColor: scheme.primaryContainer,
      iconTheme: WidgetStatePropertyAll(
        const IconThemeData(color: MPalette.ink),
      ),
      labelTextStyle: const WidgetStatePropertyAll(
        TextStyle(fontSize: 12, color: MPalette.ink),
      ),
    ),
    cardTheme: CardThemeData(
      color: MPalette.surface,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: MPalette.line),
      ),
      margin: EdgeInsets.zero,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: MPalette.accent,
        foregroundColor: MPalette.bg,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
      ),
    ),
    floatingActionButtonTheme: const FloatingActionButtonThemeData(
      backgroundColor: MPalette.accent,
      foregroundColor: MPalette.bg,
    ),
    chipTheme: base.chipTheme.copyWith(
      backgroundColor: MPalette.surface,
      side: const BorderSide(color: MPalette.line),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: MPalette.surface,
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
        borderSide: const BorderSide(color: MPalette.accentDeep, width: 1.5),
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
