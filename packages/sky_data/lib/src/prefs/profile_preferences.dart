import 'dart:async' show Stream;

import '../profiles/profile.dart';
import '../profiles/profile_names.dart';
import 'pref_key.dart';
import 'preferences.dart';
import 'setting_homes.dart';

/// The settings as a profile has them.
extension ProfilePreferences on Preferences {
  /// These settings with the own ones of the profile [id] in place of the first
  /// one's (`SettingHome.isPersonal`). What isn't a person's is everybody's.
  ///
  /// The app's pages get this one; what works on the whole device, as a reset, the
  /// import and the start, takes [device].
  Preferences of(String id) =>
      id == Profile.firstId ? device : _OfProfile(device, id);

  /// These settings by the names that they are stored under.
  Preferences get device => switch (this) {
    final _OfProfile own => own._device,
    _ => this,
  };

  /// Tells of each change to one of [keys], whoever makes it: a page, the sync, a
  /// backup that is restored. As with [watch], what is read then is the new value;
  /// unlike it, nothing is told before the first change.
  ///
  /// It is for whoever holds the values of many settings. [changes] has the names
  /// that they are stored by, and a profile's own have others than their keys.
  Stream<void> changesOf(Iterable<PrefKey<Object?>> keys) {
    final names = switch (this) {
      final _OfProfile own => {for (final key in keys) own._stored(key.name)},
      _ => {for (final key in keys) key.name},
    };
    return Stream.multi((listener) {
      final heard = changes.where(names.contains).listen(listener.add);
      listener.onCancel = heard.cancel;
    });
  }
}

/// The settings of one profile over the [_device]'s: the same object to everybody
/// but for the names of its own.
final class _OfProfile implements Preferences {
  _OfProfile(this._device, this._id);

  final Preferences _device;
  final String _id;

  String _stored(String name) =>
      settingHomeOf(name).isPersonal ? ProfileNames.own(_id, name) : name;

  PrefKey<T> _key<T>(PrefKey<T> key) =>
      PrefKey(_stored(key.name), key.defaultValue);

  @override
  T peek<T>(PrefKey<T> key) => _device.peek(_key(key));

  @override
  T get<T>(PrefKey<T> key) => peek(key);

  @override
  Future<void> set<T>(PrefKey<T> key, T value) => _device.set(_key(key), value);

  @override
  Stream<T> watch<T>(PrefKey<T> key) => _device.watch(_key(key));

  @override
  Object? peekRaw(String name) => _device.peekRaw(_stored(name));

  @override
  bool containsRaw(String name) => _device.containsRaw(_stored(name));

  @override
  Future<void> setRaw(String name, Object? value) =>
      _device.setRaw(_stored(name), value);

  @override
  Future<void> setAll(Map<String, Object> values) => _device.setAll({
    for (final MapEntry(:key, :value) in values.entries) _stored(key): value,
  });

  // What goes by the names that are stored, and what the launch knows.

  @override
  Set<String> get names => _device.names;

  @override
  Future<T> alone<T>(
    Future<T> Function(Future<void> Function(String name, Object? value) write)
    work, {
    bool Function(String name)? open,
    Duration patience = const Duration(seconds: 15),
    Duration? limit,
  }) => _device.alone(work, open: open, patience: patience, limit: limit);

  @override
  Future<void> saved() => _device.saved();

  @override
  Stream<String> get changes => _device.changes;

  @override
  Future<Preferences> asTheSystemHasThem() async =>
      (await _device.asTheSystemHasThem()).of(_id);

  @override
  List<String> get v2SettingsBroughtBefore => _device.v2SettingsBroughtBefore;

  @override
  bool get isV2ImportPutOff => _device.isV2ImportPutOff;

  @override
  set isV2ImportPutOff(bool isPutOff) => _device.isV2ImportPutOff = isPutOff;
}
