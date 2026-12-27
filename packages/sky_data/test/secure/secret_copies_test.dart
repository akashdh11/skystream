// Where the plain copies lie of what a secure store refuses (plan 6E, task
// 6E-5c): on Android in a file of their own, which the system's backup leaves
// out, and everywhere else among the settings.
//
// A test runs on a _Device, whose settings, copies' file and secure store
// outlive a launch, in fake time. The real file is copies_file_test.dart's.
// Every value is made up.
import 'dart:async';
import 'dart:io' show Directory;

import 'package:fake_async/fake_async.dart';
import 'package:flutter/foundation.dart'
    show
        TargetPlatform,
        debugDefaultTargetPlatformOverride,
        defaultTargetPlatform;
import 'package:flutter/services.dart' show PlatformException;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:shared_preferences_platform_interface/types.dart';
import 'package:sky_data/sky_data.dart';

const String _name = SecureKeys.debridApiKey;
const String _other = SecureKeys.traktAccessToken;
const String _third = SecureKeys.playerOsPass;

/// The plugin of the settings.
base class _Settings extends SharedPreferencesAsyncPlatform {
  final Map<String, Object> entries = {};

  @override
  Future<Map<String, Object>> getPreferences(
    GetPreferencesParameters parameters,
    SharedPreferencesOptions options,
  ) async => {...entries};

  @override
  Future<void> setString(
    String key,
    String value,
    SharedPreferencesOptions options,
  ) async => entries[key] = value;

  @override
  Future<void> setStringList(
    String key,
    List<String> value,
    SharedPreferencesOptions options,
  ) async => entries[key] = value;

  @override
  Future<void> clear(
    ClearPreferencesParameters parameters,
    SharedPreferencesOptions options,
  ) async => entries.removeWhere(
    (name, _) => parameters.filter.allowList!.contains(name),
  );

  /// The app's secrets are texts: nothing else is asked for.
  @override
  Object? noSuchMethod(Invocation invocation) =>
      throw UnsupportedError('${invocation.memberName}');
}

/// The copies' file on the disk.
class _File {
  Map<String, String> texts = {};

  /// How often it was opened.
  int openings = 0;

  /// What opening it waits for, or fails with.
  Future<void> Function() ready = () async {};

  /// How long a change to it takes.
  Duration takes = Duration.zero;

  Future<CopiesShelf> open() async {
    openings++;
    await ready();
    return _OpenFile(this);
  }
}

class _OpenFile implements CopiesShelf {
  _OpenFile(this._file);

  final _File _file;

  @override
  Iterable<String> get names => _file.texts.keys;

  @override
  String? operator [](String name) => _file.texts[name];

  @override
  Future<void> put(String name, String? text) async {
    if (_file.takes > Duration.zero) await Future<void>.delayed(_file.takes);
    _file.texts.remove(name);
    if (text != null) _file.texts[name] = text;
  }
}

/// The platform's secure store.
class _Store implements SecureStore {
  final Map<String, String> values = {};
  final List<String> calls = [];

  /// Whether it refuses every call.
  bool refuses = false;

  /// How long it takes to answer.
  Duration takes = Duration.zero;

  Future<T> _asked<T>(String call, String name, T Function() land) async {
    calls.add('$call $name');
    if (takes > Duration.zero) await Future<void>.delayed(takes);
    if (refuses) throw PlatformException(code: 'no keystore');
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
    SharedPreferencesAsyncPlatform.instance = _plugin;
    launch();
  }

  final FakeAsync time;
  final _Settings _plugin = _Settings();
  final _File file = _File();
  final _Store store = _Store();

  late SecretCopies copies;
  late AppSecrets secrets;
  final List<String> logged = [];

  /// Starts the app anew. What an earlier launch had in memory is gone.
  void launch() {
    final settings = now(Preferences.open());
    copies = defaultTargetPlatform == TargetPlatform.android
        ? SecretCopies.apart(file.open, settings: settings)
        : SecretCopies.onThisPlatform(settings, support: Directory('none'));
    restart();
  }

  /// The app's root goes and comes, and the copies stay.
  void restart() => secrets = AppSecrets(
    store: store,
    copies: copies,
    log: (level, message) => logged.add('${level.name}: $message'),
  );

  /// What [future] comes to while no time passes.
  T now<T>(Future<T> future) {
    final answer = _Answer(future);
    time.flushMicrotasks();
    return answer.value;
  }

  /// What is on the disk among the settings.
  Map<String, Object> get settings => _plugin.entries;
}

/// What a call came to so far.
class _Answer<T> {
  _Answer(Future<T> future) {
    future.then<void>(
      (value) => _result = () => value,
      onError: (Object error, StackTrace stack) {
        this.error = error;
        _result = () => Error.throwWithStackTrace(error, stack);
      },
    );
  }

  T Function()? _result;
  Object? error;

  bool get came => _result != null;
  T get value => (_result ?? () => fail('it waits'))();
}

/// A test in fake time, on a device of its own that runs [platform].
void _on(
  TargetPlatform platform,
  String description,
  void Function(_Device device) body,
) => test('$description (${platform.name})', () {
  debugDefaultTargetPlatformOverride = platform;
  addTearDown(() => debugDefaultTargetPlatformOverride = null);
  fakeAsync((time) {
    body(_Device(time));
    // What is still out may land, and must not end in an error nobody catches.
    time.elapse(const Duration(minutes: 1));
  });
});

/// What [future] fails with, at once.
Object? _failed(_Device device, Future<void> future) {
  final answer = _Answer(future);
  device.time.flushMicrotasks();
  return answer.error;
}

void _onAndroid(String description, void Function(_Device device) body) =>
    _on(TargetPlatform.android, description, body);

void main() {
  final plugin = SharedPreferencesAsyncPlatform.instance;
  tearDown(() => SharedPreferencesAsyncPlatform.instance = plugin);

  group('what the store refuses', () {
    _onAndroid('lies in the copies\' own file, and never among the settings', (
      device,
    ) {
      device.store.refuses = true;
      device.now(device.secrets.write(_name, 'first'));
      expect(device.file.texts, {_name: 'first'});
      device.now(device.secrets.write(_name, 'second'));
      device.now(device.secrets.write(_other, 'third'));
      device.now(device.secrets.delete(_other));
      expect(device.file.texts, {_name: 'second', _other: ''});
      expect(device.settings, isEmpty);
      expect(device.secrets.unprotected, isTrue);

      // The next launch finds it, by the first read there is.
      device.launch();
      expect(device.now(device.secrets.read(_name)), 'second');
      expect(device.now(device.secrets.read(_other)), isNull);

      // And a store that works again has it, with no copy left anywhere.
      device.store.refuses = false;
      device.launch();
      expect(device.now(device.secrets.read(_name)), 'second');
      expect(device.store.values, {_name: 'second'});
      expect(device.file.texts, isEmpty);
      expect(device.settings, isEmpty);
    });

    for (final platform in [
      TargetPlatform.iOS,
      TargetPlatform.macOS,
      TargetPlatform.windows,
      TargetPlatform.linux,
    ]) {
      _on(platform, 'lies among the settings, and nothing else is opened', (
        device,
      ) {
        device.store.refuses = true;
        expect(device.copies.open(), isNull);
        device.now(device.secrets.write(_name, 'first'));
        expect(device.settings, {_name: 'first'});
        expect(device.file.openings, 0);
      });
    }
  });

  _onAndroid('a store that takes everything has nothing written anywhere', (
    device,
  ) {
    for (final name in SecureKeys.all) {
      device.now(device.secrets.write(name, 'old'));
      device.now(device.secrets.write(name, 'new'));
      expect(device.now(device.secrets.read(name)), 'new');
      device.now(device.secrets.delete(name));
    }
    device.now(device.secrets.settle());
    expect(device.file.texts, isEmpty);
    expect(device.settings, isEmpty);
    expect(device.logged, isEmpty);
  });

  group('a deletion that the store owes', () {
    _on(TargetPlatform.iOS, 'is known until the store has done it', (device) {
      expect(device.copies.owesDeletion, isFalse);
      device.store.refuses = true;
      device.now(device.secrets.write(_name, 'first'));
      expect(device.copies.owesDeletion, isFalse, reason: 'a value waits');
      device.now(device.secrets.delete(_other));
      expect(device.copies.owesDeletion, isTrue);

      device.launch();
      expect(device.copies.owesDeletion, isTrue);
      device.store.refuses = false;
      device.now(device.secrets.settle());
      expect(device.copies.owesDeletion, isFalse);
    });

    _onAndroid('is known once the file is open, and nobody opens it for that', (
      device,
    ) {
      device.file.texts = {_name: ''};
      expect(device.copies.owesDeletion, isFalse);
      expect(device.file.openings, 0);
      device.store.refuses = true;
      device.now(device.secrets.read(_name));
      expect(device.copies.owesDeletion, isTrue);
    });
  });

  group('the file is opened', () {
    _onAndroid('by the first call for a secret, and once', (device) {
      device.time.elapse(const Duration(minutes: 5));
      expect(device.file.openings, 0, reason: 'nobody asked for a secret');

      final both = [
        _Answer(device.secrets.read(_name)),
        _Answer(device.secrets.read(_other)),
      ];
      device.time.flushMicrotasks();
      expect(both.every((answer) => answer.came), isTrue);
      device.now(device.secrets.write(_name, 'new'));
      expect(device.file.openings, 1);
    });

    _onAndroid('in its own time: each call waits for it, and in order', (
      device,
    ) {
      device.file.texts = {_name: 'copied'};
      device.store.refuses = true;
      device.file.ready = () => Future.delayed(const Duration(seconds: 3));

      final before = _Answer(device.secrets.read(_name));
      final write = _Answer(device.secrets.write(_name, 'new'));
      final after = _Answer(device.secrets.read(_name));
      device.time.elapse(const Duration(seconds: 2));
      expect([before.came, write.came, after.came], everyElement(isFalse));
      expect(device.store.calls, isEmpty);

      device.time.elapse(const Duration(seconds: 1));
      expect(before.value, 'copied');
      expect(after.value, 'new');
      expect(device.file.texts, {_name: 'new'});
      expect(device.file.openings, 1);
      expect(device.logged, hasLength(1), reason: 'the refusal, and no more');
    });

    _onAndroid('once, also with a Restart in the middle of it', (device) {
      device.file.texts = {_name: 'copied'};
      device.store.refuses = true;
      device.file.ready = () => Future.delayed(const Duration(seconds: 3));
      final before = _Answer(device.secrets.write(_other, 'new'));
      device.time.elapse(const Duration(seconds: 1));

      device.restart();
      final after = _Answer(device.secrets.read(_name));
      device.time.elapse(const Duration(seconds: 2));
      expect(before.came, isTrue);
      expect(after.value, 'copied');
      expect(device.now(device.secrets.read(_other)), 'new');
      expect(device.file.texts, {_name: 'copied', _other: 'new'});
      expect(device.file.openings, 1);
    });
  });

  group('a file that', () {
    final failures = <String, Future<void> Function()>{
      "can't be read": () async => throw PlatformException(code: 'unreadable'),
      'gives no answer': () => Completer<void>().future,
    };
    for (final MapEntry(key: how, value: ready) in failures.entries) {
      _onAndroid('$how: a store that works does without it', (device) {
        device.file.ready = ready;
        device.store.values[_name] = 'kept';
        expect(device.secrets.copiesFailed, isFalse);
        final read = _Answer(device.secrets.read(_name));
        device.time.elapse(AppSecrets.patience);
        expect(read.value, 'kept');
        expect(device.secrets.copiesFailed, isTrue);

        // From here on nobody waits for it, or asks for it again.
        device.now(device.secrets.write(_name, 'new'));
        expect(device.now(device.secrets.read(_name)), 'new');
        device.restart();
        expect(device.now(device.secrets.read(_name)), 'new');
        expect(device.file.openings, 1);
        expect(device.settings, {
          SecretCopies.overtakenName: [_name],
        }, reason: 'the name, for the next launch, and no value');
      });

      _onAndroid('$how: what the store refuses fails, and says so', (device) {
        device.file.ready = ready;
        device.store.refuses = true;
        final write = _Answer(device.secrets.write(_name, 'made-up'));
        device.time.elapse(AppSecrets.patience);
        expect(write.came, isTrue);
        expect(write.error, same(device.copies.failure));
        expect(write.error, isNotNull);
        expect(device.settings, isEmpty);

        final again = _Answer(device.secrets.write(_other, 'made-up'));
        device.time.flushMicrotasks();
        expect(again.error, same(device.copies.failure));

        // A line for the file and one for the store, with nobody's secret.
        expect(device.logged, hasLength(2));
        for (final line in device.logged) {
          expect(line, isNot(contains('made-up')));
          for (final name in SecureKeys.all) {
            expect(line, isNot(contains(name)));
          }
        }
      });
    }

    _onAndroid('answers after 12 s stays out, and what lies in it is older '
        'than what the store has taken since', (device) {
      device.file.texts = {
        _name: 'copied',
        _other: 'copied too',
        _third: 'as it was',
      };
      device.file.ready = () => Future.delayed(const Duration(seconds: 12));
      final write = _Answer(device.secrets.write(_name, 'new'));
      device.time.elapse(AppSecrets.patience);
      expect(write.came, isTrue);
      device.time.elapse(const Duration(seconds: 10));
      expect(device.now(device.secrets.read(_name)), 'new');
      device.now(device.secrets.delete(_other));
      expect(device.store.values, {_name: 'new'});
      expect(device.file.openings, 1);

      // Another launch that can't open it changes nothing about that.
      device.file.ready = () async => throw PlatformException(code: 'again');
      device.launch();
      expect(device.now(device.secrets.read(_name)), 'new');

      // The first one that can: the new value stands, who signed out stays
      // signed out, and the copy nobody has overtaken is still the newest.
      device.file.ready = () async {};
      device.launch();
      expect(device.now(device.secrets.read(_name)), 'new');
      expect(device.now(device.secrets.read(_other)), isNull);
      expect(device.now(device.secrets.read(_third)), 'as it was');
      expect(device.store.values, {_name: 'new', _third: 'as it was'});
      expect(device.file.texts, isEmpty);
      expect(device.settings, isEmpty);
    });

    _onAndroid('did not open: what the store does after its call was given up '
        'is newer than the copy too', (device) {
      device.file
        ..texts = {_name: 'copied', _other: 'copied too'}
        ..ready = () async => throw PlatformException(code: 'closed');
      device.store
        ..values[_name] = 'old'
        ..takes = const Duration(seconds: 12);
      final signOut = _Answer(device.secrets.delete(_name));
      device.time.elapse(AppSecrets.patience);
      expect(signOut.error, isNotNull);
      device.time.elapse(const Duration(seconds: 2));
      expect(device.store.values, isEmpty);

      device.store.takes = Duration.zero;
      device.file.ready = () async {};
      device.launch();
      expect(device.now(device.secrets.read(_name)), isNull);
      expect(device.now(device.secrets.read(_other)), 'copied too');
      expect(device.settings, isEmpty);
    });

    _onAndroid('drops the overtaken copies too slowly, and what was noted '
        'meanwhile stays noted', (device) {
      device.file
        ..texts = {_name: 'copied', _other: 'copied too'}
        ..ready = () async => throw PlatformException(code: 'closed');
      device.now(device.secrets.write(_name, 'new'));

      // It opens, and the change to it takes 12 s: given up after 10.
      device.file
        ..ready = () async {}
        ..takes = const Duration(seconds: 12);
      device.launch();
      final write = _Answer(device.secrets.write(_other, 'new too'));
      device.time.elapse(AppSecrets.patience);
      expect((write.came, write.error), (true, null));
      device.time.elapse(const Duration(seconds: 2));
      expect(device.settings, {
        SecretCopies.overtakenName: [_other],
      });

      device.file.takes = Duration.zero;
      device.launch();
      expect(device.now(device.secrets.read(_name)), 'new');
      expect(device.now(device.secrets.read(_other)), 'new too');
      expect(device.file.texts, isEmpty);
      expect(device.settings, isEmpty);
    });

    _onAndroid('did not open leaves a copy alone that the store refused to '
        'replace', (device) {
      device.file.texts = {_name: 'copied'};
      device.file.ready = () async => throw PlatformException(code: 'closed');
      device.store.refuses = true;
      expect(
        _failed(device, device.secrets.write(_name, 'new')),
        same(device.copies.failure),
      );
      expect(device.settings, isEmpty);

      device.file.ready = () async {};
      device.launch();
      expect(device.now(device.secrets.read(_name)), 'copied');
    });

    _onAndroid('opens again keeps the copies made from then on', (device) {
      device.file.ready = () async => throw PlatformException(code: 'closed');
      device.now(device.secrets.write(_name, 'first'));

      device.file.ready = () async {};
      device.store.refuses = true;
      device.launch();
      device.now(device.secrets.write(_name, 'second'));
      expect(device.file.texts, {_name: 'second'});

      device.launch();
      expect(device.now(device.secrets.read(_name)), 'second');
    });
  });
}
