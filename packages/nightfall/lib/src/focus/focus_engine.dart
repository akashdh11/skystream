import 'dart:async' show scheduleMicrotask;

import 'package:flutter/foundation.dart' show SynchronousFuture;
import 'package:flutter/scheduler.dart' show SchedulerBinding;
import 'package:flutter/services.dart'
    show
        HardwareKeyboard,
        KeyDownEvent,
        KeyEvent,
        KeyRepeatEvent,
        LogicalKeyboardKey;
import 'package:flutter/widgets.dart';

import '../input/input_modality.dart';
import 'focus_memory.dart';
import 'focus_recovery.dart';
import 'focus_registry.dart';
import 'reveal_policy.dart';
import 'spatial_traversal_policy.dart';

/// The D-pad and keyboard focus engine for the app below it.
///
/// The app builds one above its navigator, inside the input modality scope.
/// It installs a [SpatialTraversalPolicy], which moves focus between the focus
/// stops below it through their focus groups, and every route of the navigator
/// gets that policy. A `FocusStop` or a `FocusGroup` below the engine registers
/// with it under the route it is in.
///
/// It keeps a [FocusMemory], which it writes on every focus change: the stop
/// that took focus is the last one focused on its route, and in each group
/// around it there.
///
/// It builds a [FocusRecovery] around its child: when the node that has focus,
/// a stop's own or one inside it, leaves the tree or can no longer take focus,
/// and focus shows, focus moves on within its route, to the stop now in its
/// place, else the one before it, else the group's entry, a level up when the
/// group has gone or has nothing that can take focus, and so on up to the
/// route's own children. When none of them can take focus, Flutter's own
/// landing stands.
///
/// It also observes the keys, without handling any, so the keys still reach
/// the focus tree and, when nothing there uses them, the system:
/// - an arrow or Tab, to tell a held key from one pressed again
///   ([FocusEngineController.isRepeating]);
/// - every key going down, as the viewer acting: a focus the engine was still
///   waiting to give, for a request to enter a group that has no stop yet
///   ([FocusEngineController.requestEntry]), for an entry that brought a
///   group's remembered stop back into its lazy list (`FocusGroup.revealOrder`)
///   or for an `InitialFocus` whose stop has not mounted, is dropped once a
///   key has gone down, Back, OK and Menu included. A key repeat never drops
///   one (1D Ruling 42), and nor does a volume or mute key, which sets the
///   device, not the screen (1D Ruling 52). An app's own wait reads the same
///   count ([FocusEngineController.keyDowns]), and reads its route as these
///   waits do ([FocusEngineController.isShown]).
///
/// It owns the scroll that brings focus into view. Each stop its policy
/// focuses, by an arrow, by Tab or by a request to enter it, is revealed once
/// in each scrollable between the stop and its route, where the groups'
/// reveal policies put it (`ScrollReveal`). The reveal glides over
/// [revealDuration] on a single press, and jumps while the press is part of a
/// run or Reduce Motion is on, and for a request to enter a stop. Whether the
/// device is a TV comes from the [InputModality] above the engine: the app
/// builds the engine inside its input modality scope.
class FocusEngine extends StatefulWidget {
  const FocusEngine({
    super.key,
    this.revealDuration = kFocusRevealDuration,
    required this.child,
  });

  /// How long a reveal of the engine's own takes when it glides. Zero makes
  /// every reveal a jump.
  final Duration revealDuration;

  /// The widget below this engine: the app's navigator and what is around it.
  final Widget child;

  /// The engine above [context].
  ///
  /// Throws when there is none. It makes [context] depend on nothing: an
  /// engine is the same for as long as it is in the tree.
  static FocusEngineController of(BuildContext context) {
    final scope = context.getInheritedWidgetOfExactType<_FocusEngineScope>();
    if (scope == null) {
      throw FlutterError.fromParts(<DiagnosticsNode>[
        ErrorSummary('No FocusEngine found above this context.'),
        ErrorDescription(
          'FocusEngine.of() was called with a context that has no FocusEngine '
          'above it. The app builds one above its navigator, and pumpNf builds '
          'one for a test.',
        ),
        context.describeElement('The context used was'),
      ]);
    }
    return scope.controller;
  }

  @override
  State<FocusEngine> createState() => _FocusEngineState();
}

/// What the code outside a [FocusEngine] can ask of it.
final class FocusEngineController {
  FocusEngineController._(this._registry, this._policy);

  final FocusRegistry _registry;

  final SpatialTraversalPolicy _policy;

  /// The id of the group a request to enter is still waiting on, or null.
  String? _pendingGroupId;

  /// The entry still waiting for a stop that its group was asked to bring
  /// back into its lazy list (Ruling 3B-31): the group, the stop's id, and
  /// whether the press that entered was Up or Down. Null when none waits.
  ///
  /// The engine waits for one entry at a time: this or [_pendingGroupId],
  /// never both.
  ({GroupEntry group, String stopId, bool vertical})? _pendingStop;

  /// How many keys had gone down when the waiting entry began
  /// (`FocusRegistry.keyDowns`).
  int _pendingKeyDowns = 0;

  /// Whether a check of the waiting request to enter a group is due after a
  /// frame ([_watchPending]).
  bool _watchingPending = false;

  /// Whether the engine has left the tree.
  bool _closed = false;

  /// Whether the move in progress is part of a run of moves: it came from a
  /// key repeat of an arrow or of Tab, or less than [kRepeatWindow] after the
  /// move before it, by an arrow or by Tab. A run reveals with a jump, so the
  /// screen keeps up with the key.
  ///
  /// Between moves it tells of the last one. A request to enter a stop is not
  /// a move: it leaves this as it was.
  bool get isRepeating => _registry.pressRepeating;

  /// How many keys have gone down under the engine: every key going down,
  /// Back, OK and Menu included, but never a key repeat (1D Ruling 42), nor a
  /// volume or mute key, which sets the device, not the screen (1D Ruling 52).
  /// A Back that the system sends without a key counts as one.
  ///
  /// A focus that waits to be given ends once a key has gone down, as the
  /// viewer has acted: the engine's own waits compare this count with what it
  /// was as they began ([requestEntry], `InitialFocus`). So does an app's wait
  /// that the engine can't hold, one that ends on a stop the app picks as its
  /// data lands, as a grid page's Retry does (plan 3B, Ruling 3B-44). The key
  /// a press is handled for has been counted by then, so the press that starts
  /// a wait never ends it. Such a wait reads [isShown] too before it moves
  /// focus, as the engine's waits read a route.
  int get keyDowns => _registry.keyDowns;

  /// Whether [route] is shown: it is current, and so is every route around
  /// it, the route of each navigator its navigator is nested in. It is the
  /// route a viewer moves in, as the engine's own waits read a route
  /// ([requestEntry], an entry waiting for a stop brought back, and
  /// `InitialFocus`). A tab's route under a page, a dialog or the player that
  /// the app's own navigator shows over the shell is not shown, though it
  /// stays current in its own navigator (1D Ruling 41).
  ///
  /// It reads the route itself, so a route with no stop or group, which the
  /// engine keeps nothing for, answers as one with some does. It takes no
  /// dependency, and tells of the routes around as the last frame left them:
  /// a page pushed over the shell is seen from the frame after its push.
  /// A null route, for a context in none, is always shown.
  ///
  /// An app's own wait to give focus reads it beside [keyDowns], as a grid
  /// page's Retry does (plan 3B, Rulings 3B-54 and 3B-67).
  bool isShown(ModalRoute<Object?>? route) =>
      route == null || routeIsShown(route);

  /// Focuses the stop registered under [stopId] on the route that [routeKey]
  /// names ([FocusMemory.routeKeyOf]), and says whether it did.
  ///
  /// It does nothing, and says false, when no such stop is mounted, or when it
  /// cannot take focus. A route rebuilt under the same page key is the same
  /// route here, so a stop remembered by its route's key and id is found again.
  ///
  /// The stop is revealed with a jump. Asked during a press, as from a group's
  /// `onEdge`, it is part of that press and keeps its pace.
  bool focusStop(Object routeKey, String stopId) {
    final stop = _registry.rootWithKey(routeKey)?.stopWithId(stopId);
    if (stop == null) return false;
    final node = stop.node;
    if (node.parent == null || !node.canRequestFocus) return false;
    _policy.focus(stop);
    return true;
  }

  /// Focuses a stop under the group registered as [groupId] now, and says
  /// true; or, when the group has no stop that can take focus, waits for one
  /// and says false. The shell's rail moves focus into the content with it.
  ///
  /// The group is the one registered under [groupId] on a current route, or in
  /// no route; of several, the one on the outermost route. The stop is:
  /// - with a navigator nested in the group, a stop of that navigator's
  ///   current route: the stop focused last there, else the stop its
  ///   `InitialFocus` names, else its first stop;
  /// - without one, or when that route has none that can take focus, the
  ///   group's own entry by its [FocusEntry]: its remembered stop, else its
  ///   first.
  ///
  /// Either way, a stop that falls in a `tabs` group lands on the group's
  /// selected stop instead, as any entry from outside does (1D Rulings 31 and
  /// 36). It never focuses a stop outside the group (1D Ruling 3).
  ///
  /// When no stop under the group can take focus, as when the group has not
  /// mounted, its content is still loading or its route is covered, the
  /// request waits. Once a frame has mounted a stop under the group, that stop
  /// is focused as above, unless a key has gone down in between, Back, OK and
  /// Menu included: the viewer has acted, and the request is dropped. A key
  /// repeat never drops it (1D Ruling 42), nor does a volume or mute key (1D
  /// Ruling 52), nor the key that made the request, which went down before
  /// it. A later request takes the place of a waiting one, and [cancelEntry]
  /// drops it.
  ///
  /// A group entered by its memory whose remembered stop is not mounted, and
  /// that can bring it back (`FocusGroup.revealOrder`), is asked to, and the
  /// request waits for that stop alone: it lands on the stop once a frame has
  /// mounted it, else on the group's first after that frame, and says false.
  /// It is then the one entry waiting, with no wait for the group beside it
  /// (Ruling 3B-31). A group with no child to enter yet, as one whose content
  /// is still loading, is asked for nothing: the request waits for its
  /// content, as for any group, and once that has come, its entry brings the
  /// stop back and waits for it as above (Ruling 3B-38).
  ///
  /// The stop is revealed with a jump. Asked during a press, as from a group's
  /// `onEdge`, it is part of that press and keeps its pace.
  bool requestEntry(String groupId) {
    _pendingGroupId = null;
    _pendingStop = null;
    if (_enter(groupId)) return true;
    // The entry waits for a remembered stop it brought back.
    if (_pendingStop != null) return false;
    _pendingGroupId = groupId;
    _pendingKeyDowns = _registry.keyDowns;
    _watchPending();
    return false;
  }

  /// Focuses a stop under the group registered as [groupId] as a press of
  /// [direction] from [from] would enter the group if its entry were
  /// [FocusEntry.nearest], whatever its own entry, and says whether the press
  /// was used (plan 3T, Rulings 3T-5 and 3T-25). A group's `onEdge` moves
  /// focus across with it to what lies at the same height, as U3's two
  /// columns do on a TV (TVN-15), where [requestEntry] takes the group's own
  /// entry.
  ///
  /// The group is the one [requestEntry] finds under [groupId]. The press is
  /// built as the engine builds one for a key, from the stop that [from] is
  /// or is in: from that stop's box, with its text direction, and with
  /// [direction] the screen's side, as `onEdge` hands it. So in a
  /// right-to-left page the end is Left, and a tie breaks as the stop's own
  /// press would break it. Like a key's press, it compares the boxes of one
  /// route: the engine measures each route's boxes in that route's own space.
  ///
  /// At the group's own level it takes the child that lies nearest that way,
  /// by the band and beam rules, else, with no child that way, the one whose
  /// centre lies nearest the stop's. A child that is a group is entered by
  /// its own rule, as a press enters one: a remembered group on its
  /// remembered stop, a first group on its first, a nearest group on its
  /// nearest. A stop that falls in a `tabs` group lands on the group's
  /// selected stop instead, as any entry does (1D Rulings 31 and 36). It
  /// never focuses a stop outside the group (1D Ruling 3), and it enters what
  /// the group holds on its own route, never a navigator nested in it, which
  /// [requestEntry] enters. A press of Up or Down never enters a rail.
  ///
  /// It says false, and focuses nothing, when no stop under the group can
  /// take focus, when the group is not built, when [from] is in no stop, or
  /// when [from]'s stop and the group are on different routes, as a stop on
  /// a page and a group on a navigator nested in it are: their boxes are
  /// measured in two spaces, and can't be compared (Ruling 3T-29). From an
  /// `onEdge`, that false hands the press on to the groups around. Unlike
  /// [requestEntry], it never waits for the group: it stands for a press,
  /// which is over by the time a stop could mount.
  ///
  /// A group below the group's own level, entered by its memory, whose
  /// remembered stop is not mounted and that can bring it back
  /// (`FocusGroup.revealOrder`), is asked to, as a press's entry asks it
  /// (Ruling 3B-31). The entry waits for that stop, and lands on it once a
  /// frame has mounted it, else on that group's first after that frame. It
  /// then says true, the press being used, where [requestEntry] says false:
  /// it is asked from an `onEdge`, and a false answer there would let the
  /// edge rule hand the press on to the groups around, whose `onEdge` could
  /// move focus before the waiting entry lands and takes it back.
  ///
  /// It takes the place of an entry still waiting, whatever it says, as a
  /// later [requestEntry] does.
  ///
  /// Outside a press it is an entry of its own: it measures the boxes where
  /// they lie now, and the stop is revealed with a jump. Asked during a press,
  /// as from a group's `onEdge`, it is part of that press and keeps its pace.
  bool requestEntryNear(
    String groupId, {
    required FocusNode from,
    required TraversalDirection direction,
  }) {
    _pendingGroupId = null;
    _pendingStop = null;
    final group = _registry.currentGroupWithId(groupId);
    final stop = _registry.stopAround(from);
    if (group == null || stop == null || !identical(stop.root, group.root)) {
      return false;
    }
    return _policy.enterNear(group, stop, direction);
  }

  /// Drops the entry that is still waiting, if there is one: a request to
  /// enter a group ([requestEntry]), or an entry waiting for a remembered stop
  /// its group brought back (`FocusGroup.revealOrder`). The stop it waits for
  /// is not focused when it mounts. With nothing waiting it does nothing, and
  /// a request made after it waits as any other does (1D Ruling 55).
  ///
  /// The code that asked calls it once the entry no longer applies: an
  /// overlay that closes while its request waits, or a shell that puts focus
  /// back on its own item instead.
  void cancelEntry() {
    _pendingGroupId = null;
    _pendingStop = null;
  }

  /// Focuses the stop a request to enter [groupId] lands on, and says whether
  /// there was one.
  bool _enter(String groupId) {
    final group = _registry.currentGroupWithId(groupId);
    final stop = group == null ? null : _policy.entryInto(group);
    if (stop == null) return false;
    _policy.focus(stop);
    return true;
  }

  /// How many entries have waited for a stop that a group brought back. Each
  /// has its own check after a frame, which acts only while its wait is the
  /// latest ([_landStop]; Ruling 3B-38).
  int _stopWaits = 0;

  /// Leaves an entry waiting for the stop [stopId] of [group], which the
  /// group has just been asked to bring back into its lazy list; [vertical]
  /// says whether the press that entered was Up or Down (Ruling 3B-31). It
  /// takes the place of whatever entry was waiting.
  ///
  /// It is checked once, by a check of its own after the next frame, which it
  /// asks for: the stop mounts in that frame or not at all. The check of a
  /// request's group wait never lands it: one due in the same microtasks
  /// would come before the frame that lays the stop out (Ruling 3B-38).
  void _waitForStop(GroupEntry group, String stopId, bool vertical) {
    _pendingGroupId = null;
    _pendingStop = (group: group, stopId: stopId, vertical: vertical);
    _pendingKeyDowns = _registry.keyDowns;
    final wait = ++_stopWaits;
    afterFrameFocus(() => _landStop(wait), requestFrame: true);
  }

  /// Lands the entry waiting for a stop, once the frame after its wait began
  /// is done, if [wait] is still the latest and nothing has dropped it: on
  /// the stop when that frame has mounted it, else on its group's first
  /// (`SpatialTraversalPolicy.waitedEntry`). A key gone down since drops it.
  void _landStop(int wait) {
    final stop = _pendingStop;
    if (wait != _stopWaits || stop == null || _closed) return;
    _pendingStop = null;
    if (_registry.keyDowns != _pendingKeyDowns) return; // the viewer acted
    final landing = _policy.waitedEntry(
      stop.group,
      stop.stopId,
      vertical: stop.vertical,
    );
    if (landing != null) _policy.focus(landing);
  }

  /// Checks the waiting request to enter a group once the next frame is done,
  /// and again after each frame until it is focused or dropped. An entry that
  /// waits for a stop brought back has a check of its own ([_landStop]).
  void _watchPending() {
    if (_watchingPending || _closed) return;
    _watchingPending = true;
    afterFrameFocus(() {
      _watchingPending = false;
      final groupId = _pendingGroupId;
      if (groupId == null || _closed) return;
      if (_registry.keyDowns != _pendingKeyDowns) {
        _pendingGroupId = null; // the viewer acted while it waited
        return;
      }
      if (_enter(groupId)) {
        _pendingGroupId = null;
      } else if (_pendingGroupId != null) {
        // Still waiting: the entry brought no stop back, which would wait on
        // its own.
        _watchPending();
      }
    });
  }

  /// The engine has left the tree: nothing it waits for is focused.
  void _close() {
    _closed = true;
    cancelEntry();
  }

  /// What the last press or entry cost.
  @visibleForTesting
  FocusPressStats get debugLastPress => FocusPressStats(
    visited: _registry.visited,
    reveals: _registry.reveals,
    jumped: _registry.jumped,
  );
}

/// What one press of an arrow, or of Tab, cost the focus engine.
///
/// A request to enter a stop outside a press, as
/// [FocusEngineController.focusStop], [FocusEngineController.requestEntry],
/// [FocusEngineController.requestEntryNear] and `InitialFocus` make, is
/// counted as a press of its own, whose reveals jump.
/// One made during a press, as from a group's `onEdge`, counts toward that
/// press.
@immutable
final class FocusPressStats {
  const FocusPressStats({
    required this.visited,
    required this.reveals,
    required this.jumped,
  });

  /// How many boxes the press measured, of stops and of groups. Each is
  /// measured at most once.
  final int visited;

  /// How many reveals of its own the engine made for the press: the
  /// scrollables it scrolled to bring the stop it moved to into view.
  final int reveals;

  /// Whether the engine's reveals for the press jumped instead of gliding.
  final bool jumped;

  @override
  bool operator ==(Object other) =>
      other is FocusPressStats &&
      other.visited == visited &&
      other.reveals == reveals &&
      other.jumped == jumped;

  @override
  int get hashCode => Object.hash(visited, reveals, jumped);

  @override
  String toString() =>
      'FocusPressStats(visited: $visited, reveals: $reveals, jumped: $jumped)';
}

/// The registry of the focus engine above [context], or null when there is
/// none. It makes [context] depend on the engine.
///
/// Internal to nightfall's focus code: a `FocusStop` registers through it.
FocusRegistry? focusRegistryOf(BuildContext context) =>
    context.dependOnInheritedWidgetOfExactType<_FocusEngineScope>()?.registry;

/// The traversal policy of the focus engine above [context], the instance the
/// engine installs, or null when there is no engine. It makes [context] depend
/// on the engine.
///
/// Internal to nightfall: a focus group installs this same instance, so the
/// whole app below the engine moves by one policy. `NfHero` reads it too: its
/// Tab order sorts the hero's parts in their own order and hands every move
/// to this policy (plan 3C, Ruling 3C-62).
SpatialTraversalPolicy? focusPolicyOf(BuildContext context) =>
    context.dependOnInheritedWidgetOfExactType<_FocusEngineScope>()?.policy;

/// The focus memory of the engine above [context], or null when there is no
/// engine. It makes [context] depend on nothing.
///
/// Internal to nightfall's focus code: `FocusMemory.of` reads it.
FocusMemory? focusMemoryOf(BuildContext context) =>
    context.getInheritedWidgetOfExactType<_FocusEngineScope>()?.registry.memory;

/// Runs [action] once the frame in progress, or else the next one, is done,
/// and Flutter has applied the focus changes asked for during it, its
/// autofocus among them.
///
/// [action] runs in a microtask scheduled from a post-frame callback (1D
/// Ruling 5). Flutter applies an autofocus in a microtask of its own,
/// scheduled during the frame, and that runs first. The pending changes are
/// also applied just before [action], in case one was asked for after that,
/// from another post-frame callback.
///
/// The focus code decides a focus it waits to give here, for `InitialFocus` or
/// a request to enter a group. An overlay's route gives focus to its first
/// control and back to its opener here, and a text field here acts on its
/// keyboard's action once an entry has closed and the route has given focus
/// back. An app that moves focus after a frame of its own uses it too: the
/// shell hands focus to the TV rail after a tab has changed.
///
/// A post-frame callback does not ask for a frame, so on an app at rest
/// [action] waits for the next frame that something else asks for. That is how
/// the kit's own waits want it: a request to enter a group checks again after
/// each frame until it is met, and must not make a frame of its own each time.
/// A caller that asks for focus outside a frame, from a key handler, and needs
/// the hand-off now, passes [requestFrame].
void afterFrameFocus(VoidCallback action, {bool requestFrame = false}) {
  final scheduler = SchedulerBinding.instance;
  scheduler.addPostFrameCallback((_) {
    scheduleMicrotask(() {
      FocusManager.instance.applyFocusChangesIfNeeded();
      action();
    });
  });
  if (requestFrame) scheduler.ensureVisualUpdate();
}

class _FocusEngineState extends State<FocusEngine> with WidgetsBindingObserver {
  final FocusRegistry _registry = FocusRegistry();
  // The policy leaves an entry that brought a remembered stop back with the
  // controller, which lands it after the frame (Ruling 3B-31).
  late final SpatialTraversalPolicy _policy = SpatialTraversalPolicy(
    _registry,
    waitForStop: (group, stopId, vertical) =>
        _controller._waitForStop(group, stopId, vertical),
  );
  late final FocusEngineController _controller = FocusEngineController._(
    _registry,
    _policy,
  );

  @override
  void initState() {
    super.initState();
    _registry.revealDuration = widget.revealDuration;
    HardwareKeyboard.instance.addHandler(_watchKey);
    // Before the app's router, which is below: each hears a Back in its turn. An
    // app without one takes a Back itself, before this, while it can go back.
    WidgetsBinding.instance.addObserver(this);
    FocusManager.instance.addListener(_rememberFocus);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // The engine depends on the modality, and hears when the device turns out
    // to be a TV, and when focus starts or stops showing, which the focus
    // recovery waits for (1D Ruling 46). Its stops do not: a change of focus
    // visibility rebuilds the engine alone.
    final modality = InputModality.of(context);
    _registry
      ..television = modality.television
      ..focusVisible = modality.focusVisible;
  }

  @override
  void didUpdateWidget(FocusEngine oldWidget) {
    super.didUpdateWidget(oldWidget);
    _registry.revealDuration = widget.revealDuration;
  }

  @override
  void dispose() {
    FocusManager.instance.removeListener(_rememberFocus);
    WidgetsBinding.instance.removeObserver(this);
    HardwareKeyboard.instance.removeHandler(_watchKey);
    _controller._close();
    super.dispose();
  }

  /// Remembers the stop that has focus now, if it is one of this engine's,
  /// whoever gave it focus: a press, a tap, an autofocus or the app.
  void _rememberFocus() {
    final node = FocusManager.instance.primaryFocus;
    final stop = node == null ? null : _registry.stopAround(node);
    if (stop != null) _registry.rememberFocus(stop);
  }

  /// The key observer. It notes whether an arrow or Tab is repeating, and
  /// counts every key going down (`FocusRegistry.keyDowns`), which ends a
  /// focus the engine was waiting to give. [HardwareKeyboard] calls its
  /// handlers before the focus tree sees the key, so the press the key makes
  /// knows, and a wait that the key itself starts begins after it was counted.
  ///
  /// A key repeat is not counted: a held key was counted when it went down,
  /// and an options menu that a held OK opens still gets its stop (1D Ruling
  /// 42). Nor is a volume or mute key: it sets the device, not the screen, and
  /// a press while a screen loads would otherwise leave nothing focused (1D
  /// Ruling 52).
  bool _watchKey(KeyEvent event) {
    final key = event.logicalKey;
    if (_movesByRepeat(key)) {
      _registry.keyRepeating = event is KeyRepeatEvent;
    }
    if (event is KeyDownEvent && !_setsDevice(key)) _registry.countKeyDown();
    // Never handled: this only watches. Returning true would tell the platform
    // that the app used the key, and a key nothing used would not go on to the
    // system.
    return false;
  }

  /// A Back that the system sends by itself: the viewer has acted, as with a key.
  /// From Android 13 on a remote's Back comes so and never as a key, to an app
  /// that takes the system's own Back (`enableOnBackInvokedCallback`). Before that
  /// it comes after its key and counts twice, once each before a wait it starts.
  @override
  Future<bool> didPopRoute() {
    _registry.countKeyDown();
    // Never taken: this only watches.
    return SynchronousFuture<bool>(false);
  }

  @override
  Widget build(BuildContext context) {
    return _FocusEngineScope(
      registry: _registry,
      policy: _policy,
      controller: _controller,
      child: FocusTraversalGroup(
        policy: _policy,
        child: FocusRecovery(child: widget.child),
      ),
    );
  }
}

/// Whether [key] moves focus each time it repeats, held down: an arrow, which
/// a remote's D-pad sends and so does a game controller's, or Tab.
bool _movesByRepeat(LogicalKeyboardKey key) => switch (key) {
  LogicalKeyboardKey.arrowUp ||
  LogicalKeyboardKey.arrowDown ||
  LogicalKeyboardKey.arrowLeft ||
  LogicalKeyboardKey.arrowRight ||
  LogicalKeyboardKey.tab => true,
  _ => false,
};

/// Whether [key] sets the device rather than the screen: a volume key, or
/// mute. Such a key going down ends no focus the engine waits to give (1D
/// Ruling 52); `InputModalityScope` shows no focus for it either, as it is
/// none of the keys that steer.
bool _setsDevice(LogicalKeyboardKey key) => switch (key) {
  LogicalKeyboardKey.audioVolumeUp ||
  LogicalKeyboardKey.audioVolumeDown ||
  LogicalKeyboardKey.audioVolumeMute => true,
  _ => false,
};

/// Publishes an engine's registry, policy and controller to the widgets below
/// it.
class _FocusEngineScope extends InheritedWidget {
  const _FocusEngineScope({
    required this.registry,
    required this.policy,
    required this.controller,
    required super.child,
  });

  final FocusRegistry registry;

  final SpatialTraversalPolicy policy;

  final FocusEngineController controller;

  // One engine keeps one registry, so this never notifies: a dependent hears
  // only of a different engine above it.
  @override
  bool updateShouldNotify(_FocusEngineScope oldWidget) =>
      !identical(registry, oldWidget.registry);
}
