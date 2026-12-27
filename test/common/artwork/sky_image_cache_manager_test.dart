import 'dart:async' show Completer, TimeoutException, Timer;
import 'dart:convert' show utf8;
import 'dart:io';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:clock/clock.dart';
import 'package:dio/dio.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter/services.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart' show setDefaultArtworkCacheManager;
import 'package:path/path.dart' as p;
import 'package:sky_net/sky_net.dart'
    show ClearanceGate, createSkyDio, kDefaultBrowserUserAgent;
import 'package:skystream/common/artwork/sky_image_cache_manager.dart';
import 'package:skystream/common/artwork/whole_file_system.dart';
import 'package:skystream/common/net/app_clearance_hook.dart';
import 'package:skystream/core/network/clearance/clearance.dart';
import 'package:skystream/core/network/clearance/clearance_solver.dart';
import 'package:skystream/core/network/clearance/clearance_store.dart';
import 'package:skystream/core/network/clearance/site_keys.dart';

/// The artwork cache (plan 1F, task 1F-8): one disk cache on v2's key, 2,000
/// objects for 30 days, that fetches through sky_net's `Dio` and takes the
/// clearance of each image's site along.
///
/// Posters from a site behind a bot check. Cloudflare answers an image request
/// that carries no clearance with its check page, so the poster never shows:
/// on 2026-10-11 the posters that four plugins list all came back as a 403
/// check page to a request made as the image cache makes them. The clearance a
/// plugin's own request earned for the site goes with its images too, as it
/// goes with the player's stream requests. Those cases moved here from the test
/// of v2's `clearance_images.dart`, with the cache they covered replaced by
/// this one. The sites are `*.example` hosts that say their role: the one that
/// holds a clearance, another that holds none, one that answers only its own
/// pages.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final keys = SiteKeys.parse(
    File('assets/clearance/public_suffix_list.dat').readAsStringSync(),
  );
  const agent = 'Mozilla/5.0 (the browser that solved the check)';
  const clearance = StoredCookie(
    name: 'cf_clearance',
    value: 'v1',
    domain: '.cleared.example',
    secure: true,
  );
  const url = 'https://img.example/a.jpg';

  /// What every request asks for, as dart:io did by itself.
  const packs = {'accept-encoding': 'gzip'};
  late DateTime time;
  late ClearanceStore store;
  late _Adapter adapter;
  late SkyImageFileService images;

  setUp(() {
    time = DateTime(2026, 10, 11, 12);
    store = ClearanceStore(clock: () => time);
    Clearance.instance.debugUse(
      store: store,
      siteKeys: keys,
      solver: ClearanceSolver(store: store, siteKeys: keys),
    );
    adapter = _Adapter();
    images = SkyImageFileService(
      dio: Dio()..httpClientAdapter = adapter,
      decorateHeaders: Clearance.instance.withClearance,
    );
  });

  /// A cache manager over [service], keeping nothing on disk: its records go
  /// nowhere and its files stay in memory.
  SkyImageCacheManager cacheOver(FileService service) =>
      SkyImageCacheManager.storedIn(
        repo: NonStoringObjectProvider(),
        fileSystem: MemoryCacheSystem(),
        fileService: service,
      );

  /// What [response] carries as its body.
  Future<List<int>> bodyOf(FileServiceResponse response) =>
      response.content.expand((chunk) => chunk).toList();

  test('one cache on v2\'s key, 2,000 objects for 30 days, fetched through '
      'sky_net, installed for every CachedNetworkImage', () {
    final cache = cacheOver(images);
    // Not read first: the default builds a cache on the device's storage, and
    // each test file has an isolate of its own anyway.
    setDefaultArtworkCacheManager(cache);
    expect(
      [
        cache.config.cacheKey,
        cache.config.maxNrOfCacheObjects,
        cache.config.stalePeriod,
      ],
      ['libCachedImageData', 2000, const Duration(days: 30)],
    );
    expect(
      [
        cache.config.fileService,
        cache,
        CachedNetworkImageProvider.defaultCacheManager,
      ],
      [same(images), isA<ImageCacheManager>(), same(cache)],
    );
  });

  // The one image client's config (1F Ruling 29, as amended). Every image waits
  // for one of six fetch slots that all hosts share, so a dead host has to cost
  // little: with one retry and a 15 s receive timeout, both a host that cannot
  // be reached and one that accepts the connection and says nothing cost about
  // 31 s per image. With sky_net's default receive timeout of 30 s, the silent
  // one would cost about 61 s.
  test('the image client\'s config: the browser\'s user agent, one retry, a '
      '15 s wait for an answer, and no coalescing', () {
    expect(
      [
        artworkHttpConfig.userAgent,
        artworkHttpConfig.retry.maxRetries,
        artworkHttpConfig.receiveTimeout,
        artworkHttpConfig.coalesce,
      ],
      [kDefaultBrowserUserAgent, 1, const Duration(seconds: 15), false],
    );
  });

  test('the response maps as v2\'s did: status, body, validity, ETag and '
      'extension; failures pass through', () async {
    final r = await images.get(
      'https://img.example/a.jpg',
      headers: const {'Accept': 'image/*'},
    );
    expect(
      [
        r.statusCode,
        await r.content.expand((b) => b).toList(),
        r.eTag,
        r.fileExtension,
        adapter.seen.single.responseType,
      ],
      [
        200,
        [1, 2, 3],
        '"v1"',
        '.jpg',
        ResponseType.stream,
      ],
    );
    expect(r.validTill.difference(DateTime.now()).inHours, closeTo(24, 1));
    adapter.status = 404;
    expect(
      (await images.get('https://img.example/missing.jpg')).statusCode,
      404,
    );
    expect(images.concurrentFetches, 6);
  });

  group('the headers of the answer, as package:http gives them', () {
    // HttpGetResponse looks a header up by the lower-case name that
    // package:http gives it, and reads a repeated header as one value.
    final noon = DateTime.utc(2026, 10, 11, 12);
    Future<FileServiceResponse> getAtNoon() =>
        withClock(Clock.fixed(noon), () => images.get(url));

    test('a name in any case is found', () async {
      adapter.headers = {
        'Cache-Control': ['max-age=3600'],
        'ETag': ['"v2"'],
        'Content-Type': ['image/png'],
      };
      final r = await getAtNoon();
      expect(
        [r.validTill, r.eTag, r.fileExtension],
        [DateTime.utc(2026, 10, 11, 13), '"v2"', '.png'],
      );
    });

    test(
      'a header sent more than once is one value, joined with commas',
      () async {
        adapter.headers = {
          'cache-control': ['public', 'max-age=3600'],
        };
        final r = await getAtNoon();
        expect(r.validTill, DateTime.utc(2026, 10, 11, 13));
      },
    );

    test('with no cache-control a file is good for a week, as the library '
        'has it', () async {
      adapter.headers = {
        'content-type': ['image/jpeg'],
      };
      final r = await getAtNoon();
      expect(r.validTill, DateTime.utc(2026, 10, 18, 12));
    });

    test('the content length is the header\'s, when it is a length', () async {
      Future<int?> lengthWith(Map<String, List<String>> headers) async {
        adapter.headers = headers;
        return (await images.get(url)).contentLength;
      }

      expect(
        [
          await lengthWith({
            'Content-Length': ['3'],
          }),
          await lengthWith({
            'content-length': ['0'],
          }),
          await lengthWith({
            'content-type': ['image/jpeg'],
          }),
          await lengthWith({
            'content-length': ['not a number'],
          }),
          await lengthWith({
            'content-length': ['-1'],
          }),
        ],
        [3, 0, null, null, null],
      );
    });
  });

  group('what goes wrong comes out as the cache manager reads it', () {
    test('every status is an answer, one request each, and through the cache '
        'manager a 403 and a 404 fail the load with their status', () async {
      const statuses = [304, 403, 404, 429, 500, 503];
      for (final status in statuses) {
        adapter.status = status;
        expect((await images.get(url)).statusCode, status);
      }
      expect(adapter.seen, hasLength(statuses.length));
      final cache = cacheOver(images);
      for (final status in [403, 404]) {
        adapter.status = status;
        await expectLater(
          cache.getFileStream(url),
          emitsInOrder([
            emitsError(
              isA<HttpExceptionWithStatus>().having(
                (e) => e.statusCode,
                'statusCode',
                status,
              ),
            ),
            emitsDone,
          ]),
          reason: '$status',
        );
      }
    });

    test('a client error comes out of get, and out of the cache manager\'s '
        'stream, so that the artwork shows its failed placeholder', () async {
      final timeout = DioException.connectionTimeout(
        timeout: const Duration(seconds: 15),
        requestOptions: RequestOptions(path: url),
      );
      // A host that did not answer is left alone for a minute (1F Ruling 32), so
      // each of the three asks a file service of its own.
      SkyImageFileService fresh() =>
          SkyImageFileService(dio: Dio()..httpClientAdapter = adapter);
      adapter.failure = timeout;
      await expectLater(
        images.get(url),
        throwsA(
          isA<DioException>().having(
            (e) => e.type,
            'type',
            DioExceptionType.connectionTimeout,
          ),
        ),
      );
      await expectLater(
        cacheOver(fresh()).getFileStream(url),
        emitsInOrder([
          emitsError(
            isA<DioException>().having(
              (e) => e.type,
              'type',
              DioExceptionType.connectionTimeout,
            ),
          ),
          emitsDone,
        ]),
      );
      // Whatever the adapter fails with, dio hands on as its own exception.
      adapter.failure = const SocketException('Connection refused');
      await expectLater(
        fresh().get(url),
        throwsA(
          isA<DioException>()
              .having((e) => e.type, 'type', DioExceptionType.unknown)
              .having((e) => e.error, 'error', isA<SocketException>()),
        ),
      );
    });

    test('a download that works ends in the file: its bytes, its extension, '
        'a day\'s validity', () async {
      final cache = cacheOver(images);
      final info = await withClock(
        Clock.fixed(DateTime.utc(2026, 10, 11, 12)),
        () => cache.getFileStream(url).single,
      ) as FileInfo;
      expect(
        [
          await info.file.readAsBytes(),
          p.extension(info.file.path),
          info.source,
          info.validTill,
        ],
        [
          [1, 2, 3],
          '.jpg',
          FileSource.Online,
          DateTime.utc(2026, 10, 12, 12),
        ],
      );
    });
  });

  // A body that is not an image never stays in the disk cache (1F Ruling 36). A
  // captive portal, a hotlink block or a check page can answer 200 with a web
  // page, which the cache would save as the image and the decoder would refuse
  // for ever. The file service fails it, so the cache stores nothing, and a copy
  // it already has stays.
  group('a 200 answer that is a web page where an image was expected', () {
    const page = '<html><title>Just a moment...</title></html>';

    test('fails as an HttpExceptionWithStatus with its own status, and says a '
        'page came where an image was expected', () async {
      adapter
        ..body = utf8.encode(page)
        ..headers = {
          'content-type': ['text/html; charset=utf-8'],
        };
      await expectLater(
        images.get(url),
        throwsA(
          isA<HttpExceptionWithStatus>()
              .having((e) => e.statusCode, 'statusCode', 200)
              .having((e) => e.uri, 'uri', Uri.parse(url))
              .having(
                (e) => e.message,
                'message',
                allOf(contains('page'), contains('image')),
              ),
        ),
      );
      expect(adapter.seen, hasLength(1));
    });

    test('is a page by its content type\'s start, in any case; any other type '
        'passes, a missing one and a generic one included', () async {
      Future<String> kindOf(Map<String, List<String>> headers) async {
        adapter.headers = headers;
        try {
          return 'answer ${(await images.get(url)).statusCode}';
        } on HttpExceptionWithStatus catch (e) {
          return 'page ${e.statusCode}';
        }
      }

      for (final type in [
        'text/html',
        'text/html; charset=UTF-8',
        'Text/HTML;charset=utf-8',
      ]) {
        expect(
          await kindOf({
            'content-type': [type],
          }),
          'page 200',
          reason: type,
        );
      }
      // Some image servers send no type, or a generic one.
      for (final headers in <Map<String, List<String>>>[
        {},
        {
          'content-type': ['application/octet-stream'],
        },
        {
          'content-type': ['binary/octet-stream'],
        },
        {
          'content-type': ['image/jpeg'],
        },
        {
          'content-type': ['image/webp'],
        },
        {
          'content-type': ['text/plain'],
        },
      ]) {
        expect(await kindOf(headers), 'answer 200', reason: '$headers');
      }
    });

    test('is only a 200: any other status is still the answer it is', () async {
      adapter.headers = {
        'content-type': ['text/html'],
      };
      for (final status in [304, 403, 404, 503]) {
        adapter.status = status;
        expect((await images.get(url)).statusCode, status, reason: '$status');
      }
    });

    test('stores nothing in the cache, neither a record nor a file, and the '
        'stream ends in the error', () async {
      final records = _RecordingRepository();
      final cache = SkyImageCacheManager.storedIn(
        repo: records,
        fileSystem: MemoryCacheSystem(),
        fileService: images,
      );
      adapter.headers = {
        'content-type': ['text/html'],
      };
      await expectLater(
        cache.getFileStream(url),
        emitsInOrder([
          emitsError(
            isA<HttpExceptionWithStatus>().having(
              (e) => e.statusCode,
              'statusCode',
              200,
            ),
          ),
          emitsDone,
        ]),
      );
      expect(records.stored, isEmpty);
      // Not vacuous: the same cache records an image that it is given.
      adapter.headers = {
        'content-type': ['image/jpeg'],
      };
      await cache.getFileStream(url).drain<void>();
      expect(records.stored, [url]);
    });
  });

  group('image requests carry the site\'s clearance and never start a '
      'check', () {
    Future<Map<String, dynamic>> sent(
      String url, [
      Map<String, String>? headers,
    ]) async {
      await images.get(url, headers: headers);
      return adapter.seen.last.headers;
    }

    void solve(List<StoredCookie> cookies, {String site = 'cleared.example'}) =>
        store.recordSolve(
          site,
          cookies: cookies,
          agent: agent,
          url: 'https://w1.$site/',
        );

    test('an image from a cleared site carries its clearance', () async {
      solve([clearance]);
      expect(
        await sent('https://w1.cleared.example/wp-content/uploads/a.jpg'),
        {'Cookie': 'cf_clearance=v1', 'User-Agent': agent, ...packs},
      );
    });

    test('an image from another site carries nothing', () async {
      solve([clearance]);
      expect(await sent('https://other.example/poster.jpg'), packs);
      expect(await sent('https://images.example/poster/w500/a.jpg'), packs);
    });

    test('only the cookies whose domain and path cover the image', () async {
      solve([
        clearance,
        const StoredCookie(
          name: 'host',
          value: 'h',
          domain: 'www.cleared.example',
        ),
        const StoredCookie(
          name: 'account',
          value: 'a',
          domain: '.cleared.example',
          path: '/account',
        ),
      ]);
      expect(
        (await sent('https://w1.cleared.example/wp-content/a.jpg'))['Cookie'],
        'cf_clearance=v1',
      );
    });

    test('the caller\'s headers go along, its cookies merged', () async {
      solve([clearance]);
      expect(
        await sent('https://w1.cleared.example/a.jpg', {
          'Accept': 'image/*',
          'cookie': 'own=1; cf_clearance=old',
        }),
        {
          'Accept': 'image/*',
          'Cookie': 'own=1; cf_clearance=v1',
          'User-Agent': agent,
          ...packs,
        },
      );
    });

    // As the site's own requests: a clearance can hold longer than the store
    // counts it fresh, and while a plugin's search still gets through with it,
    // the posters it lists should too.
    test('an image carries the clearance for as long as the site\'s requests '
        'do', () async {
      solve([clearance]);
      time = time.add(const Duration(hours: 1));
      expect(
        (await sent('https://w1.cleared.example/a.jpg'))['Cookie'],
        'cf_clearance=v1',
      );
    });

    // Its requests go through a page, but a plain one still carries the
    // clearance; an image may be let through where a search isn't.
    test('a site that answers only its own pages still gets it', () async {
      solve([
        const StoredCookie(
          name: 'cf_clearance',
          value: 'v1',
          domain: '.browser-only.example',
          secure: true,
        ),
      ], site: 'browser-only.example');
      store.markBrowserOnly('browser-only.example');
      expect(
        (await sent('https://w1.browser-only.example/a.jpg'))['Cookie'],
        'cf_clearance=v1',
      );
    });

    test('a challenge answer comes back as a failure, after exactly one '
        'request', () async {
      adapter
        ..status = 403
        ..headers = {
          'cf-mitigated': ['challenge'],
        };
      expect(
        [
          (await images.get('https://w1.checked.example/a.jpg')).statusCode,
          adapter.seen.length,
        ],
        [403, 1],
      );
    });

    // The client the app gives it has a default agent of its own, and the
    // clearance holds only under the agent that solved the check.
    test('the solving agent replaces the client\'s own, and another site '
        'keeps it', () async {
      solve([clearance]);
      final own = SkyImageFileService(
        dio: Dio(BaseOptions(headers: {'User-Agent': 'the app'}))
          ..httpClientAdapter = adapter,
        decorateHeaders: Clearance.instance.withClearance,
      );
      await own.get('https://w1.cleared.example/a.jpg');
      await own.get('https://other.example/poster.jpg');
      expect(
        [for (final o in adapter.seen) o.headers['User-Agent']],
        [agent, 'the app'],
      );
    });

    // The client the app builds for its images, `createSkyDio(artworkHttpConfig)`
    // with the adapter swapped in, retries a failed connection once. An answer
    // is no failure, whatever its status, so it goes through as exactly one
    // request, and nothing shares the downloads of one image.
    test(
      'through the app\'s image client, a bot-check page and a status worth a '
      'retry are one request each, and two downloads of one image are two',
      () async {
        final service = SkyImageFileService(
          dio: createSkyDio(artworkHttpConfig)..httpClientAdapter = adapter,
          decorateHeaders: Clearance.instance.withClearance,
        );
        solve([clearance]);
        adapter
          ..status = 403
          ..headers = {
            'cf-mitigated': ['challenge'],
          };
        expect(
          (await service.get('https://w1.cleared.example/a.jpg')).statusCode,
          403,
        );
        adapter
          ..status = 503
          ..headers = {
            'retry-after': ['1'],
          };
        expect((await service.get(url)).statusCode, 503);
        expect(adapter.seen, hasLength(2));
        adapter
          ..status = 200
          ..headers = {
            'content-type': ['image/jpeg'],
          };
        final both = await Future.wait([service.get(url), service.get(url)]);
        expect(adapter.seen, hasLength(4));
        expect(await Future.wait(both.map(bodyOf)), [
          [1, 2, 3],
          [1, 2, 3],
        ]);
      },
    );

    // The decorator only attaches. A client with a clearance gate would hold an
    // image request for the hook and could open a hidden page, or the check
    // sheet, for a picture, so the file service takes no such client.
    test('a client with a clearance gate is refused, since an image never '
        'starts a check', () {
      final gated = createSkyDio(
        artworkHttpConfig,
        clearance: const AppClearanceHook(),
      );
      // Not vacuous: this client does have the gate, and the app's own has none.
      expect(gated.interceptors.whereType<ClearanceGate>(), hasLength(1));
      expect(
        createSkyDio(artworkHttpConfig).interceptors.whereType<ClearanceGate>(),
        isEmpty,
      );
      expect(
        () => SkyImageFileService(dio: gated),
        throwsA(
          isA<AssertionError>().having(
            (e) => e.message,
            'message',
            contains('never starts a bot check'),
          ),
        ),
      );
      // The cache manager makes its file service from the client it is given.
      expect(
        () => SkyImageCacheManager(
          dio: gated,
          repo: NonStoringObjectProvider(),
          fileSystem: MemoryCacheSystem(),
        ),
        throwsA(isA<AssertionError>()),
      );
    });
  });

  group('the headers go out as the decorator leaves them', () {
    test('it is given the URL and the caller\'s headers, and what it gives '
        'back goes out; a URL with no host is sent as it is', () async {
      final asked = <(String, Map<String, String>)>[];
      final decorated = SkyImageFileService(
        dio: Dio()..httpClientAdapter = adapter,
        decorateHeaders: (uri, headers) {
          asked.add((uri.toString(), headers));
          return {...headers, 'X-Decorated': 'yes'};
        },
      );
      const accept = {'Accept': 'image/*'};
      await decorated.get(url, headers: accept);
      await decorated.get('posters/a.jpg', headers: accept);
      expect(asked, [(url, accept)]);
      expect(
        [
          for (final o in adapter.seen)
            [o.uri.toString(), o.headers['Accept'], o.headers['X-Decorated']],
        ],
        [
          [url, 'image/*', 'yes'],
          ['posters/a.jpg', 'image/*', null],
        ],
      );
    });

    test(
      'with no decorator the caller\'s headers go out as they are',
      () async {
        final plain = SkyImageFileService(
          dio: Dio()..httpClientAdapter = adapter,
        );
        await plain.get(url, headers: const {'Accept': 'image/*'});
        await plain.get(url);
        expect(
          [for (final o in adapter.seen) Map<String, dynamic>.of(o.headers)],
          [
            {'Accept': 'image/*', ...packs},
            packs,
          ],
        );
      },
    );
  });

  // `getFileStream` is the library's own. A reader that takes the first file and
  // cancels, as NfArtworkImage does, leaves the refresh going: an override that
  // is an `async*` generator would stop it with the reader. The records are a
  // real JSON file, so that the stale copy, its ETag and its validity stay
  // between the calls.
  group('a stale file shows at once, and its refresh goes on after the reader '
      'has taken it and cancelled', () {
    late Directory folder;
    late SkyImageCacheManager cache;

    setUp(() {
      folder = Directory.systemTemp.createTempSync('sky_image_refresh');
      cache = SkyImageCacheManager.storedIn(
        repo: JsonCacheInfoRepository.withFile(
          File(p.join(folder.path, 'images.json')),
        ),
        fileSystem: MemoryCacheSystem(),
        fileService: images,
      );
    });

    tearDown(() async {
      // The records are written behind the reads: the last write finishes before
      // the folder goes, and the folder goes whatever the test left.
      try {
        await cache.dispose();
      } finally {
        folder.deleteSync(recursive: true);
      }
    });

    /// Downloads [url] as an image that is stale at once, `no-cache`, and has
    /// the ETag "v1".
    Future<FileInfo> downloadStale() async {
      adapter.headers = {
        'content-type': ['image/jpeg'],
        'cache-control': ['no-cache'],
        'etag': ['"v1"'],
      };
      return await cache.getFileStream(url).single as FileInfo;
    }

    /// Reads the stale copy as NfArtworkImage does: the first file, and then the
    /// subscription is cancelled.
    Future<void> takeTheFirstFile() async {
      final first = await cache.getFileStream(url).first as FileInfo;
      expect(
        [first.source, first.validTill.isBefore(DateTime.now())],
        [FileSource.Cache, true],
      );
    }

    /// The first thing [look] finds, asked every 10 ms for up to two seconds, or
    /// null.
    Future<T?> eventually<T>(Future<T?> Function() look) async {
      for (var i = 0; i < 200; i++) {
        final found = await look();
        if (found != null) return found;
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
      return null;
    }

    test('a changed image replaces the file, and the refresh asks with the '
        'ETag', () async {
      await downloadStale();
      const changed = [4, 5, 6];
      adapter
        ..body = changed
        ..headers = {
          'content-type': ['image/jpeg'],
          'cache-control': ['max-age=86400'],
          'etag': ['"v2"'],
        };
      await takeTheFirstFile();

      final replaced = await eventually<List<int>>(() async {
        try {
          final info = await cache.getFileFromCache(url);
          final bytes = await info?.file.readAsBytes();
          return bytes != null && bytes.firstOrNull == changed.first
              ? bytes
              : null;
        } on FileSystemException {
          // The old file went as the new one came.
          return null;
        }
      });
      expect(replaced, changed, reason: 'the refresh never replaced the file');
      expect(
        [for (final o in adapter.seen) o.headers['If-None-Match']],
        [null, '"v1"'],
      );
    });

    test('an image that has not changed answers 304, and the refresh keeps '
        'the file and extends its validity', () async {
      final downloaded = await downloadStale();
      // A 304 has no body. It gives the validity again, an hour from now.
      adapter
        ..status = 304
        ..headers = {
          'cache-control': ['max-age=3600'],
          'etag': ['"v1"'],
        };
      await takeTheFirstFile();

      final extended = await eventually<FileInfo>(() async {
        final info = await cache.getFileFromCache(url);
        final fresh = DateTime.now().add(const Duration(minutes: 30));
        return info != null && info.validTill.isAfter(fresh) ? info : null;
      });
      expect(
        extended,
        isNotNull,
        reason: 'the 304 never extended the validity',
      );
      // An hour from now, as the answer's `max-age=3600` says, and not the
      // library's own week, which an answer whose headers were dropped would give.
      final inAnHourAndAHalf = DateTime.now().add(const Duration(minutes: 90));
      expect(
        extended!.validTill.isBefore(inAnHourAndAHalf),
        isTrue,
        reason: 'the validity is ${extended.validTill}, not the answer\'s hour',
      );
      // The file is the one downloaded, with its bytes; a 304 saved none.
      expect(
        [extended.file.path, await extended.file.readAsBytes()],
        [
          downloaded.file.path,
          [1, 2, 3],
        ],
      );
      expect(
        [for (final o in adapter.seen) o.headers['If-None-Match']],
        [null, '"v1"'],
      );
    });

    // A check page that answers 200 must not replace a good file: the refresh
    // fails, and the cache keeps the picture it has (1F Ruling 36).
    test('a refresh that gets a web page keeps the file it has', () async {
      final downloaded = await downloadStale();
      adapter
        ..body = utf8.encode('<html>Just a moment...</html>')
        ..headers = {
          'content-type': ['text/html'],
          'cache-control': ['max-age=86400'],
        };
      // The whole stream: the stale file, and then the refresh, which fails and
      // leaves the stream with nothing more.
      final responses = await cache.getFileStream(url).toList();
      expect(
        [for (final r in responses) r is FileInfo ? r.source : r],
        [FileSource.Cache],
      );
      expect(adapter.seen, hasLength(2)); // the refresh was asked for
      final kept = await cache.getFileFromCache(url);
      expect(
        [
          kept!.file.path,
          await kept.file.readAsBytes(),
          kept.validTill.isBefore(DateTime.now()),
        ],
        [
          downloaded.file.path,
          [1, 2, 3],
          true,
        ],
      );
    });
  });

  group('where the cache keeps its records and files', () {
    late Directory root;
    late Directory temp; // the platform's temporary directory
    const channel = MethodChannel('plugins.flutter.io/path_provider');

    setUpAll(() {
      root = Directory.systemTemp.createTempSync('sky_image_cache');
      temp = Directory(p.join(root.path, 'tmp'))..createSync();
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
            channel,
            (call) async =>
                call.method == 'getTemporaryDirectory' ? temp.path : null,
          );
    });

    tearDownAll(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
      if (root.existsSync()) root.deleteSync(recursive: true);
    });

    /// The folder [config]'s files go to, once its file system is ready.
    Future<String> folderOf(Config config) async =>
        p.dirname((await config.fileSystem.createFile('probe')).path);

    test('the default constructor builds the cache of its arguments: the '
        'client, the decorator, and the repository and file system it is '
        'given', () async {
      final repo = NonStoringObjectProvider();
      final fileSystem = MemoryCacheSystem();
      final cache = SkyImageCacheManager(
        dio: Dio()..httpClientAdapter = adapter,
        decorateHeaders: (uri, headers) => {...headers, 'X-Via': uri.host},
        repo: repo,
        fileSystem: fileSystem,
      );
      expect(
        [
          cache.config.cacheKey,
          cache.config.maxNrOfCacheObjects,
          cache.config.stalePeriod,
          cache.config.repo,
          cache.config.fileSystem,
          cache.config.fileService,
          cache,
        ],
        [
          'libCachedImageData',
          2000,
          const Duration(days: 30),
          // The records are the ones it is given, as they are.
          same(repo),
          same(fileSystem),
          isA<SkyImageFileService>(),
          isA<ImageCacheManager>(),
        ],
      );
      // The service is the one over the client and the decorator it was given.
      await cache.config.fileService.get(url);
      expect(adapter.seen.single.headers['X-Via'], 'img.example');
      expect(cache.config.fileService.concurrentFetches, 6);
    });

    test('what is left out is the platform\'s, as v2 had it: its records '
        'where the library puts them and its files in libCachedImageData of '
        'the temporary directory, the folder Settings clears', () async {
      // What v2 built: `Config` on the default cache's key, with nothing else
      // of storage given.
      final v2 = Config(DefaultCacheManager.key, fileService: images);
      final v2Folder = await folderOf(v2);
      expect(v2Folder, p.join(temp.path, 'libCachedImageData'));

      final givenRepo = NonStoringObjectProvider();
      final givenFiles = MemoryCacheSystem();
      final cases = <(String, CacheInfoRepository?, FileSystem?)>[
        ('neither', null, null),
        ('only a repository', givenRepo, null),
        ('only a file system', null, givenFiles),
        ('both', givenRepo, givenFiles),
      ];
      for (final (name, repo, fileSystem) in cases) {
        final config = SkyImageCacheManager.configFor(
          images,
          repo: repo,
          fileSystem: fileSystem,
        );
        expect(
          [
            config.cacheKey,
            config.maxNrOfCacheObjects,
            config.stalePeriod,
            config.fileService,
          ],
          ['libCachedImageData', 2000, const Duration(days: 30), same(images)],
          reason: name,
        );
        // What is given is kept as it is, and what is left out is the
        // platform's: its records with nothing round them, and its files so that
        // none is left of a download that broke off.
        if (repo == null) {
          expect(config.repo.runtimeType, v2.repo.runtimeType, reason: name);
        } else {
          expect(config.repo, same(repo), reason: name);
        }
        if (fileSystem == null) {
          expect(await folderOf(config), v2Folder, reason: name);
          expect(config.fileSystem, isA<WholeFileSystem>(), reason: name);
        } else {
          expect(config.fileSystem, same(fileSystem), reason: name);
        }
      }
    });
  });

  // Spec §5.8 says "about 500 MB or 2,000 files, 30 days" (1F Ruling 34). The
  // library bounds a cache by its object count alone, and its sqflite repository
  // offers for eviction only objects untouched for a day, 100 to a run. The byte
  // bound is the trim's (1F Ruling 43): one call reads the records once, works
  // out the oldest objects beyond 500 MB, and takes each out through the
  // library only if its record is still the one it read. It keeps nothing from
  // one call to the next, and the library's clean-up is the library's own. The
  // cache is a real one, over a JSON file of records and files in memory.
  group('the disk cache keeps about 500 MB, as well as 2,000 objects', () {
    const megabyte = 1024 * 1024;
    late Directory folder;
    late _SpyRepository records;
    late MemoryCacheSystem files;
    late SkyImageCacheManager cache;

    setUp(() async {
      folder = Directory.systemTemp.createTempSync('sky_image_bound');
      records = _SpyRepository(File(p.join(folder.path, 'images.json')));
      files = MemoryCacheSystem();
      cache = SkyImageCacheManager.storedIn(
        repo: records,
        fileSystem: files,
        fileService: SkyImageFileService(dio: Dio()),
      );
      // The cache opens its records as it is made: this waits until that open
      // is done, and holds no connection of its own.
      await records.openCompleter!.future;
    });

    tearDown(() async {
      try {
        await cache.dispose();
      } finally {
        folder.deleteSync(recursive: true);
      }
    });

    String urlOf(String name) => 'https://img.example/$name.jpg';

    /// Puts [name] in the cache as the library leaves a download: its file, and
    /// its record, [megabytes] long (or [bytes]; of no recorded length when both
    /// are null) and touched [hours] before now. It gives the record, with the
    /// id the repository numbered it with.
    Future<CacheObject> put(
      String name, {
      required int hours,
      int? megabytes,
      int? bytes,
    }) async {
      await (await files.createFile('$name.jpg')).writeAsBytes([1]);
      return records.insert(
        CacheObject(
          urlOf(name),
          relativePath: '$name.jpg',
          validTill: DateTime.utc(2100),
          length: bytes ?? (megabytes == null ? null : megabytes * megabyte),
          touched: DateTime.now().subtract(Duration(hours: hours)),
        ),
        setTouchedToNow: false,
      );
    }

    /// The files that the records name, sorted.
    Future<List<String>> paths() async =>
        [for (final o in await records.all()) o.relativePath]..sort();

    /// Whether each of [relativePaths] is a file in the cache's folder.
    Future<List<bool>> onDisk(List<String> relativePaths) async => [
      for (final path in relativePaths)
        await (await files.createFile(path)).exists(),
    ];

    test('the bound is 500 MB, beside 2,000 objects and 30 days', () {
      expect(
        [
          SkyImageCacheManager.maxBytes,
          SkyImageCacheManager.maxObjects,
          SkyImageCacheManager.stalePeriod,
        ],
        [500 * 1024 * 1024, 2000, const Duration(days: 30)],
      );
    });

    test('objects beyond 500 MB go, the oldest touched first, files and '
        'records, and the trim gives how many went', () async {
      // Newest to oldest: p1 and p2, 400 MB, fit. p3 passes 500 MB, and it and
      // everything older goes. They are put in out of that order, so that the
      // ids the repository numbers them with do not follow it.
      final ids = <String, int?>{};
      for (final (name, hours, megabytes) in [
        ('p3', 3, 200),
        ('p1', 1, 200),
        ('p5', 5, 50),
        ('p2', 2, 200),
        ('p4', 4, 100),
      ]) {
        ids[name] = (await put(name, hours: hours, megabytes: megabytes)).id;
      }
      // The cache hands p5 out first, on a clock that keeps it the oldest: the
      // library then holds it in its memory too.
      await withClock(
        Clock.fixed(DateTime.now().subtract(const Duration(hours: 6))),
        () => cache.getFileFromCache(urlOf('p5')),
      );
      expect(await cache.getFileFromMemory(urlOf('p5')), isNotNull);
      expect(await cache.trimToByteBound(), 3);
      expect(records.removed, [ids['p5'], ids['p4'], ids['p3']]);
      // The memory entry went with the file and the record.
      expect(await cache.getFileFromMemory(urlOf('p5')), isNull);
      expect(await paths(), ['p1.jpg', 'p2.jpg']);
      expect(await onDisk(['p1.jpg', 'p2.jpg', 'p3.jpg', 'p4.jpg', 'p5.jpg']), [
        true,
        true,
        false,
        false,
        false,
      ]);
    });

    test('exactly 500 MB takes nothing out, and one byte more takes out the '
        'oldest', () async {
      await put('p1', hours: 1, megabytes: 250);
      await put('p2', hours: 2, megabytes: 250);
      expect(await cache.trimToByteBound(), 0);
      expect(await paths(), ['p1.jpg', 'p2.jpg']);
      await put('p0', hours: 0, bytes: 1);
      expect(await cache.trimToByteBound(), 1);
      expect(await paths(), ['p0.jpg', 'p1.jpg']);
      expect(await onDisk(['p0.jpg', 'p1.jpg', 'p2.jpg']), [true, true, false]);
    });

    test('a length that was never recorded counts as nothing', () async {
      // 300 MB, no length, 200 MB: exactly the bound. Were an unknown length
      // worth a byte, the oldest would be over it.
      await put('p1', hours: 1, megabytes: 300);
      await put('p2', hours: 2);
      await put('p3', hours: 3, megabytes: 200);
      expect(await cache.trimToByteBound(), 0);
      // One byte more: p3 passes the bound, and p4, of no length and older
      // still, goes with it.
      await put('p4', hours: 4);
      await put('p0', hours: 0, bytes: 1);
      expect(await cache.trimToByteBound(), 2);
      expect(await paths(), ['p0.jpg', 'p1.jpg', 'p2.jpg']);
    });

    test('an object with no touched time is the oldest', () async {
      // Touched just now, but the records give it with no time: it goes first,
      // and the older one stays.
      await put('p1', hours: 1, megabytes: 300);
      await put('p0', hours: 0, megabytes: 300);
      records.withNoTouchedTime.add(urlOf('p0'));
      expect(await cache.trimToByteBound(), 1);
      expect(await paths(), ['p1.jpg']);
      expect(await onDisk(['p0.jpg', 'p1.jpg']), [false, true]);
    });

    // The library writes the record of an object it reads from the records to
    // hand out, touched now. An object used after the trim read the records is
    // no longer one of the oldest, and stays.
    test('an object that the cache hands out after the records were read '
        'stays, with its file and its record', () async {
      await put('p1', hours: 1, megabytes: 300);
      await put('p2', hours: 2, megabytes: 300);
      await put('p3', hours: 3, megabytes: 300);
      // Beyond the bound: p3 and p2, the oldest first. p2 is asked for once
      // the read has its answer, before anything is taken out.
      records.afterRead = () async {
        expect(await cache.getFileFromCache(urlOf('p2')), isNotNull);
      };
      expect(await cache.trimToByteBound(), 1);
      expect(await paths(), ['p1.jpg', 'p2.jpg']);
      expect(await onDisk(['p1.jpg', 'p2.jpg', 'p3.jpg']), [true, true, false]);
    });

    // The reviewer's sequence (1F re-review of Ruling 40): a plan kept the ids
    // it had read, Settings' Clear cache emptied the records, the repository
    // numbered the new records from 1 again, and the plan took them out.
    test('the records are read, the cache is cleared and four new files are '
        'cached: after the trim all four records and files stay', () async {
      await put('old1', hours: 1, megabytes: 200);
      await put('old2', hours: 2, megabytes: 200);
      await put('old3', hours: 3, megabytes: 200);
      await put('old4', hours: 4, megabytes: 100); // old4 and old3 are beyond
      records.afterRead = () async {
        await cache.emptyCache(); // Settings › Clear cache
        for (var i = 1; i <= 4; i++) {
          await cache.putFile(
            urlOf('new$i'),
            Uint8List.fromList([i]),
            fileExtension: 'jpg',
          );
        }
      };
      expect(await cache.trimToByteBound(), 0);
      final left = (await records.all())
        ..sort((a, b) => a.id!.compareTo(b.id!));
      // The new records have the ids that old1 to old4 had when they were read.
      expect(
        [for (final o in left) '${o.id} ${o.key}'],
        [for (var i = 1; i <= 4; i++) '$i ${urlOf('new$i')}'],
      );
      expect(await onDisk([for (final o in left) o.relativePath]), [
        true,
        true,
        true,
        true,
      ]);
    });

    test('a record made again for its key after the records were read, with a '
        'new id, stays', () async {
      await put('p1', hours: 1, megabytes: 300);
      final read = await put('p2', hours: 2, megabytes: 300);
      await put('p3', hours: 3, megabytes: 300);
      // Beyond the bound: p3 and p2. Once the read has its answer, p2 is taken
      // out and cached again: a new record, with a new id and a new file. It is
      // touched no later than the record that was read, so that only its id
      // tells it apart.
      records.afterRead = () async {
        await cache.removeFile(urlOf('p2'));
        await withClock(
          Clock.fixed(DateTime.now().subtract(const Duration(hours: 5))),
          () => cache.putFile(
            urlOf('p2'),
            Uint8List.fromList([2]),
            fileExtension: 'jpg',
          ),
        );
      };
      expect(await cache.trimToByteBound(), 1);
      final again = (await records.all()).singleWhere(
        (o) => o.key == urlOf('p2'),
      );
      expect(again.id, isNot(read.id));
      expect(
        again.touched!.isAfter(read.touched!),
        isFalse,
        reason: 'not vacuous: the touched time alone would not keep it',
      );
      expect(await paths(), ['p1.jpg', again.relativePath]..sort());
      expect(await onDisk([again.relativePath, 'p3.jpg']), [true, false]);
    });

    test('the trim reads all the records once a call, and the library\'s own '
        'clean-up never does', () async {
      // The library arms its clean-up at a look-up of the records, which the
      // trim's removals make too, and arms none while one is armed: each runs
      // at once here.
      cache.store.cleanupRunMinInterval = Duration.zero;
      await put('p1', hours: 1, megabytes: 300);
      await put('p2', hours: 2, megabytes: 300);
      expect(await cache.trimToByteBound(), 1);
      expect(await cache.trimToByteBound(), 0);
      expect(records.reads, 2);
      // The library's clean-up, armed by a look-up, takes out an object
      // untouched for more than 30 days without that read.
      await put('old', hours: 31 * 24, megabytes: 1);
      expect(await cache.getFileFromCache(urlOf('p1')), isNotNull);
      for (var i = 0; i < 200 && (await paths()).contains('old.jpg'); i++) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
      expect(await paths(), ['p1.jpg'], reason: 'the clean-up never ran');
      expect(records.reads, 2);
    });

    // An idle task yields between its steps (spec §5.12): the read is one step,
    // and each removal another. Plan 1G's task passes a hook over its
    // IdleContext, which waits while the scheduler asks it to yield and answers
    // false once the task is cancelled.
    group('beforeEachRemoval', () {
      /// Four objects of 300 MB, 1,200 MB in all, and their ids: p4, p3 and p2
      /// are beyond the bound, p4 the oldest.
      Future<Map<String, int?>> putFour() async => {
        for (var hours = 1; hours <= 4; hours++)
          'p$hours': (await put('p$hours', hours: hours, megabytes: 300)).id,
      };

      test('is awaited before each removal, and not before the read', () async {
        final ids = await putFour();
        final trimmed = await cache.trimToByteBound(
          beforeEachRemoval: () async {
            records.log.add('yield');
            return true;
          },
        );
        expect(trimmed, 3);
        expect(records.log, [
          'read',
          'yield',
          'delete [${ids['p4']}]',
          'yield',
          'delete [${ids['p3']}]',
          'yield',
          'delete [${ids['p2']}]',
        ]);
      });

      test('that answers false stops the trim there: the rest stay, the count '
          'is of what went before, and the records are closed again', () async {
        await putFour();
        var asked = 0;
        final trimmed = await cache.trimToByteBound(
          beforeEachRemoval: () async => ++asked < 2,
        );
        expect([trimmed, asked], [1, 2]);
        expect(await paths(), ['p1.jpg', 'p2.jpg', 'p3.jpg']);
        expect(await onDisk(['p2.jpg', 'p3.jpg', 'p4.jpg']), [
          true,
          true,
          false,
        ]);
        // Only the cache's own open is left.
        expect(records.opens - records.closes, 1);
      });

      test('that waits holds the next removal until it answers', () async {
        await putFour();
        final secondAsked = Completer<void>();
        final answer = Completer<bool>();
        var asked = 0;
        final trim = cache.trimToByteBound(
          beforeEachRemoval: () {
            if (++asked == 1) return Future.value(true);
            if (asked == 2) secondAsked.complete();
            return answer.future;
          },
        );
        await secondAsked.future;
        await pumpEventQueue();
        // p4 is out; p3, the next, waits with the hook.
        expect(await paths(), ['p1.jpg', 'p2.jpg', 'p3.jpg']);
        expect(await onDisk(['p3.jpg']), [true]);
        answer.complete(true);
        expect(await trim, 3);
        expect(await paths(), ['p1.jpg']);
      });

      test('is awaited before the object\'s record is read again: an object '
          'that the cache hands out while it waits stays', () async {
        await putFour();
        var asked = 0;
        final trimmed = await cache.trimToByteBound(
          beforeEachRemoval: () async {
            // Before the second removal, p3's, the cache hands p3 out.
            if (++asked == 2) {
              expect(await cache.getFileFromCache(urlOf('p3')), isNotNull);
            }
            return true;
          },
        );
        expect(trimmed, 2);
        expect(await paths(), ['p1.jpg', 'p3.jpg']);
      });
    });

    // What `Config` builds when it is given no repository: sqflite on Android,
    // iOS and macOS, a JSON file elsewhere. The cache makes that choice itself,
    // in one place, so that the trim can read the records it keeps.
    test(
      'what is left out is the platform\'s, which Config would pick: sqflite '
      'on Android, iOS and macOS, a JSON file elsewhere',
      () {
        for (final (os, sqflite) in [
          ('android', true),
          ('ios', true),
          ('macos', true),
          ('linux', false),
          ('windows', false),
          ('fuchsia', false),
        ]) {
          final repo = SkyImageCacheManager.platformRepository(
            operatingSystem: os,
          );
          expect(
            repo,
            sqflite
                ? isA<CacheObjectProvider>().having(
                    (r) => r.databaseName,
                    'databaseName',
                    'libCachedImageData',
                  )
                : isA<JsonCacheInfoRepository>().having(
                    (r) => r.databaseName,
                    'databaseName',
                    'libCachedImageData',
                  ),
            reason: os,
          );
        }
        // With no platform named it is this one's, as Config has it.
        expect(
          SkyImageCacheManager.platformRepository().runtimeType,
          Config('probe', fileSystem: MemoryCacheSystem()).repo.runtimeType,
        );
      },
    );
  });

  // The cache opens its records when it is made, but on sqflite nothing can be
  // read until that open is done, and plan 1G's idle task may be what makes the
  // cache: a Phase 1 build shows no artwork outside the player. So the trim
  // opens the records itself and closes them again. The repositories count
  // their connections, and only the last close truly closes.
  group('the trim opens the records for itself, and closes them again', () {
    const megabyte = 1024 * 1024;
    late Directory folder;
    late File file;
    late _SpyRepository records;
    late MemoryCacheSystem files;

    setUp(() {
      folder = Directory.systemTemp.createTempSync('sky_image_open');
      file = File(p.join(folder.path, 'images.json'));
      records = _SpyRepository(file)..refuseWhileNotOpen = true;
      files = MemoryCacheSystem();
    });

    tearDown(() => folder.deleteSync(recursive: true));

    /// Leaves three objects of 300 MB on disk, touched 1, 2 and 3 hours ago,
    /// files and records, before any cache reads the records: p3 and p2 are
    /// beyond the bound.
    Future<void> leaveThree() async {
      final earlier = JsonCacheInfoRepository.withFile(file);
      await earlier.open();
      for (var hours = 1; hours <= 3; hours++) {
        await (await files.createFile('p$hours.jpg')).writeAsBytes([1]);
        await earlier.insert(
          CacheObject(
            'https://img.example/p$hours.jpg',
            relativePath: 'p$hours.jpg',
            validTill: DateTime.utc(2100),
            length: 300 * megabyte,
            touched: DateTime.now().subtract(Duration(hours: hours)),
          ),
          setTouchedToNow: false,
        );
      }
      await earlier.close();
    }

    SkyImageCacheManager cacheOverRecords() => SkyImageCacheManager.storedIn(
      repo: records,
      fileSystem: files,
      fileService: SkyImageFileService(dio: Dio()),
    );

    Future<List<String>> paths() async =>
        [for (final o in await records.all()) o.relativePath]..sort();

    test('right after the cache is made, while its open is under way, the '
        'trim waits for that open, and the cache\'s open stays', () async {
      await leaveThree();
      final opening = Completer<void>();
      records.openGate = opening.future;
      final cache = cacheOverRecords(); // its open waits at the gate
      addTearDown(cache.dispose);
      final trim = cache.trimToByteBound();
      await pumpEventQueue();
      expect(records.isOpen, isFalse);
      opening.complete();
      expect(await trim, 2);
      expect(await paths(), ['p1.jpg']);
      expect([records.opens, records.closes, records.isOpen], [2, 1, true]);
    });

    test('over records that nobody has open, the trim opens its own and '
        'leaves them closed, and it is done only once its close is', () async {
      await leaveThree();
      final cache = cacheOverRecords();
      await records.openCompleter!.future;
      await cache.dispose(); // the cache lets its records go
      expect(records.isOpen, isFalse);
      final closing = Completer<void>();
      records.closeGate = closing.future;
      var done = false;
      final trim = cache.trimToByteBound().whenComplete(() => done = true);
      // By the clock: the trim reads files, and a busy computer takes its time.
      final waited = Stopwatch()..start();
      while (records.closes < 2 && waited.elapsed.inSeconds < 10) {
        await Future<void>.delayed(const Duration(milliseconds: 1));
      }
      await pumpEventQueue();
      expect([records.closes, done], [2, false]);
      closing.complete();
      expect(await trim, 2);
      expect(await paths(), ['p1.jpg']);
      expect([records.opens, records.closes, records.isOpen], [2, 2, false]);
    });

    test('over records that the cache has open, the trim leaves them open: '
        'its open and its close balance', () async {
      await leaveThree();
      final cache = cacheOverRecords();
      addTearDown(cache.dispose);
      await records.openCompleter!.future;
      expect([records.opens, records.closes, records.isOpen], [1, 0, true]);
      expect(await cache.trimToByteBound(), 2);
      expect([records.opens, records.closes, records.isOpen], [2, 1, true]);
    });

    test('a trim whose read throws still closes the records', () async {
      await leaveThree();
      final cache = cacheOverRecords();
      addTearDown(cache.dispose);
      await records.openCompleter!.future;
      final failure = StateError('the read failed');
      records.failNextRead = failure;
      await expectLater(cache.trimToByteBound(), throwsA(same(failure)));
      expect([records.opens, records.closes, records.isOpen], [2, 1, true]);
      expect(await paths(), ['p1.jpg', 'p2.jpg', 'p3.jpg']);
    });
  });

  // The library completes an open only when it succeeds, so after an open that
  // failed every later one waits for ever. A trim that never ends would hold
  // plan 1G's one-at-a-time idle queue for the rest of the session, so the trim
  // waits for its records for at most 10 s. On fake time, over records and
  // files kept in memory.
  group('the trim waits at most 10 s for its records to open', () {
    const megabyte = 1024 * 1024;

    /// What [future] comes to once the microtasks of [async] have run.
    T settle<T>(FakeAsync async, Future<T> future) {
      late T value;
      var settled = false;
      future.then<void>((v) {
        value = v;
        settled = true;
      });
      async.flushMicrotasks();
      expect(settled, isTrue, reason: 'it did not settle');
      return value;
    }

    /// Leaves three objects of 300 MB in [files], touched 1, 2 and 3 hours
    /// ago, with their records in a JSON file in memory, and gives the records
    /// over that file: p3 and p2 are beyond the bound. Everything is made on
    /// the fake time of [async], since a future made outside it would answer on
    /// the real one.
    _SpyRepository leaveThree(FakeAsync async, MemoryCacheSystem files) =>
        settle(async, () async {
          final file = await MemoryCacheSystem().createFile('images.json');
          final earlier = JsonCacheInfoRepository.withFile(file);
          await earlier.open();
          for (var hours = 1; hours <= 3; hours++) {
            await (await files.createFile('p$hours.jpg')).writeAsBytes([1]);
            await earlier.insert(
              CacheObject(
                'https://img.example/p$hours.jpg',
                relativePath: 'p$hours.jpg',
                validTill: DateTime.utc(2100),
                length: 300 * megabyte,
                touched: DateTime.now().subtract(Duration(hours: hours)),
              ),
              setTouchedToNow: false,
            );
          }
          await earlier.close();
          return _SpyRepository(file);
        }());

    SkyImageCacheManager cacheOver(
      _SpyRepository records,
      MemoryCacheSystem files,
    ) => SkyImageCacheManager.storedIn(
      repo: records,
      fileSystem: files,
      fileService: SkyImageFileService(dio: Dio()),
    );

    List<bool> onDisk(FakeAsync async, MemoryCacheSystem files) =>
        settle(async, () async {
          return [
            for (var hours = 1; hours <= 3; hours++)
              await (await files.createFile('p$hours.jpg')).exists(),
          ];
        }());

    test('an open that never completes: after 10 s the trim throws a '
        'TimeoutException, having read, removed and closed nothing', () {
      expect(
        SkyImageCacheManager.recordsOpenTimeout,
        const Duration(seconds: 10),
      );
      fakeAsync((async) {
        final files = MemoryCacheSystem();
        final records = leaveThree(async, files)
          ..openGate = Completer<void>().future; // it never completes
        final cache = cacheOver(records, files);
        Object? outcome;
        cache.trimToByteBound().then<void>(
          (removed) => outcome = removed,
          onError: (Object error) => outcome = error,
        );
        async.elapse(const Duration(seconds: 9, milliseconds: 999));
        expect(outcome, isNull, reason: 'the trim gave up before 10 s');
        async.elapse(const Duration(milliseconds: 1));
        expect(outcome, isNotNull, reason: 'the trim has not ended');
        expect(
          outcome,
          isA<TimeoutException>()
              .having(
                (e) => e.duration,
                'duration',
                const Duration(seconds: 10),
              )
              .having(
                (e) => e.message,
                'message',
                contains('records did not open'),
              ),
        );
        // The cache's open and the trim's are both still waiting: nothing was
        // read, nothing taken out, nothing closed.
        expect(
          [records.opens, records.reads, records.closes, records.removed],
          [2, 0, 0, isEmpty],
        );
        expect(onDisk(async, files), [true, true, true]);
      });
    });

    test('an open that completes after 9 s lets the trim run as before', () {
      fakeAsync((async) {
        final files = MemoryCacheSystem();
        final opening = Completer<void>();
        final records = leaveThree(async, files)..openGate = opening.future;
        Timer(const Duration(seconds: 9), opening.complete);
        final cache = cacheOver(records, files);
        Object? outcome;
        cache.trimToByteBound().then<void>(
          (removed) => outcome = removed,
          onError: (Object error) => outcome = error,
        );
        async.elapse(const Duration(seconds: 8, milliseconds: 999));
        expect([outcome, records.reads], [null, 0]);
        async.elapse(const Duration(milliseconds: 1));
        expect(outcome, 2);
        // The 10 s mark goes by, and nothing more happens.
        async.elapse(const Duration(seconds: 2));
        expect(outcome, 2);
        expect([records.opens, records.closes, records.isOpen], [2, 1, true]);
        expect(onDisk(async, files), [true, false, false]);
      });
    });
  });
}

/// A client adapter that answers every request with the body `[1, 2, 3]`, or
/// with none for a 304, and records the requests it was given.
class _Adapter implements HttpClientAdapter {
  final seen = <RequestOptions>[];
  int status = 200;
  Map<String, List<String>> headers = {
    'content-type': ['image/jpeg'],
    'cache-control': ['max-age=86400'],
    'etag': ['"v1"'],
  };

  /// The body of every answer.
  List<int> body = const [1, 2, 3];

  /// What to throw instead of answering, when it is set.
  Object? failure;

  @override
  Future<ResponseBody> fetch(
    RequestOptions o,
    Stream<Uint8List>? requestBody,
    Future<void>? cancel,
  ) async {
    seen.add(o);
    final failure = this.failure;
    if (failure != null) throw failure;
    return ResponseBody(
      // A 304 has no body.
      Stream.value(Uint8List.fromList(status == 304 ? const [] : body)),
      status,
      headers: headers,
    );
  }

  @override
  void close({bool force = false}) {}
}

/// The JSON file of records that the library keeps on Linux and Windows, with
/// what the trim's tests watch and steer: the reads of all the records, the ids
/// it is told to delete, a step that runs once a read of all the records has
/// its answer, keys whose objects it gives with no touched time, and its
/// opening and closing.
class _SpyRepository extends JsonCacheInfoRepository {
  _SpyRepository(super.file) : super.withFile();

  /// How many times `getAllObjects` was called.
  int reads = 0;

  /// The ids that `deleteAll` was given, in order.
  final removed = <int>[];

  /// What happened, in order: `read` for each `getAllObjects`, and `delete`
  /// with the ids for each `deleteAll`.
  final log = <String>[];

  /// Runs once, when the next `getAllObjects` has its answer and before it
  /// gives it: what it does lands between the read and what the reader does
  /// with it.
  Future<void> Function()? afterRead;

  /// The keys whose objects it gives with no touched time. Neither of the
  /// library's repositories gives one, since both store 0 for it, but the
  /// interface allows it.
  final withNoTouchedTime = <String>{};

  /// How many times `open` and `close` were called.
  int opens = 0, closes = 0;

  /// When set, each `open` waits for it before it opens: an open that is
  /// under way, as sqflite's is while its database is being opened.
  Future<void>? openGate;

  /// When set, each `close` waits for it before it closes.
  Future<void>? closeGate;

  /// Whether `getAllObjects` and `get` throw while the records are not open,
  /// as sqflite's do until its open is done (`db!`).
  bool refuseWhileNotOpen = false;

  /// What the next `getAllObjects` throws instead of reading, when it is set.
  Object? failNextRead;

  /// Whether the records are open: a connection is held, and its open is done.
  bool get isOpen =>
      openConnections > 0 && (openCompleter?.isCompleted ?? false);

  @override
  Future<bool> open() async {
    opens++;
    final gate = openGate;
    if (gate != null) await gate;
    return super.open();
  }

  @override
  Future<bool> close() async {
    closes++;
    final gate = closeGate;
    if (gate != null) await gate;
    return super.close();
  }

  @override
  Future<List<CacheObject>> getAllObjects() async {
    reads++;
    log.add('read');
    _refuseWhileNotOpen();
    final failure = failNextRead;
    failNextRead = null;
    if (failure != null) throw failure;
    final answer = [for (final o in await super.getAllObjects()) _given(o)];
    final step = afterRead;
    afterRead = null;
    if (step != null) await step();
    return answer;
  }

  @override
  Future<CacheObject?> get(String key) async {
    _refuseWhileNotOpen();
    final found = await super.get(key);
    return found == null ? null : _given(found);
  }

  @override
  Future<int> deleteAll(Iterable<int> ids) {
    removed.addAll(ids);
    log.add('delete ${ids.toList()}');
    return super.deleteAll(ids);
  }

  void _refuseWhileNotOpen() {
    if (refuseWhileNotOpen && !isOpen) {
      throw StateError('the records are not open');
    }
  }

  /// All the records as they are kept, for the test to read: not a read that
  /// [reads] counts.
  Future<List<CacheObject>> all() => super.getAllObjects();

  CacheObject _given(CacheObject o) => withNoTouchedTime.contains(o.key)
      ? CacheObject(
          o.url,
          key: o.key,
          relativePath: o.relativePath,
          validTill: o.validTill,
          eTag: o.eTag,
          id: o.id,
          length: o.length,
        )
      : o;
}

/// A repository that keeps nothing, and notes the URL of each object the cache
/// stores in it.
class _RecordingRepository extends NonStoringObjectProvider {
  final stored = <String>[];

  @override
  Future<dynamic> updateOrInsert(CacheObject cacheObject) {
    stored.add(cacheObject.url);
    return super.updateOrInsert(cacheObject);
  }

  @override
  Future<CacheObject> insert(
    CacheObject cacheObject, {
    bool setTouchedToNow = true,
  }) {
    stored.add(cacheObject.url);
    return super.insert(cacheObject, setTouchedToNow: setTouchedToNow);
  }
}
