import 'package:flutter/widgets.dart';

import 'focus_engine.dart' show afterFrameFocus;
import 'focus_memory.dart';
import 'route_entries.dart';
import 'spatial_traversal_policy.dart';

/// Gives a screen its first focus on a TV: when the screen's route is entered,
/// focus goes back to where the viewer left it, else to the stop [stopId]
/// names.
///
/// A route counts as current only when it is the current route of its
/// navigator and so is every route around it, the route of each navigator its
/// navigator is nested in: a tab's route under a page, a dialog or the player
/// that the app's own navigator shows over the shell is not (1D Ruling 41).
/// The route is entered when it turns current, as when it is pushed, the
/// route above it pops or a page over the shell pops, and when it is built
/// anew, as a tab's route is under the same page key. On entry, on a TV only:
/// - When a stop on another current route has focus, as the shell's rail may,
///   focus stays there. A request to enter, such as
///   `FocusEngineController.requestEntry`, moves it in later.
/// - Else the stop focused last on the route ([FocusMemory.lastFocused]) takes
///   focus, when it is still mounted, or the selected stop of a `tabs` group
///   it is in (1D Ruling 43).
/// - Else, when the viewer had been on the route, the stop they left is gone
///   or can no longer take focus, and focus already sits on a stop of the
///   route, that focus stays: the focus recovery's choice, as when the row
///   the viewer left is removed in the frame the route turns current again,
///   or Flutter's restore of the route's previous focus (1D Ruling 51).
/// - Else the stop [stopId] names takes focus, as it is. While it is not
///   mounted, as while the screen's content loads, it takes focus once it
///   mounts, unless a key has gone down since the entry, Back, OK and Menu
///   included: the viewer has acted, and focus stays where they put it. A key
///   repeat never counts (1D Ruling 42), and nor does a volume or mute key,
///   which sets the device, not the screen (1D Ruling 52).
///
/// The stop focused last is read as the route is entered, before Flutter
/// applies that frame's focus changes, so a stop autofocused in the same frame
/// does not count as the viewer's. What to focus is decided once the frame is
/// done and Flutter has applied its autofocus (1D Ruling 5): an autofocused
/// stop on another current route keeps focus, and one on the screen's own
/// route gives way, now or once the stop [stopId] names mounts.
///
/// The stop is revealed with a jump. Off a TV it focuses nothing itself.
///
/// It registers [stopId] with the focus engine as the initial stop of its
/// route, on every device, so that a request to enter a group around the
/// route's navigator lands on it when the viewer has not been on the route, and
/// so that off a TV a page that a key opened starts at it (`KeyEntryFocus`). Of two on a route,
/// the one that mounted last is the route's, and when it goes the other is
/// again. It needs a `FocusEngine` above it; without one it does nothing.
class InitialFocus extends StatefulWidget {
  const InitialFocus({super.key, required this.stopId, required this.child})
    : _yields = false;

  const InitialFocus._yielding({
    super.key,
    required this.stopId,
    required this.child,
  }) : _yields = true;

  /// The id of the stop that takes focus when the route is entered, and no
  /// stop focused last there is mounted.
  final String stopId;

  /// The screen.
  final Widget child;

  /// Whether it gives way to another `InitialFocus` of its route that names
  /// another stop ([yieldingInitialFocus]).
  final bool _yields;

  @override
  State<InitialFocus> createState() => _InitialFocusState();
}

/// An [InitialFocus] that gives way: it gives [stopId] first focus, and is its
/// route's initial stop, only while no other `InitialFocus` of the route names
/// another stop, whichever mounted first. It is the empty state's, which
/// yields to the screen's own, as Library's on its tab bar (1C Ruling 160).
/// It yields only to a stop that is there, mounted and able to take focus:
/// one named but not there leaves it first focus, and takes focus once it
/// mounts unless a key has gone down since the entry, as any named stop does
/// (1C Ruling 164).
///
/// Internal to nightfall: the barrel does not export it.
InitialFocus yieldingInitialFocus({
  Key? key,
  required String stopId,
  required Widget child,
}) => InitialFocus._yielding(key: key, stopId: stopId, child: child);

class _InitialFocusState extends State<InitialFocus>
    with RouteEntries<InitialFocus> {
  /// Counts the entries, and the screen going: a decision of an older entry,
  /// or of a screen that has gone, finds it changed and does nothing.
  int _entry = 0;

  /// The id of the stop focused last on the route when it was entered.
  String? _remembered;

  /// How many keys had gone down when the route was entered
  /// (`FocusRegistry.keyDowns`).
  int _keyDownsAtEntry = 0;

  @override
  void joinedRoute() => _register();

  @override
  void leavingRoute() => registry?.releaseInitial(route, this);

  @override
  void didUpdateWidget(InitialFocus oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.stopId != widget.stopId ||
        oldWidget._yields != widget._yields) {
      _register();
    }
  }

  @override
  void dispose() {
    _entry++;
    super.dispose();
  }

  void _register() => registry?.registerInitial(
    route,
    widget.stopId,
    this,
    yields: widget._yields,
  );

  /// The route is entered: what was focused last on it, and how many keys
  /// have gone down, are read now, and what to focus is decided after the
  /// frame. A route that is left waits for nothing ([_waiting]), and is entered
  /// again when it turns current.
  @override
  void routeEntered() {
    final entry = ++_entry;
    final registry = this.registry;
    if (registry == null) return;
    _remembered = registry.memory.lastFocused(FocusMemory.routeKeyOf(context));
    _keyDownsAtEntry = registry.keyDowns;
    afterFrameFocus(() => _decide(entry));
  }

  /// Decides for the entry [entry]: nothing while a stop on another current
  /// route has focus; else the stop focused last on the route, landed on its
  /// tabs group's selected stop; else, when that stop is gone, nothing while a
  /// stop on the route has focus; else the stop [InitialFocus.stopId] names,
  /// or that one once it mounts.
  void _decide(int entry) {
    if (!_waiting(entry) || _givesWay) return;
    final registry = this.registry!;
    final policy = this.policy!;
    final primary = FocusManager.instance.primaryFocus;
    final focused = primary == null ? null : registry.stopAround(primary);
    if (focused != null &&
        !identical(focused.root.route, route) &&
        focused.root.isCurrent) {
      return;
    }
    final root = registry.rootOf(route);
    final remembered = SpatialTraversalPolicy.stopToFocus(root, _remembered);
    // The stop focused last is gone, and focus is already on a stop of this
    // route: the focus recovery's choice, as a row removed in this frame hands
    // focus to the next, or Flutter's restore of the route's previous focus.
    // That focus stays (1D Ruling 51).
    if (remembered == null &&
        _remembered != null &&
        focused != null &&
        identical(focused.root.route, route)) {
      return;
    }
    final stop = remembered == null
        ? SpatialTraversalPolicy.stopToFocus(root, widget.stopId)
        : policy.landing(remembered);
    if (stop != null) {
      policy.focus(stop);
    } else {
      afterFrameFocus(() => _offer(entry));
    }
  }

  /// Focuses the stop [InitialFocus.stopId] names once a frame has mounted
  /// it, while the entry [entry] still waits.
  void _offer(int entry) {
    if (!_waiting(entry) || _givesWay) return;
    final stop = SpatialTraversalPolicy.stopToFocus(
      registry!.rootOf(route),
      widget.stopId,
    );
    if (stop != null) {
      policy!.focus(stop);
    } else {
      afterFrameFocus(() => _offer(entry));
    }
  }

  /// Whether this one gives way now: it yields, and another `InitialFocus` of
  /// its route names another stop (1C Ruling 160) that is mounted and can take
  /// focus (1C Ruling 164). A stop that is named but not there, the first row
  /// of a list that came back empty, takes nothing from it: the route would
  /// open with nothing focused. Read as it decides and as it offers, so the
  /// order the two mounted in does not matter.
  bool get _givesWay {
    final registry = this.registry;
    if (!widget._yields || registry == null) return false;
    final named = registry.initialStopOf(route);
    return named != null &&
        named != widget.stopId &&
        SpatialTraversalPolicy.stopToFocus(registry.rootOf(route), named) !=
            null;
  }

  /// Whether the entry [entry] still waits to give focus: it is the latest,
  /// the screen is below an engine on a TV, its route counts as current, and
  /// no key has gone down since the entry.
  bool _waiting(int entry) {
    final registry = this.registry;
    return mounted &&
        entry == _entry &&
        registry != null &&
        policy != null &&
        registry.television &&
        isRouteShown &&
        registry.keyDowns == _keyDownsAtEntry;
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
