import 'package:flutter/widgets.dart';

import 'focus_engine.dart';
import 'focus_group.dart' show focusGroupOf;
import 'focus_registry.dart';

/// Names the [FocusNode] of one control, so that code holding only a node can
/// tell which control it is.
///
/// A stop draws nothing. It builds [child] as it is given, and holds
/// [focusNode] under [id] for as long as it is in the tree: [idOf] answers with
/// it, and the node's `debugLabel` is set to it, so that a focus trace names the
/// control.
///
/// [child] is the control, or holds the [Focus] that owns [focusNode]. That
/// `Focus` is never below whatever grows or moves the control when it has
/// focus, a scale for example: it sits above it, or beside it, as
/// `NfInteractive`'s does, in the layer laid over its scaled content (1C Ruling
/// 58). The box the node measures is then the layout box, which stays the same
/// when the control is drawn larger, so a move that is chosen by where the
/// boxes are is the same whichever stop has focus.
///
/// Below a [FocusEngine] the stop also registers with the engine, under the
/// route it is in and in the nearest `FocusGroup` around it, at its [order],
/// and the engine's arrows move to it. A stop needs nothing above it: with no
/// focus engine in the tree it only keeps its id.
///
/// A node belongs to one stop at a time, as it does to one `Focus`. A stop that
/// takes a node over from another keeps it, whichever of the two is disposed
/// last, and takes the other's place among the engine's stops.
class FocusStop extends StatefulWidget {
  const FocusStop({
    super.key,
    required this.id,
    required this.focusNode,
    this.order,
    required this.child,
  });

  /// The stop's name: the same on every run, unique among the stops of one
  /// screen, and not shown to the person.
  final String id;

  /// The node of the control this stop names.
  ///
  /// The stop does not own it: whoever created it disposes it.
  final FocusNode focusNode;

  /// The stop's logical position in its group, for the focus engine.
  ///
  /// A list that builds its children lazily gives each stop the index of its
  /// child, because the stops that are built are neither all of them nor in
  /// order. Null for a stop that has no position of its own.
  final int? order;

  /// The control.
  final Widget child;

  /// The id that [node] is held under by a stop in the tree, or null when no
  /// stop holds it or [node] is null.
  static String? idOf(FocusNode? node) => node == null ? null : _ids[node];

  @override
  State<FocusStop> createState() => _FocusStopState();
}

/// The id each node held by a stop is registered under.
///
/// An [Expando] keeps no node alive, and a node that is never asked about costs
/// nothing.
final Expando<String> _ids = Expando<String>('FocusStop id');

/// The stop that holds each node.
///
/// Flutter builds a stop that replaces another before it disposes the old one,
/// so the old one is disposed while the new one holds the node. It must leave
/// what the new one registered, as a `Focus` leaves the node that a new `Focus`
/// has attached.
final Expando<_FocusStopState> _holders = Expando<_FocusStopState>(
  'FocusStop holder',
);

class _FocusStopState extends State<FocusStop> {
  /// The registry of the engine this stop is registered with, or null when
  /// there is no engine above it.
  FocusRegistry? _engine;

  /// The route the stop registered in, or null when it is in none. Read only
  /// below an engine.
  ModalRoute<Object?>? _route;

  /// The group the stop registered in, the nearest one around it, or null
  /// when there is none. Read only below an engine.
  GroupEntry? _group;

  @override
  void initState() {
    super.initState();
    _register();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // The engine registration waits for this: ModalRoute.of cannot be read in
    // initState. It runs again when the route's state changes, which leaves
    // the registration as it is, and when the stop is moved under another
    // route, group or engine, which moves it.
    final engine = focusRegistryOf(context);
    final route = engine == null ? null : ModalRoute.of(context);
    final group = engine == null ? null : focusGroupOf(context);
    if (identical(engine, _engine) &&
        identical(route, _route) &&
        identical(group, _group)) {
      return;
    }
    if (!identical(engine, _engine)) _engine?.release(widget.focusNode, this);
    _engine = engine;
    _route = route;
    _group = group;
    _registerWithEngine();
  }

  @override
  void didUpdateWidget(FocusStop oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.focusNode != widget.focusNode) {
      _unregister(oldWidget.focusNode);
      _register();
      // In place: a stop moved into another route by a global key is updated
      // before it hears of its new route, so it must not register anew under
      // the old one (1D Ruling 24).
      _engine?.rekey(
        from: oldWidget.focusNode,
        to: widget.focusNode,
        id: widget.id,
        route: _route,
        context: context,
        holder: this,
        group: _group,
        order: widget.order,
      );
    } else if (oldWidget.id != widget.id) {
      _register();
      _registerWithEngine();
    } else if (oldWidget.order != widget.order) {
      // The same stop in another place: a lazily built row hands a reused
      // card another index.
      _registerWithEngine();
    }
  }

  @override
  void dispose() {
    _unregister(widget.focusNode);
    _engine?.release(widget.focusNode, this);
    super.dispose();
  }

  /// Registers the node under the id with the engine, in this stop's route
  /// and group, at its order. On another id the old one leaves the engine's
  /// index.
  void _registerWithEngine() => _engine?.register(
    node: widget.focusNode,
    id: widget.id,
    route: _route,
    context: context,
    holder: this,
    group: _group,
    order: widget.order,
  );

  void _register() {
    final node = widget.focusNode;
    _holders[node] = this;
    _ids[node] = widget.id;
    node.debugLabel = widget.id;
  }

  /// Lets go of [node], unless another stop has taken it over.
  void _unregister(FocusNode node) {
    if (!identical(_holders[node], this)) return;
    _holders[node] = null;
    _ids[node] = null;
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
