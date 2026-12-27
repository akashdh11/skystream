/// How well light words and signs that stand straight on a picture read, by the
/// pixels, whatever the picture is: a plain white one too, which `contrastIn` of
/// drawn_contrast.dart can't tell from the letters.
///
/// A library of its own, for the few tests that draw a window to look at it.
library;

import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart'
    show
        NfArtwork,
        NfBottomPill,
        NfButton,
        NfButtonStyle,
        NfCountBadge,
        NfTopPill;

import 'drawn_contrast.dart' show DrawnWindow, contrast;

/// The pixels to a dp in which a [DrawnWindow] is drawn.
const int _scale = 3;

/// Gives the test's window the pixels to a dp in which a [DrawnWindow] is drawn,
/// and keeps its size in dp.
///
/// To be called right after the page is pumped: its pictures load once more, for
/// the finer screen.
Future<void> drawFine(WidgetTester tester) async {
  final size = tester.view.physicalSize / tester.view.devicePixelRatio;
  tester.view
    ..devicePixelRatio = _scale.toDouble()
    ..physicalSize = size * _scale.toDouble();
  await tester.pump();
}

/// How much lighter the letters of [words] are than what is right round them, 1
/// dp away, in the window as it was [drawn]: WCAG's contrast. Only the part of
/// them in [place], where that is given, in the window's dp. An icon is a letter
/// of its font.
///
/// Where the letters are is asked of the words themselves, which are drawn once
/// more alone.
Future<double> contrastOfWords(
  WidgetTester tester,
  DrawnWindow drawn,
  RenderParagraph words, {
  Rect? place,
}) async {
  final toWindow = words.getTransformTo(null);
  final window =
      Offset.zero & tester.view.physicalSize / tester.view.devicePixelRatio;
  final box =
      (place ?? MatrixUtils.transformRect(toWindow, Offset.zero & words.size))
          .inflate(2)
          .intersect(window);
  final left = (box.left * _scale).ceil(), top = (box.top * _scale).ceil();
  final wide = (box.right * _scale).floor() - left;
  final high = (box.bottom * _scale).floor() - top;
  final alone = TextPainter(
    text: _plain(words.text),
    textAlign: words.textAlign,
    textDirection: words.textDirection,
    textScaler: words.textScaler,
    maxLines: words.maxLines,
    ellipsis: words.overflow == TextOverflow.ellipsis ? '\u2026' : null,
    locale: words.locale,
    strutStyle: words.strutStyle,
    textWidthBasis: words.textWidthBasis,
    textHeightBehavior: words.textHeightBehavior,
  );
  final wraps = words.softWrap || words.overflow == TextOverflow.ellipsis;
  alone.layout(
    minWidth: words.constraints.minWidth,
    maxWidth: wraps ? words.constraints.maxWidth : double.infinity,
  );
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder)
    ..translate(-left.toDouble(), -top.toDouble())
    ..scale(_scale.toDouble())
    ..transform(toWindow.storage);
  alone.paint(canvas, Offset.zero);
  alone.dispose();
  final picture = recorder.endRecording();
  final letters = (await tester.runAsync(() async {
    final image = await picture.toImage(wide, high);
    final bytes = await image.toByteData(
      format: ui.ImageByteFormat.rawStraightRgba,
    );
    image.dispose();
    return bytes!;
  }))!;
  picture.dispose();
  return _readsRound(
    drawn,
    left: left,
    top: top,
    wide: wide,
    high: high,
    isInk: (at) => letters.getUint8(at * 4 + 3) >= .8 * 255,
  );
}

/// The same for a box with a colour of its own at [place], such as a dash.
double contrastOfBox(DrawnWindow drawn, Rect place) {
  final box = place.inflate(2);
  final left = (box.left * _scale).round(), top = (box.top * _scale).round();
  final wide = (box.width * _scale).round();
  final inside = place.deflate(.5);
  return _readsRound(
    drawn,
    left: left,
    top: top,
    wide: wide,
    high: (box.height * _scale).round(),
    isInk: (at) => inside.contains(
      Offset(
        (left + at % wide + .5) / _scale,
        (top + at ~/ wide + .5) / _scale,
      ),
    ),
  );
}

/// The contrast of the brightest ink with the mean of the pixels 1 dp from it,
/// in a part of the window, in its pixels.
double _readsRound(
  DrawnWindow drawn, {
  required int left,
  required int top,
  required int wide,
  required int high,
  required bool Function(int at) isInk,
}) {
  double light(int at) => drawn.luminanceAt(
    Offset((left + at % wide) / _scale, (top + at ~/ wide) / _scale),
  );
  // How far each pixel is from the ink, in rings of one pixel.
  final far = Uint8List(wide * high)..fillRange(0, wide * high, _scale + 1);
  var ring = [
    for (var at = 0; at < wide * high; at++)
      if (isInk(at)) at,
  ];
  expect(ring, isNotEmpty, reason: 'nothing is drawn there');
  final ink = ring.map(light).reduce(math.max);
  for (final at in ring) {
    far[at] = 0;
  }
  for (var step = 1; step <= _scale; step++) {
    final next = <int>[];
    for (final at in ring) {
      final x = at % wide, y = at ~/ wide;
      for (var dy = -1; dy <= 1; dy++) {
        for (var dx = -1; dx <= 1; dx++) {
          final nx = x + dx, ny = y + dy;
          if (nx < 0 || ny < 0 || nx >= wide || ny >= high) continue;
          final near = ny * wide + nx;
          if (far[near] <= step) continue;
          far[near] = step;
          next.add(near);
        }
      }
    }
    ring = next;
  }
  final ground = ring.fold(0.0, (sum, at) => sum + light(at)) / ring.length;
  return contrast(ink, ground);
}

/// [span] in one colour and without its shadows.
InlineSpan _plain(InlineSpan span) => span is TextSpan
    ? TextSpan(
        text: span.text,
        style: (span.style ?? const TextStyle()).copyWith(
          color: const Color(0xFFFFFFFF),
          shadows: const [],
        ),
        children: span.children?.map(_plain).toList(),
      )
    : span;

/// Whether [element] has a solid ground of its own under it: a filled button's, a
/// count's, the app's navigation, or a picture's, whose own words are the kit's. The
/// other controls stand on a see-through black, so what they read on is the picture
/// under that.
bool _hasGround(Element element) {
  var has = false;
  element.visitAncestorElements((above) {
    has = switch (above.widget) {
      NfButton(:final style) => style == NfButtonStyle.filled,
      NfArtwork() || NfBottomPill() || NfCountBadge() || NfTopPill() => true,
      _ => false,
    };
    return !has;
  });
  return has;
}

/// Whether [words] are drawn: a parent may lay out more than it paints.
bool _isPainted(RenderObject words) {
  for (
    RenderObject child = words;
    child.parent != null;
    child = child.parent!
  ) {
    if (!child.parent!.paintsChild(child)) return false;
  }
  return true;
}

/// Where [words] stand in the window: each line, 120 dp of it at a time, since a
/// shade isn't the same all along it.
Iterable<Rect> _stretchesOf(RenderParagraph words) sync* {
  final lines = <double, Rect>{};
  final all = TextSelection(
    baseOffset: 0,
    extentOffset: words.text.toPlainText().length,
  );
  for (final box in words.getBoxesForSelection(all)) {
    final line = box.toRect().intersect(Offset.zero & words.size);
    if (line.width <= 0 || line.height <= 0) continue;
    lines.update(
      line.center.dy.roundToDouble(),
      (seen) => seen.expandToInclude(line),
      ifAbsent: () => line,
    );
  }
  for (final line in lines.values) {
    final parts = (line.width / 120).ceil();
    for (var part = 0; part < parts; part++) {
      yield MatrixUtils.transformRect(
        words.getTransformTo(null),
        Rect.fromLTWH(
          line.left + line.width * part / parts,
          line.top,
          line.width / parts,
          line.height,
        ),
      );
    }
  }
}

/// Every word and sign in [area] that stands straight on a picture, and how well
/// it reads as the window is drawn: `needs` is 4.5 for words, 3 for large ones and for
/// signs. [within] is the picture's place, where the area is larger than that.
Future<List<({String what, double has, double needs})>> readOverArt(
  WidgetTester tester,
  Finder area, {
  Rect? within,
}) async {
  var window =
      Offset.zero & tester.view.physicalSize / tester.view.devicePixelRatio;
  if (within != null) window = window.intersect(within);
  final drawn = await DrawnWindow.of(tester);
  final read = <({String what, double has, double needs})>[];
  Future<void> look(
    String what,
    RenderParagraph words,
    Rect place,
    double needs,
  ) async {
    expect(tester.view.devicePixelRatio, 3, reason: 'drawFine comes first');
    if (!_isPainted(words)) return;
    // What is only half in there isn't drawn whole, or not all on the picture.
    if (!window.contains(place.topLeft) ||
        !window.contains(place.bottomRight)) {
      return;
    }
    read.add((
      what: '$what $place',
      has: await contrastOfWords(tester, drawn, words, place: place),
      needs: needs,
    ));
  }

  RenderParagraph lettersOf(Element element) => tester.renderObject(
    find.descendant(
      of: find.byElementPredicate((it) => it == element),
      matching: find.byType(RichText),
    ),
  );
  Iterable<Element> bare(Type type) => find
      .descendant(of: area, matching: find.byType(type))
      .evaluate()
      .where((element) => !_hasGround(element));
  for (final element in bare(Text)) {
    final style = (element.widget as Text).style;
    final size = MediaQuery.textScalerOf(element).scale(style?.fontSize ?? 14);
    final large =
        size >= 24 || size >= 18.66 && (style?.fontWeight?.value ?? 400) >= 700;
    final words = lettersOf(element);
    for (final place in _stretchesOf(words)) {
      await look(
        '"${words.text.toPlainText()}"',
        words,
        place,
        large ? 3 : 4.5,
      );
    }
  }
  for (final element in bare(Icon)) {
    // A sign is a letter of the icons' font.
    await look(
      'a sign',
      lettersOf(element),
      tester.getRect(find.byElementPredicate((it) => it == element)),
      3,
    );
  }
  return read;
}

/// Expects every word and sign in [area] that stands straight on a picture to be
/// read as it has to be (`readOverArt`), [reason] first where one isn't.
Future<void> expectReadsOverArt(
  WidgetTester tester,
  Finder area, {
  required String reason,
}) async {
  final read = await readOverArt(tester, area);
  expect(read, isNotEmpty, reason: reason);
  expect(
    [
      for (final (:what, :has, :needs) in read)
        if (has < needs) '$what: ${has.toStringAsFixed(2)} of $needs',
    ],
    isEmpty,
    reason: reason,
  );
}
