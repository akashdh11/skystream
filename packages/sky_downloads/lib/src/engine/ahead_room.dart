import 'dart:async';

/// The memory for parts of streams that wait for their turn to be written, one
/// room for all films (plan 5D, R9).
///
/// It is no hard limit: the part whose turn it is comes in always, or all would
/// wait for each other.
final class AheadRoom {
  AheadRoom(this._most);

  /// How many bytes there is room for at this moment.
  final int Function() _most;

  int _held = 0;
  Completer<void>? _change;

  /// How many bytes lie in it.
  int get held => _held;

  bool get isFull => _held >= _most();

  void take(int bytes) => _held += bytes;

  void give(int bytes) {
    _held -= bytes;
    wake();
  }

  /// Lets everybody look again whether it may come in.
  void wake() {
    _change?.complete();
    _change = null;
  }

  /// Ends when there may be more room than now, or another turn.
  Future<void> get change => (_change ??= Completer<void>()).future;
}
