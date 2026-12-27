import 'dart:math' as math;
import 'dart:ui' show FontWeight, Radius;

import 'package:flutter/painting.dart'
    show
        Border,
        BorderRadius,
        BoxDecoration,
        EdgeInsets,
        EdgeInsetsDirectional,
        TextStyle;
import 'package:flutter/widgets.dart'
    show
        BuildContext,
        Center,
        CrossAxisAlignment,
        DecoratedBox,
        Expanded,
        Icon,
        IconData,
        MediaQuery,
        Padding,
        Row,
        Semantics,
        SizedBox,
        StatelessWidget,
        Text,
        ValueKey,
        Widget;

import '../../tokens/nf_tokens.dart' show NfContext, NfTokens;
import '../../tokens/nf_type.dart' show scaledLineHeight;
import '../icons/nf_icons.dart' show NfIcons;
import '../text/nf_label_width.dart' show nfTextHeightOf;

/// A note on a page (KC-SETTINGS; plan 6A §4): a sentence or two that explain
/// the settings beside it, behind a glyph, on a quiet card of its own.
///
/// The card is surface-2 in a hairline. The glyph stands at the middle of the
/// text's first line, whatever the text size, and the text wraps and is never
/// cut. Both are in text-2: a note explains, and never warns or asks.
///
/// A screen reader reads its text, and nothing of the glyph. It is no button
/// and no focus stop. The kit holds no texts, so its [text] is a parameter. It
/// draws no space round itself.
class NfInfoNote extends StatelessWidget {
  /// A note that says [text], behind [icon].
  const NfInfoNote(this.text, {super.key, this.icon = NfIcons.info});

  /// What the note says.
  final String text;

  /// The glyph before the text: the sign for information, unless the note is
  /// about something that has a sign of its own.
  final IconData icon;

  /// How high the lines of a note are, times its text's size: the boards set it
  /// wider than other text of its size, for it is read and not scanned.
  static const double _lineHeight = 1.45;

  static TextStyle _style(NfTokens tokens) => tokens.typography.label.copyWith(
    fontWeight: FontWeight.w400,
    height: _lineHeight,
    color: tokens.colors.text2,
  );

  /// How high one line of the text is in [context], and the box that the first
  /// one shares with the glyph, which is as high as the higher of the two, with
  /// each at its middle.
  static ({double line, double first}) _linesIn(
    BuildContext context,
    NfTokens tokens,
  ) {
    final line = scaledLineHeight(
      MediaQuery.textScalerOf(context),
      _style(tokens),
    );
    return (line: line, first: math.max(line, tokens.sizes.noteIcon));
  }

  /// How high this note is laid out in [context] when it is [width] wide, with
  /// its text on the lines it takes there.
  ///
  /// It is for a list that knows where its rows lie before it has built them, as
  /// the kit's picker does ([NfMenuRow.heightIn]). It lays the text out once, so
  /// a list keeps what it gives.
  double heightIn(BuildContext context, double width) {
    final tokens = context.nf;
    final sizes = tokens.sizes;
    final (:line, :first) = _linesIn(context, tokens);
    final room =
        width -
        sizes.notePadding.horizontal -
        2 * sizes.hairline -
        sizes.noteIcon -
        sizes.noteGap;
    final words = nfTextHeightOf(
      context,
      text,
      _style(tokens),
      width: math.max(0, room),
    );
    return sizes.notePadding.vertical +
        2 * sizes.hairline +
        // One line of text can be lower than the box of the glyph beside it.
        math.max(first, (first - line) / 2 + words);
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.nf;
    final colors = tokens.colors;
    final sizes = tokens.sizes;
    final style = _style(tokens);
    final (:line, :first) = _linesIn(context, tokens);
    return Semantics(
      container: true,
      child: DecoratedBox(
        key: const ValueKey<String>('nf.surface'),
        decoration: BoxDecoration(
          color: colors.surface2,
          border: Border.all(color: colors.hairline, width: sizes.hairline),
          borderRadius: BorderRadius.all(Radius.circular(tokens.radii.card)),
        ),
        child: Padding(
          padding: sizes.notePadding.add(EdgeInsets.all(sizes.hairline)),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                height: first,
                child: Center(
                  child: Icon(icon, size: sizes.noteIcon, color: colors.text2),
                ),
              ),
              SizedBox(width: sizes.noteGap),
              Expanded(
                child: Padding(
                  padding: EdgeInsetsDirectional.only(top: (first - line) / 2),
                  child: Text(text, style: style),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
