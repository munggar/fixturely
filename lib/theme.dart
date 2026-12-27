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

  static const lightCanvas = Color(0xFFF2F6F7);
  static const lightSurface = Color(0xFFFFFFFF);
  static const lightRaisedSurface = Color(0xFFEAF1F2);
  static const lightInk = Color(0xFF0B1730);
  static const lightMuted = Color(0xFF5A6B76);
  static const lightBorder = Color(0xFFD8E4E7);
  static const lightMint = Color(0xFF176B52);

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
  final active = dark ? FixturelyTokens.mint : FixturelyTokens.lightMint;
  final onSurface = dark ? Colors.white : FixturelyTokens.lightInk;
  final muted = dark ? FixturelyTokens.muted : FixturelyTokens.lightMuted;
  final border = dark ? FixturelyTokens.border : FixturelyTokens.lightBorder;

  return ThemeData(
    brightness: brightness,
    useMaterial3: true,
    scaffoldBackgroundColor: dark
        ? FixturelyTokens.navy
        : FixturelyTokens.lightCanvas,
    colorScheme: dark
        ? const ColorScheme.dark(
            primary: FixturelyTokens.mint,
            secondary: FixturelyTokens.blue,
            surface: FixturelyTokens.surface,
            onPrimary: FixturelyTokens.navy,
            onSecondary: FixturelyTokens.navy,
            onSurface: Colors.white,
          )
        : const ColorScheme.light(
            primary: FixturelyTokens.lightMint,
            secondary: Color(0xFF376DA8),
            surface: FixturelyTokens.lightSurface,
            onPrimary: Colors.white,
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
      backgroundColor: dark ? Colors.transparent : FixturelyTokens.navy,
      foregroundColor: Colors.white,
      elevation: 0,
      centerTitle: false,
      titleTextStyle: const TextStyle(
        fontSize: 21,
        fontWeight: FontWeight.w700,
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: dark
          ? FixturelyTokens.surface.withValues(alpha: .94)
          : FixturelyTokens.lightSurface.withValues(alpha: .98),
      indicatorColor: active.withValues(alpha: dark ? .18 : .13),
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
      indicatorColor: active.withValues(alpha: dark ? .18 : .13),
      selectedIconTheme: IconThemeData(color: active),
      unselectedIconTheme: IconThemeData(color: muted),
      selectedLabelTextStyle: TextStyle(
        color: active,
        fontWeight: FontWeight.w700,
      ),
      unselectedLabelTextStyle: TextStyle(color: muted),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: dark
          ? FixturelyTokens.surface
          : FixturelyTokens.lightSurface,
      selectedColor: active.withValues(alpha: .18),
      side: BorderSide(color: border),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(FixturelyTokens.radiusControl),
      ),
      labelStyle: TextStyle(color: muted),
      secondaryLabelStyle: TextStyle(
        color: active,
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
