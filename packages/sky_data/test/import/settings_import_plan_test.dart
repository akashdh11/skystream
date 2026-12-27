import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:sky_data/src/import/settings_import_plan.dart';
import 'package:sky_data/src/import/v2_box_reader.dart';
import 'package:sky_data/src/import/v2_settings_keys.dart';
import 'package:sky_data/src/prefs/pref_key.dart';
import 'package:sky_data/src/prefs/pref_keys.dart';
import 'package:sky_data/src/prefs/preferences.dart';
import 'package:sky_data/src/secure/secure_store.dart';

import '../support/hive_fixtures.dart';

// The three `settings_box` keys that are not preferences and are not secrets.
// Their names are v2's: `StorageService.kSearchHistoryKey`,
// `StorageService._kEpisodeWatchOverrides` and
// `HiveSyncOutboxStore.storageKey`.
const _searchHistoryKey = 'search_history';
const _overridesKey = 'episode_watch_overrides_v1';
const _outboxKey = 'tracking_sync_outbox_v1';

// The reasons the plan gives. They become import notes, so they are short and
// stable, and they never hold a value. The tests pin the words so that a change
// shows.
const _keyNotText = 'key is not a string';
const _nullValue = 'null value';
const _unsupportedType = 'unsupported value type';
const _notFinite = 'not a finite number';
const _deadKey = 'dead key, nothing reads it';
const _oldPlayerOnly = 'chosen for v2\'s player, not taken over';
const _importerMarker = 'the importer\'s own marker';
const _emptySecret = 'empty secret';
const _secretNotText = 'secret is not a string';
const _notAList = 'not a list';
const _overridesNotText = 'overrides are not a string';
const _overridesMalformed = 'overrides are not valid JSON';
const _overridesNotObject = 'overrides are not a JSON object';
const _outboxNotText = 'outbox is not a string';

// --- v2's own reading of the same data, ported as oracles ---

/// `StorageService._readEpisodeWatchOverrides` without its cache, given what
/// `getString` returned. At f5523ae0 it was `EpisodeWatchRepository`'s
/// `_readOverrides` (`episode_watch_repository.dart:53-76`).
Map<String, bool> v2ReadOverrides(String? raw) {
  if (raw == null || raw.isEmpty) {
    return <String, bool>{};
  }
  try {
    final decoded = jsonDecode(raw);
    if (decoded is! Map) {
      return <String, bool>{};
    }
    return decoded.map<String, bool>(
      (key, value) => MapEntry(key.toString(), value == true),
    );
  } catch (_) {
    return <String, bool>{};
  }
}

/// `StorageService.getSearchHistory` (`storage_service.dart:411-415`).
List<String> v2SearchHistory(Object? raw) {
  if (raw is! List) return const [];
  return raw.whereType<String>().toList(growable: false);
}

/// Whether `SecureTokenStorage.read` moved a plaintext value into the secure
/// store (`secure_token_storage.dart:36-49`): only a non-empty string. Any
/// other type makes `getString` (`box.get(key) as String?`) throw, so nothing
/// moves.
bool v2MovedToSecureStore(Object? stored) =>
    stored is String && stored.isNotEmpty;

// --- fixtures ---

/// A value of the type [key] declares, different from its default and from the
/// value of every other key, so that a plan that mixed two keys up, or reset
/// one to its default, shows. A double is a whole number on purpose: it must
/// not come out as an int. An int is past 32 bits.
Object sampleValue(PrefKey<Object?> key, int index) {
  if (key is PrefKey<double?>) return 20.0 + index;
  if (key is PrefKey<int?>) return 0x80000000 + index;
  if (key is PrefKey<bool?>) return key.defaultValue != true;
  return 'value of ${key.name}';
}

/// Every key of [PrefKeys] that v2's `settings_box` held, with [sampleValue]:
/// all of them but [_v3Own].
List<PrefKey<Object?>> v2PrefKeys() => [
  for (final key in PrefKeys.all)
    if (!_v3Own.contains(key.name)) key,
];

/// Those of [v2PrefKeys] that come along: all but what was chosen for v2's
/// player alone (plan 7A, 7A-R11).
List<PrefKey<Object?>> carriedPrefKeys() => [
  for (final key in v2PrefKeys())
    if (key.name != 'player_hw_dec') key,
];

/// The keys of [PrefKeys] that v2's `settings_box` never held: the importer's
/// own markers, start-up's last device facts, the extension systems' four
/// keys, which v2 kept in its legacy SharedPreferences under other names,
/// whether Stremio's Cinemeta helps other add-ons (plan 6G, 6G-R7), the
/// name of the provider Home shows (plan 3D, Ruling 3D-9), whether Home last
/// showed the synced row (plan 3H, Ruling 3H-10), Explore's mode and Anime
/// mode's title language (plan 3F, Ruling 3F-8), DNS over HTTPS, which v2 kept
/// in its legacy SharedPreferences (plan 6B, Ruling 6B-R11), what the new player
/// keeps, whether the next episode starts by itself among it (plan NP-08),
/// what the new engines read (plan NP-07), what the check for an update last
/// found (plan 6F, R14), debrid's mark (plan 6G, R14), the name a person goes
/// by in a watch party, whether a phone may steer this device, and the sync's two
/// notes (batch 1).
final Set<String> _v3Own = {
  PrefKeys.v2ImportVersion.name,
  PrefKeys.v2ImportInterruptedLaunches.name,
  PrefKeys.v2SettingsBrought.name,
  PrefKeys.v2ImportTold.name,
  PrefKeys.hasLaunched.name,
  PrefKeys.openProfile.name,
  PrefKeys.profilesToErase.name,
  PrefKeys.lastDeviceIsTv.name,
  PrefKeys.lastDeviceIsDesktopOs.name,
  PrefKeys.lastDeviceTotalRamMb.name,
  PrefKeys.cloudStreamEnabled.name,
  PrefKeys.nuvioEnabled.name,
  PrefKeys.stremioCinemetaHelps.name,
  PrefKeys.cloudStreamHomeProvider.name,
  PrefKeys.nuvioTmdbApiKey.name,
  PrefKeys.activeProviderName.name,
  PrefKeys.homeSyncedRowShown.name,
  PrefKeys.exploreMode.name,
  PrefKeys.exploreAnimeTitleLanguage.name,
  PrefKeys.playerBufferSeconds.name,
  PrefKeys.playerDecoderMode.name,
  PrefKeys.playerAudioPassthrough.name,
  PrefKeys.playerToneMapping.name,
  PrefKeys.playerDeinterlace.name,
  PrefKeys.playerNightMode.name,
  PrefKeys.playerBackgroundAudio.name,
  PrefKeys.dohEnabled.name,
  PrefKeys.dohProvider.name,
  PrefKeys.dohCustomUrl.name,
  PrefKeys.debridMark.name,
  PrefKeys.playerAutoplayNext.name,
  PrefKeys.playerAudioDelays.name,
  PrefKeys.playerKnownServers.name,
  PrefKeys.playerKnownChannels.name,
  PrefKeys.playerSubtitleSearchLanguages.name,
  PrefKeys.playerStyledSubtitlesMine.name,
  PrefKeys.playerSubtitleLanguage.name,
  PrefKeys.playerSeekPictures.name,
  PrefKeys.playerStatsOverlay.name,
  PrefKeys.updateCheckedAt.name,
  PrefKeys.updateFoundTag.name,
  PrefKeys.partyName.name,
  PrefKeys.skipFiller.name,
  PrefKeys.forYou.name,
  PrefKeys.forYouNot.name,
  PrefKeys.phoneRemote.name,
  PrefKeys.discordStatus.name,
  PrefKeys.syncState.name,
  PrefKeys.syncServer.name,
  PrefKeys.extensionsWanted.name,
};

/// A `settings_box` with everything v2 kept in it.
Map<String, Object?> fullV2Settings() {
  final keys = v2PrefKeys();
  return {
    for (var i = 0; i < keys.length; i++) keys[i].name: sampleValue(keys[i], i),
    'custom_base_url_com.example.plugin': 'https://mirror.test',
    'some_future_key': true,
    _searchHistoryKey: <String>['newest', 'older', 'oldest'],
    _overridesKey: '{"a":true,"b":false}',
    _outboxKey: '[{"key":"k"}]',
    for (final key in SecureKeys.v2) key: 'plaintext $key',
    for (final key in V2SettingsKeys.dead) key: 300,
  };
}

/// What of [fullV2Settings] doesn't come along.
final Set<String> _leftBehind = {
  ...V2SettingsKeys.dead,
  ...V2SettingsKeys.oldPlayerOnly,
};

/// What `jsonEncode` makes of the box, to see whether planning changed it.
String _snapshot(Map<Object, Object?> box) =>
    jsonEncode({for (final e in box.entries) '${e.key}': e.value});

/// Plans in another isolate. A top-level function, so the closure holds the box
/// and nothing else.
Future<SettingsImportPlan> _planInIsolate(Map<Object, Object?> box) =>
    Isolate.run(() => planSettingsImport(box));

void _expectSamePlan(SettingsImportPlan actual, SettingsImportPlan expected) {
  expect(actual.preferences, expected.preferences);
  expect(actual.secrets, expected.secrets);
  expect(actual.searchHistory, expected.searchHistory);
  expect(actual.episodeWatchOverrides, expected.episodeWatchOverrides);
  expect(actual.trackerOutbox, expected.trackerOutbox);
  expect(actual.dropped, expected.dropped);
}

void main() {
  group('planSettingsImport', () {
    test('values keep their name, type and value', () {
      final plan = planSettingsImport({
        'player_sub_size': 26.0,
        'player_sub_bg': 0x80000000,
        'download_concurrency': 7,
        'active_provider_id': '__NONE__',
        'custom_base_url_com.a': 'https://a',
        'some_unknown_key': true,
      });
      expect(plan.preferences, {
        'player_sub_size': 26.0,
        'player_sub_bg': 0x80000000,
        'download_concurrency': 7,
        'active_provider_id': '__NONE__',
        'custom_base_url_com.a': 'https://a',
        'some_unknown_key': true,
      });
      expect(plan.preferences['player_sub_size'], isA<double>());
      expect(plan.preferences['player_sub_bg'], isA<int>());
      expect(plan.preferences['download_concurrency'], isA<int>());
      expect(plan.dropped, isEmpty);
    });

    test('null values and unsupported types are dropped with a reason', () {
      final plan = planSettingsImport({
        'home_category_filter': null,
        'some_map': <String, Object?>{'a': 1},
        'some_mixed_list': <Object?>['a', 1],
        'some_list_with_null': <Object?>['a', null],
        'some_list_of_lists': <Object?>[
          <Object?>['a'],
        ],
        'kept': 'yes',
      });
      expect(plan.preferences, {'kept': 'yes'});
      expect(plan.dropped, {
        'home_category_filter': _nullValue,
        'some_map': _unsupportedType,
        'some_mixed_list': _unsupportedType,
        'some_list_with_null': _unsupportedType,
        'some_list_of_lists': _unsupportedType,
      });
    });

    test('the dead keys are dropped', () {
      expect(V2SettingsKeys.dead, {
        'player_readahead',
        'player_hdr_mode',
        'player_hdr_compute_peak',
        'player_hdr_target_peak',
        'player_tone_map',
        'player_inverse_tone_map',
        'player_network_buffer_mb',
        'dev_use_loader',
        'title_position',
      });
      final plan = planSettingsImport({
        for (final key in V2SettingsKeys.dead) key: 300,
        'player_show_volume': false,
      });
      expect(plan.preferences, {'player_show_volume': false});
      expect(plan.dropped.keys, unorderedEquals(V2SettingsKeys.dead));
      expect(plan.dropped.values.toSet(), {_deadKey});

      // Whatever they hold: nothing reads them, so there is nothing to keep.
      final odd = planSettingsImport({
        for (final key in V2SettingsKeys.dead) key: null,
        'player_hdr_mode': <String, Object?>{'a': 1},
      });
      expect(odd.preferences, isEmpty);
      expect(odd.dropped.keys, unorderedEquals(V2SettingsKeys.dead));
      expect(odd.dropped.values.toSet(), {_deadKey});
    });

    test('how opaque the box behind subtitles is, where v2 stored its own '
        'default with a size or a colour', () {
      Set<String> dropped(Map<String, Object> settings) {
        final plan = planSettingsImport({'player_sub_size': 30.0, ...settings});
        expect(plan.preferences, {
          'player_sub_size': 30.0,
          for (final MapEntry(:key, :value) in settings.entries)
            if (!plan.dropped.containsKey(key)) key: value,
        });
        for (final why in plan.dropped.values) {
          expect(why, 'v2\'s default, which nobody chose');
        }
        return plan.dropped.keys.toSet();
      }

      const opacity = 'player_sub_bg_opacity';
      expect(dropped({opacity: 0.5, 'player_sub_bg': 0}), {opacity});
      expect(dropped({opacity: 0.5}), isEmpty);
      // Whoever has set one of the two has seen both.
      expect(dropped({opacity: 0.5, 'player_sub_bg': 0xFF303030}), isEmpty);
      expect(dropped({opacity: 0.0, 'player_sub_bg': 0}), isEmpty);
      expect(dropped({opacity: 0.6, 'player_sub_bg': 0}), isEmpty);
    });

    test('the outline that a reset in v2 stored, and none that was chosen', () {
      const outline = 'player_sub_outline';
      const reset = <String, Object>{
        'player_sub_size': 22.0,
        'player_sub_color': 0xFFFFFFFF,
        'player_sub_bg': 0,
        'player_sub_bg_opacity': 0.5,
        outline: 'thin',
        'player_sub_raise': 0.0,
        'player_sub_bold': false,
        'player_sub_font': 'standard',
        'player_sub_text_opacity': 1.0,
        'player_sub_encoding': '',
      };
      Map<String, Object> kept(Map<String, Object> settings) =>
          planSettingsImport(settings).preferences;
      expect(kept(reset), {
        for (final MapEntry(:key, :value) in reset.entries)
          if (key != outline && key != 'player_sub_bg_opacity') key: value,
      });
      expect(
        kept({...reset, outline: 'thick'}),
        containsPair(outline, 'thick'),
      );
      expect(kept({outline: 'thin'}), {outline: 'thin'});
    });

    test('hardware decoding switched off in v2 is not taken over', () {
      // It was a way round faults of v2's player: v3 begins with Auto.
      expect(V2SettingsKeys.oldPlayerOnly, {'player_hw_dec'});
      for (final Object? value in [false, true, null, 'yes']) {
        final plan = planSettingsImport({
          'player_hw_dec': value,
          'player_show_volume': false,
        });
        expect(plan.preferences, {'player_show_volume': false});
        expect(plan.dropped, {'player_hw_dec': _oldPlayerOnly});
      }
    });

    test('search history keeps strings only, newest first', () {
      final plan = planSettingsImport({
        _searchHistoryKey: <Object?>['b', 3, 'a'],
      });
      expect(plan.searchHistory, ['b', 'a']);
      expect(plan.searchHistory, isA<List<String>>());
      expect(plan.preferences, isEmpty);
      expect(plan.dropped, isEmpty);
    });

    test('episode-watch overrides parse as v2 read them', () {
      final plan = planSettingsImport({
        _overridesKey: '{"h1":true,"h2":false,"h3":"yes"}',
      });
      // value == true, as v2.
      expect(plan.episodeWatchOverrides, {
        'h1': true,
        'h2': false,
        'h3': false,
      });
      expect(plan.preferences, isEmpty);
      expect(plan.dropped, isEmpty);
    });

    test('malformed overrides JSON imports nothing, as v2 read it', () {
      final plan = planSettingsImport({_overridesKey: '{"h1":tru'});
      expect(plan.episodeWatchOverrides, isEmpty);
      expect(plan.dropped, {_overridesKey: _overridesMalformed});
      expect(plan.preferences, isEmpty);
    });

    test(
      'the outbox string and the plaintext secure fallbacks go to their homes',
      () {
        final plan = planSettingsImport({
          'tracking_sync_outbox_v1': '[]',
          'trakt_access_token': 't',
          'player_os_pass': 'p',
        });
        expect(plan.trackerOutbox, '[]');
        expect(plan.secrets, {
          'trakt_access_token': 't',
          'player_os_pass': 'p',
        });
        expect(plan.preferences, isEmpty);
        expect(plan.dropped, isEmpty);
      },
    );

    test(
      'an empty or non-string plaintext secret is dropped, as v2 never moved '
      'one',
      () {
        final plan = planSettingsImport({
          'mal_access_token': '',
          'simkl_token_expires_at': 7,
          'trakt_access_token': 'kept',
        });
        expect(plan.secrets, {'trakt_access_token': 'kept'});
        expect(plan.dropped, {
          'mal_access_token': _emptySecret,
          'simkl_token_expires_at': _secretNotText,
        });
        // Dropped, not demoted: a secret that cannot be moved must not turn up
        // as a plain preference either.
        expect(plan.preferences, isEmpty);
      },
    );

    test('an empty box gives an empty plan', () {
      final plan = planSettingsImport({});
      expect(plan.preferences, isEmpty);
      expect(plan.secrets, isEmpty);
      expect(plan.searchHistory, isEmpty);
      expect(plan.episodeWatchOverrides, isEmpty);
      expect(plan.trackerOutbox, isNull);
      expect(plan.dropped, isEmpty);
    });
  });

  group('preferences', () {
    test('every setting of PrefKeys that comes along keeps its name, type and '
        'value', () {
      // v2's settings_box held fifty-eight of PrefKeys' settings, all but
      // _v3Own's. The plan imports any key of PrefKeys, so a key of v3's own
      // left out of _v3Own is caught by the count alone (plan 3H, Ruling
      // 3H-32).
      expect(
        v2PrefKeys(),
        hasLength(58),
        reason: "a key v2's settings_box never held is missing from _v3Own",
      );
      final keys = v2PrefKeys();
      final samples = [
        for (var i = 0; i < keys.length; i++) sampleValue(keys[i], i),
      ];
      // The samples must cover every type, or the loop below proves little.
      expect(samples.whereType<double>(), isNotEmpty);
      expect(samples.whereType<int>(), isNotEmpty);
      expect(samples.whereType<bool>(), isNotEmpty);
      expect(samples.whereType<String>(), isNotEmpty);

      final plan = planSettingsImport({
        for (var i = 0; i < keys.length; i++) keys[i].name: samples[i],
      });

      expect(plan.dropped, {'player_hw_dec': _oldPlayerOnly});
      expect(plan.preferences.keys, [
        for (final key in carriedPrefKeys()) key.name,
      ]);
      for (var i = 0; i < keys.length; i++) {
        if (plan.dropped.containsKey(keys[i].name)) continue;
        final stored = plan.preferences[keys[i].name];
        // == alone would pass 26.0 for 26.
        expect(
          stored.runtimeType,
          samples[i].runtimeType,
          reason: keys[i].name,
        );
        expect(stored, samples[i], reason: keys[i].name);
      }
    });

    test('the plan does not clamp, coerce or default anything', () {
      // v2 clamped in its getters (download_concurrency 1-10), and the adapters
      // over Preferences still do, so the stored value stays as it was.
      final plan = planSettingsImport({
        'download_concurrency': 99,
        'download_chunks': 0,
        // A whole double under an int key, an int under a double key: kept as
        // they are, not converted to what the key's table row says.
        'player_seek_duration': 10.0,
        'player_sub_size': 26,
        // The default is not written for a key that is absent either.
        'player_sub_raise': 0.0,
      });
      expect(plan.preferences, {
        'download_concurrency': 99,
        'download_chunks': 0,
        'player_seek_duration': 10.0,
        'player_sub_size': 26,
        'player_sub_raise': 0.0,
      });
      expect(plan.preferences['player_seek_duration'], isA<double>());
      expect(plan.preferences['player_sub_size'], isA<int>());
      expect(plan.preferences['player_sub_raise'], isA<double>());
    });

    // The program lead, 24 December: a stored quality is a person's choice.
    test('a quality comes along as it was stored, the filter mode also alone, '
        'and none is made up', () {
      const wifi = {'player_wifi_quality': 'q720'};
      const mobile = {'player_mobile_quality': 'q480'};
      const mode = {'player_quality_filter_mode': 'prefer'};
      for (final stored in <Map<String, Object>>[
        const {},
        wifi,
        mobile,
        mode,
        {...wifi, ...mobile},
        {...wifi, ...mobile, ...mode},
      ]) {
        final plan = planSettingsImport({'theme_mode': 'dark', ...stored});
        expect(plan.preferences, {'theme_mode': 'dark', ...stored});
        expect(plan.dropped, isEmpty);
      }
    });

    test('the none-chosen sentinel stays the string v2 wrote', () {
      final plan = planSettingsImport({
        'active_provider_id': PrefKeys.noActiveProvider,
      });
      expect(plan.preferences, {'active_provider_id': '__NONE__'});
      expect(plan.dropped, isEmpty);
    });

    test('unknown keys and custom_base_url_ keys are copied as raw '
        'preferences, of any supported type', () {
      final plan = planSettingsImport({
        'custom_base_url_com.a': 'https://a',
        'custom_base_url_': 'https://empty-package',
        'future_text': 'x',
        'future_flag': false,
        'future_count': 3,
        'future_ratio': 0.25,
        'future_names': <Object?>['a', 'b'],
      });
      expect(plan.preferences, {
        'custom_base_url_com.a': 'https://a',
        'custom_base_url_': 'https://empty-package',
        'future_text': 'x',
        'future_flag': false,
        'future_count': 3,
        'future_ratio': 0.25,
        'future_names': ['a', 'b'],
      });
      expect(plan.preferences['future_ratio'], isA<double>());
      expect(plan.dropped, isEmpty);
    });

    test(
      'a string keeps every character: empty, padded, multi-line, non-ASCII',
      () {
        // v2 read an unset audio language or encoding as '', so '' is a value
        // to keep as it is, and nothing may be trimmed.
        const strings = <Object, Object?>{
          'player_audio_language': '',
          'player_sub_encoding': '',
          'download_directory': ' ',
          'default_home_screen': '  /library  ',
          'tmdb_api_key': 'line one\nline two\t',
          'language': 'kn-IN \u{1F600} \u0C95\u0CA8\u0CCD\u0CA8\u0CA1',
        };
        final plan = planSettingsImport(strings);
        expect(plan.preferences, strings);
        expect(plan.dropped, isEmpty);
      },
    );

    test('a list of strings becomes a List<String>, empty included', () {
      final plan = planSettingsImport({
        'names': <Object?>['a', 'b'],
        'nothing': <Object?>[],
      });
      expect(plan.preferences['names'], isA<List<String>>());
      expect(plan.preferences['names'], ['a', 'b']);
      expect(plan.preferences['nothing'], isA<List<String>>());
      expect(plan.preferences['nothing'], isEmpty);
    });

    test(
      'a number JSON cannot hold is dropped, so the store stays writable',
      () {
        // The desktop backends write the whole store as JSON each time, so one NaN
        // would make every later write of every setting fail.
        expect(
          () => jsonEncode({'a': double.nan}),
          throwsA(isA<JsonUnsupportedObjectError>()),
        );
        final plan = planSettingsImport({
          'player_sub_size': double.nan,
          'player_sub_raise': double.infinity,
          'player_sub_bg_opacity': double.negativeInfinity,
          'player_sub_text_opacity': 0.75,
        });
        expect(plan.preferences, {'player_sub_text_opacity': 0.75});
        expect(plan.dropped, {
          'player_sub_size': _notFinite,
          'player_sub_raise': _notFinite,
          'player_sub_bg_opacity': _notFinite,
        });
        expect(() => jsonEncode(plan.preferences), returnsNormally);
      },
    );

    test('a non-string box key is dropped with a reason', () {
      final plan = planSettingsImport({7: 'seven', 'kept': 'yes'});
      expect(plan.preferences, {'kept': 'yes'});
      expect(plan.dropped, {'7': _keyNotText});
    });

    test('a null under any key is dropped with the same reason', () {
      final plan = planSettingsImport({
        'theme_mode': null,
        'unknown_key': null,
        'custom_base_url_com.a': null,
        _searchHistoryKey: null,
        _overridesKey: null,
        _outboxKey: null,
        'trakt_access_token': null,
      });
      expect(plan.preferences, isEmpty);
      expect(plan.secrets, isEmpty);
      expect(plan.dropped.values.toSet(), {_nullValue});
      expect(plan.dropped.length, 7);
    });

    test('preferences come out in the box order', () {
      final plan = planSettingsImport({'b': 1, 'a': 2, 'c': 3});
      expect(plan.preferences.keys, ['b', 'a', 'c']);
    });

    test('the importer marker is not a v2 setting and is not imported', () {
      // A settings_box never holds it; if one did, copying it would make the
      // import look finished before it has run.
      final plan = planSettingsImport({'v2_import_version': 5, 'kept': 1});
      expect(plan.preferences, {'kept': 1});
      expect(plan.dropped, {'v2_import_version': _importerMarker});
    });

    test(
      'nor is the count of interrupted launches, so a box cannot fake it',
      () {
        // 1G's migration screen offers its two choices before the import runs
        // again when this count is 2 or more. A copy of it from a settings_box
        // would put that screen up on a launch that never started an import.
        final plan = planSettingsImport({
          'v2_import_interrupted_launches': 2,
          'kept': 1,
        });
        expect(plan.preferences, {'kept': 1});
        expect(plan.dropped, {
          'v2_import_interrupted_launches': _importerMarker,
        });
      },
    );

    // v3's own (plan 3F, Ruling 3F-8): v2's settings_box never held either
    // key, and v2 kept its Explore mode, `explore_mode_type`, in its own
    // SharedPreferences, which no step reads (R3-40). So a person coming from
    // v2 starts as a fresh install does: on TMDB, with English titles.
    test('an import leaves explore_mode and explore_anime_title_language at '
        'their defaults', () async {
      final names = [
        PrefKeys.exploreMode.name,
        PrefKeys.exploreAnimeTitleLanguage.name,
      ];
      final plan = planSettingsImport(fullV2Settings());
      for (final name in names) {
        expect(plan.preferences.containsKey(name), isFalse, reason: name);
        expect(plan.dropped.containsKey(name), isFalse, reason: name);
      }

      // Written as the import's settings step writes a plan, by setRaw, to
      // a store a fresh install opens: each key reads its default.
      SharedPreferencesAsyncPlatform.instance =
          InMemorySharedPreferencesAsync.empty();
      final preferences = await Preferences.open();
      for (final MapEntry(:key, :value) in plan.preferences.entries) {
        await preferences.setRaw(key, value);
      }
      expect(preferences.peek(PrefKeys.exploreMode), 'tmdb');
      expect(preferences.peek(PrefKeys.exploreAnimeTitleLanguage), 'english');
      for (final name in names) {
        expect(preferences.containsRaw(name), isFalse, reason: name);
      }
    });
  });

  group('secrets', () {
    test("v3's own name is none of what the importer looks for", () {
      expect(SecureKeys.v2, hasLength(14));
      expect(
        V2SettingsKeys.homeOf(SecureKeys.extensionValuesKey),
        isNot(V2KeyHome.secure),
      );
    });

    test('each secure key moves its plaintext value, and only to secrets', () {
      final plan = planSettingsImport({
        for (final key in SecureKeys.v2) key: 'plaintext $key',
      });
      expect(plan.secrets, {
        for (final key in SecureKeys.v2) key: 'plaintext $key',
      });
      expect(plan.secrets.length, 14);
      expect(plan.preferences, isEmpty);
      expect(plan.dropped, isEmpty);
    });

    test('v2 moved a plaintext value only when it was a non-empty string', () {
      const corpus = <Object?>[
        null,
        '',
        ' ',
        'token',
        0,
        7,
        1.5,
        true,
        <Object?>['token'],
        <String, Object?>{'token': 'x'},
      ];
      for (final key in SecureKeys.v2) {
        for (final stored in corpus) {
          final plan = planSettingsImport({key: stored});
          final reason = '$key: ${stored.runtimeType}';
          expect(
            plan.secrets.containsKey(key),
            v2MovedToSecureStore(stored),
            reason: reason,
          );
          if (v2MovedToSecureStore(stored)) {
            expect(plan.secrets[key], stored, reason: reason);
            expect(plan.dropped, isEmpty, reason: reason);
          } else {
            expect(plan.dropped.keys, [key], reason: reason);
          }
          // Whatever it was, it is not a preference.
          expect(plan.preferences, isEmpty, reason: reason);
        }
      }
    });

    test('the reason says what was wrong with the secret', () {
      final plan = planSettingsImport({
        'trakt_access_token': null,
        'trakt_refresh_token': '',
        'trakt_token_expires_at': 1700000000000,
        'simkl_access_token': true,
      });
      expect(plan.dropped, {
        'trakt_access_token': _nullValue,
        'trakt_refresh_token': _emptySecret,
        'trakt_token_expires_at': _secretNotText,
        'simkl_access_token': _secretNotText,
      });
    });

    test(
      'OpenSubtitles and SubDL names and keys are preferences, as in v2',
      () {
        // Only the two passwords are secure keys; the rest of the accounts' fields
        // sat in settings_box as plain settings.
        final plan = planSettingsImport({
          'player_os_user': 'user',
          'player_os_key': 'key',
          'player_subdl_email': 'a@b.test',
          'player_subdl_key': 'key',
          'player_ss_key': 'key',
          'player_os_pass': 'pass',
          'player_subdl_pass': 'pass',
        });
        expect(plan.secrets, {
          'player_os_pass': 'pass',
          'player_subdl_pass': 'pass',
        });
        expect(plan.preferences.keys, [
          'player_os_user',
          'player_os_key',
          'player_subdl_email',
          'player_subdl_key',
          'player_ss_key',
        ]);
      },
    );
  });

  group('search history', () {
    test('matches getSearchHistory on a corpus', () {
      final corpus = <Object?>[
        <Object?>['b', 3, 'a'],
        <Object?>[],
        <Object?>['only'],
        <Object?>[null, 'x', null],
        <Object?>[
          <Object?>['nested'],
          'y',
        ],
        <Object?>['', ' ', 'dup', 'dup'],
        <Object?>[1, 2, 3],
        'not a list',
        7,
        true,
        <String, Object?>{'a': 'b'},
      ];
      for (final stored in corpus) {
        final plan = planSettingsImport({_searchHistoryKey: stored});
        expect(
          plan.searchHistory,
          v2SearchHistory(stored),
          reason: '${stored.runtimeType}: $stored',
        );
      }
    });

    test('keeps blanks and repeats: the store normalises, not the plan', () {
      final plan = planSettingsImport({
        _searchHistoryKey: <Object?>['Dune', ' ', 'dune', ''],
      });
      expect(plan.searchHistory, ['Dune', ' ', 'dune', '']);
    });

    test('a value that is not a list is dropped with a reason', () {
      final plan = planSettingsImport({_searchHistoryKey: 'dune'});
      expect(plan.searchHistory, isEmpty);
      expect(plan.dropped, {_searchHistoryKey: _notAList});
      expect(plan.preferences, isEmpty);
    });
  });

  group('episode-watch overrides', () {
    // The raw string and the reason the plan gives for it, if any.
    const corpus = <(String, String?)>[
      ('', null),
      ('{}', null),
      ('{"h1":true,"h2":false,"h3":"yes"}', null),
      ('{"a":true,"b":1,"c":null,"d":"true","e":[true],"f":{"g":true}}', null),
      ('{"a":true,"a":false}', null),
      ('{"":true}', null),
      ('{"AbC":true,"\u00C4\u00D6":false,"k 1":true}', null),
      ('[]', _overridesNotObject),
      ('[true]', _overridesNotObject),
      ('null', _overridesNotObject),
      ('true', _overridesNotObject),
      ('42', _overridesNotObject),
      ('"text"', _overridesNotObject),
      ('{', _overridesMalformed),
      ('{"a":', _overridesMalformed),
      ('{"a":true,}', _overridesMalformed),
      ('not json', _overridesMalformed),
      ('   ', _overridesMalformed),
      ('{"a":true} trailing', _overridesMalformed),
    ];

    test('matches _readEpisodeWatchOverrides on a corpus, and says when it '
        'read none', () {
      for (final (raw, reason) in corpus) {
        final plan = planSettingsImport({_overridesKey: raw});
        expect(
          plan.episodeWatchOverrides,
          v2ReadOverrides(raw),
          reason: 'raw: $raw',
        );
        expect(
          plan.dropped,
          reason == null ? isEmpty : {_overridesKey: reason},
          reason: 'raw: $raw',
        );
        expect(plan.preferences, isEmpty);
      }
    });

    test('a value is watched only when it is exactly true', () {
      final plan = planSettingsImport({
        _overridesKey: '{"t":true,"f":false,"one":1,"s":"true","n":null}',
      });
      expect(plan.episodeWatchOverrides, {
        't': true,
        'f': false,
        'one': false,
        's': false,
        'n': false,
      });
    });

    test('keeps every mark, in the order of the string', () {
      final plan = planSettingsImport({
        _overridesKey: jsonEncode({
          for (var i = 0; i < 20000; i++) 'k$i': i.isEven,
        }),
      });
      expect(plan.episodeWatchOverrides.length, 20000);
      expect(plan.episodeWatchOverrides['k0'], isTrue);
      expect(plan.episodeWatchOverrides['k19999'], isFalse);
      expect(plan.episodeWatchOverrides.keys.first, 'k0');
      expect(plan.episodeWatchOverrides.keys.last, 'k19999');
    });

    test('a value that is not a string reads as none, with a reason', () {
      // v2 threw a TypeError on these, so there is nothing it read.
      for (final stored in <Object?>[
        5,
        true,
        1.5,
        <Object?>['{}'],
        <String, Object?>{'a': true},
      ]) {
        final plan = planSettingsImport({_overridesKey: stored});
        expect(plan.episodeWatchOverrides, isEmpty);
        expect(plan.dropped, {_overridesKey: _overridesNotText});
      }
    });
  });

  group('tracker outbox', () {
    test('a string is kept as it is, empty included', () {
      for (final text in ['[]', '', '  ', '{"not":"checked"}', 'not json']) {
        final plan = planSettingsImport({_outboxKey: text});
        expect(plan.trackerOutbox, text);
        expect(plan.dropped, isEmpty);
        expect(plan.preferences, isEmpty);
      }
    });

    test('anything else is dropped with a reason', () {
      for (final stored in <Object?>[
        5,
        false,
        1.5,
        <Object?>['[]'],
        <String, Object?>{'a': 1},
      ]) {
        final plan = planSettingsImport({_outboxKey: stored});
        expect(plan.trackerOutbox, isNull);
        expect(plan.dropped, {_outboxKey: _outboxNotText});
      }
    });
  });

  group('V2SettingsKeys', () {
    test('V2KeyHome has the six homes', () {
      expect(V2KeyHome.values, [
        V2KeyHome.preference,
        V2KeyHome.searchHistory,
        V2KeyHome.episodeWatchOverrides,
        V2KeyHome.trackerOutbox,
        V2KeyHome.secure,
        V2KeyHome.dropped,
      ]);
    });

    test('homeOf names the home of every kind of key', () {
      expect(V2SettingsKeys.homeOf(_searchHistoryKey), V2KeyHome.searchHistory);
      expect(
        V2SettingsKeys.homeOf(_overridesKey),
        V2KeyHome.episodeWatchOverrides,
      );
      expect(V2SettingsKeys.homeOf(_outboxKey), V2KeyHome.trackerOutbox);
      for (final key in SecureKeys.v2) {
        expect(V2SettingsKeys.homeOf(key), V2KeyHome.secure, reason: key);
      }
      for (final key in V2SettingsKeys.dead) {
        expect(V2SettingsKeys.homeOf(key), V2KeyHome.dropped, reason: key);
      }
      for (final key in V2SettingsKeys.oldPlayerOnly) {
        expect(V2SettingsKeys.homeOf(key), V2KeyHome.dropped, reason: key);
      }
      for (final key in carriedPrefKeys()) {
        expect(
          V2SettingsKeys.homeOf(key.name),
          V2KeyHome.preference,
          reason: key.name,
        );
      }
      expect(
        V2SettingsKeys.homeOf(PrefKeys.customBaseUrl('com.a').name),
        V2KeyHome.preference,
      );
      expect(V2SettingsKeys.homeOf('some_unknown_key'), V2KeyHome.preference);
      expect(V2SettingsKeys.homeOf(''), V2KeyHome.preference);
      expect(V2SettingsKeys.homeOf('v2_import_version'), V2KeyHome.dropped);
      expect(
        V2SettingsKeys.homeOf('v2_import_interrupted_launches'),
        V2KeyHome.dropped,
      );
    });

    test('no key has two homes', () {
      final prefNames = {for (final key in PrefKeys.all) key.name};
      final special = {_searchHistoryKey, _overridesKey, _outboxKey};
      expect(prefNames.intersection(SecureKeys.all), isEmpty);
      expect(prefNames.intersection(V2SettingsKeys.dead), isEmpty);
      expect(prefNames.intersection(special), isEmpty);
      expect(SecureKeys.v2.intersection(V2SettingsKeys.dead), isEmpty);
      expect(SecureKeys.v2.intersection(special), isEmpty);
      expect(V2SettingsKeys.dead.intersection(special), isEmpty);
    });
  });

  group('a whole box', () {
    test('each key goes to exactly one home', () {
      final box = fullV2Settings();
      final plan = planSettingsImport(box);

      final prefs = carriedPrefKeys();
      expect(plan.preferences.keys, [
        for (final key in prefs) key.name,
        'custom_base_url_com.example.plugin',
        'some_future_key',
      ]);
      expect(plan.secrets.keys, unorderedEquals(SecureKeys.v2));
      expect(plan.searchHistory, ['newest', 'older', 'oldest']);
      expect(plan.episodeWatchOverrides, {'a': true, 'b': false});
      expect(plan.trackerOutbox, '[{"key":"k"}]');
      expect(plan.dropped.keys, unorderedEquals(_leftBehind));

      // Every key of the box is somewhere, and nowhere twice.
      final placed = [
        ...plan.preferences.keys,
        ...plan.secrets.keys,
        ...plan.dropped.keys,
        _searchHistoryKey,
        _overridesKey,
        _outboxKey,
      ];
      expect(placed, unorderedEquals(box.keys));
    });

    test('the box is not changed by planning', () {
      final box = <Object, Object?>{...fullV2Settings(), 7: 'x'};
      final before = _snapshot(box);
      planSettingsImport(box);
      expect(_snapshot(box), before);
      expect(box.length, fullV2Settings().length + 1);
    });

    test('the plan cannot be modified', () {
      final plan = planSettingsImport({
        'a': 1,
        'names': <Object?>['x'],
        'trakt_access_token': 't',
        _searchHistoryKey: <Object?>['q'],
        _overridesKey: '{"k":true}',
        'player_hdr_mode': 'x',
      });
      expect(() => plan.preferences['b'] = 2, throwsUnsupportedError);
      expect(() => plan.secrets['b'] = 'x', throwsUnsupportedError);
      expect(() => plan.searchHistory.add('x'), throwsUnsupportedError);
      expect(
        () => plan.episodeWatchOverrides['b'] = true,
        throwsUnsupportedError,
      );
      expect(() => plan.dropped['b'] = 'x', throwsUnsupportedError);
      expect(
        () => (plan.preferences['names']! as List<String>).add('y'),
        throwsUnsupportedError,
      );
    });

    test('runs in another isolate and comes back whole', () async {
      // The importer may plan where it parsed the box, and the plan holds
      // secrets, so it must travel.
      final box = <Object, Object?>{
        ...fullV2Settings(),
        'bad': <String, Object?>{'a': 1},
        7: 'x',
      };
      _expectSamePlan(await _planInIsolate(box), planSettingsImport(box));
    });

    test(
      'a settings box written by real Hive keeps every value and type',
      () async {
        final dir = Directory.systemTemp.createTempSync(
          'sky_data_settings_plan_',
        );
        addTearDown(() => dir.deleteSync(recursive: true));
        final written = fullV2Settings();
        await writeHiveBox(dir, 'settings_box', written);

        final snapshot = await V2BoxReader(dir).read(V2Box.settings);
        expect(snapshot.outcome, BoxReadOutcome.ok);
        final plan = planSettingsImport(snapshot.entries);

        // What v2's own getters would have answered: the stored value, as Hive
        // reads it back, under the same name.
        for (final key in carriedPrefKeys()) {
          final stored = plan.preferences[key.name];
          expect(
            stored.runtimeType,
            written[key.name].runtimeType,
            reason: key.name,
          );
          expect(stored, written[key.name], reason: key.name);
        }
        expect(
          plan.preferences['custom_base_url_com.example.plugin'],
          'https://mirror.test',
        );
        expect(plan.preferences['some_future_key'], true);
        expect(
          plan.searchHistory,
          v2SearchHistory(snapshot.entries[_searchHistoryKey]),
        );
        expect(
          plan.episodeWatchOverrides,
          v2ReadOverrides(snapshot.entries[_overridesKey] as String?),
        );
        expect(plan.trackerOutbox, written[_outboxKey]);
        for (final key in SecureKeys.v2) {
          expect(plan.secrets[key], 'plaintext $key');
        }
        expect(plan.dropped.keys, unorderedEquals(_leftBehind));
      },
    );
  });

  group('messy boxes', () {
    test('a reason never holds a value', () {
      const canary = 'CANARY-5e1d9c';
      final plan = planSettingsImport({
        'mal_access_token': <Object?>[canary],
        'trakt_access_token': 5,
        'debrid_api_key': '',
        _searchHistoryKey: canary,
        // FormatException messages quote the source, so a reason built from one
        // would leak this.
        _overridesKey: '{"$canary": ',
        _outboxKey: <Object?>[canary],
        'some_pref': <String, Object?>{canary: canary},
        'some_list': <Object?>[canary, 1],
        7: canary,
        'player_hdr_mode': canary,
        'v2_import_version': canary,
        'theme_mode': null,
      });
      expect(plan.dropped.length, 12);
      for (final entry in plan.dropped.entries) {
        expect(entry.key, isNot(contains(canary)));
        expect(entry.value, isNot(contains(canary)), reason: entry.key);
        expect(entry.value, isNotEmpty, reason: entry.key);
      }
      expect(plan.preferences, isEmpty);
      expect(plan.secrets, isEmpty);
      expect(plan.searchHistory, isEmpty);
      expect(plan.trackerOutbox, isNull);
    });

    test('a secret that is not a string never lands in preferences', () {
      final plan = planSettingsImport({
        for (final key in SecureKeys.v2) key: <Object?>['x'],
      });
      expect(plan.preferences, isEmpty);
      expect(plan.secrets, isEmpty);
      expect(plan.dropped.keys, unorderedEquals(SecureKeys.v2));
    });

    test('no value of any type makes the plan throw or land in two places', () {
      final random = Random(1213);
      Object? junk() => switch (random.nextInt(18)) {
        0 => null,
        1 => true,
        2 => false,
        3 => 0,
        4 => -7,
        5 => 0x80000000,
        6 => 1.5,
        7 => 26.0,
        8 => double.nan,
        9 => double.infinity,
        10 => '',
        11 => 'text',
        12 => '{"a":true,"b":"x"}',
        13 => '[1,2',
        14 => <Object?>[],
        15 => <Object?>['a', 'b'],
        16 => <Object?>['a', 1],
        _ => <String, Object?>{'a': 1},
      };

      final names = <Object>[
        for (final key in PrefKeys.all) key.name,
        ...SecureKeys.v2,
        ...V2SettingsKeys.dead,
        _searchHistoryKey,
        _overridesKey,
        _outboxKey,
        'custom_base_url_com.a',
        'unknown_key',
        7,
        -1,
      ];
      final special = {
        _searchHistoryKey,
        _overridesKey,
        _outboxKey,
        ...SecureKeys.v2,
        ...V2SettingsKeys.dead,
        'v2_import_version',
        'v2_import_interrupted_launches',
      };
      for (var round = 0; round < 300; round++) {
        final box = <Object, Object?>{
          for (final name in names)
            if (random.nextInt(4) != 0) name: junk(),
        };
        final plan = planSettingsImport(box);

        for (final entry in plan.preferences.entries) {
          final value = entry.value;
          expect(
            value is String ||
                value is bool ||
                value is int ||
                (value is double && value.isFinite) ||
                value is List<String>,
            isTrue,
            reason: '${entry.key}: ${value.runtimeType}',
          );
          expect(special, isNot(contains(entry.key)));
        }
        expect(() => jsonEncode(plan.preferences), returnsNormally);
        for (final entry in plan.secrets.entries) {
          expect(entry.value, isNotEmpty);
          expect(SecureKeys.v2, contains(entry.key));
        }
        for (final reason in plan.dropped.values) {
          expect(reason, isNotEmpty);
        }
        final seen = <String>{};
        for (final key in [
          ...plan.preferences.keys,
          ...plan.secrets.keys,
          ...plan.dropped.keys,
        ]) {
          expect(seen.add(key), isTrue, reason: 'in two places: $key');
        }
      }
    });
  });
}
