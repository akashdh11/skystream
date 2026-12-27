import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:sky_data/sky_data.dart';

/// One row of the plan's `PrefKeys` table, restated with the table's own type
/// argument: a key declared with another name, type or default fails here.
///
/// [sample] is a value of the key's type that differs from [defaultValue].
class _Row<T> {
  const _Row(this.key, this.name, this.defaultValue, this.sample);

  final PrefKey<T> key;
  final String name;
  final T defaultValue;
  final T sample;

  /// The key is declared as the table says, down to its type argument.
  void expectDeclared() {
    expect(key.name, name);
    expect(key.defaultValue, defaultValue);
    expect(key.runtimeType, PrefKey<T>);
  }

  /// Nothing stored reads as the default. A set value reads back as its own
  /// type, survives a reopen, and removing it reads the default again.
  Future<void> expectRoundTrip() async {
    expect(sample, isNot(defaultValue), reason: 'a sample must differ');
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    final prefs = await Preferences.open();
    expect(prefs.peek<T>(key), defaultValue);
    expect(prefs.containsRaw(name), isFalse);

    await prefs.set<T>(key, sample);
    expect(prefs.peek<T>(key), sample);
    expect(prefs.containsRaw(name), isTrue);
    expect(prefs.peekRaw(name), sample);
    expect(prefs.peekRaw(name).runtimeType, sample.runtimeType);

    final reopened = await Preferences.open();
    expect(reopened.peek<T>(key), sample);
    expect(reopened.peekRaw(name).runtimeType, sample.runtimeType);

    await prefs.setRaw(name, null);
    expect(prefs.peek<T>(key), defaultValue);
    expect(prefs.containsRaw(name), isFalse);
    expect((await Preferences.open()).containsRaw(name), isFalse);
  }
}

/// The plan's `PrefKeys` table, in its order, with the importer's own markers
/// last, `v2_import_version` the very last.
const _rows = <_Row<Object?>>[
  _Row<String?>(PrefKeys.themeMode, 'theme_mode', null, 'dark'),
  _Row<bool?>(PrefKeys.sidebarExpanded, 'sidebar_expanded', null, true),
  _Row<bool?>(PrefKeys.fullScreenMode, 'full_screen_mode', null, true),
  _Row<String?>(
    PrefKeys.declinedUpdateTag,
    'declined_update_tag',
    null,
    'v2.9.0',
  ),
  // v3's own (plan 6F, ruling R14): the last answered update check.
  _Row<int>(PrefKeys.updateCheckedAt, 'update_checked_at', 0, 1766400000000),
  _Row<String?>(PrefKeys.updateFoundTag, 'update_found_tag', null, 'v3.1.0'),
  _Row<String>(
    PrefKeys.defaultHomeScreen,
    'default_home_screen',
    '/home',
    '/library',
  ),
  _Row<String?>(
    PrefKeys.downloadDirectory,
    'download_directory',
    null,
    '/media/dl',
  ),
  _Row<int>(PrefKeys.downloadConcurrency, 'download_concurrency', 3, 5),
  _Row<int>(PrefKeys.downloadChunks, 'download_chunks', 1, 4),
  _Row<bool>(PrefKeys.devLoadAssets, 'dev_load_assets', false, true),
  _Row<bool>(PrefKeys.devQoeLog, 'dev_qoe_log', false, true),
  _Row<String?>(PrefKeys.activeProviderId, 'active_provider_id', null, 'p1'),
  _Row<String?>(
    PrefKeys.homeCategoryFilter,
    'home_category_filter',
    null,
    'movie',
  ),
  _Row<String?>(PrefKeys.language, 'language', null, 'hi'),
  _Row<String>(PrefKeys.exploreLanguage, 'explore_language', 'en-US', 'hi-IN'),
  _Row<bool>(
    PrefKeys.watchHistoryEnabled,
    'watch_history_enabled',
    true,
    false,
  ),
  _Row<bool>(PrefKeys.alwaysOnTop, 'always_on_top', false, true),
  _Row<bool>(PrefKeys.githubProxyEnabled, 'github_proxy_enabled', false, true),
  _Row<bool>(
    PrefKeys.introDbIntegrationEnabled,
    'introdb_integration_enabled',
    false,
    true,
  ),
  _Row<bool>(
    PrefKeys.animeSkipIntegrationEnabled,
    'animeskip_integration_enabled',
    false,
    true,
  ),
  _Row<String?>(PrefKeys.tmdbApiKey, 'tmdb_api_key', null, 'k-123'),
  _Row<bool>(
    PrefKeys.episodeSortAscending,
    'episode_sort_ascending',
    true,
    false,
  ),
  _Row<String>(
    PrefKeys.playerGestureLeft,
    'player_gesture_left',
    'brightness',
    'volume',
  ),
  _Row<String>(
    PrefKeys.playerGestureRight,
    'player_gesture_right',
    'volume',
    'none',
  ),
  _Row<bool>(PrefKeys.playerDoubleTap, 'player_double_tap', true, false),
  _Row<bool>(PrefKeys.playerSwipeSeek, 'player_swipe_seek', true, false),
  _Row<int>(PrefKeys.playerSeekDuration, 'player_seek_duration', 10, 15),
  _Row<String>(
    PrefKeys.playerDefaultResize,
    'player_default_resize',
    'Fit',
    'Fill',
  ),
  _Row<double>(PrefKeys.playerSubSize, 'player_sub_size', 22.0, 24.0),
  _Row<int>(
    PrefKeys.playerSubColor,
    'player_sub_color',
    0xFFFFFFFF,
    0xFF112233,
  ),
  _Row<int>(PrefKeys.playerSubBg, 'player_sub_bg', 0x00000000, 0x80000000),
  _Row<double>(
    PrefKeys.playerSubBgOpacity,
    'player_sub_bg_opacity',
    0.75,
    0.25,
  ),
  _Row<String?>(PrefKeys.playerSubOutline, 'player_sub_outline', null, 'thick'),
  _Row<double>(PrefKeys.playerSubRaise, 'player_sub_raise', 0.0, 2.0),
  _Row<bool>(PrefKeys.playerSubBold, 'player_sub_bold', false, true),
  _Row<String?>(PrefKeys.playerSubFont, 'player_sub_font', null, 'serif'),
  _Row<double>(
    PrefKeys.playerSubTextOpacity,
    'player_sub_text_opacity',
    1.0,
    0.75,
  ),
  _Row<String?>(
    PrefKeys.playerSubEncoding,
    'player_sub_encoding',
    null,
    'UTF-8',
  ),
  _Row<String?>(
    PrefKeys.playerSubtitleDefault,
    'player_subtitle_default',
    null,
    'off',
  ),
  _Row<String?>(
    PrefKeys.playerAudioLanguage,
    'player_audio_language',
    null,
    'ja',
  ),
  _Row<bool>(PrefKeys.playerHwDec, 'player_hw_dec', true, false),
  _Row<String?>(PrefKeys.playerPreferred, 'player_preferred', null, 'external'),
  _Row<String?>(
    PrefKeys.playerWifiQuality,
    'player_wifi_quality',
    null,
    'q720',
  ),
  _Row<String?>(
    PrefKeys.playerMobileQuality,
    'player_mobile_quality',
    null,
    'q480',
  ),
  _Row<String?>(
    PrefKeys.playerQualityFilterMode,
    'player_quality_filter_mode',
    null,
    'exact',
  ),
  _Row<int?>(
    PrefKeys.playerBufferOverrideMb,
    'player_buffer_override_mb',
    null,
    512,
  ),
  _Row<int>(PrefKeys.playerMaxVolume, 'player_max_volume', 200, 150),
  _Row<bool>(
    PrefKeys.playerShowRemaining,
    'player_show_remaining',
    false,
    true,
  ),
  _Row<bool>(PrefKeys.playerShowVolume, 'player_show_volume', true, false),
  _Row<bool>(PrefKeys.playerShowPip, 'player_show_pip', true, false),
  _Row<bool>(PrefKeys.playerShowResize, 'player_show_resize', true, false),
  _Row<bool>(PrefKeys.playerShowRotate, 'player_show_rotate', true, false),
  _Row<bool>(
    PrefKeys.playerShowPlaybackSpeed,
    'player_show_playback_speed',
    true,
    false,
  ),
  _Row<bool>(PrefKeys.playerShowEpisodes, 'player_show_episodes', true, false),
  // v3's own (plan NP-08): whether the next episode starts by itself.
  _Row<bool>(PrefKeys.playerAutoplayNext, 'player_autoplay_next', true, false),
  // v3's own (plan NP-07): what the new engines read.
  _Row<int?>(PrefKeys.playerBufferSeconds, 'player_buffer_seconds', null, 300),
  _Row<String?>(
    PrefKeys.playerDecoderMode,
    'player_decoder_mode',
    null,
    'swPlusHw',
  ),
  _Row<String?>(
    PrefKeys.playerAudioPassthrough,
    'player_audio_passthrough',
    null,
    'off',
  ),
  _Row<String?>(
    PrefKeys.playerToneMapping,
    'player_tone_mapping',
    null,
    'hable',
  ),
  _Row<String?>(PrefKeys.playerDeinterlace, 'player_deinterlace', null, 'on'),
  _Row<bool>(PrefKeys.playerNightMode, 'player_night_mode', false, true),
  _Row<bool>(
    PrefKeys.playerBackgroundAudio,
    'player_background_audio',
    false,
    true,
  ),
  _Row<String?>(PrefKeys.playerOsUser, 'player_os_user', null, 'ann'),
  _Row<String?>(PrefKeys.playerOsKey, 'player_os_key', null, 'os-key'),
  _Row<String?>(PrefKeys.playerSubdlEmail, 'player_subdl_email', null, 'a@b.c'),
  _Row<String?>(PrefKeys.playerSubdlKey, 'player_subdl_key', null, 'dl-key'),
  _Row<String?>(PrefKeys.playerSsKey, 'player_ss_key', null, 'ss-key'),
  _Row<String?>(
    PrefKeys.playerAudioDelays,
    'player_audio_delays',
    null,
    '{"0123456789abcdef":-300}',
  ),
  _Row<String?>(
    PrefKeys.playerKnownServers,
    'player_known_servers',
    null,
    '{"0123456789abcdef":{"seen":1766800000000,"one":true}}',
  ),
  _Row<String?>(
    PrefKeys.playerKnownChannels,
    'player_known_channels',
    null,
    '{"0123456789abcdef":1766800000000}',
  ),
  _Row<String?>(
    PrefKeys.playerSubtitleSearchLanguages,
    'player_subtitle_search_languages',
    null,
    'ta,hi',
  ),
  _Row<bool>(
    PrefKeys.playerStyledSubtitlesMine,
    'player_styled_subtitles_mine',
    false,
    true,
  ),
  _Row<String>(
    PrefKeys.playerSubtitleLanguage,
    'player_subtitle_language',
    '',
    'kn',
  ),
  _Row<bool>(PrefKeys.playerSeekPictures, 'player_seek_pictures', true, false),
  _Row<bool>(PrefKeys.playerStatsOverlay, 'player_stats_overlay', false, true),
  _Row<bool>(PrefKeys.lastDeviceIsTv, 'last_device_is_tv', false, true),
  _Row<bool>(
    PrefKeys.lastDeviceIsDesktopOs,
    'last_device_is_desktop_os',
    false,
    true,
  ),
  _Row<int>(PrefKeys.lastDeviceTotalRamMb, 'last_device_total_ram_mb', 0, 1024),
  _Row<bool>(PrefKeys.cloudStreamEnabled, 'cloudstream_enabled', true, false),
  _Row<bool>(PrefKeys.nuvioEnabled, 'nuvio_enabled', true, false),
  _Row<bool>(
    PrefKeys.stremioCinemetaHelps,
    'stremio_cinemeta_helps',
    true,
    false,
  ),
  _Row<String?>(
    PrefKeys.cloudStreamHomeProvider,
    'cloudstream_home_provider',
    null,
    'provider-id',
  ),
  _Row<String?>(
    PrefKeys.nuvioTmdbApiKey,
    'nuvio_tmdb_api_key',
    null,
    'sample-key',
  ),
  _Row<String?>(
    PrefKeys.activeProviderName,
    'active_provider_name',
    null,
    'Alpha',
  ),
  // v3's own (plan 3H, Ruling 3H-10): whether Home last showed the synced
  // row, so its slot is reserved from the next launch's first showing.
  _Row<bool>(PrefKeys.homeSyncedRowShown, 'home_synced_row_shown', false, true),
  // v3's own (plan 3F, Ruling 3F-8): Explore's mode and Anime mode's title
  // language, each stored by its name and kept across launches.
  _Row<String>(PrefKeys.exploreMode, 'explore_mode', 'tmdb', 'anime'),
  _Row<String>(
    PrefKeys.exploreAnimeTitleLanguage,
    'explore_anime_title_language',
    'english',
    'romaji',
  ),
  // v3's own: what the others in a watch party read as this person's name.
  _Row<String>(PrefKeys.partyName, 'party_name', '', 'Mira'),
  _Row<bool>(PrefKeys.skipFiller, 'skip_filler', false, true),
  // v2 kept these three in its legacy SharedPreferences (plan 6B, Ruling
  // 6B-R11).
  _Row<bool?>(PrefKeys.dohEnabled, 'doh_enabled', null, false),
  _Row<String>(PrefKeys.dohProvider, 'doh_provider', 'cloudflare', 'quad9'),
  _Row<String>(
    PrefKeys.dohCustomUrl,
    'doh_custom_url',
    '',
    'https://doh.example/q',
  ),
  // v3's own (plan 6G, R14): whether debrid is set up, and never its code.
  _Row<String?>(PrefKeys.debridMark, 'debrid_mark', null, 'on:free:1'),
  // v3's own: whether a phone may steer this TV or computer.
  _Row<bool>(PrefKeys.phoneRemote, 'phone_remote', false, true),
  // v3's own (batch 2): whether friends on Discord see what is watched.
  _Row<bool>(PrefKeys.discordStatus, 'discord_status', false, true),
  // v3's own (plan 7A, R1): the steps whose settings of v2 have been brought.
  _Row<List<String>>(
    PrefKeys.v2SettingsBrought,
    'v2_import_settings_brought',
    [],
    ['settings'],
  ),
  // v3's own (plan 7A, R8): whether what stayed behind in v2 was told.
  _Row<bool>(PrefKeys.v2ImportTold, 'v2_import_told', false, true),
  // v3's own (plan 7B, Task 1): whether the install has started before.
  _Row<bool>(PrefKeys.hasLaunched, 'has_launched', false, true),
  // v3's own (batch 1, part 0): who was here last, where there are profiles.
  _Row<String?>(PrefKeys.openProfile, 'open_profile', null, 'first'),
  // And those of which something is still to be deleted.
  _Row<List<String>>(PrefKeys.profilesToErase, 'profiles_to_erase', [], [
    '0123456789abcdef0123456789abcdef',
  ]),
  // v3's own (batch 1): how far the sync is, and what it wants installed.
  _Row<String?>(PrefKeys.syncState, 'sync_state', null, '{"n":1}'),
  // v3's own (plan 7E): the server that somebody runs themselves.
  _Row<String?>(
    PrefKeys.syncServer,
    'sync_server',
    null,
    'https://server.example',
  ),
  _Row<List<String>>(PrefKeys.extensionsWanted, 'extensions_wanted', [], [
    'nuvio:made.up',
  ]),
  // v3's own: Home's row "For you", and what is never suggested there.
  _Row<bool>(PrefKeys.forYou, 'for_you', true, false),
  _Row<List<String>>(PrefKeys.forYouNot, 'for_you_not', [], ['movie/603']),
  _Row<int>(
    PrefKeys.v2ImportInterruptedLaunches,
    'v2_import_interrupted_launches',
    0,
    2,
  ),
  _Row<int>(PrefKeys.v2ImportVersion, 'v2_import_version', 0, 1),
];

void main() {
  test('every v2 setting keeps its name and default', () {
    final table = <String, Object?>{
      for (final row in _rows) row.name: row.defaultValue,
    };
    expect({for (final k in PrefKeys.all) k.name: k.defaultValue}, table);
  });

  test('all holds the 108 static keys once each, in the table order', () {
    expect(PrefKeys.all, hasLength(108));
    expect(PrefKeys.all, orderedEquals([for (final row in _rows) row.key]));
    expect(PrefKeys.all.last, same(PrefKeys.v2ImportVersion));
    expect(PrefKeys.all.map((key) => key.name).toSet(), hasLength(108));
  });

  test('every static key declared in PrefKeys is listed in all', () {
    // Dart cannot list a class's static members, so the source is read: a key
    // declared there and left out of `all` would be missing from the table.
    final source =
        [
          File('lib/src/prefs/pref_keys.dart'),
          File('packages/sky_data/lib/src/prefs/pref_keys.dart'),
        ].firstWhere(
          (file) => file.existsSync(),
          orElse: () =>
              fail('run from packages/sky_data or the repository root'),
        );
    final declared = RegExp(
      r'^\s*static const PrefKey<',
      multiLine: true,
    ).allMatches(source.readAsStringSync()).length;
    expect(declared, PrefKeys.all.length);
  });

  group('each key', () {
    for (final row in _rows) {
      test('${row.name} is declared as the table says', row.expectDeclared);
      test('${row.name} stores and reads back', row.expectRoundTrip);
    }
  });

  group('customBaseUrl', () {
    test('names the key after the package', () {
      final key = PrefKeys.customBaseUrl('com.a');
      expect(key.name, 'custom_base_url_com.a');
      expect(key.defaultValue, isNull);
      expect(key.runtimeType, PrefKey<String?>);
      expect(PrefKeys.customBaseUrlPrefix, 'custom_base_url_');
      expect(
        PrefKeys.customBaseUrl('com.b').name,
        isNot(PrefKeys.customBaseUrl('com.a').name),
      );
    });

    test('no static key can collide with a name it builds', () {
      for (final key in PrefKeys.all) {
        expect(key.name, isNot(startsWith(PrefKeys.customBaseUrlPrefix)));
      }
    });
  });

  test(
    'the no-provider sentinel is the one v2 wrote, stored as it is',
    () async {
      expect(PrefKeys.noActiveProvider, '__NONE__');
      SharedPreferencesAsyncPlatform.instance =
          InMemorySharedPreferencesAsync.empty();
      final prefs = await Preferences.open();
      await prefs.set(PrefKeys.activeProviderId, PrefKeys.noActiveProvider);
      expect(prefs.peek(PrefKeys.activeProviderId), '__NONE__');
      expect(
        (await Preferences.open()).peek(PrefKeys.activeProviderId),
        '__NONE__',
      );
    },
  );
}
