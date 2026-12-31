import 'package:material_ui/material_ui.dart';

/// Noel edition palette: deep fir-green shell, snow-white ivory, Christmas
/// berry red and warm golden lights. The layout stays 1:1 with the reference
/// hardware; only the material, palette and ornaments change.
class SamplerColors {
  // Pine-green flocked shell.
  static const shell = Color(0xFF2A6B52);
  static const shellHighlight = Color(0xFF3E8467);
  static const shellShadow = Color(0xFF174535);
  static const displayFrame = Color(0xFF10261E);
  static const displayBg = Color(0xFF07110D);
  // Warm gold LED digits (replacing the medieval orange-red segments).
  static const segment = Color(0xFFFFC857);
  static const segmentDim = Color(0xFF4A3718);
  static const padSurface = Color(0xFF17352C);
  static const padEdge = Color(0xFF071812);
  static const padActive = Color(0xFFE8563C);
  static const bone = Color(0xFFF7EFDD);
  static const boneInk = Color(0xFF7A1B22);
  static const accentRed = Color(0xFFD64238);
  static const accentGreen = Color(0xFF1F5A45);
  static const ink = Color(0xFF14251E);

  // Extra Noel accents.
  static const gold = Color(0xFFFFC857);
  static const goldDeep = Color(0xFFD79B2E);
  static const holly = Color(0xFF2E7A58);
  static const berry = Color(0xFFD64238);
  static const snow = Color(0xFFFFFAF0);
  static const pineDeep = Color(0xFF0E2B21);
  static const cocoa = Color(0xFF3A1F1A);
  static const candy = Color(0xFFF6EDDD);

  // Studio palette: midnight pine, fir-green cards, gold lines and berry
  // accents, warm cream text.
  static const studioBg = Color(0xFF0B1B17);
  static const studioSurface = Color(0xFF122922);
  static const studioRaised = Color(0xFF1C3A31);
  static const studioLine = Color(0xFF3D6253);
  static const textPrimary = Color(0xFFF4EBD8);
  static const textSecondary = Color(0xFFD9C69D);
  static const textTertiary = Color(0xFF9E9176);
  static const accent = Color(0xFFD64238);
  static const accentBright = Color(0xFFFFD98A);
  static const accentMuted = Color(0xFF4A1D22);
  static const danger = Color(0xFFF26B5A);
  static const warning = Color(0xFFF2C879);
  static const success = Color(0xFF8CC9A3);
}

/// Hardware-caption blackletter kept for legibility of the original key names.
const String kGothicFont = 'UnifrakturCook';
const List<String> kGothicFallback = ['RuslanDisplay'];

/// Festive display face reserved for the Noel wordmark and loading/hero title.
const String kNoelFont = 'MountainsOfChristmas';

/// Clean K.O.-style technical typeface for every control name, key caption,
/// section title, sheet heading and service label.
const String kUiFont = 'BarlowCondensed';
const List<String> kUiFallback = ['RuslanDisplay'];

ThemeData buildSamplerTheme() {
  final base = ThemeData(
    brightness: Brightness.dark,
    useMaterial3: true,
    fontFamily: 'BarlowCondensed',
  );
  final textTheme = base.textTheme.apply(
    fontFamily: 'BarlowCondensed',
    fontFamilyFallback: kGothicFallback,
    bodyColor: SamplerColors.textPrimary,
    displayColor: SamplerColors.textPrimary,
  );
  return base.copyWith(
    scaffoldBackgroundColor: SamplerColors.studioBg,
    colorScheme: const ColorScheme.dark(
      primary: SamplerColors.accent,
      onPrimary: SamplerColors.bone,
      secondary: SamplerColors.accentBright,
      surface: SamplerColors.studioSurface,
      onSurface: SamplerColors.textPrimary,
      error: SamplerColors.danger,
    ),
    textTheme: textTheme,
    primaryTextTheme: base.primaryTextTheme.apply(
      fontFamily: 'BarlowCondensed',
      fontFamilyFallback: kGothicFallback,
      bodyColor: SamplerColors.textPrimary,
      displayColor: SamplerColors.textPrimary,
    ),
    snackBarTheme: const SnackBarThemeData(
      backgroundColor: SamplerColors.studioRaised,
      contentTextStyle: TextStyle(
        fontFamily: kUiFont,
        fontFamilyFallback: kUiFallback,
        fontSize: 17,
        fontWeight: FontWeight.w500,
        letterSpacing: 0.5,
        height: 1.3,
        color: SamplerColors.textPrimary,
      ),
      behavior: SnackBarBehavior.floating,
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: Colors.transparent,
      modalBackgroundColor: Colors.transparent,
    ),
    dividerTheme:
        const DividerThemeData(color: SamplerColors.studioLine, thickness: 1),
    visualDensity: VisualDensity.compact,
  );
}

/// Common text styles used across the instrument panel and Studio.
class PanelText {
  static const label = TextStyle(
    fontFamily: kUiFont,
    fontFamilyFallback: kUiFallback,
    fontSize: 13,
    fontWeight: FontWeight.w600,
    letterSpacing: 0.7,
    color: SamplerColors.ink,
  );

  static const gothic = TextStyle(
    fontFamily: kNoelFont,
    fontSize: 34,
    height: 1.0,
    color: SamplerColors.bone,
    shadows: [
      Shadow(color: Color(0x88000000), offset: Offset(0, 2), blurRadius: 2),
    ],
  );

  static const studioTitle = TextStyle(
    fontFamily: kUiFont,
    fontFamilyFallback: kUiFallback,
    fontSize: 29,
    fontWeight: FontWeight.w600,
    letterSpacing: 1.0,
    height: 1.08,
    color: SamplerColors.textPrimary,
  );

  static const studioBody = TextStyle(
    fontFamily: 'BarlowCondensed',
    fontFamilyFallback: kGothicFallback,
    fontSize: 16.5,
    height: 1.3,
    color: SamplerColors.textPrimary,
  );

  static const studioSecondary = TextStyle(
    fontFamily: 'BarlowCondensed',
    fontFamilyFallback: kGothicFallback,
    fontSize: 15,
    height: 1.3,
    color: SamplerColors.textSecondary,
  );

  static const studioCaption = TextStyle(
    fontFamily: 'BarlowCondensed',
    fontFamilyFallback: kGothicFallback,
    fontSize: 13,
    letterSpacing: 0.8,
    fontWeight: FontWeight.w400,
    color: SamplerColors.textTertiary,
  );
}
