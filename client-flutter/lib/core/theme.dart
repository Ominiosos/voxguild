import 'package:flutter/material.dart';
import 'preferences.dart';

/// Dynamic Discord-inspired dark palette supporting curated presets & custom user accent colors.
class VoxColors {
  static Color graphiteDeepest = const Color(0xFF1E1F22);
  static Color graphiteSidebar = const Color(0xFF2B2D31);
  static Color graphiteChat = const Color(0xFF313338);
  static Color graphiteElevated = const Color(0xFF383A40);
  static Color graphiteBorder = const Color(0xFF3F4147);

  static Color blurple = const Color(0xFF5865F2);
  static Color blurplePressed = const Color(0xFF4752C4);
  static Color blurpleSoft = const Color(0xFF3C45A5);
  static Color blurpleTint = const Color(0x2E5865F2);

  static const Color emerald = Color(0xFF23A55A);
  static const Color emeraldSoft = Color(0x2923A55A);
  static const Color amber = Color(0xFFF0B232);
  static const Color crimson = Color(0xFFF23F43);
  static const Color crimsonSoft = Color(0x29F23F43);
  static const Color slate = Color(0xFF80848E);

  static const Color textPrimary = Color(0xFFF2F3F5);
  static const Color textSecondary = Color(0xFFB5BAC1);
  static const Color textMuted = Color(0xFF949BA4);

  static const List<String> rolePalette = [
    '#5865F2',
    '#23A55A',
    '#F0B232',
    '#EB459E',
    '#00B0F4',
    '#F23F43',
    '#9B59B6',
    '#E67E22',
    '#14B8A6',
    '#FF6B4A',
  ];

  static const List<String> bannerPalette = [
    '#5865F2',
    '#1E293B',
    '#23A55A',
    '#EB459E',
    '#F0B232',
    '#00B0F4',
    '#9B59B6',
    '#F23F43',
    '#14B8A6',
    '#3B1D5A',
    '#0F3D3E',
    '#4A1D24',
  ];

  static void applyPreferences(UserPreferences prefs) {
    final p = prefs.themePreset;
    graphiteDeepest = p.deepest;
    graphiteSidebar = p.sidebar;
    graphiteChat = p.chat;
    graphiteElevated = p.elevated;
    graphiteBorder = p.border;

    final accent = fromHex(prefs.accentColorHex, fallback: const Color(0xFF5865F2));
    blurple = accent;
    final hsl = HSLColor.fromColor(accent);
    blurplePressed = hsl.withLightness((hsl.lightness - 0.08).clamp(0.15, 0.85)).toColor();
    blurpleSoft = hsl.withLightness((hsl.lightness - 0.14).clamp(0.12, 0.80)).toColor();
    blurpleTint = accent.withValues(alpha: 0.18);
  }

  static Color fromHex(String? hex, {Color fallback = const Color(0xFF5865F2)}) {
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
  return ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    fontFamily: 'PlusJakartaSans',
    scaffoldBackgroundColor: VoxColors.graphiteChat,
    colorScheme: ColorScheme.dark(
      primary: VoxColors.blurple,
      secondary: VoxColors.emerald,
      error: VoxColors.crimson,
      surface: VoxColors.graphiteSidebar,
      onPrimary: Colors.white,
      onSurface: VoxColors.textPrimary,
    ),
    textTheme: const TextTheme(
      displaySmall: TextStyle(
        fontFamily: 'SpaceGrotesk',
        fontWeight: FontWeight.w700,
        fontSize: 30,
        color: VoxColors.textPrimary,
        letterSpacing: -0.5,
      ),
      headlineSmall: TextStyle(
        fontFamily: 'SpaceGrotesk',
        fontWeight: FontWeight.w700,
        fontSize: 20,
        color: VoxColors.textPrimary,
      ),
      titleLarge: TextStyle(
        fontFamily: 'SpaceGrotesk',
        fontWeight: FontWeight.w700,
        fontSize: 18,
        color: VoxColors.textPrimary,
      ),
      titleMedium: TextStyle(
        fontFamily: 'PlusJakartaSans',
        fontWeight: FontWeight.w600,
        fontSize: 15,
        color: VoxColors.textPrimary,
      ),
      bodyMedium: TextStyle(
        fontFamily: 'PlusJakartaSans',
        fontSize: 14,
        color: VoxColors.textPrimary,
        height: 1.4,
      ),
      bodySmall: TextStyle(
        fontFamily: 'PlusJakartaSans',
        fontSize: 12,
        color: VoxColors.textSecondary,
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
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: VoxColors.graphiteDeepest,
      hintStyle: const TextStyle(color: VoxColors.textMuted, fontSize: 14),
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
        foregroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
        textStyle: const TextStyle(
          fontFamily: 'PlusJakartaSans',
          fontWeight: FontWeight.w600,
          fontSize: 14,
        ),
      ),
    ),
    dividerColor: VoxColors.graphiteBorder,
  );
}
