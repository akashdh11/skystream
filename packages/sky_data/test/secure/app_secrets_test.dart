// AppSecrets (plan 6E, ruling 6E-R5): the secure store first, and what it
// refuses in a plain copy among the settings.
//
// A test runs on a _Device: the settings on its disk and what its secure store
// holds, which both outlive a launch. The time is fake, so a store may take
// 12 s to answer. Every value is made up.
import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter/foundation.dart'
    show TargetPlatform, debugDefaultTargetPlatformOverride;
import 'package:flutter/services.dart' show PlatformException;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:shared_preferences_platform_interface/types.dart';
import 'package:sky_data/sky_data.dart';

/// The secret most cases use, and another one.
const String _name = SecureKeys.debridApiKey;
const String _other = SecureKeys.traktAccessToken;

/// What the plugins throw when a store refuses
/// (flutter_secure_storage_linux 3.0.3, linux/include/Secret.hpp:88-101, and
/// flutter_secure_storage_darwin), and an error of no plugin's.
final Map<String, Object> _refusals = {
  'Linux without a secret service': PlatformException(code: 'Libsecret error'),
  'a locked key ring on Linux': PlatformException(code: 'KeyringLocked'),
  'a Mac whose keychain refuses the build': PlatformException(
    code: 'Unexpected security result code',
    details: -34018,
  ),
  'an error of another kind': StateError('no store'),
};

final Object _refusal = _refusals.values.first;

/// How the store answers one call: the future completes when the store does
/// what it was asked, and fails when it refuses.
typedef _Answer = Future<void> Function();

Future<void> _works() async {}

Future<void> _never() => Completer<void>().future;

_Answer _refuses(Object error) =>
    () async => throw error;

_Answer _after(int seconds, [_Answer then = _works]) =>
    () => Future<void>.delayed(Duration(seconds: seconds)).then((_) => then());

/// Ends the app after a number of steps, one a call that reaches the disk or
/// the secure store: a later one is never done and never answered.
class _Power {
  int? _left;

  void cutAfter(int steps) => _left = steps;

  void restore() => _left = null;

  Future<void> step() {
    final left = _left;
    if (left == null) return _works();
    if (left == 0) return _never();
    _left = left - 1;
    return _works();
  }
}

/// The settings on the disk.
base class _Disk extends InMemorySharedPreferencesAsync {
  _Disk(this._power) : super.empty();

  final _Power _power;

  /// Every write and removal it was asked for, by the setting's name.
  final List<String> writes = [];

  /// Whether a write of a value, or the removal of one, fails: null for a
  /// removal.
  bool Function(String? value) refuses = (_) => false;

  /// What it waits for before it writes or removes anything.
  _Answer ready = _works;

  Future<void> _asked(String name, String? value) async {
    await _power.step();
    await ready();
    writes.add(name);
    if (refuses(value)) throw PlatformException(code: 'disk full');
  }

  @override
  Future<bool> setString(
    String key,
    String value,
    SharedPreferencesOptions options,
  ) async {
    await _asked(key, value);
    return super.setString(key, value, options);
  }

  @override
  Future<bool> clear(
    ClearPreferencesParameters parameters,
    SharedPreferencesOptions options,
  ) async {
    await _asked(parameters.filter.allowList!.single, null);
    return super.clear(parameters, options);
  }
}

/// The platform's secure store. A call lands when it is answered, so one that
/// is answered late lands late.
class _Store implements SecureStore {
  _Store(this._power);

  final _Power _power;
  final Map<String, String> values = {};

  /// Every call, as `write debrid_api_key`, in order.
  final List<String> calls = [];

  /// How each call is answered, once [next] is used up.
  _Answer always = _works;

  /// How the next calls are answered, in order.
  final List<_Answer> next = [];

  Future<T> _asked<T>(String call, String name, T Function() land) async {
    calls.add('$call $name');
    await _power.step();
    await (next.isEmpty ? always : next.removeAt(0))();
    return land();
  }

  @override
  Future<String?> read(String key) => _asked('read', key, () => values[key]);

  @override
  Future<void> write(String key, String value) =>
      _asked('write', key, () => values[key] = value);

  @override
  Future<void> delete(String key) =>
      _asked('delete', key, () => values.remove(key));
}

class _Device {
  _Device(this.time) {
    SharedPreferencesAsyncPlatform.instance = disk;
    launch();
  }

  final FakeAsync time;
  final _Power power = _Power();
  late final _Disk disk = _Disk(power);
  late final _Store store = _Store(power);

  /// This launch's settings, secrets and log.
  late Preferences prefs;
  late AppSecrets secrets;
  final List<String> logged = [];

  /// Starts the app anew. What an earlier launch had in memory is gone.
  void launch() {
    power.restore();
    prefs = now(Preferences.open());
    secrets = AppSecrets(
      store: store,
      copies: SecretCopies.among(prefs),
      log: (level, message) => logged.add('${level.name}: $message'),
    );
  }

  /// What [future] comes to while no time passes. One that is still waiting
  /// then fails the test.
  T now<T>(Future<T> future) {
    T Function()? result;
    future.then<void>(
      (value) => result = () => value,
      onError: (Object error, StackTrace stack) =>
          result = () => Error.throwWithStackTrace(error, stack),
    );
    time.flushMicrotasks();
    return (result ?? () => fail('it waits, and no time has passed'))();
  }

  /// Puts a plain copy on the disk, as the import and v2's wrapper do.
  void plant(String value, {String name = _name}) =>
      now(prefs.setRaw(name, value));

  /// The plain copy of [name], or null when there is none.
  Object? copy([String name = _name]) => prefs.peekRaw(name);

  Iterable<String> get copies => SecureKeys.all.where(prefs.containsRaw);
}

/// Has the rest of the test run on [platform].
void _runsOn(TargetPlatform platform) {
  debugDefaultTargetPlatformOverride = platform;
  addTearDown(() => debugDefaultTargetPlatformOverride = null);
}

/// A test in fake time, on a device of its own.
void _onDevice(String description, void Function(_Device device) body) => test(
  description,
  () => fakeAsync((time) {
    body(_Device(time));
    // What is still out may land, and must not end in an error nobody catches.
    time.elapse(const Duration(minutes: 1));
  }),
);

void main() {
  final platform = SharedPreferencesAsyncPlatform.instance;
  tearDown(() => SharedPreferencesAsyncPlatform.instance = platform);

  group('a store that works', () {
    _onDevice('keeps every secret, and no plain copy is ever made', (device) {
      final _Device(:secrets, :store) = device;
      void nothingPlain(String after) {
        expect(device.copies, isEmpty, reason: 'after $after');
        expect(device.disk.writes, isEmpty, reason: 'after $after');
        expect(secrets.unprotected, isFalse, reason: 'after $after');
      }

      expect(SecureKeys.all, hasLength(18));
      for (final name in SecureKeys.all) {
        device.now(secrets.write(name, 'old'));
        nothingPlain('a write of $name');
        expect(device.now(secrets.read(name)), 'old');
        device.now(secrets.write(name, 'new'));
        nothingPlain('a second write of $name');
        expect(device.now(secrets.read(name)), 'new');
        nothingPlain('a read of $name');
        device.now(secrets.settle());
        nothingPlain('settling $name');
        device.now(secrets.delete(name));
        nothingPlain('a deletion of $name');
        expect(device.now(secrets.read(name)), isNull);
        nothingPlain('a read of $name, gone');
      }
      expect(store.values, isEmpty);
      expect(device.logged, isEmpty);
    });

    _onDevice('settling without a copy asks it nothing', (device) {
      device.now(device.secrets.settle());
      expect(device.store.calls, isEmpty);
    });

    _onDevice('but answers after 12 s: a copy while it is silent, none once it '
        'has answered', (device) {
      device.store.always = _after(12);
      var written = false;
      unawaited(device.secrets.write(_name, 'new').then((_) => written = true));

      device.time.elapse(const Duration(seconds: 9));
      expect(device.copies, isEmpty);
      expect(written, isFalse);
      device.time.elapse(const Duration(seconds: 1));
      expect(device.copy(), 'new');
      expect(written, isTrue);
      device.time.elapse(const Duration(seconds: 2));
      expect(device.copies, isEmpty);
      expect(device.store.values, {_name: 'new'});

      // Late every time, it still isn't asked for more than it was: the call
      // that came back did what the copy says.
      device.time.elapse(const Duration(minutes: 1));
      expect(device.store.calls, ['write $_name']);

      unawaited(device.secrets.delete(_name));
      device.time.elapse(const Duration(seconds: 10));
      expect(device.copy(), isEmpty);
      device.time.elapse(const Duration(seconds: 2));
      expect(device.copies, isEmpty);
      expect(device.store.values, isEmpty);
      device.time.elapse(const Duration(minutes: 1));
      expect(device.store.calls, ['write $_name', 'delete $_name']);
    });

    // On Linux the plugin asks on the app's only thread, which stands still for
    // as long as the password window of a locked key ring is open.
    _onDevice(
      'but has the app stand still for 40 s: the answer behind the clock '
      'counts',
      (device) {
        device.store.values[_name] = 'old';
        final typed = Completer<void>();
        device.store.always = () => typed.future;
        String? read;
        var written = false;
        unawaited(device.secrets.read(_name).then((value) => read = value));
        unawaited(
          device.secrets.write(_other, 'new').then((_) => written = true),
        );
        device.time.flushMicrotasks();

        device.time.elapseBlocking(const Duration(seconds: 40));
        device.time.elapse(Duration.zero);
        typed.complete();
        device.time.flushMicrotasks();
        expect(read, 'old');
        expect(written, isTrue);
        expect(device.disk.writes, isEmpty);
        expect(device.logged, isEmpty);
      },
    );
  });

  group("another profile's secret", () {
    final hers = ProfileNames.own(
      '00000000000000000000000000000001',
      SecureKeys.traktAccessToken,
    );

    _onDevice('has a name of its own in the store, beside the first one', (
      device,
    ) {
      device.now(device.secrets.write(SecureKeys.traktAccessToken, 'first'));
      device.now(device.secrets.write(hers, 'hers'));
      expect(device.store.values, {
        SecureKeys.traktAccessToken: 'first',
        hers: 'hers',
      });
      device.now(device.secrets.delete(hers));
      expect(
        device.now(device.secrets.read(SecureKeys.traktAccessToken)),
        'first',
      );
    });

    _onDevice('lies in a plain copy where the store refuses, and moves in at a '
        'later launch that never asked for it', (device) {
      device.store.always = _refuses(_refusal);
      device.now(device.secrets.write(hers, 'hers'));
      expect(device.copy(hers), 'hers');
      expect(device.secrets.unprotected, isTrue);

      device
        ..launch()
        ..store.always = _works;
      device.now(device.secrets.settle());
      expect(device.copy(hers), isNull);
      expect(device.store.values, {hers: 'hers'});
      expect(device.secrets.unprotected, isFalse);
    });

    _onDevice('is one of the names that a profile has, and no other is taken', (
      device,
    ) {
      for (final name in [
        ProfileNames.own('00000000000000000000000000000001', _name),
        'profile.x.${SecureKeys.traktAccessToken}',
        'nobody_knows_this',
      ]) {
        expect(SecureKeys.isOne(name), isFalse, reason: name);
      }
    });
  });

  group('a store that refuses', () {
    for (final MapEntry(key: system, value: refusal) in _refusals.entries) {
      _onDevice('($system) has what it was given in a plain copy', (device) {
        final _Device(:secrets, :store) = device;
        store.always = _refuses(refusal);

        device.now(secrets.write(_name, 'old'));
        expect(device.copy(), 'old');
        expect(secrets.unprotected, isTrue);
        expect(device.now(secrets.read(_name)), 'old');

        device.now(secrets.write(_name, 'new'));
        expect(device.copy(), 'new');
        expect(device.now(secrets.read(_name)), 'new');

        device.now(secrets.delete(_name));
        expect(device.copy(), isEmpty, reason: 'it hides what the store has');
        expect(secrets.unprotected, isFalse, reason: 'nothing lies there');
        expect(device.now(secrets.read(_name)), isNull);
      });

      _onDevice('($system) fails a read with its own error', (device) {
        device.store.always = _refuses(refusal);
        expect(
          () => device.now(device.secrets.read(_name)),
          throwsA(same(refusal)),
        );
        expect(device.copies, isEmpty);
      });
    }

    _onDevice('fails the write of what may never lie in a plain copy', (
      device,
    ) {
      final _Device(:secrets, :store) = device;
      const name = SecureKeys.syncSecret;
      Matcher refused() => throwsA(same(_refusal));
      store.always = _refuses(_refusal);
      expect(() => device.now(secrets.write(name, 'new')), refused());
      expect(device.copies, isEmpty);
      expect(device.disk.writes, isEmpty);
      expect(secrets.unprotected, isFalse);

      // A deletion is owed as every other, and hides what is still there.
      store.values[name] = 'old';
      device.now(secrets.delete(name));
      expect(device.now(secrets.read(name)), isNull);
      expect(() => device.now(secrets.write(name, 'new')), refused());
      expect(device.now(secrets.read(name)), isNull);

      store.always = _works;
      device.now(secrets.write(name, 'new'));
      expect(device.copies, isEmpty);
      device.launch();
      device.now(device.secrets.settle());
      expect(device.now(device.secrets.read(name)), 'new');
      expect(store.values[name], 'new');
    });

    // -34018, errSecMissingEntitlement: an app that Apple's licence hasn't signed,
    // or that was signed anew to be sideloaded. No press of anybody's helps there.
    final shutOut = PlatformException(
      code: 'Unexpected security result code',
      details: -34018,
    );
    for (final platform in [TargetPlatform.macOS, TargetPlatform.iOS]) {
      _onDevice('has even that where the keychain shuts the app out '
          '(${platform.name})', (device) {
        _runsOn(platform);
        const name = SecureKeys.syncSecret;
        final heard = <bool>[];
        device.store.always = _refuses(shutOut);
        device.secrets.listen(
          () => heard.add(device.secrets.isInTheOpen(name)),
        );

        device.now(device.secrets.write(name, 'one'));
        expect(device.copy(name), 'one');
        expect(device.now(device.secrets.read(name)), 'one');
        expect(device.secrets.isInTheOpen(name), isTrue);
        expect(device.secrets.unprotected, isFalse, reason: 'no sign-in does');
        expect(heard, [true]);

        device.launch();
        device.store.always = _refuses(shutOut);
        expect(device.now(device.secrets.read(name)), 'one');
        device.now(device.secrets.write(name, 'two'));
        expect(device.copy(name), 'two');
        expect(device.store.values, isEmpty);

        device.now(device.secrets.delete(name));
        expect(device.copy(name), anyOf(isNull, isEmpty));
        expect(device.now(device.secrets.read(name)), isNull);
        expect(device.secrets.isInTheOpen(name), isFalse);
        expect(
          device.logged.join(),
          isNot(anyOf(contains('one'), contains(name))),
        );
      });

      _onDevice('but not where the keychain is only locked, or silent '
          '(${platform.name})', (device) {
        _runsOn(platform);
        const name = SecureKeys.syncSecret;
        final locked = PlatformException(
          code: 'Unexpected security result code',
          details: -25308,
        );
        device.store.always = _refuses(locked);
        expect(
          () => device.now(device.secrets.write(name, 'new')),
          throwsA(same(locked)),
        );
        expect(device.copies, isEmpty);

        device.store.always = _never;
        Object? error;
        unawaited(
          device.secrets
              .write(name, 'new')
              .catchError((Object it) => error = it),
        );
        device.time.elapse(const Duration(seconds: 10));
        expect(error, isA<TimeoutException>());
        expect(device.copies, isEmpty);
      });
    }

    for (final platform in [
      TargetPlatform.android,
      TargetPlatform.linux,
      TargetPlatform.windows,
    ]) {
      _onDevice('and no such answer counts on ${platform.name}', (device) {
        _runsOn(platform);
        device.store.always = _refuses(shutOut);
        expect(
          () => device.now(device.secrets.write(SecureKeys.syncSecret, 'new')),
          throwsA(same(shutOut)),
        );
        expect(device.copies, isEmpty);
      });
    }

    _onDevice('and of one that never answers', (device) {
      device.store.always = _never;
      Object? error;
      unawaited(
        device.secrets
            .write(SecureKeys.syncSecret, 'new')
            .catchError((Object it) => error = it),
      );
      device.time.elapse(const Duration(seconds: 10));
      expect(error, isA<TimeoutException>());
      expect(device.copies, isEmpty);
    });

    _onDevice('(it never answers) has what it was given in a plain copy', (
      device,
    ) {
      device.store.always = _never;
      var done = 0;
      unawaited(device.secrets.write(_name, 'new').then((_) => done++));
      unawaited(device.secrets.delete(_other).then((_) => done++));
      device.time.elapse(const Duration(seconds: 10));

      expect(done, 2, reason: 'two names, so neither waited for the other');
      expect(device.copy(), 'new');
      expect(device.copy(_other), isEmpty);
      expect(device.now(device.secrets.read(_name)), 'new');
      expect(device.now(device.secrets.read(_other)), isNull);
    });

    _onDevice('(it never answers) fails a read after 10 s', (device) {
      device.store.always = _never;
      Object? error;
      unawaited(
        device.secrets
            .read(_name)
            .then<void>(
              (_) => fail('it has no answer'),
              onError: (Object e) => error = e,
            ),
      );
      device.time.elapse(const Duration(seconds: 9));
      expect(error, isNull);
      device.time.elapse(const Duration(seconds: 1));
      expect(error, isA<TimeoutException>());
      expect(device.copies, isEmpty);
    });

    _onDevice('a write of no text is a deletion in the copy', (device) {
      device.store.values[_name] = 'old';
      device.store.next.add(_refuses(_refusal));
      device.now(device.secrets.write(_name, ''));
      expect(device.copy(), isEmpty);

      device.launch();
      expect(device.now(device.secrets.read(_name)), isNull);
      expect(device.store.values, isEmpty);
      expect(device.copies, isEmpty);
    });
  });

  group('whoever listens', () {
    _onDevice('hears once that a secret lies in the open, and once that none '
        'does any more', (device) {
      final _Device(:secrets, :store) = device;
      final heard = <bool>[];
      final stop = secrets.listen(() => heard.add(secrets.unprotected));

      device.now(secrets.write(_name, 'kept'));
      device.now(secrets.delete(_name));
      expect(heard, isEmpty, reason: 'the store took it');

      store.always = _refuses(_refusal);
      device.now(secrets.write(_name, 'one'));
      device.now(secrets.write(_name, 'two'));
      expect(heard, [true]);

      store.always = _works;
      device.now(secrets.settle());
      expect(heard, [true, false]);

      stop();
      store.always = _refuses(_refusal);
      device.now(secrets.write(_name, 'three'));
      expect(heard, hasLength(2));
    });

    _onDevice(
      'hears of a deletion that the store owes: nothing lies open then',
      (device) {
        final _Device(:secrets, :store) = device;
        store.always = _refuses(_refusal);
        device.now(secrets.write(_name, 'one'));
        final heard = <bool>[];
        secrets.listen(() => heard.add(secrets.unprotected));
        device.now(secrets.delete(_name));
        expect(heard, [false]);
      },
    );

    _onDevice(
      'and fails takes nothing from the secret, nor from the next listener',
      (device) {
        final _Device(:secrets, :store) = device;
        final heard = <bool>[];
        secrets
          ..listen(() => throw StateError('its own fault'))
          ..listen(() => heard.add(secrets.unprotected));

        store.always = _refuses(_refusal);
        device.now(secrets.write(_name, 'one'));
        expect(device.copies, [_name]);

        store.always = _works;
        device.now(secrets.settle());
        expect(device.copies, isEmpty);
        expect(store.values, {_name: 'one'});
        expect(heard, [true, false]);
      },
    );
  });

  group('a plain copy', () {
    _onDevice('is what says that the store need not be asked for a name', (
      device,
    ) {
      final _Device(:secrets, :store) = device;
      store.always = _refuses(_refusal);
      device.plant('old');
      expect(device.now(secrets.copied(_name)), isTrue);
      expect(device.now(secrets.copied(_other)), isFalse);
      expect(store.calls, isEmpty);

      device.now(secrets.delete(_name));
      expect(
        device.now(secrets.copied(_name)),
        isTrue,
        reason: 'a deletion that the store owes answers too',
      );
    });

    _onDevice('wins over the store, and moves into it on the first read', (
      device,
    ) {
      device.store.values[_name] = 'old';
      device.plant('new');

      expect(device.now(device.secrets.read(_name)), 'new');
      expect(device.store.values, {_name: 'new'});
      expect(device.copies, isEmpty);
      expect(device.store.calls, ['write $_name'], reason: 'moved in once');
      expect(device.now(device.secrets.read(_name)), 'new');
    });

    _onDevice('that is empty has the secret deleted on the first read', (
      device,
    ) {
      device.store.values[_name] = 'old';
      device.plant('');

      expect(device.now(device.secrets.read(_name)), isNull);
      expect(device.store.values, isEmpty);
      expect(device.copies, isEmpty);
      expect(device.store.calls, ['delete $_name']);
      expect(device.now(device.secrets.read(_name)), isNull);
    });

    _onDevice('is offered to the store once a launch, and no read waits for '
        'it', (device) {
      device.store.always = _never;
      device.plant('new');
      for (var i = 0; i < 3; i++) {
        expect(device.now(device.secrets.read(_name)), 'new');
      }
      device.time.elapse(const Duration(minutes: 1));
      expect(device.now(device.secrets.read(_name)), 'new');
      expect(device.store.calls, ['write $_name']);

      device.launch();
      device.store.always = _refuses(_refusal);
      device.store.calls.clear();
      for (var i = 0; i < 3; i++) {
        expect(device.now(device.secrets.read(_name)), 'new');
      }
      expect(device.store.calls, ['write $_name']);
      expect(device.copy(), 'new');
    });

    _onDevice('of any name: a read offers them all, and the first refusal ends '
        'it', (device) {
      // On Linux each call to a locked key ring opens the system's password
      // window: somebody who closes it isn't asked again for every name.
      device.store.always = _refuses(_refusal);
      for (final name in SecureKeys.all) {
        device.plant('new', name: name);
      }
      for (final name in SecureKeys.all) {
        expect(device.now(device.secrets.read(name)), 'new');
      }
      expect(device.store.calls, hasLength(1));
      expect(device.copies, SecureKeys.all);

      device.launch();
      device.store.always = _works;
      expect(device.now(device.secrets.read(_name)), 'new');
      expect(device.copies, isEmpty);
      expect(device.store.values, {for (final n in SecureKeys.all) n: 'new'});
    });

    _onDevice('goes when a write or a deletion reaches the store', (device) {
      device.store.values.addAll({_name: 'old', _other: 'old'});
      device.plant('older than the write');
      device.plant('older than the deletion', name: _other);

      device.now(device.secrets.write(_name, 'new'));
      device.now(device.secrets.delete(_other));
      expect(device.store.values, {_name: 'new'});
      expect(device.copies, isEmpty);
    });

    _onDevice('that is no text is none', (device) {
      device.store.values[_name] = 'new';
      device.now(device.prefs.setRaw(_name, 7));
      expect(device.now(device.secrets.read(_name)), 'new');
      expect(device.secrets.unprotected, isFalse);
    });
  });

  group('an app killed after any step has the newer value:', () {
    /// [call] on a device with [copy] beside the store's `old`, killed after 0,
    /// 1, 2... steps, whose next launch reads [then], one for each.
    void killed(
      String description,
      Future<void> Function(AppSecrets secrets) call, {
      required List<String?> then,
      String? copy,
      bool refuses = false,
    }) {
      for (final (steps, value) in then.indexed) {
        _onDevice('$description, after $steps', (device) {
          final _Device(:store) = device;
          store.values[_name] = 'old';
          if (copy != null) device.plant(copy);
          if (refuses) store.always = _refuses(_refusal);

          device.power.cutAfter(steps);
          var done = false;
          unawaited(call(device.secrets).then((_) => done = true));
          device.time.elapse(const Duration(seconds: 5));

          // The store is back at the next launch, and takes what it owes.
          store.always = _works;
          device.launch();
          expect(device.now(device.secrets.read(_name)), value);
          expect(device.copies, isEmpty);
          expect(store.values[_name], value);
          if (done) expect(value, then.last, reason: 'done, so it is kept');

          device.launch();
          expect(device.now(device.secrets.read(_name)), value);
        });
      }
    }

    Future<void> write(AppSecrets secrets) => secrets.write(_name, 'new');
    Future<void> delete(AppSecrets secrets) => secrets.delete(_name);
    Future<void> read(AppSecrets secrets) => secrets.read(_name);

    killed('a write', write, then: ['old', 'new']);
    killed(
      'a write the store refuses',
      write,
      refuses: true,
      then: ['old', 'old', 'new'],
    );
    killed(
      'a write beside a copy',
      write,
      copy: 'newer',
      then: ['newer', 'new', 'new', 'new'],
    );
    killed(
      'a write beside a copy, refused',
      write,
      copy: 'newer',
      refuses: true,
      then: ['newer', 'new', 'new'],
    );
    killed('a deletion', delete, then: ['old', null]);
    killed(
      'a deletion the store refuses',
      delete,
      refuses: true,
      then: ['old', 'old', null],
    );
    killed(
      'a deletion beside a copy',
      delete,
      copy: 'newer',
      then: ['newer', null, null, null],
    );
    killed(
      'a deletion beside a copy, refused',
      delete,
      copy: 'newer',
      refuses: true,
      then: ['newer', null, null],
    );
    killed(
      'a copy that moves in',
      read,
      copy: 'newer',
      then: ['newer', 'newer', 'newer'],
    );
    killed(
      'a deletion that is made up for',
      read,
      copy: '',
      then: [null, null, null],
    );
  });

  group('calls for one name', () {
    _onDevice('run one after the other, and the last one wins', (device) {
      device.store.next.addAll([_after(3), _after(1)]);
      unawaited(device.secrets.write(_name, 'old'));
      unawaited(device.secrets.write(_name, 'new'));
      String? read;
      unawaited(device.secrets.read(_name).then((value) => read = value));

      device.time.elapse(const Duration(seconds: 2));
      expect(device.store.calls, ['write $_name'], reason: 'the first is out');
      device.time.elapse(const Duration(seconds: 2));
      expect(device.store.values, {_name: 'new'});
      expect(read, 'new');
      expect(device.copies, isEmpty);
    });

    _onDevice('run one after the other into the copy too', (device) {
      device.store.always = _refuses(_refusal);
      unawaited(device.secrets.write(_name, 'old'));
      unawaited(device.secrets.write(_name, 'new'));
      device.time.flushMicrotasks();
      expect(device.copy(), 'new');

      unawaited(device.secrets.write(_name, 'newest'));
      unawaited(device.secrets.delete(_name));
      device.time.flushMicrotasks();
      expect(device.copy(), isEmpty);
    });

    _onDevice('go on after one that failed', (device) {
      device.store.next.add(_refuses(_refusal));
      final failed = expectLater(
        device.secrets.read(_name),
        throwsA(same(_refusal)),
      );
      expect(device.now(device.secrets.read(_name)), isNull);
      device.now(failed);
    });

    _onDevice("don't hold up another name's", (device) {
      device.store.next.add(_never);
      unawaited(device.secrets.write(_name, 'new'));
      device.now(device.secrets.write(_other, 'new'));
      expect(device.now(device.secrets.read(_other)), 'new');
      expect(device.store.values, {_other: 'new'});
    });
  });

  group('a call that is still out', () {
    _onDevice("doesn't land on top of a newer value", (device) {
      // On its own it lands at 12 s; the newer value waits in the copy.
      device.store.next.add(_after(12));
      unawaited(device.secrets.write(_name, 'old'));
      device.time.elapse(const Duration(seconds: 11));
      device.now(device.secrets.write(_name, 'new'));
      expect(device.store.calls, ['write $_name'], reason: 'not asked again');
      expect(device.copy(), 'new');
      expect(device.now(device.secrets.read(_name)), 'new');

      device.time.elapse(const Duration(seconds: 1));
      expect(device.store.calls, ['write $_name', 'write $_name']);
      expect(device.store.values, {_name: 'new'});
      expect(device.copies, isEmpty);
      expect(device.now(device.secrets.read(_name)), 'new');
    });

    _onDevice("doesn't bring back a deleted value", (device) {
      device.store.next.add(_after(12));
      unawaited(device.secrets.write(_name, 'old'));
      device.time.elapse(const Duration(seconds: 11));
      device.now(device.secrets.delete(_name));
      expect(device.now(device.secrets.read(_name)), isNull);

      device.time.elapse(const Duration(seconds: 1));
      expect(device.store.values, isEmpty);
      expect(device.copies, isEmpty);
      expect(device.now(device.secrets.read(_name)), isNull);
    });

    _onDevice('has a read without a copy fail at once, and a write go into the '
        'copy', (device) {
      device.store.values[_name] = 'old';
      device.store.next.add(_after(12));
      unawaited(
        expectLater(
          device.secrets.read(_name),
          throwsA(isA<TimeoutException>()),
        ),
      );
      device.time.elapse(const Duration(seconds: 11));
      expect(
        () => device.now(device.secrets.read(_name)),
        throwsA(isA<TimeoutException>()),
      );
      device.now(device.secrets.write(_name, 'new'));
      expect(device.copy(), 'new');
      expect(device.store.calls, ['read $_name']);

      // The read is back, so the store gets what it missed.
      device.time.elapse(const Duration(seconds: 1));
      expect(device.store.values, {_name: 'new'});
      expect(device.copies, isEmpty);
    });

    _onDevice('and is refused in the end has the store asked once more, not '
        'for ever', (device) {
      device.store.next.addAll([
        _after(12, _refuses(_refusal)),
        _after(12, _refuses(_refusal)),
      ]);
      unawaited(device.secrets.write(_name, 'new'));
      device.time.elapse(const Duration(minutes: 5));
      expect(device.store.calls, ['write $_name', 'write $_name']);
      expect(device.copy(), 'new');

      // Nothing is out any more, so a write goes to the store again.
      device.now(device.secrets.write(_name, 'newer'));
      expect(device.store.values, {_name: 'newer'});
      expect(device.copies, isEmpty);
    });

    _onDevice('and is refused in the end has the copy taken by a store that is '
        'back', (device) {
      device.store.next.add(_after(12, _refuses(_refusal)));
      unawaited(device.secrets.write(_name, 'new'));
      device.time.elapse(const Duration(seconds: 12));
      expect(device.store.values, {_name: 'new'});
      expect(device.copies, isEmpty);
    });

    _onDevice('as the copy moves in: a newer write is moved in after it', (
      device,
    ) {
      device.store.next.add(_after(3));
      device.plant('old');
      expect(device.now(device.secrets.read(_name)), 'old');
      var written = false;
      unawaited(device.secrets.write(_name, 'new').then((_) => written = true));
      device.time.flushMicrotasks();
      expect(device.copy(), 'new');
      expect(device.now(device.secrets.read(_name)), 'new');

      device.time.elapse(const Duration(seconds: 3));
      expect(written, isTrue);
      expect(device.store.values, {_name: 'new'});
      expect(device.copies, isEmpty);
    });
  });

  group('settling', () {
    _onDevice('moves the copies in, one name after another', (device) {
      device.store.values[_other] = 'old';
      device.store.always = _after(1);
      device.plant('new');
      device.plant('', name: _other);
      device.plant('new', name: SecureKeys.playerOsPass);

      var settled = false;
      unawaited(device.secrets.settle().then((_) => settled = true));
      device.time.flushMicrotasks();
      expect(device.store.calls, hasLength(1));
      device.time.elapse(const Duration(seconds: 2));
      expect(device.store.calls, hasLength(3));
      expect(settled, isFalse);
      device.time.elapse(const Duration(seconds: 1));
      expect(settled, isTrue);
      expect(device.copies, isEmpty);
      expect(device.store.values, {
        _name: 'new',
        SecureKeys.playerOsPass: 'new',
      });
      expect(device.secrets.unprotected, isFalse);
    });

    _onDevice('ends at the first refusal', (device) {
      device.store.always = _refuses(_refusal);
      device.plant('new');
      device.plant('new', name: _other);
      device.now(device.secrets.settle());
      expect(device.store.calls, hasLength(1));
      expect(device.copies, hasLength(2));

      // Asked again, it tries again.
      device.store.always = _works;
      device.now(device.secrets.settle());
      expect(device.copies, isEmpty);
    });

    _onDevice('ends at a store that never answers, after 10 s, and at once '
        'the next time', (device) {
      device.store.always = _never;
      device.plant('new');
      device.plant('new', name: _other);
      var settled = false;
      unawaited(device.secrets.settle().then((_) => settled = true));
      device.time.elapse(const Duration(seconds: 9));
      expect(settled, isFalse);
      device.time.elapse(const Duration(seconds: 1));
      expect(settled, isTrue);

      device.now(device.secrets.settle());
      expect(device.store.calls, hasLength(1));
      expect(device.copies, hasLength(2));
    });

    _onDevice('goes on after the app stood still for 40 s', (device) {
      final typed = Completer<void>();
      device.store.next.add(() => typed.future);
      device.plant('new');
      device.plant('new', name: _other);
      var settled = false;
      unawaited(device.secrets.settle().then((_) => settled = true));
      device.time.flushMicrotasks();

      device.time.elapseBlocking(const Duration(seconds: 40));
      device.time.elapse(Duration.zero);
      typed.complete();
      device.time.flushMicrotasks();
      expect(settled, isTrue);
      expect(device.copies, isEmpty);
      expect(device.logged, isEmpty);
    });

    _onDevice("doesn't take the store for silent while the settings are still "
        'removing the copy', (device) {
      device.plant('new');
      device.store.next.add(_after(9));
      device.disk.ready = _after(2);
      var settled = false;
      unawaited(device.secrets.settle().then((_) => settled = true));
      device.time.elapse(const Duration(seconds: 10));
      expect(settled, isFalse);
      device.time.elapse(const Duration(seconds: 1));
      expect(settled, isTrue);
      expect(device.copies, isEmpty);
      expect(device.logged, isEmpty);

      // It is asked again as soon as there is something for it.
      device.disk.ready = _works;
      device.plant('newer');
      device.now(device.secrets.settle());
      expect(device.store.values, {_name: 'newer'});
      expect(device.copies, isEmpty);
    });

    _onDevice('waits for a copy that a read has offered already', (device) {
      device.store.always = _after(3);
      device.plant('new');
      device.now(device.secrets.read(_name));
      var settled = false;
      unawaited(device.secrets.settle().then((_) => settled = true));
      device.time.elapse(const Duration(seconds: 3));
      expect(settled, isTrue);
      expect(device.store.calls, ['write $_name']);
      expect(device.copies, isEmpty);
    });
  });

  group('settings that refuse a write', () {
    _onDevice('after the store did fail the call: nothing keeps the value', (
      device,
    ) {
      device.store.always = _refuses(_refusal);
      device.disk.refuses = (_) => true;
      final full = throwsA(
        isA<PlatformException>().having((e) => e.code, 'code', 'disk full'),
      );
      expect(() => device.now(device.secrets.write(_name, 'new')), full);
      expect(() => device.now(device.secrets.delete(_other)), full);

      // Later calls aren't held up by it.
      device.disk.refuses = (_) => false;
      device.now(device.secrets.write(_name, 'newer'));
      device.launch();
      expect(device.now(device.secrets.read(_name)), 'newer');
    });

    _onDevice('fail a write beside a copy, whose older value stays', (device) {
      device.plant('old');
      device.disk.refuses = (value) => value == 'new';
      expect(
        () => device.now(device.secrets.write(_name, 'new')),
        throwsA(isA<PlatformException>()),
      );
      expect(device.store.calls, isEmpty);
    });

    _onDevice("keep a copy they can't remove, and the newer value still wins", (
      device,
    ) {
      device.plant('old');
      device.disk.refuses = (value) => value == null;
      expect(device.now(device.secrets.read(_name)), 'old');
      expect(device.store.values, {_name: 'old'});
      expect(device.secrets.unprotected, isTrue, reason: 'it lies there still');

      // Were it taken for gone, this would go to the store alone, and the next
      // launch would read the old copy.
      device.now(device.secrets.write(_name, 'new'));
      device.launch();
      expect(device.now(device.secrets.read(_name)), 'new');
    });
  });

  group('the log', () {
    _onDevice('says which call was refused and how, once, and neither the name '
        'nor the value', (device) {
      const value = 'made-up value';
      PlatformException refusal(String code, {Object? details}) =>
          PlatformException(
            code: code,
            message: '$_name is $value',
            details: details,
          );
      device.store.always = _refuses(
        refusal('Libsecret error', details: '$_name is $value'),
      );
      for (var i = 0; i < 2; i++) {
        expect(
          () => device.now(device.secrets.read(_name)),
          throwsA(isA<PlatformException>()),
        );
      }
      device.now(device.secrets.write(_name, value));
      device.now(device.secrets.read(_name));
      device.now(device.secrets.settle());
      device.store.always = _refuses(
        refusal('Unexpected security result code', details: -34018),
      );
      device.now(device.secrets.delete(_name));
      device.store.always = _never;
      unawaited(device.secrets.write(_other, value));
      device.time.elapse(const Duration(seconds: 10));

      expect(device.logged, [
        'warning: Secure store: a read was refused '
            '(PlatformException, Libsecret error)',
        'warning: Secure store: a write was refused '
            '(PlatformException, Libsecret error)',
        'warning: Secure store: a delete was refused '
            '(PlatformException, Unexpected security result code, -34018)',
        'warning: Secure store: a write was refused (TimeoutException)',
      ]);
    });

    _onDevice("says when a copy can't be removed", (device) {
      device.plant('new');
      device.disk.refuses = (value) => value == null;
      device.now(device.secrets.settle());
      expect(device.logged, [
        'warning: Secure store: a plain copy could not be removed '
            '(PlatformException, disk full)',
      ]);
    });
  });

  _onDevice('a name that is none of the 14 fails, and nothing keeps it', (
    device,
  ) {
    const foreign = 'theme_mode';
    for (final call in [
      () => device.secrets.read(foreign),
      () => device.secrets.write(foreign, 'new'),
      () => device.secrets.delete(foreign),
    ]) {
      expect(() => device.now(call()), throwsArgumentError);
    }
    expect(device.store.calls, isEmpty);
    expect(device.disk.writes, isEmpty);
  });
}
