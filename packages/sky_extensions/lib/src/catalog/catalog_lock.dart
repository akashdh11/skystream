/// One system's catalog lock (Ruling 2H-10).
library;

import 'dart:async';

import 'package:meta/meta.dart';

/// The lock of one system's catalog: every public catalog method that writes
/// takes it, for its rows and files alone, and a pass for each of its commits
/// (plan 6C-3, R6). A fetch, a list's build and any other wait hold none. So a
/// person's action waits at most for one commit, and never for a host (Ruling
/// 2H-10 held it for each fetch, too).
///
/// It is first in, first out: actions run one at a time, in the order they
/// asked. It is not reentrant: an action that asked for it again would wait
/// for itself for good, so [run] refuses that with a [StateError].
final class CatalogLock {
  /// Completes when the last action that asked has ended; null once it has. It
  /// never completes with an error, so a holder that throws still lets the next
  /// one in.
  ///
  /// A free lock keeps no future: whoever asks waits in a zone of its own. A
  /// future that has completed calls back through the zone it was made in, and
  /// a widget test makes the catalog in its fake time, which stands still while
  /// the test asks it in real time.
  Future<void>? _tail;

  /// How many actions wait for a lock, any system's, for tests.
  @visibleForTesting
  static int get debugWaiting => _waiting;
  static int _waiting = 0;

  /// Runs [action] once every action that asked before it has ended, failed
  /// or not, and gives its result. An action that throws fails its own
  /// caller's future alone, and lets the next one in.
  ///
  /// [action] runs in a zone that marks this lock held. A call of [run] from
  /// that zone while [action] runs, which would wait for [action] to end and
  /// so for good, throws a [StateError] instead. Work [action] started that
  /// asks only once it has ended waits its turn as any caller does.
  Future<T> run<T>(Future<T> Function() action) {
    final holding = Zone.current[this];
    if (holding is _Holding && holding.held) {
      throw StateError(
        'the catalog lock was asked for by its own holder, which would wait '
        'for itself for good',
      );
    }
    final previous = _tail ?? Future<void>.value();
    final done = Completer<void>();
    final ended = _tail = done.future;
    _waiting++;
    return previous
        .then((_) {
          _waiting--;
          final hold = _Holding();
          return runZoned(
            () => Future.sync(action),
            zoneValues: {this: hold},
          ).whenComplete(() => hold.held = false);
        })
        .whenComplete(() {
          if (identical(_tail, ended)) _tail = null;
          done.complete();
        });
  }
}

/// The mark a holder's zone carries: held while its action runs.
final class _Holding {
  bool held = true;
}
