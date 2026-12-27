import 'package:flutter/foundation.dart' show internal;
import 'package:flutter/widgets.dart';

import 'focus_engine.dart' show focusMemoryOf;

/// Where focus was last on each route: the last stop focused in each focus
/// group, and in the route as a whole, by stop id.
///
/// The focus engine keeps one and writes to it on every focus change: for the
/// stop that took focus, its route's [lastFocused], and [remember] for each
/// group around it in that route. A group that is entered on its remembered
/// stop reads [lastStop], and a route that is entered, by `InitialFocus` or a
/// request to enter the group around its navigator, reads [lastFocused]. When
/// a group's children move under ids by place, [replaceStop] points both at
/// the child's new id.
///
/// Beside the stop's id, the group the stop is in keeps the stop's order, its
/// place among that group's children ([lastOrder]). A group whose lazy list
/// has let go of its remembered stop brings that stop back by its order when
/// it is entered (`FocusGroup.revealOrder`; Ruling 3B-31).
///
/// A route is named by its key, [routeKeyOf]. A route whose page has a
/// [ValueKey], as every page of go_router has, is named by that key, so what
/// is remembered for a tab outlives the tab's navigator: the routes built
/// anew under the same page keys find it again. What is remembered for a page
/// key stays until the page itself ends, which a switch of tabs does not do:
/// whoever ends a page, popped or replaced, calls [forget] (the shell's
/// `TabPage` does). The memory also keeps up to 64 such keys, and the one used
/// least recently goes first, for the pages that nobody ended. Any other route
/// is named by the route object, and what is remembered for it goes with it.
final class FocusMemory {
  /// An empty memory. Each focus engine has its own, which [of] finds.
  FocusMemory();

  /// How many page keys the memory keeps.
  static const int _pageKeyLimit = 64;

  /// What is remembered for each page key, least recently used first.
  final Map<Object, _RouteMemory> _byKey = <Object, _RouteMemory>{};

  /// What is remembered for each route that has no page key, by the route.
  final Expando<_RouteMemory> _byRoute = Expando<_RouteMemory>(
    'FocusMemory route',
  );

  /// The id of the stop focused last in the group [groupId] on the route
  /// [routeKey] names, or null when none has been.
  String? lastStop(Object routeKey, String groupId) =>
      _find(routeKey)?.byGroup[groupId]?.stopId;

  /// The order of the stop focused last in the group [groupId] on the route
  /// [routeKey] names, as it was remembered beside its id ([remember]): its
  /// place among the group's children. Null when none has been focused, or
  /// the stop was remembered with no order.
  int? lastOrder(Object routeKey, String groupId) =>
      _find(routeKey)?.byGroup[groupId]?.order;

  /// The id of the stop focused last on the route [routeKey] names, in a
  /// group or not, or null when none has been.
  String? lastFocused(Object routeKey) => _find(routeKey)?.lastFocused;

  /// Remembers [stopId] as the stop focused last in the group [groupId] on the
  /// route [routeKey] names, with [order] beside it: the stop's place among
  /// the group's children, or null for a stop with none, or one that is not
  /// directly in that group. A stop remembered with no order leaves none
  /// beside its id.
  void remember(Object routeKey, String groupId, String stopId, {int? order}) {
    _obtain(routeKey).byGroup[groupId] = (stopId: stopId, order: order);
  }

  /// Remembers [stopId] as the stop focused last on the route [routeKey]
  /// names. The focus engine calls it on every focus change.
  @internal
  void rememberFocused(Object routeKey, String stopId) {
    _obtain(routeKey).lastFocused = stopId;
  }

  /// Forgets what is remembered for the page that [routeKey] names: its last
  /// stop in every group, and in the route as a whole.
  ///
  /// It is for a page that has ended, popped or replaced, so that the page
  /// opened again starts afresh and its key does not take a place from a page
  /// that is still there: a page that is pushed has a key of its own each time,
  /// and nothing would ever use that key again. It does nothing for a route
  /// that has no page key, because what is remembered for it goes with the
  /// route, and nothing for a key that was never remembered.
  void forget(Object routeKey) {
    if (routeKey is Route<Object?>) return;
    _byKey.remove(routeKey);
  }

  /// Forgets the stop focused last in the group [groupId] on the route
  /// [routeKey] names, and its order: the group is next entered on its first
  /// child, as if focus had never been in it. What is remembered for the
  /// route's other groups, and its [lastFocused], stays.
  ///
  /// It is for a group whose children are no longer what they were, whose
  /// remembered stop would name another child now: a grid page's grid after a
  /// filter change, whose stops keep their ids by index (plan 3B, Ruling
  /// 3B-39). It works for a route with no page key too, and does nothing for a
  /// group or a route that was never remembered.
  void forgetGroup(Object routeKey, String groupId) {
    _find(routeKey)?.byGroup.remove(groupId);
  }

  /// Remembers the stop [to] in place of the stop [from] on the route that
  /// [routeKey] names, wherever [from] is remembered there: as the stop
  /// focused last on the route ([lastFocused]), and as the stop focused last
  /// in each group ([lastStop]), with [order] beside [to] in a group that
  /// kept an order beside [from] and none in a group that kept none. What is
  /// remembered of any other stop stays, and with [from] remembered nowhere
  /// on the route it does nothing.
  ///
  /// It is for a group whose children moved while their stops keep their ids
  /// by place, as a list reordered under ids by index: the child the viewer
  /// left now has the id [to], and the route's entry, which reads
  /// [lastFocused], as well as the group's, which reads [lastStop], comes back
  /// to it, as if the viewer had focused it at its new place (plan 3E, Ruling
  /// 3E-64(a)). [remember] moves one group's stop alone. Like [remember], it
  /// works for a route with no page key too.
  void replaceStop(Object routeKey, String from, String to, {int? order}) {
    final memory = _find(routeKey);
    if (memory == null || from == to) return;
    if (memory.lastFocused == from) memory.lastFocused = to;
    final groups = memory.byGroup;
    for (final MapEntry(key: groupId, value: kept) in groups.entries.toList()) {
      if (kept.stopId != from) continue;
      groups[groupId] = (stopId: to, order: kept.order == null ? null : order);
    }
  }

  /// The key that names the route [context] is in: the route's page key when
  /// its settings are a [Page] with a [ValueKey], else the route itself. A
  /// context in no route has a key of its own.
  ///
  /// It makes [context] depend on the route, as [ModalRoute.of] does.
  static Object routeKeyOf(BuildContext context) =>
      routeKeyFor(ModalRoute.of(context));

  /// The memory of the focus engine above [context].
  ///
  /// Throws when there is none. It makes [context] depend on nothing: an
  /// engine keeps one memory for as long as it is in the tree.
  static FocusMemory of(BuildContext context) {
    final memory = focusMemoryOf(context);
    if (memory == null) {
      throw FlutterError.fromParts(<DiagnosticsNode>[
        ErrorSummary('No FocusEngine found above this context.'),
        ErrorDescription(
          'FocusMemory.of() was called with a context that has no FocusEngine '
          'above it. The focus memory is the engine\'s: the app builds one '
          'above its navigator, and pumpNf and pumpNfRouter build one for a '
          'test.',
        ),
        context.describeElement('The context used was'),
      ]);
    }
    return memory;
  }

  _RouteMemory? _find(Object routeKey) {
    if (routeKey is Route<Object?>) return _byRoute[routeKey];
    final found = _byKey.remove(routeKey);
    // Put back last: it is now the one used most recently.
    if (found != null) _byKey[routeKey] = found;
    return found;
  }

  _RouteMemory _obtain(Object routeKey) {
    if (routeKey is Route<Object?>) {
      return _byRoute[routeKey] ??= _RouteMemory();
    }
    final memory = _byKey.remove(routeKey) ?? _RouteMemory();
    _byKey[routeKey] = memory;
    if (_byKey.length > _pageKeyLimit) _byKey.remove(_byKey.keys.first);
    return memory;
  }
}

/// What a [FocusMemory] keeps for one route.
final class _RouteMemory {
  /// The stop focused last in each group, by the group's id: the stop's id,
  /// and its order beside it when it was remembered with one.
  final Map<String, ({String stopId, int? order})> byGroup =
      <String, ({String stopId, int? order})>{};

  /// The stop focused last on the route.
  String? lastFocused;
}

/// The key of a context in no route.
const Object _noRoute = _NoRoute();

final class _NoRoute {
  const _NoRoute();

  @override
  String toString() => 'no route';
}

/// The key [FocusMemory.routeKeyOf] gives the route [route]: its page key
/// when its settings are a [Page] with a [ValueKey], else the route itself,
/// or a key of its own for no route.
///
/// Internal to nightfall's focus code: the registry names each root by it.
Object routeKeyFor(ModalRoute<Object?>? route) {
  if (route == null) return _noRoute;
  final settings = route.settings;
  if (settings is Page<Object?>) {
    final key = settings.key;
    if (key is ValueKey<Object?>) return key;
  }
  return route;
}
