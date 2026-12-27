import 'package:flutter/foundation.dart' show SynchronousFuture, VoidCallback;
import 'package:flutter/gestures.dart'
    show GestureBinding, PointerDownEvent, PointerEvent;
import 'package:flutter/scheduler.dart' show SchedulerBinding, SchedulerPhase;
import 'package:flutter/services.dart'
    show HardwareKeyboard, KeyDownEvent, KeyEvent;
import 'package:flutter/widgets.dart'
    show
        BuildContext,
        EditableTextState,
        FocusManager,
        NotificationListener,
        ScrollNotification,
        StatelessWidget,
        TextEditingController,
        Widget,
        WidgetsBinding,
        WidgetsBindingObserver;

/// Tells [onActivity] about every pointer event, every key event and every
/// change of the focused text field that the app gets, wherever it lands: the
/// idle scheduler's view of whether the user is there.
///
/// - **Pointer.** One global route on the gesture binding sees each event the
///   binding dispatches: down, move, up and cancel, a mouse's hover, a wheel,
///   and a device that is added or removed. It sees them whatever widget takes
///   the event, and no widget can keep one from it.
/// - **Key.** One handler on the hardware keyboard is called for every key
///   event, down, repeat and up, whichever way the focus goes. It always
///   answers `false`, so it never claims a key: the focus tree and the platform
///   get each one as if this were not here. A TV remote's keys come this way too.
/// - **The system's Back.** From Android 13 on a remote's Back comes without a
///   key, as a Back of the system's alone (`didPopRoute`). The observer answers
///   `false`, and hears it while it is attached before the router's own, which
///   takes most of them: the app's builder chain, which stands round the router,
///   reads the scheduler.
/// - **The on-screen keyboard.** What it types reaches the app through the text
///   input channel alone (`TextInputClient.updateEditingValue`), with no pointer
///   and no key event. So the signals follow the field that has the focus: a
///   listener on the focus manager finds, at each change of the primary focus,
///   the `EditableText` around it (`findAncestorStateOfType`), and one activity
///   listener moves to that field's controller, and off the last one's. Every
///   change of the focused field's text or selection, typed or not, is then
///   activity. No timer and no private API. A field that is given a new
///   controller while it keeps the focus is followed from the next change of
///   the focus (backlog g10).
///
/// A scroll is not seen here: a fling goes on after the last pointer event, and
/// a focus move scrolls a list with no pointer at all. [IdleActivityScope]
/// listens for those.
///
/// Needs the bindings: [attach] it once the app has them.
class FlutterIdleSignals with WidgetsBindingObserver {
  /// Signals that call [onActivity] once attached. Nothing is hooked until
  /// [attach].
  FlutterIdleSignals(this.onActivity, {this.onPress});

  /// Called for each event, with nothing else done: the scheduler's
  /// `reportActivity` only notes the time, so it is cheap enough to be called
  /// for every pointer move.
  final VoidCallback onActivity;

  /// Called for each press, after [onActivity]: a key that goes down, a click, a
  /// touch and the system's Back. A mouse that only moves is none, and neither is
  /// a key that is held. It has to be as cheap.
  final VoidCallback? onPress;

  bool _attached = false;

  /// The controller of the text field that has the focus, while one does and
  /// the signals are attached: [onActivity] listens to it.
  TextEditingController? _field;

  /// Starts reporting, from the field that has the focus now, if one does: while
  /// a frame builds, from the one that has it at its end.
  /// Attaching again, with nothing detached in between, changes nothing.
  void attach() {
    if (_attached) return;
    _attached = true;
    GestureBinding.instance.pointerRouter.addGlobalRoute(_onPointer);
    HardwareKeyboard.instance.addHandler(_onKey);
    WidgetsBinding.instance.addObserver(this);
    FocusManager.instance.addListener(_followFocus);
    // While a frame builds, the focus can still be in a tree that this one takes
    // the place of, as after Reset Data, and nobody may look round in that.
    final scheduler = SchedulerBinding.instance;
    if (scheduler.schedulerPhase == SchedulerPhase.persistentCallbacks) {
      scheduler.addPostFrameCallback((_) {
        if (_attached) _followFocus();
      });
    } else {
      _followFocus();
    }
  }

  /// Stops reporting: every hook is gone, the focused field's listener with
  /// them, and an event that comes later is not told to [onActivity].
  /// Detaching when nothing is attached changes nothing, and the signals can be
  /// attached again.
  void detach() {
    if (!_attached) return;
    _attached = false;
    GestureBinding.instance.pointerRouter.removeGlobalRoute(_onPointer);
    HardwareKeyboard.instance.removeHandler(_onKey);
    WidgetsBinding.instance.removeObserver(this);
    FocusManager.instance.removeListener(_followFocus);
    _field?.removeListener(onActivity);
    _field = null;
  }

  /// Moves the one listener to the controller of the field that has the focus
  /// now, or takes it off when none does. The primary focus's context is the
  /// field's inner `Focus`, so the field is the `EditableText` above it.
  void _followFocus() {
    final field = FocusManager.instance.primaryFocus?.context
        ?.findAncestorStateOfType<EditableTextState>()
        ?.widget
        .controller;
    if (identical(field, _field)) return;
    _field?.removeListener(onActivity);
    _field = field?..addListener(onActivity);
  }

  void _onPointer(PointerEvent event) {
    onActivity();
    if (event is PointerDownEvent) onPress?.call();
  }

  bool _onKey(KeyEvent event) {
    onActivity();
    if (event is KeyDownEvent) onPress?.call();
    return false;
  }

  @override
  Future<bool> didPopRoute() {
    onActivity();
    onPress?.call();
    return SynchronousFuture<bool>(false);
  }
}

/// Reports every scroll notification from below to [onActivity], and lets each
/// one go on to the widgets above it.
///
/// A scroll is activity even when no pointer or key event comes with it: a
/// fling that runs on after the finger has left the glass, a list that a focus
/// move scrolls into view, a jump from code. A notification is only seen here,
/// never stopped: the listener answers `false` to each, so a widget above this
/// one that listens for scrolls still hears all of them.
class IdleActivityScope extends StatelessWidget {
  const IdleActivityScope({
    super.key,
    required this.onActivity,
    required this.child,
  });

  /// Called for each scroll notification, whatever its kind and wherever below
  /// it came from.
  final VoidCallback onActivity;

  final Widget child;

  @override
  Widget build(BuildContext context) =>
      NotificationListener<ScrollNotification>(
        onNotification: (_) {
          onActivity();
          return false; // seen, not taken: it goes on up the tree
        },
        child: child,
      );
}
