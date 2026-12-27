import 'dart:io' show Directory, File, FileSystemException, OSError, Platform;

import 'package:drift/drift.dart';
import 'package:drift/isolate.dart' show DriftRemoteException;
import 'package:drift/native.dart' show SqliteException;
import 'package:flutter/services.dart' show PlatformException;
import 'package:path/path.dart' as p;
import 'package:sky_core/sky_core.dart' show isDiskFull;

/// What a statement on the app's database throws when it fails, in place of
/// the database's own error (1I Ruling 47). [ValueFreeErrors] throws it.
///
/// Its text names the operation that failed and the type of the error, and
/// nothing else. The error's own text can hold the data: a SQLite error ends
/// with the failing statement and its values (a debrid add-on's URL, a stream
/// link, a cookie an extension kept), and the text of a
/// `DriftRemoteException` is its cause's. A write nobody awaits that fails is
/// an uncaught error, and the app's error capture keeps the text of an
/// uncaught error in its crash records and its log.
///
/// [cause] keeps the error, for a debugger: do not log or show its text.
class DataStoreException implements Exception {
  const DataStoreException(this.operation, this.errorType, this.cause);

  /// What the database was asked to do: `select`, `insert`, `update`,
  /// `delete`, `custom statement`, `batch`, `commit` or `rollback`.
  ///
  /// A statement that returns rows is named by its first word: `insert`,
  /// `update` or `delete`, and any other is a `select`. Drift runs an insert,
  /// an update or a delete with `RETURNING` (`insertReturning`,
  /// `writeReturning`, `goAndReturn`) as one that returns rows. Only these
  /// four words can be the name, whatever the statement holds.
  final String operation;

  /// The type of [cause], such as `SqliteException`, or
  /// `DriftRemoteException(SqliteException)` for an error that a database on
  /// its own isolate sent back.
  final String errorType;

  /// The error the database threw. Its text is never part of [toString].
  final Object cause;

  @override
  String toString() => 'DataStoreException: $operation failed ($errorType)';
}

/// Whether [error], a throw of the app's database, says that the device has
/// no space left for what was to be written: SQLite's `SQLITE_FULL`,
/// whichever isolate the database runs on.
///
/// SQLite ends a transaction itself when it finds no space, so drift's own
/// rollback after it fails, and what a transaction throws then is a
/// [CouldNotRollBackException] around the failure that counts.
bool isDataStoreFull(Object? error) => switch (error) {
  CouldNotRollBackException(:final cause) => isDataStoreFull(cause),
  DataStoreException(:final cause) => isNoRoom(cause),
  _ => false,
};

const _sqliteFull = 13;

/// `SQLITE_IOERR_SHMSIZE`: the small file beside the database, by which its
/// connections know of each other, couldn't be made as large as it has to be.
/// On a full device this is what an open says as often as [_sqliteFull].
const _sqliteNoRoomBeside = 4874;

/// SQLite's words for a file that it couldn't read or write, or not open: with
/// no room on the device it has those too, and they say nothing of it.
const _sqliteIoError = 10, _sqliteCantOpen = 14;

/// iOS or macOS didn't take a setting. They say nothing when they refuse one,
/// so whoever has to know looks at what they have, and throws this. A device
/// without room is the reason that is known for it, so [isNoRoomIn] asks.
final class SettingRefused implements Exception {
  const SettingRefused();

  @override
  String toString() => 'SettingRefused: the system did not take a setting';
}

/// Whether [error] says that the device has no room left for what was to be
/// written, whoever says it: the database ([isDataStoreFull]), bare or from its
/// own isolate; the system, by the number it has for that on [system], this
/// device's when none is given; or, from Android's side of a plugin, the text
/// that Linux has for it.
///
/// The text is looked at and never kept: it can hold a path or a value.
bool isNoRoom(Object? error, {String? system}) => switch (error) {
  CouldNotRollBackException(:final cause) ||
  DataStoreException(:final cause) => isNoRoom(cause, system: system),
  DriftRemoteException(:final remoteCause) => isNoRoom(
    remoteCause,
    system: system,
  ),
  SqliteException(:final resultCode, :final extendedResultCode) =>
    resultCode == _sqliteFull || extendedResultCode == _sqliteNoRoomBeside,
  FileSystemException(:final osError) => isNoRoom(osError, system: system),
  OSError(:final errorCode) => isDiskFull(
    errorCode,
    system: system ?? Platform.operatingSystem,
  ),
  PlatformException(:final code, :final message, :final details) => [
    code,
    message,
    details,
  ].any((it) => it is String && _saysNoRoom.hasMatch(it)),
  _ => false,
};

final RegExp _saysNoRoom = RegExp(
  r'\bENOSPC\b|no space left',
  caseSensitive: false,
);

/// [isNoRoom], and where the failure alone doesn't say (the database couldn't
/// open, read or write a file, or a setting wasn't taken) the device's own
/// answer: whether [folder], the database's, takes a file of 64 KB. It is gone
/// again afterwards. A device that has no room for a new database says so for
/// less than that.
Future<bool> isNoRoomIn(Directory folder, Object? error) async {
  if (isNoRoom(error)) return true;
  if (!_mayBeNoRoom(error)) return false;
  final file = File(p.join(folder.path, _roomFile));
  try {
    await file.writeAsBytes(Uint8List(64 * 1024), flush: true);
    return false;
  } on FileSystemException catch (refusal) {
    return isNoRoom(refusal);
  } finally {
    try {
      await file.delete();
    } on FileSystemException {
      // It was never made, or the next question writes over it.
    }
  }
}

const _roomFile = 'skystream.db-room';

bool _mayBeNoRoom(Object? error) => switch (error) {
  CouldNotRollBackException(:final cause) ||
  DataStoreException(:final cause) => _mayBeNoRoom(cause),
  DriftRemoteException(:final remoteCause) => _mayBeNoRoom(remoteCause),
  SqliteException(:final resultCode) =>
    resultCode == _sqliteIoError || resultCode == _sqliteCantOpen,
  SettingRefused() => true,
  _ => false,
};

/// Turns what the database throws into a [DataStoreException]: applied to the
/// app's database by `AppDatabase.open` and `AppDatabase.memory`, and to every
/// transaction started on it.
///
/// It covers the calls that run statements, and the ones that commit and roll
/// back a transaction. An [Error] passes as it is: it is a fault in the code,
/// not a failure of the database. So does drift's [CancellationException]
/// (1I Ruling 49): it carries no value, as its text is fixed, and drift knows
/// it by its type. Drift cancels the fetch of a watched query that a write has
/// made stale, and expects the cancelled fetch to throw that exception;
/// wrapped, it would reach every listener of the query as an error.
///
/// Three calls are left alone, for their errors hold no row: `ensureOpen`,
/// whose error is the file's (a file written by a newer schema, which the
/// start-up screen tells by that error) or, on a transaction, that of its
/// `BEGIN`, which drift runs there; `close`; and `beginTransaction`, which only
/// builds the executor.
///
/// The [DataStoreException] is thrown with the stack of the error it replaces.
final class ValueFreeErrors extends QueryInterceptor {
  @override
  Future<void> commitTransaction(TransactionExecutor inner) =>
      _guard('commit', inner.send);

  @override
  Future<void> rollbackTransaction(TransactionExecutor inner) =>
      _guard('rollback', inner.rollback);

  @override
  Future<void> runBatched(
    QueryExecutor executor,
    BatchedStatements statements,
  ) => _guard('batch', () => executor.runBatched(statements));

  @override
  Future<void> runCustom(
    QueryExecutor executor,
    String statement,
    List<Object?> args,
  ) => _guard('custom statement', () => executor.runCustom(statement, args));

  @override
  Future<int> runInsert(
    QueryExecutor executor,
    String statement,
    List<Object?> args,
  ) => _guard('insert', () => executor.runInsert(statement, args));

  @override
  Future<int> runDelete(
    QueryExecutor executor,
    String statement,
    List<Object?> args,
  ) => _guard('delete', () => executor.runDelete(statement, args));

  @override
  Future<int> runUpdate(
    QueryExecutor executor,
    String statement,
    List<Object?> args,
  ) => _guard('update', () => executor.runUpdate(statement, args));

  @override
  Future<List<Map<String, Object?>>> runSelect(
    QueryExecutor executor,
    String statement,
    List<Object?> args,
  ) => _guard(
    _operationOfRows(statement),
    () => executor.runSelect(statement, args),
  );

  /// Runs [run], and throws what it throws as a [DataStoreException] for
  /// [operation], an [Error] and a [CancellationException] apart: they pass as
  /// they are.
  static Future<T> _guard<T>(String operation, Future<T> Function() run) async {
    try {
      return await run();
    } on Error {
      rethrow;
    } on CancellationException {
      rethrow;
    } catch (error, stack) {
      _throwValueFree(operation, error, stack);
    }
  }

  /// The first word of a statement, when it is one of a write's.
  static final RegExp _writeWord = RegExp(
    r'^\s*(insert|update|delete)\b',
    caseSensitive: false,
  );

  /// The name of a statement that returns rows: `insert`, `update` or `delete`
  /// by its first word, whatever the case of its letters and the whitespace
  /// before them, and else `select`.
  ///
  /// The word is matched, not copied: each name below is a literal, so the
  /// text that comes out is one of four whatever the statement holds.
  static String _operationOfRows(String statement) =>
      switch (_writeWord.matchAsPrefix(statement)?.group(1)?.toLowerCase()) {
        'insert' => 'insert',
        'update' => 'update',
        'delete' => 'delete',
        _ => 'select',
      };

  static Never _throwValueFree(
    String operation,
    Object error,
    StackTrace stack,
  ) => Error.throwWithStackTrace(
    DataStoreException(operation, errorTypeOf(error), error),
    stack,
  );
}

/// The type of [error], for a text that must not hold the error's own: its
/// runtime type, and for an error that a database on its own isolate sent
/// back, the original's too, as in `DriftRemoteException(SqliteException)`.
String errorTypeOf(Object error) => error is DriftRemoteException
    ? 'DriftRemoteException(${error.remoteCause.runtimeType})'
    : '${error.runtimeType}';
