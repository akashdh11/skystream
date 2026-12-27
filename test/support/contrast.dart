// How the app's tests judge what is drawn over a picture: the contrast of two
// colours, the colour a gradient has at a place, and how light a hero's shade
// leaves a white picture.
import 'dart:math' as math;
import 'dart:typed_data' show ByteData;
import 'dart:ui' show PictureRecorder;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'readable.dart' show isCovered;

/// The WCAG 2.x contrast ratio of [fg] drawn over [bg], as the kit's own
/// contrast tests compute it (`packages/nightfall/test/support/contrast.dart`):
/// [fg] composited over [bg] first, which is opaque, so a translucent
/// foreground is judged by the colour it makes there.
double contrastOf(Color fg, Color bg) {
  assert(bg.a == 1, 'The background must be opaque: $bg');
  final shown = Color.alphaBlend(fg, bg).computeLuminance();
  final behind = bg.computeLuminance();
  return (math.max(shown, behind) + 0.05) / (math.min(shown, behind) + 0.05);
}

/// The colour [gradient] paints at [t] of its length, 0 at its start and 1
/// at its end: between the two stops round [t], each channel in a straight
/// line, as a linear gradient paints, its stops spread evenly when it names
/// none.
Color rampAt(LinearGradient gradient, double t) {
  final colors = gradient.colors;
  final stops =
      gradient.stops ??
      [for (var i = 0; i < colors.length; i++) i / (colors.length - 1)];
  if (t <= stops.first) return colors.first;
  for (var i = 1; i < stops.length; i++) {
    if (t <= stops[i]) {
      final span = stops[i] - stops[i - 1];
      return Color.lerp(
        colors[i - 1],
        colors[i],
        span == 0 ? 1 : (t - stops[i - 1]) / span,
      )!;
    }
  }
  return colors.last;
}

/// The texts and glyphs on the screen that are too faint to read, by WCAG 2.2
/// AA: 4.5 to 1, and 3 to 1 for a large text (24 dp, or 18.66 in bold) and for a
/// glyph. [judged] says how many were looked at.
///
/// Flutter's own `textContrastGuideline` looks only at a text that is a screen
/// reader's label word for word, so it passes over every card, row and button
/// that says more than it shows. This looks at each one drawn: its own colour,
/// faded as what lies above it says, over the colour there is most of behind it.
/// Over a picture that tells nothing, so a text there is judged by its scrim's
/// own test, and [besides] finds what else is passed over: whatever lies on it or
/// goes under it.
Future<({List<String> faint, int judged})> faintTexts(
  WidgetTester tester, {
  Finder? besides,
}) async {
  final view = tester.binding.renderViews.single;
  final (:pixels, :width, :height) = (await tester.runAsync(() async {
    // ignore: invalid_use_of_protected_member
    final layer = view.debugLayer! as OffsetLayer;
    final image = await layer.toImage(view.paintBounds);
    final data = await image.toByteData();
    final shot = (pixels: data!, width: image.width, height: image.height);
    image.dispose();
    return shot;
  }))!;
  final density =
      width / tester.view.physicalSize.width * tester.view.devicePixelRatio;
  final screen = Offset.zero & Size(width.toDouble(), height.toDouble());

  final passed = [
    for (final element in besides?.evaluate() ?? const <Element>[])
      if (!isCovered(element))
        tester.getRect(find.byElementPredicate((it) => it == element)),
  ];
  final faint = <String>[];
  var judged = 0;
  for (final element in find.byType(RichText).evaluate()) {
    final drawn = element.renderObject;
    if (drawn is! RenderParagraph || !drawn.hasSize || drawn.size.isEmpty) {
      continue;
    }
    if (isCovered(element)) continue;
    final words = drawn.text.toPlainText();
    final style = _firstStyleOf(drawn.text);
    final color = style?.color;
    if (words.trim().isEmpty || style == null || color == null) continue;
    final box = MatrixUtils.transformRect(
      drawn.getTransformTo(null),
      Offset.zero & drawn.size,
    );
    if (passed.any(box.overlaps)) continue;
    final rect = Rect.fromLTRB(
      box.left * density,
      box.top * density,
      box.right * density,
      box.bottom * density,
    ).intersect(screen).intersect(_shownOf(drawn, density));
    // Of less than a line, at the edge of what scrolls, most may be letters. The
    // page has it whole a step before or after.
    final line = drawn.getFullHeightForCaret(const TextPosition(offset: 0));
    final least = box.height * density * math.min(1, line / drawn.size.height);
    if (rect.width < 1 || rect.height < math.max(1, least - 1)) continue;
    final shown = color.withValues(alpha: color.a * _opacityOf(drawn));
    if (shown.a == 0) continue;
    final behind = _groundOf(pixels, width, rect, screen, ink: shown);
    if (behind == null) continue;
    judged++;
    final isGlyph = words.runes.every((rune) => rune >= 0xE000);
    final size = drawn.textScaler.scale(style.fontSize ?? 14);
    final isBold = (style.fontWeight ?? FontWeight.w400).value >= 700;
    final needs = isGlyph || size >= 24 || (isBold && size >= 18.66) ? 3 : 4.5;
    final has = contrastOf(shown, behind);
    if (has >= needs - .01) continue;
    final name = isGlyph
        ? 'glyph ${words.runes.first.toRadixString(16)}'
        : '"$words"';
    faint.add(
      '$name: ${has.toStringAsFixed(2)}, not $needs '
      '($shown on $behind)',
    );
  }
  return (faint: faint, judged: judged);
}

/// The style the first words of [span] are drawn in.
TextStyle? _firstStyleOf(InlineSpan span) {
  TextStyle? found;
  void look(InlineSpan span, TextStyle? above) {
    if (found != null || span is! TextSpan) return;
    final style = above?.merge(span.style) ?? span.style;
    if (span.text?.trim().isNotEmpty ?? false) {
      found = style;
      return;
    }
    for (final child in span.children ?? const <InlineSpan>[]) {
      look(child, style);
    }
  }

  look(span, null);
  return found;
}

/// How much of [drawn] shows through what lies above it.
double _opacityOf(RenderObject drawn) {
  var all = 1.0;
  for (var above = drawn.parent; above != null; above = above.parent) {
    all *= switch (above) {
      RenderOpacity(:final opacity) => opacity,
      RenderAnimatedOpacity(:final opacity) => opacity.value,
      _ => 1,
    };
  }
  return all;
}

/// The part of the picture that the clips above [drawn] leave of it: a row that a
/// list has scrolled out lies under the page's bar, whose colour isn't its own.
Rect _shownOf(RenderObject drawn, double density) {
  var shown = Rect.largest;
  var child = drawn;
  for (var above = drawn.parent; above != null; above = above.parent) {
    final clip = above.describeApproximatePaintClip(child);
    if (clip != null) {
      final box = MatrixUtils.transformRect(above.getTransformTo(null), clip);
      shown = shown.intersect(
        Rect.fromLTRB(
          box.left * density,
          box.top * density,
          box.right * density,
          box.bottom * density,
        ),
      );
    }
    child = above;
  }
  return shown;
}

/// The colour behind the letters in [rect] of a picture [width] across, which are
/// drawn in [ink], or null where nothing is drawn.
///
/// An [ink] that lets the ground through is drawn as what the two make, so
/// [_mostOf] can't tell it by its own colour. Where that is what there is most
/// of, as with a glyph that fills its box, the ground is what lies round it.
Color? _groundOf(
  ByteData pixels,
  int width,
  Rect rect,
  Rect screen, {
  required Color ink,
}) {
  final most = _mostOf(pixels, width, rect, but: ink);
  if (most == null || ink.a == 1) return most;
  final around = _mostOf(
    pixels,
    width,
    rect.inflate(3).intersect(screen),
    but: ink,
    outside: rect,
  );
  if (around == null) return most;
  final drawn = Color.alphaBlend(ink, around);
  bool near(double a, double b) => (a - b).abs() <= 3 / 255;
  return near(most.r, drawn.r) && near(most.g, drawn.g) && near(most.b, drawn.b)
      ? around
      : most;
}

/// The colour there is most of in [rect] of a picture [width] across, or null
/// where nothing is drawn.
///
/// Not [but], the letters' own colour, unless there is no other: letters of a font
/// that the tests don't have are drawn as full boxes, and fill most of [rect].
///
/// Nor what lies in [outside], if that is given.
Color? _mostOf(
  ByteData pixels,
  int width,
  Rect rect, {
  required Color but,
  Rect? outside,
}) {
  final counted = <int, int>{};
  for (var y = rect.top.floor(); y < rect.bottom.floor(); y++) {
    for (var x = rect.left.floor(); x < rect.right.floor(); x++) {
      if (outside != null &&
          outside.inflate(1).contains(Offset(x + .5, y + .5))) {
        continue;
      }
      final rgba = pixels.getUint32((y * width + x) * 4);
      counted.update(rgba, (count) => count + 1, ifAbsent: () => 1);
    }
  }
  if (counted.isEmpty) return null;
  final letters = but.toARGB32() << 8 & 0xFFFFFF00 | 0xFF;
  if (counted.length > 1 && but.a == 1) counted.remove(letters);
  final rgba = counted.entries
      .reduce((most, next) => next.value > most.value ? next : most)
      .key;
  if (rgba & 0xFF != 0xFF) return null;
  return Color(0xFF000000 | rgba >> 8);
}

/// The shade of the hero on show (`nf.hero.shade`) over a plain white picture,
/// a pixel a dp: the lightest an art can be behind what lies on it.
final class ShadeOverWhite {
  ShadeOverWhite._(this.art, this._bytes, this._width);

  /// Where the art stands in the window.
  final Rect art;

  final ByteData _bytes;
  final int _width;

  static Future<ShadeOverWhite> of(WidgetTester tester) async {
    final shade = find.byKey(const ValueKey<String>('nf.hero.shade'));
    final art = tester.getRect(shade);
    final painter = tester
        .widget<CustomPaint>(
          find.descendant(of: shade, matching: find.byType(CustomPaint)),
        )
        .painter!;
    final recorder = PictureRecorder();
    final canvas = Canvas(recorder)
      ..drawColor(const Color(0xFFFFFFFF), BlendMode.src);
    painter.paint(canvas, art.size);
    final picture = recorder.endRecording();
    final (width, height) = (art.width.floor(), art.height.floor());
    final bytes = await tester.runAsync(() async {
      final image = await picture.toImage(width, height);
      final data = await image.toByteData();
      image.dispose();
      return data!;
    });
    picture.dispose();
    return ShadeOverWhite._(art, bytes!, width);
  }

  /// The colour of the art [at] a place of the window inside it.
  Color behind(Offset at) {
    final x = (at.dx - art.left).floor().clamp(0, _width - 1);
    final y = (at.dy - art.top).floor();
    final i = (y * _width + x) * 4;
    return Color.fromARGB(
      255,
      _bytes.getUint8(i),
      _bytes.getUint8(i + 1),
      _bytes.getUint8(i + 2),
    );
  }
}
