import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app/app.dart';
import 'app/desktop_window.dart';
import 'ui/flutter_ui.dart';

Future<void> main() async {
  // Desktop: restore the last window size and position before the first
  // frame. No-op on iOS/Android.
  await initDesktopWindow();
  runApp(const ProviderScope(child: HaRemoteApp()));
}
