/// The app's stores, read and written through every member that v2's storage
/// had.
///
/// The members the app still has are its own [StorageService]'s, inherited and
/// not written again, so whatever holds this class to v2's answers holds the
/// app's code to them. The rest is here for the tests alone: with it the
/// storage contract (`test/core/storage/`) and the parity test over an imported
/// install (`test/data/v2_import_parity_test.dart`) ask v2's boxes and the
/// stores the same questions.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderContainer;
import 'package:sky_core/sky_core.dart';
import 'package:sky_data/sky_data.dart';
import 'package:skystream/common/data/data_providers.dart';
import 'package:skystream/core/storage/storage_service.dart';

import 'v2_storage_service.dart';

/// v2's storage over the stores and the [Preferences] of `package:sky_data`.
///
/// **Settings** are the preferences, under v2's names (`PrefKeys`), so every
/// setting can also be read by its v2 name through [getPlayerSetting] and
/// [getString]. They answer at once, with v2's defaults, clamps and the
/// `'__NONE__'` sentinel of [setActiveProviderId]. A value is read as v2 read
/// it, with `as T?`, so one of another type throws a [TypeError], with one
/// exception: a number the platform hands back as the other kind (iOS user
/// defaults can give back a stored 26.0 as 26) reads as the kind asked for
/// when it converts exactly, as [Preferences.peek] reads it. Writing null
/// removes a setting, as v2 did everywhere but [setHomeCategory], whose null
/// Hive kept as a key holding null; [getHomeCategory] and [getString] read
/// both as null.
///
/// **The watch history, the library, the extension data, the recent searches
/// and the episode marks** are the stores' synchronous views. They throw a
/// [StateError] until `dataReadyProvider` has warmed them. A write's future
/// completes once the view holds it, so a read after an awaited write sees it.
/// Hive changed its reads as a write began, while a view changes only once the
/// write lands (1I Ruling 5), which no caller that awaits its write can tell.
/// A read while its write is in flight sees the old value.
///
/// **The tracker outbox**, `tracking_sync_outbox_v1`, which v2
/// kept through [getString], [setString] and [remove], is [TrackerSyncStore]'s
/// value, not a preference. v3's queue goes to that store itself.
///
/// **Downloads** are [DownloadRecordStore]'s records, which it reads from the
/// database, warm or not.
///
/// **The clock** stamps [saveProgress], [addToLibrary] and
/// [saveDownloadMetadata], as v2 stamped them with `DateTime.now()`.
///
/// Give it the providers' own store instances. A store's view sees only the
/// writes made through its own instance, so over a second instance it would
/// go stale at its first write.
class V2ViewOfTheStores extends StorageService implements V2StorageService {
  /// The service over these stores and preferences, stamping writes with
  /// [clock], the device's clock unless a test passes another.
  V2ViewOfTheStores({
    required Preferences prefs,
    required super.history,
    required super.episodeWatch,
    required BookmarkStore bookmarks,
    required DownloadRecordStore downloads,
    required SearchHistoryStore searchHistory,
    required ExtensionDataStore extensionData,
    required TrackerSyncStore trackerSync,
    super.clock,
  }) : _prefs = prefs,
       _history = history,
       _bookmarks = bookmarks,
       _downloads = downloads,
       _searchHistory = searchHistory,
       _extensionData = extensionData,
       _trackerSync = trackerSync,
       _clock = clock ?? DateTime.now;

  /// The same over the stores of [container], as the app builds its own.
  factory V2ViewOfTheStores.of(ProviderContainer container) =>
      V2ViewOfTheStores(
        prefs: container.read(preferencesProvider),
        history: container.read(historyStoreProvider),
        episodeWatch: container.read(episodeWatchStoreProvider),
        bookmarks: container.read(bookmarkStoreProvider),
        downloads: container.read(downloadRecordStoreProvider),
        searchHistory: container.read(searchHistoryStoreProvider),
        extensionData: container.read(extensionDataStoreProvider),
        trackerSync: container.read(trackerSyncStoreProvider),
      );

  final Preferences _prefs;
  final HistoryStore _history;
  final BookmarkStore _bookmarks;
  final DownloadRecordStore _downloads;
  final SearchHistoryStore _searchHistory;
  final ExtensionDataStore _extensionData;
  final TrackerSyncStore _trackerSync;
  final DateTime Function() _clock;

  int _now() => _clock().millisecondsSinceEpoch;

  /// The setting [key] holds, as v2 read it, or its default when none is
  /// stored.
  T _read<T>(PrefKey<T> key) {
    final stored = _prefs.peekRaw(key.name);
    return stored == null ? key.defaultValue : _asType<T>(stored);
  }

  // --- Opening ---

  /// Nothing to open: the stores and the preferences are open already.
  @override
  Future<void> init() async {}

  /// Nothing to open: see [init].
  @override
  Future<void> initHistory() async {}

  // --- Library ---

  @override
  Future<void> addToLibrary(MultimediaItem item) => _bookmarks.add(
    Bookmark(
      url: item.url,
      legacyKey: Bookmark.legacyKeyFor(item.url),
      title: item.title,
      posterUrl: item.posterUrl,
      bannerUrl: item.bannerUrl,
      description: item.description,
      contentType: item.contentType.name,
      provider: item.provider,
      addedAtMs: _now(),
    ),
  );

  @override
  Future<void> removeFromLibrary(String url) => _bookmarks.remove(url);

  @override
  bool isInLibrary(String url) => _bookmarks.peekContains(url);

  /// In v2's order, by the key Hive kept each bookmark under.
  @override
  List<MultimediaItem> getLibraryItems() => [
    for (final bookmark in _bookmarks.peekAllInLegacyOrder())
      MultimediaItem(
        title: bookmark.title,
        url: bookmark.url,
        posterUrl: bookmark.posterUrl,
        bannerUrl: bookmark.bannerUrl,
        description: bookmark.description,
        contentType: MultimediaItem.parseContentType(bookmark.contentType),
        provider: bookmark.provider,
      ),
  ];

  // --- Settings ---

  @override
  Future<void> saveThemeMode(String mode) =>
      _prefs.set(PrefKeys.themeMode, mode);

  @override
  String? getThemeMode() => _read(PrefKeys.themeMode);

  @override
  Future<void> setSidebarExpanded(bool expanded) =>
      _prefs.set(PrefKeys.sidebarExpanded, expanded);

  @override
  bool? getSidebarExpanded() => _read(PrefKeys.sidebarExpanded);

  @override
  Future<void> setFullScreenMode(bool enabled) =>
      _prefs.set(PrefKeys.fullScreenMode, enabled);

  @override
  bool? getFullScreenMode() => _read(PrefKeys.fullScreenMode);

  @override
  Future<void> setDeclinedUpdateTag(String tag) =>
      _prefs.set(PrefKeys.declinedUpdateTag, tag);

  @override
  String? getDeclinedUpdateTag() => _read(PrefKeys.declinedUpdateTag);

  @override
  Future<void> setDefaultHomeScreen(String path) =>
      _prefs.set(PrefKeys.defaultHomeScreen, path);

  @override
  String getDefaultHomeScreen() => _read(PrefKeys.defaultHomeScreen);

  /// A blank [path] removes the setting, as v2's did.
  @override
  Future<void> setDownloadDirectory(String? path) => _prefs.set(
    PrefKeys.downloadDirectory,
    path == null || path.trim().isEmpty ? null : path,
  );

  @override
  String? getDownloadDirectory() => _read(PrefKeys.downloadDirectory);

  /// Stored held to 1..10, and read so too, as v2 did both.
  @override
  Future<void> setDownloadConcurrency(int value) =>
      _prefs.set(PrefKeys.downloadConcurrency, value.clamp(1, 10));

  @override
  int getDownloadConcurrency() =>
      _read(PrefKeys.downloadConcurrency).clamp(1, 10);

  /// Stored held to 1..8, and read so too, as v2 did both.
  @override
  Future<void> setDownloadChunks(int value) =>
      _prefs.set(PrefKeys.downloadChunks, value.clamp(1, 8));

  @override
  int getDownloadChunks() => _read(PrefKeys.downloadChunks).clamp(1, 8);

  /// The app has no such setting: titles stand below their posters.
  @override
  Future<void> setTitlePosition(String position) =>
      throw UnsupportedError('no title position');

  @override
  String getTitlePosition() => throw UnsupportedError('no title position');

  @override
  Future<void> setDevLoadAssets(bool enabled) =>
      _prefs.set(PrefKeys.devLoadAssets, enabled);

  @override
  bool getDevLoadAssets() => _read(PrefKeys.devLoadAssets);

  @override
  Future<void> setDevQoeLog(bool enabled) =>
      _prefs.set(PrefKeys.devQoeLog, enabled);

  @override
  bool getDevQoeLog() => _read(PrefKeys.devQoeLog);

  /// Choosing none ([id] null) is stored as `'__NONE__'`
  /// ([PrefKeys.noActiveProvider]), as v2 stored it, so that it is told apart
  /// from never having chosen.
  @override
  Future<void> setActiveProviderId(String? id) =>
      _prefs.set(PrefKeys.activeProviderId, id ?? PrefKeys.noActiveProvider);

  /// Null both when none was ever chosen and when none was chosen.
  @override
  String? getActiveProviderId() {
    final id = _read(PrefKeys.activeProviderId);
    return id == PrefKeys.noActiveProvider ? null : id;
  }

  @override
  Future<void> setHomeCategory(String? category) =>
      _prefs.set(PrefKeys.homeCategoryFilter, category);

  @override
  String? getHomeCategory() => _read(PrefKeys.homeCategoryFilter);

  // --- Extension data ---

  /// Null removes the key, as v2's did.
  @override
  Future<void> setExtensionData(String key, String? value) =>
      _extensionData.set(key, value);

  @override
  String? getExtensionData(String key) => _extensionData.peek(key);

  /// Null removes the setting, as v2's did.
  @override
  Future<void> setCustomBaseUrl(String packageName, String? url) =>
      _prefs.set(PrefKeys.customBaseUrl(packageName), url);

  @override
  String? getCustomBaseUrl(String packageName) =>
      _read(PrefKeys.customBaseUrl(packageName));

  @override
  Future<void> setLanguage(String lang) => _prefs.set(PrefKeys.language, lang);

  /// Null when the user never chose one: the device's language is followed.
  @override
  String? getLanguage() => _read(PrefKeys.language);

  @override
  Future<void> setExploreLanguage(String lang) =>
      _prefs.set(PrefKeys.exploreLanguage, lang);

  @override
  String getExploreLanguage() => _read(PrefKeys.exploreLanguage);

  @override
  Future<void> setWatchHistoryEnabled(bool enabled) =>
      _prefs.set(PrefKeys.watchHistoryEnabled, enabled);

  @override
  bool isWatchHistoryEnabled() => _read(PrefKeys.watchHistoryEnabled);

  // --- Search history ---

  /// [SearchHistoryStore.replaceAll], which keeps v2's `SearchHistory` rules:
  /// the list that provider writes is kept as it is.
  @override
  Future<void> setSearchHistory(List<String> queries) =>
      _searchHistory.replaceAll(queries);

  /// Most recent first.
  @override
  List<String> getSearchHistory() => _searchHistory.peekAll();

  // --- Window, network and integrations ---

  @override
  Future<void> setAlwaysOnTop(bool enabled) =>
      _prefs.set(PrefKeys.alwaysOnTop, enabled);

  @override
  bool isAlwaysOnTop() => _read(PrefKeys.alwaysOnTop);

  @override
  Future<void> setGithubProxyEnabled(bool enabled) =>
      _prefs.set(PrefKeys.githubProxyEnabled, enabled);

  @override
  bool isGithubProxyEnabled() => _read(PrefKeys.githubProxyEnabled);

  @override
  Future<void> setIntroDbIntegrationEnabled(bool enabled) =>
      _prefs.set(PrefKeys.introDbIntegrationEnabled, enabled);

  @override
  bool isIntroDbIntegrationEnabled() =>
      _read(PrefKeys.introDbIntegrationEnabled);

  @override
  Future<void> setAnimeSkipIntegrationEnabled(bool enabled) =>
      _prefs.set(PrefKeys.animeSkipIntegrationEnabled, enabled);

  @override
  bool isAnimeSkipIntegrationEnabled() =>
      _read(PrefKeys.animeSkipIntegrationEnabled);

  // --- Any setting, by its v2 name ---

  /// Null removes the setting, so that its default answers again, as v2's
  /// did.
  @override
  Future<void> setPlayerSetting(String key, dynamic value) =>
      _prefs.setRaw(key, value);

  @override
  T? getPlayerSetting<T>(String key, {T? defaultValue}) {
    final stored = _prefs.peekRaw(key);
    return stored == null ? defaultValue : _asType<T>(stored);
  }

  /// Null removes the setting. The tracker outbox is [TrackerSyncStore]'s.
  @override
  Future<void> setString(String key, String? value) {
    if (key == TrackerSyncStore.outboxKey) {
      return _trackerSync.write(TrackerSyncStore.outboxService, key, value);
    }
    return _prefs.setRaw(key, value);
  }

  /// The tracker outbox is [TrackerSyncStore]'s, and throws a [StateError]
  /// until its view is warm.
  @override
  String? getString(String key) {
    if (key == TrackerSyncStore.outboxKey) {
      return _trackerSync.peek(TrackerSyncStore.outboxService, key);
    }
    return _prefs.peekRaw(key) as String?;
  }

  /// The tracker outbox is [TrackerSyncStore]'s.
  @override
  Future<void> remove(String key) => setString(key, null);

  // --- Watch history ---

  /// Changes the title's row, and the episode row of [lastEpisodeUrl] only
  /// when the title's row is there (1I Ruling 6). No row is made.
  @override
  Future<void> updateHistoryItemTimestampAndPosition(
    String url,
    String? lastEpisodeUrl,
    int timestamp,
    int position,
  ) => _history.touch(
    url,
    episodeUrl: lastEpisodeUrl,
    timestampMs: timestamp,
    positionMs: position,
  );

  @override
  Future<void> clearAllHistory() => _history.clear();

  /// The title's position, else the position of the episode at [url] (v2's
  /// `EP_` row), else 0.
  @override
  int getPosition(String url) =>
      _history.peekTitle(url)?.positionMs ??
      _history.peekEpisode(url)?.positionMs ??
      0;

  /// The episode's position; else, when [mainUrl], [season] and [episode] are
  /// all given and the title's row was saved on that season and episode, the
  /// title's; else 0.
  @override
  int getEpisodePosition(
    String epUrl, {
    String? mainUrl,
    int? season,
    int? episode,
  }) =>
      _history.peekEpisode(epUrl)?.positionMs ??
      _titleOn(mainUrl, season, episode)?.positionMs ??
      0;

  /// The title's duration, else that of the episode at [url], else 0.
  @override
  int getDuration(String url) =>
      _history.peekTitle(url)?.durationMs ??
      _history.peekEpisode(url)?.durationMs ??
      0;

  /// As [getEpisodePosition], for the duration.
  @override
  int getEpisodeDuration(
    String epUrl, {
    String? mainUrl,
    int? season,
    int? episode,
  }) =>
      _history.peekEpisode(epUrl)?.durationMs ??
      _titleOn(mainUrl, season, episode)?.durationMs ??
      0;

  /// The title's row, when all three are given and it was saved on [season]
  /// and [episode]: v2's fallback for an episode with no row of its own.
  HistoryEntry? _titleOn(String? mainUrl, int? season, int? episode) {
    if (mainUrl == null || season == null || episode == null) return null;
    final title = _history.peekTitle(mainUrl);
    return title != null && title.season == season && title.episode == episode
        ? title
        : null;
  }

  /// The title's row only.
  @override
  String? getLastEpisodeUrl(String url) =>
      _history.peekTitle(url)?.lastEpisodeUrl;

  // --- Downloads ---

  @override
  Future<void> saveDownloadMetadata(
    String taskId,
    MultimediaItem item, {
    Episode? episode,
  }) => _downloads.save(
    DownloadRecord.of(
      taskId: taskId,
      item: item,
      episode: episode,
      createdAtMs: _now(),
    ),
  );

  /// v2's `{item, episode, timestamp}`, with the item and the episode as a
  /// download keeps them, in the keys `MultimediaItem.fromJson` and
  /// `Episode.fromJson` read.
  @override
  Future<Map<String, dynamic>?> getDownloadMetadata(String taskId) async {
    final record = await _downloads.record(taskId);
    if (record == null) return null;
    return <String, dynamic>{
      'item': record.title.toItemJson(),
      'episode': record.episode?.toJson(),
      'timestamp': record.createdAtMs,
    };
  }

  @override
  Future<void> removeDownloadMetadata(String taskId) =>
      _downloads.remove(taskId);
}

/// [stored] as a [T], as v2 read a setting with `as T?`, so a value of another
/// type throws a [TypeError]. A number the platform handed back as the other
/// kind reads as the kind [T] asks for when it converts exactly
/// ([exactNumberAs], which [Preferences.peek] reads through as well).
T _asType<T>(Object stored) => (exactNumberAs<T>(stored) ?? stored) as T;
