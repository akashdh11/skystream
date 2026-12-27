import 'dart:math' as math;

import 'package:clock/clock.dart' show clock;
import 'package:flutter/foundation.dart' show mergeSort;
import 'package:flutter/rendering.dart'
    show RenderSliver, applyGrowthDirectionToAxisDirection;
import 'package:flutter/scheduler.dart' show SchedulerBinding;
import 'package:flutter/widgets.dart';

import 'focus_group.dart' show FocusEntry, FocusGroupKind;
import 'focus_memory.dart';
import 'reveal_policy.dart'
    show RevealPolicy, kFocusRevealDuration, kRepeatWindow;

/// The stops and groups a focus engine knows, by the route each is in, what
/// focus was last on each route, the stop each route's `InitialFocus` names,
/// the stop that has focus as the focus recovery watches it, the state of the
/// press or entry in progress, and how the engine reveals.
///
/// Internal to the engine: a `FocusStop`, a `FocusGroup` and an
/// `InitialFocus` register here, the engine's traversal policy reads it on
/// every press, and `FocusRecovery` asks it whether the stop that had focus
/// has been lost.
///
/// The stops and groups of one route are its root, and the stops and groups
/// that are in no route have one root between them. A root lives while it has
/// a stop or a group. It keeps:
/// - its stops in the order they registered ([RouteRoot.stops]), and an index
///   of them by id;
/// - an index of its groups by id;
/// - its children: the stops and groups at its top, in none of its groups.
///
/// A group keeps its children as well: the stops and groups directly in it. A
/// member's group is the nearest `FocusGroup` around it in the widget tree,
/// which may be in another route, as a shell's group around a navigator is for
/// the stops of the navigator's routes. A member is the child of its group when
/// that group is in its own route, and else a child of its root: a press moves
/// among the children of one root or group at a time, and never into another
/// route. The edge rule follows the groups around a member across routes.
///
/// Children keep their order: those with an `order` by it, then those without
/// in the order they registered, as Flutter's `OrderedTraversalPolicy` puts
/// the nodes it has no order for after the others. A tie keeps the order they
/// registered in.
///
/// A stop's registration belongs to the stop that holds it. Flutter builds a
/// stop that replaces another before it disposes the old one. A new stop that
/// takes the old one's node takes its registration over, in its place in the
/// order, and the old one's release then leaves it alone. A new stop with a
/// node of its own and the old one's id goes in right after the old one, among
/// the root's stops and among the old one's siblings, and has its place once
/// the old one goes. So does a new group with the id of an old one.
final class FocusRegistry {
  /// What focus was last on each route, by the route's key.
  final FocusMemory memory = FocusMemory();

  /// Each route's root, by the route.
  final Expando<RouteRoot> _byRoute = Expando<RouteRoot>('FocusEngine route');

  /// Each root, by its route's own focus scope.
  final Expando<RouteRoot> _byScope = Expando<RouteRoot>('FocusEngine scope');

  /// Each registered stop, by its node.
  final Expando<StopEntry> _byNode = Expando<StopEntry>('FocusEngine stop');

  /// Each root, by its route's key ([FocusMemory.routeKeyOf]). When two live
  /// routes share a page key, the one whose root was made last has it.
  final Map<Object, RouteRoot> _byKey = <Object, RouteRoot>{};

  /// The root of the stops and groups that are in no route.
  RouteRoot? _unrouted;

  /// How many times a member has taken a place among siblings: the place the
  /// last one took.
  int _placed = 0;

  /// [_placed] as the frame in progress began, as far as members with no order
  /// go: one whose place is greater took it in this frame. Brought up to date
  /// after each frame in which a member with no order takes a place
  /// ([_endPlacingFrame]).
  int _placedBeforeFrame = 0;

  /// Whether a member with no order has taken a place in the frame in
  /// progress, so that [_placedBeforeFrame] is brought up to date after it.
  bool _placingFrame = false;

  /// The root of [route]'s stops and groups, or of those in no route when
  /// [route] is null. Null while there are none.
  RouteRoot? rootOf(ModalRoute<Object?>? route) =>
      route == null ? _unrouted : _byRoute[route];

  /// The root of the route whose own focus scope is [node], or null when
  /// [node] is no such scope.
  RouteRoot? rootWithScope(FocusNode node) => _byScope[node];

  /// The root of the route whose key ([FocusMemory.routeKeyOf]) is
  /// [routeKey], or null while that route has no stop or group.
  RouteRoot? rootWithKey(Object routeKey) => _byKey[routeKey];

  /// The stop registered for [node] itself, or null.
  StopEntry? stopOf(FocusNode node) => _byNode[node];

  /// The stop that [node] is, or is inside: the nearest registered stop up the
  /// focus tree from [node]. Null when [node] is in no stop.
  StopEntry? stopAround(FocusNode node) {
    for (FocusNode? at = node; at != null; at = at.parent) {
      final stop = _byNode[at];
      if (stop != null) return stop;
    }
    return null;
  }

  /// The stop that focus comes back to in the group [groupId] whose list brings
  /// a stop back by [revealOrder]: the one focused last on the group's route,
  /// where it is one of the group's own; else null. Where focus is now, in a
  /// menu over the route say, doesn't matter.
  StopEntry? lastStopIn(String groupId, void Function(int order) revealOrder) {
    for (final root in [..._byKey.values, ?_unrouted]) {
      final group = root.groupWithId(groupId);
      if (group == null || group.revealOrder != revealOrder) continue;
      final last = memory.lastFocused(root.key);
      final stop = last == null ? null : root.stopWithId(last);
      return identical(stop?.group, group) ? stop : null;
    }
    return null;
  }

  /// Registers [node] under [id] in the root of [route], for [holder], in the
  /// group [group] at the position [order].
  ///
  /// [context] is inside the route: the first stop of a route finds the route's
  /// own focus scope from it. [group] is the nearest group around the stop, or
  /// null; one registered with another engine counts as none.
  ///
  /// A node that is already registered passes to [holder] and keeps its place
  /// in the order. When [route] is another, it moves to that route's root:
  /// right after a stop that holds the same id there, else at the end. On
  /// another [id], the old one leaves the index; on another [group] or
  /// [order], it moves to its place there.
  void register({
    required FocusNode node,
    required String id,
    required ModalRoute<Object?>? route,
    required BuildContext context,
    required Object holder,
    GroupEntry? group,
    int? order,
  }) {
    final root = _rootFor(route, context);
    final stop = _byNode[node];
    if (stop == null) {
      final added = StopEntry._(node, id, root, holder);
      _byNode[node] = added;
      final predecessor = root._byId[id];
      _addToRoot(added, predecessor);
      _place(added, group, order, predecessor);
      return;
    }
    stop._holder = holder;
    final from = stop._root;
    if (!identical(from, root)) {
      _removeFromRoot(stop);
      stop
        .._id = id
        .._root = root;
      final predecessor = root._byId[id];
      _addToRoot(stop, predecessor);
      _place(stop, group, order, predecessor);
      _dropIfEmpty(from);
      return;
    }
    if (stop._id != id) _rename(stop, id);
    _place(stop, group, order, null);
  }

  /// Moves [holder]'s registration from the node [from] to the node [to], in
  /// place: the stop keeps its root, its group and its place in the order, and
  /// no root is made or dropped on the way. On another [id], the old one leaves
  /// the index; on another [order], it moves to its place among its siblings.
  ///
  /// A stop that is given another node calls this, perhaps in the same frame
  /// as it is moved into another route and before it hears of that route, so
  /// the move in place looks up no route. When [holder] does not hold [from],
  /// or [to] is registered already, it registers [to] as [register] does, and
  /// then lets go of [from]: a root that held only [from] keeps [to] and is
  /// never dropped and made again (Ruling 3B-28).
  void rekey({
    required FocusNode from,
    required FocusNode to,
    required String id,
    required ModalRoute<Object?>? route,
    required BuildContext context,
    required Object holder,
    GroupEntry? group,
    int? order,
  }) {
    final stop = _byNode[from];
    if (stop == null ||
        !identical(stop._holder, holder) ||
        _byNode[to] != null) {
      register(
        node: to,
        id: id,
        route: route,
        context: context,
        holder: holder,
        group: group,
        order: order,
      );
      release(from, holder);
      return;
    }
    _byNode[from] = null;
    _byNode[to] = stop;
    stop._node = to;
    if (stop._id != id) _rename(stop, id);
    _reorder(stop, order);
  }

  /// Takes [node]'s registration away, if [holder] still holds it.
  ///
  /// When the stop is the one watched for the focus recovery ([watchFocus]),
  /// the registry notes the root or group it leaves ([lostFocus]), and the
  /// index it had there ([placeOf]).
  void release(FocusNode node, Object holder) {
    final stop = _byNode[node];
    if (stop == null || !identical(stop._holder, holder)) return;
    _byNode[node] = null;
    final watched = identical(stop, _watched);
    if (watched) _watchedLeft.add(stop.container);
    _leave(stop, named: watched);
    _unlink(stop);
    _removeFromRoot(stop);
    _dropIfEmpty(stop._root);
  }

  /// Registers [group] in the root of [route], inside [parent], the nearest
  /// group around it or null. [context] is the group's own: its render box is
  /// the group's box, and the first member of a route finds the route's own
  /// focus scope from it.
  ///
  /// A group that is already registered moves: to the root of [route] when
  /// that is another, right after a group that holds the same id there, and
  /// into [parent] when that is another. A group registered with another
  /// engine leaves it first.
  void registerGroup(
    GroupEntry group, {
    required ModalRoute<Object?>? route,
    required BuildContext context,
    required GroupEntry? parent,
  }) {
    final other = group._registry;
    if (other != null && !identical(other, this)) other.releaseGroup(group);
    group._context = context;
    final root = _rootFor(route, context);
    final from = group._root;
    if (identical(from, root)) {
      _place(group, parent, group._order, null);
      return;
    }
    if (from != null) {
      from._groups--;
      _unindexGroup(group);
    }
    group
      .._registry = this
      .._root = root;
    root._groups++;
    final predecessor = root._groupsById[group._id];
    root._groupsById[group._id] = group;
    _place(group, parent, group._order, predecessor);
    if (from != null) _dropIfEmpty(from);
  }

  /// Takes [group]'s registration away. A member still in it goes up into its
  /// place: into the group around it, or the root.
  ///
  /// When the group is the last that the watched stop's chain left, the
  /// registry notes the root or group it leaves in turn ([lostFocus]), and the
  /// index it had there ([placeOf]).
  void releaseGroup(GroupEntry group) {
    if (!identical(group._registry, this)) return;
    final root = group._root!;
    // The group the watched stop left, or the one that group left, goes too:
    // the recovery walks up through where it was (1D Ruling 45).
    final watched =
        _watchedLeft.isNotEmpty && identical(_watchedLeft.last, group);
    if (watched) _watchedLeft.add(group.container);
    _leave(group, named: watched);
    for (var child = group._firstChild; child != null;) {
      final next = child._nextSibling;
      _place(child, group._group, child._order, null);
      child = next;
    }
    _unlink(group);
    _unindexGroup(group);
    root._groups--;
    group
      .._registry = null
      .._root = null;
    _dropIfEmpty(root);
  }

  /// Remembers [stop] as the stop focused last on its route, and in each group
  /// around it there. The group the stop is directly in keeps the stop's order
  /// beside its id: an order is a place among one group's children, so the
  /// groups further out keep the id alone (Ruling 3B-31).
  void rememberFocus(StopEntry stop) {
    final key = stop._root.key;
    memory.rememberFocused(key, stop._id);
    for (var at = stop._container; at is GroupEntry; at = at._container) {
      memory.remember(
        key,
        at._id,
        stop._id,
        order: identical(at, stop._container) ? stop._order : null,
      );
    }
  }

  // Requests to enter a route or a group.

  /// The stops the `InitialFocus`es of each route name, by the route, in the
  /// order they registered.
  final Expando<List<_InitialStop>> _initialByRoute =
      Expando<List<_InitialStop>>('FocusEngine initial focus');

  /// The stops the `InitialFocus`es in no route name, in the order they
  /// registered.
  final List<_InitialStop> _initialUnrouted = <_InitialStop>[];

  /// The id of the stop the `InitialFocus` of [route] names, or null when it
  /// has none. A null [route] is no route.
  ///
  /// Of several, the one registered last that does not yield, else the one
  /// registered last: an empty state's yields to the screen's own (1C Ruling
  /// 160).
  String? initialStopOf(ModalRoute<Object?>? route) {
    final initials = _initialsOf(route);
    if (initials == null || initials.isEmpty) return null;
    for (final initial in initials.reversed) {
      if (!initial.yields) return initial.stopId;
    }
    return initials.last.stopId;
  }

  /// The ids of the stops the `InitialFocus`es of [route] name, the route's own
  /// first ([initialStopOf]) and those that yield last. Empty when it has none.
  Iterable<String> initialStopsOf(ModalRoute<Object?>? route) {
    final initials = _initialsOf(route)?.reversed ?? const <_InitialStop>[];
    return [
      for (final initial in initials)
        if (!initial.yields) initial.stopId,
      for (final initial in initials)
        if (initial.yields) initial.stopId,
    ];
  }

  /// Registers [stopId] as the stop the `InitialFocus` of [route] names, for
  /// [holder], or names it anew for a [holder] registered there already. The
  /// one registered last is the route's, unless it [yields] to one that does
  /// not. An `InitialFocus` that replaces another mounts before the old one
  /// goes, so the new one is the route's once the old one is released.
  void registerInitial(
    ModalRoute<Object?>? route,
    String stopId,
    Object holder, {
    bool yields = false,
  }) {
    final initials = _initialsOf(route, create: true)!;
    final initial = _InitialStop(stopId, holder, yields: yields);
    final at = initials.indexWhere((i) => identical(i.holder, holder));
    if (at < 0) {
      initials.add(initial);
    } else {
      initials[at] = initial;
    }
  }

  /// Takes the stop [holder] registered for [route] away. The others
  /// registered there stay: a release never clears what another `InitialFocus`
  /// holds, so the route keeps the screen's own once a nested one goes (1C
  /// Ruling 160).
  void releaseInitial(ModalRoute<Object?>? route, Object holder) {
    _initialsOf(route)?.removeWhere((i) => identical(i.holder, holder));
  }

  List<_InitialStop>? _initialsOf(
    ModalRoute<Object?>? route, {
    bool create = false,
  }) {
    if (route == null) return _initialUnrouted;
    var initials = _initialByRoute[route];
    if (initials == null && create) {
      _initialByRoute[route] = initials = <_InitialStop>[];
    }
    return initials;
  }

  /// The group registered under [id] on a current route ([RouteRoot.isCurrent])
  /// or in no route, or null. Of several, the one on the outermost route
  /// ([RouteRoot.depth]); of two at one depth, the one whose root was made
  /// first.
  GroupEntry? currentGroupWithId(String id) {
    GroupEntry? found;
    var depth = 0;
    for (final root in _byKey.values) {
      // The group first: whether the route is current is a walk up the tree.
      final group = root._groupsById[id];
      if (group == null || !root.isCurrent) continue;
      final at = root.depth;
      if (found == null || at < depth) {
        found = group;
        depth = at;
      }
    }
    return found;
  }

  /// The roots of the current routes of the navigators nested in [group]: the
  /// current routes whose stops and groups have [group] around them, across
  /// routes. The outermost come first ([RouteRoot.depth]), so the route of a
  /// navigator in [group] comes before that of a navigator nested in that
  /// route; of two at one depth, the root made first.
  List<RouteRoot> currentRoutesIn(GroupEntry group) {
    final found = <(int, RouteRoot)>[];
    for (final root in _byKey.values) {
      // A child of a root is in no group of its route, so the nearest group
      // around it is around the route. The group first: whether the route is
      // current is a walk up the tree.
      for (var at = root._firstChild?._group; at != null; at = at._group) {
        if (identical(at, group)) {
          if (root.isCurrent) found.add((root.depth, root));
          break;
        }
      }
    }
    // A stable sort, which keeps the order the roots were made in at a depth.
    mergeSort(
      found,
      compare: ((int, RouteRoot) a, (int, RouteRoot) b) => a.$1 - b.$1,
    );
    return [for (final (_, root) in found) root];
  }

  // The focus recovery.

  /// The stop that had focus after the last focus change, which
  /// `FocusRecovery` watches, or null when focus was in no stop.
  StopEntry? _watched;

  /// The node that had focus then: [_watched]'s own node, or a node inside
  /// the stop. A stop given another node keeps its registration, while the
  /// node that had focus leaves the tree.
  FocusNode? _watchedNode;

  /// Where [_watched] went once it was released, a level at a time: the root
  /// or group it was a child of, then, for each of those groups released after
  /// it, the root or group that group was a child of. Empty while the stop is
  /// registered.
  final List<FocusContainer> _watchedLeft = <FocusContainer>[];

  /// Watches the stop that [focus], the node that has focus now, is or is
  /// inside, or nothing when it is in no stop: the next [lostFocus] tells
  /// whether that stop has been lost since.
  ///
  /// Internal to nightfall's focus code: `FocusRecovery` calls it on every
  /// focus change.
  void watchFocus(FocusNode? focus) {
    final stop = focus == null ? null : stopAround(focus);
    _watched = stop;
    _watchedNode = stop == null ? null : focus;
    _watchedLeft.clear();
  }

  /// The stop watched since the last focus change ([watchFocus]) when it has
  /// been lost, and where it goes in the order; null when it has not been
  /// lost, or nothing was watched.
  ///
  /// It is lost when the node that had focus has left the focus tree, as when
  /// the stop, or the node inside it, leaves the widget tree, or can no longer
  /// take focus, as under an `ExcludeFocus` that turned on. A node that merely
  /// lost focus to another is not lost, and nor is one that stays in the tree
  /// and can still take focus while its stop is released.
  ///
  /// The loss names a member to place among the children of a root or group
  /// ([FocusLoss]):
  /// - the stop, among those of its root or group: the one it is in while it
  ///   is registered, else the one it left;
  /// - when that group has gone too, the group registered under its id on the
  ///   stop's route instead, as a group rebuilt under the same id is the same
  ///   group to the engine (its memory, and 1D Ruling 25);
  /// - when there is none, the gone group, among the children of the root or
  ///   group it left in turn, and so on up while that level has gone as well,
  ///   never outside the stop's route (1D Ruling 45).
  ///
  /// From there the policy climbs on past levels that are still there but
  /// have nothing that can take focus (1D Ruling 48).
  ///
  /// Internal to nightfall's focus code: `FocusRecovery` asks it when focus
  /// changes.
  FocusLoss? lostFocus() {
    final stop = _watched;
    final node = _watchedNode;
    if (stop == null || node == null) return null;
    if (node.parent != null && node.canRequestFocus) return null;
    final root = stop._root;
    FocusMember member = stop;
    var from = stop._container;
    // The group of the level below, which has gone, when the walk goes up.
    GroupEntry? gone;
    for (final left in _watchedLeft) {
      if (gone != null) member = gone;
      from = left;
      if (left is! GroupEntry || identical(left._registry, this)) break;
      final rebuilt = root._groupsById[left._id];
      if (rebuilt != null) {
        from = rebuilt;
        break;
      }
      gone = left;
    }
    return from == null ? null : (stop: stop, member: member, from: from);
  }

  /// The place of [member] among [container]'s children, as their order
  /// stands now: [member] itself while it is still one of them, at its own
  /// position, as a stop that turned busy or a group with nothing that can
  /// take focus is. Else, for a stop, the child registered under its id: the
  /// stop built anew in its place, as a row of a list rebuilt under focus is
  /// (1D Ruling 25). Else, and for a group that has gone, the first child that
  /// does not come before where [member] was, as the row that took a removed
  /// row's place. Null when every child comes before it.
  ///
  /// A member with no order whose every unordered sibling took its place after
  /// it, the first of them in the frame the member left in, as under a parent
  /// rebuilt under its id in that frame, is placed by the index it had among
  /// its old siblings with no order instead: the unordered child at that index,
  /// clamped to the last. By their places alone the first of them would always
  /// win (Ruling 3B-29). When that first child was there before the frame, it
  /// survived, and it is the place: nothing new took the member's place, as
  /// when the focused row and the one before it go together (Ruling 3B-36).
  ///
  /// A member keeps its order and the place it took when it leaves, and a
  /// member a loss can name, the watched stop or a group its chain left,
  /// keeps that index too, among the siblings there before it, the ones that
  /// left in the same frame included, and the place counter as that frame
  /// began. A child with [member]'s order is at its place, whenever it took
  /// its own: the next row of a list renumbered after a removal has the
  /// removed row's order. Of children tied at one order, the place of a member
  /// that left is the first of the tie, even one that came before it.
  ///
  /// Internal to nightfall's focus code: the focus recovery starts from it.
  FocusMember? placeOf(FocusContainer container, FocusMember member) {
    if (identical(member._container, container)) return member;
    if (member is StopEntry) {
      final same = member._root._byId[member._id];
      if (same != null && identical(same._container, container)) return same;
    }
    for (
      var child = container._firstChild;
      child != null;
      child = child._nextSibling
    ) {
      if (!_beforePlaceOf(child, member)) return _atIndex(child, member);
    }
    return null;
  }

  /// Whether [child] comes before the place of [member]: by their orders when
  /// both have one, a member with an order before one without, and otherwise
  /// in the order they took their places. Unlike [_comesBefore], an equal
  /// order is no tie to break: the child is at [member]'s place.
  static bool _beforePlaceOf(FocusMember child, FocusMember member) {
    final orderA = child._order;
    final orderB = member._order;
    if (orderA != null && orderB != null) return orderA < orderB;
    if ((orderA == null) != (orderB == null)) return orderA != null;
    return child._placed < member._placed;
  }

  /// The place of [member], which has left, given [first], the first child
  /// that does not come before it: [first] itself, unless [member] has no
  /// order and [first] is the first child with none and took its place after
  /// [member], so that every child with no order did, and took it in the frame
  /// [member] left in. Then the child with no order at the index [member]
  /// kept, clamped to the last (Ruling 3B-29). A [first] that was there before
  /// that frame survived it, and is the place, as the next child is when the
  /// focused row and the one before it go together (Ruling 3B-36).
  ///
  /// Children with an order come before those with none, which follow in the
  /// order they took their places, so only [first] and those after it need
  /// looking at.
  static FocusMember _atIndex(FocusMember first, FocusMember member) {
    if (member._order != null || first._placed <= member._placed) return first;
    final previous = first._previousSibling;
    if (previous != null && previous._order == null) return first;
    if (first._placed <= member._survivorsTo) return first;
    var at = first;
    for (var i = member._index; i > 0; i--) {
      final next = at._nextSibling;
      if (next == null) break;
      at = next;
    }
    return at;
  }

  /// The roots and groups that members with no order have left in the frame
  /// in progress, and beside each, in [_gonePlaced], the place the member had
  /// taken there. Filled while a loss can be reported, and emptied after the
  /// frame ([_forgetGone]).
  final List<FocusContainer> _goneFrom = <FocusContainer>[];

  final List<int> _gonePlaced = <int>[];

  /// Empties [_goneFrom] and [_gonePlaced], once the frame in which members
  /// left is done.
  void _forgetGone(Duration _) {
    _goneFrom.clear();
    _gonePlaced.clear();
  }

  /// Brings [_placedBeforeFrame] up to date, once a frame in which members
  /// with no order took places is done.
  void _endPlacingFrame(Duration _) {
    _placedBeforeFrame = _placed;
    _placingFrame = false;
  }

  /// Notes that [member] is leaving its root or group, before it is unlinked.
  ///
  /// When it has no order and a loss can name it ([named]: it is the watched
  /// stop, or a group that the watched stop's chain has left), it keeps its
  /// index among the children with no order there: those before it now, and
  /// those before it that left earlier in the same frame. Flutter unmounts the
  /// subtrees it drops at the end of a frame in no fixed order, and a subtree
  /// first child to last, so an index counted from the children still there
  /// would depend on which went first (Ruling 3B-29). It keeps too the place
  /// counter as that frame began, which tells the children that were there
  /// before the frame from those that took their places in it (Ruling 3B-36).
  ///
  /// So every member with no order that leaves while a stop is watched is
  /// noted for the frame, at a cost of two list entries.
  void _leave(FocusMember member, {required bool named}) {
    if (member._order != null || _watched == null) return;
    final container = member._container!;
    if (named) {
      var index = 0;
      // Children with an order come first: the walk stops at the first.
      for (
        var at = member._previousSibling;
        at != null && at._order == null;
        at = at._previousSibling
      ) {
        index++;
      }
      for (var i = 0; i < _goneFrom.length; i++) {
        if (identical(_goneFrom[i], container) &&
            _gonePlaced[i] < member._placed) {
          index++;
        }
      }
      member
        .._index = index
        .._survivorsTo = _placedBeforeFrame;
    }
    if (_goneFrom.isEmpty) {
      SchedulerBinding.instance.addPostFrameCallback(_forgetGone);
    }
    _goneFrom.add(container);
    _gonePlaced.add(member._placed);
  }

  RouteRoot _rootFor(ModalRoute<Object?>? route, BuildContext context) {
    if (route == null) {
      return _unrouted ??= _keyed(RouteRoot._(null, null, routeKeyFor(null)));
    }
    final known = _byRoute[route];
    if (known != null) return known;
    final scope = _routeScope(route, context);
    final root = _keyed(RouteRoot._(route, scope, routeKeyFor(route)));
    _byRoute[route] = root;
    // A live root keeps its scope's entry. A stop that has just been moved into
    // another route can name its old route while its context is in the new
    // one, so a root made for the old route can find the new route's scope.
    if (scope != null) _byScope[scope] ??= root;
    return root;
  }

  RouteRoot _keyed(RouteRoot root) {
    _byKey[root.key] = root;
    return root;
  }

  /// [route]'s own focus scope, found from [context] inside it: the node on the
  /// way up whose parent is the node of the route's navigator.
  static FocusScopeNode? _routeScope(
    ModalRoute<Object?> route,
    BuildContext context,
  ) {
    final navigatorNode = route.navigator?.focusNode;
    if (navigatorNode == null) return null;
    for (
      FocusNode? at = Focus.maybeOf(
        context,
        scopeOk: true,
        createDependency: false,
      );
      at != null;
      at = at.parent
    ) {
      if (identical(at.parent, navigatorNode)) {
        return at is FocusScopeNode ? at : null;
      }
    }
    return null;
  }

  /// Adds [stop] to its root's stops, and the root's index names it.
  ///
  /// [predecessor], a stop the root holds under the same id already, is a
  /// stop being replaced by one that mounted before it was disposed. [stop]
  /// goes right after it, so it has the predecessor's place once that one goes
  /// and the route's first stop stays first when a keyed rebuild replaces it.
  /// Any other stop goes at the end.
  static void _addToRoot(StopEntry stop, StopEntry? predecessor) {
    final root = stop._root;
    final next = predecessor?._nextInRoot;
    stop
      .._previousInRoot = predecessor ?? root._lastStop
      .._nextInRoot = next;
    final previous = stop._previousInRoot;
    if (previous == null) {
      root._firstStop = stop;
    } else {
      previous._nextInRoot = stop;
    }
    if (next == null) {
      root._lastStop = stop;
    } else {
      next._previousInRoot = stop;
    }
    root._byId[stop._id] = stop;
  }

  /// Takes [stop] out of its root's stops, and its id out of the root's index
  /// unless the id now names another stop. The root stays, even when it is
  /// empty now.
  static void _removeFromRoot(StopEntry stop) {
    final root = stop._root;
    final previous = stop._previousInRoot;
    final next = stop._nextInRoot;
    if (previous == null) {
      root._firstStop = next;
    } else {
      previous._nextInRoot = next;
    }
    if (next == null) {
      root._lastStop = previous;
    } else {
      next._previousInRoot = previous;
    }
    stop
      .._previousInRoot = null
      .._nextInRoot = null;
    if (identical(root._byId[stop._id], stop)) root._byId.remove(stop._id);
  }

  /// Gives [stop] the id [id]: its old id leaves the index, unless that id now
  /// names another stop, and [id] names it.
  static void _rename(StopEntry stop, String id) {
    final byId = stop._root._byId;
    if (identical(byId[stop._id], stop)) byId.remove(stop._id);
    stop._id = id;
    byId[id] = stop;
  }

  /// Takes [group]'s id out of its root's index, unless the id now names
  /// another group.
  static void _unindexGroup(GroupEntry group) {
    final byId = group._root!._groupsById;
    if (identical(byId[group._id], group)) byId.remove(group._id);
  }

  void _updateGroup(GroupEntry group, String id, int? order) {
    if (group._id != id) {
      _unindexGroup(group);
      group._id = id;
      group._root!._groupsById[id] = group;
    }
    _reorder(group, order);
  }

  /// Makes [member] a child of [group] when [group] is in the member's route,
  /// else of the member's root, at its place for [order].
  ///
  /// [group] is the nearest group around the member, or null; one registered
  /// with another engine counts as none. [predecessor], a member being replaced
  /// that holds the same id, gives [member] its place among the siblings they
  /// share. A member that keeps its parent keeps its place, or moves to the
  /// place for its new [order].
  void _place(
    FocusMember member,
    GroupEntry? group,
    int? order,
    FocusMember? predecessor,
  ) {
    final around = group != null && identical(group._registry, this)
        ? group
        : null;
    member._group = around;
    final FocusContainer parent =
        around != null && identical(around._root, member.root)
        ? around
        : member.root;
    if (identical(member._container, parent)) {
      _reorder(member, order);
      return;
    }
    _unlink(member);
    member
      .._order = order
      .._placed =
          predecessor != null && identical(predecessor._container, parent)
          ? predecessor._placed
          : ++_placed;
    if (order == null && !_placingFrame) {
      _placingFrame = true;
      SchedulerBinding.instance.addPostFrameCallback(_endPlacingFrame);
    }
    _link(member, parent);
  }

  /// Moves [member] to its place among its siblings for [order].
  static void _reorder(FocusMember member, int? order) {
    if (member._order == order) return;
    final parent = member._container;
    member._order = order;
    if (parent == null) return;
    _unlink(member);
    _link(member, parent);
  }

  /// Puts [member] among [parent]'s children, at its place in their order:
  /// after every sibling that does not come after it.
  static void _link(FocusMember member, FocusContainer parent) {
    var before = parent._lastChild;
    while (before != null && _comesBefore(member, before)) {
      before = before._previousSibling;
    }
    final after = before == null ? parent._firstChild : before._nextSibling;
    member
      .._container = parent
      .._previousSibling = before
      .._nextSibling = after;
    if (before == null) {
      parent._firstChild = member;
    } else {
      before._nextSibling = member;
    }
    if (after == null) {
      parent._lastChild = member;
    } else {
      after._previousSibling = member;
    }
  }

  /// Takes [member] out of its parent's children, if it has a parent.
  static void _unlink(FocusMember member) {
    final parent = member._container;
    if (parent == null) return;
    final previous = member._previousSibling;
    final next = member._nextSibling;
    if (previous == null) {
      parent._firstChild = next;
    } else {
      previous._nextSibling = next;
    }
    if (next == null) {
      parent._lastChild = previous;
    } else {
      next._previousSibling = previous;
    }
    member
      .._container = null
      .._previousSibling = null
      .._nextSibling = null;
  }

  /// Whether [a] comes before [b] among siblings: by their orders when both
  /// have one, a member with an order before one without, and otherwise in the
  /// order they took their places.
  static bool _comesBefore(FocusMember a, FocusMember b) {
    final orderA = a._order;
    final orderB = b._order;
    if (orderA != null && orderB != null && orderA != orderB) {
      return orderA < orderB;
    }
    if ((orderA == null) != (orderB == null)) return orderA != null;
    return a._placed < b._placed;
  }

  void _dropIfEmpty(RouteRoot root) {
    if (root._firstStop == null && root._groups == 0) _drop(root);
  }

  void _drop(RouteRoot root) {
    final route = root.route;
    if (route == null) {
      if (identical(_unrouted, root)) _unrouted = null;
    } else if (identical(_byRoute[route], root)) {
      _byRoute[route] = null;
    }
    final scope = root.scope;
    if (scope != null && identical(_byScope[scope], root)) {
      _byScope[scope] = null;
    }
    if (identical(_byKey[root.key], root)) _byKey.remove(root.key);
  }

  // The press.

  /// The number of the press in progress, or of the last one.
  int _press = 0;

  int _visited = 0;

  bool _repeating = false;

  /// Whether the focus change in progress, or the last one, is an entry
  /// ([beginEntry]) rather than a press.
  bool _entering = false;

  int _reveals = 0;

  bool _jumped = false;

  DateTime? _lastPressAt;

  /// The transform a box is measured through, made anew for each box.
  final Matrix4 _transform = Matrix4.identity();

  /// Whether the latest event of an arrow or of Tab was a key repeat: true
  /// from a repeat until that key, or another of them, goes up or down again.
  ///
  /// The engine's key observer sets it. It sees each key before the focus tree
  /// does, so a press made for a repeat finds it set.
  bool keyRepeating = false;

  /// Whether a press of Up waits for the frame that lays out the page it took
  /// up, to look for a row there. Until then no other press moves focus.
  bool looksUp = false;

  /// How many moves of the engine's policy are in progress, one inside
  /// another: a press of an arrow, a move by Tab, or one that a group's
  /// `onEdge` makes during either. The policy keeps it. Only the outermost
  /// move begins a press, and an entry asked for while one is in progress
  /// ([beginEntry]) is part of that press.
  int pressDepth = 0;

  /// How many keys have gone down: every key going down, Back, OK and Menu
  /// included, but never a key repeat (1D Ruling 42) and never a volume or
  /// mute key, which sets the device, not the screen (1D Ruling 52). A Back that
  /// the system sends without a key counts as one.
  ///
  /// The engine's key observer counts them, before the focus tree sees the
  /// key. A focus the engine waits to give, for a stop that has not mounted
  /// yet, compares it with what it was when the wait began: once a key has
  /// gone down, the viewer has acted, and the wait is over. The key that
  /// starts a wait has been counted by then, so it never ends that wait.
  int keyDowns = 0;

  /// When the last key counted in [keyDowns] went down.
  DateTime? _keyDownAt;

  /// Counts a key that has gone down.
  void countKeyDown() {
    keyDowns++;
    _keyDownAt = clock.now();
  }

  /// Whether a key has gone down no longer than [time] ago.
  bool keyWentDownWithin(Duration time) {
    final last = _keyDownAt;
    return last != null && clock.now().difference(last) <= time;
  }

  /// The scope that had the focus itself, with nothing in it focused yet, when a
  /// screen reader settled in it (`readerFocusOf`). Null once the reader has
  /// moved the focus.
  FocusScopeNode? readerSettledIn;

  // How the engine reveals, and whether focus is drawn. The engine sets these.

  /// Whether the device is a TV, as the input modality above the engine says.
  /// Off a TV a focus line centres and a browse keyline or a page start
  /// centres only what is clipped.
  bool television = false;

  /// Whether focus is drawn, as the input modality above the engine says
  /// (`InputModality.focusVisible`): a key was the last input, or a TV has seen
  /// no pointer since. The focus recovery acts only while it is true, and
  /// leaves a pointer or touch user to Flutter's own landing (1D Ruling 46).
  bool focusVisible = false;

  /// How long a reveal of the engine's takes when it glides.
  Duration revealDuration = kFocusRevealDuration;

  /// How many boxes the press or entry in progress has measured, or the last
  /// one did.
  int get visited => _visited;

  /// Whether the press in progress is part of a run: it came from a key repeat,
  /// or less than [kRepeatWindow] after the press before it. Between presses
  /// it tells of the last one. An entry leaves it as it is.
  bool get pressRepeating => _repeating;

  /// Whether the engine's reveals for the focus change in progress, or the
  /// last one, jump instead of gliding: the change is an entry
  /// ([beginEntry]), whose reveal always jumps, or a press that is part of a
  /// run ([pressRepeating]).
  ///
  /// The engine's reveal reads it.
  bool get revealJumps => _entering || _repeating;

  /// How many scrollables the engine's reveals have scrolled since the press
  /// or entry in progress, or the last one, began.
  int get reveals => _reveals;

  /// Whether any of those reveals jumped instead of gliding.
  bool get jumped => _jumped;

  /// Counts one reveal of the engine's that scrolled: a jump when [jumped],
  /// else a glide.
  void countReveal({required bool jumped}) {
    _reveals++;
    if (jumped) _jumped = true;
  }

  /// Starts a press: the boxes the last press measured are forgotten, the
  /// counts of boxes and of reveals start again, and the press is timed against
  /// the one before.
  ///
  /// The time is `clock`'s, which is the system's in the app and the fake
  /// clock of a widget test, so a test moves it with `pump`.
  void beginPress() {
    _press++;
    _visited = 0;
    _reveals = 0;
    _jumped = false;
    _entering = false;
    final now = clock.now();
    final last = _lastPressAt;
    final since = last == null ? null : now.difference(last);
    _repeating =
        keyRepeating ||
        (since != null && !since.isNegative && since < kRepeatWindow);
    _lastPressAt = now;
  }

  /// Starts an entry: a focus the engine gives for a request, outside any
  /// press, as `focusStop`, `requestEntry`, `requestEntryNear` (through the
  /// policy's `enterNear`) and `InitialFocus` ask for one.
  ///
  /// As [beginPress] does, it forgets the boxes measured before and starts the
  /// counts of boxes and of reveals again. It is not timed, and leaves the
  /// press state ([pressRepeating]) as it is, so a press that comes right
  /// after an entry is timed against the press before the entry. Every reveal
  /// jumps ([revealJumps]) until the next [beginPress] or [beginEntry].
  ///
  /// The engine calls it only while no press is in progress ([pressDepth]):
  /// an entry asked for during a press keeps that press's pace.
  void beginEntry() {
    _press++;
    _visited = 0;
    _reveals = 0;
    _jumped = false;
    _entering = true;
  }

  /// The box of [member] at its layout size, measured at most once for the
  /// press in progress: a stop's is its control's, and a group's is that of
  /// the widget it wraps. Null when there is none to measure: the member is
  /// not attached to a box that is laid out. Null too when the box measured is
  /// not finite, as a child that a lazy list keeps alive offscreen measures
  /// NaN: a member with no box never wins a press or a nearest entry (1D
  /// Ruling 54).
  ///
  /// A group can wrap a sliver. Its box is then where the sliver paints. A
  /// sliver laid out in its viewport's cache region but not painted, before
  /// the viewport or past it, has the box of what of it is laid out there, at
  /// its place, so that the next section stays a press away; one that neither
  /// paints nor reaches into the cache has none (1D Ruling 34).
  ///
  /// Every box of one route is measured in one space: that of the route's own
  /// focus scope, which holds all of the route, or the screen's for a route
  /// whose scope is not known and for the root of no route. A press compares
  /// the boxes of one route only, and the walk up to the route is shorter
  /// than the walk to the screen.
  ///
  /// It serves the box the press measured to any caller during that press. A
  /// caller outside a press begins one first, [beginPress] for a key and
  /// [beginEntry] for a request, or it is served the boxes of the last.
  ///
  /// A stop's box is that of the `Focus` that owns its node, which a scale
  /// below that `Focus` does not change. A group's starts below what lies over
  /// its top ([GroupEntry.coveredTop]).
  Rect? boxOf(FocusMember member) {
    if (member._measuredFor == _press) return member._box;
    member._measuredFor = _press;
    return member._box = _measure(
      member._boxContext,
      _spaceOf(member.root),
      coveredTop: member is GroupEntry ? member.coveredTop : 0,
    );
  }

  /// The render object every box of [root] is measured in during the press in
  /// progress, or null for the screen. Found once for the press.
  RenderObject? _spaceOf(RouteRoot root) {
    if (root._spaceFor == _press) return root._space;
    root._spaceFor = _press;
    final context = root.scope?.context;
    final space = context != null && context.mounted
        ? context.findRenderObject()
        : null;
    return root._space = space != null && space.attached ? space : null;
  }

  /// The box of [context]'s render object in [space], less the [coveredTop]
  /// that another band lies over, or null when it has none. A band covered
  /// from top to foot keeps its last line, so it still lies somewhere.
  Rect? _measure(
    BuildContext? context,
    RenderObject? space, {
    double coveredTop = 0,
  }) {
    if (context == null || !context.mounted) return null;
    final object = context.findRenderObject();
    if (object == null || !object.attached) return null;
    var local = switch (object) {
      RenderBox() => object.hasSize ? Offset.zero & object.size : null,
      RenderSliver() => _sliverBox(object),
      _ => null,
    };
    if (local == null) return null;
    if (coveredTop > 0) {
      local = Rect.fromLTRB(
        local.left,
        math.max(local.top, math.min(local.top + coveredTop, local.bottom - 1)),
        local.right,
        local.bottom,
      );
    }
    _visited++;
    final Matrix4 transform;
    if (space == null) {
      transform = object.getTransformTo(null);
    } else {
      _transform.setIdentity();
      transform = _applyPaintTransforms(space, object, _transform)
          ? _transform
          : object.getTransformTo(space);
    }
    // Flutter gives a child it does not paint, as a lazy list's child kept
    // alive offscreen, a zero paint transform, which maps every box to NaN. A
    // box that is not finite is no box (1D Ruling 54).
    final box = MatrixUtils.transformRect(transform, local);
    return box.isFinite ? box : null;
  }

  /// Where [sliver] is, in its own paint coordinates: the rectangle it paints,
  /// or, when it paints nothing, the part of it laid out in its viewport's
  /// cache region, where that part lies before or past the viewport. Null when
  /// it has not been laid out, or neither paints nor reaches into the cache.
  ///
  /// The viewport puts a sliver's paint origin at the point of the sliver its
  /// scroll offset names: for a sliver past the viewport, its leading edge, and
  /// for one wholly before it, the viewport's leading edge. The cached part
  /// starts the cache origin from there, which never reaches back past the
  /// sliver's own start, and is placed along the scroll in each axis and each
  /// growth direction. That places the viewport's own slivers where they lie,
  /// but for the slivers that grow in reverse, before the `center` of a scroll
  /// view that has one, once it has scrolled past its leading edge: Flutter
  /// clamps them, and they share the limit of a nested sliver below (1D's
  /// d11). A sliver nested in another, under a `SliverPadding` or a
  /// `SliverMainAxisGroup`, is placed by that sliver, which puts a child it
  /// does not paint at its own painted end: its box is then nearer than where
  /// it lies in the scroll, but still on the correct side of the view. In the
  /// clamped case Up can skip a stop, so TV pages use no `center:` scroll
  /// view.
  static Rect? _sliverBox(RenderSliver sliver) {
    final geometry = sliver.geometry;
    if (geometry == null) return null;
    if (geometry.paintExtent > 0) return sliver.paintBounds;
    if (geometry.cacheExtent <= 0) return null;
    final constraints = sliver.constraints;
    // The cache origin is never before the sliver's start: Flutter keeps
    // `scrollOffset + cacheOrigin` at zero or above.
    final start = constraints.cacheOrigin;
    final end = start + geometry.cacheExtent;
    final cross = constraints.crossAxisExtent;
    return switch (applyGrowthDirectionToAxisDirection(
      constraints.axisDirection,
      constraints.growthDirection,
    )) {
      AxisDirection.down => Rect.fromLTRB(0, start, cross, end),
      AxisDirection.up => Rect.fromLTRB(0, -end, cross, -start),
      AxisDirection.right => Rect.fromLTRB(start, 0, end, cross),
      AxisDirection.left => Rect.fromLTRB(-end, 0, -start, cross),
    };
  }

  /// Applies to [transform] the paint transforms from [ancestor] down to
  /// [node], as [RenderObject.getTransformTo] does, and says whether
  /// [ancestor] is above [node]. When it is not, [transform] is left as it
  /// was: a box drawn in an overlay outside its route's subtree is measured
  /// the long way.
  ///
  /// It walks up once and allocates nothing.
  static bool _applyPaintTransforms(
    RenderObject ancestor,
    RenderObject node,
    Matrix4 transform,
  ) {
    if (identical(node, ancestor)) return true;
    final parent = node.parent;
    if (parent == null || node.depth <= ancestor.depth) return false;
    if (!_applyPaintTransforms(ancestor, parent, transform)) return false;
    parent.applyPaintTransform(node, transform);
    return true;
  }
}

/// A stop that had focus and was lost ([FocusRegistry.lostFocus]), and where
/// it goes in the order: [member], the stop or a group around it that has gone
/// too, is placed among the children of [from], the lowest root or group on
/// its way up that is still there.
///
/// Internal to nightfall's focus code: `FocusRecovery` reads it.
typedef FocusLoss = ({StopEntry stop, FocusMember member, FocusContainer from});

/// A stop or a group, as a registry keeps it: one of the children of a root or
/// a group.
sealed class FocusMember {
  FocusMember._();

  GroupEntry? _group;

  FocusContainer? _container;

  FocusMember? _previousSibling;

  FocusMember? _nextSibling;

  int? _order;

  /// When it took its place among its siblings: a tie in order keeps the
  /// sibling that took its place first, or that it replaces, before it.
  int _placed = 0;

  /// For a member with no order that a loss can name, its index among the
  /// children with no order of the root or group it was in, kept when it
  /// left: where [FocusRegistry.placeOf] places it among children that all
  /// took their places after it (Ruling 3B-29).
  int _index = 0;

  /// For a member with no order that a loss can name, the registry's place
  /// counter as the frame it left in began: a child with no order whose place
  /// is not greater was there before that frame, and survived it (Ruling
  /// 3B-36).
  int _survivorsTo = 0;

  /// The press [_box] was measured for.
  int _measuredFor = -1;

  Rect? _box;

  /// The id it is registered under.
  String get id;

  /// The root of the route it is in.
  RouteRoot get root;

  /// The nearest group around it, which may be in another route, or null.
  /// The edge rule asks this group, and then the groups around it.
  GroupEntry? get group => _group;

  /// The root or group it is a child of: its [group] when that is in its
  /// route, else its root.
  FocusContainer get container => _container!;

  /// The sibling before it in the order of its container's children, or null.
  FocusMember? get previousSibling => _previousSibling;

  /// The sibling after it in the order of its container's children, or null.
  FocusMember? get nextSibling => _nextSibling;

  /// Its logical position among its siblings, or null when it has none.
  int? get order => _order;

  /// The context whose render box is its box.
  BuildContext? get _boxContext;
}

/// A root or a group: the stops and groups directly in it, in their order.
mixin FocusContainer {
  FocusMember? _firstChild;

  FocusMember? _lastChild;

  /// The first of its children, or null when it has none. Each child's
  /// [FocusMember.nextSibling] goes on from it in their order.
  FocusMember? get firstChild => _firstChild;

  /// The last of its children, or null when it has none.
  FocusMember? get lastChild => _lastChild;

  /// Its children, in their order.
  Iterable<FocusMember> get children sync* {
    for (var child = _firstChild; child != null; child = child._nextSibling) {
      yield child;
    }
  }
}

/// The stops and groups of one route, with an index of each by id.
final class RouteRoot with FocusContainer {
  RouteRoot._(this.route, this.scope, this.key);

  /// The route, or null for the root of the stops and groups in no route.
  final ModalRoute<Object?>? route;

  /// The route's own focus scope, which has focus when nothing in the route
  /// does. Null when there is no route, or it was not found.
  final FocusScopeNode? scope;

  /// The route's key ([FocusMemory.routeKeyOf]): what the focus memory names
  /// the route by.
  final Object key;

  StopEntry? _firstStop;

  StopEntry? _lastStop;

  final Map<String, StopEntry> _byId = <String, StopEntry>{};

  final Map<String, GroupEntry> _groupsById = <String, GroupEntry>{};

  /// How many groups are registered in it.
  int _groups = 0;

  /// The press [_space] was found for.
  int _spaceFor = -1;

  RenderObject? _space;

  /// The stop that registered first. [StopEntry.nextInRoot] goes on from it in
  /// the order they registered.
  StopEntry? get first => _firstStop;

  /// The stops, in the order they registered.
  Iterable<StopEntry> get stops sync* {
    for (var stop = _firstStop; stop != null; stop = stop._nextInRoot) {
      yield stop;
    }
  }

  /// The stop registered under [id], or null.
  StopEntry? stopWithId(String id) => _byId[id];

  /// The group registered under [id], or null.
  GroupEntry? groupWithId(String id) => _groupsById[id];

  /// Whether its route is current, and so is every route around it
  /// ([routeIsShown]): the route a viewer moves in. The root of no route
  /// always is.
  bool get isCurrent {
    final route = this.route;
    return route == null || routeIsShown(route);
  }

  /// How deep its route sits in the widget tree, by its own focus scope: a
  /// route of a navigator nested in another route is deeper than that route.
  /// The root of no route, which is above every navigator, has 0, and a route
  /// whose scope was not found sits deepest.
  int get depth {
    if (route == null) return 0;
    final context = scope?.context;
    return context is Element ? context.depth : 1 << 30;
  }
}

/// Whether [route] is current, and so is every route around it: the route of
/// each navigator its navigator is nested in (1D Ruling 41).
///
/// A route of a navigator nested in a shell stays current in that navigator
/// while a page, a dialog or the player covers the shell from the app's own
/// navigator, and its stops can still take focus then. Such a route is not
/// shown here.
///
/// It takes no dependency: each route around is told by its focus scope
/// ([outerRouteScopes]), which the framework skips in traversal exactly while
/// the route is not current. A route's scope learns that in the frame after
/// the route changes, so this tells of the routes around as the last frame
/// left them.
bool routeIsShown(ModalRoute<Object?> route) {
  if (!route.isCurrent) return false;
  var shown = true;
  _visitOuterRouteScopes(route, (scope) {
    if (scope.skipTraversal) shown = false;
    return shown;
  });
  return shown;
}

/// The focus scopes of the routes around [route], from the nearest out: of
/// each navigator that [route]'s navigator is nested in, the scope of the
/// route that holds it. Found as `FocusRegistry` finds a route's own scope,
/// and without a dependency.
///
/// Internal to nightfall's focus code: `InitialFocus` listens to them, to hear
/// a route around its own turn current.
List<FocusScopeNode> outerRouteScopes(ModalRoute<Object?> route) {
  final scopes = <FocusScopeNode>[];
  _visitOuterRouteScopes(route, (scope) {
    scopes.add(scope);
    return true;
  });
  return scopes;
}

/// Calls [visit] with the scope of each route around [route], from the
/// nearest out, until it returns false.
void _visitOuterRouteScopes(
  ModalRoute<Object?> route,
  bool Function(FocusScopeNode scope) visit,
) {
  for (var navigator = route.navigator; navigator != null;) {
    if (!navigator.mounted) return;
    final outer = navigator.context.findAncestorStateOfType<NavigatorState>();
    if (outer == null) return;
    // The route of the navigator around holds this navigator's own node:
    // its scope is the node on the way up whose parent is that navigator's.
    final outerNode = outer.focusNode;
    for (FocusNode? at = navigator.focusNode; at != null; at = at.parent) {
      if (identical(at.parent, outerNode)) {
        if (at is FocusScopeNode && !visit(at)) return;
        break;
      }
    }
    navigator = outer;
  }
}

/// The stop an `InitialFocus` names for its route, the `InitialFocus` that
/// holds the registration, and whether it [yields] to another of the route
/// that names another stop.
final class _InitialStop {
  const _InitialStop(this.stopId, this.holder, {required this.yields});

  final String stopId;

  final Object holder;

  final bool yields;
}

/// One registered stop: its node, its id and the root it is in.
final class StopEntry extends FocusMember {
  StopEntry._(this._node, this._id, this._root, this._holder) : super._();

  /// The node of the control the stop names.
  FocusNode get node => _node;
  FocusNode _node;

  @override
  String get id => _id;
  String _id;

  @override
  RouteRoot get root => _root;
  RouteRoot _root;

  /// The stop that holds this registration.
  Object _holder;

  StopEntry? _previousInRoot;

  StopEntry? _nextInRoot;

  /// The stop of its root that registered after it, or null.
  StopEntry? get nextInRoot => _nextInRoot;

  @override
  BuildContext? get _boxContext => _node.context;
}

/// One focus group: what its widget says, and where it is.
///
/// A `FocusGroup` makes one for as long as it is in the tree and keeps it up
/// to date, registered or not.
final class GroupEntry extends FocusMember with FocusContainer {
  GroupEntry({
    required this._id,
    required this.kind,
    required this.entry,
    required int? order,
    required this.onEdge,
    required this.selectedStopId,
    required this.reveal,
    required this.bandReveal,
    this.revealOrder,
    this.leavesAtEnd = false,
    this.entryStopId,
    this.coveredTop = 0,
    this.staysOver = false,
  }) : super._() {
    _order = order;
  }

  @override
  String get id => _id;
  String _id;

  /// How a press moves inside the group and leaves it.
  FocusGroupKind kind;

  /// Which child a press that enters the group goes to.
  FocusEntry entry;

  /// The stop an entry lands on where [entry] goes to the group's first child,
  /// while it is mounted in the group; null for that child.
  String? entryStopId;

  /// How much of the group's top another band lies over, which its box leaves
  /// out, in dp.
  double coveredTop;

  /// Whether the group stays in its place over a page that scrolls under it, so
  /// that an arrow goes to it past the page's own groups alone.
  bool staysOver;

  /// Asked when a press reaches an edge of the group, or of a group inside it,
  /// that hands the press to the edge rule. True when it moved focus.
  bool Function(TraversalDirection direction)? onEdge;

  /// The stop that focus lands on when it enters a `tabs` group from outside,
  /// by Tab, an arrow or a request to enter it, while that stop is mounted.
  String? selectedStopId;

  /// Where a reveal puts the band that holds the focused stop, in the
  /// scrollables the group is the nearest group around.
  RevealPolicy? reveal;

  /// Where a reveal puts the group's own band, in the scrollable around it.
  RevealPolicy? bandReveal;

  /// Brings the stop at an order into what the group's lazy list lays out,
  /// with a jump, or null when the group cannot: an entry by the group's
  /// memory calls it for a remembered stop that is not mounted (Ruling 3B-31).
  void Function(int order)? revealOrder;

  /// Whether a press of the end direction at the group's end leaves it for
  /// the group around it, where a row-like kind keeps focus; other kinds
  /// ignore it (plan 3F, Ruling 3F-62).
  bool leavesAtEnd;

  FocusRegistry? _registry;

  RouteRoot? _root;

  BuildContext? _context;

  /// Whether it is registered with [registry].
  bool isIn(FocusRegistry registry) => identical(_registry, registry);

  /// The group's own context, its `FocusGroup`'s, which it registered with;
  /// null until it first registers. The reveal finds the scrollable nearest
  /// above the group from it, the one its [bandReveal] acts in.
  BuildContext? get context => _context;

  /// The root of the route it is in. Only a registered group has one.
  @override
  RouteRoot get root => _root!;

  @override
  BuildContext? get _boxContext => _context;

  /// Gives the group the id [id] and the order [order]. In its registry its
  /// old id leaves the index, and it moves to its place among its siblings.
  void update({required String id, required int? order}) {
    final registry = _registry;
    if (registry == null) {
      _id = id;
      _order = order;
    } else {
      registry._updateGroup(this, id, order);
    }
  }
}
