import 'dart:math' as math;

import 'package:flutter/painting.dart';

// The pieces of ASS text a scene is written in. mpv hands the text to libass at
// one unit a pixel, so every length here is in pixels.

/// [value] as ASS reads it. Two decimals are finer than the 1/64 pixel libass
/// draws with. An exponent or a NaN would spoil the tag it stands in, so a
/// length far beyond any screen is cut and a NaN is 0.
String assNumber(double value) {
  if (value.isNaN) return '0';
  final hundredths = (value.clamp(-1e6, 1e6) * 100).round();
  final sign = hundredths < 0 ? '-' : '';
  final whole = hundredths.abs() ~/ 100;
  final rest = hundredths.abs() % 100;
  if (rest == 0) return '$sign$whole';
  if (rest % 10 == 0) return '$sign$whole.${rest ~/ 10}';
  return '$sign$whole.${rest < 10 ? '0' : ''}$rest';
}

/// How opaque [color] is at [opacity], from 0 to 255.
int assAlpha(Color color, double opacity) {
  final alpha = color.a * opacity;
  // A NaN fails the comparison and draws nothing.
  return alpha > 0 ? (math.min(alpha, 1) * 255).round() : 0;
}

/// The colour and the alpha of what is filled. ASS puts blue first and counts
/// an alpha from opaque to clear.
String assColor(Color color, [double opacity = 1]) =>
    _colorOf(1, color, opacity);

/// A line of [width] round the letters that follow, outside them.
String assOutline(double width, Color color, [double opacity = 1]) =>
    '\\bord${assNumber(width)}${_colorOf(3, color, opacity)}';

String _colorOf(int part, Color color, double opacity) {
  final argb = color.toARGB32();
  final bgr = (argb & 0xFF) << 16 | argb & 0xFF00 | argb >> 16 & 0xFF;
  final clear = 255 - assAlpha(color, opacity);
  return '\\${part}c&H${_hex(bgr, 6)}&\\${part}a&H${_hex(clear, 2)}&';
}

String _hex(int value, int digits) =>
    value.toRadixString(16).toUpperCase().padLeft(digits, '0');

final _unshowable = RegExp(
  r'\r\n|[\x00-\x1F\x7F-\x9F\u2028\u2029]'
  r'|[\uD800-\uDBFF](?![\uDC00-\uDFFF])|(?<![\uD800-\uDBFF])[\uDC00-\uDFFF]',
);

/// [text] as a screen shows it: every kind of line break is a `\n`, a tab is a
/// space, and what shows nothing is gone. A zero among that would end the text
/// inside mpv, and half a pair is no character.
String plainText(String text) => text.replaceAllMapped(
  _unshowable,
  (found) => switch (found[0]!) {
    '\r\n' ||
    '\n' ||
    '\v' ||
    '\f' ||
    '\r' ||
    '\u0085' ||
    '\u2028' ||
    '\u2029' => '\n',
    '\t' => ' ',
    _ => '',
  },
);

/// [text] on one line, with a space where it breaks.
String plainLine(String text) => plainText(text).replaceAll('\n', ' ');

final _letter = RegExp(r'\p{L}', unicode: true);
final _rightToLeft = RegExp(
  r'[\u0590-\u08FF\uFB1D-\uFDFF\uFE70-\uFEFF\u{10800}-\u{10FFF}'
  r'\u{1E800}-\u{1EFFF}]',
  unicode: true,
);

/// Which way [text] runs: its first letter decides.
TextDirection directionOf(String text) {
  final first = _letter.firstMatch(text)?[0];
  return first != null && _rightToLeft.hasMatch(first)
      ? TextDirection.rtl
      : TextDirection.ltr;
}

/// What opens a part of a text that runs by itself, from left to right, from right
/// to left or by its first letter, and what closes it (Unicode's isolates).
const isolateLtr = '\u2066',
    isolateRtl = '\u2067',
    isolateByFirst = '\u2068',
    isolateEnd = '\u2069';

final _waysAndIsolates = RegExp(
  r'[\p{L}\u200E\u200F\u061C\u2066-\u2069\n]',
  unicode: true,
);

/// The isolates of [text], what ends them, and every character that says which way
/// it goes, a mark that shows nothing included. [way] is null for the first two.
Iterable<({int at, String character, TextDirection? way})> waysIn(
  String text,
) => _waysAndIsolates.allMatches(text).map((found) {
  final character = found[0]!;
  return (
    at: found.start,
    character: character,
    way: switch (character) {
      isolateLtr || isolateRtl || isolateByFirst || isolateEnd || '\n' => null,
      '\u200F' => TextDirection.rtl,
      _ => directionOf(character),
    },
  );
});

/// The start of a line that runs in [direction]. libass goes by the first
/// character that has one, and this mark has one and shows nothing.
String assDirection(TextDirection direction) =>
    direction == TextDirection.rtl ? '\u200F' : '\u200E';

final _special = RegExp(r'^ |[{\\\n]', multiLine: true);

/// [text] as the text of one event, so that nothing in it is read as a tag,
/// ends the event or starts a new one. mpv escapes the text of its own screen
/// the same way (sub/osd_libass.c, osd_mangle_ass).
String escapeAss(String text) => plainText(text).replaceAllMapped(
  _special,
  (found) => switch (found[0]!) {
    '\n' => r'\N',
    '{' => r'\{',
    // The word joiner keeps the backslash from making a tag with what follows.
    r'\' => '\\\u2060',
    // libass drops a space at the start of a line, but not a hard one.
    _ => r'\h',
  },
);

/// The weights of Instrument Sans in `assets/osd_fonts/`. libass finds a font
/// by its family name, and the middle two are families of their own. The number
/// behind the name is for letters these files don't have: the font that steps in
/// is taken in that weight, so a title in Hindi is as heavy as one in English.
enum AssFace {
  regular(
    FontWeight.w400,
    'InstrumentSans-Regular.ttf',
    r'\fnInstrument Sans\b400',
  ),
  medium(
    FontWeight.w500,
    'InstrumentSans-Medium.ttf',
    r'\fnInstrument Sans Medium\b500',
  ),
  semiBold(
    FontWeight.w600,
    'InstrumentSans-SemiBold.ttf',
    r'\fnInstrument Sans SemiBold\b600',
  ),
  bold(FontWeight.w700, 'InstrumentSans-Bold.ttf', r'\fnInstrument Sans\b700');

  const AssFace(this.weight, this.file, this.tags);

  final FontWeight weight;
  final String file;
  final String tags;

  /// The font with nothing but the [equalFigures] of this weight.
  String get figures =>
      '\\fnInstrument Sans Figures ${weight.value}\\b${weight.value}';

  /// The bundled weight nearest to [weight].
  static AssFace of(FontWeight weight) => switch (weight.value) {
    < 450 => regular,
    < 550 => medium,
    < 650 => semiBold,
    _ => bold,
  };
}

/// What Instrument Sans has a second time, all [equalFigure] wide. Flutter takes
/// those with the font feature `tnum`, which libass can't ask for. So they are in
/// fonts of their own, which `tool/make_figures.py` makes.
final equalFigures = RegExp('[%+0-9<=>\u00D7\u00F7\u2030\u2212]+');

/// How wide one of the [equalFigures] is in a text of one pixel an em.
const double equalFigure = 0.6;

/// How high the cell of Instrument Sans is for a text of one pixel an em: 986 up
/// and 350 down to 1000. libass sizes a font by its cell, not by its em.
const double assCell = 1.336;

/// How high the cell of a system's font is taken for a text of one pixel an em:
/// that of Arial and Times. Others come out a little smaller: Consolas by 5 %,
/// Noto Serif by 18 %.
const double assSystemCell = 1.115;

/// The letters of a text in [weight], of Instrument Sans or of the system's
/// [family].
String assFace(FontWeight weight, [String? family]) {
  final face = AssFace.of(weight);
  return family == null
      ? face.tags
      : '\\fn${family.replaceAll(_inTags, '')}\\b${face.weight.value}';
}

/// What would end the name of a font, and the tags it stands in.
final _inTags = RegExp(r'[\\{}\x00-\x1F]');

/// [assFace] at [size] pixels an em.
String assTextFont(double size, FontWeight weight, [String? family]) =>
    '${assFace(weight, family)}'
    '\\fs${assNumber(size * (family == null ? assCell : assSystemCell))}';

/// A drawing that shows nothing, for the start of every text of [size]. libass
/// hangs a line by the highest font in it, so where another font steps in the
/// baseline moves: Russian comes out a tenth of the size too low, Kannada too
/// high. But it sizes every font to the same cell. None is higher than this, and
/// the baseline is always [assCell] times [size] below the top.
String assStrut(double size) => 'm 0 0 0 ${assNumber(size * assCell)}';

/// What stands between a character and the next one.
String assSpacing(double spacing) => '\\fsp${assNumber(spacing)}';

/// The icon font, whose cell is its em: an icon fills a square of [size].
String assIconFont(double size) =>
    '\\fnMaterial Icons\\b0\\fs${assNumber(size)}';

/// Turns what is drawn round the upright line through [center], so its left
/// side shows on the right.
String assMirror(Offset center) =>
    '\\org(${assNumber(center.dx)},${assNumber(center.dy)})\\fry180';

/// The drawing of a box with its top left corner at the event's position.
String assBox(Size size, [BorderRadius radius = BorderRadius.zero]) {
  final path = _AssPath()..box(_rounded(size, radius));
  return path.toString();
}

/// A box of [size] with round corners, as round as it has room for. A corner is
/// square where the radius is below zero or a NaN.
RRect _rounded(Size size, BorderRadius radius) {
  double length(double value) => switch (value) {
    double.infinity => size.longestSide,
    > 0 => value,
    _ => 0,
  };
  Radius corner(Radius radius) =>
      Radius.elliptical(length(radius.x), length(radius.y));
  return RRect.fromRectAndCorners(
    Offset.zero & size,
    topLeft: corner(radius.topLeft),
    topRight: corner(radius.topRight),
    bottomLeft: corner(radius.bottomLeft),
    bottomRight: corner(radius.bottomRight),
  ).scaleRadii();
}

/// The outline of [assBox]: a line of [width] along the inside of its edge.
String assFrame(
  Size size,
  double width, [
  BorderRadius radius = BorderRadius.zero,
]) {
  final box = _rounded(size, radius);
  final path = _AssPath()..box(box);
  final inside = box.deflate(width);
  if (inside.width > 0 && inside.height > 0) path.box(inside, hole: true);
  return path.toString();
}

/// A line of [width] along the inside of a circle, with round ends. [start] and
/// [sweep] are in turns, clockwise from the top; a whole turn is a ring.
String assArc(double diameter, double width, double start, double sweep) {
  final radius = diameter / 2;
  if (sweep >= 1) {
    return assFrame(
      Size.square(diameter),
      width,
      BorderRadius.all(Radius.circular(radius)),
    );
  }
  final end = math.min(width, radius) / 2;
  final from = (start - 0.25) * 2 * math.pi;
  final turn = sweep * 2 * math.pi;
  final center = Offset(radius, radius);
  Offset middle(double angle) =>
      center + Offset.fromDirection(angle, radius - end);

  final path = _AssPath()
    ..move(center + Offset.fromDirection(from, radius))
    ..arc(center, radius, from, turn)
    ..arc(middle(from + turn), end, from + turn, math.pi)
    ..arc(center, radius - 2 * end, from + turn, -turn)
    ..arc(middle(from), end, from + math.pi, math.pi);
  return path.toString();
}

/// Lines of [width] from point to point, their corners sharp. One whose last point
/// is its first is closed, and filled where it [isFilled].
///
/// All of them run clockwise, so that nothing is left out where two cross.
String assLines(
  List<List<Offset>> lines,
  double width, {
  bool isFilled = false,
}) {
  final path = _AssPath();
  for (final line in lines) {
    final isClosed = line.length > 3 && line.first == line.last;
    final points = isClosed ? line.sublist(1) : line;
    if (points.length < 2) continue;
    List<Offset> side(double away) => [
      for (var i = 0; i < points.length; i++)
        points[i] + _besideCorner(points, i, isClosed: isClosed) * away,
    ];
    final left = side(width / 2);
    final right = side(-width / 2).reversed.toList();
    if (!isClosed) {
      path.contour([...left, ...right]);
    } else {
      path
        ..contour(left)
        ..contour(right);
      if (isFilled) {
        path.contour(_isClockwise(points) ? points : points.reversed.toList());
      }
    }
  }
  return path.toString();
}

/// From the corner [index] of a line to where its left edge has the same corner,
/// where that edge is one away from the line.
Offset _besideCorner(List<Offset> points, int index, {required bool isClosed}) {
  final count = points.length;
  Offset? left(int from) {
    if (!isClosed && (from < 0 || from + 1 >= count)) return null;
    final way = points[(from + 1) % count] - points[from % count];
    final length = way.distance;
    return length > 0 ? Offset(way.dy, -way.dx) / length : null;
  }

  final before = left(isClosed ? index - 1 + count : index - 1);
  final after = left(index);
  if (before == null || after == null) return after ?? before ?? Offset.zero;
  final both = before + after;
  // One that turns back on itself has no corner there.
  final squared = both.distanceSquared;
  return squared < 0.25 ? after : both * (2 / squared);
}

bool _isClockwise(List<Offset> points) {
  var twice = 0.0;
  for (var i = 0; i < points.length; i++) {
    final from = points[i], to = points[(i + 1) % points.length];
    twice += from.dx * to.dy - to.dx * from.dy;
  }
  return twice > 0;
}

/// Writes a drawing. libass closes each contour by itself, and a contour that
/// runs the other way round inside another leaves a hole.
class _AssPath {
  final _out = StringBuffer();
  var _command = '';
  var _start = Offset.zero;
  var _at = Offset.zero;

  void move(Offset to) {
    _write('m', to);
    _start = to;
  }

  void line(Offset to) {
    if (to != _at && to != _start) _write('l', to);
  }

  void curve(Offset control1, Offset control2, Offset to) {
    _write('b', control1);
    _write('b', control2);
    _write('b', to);
  }

  void _write(String command, Offset point) {
    if (_command != command) {
      _out.write(_command.isEmpty ? command : ' $command');
      _command = command;
    }
    _out.write(' ${assNumber(point.dx)} ${assNumber(point.dy)}');
    _at = point;
  }

  /// A shape with corners alone.
  void contour(List<Offset> points) {
    move(points.first);
    points.skip(1).forEach(line);
  }

  /// A rounded box, clockwise, or the other way round as a [hole].
  void box(RRect box, {bool hole = false}) {
    final RRect(:left, :top, :right, :bottom) = box;
    // Clockwise, where the curve of a corner starts, the corner itself, and
    // where the curve ends.
    final corners = [
      (
        Offset(right - box.trRadiusX, top),
        Offset(right, top),
        Offset(right, top + box.trRadiusY),
      ),
      (
        Offset(right, bottom - box.brRadiusY),
        Offset(right, bottom),
        Offset(right - box.brRadiusX, bottom),
      ),
      (
        Offset(left + box.blRadiusX, bottom),
        Offset(left, bottom),
        Offset(left, bottom - box.blRadiusY),
      ),
      (
        Offset(left, top + box.tlRadiusY),
        Offset(left, top),
        Offset(left + box.tlRadiusX, top),
      ),
    ];
    final way = hole
        ? [
            for (final (start, corner, end) in corners.reversed)
              (end, corner, start),
          ]
        : corners;
    move(way.last.$3);
    for (final (start, corner, end) in way) {
      line(start);
      if (start == end) continue;
      curve(
        Offset.lerp(start, corner, _round)!,
        Offset.lerp(end, corner, _round)!,
        end,
      );
    }
  }

  /// How far a curve's handles reach towards the corner to make a quarter of a
  /// circle.
  static const _round = 0.5523;

  /// Goes on along a circle from the angle [from] by [sweep]. The path is
  /// already at the point where that starts.
  void arc(Offset center, double radius, double from, double sweep) {
    final parts = (sweep.abs() / (math.pi / 2) - 1e-9).ceil();
    final step = sweep / parts;
    final handle = 4 / 3 * math.tan(step / 4) * radius;
    for (var i = 0; i < parts; i++) {
      final a = from + i * step;
      final b = a + step;
      final end = center + Offset.fromDirection(b, radius);
      curve(
        center +
            Offset.fromDirection(a, radius) +
            Offset.fromDirection(a + math.pi / 2, handle),
        end - Offset.fromDirection(b + math.pi / 2, handle),
        end,
      );
    }
  }

  @override
  String toString() => _out.toString();
}

/// One event: [body] behind its [tags]. [x] and [y] place the corner that
/// [anchor] names as a number pad does, so 7 is the top left. mpv's style for
/// its screen comes from options, so an event sets back what it would show of
/// them. [clip] has whole numbers: libass reads no others there.
String assEvent(
  double x,
  double y,
  String tags,
  String body, {
  int anchor = 7,
  Rect? clip,
}) {
  final behind = clip == null
      ? ''
      : '\\clip(${clip.left.round()},${clip.top.round()},'
            '${clip.right.round()},${clip.bottom.round()})';
  return '{\\an$anchor\\pos(${assNumber(x)},${assNumber(y)})\\q2\\bord0\\shad0'
      '\\blur0$behind$tags}$body';
}
