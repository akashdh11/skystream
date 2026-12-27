import 'dart:async';

import 'package:drift/drift.dart' show QueryExecutor, QueryInterceptor;

/// Holds back the answer to one SELECT of one table, after the database has run
/// it, until [release] is called.
///
/// A store's warm-up is that SELECT. While it is held the warm-up has read its
/// rows and has not finished, so a test can issue a write at the one moment a
/// write that skipped the store's queue would commit between the warm-up's read
/// and its end, and be missing from the view. That moment depends on no timing:
/// the answer waits for the test.
///
/// Wrap a native database with `interceptWith(held)`. Nothing is held until
/// [arm] is called, so a test can set up and read the table first; then the
/// first SELECT that mentions the table is held, and every statement after it,
/// and every statement that does not begin with SELECT, passes at once.
class HeldSelect extends QueryInterceptor {
  /// Holds a SELECT that mentions [table], the table's SQL name.
  HeldSelect(this.table);

  final String table;

  final Completer<void> _reached = Completer<void>();
  final Completer<void> _released = Completer<void>();
  bool _armed = false;
  bool _taken = false;

  /// From now on the first SELECT of the table is held.
  void arm() => _armed = true;

  /// Completes when the held SELECT has run and its answer is being held.
  Future<void> get reached => _reached.future;

  /// Lets the held answer through. Calling it again does nothing.
  void release() {
    if (!_released.isCompleted) _released.complete();
  }

  /// Ends the held SELECT with a failure instead.
  void fail() {
    if (!_released.isCompleted) {
      _released.completeError(StateError('the read failed'));
    }
  }

  @override
  Future<List<Map<String, Object?>>> runSelect(
    QueryExecutor executor,
    String statement,
    List<Object?> args,
  ) async {
    final rows = await super.runSelect(executor, statement, args);
    if (_armed &&
        !_taken &&
        statement.startsWith('SELECT') &&
        statement.contains(table)) {
      _taken = true;
      _reached.complete();
      await _released.future;
    }
    return rows;
  }
}
