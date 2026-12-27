import 'package:flutter/widgets.dart';

import 'focus_engine.dart' show focusPolicyOf, focusRegistryOf;
import 'focus_registry.dart';
import 'reveal_policy.dart';

/// How a press of an arrow moves inside a [FocusGroup], and what happens at
/// its edges.
///
/// Every rule is written in start and end terms: the start is the left in
/// left-to-right text and the right in right-to-left text, as the nearest
/// [Directionality] says. Where a group hands a press to the edge rule, its
/// [FocusGroup.onEdge] is asked, and then that of each group around it; when
/// none of them moves focus, focus stays.
enum FocusGroupKind {
  /// A row of cards, in their order from start to end. The start and end
  /// directions move by one in the order; at the start the edge rule applies,
  /// and at the end focus stays, unless the group leaves at its end
  /// ([FocusGroup.leavesAtEnd]). Up and Down leave the row for the group
  /// around it.
  row,

  /// A grid of cards, placed freely. Left and Right keep to the band of the
  /// focused card. Up and Down keep its column: they go to the card in the next
  /// row whose centre is nearest, so a short last row takes its last card. The
  /// start direction from the first column hands the press to the edge rule,
  /// and at the end of a row focus stays. Up from the first row and Down from
  /// the last leave the grid for the group around it, which takes what lies
  /// beyond, as the footer under a page's grid (plan 3B, Ruling 3B-44); with
  /// nothing there, the edge rule is asked and focus stays. A row a lazy grid
  /// has not built yet is no row to it: during a hold, a press can leave such
  /// a grid before its last row only when three or more presses arrive between
  /// two layouts, and then only for a stop below the grid (Ruling 3B-50).
  grid,

  /// A list, in its order from top to bottom. Up and Down move by one in the
  /// order. Up from the first child, Down from the last, and the start and end
  /// directions leave the list for the group around it.
  list,

  /// The rows of a list in columns beside each other, placed freely, each as
  /// high as it needs. Up and Down keep to the column: they go to the next row in
  /// it, whatever lies nearer beside it, and below the last row of a short column
  /// to the nearest one that lies lower. Up from the top and Down from the end
  /// leave the list for the group around it.
  ///
  /// Left and Right go to the row beside. A row-like group in it ([row], [band],
  /// [tabs] or [chips]) hands the press on at both its ends, so Right goes from a
  /// row's last action to the row in the next column, and Left from a row to the
  /// one before. In the first column the start direction hands the press to the
  /// edge rule, and at the end of the last one focus stays, as in a [row].
  columns,

  /// A band of a page, such as a settings row: as a [row].
  band,

  /// A set of tabs: as a [row] for the arrows. For Tab and Shift+Tab the group
  /// is one stop, wherever its stops sit inside it: Tab enters it on the stop
  /// focused inside it, else on its [FocusGroup.selectedStopId], else on its
  /// remembered stop, else on its first, and the next Tab leaves it. Focus that
  /// enters it from outside by an arrow, or by a request to enter it, lands on
  /// its selected stop too while that stop is mounted, and else goes by its
  /// [FocusGroup.entry], as WAI-ARIA's tabs pattern has it. That holds at any
  /// depth: when entering a group around it, or a route, picks a stop inside
  /// it, its selected stop takes that stop's place, and of nested `tabs`
  /// groups the outermost wins.
  tabs,

  /// A set of chips: as a [row].
  chips,

  /// A navigation rail, in its order from top to bottom. Up and Down move by
  /// one in the order, and at its ends focus stays. The end direction hands
  /// the press to the edge rule, and at the start focus stays. A press of Up
  /// or Down from outside never enters a rail.
  rail,

  /// A panel, placed freely: the band and beam rules move among its children,
  /// and at every edge the edge rule applies, so a press never leaves it by
  /// itself.
  panel,
}

/// Which child a press that enters a [FocusGroup] goes to. A child that is a
/// group is entered by its own rule in turn. A [FocusGroupKind.tabs] group
/// with a mounted [FocusGroup.selectedStopId] is entered on that stop,
/// whatever its rule, and so is a group whose rule picks a stop inside it.
enum FocusEntry {
  /// The group's first child in its order, or the stop it names in its place
  /// ([FocusGroup.entryStopId]).
  first,

  /// The stop focused last in the group on its route, while it is still in
  /// the group, else the first child. A group with a
  /// [FocusGroup.revealOrder] brings that stop back first when its lazy list
  /// has let go of it, and lands on it a frame later.
  remembered,

  /// The child that lies nearest, by the band and beam rules, in the direction
  /// of the press from the stop it came from; when none lies that way, the
  /// child whose centre is nearest that stop's.
  nearest,

  /// For the rows of a list, whose actions line up: the child with the
  /// `order` of the stop the press came from, when that stop is directly in
  /// a group beside this one that is entered the same way, with one group
  /// around both. The orders are names, not places: a row whose only action is
  /// Delete gives it the order that Delete has in the others. When no child of
  /// that order can take focus, the last that can.
  ///
  /// It is the entry of each row, not of the list around them. The first child
  /// for a press from anywhere else or from a stop with no order, for one of Left
  /// or Right in [FocusGroupKind.columns], and for a request to enter.
  sameOrder,
}

/// Groups the focus stops below it, for the focus engine's arrows and for Tab.
///
/// A press of an arrow moves among the children of one group at a time: the
/// stops and groups directly in it. How it moves inside the group, and what
/// happens at its edges, is the group's [kind]. A press that leaves a group is
/// passed to the group around it, which picks its next child: a group ordered
/// along the press takes the child next to the one left; a group placed freely,
/// or the route itself, takes the nearest child by the band and beam rules;
/// when there is none, the press goes up another level. The route itself acts
/// as a [FocusGroupKind.panel]: at its edges the edge rule applies, which asks
/// the groups around the route, such as a shell's group around a navigator. A
/// press never moves into another route by itself.
///
/// A group that a press goes into is entered by its [entry] rule. The focus
/// engine remembers the stop focused last in each group, by the route's key,
/// so a [FocusEntry.remembered] group is entered where focus left it, even
/// when its route has been built anew under the same page key, and, through
/// its [revealOrder], even when its lazy list has let go of that stop.
///
/// The children are in the order of their `order` when they have one, as the
/// cards of a lazily built row do, and else in the order they registered.
///
/// A group's box, which the band and beam rules compare with its siblings', is
/// that of the widget it wraps. A group can wrap a sliver, such as a
/// `SliverGrid` in a `CustomScrollView`: its box is then where the sliver
/// paints, and while the sliver is laid out in the scroll view's cache region
/// but not painted, the part of it laid out there, so the next section is a
/// press away. A group whose top lies under another band says so
/// ([coveredTop]), and its box starts below that.
///
/// A group says where the focus engine scrolls the stops in it into view: its
/// [reveal] places what holds a stop in the scrollables it is the nearest
/// group around, and its [bandReveal] places the group itself in the
/// scrollable around it (`ScrollReveal`).
///
/// A group installs the focus engine's traversal policy below it, so Tab also
/// walks the app group by group. A group needs a `FocusEngine` above it to
/// group anything for the arrows; without one it still groups the stops below
/// it for Tab.
class FocusGroup extends StatefulWidget {
  const FocusGroup({
    super.key,
    required this.id,
    required this.kind,
    this.entry = FocusEntry.remembered,
    this.entryStopId,
    this.reveal,
    this.bandReveal,
    this.order,
    this.onEdge,
    this.selectedStopId,
    this.revealOrder,
    this.leavesAtEnd = false,
    this.coveredTop = 0,
    this.staysOver = false,
    required this.child,
  }) : assert(coveredTop >= 0, 'a covered top is a length');

  /// The group's name: the same on every run and unique among the groups of
  /// one route. The focus memory keeps the group's last stop under it.
  final String id;

  /// How a press moves inside the group and leaves it.
  final FocusGroupKind kind;

  /// Which child a press that enters the group goes to. A
  /// [FocusGroupKind.tabs] group goes to its [selectedStopId] first, while
  /// that stop is mounted.
  final FocusEntry entry;

  /// The id of the stop that takes the place of the group's first child where
  /// [entry] goes to that, while it is mounted in the group and can take focus:
  /// a page's header is entered on its Search though the source stands before it
  /// (plan 3S, decision 13). How a press moves inside the group, and Tab's
  /// order, are as without it. Null, the default, for the first child.
  final String? entryStopId;

  /// Where the focus engine puts the band that holds the focused stop in a
  /// scrollable this group is the nearest group around:
  /// [RevealPolicy.focusLine] for the cards of a TV row,
  /// [RevealPolicy.browseKeyline] for the rows of a browse page.
  ///
  /// The band is the outermost box between the scrollable and the stop that is
  /// no longer than the view, such as the card in a row or the row in a page.
  /// The [bandReveal] of the outermost group between the scrollable and the
  /// stop wins over this, and a [BandReveal] inside that group wins over both,
  /// each only where the scrollable is the one nearest above its own group.
  /// With none of them, a band is centred when part of it is out of view. Off
  /// a TV a focus line centres, and a browse keyline, a page start or a place
  /// near it centres only what is out of view.
  final RevealPolicy? reveal;

  /// Where the focus engine puts this group's own band, in the scrollable
  /// around it, when it reveals a stop in the group: [RevealPolicy.pageStart]
  /// for the header and hero of a browse page, and
  /// [RevealPolicy.nearPageStart] for its first row.
  ///
  /// It acts in one scrollable alone, the one nearest above this group, and
  /// there when this is the outermost group between that scrollable and the
  /// stop. It then wins over the [reveal] of the group around the scrollable.
  /// In a scrollable round that one, a pager round a tab's page say, it does
  /// nothing: that scrollable places the band by the [reveal] of its own
  /// group, else centres it when part of it is out of view (Ruling 3C-51). In
  /// a group longer than the view, the band is a box inside the group, and
  /// this still applies to it, so a [RevealPolicy.pageStart] group still
  /// scrolls back to the start.
  ///
  /// A [BandReveal] between the stop and this group wins over it, in the same
  /// scrollable, for the stops below that: a TV grid's first row declares a
  /// page start, and the rows after it keep the grid's keyline. One above
  /// this group counts for nothing.
  final RevealPolicy? bandReveal;

  /// The group's logical position among the children of the group around it.
  /// Null for a group that has no position of its own.
  final int? order;

  /// Called when a press reaches an edge of this group, or of a group inside
  /// it, that hands the press to the edge rule, with the press's direction.
  ///
  /// It returns true when it moved focus, and the press is done. When it
  /// returns false, the group around this one is asked next; when no group
  /// moves focus, focus stays.
  final bool Function(TraversalDirection direction)? onEdge;

  /// The id of the stop that focus lands on when it enters a
  /// [FocusGroupKind.tabs] group from outside, by Tab, by an arrow or by a
  /// request to enter it, while that stop is mounted in the group: the current
  /// destination of a navigation bar. Other kinds ignore it.
  final String? selectedStopId;

  /// Brings the stop at an order into what this group's lazy list lays out,
  /// with a jump: a row or a grid that lets go of the cards it scrolls far out
  /// of view gives one, worked out from its fixed extents (Ruling 3B-31).
  ///
  /// A [FocusEntry.remembered] group is entered by an arrow, or by a request
  /// to enter it, on its remembered stop. When no stop by that id is mounted,
  /// as when a pointer scroll took it out of what the list lays out, the
  /// group's memory has the stop's order, and the group has a child to enter,
  /// the focus engine calls this with that order and waits for the frame:
  /// - once the frame has mounted the stop, focus lands on it, revealed with
  ///   a jump, as a request to enter a stop is;
  /// - a key that goes down before then drops the entry, as the viewer has
  ///   acted, though a key repeat or a volume key does not;
  /// - a stop still not mounted after that frame gives way to the group's
  ///   first child.
  ///
  /// It brings nothing in for an order past the list's end, as a stop
  /// remembered before the list was cut: the entry then gives way to the
  /// group's first child after the frame (Ruling 3B-38). The landing goes to
  /// the selected stop of a `tabs` group inside this group, but not of one
  /// round it, as an entry from outside otherwise would (1D Ruling 36); no
  /// `tabs` group of the kit or the app holds a lazy list.
  ///
  /// The press that entered moves nothing in its frame, and never reaches the
  /// edge rule. Null, the default, keeps the entry as it was: a remembered
  /// stop that is not mounted gives way to the first child at once.
  final void Function(int order)? revealOrder;

  /// Whether the end direction at the group's end leaves it, for a row-like
  /// group: a [FocusGroupKind.row], [FocusGroupKind.band],
  /// [FocusGroupKind.tabs] or [FocusGroupKind.chips] (plan 3F, Ruling 3F-62).
  ///
  /// When true, a press of the end direction from the group's last child
  /// leaves the group for the group around it, which moves on by its own
  /// kind, as Up and Down leave a row: a band around a set of tabs takes the
  /// child after them, as a screen's header goes from its last segment to the
  /// button beside them. Right to left, the end direction is Left. The start
  /// still hands the press to the edge rule, and the arrows inside the group
  /// move as they did.
  ///
  /// False, the default, keeps focus at the end, as each row-like kind does but
  /// in [FocusGroupKind.columns]. Other kinds ignore it.
  final bool leavesAtEnd;

  /// How much of the group's top another band lies over, in dp: a page's header
  /// over its hero (plan 3S, decision 9). A press compares the group's box
  /// without it. With it the hero would start above the header, so it wouldn't
  /// lie below, and Down from the header would pass it by. 0, the default, for a
  /// group with nothing over it.
  final double coveredTop;

  /// Whether the group stays in its place over a page that scrolls under it: a page's
  /// header, or its pill beside the navigation's.
  ///
  /// It is then often the nearest band above, though rows of the page lie further up.
  /// So an arrow goes to it only when no other group lies that way, and Up only from
  /// the page's start: short of that the page goes up, until a row that its lazy list
  /// hadn't built takes the focus, or until the start is reached. Tab's order is as
  /// without it. False, the default, for a band of the page itself.
  final bool staysOver;

  /// The widgets the group holds.
  final Widget child;

  @override
  State<FocusGroup> createState() => _FocusGroupState();
}

class _FocusGroupState extends State<FocusGroup> {
  late final GroupEntry _entry = GroupEntry(
    id: widget.id,
    kind: widget.kind,
    entry: widget.entry,
    entryStopId: widget.entryStopId,
    order: widget.order,
    onEdge: widget.onEdge,
    selectedStopId: widget.selectedStopId,
    reveal: widget.reveal,
    bandReveal: widget.bandReveal,
    revealOrder: widget.revealOrder,
    leavesAtEnd: widget.leavesAtEnd,
    coveredTop: widget.coveredTop,
    staysOver: widget.staysOver,
  );

  /// The registry of the engine this group is registered with, or null when
  /// there is no engine above it.
  FocusRegistry? _engine;

  /// The route the group registered in, or null when it is in none.
  ModalRoute<Object?>? _route;

  /// The group around this one when it registered, or null.
  GroupEntry? _parent;

  /// The engine's traversal policy, which the group installs below it.
  FocusTraversalPolicy? _enginePolicy;

  /// The policy the group installs when there is no engine.
  ReadingOrderTraversalPolicy? _readingOrder;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // As a stop does, the group registers here, where ModalRoute.of can be
    // read, and again when it is moved under another route, group or engine.
    final engine = focusRegistryOf(context);
    _enginePolicy = focusPolicyOf(context);
    final route = engine == null ? null : ModalRoute.of(context);
    final parent = engine == null ? null : focusGroupOf(context);
    if (identical(engine, _engine) &&
        identical(route, _route) &&
        identical(parent, _parent)) {
      return;
    }
    if (!identical(engine, _engine)) _engine?.releaseGroup(_entry);
    _engine = engine;
    _route = route;
    _parent = parent;
    engine?.registerGroup(
      _entry,
      route: route,
      context: context,
      parent: parent,
    );
  }

  @override
  void didUpdateWidget(FocusGroup oldWidget) {
    super.didUpdateWidget(oldWidget);
    _entry
      ..kind = widget.kind
      ..entry = widget.entry
      ..entryStopId = widget.entryStopId
      ..onEdge = widget.onEdge
      ..selectedStopId = widget.selectedStopId
      ..reveal = widget.reveal
      ..bandReveal = widget.bandReveal
      ..revealOrder = widget.revealOrder
      ..leavesAtEnd = widget.leavesAtEnd
      ..coveredTop = widget.coveredTop
      ..staysOver = widget.staysOver
      ..update(id: widget.id, order: widget.order);
  }

  @override
  void dispose() {
    _engine?.releaseGroup(_entry);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FocusTraversalGroup(
    policy: _enginePolicy ?? (_readingOrder ??= ReadingOrderTraversalPolicy()),
    child: _FocusGroupScope(entry: _entry, child: widget.child),
  );
}

/// Publishes a group to the stops and groups below it.
class _FocusGroupScope extends InheritedWidget {
  const _FocusGroupScope({required this.entry, required super.child});

  final GroupEntry entry;

  // A group keeps one entry for as long as it is in the tree, so a dependent
  // hears only of a different group above it.
  @override
  bool updateShouldNotify(_FocusGroupScope oldWidget) =>
      !identical(entry, oldWidget.entry);
}

/// The nearest group above [context], or null when there is none. It makes
/// [context] depend on that group.
///
/// Internal to nightfall's focus code: a stop and a group register inside it.
GroupEntry? focusGroupOf(BuildContext context) =>
    context.dependOnInheritedWidgetOfExactType<_FocusGroupScope>()?.entry;

/// The nearest group above [context], or null, without making [context]
/// depend on it.
///
/// Internal to nightfall's focus code: the traversal policy finds the group
/// whose members Tab sorts from the context of one of them.
GroupEntry? enclosingFocusGroup(BuildContext context) =>
    context.getInheritedWidgetOfExactType<_FocusGroupScope>()?.entry;

/// Declares where the focus engine puts the band of each stop below it, when
/// it reveals the stop, in place of the [FocusGroup.bandReveal] of the
/// outermost group between the scrollable and the stop: a page start for the
/// cards of a grid's first row on a TV, which keep the page at its top while
/// the rows after them go to the keyline (AA §4.2; plan 3C, Ruling 3C-49).
///
/// It counts in one scrollable alone, the one nearest above the group that
/// holds it, and there only inside the outermost group between that
/// scrollable and the stop (Ruling 3C-51). The nearest one between the stop
/// and that group wins over the group's own `bandReveal`, and after it come
/// the `reveal` of the group round the scrollable and the centring of a
/// clipped band, as before. So it counts for nothing:
/// - in a scrollable round that one, a pager round a tab's page say, which a
///   page start would otherwise turn to its first page;
/// - in a scrollable inside the group that holds it;
/// - above the outermost group, and in a scrollable with no group between it
///   and the stop.
///
/// Off a TV its policy is read as every band policy is: a page start or a
/// keyline centres only what is clipped.
///
/// The engine reads it when it reveals a stop, and nothing depends on it, so
/// it rebuilds nothing.
///
/// Internal to nightfall: the barrel does not export it.
class BandReveal extends InheritedWidget {
  /// Puts the band of each stop below [child] where [policy] says, in the
  /// scrollable nearest above the group that holds this.
  const BandReveal({super.key, required this.policy, required super.child});

  /// Where the band of a stop below goes.
  final RevealPolicy policy;

  @override
  bool updateShouldNotify(BandReveal oldWidget) => policy != oldWidget.policy;
}

/// The policy that the nearest [BandReveal] above [context], a stop's,
/// declares for the scrollable at [scrollableContext], which is being
/// revealed; else null.
///
/// It counts when that scrollable is the one nearest above the group that
/// holds the declaration, and that group is [band], the outermost group
/// between the scrollable and the stop, or a group nested in it (Ruling
/// 3C-51). The holding group's scope is found with no dependency, as is the
/// scrollable above it. With one focus engine the walk from the holder up to
/// [band] always finds it once the scrollable check has passed; it decides
/// only across a second engine, where the chain of groups ends at that
/// engine's edge, and there it keeps a declaration above [band] from counting.
///
/// Internal to nightfall's focus code: the engine's reveal reads it
/// (`revealStop`).
RevealPolicy? declaredBandReveal(
  BuildContext context,
  GroupEntry band,
  BuildContext scrollableContext,
) {
  final declared = context
      .getElementForInheritedWidgetOfExactType<BandReveal>();
  if (declared == null) return null;
  final holder = declared
      .getElementForInheritedWidgetOfExactType<_FocusGroupScope>();
  if (holder == null || !isNearestScrollable(scrollableContext, holder)) {
    return null;
  }
  for (
    GroupEntry? group = (holder.widget as _FocusGroupScope).entry;
    group != null;
    group = group.group
  ) {
    if (identical(group, band)) return (declared.widget as BandReveal).policy;
  }
  return null;
}

/// Whether the scrollable at [scrollableContext] is the one nearest above
/// [context], found with no dependency: the one scrollable in which a band
/// policy of the group at [context] acts, its `bandReveal` or a declaration
/// it holds (Ruling 3C-51).
///
/// Internal to nightfall's focus code: the engine's reveal reads it.
bool isNearestScrollable(
  BuildContext scrollableContext,
  BuildContext context,
) => identical(
  context.findAncestorStateOfType<ScrollableState>()?.context,
  scrollableContext,
);
