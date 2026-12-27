import 'package:material_ui/material_ui.dart';

abstract final class FixturelyTokens {
  static const navy = Color(0xFF0B1730);
  static const surface = Color(0xFF162938);
  static const raisedSurface = Color(0xFF1B3040);
  static const mint = Color(0xFF8CF5D2);
  static const blue = Color(0xFF78A9FF);
  static const liveRed = Color(0xFFFF716B);
  static const muted = Color(0xFFB9C5D2);
  static const border = Color(0x334B6070);

  // The light theme uses a warm stone and indigo palette. Mint remains the
  // same brand accent in both themes so navigation and live cues stay familiar.
  static const lightCanvas = Color(0xFFF5F4F0);
  static const lightSurface = Color(0xFFFFFFFF);
  static const lightRaisedSurface = Color(0xFFEEF0F5);
  static const lightInk = Color(0xFF202942);
  static const lightMuted = Color(0xFF667085);
  static const lightBorder = Color(0xFFDCE1EA);
  static const lightMint = mint;
  static const lightBlue = Color(0xFF4967B2);
  static const lightLiveRed = Color(0xFFD94F5C);
  static const lightGlass = Color(0xE8FFFFFF);

  static const radiusControl = 14.0;
  static const radiusCard = 20.0;
  static const radiusPanel = 24.0;

  static const spaceXs = 4.0;
  static const spaceSm = 8.0;
  static const spaceMd = 12.0;
  static const spaceLg = 16.0;
  static const spaceXl = 24.0;

  static const motionFast = Duration(milliseconds: 160);
  static const motionStandard = Duration(milliseconds: 220);
}

ThemeData fixturelyTheme({required Brightness brightness}) {
  final dark = brightness == Brightness.dark;
  final active = FixturelyTokens.mint;
  final onSurface = dark ? Colors.white : FixturelyTokens.lightInk;
  final muted = dark ? FixturelyTokens.muted : FixturelyTokens.lightMuted;
  final border = dark ? FixturelyTokens.border : FixturelyTokens.lightBorder;
  final secondary = dark ? FixturelyTokens.blue : FixturelyTokens.lightBlue;

  return ThemeData(
    brightness: brightness,
    useMaterial3: true,
    scaffoldBackgroundColor: dark
        ? FixturelyTokens.navy
        : FixturelyTokens.lightCanvas,
    colorScheme: dark
        ? ColorScheme.dark(
            primary: FixturelyTokens.mint,
            secondary: secondary,
            surface: FixturelyTokens.surface,
            onPrimary: FixturelyTokens.navy,
            onSecondary: FixturelyTokens.navy,
            onSurface: Colors.white,
          )
        : ColorScheme.light(
            primary: FixturelyTokens.lightMint,
            secondary: secondary,
            surface: FixturelyTokens.lightSurface,
            onPrimary: FixturelyTokens.lightInk,
            onSecondary: Colors.white,
            onSurface: FixturelyTokens.lightInk,
          ),
    dividerColor: border,
    textTheme: TextTheme(
      headlineSmall: TextStyle(
        fontSize: 26,
        fontWeight: FontWeight.w800,
        color: onSurface,
      ),
      titleLarge: TextStyle(
        fontSize: 22,
        fontWeight: FontWeight.w700,
        color: onSurface,
      ),
      titleMedium: TextStyle(
        fontSize: 16,
        fontWeight: FontWeight.w600,
        color: onSurface,
      ),
      bodyLarge: TextStyle(fontSize: 15, height: 1.4, color: onSurface),
      bodyMedium: TextStyle(fontSize: 14, height: 1.35, color: onSurface),
      labelLarge: TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.w600,
        color: onSurface,
      ),
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: dark ? Colors.transparent : FixturelyTokens.lightSurface,
      foregroundColor: onSurface,
      elevation: 0,
      centerTitle: false,
      titleTextStyle: TextStyle(
        fontSize: 21,
        fontWeight: FontWeight.w700,
        color: onSurface,
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: dark
          ? FixturelyTokens.surface.withValues(alpha: .94)
          : FixturelyTokens.lightSurface.withValues(alpha: .98),
      indicatorColor: active.withValues(alpha: dark ? .18 : .48),
      iconTheme: WidgetStateProperty.resolveWith((states) {
        final selected = states.contains(WidgetState.selected);
        return IconThemeData(color: selected ? active : muted, size: 23);
      }),
      labelTextStyle: WidgetStateProperty.resolveWith((states) {
        final selected = states.contains(WidgetState.selected);
        return TextStyle(
          color: selected ? active : muted,
          fontSize: 11,
          fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
        );
      }),
    ),
    navigationRailTheme: NavigationRailThemeData(
      backgroundColor: dark
          ? FixturelyTokens.surface.withValues(alpha: .48)
          : FixturelyTokens.lightSurface,
      indicatorColor: active.withValues(alpha: dark ? .18 : .48),
      selectedIconTheme: IconThemeData(color: dark ? active : onSurface),
      unselectedIconTheme: IconThemeData(color: muted),
      selectedLabelTextStyle: TextStyle(
        color: dark ? active : onSurface,
        fontWeight: FontWeight.w700,
      ),
      unselectedLabelTextStyle: TextStyle(color: muted),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: dark
          ? FixturelyTokens.surface
          : FixturelyTokens.lightSurface,
      selectedColor: active.withValues(alpha: dark ? .18 : .42),
      side: BorderSide(color: border),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(FixturelyTokens.radiusControl),
      ),
      labelStyle: TextStyle(color: muted),
      secondaryLabelStyle: TextStyle(
        color: dark ? active : onSurface,
        fontWeight: FontWeight.w700,
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(FixturelyTokens.radiusControl),
        ),
        minimumSize: const Size(48, 48),
      ),
    ),
  );
}
