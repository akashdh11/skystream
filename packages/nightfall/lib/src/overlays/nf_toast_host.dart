import 'dart:async' show Timer, scheduleMicrotask;
import 'dart:collection' show Queue;
import 'dart:math' as math;

import 'package:flutter/foundation.dart'
    show
        ChangeNotifier,
        FlutterError,
        ValueGetter,
        ValueListenable,
        VoidCallback,
        internal;
import 'package:flutter/scheduler.dart' show SchedulerBinding, SchedulerPhase;
import 'package:flutter/widgets.dart';

import '../adaptive/adaptive_types.dart' show DeviceClass;
import '../tokens/nf_motion.dart' show NfMotion;
import '../tokens/nf_sizes.dart' show NfSizes;
import '../tokens/nf_spacing.dart' show NfSpacing;
import '../tokens/nf_tokens.dart' show NfContext;
import '../tokens/nf_units.dart' show tvPx;
import 'nf_toast.dart';

/// What shows a toast, so that app services need no [BuildContext] to tell the
/// person something: `NfToastController` implements it, and `NfToasts.of` finds
/// the one a screen has.
abstract interface class NfToasts {
  /// Queues [toast] to be shown. One toast shows at a time, in the order they
  /// came, and at most four are held, the one that shows included: a fifth
  /// pushes out the oldest that waits.
  ///
  /// With [instead] it takes that toast's place, where that is up or waits
  /// still: what was said is no longer so, as "24 episodes marked" once that
  /// was undone.
  void show(NfToast toast, {NfToast? instead});

  /// The toasts of the nearest [NfToastHost] or [NfToastRelay] above [context].
  ///
  /// It does not make [context] depend on the host: it is for a callback or an
  /// `initState`, and a host that is given another controller later does not
  /// reach a widget that kept this one. Throws a [FlutterError] when there is no
  /// host above [context].
  static NfToasts of(BuildContext context) =>
      maybeOf(context) ??
      (throw FlutterError(
        'NfToasts.of() was called with a context that has no NfToastHost '
        'above it. The app puts one above its navigator.',
      ));

  /// As [of], or null when there is no host above [context].
  static NfToasts? maybeOf(BuildContext context) =>
      context.getInheritedWidgetOfExactType<_NfToastScope>()?.toasts;
}

/// The queue and the clock of the toasts (FB-TOAST): one toast shows at a time,
/// the rest wait their turn, and each stays for its `NfToast.effectiveDuration`.
///
/// The controller holds at most four toasts, the one that is up included
/// (FB-TOAST: "up to 4 · a fifth pushes the oldest out"; 1C Ruling 143). A fifth
/// pushes out the one that has waited longest, and never the one that is up, nor
/// one that [NfToast.waits] while another can go.
///
/// ## Time
///
/// A toast's time counts from the moment it starts to enter: it is armed as the
/// toast becomes [current], not as it was shown, so a toast that waited behind
/// others gets all of its time. When it is over, or [dismissCurrent] is called,
/// [current] goes null, and the next toast starts `NfMotion.exit` later (120 ms),
/// when the one that left has faded.
///
/// A pointer over the card holds the clock, and when the pointer leaves the toast
/// stays `NfMotion.toastLinger` more (1.5 s), however long it was held. The
/// timers are plain [Timer]s. They keep running while the host is suppressed,
/// and they run only while a host shows this controller: nothing counts down
/// that nobody can see, and a host that is taken away takes the timers with
/// it. A toast shown before any host exists waits for one.
///
/// **A toast that [NfToast.waits]** never starts while every host is suppressed.
/// It keeps its place in line, the others go past it, and it starts when it can
/// be seen. One that is up as the host is suppressed goes back to the front of
/// the line and gets its whole time again.
///
/// While a screen reader is on (`MediaQuery.accessibleNavigationOf`, which
/// the host passes on), a toast with an action holds its clock until it is
/// used or dismissed, as Flutter's own snack bar keeps an action up: the time
/// it takes to find the action with a screen reader is not 6 s (1C Ruling 154;
/// WCAG 2.2.1). It holds only where its action is drawn, so never on a TV,
/// which drops the action, and a screen reader can always dismiss the card
/// (1C Ruling 159). One without an action keeps its time. When the screen
/// reader goes off with such a toast up, its time starts again from the full
/// `NfToast.effectiveDuration`.
///
/// ## Ownership
///
/// The controller is a service object, created by the app and given to the
/// host. The host never disposes a controller it was given; [dispose] cancels
/// the timers.
///
/// ## In a frame
///
/// A toast may be shown from anywhere, an `initState` included. In the middle of
/// a frame a listener may not mark a widget dirty, so [show] then tells its
/// listeners, and starts the toast, when the frame has ended. For that it asks
/// the scheduler whether a frame is in progress, so it needs the Flutter binding
/// that every widget test has; a test of a service that holds a controller, and
/// has no binding, shows toasts through a fake `NfToasts` instead.
class NfToastController extends ChangeNotifier implements NfToasts {
  /// A controller with nothing showing.
  NfToastController();

  static const NfMotion _motion = NfMotion();

  /// How many toasts the controller holds, the one that is up included.
  static const int _capacity = 4;

  /// The toasts that wait for their turn, the first to come first.
  final Queue<NfToast> _waiting = Queue<NfToast>();

  NfToast? _current;

  /// Which toast is up, counted from 1, so that two toasts that are the same
  /// object are two to the host: the card of the first is not the card of the
  /// second.
  int _generation = 0;

  /// The clock: the time left on [_current], else the pause before the next
  /// toast starts. Null while a pointer holds the toast, while no host shows
  /// the controller, and while nothing is up.
  Timer? _timer;

  /// The hosts that show this controller: what each says of itself, whether it
  /// is suppressed and draws nothing now.
  final List<ValueGetter<bool>> _hosts = [];

  /// Whether nobody can see a toast now, though a host is there.
  bool get _hidden => _hosts.every((hidden) => hidden());

  /// Whether a toast in line [NfToast.waits]: then the hosts have to say when
  /// one can be seen again.
  bool get _hasPatient => _waiting.any((toast) => toast.waits);

  /// Whether a pointer is over the card of [_current].
  bool _held = false;

  /// Whether a toast with an action holds its clock, as the last host to tell
  /// said ([_setHolding]): a screen reader is on where the action is drawn.
  bool _holding = false;

  bool _disposed = false;

  /// Whether a wake is waiting for the end of the frame in progress.
  bool _wakeQueued = false;

  /// The toast that is up: entering, resting, or about to leave. Null between
  /// toasts, and while nothing shows.
  NfToast? get current => _current;

  /// How many toasts wait for their turn, not counting [current].
  int get queued => _waiting.length;

  /// Whether a toast with this [message] is up or waits for its turn: for a
  /// caller that would only say the same once more.
  bool says(String message) =>
      _current?.message == message ||
      _waiting.any((toast) => toast.message == message);

  /// After [dispose] nothing happens: who shows it may have worked on for longer
  /// than the screen that it was for.
  @override
  void show(NfToast toast, {NfToast? instead}) {
    if (_disposed) return;
    if (instead != null && identical(_current, instead)) {
      _waiting.addFirst(toast);
      // Its listeners are told, which a frame in progress doesn't allow.
      return _building() ? scheduleMicrotask(() => _endIf(instead)) : _end();
    }
    if (instead != null && _waiting.any((it) => identical(it, instead))) {
      final waiting = [
        for (final it in _waiting) identical(it, instead) ? toast : it,
      ];
      _waiting
        ..clear()
        ..addAll(waiting);
    } else {
      _waiting.add(toast);
    }
    while (_waiting.length + (_current == null ? 0 : 1) > _capacity) {
      _waiting.remove(_firstToPass ?? _waiting.first);
    }
    // In the middle of a frame a listener may not mark a widget dirty, and a
    // toast is shown from an `initState` as well as from a callback (1C
    // Ruling 141): the news waits for the end of the frame.
    if (_building()) {
      _wakeLater();
    } else {
      _wake();
    }
  }

  /// Ends the toast that is up, as a tap on it does. Nothing happens when none
  /// is.
  ///
  /// It tells the listeners at once, which a build may not: the host tells
  /// itself after the frame, but a listener elsewhere would be told in the middle
  /// of it. So call it from a callback, and not from a build.
  void dismissCurrent() {
    if (_current != null) _end();
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    _timer = null;
    super.dispose();
  }

  /// The first in line that doesn't [NfToast.waits], or null.
  NfToast? get _firstToPass =>
      _waiting.where((toast) => !toast.waits).firstOrNull;

  /// Starts the next toast in line and says so, if there is one and a host to
  /// show it. While every host is suppressed the ones that wait are passed over.
  bool _next() {
    if (_disposed || _hosts.isEmpty) return false;
    final next = _hidden ? _firstToPass : _waiting.firstOrNull;
    if (next == null) return false;
    _waiting.remove(next);
    _current = next;
    _generation++;
    _held = false;
    _arm(next.effectiveDuration);
    notifyListeners();
    return true;
  }

  /// A host is suppressed, or draws again.
  void _hiddenChanged() {
    if (_disposed || _hosts.isEmpty) return;
    if (_hidden) {
      if (_putBack()) _wake();
    } else if (_current == null && _hasPatient) {
      _wake();
    }
  }

  /// Puts the toast that is up back in line, at the front, if it is one that
  /// [NfToast.waits], and says whether it did.
  bool _putBack() {
    final current = _current;
    if (current == null || !current.waits) return false;
    _timer?.cancel();
    _timer = null;
    _held = false;
    _current = null;
    _waiting.addFirst(current);
    return true;
  }

  /// Runs the clock for [after], and then ends the toast; or, for a toast with
  /// an action while a screen reader is on where the action is drawn, stops it:
  /// that toast stays until it is used or dismissed (1C Rulings 154 and 159).
  void _arm(Duration after) {
    if (_disposed) return;
    _timer?.cancel();
    _timer = _holdsForScreenReader ? null : Timer(after, _expire);
  }

  /// Whether the toast that is up holds its clock for a screen reader.
  bool get _holdsForScreenReader => _holding && _current?.action != null;

  /// A host says whether a toast with an action holds its clock: a screen
  /// reader is on, and the host draws the action, which a TV does not. A toast
  /// with an action that is up stops its clock as that turns true, and starts
  /// it again, from its full time, as it turns false, unless a pointer holds it.
  ///
  /// It never notifies: a host calls it as it builds.
  void _setHolding(bool on) {
    if (on == _holding) return;
    _holding = on;
    final current = _current;
    if (current == null || current.action == null || _held || _hosts.isEmpty) {
      return;
    }
    if (on) {
      _timer?.cancel();
      _timer = null;
    } else {
      _arm(current.effectiveDuration);
    }
  }

  void _expire() {
    _timer = null;
    _end();
  }

  /// [toast] goes, if it is up still.
  void _endIf(NfToast toast) {
    if (identical(_current, toast)) _end();
  }

  /// The toast that is up goes. The next one waits for it to fade.
  void _end() {
    if (_disposed) return;
    _timer?.cancel();
    _current = null;
    _held = false;
    _timer = _hosts.isEmpty ? null : Timer(_motion.exit, _faded);
    notifyListeners();
  }

  /// The toast that left has faded: the next one may start.
  void _faded() {
    _timer = null;
    _next();
  }

  /// The card of toast number [generation] is tapped.
  void _dismiss(int generation) {
    if (_current != null && generation == _generation) _end();
  }

  /// A pointer comes over the card of toast number [generation]: the clock
  /// stops.
  void _pause(int generation) {
    if (_current == null || generation != _generation || _held) return;
    _held = true;
    _timer?.cancel();
    _timer = null;
  }

  /// The pointer leaves the card of toast number [generation], or the card is
  /// taken away with the pointer over it: the toast stays a little longer, or
  /// for as long as a screen reader holds it.
  ///
  /// It never notifies, because a card that is taken away calls it while the
  /// tree is being taken apart.
  void _resume(int generation) {
    if (!_held || generation != _generation) return;
    _held = false;
    if (_current != null && _hosts.isNotEmpty) _arm(_motion.toastLinger);
  }

  /// A host shows this controller from now on. [hidden] says whether it is
  /// suppressed.
  void _attach(ValueGetter<bool> hidden) {
    _hosts.add(hidden);
    if (_hosts.length != 1) return;
    if (_hidden && _putBack()) {
      _wakeLater();
    } else if (_current != null) {
      // It was up when the last host went: it starts to enter again.
      _arm(_current!.effectiveDuration);
    } else if (_waiting.isNotEmpty && _timer == null) {
      // Not now: the first host is being built, and a listener may not be told
      // that something changed in the middle of a build.
      _wakeLater();
    }
  }

  /// Starts the next toast if nothing is up and somebody can see it, and
  /// otherwise tells the listeners that the queue changed.
  void _wake() {
    if (_current == null && _timer == null && _next()) return;
    notifyListeners();
  }

  /// [_wake] when the frame in progress has ended, once for any number of calls.
  void _wakeLater() {
    if (_wakeQueued) return;
    _wakeQueued = true;
    scheduleMicrotask(() {
      _wakeQueued = false;
      if (!_disposed) _wake();
    });
  }

  /// A host stops showing this controller. With none left the clock stops, and
  /// whatever is up stays up for the next host.
  void _detach(ValueGetter<bool> hidden) {
    _hosts.remove(hidden);
    if (_hosts.isNotEmpty) return;
    _timer?.cancel();
    _timer = null;
    _held = false;
  }
}

/// The toast being drawn: the toast, and which one of the controller's it is.
typedef _Drawn = ({NfToast toast, int generation});

/// Whether a frame is in the middle of its build, layout or paint. A widget
/// cannot be marked dirty then, and the boxes are not settled.
bool _building() =>
    SchedulerBinding.instance.schedulerPhase ==
    SchedulerPhase.persistentCallbacks;

/// Calls [again] when the frame in progress has ended.
void _later(VoidCallback again) =>
    SchedulerBinding.instance.addPostFrameCallback((_) => again());

/// The toast host (FB-TOAST): draws the toasts of a controller above [child],
/// which is the app's navigator, so that a toast draws over a scrim and over
/// every overlay. The app builds one in its `MaterialApp.builder`.
///
/// ## Layer
///
/// The toast layer lies over [child] and takes no pointer except on the card
/// itself, so everything round the card stays live. It takes no focus: the card
/// sits in an `ExcludeFocus`, so a host above the navigator adds no stop that a
/// title bar's buttons could reach by arrows, and the action is for a pointer or
/// a finger (1D-8 review). It is not in a `Material`, because it is above the
/// navigator, and it brings what its text needs (1C Ruling 108).
///
/// ## Suppressed
///
/// While [suppressed] is true nothing is drawn, and the clocks go on: the player
/// has its own transient layer, and a card from a background job would land on
/// its bar. A toast that ran out while the player was on top is gone when the
/// player is, unless it is one that [NfToast.waits]: that one comes then.
///
/// ## Placement
///
/// See `NfToastPlacement`. The edges that others own are told by an
/// `NfToastClearance` below the host. The kit's own bottom pill, and the overlay
/// route of a sheet, a side sheet or a TV panel, tell theirs from where they are
/// drawn, and only while they are onstage; the app tells the rest, such as a TV's
/// header row, with the distances it knows (1C Ruling 147). While a toast is up
/// the host reads where those owners are drawn after every frame, and the toast
/// moves with them. On a TV the host listens to the `FocusManager` while a toast
/// shows, and moves the toast to the top-end while the focused control sits
/// under its slot.
///
/// A toast that has to move to a new place, because a clearance moved or focus
/// did, glides there over `NfMotion.standard` on `standardCurve`, and jumps there
/// under Reduce Motion (1C Ruling 140). A change of the window, the keyboard
/// or the card's own size is no move: the toast is in its place at once, as it
/// follows the keyboard.
///
/// ## Performance
///
/// The host never rebuilds [child]. With no toast showing, the layer is not in
/// the tree: no animation, no ticker, no listener on the focus manager, no read
/// of where the owners of the edges are drawn, and no frame scheduled. The host
/// listens to the controller, and to [suppressed] only while a toast is up. A
/// showing toast repaints itself and nothing else, and a move of focus lays the
/// layer out again and builds nothing. While a toast is up the layer reads the
/// owners after each frame that comes, a callback that asks for no frame of its
/// own. A move of the toast runs one controller for 240 ms and stops with it, and
/// repaints the layer, which has a repaint boundary of its own, and not the app
/// under it.
class NfToastHost extends StatefulWidget {
  const NfToastHost({
    super.key,
    required this.suppressed,
    required this.child,
    this.controller,
  });

  /// Whether the toasts are held back, as while the player is on top.
  final ValueListenable<bool> suppressed;

  /// The app's navigator.
  final Widget child;

  /// The controller whose toasts the host shows, or null for one of its own.
  /// The host disposes a controller it made, and never one it was given.
  final NfToastController? controller;

  @override
  State<NfToastHost> createState() => _NfToastHostState();
}

class _NfToastHostState extends State<NfToastHost> {
  /// The controller that the host made, when it was given none.
  NfToastController? _own;

  late NfToastController _controller;

  /// The edges that clearances below the host own.
  final _Clearances _clearances = _Clearances();

  /// Which side of the window the card is anchored at, for its rise.
  final _Anchor _anchor = _Anchor();

  /// The toast the layer holds: the one that is up, or the one that is leaving.
  _Drawn? _drawn;

  /// Whether the toast the layer holds has ended, and its card is on its way
  /// out.
  bool _leaving = false;

  /// Whether the host listens to [NfToastHost.suppressed].
  bool _watching = false;

  @override
  void initState() {
    super.initState();
    _clearances
      ..frame = _frame
      ..keyboard = _keyboard;
    _adopt(widget.controller);
  }

  /// The box of the host, which is the area of the layer and what the edges of
  /// the clearances are measured against; null before it has been laid out.
  RenderBox? _frame() {
    final box = context.findRenderObject();
    return box is RenderBox && box.hasSize ? box : null;
  }

  /// How high the keyboard is, in dp, as the media above the host says it: the
  /// figure that the placement adds to what lies above the keyboard, so that the
  /// two agree whatever the app does with the media. It is read, not depended
  /// on: the layer is built again when the keyboard moves, and the owners are
  /// read after that frame.
  double _keyboard() {
    final media = context.getInheritedWidgetOfExactType<MediaQuery>();
    return media == null ? 0 : media.data.viewInsets.bottom;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _controller._setHolding(_holdsActions());
  }

  /// Whether a toast with an action holds its clock here: a screen reader is
  /// on (1C Ruling 154), and the action is drawn, so never on a TV, whose toast
  /// drops it (1C Ruling 159). It reads that part of the media alone, and the
  /// theme's tokens: the host is rebuilt for them, and never rebuilds the app
  /// under it.
  bool _holdsActions() =>
      (MediaQuery.maybeAccessibleNavigationOf(context) ?? false) &&
      context.nf.device != DeviceClass.tv;

  @override
  void didUpdateWidget(NfToastHost oldWidget) {
    super.didUpdateWidget(oldWidget);
    // The notifier first: adopting a controller may stop the listening, and
    // that has to end at the notifier it began at.
    if (widget.suppressed != oldWidget.suppressed && _watching) {
      oldWidget.suppressed.removeListener(_onSuppressed);
      widget.suppressed.addListener(_onSuppressed);
      _later(_onSuppressed);
    }
    if (widget.controller != oldWidget.controller) {
      _release();
      if (oldWidget.controller == null) {
        _own?.dispose();
        _own = null;
      }
      _adopt(widget.controller);
      _controller._setHolding(_holdsActions());
    }
  }

  @override
  void dispose() {
    if (_watching) widget.suppressed.removeListener(_onSuppressed);
    _release();
    _own?.dispose();
    _clearances.dispose();
    super.dispose();
  }

  bool _hidden() => widget.suppressed.value;

  void _adopt(NfToastController? given) {
    _controller = given ?? (_own ??= NfToastController());
    _controller
      .._attach(_hidden)
      ..addListener(_onToasts);
    _drawn = _nextDrawn();
    _watch();
  }

  void _release() {
    _controller
      ..removeListener(_onToasts)
      .._detach(_hidden);
    // The card that is up is the old controller's, and goes with it.
    _drawn = null;
    _leaving = false;
  }

  /// The toast the layer holds once the controller has changed or [suppressed]
  /// has: the one that is up; else, when there is a card to play its exit, the
  /// one that has just left; else none.
  _Drawn? _nextDrawn() {
    final current = _controller._current;
    if (current != null) {
      return (toast: current, generation: _controller._generation);
    }
    return widget.suppressed.value ? null : _drawn;
  }

  /// Listens to [NfToastHost.suppressed] while there is a toast to hide, or one
  /// that waits to be seen, and not otherwise.
  void _watch() {
    final want = _drawn != null || _controller._hasPatient;
    if (want == _watching) return;
    _watching = want;
    if (want) {
      widget.suppressed.addListener(_onSuppressed);
    } else {
      widget.suppressed.removeListener(_onSuppressed);
    }
  }

  void _onToasts() {
    if (!mounted) return;
    if (_building()) {
      _later(_onToasts);
      return;
    }
    final next = _nextDrawn();
    final leaving = _controller._current == null;
    // A change of the queue alone is nothing to draw.
    if (next != _drawn || leaving != _leaving) {
      setState(() {
        _drawn = next;
        _leaving = leaving;
      });
    }
    _watch();
  }

  void _onSuppressed() {
    if (!mounted) return;
    if (_building()) {
      _later(_onSuppressed);
      return;
    }
    _controller._hiddenChanged();
    setState(() {
      _drawn = _nextDrawn();
      _leaving = _controller._current == null;
    });
    _watch();
  }

  /// The card of toast number [generation] has faded out.
  void _left(int generation) {
    if (!mounted) return;
    if (_building()) {
      _later(() => _left(generation));
      return;
    }
    if (_drawn?.generation != generation || !_leaving) return;
    setState(() => _drawn = null);
    _watch();
  }

  @override
  Widget build(BuildContext context) {
    final drawn = _drawn;
    // A toast is the number of its controller's, and the numbers of two
    // controllers are the same: a toast of another controller is another card
    // (1C Ruling 141).
    final key = drawn == null
        ? null
        : ValueKey<(NfToastController, int)>((_controller, drawn.generation));
    return _NfToastScope(
      toasts: _controller,
      clearances: _clearances,
      child: Stack(
        fit: StackFit.passthrough,
        clipBehavior: Clip.none,
        children: [
          widget.child,
          if (drawn != null && !widget.suppressed.value)
            Positioned.fill(
              child: _ToastLayer(
                clearances: _clearances,
                anchor: _anchor,
                toast: drawn.toast,
                child: NfToastCard(
                  key: key,
                  toast: drawn.toast,
                  leaving: _leaving,
                  anchoredAtTop: () => _anchor.top,
                  onDismiss: () => _controller._dismiss(drawn.generation),
                  onPointer: (over) => over
                      ? _controller._pause(drawn.generation)
                      : _controller._resume(drawn.generation),
                  onGone: () => _left(drawn.generation),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// What [NfToasts.of] finds below it is [toasts], and not those of the host
/// above.
///
/// For a screen that holds the app's toasts back and shows its own, from a host
/// that lies beside what it is about: what is shared with other screens then says
/// on this one, too, what the person has to know. A route is put on the navigator
/// and not under the screen that opened it, so it needs a relay of its own.
///
/// It moves no edge: a clearance below it is still that of the host above.
class NfToastRelay extends StatelessWidget {
  const NfToastRelay({super.key, required this.toasts, required this.child});

  final NfToasts toasts;

  final Widget child;

  @override
  Widget build(BuildContext context) => _NfToastScope(
    toasts: toasts,
    clearances: context
        .dependOnInheritedWidgetOfExactType<_NfToastScope>()
        ?.clearances,
    child: child,
  );
}

/// The toasts and the clearances for what is below: a host's own, or those that
/// a relay hands on.
class _NfToastScope extends InheritedWidget {
  const _NfToastScope({
    required this.toasts,
    required this.clearances,
    required super.child,
  });

  final NfToasts toasts;

  /// Null below a relay that has no host above it.
  final _Clearances? clearances;

  @override
  bool updateShouldNotify(_NfToastScope oldWidget) =>
      toasts != oldWidget.toasts || clearances != oldWidget.clearances;
}

/// What owns an edge of the window, so that toasts keep clear of it: a TV's
/// header at the top, the open panel of a TV at the end (FB-TOAST-PLACEMENT).
///
/// The widget registers its edges with the nearest [NfToastHost] while it is
/// mounted and onstage, and takes them back when it goes or is covered: a page
/// that an opaque route covers is still mounted, but its tickers are off
/// (`TickerMode`) and it keeps no clearance, and nor does a tab that an
/// `IndexedStack` or a `Visibility` hides (1C Ruling 147). Where several own
/// the same edge, the largest wins. A change moves a toast that is showing, and
/// costs nothing when none is. Each edge is a distance in dp from the window's
/// own edge (see `NfToastClearances`). With no host above it, it does nothing
/// and is just its [child].
///
/// The kit registers the edges that it draws, each from where it is drawn: the
/// bottom pill, and the overlay route of a sheet, a side sheet or a TV panel, so
/// that a surface that no route presents registers nothing. An app registers
/// what the kit does not draw, with the distances it knows.
///
/// A clearance may change in the middle of a frame, from a `LayoutBuilder` or a
/// lazy list, and the toast then moves after the frame (1C Ruling 141).
class NfToastClearance extends StatefulWidget {
  const NfToastClearance({
    super.key,
    this.bottom = 0,
    this.top = 0,
    this.end = 0,
    required this.child,
  }) : aboveKeyboard = false,
       restHeight = null,
       _reach = _Reach.given;

  /// A clearance at the bottom that is where [child] is drawn: the distance from
  /// the window's bottom edge to the top edge of the child's own box, read after
  /// layout, on every frame while a toast is up.
  ///
  /// A pill inside a `SafeArea` covers the inset that the area takes, and this
  /// counts it; a number worked out from `MediaQuery`, or from the child's own
  /// height, would not.
  ///
  /// With [aboveKeyboard] the child lies above the keyboard, as a bottom sheet
  /// does, and the keyboard is left out of the reach: the placement adds it as it
  /// is, on every frame. With [restHeight] the child is moving to that height,
  /// as a pill does as it shrinks, and the reach is where its top edge will
  /// stand: its bottom edge as it is drawn, and [restHeight] above it. A toast
  /// then moves with the child and not after it.
  ///
  /// For the edges that the kit draws (1C Ruling 147).
  @internal
  const NfToastClearance.drawnBottom({
    super.key,
    this.aboveKeyboard = false,
    this.restHeight,
    required this.child,
  }) : bottom = 0,
       top = 0,
       end = 0,
       _reach = _Reach.bottom;

  /// A clearance at the end that is where [child] is drawn: the distance from the
  /// window's end edge to the near edge of the child's own box, read after
  /// layout, on every frame while a toast is up.
  ///
  /// For the edges that the kit draws (1C Ruling 147).
  @internal
  const NfToastClearance.drawnEnd({super.key, required this.child})
    : bottom = 0,
      top = 0,
      end = 0,
      aboveKeyboard = false,
      restHeight = null,
      _reach = _Reach.end;

  /// How far up from the bottom edge this reaches.
  final double bottom;

  /// How far down from the top edge this reaches.
  final double top;

  /// How far in from the end edge this reaches.
  final double end;

  /// Whether the child lies above the keyboard, which is left out of its reach.
  final bool aboveKeyboard;

  /// The height that the child is moving to, or null for the one it has.
  final double? restHeight;

  /// What the reach is made of.
  final _Reach _reach;

  final Widget child;

  @override
  State<NfToastClearance> createState() => _NfToastClearanceState();
}

/// What a clearance reaches is made of.
enum _Reach {
  /// The distances that it was given.
  given,

  /// Where its child is drawn, from the bottom edge.
  bottom,

  /// Where its child is drawn, from the end edge.
  end,
}

class _NfToastClearanceState extends State<NfToastClearance> {
  _Clearances? _registry;

  /// Whether the owner is onstage. A page that an opaque route covers, and a
  /// route that another covers, stay mounted and are not drawn, and their
  /// tickers are off; so are the tabs of an `IndexedStack` that are not shown,
  /// and what a `Visibility` hides (1C Ruling 147).
  bool _onstage = true;

  /// Whether the element is in the tree. One that has left it stays until the
  /// frame ends, and has no box to read.
  bool _active = true;

  /// What the owner reaches, as it was last read where it is drawn. Only for a
  /// clearance that is drawn.
  NfToastClearances _drawn = NfToastClearances.none;

  NfToastClearances get _edges => widget._reach == _Reach.given
      ? NfToastClearances(
          bottom: widget.bottom,
          top: widget.top,
          end: widget.end,
        )
      : _drawn;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _onstage = TickerMode.valuesOf(context).enabled && Visibility.of(context);
    final registry = context
        .dependOnInheritedWidgetOfExactType<_NfToastScope>()
        ?.clearances;
    if (registry != _registry) {
      _registry?.remove(this);
      _registry = registry;
    }
    _register();
  }

  @override
  void didUpdateWidget(NfToastClearance oldWidget) {
    super.didUpdateWidget(oldWidget);
    _register();
  }

  /// Registers the edges while the owner is onstage, and takes them back while it
  /// is not.
  void _register() {
    final registry = _registry;
    if (registry == null) return;
    if (_onstage) {
      registry.set(this, _edges);
    } else {
      _drawn = NfToastClearances.none;
      registry.remove(this);
    }
  }

  @override
  void deactivate() {
    _active = false;
    super.deactivate();
  }

  @override
  void activate() {
    super.activate();
    _active = true;
  }

  // The edges are given back as the widget is disposed, which is as the frame
  // that took it out of the tree ends. The registry announces a change after the
  // frame anyway, and `markNeedsLayout` asks for the next, so a toast does not
  // wait for some other frame to be moved. A clearance that is replaced by
  // another of the same size (a page that takes over from another) never shows
  // the edge as gone, and one that moves in the tree (a `GlobalKey`) keeps it.
  @override
  void dispose() {
    _registry?.remove(this);
    super.dispose();
  }

  /// What the owner reaches, from where it is drawn. [frame] is the box of the
  /// host, which is the area of the layer, and [keyboard] how high the keyboard
  /// is.
  NfToastClearances _read(RenderBox frame, double keyboard) {
    final object = _active ? context.findRenderObject() : null;
    if (object is! RenderBox || !object.hasSize || !_isWithin(object, frame)) {
      return NfToastClearances.none;
    }
    final drawn = MatrixUtils.transformRect(
      object.getTransformTo(frame),
      Offset.zero & object.size,
    );
    switch (widget._reach) {
      case _Reach.given:
        return _edges;
      case _Reach.bottom:
        final rest = widget.restHeight;
        final top = rest == null ? drawn.top : drawn.bottom - rest;
        final reach = math.max(0.0, frame.size.height - top);
        return widget.aboveKeyboard
            ? NfToastClearances(aboveKeyboard: math.max(0.0, reach - keyboard))
            : NfToastClearances(bottom: reach);
      case _Reach.end:
        final direction =
            context
                .getInheritedWidgetOfExactType<Directionality>()
                ?.textDirection ??
            TextDirection.ltr;
        return NfToastClearances(
          end: math.max(
            0.0,
            direction == TextDirection.ltr
                ? frame.size.width - drawn.left
                : drawn.right,
          ),
        );
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// Whether [ancestor] is above [object] in the render tree.
bool _isWithin(RenderObject object, RenderObject ancestor) {
  for (var up = object.parent; up != null; up = up.parent) {
    if (identical(up, ancestor)) return true;
  }
  return false;
}

/// The box that the host is, when there is none yet.
RenderBox? _noFrame() => null;

/// How high the keyboard is, when the host does not know.
double _noKeyboard() => 0;

/// The edges that clearances own, as the host keeps them: the largest of each
/// edge. It notifies only when the largest changes, and a listener must not
/// mark a widget dirty: a clearance comes and goes in the middle of a build and
/// of the tree being taken apart. The one that listens is the toast's layout,
/// which may not be marked dirty while another part of the tree is laid out
/// either: in a frame the news waits for its end (1C Ruling 141).
///
/// The edges that clearances draw are read from where they are drawn, after
/// layout ([measure]), which the layer does on every frame while a toast is up.
class _Clearances extends ChangeNotifier {
  final Map<_NfToastClearanceState, NfToastClearances> _owners =
      <_NfToastClearanceState, NfToastClearances>{};

  NfToastClearances _edges = NfToastClearances.none;

  /// Whether the news is waiting for the end of the frame in progress.
  bool _announcing = false;

  bool _disposed = false;

  /// The box that the edges are measured against: the host's own, which is the
  /// area of the toast layer.
  RenderBox? Function() frame = _noFrame;

  /// How high the keyboard is, in dp.
  double Function() keyboard = _noKeyboard;

  /// The largest of each edge, over every owner.
  NfToastClearances get edges => _edges;

  void set(_NfToastClearanceState owner, NfToastClearances edges) {
    _owners[owner] = edges;
    _resolve();
  }

  void remove(_NfToastClearanceState owner) {
    if (_owners.remove(owner) != null) _resolve();
  }

  /// Reads where the owners that are drawn are, and what they reach from there.
  /// It is for after layout, when the boxes are where they are drawn; a layout
  /// that happens to be asked for it later is not the layout that moved them.
  void measure() {
    final area = frame();
    if (area == null) return;
    final under = keyboard();
    var changed = false;
    for (final owner in _owners.keys.toList()) {
      if (owner.widget._reach == _Reach.given) continue;
      final read = owner._read(area, under);
      owner._drawn = read;
      if (_owners[owner] != read) {
        _owners[owner] = read;
        changed = true;
      }
    }
    if (changed) _resolve();
  }

  void _resolve() {
    var bottom = 0.0, top = 0.0, end = 0.0, above = 0.0;
    for (final owned in _owners.values) {
      bottom = math.max(bottom, owned.bottom);
      top = math.max(top, owned.top);
      end = math.max(end, owned.end);
      above = math.max(above, owned.aboveKeyboard);
    }
    final next = NfToastClearances(
      bottom: bottom,
      top: top,
      end: end,
      aboveKeyboard: above,
    );
    if (next == _edges) return;
    _edges = next;
    _announce();
  }

  /// Tells the listeners that the largest edges changed. In a frame, which is
  /// where a clearance changes from a `LayoutBuilder` or a lazy list, it does so
  /// when the frame has ended, once for any number of changes in it, and not at
  /// all if the host has gone by then. The listener's `markNeedsLayout` then
  /// asks for the frame that places the toast.
  void _announce() {
    if (!_building()) {
      notifyListeners();
      return;
    }
    if (_announcing) return;
    _announcing = true;
    _later(() {
      _announcing = false;
      if (!_disposed) notifyListeners();
    });
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

/// Which side of the window the card is anchored at, as the layer last placed
/// it: the layer's layout writes it, and the card reads it as it builds its rise,
/// which is the next frame at the latest.
class _Anchor {
  bool top = false;
}

/// The layer that holds the card of the toast that is up: it places the card,
/// and on a TV it watches what has focus. It exists only while a toast is drawn.
class _ToastLayer extends StatefulWidget {
  const _ToastLayer({
    required this.clearances,
    required this.anchor,
    required this.toast,
    required this.child,
  });

  final _Clearances clearances;

  final _Anchor anchor;

  /// What the card says.
  final NfToast toast;

  /// The card. The layer keeps it as it is when it places it again, so a move
  /// of focus does not build the card.
  final Widget child;

  @override
  State<_ToastLayer> createState() => _ToastLayerState();
}

class _ToastLayerState extends State<_ToastLayer>
    with SingleTickerProviderStateMixin {
  static const NfMotion _motion = NfMotion();

  /// How long after a move of focus the box of the focused control is read
  /// again: the time the focus engine's reveal takes to scroll it into place,
  /// and a few frames more.
  static const Duration _settleAfter = Duration(milliseconds: 300);

  /// The box of the control that has focus, in the layer's coordinates, as it
  /// was last read. Null when none has, and off a TV. The layout reads it and
  /// lays out again when it changes: nothing is built.
  final ValueNotifier<Rect?> _focus = ValueNotifier<Rect?>(null);

  /// The move of the card to a new place. It runs for 240 ms after a move, and
  /// at rest it is stopped.
  late final AnimationController _move = AnimationController(
    vsync: this,
    duration: _motion.standard,
    animationBehavior: AnimationBehavior.preserve,
  );

  late final _Glide _glide = _Glide(_move, _motion.standardCurve);

  /// What lays the card out again: a clearance, focus, and the move.
  late final Listenable _relayout = Listenable.merge(<Listenable>[
    widget.clearances,
    _focus,
    _move,
  ]);

  /// Whether the layer listens to the focus manager: on a TV only.
  bool _watching = false;

  /// The read of the focused control after its reveal, if one is waiting.
  Timer? _settle;

  @override
  void initState() {
    super.initState();
    // Where the owners of the edges are drawn, as of the last frame: the first
    // layout puts the toast where it belongs, and not where the last toast was.
    // The card has only begun to enter, and is not seen yet, so until the layer
    // has read where the owners and focus are, and has taken the place that
    // follows from it, a change of place is the card finding its place.
    widget.clearances.measure();
    _glide.settling = _Glide._settleFrames;
    _track();
  }

  /// Reads where the owners of the edges are drawn at the end of every frame
  /// while a toast is up: a page, an inset or a keyboard may move one of them
  /// with nothing that the layer could hear. A callback that waits for a frame
  /// and asks for none, so that nothing runs at rest.
  void _track() {
    _later(() {
      if (!mounted) return;
      widget.clearances.measure();
      _glide.frameDone();
      _track();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final television = context.nf.device == DeviceClass.tv;
    if (television == _watching) return;
    if (television) {
      _watch();
    } else {
      _unwatch();
      _focus.value = null;
    }
  }

  @override
  void dispose() {
    _unwatch();
    _glide.dispose();
    _move.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _watch() {
    _watching = true;
    // Until the layer has read where focus is, and has taken the place that
    // follows from it, a change of place is the card finding its place.
    _glide.settling = _Glide._settleFrames;
    FocusManager.instance.addListener(_focusMoved);
    // Once the layer has been laid out.
    _later(_read);
  }

  void _unwatch() {
    _watching = false;
    FocusManager.instance.removeListener(_focusMoved);
    _settle?.cancel();
    _settle = null;
  }

  /// Focus moved: read the control that has it now, and again once the page has
  /// scrolled it into place.
  void _focusMoved() {
    _read();
    _settle?.cancel();
    _settle = Timer(_motion.standard + _settleAfter, _read);
  }

  void _read() {
    if (!mounted) return;
    if (_building()) {
      _later(_read);
      return;
    }
    _focus.value = _focusedRect();
  }

  /// The box of the control that has focus, in the layer's coordinates, or null
  /// when none has, or its box is not laid out.
  Rect? _focusedRect() {
    final node = FocusManager.instance.primaryFocus;
    // A scope has the primary focus while nothing in it does. It is no
    // control, and its box is a whole page.
    if (node == null || node is FocusScopeNode) return null;
    final focusContext = node.context;
    if (focusContext == null || !focusContext.mounted) return null;
    final object = focusContext.findRenderObject();
    final layer = context.findRenderObject();
    if (object == null ||
        !object.attached ||
        (object is RenderBox && !object.hasSize) ||
        layer is! RenderBox ||
        !layer.attached) {
      return null;
    }
    final global = node.rect;
    return Rect.fromPoints(
      layer.globalToLocal(global.topLeft),
      layer.globalToLocal(global.bottomRight),
    );
  }

  // A layout box takes a pointer only where its child does, so the layer, which
  // fills the host, lets every pointer through but the ones that land on the
  // card, and needs no `IgnorePointer`.
  //
  // A move of the toast lays the layer out and paints it on every frame, and
  // the boundary keeps that to the layer: the app under it, which the layer
  // lies over in the host's `Stack`, is not painted again with it.
  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: CustomSingleChildLayout(
      delegate: _ToastLayout(
        device: context.nf.device,
        padding: MediaQuery.paddingOf(context),
        viewInsets: MediaQuery.viewInsetsOf(context),
        direction: Directionality.of(context),
        still: NfMotion.reduced(context),
        least: NfToastCard.leastHeightOf(context, widget.toast),
        clearances: widget.clearances,
        focus: _focus,
        glide: _glide,
        anchor: widget.anchor,
        relayout: _relayout,
      ),
      child: widget.child,
    ),
  );
}

/// Where the card is drawn in its layer, and how it gets to a new place (1C
/// Ruling 140): it glides there over `NfMotion.standard` on `standardCurve`, or
/// is there at once.
///
/// The layer's layout asks [place] for the position each time it lays the card
/// out. The position follows the target, and a change of the target is a move
/// unless it comes with a change of what the target is worked out from (the
/// window, the keyboard, the card's own size), which is no move but the same
/// place found again; or [settling] is over zero; or Reduce Motion is on.
///
/// What a change of the window moves, an owner of an edge that is drawn moves
/// with it, and the layer reads where it is after the frame: the correction that
/// follows is part of finding the place, and the card is in it at once, for the
/// frames that [settling] counts.
///
/// A move starts from where the card is drawn at that moment, so one that is
/// asked for in the middle of another goes on without a jump. The controller is
/// started when the frame has ended, because a layout may not dirty itself, and
/// until then the card stays where it was drawn.
class _Glide {
  _Glide(this._controller, this._curve);

  /// How many frames a card is finding its place for: the frame that lays it out,
  /// and the one that takes what was read after that.
  static const int _settleFrames = 2;

  final AnimationController _controller;

  final Curve _curve;

  /// How many frames are left in which a change of the place is the card finding
  /// its place and not a move: the layer counts them down, after each frame.
  int settling = 0;

  /// What the target was worked out from, apart from the clearances and focus.
  Object? _frame;

  /// Where the card was drawn as the move began, or null at rest.
  Offset? _from;

  /// Where the card is going.
  Offset? _to;

  /// Whether a move waits for the end of the frame to start.
  bool _pending = false;

  bool _live = true;

  /// The position to draw the card at, given the [target] place. [frame] is what
  /// the target depends on besides the clearances and focus, and [still] says
  /// that nothing moves.
  Offset place(Offset target, Object frame, {required bool still}) {
    final to = _to;
    final changed = to != null && frame != _frame;
    if (changed) settling = _settleFrames;
    if (to == null || changed || settling > 0 || still) {
      _frame = frame;
      _to = target;
      _from = null;
      _pending = false;
      if (_controller.isAnimating) _controller.stop();
      return target;
    }
    if (target != to) {
      _from = _at();
      _to = target;
      if (!_pending) {
        _pending = true;
        _later(_start);
      }
    }
    return _at();
  }

  Offset _at() {
    final from = _from, to = _to!;
    if (from == null) return to;
    final progress = _pending ? 0.0 : _curve.transform(_controller.value);
    return Offset.lerp(from, to, progress)!;
  }

  void _start() {
    if (!_live || !_pending) return;
    _pending = false;
    _controller.forward(from: 0);
  }

  /// A frame has ended.
  void frameDone() {
    if (settling > 0) settling--;
  }

  /// The layer has gone: a move that was waiting does not start.
  void dispose() => _live = false;
}

/// Places the card in the layer with `NfToastPlacement`. It lays out again when
/// a clearance changes or focus moves, which move a toast with nobody building
/// anything, and while the toast moves.
class _ToastLayout extends SingleChildLayoutDelegate {
  _ToastLayout({
    required this.device,
    required this.padding,
    required this.viewInsets,
    required this.direction,
    required this.still,
    required this.least,
    required this.clearances,
    required this.focus,
    required this.glide,
    required this.anchor,
    required Listenable relayout,
  }) : super(relayout: relayout);

  final DeviceClass device;

  final EdgeInsets padding;

  final EdgeInsets viewInsets;

  final TextDirection direction;

  /// Whether Reduce Motion is on, and the card jumps.
  final bool still;

  /// How high the card is at the least where it takes the room there is, and
  /// null where it is as high as it is ([NfToastCard.leastHeightOf]).
  final double? least;

  final _Clearances clearances;

  final ValueListenable<Rect?> focus;

  final _Glide glide;

  final _Anchor anchor;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) {
    // The card keeps its own widths. The layer only sees that it never touches
    // the sides of a window narrower than it: the board's gutter of 20 dp on a
    // phone (200 to 350, or the screen less 2 x 20), and, as the prototype's
    // host leaves them, 24 on a tablet and a desktop and 48 on a TV. That is
    // the room.
    final space = NfSpacing.forDevice(device);
    final clear = switch (device) {
      DeviceClass.phone => space.gutter,
      DeviceClass.tablet || DeviceClass.desktop => space.s24,
      DeviceClass.tv => tvPx(96),
    };
    final room = math.max(0.0, constraints.maxWidth - 2 * clear);
    // On a tablet and a desktop an end clearance takes room from the card as
    // well as from its centre: it is no wider than the room that is left of the
    // clearance, less the side clearance at each side (1C Ruling 147).
    final taken = switch (device) {
      DeviceClass.tablet || DeviceClass.desktop => clearances.edges.end,
      _ => 0.0,
    };
    // But never narrower than the card's least width, where the window has
    // that much: in a room narrower than the card the card overlaps the side
    // sheet, and never collapses into an overflow (1C-19 review).
    final floor = math.min(NfSizes.forDevice(device).toastMinWidth, room);
    return BoxConstraints(
      maxWidth: math.max(floor, room - taken),
      maxHeight: switch (least) {
        null => constraints.maxHeight,
        final least => math.min(
          constraints.maxHeight,
          math.max(
            least,
            NfToastPlacement.roomIn(
              device: device,
              area: constraints.biggest,
              padding: padding,
              viewInsets: viewInsets,
              clearances: clearances.edges,
            ),
          ),
        ),
      },
    );
  }

  @override
  Offset getPositionForChild(Size size, Size childSize) {
    final slot = NfToastPlacement.resolve(
      device: device,
      area: size,
      padding: padding,
      viewInsets: viewInsets,
      clearances: clearances.edges,
      toast: childSize,
      direction: direction,
      focusedRect: focus.value,
    );
    // The card rises from the nearer of the top and the bottom.
    anchor.top = slot.top < size.height - slot.bottom;
    return glide.place(slot.topLeft, (
      size,
      childSize,
      padding,
      viewInsets,
      device,
      direction,
    ), still: still);
  }

  @override
  bool shouldRelayout(_ToastLayout oldDelegate) =>
      device != oldDelegate.device ||
      padding != oldDelegate.padding ||
      viewInsets != oldDelegate.viewInsets ||
      direction != oldDelegate.direction ||
      still != oldDelegate.still ||
      least != oldDelegate.least;
}
