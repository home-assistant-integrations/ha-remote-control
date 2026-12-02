import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:ha_remote_control/core/window_bounds.dart';

void main() {
  const main = Rect.fromLTWH(0, 25, 1440, 875); // below the menu bar
  const right = Rect.fromLTWH(1440, 0, 1920, 1080);

  group('WindowBounds json', () {
    test('round trip', () {
      const b = WindowBounds(
        x: 10,
        y: 20,
        width: 500,
        height: 900,
        maximized: true,
      );
      expect(WindowBounds.decode(b.encode()), b);
    });

    test('missing or broken values decode to null', () {
      expect(WindowBounds.decode(null), isNull);
      expect(WindowBounds.decode('not json'), isNull);
      expect(WindowBounds.decode('{"x":1}'), isNull);
      expect(
        WindowBounds.decode('{"x":0,"y":0,"width":-5,"height":100}'),
        isNull,
      );
    });
  });

  group('visibleOn', () {
    test('keeps bounds that are on a display', () {
      const b = WindowBounds(x: 100, y: 100, width: 500, height: 800);
      expect(b.visibleOn([main, right]), b);
    });

    test('keeps bounds on a second display', () {
      const b = WindowBounds(x: 2000, y: 100, width: 500, height: 800);
      expect(b.visibleOn([main, right]), b);
    });

    test('drops bounds whose display is gone', () {
      const b = WindowBounds(x: 2000, y: 100, width: 500, height: 800);
      expect(b.visibleOn([main]), isNull);
    });

    test('drops bounds when only a sliver of the title bar is visible', () {
      const b = WindowBounds(x: 1400, y: 100, width: 500, height: 800);
      expect(b.visibleOn([main]), isNull);
    });

    test('caps the size to the display', () {
      const b = WindowBounds(x: 0, y: 25, width: 3000, height: 2000);
      expect(
        b.visibleOn([main]),
        const WindowBounds(x: 0, y: 25, width: 1440, height: 875),
      );
    });

    test('no displays known: keep the bounds', () {
      const b = WindowBounds(x: 5, y: 5, width: 400, height: 400);
      expect(b.visibleOn(const []), b);
    });
  });
}
