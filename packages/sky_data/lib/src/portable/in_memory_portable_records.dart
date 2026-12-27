import 'dart:async';

import 'package:collection/collection.dart';
import 'package:sky_core/sky_core.dart' show ExtensionId, ExtensionSystem;

import '../prefs/setting_homes.dart';
import '../profiles/profile.dart';
import '../stores/extension_records.dart' show ExtensionRepository;
import 'backup_note.dart';
import 'merge.dart';
import 'plain_addon_address.dart';
import 'portable_fields.dart';
import 'portable_record.dart';
import 'portable_records.dart';

/// [PortableRecords] over a map, for tests: two of them are two devices.
final class InMemoryPortableRecords implements PortableRecords {
  InMemoryPortableRecords({this.openProfile = Profile.firstId});

  /// The profile that is open on this device.
  String openProfile;

  final Map<_Id, _Kept> _all = {};

  /// The profiles whose lock the last backup has set, and those among them that are
  /// in use, or that other devices were told of.
  Set<String> _lockedByBackup = {};
  final Set<String> _used = {};
  final Set<String> _toldLocks = {};

  /// Those whose lock went when it was undone, with the time of the one before.
  final Map<String, int> _undone = {};

  /// Whether a sync has read or brought anything here yet, and whether the last
  /// backup, or its undo, broke off.
  bool _hasMetOthers = false;
  bool _isBroken = false;

  /// The last backup, and whether no other device has been told of it.
  String? _restore;
  int _restores = 0;
  bool _isUntold = false;

  /// Whether a sealed file comes without a sign-in ([PortablePage.isShort]).
  bool isShort = false;

  /// Somebody has given the PIN of [profile], as `ProfileStore.checkPin` notes.
  void open(String profile) => _used.add(profile);

  final StreamController<Set<PortableKind>> _changes =
      StreamController.broadcast();
  int _last = 0;

  /// Everything that is here, without the deletions and without what was undone.
  List<PortableRecord> get records => [
    for (final kept in _all.values)
      if (!kept.record.isDeleted && kept.record.kind != PortableKind.undone)
        kept.record,
  ];

  /// The same with the deletions, and whether another device has told of each.
  Iterable<(PortableRecord, {bool isMerged})> get words => [
    for (final kept in _all.values)
      (kept.record, isMerged: kept.isFromElsewhere),
  ];

  /// The id of the last backup that was taken in, or null once it is undone.
  String? get lastRestore => _restore;

  /// Changes something as a person on this device does, or deletes it for a
  /// [body] of null.
  void change(
    PortableKind kind,
    String key,
    Map<String, Object?>? body, {
    required DateTime at,
    String? profile,
  }) {
    if (kind == PortableKind.profile &&
        (body == null || body.containsKey(PortableFields.lock))) {
      _lockedByBackup.remove(key);
      _undone.remove(key);
    }
    _change(kind, key, body, at: at, profile: profile);
  }

  void _change(
    PortableKind kind,
    String key,
    Map<String, Object?>? body, {
    required DateTime at,
    String? profile,
  }) {
    _keep(
      PortableRecord(
        kind: kind,
        key: key,
        profile: profile,
        changedAtMs: at.millisecondsSinceEpoch,
        body: body,
      ),
    );
    if (kind == PortableKind.profile && body == null) _dropAllOf(key);
    _changes.add({kind});
  }

  void _keep(
    PortableRecord record, {
    bool isFromElsewhere = false,
    BackupNote? backup,
  }) => _all[record.id] = (
    record: record.by(backup?.restore),
    number: ++_last,
    isFromElsewhere: isFromElsewhere,
    backup: backup,
  );

  /// Gives what is at [id] another note, and leaves all else of it as it is.
  void _renote(_Id id, BackupNote? backup) => _all.update(
    id,
    (kept) => (
      record: kept.record.by(backup?.restore),
      number: kept.number,
      isFromElsewhere: kept.isFromElsewhere,
      backup: backup,
    ),
  );

  Pile _pileAt(_Id id) => switch (_all[id]) {
    _Kept(:final record, :final isFromElsewhere, :final backup) => Pile([
      Layer(
        atMs: record.changedAtMs,
        body: record.body,
        restore: backup?.restore,
        lacksFormer: backup?.lacksFormer ?? false,
        isMerged: isFromElsewhere,
      ),
      if (backup != null)
        for (final one in backup.under) one.heldTo(record.changedAtMs),
    ]),
    null => const Pile([]),
  };

  /// Keeps what stands in [pile] of the thing of [record], as [body] where there is
  /// one, or nothing where nothing does.
  void _set(PortableRecord record, Pile pile, {Map<String, Object?>? body}) {
    final top = pile.top;
    if (top == null) {
      _all.remove(record.id);
      return;
    }
    _keep(
      record.at(top.atMs, top.isDeleted ? null : body ?? top.body),
      isFromElsewhere: top.isMerged,
      backup: pile.note,
    );
  }

  void _dropAllOf(String profile) =>
      _all.removeWhere((id, _) => id.$2 == profile);

  @override
  Stream<Set<PortableKind>> get changes => _changes.stream;

  @override
  Future<PortablePage> read({
    required PortableScope scope,
    required DateTime now,
    String? after,
    int most = 500,
    Set<String> unlocked = const {},
  }) async {
    bool isLeftOut(PortableRecord record) =>
        scope != PortableScope.sync &&
        _hasPin(_whose(record)) &&
        !unlocked.contains(_whose(record));

    if (scope == PortableScope.sync) {
      _joinedAt = null;
      _meetOthers();
      _isUntold = false;
      _toldLocks.addAll(_lockedByBackup);
    }
    // As a sync puts a clock right that was ahead.
    final nowMs = now.millisecondsSinceEpoch;
    _all.updateAll(
      (_, kept) =>
          scope != PortableScope.sync || kept.record.changedAtMs <= nowMs
          ? kept
          : (
              record: kept.record.at(nowMs, kept.record.body),
              number: kept.number,
              isFromElsewhere: kept.isFromElsewhere,
              backup: kept.backup,
            ),
    );
    final known = RegExp(r'^(all|since):(\d+)$').firstMatch(after ?? '');
    final isSince = known?[1] == 'since';
    final from = int.tryParse(known?[2] ?? '') ?? 0;
    final waiting = [
      for (final kept in _all.values)
        if (kept.number > from &&
            !(isSince && kept.isFromElsewhere) &&
            !(kept.record.isDeleted && kept.record.changedAtMs <= 0))
          kept,
    ]..sort((a, b) => a.number.compareTo(b.number));
    final page = waiting.take(most).toList();
    final isLast = page.length == waiting.length;
    return PortablePage(
      records: [
        for (final kept in page)
          if (!isLeftOut(kept.record))
            ?_for(scope, kept.record)
          else if (kept.record.kind == PortableKind.profile)
            kept.record.at(0, const {PortableFields.leftOut: true}),
      ],
      next: isLast
          ? 'since:$_last'
          : '${isSince ? 'since' : 'all'}:${page.last.number}',
      isLast: isLast,
      isShort: isShort && scope == PortableScope.sealedFile,
    );
  }

  /// What was deleted here before the first sync was said of this device's own
  /// things alone. An undo still has to know what a backup has deleted.
  void _meetOthers() {
    if (_hasMetOthers) return;
    _hasMetOthers = true;
    for (final MapEntry(key: id, value: kept) in _all.entries.toList()) {
      if (kept.backup case final backup?) {
        _renote(id, backup.withoutOwnDeletion);
      }
      if (!kept.record.isDeleted || kept.isFromElsewhere) continue;
      _all.remove(id);
      if (kept.backup == null) continue;
      _keep(
        kept.record.at(0, null),
        isFromElsewhere: true,
        backup: kept.backup,
      );
    }
  }

  /// The id of the profile that [record] is, or belongs to.
  static String? _whose(PortableRecord record) =>
      record.kind == PortableKind.profile ? record.key : record.profile;

  bool _hasPin(String? profile) =>
      _all[(PortableKind.profile, null, profile ?? '')]
          ?.record
          .body?[PortableFields.lock] !=
      null;

  /// [record] as it goes to [scope], or null when it doesn't.
  static PortableRecord? _for(PortableScope scope, PortableRecord record) {
    if (!scope.holds(record.kind)) return null;
    if (scope != PortableScope.sync) record = record.by(null);
    if (record.kind == PortableKind.setting) {
      final travel = settingHomeOf(record.key).travel;
      final goes = switch (scope) {
        PortableScope.sync => travel == SettingTravel.everywhere,
        PortableScope.openFile =>
          travel == SettingTravel.everywhere || travel == SettingTravel.files,
        PortableScope.sealedFile => travel != SettingTravel.nowhere,
      };
      return goes ? record : null;
    }
    final body = record.body;
    return record.at(
      record.changedAtMs,
      body == null ? null : bodyFor(scope, body),
    );
  }

  /// The number of the last change before this device was about to join others.
  int? _joinedAt;

  @override
  Future<void> noteJoining() async => _joinedAt = _last;

  @override
  Future<void> noteNotJoined() async => _joinedAt = null;

  @override
  Future<void> noteLeft() async {
    for (final id in [..._all.keys]) {
      var pile = _pileAt(id);
      for (final layer in pile.layers) {
        if (layer.restore case final restore? when restore != _restore) {
          pile = pile.settle(restore);
        }
      }
      _renote(id, pile.note);
    }
  }

  (String, int)? _taken;

  @override
  Future<void> noteTaken(String device, int n) async => _taken = (device, n);

  @override
  Future<int> takenUpTo(String device) async => switch (_taken) {
    (final whose, final n) when whose == device => n,
    _ => 0,
  };

  // Every change here says its time by itself.
  @override
  Future<void> noteWaiting({DateTime? now}) async {}

  @override
  Future<void> noteJoiningOther() async {}

  @override
  Future<MergeOutcome> mergeIn(
    List<PortableRecord> records, {
    required DateTime now,
    Set<PortableId> setByOthers = const {},
  }) async {
    _meetOthers();
    for (final id in setByOthers) {
      final kept = _all[id];
      // What has come in since, or was changed here.
      if (kept == null || kept.number > (_joinedAt ?? 0)) continue;
      _all[id] = (
        record: kept.record.at(0, kept.record.body),
        number: kept.number,
        isFromElsewhere: false,
        backup: kept.backup,
      );
    }
    final nowMs = now.millisecondsSinceEpoch;
    var outcome = const MergeOutcome();
    for (final record in records) {
      if (record.kind != PortableKind.undone || _all.containsKey(record.id)) {
        continue;
      }
      outcome += _takeOut(
        Taking.backup(MergeWay.undo, record.key, nowMs: nowMs, tells: true),
      );
      _keep(record, isFromElsewhere: true);
    }
    return outcome +
        _merge([
          for (final record in records)
            if (record.kind != PortableKind.undone &&
                !_all.containsKey(_undoneOf(record.restore ?? '')))
              record,
        ], Taking.sync(nowMs: nowMs));
  }

  static _Id _undoneOf(String restore) => (PortableKind.undone, null, restore);

  /// Takes [records] in, as a sync does or, as "Keep and add", with what was deleted.
  /// A profile that has to be made is that of [owners].
  MergeOutcome _merge(
    List<PortableRecord> records,
    Taking taking, {
    Map<String, PortableRecord> owners = const {},
  }) {
    final nowMs = taking.nowMs;
    final brings = taking.way == MergeWay.keepAndAdd;
    var outcome = const MergeOutcome();
    for (final coming in [
      ...records.where((record) => record.kind == PortableKind.profile).toList()
        ..sort(
          (a, b) => a.winsOver(b, nowMs: nowMs)
              ? -1
              : b.winsOver(a, nowMs: nowMs)
              ? 1
              : 0,
        ),
      ...records.where((record) => record.kind != PortableKind.profile),
    ]) {
      final here = _all[coming.id]?.record;
      if (_isDeleted(coming.profile)) {
        outcome += const MergeOutcome(refused: 1);
        continue;
      }
      final before = _pileAt(coming.id);
      final after = meet(before, coming, taking);
      if (identical(after.top, before.top)) {
        outcome += const MergeOutcome(kept: 1);
        if (!identical(after, before)) _renote(coming.id, after.note);
        if (coming.kind == PortableKind.profile &&
            coming.body != null &&
            here?.body != null) {
          final body = _withNewerLock(
            here!,
            coming,
            here.body!,
            brings: brings,
          );
          final kept = _all[coming.id]!;
          if (brings &&
              !const DeepCollectionEquality().equals(body, here.body)) {
            // A lock of the backup's is its doing, too.
            _set(
              here,
              after.write(taking.restore, atMs: here.changedAtMs, body: body),
            );
            continue;
          }
          _all[coming.id] = (
            record: kept.record.at(here.changedAtMs, body),
            number: kept.number,
            isFromElsewhere: kept.isFromElsewhere,
            backup: kept.backup,
          );
        }
        continue;
      }
      if (coming case PortableRecord(:final profile?)
          when !_all.containsKey((PortableKind.profile, null, profile))) {
        final own =
            owners[profile] ??
            PortableRecord(
              kind: PortableKind.profile,
              key: profile,
              changedAtMs: 0,
              body: const {},
            );
        _keep(
          own,
          isFromElsewhere: !brings,
          backup: brings ? BackupNote(taking.restore) : null,
        );
      }
      _set(
        coming,
        after,
        body: switch ((here?.body, coming.body)) {
          (_, null) => null,
          (null, final body?) => body,
          (final before?, final body?) =>
            coming.kind == PortableKind.profile
                ? _withNewerLock(here!, coming, {
                    ...before,
                    ...body,
                  }, brings: brings)
                : brings
                ? {...before, ...body}
                : withUntold(before, body),
        },
      );
      if (coming.kind == PortableKind.profile && coming.isDeleted) {
        _dropAllOf(coming.key);
      }
      outcome += _told(coming, here);
    }
    return outcome;
  }

  /// [body] with the newer one of the two profiles' locks, whichever of the records
  /// is newer.
  Map<String, Object?> _withNewerLock(
    PortableRecord here,
    PortableRecord coming,
    Map<String, Object?> body, {
    required bool brings,
  }) {
    final isTheirs =
        coming.body!.containsKey(PortableFields.lock) &&
        _lockedAt(coming) > _lockedAt(here);
    if (!brings && (isTheirs || coming.body![PortableFields.lock] != null)) {
      // Another device's word, which no undo of a backup here takes back.
      _lockedByBackup.remove(coming.key);
      _undone.remove(coming.key);
    }
    final from = isTheirs ? coming.body! : here.body!;
    return {
      for (final MapEntry(:key, :value) in body.entries)
        if (!_lockFields.contains(key)) key: value,
      for (final key in _lockFields)
        if (from.containsKey(key)) key: from[key],
    };
  }

  static const Set<String> _lockFields = {
    PortableFields.lock,
    PortableFields.lockedAt,
  };

  /// When the lock of the profile [record] was set or taken away, 0 for never.
  static int _lockedAt(PortableRecord record) =>
      switch (record.body?[PortableFields.lockedAt]) {
        final int at => at,
        _ =>
          record.body?.containsKey(PortableFields.lock) ?? false
              ? record.changedAtMs
              : 0,
      };

  /// A time that is later than every other one.
  static const int _never = 8640000000000000;

  bool _isDeleted(String? profile) =>
      _all[(PortableKind.profile, null, profile ?? '')]?.record.isDeleted ??
      false;

  /// What became of the thing that [coming] is about, now that it is taken in;
  /// before that there was [here].
  MergeOutcome _told(PortableRecord coming, PortableRecord? here) {
    final wasThere = here != null && !here.isDeleted;
    final isGone = coming.isDeleted;
    final isSame = const DeepCollectionEquality().equals(
      here?.body,
      _all[coming.id]?.record.body,
    );
    final isRepository = coming.kind == PortableKind.repository;
    final body = coming.body;
    final wanted =
        coming.kind == PortableKind.extension &&
            !wasThere &&
            body?[PortableFields.isInstalled] == true
        ? _extensionAt(coming.key)
        : null;
    return MergeOutcome(
      added: {if (!isGone && !wasThere) coming.kind: 1},
      changed: !isGone && wasThere && !isSame ? 1 : 0,
      removed: isGone && wasThere ? 1 : 0,
      kept: isGone && !wasThere || !isGone && wasThere && isSame ? 1 : 0,
      haveRepositoriesChanged: isRepository,
      addonsWithoutAddress: {
        if (isRepository && body != null && _isWithoutAddress(body))
          '${body[PortableFields.name] ?? ''}',
      },
      haveSecretsChanged: const {
        PortableKind.secret,
        PortableKind.extensionData,
      }.contains(coming.kind),
      wantedExtensions: {?wanted},
      wantedFrom: {?wanted: ?PortableFields.originIn(body!)},
      isOpenProfileGone:
          isGone &&
          coming.kind == PortableKind.profile &&
          coming.key == openProfile,
    );
  }

  /// Whether [body], of a place that extensions come from, says that it is in use
  /// and not where it is.
  static bool _isWithoutAddress(Map<String, Object?> body) =>
      body[PortableFields.system] == ExtensionSystem.stremio.name
      ? !body.containsKey(PortableFields.addonAddress)
      : body['state'] == ExtensionRepository.activeState &&
            !body.containsKey(PortableFields.address);

  static ExtensionId? _extensionAt(String key) {
    final split = key.indexOf(':');
    if (split < 0) return null;
    final system = ExtensionSystem.values.asNameMap()[key.substring(0, split)];
    return system == null
        ? null
        : ExtensionId(system, key.substring(split + 1));
  }

  @override
  Future<Set<String>> lockedByBackup() async =>
      _lockedByBackup.difference(_used).difference(_toldLocks);

  @override
  Future<MergeOutcome> restore(
    Stream<List<PortableRecord>> records, {
    required Set<PortableKind> kinds,
    required bool replaces,
    required DateTime now,
    Set<String>? profiles,
    bool isUndo = false,
    // A sign-in is a change like any other here.
    Set<String> signedIn = const {},
  }) async {
    if (!isUndo && !_isBroken) {
      _lockedByBackup = {};
      _used.clear();
      _toldLocks.clear();
      _settle(tells: false);
      _restore = '${++_restores}'.padLeft(8, '0') + _name;
      _isUntold = true;
    }
    _isBroken = true;
    final nowMs = now.millisecondsSinceEpoch;
    final taking = Taking.backup(
      isUndo
          ? MergeWay.undo
          : replaces
          ? MergeWay.replace
          : MergeWay.keepAndAdd,
      _restore ?? '',
      nowMs: nowMs,
      tells: isUndo && _restore != null && !_isUntold,
    );
    final byBackup = await lockedByBackup();
    final shut = {
      for (final here in this.records)
        if (here.kind == PortableKind.profile &&
            _hasPin(here.key) &&
            !(profiles?.contains(here.key) ?? false) &&
            !(isUndo && byBackup.contains(here.key)))
          here.key,
    };
    final leftOut = <String>{};
    final leftLocked = <String>{};
    final owners = <String, PortableRecord>{};
    final met = <String>{};
    bool isReached(String profile) =>
        (profiles?.contains(profile) ?? true) &&
        !shut.contains(profile) &&
        !leftOut.contains(profile);
    bool isMeant(PortableRecord record) =>
        kinds.contains(record.kind) &&
        switch (_whose(record)) {
          final whose? => isReached(whose),
          null => true,
        };

    final coming = <PortableRecord>[];
    await for (final page in records) {
      for (final record in page) {
        if (record.isLeftOut) {
          leftOut.add(record.key);
        } else if (shut.contains(_whose(record))) {
          leftLocked.add(_whose(record)!);
        } else if (!record.isDeleted) {
          met.add(_whose(record) ?? '');
          if (isMeant(record)) {
            coming.add(_withLock(record, now, isUndo: isUndo));
          } else if (record.kind == PortableKind.profile) {
            owners[record.key] = record;
          }
        }
      }
    }
    // They count where something of theirs is wanted.
    owners.removeWhere(
      (id, _) => !coming.any((record) => record.profile == id),
    );
    for (final MapEntry(key: id, value: owner) in owners.entries.toList()) {
      final own = owners[id] = _withLock(owner, now, isUndo: isUndo);
      final here = _all[own.id]?.record;
      if (here == null || here.isDeleted) continue;
      owners.remove(id);
      final lock = {
        for (final MapEntry(:key, :value) in own.body!.entries)
          if (_lockFields.contains(key)) key: value,
      };
      if (lock.isEmpty) continue;
      final pile = _pileAt(own.id);
      final body = {...here.body!, ...lock};
      _set(
        here,
        !isUndo
            ? pile.write(taking.restore, atMs: nowMs, body: body)
            : pile.has(taking.restore)
            ? pile.without(
                taking.restore,
                tells: taking.tells,
                former: Layer.of(own, nowMs: nowMs),
              )
            : Pile([Layer(atMs: nowMs, body: body)]),
        body: body,
      );
    }
    final outcome = isUndo
        ? _undo(coming, taking, isMeant: isMeant, isReached: isReached)
        : replaces
        ? _replace(
            coming,
            taking,
            isMeant: isMeant,
            owners: owners,
            // The backup says nothing of these, nor of a profile that is named and
            // that it hasn't.
            isKept: (here) {
              final whose = _whose(here);
              return const {
                    PortableKind.secret,
                    PortableKind.extension,
                    PortableKind.extensionData,
                  }.contains(here.kind) ||
                  here.kind == PortableKind.setting &&
                      _for(PortableScope.openFile, here) == null ||
                  whose != null && profiles != null && !met.contains(whose);
            },
          )
        : _merge(coming, taking, owners: owners);
    _changes.add({for (final record in coming) record.kind});
    _isBroken = false;
    return outcome + MergeOutcome(leftLocked: leftLocked);
  }

  /// What tells the restores of this one from those of others.
  late final String _name = identityHashCode(this)
      .toRadixString(16)
      .padLeft(8, '0')
      .substring(0, 8);

  /// The last backup can't be undone any more, or was: what it has written and is
  /// left stands by itself, and is told once more if that [tells].
  void _settle({required bool tells}) {
    final restore = _restore;
    if (restore == null) return;
    for (final id in [..._all.keys]) {
      final before = _pileAt(id);
      if (!before.has(restore)) continue;
      final after = before.settle(restore);
      final kept = _all[id]!;
      tells && kept.backup?.restore == restore
          ? _set(kept.record, after, body: kept.record.body)
          : _renote(id, after.note);
    }
    _restore = null;
  }

  /// "Replace": what is [coming] stands, and all else goes that [isMeant] and not
  /// [isKept]. A profile that has to be made is that of [owners].
  MergeOutcome _replace(
    List<PortableRecord> coming,
    Taking taking, {
    required bool Function(PortableRecord) isMeant,
    required bool Function(PortableRecord) isKept,
    required Map<String, PortableRecord> owners,
  }) {
    final Taking(:nowMs, :restore) = taking;
    final stays = {for (final record in coming) record.id};
    var outcome = const MergeOutcome();
    for (final here in records) {
      if (!isMeant(here) ||
          stays.contains(here.id) ||
          here.id == _firstProfile ||
          isKept(here)) {
        continue;
      }
      _set(here, _pileAt(here.id).write(restore, atMs: nowMs, body: null));
      if (here.kind == PortableKind.profile) _dropAllOf(here.key);
      outcome += _told(here.at(nowMs, null), here);
    }
    for (final record in coming) {
      final here = _all[record.id]?.record;
      _set(
        record,
        _pileAt(
          record.id,
        ).write(restore, atMs: nowMs, body: {...?here?.body, ...record.body!}),
      );
      outcome += _told(record, here);
    }
    for (final MapEntry(key: id, value: owner) in owners.entries) {
      final own = (PortableKind.profile, null, id);
      if (!_all.containsKey(own) && _all.keys.any((key) => key.$2 == id)) {
        _keep(owner, backup: BackupNote(restore));
      }
    }
    return outcome;
  }

  /// Puts back [before], where the backup was and nobody has touched it since, and
  /// takes away what the backup alone had, of what [isMeant].
  MergeOutcome _undo(
    List<PortableRecord> before,
    Taking taking, {
    required bool Function(PortableRecord) isMeant,
    required bool Function(String profile) isReached,
  }) {
    var outcome = const MergeOutcome();
    // Before all that comes back, as the others have to hear it.
    if (taking.tells) {
      _keep(
        PortableRecord(
          kind: PortableKind.undone,
          key: taking.restore,
          changedAtMs: taking.nowMs,
          body: const {},
        ),
      );
    }
    // The profiles that come back with all that was theirs.
    final anew = <String>{};
    bool isProfile(PortableRecord record) =>
        record.kind == PortableKind.profile;
    for (final record in [
      ...before.where(isProfile),
      ...before.whereNot(isProfile),
    ]) {
      final kept = _all[record.id]?.record;
      final now = _pileAt(record.id);
      final after = _isDeleted(record.profile)
          ? now
          : meet(now, record, taking, isAnew: anew.contains(record.profile));
      if (identical(after.top, now.top)) {
        if (!identical(after, now)) _renote(record.id, after.note);
        outcome += const MergeOutcome(kept: 1);
        continue;
      }
      if (isProfile(record) && kept!.isDeleted) anew.add(record.key);
      _set(
        record,
        after,
        body: switch (after.top?.body) {
          final body? => {...?kept?.body, ...withUntold(record.body, body)},
          null => null,
        },
      );
      outcome += _told(record, kept);
    }
    outcome += _takeOut(taking, isMeant: isMeant, isReached: isReached);
    _settle(tells: taking.tells);
    return outcome;
  }

  /// Takes what the backup of [taking] has written, which is undone, out of
  /// everything here, or of what [isMeant] where this device undoes it.
  MergeOutcome _takeOut(
    Taking taking, {
    bool Function(PortableRecord)? isMeant,
    bool Function(String profile)? isReached,
  }) {
    var outcome = const MergeOutcome();
    bool isProfile(PortableRecord record) =>
        record.kind == PortableKind.profile;
    // A profile goes last, once nobody has anything in it.
    for (final MapEntry(key: id, value: _Kept(:record))
        in _all.entries.toList().sortedBy<num>(
          (entry) => isProfile(entry.value.record) ? 1 : 0,
        )) {
      final before = _pileAt(id);
      if (!before.has(taking.restore) ||
          !(isProfile(record)
              ? isReached?.call(record.key) ?? true
              : isMeant?.call(record) ?? true)) {
        continue;
      }
      final after = before.without(taking.restore, tells: taking.tells);
      if (identical(after.top, before.top)) {
        _renote(id, after.note);
        continue;
      }
      final body = after.top?.body;
      final isGone = body == null && !record.isDeleted;
      if (isGone &&
          isProfile(record) &&
          (id == _firstProfile ||
              records.any((other) => other.profile == record.key))) {
        _set(
          record,
          Pile([Layer(atMs: record.changedAtMs, body: record.body)]),
        );
        continue;
      }
      _set(
        record,
        after,
        body: body == null ? null : {...?record.body, ...body},
      );
      if (isGone && isProfile(record)) {
        _dropAllOf(record.key);
        _lockedByBackup.remove(record.key);
      }
      if (isGone) outcome += _told(record.at(taking.nowMs, null), record);
    }
    return outcome;
  }

  static const _Id _firstProfile = (
    PortableKind.profile,
    null,
    Profile.firstId,
  );

  /// [record] of a backup with the lock that stands afterwards: no backup takes one
  /// away, puts another in its place or brings back one that was taken away since,
  /// and undone it takes back its own alone. A profile that isn't here gets its
  /// own.
  PortableRecord _withLock(
    PortableRecord record,
    DateTime now, {
    required bool isUndo,
  }) {
    final body = record.body!;
    if (record.kind != PortableKind.profile ||
        !body.containsKey(PortableFields.lock)) {
      return record;
    }
    final id = record.key;
    final here = _all[(PortableKind.profile, null, id)]?.record;
    final isNew = here == null || here.isDeleted;
    final hasLock = body[PortableFields.lock] != null;
    final isTold = isUndo && _toldLocks.contains(id);
    final isAgain =
        !isNew &&
        !isUndo &&
        hasLock &&
        _lockedAt(record) > (_undone[id] ?? _never);
    final isTaken =
        isNew ||
        (isUndo
            ? _lockedByBackup.contains(id)
            : !_hasPin(id) &&
                  hasLock &&
                  (isAgain || _lockedAt(record) > _lockedAt(here)));
    if (isTaken) {
      _undone.remove(id);
      if (isUndo) {
        _lockedByBackup.remove(id);
        if (!hasLock && isTold) _undone[id] = _lockedAt(record);
      } else if (hasLock) {
        _lockedByBackup.add(id);
      }
    }
    if (isTaken && !isNew && (isTold || isAgain)) {
      return record.at(record.changedAtMs, {
        ...body,
        PortableFields.lockedAt: now.millisecondsSinceEpoch,
      });
    }
    return isTaken
        ? record
        : record.at(record.changedAtMs, {
            for (final MapEntry(:key, :value) in body.entries)
              if (key != PortableFields.lock && key != PortableFields.lockedAt)
                key: value,
          });
  }
}

typedef _Id = (PortableKind, String?, String);

typedef _Kept = ({
  PortableRecord record,
  int number,
  bool isFromElsewhere,
  BackupNote? backup,
});
