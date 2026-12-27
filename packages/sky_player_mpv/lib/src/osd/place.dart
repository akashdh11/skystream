import 'dart:math' as math;

import 'package:flutter/painting.dart';

import 'ass.dart';
import 'scene.dart';
import 'text_editing.dart';
import 'text_measurer.dart';

// Where the parts of a scene are on the screen. The renderer draws there and
// the pointer hits there, so both take it from here.

/// What the groups around a part do to it.
class OsdPlace {
  const OsdPlace([this.offset = Offset.zero, this.opacity = 1, this.clip]);

  final Offset offset;
  final double opacity;

  /// On whole pixels, as libass wants it.
  final Rect? clip;

  bool shows(Rect area) =>
      area.isFinite && !area.isEmpty && (clip == null || clip!.overlaps(area));

  /// The place of what [group] holds. Null when nothing of it shows.
  OsdPlace? inside(OsdGroup group) {
    final opacity = this.opacity * group.opacity;
    // A NaN fails the comparison and draws nothing.
    if (!(opacity > 0)) return null;
    var clip = this.clip;
    if (group.clip case final own?) {
      final whole = wholePixels(own.shift(offset));
      if (!shows(whole)) return null;
      clip = clip?.intersect(whole) ?? whole;
    }
    return OsdPlace(offset + group.offset, opacity, clip);
  }

  /// The place of what stands on the line of [bar], at a [part] of the film.
  OsdPlace on(OsdSeekBar bar, double part) {
    final rect = bar.rect.shift(offset);
    final x = seekX(rect, part).roundToDouble();
    return OsdPlace(Offset(x, rect.center.dy), opacity, clip);
  }
}

Rect wholePixels(Rect rect) => Rect.fromLTRB(
  rect.left.roundToDouble(),
  rect.top.roundToDouble(),
  rect.right.roundToDouble(),
  rect.bottom.roundToDouble(),
);

/// The square an icon stands in.
Rect iconSquare(OsdIcon icon) =>
    Rect.fromCenter(center: icon.center, width: icon.size, height: icon.size);

/// The square around an arc's circle.
Rect arcSquare(OsdArc arc) =>
    Rect.fromCircle(center: arc.center, radius: arc.radius);

/// The rectangle around lines, as wide as they are. Empty without a point.
Rect linesBox(OsdLines lines) {
  final points = lines.lines.expand((line) => line);
  if (points.isEmpty) return Rect.zero;
  return points
      .map((point) => Rect.fromPoints(point, point))
      .reduce((all, point) => all.expandToInclude(point))
      .inflate(lines.width / 2);
}

/// The height of Instrument Sans, for a text of one pixel an em.
const double naturalHeight = 1.22;

double lineHeightOf(OsdText text) =>
    text.lineHeight ?? text.size * naturalHeight;

/// The left end of a line of text that stands at [x] and is [width] wide.
double leftEnd(OsdAlign align, double x, double width) => switch (align) {
  OsdAlign.left => x,
  OsdAlign.center => x - width / 2,
  OsdAlign.right => x - width,
};

/// [value] as a part of a whole. A film without a length gives an infinite one
/// or a NaN, and nothing of it has played.
double wholePart(double value) =>
    value.isFinite && value > 0 ? math.min(value, 1) : 0;

/// How far right a part of the film is on a seek bar in [rect].
double seekX(Rect rect, double part) =>
    rect.left + rect.width * wholePart(part);

/// The part of the film at [x] on a seek bar in [rect], and at the bar's end
/// for what lies beside it.
double seekPart(Rect rect, double x) => wholePart((x - rect.left) / rect.width);

/// Which way [typed], the text of [field], runs.
TextDirection directionIn(OsdTextField field, OsdTextEditing typed) =>
    field.direction ?? directionOf(typed.text + field.placeholder);

/// How far right of the start of [typed], the text of [field], the caret stands
/// with so many code units before it.
double Function(int caret) caretsIn(
  OsdTextField field,
  OsdTextEditing typed,
  OsdTextMeasurer measure,
) {
  final direction = directionIn(field, typed);
  return (caret) => measure.caretX(
    typed.text,
    field.size,
    field.weight,
    caret,
    direction: direction,
  );
}

/// Where [typed], the text of [field], starts, and the caret in it. From right
/// to left it starts at the right end. A text that is too long hides one end or
/// both: the caret stays in the middle of the field until an end comes into
/// view.
({double start, double caret}) textIn(
  OsdTextField field,
  OsdTextEditing typed,
  OsdTextMeasurer measure,
) {
  final OsdTextField(:rect, :padding, :size, :weight) = field;
  final direction = directionIn(field, typed);
  final caret = caretsIn(field, typed, measure)(typed.caret);
  final room = rect.width - 2 * padding - field.caretWidth;
  final hidden =
      measure.width(typed.text, size, weight, direction: direction) - room;
  final scroll = hidden > 0 ? (caret.abs() - room / 2).clamp(0.0, hidden) : 0.0;
  final start = direction == TextDirection.rtl
      ? rect.right - padding + scroll
      : rect.left + padding - scroll;
  return (start: start, caret: start + caret);
}
