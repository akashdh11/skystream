import 'dart:async';
import 'dart:math' show Random;

import 'package:drift/drift.dart';

import '../db/app_database.dart';
import '../extensions/extension_ids.dart';

// What every store with a synchronous view shares, and the write queue the
// extension stores share. The file is private to the package: the barrel does
// not export it.

/// Rows [readPages] reads per query, and [deleteBeyond] deletes per statement.
///
/// Small enough that no single result the main isolate decodes is large.
const int kStorePageSize = 500;

/// Runs actions one at a time, in the order they are submitted.
///
/// A store runs every write and its warm-up through one queue, so that a write
/// issued while the view is being built waits for it, and lands in the view
/// afterwards.
final class SerialQueue {
  /// Completes when the last submitted action has finished. Never completes
  /// with an error, so a failed action cannot stop the ones behind it.
  Future<void> _tail = Future<void>.value();

  /// Runs [action] after every action submitted before it has finished,
  /// failed or not, and returns its result. An action that fails fails its own
  /// future only.
  ///
  /// Do not submit from inside an action and wait for the result there: the
  /// new action queues behind the one that waits for it.
  Future<T> run<T>(Future<T> Function() action) {
    final previous = _tail;
    final done = Completer<void>();
    _tail = done.future;
    return previous.then((_) => action()).whenComplete(done.complete);
  }
}

/// The one write queue of the extension stores over [db]:
/// `ExtensionRepositoryStore`, `ExtensionPluginStore`, `ExtensionFailureStore`,
/// `NuvioSettingsStore` and `ExtensionCatalogStore` run every write on it, so
/// their writes land one at a time, in the order they were called, across all
/// five. An action of `ExtensionCatalogStore.apply` therefore lands after every
/// write called before it on any of them. Their reads are not queued, but for
/// those of `NuvioSettingsStore` that say so.
///
/// There is one per database, kept beside it, so every store over the same
/// database takes the same queue, however many are built.
///
/// Call their writes outside any transaction of your own: a write waits for
/// the ones before it, and one of those may be waiting for your transaction.
SerialQueue extensionWriteQueue(AppDatabase db) =>
    _extensionWriteQueues[db] ??= SerialQueue();

final Expando<SerialQueue> _extensionWriteQueues = Expando<SerialQueue>(
  'extension write queue',
);

/// Which Stremio add-ons' addresses a store took out of its rows in this run of
/// the app, and what stands in their place (plan 6G, R8 and R9): a page or a
/// player that was open meanwhile still holds the old one, and asks here before
/// it writes. It is kept in memory alone.
///
/// An address can hold a person's key, so nothing here shows one. Addresses are
/// compared as [ExtensionIds.normalizeStremioAddress] makes them.
final class MovedAddresses {
  final Map<String, String?> _now = {};

  /// What a row may keep of [address]: nothing (null) once it is forgotten, the
  /// one that took its place, or else [address] as it is.
  String? now(String? address) {
    if (address == null || _now.isEmpty) return address;
    final known = ExtensionIds.normalizeStremioAddress(address);
    return _now.containsKey(known) ? _now[known] : address;
  }

  /// From now on [to] stands for [from], or nothing does when it is null, and so
  /// for every address that [from] itself stands for. Both are normalised.
  ///
  /// Call what it returns when the rows couldn't be changed: all of it is then as
  /// it was.
  void Function() move(String from, String? to) {
    final before = {
      for (final MapEntry(key: old, value: now) in _now.entries)
        if (old == from || old == to || now == from) old: now,
    };
    _now
      ..updateAll((old, now) => now == from ? to : now)
      ..remove(to)
      ..[from] = to;
    return () => _now
      ..remove(from)
      ..addAll(before);
  }

  /// The add-on at [address], which is normalised, is there again.
  void isBack(String address) => _now.remove(address);
}

/// Whether a row's text is [address], which is normalised, in whatever form an
/// older version stored it. Each different text is worked out once.
bool Function(String? text) isStremioAddress(String address) {
  final known = <String, bool>{};
  return (text) =>
      text != null &&
      (known[text] ??= ExtensionIds.normalizeStremioAddress(text) == address);
}

/// A name for something that a person makes, which no other device gives.
String randomId([Random? random]) {
  final chance = random ?? Random.secure();
  return [
    for (var i = 0; i < 16; i++)
      chance.nextInt(256).toRadixString(16).padLeft(2, '0'),
  ].join();
}

/// What a store with a synchronous view keeps about its warm-up: its own name,
/// the future of the one warm-up, and whether it has completed.
///
/// The store builds its maps in a `load` function of its own and runs it
/// through [run] from `warm()`; its `peek` methods call [check] first, and its
/// `isWarm` is [isWarm].
final class WarmUp {
  /// The warm-up of the store called [storeName], the name [check] puts in its
  /// error: the store's class name, such as `HistoryStore`.
  WarmUp(String storeName) : _storeName = storeName;

  final String _storeName;
  Future<void>? _warming;
  bool _isWarm = false;

  /// Whether a [run] has completed, so the store's `peek` methods may answer.
  bool get isWarm => _isWarm;

  /// Runs [load] through [queue], after every action queued before it, and
  /// marks the store warm when it has finished. The store's view must be
  /// complete by then, and writes queued behind it find the flag set.
  ///
  /// Later calls share the first call's future, whatever they pass, so [load]
  /// runs once. If it fails, the error reaches the callers with its own stack,
  /// the store stays cold, and the next call starts again.
  Future<void> run(SerialQueue queue, Future<void> Function() load) =>
      _warming ??= queue
          .run(() async {
            await load();
            _isWarm = true;
          })
          .then(
            (_) {},
            onError: (Object error, StackTrace stack) {
              _warming = null;
              Error.throwWithStackTrace(error, stack);
            },
          );

  /// Throws a [StateError] that names the store, as `HistoryStore.warm() has
  /// not completed` does, unless [run] has completed.
  void check() {
    if (!_isWarm) {
      throw StateError('$_storeName.warm() has not completed');
    }
  }
}

/// Reads every row of [table] in the order of its text primary key, [key] on
/// the table and [keyOf] on a row, [kStorePageSize] rows a query, and hands
/// each row to [add].
///
/// Each query takes the rows after the last key of the one before, and the
/// read ends at the first page that is not full. It yields to the event loop
/// between pages, so a long table never holds the isolate for its whole read.
Future<void> readPages<T extends Table, R>(
  DatabaseConnectionUser db,
  TableInfo<T, R> table,
  GeneratedColumn<String> Function(T table) key,
  String Function(R row) keyOf,
  void Function(R row) add,
) async {
  String? after;
  for (;;) {
    final query = db.select(table)
      ..orderBy([(t) => OrderingTerm.asc(key(t))])
      ..limit(kStorePageSize);
    final from = after;
    if (from != null) query.where((t) => key(t).isBiggerThanValue(from));
    final rows = await query.get();
    rows.forEach(add);
    if (rows.length < kStorePageSize) return;
    after = keyOf(rows.last);
    await Future<void>.delayed(Duration.zero);
  }
}

/// Runs [write], whose rows held a password or an address that is to go, or may
/// have: what it replaces or deletes is overwritten in [db]'s file, however long
/// it is. The log beside the file holds it until that is emptied ([emptyLog]).
///
/// One can run in another's [write]: the outer one goes on overwriting after it.
Future<void> wiping(
  DatabaseConnectionUser db,
  Future<void> Function() write,
) async {
  final now = await db.customSelect('PRAGMA secure_delete').getSingle();
  if (now.read<int>('secure_delete') == 1) return write();
  await db.customStatement('PRAGMA secure_delete = ON');
  try {
    await write();
  } finally {
    await db.customStatement('PRAGMA secure_delete = FAST');
  }
}

/// Empties the log beside [db]'s file, which holds each row as it was written, for
/// what has been overwritten or deleted in the file itself. When somebody is
/// reading, the log goes with a later write, and this answers false.
///
/// A copy can stay in the file: when SQLite moves rows from one page to another,
/// it may leave them in the unused space of the old one, whatever `secure_delete`
/// says, until others are written there.
Future<bool> emptyLog(DatabaseConnectionUser db) async {
  final done = await db
      .customSelect('PRAGMA wal_checkpoint(TRUNCATE)')
      .getSingle();
  return done.read<int>('busy') == 0;
}

/// Gives the room that deleted rows left in [db]'s file back to the system.
///
/// It goes in steps of 4096 pages (16 MiB at SQLite's default page size), so
/// that the app's other statements get their turn between two of them. It ends
/// when no free page is left, or when a step gave none back: a file made
/// without auto-vacuum keeps its size, and uses the room again itself.
Future<void> giveRoomBack(DatabaseConnectionUser db) async {
  Future<int> freePages() async {
    final row = await db.customSelect('PRAGMA freelist_count').getSingle();
    return row.read<int>('freelist_count');
  }

  var left = await freePages();
  while (left > 0) {
    await db.customStatement('PRAGMA incremental_vacuum(4096)');
    final now = await freePages();
    if (now >= left) return;
    left = now;
  }
}

/// Deletes the rows of [table] after its newest [keep] (newest first by
/// [updatedAt], then by ascending [key]) and returns their keys, which [keyOf]
/// reads from a deleted row. Of rows tied in time at the boundary, the smaller
/// keys stay.
///
/// Runs inside the caller's transaction.
///
/// The row with key [spare], when given, is the row a write has just made. It
/// is never deleted and counts as one of the [keep] rows: when its time puts it
/// past the boundary, the oldest of the other rows that would have stayed goes
/// instead. So a write stamped by a clock that runs behind keeps its position.
/// With [keep] at 0 it stays all the same.
///
/// Rows for which [goesFirst] is true, when given, go before the others,
/// however new they are, the oldest of them first.
///
/// It deletes [kStorePageSize] rows a statement, so that no single result the
/// main isolate decodes is large: pruning a big v2 import can remove tens of
/// thousands of rows at once. The spared row is left out inside the
/// statement's own selection, so a full statement still means more to go.
Future<List<String>> deleteBeyond<T extends Table, R>(
  DatabaseConnectionUser db,
  TableInfo<T, R> table,
  GeneratedColumn<String> key,
  GeneratedColumn<int> updatedAt,
  String Function(R row) keyOf,
  int keep, {
  String? spare,
  Expression<bool>? goesFirst,
}) async {
  final keptOthers = spare == null || keep == 0 ? keep : keep - 1;
  final removed = <String>[];
  for (;;) {
    final next = db.selectOnly(table)
      ..addColumns([key])
      ..orderBy([
        if (goesFirst != null) OrderingTerm.asc(goesFirst),
        OrderingTerm.desc(updatedAt),
        OrderingTerm.asc(key),
      ])
      ..limit(kStorePageSize, offset: keptOthers);
    if (spare != null) next.where(key.isNotValue(spare));
    final rows = await (db.delete(
      table,
    )..where((_) => key.isInQuery(next))).goAndReturn();
    removed.addAll(rows.map(keyOf));
    if (rows.length < kStorePageSize) return removed;
  }
}
