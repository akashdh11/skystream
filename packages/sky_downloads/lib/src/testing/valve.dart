import 'dart:async';

/// Something that goes on only when a test says so: a step at a time, instead
/// of a wait for a time.
final class Valve {
  int _let = 0;
  bool _open = false;
  final List<Completer<void>> _waiting = [];

  /// How many wait to go on.
  int get waiting => _waiting.length;

  /// Returns when it is let through.
  Future<void> next() {
    if (_open) return Future.value();
    if (_let > 0) {
      _let--;
      return Future.value();
    }
    final turn = Completer<void>();
    _waiting.add(turn);
    return turn.future;
  }

  /// Lets [count] through, now or when they come.
  void let([int count = 1]) {
    for (var i = 0; i < count; i++) {
      if (_waiting.isEmpty) {
        _let++;
      } else {
        _waiting.removeAt(0).complete();
      }
    }
  }

  /// Lets everything through from now on.
  void open() {
    _open = true;
    let(_waiting.length);
  }
}
