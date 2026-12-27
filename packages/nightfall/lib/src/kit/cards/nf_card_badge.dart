import 'dart:math' as math;

import 'package:flutter/painting.dart'
    show
        Border,
        BorderRadius,
        BoxDecoration,
        EdgeInsetsDirectional,
        FontWeight,
        Radius,
        TextOverflow;
import 'package:flutter/widgets.dart'
    show
        BuildContext,
        DecoratedBox,
        Localizations,
        MediaQuery,
        Padding,
        StatelessWidget,
        Text,
        ValueKey,
        Widget;

import '../../adaptive/adaptive_types.dart' show DeviceClass;
import '../../tokens/nf_caps.dart' show nfCaps;
import '../../tokens/nf_tokens.dart' show NfContext;
import '../../tokens/nf_type.dart' show lineStrut;
import '../../tokens/nf_units.dart' show tvPx;
import '../controls/nf_art_ground.dart' show NfArtGround;
import '../text/nf_fit_line.dart' show NfFitLine;
import '../text/nf_label_width.dart' show nfLabelWidthOf;
import '../text/nf_letters_feet.dart' show NfLettersFeet;

/// The key of the box that paints a badge's fill, which the kit's test probes
/// read (`surfaceColor`).
const ValueKey<String> _surfaceKey = ValueKey<String>('nf.surface');

/// How far a badge's label lies from its start and its end: 6 dp, and on a TV
/// the board's 8 px, 4 dp (Ruling 3C-17).
const double _across = 6;

/// How far a badge's label lies from its top and its bottom: 2 dp, and on a TV
/// the board's 3 px, 1.5 dp.
const double _down = 2;

/// The least of its size at 100 % text that a label without room is drawn at:
/// "Watched" in Greek, on a poster of the narrowest phone (320 dp).
const double _least = .62;

/// What a [NfCardBadge] says by its colours (Ruling 3C-17; AA §1.1).
enum NfCardBadgeTone {
  /// `surface2` (`#141414`) with its label in text-1: a quality or a newness,
  /// "4K", "NEW".
  neutral,

  /// `danger` (`#FF5D5D`) with its label in `liveText` (`#1A0505`): LIVE
  /// (R3-29), the colours of the player's Go to live.
  live,

  /// No fill, a line `NfSizes.hairline` wide in `badgeLineArt` (white at 32 %)
  /// with its label in text-1: a title's type beside its provider's filled
  /// badge, in a hero's meta row (plan 3S, H5). What lies under it has to be
  /// dark enough to read on, as a hero's scrim is.
  outlined,
}

/// A badge on a card's art (CARD-16; Ruling 3C-17): a short label on a small
/// rounded fill.
///
/// The label is the type ramp's `caption` at 700, in capitals through `nfCaps`
/// (R3-1) unless [caps] is off, on one line. Where that has no room it is drawn
/// smaller, down to 62 % of its size, before it is cut. It is padded 6 dp at its
/// start and end and 2 above and below (the TV board's 8 × 3 px, 4 × 1.5 dp), and
/// the fill's corners are `NfRadii.badge` (8, and 6 dp on a TV). [tone] picks the
/// colours, and an outline takes no room of its own.
///
/// A card lays its badges in a row at the top start of its art
/// (`NfPosterCard.badges`), and a hero its slide's provider and type in its
/// meta row. The capitals are for the eye: a screen reader hears [label] as it
/// is given.
class NfCardBadge extends StatelessWidget {
  /// A badge that says [label], in the colours of [tone].
  const NfCardBadge({
    super.key,
    required this.label,
    this.tone = NfCardBadgeTone.neutral,
    this.caps = true,
  });

  /// What the badge says, as it is written. It is a parameter because the kit
  /// holds no strings.
  final String label;

  /// The badge's colours.
  final NfCardBadgeTone tone;

  /// Whether the label is drawn in capitals, as a kind or a state is: "MOVIE",
  /// "LIVE". False for a name, a provider's say, which has letters of its own.
  final bool caps;

  /// How wide a badge of [label] is in [context], given the room.
  static double widthOf(
    BuildContext context,
    String label, {
    bool caps = true,
  }) {
    final tokens = context.nf;
    final tv = tokens.device == DeviceClass.tv;
    return 2 * (tv ? tvPx(8) : _across) +
        nfLabelWidthOf(
          context,
          caps
              ? nfCaps(label, locale: Localizations.maybeLocaleOf(context))
              : label,
          tokens.typography.caption.copyWith(fontWeight: FontWeight.w700),
        );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.nf;
    final colors = tokens.colors, caption = tokens.typography.caption;
    final scaler = MediaQuery.textScalerOf(context), own = caption.fontSize!;
    // A size, so the device's, as the badge's radius is.
    final tv = tokens.device == DeviceClass.tv;
    final (fill, content) = switch (tone) {
      NfCardBadgeTone.neutral => (
        NfArtGround.fillIn(context, colors.surface2),
        colors.text1,
      ),
      NfCardBadgeTone.live => (colors.danger, colors.liveText),
      NfCardBadgeTone.outlined => (null, colors.text1),
    };
    return DecoratedBox(
      key: _surfaceKey,
      decoration: BoxDecoration(
        color: fill,
        border: tone == NfCardBadgeTone.outlined
            ? Border.all(
                color: colors.badgeLineArt,
                width: tokens.sizes.hairline,
              )
            : null,
        borderRadius: BorderRadius.all(Radius.circular(tokens.radii.badge)),
      ),
      child: Padding(
        padding: EdgeInsetsDirectional.symmetric(
          horizontal: tv ? tvPx(8) : _across,
          vertical: tv ? tvPx(3) : _down,
        ),
        child: NfFitLine(
          least: _least * own / math.max(own, scaler.scale(own)),
          child: NfLettersFeet(
            child: Text(
              caps
                  ? nfCaps(label, locale: Localizations.maybeLocaleOf(context))
                  : label,
              semanticsLabel: label,
              maxLines: 1,
              softWrap: false,
              overflow: TextOverflow.ellipsis,
              style: caption.copyWith(
                fontWeight: FontWeight.w700,
                color: content,
              ),
              strutStyle: lineStrut(caption),
            ),
          ),
        ),
      ),
    );
  }
}
