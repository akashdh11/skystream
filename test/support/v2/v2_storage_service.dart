/// Version 2's storage: its five Hive boxes, opened, read and written by the
/// code of v2.9.0.
///
/// The app has none of it any more. It stays here as the measure: fixtures are
/// written through it, and what the app reads from an imported install is held
/// against what this reads from v2's own files
/// (`test/data/v2_import_parity_test.dart`, `test/core/storage/`). So nothing
/// that opens, reads or writes a box is ever edited here.
///
/// Three things are younger than v2.9.0: the places ([V2StorageService.getPlace],
/// [V2StorageService.getEpisodePlace]) read the same rows as the positions do,
/// the episode marks came over from v2's `EpisodeWatchRepository` as they were,
/// and v2 kept neither tracks ([V2StorageService.tracksOf]) nor a finished title
/// ([V2StorageService.isEnded]). v2's resets and its image
/// cache stayed behind: nothing is held against them.
library;

import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:path_provider/path_provider.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_data/sky_data.dart' show ChosenTracks;
import 'package:skystream/core/storage/storage_service.dart';

/// See the library's comment.
class V2StorageService implements StorageService {
  late Box<dynamic> _libraryBox;
  late Box<dynamic> _settingsBox;
  late Box<dynamic> _extensionsBox;
  late Box<dynamic> _historyBox;

  static const String kLibraryBox = 'library_box';
  static const String kSettingsBox = 'settings_box';
  static const String kExtensionsBox = 'extension_data_box';
  static const String kDownloadMetadataBox = 'download_metadata_box';

  /// Where [Hive.init] was pointed. Kept because `HiveInterface` does not
  /// expose it and [_quarantineBox] needs the on-disk location.
  String? _hiveDir;

  Future<void> init() async {
    final supportDir = await getApplicationSupportDirectory();
    _hiveDir = supportDir.path;
    Hive.init(supportDir.path);

    _libraryBox = await _safeOpenBox(kLibraryBox);
    _settingsBox = await _safeOpenBox(kSettingsBox);
    _extensionsBox = await _safeOpenBox(kExtensionsBox);
    await _safeOpenBox(
      kDownloadMetadataBox,
    ); // Opened here; later reads go through Hive.box().
    await initHistory();
  }

  /// Opens a box, and if it will not open, preserves whatever is on disk
  /// rather than destroying it.
  ///
  /// A failure that is not corruption is rethrown: a full disk, a permission
  /// error or a second desktop instance holding the lock must not take the
  /// same path as real corruption and cost the user a library. Genuine
  /// corruption moves the file aside instead of unlinking it, so the data can
  /// still be recovered by hand or by a later migration, and a fresh empty box
  /// is returned so the app still starts.
  Future<Box<dynamic>> _safeOpenBox(String boxName) async {
    try {
      return await Hive.openBox<dynamic>(boxName);
    } on HiveError catch (error, stackTrace) {
      // Hive raises HiveError for a corrupt or unreadable box. Anything else
      // (FileSystemException and friends) is environmental and must not cost
      // the user their data.
      debugPrint("Hive box '$boxName' is corrupt: $error");
      assert(() {
        debugPrintStack(stackTrace: stackTrace, label: 'corrupt box $boxName');
        return true;
      }());
      await _quarantineBox(boxName);
      return Hive.openBox<dynamic>(boxName);
    }
  }

  /// Renames a corrupt box's files out of the way instead of deleting them.
  ///
  /// Hive keeps `<name>.hive` and `<name>.lock` in the init directory. Moving
  /// them to `<name>.hive.corrupt-<millis>` keeps the bytes on disk: a box that
  /// merely lost its tail to an unclean shutdown is often largely readable.
  /// Best effort - if the rename fails the open below fails too and the error
  /// reaches the caller.
  Future<void> _quarantineBox(String boxName) async {
    final dir = _hiveDir;
    if (dir == null) return;
    final stamp = DateTime.now().millisecondsSinceEpoch;
    for (final suffix in const ['.hive', '.lock']) {
      final file = File('$dir${Platform.pathSeparator}$boxName$suffix');
      try {
        if (file.existsSync()) {
          await file.rename('${file.path}.corrupt-$stamp');
        }
      } catch (error) {
        debugPrint("Could not quarantine '${file.path}': $error");
      }
    }
  }

  /// Hashes a url that would exceed Hive's 255-character key limit to a
  /// stable md5.
  String _getKey(String url) {
    if (url.length <= 250) return url;
    return md5.convert(utf8.encode(url)).toString();
  }

  // --- Library (Favorites) ---

  // Stored as a map, keyed by the url, which is assumed to be unique.
  Future<void> addToLibrary(MultimediaItem item) async {
    await _libraryBox.put(_getKey(item.url), {
      'title': item.title,
      'url': item.url,
      'posterUrl': item.posterUrl,
      'bannerUrl': item.bannerUrl,
      'description': item.description,
      'type': item.contentType.name,
      'provider': item.provider,
    });
  }

  Future<void> removeFromLibrary(String url) async {
    await _libraryBox.delete(_getKey(url));
  }

  bool isInLibrary(String url) {
    return _libraryBox.containsKey(_getKey(url));
  }

  List<MultimediaItem> getLibraryItems() {
    final items = <MultimediaItem>[];
    for (var i = 0; i < _libraryBox.length; i++) {
      final key = _libraryBox.keyAt(i);
      final map = Map<String, dynamic>.from(_libraryBox.get(key) as Map);
      items.add(
        MultimediaItem(
          title: (map['title'] as String?) ?? '',
          url: (map['url'] as String?) ?? '',
          posterUrl: (map['posterUrl'] as String?) ?? '',
          bannerUrl: map['bannerUrl'] as String?,
          description: map['description'] as String?,
          contentType: MultimediaItem.parseContentType(
            (map['type'] as String?) ?? (map['contentType'] as String?),
          ),
          provider: map['provider'] as String?,
        ),
      );
    }
    return items;
  }

  // --- Settings ---

  Future<void> saveThemeMode(String mode) async {
    await _settingsBox.put('theme_mode', mode);
  }

  String? getThemeMode() {
    return _settingsBox.get('theme_mode') as String?;
  }

  // --- Sidebar State ---
  Future<void> setSidebarExpanded(bool expanded) async {
    await _settingsBox.put('sidebar_expanded', expanded);
  }

  bool? getSidebarExpanded() {
    return _settingsBox.get('sidebar_expanded') as bool?;
  }

  // --- Full screen mode ---

  /// Whether the last session was left in full screen mode.
  ///
  /// Null means no session ever chose, which is not the same as `false`: a
  /// first launch stays windowed either way, but only a recorded `false`
  /// survives a launch that passed `--full-screen`.
  Future<void> setFullScreenMode(bool enabled) async {
    await _settingsBox.put('full_screen_mode', enabled);
  }

  bool? getFullScreenMode() {
    return _settingsBox.get('full_screen_mode') as bool?;
  }

  // --- App update prompt ---

  /// The release tag the user last dismissed the update dialog on. One
  /// "Later" covers that release; the next one published gets a fresh hearing
  /// because the tag no longer matches.
  Future<void> setDeclinedUpdateTag(String tag) async {
    await _settingsBox.put('declined_update_tag', tag);
  }

  String? getDeclinedUpdateTag() {
    return _settingsBox.get('declined_update_tag') as String?;
  }

  Future<void> setDefaultHomeScreen(String path) async {
    await _settingsBox.put('default_home_screen', path);
  }

  String getDefaultHomeScreen() {
    return _settingsBox.get('default_home_screen', defaultValue: '/home')
        as String;
  }

  Future<void> setDownloadDirectory(String? path) async {
    if (path == null || path.trim().isEmpty) {
      await _settingsBox.delete('download_directory');
    } else {
      await _settingsBox.put('download_directory', path);
    }
  }

  String? getDownloadDirectory() {
    return _settingsBox.get('download_directory') as String?;
  }

  Future<void> setDownloadConcurrency(int value) async {
    await _settingsBox.put('download_concurrency', value.clamp(1, 10));
  }

  int getDownloadConcurrency() {
    return (_settingsBox.get('download_concurrency', defaultValue: 3) as int)
        .clamp(1, 10);
  }

  Future<void> setDownloadChunks(int value) async {
    await _settingsBox.put('download_chunks', value.clamp(1, 8));
  }

  int getDownloadChunks() {
    return (_settingsBox.get('download_chunks', defaultValue: 1) as int).clamp(
      1,
      8,
    );
  }

  Future<void> setTitlePosition(String position) async {
    await _settingsBox.put('title_position', position);
  }

  String getTitlePosition() {
    return (_settingsBox.get('title_position', defaultValue: 'below')
            as String?) ??
        'below';
  }

  Future<void> setDevLoadAssets(bool enabled) async {
    await _settingsBox.put('dev_load_assets', enabled);
  }

  bool getDevLoadAssets() {
    return _settingsBox.get('dev_load_assets', defaultValue: false) as bool;
  }

  Future<void> setDevQoeLog(bool enabled) async {
    await _settingsBox.put('dev_qoe_log', enabled);
  }

  bool getDevQoeLog() {
    return _settingsBox.get('dev_qoe_log', defaultValue: false) as bool;
  }

  // --- Active Provider ---

  Future<void> setActiveProviderId(String? id) async {
    await _settingsBox.put('active_provider_id', id ?? '__NONE__');
  }

  String? getActiveProviderId() {
    final id = _settingsBox.get('active_provider_id') as String?;
    if (id == null || id == '__NONE__') return null;
    return id;
  }

  // --- Home Category Persistence ---

  Future<void> setHomeCategory(String? category) async {
    await _settingsBox.put('home_category_filter', category);
  }

  String? getHomeCategory() {
    return _settingsBox.get('home_category_filter') as String?;
  }

  // --- Extension Persistence ---

  Future<void> setExtensionData(String key, String? value) async {
    if (value == null) {
      await _extensionsBox.delete(key);
    } else {
      await _extensionsBox.put(key, value);
    }
  }

  String? getExtensionData(String key) {
    return _extensionsBox.get(key) as String?;
  }

  // --- Custom Plugin Overrides ---

  Future<void> setCustomBaseUrl(String packageName, String? url) async {
    final key = 'custom_base_url_$packageName';
    if (url == null) {
      await _settingsBox.delete(key);
    } else {
      await _settingsBox.put(key, url);
    }
  }

  String? getCustomBaseUrl(String packageName) {
    return _settingsBox.get('custom_base_url_$packageName') as String?;
  }

  // --- Language ---
  Future<void> setLanguage(String lang) async {
    await _settingsBox.put('language', lang);
  }

  /// The UI language tag the user explicitly chose, or `null` when they have
  /// never chosen one.
  ///
  /// `null` means "follow the device locale", as `resolveAppLocale`
  /// (`lib/common/l10n/app_locale.dart`) reads it. A default of `'en'` here
  /// would collapse "no preference recorded" and "the user picked English"
  /// into one value.
  String? getLanguage() {
    return _settingsBox.get('language') as String?;
  }

  Future<void> setExploreLanguage(String lang) async {
    await _settingsBox.put('explore_language', lang);
  }

  String getExploreLanguage() {
    return _settingsBox.get('explore_language', defaultValue: 'en-US')
        as String;
  }

  // --- Watch History Toggle ---
  Future<void> setWatchHistoryEnabled(bool enabled) async {
    await _settingsBox.put('watch_history_enabled', enabled);
  }

  bool isWatchHistoryEnabled() {
    return (_settingsBox.get('watch_history_enabled', defaultValue: true)
            as bool?) ??
        true;
  }

  // --- Search History ---

  /// Recent search queries, most-recent-first.
  ///
  /// Shared by every search surface (the search tab, the home delegate and
  /// the explore delegate) so a query typed in one shows up as a recent in
  /// the others, the way it does across YouTube's surfaces.
  ///
  /// Stored in the settings box, so "Reset Data" clears it along with
  /// everything else there - no separate teardown needed.
  static const String kSearchHistoryKey = 'search_history';

  Future<void> setSearchHistory(List<String> queries) async {
    await _settingsBox.put(kSearchHistoryKey, queries);
  }

  /// Reads the stored queries, tolerating whatever Hive hands back.
  ///
  /// Hive returns a `List<dynamic>` for a list written as `List<String>`, so
  /// the cast has to go element by element; a hard `as List<String>` throws.
  List<String> getSearchHistory() {
    final raw = _settingsBox.get(kSearchHistoryKey);
    if (raw is! List) return const [];
    return raw.whereType<String>().toList(growable: false);
  }

  // --- Window Settings ---
  Future<void> setAlwaysOnTop(bool enabled) async {
    await _settingsBox.put('always_on_top', enabled);
  }

  bool isAlwaysOnTop() {
    return (_settingsBox.get('always_on_top', defaultValue: false) as bool?) ??
        false;
  }

  // --- Network Settings ---
  Future<void> setGithubProxyEnabled(bool enabled) async {
    await _settingsBox.put('github_proxy_enabled', enabled);
  }

  bool isGithubProxyEnabled() {
    return (_settingsBox.get('github_proxy_enabled', defaultValue: false)
            as bool?) ??
        false;
  }

  // --- Integrations ---
  Future<void> setIntroDbIntegrationEnabled(bool enabled) async {
    await _settingsBox.put('introdb_integration_enabled', enabled);
  }

  bool isIntroDbIntegrationEnabled() {
    return (_settingsBox.get('introdb_integration_enabled', defaultValue: false)
            as bool?) ??
        false;
  }

  Future<void> setAnimeSkipIntegrationEnabled(bool enabled) async {
    await _settingsBox.put('animeskip_integration_enabled', enabled);
  }

  bool isAnimeSkipIntegrationEnabled() {
    return (_settingsBox.get(
          'animeskip_integration_enabled',
          defaultValue: false,
        ) as bool?) ??
        false;
  }

  // --- Player Settings ---
  Future<void> setPlayerSetting(String key, dynamic value) async {
    // Hive stores null as a present entry; delete so get() returns the
    // default and preferredPlayer: null means "internal" again.
    if (value == null) {
      await _settingsBox.delete(key);
    } else {
      await _settingsBox.put(key, value);
    }
  }

  T? getPlayerSetting<T>(String key, {T? defaultValue}) {
    return _settingsBox.get(key, defaultValue: defaultValue) as T?;
  }

  // --- General Key-Value ---
  Future<void> setString(String key, String? value) async {
    _forgetEpisodeWatchOverridesOf(key);
    if (value == null) {
      await _settingsBox.delete(key);
    } else {
      await _settingsBox.put(key, value);
    }
  }

  String? getString(String key) {
    return _settingsBox.get(key) as String?;
  }

  Future<void> remove(String key) async {
    _forgetEpisodeWatchOverridesOf(key);
    await _settingsBox.delete(key);
  }

  // --- Episode Watch Marks ---

  /// Where v2 keeps the marks a viewer sets on episodes: one JSON map in the
  /// settings box, an episode's key to whether it is watched.
  static const String _kEpisodeWatchOverrides = 'episode_watch_overrides_v1';

  /// The marks, decoded from [_kEpisodeWatchOverrides] on the first read and
  /// answered from after that, so that a details screen asking once for each of
  /// its episodes does not parse the whole map each time.
  ///
  /// Forgotten when the box stops being what they were decoded from, so that
  /// the next read decodes what is there: when [setString] or [remove] touches
  /// their key, and when [clearPreferences] deletes the settings box, which is
  /// also how [deleteAllData] gets rid of them.
  Map<String, bool>? _episodeWatchOverrides;

  /// Whether the episode filed under [key] was marked watched (true) or marked
  /// not watched (false), or null when it has no mark. [key] is
  /// `EpisodeWatchRepository`'s hash of the title and the episode.
  @override
  bool? getEpisodeWatchOverride(String key) {
    return _readEpisodeWatchOverrides()[key];
  }

  /// Marks each episode in [overrides], its key to whether it is watched, on
  /// top of the marks already kept: a mark of the same key is replaced and no
  /// other is touched.
  ///
  /// The marks answer with [overrides] as soon as this is called, before the
  /// write has finished, as v2's repository did.
  @override
  Future<void> setEpisodeWatchOverrides(Map<String, bool> overrides) async {
    final marks = Map<String, bool>.of(_readEpisodeWatchOverrides())
      ..addAll(overrides);
    _episodeWatchOverrides = marks;
    // The box itself and not setString, which forgets the marks of any write
    // it makes to their key: this one is the write they come from.
    await _settingsBox.put(_kEpisodeWatchOverrides, jsonEncode(marks));
  }

  /// Forgets the decoded marks when [key] is theirs. Called as the write is
  /// issued, not when it lands: Hive answers a read with the new value from the
  /// moment `put` or `delete` is called, so the next read has to decode that.
  void _forgetEpisodeWatchOverridesOf(String key) {
    if (key == _kEpisodeWatchOverrides) _episodeWatchOverrides = null;
  }

  /// A value that is not a JSON map of marks is no marks, and each mark is
  /// whether its value is `true`: both as v2's repository read them.
  Map<String, bool> _readEpisodeWatchOverrides() {
    final cached = _episodeWatchOverrides;
    if (cached != null) {
      return cached;
    }

    final raw = getString(_kEpisodeWatchOverrides);
    if (raw == null || raw.isEmpty) {
      return _episodeWatchOverrides = <String, bool>{};
    }

    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) {
        return _episodeWatchOverrides = <String, bool>{};
      }

      return _episodeWatchOverrides = decoded.map<String, bool>(
        (key, value) => MapEntry(key.toString(), value == true),
      );
    } catch (_) {
      return _episodeWatchOverrides = <String, bool>{};
    }
  }

  // --- Watch History ---

  static const String kHistoryBox = 'history_box';
  // Box late initialization is handled in init()
  List<Map<String, dynamic>>? _cachedHistory;
  bool _historyCacheDirty = true;

  Future<void> initHistory() async {
    _historyBox = await _safeOpenBox(kHistoryBox);
  }

  @override
  Future<void> saveProgress(
    MultimediaItem item,
    int positionMillis,
    int durationMillis, {
    String? lastStreamUrl,
    String? lastEpisodeUrl,
    int? season,
    int? episode,
    String? episodeTitle,
    String? episodePosterUrl,
    bool moves = true,
  }) async {
    final entry = {
      'title': item.title,
      'url': item.url,
      'posterUrl': item.posterUrl,
      'bannerUrl': item.bannerUrl,
      'description': item.description,
      'contentType': item.contentType.name,
      'provider': item.provider,
      'tmdbId': item.tmdbId,
      'imdbId': item.imdbId,
      // Where a Stremio title came from, so Continue Watching can reopen it
      // through that add-on: see `MultimediaItem.addonUrl`.
      'source': item.source,
      'addonUrl': item.addonUrl,
      'addonType': item.addonType,
      'position': positionMillis,
      'duration': durationMillis,
      'lastStreamUrl': lastStreamUrl,
      'lastEpisodeUrl': lastEpisodeUrl,
      'season': season,
      'episode': episode,
      'episodeTitle': episodeTitle,
      'episodePosterUrl': episodePosterUrl,
      'timestamp': DateTime.now().millisecondsSinceEpoch,
    };

    // Save main entry (keyed by series/movie URL)
    await _historyBox.put(_getKey(item.url), entry);

    // Save episode-specific progress for both series and anime.
    final isSeries =
        item.contentType == MultimediaContentType.series ||
        item.contentType == MultimediaContentType.anime;

    if (isSeries && lastEpisodeUrl != null) {
      final episodeKey = "EP_${_getKey(lastEpisodeUrl)}";
      await _historyBox.put(episodeKey, entry);
    }

    _historyCacheDirty = true;
  }

  @override
  Future<void> removeFromHistory(String url, {bool startsOver = false}) async {
    final mainKey = _getKey(url);
    await _historyBox.delete(mainKey);

    // Cascade delete: find and remove all EP_ entries for this series
    final keysToDelete = <String>[];
    for (var i = 0; i < _historyBox.length; i++) {
      final key = _historyBox.keyAt(i) as String;
      if (key.startsWith("EP_")) {
        final entry = _historyBox.get(key);
        if (entry != null && entry['url'] == url) {
          keysToDelete.add(key);
        }
      }
    }

    for (final k in keysToDelete) {
      await _historyBox.delete(k);
    }

    _historyCacheDirty = true;
  }

  Future<void> updateHistoryItemTimestampAndPosition(
    String url,
    String? lastEpisodeUrl,
    int timestamp,
    int position,
  ) async {
    final mainKey = _getKey(url);
    final entry = _historyBox.get(mainKey);
    if (entry != null) {
      final updatedEntry = Map<String, dynamic>.from(entry as Map);
      updatedEntry['timestamp'] = timestamp;
      updatedEntry['position'] = position;
      await _historyBox.put(mainKey, updatedEntry);

      if (lastEpisodeUrl != null) {
        final episodeKey = "EP_${_getKey(lastEpisodeUrl)}";
        final epEntry = _historyBox.get(episodeKey);
        if (epEntry != null) {
          final updatedEpEntry = Map<String, dynamic>.from(epEntry as Map);
          updatedEpEntry['timestamp'] = timestamp;
          updatedEpEntry['position'] = position;
          await _historyBox.put(episodeKey, updatedEpEntry);
        }
      }
      _historyCacheDirty = true;
    }
  }

  Future<void> clearAllHistory() async {
    await _historyBox.clear();
    _historyCacheDirty = true;
  }

  @override
  List<Map<String, dynamic>> getWatchHistory() {
    if (!_historyCacheDirty && _cachedHistory != null) {
      return _cachedHistory!;
    }

    final items = <Map<String, dynamic>>[];
    for (var i = 0; i < _historyBox.length; i++) {
      final key = _historyBox.keyAt(i) as String;
      // Filter out episode-specific entries from the main history list
      if (key.startsWith("EP_")) continue;

      final map = Map<String, dynamic>.from(_historyBox.get(key) as Map);
      items.add(map);
    }
    items.sort(
      (a, b) => (b['timestamp'] as int).compareTo(a['timestamp'] as int),
    );

    _cachedHistory = items;
    _historyCacheDirty = false;
    return items;
  }

  int getPosition(String url) {
    // Check main entry first (movies use this)
    final key = _getKey(url);
    if (_historyBox.containsKey(key)) {
      final map = _historyBox.get(key) as Map;
      return (map['position'] as int?) ?? 0;
    }

    // Fallback to episode if applicable (for legacy or mixed lookups)
    final epKey = "EP_${_getKey(url)}";
    if (_historyBox.containsKey(epKey)) {
      final map = _historyBox.get(epKey) as Map;
      return (map['position'] as int?) ?? 0;
    }
    return 0;
  }

  int getEpisodePosition(
    String epUrl, {
    String? mainUrl,
    int? season,
    int? episode,
  }) {
    final epKey = "EP_${_getKey(epUrl)}";
    if (_historyBox.containsKey(epKey)) {
      final map = _historyBox.get(epKey) as Map;
      return (map['position'] as int?) ?? 0;
    }

    // Fallback: If we have season/episode info, look into the main item entry
    if (mainUrl != null && season != null && episode != null) {
      final mainKey = _getKey(mainUrl);
      if (_historyBox.containsKey(mainKey)) {
        final map = _historyBox.get(mainKey) as Map;
        if (map['season'] == season && map['episode'] == episode) {
          return (map['position'] as int?) ?? 0;
        }
      }
    }
    return 0;
  }

  int getDuration(String url) {
    final key = _getKey(url);
    if (_historyBox.containsKey(key)) {
      final map = _historyBox.get(key) as Map;
      return (map['duration'] as int?) ?? 0;
    }

    final epKey = "EP_${_getKey(url)}";
    if (_historyBox.containsKey(epKey)) {
      final map = _historyBox.get(epKey) as Map;
      return (map['duration'] as int?) ?? 0;
    }
    return 0;
  }

  int getEpisodeDuration(
    String epUrl, {
    String? mainUrl,
    int? season,
    int? episode,
  }) {
    final epKey = "EP_${_getKey(epUrl)}";
    if (_historyBox.containsKey(epKey)) {
      final map = _historyBox.get(epKey) as Map;
      return (map['duration'] as int?) ?? 0;
    }

    // Fallback: Look into main item entry
    if (mainUrl != null && season != null && episode != null) {
      final mainKey = _getKey(mainUrl);
      if (_historyBox.containsKey(mainKey)) {
        final map = _historyBox.get(mainKey) as Map;
        if (map['season'] == season && map['episode'] == episode) {
          return (map['duration'] as int?) ?? 0;
        }
      }
    }
    return 0;
  }

  @override
  Future<void> keepTracks(String url, ChosenTracks tracks) async {}

  @override
  ChosenTracks? tracksOf(String url) => null;

  /// [getPosition] and [getDuration] in one, with the time they were stored, or
  /// null when neither the title nor an episode at [url] has a row.
  @override
  StoredPlace? getPlace(String url) {
    final key = _getKey(url);
    return _placeIn(_historyBox.get(key)) ??
        _placeIn(_historyBox.get("EP_$key"));
  }

  /// What v2 ended, it removed.
  @override
  bool isEnded(String url) => false;

  /// [getEpisodePosition] and [getEpisodeDuration] in one, with the time they
  /// were stored, or null when neither finds a row.
  @override
  StoredPlace? getEpisodePlace(
    String epUrl, {
    String? mainUrl,
    int? season,
    int? episode,
  }) {
    final own = _placeIn(_historyBox.get("EP_${_getKey(epUrl)}"));
    if (own != null) return own;
    if (mainUrl == null || season == null || episode == null) return null;
    final title = _historyBox.get(_getKey(mainUrl)) as Map?;
    final onIt = title?['season'] == season && title?['episode'] == episode;
    return onIt ? _placeIn(title) : null;
  }

  static StoredPlace? _placeIn(Object? row) => switch (row) {
    final Map<dynamic, dynamic> row => (
      positionMs: (row['position'] as int?) ?? 0,
      durationMs: (row['duration'] as int?) ?? 0,
      updatedAtMs: (row['timestamp'] as int?) ?? 0,
    ),
    _ => null,
  };

  @override
  String? getLastStreamUrl(String url) {
    final key = _getKey(url);
    if (_historyBox.containsKey(key)) {
      final map = _historyBox.get(key) as Map;
      return map['lastStreamUrl'] as String?;
    }
    return null;
  }

  String? getLastEpisodeUrl(String url) {
    final key = _getKey(url);
    if (_historyBox.containsKey(key)) {
      final map = _historyBox.get(key) as Map;
      return map['lastEpisodeUrl'] as String?;
    }
    return null;
  }

  Future<void> saveDownloadMetadata(
    String taskId,
    MultimediaItem item, {
    Episode? episode,
  }) async {
    final box = await Hive.openBox<dynamic>(kDownloadMetadataBox);
    await box.put(taskId, {
      'item': item.toJson(),
      'episode': episode?.toJson(),
      'timestamp': DateTime.now().millisecondsSinceEpoch,
    });
  }

  Future<Map<String, dynamic>?> getDownloadMetadata(String taskId) async {
    final box = await Hive.openBox<dynamic>(kDownloadMetadataBox);
    final data = box.get(taskId);
    if (data == null) return null;
    return Map<String, dynamic>.from(data as Map);
  }

  Future<void> removeDownloadMetadata(String taskId) async {
    final box = await Hive.openBox<dynamic>(kDownloadMetadataBox);
    await box.delete(taskId);
  }
}
