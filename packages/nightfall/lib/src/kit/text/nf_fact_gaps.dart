import 'dart:ui' show Canvas, FontWeight, Offset;

import 'package:flutter/painting.dart' show TextPainter, TextStyle;
import 'package:flutter/widgets.dart' show BuildContext;

import '../../adaptive/adaptive_types.dart' show DeviceClass;
import '../../tokens/nf_over_art.dart' show NfOverArt;
import '../../tokens/nf_tokens.dart' show NfContext;
import '../../tokens/nf_units.dart' show tvPx;
import 'nf_label_line.dart' show NfLabelLine, nfLabelLineOf, nfLabelPainter;

/// The gap between two things in a line that are no plain text, on [device]: 8 dp,
/// and on a TV the board's 12 px.
///
/// Internal to the kit: the barrel does not export it.
double nfFactGapOf(DeviceClass device) =>
    device == DeviceClass.tv ? tvPx(12) : 8;

/// The gap between a fact's glyph and its text on [device]: 4 dp, and on a TV the
/// board's 6 px.
///
/// The line under a hero's title (`HeroMetaRow`) and the one of a title's page
/// (`NfFactsRow`) both read this and what follows, so that they stay one look.
///
/// Internal to the kit: the barrel does not export it.
double nfFactGlyphGapOf(DeviceClass device) =>
    device == DeviceClass.tv ? tvPx(6) : 4;

/// How a fact is written: in `label`, at 500 in the quiet ink of words on a picture.
/// One that stands out, the score, is `label` as it is, in text-1. One that stands
/// [aside], where the title comes from, is at 400: a darker ink wouldn't read on a
/// white picture.
///
/// Internal to the kit: the barrel does not export it.
TextStyle nfFactStyleOf(
  BuildContext context, {
  bool strong = false,
  bool aside = false,
}) {
  final tokens = context.nf;
  final label = tokens.typography.label;
  return strong
      ? label.copyWith(color: tokens.colors.text1)
      : label.copyWith(
          fontWeight: aside ? FontWeight.w400 : FontWeight.w500,
          color: NfOverArt.quiet,
        );
}

/// What stands between two facts of a title that follow each other on a line: a dot
/// with a space at each side, as between two words of any other line. Where the line
/// ends there is none.
///
/// Internal to the kit: the barrel does not export it.
NfLabelLine nfFactDotOf(BuildContext context) =>
    nfLabelLineOf(context, '\u00A0·\u00A0', nfFactStyleOf(context));

/// The dots in a line of facts, which the line draws itself: a text for each would be
/// read out.
///
/// Internal to the kit: the barrel does not export it.
final class NfFactDots {
  /// Dots as [nfFactDotOf] says.
  NfFactDots(this._line);

  NfLabelLine _line;
  TextPainter? _painter;

  /// Takes another [line], and says whether it is another.
  bool renew(NfLabelLine line) {
    if (_line == line) return false;
    _line = line;
    dispose();
    return true;
  }

  TextPainter get _laid =>
      _painter ??= nfLabelPainter(_line, maxLines: 1)..layout();

  /// How far two facts stand apart, the dot between them.
  double get width => _laid.width;

  /// Draws one, whose left end is at [start] on a line [height] high.
  void paint(Canvas canvas, Offset start, double height) =>
      _laid.paint(canvas, start.translate(0, (height - _laid.height) / 2));

  void dispose() {
    _painter?.dispose();
    _painter = null;
  }
}
