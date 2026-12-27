import 'pref_key.dart';

/// Every setting v2 kept in its Hive `settings_box`, with the name, type and
/// default v2's readers gave it, plus v3's own keys, which v2 never wrote:
/// start-up's last good device facts (`last_device_is_tv`,
/// `last_device_is_desktop_os` and `last_device_total_ram_mb`), the four
/// extension switches (`cloudstream_enabled`, `nuvio_enabled`,
/// `cloudstream_home_provider` and `nuvio_tmdb_api_key`), whose values v2
/// kept in its legacy SharedPreferences under other names and which the
/// import's `extensions` step carries over, whether Stremio's Cinemeta helps
/// other add-ons (`stremio_cinemeta_helps`), the name of the provider Home
/// shows (`active_provider_name`), whether Home last showed the synced row
/// (`home_synced_row_shown`), Explore's mode and Anime mode's title language
/// (`explore_mode` and `explore_anime_title_language`), and the importer's
/// two markers, `v2_import_interrupted_launches` and `v2_import_version`.
///
/// A key does not clamp or repair what is stored: the clamps v2 applied in its
/// getters belong to the adapters over `Preferences`, not to the keys.
abstract final class PrefKeys {
  /// The value [activeProviderId] holds when the user chose no provider.
  static const String noActiveProvider = '__NONE__';

  /// The prefix of the per-package keys that [customBaseUrl] builds.
  static const String customBaseUrlPrefix = 'custom_base_url_';

  /// v2's copy of the base URL the user set for the extension [packageName]:
  /// the import's `settings` step copies it with v2's other settings, and its
  /// `extensions` step reads it once into the plugin row's `customBaseUrl`
  /// (`ExtensionPluginRecord.customBaseUrl`), the base URL's one home (Ruling
  /// 2I-17). Nothing else reads or writes this key. The app's
  /// `StorageService` keeps its pair for tests alone: its contract tests, and
  /// the v2 fixture, which writes v2's keys through it.
  static PrefKey<String?> customBaseUrl(String packageName) =>
      PrefKey<String?>('$customBaseUrlPrefix$packageName', null);

  /// The theme mode's name (light, dark or system); unset means no choice yet.
  static const PrefKey<String?> themeMode = PrefKey('theme_mode', null);

  /// Whether the sidebar was left expanded; unset until the user chooses.
  static const PrefKey<bool?> sidebarExpanded = PrefKey(
    'sidebar_expanded',
    null,
  );

  /// Whether the last session ended in full screen; unset is not false.
  static const PrefKey<bool?> fullScreenMode = PrefKey(
    'full_screen_mode',
    null,
  );

  /// The release tag the user dismissed the update dialog on.
  static const PrefKey<String?> declinedUpdateTag = PrefKey(
    'declined_update_tag',
    null,
  );

  /// When GitHub last answered whether there is a newer version, in milliseconds
  /// since the epoch, or 0 when it never did (plan 6F, ruling R14).
  static const PrefKey<int> updateCheckedAt = PrefKey('update_checked_at', 0);

  /// The tag of the newer version that answer named, or null when there was none.
  static const PrefKey<String?> updateFoundTag = PrefKey(
    'update_found_tag',
    null,
  );

  /// The route the app opens on.
  static const PrefKey<String> defaultHomeScreen = PrefKey(
    'default_home_screen',
    '/home',
  );

  /// Where downloads are saved; unset means the default folder.
  static const PrefKey<String?> downloadDirectory = PrefKey(
    'download_directory',
    null,
  );

  /// How many downloads run at once; v2 keeps it between 1 and 10.
  static const PrefKey<int> downloadConcurrency = PrefKey(
    'download_concurrency',
    3,
  );

  /// How many chunks one download is split into; v2 keeps it between 1 and 8.
  static const PrefKey<int> downloadChunks = PrefKey('download_chunks', 1);

  /// Developer option: also load plugins from the app's assets.
  static const PrefKey<bool> devLoadAssets = PrefKey('dev_load_assets', false);

  /// Developer option: write the playback quality log to the app log.
  static const PrefKey<bool> devQoeLog = PrefKey('dev_qoe_log', false);

  /// The provider the user picked; [noActiveProvider] means they picked none.
  static const PrefKey<String?> activeProviderId = PrefKey(
    'active_provider_id',
    null,
  );

  /// The home category the user last chose.
  static const PrefKey<String?> homeCategoryFilter = PrefKey(
    'home_category_filter',
    null,
  );

  /// The UI language tag the user chose; unset follows the device.
  static const PrefKey<String?> language = PrefKey('language', null);

  /// The language tag Explore requests content in.
  static const PrefKey<String> exploreLanguage = PrefKey(
    'explore_language',
    'en-US',
  );

  /// Whether watch history is recorded.
  static const PrefKey<bool> watchHistoryEnabled = PrefKey(
    'watch_history_enabled',
    true,
  );

  /// Whether the desktop window stays above other windows.
  static const PrefKey<bool> alwaysOnTop = PrefKey('always_on_top', false);

  /// Whether extension downloads from GitHub go through the proxy.
  static const PrefKey<bool> githubProxyEnabled = PrefKey(
    'github_proxy_enabled',
    false,
  );

  /// Whether intro segments come from IntroDB.
  static const PrefKey<bool> introDbIntegrationEnabled = PrefKey(
    'introdb_integration_enabled',
    false,
  );

  /// Whether skip segments come from AnimeSkip.
  static const PrefKey<bool> animeSkipIntegrationEnabled = PrefKey(
    'animeskip_integration_enabled',
    false,
  );

  /// The user's own TMDB API key.
  static const PrefKey<String?> tmdbApiKey = PrefKey('tmdb_api_key', null);

  /// Whether the episode list runs oldest first.
  static const PrefKey<bool> episodeSortAscending = PrefKey(
    'episode_sort_ascending',
    true,
  );

  /// What swiping the player's left side does: brightness, volume or none.
  static const PrefKey<String> playerGestureLeft = PrefKey(
    'player_gesture_left',
    'brightness',
  );

  /// What swiping the player's right side does: brightness, volume or none.
  static const PrefKey<String> playerGestureRight = PrefKey(
    'player_gesture_right',
    'volume',
  );

  /// Whether double-tap gestures are on.
  static const PrefKey<bool> playerDoubleTap = PrefKey(
    'player_double_tap',
    true,
  );

  /// Whether swiping sideways seeks.
  static const PrefKey<bool> playerSwipeSeek = PrefKey(
    'player_swipe_seek',
    true,
  );

  /// How many seconds one seek jumps.
  static const PrefKey<int> playerSeekDuration = PrefKey(
    'player_seek_duration',
    10,
  );

  /// The picture fit a video opens with, such as Fit.
  static const PrefKey<String> playerDefaultResize = PrefKey(
    'player_default_resize',
    'Fit',
  );

  /// The subtitle text size.
  static const PrefKey<double> playerSubSize = PrefKey('player_sub_size', 22.0);

  /// The subtitle text colour, as an ARGB int.
  static const PrefKey<int> playerSubColor = PrefKey(
    'player_sub_color',
    0xFFFFFFFF,
  );

  /// The subtitle background colour, as an ARGB int.
  static const PrefKey<int> playerSubBg = PrefKey('player_sub_bg', 0x00000000);

  /// The subtitle background opacity, from 0 to 1.
  static const PrefKey<double> playerSubBgOpacity = PrefKey(
    'player_sub_bg_opacity',
    0.75,
  );

  /// The subtitle outline (none, thin, normal or thick). Unset means none, and thin
  /// while there is no box.
  static const PrefKey<String?> playerSubOutline = PrefKey(
    'player_sub_outline',
    null,
  );

  /// How far subtitles are lifted, as a share of the picture's height.
  static const PrefKey<double> playerSubRaise = PrefKey(
    'player_sub_raise',
    0.0,
  );

  /// Whether subtitles are bold.
  static const PrefKey<bool> playerSubBold = PrefKey('player_sub_bold', false);

  /// The subtitle font (standard, serif or monospace); unset means standard.
  static const PrefKey<String?> playerSubFont = PrefKey(
    'player_sub_font',
    null,
  );

  /// The subtitle text opacity, from 0 to 1.
  static const PrefKey<double> playerSubTextOpacity = PrefKey(
    'player_sub_text_opacity',
    1.0,
  );

  /// The subtitle text encoding; unset means detect it.
  static const PrefKey<String?> playerSubEncoding = PrefKey(
    'player_sub_encoding',
    null,
  );

  /// Whether a video starts with a subtitle showing: `auto` leaves it to the
  /// source and the player, `off` starts with none. Unset means `auto`.
  static const PrefKey<String?> playerSubtitleDefault = PrefKey(
    'player_subtitle_default',
    null,
  );

  /// The preferred audio language; unset means none.
  static const PrefKey<String?> playerAudioLanguage = PrefKey(
    'player_audio_language',
    null,
  );

  /// v2's switch for decoding video in hardware. Nothing reads it any more:
  /// everybody begins with automatic decoding ([playerDecoderMode]). It is here for
  /// the import, which knows every key of v2's.
  static const PrefKey<bool> playerHwDec = PrefKey('player_hw_dec', true);

  /// The external player to open; unset means the internal player.
  static const PrefKey<String?> playerPreferred = PrefKey(
    'player_preferred',
    null,
  );

  /// The stream quality to prefer on Wi-Fi; unset means 1080p.
  static const PrefKey<String?> playerWifiQuality = PrefKey(
    'player_wifi_quality',
    null,
  );

  /// The stream quality to prefer on mobile data; unset means 1080p.
  static const PrefKey<String?> playerMobileQuality = PrefKey(
    'player_mobile_quality',
    null,
  );

  /// How the quality preference filters streams; unset means any.
  static const PrefKey<String?> playerQualityFilterMode = PrefKey(
    'player_quality_filter_mode',
    null,
  );

  /// The player's buffer size in MB; unset means automatic.
  static const PrefKey<int?> playerBufferOverrideMb = PrefKey(
    'player_buffer_override_mb',
    null,
  );

  /// The loudest volume the player allows, in percent.
  static const PrefKey<int> playerMaxVolume = PrefKey('player_max_volume', 200);

  /// Whether the progress bar shows time remaining rather than time elapsed.
  static const PrefKey<bool> playerShowRemaining = PrefKey(
    'player_show_remaining',
    false,
  );

  /// Whether the player shows its volume control.
  static const PrefKey<bool> playerShowVolume = PrefKey(
    'player_show_volume',
    true,
  );

  /// Whether the player shows its picture-in-picture control.
  static const PrefKey<bool> playerShowPip = PrefKey('player_show_pip', true);

  /// Whether the player shows its resize control.
  static const PrefKey<bool> playerShowResize = PrefKey(
    'player_show_resize',
    true,
  );

  /// Whether the player shows its rotate control.
  static const PrefKey<bool> playerShowRotate = PrefKey(
    'player_show_rotate',
    true,
  );

  /// Whether the player shows its playback speed control.
  static const PrefKey<bool> playerShowPlaybackSpeed = PrefKey(
    'player_show_playback_speed',
    true,
  );

  /// Whether the player shows its episodes control.
  static const PrefKey<bool> playerShowEpisodes = PrefKey(
    'player_show_episodes',
    true,
  );

  /// Whether the next episode starts by itself when one ends. Off, the player
  /// still offers it.
  static const PrefKey<bool> playerAutoplayNext = PrefKey(
    'player_autoplay_next',
    true,
  );

  /// How far ahead the player may load, in seconds; unset means automatic.
  static const PrefKey<int?> playerBufferSeconds = PrefKey(
    'player_buffer_seconds',
    null,
  );

  /// How the player decodes a video, the name of a `DecoderMode`. Unset means
  /// automatic.
  static const PrefKey<String?> playerDecoderMode = PrefKey(
    'player_decoder_mode',
    null,
  );

  /// Whether sound goes to a receiver as it was recorded, the name of a
  /// `PassthroughMode`; unset means `auto`.
  static const PrefKey<String?> playerAudioPassthrough = PrefKey(
    'player_audio_passthrough',
    null,
  );

  /// How HDR is shown on an SDR screen, the name of a `ToneMapping`; unset means
  /// `auto`.
  static const PrefKey<String?> playerToneMapping = PrefKey(
    'player_tone_mapping',
    null,
  );

  /// Whether the player smooths an interlaced picture, the name of a
  /// `DeinterlaceMode`; unset means `auto`.
  static const PrefKey<String?> playerDeinterlace = PrefKey(
    'player_deinterlace',
    null,
  );

  /// Whether the player evens out loud and quiet sound.
  static const PrefKey<bool> playerNightMode = PrefKey(
    'player_night_mode',
    false,
  );

  /// Whether a video plays on while the phone shows another app.
  static const PrefKey<bool> playerBackgroundAudio = PrefKey(
    'player_background_audio',
    false,
  );

  /// The OpenSubtitles user name; unset reads as empty.
  static const PrefKey<String?> playerOsUser = PrefKey('player_os_user', null);

  /// The OpenSubtitles API key; unset reads as empty.
  static const PrefKey<String?> playerOsKey = PrefKey('player_os_key', null);

  /// The SubDL account email; unset reads as empty.
  static const PrefKey<String?> playerSubdlEmail = PrefKey(
    'player_subdl_email',
    null,
  );

  /// The SubDL API key; unset reads as empty.
  static const PrefKey<String?> playerSubdlKey = PrefKey(
    'player_subdl_key',
    null,
  );

  /// The SubSource API key; unset reads as empty.
  static const PrefKey<String?> playerSsKey = PrefKey('player_ss_key', null);

  /// The delays that people gave the sound, each for a title from one source: a
  /// JSON object of milliseconds by a hash of the two.
  static const PrefKey<String?> playerAudioDelays = PrefKey(
    'player_audio_delays',
    null,
  );

  /// How servers have behaved when films came from there, each for a week: a
  /// JSON object of what was seen by a hash of the server's name.
  static const PrefKey<String?> playerKnownServers = PrefKey(
    'player_known_servers',
    null,
  );

  /// The titles that turned out to be channels although their source calls them
  /// films: a JSON object of when each was live last, by a hash of its address.
  static const PrefKey<String?> playerKnownChannels = PrefKey(
    'player_known_channels',
    null,
  );

  /// The languages that people searched subtitles in last, by their codes with
  /// a comma between them, the last one first.
  static const PrefKey<String?> playerSubtitleSearchLanguages = PrefKey(
    'player_subtitle_search_languages',
    null,
  );

  /// Whether subtitles that come with a look of their own, as those of animation
  /// often do, are shown in the person's instead.
  static const PrefKey<bool> playerStyledSubtitlesMine = PrefKey(
    'player_styled_subtitles_mine',
    false,
  );

  /// The language that subtitles are looked for in, by its code; empty for Auto,
  /// which goes by the app's own.
  static const PrefKey<String> playerSubtitleLanguage = PrefKey(
    'player_subtitle_language',
    '',
  );

  /// Whether the film shows in small over the seek bar while a finger drags it.
  static const PrefKey<bool> playerSeekPictures = PrefKey(
    'player_seek_pictures',
    true,
  );

  /// Whether the player shows the numbers of the film that plays over it, for
  /// whoever looks for the reason why it stutters.
  static const PrefKey<bool> playerStatsOverlay = PrefKey(
    'player_stats_overlay',
    false,
  );

  /// Whether the device was a TV at the last read of its facts that answered.
  ///
  /// Start-up saves this, [lastDeviceIsDesktopOs] and [lastDeviceTotalRamMb]
  /// after each read of the device facts that answers, and stands in with them
  /// when a read does not answer within its bound or fails, so a TV is never
  /// started as a phone for want of an answer (Ruling P1). They are v3's own,
  /// as the importer's markers are: v2's `settings_box` never held them.
  static const PrefKey<bool> lastDeviceIsTv = PrefKey(
    'last_device_is_tv',
    false,
  );

  /// Whether the device ran a desktop OS at the last read of its facts that
  /// answered: see [lastDeviceIsTv].
  static const PrefKey<bool> lastDeviceIsDesktopOs = PrefKey(
    'last_device_is_desktop_os',
    false,
  );

  /// The device's total RAM in MB at the last read of its facts that answered:
  /// see [lastDeviceIsTv]. 0 means that no read has answered yet, and so that
  /// none of the three is saved.
  static const PrefKey<int> lastDeviceTotalRamMb = PrefKey(
    'last_device_total_ram_mb',
    0,
  );

  /// Whether the CloudStream extension system is on. v2 kept this in its
  /// legacy SharedPreferences as `cloudstream_enabled_v1`; the import's
  /// `extensions` step carries it over.
  static const PrefKey<bool> cloudStreamEnabled = PrefKey(
    'cloudstream_enabled',
    true,
  );

  /// Whether the Nuvio extension system is on. v2 kept this in its legacy
  /// SharedPreferences as `nuvio_enabled_v1`; the import's `extensions` step
  /// carries it over.
  static const PrefKey<bool> nuvioEnabled = PrefKey('nuvio_enabled', true);

  /// Whether Stremio's built-in Cinemeta helps the add-ons installed: details
  /// for titles they have none for, and titles for a search where none of them
  /// can be searched (6G-R7). It is no switch of its catalogs: those are the
  /// add-on row's. v2 always asked it.
  static const PrefKey<bool> stremioCinemetaHelps = PrefKey(
    'stremio_cinemeta_helps',
    true,
  );

  /// The id of the CloudStream provider whose catalogue fills the home screen;
  /// null means none is chosen. v2 kept this in its legacy SharedPreferences
  /// as `cloudstream_home_provider_v1`; the import's `extensions` step carries
  /// it over.
  static const PrefKey<String?> cloudStreamHomeProvider = PrefKey(
    'cloudstream_home_provider',
    null,
  );

  /// The TMDB API key the Nuvio extensions use; null means none is set. It is
  /// a secret and must never be logged.
  ///
  /// v2 used the same name in its legacy SharedPreferences, and the import's
  /// `extensions` step carries the value over. It is still a different key:
  /// the legacy API stores v2's value as `flutter.nuvio_tmdb_api_key`, and on
  /// iOS and macOS, where the new store shares that namespace, it writes this
  /// key without the prefix, so the two never meet.
  static const PrefKey<String?> nuvioTmdbApiKey = PrefKey(
    'nuvio_tmdb_api_key',
    null,
  );

  /// The display name of the provider [activeProviderId] names; null means
  /// none is stored. Choosing a provider for Home writes it, choosing none
  /// removes it, and Home writes it again whenever it sees the chosen provider
  /// under another name, so that it can name a provider that has left its
  /// view (plan 3D, Ruling 3D-9). It is v3's own: v2's `settings_box` never
  /// held it.
  static const PrefKey<String?> activeProviderName = PrefKey(
    'active_provider_name',
    null,
  );

  /// Whether Home last showed the synced row, "Synced from Trakt"; false, a
  /// fresh install's, until it has. Home's controller notes it as the row
  /// settles, and reads it as each view is made, so the row's slot is
  /// reserved from the first showing of the next launch while its list is
  /// fetched (plan 3H, Ruling 3H-10). It is Home's layout memory alone, never
  /// a token or the list. It is v3's own: v2's `settings_box` never held it.
  static const PrefKey<bool> homeSyncedRowShown = PrefKey(
    'home_synced_row_shown',
    false,
  );

  /// The mode Explore last showed, by its name (`ExploreMode.name`): `tmdb`,
  /// a fresh install's, or `anime`. Explore's feed reads it before its first
  /// request, so a launch asks the mode chosen last, and writes it when the
  /// person chooses the other mode (plan 3F, Ruling 3F-8; R3-40). Its reader
  /// takes a value it does not know as `tmdb` (`exploreModeOf`). It is a
  /// preference alone, never a secret. It is v3's own: v2's `settings_box`
  /// never held it, and v2's `explore_mode_type`, which v2 kept in its own
  /// SharedPreferences, is not carried.
  static const PrefKey<String> exploreMode = PrefKey<String>(
    'explore_mode',
    'tmdb',
  );

  /// The language Anime mode names its titles in, by its name
  /// (`AniListTitleLanguage.name`): `english`, a fresh install's, `romaji` or
  /// `native`, each falling back to another where AniList gives none.
  /// Explore's feed reads it with [exploreMode] before its first request, and
  /// writes it when the person chooses one (plan 3F, Ruling 3F-8). Its reader
  /// takes a value it does not know as `english` (`aniListTitleLanguageOf`).
  /// It is a preference alone, never a secret. It is v3's own: v2's
  /// `settings_box` never held it.
  static const PrefKey<String> exploreAnimeTitleLanguage = PrefKey<String>(
    'explore_anime_title_language',
    'english',
  );

  /// What the others in a watch party read as this person's name, as they gave it
  /// there last, or empty for none yet.
  static const PrefKey<String> partyName = PrefKey<String>('party_name', '');

  /// Whether the next episode of an anime is the next of its story: filler and
  /// recaps are passed (batch 2, part D).
  static const PrefKey<bool> skipFiller = PrefKey('skip_filler', false);

  /// Whether names are looked up through DNS over HTTPS. Unset is not false: it
  /// means that v2's choice has not been copied yet (plan 6B, Ruling 6B-R11).
  /// So a reset stores false here, and never removes the entry.
  ///
  /// This and the two after it have v2's names, but v2 kept them in its legacy
  /// SharedPreferences: its `settings_box` never held them.
  static const PrefKey<bool?> dohEnabled = PrefKey('doh_enabled', null);

  /// The service that is asked, by its name in `DohProvider`.
  static const PrefKey<String> dohProvider = PrefKey(
    'doh_provider',
    'cloudflare',
  );

  /// The address of a service of the person's own. It may hold an id of
  /// theirs, so it is never logged.
  static const PrefKey<String> dohCustomUrl = PrefKey('doh_custom_url', '');

  /// Whether debrid is set up, the kind of account, and when that was checked,
  /// as `DebridMark` writes it; null, a fresh install's and a v2 user's at
  /// first, means that nobody knows yet (plan 6G, R14). It holds no code, no
  /// name and no service: those are in the secure store, which is asked only
  /// when this doesn't say that there is no setup. It is v3's own.
  static const PrefKey<String?> debridMark = PrefKey('debrid_mark', null);

  /// Whether a phone may steer this TV or computer (plan "4 Phone as remote").
  /// Off, a fresh install's, nothing listens and nothing is announced. It is
  /// v3's own.
  static const PrefKey<bool> phoneRemote = PrefKey('phone_remote', false);

  /// Whether friends on Discord see what this person watches on this computer.
  /// It is v3's own.
  static const PrefKey<bool> discordStatus = PrefKey('discord_status', false);

  /// How many launches in a row began the v2 import and did not finish it; 0
  /// means the last one did, or none began.
  ///
  /// The app adds one just before the first run of a launch and sets it to 0
  /// when the import completes or is skipped, so a launch that is killed
  /// mid-import leaves it up. At 2 or more the app offers to retry or to go on
  /// without the rest before it runs the import again (1G Ruling 3): only a
  /// crash while a box is read is stopped by the importer's own counter, and
  /// the low-memory killer in the write phase would otherwise loop the
  /// migration screen for ever.
  ///
  /// Like [v2ImportVersion] it is the importer's own marker, a v3 preference
  /// that v2's `settings_box` never held: `V2SettingsKeys.homeOf` drops it, so
  /// a box that held one could not fake the count.
  static const PrefKey<int> v2ImportInterruptedLaunches = PrefKey(
    'v2_import_interrupted_launches',
    0,
  );

  /// How far the v2 importer got; 0 means it has not run.
  static const PrefKey<int> v2ImportVersion = PrefKey('v2_import_version', 0);

  /// The steps of the v2 importer whose settings have been written, by name. It
  /// is written after them, into the same store: what isn't there any more then
  /// was taken back by the person, and stays away (plan 7A, R1).
  static const PrefKey<List<String>> v2SettingsBrought = PrefKey(
    'v2_import_settings_brought',
    [],
  );

  /// Whether the person knows what the v2 importer couldn't bring over, or there
  /// was nothing to tell them (plan 7A, R8). The app tells it once.
  static const PrefKey<bool> v2ImportTold = PrefKey('v2_import_told', false);

  /// Whether this install has started before. In its very first launch the word
  /// about a newer version waits until something is stored (plan 7B, Task 1).
  static const PrefKey<bool> hasLaunched = PrefKey('has_launched', false);

  /// The id of the profile that was open last (batch 1, part 0). It is there only
  /// where a start has something to do about profiles: with several of them, or a
  /// PIN on the only one. So a start of an app with one asks nobody anything.
  static const PrefKey<String?> openProfile = PrefKey('open_profile', null);

  /// The ids of the profiles whose things are being deleted: one stays here until
  /// nothing of it is left, so that the next start goes on where this one was cut
  /// off or something couldn't go (`ProfileStore.eraseLeft`).
  static const PrefKey<List<String>> profilesToErase = PrefKey(
    'profiles_to_erase',
    [],
  );

  /// How far this device is in the space that it syncs in (`SyncMemory`), or
  /// null while it syncs with none. The space's secret is in the secure store.
  static const PrefKey<String?> syncState = PrefKey('sync_state', null);

  /// The server that the sync and the watch parties go over, where somebody has
  /// entered one of their own (`docs/own-server.md`), or null for SkyStream's.
  static const PrefKey<String?> syncServer = PrefKey('sync_server', null);

  /// The extensions that a sync or a backup has named and that aren't here yet,
  /// each as `system:id`, after what stands for its repository.
  static const PrefKey<List<String>> extensionsWanted = PrefKey(
    'extensions_wanted',
    [],
  );

  /// Whether Home shows the row "For you" (batch 2, part E).
  static const PrefKey<bool> forYou = PrefKey('for_you', true);

  /// What the person said "Not interested" to there, as `ForYouTitle.key`s, the
  /// newest first, at most 200 (batch 2, part E).
  static const PrefKey<List<String>> forYouNot = PrefKey('for_you_not', []);

  /// Every static key above, in the order of the plan's table. [customBaseUrl]
  /// builds its keys at run time and is not in the list. [v2ImportVersion] is
  /// the last.
  static const List<PrefKey<Object?>> all = [
    themeMode,
    sidebarExpanded,
    fullScreenMode,
    declinedUpdateTag,
    updateCheckedAt,
    updateFoundTag,
    defaultHomeScreen,
    downloadDirectory,
    downloadConcurrency,
    downloadChunks,
    devLoadAssets,
    devQoeLog,
    activeProviderId,
    homeCategoryFilter,
    language,
    exploreLanguage,
    watchHistoryEnabled,
    alwaysOnTop,
    githubProxyEnabled,
    introDbIntegrationEnabled,
    animeSkipIntegrationEnabled,
    tmdbApiKey,
    episodeSortAscending,
    playerGestureLeft,
    playerGestureRight,
    playerDoubleTap,
    playerSwipeSeek,
    playerSeekDuration,
    playerDefaultResize,
    playerSubSize,
    playerSubColor,
    playerSubBg,
    playerSubBgOpacity,
    playerSubOutline,
    playerSubRaise,
    playerSubBold,
    playerSubFont,
    playerSubTextOpacity,
    playerSubEncoding,
    playerSubtitleDefault,
    playerAudioLanguage,
    playerHwDec,
    playerPreferred,
    playerWifiQuality,
    playerMobileQuality,
    playerQualityFilterMode,
    playerBufferOverrideMb,
    playerMaxVolume,
    playerShowRemaining,
    playerShowVolume,
    playerShowPip,
    playerShowResize,
    playerShowRotate,
    playerShowPlaybackSpeed,
    playerShowEpisodes,
    playerAutoplayNext,
    playerBufferSeconds,
    playerDecoderMode,
    playerAudioPassthrough,
    playerToneMapping,
    playerDeinterlace,
    playerNightMode,
    playerBackgroundAudio,
    playerOsUser,
    playerOsKey,
    playerSubdlEmail,
    playerSubdlKey,
    playerSsKey,
    playerAudioDelays,
    playerKnownServers,
    playerKnownChannels,
    playerSubtitleSearchLanguages,
    playerStyledSubtitlesMine,
    playerSubtitleLanguage,
    playerSeekPictures,
    playerStatsOverlay,
    lastDeviceIsTv,
    lastDeviceIsDesktopOs,
    lastDeviceTotalRamMb,
    cloudStreamEnabled,
    nuvioEnabled,
    stremioCinemetaHelps,
    cloudStreamHomeProvider,
    nuvioTmdbApiKey,
    activeProviderName,
    homeSyncedRowShown,
    exploreMode,
    exploreAnimeTitleLanguage,
    partyName,
    skipFiller,
    dohEnabled,
    dohProvider,
    dohCustomUrl,
    debridMark,
    phoneRemote,
    discordStatus,
    v2SettingsBrought,
    v2ImportTold,
    hasLaunched,
    openProfile,
    profilesToErase,
    syncState,
    syncServer,
    extensionsWanted,
    forYou,
    forYouNot,
    v2ImportInterruptedLaunches,
    v2ImportVersion,
  ];
}
