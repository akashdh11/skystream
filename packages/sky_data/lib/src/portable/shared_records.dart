import 'dart:convert' show utf8;

import 'package:collection/collection.dart';
import 'package:crypto/crypto.dart' show sha256;
import 'package:drift/drift.dart' show Value, Variable;
import 'package:sky_core/sky_core.dart' show ExtensionId, ExtensionSystem;

import '../db/app_database.dart';
import '../extensions/removed_address.dart';
import '../prefs/pref_key.dart';
import '../prefs/pref_keys.dart';
import '../prefs/preferences.dart';
import '../prefs/setting_homes.dart';
import '../profiles/drift_profile_store.dart';
import '../profiles/pin_lock.dart';
import '../profiles/profile.dart';
import '../profiles/profile_names.dart';
import '../stores/extension_data_backup.dart';
import '../stores/extension_plugin_store.dart';
import '../stores/extension_records.dart';
import '../stores/extension_repository_store.dart';
import 'backup_note.dart';
import 'change_log.dart';
import 'merge.dart';
import 'plain_addon_address.dart';
import 'portable_fields.dart';
import 'portable_record.dart';
import 'portable_records.dart';

/// What lies in the shared database and in the settings, as records: the
/// profiles, the settings of all of them, the repositories and the extensions.
///
/// **Nobody notes the change of a setting, a repository or an extension as it is
/// made:** they are written at a hundred places. [look] finds out what has changed
/// since the last time, by a hash of what each one was then (`ChangeMarks.seen`),
/// and stamps it with the time of the look.
final class SharedRecords {
  SharedRecords({
    required this._db,
    required this._settings,
    required this._profiles,
    required this._repositories,
    required this._plugins,
  });

  /// The kinds that [look] is for.
  static const Set<PortableKind> looked = {
    PortableKind.setting,
    PortableKind.repository,
    PortableKind.extension,
  };

  final AppDatabase _db;
  final Preferences _settings;
  final DriftProfileStore _profiles;
  final ExtensionRepositoryStore _repositories;
  final ExtensionPluginStore _plugins;

  late final ChangeLog _log = ChangeLog.of(_db);

  static const String _value = 'value';
  static const String _removed = 'removed';

  // --- What is here ---

  /// Everything of [kind] that goes to [scope] or, without one, everything that a
  /// sync has, by the key of its mark; [withKeys] also the settings whose value
  /// stays here because a key may stand in it.
  Future<Map<String, PortableRecord>> _here(
    PortableKind kind, {
    PortableScope scope = PortableScope.sync,
    bool withKeys = false,
  }) async {
    final marks = await _log.all(kind);
    final isSync = scope == PortableScope.sync;
    final bodies = switch (kind) {
      PortableKind.undone => {
        for (final name in marks.keys) name: const <String, Object?>{},
      },
      PortableKind.profile => await _profileBodies(),
      PortableKind.setting => await _settingBodies(
        scope,
        withKeys: withKeys || scope == PortableScope.sealedFile,
      ),
      PortableKind.repository => await _repositoryBodies(),
      _ => await _extensionBodies(),
    };
    return {
      for (final MapEntry(key: name, value: body) in bodies.entries)
        name: _recordOf(
          kind,
          name,
          _timeOf(marks[name]),
          body,
        ).by(isSync ? _restoreOf(marks[name]) : null),
    };
  }

  static int _timeOf(ChangeMark? mark) =>
      mark == null || mark.isDeleted ? 0 : mark.atMs;

  /// The restore that has made what is here so.
  static String? _restoreOf(ChangeMark? mark) =>
      mark == null || mark.isDeleted ? null : mark.backup?.restore;

  /// The record of what is marked as [name], which for a setting is the name it
  /// is stored under.
  static PortableRecord _recordOf(
    PortableKind kind,
    String name,
    int atMs,
    Map<String, Object?>? body,
  ) {
    if (kind != PortableKind.setting) {
      return PortableRecord(
        kind: kind,
        key: name,
        changedAtMs: atMs,
        body: body,
      );
    }
    final own = ProfileNames.read(name);
    return PortableRecord(
      kind: kind,
      key: own.name,
      profile: settingHomeOf(own.name).isPersonal ? own.profile : null,
      changedAtMs: atMs,
      body: body,
    );
  }

  Future<Map<String, Map<String, Object?>>> _profileBodies() async => {
    for (final profile in await _profiles.list())
      profile.id: {
        PortableFields.name: profile.name,
        PortableFields.picture: profile.picture,
        PortableFields.position: profile.position,
        PortableFields.lock: (await _profiles.lockOf(profile.id))?.toJson(),
        PortableFields.lockedAt: await _log.lockedAtMs(profile.id),
      },
  };

  static bool _goes(String name, PortableScope scope) => switch (scope) {
    PortableScope.sync =>
      settingHomeOf(name).travel == SettingTravel.everywhere,
    PortableScope.openFile => const {
      SettingTravel.everywhere,
      SettingTravel.files,
    }.contains(settingHomeOf(name).travel),
    PortableScope.sealedFile =>
      settingHomeOf(name).travel != SettingTravel.nowhere,
  };

  /// Those of a profile that is gone stay out: they go as soon as its file is let
  /// go.
  Future<Map<String, Map<String, Object?>>> _settingBodies(
    PortableScope scope, {
    required bool withKeys,
  }) async {
    final there = {for (final profile in await _profiles.list()) profile.id};
    return {
      for (final stored in _settings.names)
        if (ProfileNames.read(stored) case (:final profile, :final name)
            when there.contains(profile) && _goes(name, scope))
          if (_settings.peekRaw(stored) case final value?
              when withKeys || !_mayHoldKey(name, value))
            stored: {_value: value},
    };
  }

  /// Whether the setting called [name] is an address of a site that somebody typed
  /// with something of their own in it.
  static bool _mayHoldKey(String name, Object? value) =>
      name.startsWith(PrefKeys.customBaseUrlPrefix) &&
      value is String &&
      value.trim().isNotEmpty &&
      !isPlainRepositoryAddress(value);

  Future<Map<String, Map<String, Object?>>> _repositoryBodies() async => {
    for (final system in ExtensionSystem.values)
      for (final row in await _repositories.list(system))
        repositoryKeyOf(row): _repositoryBody(row),
  };

  /// What stands for the address of [row] in a record's key: a hash of it.
  static String repositoryKeyOf(ExtensionRepository row) =>
      '${row.system.name}:${removedKeyOf(row.url)}';

  static Map<String, Object?> _repositoryBody(ExtensionRepository row) {
    final isActive = row.state == ExtensionRepository.activeState;
    final isAddon = row.system == ExtensionSystem.stremio;
    return {
      PortableFields.system: row.system.name,
      'kind': row.kind,
      'state': row.state,
      PortableFields.position: row.position,
      'enabled': row.enabled,
      'addedAt': row.addedAt.millisecondsSinceEpoch,
      if (isActive) PortableFields.name: row.name,
      if (isActive)
        isAddon ? PortableFields.addonAddress : PortableFields.address: row.url,
      // What stands for the address, which a later one is known by.
      if (!isActive) _removed: removedAddressOf(row.url),
    };
  }

  /// The extensions that are installed, carry a choice of a person's, or did once.
  /// A Stremio add-on is a repository: its id is its address.
  Future<Map<String, Map<String, Object?>>> _extensionBodies() async => {
    for (final row
        in await _db
            .customSelect(
              'SELECT system, package_name, name, installed_version, enabled, '
              'pinned, custom_base_url, repository_url '
              'FROM extension_plugins p '
              'WHERE system <> ?1 AND (installed_version IS NOT NULL '
              'OR NOT enabled OR pinned OR custom_base_url IS NOT NULL '
              'OR EXISTS (SELECT 1 FROM change_marks m WHERE m.kind = ?2 '
              "AND m.\"key\" = p.system || ':' || p.package_name)) "
              'ORDER BY system, package_name',
              variables: [
                Variable.withString(ExtensionSystem.stremio.name),
                Variable.withString(PortableKind.extension.name),
              ],
            )
            .get())
      '${row.data['system']}:${row.data['package_name']}': {
        PortableFields.system: row.data['system'],
        PortableFields.name: row.data['name'],
        PortableFields.isInstalled: row.data['installed_version'] != null,
        'enabled': row.data['enabled'] == 1,
        'pinned': row.data['pinned'] == 1,
        PortableFields.baseAddress: row.data['custom_base_url'],
        if (row.data['repository_url'] case final String address
            when address.trim().isNotEmpty)
          PortableFields.origin: removedKeyOf(address),
      },
  };

  /// A hash of what a person has changed in [body]. The name of a repository or an
  /// extension is its own, and each device reads it by itself. An update may bring
  /// an extension from another repository without anybody's doing.
  static String _hashOf(Map<String, Object?> body) {
    final changed = {...body}
      ..remove(PortableFields.name)
      ..remove(PortableFields.origin);
    return '${sha256.convert(utf8.encode(PortableRecord.textOf(changed)))}';
  }

  // --- Looking ---

  /// Whether nothing of an extension has changed but that it is installed or no
  /// longer is: [body], where [seen] stands for what it was.
  static bool _isOnlyInstalled(Map<String, Object?> body, String? seen) {
    final other = {
      ...body,
      PortableFields.isInstalled: body[PortableFields.isInstalled] != true,
    };
    return body.containsKey(PortableFields.isInstalled) &&
        _hashOf(other) == seen;
  }

  /// Whether somebody has chosen anything for the extension of [body].
  static bool _hasChoice(Map<String, Object?> body) =>
      body['enabled'] != true ||
      body['pinned'] == true ||
      body[PortableFields.baseAddress] != null;

  /// Leaves what somebody has changed or taken away since [restore], the last
  /// backup, out of its undo. Once a sync has read everything, [look] does that by
  /// itself.
  Future<void> leaveTouched(String restore) async {
    for (final kind in looked) {
      final marks = await _log.byBackup(kind, restore);
      if (marks.isEmpty) continue;
      final here = await _here(kind, withKeys: true);
      await _log.renote(kind, {
        for (final MapEntry(key: name, value: mark) in marks.entries)
          if (switch (here[name]?.body) {
            final body? =>
              _hashOf(body) != mark.seen && !_isOnlyInstalled(body, mark.seen),
            null => !mark.isDeleted,
          })
            name: null,
      });
    }
  }

  /// Stamps what has changed since the last look, all of it at the first one, and
  /// answers the kinds of it. With [sinceJoining] only what was changed since this
  /// device was about to join others ([noteJoining]).
  Future<Set<PortableKind>> look({bool sinceJoining = false}) async {
    final kinds = <PortableKind>{};
    for (final kind in looked) {
      // One that stays here was changed all the same: it has its time, and it isn't
      // gone.
      final here = await _here(kind, withKeys: true);
      final marks = await _log.all(kind);
      final changed = sinceJoining
          ? _changedOf(kind, here, await _log.hereAtJoining(kind))
          : null;
      final gone = [
        for (final name in changed ?? marks.keys)
          if (!(marks[name]?.isDeleted ?? false) && !here.containsKey(name))
            name,
      ];
      final isExtension = kind == PortableKind.extension;
      final found = {
        for (final MapEntry(key: name, value: record) in here.entries)
          if (_hashOf(record.body!) case final seen
              when seen != marks[name]?.seen &&
                  (changed?.contains(name) ?? true))
            name: seen,
        // The row of an extension goes with its last trace here. That says
        // nothing about other devices.
        if (!isExtension)
          for (final name in gone) name: null,
      };
      if (found.isNotEmpty) kinds.add(kind);
      if (found.isEmpty && gone.isEmpty) continue;
      await _db.transaction(() async {
        await _log.found(
          kind,
          found,
          // The app installs by itself what a backup brings.
          notes: {
            if (isExtension)
              for (final name in found.keys)
                if (marks[name] case ChangeMark(:final backup?, :final seen)
                    when _isOnlyInstalled(here[name]!.body!, seen))
                  name: backup,
          },
        );
        if (isExtension) await _log.dropped(kind, gone);
      });
    }
    return kinds;
  }

  // --- Joining others ---

  /// This device is about to come into the sync of others, and has these things now.
  Future<void> noteJoining() async => _log.noteJoining({
    for (final kind in looked)
      kind: {
        for (final MapEntry(key: name, value: record) in (await _here(
          kind,
          withKeys: true,
        )).entries)
          name: _hashOf(record.body!),
      },
  });

  /// What is here of [ids] has no time any more, unless it came from those that this
  /// device joins, or somebody has changed it here since [noteJoining]. What another
  /// sync has brought before gives way too. Such a change is moved by [offMs], once:
  /// that is how much the clock is behind that it was stamped by.
  Future<void> giveWay(Set<PortableId> ids, {required int offMs}) async {
    final timed = await _log.timedUpTo();
    for (final kind in looked) {
      final here = await _here(kind, withKeys: true);
      final before = await _log.hereAtJoining(kind);
      final changed = _changedOf(kind, here, before);
      await _log.write(kind, [
        for (final MapEntry(key: name, value: mark) in (await _log.all(
          kind,
        )).entries)
          if (mark.atMs > 0)
            if (changed.contains(name) && !mark.isMerged
                    ? mark.atMs + (mark.seq > timed ? offMs : 0)
                    : ids.contains(_recordOf(kind, name, 0, null).id) &&
                          !(before[name]?.isTheirs ?? false)
                    ? 0
                    : mark.atMs
                case final atMs when atMs != mark.atMs)
              (
                key: name,
                atMs: atMs,
                isDeleted: mark.isDeleted,
                // Whoever has it from others still wants an extension of theirs.
                isMerged: mark.isMerged,
                seen: mark.seen,
                backup: mark.backup,
              ),
      ]);
    }
    await _log.noteTimed();
  }

  /// The names of what is another thing [here] than [before], when this device was
  /// about to join. The app installs by itself what others have.
  static Set<String> _changedOf(
    PortableKind kind,
    Map<String, PortableRecord> here,
    Map<String, ({String? seen, bool isTheirs})> before,
  ) => {
    for (final MapEntry(key: name, value: record) in here.entries)
      if ((record.body!, before[name]?.seen) case (final body, final seen)
          when _hashOf(body) != seen &&
              !(kind == PortableKind.extension &&
                  (_isOnlyInstalled(body, seen) ||
                      seen == null && !_hasChoice(body))))
        name,
    for (final MapEntry(key: name, value: (:seen, isTheirs: _))
        in before.entries)
      if (seen != null && !here.containsKey(name)) name,
  };

  /// What the merge of [records] has written came from the others: whoever changes
  /// it from then on, even before all of them were in, is somebody here.
  Future<void> noteCameIn(Iterable<PortableRecord> records) async {
    for (final MapEntry(key: kind, value: some)
        in records.groupListsBy((record) => record.kind).entries) {
      final marks = await _log.marksOf(kind, some.map(_nameOf));
      await _log.noteCameIn(kind, {
        for (final MapEntry(key: name, value: mark) in marks.entries)
          if (mark.isMerged) name: mark.seen,
      });
    }
  }

  /// What the thing of [record] is marked as.
  static String _nameOf(PortableRecord record) =>
      record.kind == PortableKind.setting && record.profile != null
      ? ProfileNames.own(record.profile!, record.key)
      : record.key;

  // --- Reading ---

  /// Everything that goes to [scope], in the same order each time.
  Future<List<PortableRecord>> all(PortableScope scope) async => [
    for (final kind in [
      if (scope.holds(PortableKind.undone)) PortableKind.undone,
      PortableKind.profile,
      PortableKind.repository,
      PortableKind.extension,
      PortableKind.setting,
    ])
      ...(await _here(kind, scope: scope)).entries
          .sorted((a, b) => a.key.compareTo(b.key))
          .map((entry) => entry.value),
  ];

  /// The records of [marks], which are changes of [kind].
  Future<List<PortableRecord>> of(
    PortableKind kind,
    List<ChangeMarkRow> marks,
  ) async {
    if (marks.isEmpty) return const [];
    final here = await _here(kind);
    return [
      for (final mark in marks)
        if (here[mark.key] case final record?)
          record
        else if (mark.deleted)
          _recordOf(
            kind,
            mark.key,
            mark.changedAtMs,
            null,
          ).by(ChangeLog.restoreOf(mark)),
    ];
  }

  // --- Taking in ---

  /// Takes [records] in that are of the kinds of this class. [profiles] are those
  /// that are there, which one has to be for a setting of its own.
  Future<MergeOutcome> take(
    List<PortableRecord> records,
    Taking taking, {
    required Set<String> profiles,
  }) async {
    var outcome = const MergeOutcome();
    final isUndo = taking.isUndo;
    final anew = isUndo ? await _log.madeAnew() : const <String>{};
    final kept = isUndo ? await _log.keptByBackup(PortableKind.setting) : null;
    final plugins = <String>{};
    for (final record in records) {
      outcome += switch (record.kind) {
        PortableKind.setting => await _takeSetting(
          record,
          taking,
          profiles: profiles,
          isAnew: anew.contains(record.profile),
          kept: kept,
        ),
        PortableKind.repository => await _takeRepository(record, taking),
        PortableKind.extension
            when plugins.add(record.key) || taking.way == MergeWay.sync =>
          await _takeExtension(record, taking),
        _ => const MergeOutcome(kept: 1),
      };
    }
    return outcome;
  }

  static const MergeOutcome _refused = MergeOutcome(refused: 1);
  static const MergeOutcome _kept = MergeOutcome(kept: 1);

  /// What becomes of the thing marked as [name], of which there is [body], when
  /// [coming] meets it ([meet]), or when nothing does, for one that an undo takes
  /// out. Null where that stays as it is; what lies under it is noted then.
  Future<_Meeting?> _meeting(
    PortableKind kind,
    String name,
    Map<String, Object?>? body,
    PortableRecord? coming,
    Taking taking, {
    bool isAnew = false,
    bool isGone = false,
  }) async {
    final mark = (await _log.marksOf(kind, [name]))[name];
    final before = pileOf(mark, body, rowAtMs: 0);
    final after = coming == null
        ? before.without(taking.restore, tells: taking.tells)
        : meet(before, coming, taking, isAnew: isAnew, isGone: isGone);
    if (identical(after, before)) return null;
    final top = after.top;
    if (top != null && identical(top, before.top)) {
      await _log.renote(kind, {name: after.note});
      return null;
    }
    return (
      pile: after,
      mark: mark,
      // The one from the file has what no other device was told.
      body: switch (top?.body) {
        final body? when taking.isUndo => withUntold(coming?.body, body),
        final body => body,
      },
    );
  }

  /// Notes that what is marked as [name] is [body] now, or gone, as [pile] says.
  Future<void> _note(
    PortableKind kind,
    String name,
    Pile pile,
    Map<String, Object?>? body,
  ) async {
    final top = pile.top;
    // Nobody had looked at it before the backup that is undone, and it had no time.
    final isUnseen =
        top == null ||
        top.atMs <= 0 &&
            !top.isMerged &&
            top.restore == null &&
            !await _log.wasRead();
    if (isUnseen) return _log.dropped(kind, [name]);
    await _log.write(kind, [
      (
        key: name,
        atMs: top.atMs,
        isDeleted: body == null,
        isMerged: top.isMerged,
        seen: body == null ? null : _hashOf(body),
        backup: pile.note,
      ),
    ]);
  }

  /// The backup that is read has things of the profile [id], and no word of itself:
  /// it is made for them.
  Future<void> noteBare(String id, Taking taking) =>
      _noteBackup(PortableKind.profile, id, taking, now: const {});

  /// The backup that is read, and that replaces, hasn't the profile [id], which was
  /// here: it is deleted.
  Future<void> noteGone(String id, Taking taking) => _noteBackup(
    PortableKind.profile,
    id,
    taking,
    before: const {},
    now: null,
  );

  /// Notes that the backup that is read has made [now] of what is marked as [name]
  /// and was [before], or has taken it away. Its time is [atMs], or that of the
  /// backup.
  Future<void> _noteBackup(
    PortableKind kind,
    String name,
    Taking taking, {
    required Map<String, Object?>? now,
    Map<String, Object?>? before,
    int? atMs,
  }) async {
    final mark = (await _log.marksOf(kind, [name]))[name];
    final pile = pileOf(
      mark,
      before,
    ).write(taking.restore, atMs: atMs ?? taking.nowMs, body: now);
    await _note(kind, name, pile, now);
  }

  /// What became of one thing, of which there was [before] and is [after].
  static MergeOutcome _told(PortableKind kind, Object? before, Object? after) =>
      switch ((before, after)) {
        (null, null) => _kept,
        (null, _) => MergeOutcome(added: {kind: 1}),
        (_, null) => const MergeOutcome(removed: 1),
        _ => const MergeOutcome(changed: 1),
      };

  static final Map<String, PrefKey<Object?>> _keys = {
    for (final key in settingHomes.keys) key.name: key,
  };

  Future<MergeOutcome> _takeSetting(
    PortableRecord coming,
    Taking taking, {
    required Set<String> profiles,
    required bool isAnew,
    required Map<String, String?>? kept,
  }) async {
    final PortableRecord(:kind, key: name, :profile, :body) = coming;
    final scope = taking.way == MergeWay.sync
        ? PortableScope.sync
        : PortableScope.sealedFile;
    final value = _valueIn(body);
    if (!_goes(name, scope) ||
        settingHomeOf(name).isPersonal != (profile != null) ||
        profile != null && !profiles.contains(profile) ||
        body != null && (value == null || !_fits(name, value))) {
      return _refused;
    }
    final stored = profile == null ? name : ProfileNames.own(profile, name);
    final before = _settings.peekRaw(stored);
    final here = before == null ? null : {_value: before};
    if (_goes(name, PortableScope.sync)) {
      final meeting = await _meeting(
        kind,
        stored,
        here,
        coming,
        taking,
        isAnew: isAnew,
      );
      return meeting == null ? _kept : _setSetting(stored, meeting);
    }
    // One that stays on this device has no mark: undone, it stands again as it was.
    final pile = pileOf(null, here);
    final stays = taking.isUndo
        ? !isAnew && !_isKept(kept!, stored)
        : identical(meet(pile, coming, taking), pile);
    if (stays || const DeepCollectionEquality().equals(before, value)) {
      return _kept;
    }
    // Noted first: what is noted and not done changes nothing.
    if (taking.way.isBackup) {
      await _log.noteKept(kind, {stored: _seenOf(value)});
    }
    await _settings.setRaw(stored, value);
    return _told(kind, before, value);
  }

  /// Makes of the setting stored as [stored], which other devices have too, what
  /// [meeting] says.
  Future<MergeOutcome> _setSetting(String stored, _Meeting meeting) async {
    const kind = PortableKind.setting;
    final before = _settings.peekRaw(stored);
    final value = _valueIn(meeting.body);
    final isSame = const DeepCollectionEquality().equals(before, value);
    if (!isSame) await _settings.setRaw(stored, value);
    await _note(
      kind,
      stored,
      meeting.pile,
      value == null ? null : {_value: value},
    );
    return isSame ? _kept : _told(kind, before, value);
  }

  /// The value in the [body] of a setting's record.
  static Object? _valueIn(Map<String, Object?>? body) =>
      switch (body?[_value]) {
        final List<Object?> list when list.every((item) => item is String) =>
          list.cast<String>().toList(),
        final other => other,
      };

  /// Whether the setting stored as [stored], which stays on this device, is as the
  /// last backup has left it, by what the log has [kept] of that.
  bool _isKept(Map<String, String?> kept, String stored) =>
      kept.containsKey(stored) &&
      kept[stored] == _seenOf(_settings.peekRaw(stored));

  /// What tells the [value] of a setting from another, null for none.
  static String? _seenOf(Object? value) =>
      value == null ? null : _hashOf({_value: value});

  static bool _fits(String name, Object value) {
    final key = _keys[name];
    if (key == null) {
      return name.startsWith(PrefKeys.customBaseUrlPrefix) && value is String;
    }
    // A whole number may be stored as either of the two.
    return key.fits(value) || value is num && (key.fits(0) || key.fits(0.5));
  }

  /// The system of the repository that a record's [key] is of, and what stands for
  /// its address. Null for a system that nobody knows.
  static (ExtensionSystem, String)? _repositoryAt(String key) {
    final split = key.indexOf(':');
    final system = split < 0
        ? null
        : ExtensionSystem.values.asNameMap()[key.substring(0, split)];
    return system == null ? null : (system, key.substring(split + 1));
  }

  Future<ExtensionRepository?> _repositoryOf(
    ExtensionSystem system,
    String hash,
  ) async =>
      (await _repositories.list(system))
          .firstWhereOrNull((row) => removedKeysOf(row.url).contains(hash));

  /// The address in the [body] of a repository's record, if it is that of [hash].
  static String? _addressIn(
    ExtensionSystem system,
    String hash,
    Map<String, Object?>? body,
  ) => switch (body?[system == ExtensionSystem.stremio
      ? PortableFields.addonAddress
      : PortableFields.address]) {
    final String address when removedKeyOf(address) == hash => address,
    _ => null,
  };

  static bool _isActive(Map<String, Object?>? body) =>
      body?['state'] == ExtensionRepository.activeState;

  /// What becomes of a repository whose address stays where it is: somebody has to
  /// type it here.
  static MergeOutcome _withoutAddress(
    ExtensionSystem system,
    Map<String, Object?> body,
  ) {
    final name = switch (body[PortableFields.name]) {
      final String name when name.trim().isNotEmpty => name.trim(),
      _ => switch (system) {
        ExtensionSystem.stremio => 'Stremio',
        ExtensionSystem.cloudstream => 'CloudStream',
        ExtensionSystem.nuvio => 'Nuvio',
        ExtensionSystem.skystream => 'SkyStream',
      },
    };
    return MergeOutcome(kept: 1, addonsWithoutAddress: {name});
  }

  Future<MergeOutcome> _takeRepository(
    PortableRecord coming,
    Taking taking,
  ) async {
    final PortableRecord(:kind, :key, :body) = coming;
    final at = _repositoryAt(key);
    if (at == null) return _refused;
    final (system, hash) = at;
    final row = await _repositoryOf(system, hash);
    final wasActive = row?.state == ExtensionRepository.activeState;
    final isActive = _isActive(body);
    final brings = taking.way == MergeWay.keepAndAdd;
    // That takes nothing away, also what the backup knows as removed.
    if (brings && wasActive && !isActive) return _kept;
    if (isActive && !wasActive && _addressIn(system, hash, body) == null) {
      if (row != null && taking.way == MergeWay.sync) {
        await _notRemoved(coming, row, taking);
      }
      return _withoutAddress(system, body!);
    }
    final meeting = await _meeting(
      kind,
      key,
      row == null ? null : _repositoryBody(row),
      coming,
      taking,
      // It has a row still, and comes back as all that was deleted here.
      isGone: brings && isActive && row != null && !wasActive,
    );
    return meeting == null ? _kept : _setRepository(key, row, meeting, taking);
  }

  /// Makes of the repository of [key], of which there is [row], what [meeting] says.
  Future<MergeOutcome> _setRepository(
    String key,
    ExtensionRepository? row,
    _Meeting meeting,
    Taking taking,
  ) async {
    const kind = PortableKind.repository;
    final (system, hash) = _repositoryAt(key)!;
    final nowMs = taking.nowMs;
    final body = meeting.body;
    final wasActive = row?.state == ExtensionRepository.activeState;
    final isActive = _isActive(body);
    if (meeting.pile.top == null) {
      // As one that was never here, not as one that somebody has removed.
      if (row != null) await _repositories.remove(system, row.url);
    } else if (isActive) {
      final address = wasActive ? row!.url : _addressIn(system, hash, body);
      if (address == null) {
        // The restore's word on it has no place any more either.
        if (taking.isUndo) await _forgetRepository(key, row);
        return _withoutAddress(system, body!);
      }
      final kind = body!['kind'];
      final name = body[PortableFields.name];
      final position = body[PortableFields.position];
      final addedAt = body['addedAt'];
      await _repositories.upsert(
        ExtensionRepository(
          system: system,
          url: address,
          kind: _kindOf(system, kind),
          state: ExtensionRepository.activeState,
          name: name is String ? name : row?.name,
          position: position is int ? position : row?.position ?? 0,
          enabled: body['enabled'] != false,
          addedAt: DateTime.fromMillisecondsSinceEpoch(
            addedAt is int && addedAt > 0 && addedAt < nowMs ? addedAt : nowMs,
            isUtc: true,
          ),
          lastCheckedAt: wasActive ? row!.lastCheckedAt : null,
          lastUpdatedAt: wasActive ? row!.lastUpdatedAt : null,
          lastError: wasActive ? row!.lastError : null,
          etag: wasActive ? row!.etag : null,
        ),
      );
    } else if (wasActive) {
      await _remove(row!, taking.way);
    } else if (row == null && body != null) {
      final removed = body[_removed];
      if (system == ExtensionSystem.stremio ||
          removed is! String ||
          !_isRemoved(removed, hash)) {
        return _kept;
      }
      await _repositories.upsert(
        ExtensionRepository(
          system: system,
          url: removed,
          kind: _kindOf(system, body['kind']),
          state: ExtensionRepository.removedState,
          addedAt: DateTime.fromMillisecondsSinceEpoch(nowMs, isUtc: true),
        ),
      );
    }
    final now = await _repositoryOf(system, hash);
    await _note(
      kind,
      key,
      meeting.pile,
      now == null ? null : _repositoryBody(now),
    );
    if (wasActive && row == now) return _kept;
    return _told(kind, wasActive ? row : null, isActive ? now : null) +
        MergeOutcome(haveRepositoriesChanged: wasActive || isActive);
  }

  /// The repository [row], which was removed here, is there by what [coming] says,
  /// and only its address is missing. Where that is the newer word nothing is left
  /// of the removal: at its next look this device would tell the others of it, and
  /// they would lose the address. One that a backup has removed stays for its undo:
  /// it has a mark, so no look finds it.
  Future<void> _notRemoved(
    PortableRecord coming,
    ExtensionRepository row,
    Taking taking,
  ) async {
    final body = _repositoryBody(row);
    final meeting = await _meeting(
      coming.kind,
      coming.key,
      body,
      coming,
      taking,
    );
    if (meeting == null || meeting.mark?.backup != null) return;
    await _forgetRepository(repositoryKeyOf(row), row);
  }

  /// Nothing is known here of the repository marked as [key] any more, nor of its
  /// [row], and nobody is told that it is gone.
  Future<void> _forgetRepository(String key, ExtensionRepository? row) async {
    const kind = PortableKind.repository;
    if (row != null) {
      // If the app ends in between, this says nothing of the row, there or gone.
      await _log.write(kind, [
        (
          key: key,
          atMs: 0,
          isDeleted: true,
          isMerged: true,
          seen: _hashOf(_repositoryBody(row)),
          backup: null,
        ),
      ]);
      await _repositories.remove(row.system, row.url);
    }
    await _log.dropped(kind, [key]);
  }

  /// Removes the repository [row], which a backup takes away, another device or an
  /// undo.
  Future<void> _remove(ExtensionRepository row, MergeWay way) async {
    if (way.isBackup && row.system == ExtensionSystem.nuvio) {
      await _log.noteKept(
        PortableKind.extensionData,
        await ExtensionDataBackup.goingWith(_db, row.url),
      );
    }
    await _repositories.setState(
      row.system,
      row.url,
      ExtensionRepository.removedState,
    );
  }

  static String _kindOf(ExtensionSystem system, Object? kind) => switch (kind) {
    _ when system == ExtensionSystem.stremio => ExtensionRepository.addonKind,
    ExtensionRepository.collectionKind => ExtensionRepository.collectionKind,
    _ => ExtensionRepository.repositoryKind,
  };

  /// Whether [stored] is what stands for a removed address in a row, that of
  /// [hash].
  static bool _isRemoved(String stored, String hash) =>
      _removedShape.hasMatch(stored) && removedKeyOf(stored) == hash;

  static final RegExp _removedShape = RegExp(
    r'^removed:[0-9a-f]{64}/[^/]{1,100}(/[0-9a-f]{64})?$',
  );

  /// The extension that a record's [key] is of, or null for none.
  static ExtensionId? _extensionAt(String key) {
    final split = key.indexOf(':');
    final system = split < 0
        ? null
        : ExtensionSystem.values.asNameMap()[key.substring(0, split)];
    return system == null ||
            system == ExtensionSystem.stremio ||
            split == key.length - 1
        ? null
        : ExtensionId(system, key.substring(split + 1));
  }

  static Map<String, Object?> _extensionBody(ExtensionPluginRecord row) => {
    PortableFields.system: row.id.system.name,
    PortableFields.name: row.name,
    PortableFields.isInstalled: row.installed,
    'enabled': row.enabled,
    'pinned': row.pinned,
    PortableFields.baseAddress: row.customBaseUrl,
  };

  Future<MergeOutcome> _takeExtension(
    PortableRecord coming,
    Taking taking,
  ) async {
    final PortableRecord(:kind, :key, :body) = coming;
    final id = _extensionAt(key);
    if (id == null) return _refused;
    // It says nothing about this device ([look]).
    if (body == null) return _kept;
    final row = await _plugins.get(id);
    final mark = (await _log.marksOf(kind, [key]))[key];
    final meeting = await _meeting(
      kind,
      key,
      row == null ? null : _extensionBody(row),
      coming,
      taking,
    );
    // Whoever uninstalled it on this device doesn't get it back by a sync.
    final isWanted =
        body[PortableFields.isInstalled] == true &&
        !(row?.installed ?? false) &&
        (taking.way != MergeWay.sync || mark == null || mark.isMerged);
    final wanted = MergeOutcome(
      wantedExtensions: {if (isWanted) id},
      wantedFrom: {if (isWanted) id: ?PortableFields.originIn(body)},
    );
    return wanted +
        (meeting == null
            ? _kept
            : await _setExtension(key, id, row, meeting, taking));
  }

  /// Makes of the extension [id], that of [key], of which there is [row], what
  /// [meeting] says. It stays installed in any case.
  Future<MergeOutcome> _setExtension(
    String key,
    ExtensionId id,
    ExtensionPluginRecord? row,
    _Meeting meeting,
    Taking taking,
  ) async {
    const kind = PortableKind.extension;
    final body = switch (meeting.body) {
      // Nobody has chosen anything for it.
      null => const <String, Object?>{PortableFields.baseAddress: null},
      final body when row != null && taking.way == MergeWay.sync => withUntold(
        _extensionBody(row),
        body,
      ),
      final body => body,
    };
    final isEnabled = body['enabled'] != false;
    final isPinned = body['pinned'] == true;
    // Without the field the one that is here stays: the other device's is no plain
    // one.
    final address = switch (body[PortableFields.baseAddress]) {
      final String address when address.trim().isNotEmpty => address,
      _ when !body.containsKey(PortableFields.baseAddress) =>
        row?.customBaseUrl,
      _ => null,
    };
    if (isEnabled != (row?.enabled ?? true)) {
      await _plugins.setEnabled(id, isEnabled);
    }
    if (isPinned != (row?.pinned ?? false)) {
      await _plugins.setPinned(id, isPinned);
    }
    if (address != row?.customBaseUrl) {
      await _plugins.setCustomBaseUrl(id, address);
    }
    final now = await _plugins.get(id);
    // Without a row there is nothing to look at later.
    if (now == null) {
      await _log.dropped(kind, [key]);
      return _kept;
    }
    final here = _extensionBody(now);
    await _note(
      kind,
      key,
      meeting.body == null && now.installed
          // It is here, by nobody's word: that is older than everybody's.
          ? Pile([Layer(atMs: 0, body: here)])
          : meeting.pile,
      here,
    );
    return row == now ? _kept : _told(kind, row, now);
  }

  // --- What a backup hasn't, and what goes with it ---

  /// Takes away what isn't among [but], of [kinds], at the end of "Replace": what
  /// every backup has, which is settings, those of [profiles] and everybody's, and
  /// repositories.
  Future<MergeOutcome> dropOthers(
    Set<PortableKind> kinds,
    Taking taking, {
    required Set<PortableId> but,
    required Set<String> profiles,
  }) async {
    // Until a sync has read everything nothing here has a time.
    final atMs = await _log.wasRead() ? taking.nowMs : 0;
    var removed = 0;
    var haveRepositoriesChanged = false;
    if (kinds.contains(PortableKind.setting)) {
      const kind = PortableKind.setting;
      final here = await _here(kind, scope: PortableScope.openFile);
      for (final MapEntry(key: stored, value: record) in here.entries) {
        final whose = record.profile;
        if (but.contains(record.id) ||
            whose != null && !profiles.contains(whose)) {
          continue;
        }
        final isShared = _goes(record.key, PortableScope.sync);
        if (!isShared) await _log.noteKept(kind, {stored: null});
        await _settings.setRaw(stored, null);
        removed++;
        if (!isShared) continue;
        await _noteBackup(
          kind,
          stored,
          taking,
          before: record.body,
          now: null,
          atMs: atMs,
        );
      }
    }
    if (kinds.contains(PortableKind.repository)) {
      const kind = PortableKind.repository;
      for (final system in ExtensionSystem.values) {
        for (final row in await _repositories.list(system)) {
          final name = repositoryKeyOf(row);
          if (but.contains((kind, null, name)) ||
              row.state != ExtensionRepository.activeState) {
            continue;
          }
          await _remove(row, taking.way);
          final now = (await _repositories.list(system))
              .firstWhereOrNull((row) => repositoryKeyOf(row) == name);
          await _noteBackup(
            kind,
            name,
            taking,
            before: _repositoryBody(row),
            now: now == null ? null : _repositoryBody(now),
            atMs: atMs,
          );
          removed++;
          haveRepositoriesChanged = true;
        }
      }
    }
    return MergeOutcome(
      removed: removed,
      haveRepositoriesChanged: haveRepositoriesChanged,
    );
  }

  /// Takes what the backup of [taking] has written, which is undone, out of the
  /// settings, those of [profiles] and everybody's, the extensions and the
  /// repositories, as far as they are of [kinds], and not among [but].
  Future<MergeOutcome> takeOut(
    Set<PortableKind> kinds,
    Taking taking, {
    required Set<PortableId> but,
    required Set<String> profiles,
  }) async {
    var outcome = const MergeOutcome();
    for (final kind in looked.intersection(kinds)) {
      for (final name in (await _log.byBackup(kind, taking.restore)).keys) {
        final record = _recordOf(kind, name, 0, null);
        final whose = record.profile;
        if (but.contains(record.id) ||
            whose != null && !profiles.contains(whose)) {
          continue;
        }
        outcome += await switch (kind) {
          PortableKind.setting => _takeOutSetting(name, taking),
          PortableKind.extension => _takeOutExtension(name, taking),
          _ => _takeOutRepository(name, taking),
        };
      }
    }
    return outcome;
  }

  Future<MergeOutcome> _takeOutSetting(String stored, Taking taking) async {
    final before = _settings.peekRaw(stored);
    final meeting = await _meeting(
      PortableKind.setting,
      stored,
      before == null ? null : {_value: before},
      null,
      taking,
    );
    return meeting == null ? _kept : _setSetting(stored, meeting);
  }

  Future<MergeOutcome> _takeOutExtension(String key, Taking taking) async {
    final id = _extensionAt(key);
    if (id == null) return _kept;
    final row = await _plugins.get(id);
    final meeting = await _meeting(
      PortableKind.extension,
      key,
      row == null ? null : _extensionBody(row),
      null,
      taking,
    );
    return meeting == null
        ? _kept
        : _setExtension(key, id, row, meeting, taking);
  }

  Future<MergeOutcome> _takeOutRepository(String key, Taking taking) async {
    final at = _repositoryAt(key);
    if (at == null) return _kept;
    final row = await _repositoryOf(at.$1, at.$2);
    final meeting = await _meeting(
      PortableKind.repository,
      key,
      row == null ? null : _repositoryBody(row),
      null,
      taking,
    );
    return meeting == null ? _kept : _setRepository(key, row, meeting, taking);
  }

  /// Takes away the settings that stay on this device, those of [profiles] and
  /// everybody's, that the last backup has brought and nobody has touched since, but
  /// for those of [but].
  Future<MergeOutcome> dropKept({
    required Set<PortableId> but,
    required Set<String> profiles,
  }) async {
    const kind = PortableKind.setting;
    final kept = await _log.keptByBackup(kind);
    var removed = 0;
    for (final MapEntry(key: stored, value: record) in (await _here(
      kind,
      scope: PortableScope.sealedFile,
    )).entries) {
      final whose = record.profile;
      if (but.contains(record.id) ||
          whose != null && !profiles.contains(whose) ||
          _goes(record.key, PortableScope.sync) ||
          !_isKept(kept, stored)) {
        continue;
      }
      await _settings.setRaw(stored, null);
      removed++;
    }
    return MergeOutcome(removed: removed);
  }

  // --- Profiles ---

  /// Takes the profile of [coming] in, without what is its: the caller erases the
  /// things of one that is [isGone] now.
  Future<({MergeOutcome outcome, bool isGone})> takeProfile(
    PortableRecord coming,
    Taking taking,
  ) async {
    final id = coming.key;
    if (!ProfileNames.isId(id) || coming.isDeleted && id == Profile.firstId) {
      return (outcome: _refused, isGone: false);
    }
    if (coming.isLeftOut) return (outcome: _kept, isGone: false);
    return _db.transaction(() async {
      final (before, meeting) = await _meetProfile(coming, taking);
      final body = coming.body;
      var isTaken = false;
      if (meeting != null) {
        if (meeting.body case final body?) {
          await _profiles.takeIn(id, _rowOf(body, taking.way));
          if (before == null && taking.isUndo) await _log.noteMadeAnew(id);
          await _note(coming.kind, id, meeting.pile, const {});
        } else {
          await _profiles.dropped(id, isTheirs: true);
          // What it was isn't kept: all that was in it goes too, and whoever undoes
          // that tells it anew, with its lock.
          await _note(coming.kind, id, Pile([?meeting.pile.top]), null);
        }
      }
      if (body != null && (meeting != null || before != null)) {
        isTaken = await _takeLock(
          id,
          body,
          coming,
          taking,
          isNew: before == null,
        );
        if (isTaken && meeting == null && taking.way != MergeWay.sync) {
          await _noteLockTaken(coming, taking);
        }
      }
      final after = await _profileAt(id);
      return (
        // The body says more of a profile than its page does, so what stands there
        // now is what counts.
        outcome: before == after && !isTaken
            ? _kept
            : _told(coming.kind, before, after),
        isGone: meeting != null && meeting.body == null && before != null,
      );
    });
  }

  Future<Profile?> _profileAt(String id) async =>
      (await _profiles.list()).firstWhereOrNull((profile) => profile.id == id);

  static Map<String, Object?> _profileBody(Profile profile) => {
    PortableFields.name: profile.name,
    PortableFields.picture: profile.picture,
    PortableFields.position: profile.position,
  };

  /// The profile that [coming] is of, as it is here, and what becomes of it.
  Future<(Profile?, _Meeting?)> _meetProfile(
    PortableRecord coming,
    Taking taking,
  ) async {
    final before = await _profileAt(coming.key);
    final meeting = await _meeting(
      coming.kind,
      coming.key,
      before == null ? null : _profileBody(before),
      coming,
      taking,
    );
    return (before, meeting);
  }

  /// Whether [coming] deletes a profile that is here.
  Future<bool> deletesProfile(PortableRecord coming, Taking taking) async {
    if (!coming.isDeleted || coming.key == Profile.firstId) return false;
    final (before, meeting) = await _meetProfile(coming, taking);
    return before != null && meeting != null && meeting.body == null;
  }

  /// Takes what the backup of [taking] has written, which is undone, out of the
  /// profile [id] itself. True where it goes with that, which the caller sees to
  /// ([noteTakenOut]): nobody has made it theirs, and it [isEmpty].
  Future<bool> takeOutProfile(
    String id,
    Taking taking, {
    required Future<bool> Function() isEmpty,
  }) async {
    const kind = PortableKind.profile;
    final before = await _profileAt(id);
    final meeting = await _meeting(
      kind,
      id,
      before == null ? null : _profileBody(before),
      null,
      taking,
    );
    if (meeting == null) return false;
    if (before == null) {
      await _note(kind, id, meeting.pile, null);
      return false;
    }
    if (meeting.body case final body?) {
      await _profiles.takeIn(id, _rowOf(body, taking.way));
      await _note(kind, id, meeting.pile, const {});
      return false;
    }
    if (id != Profile.firstId && await isEmpty()) return true;
    // It is somebody's by now, here or elsewhere, or has something of theirs.
    await _note(
      kind,
      id,
      Pile([Layer(atMs: meeting.mark!.atMs, body: _profileBody(before))]),
      const {},
    );
    return false;
  }

  /// The profile [id] is gone with the backup of [taking], and nobody is told more
  /// than that.
  Future<void> noteTakenOut(String id, Taking taking) async {
    const kind = PortableKind.profile;
    final mark = (await _log.marksOf(kind, [id]))[id];
    if (mark == null) return;
    // What the mark is of doesn't matter.
    final body = mark.isDeleted ? null : const <String, Object?>{};
    final pile = pileOf(
      mark,
      body,
    ).without(taking.restore, tells: taking.tells);
    await _note(kind, id, pile, null);
  }

  static ProfilesCompanion _rowOf(Map<String, Object?> body, MergeWay way) {
    final name = body[PortableFields.name];
    final picture = body[PortableFields.picture];
    final position = body[PortableFields.position];
    return ProfilesCompanion(
      name: name is String && Profile.isName(name.trim())
          ? Value(name.trim())
          // The first one has none until somebody gives it one, and a device that
          // has none doesn't take another one's away.
          : way == MergeWay.undo && name == null
          ? const Value(null)
          : const Value.absent(),
      picture: switch (picture) {
        final String picture when DriftProfileStore.isPicture(picture) => Value(
          picture,
        ),
        null when body.containsKey(PortableFields.picture) => const Value(null),
        _ => const Value.absent(),
      },
      position: position is int && position >= 0
          ? Value(position)
          : const Value.absent(),
    );
  }

  /// The lock that [body] has, or doesn't, stands where it is newer than the one
  /// here, whichever of the two records is. One that [isNew] here gets it in any
  /// case. Whether it was taken.
  Future<bool> _takeLock(
    String id,
    Map<String, Object?> body,
    PortableRecord coming,
    Taking taking, {
    required bool isNew,
  }) async {
    final Taking(:way, :nowMs, :isUndo) = taking;
    if (!body.containsKey(PortableFields.lock)) return false;
    final json = body[PortableFields.lock];
    final hash = json == null ? null : PinHash.tryParse(json);
    // One that can't be read is no word that there is none.
    if (json != null && hash == null) return false;
    final isBackup = way.isBackup;
    // No backup takes a lock away or puts another one in its place: whoever made
    // the file may have made it for that. Undone, it takes back the one that it has
    // set, and nobody else's.
    if (!isNew &&
        (isBackup && (hash == null || await _profiles.lockOf(id) != null) ||
            isUndo &&
                !(await _log.lockedByBackup(orUsed: true)).contains(id))) {
      return false;
    }
    final given = switch (body[PortableFields.lockedAt]) {
      final int at => at,
      _ => coming.changedAtMs,
    };
    // A backup brings the time that its lock is from, so that one which its owner
    // has taken away since stays away. To undo it is a change made now.
    // So is one that sets the lock again which went with an undo: that was nobody's
    // word against it.
    // Before anybody has been told of the backup its undo gives the lock its former
    // time, so that one which stands on another device since is still newer.
    final isTold = isUndo && !isNew && await _log.isLockTold(id);
    final isTakenBack = isUndo && !isNew && !isTold;
    final undoneFrom = isBackup && !isNew
        ? await _log.lockUndoneFrom(id)
        : null;
    final isAgain = undoneFrom != null && given > undoneFrom;
    final at = isAgain || isTold || given > nowMs ? nowMs : given;
    if (!isNew && !isTakenBack && at <= await _log.lockedAtMs(id)) {
      if (way == MergeWay.sync && hash != null) await _log.noteLockTheirs(id);
      return false;
    }
    await _profiles.takeLock(id, hash);
    if (isTakenBack && given <= 0) {
      await _log.forgetLock(id);
      return true;
    }
    await _log.noteLock(
      id,
      atMs: at,
      isByBackup: isBackup && hash != null,
      formerAtMs: isTold && hash == null ? given : null,
    );
    return true;
  }

  /// The lock of [own], the record of a profile that is here, was taken, and
  /// nothing else of it: the other devices have to hear of that.
  Future<void> _noteLockTaken(PortableRecord own, Taking taking) async {
    final PortableRecord(:kind, key: id) = own;
    final Taking(:nowMs, :restore) = taking;
    final body = _profileBody((await _profileAt(id))!);
    final pile = pileOf((await _log.marksOf(kind, [id]))[id], body);
    await _note(
      kind,
      id,
      taking.way.isBackup
          ? pile.write(restore, atMs: nowMs, body: body)
          : pile.has(restore)
          ? pile.without(
              restore,
              tells: taking.tells,
              former: Layer.of(own, nowMs: nowMs),
            )
          : Pile([Layer(atMs: nowMs, body: body)]),
      const {},
    );
  }

  /// Takes the lock alone from [own], the record of a profile that is here, before
  /// anything of its is written there.
  Future<void> takeLockOf(PortableRecord own, Taking taking) =>
      _db.transaction(() async {
        final isTaken = await _takeLock(
          own.key,
          own.body!,
          own,
          taking,
          isNew: false,
        );
        if (isTaken) await _noteLockTaken(own, taking);
      });
}

/// What is to become of a thing that a record meets ([meet]): all that is known of it
/// afterwards, its [body] as it is to stand, null for one that goes, and its mark
/// before that.
typedef _Meeting = ({Pile pile, ChangeMark? mark, Map<String, Object?>? body});
