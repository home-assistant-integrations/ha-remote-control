import 'package:adaptive_platform_ui/adaptive_platform_ui.dart';

import 'flutter_ui.dart';
import 'platform_style.dart';

/// Short, non-blocking notifications (snackbar / toast).
abstract final class AppNotification {
  static const Duration duration = Duration(seconds: 4);

  static void error(BuildContext context, String message) {
    final style = PlatformStyle.of(context);

    if (style.handledByPackage) {
      AdaptiveSnackBar.show(
        context,
        message: message,
        type: AdaptiveSnackBarType.error,
        duration: duration,
      );
      return;
    }

    if (style.isCupertino) {
      _CupertinoToast.show(context, message);
      return;
    }

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message), duration: duration));
  }
}

/// Minimal Cupertino-styled toast for macOS, where the package would show a
/// Material snackbar.
class _CupertinoToast extends StatefulWidget {
  const _CupertinoToast({required this.message, required this.onDone});

  final String message;
  final VoidCallback onDone;

  static OverlayEntry? _current;

  static void show(BuildContext context, String message) {
    final overlay = Overlay.maybeOf(context, rootOverlay: true);
    if (overlay == null) return;
    _current?.remove();
    late final OverlayEntry entry;
    entry = OverlayEntry(
      builder: (_) => _CupertinoToast(
        message: message,
        onDone: () {
          if (_current == entry) _current = null;
          if (entry.mounted) entry.remove();
        },
      ),
    );
    _current = entry;
    overlay.insert(entry);
  }

  @override
  State<_CupertinoToast> createState() => _CupertinoToastState();
}

class _CupertinoToastState extends State<_CupertinoToast> {
  @override
  void initState() {
    super.initState();
    Future<void>.delayed(AppNotification.duration, () {
      if (mounted) widget.onDone();
    });
  }

  @override
  Widget build(BuildContext context) {
    return Positioned(
      left: 16,
      right: 16,
      bottom: 32,
      child: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: CupertinoColors.systemRed.resolveFrom(context),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
                child: Text(
                  widget.message,
                  style: const TextStyle(
                    color: CupertinoColors.white,
                    fontSize: 15,
                    decoration: TextDecoration.none,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
