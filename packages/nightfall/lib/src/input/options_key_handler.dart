import 'package:flutter/foundation.dart' show VoidCallback;
import 'package:flutter/services.dart'
    show
        HardwareKeyboard,
        KeyDownEvent,
        KeyEvent,
        KeyRepeatEvent,
        KeyUpEvent,
        LogicalKeyboardKey;
import 'package:flutter/widgets.dart'
    show ActivateIntent, Actions, FocusNode, KeyEventResult, primaryFocus;

import 'activation_keys.dart';
import 'shortcut_modifiers.dart';

/// How options were asked for.
///
/// [OptionsKeyHandler] reports the first three, the keys. The last two are the
/// pointer's. [OptionsRegion] reads the long press and the secondary click
/// itself and passes no trigger on, so nothing reports them; they are here so
/// that every way in has a name.
enum OptionsTrigger {
  /// An activation key held until the platform's first key repeat.
  keyHold,

  /// The Menu key.
  menuKey,

  /// F10 with Shift held.
  shiftF10,

  /// A touch held for the system long-press time.
  longPress,

  /// A right click.
  secondaryClick,
}

/// Tells a press of an activation key that activates from one held for options,
/// and answers the keys that ask for options outright.
///
/// Give [handle] to the `onKeyEvent` of a [Focus] above the controls it speaks
/// for. A focused control below passes its keys up to it. [OptionsRegion] does
/// this for the widget it wraps.
///
/// **An activation key** (see [isActivationKey]) activates nothing as it goes
/// down. It starts a press, and the press ends one of two ways:
///
/// * Released first, it activates: [onActivate] is called or, when that is
///   null, the [ActivateIntent] of whatever has primary focus is invoked.
/// * Held until the platform's first key repeat, which is how a remote's long
///   press arrives, it asks for options once, with [OptionsTrigger.keyHold],
///   and then never activates, however long it stays down.
///
/// The press belongs to the key that began it: only that key's repeat and
/// release count (Ruling 3C-15). Another activation key going down without a
/// modifier starts a press of its own in its place, and the release of a key
/// whose press it is not, such as Space let go while Enter is held, is ignored
/// and calls nothing.
///
/// The framework's default shortcuts activate as a key goes down and again on
/// every repeat, so a control with options cannot leave them in charge: it
/// would activate before it knew which of the two was meant. The handler takes
/// every activation key going down and every repeat, and the shortcuts never
/// see them. That includes a repeat that arrives with no press in progress,
/// from a key that was already down when focus got here. (`nfAppShortcuts`
/// stops the repeats for the rest of the app, such as what takes focus when
/// options open.)
///
/// **Ctrl, Alt and Meta** make an activation key a shortcut, by the rule of
/// [shortcutModifierHeld] that `InputModalityScope` applies to the keys that
/// steer. A KeyDown with one held, or a repeat of such a key with no press of
/// its own in progress, is ignored, and the shortcuts outside get it. A press
/// that began without a modifier finishes as it would have: pressing Ctrl in
/// the middle of it changes nothing. Shift is not a modifier here.
///
/// **The Menu key** asks with [OptionsTrigger.menuKey], and **Shift+F10** with
/// [OptionsTrigger.shiftF10], as the key goes down. Held, they ask once.
///
/// Every other key is ignored, and so is a release that is not the press's:
/// one that follows no press, or another key's.
///
/// A handler is for one place in the tree. Its press is forgotten when
/// [reset] is called: focus that leaves with the key still down will never see
/// it come up.
///
/// It handles Space and Enter, so it does not belong above a text field.
class OptionsKeyHandler {
  /// A handler that calls [onOptions] when options are asked for, and
  /// [onActivate] when an activation key is released before they were.
  OptionsKeyHandler({required this.onOptions, this.onActivate});

  /// Called with how options were asked for.
  final void Function(OptionsTrigger trigger) onOptions;

  /// Called when an activation key is released before options were asked for.
  ///
  /// Null invokes the [ActivateIntent] of whatever has primary focus instead,
  /// which is what the key would have done without the handler: it presses the
  /// button, taps the card.
  ///
  /// Not final, so that a widget which keeps one handler across builds can
  /// point it at the callback of the build it is in, or at none.
  VoidCallback? onActivate;

  _Press _press = _Press.idle;

  /// The activation key whose going down began [_press], or null when no
  /// press is in progress. Only its repeat and release count.
  LogicalKeyboardKey? _pressKey;

  /// Whether an activation key is down and neither released nor held to its
  /// first repeat: a press that can still become either.
  bool get isHeld => _press == _Press.held;

  /// The `onKeyEvent` of the [Focus] the handler speaks for.
  KeyEventResult handle(FocusNode node, KeyEvent event) {
    final key = event.logicalKey;
    if (isActivationKey(key)) return _activation(event);
    if (key == LogicalKeyboardKey.contextMenu) {
      return _ask(event, OptionsTrigger.menuKey);
    }
    if (key == LogicalKeyboardKey.f10 &&
        HardwareKeyboard.instance.isShiftPressed) {
      return _ask(event, OptionsTrigger.shiftF10);
    }
    return KeyEventResult.ignored;
  }

  /// Forgets a press in progress, and calls nothing.
  ///
  /// For when focus leaves the widget this handler speaks for with an
  /// activation key still down: the release goes to wherever focus went, and a
  /// press left behind would still be there when focus comes back.
  void reset() {
    _press = _Press.idle;
    _pressKey = null;
  }

  KeyEventResult _activation(KeyEvent event) {
    final key = event.logicalKey;
    if (event is KeyDownEvent) {
      // With Ctrl, Alt or Meta it is a shortcut, which is not ours to take.
      if (shortcutModifierHeld()) return KeyEventResult.ignored;
      // A key going down starts a press whatever was there before, so a release
      // that never arrived cannot hold up the next press. The press is this
      // key's from now on.
      _press = _Press.held;
      _pressKey = key;
    } else if (event is KeyRepeatEvent) {
      final ours = _press != _Press.idle && key == _pressKey;
      // The repeat of a shortcut whose key going down was not ours. A press
      // that is in progress began without a modifier, and goes on whatever is
      // held.
      if (!ours && shortcutModifierHeld()) return KeyEventResult.ignored;
      // Only the press's own key holds it to options. Any other repeat is
      // taken, so the shortcuts never activate on it, and asks for nothing.
      if (ours && _press == _Press.held) {
        _press = _Press.spent;
        onOptions(OptionsTrigger.keyHold);
      }
    } else {
      // A release that follows no press, or another key's, is left to the
      // others and calls nothing.
      if (_press == _Press.idle || key != _pressKey) {
        return KeyEventResult.ignored;
      }
      final press = _press;
      reset();
      if (press == _Press.held) _activate();
    }
    return KeyEventResult.handled;
  }

  KeyEventResult _ask(KeyEvent event, OptionsTrigger trigger) {
    if (event is KeyDownEvent) onOptions(trigger);
    // A key that is held repeats, and asking once is enough. Taking the repeats
    // keeps them from the shortcuts above. The release is nobody's.
    return event is KeyUpEvent
        ? KeyEventResult.ignored
        : KeyEventResult.handled;
  }

  void _activate() {
    final callback = onActivate;
    if (callback != null) {
      callback();
      return;
    }
    final context = primaryFocus?.context;
    if (context != null) Actions.maybeInvoke(context, const ActivateIntent());
  }
}

/// Where a press of an activation key is.
enum _Press {
  /// No activation key is down, as far as the handler knows.
  idle,

  /// One is down, and may still turn out to be either.
  held,

  /// One is down and has asked for options. Its release activates nothing.
  spent,
}
