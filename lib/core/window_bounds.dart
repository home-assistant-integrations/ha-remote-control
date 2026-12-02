import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui' show Rect;

/// Desktop window frame saved between runs (logical pixels, top-left
/// origin), plus whether the window was maximized.
class WindowBounds {
  const WindowBounds({
    required this.x,
    required this.y,
    required this.width,
    required this.height,
    this.maximized = false,
  });

  final double x;
  final double y;
  final double width;
  final double height;
  final bool maximized;

  Rect get rect => Rect.fromLTWH(x, y, width, height);

  WindowBounds copyWith({bool? maximized}) => WindowBounds(
    x: x,
    y: y,
    width: width,
    height: height,
    maximized: maximized ?? this.maximized,
  );

  String encode() => jsonEncode({
    'x': x,
    'y': y,
    'width': width,
    'height': height,
    'maximized': maximized,
  });

  /// `null` for missing or invalid data.
  static WindowBounds? decode(String? raw) {
    if (raw == null) return null;
    try {
      final m = jsonDecode(raw);
      if (m is! Map) return null;
      final x = m['x'], y = m['y'], w = m['width'], h = m['height'];
      if (x is! num || y is! num || w is! num || h is! num) return null;
      if (w <= 0 || h <= 0) return null;
      return WindowBounds(
        x: x.toDouble(),
        y: y.toDouble(),
        width: w.toDouble(),
        height: h.toDouble(),
        maximized: m['maximized'] == true,
      );
    } on FormatException {
      return null;
    }
  }

  /// These bounds if the title area is visible on one of [displays]
  /// (visible areas), with the size capped to that display; `null` when the
  /// window would be off-screen. With no display information the bounds are
  /// kept.
  WindowBounds? visibleOn(List<Rect> displays) {
    if (displays.isEmpty) return this;
    final title = Rect.fromLTWH(x, y, width, 40);
    for (final d in displays) {
      final overlap = title.intersect(d);
      if (overlap.width >= math.min(100, width) && overlap.height >= 20) {
        return WindowBounds(
          x: x,
          y: y,
          width: math.min(width, d.width),
          height: math.min(height, d.height),
          maximized: maximized,
        );
      }
    }
    return null;
  }

  @override
  bool operator ==(Object other) =>
      other is WindowBounds &&
      other.x == x &&
      other.y == y &&
      other.width == width &&
      other.height == height &&
      other.maximized == maximized;

  @override
  int get hashCode => Object.hash(x, y, width, height, maximized);

  @override
  String toString() =>
      'WindowBounds($x, $y, $width×$height${maximized ? ', maximized' : ''})';
}
