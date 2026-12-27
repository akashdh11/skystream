/// Plan 3E (Ruling 3E-58): a route, read without depending on it. Home's
/// note, which plan 3G moved here so Search can share it (Ruling 3G-13).
library;

import 'package:flutter/widgets.dart';
import 'package:nightfall/nightfall.dart' show FocusMemory;

/// Notes the route its [child] lies in, and the key the focus memory names
/// that route by ([FocusMemory.routeKeyOf]), for a state above it that reads
/// them without depending on the route (Ruling 3E-58).
///
/// [onRoute] hears both as the note is first built, and again each time the
/// route's status changes, as when a page is pushed over it or popped. The
/// note depends on the route, so such a change builds the note alone, and it
/// gives back the child it was given: what lies round it is built only by
/// what it shows. A state that read the route itself (`ModalRoute.of`, or
/// `FocusMemory.routeKeyOf` with its own context) would be built again at
/// every push and pop over it: on Home, a whole screen's, a rail's or the
/// hero's worth of frames during the page's transition, which a 1 GB TV stick
/// can't spare.
class RouteNote extends StatefulWidget {
  /// Notes [child]'s route for [onRoute].
  const RouteNote({super.key, required this.onRoute, required this.child});

  /// Hears the route [child] lies in, null for none, and its key.
  final void Function(ModalRoute<Object?>? route, Object routeKey) onRoute;

  /// What the note lies round.
  final Widget child;

  /// The route [context] lies in, as the note nearest above it last heard it,
  /// read without depending on it; with no note above, the route itself.
  static ModalRoute<Object?>? routeOf(BuildContext context) {
    final note = context.findAncestorStateOfType<_RouteNoteState>();
    return note == null ? ModalRoute.of(context) : note._route;
  }

  @override
  State<RouteNote> createState() => _RouteNoteState();
}

class _RouteNoteState extends State<RouteNote> {
  ModalRoute<Object?>? _route;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _route = ModalRoute.of(context);
    widget.onRoute(_route, FocusMemory.routeKeyOf(context));
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
