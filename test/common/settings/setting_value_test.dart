/// What a settings row reads and saves: a stored preference as it is
/// ([PrefValue]), or read as something else ([MappedPref]).
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:shared_preferences_platform_interface/types.dart';
import 'package:sky_data/sky_data.dart' show PrefKey, Preferences;
import 'package:skystream/common/data/data_providers.dart';
import 'package:skystream/common/settings/setting_value.dart';

import '../../app/support/test_preferences.dart';

const _on = PrefKey<bool>('on', true);
const _seconds = PrefKey<int?>('seconds', null);

const _onValue = PrefValue(_on);

enum _Level { low, high }

/// Reads whatever it doesn't know as low, as `AppDestination.fromPath` does.
const _level = MappedPref<String, _Level>(
  PrefKey('level', 'high'),
  decode: _read,
  encode: _write,
);

_Level _read(String stored) => stored == 'high' ? _Level.high : _Level.low;
String _write(_Level level) => level.name;

class _DiskFull implements Exception {}

/// A store in memory whose writes fail with [_DiskFull].
final class _FullDisk extends InMemorySharedPreferencesAsync {
  _FullDisk() : super.empty();

  @override
  Future<bool> setBool(
    String key,
    bool value,
    SharedPreferencesOptions options,
  ) => Future<bool>.error(_DiskFull());

  @override
  Future<bool> setString(
    String key,
    String value,
    SharedPreferencesOptions options,
  ) => Future<bool>.error(_DiskFull());
}

void main() {
  ProviderContainer over(Preferences prefs) => ProviderContainer.test(
    overrides: [preferencesProvider.overrideWithValue(prefs)],
  );

  group('a stored preference', () {
    test(
      'is there in the first read, its default while none is stored',
      () async {
        final stored = over(
          await testPreferences({'on': false, 'seconds': 60}),
        );
        expect(stored.read(_onValue.current), isFalse);
        expect(stored.read(const PrefValue(_seconds).current), 60);

        final empty = over(await testPreferences());
        expect(empty.read(_onValue.current), isTrue);
        expect(empty.read(const PrefValue(_seconds).current), isNull);
      },
    );

    test('follows a change made elsewhere', () async {
      final prefs = await testPreferences();
      final container = over(prefs);
      final heard = <bool>[];
      container.listen(_onValue.current, (_, now) => heard.add(now));

      await prefs.set(_on, false);
      await pumpEventQueue();
      expect(heard, [false]);

      // By its name too, as an import or a restored backup writes it.
      await prefs.setRaw('on', null);
      await pumpEventQueue();
      expect(heard, [false, true]);
    });

    test('is saved under its name, and null takes the entry away', () async {
      final prefs = await testPreferences({'seconds': 60});
      final container = over(prefs);

      await _onValue.save(container.read, false);
      expect(prefs.peekRaw('on'), isFalse);

      await const PrefValue(_seconds).save(container.read, null);
      expect(prefs.containsRaw('seconds'), isFalse);
    });

    test('fails its future when it could not be kept, and holds until the app '
        'closes', () async {
      SharedPreferencesAsyncPlatform.instance = _FullDisk();
      final container = over(await Preferences.open());
      container.listen(_onValue.current, (_, _) {});

      await expectLater(
        _onValue.save(container.read, false),
        throwsA(isA<_DiskFull>()),
      );
      await pumpEventQueue();
      expect(container.read(_onValue.current), isFalse);
    });

    test('fails its future, too, when nothing can be read', () async {
      final container = ProviderContainer.test();

      await expectLater(
        _onValue.save(container.read, false),
        throwsA(anything),
      );
    });

    test('says its default and the name it writes', () {
      expect(_onValue.initial, isTrue);
      expect(_onValue.names, {'on'});
    });

    test('holds nothing once no row shows it', () async {
      final prefs = await testPreferences();
      final container = over(prefs);
      final provider = storedPrefProvider(_on);
      final row = container.listen(_onValue.current, (_, _) {});
      expect(container.read(provider.exists), isTrue);

      row.close();
      await container.pump();
      expect(container.read(provider.exists), isFalse);

      // Were it still listening, this change would reach a provider that is
      // gone, which throws.
      await prefs.set(_on, false);
      await pumpEventQueue();
    });
  });

  group('a preference read as something else', () {
    test('is read, followed and saved through its two functions', () async {
      final prefs = await testPreferences({'level': 'low'});
      final container = over(prefs);
      final heard = <_Level>[];
      container.listen(_level.current, (_, now) => heard.add(now));
      expect(container.read(_level.current), _Level.low);

      await prefs.setRaw('level', 'high');
      await pumpEventQueue();
      expect(heard, [_Level.high]);

      await _level.save(container.read, _Level.low);
      expect(prefs.peekRaw('level'), 'low');
      expect(heard, [_Level.high, _Level.low]);
    });

    test('says its default as it reads it, and the name it writes', () {
      expect(_level.initial, _Level.high);
      expect(_level.names, {'level'});
    });

    test('leaves a text it does not know in the store', () async {
      final prefs = await testPreferences({'level': 'from-the-future'});
      final container = over(prefs);
      container.listen(_level.current, (_, _) {});
      await pumpEventQueue();

      expect(container.read(_level.current), _Level.low);
      expect(prefs.peekRaw('level'), 'from-the-future');
    });

    test('fails its future when it could not be kept', () async {
      SharedPreferencesAsyncPlatform.instance = _FullDisk();
      final container = over(await Preferences.open());

      await expectLater(
        _level.save(container.read, _Level.low),
        throwsA(isA<_DiskFull>()),
      );
    });
  });
}
