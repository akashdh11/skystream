import 'dart:async' show Timer;

import 'package:flutter/foundation.dart'
    show
        SynchronousFuture,
        TargetPlatform,
        ValueListenable,
        ValueNotifier,
        VoidCallback,
        defaultTargetPlatform,
        immutable;
import 'package:flutter/gestures.dart'
    show GestureBinding, PointerDownEvent, PointerEvent, kLongPressTimeout;
import 'package:flutter/services.dart'
    show HardwareKeyboard, KeyDownEvent, KeyEvent, LogicalKeyboardKey;
import 'package:flutter/widgets.dart';

import '../adaptive/form_factor.dart';
import 'shortcut_modifiers.dart';

/// How the person is driving the app right now: whether focus is drawn,
/// whether the device is a TV and how long a touch is held before it is a long
/// press.
///
/// [InputModalityScope] decides it and [InputModality.of] is how a widget
/// asks, or [InputModality.televisionOf] and [InputModality.focusVisibleOf]
/// for one part of it.
///
/// Having focus is not the same as showing it. Focus moves under a thumb too:
/// a button autofocused for the remote, a route handing focus back to the
/// control that opened it, a text field tapped inside a card. None of that is a
/// reason to draw a ring for someone who is touching the screen, so nothing
/// draws one from `hasFocus` alone. Every indicator asks [focusVisible].
@immutable
class InputModality {
  const InputModality({
    required this.focusVisible,
    required this.television,
    required this.longPressTimeout,
  });

  /// Whether a focus indicator belongs on screen.
  ///
  /// A key that moves or activates focus shows it, and the press of a pointer
  /// hides it, as `:focus-visible` does on the web. A TV shows it from the
  /// first frame.
  final bool focusVisible;

  /// Whether the device is a TV.
  final bool television;

  /// How long a touch is held before it is a long press.
  final Duration longPressTimeout;

  /// The modality of the [InputModalityScope] above [context]. It rebuilds
  /// [context] when any part of the modality changes: [televisionOf] and
  /// [focusVisibleOf] depend on one part alone.
  ///
  /// With no scope above [context] the answer comes from the framework's
  /// [FocusManager.highlightMode]: focus shows unless the last interaction was
  /// a touch. The device is not a TV, and the long-press time is the
  /// platform's default. That answer is a snapshot, and [context] does not
  /// rebuild for it.
  static InputModality of(BuildContext context) {
    final scoped = context
        .dependOnInheritedWidgetOfExactType<_InputModalityInherited>();
    if (scoped != null) return scoped.modality;
    return InputModality(
      focusVisible: _highlightShowsFocus(),
      television: false,
      longPressTimeout: _platformLongPressTimeout(),
    );
  }

  /// Whether the device is a TV, depending on that alone: a change of
  /// focus visibility does not rebuild [context]. False with no scope.
  static bool televisionOf(BuildContext context) =>
      _inheritAspect(context, _Aspect.television)?.modality.television ?? false;

  /// Whether focus is drawn, depending on that alone. With no scope, the
  /// framework's highlight mode, as [of] answers.
  static bool focusVisibleOf(BuildContext context) =>
      _inheritAspect(context, _Aspect.focusVisible)?.modality.focusVisible ??
      _highlightShowsFocus();

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is InputModality &&
          other.focusVisible == focusVisible &&
          other.television == television &&
          other.longPressTimeout == longPressTimeout;

  @override
  int get hashCode => Object.hash(focusVisible, television, longPressTimeout);

  @override
  String toString() =>
      'InputModality(focusVisible: $focusVisible, television: $television, '
      'longPressTimeout: $longPressTimeout)';
}

/// What a long press takes when the app has not been told the system's own
/// time: 400 ms on Android, 500 ms on iOS and [kLongPressTimeout] elsewhere.
Duration _platformLongPressTimeout() => switch (defaultTargetPlatform) {
  TargetPlatform.android => const Duration(milliseconds: 400),
  TargetPlatform.iOS => const Duration(milliseconds: 500),
  _ => kLongPressTimeout,
};

/// Whether focus shows with no scope: unless the framework's last interaction
/// was a touch.
bool _highlightShowsFocus() =>
    FocusManager.instance.highlightMode != FocusHighlightMode.touch;

/// The scope's modality above [context], making [context] depend on [aspect]
/// alone, or null with no scope.
_InputModalityInherited? _inheritAspect(BuildContext context, _Aspect aspect) =>
    InheritedModel.inheritFrom<_InputModalityInherited>(
      context,
      aspect: aspect,
    );

/// Decides whether focus is drawn, whether the device is a TV and how long a
/// long press takes for the app below it, and publishes the answer as an
/// [InputModality].
///
/// The app builds one above its router, below the form factor scope. Widgets
/// below it ask [InputModality.of], or [InputModality.televisionOf] and
/// [InputModality.focusVisibleOf] for one part of it, and are rebuilt only when
/// what they asked changes.
///
/// The rule for [InputModality.focusVisible] is the one browsers apply to
/// `:focus-visible` and Android to its touch mode. A press of any pointer, be it
/// a finger, a mouse or a stylus, hides focus. A key that moves or activates
/// focus shows it: the arrows, Tab, Enter, numpad Enter, Space, Select, Page
/// Up, Page Down, Home, End and the game buttons A, X, Y, Select and Start.
/// Every other key leaves focus as it was, because it is not someone steering by
/// focus: a letter typed into a field, a volume or media key, Back, Escape. So
/// does a steering key pressed with Ctrl, Alt or Meta held, which is a
/// shortcut, and so does moving a mouse or turning its wheel. Focus is hidden
/// until a key says otherwise, except on a TV.
///
/// The scope watches keys and pointers without taking part in them. It listens
/// on a global pointer route rather than a widget in the tree, so a press that
/// a platform view, a modal barrier or a child that claims the gesture takes
/// still counts. Its key observer never handles a key. The same two observers
/// feed [idleFor]: every pointer event and every key event, down, repeat or up,
/// is someone at the device. So is a Back that the system sends, which comes
/// without a key from Android 13 on.
///
/// Flutter's own Material controls answer to [FocusManager.highlightMode]
/// rather than to [InputModality], so the scope also sets
/// [FocusManager.highlightStrategy] to match: `alwaysTraditional` while focus
/// is visible and `alwaysTouch` while it is not. That puts the framework and the
/// app under one rule. It is also the more trustworthy signal on a TV. Flutter
/// decides `traditional` from key events, but it discards an Android key event
/// whose device id is -1 as a soft-keyboard press, which is what an injected
/// event and some network remotes look like, and then stays in `touch`
/// for good. [HardwareKeyboard] has no such filter. The strategy goes back to
/// `automatic` when the scope leaves the tree.
class InputModalityScope extends StatefulWidget {
  const InputModalityScope({
    super.key,
    this.television,
    this.longPressTimeout,
    required this.child,
  });

  /// Whether the device is a TV.
  ///
  /// A TV has no touch to hide focus from, so focus shows from the first frame,
  /// as Android TV asks of every app. Only a pointer press, from an air mouse,
  /// hides it, until the next steering key. A TV that is learnt after the first
  /// frame shows focus as soon as that frame is done.
  ///
  /// Null follows the [FormFactor] of the form factor scope above, and is false
  /// when there is none.
  final bool? television;

  /// How long a touch is held before it is a long press.
  ///
  /// Null is the platform's default: 400 ms on Android, 500 ms on iOS and
  /// [kLongPressTimeout] elsewhere. The app passes the time the system is set
  /// to once it has read it.
  final Duration? longPressTimeout;

  /// The widget below this scope.
  final Widget child;

  /// Sets [FocusManager.highlightStrategy] to what the active scope wants
  /// again: `alwaysTraditional` while focus is visible and `alwaysTouch` while
  /// it is not.
  ///
  /// For code that runs another scope which hands the strategy back to
  /// `automatic` when it leaves the tree, such as the player's, to call once
  /// that scope is gone. The active scope is the one mounted last. With none
  /// mounted this does nothing.
  ///
  /// A change of strategy redraws the widgets that follow the highlight mode
  /// at once, so call this outside a build, from a post-frame callback for
  /// example.
  static void reapplyHighlightStrategy() =>
      _InputModalityScopeState._active?._applyStrategy();

  /// Makes focus visible in the nearest scope above [context], as a key that
  /// steers does (`InputModality.focusVisible`). It does nothing when focus is
  /// visible already, or when there is no scope above [context].
  ///
  /// For a keyboard action the scope cannot see as one. Letters are not
  /// steering keys, so a menu that moves focus to the row a typed letter
  /// starts would do it out of sight after a pointer had opened the menu, and
  /// Enter would then pick a row whose ring had never shown (WCAG 2.4.7). The
  /// code that moves focus for the keyboard calls this.
  ///
  /// It rebuilds the widgets that depend on the modality, so call it outside a
  /// build: from a key handler, not from `build` (1C Ruling 126).
  static void revealFocus(BuildContext context) => context
      .findAncestorStateOfType<_InputModalityScopeState>()
      ?._setFocusVisible(true);

  /// Hides focus in the nearest scope above [context], as the press of a pointer
  /// does (`InputModality.focusVisible`). It does nothing when focus is hidden
  /// already, or when there is no scope above [context].
  ///
  /// For a touch the scope cannot see as one. A tap on iOS's status bar comes as
  /// a message of the system's and not as a pointer, so focus would go on showing
  /// for a person whose finger is on the glass, and a stop that the tap scrolls
  /// away would be revealed again. The code that answers the touch calls this.
  ///
  /// It rebuilds the widgets that depend on the modality, so call it outside a
  /// build.
  static void hideFocus(BuildContext context) => context
      .findAncestorStateOfType<_InputModalityScopeState>()
      ?._setFocusVisible(false);

  /// True once [duration] has passed with no pointer or key event the
  /// nearest scope saw; false again at the next one. Makes no dependency.
  /// With no scope, a listenable that stays false.
  ///
  /// The scope keeps one listenable per duration, made the first time it is
  /// asked for: false, with a one-shot timer armed. Each event turns it false
  /// and starts the timer again, and the timer's end turns it true, so no
  /// timer is periodic. The scope disposes it when it leaves the tree.
  ///
  /// The on-screen keyboard's typing is neither a pointer nor a key event, so
  /// a minute of it reads as idle (Ruling 3C-12).
  static ValueListenable<bool> idleFor(
    BuildContext context,
    Duration duration,
  ) {
    // Found as revealFocus finds it, so it makes no dependency.
    final scope = context.findAncestorStateOfType<_InputModalityScopeState>();
    return scope?._idleFor(duration) ?? const _NeverIdle();
  }

  @override
  State<InputModalityScope> createState() => _InputModalityScopeState();
}

class _InputModalityScopeState extends State<InputModalityScope>
    with WidgetsBindingObserver {
  /// The scope [InputModalityScope.reapplyHighlightStrategy] speaks for: the
  /// one mounted last. It is cleared when that scope is disposed.
  static _InputModalityScopeState? _active;

  bool _television = false;

  /// Hidden until a key says otherwise, except on a TV.
  bool _focusVisible = false;

  /// Whether [_television] has been worked out once, which happens before the
  /// first build.
  bool _resolved = false;

  /// The listenables [InputModalityScope.idleFor] has given, one per duration.
  final Map<Duration, _IdleSignal> _idle = {};

  @override
  void initState() {
    super.initState();
    _active = this;
    // A global pointer route rather than a Listener in the tree: a Listener only
    // sees what reaches it, and a pointer swallowed by a platform view, a modal
    // barrier or a child that claims the gesture would never hide the ring.
    GestureBinding.instance.pointerRouter.addGlobalRoute(_handlePointer);
    HardwareKeyboard.instance.addHandler(_handleKey);
    // Before the app's router, which is below and may take a Back.
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _resolveTelevision();
  }

  @override
  void didUpdateWidget(InputModalityScope oldWidget) {
    super.didUpdateWidget(oldWidget);
    _resolveTelevision();
  }

  @override
  void dispose() {
    GestureBinding.instance.pointerRouter.removeGlobalRoute(_handlePointer);
    HardwareKeyboard.instance.removeHandler(_handleKey);
    WidgetsBinding.instance.removeObserver(this);
    for (final signal in _idle.values) {
      signal.dispose();
    }
    // Only the active scope hands the strategy back. A scope that another has
    // replaced is disposed after the new one has mounted, and must not undo
    // what that one set.
    if (identical(_active, this)) {
      _active = null;
      FocusManager.instance.highlightStrategy =
          FocusHighlightStrategy.automatic;
    }
    super.dispose();
  }

  /// Works out whether the device is a TV, and shows focus if it is.
  ///
  /// Called before the first build and again whenever the widget or the form
  /// factor above changes.
  void _resolveTelevision() {
    final television =
        widget.television ?? FormFactor.maybeOf(context)?.isTv ?? false;
    if (!_resolved) {
      // Nothing is on screen yet, so a TV shows focus in the first frame and
      // the strategy is right from the start. Flutter's own default on a
      // desktop is `traditional`, which would light up every autofocused
      // Material control before anyone has touched a key.
      _resolved = true;
      _television = television;
      _focusVisible = television;
      _applyStrategy();
    } else if (television != _television) {
      _television = television;
      if (!television) return;
      // A TV learnt late, after the first frame. Focus shows once this frame is
      // done: changing the strategy tells every widget that follows the
      // highlight mode to redraw, and that is not for the middle of a build.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _setFocusVisible(true);
      });
    }
  }

  ValueListenable<bool> _idleFor(Duration duration) =>
      _idle.putIfAbsent(duration, () => _IdleSignal(duration));

  /// Someone is at the device: each idle listenable turns false, and its time
  /// starts again.
  void _restartIdle() {
    if (_idle.isEmpty) return;
    // A copy, since a listener told of the change may ask for a new duration.
    for (final signal in _idle.values.toList()) {
      signal.restart();
    }
  }

  void _handlePointer(PointerEvent event) {
    // Every event the route sees is someone at the window, a hover and a
    // scroll signal included.
    _restartIdle();
    // Only a press hides focus. Moving a mouse over the window does not mean
    // the viewer has stopped driving it from the keyboard, and neither does a
    // scroll wheel.
    if (event is PointerDownEvent) _setFocusVisible(false);
  }

  bool _handleKey(KeyEvent event) {
    // Every key event is someone at the device: down, repeat and up.
    _restartIdle();
    if (event is KeyDownEvent && _steers(event)) _setFocusVisible(true);
    // Never handled: this is an observer. Returning true would tell the
    // platform that Flutter used the key, and the system would not see it: no
    // volume keys, no media keys.
    return false;
  }

  @override
  Future<bool> didPopRoute() {
    _restartIdle();
    // Never taken: this only watches.
    return SynchronousFuture<bool>(false);
  }

  void _setFocusVisible(bool value) {
    if (_focusVisible == value) return;
    setState(() => _focusVisible = value);
    _applyStrategy();
  }

  void _applyStrategy() {
    FocusManager.instance.highlightStrategy = _focusVisible
        ? FocusHighlightStrategy.alwaysTraditional
        : FocusHighlightStrategy.alwaysTouch;
  }

  @override
  Widget build(BuildContext context) {
    return _InputModalityInherited(
      modality: InputModality(
        focusVisible: _focusVisible,
        television: _television,
        longPressTimeout:
            widget.longPressTimeout ?? _platformLongPressTimeout(),
      ),
      child: widget.child,
    );
  }
}

/// Publishes an [InputModality] to the widgets below, and notifies each only
/// when a part it depends on changes: a widget that asked for one part
/// ([InputModality.televisionOf], [InputModality.focusVisibleOf]) hears of that
/// part alone, and one that asked [InputModality.of] hears of any.
class _InputModalityInherited extends InheritedModel<_Aspect> {
  const _InputModalityInherited({required this.modality, required super.child});

  final InputModality modality;

  @override
  bool updateShouldNotify(_InputModalityInherited oldWidget) =>
      modality != oldWidget.modality;

  @override
  bool updateShouldNotifyDependent(
    _InputModalityInherited oldWidget,
    Set<_Aspect> dependencies,
  ) {
    final before = oldWidget.modality;
    return dependencies.any(
      (aspect) => switch (aspect) {
        _Aspect.focusVisible => modality.focusVisible != before.focusVisible,
        _Aspect.television => modality.television != before.television,
        _Aspect.longPressTimeout =>
          modality.longPressTimeout != before.longPressTimeout,
      },
    );
  }
}

/// The parts of an [InputModality] that a widget can depend on one at a time.
enum _Aspect {
  /// [InputModality.focusVisible].
  focusVisible,

  /// [InputModality.television].
  television,

  /// [InputModality.longPressTimeout].
  longPressTimeout,
}

/// What [InputModalityScope.idleFor] gives for one duration: false, and true
/// once [duration] has passed with no event, on a one-shot timer that each
/// event starts again.
class _IdleSignal extends ValueNotifier<bool> {
  /// False, with its timer armed.
  _IdleSignal(this.duration) : super(false) {
    _timer = Timer(duration, _expire);
  }

  /// How long with no event turns it true.
  final Duration duration;

  late Timer _timer;

  /// An event: not idle, and the time starts again.
  void restart() {
    _timer.cancel();
    _timer = Timer(duration, _expire);
    value = false;
  }

  void _expire() => value = true;

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }
}

/// What [InputModalityScope.idleFor] gives with no scope: never idle, and so
/// nothing to hear.
class _NeverIdle implements ValueListenable<bool> {
  const _NeverIdle();

  @override
  bool get value => false;

  @override
  void addListener(VoidCallback listener) {}

  @override
  void removeListener(VoidCallback listener) {}
}

/// Whether [event] is someone driving the app by focus: a key that moves it or
/// activates what has it, pressed without Ctrl, Alt or Meta, the modifiers that
/// make a key a shortcut ([shortcutModifierHeld]).
bool _steers(KeyDownEvent event) {
  if (shortcutModifierHeld()) return false;
  return _steeringKeys.contains(event.logicalKey);
}

/// A remote's D-pad arrives as the arrows and Select; a keyboard adds Tab,
/// Enter, Space and the page keys; a game controller its A, X, Y, Select and
/// Start buttons.
final Set<LogicalKeyboardKey> _steeringKeys = <LogicalKeyboardKey>{
  LogicalKeyboardKey.arrowUp,
  LogicalKeyboardKey.arrowDown,
  LogicalKeyboardKey.arrowLeft,
  LogicalKeyboardKey.arrowRight,
  LogicalKeyboardKey.tab,
  LogicalKeyboardKey.select,
  LogicalKeyboardKey.enter,
  LogicalKeyboardKey.numpadEnter,
  LogicalKeyboardKey.space,
  LogicalKeyboardKey.pageUp,
  LogicalKeyboardKey.pageDown,
  LogicalKeyboardKey.home,
  LogicalKeyboardKey.end,
  LogicalKeyboardKey.gameButtonA,
  LogicalKeyboardKey.gameButtonX,
  LogicalKeyboardKey.gameButtonY,
  LogicalKeyboardKey.gameButtonSelect,
  LogicalKeyboardKey.gameButtonStart,
};
