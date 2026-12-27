import 'dart:convert' show jsonDecode, jsonEncode;
import 'dart:isolate';

import 'package:drift/drift.dart';
import 'package:sky_core/sky_core.dart' show ExtensionId, ExtensionSystem;

import '../db/app_database.dart';
import 'download_record_store.dart' show RunInWorker;
import 'extension_records.dart';
import 'extension_statements.dart';
import 'store_support.dart';

/// Install details this long (`String.length`) or longer are decoded and
/// encoded again by [ExtensionPluginStore.mergeDetails] on a worker isolate,
/// never on the calling one.
const int _workerDetailsLength = 16 * 1024;

/// The extensions that are installed, seen, or carry a user choice, one row
/// per `(system, package_name)` in `ExtensionPlugins`. Async only.
///
/// Times are stored as epoch milliseconds and read as UTC. [list] and [watch]
/// order by name, then id. Errors reach the caller as the database's
/// `DataStoreException`.
///
/// Writes run one at a time, in the order they are called, on the write queue
/// the extension stores of a database share (`extensionWriteQueue`), so call
/// them outside any transaction of your own.
///
/// A setter on an id with no row creates the row with the table's defaults
/// (enabled, not pinned, not installed), as a choice can precede an install.
/// [setUninstalled] is the exception: with nothing to clear it does nothing.
/// So is a Nuvio id, whose row is the person's choice of that scraper (its
/// runtime reads any row as one): on a missing Nuvio row only [setEnabled] and
/// [setAllEnabled] create it, and [upsert], [setInstalled], [setPinned],
/// [setCustomBaseUrl], [markSeen] and [markChecked] write nothing. A Nuvio row
/// that is there they write as any other.
class ExtensionPluginStore {
  /// A store over [db]. [clock] gives the time [markSeen] stores. Large
  /// details are merged by [runInWorker], `Isolate.run` unless a test passes
  /// another.
  ExtensionPluginStore(
    AppDatabase db, {
    DateTime Function()? clock,
    this._runInWorker = Isolate.run,
  }) : _db = db,
       _clock = clock ?? DateTime.now,
       _queue = extensionWriteQueue(db);

  final AppDatabase _db;
  final DateTime Function() _clock;
  final RunInWorker _runInWorker;
  final SerialQueue _queue;

  Future<List<ExtensionPluginRecord>> list(ExtensionSystem system) =>
      selectPlugins(_db, system).map(pluginRecordOf).get();

  Stream<List<ExtensionPluginRecord>> watch(ExtensionSystem system) =>
      selectPlugins(_db, system).map(pluginRecordOf).watch();

  Future<ExtensionPluginRecord?> get(ExtensionId id) => readPlugin(_db, id);

  /// Adds the plugin or replaces its row. The details stay, except that a
  /// record with no `installedVersion` clears them: an uninstalled row never
  /// keeps install details.
  Future<void> upsert(ExtensionPluginRecord r) => _write(
    r.id,
    ExtensionPluginsCompanion(
      name: Value(r.name),
      repositoryUrl: Value(r.repositoryUrl),
      installedVersion: Value(r.installedVersion),
      enabled: Value(r.enabled),
      pinned: Value(r.pinned),
      customBaseUrl: Value(r.customBaseUrl),
      seenAtMs: Value(r.seenAt?.millisecondsSinceEpoch),
      lastCheckedAtMs: Value(r.lastCheckedAt?.millisecondsSinceEpoch),
      detailsJson: r.installedVersion == null
          ? const Value(null)
          : const Value.absent(),
    ),
  );

  /// Records an install: the version is always written; a null [repositoryUrl],
  /// [name] or [detailsJson] keeps what is stored. The user's choices and
  /// `seenAt` are kept.
  Future<void> setInstalled(
    ExtensionId id, {
    required String version,
    String? repositoryUrl,
    String? name,
    String? detailsJson,
  }) => _write(
    id,
    installChange(
      version: version,
      repositoryUrl: repositoryUrl,
      name: name,
      detailsJson: detailsJson,
    ),
  );

  /// Clears the version and the details; keeps the choices and `seenAt`.
  /// Does nothing when there is no row.
  Future<void> setUninstalled(ExtensionId id) =>
      _queue.run(() => updatePlugin(_db, id, uninstallChange));

  /// The one setter that makes a Nuvio row: the person's choice.
  ///
  /// Switched off, [id] loses its failure of kind `load` in the same write: one
  /// that doesn't run doesn't fail to load, and switched on again it begins
  /// anew.
  Future<void> setEnabled(ExtensionId id, bool enabled) => _queue.run(
    () => _db.transaction(() async {
      await writePlugin(
        _db,
        id,
        ExtensionPluginsCompanion(enabled: Value(enabled)),
      );
      if (enabled) return;
      await clearFailures(_db, id, kind: ExtensionFailureKinds.load);
    }),
  );

  /// [setEnabled] for each of [choices], in one transaction: all of them or
  /// none, and whoever watches the plugins hears of it once.
  Future<void> setAllEnabled(Map<ExtensionId, bool> choices) async {
    if (choices.isEmpty) return;
    await _queue.run(() => writeChoices(_db, choices));
  }

  Future<void> setPinned(ExtensionId id, bool pinned) =>
      _write(id, ExtensionPluginsCompanion(pinned: Value(pinned)));

  Future<void> setCustomBaseUrl(ExtensionId id, String? url) =>
      _write(id, ExtensionPluginsCompanion(customBaseUrl: Value(url)));

  /// Sets `seenAt` to now on each id that has none, creating rows for ids
  /// that have none, but for Nuvio ids. A time already set stays.
  Future<void> markSeen(Iterable<ExtensionId> ids) => _queue.run(() async {
    final ms = _clock().millisecondsSinceEpoch;
    await _db.transaction(() => writeSeen(_db, ids, atMs: ms));
  });

  Future<void> markChecked(ExtensionId id, DateTime at) => _write(
    id,
    ExtensionPluginsCompanion(
      lastCheckedAtMs: Value(at.millisecondsSinceEpoch),
    ),
  );

  /// The installed plugins of [system], in [list]'s order. That has the rows
  /// that only carry a choice, or were seen in a listing, too: a row for every
  /// package that was ever listed.
  Future<List<ExtensionPluginRecord>> installed(ExtensionSystem system) =>
      selectPlugins(_db, system, installed: true).map(pluginRecordOf).get();

  /// The installed plugins of [system], each with its install details (null
  /// when it has none), in [list]'s order: one query, where [details] would
  /// make one a plugin. A row that only carries a choice, or was seen in a
  /// listing, is not installed, and is left out.
  Future<List<(ExtensionPluginRecord, String?)>> installedWithDetails(
    ExtensionSystem system,
  ) async {
    final rows = selectPlugins(_db, system, installed: true, details: true);
    return rows
        .map((r) => (pluginRecordOf(r), r.data['details_json'] as String?))
        .get();
  }

  /// Writes [fields] into the install details of [id] installed at
  /// [version], over the fields of the same names, keeping the others, and
  /// answers whether it wrote.
  ///
  /// It runs in the store's queue and one transaction: the details are read,
  /// and written with one `UPDATE … WHERE system = ? AND package_name = ? AND
  /// installed_version = ?`, both only where [id] is installed at [version].
  /// So a row uninstalled, removed or updated to another version meanwhile is
  /// left as it is: it never inserts a row, and never writes a version.
  /// Details that are not a JSON object, or none, are left as they are too.
  ///
  /// Details of 16 KiB or more (`String.length`) are decoded, merged and
  /// encoded on a worker isolate; smaller ones in place.
  Future<bool> mergeDetails(
    ExtensionId id, {
    required String version,
    required Map<String, Object?> fields,
  }) => _queue.run(
    () => _db.transaction(() async {
      final t = _db.extensionPlugins;
      Expression<bool> installedAt() =>
          t.system.equals(id.system.name) &
          t.packageName.equals(id.id) &
          t.installedVersion.equals(version);
      final row =
          await (_db.selectOnly(t)
                ..addColumns([t.detailsJson])
                ..where(installedAt()))
              .getSingleOrNull();
      final details = row?.read(t.detailsJson);
      if (details == null) return false;
      final merged = details.length < _workerDetailsLength
          ? _merged(details, fields)
          : await _mergedAway(_runInWorker, details, fields);
      if (merged == null) return false;
      final written = await (_db.update(t)..where((_) => installedAt())).write(
        ExtensionPluginsCompanion(detailsJson: Value(merged)),
      );
      return written > 0;
    }),
  );

  /// The install details, or null when there are none or no row.
  Future<String?> details(ExtensionId id) async {
    final t = _db.extensionPlugins;
    final row =
        await (_db.selectOnly(t)
              ..addColumns([t.detailsJson])
              ..where(
                t.system.equals(id.system.name) & t.packageName.equals(id.id),
              ))
            .getSingleOrNull();
    return row?.read(t.detailsJson);
  }

  Future<void> remove(ExtensionId id) => _queue.run(() async {
    await (_db.delete(_db.extensionPlugins)..where(
          (t) => t.system.equals(id.system.name) & t.packageName.equals(id.id),
        ))
        .go();
  });

  /// Inserts the row with [change] over the defaults, or applies [change] to
  /// the row that is there. On a Nuvio id it only applies it: a missing Nuvio
  /// row is the person's to make, by [setEnabled].
  Future<void> _write(ExtensionId id, ExtensionPluginsCompanion change) =>
      _queue.run(
        () => id.system == ExtensionSystem.nuvio
            ? updatePlugin(_db, id, change)
            : writePlugin(_db, id, change),
      );
}

/// [details] with [fields] written over it, encoded; null when [details] is
/// not a JSON object.
String? _merged(String details, Map<String, Object?> fields) {
  final Object? decoded;
  try {
    decoded = jsonDecode(details);
  } on FormatException {
    return null;
  }
  if (decoded is! Map<String, Object?>) return null;
  return jsonEncode({...decoded, ...fields});
}

/// [_merged] on a worker isolate, by [run]. A top-level function, so that the
/// computation [run] sends holds [details] and [fields] alone, and nothing of
/// the store or its database.
Future<String?> _mergedAway(
  RunInWorker run,
  String details,
  Map<String, Object?> fields,
) => run(() => _merged(details, fields));
