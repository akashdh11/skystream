import 'dart:ui' show Canvas, Color, Offset, Path, RRect, Radius, Rect, Size;

import 'package:flutter/foundation.dart' show ValueGetter, VoidCallback;
import 'package:flutter/painting.dart'
    show
        AlignmentDirectional,
        BorderRadius,
        EdgeInsets,
        EdgeInsetsDirectional,
        EdgeInsetsGeometry,
        RoundedRectangleBorder,
        ShapeBorder,
        TextDirection,
        TextOverflow,
        TextScaler,
        TextStyle;
import 'package:flutter/rendering.dart'
    show
        BoxConstraints,
        PipelineOwner,
        RenderConstrainedBox,
        RenderObjectVisitor,
        RenderTransform;
import 'package:flutter/widgets.dart'
    show
        Align,
        AnimatedScale,
        BuildContext,
        Clip,
        ClipRRect,
        ColoredBox,
        Column,
        ConstrainedBox,
        CrossAxisAlignment,
        ExcludeSemantics,
        Flexible,
        FractionallySizedBox,
        MainAxisSize,
        Matrix4,
        MediaQuery,
        Padding,
        PositionedDirectional,
        Row,
        SingleChildRenderObjectWidget,
        SizedBox,
        Stack,
        StackFit,
        StatelessWidget,
        Text,
        Tween,
        TweenAnimationBuilder,
        ValueKey,
        Widget;

import '../../adaptive/adaptive_types.dart' show DeviceClass;
import '../../input/input_modality.dart' show InputModality;
import '../../tokens/nf_motion.dart' show NfMotion;
import '../../tokens/nf_over_art.dart' show NfOverArt;
import '../../tokens/nf_sizes.dart' show NfSizes;
import '../../tokens/nf_tokens.dart' show NfContext, NfTokens;
import '../../tokens/nf_type.dart' show lineStrut, scaledLineHeight;
import '../../tokens/nf_units.dart' show tvPx;
import '../controls/nf_art_ground.dart' show NfArtGround;
import '../feedback/nf_progress_bar.dart' show NfProgressBar;
import '../interaction/nf_focus_ring.dart' show NfFocusRing, NfRingPlacement;
import '../interaction/nf_interactive.dart'
    show NfInteractionKind, NfInteractionState, NfInteractive;
import '../text/nf_fit_line.dart' show NfFitLine;
import '../text/nf_letters_feet.dart' show NfLettersFeet;
import '../text/nf_own_way.dart' show NfOwnWay;
import 'nf_caption_lines.dart' show NfCaptionLines, nfCardTitleLines;
import 'nf_card_badge.dart' show NfCardBadge;
import 'nf_card_more.dart' show NfCardMore, kMoreBesideGap;

/// The key of a card's art: the box of the board's art size that holds the
/// artwork, which tests find the art by (`nf.art`).
const ValueKey<String> _artKey = ValueKey<String>('nf.art');

/// The key of the art's hover scale, which the probes read (`visualScale`).
const ValueKey<String> _scaleKey = ValueKey<String>('nf.scale');

/// The key of the progress bar's track.
const ValueKey<String> _barKey = ValueKey<String>('nf.bar');

/// The key of the progress bar's fill, the part of the track that is watched.
const ValueKey<String> _barFillKey = ValueKey<String>('nf.barFill');

/// The key of the row of badges on the art.
const ValueKey<String> _badgesKey = ValueKey<String>('nf.badges');

/// The gap between two badges on the art: 4 dp, and on a TV the board's 6 px,
/// 3 dp (Ruling 3C-17).
const double _badgeGap = 4;

/// How far a pointer over a poster grows its art: ×1.05 (Kit-Cards-1
/// `hover.art`, IX-23).
const double _posterHover = 1.05;

/// How far a pointer over a 16:9 card grows its art: ×1.03 (Kit-Cards-1
/// `hover.art`).
const double _wideHover = 1.03;

/// The size of a [NfWideCard]: which of the board's 16:9 cards it is.
enum NfWideCardSize {
  /// The landscape card of a row whose items are 16:9 (CARD-02): 200 × 113 on
  /// a phone, 240 × 135 on a tablet, 300 × 169 on a desktop, and 192 × 108 dp
  /// on a TV (`NfSizes.wide`).
  landscape,

  /// The Continue watching card (CARD-03): 232 × 130 on a phone, 264 × 148 on
  /// a tablet, 304 × 171 on a desktop, and 200 × 112.5 dp on a TV
  /// (`NfSizes.continueCard`).
  continueWatching,
}

/// A poster card (CARD-01): 2:3 art of a fixed size, its title below, and a
/// subtitle under that if there is one. The art is 112 × 168 on a phone,
/// 140 × 210 on a tablet, 176 × 264 on a desktop, and 112 × 168 dp on a TV
/// (`NfSizes.poster`), or [width] wide where it is given, as a grid's cell sets
/// it (R3-50). A pointer over it grows its art ×1.05.
///
/// See [NfWideCard] for the 16:9 cards; the two are drawn and behave alike, as
/// the rest of this says.
///
/// ## Look
///
/// The card is a column: the art, `NfSizes.captionGap` (8, and 6 dp on a TV),
/// the [title] in the type ramp's `label` at 600 on two lines at most, and one on
/// a TV ([titleLinesOf]), and right under it the [subtitle] in `caption` on one
/// line. What is too long ends in an ellipsis; in large text the subtitle is
/// drawn smaller first, down to its size at 100 % (`NfFitLine`). The card is as
/// wide as its art, and the captions never reach past it.
///
/// - **Off a TV** the title is text-1 and the subtitle text-2.
/// - **On a TV** the title rests at `#CCCCCC` (`NfColors.tvCaption`) and the
///   subtitle at text-3, and while the card shows the TV look they brighten to
///   text-1 and text-2 over `NfMotion.tvScale`, 150 ms (IX-14; Kit-Cards-1
///   draws both lines brightening). The colours change once each time the
///   look comes or goes, and are still otherwise.
///
/// The second line is its row's to give: a card under an `NfCaptionLines` of
/// 1, as a one-line rail puts its cards, draws its title alone, with no
/// subtitle and no hover line (Ruling 3C-34).
///
/// The art is the [artwork], clipped to `NfRadii.card` (12, and 9 dp on a TV)
/// with an anti-aliased `ClipRRect`. 1F's `NfArtwork` goes there, and draws its
/// own placeholder and fallbacks (CARD-15). A [progress] lays the card bar on
/// the art, along its lower edge from side to side, where the art's corners cut
/// it: `NfSizes.cardBar` high (4 dp), a grey track (`barTrackArt`) with the
/// accent filling the part that is watched, which is never less than the corner
/// hides.
///
/// The [badges] lie in a row at the art's top start, `cardBarInset` in from its
/// top and its start, 4 dp apart (3 dp on a TV), and in right-to-left at its
/// top right (Ruling 3C-17). They are on the art, in its clip and its growth,
/// as the bar is, and like the art they say nothing to a screen reader: a
/// screen that wants them heard says so in [semanticLabel].
///
/// ## States
///
/// The card is one [NfInteractive] of the artwork kind over the whole of it,
/// art and captions, so a tap, a long press or a right click anywhere on it is
/// the card's. What it draws for each state is on the art alone, and the
/// captions never move:
///
/// - **Focus** is a ring round the art and never round the captions, and the
///   art never grows for it. The ring is the artwork ring of `NfFocusRing`, a
///   2 dp black band and a 3 dp white one, which shows on keyboard focus off a
///   TV and with the TV look on a TV (`NfInteractionState.artworkRing`). The
///   ring is in the tree on every device whether it shows or not, so focus
///   never moves the art in the tree, which would build the artwork anew and
///   replay its first fade (1C Ruling 51). Nothing clips it: a rail leaves it
///   room.
/// - **A pointer over the card** grows the art about its centre, ×1.05 for a
///   poster and ×1.03 for a 16:9 card, over `NfMotion.artHover` (200 ms) on
///   `artHoverCurve` (IX-23). Only the art grows, so the card's own box, which
///   takes the pointer, stays the same. Never on a TV, where an air mouse over
///   the card gives it the TV look instead (IX-14), and never under Reduce
///   Motion. The ring and the growth are all that focus and a pointer show:
///   no layer veils the art for them (1C Rulings 83, 85). Off a TV a
///   [hoverLine] takes the subtitle's line meanwhile, in the subtitle's style
///   (SRCH-28), and under Reduce Motion too, since it moves nothing. A card
///   with a hover line and no subtitle keeps that line empty at rest, so a
///   pointer changes no size. The hover line is for the eye: a screen reader
///   hears the subtitle in its place, so the card's name never follows the
///   pointer.
/// - **A press** lays `NfInteractive`'s 10 % layer and its ripple on the art
///   (IX-07). The ink lies above the art (1C Ruling 58) and fills
///   [NfArtInkBorder], the art's rounded box, as the art is drawn at that
///   moment, grown or not, so it never reaches the captions. Off a TV the ink
///   reaches past the card's box by the art's growth (`inkOutset`: a start and
///   an end of w·(s−1)/2 and a top of h·(s−1)/2), so a mouse press covers the
///   grown art to its edges (1C Ruling 84). A press past the box still misses
///   the card, and the focus engine measures the card's box grown by that
///   outset, 4.4 dp at each side and 6.6 dp above on a desktop poster.
///
/// Nothing animates at rest.
///
/// ## Options, focus stops and semantics
///
/// [onOptions] is called for a long press, a right click, the Menu key,
/// Shift+F10 or OK held, with where the pointer was in global coordinates, or
/// null for a key or a screen reader (IX-20). [stopId] registers the card as a
/// D-pad stop at [order]: a rail that builds its cards lazily passes each one's
/// index, and a screen makes the ids unique by prefixing them with the rail's.
///
/// A screen reader hears one button named by the title and the subtitle, as
/// `title\nsubtitle`, or by [semanticLabel] in their place when it is given;
/// the artwork is kept out of semantics, and the hover line says nothing.
///
/// A card without a ⋯ is its control, so a finder on the card finds its
/// button's node, as 1C Ruling 87 has it of every control. A card with a ⋯,
/// on every device but a TV, is the ⋯'s wrapper round its control, and a
/// finder on the card finds the wrapper, which has no node of its own, so
/// `getSemantics` answers with its parent's. Find such a card's button through
/// its [NfInteractive], taking `.first`: a ⋯ that shows is a second one.
///
/// ## The ⋯
///
/// [moreLabel] gives the card a ⋯ for its options on a device with a pointer
/// (`FormFactor.hasPointer`) that is not a TV (LIB-23, HOME-15; Ruling 3C-17):
/// an `NfIconButton` of `NfIcons.more`, floating and small, named [moreLabel],
/// its disc at the art's top end, 6 dp in from its top and its end, as the art
/// stands under the pointer.
///
/// - It shows while a pointer is over the card, on the ⋯ itself included, and
///   while the card has keyboard focus. A press that begins on it keeps it
///   until the press ends, though the press hides the focus that showed it:
///   a finger's tap on a ⋯ that keys showed lands on the ⋯.
/// - It stays still, a target that does not move, while the art grows out to it
///   on a pointer's hover, and paints above the art, which never covers it. It
///   never grows. By keyboard focus, and under Reduce Motion, where the art
///   doesn't grow, it is as far in from the art at rest.
/// - It is never a focus stop, nor in the Tab order: keys reach the same
///   options by Shift+F10 and the Menu key.
/// - A click calls [onOptions] with the bottom-start corner of its disc, in
///   global coordinates, so a menu opens under it, and the card's tap is not
///   called. A right click on it calls [onOptions] with where the pointer is,
///   as a right click anywhere on the card does (IX-20). A screen reader hears
///   it as a button of its own, while it shows.
///
/// ### Beside the title
///
/// With [moreBesideTitle] the ⋯ stands at the end of the title's line, and none
/// on the art (plan 3I, decision 19): for a row whose menu holds what a person
/// finds nowhere else, as "Remove from history". It is a quiet glyph, its end
/// on the art's end.
///
/// - **On a phone and a tablet it always shows,** since a finger has no hover
///   to find it by. On a desktop it comes as the one on the art does, and a TV
///   has none.
/// - **The title ends 4 dp before the glyph** wherever the card can have one,
///   so it doesn't move as the ⋯ comes. The second line keeps the art's width.
/// - **Its target is 48 dp each way,** inside the card's box and its end on the
///   art's: over the title's end and the second line's, the glyph in the middle
///   of its height. Where the captions are lower than that, as at 100 % on a
///   phone, it starts on the art's last few dp.
/// - **It opens the options** at the bottom-start corner of its disc, as the
///   other does, and a long press or a right click on it where the pointer is.
///   A screen reader hears it after the card, by its name and the title.
///
/// The ⋯ lies outside the card's [NfInteractive], whose ink well takes every
/// pointer in its box, in a small wrapper of its own, which follows the pointer
/// and the focus that shows, and tells the art when the pointer is on the ⋯. So
/// the card's own build depends on nothing that focus changes (c19). The
/// wrapper is there for every card with a ⋯ on every device but a TV, and it,
/// not the card, asks whether the device has a pointer: a pointer that comes
/// or goes, a stylus's first touch among them, builds no card anew and
/// swallows no tap, and a window that changes size rebuilds neither the card
/// nor its control (Ruling 3C-46). A card that gains or loses its ⋯ is built
/// anew.
class NfPosterCard extends _NfCard {
  /// A poster card for [artwork] titled [title], its art [width] wide when it
  /// is given.
  const NfPosterCard({
    super.key,
    required super.artwork,
    required super.title,
    super.subtitle,
    super.progress,
    super.onTap,
    super.onOptions,
    super.stopId,
    super.order,
    super.autofocus,
    super.semanticLabel,
    super.badges,
    super.moreLabel,
    super.moreBesideTitle,
    super.hoverLine,
    this.width,
    this.wide = false,
  }) : assert(width == null || width > 0, 'a poster card has some width');

  /// How wide the art is, in place of `NfSizes.poster`'s width, or null for
  /// that: a grid gives each card its cell's width (R3-50). The art keeps 2:3,
  /// [width] wide and 1.5 times that high, and the captions are as wide as it.
  final double? width;

  /// Whether the card is drawn as an [NfWideCard] is, its art 16:9 at that
  /// card's size: false for a poster.
  ///
  /// It is for a row that learns the shape of its pictures while it shows
  /// (`NfRail.art`; plan 3I, decision 24). Its cards are then the same widgets
  /// in both shapes, so each keeps its control as the row changes, and with it
  /// the focus, also the one that a menu or a page over the row gives back as
  /// it closes. A card put in another's place would have a control of its own,
  /// and the focus would go to what had it before.
  final bool wide;

  @override
  Size _artSize(NfSizes sizes) => switch (width) {
    null => wide ? sizes.wide : sizes.poster,
    final width => Size(width, wide ? width * 9 / 16 : width * 1.5),
  };

  @override
  double get _hoverScale => wide ? _wideHover : _posterHover;

  /// How many lines a card's title may take on the page of [context], a poster's
  /// and a wide card's: 2, and 1 on a TV. A page that lays out the place of cards
  /// still to come counts them.
  static int titleLinesOf(BuildContext context) => nfCardTitleLines(context.nf);
}

/// A 16:9 card: the landscape card of a row whose items are wide (CARD-02), or
/// the Continue watching card (CARD-03), as [size] says.
///
/// It is drawn and behaves as [NfPosterCard] is, at its own art size, and a
/// pointer over it grows its art ×1.03 (Kit-Cards-1 `hover.art`). Its badges
/// and its ⋯ are its own, as a poster's are ([badges], [moreLabel]); what
/// else the Continue watching board draws round the card, its time say,
/// belongs to the screen that shows it.
class NfWideCard extends _NfCard {
  /// A 16:9 card for [artwork] titled [title], of [size], or with its art
  /// [width] wide when that is given.
  const NfWideCard({
    super.key,
    required super.artwork,
    required super.title,
    super.subtitle,
    super.progress,
    super.onTap,
    super.onOptions,
    super.stopId,
    super.order,
    super.autofocus,
    super.semanticLabel,
    super.badges,
    super.moreLabel,
    super.moreBesideTitle,
    super.hoverLine,
    this.size = NfWideCardSize.landscape,
    this.width,
  }) : assert(width == null || width > 0, 'a wide card has some width');

  /// Which of the board's 16:9 cards this is, which decides the art's size.
  final NfWideCardSize size;

  /// How wide the art is, in place of [size]'s width, or null for that: a grid
  /// gives each card its cell's width (plan 3S, Task 3S-9). The art is then
  /// 16:9 to the pixel, and the captions are as wide as it.
  final double? width;

  @override
  Size _artSize(NfSizes sizes) {
    final width = this.width;
    if (width != null) return Size(width, width * 9 / 16);
    return switch (size) {
      NfWideCardSize.landscape => sizes.wide,
      NfWideCardSize.continueWatching => sizes.continueCard,
    };
  }

  @override
  double get _hoverScale => _wideHover;
}

/// What [NfPosterCard] and [NfWideCard] share: everything but the art's size
/// and how far a pointer grows it.
abstract class _NfCard extends StatelessWidget {
  const _NfCard({
    super.key,
    required this.artwork,
    required this.title,
    this.subtitle,
    this.progress,
    this.onTap,
    this.onOptions,
    this.stopId,
    this.order,
    this.autofocus = false,
    this.semanticLabel,
    this.badges = const [],
    this.moreLabel,
    this.moreBesideTitle = false,
    this.hoverLine,
  }) : assert(
         moreLabel == null || onOptions != null,
         "a card's ⋯ opens its options, so a card with a moreLabel has "
         'onOptions',
       ),
       assert(
         !moreBesideTitle || moreLabel != null,
         'a ⋯ beside the title has a name, so its card has a moreLabel',
       );

  /// What the art shows. It fills the art's box, and is clipped to its
  /// corners. 1F's `NfArtwork` goes here.
  ///
  /// It takes no pointer and is not read by a screen reader: the card's ink
  /// lies above it, and the card's name is its captions.
  final Widget artwork;

  /// The title, on two lines at most under the art, and one on a TV. It is a
  /// parameter because the kit holds no strings.
  final String title;

  /// The line under the title, if there is one: a year, a kind and a source,
  /// an episode.
  final String? subtitle;

  /// How much has been watched, from 0 to 1, which the card bar on the art
  /// shows, or null for no bar. A value past either end is held at it.
  final double? progress;

  /// Called when the card is tapped, clicked or activated by a key.
  final VoidCallback? onTap;

  /// Called when options are asked for, with where the pointer was in global
  /// coordinates, or null for a key or a screen reader (IX-20).
  final void Function(Offset? at)? onOptions;

  /// The id of the card's `FocusStop`, or null for none.
  final String? stopId;

  /// The card's place among the stops of its group, for a row that builds its
  /// cards lazily: its index.
  final int? order;

  /// Whether the card takes focus when it first builds.
  final bool autofocus;

  /// What a screen reader calls the card, in place of its title and subtitle,
  /// or null for those: a screen says what the art shows, "Glass Harbor, 34 %
  /// watched", from its own strings. The captions are then for the eye alone,
  /// so the name is read once (1C Ruling 152).
  final String? semanticLabel;

  /// The badges on the art, in a row at its top start, or none (Ruling 3C-17):
  /// a quality, a newness, LIVE.
  final List<NfCardBadge> badges;

  /// The name of the ⋯ that a device with a pointer shows for the card's
  /// options ("More options"): its tooltip, and what a screen reader calls it.
  /// Null for no ⋯. A card with one has [onOptions], which its click calls. It
  /// is a parameter because the kit holds no strings.
  final String? moreLabel;

  /// Whether the ⋯ stands beside the title, always there on a phone and a
  /// tablet, and not on the art (see "Beside the title").
  final bool moreBesideTitle;

  /// The line that takes the subtitle's place while a pointer is over the
  /// card, off a TV (SRCH-28): "Series · 2025 · ★ 7.4". Null for none.
  final String? hoverLine;

  /// The art's size on the device whose sizes are [sizes].
  Size _artSize(NfSizes sizes);

  /// How far a pointer over the card grows its art.
  double get _hoverScale;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nf;
    final art = _artSize(tokens.sizes);
    final radius = tokens.radii.card;
    // A TV never grows the art, so its ink keeps the card's box and the art's
    // own size, and needs nothing to follow. The card's one sign of a TV is the
    // input's, as a button's is: the one its face, its ring and its glow read
    // too (1C Rulings 158 and 163). It depends on that alone, so focus that
    // starts or stops showing rebuilds the card's `NfInteractive` and not this
    // build (c19, Ruling 3C-13).
    final tv = InputModality.televisionOf(context);
    // How many caption lines the card's row gives it, and 2 with no row
    // (Ruling 3C-34).
    final lines = NfCaptionLines.of(context);
    final probe = tv ? null : _ArtProbe();
    // Off a TV the ink reaches as far past the card's box as the art grows
    // under a pointer: half the growth at each side and above, and none below,
    // where the art grows into the gap over its captions (1C Ruling 84).
    final grow = (_hoverScale - 1) / 2;
    final outset = tv
        ? null
        : EdgeInsetsDirectional.only(
            start: art.width * grow,
            top: art.height * grow,
            end: art.width * grow,
          );
    // The card's control. [pointer] is the ⋯'s wrapper's word that a pointer
    // is over the card, on the ⋯ included, whose box the control's own does not
    // see.
    Widget card({required bool pointer}) => NfInteractive(
      kind: NfInteractionKind.artwork,
      onTap: onTap,
      onOptions: onOptions,
      stopId: stopId,
      order: order,
      autofocus: autofocus,
      semanticLabel: semanticLabel,
      // The card scales its art alone, so `hoverScale` stays 1.0 (1C Ruling
      // 24), and it rings its art itself, so `shape`, which places the ring of
      // other kinds, is not given. The ink fills the art.
      inkOutset: outset,
      inkShape: NfArtInkBorder(
        artHeight: art.height,
        artWidth: art.width,
        radius: radius,
        artScale: probe?.grown,
        outset: outset ?? EdgeInsetsDirectional.zero,
      ),
      builder: (context, state) => _face(
        context,
        state,
        art,
        radius,
        probe,
        lines: lines,
        pointer: pointer,
      ),
    );
    // A card with a ⋯ is the ⋯'s wrapper round its control on every device but
    // a TV, which has no ⋯. The wrapper asks whether there is a pointer, and
    // the card does not, so the card keeps the shape of its tree when one comes
    // or goes (Ruling 3C-46).
    final more = moreLabel;
    final options = onOptions;
    if (more == null || options == null || tv) return card(pointer: false);
    return NfCardMore(
      label: more,
      onOptions: options,
      artWidth: art.width,
      artGrowth: Offset(art.width * grow, art.height * grow),
      beside: moreBesideTitle
          ? (title: title, lines: lines, artHeight: art.height)
          : null,
      card: card,
    );
  }

  /// The card in [state]: the art, then the captions, [lines] of them at most.
  /// [pointer] says that a pointer is over the card where its control may not
  /// see it, on its ⋯.
  Widget _face(
    BuildContext context,
    NfInteractionState state,
    Size art,
    double radius,
    _ArtProbe? probe, {
    required int lines,
    required bool pointer,
  }) {
    final tokens = context.nf;
    final motion = tokens.motion;
    final reduced = NfMotion.reduced(context);
    final tv = state.television;
    // A pointer over the card, off a TV.
    final over = (state.hovered || pointer) && !tv;
    final grown = over && !reduced ? _hoverScale : 1.0;
    final corners = BorderRadius.all(Radius.circular(radius));
    final progress = this.progress;
    final drawn = AnimatedScale(
      key: _scaleKey,
      scale: grown,
      duration: reduced ? Duration.zero : motion.artHover,
      curve: motion.artHoverCurve,
      child: NfFocusRing(
        visible: state.artworkRing,
        shape: RoundedRectangleBorder(borderRadius: corners),
        placement: NfRingPlacement.artwork,
        child: ClipRRect(
          borderRadius: corners,
          clipBehavior: Clip.antiAlias,
          child: _ArtSlot(
            artSize: art,
            probe: probe,
            // Always a stack, with the artwork first, so a bar or badges that
            // come or go never move the artwork in the tree.
            child: Stack(
              fit: StackFit.expand,
              children: [
                artwork,
                if (progress != null)
                  _bar(tokens, progress, width: art.width, corner: radius),
                if (badges.isNotEmpty) _badgeRow(tokens),
              ],
            ),
          ),
        ),
      ),
    );
    final colors = tokens.colors;
    final scaler = MediaQuery.textScalerOf(context);
    final second = _secondLine(lines: lines, over: over, tv: tv);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: tokens.sizes.captionGap,
      children: [
        drawn,
        // As wide as the art, whatever the card is given: in a slot wider
        // than the art the captions still end where the art does, at the
        // start of the slot with it.
        SizedBox(
          width: art.width,
          // A card with a name of its own is read by it, and the captions
          // would say a second one. The box is there either way.
          child: ExcludeSemantics(
            excluding: semanticLabel != null,
            child: !tv
                ? _captions(
                    context,
                    tokens,
                    scaler,
                    colors.text1,
                    colors.text2,
                    second,
                  )
                : TweenAnimationBuilder<double>(
                    // No begin: the captions start where they are, so a card
                    // that is built only fades when its look changes.
                    tween: Tween<double>(end: state.tvFocus ? 1 : 0),
                    duration: motion.tvScale,
                    curve: motion.standardCurve,
                    builder: (context, lit, _) => _captions(
                      context,
                      tokens,
                      scaler,
                      Color.lerp(colors.tvCaption, colors.text1, lit)!,
                      Color.lerp(colors.text3, colors.text2, lit)!,
                      second,
                    ),
                  ),
          ),
        ),
      ],
    );
  }

  /// The line under the title, as it is drawn and as a screen reader hears it,
  /// or null for no line: none where the row gives the card one of its [lines]
  /// (Ruling 3C-34); the hover line while [over], a pointer over the card off a
  /// TV (SRCH-28), heard as the subtitle, so the card's name never follows the
  /// pointer; else the subtitle, or, off a TV, an empty line that keeps the
  /// room of the hover line, so that a pointer changes no size, and of the
  /// target of a ⋯ beside the title, so that it lies off the art.
  ({String drawn, String heard})? _secondLine({
    required int lines,
    required bool over,
    required bool tv,
  }) {
    if (lines == 1) return null;
    final subtitle = this.subtitle;
    final hoverLine = this.hoverLine;
    if (over && hoverLine != null) {
      return (drawn: hoverLine, heard: subtitle ?? '');
    }
    if (subtitle != null) return (drawn: subtitle, heard: subtitle);
    if (tv || (hoverLine == null && !moreBesideTitle)) return null;
    return (drawn: '', heard: '');
  }

  /// The title in [titleColor], and under it [second], if there is a second
  /// line, in [subtitleColor], each line at the text scale [scaler].
  Widget _captions(
    BuildContext context,
    NfTokens tokens,
    TextScaler scaler,
    Color titleColor,
    Color subtitleColor,
    ({String drawn, String heard})? second,
  ) {
    final type = tokens.typography;
    Widget title = _line(
      context,
      scaler,
      this.title,
      type.label.copyWith(color: titleColor),
      lines: nfCardTitleLines(tokens),
      isName: true,
    );
    if (moreBesideTitle && tokens.device != DeviceClass.tv) {
      title = Padding(
        padding: EdgeInsetsDirectional.only(
          end: tokens.sizes.iconGlyphS + kMoreBesideGap,
        ),
        child: title,
      );
    }
    if (second == null) return title;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        title,
        _line(
          context,
          scaler,
          second.drawn,
          type.caption.copyWith(color: subtitleColor),
          heard: second.heard,
          fits: true,
        ),
      ],
    );
  }

  /// The [badges] in a row at the art's top start, `cardBarInset` in from its
  /// top and its start, 4 dp apart (3 dp on a TV) (Ruling 3C-17). Where
  /// they need more than the art is wide, as "Watched" does in Russian on a small
  /// phone, the first one gives way. A neutral one stands on a see-through black.
  Widget _badgeRow(NfTokens tokens) {
    final inset = tokens.sizes.cardBarInset;
    // A size, so the device's, as the inset is.
    final gap = tokens.device == DeviceClass.tv ? tvPx(6) : _badgeGap;
    return PositionedDirectional(
      top: inset,
      start: inset,
      end: gap,
      child: Align(
        alignment: AlignmentDirectional.topStart,
        child: NfArtGround(
          key: _badgesKey,
          color: NfOverArt.ground,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: gap,
            children: [
              Flexible(child: badges.first),
              ...badges.skip(1),
            ],
          ),
        ),
      ),
    );
  }

  /// One line of caption, or as many as it takes up to [lines], ended with an
  /// ellipsis where it is too long.
  ///
  /// [heard], when it is given and differs, is what a screen reader hears in
  /// [text]'s place. A line that [fits] is drawn smaller in large text before it
  /// is cut (`NfFitLine`), as the line under the title is: "Series · 2016" would
  /// lose its year. The titles of a row keep one size. A name that goes the other
  /// way than the page is cut at its own end ([NfOwnWay]), the title, which
  /// [isName], without marks too.
  ///
  /// The line sits in a box as high as a row's extent counts it at the text
  /// scale [scaler], in whole dp (`scaledLineHeight`; plan 3E, Ruling 3E-34).
  /// The text engine sets some lines a dp off what their style says, an
  /// empty one taller at 120 % on a tablet, so a card never overflows the
  /// row it was measured for, and a line taller than its box counts no more
  /// than that.
  static Widget _line(
    BuildContext context,
    TextScaler scaler,
    String text,
    TextStyle style, {
    String? heard,
    int lines = 1,
    bool fits = false,
    bool isName = false,
  }) {
    final height = scaledLineHeight(scaler, style);
    final own = style.fontSize!, set = scaler.scale(own);
    final way = isName
        ? NfOwnWay.ofName(context, text)
        : NfOwnWay.of(context, text);
    final words = NfLettersFeet(
      child: Text(
        text,
        semanticsLabel: heard == null || heard == text ? null : heard,
        maxLines: lines,
        softWrap: lines > 1,
        overflow: TextOverflow.ellipsis,
        textDirection: way.textDirection,
        textAlign: way.textAlign,
        style: style,
        // A line of Kannada or Arabic is higher than its box without it, and
        // loses its foot.
        strutStyle: lineStrut(style),
      ),
    );
    return ConstrainedBox(
      constraints: BoxConstraints(minHeight: height, maxHeight: lines * height),
      child: fits && set > own
          ? NfFitLine(least: own / set, child: words)
          : words,
    );
  }

  /// The card bar for [progress], along the lower edge of the art, which is
  /// [width] wide and whose [corner] cuts it.
  static Widget _bar(
    NfTokens tokens,
    double progress, {
    required double width,
    required double corner,
  }) {
    final colors = tokens.colors;
    return PositionedDirectional(
      start: 0,
      end: 0,
      bottom: 0,
      height: tokens.sizes.cardBar,
      child: ColoredBox(
        key: _barKey,
        color: colors.barTrackArt,
        child: FractionallySizedBox(
          alignment: AlignmentDirectional.centerStart,
          widthFactor: NfProgressBar.shareOnArt(progress, width, least: corner),
          child: ColoredBox(key: _barFillKey, color: colors.accent),
        ),
      ),
    );
  }
}

/// The shape a card's ink fills: the card's art, and never its captions
/// (IX-07).
///
/// A card's `NfInteractive` covers the whole card, so that a tap anywhere on it
/// is the card's, and its ink well lies over the card's box. Given this shape,
/// the ink well's state layer and ripple fill the art alone: a rounded box
/// [artHeight] high at the top of the ink well's box, with corners of [radius],
/// [artWidth] wide at its start edge (the left in left-to-right, the right in
/// right-to-left), or as wide as the box when that is null.
///
/// [artScale], when it is given, says how far the art is drawn grown about its
/// centre at the moment the ink paints, as a card's art is under a pointer, and
/// the shape grows with it, corners and all, so that the ink lies on the art as
/// it is drawn (1C Ruling 58). It is called each time the ink paints.
///
/// The ink well's `Material` clips the ink to the ink well's own box. So that
/// the ink can cover grown art where it reaches past the card's box, the card
/// gives its `NfInteractive` an `inkOutset`, which lays the ink well out that
/// much larger, and gives this shape the same [outset]: the shape takes it off
/// the box it is asked about, and places the art in the card's own box (1C
/// Ruling 84).
///
/// It draws nothing itself: it is a shape for ink, and its [dimensions] are
/// zero.
class NfArtInkBorder extends ShapeBorder {
  /// The art of a card, [artHeight] high with corners of [radius].
  const NfArtInkBorder({
    required this.artHeight,
    required this.radius,
    this.artWidth,
    this.artScale,
    this.outset = EdgeInsetsDirectional.zero,
  });

  /// How far the ink well's box reaches past the card's at its start, top, end
  /// and bottom: the `inkOutset` its `NfInteractive` is given. The art is
  /// placed in the box that remains once it is taken off.
  final EdgeInsetsDirectional outset;

  /// How high the art is, from the top of the ink well's box.
  final double artHeight;

  /// The radius of the art's corners: `NfRadii.card`.
  final double radius;

  /// How wide the art is, from the start edge of the ink well's box, or null
  /// for as wide as the box.
  final double? artWidth;

  /// How far the art is drawn grown about its centre at the moment the ink
  /// paints, or null for not at all.
  final ValueGetter<double>? artScale;

  @override
  EdgeInsetsGeometry get dimensions => EdgeInsets.zero;

  @override
  Path getInnerPath(Rect rect, {TextDirection? textDirection}) =>
      getOuterPath(rect, textDirection: textDirection);

  @override
  Path getOuterPath(Rect rect, {TextDirection? textDirection}) {
    final direction = textDirection ?? TextDirection.ltr;
    final card = outset.resolve(direction).deflateRect(rect);
    final width = artWidth ?? card.width;
    final start = direction == TextDirection.rtl
        ? card.right - width
        : card.left;
    var art = Rect.fromLTWH(start, card.top, width, artHeight);
    final grown = artScale?.call() ?? 1.0;
    if (grown != 1.0) {
      art = Rect.fromCenter(
        center: art.center,
        width: art.width * grown,
        height: art.height * grown,
      );
    }
    return Path()
      ..addRRect(RRect.fromRectAndRadius(art, Radius.circular(radius * grown)));
  }

  @override
  void paint(Canvas canvas, Rect rect, {TextDirection? textDirection}) {}

  @override
  ShapeBorder scale(double t) => NfArtInkBorder(
    artHeight: artHeight * t,
    radius: radius * t,
    artWidth: artWidth == null ? null : artWidth! * t,
    artScale: artScale,
    outset: outset * t,
  );

  @override
  bool operator ==(Object other) =>
      other is NfArtInkBorder &&
      other.artHeight == artHeight &&
      other.radius == radius &&
      other.artWidth == artWidth &&
      other.artScale == artScale &&
      other.outset == outset;

  @override
  int get hashCode => Object.hash(
    NfArtInkBorder,
    artHeight,
    radius,
    artWidth,
    artScale,
    outset,
  );
}

/// Where a card's art is drawn, for its ink to follow: the art's box, which
/// registers itself here while it is in the tree.
class _ArtProbe {
  _RenderArtSlot? _slot;

  /// How far the art is drawn grown at this moment: the scale of the first
  /// transform above the art's box, which is its hover scale (the ring and the
  /// clip between them transform nothing). 1 while the art is not laid out.
  double grown() {
    final slot = _slot;
    if (slot == null || !slot.attached) return 1.0;
    for (var node = slot.parent; node != null; node = node.parent) {
      if (node is RenderTransform) {
        final child = node.child;
        if (child == null || !node.hasSize) return 1.0;
        final transform = Matrix4.identity();
        node.applyPaintTransform(child, transform);
        return transform.entry(0, 0);
      }
    }
    return 1.0;
  }
}

/// The art's box: [artSize] wherever it is, keyed `nf.art`, and the art's
/// place for [probe].
///
/// What it holds is kept out of semantics, as an `ExcludeSemantics` would keep
/// it: the card is named by its captions, and the artwork and its bar say
/// nothing more.
class _ArtSlot extends SingleChildRenderObjectWidget {
  const _ArtSlot({required this.artSize, required this.probe, super.child})
    : super(key: _artKey);

  /// The size of the art.
  final Size artSize;

  /// Where the card's ink looks for the art, or null where it need not.
  final _ArtProbe? probe;

  @override
  _RenderArtSlot createRenderObject(BuildContext context) =>
      _RenderArtSlot(artSize: artSize, probe: probe);

  @override
  void updateRenderObject(BuildContext context, _RenderArtSlot renderObject) {
    renderObject
      ..additionalConstraints = BoxConstraints.tight(artSize)
      ..probe = probe;
  }
}

/// A box of a fixed size that tells its probe where it is while it is
/// attached, and keeps what it holds out of semantics.
class _RenderArtSlot extends RenderConstrainedBox {
  _RenderArtSlot({required Size artSize, required this._probe})
    : super(additionalConstraints: BoxConstraints.tight(artSize));

  _ArtProbe? _probe;
  set probe(_ArtProbe? value) {
    if (identical(value, _probe)) return;
    _leave();
    _probe = value;
    if (attached) value?._slot = this;
  }

  void _leave() {
    final probe = _probe;
    if (probe != null && identical(probe._slot, this)) probe._slot = null;
  }

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _probe?._slot = this;
  }

  @override
  void detach() {
    _leave();
    super.detach();
  }

  // As `RenderExcludeSemantics` does.
  @override
  void visitChildrenForSemantics(RenderObjectVisitor visitor) {}
}
