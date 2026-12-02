import 'package:adaptive_platform_ui/adaptive_platform_ui.dart';

import 'flutter_ui.dart';
import 'platform_style.dart';
import 'themes.dart';

const _supportedLocales = <Locale>[Locale('en'), Locale('de')];

/// App root in the platform's UI language, following system light/dark mode.
///
/// Uses [AdaptiveApp] where the package renders the wanted style, and a
/// plain [CupertinoApp] on macOS (see [PlatformStyle.handledByPackage]).
class AppShell extends StatelessWidget {
  const AppShell({
    super.key,
    required this.home,
    this.title = 'HA Remote',
    this.navigatorKey,
  });

  final Widget home;
  final String title;
  final GlobalKey<NavigatorState>? navigatorKey;

  @override
  Widget build(BuildContext context) {
    final style = PlatformStyle.of(context);

    if (style.handledByPackage) {
      return AdaptiveApp(
        navigatorKey: navigatorKey,
        title: title,
        home: home,
        themeMode: ThemeMode.system,
        materialLightTheme: materialTheme(Brightness.light),
        materialDarkTheme: materialTheme(Brightness.dark),
        cupertinoLightTheme: cupertinoThemeFor(Brightness.light),
        cupertinoDarkTheme: cupertinoThemeFor(Brightness.dark),
        localizationsDelegates: sdkLocalizationsDelegates,
        supportedLocales: _supportedLocales,
      );
    }

    if (style.isCupertino) {
      return CupertinoApp(
        navigatorKey: navigatorKey,
        title: title,
        home: home,
        theme: cupertinoTheme,
        debugShowCheckedModeBanner: false,
        localizationsDelegates: sdkLocalizationsDelegates,
        supportedLocales: _supportedLocales,
      );
    }

    return MaterialApp(
      navigatorKey: navigatorKey,
      title: title,
      home: home,
      themeMode: ThemeMode.system,
      theme: materialTheme(Brightness.light),
      darkTheme: materialTheme(Brightness.dark),
      debugShowCheckedModeBanner: false,
      localizationsDelegates: sdkLocalizationsDelegates,
      supportedLocales: _supportedLocales,
    );
  }
}
