// Writing the everything shape in setUpAll takes seconds, more on a busy
// machine, and its import takes a second or two: the default 30 seconds is too
// close.
@Timeout(Duration(minutes: 3))
library;

import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_data/sky_data.dart';
import 'package:skystream/common/data/data_providers.dart';
import 'package:skystream/core/logger/app_logger.dart' show talker;
import 'package:skystream/features/settings/presentation/player_settings_provider.dart';

import '../core/storage/contract/support.dart' show describePlayerSettings;
import '../support/storage_preferences.dart';
import '../support/v2/v2_storage_service.dart';
import '../support/v2/v2_view_of_the_stores.dart';
import 'v2_fixtures.dart';

// v2's own reads against the imported data, for every key in the fixture: what
// a v2 install answered through V2StorageService over its Hive boxes, the new
// app answers through V2ViewOfTheStores over what V2Importer made of those
// boxes (Review Focus 3 and 4). The new side is built the way the app builds
// it: the data providers import the directory, and dataReadyProvider warms
// every view.
//
// Never import v2's lib/features/search/data/search_history_store.dart into
// this file without a prefix: its class and its provider share their names with
// the data layer's.

/// [rows] newest first, and the rows of one millisecond by ascending URL.
///
/// v2 stamps `DateTime.now()`, so titles saved one after another share a
/// millisecond. v2 lists those in Hive's key order, sorted by an unstable sort;
/// the new store lists them by ascending URL. The fixture's URLs are ASCII, so
/// `String.compareTo` is the store's code-point order.
List<Map<String, dynamic>> byTimeThenUrl(List<Map<String, dynamic>> rows) =>
    [...rows]..sort((a, b) {
      final byTime = (b['timestamp'] as int).compareTo(a['timestamp'] as int);
      return byTime != 0
          ? byTime
          : (a['url'] as String).compareTo(b['url'] as String);
    });

/// [rows] of v2 parted into what counts as finished here, by its place, and what is
/// going on. A series never is by that: what comes after its episode does.
(List<Map<String, dynamic>>, List<Map<String, dynamic>>) _byWhetherFinished(
  List<Map<String, dynamic>> rows,
) {
  final finished = <Map<String, dynamic>>[];
  final going = <Map<String, dynamic>>[];
  for (final row in rows) {
    final length = row['duration'] as int;
    final isOver =
        !const {'series', 'anime'}.contains(row['contentType']) &&
        length > 0 &&
        (row['position'] as int) / length >= kCompletedFraction;
    (isOver ? finished : going).add(row);
  }
  return (finished, going);
}

/// What `getLibraryItems` lists, field by field, in its order.
List<Map<String, Object?>> describeLibrary(List<MultimediaItem> items) => [
  for (final item in items)
    {
      'title': item.title,
      'url': item.url,
      'posterUrl': item.posterUrl,
      'bannerUrl': item.bannerUrl,
      'description': item.description,
      'contentType': item.contentType,
      'provider': item.provider,
    },
];

/// The kind of a stored value, the part of its type a setting must keep: a
/// double equals the int of the same value, so a value comparison alone would
/// not see a double come back as an int.
String _kindOf(Object? value) => switch (value) {
  null => 'null',
  bool() => 'bool',
  int() => 'int',
  double() => 'double',
  String() => 'String',
  List() => 'List',
  _ => 'other',
};

/// Every settings getter of `V2StorageService`, by name, and the TMDB key, which
/// v2 read with `getString`.
/// [customBaseUrlPackages] are the packages whose base URL is read.
Map<String, Object?> describeSettings(
  V2StorageService s,
  Iterable<String> customBaseUrlPackages,
) => {
  'getThemeMode': s.getThemeMode(),
  'getSidebarExpanded': s.getSidebarExpanded(),
  'getFullScreenMode': s.getFullScreenMode(),
  'getDeclinedUpdateTag': s.getDeclinedUpdateTag(),
  'getDefaultHomeScreen': s.getDefaultHomeScreen(),
  'getDownloadDirectory': s.getDownloadDirectory(),
  'getDownloadConcurrency': s.getDownloadConcurrency(),
  'getDownloadChunks': s.getDownloadChunks(),
  'getDevLoadAssets': s.getDevLoadAssets(),
  'getDevQoeLog': s.getDevQoeLog(),
  'getActiveProviderId': s.getActiveProviderId(),
  'getHomeCategory': s.getHomeCategory(),
  'getLanguage': s.getLanguage(),
  'getExploreLanguage': s.getExploreLanguage(),
  'isWatchHistoryEnabled': s.isWatchHistoryEnabled(),
  'isAlwaysOnTop': s.isAlwaysOnTop(),
  'isGithubProxyEnabled': s.isGithubProxyEnabled(),
  'isIntroDbIntegrationEnabled': s.isIntroDbIntegrationEnabled(),
  'isAnimeSkipIntegrationEnabled': s.isAnimeSkipIntegrationEnabled(),
  for (final package in [...customBaseUrlPackages, 'com.example.absent'])
    'getCustomBaseUrl($package)': s.getCustomBaseUrl(package),
  'getTmdbApiKey': s.getString('tmdb_api_key') ?? '',
  "getString('active_provider_id')": s.getString('active_provider_id'),
};

/// What the downloads path reads of a stored download (v2's
/// `downloads_provider.dart:50-80` at f5523ae0): the item and the episode as
/// `MultimediaItem.fromJson` and `Episode.fromJson` make them, field by field,
/// for the fields a download keeps, and the timestamp.
Map<String, Object?>? usedDownloadFields(Map<String, dynamic>? metadata) {
  if (metadata == null) return null;
  final item = MultimediaItem.fromJson(
    Map<String, dynamic>.from(metadata['item'] as Map),
  );
  final episodeJson = metadata['episode'];
  final episode = episodeJson == null
      ? null
      : Episode.fromJson(Map<String, dynamic>.from(episodeJson as Map));
  return {
    'item': {
      'url': item.url,
      'title': item.title,
      'posterUrl': item.posterUrl,
      'bannerUrl': item.bannerUrl,
      'logoUrl': item.logoUrl,
      'description': item.description,
      'contentType': item.contentType,
      'provider': item.provider,
      'year': item.year,
      'duration': item.duration,
      'syncData': item.syncData,
      'tmdbId': item.tmdbId,
      'imdbId': item.imdbId,
      'source': item.source,
      'addonUrl': item.addonUrl,
      'streamAddonUrl': item.streamAddonUrl,
      'addonType': item.addonType,
      'episodes': [for (final e in item.episodes ?? const <Episode>[]) _of(e)],
    },
    'episode': episode == null ? null : _of(episode),
    'timestamp': metadata['timestamp'],
  };
}

/// The fields of [e] that the downloads path and the offline player read.
Map<String, Object?> _of(Episode e) => {
  'name': e.name,
  'url': e.url,
  'season': e.season,
  'episode': e.episode,
  'description': e.description,
  'posterUrl': e.posterUrl,
  'rating': e.rating,
  'runtime': e.runtime,
  'airDate': e.airDate,
  'dubStatus': e.dubStatus,
};

/// The address of the [part] of a [usedDownloadFields], its item or its episode.
Object? _urlIn(Map<String, Object?>? read, String part) =>
    (read?[part] as Map<String, Object?>?)?['url'];

void main() {
  late V2Template template;

  setUpAll(() async {
    template = await V2Template.write(V2Shape.everything);
  });

  tearDownAll(() => template.delete());

  late Directory dir;

  setUp(() async {
    // The importer logs through the app's logger, which prints outside a
    // release build, and no test here reads the log.
    final logging = talker.settings.enabled;
    talker.settings.enabled = false;
    addTearDown(() => talker.settings.enabled = logging);
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    dir = Directory.systemTemp.createTempSync('v2_import_parity_');
    addTearDown(() async {
      V2Fixture.restorePathProvider();
      await Hive.close();
      if (dir.existsSync()) dir.deleteSync(recursive: true);
    });
  });

  /// The new app over [dir]: the data providers import the v2 boxes there and
  /// warm every view. When the test ends the database is closed, and waited
  /// for, before the container is disposed and the directory deleted.
  Future<ProviderContainer> importAndOpenStores(Directory dir) async {
    // The legacy store, which the importer's extensions step reads.
    SharedPreferences.setMockInitialValues({});
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    final prefs = await Preferences.open();
    final c = ProviderContainer(
      overrides: [
        appSupportDirectoryProvider.overrideWithValue(dir),
        preferencesProvider.overrideWithValue(prefs),
      ],
    );
    addTearDown(() async {
      await c.read(appDatabaseProvider).close();
      c.dispose();
    });
    await c.read(dataReadyProvider.future);
    return c;
  }

  /// v2's own `V2StorageService` over the boxes in [dir], opened as v2's
  /// start-up opened them. The importer has read them already: Hive opens them
  /// only afterwards, so the importer reads the files as v2 left them.
  Future<V2StorageService> reopenHive(Directory dir) async {
    V2Fixture.mockPathProvider(dir);
    final storage = V2StorageService();
    await storage.init();
    return storage;
  }

  /// The settings `PlayerSettingsNotifier` builds in [container], field by
  /// field.
  Future<Map<String, Object?>> playerSettingsOver(
    ProviderContainer container,
  ) async {
    container.read(playerSettingsProvider);
    await pumpEventQueue();
    return describePlayerSettings(
      container.read(playerSettingsProvider).requireValue,
    );
  }

  test('nothing is lost: every v2 read answers the same after the import', () async {
    final f = await template.copyTo(dir);
    final c = await importAndOpenStores(dir);
    final v3 = V2ViewOfTheStores.of(c);
    final v2 = await reopenHive(dir);

    // Each side holds what the fixture wrote, so that the comparisons below are
    // not of two empty installs.
    expect(v2.getWatchHistory(), hasLength(f.expect.titles));
    expect(v2.getLibraryItems(), hasLength(f.expect.bookmarks));
    expect(
      v2.getEpisodePosition(f.expect.sampleEpisodeUrl),
      f.expect.sampleEpisodePosition,
    );

    // v2 called a film finished at 90 %, and this app does from
    // kCompletedFraction on. The ones between are finished here, so what is
    // going on doesn't list them; their places are there all the same.
    final history = c.read(historyStoreProvider);
    final (finished, going) = _byWhetherFinished(v2.getWatchHistory());
    expect(finished, isNotEmpty);
    expect(going, isNotEmpty);
    for (final row in finished) {
      final url = row['url'] as String;
      final place = history.peekFinished(url)!;
      expect(
        (place.positionMs, place.durationMs, place.updatedAtMs),
        (row['position'], row['duration'], row['timestamp']),
        reason: url,
      );
      expect((place.streamUrl, place.isMarked), (row['lastStreamUrl'], false));
    }
    final over = {for (final row in finished) row['url'] as String};

    // Continue Watching: all 21 fields of every other title row, newest first.
    // The new list is compared as it comes, in the store's order for ties.
    expect(
      v3.getWatchHistory(),
      byTimeThenUrl(going),
      reason: 'getWatchHistory',
    );

    // A title's resume point, as v2 read it and as the player does (getPlace),
    // and the stream and episode it was on.
    List<Object?> titleReads(V2StorageService s) => [
      for (final url in f.expect.allTitleUrls)
        if (!over.contains(url))
          (
            url,
            s.getPosition(url),
            s.getDuration(url),
            s.getPlace(url),
            s.getLastStreamUrl(url),
            s.getLastEpisodeUrl(url),
          ),
    ];
    expect(titleReads(v3), titleReads(v2), reason: 'the title reads');

    // An episode's resume point: its EP_ row, or the title row when the season
    // and episode match (the probes), and the plain getters' EP_ fallback.
    final episodes = [...f.expect.allEpisodes, ...f.expect.fallbackProbes];
    List<Object?> episodeReads(V2StorageService s) => [
      for (final e in episodes)
        (
          e.url,
          s.getEpisodePosition(
            e.url,
            mainUrl: e.titleUrl,
            season: e.season,
            episode: e.episode,
          ),
          s.getEpisodeDuration(
            e.url,
            mainUrl: e.titleUrl,
            season: e.season,
            episode: e.episode,
          ),
          s.getPosition(e.url),
          s.getDuration(e.url),
          s.getPlace(e.url),
          s.getEpisodePlace(
            e.url,
            mainUrl: e.titleUrl,
            season: e.season,
            episode: e.episode,
          ),
          s.getLastStreamUrl(e.url),
          s.getLastEpisodeUrl(e.url),
        ),
    ];
    expect(episodeReads(v3), episodeReads(v2), reason: 'the episode reads');
    final probesV2Answers = [
      for (final p in f.expect.fallbackProbes)
        v2.getEpisodePosition(
          p.url,
          mainUrl: p.titleUrl,
          season: p.season,
          episode: p.episode,
        ),
    ];
    expect(
      probesV2Answers.where((position) => position != 0),
      hasLength(7),
      reason: 'v2 answers 7 of the probes from the title row',
    );

    // The library, in v2's key order, and each bookmark found by its URL.
    expect(
      describeLibrary(v3.getLibraryItems()),
      describeLibrary(v2.getLibraryItems()),
      reason: 'getLibraryItems',
    );
    Map<String, bool> found(V2StorageService s) => {
      for (final item in v2.getLibraryItems())
        item.url: s.isInLibrary(item.url),
      'https://films.example.test/library/absent': s.isInLibrary(
        'https://films.example.test/library/absent',
      ),
    };
    expect(found(v3), found(v2), reason: 'isInLibrary');

    // Every setting v2 read by name, with its kind: a double stays a double.
    // "Hardware decoding" alone is left behind on purpose: switching it off was
    // a way round faults of v2's player, and v3 begins with Auto.
    final hwDec = PrefKeys.playerHwDec.name;
    expect(v2.getPlayerSetting<Object>(hwDec), isFalse);
    expect(v3.getPlayerSetting<Object>(hwDec), isNull);
    Map<String, Object?> playerReads(V2StorageService s) => {
      for (final key in f.expect.playerKeys)
        if (key != hwDec)
          key: (
            s.getPlayerSetting<Object>(key),
            _kindOf(s.getPlayerSetting<Object>(key)),
          ),
    };
    expect(playerReads(v3), playerReads(v2), reason: 'getPlayerSetting');

    // Every typed settings getter, and the TMDB key.
    final packages = [
      for (final key in f.expect.playerKeys)
        if (key.startsWith(PrefKeys.customBaseUrlPrefix))
          key.substring(PrefKeys.customBaseUrlPrefix.length),
    ];
    expect(packages, isNotEmpty);
    expect(
      describeSettings(v3, packages),
      describeSettings(v2, packages),
      reason: 'the settings getters',
    );

    // What PlayerSettingsNotifier makes of them, which the player reads.
    final hive = ProviderContainer(
      overrides: [
        preferencesProvider.overrideWithValue(StoragePreferences(v2)),
      ],
    );
    addTearDown(hive.dispose);
    final v2Player = await playerSettingsOver(hive);
    expect(v2Player, isNot(describePlayerSettings(const PlayerSettings())));
    expect(await playerSettingsOver(c), v2Player, reason: 'PlayerSettings');

    // Plugin data, recent searches and the episode marks.
    Map<String, String?> extensionReads(V2StorageService s) => {
      for (final key in f.expect.extensionKeys) key: s.getExtensionData(key),
    };
    expect(extensionReads(v3), extensionReads(v2), reason: 'getExtensionData');
    expect(v2.getSearchHistory(), isNotEmpty);
    expect(v3.getSearchHistory(), v2.getSearchHistory());
    Map<String, bool?> marks(V2StorageService s) => {
      for (final key in f.expect.overrideKeys)
        key: s.getEpisodeWatchOverride(key),
    };
    expect(marks(v3), marks(v2), reason: 'getEpisodeWatchOverride');

    // Each download, as the downloads tab and the offline player read it. Two
    // are of one episode, whose file v2 wrote twice: v3 keeps the later one
    // (plan 5A, R5).
    Future<Map<String, Map<String, Object?>?>> downloadReads(
      V2StorageService s,
    ) async => {
      for (final task in f.expect.taskIds)
        task: usedDownloadFields(await s.getDownloadMetadata(task)),
    };
    final v2Downloads = await downloadReads(v2);
    expect(v2Downloads.values, everyElement(isNotNull));
    final latest = {
      for (final MapEntry(key: task, :value) in v2Downloads.entries)
        (_urlIn(value, 'item'), _urlIn(value, 'episode')): task,
    };
    expect(latest, hasLength(v2Downloads.length - 1));
    expect(await downloadReads(v3), {
      for (final MapEntry(key: task, :value) in v2Downloads.entries)
        task: latest.containsValue(task) ? value : null,
    }, reason: 'getDownloadMetadata');
    // One title's name holds an HTML entity, escaped once as v2 stored it,
    // which a read decodes once on either side.
    expect(
      [
        for (final read in v2Downloads.values.cast<Map<String, Object?>>())
          (read['item']! as Map<String, Object?>)['title']! as String,
      ].where((title) => title.endsWith(' & Specials')),
      isNotEmpty,
      reason: 'the fixture keeps a title with an entity in it',
    );

    // The tracker outbox, through the key v2 kept it under.
    expect(v2.getString('tracking_sync_outbox_v1'), isNotNull);
    expect(
      v3.getString('tracking_sync_outbox_v1'),
      v2.getString('tracking_sync_outbox_v1'),
    );
  });
}
