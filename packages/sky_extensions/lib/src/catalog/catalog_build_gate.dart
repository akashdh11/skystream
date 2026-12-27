/// The app's one gate for the building of catalog listings (plan 6C-1, R6).
library;

import 'dart:async';
import 'dart:collection';

import 'package:meta/meta.dart';

/// The gate every build of a stored listing goes through, whatever its
/// system. A build holds what was fetched, what it decodes and what it writes,
/// some megabytes at the largest, on a worker of its own; the systems' passes
/// and a person's add run side by side, and a weak device has no room for two
/// builds at once.
final CatalogBuildGate catalogBuildGate = CatalogBuildGate();

/// First in, first out: one build at a time, in the order they asked.
///
/// A build is short, and waits for nothing that waits for the gate: it takes
/// no catalog's lock, and asks for no other build. What it needs of a stored
/// text it reads inside, so a build that waits holds none.
final class CatalogBuildGate {
  /// A gate of its own, for a test; the app has one ([catalogBuildGate]).
  @visibleForTesting
  CatalogBuildGate();

  bool _busy = false;

  /// The builds that wait, each for its turn, in the order they asked.
  final _waiting = Queue<Completer<void>>();

  /// How many builds wait for their turn, for tests.
  @visibleForTesting
  int get waiting => _waiting.length;

  /// Runs [build] once every build that asked before it has ended, at once
  /// when none is left, and gives its result. One that throws, or whose worker
  /// cannot start, fails its own caller alone, and lets the next one in.
  ///
  /// A caller waits in its own zone: tests in fake time share the app's gate,
  /// and one whose builds have ended leaves nothing for the next to wait on.
  Future<T> run<T>(Future<T> Function() build) async {
    if (_busy) {
      final turn = Completer<void>();
      _waiting.add(turn);
      await turn.future;
    }
    _busy = true;
    try {
      return await build();
    } finally {
      // The gate stays shut for the one whose turn it is.
      if (_waiting.isEmpty) {
        _busy = false;
      } else {
        _waiting.removeFirst().complete();
      }
    }
  }
}
