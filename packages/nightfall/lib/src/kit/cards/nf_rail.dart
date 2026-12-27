import 'dart:math' as math;

import 'package:flutter/foundation.dart'
    show VoidCallback, clampDouble, immutable;
import 'package:flutter/painting.dart'
    show
        AlignmentDirectional,
        Border,
        BorderRadius,
        BoxDecoration,
        EdgeInsetsDirectional,
        FontWeight,
        Radius,
        RoundedRectangleBorder,
        Size,
        TextAlign,
        TextDecoration,
        TextOverflow,
        TextScaler;
import 'package:flutter/widgets.dart'
    show
        Align,
        BuildContext,
        Center,
        ClipRect,
        Column,
        CrossAxisAlignment,
        DecoratedBox,
        ExcludeSemantics,
        Expanded,
        Flexible,
        Icon,
        IndexedWidgetBuilder,
        LayoutBuilder,
        MainAxisSize,
        MediaQuery,
        OverflowBox,
        Padding,
        Row,
        SizedBox,
        State,
        StatefulWidget,
        StatelessWidget,
        Text,
        ValueKey,
        Widget,
        Wrap;

import '../../adaptive/adaptive_types.dart' show DeviceClass;
import '../../focus/focus_group.dart' show FocusGroup, FocusGroupKind;
import '../../tokens/nf_sizes.dart' show NfSizes;
import '../../tokens/nf_tokens.dart' show NfContext, NfTokens;
import '../../tokens/nf_type.dart' show scaledLineHeight;
import '../controls/nf_button.dart' show NfButton, NfButtonSize;
import '../feedback/nf_skeleton.dart' show NfSkeleton;
import '../icons/nf_icons.dart' show NfIcons;
import '../interaction/nf_interactive.dart'
    show NfInteractionKind, NfInteractionState, NfInteractive;
import '../interaction/nf_touch_target.dart' show NfTouchTarget;
import 'nf_caption_lines.dart' show NfCaptionLines, nfCaptionsHeight;
import 'nf_cell_row.dart' show NfCellRow, NfCellRowTail;
import 'nf_section_header.dart' show NfAction, NfSectionHeader;

/// The key of the padding that gives the focus ring room above and below the
/// cards, which tests read (`nf.ringRoom`).
const ValueKey<String> _ringRoomKey = ValueKey<String>('nf.ringRoom');

/// The key of the end tile's box: the tile as tests see it, holding its
/// [_surfaceKey] below the control's ink (1C Ruling 58).
const ValueKey<String> _endTileKey = ValueKey<String>('nf.endTile');

/// The key of the box that paints the end tile's fill and hairline, which the
/// kit's test probes read (`surfaceColor`, `surfaceBorder`).
const ValueKey<String> _surfaceKey = ValueKey<String>('nf.surface');

/// The gap between the end tile's label and its chevron: 4 dp (KC-VIEWALL).
const double _tileChevronGap = 4;

/// How wide the still bar is that stands for a row's title before it is known,
/// in posters: a poster and a quarter, a title of two short words.
const double _titleBar = 1.25;

/// The art of a rail's cards, which sets their size and the gap between them
/// (Kit-Cards-1).
enum NfRailArt {
  /// Posters (CARD-01): `NfSizes.poster`, `NfSizes.railGapPoster` apart.
  poster,

  /// Landscape 16:9 cards (CARD-02): `NfSizes.wide`, `NfSizes.railGapWide`
  /// apart.
  wide,

  /// Continue watching cards (CARD-03): `NfSizes.continueCard`,
  /// `NfSizes.railGapWide` apart.
  continueWatching,
}

/// What lies past a rail's last card: the page that holds all of the row
/// (KC-VIEWALL, TVN-10), or an action such as Continue watching's "Clear all".
///
/// Off a TV the rail's heading opens the page, "Trending movies ›", and an action
/// is the small text button at the end of the header ([isPage] false). On a TV
/// either is the row's end tile, the last stop of the row (R3-26). It holds no
/// string of its own: the label is a parameter because the kit holds no strings.
@immutable
class NfRailEnd {
  /// An end that says [label] and calls [onPressed] when it is chosen: the row's
  /// page, or an action where [isPage] is false.
  const NfRailEnd({
    required this.label,
    required this.onPressed,
    this.isPage = true,
    this.whenFits = true,
  });

  /// What it says: "View all", which off a TV a screen reader alone hears, or
  /// "Clear all".
  final String label;

  /// Called when the heading, the button or the tile is chosen.
  final VoidCallback onPressed;

  /// Whether off a TV the rail's heading is the way to it, stop
  /// `'<rail id>.viewAll'` (true, the default), or the header's small text
  /// button, stop `'<rail id>.action'` (false; Ruling 3C-18). A TV draws the end
  /// tile either way.
  final bool isPage;

  /// Whether the end stands though all the rail's cards are in sight at once:
  /// true, the default, for an action, and for a list that may go on past what
  /// the rail was given. False for a page that would show the same cards
  /// again: it then stands where the row holds more than its view, or as many
  /// as it may ([NfRail.maxItems]), as there may be more then.
  final bool whenFits;
}

/// The kind of a rail's end, which sets how high its header is: what
/// [NfRail.heightOf] and an [NfRailFrame] take, before a rail has an end to
/// pass (plan 3E, Ruling 3E-10).
enum NfRailEndKind {
  /// No end: the header is its title alone.
  none,

  /// The row's page, which the heading opens off a TV: an [NfRailEnd] with
  /// `isPage` true.
  page,

  /// The header's small text button off a TV: an [NfRailEnd] with `isPage`
  /// false, as Continue watching's Clear all.
  action,
}

/// A rail: a section header over one horizontal row of cards, the unit every
/// browse page is made of (CARD-06, KC-VIEWALL, KC-ARROWS; IX-18, TVN-07,
/// TVN-10).
///
/// ## Layout
///
/// The [title] is an `NfSectionHeader`, which sits on the page gutter itself,
/// so the rail pads it by its [inset] alone. It is one line, cut with an
/// ellipsis and heard whole (`NfSectionHeader.maxLines`; plan 3E, Ruling
/// 3E-10), so the rail is as high as [heightOf] says before it has data,
/// whatever its title. The header draws the rail's [tag] as a badge after the
/// title and its [note] after that, where given, within the title's line
/// (Ruling 3G-12), so they leave the rail's height as it is.
/// The cards are `NfSpacing.headerToCards` below it (14, and 12 dp on a TV),
/// measured from the header to the art.
///
/// The [gap] above the rail, the room its page keeps between two rows, is part
/// of the rail's box where the page gives it (plan 3I, decision 17). A heading
/// that opens a page, and on a phone and a tablet the text button, are drawn 28
/// to 32 dp high and tapped in 48. The header is as high as what it draws, and
/// that box reaches as far above it, into the gap, as below it, into the gap over
/// the cards: 10 dp on a phone and 8 on a larger device, where text is not large
/// ([reachOf]). So rows stand as near as the boards have them, and the box
/// lies over no card, no caption and no other rail's. A rail with no gap, or a
/// smaller one, has a box as much lower.
///
/// The row starts its first card on the [inset] and the gutter, and ends its
/// last card on them at the other side, and lays out from the start: on the
/// left in left-to-right, on the right in right-to-left. The rail's box and its
/// row's view run the rail's whole width, the inset inside them, so a card
/// scrolled under the inset is drawn on to the view's edge until it leaves the
/// view, as the row draws a card only while it crosses the view (Task 3F-13c,
/// Ruling 3F-79). Each card takes its art's width and the rail's gap after it
/// ([art] sets both), so every place in the row has a fixed extent and the row
/// never measures a card to place it. The gap lies outside the card's own box,
/// so a card's tap, focus and semantics cover the card alone.
///
/// The row is as high as the art and its cards' [captionLines], at the text
/// scale the page has (`MediaQuery.textScalerOf`), so a card fits at 200 %
/// text (Ruling 3C-18). Two lines, the default, are the title's `label` and
/// the subtitle's `caption`, so a row of cards without subtitles keeps the
/// height of one with them. Off a TV the title itself has two lines, and the
/// room of the second is part of the gap to the next row (`NfSpacing.rowGap`).
/// One line is the title's alone: the row puts every
/// card it builds under an `NfCaptionLines` of its lines, so its cards draw no
/// subtitle and no hover line (Ruling 3C-34). Above and below it the rail
/// keeps the focus ring's room, `NfSizes.ringGap` and `ringWidth` (5 dp), and
/// nothing in the row clips: the ring round a card's art reaches past the
/// card. The room above lies inside the header's gap; the room below is the
/// last of the rail's box.
///
/// ## Cards
///
/// The row is an `NfCellRow`, which a row of cells of any other size takes by
/// itself. It builds its cards lazily, as they come into view, and never more
/// than [maxItems] of [itemCount]. A rail that has more cards than it shows has
/// an [end], the way to the rest (spec §5.6): it asserts one (1C Ruling 158).
/// [itemBuilder] builds the card at an index;
/// it passes the index as the card's `order`, which `NfRail` cannot add, so a
/// card built again after the row scrolls back keeps its place among the row's
/// stops, and it prefixes the card's stop id with the rail's [id], as stop ids
/// are unique on a route.
///
/// The row keeps the cards it builds to one card's extent past each edge of
/// its view (`ScrollCacheExtent.pixels`): the card that a press of the D-pad
/// brings in has been built, and its artwork asked for, one press ahead, and
/// no more are held. On a 1 GB TV every card built holds a decoded poster of
/// about 0.3 MB and about 55 elements, and a page holds several rows.
///
/// Each place in the row is drawn into its own layer by the list's own
/// `RepaintBoundary`, so a card that changes repaints alone, and the list adds
/// no keep-alive: a card that scrolls far out of view is let go.
///
/// Each build of the rail builds the cards it holds again, as a builder may
/// give another card at an index, unless the caller gives a [generation]: the
/// rail then keeps them while it stays the same and [itemCount] only grows,
/// and builds only the cards it has not built (plan 3E, Ruling 3E-9). A count
/// that changes lays the row out again in the frame it changes in, so the
/// row's scroll extent follows it, past the cards it has built (Ruling 3B-45).
///
/// ## Focus
///
/// The row is one `FocusGroup` of the row kind under the rail's [id]. Left and
/// Right walk its cards in order, and Right on its last stop stays. Entering
/// the row lands on the card focused last in it, else on its first card
/// (IX-18). A card focused last that the row has let go of, as a pointer
/// scroll far along lets it go, comes back: the row jumps to put its place
/// where the first card's lies at rest, past the inset and the gutter, short
/// of the end, and entry lands on it once it is built, a frame later (Ruling
/// 3B-31). On a TV the row keeps the focused card's leading edge on a line
/// 30 % of the way into its whole view, its inset included, so it moves only
/// once focus reaches the line, and it stops at the end gutter (TVN-07). A
/// keyboard off a TV centres the card's place in the row, which is the card
/// and the gap after it, so the card sits half a gap before the middle.
///
/// The row keeps its offset in its route's page storage, under
/// `'nf.rail.<id>'`. A rail that its page builds anew, as a list of rails does
/// with one it scrolled away from, starts where it was: the card it remembers
/// is mounted again, and entering the row returns to it (1C Ruling 89).
///
/// ## The end
///
/// [end], when given, is the row's way to all of it, or its one action:
///
/// - **Off a TV** the heading itself opens the row's page, with a small arrow
///   right behind it (`NfSectionHeader.opens`), stop `'<id>.viewAll'`; or, where
///   `NfRailEnd.isPage` is false, it is the header's small text button
///   (`NfSectionHeader.action`), stop `'<id>.action'`, named by its own label
///   (Ruling 3C-18).
/// - **On a TV**, a page or not, the header is plain text, and the end is a tile
///   after the last card (TVN-10, R3-26): `NfSizes.endTileWidth` wide (112 dp)
///   and as high as the art, the row's last stop `'<id>.end'`, so Right from
///   the last card reaches it and Right on it stays. At rest it is `#141414`
///   with a hairline and its label in `label` 600 (11 dp), text-2, with a
///   chevron (1C Ruling 91); focused it turns white with black content at ×1.0
///   and no ring, as a tile does, and `#DDDDDD` while OK is held (KC-VIEWALL).
///   A screen reader hears it by its label and the title, "View all, Trending",
///   and with a [tag] the tag after the title, "View all, Nimbus, SkyStream"
///   (Ruling 3G-72).
///
/// An end with `NfRailEnd.whenFits` false goes, arrow and tile alike, where all
/// the cards are in sight at once. The header keeps its height without it, so
/// the rail stays as high as [heightOf] says, and its title and its cards stay
/// where they are.
///
/// ## Arrows
///
/// Off a TV and off a phone held upright, while a pointer (a mouse or a
/// trackpad) is over the row, a round arrow sits at each side the row can
/// scroll to: `NfIconButton` of the arrow style (KC-ARROWS: 40 dp, `#141414` at
/// 90 % with a hairline, an 18 dp chevron, `NfIcons.chevronBack` at the start
/// and `chevronForward` at the end, each pointing its way in right-to-left
/// too), its disc 8 dp inside the row's edge past the [inset], and centred on
/// the art. A phone held upright has none, even with a mouse, as a TV has none
/// (1C Ruling 90); held sideways it follows a tablet. An arrow is never drawn
/// at an end, never a stop and never takes focus. Its name is Material's
/// "Previous page" or "Next page" (`MaterialLocalizations`), in the person's
/// language. A click scrolls the row by its view less both insets, both
/// gutters and one card with its gap, over `NfMotion.enter` on its curve, and
/// at once under Reduce Motion. The arrows are mounted only while the pointer
/// is over the row, and a pointer that comes or goes rebuilds the arrows
/// alone, never the cards.
///
/// Nothing animates at rest, and a row at rest does no work.
class NfRail extends StatefulWidget {
  /// A rail titled [title] of the first [maxItems] of [itemCount] cards that
  /// [itemBuilder] builds, of [art], with [end] past them, and [captionLines]
  /// under each card's art. Its header draws [tag] and [note], if given. Its
  /// cards and title keep [inset] in from its sides, before the gutter, and
  /// its header [gap] down from its top.
  const NfRail({
    super.key,
    required this.id,
    required this.title,
    required this.itemCount,
    required this.itemBuilder,
    required this.art,
    this.end,
    this.maxItems = 20,
    this.captionLines = 2,
    this.generation,
    this.tag,
    this.note,
    this.inset = EdgeInsetsDirectional.zero,
    this.gap = 0,
    this.headingOrder,
  }) : assert(itemCount >= 0),
       assert(gap >= 0),
       assert(maxItems >= 0),
       assert(
         captionLines == 1 || captionLines == 2,
         "a rail's cards draw one caption line or two",
       ),
       assert(
         end != null || itemCount <= maxItems,
         'a rail that shows fewer cards than it has needs an end, the way to '
         'the rest (spec §5.6)',
       );

  /// The rail's name: its focus group's id, unique among the groups of its
  /// route, and the prefix of its own stops (`'<id>.viewAll'`, `'<id>.end'`)
  /// and of its cards'.
  final String id;

  /// The header's title. It is a parameter because the kit holds no strings.
  final String title;

  /// The header's source tag, an outlined badge in capitals after its title,
  /// or null, the default, for none (`NfSectionHeader.tag`; Ruling 3G-12). It
  /// names the end too, after the title (Ruling 3G-72). It is a parameter
  /// because the kit holds no strings.
  final String? tag;

  /// The header's note after its title and its [tag], in text-3, or null, the
  /// default, for none (`NfSectionHeader.note`; Ruling 3G-12). It is a
  /// parameter because the kit holds no strings.
  final String? note;

  /// How many cards there are. The row shows [maxItems] of them at most.
  final int itemCount;

  /// Builds the card at an index: an `NfPosterCard` or `NfWideCard` of [art],
  /// with `order` the index and a stop id that starts with [id].
  final IndexedWidgetBuilder itemBuilder;

  /// The art of the cards, which sets their width and the gap between them.
  ///
  /// A rail whose cards take another art while it shows, as a row whose first
  /// picture turns out to be wide, keeps its place among them in that same
  /// frame (plan 3I, decision 24): the card with focus stays where it starts on
  /// screen, or, under a menu or a page over the rail, the one focus comes back
  /// to; and with none the first card in view. The caller moves its
  /// [generation], and builds an `NfPosterCard` in both shapes
  /// (`NfPosterCard.wide`), so that the card keeps its focus.
  final NfRailArt art;

  /// The way to all of the row, or its one action, or null for none: the heading
  /// or the header's text button off a TV and the row's end tile on a TV.
  final NfRailEnd? end;

  /// The most cards the row shows: 20.
  final int maxItems;

  /// The page's room at each side of the rail, before its gutter, or none,
  /// the default: its start and its end, as the caller works them out, as
  /// the app does from its shell's chrome and the view's padding (Task
  /// 3F-13c, Ruling 3F-79). The kit reads no such room itself. Its top and
  /// bottom are not read.
  ///
  /// The rail's box and its row's view still run the rail's whole width,
  /// with the inset inside them. At rest the first card and the header's
  /// title start on the inset and the gutter, and the last card, or a TV's
  /// end tile, ends on them at the other side. A card scrolled under the
  /// inset is drawn on to the view's edge until it leaves the view. A TV's
  /// focus line is 30 % of the whole view, and the arrows sit inside the
  /// inset. With none, the rail is laid out as it was.
  final EdgeInsetsDirectional inset;

  /// The room above the header that is the rail's own: the page's gap between
  /// two rows, or 0, the default, for none. The end's tap target reaches up
  /// into it on a phone and a tablet (see "Layout"). [heightOf] counts it where
  /// it is told of it.
  final double gap;

  /// The place of the heading's stop in the focus group round the rail
  /// (`FocusStop.order`), or null, the default, for the one it gets as it registers.
  ///
  /// A page gives 0 where that group goes by order and holds this rail alone, as a
  /// `list` does. A heading may become a stop after the cards are there: as they take
  /// the place of an [NfRailFrame]'s, and as they no longer fit the view (see
  /// [NfRailEnd.whenFits]). It would then come after them, and Down from a card would
  /// go up to it.
  final int? headingOrder;

  /// How many caption lines the row's cards draw, and its height holds: 2, the
  /// default, the title and the subtitle, or 1, the title alone, with no
  /// subtitle and no hover line (Ruling 3C-18).
  final int captionLines;

  /// The generation of the cards, as the caller counts it, or null, the
  /// default, for none: each build of the rail then builds every card it holds
  /// again, as a builder may give another card at an index.
  ///
  /// A rail given one keeps the cards it has built while it stays the same
  /// and [itemCount] only grows, and builds only the cards it has not (plan
  /// 3E, Ruling 3E-9): a card it has built at an index is still that card. A
  /// new one, or a count that shrinks, builds them again. So the caller moves
  /// it whenever a card at an index may differ: a new list, a change to an
  /// item of it, or anything its builder reads from its own context, as its
  /// strings at a locale change, since a kept card keeps what its builder
  /// gave it (Ruling 3E-34). On a TV a count that changes builds them again
  /// too, as its end tile moves to another place, and so does an end tile
  /// that says another thing.
  final int? generation;

  /// How high a rail of [art] is on the layout of [context], at its text
  /// scale, before it has data: its header, the gap under it, and the row of
  /// cards of [captionLines] each, with the focus ring's room above and below
  /// it, as the rail lays itself out (plan 3E, Ruling 3E-10). A list of rails
  /// gives each this extent, and a skeleton's rows match it, as an
  /// [NfRailFrame] does.
  ///
  /// The header is the taller of the title's one line and the end of [end]'s
  /// kind as it is drawn: off a TV the heading that opens a page,
  /// `NfSizes.railHeading` high at the least, or the small text button, which
  /// keeps its height; on a TV, whose header has no action, the line alone.
  /// Their 48 dp tap target takes no more: it lies in the gaps above and below
  /// ([reachOf]). A tag's badge and a note lie within the
  /// title's line, so this takes neither (Ruling 3G-12). [gap] is the rail's
  /// own room above its header (`NfRail.gap`).
  ///
  /// Each line is read in whole dp as the kit reads one (`scaledLineHeight`),
  /// and the rail lays its header and its cards' caption lines out in boxes
  /// of those heights (Ruling 3E-34). The text engine sets some lines a dp
  /// off what their style says: an empty one taller, a line between the
  /// whole scales shorter. So this is the rail's own height at every scale,
  /// whatever its title and its cards' titles say, and none overflows it.
  ///
  /// It makes [context] depend on the theme and the text scale, which it
  /// reads.
  static double heightOf(
    BuildContext context, {
    required NfRailArt art,
    int captionLines = 2,
    required NfRailEndKind end,
    double gap = 0,
  }) {
    assert(
      captionLines == 1 || captionLines == 2,
      "a rail's cards draw one caption line or two",
    );
    final tokens = context.nf;
    final sizes = tokens.sizes;
    final scaler = MediaQuery.textScalerOf(context);
    final ringRoom = sizes.ringGap + sizes.ringWidth;
    return gap +
        _headerOf(tokens, scaler, end) +
        _headerGapOf(tokens) +
        2 * ringRoom +
        _rowHeightOf(tokens, scaler, art, captionLines);
  }

  /// How far the tap target of a header's end of [end]'s kind reaches past the
  /// header, up into the rail's [gap] and as far down, on the layout of
  /// [context]: 0 on a TV, which has no such target, on a desktop for a text
  /// button, and where text is so large that the header is as high as one.
  ///
  /// A page that lays something else over the gap leaves that much of it free.
  static double reachOf(
    BuildContext context, {
    required NfRailEndKind end,
    required double gap,
  }) => _reachOf(context.nf, MediaQuery.textScalerOf(context), end, gap);

  static double _reachOf(
    NfTokens tokens,
    TextScaler scaler,
    NfRailEndKind end,
    double gap,
  ) {
    final sizes = tokens.sizes;
    final drawn = _endHeightOf(tokens, end);
    final applies = NfTouchTarget.applies(
      tokens,
      drawn,
      onDesktop: end == NfRailEndKind.page,
    );
    if (drawn == 0 || !applies) return 0;
    final past = (sizes.touchTarget - _headerOf(tokens, scaler, end)) / 2;
    // Never past the rail's own box, nor over the cards.
    return clampDouble(
      past,
      0,
      math.min(gap, _headerGapOf(tokens) + sizes.ringGap + sizes.ringWidth),
    );
  }

  /// How high the rail's header is as it is drawn: the taller of the
  /// title's one line and the end of [end]'s kind ([_endHeightOf]), on the
  /// device of [tokens] at the text scale [scaler], the line in whole dp
  /// (`scaledLineHeight`).
  ///
  /// The rail lays its header out in a box of this height and the end's reach
  /// ([_RailHead]), and [heightOf] counts it, so the two never differ (plan 3E,
  /// Ruling 3E-34): not for an empty title, whose line the text engine sets a
  /// dp taller than its style says at 200 % on a phone, and not between the
  /// whole scales, where it may set a line a dp shorter. A line taller than the
  /// box is cut to it, as a one-line title is cut: an empty one loses nothing
  /// drawn.
  static double _headerOf(
    NfTokens tokens,
    TextScaler scaler,
    NfRailEndKind end,
  ) => math.max(
    scaledLineHeight(scaler, tokens.typography.titleM),
    _endHeightOf(tokens, end),
  );

  /// The kind of [end], which sets the header's height: none, the row's page, or
  /// the small text button.
  static NfRailEndKind _endKindOf(NfRailEnd? end) => switch (end) {
    null => NfRailEndKind.none,
    NfRailEnd(isPage: true) => NfRailEndKind.page,
    NfRailEnd() => NfRailEndKind.action,
  };

  /// How high the header's end of [end]'s kind is drawn on the device of
  /// [tokens]: the least a heading that opens a page has, whose own line may be
  /// higher, or the small text button; nothing on a TV, whose header has neither.
  static double _endHeightOf(NfTokens tokens, NfRailEndKind end) {
    final sizes = tokens.sizes;
    return switch (end) {
      _ when tokens.device == DeviceClass.tv => 0.0,
      NfRailEndKind.none => 0.0,
      NfRailEndKind.page => sizes.railHeading,
      NfRailEndKind.action => sizes.buttonS,
    };
  }

  /// The gap between the header and the ring's room above the cards: the
  /// room above lies inside the header's gap, so the art sits the board's gap
  /// below the header.
  static double _headerGapOf(NfTokens tokens) {
    final sizes = tokens.sizes;
    return math.max(
      0.0,
      tokens.spacing.headerToCards - (sizes.ringGap + sizes.ringWidth),
    );
  }

  /// The art of a card of [art] on the device whose sizes are [sizes].
  static Size _artOf(NfSizes sizes, NfRailArt art) => switch (art) {
    NfRailArt.poster => sizes.poster,
    NfRailArt.wide => sizes.wide,
    NfRailArt.continueWatching => sizes.continueCard,
  };

  /// The gap after each card of [art] on the device whose sizes are [sizes].
  static double _gapOf(NfSizes sizes, NfRailArt art) => switch (art) {
    NfRailArt.poster => sizes.railGapPoster,
    NfRailArt.wide || NfRailArt.continueWatching => sizes.railGapWide,
  };

  /// How high the row of cards of [art] is: the art, the gap under it, and the
  /// card's [captionLines] at the text scale [scaler], each in whole dp
  /// (`scaledLineHeight`): a row a fraction shorter than its card would
  /// overflow the card's column. The title's `label` line always, two of them off
  /// a TV (`nfCardTitleLines`), and the subtitle's `caption` line in a row of two.
  static double _rowHeightOf(
    NfTokens tokens,
    TextScaler scaler,
    NfRailArt art,
    int captionLines,
  ) {
    return _artOf(tokens.sizes, art).height +
        tokens.sizes.captionGap +
        nfCaptionsHeight(tokens, scaler, captionLines);
  }

  @override
  State<NfRail> createState() => _NfRailState();
}

class _NfRailState extends State<NfRail> {
  /// How often the count has shrunk, which builds every card again (Ruling
  /// 3E-9), also where the row shows as many as before.
  int _shrunk = 0;

  @override
  void didUpdateWidget(NfRail oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.itemCount < oldWidget.itemCount) _shrunk++;
  }

  /// Calls the end the rail has now: what a TV's end tile calls when it is
  /// chosen, a tile the row keeps with its cards among them
  /// ([NfCellRow.generation]).
  void _pressEnd() => widget.end?.onPressed();

  /// Whether all the cards are in sight at once in a rail [width] wide, and
  /// are all it has: fewer than it may show, between its insets and gutters.
  bool _fits(BuildContext context, double width) {
    final tokens = context.nf;
    final count = widget.itemCount;
    if (count >= widget.maxItems) return false;
    final gap = NfRail._gapOf(tokens.sizes, widget.art);
    final cell = NfRail._artOf(tokens.sizes, widget.art).width + gap;
    return count * cell - gap <=
        width - widget.inset.horizontal - 2 * tokens.spacing.gutter;
  }

  @override
  Widget build(BuildContext context) {
    final end = widget.end;
    if (end == null || end.whenFits) return _railOf(context, end);
    return LayoutBuilder(
      builder: (context, constraints) =>
          _railOf(context, _fits(context, constraints.maxWidth) ? null : end),
    );
  }

  /// The rail with [end] past its cards: its own, or none where that goes.
  Widget _railOf(BuildContext context, NfRailEnd? end) {
    final tokens = context.nf;
    final sizes = tokens.sizes;
    final tv = tokens.device == DeviceClass.tv;
    final id = widget.id;
    final art = NfRail._artOf(sizes, widget.art);
    final cards = math.min(widget.itemCount, widget.maxItems);
    final inset = widget.inset;
    final tileSize = Size(sizes.endTileWidth, art.height);
    final rowHeight = NfRail._rowHeightOf(
      tokens,
      MediaQuery.textScalerOf(context),
      widget.art,
      widget.captionLines,
    );
    // As high as with its end, whether that stands or not.
    final head = _RailHead.of(
      context,
      end: NfRail._endKindOf(widget.end),
      gap: widget.gap,
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Off a TV the heading opens the row's page, or a small text button
        // stands beside it (Ruling 3C-18). On a TV either is the end tile, and
        // the header is text.
        // The title is one line, in a box of the height heightOf counts, so
        // the rail's height is known before its data, whatever its title
        // ([NfRail.heightOf]; Rulings 3E-10 and 3E-34). The header sits on
        // the gutter itself, inside the inset (Task 3F-13c).
        head.around(
          Padding(
            padding: EdgeInsetsDirectional.only(
              start: inset.start,
              end: inset.end,
            ),
            child: NfSectionHeader(
              title: widget.title,
              tag: widget.tag,
              note: widget.note,
              maxLines: 1,
              opens: end != null && end.isPage && !tv
                  ? NfAction(
                      label: end.label,
                      onPressed: end.onPressed,
                      stopId: '$id.viewAll',
                      order: widget.headingOrder,
                    )
                  : null,
              action: end != null && !end.isPage && !tv
                  ? NfAction(
                      label: end.label,
                      onPressed: end.onPressed,
                      stopId: '$id.action',
                    )
                  : null,
            ),
          ),
        ),
        Padding(
          key: _ringRoomKey,
          padding: EdgeInsetsDirectional.only(
            top: head.ringRoom,
            bottom: sizes.ringGap + sizes.ringWidth,
          ),
          child: SizedBox(
            height: rowHeight,
            // Every card the row builds is under its caption lines, which the
            // card reads, as the row builds the caller's card and can pass it
            // nothing: one scope for the row, and not an element more for each
            // card (Ruling 3C-34).
            child: NfCaptionLines(
              lines: widget.captionLines,
              child: NfCellRow(
                id: id,
                itemCount: cards,
                itemBuilder: widget.itemBuilder,
                cellWidth: art.width,
                gap: NfRail._gapOf(sizes, widget.art),
                height: rowHeight,
                arrowsOn: art.height,
                inset: inset,
                generation: switch (widget.generation) {
                  final generation? => (generation, _shrunk),
                  null => null,
                },
                shape: widget.art,
                tail: tv && end != null
                    ? NfCellRowTail(
                        width: sizes.endTileWidth,
                        says: (
                          order: cards,
                          label: end.label,
                          tag: widget.tag,
                          title: widget.title,
                          size: tileSize,
                        ),
                        child: _EndTile(
                          railId: id,
                          title: widget.title,
                          tag: widget.tag,
                          label: end.label,
                          onPressed: _pressEnd,
                          order: cards,
                          size: tileSize,
                        ),
                      )
                    : null,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// How a rail's header lies above its cards, the same for a rail and for its
/// frame: the rail's own gap, the header, and the gap below it. The box the
/// header is laid out in reaches past what it draws by the end's reach
/// ([NfRail.reachOf]) into both gaps, so that the end's tap target is a real
/// size there, and the header stays in the middle of it.
@immutable
class _RailHead {
  const _RailHead._({
    required this.above,
    required this.box,
    required this.below,
    required this.ringRoom,
  });

  /// The head of a rail with an end of [end]'s kind and [gap] above it, on the
  /// layout of [context].
  factory _RailHead.of(
    BuildContext context, {
    required NfRailEndKind end,
    required double gap,
  }) {
    final tokens = context.nf;
    final scaler = MediaQuery.textScalerOf(context);
    final reach = NfRail._reachOf(tokens, scaler, end, gap);
    final below = NfRail._headerGapOf(tokens);
    return _RailHead._(
      above: gap - reach,
      box: NfRail._headerOf(tokens, scaler, end) + 2 * reach,
      below: math.max(0, below - reach),
      // The ring's room above the cards lies inside the header's gap, so the
      // art sits the board's gap below the header. What the target reaches
      // past the rest of that gap is taken from it: the ring draws over the
      // box's edge, which draws nothing there.
      ringRoom:
          tokens.sizes.ringGap +
          tokens.sizes.ringWidth -
          math.max(0, reach - below),
    );
  }

  /// The room above the header's box, the box's height, and the room below it
  /// down to the ring's.
  final double above;
  final double box;
  final double below;

  /// The focus ring's room above the cards' art, which the head leaves to what
  /// comes after it.
  final double ringRoom;

  /// The [header] in its place.
  Widget around(Widget header) => Padding(
    padding: EdgeInsetsDirectional.only(top: above, bottom: below),
    child: SizedBox(height: box, child: header),
  );
}

/// A TV row's end tile (KC-VIEWALL, TVN-10): the last stop of the row, which
/// opens all of it.
///
/// It is a tile, not a control: focused it turns white at ×1.0 with no ring, as
/// a row does, so [NfInteractive] runs it as a row.
class _EndTile extends StatelessWidget {
  const _EndTile({
    required this.railId,
    required this.title,
    required this.tag,
    required this.label,
    required this.onPressed,
    required this.order,
    required this.size,
  });

  /// The rail's id, the prefix of the tile's stop.
  final String railId;

  /// The rail's title, part of the tile's name.
  final String title;

  /// The rail's tag, or null for none: the last part of the tile's name
  /// (Ruling 3G-72).
  final String? tag;

  /// What the tile says: the end's label.
  final String label;

  /// What the tile does when it is chosen: the end's, as the rail has it now.
  final VoidCallback onPressed;

  /// The tile's place among the row's stops: after the last card.
  final int order;

  /// The tile's size: the end tile's width, and the art's height.
  final Size size;

  @override
  Widget build(BuildContext context) {
    final radius = context.nf.radii.card;
    // The tile keeps its own size at the top of its place, which is as high
    // as the row: its tap and its focus are the tile's alone.
    return Align(
      alignment: AlignmentDirectional.topStart,
      child: NfInteractive(
        kind: NfInteractionKind.row,
        onTap: onPressed,
        stopId: '$railId.end',
        order: order,
        // "View all, Trending" (1C Ruling 77), and with a tag "View all, Nimbus,
        // SkyStream" (Ruling 3G-72).
        semanticLabel: [label, title, ?tag].join(', '),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(radius)),
        ),
        builder: _face,
      ),
    );
  }

  Widget _face(BuildContext context, NfInteractionState state) {
    final tokens = context.nf;
    final colors = tokens.colors;
    final lit = state.tvFocus;
    final content = lit ? state.tvContent(colors) : colors.text2;
    // The label style at 600, 11 dp on a TV (KC-VIEWALL; 1C Ruling 91).
    final style = tokens.typography.label.copyWith(
      fontWeight: FontWeight.w600,
      color: content,
    );
    return SizedBox(
      key: _endTileKey,
      width: size.width,
      height: size.height,
      child: DecoratedBox(
        key: _surfaceKey,
        decoration: BoxDecoration(
          color: lit ? state.tvFill(colors) : colors.surface2,
          // The hairline at rest, and none on the white.
          border: lit
              ? null
              : Border.all(
                  color: colors.hairline,
                  width: tokens.sizes.hairline,
                ),
          borderRadius: BorderRadius.all(Radius.circular(tokens.radii.card)),
        ),
        child: Padding(
          padding: EdgeInsetsDirectional.symmetric(
            horizontal: tokens.spacing.s8,
          ),
          child: Center(
            // The tile's name is its own (`semanticLabel`), so what it draws
            // is for the eye.
            child: ExcludeSemantics(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(
                    child: Text(
                      label,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: style,
                    ),
                  ),
                  const SizedBox(width: _tileChevronGap),
                  Icon(
                    NfIcons.chevronForward,
                    size: tokens.sizes.buttonIconS,
                    color: content,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The frame of a row that has no rail (Ruling 3F-74; plan 3S, Task 3S-2),
/// while its cards load, or since it failed or has none: the row's title where
/// the rail's is, and where the cards are either the page's skeletons or, made
/// with [NfRailFrame.message], a line of text over up to two buttons.
///
/// It fills the slot it is given, which is as high as the rail that goes there
/// ([NfRail.heightOf]), so a row keeps its height whatever it shows. The title,
/// its [tag] and the gaps above and under them are laid out as the rail lays
/// them out, under its [gap], inside its [inset] and beside the room of the arrow
/// that a page ([end]) will bring, so a rail that takes the frame's place moves
/// none of them, nor its first card.
///
/// ## Loading
///
/// The [child] is a row of `NfSkeleton`s, as many as reach past the page's end.
/// It starts on the inset and the gutter, with its top where the cards' art
/// is, at its own width, and the frame cuts it at its sides. The room of the
/// focus ring round the first is inside the cut, so on a TV that one may be a
/// stop. The frame adds no stop and says nothing: the page puts its focus
/// group and what is heard of the loading round the child. Without a [title]
/// yet, a still bar lies in its place.
///
/// ## A message
///
/// The text is the `body` style in text-2, two lines at most, from the gutter,
/// where the cards' art starts. The buttons under it are small and tonal, 12
/// dp apart, one under the other where the row is too narrow. They are one
/// `FocusGroup` of the row kind under the rail's id, so focus finds them as it
/// finds the cards; a row with none is no stop. In a slot too low for them all
/// the text gives way.
///
/// A screen reader hears the title as a heading, the text, and each button with
/// the row's name after its own, "Retry, Trending", with a [tag] after the
/// title (1C Ruling 77): more than one row of a page may have the same button.
class NfRailFrame extends StatelessWidget {
  /// The frame of a row titled [title] that loads, over [child], its skeletons.
  const NfRailFrame({
    super.key,
    this.title,
    this.tag,
    required this.end,
    this.inset = EdgeInsetsDirectional.zero,
    this.gap = 0,
    required Widget this.child,
  }) : id = null,
       message = null,
       action = null,
       secondAction = null;

  /// The frame of a row titled [title] that says [message], with [action] and
  /// [secondAction] under it.
  const NfRailFrame.message({
    super.key,
    required String this.id,
    required String this.title,
    this.tag,
    required this.end,
    this.inset = EdgeInsetsDirectional.zero,
    this.gap = 0,
    required String this.message,
    this.action,
    this.secondAction,
  }) : child = null,
       assert(
         secondAction == null || action != null,
         'a second action comes after a first',
       );

  /// The rail's id (`NfRail.id`), which a message's buttons take for their
  /// focus group; null for a row that loads.
  final String? id;

  /// The row's title, or null, for a row that loads, while it is not known. It
  /// is a parameter because the kit holds no strings.
  final String? title;

  /// The title's source tag, or null for none (`NfRail.tag`).
  final String? tag;

  /// The kind of end that the rail has, which sets how high its header is
  /// ([NfRail.heightOf]). The frame draws no end, and keeps room behind the
  /// title for a page's arrow alone: beside an [NfRailEndKind.action] a long
  /// title may be cut elsewhere once the rail shows.
  final NfRailEndKind end;

  /// The page's room at each side, before its gutter (`NfRail.inset`).
  final EdgeInsetsDirectional inset;

  /// The room above the header that is the rail's own (`NfRail.gap`).
  final double gap;

  /// The skeletons of a row that loads; null for a message.
  final Widget? child;

  /// What the row says: why it failed, or that it is empty; null for a row that
  /// loads.
  final String? message;

  /// What a person can do about it, or null for nothing. Its button is the stop
  /// that the action names, or `'<id>.0'`.
  final NfAction? action;

  /// The other thing a person can do, after [action], or null for none. Its
  /// button is the stop that the action names, or `'<id>.1'`.
  final NfAction? secondAction;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nf;
    final sizes = tokens.sizes;
    final gutter = tokens.spacing.gutter;
    final title = this.title;
    final message = this.message;
    final head = _RailHead.of(context, end: end, gap: gap);
    // Where the cards' art starts, past the ring's room above it.
    final room = EdgeInsetsDirectional.only(
      start: inset.start + gutter,
      top: head.ringRoom,
      end: inset.end + gutter,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        head.around(
          title == null
              ? Padding(
                  padding: EdgeInsetsDirectional.only(start: room.start),
                  child: Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: NfSkeleton.text(
                      width: sizes.poster.width * _titleBar,
                    ),
                  ),
                )
              : Padding(
                  padding: EdgeInsetsDirectional.only(
                    start: inset.start,
                    end: inset.end,
                  ),
                  child: NfSectionHeader(
                    title: title,
                    tag: tag,
                    maxLines: 1,
                    keepsArrow: end == NfRailEndKind.page,
                  ),
                ),
        ),
        Expanded(
          child: message != null
              ? Padding(padding: room, child: _said(context, message))
              : ClipRect(
                  child: Padding(
                    padding: EdgeInsetsDirectional.only(
                      start: room.start,
                      top: room.top,
                    ),
                    child: OverflowBox(
                      alignment: AlignmentDirectional.topStart,
                      minWidth: 0,
                      maxWidth: double.infinity,
                      minHeight: 0,
                      child: child,
                    ),
                  ),
                ),
        ),
      ],
    );
  }

  /// [message] over its buttons.
  Widget _said(BuildContext context, String message) {
    final tokens = context.nf;
    final spacing = tokens.spacing;
    final id = this.id!;
    final actions = [?action, ?secondAction];
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Flexible(
          child: Text(
            message,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            // No decoration of the app's fallback style, where no `Material`
            // sits above the page (1C Ruling 62).
            style: tokens.typography.body.copyWith(
              color: tokens.colors.text2,
              decoration: TextDecoration.none,
            ),
          ),
        ),
        if (actions.isNotEmpty) ...[
          SizedBox(height: spacing.s12),
          FocusGroup(
            id: id,
            kind: FocusGroupKind.row,
            child: Wrap(
              spacing: spacing.s12,
              runSpacing: spacing.s8,
              children: [
                for (final (i, action) in actions.indexed)
                  NfButton(
                    label: action.label,
                    onPressed: action.onPressed,
                    icon: action.icon,
                    size: NfButtonSize.s,
                    semanticLabel: [action.label, ?title, ?tag].join(', '),
                    stopId: action.stopId ?? '$id.$i',
                    order: i,
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}
