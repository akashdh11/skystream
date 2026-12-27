import 'package:flutter/rendering.dart' show RenderAbstractViewport;
import 'package:flutter/widgets.dart';

import 'focus_engine.dart' show afterFrameFocus;
import 'focus_memory.dart';
import 'focus_registry.dart';
import 'initial_focus.dart';
import 'route_entries.dart';
import 'spatial_traversal_policy.dart';

/// Gives a page that a key opened its first focus off a TV, where a page that a
/// finger or a mouse opened has none: without one, the first arrow only shows
/// where the focus is. On a TV it does nothing, and [InitialFocus] is all there
/// is.
///
/// The app builds one round each of its pages. An overlay's route does the same
/// for itself, by the same rule.
///
/// **When.** The page's route is entered, as `InitialFocus` tells it, while focus
/// is visible (`InputModality.focusVisible`), and a key went down no longer than
/// [opensWithin] before: it was the key that opened the page. A page that comes by
/// itself, long after the last key, takes nothing. The wait for a stop that isn't
/// there yet, as while the page loads, ends with the next key or press of a
/// pointer.
///
/// **Only what is free.** It moves the focus off nothing: a field that focuses
/// itself keeps it, and so does the shell's pill, or a pane that has asked for it.
///
/// **Where.** The first of these that is there:
/// 1. the stop focused last on the route;
/// 2. the stop that an [InitialFocus] of the route names;
/// 3. when none names one, or it isn't to be taken, the first stop that is. When
///    none is named, this one waits for the page to stand still, and still gives way
///    to one that is named later, as when the page has loaded.
///
/// None is taken that lies out of sight: the page is never scrolled for it, and who
/// comes back to a tab finds it where it was. Nor is a field: it would open the
/// keyboard, or its suggestions over what is there. A page that is opened to type in
/// focuses its field itself.
///
/// A page that comes back into view takes 1 alone. One that was opened by a finger
/// was left on nothing, and an Enter meant for a dialog over it mustn't find Play
/// under itself.
class KeyEntryFocus extends StatefulWidget {
  const KeyEntryFocus({super.key, required this.child});

  /// How long after a key a page still counts as opened by it. A page may have
  /// to ask a server before it can open.
  static const Duration opensWithin = Duration(seconds: 5);

  /// The page.
  final Widget child;

  @override
  State<KeyEntryFocus> createState() => _KeyEntryFocusState();
}

class _KeyEntryFocusState extends State<KeyEntryFocus>
    with RouteEntries<KeyEntryFocus> {
  /// Counts the entries: what an older one waits for is off.
  int _entry = 0;

  /// Whether the route has been entered before.
  bool _wasShown = false;

  /// The id of the stop focused last on the route when it was entered.
  String? _remembered;

  /// How many keys had gone down when the route was entered.
  int _keyDownsAtEntry = 0;

  /// The stop that has the focus for want of a named one.
  FocusNode? _standIn;

  @override
  void joinedRoute() => _wasShown = false;

  @override
  void routeEntered() {
    final entry = ++_entry;
    final isBack = _wasShown;
    _wasShown = true;
    final registry = this.registry;
    if (registry == null ||
        registry.television ||
        !registry.keyWentDownWithin(KeyEntryFocus.opensWithin)) {
      return;
    }
    _remembered = registry.memory.lastFocused(FocusMemory.routeKeyOf(context));
    _keyDownsAtEntry = registry.keyDowns;
    _standIn = null;
    afterFrameFocus(isBack ? () => _return(entry) : () => _offer(entry));
  }

  /// Whether the entry [entry] still waits, and nothing has the focus.
  bool _waits(int entry) {
    final registry = this.registry;
    return mounted &&
        entry == _entry &&
        registry != null &&
        policy != null &&
        !registry.television &&
        registry.focusVisible &&
        registry.keyDowns == _keyDownsAtEntry &&
        isRouteShown &&
        _isFree;
  }

  /// Whether nothing has the focus: it is on a scope, or on what the page stands
  /// in, as the navigator that a tab has just brought.
  bool get _isFree {
    final focused = FocusManager.instance.primaryFocus;
    if (focused == null ||
        focused is FocusScopeNode ||
        identical(focused, _standIn)) {
      return true;
    }
    final page = FocusScope.of(context, createDependency: false);
    return page.ancestors.contains(focused);
  }

  /// The stop registered under [id], where the route's own entry lands for it, while
  /// it can take the focus.
  StopEntry? _stopFor(String? id) {
    final stop = SpatialTraversalPolicy.stopToFocus(
      registry!.rootOf(route),
      id,
    );
    return stop == null ? null : policy!.landing(stop);
  }

  /// Goes back to the stop the page was left on.
  void _return(int entry) {
    if (_waits(entry)) _stopFor(_remembered)?.node.requestFocus();
  }

  void _offer(int entry) {
    if (!_waits(entry)) return;
    final registry = this.registry!;
    final names = registry.initialStopsOf(route);
    final named = names.map(_stopFor).nonNulls;
    final known = [?_stopFor(_remembered), ...named].where(_isToTake);
    if (known.isNotEmpty) return known.first.node.requestFocus();
    if (named.isNotEmpty || (names.isEmpty && _standsStill)) {
      final first = SpatialTraversalPolicy.stopsToFocus(registry.rootOf(route))
          .where(_isToTake)
          .firstOrNull;
      final node = first == null ? null : policy!.landing(first).node;
      if (node != null && !identical(node, _standIn)) {
        (_standIn = node).requestFocus();
      }
      if (node != null && named.isNotEmpty) return;
    }
    afterFrameFocus(() => _offer(entry));
  }

  /// Whether the page has come all the way in.
  bool get _standsStill => route?.animation?.isCompleted ?? true;

  /// Whether [stop] is one to start at: no field, and with its middle in sight in
  /// each list it is in and on the page. Not in the window: the page may still be
  /// coming in from its side.
  bool _isToTake(StopEntry stop) {
    if (stop.node.context?.findAncestorWidgetOfExactType<EditableText>() !=
        null) {
      return false;
    }
    final box = stop.node.context?.findRenderObject();
    final page = context.findRenderObject();
    if (box is! RenderBox || !box.hasSize || page is! RenderBox) return false;
    final middle = box.size.center(Offset.zero);
    bool isIn(RenderBox around) {
      final toAround = box.getTransformTo(around);
      // A list may keep a stop that is out of its reach, and has no place for it.
      return !toAround.isZero() &&
          (Offset.zero & around.size).contains(
            MatrixUtils.transformPoint(toAround, middle),
          );
    }

    var list = RenderAbstractViewport.maybeOf(box.parent);
    while (list != null && list.depth > page.depth) {
      if (list is RenderBox && !isIn(list as RenderBox)) return false;
      list = RenderAbstractViewport.maybeOf(list.parent);
    }
    return page.hasSize && isIn(page);
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
