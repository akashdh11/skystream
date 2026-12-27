import 'package:drift/drift.dart';
import 'package:sky_core/sky_core.dart' show ExtensionId, ExtensionSystem;

import '../db/app_database.dart';
import '../extensions/extension_ids.dart';
import 'extension_catalog_store.dart' show ExtensionFailureWrite;
import 'extension_records.dart';
import 'extension_statements.dart';
import 'nuvio_shares.dart' show isNuvioRepositoryRemoved;
import 'store_support.dart';

/// The last failure of each kind for each extension, one row per
/// `(system, package_name, kind)` in `ExtensionFailures`. Async only.
///
/// Times are stored as epoch milliseconds and read as UTC. Errors reach the
/// caller as the database's `DataStoreException`.
///
/// Writes run one at a time, in the order they are called, on the write queue
/// the extension stores of a database share (`extensionWriteQueue`), so call
/// them outside any transaction of your own.
class ExtensionFailureStore {
  /// A store over [db]. [clock] gives the time [record] stores.
  ExtensionFailureStore(AppDatabase db, {DateTime Function()? clock})
    : _db = db,
      _clock = clock ?? DateTime.now,
      _queue = extensionWriteQueue(db);

  final AppDatabase _db;
  final DateTime Function() _clock;
  final SerialQueue _queue;

  /// The names of every system this version knows. A row of any other system
  /// (written by a later version) is neither listed nor counted, so it never
  /// reaches `ExtensionSystem.values.byName`.
  static final List<String> _knownSystems = [
    for (final s in ExtensionSystem.values) s.name,
  ];

  /// Adds a failure of [kind] for [id], or, when one of that kind is held,
  /// adds one to its attempts and replaces its time, message and app version.
  ///
  /// [message] is redacted and cut to 500 characters. [kind] `cancelled` is
  /// refused with an [ArgumentError]: a cancelled call is never stored.
  ///
  /// A failure of [kind] `load` for an extension that is off, or not installed
  /// any more, is dropped: the switch and the uninstall have taken its row, and
  /// a load that was still running then says nothing of the next one. So is one
  /// of a Nuvio scraper whose repository has been removed. With
  /// [ifNone] a row that is there stays as it is.
  Future<void> record(
    ExtensionId id,
    String kind,
    String message, {
    String? appVersion,
    bool ifNone = false,
  }) async {
    final failure = ExtensionFailureWrite(
      id: id,
      kind: kind,
      message: message,
      appVersion: appVersion,
    );
    final ms = _clock().millisecondsSinceEpoch;
    await _queue.run(
      () => _db.transaction(() async {
        if (kind == ExtensionFailureKinds.load && !await _loads(id)) return;
        if (ifNone && await hasFailure(_db, id, kind: kind)) return;
        await writeFailure(_db, failure, atMs: ms);
      }),
    );
  }

  /// Whether [id] may be loaded, as far as its row says: it is on, and it is
  /// installed where an extension is. One without a row is left to its caller,
  /// but for a scraper of a repository that was removed.
  Future<bool> _loads(ExtensionId id) async {
    if (id.system == ExtensionSystem.nuvio && await _isOfRemoved(id)) {
      return false;
    }
    final row = await readPlugin(_db, id);
    if (row == null) return true;
    return row.enabled &&
        (row.installed ||
            switch (id.system) {
              ExtensionSystem.skystream || ExtensionSystem.cloudstream => false,
              // Their rows hold a choice alone.
              ExtensionSystem.nuvio || ExtensionSystem.stremio => true,
            });
  }

  /// Whether the Nuvio scraper [id] is one of a removed repository, whose row
  /// stays.
  Future<bool> _isOfRemoved(ExtensionId id) =>
      isNuvioRepositoryRemoved(_db, ExtensionIds.nuvioParts(id).slug);

  /// Whether [id] has a failure of [kind], once every write asked for before
  /// has run.
  Future<bool> has(ExtensionId id, {required String kind}) =>
      _queue.run(() => hasFailure(_db, id, kind: kind));

  /// The failures, newest first, of [system] or of every system.
  ///
  /// Rows are read only for the systems this version knows (the `system`
  /// filter, an `IN` of every name when [system] is null), so a row of a
  /// system written by a later version never reaches `byName`.
  Future<List<ExtensionFailureRecord>> list({ExtensionSystem? system}) =>
      _listed(system).get();

  /// [list], again after each write that changed it. A commit of many rows is
  /// one change. The database tells of every write to the table, another
  /// system's too: a list that is as it was is not given again.
  Stream<List<ExtensionFailureRecord>> watch({ExtensionSystem? system}) =>
      _listed(system).watch().distinct(_same);

  Selectable<ExtensionFailureRecord> _listed(ExtensionSystem? system) =>
      selectFailures(
        _db,
        system == null ? _knownSystems : [system.name],
      ).map(failureRecordOf);

  static bool _same(
    List<ExtensionFailureRecord> a,
    List<ExtensionFailureRecord> b,
  ) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  /// The number of rows [list] gives, for the Settings badge. Emits again on
  /// each write.
  Stream<int> watchCount() {
    final count = countAll();
    final t = _db.extensionFailures;
    return (_db.selectOnly(t)
          ..addColumns([count])
          ..where(t.system.isIn(_knownSystems)))
        .watch()
        .map((rows) => rows.single.read(count)!);
  }

  /// Removes the failures of [id], or only those of [kind]. A row that is not
  /// there is not an error.
  Future<void> clear(ExtensionId id, {String? kind}) =>
      _queue.run(() => clearFailures(_db, id, kind: kind));

  /// Removes every failure of [system].
  Future<void> clearSystem(ExtensionSystem system) =>
      _queue.run(() => clearSystemFailures(_db, system));
}
