import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:collection/collection.dart';
import 'package:drift/drift.dart';

import '../db/app_database.dart';
import 'backup_note.dart';
import 'portable_record.dart';

/// The time that changes are stamped by: the device's, put right by the last time
/// that the server told ([told]). The app has one for all its databases.
final class ChangeClock {
  ChangeClock({DateTime Function()? clock}) : _clock = clock ?? DateTime.now;

  final DateTime Function() _clock;
  int _offByMs = 0;

  int nowMs() => _clock().millisecondsSinceEpoch + _offByMs;

  /// Whether a server has told the time ([told]) in this run of the app.
  bool isTold = false;

  /// It is [now] by a server's clock, never by this device's own: a TV may think
  /// that it is 1970, or next year.
  void told(DateTime now) {
    isTold = true;
    _offByMs = now.millisecondsSinceEpoch - _clock().millisecondsSinceEpoch;
  }
}

/// When something was changed, whether it was deleted then, whether another
/// device's change stands here, and whether a backup's does.
typedef ChangeMark = ({
  int seq,
  int atMs,
  bool isDeleted,
  bool isMerged,
  String? seen,
  BackupNote? backup,
});

/// A mark that is to be written, which gets a number of its own.
typedef NewMark = ({
  String key,
  int atMs,
  bool isDeleted,
  bool isMerged,
  String? seen,
  BackupNote? backup,
});

/// The marks of change of one database (`ChangeMarks`). The stores call it for
/// each change that a person makes, in the transaction that makes it, so that no
/// change is without its mark and no mark without its change.
///
/// Every method but [settle] and [forgetOldDeletions] runs inside the caller's
/// transaction.
final class ChangeLog {
  ChangeLog._(this._db, this.clock);

  /// The one log of [db], kept beside it. The first call may give the [clock]
  /// that the app's databases share.
  factory ChangeLog.of(AppDatabase db, {ChangeClock? clock}) =>
      _logs[db] ??= ChangeLog._(db, clock ?? ChangeClock());

  static final Expando<ChangeLog> _logs = Expando('change log');

  /// The kind and the key of the row that says that everything has been read for a
  /// sync once ([wasRead]).
  static const String _readKind = '/read';

  /// The kind of the rows that say when a profile's lock was changed last
  /// ([lockedAtMs]). No kind with a `/` is ever read out as a change.
  static const String _lockKind = '/lock';

  /// The kind of the row that says that this device has met others before, or that
  /// what this file has was told to them ([hasMetOthers]).
  static const String _metKind = '/met';

  /// The kind of the row whose key is the id of the last backup that was taken in
  /// here ([lastRestore]).
  static const String _restoreKind = '/restore';

  /// The kind of the row that is there while a backup is taken in or undone, and
  /// stays when that breaks off ([isBackupBroken]).
  static const String _backupKind = '/backup';
  static const String _isUndo = 'undo';

  /// The kind of the row whose key is the id of the backup that is about to take over
  /// what the last one, whose undo broke off, has left ([handOn]).
  static const String _nextKind = '/next';

  /// The kind of the row that says that no other device has been told of the last
  /// backup yet ([hasUntold]).
  static const String _untoldKind = '/untold';

  /// The kind of the rows, one for each profile, that say that the undo of the last
  /// backup has made it anew ([madeAnew]).
  static const String _anewKind = '/anew';

  /// The kind of the row that is there from the moment that this device is about to
  /// come into the sync of others, and how the kinds of those begin that say what
  /// was here then ([noteJoining]).
  static const String _joinKind = '/join';

  /// The key of the row of [_joinKind] that says which marks have the right time
  /// ([noteTimed]).
  static const String _timed = 'timed';

  /// How the kinds of the rows begin that say what the last backup did to the things
  /// that have no mark otherwise ([noteKept]).
  static const String _keptKind = '/kept ';

  /// The kind of the rows, one for each backup that another device has taken in, that
  /// say since when things lie under what that has written ([noteRestores]).
  static const String _othersKind = '/others';

  /// The kind of the row that says up to which bundle of the sync this file has
  /// everything, in the place of a time. Its key is what this device is called there
  /// ([takenUpTo]).
  static const String _takenKind = '/taken';

  /// How long that is kept: an undo that comes later finds nothing under it here,
  /// but still brings back what the device has that makes it.
  static const Duration keepsUnder = Duration(days: 7);

  /// How long a deletion is told, and how many at most: a device that was away
  /// longer may bring back what was deleted meanwhile. Two whole histories fit in
  /// (`HistoryStore`), so that each device hears of all of one that was cleared.
  static const Duration keepsDeletions = Duration(days: 365);
  static const int mostDeletions = 25000;

  /// What stands in [ChangeMark.seen] of a lock that a backup has set, once it is
  /// in use ([noteLockUsed]) or other devices are told of it ([noteTold]), and of
  /// one that went when the backup was undone, with the time that it had before.
  static const String _byBackup = 'backup';
  static const String _byBackupUsed = 'backup, used';
  static const String _byBackupTold = 'backup, told';
  static const List<String> _backupLocks = [
    _byBackup,
    _byBackupUsed,
    _byBackupTold,
  ];
  static const String _undone = 'undone:';

  /// Marks written in one batch, and asked for in one statement.
  static const int _chunk = 250;

  final AppDatabase _db;
  final ChangeClock clock;

  final StreamController<PortableKind> _changes = StreamController.broadcast();

  /// The kind of each change that a person made here. It may come a moment before
  /// the change is stored, and for one that couldn't be.
  Stream<PortableKind> get changes => _changes.stream;

  /// The latest time in the file, once it is known.
  int? _latest;

  /// A time for a change made now: later than every one in the file, so that a
  /// device whose clock stands still or runs behind doesn't lose its changes to
  /// older ones.
  ///
  /// [now] is this device's time, for a caller that has it: it counts as long as
  /// no server has told a better one.
  Future<int> stamp({DateTime? now}) async {
    final latest = _latest ??= await _latestInFile();
    final nowMs = now == null || clock.isTold
        ? clock.nowMs()
        : now.millisecondsSinceEpoch;
    return _latest = math.max(nowMs, latest + 1);
  }

  Future<int> _latestInFile() async {
    final latest = _db.changeMarks.changedAtMs.max();
    final row = await (_db.selectOnly(
      _db.changeMarks,
    )..addColumns([latest])).getSingle();
    return row.read(latest) ?? 0;
  }

  /// The things at [keys] were changed, or made.
  Future<void> changed(PortableKind kind, Iterable<String> keys) =>
      _mark(kind, keys, isDeleted: false);

  /// The things at [keys] were deleted by a person.
  Future<void> deleted(PortableKind kind, Iterable<String> keys) =>
      _mark(kind, keys, isDeleted: true);

  Future<void> _mark(
    PortableKind kind,
    Iterable<String> keys, {
    required bool isDeleted,
  }) async {
    if (keys.isEmpty) return;
    final at = await stamp();
    await write(kind, [
      for (final key in keys)
        (
          key: key,
          atMs: at,
          isDeleted: isDeleted,
          isMerged: false,
          seen: null,
          backup: null,
        ),
    ]);
    _changes.add(kind);
  }

  /// Things that nobody tells of as they change, found to be others at a look:
  /// each key with what is [seen] there now, or null for one that is gone. Those of
  /// [notes] keep their note: it wasn't a person who changed them.
  Future<void> found(
    PortableKind kind,
    Map<String, String?> seen, {
    Map<String, BackupNote> notes = const {},
  }) async {
    if (seen.isEmpty) return;
    final at = await stamp();
    await write(kind, [
      for (final MapEntry(:key, :value) in seen.entries)
        (
          key: key,
          atMs: at,
          isDeleted: value == null,
          isMerged: false,
          seen: value,
          backup: notes[key],
        ),
    ]);
  }

  /// Every row of [table] is about to be deleted by a person: marks each by what
  /// stands in its [key].
  Future<void> deletesAll(
    PortableKind kind,
    TableInfo<Table, Object?> table,
    GeneratedColumn<String> key,
  ) async {
    final at = await stamp();
    await _db.customInsert(
      'INSERT OR REPLACE INTO change_marks '
      '(kind, "key", changed_at_ms, deleted, merged) '
      'SELECT ?, "${key.name}", ?, 1, 0 FROM "${table.actualTableName}"',
      variables: [Variable.withString(kind.name), Variable.withInt(at)],
      updates: {_db.changeMarks},
    );
    // A device that is in no sync never reads them, and has to forget some too.
    await _forget('backup IS NULL AND $_overTheMost', const []);
    _changes.add(kind);
  }

  /// The things at [keys] went to make room: nobody deleted them, so other
  /// devices keep theirs, and nothing is left to say of them.
  Future<void> dropped(PortableKind kind, Iterable<String> keys) async {
    for (final some in keys.slices(_chunk)) {
      await (_db.delete(
        _db.changeMarks,
      )..where((t) => t.kind.equals(kind.name) & t.key.isIn(some))).go();
    }
  }

  /// Writes [marks] of [kind] as they are, each with a new number.
  Future<void> write(PortableKind kind, Iterable<NewMark> marks) async {
    for (final some in marks.slices(_chunk)) {
      final rows = [
        for (final mark in some)
          ChangeMarksCompanion.insert(
            kind: kind.name,
            key: mark.key,
            changedAtMs: mark.atMs,
            deleted: mark.isDeleted,
            merged: Value(mark.isMerged),
            seen: Value(mark.seen),
            backup: Value(mark.backup?.text),
          ),
      ];
      if (_latest case final latest?) {
        _latest = some.fold<int>(latest, (at, mark) => math.max(at, mark.atMs));
      }
      if (rows case [final row]) {
        await _db
            .into(_db.changeMarks)
            .insert(row, mode: InsertMode.insertOrReplace);
      } else {
        await _db.batch(
          (b) => b.insertAll(
            _db.changeMarks,
            rows,
            mode: InsertMode.insertOrReplace,
          ),
        );
      }
    }
  }

  /// The marks of [keys]. One that has none isn't in it.
  Future<Map<String, ChangeMark>> marksOf(
    PortableKind kind,
    Iterable<String> keys,
  ) async => {
    for (final some in keys.slices(_chunk))
      for (final row in await (_db.select(
        _db.changeMarks,
      )..where((t) => t.kind.equals(kind.name) & t.key.isIn(some))).get())
        row.key: _markOf(row),
  };

  /// All the marks of [kind].
  Future<Map<String, ChangeMark>> all(PortableKind kind) async => {
    for (final row in await (_db.select(
      _db.changeMarks,
    )..where((t) => t.kind.equals(kind.name))).get())
      row.key: _markOf(row),
  };

  static ChangeMark _markOf(ChangeMarkRow row) => (
    seq: row.seq,
    atMs: row.changedAtMs,
    isDeleted: row.deleted,
    isMerged: row.merged,
    seen: row.seen,
    backup: switch (row.backup) {
      final text? => BackupNote.parse(text),
      null => null,
    },
  );

  /// The restore that has made the change which [row] marks, or null for a person.
  static String? restoreOf(ChangeMarkRow row) => switch (row.backup) {
    final text? => BackupNote.restoreIn(text),
    null => null,
  };

  /// Up to [most] marks after the number [seq], in their order: those that
  /// [onlyOwn] was changed here, or those that [onlyDeleted] say so.
  Future<List<ChangeMarkRow>> after(
    int seq, {
    required int most,
    bool onlyOwn = false,
    bool onlyDeleted = false,
  }) =>
      (_db.select(_db.changeMarks)
            ..where(
              (t) =>
                  t.seq.isBiggerThanValue(seq) &
                  t.kind.like('/%').not() &
                  (onlyOwn ? t.merged.not() : const Constant(true)) &
                  (onlyDeleted
                      ? t.deleted & t.changedAtMs.isBiggerThanValue(0)
                      : const Constant(true)),
            )
            ..orderBy([(t) => OrderingTerm.asc(t.seq)])
            ..limit(most))
          .get();

  /// The number of the last mark that was ever written, 0 before there is one:
  /// also of one that is gone.
  Future<int> lastSeq() async {
    final row = await _db
        .customSelect(
          "SELECT seq FROM sqlite_sequence WHERE name = 'change_marks'",
        )
        .getSingleOrNull();
    return row?.read<int>('seq') ?? 0;
  }

  // --- The last backup ---

  /// Whether the last backup, or its undo, broke off. The next one goes on where
  /// it was, so what it did here isn't to be forgotten then ([forgetBackup]).
  Future<bool> isBackupBroken() => _has(_backupKind);

  /// The id of the last backup that was taken in here, or null once it is undone.
  Future<String?> lastRestore() async => (await (_db.select(
    _db.changeMarks,
  )..where((t) => t.kind.equals(_restoreKind))).getSingleOrNull())?.key;

  /// A backup begins to be taken in as [restore], or goes on where it broke off.
  Future<void> noteBackup(String restore) => _db.transaction(() async {
    await _drop(_backupKind);
    if (await lastRestore() != restore) {
      await _drop(_restoreKind);
      await _note(_restoreKind, restore);
      await _note(_untoldKind);
    }
    await _drop(_nextKind);
    await _note(_backupKind);
  });

  /// [next] is about to take over what the last backup has left.
  Future<void> noteNext(String next) => _note(_nextKind, next);

  /// The one that was about to, and hasn't come to more than that.
  Future<String?> next() async => (await (_db.select(
    _db.changeMarks,
  )..where((t) => t.kind.equals(_nextKind))).getSingleOrNull())?.key;

  /// The last one begins to be taken back.
  Future<void> noteUndo() => _note(_backupKind, _isUndo);

  /// Whether that has broken off.
  Future<bool> isUndoBroken() async =>
      await (_db.select(_db.changeMarks)
            ..where((t) => t.kind.equals(_backupKind) & t.key.equals(_isUndo)))
          .getSingleOrNull() !=
      null;

  /// It is through.
  Future<void> noteBackupDone({required bool isUndo}) =>
      _db.transaction(() async {
        await _drop(_backupKind);
        if (!isUndo) return;
        await _drop(_restoreKind);
        await _drop(_untoldKind);
        await _drop(_anewKind);
        await _drop(_nextKind);
        await _dropKept();
      });

  /// [restore] was undone, here or, where it [isMerged], on another device. Each
  /// device is told of it, however late it comes, so this is never forgotten. It is
  /// noted before anything comes back, for the others have to hear it first: what
  /// comes back would lie under what the restore has written there.
  Future<void> noteUndone(String restore, {bool isMerged = false}) async =>
      write(PortableKind.undone, [
        (
          key: restore,
          atMs: await stamp(),
          isDeleted: false,
          isMerged: isMerged,
          seen: null,
          backup: null,
        ),
      ]);

  /// The restores that were undone.
  Future<Set<String>> undone() async => {
    ...(await all(PortableKind.undone)).keys,
  };

  /// Another device has told of what [restores] have written.
  Future<void> noteRestores(Set<String> restores) async {
    for (final restore in restores) {
      await _note(_othersKind, restore, clock.nowMs());
    }
  }

  /// The restores of other devices, or only those that this one has known for
  /// longer than [keepsUnder].
  Future<Set<String>> restoresOfOthers({bool isOld = false}) async => {
    for (final row
        in await (_db.select(_db.changeMarks)..where(
              (t) =>
                  t.kind.equals(_othersKind) &
                  (isOld
                      ? t.changedAtMs.isSmallerThanValue(
                          clock.nowMs() - keepsUnder.inMilliseconds,
                        )
                      : const Constant(true)),
            ))
            .get())
      row.key,
  };

  /// This device is in no sync any more, and nobody tells it of an undo.
  Future<void> forgetRestoresOfOthers() => _drop(_othersKind);

  /// Lets go of what lies under what [restores] have written: also of what has come
  /// to lie there since the last time.
  Future<void> dropUnder(Set<String> restores) => _db.customUpdate(
    'UPDATE change_marks SET backup = ${BackupNote.bareSql} '
    'WHERE ${BackupNote.hasUnderSql} AND CASE WHEN json_valid(backup) '
    "THEN json_extract(backup, '\$.r') END IN (SELECT value FROM json_each(?))",
    variables: [
      Variable.withString(jsonEncode([...restores])),
    ],
    updates: {_db.changeMarks},
    updateKind: UpdateKind.update,
  );

  /// The last backup has written the things of [kind] at the keys of [seen], or
  /// taken them away. They stay on this device, so they have no mark of change;
  /// this one is for the undo alone. [seen] has what tells whether somebody changes
  /// one after that, or null for one that is gone, or that can't be told of.
  ///
  /// Nothing from the secure store, nor a hash of it.
  Future<void> noteKept(PortableKind kind, Map<String, String?> seen) =>
      _db.batch(
        (b) => b.insertAll(_db.changeMarks, [
          for (final MapEntry(:key, :value) in seen.entries)
            ChangeMarksCompanion.insert(
              kind: '$_keptKind${kind.name}',
              key: key,
              changedAtMs: 0,
              deleted: false,
              seen: Value(value),
            ),
        ], mode: InsertMode.insertOrReplace),
      );

  /// The things of [kind] that [noteKept] has noted.
  Future<Map<String, String?>> keptByBackup(PortableKind kind) async => {
    for (final row in await (_db.select(
      _db.changeMarks,
    )..where((t) => t.kind.equals('$_keptKind${kind.name}'))).get())
      row.key: row.seen,
  };

  /// The things of [kind] at [keys] are no longer what the last backup has made
  /// them.
  Future<void> forgetKept(PortableKind kind, Set<String> keys) =>
      (_db.delete(_db.changeMarks)..where(
            (t) =>
                t.kind.equals('$_keptKind${kind.name}') & t.key.isIn([...keys]),
          ))
          .go();

  Future<void> _dropKept() => (_db.delete(
    _db.changeMarks,
  )..where((t) => t.kind.like('$_keptKind%'))).go();

  /// The profiles that "Replace" had taken away, with everything of theirs and all
  /// that was known of it, and that its undo has brought back: what it finds
  /// nothing of there went with them. They are kept until the undo is through, so
  /// that one which broke off goes on.
  Future<Set<String>> madeAnew() async => {
    for (final row in await (_db.select(
      _db.changeMarks,
    )..where((t) => t.kind.equals(_anewKind))).get())
      row.key,
  };

  Future<void> noteMadeAnew(String id) => _note(_anewKind, id);

  /// Whether no other device has been told of the last backup.
  Future<bool> hasUntold() => _has(_untoldKind);

  /// What [restore] did in this file stands by itself from now on: nobody can undo
  /// it any more, or its undo has left it. Then it [tells] the others once more, as
  /// a person's word.
  Future<void> forgetBackup(String restore, {bool tells = false}) async {
    await _drop(_anewKind);
    await _dropKept();
    await (_db.update(_db.changeMarks)
          ..where((t) => t.kind.equals(_lockKind) & t.seen.isIn(_backupLocks)))
        .write(const ChangeMarksCompanion(seen: Value(null)));
    await letStand(restore, tells: tells);
  }

  /// What [restore] has written in this file is a person's word from now on, and
  /// what lies under that is gone.
  Future<void> letStand(String restore, {bool tells = false}) async {
    if (!tells) {
      await (_db.update(_db.changeMarks)
            ..where((t) => t.backup.like(BackupNote.startOf(restore))))
          .write(const ChangeMarksCompanion(backup: Value(null)));
    }
    await _renote(restore, (pile) => pile.settle(restore));
  }

  /// What [restore] has written in this file and is still there is the word of
  /// [next] from now on. The others are told of it once more: they have heard that
  /// the first one was undone.
  Future<void> handOn(String restore, String next) => _db.transaction(
    () => _renote(restore, (pile) => pile.handOn(restore, next)),
  );

  /// Puts [change] in the place of each pile that has a word of [restore]. The
  /// others are told again of what that has on top.
  Future<void> _renote(String restore, Pile Function(Pile pile) change) async {
    for (final row in await (_db.select(
      _db.changeMarks,
    )..where((t) => t.backup.like(BackupNote.anywhere(restore)))).get()) {
      final (:seq, :atMs, :isDeleted, :isMerged, :seen, :backup) = _markOf(row);
      if (backup == null) continue;
      // What it was made doesn't matter to its place.
      final pile = change(
        Pile([
          Layer(
            atMs: atMs,
            body: isDeleted ? null : const {},
            restore: backup.restore,
            isMerged: isMerged,
            lacksFormer: backup.lacksFormer,
          ),
          ...backup.under,
        ]),
      );
      if (backup.restore != restore) {
        await (_db.update(_db.changeMarks)..where((t) => t.seq.equals(seq)))
            .write(ChangeMarksCompanion(backup: Value(pile.note?.text)));
        continue;
      }
      await _db
          .into(_db.changeMarks)
          .insert(
            ChangeMarksCompanion.insert(
              kind: row.kind,
              key: row.key,
              changedAtMs: atMs,
              deleted: isDeleted,
              merged: Value(isMerged),
              seen: Value(seen),
              backup: Value(pile.note?.text),
            ),
            mode: InsertMode.insertOrReplace,
          );
    }
  }

  /// Other devices are told of all that is here: the last backup is known there too
  /// from now on, and its locks are in use.
  Future<void> noteTold() async {
    await _drop(_untoldKind);
    await (_db.update(_db.changeMarks)
          ..where((t) => t.kind.equals(_lockKind) & t.seen.isIn(_backupLocks)))
        .write(const ChangeMarksCompanion(seen: Value(_byBackupTold)));
  }

  /// The things of [kind] that [restore] has written and nobody has touched since,
  /// also where another restore lies over that.
  Future<Map<String, ChangeMark>> byBackup(
    PortableKind kind,
    String restore,
  ) async => {
    for (final row
        in await (_db.select(_db.changeMarks)..where(
              (t) =>
                  t.kind.equals(kind.name) &
                  t.backup.like(BackupNote.anywhere(restore)),
            ))
            .get())
      row.key: _markOf(row),
  };

  /// The things of [kind], up to the number [seq], that another restore than
  /// [restore] has written, and not deleted.
  Future<Map<String, ChangeMark>> byOthers(
    PortableKind kind,
    String restore, {
    required int seq,
  }) async => {
    for (final row
        in await (_db.select(_db.changeMarks)..where(
              (t) =>
                  t.kind.equals(kind.name) &
                  t.seq.isSmallerOrEqualValue(seq) &
                  t.deleted.not() &
                  t.backup.like(BackupNote.startOf(restore)).not(),
            ))
            .get())
      row.key: _markOf(row),
  };

  /// Gives the marks of [notes] these, and leaves all else of them as it is.
  Future<void> renote(PortableKind kind, Map<String, BackupNote?> notes) async {
    for (final MapEntry(:key, :value) in notes.entries) {
      await (_db.update(_db.changeMarks)
            ..where((t) => t.kind.equals(kind.name) & t.key.equals(key)))
          .write(ChangeMarksCompanion(backup: Value(value?.text)));
    }
  }

  // --- Other devices ---

  /// Whether this device has met others before, in this sync or in one that was. In
  /// the file of a profile it says so of what is in there.
  Future<bool> hasMetOthers() async =>
      await _has(_metKind) || await _has(_readKind);

  Future<void> noteMetOthers() => _note(_metKind);

  /// This device is about to come into the sync of others. [here] has what tells
  /// whether somebody changes a thing after that, for each kind that nobody tells of
  /// as it changes.
  Future<void> noteJoining(Map<PortableKind, Map<String, String>> here) async {
    await noteJoined();
    await _note(_joinKind);
    for (final MapEntry(key: kind, value: seen) in here.entries) {
      await _writeJoining(kind, seen, isTheirs: false);
    }
  }

  /// The things of [kind] at the keys of [seen] are as they are because the others
  /// that this device joins have them so, or are gone where it is null: that was no
  /// person here.
  Future<void> noteCameIn(PortableKind kind, Map<String, String?> seen) =>
      _writeJoining(kind, seen, isTheirs: true);

  Future<void> _writeJoining(
    PortableKind kind,
    Map<String, String?> seen, {
    required bool isTheirs,
  }) => _db.batch((b) {
    for (final MapEntry(:key, :value) in seen.entries) {
      b.insert(
        _db.changeMarks,
        ChangeMarksCompanion.insert(
          kind: _joiningOf(kind),
          key: key,
          changedAtMs: 0,
          deleted: false,
          merged: Value(isTheirs),
          seen: Value(value),
        ),
        mode: InsertMode.insertOrReplace,
      );
    }
  });

  static String _joiningOf(PortableKind kind) => '$_joinKind ${kind.name}';

  static final List<String> _joiningKinds = [
    for (final kind in PortableKind.values) _joiningOf(kind),
  ];

  /// This device comes into another sync than the one it was about to: what has
  /// come from that one ([noteCameIn]) was here before, like all the rest.
  Future<void> noteJoiningOther() =>
      (_db.update(_db.changeMarks)..where((t) => t.kind.isIn(_joiningKinds)))
          .write(const ChangeMarksCompanion(merged: Value(false)));

  /// Whether this device is about to come into the sync of others.
  Future<bool> isJoining() => _has(_joinKind);

  /// What [noteJoining] and [noteCameIn] have noted of [kind], and which of the two.
  Future<Map<String, ({String? seen, bool isTheirs})>> hereAtJoining(
    PortableKind kind,
  ) async => {
    for (final row in await (_db.select(
      _db.changeMarks,
    )..where((t) => t.kind.equals(_joiningOf(kind)))).get())
      row.key: (seen: row.seen, isTheirs: row.merged),
  };

  /// While this device is about to join, every mark that is there now has its time
  /// by the server's clock. The app can be ended before it has joined, and the next
  /// one goes by this device's clock again until the server tells the time.
  Future<void> noteTimed() async {
    final upTo = await lastSeq();
    await _db
        .into(_db.changeMarks)
        .insert(
          ChangeMarksCompanion.insert(
            kind: _joinKind,
            key: _timed,
            changedAtMs: 0,
            deleted: false,
            seen: Value('$upTo'),
          ),
          mode: InsertMode.insertOrReplace,
        );
  }

  /// The number of the last mark at [noteTimed], 0 for none.
  Future<int> timedUpTo() async {
    final row =
        await (_db.select(_db.changeMarks)
              ..where((t) => t.kind.equals(_joinKind) & t.key.equals(_timed)))
            .getSingleOrNull();
    return int.tryParse(row?.seen ?? '') ?? 0;
  }

  /// It has come in, and tells what is here from now on.
  Future<void> noteJoined() => (_db.delete(
    _db.changeMarks,
  )..where((t) => t.kind.isIn([_joinKind, ..._joiningKinds]))).go();

  /// Forgets what was deleted on this device while it was in no sync: that was said
  /// of its own things alone, and mustn't delete those of the devices it joins. A
  /// deletion by the last backup is told to nobody either, but an undo has to know
  /// of it.
  Future<void> forgetOwnDeletions() async {
    await (_db.delete(
      _db.changeMarks,
    )..where((t) => t.deleted & t.merged.not() & t.backup.isNull())).go();
    await (_db.update(
      _db.changeMarks,
    )..where((t) => t.deleted & t.merged.not())).write(
      const ChangeMarksCompanion(changedAtMs: Value(0), merged: Value(true)),
    );
    // Those that a backup has made void were said of its own things, too.
    for (final row in await (_db.select(
      _db.changeMarks,
    )..where((t) => t.backup.isNotNull())).get()) {
      final note = BackupNote.parse(row.backup!);
      final text = note?.withoutOwnDeletion.text;
      if (text == row.backup) continue;
      await (_db.update(_db.changeMarks)..where((t) => t.seq.equals(row.seq)))
          .write(ChangeMarksCompanion(backup: Value(text)));
    }
  }

  Future<bool> _has(String note) async =>
      await (_db.select(_db.changeMarks)
            ..where((t) => t.kind.equals(note))
            ..limit(1))
          .getSingleOrNull() !=
      null;

  Future<void> _drop(String note) =>
      (_db.delete(_db.changeMarks)..where((t) => t.kind.equals(note))).go();

  Future<void> _note(String note, [String key = '', int atMs = 0]) => _db
      .into(_db.changeMarks)
      .insert(
        ChangeMarksCompanion.insert(
          kind: note,
          key: key,
          changedAtMs: atMs,
          deleted: false,
        ),
        mode: InsertMode.insertOrIgnore,
      );

  /// Up to which bundle of the sync in which this device is called [device]
  /// everything is in this file, 0 where nobody has said it.
  Future<int> takenUpTo(String device) async =>
      (await (_db.select(
                _db.changeMarks,
              )..where((t) => t.kind.equals(_takenKind) & t.key.equals(device)))
              .getSingleOrNull())
          ?.changedAtMs ??
      0;

  Future<void> noteTaken(String device, int n) => _db.transaction(() async {
    await _drop(_takenKind);
    await _note(_takenKind, device, n);
  });

  /// Whether everything here was read for a sync before. Until then what all the
  /// profiles share has no time, and loses to whatever comes.
  Future<bool> wasRead() => _has(_readKind);

  Future<void> noteRead() => _note(_readKind);

  /// When the lock of the profile [id] was set or taken away last, 0 for never.
  /// It has a time of its own: who gives a profile another name on one device
  /// doesn't know yet that it was locked on another, and mustn't undo that.
  Future<int> lockedAtMs(String id) async =>
      (await _lockOf(id))?.changedAtMs ?? 0;

  /// Notes that the lock of the profile [id] was changed at [atMs], or now, and
  /// whether [isByBackup]. For one that went with a backup that was undone,
  /// [formerAtMs] says when it had been changed before that.
  Future<void> noteLock(
    String id, {
    int? atMs,
    bool isByBackup = false,
    int? formerAtMs,
  }) async {
    final at = atMs ?? await stamp();
    await _db
        .into(_db.changeMarks)
        .insert(
          ChangeMarksCompanion.insert(
            kind: _lockKind,
            key: id,
            changedAtMs: at,
            deleted: false,
            seen: Value(
              isByBackup
                  ? _byBackup
                  : formerAtMs != null
                  ? '$_undone$formerAtMs'
                  : null,
            ),
          ),
          mode: InsertMode.insertOrReplace,
        );
  }

  /// The profile [id] is gone, and what was known of its lock with it: it comes
  /// back with the one that it has elsewhere, however old that is.
  Future<void> forgetLock(String id) => (_db.delete(
    _db.changeMarks,
  )..where((t) => t.kind.equals(_lockKind) & t.key.equals(id))).go();

  /// The profiles whose lock the last backup has set, and nobody has changed since:
  /// those that nobody has opened with it either, or, with [orUsed], all of them.
  Future<Set<String>> lockedByBackup({bool orUsed = false}) async => {
    for (final row
        in await (_db.select(_db.changeMarks)..where(
              (t) =>
                  t.kind.equals(_lockKind) &
                  t.seen.isIn(orUsed ? _backupLocks : const [_byBackup]),
            ))
            .get())
      row.key,
  };

  /// When the lock of the profile [id] had been changed before the backup whose
  /// undo took it away, and null where it is as somebody has said: the same backup
  /// may set it again, and one from before that time may not.
  Future<int?> lockUndoneFrom(String id) async =>
      switch ((await _lockOf(id))?.seen) {
        final seen? when seen.startsWith(_undone) => int.tryParse(
          seen.substring(_undone.length),
        ),
        _ => null,
      };

  /// Whether other devices have been told of the lock that the last backup has set
  /// for the profile [id].
  Future<bool> isLockTold(String id) async =>
      (await _lockOf(id))?.seen == _byBackupTold;

  Future<ChangeMarkRow?> _lockOf(String id) =>
      (_db.select(_db.changeMarks)
            ..where((t) => t.kind.equals(_lockKind) & t.key.equals(id)))
          .getSingleOrNull();

  /// Another device has a lock for the profile [id] by itself: the one that the
  /// last backup has set is no longer the backup's to take back.
  Future<void> noteLockTheirs(String id) =>
      (_db.update(_db.changeMarks)..where(
            (t) =>
                t.kind.equals(_lockKind) &
                t.key.equals(id) &
                t.seen.isIn(_backupLocks),
          ))
          .write(const ChangeMarksCompanion(seen: Value(null)));

  /// Somebody has given the PIN of the profile [id]: it is in use, so from now on a
  /// backup that has set it isn't undone there without it.
  Future<void> noteLockUsed(String id) =>
      (_db.update(_db.changeMarks)..where(
            (t) =>
                t.kind.equals(_lockKind) &
                t.key.equals(id) &
                t.seen.equals(_byBackup),
          ))
          .write(const ChangeMarksCompanion(seen: Value(_byBackupUsed)));

  /// It is [now] by the server: changes are stamped by that from here on, and a
  /// mark that is ahead of it, as one from a clock that was, is put back to it.
  Future<void> settle(DateTime now) async {
    clock.told(now);
    final nowMs = now.millisecondsSinceEpoch;
    if ((_latest ??= await _latestInFile()) <= nowMs) return;
    await (_db.update(_db.changeMarks)
          ..where((t) => t.changedAtMs.isBiggerThanValue(nowMs)))
        .write(ChangeMarksCompanion(changedAtMs: Value(nowMs)));
    _latest = nowMs;
  }

  /// Forgets the deletions up to the number [told], which everybody has heard of,
  /// once they are older than [keepsDeletions], or the oldest beyond
  /// [mostDeletions]. One by [lastRestore], the last backup here, stays, however
  /// old: only by that does an undo know that it is to come back.
  Future<void> forgetOldDeletions({required int told, String? lastRestore}) =>
      _forget('seq <= ?2 AND (changed_at_ms < ?3 OR $_overTheMost)', [
        told,
        clock.nowMs() - keepsDeletions.inMilliseconds,
      ], but: lastRestore);

  static const String _overTheMost =
      'seq IN (SELECT seq FROM change_marks WHERE deleted '
      'ORDER BY seq DESC LIMIT -1 OFFSET ?1)';

  /// Deletes the deletions that [which] says, whose [values] follow the first, but
  /// for those that the restore [but] has made.
  Future<void> _forget(String which, List<int> values, {String? but}) async {
    final own = but == null ? '' : BackupNote.startOf(but);
    final these =
        'FROM change_marks WHERE deleted AND $which '
        "AND (backup IS NULL OR backup NOT LIKE '$own')";
    final variables = [
      const Variable<int>(mostDeletions),
      for (final value in values) Variable.withInt(value),
    ];
    final collections = await _db
        .customSelect(
          "SELECT \"key\" $these AND kind = '${PortableKind.collection.name}' "
          'AND "key" NOT IN (SELECT id FROM collections)',
          variables: variables,
        )
        .get();
    for (final row in collections) {
      await _dropTitlesOf(row.read<String>('key'));
    }
    await _db.customUpdate(
      'DELETE $these',
      variables: variables,
      updates: {_db.changeMarks},
      updateKind: UpdateKind.delete,
    );
  }

  /// The collection [id] is gone, and no device brings it back any more: what had
  /// stayed of it goes too (`CollectionStore.remove`), and nobody is told.
  Future<void> _dropTitlesOf(String id) => _db.transaction(() async {
    final gone = await (_db.delete(
      _db.collectionTitles,
    )..where((t) => t.collectionId.equals(id))).goAndReturn();
    await dropped(PortableKind.collectionTitle, [
      for (final row in gone) '$id/${row.titleUrl}',
    ]);
  });
}
