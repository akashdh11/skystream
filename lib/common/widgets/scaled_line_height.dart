import 'package:flutter/foundation.dart' show precisionErrorTolerance;
import 'package:flutter/widgets.dart' show StrutStyle, TextScaler, TextStyle;
import 'package:nightfall/nightfall.dart' show NfType;

/// How high one line of [style] is at the text scale [scaler], rounded up to
/// a whole dp: as the kit reads a line (its `scaledLineHeight`, which its
/// barrel keeps to itself), so a box sized by it never cuts its text. The text
/// engine sets a line in whole dp, and a box a fraction shorter than its text
/// would overflow it.
///
/// The plain screens size their fixed rows by it (plan 2J): Search's sections
/// and the sources panel's rows. It is their one reading of a line, so a
/// change to it reaches both (the final review's M4).
double scaledLineHeight(TextScaler scaler, TextStyle style) =>
    (scaler.scale(style.fontSize!) * style.height! - precisionErrorTolerance)
        .ceilToDouble();

/// Keeps each line of a text in [style] to its [scaledLineHeight], for a text in a
/// box that is as high as its lines.
///
/// Letters that the app's font lacks, Kannada's say, come from another font,
/// which sits deeper in its line. A line with them would be up to a sixth higher,
/// and its box would cut it at the foot. As it is, such letters reach under
/// their line a little. The kit's own `lineStrut`, which its barrel keeps to
/// itself.
StrutStyle lineStrut(TextStyle style) =>
    StrutStyle.fromTextStyle(style, forceStrutHeight: true);

/// How wide something is that has room for as much text of [style] as [width] has
/// at the normal size. `scaler.scale(width)` isn't that: Android sets small text
/// twice as large at 200 %, and leaves 100 dp as they are.
double scaledWidth(TextScaler scaler, double width, TextStyle style) =>
    width * scaler.scale(style.fontSize!) / style.fontSize!;

/// How many lines a text may have that has [most] at the normal size. Where the
/// kit calls the text large ([NfType.isLarge]) it gets as many more as its letters
/// are larger, so that the same words can be read.
int linesAt(TextScaler scaler, NfType type, {required int most}) {
  const size = 14.0;
  return type.isLarge(scaler)
      ? (most * scaler.scale(size) / size).ceil()
      : most;
}
