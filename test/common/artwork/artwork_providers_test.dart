import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:dio/dio.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart';
import 'package:path/path.dart' as p;
import 'package:sky_core/sky_core.dart'
    show
        DeviceFacts,
        imageCacheMbForRam,
        kLowClassImageCacheMb,
        kTvLowImageCacheMb;
import 'package:sky_net/sky_net.dart'
    show DohResolver, kDefaultBrowserUserAgent;
import 'package:sky_test/sky_test.dart';
import 'package:skystream/common/artwork/artwork_providers.dart';
import 'package:skystream/common/artwork/sky_image_cache_manager.dart';
import 'package:skystream/common/artwork/tmdb_artwork_url_resolver.dart';
import 'package:skystream/common/net/net_providers.dart'
    show clearanceHeadersProvider, dohResolverProvider;
import 'package:skystream/core/network/clearance/clearance.dart';
import 'package:skystream/core/network/clearance/clearance_solver.dart';
import 'package:skystream/core/network/clearance/clearance_store.dart';
import 'package:skystream/core/network/clearance/site_keys.dart';

/// What the app wires for artwork (plan 1F, task 1F-9): the one resolver, the one
/// disk cache that fetches through sky_net and is the default of every
/// `CachedNetworkImage`, the image memory that follows the device's RAM, and, end
/// to end, a TV that fetches a TMDB poster at the size it draws it.
///
/// A test that builds the cache manager gives it test storage (1F Ruling 6):
/// the platform's starts path_provider, and sqflite where it keeps the records,
/// at once. One test builds the provider's own manager on the platform's
/// storage, on purpose, in a zone of its own. Each container leaves the manager
/// it built as `CachedNetworkImageProvider.defaultCacheManager`, as the app's
/// container would while the app runs, so a test that relies on the default
/// sets its own.
void main() {
  // The image cache is the binding's, and `configureArtworkMemory` resizes it:
  // each test leaves it as Flutter makes it, and empty.
  tearDown(
    () => PaintingBinding.instance.imageCache
      ..clear()
      ..clearLiveImages()
      ..maximumSize = 1000
      ..maximumSizeBytes = 100 << 20,
  );

  group('configureArtworkMemory', () {
    testWidgets('image memory follows the RAM class: 1 GB → the low class\'s '
        'cap plus a 32 MB Skia cap; 3 GB → 96 MB, no cap', (tester) async {
      final calls = _answerSkia(tester);
      final display = tester.view.physicalSize;
      // A TV of the low class: TV-low's cap (plan 3E, N9).
      configureArtworkMemory(_facts(1024), displaySize: display);
      expect(
        [
          PaintingBinding.instance.imageCache.maximumSizeBytes,
          calls.single.arguments,
        ],
        [
          lowClassImageCacheBytes(
            kTvLowImageCacheMb,
            display,
            ceilingMb: imageCacheMbForRam(1024),
          ),
          32 << 20,
        ],
      );
      configureArtworkMemory(_facts(3072), displaySize: display);
      expect(
        [PaintingBinding.instance.imageCache.maximumSizeBytes, calls.length],
        [96 << 20, 1],
      );
      // A phone of the low class: the low class's cap.
      configureArtworkMemory(_facts(1024, tv: false), displaySize: display);
      expect(
        [
          PaintingBinding.instance.imageCache.maximumSizeBytes,
          calls.last.arguments,
        ],
        [
          lowClassImageCacheBytes(
            kLowClassImageCacheMb,
            display,
            ceilingMb: imageCacheMbForRam(1024),
          ),
          32 << 20,
        ],
      );
    });

    // The cap stays in the engine until another figure comes, and a stand-in for
    // facts that are late is of the low class (Phase 1's handoff).
    testWidgets('a device that was taken for low and is not gets the engine\'s '
        'own figure for Skia back, twelve screens; one that is low, or never '
        'was, does not', (tester) async {
      final calls = _answerSkia(tester);
      const display = Size(1080, 2400);
      final cases = {
        'low, then 3 GB': (_facts(1024), _facts(3072), display),
        'low, then 3 GB, no display yet': (
          _facts(1024),
          _facts(3072),
          Size.zero,
        ),
        'low, then low': (_facts(1024), _facts(2048), display),
        '3 GB, then 4 GB': (_facts(3072), _facts(4096), display),
        'nothing before, 3 GB': (null, _facts(3072), display),
      };
      final sent = <String, List<Object?>>{};
      for (final MapEntry(:key, value: (before, now, size)) in cases.entries) {
        calls.clear();
        configureArtworkMemory(now, displaySize: size, before: before);
        sent[key] = [for (final call in calls) call.arguments];
      }
      expect(sent, {
        'low, then 3 GB': [1080 * 2400 * 12 * 4],
        'low, then 3 GB, no display yet': [32 << 20],
        'low, then low': [32 << 20],
        '3 GB, then 4 GB': <Object?>[],
        'nothing before, 3 GB': <Object?>[],
      });
    });

    // The RAM class picks the image cache's rule and caps Skia: the low class's
    // cap on the display, bounded by its RAM, or a 24th of the RAM above it. The
    // OEM's low-RAM flag makes a device low whatever its RAM, and the class is
    // 2,048 MB or less. The cache holds 300 entries on every device.
    testWidgets('the class caps Skia and picks the cache\'s rule: the OEM\'s '
        'flag caps a 4 GB device, 2,048 MB is low and 2,049 MB is not', (
      tester,
    ) async {
      final calls = _answerSkia(tester);
      final cache = PaintingBinding.instance.imageCache;
      final display = tester.view.physicalSize;
      final cases = {
        'flagged, 4 GB': _facts(4096, osLowRamFlag: true),
        '2,048 MB': _facts(2048),
        '2,049 MB': _facts(2049),
        '2,048 MB, a phone': _facts(2048, tv: false),
      };
      final seen = <String, List<Object?>>{};
      for (final MapEntry(:key, :value) in cases.entries) {
        calls.clear();
        configureArtworkMemory(value, displaySize: display);
        seen[key] = [
          cache.maximumSizeBytes >> 20,
          cache.maximumSize,
          [for (final call in calls) call.arguments],
        ];
      }
      // A TV of the low class has TV-low's cap, a phone the low class's
      // (plan 3E, N9).
      expect(seen, {
        'flagged, 4 GB': [
          lowClassImageCacheBytes(
                kTvLowImageCacheMb,
                display,
                ceilingMb: imageCacheMbForRam(4096),
              ) >>
              20,
          300,
          [32 << 20],
        ],
        '2,048 MB': [
          lowClassImageCacheBytes(
                kTvLowImageCacheMb,
                display,
                ceilingMb: imageCacheMbForRam(2048),
              ) >>
              20,
          300,
          [32 << 20],
        ],
        '2,049 MB': [85, 300, <Object?>[]],
        '2,048 MB, a phone': [
          lowClassImageCacheBytes(
                kLowClassImageCacheMb,
                display,
                ceilingMb: imageCacheMbForRam(2048),
              ) >>
              20,
          300,
          [32 << 20],
        ],
      });
    });
  });

  // The low class's cap (plan 3B, Ruling 3B-21): one figure at 1080p, scaled to
  // the display's pixels above 1080p's in integers, bounded by today's RAM
  // share, and never below one backdrop decoded across the display. These pass
  // their own caps and ceilings (Ruling 3B-22), so they hold whatever figure the
  // device round sets.
  test('backdropFloorBytes of a 1080p display is 1,962 × 1,103 × 4, and of an '
      'empty one 0', () {
    expect(
      [
        backdropFloorBytes(const Size(1920, 1080)),
        backdropFloorBytes(Size.zero),
        backdropFloorBytes(const Size(1920, 0)),
      ],
      [1962 * 1103 * 4, 0, 0],
    );
  });

  test(
    'lowClassImageCacheBytes keeps the cap at 1080p and below, and scales it '
    'by the pixels above',
    () {
      for (final cap in [14, 22]) {
        expect(
          [
            lowClassImageCacheBytes(cap, const Size(1280, 720), ceilingMb: 96),
            lowClassImageCacheBytes(cap, const Size(1920, 1080), ceilingMb: 96),
            lowClassImageCacheBytes(cap, const Size(3840, 2160), ceilingMb: 96),
          ],
          [cap << 20, cap << 20, 4 * (cap << 20)],
          reason: '$cap MB',
        );
      }
    },
  );

  // 1440p has 16/9 of 1080p's pixels: 26,097,891 bytes, where a double rounded
  // reads 26,097,892 and whole megabytes 25 MiB. A desktop at a fractional
  // scale reports 2,559.6 × 1,439.4, which the ruling rounds to 2,560 ×
  // 1,439 pixels (the 3B-10 review's M2): truncated, 2,559 × 1,439 would read
  // 10,188 bytes less.
  test('the scaling is exact in integers at a ratio that is not whole, and a '
      'fractional size is rounded', () {
    expect(
      lowClassImageCacheBytes(14, const Size(2560, 1440), ceilingMb: 96),
      (14 << 20) * 3686400 ~/ 2073600,
    );
    expect(
      lowClassImageCacheBytes(14, const Size(2559.6, 1439.4), ceilingMb: 96),
      (14 << 20) * (2560 * 1439) ~/ 2073600,
    );
  });

  // At a cap of 9 the floor wins, 2,436 px across either way up; at 14 the cap
  // scales by the phone's 2,592,000 pixels.
  test("a phone's cap is the same either way up", () {
    for (final cap in [9, 14, 22]) {
      expect(
        lowClassImageCacheBytes(cap, const Size(1080, 2400), ceilingMb: 96),
        lowClassImageCacheBytes(cap, const Size(2400, 1080), ceilingMb: 96),
        reason: '$cap MB',
      );
    }
    expect(
      lowClassImageCacheBytes(14, const Size(1080, 2400), ceilingMb: 96),
      (14 << 20) * 2592000 ~/ 2073600,
    );
  });

  // A figure of 24 at 4K scales to 96 MiB, more than a 2 GB device's 85 today.
  test("the scaled cap never passes today's RAM share", () {
    expect(
      lowClassImageCacheBytes(24, const Size(3840, 2160), ceilingMb: 85),
      85 << 20,
    );
  });

  // Its backdrop, 5,312 × 2,988 × 4, is 60.5 MiB: more than the scaled cap, 24
  // MiB, and more than a 1 GB device's bound, 42 MiB.
  test('the floor wins on an ultrawide display, over the scaled cap and over '
      'the RAM bound', () {
    const ultrawide = Size(5120, 1080);
    expect(
      [
        lowClassImageCacheBytes(9, ultrawide, ceilingMb: 96),
        lowClassImageCacheBytes(9, ultrawide, ceilingMb: 42),
      ],
      [backdropFloorBytes(ultrawide), backdropFloorBytes(ultrawide)],
    );
  });

  // A cap of 9 and the clamp's lowest ceiling, 32: at 4K the floor is above the
  // ceiling, and on the ultrawide above the scaled cap too.
  test('the cap is never below a backdrop decoded across the display', () {
    for (final size in const [
      Size(1920, 1080),
      Size.zero,
      Size(1920, 0),
      Size(1280, 720),
      Size(3840, 2160),
      Size(2560, 1440),
      Size(1080, 2400),
      Size(2400, 1080),
      Size(5120, 1080),
    ]) {
      expect(
        lowClassImageCacheBytes(9, size, ceilingMb: 32),
        greaterThanOrEqualTo(backdropFloorBytes(size)),
        reason: '$size',
      );
    }
  });

  test('an empty display size leaves the cap at its figure', () {
    expect(lowClassImageCacheBytes(14, Size.zero, ceilingMb: 96), 14 << 20);
  });

  // Any figure of 9 MB or more holds one: 8,656,344 bytes.
  test('kLowClassImageCacheMb holds a 1080p backdrop', () {
    expect(
      kLowClassImageCacheMb << 20,
      greaterThanOrEqualTo(backdropFloorBytes(const Size(1920, 1080))),
    );
  });

  // At 4K a 1 GB device's figure is its RAM bound, 42 MiB, for any cap of 11 or
  // more (Ruling 3B-34, N6): a wiring that passes another ceiling, or none,
  // reads more. Above the low class the display changes nothing, 8K's included,
  // where one backdrop would be 132 MiB. The low class's cap is TV-low's on a
  // TV, kTvLowImageCacheMb, and kLowClassImageCacheMb on any other device (plan
  // 3E, N9).
  testWidgets(
    'configureArtworkMemory gives the low class '
    "lowClassImageCacheBytes(its cap, displaySize, ceilingMb: "
    'imageCacheMbForRam(totalRamMb)), a TV\'s kTvLowImageCacheMb and any '
    "other device's kLowClassImageCacheMb, and the others a 24th of the RAM",
    (tester) async {
      _answerSkia(tester);
      final view = tester.view.physicalSize;
      const uhd = Size(3840, 2160);
      int low(Size display, int totalRamMb, {bool tv = true}) =>
          lowClassImageCacheBytes(
            tv ? kTvLowImageCacheMb : kLowClassImageCacheMb,
            display,
            ceilingMb: imageCacheMbForRam(totalRamMb),
          );
      final cases = {
        '1 GB, the test view': (_facts(1024), view, low(view, 1024)),
        '2,048 MB, the test view': (_facts(2048), view, low(view, 2048)),
        'flagged 4 GB, the test view': (
          _facts(4096, osLowRamFlag: true),
          view,
          low(view, 4096),
        ),
        '1 GB at 4K': (_facts(1024), uhd, low(uhd, 1024)),
        '1 GB phone, the test view': (
          _facts(1024, tv: false),
          view,
          low(view, 1024, tv: false),
        ),
        '1 GB phone at 4K': (
          _facts(1024, tv: false),
          uhd,
          low(uhd, 1024, tv: false),
        ),
        '2,049 MB at 4K': (_facts(2049), uhd, 85 << 20),
        '16 GB at 4K': (_facts(16384), uhd, 96 << 20),
        '2,049 MB at 8K': (_facts(2049), const Size(7680, 4320), 85 << 20),
      };
      final seen = <String, int>{};
      for (final MapEntry(:key, value: (facts, display, _)) in cases.entries) {
        configureArtworkMemory(facts, displaySize: display);
        seen[key] = PaintingBinding.instance.imageCache.maximumSizeBytes;
      }
      expect(seen, {
        for (final MapEntry(:key, value: (_, _, bytes)) in cases.entries)
          key: bytes,
      });
    },
  );

  group('the providers', () {
    test('one resolver and one cache manager for the app; the manager is the '
        'CachedNetworkImage default', () {
      final container = ProviderContainer(
        overrides: [
          dohResolverProvider.overrideWithValue(
            DohResolver(),
          ), // no saved DoH settings to load
          skyImageCacheManagerProvider.overrideWith(
            (ref) => buildSkyImageCacheManager(
              ref, // test storage (1F Ruling 6)
              repo: NonStoringObjectProvider(),
              fileSystem: MemoryCacheSystem(),
            ),
          ),
        ],
      );
      addTearDown(container.dispose);
      final cache = container.read(skyImageCacheManagerProvider);
      expect(
        [
          container.read(artworkUrlResolverProvider),
          identical(cache, container.read(skyImageCacheManagerProvider)),
          CachedNetworkImageProvider.defaultCacheManager,
        ],
        [isA<TmdbArtworkUrlResolver>(), true, same(cache)],
      );
    });

    // The kit compares resolvers with `identical`, and tells everything below
    // the scope that the resolver changed when it is another object.
    test('the resolver is the one const instance, in every container', () {
      final first = ProviderContainer();
      final second = ProviderContainer();
      addTearDown(first.dispose);
      addTearDown(second.dispose);
      final resolver = first.read(artworkUrlResolverProvider);
      expect(
        [
          identical(resolver, second.read(artworkUrlResolverProvider)),
          identical(resolver, const TmdbArtworkUrlResolver()),
        ],
        [true, true],
      );
    });

    test(
      'both providers are keep-alive: with nobody listening they stay built',
      () async {
        final container = _app();
        container
          ..read(artworkUrlResolverProvider)
          ..read(skyImageCacheManagerProvider);
        // An auto-dispose provider that nobody listens to is let go here.
        await container.pump();
        expect(
          [
            container.read(artworkUrlResolverProvider.exists),
            container.read(skyImageCacheManagerProvider.exists),
          ],
          [true, true],
        );
      },
    );

    // The settings screen changes the DoH resolver in place (`apply`), and the
    // manager holds the default cache and the loads in flight: it reads the
    // resolver once, and a resolver that is built again does not rebuild it.
    test('the manager reads the DoH resolver and is not built again when '
        'the resolver is', () {
      var resolvers = 0;
      final container = ProviderContainer(
        overrides: [
          dohResolverProvider.overrideWith((ref) {
            resolvers++;
            final resolver = DohResolver();
            ref.onDispose(resolver.close);
            return resolver;
          }),
          _storage(),
        ],
      );
      addTearDown(container.dispose);
      final first = container.read(skyImageCacheManagerProvider);
      container
        ..invalidate(dohResolverProvider)
        ..read(dohResolverProvider);
      expect(
        [
          resolvers,
          identical(first, container.read(skyImageCacheManagerProvider)),
        ],
        [2, true],
      );
    });

    test('disposing the container disposes the manager, and leaves it the '
        'default, as the app\'s container lives as long as the app', () {
      final repo = _ClosingRepo();
      final container = _app(repo: repo);
      final cache = container.read(skyImageCacheManagerProvider);
      expect(repo.closed, 0);
      container.dispose();
      expect(
        [repo.closed, CachedNetworkImageProvider.defaultCacheManager],
        [1, same(cache)],
      );
    });

    test('the manager keeps its records and files in the storage it is '
        'given', () {
      final repo = NonStoringObjectProvider();
      final files = MemoryCacheSystem();
      final config = _app(
        repo: repo,
        fileSystem: files,
      ).read(skyImageCacheManagerProvider).config;
      expect(
        [config.repo, config.fileSystem],
        [
          // The records are the ones it is given, as they are (1F Ruling 43).
          same(repo),
          same(files),
        ],
      );
    });

    // The provider's own body is the one thing that every other test goes round
    // (1F Ruling 6): it passes neither a repository nor a file system, so the
    // app gets the platform's, as v2 had. Here it is built as it is, with the
    // platform's temporary and application support directories made folders of
    // the test's. Where the records are sqflite's (Android, iOS, macOS) there is
    // no plugin to open them here, and the library leaves that failure with
    // nobody to take it: a zone takes it, and the test notes what it takes.
    // Where the records are a JSON file (Linux, Windows) there is nothing that
    // can fail, and the test says so: no error is taken. The container is built
    // and disposed in that zone, so that what disposing the manager does to
    // records that never opened (`db!.close()`) is taken there too, and the
    // test ends with a manager over test storage as the default, in place of the
    // platform's over a folder that is gone. An error of the provider's own build
    // is not an error of the zone: a completer of the test's own zone brings it
    // out, and it fails the test. (An error of the zone's body would go to the
    // zone's handler instead, and whoever awaited the body would wait for ever.)
    test('the provider itself leaves the storage to the platform, as v2 had '
        'it: the files in libCachedImageData of the temporary directory', () async {
      final root = Directory.systemTemp.createTempSync('artwork_providers');
      final temporary = Directory(p.join(root.path, 'tmp'))..createSync();
      final support = Directory(p.join(root.path, 'support'))..createSync();
      const channel = MethodChannel('plugins.flutter.io/path_provider');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(
        channel,
        (call) async => switch (call.method) {
          'getTemporaryDirectory' => temporary.path,
          'getApplicationSupportDirectory' => support.path,
          _ => null,
        },
      );
      addTearDown(() {
        messenger.setMockMethodCallHandler(channel, null);
        root.deleteSync(recursive: true);
      });
      final doh = DohResolver();
      addTearDown(doh.close);
      final taken = <Object>[];
      void guarded(void Function() body) =>
          runZonedGuarded(body, (error, stack) => taken.add(error));
      final container = ProviderContainer(
        overrides: [dohResolverProvider.overrideWithValue(doh)],
      );
      final built = Completer<SkyImageCacheManager>();
      guarded(() {
        try {
          built.complete(container.read(skyImageCacheManagerProvider));
        } catch (error, stack) {
          built.completeError(error, stack);
        }
      });
      final cache = await built.future;
      // Not the platform's manager over the folder that this test deletes.
      addTearDown(
        () => setDefaultArtworkCacheManager(
          SkyImageCacheManager.storedIn(
            repo: NonStoringObjectProvider(),
            fileSystem: MemoryCacheSystem(),
            fileService: cache.config.fileService,
          ),
        ),
      );
      // The platform's records fail to open in the zone, if they are going to.
      await pumpEventQueue();
      // What v2 built: `Config` on the default cache's key, with nothing else of
      // storage given.
      final v2 = Config(
        DefaultCacheManager.key,
        fileService: cache.config.fileService,
      );
      final folder = p.dirname(
        (await cache.config.fileSystem.createFile('probe')).path,
      );
      final records = cache.config.repo;
      expect(
        [records.runtimeType, folder],
        [v2.repo.runtimeType, p.join(temporary.path, 'libCachedImageData')],
      );
      guarded(container.dispose);
      await pumpEventQueue();
      // A JSON file has nothing to fail at; sqflite has no plugin here.
      if (records is JsonCacheInfoRepository) expect(taken, isEmpty);
    });
  });

  // The client the provider's manager fetches through, over real sockets: a
  // loopback server answers, and a stand-in for the DoH resolver sends every name
  // there. What the client is built from shows in what the server receives.
  group('the manager the provider builds fetches through the artwork client', () {
    const agent = 'Mozilla/5.0 (the browser that solved the check)';
    late TestHttpServer server;
    late _NamesToLoopback doh;
    late ProviderContainer container;
    late FileService files;

    /// How many hidden pages a bot check has opened: a check starts with one.
    var pagesOpened = 0;

    setUp(() async {
      // flutter_test answers every HttpClient's request with a 400 and opens no
      // connection, once its binding is up.
      final mocked = HttpOverrides.current;
      HttpOverrides.global = null;
      addTearDown(() => HttpOverrides.global = mocked);
      server = await TestHttpServer.start();
      addTearDown(server.close);
      server
        ..route('/ok', (request) async {
          request.response.write('ok');
          await request.response.close();
        })
        ..route('/drop', (request) async {
          // Hangs up with no answer, as a connection that is reset does.
          (await request.response.detachSocket(writeHeaders: false)).destroy();
        });
      final keys = SiteKeys.parse(
        File('assets/clearance/public_suffix_list.dat').readAsStringSync(),
      );
      final store = ClearanceStore();
      pagesOpened = 0;
      Clearance.instance.debugUse(
        store: store,
        siteKeys: keys,
        solver: ClearanceSolver(
          store: store,
          siteKeys: keys,
          openPage: () async {
            pagesOpened++;
            throw StateError('there is no browser here');
          },
        ),
      );
      store.recordSolve(
        'img.example',
        cookies: [
          const StoredCookie(
            name: 'cf_clearance',
            value: 'v1',
            domain: '.img.example',
          ),
        ],
        agent: agent,
        url: 'https://img.example/',
      );
      doh = _NamesToLoopback();
      container = _app(doh: doh);
      files = container.read(skyImageCacheManagerProvider).config.fileService;
    });

    /// The URL of [path] on [host], a name that [doh] sends to the server.
    String at(String host, String path) => Uri(
      scheme: 'http',
      host: host,
      port: server.base.port,
      path: path,
    ).toString();

    /// Fetches [url] and reads its body to the end, which frees the connection.
    Future<void> fetch(String url) async =>
        (await files.get(url)).content.drain<void>();

    test('a host name is looked up through the app\'s DoH resolver, and a '
        'site with no clearance gets the browser\'s user agent', () async {
      await fetch(at('other.example', '/ok'));
      expect(doh.asked, ['other.example']);
      expect(
        server.requests.single.headers,
        allOf(
          containsPair('host', 'other.example:${server.base.port}'),
          containsPair('user-agent', kDefaultBrowserUserAgent),
        ),
      );
    });

    test('the headers come from clearanceHeadersProvider: an override of it '
        'reaches the request', () async {
      final decorated = _app(
        doh: doh,
        overrides: [
          clearanceHeadersProvider.overrideWithValue(
            (uri, headers) => {...headers, 'x-test': '1'},
          ),
        ],
      );
      final decoratedFiles = decorated
          .read(skyImageCacheManagerProvider)
          .config
          .fileService;
      await (await decoratedFiles.get(at('other.example', '/ok'))).content
          .drain<void>();
      expect(server.requests.single.headers, containsPair('x-test', '1'));
    });

    test('a site that earned a clearance sends it: the cookie, and the agent '
        'that earned it', () async {
      await fetch(at('img.example', '/ok'));
      expect(
        server.requests.single.headers,
        containsPair('cookie', 'cf_clearance=v1'),
      );
      expect(server.requests.single.headers, containsPair('user-agent', agent));
    });

    // An image that meets a bot check gets the check's page, as a failure. A
    // check of its own would open hidden pages, or the check sheet, for a
    // picture.
    test('a bot check is an answer like any other: its page comes back as a '
        '403 after one request, and no check is started', () async {
      server.route('/check', (request) async {
        request.response
          ..statusCode = HttpStatus.forbidden
          ..headers.set('cf-mitigated', 'challenge')
          ..write('<html><title>Just a moment...</title></html>');
        await request.response.close();
      });
      final answer = await files.get(at('other.example', '/check'));
      await answer.content.drain<void>();
      expect(
        [answer.statusCode, server.requests.length, pagesOpened],
        [403, 1, 0],
      );
    });

    test('a dropped connection is tried once more, not twice', () async {
      await expectLater(
        files.get(at('img.example', '/drop')),
        throwsA(isA<DioException>()),
      );
      expect([for (final r in server.requests) r.path], ['/drop', '/drop']);
    });

    test('disposing the container closes the client: a request after that '
        'fails, and no server hears it', () async {
      container.dispose();
      await expectLater(files.get(at('img.example', '/ok')), throwsA(anything));
      expect(server.requests, isEmpty);
    });

    // As `skyDioProvider`'s client is: the requests still on it fail, and no
    // socket outlives the container.
    test('disposing the container ends a request that is on its way: the '
        'client is closed by force', () async {
      server.route('/hang', (request) => Completer<void>().future);
      final pending = files.get(at('img.example', '/hang'));
      for (var i = 0; i < 200 && server.requests.isEmpty; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
      expect(server.requests, hasLength(1));
      container.dispose();
      await expectLater(
        pending.timeout(const Duration(seconds: 5)),
        throwsA(isA<DioException>()),
      );
    });
  });

  testWidgets('end to end on TV: a w780 TMDB poster is fetched at w342 and '
      'decoded at 224 px', (tester) async {
    // Answers every request with a PNG of that size.
    final adapter = _PngAdapter(await _png(tester, 342, 513));
    final cache = SkyImageCacheManager.storedIn(
      repo: NonStoringObjectProvider(),
      fileSystem: MemoryCacheSystem(),
      fileService: SkyImageFileService(dio: Dio()..httpClientAdapter = adapter),
    );
    // Two statements: a cascade on a class name reaches its Type, not its
    // statics (1F Ruling 14).
    ArtworkDecodeAudit.recording = true;
    ArtworkDecodeAudit.clear();
    addTearDown(() => ArtworkDecodeAudit.recording = false);
    applyPreset(tester, FormFactorPreset.tv); // 960 × 540 dp at DPR 2
    // The Center: a route lays its page out at the window, and a fixed artwork
    // forced to that size reports it (1F Ruling 15).
    await tester.pumpWidget(
      MaterialApp(
        theme: NfTheme.build(device: DeviceClass.tv),
        home: NfArtworkScope(
          resolver: const TmdbArtworkUrlResolver(),
          cacheManager: cache,
          child: const Center(
            child: NfArtwork(
              url: 'https://image.tmdb.org/t/p/w780/p.png',
              kind: ArtworkKind.poster,
              width: 112,
              height: 168,
            ),
          ),
        ),
      ),
    );
    for (var i = 0; i < 20 && ArtworkDecodeAudit.records.isEmpty; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      // Not a bare pump(): dio starts a request with `Future(...)`, which is a
      // timer of no length, and the request reaches the adapter only once fake
      // time has run it.
      await tester.pump(Duration.zero);
    }
    expect(
      adapter.seen.single.uri.toString(),
      'https://image.tmdb.org/t/p/w342/p.png',
    );
    final rec = ArtworkDecodeAudit.records.single;
    expect([rec.decoded.width, rec.excess <= 1.05], [224, true]);
    // The cache store schedules a clean-up run for 10 s after its first
    // look-up. Letting it run leaves no timer pending when the test ends.
    await tester.pump(const Duration(seconds: 10));
  });
}

/// A TV with [mb] of RAM, or a phone when [tv] is false.
DeviceFacts _facts(int mb, {bool osLowRamFlag = false, bool tv = true}) =>
    DeviceFacts(
      isTv: tv,
      isDesktopOs: false,
      osLowRamFlag: osLowRamFlag,
      is32BitUserland: true,
      totalRamMb: mb,
    );

/// Answers the calls that go to Skia's channel, notes each one in the list it
/// returns, and takes the answer away when the test ends: the binding does not
/// reset a mock handler.
List<MethodCall> _answerSkia(WidgetTester tester) {
  final calls = <MethodCall>[];
  final messenger = tester.binding.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(SystemChannels.skia, (call) async {
    calls.add(call);
    return null;
  });
  addTearDown(
    () => messenger.setMockMethodCallHandler(SystemChannels.skia, null),
  );
  return calls;
}

/// The cache manager provider over test storage (1F Ruling 6): a repository
/// that keeps nothing and files in memory, unless [repo] or [fileSystem] say
/// otherwise.
Override _storage({CacheInfoRepository? repo, FileSystem? fileSystem}) =>
    skyImageCacheManagerProvider.overrideWith(
      (ref) => buildSkyImageCacheManager(
        ref,
        repo: repo ?? NonStoringObjectProvider(),
        fileSystem: fileSystem ?? MemoryCacheSystem(),
      ),
    );

/// A container with the cache manager over test storage and [doh] as the app's
/// DoH resolver, disposed when the test ends.
ProviderContainer _app({
  DohResolver? doh,
  CacheInfoRepository? repo,
  FileSystem? fileSystem,
  List<Override> overrides = const [],
}) {
  final resolver = doh ?? DohResolver();
  addTearDown(resolver.close);
  final container = ProviderContainer(
    overrides: [
      dohResolverProvider.overrideWithValue(resolver),
      _storage(repo: repo, fileSystem: fileSystem),
      ...overrides,
    ],
  );
  addTearDown(container.dispose);
  return container;
}

/// The bytes of a PNG [width] by [height] pixels. The engine's work never
/// completes in the fake zone that a widget test runs in, so it is done in
/// `runAsync`, before the test pumps.
Future<Uint8List> _png(WidgetTester tester, int width, int height) async {
  final bytes = await tester.runAsync(() async {
    final image = await createTestImage(
      width: width,
      height: height,
      cache: false,
    );
    try {
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      return data!.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
    } finally {
      image.dispose();
    }
  });
  return bytes!;
}

/// A client adapter that answers every request with the same PNG, and records
/// the requests it was given.
class _PngAdapter implements HttpClientAdapter {
  _PngAdapter(this.png);

  /// The body of every answer.
  final Uint8List png;
  final seen = <RequestOptions>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    seen.add(options);
    return ResponseBody(
      Stream.value(png),
      200,
      headers: {
        'content-type': ['image/png'],
        'cache-control': ['max-age=86400'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

/// A repository that keeps nothing, and notes each time it is closed.
class _ClosingRepo extends NonStoringObjectProvider {
  int closed = 0;

  @override
  Future<bool> close() {
    closed++;
    return super.close();
  }
}

/// A DoH resolver that is on and answers every name with the loopback address,
/// and notes the names it was asked for.
class _NamesToLoopback extends DohResolver {
  _NamesToLoopback() : super(transport: Dio());

  final asked = <String>[];

  @override
  Future<void> get ready => Future<void>.value();

  @override
  bool get enabled => true;

  @override
  Future<String?> resolve(String host) async {
    asked.add(host);
    return '127.0.0.1';
  }
}
