import 'dart:async';

import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_android/shared_preferences_android.dart';
import 'package:shared_preferences_foundation/shared_preferences_foundation.dart';
import 'package:shared_preferences_linux/shared_preferences_linux.dart';
import 'package:shared_preferences_windows/shared_preferences_windows.dart';

import 'pref_key.dart';
import 'pref_keys.dart';
import 'settings_file_store.dart';

/// The file the new store uses on Windows and Linux. v2's is the plugins'
/// default, `shared_preferences`.
const String _fileName = 'skystream_preferences';

/// The options that keep the new store apart from the one v2 wrote, on the
/// platform the app runs on.
///
/// Android uses the DataStore backend, where v2 used the platform's
/// SharedPreferences; Windows and Linux use the file `skystream_preferences`,
/// where v2 used `shared_preferences`. iOS and macOS have one place for both,
/// the app's standard user defaults, where v2's keys carry a `flutter.` prefix.
SharedPreferencesOptions platformPreferencesOptions() =>
    switch (defaultTargetPlatform) {
      TargetPlatform.android => const SharedPreferencesAsyncAndroidOptions(
        backend: SharedPreferencesAndroidBackendLibrary.DataStore,
      ),
      TargetPlatform.iOS ||
      TargetPlatform.macOS => SharedPreferencesAsyncFoundationOptions(),
      TargetPlatform.windows => const SharedPreferencesWindowsOptions(
        fileName: _fileName,
      ),
      TargetPlatform.linux => const SharedPreferencesLinuxOptions(
        fileName: _fileName,
      ),
      TargetPlatform.fuchsia => const SharedPreferencesOptions(),
    };

/// The app's settings: typed reads and writes over one
/// [SharedPreferencesWithCache], loaded once by [open] and read synchronously.
///
/// The cache has no allow list, because keys such as
/// `custom_base_url_<package>` are made at run time, so it loads every key in
/// the store. On iOS and macOS that store is the app's own `UserDefaults`
/// domain, which also holds v2's legacy `flutter.`-prefixed keys: they load
/// with ours, and nothing here ever writes or removes them.
///
/// There is no `clear`. [SharedPreferencesWithCache.clear] would wipe v2's keys
/// along with ours on those platforms, so this class never calls it. A reset
/// goes through [names] and removes what it may, by name, [alone].
class Preferences {
  Preferences._(this._store, this._options) {
    _v2SettingsBroughtBefore = peek(PrefKeys.v2SettingsBrought);
  }

  /// Loads the store at [options], or at [platformPreferencesOptions] when none
  /// are given.
  ///
  /// Open it once and share it: an instance does not see what another one
  /// writes after it was opened.
  static Future<Preferences> open({SharedPreferencesOptions? options}) async {
    final where = options ?? platformPreferencesOptions();
    final store = await SharedPreferencesWithCache.create(
      sharedPreferencesOptions: where,
      cacheOptions: const SharedPreferencesWithCacheOptions(),
    );
    return Preferences._(store, where);
  }

  final SharedPreferencesWithCache _store;
  final SharedPreferencesOptions _options;

  /// What [PrefKeys.v2SettingsBrought] held when these settings were opened.
  /// Later ones may be on their way to the disk only, and on iOS and macOS
  /// nobody hears when they don't get there.
  List<String> get v2SettingsBroughtBefore => _v2SettingsBroughtBefore;
  late final List<String> _v2SettingsBroughtBefore;

  /// Whether the person has put the rest of v2's data off until the app starts
  /// again ("Not now", plan 7A, R3): until this process ends. The settings know
  /// it, and nothing is stored, for they alone outlive the app's root: start-up
  /// and the importer are made anew with it, and would begin the import under the
  /// hands of whoever uses the app.
  bool isV2ImportPutOff = false;

  /// The same settings as the system has them now, opened anew. This object
  /// goes on showing what it was given, also what the system refused.
  Future<Preferences> asTheSystemHasThem() => open(options: _options);

  /// The names of the entries changed through this object. It is synchronous so
  /// that each watcher reads the value its own change wrote; its listeners only
  /// queue an event, so none of them can write again while it is firing.
  final StreamController<String> _changes = StreamController<String>.broadcast(
    sync: true,
  );

  /// The name of each entry that is changed through this object, as it changes.
  Stream<String> get changes => _changes.stream;

  /// The writes that the platform hasn't answered yet.
  final Set<Future<void>> _writing = {};

  /// The names that the platform refused to remove. The cache has forgotten them
  /// and the store hasn't.
  final Set<String> _unremoved = {};

  /// Whether one piece of work has the settings for itself ([alone]).
  bool _held = false;

  /// The names that everybody may write also while they are held.
  bool Function(String name)? _open;

  /// The names of everything stored, v2's own on iOS and macOS included, and
  /// those that the platform has refused to remove: they are back at the next
  /// launch, so whoever clears by name has to ask for them again.
  Set<String> get names => {..._store.keys, ..._unremoved};

  /// Completes once every write that is under way has ended, well or not: the
  /// app waits for it before it ends.
  Future<void> saved() async {
    while (_writing.isNotEmpty) {
      await Future.wait([
        for (final write in _writing.toList())
          write.then<void>((_) {}, onError: (Object _) {}),
      ]);
      // Those who write take theirs off the list right after.
      await Future<void>.value();
    }
  }

  /// Runs [work] while nobody else can change a setting (plan 6F, R8).
  ///
  /// The settings outlive the app's root, and so does code that still writes
  /// them: a value written into the middle of a reset would come through it.
  /// Here the writes that are under way end first; whoever writes from now on is
  /// not heard, and hears nothing of that; and only the writer that [work] is
  /// given gets through. It works as [setRaw] does, for as long as [work] runs.
  ///
  /// The names that [open] answers yes for are everybody's all the time. They are
  /// those that [work] leaves alone and that nobody may lose, as a sign-in that is
  /// renewed in this very moment.
  ///
  /// It fails as [work] does, at once while another one runs, and with a
  /// [TimeoutException] when a write that is under way takes longer than
  /// [patience], before [work] has begun, or when [work] itself takes longer than
  /// [limit], where there is one: its writer is dead from then on, and the
  /// settings are everybody's.
  Future<T> alone<T>(
    Future<T> Function(Future<void> Function(String name, Object? value) write)
    work, {
    bool Function(String name)? open,
    Duration patience = const Duration(seconds: 15),
    Duration? limit,
  }) async {
    if (_held) throw StateError('The settings are held already');
    _held = true;
    _open = open;
    var over = false;
    try {
      await Future.wait([
        for (final write in _writing) write.catchError((Object _) {}),
      ]).timeout(patience);
      final working = work((name, value) {
        if (over) throw StateError('The settings are everybody\'s again');
        return _write(name, value);
      });
      return await (limit == null ? working : working.timeout(limit));
    } finally {
      over = true;
      _held = false;
      _open = null;
    }
  }

  /// The value stored under [key], or its default.
  ///
  /// A stored int reads as a double for a double key, and a stored double reads
  /// as an int for an int key when it is a whole number (3.0 reads 3, 3.5 reads
  /// the default). Any other value that is not a [T] reads as the default.
  T peek<T>(PrefKey<T> key) {
    final stored = peekRaw(key.name);
    if (stored == null) return key.defaultValue;
    if (stored is T) return stored as T;
    final converted = exactNumberAs<T>(stored);
    return converted == null ? key.defaultValue : converted as T;
  }

  /// The same as [peek].
  T get<T>(PrefKey<T> key) => peek(key);

  /// Stores [value] under [key]'s name, or removes the entry when it is null.
  ///
  /// It does not clamp or validate: v2's clamps live in its getters.
  ///
  /// When the platform refuses the write, the returned future fails, but the
  /// cache has already taken the new value: this object's [peek] and watchers
  /// see it for as long as the object lives, and only preferences opened
  /// later ([open]), as on the next launch, read the old one back from disk.
  Future<void> set<T>(PrefKey<T> key, T value) => setRaw(key.name, value);

  /// Emits the value of [key] when listened to, then again after each change
  /// made through this object to its name, [setRaw] included.
  ///
  /// It never emits for another name. Each emission is read as [peek] reads.
  Stream<T> watch<T>(PrefKey<T> key) => Stream<T>.multi((listener) {
    // Listen before the first read, so that no change falls between the two.
    final changes = _changes.stream
        .where((name) => name == key.name)
        .listen((_) => listener.add(peek(key)));
    listener.onCancel = changes.cancel;
    listener.add(peek(key));
  });

  /// The value stored under [name] as the store holds it (a `String`, `bool`,
  /// `int`, `double` or `List<String>`), or null when there is none.
  ///
  /// A list that holds only strings comes out as a copy; any other list comes
  /// out as it is stored, so [peek] reads the default for it.
  Object? peekRaw(String name) {
    final value = _store.get(name);
    // Foundation, Linux and Windows hand a stored list back as a List<Object?>.
    // A list of strings comes out as a List<String> copy, which nothing can use
    // to change the cache. Nothing writes any other list, but a hand-edited
    // file can hold one, and copying it as strings would throw.
    if (value is List && value.every((item) => item is String)) {
      return List<String>.of(value.cast<String>());
    }
    return value;
  }

  /// Stores [value] under [name], or removes the entry when it is null.
  ///
  /// A `String`, `bool`, `int`, `double` or a list of strings is stored as it
  /// is; any other type fails the returned future with an [ArgumentError], and
  /// nothing changes. Nor does anything while somebody has the settings [alone],
  /// but for the names that are left open then.
  ///
  /// When the platform refuses the write, the returned future fails, but the
  /// cache has already taken the new value: this object's [peek] and watchers
  /// see it for as long as the object lives, and only preferences opened
  /// later ([open]), as on the next launch, read the old one back from disk.
  Future<void> setRaw(String name, Object? value) async {
    if (!_held || (_open?.call(name) ?? false)) await _write(name, value);
  }

  /// Stores all of [values], each as [setRaw] does. On Windows and Linux, where
  /// they lie in one file, they are saved in one change of it, all or none
  /// ([SettingsFileStore]). Elsewhere they are saved in their order, up to the
  /// first that the platform refuses.
  Future<void> setAll(Map<String, Object> values) async {
    if (SettingsFileStore.isInUse) {
      await Future.wait([
        for (final MapEntry(:key, :value) in values.entries) setRaw(key, value),
      ]);
      return;
    }
    for (final MapEntry(:key, :value) in values.entries) {
      await setRaw(key, value);
    }
  }

  Future<void> _write(String name, Object? value) async {
    final Future<void> write = switch (value) {
      null => _store.remove(name),
      final String text => _store.setString(name, text),
      final bool flag => _store.setBool(name, flag),
      final int number => _store.setInt(name, number),
      final double number => _store.setDouble(name, number),
      final List<Object?> list when list.every((item) => item is String) =>
        _store.setStringList(name, list.cast<String>().toList()),
      _ => throw ArgumentError.value(
        value,
        'value',
        'Cannot store a ${value.runtimeType} under "$name"; '
            'use a String, bool, int, double or List<String>',
      ),
    };
    // The cache holds the new value by now, so tell the watchers before the
    // write is done: `peek` and `watch` agree even if the write fails.
    _changes.add(name);
    _writing.add(write);
    try {
      await write;
      _unremoved.remove(name);
    } on Object {
      if (value == null) _unremoved.add(name);
      rethrow;
    } finally {
      _writing.remove(write);
    }
  }

  /// Whether anything is stored under [name].
  bool containsRaw(String name) => _store.containsKey(name);
}

/// [value], a number that is not a [T], as the other kind of number when that
/// kind is a [T] and the conversion is exact: an int as a double, and a double
/// that is a whole number within 2^53 as an int. Null otherwise: when [value]
/// is no number, is a [T] already, or does not convert exactly (3.5, NaN, an
/// infinity, or a double beyond 2^53 asked for as an int).
///
/// A platform can hand a stored number back as the other kind (iOS user
/// defaults can give back a stored 26.0 as 26). [Preferences.peek] reads
/// through this, and so does v2's storage seam over the preferences; each
/// decides for itself what a value that does not convert reads as.
Object? exactNumberAs<T>(Object? value) {
  if (value is T) return null;
  if (value is int) {
    final asDouble = value.toDouble();
    if (asDouble is T) return asDouble;
  } else if (value is double) {
    final asInt = _wholeInt(value);
    if (asInt != null && asInt is T) return asInt;
  }
  return null;
}

/// Up to this, 2^53, a double holds every whole number exactly.
const double _maxExactInt = 9007199254740992;

/// [value] as an int if it is a whole number within [_maxExactInt], else null.
int? _wholeInt(double value) {
  if (value.abs() > _maxExactInt || value != value.truncateToDouble()) {
    return null;
  }
  return value.toInt();
}
