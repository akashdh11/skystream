import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart'
    show EditableTextState, FocusManager, KeyEventResult, TargetPlatform;
import 'package:skystream/features/remote/domain/remote_message.dart'
    show RemoteKey;

/// Presses the keys of a TV's remote in this app, as the system does it: each
/// goes the way of a real one, through the focus and the shortcuts, and one that
/// is held repeats.
///
/// Nothing leaves the app: another program never gets such a key.
final class KeyPresser {
  /// OK is the middle of a D-pad where [isTv], and Enter on a computer.
  KeyPresser({required this._isTv});

  final bool _isTv;

  /// How long a key is held before it repeats, and how often then: Android's own
  /// measures.
  static const holdsFor = Duration(milliseconds: 400);
  static const repeatsEach = Duration(milliseconds: 80);

  final Map<RemoteKey, Timer?> _held = {};

  void down(RemoteKey key) {
    if (_held.containsKey(key)) return;
    final (physical, _) = _of(key);
    // The TV's own remote holds it: one key can't go down twice.
    if (HardwareKeyboard.instance.physicalKeysPressed.contains(physical)) {
      return;
    }
    _held[key] = null;
    _send(key, ui.KeyEventType.down);
    // What it did may have let go of everything.
    if (!_held.containsKey(key)) return;
    _held[key] = Timer(holdsFor, () {
      _held[key] = Timer.periodic(
        repeatsEach,
        (_) => _send(key, ui.KeyEventType.repeat),
      );
    });
  }

  void up(RemoteKey key) {
    if (!_held.containsKey(key)) return;
    _held.remove(key)?.cancel();
    _send(key, ui.KeyEventType.up);
  }

  /// Lets go of every key: whoever held them has gone.
  void releaseAll() => [..._held.keys].forEach(up);

  /// A keyboard's Back: what closes a menu, a form or a page.
  void escape() {
    const key = (PhysicalKeyboardKey.escape, LogicalKeyboardKey.escape);
    if (HardwareKeyboard.instance.physicalKeysPressed.contains(key.$1)) return;
    FocusManager.instance.addLateKeyEventHandler(_answerAsMac);
    _sendTo(key, ui.KeyEventType.down);
    FocusManager.instance.removeLateKeyEventHandler(_answerAsMac);
    _sendTo(key, ui.KeyEventType.up);
  }

  /// A field on a Mac leaves Esc to the system's text input, which answers with
  /// this and never hears of a key that is made up here. It is asked only for a
  /// key that nothing in the app took.
  static KeyEventResult _answerAsMac(KeyEvent _) {
    if (defaultTargetPlatform != TargetPlatform.macOS) {
      return KeyEventResult.ignored;
    }
    final field = FocusManager.instance.primaryFocus?.context
        ?.findAncestorStateOfType<EditableTextState>();
    if (field == null) return KeyEventResult.ignored;
    field.performSelector('cancelOperation:');
    return KeyEventResult.handled;
  }

  void _send(RemoteKey key, ui.KeyEventType type) => _sendTo(_of(key), type);

  static void _sendTo(
    (PhysicalKeyboardKey, LogicalKeyboardKey) key,
    ui.KeyEventType type,
  ) {
    final (physical, logical) = key;
    // The engine's own way in. A key made up like this one waits for nothing.
    ui.PlatformDispatcher.instance.onKeyData?.call(
      ui.KeyData(
        timeStamp: Duration(
          microseconds: DateTime.now().microsecondsSinceEpoch,
        ),
        type: type,
        physical: physical.usbHidUsage,
        logical: logical.keyId,
        character: null,
        synthesized: true,
        deviceType: ui.KeyEventDeviceType.directionalPad,
      ),
    );
  }

  (PhysicalKeyboardKey, LogicalKeyboardKey) _of(RemoteKey key) => switch (key) {
    RemoteKey.up => (PhysicalKeyboardKey.arrowUp, LogicalKeyboardKey.arrowUp),
    RemoteKey.down => (
      PhysicalKeyboardKey.arrowDown,
      LogicalKeyboardKey.arrowDown,
    ),
    RemoteKey.left => (
      PhysicalKeyboardKey.arrowLeft,
      LogicalKeyboardKey.arrowLeft,
    ),
    RemoteKey.right => (
      PhysicalKeyboardKey.arrowRight,
      LogicalKeyboardKey.arrowRight,
    ),
    RemoteKey.ok when _isTv => (
      PhysicalKeyboardKey.select,
      LogicalKeyboardKey.select,
    ),
    RemoteKey.ok => (PhysicalKeyboardKey.enter, LogicalKeyboardKey.enter),
  };
}
