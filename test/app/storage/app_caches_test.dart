import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart' show Dio;
import 'package:flutter/foundation.dart'
    show TargetPlatform, debugDefaultTargetPlatformOverride;
import 'package:flutter/services.dart' show MethodChannel;
import 'package:flutter_cache_manager/flutter_cache_manager.dart'
    show JsonCacheInfoRepository;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sky_core/sky_core.dart' show TmdbKind;
import 'package:sky_data/sky_data.dart'
    show
        AppDatabase,
        ForYouList,
        ForYouStore,
        ForYouTitle,
        HomeSnapshot,
        HomeSnapshotItem,
        HomeSnapshotSection;
import 'package:sky_net/sky_net.dart' show CachedResponse;
import 'package:skystream/app/storage/app_caches.dart';
import 'package:skystream/common/artwork/artwork_providers.dart'
    show skyImageCacheManagerProvider;
import 'package:skystream/common/artwork/sky_image_cache_manager.dart';
import 'package:skystream/common/data/data_providers.dart'
    show
        appDatabaseProvider,
        appSupportDirectoryProvider,
        homeSnapshotStoreProvider,
        profileDatabaseProvider;
import 'package:skystream/common/extensions/extension_providers.dart'
    show jsBytecodeCacheProvider;
import 'package:skystream/common/net/net_providers.dart'
    show httpCacheStoreProvider;
import 'package:skystream/common/storage/app_cache.dart';
import 'package:skystream/core/storage/app_temp_directory.dart'
    show debugTempIsShared;

import '../../support/first_profile.dart';
import '../../support/pictures_of.dart';

/// The app's own list, over real files and a real database (plan 6F, R7).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('"Clear cache" empties each cache of the app, touches nothing beside '
      'them, and works on once the container is gone', () async {
    final root = Directory.systemTemp.createTempSync('sky_app_caches_');
    final temp = Directory(p.join(root.path, 'tmp'))..createSync();
    final support = Directory(p.join(root.path, 'support'))..createSync();
    const channel = MethodChannel('plugins.flutter.io/path_provider');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          ..setMockMethodCallHandler(channel, (call) async => temp.path);
    // Android's player, which keeps films of its own.
    const player = MethodChannel('dev.akash.skyplayer/disk_cache');
    var films = 70000;
    messenger.setMockMethodCallHandler(player, (call) async {
      if (call.method == 'clear') films = 0;
      return call.method == 'bytes' ? films : null;
    });
    debugTempIsShared = false; // as on a phone: the whole cache folder
    final db = AppDatabase.open(File(p.join(support.path, 'skystream.db')));
    // Another person's, whose suggestions the first one's cache doesn't hold.
    final persons = AppDatabase.open(File(p.join(support.path, 'person.db')));
    addTearDown(persons.close);
    addTearDown(() async {
      debugTempIsShared = null;
      messenger
        ..setMockMethodCallHandler(channel, null)
        ..setMockMethodCallHandler(player, null);
      await db.close();
      root.deleteSync(recursive: true);
    });

    final container = ProviderContainer(
      overrides: [
        appSupportDirectoryProvider.overrideWithValue(support),
        appDatabaseProvider.overrideWithValue(db),
        profileDatabaseProvider.overrideWithValue(persons),
        skyImageCacheManagerProvider.overrideWithValue(
          SkyImageCacheManager(
            dio: Dio()..httpClientAdapter = PicturesOf(100),
            repo: JsonCacheInfoRepository.withFile(
              File(p.join(support.path, 'pictures.json')),
            ),
          ),
        ),
      ],
    );

    // What others keep in the same folders.
    final others = [
      for (final name in [
        'tmp/torrent_tmp/config.db',
        'tmp/WebView/Cookies',
        'tmp/film.part',
        'support/extensions/plugin/a.js',
        'support/clearance/clearances.json',
      ])
        File(p.join(root.path, name))
          ..parent.createSync(recursive: true)
          ..writeAsStringSync('others'),
    ];

    // A piece of a film of v2.9.1's, and its run's lock file.
    final pieces = [
      for (final name in ['loader/run/part', 'loader/run.lock'])
        File(p.join(temp.path, name))
          ..parent.createSync(recursive: true)
          ..writeAsBytesSync(Uint8List(20)),
    ];

    // The file of a newer version, which the updates' own folder keeps.
    final update = File(p.join(temp.path, 'update', 'update.apk'))
      ..parent.createSync()
      ..writeAsBytesSync(Uint8List(500));
    final old = File(p.join(temp.path, 'temp_sub_1.srt'))
      ..writeAsBytesSync(Uint8List(3))
      ..setLastModifiedSync(DateTime(2020));
    await container
        .read(skyImageCacheManagerProvider)
        .downloadFile('https://img.example/a.jpg');
    await container
        .read(jsBytecodeCacheProvider)
        .write('a' * 64, Uint8List(1000));
    final now = DateTime.now();
    await container
        .read(httpCacheStoreProvider)!
        .write(
          'GET https://api.example/a',
          CachedResponse(
            statusCode: 200,
            headers: const {},
            body: Uint8List(10000),
            storedAt: now,
            expiresAt: now.add(const Duration(days: 1)),
          ),
        );
    final snapshots = container.read(homeSnapshotStoreProvider);
    await snapshots.save(
      HomeSnapshot(
        providerId: 'skystream:a',
        plugin: 'skystream:a',
        savedAtMs: 1,
        sections: [
          HomeSnapshotSection('New', const [
            HomeSnapshotItem(address: 'https://a.example/1', title: 'One'),
          ]),
        ],
      ),
    );
    final snapshotBytes = await snapshots.totalBytes();
    expect(snapshotBytes, greaterThan(0));

    final suggested = ForYouStore(persons);
    await suggested.write(
      ForYouList(
        reckonedAt: now,
        seeds: const {'a'},
        titles: const [
          ForYouTitle(
            kind: TmdbKind.movie,
            id: 1,
            name: 'One',
            posterUrl: 'https://img.example/1.jpg',
          ),
        ],
      ),
    );
    final suggestedBytes = await suggested.totalBytes();
    expect(suggestedBytes, greaterThan(0));

    final caches = container.read(appCachesProvider);
    expect(
      await caches.bytes(),
      films +
          500 +
          3 +
          40 +
          100 +
          1064 +
          10000 +
          snapshotBytes +
          suggestedBytes,
    );

    // Factory Reset empties them after the container has gone.
    container.dispose();
    expect(await caches.clear(), isTrue);

    expect(await caches.bytes(), 0);
    expect(films, 0);
    expect([old.existsSync(), update.existsSync()], [false, false]);
    expect([for (final file in pieces) file.existsSync()], [false, false]);
    expect([for (final file in others) file.existsSync()], everyElement(true));
  });

  for (final platform in TargetPlatform.values) {
    final has = switch (platform) {
      TargetPlatform.android ||
      TargetPlatform.iOS ||
      TargetPlatform.macOS => true,
      _ => false,
    };
    test("the films of the player's engine are ${has ? '' : 'not '}asked for "
        'on ${platform.name}', () async {
      final folder = Directory.systemTemp.createTempSync('sky_app_caches_');
      const paths = MethodChannel('plugins.flutter.io/path_provider');
      const player = MethodChannel('dev.akash.skyplayer/disk_cache');
      final asked = <String>[];
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            ..setMockMethodCallHandler(paths, (call) async => folder.path)
            ..setMockMethodCallHandler(player, (call) async {
              asked.add(call.method);
              return call.method == 'bytes' ? 1 : null;
            });
      final db = AppDatabase.open(File(p.join(folder.path, 'skystream.db')));
      debugDefaultTargetPlatformOverride = platform;
      final container = ProviderContainer(
        overrides: [
          appSupportDirectoryProvider.overrideWithValue(folder),
          appDatabaseProvider.overrideWithValue(db),
          firstProfileOpen,
          skyImageCacheManagerProvider.overrideWithValue(
            SkyImageCacheManager(
              dio: Dio()..httpClientAdapter = PicturesOf(100),
              repo: JsonCacheInfoRepository.withFile(
                File(p.join(folder.path, 'pictures.json')),
              ),
            ),
          ),
        ],
      );
      addTearDown(() async {
        debugDefaultTargetPlatformOverride = null;
        messenger
          ..setMockMethodCallHandler(paths, null)
          ..setMockMethodCallHandler(player, null);
        container.dispose();
        await db.close();
        folder.deleteSync(recursive: true);
      });
      final caches = container.read(appCachesProvider);
      await caches.bytes();
      expect(await caches.clear(), isTrue);
      expect(asked, has ? ['bytes', 'clear'] : isEmpty);
    });
  }

  group('the film that was closed last', () {
    const player = MethodChannel('dev.akash.skyplayer/disk_cache');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    late List<String> asked;

    setUp(() {
      asked = [];
      messenger.setMockMethodCallHandler(player, (call) async {
        asked.add(call.method);
        return null;
      });
      addTearDown(() {
        debugDefaultTargetPlatformOverride = null;
        messenger.setMockMethodCallHandler(player, null);
      });
    });

    for (final platform in TargetPlatform.values) {
      test('is forgotten on ${platform.name} where it is kept', () async {
        debugDefaultTargetPlatformOverride = platform;
        await forgetLastFilm();
        // mpv keeps nothing on the others.
        final keeps = switch (platform) {
          TargetPlatform.android ||
          TargetPlatform.iOS ||
          TargetPlatform.macOS => true,
          _ => false,
        };
        expect(asked, keeps ? ['forget'] : isEmpty);
      });
    }

    test('stays without an error where the engine refuses', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      messenger.setMockMethodCallHandler(player, null);
      await forgetLastFilm();
      messenger.setMockMethodCallHandler(player, (_) => throw StateError('no'));
      await forgetLastFilm();
    });
  });

  test('a count that never ends keeps none of the others from it', () async {
    final caches = AppCaches([_Counted(), _Counted()..answer.complete(5)]);
    expect(await caches.bytes(limit: const Duration(milliseconds: 20)), 5);
  });

  test('a count that runs is joined by a page that is opened again, and the '
      'next opening counts anew', () async {
    final slow = _Counted();
    final container = ProviderContainer(
      overrides: [
        appCachesProvider.overrideWithValue(AppCaches([slow])),
      ],
    );
    addTearDown(container.dispose);
    container.listen(appCacheBytesProvider, (_, _) {}).close();
    await pumpEventQueue();
    final open = container.listen(appCacheBytesProvider, (_, _) {});
    expect(slow.asked, 1);
    slow.answer.complete(7);
    expect(await container.read(appCacheBytesProvider.future), 7);
    open.close();
    await pumpEventQueue();
    expect(await container.read(appCacheBytesProvider.future), 7);
    expect(slow.asked, 2);
  });
}

final class _Counted implements AppCache {
  final answer = Completer<int>();
  int asked = 0;

  @override
  String get id => 'counted';

  @override
  Future<int> bytes() {
    asked++;
    return answer.future;
  }

  @override
  Future<void> clear() async {}
}
