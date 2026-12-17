import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:material_ui/material_ui.dart';

/// MANIS design tokens, mirrored from the design system's tokens.json:
/// https://claude.ai/artifact/51o4DT1bqRRDKLkCcVkPXd
class ManisColors {
  const ManisColors({
    required this.surface,
    required this.surfaceRaised,
    required this.ink,
    required this.inkMuted,
    required this.line,
    required this.lineStrong,
    required this.blush,
    required this.inkOnBlush,
    required this.blushSoft,
    required this.action,
    required this.onAction,
    required this.wine,
    required this.rose,
    required this.success,
    required this.successSoft,
    required this.warning,
    required this.warningSoft,
    required this.danger,
    required this.dangerSoft,
  });

  final Color surface, surfaceRaised, ink, inkMuted, line, lineStrong;
  final Color blush, inkOnBlush, blushSoft, action, onAction, wine, rose;
  final Color success, successSoft, warning, warningSoft, danger, dangerSoft;

  static const light = ManisColors(
    surface: Color(0xFFFFF9FA),
    surfaceRaised: Color(0xFFFFFFFF),
    ink: Color(0xFF2B2228),
    inkMuted: Color(0xFF65545F),
    line: Color(0xFFE9DCE3),
    lineStrong: Color(0xFF8A7683),
    blush: Color(0xFFEFD5E2),
    inkOnBlush: Color(0xFF2B2228),
    blushSoft: Color(0xFFF5EAF0),
    action: Color(0xFF71384F),
    onAction: Color(0xFFFFFFFF),
    wine: Color(0xFF59243D),
    rose: Color(0xFFA0476B),
    success: Color(0xFF245B42),
    successSoft: Color(0xFFE3F0E8),
    warning: Color(0xFF794B18),
    warningSoft: Color(0xFFF8E9D1),
    danger: Color(0xFF882D3E),
    dangerSoft: Color(0xFFFBE1E2),
  );

  static const dark = ManisColors(
    surface: Color(0xFF1C1418),
    surfaceRaised: Color(0xFF271C21),
    ink: Color(0xFFF6ECE9),
    inkMuted: Color(0xFFB9A9AE),
    line: Color(0xFF3A2C32),
    lineStrong: Color(0xFF7A6A70),
    blush: Color(0xFFEAA9C1),
    inkOnBlush: Color(0xFF2B1A21),
    blushSoft: Color(0xFF3D2631),
    action: Color(0xFFF6ECE9),
    onAction: Color(0xFF2B1A21),
    wine: Color(0xFFC25A78),
    rose: Color(0xFFF28AAB),
    success: Color(0xFF8FD3AE),
    successSoft: Color(0xFF1F3329),
    warning: Color(0xFFF2BD6B),
    warningSoft: Color(0xFF3A2C16),
    danger: Color(0xFFFF9AAA),
    dangerSoft: Color(0xFF40202A),
  );

  /// The token set for the current theme brightness.
  static ManisColors of(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark ? dark : light;
}

/// Spacing and radius tokens.
abstract final class ManisSpace {
  static const s1 = 4.0, s2 = 8.0, s3 = 12.0, s4 = 16.0, s6 = 24.0, s8 = 32.0;
}

abstract final class ManisRadius {
  static const sm = 12.0, md = 16.0, lg = 28.0, pill = 999.0;
}

// Inter 400/500/600/700 is bundled in assets/fonts and declared in
// pubspec.yaml; the Figma hi-fi wireframes use it for every text role.
const _sans = 'Inter';
const _serif = _sans; // titles are Inter Bold, not a serif display face

ThemeData manisTheme(Brightness brightness) {
  final c = brightness == Brightness.dark
      ? ManisColors.dark
      : ManisColors.light;
  TextStyle t(
    double size,
    double line,
    FontWeight w, {
    String family = _sans,
    Color? color,
    double spacing = 0,
  }) => TextStyle(
    fontFamily: family,
    fontSize: size,
    height: line / size,
    fontWeight: w,
    color: color ?? c.ink,
    letterSpacing: spacing,
  );

  final pill = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(ManisRadius.pill),
  );
  const buttonSize = Size(64, 48);
  final label = t(15, 18, FontWeight.w500);

  return ThemeData(
    // MANIS ships on iPhone/iPad only (PRODUCT.md); pinning iOS also makes
    // Windows dev runs and widget tests render what the iPhone shows.
    platform: TargetPlatform.iOS,
    adaptations: const [_ManisSwitchAdaptation()],
    // iOS has no ink ripple; taps show the pressed highlight instead.
    splashFactory: NoSplash.splashFactory,
    highlightColor: c.line.withValues(alpha: 0.6),
    brightness: brightness,
    cupertinoOverrideTheme: CupertinoThemeData(
      brightness: brightness,
      primaryColor: c.action,
    ),
    fontFamily: _sans,
    scaffoldBackgroundColor: c.surface,
    colorScheme: ColorScheme(
      brightness: brightness,
      primary: c.action,
      onPrimary: c.onAction,
      secondary: c.blush,
      onSecondary: c.inkOnBlush,
      secondaryContainer: c.blushSoft,
      onSecondaryContainer: c.ink,
      tertiary: c.rose,
      onTertiary: c.surfaceRaised,
      error: c.danger,
      onError: c.surfaceRaised,
      errorContainer: c.dangerSoft,
      onErrorContainer: c.danger,
      surface: c.surfaceRaised,
      onSurface: c.ink,
      onSurfaceVariant: c.inkMuted,
      outline: c.lineStrong,
      outlineVariant: c.line,
    ),
    textTheme: TextTheme(
      displayMedium: t(
        29,
        38,
        FontWeight.w700,
        family: _serif,
      ), // display / screen title
      headlineSmall: t(23, 30, FontWeight.w600, family: _serif), // app bar
      titleLarge: t(24, 28, FontWeight.w700, family: _serif), // price
      titleSmall: t(15, 20, FontWeight.w600), // heading
      // Text fields, list and switch rows. Without it Material's default
      // (16/24, +0.5 tracking) applies, off the token scale.
      bodyLarge: t(16, 22, FontWeight.w400), // input
      bodyMedium: t(14, 20, FontWeight.w400), // body
      labelLarge: t(14, 18, FontWeight.w500), // label
      // Status labels and tab labels; caption size at label weight.
      labelMedium: t(12, 16, FontWeight.w500), // label-sm
      bodySmall: t(12, 16, FontWeight.w400, color: c.inkMuted), // caption
      // Eyebrow, e.g. "BY.CASHLYN / SALON SCHEDULE": 10/13 bold, 1.3 tracking.
      labelSmall: t(10, 13, FontWeight.w700, spacing: 1.3, color: c.action),
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: c.surface,
      foregroundColor: c.ink,
      elevation: 0,
      scrolledUnderElevation: 0,
      titleTextStyle: t(23, 30, FontWeight.w600),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: c.surfaceRaised,
      indicatorColor: c.blushSoft,
      surfaceTintColor: Colors.transparent,
      labelTextStyle: WidgetStateProperty.resolveWith(
        (s) => t(
          11,
          14,
          s.contains(WidgetState.selected) ? FontWeight.w600 : FontWeight.w500,
          color: s.contains(WidgetState.selected) ? c.action : c.inkMuted,
        ),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: c.action,
        foregroundColor: c.onAction,
        minimumSize: buttonSize,
        shape: pill,
        textStyle: label,
      ),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      // The blush "Book Appointment" pill.
      style: ElevatedButton.styleFrom(
        backgroundColor: c.blush,
        foregroundColor: c.inkOnBlush,
        elevation: 0,
        minimumSize: buttonSize,
        shape: pill,
        textStyle: label,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: c.ink,
        side: BorderSide(color: c.lineStrong),
        minimumSize: buttonSize,
        shape: pill,
        textStyle: label,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(foregroundColor: c.ink, shape: pill),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: c.surfaceRaised,
      selectedColor: c.blush,
      labelStyle: t(14, 18, FontWeight.w500),
      secondaryLabelStyle: t(14, 18, FontWeight.w500, color: c.inkOnBlush),
      side: BorderSide(color: c.line),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(ManisRadius.sm),
      ),
      showCheckmark: false,
    ),
    cardTheme: CardThemeData(
      color: c.surfaceRaised,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(ManisRadius.md),
        side: BorderSide(color: c.line),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: c.surfaceRaised,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(ManisRadius.sm),
        borderSide: BorderSide(color: c.lineStrong),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(ManisRadius.sm),
        borderSide: BorderSide(color: c.lineStrong),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(ManisRadius.sm),
        borderSide: BorderSide(color: c.action, width: 2),
      ),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: c.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(ManisRadius.lg),
        ),
      ),
    ),
    dividerTheme: DividerThemeData(color: c.line, thickness: 1),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected)
            ? c.onAction
            : (brightness == Brightness.dark ? c.inkMuted : c.surfaceRaised),
      ),
      trackColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? c.action : c.line,
      ),
      trackOutlineColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected)
            ? Colors.transparent
            : c.lineStrong,
      ),
    ),
  );
}

/// Lets Switch.adaptive keep the brand switchTheme on iOS (the default
/// adaptation returns an empty theme there).
class _ManisSwitchAdaptation extends Adaptation<SwitchThemeData> {
  const _ManisSwitchAdaptation();

  @override
  SwitchThemeData adapt(ThemeData theme, SwitchThemeData defaultValue) =>
      defaultValue;
}
