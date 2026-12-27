import 'dart:math' as math;

import 'package:flutter/foundation.dart' show internal, mergeSort;
import 'package:flutter/widgets.dart';

import 'focus_engine.dart' show afterFrameFocus;
import 'focus_group.dart' show FocusEntry, FocusGroupKind, enclosingFocusGroup;
import 'focus_registry.dart';
import 'scroll_reveal.dart' show revealStop;
import 'spatial_geometry.dart';

/// The focus engine's traversal policy: an arrow moves from one focus stop to
/// another through the focus groups of a route, by their order or by where
/// their boxes are.
///
/// `FocusEngine` installs it above the navigator, and every route below gets
/// it: a navigator puts its routes under the policy that applies where it is.
/// Each `FocusGroup` installs the same instance below it. An app never builds
/// one itself.
///
/// A press of an arrow goes the engine's way when the primary focus is a stop
/// or is inside one: the nearest stop up the focus tree, the one the D-pad
/// driver's `focusedStopId` names. Focus moves as that stop, within its route
/// alone, so a dialog's arrows never reach the page behind it:
/// 1. The group the stop is in moves it by its `FocusGroupKind`: by one in its
///    order, or by the band and beam rules among its children. The route's
///    root, which holds what is in no group of the route, moves by the band
///    and beam rules as a panel does.
/// 2. At an edge, the kind says whether focus stays, the edge rule applies, or
///    the press leaves the group; a row-like group that leaves at its end
///    (`FocusGroup.leavesAtEnd`) leaves it there instead of keeping focus, and
///    one in `FocusGroupKind.columns` leaves at both its ends. The
///    edge rule asks the group's `onEdge`, and then that of each group around
///    it, across routes, until one moves focus.
///    At the root's own edges the edge rule asks the groups around the route.
/// 3. A press that leaves a group goes to the group around it, which picks its
///    next child: the one next to the group left, when it is ordered along the
///    press, else the nearest by the band and beam rules. When it has none, the
///    press goes on up.
///    A group that stays over a page (`FocusGroup.staysOver`) comes after all
///    the others that lie that way ([_byGeometry]).
/// 4. A group that a press lands on is entered by its `FocusEntry`. When the
///    stop that entry picks is in a `tabs` group, at any depth, focus lands on
///    the selected stop of the outermost such group instead, while that stop
///    is mounted. A group entered by its memory whose remembered stop is not
///    mounted, and that can bring it back (`FocusGroup.revealOrder`), is asked
///    to: the press is used, and the engine lands the entry on that stop once
///    a frame has mounted it (Ruling 3B-31).
///
/// The press is handled whether focus moves or stays, so the key goes no
/// further: when nothing is found, focus stays where it is. So it does when
/// the stop has no box to measure from: one that a lazy list keeps alive
/// offscreen is revealed, and the next press moves from its box (Ruling
/// 3B-30).
///
/// A press measures only the boxes it compares, each once: the stop's own and
/// those of the children of the groups it searches. A move by order measures
/// none, so the cost of a press does not grow with the page.
///
/// A focus inside no stop moves by Flutter's own search, as it would under
/// [ReadingOrderTraversalPolicy]. One exception: when the focus is on a route's
/// own scope, as it is when the route opened and nothing in it took focus, and
/// the route has stops, an arrow focuses the stop that registered first, or,
/// when that stop is in a `tabs` group, the group's selected stop.
///
/// Tab and Shift+Tab go by Flutter's reading order, group by group. A `tabs`
/// group is one stop in that order, wherever its stops sit inside it: the
/// stop focused in it, else its selected stop, else its remembered stop, else
/// its first. A part of a page with a `FocusTraversalOrder` round it comes
/// before the rest of the page, wherever that has scrolled to. A Tab move is
/// timed as a press of an arrow is, and a key repeat of Tab is part of a run as
/// one of an arrow is, so a held Tab is a run of moves.
///
/// Focus is given through [requestFocusCallback], and the engine's own
/// callback reveals what it focuses. A stop, or a node inside one, is
/// revealed by the engine's rules, which `ScrollReveal` describes: once in
/// each scrollable between the stop and its route, by the groups' reveal
/// policies, gliding on a single press and jumping while the press is part of
/// a run or Reduce Motion is on. A stop focused for a request to enter it
/// ([focus]) is revealed with a jump. Any other node, which Flutter's own
/// search or Tab may focus, is revealed as Flutter reveals it, with the
/// alignment Flutter asks for (1D Ruling 30).
class SpatialTraversalPolicy extends ReadingOrderTraversalPolicy {
  /// A policy over the stops and groups in [_registry], which the engine owns.
  ///
  /// It focuses through [requestFocusCallback] when one is given, and else
  /// through the engine's own, which reveals what it focuses.
  ///
  /// [waitForStop] is the engine's: it leaves an entry waiting for a stop
  /// that a group has been asked to bring back, which the engine lands once
  /// a frame has mounted it ([waitedEntry]). A policy with none brings
  /// nothing back, and enters as it did before (Ruling 3B-31).
  ///
  /// Only nightfall builds one: the engine, once, and its focus groups install
  /// that same instance.
  @internal
  SpatialTraversalPolicy(
    this._registry, {
    TraversalRequestFocusCallback? requestFocusCallback,
    this._waitForStop,
  }) : super(
         requestFocusCallback: requestFocusCallback ?? _revealing(_registry),
       );

  final FocusRegistry _registry;

  /// Leaves an entry waiting for the stop of a group that the group has been
  /// asked to bring back: the group, the stop's id, and whether the press
  /// that entered was Up or Down. The engine's controller gives it.
  final void Function(GroupEntry group, String stopId, bool vertical)?
  _waitForStop;

  /// The boxes of one search among the children of a root or group, and the
  /// children they are the boxes of, filled anew for each search.
  ///
  /// A search is done with them once it has picked a child, before the child
  /// is entered, which may search again.
  final List<Rect> _boxes = <Rect>[];

  final List<FocusMember> _members = <FocusMember>[];

  /// Moves focus from [currentNode] in [direction], or keeps it where it is
  /// when nothing lies that way; see the class documentation.
  ///
  /// True whenever the engine took the press, moved or not. For a focus in no
  /// stop, what Flutter's own search says.
  @override
  bool inDirection(FocusNode currentNode, TraversalDirection direction) =>
      _registry.looksUp ||
      _pressing(() {
        final stop = _registry.stopAround(currentNode);
        if (stop != null) {
          _move(_Press(stop, direction, _textDirectionOf(stop.node)));
        } else if (!_enterRoute(currentNode, direction)) {
          return super.inDirection(currentNode, direction);
        }
        _forgetHistory(currentNode);
        return true;
      });

  /// Moves focus to the next node in Tab order, and times the move as a press:
  /// a Tab that comes less than `kRepeatWindow` after the move before it, or
  /// from a key repeat of Tab, is part of a run.
  @override
  bool next(FocusNode currentNode) =>
      _registry.looksUp || _pressing(() => super.next(currentNode));

  /// Moves focus to the previous node in Tab order, timed as [next] is.
  @override
  bool previous(FocusNode currentNode) =>
      _registry.looksUp || _pressing(() => super.previous(currentNode));

  /// Runs [move], a move by an arrow or by Tab, as a press. Only the
  /// outermost move begins one: Flutter hands a Tab move at the end of a
  /// route's order on to the scope around the route, which moves through this
  /// policy again, and a group's `onEdge` may move focus during a press. A
  /// move made inside another is part of its press, as is a request to enter
  /// a stop made during one (`FocusRegistry.beginEntry`).
  bool _pressing(bool Function() move) {
    if (_registry.pressDepth == 0) _registry.beginPress();
    _registry.pressDepth++;
    try {
      return move();
    } finally {
      _registry.pressDepth--;
    }
  }

  /// Sorts the members of one traversal group for Tab, by Flutter's reading
  /// order, except that a `tabs` group's members sort to its one Tab stop: the
  /// focused one when focus is in the group, else its selected stop, else its
  /// remembered stop, else its first; and that a part of a page with a
  /// `FocusTraversalOrder` round it comes before the rest, in its order, as in
  /// Flutter's `OrderedTraversalPolicy`. A page's pill has one: the page scrolls
  /// under it, and then most of the page starts above it.
  @override
  Iterable<FocusNode> sortDescendants(
    Iterable<FocusNode> descendants,
    FocusNode currentNode,
  ) {
    final tabStop = _tabStop(descendants, currentNode);
    if (tabStop != null) return <FocusNode>[tabStop];
    final read = super.sortDescendants(descendants, currentNode);
    final ordered = <({FocusOrder order, FocusNode node})>[];
    final rest = <FocusNode>[];
    for (final node in read) {
      final context = node.context;
      final order = context == null
          ? null
          : FocusTraversalOrder.maybeOf(context);
      order == null ? rest.add(node) : ordered.add((order: order, node: node));
    }
    if (ordered.isEmpty) return rest;
    // A stable sort: what has the same order keeps its reading order.
    mergeSort(ordered, compare: (a, b) => a.order.compareTo(b.order));
    return [for (final (order: _, :node) in ordered) node, ...rest];
  }

  /// Focuses [stop] for a request to enter it, and reveals it as the policy
  /// reveals a stop it moves to, with a jump.
  ///
  /// The request is an entry of its own (`FocusRegistry.beginEntry`), so its
  /// reveal jumps, and no press that follows is timed against it. A request
  /// made during a press, as a group's `onEdge` makes one, is part of that
  /// press and keeps its pace.
  ///
  /// Internal to nightfall's focus code: the engine's controller and
  /// `InitialFocus` focus through it.
  @internal
  void focus(StopEntry stop) {
    if (_registry.pressDepth == 0) _registry.beginEntry();
    requestFocusCallback(
      stop.node,
      alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
    );
  }

  /// The stop a request to enter [group] lands on, or null when no stop under
  /// the group can take focus. It never names a stop outside the group (1D
  /// Ruling 3).
  ///
  /// With a navigator nested in the group, it is the stop of that navigator's
  /// current route ([_routeEntry]). Without one, or when that route has no stop
  /// that can take focus, it is the group's own entry, by its [FocusEntry]:
  /// with no press to measure from, `nearest` takes the first child. Either
  /// lands on the selected stop of a `tabs` group it falls in (1D Rulings 31
  /// and 36).
  ///
  /// A group's entry by its memory that meets a remembered stop it can bring
  /// back (`FocusGroup.revealOrder`) brings it back and leaves the engine an
  /// entry waiting for it, and this is null (Ruling 3B-31).
  ///
  /// Internal to nightfall's focus code: `FocusEngineController.requestEntry`
  /// asks it.
  @internal
  StopEntry? entryInto(GroupEntry group) {
    for (final root in _registry.currentRoutesIn(group)) {
      final stop = _routeEntry(root);
      if (stop != null) return stop;
    }
    return _entryStop(group, null, bringBack: true);
  }

  /// Enters [group] as a press of [direction] from [from] enters a group whose
  /// entry is `FocusEntry.nearest`, whatever [group]'s own entry, and says
  /// whether the press was used (plan 3T, Rulings 3T-5 and 3T-25).
  ///
  /// The press is built as [inDirection] builds one for a key: from [from]'s
  /// box, with [direction] the screen's side and [from]'s text direction. At
  /// [group]'s own level it takes the child that lies nearest that way, by the
  /// band and beam rules, else the one whose centre lies nearest [from]'s
  /// ([_nearest]), else, with nothing to measure, the first. A child that is
  /// a group is entered by its own rule, as a press enters one ([_ruleStop]),
  /// and the stop lands on the selected stop of a `tabs` group it falls in, up
  /// to [group] ([_landing]). A press of Up or Down never enters a rail.
  ///
  /// The press is used when it focuses that stop, revealed as a press reveals
  /// one, and when a group below, entered by its memory, brings its
  /// remembered stop back and leaves the engine an entry waiting for it
  /// ([_bringBack]). It is not, and focuses nothing, when no stop under
  /// [group] can take focus.
  ///
  /// Outside a press it is an entry of its own (`FocusRegistry.beginEntry`),
  /// begun before it measures, so it measures the boxes where they lie now,
  /// and its reveal jumps. Inside one, as from a group's `onEdge`, it is part
  /// of that press: it reads the press's boxes and keeps its pace.
  ///
  /// Internal to nightfall's focus code:
  /// `FocusEngineController.requestEntryNear` asks it.
  @internal
  bool enterNear(
    GroupEntry group,
    StopEntry from,
    TraversalDirection direction,
  ) {
    if (_registry.pressDepth == 0) _registry.beginEntry();
    final press = _Press(from, direction, _textDirectionOf(from.node));
    final vertical = press.vertical;
    final child = _nearest(press, group) ?? _first(group, vertical);
    final stop = child == null
        ? null
        : _ruleStop(child, press, vertical, bringBack: true);
    // With no stop, the press is used only when a group below brought its
    // remembered stop back, and the entry waits for it.
    if (stop == null) return press.used;
    requestFocusCallback(
      _landing(stop, within: group, vertical: vertical).node,
      alignmentPolicy: _alignmentFor(direction),
    );
    return true;
  }

  /// The stop that an entry which waited for the stop [stopId] of [group]
  /// lands on, once a frame is done (Ruling 3B-31): that stop, when it has
  /// mounted in the group and can take focus, else the group's first child,
  /// entered by its own rule without bringing anything back. Either lands on
  /// the selected stop of a `tabs` group it falls in. [vertical] says whether
  /// the press that entered was Up or Down, which never enters a rail.
  ///
  /// Null when the group has gone or is on a route no longer current, or none
  /// of them can take focus: then nothing is focused.
  ///
  /// Internal to nightfall's focus code: the engine's controller asks it.
  @internal
  StopEntry? waitedEntry(
    GroupEntry group,
    String stopId, {
    required bool vertical,
  }) {
    if (!group.isIn(_registry) || !group.root.isCurrent) return null;
    final stop = group.root.stopWithId(stopId);
    final StopEntry? found;
    if (stop != null &&
        _takesFocus(stop.node) &&
        _isIn(stop, group, vertical: vertical)) {
      found = stop;
    } else {
      final first = _first(group, vertical);
      found = first == null ? null : _ruleStop(first, null, vertical);
    }
    return found == null
        ? null
        : _landing(found, within: group, vertical: vertical);
  }

  /// The stop a request to enter the route of [root] lands on: the route's
  /// last focused stop, else the stop its `InitialFocus` names, else its first
  /// stop, the first of them that is mounted and can take focus, or null. A
  /// stop in a `tabs` group lands on the group's selected stop instead (1D
  /// Ruling 36).
  StopEntry? _routeEntry(RouteRoot root) {
    final stop =
        stopToFocus(root, _registry.memory.lastFocused(root.key)) ??
        stopToFocus(root, _registry.initialStopOf(root.route)) ??
        _firstStop(root);
    return stop == null ? null : landing(stop);
  }

  /// Where an entry of [stop]'s route that picked [stop] lands: the selected
  /// stop of the outermost `tabs` group around [stop] whose selected stop is
  /// mounted in it and can take focus, else [stop] itself (1D Ruling 36).
  ///
  /// Internal to nightfall's focus code: `InitialFocus` lands its route's
  /// last focused stop by it (1D Ruling 43).
  @internal
  StopEntry landing(StopEntry stop) =>
      _landing(stop, within: null, vertical: false);

  /// The stop that takes focus when [loss]'s stop, the stop that had focus,
  /// has been lost; null when no stop of its route can take focus. Its member,
  /// the stop or a group around it that has gone too, is placed among the
  /// children of its root or group ([FocusRegistry.lostFocus]). At that level,
  /// the first of:
  /// 1. the stop now at the member's place, as the order stands now (the next
  ///    one): the member itself while it is still there and can be entered
  ///    again, else, for the lost stop, the stop built anew under its id, else
  ///    the child that took the member's place; or the first after that place
  ///    that can be entered;
  /// 2. the last child before that place that can be entered (the previous
  ///    one);
  /// 3. when the level is a group, the group's entry, by the group's entry
  ///    rule.
  ///
  /// When none of them finds a stop, the level's group, still there with
  /// nothing that can take focus, becomes the member placed among its own root
  /// or group's children, at its own position, and the same three are tried
  /// there; and so on up to the route's root, never outside the route (1D
  /// Ruling 48). The root's children hold every stop of the route, its
  /// `InitialFocus` stop and its first stop among them, so when the root
  /// finds nothing either, no stop of the route can take focus: it returns
  /// null, and Flutter's own landing stands (1D Ruling 49).
  ///
  /// A child that is a stop is focused as it is, as the tab beside a lost tab
  /// is. A child that is a group is entered by its own entry rule, and lands
  /// on the selected stop of a `tabs` group inside it, as any entry does (1D
  /// Ruling 36); so does the group's entry.
  ///
  /// Internal to nightfall's focus code: `FocusRecovery` asks it.
  @internal
  StopEntry? recoveryFor(FocusLoss loss) {
    FocusMember member = loss.member;
    var from = loss.from;
    while (true) {
      final found = _nearPlace(member, from);
      if (found != null) return found;
      // Nothing at this level: up one, from a group still there, to its own
      // root or group, never by the group around it, which may be another
      // route's.
      if (from is! GroupEntry || !from.isIn(_registry)) return null;
      member = from;
      from = from.container;
    }
  }

  /// The first stop found at one level of a recovery: from [member]'s place
  /// among [from]'s children onward, else before it backward, else, when
  /// [from] is a group, the group's entry; null when none can take focus.
  StopEntry? _nearPlace(FocusMember member, FocusContainer from) {
    final place = _registry.placeOf(from, member);
    for (var at = place; at != null; at = at.nextSibling) {
      final entered = _canEnter(at, false) ? _entryStop(at, null) : null;
      if (entered != null) return entered;
    }
    for (
      var at = place == null ? from.lastChild : place.previousSibling;
      at != null;
      at = at.previousSibling
    ) {
      final entered = _canEnter(at, false) ? _entryStop(at, null) : null;
      if (entered != null) return entered;
    }
    if (from is GroupEntry && from.isIn(_registry)) {
      return _entryStop(from, null);
    }
    return null;
  }

  /// The stop registered under [id] on [root] while it can take focus, else
  /// null.
  ///
  /// Internal to nightfall's focus code.
  @internal
  static StopEntry? stopToFocus(RouteRoot? root, String? id) {
    final stop = id == null ? null : root?.stopWithId(id);
    return stop != null && _takesFocus(stop.node) ? stop : null;
  }

  /// The stops of [root] that can take focus, in the order they registered.
  ///
  /// Internal to nightfall's focus code.
  @internal
  static Iterable<StopEntry> stopsToFocus(RouteRoot? root) =>
      root?.stops.where((stop) => _takesFocus(stop.node)) ??
      const <StopEntry>[];

  /// Moves focus from the stop of [press] through the groups around it, from
  /// the innermost out, until a child is found to enter, or an edge keeps focus
  /// where it is or hands the press to the edge rule.
  void _move(_Press press) {
    FocusMember from = press.stop;
    var parent = from.container;
    while (true) {
      if (parent is! GroupEntry) {
        // The route's root, which acts as a panel: the groups around the route
        // take its edges.
        final target = _byGeometry(press, parent, from);
        if (press.used) return;
        if (target != null) {
          _enter(press, target);
        } else {
          _edgeRule(from.group, press.direction);
        }
        return;
      }
      final (target, edge) = _inside(press, parent, from);
      if (press.used) return;
      if (target != null) {
        _enter(press, target);
        return;
      }
      switch (edge) {
        case _Edge.stay:
          return;
        case _Edge.rule:
          _edgeRule(parent, press.direction);
          return;
        case _Edge.leave:
          from = parent;
          parent = parent.container;
      }
    }
  }

  /// The child of [group] that [press] moves to from [from], one of its
  /// children, by the group's kind; and, when there is none, what the group's
  /// edge does with the press.
  (FocusMember?, _Edge) _inside(
    _Press press,
    GroupEntry group,
    FocusMember from,
  ) {
    switch (group.kind) {
      case FocusGroupKind.row ||
          FocusGroupKind.band ||
          FocusGroupKind.tabs ||
          FocusGroupKind.chips:
        if (press.vertical) return (null, _Edge.leave);
        // Rows lie at both its sides, and the press goes on to them.
        final inColumns = _isInColumns(group);
        // At its end a row-like group keeps focus, unless it leaves there
        // for the group around it (plan 3F, Ruling 3F-62).
        return (
          _adjacent(from, press),
          inColumns
              ? _Edge.leave
              : press.forward
              ? (group.leavesAtEnd ? _Edge.leave : _Edge.stay)
              : _Edge.rule,
        );
      case FocusGroupKind.list:
        if (!press.vertical) return (null, _Edge.leave);
        return (_adjacent(from, press), _Edge.leave);
      case FocusGroupKind.columns:
        // By geometry, whose beam is the column, from all of the row: from an
        // action of it a small row beside would lie nearer than the next below.
        return (
          _byGeometry(press, group, from, fromAll: true),
          press.vertical
              ? _Edge.leave
              : press.forward
              ? _Edge.stay
              : _Edge.rule,
        );
      case FocusGroupKind.rail:
        if (!press.vertical) {
          return (null, press.forward ? _Edge.rule : _Edge.stay);
        }
        return (_adjacent(from, press), _Edge.stay);
      case FocusGroupKind.grid:
        if (!press.vertical) {
          return (
            _byGeometry(press, group, from),
            press.forward ? _Edge.stay : _Edge.rule,
          );
        }
        // Up from the first row and Down from the last leave the grid for the
        // group around it, which picks what lies beyond by its own kind, the
        // route's root by geometry. With nothing beyond, the edge rule is
        // asked, and focus stays (plan 3B, Ruling 3B-44).
        return (_byColumn(press, group, from), _Edge.leave);
      case FocusGroupKind.panel:
        return (_byGeometry(press, group, from), _Edge.rule);
    }
  }

  /// Whether [group] is a row of a list in columns.
  static bool _isInColumns(GroupEntry group) => switch (group.container) {
    GroupEntry(kind: FocusGroupKind.columns) => true,
    _ => false,
  };

  /// The sibling next to [from] in the direction of [press], in their order,
  /// that a press can enter; null when there is none.
  static FocusMember? _adjacent(FocusMember from, _Press press) {
    final forward = press.forward;
    for (
      var at = forward ? from.nextSibling : from.previousSibling;
      at != null;
      at = forward ? at.nextSibling : at.previousSibling
    ) {
      if (_canEnter(at, press.vertical)) return at;
    }
    return null;
  }

  /// The child of [parent], other than [from], that lies nearest in the
  /// direction of [press] from its stop, or [fromAll] of [from], by the band and
  /// beam rules; null when there is none.
  ///
  /// One that stays over the page ([GroupEntry.staysOver]) is taken only where no
  /// other lies that way, and by Up only at the page's start ([_lookUp]).
  FocusMember? _byGeometry(
    _Press press,
    FocusContainer parent,
    FocusMember from, {
    bool fromAll = false,
  }) {
    final stop = _sourceOf(press);
    final source = fromAll && stop != null && press.source == null
        ? _registry.boxOf(from) ?? stop
        : stop;
    if (source == null) return null;
    for (final over in const [false, true]) {
      if (!_collect(parent, from, press.vertical, over: over)) continue;
      final picked = pickInDirection(
        source,
        _boxes,
        press.direction,
        textDirection: press.textDirection,
      );
      if (picked == null) continue;
      final member = _members[picked];
      return over && _lookUp(press, source, member, parent, from)
          ? null
          : member;
    }
    return null;
  }

  /// Takes the page up by half a view where [press], an Up from [source] in [parent]
  /// out of [from], found only [over], which stays over the page, and the page isn't
  /// at its start: a row that lies further up than its list builds has no box. The
  /// press is then used, and looks on from where [source] has moved to once the next
  /// frame has laid the page out, until a row is there or the page is at its start.
  ///
  /// Meanwhile no stop has focus: the list may let go of the one that had it, and
  /// focus would then move on by itself ([FocusRecovery]). Every other press waits for
  /// nothing and does nothing ([FocusRegistry.looksUp]): it is a few frames at the most.
  bool _lookUp(
    _Press press,
    Rect source,
    FocusMember over,
    FocusContainer parent,
    FocusMember from,
  ) {
    if (press.direction != TraversalDirection.up) return false;
    final stop = press.stop;
    // A stop that the list has let go of was in this page as the press began.
    final page = _pageOf(over);
    if (page == null ||
        (press.source == null && !identical(page, _pageOf(stop)))) {
      return false;
    }
    final position = page.position;
    final was = position.pixels;
    if (was - position.minScrollExtent < 1) return false;
    press.used = true;
    _registry.looksUp = true;
    if (press.source == null) stop.node.unfocus();
    position.jumpTo(
      math.max(position.minScrollExtent, was - position.viewportDimension / 2),
    );
    afterFrameFocus(() {
      _registry.looksUp = false;
      final focused = FocusManager.instance.primaryFocus;
      if (!page.mounted ||
          !stop.root.isCurrent ||
          (focused != null && _registry.stopAround(focused) != null)) {
        return;
      }
      _pressing(() {
        final on = _Press(
          stop,
          press.direction,
          press.textDirection,
          source: source.translate(0, was - page.position.pixels),
        );
        final target = _byGeometry(
          on,
          parent is GroupEntry && !parent.isIn(_registry) ? stop.root : parent,
          from,
        );
        if (target != null) {
          _enter(on, target);
        } else if (!on.used && identical(_registry.stopOf(stop.node), stop)) {
          focus(stop);
        }
        return true;
      });
    }, requestFrame: true);
    return true;
  }

  /// The scrollable up and down that [member] is in, its page.
  static ScrollableState? _pageOf(FocusMember member) {
    final context = switch (member) {
      StopEntry() => member.node.context,
      GroupEntry() => member.context,
    };
    return context == null || !context.mounted
        ? null
        : Scrollable.maybeOf(context, axis: Axis.vertical);
  }

  /// The child of [grid], other than [from], that a press of Up or Down moves
  /// to: in the next row, the one whose centre is nearest the stop's column.
  FocusMember? _byColumn(_Press press, GroupEntry grid, FocusMember from) {
    final source = _sourceOf(press);
    if (source == null || !_collect(grid, from, true)) return null;
    final picked = pickInColumn(
      source,
      _boxes,
      down: press.direction == TraversalDirection.down,
      textDirection: press.textDirection,
    );
    return picked == null ? null : _members[picked];
  }

  /// The box of the stop of [press], which every search of the press measures
  /// from. When it has none, the press is used, and stays. A stop that is in
  /// the tree with its render object attached, as one a lazy list keeps alive
  /// offscreen is (1D Ruling 54), is revealed first, so the next press moves
  /// from its box. Any other is lost, as before (Ruling 3B-30).
  Rect? _sourceOf(_Press press) {
    if (press.source case final source?) return source;
    final stop = press.stop;
    final box = _registry.boxOf(stop);
    if (box == null) {
      if (_isAttached(stop)) revealStop(_registry, stop);
      press.used = true;
    }
    return box;
  }

  /// Whether [stop]'s control is in the tree, its context mounted and its
  /// render object attached. `revealStop` repeats these guards itself: the
  /// check is here so that [_sourceOf] states the ruling's two cases, the stop
  /// revealed and the stop lost (Ruling 3B-30).
  static bool _isAttached(StopEntry stop) {
    final context = stop.node.context;
    if (context == null || !context.mounted) return false;
    return context.findRenderObject()?.attached ?? false;
  }

  /// Fills [_boxes] and [_members] with the children of [parent], other than
  /// [except], that a press can enter, and that have a box. Says whether there
  /// are any.
  ///
  /// A child that cannot take focus is passed over before it is measured. With [over]
  /// only those that stay over the page are taken, or only those that don't.
  bool _collect(
    FocusContainer parent,
    FocusMember? except,
    bool vertical, {
    bool? over,
  }) {
    _boxes.clear();
    _members.clear();
    for (
      var child = parent.firstChild;
      child != null;
      child = child.nextSibling
    ) {
      if (identical(child, except) || !_canEnter(child, vertical)) continue;
      if (over != null && over != (child is GroupEntry && child.staysOver)) {
        continue;
      }
      final box = _registry.boxOf(child);
      if (box == null) continue;
      _boxes.add(box);
      _members.add(child);
    }
    return _members.isNotEmpty;
  }

  /// Focuses the stop that entering [target] lands on, if there is one. When
  /// the entry waits for a remembered stop it brought back, the press is used
  /// and focuses nothing (Ruling 3B-31).
  void _enter(_Press press, FocusMember target) {
    final stop = _entryStop(target, press, bringBack: true);
    if (stop == null) return;
    requestFocusCallback(
      stop.node,
      alignmentPolicy: _alignmentFor(press.direction),
    );
  }

  /// The stop that entering [member] lands on: [member] itself when it is a
  /// stop, else the stop its group's entry rule picks, a child group being
  /// entered by its own rule in turn, and then, when that stop is in a `tabs`
  /// group, the group's selected stop ([_landing]). Null when none can take
  /// focus.
  ///
  /// [press] is the press that enters it, or null for an entry with no press.
  /// A press of Up or Down never enters a rail.
  ///
  /// With [bringBack], for an arrow or a request to enter, a group entered by
  /// its memory may bring its remembered stop back and leave the engine an
  /// entry waiting for it ([_bringBack]); this is then null. The focus
  /// recovery and Tab's order bring nothing back.
  StopEntry? _entryStop(
    FocusMember member,
    _Press? press, {
    bool bringBack = false,
  }) {
    final vertical = press?.vertical ?? false;
    final stop = _ruleStop(member, press, vertical, bringBack: bringBack);
    if (stop == null || member is! GroupEntry) return stop;
    return _landing(stop, within: member, vertical: vertical);
  }

  /// The stop [member]'s entry rule picks, a child group being entered by its
  /// own rule in turn: [member] itself when it is a stop. Null when none can
  /// take focus, or, with [bringBack], when a group entered by its memory
  /// brought its remembered stop back and the entry waits for it.
  StopEntry? _ruleStop(
    FocusMember member,
    _Press? press,
    bool vertical, {
    bool bringBack = false,
  }) {
    for (FocusMember? at = member; at != null;) {
      switch (at) {
        case StopEntry():
          return at;
        case GroupEntry():
          switch (at.entry) {
            case FocusEntry.first:
              at = _start(at, vertical);
            case FocusEntry.remembered:
              final remembered = _remembered(at, vertical);
              if (remembered != null) return remembered;
              if (bringBack && _bringBack(at, press, vertical)) return null;
              at = _start(at, vertical);
            case FocusEntry.nearest:
              at =
                  (press == null ? null : _nearest(press, at)) ??
                  _start(at, vertical);
            case FocusEntry.sameOrder:
              at =
                  (press == null ? null : _sameOrder(press, at)) ??
                  _start(at, vertical);
          }
      }
    }
    return null;
  }

  /// What an entry of [group] by its first child goes to: the stop the group
  /// names in that child's place ([GroupEntry.entryStopId]), else the child.
  FocusMember? _start(GroupEntry group, bool vertical) =>
      _stopIn(group, group.entryStopId, vertical) ?? _first(group, vertical);

  /// The stop focused last in [group] on its route ([_stopIn]).
  StopEntry? _remembered(GroupEntry group, bool vertical) => _stopIn(
    group,
    _registry.memory.lastStop(group.root.key, group.id),
    vertical,
  );

  /// The stop [id] of [group], while it is mounted in the group and can take
  /// focus, and is in no rail inside it for a press of Up or Down; else null,
  /// as for no id.
  static StopEntry? _stopIn(GroupEntry group, String? id, bool vertical) {
    final stop = id == null ? null : group.root.stopWithId(id);
    if (stop == null || !_takesFocus(stop.node)) return null;
    return _isIn(stop, group, vertical: vertical) ? stop : null;
  }

  /// Brings back [group]'s remembered stop when no stop by its id is
  /// registered, the memory has its order, and the group can bring it back
  /// ([GroupEntry.revealOrder]), and says whether it did (Ruling 3B-31).
  ///
  /// It asks the group to lay the stop's order out, with a jump, and leaves
  /// the engine an entry waiting for the stop, which lands once a frame has
  /// mounted it, else on the group's first ([waitedEntry]). [press], the
  /// press that entered, is used: it moves nothing in its frame, and never
  /// reaches the edge rule.
  ///
  /// A group with no child to enter brings nothing back, as a list whose
  /// content is still loading: a request to enter it waits for that content,
  /// as for any group, and its entry then brings the stop back (Ruling
  /// 3B-38). A press never enters such a group.
  bool _bringBack(GroupEntry group, _Press? press, bool vertical) {
    final reveal = group.revealOrder;
    final wait = _waitForStop;
    if (reveal == null || wait == null) return false;
    final memory = _registry.memory;
    final key = group.root.key;
    final id = memory.lastStop(key, group.id);
    if (id == null || group.root.stopWithId(id) != null) return false;
    final order = memory.lastOrder(key, group.id);
    if (order == null || _first(group, vertical) == null) return false;
    press?.used = true;
    reveal(order);
    wait(group, id, vertical);
    return true;
  }

  /// The stop an entry that resolved to [stop] lands on: the selected stop of
  /// the outermost `tabs` group around [stop] whose selected stop is mounted
  /// in it and can take focus, else [stop] itself (1D Rulings 31 and 36).
  ///
  /// It looks at the groups from [stop] up to [within], the group entered,
  /// or up to the route's root when [within] is null, as for a route entered
  /// from its own scope. So a group entered on its remembered or first stop,
  /// and a route entered on its first stop, land on the selected tab when that
  /// stop is in a `tabs` group, as WAI-ARIA's tabs pattern has it.
  StopEntry _landing(
    StopEntry stop, {
    required GroupEntry? within,
    required bool vertical,
  }) {
    StopEntry? landing;
    for (var at = stop.container; at is GroupEntry; at = at.container) {
      if (at.kind == FocusGroupKind.tabs) {
        landing = _selected(at, vertical) ?? landing;
      }
      if (identical(at, within)) break;
    }
    return landing ?? stop;
  }

  /// The selected stop of the `tabs` group [group] ([_stopIn]).
  static StopEntry? _selected(GroupEntry group, bool vertical) =>
      _stopIn(group, group.selectedStopId, vertical);

  /// The child of [group] that lies nearest in the direction of [press] from
  /// its stop, by the band and beam rules, else the one whose centre lies
  /// nearest; null when no child can be measured.
  FocusMember? _nearest(_Press press, GroupEntry group) {
    final source = press.source ?? _registry.boxOf(press.stop);
    if (source == null || !_collect(group, null, press.vertical)) return null;
    final picked =
        pickInDirection(
          source,
          _boxes,
          press.direction,
          textDirection: press.textDirection,
        ) ??
        pickNearestCentre(source, _boxes);
    return picked == null ? null : _members[picked];
  }

  /// The child of [group] with the order of the stop of [press], else the last,
  /// of those the press can enter ([FocusEntry.sameOrder]). Null when that stop
  /// has no order, or is not directly in a group beside [group], one group
  /// around both, that is entered the same way, and for a press of Left or Right
  /// between columns: a row there begins with its first.
  FocusMember? _sameOrder(_Press press, GroupEntry group) {
    final order = press.stop.order;
    final from = press.stop.container;
    if (order == null ||
        from is! GroupEntry ||
        // Any other group's orders are places, a toolbar's for one.
        from.entry != FocusEntry.sameOrder ||
        from.container is! GroupEntry ||
        !identical(from.container, group.container)) {
      return null;
    }
    if (!press.vertical && _isInColumns(group)) return null;
    FocusMember? last;
    for (
      var child = group.firstChild;
      child != null;
      child = child.nextSibling
    ) {
      if (!_canEnter(child, press.vertical)) continue;
      if (child.order == order) return child;
      last = child;
    }
    return last;
  }

  /// Asks [group]'s `onEdge`, and then that of each group around it, across
  /// routes, until one says it moved focus. When none does, focus stays.
  void _edgeRule(GroupEntry? group, TraversalDirection direction) {
    for (var at = group; at != null; at = at.group) {
      final onEdge = at.onEdge;
      if (onEdge != null && at.isIn(_registry) && onEdge(direction)) return;
    }
  }

  /// The one node that Tab and Shift+Tab stop on in a `tabs` group, when
  /// [descendants] are the members of one: [currentNode] when the focus is in
  /// the group, else the group's selected stop, else its remembered stop, else
  /// its first. Null when [descendants] are not a `tabs` group's, or the group
  /// has no stop that can take focus.
  ///
  /// Flutter hands a group's policy its members only down to the traversal
  /// groups nested in it, so a stop in a nested group is not among them. The
  /// registry decides instead, and the node returned may sit in a nested
  /// group: Flutter then never reaches the nested groups' own members, and the
  /// `tabs` group stays one stop (1D Ruling 33).
  FocusNode? _tabStop(Iterable<FocusNode> descendants, FocusNode currentNode) {
    if (descendants.isEmpty) return null;
    // The members of one traversal group: a stop directly in the group, or the
    // traversal group of a group inside it, has the group as its nearest.
    final context = descendants.first.context;
    final group = context == null ? null : enclosingFocusGroup(context);
    if (group == null ||
        group.kind != FocusGroupKind.tabs ||
        !group.isIn(_registry)) {
      return null;
    }
    if (_hasFocusIn(group, currentNode)) return currentNode;
    final first = _first(group, false);
    final stop =
        _selected(group, false) ??
        _remembered(group, false) ??
        (first == null ? null : _entryStop(first, null));
    return stop == null
        ? null
        : _landing(stop, within: group, vertical: false).node;
  }

  /// Whether the focus [node] is in [group]: in a stop of the group, at any
  /// depth, or, when it is in no such stop, below the group in the tree.
  bool _hasFocusIn(GroupEntry group, FocusNode node) {
    final stop = _registry.stopAround(node);
    if (stop != null && _isIn(stop, group, vertical: false)) return true;
    final context = node.context;
    for (
      var at = context == null ? null : enclosingFocusGroup(context);
      at != null;
      at = at.group
    ) {
      if (identical(at, group)) return true;
    }
    return false;
  }

  /// When [node] is the own scope of a route that has stops, focuses the first
  /// of them that can take focus, and says whether it did. When that stop is
  /// in a `tabs` group, the group's selected stop takes its place
  /// ([_landing]).
  bool _enterRoute(FocusNode node, TraversalDirection direction) {
    final root = _registry.rootWithScope(node);
    final stop = root == null ? null : _firstStop(root);
    if (stop == null) return false;
    requestFocusCallback(
      landing(stop).node,
      alignmentPolicy: _alignmentFor(direction),
    );
    return true;
  }

  /// The first stop that registered on [root] and can take focus, or null.
  static StopEntry? _firstStop(RouteRoot root) {
    for (var stop = root.first; stop != null; stop = stop.nextInRoot) {
      if (_takesFocus(stop.node)) return stop;
    }
    return null;
  }

  /// Drops the path Flutter's own search remembers in [node]'s scope.
  ///
  /// That search retraces its steps when the direction reverses, from the path
  /// it took. A move the engine made is not on it, and a later press of Flutter's
  /// own would go back along a path that no longer leads where focus is.
  void _forgetHistory(FocusNode node) {
    final scope = node.nearestScope;
    if (scope != null) invalidateScopeData(scope);
  }

  /// The first of [parent]'s children, in their order, that a press can enter;
  /// null when there is none.
  static FocusMember? _first(FocusContainer parent, bool vertical) {
    for (
      var child = parent.firstChild;
      child != null;
      child = child.nextSibling
    ) {
      if (_canEnter(child, vertical)) return child;
    }
    return null;
  }

  /// Whether a press can enter [member]: a stop that can take focus, or a group
  /// with such a stop in it. A press of Up or Down, [vertical], never enters a
  /// rail.
  static bool _canEnter(FocusMember member, bool vertical) => switch (member) {
    StopEntry() => _takesFocus(member.node),
    GroupEntry() =>
      !(vertical && member.kind == FocusGroupKind.rail) &&
          _first(member, vertical) != null,
  };

  /// Whether [stop] is in [group], at any depth, and, for a press of Up or
  /// Down, in no rail inside it.
  static bool _isIn(
    StopEntry stop,
    GroupEntry group, {
    required bool vertical,
  }) {
    for (var at = stop.container; at is GroupEntry; at = at.container) {
      if (identical(at, group)) return true;
      if (vertical && at.kind == FocusGroupKind.rail) return false;
    }
    return false;
  }

  /// Whether [node] is one focus can move to: it is in the focus tree, can
  /// take focus and is not left out of traversal.
  static bool _takesFocus(FocusNode node) =>
      node.parent != null && node.canRequestFocus && !node.skipTraversal;

  /// The text direction where [node] is, which decides the start and the end.
  /// Read without making [node]'s widget depend on it.
  static TextDirection _textDirectionOf(FocusNode node) =>
      node.context
          ?.getInheritedWidgetOfExactType<Directionality>()
          ?.textDirection ??
      TextDirection.ltr;

  /// The engine's own [requestFocusCallback], over [registry].
  ///
  /// It focuses the node, and reveals it: by the engine's rules
  /// ([revealStop]) when it is a stop or is inside one, and else as Flutter's
  /// default callback does, with the alignment and timing asked for.
  static TraversalRequestFocusCallback _revealing(FocusRegistry registry) =>
      (node, {alignmentPolicy, alignment, duration, curve}) {
        final stop = registry.stopAround(node);
        if (stop == null) {
          FocusTraversalPolicy.defaultTraversalRequestFocusCallback(
            node,
            alignmentPolicy: alignmentPolicy,
            alignment: alignment,
            duration: duration,
            curve: curve,
          );
          return;
        }
        node.requestFocus();
        revealStop(registry, stop);
      };

  /// The scroll alignment Flutter's own search asks for in [direction].
  static ScrollPositionAlignmentPolicy _alignmentFor(
    TraversalDirection direction,
  ) => switch (direction) {
    TraversalDirection.up ||
    TraversalDirection.left => ScrollPositionAlignmentPolicy.keepVisibleAtStart,
    TraversalDirection.right ||
    TraversalDirection.down => ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
  };
}

/// What a group's edge does with a press that finds nothing in it.
enum _Edge {
  /// Focus stays where it is.
  stay,

  /// The edge rule: the group's `onEdge`, then those of the groups around it.
  rule,

  /// The press leaves the group for the group around it.
  leave,
}

/// One press of an arrow, from a stop.
final class _Press {
  _Press(this.stop, this.direction, this.textDirection, {this.source})
    : vertical =
          direction == TraversalDirection.up ||
          direction == TraversalDirection.down,
      forward = switch (direction) {
        TraversalDirection.down => true,
        TraversalDirection.up => false,
        TraversalDirection.right => textDirection == TextDirection.ltr,
        TraversalDirection.left => textDirection == TextDirection.rtl,
      };

  /// The stop focus moves from. Every search of the press measures from its
  /// box.
  final StopEntry stop;

  /// Where that box is now, for a press that goes on after the page has moved: a lazy
  /// list may have let go of the stop's place meanwhile. Null for the stop's own box.
  final Rect? source;

  final TraversalDirection direction;

  /// The text direction at the stop, which decides the start and the end.
  final TextDirection textDirection;

  /// Whether the press is Up or Down.
  final bool vertical;

  /// Whether the press goes toward the end of an order: Down, or the end
  /// direction, which is Right in left-to-right text and Left in right-to-left
  /// text.
  final bool forward;

  /// Whether a search found that the stop has no box to measure from: the
  /// press is used, and stays, moving nothing and never reaching the edge
  /// rule. Its stop was revealed when it is kept alive offscreen.
  bool used = false;
}
