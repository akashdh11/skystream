import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show PlatformException;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_android/shared_preferences_android.dart';
import 'package:shared_preferences_foundation/shared_preferences_foundation.dart';
import 'package:shared_preferences_linux/shared_preferences_linux.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:shared_preferences_platform_interface/types.dart';
import 'package:shared_preferences_windows/shared_preferences_windows.dart';
import 'package:sky_data/sky_data.dart';

/// An in-memory platform that records how it is called.
base class _RecordingPlatform extends InMemorySharedPreferencesAsync {
  _RecordingPlatform([super.data = const <String, Object>{}])
    : super.withData();

  /// The options of every load, write and clear, in order.
  final List<SharedPreferencesOptions> seenOptions = [];

  /// The allow list of every load.
  final List<Set<String>?> loads = [];

  /// Every write and remove, in order, as (method, key). A remove is a clear of
  /// the one key. A clear with no allow list wipes the whole store, and is
  /// recorded as ('clear', null).
  final List<(String, String?)> calls = [];

  void _write(String method, String key, SharedPreferencesOptions options) {
    seenOptions.add(options);
    calls.add((method, key));
  }

  @override
  Future<Map<String, Object>> getPreferences(
    GetPreferencesParameters parameters,
    SharedPreferencesOptions options,
  ) {
    seenOptions.add(options);
    loads.add(parameters.filter.allowList);
    return super.getPreferences(parameters, options);
  }

  @override
  Future<bool> setString(
    String key,
    String value,
    SharedPreferencesOptions options,
  ) {
    _write('setString', key, options);
    return super.setString(key, value, options);
  }

  @override
  Future<bool> setBool(
    String key,
    bool value,
    SharedPreferencesOptions options,
  ) {
    _write('setBool', key, options);
    return super.setBool(key, value, options);
  }

  @override
  Future<bool> setInt(String key, int value, SharedPreferencesOptions options) {
    _write('setInt', key, options);
    return super.setInt(key, value, options);
  }

  @override
  Future<bool> setDouble(
    String key,
    double value,
    SharedPreferencesOptions options,
  ) {
    _write('setDouble', key, options);
    return super.setDouble(key, value, options);
  }

  @override
  Future<bool> setStringList(
    String key,
    List<String> value,
    SharedPreferencesOptions options,
  ) {
    _write('setStringList', key, options);
    return super.setStringList(key, value, options);
  }

  @override
  Future<bool> clear(
    ClearPreferencesParameters parameters,
    SharedPreferencesOptions options,
  ) {
    seenOptions.add(options);
    final keys = parameters.filter.allowList;
    if (keys == null) {
      calls.add(('clear', null));
    } else {
      calls.addAll([for (final key in keys) ('remove', key)]);
    }
    return super.clear(parameters, options);
  }
}

/// A platform that answers a write when [answer] does, or refuses it.
base class _SlowPlatform extends InMemorySharedPreferencesAsync {
  _SlowPlatform() : super.empty();

  Completer<void>? answer;
  bool refuses = false;

  @override
  Future<bool> setString(
    String key,
    String value,
    SharedPreferencesOptions options,
  ) async {
    if (refuses) throw PlatformException(code: 'full');
    final done = answer;
    if (done != null) await done.future;
    return super.setString(key, value, options);
  }

  @override
  Future<bool> clear(
    ClearPreferencesParameters parameters,
    SharedPreferencesOptions options,
  ) async {
    if (refuses) throw PlatformException(code: 'full');
    return super.clear(parameters, options);
  }
}

/// A platform whose string writes always fail.
base class _FullDisk extends InMemorySharedPreferencesAsync {
  _FullDisk() : super.empty();

  @override
  Future<bool> setString(
    String key,
    String value,
    SharedPreferencesOptions options,
  ) => Future<bool>.error(StateError('disk full'));
}

/// What [stream] has emitted so far, in order. The listener is canceled when
/// the test ends.
List<T> _collect<T>(Stream<T> stream) {
  final events = <T>[];
  final subscription = stream.listen(events.add);
  addTearDown(subscription.cancel);
  return events;
}

void main() {
  late Preferences prefs;

  setUp(() async {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    prefs = await Preferences.open();
  });

  group('peek', () {
    test('get is peek', () async {
      expect(prefs.get(PrefKeys.downloadConcurrency), 3);
      await prefs.set(PrefKeys.downloadConcurrency, 5);
      expect(prefs.get(PrefKeys.downloadConcurrency), 5);
      expect(prefs.get(PrefKeys.themeMode), isNull);
    });

    test('peek coerces an int stored for a double key', () async {
      await prefs.setRaw('player_sub_size', 24);
      final size = prefs.peek(PrefKeys.playerSubSize);
      expect(size, isA<double>());
      expect(size, 24.0);
    });

    test('a whole double stored for an int key reads as that int', () async {
      await prefs.setRaw('player_seek_duration', 30.0);
      final seek = prefs.peek(PrefKeys.playerSeekDuration);
      expect(seek, isA<int>());
      expect(seek, 30);
      await prefs.setRaw('player_buffer_override_mb', 512.0);
      expect(prefs.peek(PrefKeys.playerBufferOverrideMb), 512);
    });

    test('a double that is not a whole int reads as the default', () async {
      for (final odd in <double>[
        12.5,
        double.nan,
        double.infinity,
        double.negativeInfinity,
        1e30,
        -1e30,
      ]) {
        await prefs.setRaw('player_seek_duration', odd);
        expect(prefs.peek(PrefKeys.playerSeekDuration), 10, reason: '$odd');
      }
      await prefs.setRaw('player_buffer_override_mb', 512.5);
      expect(prefs.peek(PrefKeys.playerBufferOverrideMb), isNull);
    });

    test('a wrong-typed value reads as the default', () async {
      await prefs.setRaw('download_concurrency', 'x');
      expect(prefs.peek(PrefKeys.downloadConcurrency), 3);

      // A bool is neither an int nor a number to read as one.
      await prefs.setRaw('download_concurrency', true);
      expect(prefs.peek(PrefKeys.downloadConcurrency), 3);

      await prefs.setRaw('default_home_screen', 5);
      expect(prefs.peek(PrefKeys.defaultHomeScreen), '/home');

      await prefs.setRaw('default_home_screen', ['/x']);
      expect(prefs.peek(PrefKeys.defaultHomeScreen), '/home');

      // 0 is not false: the default is true, not a truthiness of the int.
      await prefs.setRaw('watch_history_enabled', 0);
      expect(prefs.peek(PrefKeys.watchHistoryEnabled), isTrue);

      await prefs.setRaw('dev_qoe_log', 'true');
      expect(prefs.peek(PrefKeys.devQoeLog), isFalse);

      await prefs.setRaw('player_sub_size', 'big');
      expect(prefs.peek(PrefKeys.playerSubSize), 22.0);
      await prefs.setRaw('player_sub_size', true);
      expect(prefs.peek(PrefKeys.playerSubSize), 22.0);

      await prefs.setRaw('theme_mode', 3);
      expect(prefs.peek(PrefKeys.themeMode), isNull);

      await prefs.setRaw('player_buffer_override_mb', 'auto');
      expect(prefs.peek(PrefKeys.playerBufferOverrideMb), isNull);
    });

    test('a mismatch is left stored, not repaired', () async {
      await prefs.setRaw('download_concurrency', 'x');
      expect(prefs.peek(PrefKeys.downloadConcurrency), 3);
      expect(prefs.peekRaw('download_concurrency'), 'x');
    });

    test('reads what the store already held when it was opened', () async {
      SharedPreferencesAsyncPlatform.instance =
          InMemorySharedPreferencesAsync.withData({
            'theme_mode': 'light',
            'download_concurrency': 7,
            'player_sub_size': 30.5,
            'custom_base_url_com.z': 'https://z',
            'a_key_nobody_declared': 'kept',
          });
      final opened = await Preferences.open();
      expect(opened.peek(PrefKeys.themeMode), 'light');
      expect(opened.peek(PrefKeys.downloadConcurrency), 7);
      expect(opened.peek(PrefKeys.playerSubSize), 30.5);
      // No allow list: keys that are built at run time load too.
      expect(opened.peek(PrefKeys.customBaseUrl('com.z')), 'https://z');
      expect(opened.peekRaw('a_key_nobody_declared'), 'kept');
    });

    test('open loads every key, with no allow list', () async {
      final platform = _RecordingPlatform();
      SharedPreferencesAsyncPlatform.instance = platform;
      await Preferences.open();
      expect(platform.loads, [isNull]);
    });
  });

  group('exactNumberAs', () {
    test('an int reads as a double, and a whole double as an int', () {
      expect(exactNumberAs<double>(24), isA<double>());
      expect(exactNumberAs<double>(24), 24.0);
      expect(exactNumberAs<int>(30.0), isA<int>());
      expect(exactNumberAs<int>(30.0), 30);
      expect(exactNumberAs<int?>(-512.0), -512);
      expect(exactNumberAs<int>(9007199254740992.0), 9007199254740992);
    });

    test('null when the number does not convert exactly', () {
      for (final odd in <double>[
        12.5,
        double.nan,
        double.infinity,
        double.negativeInfinity,
        1e30,
        -1e30,
      ]) {
        expect(exactNumberAs<int>(odd), isNull, reason: '$odd');
      }
    });

    test('null when there is nothing to convert', () {
      // Already the kind asked for, or a type that holds either kind.
      expect(exactNumberAs<int>(3), isNull);
      expect(exactNumberAs<double>(3.0), isNull);
      expect(exactNumberAs<num>(3), isNull);
      expect(exactNumberAs<Object>(3), isNull);
      expect(exactNumberAs<int?>(null), isNull);
      // No number, or no number asked for.
      expect(exactNumberAs<int>('3'), isNull);
      expect(exactNumberAs<int>(true), isNull);
      expect(exactNumberAs<int>(null), isNull);
      expect(exactNumberAs<String>(3), isNull);
      expect(exactNumberAs<bool>(1.0), isNull);
    });
  });

  group('set', () {
    test('does not clamp or validate: v2 clamps in its getters', () async {
      await prefs.set(PrefKeys.downloadConcurrency, 99);
      expect(prefs.peek(PrefKeys.downloadConcurrency), 99);
      await prefs.set(PrefKeys.downloadChunks, 0);
      expect(prefs.peek(PrefKeys.downloadChunks), 0);
      await prefs.set(PrefKeys.playerMaxVolume, -5);
      expect(prefs.peek(PrefKeys.playerMaxVolume), -5);
      await prefs.set(PrefKeys.downloadDirectory, '');
      expect(prefs.peek(PrefKeys.downloadDirectory), '');
      await prefs.set(PrefKeys.tmdbApiKey, '');
      expect(prefs.peek(PrefKeys.tmdbApiKey), '');
    });

    test('a per-package key stores under its own name', () async {
      final a = PrefKeys.customBaseUrl('com.a');
      await prefs.set(a, 'https://a');
      expect(prefs.peek(PrefKeys.customBaseUrl('com.a')), 'https://a');
      expect(prefs.peekRaw('custom_base_url_com.a'), 'https://a');
      expect(prefs.peek(PrefKeys.customBaseUrl('com.b')), isNull);
      // A key made at run time is read back by the next open as well.
      final reopened = await Preferences.open();
      expect(reopened.peek(PrefKeys.customBaseUrl('com.a')), 'https://a');
      await prefs.set(a, null);
      expect(prefs.containsRaw('custom_base_url_com.a'), isFalse);
    });

    test('a write the platform refuses fails the future, not the cache', () async {
      SharedPreferencesAsyncPlatform.instance = _FullDisk();
      final broken = await Preferences.open();
      final seen = _collect(broken.watch(PrefKeys.themeMode));
      await expectLater(
        broken.set(PrefKeys.themeMode, 'dark'),
        throwsStateError,
      );
      await pumpEventQueue();
      // The cache took the value before the platform refused it: `peek` and the
      // watchers have it, until the next open reads the old value from disk.
      expect(broken.peek(PrefKeys.themeMode), 'dark');
      expect(seen, [null, 'dark']);
      expect((await Preferences.open()).peek(PrefKeys.themeMode), isNull);
    });
  });

  group('raw access', () {
    test('raw values round-trip with their types', () async {
      await prefs.setRaw('raw_string', 'text');
      await prefs.setRaw('raw_bool', true);
      await prefs.setRaw('raw_int', 42);
      await prefs.setRaw('raw_double', 1.5);
      await prefs.setRaw('raw_whole_double', 2.0);
      await prefs.setRaw('raw_list', ['a', 'b']);

      void expectAll(Preferences p) {
        expect(p.peekRaw('raw_string'), 'text');
        expect(p.peekRaw('raw_bool'), true);
        expect(p.peekRaw('raw_int'), isA<int>());
        expect(p.peekRaw('raw_int'), 42);
        expect(p.peekRaw('raw_double'), isA<double>());
        expect(p.peekRaw('raw_double'), 1.5);
        // 2.0 stays a double: setRaw does not guess an int from a whole one.
        expect(p.peekRaw('raw_whole_double'), isA<double>());
        expect(p.peekRaw('raw_list'), isA<List<String>>());
        expect(p.peekRaw('raw_list'), ['a', 'b']);
        for (final name in const [
          'raw_string',
          'raw_bool',
          'raw_int',
          'raw_double',
          'raw_whole_double',
          'raw_list',
        ]) {
          expect(p.containsRaw(name), isTrue, reason: name);
        }
      }

      expectAll(prefs);
      expectAll(await Preferences.open());
    });

    test('an unset name reads null and is not contained', () {
      expect(prefs.peekRaw('never_set'), isNull);
      expect(prefs.containsRaw('never_set'), isFalse);
    });

    test('a list is copied in and copied out', () async {
      final given = ['a'];
      await prefs.setRaw('raw_list', given);
      given.add('b');
      expect(prefs.peekRaw('raw_list'), ['a']);

      (prefs.peekRaw('raw_list')! as List<String>).add('c');
      expect(prefs.peekRaw('raw_list'), ['a']);
    });

    test('a list of strings is stored whatever its static type', () async {
      // Hive hands v2's string lists back as List<dynamic>.
      await prefs.setRaw('raw_list', <Object?>['a', 'b']);
      expect(prefs.peekRaw('raw_list'), isA<List<String>>());
      expect(prefs.peekRaw('raw_list'), ['a', 'b']);
      await prefs.setRaw('raw_empty', <dynamic>[]);
      expect(prefs.peekRaw('raw_empty'), isEmpty);
      expect(prefs.containsRaw('raw_empty'), isTrue);
    });

    test(
      'a list read from a store that decodes JSON is a List<String>',
      () async {
        // Foundation, Linux and Windows hand a stored list back as a
        // List<Object?>.
        SharedPreferencesAsyncPlatform.instance =
            InMemorySharedPreferencesAsync.withData({
              'raw_list': <Object>['a', 'b'],
            });
        final opened = await Preferences.open();
        expect(opened.peekRaw('raw_list'), isA<List<String>>());
        expect(opened.peekRaw('raw_list'), ['a', 'b']);
        const key = PrefKey<List<String>>('raw_list', <String>[]);
        expect(opened.peek(key), ['a', 'b']);
      },
    );

    test('a stored list with a non-string item reads as the default', () async {
      // Nothing writes such a list, but a hand-edited file can hold one, and
      // `peek` must read the default for it rather than throw.
      SharedPreferencesAsyncPlatform.instance =
          InMemorySharedPreferencesAsync.withData({
            'theme_mode': <Object>['a', 1],
            'default_home_screen': <Object>['a', 1],
          });
      final opened = await Preferences.open();
      expect(opened.peekRaw('theme_mode'), ['a', 1]);
      expect(opened.peek(PrefKeys.themeMode), isNull);
      expect(opened.peek(PrefKeys.defaultHomeScreen), '/home');
    });

    test('any other type is an ArgumentError and changes nothing', () async {
      const bad = PrefKey<Object?>('bad', null);
      final seen = _collect(prefs.watch(bad));
      await pumpEventQueue();

      final rejected = <Object?>[
        Object(),
        DateTime(2020),
        <int>[1],
        <Object?>['a', 1],
        <Object?>['a', null],
        <String, String>{'a': 'b'},
        <String>{'a'},
        const (1, 2),
      ];
      for (final value in rejected) {
        await expectLater(
          prefs.setRaw('bad', value),
          throwsArgumentError,
          reason: '${value.runtimeType}',
        );
        await expectLater(prefs.set(bad, value), throwsArgumentError);
        expect(prefs.containsRaw('bad'), isFalse);
      }
      await pumpEventQueue();
      expect(seen, [null]);
      expect(await SharedPreferencesAsync().getKeys(), isEmpty);

      // An existing value is not removed by a rejected write either.
      await prefs.setRaw('bad', 'kept');
      await expectLater(prefs.setRaw('bad', Object()), throwsArgumentError);
      expect(prefs.peekRaw('bad'), 'kept');
    });
  });

  group('watch', () {
    test('set(null) removes and watch emits each change', () async {
      final seen = _collect(prefs.watch(PrefKeys.themeMode));
      await pumpEventQueue();
      await prefs.set(PrefKeys.themeMode, 'dark');
      await pumpEventQueue();
      await prefs.set(PrefKeys.themeMode, null);
      await pumpEventQueue();
      expect(seen, [null, 'dark', null]);
      expect(prefs.containsRaw('theme_mode'), isFalse);
    });

    test('emits the current value on listen, then each change', () async {
      // Nothing stored: the default, here one that is not null.
      final unset = _collect(prefs.watch(PrefKeys.playerSubSize));
      await prefs.set(PrefKeys.downloadConcurrency, 5);
      final seen = _collect(prefs.watch(PrefKeys.downloadConcurrency));
      await pumpEventQueue();
      expect(unset, [22.0]);
      expect(seen, [5]);
      await prefs.set(PrefKeys.downloadConcurrency, 6);
      await pumpEventQueue();
      expect(seen, [5, 6]);
    });

    test('never emits for another name', () async {
      final seen = _collect(prefs.watch(PrefKeys.themeMode));
      await pumpEventQueue();
      await prefs.set(PrefKeys.sidebarExpanded, true);
      await prefs.set(PrefKeys.customBaseUrl('com.a'), 'https://a');
      await prefs.setRaw('theme_mode_but_not', 'x');
      await prefs.setRaw('raw_list', ['a']);
      await prefs.setRaw('raw_list', null);
      await pumpEventQueue();
      expect(seen, [null]);
    });

    test('setRaw of the same name is a change', () async {
      final seen = _collect(prefs.watch(PrefKeys.themeMode));
      await pumpEventQueue();
      await prefs.setRaw('theme_mode', 'light');
      await pumpEventQueue();
      await prefs.setRaw('theme_mode', null);
      await pumpEventQueue();
      expect(seen, [null, 'light', null]);
    });

    test('a key made again for the same name is watched too', () async {
      final seen = _collect(prefs.watch(PrefKeys.customBaseUrl('com.a')));
      await pumpEventQueue();
      await prefs.set(PrefKeys.customBaseUrl('com.a'), 'https://a');
      await pumpEventQueue();
      expect(seen, [null, 'https://a']);
    });

    test('emits the same value again when it is written again', () async {
      await prefs.set(PrefKeys.themeMode, 'dark');
      final seen = _collect(prefs.watch(PrefKeys.themeMode));
      await pumpEventQueue();
      await prefs.set(PrefKeys.themeMode, 'dark');
      await pumpEventQueue();
      expect(seen, ['dark', 'dark']);
    });

    test('reads through peek: an int stored for a double key', () async {
      await prefs.setRaw('player_sub_size', 24);
      final seen = _collect(prefs.watch(PrefKeys.playerSubSize));
      await pumpEventQueue();
      await prefs.setRaw('player_sub_size', 25);
      await pumpEventQueue();
      expect(seen, [24.0, 25.0]);
      expect(seen, everyElement(isA<double>()));
    });

    test('every change carries its own value, awaited or not', () async {
      final seen = _collect(prefs.watch(PrefKeys.themeMode));
      await Future.wait([
        prefs.set(PrefKeys.themeMode, 'a'),
        prefs.set(PrefKeys.themeMode, 'b'),
        prefs.set(PrefKeys.themeMode, null),
        prefs.set(PrefKeys.themeMode, 'c'),
      ]);
      await pumpEventQueue();
      expect(seen, [null, 'a', 'b', null, 'c']);
    });

    test('watchers of different keys are independent', () async {
      final theme = _collect(prefs.watch(PrefKeys.themeMode));
      final sidebar = _collect(prefs.watch(PrefKeys.sidebarExpanded));
      final themeAgain = _collect(prefs.watch(PrefKeys.themeMode));
      await pumpEventQueue();
      await prefs.set(PrefKeys.themeMode, 'dark');
      await pumpEventQueue();
      await prefs.set(PrefKeys.sidebarExpanded, true);
      await pumpEventQueue();
      expect(theme, [null, 'dark']);
      expect(themeAgain, [null, 'dark']);
      expect(sidebar, [null, true]);
    });

    test('a canceled listener hears nothing more', () async {
      final seen = <String?>[];
      final subscription = prefs.watch(PrefKeys.themeMode).listen(seen.add);
      await pumpEventQueue();
      await subscription.cancel();
      await prefs.set(PrefKeys.themeMode, 'dark');
      await pumpEventQueue();
      expect(seen, [null]);
    });

    test('a listener that is behind misses no change', () async {
      final changes = StreamIterator(prefs.watch(PrefKeys.themeMode));
      addTearDown(changes.cancel);
      expect(await changes.moveNext(), isTrue);
      expect(changes.current, isNull);

      // Written while nobody is pulling from the stream.
      await prefs.set(PrefKeys.themeMode, 'dark');
      await prefs.set(PrefKeys.themeMode, 'light');

      expect(await changes.moveNext(), isTrue);
      expect(changes.current, 'dark');
      expect(await changes.moveNext(), isTrue);
      expect(changes.current, 'light');
    });

    test('a listener may write another preference', () async {
      final sidebar = _collect(prefs.watch(PrefKeys.sidebarExpanded));
      final subscription = prefs.watch(PrefKeys.themeMode).listen((mode) {
        // Written once only, so a notifier that wrongly wakes this listener for
        // the sidebar's own change fails the test instead of looping forever.
        if (mode == 'dark' && prefs.peek(PrefKeys.sidebarExpanded) == null) {
          unawaited(prefs.set(PrefKeys.sidebarExpanded, true));
        }
      });
      addTearDown(subscription.cancel);
      await prefs.set(PrefKeys.themeMode, 'dark');
      await pumpEventQueue();
      expect(sidebar, [null, true]);
    });

    test('a listener may write the preference it watches', () async {
      final seen = <String?>[];
      final subscription = prefs.watch(PrefKeys.themeMode).listen((mode) {
        seen.add(mode);
        if (mode == 'dark') unawaited(prefs.set(PrefKeys.themeMode, 'light'));
      });
      addTearDown(subscription.cancel);
      await prefs.set(PrefKeys.themeMode, 'dark');
      await pumpEventQueue();
      expect(seen, [null, 'dark', 'light']);
    });
  });

  group('alone', () {
    late _SlowPlatform platform;
    late Preferences prefs;

    setUp(() async {
      platform = _SlowPlatform();
      SharedPreferencesAsyncPlatform.instance = platform;
      prefs = await Preferences.open();
    });

    test('a write begun before is in, one from outside during it is not, and '
        'one after it counts', () async {
      final answer = platform.answer = Completer<void>();
      final before = prefs.set(PrefKeys.themeMode, 'dark');
      final seen = <String?>[];
      final heard = prefs.watch(PrefKeys.themeMode).listen(seen.add);
      addTearDown(heard.cancel);

      var began = false;
      final over = Completer<void>();
      final work = prefs.alone((write) async {
        began = true;
        await write('theme_mode', null);
        await over.future;
        return prefs.names;
      });
      final meanwhile = prefs.set(PrefKeys.themeMode, 'light');
      await pumpEventQueue();
      expect(began, isFalse, reason: 'the write before it is still out');

      platform.answer = null;
      answer.complete();
      await before;
      await meanwhile;
      await pumpEventQueue();
      expect(began, isTrue);
      await prefs.set(PrefKeys.themeMode, 'light');
      await prefs.setRaw('sidebar_expanded', true);
      over.complete();
      expect(await work, isEmpty);
      expect(prefs.peek(PrefKeys.themeMode), PrefKeys.themeMode.defaultValue);
      expect(seen, isNot(contains('light')));

      await prefs.set(PrefKeys.themeMode, 'light');
      expect(prefs.peek(PrefKeys.themeMode), 'light');
      expect((await Preferences.open()).names, {'theme_mode'});
    });

    test('a write that never ends stops it before it begins, and the settings '
        'are everybody\'s again', () async {
      platform.answer = Completer<void>();
      prefs.set(PrefKeys.themeMode, 'dark').ignore();
      await expectLater(
        prefs.alone(
          (write) async => fail('it began'),
          patience: const Duration(milliseconds: 20),
        ),
        throwsA(isA<TimeoutException>()),
      );
      platform.answer = null;
      await prefs.set(PrefKeys.themeMode, 'light');
      expect(prefs.peek(PrefKeys.themeMode), 'light');
    });

    test('work that fails gives them back, a write that failed before it is no '
        'reason not to begin, and two never run at once', () async {
      platform.refuses = true;
      final refused = prefs.set(PrefKeys.themeMode, 'dark');
      platform.refuses = false;
      late Future<void> Function(String, Object?) kept;
      final work = prefs.alone<void>((write) async {
        kept = write;
        await expectLater(prefs.alone((_) async {}), throwsStateError);
        throw const FormatException('the work');
      });
      await Future.wait([
        expectLater(refused, throwsA(isA<PlatformException>())),
        expectLater(work, throwsFormatException),
      ]);

      await prefs.set(PrefKeys.themeMode, 'light');
      expect(prefs.peek(PrefKeys.themeMode), 'light');
      expect(
        () => kept('theme_mode', null),
        throwsStateError,
        reason: 'the writer is good for its work alone',
      );
    });

    test(
      'work that never ends is over after its limit: its writer is dead, and '
      'the settings are everybody\'s again',
      () async {
        platform.answer = Completer<void>();
        late Future<void> Function(String, Object?) kept;
        await expectLater(
          prefs.alone((write) {
            kept = write;
            return write('app_locale', 'hi');
          }, limit: const Duration(milliseconds: 20)),
          throwsA(isA<TimeoutException>()),
        );
        platform.answer = null;
        expect(() => kept('theme_mode', null), throwsStateError);
        await prefs.set(PrefKeys.themeMode, 'light');
        expect((await Preferences.open()).peek(PrefKeys.themeMode), 'light');
      },
    );

    test(
      'a name that is left open is written meanwhile, and no other, and only '
      'meanwhile',
      () async {
        final over = Completer<void>();
        final work = prefs.alone(
          (write) => over.future,
          open: (name) => name == 'left_open',
        );
        await pumpEventQueue();
        await prefs.setRaw('left_open', 'new');
        await prefs.setRaw('theme_mode', 'light');
        expect(prefs.names, {'left_open'});
        over.complete();
        await work;

        final next = Completer<void>();
        final other = prefs.alone((write) => next.future);
        await pumpEventQueue();
        await prefs.setRaw('left_open', 'newer');
        next.complete();
        await other;
        expect((await Preferences.open()).peekRaw('left_open'), 'new');
      },
    );

    test('a name that could not be removed is still among the names, until it '
        'is', () async {
      await prefs.setRaw('sidebar_expanded', true);
      platform.refuses = true;
      await expectLater(
        prefs.alone((write) => write('sidebar_expanded', null)),
        throwsA(isA<PlatformException>()),
      );
      expect(prefs.names, contains('sidebar_expanded'));
      platform.refuses = false;
      await prefs.alone((write) => write('sidebar_expanded', null));
      expect(prefs.names, isNot(contains('sidebar_expanded')));
      expect(
        (await Preferences.open()).names,
        isNot(contains('sidebar_expanded')),
      );
    });
  });

  group('the legacy store', () {
    test('legacy flutter.* keys are never touched', () async {
      // One legacy key of each type the store can hold.
      const legacy = <String, Object>{
        'flutter.stremio_addons_v2': ['{}'],
        'flutter.doh_enabled': true,
        'flutter.doh_provider': 'cloudflare',
        'flutter.legacy_count': 3,
        'flutter.legacy_ratio': 0.5,
      };
      final platform = _RecordingPlatform(legacy);
      SharedPreferencesAsyncPlatform.instance = platform;
      final prefs = await Preferences.open();
      expect(
        platform.calls,
        isEmpty,
        reason: 'opening the store writes nothing',
      );

      // A write of each type, the same value written again, and two removes:
      // of a key that is there and of one that is not.
      await prefs.set(PrefKeys.themeMode, 'dark');
      await prefs.set(PrefKeys.sidebarExpanded, true);
      await prefs.set(PrefKeys.downloadConcurrency, 5);
      await prefs.set(PrefKeys.playerSubSize, 24.0);
      await prefs.setRaw('raw_list', ['a']);
      await prefs.setRaw('custom_base_url_com.a', 'https://a');
      await prefs.set(PrefKeys.themeMode, 'dark');
      await prefs.set(PrefKeys.themeMode, null);
      await prefs.setRaw('never_set', null);

      // The platform was asked for exactly these, each on its own key.
      expect(platform.calls, [
        ('setString', 'theme_mode'),
        ('setBool', 'sidebar_expanded'),
        ('setInt', 'download_concurrency'),
        ('setDouble', 'player_sub_size'),
        ('setStringList', 'raw_list'),
        ('setString', 'custom_base_url_com.a'),
        ('setString', 'theme_mode'),
        ('remove', 'theme_mode'),
        ('remove', 'never_set'),
      ]);
      expect(
        platform.calls.where((call) => call.$2?.startsWith('flutter.') ?? true),
        isEmpty,
        reason: 'no write, remove or wipe may reach a legacy key',
      );

      // The legacy values are as they were, and ours are the only others.
      final all = await SharedPreferencesAsync().getAll();
      expect({
        for (final entry in all.entries)
          if (entry.key.startsWith('flutter.')) entry.key: entry.value,
      }, legacy);
      expect(
        all.keys.where((name) => !name.startsWith('flutter.')),
        unorderedEquals([
          'sidebar_expanded',
          'download_concurrency',
          'player_sub_size',
          'raw_list',
          'custom_base_url_com.a',
        ]),
      );
    });
  });

  group('platform options', () {
    setUp(() {
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
    });

    test('platform options keep the new store apart from v2', () {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      expect(
        platformPreferencesOptions(),
        isA<SharedPreferencesWindowsOptions>().having(
          (options) => options.fileName,
          'fileName',
          'skystream_preferences',
        ),
      );
      debugDefaultTargetPlatformOverride = TargetPlatform.linux;
      expect(
        platformPreferencesOptions(),
        isA<SharedPreferencesLinuxOptions>().having(
          (options) => options.fileName,
          'fileName',
          'skystream_preferences',
        ),
      );
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      expect(
        platformPreferencesOptions(),
        isA<SharedPreferencesAsyncAndroidOptions>().having(
          (options) => options.backend,
          'backend',
          SharedPreferencesAndroidBackendLibrary.DataStore,
        ),
      );
    });

    test('the file names differ from the plugin defaults v2 used', () {
      // v2 used the plugins' defaults: the file `shared_preferences` on Windows
      // and Linux.
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      expect(
        (platformPreferencesOptions() as SharedPreferencesWindowsOptions)
            .fileName,
        isNot(const SharedPreferencesWindowsOptions().fileName),
      );
      debugDefaultTargetPlatformOverride = TargetPlatform.linux;
      expect(
        (platformPreferencesOptions() as SharedPreferencesLinuxOptions)
            .fileName,
        isNot(const SharedPreferencesLinuxOptions().fileName),
      );
    });

    test('iOS and macOS use the standard user defaults', () {
      for (final platform in [TargetPlatform.iOS, TargetPlatform.macOS]) {
        debugDefaultTargetPlatformOverride = platform;
        expect(
          platformPreferencesOptions(),
          isA<SharedPreferencesAsyncFoundationOptions>().having(
            (options) => options.suiteName,
            'suiteName',
            isNull,
          ),
          reason: '$platform',
        );
      }
    });

    test('Fuchsia gets the plain options', () {
      debugDefaultTargetPlatformOverride = TargetPlatform.fuchsia;
      expect(
        platformPreferencesOptions().runtimeType,
        SharedPreferencesOptions,
      );
    });

    test('open uses them by default, and the options it is given', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      final platform = _RecordingPlatform();
      SharedPreferencesAsyncPlatform.instance = platform;

      final byDefault = await Preferences.open();
      await byDefault.set(PrefKeys.themeMode, 'dark');
      await byDefault.set(PrefKeys.themeMode, null);
      expect(platform.seenOptions, hasLength(3), reason: 'load, write, clear');
      expect(
        platform.seenOptions,
        everyElement(
          isA<SharedPreferencesWindowsOptions>().having(
            (options) => options.fileName,
            'fileName',
            'skystream_preferences',
          ),
        ),
      );

      platform.seenOptions.clear();
      await Preferences.open(
        options: const SharedPreferencesLinuxOptions(fileName: 'elsewhere'),
      );
      expect(
        platform.seenOptions.single,
        isA<SharedPreferencesLinuxOptions>().having(
          (options) => options.fileName,
          'fileName',
          'elsewhere',
        ),
      );
    });
  });
}
