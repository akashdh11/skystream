import 'dart:math' as math;

import 'package:flutter/painting.dart'
    show
        BorderRadius,
        BoxDecoration,
        EdgeInsetsDirectional,
        FontWeight,
        TextOverflow,
        TextStyle;
import 'package:flutter/widgets.dart'
    show
        BuildContext,
        Center,
        DecoratedBox,
        MediaQuery,
        Padding,
        SizedBox,
        StatelessWidget,
        Text,
        ValueKey,
        Widget,
        Wrap;

import '../../adaptive/adaptive_types.dart' show DeviceClass;
import '../../tokens/nf_tinted_ground.dart' show NfTintedGround;
import '../../tokens/nf_tokens.dart' show NfContext, NfTokens;
import '../../tokens/nf_type.dart' show lineStrut, scaledLineHeight;
import '../../tokens/nf_units.dart' show tvPx;
import '../text/nf_letters_feet.dart' show NfLettersFeet;

/// The key of the box that paints a tag's fill, which the kit's test probes
/// read (`surfaceColor`).
const ValueKey<String> _surfaceKey = ValueKey<String>('nf.surface');

/// How high a tag is at the least: 28 dp, and on a TV the board's 42 px.
const double _least = 28;

/// How far its label lies from its start and its end: 12 dp, and on a TV the
/// board's 18 px.
const double _across = 12;

/// The gap between two tags, in a line and from line to line: 8 dp, and on a
/// TV the board's 12 px.
const double _gap = 8;

/// What a title is about, for reading (plan 4B): "Mystery", "Slow burn",
/// "Based on a book", in a row of small chips that wraps.
///
/// A tag is a stadium of `surface3`, 28 dp high (21 on a TV), or as high as its
/// line where large text needs more. Its [labels] are one line each of the type
/// ramp's `label` at 500 in text-2, 12 dp from the tag's ends (9 on a TV). The
/// tags stand 8 dp apart both ways (6 on a TV), and one longer than the row is
/// cut to it with an ellipsis.
///
/// It draws what it is given: which tags, how many of them and how they are
/// spelled is the page's to say. It does nothing else: no stop, no tap. A chip
/// that filters is `NfChip`.
class NfTags extends StatelessWidget {
  /// A tag for each of [labels], in their order.
  const NfTags(this.labels, {super.key});

  /// What the tags say. They are a parameter because the kit holds no strings.
  final List<String> labels;

  /// How high a tag is, for whoever sets it beside something else.
  static double heightOf(BuildContext context) {
    final tokens = context.nf;
    return math.max(
      tokens.device == DeviceClass.tv ? tvPx(42) : _least,
      scaledLineHeight(MediaQuery.textScalerOf(context), _styleOf(tokens)),
    );
  }

  static TextStyle _styleOf(NfTokens tokens) => tokens.typography.label
      .copyWith(fontWeight: FontWeight.w500, color: tokens.colors.text2);

  @override
  Widget build(BuildContext context) {
    // A size, so the device's, as a tag's own are.
    final gap = context.nf.device == DeviceClass.tv ? tvPx(12) : _gap;
    return Wrap(
      spacing: gap,
      runSpacing: gap,
      children: [for (final label in labels) _Tag(label)],
    );
  }
}

/// One tag of an [NfTags].
class _Tag extends StatelessWidget {
  const _Tag(this.label);

  final String label;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nf;
    final tv = tokens.device == DeviceClass.tv;
    final style = NfTags._styleOf(tokens);
    final height = NfTags.heightOf(context);
    return DecoratedBox(
      key: _surfaceKey,
      decoration: BoxDecoration(
        color: NfTintedGround.fillIn(context, tokens.colors.surface3),
        borderRadius: BorderRadius.circular(height / 2),
      ),
      child: Padding(
        padding: EdgeInsetsDirectional.symmetric(
          horizontal: tv ? tvPx(18) : _across,
        ),
        child: SizedBox(
          height: height,
          child: Center(
            widthFactor: 1,
            child: NfLettersFeet(
              child: Text(
                label,
                maxLines: 1,
                softWrap: false,
                overflow: TextOverflow.ellipsis,
                style: style,
                strutStyle: lineStrut(style),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
