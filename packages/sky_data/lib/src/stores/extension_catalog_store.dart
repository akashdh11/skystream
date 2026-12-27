import 'dart:isolate' show Isolate;

import 'package:drift/drift.dart';
import 'package:meta/meta.dart';
import 'package:sky_core/sky_core.dart' show ExtensionId, ExtensionSystem;

import '../db/app_database.dart';
import 'download_record_store.dart' show RunInWorker;
import 'extension_records.dart';
import 'extension_settings_home.dart'
    show dropSourceNote, handSettings, noteSource;
import 'extension_statements.dart';
import 'nuvio_shares.dart';
import 'removed_repositories.dart';
import 'store_support.dart';

/// One refresh of the repository at [url], as
/// `ExtensionRepositoryStore.recordCheck` records it.
///
/// With [error], the refresh failed: it moves `lastCheckedAt` to [at] and
/// keeps the error, redacted and cut, and the listing, etag, update time and
/// name stay. Without, it moves `lastCheckedAt`, clears the error, and writes
/// [etag], [listingJson], [updatedAt] and [name], each only when given: a 304
/// gives only [at].
@immutable
final class ExtensionRepositoryCheck {
  const ExtensionRepositoryCheck({
    required this.url,
    required this.at,
    this.etag,
    this.error,
    this.listingJson,
    this.updatedAt,
    this.name,
    this.sharedIds,
  });

  final String url;
  final DateTime at;
  final String? etag;
  final String? error;
  final String? listingJson;
  final DateTime? updatedAt;

  /// What the repository calls itself, as its listing says.
  final String? name;

  /// With a [listingJson] of a Nuvio repository, the ids of the list whose place
  /// it takes; where there is none that can be read, its own. If the repository
  /// was there before the app noted whose a scraper's settings are, it goes on
  /// sharing those that v2 left for these ids, and for none that it lists later
  /// (`NuvioSettingsStore`). For any other one they say nothing.
  final Iterable<String>? sharedIds;
}

/// An install or an update of [id] to [version], from what its writer read:
/// the row held [expectedVersion] (null when it was not installed or not
/// there) from [expectedRepositoryUrl].
///
/// It writes the version, and [repositoryUrl], [name] and [detailsJson] when
/// given, making the row when there is none. Of the person's choices it writes
/// one: an extension that wasn't installed is switched on, whatever it was
/// before it was removed (plan 6C, 6C-R16).
///
/// [tellAs] is the token of [repositoryUrl], for an install that a pass made by
/// itself: where that is another source than the plugin had, or its first, the
/// person is told once (`ExtensionDataStore.newSources`).
@immutable
final class ExtensionPluginInstall {
  const ExtensionPluginInstall({
    required this.id,
    required this.expectedVersion,
    required this.expectedRepositoryUrl,
    required this.version,
    this.repositoryUrl,
    this.name,
    this.detailsJson,
    this.tellAs,
  });

  final ExtensionId id;
  final String? expectedVersion;
  final String? expectedRepositoryUrl;
  final String version;
  final String? repositoryUrl;
  final String? name;
  final String? detailsJson;
  final String? tellAs;

  /// Whether [row], the row of [id] as it is now, is still the one this was
  /// made from: it is installed at [expectedVersion] from
  /// [expectedRepositoryUrl], or there is no row and [expectedVersion] is
  /// null. One half of the one staleness rule, which `apply` and the batch's
  /// commit both use.
  bool matches(ExtensionPluginRecord? row) => row == null
      ? expectedVersion == null
      : row.installedVersion == expectedVersion &&
            row.repositoryUrl == expectedRepositoryUrl;
}

/// A move of installed [id]'s source from the repository [from] to [to]
/// (null: no repository), with its details rewritten to [detailsJson] when
/// given. [tellAs] is [to]'s token for one that a pass made by itself, as an
/// install's is (`ExtensionPluginInstall`).
///
/// It changes nothing else, and never makes a row.
@immutable
final class ExtensionSourceMove {
  const ExtensionSourceMove({
    required this.id,
    required this.from,
    required this.to,
    this.detailsJson,
    this.tellAs,
  });

  final ExtensionId id;
  final String? from;
  final String? to;
  final String? detailsJson;
  final String? tellAs;

  /// Whether [row], the row of [id] as it is now, is still installed and still
  /// names [from] as its repository. A missing row never matches, and nor does
  /// one uninstalled since its writer read it, though an uninstall keeps the
  /// repository: a move is for an installed plugin alone (Rulings 2H-5 and
  /// 2H-11), and would otherwise write details onto a row that has none.
  bool matches(ExtensionPluginRecord? row) =>
      row != null && row.installedVersion != null && row.repositoryUrl == from;
}

/// An uninstall of [id], installed at [expectedVersion] when its writer read
/// it. It clears the version and the details, and keeps the person's choices
/// and the seen time.
@immutable
final class ExtensionPluginRemoval {
  const ExtensionPluginRemoval({
    required this.id,
    required this.expectedVersion,
  });

  final ExtensionId id;
  final String expectedVersion;

  /// Whether [row], the row of [id] as it is now, is still installed at
  /// [expectedVersion]. A missing row never matches.
  bool matches(ExtensionPluginRecord? row) =>
      row != null && row.installedVersion == expectedVersion;
}

/// A failure of [kind] for [id], as `ExtensionFailureStore.record` records
/// it: [message] is stored redacted and cut to 500 characters, and kind
/// `cancelled` is refused with an [ArgumentError].
@immutable
final class ExtensionFailureWrite {
  const ExtensionFailureWrite({
    required this.id,
    required this.kind,
    required this.message,
    this.appVersion,
  });

  final ExtensionId id;
  final String kind;
  final String message;
  final String? appVersion;
}

/// The rows one action of [system] writes: a pass's step or its commit, or a
/// person's add, remove, install or uninstall. [ExtensionCatalogStore.apply]
/// writes them all in one transaction, at [at] where a part has no time of its
/// own.
///
/// - [states]: the state of each existing repository row, by url. The failures
///   of a removed Nuvio repository's scrapers go with it, and the settings that
///   are theirs alone (`NuvioSettingsStore`); one that is added again starts with
///   none.
///   One that is removed loses its address by the end of the write, and with it
///   its name, its listing and its etag: what stands for it says only that it is
///   the same one when it comes back, however it is spelled then.
/// - [leadsTo]: what stands for the address that a short code leads to
///   (`removedKeyOf`), by the url of a repository of [states] that was added by
///   the code. Such a one is removed at both, and there again at both.
/// - [droppedListings]: existing repository rows whose stored listing and
///   etag the write drops, keeping the rest of the row: a SkyStream or
///   CloudStream removal's (Ruling 2H-82), so the removed row neither counts
///   toward its system's listings nor is decoded again.
/// - [added]: repository rows of [system] to make, each only where its url has no
///   row, active or removed, whatever the spelling of a removed one. Its listing comes from a
///   check of the same url. A record of another system fails an assertion.
/// - [addedBy]: who brought a repository, by its url: the id of an extension,
///   or null for a person. An id is written only where this write makes the
///   row: one that is there stays whose it was. A null takes away what was
///   noted, since an address that a person adds is theirs from then on. A url
///   without an entry keeps its note, but for one whose state becomes removed,
///   which loses it.
/// - [checks]: repository refreshes.
/// - [installs], [moves] and [removals]: plugin rows, each written only where
///   its `matches` holds for the row as it is then. Nuvio ids are skipped in
///   [installs]: a Nuvio row is a person's choice.
/// - [seenPackages]: ids noted as seen in the listing of a repository, by its
///   url, beside those noted before (`ExtensionRepositoryStore.seenPackages`).
///   An add gives the whole listing, of an address that is added again too, so
///   nothing in it is ever new. A url with no row, once the write's own are
///   made, is left out.
/// - [seen]: plugins whose seen time is set to [at] where they have none,
///   making a row for one that has none. Nuvio ids are skipped.
/// - [clears]: the failure rows of an id, of one kind or (`kind` null) all.
/// - [failures]: failure rows, recorded at [at].
@immutable
final class ExtensionCatalogWrite {
  const ExtensionCatalogWrite({
    required this.system,
    required this.at,
    this.added = const [],
    this.addedBy = const {},
    this.states = const {},
    this.leadsTo = const {},
    this.droppedListings = const [],
    this.checks = const [],
    this.seenPackages = const {},
    this.installs = const [],
    this.moves = const [],
    this.removals = const [],
    this.seen = const [],
    this.clears = const [],
    this.failures = const [],
  });

  final ExtensionSystem system;
  final DateTime at;
  final List<ExtensionRepository> added;
  final Map<String, String?> addedBy;
  final Map<String, String> states;
  final Map<String, String> leadsTo;
  final List<String> droppedListings;
  final List<ExtensionRepositoryCheck> checks;
  final Map<String, Set<String>> seenPackages;
  final List<ExtensionPluginInstall> installs;
  final List<ExtensionSourceMove> moves;
  final List<ExtensionPluginRemoval> removals;
  final List<ExtensionId> seen;
  final List<({ExtensionId id, String? kind})> clears;
  final List<ExtensionFailureWrite> failures;
}

/// What [ExtensionCatalogStore.apply] wrote of an [ExtensionCatalogWrite]: the
/// urls of the repository rows it made, and the ids whose install, move and
/// removal held. A part left out was stale, or a row that was there already.
@immutable
final class ExtensionCatalogApplied {
  const ExtensionCatalogApplied({
    this.added = const {},
    this.installed = const {},
    this.moved = const {},
    this.removed = const {},
  });

  final Set<String> added;
  final Set<ExtensionId> installed;
  final Set<ExtensionId> moved;
  final Set<ExtensionId> removed;
}

/// Writes one action's extension rows, repositories, plugins and failures, in
/// one transaction (Ruling 2H-3), so a join that watches them sees one
/// emission for the whole action.
///
/// It writes on the queue the other extension stores of its database write on
/// (`extensionWriteQueue`): an action lands after every write called before it
/// on any of them, and before every write called after it. It writes through
/// the statements those stores use, never through a store, and never writes
/// over a person's choice: a plugin's `enabled` or `pinned`, or a repository's
/// `position` or `enabled` (a row it adds takes its record's). A plugin's custom
/// base URL it moves with the settings, where they change hands ([apply]).
///
/// Errors reach the caller as the database's `DataStoreException`, and then
/// nothing of the action is written.
final class ExtensionCatalogStore {
  /// A store over [db]. Long notes are joined by [runInWorker], `Isolate.run`
  /// unless a test passes another.
  ExtensionCatalogStore(AppDatabase db, {this._runInWorker = Isolate.run})
    : _db = db,
      _queue = extensionWriteQueue(db);

  final AppDatabase _db;
  final RunInWorker _runInWorker;
  final SerialQueue _queue;

  /// Writes [write] in one transaction, after every extension store write
  /// called before it, in this order:
  ///
  /// 1. its states, a repository that is added again with its address first, then
  ///    its dropped listings, on the rows that are there;
  /// 2. its added rows, each only where its url has no row, then who brought
  ///    them;
  /// 3. its checks, then the ids it notes as seen in a listing;
  /// 4. its installs, then its moves, then its removals, each read and written
  ///    only where its `matches` holds for the row as it is then, Nuvio
  ///    installs skipped. A SkyStream install from another address than its
  ///    plugin's settings belong to has them set aside, and gets those that were
  ///    set aside for its own (`ExtensionDataStore.replacing`, by which a
  ///    catalog runs one). A move leaves whose they are: its code comes later.
  ///    What the person is to be told of a SkyStream plugin's source goes along
  ///    with each (`ExtensionDataStore.newSources`);
  /// 5. its seen marks, Nuvio ids skipped;
  /// 6. its clears, then its failures;
  /// 7. last, the address of each removed repository goes, also of one that an
  ///    older version left (`concealing`), and with it what the file still holds
  ///    of it.
  ///
  /// Answers what it wrote of the parts that may be left out. A failure of
  /// kind `cancelled` is refused with an [ArgumentError], and an added
  /// repository of another system than the write's fails an assertion; then
  /// the action is not written.
  ///
  /// Call it outside any transaction of your own: it waits for the writes
  /// before it, and one of those may be waiting for your transaction.
  Future<ExtensionCatalogApplied> apply(ExtensionCatalogWrite write) =>
      _queue.run(
        () => concealing(
          _db,
          write.system,
          () => _apply(write),
          removes:
              write.states.containsValue(ExtensionRepository.removedState) ||
              write.added.any(
                (r) => r.state == ExtensionRepository.removedState,
              ),
          leadsTo: write.leadsTo,
        ),
      );

  Future<ExtensionCatalogApplied> _apply(ExtensionCatalogWrite write) async {
    assert(
      write.added.every((r) => r.system == write.system),
      "an added repository is of its write's system",
    );
    final db = _db;
    final system = write.system;
    final atMs = write.at.millisecondsSinceEpoch;

    for (final MapEntry(key: url, value: state) in write.states.entries) {
      await writeRepositoryState(
        db,
        system,
        url,
        state,
        leadsTo: write.leadsTo[url],
        atMs: atMs,
      );
    }
    for (final url in write.droppedListings) {
      await updateRepository(
        db,
        system,
        url,
        const ExtensionRepositoriesCompanion(
          listingJson: Value(null),
          etag: Value(null),
        ),
      );
    }

    final added = <String>{};
    final isNuvio = system == ExtensionSystem.nuvio;
    if (isNuvio && write.added.isNotEmpty) await noteNuvioShares(db);
    for (final r in write.added) {
      if (await repositoryRowAt(db, system, r.url) != null) continue;
      if (isNuvio) await refuseNuvioTwin(db, r.url);
      final row = await db
          .into(db.extensionRepositories)
          .insertReturningOrNull(
            repositoryRowOf(r),
            mode: InsertMode.insertOrIgnore,
          );
      if (row == null) continue;
      added.add(r.url);
      if (isNuvio) await forgetNuvioRepository(db, r.url);
    }
    await returnKept(db, system, [
      for (final r in write.added)
        if (r.state == ExtensionRepository.activeState && added.contains(r.url))
          r.url,
    ]);
    for (final MapEntry(key: url, value: by) in write.addedBy.entries) {
      if (by == null || added.contains(url)) {
        await writeAddedBy(db, system, url, by);
      }
    }

    for (final check in write.checks) {
      await writeCheck(
        db,
        system,
        check,
        justAdded: added.contains(check.url),
        run: _runInWorker,
      );
    }
    for (final MapEntry(key: url, value: ids) in write.seenPackages.entries) {
      await writeSeenPackages(db, system, url, ids, run: _runInWorker);
    }

    final installed = <ExtensionId>{};
    for (final install in write.installs) {
      if (install.id.system == ExtensionSystem.nuvio) continue;
      final row = await readPlugin(db, install.id);
      if (!install.matches(row)) continue;
      final change = installChange(
        version: install.version,
        repositoryUrl: install.repositoryUrl,
        name: install.name,
        detailsJson: install.detailsJson,
      );
      // An update keeps the switch; one that was removed comes back on (plan
      // 6C, 6C-R16), also when an older version of the app removed it.
      await writePlugin(
        db,
        install.id,
        row?.installedVersion == null
            ? change.copyWith(enabled: const Value(true))
            : change,
      );
      if (install.id.system == ExtensionSystem.skystream) {
        if (install.repositoryUrl case final from?) {
          // Its settings follow the address, not the name (plan 6C, 6C-13).
          await handSettings(
            db,
            install.id,
            repositoryUrl: from,
            before: row,
            atMs: atMs,
          );
          await noteSource(
            db,
            install.id,
            from: row?.repositoryUrl,
            to: from,
            tellAs: install.tellAs,
            atMs: atMs,
          );
        }
      }
      installed.add(install.id);
    }
    final moved = <ExtensionId>{};
    for (final move in write.moves) {
      if (!move.matches(await readPlugin(db, move.id))) continue;
      await updatePlugin(
        db,
        move.id,
        ExtensionPluginsCompanion(
          repositoryUrl: Value(move.to),
          detailsJson: Value.absentIfNull(move.detailsJson),
        ),
      );
      if (move.id.system == ExtensionSystem.skystream) {
        await noteSource(
          db,
          move.id,
          from: move.from,
          to: move.to,
          tellAs: move.tellAs,
          atMs: atMs,
        );
      }
      moved.add(move.id);
    }
    final removed = <ExtensionId>{};
    for (final removal in write.removals) {
      if (!removal.matches(await readPlugin(db, removal.id))) continue;
      await updatePlugin(db, removal.id, uninstallChange);
      if (removal.id.system == ExtensionSystem.skystream) {
        await dropSourceNote(db, removal.id.id);
      }
      removed.add(removal.id);
    }

    await writeSeen(db, [
      for (final id in write.seen)
        if (id.system != ExtensionSystem.nuvio) id,
    ], atMs: atMs);

    for (final clear in write.clears) {
      await clearFailures(db, clear.id, kind: clear.kind);
    }
    for (final failure in write.failures) {
      await writeFailure(db, failure, atMs: atMs);
    }

    return ExtensionCatalogApplied(
      added: Set.unmodifiable(added),
      installed: Set.unmodifiable(installed),
      moved: Set.unmodifiable(moved),
      removed: Set.unmodifiable(removed),
    );
  }
}
