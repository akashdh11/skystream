import 'package:flutter/painting.dart' show TextScaler, TextStyle;
import 'package:flutter/widgets.dart'
    show BuildContext, LayoutBuilder, MediaQuery, StatelessWidget, Widget;

import 'nf_label_width.dart' show nfLinesScalerOf, nfWordScalerOf;

/// Texts that may wrap, set a little smaller in large text where one of their
/// words is wider than the line.
///
/// Such a word is broken wherever the line ends, and in Kannada that is between
/// a letter and its vowel sign, which then stands on a line by itself (plan 7C,
/// R5). [builder] gets the scale at which each word has room (`nfWordScalerOf`),
/// one for all [texts], so that a title stays larger than the line under it. At
/// ordinary text sizes it gets null, and nothing is measured.
///
/// With [lines] one text is also set smaller until it has room on that many
/// lines, so that it is cut only where it has none at [least] either.
///
/// In large text it asks for the room it gets, so it can't stand in an
/// `IntrinsicHeight` or an `IntrinsicWidth`.
class NfWholeWords extends StatelessWidget {
  /// The [texts] that [builder] draws, their words whole.
  const NfWholeWords({
    super.key,
    required this.texts,
    this.least = 1,
    this.lines,
    this.isName = false,
    required this.builder,
  }) : assert(
         lines == null || texts.length == 1,
         'lines are counted for one text',
       );

  /// Each text and its style.
  final List<(String, TextStyle)> texts;

  /// The least of its own size that a text is set at to keep a word whole, or to
  /// have room on [lines].
  final double least;

  /// How many lines the one text of [texts] may have; null where only its words
  /// count.
  final int? lines;

  /// Whether [texts] are titles, which [builder] draws as `NfOwnWay.ofName` says,
  /// and which are measured so.
  final bool isName;

  /// Draws the texts at the scale it is given, the page's own where that is
  /// null.
  final Widget Function(TextScaler? scaler) builder;

  @override
  Widget build(BuildContext context) {
    final scaler = MediaQuery.textScalerOf(context);
    final isLarge = texts.every(
      (it) => scaler.scale(it.$2.fontSize!) > least * it.$2.fontSize!,
    );
    if (!isLarge) return builder(null);
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final lines = this.lines;
        if (lines == null) {
          return builder(
            nfWordScalerOf(
              context,
              texts,
              width: width,
              least: least,
              isName: isName,
            ),
          );
        }
        final (text, style) = texts.single;
        return builder(
          nfLinesScalerOf(
            context,
            text,
            style,
            width: width,
            lines: lines,
            least: least * style.fontSize!,
            isName: isName,
          ),
        );
      },
    );
  }
}
