import 'dart:convert';
import 'dart:isolate' show Isolate;

import 'package:drift/drift.dart';
import 'package:sky_core/sky_core.dart'
    show ExtensionId, ExtensionSystem, redactAndCut;

import '../db/app_database.dart';
import '../extensions/extension_ids.dart';
import '../extensions/removed_address.dart';
import 'download_record_store.dart' show RunInWorker;
import 'extension_catalog_store.dart'
    show ExtensionFailureWrite, ExtensionRepositoryCheck;
import 'extension_records.dart';
import 'nuvio_shares.dart';
import 'removed_repositories.dart' show revealRepository;

// The statements the extension stores and `ExtensionCatalogStore.apply` share,
// one copy of each (Ruling 2H-3): a store's own write and an action's write of
// the same row run the same statement. The file is private to the package: the
// barrel does not export it.
//
// Each runs where it is called: inside an action of the stores' shared write
// queue (`extensionWriteQueue`), on its own or inside `apply`'s transaction.
// None queues or opens a transaction of its own, and none calls a store.

// Rows that are read often are read in SQL of their own and by their columns'
// names. Drift's typed select looks each column of a row up by its expression,
// on the calling isolate and for all rows in one go: on a fast Mac 1,200
// plugins held it for 13 ms, 300 failures for 3 ms and 41 repositories for
// 1.5 ms, and each now for 0.3 ms. The tables' names are quoted, as drift
// writes them.

/// The time stored as [ms], an integer or null.
DateTime? _timeOf(Object? ms) => ms == null
    ? null
    : DateTime.fromMillisecondsSinceEpoch(ms as int, isUtc: true);

// --- Repository rows ---

/// The repository rows of [system], or the one at [url], with every column but
/// the listing, which can be large and which every emission of a watch would
/// otherwise read again; with it, `listing_json`, when [listing] is set.
/// Ordered by position, then time added.
Selectable<QueryRow> selectRepositories(
  AppDatabase db,
  ExtensionSystem system, {
  String? url,
  bool listing = false,
}) => db.customSelect(
  'SELECT system, url, kind, state, name, added_at_ms, last_checked_at_ms, '
  'etag, position, enabled, last_error, last_updated_at_ms'
  '${listing ? ', listing_json' : ''} '
  'FROM "extension_repositories" WHERE system = ?1'
  '${url == null ? '' : ' AND url = ?2'} '
  'ORDER BY position, added_at_ms',
  variables: [
    Variable.withString(system.name),
    if (url != null) Variable.withString(url),
  ],
  readsFrom: {db.extensionRepositories},
);

/// The record of a row [selectRepositories] read.
///
/// The rows are read for one system, so a row of a system this version does
/// not know (written by a later version) never reaches `byName`.
ExtensionRepository repositoryOf(QueryRow r) {
  final row = r.data;
  return ExtensionRepository(
    system: ExtensionSystem.values.byName(row['system'] as String),
    url: row['url'] as String,
    kind: row['kind'] as String,
    state: row['state'] as String,
    name: row['name'] as String?,
    position: row['position'] as int,
    enabled: row['enabled'] == 1,
    addedAt: _timeOf(row['added_at_ms'])!,
    lastCheckedAt: _timeOf(row['last_checked_at_ms']),
    lastUpdatedAt: _timeOf(row['last_updated_at_ms']),
    lastError: row['last_error'] as String?,
    etag: row['etag'] as String?,
  );
}

/// The row of [r]: every column but the listing, with its error redacted and
/// cut to 500 characters, as every stored error is. The repository store's
/// `upsert` writes it over the row that is there, and an action's add writes
/// it only where there is none.
ExtensionRepositoriesCompanion repositoryRowOf(ExtensionRepository r) =>
    ExtensionRepositoriesCompanion(
      system: Value(r.system.name),
      url: Value(r.url),
      kind: Value(r.kind),
      state: Value(r.state),
      name: Value(r.name),
      addedAtMs: Value(r.addedAt.millisecondsSinceEpoch),
      lastCheckedAtMs: Value(r.lastCheckedAt?.millisecondsSinceEpoch),
      etag: Value(r.etag),
      position: Value(r.position),
      enabled: Value(r.enabled),
      lastError: Value(r.lastError == null ? null : redactAndCut(r.lastError!)),
      lastUpdatedAtMs: Value(r.lastUpdatedAt?.millisecondsSinceEpoch),
    );

/// The repository of [system] at [url], and what stands in its row for the
/// address; null when there is none. One that was removed there has no address any
/// more, or another spelling of it (`repositoryAt`, as is [leadsTo]): its record
/// has [url], as it was asked for.
///
/// **Whoever has an address and wants its row asks this**, by whatever way it
/// comes to an [updateRepository]: no row of a removed one is found by comparing.
Future<({ExtensionRepository row, String storedUrl, String? listingJson})?>
repositoryRowAt(
  AppDatabase db,
  ExtensionSystem system,
  String url, {
  String? leadsTo,
  bool listing = false,
}) async {
  final there = await selectRepositories(
    db,
    system,
    url: url,
    listing: listing,
  ).getSingleOrNull();
  if (there != null) {
    return (
      row: repositoryOf(there),
      storedUrl: url,
      listingJson: there.data['listing_json'] as String?,
    );
  }
  if (system == ExtensionSystem.stremio) return null;
  final rows = await selectRepositories(db, system).map(repositoryOf).get();
  final row = repositoryAt(rows, url, leadsTo: leadsTo);
  // Its listing went with it, or goes with the next write.
  return row == null
      ? null
      : (row: row.at(url), storedUrl: row.url, listingJson: null);
}

/// The state of the repository row of [system] at [url], or null when there is
/// none.
Future<String?> stateOf(
  AppDatabase db,
  ExtensionSystem system,
  String url,
) async => (await repositoryRowAt(db, system, url))?.row.state;

/// Applies [change] to the repository row of [system] at [url]. A row that is
/// not there is not written: no error.
Future<void> updateRepository(
  AppDatabase db,
  ExtensionSystem system,
  String url,
  ExtensionRepositoriesCompanion change,
) async {
  await (db.update(db.extensionRepositories)
        ..where((t) => t.system.equals(system.name) & t.url.equals(url)))
      .write(change);
}

/// Records [check] on the repository row of [system] at its url, as
/// `ExtensionRepositoryStore.recordCheck` and an action's checks do.
///
/// With an error, it writes `lastCheckedAt` and the error, redacted and cut to
/// 500 characters, and the listing, etag, update time and name stay. Without,
/// it writes `lastCheckedAt`, clears the error, and writes the etag, the
/// listing, the update time and the name, each only when given: a null keeps
/// what is stored (a 304 gives only the time). A listing is cleared only by
/// `ExtensionRepositoryStore.remove`.
///
/// Of Stremio and Nuvio, a listing that differs from the stored one comes with
/// another update time, which an assertion checks ([_listingIsDated]). A row
/// that is [justAdded], in the write this check is part of, is new itself.
///
/// With a listing of a Nuvio repository goes what that shares with others of the
/// settings v2 left, once ([settleNuvioShare]); long lists by [run], on a worker.
/// It is for the caller's transaction to keep the two together.
Future<void> writeCheck(
  AppDatabase db,
  ExtensionSystem system,
  ExtensionRepositoryCheck check, {
  required RunInWorker run,
  bool justAdded = false,
}) async {
  assert(
    justAdded || await _listingIsDated(db, system, check),
    'a listing that changed needs another update time: the join reads the '
    'rows again by it',
  );
  final error = check.error;
  final updatedAt = check.updatedAt;
  if (system == ExtensionSystem.nuvio &&
      error == null &&
      check.listingJson != null) {
    await noteNuvioShares(db);
    await settleNuvioShare(db, check.url, check.sharedIds, run: run);
  }
  await updateRepository(
    db,
    system,
    check.url,
    error != null
        ? ExtensionRepositoriesCompanion(
            lastCheckedAtMs: Value(check.at.millisecondsSinceEpoch),
            lastError: Value(redactAndCut(error)),
          )
        : ExtensionRepositoriesCompanion(
            lastCheckedAtMs: Value(check.at.millisecondsSinceEpoch),
            lastError: const Value(null),
            etag: Value.absentIfNull(check.etag),
            listingJson: Value.absentIfNull(check.listingJson),
            lastUpdatedAtMs: updatedAt == null
                ? const Value.absent()
                : Value(updatedAt.millisecondsSinceEpoch),
            name: Value.absentIfNull(check.name),
          ),
  );
}

/// Whether [check] keeps the rule Stremio's and Nuvio's joins rest on (Ruling
/// 2G-32, narrower since 6G-3a): they compare a row's update time and not its
/// listing, so one written with the time the row has would never be read.
///
/// True for the other systems, for a check that writes no listing or the one
/// that is stored, and for a row that is not there. It reads the stored
/// listing, so only an assertion asks it.
Future<bool> _listingIsDated(
  AppDatabase db,
  ExtensionSystem system,
  ExtensionRepositoryCheck check,
) async {
  final listing = check.listingJson;
  if (listing == null || check.error != null) return true;
  if (system != ExtensionSystem.stremio && system != ExtensionSystem.nuvio) {
    return true;
  }
  final stored = await selectRepositories(
    db,
    system,
    url: check.url,
    listing: true,
  ).getSingleOrNull();
  if (stored == null || stored.data['listing_json'] == listing) return true;
  final updatedAt = check.updatedAt?.millisecondsSinceEpoch;
  return updatedAt != null && updatedAt != stored.data['last_updated_at_ms'];
}

// --- What is noted about a repository ---

/// Who brought each repository of [system] that an extension brought: its
/// address and the extension's id.
Selectable<QueryRow> selectAddedBy(AppDatabase db, ExtensionSystem system) =>
    db.customSelect(
      'SELECT url, added_by FROM "extension_repository_notes" '
      'WHERE system = ?1 AND added_by IS NOT NULL',
      variables: [Variable.withString(system.name)],
      readsFrom: {db.extensionRepositoryNotes},
    );

/// Notes that the extension [by] brought the repository of [system] at [url],
/// or, when it is null, that none did.
Future<void> writeAddedBy(
  AppDatabase db,
  ExtensionSystem system,
  String url,
  String? by,
) async {
  final t = db.extensionRepositoryNotes;
  final change = ExtensionRepositoryNotesCompanion(addedBy: Value(by));
  if (by == null) {
    await (db.update(t)..where(
          (n) =>
              n.system.equals(system.name) &
              n.url.equals(url) &
              n.addedBy.isNotNull(),
        ))
        .write(change);
    return;
  }
  await db
      .into(t)
      .insert(
        change.copyWith(system: Value(system.name), url: Value(url)),
        onConflict: DoUpdate((_) => change, target: [t.system, t.url]),
      );
}

/// The ids a person has seen in the listing of each repository of [system], or
/// of the one at [url]. A repository nobody has looked at has no entry, and nor
/// has one whose note can't be read: it is looked at afresh.
///
/// Long ones are decoded by [run], on a worker.
Future<Map<String, Set<String>>> readSeenPackages(
  AppDatabase db,
  ExtensionSystem system, {
  String? url,
  RunInWorker run = Isolate.run,
}) async {
  final texts = await _seenTexts(db, system, url: url);
  final length = texts.values.fold(0, (sum, text) => sum + text.length);
  return length < _workerSeenLength ? _seenIn(texts) : _seenAway(run, texts);
}

/// The length of the noted ids, in UTF-16 code units, from which on they are
/// decoded, joined and encoded on a worker isolate, never on the calling one.
const int _workerSeenLength = 16 * 1024;

Future<Map<String, String>> _seenTexts(
  AppDatabase db,
  ExtensionSystem system, {
  String? url,
}) async {
  final rows = await db
      .customSelect(
        'SELECT url, seen_json FROM "extension_repository_notes" '
        'WHERE system = ?1 AND seen_json IS NOT NULL'
        '${url == null ? '' : ' AND url = ?2'}',
        variables: [
          Variable.withString(system.name),
          if (url != null) Variable.withString(url),
        ],
        readsFrom: {db.extensionRepositoryNotes},
      )
      .get();
  return {
    for (final row in rows)
      row.data['url'] as String: row.data['seen_json'] as String,
  };
}

/// [_seenIn], run by [run]. A function of its own, so the worker's closure
/// holds its parameters alone, never the database.
Future<Map<String, Set<String>>> _seenAway(
  RunInWorker run,
  Map<String, String> texts,
) => run(() => _seenIn(texts));

Map<String, Set<String>> _seenIn(Map<String, String> texts) => {
  for (final MapEntry(key: url, value: text) in texts.entries)
    url: ?_seenOf(text),
};

Set<String>? _seenOf(String json) {
  try {
    return {
      for (final id in jsonDecode(json) as List)
        if (id is String) id,
    };
  } on FormatException {
    return null;
  } on TypeError {
    return null;
  }
}

/// Notes that a person has seen [ids] in the listing of the repository of
/// [system] at [address], beside those noted before. With no ids it still notes
/// that somebody has looked. Nothing is written for a repository that has no
/// row, or when every id was noted already. An id that is longer than one can be
/// ([ExtensionIds.longestNuvioScraperId]) is left out.
///
/// Long ones are joined by [run], on a worker.
Future<void> writeSeenPackages(
  AppDatabase db,
  ExtensionSystem system,
  String address,
  Iterable<String> ids, {
  RunInWorker run = Isolate.run,
}) async {
  final url = (await repositoryRowAt(db, system, address))?.storedUrl;
  if (url == null) return;
  final before = (await _seenTexts(db, system, url: url))[url];
  final more = [
    for (final id in ids)
      if (id.length <= ExtensionIds.longestNuvioScraperId) id,
  ];
  final length = more.fold(before?.length ?? 0, (sum, id) => sum + id.length);
  final joined = length < _workerSeenLength
      ? _joinedSeen(before, more)
      : await _joinedAway(run, before, more);
  if (joined == null) return;
  final t = db.extensionRepositoryNotes;
  final change = ExtensionRepositoryNotesCompanion(seenJson: Value(joined));
  await db
      .into(t)
      .insert(
        change.copyWith(system: Value(system.name), url: Value(url)),
        onConflict: DoUpdate((_) => change, target: [t.system, t.url]),
      );
}

/// [before], the noted ids as stored, with [more] beside them; null when it has
/// them all.
String? _joinedSeen(String? before, List<String> more) {
  final known = before == null ? null : _seenOf(before);
  final seen = {...?known, ...more};
  if (known != null && seen.length == known.length) return null;
  return jsonEncode([...seen]);
}

Future<String?> _joinedAway(
  RunInWorker run,
  String? before,
  List<String> more,
) => run(() => _joinedSeen(before, more));

/// Sets the state of the repository row of [system] at [url], when there is
/// one. One that is added again has its address again ([revealRepository], also
/// for [leadsTo], and with [atMs]); one that is removed keeps it to the end of the
/// write (`concealing`), which its caller runs this in. It was brought by nobody any more: whoever adds it
/// again says who does. The failures of a Nuvio one's scrapers go with it, and
/// so does what is saved for them alone; one that is added again starts without
/// ([forgetNuvioRepository]).
Future<void> writeRepositoryState(
  AppDatabase db,
  ExtensionSystem system,
  String url,
  String state, {
  String? leadsTo,
  int? atMs,
}) async {
  if (state == ExtensionRepository.activeState) {
    await revealRepository(db, system, url, leadsTo: leadsTo, atMs: atMs);
  }
  if (system == ExtensionSystem.nuvio) {
    await noteNuvioShares(db);
    final before = await stateOf(db, system, url);
    if (before != null && before != state) {
      if (state == ExtensionRepository.activeState) {
        await refuseNuvioTwin(db, url);
      }
      await forgetNuvioRepository(db, url);
    }
  }
  await updateRepository(
    db,
    system,
    url,
    ExtensionRepositoriesCompanion(state: Value(state)),
  );
  if (state == ExtensionRepository.removedState) {
    await writeAddedBy(db, system, url, null);
    await clearFailuresUnder(db, system, url);
  }
}

// --- Plugin rows ---

/// Whether an installed plugin's files are missing: it has an `install`
/// failure row. Every install clears that row in the write that installs, and
/// a failed update writes an `update` row, so an installed plugin has one only
/// where its catalog found its files gone (plan 6C-4).
///
/// It is read with the row, so a watch of the plugins tells of it: the writes
/// that set or clear an `install` row say that the plugins changed
/// ([_pluginsChanged]). No other failure write wakes such a watch.
const String _filesMissing =
    '(p.installed_version IS NOT NULL AND EXISTS ('
    'SELECT 1 FROM "extension_failures" f '
    'WHERE f.system = p.system AND f.package_name = p.package_name '
    "AND f.kind = '${ExtensionFailureKinds.install}'))";

/// The plugin rows of [system], or the one of [packageName], or those that are
/// [installed], with every column but the details, which can be large and which
/// every emission of a watch would otherwise read again; with them,
/// `details_json`, when [details] is set. Ordered by name (or the id when there
/// is none) ignoring case, then id.
Selectable<QueryRow> selectPlugins(
  AppDatabase db,
  ExtensionSystem system, {
  String? packageName,
  bool installed = false,
  bool details = false,
}) => db.customSelect(
  'SELECT p.system, p.package_name, p.repository_url, p.installed_version, '
  'p.enabled, p.pinned, p.custom_base_url, p.seen_at_ms, '
  'p.last_checked_at_ms, p.name, $_filesMissing AS files_missing'
  '${details ? ', p.details_json' : ''} '
  'FROM "extension_plugins" p WHERE p.system = ?1'
  '${packageName == null ? '' : ' AND p.package_name = ?2'}'
  '${installed ? ' AND p.installed_version IS NOT NULL' : ''} '
  'ORDER BY COALESCE(p.name, p.package_name) COLLATE NOCASE, p.package_name',
  variables: [
    Variable.withString(system.name),
    if (packageName != null) Variable.withString(packageName),
  ],
  readsFrom: {db.extensionPlugins},
);

/// The record of a row [selectPlugins] read.
///
/// The rows are read for one system, so a row of a system this version does
/// not know (written by a later version) never reaches `byName`.
ExtensionPluginRecord pluginRecordOf(QueryRow r) {
  final row = r.data;
  return ExtensionPluginRecord(
    id: ExtensionId(
      ExtensionSystem.values.byName(row['system'] as String),
      row['package_name'] as String,
    ),
    name: row['name'] as String?,
    repositoryUrl: row['repository_url'] as String?,
    installedVersion: row['installed_version'] as String?,
    enabled: row['enabled'] == 1,
    pinned: row['pinned'] == 1,
    customBaseUrl: row['custom_base_url'] as String?,
    seenAt: _timeOf(row['seen_at_ms']),
    lastCheckedAt: _timeOf(row['last_checked_at_ms']),
    filesMissing: row['files_missing'] == 1,
  );
}

/// The row of [id], without its details, or null when there is none.
Future<ExtensionPluginRecord?> readPlugin(
  AppDatabase db,
  ExtensionId id,
) async {
  final row = await selectPlugins(
    db,
    id.system,
    packageName: id.id,
  ).getSingleOrNull();
  return row == null ? null : pluginRecordOf(row);
}

/// Inserts the row of [id] with [change] over the table's defaults (enabled,
/// not pinned, not installed), or applies [change] to the row that is there.
Future<void> writePlugin(
  AppDatabase db,
  ExtensionId id,
  ExtensionPluginsCompanion change,
) async {
  final t = db.extensionPlugins;
  await db
      .into(t)
      .insert(
        _keyed(id, change),
        onConflict: DoUpdate((_) => change, target: [t.system, t.packageName]),
      );
}

/// Writes the person's switch of each of [choices], making the rows that aren't
/// there, and takes the `load` failure of each that is switched off, all in one
/// transaction.
Future<void> writeChoices(AppDatabase db, Map<ExtensionId, bool> choices) {
  final t = db.extensionPlugins;
  final f = db.extensionFailures;
  return db.batch((batch) {
    for (final MapEntry(key: id, value: enabled) in choices.entries) {
      final change = ExtensionPluginsCompanion(enabled: Value(enabled));
      batch.insert(
        t,
        _keyed(id, change),
        onConflict: DoUpdate((_) => change, target: [t.system, t.packageName]),
      );
      if (enabled) continue;
      batch.deleteWhere(
        f,
        (row) =>
            row.system.equals(id.system.name) &
            row.packageName.equals(id.id) &
            row.kind.equals(ExtensionFailureKinds.load),
      );
    }
  });
}

/// Applies [change] to the row of [id]. A row that is not there is not
/// written.
Future<void> updatePlugin(
  AppDatabase db,
  ExtensionId id,
  ExtensionPluginsCompanion change,
) async {
  await (db.update(db.extensionPlugins)..where(
        (t) => t.system.equals(id.system.name) & t.packageName.equals(id.id),
      ))
      .write(change);
}

/// An install's change: the [version], and the repository, name and details
/// each only when given, a null keeping what is stored. It names no choice of
/// the person's and no seen time, so those stay.
ExtensionPluginsCompanion installChange({
  required String version,
  String? repositoryUrl,
  String? name,
  String? detailsJson,
}) => ExtensionPluginsCompanion(
  installedVersion: Value(version),
  repositoryUrl: Value.absentIfNull(repositoryUrl),
  name: Value.absentIfNull(name),
  detailsJson: Value.absentIfNull(detailsJson),
);

/// An uninstall's change: no version and no details. The choices, the seen
/// time, the name and the repository stay.
const ExtensionPluginsCompanion uninstallChange = ExtensionPluginsCompanion(
  installedVersion: Value(null),
  detailsJson: Value(null),
);

/// Sets `seenAt` to [atMs] on each of [ids] that has none, as
/// `ExtensionPluginStore.markSeen` and an action's seen marks do. A time
/// already set stays.
///
/// An id with no row gets one, with the table's defaults, except a Nuvio id:
/// there a row is the person's choice of the scraper, so only a row that is
/// there is stamped (the Nuvio guard).
Future<void> writeSeen(
  AppDatabase db,
  Iterable<ExtensionId> ids, {
  required int atMs,
}) async {
  final t = db.extensionPlugins;
  final stamp = ExtensionPluginsCompanion(seenAtMs: Value(atMs));
  for (final id in ids) {
    if (id.system == ExtensionSystem.nuvio) {
      await (db.update(t)..where(
            (p) =>
                p.system.equals(id.system.name) &
                p.packageName.equals(id.id) &
                p.seenAtMs.isNull(),
          ))
          .write(stamp);
      continue;
    }
    await db
        .into(t)
        .insert(
          _keyed(id, stamp),
          onConflict: DoUpdate(
            (_) => stamp,
            target: [t.system, t.packageName],
            where: (old) => old.seenAtMs.isNull(),
          ),
        );
  }
}

ExtensionPluginsCompanion _keyed(
  ExtensionId id,
  ExtensionPluginsCompanion change,
) => change.copyWith(system: Value(id.system.name), packageName: Value(id.id));

// --- Failure rows ---

/// The failure rows of [systems], given by their names, newest first.
Selectable<QueryRow> selectFailures(AppDatabase db, List<String> systems) =>
    db.customSelect(
      'SELECT system, package_name, kind, message, failed_at_ms, attempts, '
      'app_version FROM "extension_failures" '
      'WHERE system IN (${List.filled(systems.length, '?').join(', ')}) '
      'ORDER BY failed_at_ms DESC, system, package_name, kind',
      variables: [for (final system in systems) Variable.withString(system)],
      readsFrom: {db.extensionFailures},
    );

/// The record of a row [selectFailures] read, which is of a system this version
/// knows.
ExtensionFailureRecord failureRecordOf(QueryRow r) {
  final row = r.data;
  return ExtensionFailureRecord(
    id: ExtensionId(
      ExtensionSystem.values.byName(row['system'] as String),
      row['package_name'] as String,
    ),
    kind: row['kind'] as String,
    message: row['message'] as String,
    failedAt: _timeOf(row['failed_at_ms'])!,
    attempts: row['attempts'] as int,
    appVersion: row['app_version'] as String?,
  );
}

/// Tells whoever watches the plugins that one of them has, or no longer has,
/// an `install` failure row, which their rows are read with ([_filesMissing]).
/// Inside a transaction it is told with the rest of it, once it has committed.
void _pluginsChanged(AppDatabase db) => db.notifyUpdates({
  TableUpdate.onTable(db.extensionPlugins, kind: UpdateKind.update),
});

/// Records [failure] at [atMs], as `ExtensionFailureStore.record` and an
/// action's failures do: a new row with one attempt, or, when one of that kind
/// is held, one more attempt with the time, message and app version replaced.
///
/// The message is stored redacted and cut to 500 characters. Kind `cancelled`
/// is refused with an [ArgumentError]: a cancelled call is never stored.
Future<void> writeFailure(
  AppDatabase db,
  ExtensionFailureWrite failure, {
  required int atMs,
}) async {
  final kind = failure.kind;
  if (kind == 'cancelled') {
    throw ArgumentError.value(kind, 'kind', 'a cancelled call is not stored');
  }
  final text = redactAndCut(failure.message);
  final t = db.extensionFailures;
  await db
      .into(t)
      .insert(
        ExtensionFailuresCompanion.insert(
          system: failure.id.system.name,
          packageName: failure.id.id,
          kind: kind,
          message: text,
          failedAtMs: atMs,
          attempts: 1,
          appVersion: Value(failure.appVersion),
        ),
        onConflict: DoUpdate(
          (old) => ExtensionFailuresCompanion.custom(
            message: Variable(text),
            failedAtMs: Variable(atMs),
            attempts: old.attempts + const Constant(1),
            appVersion: Variable(failure.appVersion),
          ),
          target: [t.system, t.packageName, t.kind],
        ),
      );
  if (kind == ExtensionFailureKinds.install) _pluginsChanged(db);
}

/// Whether [id] has a failure of [kind].
Future<bool> hasFailure(
  AppDatabase db,
  ExtensionId id, {
  required String kind,
}) async {
  final t = db.extensionFailures;
  final one =
      await (db.selectOnly(t)
            ..addColumns([t.attempts])
            ..where(
              t.system.equals(id.system.name) &
                  t.packageName.equals(id.id) &
                  t.kind.equals(kind),
            ))
          .getSingleOrNull();
  return one != null;
}

/// Removes the failures of [id], or only those of [kind]. A row that is not
/// there is not an error.
Future<void> clearFailures(AppDatabase db, ExtensionId id, {String? kind}) =>
    _deleteFailures(
      db,
      (t) =>
          t.system.equals(id.system.name) &
          t.packageName.equals(id.id) &
          (kind == null ? const Constant(true) : t.kind.equals(kind)),
    );

/// Removes the failures of the scrapers of the Nuvio repository at [url], which
/// go with it, whatever it lists by now. An extension of another system has a
/// row of its own, which its removal goes by.
Future<void> clearFailuresUnder(
  AppDatabase db,
  ExtensionSystem system,
  String url,
) async {
  if (system != ExtensionSystem.nuvio) return;
  final scrapers = '${nuvioSlugOfStored(url)}/%';
  await _deleteFailures(
    db,
    (t) => t.system.equals(system.name) & t.packageName.like(scrapers),
  );
}

/// Removes every failure of [system].
Future<void> clearSystemFailures(AppDatabase db, ExtensionSystem system) =>
    _deleteFailures(db, (t) => t.system.equals(system.name));

/// Deletes the failures where [where], in one statement, which gives back what
/// it deleted: whether an `install` row was among them.
Future<void> _deleteFailures(
  AppDatabase db,
  Expression<bool> Function($ExtensionFailuresTable t) where,
) async {
  final gone = await (db.delete(
    db.extensionFailures,
  )..where(where)).goAndReturn();
  if (gone.any((row) => row.kind == ExtensionFailureKinds.install)) {
    _pluginsChanged(db);
  }
}
