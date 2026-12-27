import 'dart:math' as math;

import 'package:flutter/foundation.dart' show immutable;
import 'package:flutter/painting.dart'
    show Size, TextPainter, TextPosition, TextScaler, TextStyle;
import 'package:flutter/widgets.dart' show BuildContext, MediaQuery;

import 'nf_label_line.dart'
    show nfLabelLineOf, nfLabelLineWidth, nfLabelPainter;

/// How wide [label] is on one line in [style] in [context], as a `Text` of it
/// with no wrap sets it there: on the default text style, bold where the
/// platform asks for bold text, with the platform's spacing overrides, at the
/// page's text scale, in its direction and locale. A title, which [isName], is
/// measured in its own direction where it is drawn in that (`NfOwnWay.ofName`), and
/// so in the others here.
///
/// What a control reads of its label before it is laid out: a labelled nav
/// pill's items (`NfPillItems.widthOf`; plan 3E, Ruling 3E-43(a)), the picker
/// pill (`NfPickerPill.widthOf`; plan 3G, Ruling 3G-123), and the title that a
/// header keeps whole in large text (`NfSectionHeader`). It makes [context]
/// depend on the text scale, bold text, the spacing overrides, the default text
/// style, the direction and the locale.
///
/// Internal to the kit: the barrel does not export it.
double nfLabelWidthOf(
  BuildContext context,
  String label,
  TextStyle style, {
  bool isName = false,
}) => nfLabelLineWidth(nfLabelLineOf(context, label, style, isName: isName));

/// How narrow the room may be in which [label] still stands whole on one line in
/// [style] in [context], drawn as `NfFitLine.label` draws it: in large text smaller
/// first, down to its size at 100 %. At ordinary text sizes it is [nfLabelWidthOf].
///
/// Internal to the kit: the barrel does not export it.
double nfLeastLabelWidthOf(
  BuildContext context,
  String label,
  TextStyle style, {
  bool isName = false,
}) {
  final own = style.fontSize!;
  final set = MediaQuery.textScalerOf(context).scale(own);
  final width = nfLabelWidthOf(context, label, style, isName: isName);
  // In whole dp, so that a division's error cuts no letter.
  return set > own ? (width * own / set).ceilToDouble() : width;
}

/// How high [text] is in [style] in [context], as a `Text` of it sets it there
/// in a room [width] wide: on as many lines as it needs, or on [maxLines] at
/// most. It is set as [nfLabelWidthOf] sets a label, or larger or smaller by
/// [scaler], and [context] comes to depend on the same.
///
/// What a menu row reads of its label and its caption before it is laid out
/// (`NfMenuRow.heightIn`; plan 6A, Ruling 6A-R7).
///
/// Internal to the kit: the barrel does not export it.
double nfTextHeightOf(
  BuildContext context,
  String text,
  TextStyle style, {
  required double width,
  int? maxLines,
  TextScaler? scaler,
  bool isName = false,
}) {
  final painter = nfLabelPainter(
    nfLabelLineOf(context, text, style, scaler: scaler, isName: isName),
    maxLines: maxLines,
  )..layout(maxWidth: width);
  final height = painter.height;
  painter.dispose();
  return height;
}

/// How high [text] is, as [nfTextHeightOf] says, and how wide the longest of its
/// lines is there: what the shade behind a hero's title reads of it.
///
/// Internal to the kit: the barrel does not export it.
Size nfTextSizeOf(
  BuildContext context,
  String text,
  TextStyle style, {
  required double width,
  int? maxLines,
  TextScaler? scaler,
  bool isName = false,
}) {
  final painter = nfLabelPainter(
    nfLabelLineOf(context, text, style, scaler: scaler, isName: isName),
    maxLines: maxLines,
  )..layout(maxWidth: width);
  final size = Size(
    painter
        .computeLineMetrics()
        .map((line) => line.width)
        .fold(0.0, math.max)
        .clamp(0.0, width),
    painter.height,
  );
  painter.dispose();
  return size;
}

/// How many lines [text] has in [style] in [context], as a `Text` of it with no
/// limit sets it in a room [width] wide: set as [nfTextHeightOf] sets it.
///
/// Internal to the kit: the barrel does not export it.
int nfTextLinesOf(
  BuildContext context,
  String text,
  TextStyle style, {
  required double width,
  bool isName = false,
}) {
  final painter = nfLabelPainter(
    nfLabelLineOf(context, text, style, isName: isName),
    maxLines: null,
  )..layout(maxWidth: width);
  final lines = painter.computeLineMetrics().length;
  painter.dispose();
  return lines;
}

/// How large [texts] are set where a line is [width] wide, so that each of their
/// words fits it: at the page's own scale where all do, else smaller, all by the
/// same share, as the longest word needs.
///
/// No text is set at less than [least] times its own size, so the share stops
/// where the first of them comes to it: a phone may let small text grow more than
/// large text. A text with a word that has no room even then counts for nothing:
/// that word is broken either way, and is better read large. At ordinary text
/// sizes nothing is measured.
///
/// Internal to the kit: the barrel does not export it.
TextScaler nfWordScalerOf(
  BuildContext context,
  List<(String, TextStyle)> texts, {
  required double width,
  required double least,
  bool isName = false,
}) {
  final own = MediaQuery.textScalerOf(context);
  TextScaler at(double share) => share == 1 ? own : _Share(own, share);
  var floor = 0.0;
  for (final (_, style) in texts) {
    final size = style.fontSize!;
    floor = math.max(floor, least * size / own.scale(size));
  }
  if (floor >= 1) return own;
  double longestWord(String text, TextStyle style, double share) {
    final painter = nfLabelPainter(
      nfLabelLineOf(context, text, style, scaler: at(share), isName: isName),
      maxLines: null,
    )..layout();
    final word = painter.minIntrinsicWidth;
    painter.dispose();
    return word;
  }

  var share = 1.0;
  for (final (text, style) in texts) {
    final wide = longestWord(text, style, share);
    if (wide <= width) continue;
    final narrow = longestWord(text, style, floor);
    if (narrow > width) continue;
    // The space between letters doesn't shrink with them, so a word isn't as
    // much narrower as its letters are smaller: the share lies on the line
    // between the two widths, half a dp under the room for what a division loses.
    final fits =
        floor + (share - floor) * (width - .5 - narrow) / (wide - narrow);
    share = fits > floor && longestWord(text, style, fits) <= width
        ? fits
        : floor;
  }
  return at(share);
}

/// How large [text] is set to have room on [lines] lines [width] wide, its words
/// whole: at the page's own scale where it has, else as much smaller as it takes,
/// down to [least], a size as it is drawn. A text that has no room even then is
/// set at that, or smaller where one of its words asks for it ([nfWordScalerOf]).
///
/// What an extension's row reads of its name in large text (`NfExtensionRow`), and
/// what `NfWholeWords` reads of a text whose lines are counted.
///
/// Internal to the kit: the barrel does not export it.
TextScaler nfLinesScalerOf(
  BuildContext context,
  String text,
  TextStyle style, {
  required double width,
  required int lines,
  required double least,
  bool isName = false,
}) {
  final own = MediaQuery.textScalerOf(context);
  final size = style.fontSize!;
  final room = width - .5;
  TextScaler at(double share) => share == 1 ? own : _Share(own, share);
  bool fits(double share) {
    final painter = nfLabelPainter(
      nfLabelLineOf(context, text, style, scaler: at(share), isName: isName),
      maxLines: null,
    )..layout();
    // Asked before the lines are set: a word that they break counts as its pieces
    // after that.
    final hasWideWord = painter.minIntrinsicWidth > room;
    // Half a dp under the room, as for [nfWordScalerOf]: a line that fills it to
    // the last loses its last letter to the dots.
    painter.layout(maxWidth: room);
    final fits =
        painter.computeLineMetrics().length <= lines &&
        !(hasWideWord && _breaksWord(painter));
    painter.dispose();
    return fits;
  }

  if (fits(1)) return own;
  final floor = math.min(1.0, least / own.scale(size));
  if (!fits(floor)) {
    final words = nfWordScalerOf(
      context,
      [(text, style)],
      width: width,
      least: 1,
      isName: isName,
    );
    return words.scale(size) < least ? words : at(floor);
  }
  // Where a line breaks jumps with the size, so the largest is looked for, to
  // less than a pixel of a letter.
  var small = floor, large = 1.0;
  for (var i = 0; i < 4; i++) {
    final middle = (small + large) / 2;
    if (fits(middle)) {
      small = middle;
    } else {
      large = middle;
    }
  }
  return at(small);
}

/// Whether a line of [painter]'s text ends within a word. What a hyphen joins is
/// two of them, "Stremio-" and "Quellen", and may stand on two lines.
bool _breaksWord(TextPainter painter) {
  final length = painter.plainText.length;
  var at = 0;
  while (at < length) {
    final end = painter.getLineBoundary(TextPosition(offset: at)).end;
    if (end >= length) return false;
    final word = painter.getWordBoundary(TextPosition(offset: end));
    if (word.start < end && end < word.end) return true;
    // A space at a line's end may belong to neither line.
    at = math.max(end, at + 1);
  }
  return false;
}

/// A text scale that is [share] of [whole] at every size.
@immutable
final class _Share extends TextScaler {
  const _Share(this.whole, this.share);

  final TextScaler whole;
  final double share;

  @override
  double scale(double fontSize) => whole.scale(fontSize) * share;

  @override
  // The framework still asks every scale for it.
  // ignore: deprecated_member_use
  double get textScaleFactor => whole.textScaleFactor * share;

  @override
  bool operator ==(Object other) =>
      other is _Share && other.whole == whole && other.share == share;

  @override
  int get hashCode => Object.hash(whole, share);
}
