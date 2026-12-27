import 'dart:async';
import 'dart:isolate' show Isolate;
import 'dart:math' show Random;

import 'package:drift/drift.dart';
import 'package:meta/meta.dart';

import '../db/app_database.dart';
import '../portable/change_log.dart';
import '../portable/portable_record.dart';
import '../prefs/preferences.dart';
import '../prefs/setting_homes.dart' show settingHomeOf;
import '../stores/download_record_store.dart' show RunInWorker;
import '../stores/store_support.dart' show SerialQueue, randomId;
import 'pin_lock.dart';
import 'profile.dart';
import 'profile_names.dart';
import 'profile_store.dart';
import 'profiles_to_erase.dart';

/// [ProfileStore] over the shared database.
///
/// What a profile has besides its row, its file with its settings and sign-ins,
/// goes through [_erase], which has to have ended before the row goes. What it
/// couldn't delete is noted in the settings ([ProfilesToErase]) and goes later
/// ([eraseLeft]), so the row goes all the same.
final class DriftProfileStore implements ProfileStore {
  DriftProfileStore(
    this._db, {
    required this._settings,
    required this._erase,
    DateTime Function()? clock,
    this._random,
    this._runInWorker = Isolate.run,
  }) : _clock = clock ?? DateTime.now;

  final AppDatabase _db;

  /// The device's.
  final Preferences _settings;
  final Future<void> Function(String id) _erase;
  final DateTime Function() _clock;
  final Random? _random;
  final RunInWorker _runInWorker;

  late final ChangeLog _log = ChangeLog.of(_db);

  /// What takes a profile away, and what a backup or a sync writes into its file:
  /// one after the other, or a merge would make the file again that has just gone.
  @internal
  final SerialQueue queue = SerialQueue();

  /// The locks that somebody has tried in this run of the app.
  final Map<String, PinLock> _locks = {};

  // --- Reads ---

  static Profile _profileOf(ProfileRow row) => Profile(
    id: row.id,
    position: row.position,
    name: row.name,
    picture: row.picture,
    // A text that is no lock of ours locks nothing.
    hasPin: row.pin != null && PinRecord.tryParse(row.pin!) != null,
  );

  /// The profiles in [rows], by their places, with the first one.
  static List<Profile> _listed(List<ProfileRow> rows) =>
      [
        if (!rows.any((row) => row.id == Profile.firstId))
          const Profile(id: Profile.firstId, position: 0),
        ...rows.map(_profileOf),
      ]..sort((a, b) {
        final byPlace = a.position.compareTo(b.position);
        return byPlace != 0 ? byPlace : a.id.compareTo(b.id);
      });

  @override
  Future<List<Profile>> list() async =>
      _listed(await _db.select(_db.profiles).get());

  @override
  Stream<List<Profile>> watch() =>
      _db.select(_db.profiles).watch().map(_listed);

  Future<ProfileRow?> _row(String id) => (_db.select(
    _db.profiles,
  )..where((t) => t.id.equals(id))).getSingleOrNull();

  // --- What a person does ---

  static String _nameOf(String name) {
    final trimmed = name.trim();
    if (!Profile.isName(trimmed)) {
      throw ArgumentError('A name has 1 to ${Profile.longestName} characters');
    }
    return trimmed;
  }

  static final RegExp _picture = RegExp(r'^[A-Za-z0-9_-]{1,40}$');

  static bool isPicture(String picture) => _picture.hasMatch(picture);

  static String? _pictureOf(String? picture) =>
      picture == null || isPicture(picture)
      ? picture
      : throw ArgumentError('This is no name of a picture');

  @override
  Future<Profile> make({required String name, String? picture}) async {
    final row = ProfilesCompanion.insert(
      id: randomId(_random),
      position: 0,
      name: Value(_nameOf(name)),
      picture: Value(_pictureOf(picture)),
    );
    return _db.transaction(() async {
      final there = await list();
      if (there.length >= Profile.most) throw const ProfilesFull();
      final made = await _db
          .into(_db.profiles)
          .insertReturning(
            row.copyWith(position: Value(there.last.position + 1)),
          );
      await _log.changed(PortableKind.profile, [made.id]);
      return _profileOf(made);
    });
  }

  /// Writes [change] over the row of [id], and notes it. The first profile has a
  /// row from then on.
  Future<void> _change(String id, ProfilesCompanion change) =>
      _db.transaction(() async {
        if (!await _write(id, change)) return;
        await _log.changed(PortableKind.profile, [id]);
      });

  /// Whether the profile [id] is there, with [change] written over its row.
  Future<bool> _write(String id, ProfilesCompanion change) async {
    final written = await (_db.update(
      _db.profiles,
    )..where((t) => t.id.equals(id))).write(change);
    if (written > 0) return true;
    if (id != Profile.firstId) return false;
    await _db
        .into(_db.profiles)
        .insert(
          change.copyWith(
            id: Value(id),
            position: change.position.present
                ? change.position
                : const Value(0),
          ),
        );
    return true;
  }

  @override
  Future<void> rename(String id, String name) async =>
      _change(id, ProfilesCompanion(name: Value(_nameOf(name))));

  @override
  Future<void> setPicture(String id, String? picture) async =>
      _change(id, ProfilesCompanion(picture: Value(_pictureOf(picture))));

  @override
  Future<void> reorder(List<String> ids) => _db.transaction(() async {
    final there = await list();
    final order = {
      ...ids.where((id) => there.any((profile) => profile.id == id)),
      for (final profile in there) profile.id,
    };
    for (final (place, id) in order.indexed) {
      final profile = there.firstWhere((profile) => profile.id == id);
      if (profile.position == place) continue;
      await _change(id, ProfilesCompanion(position: Value(place)));
    }
  });

  @override
  Future<void> remove(String id) => queue.run(() async {
    if (id == Profile.firstId) throw ArgumentError('The first one stays');
    await erase(id);
    await dropped(id);
  });

  @override
  Future<void> forget(String id) => queue.run(() async {
    await erase(id);
    _locks.remove(id);
    await _db.transaction(() async {
      await (_db.delete(_db.profiles)..where((t) => t.id.equals(id))).go();
      await _log.dropped(PortableKind.profile, [id]);
      await _forgetWhatWas(id);
    });
  });

  /// Deletes what the profile [id] has beside its row. It fails only when nothing
  /// is noted of what is left: then the row has to stay.
  @internal
  Future<void> erase(String id) async {
    try {
      await _erase(id);
    } on Object {
      if (!_settings.profilesToErase.contains(id)) rethrow;
    }
  }

  @override
  Future<void> eraseLeft() async {
    if (_settings.profilesToErase.isNotEmpty) await queue.run(eraseLeftNow);
  }

  /// [eraseLeft] for whoever is on the [queue].
  @internal
  Future<void> eraseLeftNow() async {
    for (final id in _settings.profilesToErase) {
      // Brought back by a sync, it is somebody's again.
      await (await _row(id) == null ? erase(id) : _settings.noteErased(id));
    }
  }

  /// Nothing is left to say of the lock and the settings of the profile [id]. A
  /// setting that is gone with it would count as deleted by a person at the next
  /// look, and a lock would count as known when the profile comes back with it.
  Future<void> _forgetWhatWas(String id) async {
    await _log.forgetLock(id);
    await _log.dropped(PortableKind.setting, [
      for (final stored in (await _log.all(PortableKind.setting)).keys)
        if (ProfileNames.read(stored) case (:final profile, :final name)
            when profile == id && settingHomeOf(name).isPersonal)
          stored,
    ]);
  }

  // --- The PIN ---

  @override
  Future<void> setPin(String id, String? pin) async {
    if (pin != null && !isPin(pin)) {
      throw ArgumentError('A PIN has four digits');
    }
    final hash = pin == null ? null : await _hashOf(_runInWorker, pin);
    await _db.transaction(() async {
      if (!await _putLock(id, hash)) return;
      await _log.noteLock(id);
      await _log.changed(PortableKind.profile, [id]);
    });
  }

  /// Whether the profile [id] is there, with the lock [hash] now, or none.
  Future<bool> _putLock(String id, PinHash? hash) {
    _locks.remove(id);
    return _write(
      id,
      ProfilesCompanion(pin: Value(hash == null ? null : PinRecord(hash).text)),
    );
  }

  @override
  Future<PinAnswer> checkPin(String id, String pin) async {
    final text = (await _row(id))?.pin;
    final record = text == null ? null : PinRecord.tryParse(text);
    if (record == null) return const PinRight();
    final lock = _locks[id] ??= PinLock(
      record: record,
      save: (record) => _saveTries(id, record),
      fits: (hash, pin) => _fits(_runInWorker, hash, pin),
      now: _clock,
    );
    final answer = await lock.attempt(pin);
    if (answer is PinRight) {
      try {
        await _log.noteLockUsed(id);
      } on Exception {
        // A full disk must not keep somebody out.
      }
    }
    return answer;
  }

  /// Keeps the tries of [record], unless the PIN is another one by now, as one
  /// that a sync has brought.
  Future<void> _saveTries(String id, PinRecord record) =>
      _db.transaction(() async {
        final text = (await _row(id))?.pin;
        if (text == null || PinRecord.tryParse(text)?.hash != record.hash) {
          return;
        }
        await (_db.update(_db.profiles)..where((t) => t.id.equals(id))).write(
          ProfilesCompanion(pin: Value(record.text)),
        );
      });

  // --- A backup and a sync, inside their transaction ---

  /// The lock of the profile [id], or null for none.
  Future<PinHash?> lockOf(String id) async {
    final text = (await _row(id))?.pin;
    return text == null ? null : PinRecord.tryParse(text)?.hash;
  }

  /// Writes what a record says of the profile [id], which is made if it isn't
  /// there. It makes no mark.
  @internal
  Future<void> takeIn(String id, ProfilesCompanion change) async {
    if (await _write(id, change)) return;
    final last = _db.profiles.position.max();
    final row = await (_db.selectOnly(
      _db.profiles,
    )..addColumns([last])).getSingle();
    await _db
        .into(_db.profiles)
        .insert(
          change.copyWith(
            id: Value(id),
            position: change.position.present
                ? change.position
                : Value((row.read(last) ?? 0) + 1),
          ),
        );
  }

  /// Gives the profile [id] the lock [hash], or none, as another device has it.
  /// One that is the same already keeps the tries that went wrong here.
  @internal
  Future<void> takeLock(String id, PinHash? hash) async {
    if (await lockOf(id) != hash) await _putLock(id, hash);
  }

  /// Deletes the row of the profile [id], whose things are gone, and tells it to
  /// the other devices, unless it [isTheirs]: then one of them has told it.
  @internal
  Future<void> dropped(String id, {bool isTheirs = false}) async {
    _locks.remove(id);
    await _db.transaction(() async {
      final gone = await (_db.delete(
        _db.profiles,
      )..where((t) => t.id.equals(id))).go();
      if (gone > 0 && !isTheirs) {
        await _log.deleted(PortableKind.profile, [id]);
      }
      await _forgetWhatWas(id);
    });
  }
}

// Of their own, so that what is sent to the worker holds nothing of the store.

Future<PinHash> _hashOf(RunInWorker run, String pin) =>
    run(() => PinHash.of(pin));

Future<bool> _fits(RunInWorker run, PinHash hash, String pin) =>
    run(() => hash.fits(pin));
