import 'dart:async';

/// One question at a time. A newer one, or [end], ends the one that still waits,
/// with null, however long its own answer takes.
final class LatestAsk<T extends Object> {
  Completer<T?>? _ended;

  Future<T?> ask(Future<T?> answer) {
    end();
    final ended = _ended = Completer();
    return Future.any([answer, ended.future]);
  }

  void end() {
    _ended?.complete(null);
    _ended = null;
  }
}
