import '../prefs/pref_keys.dart';
import '../secure/secure_store.dart';

/// Where a key of v2's `settings_box` goes in v3.
enum V2KeyHome {
  /// A preference under the same name: every setting of `PrefKeys`, the
  /// per-package `custom_base_url_<package>` keys, and any key v3 has no name
  /// for, which is copied as it is.
  preference,

  /// The `SearchHistory` table: `search_history`.
  searchHistory,

  /// The `EpisodeWatchOverrides` table: `episode_watch_overrides_v1`.
  episodeWatchOverrides,

  /// The `TrackerSync` table: `tracking_sync_outbox_v1`.
  trackerOutbox,

  /// The secure store: the 14 of [SecureKeys.v2]. v2 kept these in the secure store;
  /// a plaintext copy in `settings_box` is a legacy value or a fallback for a
  /// secure store that failed.
  secure,

  /// Not carried over: the dead keys, what was chosen for v2's own player, and
  /// the importer's own markers.
  dropped,
}

/// Which of v2's `settings_box` keys are preferences, which have a table or the
/// secure store for a home, and which are dropped.
abstract final class V2SettingsKeys {
  static const String _searchHistory = 'search_history';
  static const String _episodeWatchOverrides = 'episode_watch_overrides_v1';
  static const String _trackerOutbox = 'tracking_sync_outbox_v1';

  /// The importer's own markers, which are never v2's.
  static final Set<String> _importerMarkers = {
    PrefKeys.v2ImportInterruptedLaunches.name,
    PrefKeys.v2SettingsBrought.name,
    PrefKeys.v2ImportVersion.name,
  };

  /// The keys that v2's box may hold and nothing here reads. They are reported
  /// and not carried.
  ///
  /// - The read-ahead setting, the five HDR and tone-mapping settings, and the
  ///   network buffer size that `player_buffer_override_mb` replaced. v2 itself
  ///   read none of them any more (`player_settings_provider.dart:166-192,535`).
  /// - `dev_use_loader`, a developer's switch of v2.9.1 for a part of its player
  ///   that this app doesn't have.
  /// - `title_position`, a title below its poster or inside it: here all of them
  ///   stand below.
  static const Set<String> dead = {
    'player_readahead',
    'player_hdr_mode',
    'player_hdr_compute_peak',
    'player_hdr_target_peak',
    'player_tone_map',
    'player_inverse_tone_map',
    'player_network_buffer_mb',
    'dev_use_loader',
    'title_position',
  };

  /// What a person chose for v2's player and v3's doesn't take over, though v2
  /// did read it: "hardware decoding" switched off. That was a way round faults
  /// of the player v2 had. In v3 everybody begins with Auto, on every system,
  /// and what is chosen there counts from then on. It is reported and not
  /// carried; `settings_box` keeps it.
  static const Set<String> oldPlayerOnly = {'player_hw_dec'};

  /// The names in [settings], v2's own, whose value is v2's default and was stored
  /// without anybody having chosen it: they take v3's default, which is another one.
  ///
  /// - `player_sub_bg_opacity`, how opaque the box behind subtitles is. v2's Settings
  ///   stored it, and the box's colour, with every new size and colour of the
  ///   letters. That colour is 0 until somebody picks one, so with another one the
  ///   opacity stays, and also without one: the player's own page stored the opacity
  ///   alone.
  /// - `player_sub_outline`, which v2 stored as it was chosen, and at a reset of the
  ///   subtitles' look. That alone stored all of [_subtitleLook].
  static Set<String> notChosen(Map<String, Object> settings) => {
    if (settings['player_sub_bg_opacity'] == 0.5 &&
        settings['player_sub_bg'] == 0)
      'player_sub_bg_opacity',
    if (settings['player_sub_outline'] == 'thin' &&
        _subtitleLook.every(settings.containsKey))
      'player_sub_outline',
  };

  static const _subtitleLook = [
    'player_sub_size',
    'player_sub_color',
    'player_sub_bg',
    'player_sub_bg_opacity',
    'player_sub_raise',
    'player_sub_bold',
    'player_sub_font',
    'player_sub_text_opacity',
    'player_sub_encoding',
  ];

  /// The home of [key].
  ///
  /// Everything that is not named below is a [V2KeyHome.preference], so a key
  /// that only a later v2 release wrote is kept, not lost.
  ///
  /// `v2_import_version` and `v2_import_interrupted_launches` are dropped:
  /// they are the importer's own markers (v3 preferences), `settings_box` never
  /// held them, and a copy of the first from the box would make an import that
  /// has not run look finished, and one of the second would put 1G's migration
  /// screen up before an import that has not begun.
  static V2KeyHome homeOf(String key) {
    if (dead.contains(key) ||
        oldPlayerOnly.contains(key) ||
        _importerMarkers.contains(key)) {
      return V2KeyHome.dropped;
    }
    if (SecureKeys.v2.contains(key)) return V2KeyHome.secure;
    return switch (key) {
      _searchHistory => V2KeyHome.searchHistory,
      _episodeWatchOverrides => V2KeyHome.episodeWatchOverrides,
      _trackerOutbox => V2KeyHome.trackerOutbox,
      _ => V2KeyHome.preference,
    };
  }
}
