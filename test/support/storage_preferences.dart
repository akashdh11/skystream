import 'dart:async';

import 'package:flutter_test/flutter_test.dart' show Fake;
import 'package:hive_flutter/hive_flutter.dart' show Hive;
import 'package:sky_data/sky_data.dart'
    show PrefKey, Preferences, exactNumberAs;

import 'v2/v2_storage_service.dart';

/// [Preferences] over v2's own [V2StorageService], for a test that runs the app's
/// providers on Hive.
///
/// The app reads its settings and its old secrets through [Preferences] alone,
/// and v2 kept them in its box. With this over the box, what a test plants or
/// looks for through v2's service is what the player's settings and `AppSecrets`
/// find and leave.
base class StoragePreferences extends Fake implements Preferences {
  StoragePreferences(this._storage);

  final V2StorageService _storage;
  final _changes = StreamController<String>.broadcast(sync: true);

  @override
  Stream<String> get changes => _changes.stream;

  /// Nothing once the test closes v2's box: the secure store may still be
  /// taking a copy then, with nobody waiting for it. The box is asked too, since
  /// Hive knows its name for a moment longer than it can be read.
  @override
  Object? peekRaw(String name) =>
      _isOpen ? _storage.getPlayerSetting<Object>(name) : null;

  @override
  Set<String> get names => {
    if (_isOpen)
      ...Hive.box<dynamic>(V2StorageService.kSettingsBox).keys
          .whereType<String>(),
  };

  static bool get _isOpen =>
      Hive.isBoxOpen(V2StorageService.kSettingsBox) &&
      Hive.box<dynamic>(V2StorageService.kSettingsBox).isOpen;

  @override
  T peek<T>(PrefKey<T> key) => switch (peekRaw(key.name)) {
    final T value? => value,
    final other? => exactNumberAs<T>(other) as T? ?? key.defaultValue,
    null => key.defaultValue,
  };

  @override
  Future<void> setRaw(String name, Object? value) async {
    final written = _storage.setPlayerSetting(name, value);
    _changes.add(name);
    await written;
  }

  @override
  Future<void> set<T>(PrefKey<T> key, T value) => setRaw(key.name, value);
}
