import 'flutter_ui.dart';

/// Shared accent colour (Home Assistant blue).
const Color appSeedColor = Color(0xFF03A9F4);

ThemeData materialTheme(Brightness brightness) => ThemeData(
  useMaterial3: true,
  colorScheme: ColorScheme.fromSeed(
    seedColor: appSeedColor,
    brightness: brightness,
  ),
);

/// Light/dark-aware Cupertino theme. Leaving [CupertinoThemeData.brightness]
/// unset lets it follow the platform brightness.
const CupertinoThemeData cupertinoTheme = CupertinoThemeData(
  primaryColor: CupertinoDynamicColor.withBrightness(
    color: Color(0xFF0288D1),
    darkColor: Color(0xFF4FC3F7),
  ),
);

CupertinoThemeData cupertinoThemeFor(Brightness brightness) =>
    cupertinoTheme.copyWith(brightness: brightness);
