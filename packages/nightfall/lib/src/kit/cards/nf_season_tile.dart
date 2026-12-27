import 'package:flutter/widgets.dart';

import '../../adaptive/adaptive_types.dart' show DeviceClass;
import '../../artwork/artwork_kind.dart' show ArtworkKind;
import '../../artwork/nf_artwork.dart' show NfArtwork;
import '../../tokens/nf_motion.dart' show NfMotion;
import '../../tokens/nf_tokens.dart' show NfContext, NfTokens;
import '../../tokens/nf_type.dart' show lineStrut, scaledLineHeight;
import '../../tokens/nf_units.dart' show tvPx;
import '../icons/nf_icons.dart' show NfIcons;
import '../interaction/nf_focus_ring.dart' show NfFocusRing, NfRingPlacement;
import '../interaction/nf_interactive.dart'
    show NfInteractionKind, NfInteractionState, NfInteractive;
import '../text/nf_letters_feet.dart' show NfLettersFeet;
import '../text/nf_own_way.dart' show NfOwnWay;
import 'nf_card.dart' show NfArtInkBorder;

/// The key of the poster's hover scale, which the probes read (`visualScale`).
const ValueKey<String> _scaleKey = ValueKey<String>('nf.scale');

/// The key of the poster, the box that the ring goes round.
const ValueKey<String> _artKey = ValueKey<String>('nf.art');

/// The key of the disc with the check.
const ValueKey<String> _checkKey = ValueKey<String>('nf.check');

/// How far a pointer over the tile grows its poster, as a poster card's.
const double _hover = 1.05;

/// How far the tile grows with the person's text at the most.
const double _mostGrown = 1.25;

/// How many lines the name has at most, and how many the count has: a large
/// text needs the second.
const int _nameLines = 2;
const int _countLines = 2;

/// One season of a series (CARD-09): its poster, and under it what it is called
/// and how many episodes it has. The one that is open has a white disc with a
/// check on its poster's top end corner.
///
/// ```dart
/// NfSeasonTile(
///   name: 'Season 2',
///   count: '12 Episodes',
///   posterUrl: season.posterUrl,
///   selected: true,
///   onTap: open,
///   stopId: 'title-season-2',
///   order: 1,
/// )
/// ```
///
/// ## Its size
///
/// [widthOf] by [heightOf], with a poster of 96 by 144, on a tablet and a
/// desktop 112 by 168. A row of these tiles is as high as [heightOf] says, which
/// is the same for every tile on the page, whatever they say: there is room for a
/// [name] of two lines. What is longer ends in an ellipsis.
///
/// The tile grows with the person's text, up to a quarter wider and higher, so
/// that a word as long as "Episodes" stays whole in large text. The [count]
/// then has a second line.
///
/// ## Its states
///
/// They are a poster card's (`NfPosterCard`): the artwork ring round the poster
/// for the focus, on a TV with a brighter name; the poster grown under a pointer,
/// not on a TV and not with Reduce Motion; and the ink of a press on the poster.
///
/// ## A screen reader
///
/// It hears one button, "Season 2, 12 Episodes", and whether it is selected.
///
/// Without a picture the poster is `NfArtwork`'s plain stand-in: the name stands
/// under it already.
class NfSeasonTile extends StatelessWidget {
  const NfSeasonTile({
    super.key,
    required this.name,
    this.count,
    required this.posterUrl,
    required this.selected,
    this.onTap,
    this.stopId,
    this.order,
  });

  /// What the season is called.
  final String name;

  /// How many episodes it has, in words, or null when nobody knows.
  final String? count;

  /// The poster's address, or null for none.
  final String? posterUrl;

  /// Whether it is the open one.
  final bool selected;

  final VoidCallback? onTap;

  final String? stopId;

  /// The tile's place in its row: its index.
  final int? order;

  /// How wide a tile is.
  static double widthOf(BuildContext context) => _posterOf(context).width;

  /// How high every tile on the page of [context] is.
  static double heightOf(BuildContext context) {
    final NfTokens(:sizes, :typography) = context.nf;
    final scaler = MediaQuery.textScalerOf(context);
    return _posterOf(context).height +
        sizes.captionGap +
        _nameLines * scaledLineHeight(scaler, typography.label) +
        (_isLarge(context) ? _countLines : 1) *
            scaledLineHeight(scaler, typography.caption);
  }

  static double _scaleOf(BuildContext context) {
    final size = context.nf.typography.label.fontSize!;
    return MediaQuery.textScalerOf(context).scale(size) / size;
  }

  static bool _isLarge(BuildContext context) => _scaleOf(context) > _mostGrown;

  static Size _posterOf(BuildContext context) =>
      switch (context.nf.device) {
        DeviceClass.phone => const Size(96, 144),
        DeviceClass.tablet || DeviceClass.desktop => const Size(112, 168),
        DeviceClass.tv => Size(tvPx(192), tvPx(288)),
      } *
      _scaleOf(context).clamp(1, _mostGrown);

  @override
  Widget build(BuildContext context) {
    final poster = _posterOf(context);
    return SizedBox(
      width: poster.width,
      height: heightOf(context),
      child: NfInteractive(
        kind: NfInteractionKind.artwork,
        onTap: onTap,
        stopId: stopId,
        order: order,
        selected: selected,
        semanticLabel: [name, ?count].join(', '),
        inkShape: NfArtInkBorder(
          artHeight: poster.height,
          radius: context.nf.radii.card,
        ),
        builder: (context, state) =>
            ExcludeSemantics(child: _face(context, state, poster)),
      ),
    );
  }

  Widget _face(BuildContext context, NfInteractionState state, Size poster) {
    final tokens = context.nf;
    final NfTokens(:colors, :motion, :sizes, :typography) = tokens;
    final reduced = NfMotion.reduced(context);
    final tv = state.television;
    final corners = BorderRadius.circular(tokens.radii.card);
    final count = this.count;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AnimatedScale(
          key: _scaleKey,
          scale: state.hovered && !tv && !reduced ? _hover : 1,
          duration: reduced ? Duration.zero : motion.artHover,
          curve: motion.artHoverCurve,
          child: NfFocusRing(
            visible: state.artworkRing,
            shape: RoundedRectangleBorder(borderRadius: corners),
            placement: NfRingPlacement.artwork,
            child: ClipRRect(
              key: _artKey,
              borderRadius: corners,
              child: Stack(
                alignment: AlignmentDirectional.topEnd,
                children: [
                  NfArtwork(
                    url: posterUrl,
                    kind: ArtworkKind.poster,
                    width: poster.width,
                    height: poster.height,
                  ),
                  if (selected) _check(tokens, isTv: tv),
                ],
              ),
            ),
          ),
        ),
        SizedBox(height: sizes.captionGap),
        if (tv)
          TweenAnimationBuilder<double>(
            // No begin: a tile that is built starts where its look is.
            tween: Tween<double>(end: state.tvFocus ? 1 : 0),
            duration: motion.tvScale,
            curve: motion.standardCurve,
            builder: (context, lit, _) => _line(
              context,
              name,
              typography.label,
              Color.lerp(colors.tvCaption, colors.text1, lit)!,
              _nameLines,
              isName: true,
            ),
          )
        else
          _line(
            context,
            name,
            typography.label,
            colors.text1,
            _nameLines,
            isName: true,
          ),
        if (count != null)
          _line(
            context,
            count,
            typography.caption,
            colors.text2,
            _isLarge(context) ? _countLines : 1,
          ),
      ],
    );
  }

  /// White, whatever the poster under it is.
  Widget _check(NfTokens tokens, {required bool isTv}) => Padding(
    padding: EdgeInsets.all(isTv ? tvPx(12) : 8),
    child: DecoratedBox(
      key: _checkKey,
      decoration: BoxDecoration(
        color: tokens.colors.text1,
        shape: BoxShape.circle,
      ),
      child: SizedBox.square(
        dimension: isTv ? tvPx(36) : 22,
        child: Icon(
          NfIcons.check,
          size: isTv ? tvPx(22) : 14,
          color: tokens.colors.onWhite1,
        ),
      ),
    ),
  );

  Widget _line(
    BuildContext context,
    String text,
    TextStyle type,
    Color color,
    int lines, {
    bool isName = false,
  }) {
    final style = type.copyWith(color: color);
    final way = isName
        ? NfOwnWay.ofName(context, text)
        : NfOwnWay.of(context, text);
    return NfLettersFeet(
      child: Text(
        text,
        maxLines: lines,
        overflow: TextOverflow.ellipsis,
        textDirection: way.textDirection,
        textAlign: way.textAlign,
        style: style,
        strutStyle: lineStrut(style),
      ),
    );
  }
}
