import 'package:flutter/services.dart'
    show KeyDownEvent, KeyEvent, KeyRepeatEvent, KeyUpEvent, LogicalKeyboardKey;

/// Tells a key that is held on a control from one that was held to get there.
///
/// A held arrow walks the focus from stop to stop. A control that keeps the
/// arrows for its value is where such a walk ends: gone on with, it would change
/// what the person only wanted to reach.
final class OwnPresses {
  LogicalKeyboardKey? _down;

  /// Whether [event] repeats a key that went down elsewhere. Ask it of every
  /// event the control hears.
  bool isCarried(KeyEvent event) {
    switch (event) {
      case KeyDownEvent(:final logicalKey):
        _down = logicalKey;
      case KeyUpEvent(:final logicalKey):
        if (logicalKey == _down) _down = null;
      case KeyRepeatEvent(:final logicalKey):
        return logicalKey != _down;
      default:
    }
    return false;
  }
}
