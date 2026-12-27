import 'dart:math' as math;
import 'dart:ui' show Color;

import 'package:flutter/painting.dart'
    show FontWeight, TextOverflow, TextScaler, TextStyle;
import 'package:flutter/widgets.dart'
    show BuildContext, Localizations, MediaQuery, StatelessWidget, Text, Widget;

import '../../tokens/nf_caps.dart' show nfCaps;
import '../../tokens/nf_tokens.dart' show NfContext;
import '../../tokens/nf_type.dart' show lineStrut;
import 'nf_fit_line.dart' show NfFitLine;
import 'nf_label_line.dart' show nfLabelLineOf, nfLabelLineWidth;

/// How much of its size the line is tracked by: the boards' 0.14 em.
const double _tracking = .14;

/// A letter of a script that has no capitals.
final RegExp _uncased = RegExp(r'\p{Lo}', unicode: true);

/// The small line above a title: [text] in capitals, one line of the type
/// ramp's `caption` at 600, cut with an ellipsis. In large text a line that is
/// too long is drawn smaller first, down to its size at 100 %
/// ([NfFitLine.label]). It stands over the hero's queue, and over the title that
/// opens a picker (`NfPickerTitle`). A screen reader hears [text] as it is
/// written.
///
/// It is tracked by its size at the text scale, but in a script with no
/// capitals: tracking pulls apart the letters Devanagari joins.
///
/// Internal to the kit: the barrel does not export it.
class NfEyebrow extends StatelessWidget {
  /// The line that says [text] in [color].
  const NfEyebrow(this.text, {super.key, this.color});

  /// What the line says, in the case of the language: it is drawn in capitals.
  final String text;

  /// The colour, or null for text-1, which can be read where a scrim over
  /// artwork is lightest.
  final Color? color;

  /// The room that the line of [text] needs in [context] to stand whole: what it
  /// takes at 100 %, or at a smaller text scale.
  static double leastWidthOf(BuildContext context, String text) {
    final own = context.nf.typography.caption.fontSize!;
    final set = MediaQuery.textScalerOf(context).scale(own);
    final scaler = TextScaler.linear(math.min(own, set) / own);
    return nfLabelLineWidth(
      nfLabelLineOf(
        context,
        nfCaps(text, locale: Localizations.maybeLocaleOf(context)),
        _styleOf(context, text, scaler),
        scaler: scaler,
      ),
    );
  }

  /// The style of [text]'s line, tracked by its size at [scaler].
  static TextStyle _styleOf(
    BuildContext context,
    String text,
    TextScaler scaler,
  ) {
    final caption = context.nf.typography.caption;
    return caption.copyWith(
      fontWeight: FontWeight.w600,
      letterSpacing: _uncased.hasMatch(text)
          ? null
          : _tracking * scaler.scale(caption.fontSize!),
    );
  }

  @override
  Widget build(BuildContext context) {
    final style = _styleOf(
      context,
      text,
      MediaQuery.textScalerOf(context),
    ).copyWith(color: color ?? context.nf.colors.text1);
    return NfFitLine.label(
      context,
      style,
      Text(
        nfCaps(text, locale: Localizations.maybeLocaleOf(context)),
        semanticsLabel: text,
        maxLines: 1,
        softWrap: false,
        overflow: TextOverflow.ellipsis,
        strutStyle: lineStrut(style),
        style: style,
      ),
    );
  }
}
