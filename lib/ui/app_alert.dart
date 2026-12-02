import 'dart:async';

import 'package:adaptive_platform_ui/adaptive_platform_ui.dart';

import 'flutter_ui.dart';
import 'platform_style.dart';

/// Platform-styled alert dialogs.
abstract final class AppAlert {
  /// Shows a confirm/cancel dialog. Completes with `true` when confirmed.
  static Future<bool> confirm(
    BuildContext context, {
    required String title,
    String? message,
    required String confirmLabel,
    String cancelLabel = 'Cancel',
    bool destructive = false,
  }) {
    final style = PlatformStyle.of(context);

    if (style.handledByPackage) {
      final result = Completer<bool>();
      AdaptiveAlertDialog.show(
        context: context,
        title: title,
        message: message,
        actions: [
          AlertAction(
            title: cancelLabel,
            style: AlertActionStyle.cancel,
            onPressed: () {
              if (!result.isCompleted) result.complete(false);
            },
          ),
          AlertAction(
            title: confirmLabel,
            style: destructive
                ? AlertActionStyle.destructive
                : AlertActionStyle.primary,
            onPressed: () {
              if (!result.isCompleted) result.complete(true);
            },
          ),
        ],
      ).then((_) {
        if (!result.isCompleted) result.complete(false);
      });
      return result.future;
    }

    if (style.isCupertino) {
      return showCupertinoDialog<bool>(
        context: context,
        builder: (dialogContext) => CupertinoAlertDialog(
          title: Text(title),
          content: message != null ? Text(message) : null,
          actions: [
            CupertinoDialogAction(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: Text(cancelLabel),
            ),
            CupertinoDialogAction(
              isDefaultAction: !destructive,
              isDestructiveAction: destructive,
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: Text(confirmLabel),
            ),
          ],
        ),
      ).then((value) => value ?? false);
    }

    return showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(title),
        content: message != null ? Text(message) : null,
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(cancelLabel),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(confirmLabel),
          ),
        ],
      ),
    ).then((value) => value ?? false);
  }
}
