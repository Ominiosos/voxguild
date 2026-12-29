import 'package:flutter/material.dart';
import 'preferences.dart';

/// Official BadRolls & Ominiosos Brandbook Design Tokens:
/// - Pantone Black Beauty: #010813
/// - Pantone Spectra Yellow: #FFC400
/// - Pantone Sugar Swizzle: #FFF8E2
/// - Pantone Espresso: #333333
/// - Pantone Princess Blue: #0B2CCE
/// - Pantone Liberty Purple: #5612AF
class VoxColors {
  static const Color ominiososBlack = Color(0xFF010813);
  static const Color ominiososGold = Color(0xFFFFC400);
  static const Color ominiososCream = Color(0xFFFFF8E2);
  static const Color ominiososEspresso = Color(0xFF333333);
  static const Color princessBlue = Color(0xFF0B2CCE);
  static const Color libertyPurple = Color(0xFF5612AF);

  static Color graphiteDeepest = const Color(0xFF010813);
  static Color graphiteSidebar = const Color(0xFF060E1D);
  static Color graphiteChat = const Color(0xFF0A1528);
  static Color graphiteElevated = const Color(0xFF101E36);
  static Color graphiteBorder = const Color(0xFF213458);

  // Primary brand accent (defaults to Ominiosos Spectra Yellow #FFC400)
  static Color blurple = const Color(0xFFFFC400);
  static Color blurplePressed = const Color(0xFFE0AC00);
  static Color blurpleSoft = const Color(0xFFB88D00);
  static Color blurpleTint = const Color(0x2EFFC400);

  /// High-contrast ink color on top of `blurple` solid fills (#010813 on gold, #FFF8E2 on dark hues).
  static Color get onAccent =>
      blurple.computeLuminance() > 0.36 ? ominiososBlack : ominiososCream;

  static Color foregroundOn(Color bg) =>
      bg.computeLuminance() > 0.36 ? ominiososBlack : ominiososCream;

  static const Color emerald = Color(0xFF1FD18A);
  static const Color emeraldSoft = Color(0x261FD18A);
  static const Color amber = Color(0xFFFFC400);
  static const Color crimson = Color(0xFFE5394B);
  static const Color crimsonSoft = Color(0x29E5394B);
  static const Color slate = Color(0xFF6E7F9E);

  static const Color textPrimary = Color(0xFFFFF8E2);
  static const Color textSecondary = Color(0xFFB8C3D9);
  static const Color textMuted = Color(0xFF6E7F9E);

  static const List<String> rolePalette = [
    '#FFC400',
    '#5612AF',
    '#0B2CCE',
    '#E5394B',
    '#1FD18A',
    '#FFF8E2',
    '#FF6B4A',
    '#00B0F4',
    '#EB459E',
    '#14B8A6',
  ];

  static const List<String> bannerPalette = [
    '#010813',
    '#FFC400',
    '#5612AF',
    '#0B2CCE',
    '#4A0E17',
    '#101E36',
    '#1FD18A',
    '#333333',
    '#2B124C',
    '#0F3D3E',
    '#7F1D1D',
    '#5C4300',
  ];

  static void applyPreferences(UserPreferences prefs) {
    final p = prefs.themePreset;
    graphiteDeepest = p.deepest;
    graphiteSidebar = p.sidebar;
    graphiteChat = p.chat;
    graphiteElevated = p.elevated;
    graphiteBorder = p.border;

    final accent = fromHex(prefs.accentColorHex, fallback: ominiososGold);
    blurple = accent;
    final hsl = HSLColor.fromColor(accent);
    blurplePressed = hsl.withLightness((hsl.lightness - 0.08).clamp(0.15, 0.85)).toColor();
    blurpleSoft = hsl.withLightness((hsl.lightness - 0.14).clamp(0.12, 0.80)).toColor();
    blurpleTint = accent.withValues(alpha: 0.16);
  }

  static Color fromHex(String? hex, {Color fallback = const Color(0xFFFFC400)}) {
    if (hex == null || hex.trim().isEmpty) return fallback;
    final clean = hex.trim().replaceFirst('#', '');
    if (clean.length == 6) {
      final value = int.tryParse('FF$clean', radix: 16);
      if (value != null) return Color(value);
    }
    return fallback;
  }
}

ThemeData buildVoxTheme([UserPreferences? prefs]) {
  if (prefs != null) {
    VoxColors.applyPreferences(prefs);
  }
  final fgOnAccent = VoxColors.onAccent;

  return ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    fontFamily: 'Raleway',
    scaffoldBackgroundColor: VoxColors.graphiteChat,
    colorScheme: ColorScheme.dark(
      primary: VoxColors.blurple,
      secondary: VoxColors.libertyPurple,
      tertiary: VoxColors.princessBlue,
      error: VoxColors.crimson,
      surface: VoxColors.graphiteSidebar,
      onPrimary: fgOnAccent,
      onSecondary: VoxColors.ominiososCream,
      onSurface: VoxColors.textPrimary,
    ),
    textTheme: const TextTheme(
      displaySmall: TextStyle(
        fontFamily: 'Raleway',
        fontWeight: FontWeight.w800,
        fontSize: 30,
        color: VoxColors.textPrimary,
        letterSpacing: -0.5,
      ),
      headlineSmall: TextStyle(
        fontFamily: 'Raleway',
        fontWeight: FontWeight.w800,
        fontSize: 20,
        color: VoxColors.textPrimary,
        letterSpacing: -0.2,
      ),
      titleLarge: TextStyle(
        fontFamily: 'Raleway',
        fontWeight: FontWeight.w700,
        fontSize: 18,
        color: VoxColors.textPrimary,
      ),
      titleMedium: TextStyle(
        fontFamily: 'Raleway',
        fontWeight: FontWeight.w700,
        fontSize: 15,
        color: VoxColors.textPrimary,
      ),
      bodyMedium: TextStyle(
        fontFamily: 'PlusJakartaSans',
        fontSize: 14,
        color: VoxColors.textPrimary,
        height: 1.45,
      ),
      bodySmall: TextStyle(
        fontFamily: 'PlusJakartaSans',
        fontSize: 12,
        color: VoxColors.textSecondary,
        height: 1.4,
      ),
      labelSmall: TextStyle(
        fontFamily: 'JetBrainsMono',
        fontSize: 11,
        fontWeight: FontWeight.w500,
        color: VoxColors.textMuted,
        letterSpacing: 0.4,
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: VoxColors.graphiteSidebar,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: VoxColors.graphiteBorder),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: VoxColors.graphiteDeepest,
      hintStyle: const TextStyle(
        color: VoxColors.textMuted,
        fontSize: 14,
        fontFamily: 'PlusJakartaSans',
      ),
      labelStyle: const TextStyle(
        color: VoxColors.textSecondary,
        fontSize: 13,
        fontFamily: 'Raleway',
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: BorderSide(color: VoxColors.graphiteBorder),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: BorderSide(color: VoxColors.graphiteBorder),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: BorderSide(color: VoxColors.blurple, width: 1.5),
      ),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        backgroundColor: VoxColors.blurple,
        foregroundColor: fgOnAccent,
        iconColor: fgOnAccent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
        textStyle: const TextStyle(
          fontFamily: 'Raleway',
          fontWeight: FontWeight.w800,
          fontSize: 13.5,
          letterSpacing: 0.2,
        ),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: VoxColors.textPrimary,
        side: BorderSide(color: VoxColors.graphiteBorder),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
        textStyle: const TextStyle(
          fontFamily: 'Raleway',
          fontWeight: FontWeight.w700,
          fontSize: 13,
        ),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: VoxColors.blurple,
        textStyle: const TextStyle(
          fontFamily: 'Raleway',
          fontWeight: FontWeight.w700,
          fontSize: 13,
        ),
      ),
    ),
    dividerColor: VoxColors.graphiteBorder,
  );
}
