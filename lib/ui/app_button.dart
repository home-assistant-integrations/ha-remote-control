import 'package:adaptive_platform_ui/adaptive_platform_ui.dart';

import 'flutter_ui.dart';
import 'platform_style.dart';

enum AppButtonVariant {
  /// Primary action.
  filled,

  /// Subtle, tinted background (remote keys).
  tonal,

  /// Text-only.
  plain,
}

/// Platform-styled button showing a [label] or an arbitrary [child].
class AppButton extends StatelessWidget {
  const AppButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.variant = AppButtonVariant.filled,
    this.destructive = false,
  }) : child = null,
       padding = null;

  const AppButton.child({
    super.key,
    required this.child,
    required this.onPressed,
    this.variant = AppButtonVariant.tonal,
    this.padding,
  }) : label = null,
       destructive = false;

  final String? label;
  final Widget? child;

  /// `null` disables the button.
  final VoidCallback? onPressed;
  final AppButtonVariant variant;
  final bool destructive;
  final EdgeInsetsGeometry? padding;

  bool get _enabled => onPressed != null;

  @override
  Widget build(BuildContext context) {
    final style = PlatformStyle.of(context);
    final content = child ?? Text(label!);

    if (style.handledByPackage) {
      final adaptiveStyle = switch (variant) {
        AppButtonVariant.filled => AdaptiveButtonStyle.filled,
        AppButtonVariant.tonal => AdaptiveButtonStyle.tinted,
        AppButtonVariant.plain => AdaptiveButtonStyle.plain,
      };
      return AdaptiveButton.child(
        onPressed: onPressed ?? () {},
        enabled: _enabled,
        style: adaptiveStyle,
        padding: padding,
        useNative: false,
        color: destructive ? _destructiveColor(style) : null,
        child: content,
      );
    }

    if (style.isCupertino) {
      return switch (variant) {
        AppButtonVariant.filled => CupertinoButton.filled(
          onPressed: onPressed,
          padding: padding,
          child: content,
        ),
        AppButtonVariant.tonal => CupertinoButton.tinted(
          onPressed: onPressed,
          padding: padding,
          child: content,
        ),
        AppButtonVariant.plain => CupertinoButton(
          onPressed: onPressed,
          padding: padding,
          child: destructive
              ? DefaultTextStyle.merge(
                  style: const TextStyle(color: CupertinoColors.destructiveRed),
                  child: content,
                )
              : content,
        ),
      };
    }

    final buttonStyle = ButtonStyle(
      padding: padding == null ? null : WidgetStatePropertyAll(padding),
      foregroundColor: destructive
          ? WidgetStatePropertyAll(Theme.of(context).colorScheme.error)
          : null,
    );
    return switch (variant) {
      AppButtonVariant.filled => FilledButton(
        onPressed: onPressed,
        style: buttonStyle,
        child: content,
      ),
      AppButtonVariant.tonal => FilledButton.tonal(
        onPressed: onPressed,
        style: buttonStyle,
        child: content,
      ),
      AppButtonVariant.plain => TextButton(
        onPressed: onPressed,
        style: buttonStyle,
        child: content,
      ),
    };
  }

  Color _destructiveColor(PlatformStyle style) => style.isCupertino
      ? CupertinoColors.destructiveRed
      : const Color(0xFFB3261E);
}
