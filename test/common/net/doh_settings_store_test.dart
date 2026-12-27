import 'dart:async';

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:shared_preferences_platform_interface/types.dart';
import 'package:sky_data/sky_data.dart'
    show LegacyPrefsSource, PrefKeys, Preferences;
import 'package:sky_net/sky_net.dart' show DohProvider, DohSettings;
import 'package:skystream/common/net/doh_settings_store.dart';
import 'package:skystream/core/logger/app_logger.dart' show talker;
import 'package:talker/talker.dart' show LogLevel;

import '../../app/support/test_preferences.dart';
import '../../support/test_logging.dart';

/// The names v2 saved each provider under: the enum's names, spelled out so
/// that a rename in `sky_net` cannot silently orphan a user's saved choice.
const _names = <String, DohProvider>{
  'cloudflare': DohProvider.cloudflare,
  'google': DohProvider.google,
  'adguard': DohProvider.adguard,
  'dnsWatch': DohProvider.dnsWatch,
  'quad9': DohProvider.quad9,
  'dnsSb': DohProvider.dnsSb,
  'canadianShield': DohProvider.canadianShield,
  'custom': DohProvider.custom,
};

/// A choice that differs from the default in every field.
const _chosen = DohSettings(
  enabled: true,
  provider: DohProvider.custom,
  customUrl: 'https://doh.example/q',
);

/// v2's store, holding [values]. It notes in [asked] what it was asked for, and
/// answers once [open] completes, where that is given.
class _V2 implements LegacyPrefsSource {
  _V2(this.values, {this.open});

  final Map<String, Object> values;
  final Future<void>? open;
  final List<String> asked = [];

  @override
  Future<Object?> get(String key) async {
    asked.add(key);
    await open;
    return values[key];
  }
}

/// Preferences whose platform stops taking writes after the first [takes], as
/// when the app is killed there.
base class _Dying extends InMemorySharedPreferencesAsync {
  _Dying(this.takes) : super.empty();

  int takes;

  bool _refuses() => --takes < 0;

  @override
  Future<bool> setString(
    String key,
    String value,
    SharedPreferencesOptions options,
  ) async => _refuses()
      ? throw StateError('gone')
      : super.setString(key, value, options);

  @override
  Future<bool> setBool(
    String key,
    bool value,
    SharedPreferencesOptions options,
  ) async => _refuses()
      ? throw StateError('gone')
      : super.setBool(key, value, options);
}

void main() {
  test('every provider is covered by the names above', () {
    expect(_names.values.toSet(), DohProvider.values.toSet());
  });

  group("the copy of v2's settings", () {
    /// What a first launch gives and keeps for [v2].
    Future<(DohSettings, Map<String, Object?>)> copied(
      Map<String, Object> v2,
    ) async {
      final prefs = await testPreferences();
      final settings = await PrefsDohSettingsStore(prefs, v2: _V2(v2)).load();
      await pumpEventQueue();
      return (
        settings,
        {
          for (final name in ['doh_enabled', 'doh_provider', 'doh_custom_url'])
            name: prefs.peekRaw(name),
        },
      );
    }

    test('takes each state that v2 can have left', () async {
      for (final (v2, settings) in <(Map<String, Object>, DohSettings)>[
        ({}, const DohSettings()),
        (
          {
            'doh_enabled': true,
            'doh_provider': 'custom',
            'doh_custom_url': 'https://doh.example/q',
          },
          _chosen,
        ),
        ({'doh_enabled': true}, const DohSettings(enabled: true)),
        ({'doh_enabled': false}, const DohSettings()),
        (
          {'doh_provider': 'google'},
          const DohSettings(provider: DohProvider.google),
        ),
        (
          {'doh_custom_url': 'https://doh.example/q'},
          const DohSettings(customUrl: 'https://doh.example/q'),
        ),
        // A provider of another version: the rest stands.
        (
          {'doh_enabled': true, 'doh_provider': 'someFutureResolver'},
          const DohSettings(enabled: true),
        ),
        // A broken file: each value that can't be one is left out.
        (
          {'doh_enabled': 'yes', 'doh_provider': 7, 'doh_custom_url': false},
          const DohSettings(),
        ),
        for (final MapEntry(key: name, value: provider) in _names.entries)
          (
            {'doh_enabled': true, 'doh_provider': name},
            DohSettings(enabled: true, provider: provider),
          ),
      ]) {
        final (given, kept) = await copied(v2);
        expect(given, settings, reason: '$v2');
        expect(kept, {
          'doh_enabled': settings.enabled,
          'doh_provider': settings.provider.name,
          'doh_custom_url': settings.customUrl,
        }, reason: '$v2');
      }
    });

    test("is made once: the next launch leaves v2's store closed", () async {
      final prefs = await testPreferences();
      await PrefsDohSettingsStore(prefs, v2: _V2({})).load();
      await pumpEventQueue();

      final v2 = _V2({'doh_enabled': true});
      final settings = PrefsDohSettingsStore(
        await Preferences.open(),
        v2: v2,
      ).load();

      // There at once, no future.
      expect(settings, const DohSettings());
      expect(v2.asked, isEmpty);
    });

    test('is made again after a launch that died in the middle', () async {
      const v2 = {'doh_enabled': true, 'doh_provider': 'quad9'};
      const settings = DohSettings(enabled: true, provider: DohProvider.quad9);
      final print = debugPrint;
      debugPrint = (String? message, {int? wrapWidth}) {};
      addTearDown(() {
        debugPrint = print;
        talker.cleanHistory();
      });
      for (var takes = 0; takes < 3; takes++) {
        talker.cleanHistory();
        final platform = _Dying(takes);
        SharedPreferencesAsyncPlatform.instance = platform;
        final dying = PrefsDohSettingsStore(
          await Preferences.open(),
          v2: _V2(v2),
        );
        // They hold for that launch all the same.
        expect(await dying.load(), settings, reason: '$takes');
        await pumpEventQueue();
        expect(loggedMessages(LogLevel.warning), [
          contains('not copied'),
        ], reason: '$takes');

        platform.takes = 3;
        final again = _V2(v2);
        final next = PrefsDohSettingsStore(await Preferences.open(), v2: again);
        expect(await next.load(), settings, reason: '$takes');
        expect(again.asked, isNotEmpty, reason: '$takes');
      }
    });

    test('never overwrites a choice made before it ended', () async {
      final prefs = await testPreferences();
      final open = Completer<void>();
      final store = PrefsDohSettingsStore(
        prefs,
        v2: _V2({'doh_provider': 'google'}, open: open.future),
      );
      final loading = store.load();
      await store.save(_chosen);

      open.complete();

      expect(await loading, _chosen);
      await pumpEventQueue();
      expect(store.load(), _chosen);
    });

    test('a choice made between its writes stands too', () async {
      final prefs = await testPreferences();
      final store = PrefsDohSettingsStore(
        prefs,
        v2: _V2({'doh_provider': 'google'}),
      );
      Future<void>? saving;
      final first = prefs.watch(PrefKeys.dohProvider).listen((provider) {
        if (provider == 'google') saving ??= store.save(_chosen);
      });
      addTearDown(first.cancel);

      await store.load();
      await pumpEventQueue();

      await saving;
      expect(saving, isNotNull);
      expect(store.load(), _chosen);
    });

    test("fails when v2's store can't be read, and keeps nothing", () async {
      final prefs = await testPreferences();
      final store = PrefsDohSettingsStore(
        prefs,
        v2: _V2({}, open: Future.error(StateError('unreadable'))..ignore()),
      );
      await expectLater(store.load(), throwsA(anything));
      expect(prefs.containsRaw('doh_enabled'), isFalse);
    });
  });

  group('save', () {
    test('keeps every provider under its name, and is read back', () async {
      final prefs = await testPreferences();
      final store = PrefsDohSettingsStore(prefs, v2: _V2({}));
      for (final MapEntry(key: name, value: provider) in _names.entries) {
        final settings = DohSettings(
          enabled: true,
          provider: provider,
          customUrl: 'https://$name.example/q',
        );
        await store.save(settings);
        expect(prefs.peekRaw('doh_provider'), name);
        expect(store.load(), settings);
        expect(
          PrefsDohSettingsStore(await Preferences.open(), v2: _V2({})).load(),
          settings,
        );
      }
    });

    test('cut off between two writes, it leaves no service without its '
        'address', () async {
      const own = DohSettings(
        enabled: true,
        provider: DohProvider.custom,
        customUrl: 'https://dns.example/q',
      );
      for (var takes = 0; takes < 3; takes++) {
        final platform = _Dying(3);
        SharedPreferencesAsyncPlatform.instance = platform;
        final store = PrefsDohSettingsStore(
          await Preferences.open(),
          v2: _V2({}),
        );
        await store.save(const DohSettings(enabled: true));
        platform.takes = takes;
        await expectLater(store.save(own), throwsStateError);

        final next = await PrefsDohSettingsStore(
          await Preferences.open(),
          v2: _V2({}),
        ).load();
        expect(
          next.provider == DohProvider.custom && next.customUrl.isEmpty,
          isFalse,
          reason: 'after $takes writes',
        );
      }
    });

    test('fails when the platform refuses it', () async {
      SharedPreferencesAsyncPlatform.instance = _Dying(0);
      final store = PrefsDohSettingsStore(
        await Preferences.open(),
        v2: _V2({}),
      );
      await expectLater(store.save(_chosen), throwsStateError);
    });
  });

  group('changes', () {
    test('tells one save once, whole, and none that changes nothing', () async {
      final prefs = await testPreferences({'doh_enabled': false});
      final store = PrefsDohSettingsStore(prefs, v2: _V2({}));
      final told = <DohSettings>[];
      final listening = store.changes.listen(told.add);
      addTearDown(listening.cancel);
      await pumpEventQueue();
      expect(told, isEmpty, reason: 'what is there is no change');

      await store.save(_chosen);
      await pumpEventQueue();
      expect(told, [_chosen]);

      await store.save(_chosen);
      await pumpEventQueue();
      expect(told, [_chosen]);

      // Whoever writes them, as a reset does.
      await prefs.set(PrefKeys.dohEnabled, false);
      await pumpEventQueue();
      expect(told.last, _chosen.copyWith(enabled: false));
      expect(told, hasLength(2));
    });

    test('tells nothing of the copy, and a choice made during it', () async {
      final prefs = await testPreferences();
      final open = Completer<void>();
      final store = PrefsDohSettingsStore(
        prefs,
        v2: _V2({'doh_enabled': true}, open: open.future),
      );
      final told = <DohSettings>[];
      final listening = store.changes.listen(told.add);
      addTearDown(listening.cancel);
      final loading = store.load();
      open.complete();
      await loading;
      await pumpEventQueue();
      expect(prefs.peek(PrefKeys.dohEnabled), isTrue);
      expect(told, isEmpty);

      await store.save(_chosen);
      await pumpEventQueue();
      expect(told, [_chosen]);
    });
  });
}
