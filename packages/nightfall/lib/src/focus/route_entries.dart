import 'dart:async' show scheduleMicrotask;

import 'package:flutter/widgets.dart';

import 'focus_engine.dart' show focusPolicyOf, focusRegistryOf;
import 'focus_registry.dart';
import 'spatial_traversal_policy.dart';

/// Hears when the route a widget is in is entered, for what gives a route its
/// first focus: `InitialFocus` on a TV and `KeyEntryFocus` elsewhere.
///
/// A route counts as current only when it is the current route of its
/// navigator and so is every route around it, the route of each navigator its
/// navigator is nested in ([routeIsShown], 1D Ruling 41). It is entered when it
/// turns current, as when it is pushed, the route above it pops or a page over
/// the shell pops, and when the widget is built anew in it.
///
/// Internal to nightfall's focus code.
mixin RouteEntries<T extends StatefulWidget> on State<T> {
  /// The registry of the engine above, or null when there is none.
  FocusRegistry? get registry => _registry;
  FocusRegistry? _registry;

  /// The engine's traversal policy, which focuses and reveals.
  SpatialTraversalPolicy? get policy => _policy;
  SpatialTraversalPolicy? _policy;

  /// The route the widget is in, or null when it is in none.
  ModalRoute<Object?>? get route => _route;
  ModalRoute<Object?>? _route;

  /// The focus scopes of the routes around [route], which it listens to: a
  /// scope tells when its route turns current, or stops being so.
  List<FocusScopeNode> _outerScopes = const <FocusScopeNode>[];

  /// Whether the route counted as current when it was last looked at.
  bool _current = false;

  /// Whether a look at the routes around is due.
  bool _recheckDue = false;

  /// The route is entered. Called in the build that sees it turn current, or
  /// once a route around it has.
  void routeEntered();

  /// [registry] and [route] have just been set, to others than before.
  void joinedRoute() {}

  /// [registry] and [route] are about to be others, or the widget goes.
  void leavingRoute() {}

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // ModalRoute.of makes this run again when the route turns current in its
    // navigator, or stops being so. The routes around are heard through their
    // focus scopes ([_outerChanged]).
    final registry = focusRegistryOf(context);
    _policy = focusPolicyOf(context);
    final route = ModalRoute.of(context);
    if (!identical(registry, _registry) || !identical(route, _route)) {
      leavingRoute();
      _registry = registry;
      _route = route;
      joinedRoute();
      _listenToOuterRoutes(registry == null ? null : route);
      _current = false;
    }
    _lookAtRoute();
  }

  @override
  void dispose() {
    _listenToOuterRoutes(null);
    leavingRoute();
    super.dispose();
  }

  /// Whether the route counts as current: it is current in its navigator, and
  /// so is every route around it.
  bool get isRouteShown {
    final route = _route;
    return route == null || routeIsShown(route);
  }

  /// Listens to the focus scopes of the routes around [route] instead of
  /// those listened to before.
  void _listenToOuterRoutes(ModalRoute<Object?>? route) {
    for (final scope in _outerScopes) {
      scope.removeListener(_outerChanged);
    }
    _outerScopes = route == null
        ? const <FocusScopeNode>[]
        : outerRouteScopes(route);
    for (final scope in _outerScopes) {
      scope.addListener(_outerChanged);
    }
  }

  /// A scope of a route around changed: its route may have turned current or
  /// stopped being so, which the framework tells by the scope's traversal
  /// after the frame that saw the change, or focus came into it or left it.
  /// The routes around are looked at once the focus changes are applied.
  void _outerChanged() {
    if (_recheckDue) return;
    _recheckDue = true;
    scheduleMicrotask(_recheck);
  }

  /// Looks at the route once a route around it has changed: it is entered
  /// when a page over the shell has popped.
  void _recheck() {
    _recheckDue = false;
    if (mounted) _lookAtRoute();
  }

  /// Tells of an entry when the route counts as current now and did not when it
  /// was last looked at.
  void _lookAtRoute() {
    final current = isRouteShown;
    if (current && !_current) routeEntered();
    _current = current;
  }
}
