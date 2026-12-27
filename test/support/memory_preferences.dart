import 'dart:async';

import 'package:flutter_test/flutter_test.dart' show Fake;
import 'package:sky_data/sky_data.dart'
    show PrefKey, Preferences, exactNumberAs;

/// [Preferences] of a test's own, there at once: `testPreferences` has to be
/// waited for, and a list of overrides can't wait.
///
/// Every write goes through [setRaw], so a test that wants one to be slow or to
/// fail extends this with a [setRaw] of its own.
base class MemoryPreferences extends Fake implements Preferences {
  MemoryPreferences([Map<String, Object> stored = const {}])
    : _stored = {...stored};

  final Map<String, Object> _stored;
  final _changes = StreamController<String>.broadcast(sync: true);

  @override
  Stream<String> get changes => _changes.stream;

  @override
  T peek<T>(PrefKey<T> key) => switch (_stored[key.name]) {
    final T value? => value,
    final other? => exactNumberAs<T>(other) as T? ?? key.defaultValue,
    null => key.defaultValue,
  };

  @override
  T get<T>(PrefKey<T> key) => peek(key);

  @override
  Object? peekRaw(String name) => _stored[name];

  @override
  bool containsRaw(String name) => _stored.containsKey(name);

  @override
  Set<String> get names => {..._stored.keys};

  @override
  Future<void> set<T>(PrefKey<T> key, T value) => setRaw(key.name, value);

  @override
  Future<void> setRaw(String name, Object? value) async {
    value == null ? _stored.remove(name) : _stored[name] = value;
    _changes.add(name);
  }

  @override
  Stream<T> watch<T>(PrefKey<T> key) => Stream<T>.multi((listener) {
    final changes = _changes.stream
        .where((name) => name == key.name)
        .listen((_) => listener.add(peek(key)));
    listener.onCancel = changes.cancel;
    listener.add(peek(key));
  });
}

/// Preferences on a device without room: what is stored is read, and nothing
/// more is kept.
final class FullPreferences extends MemoryPreferences {
  FullPreferences([super.stored]);

  @override
  Future<void> setRaw(String name, Object? value) async =>
      throw StateError('full');
}
