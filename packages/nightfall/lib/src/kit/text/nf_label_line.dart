import 'dart:ui' show Locale, TextDirection, TextHeightBehavior;

import 'package:flutter/painting.dart'
    show
        FontWeight,
        TextPainter,
        TextScaler,
        TextSpan,
        TextStyle,
        TextWidthBasis;
import 'package:flutter/widgets.dart'
    show
        BuildContext,
        DefaultTextHeightBehavior,
        DefaultTextStyle,
        Localizations,
        MediaQuery;

import 'nf_own_way.dart' show NfOwnWay;

/// A label on one line, as a `Text` of it with no wrap sets it in a context:
/// what [nfLabelLineOf] reads there, and all that [nfLabelLineWidth] measures.
/// Two lines that are equal are equally wide.
///
/// Internal to the kit: the barrel does not export it.
typedef NfLabelLine = ({
  String label,
  TextStyle style,
  TextDirection direction,
  TextScaler scaler,
  Locale? locale,
  TextWidthBasis widthBasis,
  TextHeightBehavior? heightBehavior,
});

/// [label] in [style] as a `Text` of it with no wrap sets it in [context]: on
/// the default text style, bold where the platform asks for bold text, with the
/// platform's spacing overrides, at the page's text scale or at [scaler], in its
/// locale and its direction, or that of a name that goes the other way
/// ([NfOwnWay]), a title's where it [isName]. It makes [context] depend on each of
/// these.
NfLabelLine nfLabelLineOf(
  BuildContext context,
  String label,
  TextStyle style, {
  TextScaler? scaler,
  bool isName = false,
}) {
  final defaults = DefaultTextStyle.of(context);
  var shown = style.inherit ? defaults.style.merge(style) : style;
  if (MediaQuery.boldTextOf(context)) {
    shown = shown.merge(const TextStyle(fontWeight: FontWeight.bold));
  }
  final height = MediaQuery.maybeLineHeightScaleFactorOverrideOf(context);
  final letterSpacing = MediaQuery.maybeLetterSpacingOverrideOf(context);
  final wordSpacing = MediaQuery.maybeWordSpacingOverrideOf(context);
  if (height != null || letterSpacing != null || wordSpacing != null) {
    shown = shown.merge(
      TextStyle(
        height: height,
        letterSpacing: letterSpacing,
        wordSpacing: wordSpacing,
      ),
    );
  }
  return (
    label: label,
    style: shown,
    direction: NfOwnWay.directionOf(context, label, isName: isName),
    scaler: scaler ?? MediaQuery.textScalerOf(context),
    locale: Localizations.maybeLocaleOf(context),
    widthBasis: defaults.textWidthBasis,
    heightBehavior:
        defaults.textHeightBehavior ??
        DefaultTextHeightBehavior.maybeOf(context),
  );
}

/// The painter of [line], which wraps to [maxLines] lines at most, or to as many
/// as it needs when that is null. It is the caller's to lay out and to dispose
/// of.
TextPainter nfLabelPainter(NfLabelLine line, {required int? maxLines}) =>
    TextPainter(
      text: TextSpan(text: line.label, style: line.style),
      textDirection: line.direction,
      textScaler: line.scaler,
      maxLines: maxLines,
      locale: line.locale,
      textWidthBasis: line.widthBasis,
      textHeightBehavior: line.heightBehavior,
    );

/// How wide [line] is.
double nfLabelLineWidth(NfLabelLine line) {
  final painter = nfLabelPainter(line, maxLines: 1)..layout();
  final width = painter.width;
  painter.dispose();
  return width;
}
