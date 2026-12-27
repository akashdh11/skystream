import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:collection/collection.dart';
import 'package:drift/drift.dart' show TableUpdateQuery;

import '../db/app_database.dart';
import '../prefs/preferences.dart';
import '../prefs/setting_homes.dart';
import '../profiles/drift_profile_store.dart';
import '../profiles/profile.dart';
import '../profiles/profile_data.dart';
import '../profiles/profile_names.dart';
import '../secure/secure_store.dart';
import '../stores/extension_data_backup.dart';
import '../stores/extension_data_store.dart';
import '../stores/extension_plugin_store.dart';
import '../stores/extension_repository_store.dart';
import '../stores/store_support.dart';
import 'change_log.dart';
import 'merge.dart';
import 'personal_tables.dart';
import 'plain_addon_address.dart';
import 'portable_fields.dart';
import 'portable_record.dart';
import 'portable_records.dart';
import 'sealed_records.dart';
import 'shared_records.dart';

/// [PortableRecords] over the app's databases, its settings and its secrets.
///
/// One thing at a time: a page is read, or records are taken in, or a backup. The
/// file of a profile that isn't open is opened for the moment that it is needed.
final class DriftPortableRecords implements PortableRecords {
  /// Over the [shared] database and the [files] of the profiles. [settings] are
  /// the device's.
  DriftPortableRecords({
    required AppDatabase shared,
    required this._files,
    required DriftProfileStore profiles,
    required Preferences settings,
    required SecureStore secrets,
    required ExtensionRepositoryStore repositories,
    required ExtensionPluginStore plugins,
    required this._extensionData,
  }) : _db = shared,
       _profiles = profiles,
       _settings = settings,
       _shared = SharedRecords(
         db: shared,
         settings: settings,
         profiles: profiles,
         repositories: repositories,
         plugins: plugins,
       ),
       _sealed = SealedRecords(
         db: shared,
         settings: settings,
         secrets: secrets,
       );

  final AppDatabase _db;
  final ProfileFiles _files;
  final DriftProfileStore _profiles;
  final Preferences _settings;
  final ExtensionDataStore _extensionData;
  final SharedRecords _shared;
  final SealedRecords _sealed;

  late final ChangeLog _log = ChangeLog.of(_db);
  SerialQueue get _queue => _profiles.queue;

  /// The number up to which each profile that isn't open has nothing new to tell.
  /// Nobody but this class writes into its file.
  final Map<String, int> _quiet = {};

  // --- Changes ---

  /// What a backup has changed here.
  final StreamController<Set<PortableKind>> _restored =
      StreamController.broadcast();

  /// Whether a merge is writing. The settings and the extensions don't say whose
  /// change it is then, so what they say is [_unsure], and a look afterwards tells.
  bool _isMerging = false;
  bool _isUnsure = false;
  Timer? _looks;

  @override
  Stream<Set<PortableKind>> get changes {
    // These tell what a person did alone.
    final sure = <Stream<Set<PortableKind>>>[
      _restored.stream,
      _log.changes.map((kind) => {kind}),
      if (_files.openId != Profile.firstId)
        Stream.fromFuture(_files.on(_files.openId, (data) async => data.log))
            .asyncExpand((log) => log.changes)
            .map((kind) => {kind}),
    ];
    final looked = <Stream<Set<PortableKind>>>[
      _settings.changes
          .where(
            (name) =>
                settingHomeOf(ProfileNames.read(name).name).travel ==
                SettingTravel.everywhere,
          )
          .map((_) => const {PortableKind.setting}),
      _db
          .tableUpdates(
            TableUpdateQuery.onAllTables([
              _db.extensionRepositories,
              _db.extensionPlugins,
            ]),
          )
          .map(
            (updates) => {
              for (final update in updates)
                update.table == _db.extensionPlugins.actualTableName
                    ? PortableKind.extension
                    : PortableKind.repository,
            },
          ),
    ];
    return Stream.multi((out) {
      final heard = [
        for (final source in sure) source.listen(out.add),
        for (final source in looked)
          source.listen((kinds) {
            if (kinds.isEmpty) return;
            _lookSoon();
            _isMerging ? _isUnsure = true : out.add(kinds);
          }),
      ];
      out.onCancel = () =>
          Future.wait([for (final each in heard) each.cancel()]);
    }, isBroadcast: true);
  }

  /// Stamps a setting, a repository or an extension soon after somebody changed it.
  /// Else it would get the time of the next reading, which can be days later on a
  /// device without a network, and win over what was changed elsewhere meanwhile.
  void _lookSoon() {
    _looks?.cancel();
    _looks = Timer(const Duration(seconds: 2), () {
      _looks = null;
      _queue
          .run(() async {
            // Until the first reading nothing has a time, but what is changed while
            // this device is about to join others.
            await _lookBefore();
            _isUnsure = false;
          })
          // The next reading looks again.
          .ignore();
    });
  }

  /// Stamps what has changed, and says so where it isn't said yet: what a person
  /// changed in the midst of a merge is found by whoever looks first.
  Future<void> _look() async {
    final found = await _shared.look();
    if (_isUnsure && found.isNotEmpty) _restored.add(found);
  }

  /// Stamps what has changed, as far as anything has a time yet.
  Future<void> _lookBefore() async {
    final isJoining = await _log.isJoining();
    if (await _log.wasRead()) {
      await _look();
    } else if (isJoining) {
      await _shared.look(sinceJoining: true);
    }
    if (isJoining && _log.clock.isTold) await _log.noteTimed();
  }

  /// This device joins others, and it is [now]. What somebody has changed here since
  /// it was about to gets its right time, and what else is here of [ids] none, as
  /// the others have set that. The clock isn't told before: it is the one that the
  /// changes were stamped by.
  Future<void> _giveWay(Set<PortableId> ids, DateTime now) async {
    final clock = _log.clock;
    final offMs = clock.isTold ? 0 : now.millisecondsSinceEpoch - clock.nowMs();
    await _lookBefore();
    await _db.transaction(() => _shared.giveWay(ids, offMs: offMs));
  }

  /// Other devices are told of what is here, or tell of theirs, for the first time:
  /// what is here meets them, and not what no longer is.
  Future<void> _meetOthers() async {
    if (await _log.hasMetOthers()) return;
    await _inEachFile((data) async {
      await data.log.forgetOwnDeletions();
      await data.log.noteMetOthers();
    });
    await _log.noteMetOthers();
  }

  Future<void> _inEachFile(Future<void> Function(ProfileData data) work) async {
    for (final Profile(:id) in await _profiles.list()) {
      if (_files.has(id)) await _files.on(id, work);
    }
  }

  // --- Reading ---

  @override
  Future<PortablePage> read({
    required PortableScope scope,
    required DateTime now,
    String? after,
    int most = 500,
    Set<String> unlocked = const {},
  }) => _queue.run(() async {
    final isSync = scope == PortableScope.sync;
    if (isSync) {
      await _endUndo();
      await _settle(_db, _log, now);
      await _meetOthers();
      await _look();
      await _log.noteRead();
      await _log.noteJoined();
      if (await _log.hasUntold()) await _log.noteTold();
      final old = await _log.restoresOfOthers(isOld: true);
      if (old.isNotEmpty) {
        await _inEachFile((data) => data.log.dropUnder(old));
      }
    }
    final cursor = _Cursor.parse(after);
    final page = _Page(scope: scope, most: most);
    final profiles = await _profiles.list();
    final isOut = {
      for (final profile in profiles)
        if (!isSync && profile.hasPin && !unlocked.contains(profile.id))
          profile.id,
    };
    page.isOut.addAll(isOut);
    final next = <String, _Place>{};
    for (final Profile(:id) in profiles) {
      final isFirst = id == Profile.firstId;
      final at = cursor[id];
      if (isOut.contains(id) && !isFirst || !_files.has(id)) continue;
      if (at != null &&
          (page.isFull || at.isDone && (!isSync || _quiet[id] == at.seq))) {
        next[id] = at;
        continue;
      }
      if (page.isFull) continue;
      next[id] = await _files.on(id, (data) async {
        if (isSync && !isFirst) await _settle(data.db, data.log, now);
        return _readFile(id, data, at, page);
      });
    }
    // One that was full before the last file began has more behind it.
    final isLast =
        !page.isFull ||
        profiles.every(
          (profile) =>
              isOut.contains(profile.id) && profile.id != Profile.firstId ||
              !_files.has(profile.id) ||
              (next[profile.id]?.isDone ?? false) && !isSync,
        );
    return PortablePage(
      records: page.records,
      next: _Cursor(next).text,
      isLast: isLast,
      isShort: page.isShort,
    );
  });

  /// It is [now] by the server. A file never says so: the clock of a device that
  /// makes one may be wrong by a year.
  Future<void> _settle(AppDatabase db, ChangeLog log, DateTime now) =>
      db.transaction(() async {
        await log.settle(now);
        for (final table in PersonalTable.all) {
          await table.markUnmarked(
            db,
            nowMs: now.millisecondsSinceEpoch,
            onlyAhead: true,
          );
        }
      });

  /// Fills [page] from the file of the profile [id], from [from] on, null for its
  /// start, and says how far it came.
  Future<_Place> _readFile(
    String id,
    ProfileData data,
    _Place? from,
    _Page page,
  ) async {
    final last = await data.log.lastSeq();
    // One of a profile that was made since.
    if (page.scope == PortableScope.sync && !await data.log.hasMetOthers()) {
      await data.log.noteMetOthers();
    }
    if (page.scope == PortableScope.sync &&
        from != null &&
        from.isDone &&
        from.seq <= last) {
      // Whoever asks for what comes after has told all that came before.
      await data.log.forgetOldDeletions(
        told: from.seq,
        lastRestore: await _log.lastRestore(),
      );
    }
    // A file whose numbers are behind is another one than it was.
    var at = from == null || from.seq > last
        ? _Place(
            seq: last,
            stage: id == Profile.firstId ? _Place.shared : _Place.tables,
          )
        : from;
    while (!at.isDone) {
      if (page.isFull) return at;
      at = await _walk(id, data, at, page);
    }
    if (page.scope != PortableScope.sync) return at;
    while (!page.isFull) {
      final room = page.room;
      // Before the marks: what is changed while they are read has a later number,
      // and comes the next time.
      final last = await data.log.lastSeq();
      final marks = await data.log.after(at.seq, most: room, onlyOwn: true);
      page.records.addAll(await _changed(id, data, marks));
      if (marks.length == room) {
        at = _Place.done(marks.last.seq);
        continue;
      }
      at = _Place.done(
        marks.isEmpty ? math.max(at.seq, last) : math.max(marks.last.seq, last),
      );
      if (id != _files.openId && id != Profile.firstId) _quiet[id] = at.seq;
      break;
    }
    return at;
  }

  /// Takes the next step through everything there is.
  Future<_Place> _walk(
    String id,
    ProfileData data,
    _Place at,
    _Page page,
  ) async {
    final scope = page.scope;
    final isSealed = scope == PortableScope.sealedFile;
    final room = page.room;

    _Place take(List<PortableRecord> all) {
      final some = all.skip(at.place).take(room).toList();
      page.records.addAll(some);
      final place = at.place + some.length;
      return place < all.length ? at.to(place) : at.onward;
    }

    switch (at.stage) {
      case _Place.shared:
        return take([
          for (final record in await _shared.all(scope))
            if (!page.isOut.contains(
              record.kind == PortableKind.profile ? record.key : record.profile,
            ))
              _to(scope, record)
            else if (record.kind == PortableKind.profile)
              record.at(0, const {PortableFields.leftOut: true}),
        ]);
      case _Place.keys:
        if (!isSealed) return at.onward;
        final (:records, :isShort) = await _sealed.signIns();
        page.isShort |= isShort;
        return take(records);
      case _Place.extensionData:
        if (!isSealed) return at.onward;
        final rows = await _sealed.data(at.place, most: room);
        page.records.addAll(rows);
        return rows.length < room ? at.onward : at.to(at.place + rows.length);
      case _Place.signIns:
        if (!isSealed || page.isOut.contains(id)) return at.onward;
        final (:records, :isShort) = await _sealed.signIns(
          profile: id,
          data: data,
        );
        page.isShort |= isShort;
        return take(records);
      case _Place.deletions:
        if (scope != PortableScope.sync) return at.onward;
        final marks = await data.log.after(
          at.place,
          most: room,
          onlyDeleted: true,
        );
        page.records.addAll(await _changed(id, data, marks));
        return marks.length < room ? at.onward : at.to(marks.last.seq);
      default:
        final table = PersonalTable.all[at.stage - _Place.tables];
        if (page.isOut.contains(id) || !scope.holds(table.kind)) {
          return at.onward;
        }
        final rows = await table.behind(data.db, at.place, most: room);
        final marks = await data.log.marksOf(table.kind, [
          for (final row in rows) row.key,
        ]);
        page.records.addAll([
          for (final row in rows)
            _to(scope, _recordOf(id, table.kind, row, marks[row.key])),
        ]);
        return rows.length < room ? at.onward : at.to(rows.last.place);
    }
  }

  static PortableRecord _to(PortableScope scope, PortableRecord record) {
    final own = scope == PortableScope.sync ? record : record.by(null);
    return switch (record.body) {
      final body? => own.at(record.changedAtMs, bodyFor(scope, body)),
      null => own,
    };
  }

  static PortableRecord _recordOf(
    String profile,
    PortableKind kind,
    PersonalRow row,
    ChangeMark? mark,
  ) => PortableRecord(
    kind: kind,
    key: row.key,
    profile: profile,
    changedAtMs: mark == null || mark.isDeleted ? row.atMs : mark.atMs,
    body: row.body,
    restore: mark == null || mark.isDeleted ? null : mark.backup?.restore,
  );

  /// The records of [marks], for a sync: what each thing is now.
  Future<List<PortableRecord>> _changed(
    String id,
    ProfileData data,
    List<ChangeMarkRow> marks,
  ) async {
    final records = <PortableRecord>[];
    for (final MapEntry(key: name, value: some)
        in marks.groupListsBy((mark) => mark.kind).entries) {
      final kind = PortableKind.named(name);
      if (kind == null || !PortableScope.sync.holds(kind)) continue;
      final table = PersonalTable.of(kind);
      if (table == null) {
        records.addAll([
          for (final record in await _shared.of(kind, some))
            _to(PortableScope.sync, record),
        ]);
        continue;
      }
      for (final few in some.slices(250)) {
        final rows = await table.at(data.db, [
          for (final mark in few) mark.key,
        ]);
        for (final mark in few) {
          if (rows[mark.key] case final row?) {
            records.add(
              _to(
                PortableScope.sync,
                PortableRecord(
                  kind: kind,
                  key: mark.key,
                  profile: id,
                  changedAtMs: mark.deleted ? row.atMs : mark.changedAtMs,
                  body: row.body,
                  restore: mark.deleted ? null : ChangeLog.restoreOf(mark),
                ),
              ),
            );
          } else if (mark.deleted) {
            records.add(
              PortableRecord(
                kind: kind,
                key: mark.key,
                profile: id,
                changedAtMs: mark.changedAtMs,
                restore: ChangeLog.restoreOf(mark),
              ),
            );
          }
        }
      }
    }
    return records;
  }

  // --- Taking in ---

  @override
  Future<void> noteJoining() => _queue.run(() async {
    if (await _log.wasRead()) await _look();
    await _db.transaction(_shared.noteJoining);
  });

  @override
  Future<void> noteJoiningOther() => _queue.run(_log.noteJoiningOther);

  @override
  Future<void> noteWaiting({DateTime? now}) => _queue.run(() async {
    if (!await _log.isJoining()) return;
    if (now == null) return _lookBefore();
    await _giveWay(const {}, now);
    await _settle(_db, _log, now);
  });

  @override
  Future<void> noteNotJoined() => _queue.run(_log.noteJoined);

  @override
  Future<void> noteLeft() => _queue.run(() async {
    final restores = await _log.restoresOfOthers();
    if (restores.isEmpty) return;
    await _inEachFile((data) async {
      for (final restore in restores) {
        await data.log.letStand(restore);
      }
    });
    await _log.forgetRestoresOfOthers();
  });

  @override
  Future<void> noteTaken(String device, int n) =>
      _queue.run(() => _log.noteTaken(device, n));

  @override
  Future<int> takenUpTo(String device) =>
      _queue.run(() => _log.takenUpTo(device));

  @override
  Future<MergeOutcome> mergeIn(
    List<PortableRecord> records, {
    required DateTime now,
    Set<PortableId> setByOthers = const {},
  }) => _queue.run(() async {
    _isMerging = true;
    try {
      await _profiles.eraseLeftNow();
      await _endUndo();
      final isJoining = await _log.isJoining();
      // A whole history comes in hundreds of pages that this has nothing to do with.
      final isLooked = records.any(
        (record) => SharedRecords.looked.contains(record.kind),
      );
      if (isJoining && (isLooked || !_log.clock.isTold)) {
        await _giveWay(setByOthers, now);
      }
      await _settle(_db, _log, now);
      await _meetOthers();
      if (isLooked || !isJoining) await _lookBefore();
      final nowMs = now.millisecondsSinceEpoch;
      final taking = Taking.sync(nowMs: nowMs);
      var outcome = await _takeUndone(records, now);
      final undone = await _log.undone();
      final byKind =
          records
              .where((record) => !undone.contains(record.restore))
              .groupListsBy((record) => record.kind)
            ..remove(PortableKind.undone);
      await _log.noteRestores({
        for (final some in byKind.values)
          for (final record in some) ?record.restore,
      });
      // The newest first: a deletion that a newer one makes void must not empty
      // the profile before that. The older ones may still have the newer lock.
      final profiles = (byKind.remove(PortableKind.profile) ?? [])
        ..sort(
          (a, b) => a.winsOver(b, nowMs: nowMs)
              ? -1
              : b.winsOver(a, nowMs: nowMs)
              ? 1
              : 0,
        );
      for (final record in profiles) {
        outcome += await _takeProfile(record, taking);
      }
      final shared = [
        for (final kind in SharedRecords.looked) ...?byKind.remove(kind),
      ];
      final personal = [
        for (final table in PersonalTable.all) ...?byKind.remove(table.kind),
      ];
      // A sign-in never comes this way.
      outcome += MergeOutcome(
        refused: byKind.values.fold<int>(0, (n, some) => n + some.length),
      );
      final there = await _madeSure([...shared, ...personal]);
      outcome += await _shared.take(shared, taking, profiles: there);
      if (isJoining) await _shared.noteCameIn(shared);
      for (final MapEntry(key: id, value: some)
          in personal.groupListsBy((record) => record.profile!).entries) {
        if (!there.contains(id)) {
          outcome += MergeOutcome(refused: some.length);
          continue;
        }
        outcome += await _files.on(id, (data) async {
          if (id != Profile.firstId) await _settle(data.db, data.log, now);
          return data.write((told) => _takeRows(data, some, taking, told));
        });
        _quiet.remove(id);
      }
      return outcome;
    } finally {
      _isMerging = false;
    }
  });

  /// Takes what the restores have written out of everything here that [records] say
  /// were undone on another device.
  Future<MergeOutcome> _takeUndone(
    List<PortableRecord> records,
    DateTime now,
  ) async {
    var outcome = const MergeOutcome();
    final known = await _log.undone();
    for (final PortableRecord(:kind, key: restore) in records) {
      if (kind != PortableKind.undone || !known.add(restore)) continue;
      outcome += await _takeOut(
        Taking.backup(
          MergeWay.undo,
          restore,
          nowMs: now.millisecondsSinceEpoch,
          tells: true,
        ),
        now: now,
      );
      // Last, so that one which breaks off is done again.
      await _log.noteUndone(restore, isMerged: true);
    }
    return outcome;
  }

  /// Takes what the backup of [taking] has written, which is undone, out of the rows
  /// of the profiles, out of what [SharedRecords] has, and with that the profiles
  /// that it alone had brought. Where this device undoes it, [restoring] says what
  /// that is for, and what is back already.
  Future<MergeOutcome> _takeOut(
    Taking taking, {
    required DateTime now,
    _Restoring? restoring,
  }) async {
    final profiles = {
      for (final Profile(:id) in await _profiles.list())
        if (restoring?.isMeant(id) ?? true) id,
    };
    final kinds = restoring?.kinds ?? PortableKind.values.toSet();
    var outcome = await _shared.takeOut(
      kinds,
      taking,
      but: restoring?.shared ?? const {},
      profiles: profiles,
    );
    if (restoring != null) outcome += await _dropSealed(restoring, profiles);
    for (final id in profiles) {
      if (!_files.has(id)) continue;
      outcome += await _files.on(id, (data) async {
        if (restoring == null && id != Profile.firstId) {
          await _settle(data.db, data.log, now);
        }
        return data.write((told) async {
          var outcome = const MergeOutcome();
          for (final table in PersonalTable.all) {
            if (!kinds.contains(table.kind)) continue;
            final changed = <String>{};
            outcome += await takeOutOfTable(
              data.db,
              data.log,
              table,
              taking,
              changed: changed,
              but: restoring?.unread[id]?[table.kind] ?? const {},
            );
            if (changed.isNotEmpty) told(table.kind, changed);
          }
          return outcome;
        });
      });
      _quiet.remove(id);
    }
    // One that it had taken away here is told anew by the device that has it back.
    final marks = await _log.byBackup(PortableKind.profile, taking.restore);
    for (final id in marks.keys) {
      if (!(restoring?.isMeant(id) ?? true) ||
          (restoring?.met.contains(id) ?? false)) {
        continue;
      }
      final goes = await _shared.takeOutProfile(
        id,
        taking,
        isEmpty: () => _isEmpty(id),
      );
      if (!goes) continue;
      final isOpen = id == _files.openId;
      if (!isOpen) await _profiles.erase(id);
      await _profiles.dropped(id, isTheirs: true);
      await _shared.noteTakenOut(id, taking);
      _quiet.remove(id);
      outcome += MergeOutcome(removed: 1, isOpenProfileGone: isOpen);
    }
    return outcome;
  }

  Future<MergeOutcome> _takeProfile(
    PortableRecord record,
    Taking taking,
  ) async {
    // What it had goes before its row, as with `ProfileStore.remove`.
    if (record.key != _files.openId &&
        await _shared.deletesProfile(record, taking)) {
      await _profiles.erase(record.key);
    }
    final (:outcome, :isGone) = await _shared.takeProfile(record, taking);
    if (!isGone) return outcome;
    _quiet.remove(record.key);
    // Its pages are still there: they go first (`Profiles.leaveDeleted`).
    if (record.key == _files.openId) {
      return outcome + const MergeOutcome(isOpenProfileGone: true);
    }
    return outcome;
  }

  /// The profiles that are here once each of those that [records] are of was made
  /// that nobody has deleted. Where profiles aren't among what somebody wants of the
  /// backup that is [restoring], its own record makes it all the same, with its name
  /// and its lock, and gives its lock to one that is here.
  Future<Set<String>> _madeSure(
    List<PortableRecord> records, [
    _Restoring? restoring,
  ]) async {
    final there = {for (final profile in await _profiles.list()) profile.id};
    final whose = {for (final record in records) ?record.profile};
    if (restoring != null) {
      for (final id in whose.intersection(there)) {
        if (restoring.owners.remove(id) case final own?) {
          await _shared.takeLockOf(own, restoring.taking);
        }
      }
    }
    final others = whose.difference(there).where(ProfileNames.isId);
    // One that the backup took away came back with its own record: an undo makes
    // none that somebody has deleted.
    if (others.isEmpty || (restoring?.taking.isUndo ?? false)) return there;
    final marks = await _log.marksOf(PortableKind.profile, others);
    for (final id in others) {
      if (marks[id]?.isDeleted ?? false) continue;
      if (restoring?.owners.remove(id) case final own?) {
        await _takeProfile(own, restoring!.taking);
      } else if (restoring != null) {
        await _makeBare(id, restoring);
      } else {
        await _profiles.takeIn(id, const ProfilesCompanion());
      }
      there.add(id);
    }
    return there;
  }

  /// Makes the profile [id] for the things that a backup has of it, without a word
  /// of itself.
  Future<void> _makeBare(String id, _Restoring restoring) async {
    await _profiles.takeIn(id, const ProfilesCompanion());
    await _shared.noteBare(id, restoring.taking);
  }

  Future<MergeOutcome> _takeRows(
    ProfileData data,
    List<PortableRecord> records,
    Taking taking,
    void Function(PortableKind kind, Set<String> keys) told, {
    Map<PortableKind, Set<String>>? unread,
    bool isAnew = false,
  }) async {
    var outcome = const MergeOutcome();
    final byKind = records.groupListsBy((record) => record.kind);
    for (final table in PersonalTable.all) {
      final some = byKind[table.kind];
      if (some == null) continue;
      final changed = <String>{};
      outcome += await mergeIntoTable(
        data.db,
        data.log,
        table,
        some,
        taking,
        changed: changed,
        unread: unread?.putIfAbsent(table.kind, () => {}),
        isAnew: isAnew,
      );
      if (changed.isNotEmpty) told(table.kind, changed);
    }
    return outcome;
  }

  // --- A backup ---

  @override
  Future<MergeOutcome> restore(
    Stream<List<PortableRecord>> records, {
    required Set<PortableKind> kinds,
    required bool replaces,
    required DateTime now,
    Set<String>? profiles,
    bool isUndo = false,
    Set<String> signedIn = const {},
  }) => _queue.run(() async {
    _isMerging = true;
    isUndo ? _knowsUndo = true : await _endUndo();
    final byBackup = isUndo ? await _log.lockedByBackup() : const <String>{};
    // One that broke off goes on under the same id.
    final last = await _log.lastRestore();
    final goesOn = isUndo || last != null && await _log.isBackupBroken();
    // But where that was an undo of which the others have heard, they take nothing
    // more from the first one: what is left of that is this one's.
    final former = !isUndo && last != null && await _log.isUndoBroken()
        ? (await _log.undone()).lookup(last)
        : null;
    final next = await _log.next();
    final restore = goesOn && former == null
        ? last ?? ''
        : next ?? randomId().substring(0, 16);
    final restoring = _Restoring(
      kinds: kinds,
      profiles: profiles,
      // Naming one says that its PIN was given.
      shut: {
        for (final profile in await _profiles.list())
          if (profile.hasPin &&
              !(profiles?.contains(profile.id) ?? false) &&
              !byBackup.contains(profile.id))
            profile.id,
      },
      taking: Taking.backup(
        isUndo
            ? MergeWay.undo
            : replaces
            ? MergeWay.replace
            : MergeWay.keepAndAdd,
        restore,
        nowMs: await _log.stamp(now: now),
        tells: isUndo && last != null && !await _log.hasUntold(),
      ),
      now: now,
      extensionData: ExtensionDataBackup(_db, _extensionData),
    );
    final taking = restoring.taking;
    final parts = StreamIterator(restoring.partsOf(records));
    var outcome = const MergeOutcome();
    try {
      await _profiles.eraseLeftNow();
      if (!goesOn && last != null) {
        await _inEachFile((data) => data.log.forgetBackup(last));
      }
      if (former != null) {
        await _log.noteNext(restore);
        await _inEachFile((data) => data.log.handOn(former, restore));
      } else if (isUndo && next != null) {
        // One that was to take over has broken off as it did.
        if (taking.tells) await _log.noteUndone(next);
        await _inEachFile((data) => data.log.handOn(next, restore));
      }
      await (isUndo ? _log.noteUndo() : _log.noteBackup(restore));
      if (await _log.wasRead()) await _look();
      if (isUndo) {
        // Asked for twice, when it has broken off: what came back since the first
        // time comes after it still.
        if (taking.tells && !(await _log.undone()).contains(restore)) {
          await _log.noteUndone(restore);
        }
        await _shared.leaveTouched(restore);
      }
      await _sealed.leave(signedIn);
      var hasNext = await parts.moveNext();
      while (hasNext) {
        final (:profile, :records) = parts.current;
        if (profile == null) {
          outcome += await _restoreShared(records, restoring);
          hasNext = await parts.moveNext();
          continue;
        }
        if (!(await _madeSure(records, restoring)).contains(profile)) {
          // It was deleted here, and its own record hasn't brought it back.
          if (kinds.contains(PortableKind.profile) && !isUndo) {
            await _makeBare(profile, restoring);
          } else {
            outcome += MergeOutcome(refused: records.length);
            hasNext = await parts.moveNext();
            continue;
          }
        }
        final isAnew = isUndo && (await _log.madeAnew()).contains(profile);
        outcome += await _files.on(
          profile,
          (data) => data.write((told) async {
            var outcome = const MergeOutcome();
            restoring.bases[profile] ??= await data.log.lastSeq();
            final own = taking.at(await data.log.stamp(now: now));
            do {
              outcome += await _takeRows(
                data,
                parts.current.records,
                own,
                told,
                unread: restoring.unread[profile] ??= {},
                isAnew: isAnew,
              );
              hasNext = await parts.moveNext();
            } while (hasNext && parts.current.profile == profile);
            return outcome;
          }),
        );
        _quiet.remove(profile);
      }
      if (isUndo) {
        outcome += await _takeOut(taking, now: now, restoring: restoring);
        // What the undo has left stays, also where others heard of it.
        await _inEachFile(
          (data) => data.log.forgetBackup(restore, tells: taking.tells),
        );
        _quiet.clear();
      } else if (replaces) {
        outcome += await _dropAbsent(restoring);
      }
      if (await _log.wasRead()) await _look();
      await _log.noteBackupDone(isUndo: isUndo);
      return outcome + MergeOutcome(leftLocked: restoring.leftLocked);
    } finally {
      _isMerging = false;
      await parts.cancel();
      _restored.add(kinds);
    }
  });

  /// Whether an undo that had broken off before this start of the app was looked
  /// for, or one was begun since: that one can be asked for once more.
  bool _knowsUndo = false;

  /// Ends an undo that the end of the app has broken off. What it was to bring back
  /// stood in a file that is gone. So what it hadn't come to stays, as this device's
  /// own word: the others have heard that the backup was undone, and hear that too.
  Future<void> _endUndo() async {
    if (_knowsUndo) return;
    _knowsUndo = true;
    if (!await _log.isUndoBroken()) return;
    final tells = !await _log.hasUntold();
    for (final restore in [?await _log.lastRestore(), ?await _log.next()]) {
      await _inEachFile((data) => data.log.forgetBackup(restore, tells: tells));
    }
    await _log.noteBackupDone(isUndo: true);
    _quiet.clear();
  }

  @override
  Future<Set<String>> lockedByBackup() => _queue.run(_log.lockedByBackup);

  Future<MergeOutcome> _restoreShared(
    List<PortableRecord> records,
    _Restoring restoring,
  ) async {
    final taking = restoring.taking;
    final way = taking.way;
    var outcome = const MergeOutcome();
    for (final record in records) {
      if (record.kind != PortableKind.profile) continue;
      outcome += await _takeProfile(record, taking);
    }
    final there = await _madeSure(records, restoring);
    final anew = way == MergeWay.undo
        ? await _log.madeAnew()
        : const <String>{};
    outcome += await _shared.take(
      [
        for (final record in records)
          if (SharedRecords.looked.contains(record.kind)) record,
      ],
      taking,
      profiles: there,
    );
    for (final record in records) {
      if (record.kind != PortableKind.secret) continue;
      final id = record.profile;
      if (id != null && !there.contains(id)) {
        outcome += const MergeOutcome(refused: 1);
        continue;
      }
      outcome += id == null
          ? await _sealed.takeSignIn(record, way: way)
          : await _files.on(
              id,
              (data) => _sealed.takeSignIn(
                record,
                way: way,
                data: data,
                isAnew: anew.contains(id),
              ),
            );
    }
    final data = [
      for (final record in records)
        if (record.kind == PortableKind.extensionData) record,
    ];
    if (data.isEmpty) return outcome;
    final key = restoring.valuesKey;
    return outcome +
        await _sealed.takeData(
          data,
          backup: restoring.extensionData,
          way: way,
          isKeyAnother: key == null || await _sealed.hasAnotherKeyThan(key),
        );
  }

  /// Deletes what the backup, which replaces, didn't have of the profile [id], whose
  /// [data] it is: everything that was written before it.
  Future<MergeOutcome> _dropOthers(
    String id,
    ProfileData data,
    _Restoring restoring,
    void Function(PortableKind kind, Set<String> keys) told,
  ) async {
    var removed = 0;
    final atMs = await data.log.stamp(now: restoring.now);
    // It may have nothing in it.
    final base = restoring.bases[id] ?? await data.log.lastSeq();
    for (final table in PersonalTable.all) {
      if (!restoring.kinds.contains(table.kind)) continue;
      final gone = await replaceTable(
        data.db,
        data.log,
        table,
        restoring.taking.restore,
        seq: base,
        atMs: atMs,
        but: restoring.unread[id]?[table.kind] ?? const {},
      );
      removed += gone.length;
      if (gone.isNotEmpty) told(table.kind, gone);
    }
    return MergeOutcome(removed: removed);
  }

  /// What goes with a backup that is undone and that no other device has: the
  /// settings of this one, and what stays with any other backup, which is sign-ins,
  /// those of [profiles] among them, keys and what extensions keep.
  Future<MergeOutcome> _dropSealed(
    _Restoring restoring,
    Set<String> profiles,
  ) async {
    final _Restoring(:kinds, :shared) = restoring;
    var outcome = const MergeOutcome();
    if (kinds.contains(PortableKind.setting)) {
      outcome += await _shared.dropKept(but: shared, profiles: profiles);
    }
    if (kinds.contains(PortableKind.secret)) {
      outcome += await _sealed.dropOthers(but: shared);
      for (final id in profiles) {
        if (!_files.has(id)) continue;
        outcome += await _files.on(
          id,
          (data) => _sealed.dropOthers(but: shared, profile: id, data: data),
        );
      }
    }
    if (kinds.contains(PortableKind.extensionData)) {
      final gone = await restoring.extensionData.dropOthers({
        for (final (kind, _, key) in shared)
          if (kind == PortableKind.extensionData) key,
      });
      outcome += MergeOutcome(removed: gone, haveSecretsChanged: gone > 0);
    }
    return outcome;
  }

  /// At the end of "Replace": takes away what the backup didn't have.
  Future<MergeOutcome> _dropAbsent(_Restoring restoring) async {
    final met = {...restoring.met};
    var outcome = await _shared.dropOthers(
      restoring.kinds,
      restoring.taking,
      but: restoring.shared,
      profiles: met,
    );
    for (final profile in await _profiles.list()) {
      final id = profile.id;
      if (!restoring.isKnown(id)) continue;
      if (met.contains(id)) {
        if (!_files.has(id)) continue;
        outcome += await _files.on(
          id,
          (data) =>
              data.write((told) => _dropOthers(id, data, restoring, told)),
        );
        _quiet.remove(id);
        continue;
      }
      // Whole ones go with a backup of all of them.
      if (profile.isFirst ||
          restoring.profiles != null ||
          !restoring.kinds.contains(PortableKind.profile)) {
        continue;
      }
      final isOpen = id == _files.openId;
      if (!isOpen) await _profiles.erase(id);
      await _profiles.dropped(id, isTheirs: true);
      await _shared.noteGone(id, restoring.taking);
      _quiet.remove(id);
      outcome += MergeOutcome(removed: 1, isOpenProfileGone: isOpen);
    }
    return outcome;
  }

  /// Whether nobody has anything in the profile [id]: no row, no setting and no
  /// sign-in. Where the secure store doesn't answer, somebody may have.
  Future<bool> _isEmpty(String id) async {
    if (_settings.names.any((name) => ProfileNames.read(name).profile == id)) {
      return false;
    }
    if (!_files.has(id)) return true;
    return _files.on(id, (data) async {
      for (final table in PersonalTable.all) {
        if ((await table.behind(data.db, 0, most: 1)).isNotEmpty) return false;
      }
      final signIns = await _sealed.signIns(profile: id, data: data);
      return signIns.records.isEmpty && !signIns.isShort;
    });
  }
}

/// What a page has so far.
final class _Page {
  _Page({required this.scope, required this.most});

  final PortableScope scope;
  final int most;
  final List<PortableRecord> records = [];

  /// The profiles that are left out.
  final Set<String> isOut = {};
  bool isShort = false;

  int get room => most - records.length;
  bool get isFull => room <= 0;
}

/// How far a file has been read: on the way through everything, at the [place] of
/// a [stage], or past that, where the changes after the number [seq] are left.
final class _Place {
  const _Place({required this.seq, required this.stage, this.place = 0});
  const _Place.done(int seq) : this(seq: seq, stage: _end);

  /// One stage for each of [PersonalTable.all] from [tables] on.
  static const int shared = 0, keys = 1, extensionData = 2, tables = 3;
  static const int signIns = 10, deletions = 11, _end = 99;

  final int seq;
  final int stage;
  final int place;

  bool get isDone => stage == _end;

  _Place to(int place) => _Place(seq: seq, stage: stage, place: place);
  _Place get onward => stage == deletions
      ? _Place.done(seq)
      : _Place(seq: seq, stage: stage + 1);
}

/// Where a reading goes on: how far it came in each profile's file.
final class _Cursor {
  const _Cursor(this._places);

  factory _Cursor.parse(String? text) {
    if (text == null) return const _Cursor({});
    try {
      if (jsonDecode(text) case {
        'v': 1,
        'at': final Map<String, Object?> places,
      }) {
        return _Cursor({
          for (final MapEntry(key: id, :value) in places.entries)
            if (value case [final int seq, final int stage, final int place]
                when stage >= 0 &&
                    (stage <= _Place.deletions || stage == _Place._end))
              id: _Place(seq: seq, stage: stage, place: place),
        });
      }
    } on FormatException {
      // As one that nobody knows.
    }
    return const _Cursor({});
  }

  final Map<String, _Place> _places;

  _Place? operator [](String id) => _places[id];

  String get text => jsonEncode({
    'v': 1,
    'at': {
      for (final MapEntry(key: id, value: at) in _places.entries)
        id: [at.seq, at.stage, at.place],
    },
  });
}

/// Some records of a backup: rows of one profile's own, or anything else.
typedef _Part = ({String? profile, List<PortableRecord> records});

/// What is known of a backup while it is read.
final class _Restoring {
  _Restoring({
    required this.kinds,
    required this.profiles,
    required this.shut,
    required this.taking,
    required this.now,
    required this.extensionData,
  });

  final Set<PortableKind> kinds;
  final Set<String>? profiles;

  /// The profiles that have a PIN here which nobody has given: they stay as they
  /// are.
  final Set<String> shut;

  /// How it is taken in, and what the changes in the shared file get for a time.
  final Taking taking;

  /// The time by this device.
  final DateTime now;
  final ExtensionDataBackup extensionData;

  /// Whether anything is known of the profile [id]: not where the backup only names
  /// it, or it is locked here.
  bool isKnown(String id) => !leftOut.contains(id) && !shut.contains(id);

  /// Whether an undo goes through the profile [id], which needn't have been here
  /// before the backup.
  bool isMeant(String id) => isKnown(id) && (profiles?.contains(id) ?? true);

  /// The last number in each profile's file before the backup was written there.
  final Map<String, int> bases = {};

  /// The profiles that the backup has.
  final Set<String> met = {};

  /// The records of the profiles, where nobody wants those by themselves.
  final Map<String, PortableRecord> owners = {};

  /// The profiles that the backup hasn't, and says so.
  final Set<String> leftOut = {};

  /// Those among [shut] that the backup has something of.
  final Set<String> leftLocked = {};

  /// The keys of the records, by profile and kind, that no row could be made of:
  /// what is here of them isn't what the backup lacks.
  final Map<String, Map<PortableKind, Set<String>>> unread = {};

  /// What the backup has of everything that isn't a row of a profile's.
  final Set<(PortableKind, String?, String)> shared = {};

  /// The key that the extensions' values were encrypted with.
  String? valuesKey;

  /// [pages] without what nobody asked for, the rows of one profile after those
  /// of another.
  Stream<_Part> partsOf(Stream<List<PortableRecord>> pages) async* {
    await for (final page in pages) {
      final others = <PortableRecord>[];
      final rows = <String, List<PortableRecord>>{};
      for (final record in page) {
        valuesKey ??= SealedRecords.valuesKeyIn(record);
        final whose = record.kind == PortableKind.profile
            ? record.key
            : record.profile;
        if (record.isLeftOut) {
          leftOut.add(record.key);
          continue;
        }
        if (record.isDeleted ||
            !kinds.contains(record.kind) &&
                record.kind != PortableKind.profile ||
            whose != null &&
                (!ProfileNames.isId(whose) ||
                    !(profiles?.contains(whose) ?? true))) {
          continue;
        }
        if (shut.contains(whose)) {
          leftLocked.add(whose!);
          continue;
        }
        if (whose != null) met.add(whose);
        if (!kinds.contains(record.kind)) {
          owners[record.key] = record;
          continue;
        }
        if (record.kind.isPersonal) {
          (rows[whose!] ??= []).add(record);
        } else {
          shared.add(record.id);
          others.add(record);
        }
      }
      if (others.isNotEmpty) yield (profile: null, records: others);
      for (final MapEntry(:key, :value) in rows.entries) {
        yield (profile: key, records: value);
      }
    }
  }
}
