import 'dart:async';
import 'dart:io' as io show Directory, File;
import 'dart:ui' as ui;

import 'package:file/file.dart' show File;
import 'package:file/memory.dart' show MemoryFileSystem;
import 'package:flutter/widgets.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart'
    show
        BaseCacheManager,
        CacheManager,
        Config,
        DownloadProgress,
        FileInfo,
        FileResponse,
        FileService,
        FileServiceResponse,
        FileSource,
        HttpExceptionWithStatus,
        JsonCacheInfoRepository,
        MemoryCacheSystem;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart';
import 'package:nightfall/src/artwork/nf_artwork_image.dart'
    show NfArtworkImage;

import '../support/artwork_fixtures.dart';
import '../support/fake_cache_manager.dart';

// runAsync reports an error its callback's future ends with as a test failure, and returns null
// (flutter_test binding.dart:2304-2319), so the outcome comes back as a value and is thrown outside (1F Ruling 12).
Future<ImageInfo> load(WidgetTester t, ImageProvider p) async {
  final outcome = await t.runAsync(() {
    final done = Completer<Object>();
    p
        .resolve(ImageConfiguration.empty)
        .addListener(
          ImageStreamListener(
            (i, _) {
              if (!done.isCompleted) done.complete(i);
            },
            onError: (e, _) {
              if (!done.isCompleted) done.complete(e);
            },
          ),
        );
    return done.future.timeout(
      const Duration(seconds: 5),
    ); // a load that never ends fails here, not after 10 minutes
  });
  return outcome is ImageInfo ? outcome : throw outcome!;
}

void main() {
  testWidgets(
    'decodes the first file the cache yields (the stale copy), fetched with the given headers',
    (tester) async {
      final stale = await pngFile(tester, 300, 450),
          fresh = await pngFile(tester, 600, 900);
      final cache = FakeArtworkCacheManager(
        files: {
          'https://img.example/a.png': [stale, fresh],
        },
      );
      final info = await load(
        tester,
        NfArtworkImage(
          'https://img.example/a.png',
          cacheManager: cache,
          headers: const {'Referer': 'https://site.example/'},
        ),
      );
      expect(
        [info.image.width, info.image.height, cache.requests.single.headers],
        [
          300,
          450,
          {'Referer': 'https://site.example/'},
        ],
      );
    },
  );
  testWidgets(
    'a missing file is an error, and nothing stays in the image cache',
    (tester) async {
      final provider = NfArtworkImage(
        'https://img.example/missing.png',
        cacheManager: FakeArtworkCacheManager(),
      );
      await expectLater(load(tester, provider), throwsA(anything));
      await tester.pump();
      expect(
        PaintingBinding.instance.imageCache.containsKey(provider),
        isFalse,
      );
    },
  );
  // 1F Ruling 35: the provider is the kit's own, so that app code shows a network
  // image through `NfArtwork` alone. The kit's tests import it from `src/`.
  test('the barrel does not export it', () {
    expect(
      barrelExports().keys.where(
        (path) => path.endsWith('nf_artwork_image.dart'),
      ),
      isEmpty,
    );
  });
  test('keys: equal for the same url, manager and headers, and only then', () {
    final m = FakeArtworkCacheManager();
    expect(
      NfArtworkImage('u', cacheManager: m, headers: const {'a': '1'}),
      NfArtworkImage('u', cacheManager: m, headers: const {'a': '1'}),
    );
    expect(
      [
        NfArtworkImage('u', cacheManager: m) ==
            NfArtworkImage('v', cacheManager: m),
        NfArtworkImage('u', cacheManager: m) ==
            NfArtworkImage('u', cacheManager: FakeArtworkCacheManager()),
      ],
      [false, false],
    );
  });
  testWidgets('the scope is found below it and fails loudly when absent', (
    tester,
  ) async {
    late NfArtworkScope seen;
    await tester.pumpWidget(
      NfArtworkScope(
        resolver: const PassThroughArtworkUrlResolver(),
        cacheManager: FakeArtworkCacheManager(),
        child: Builder(
          builder: (c) {
            seen = NfArtworkScope.of(c);
            return const SizedBox();
          },
        ),
      ),
    );
    expect(seen.resolver, isA<PassThroughArtworkUrlResolver>());
    await tester.pumpWidget(
      Builder(
        builder: (c) {
          NfArtworkScope.of(c);
          return const SizedBox();
        },
      ),
    );
    expect(tester.takeException(), isA<FlutterError>());
  });

  // 1F Ruling 1, the brief's extra test: Flutter's Image stops listening to its
  // stream after the first frame while it is paused, and the image cache drops
  // a live image when its last listener goes, so an animated source must stop
  // in the provider.
  testWidgets('an animated source yields its first frame and no other', (
    tester,
  ) async {
    const url = 'https://img.example/spin.gif';
    final provider = NfArtworkImage(
      url,
      cacheManager: FakeArtworkCacheManager(
        files: {
          url: [await gifFile(tester)],
        },
      ),
    );
    final frames = <ImageInfo>[];
    final listener = ImageStreamListener((info, _) => frames.add(info));
    // The load runs in real time, as `load` does.
    final stream = (await tester.runAsync(
      () async =>
          provider.resolve(ImageConfiguration.empty)..addListener(listener),
    ))!;
    addTearDown(() {
      stream.removeListener(listener);
      for (final frame in frames) {
        frame.dispose();
      }
    });
    // The first frame: real time for the decode and, for a stream that waits for
    // one, frames to bring it out.
    for (var i = 0; i < 80 && frames.isEmpty; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 25)),
      );
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(frames, hasLength(1), reason: 'the first frame');
    // Then 300 ms of real time and 1 s of frames, interleaved: the GIF's second
    // frame is due 100 ms after the first, in frame time, and a multi-frame
    // stream decodes it in real time and shows it on the frame that follows.
    for (var i = 0; i < 10; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 30)),
      );
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(frames, hasLength(1), reason: 'no frame after the first');
  });

  // Beyond the brief: what its tests leave open. The errors a load can end in,
  // what an error report says, what the provider does with the stream and the
  // codec, a load that the image cache lets go of, the key and the scope in more
  // than their brief cases. The test support has its own tests, in
  // test/support/artwork_fixtures_test.dart.

  group('failure', () {
    testWidgets(
      'every way a load fails is an error of its stream, and nothing stays in the image cache',
      (tester) async {
        const url = 'https://img.example/a.png';
        final errors = <String, Object>{};
        for (final MapEntry(key: name, value: manager) in (await failureModes(
          url,
        )).entries) {
          final provider = NfArtworkImage(url, cacheManager: manager);
          Object? error;
          try {
            (await load(tester, provider)).dispose();
          } catch (e) {
            error = e;
          }
          expect(
            error,
            isNotNull,
            reason: '$name is an error and shows no image',
          );
          errors[name] = error!;
          await tester.pump();
          expect(
            PaintingBinding.instance.imageCache.containsKey(provider),
            isFalse,
            reason: '$name stays in the image cache',
          );
        }
        // The cache manager's own error comes through as it is, and a stream
        // that ends with no file says which URL it was for.
        expect(
          errors[_notFound],
          isA<HttpExceptionWithStatus>().having(
            (e) => e.statusCode,
            'statusCode',
            404,
          ),
        );
        expect(
          errors[_noFile],
          isA<FlutterError>().having(
            (e) => e.message,
            'message',
            contains(url),
          ),
        );
      },
    );

    testWidgets('a failed load is asked for again by the next resolve', (
      tester,
    ) async {
      const url = 'https://img.example/later.png';
      final cache = FakeArtworkCacheManager();
      final provider = NfArtworkImage(url, cacheManager: cache);
      await expectLater(load(tester, provider), throwsA(anything));
      await tester.pump();
      // The file turns up in the cache.
      cache.files[url] = [await pngFile(tester, 20, 30)];
      final info = await load(tester, provider);
      expect([info.image.width, cache.requests.length], [20, 2]);
      info.dispose();
    });

    testWidgets(
      'an error report names the url, and the completer is labelled with it',
      (tester) async {
        const url = 'https://img.example/missing.png';
        final provider = NfArtworkImage(
          url,
          cacheManager: FakeArtworkCacheManager(),
        );
        final reported = await realCompleter<FlutterErrorDetails>(tester);
        final handler = FlutterError.onError;
        FlutterError.onError = (details) {
          if (!reported.isCompleted) reported.complete(details);
        };
        try {
          // A listener with no error handler of its own, so that the completer
          // hands the error to Flutter.
          final stream = (await tester.runAsync(
            () async =>
                provider.resolve(ImageConfiguration.empty)
                  ..addListener(ImageStreamListener((_, _) {})),
          ))!;
          final details = (await tester.runAsync(
            () => reported.future.timeout(_real),
          ))!;
          expect(stream.completer!.debugLabel, url);
          expect(
            [
              for (final node in details.informationCollector!())
                node.toString(),
            ].join('\n'),
            contains(url),
          );
        } finally {
          FlutterError.onError = handler;
        }
      },
    );
  });

  // 1F Ruling 36: a non-image body never stays in the disk cache. A page that was
  // saved as an image, and a file that is corrupt or partial, will not decode the
  // next time either, and a cache that kept it would hand it to every load. The
  // provider takes a file that fails to decode out of its cache manager, and then
  // reports the failure as it always did.
  group('a file that does not decode', () {
    const url = 'https://img.example/page.png';

    /// The removal is slow, and the failure waits for it: the load is resolved,
    /// the cache manager starts the removal, and nothing is reported until the
    /// test lets the removal end. [frameFails] says whether the file is bytes
    /// that make no codec, or a picture whose frame will not decode.
    Future<void> removedThenReported(
      WidgetTester tester, {
      required bool frameFails,
    }) async {
      final gate = await realCompleter<void>(tester);
      final cache = _SlowRemovalCacheManager(
        gate.future,
        files: {
          url: [
            frameFails
                ? await pngFile(tester, 8, 8)
                : await writeTemp([1, 2, 3, 4]),
          ],
        },
      );
      final provider = frameFails
          ? _Loadable(
              url,
              cacheManager: cache,
              frameError: StateError('no frame'),
            )
          : NfArtworkImage(url, cacheManager: cache);
      final events = <String>[];
      await tester.runAsync(
        () async => provider
            .resolve(ImageConfiguration.empty)
            .addListener(
              ImageStreamListener(
                (_, _) => events.add('image'),
                onError: (_, _) => events.add('error'),
              ),
            ),
      );
      final removing = await untilReal(tester, () => cache.removing);
      expect(removing, isTrue, reason: 'the file was not taken out');
      // The failure waits for the removal.
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      expect([events, cache.removed], [isEmpty, isEmpty]);
      gate.complete();
      final reported = await untilReal(tester, () => events.isNotEmpty);
      expect(reported, isTrue, reason: 'the failure was never reported');
      expect(
        [events, cache.removed],
        [
          ['error'],
          [url],
        ],
      );
    }

    testWidgets(
      'is removed from its cache manager, and the failure is reported only once that is done',
      (tester) => removedThenReported(tester, frameFails: false),
    );

    testWidgets(
      'is removed before the failure of a frame that will not decode is reported, as for bytes that make no codec',
      (tester) => removedThenReported(tester, frameFails: true),
    );

    testWidgets(
      'is removed when its frame fails to decode, as well as when it cannot be opened as an image at all',
      (tester) async {
        final cache = FakeArtworkCacheManager(
          files: {
            url: [await pngFile(tester, 8, 8)],
          },
        );
        // The codec is made, and its frame fails: a partial file does that.
        final error = StateError('no frame');
        await expectLater(
          load(tester, _Loadable(url, cacheManager: cache, frameError: error)),
          throwsA(same(error)),
        );
        expect(cache.removed, [url]);
        // The bytes are no image: no codec is made.
        final page = FakeArtworkCacheManager(
          files: {
            url: [
              await writeTemp([1, 2, 3, 4]),
            ],
          },
        );
        await expectLater(
          load(tester, NfArtworkImage(url, cacheManager: page)),
          throwsA(anything),
        );
        expect(page.removed, [url]);
      },
    );

    testWidgets(
      'is the only thing removed: a 404, a stream that ends with no file and a file that decodes stay as they are',
      (tester) async {
        final removed = <String, List<String>>{};
        for (final MapEntry(key: name, value: manager) in (await failureModes(
          url,
        )).entries) {
          try {
            (await load(
              tester,
              NfArtworkImage(url, cacheManager: manager),
            )).dispose();
          } catch (_) {
            // Every one of them fails; what is read is what was removed.
          }
          removed[name] = manager.removed;
        }
        expect(removed, {
          _notFound: isEmpty,
          _noFile: isEmpty,
          'bytes that are not an image': [url],
          'an empty file': [url],
        });
        final good = FakeArtworkCacheManager(
          files: {
            url: [await pngFile(tester, 8, 8)],
          },
        );
        (await load(tester, NfArtworkImage(url, cacheManager: good))).dispose();
        expect(good.removed, isEmpty);
      },
    );

    testWidgets(
      'reports the failure of the decode, whatever becomes of the removal',
      (tester) async {
        Future<String> reported(FakeArtworkCacheManager manager) async {
          try {
            (await load(
              tester,
              NfArtworkImage(url, cacheManager: manager),
            )).dispose();
          } catch (e) {
            return e.toString();
          }
          return 'no error';
        }

        final bytes = await writeTemp([1, 2, 3, 4]);
        final working = await reported(
          FakeArtworkCacheManager(
            files: {
              url: [bytes],
            },
          ),
        );
        final failing = await reported(
          _FailingRemovalCacheManager(
            files: {
              url: [bytes],
            },
          ),
        );
        expect(working, isNot('no error'));
        expect(failing, working);
      },
    );

    // The real cache manager, over a scripted download: the first answer is a
    // page, which it saves as the file of the URL; once the decode has failed the
    // file is gone from the cache, and the next load downloads again, and gets
    // the picture.
    testWidgets(
      'a cached page is gone once the decode has failed, and the next load fetches again',
      (tester) async {
        final picture = (await pngFile(tester, 20, 30)).readAsBytesSync();
        final service = _ScriptedFileService([
          const [1, 2, 3, 4],
          picture,
        ]);
        final folder = io.Directory.systemTemp.createTempSync(
          'nf_artwork_removal',
        );
        // The manager and everything it does live in real time.
        final manager = (await tester.runAsync(
          () async => CacheManager(
            Config(
              'nf_artwork_removal',
              repo: JsonCacheInfoRepository.withFile(
                io.File('${folder.path}/records.json'),
              ),
              fileSystem: MemoryCacheSystem(),
              fileService: service,
            ),
          ),
        ))!;
        try {
          await expectLater(
            load(tester, NfArtworkImage(url, cacheManager: manager)),
            throwsA(anything),
          );
          expect(
            [
              service.gets,
              (await tester.runAsync(() => manager.getFileFromCache(url))),
            ],
            [1, isNull],
            reason: 'the page is still in the cache',
          );
          final info = await load(
            tester,
            NfArtworkImage(url, cacheManager: manager),
          );
          expect([service.gets, info.image.width], [2, 20]);
          info.dispose();
        } finally {
          await tester.runAsync(manager.dispose);
          folder.deleteSync(recursive: true);
        }
      },
    );

    // 1F Ruling 42. A failed artwork fetches again when it mounts anew or its
    // inputs change, so a file that the device can never decode (an AVIF before
    // Android 12, an SVG or a JPEG XL from a plugin) would cost a download for
    // each mount, if every failure took the file out. A URL's file is taken out
    // once a run, for each cache manager: a one-off bad body is cured by the
    // second fetch, and a format that cannot be read then fails from the disk.
    testWidgets(
      'the file of a URL is removed once a run, for each cache manager: a body that never decodes is fetched twice, and then fails from the disk',
      (tester) async {
        const never = [1, 2, 3, 4];
        final folder = io.Directory.systemTemp.createTempSync(
          'nf_artwork_removal_once',
        );
        final services = [
          _ScriptedFileService([never]),
          _ScriptedFileService([never]),
        ];
        // Each manager, and what it does, lives in real time.
        final managers = (await tester.runAsync(
          () async => [
            for (var i = 0; i < 2; i++)
              CacheManager(
                Config(
                  'nf_artwork_removal_once_$i',
                  repo: JsonCacheInfoRepository.withFile(
                    io.File('${folder.path}/records_$i.json'),
                  ),
                  fileSystem: MemoryCacheSystem(),
                  fileService: services[i],
                ),
              ),
          ],
        ))!;
        const other = 'https://img.example/other.png';
        try {
          /// Loads [address] through manager [m], which fails, and says how
          /// many downloads that manager has made and whether it holds the
          /// file afterwards.
          Future<(int, bool)> failsToLoad(int m, [String address = url]) async {
            await expectLater(
              load(tester, NfArtworkImage(address, cacheManager: managers[m])),
              throwsA(anything),
            );
            final held = await tester.runAsync(
              () => managers[m].getFileFromCache(address),
            );
            return (services[m].gets, held != null);
          }

          // The first failure takes the file out, the second fetches it again
          // and leaves it, and the third reads it from the disk: no new fetch.
          final runs = [
            await failsToLoad(0),
            await failsToLoad(0),
            await failsToLoad(0),
          ];
          expect(runs, [(1, false), (2, true), (2, true)]);
          // Another URL of the same manager has its first time.
          expect(await failsToLoad(0, other), (3, false));
          // Another manager has a memo of its own: its first failure takes the
          // file out as well.
          expect(await failsToLoad(1), (1, false));
        } finally {
          for (final manager in managers) {
            await tester.runAsync(manager.dispose);
          }
          folder.deleteSync(recursive: true);
        }
      },
    );
  });

  group('the stream and the codec', () {
    testWidgets(
      'it takes the first file and cancels, waits through progress, and asks for none',
      (tester) async {
        const url = 'https://img.example/refreshing.png';
        final cache = _RefreshingCacheManager(await pngFile(tester, 24, 36));
        // The stream stays open while the manager refreshes the copy. A provider
        // that waits for its end gets the image after the refresh, and finds that
        // it did not cancel the stream while it was open.
        final info = await load(
          tester,
          NfArtworkImage(url, cacheManager: cache),
        );
        expect(
          [info.image.width, cache.cancelledWhileOpen, cache.progressAsked],
          [24, true, false],
        );
        info.dispose();
      },
    );

    testWidgets(
      'it reads through the File it is given, so a file system that is not the platform\'s works',
      (tester) async {
        const url = 'https://img.example/in-memory.png';
        final png = await pngFile(tester, 12, 18);
        final file = MemoryFileSystem().file('/cache/in-memory.png')
          ..createSync(recursive: true)
          ..writeAsBytesSync(png.readAsBytesSync());
        final info = await load(
          tester,
          NfArtworkImage(
            url,
            cacheManager: FakeArtworkCacheManager(
              files: {
                url: [file],
              },
            ),
          ),
        );
        expect([info.image.width, info.image.height], [12, 18]);
        info.dispose();
      },
    );

    testWidgets(
      'the codec is let go once the first frame is out, and decode is given the buffer alone',
      (tester) async {
        const url = 'https://img.example/spin.gif';
        final provider = _Loadable(
          url,
          cacheManager: FakeArtworkCacheManager(
            files: {
              url: [await gifFile(tester)],
            },
          ),
        );
        final info = await load(tester, provider);
        expect(
          [
            provider.codecs.length,
            provider.targetSizes,
            provider.codecs.single.disposals,
          ],
          [
            1,
            [null],
            1,
          ],
        );
        info.dispose();
      },
    );

    testWidgets(
      'a frame that fails to decode is an error of the stream, and its codec is let go',
      (tester) async {
        const url = 'https://img.example/a.png';
        final error = StateError('no frame');
        final provider = _Loadable(
          url,
          cacheManager: FakeArtworkCacheManager(
            files: {
              url: [await pngFile(tester, 8, 8)],
            },
          ),
          frameError: error,
        );
        await expectLater(load(tester, provider), throwsA(same(error)));
        await tester.pump();
        final codec = provider.codecs.single;
        expect(
          [
            codec.frameRequests,
            codec.disposals,
            PaintingBinding.instance.imageCache.containsKey(provider),
          ],
          [1, 1, false],
        );
      },
    );

    testWidgets(
      'nothing holds the stream once the load is over, whatever it ended in',
      (tester) async {
        const url = 'https://img.example/a.png';
        final endings = {
          'a frame': FakeArtworkCacheManager(
            files: {
              url: [await pngFile(tester, 8, 8)],
            },
          ),
          ...await failureModes(url),
        };
        for (final MapEntry(key: name, value: manager) in endings.entries) {
          // Everything of the wait is made inside runAsync, so that it is of the
          // real zone.
          final (stream, listener) = (await tester.runAsync(() async {
            final over = Completer<void>();
            final listener = ImageStreamListener(
              (info, _) {
                info.dispose();
                if (!over.isCompleted) over.complete();
              },
              onError: (_, _) {
                if (!over.isCompleted) over.complete();
              },
            );
            // Not through the image cache, which holds streams of its own.
            final stream = _Loadable(url, cacheManager: manager).loadWith(
              PaintingBinding.instance.instantiateImageCodecWithSize,
            )..addListener(listener);
            await over.future.timeout(_real);
            return (stream, listener);
          }))!;
          // Nothing listens, and nothing holds the stream: it is disposed.
          stream.removeListener(listener);
          expect(
            _isDisposed(stream),
            isTrue,
            reason: 'the stream is still held after $name',
          );
        }
      },
    );

    // 1F-3 shows artwork through a ResizeImage, which asks the decoder for the
    // size itself and evicts its own key when the stream reports an error.
    testWidgets(
      'under a ResizeImage it decodes at the target size, and a failure leaves nothing in the image cache',
      (tester) async {
        const url = 'https://img.example/a.png';
        final sized = ResizeImage(
          NfArtworkImage(
            url,
            cacheManager: FakeArtworkCacheManager(
              files: {
                url: [await pngFile(tester, 300, 450)],
              },
            ),
          ),
          width: 100,
        );
        final info = await load(tester, sized);
        expect([info.image.width, info.image.height], [100, 150]);
        info.dispose();
        final missing = ResizeImage(
          NfArtworkImage(
            'https://img.example/missing.png',
            cacheManager: FakeArtworkCacheManager(),
          ),
          width: 100,
        );
        await expectLater(load(tester, missing), throwsA(anything));
        // The microtask in which the ResizeImage evicts its key.
        await tester.runAsync(() => Future<void>.delayed(Duration.zero));
        final status = PaintingBinding.instance.imageCache.statusForKey(
          await missing.obtainKey(ImageConfiguration.empty),
        );
        expect(
          [status.pending, status.keepAlive, status.live],
          [false, false, false],
        );
      },
    );
  });

  // 1F Ruling 13: the image cache lets go of a load that is still on, with
  // `clear()` on memory pressure or an eviction, and the stream then has no
  // listener left. It decodes nothing for them, and reports nothing to them.
  group('a load that is let go', () {
    for (final (way, clear) in [('evicted', false), ('cleared', true)]) {
      testWidgets(
        '$way mid-load: no frame is decoded, nothing is reported, and nothing stays in the image cache',
        (tester) async {
          final slow = await _startSlowLoad(tester);
          await _letGo(tester, slow, clear: clear);
          // Nothing listens and nothing holds the stream: it is disposed, and a
          // disposed stream is given nothing.
          final disposed = _isDisposed(slow.stream.completer!);
          slow.gates.single.complete();
          // The file comes and the codec is made. The load is over when the
          // codec is let go.
          final over = await untilReal(
            tester,
            () =>
                slow.provider.codecs.isNotEmpty &&
                slow.provider.codecs.single.disposed,
          );
          await tester.pump();
          expect(over, isTrue, reason: 'the load did not end');
          expect(
            [
              disposed,
              slow.provider.codecs.single.frameRequests,
              slow.provider.codecs.single.disposals,
            ],
            [true, 0, 1],
          );
          expect(tester.takeException(), isNull);
          final cache = PaintingBinding.instance.imageCache;
          final status = cache.statusForKey(slow.provider);
          expect(
            [
              cache.containsKey(slow.provider),
              status.pending,
              status.keepAlive,
              status.live,
            ],
            [false, false, false, false],
            reason: 'the late codec left the image in the image cache',
          );
        },
      );
    }

    testWidgets(
      'let go while its frame decodes: the frame is dropped undelivered, and nothing is thrown',
      (tester) async {
        final frameGate = await realCompleter<void>(tester);
        final slow = await _startSlowLoad(tester, frameGate: frameGate.future);
        slow.gates.single.complete();
        // The file comes, the codec is made, and its frame is asked for and held.
        final decoding = await untilReal(
          tester,
          () =>
              slow.provider.codecs.isNotEmpty &&
              slow.provider.codecs.single.frameRequests == 1,
        );
        expect(decoding, isTrue, reason: 'the frame was not asked for');
        await _letGo(tester, slow);
        final disposed = _isDisposed(slow.stream.completer!);
        final codec = slow.provider.codecs.single;
        frameGate.complete();
        final out = await untilReal(tester, () => codec.frame != null);
        // The turn that carries the frame on to the stream.
        await tester.runAsync(() => Future<void>.delayed(Duration.zero));
        expect(out, isTrue, reason: 'the frame did not come out');
        // The stream was disposed when the frame came, so nothing may have been
        // given to it, and the frame's image is let go.
        expect(
          [disposed, codec.disposals, codec.frame!.image.debugDisposed],
          [true, 1, true],
        );
        expect(tester.takeException(), isNull);
      },
    );

    // The stream is not revived: whoever wants the image again resolves it
    // again. A holder that listens again to a stream that gave up would wait for
    // ever, for neither a frame nor an error ever comes, so in a debug build it
    // fails at once, loudly (f2). A handle on the stream, as the image cache's
    // keeps one until the next frame, is what has the stream still stand for the
    // listener to find, as a stream that is disposed refuses it with an error of
    // its own.
    for (final (at, fails) in [
      ('before its frame', false),
      ('on its error', true),
    ]) {
      testWidgets(
        'a stream that gave up $at refuses a listener that comes after, loudly',
        (tester) async {
          final slow = await _startSlowLoad(
            tester,
            answers: fails ? [FakeArtworkCacheManager()] : null,
          );
          final handle = slow.stream.completer!.keepAlive();
          addTearDown(handle.dispose);
          await _letGo(tester, slow);
          slow.gates.single.complete();
          final over = await untilReal(
            tester,
            () => fails
                ? slow.manager.answered == 1
                : slow.provider.codecs.isNotEmpty &&
                      slow.provider.codecs.single.disposed,
          );
          // The turn that carries an error on to the stream.
          await tester.runAsync(() => Future<void>.delayed(Duration.zero));
          expect(over, isTrue, reason: 'the load did not end');
          expect(
            () => slow.stream.addListener(ImageStreamListener((_, _) {})),
            throwsAssertionError,
          );
        },
      );
    }

    testWidgets(
      'a stream that gave up on its frame, which was dropped undelivered, refuses a listener that comes after, loudly',
      (tester) async {
        final frameGate = await realCompleter<void>(tester);
        final slow = await _startSlowLoad(tester, frameGate: frameGate.future);
        final handle = slow.stream.completer!.keepAlive();
        addTearDown(handle.dispose);
        slow.gates.single.complete();
        // The file comes, the codec is made, and its frame is asked for and held.
        final decoding = await untilReal(
          tester,
          () =>
              slow.provider.codecs.isNotEmpty &&
              slow.provider.codecs.single.frameRequests == 1,
        );
        expect(decoding, isTrue, reason: 'the frame was not asked for');
        await _letGo(tester, slow);
        frameGate.complete();
        final codec = slow.provider.codecs.single;
        final out = await untilReal(tester, () => codec.frame != null);
        // The turn that carries the frame on to the stream.
        await tester.runAsync(() => Future<void>.delayed(Duration.zero));
        expect(out, isTrue, reason: 'the frame did not come out');
        expect(
          () => slow.stream.addListener(ImageStreamListener((_, _) {})),
          throwsAssertionError,
        );
      },
    );

    testWidgets('evicted mid-load, then the load fails: nothing is reported', (
      tester,
    ) async {
      // The cache manager has no file: a 404, once the gate opens.
      final slow = await _startSlowLoad(
        tester,
        answers: [FakeArtworkCacheManager()],
      );
      await _letGo(tester, slow);
      slow.gates.single.complete();
      // The error is the stream's. Once the manager has given it, microtasks
      // carry it on, and a turn of the event loop has seen them through.
      final answered = await untilReal(
        tester,
        () => slow.manager.answered == 1,
      );
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      expect(answered, isTrue, reason: 'the manager did not answer');
      expect(
        tester.takeException(),
        isNull,
        reason: 'the late error of a load that was let go was reported',
      );
    });

    testWidgets(
      'a late error of a load that was let go leaves alone the load that took its place',
      (tester) async {
        final slow = await _startSlowLoad(
          tester,
          answers: [
            FakeArtworkCacheManager(),
            FakeArtworkCacheManager(
              files: {
                _slow: [await pngFile(tester, 40, 60)],
              },
            ),
          ],
        );
        await _letGo(tester, slow);
        // The same image is wanted again: a second load takes the key's place.
        final listener = ImageStreamListener(
          (info, _) => info.dispose(),
          onError: (_, _) {},
        );
        final stream = (await tester.runAsync(
          () async =>
              slow.provider.resolve(ImageConfiguration.empty)
                ..addListener(listener),
        ))!;
        final cache = PaintingBinding.instance.imageCache;
        expect(
          cache.statusForKey(slow.provider).pending,
          isTrue,
          reason: 'the second load is not tracked',
        );
        // The first load fails now, late.
        slow.gates.first.complete();
        final answered = await untilReal(
          tester,
          () => slow.manager.answered == 1,
        );
        await tester.runAsync(() => Future<void>.delayed(Duration.zero));
        expect(answered, isTrue, reason: 'the manager did not answer');
        expect(
          [cache.statusForKey(slow.provider).pending, tester.takeException()],
          [true, null],
          reason: 'the late error evicted the load that took the key\'s place, or was reported',
        );
        stream.removeListener(listener);
      },
    );
  });

  group('the key', () {
    NfArtworkImage image(
      BaseCacheManager manager, {
      Map<String, String>? headers,
    }) => NfArtworkImage(
      'https://img.example/a.png',
      cacheManager: manager,
      headers: headers,
    );

    test('headers are part of it, in any order, and so is each of them', () {
      final m = FakeArtworkCacheManager();
      final a = image(m, headers: const {'a': '1', 'b': '2'});
      final reordered = image(m, headers: const {'b': '2', 'a': '1'});
      expect([a == reordered, a.hashCode == reordered.hashCode], [true, true]);
      expect(
        [
          a == image(m, headers: const {'a': '1', 'b': '3'}),
          a == image(m, headers: const {'a': '1', 'c': '2'}),
          a == image(m, headers: const {'a': '1'}),
          a == image(m),
        ],
        [false, false, false, false],
      );
    });

    test('no headers and an empty map are one key, in == and in hashCode (1F Ruling 12)', () {
      final m = FakeArtworkCacheManager();
      final none = image(m), empty = image(m, headers: const {});
      expect(
        [none == empty, empty == none, none.hashCode == empty.hashCode],
        [true, true, true],
      );
      // And only those: a header, of any value, is another key.
      expect(
        [
          none == image(m, headers: const {'a': '1'}),
          empty == image(m, headers: const {'a': ''}),
        ],
        [false, false],
      );
    });

    test('the manager is told by identity, whatever its own ==', () {
      final x = _EqualCacheManager(), y = _EqualCacheManager();
      expect(x == y, isTrue, reason: 'the managers are equal to each other');
      expect(
        [
          image(x) == image(y),
          image(x) == image(x),
          image(x).hashCode == image(x).hashCode,
        ],
        [false, true, true],
      );
    });

    test(
      'a subclass is another key than its base, whatever else they share',
      () {
        final m = FakeArtworkCacheManager();
        final base = image(m),
            sub = _Loadable('https://img.example/a.png', cacheManager: m);
        expect(
          [
            base == sub,
            sub == base,
            sub == _Loadable('https://img.example/a.png', cacheManager: m),
          ],
          [false, false, true],
        );
      },
    );

    testWidgets(
      'the image cache holds one image for equal providers, and one for each manager',
      (tester) async {
        const url = 'https://img.example/a.png';
        final file = await pngFile(tester, 16, 16);
        final cache = FakeArtworkCacheManager(
          files: {
            url: [file],
          },
        );
        final other = FakeArtworkCacheManager(
          files: {
            url: [file],
          },
        );
        for (final provider in [
          NfArtworkImage(
            url,
            cacheManager: cache,
            headers: const {'a': '1', 'b': '2'},
          ),
          NfArtworkImage(
            url,
            cacheManager: cache,
            headers: const {'b': '2', 'a': '1'},
          ),
          NfArtworkImage(url, cacheManager: cache, headers: const {'a': '1'}),
          NfArtworkImage(
            url,
            cacheManager: other,
            headers: const {'a': '1', 'b': '2'},
          ),
          // No headers, and an empty map: one key (1F Ruling 12).
          NfArtworkImage(url, cacheManager: cache),
          NfArtworkImage(url, cacheManager: cache, headers: const {}),
        ]) {
          (await load(tester, provider)).dispose();
        }
        expect([cache.requests.length, other.requests.length], [3, 1]);
      },
    );

    test('it prints as its class and its url, and never its headers', () {
      final m = FakeArtworkCacheManager();
      expect(
        image(m, headers: const {'Cookie': 'session=1'}).toString(),
        'NfArtworkImage("https://img.example/a.png")',
      );
    });
  });

  group('the scope', () {
    testWidgets(
      'maybeOf finds it below and nothing above, and the error says what to do',
      (tester) async {
        final manager = FakeArtworkCacheManager();
        NfArtworkScope? below, above;
        await tester.pumpWidget(
          Builder(
            builder: (c) {
              above = NfArtworkScope.maybeOf(c);
              return NfArtworkScope(
                resolver: const PassThroughArtworkUrlResolver(),
                cacheManager: manager,
                child: Builder(
                  builder: (c) {
                    below = NfArtworkScope.maybeOf(c);
                    return const SizedBox();
                  },
                ),
              );
            },
          ),
        );
        expect([above, identical(below?.cacheManager, manager)], [null, true]);
        await tester.pumpWidget(
          Builder(
            builder: (c) {
              NfArtworkScope.of(c);
              return const SizedBox();
            },
          ),
        );
        expect(
          (tester.takeException()! as FlutterError).message,
          'NfArtwork and precacheArtwork need an NfArtworkScope above them; SkyStreamApp installs one',
        );
      },
    );

    testWidgets(
      'it tells its dependents when the resolver or the manager is another object, and only then',
      (tester) async {
        var builds = 0;
        // One widget, kept: it rebuilds only when the scope notifies it.
        final dependent = Builder(
          builder: (c) {
            NfArtworkScope.of(c);
            builds++;
            return const SizedBox();
          },
        );
        Future<void> pumpScope(
          ArtworkUrlResolver resolver,
          BaseCacheManager manager,
        ) => tester.pumpWidget(
          NfArtworkScope(
            resolver: resolver,
            cacheManager: manager,
            child: dependent,
          ),
        );
        final resolver = _Resolver(), manager = FakeArtworkCacheManager();
        final seen = <int>[];
        for (final (r, m) in [
          (resolver, manager), // the first build
          (resolver, manager), // the scope is rebuilt with the same two
          (_Resolver(), manager), // another resolver
          (resolver, manager), // and back
          (resolver, FakeArtworkCacheManager()), // another manager
        ]) {
          await pumpScope(r, m);
          seen.add(builds);
        }
        expect(seen, [1, 1, 2, 3, 4]);
      },
    );
  });
}

/// How long a wait of my own in real time lasts before the test fails, as the
/// guard of the brief's `load` does: the guard the artwork tests share.
const _real = realTimeGuard;

/// Whether [stream] is disposed, which it is once nothing listens to it and
/// nothing holds it: a disposed stream refuses a listener.
bool _isDisposed(ImageStreamCompleter stream) {
  final probe = ImageStreamListener((_, _) {});
  try {
    stream.addListener(probe);
  } on StateError {
    return true;
  }
  stream.removeListener(probe);
  return false;
}

const _notFound = 'a 404';
const _noFile = 'a stream that ends with no file';

/// The ways a load of [url] can fail, by name, each as a cache manager that
/// fails it so.
Future<Map<String, FakeArtworkCacheManager>> failureModes(String url) async => {
  _notFound: FakeArtworkCacheManager(),
  _noFile: FakeArtworkCacheManager(files: {url: []}),
  'bytes that are not an image': FakeArtworkCacheManager(
    files: {
      url: [
        await writeTemp([1, 2, 3, 4]),
      ],
    },
  ),
  'an empty file': FakeArtworkCacheManager(
    files: {
      url: [await writeTemp(const <int>[])],
    },
  ),
};

const _slow = 'https://img.example/slow.png';

/// A load that is held at the cache manager, and listened to: see [_startSlowLoad].
typedef _SlowLoad = ({
  _Loadable provider,
  _GatedCacheManager manager,
  ImageStream stream,
  ImageStreamListener listener,
  List<Completer<void>> gates,
});

/// Starts a load of [_slow] that waits at the cache manager for its gate, one gate
/// for each of [answers], the managers that answer its requests in turn (the
/// default is one that has the image). Its listener is the one a test lets go
/// of. [frameGate] holds the codec's frame back, once the file has come.
Future<_SlowLoad> _startSlowLoad(
  WidgetTester tester, {
  List<FakeArtworkCacheManager>? answers,
  Future<void>? frameGate,
}) async {
  answers ??= [
    FakeArtworkCacheManager(
      files: {
        _slow: [await pngFile(tester, 40, 60)],
      },
    ),
  ];
  final gates = [for (final _ in answers) await realCompleter<void>(tester)];
  final manager = _GatedCacheManager([
    for (var i = 0; i < answers.length; i++) (gates[i].future, answers[i]),
  ]);
  final provider = _Loadable(
    _slow,
    cacheManager: manager,
    frameGate: frameGate,
  );
  final listener = ImageStreamListener((_, _) {}, onError: (_, _) {});
  final stream = (await tester.runAsync(
    () async =>
        provider.resolve(ImageConfiguration.empty)..addListener(listener),
  ))!;
  return (
    provider: provider,
    manager: manager,
    stream: stream,
    listener: listener,
    gates: gates,
  );
}

/// What the release of hidden artwork does to a load that is still on: the last
/// listener goes, the image cache lets go of the key (as `evict` does) or of all
/// it holds (as `clear` does on memory pressure), and the frame that disposes the
/// cache's handles on the stream comes.
Future<void> _letGo(
  WidgetTester tester,
  _SlowLoad slow, {
  bool clear = false,
}) async {
  slow.stream.removeListener(slow.listener);
  final cache = PaintingBinding.instance.imageCache;
  if (clear) {
    cache.clear();
  } else {
    cache.evict(slow.provider);
  }
  tester.binding.scheduleFrame();
  await tester.pump();
}

/// A cache manager that answers each request from a script of its own, after
/// noting it in `requests`.
abstract class _ScriptedCacheManager extends FakeArtworkCacheManager {
  /// The stream that answers the request just noted.
  Stream<FileResponse> answer(
    String url,
    Map<String, String>? headers,
    bool withProgress,
  );

  @override
  Stream<FileResponse> getFileStream(
    String url, {
    String? key,
    Map<String, String>? headers,
    bool withProgress = false,
  }) {
    requests.add((url: url, headers: headers));
    return answer(url, headers, withProgress);
  }
}

/// A cache manager whose stream gives a progress report and then the stale file,
/// and stays open for [refresh] of real time, as the real one does while it
/// refreshes the copy, before it ends. It notes whether the stream was cancelled
/// while it was still open, and whether progress was asked for.
class _RefreshingCacheManager extends _ScriptedCacheManager {
  _RefreshingCacheManager(this.file);

  static const refresh = Duration(milliseconds: 500);

  final File file;
  bool cancelledWhileOpen = false;
  bool? progressAsked;

  @override
  Stream<FileResponse> answer(
    String url,
    Map<String, String>? headers,
    bool withProgress,
  ) {
    progressAsked = withProgress;
    var open = true;
    final controller = StreamController<FileResponse>(
      onCancel: () => cancelledWhileOpen = cancelledWhileOpen || open,
    );
    controller
      ..add(DownloadProgress(url, 100, 10))
      ..add(FileInfo(file, FileSource.Cache, DateTime.utc(2100), url));
    // The call comes from inside `runAsync`, so this is a timer of real time.
    Timer(refresh, () {
      open = false;
      unawaited(controller.close());
    });
    return controller.stream;
  }
}

/// A cache manager that holds each request back until its gate opens, so that an
/// image is loading for as long as a test wants, and then lets the manager of
/// the same place in [script] answer it. [answered] counts the answers that are
/// over, whether they ended or were cancelled.
class _GatedCacheManager extends _ScriptedCacheManager {
  _GatedCacheManager(this.script);

  final List<(Future<void>, FakeArtworkCacheManager)> script;
  int answered = 0;

  @override
  Stream<FileResponse> answer(
    String url,
    Map<String, String>? headers,
    bool withProgress,
  ) async* {
    final (gate, inner) = script[requests.length - 1];
    await gate;
    try {
      yield* inner.getFileStream(
        url,
        headers: headers,
        withProgress: withProgress,
      );
    } finally {
      answered++;
    }
  }
}

/// Managers that are `==` to each other and are not one object.
class _EqualCacheManager extends FakeArtworkCacheManager {
  @override
  bool operator ==(Object other) => other is _EqualCacheManager;

  @override
  int get hashCode => 1;
}

/// A resolver that is a new object each time: `PassThroughArtworkUrlResolver`
/// is a const, so two of it are one.
class _Resolver implements ArtworkUrlResolver {
  @override
  String resolve(
    String url, {
    required ArtworkKind kind,
    required int physicalWidth,
  }) => url;
}

/// An image for a test that watches what a load does. Every codec its loads
/// decode is a [_SpyCodec], kept in [codecs], and the `getTargetSize` each
/// `decode` was given in [targetSizes]. [frameGate] holds each codec's frame
/// back, and [frameError] makes it fail.
class _Loadable extends NfArtworkImage {
  _Loadable(
    super.url, {
    required super.cacheManager,
    this.frameGate,
    this.frameError,
  });

  final codecs = <_SpyCodec>[];
  final targetSizes = <ui.TargetImageSizeCallback?>[];
  final Future<void>? frameGate;
  final Object? frameError;

  /// The stream of a load with a `decode` of the test's own, not through the
  /// image cache.
  ImageStreamCompleter loadWith(ImageDecoderCallback decode) =>
      loadImage(this, decode);

  @override
  ImageStreamCompleter loadImage(
    NfArtworkImage key,
    ImageDecoderCallback decode,
  ) => super.loadImage(key, (buffer, {getTargetSize}) async {
    targetSizes.add(getTargetSize);
    final codec = _SpyCodec(
      await decode(buffer, getTargetSize: getTargetSize),
      frameGate,
      frameError,
    );
    codecs.add(codec);
    return codec;
  });
}

/// A codec that counts the frames asked of it, keeps the one it gave, and notes
/// how often it was disposed. [_gate] holds its frame back, and [_error] makes it
/// fail.
class _SpyCodec implements ui.Codec {
  _SpyCodec(this._inner, this._gate, this._error);

  final ui.Codec _inner;
  final Future<void>? _gate;
  final Object? _error;
  int frameRequests = 0;
  ui.FrameInfo? frame;

  /// How many times the codec was disposed: once, by whoever made it, and a
  /// second time would be a fault that a flag could not show.
  int disposals = 0;

  /// Whether it was disposed at least once: what a wait for the end of a load
  /// reads.
  bool get disposed => disposals > 0;

  @override
  int get frameCount => _inner.frameCount;

  @override
  int get repetitionCount => _inner.repetitionCount;

  @override
  Future<ui.FrameInfo> getNextFrame() async {
    frameRequests++;
    await _gate;
    final error = _error;
    if (error != null) throw error;
    return frame = await _inner.getNextFrame();
  }

  @override
  void dispose() {
    disposals++;
    _inner.dispose();
  }
}

/// A cache manager whose `removeFile` fails, as a cache that has been closed
/// does.
class _FailingRemovalCacheManager extends FakeArtworkCacheManager {
  _FailingRemovalCacheManager({super.files});

  @override
  Future<void> removeFile(String key) async =>
      throw StateError('the cache is closed');
}

/// A cache manager whose `removeFile` waits for [gate], and says that it has
/// started.
class _SlowRemovalCacheManager extends FakeArtworkCacheManager {
  _SlowRemovalCacheManager(this.gate, {super.files});

  final Future<void> gate;
  bool removing = false;

  @override
  Future<void> removeFile(String key) async {
    removing = true;
    await gate;
    await super.removeFile(key);
  }
}

/// A file service that answers each request with the next of [bodies], and the
/// last again when they are used up, as a 200 that is good for a month.
class _ScriptedFileService extends FileService {
  _ScriptedFileService(this.bodies);

  final List<List<int>> bodies;
  int gets = 0;

  @override
  Future<FileServiceResponse> get(
    String url, {
    Map<String, String>? headers,
  }) async {
    final body = bodies[gets < bodies.length ? gets : bodies.length - 1];
    gets++;
    return _Answer(body);
  }
}

class _Answer implements FileServiceResponse {
  _Answer(this.bytes);

  final List<int> bytes;

  @override
  Stream<List<int>> get content => Stream.value(bytes);

  @override
  int? get contentLength => bytes.length;

  @override
  int get statusCode => 200;

  @override
  DateTime get validTill => DateTime.now().add(const Duration(days: 30));

  @override
  String? get eTag => null;

  @override
  String get fileExtension => '.png';
}
