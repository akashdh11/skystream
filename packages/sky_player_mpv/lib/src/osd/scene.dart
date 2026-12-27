import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:flutter/widgets.dart' show IconData;

/// What a layer of mpv's screen shows, the lowest part first.
///
/// Every length is in the screen's pixels, `EngineOsd.size`: the caller
/// multiplies by `EngineOsd.scale` and rounds, since an edge on a whole pixel
/// is sharp and any other is soft.
@immutable
final class OsdScene {
  const OsdScene(this.children);

  final List<OsdPart> children;
}

@immutable
sealed class OsdPart {
  const OsdPart({this.id});

  /// What the pointer hits here. It reaches through a part without one. Two
  /// parts of a screen can't have the same, also not on two layers.
  final String? id;
}

/// Parts that move, fade and end together: a list's row, a scrolled list, a
/// bar that fades out.
final class OsdGroup extends OsdPart {
  const OsdGroup(
    this.children, {
    super.id,
    this.offset = Offset.zero,
    this.clip,
    this.opacity = 1,
  });

  final List<OsdPart> children;

  /// Moves the children, but not [clip]: a list scrolls behind its frame.
  final Offset offset;

  /// Nothing shows outside. It ends on whole pixels.
  final Rect? clip;

  /// Fades each child by itself, so one shows through another on top of it.
  final double opacity;
}

/// A rectangle with a fill, an outline or both. With neither it only takes the
/// pointer.
final class OsdBox extends OsdPart {
  const OsdBox(
    this.rect, {
    super.id,
    this.fill,
    this.radius = BorderRadius.zero,
    this.outline,
    this.outlineWidth = 1,
  });

  final Rect rect;
  final Color? fill;
  final BorderRadius radius;

  /// Runs along the inside of the edge.
  final Color? outline;
  final double outlineWidth;
}

/// A rectangle that goes from one colour to another, such as the dark edge the
/// bars stand on.
final class OsdGradient extends OsdPart {
  const OsdGradient(
    this.rect, {
    super.id,
    required this.from,
    required this.to,
    this.axis = Axis.vertical,
  });

  final Rect rect;

  /// The colour at the top, or at the left when [axis] is horizontal.
  final Color from;
  final Color to;
  final Axis axis;
}

enum OsdAlign { left, center, right }

/// A text in Instrument Sans, or in a [family] of the system's. The weights 400,
/// 500, 600 and 700 are there, and any other shows as the nearest.
final class OsdText extends OsdPart {
  const OsdText(
    this.text, {
    super.id,
    required this.at,
    required this.size,
    required this.color,
    this.weight = FontWeight.w400,
    this.family,
    this.more = const [],
    this.align = OsdAlign.left,
    this.width,
    this.maxLines = 1,
    this.lineHeight,
    this.letterSpacing = 0,
    this.equalDigits = false,
    this.outline,
    this.outlineWidth = 0,
    this.direction,
  }) : assert(maxLines > 0),
       assert(family == null || !equalDigits);

  final String text;

  /// Goes on after [text] on the same line, in looks of its own.
  final List<OsdSpan> more;

  /// The top of the text, at its left end, its middle or its right end as
  /// [align] says.
  final Offset at;
  final OsdAlign align;

  /// How wide the text may get. What is longer goes on the next line, and is
  /// cut with "…" after [maxLines]. Null has no end.
  final double? width;

  /// With one line, a line break in the text shows as a space.
  final int maxLines;

  final double size;
  final Color color;
  final FontWeight weight;

  /// A font of the system's by its name, as mpv's `sub-font` has one, and with
  /// letters as large as mpv's subtitles have in it. Null is Instrument Sans.
  final String? family;

  /// From one line to the next. The letters stand in its middle, as in CSS, so
  /// a label's line is as high as its button. Null is the font's own height,
  /// 1.22 times [size].
  final double? lineHeight;
  final double letterSpacing;

  /// Takes the font's figures of one width, so that nothing moves in a clock
  /// while it runs. In Flutter it is the feature `tnum` of a font.
  final bool equalDigits;

  /// Runs round the letters, so that they show on any picture. It reaches
  /// [outlineWidth] out from them, and the text takes no more room for it.
  final Color? outline;
  final double outlineWidth;

  /// Which way every line of the text runs. Null goes by its first letter.
  /// [align] is a side of the screen either way.
  final TextDirection? direction;
}

/// A stretch of an [OsdText]. What is null is as in the rest of the text.
@immutable
final class OsdSpan {
  const OsdSpan(this.text, {this.color, this.weight, this.italic = false});

  final String text;
  final Color? color;
  final FontWeight? weight;

  /// Instrument Sans has no letters of this kind here, so libass leans its own.
  final bool italic;
}

/// A glyph of Material Icons, the font Flutter has, so an app's screen and mpv's
/// show the same.
final class OsdIcon extends OsdPart {
  const OsdIcon(
    this.icon, {
    super.id,
    required this.center,
    required this.size,
    required this.color,
    this.mirrored = false,
  });

  /// One of `Icons`. Its [IconData.codePoint] is all that counts.
  final IconData icon;
  final Offset center;

  /// The side of the square the icon stands in.
  final double size;
  final Color color;

  /// Shows its left side on the right, for a glyph that points along the script
  /// ([IconData.matchTextDirection]) where that runs from right to left.
  final bool mirrored;
}

/// A line along a circle, with round ends: how far something is, or the
/// spinner when [start] moves.
final class OsdArc extends OsdPart {
  const OsdArc({
    super.id,
    required this.center,
    required this.radius,
    required this.width,
    required this.color,
    this.start = 0,
    this.sweep = 1,
    this.track,
  });

  final Offset center;

  /// To the outer edge of the line.
  final double radius;
  final double width;
  final Color color;

  /// Where the line starts and how far it runs, in turns, clockwise from the
  /// top. A whole turn is a ring.
  final double start;
  final double sweep;

  /// The ring under the line.
  final Color? track;
}

/// Lines from point to point, with sharp corners: a sign that no font has.
final class OsdLines extends OsdPart {
  const OsdLines(
    this.lines, {
    super.id,
    required this.width,
    required this.color,
    this.isFilled = false,
  });

  /// One whose last point is its first is closed.
  final List<List<Offset>> lines;
  final double width;
  final Color color;

  /// Whether a closed one is filled.
  final bool isFilled;
}

/// The line of a film: what was played, what is loaded, and what is left.
final class OsdSeekBar extends OsdPart {
  const OsdSeekBar(
    this.rect, {
    super.id,
    required this.height,
    required this.color,
    required this.bufferedColor,
    required this.trackColor,
    this.played = 0,
    this.buffered = 0,
    this.pieces = const [],
    this.gap = 3,
    this.pointer,
    this.pointerHeight,
    this.thumb,
    this.mark,
  });

  /// Where the pointer takes hold of the bar. The line runs through its middle,
  /// from the left side to the right one, with round ends and a [height] of
  /// its own.
  final Rect rect;
  final double height;

  /// Parts of the whole film, from 0 to 1.
  final double played;
  final double buffered;

  final Color color;

  /// Lies over [trackColor].
  final Color bufferedColor;
  final Color trackColor;

  /// The bar in pieces, in their order. What they leave at the end is a piece
  /// in the bar's own colours.
  final List<OsdSeekPiece> pieces;

  /// What is left open between two pieces.
  final double gap;

  /// Where the pointer is, as a part of the whole film. The piece under it is
  /// [pointerHeight] high.
  final double? pointer;
  final double? pointerHeight;

  /// Drawn where the played part ends, and at the [pointer]. Their (0, 0) is
  /// the middle of the line there.
  final OsdPart? thumb;
  final OsdPart? mark;
}

/// A piece of an [OsdSeekBar], such as a chapter or an intro. It starts where
/// the one before it ends.
@immutable
final class OsdSeekPiece {
  const OsdSeekPiece(this.end, {this.color, this.trackColor});

  /// A part of the whole film, from 0 to 1.
  final double end;

  /// Null is the bar's own colour.
  final Color? color;
  final Color? trackColor;
}

/// A line to type into. The box around it is an [OsdBox] of its own.
final class OsdTextField extends OsdPart {
  const OsdTextField(
    this.rect, {
    super.id,
    required this.text,
    required this.caret,
    required this.focused,
    this.showsCaret = true,
    required this.size,
    required this.color,
    this.weight = FontWeight.w400,
    this.placeholder = '',
    this.placeholderColor,
    this.caretWidth = 2,
    this.padding = 0,
    this.direction,
  });

  /// Takes the pointer. The text stands in its middle, [padding] away from the
  /// sides.
  final Rect rect;
  final double padding;

  final String text;

  /// How many code units of [text] lie before the caret.
  final int caret;

  /// Whether the viewer types into it. Only then does it show its caret.
  final bool focused;

  /// False while the caret of a field with the focus is out, in its blinking.
  final bool showsCaret;

  final double size;
  final Color color;
  final FontWeight weight;

  /// Shows while [text] is empty, in [color] when it has no colour of its own.
  final String placeholder;
  final Color? placeholderColor;
  final double caretWidth;

  /// Which way the line runs. From right to left it starts at the right end.
  /// Null goes by the first letter of [text], and by [placeholder] while that
  /// has none.
  final TextDirection? direction;
}
