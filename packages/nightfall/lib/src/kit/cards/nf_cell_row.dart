import 'dart:async' show unawaited;
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show clampDouble, immutable;
import 'package:flutter/gestures.dart' show PointerEnterEvent, PointerExitEvent;
import 'package:flutter/painting.dart' show EdgeInsetsDirectional;
import 'package:flutter/rendering.dart'
    show ItemExtentBuilder, ScrollCacheExtent;
import 'package:flutter/scheduler.dart' show SchedulerBinding;
import 'package:flutter/widgets.dart'
    show
        Axis,
        BuildContext,
        Clip,
        ExcludeFocus,
        FocusHighlightMode,
        FocusManager,
        IndexedWidgetBuilder,
        ListView,
        MediaQuery,
        MouseRegion,
        NotificationListener,
        Orientation,
        PageStorageKey,
        Padding,
        PositionedDirectional,
        ScrollController,
        ScrollMetricsNotification,
        SizedBox,
        SliverChildBuilderDelegate,
        Stack,
        State,
        StatefulWidget,
        ValueKey,
        Widget;
import 'package:material_ui/material_ui.dart' show MaterialLocalizations;

import '../../adaptive/adaptive_types.dart' show DeviceClass;
import '../../focus/focus_engine.dart' show focusRegistryOf;
import '../../focus/focus_group.dart'
    show FocusEntry, FocusGroup, FocusGroupKind;
import '../../focus/reveal_policy.dart' show RevealPolicy;
import '../../semantics/list_count.dart' show kNoListCount;
import '../../tokens/nf_motion.dart' show NfMotion;
import '../../tokens/nf_tokens.dart' show NfContext;
import '../controls/nf_icon_button.dart' show NfIconButton, NfIconButtonStyle;
import '../icons/nf_icons.dart' show NfIcons;

/// The key of the arrow that scrolls the row back, towards its start.
const ValueKey<String> _arrowStartKey = ValueKey<String>('nf.arrowStart');

/// The key of the arrow that scrolls the row on, towards its end.
const ValueKey<String> _arrowEndKey = ValueKey<String>('nf.arrowEnd');

/// Where a TV row keeps its focused card: the card's leading edge on a line
/// 30 % of the way into the row's whole view, its inset included (TVN-07; Task
/// 3F-13c). Off a TV the focus engine centres the card instead (1D-10).
const double _focusLine = 0.30;

/// How far the edge of an arrow's disc lies inside the edge of the row, past
/// the row's inset (KC-ARROWS): 8 dp.
const double _arrowInset = 8;

/// One horizontal row of cells that are all of one size, whatever they show: a
/// title's cast, its trailers, its seasons, the cards of its sources. It scrolls
/// from one edge of the page to the other and builds its cells as they come into
/// view.
///
/// It is the row of an `NfRail` by itself. Of posters and 16:9 cards under a
/// title make an `NfRail`, which sizes them and knows its height before its data.
/// Take this for cells of any other size, or where something else than a
/// section's header stands over them.
///
/// ```dart
/// NfCellRow(
///   id: 'title-seasons',
///   itemCount: seasons.length,
///   cellWidth: 140,
///   height: 210 + captionHeight,
///   gap: 16,
///   arrowsOn: 210,
///   itemBuilder: (context, i) => SeasonTile(
///     seasons[i],
///     stopId: 'title-seasons.$i',
///     order: i,
///   ),
/// )
/// ```
///
/// ## Where its cells lie
///
/// The row takes the width it is given, which is the page's, and is [height]
/// high. A cell is given just [cellWidth] and [height], and [gap] lies between
/// two of them. The first one starts, and the last one ends, on the page's
/// gutter, inside [inset]; a cell that scrolls on is drawn as far as the row's
/// own edge. So the row belongs outside its page's padding. It runs from right to
/// left where people read that way.
///
/// Nothing clips at its top and foot: a focus ring round a cell, 5 dp, is drawn
/// past the row, and whoever places the row leaves the room.
///
/// ## What builds a cell
///
/// [itemBuilder] is called for the cells in view and one more past each edge. A
/// cell further away is let go, with its state and its picture, so what a cell
/// must not forget is kept outside it. Each build of the row builds its cells
/// again, unless it has a [generation]. The row keeps how far it is scrolled in
/// its route's page storage, by its [id]: a page that lets go of the row and
/// builds it anew has it where it was.
///
/// ## Focus
///
/// The row is a `FocusGroup` of the row kind by its [id]. **A cell is a stop when
/// it makes itself one,** as an `NfInteractive` with a `stopId` does:
/// - its `stopId` begins with the row's [id], since a stop's id is one of a kind
///   on its route;
/// - its `order` is its index. The row builds cells in the order they come into
///   view, and only the index says where one belongs.
///
/// Left and Right then walk the cells. Whoever comes back to the row finds the
/// cell that was focused last, also one that the row has let go, and else the
/// first. On a TV the row scrolls under the focus, which stays 30 % of the way
/// in; a keyboard's focus goes to the middle.
///
/// A row whose cells aren't stops is none for the keys either: the arrows and Tab
/// go past it.
///
/// ## A pointer's arrows
///
/// While a mouse is over the row, a round arrow stands at each side it can scroll
/// to, in the middle of the cells' top [arrowsOn], and scrolls it by what is in
/// view less one cell. A TV has none, and neither has a phone held upright. They
/// are never in the way of the focus. The wheel with Shift, a trackpad and a
/// finger scroll the row as they do any list.
///
/// ## What it doesn't do
///
/// - It has no title, no "View all" and no end tile. A header goes over it.
/// - It doesn't measure its cells. [height] has to hold the tallest at the text
///   scale the page has: `scaledLineHeight` says how high a line is. A cell that
///   is higher overflows.
/// - It has no most: it shows all of [itemCount], and builds what is in view.
/// - It has no state for a row that loads, is empty or failed. With no cells it
///   still is [height] high, so leave it out.
/// - It gives a cell no look, no ring, no name for a screen reader.
class NfCellRow extends StatefulWidget {
  /// A row of [itemCount] cells, each [cellWidth] wide and [height] high, [gap]
  /// apart.
  const NfCellRow({
    super.key,
    required this.id,
    required this.itemCount,
    required this.itemBuilder,
    required this.cellWidth,
    required this.height,
    required this.gap,
    this.arrowsOn,
    this.inset = EdgeInsetsDirectional.zero,
    this.generation,
    this.shape,
    this.tail,
    this.leavesAtEnd = false,
  }) : assert(itemCount >= 0),
       assert(cellWidth > 0),
       assert(gap >= 0);

  /// The row's name, the only one of its kind on its route: its focus group's
  /// id, what its cells' stops begin with, and what its scroll offset is kept
  /// under.
  final String id;

  /// How many cells there are.
  final int itemCount;

  /// Builds the cell at an index.
  final IndexedWidgetBuilder itemBuilder;

  /// How wide a cell is, without the gap.
  final double cellWidth;

  /// How high the row is, and each cell.
  final double height;

  /// What lies between two cells.
  final double gap;

  /// How much of a cell's top a pointer's arrows are centred on, a picture over
  /// its captions say, or null for the whole [height].
  final double? arrowsOn;

  /// The page's room at each side before its gutter: a cut in the screen, the
  /// app's navigation. Its top and bottom are not read.
  final EdgeInsetsDirectional inset;

  /// What the cells were made from, as the caller marks it, or null: each build
  /// of the row then builds again every cell it holds.
  ///
  /// While it stays equal and [itemCount] doesn't shrink, the row keeps the cells
  /// it has built. So it has to change with whatever [itemBuilder] reads: the
  /// list, an item in it, the language.
  final Object? generation;

  /// What shape the cells have, or null for a row whose cells never take
  /// another. When it changes, and [cellWidth] and [gap] with it, the row keeps
  /// its place among them in that same frame (`NfRail.art`). Internal to the kit.
  final Object? shape;

  /// A last place that is no cell, as a rail's end tile on a TV, or null.
  /// Internal to the kit, as [NfCellRowTail] is.
  final NfCellRowTail? tail;

  /// Whether the end direction goes on from the last cell to what stands beside
  /// the row (`FocusGroup.leavesAtEnd`), else the focus stays.
  final bool leavesAtEnd;

  @override
  State<NfCellRow> createState() => _NfCellRowState();
}

/// What stands after a row's last cell, at a width of its own: the end tile of an
/// `NfRail` on a TV.
///
/// Internal to the kit: the barrel does not export it.
@immutable
class NfCellRowTail {
  /// A place [width] wide that shows [child].
  const NfCellRowTail({
    required this.width,
    required this.says,
    required this.child,
  });

  /// How wide the place is.
  final double width;

  /// What [child] shows, equal while it shows the same: a row with a
  /// [NfCellRow.generation] builds its places again when it changes.
  final Object says;

  /// What stands there. Its order among the row's stops is the count of cells.
  final Widget child;
}

class _NfCellRowState extends State<NfCellRow> {
  /// The row's scroll: the arrows move it, and read where it is.
  final ScrollController _scroll = ScrollController();

  /// One cell and the gap after it, as the row was last built with: the
  /// extent of every cell's place.
  double _pitch = 0;

  /// The shape the row was last built with, or null before its first build.
  Object? _shape;

  /// How many places the row was last built with: its cells, and the tail after
  /// them.
  int _places = 0;

  /// The extent of each place of the row, made for [_extentsFor], the places
  /// the row was last built with. It is made again whenever they change, its
  /// count of cells among them, and the list lays the row out again in that
  /// frame, so its scroll extent follows its count past the cells it has
  /// built (Ruling 3B-45), as the grid's delegate does for the grid. A build
  /// that changes none of them keeps it, and the list lays nothing out again.
  ItemExtentBuilder? _extents;
  ({int cells, double pitch, double? tail})? _extentsFor;

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  /// Brings the cell at [order] into what the row lays out, with a jump: its
  /// place goes to the start of the row's content, where the first cell's
  /// lies at rest, past the inset and the gutter, or as near as the row's end
  /// allows (Ruling 3B-31). The row's group asks it when it is entered on a
  /// remembered cell that the row has let go of.
  ///
  /// An order past the row's last place, as a cell remembered before the row
  /// was cut, brings nothing back: the row stays where it is, and the entry
  /// falls back to its first cell (Ruling 3B-38).
  void _revealOrder(int order) {
    if (order >= _places || !_scroll.hasClients) return;
    final position = _scroll.position;
    if (!position.hasContentDimensions) return;
    position.jumpTo(math.min(order * _pitch, position.maxScrollExtent));
  }

  /// Moves the row in the frame being built, before its layout, as its cells
  /// take another shape and their pitch goes from [from] to [to], so that what a
  /// person looks at stays ([NfCellRow.shape]). The row is now [length] long, its
  /// padding included, and never goes past its end.
  ///
  /// A correction tells no one, so once the frame is done the row's scroll
  /// listeners hear of the move as of a jump, whose end writes the offset to
  /// the page storage.
  void _keepPlace({
    required double from,
    required double to,
    required double length,
  }) {
    if (!_scroll.hasClients) return;
    final position = _scroll.position;
    if (!position.hasPixels || !position.hasViewportDimension) return;
    final before = position.pixels;
    final focused = _focusedOrder();
    final place = focused == null
        ? before / from * to
        : before + focused * (to - from);
    final end = math.max(0.0, length - position.viewportDimension);
    final by = clampDouble(place, 0, end) - before;
    if (by == 0) return;
    position.correctBy(by);
    SchedulerBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !position.hasPixels) return;
      if (position.isScrollingNotifier.value) return;
      position
        ..didStartScroll()
        ..didUpdateScrollPositionBy(by)
        ..didEndScroll();
    }, debugLabel: 'NfCellRow.keepPlace');
  }

  /// The place in the row of the stop that has focus, a cell's or the
  /// tail's; or, while focus shows elsewhere, of the one it comes back to, as
  /// when a menu or a page over the row closes. Null when it is none of the
  /// row's.
  int? _focusedOrder() {
    final registry = focusRegistryOf(context);
    if (registry == null) return null;
    final manager = FocusManager.instance;
    final node = manager.primaryFocus;
    final stop = node == null ? null : registry.stopAround(node);
    // The row's own group is told by what it asks of this row. The widget with
    // focus is not looked up from: it may be on its way out in this very frame.
    if (stop?.group?.revealOrder == _revealOrder) return stop?.order;
    if (manager.highlightMode != FocusHighlightMode.traditional) return null;
    return registry.lastStopIn(widget.id, _revealOrder)?.order;
  }

  /// The extent of each place of the row of [places]: each cell's pitch, and
  /// the tail's width after them. The one of the last build while the places are
  /// the same.
  ItemExtentBuilder _extentsOf(
    ({int cells, double pitch, double? tail}) places,
  ) {
    if (places == _extentsFor) return _extents!;
    _extentsFor = places;
    return _extents = (index, _) => index < places.cells
        ? places.pitch
        : index == places.cells
        ? places.tail
        : null;
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.nf;
    final NfCellRow(:id, :gap, :inset, :tail, itemCount: cells) = widget;
    final pitchBefore = _pitch;
    final pitch = _pitch = widget.cellWidth + gap;
    final places = _places = cells + (tail == null ? 0 : 1);
    final gutter = tokens.spacing.gutter;
    // The inset lies inside the view, before the gutter at each side, so the
    // view runs the row's width and a cell scrolled under the inset is drawn on
    // to its edge: the list draws a cell only while it crosses the view (Task
    // 3F-13c). The last cell's gap is in its place, so the end padding is the
    // inset and the gutter less the gap: the last cell ends on them, as the tail
    // does.
    final padding = EdgeInsetsDirectional.only(
      start: inset.start + gutter,
      end: tail != null
          ? inset.end + gutter
          : math.max(0.0, inset.end + gutter - gap),
    );
    final shapeBefore = _shape;
    _shape = widget.shape;
    if (shapeBefore != null && shapeBefore != widget.shape) {
      _keepPlace(
        from: pitchBefore,
        to: pitch,
        length: padding.horizontal + cells * pitch + (tail?.width ?? 0),
      );
    }
    Widget row = FocusGroup(
      id: id,
      kind: FocusGroupKind.row,
      entry: FocusEntry.remembered,
      leavesAtEnd: widget.leavesAtEnd,
      reveal: const RevealPolicy.focusLine(_focusLine),
      // A remembered cell the row has let go of comes back by its place's
      // fixed extent, and entry lands on it (Ruling 3B-31).
      revealOrder: _revealOrder,
      child: ListView.custom(
        // The route's page storage keeps the row's offset under the row's id,
        // so a row the page builds anew starts where it was, with its
        // remembered cell mounted for focus to return to (1C Ruling 89).
        key: PageStorageKey<String>('nf.rail.$id'),
        controller: _scroll,
        scrollDirection: Axis.horizontal,
        clipBehavior: Clip.none,
        padding: padding,
        scrollCacheExtent: ScrollCacheExtent.pixels(pitch),
        semanticChildCount: kNoListCount,
        itemExtentBuilder: _extentsOf((
          cells: cells,
          pitch: pitch,
          tail: tail?.width,
        )),
        childrenDelegate: _RowPlaces(
          (context, index) => index < cells
              ? Padding(
                  padding: EdgeInsetsDirectional.only(end: gap),
                  child: widget.itemBuilder(context, index),
                )
              : tail!.child,
          places: places,
          generation: widget.generation,
          count: cells,
          gap: gap,
          tail: tail?.says,
        ),
      ),
    );
    // A pointer's arrows: never on a TV, and never on a phone held upright
    // (1C Ruling 90).
    final device = tokens.device;
    final hasArrows = switch (device) {
      DeviceClass.tv => false,
      DeviceClass.phone =>
        MediaQuery.orientationOf(context) == Orientation.landscape,
      DeviceClass.tablet || DeviceClass.desktop => true,
    };
    if (hasArrows) {
      row = _RowArrows(
        scroll: _scroll,
        arrowsOn: widget.arrowsOn ?? widget.height,
        pitch: pitch,
        gutter: gutter,
        inset: inset,
        child: row,
      );
    }
    return SizedBox(height: widget.height, child: row);
  }
}

/// The places of a row: its cells, as the caller's builder gives them, each with
/// the gap after it, and the tail after them (plan 3E, Ruling 3E-9).
///
/// The row makes one at each build. A new one builds again every place the
/// row holds, as a builder may give another cell at an index, unless the row
/// was given a [generation] that stays the same: then the row keeps the
/// places it has built while [count] only grows, and builds only those it has
/// not. It builds them all again for a new generation or none, a count that
/// shrinks, another [gap], or a [tail] that says another thing, its place among
/// it: a count that changes moves the tail.
class _RowPlaces extends SliverChildBuilderDelegate {
  _RowPlaces(
    super.builder, {
    required int places,
    required this.generation,
    required this.count,
    required this.gap,
    required this.tail,
  }) : super(childCount: places, addAutomaticKeepAlives: false);

  /// The row's generation, or null for none.
  final Object? generation;

  /// How many cells there are.
  final int count;

  /// The gap after each cell, in its place.
  final double gap;

  /// What the tail says ([NfCellRowTail.says]), or null with none.
  final Object? tail;

  @override
  bool shouldRebuild(covariant SliverChildBuilderDelegate oldDelegate) =>
      generation == null ||
      oldDelegate is! _RowPlaces ||
      oldDelegate.generation != generation ||
      count < oldDelegate.count ||
      gap != oldDelegate.gap ||
      tail != oldDelegate.tail;
}

/// The arrows of a row off a TV (KC-ARROWS), over [child], the row.
///
/// It watches a pointer come into the row and leave it, and while one is over
/// the row it shows an arrow at each side the row can scroll to, from
/// [scroll]. It listens to the scroll only then.
class _RowArrows extends StatefulWidget {
  const _RowArrows({
    required this.scroll,
    required this.arrowsOn,
    required this.pitch,
    required this.gutter,
    required this.inset,
    required this.child,
  });

  /// The row's scroll.
  final ScrollController scroll;

  /// How much of the row's top the arrows are centred on
  /// ([NfCellRow.arrowsOn]).
  final double arrowsOn;

  /// One cell and the gap after it.
  final double pitch;

  /// The page gutter at each side of the row.
  final double gutter;

  /// The row's inset ([NfCellRow.inset]): the arrows sit inside it.
  final EdgeInsetsDirectional inset;

  /// The row.
  final Widget child;

  @override
  State<_RowArrows> createState() => _RowArrowsState();
}

class _RowArrowsState extends State<_RowArrows> {
  /// Whether a pointer is over the row.
  bool _over = false;

  /// Whether the row can scroll back, towards its start.
  bool _back = false;

  /// Whether the row can scroll on, towards its end.
  bool _forward = false;

  @override
  void didUpdateWidget(_RowArrows oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_over && !identical(oldWidget.scroll, widget.scroll)) {
      oldWidget.scroll.removeListener(_measure);
      widget.scroll.addListener(_measure);
    }
  }

  @override
  void dispose() {
    if (_over) widget.scroll.removeListener(_measure);
    super.dispose();
  }

  void _enter(PointerEnterEvent event) {
    if (_over) return;
    widget.scroll.addListener(_measure);
    final (back, forward) = _edges();
    setState(() {
      _over = true;
      _back = back;
      _forward = forward;
    });
  }

  void _exit(PointerExitEvent event) {
    if (!_over) return;
    widget.scroll.removeListener(_measure);
    setState(() => _over = false);
  }

  /// Whether the row can scroll back and on from where it is now.
  (bool, bool) _edges() {
    final scroll = widget.scroll;
    if (!scroll.hasClients) return (false, false);
    final position = scroll.position;
    if (!position.hasPixels || !position.hasContentDimensions) {
      return (false, false);
    }
    return (
      position.pixels > position.minScrollExtent,
      position.pixels < position.maxScrollExtent,
    );
  }

  /// Shows and hides the arrows as the row scrolls to an end and away from it.
  void _measure() {
    final (back, forward) = _edges();
    if (back == _back && forward == _forward) return;
    setState(() {
      _back = back;
      _forward = forward;
    });
  }

  /// A row whose length or view changes under the pointer may reach an end
  /// without scrolling.
  bool _metricsChanged(ScrollMetricsNotification notification) {
    if (_over && notification.depth == 0) _measure();
    return false;
  }

  /// Scrolls the row a page on ([forward]) or back: its view less both insets,
  /// both gutters and one cell with its gap, so the cell at the edge stays in
  /// view, clear of the inset.
  void _page({required bool forward}) {
    final scroll = widget.scroll;
    if (!scroll.hasClients) return;
    final position = scroll.position;
    final inset = widget.inset;
    final step = math.max(
      widget.pitch,
      position.viewportDimension -
          inset.start -
          inset.end -
          2 * widget.gutter -
          widget.pitch,
    );
    final to = clampDouble(
      position.pixels + (forward ? step : -step),
      position.minScrollExtent,
      position.maxScrollExtent,
    );
    if (to == position.pixels) return;
    if (NfMotion.reduced(context)) {
      position.jumpTo(to);
      return;
    }
    final motion = context.nf.motion;
    unawaited(
      position.animateTo(to, duration: motion.enter, curve: motion.enterCurve),
    );
  }

  /// The arrow that scrolls the row on ([forward]) or back.
  Widget _arrow(BuildContext context, {required bool forward}) {
    final sizes = context.nf.sizes;
    final names = MaterialLocalizations.of(context);
    // The icon button's box off a TV: its 48 dp touch target round its disc,
    // which lies 8 dp inside the row's edge past its inset.
    final box = math.max(sizes.touchTarget, sizes.railArrow);
    final inside = _arrowInset - (box - sizes.railArrow) / 2;
    // Each chevron mirrors itself in right-to-left, so each points its way.
    final button = NfIconButton(
      icon: forward ? NfIcons.chevronForward : NfIcons.chevronBack,
      tooltip: forward ? names.nextPageTooltip : names.previousPageTooltip,
      onPressed: () => _page(forward: forward),
      style: NfIconButtonStyle.arrow,
    );
    return PositionedDirectional(
      key: forward ? _arrowEndKey : _arrowStartKey,
      start: forward ? null : widget.inset.start + inside,
      end: forward ? widget.inset.end + inside : null,
      top: widget.arrowsOn / 2 - box / 2,
      // A pointer's affordance: never a stop, and never in the Tab order.
      child: ExcludeFocus(child: button),
    );
  }

  @override
  Widget build(BuildContext context) =>
      NotificationListener<ScrollMetricsNotification>(
        onNotification: _metricsChanged,
        child: MouseRegion(
          // It only watches: what lies behind the row still hears the pointer.
          opaque: false,
          onEnter: _enter,
          onExit: _exit,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              widget.child,
              if (_over && _back) _arrow(context, forward: false),
              if (_over && _forward) _arrow(context, forward: true),
            ],
          ),
        ),
      );
}
