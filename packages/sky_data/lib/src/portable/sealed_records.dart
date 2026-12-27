import '../db/app_database.dart';
import '../prefs/pref_keys.dart';
import '../prefs/preferences.dart';
import '../profiles/profile.dart';
import '../profiles/profile_data.dart';
import '../profiles/profile_names.dart';
import '../secure/secure_store.dart';
import '../stores/extension_data_backup.dart';
import 'change_log.dart';
import 'merge.dart';
import 'portable_record.dart';
import 'portable_records.dart';

/// What goes into a sealed file alone: the sign-ins and keys, and what the
/// extensions keep for themselves. Nothing of it has a mark of change, and
/// nothing of it is ever synced.
final class SealedRecords {
  SealedRecords({
    required this._db,
    required this._settings,
    required this._secrets,
  });

  final AppDatabase _db;
  late final ChangeLog _log = ChangeLog.of(_db);
  final Preferences _settings;
  final SecureStore _secrets;

  /// Each sign-in with the names it has in the secure store: it is one record, so
  /// that nobody gets half of one. The names of the trackers' are those of their
  /// rows in `tracker_sync`.
  static const Map<String, Set<String>> _signIns = {
    'trakt': {
      SecureKeys.traktAccessToken,
      SecureKeys.traktRefreshToken,
      SecureKeys.traktTokenExpiresAt,
    },
    'simkl': {
      SecureKeys.simklAccessToken,
      SecureKeys.simklRefreshToken,
      SecureKeys.simklTokenExpiresAt,
    },
    'mal': {SecureKeys.malAccessToken, SecureKeys.malRefreshToken},
    'anilist': {SecureKeys.anilistAccessToken},
    'tmdb': {SecureKeys.tmdbSession},
  };
  static const Map<String, Set<String>> _keys = {
    'debrid': {
      SecureKeys.debridProvider,
      SecureKeys.debridApiKey,
      SecureKeys.debridUsername,
    },
    'opensubtitles': {SecureKeys.playerOsPass},
    'subdl': {SecureKeys.playerSubdlPass},
    _extensionValues: {SecureKeys.extensionValuesKey},
  };
  static const String _extensionValues = 'extensionValues';
  static const String _values = 'values';
  static const String _marks = 'marks';

  // --- Reading ---

  /// The sign-ins of the profile whose [data] it is, or the keys of all of them
  /// without one, and whether the store didn't give one that may be there.
  Future<({List<PortableRecord> records, bool isShort})> signIns({
    String? profile,
    ProfileData? data,
  }) async {
    var isShort = false;
    final records = <PortableRecord>[];
    for (final MapEntry(key: what, value: names)
        in (profile == null ? _keys : _signIns).entries) {
      final values = <String, String>{};
      try {
        for (final name in names) {
          final value = await _secrets.read(
            ProfileNames.own(profile ?? Profile.firstId, name),
          );
          if (value != null) values[name] = value;
        }
      } on Object {
        // The store tells the log itself.
        isShort = true;
        continue;
      }
      if (values.isEmpty) continue;
      records.add(
        PortableRecord(
          kind: PortableKind.secret,
          key: what,
          profile: profile,
          changedAtMs: 0,
          body: {
            _values: values,
            _marks: {
              if (what == 'debrid')
                PrefKeys.debridMark.name: ?_settings.peek(PrefKeys.debridMark),
              if (data != null)
                for (final row in await (data.db.select(
                  data.db.trackerSync,
                )..where((t) => t.service.equals(what))).get())
                  row.key: row.value,
            },
          },
        ),
      );
    }
    return (records: records, isShort: isShort);
  }

  /// What the extensions keep, without the first [place] rows, [most] at most.
  Future<List<PortableRecord>> data(int place, {required int most}) async => [
    for (final row in await ExtensionDataBackup.rows(
      _db,
      place: place,
      most: most,
    ))
      PortableRecord(
        kind: PortableKind.extensionData,
        key: row.key,
        changedAtMs: row.atMs,
        body: {'owner': row.owner, 'value': row.value},
      ),
  ];

  // --- Taking in, from a backup alone ---

  /// Takes the sign-in or the key of [coming] in. One that is here already stays
  /// unless the backup [way] replaces, and the key of the extensions' values stays
  /// in any case: what is encrypted with it here couldn't be read any more.
  ///
  /// An undo puts back those alone that the backup has written, and those of a
  /// profile that it has made anew ([isAnew]).
  ///
  /// Where the secure store doesn't answer, as on a Linux without a keyring, it is
  /// refused, and the rest of a backup goes on.
  Future<MergeOutcome> takeSignIn(
    PortableRecord coming, {
    required MergeWay way,
    ProfileData? data,
    bool isAnew = false,
  }) async {
    final PortableRecord(key: what, :profile, :body) = coming;
    final names = (profile == null ? _keys : _signIns)[what];
    final values = body?[_values];
    if (names == null || values is! Map<String, Object?>) {
      return const MergeOutcome(refused: 1);
    }
    if (way == MergeWay.undo && !isAnew && !await _isKept(profile, what)) {
      return const MergeOutcome(kept: 1);
    }
    final keepsOwn = !way.isReplacing || what == _extensionValues;
    final Map<String, String?> before;
    try {
      before = await _allOf(names, profile);
    } on Object {
      return const MergeOutcome(refused: 1);
    }
    final isHere = before.values.any((value) => value != null);
    if (isHere && keepsOwn) return const MergeOutcome(kept: 1);
    final marks = switch (body?[_marks]) {
      final Map<String, Object?> marks => marks,
      _ => const <String, Object?>{},
    };
    final markBefore = _settings.peek(PrefKeys.debridMark);
    if (way.isBackup) {
      await _log.noteKept(PortableKind.secret, {_nameOf(profile, what): null});
    }
    // While the sign-in isn't whole nobody is to take it for one.
    if (what == 'debrid') await _settings.set(PrefKeys.debridMark, null);
    try {
      await _put(names, profile, values);
    } on Object {
      final isBack = await _putBack(before, profile);
      if (what == 'debrid' && isBack) {
        await _settings.set(PrefKeys.debridMark, markBefore);
      }
      return const MergeOutcome(refused: 1, haveSecretsChanged: true);
    }
    if (what == 'debrid') {
      final mark = marks[PrefKeys.debridMark.name];
      if (mark is String) await _settings.set(PrefKeys.debridMark, mark);
    }
    if (data != null) {
      await data.db.transaction(() async {
        final rows = data.db.trackerSync;
        await (data.db.delete(rows)..where((t) => t.service.equals(what))).go();
        for (final MapEntry(:key, :value) in marks.entries) {
          if (value is! String) continue;
          await data.db
              .into(rows)
              .insert(
                TrackerSyncCompanion.insert(
                  service: what,
                  key: key,
                  value: value,
                  updatedAtMs: DateTime.now().millisecondsSinceEpoch,
                ),
              );
        }
      });
    }
    return MergeOutcome(
      added: {if (!isHere) PortableKind.secret: 1},
      changed: isHere ? 1 : 0,
      haveSecretsChanged: true,
    );
  }

  /// Somebody has signed in since the last backup, or given another key, under
  /// [names] in the secure store: that is no longer the backup's, and an undo leaves
  /// it as it is.
  Future<void> leave(Set<String> names) =>
      _log.forgetKept(PortableKind.secret, {
        for (final (:profile, :name) in names.map(ProfileNames.read)) ...{
          for (final MapEntry(key: what, value: its) in _signIns.entries)
            if (its.contains(name)) _nameOf(profile, what),
          for (final MapEntry(key: what, value: its) in _keys.entries)
            if (its.contains(name)) _nameOf(null, what),
        },
      });

  static String _nameOf(String? profile, String what) =>
      '${profile ?? ''}/$what';

  /// Whether the last backup has written the sign-in or the key [what].
  Future<bool> _isKept(String? profile, String what) async =>
      (await _log.keptByBackup(PortableKind.secret))
          .containsKey(_nameOf(profile, what));

  /// What the store has under each of [names] of [profile].
  Future<Map<String, String?>> _allOf(
    Set<String> names,
    String? profile,
  ) async => {
    for (final name in names)
      name: await _secrets.read(
        ProfileNames.own(profile ?? Profile.firstId, name),
      ),
  };

  /// Writes [values] under [names] of [profile], and deletes those without one.
  Future<void> _put(
    Set<String> names,
    String? profile,
    Map<String, Object?> values,
  ) async {
    for (final name in names) {
      final own = ProfileNames.own(profile ?? Profile.firstId, name);
      switch (values[name]) {
        case final String value when value.isNotEmpty:
          await _secrets.write(own, value);
        case _:
          await _secrets.delete(own);
      }
    }
  }

  /// Puts back what was there [before] the store failed halfway, and whether it
  /// did. If it can't, it takes away what it can: nobody is to have the half of
  /// one sign-in and the half of another.
  Future<bool> _putBack(Map<String, String?> before, String? profile) async {
    final names = {...before.keys};
    try {
      await _put(names, profile, before);
      return true;
    } on Object {
      for (final name in names) {
        try {
          await _put({name}, profile, const {});
        } on Object {
          // The store tells the log itself.
        }
      }
      return false;
    }
  }

  /// Takes away the sign-ins of [profile], or the keys of all of them without one,
  /// that the last backup has brought: they aren't among [but], which were here
  /// before it. The key of the extensions' values stays. One that the store doesn't
  /// delete is refused.
  Future<MergeOutcome> dropOthers({
    required Set<(PortableKind, String?, String)> but,
    String? profile,
    ProfileData? data,
  }) async {
    var removed = 0;
    var refused = 0;
    for (final MapEntry(key: what, value: names)
        in (profile == null ? _keys : _signIns).entries) {
      if (what == _extensionValues ||
          but.contains((PortableKind.secret, profile, what)) ||
          !await _isKept(profile, what)) {
        continue;
      }
      final bool wasHere;
      try {
        final here = (await _allOf(names, profile))
          ..removeWhere((_, value) => value == null);
        wasHere = here.isNotEmpty;
        if (what == 'debrid') await _settings.set(PrefKeys.debridMark, null);
        await _put({...here.keys}, profile, const {});
      } on Object {
        refused++;
        continue;
      }
      if (data != null) {
        await (data.db.delete(
          data.db.trackerSync,
        )..where((t) => t.service.equals(what))).go();
      }
      if (wasHere) removed++;
    }
    return MergeOutcome(
      removed: removed,
      refused: refused,
      haveSecretsChanged: removed + refused > 0,
    );
  }

  /// Takes one page of what extensions keep in: [backup] is the same for the whole
  /// of a backup. [isKeyAnother] says that what is encrypted there was with
  /// another key than this device's.
  Future<MergeOutcome> takeData(
    List<PortableRecord> coming, {
    required ExtensionDataBackup backup,
    required MergeWay way,
    required bool isKeyAnother,
  }) async {
    final rows = <BackedUpRow>[
      for (final record in coming)
        if (record.body case {
          'value': final String value,
          'owner': final String? owner,
        })
          (
            key: record.key,
            owner: owner,
            value: value,
            atMs: record.changedAtMs,
          ),
    ];
    final (:added, :changed, :refused) = await backup.take(
      rows,
      replaces: way.isReplacing,
      isKeyAnother: isKeyAnother,
      isUndo: way == MergeWay.undo,
    );
    return MergeOutcome(
      added: {if (added > 0) PortableKind.extensionData: added},
      changed: changed,
      kept: rows.length - added - changed - refused,
      refused: refused + coming.length - rows.length,
      haveSecretsChanged: added + changed > 0,
    );
  }

  /// The key that the extensions' values in a backup were encrypted with, or null
  /// when [record] is none of it.
  static String? valuesKeyIn(PortableRecord record) =>
      switch (record.body?[_values]) {
        {SecureKeys.extensionValuesKey: final String key}
            when record.kind == PortableKind.secret &&
                record.key == _extensionValues =>
          key,
        _ => null,
      };

  /// Whether this device has another key than [key]. It has where the store doesn't
  /// answer: nothing could be read with the right one either.
  Future<bool> hasAnotherKeyThan(String? key) async {
    try {
      return await _secrets.read(SecureKeys.extensionValuesKey) != key;
    } on Object {
      return true;
    }
  }
}
