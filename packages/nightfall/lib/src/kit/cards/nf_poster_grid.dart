import 'dart:math' as math;

import 'package:flutter/foundation.dart' show clampDouble;
import 'package:flutter/painting.dart' show EdgeInsetsDirectional;
import 'package:flutter/widgets.dart'
    show
        BuildContext,
        MediaQuery,
        ScrollableState,
        SliverChildBuilderDelegate,
        SliverLayoutBuilder,
        SliverPadding,
        StatelessWidget,
        Widget;

import '../../adaptive/adaptive_types.dart' show DeviceClass, WindowClass;
import '../../adaptive/form_factor.dart' show FormFactor;
import '../../focus/focus_group.dart'
    show BandReveal, FocusEntry, FocusGroup, FocusGroupKind;
import '../../focus/reveal_policy.dart' show RevealPolicy;
import '../../tokens/nf_sizes.dart' show NfSizes;
import '../../tokens/nf_tokens.dart' show NfContext;
import '../../tokens/nf_units.dart' show tvPx;
import 'nf_caption_lines.dart' show NfCaptionLines, nfCaptionsHeight;
import 'place_keeping_grid.dart' show LeadGridDelegate, PlaceKeepingGrid;

/// How many columns a TV's grid has on a page of its own (R3-50).
const int _tvColumns = 6;

/// How many it has in a box too narrow for that, as beside the letter grid of a
/// search (plan 3S, Q6).
const int _tvColumnsNarrow = 4;

/// The narrowest a TV's cell is with [_tvColumns]: 96 dp. Under it a title is a
/// few letters from across a room, so the grid has [_tvColumnsNarrow] instead.
const double _tvLeastCell = 96;

/// The least a large window has: as many as an expanded one (R3-50).
const int _largeLeast = 5;

/// The width a large window's grid fits as many cells of as it can: 160 dp
/// (R3-50).
const double _largeCell = 160;

/// How many columns a TV's grid of landscape cards has (plan 3S, S7).
const int _tvLandscapeColumns = 4;

/// The widest a landscape cell is, on a phone and on a larger device (plan
/// 3S, S7).
const double _landscapeCellPhone = 220;
const double _landscapeCell = 340;

/// The fewest columns of a grid whose cells are given a least width.
const int _leastColumns = 4;

/// How many columns a grid's first card lies over where it is a wide one.
const int _leadSpan = 3;

/// The gap between one row and the next off a TV: 16 dp. A TV's is the board's
/// 32 px, the same 16 dp.
const double _rowGap = 16;

/// What [NfPosterGrid.layoutOf] works out: how many columns, how wide a cell
/// is, and how high a row.
typedef _Layout = ({int columns, double cellWidth, double rowExtent});

/// The grid's columns, its rows' extent and its gaps, with how many cells it
/// has: a count that changes lays the grid out again, so its scroll extent
/// follows the count (plan 3B, Task 3B-5).
///
/// Flutter lays a lazy grid out again when a card it has built changes, or
/// when it has built up to its last cell. A count that grows past the cards
/// built, as a page of a grid page lands, changes neither, and would leave the
/// extent where it was until the next scroll: a pager that reads it would find
/// less than there is below.
class _CellsDelegate extends LeadGridDelegate {
  const _CellsDelegate({
    required super.crossAxisCount,
    required super.mainAxisExtent,
    required super.mainAxisSpacing,
    required super.crossAxisSpacing,
    required super.leadSpan,
    required this.cellCount,
  });

  /// How many cells the grid has.
  final int cellCount;

  @override
  bool shouldRelayout(covariant LeadGridDelegate oldDelegate) =>
      super.shouldRelayout(oldDelegate) ||
      oldDelegate is! _CellsDelegate ||
      oldDelegate.cellCount != cellCount;
}

/// The grid's cells: [count] cards, as the caller's builder gives them at the
/// cell width of [layout] (plan 3E, Ruling 3E-9; the 3B-5 review's M6).
///
/// The grid makes one whenever it builds its cells. A new one builds again
/// every cell the grid holds, as a builder may give another card at an index,
/// unless the grid was given a [generation] that stays the same: then the grid
/// keeps the cells it has built while its [layout] is the same and its count
/// only grows, as when a page of a grid page lands, and builds only the cells
/// it has not. A new generation or none, a count that shrinks, or another
/// layout builds them all again: a card is built for its cell's width, and on
/// a TV row 1's cards are put in a band of their own.
class _Cells extends SliverChildBuilderDelegate {
  _Cells(
    super.builder, {
    required this.count,
    required this.generation,
    required this.layout,
    required this.tv,
  }) : super(childCount: count, addAutomaticKeepAlives: false);

  /// How many cells the grid has.
  final int count;

  /// The grid's generation, or null for none.
  final int? generation;

  /// The layout the cells are built for.
  final _Layout layout;

  /// Whether the grid is on a TV, whose row 1 keeps the page at its top.
  final bool tv;

  @override
  bool shouldRebuild(covariant SliverChildBuilderDelegate oldDelegate) =>
      generation == null ||
      oldDelegate is! _Cells ||
      oldDelegate.generation != generation ||
      oldDelegate.layout != layout ||
      oldDelegate.tv != tv ||
      count < oldDelegate.count;
}

/// The poster grid of a View all page, a catalog or a search's results: whole
/// columns of posters, each as wide as its column, in rows of one extent
/// (R3-50, TVN-06).
///
/// It is a sliver: it goes in a `CustomScrollView`, under the page's header
/// and above whatever follows it.
///
/// ## Layout
///
/// The grid takes the whole width of its sliver and pads itself by
/// `NfSpacing.gutter` at each side, so its first column starts on the gutter
/// and its last ends on the gutter at the other side, on the left in
/// left-to-right and on the right in right-to-left. [layoutOf] gives what the
/// grid lays out for a width, from the device and the window class:
///
/// - **The columns:** 3 in a compact window, 4 in a medium one, 5 in an
///   expanded one, and in a large one as many 160 dp cells as fit, at least 5.
///   A TV has 6, and 4 in a box where each of six would be under 96 dp wide,
///   as in the results column beside a search's letter grid (plan 3S, Q6).
/// - **The cell's width:** the width inside the gutters, less the gaps between
///   the columns (`NfSizes.railGapPoster`, 10 dp on a phone, 14 on a tablet
///   and 16 on a desktop and a TV), shared by the columns.
/// - **The row's extent:** the cell's 2:3 art, `NfSizes.captionGap`, the
///   title's `label` line, two of them off a TV, and, with two [captionLines],
///   the subtitle's `caption` line, each at the page's text scale in whole dp
///   (`scaledLineHeight`), so a card fits at 200 % text and all have one height.
///   The rows are 16 dp apart.
///
/// Every extent is known before a card is built, and none is measured, so the
/// grid's scroll extent is final at its first layout.
///
/// When its columns or its rows' height change, as in a window made wider or on
/// a phone that is turned, the first poster of the first whole row in view stays
/// where it is, and a window dragged back ends where it began.
///
/// ### Landscape cards
///
/// A [landscape] grid is of 16:9 cards (CARD-02; plan 3S): `NfWideCard(width:
/// cellWidth)`. Its cells are at most 220 dp wide on a phone and 340 on a
/// larger device, in as few columns as that takes, and a TV has 4. The gap
/// between its columns is a wide rail's (`NfSizes.railGapWide`), and its art
/// 9/16 of the cell's width high. All else here is the same for both.
///
/// ### Cells like a row's
///
/// Given a [leastCell], the width of a rail's poster, a grid off a TV has as many
/// columns as fit with no cell narrower than that, and 4 at the least: its posters
/// are about as large as a row's beside it, and a wider window has more of them.
///
/// ### A wide first card
///
/// Given a [lead], the first card lies over the first three columns, as wide as
/// they are with their gaps, and its art as high as the posters'. The arrows, the
/// place kept in a window made wider and a jump back to a remembered card all count
/// with it. A grid of fewer than four columns has none, and its first card is
/// [itemBuilder]'s.
///
/// ## Cells
///
/// [itemBuilder] builds the card at an index for a cell's width: an
/// `NfPosterCard(width: cellWidth)`, whose art then fills the cell's width at
/// 2:3 with its captions under it. Its stop is the caller's, as a grid builds
/// the caller's card and can add nothing to it: `'<id>.<index>'`, with
/// `order` the index, so a card built again after the grid scrolls back keeps
/// its place among the grid's stops, and the ids are unique on the route.
///
/// Every card the grid builds is under an `NfCaptionLines` of its
/// [captionLines], which the card reads (Ruling 3C-34): with one line, a card
/// draws its title alone, with no subtitle and no hover line.
///
/// The grid builds its cards lazily, as the scroll view lays them out, and
/// keeps none alive: a card that scrolls out of what the scroll view lays out
/// is let go. Each cell is drawn into its own layer by the grid's own
/// `RepaintBoundary`, so a card that changes repaints alone. A scroll builds
/// the cards it brings in and builds no card again: the grid is laid out anew
/// on every frame of a scroll, and it keeps what it built while its layout is
/// the same.
///
/// Each build of the grid builds the cards it holds again, as a builder may
/// give another card at an index, unless the caller gives a [generation]: the
/// grid then keeps them while it stays the same, the layout is the same and
/// [itemCount] only grows, as when a page of a grid page lands, and builds
/// only the cells it has not built (plan 3E, Ruling 3E-9). A count that
/// changes lays the grid out again in its frame either way.
///
/// ## Focus
///
/// The grid is one `FocusGroup` of the grid kind under its [id]. Left and
/// Right keep to the row of the focused card; Up and Down keep its column and
/// go to the card in the next row whose centre is nearest, so Down onto a
/// short last row takes its last card. The start direction from the first
/// column hands the press to the edge rule, and at the end of a row focus
/// stays. Up from the first row and Down from the last leave the grid for
/// what lies beyond it, as a page's footer under it, else focus stays (plan
/// 3B, Ruling 3B-44). A row the grid has not built yet is no row to it: during
/// a hold, a press can leave the grid before its last row only when three or
/// more presses arrive between two layouts, and then only for a stop below the
/// grid (Ruling 3B-50). Entering the grid lands on the card focused last in it,
/// else on its first card (AA §4.2). A card focused last that the grid has let
/// go of, as a pointer scroll of the page lets it go, comes back: the grid
/// jumps the scroll view that holds it so that the card's row is the first it
/// lays out, as far as the scroll's extent allows, and entry lands on the card
/// once it is built, a frame later (Ruling 3B-31). The jump comes from the
/// layout the grid last laid out with: its start in the scroll view, its
/// columns and its rows' fixed extent.
///
/// The grid places a card's row in the page's scroll when it reveals the
/// card:
///
/// - **On a TV** a row's top goes to the browse keyline 48 dp down (the
///   board's 96 px), and row 1 keeps the page at its top instead, or as near
///   it as shows the row whole inside the safe area
///   (`RevealPolicy.nearPageStart`), so the page's header stays in view while
///   focus is in row 1 (AA §4.2; Ruling 3C-49; plan 3I). Row 1 is the cards of
///   the first [layoutOf] columns' indices, each under a `BandReveal` of its
///   own. The grid is a page's first content under its header, as on View all, a
///   catalog and Bookmarks, where that is the page's top. Under more than a
///   header, as Search's open list of site checks, the page gives way by the
///   least.
/// - **Elsewhere** a row is centred when part of it is out of view.
///
/// Rows 2 on are placed by the grid group's `bandReveal`, which wins over the
/// page's own `reveal` while the grid's group is the outermost group between
/// the page's scrollable and the card. A group put round the grid inside the
/// scroll view takes its place: its own `bandReveal`, else the page's
/// `reveal`, then places rows 2 on. Row 1's own place holds either way, as
/// its `BandReveal` lies inside that group too. The scroll jumps under Reduce
/// Motion and in a run of presses, as every reveal does.
///
/// Both of the grid's policies act in one scrollable alone: the scroll view
/// that holds the grid, the one nearest above it (Ruling 3C-51). A scrollable
/// round that one, a pager round a tab's page say, or a page round a grid's
/// own scroll view, is never moved by them: it places the grid's page by its
/// own group's `reveal`, else centres it when part of it is out of view.
///
/// Nothing animates at rest.
class NfPosterGrid extends StatelessWidget {
  /// A grid `id` of the [itemCount] posters that [itemBuilder] builds, each
  /// with [captionLines] under its art.
  const NfPosterGrid({
    super.key,
    required this.id,
    required this.itemCount,
    required this.itemBuilder,
    this.captionLines = 2,
    this.landscape = false,
    this.generation,
    this.leastCell,
    this.lead,
  }) : assert(itemCount >= 0),
       assert(
         !landscape || (lead == null && leastCell == null),
         'a landscape grid has its own columns, and no wide first card',
       ),
       assert(
         captionLines == 1 || captionLines == 2,
         "a grid's cards draw one caption line or two",
       );

  /// The grid's name: its focus group's id, unique among the groups of its
  /// route, and the prefix of its cards' stops (`'<id>.<index>'`).
  final String id;

  /// How many posters there are.
  final int itemCount;

  /// Builds the card at `index` for a cell `cellWidth` wide: an
  /// `NfPosterCard(width: cellWidth)`, or an `NfWideCard(width: cellWidth)`
  /// in a [landscape] grid, with `order` the index and the stop
  /// `'<id>.<index>'`.
  final Widget Function(BuildContext context, int index, double cellWidth)
  itemBuilder;

  /// How many caption lines the grid's cards draw, and its rows hold: 2, the
  /// default, the title and the subtitle, or 1, the title alone, with no
  /// subtitle and no hover line (Ruling 3C-34).
  final int captionLines;

  /// Whether the cards are 16:9, not posters: see "Landscape cards".
  final bool landscape;

  /// The generation of the posters, as the caller counts it, or null, the
  /// default, for none: each build of the grid then builds every card it holds
  /// again, as a builder may give another card at an index.
  ///
  /// A grid given one keeps the cards it has built while it stays the same
  /// and [itemCount] only grows, and builds only the cells it has not (plan
  /// 3E, Ruling 3E-9): a card it has built at an index is still that card. A
  /// new one, or a count that shrinks, builds them again, as does a layout of
  /// another width. So the caller moves it whenever a card at an index may
  /// differ: a new list, a change to an item of it, or anything its builder
  /// reads from its own context, as its strings at a locale change, since a
  /// kept card keeps what its builder gave it (Ruling 3E-34). A grid page
  /// moves it at each list that replaces its own (`GridPageState.generation`).
  final int? generation;

  /// The least width of a cell off a TV, or null for the grid's own columns: see
  /// "Cells like a row's".
  final double? leastCell;

  /// Builds the first card where it lies over three columns, `width` wide with art
  /// `height` high, its stop `'<id>.0'` and its order 0; or null for a first card
  /// like the others. See "A wide first card".
  final Widget Function(BuildContext context, double width, double height)?
  lead;

  /// The columns, the cell's width and the row's extent for a grid whose
  /// sliver is [crossAxisExtent] wide, gutters included, on the device of
  /// [context] (R3-50).
  ///
  /// The columns follow the window class of [context]'s form factor: 3
  /// compact, 4 medium, 5 expanded, and large as many 160 dp cells as fit in
  /// the width inside the gutters, at least 5; a TV has 6, or 4 in a narrow
  /// box. The cell's width is that width less the gaps between the columns,
  /// shared by them, and the row holds the cell's 2:3 art, the caption gap and
  /// [captionLines] lines at [context]'s text scale. A [landscape] grid's
  /// columns, gaps and art are those of "Landscape cards". A grid with a
  /// [leastCell] has as many columns of that as fit, off a TV, and 4 at the
  /// least. A width too narrow for the gutters has cells of no width.
  ///
  /// It makes [context] depend on the theme, the form factor and the text
  /// scale, which it reads.
  static ({int columns, double cellWidth, double rowExtent}) layoutOf(
    BuildContext context,
    double crossAxisExtent, {
    int captionLines = 2,
    bool landscape = false,
    double? leastCell,
  }) {
    assert(
      captionLines == 1 || captionLines == 2,
      "a grid's cards draw one caption line or two",
    );
    final tokens = context.nf;
    final sizes = tokens.sizes;
    final gap = _columnGapOf(sizes, landscape);
    final inner = math.max(0.0, crossAxisExtent - 2 * tokens.spacing.gutter);
    final columns = landscape
        ? switch (tokens.device) {
            DeviceClass.tv => _tvLandscapeColumns,
            DeviceClass.phone => _columnsFor(inner, gap, _landscapeCellPhone),
            _ => _columnsFor(inner, gap, _landscapeCell),
          }
        : tokens.device == DeviceClass.tv
        ? (inner - (_tvColumns - 1) * gap) / _tvColumns < _tvLeastCell
              ? _tvColumnsNarrow
              : _tvColumns
        : leastCell != null
        ? math.max(_leastColumns, ((inner + gap) / (leastCell + gap)).floor())
        : switch (FormFactor.of(context).window) {
            WindowClass.compact => 3,
            WindowClass.medium => 4,
            WindowClass.expanded => 5,
            WindowClass.large => math.max(
              _largeLeast,
              ((inner + gap) / (_largeCell + gap)).floor(),
            ),
          };
    // As the grid's delegate shares the room among its columns, so the width
    // a card is given is the cell's to the last bit.
    final cellWidth = math.max(0.0, (inner - (columns - 1) * gap) / columns);
    final scaler = MediaQuery.textScalerOf(context);
    final rowExtent =
        cellWidth * (landscape ? 9 / 16 : 1.5) +
        sizes.captionGap +
        nfCaptionsHeight(tokens, scaler, captionLines);
    return (columns: columns, cellWidth: cellWidth, rowExtent: rowExtent);
  }

  /// The fewest columns, [gap] apart, that share [inner] with none of them
  /// wider than [most].
  static int _columnsFor(double inner, double gap, double most) =>
      ((inner + gap) / (most + gap)).ceil();

  /// The gap between two columns: a rail's of the same cards.
  static double _columnGapOf(NfSizes sizes, bool landscape) =>
      landscape ? sizes.railGapWide : sizes.railGapPoster;

  @override
  Widget build(BuildContext context) {
    final tv = context.nf.device == DeviceClass.tv;
    // The layout builder runs whenever the sliver's constraints change, as
    // they do on every frame of a scroll. It hands back the very sliver it
    // built while the layout is the same, so a scroll rebuilds no card: a new
    // builder delegate would build every card in view again.
    _Layout? builtFor;
    Widget? built;
    // Where the grid starts in the scroll view that holds it, as it was last
    // laid out: with `builtFor`, what a jump back to a remembered card reads
    // (Ruling 3B-31).
    double? start;
    // Every card the grid builds is under its caption lines, which the card
    // reads, as the grid builds the caller's card and can pass it nothing: one
    // scope for the grid, and not an element more for each card (Ruling
    // 3C-34).
    return NfCaptionLines(
      lines: captionLines,
      child: FocusGroup(
        id: id,
        kind: FocusGroupKind.grid,
        entry: FocusEntry.remembered,
        // The grid wraps a sliver of the page's scroll view, so it places its
        // own band there: a group's `reveal` would place the bands of a
        // scrollable inside it, and there is none. On a TV this places rows 2
        // on, and the cards of row 1 declare a place of their own (`_cells`).
        bandReveal: tv
            ? RevealPolicy.browseKeyline(tvPx(96))
            : const RevealPolicy.centreIfClipped(),
        revealOrder: (order) => _jumpToRow(
          context,
          order,
          start,
          builtFor,
          rowGap: _rowGapOf(tv),
          count: itemCount,
          shift: builtFor == null ? 0 : _spanOf(builtFor!) - 1,
        ),
        child: SliverLayoutBuilder(
          builder: (context, constraints) {
            start = constraints.precedingScrollExtent;
            final layout = layoutOf(
              context,
              constraints.crossAxisExtent,
              captionLines: captionLines,
              landscape: landscape,
              leastCell: leastCell,
            );
            if (built == null || layout != builtFor) {
              builtFor = layout;
              built = _cells(context, layout);
            }
            return built!;
          },
        ),
      ),
    );
  }

  /// How many columns of [layout] the first card lies over.
  int _spanOf(_Layout layout) =>
      lead != null && layout.columns >= _leastColumns ? _leadSpan : 1;

  /// The gap between one row and the next: the board's 32 px on a TV, and
  /// 16 dp elsewhere, the same 16 dp.
  static double _rowGapOf(bool tv) => tv ? tvPx(32) : _rowGap;

  /// Jumps the scroll view that holds the grid, the scrollable nearest above
  /// [context], so that the row of the card at [order] is the first it lays
  /// out: the grid's [start] in that scroll view and the rows of [layout]
  /// before it, each its extent and [rowGap], clamped to the scroll's extent
  /// (Ruling 3B-31). Past a wide first card every card lies [shift] places
  /// further on. The grid's group asks it when it is entered on a
  /// remembered card that the grid has let go of.
  ///
  /// It reads what the grid last laid out with, and does nothing before the
  /// grid has been laid out, or once it has left the tree. An order at or
  /// past [count], as a card remembered before the grid was cut, brings
  /// nothing back: the page stays where it is, and the entry falls back to
  /// the grid's first card (Ruling 3B-38).
  static void _jumpToRow(
    BuildContext context,
    int order,
    double? start,
    _Layout? layout, {
    required double rowGap,
    required int count,
    required int shift,
  }) {
    if (order >= count || start == null || layout == null) return;
    if (!context.mounted) return;
    final scrollable = context.findAncestorStateOfType<ScrollableState>();
    if (scrollable == null) return;
    final position = scrollable.position;
    if (!position.hasContentDimensions) return;
    final row = order == 0 ? 0 : (order + shift) ~/ layout.columns;
    position.jumpTo(
      clampDouble(
        start + row * (layout.rowExtent + rowGap),
        position.minScrollExtent,
        position.maxScrollExtent,
      ),
    );
  }

  /// The cells of [layout], inside the gutters: [itemCount] of them, none in a
  /// grid too narrow for a cell.
  Widget _cells(BuildContext context, _Layout layout) {
    final tokens = context.nf;
    final tv = tokens.device == DeviceClass.tv;
    final cellWidth = layout.cellWidth;
    final columns = layout.columns;
    final gap = _columnGapOf(tokens.sizes, landscape);
    final span = _spanOf(layout);
    return SliverPadding(
      padding: EdgeInsetsDirectional.symmetric(
        horizontal: tokens.spacing.gutter,
      ),
      sliver: PlaceKeepingGrid(
        gridDelegate: _CellsDelegate(
          crossAxisCount: columns,
          mainAxisExtent: layout.rowExtent,
          mainAxisSpacing: _rowGapOf(tv),
          crossAxisSpacing: gap,
          leadSpan: span,
          cellCount: cellWidth > 0 ? itemCount : 0,
        ),
        // A card that scrolls out of what the scroll view lays out is let go,
        // as the delegate adds no keep-alive: on a 1 GB TV each holds a
        // decoded poster.
        delegate: _Cells(
          (context, index) {
            final card = index == 0 && span > 1
                ? lead!(
                    context,
                    span * cellWidth + (span - 1) * gap,
                    cellWidth * 1.5,
                  )
                : itemBuilder(context, index, cellWidth);
            // On a TV a card of row 1 keeps the page at its top, or as near it
            // as shows the row whole inside the safe area, 54 px (AA §4.2;
            // Ruling 3C-49). Row 1 is the indices of the first columns, never the
            // first cards built: a lazy grid scrolled far down holds none of
            // row 1's.
            return tv && index <= columns - span
                ? BandReveal(
                    policy: RevealPolicy.nearPageStart(tvPx(54), stays: false),
                    child: card,
                  )
                : card;
          },
          count: cellWidth > 0 ? itemCount : 0,
          generation: generation,
          layout: layout,
          tv: tv,
        ),
      ),
    );
  }
}
