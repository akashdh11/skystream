import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../../adaptive/adaptive_types.dart' show DeviceClass;
import '../../artwork/artwork_kind.dart' show ArtworkKind;
import '../../artwork/artwork_placeholders.dart' show artworkFailedPlaceholder;
import '../../artwork/artwork_provider.dart' show hasArtworkUrl;
import '../../artwork/nf_artwork.dart' show NfArtwork;
import '../../input/input_modality.dart' show InputModality;
import '../../tokens/nf_motion.dart' show NfMotion;
import '../../tokens/nf_tinted_ground.dart' show NfTintedGround;
import '../../tokens/nf_tokens.dart' show NfContext, NfTokens;
import '../../tokens/nf_type.dart' show lineStrut, scaledLineHeight;
import '../../tokens/nf_units.dart' show tvPx;
import '../controls/nf_badge.dart' show NfBadge;
import '../icons/nf_icons.dart' show NfIcons;
import '../interaction/nf_focus_ring.dart' show NfFocusRing, NfRingPlacement;
import '../interaction/nf_interactive.dart'
    show NfInteractionKind, NfInteractionState, NfInteractive;
import '../text/nf_letters_feet.dart' show NfLettersFeet;
import '../text/nf_own_way.dart' show NfOwnWay;
import '../text/nf_whole_words.dart' show NfWholeWords;
import 'nf_card_more.dart' show NfCardMore;

/// The key of the poster's hover scale, which the probes read (`visualScale`).
const ValueKey<String> _scaleKey = ValueKey<String>('nf.scale');

/// The key of the card's ground, which the probes read (`surfaceColor`).
const ValueKey<String> _surfaceKey = ValueKey<String>('nf.surface');

/// The key of the poster, the box that the ring goes round.
const ValueKey<String> _artKey = ValueKey<String>('nf.art');

/// How far a pointer over the card grows its poster, as a poster card's.
const double _hover = 1.05;

/// How much of its size the poster grows by at each side then.
const double _growth = (_hover - 1) / 2;

/// How many lines the title has at most.
const int _titleLines = 3;

/// One place that has a title: a small poster at the start, and beside it the
/// [source]'s name as a badge, what the title is called there, and a chevron
/// that says the card leads on (board `Desktop-details`, DET-10). The board has
/// the name in capitals; it stands in its own letters, as they write themselves
/// and as a longer one has more room.
///
/// ```dart
/// NfSourceCard(
///   title: 'Low Orbit: Extended',
///   source: 'Nimbus',
///   posterUrl: hit.posterUrl,
///   onTap: open,
///   onOptions: showMenu,
///   moreLabel: l10n.moreOptions,
///   stopId: 'title-source.nimbus.0',
///   order: 0,
/// )
/// ```
///
/// ## Its size
///
/// [widthOf] by [heightOf]: 280 by 168, on a phone 248 by 168, on a TV 210 by
/// 126 dp. Its room is not the caller's to give: a row of these cards is as high
/// as [heightOf] says. The width stays at every text scale. **The height grows
/// with the person's text,** once a badge, three lines of title and the chevron
/// need more than the poster has: no line is ever cut in half. It is the same for
/// every card on the page, whatever they say.
///
/// The [source] has one line and the [title] three, and what is longer ends in an
/// ellipsis. In large text the title is set smaller where one of its words has no
/// room else.
///
/// ## Its states
///
/// They are a poster card's (`NfPosterCard`), and the poster shows them:
/// - **Focus** is the artwork ring round the poster, never round the card. On a
///   TV the title brightens with it.
/// - **A pointer over the card** grows the poster, not on a TV and not with
///   Reduce Motion.
/// - **A press** lays its ink on the whole card.
///
/// [onOptions] is asked by a long press, a right click, the Menu key or OK held,
/// with where the pointer was, or null for a key. With a [moreLabel] a device with
/// a pointer has a ⋯ for it on the poster (`NfCardMore`).
///
/// ## A screen reader
///
/// It hears one button, "Low Orbit: Extended, Nimbus", or [semanticLabel] in its
/// place.
///
/// Without a picture the poster has a film's sign, and with one that fails
/// `NfArtwork`'s own: never the [title], which stands beside it, and would be
/// broken in a box as narrow as this.
class NfSourceCard extends StatelessWidget {
  const NfSourceCard({
    super.key,
    required this.title,
    required this.source,
    required this.posterUrl,
    this.posterHeaders,
    this.onTap,
    this.onOptions,
    this.moreLabel,
    this.stopId,
    this.order,
    this.semanticLabel,
  }) : assert(
         moreLabel == null || onOptions != null,
         "a card's ⋯ opens its options, so a card with a moreLabel has "
         'onOptions',
       );

  /// What the title is called at this source.
  final String title;

  /// Who has it, as they write themselves.
  final String source;

  /// The poster's address, or null for none, and what it is asked with.
  final String? posterUrl;
  final Map<String, String>? posterHeaders;

  final VoidCallback? onTap;
  final void Function(Offset? at)? onOptions;

  /// The name of the ⋯, or null for none.
  final String? moreLabel;

  final String? stopId;

  /// The card's place in its row: its index.
  final int? order;

  /// What a screen reader calls the card in place of its title and source.
  final String? semanticLabel;

  /// How wide a card is.
  static double widthOf(BuildContext context) => switch (context.nf.device) {
    DeviceClass.phone => 248,
    DeviceClass.tablet || DeviceClass.desktop => 280,
    DeviceClass.tv => tvPx(420),
  };

  /// How high every card on the page of [context] is.
  static double heightOf(BuildContext context) {
    final tokens = context.nf;
    final title = scaledLineHeight(
      MediaQuery.textScalerOf(context),
      tokens.typography.label,
    );
    final words =
        NfBadge.heightOf(context) +
        tokens.sizes.captionGap +
        _titleLines * title +
        tokens.sizes.captionGap +
        _chevronOf(tokens);
    return 2 * _roomOf(tokens) + math.max(_posterOf(tokens).height, words);
  }

  static bool _isTv(NfTokens tokens) => tokens.device == DeviceClass.tv;

  /// The room between the card's edge and what is in it.
  static double _roomOf(NfTokens tokens) => _isTv(tokens) ? tvPx(18) : 12;

  static Size _posterOf(NfTokens tokens) =>
      _isTv(tokens) ? Size(tvPx(144), tvPx(216)) : const Size(96, 144);

  static double _chevronOf(NfTokens tokens) => _isTv(tokens) ? tvPx(32) : 20;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nf;
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(tokens.radii.group),
    );
    Widget card({required bool pointer}) => NfInteractive(
      kind: NfInteractionKind.artwork,
      onTap: onTap,
      onOptions: onOptions,
      stopId: stopId,
      order: order,
      semanticLabel: semanticLabel ?? '$title, $source',
      inkShape: shape,
      builder: (context, state) =>
          ExcludeSemantics(child: _face(context, state, pointer: pointer)),
    );
    final more = moreLabel, options = onOptions;
    final poster = _posterOf(tokens);
    final control =
        more == null || options == null || InputModality.televisionOf(context)
        ? card(pointer: false)
        : NfCardMore(
            label: more,
            onOptions: options,
            artWidth: poster.width,
            artInset: _roomOf(tokens),
            artGrowth: Offset(poster.width * _growth, poster.height * _growth),
            card: card,
          );
    return SizedBox(
      width: widthOf(context),
      height: heightOf(context),
      child: control,
    );
  }

  Widget _face(
    BuildContext context,
    NfInteractionState state, {
    required bool pointer,
  }) {
    final tokens = context.nf;
    final colors = tokens.colors, motion = tokens.motion;
    final reduced = NfMotion.reduced(context);
    final tv = state.television;
    final isOver = (state.hovered || pointer) && !tv && !reduced;
    final poster = _posterOf(tokens);
    final corners = BorderRadius.circular(tokens.radii.downloadPoster);
    return DecoratedBox(
      key: _surfaceKey,
      decoration: BoxDecoration(
        color: NfTintedGround.fillIn(context, colors.surface1),
        border: Border.all(
          color: colors.hairline,
          width: tokens.sizes.hairline,
        ),
        borderRadius: BorderRadius.circular(tokens.radii.group),
      ),
      child: Padding(
        padding: EdgeInsets.all(_roomOf(tokens)),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AnimatedScale(
              key: _scaleKey,
              scale: isOver ? _hover : 1,
              duration: reduced ? Duration.zero : motion.artHover,
              curve: motion.artHoverCurve,
              child: NfFocusRing(
                visible: state.artworkRing,
                shape: RoundedRectangleBorder(borderRadius: corners),
                placement: NfRingPlacement.artwork,
                child: ClipRRect(
                  key: _artKey,
                  borderRadius: corners,
                  child: hasArtworkUrl(posterUrl)
                      ? NfArtwork(
                          url: posterUrl,
                          kind: ArtworkKind.poster,
                          width: poster.width,
                          height: poster.height,
                          headers: posterHeaders,
                        )
                      : SizedBox.fromSize(
                          size: poster,
                          child: artworkFailedPlaceholder(
                            context,
                            box: poster,
                            icon: NfIcons.film,
                          ),
                        ),
                ),
              ),
            ),
            SizedBox(width: _roomOf(tokens)),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  NfBadge(label: source, caps: false),
                  SizedBox(height: tokens.sizes.captionGap),
                  Expanded(
                    child: tv
                        ? TweenAnimationBuilder<double>(
                            // No begin: a card that is built starts where its
                            // look is.
                            tween: Tween<double>(end: state.tvFocus ? 1 : 0),
                            duration: motion.tvScale,
                            curve: motion.standardCurve,
                            builder: (context, lit, _) => _title(
                              context,
                              tokens,
                              Color.lerp(colors.tvCaption, colors.text1, lit)!,
                            ),
                          )
                        : _title(context, tokens, colors.text1),
                  ),
                  SizedBox(height: tokens.sizes.captionGap),
                  Align(
                    alignment: AlignmentDirectional.centerEnd,
                    child: Icon(
                      NfIcons.chevronForward,
                      size: _chevronOf(tokens),
                      color: colors.text3,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _title(BuildContext context, NfTokens tokens, Color color) {
    final style = tokens.typography.label.copyWith(color: color);
    final way = NfOwnWay.ofName(context, title);
    return NfWholeWords(
      texts: [(title, style)],
      isName: true,
      builder: (scaler) => NfLettersFeet(
        child: Text(
          title,
          maxLines: _titleLines,
          overflow: TextOverflow.ellipsis,
          textDirection: way.textDirection,
          textAlign: way.textAlign,
          style: style,
          strutStyle: lineStrut(style),
          textScaler: scaler,
        ),
      ),
    );
  }
}
