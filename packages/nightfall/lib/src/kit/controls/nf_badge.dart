import 'dart:math' as math;

import 'package:flutter/painting.dart'
    show
        Border,
        BorderRadius,
        BoxDecoration,
        BoxShape,
        Color,
        EdgeInsetsDirectional,
        FontWeight,
        Radius,
        TextOverflow,
        TextScaler,
        TextStyle;
import 'package:flutter/rendering.dart' show BoxConstraints;
import 'package:flutter/widgets.dart'
    show
        BuildContext,
        Center,
        ConstrainedBox,
        DecoratedBox,
        Flexible,
        Icon,
        IconData,
        Localizations,
        MainAxisSize,
        MediaQuery,
        Padding,
        Row,
        SizedBox,
        StatelessWidget,
        Text,
        ValueKey,
        Widget;

import '../../adaptive/adaptive_types.dart' show DeviceClass;
import '../../tokens/nf_caps.dart' show nfCaps;
import '../../tokens/nf_colors.dart' show NfColors;
import '../../tokens/nf_tokens.dart' show NfContext, NfTokens;
import '../../tokens/nf_type.dart' show lineStrut, scaledLineHeight;
import '../../tokens/nf_units.dart' show tvPx;
import '../text/nf_fit_line.dart' show NfFitLine;
import '../text/nf_label_width.dart' show nfLabelWidthOf;
import 'nf_art_ground.dart' show NfArtGround;

/// The key of the box that paints the badge's fill and outline, which the
/// kit's test probes read (`surfaceColor`, `surfaceBorder`).
const ValueKey<String> _surfaceKey = ValueKey<String>('nf.surface');

/// How high a badge is at the least: 20 dp, and on a TV the board's 30 px.
const double _least = 20;

/// How far its label lies from its start and its end: 8 dp, and on a TV the
/// board's 12 px.
const double _across = 8;

/// How high the glyph before the label is at 100 % text: 12 dp, and on a TV
/// the board's 18 px. A mark gets a box of the same size.
const double _glyph = 12;

/// How far the dot before the label is across at 100 % text: 6 dp, and on a TV
/// the board's 9 px.
const double _dot = 6;

/// The gap between either and the label: 4 dp, and on a TV the board's 6 px.
const double _glyphGap = 4;

/// What a [NfBadge] says by its look.
enum NfBadgeTone {
  /// An outline and no fill, with the label in text-1: what a thing is, "4K",
  /// "HDR", "Movie", "E3".
  outlined,

  /// `surface3` with the label in text-2: a fact beside it, "Stremio",
  /// "Cached", "Beta".
  filled,

  /// [filled] with the label in text-1, which stands out among facts: the one
  /// that is on now, "Now playing".
  current,

  /// `dangerTonal` with the label in danger text: what is wrong with it,
  /// "Down", "Failed", "Not a video". On white it is a line in place of a
  /// fill, so the label reads while the control is pressed too.
  danger;

  /// The fill, the outline and the ink of this tone in [colors]: on a surface,
  /// or, [onWhite], on the white fill of a focused TV control.
  ({Color? fill, Color? line, Color ink}) look(
    NfColors colors, {
    required bool onWhite,
  }) => switch (this) {
    outlined when onWhite => (
      fill: null,
      line: colors.badgeOutlineOnWhite,
      ink: colors.onWhite2,
    ),
    outlined => (fill: null, line: colors.badgeOutline, ink: colors.text1),
    filled when onWhite => (
      fill: colors.veilOnWhite,
      line: null,
      ink: colors.onWhite2,
    ),
    filled => (fill: colors.surface3, line: null, ink: colors.text2),
    current when onWhite => (
      fill: colors.veilOnWhite,
      line: null,
      ink: colors.onWhite1,
    ),
    current => (fill: colors.surface3, line: null, ink: colors.text1),
    danger when onWhite => (
      fill: null,
      line: colors.dangerOutlineOnWhite,
      ink: colors.dangerOnWhite,
    ),
    danger => (fill: colors.dangerTonal, line: null, ink: colors.dangerText),
  };
}

/// A badge beside text (plan 4A): a word or two about the thing a row, a card
/// or a page shows, in a small rounded box. [tone] says what kind of word.
///
/// A badge on a card's art is `NfCardBadge`, and a count is `NfCountBadge`.
///
/// The label is one line of the type ramp's `caption` at 700, 8 dp from the
/// badge's start and end (6 on a TV), and the corners are `NfRadii.badge`. The
/// badge is 20 dp high (15 on a TV), or as high as its line where large text
/// needs more: [heightOf] says how high, for a list that has to know its rows'
/// heights before it builds them. In large text a label without room is drawn
/// smaller before it is cut ([NfFitLine]). In a [caps] badge the capitals are for
/// the eye: a screen reader hears [label] as it is written.
///
/// One thing may stand 4 dp before the label (3 on a TV), and grows with the
/// text: an [icon], 12 dp high (9 on a TV) and in the label's ink; a [dot], half
/// as big, in a colour that says how things are; or a [mark] of the caller's, in
/// a box as big as an icon's. It is for the eye too, and the badge is no higher
/// with it.
///
/// A TV control that takes focus fills with white, and the badges on it are
/// then drawn [onWhite]. On a picture ([NfArtGround]) a [NfBadgeTone.filled] and a
/// [NfBadgeTone.current] one lie on the black that is seen through, with the label
/// in text-1.
///
/// It draws and does nothing else: no stop, no tap.
class NfBadge extends StatelessWidget {
  /// A badge that says [label], in the look of [tone].
  const NfBadge({
    super.key,
    required this.label,
    this.icon,
    this.dot,
    this.mark,
    this.tone = NfBadgeTone.filled,
    this.caps = true,
    this.onWhite = false,
  }) : assert(
         (icon == null ? 0 : 1) +
                 (dot == null ? 0 : 1) +
                 (mark == null ? 0 : 1) <
             2,
         'one thing stands before a label',
       );

  /// What the badge says, as it is written. It is a parameter because the kit
  /// holds no strings.
  final String label;

  /// The glyph before the label, or null for none.
  final IconData? icon;

  /// The colour of the dot before the label, or null for none.
  final Color? dot;

  /// What stands before the label where neither a glyph nor a dot will do, as
  /// the ring of a check that is on its way does; null for nothing.
  final Widget? mark;

  /// The badge's look.
  final NfBadgeTone tone;

  /// Whether the label is drawn in capitals, as a kind or a state is: "MOVIE",
  /// "FAILED". False for what has a spelling of its own: "1080p", and the name of
  /// a provider, an add-on or a service, "Nimbus", "AniList".
  final bool caps;

  /// Whether the badge lies on the white fill of a focused TV control.
  final bool onWhite;

  /// How high a badge is at [context]'s text size, whatever it says.
  static double heightOf(BuildContext context) =>
      heightIn(context.nf, MediaQuery.textScalerOf(context));

  /// How high a badge is in [tokens] at the text size [scaler], as [heightOf]
  /// says: for a list that works out its rows' heights with no context.
  static double heightIn(NfTokens tokens, TextScaler scaler) => math.max(
    // A size, so the device's, as the badge's radius is.
    tokens.device == DeviceClass.tv ? tvPx(30) : _least,
    scaledLineHeight(scaler, _styleOf(tokens)),
  );

  /// How wide a badge is that says [label] with nothing before it, where it has the
  /// room: for whoever has to know what is left beside it before it is laid out.
  static double widthOf(
    BuildContext context,
    String label, {
    bool caps = true,
  }) =>
      nfLabelWidthOf(
        context,
        caps
            ? nfCaps(label, locale: Localizations.maybeLocaleOf(context))
            : label,
        _styleOf(context.nf),
      ) +
      2 * _acrossOf(context.nf);

  static double _acrossOf(NfTokens tokens) =>
      tokens.device == DeviceClass.tv ? tvPx(12) : _across;

  static TextStyle _styleOf(NfTokens tokens) =>
      tokens.typography.caption.copyWith(fontWeight: FontWeight.w700);

  @override
  Widget build(BuildContext context) {
    final tokens = context.nf;
    final tv = tokens.device == DeviceClass.tv;
    var look = tone.look(tokens.colors, onWhite: onWhite);
    if (!onWhite &&
        (tone == NfBadgeTone.filled || tone == NfBadgeTone.current)) {
      // A picture is seen through it, and text-2 is too dark there.
      look = (
        fill: NfArtGround.greyIn(context, look.fill!),
        line: null,
        ink: Color.lerp(
          tokens.colors.text1,
          look.ink,
          NfArtGround.ownIn(context),
        )!,
      );
    }
    final line = look.line;
    final ahead = _ahead(context, ink: look.ink, tv: tv);
    final words = NfFitLine.label(
      context,
      _styleOf(tokens),
      Text(
        caps
            ? nfCaps(label, locale: Localizations.maybeLocaleOf(context))
            : label,
        semanticsLabel: label,
        maxLines: 1,
        softWrap: false,
        overflow: TextOverflow.ellipsis,
        style: _styleOf(tokens).copyWith(color: look.ink),
        strutStyle: lineStrut(_styleOf(tokens)),
      ),
    );
    return ConstrainedBox(
      constraints: BoxConstraints(minHeight: heightOf(context)),
      child: DecoratedBox(
        key: _surfaceKey,
        decoration: BoxDecoration(
          color: look.fill,
          border: line == null
              ? null
              : Border.all(color: line, width: tokens.sizes.hairline),
          borderRadius: BorderRadius.all(Radius.circular(tokens.radii.badge)),
        ),
        child: Padding(
          padding: EdgeInsetsDirectional.symmetric(
            horizontal: _acrossOf(tokens),
          ),
          child: Center(
            widthFactor: 1,
            heightFactor: 1,
            child: ahead == null
                ? words
                : Row(
                    mainAxisSize: MainAxisSize.min,
                    spacing: tv ? tvPx(6) : _glyphGap,
                    children: [
                      ahead,
                      Flexible(child: words),
                    ],
                  ),
          ),
        ),
      ),
    );
  }

  /// What stands before the label, or null.
  Widget? _ahead(BuildContext context, {required Color ink, required bool tv}) {
    final scaler = MediaQuery.textScalerOf(context);
    final size = scaler.scale(tv ? tvPx(18) : _glyph);
    if (icon != null) {
      return Icon(icon, size: size, color: ink);
    }
    if (dot != null) {
      return SizedBox.square(
        dimension: scaler.scale(tv ? tvPx(9) : _dot),
        child: DecoratedBox(
          decoration: BoxDecoration(color: dot, shape: BoxShape.circle),
        ),
      );
    }
    return mark == null ? null : SizedBox.square(dimension: size, child: mark);
  }
}
