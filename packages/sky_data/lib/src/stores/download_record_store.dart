import 'dart:async';
import 'dart:convert';
import 'dart:isolate';

import 'package:collection/collection.dart';
import 'package:drift/drift.dart';
import 'package:meta/meta.dart';
import 'package:sky_core/sky_core.dart';

import '../db/app_database.dart';
import '../extensions/extension_ids.dart';
import '../models/download_file.dart';
import '../models/download_models.dart';
import '../models/download_row.dart';
import 'store_support.dart';

/// The downloads whose title a [DownloadRecordStore.readdress] gave another
/// add-on's address, and in which of its two columns. Only
/// [DownloadRecordStore.restore] reads which they are. It shows no address.
final class ReaddressedDownloads {
  const ReaddressedDownloads._(this._columns, this._left);

  /// Of no download.
  static const ReaddressedDownloads none = ReaddressedDownloads._({}, null);

  /// By task id, and not by snapshot: others may share the one it is left with.
  final Map<String, _Columns> _columns;

  /// What those columns were left with.
  final String? _left;

  /// How many downloads there are.
  int get count => _columns.length;
}

/// Runs a computation on another isolate and returns its result: the shape of
/// `Isolate.run`, which is what [DownloadRecordStore] uses.
typedef RunInWorker = Future<R> Function<R>(FutureOr<R> Function() computation);

/// A title with this many episodes or more has its snapshot key made on a
/// worker isolate.
const int _workerEpisodes = 100;

/// What [DownloadRecordStore.watchList] and [DownloadRecordStore.rowsOf] read
/// of each download that isn't being removed. What can be long stays unread:
/// the title's episodes and the side files, and all of the link but whether it
/// leads to a stream, and whether there is one.
///
/// It is plain SQL, and [_rowOf] takes the values as they come: after every
/// write the whole list becomes objects anew, on the caller's isolate. A typed
/// read of drift's looks each value up by its column, which took 3.5 ms for 100
/// downloads on a Mac. This takes less than 0.1 ms.
const String _selectRows = '''
SELECT r.task_id, r.title_key, r.episode_key, r.title_url,
  t.title, t.poster_url, t.content_type, t.provider, t.tmdb_id,
  t.source, t.addon_url, t.addon_type,
  r.episode_url, r.episode_name, r.season, r.episode, r.episode_poster_url,
  r.dub_status, r.phase, r.problem, r.file_root, r.file_path,
  r.total_bytes, r.received_bytes, r.created_at_ms, r.finished_at_ms,
  CASE WHEN json_valid(r.link_json)
    THEN json_extract(r.link_json, '\$.stream') END AS is_stream,
  CASE WHEN r.link_json IS NULL THEN 1 WHEN json_valid(r.link_json)
    THEN json_type(r.link_json, '\$.like') IS NOT NULL END AS has_no_link
FROM download_records r
INNER JOIN download_titles t
  ON t.title_url = r.title_url AND t.item_hash = r.item_hash
WHERE r.removing = 0''';

/// Snapshots a [DownloadRecordStore.readdress] writes in one statement batch,
/// with the records that point at them, so that no task the main isolate runs
/// builds many more statements than this.
const int _moveChunk = 50;

/// Snapshots a [DownloadRecordStore.readdress] reads whole at a time, episodes and
/// all, before it asks for the next few.
const int _readChunk = 10;

/// The enum values of each name, built once.
final Map<String, DubStatus> _dubStatuses = DubStatus.values.asNameMap();
final Map<String, DownloadPhase> _phases = DownloadPhase.values.asNameMap();
final Map<String, DownloadProblem> _problems = DownloadProblem.values
    .asNameMap();

/// The downloads' metadata: one row per download in `DownloadRecords`, and one
/// row per snapshot of a title's item in `DownloadTitles`, shared by the
/// downloads saved from an identical item.
///
/// v2 kept `{item, episode, timestamp}` per task id in `download_metadata_box`
/// (`storage_service.dart:916-939`), with the whole item each time. A
/// [DownloadRecord] is that entry with the item slimmed to the fields the
/// downloads path reads (see [DownloadTitle]). The v2 call that read it,
/// `getDownloadMetadata(taskId)`, is `{item: title.toItemJson(), episode:
/// episode?.toJson(), timestamp: createdAtMs}`.
///
/// **Snapshots.** A title row is a snapshot of a slim item, keyed by the
/// title's URL and the item's hash ([DownloadTitle.itemHash]). Each record
/// points at the snapshot it was saved from and reads that one, so every
/// download keeps the item it was made from, as in v2. That is what keeps its
/// file findable: `DownloadService.getDownloadPath` puts an episode in a
/// `Season N` folder only when the item lists more than one season, and
/// `getDownloadedFile` works the folder out again from the item it is given. A
/// show that gains a season between two downloads must not move the first
/// one's folder.
///
/// **Times.** The store reads no clock. The caller stamps [DownloadRecord]'s
/// `createdAtMs`, and a snapshot's `updatedAtMs` is the `createdAtMs` of the
/// save that added it.
///
/// **Saving.** [save] replaces the whole row of the task id, nothing of an
/// older save surviving. It reuses the record's snapshot when a row with the
/// item's hash is there (several episodes saved from one details page), and
/// otherwise adds one. It never rewrites a snapshot. All of it is one
/// transaction. A task saved again from another item, or under another title,
/// leaves its old snapshot, which is dropped if no other record points at it.
///
/// **Changing.** Each thing that happens to a download has a method of its own
/// ([setState], [finish], [setSize], [setLink]), which writes all that belongs
/// to it: a problem only while it fails or waits, the time it was done only when
/// it is. A task id that has no record changes nothing. Two records can be of
/// one download, or have one file, so every one goes by its task id.
///
/// What a look at the disk has found is written for all its records at once
/// ([setSizes], [finishArrived]), so [watchList] gives one new list for it. The
/// look took a while, so each record is only changed while it is still what the
/// look was for.
///
/// **Removing.** A download goes in steps, since its file can't go in the
/// record's transaction: [markRemoving], then the files, then [removeAll], which
/// deletes the records and, in the same transaction, the snapshots that no other
/// record points at. From the mark on, a record is in [removing] and nowhere
/// else, and is still there after a kill. [unmark] brings it back.
///
/// **An add-on's address.** [readdress] forgets the address of a Stremio add-on
/// that was removed, or puts the one in its place that replaced it, and
/// [restore] puts it back. A snapshot is never rewritten for it either: its hash
/// covers the address, so the records move on to the snapshot of the title with
/// the other address. From then on no save writes the old one, though the page
/// or the record it comes from still holds it.
///
/// **Order of writes.** All writes run through one queue, one at a time, in the
/// order they were called, because a save's preparation can take longer than
/// another's (see below) and a remove, or a later save of the same task, must
/// still land after it. Call them outside any transaction of your own: a write
/// waits for the ones before it, and one of those may be waiting for your
/// transaction. Reads are not queued, so await a write before reading what it
/// wrote.
///
/// **Large titles.** A snapshot's key is the JSON text of the title's episodes
/// and the hash of the title ([DownloadTitle.itemHash]). Making them for a
/// title of a few thousand episodes holds the isolate for tens of milliseconds,
/// and a frame is 16, so a title with 100 episodes or more has them made by
/// `Isolate.run`; the main isolate pays only for sending the episodes (about
/// 0.2 ms at 1,000) and receiving two strings. A smaller title is done inline,
/// where it costs about as much as the trip would.
///
/// **Parsed snapshots.** A snapshot never changes for its key, so the store
/// keeps the [DownloadTitle] it parsed from a row, by title URL and hash, and
/// every later read of the snapshot ([record], [watchRecord], [all]) uses it
/// instead of decoding the episodes' JSON again. The records of one snapshot
/// share one [DownloadTitle]. The entry goes when its snapshot is deleted.
///
/// **Lists.** [watchList] and [rowsOf] give a [DownloadRow] for each record: what
/// a list shows, without the parts that can be long, the title's episodes, the
/// link and the side files. [record] and [all] read the whole
/// [DownloadRecord]s, and [all] each snapshot once, however many records share
/// it.
///
/// **Order.** Lists have the newest first by `createdAtMs`, and records made at
/// the same time by task id.
///
/// **No synchronous view.** v2's `getDownloadMetadata` was already async, so
/// the store keeps no view of the rows in memory (only the parsed snapshots
/// above).
///
/// A record whose snapshot is missing (only a damaged file has one) is not
/// returned. A snapshot whose JSON text is damaged reads with no episodes, or
/// no sync data, and an episode that does not parse, because a field has a
/// value of the wrong type or the entry is not an object, is left out of the
/// ones that do. None of it fails the whole list.
///
/// Lists the store returns cannot be modified.
class DownloadRecordStore {
  /// A store over [db]'s download tables. A large title's snapshot key is made
  /// by [runInWorker], `Isolate.run` unless a test passes another.
  DownloadRecordStore(AppDatabase db, {this._runInWorker = Isolate.run})
    : _db = db;

  final AppDatabase _db;
  final RunInWorker _runInWorker;

  /// Every write runs through this queue, one at a time.
  final SerialQueue _queue = SerialQueue();

  final MovedAddresses _moved = MovedAddresses();

  /// The parsed snapshots by title URL and hash.
  final Map<(String, String), DownloadTitle> _titles = {};

  // --- Writes ---

  /// Saves [r], replacing the whole row of its task id, and adds the snapshot
  /// of its title unless a row with the same URL and hash is there, in one
  /// transaction: all of it is written or none is. A record marked as being
  /// removed is back with it.
  Future<void> save(DownloadRecord r) => _save(r);

  /// Saves [r], which says how a download stands, in place of the record of its
  /// id from before schema 4, which doesn't. When that one is being removed, is
  /// gone or says it by now, nothing is written.
  Future<void> saveState(DownloadRecord r) =>
      _save(r, onlyIf: (t) => t.removing.equals(false) & t.phase.isNull());

  Future<void> _save(
    DownloadRecord r, {
    Expression<bool> Function($DownloadRecordsTable t)? onlyIf,
  }) {
    // Asked at the call: a [readdress] called after it finds what it writes.
    final title = r.title.withAddons(
      addonUrl: _moved.now(r.title.addonUrl),
      streamAddonUrl: _moved.now(r.title.streamAddonUrl),
    );
    return _queue.run(() async {
      // The title's JSON and hash are made before the transaction opens, so
      // that the database is not held while they are, and for a large title
      // not on this isolate at all.
      final key = await _snapshotKey(title, _runInWorker);
      final snapshot = downloadSnapshotRow(
        title,
        key,
        addedAtMs: r.createdAtMs,
      );
      final row = downloadRecordRow(r, key.itemHash);
      await _db.transaction(() async {
        if (onlyIf != null) {
          final records = _db.downloadRecords;
          final still = _db.selectOnly(records)
            ..addColumns([records.taskId])
            ..where(records.taskId.equals(r.taskId) & onlyIf(records));
          if ((await still.get()).isEmpty) return;
        }
        final previous = await _snapshotsOf([r.taskId]);
        // A snapshot already there is the same item, and is left as it is.
        await _db
            .into(_db.downloadTitles)
            .insert(snapshot, mode: InsertMode.insertOrIgnore);
        await _db
            .into(_db.downloadRecords)
            .insert(row, mode: InsertMode.insertOrReplace);
        for (final (titleUrl, itemHash) in previous) {
          if (titleUrl != r.title.url || itemHash != key.itemHash) {
            await _dropSnapshotIfUnused(titleUrl, itemHash);
          }
        }
      });
    });
  }

  /// Says how far the download of [taskId] has come, and in [problem] why it
  /// failed or waits, when that is known. A problem it had before is gone, and
  /// so is the time it was done.
  ///
  /// Throws an [ArgumentError] for [DownloadPhase.done], which is [finish]'s,
  /// and for a [problem] of a [phase] that has none.
  Future<void> setState(
    String taskId,
    DownloadPhase phase, {
    DownloadProblem? problem,
  }) async {
    if (phase == DownloadPhase.done) {
      throw ArgumentError.value(phase.name, 'phase', 'Use finish');
    }
    checkProblem(phase, problem);
    await _change(
      taskId,
      DownloadRecordsCompanion(
        phase: Value(phase.name),
        problem: Value(problem?.name),
        finishedAtMs: const Value(null),
      ),
    );
  }

  /// Says that the download of [taskId] was done at [atMs] and is saved as
  /// [file], which has [bytes]. Its problem goes, and its link too: nothing is
  /// left to go on with, and a link can hold a login. Only [left] stays, what
  /// the subtitles need that are still missing.
  Future<void> finish(
    String taskId, {
    required DownloadFile file,
    required int atMs,
    required int bytes,
    DownloadLink? left,
  }) => _change(
    taskId,
    _finished(
      file: file,
      atMs: atMs,
      bytes: bytes,
    ).copyWith(linkJson: Value(left)),
  );

  /// Finishes the downloads of [arrivals], as [finish] does, in one
  /// transaction, and takes the file from those they were written over: these
  /// stay finished, without one. A download that no longer waits for v2's
  /// downloader ([waitingForV2]) stays as it is: meanwhile the person may have
  /// removed it, or something else have gone on with it.
  Future<void> finishArrived(List<V2Arrival> arrivals) => _changeEach([
    for (final (:taskId, :file, :bytes, :writtenAtMs, :writtenOver, path: _)
        in arrivals) ...[
      (
        taskId,
        _finished(file: file, atMs: writtenAtMs, bytes: bytes),
        _waitsForV2,
      ),
      for (final other in writtenOver)
        (
          other,
          const DownloadRecordsCompanion(
            fileRoot: Value(null),
            filePath: Value(null),
          ),
          // Not one that was fetched anew meanwhile.
          (t) =>
              _isFinished(t) & t.finishedAtMs.isSmallerThanValue(writtenAtMs),
        ),
    ],
  ]);

  /// Goes on with the download of [taskId] in place of v2's downloader: from now
  /// on [link] is what it needs, or null when it needs another one, [file] is
  /// where it goes to, and [totalBytes] and [receivedBytes] are how far it is.
  /// With [isPaused] it waits for the person.
  ///
  /// Answers whether that was done: not when it no longer waits for v2's
  /// downloader ([waitingForV2]). Meanwhile its film may have come, or the
  /// person may have removed it.
  Future<bool> takeOver(
    String taskId, {
    required DownloadLink? link,
    required DownloadFile? file,
    required int? totalBytes,
    required int? receivedBytes,
    bool isPaused = false,
  }) => _queue.run(() async {
    final changed =
        await (_db.update(
          _db.downloadRecords,
        )..where((t) => t.taskId.equals(taskId) & _waitsForV2(t))).write(
          DownloadRecordsCompanion(
            linkJson: Value(link),
            fileRoot: Value(file?.root?.name),
            filePath: Value(file?.path),
            totalBytes: Value(totalBytes),
            receivedBytes: Value(receivedBytes),
            phase: isPaused
                ? Value(DownloadPhase.paused.name)
                : const Value.absent(),
            problem: isPaused ? const Value(null) : const Value.absent(),
          ),
        );
    return changed > 0;
  });

  /// Keeps how large the file of [taskId] is and how much of it is there, null
  /// for what isn't known. Not for each step of a running download: after every
  /// write that changes something, [watchList] reads its list again.
  Future<void> setSize(
    String taskId, {
    required int? totalBytes,
    required int? receivedBytes,
  }) => _change(
    taskId,
    DownloadRecordsCompanion(
      totalBytes: Value(totalBytes),
      receivedBytes: Value(receivedBytes),
    ),
  );

  /// Keeps how large the files of finished downloads are, by task id, in one
  /// transaction. One that isn't finished any more, or is being removed, stays
  /// as it is.
  Future<void> setSizes(Map<String, int> bytes) => _changeEach([
    for (final MapEntry(key: taskId, value: size) in bytes.entries)
      (
        taskId,
        DownloadRecordsCompanion(
          totalBytes: Value(size),
          receivedBytes: Value(size),
        ),
        _isFinished,
      ),
  ]);

  /// Keeps [link] as what going on with the download of [taskId] needs, or
  /// nothing for null.
  Future<void> setLink(String taskId, DownloadLink? link) =>
      _change(taskId, DownloadRecordsCompanion(linkJson: Value(link)));

  /// Lists [file] among those that go with the download of [taskId], once
  /// however often it is said, and has [link] change what going on needs, in one
  /// transaction. The answer is whether that download is still there: not when
  /// it is being removed.
  Future<bool> addSideFile(
    String taskId,
    DownloadSideFile file, {
    required DownloadLink? Function(DownloadLink? link) link,
  }) => _queue.run(
    () => _db.transaction(() async {
      final records = _db.downloadRecords;
      Expression<bool> isIt($DownloadRecordsTable t) =>
          t.taskId.equals(taskId) & t.removing.equals(false);
      final row =
          await (_db.selectOnly(records)
                ..addColumns([records.sideFilesJson, records.linkJson])
                ..where(isIt(records)))
              .getSingleOrNull();
      if (row == null) return false;
      final files = sideFilesOf(row.read(records.sideFilesJson));
      final before = row.readWithConverter(records.linkJson);
      await (_db.update(records)..where(isIt)).write(
        DownloadRecordsCompanion(
          sideFilesJson: Value(
            sideFilesJson([
              ...files.where((other) => other.file != file.file),
              file,
            ]),
          ),
          linkJson: Value(link(before)),
        ),
      );
      return true;
    }),
  );

  /// Marks the records of [taskIds] as being removed, in one transaction: from
  /// then on they are in [removing] and nowhere else.
  Future<void> markRemoving(Iterable<String> taskIds) => _mark(taskIds, true);

  /// Takes the mark of [markRemoving] off the records of [taskIds], whose files
  /// couldn't go, in one transaction: they are as they were before.
  Future<void> unmark(Iterable<String> taskIds) => _mark(taskIds, false);

  /// Removes the record of [taskId], if there is one, and its snapshot if no
  /// other record points at it, in one transaction.
  Future<void> remove(String taskId) => removeAll([taskId]);

  /// Removes the records of [taskIds], marked or not, and every snapshot that no
  /// other record points at, in one transaction. It touches no file. With
  /// [onlyMarked] one that was saved anew since [markRemoving] stays.
  ///
  /// [filesStay] says that the films of the finished ones are left on the disk.
  /// A download that isn't finished and has the place of such a film loses it,
  /// one that is being removed too: with its record it would take a film along
  /// that isn't its own, and nothing would say so any more.
  Future<void> removeAll(
    Iterable<String> taskIds, {
    bool onlyMarked = false,
    bool filesStay = false,
  }) {
    final slices = taskIds.toSet().slices(kStorePageSize).toList();
    return _queue.run(
      () => _db.transaction(() async {
        final snapshots = <(String, String)>{};
        if (filesStay) {
          for (final ids in slices) {
            await _takePlacesOf(ids);
          }
        }
        for (final ids in slices) {
          snapshots.addAll(await _snapshotsOf(ids));
          await (_db.delete(_db.downloadRecords)..where((t) {
                final isOne = t.taskId.isIn(ids);
                return onlyMarked ? isOne & t.removing.equals(true) : isOne;
              }))
              .go();
        }
        for (final (titleUrl, itemHash) in snapshots) {
          await _dropSnapshotIfUnused(titleUrl, itemHash);
        }
      }),
    );
  }

  /// Removes every record and every snapshot. It touches no file.
  Future<void> clear() {
    return _queue.run(() async {
      await _db.transaction(() async {
        await _db.delete(_db.downloadRecords).go();
        await _db.delete(_db.downloadTitles).go();
      });
      _titles.clear();
    });
  }

  // --- The addresses of a title's Stremio add-ons ---

  /// Puts [to] in the place of the add-on's address [from] in the title of every
  /// download that has it, one that is being removed too, in one transaction.
  /// With null the address is forgotten: the title keeps its type and id, by
  /// which another add-on opens it. Which add-on listed the title and which one
  /// its links are from are looked at each by itself.
  ///
  /// Nothing else of a download changes. One that runs or is paused goes on with
  /// the link in its own record.
  ///
  /// [from] is found in whatever form it was stored
  /// ([ExtensionIds.normalizeStremioAddress]), and [to] is written normalised. A
  /// blank [from] is no address, and a second call finds nothing.
  ///
  /// From the call on, every save of a title that still holds [from] writes what
  /// stands in its place. When the write fails, all of it is as it was, that too.
  ///
  /// An address can hold a person's key. Neither the answer nor an error shows
  /// one.
  Future<ReaddressedDownloads> readdress(String from, String? to) async {
    final old = ExtensionIds.normalizeStremioAddress(from);
    final next = to == null ? null : ExtensionIds.normalizeStremioAddress(to);
    if (old.isEmpty || old == next) return ReaddressedDownloads.none;
    final undo = _moved.move(old, next);
    try {
      return await _queue.run(() async {
        final found = await _snapshotsAt(old);
        final taskIds = await _recordsOf([for (final (key, _) in found) key]);
        await _makeMoves(
          await _movesOf([
            for (final (key, which) in found)
              (key: key, which: which, taskIds: taskIds[key] ?? const []),
          ], next),
        );
        return ReaddressedDownloads._({
          for (final (key, which) in found)
            for (final taskId in taskIds[key] ?? const <String>[])
              taskId: which,
        }, next);
      });
    } on Object {
      undo();
      rethrow;
    }
  }

  /// The add-on at [address] is there again: a save writes its address as it is,
  /// and the downloads of [rows] get it back in the columns they had it in, in
  /// one transaction.
  ///
  /// Only a column that is as [readdress] left it does: not one that has another
  /// add-on's by now. Who added the add-on anew, by its address, has no rows to
  /// give back and passes [ReaddressedDownloads.none].
  Future<void> restore(ReaddressedDownloads rows, String address) async {
    final back = ExtensionIds.normalizeStremioAddress(address);
    if (back.isEmpty) return;
    _moved.isBack(back);
    if (rows._columns.isEmpty) return;
    await _queue.run(() async {
      // The downloads that go on to one snapshot together.
      final groups = <((String, String), _Columns), List<String>>{};
      for (final taskIds in rows._columns.keys.slices(kStorePageSize)) {
        final marks = List.filled(taskIds.length, '?').join(', ');
        final now = _db.customSelect(
          'SELECT r.task_id, r.title_url, r.item_hash, '
          't.addon_url, t.stream_addon_url '
          'FROM download_records r INNER JOIN download_titles t '
          'ON t.title_url = r.title_url AND t.item_hash = r.item_hash '
          'WHERE r.task_id IN ($marks)',
          variables: [for (final id in taskIds) Variable.withString(id)],
        );
        for (final QueryRow(:data) in await now.get()) {
          final taskId = data['task_id']! as String;
          final had = rows._columns[taskId]!;
          final which = (
            addon: had.addon && data['addon_url'] == rows._left,
            streamAddon:
                had.streamAddon && data['stream_addon_url'] == rows._left,
          );
          if (!which.addon && !which.streamAddon) continue;
          final key = (
            data['title_url']! as String,
            data['item_hash']! as String,
          );
          (groups[(key, which)] ??= []).add(taskId);
        }
      }
      await _makeMoves(
        await _movesOf([
          for (final MapEntry(key: (key, which), value: taskIds)
              in groups.entries)
            (key: key, which: which, taskIds: taskIds),
        ], back),
      );
    });
  }

  // --- Reads ---

  /// Whether there is no download at all, one that is being removed counted
  /// too. It takes the same time however many there are.
  Future<bool> isEmpty() async {
    final any = _db.customSelect('SELECT 1 FROM download_records LIMIT 1');
    return (await any.get()).isEmpty;
  }

  /// Whether a title called [title] has a record from before schema 4, which
  /// says nothing of its state: not even its id is sure to be there, by which
  /// [rowsOf] would find it.
  Future<bool> hasOldOf(String title) async {
    final any = _db.customSelect(
      'SELECT 1 FROM download_records r JOIN download_titles t '
      'ON t.title_url = r.title_url AND t.item_hash = r.item_hash '
      'WHERE r.phase IS NULL AND r.removing = 0 AND t.title = ? LIMIT 1',
      variables: [Variable.withString(title)],
    );
    return (await any.get()).isNotEmpty;
  }

  /// The record of [taskId], with the snapshot it was saved from, or null when
  /// there is none, or it is being removed.
  Future<DownloadRecord?> record(String taskId) =>
      _recordQuery(taskId).getSingleOrNull();

  /// [record] as it changes: the current answer on listen, then only when the
  /// record changes, including when it is saved from another snapshot, or is
  /// removed. A snapshot is never rewritten, so writes to other records, and a
  /// save that writes this record as it already is, cause no event.
  Stream<DownloadRecord?> watchRecord(String taskId) =>
      _recordQuery(taskId).watchSingleOrNull().distinct();

  /// Every record, newest first, each with its own snapshot. See the class doc
  /// for the order. The records and their snapshots are read in one
  /// transaction.
  Future<List<DownloadRecord>> all() {
    return _db.transaction(() async {
      final records =
          await (_db.select(_db.downloadRecords)
                ..where((t) => t.removing.equals(false))
                ..orderBy([
                  (t) => OrderingTerm.desc(t.createdAtMs),
                  (t) => OrderingTerm.asc(t.taskId),
                ]))
              .get();
      if (records.isEmpty) return const <DownloadRecord>[];

      // The snapshots some record points at.
      final titles = _db.downloadTitles;
      final users = _db.selectOnly(_db.downloadRecords)
        ..addColumns([_db.downloadRecords.taskId])
        ..where(
          _db.downloadRecords.titleUrl.equalsExp(titles.titleUrl) &
              _db.downloadRecords.itemHash.equalsExp(titles.itemHash),
        );
      final rows = await (_db.select(
        titles,
      )..where((t) => existsQuery(users))).get();
      // A snapshot is parsed once, however many records share it.
      final snapshots = {
        for (final row in rows) (row.titleUrl, row.itemHash): _titleOf(row),
      };
      return List<DownloadRecord>.unmodifiable([
        for (final row in records)
          if (snapshots[(row.titleUrl, row.itemHash)] case final title?)
            _recordOf(row, title),
      ]);
    });
  }

  /// The downloads as a list shows them, as they change: the current list on
  /// listen, then one new list after a write that changed something in it.
  /// Writes that come while it reads or is paused give one list together.
  ///
  /// A row that is as it was is the same object in the next list. Rows are read
  /// [kStorePageSize] at a time, so a long list is no long task on the caller's
  /// isolate. A read that fails is an error of the stream, which then goes on:
  /// the next write is another try.
  Stream<List<DownloadRow>> watchList() => Stream.multi((out) {
    // The list the listener has, null when it has none.
    List<DownloadRow>? given;
    // How many records there are is never looked at: the watched query says when
    // to read, and costs next to nothing itself.
    final writes = _db.selectOnly(_db.downloadRecords)
      ..addColumns([countAll()]);
    late final StreamSubscription<Object?> subscription;
    subscription = writes.watch().listen(
      (_) async {
        // While it is paused, drift runs the query for none of the writes, and
        // afterwards once for all of them.
        subscription.pause();
        try {
          final rows = await _readRows(known: given ?? const []);
          if (!identical(rows, given)) out.add(given = rows);
        } on Object catch (error, stackTrace) {
          given = null;
          out.addError(error, stackTrace);
        } finally {
          subscription.resume();
        }
      },
      onError: (Object error, StackTrace stackTrace) {
        given = null;
        out.addError(error, stackTrace);
      },
      onDone: out.close,
    );
    out
      ..onPause = subscription.pause
      ..onResume = subscription.resume
      ..onCancel = subscription.cancel;
  });

  /// The downloads of the title whose id is [titleKey] (`downloadKeyOf`), as a
  /// list shows them. `downloadRowFor` finds the one of an entry among them.
  Future<List<DownloadRow>> rowsOf(String titleKey) =>
      _readRows(titleKey: titleKey);

  /// The downloads that have [file] too, apart from those of [except], and those
  /// whose file differs from it in the case of its letters alone. Whether such
  /// two are one file is for the disk to say, not for the system: a memory card
  /// on Linux doesn't tell them apart, the disk beside it does.
  Future<List<DownloadNamesake>> othersWith(
    DownloadFile file, {
    Iterable<String> except = const [],
  }) async {
    final records = _db.downloadRecords;
    final root = file.root?.name;
    final query = _db.selectOnly(records)
      ..addColumns([records.taskId, records.phase, records.filePath])
      ..where(
        records.removing.equals(false) &
            (root == null
                ? records.fileRoot.isNull()
                : records.fileRoot.equals(root)) &
            records.filePath.like(_patternOf(file.path), escapeChar: r'\'),
      )
      ..orderBy([OrderingTerm.asc(records.taskId)]);
    final left = except.toSet();
    final folded = file.path.toLowerCase();
    return List.unmodifiable([
      for (final row in await query.get())
        if ((row.read(records.taskId), row.read(records.filePath))
            case (final taskId?, final path?)
            when !left.contains(taskId) && path.toLowerCase() == folded)
          (
            taskId: taskId,
            phase: _phases[row.read(records.phase)],
            file: DownloadFile(path, root: file.root),
          ),
    ]);
  }

  /// The downloads that v2 had begun and nobody has gone on with since: they
  /// aren't done and aren't being removed, and their link is still the task of
  /// v2's downloader, which may finish them by itself (`v2ArrivalsAmong`).
  Future<List<V2Waiting>> waitingForV2() async {
    final records = _db.downloadRecords;
    final query = _db.selectOnly(records)
      ..addColumns([records.taskId, records.phase, records.linkJson])
      ..where(_waitsForV2(records))
      ..orderBy([OrderingTerm.asc(records.taskId)]);
    return List.unmodifiable([
      for (final row in await query.get())
        if (row.readWithConverter(records.linkJson) case final link?
            when link.holdsV2Task)
          (
            taskId: row.read(records.taskId)!,
            link: link,
            hasFailed: row.read(records.phase) == DownloadPhase.failed.name,
          ),
    ]);
  }

  /// Whether any download is to go on: one that is queued, starts, runs or
  /// waits. It asks the index of the unfinished ones, so it takes the same time
  /// however many are done.
  Future<bool> isAnyToGoOn() async {
    final any = _db.customSelect(
      // The index holds the rows for which its own condition stands there.
      "SELECT 1 FROM download_records WHERE phase <> 'done' "
      "AND phase IN ('queued', 'starting', 'running', 'waiting') "
      'AND removing = 0 LIMIT 1',
    );
    return (await any.get()).isNotEmpty;
  }

  /// The links of the downloads that are to go on, by task id: those that are
  /// queued, start, run or wait. Null for one that has none at all.
  Future<Map<String, DownloadLink?>> linksToGoOn() async {
    final records = _db.downloadRecords;
    final query = _db.selectOnly(records)
      ..addColumns([records.taskId, records.linkJson])
      ..where(
        records.removing.equals(false) &
            records.phase.isIn([
              DownloadPhase.queued.name,
              DownloadPhase.starting.name,
              DownloadPhase.running.name,
              DownloadPhase.waiting.name,
            ]),
      )
      ..orderBy([OrderingTerm.asc(records.taskId)]);
    return Map.unmodifiable({
      for (final row in await query.get())
        row.read(records.taskId)!: row.readWithConverter(records.linkJson),
    });
  }

  /// The task ids of the finished downloads that still have a link: with the film
  /// there, only the subtitles that are still missing need one ([finish]).
  Future<List<String>> finishedWithLink() async {
    final records = _db.downloadRecords;
    final query = _db.selectOnly(records)
      ..addColumns([records.taskId])
      ..where(_isFinished(records) & records.linkJson.isNotNull())
      ..orderBy([OrderingTerm.asc(records.taskId)]);
    return [for (final row in await query.get()) row.read(records.taskId)!];
  }

  /// The downloads that are being removed: marked, and not gone yet, as after a
  /// kill half-way.
  Future<List<DownloadRemoval>> removing() async {
    final records = _db.downloadRecords;
    final query = _db.selectOnly(records)
      ..addColumns([
        records.taskId,
        records.phase,
        records.createdAtMs,
        records.finishedAtMs,
        records.fileRoot,
        records.filePath,
        records.sideFilesJson,
        records.linkJson,
      ])
      ..where(records.removing.equals(true))
      ..orderBy([OrderingTerm.asc(records.taskId)]);
    return List.unmodifiable([
      for (final row in await query.get())
        (
          taskId: row.read(records.taskId)!,
          phase: _phases[row.read(records.phase)],
          createdAtMs: row.read(records.createdAtMs)!,
          finishedAtMs: row.read(records.finishedAtMs),
          file: fileOf(row.read(records.filePath), row.read(records.fileRoot)),
          sideFiles: sideFilesOf(row.read(records.sideFilesJson)),
          link: row.readWithConverter(records.linkJson),
          holdsV2Task:
              row.readWithConverter(records.linkJson)?.holdsV2Task ?? false,
          foreignUntilMs: row
              .readWithConverter(records.linkJson)
              ?.foreignUntilMs,
          foreignBytes: row.readWithConverter(records.linkJson)?.foreignBytes,
        ),
    ]);
  }

  // --- Internals ---

  Future<void> _change(String taskId, DownloadRecordsCompanion change) =>
      _queue.run(
        () => (_db.update(
          _db.downloadRecords,
        )..where((t) => t.taskId.equals(taskId))).write(change),
      );

  /// Makes each of [changes] to the record of its task id, if that is still as
  /// the condition says: in one transaction, and so with one new list for who
  /// watches.
  Future<void> _changeEach(List<_Change> changes) => _queue.run(
    () => _db.batch((batch) {
      for (final (taskId, change, condition) in changes) {
        batch.update(
          _db.downloadRecords,
          change,
          where: (t) => t.taskId.equals(taskId) & condition(t),
        );
      }
    }),
  );

  static Expression<bool> _isFinished($DownloadRecordsTable t) =>
      t.removing.equals(false) & t.phase.equals(DownloadPhase.done.name);

  /// Whether a record waits for v2's downloader ([waitingForV2]). The import
  /// writes nothing before the `v2` in its link, and to look for that text finds
  /// it without reading other links as JSON, which one that is damaged would
  /// end.
  static Expression<bool> _waitsForV2($DownloadRecordsTable t) =>
      t.removing.equals(false) &
      t.phase.equals(DownloadPhase.done.name).not() &
      t.linkJson.like('{"v2":%');

  static DownloadRecordsCompanion _finished({
    required DownloadFile file,
    required int atMs,
    required int bytes,
  }) => DownloadRecordsCompanion(
    phase: Value(DownloadPhase.done.name),
    problem: const Value(null),
    fileRoot: Value(file.root?.name),
    filePath: Value(file.path),
    totalBytes: Value(bytes),
    receivedBytes: Value(bytes),
    finishedAtMs: Value(atMs),
    linkJson: const Value(null),
  );

  Future<void> _mark(Iterable<String> taskIds, bool removing) {
    final slices = taskIds.toSet().slices(kStorePageSize).toList();
    return _queue.run(
      () => _db.transaction(() async {
        for (final ids in slices) {
          await (_db.update(_db.downloadRecords)
                ..where((t) => t.taskId.isIn(ids)))
              .write(DownloadRecordsCompanion(removing: Value(removing)));
        }
      }),
    );
  }

  /// Takes the file from every download that isn't finished and has the place of
  /// a finished one among [taskIds], in whatever case it is written.
  Future<void> _takePlacesOf(List<String> taskIds) async {
    final records = _db.downloadRecords;
    Future<List<(String, String?, String)>> placesOf(
      Expression<bool> which,
    ) async {
      final query = _db.selectOnly(records)
        ..addColumns([records.taskId, records.fileRoot, records.filePath])
        ..where(records.filePath.isNotNull() & which);
      return [
        for (final row in await query.get())
          (
            row.read(records.taskId)!,
            row.read(records.fileRoot),
            row.read(records.filePath)!.toLowerCase(),
          ),
      ];
    }

    // One without a phase counts as finished: v2 listed nothing else.
    final isUnfinished =
        records.phase.isNotNull() &
        records.phase.equals(DownloadPhase.done.name).not();
    final left = {
      for (final (_, root, path) in await placesOf(
        records.taskId.isIn(taskIds) & isUnfinished.not(),
      ))
        (root, path),
    };
    if (left.isEmpty) return;
    final losing = [
      for (final (taskId, root, path) in await placesOf(isUnfinished))
        if (left.contains((root, path))) taskId,
    ];
    for (final ids in losing.slices(kStorePageSize)) {
      await (_db.update(records)..where((t) => t.taskId.isIn(ids))).write(
        const DownloadRecordsCompanion(
          fileRoot: Value(null),
          filePath: Value(null),
        ),
      );
    }
  }

  /// The rows of every title, or of [titleKey], newest first. One that is as it
  /// was in [known] is the same object, and when all are, so is the list.
  ///
  /// They are read in the order of their task ids, each query going on after the
  /// last one's: a write in between moves no row to where it is read twice or
  /// not at all.
  Future<List<DownloadRow>> _readRows({
    String? titleKey,
    List<DownloadRow> known = const [],
  }) async {
    final before = {for (final row in known) row.taskId: row};
    final rows = <DownloadRow>[];
    var isChanged = false;
    List<DownloadRow> read;
    do {
      read = await _rowsAfter(rows.lastOrNull?.taskId, titleKey: titleKey);
      for (final row in read) {
        final old = before[row.taskId];
        final isSame = row == old;
        if (!isSame) isChanged = true;
        rows.add(isSame ? old! : row);
      }
    } while (read.length == kStorePageSize);
    if (!isChanged && rows.length == known.length) return known;
    rows.sort((a, b) {
      final byTime = b.createdAtMs.compareTo(a.createdAtMs);
      return byTime != 0 ? byTime : a.taskId.compareTo(b.taskId);
    });
    return List.unmodifiable(rows);
  }

  /// The next [kStorePageSize] rows of [_readRows] after the task id [after].
  Future<List<DownloadRow>> _rowsAfter(
    String? after, {
    required String? titleKey,
  }) async {
    final query = _db.customSelect(
      [
        _selectRows,
        if (titleKey != null) 'AND r.title_key = ?',
        if (after != null) 'AND r.task_id > ?',
        'ORDER BY r.task_id LIMIT $kStorePageSize',
      ].join('\n'),
      variables: [
        if (titleKey != null) Variable.withString(titleKey),
        if (after != null) Variable.withString(after),
      ],
    );
    return [for (final row in await query.get()) _rowOf(row.data)];
  }

  /// The snapshots that the records of [taskIds] point at, each once.
  Future<List<(String, String)>> _snapshotsOf(List<String> taskIds) {
    final records = _db.downloadRecords;
    final query = _db.selectOnly(records, distinct: true)
      ..addColumns([records.titleUrl, records.itemHash])
      ..where(records.taskId.isIn(taskIds));
    return query
        .map(
          (row) => (row.read(records.titleUrl)!, row.read(records.itemHash)!),
        )
        .get();
  }

  /// The snapshots that have the add-on's address [address], which is
  /// normalised, and in which of their two columns.
  ///
  /// It is plain SQL that reads four short columns, [kStorePageSize] rows at a
  /// time: the text of the episodes stays unread.
  Future<List<((String, String), _Columns)>> _snapshotsAt(
    String address,
  ) async {
    final isIt = isStremioAddress(address);
    final found = <((String, String), _Columns)>[];
    (String, String)? after;
    for (;;) {
      final page = await _db
          .customSelect(
            [
              'SELECT title_url, item_hash, addon_url, stream_addon_url',
              'FROM download_titles',
              if (after != null) 'WHERE (title_url, item_hash) > (?, ?)',
              'ORDER BY title_url, item_hash LIMIT $kStorePageSize',
            ].join('\n'),
            variables: [
              if (after case (final titleUrl, final itemHash)) ...[
                Variable.withString(titleUrl),
                Variable.withString(itemHash),
              ],
            ],
          )
          .get();
      for (final QueryRow(:data) in page) {
        after = (data['title_url']! as String, data['item_hash']! as String);
        final which = (
          addon: isIt(data['addon_url'] as String?),
          streamAddon: isIt(data['stream_addon_url'] as String?),
        );
        if (which.addon || which.streamAddon) found.add((after, which));
      }
      if (page.length < kStorePageSize) return found;
    }
  }

  /// The task ids of the records that point at each of the snapshots [keys], those
  /// that are being removed too, in order. A snapshot that none points at isn't
  /// in it.
  Future<Map<(String, String), List<String>>> _recordsOf(
    List<(String, String)> keys,
  ) async {
    final found = <(String, String), List<String>>{};
    for (final some in keys.slices(kStorePageSize)) {
      final (where, variables) = _amongKeys(some);
      final rows = _db.customSelect(
        'SELECT title_url, item_hash, task_id FROM download_records '
        'WHERE $where ORDER BY task_id',
        variables: variables,
      );
      for (final QueryRow(:data) in await rows.get()) {
        final key = (
          data['title_url']! as String,
          data['item_hash']! as String,
        );
        (found[key] ??= []).add(data['task_id']! as String);
      }
    }
    return found;
  }

  /// The condition that a row's snapshot is one of [keys], and what it asks with.
  static (String, List<Variable<String>>) _amongKeys(
    List<(String, String)> keys,
  ) => (
    '(title_url, item_hash) IN '
        '(VALUES ${List.filled(keys.length, '(?, ?)').join(', ')})',
    [
      for (final (titleUrl, itemHash) in keys) ...[
        Variable.withString(titleUrl),
        Variable.withString(itemHash),
      ],
    ],
  );

  /// What takes the records of each of [groups] from their snapshot to the one of
  /// the same title with [address] in the columns that its `which` names. It is
  /// worked out before the transaction, as a save's is, and keeps the time of
  /// the snapshot it is made from.
  Future<List<_Move>> _movesOf(
    List<({(String, String) key, _Columns which, List<String> taskIds})> groups,
    String? address,
  ) async {
    final moves = <_Move>[];
    // The episodes that were hashed here since the main isolate last had a moment
    // for anything else: no more in one go than one title may have.
    var episodes = 0;
    for (final some in groups.slices(_readChunk)) {
      final (where, variables) = _amongKeys([
        for (final group in some) group.key,
      ]);
      final titles = _db.customSelect(
        'SELECT * FROM download_titles WHERE $where',
        variables: variables,
      );
      final rows = {
        for (final row
            in await titles.asyncMap(_db.downloadTitles.mapFromRow).get())
          (row.titleUrl, row.itemHash): row,
      };
      for (final (:key, :which, :taskIds) in some) {
        final row = rows[key]!;
        final old = _titles[key] ?? _parseTitle(row);
        final title = old.withAddons(
          addonUrl: which.addon ? address : old.addonUrl,
          streamAddonUrl: which.streamAddon ? address : old.streamAddonUrl,
        );
        episodes += title.episodes.length;
        if (episodes >= _workerEpisodes) {
          episodes = 0;
          await Future<void>(() {});
        }
        final next = await _snapshotKey(title, _runInWorker);
        moves.add((
          from: key,
          itemHash: next.itemHash,
          snapshot: downloadSnapshotRow(
            title,
            next,
            addedAtMs: row.updatedAtMs,
          ),
          taskIds: taskIds,
        ));
      }
    }
    return moves;
  }

  /// Makes all of [moves] in one transaction, and deletes each snapshot they are
  /// from that no other record points at.
  Future<void> _makeMoves(List<_Move> moves) async {
    if (moves.isEmpty) return;
    final titles = _db.downloadTitles;
    final records = _db.downloadRecords;
    await _db.transaction(() async {
      for (final some in moves.slices(_moveChunk)) {
        await _db.batch((batch) {
          for (final (:from, :itemHash, :snapshot, :taskIds) in some) {
            // No record points at a snapshot that was left over: it only goes.
            if (taskIds.isNotEmpty) {
              batch.insert(titles, snapshot, mode: InsertMode.insertOrIgnore);
            }
            for (final ids in taskIds.slices(kStorePageSize)) {
              batch.update(
                records,
                DownloadRecordsCompanion(itemHash: Value(itemHash)),
                where: (t) => t.taskId.isIn(ids),
              );
            }
            batch.deleteWhere(titles, (t) => _isUnused(t, from));
          }
        });
      }
    });
    // The titles parsed from the rows go with them. One that is still there is
    // parsed again.
    for (final move in moves) {
      _titles.remove(move.from);
    }
  }

  /// Whether [t] is the snapshot [key], and no record points at it.
  Expression<bool> _isUnused($DownloadTitlesTable t, (String, String) key) {
    final (titleUrl, itemHash) = key;
    final records = _db.downloadRecords;
    final users = _db.selectOnly(records)
      ..addColumns([records.taskId])
      ..where(
        records.titleUrl.equals(titleUrl) & records.itemHash.equals(itemHash),
      );
    return t.titleUrl.equals(titleUrl) &
        t.itemHash.equals(itemHash) &
        notExistsQuery(users);
  }

  /// The record of [taskId] with its snapshot. The join leaves out a record
  /// whose snapshot is missing.
  Selectable<DownloadRecord> _recordQuery(String taskId) {
    final records = _db.downloadRecords;
    final titles = _db.downloadTitles;
    final query = _db.select(records).join([
      innerJoin(
        titles,
        titles.titleUrl.equalsExp(records.titleUrl) &
            titles.itemHash.equalsExp(records.itemHash),
      ),
    ])..where(records.taskId.equals(taskId) & records.removing.equals(false));
    return query.map(
      (row) =>
          _recordOf(row.readTable(records), _titleOf(row.readTable(titles))),
    );
  }

  /// The title a snapshot row holds: parsed the first time, then the same
  /// [DownloadTitle] for as long as the snapshot is there.
  DownloadTitle _titleOf(DownloadTitleRow row) =>
      _titles[(row.titleUrl, row.itemHash)] ??= _parseTitle(row);

  /// Deletes the snapshot of [titleUrl] with [itemHash] unless a record still
  /// points at it.
  Future<void> _dropSnapshotIfUnused(String titleUrl, String itemHash) async {
    final dropped = await (_db.delete(
      _db.downloadTitles,
    )..where((t) => _isUnused(t, (titleUrl, itemHash)))).go();
    // The title parsed from the row goes with it.
    if (dropped > 0) _titles.remove((titleUrl, itemHash));
  }
}

/// In which of its two columns a title has an add-on's address: the add-on that
/// listed it, and the one its links are from.
typedef _Columns = ({bool addon, bool streamAddon});

/// What takes the records of [taskIds] from one snapshot to another: the one
/// they point at now, and the row and the hash of the one they go to.
typedef _Move = ({
  (String, String) from,
  String itemHash,
  DownloadTitlesCompanion snapshot,
  List<String> taskIds,
});

/// A change to the record of a task id, and what has to be true of the record.
typedef _Change = (
  String taskId,
  DownloadRecordsCompanion change,
  Expression<bool> Function($DownloadRecordsTable t) condition,
);

/// The [SnapshotKey] of [title]: made here for a small title, by [run] on a
/// worker isolate for a large one.
///
/// A top-level function, so that the closure it sends captures [header] and
/// [episodes] and nothing else. A closure made inside a method of the store
/// shares its scope with the closures of the transaction, which hold the store
/// and its database, and those cannot be sent.
Future<SnapshotKey> _snapshotKey(DownloadTitle title, RunInWorker run) {
  if (title.episodes.length < _workerEpisodes) {
    return Future.value(title.snapshotKey);
  }
  final header = title.headerJson;
  final episodes = title.episodes;
  return run(() => snapshotKeyOf(header, episodes));
}

DownloadTitle _parseTitle(DownloadTitleRow row) => DownloadTitle(
  url: row.titleUrl,
  title: row.title,
  posterUrl: row.posterUrl,
  bannerUrl: row.bannerUrl,
  logoUrl: row.logoUrl,
  description: row.description,
  contentType: MultimediaItem.parseContentType(row.contentType),
  provider: row.provider,
  year: row.year,
  duration: row.duration,
  syncData: _syncDataOf(row.syncDataJson),
  tmdbId: row.tmdbId,
  imdbId: row.imdbId,
  source: row.source,
  addonUrl: row.addonUrl,
  streamAddonUrl: row.streamAddonUrl,
  addonType: row.addonType,
  episodes: _episodesOf(row.episodesJson),
);

/// The record's own episode comes from its columns; [DownloadRecord] adds the
/// rest from [title].
DownloadRecord _recordOf(DownloadRecordRow row, DownloadTitle title) {
  final state = _stateOf(
    phase: row.phase,
    problem: row.problem,
    finishedAtMs: row.finishedAtMs,
    createdAtMs: row.createdAtMs,
  );
  return DownloadRecord(
    taskId: row.taskId,
    title: title,
    episode: _savedEpisode(
      url: row.episodeUrl,
      name: row.episodeName,
      season: row.season,
      episode: row.episode,
      posterUrl: row.episodePosterUrl,
      dubStatus: row.dubStatus,
      episodeKey: row.episodeKey,
    ),
    createdAtMs: row.createdAtMs,
    key: _keyOf(row.titleKey, row.episodeKey),
    phase: state.phase,
    problem: state.problem,
    file: fileOf(row.filePath, row.fileRoot),
    totalBytes: row.totalBytes,
    receivedBytes: row.receivedBytes,
    finishedAtMs: state.finishedAtMs,
    sideFiles: sideFilesOf(row.sideFilesJson),
    link: row.linkJson,
  );
}

/// The download in [row], one of [_selectRows].
DownloadRow _rowOf(Map<String, Object?> row) {
  final createdAtMs = row['created_at_ms']! as int;
  final state = _stateOf(
    phase: row['phase'] as String?,
    problem: row['problem'] as String?,
    finishedAtMs: row['finished_at_ms'] as int?,
    createdAtMs: createdAtMs,
  );
  return DownloadRow(
    taskId: row['task_id']! as String,
    key: _keyOf(row['title_key'] as String?, row['episode_key'] as String?),
    titleUrl: row['title_url']! as String,
    title: row['title']! as String,
    posterUrl: row['poster_url']! as String,
    contentType: MultimediaItem.parseContentType(
      row['content_type'] as String?,
    ),
    provider: row['provider'] as String?,
    tmdbId: row['tmdb_id'] as int?,
    source: row['source'] as String?,
    addonUrl: row['addon_url'] as String?,
    addonType: row['addon_type'] as String?,
    episode: _savedEpisode(
      url: row['episode_url'] as String?,
      name: row['episode_name'] as String?,
      season: row['season'] as int?,
      episode: row['episode'] as int?,
      posterUrl: row['episode_poster_url'] as String?,
      dubStatus: row['dub_status'] as String?,
      episodeKey: row['episode_key'] as String?,
    ),
    phase: state.phase,
    problem: state.problem,
    file: fileOf(row['file_path'] as String?, row['file_root']),
    totalBytes: row['total_bytes'] as int?,
    receivedBytes: row['received_bytes'] as int?,
    isSizeGuess: row['is_stream'] == 1,
    hasNoLink: row['has_no_link'] == 1,
    createdAtMs: createdAtMs,
    finishedAtMs: state.finishedAtMs,
  );
}

DownloadKey? _keyOf(String? titleKey, String? episodeKey) =>
    titleKey == null ? null : (title: titleKey, episode: episodeKey);

/// The episode a record was saved with, or null when it had none, which a row
/// without an episode's [url] says.
///
/// No column says whether its number was only its place in the list, but the
/// record's [episodeKey] does: `downloadKeyOf` makes the key of such an entry
/// from the entry alone, so it gives the same one here, and another one when the
/// number was the entry's own.
DownloadEpisode? _savedEpisode({
  required String? url,
  required String? name,
  required int? season,
  required int? episode,
  required String? posterUrl,
  required String? dubStatus,
  required String? episodeKey,
}) {
  if (url == null) return null;
  final counted = Episode(
    name: name ?? '',
    url: url,
    season: season ?? 0,
    episode: episode ?? 0,
    numberIsPlace: true,
    dubStatus: _dubStatuses[dubStatus] ?? DubStatus.none,
  );
  return DownloadEpisode(
    name: counted.name,
    url: url,
    season: counted.season,
    episode: counted.episode,
    numberIsPlace:
        counted.episode > 0 &&
        episodeKey != null &&
        episodeKey == downloadKeyOf(_aShow, counted).episode,
    posterUrl: posterUrl,
    dubStatus: counted.dubStatus,
  );
}

/// Any show will do to ask `downloadKeyOf` for an entry's part of the key. An
/// item is a film unless it says otherwise, and a film has none.
final MultimediaItem _aShow = MultimediaItem(
  title: '',
  url: '',
  posterUrl: '',
  contentType: MultimediaContentType.series,
);

/// The state a row holds, kept to what a download can be. A name this build
/// doesn't know is none, and what doesn't go with the phase is left out: only a
/// damaged file holds either.
({DownloadPhase? phase, DownloadProblem? problem, int? finishedAtMs}) _stateOf({
  required String? phase,
  required String? problem,
  required int? finishedAtMs,
  required int createdAtMs,
}) {
  final known = _phases[phase];
  return (
    phase: known,
    problem: phaseHasProblem(known) ? _problems[problem] : null,
    finishedAtMs: known == DownloadPhase.done
        ? finishedAtMs ?? createdAtMs
        : null,
  );
}

/// A pattern of SQLite's `LIKE`, with `\` to escape, that every path matches
/// which is [path] but for the case of its letters. `LIKE` knows the case of
/// ASCII letters only, so any other character stands for whatever is in its
/// place, and what matches is compared once more.
String _patternOf(String path) => String.fromCharCodes([
  for (final char in path.runes)
    if (char > 0x7f)
      _anyChar
    else ...[
      if (char == _anyChar || char == _anyText || char == _escape) _escape,
      char,
    ],
]);

const int _anyChar = 0x5f; // _
const int _anyText = 0x25; // %
const int _escape = 0x5c; // \

/// The snapshot row of [t] under [key], with every column set, null or not.
/// [addedAtMs] stamps the row, which is never rewritten after. The one place a
/// snapshot's columns are mapped: [DownloadRecordStore.save] and the v2
/// importer write through it, so imported records get the snapshots a save
/// would make (1I Ruling 25).
@internal
DownloadTitlesCompanion downloadSnapshotRow(
  DownloadTitle t,
  SnapshotKey key, {
  required int addedAtMs,
}) {
  final syncData = t.syncData;
  return DownloadTitlesCompanion(
    titleUrl: Value(t.url),
    itemHash: Value(key.itemHash),
    title: Value(t.title),
    posterUrl: Value(t.posterUrl),
    bannerUrl: Value(t.bannerUrl),
    logoUrl: Value(t.logoUrl),
    description: Value(t.description),
    contentType: Value(t.contentType.name),
    provider: Value(t.provider),
    tmdbId: Value(t.tmdbId),
    imdbId: Value(t.imdbId),
    year: Value(t.year),
    duration: Value(t.duration),
    syncDataJson: Value(syncData == null ? null : jsonEncode(syncData)),
    source: Value(t.source),
    addonUrl: Value(t.addonUrl),
    streamAddonUrl: Value(t.streamAddonUrl),
    addonType: Value(t.addonType),
    episodesJson: Value(key.episodesJson),
    updatedAtMs: Value(addedAtMs),
  );
}

/// The row of [r], pointing at its title's snapshot by [itemHash], with every
/// column set, null or not, so that it is written whole. The one place a
/// record's columns are mapped: [DownloadRecordStore.save] and the v2 importer
/// write through it, so every row they write has the download's id.
@internal
DownloadRecordsCompanion downloadRecordRow(DownloadRecord r, String itemHash) {
  final episode = r.episode;
  return DownloadRecordsCompanion(
    taskId: Value(r.taskId),
    titleUrl: Value(r.title.url),
    itemHash: Value(itemHash),
    episodeUrl: Value(episode?.url),
    episodeName: Value(episode?.name),
    season: Value(episode?.season),
    episode: Value(episode?.episode),
    episodePosterUrl: Value(episode?.posterUrl),
    dubStatus: Value(episode?.dubStatus.name),
    createdAtMs: Value(r.createdAtMs),
    titleKey: Value(r.key.title),
    episodeKey: Value(r.key.episode),
    phase: Value(r.phase?.name),
    problem: Value(r.problem?.name),
    removing: const Value(false),
    fileRoot: Value(r.file?.root?.name),
    filePath: Value(r.file?.path),
    totalBytes: Value(r.totalBytes),
    receivedBytes: Value(r.receivedBytes),
    finishedAtMs: Value(r.finishedAtMs),
    sideFilesJson: Value(sideFilesJson(r.sideFiles)),
    linkJson: Value(r.link),
  );
}

/// The episodes in [json]: none when the text is not the JSON array the store
/// wrote, and of the entries of an array, those that parse.
List<DownloadEpisode> _episodesOf(String json) {
  final Object? decoded;
  try {
    decoded = jsonDecode(json);
  } on FormatException {
    return const [];
  }
  if (decoded is! List<Object?>) return const [];
  return [for (final entry in decoded) ?_episodeOf(entry)];
}

/// The episode in [entry], or null when it does not parse, however it fails: it
/// is not an object, or a field has a value of the wrong type (a [TypeError],
/// which is an [Error], so the catch has no `on` clause).
DownloadEpisode? _episodeOf(Object? entry) {
  if (entry is! Map<String, Object?>) return null;
  try {
    return DownloadEpisode.fromJson(entry);
  } catch (_) {
    return null;
  }
}

/// The sync data in [json], or null when there is none or the text is not the
/// JSON object the store wrote.
Map<String, String>? _syncDataOf(String? json) {
  if (json == null) return null;
  final Object? decoded;
  try {
    decoded = jsonDecode(json);
  } on FormatException {
    return null;
  }
  if (decoded is! Map<String, Object?>) return null;
  return {
    for (final MapEntry(:key, :value) in decoded.entries)
      if (value is String) key: value,
  };
}
