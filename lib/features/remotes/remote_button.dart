import 'dart:async';

import 'package:flutter/gestures.dart' show LongPressGestureRecognizer;
import 'package:flutter/services.dart' show HapticFeedback;

import '../../dashboard/remote_model.dart';
import '../../ui/app_button.dart';
import '../../ui/flutter_ui.dart';
import 'mdi_icon.dart';

/// Delay before a held button starts repeating, and the repeat interval.
const Duration holdRepeatDelay = Duration(milliseconds: 500);
const Duration holdRepeatInterval = Duration(milliseconds: 250);

/// One remote key. Tapping calls [onTrigger]. For [ButtonNode.holdRepeats]
/// buttons, holding triggers after [holdRepeatDelay] and then every
/// [holdRepeatInterval] until released. Buttons with a
/// [ButtonNode.holdAction] call [onHold] once after [holdRepeatDelay]
/// instead.
class RemoteButton extends StatefulWidget {
  const RemoteButton({
    super.key,
    required this.node,
    required this.onTrigger,
    this.onHold,
  });

  final ButtonNode node;
  final VoidCallback onTrigger;
  final VoidCallback? onHold;

  @override
  State<RemoteButton> createState() => _RemoteButtonState();
}

class _RemoteButtonState extends State<RemoteButton> {
  Timer? _repeat;

  void _haptic() {
    if (defaultTargetPlatform == TargetPlatform.iOS ||
        defaultTargetPlatform == TargetPlatform.android) {
      HapticFeedback.lightImpact();
    }
  }

  void _trigger() {
    _haptic();
    widget.onTrigger();
  }

  void _hold() {
    _haptic();
    widget.onHold?.call();
  }

  void _startRepeat() {
    _repeat?.cancel();
    _trigger();
    _repeat = Timer.periodic(holdRepeatInterval, (_) => _trigger());
  }

  void _stopRepeat() {
    _repeat?.cancel();
    _repeat = null;
  }

  @override
  void dispose() {
    _stopRepeat();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final node = widget.node;
    final showName = node.showName && node.name.isNotEmpty;
    final showIcon = node.showIcon || !showName;

    final content = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (showIcon) Icon(resolveMdiIcon(node.icon), size: 26),
        if (showIcon && showName) const SizedBox(height: 4),
        if (showName)
          Text(
            node.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
          ),
      ],
    );

    final minHeight = node.height != null && node.height! >= 48
        ? node.height!
        : 56.0;
    Widget button = ConstrainedBox(
      constraints: BoxConstraints(minWidth: 48, minHeight: minHeight),
      child: AppButton.child(
        onPressed: node.enabled ? _trigger : null,
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
        child: content,
      ),
    );

    if (node.width != null) {
      button = SizedBox(
        width: node.width! < 48 ? 48 : node.width,
        child: button,
      );
    }

    final hasHold = node.holdAction is! NoAction && widget.onHold != null;
    if (hasHold) {
      button = RawGestureDetector(
        gestures: {
          LongPressGestureRecognizer:
              GestureRecognizerFactoryWithHandlers<LongPressGestureRecognizer>(
                () => LongPressGestureRecognizer(duration: holdRepeatDelay),
                (r) => r.onLongPress = _hold,
              ),
        },
        child: button,
      );
    } else if (node.enabled && node.holdRepeats) {
      button = RawGestureDetector(
        gestures: {
          LongPressGestureRecognizer:
              GestureRecognizerFactoryWithHandlers<LongPressGestureRecognizer>(
                () => LongPressGestureRecognizer(duration: holdRepeatDelay),
                (r) {
                  r.onLongPressStart = (_) => _startRepeat();
                  r.onLongPressEnd = (_) => _stopRepeat();
                  r.onLongPressCancel = _stopRepeat;
                },
              ),
        },
        child: button,
      );
    }

    return Semantics(
      button: true,
      enabled: node.enabled,
      label: node.name.isEmpty ? null : node.name,
      child: button,
    );
  }
}
