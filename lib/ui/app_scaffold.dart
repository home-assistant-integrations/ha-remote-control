import 'package:adaptive_platform_ui/adaptive_platform_ui.dart';

import 'flutter_ui.dart';
import 'platform_style.dart';

/// An icon action in the app bar / navigation bar.
class AppBarActionSpec {
  const AppBarActionSpec({
    required this.icon,
    required this.label,
    required this.onPressed,
    this.cupertinoIcon,
  });

  /// Material icon.
  final IconData icon;

  /// Icon used in the Cupertino style; falls back to [icon].
  final IconData? cupertinoIcon;

  /// Accessible label / tooltip.
  final String label;

  final VoidCallback onPressed;

  IconData iconFor(PlatformStyle style) =>
      style.isCupertino ? (cupertinoIcon ?? icon) : icon;
}

/// Page scaffold with a platform-styled app bar.
///
/// Uses the classic Cupertino navigation bar on iOS (not the iOS 26 native
/// fixed toolbar), so the app looks the same on every iOS version and
/// `Navigator.of(context)` in actions always resolves to the page navigator.
class AppScaffold extends StatelessWidget {
  const AppScaffold({
    super.key,
    this.title,
    this.titleWidget,
    this.actions = const [],
    required this.body,
  });

  final String? title;
  final Widget? titleWidget;
  final List<AppBarActionSpec> actions;
  final Widget body;

  @override
  Widget build(BuildContext context) {
    final style = PlatformStyle.of(context);

    if (style.handledByPackage) {
      return AdaptiveScaffold(
        useFixedToolbar: false,
        appBar: AdaptiveAppBar(
          title: title,
          titleWidget: titleWidget,
          useNativeToolbar: false,
          actions: [
            for (final a in actions)
              AdaptiveAppBarAction(
                icon: a.iconFor(style),
                label: a.label,
                onPressed: a.onPressed,
              ),
          ],
        ),
        body: style.isCupertino ? SafeArea(child: body) : body,
      );
    }

    if (style.isCupertino) {
      return CupertinoPageScaffold(
        navigationBar: CupertinoNavigationBar(
          middle: titleWidget ?? (title != null ? Text(title!) : null),
          trailing: actions.isEmpty
              ? null
              : Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (final a in actions)
                      CupertinoButton(
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        onPressed: a.onPressed,
                        child: Semantics(
                          label: a.label,
                          child: Icon(a.iconFor(style)),
                        ),
                      ),
                  ],
                ),
        ),
        child: SafeArea(child: body),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: titleWidget ?? (title != null ? Text(title!) : null),
        actions: [
          for (final a in actions)
            IconButton(
              icon: Icon(a.iconFor(style)),
              tooltip: a.label,
              onPressed: a.onPressed,
            ),
        ],
      ),
      body: body,
    );
  }
}
