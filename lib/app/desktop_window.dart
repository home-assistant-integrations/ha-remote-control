import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show debugPrint, kIsWeb;
import 'package:flutter/widgets.dart'
    show Alignment, Offset, Rect, Size, WidgetsFlutterBinding;
import 'package:screen_retriever/screen_retriever.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:window_manager/window_manager.dart';

import '../core/window_bounds.dart';

/// Window size for a first start (remote-sized), and the smallest allowed.
const defaultWindowSize = Size(440, 800);
const minimumWindowSize = Size(320, 480);

const _prefsKey = 'window_bounds';

bool get isDesktop =>
    !kIsWeb && (Platform.isMacOS || Platform.isWindows || Platform.isLinux);

/// Restores the saved window size, position and maximized state before the
/// first frame and keeps them saved. No-op on mobile. Never throws: on any
/// failure the window is shown with its defaults.
Future<void> initDesktopWindow() async {
  if (!isDesktop) return;
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await windowManager.ensureInitialized();
    final prefs = await SharedPreferences.getInstance();
    final saved = WindowBounds.decode(prefs.getString(_prefsKey));
    final bounds = saved?.visibleOn(await _displayAreas());

    await windowManager.waitUntilReadyToShow(
      const WindowOptions(minimumSize: minimumWindowSize),
      () async {
        if (bounds != null) {
          await windowManager.setBounds(bounds.rect);
          if (bounds.maximized) await windowManager.maximize();
        } else {
          await windowManager.setSize(defaultWindowSize);
          await windowManager.setAlignment(Alignment.center);
        }
        await windowManager.show();
        await windowManager.focus();
      },
    );
    windowManager.addListener(_BoundsSaver(prefs, bounds));
    await windowManager.setPreventClose(true);
  } on Object catch (e) {
    debugPrint('Window state unavailable: $e');
    try {
      await windowManager.show();
    } on Object {
      // The native window is shown by the runner anyway on Windows/Linux.
    }
  }
}

Future<List<Rect>> _displayAreas() async {
  try {
    return [
      for (final d in await screenRetriever.getAllDisplays())
        (d.visiblePosition ?? Offset.zero) & (d.visibleSize ?? d.size),
    ];
  } on Object {
    return const [];
  }
}

/// Saves the bounds shortly after moves/resizes, on maximize changes and on
/// close. Only the normal (not maximized / full-screen) frame is recorded, so
/// un-maximizing after a restart returns to it.
class _BoundsSaver extends WindowListener {
  _BoundsSaver(this.prefs, this.last);

  final SharedPreferences prefs;
  WindowBounds? last;
  Timer? _debounce;

  void _schedule() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 500), _save);
  }

  Future<void> _save() async {
    _debounce?.cancel();
    try {
      final maximized = await windowManager.isMaximized();
      if (await windowManager.isFullScreen() ||
          await windowManager.isMinimized()) {
        return;
      }
      WindowBounds? next;
      if (maximized) {
        next = last?.copyWith(maximized: true);
      } else {
        final r = await windowManager.getBounds();
        next = WindowBounds(
          x: r.left,
          y: r.top,
          width: r.width,
          height: r.height,
        );
      }
      if (next == null || next == last) return;
      last = next;
      await prefs.setString(_prefsKey, next.encode());
    } on Object catch (e) {
      debugPrint('Saving window bounds failed: $e');
    }
  }

  @override
  void onWindowResize() => _schedule();
  @override
  void onWindowResized() => _schedule();
  @override
  void onWindowMove() => _schedule();
  @override
  void onWindowMoved() => _schedule();
  @override
  void onWindowMaximize() => _schedule();
  @override
  void onWindowUnmaximize() => _schedule();

  @override
  Future<void> onWindowClose() async {
    await _save();
    await windowManager.destroy();
  }
}
