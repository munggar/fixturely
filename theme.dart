import 'package:material_ui/material_ui.dart';

abstract final class FixturelyTokens {
  static const navy = Color(0xFF0B1730);
  static const surface = Color(0xFF162938);
  static const raisedSurface = Color(0xFF1B3040);
  static const mint = Color(0xFF8CF5D2);
  static const blue = Color(0xFF78A9FF);
  static const muted = Color(0xFFB9C5D2);
  static const border = Color(0x334B6070);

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

ThemeData fixturelyTheme() => ThemeData(
  brightness: Brightness.dark,
  useMaterial3: true,
  scaffoldBackgroundColor: FixturelyTokens.navy,
  colorScheme: const ColorScheme.dark(
    primary: FixturelyTokens.mint,
    secondary: FixturelyTokens.blue,
    surface: FixturelyTokens.surface,
    onPrimary: FixturelyTokens.navy,
    onSecondary: FixturelyTokens.navy,
    onSurface: Colors.white,
  ),
  dividerColor: FixturelyTokens.border,
  textTheme: const TextTheme(
    headlineSmall: TextStyle(fontSize: 26, fontWeight: FontWeight.w800),
    titleLarge: TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
    titleMedium: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
    bodyLarge: TextStyle(fontSize: 15, height: 1.4),
    bodyMedium: TextStyle(fontSize: 14, height: 1.35),
    labelLarge: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
  ),
  appBarTheme: const AppBarTheme(
    backgroundColor: Colors.transparent,
    foregroundColor: Colors.white,
    elevation: 0,
    centerTitle: false,
    titleTextStyle: TextStyle(fontSize: 21, fontWeight: FontWeight.w700),
  ),
  navigationBarTheme: NavigationBarThemeData(
    backgroundColor: FixturelyTokens.surface.withValues(alpha: .94),
    indicatorColor: FixturelyTokens.mint.withValues(alpha: .18),
    labelTextStyle: const WidgetStatePropertyAll(
      TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
    ),
  ),
  chipTheme: ChipThemeData(
    backgroundColor: FixturelyTokens.surface,
    selectedColor: FixturelyTokens.mint.withValues(alpha: .2),
    side: const BorderSide(color: FixturelyTokens.border),
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(FixturelyTokens.radiusControl),
    ),
    labelStyle: const TextStyle(color: FixturelyTokens.muted),
    secondaryLabelStyle: const TextStyle(
      color: FixturelyTokens.mint,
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
