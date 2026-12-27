import 'dart:math' as math;
import 'dart:typed_data' show ByteData;
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

/// The WCAG 2.x contrast ratio of [fg] drawn over [bg]: 1 for the same
/// luminance, up to 21 for black on white.
///
/// [fg] is composited over [bg] first, so a translucent foreground such as a
/// hairline or a state layer is judged by the colour it makes on the surface,
/// not by its own. [bg] has to be opaque, because what shows through a
/// translucent background is not known here.
double contrastRatio(Color fg, Color bg) {
  assert(bg.a == 1, 'The background must be opaque: $bg');
  final shown = Color.alphaBlend(fg, bg).computeLuminance();
  final behind = bg.computeLuminance();
  return (math.max(shown, behind) + 0.05) / (math.min(shown, behind) + 0.05);
}

/// What a RepaintBoundary has drawn, a pixel a dp.
class DrawnPixels {
  DrawnPixels._(this._bytes, this._width);

  final ByteData _bytes;
  final int _width;

  /// Reads [boundary] off the screen.
  static Future<DrawnPixels> of(WidgetTester tester, Finder boundary) async {
    final box = tester.renderObject<RenderRepaintBoundary>(boundary);
    final bytes = await tester.runAsync(() async {
      final picture = await box.toImage();
      final data = await picture.toByteData(format: ui.ImageByteFormat.rawRgba);
      picture.dispose();
      return data!;
    });
    return DrawnPixels._(bytes!, box.size.width.round());
  }

  Color at(int x, int y) {
    final i = (y * _width + x) * 4;
    return Color.fromARGB(
      255,
      _bytes.getUint8(i),
      _bytes.getUint8(i + 1),
      _bytes.getUint8(i + 2),
    );
  }

  /// The least contrast of [text] with the pixels of [box].
  double leastContrast(Rect box, Color text) {
    var least = double.infinity;
    for (var y = box.top.floor(); y < box.bottom.ceil(); y++) {
      for (var x = box.left.floor(); x < box.right.ceil(); x++) {
        least = math.min(least, contrastRatio(text, at(x, y)));
      }
    }
    return least;
  }
}
