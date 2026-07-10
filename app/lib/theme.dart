import 'package:flutter/material.dart';

/// Marginalia palette — twilight stardust (Allysa's veto pass, 2026-07-10).
/// Still airy-cosmic, but the page itself now carries a visible twilight
/// tint while cards float ABOVE it in near-white — build 7's near-white
/// page made everything wash together, which is what "we need a different
/// shade for background" was about. Blue-leaning, never violet.
abstract final class MPalette {
  static const bg = Color(0xFFE4E8F5); // page background, twilight
  static const surface = Color(0xFFF7F8FD); // cards / sheets float above it
  static const accent = Color(0xFF4F60A0); // primary actions, dusk blue
  static const accentDeep = Color(0xFF3A4984);
  static const gold = Color(0xFFC2A05E); // starlight — highlights, earned
  static const goldDeep = Color(0xFF9C7C3F);
  static const ink = Color(0xFF2A2E45); // primary text, deep-space navy
  static const inkSoft = Color(0xFF626886); // secondary text
  static const line = Color(0xFFC7CDE2); // hairline borders
}

ThemeData marginaliaTheme() {
  const scheme = ColorScheme(
    brightness: Brightness.light,
    primary: MPalette.accent,
    onPrimary: MPalette.surface,
    primaryContainer: Color(0xFFD2D9F0),
    onPrimaryContainer: MPalette.accentDeep,
    secondary: MPalette.gold,
    onSecondary: MPalette.ink,
    secondaryContainer: Color(0xFFEFE6CF),
    onSecondaryContainer: MPalette.goldDeep,
    tertiary: MPalette.accentDeep,
    onTertiary: MPalette.surface,
    error: Color(0xFFA84B3D),
    onError: MPalette.surface,
    surface: MPalette.bg,
    onSurface: MPalette.ink,
    surfaceContainerHighest: MPalette.surface,
    onSurfaceVariant: MPalette.inkSoft,
    outline: MPalette.line,
    outlineVariant: MPalette.line,
    shadow: Color(0x22000000),
    scrim: Color(0x66000000),
    inverseSurface: MPalette.ink,
    onInverseSurface: MPalette.surface,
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
        foregroundColor: MPalette.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
      ),
    ),
    floatingActionButtonTheme: const FloatingActionButtonThemeData(
      backgroundColor: MPalette.accent,
      foregroundColor: MPalette.surface,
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
