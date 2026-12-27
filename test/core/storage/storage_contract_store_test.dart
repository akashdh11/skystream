/// The v2 storage contract held against the new backend, and what only that
/// backend has to show.
///
/// [StoreHarness] builds [V2ViewOfTheStores], the app's own [StorageService]
/// with the rest of v2's members, over one instance of each `package:sky_data`
/// store and the preferences, but over an in-memory database and preferences in
/// memory, with every view warmed, as `dataReadyProvider` leaves them. It runs
/// on the real clock: the suite asserts that a stamp falls between two readings
/// of it.
///
/// The groups after the suite are the backend's own: what it answers before the
/// views are warm, the numbers the platform hands back as the other kind, the
/// clock it stamps with, where the tracker outbox goes, and
/// `storageServiceProvider`, which builds the service over the providers' own
/// stores and opens no Hive box.
library;

import 'dart:async';
import 'dart:io';

import 'package:analyzer/dart/analysis/utilities.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_data/sky_data.dart';
import 'package:skystream/common/data/data_providers.dart';
import 'package:skystream/core/logger/app_logger.dart' show talker;
import 'package:skystream/core/storage/storage_service.dart';

import '../../support/v2/v2_storage_service.dart';
import '../../support/v2/v2_view_of_the_stores.dart';
import 'storage_contract.dart';

/// The new data layer of one test: an in-memory database, one instance of each
/// store over it, and preferences in memory.
class _DataLayer {
  _DataLayer._(this.db, this.prefs)
    : history = HistoryStore(db),
      episodeWatch = EpisodeWatchStore(db),
      bookmarks = BookmarkStore(db),
      downloads = DownloadRecordStore(db),
      searchHistory = SearchHistoryStore(db),
      extensionData = ExtensionDataStore(db),
      trackerSync = TrackerSyncStore(db);

  /// Opens the layer, with [preferences] already stored as a platform hands
  /// them back. The database is in memory.
  static Future<_DataLayer> open({
    Map<String, Object> preferences = const {},
  }) async {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.withData(preferences);
    final prefs = await Preferences.open();
    return _DataLayer._(AppDatabase.memory(), prefs);
  }

  final AppDatabase db;
  final Preferences prefs;
  final HistoryStore history;
  final EpisodeWatchStore episodeWatch;
  final BookmarkStore bookmarks;
  final DownloadRecordStore downloads;
  final SearchHistoryStore searchHistory;
  final ExtensionDataStore extensionData;
  final TrackerSyncStore trackerSync;

  /// Warms the view of each store that has one, as `dataReadyProvider` does.
  Future<void> warm() async {
    await Future.wait([
      history.warm(),
      episodeWatch.warm(),
      bookmarks.warm(),
      searchHistory.warm(),
      extensionData.warm(),
      trackerSync.warm(),
    ]);
  }

  /// The service over this layer's stores, stamping with [clock] when given.
  V2ViewOfTheStores service({DateTime Function()? clock}) => V2ViewOfTheStores(
    prefs: prefs,
    history: history,
    episodeWatch: episodeWatch,
    bookmarks: bookmarks,
    downloads: downloads,
    searchHistory: searchHistory,
    extensionData: extensionData,
    trackerSync: trackerSync,
    clock: clock,
  );

  Future<void> close() => db.close();
}

/// [V2ViewOfTheStores] over a fresh, warm [_DataLayer], for the storage
/// contract.
class StoreHarness implements StorageHarness {
  StoreHarness._(this._layer, this.storage, this.container);

  final _DataLayer _layer;

  @override
  final V2StorageService storage;

  @override
  final ProviderContainer container;

  static Future<StoreHarness> open() async {
    final layer = await _DataLayer.open();
    try {
      await layer.warm();
      final storage = layer.service();
      final container = ProviderContainer(
        overrides: [
          storageServiceProvider.overrideWithValue(storage),
          preferencesProvider.overrideWithValue(layer.prefs),
        ],
      );
      return StoreHarness._(layer, storage, container);
    } catch (_) {
      await layer.close();
      rethrow;
    }
  }

  @override
  Future<void> close() async {
    container.dispose();
    await _layer.close();
  }
}

/// Calls every public member of the app's [StorageService] on [s] once, with
/// neutral arguments, awaiting what it returns, and gives back the names of the
/// members it called.
Future<Set<String>> exerciseEveryMethod(StorageService s) async {
  final called = <String>{};
  Future<void> call(String member, FutureOr<Object?> Function() action) async {
    called.add(member);
    await action();
  }

  final show = MultimediaItem(
    title: 'Show 900',
    url: 'https://series.example.test/show/900',
    posterUrl: 'https://img.example.test/900.jpg',
    contentType: MultimediaContentType.series,
    episodes: [
      Episode(
        name: 'Episode 1',
        url: 'https://series.example.test/show/900/watch/1',
        season: 1,
        episode: 1,
      ),
    ],
  );
  final episode = show.episodes!.single;

  await call(
    'setEpisodeWatchOverrides',
    () => s.setEpisodeWatchOverrides({'k': true}),
  );
  await call('getEpisodeWatchOverride', () => s.getEpisodeWatchOverride('k'));
  await call(
    'saveProgress',
    () => s.saveProgress(
      show,
      500,
      1000,
      lastEpisodeUrl: episode.url,
      season: 1,
      episode: 1,
    ),
  );
  await call(
    'keepTracks',
    () => s.keepTracks(show.url, (audio: 'ja', subtitle: null)),
  );
  await call('tracksOf', () => s.tracksOf(show.url));
  await call('getWatchHistory', s.getWatchHistory);
  await call('getPlace', () => s.getPlace(show.url));
  await call('getEpisodePlace', () => s.getEpisodePlace(episode.url));
  await call('isEnded', () => s.isEnded(show.url));
  await call('getLastStreamUrl', () => s.getLastStreamUrl(show.url));
  await call('removeFromHistory', () => s.removeFromHistory(show.url));
  return called;
}

/// The public instance members of `StorageService`, read from its source: its
/// methods, getters, setters and fields.
Set<String> _publicMembersOfStorageService() {
  const path = 'lib/core/storage/storage_service.dart';
  final unit = parseString(
    content: File(path).readAsStringSync(),
    path: path,
    throwIfDiagnostics: false,
  ).unit;
  final members = _Members('StorageService');
  unit.accept(members);
  expect(members.found, isTrue, reason: 'class StorageService in $path');
  return members.names;
}

class _Members extends RecursiveAstVisitor<void> {
  _Members(this.className);

  final String className;
  final Set<String> names = <String>{};
  bool found = false;
  bool _inside = false;

  @override
  void visitClassDeclaration(ClassDeclaration node) {
    if (node.namePart.typeName.lexeme != className) return;
    found = true;
    _inside = true;
    super.visitClassDeclaration(node);
    _inside = false;
  }

  @override
  void visitMethodDeclaration(MethodDeclaration node) {
    final name = node.name.lexeme;
    if (_inside && !node.isStatic && !name.startsWith('_')) names.add(name);
  }

  @override
  void visitFieldDeclaration(FieldDeclaration node) {
    if (!_inside || node.isStatic) return;
    for (final variable in node.fields.variables) {
      final name = variable.name.lexeme;
      if (!name.startsWith('_')) names.add(name);
    }
  }
}

/// v2's five boxes.
const List<String> _v2Boxes = [
  V2StorageService.kLibraryBox,
  V2StorageService.kSettingsBox,
  V2StorageService.kExtensionsBox,
  V2StorageService.kDownloadMetadataBox,
  V2StorageService.kHistoryBox,
];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  runStorageContract('drift', StoreHarness.open);

  group('the stores under v2\'s names', () {
    late _DataLayer layer;

    setUp(() async {
      layer = await _DataLayer.open();
    });
    tearDown(() => layer.close());

    test('data methods throw before the data layer is ready; '
        'settings work at once', () async {
      final s = layer.service();

      // The settings are the preferences', which are open: v2's defaults.
      expect(
        <String, Object?>{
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
          'getCustomBaseUrl': s.getCustomBaseUrl('com.example.alpha'),
          'getLanguage': s.getLanguage(),
          'getExploreLanguage': s.getExploreLanguage(),
          'isWatchHistoryEnabled': s.isWatchHistoryEnabled(),
          'isAlwaysOnTop': s.isAlwaysOnTop(),
          'isGithubProxyEnabled': s.isGithubProxyEnabled(),
          'isIntroDbIntegrationEnabled': s.isIntroDbIntegrationEnabled(),
          'isAnimeSkipIntegrationEnabled': s.isAnimeSkipIntegrationEnabled(),
          'getPlayerSetting': s.getPlayerSetting<int>(
            'player_max_volume',
            defaultValue: 200,
          ),
          'getString': s.getString('tmdb_api_key'),
        },
        <String, Object?>{
          'getThemeMode': null,
          'getSidebarExpanded': null,
          'getFullScreenMode': null,
          'getDeclinedUpdateTag': null,
          'getDefaultHomeScreen': '/home',
          'getDownloadDirectory': null,
          'getDownloadConcurrency': 3,
          'getDownloadChunks': 1,
          'getDevLoadAssets': false,
          'getDevQoeLog': false,
          'getActiveProviderId': null,
          'getHomeCategory': null,
          'getCustomBaseUrl': null,
          'getLanguage': null,
          'getExploreLanguage': 'en-US',
          'isWatchHistoryEnabled': true,
          'isAlwaysOnTop': false,
          'isGithubProxyEnabled': false,
          'isIntroDbIntegrationEnabled': false,
          'isAnimeSkipIntegrationEnabled': false,
          'getPlayerSetting': 200,
          'getString': null,
        },
      );
      await s.saveThemeMode('dark');
      expect(s.getThemeMode(), 'dark', reason: 'and a write reads back');

      // The data is the stores' views', which are cold until dataReady.
      const url = 'https://films.example.test/movie/001';
      final dataReads = <String, Object? Function()>{
        'getWatchHistory': s.getWatchHistory,
        'getPosition': () => s.getPosition(url),
        'getDuration': () => s.getDuration(url),
        'getEpisodePosition': () => s.getEpisodePosition(url),
        'getEpisodeDuration': () => s.getEpisodeDuration(url),
        'getPlace': () => s.getPlace(url),
        'getEpisodePlace': () => s.getEpisodePlace(url),
        'isEnded': () => s.isEnded(url),
        'getLastStreamUrl': () => s.getLastStreamUrl(url),
        'getLastEpisodeUrl': () => s.getLastEpisodeUrl(url),
        'isInLibrary': () => s.isInLibrary(url),
        'getLibraryItems': s.getLibraryItems,
        'getExtensionData': () => s.getExtensionData('ns::k'),
        'getSearchHistory': s.getSearchHistory,
        'getEpisodeWatchOverride': () => s.getEpisodeWatchOverride('k'),
        'getString(outbox)': () => s.getString(TrackerSyncStore.outboxKey),
      };
      for (final MapEntry(:key, :value) in dataReads.entries) {
        expect(value, throwsStateError, reason: key);
      }
      expect(
        await s.getDownloadMetadata('task-404'),
        isNull,
        reason: 'downloads read the database, which needs no warming',
      );

      await layer.warm();
      for (final MapEntry(:key, :value) in dataReads.entries) {
        expect(value, returnsNormally, reason: '$key once warm');
      }
    });

    test('a number the platform hands back as the other kind reads as the '
        'kind asked for when it converts exactly, and fails as v2 did when '
        'it does not', () async {
      // As iOS user defaults can give back a stored 26.0 as 26.
      await layer.close();
      layer = await _DataLayer.open(
        preferences: {
          'player_sub_size': 26,
          'player_seek_duration': 15.0,
          'download_chunks': 4.0,
          'player_buffer_override_mb': 256.5,
          'player_hw_dec': 'yes',
        },
      );
      final s = layer.service();

      final size = s.getPlayerSetting<double>('player_sub_size');
      expect(size, 26.0);
      expect(size, isA<double>());
      final seek = s.getPlayerSetting<int>('player_seek_duration');
      expect(seek, 15);
      expect(seek, isA<int>());
      expect(s.getDownloadChunks(), 4, reason: 'a typed getter converts too');
      // A kind that is not asked for leaves the value as it is stored.
      expect(s.getPlayerSetting<Object>('player_sub_size'), isA<int>());
      expect(s.getPlayerSetting<num>('player_seek_duration'), isA<double>());
      expect(s.getPlayerSetting<Object>('player_seek_duration'), 15.0);

      // v2 read every setting with `as T?`, which throws on a mismatch.
      expect(
        () => s.getPlayerSetting<int>('player_buffer_override_mb'),
        throwsA(isA<TypeError>()),
        reason: '256.5 is no whole number',
      );
      expect(
        () => s.getPlayerSetting<bool>('player_hw_dec', defaultValue: true),
        throwsA(isA<TypeError>()),
      );
    });

    test('saves are stamped by the clock, and a save stamps its title row and '
        'its episode row with one reading of it', () async {
      await layer.warm();
      var now = DateTime.utc(2024, 1, 2, 3, 4, 5);
      DateTime tick() => now = now.add(const Duration(seconds: 1));
      final s = layer.service(clock: tick);
      final show = MultimediaItem(
        title: 'Show 910',
        url: 'https://series.example.test/show/910',
        posterUrl: '',
        contentType: MultimediaContentType.series,
      );
      const episodeUrl = 'https://series.example.test/show/910/watch/1';

      await s.saveProgress(
        show,
        500,
        1000,
        lastEpisodeUrl: episodeUrl,
        season: 1,
        episode: 1,
      );
      final first = DateTime.utc(2024, 1, 2, 3, 4, 6).millisecondsSinceEpoch;
      expect(layer.history.peekTitle(show.url)?.updatedAtMs, first);
      expect(layer.history.peekEpisode(episodeUrl)?.updatedAtMs, first);
      expect(s.getWatchHistory().single['timestamp'], first);

      await s.addToLibrary(show);
      expect(
        layer.bookmarks.peekAllInLegacyOrder().single.addedAtMs,
        first + 1000,
      );

      await s.saveDownloadMetadata('task-910', show);
      expect(
        (await s.getDownloadMetadata('task-910'))?['timestamp'],
        first + 2000,
      );
    });

    test('the tracker outbox is the tracker store\'s value, not a '
        'preference', () async {
      await layer.warm();
      final s = layer.service();
      const key = TrackerSyncStore.outboxKey;
      String? stored() =>
          layer.trackerSync.peek(TrackerSyncStore.outboxService, key);
      expect(key, 'tracking_sync_outbox_v1');

      await s.setString(key, '["queued"]');
      expect(stored(), '["queued"]');
      expect(s.getString(key), '["queued"]');
      expect(layer.prefs.containsRaw(key), isFalse);

      await s.remove(key);
      expect(stored(), isNull);
      expect(s.getString(key), isNull);

      await s.setString(key, '[]');
      await s.setString(key, null);
      expect(stored(), isNull);
      expect(layer.prefs.containsRaw(key), isFalse);
    });
  });

  group('storageServiceProvider', () {
    late Directory dir;
    late Preferences prefs;
    final containers = <ProviderContainer>[];

    setUp(() async {
      // The importer logs through the app's logger, which prints outside a
      // release build, and no test here reads the log.
      final logging = talker.settings.enabled;
      talker.settings.enabled = false;
      addTearDown(() => talker.settings.enabled = logging);
      dir = Directory.systemTemp.createTempSync('store_backed_');
      FlutterSecureStorage.setMockInitialValues(<String, String>{});
      SharedPreferencesAsyncPlatform.instance =
          InMemorySharedPreferencesAsync.empty();
      prefs = await Preferences.open();
    });

    tearDown(() async {
      for (final c in containers) {
        // Disposing alone closes the database without waiting for it: the
        // close is awaited here, before its directory goes and before the
        // next test opens a database.
        await c.read(appDatabaseProvider).close();
        c.dispose();
      }
      containers.clear();
      dir.deleteSync(recursive: true);
    });

    /// A container over the test's directory and preferences, as start-up
    /// makes it. It is disposed in the tear-down.
    ProviderContainer container(Directory dir) {
      final c = ProviderContainer(
        overrides: [
          appSupportDirectoryProvider.overrideWithValue(dir),
          preferencesProvider.overrideWithValue(prefs),
        ],
      );
      containers.add(c);
      return c;
    }

    test('storageServiceProvider builds the service over the stores and no Hive box '
        'opens', () async {
      // Hive is pointed at a directory, so that a box opened by mistake would
      // open, and be seen below, rather than fail.
      final hiveDir = Directory.systemTemp.createTempSync('store_backed_hive_');
      Hive.init(hiveDir.path);
      addTearDown(() async {
        await Hive.close();
        hiveDir.deleteSync(recursive: true);
      });

      final c = container(dir);
      await c.read(dataReadyProvider.future);
      final service = c.read(storageServiceProvider);
      final exercised = await exerciseEveryMethod(service);
      expect(
        exercised,
        unorderedEquals(_publicMembersOfStorageService()),
        reason: 'every public member of StorageService, and nothing else',
      );
      for (final box in _v2Boxes) {
        expect(Hive.isBoxOpen(box), isFalse, reason: box);
      }
      expect(hiveDir.listSync(), isEmpty, reason: 'no box file was made');
    });

    test('it is built over the providers\' own stores and preferences', () async {
      final c = container(dir);
      await c.read(dataReadyProvider.future);
      final s = c.read(storageServiceProvider);
      expect(identical(s, c.read(storageServiceProvider)), isTrue);
      final show = MultimediaItem(
        title: 'Show 920',
        url: 'https://series.example.test/show/920',
        posterUrl: '',
        contentType: MultimediaContentType.series,
      );
      const episodeUrl = 'https://series.example.test/show/920/watch/1';

      // A store's view sees only the writes made through its own instance: each
      // write below is read back through the provider's.
      await s.saveProgress(
        show,
        500,
        1000,
        lastEpisodeUrl: episodeUrl,
        season: 1,
        episode: 1,
      );
      expect(c.read(historyStoreProvider).peekTitle(show.url)?.positionMs, 500);
      expect(c.read(historyStoreProvider).peekEpisode(episodeUrl), isNotNull);
      await s.setEpisodeWatchOverrides({'k1': true});
      expect(c.read(episodeWatchStoreProvider).peek('k1'), isTrue);
    });
  });
}
