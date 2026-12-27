import 'package:flutter/foundation.dart' show ValueListenable, VoidCallback;

/// Calls back each time the app comes back to the foreground: each time the
/// foreground signal turns from false to true.
///
/// It is the one copy of that check. A `RecurringIdleTask` schedules its task
/// again on a return, and start-up forgets the artwork hosts it marked down.
///
/// It compares each value with the one before it, starting from the value the
/// signal held when this was made. So leaving the foreground calls nothing, and
/// neither does a notification that brings no change, or a second true in a
/// row. The app's own signal, the lifecycle controller's `foreground`, notifies
/// only when it changes.
final class ForegroundReturns {
  /// Listens to [foreground] from now on, and calls [onReturn] on each return.
  ForegroundReturns({
    required ValueListenable<bool> foreground,
    required VoidCallback onReturn,
  }) : _foreground = foreground,
       _onReturn = onReturn,
       _wasInFront = foreground.value {
    _foreground.addListener(_changed);
  }

  final ValueListenable<bool> _foreground;
  final VoidCallback _onReturn;

  /// What the signal said at the last look.
  bool _wasInFront;

  bool _disposed = false;

  void _changed() {
    final inFront = _foreground.value;
    final returned = inFront && !_wasInFront;
    _wasInFront = inFront;
    if (returned) _onReturn();
  }

  /// Stops listening: no return is told after this. Doing it again does
  /// nothing.
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _foreground.removeListener(_changed);
  }
}
