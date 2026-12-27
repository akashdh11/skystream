/// The settings group of the storage contract.
///
/// Every typed setting through `V2StorageService`: its default, its round trip
/// and that the value is kept under v2's name; the clamps and the sentinel; the
/// generic key-value calls.
library;

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';

import '../../../support/v2/v2_storage_service.dart';
import 'support.dart';

/// One setting: v2's name for it, its default, the values a round trip writes,
/// and how `V2StorageService` writes and reads it.
class _Setting {
  _Setting(
    this.key,
    this.initial,
    this.values,
    this.write,
    this.read, {
    this.byName = true,
  });

  final String key;
  final Object? initial;
  final List<Object> values;
  final Future<void> Function(V2StorageService storage, Object value) write;
  final Object? Function(V2StorageService storage) read;

  /// Whether `getPlayerSetting(key)` reads the same value: the setting is
  /// kept under v2's name, which is how a stored v2 value reaches it.
  final bool byName;
}

final List<_Setting> _storageSettings = [
  _Setting(
    'theme_mode',
    null,
    ['dark', 'light'],
    (s, v) => s.saveThemeMode(v as String),
    (s) => s.getThemeMode(),
  ),
  _Setting(
    'sidebar_expanded',
    null,
    [true, false],
    (s, v) => s.setSidebarExpanded(v as bool),
    (s) => s.getSidebarExpanded(),
  ),
  _Setting(
    'full_screen_mode',
    null,
    [false, true],
    (s, v) => s.setFullScreenMode(v as bool),
    (s) => s.getFullScreenMode(),
  ),
  _Setting(
    'declined_update_tag',
    null,
    ['v2.8.0', 'v2.9.0'],
    (s, v) => s.setDeclinedUpdateTag(v as String),
    (s) => s.getDeclinedUpdateTag(),
  ),
  _Setting(
    'default_home_screen',
    '/home',
    ['/library', '/search'],
    (s, v) => s.setDefaultHomeScreen(v as String),
    (s) => s.getDefaultHomeScreen(),
  ),
  _Setting(
    'download_directory',
    null,
    ['/data/downloads', '/data/more'],
    (s, v) => s.setDownloadDirectory(v as String),
    (s) => s.getDownloadDirectory(),
  ),
  _Setting(
    'download_concurrency',
    3,
    [1, 7, 10],
    (s, v) => s.setDownloadConcurrency(v as int),
    (s) => s.getDownloadConcurrency(),
  ),
  _Setting(
    'download_chunks',
    1,
    [4, 8],
    (s, v) => s.setDownloadChunks(v as int),
    (s) => s.getDownloadChunks(),
  ),
  _Setting(
    'dev_load_assets',
    false,
    [true, false],
    (s, v) => s.setDevLoadAssets(v as bool),
    (s) => s.getDevLoadAssets(),
  ),
  _Setting(
    'dev_qoe_log',
    false,
    [true, false],
    (s, v) => s.setDevQoeLog(v as bool),
    (s) => s.getDevQoeLog(),
  ),
  _Setting(
    'active_provider_id',
    null,
    ['sample.provider.alpha', 'sample.provider.beta'],
    (s, v) => s.setActiveProviderId(v as String),
    (s) => s.getActiveProviderId(),
  ),
  _Setting(
    'home_category_filter',
    null,
    ['series', 'anime'],
    (s, v) => s.setHomeCategory(v as String),
    (s) => s.getHomeCategory(),
  ),
  _Setting(
    'language',
    null,
    ['kn', 'hi'],
    (s, v) => s.setLanguage(v as String),
    (s) => s.getLanguage(),
  ),
  _Setting(
    'explore_language',
    'en-US',
    ['ja-JP', 'en-US'],
    (s, v) => s.setExploreLanguage(v as String),
    (s) => s.getExploreLanguage(),
  ),
  _Setting(
    'watch_history_enabled',
    true,
    [false, true],
    (s, v) => s.setWatchHistoryEnabled(v as bool),
    (s) => s.isWatchHistoryEnabled(),
  ),
  _Setting(
    'always_on_top',
    false,
    [true, false],
    (s, v) => s.setAlwaysOnTop(v as bool),
    (s) => s.isAlwaysOnTop(),
  ),
  _Setting(
    'github_proxy_enabled',
    false,
    [true, false],
    (s, v) => s.setGithubProxyEnabled(v as bool),
    (s) => s.isGithubProxyEnabled(),
  ),
  _Setting(
    'introdb_integration_enabled',
    false,
    [true, false],
    (s, v) => s.setIntroDbIntegrationEnabled(v as bool),
    (s) => s.isIntroDbIntegrationEnabled(),
  ),
  _Setting(
    'animeskip_integration_enabled',
    false,
    [true, false],
    (s, v) => s.setAnimeSkipIntegrationEnabled(v as bool),
    (s) => s.isAnimeSkipIntegrationEnabled(),
  ),
  // The queries are their own list, not a preference of the player's.
  _Setting(
    'search_history',
    <String>[],
    [
      ['query b', 'query a'],
      ['query one'],
    ],
    (s, v) => s.setSearchHistory(v as List<String>),
    (s) => s.getSearchHistory(),
    byName: false,
  ),
];

/// Each setting's default, then each value written and read back, and the
/// value read by v2's name for it.
void _registerRoundTrips(
  List<_Setting> settings,
  V2StorageService Function() storage,
) {
  for (final setting in settings) {
    test('${setting.key}: its default and its round trip', () async {
      final s = storage();
      expect(setting.read(s), setting.initial, reason: 'the default');
      for (final value in setting.values) {
        await setting.write(s, value);
        expect(setting.read(s), value, reason: 'after writing $value');
        if (setting.byName) {
          expect(
            s.getPlayerSetting<Object>(setting.key),
            value,
            reason: 'kept under v2\'s name, ${setting.key}',
          );
        }
      }
    });
  }
}

void settingsContract(ContractBackend backend) {
  V2StorageService storage() => backend.storage;

  group('settings', () {
    group('V2StorageService', () {
      _registerRoundTrips(_storageSettings, storage);

      test('writing one setting changes no other', () async {
        final s = storage();
        for (final setting in _storageSettings) {
          final before = {
            for (final other in _storageSettings) other.key: other.read(s),
          };
          final value = setting.values.firstWhere(
            (v) => v != before[setting.key],
          );
          await setting.write(s, value);
          expect(setting.read(s), value, reason: setting.key);
          for (final other in _storageSettings) {
            if (other.key == setting.key) continue;
            expect(
              other.read(s),
              before[other.key],
              reason: 'writing ${setting.key} changed ${other.key}',
            );
          }
        }
      });

      test(
        'download_concurrency is held to 1..10 when it is written',
        () async {
          final s = storage();
          for (final (written, read) in [
            (12, 10),
            (11, 10),
            (10, 10),
            (5, 5),
            (1, 1),
            (0, 1),
            (-5, 1),
          ]) {
            await s.setDownloadConcurrency(written);
            expect(s.getDownloadConcurrency(), read, reason: 'wrote $written');
          }
        },
      );

      test('download_chunks is held to 1..8 when it is written', () async {
        final s = storage();
        for (final (written, read) in [
          (9, 8),
          (8, 8),
          (4, 4),
          (1, 1),
          (0, 1),
          (-3, 1),
        ]) {
          await s.setDownloadChunks(written);
          expect(s.getDownloadChunks(), read, reason: 'wrote $written');
        }
      });

      test('a stored download count outside its range reads clamped', () async {
        // A value another build stored, or an import carried over unchanged.
        final s = storage();
        await s.setPlayerSetting('download_concurrency', 99);
        expect(s.getDownloadConcurrency(), 10);
        await s.setPlayerSetting('download_concurrency', 0);
        expect(s.getDownloadConcurrency(), 1);
        await s.setPlayerSetting('download_chunks', 99);
        expect(s.getDownloadChunks(), 8);
        await s.setPlayerSetting('download_chunks', 0);
        expect(s.getDownloadChunks(), 1);
      });

      test('a count is stored held to its range, under v2\'s name', () async {
        // v2 clamps a count when it writes it as well as when it reads it, so
        // the value kept under the setting's name is in range.
        final s = storage();
        for (final (written, kept) in [(12, 10), (0, 1)]) {
          await s.setDownloadConcurrency(written);
          expect(
            s.getPlayerSetting<int>('download_concurrency'),
            kept,
            reason: 'wrote $written',
          );
        }
        for (final (written, kept) in [(9, 8), (-3, 1)]) {
          await s.setDownloadChunks(written);
          expect(
            s.getPlayerSetting<int>('download_chunks'),
            kept,
            reason: 'wrote $written',
          );
        }
      });

      test('a blank download directory removes the key', () async {
        final s = storage();
        for (final blank in <String?>[null, '', '   ', '\t\n']) {
          await s.setDownloadDirectory('/data/downloads');
          expect(s.getDownloadDirectory(), '/data/downloads');
          await s.setDownloadDirectory(blank);
          expect(
            s.getDownloadDirectory(),
            isNull,
            reason: 'blank ${jsonEncode(blank)}',
          );
          expect(s.getString('download_directory'), isNull);
          expect(
            s.getPlayerSetting<String>(
              'download_directory',
              defaultValue: 'unset',
            ),
            'unset',
            reason: 'removed, not stored as an empty value',
          );
        }
      });

      test('no active provider is told apart from none chosen', () async {
        final s = storage();
        expect(s.getActiveProviderId(), isNull);
        expect(
          s.getString('active_provider_id'),
          isNull,
          reason: 'nothing was ever chosen',
        );

        await s.setActiveProviderId('sample.provider.alpha');
        expect(s.getActiveProviderId(), 'sample.provider.alpha');

        await s.setActiveProviderId(null);
        expect(s.getActiveProviderId(), isNull);
        expect(
          s.getString('active_provider_id'),
          '__NONE__',
          reason: 'choosing none is stored, as a sentinel',
        );

        await s.remove('active_provider_id');
        await s.setString('active_provider_id', '__NONE__');
        expect(
          s.getActiveProviderId(),
          isNull,
          reason: 'the sentinel a v2 install carries reads as none',
        );
      });

      test('setHomeCategory(null) clears the category', () async {
        final s = storage();
        await s.setHomeCategory('series');
        expect(s.getHomeCategory(), 'series');

        await s.setHomeCategory(null);
        expect(s.getHomeCategory(), isNull);
        expect(s.getString('home_category_filter'), isNull);

        await s.setHomeCategory('anime');
        expect(s.getHomeCategory(), 'anime', reason: 'and it can be set again');
      });

      test('a plugin\'s custom base URL is kept per package', () async {
        final s = storage();
        expect(s.getCustomBaseUrl('com.example.alpha'), isNull);

        await s.setCustomBaseUrl(
          'com.example.alpha',
          'https://a.example.test/',
        );
        await s.setCustomBaseUrl(
          'com.example.beta',
          'https://b.example.test:8443/api',
        );
        expect(
          s.getCustomBaseUrl('com.example.alpha'),
          'https://a.example.test/',
        );
        expect(
          s.getCustomBaseUrl('com.example.beta'),
          'https://b.example.test:8443/api',
        );
        expect(s.getCustomBaseUrl('com.example.gamma'), isNull);
        expect(
          s.getString('custom_base_url_com.example.beta'),
          'https://b.example.test:8443/api',
          reason: 'kept under custom_base_url_<package>',
        );

        await s.setCustomBaseUrl('com.example.alpha', null);
        expect(s.getCustomBaseUrl('com.example.alpha'), isNull);
        expect(
          s.getPlayerSetting<String>(
            'custom_base_url_com.example.alpha',
            defaultValue: 'unset',
          ),
          'unset',
          reason: 'removed, not stored as an empty value',
        );
        expect(
          s.getCustomBaseUrl('com.example.beta'),
          'https://b.example.test:8443/api',
          reason: 'another package keeps its own',
        );
      });

      test('getPlayerSetting gives the default for a key that is absent', () {
        final s = storage();
        expect(s.getPlayerSetting<String>('player_preferred'), isNull);
        expect(
          s.getPlayerSetting<String>(
            'player_preferred',
            defaultValue: 'internal',
          ),
          'internal',
        );
        expect(
          s.getPlayerSetting<bool>('player_hw_dec', defaultValue: true),
          isTrue,
        );
        expect(
          s.getPlayerSetting<int>('player_max_volume', defaultValue: 200),
          200,
        );
        expect(
          s.getPlayerSetting<double>('player_sub_size', defaultValue: 22.0),
          22.0,
        );
        expect(
          s.getPlayerSetting<bool>(
            'episode_sort_ascending',
            defaultValue: true,
          ),
          isTrue,
        );
      });

      test('a bool, an int, a double and a string round-trip', () async {
        final s = storage();
        await s.setPlayerSetting('player_hw_dec', false);
        await s.setPlayerSetting('player_seek_duration', 15);
        await s.setPlayerSetting('player_sub_bg_opacity', 0.75);
        await s.setPlayerSetting('player_default_resize', 'Zoom');
        await s.setPlayerSetting('episode_sort_ascending', false);
        await s.setPlayerSetting('player_sub_color', 0xFFFFEB3B);
        expect(s.getPlayerSetting<bool>('player_hw_dec'), isFalse);
        expect(s.getPlayerSetting<int>('player_seek_duration'), 15);
        expect(s.getPlayerSetting<double>('player_sub_bg_opacity'), 0.75);
        expect(s.getPlayerSetting<String>('player_default_resize'), 'Zoom');
        expect(
          s.getPlayerSetting<bool>(
            'episode_sort_ascending',
            defaultValue: true,
          ),
          isFalse,
        );
        expect(s.getPlayerSetting<int>('player_sub_color'), 0xFFFFEB3B);
      });

      test(
        'a subtitle size reads as 26.0 whichever way it was stored',
        () async {
          final s = storage();
          await s.setPlayerSetting('player_sub_size', 26.0);
          expect(s.getPlayerSetting<Object>('player_sub_size') as num?, 26.0);
          await s.setPlayerSetting('player_sub_size', 26);
          expect(
            (s.getPlayerSetting<Object>('player_sub_size') as num?)?.toDouble(),
            26.0,
            reason: 'a double stored as an int',
          );
        },
      );

      test('setPlayerSetting(key, null) removes it', () async {
        final s = storage();
        await s.setPlayerSetting('player_preferred', 'sample-player');
        await s.setPlayerSetting('player_buffer_override_mb', 256);
        expect(s.getPlayerSetting<String>('player_preferred'), 'sample-player');
        expect(s.getPlayerSetting<int>('player_buffer_override_mb'), 256);

        await s.setPlayerSetting('player_preferred', null);
        await s.setPlayerSetting('player_buffer_override_mb', null);
        expect(s.getPlayerSetting<String>('player_preferred'), isNull);
        expect(
          s.getPlayerSetting<String>(
            'player_preferred',
            defaultValue: 'internal',
          ),
          'internal',
          reason: 'removed, so the default answers',
        );
        expect(s.getPlayerSetting<int>('player_buffer_override_mb'), isNull);
        expect(
          s.getPlayerSetting<int>(
            'player_buffer_override_mb',
            defaultValue: 64,
          ),
          64,
        );
      });

      test(
        'setString stores, setString(key, null) and remove delete',
        () async {
          final s = storage();
          expect(s.getString('probe_key'), isNull);

          await s.setString('probe_key', 'a value');
          expect(s.getString('probe_key'), 'a value');
          expect(s.getPlayerSetting<String>('probe_key'), 'a value');

          await s.setString('probe_key', null);
          expect(s.getString('probe_key'), isNull);
          expect(
            s.getPlayerSetting<String>('probe_key', defaultValue: 'default'),
            'default',
            reason: 'deleted, so the default answers',
          );

          await s.setString('probe_key', 'again');
          await s.remove('probe_key');
          expect(s.getString('probe_key'), isNull);
          await s.remove('probe_key'); // removing what is not there is fine
        },
      );

      test('the search history keeps its order and can be emptied', () async {
        final s = storage();
        expect(s.getSearchHistory(), isEmpty);
        await s.setSearchHistory(['third', 'second', 'first']);
        expect(s.getSearchHistory(), ['third', 'second', 'first']);
        await s.setSearchHistory(const []);
        expect(s.getSearchHistory(), isEmpty);
      });
    });
  });
}
