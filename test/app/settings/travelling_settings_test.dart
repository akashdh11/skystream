// Every setting that the sync carries (`SettingTravel.everywhere`): an open app
// takes the value that another device or a restored backup gives it, at once and
// not at its next start.
//
// The sync writes under the settings, by the names they are stored by
// (`shared_records.dart`), and so does this test: for each such setting it opens
// what keeps settings ([kSettingHolders]), stores another value, and compares what
// they say with what the same providers say in a container that is made afterwards.
// Nobody may write as they hear of it: that would go back into the sync as a change
// of this device.
//
// A setting that is new is in it by itself. One that a holder reads needs a value
// here that its holder tells from the old one ([_others]), and a test fails that
// says so. That no holder is forgotten is for
// test/architecture/travelling_settings_test.dart.
library;

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderListenable;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_data/in_memory.dart' show InMemoryProfileStore;
import 'package:sky_data/sky_data.dart';
import 'package:skystream/app/bootstrap/default_home_from_prefs.dart';
import 'package:skystream/common/data/data_providers.dart';
import 'package:skystream/common/home/home_choice.dart';
import 'package:skystream/common/l10n/app_locale.dart';
import 'package:skystream/common/metadata/explore_feed.dart';
import 'package:skystream/common/profiles/profiles.dart'
    show profileStoreProvider;
import 'package:skystream/common/settings/settings.dart';
import 'package:skystream/features/party/application/party_me.dart';
import 'package:skystream/features/settings/presentation/player_settings_provider.dart';

import '../../architecture/support/dart_sources.dart';
import '../../architecture/support/setting_readers.dart';
import '../../core/storage/contract/support.dart' show describePlayerSettings;
import '../../support/memory_secure_store.dart';
import '../../support/search_fakes.dart' show KeyedTmdb;
import '../support/test_preferences.dart';

/// A second profile.
const _second = '0123456789abcdef0123456789abcdef';

/// What each file of [kSettingHolders] keeps, and what it says.
final _holders =
    <String, (ProviderListenable<Object?>, Object? Function(Object?))>{
      'lib/app/bootstrap/default_home_from_prefs.dart': (
        defaultHomeFromPrefsProvider,
        (it) => it,
      ),
      'lib/common/home/home_choice.dart': (homeChoiceProvider, (it) => it),
      'lib/common/l10n/app_locale.dart': (appLocaleProvider, (it) => it),
      'lib/common/metadata/explore_feed.dart': (
        exploreFeedProvider,
        (it) => switch (it) {
          ExploreFeedLive(:final language, :final titleLanguage) => (
            language,
            titleLanguage,
          ),
          _ => null,
        },
      ),
      'lib/features/settings/presentation/player_settings_provider.dart': (
        playerSettingsProvider,
        (it) =>
            describePlayerSettings((it! as AsyncValue<PlayerSettings>).value!),
      ),
    };

/// Another value for each setting whose own words count, where a made-up one would
/// read as the default.
const _others = <PrefKey<Object?>, Object>{
  PrefKeys.activeProviderId: 'skystream:sample.other',
  PrefKeys.activeProviderName: 'Another provider',
  PrefKeys.playerSubtitleLanguage: 'hi',
  PrefKeys.playerSubtitleDefault: 'off',
  PrefKeys.playerAudioLanguage: 'hi',
  PrefKeys.partyName: 'Noor',
  PrefKeys.themeMode: 'light',
  PrefKeys.language: 'kn',
  PrefKeys.defaultHomeScreen: '/library',
  PrefKeys.exploreLanguage: 'hi-IN',
  PrefKeys.exploreAnimeTitleLanguage: 'native',
  PrefKeys.playerGestureLeft: 'volume',
  PrefKeys.playerGestureRight: 'brightness',
  PrefKeys.playerSubOutline: 'thick',
  PrefKeys.playerSubFont: 'serif',
  PrefKeys.playerSubEncoding: 'Windows-1251',
  PrefKeys.forYouNot: ['tmdb:movie:8'],
};

Object _otherThan(PrefKey<Object?> key) =>
    _others[key] ??
    switch (key.defaultValue) {
      final bool value => !value,
      final int value => value + 1,
      final double value => value == 0.25 ? 0.5 : 0.25,
      _ => throw StateError('${key.name} needs a value in _others'),
    };

/// The app over [settings], with everything that keeps one of them open.
final class _App {
  _App(Preferences settings)
    : container = ProviderContainer(
        overrides: [
          preferencesProvider.overrideWithValue(settings),
          secureStoreProvider.overrideWithValue(MemorySecureStore()),
          profileStoreProvider.overrideWithValue(InMemoryProfileStore()),
          openProfileIdProvider.overrideWithValue(Profile.firstId),
          KeyedTmdb().override,
        ],
      ) {
    for (final (provider, _) in _holders.values) {
      container.listen(provider, (_, _) {});
    }
    container.listen(partyMeProvider, (_, _) {});
    for (final key in _travelling) {
      container.listen(storedPrefProvider(key), (_, _) {});
    }
  }

  final ProviderContainer container;

  Map<String, Object?> get says => {
    for (final MapEntry(key: file, value: (provider, says)) in _holders.entries)
      file: says(container.read(provider)),
    'the party': container.read(partyMeProvider)?.name,
    for (final key in _travelling)
      key.name: container.read(storedPrefProvider(key)),
  };
}

final List<PrefKey<Object?>> _travelling = [
  for (final MapEntry(:key, :value) in settingHomes.entries)
    if (value.travel == SettingTravel.everywhere) key,
];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final read = {
    for (final file in loadSources(kSettingHolders))
      file.path: settingsReadIn(file),
  };

  test('each file that keeps such a setting is in this test', () {
    expect(_holders.keys.toSet(), kSettingHolders);
  });

  for (final (profile, whose) in [
    (Profile.firstId, "the first profile's"),
    (_second, "a second profile's"),
  ]) {
    test('an open app takes each setting that travels, $whose', () async {
      for (final key in _travelling) {
        final device = await testPreferences();
        final settings = device.of(profile);
        final open = _App(settings);
        await pumpEventQueue();
        final before = open.says;
        final written = <String>[];
        final writes = device.changes.listen(written.add);

        final name = settingHomeOf(key.name).isPersonal
            ? ProfileNames.own(profile, key.name)
            : key.name;
        await device.setRaw(name, _otherThan(key));
        await pumpEventQueue();

        final after = open.says;
        final anew = _App(settings);
        final next = anew.says;
        expect(after, next, reason: '${key.name}: as after the next start');
        expect(written, [name], reason: '${key.name}: nobody writes for it');
        expect(
          _isEqual(next[key.name], before[key.name]),
          isFalse,
          reason: '${key.name} has another value',
        );
        for (final file in kSettingHolders) {
          if (!read[file]!.containsKey(nameInPrefKeys(key))) continue;
          expect(
            next[file],
            isNot(before[file]),
            reason: '$file tells the values of ${key.name} in _others apart',
          );
        }
        await writes.cancel();
        open.container.dispose();
        anew.container.dispose();
      }
    });
  }
}

bool _isEqual(Object? a, Object? b) =>
    a is List && b is List ? listEquals(a, b) : a == b;
