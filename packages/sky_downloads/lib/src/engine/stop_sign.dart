import 'dart:async';

/// Ends all that is done [during] it, once and for good.
final class StopSign {
  final Set<Completer<void>> _waiting = {};

  bool get isGiven => _isGiven;
  bool _isGiven = false;

  /// Does [work] with a future that ends when the sign is given. Each work gets
  /// one of its own, since nothing lets go of a future before it ends.
  Future<T> during<T>(Future<T> Function(Future<void> stopped) work) async {
    final waiting = Completer<void>();
    if (_isGiven) {
      waiting.complete();
    } else {
      _waiting.add(waiting);
    }
    try {
      return await work(waiting.future);
    } finally {
      _waiting.remove(waiting);
    }
  }

  /// Waits so long, or until the sign is given.
  Future<void> rest(Duration time) => during((stopped) async {
    final over = Completer<void>();
    final timer = Timer(time, over.complete);
    await Future.any([over.future, stopped]);
    timer.cancel();
  });

  void give() {
    _isGiven = true;
    for (final waiting in _waiting) {
      waiting.complete();
    }
    _waiting.clear();
  }
}
