import 'dart:math' as math;

import 'package:flutter/painting.dart'
    show BorderRadius, BoxDecoration, EdgeInsetsDirectional, FontWeight, Radius;
import 'package:flutter/rendering.dart' show BoxConstraints;
import 'package:flutter/widgets.dart'
    show
        BuildContext,
        Center,
        ConstrainedBox,
        DecoratedBox,
        MediaQuery,
        Padding,
        StatelessWidget,
        Text,
        TextStyle,
        ValueKey,
        Widget;

import '../../adaptive/adaptive_types.dart' show DeviceClass;
import '../../tokens/nf_tokens.dart' show NfContext, NfTokens;
import '../../tokens/nf_type.dart' show scaledLineHeight;
import '../../tokens/nf_units.dart' show tvPx;
import '../text/nf_label_width.dart' show nfLabelWidthOf;

/// The key of the box that paints the badge's fill, which the kit's test
/// probes read (`surfaceColor`).
const ValueKey<String> _surfaceKey = ValueKey<String>('nf.surface');

/// How high and how wide a badge is at the least (Ruling 3C-19): 18 dp, and on
/// a TV `tvPx(26)`.
const double _least = 18;

/// How far the digits lie from the badge's start and end once they make it
/// wider than it is high: 4 dp, and on a TV `tvPx(6)`. Ruling 3C-19 gives no
/// padding; this keeps two digits and 99+ clear of the rounded ends.
const double _across = 4;

/// The largest count a badge spells out: above it, it says `99+`.
const int _most = 99;

/// A count beside a label (Ruling 3C-19): a tab's downloads, a button's active
/// filters.
///
/// The digits are the type ramp's `caption` at 600, black
/// (`NfColors.onWhite1`) on the person's accent, since counts are the
/// accent's (AA §1.1), on a fill whose corners are `NfRadii.badge` (8, and 6
/// dp on a TV). Above 99 it says `99+`.
///
/// It is at least 18 dp high and wide (`tvPx(26)`, 13 dp, on a TV), and never
/// shorter than its line, so one digit sits in the middle of a box as wide as
/// it is high, and large text grows it rather than clipping it. More digits
/// widen it, 4 dp from each end (`tvPx(6)`, 3 dp, on a TV).
///
/// On the white of a focused TV control the accent, `#E6E6E6`, is about 1.1
/// to 1 against the `#F5F5F5` fill, and the badge would vanish. So [onWhite]
/// draws it in the face's content colour, black, with its digits in text-1, as
/// an accent mark takes the content colour on a white face (1C Ruling 100):
/// the dot of a focused TV item, the check of a focused selected chip.
///
/// ## Quiet
///
/// Where many counts stand in a row, each beside a name, an accent each would
/// shout the names down. [NfCountBadge.quiet] draws its count in text-1 on
/// `surface4` (`#232323`), the same size, and as its caller writes it: a
/// search's sources, each with its results (`NfStatusChip`; plan 3I, SR2).
///
/// ## In words
///
/// [NfCountBadge.said] is the first one with what it counts, "2 new", as its
/// caller writes it: at the end of a repository's row (`NfExtensionRow.count`).
///
/// It draws and does nothing else: no stop, no tap. A screen reader reads its
/// digits; the control it sits in says what they count.
class NfCountBadge extends StatelessWidget {
  /// A badge that shows [count], or `99+` above 99: black on the accent, or
  /// text-1 on black when [onWhite].
  const NfCountBadge({super.key, required int this.count, this.onWhite = false})
    : label = null,
      semanticsLabel = null,
      isQuiet = false,
      assert(count >= 0, 'a count is never negative');

  /// A badge that shows [label], a count as it is written: text-1 on
  /// `surface4`, or on black when [onWhite]. See "Quiet".
  const NfCountBadge.quiet({
    super.key,
    required String this.label,
    this.onWhite = false,
  }) : count = null,
       semanticsLabel = null,
       isQuiet = true;

  /// A badge that shows [label], a count as it is written, in the colours of the
  /// first one. See "In words".
  const NfCountBadge.said({
    super.key,
    required String this.label,
    this.semanticsLabel,
    this.onWhite = false,
  }) : count = null,
       isQuiet = false;

  /// What is counted, 0 or more, or null for a badge that shows [label].
  final int? count;

  /// What a quiet badge says, or one in words; null for one that shows [count].
  final String? label;

  /// What a screen reader says for [label], where that is a number alone. Null
  /// for [label] as it stands.
  final String? semanticsLabel;

  /// Whether it is a quiet one.
  final bool isQuiet;

  /// Whether the badge sits on the white fill of a focused TV control: a fill
  /// of black (`NfColors.onWhite1`) under digits in text-1, in place of its own
  /// colours. Its size is the same either way.
  final bool onWhite;

  /// How wide a badge that shows [count] lies in [context], for a control that
  /// works out its width before it is laid out (`NfButton.widthOf`).
  static double widthOf(BuildContext context, int count) {
    final tokens = context.nf;
    final tv = tokens.device == DeviceClass.tv;
    final style = _styleOf(tokens);
    return math.max(
      _sideOf(context, style),
      nfLabelWidthOf(context, _spelt(count), style) +
          2 * (tv ? tvPx(6) : _across),
    );
  }

  static String _spelt(int count) => count > _most ? '$_most+' : '$count';

  static TextStyle _styleOf(NfTokens tokens) =>
      tokens.typography.caption.copyWith(fontWeight: FontWeight.w600);

  /// How high a badge is, and how wide at the least.
  static double _sideOf(BuildContext context, TextStyle style) => math.max(
    // A size, so the device's, as the badge's radius is.
    context.nf.device == DeviceClass.tv ? tvPx(26) : _least,
    scaledLineHeight(MediaQuery.textScalerOf(context), style),
  );

  @override
  Widget build(BuildContext context) {
    final tokens = context.nf;
    final colors = tokens.colors;
    final tv = tokens.device == DeviceClass.tv;
    final (fill, digits) = onWhite
        ? (colors.onWhite1, colors.text1)
        : isQuiet
        ? (colors.surface4, colors.text1)
        : (colors.accent, colors.onWhite1);
    final style = _styleOf(tokens).copyWith(color: digits);
    final side = _sideOf(context, style);
    return ConstrainedBox(
      constraints: BoxConstraints(minWidth: side, minHeight: side),
      child: DecoratedBox(
        key: _surfaceKey,
        decoration: BoxDecoration(
          color: fill,
          borderRadius: BorderRadius.all(Radius.circular(tokens.radii.badge)),
        ),
        child: Padding(
          padding: EdgeInsetsDirectional.symmetric(
            horizontal: tv ? tvPx(6) : _across,
          ),
          child: Center(
            widthFactor: 1,
            heightFactor: 1,
            child: Text(
              switch (count) {
                null => label!,
                final count => _spelt(count),
              },
              semanticsLabel: semanticsLabel,
              maxLines: 1,
              softWrap: false,
              style: style,
            ),
          ),
        ),
      ),
    );
  }
}
