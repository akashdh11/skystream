import 'dart:isolate' show Isolate;

import 'package:collection/collection.dart' show ListEquality, MapEquality;
import 'package:drift/drift.dart';
import 'package:sky_core/sky_core.dart' show ExtensionId, ExtensionSystem;

import '../db/app_database.dart';
import 'download_record_store.dart' show RunInWorker;
import 'extension_catalog_store.dart' show ExtensionRepositoryCheck;
import 'extension_records.dart';
import 'extension_statements.dart';
import 'nuvio_shares.dart';
import 'removed_repositories.dart';
import 'store_support.dart';

/// The places extensions come from, one row per `(system, url)` in
/// `ExtensionRepositories`. Async only: there is no synchronous view.
///
/// Times are stored as epoch milliseconds and read as UTC. [list] and [watch]
/// order by position, then time added. Errors reach the caller as the
/// database's `DataStoreException`.
///
/// Writes run one at a time, in the order they are called, on the write queue
/// the extension stores of a database share (`extensionWriteQueue`), so call
/// them outside any transaction of your own.
class ExtensionRepositoryStore {
  /// A store over [db]. [clock] is accepted for symmetry with the other
  /// stores; every time a write stores is given by its caller. Long notes are
  /// read and joined by [runInWorker], `Isolate.run` unless a test passes
  /// another.
  ExtensionRepositoryStore(
    AppDatabase db, {
    DateTime Function()? clock,
    this._runInWorker = Isolate.run,
  }) : _db = db,
       _queue = extensionWriteQueue(db);

  final AppDatabase _db;
  final RunInWorker _runInWorker;
  final SerialQueue _queue;

  Future<List<ExtensionRepository>> list(ExtensionSystem system) =>
      selectRepositories(_db, system).map(repositoryOf).get();

  /// [list]'s rows, each with its stored listing (null when there is none),
  /// in one query, in [list]'s order: for the readers that need every
  /// listing at once, which [list] and [watch] leave unread. Of large
  /// listings, [withListing] reads one at a time.
  Future<List<({ExtensionRepository row, String? listingJson})>> withListings(
    ExtensionSystem system,
  ) => selectRepositories(_db, system, listing: true).map(_withListing).get();

  /// The row at [url] with its stored listing (null when there is none), in
  /// one query, so the listing is that row's own; null when there is no such
  /// row. A reader that needs the listings of a system one after another
  /// reads [list], then each row with this one, and never holds two.
  ///
  /// One that was removed there is found as [at] finds it, and has none.
  Future<({ExtensionRepository row, String? listingJson})?> withListing(
    ExtensionSystem system,
    String url,
  ) async => switch (await repositoryRowAt(_db, system, url, listing: true)) {
    (:final row, storedUrl: _, :final listingJson) => (
      row: row,
      listingJson: listingJson,
    ),
    null => null,
  };

  /// The row at [url], active or removed; null when there is none. One that was
  /// removed has no address any more ([ExtensionRepository.url]): it is found
  /// however its address is spelled here, and by either of the two of a short
  /// code, [leadsTo] what stands for the other (`removedKeyOf`), and has [url]
  /// in what this answers. **Nobody finds it in [list] by comparing.**
  Future<ExtensionRepository?> at(
    ExtensionSystem system,
    String url, {
    String? leadsTo,
  }) async => (await repositoryRowAt(_db, system, url, leadsTo: leadsTo))?.row;

  static ({ExtensionRepository row, String? listingJson}) _withListing(
    QueryRow r,
  ) => (row: repositoryOf(r), listingJson: r.data['listing_json'] as String?);

  Stream<List<ExtensionRepository>> watch(ExtensionSystem system) =>
      selectRepositories(_db, system).map(repositoryOf).watch();

  /// Adds the repository or replaces its row, except its listing, which stays.
  /// The scrapers of a Nuvio one that is new, or in another state than it was,
  /// start with no settings of their own (`NuvioSettingsStore`).
  Future<void> upsert(ExtensionRepository r) => _write(r, () async {
    if (r.state == ExtensionRepository.activeState) {
      await revealRepository(_db, r.system, r.url);
    }
    if (r.system == ExtensionSystem.nuvio) {
      await noteNuvioShares(_db);
      if (await stateOf(_db, r.system, r.url) != r.state) {
        if (r.state == ExtensionRepository.activeState) {
          await refuseNuvioTwin(_db, r.url);
        }
        await forgetNuvioRepository(_db, r.url);
      }
    }
    final row = repositoryRowOf(r);
    await _db
        .into(_db.extensionRepositories)
        .insert(
          row,
          onConflict: DoUpdate(
            (_) => row,
            target: [
              _db.extensionRepositories.system,
              _db.extensionRepositories.url,
            ],
          ),
        );
    if (r.state == ExtensionRepository.activeState) {
      await returnKept(_db, r.system, [r.url]);
    }
  });

  /// Runs [write], which writes [r], on the queue, all of it or none.
  Future<void> _write(ExtensionRepository r, Future<void> Function() write) =>
      _queue.run(
        () => concealing(
          _db,
          r.system,
          write,
          removes: r.state == ExtensionRepository.removedState,
        ),
      );

  /// A row that is not there is not written: no error. A repository that is
  /// removed keeps its place and its switch and loses its address
  /// ([ExtensionRepository.url]), its name, its listing and its tag, and one that
  /// is added again has the address it is added by. A
  /// removed one is no longer one that an extension brought ([addedBy]), and what
  /// failed with the scrapers of a Nuvio one is forgotten, and the settings that
  /// are theirs alone (`NuvioSettingsStore`).
  Future<void> setState(ExtensionSystem system, String url, String state) =>
      _queue.run(
        () => concealing(
          _db,
          system,
          () => writeRepositoryState(_db, system, url, state),
          removes: state == ExtensionRepository.removedState,
        ),
      );

  /// A row that is not there is not written: no error.
  Future<void> setEnabled(ExtensionSystem system, String url, bool enabled) =>
      _update(
        system,
        url,
        ExtensionRepositoriesCompanion(enabled: Value(enabled)),
      );

  /// Sets the positions of [urls] to 0..n-1 in the order given, in one
  /// transaction. The caller passes the system's full list: a partial or
  /// unknown list leaves the other rows where they were, and a duplicate's last
  /// position wins. Other systems are not touched.
  Future<void> reorder(ExtensionSystem system, List<String> urls) =>
      _queue.run(() async {
        await _db.transaction(() async {
          for (var i = 0; i < urls.length; i++) {
            await (_db.update(_db.extensionRepositories)..where(
                  (t) => t.system.equals(system.name) & t.url.equals(urls[i]),
                ))
                .write(ExtensionRepositoriesCompanion(position: Value(i)));
          }
        });
      });

  /// Records a refresh at [at]. With [error], keeps the old listing, etag,
  /// update time and name, and stores the error (redacted, cut to 500
  /// characters). Without, clears the error and stores [etag], [listingJson],
  /// [updatedAt] and [name], what the listing calls the repository, each only
  /// when given: null keeps the stored value (a 304 passes only [at]). A
  /// listing is cleared only by [remove], and by a SkyStream or CloudStream
  /// removal's catalog write (`ExtensionCatalogWrite.droppedListings`,
  /// Ruling 2H-82).
  ///
  /// Of Stremio and Nuvio, a [listingJson] that differs from the stored one
  /// comes with another [updatedAt]: their joins read the rows again by it
  /// (Ruling 2G-32, narrower since 6G-3a), and an assertion holds a writer to
  /// it.
  ///
  /// A row that is not there is not written: no error. Of a Nuvio repository that
  /// still has to say what it shares of v2's settings, a listing goes through
  /// `ExtensionCatalogStore.apply`, whose check says it
  /// (`ExtensionRepositoryCheck.sharedIds`).
  Future<void> recordCheck(
    ExtensionSystem system,
    String url, {
    required DateTime at,
    String? etag,
    String? error,
    String? listingJson,
    DateTime? updatedAt,
    String? name,
  }) => _queue.run(
    () => concealing(
      _db,
      system,
      () => writeCheck(
        _db,
        system,
        ExtensionRepositoryCheck(
          url: url,
          at: at,
          etag: etag,
          error: error,
          listingJson: listingJson,
          updatedAt: updatedAt,
          name: name,
        ),
        run: _runInWorker,
      ),
    ),
  );

  /// The listing, or null when there is none: what the last fetch returned
  /// or, until a fetch replaces it, what the v2 import wrote, which for some
  /// systems is v2's own re-encoding (`ExtensionRepositories` says which).
  Future<String?> listing(ExtensionSystem system, String url) async {
    final row =
        await (_db.selectOnly(_db.extensionRepositories)
              ..addColumns([_db.extensionRepositories.listingJson])
              ..where(
                _db.extensionRepositories.system.equals(system.name) &
                    _db.extensionRepositories.url.equals(url),
              ))
            .getSingleOrNull();
    return row?.read(_db.extensionRepositories.listingJson);
  }

  /// Deletes the row of [url] with its listing, and in the same transaction what
  /// is noted about the repository ([addedBy], [seenPackages]) and the failures
  /// that go with it: those of the Stremio add-on it is, whose id is its
  /// address, and those of a Nuvio one's scrapers. With a Nuvio one go the
  /// settings that are its scrapers' alone too (`NuvioSettingsStore`).
  ///
  /// A row that is not there is not an error.
  Future<void> remove(ExtensionSystem system, String url) => _queue.run(
    () => _db.transaction(() async {
      final stored =
          (await repositoryRowAt(_db, system, url))?.storedUrl ?? url;
      if (system == ExtensionSystem.nuvio) {
        await noteNuvioShares(_db);
        await forgetNuvioRepository(_db, stored);
      }
      await deleteRepository(_db, system, stored);
      await clearFailures(_db, ExtensionId(system, url));
      await clearFailuresUnder(_db, system, stored);
    }),
  );

  /// Which repositories of [system] an extension brought: the address, and the
  /// id of the extension, which may be gone by now. The first value comes at
  /// once, and another one only when something in it changed.
  ///
  /// One that a person added isn't in it, nor one from before the app noted
  /// this. `ExtensionCatalogWrite.addedBy` writes it.
  Stream<Map<String, String>> addedBy(ExtensionSystem system) =>
      selectAddedBy(_db, system)
          .watch()
          .map(
            (rows) => {
              for (final row in rows)
                row.data['url'] as String: row.data['added_by'] as String,
            },
          )
          .distinct(const MapEquality<String, String>().equals);

  /// The ids a person has seen in the listing of each repository of [system],
  /// by its address, removed ones too, by what stands for theirs
  /// ([ExtensionRepository.url]). A repository that isn't in it has not
  /// been looked at yet, so nothing in its listing is new: whoever looks first
  /// marks all of it as seen.
  ///
  /// With [url] only of the repository there.
  ///
  /// Only Nuvio keeps them here ([ExtensionRepositoryNotes]). Its catalog notes
  /// what a repository has dropped too, whoever saw it. So together with the
  /// listing they say what a repository had since its first note.
  ///
  /// The notes outlive a removal. So whoever adds the address again notes its
  /// whole listing in the write that adds it
  /// (`ExtensionCatalogWrite.seenPackages`), or what came meanwhile would be
  /// new.
  Future<Map<String, Set<String>>> seenPackages(
    ExtensionSystem system, {
    String? url,
  }) async {
    if (url == null) return readSeenPackages(_db, system, run: _runInWorker);
    final stored = (await repositoryRowAt(_db, system, url))?.storedUrl ?? url;
    final seen = await readSeenPackages(
      _db,
      system,
      url: stored,
      run: _runInWorker,
    );
    return {url: ?seen[stored]};
  }

  /// How long each of the notes is that [seenPackages] reads of [system]. They
  /// only grow, so these are the same as long as what it gives is, and nothing
  /// is decoded for them.
  Future<List<(String url, int length)>> seenLengths(ExtensionSystem system) =>
      _seenLengths(system).get();

  /// [seenLengths] now and whenever they change, and [seenPackages] with them.
  Stream<List<(String url, int length)>> watchSeen(ExtensionSystem system) =>
      _seenLengths(system)
          .watch()
          .distinct(const ListEquality<(String, int)>().equals);

  Selectable<(String url, int length)> _seenLengths(ExtensionSystem system) =>
      _db
          .customSelect(
            'SELECT url, length(seen_json) AS length '
            'FROM "extension_repository_notes" '
            'WHERE system = ?1 AND seen_json IS NOT NULL ORDER BY url',
            variables: [Variable.withString(system.name)],
            readsFrom: {_db.extensionRepositoryNotes},
          )
          .map((r) => (r.data['url'] as String, r.data['length'] as int));

  /// Notes that a person has seen [ids] in the listing at [url], beside those
  /// noted before. No ids at all still note that somebody has looked. A row
  /// that is not there is not written: no error.
  Future<void> markPackagesSeen(
    ExtensionSystem system,
    String url,
    Iterable<String> ids,
  ) => _queue.run(
    () => _db.transaction(
      () => writeSeenPackages(_db, system, url, ids, run: _runInWorker),
    ),
  );

  Future<void> _update(
    ExtensionSystem system,
    String url,
    ExtensionRepositoriesCompanion change,
  ) => _queue.run(() async {
    final there = await repositoryRowAt(_db, system, url);
    if (there == null) return;
    await updateRepository(_db, system, there.storedUrl, change);
  });
}
