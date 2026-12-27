// What the four runtimes' change-signal tests share (plan 2J-4, Ruling
// 2J-35 (6)): a reader of `registryChanged`, as a view reads it.

import 'package:flutter_test/flutter_test.dart';

/// A reader of a runtime's `registryChanged` (Ruling 2J-4), as a view reads
/// it: a direct subscription that, at each event, reads the runtime with
/// [_read], and notes the stream's end. Its subscription is cancelled when
/// the test ends.
final class RegistryReader<T> {
  /// Subscribes to [changes] now, reading with [_read] at each event.
  RegistryReader(Stream<void> changes, this._read) {
    final subscription = changes.listen(
      (_) => _reads.add(_read()),
      onDone: () => ended = true,
    );
    addTearDown(subscription.cancel);
  }

  final T Function() _read;
  final _reads = <T>[];
  var _told = 0;

  /// Whether the stream has ended.
  bool ended = false;

  /// How many events have come so far, read at once with no wait: after a
  /// call returns, what it delivered inside itself.
  int get heard => _reads.length;

  /// What it read at each event since the last call, once every event sent
  /// so far has come.
  Future<List<T>> news() async {
    await pumpEventQueue();
    final news = _reads.sublist(_told);
    _told = _reads.length;
    return news;
  }
}
