import 'package:flutter/widgets.dart';

/// How wide [label] is on one line in [style] in [context], as a `Text` of it
/// with no wrap sets it there, rounded up to a whole dp, so a box sized by it
/// never cuts its text: on the default text style, bold where the platform asks
/// for bold text, with the platform's spacing overrides, at the page's text
/// scale, in its direction and locale. As the kit reads a label (its
/// `nfLabelWidthOf`, which its barrel keeps to itself).
///
/// It makes [context] depend on all of these, and lays the text out at each
/// call: read it where one of them changes, not in every build.
double labelWidthOf(BuildContext context, String label, TextStyle style) {
  final defaults = DefaultTextStyle.of(context);
  final shown = shownStyleOf(context, style);
  final painter = TextPainter(
    text: TextSpan(
      text: label,
      style: shown.merge(
        TextStyle(
          height: MediaQuery.maybeLineHeightScaleFactorOverrideOf(context),
          letterSpacing: MediaQuery.maybeLetterSpacingOverrideOf(context),
          wordSpacing: MediaQuery.maybeWordSpacingOverrideOf(context),
        ),
      ),
    ),
    textDirection: Directionality.of(context),
    textScaler: MediaQuery.textScalerOf(context),
    maxLines: 1,
    locale: Localizations.maybeLocaleOf(context),
    textWidthBasis: defaults.textWidthBasis,
    textHeightBehavior:
        defaults.textHeightBehavior ??
        DefaultTextHeightBehavior.maybeOf(context),
  )..layout();
  final width = painter.width;
  painter.dispose();
  return width.ceilToDouble();
}

/// [style] as a `Text` in [context] draws it: on the default text style, and bold
/// where the platform asks for bold text.
TextStyle shownStyleOf(BuildContext context, TextStyle style) {
  final shown = DefaultTextStyle.of(context).style.merge(style);
  return MediaQuery.boldTextOf(context)
      ? shown.merge(const TextStyle(fontWeight: FontWeight.bold))
      : shown;
}
