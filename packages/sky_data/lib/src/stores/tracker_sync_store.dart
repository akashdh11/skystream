import 'package:drift/drift.dart';
import 'package:meta/meta.dart';

import '../db/app_database.dart';
import '../import/import_models.dart' show ImportStep;
import 'store_support.dart';

/// The values the tracking sync keeps between runs, one row per value in
/// `TrackerSync`, found by the service they belong to and a key.
///
/// One is v2's outbox: the one JSON string of queued tracking writes
/// `HiveSyncOutboxStore` kept in `settings_box` (`sync_outbox.dart:81-104`),
/// here under [outboxService] and [outboxKey]. The store does not read the
/// string: the outbox owns its format. The others are the marks of the
/// trackers' sign-ins (Ruling 6E-R2), under each service's name, which their
/// sessions own; [secretsImported] tells those what a missing mark means.
///
/// **Values.** A value is any text. The empty string is a value; [write] with
/// null deletes the value, as v2's `setString(key, null)` deleted the key. Names
/// are kept as given: nothing about a service or a key is folded or trimmed,
/// and a pair is the two together.
///
/// **Times.** Each [write] of a value reads the clock once, when it runs, and
/// stamps the row with that time, `updatedAtMs`.
///
/// **Size.** The table holds a handful of small values and one outbox string of
/// up to some hundred kilobytes, and no bound applies to it. For that reason
/// [warm] reads it in one query: `readPages` in `store_support.dart` pages by
/// one text key, and this table's key is two columns.
///
/// **The synchronous view**, for the v2 adapters only. After [warm] the store
/// keeps every value in memory and answers [peek] at once; before that it
/// throws a [StateError]. The view changes only after a write has committed,
/// and is built from the row the database returned. The write's future completes
/// only after the view has changed, so a caller that awaits a write reads it
/// back. The writes and the warm-up run one at a time, so a write issued while
/// [warm] reads lands after the view is built, and is in it. A write that fails
/// changes neither the table nor the view. The view sees only writes made
/// through this store, so a view warmed before an import into the table would
/// miss it: the app warms the view after the import. Call the writes outside
/// any transaction of your own, which could still roll back after the view has
/// changed.
class TrackerSyncStore {
  /// A store over [db]'s tracker values. Each [write] of a value stamps it with
  /// [clock], the device's clock when none is given.
  TrackerSyncStore(AppDatabase db, {DateTime Function()? clock})
    : _db = db,
      _clock = clock ?? DateTime.now;

  /// The service of the outbox string.
  static const String outboxService = 'outbox';

  /// The key of the outbox string: the key v2 stored it under in `settings_box`.
  static const String outboxKey = 'tracking_sync_outbox_v1';

  final AppDatabase _db;
  final DateTime Function() _clock;

  /// Every write and the warm-up run through this queue, one at a time.
  final SerialQueue _queue = SerialQueue();

  final WarmUp _warmUp = WarmUp('TrackerSyncStore');
  Map<(String, String), String> _values = {};
  bool _secretsImported = false;

  // --- Writes ---

  /// Sets the value of [key] under [service], replacing the whole row of the
  /// pair, or deletes the value when [value] is null. Deleting a value that is
  /// not there is no error.
  Future<void> write(String service, String key, String? value) {
    return _queue.run(() async {
      if (value == null) {
        final removed = await (_db.delete(
          _db.trackerSync,
        )..where((t) => _pair(t, service, key))).goAndReturn();
        _updateView(
          removed: [for (final row in removed) (row.service, row.key)],
        );
        return;
      }
      final saved = await _db
          .into(_db.trackerSync)
          .insertReturning(
            trackerSyncRow(
              service,
              key,
              value,
              updatedAtMs: _clock().millisecondsSinceEpoch,
            ),
            mode: InsertMode.insertOrReplace,
          );
      _updateView(written: [saved]);
    });
  }

  // --- Reads ---

  /// The value of [key] under [service], or null when there is none.
  Future<String?> read(String service, String key) async {
    final row = await (_db.select(
      _db.trackerSync,
    )..where((t) => _pair(t, service, key))).getSingleOrNull();
    return row?.value;
  }

  // --- The synchronous view ---

  /// Reads the table into the view. Later calls share the first one's future;
  /// after a failure the next call starts again.
  Future<void> warm() => _warmUp.run(_queue, _load);

  /// Whether [warm] has completed, so [peek] answers.
  bool get isWarm => _warmUp.isWarm;

  /// The value of [key] under [service], as [read] would give it, at once.
  /// Throws a [StateError] before [warm] has completed.
  ///
  /// A name holding a lone surrogate reads back from the database as U+FFFD, so
  /// [peek] of the original text misses it; no name the sync uses does.
  String? peek(String service, String key) {
    _warmUp.check();
    return _values[(service, key)];
  }

  /// Whether this installation came from v2, and its secrets were imported or
  /// given up on: the importer's row for that step says that it is done. A new
  /// install has no such row. A tracker without a mark may be signed in then,
  /// from v2. While that step still waits, nobody is to look for a sign-in of
  /// v2's, for it lies in v2's box: a mark that says none is a person's word.
  /// Throws a [StateError] before [warm] has completed, which reads it.
  bool get secretsImported {
    _warmUp.check();
    return _secretsImported;
  }

  // --- Internals ---

  Future<void> _load() async {
    final rows = await _db.select(_db.trackerSync).get();
    final secrets = await (_db.select(
      _db.importCheckpoints,
    )..where((t) => t.step.equals(ImportStep.secrets.name))).getSingleOrNull();
    _values = {for (final row in rows) (row.service, row.key): row.value};
    _secretsImported = secrets?.state == 'done';
  }

  /// Applies a committed write to the view: the row the database returned, or
  /// the pairs it removed. Nothing to do before [warm], which reads the
  /// database itself.
  void _updateView({
    List<TrackerSyncRow> written = const [],
    List<(String, String)> removed = const [],
  }) {
    if (!_warmUp.isWarm) return;
    for (final row in written) {
      _values[(row.service, row.key)] = row.value;
    }
    removed.forEach(_values.remove);
  }
}

/// Whether a row is the one for [service] and [key].
Expression<bool> _pair($TrackerSyncTable t, String service, String key) =>
    t.service.equals(service) & t.key.equals(key);

/// The [value] of [key] under [service], stamped [updatedAtMs], as a row with
/// every column set, so that it is written whole. The one place a value's
/// columns are mapped: the store and the v2 importer write through it.
@internal
TrackerSyncCompanion trackerSyncRow(
  String service,
  String key,
  String value, {
  required int updatedAtMs,
}) => TrackerSyncCompanion(
  service: Value(service),
  key: Value(key),
  value: Value(value),
  updatedAtMs: Value(updatedAtMs),
);
