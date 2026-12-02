import 'package:adaptive_platform_ui/adaptive_platform_ui.dart'
    show PlatformInfo;

import 'flutter_ui.dart';

/// The UI language the app renders in.
enum PlatformStyle {
  /// Cupertino widgets: iOS and macOS.
  cupertino,

  /// Material 3 widgets: Android, Windows, Linux (and anything else).
  material;

  /// Style for [platform]: Cupertino on iOS/macOS, Material 3 elsewhere.
  static PlatformStyle forPlatform(TargetPlatform platform) =>
      switch (platform) {
        TargetPlatform.iOS || TargetPlatform.macOS => PlatformStyle.cupertino,
        _ => PlatformStyle.material,
      };

  /// The style in effect for [context]: a [PlatformStyleScope] override if
  /// present, otherwise derived from [defaultTargetPlatform].
  static PlatformStyle of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<PlatformStyleScope>()?.style ??
      forPlatform(defaultTargetPlatform);

  bool get isCupertino => this == PlatformStyle.cupertino;

  /// Whether `adaptive_platform_ui` renders this style by itself on the
  /// current OS.
  ///
  /// The package decides per widget with `dart:io Platform.isIOS` and falls
  /// back to Material on every other OS. It therefore matches the requested
  /// style on iOS (Cupertino) and on Android/Windows/Linux (Material), but not
  /// on macOS, where the wrappers in `lib/ui` render Flutter's Cupertino
  /// widgets themselves.
  bool get handledByPackage =>
      isCupertino ? PlatformInfo.isIOS : !PlatformInfo.isIOS;
}

/// Overrides the [PlatformStyle] for a subtree (used by tests and previews).
class PlatformStyleScope extends InheritedWidget {
  const PlatformStyleScope({
    super.key,
    required this.style,
    required super.child,
  });

  final PlatformStyle style;

  @override
  bool updateShouldNotify(PlatformStyleScope oldWidget) =>
      style != oldWidget.style;
}
