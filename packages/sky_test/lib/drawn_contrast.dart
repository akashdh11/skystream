/// How well light words and signs can be read on the window as it is drawn, with
/// the shadows they bring: what stands on a picture is measured by its pixels.
///
/// A library of its own, for the few tests that draw a window to look at it.
library;

import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// The window as it is drawn, to measure how well what is on it can be read.
final class DrawnWindow {
  DrawnWindow._(this._bytes, this._width, this._height);

  static const _scale = 3;
  final ByteData _bytes;
  final int _width, _height;

  static Future<DrawnWindow> of(WidgetTester tester) async {
    var render = tester.renderObject(find.byType(MaterialApp));
    while (!render.isRepaintBoundary) {
      render = render.parent!;
    }
    // Its only way to a picture with more pixels than the window has dp.
    // ignore: invalid_use_of_protected_member
    final layer = render.layer! as OffsetLayer;
    final bounds = render.paintBounds;
    // The view itself is measured in the screen's own pixels, and not in dp.
    final own = render is RenderView ? tester.view.devicePixelRatio : 1.0;
    final drawn = await tester.runAsync(() async {
      final image = await layer.toImage(bounds, pixelRatio: _scale / own);
      final bytes = await image.toByteData(
        format: ui.ImageByteFormat.rawStraightRgba,
      );
      final drawn = DrawnWindow._(bytes!, image.width, image.height);
      image.dispose();
      return drawn;
    });
    return drawn!;
  }

  double _luminance(int x, int y) {
    final i = (y * _width + x) * 4;
    int part(int of) => _bytes.getUint8(i + of);
    return Color.fromARGB(255, part(0), part(1), part(2)).computeLuminance();
  }

  /// The luminance at [place].
  double luminanceAt(Offset place) =>
      _luminance((place.dx * _scale).round(), (place.dy * _scale).round());

  /// How much lighter the light letters or the light sign inside [place] are
  /// than what is right round them, 1 dp away: WCAG's contrast.
  double contrastIn(Rect place) {
    final box = place.inflate(2);
    final left = math.max(0, (box.left * _scale).floor());
    final top = math.max(0, (box.top * _scale).floor());
    final right = math.min(_width, (box.right * _scale).ceil());
    final bottom = math.min(_height, (box.bottom * _scale).ceil());
    final wide = right - left, high = bottom - top;
    final seen = Float64List(wide * high);
    var ink = 0.0;
    for (var y = 0; y < high; y++) {
      for (var x = 0; x < wide; x++) {
        final light = _luminance(left + x, top + y);
        seen[y * wide + x] = light;
        ink = math.max(ink, light);
      }
    }
    // How far each pixel is from the ink, in rings of one pixel.
    final far = Uint8List(wide * high)..fillRange(0, wide * high, _scale + 1);
    var ring = <int>[
      for (var i = 0; i < seen.length; i++)
        // The soft edges of the letters are no ground, and count as near.
        if (seen[i] >= ink * 0.8) i,
    ];
    for (final i in ring) {
      far[i] = 0;
    }
    for (var step = 1; step <= _scale; step++) {
      final next = <int>[];
      for (final i in ring) {
        final x = i % wide, y = i ~/ wide;
        for (var dy = -1; dy <= 1; dy++) {
          for (var dx = -1; dx <= 1; dx++) {
            final nx = x + dx, ny = y + dy;
            if (nx < 0 || ny < 0 || nx >= wide || ny >= high) continue;
            final j = ny * wide + nx;
            if (far[j] <= step) continue;
            far[j] = step;
            next.add(j);
          }
        }
      }
      ring = next;
    }
    final ground = ring.fold(0.0, (sum, i) => sum + seen[i]) / ring.length;
    return contrast(ink, ground);
  }
}

/// WCAG's contrast of two luminances.
double contrast(double a, double b) =>
    (math.max(a, b) + 0.05) / (math.min(a, b) + 0.05);

/// Every piece of text inside [area] that has a style of its own, and where it is
/// in the window.
List<(String, Rect)> drawnPieces(WidgetTester tester, Finder area) => [
  for (final text
      in find.descendant(of: area, matching: find.byType(Text)).evaluate())
    ..._pieces(
      tester.renderObject<RenderParagraph>(
        find.descendant(
          of: find.byElementPredicate((element) => element == text),
          matching: find.byType(RichText),
        ),
      ),
    ),
];

List<(String, Rect)> _pieces(RenderParagraph paragraph) {
  final pieces = <(String, Rect)>[];
  var from = 0;
  paragraph.text.visitChildren((span) {
    final text = span is TextSpan ? span.text ?? '' : '\uFFFC';
    final boxes = paragraph.getBoxesForSelection(
      TextSelection(baseOffset: from, extentOffset: from + text.length),
    );
    from += text.length;
    if (boxes.isEmpty || text.trim().isEmpty) return true;
    final place = boxes
        .map((box) => box.toRect())
        .reduce((a, b) => a.expandToInclude(b))
        .intersect(Offset.zero & paragraph.size);
    if (place.width > 0) {
      pieces.add((text, place.shift(paragraph.localToGlobal(Offset.zero))));
    }
    return true;
  });
  return pieces;
}
