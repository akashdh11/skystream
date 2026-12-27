import 'dart:async';
import 'dart:isolate' show Isolate;

import 'package:drift/drift.dart';
import 'package:sky_core/sky_core.dart' show ExtensionId;

import '../db/app_database.dart';
import '../extensions/extension_ids.dart';
import 'download_record_store.dart' show RunInWorker;
import 'extension_data_store.dart' show extensionDataRow;
import 'nuvio_shares.dart';
import 'store_support.dart';

/// The rows that hold the settings of Nuvio's scrapers, and whose they are (plan
/// 6G, 6G-R18).
///
/// **A scraper's settings are its repository's.** They lie in a row of its own,
/// which starts empty and goes with the repository. v2 kept them under the
/// scraper's bare id, for every repository that lists it. Those rows stay as they
/// are, and the repositories that were there when the app first noted it go on
/// sharing them, each for the ids it listed then: nobody has to enter anything
/// again. No such row is ever made anew, so where there is none, what a person
/// enters is one repository's. Which row a scraper uses is decided in one place,
/// for every read and write here ([read]), by what is stored alone: nothing in
/// memory has a say.
///
/// **The note** is written once, after v2's import ([noteShares]). Whoever comes
/// first writes it, though: what adds, removes or checks a repository, in its own
/// transaction, or a read here. So an add is never in it. A set is fixed by the
/// write that puts another list in the place of the one that was there
/// (`ExtensionRepositoryCheck.sharedIds`), or before that by [settle].
///
/// **A repository that is removed** leaves the note in the transaction that
/// removes it, and its scrapers' own rows go with it. Added again it is new. The
/// old rows it used stay until [dropUnshared] finds that nobody shares them.
///
/// It runs its writes on the queue of the stores that write the repositories
/// (`extensionWriteQueue`), so what it found of a repository holds until it has
/// written: call them outside any transaction of your own. Errors reach the
/// caller as the database's `DataStoreException`.
///
/// What a row's text means, and that a password in it is encrypted, is
/// `NuvioSettingsVault`'s to know.
class NuvioSettingsStore {
  /// A store over [db]. Each write of a value stamps it with [clock], the
  /// device's clock when none is given. Long lists are written down by
  /// [runInWorker], `Isolate.run` unless a test passes another.
  NuvioSettingsStore(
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

  // --- Whose they are ---

  /// Notes that the repositories that are active now share the rows v2 left,
  /// unless that was noted before. It reads no list.
  Future<void> noteShares() => _queue.run(_noteShares);

  Future<void> _noteShares() => _db.transaction(() => noteNuvioShares(_db));

  /// The addresses of the noted repositories whose list hasn't said yet which
  /// ids they share the old rows for: they use them for all that they list.
  Future<List<String>> openShares() =>
      _queue.run(() => openNuvioAddresses(_db));

  /// Fixes, for each repository of [lists] whose set is open, that it shares the
  /// old rows for the ids given, those its stored list has. Call it only while no
  /// check can write another one.
  Future<void> settle(Map<String, Iterable<String>> lists) => _queue.run(
    () => _db.transaction(() async {
      for (final MapEntry(key: url, value: ids) in lists.entries) {
        await settleNuvioShare(_db, url, ids, run: _runInWorker);
      }
    }),
  );

  /// Deletes the old rows that nobody shares any more, all or none, and gives
  /// them, once a repository that shared some has been removed: the note says so
  /// until this has been done, whatever became of that repository since. While a
  /// set is open nobody can say it of any row, and they stay. What they held goes
  /// with the next [dropReplaced].
  Future<List<NuvioSettingsRow>> dropUnshared() => _queue.run(
    () => _db.transaction(() async {
      await noteNuvioShares(_db);
      return dropUnsharedNuvioRows(_db);
    }),
  );

  // --- The rows ---

  /// The row that [scraper]'s settings lie in, and what it holds, null for
  /// nothing.
  Future<NuvioSettings> read(ExtensionId scraper) async {
    final found = await readNuvioSettings(_db, scraper);
    if (found != null) return found;
    await noteShares();
    return (await readNuvioSettings(_db, scraper))!;
  }

  /// How often the repository of [scraper] was removed or added since the app
  /// started, for [change].
  int changesOf(ExtensionId scraper) =>
      nuvioChangesIn(_db, ExtensionIds.nuvioParts(scraper).slug);

  /// Writes what [next] makes of what [scraper]'s row holds, null for nothing, in
  /// one turn of the queue, in which the row is chosen too: no other write comes
  /// in between, and neither does a removal. Null from [next] deletes the row,
  /// and the value it was given leaves it as it is, its time too.
  ///
  /// [since] is what [changesOf] said as the write began. When the repository was
  /// removed since, though it may have been added again, [next] isn't asked and
  /// nothing is written, and so it is for one that is removed. It gives the row,
  /// or null for that.
  ///
  /// What it replaces is overwritten in the database's file, since it can be a
  /// password; the log beside the file holds it until [dropReplaced].
  ///
  /// The queue waits for [next], which must not wait for a store that writes on
  /// it. When it throws, nothing is written, and the error is this call's.
  Future<NuvioSettingsRow?> change(
    ExtensionId scraper,
    FutureOr<String?> Function(NuvioSettingsRow row, String? old) next, {
    required int since,
  }) => _queue.run(() async {
    if (changesOf(scraper) != since) return null;
    final slug = ExtensionIds.nuvioParts(scraper).slug;
    if (await isNuvioRepositoryRemoved(_db, slug)) return null;
    await _noteShares();
    final (:row, value: old) = (await readNuvioSettings(_db, scraper))!;
    final value = await next(row, old);
    if (value != old) await _write(row, value);
    return row;
  });

  /// [change] for a [row] that is known, as one of [rows] is, whoever uses it: it
  /// writes only over one that is there.
  Future<void> rewrite(
    NuvioSettingsRow row,
    FutureOr<String> Function(String old) next,
  ) => _queue.run(() async {
    final found = await (_db.select(
      _db.extensionData,
    )..where((t) => t.key.equals(row.key))).getSingleOrNull();
    if (found == null) return;
    final value = await next(found.value);
    if (value != found.value) await _write(row, value);
  });

  Future<void> _write(NuvioSettingsRow row, String? value) {
    final data = _db.extensionData;
    return wiping(
      _db,
      () => value == null
          ? (_db.delete(data)..where((t) => t.key.equals(row.key))).go()
          : _db
                .into(data)
                .insert(
                  extensionDataRow(
                    row.key,
                    value,
                    updatedAtMs: _clock().millisecondsSinceEpoch,
                    owner: row.owner,
                  ),
                  mode: InsertMode.insertOrReplace,
                ),
    );
  }

  /// Every row that holds a scraper's settings, the shared ones and those of a
  /// scraper's own, by their keys; with [startingWith], those whose value starts
  /// so. It runs through the queue, so it knows of every write before it.
  Future<List<NuvioSettingsRow>> rows({String? startingWith}) =>
      _queue.run(() => nuvioSettingsRows(_db, startingWith: startingWith));

  /// Takes what was replaced or deleted here, and with a repository, out of the
  /// database's log ([emptyLog]); in the file it was overwritten where it lay.
  ///
  /// What v2 left in the clear can still lie in two places after that: in the
  /// unused space of a page of the file, where SQLite may have left a copy, and in
  /// v2's own preferences, which the import reads and leaves as they are.
  Future<void> dropReplaced() => _queue.run(() => emptyLog(_db));
}
