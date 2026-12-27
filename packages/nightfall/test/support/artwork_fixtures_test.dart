import 'dart:async' show Completer, Timer, TimeoutException;
import 'dart:convert' show base64Decode;
import 'dart:typed_data' show ByteData;
import 'dart:ui' as ui;

import 'package:file/file.dart' show Directory;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart'
    show DownloadProgress, FileInfo, FileResponse, HttpExceptionWithStatus;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart';
// What the audit records with, and the provider that artwork builds, are the
// kit's own, and not exported.
import 'package:nightfall/src/artwork/decode_audit.dart'
    show recordArtworkDecode;
import 'package:nightfall/src/artwork/nf_artwork_image.dart'
    show NfArtworkImage;
import 'package:sky_test/sky_test.dart';

import 'artwork_fixtures.dart';
import 'fake_cache_manager.dart';

/// The artwork test support that later tasks share (1F-2 and 1F-3): the fake
/// cache manager and the fixtures, the widget helpers (`scoped`, `provider`,
/// `settle`) and the real-time ones. The kit tests its other support in the
/// same way (`kit_harness_test.dart`, `probes_test.dart`).
void main() {
  test('the fake cache manager yields a URL\'s files in order, records its requests, and answers a URL with no entry with a 404', () async {
    final first = await writeTemp(const [1]);
    final second = await writeTemp(const [2]);
    final cache = FakeArtworkCacheManager(
      files: {
        'https://img.example/a': [first, second],
      },
    );
    final yielded = await cache
        .getFileStream('https://img.example/a', headers: const {'h': '1'})
        .toList();
    expect(
      [for (final r in yielded) (r as FileInfo).file.path],
      [first.path, second.path],
    );
    await expectLater(
      cache.getFileStream('https://img.example/none').toList(),
      throwsA(
        isA<HttpExceptionWithStatus>().having(
          (e) => e.statusCode,
          'statusCode',
          404,
        ),
      ),
    );
    expect(
      [for (final r in cache.requests) r.url],
      ['https://img.example/a', 'https://img.example/none'],
    );
    expect(
      [for (final r in cache.requests) r.headers],
      [
        {'h': '1'},
        null,
      ],
    );
  });

  test('the fake cache manager takes a URL after it is made, with or without a map to start from', () async {
    final file = await writeTemp(const [1]);
    for (final cache in [
      FakeArtworkCacheManager(),
      FakeArtworkCacheManager(files: {}),
    ]) {
      cache.files['https://img.example/late'] = [file];
      final yielded = await cache
          .getFileStream('https://img.example/late')
          .toList();
      expect([for (final r in yielded) (r as FileInfo).file.path], [file.path]);
    }
  });

  test('requestedUrls is the URL of each request, in order', () async {
    final cache = FakeArtworkCacheManager(
      files: {
        'https://img.example/a': [
          await writeTemp(const [1]),
        ],
        'https://img.example/b': [
          await writeTemp(const [2]),
        ],
      },
    );
    expect(cache.requestedUrls, isEmpty);
    await cache.getFileStream('https://img.example/b').toList();
    await cache.getFileStream('https://img.example/a').toList();
    await cache.getFileStream('https://img.example/b').toList();
    expect(cache.requestedUrls, [
      'https://img.example/b',
      'https://img.example/a',
      'https://img.example/b',
    ]);
  });

  testWidgets('twoFrameGifBase64 is two frames, 100 ms each', (tester) async {
    final frames = await tester.runAsync(() async {
      final codec = await ui.instantiateImageCodec(
        base64Decode(twoFrameGifBase64),
      );
      final first = await codec.getNextFrame();
      final second = await codec.getNextFrame();
      final shape = [codec.frameCount, first.duration, second.duration];
      first.image.dispose();
      second.image.dispose();
      codec.dispose();
      return shape;
    });
    expect(frames, [
      2,
      const Duration(milliseconds: 100),
      const Duration(milliseconds: 100),
    ]);
  });

  testWidgets('gifFile writes that GIF, byte for byte', (tester) async {
    final file = await gifFile(tester);
    expect(file.readAsBytesSync(), base64Decode(twoFrameGifBase64));
  });

  testWidgets(
    'a test\'s temporary files share one folder, which the end of the test removes',
    (tester) async {
      late Directory folder;
      // Tear-downs run last registered first, so this one runs after the
      // folder's own.
      addTearDown(
        () => expect(
          folder.existsSync(),
          isFalse,
          reason: 'the folder outlives its test',
        ),
      );
      final written = await writeTemp(const [1]);
      final png = await pngFile(tester, 4, 4);
      final gif = await gifFile(tester);
      folder = written.parent;
      expect([png.parent.path, gif.parent.path], [folder.path, folder.path]);
      expect(
        [for (final f in folder.listSync()) f.path]..sort(),
        [written.path, png.path, gif.path]..sort(),
      );
    },
  );

  group('realCompleter and untilReal', () {
    testWidgets(
      'a completer of the real zone is woken by real-time work inside runAsync, and one made in the test body is not',
      (tester) async {
        Future<bool> wokenInside(Completer<int> completer) async =>
            (await tester.runAsync(() async {
              // Real-time work: a timer of the real zone completes it.
              Timer(
                const Duration(milliseconds: 20),
                () => completer.complete(7),
              );
              try {
                return await completer.future.timeout(
                      const Duration(milliseconds: 400),
                    ) ==
                    7;
              } on TimeoutException {
                return false;
              }
            }))!;
        expect(await wokenInside(await realCompleter<int>(tester)), isTrue);
        // The trap that it is for: its completion is a fake microtask, which
        // the runner flushes only when the `runAsync` call has ended.
        expect(await wokenInside(Completer<int>()), isFalse);
      },
    );

    testWidgets(
      'untilReal waits in real time for its condition and says whether it held',
      (tester) async {
        var ready = false;
        await tester.runAsync(() async {
          Timer(const Duration(milliseconds: 60), () => ready = true);
        });
        final waiting = Stopwatch()..start();
        expect(await untilReal(tester, () => ready), isTrue);
        expect(waiting.elapsedMilliseconds, greaterThanOrEqualTo(50));
        // A condition that does not come ends at its limit, as false.
        final giving = Stopwatch()..start();
        expect(
          await untilReal(
            tester,
            () => false,
            limit: const Duration(milliseconds: 200),
          ),
          isFalse,
        );
        expect(giving.elapsedMilliseconds, inInclusiveRange(190, 2000));
        // And one that already holds takes no time.
        final holding = Stopwatch()..start();
        expect(await untilReal(tester, () => true), isTrue);
        expect(holding.elapsedMilliseconds, lessThan(1000));
      },
    );
  });

  group('RecordingArtworkResolver', () {
    test('records the physical width of each request and gives the URL back as it was given', () {
      final resolver = RecordingArtworkResolver();
      expect(
        [
          resolver.resolve(
            'https://img.example/a',
            kind: ArtworkKind.poster,
            physicalWidth: 336,
          ),
          resolver.resolve(
            'https://img.example/b',
            kind: ArtworkKind.logo,
            physicalWidth: 1,
          ),
        ],
        ['https://img.example/a', 'https://img.example/b'],
      );
      expect(resolver.widths, [336, 1]);
    });
  });

  group('TaggingArtworkResolver', () {
    test('tags the URL with the physical width, and records the width as the recording resolver does', () {
      final resolver = TaggingArtworkResolver();
      expect(
        [
          resolver.resolve(
            'https://img.example/a',
            kind: ArtworkKind.poster,
            physicalWidth: 336,
          ),
          resolver.resolve(
            'https://img.example/b',
            kind: ArtworkKind.logo,
            physicalWidth: 1,
          ),
        ],
        ['https://img.example/a?w=336', 'https://img.example/b?w=1'],
      );
      expect(resolver.widths, [336, 1]);
      expect(resolver, isA<RecordingArtworkResolver>());
    });

    test('tags it with the kind as well when it is asked to: another kind is another URL', () {
      final resolver = TaggingArtworkResolver(withKind: true);
      expect(
        [
          resolver.resolve(
            'https://img.example/a',
            kind: ArtworkKind.backdrop,
            physicalWidth: 1920,
          ),
          resolver.resolve(
            'https://img.example/a',
            kind: ArtworkKind.card,
            physicalWidth: 1920,
          ),
        ],
        [
          'https://img.example/a?k=backdrop&w=1920',
          'https://img.example/a?k=card&w=1920',
        ],
      );
      expect(resolver.widths, [1920, 1920]);
    });
  });

  group('barrelExports', () {
    test('reads each export of a text: its path, and the names of its show list, or null when it has none', () {
      expect(
        barrelExports(
          source: '''
/// The barrel.
library;

// export 'src/never.dart';
export 'src/a.dart';
export 'src/b.dart' show B;
export 'src/c.dart'
    show C, D,
        E;
''',
        ),
        {
          'src/a.dart': null,
          'src/b.dart': {'B'},
          'src/c.dart': {'C', 'D', 'E'},
        },
      );
    });

    // A reader that took single-quoted `show` lines alone would let an export of
    // a library that the kit keeps to itself slip past the tests that look for
    // it (f13): a double-quoted one, a `hide` one, one with a package path, and
    // one with a comment in it. Whatever a comment holds is no export.
    test('reads every form of an export: either quote, hide, a package path, comments left out', () {
      expect(
        barrelExports(
          source: '''
library;

export "src/a.dart";
export "src/b.dart" show B, BB;
export 'src/c.dart' hide C;
export 'package:nightfall/src/d.dart' show D;
export 'src/e.dart' /* the whole of it */ show E; // export 'src/never.dart';
/* export 'src/never_either.dart'; */
// export "src/nor_this.dart" show N;
export
    "src/f.dart"
    show
        F;
''',
        ),
        {
          'src/a.dart': null,
          'src/b.dart': {'B', 'BB'},
          'src/c.dart': null,
          'package:nightfall/src/d.dart': {'D'},
          'src/e.dart': {'E'},
          'src/f.dart': {'F'},
        },
      );
    });

    test('reads the barrel of the package that the tests run in', () {
      // The names that these two must keep exporting, and not the whole of
      // their lists: the next public name that one of them gains is no reason
      // for a test of the reader to fail.
      final exports = barrelExports();
      expect(
        exports['src/artwork/nf_artwork.dart'],
        containsAll(['NfArtwork']),
      );
      expect(
        exports['src/artwork/artwork_kind.dart'],
        containsAll([
          'ArtworkKind',
          'ArtworkUrlResolver',
          'PassThroughArtworkUrlResolver',
        ]),
      );
    });
  });

  group('scoped', () {
    testWidgets(
      'mounts the child under the scope that the app has, over a fake with one PNG of the size asked for',
      (tester) async {
        late BuildContext inside;
        final cache = await scoped(
          tester,
          Builder(
            builder: (context) {
              inside = context;
              return const SizedBox();
            },
          ),
          preset: FormFactorPreset.tv,
          w: 40,
          h: 60,
        );
        final scope = NfArtworkScope.of(inside);
        expect(identical(scope.cacheManager, cache), isTrue);
        expect(scope.resolver, isA<RecordingArtworkResolver>());
        expect(cache.files.keys, [u]);
        // The PNG's header: width and height, as 32-bit numbers at 16 and 20.
        final png = ByteData.sublistView(
          cache.files[u]!.single.readAsBytesSync(),
        );
        expect([png.getUint32(16), png.getUint32(20)], [40, 60]);
        // The preset is `pumpKit`'s: a TV has density 2.
        expect(MediaQuery.devicePixelRatioOf(inside), 2.0);
      },
    );

    testWidgets(
      'gives the scope the resolver it is given, and a manager that it is given is the one it hands back',
      (tester) async {
        late BuildContext inside;
        Widget probe() => Builder(
          builder: (context) {
            inside = context;
            return const SizedBox();
          },
        );
        final resolver = RecordingArtworkResolver();
        final first = await scoped(tester, probe(), resolver: resolver);
        expect(identical(NfArtworkScope.of(inside).resolver, resolver), isTrue);
        final again = await scoped(tester, probe(), reuse: first);
        expect(identical(again, first), isTrue);
        expect(
          identical(NfArtworkScope.of(inside).cacheManager, first),
          isTrue,
        );
        // No other file was made for it.
        expect(first.files[u]!.single.parent.listSync(), hasLength(1));
      },
    );

    testWidgets(
      'lays its child out centred: a box of its own size keeps it, in the middle of the window (1F Ruling 15)',
      (tester) async {
        await scoped(
          tester,
          const SizedBox(key: ValueKey('probe'), width: 50, height: 60),
        );
        final probe = find.byKey(const ValueKey('probe'));
        // The window of the phone preset is 390 by 844. Under the tight
        // constraints that `pumpKit` gives its child, the box would be the
        // whole window.
        expect(
          [tester.getSize(probe), tester.getCenter(probe)],
          [const Size(50, 60), const Offset(195, 422)],
        );
      },
    );

    testWidgets('passes the text direction and Reduce Motion on', (
      tester,
    ) async {
      late BuildContext inside;
      await scoped(
        tester,
        Builder(
          builder: (context) {
            inside = context;
            return const SizedBox();
          },
        ),
        direction: TextDirection.rtl,
        reduceMotion: true,
      );
      expect(
        [Directionality.of(inside), MediaQuery.disableAnimationsOf(inside)],
        [TextDirection.rtl, true],
      );
    });
  });

  testWidgets('provider is the ResizeImage that the artwork on screen shows', (
    tester,
  ) async {
    await scoped(
      tester,
      const NfArtwork(
        url: u,
        kind: ArtworkKind.poster,
        width: 112,
        height: 168,
      ),
    );
    final shown = tester.widget<Image>(find.byType(Image)).image;
    final image = provider(tester).imageProvider;
    expect(
      [
        identical(provider(tester), shown),
        image is NfArtworkImage,
        (image as NfArtworkImage).url,
      ],
      [true, true, u],
    );
  });

  group('ScriptedArtworkCacheManager', () {
    test('answers the URLs a subclass has a stream for with it, and leaves the rest to the fake', () async {
      final file = await writeTemp(const [1]);
      final cache = _TwoAnswers(
        files: {
          'https://img.example/a': [file],
        },
      );
      final mine = await cache.getFileStream(_TwoAnswers.mine).toList();
      final held = await cache.getFileStream('https://img.example/a').toList();
      expect(mine.single, isA<DownloadProgress>());
      expect([for (final r in held) (r as FileInfo).file.path], [file.path]);
      // A URL it has no stream for and the fake has no file for is the fake's
      // 404.
      await expectLater(
        cache.getFileStream('https://img.example/none').toList(),
        throwsA(isA<HttpExceptionWithStatus>()),
      );
      // The fake records what it answered, and not what the subclass did.
      expect(
        [for (final r in cache.requests) r.url],
        ['https://img.example/a', 'https://img.example/none'],
      );
    });

    test('fakeStream is the fake\'s own answer, for an answer that waits before it gives it', () async {
      final file = await writeTemp(const [2]);
      final cache = _TwoAnswers(
        files: {
          _TwoAnswers.slow: [file],
        },
      );
      final answered = await cache
          .getFileStream(_TwoAnswers.slow, headers: const {'h': '1'})
          .toList();
      expect(
        [for (final r in answered) (r as FileInfo).file.path],
        [file.path],
      );
      expect(cache.requests.single.headers, {'h': '1'});
    });

    // Plan 3C, Ruling 3C-67: the hero tests' one never-answering host.
    test('NeverAnsweringCacheManager never answers a URL, and records each request with its headers', () async {
      final cache = NeverAnsweringCacheManager();
      final heard = <String>[];
      final subscriptions = [
        for (final (url, headers) in [
          ('https://img.example/a', const {'h': '1'}),
          ('https://img.example/b', null),
        ])
          cache
              .getFileStream(url, headers: headers)
              .listen(
                (_) => heard.add('$url: a response'),
                onError: (Object _) => heard.add('$url: an error'),
                onDone: () => heard.add('$url: done'),
              ),
      ];
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(heard, isEmpty, reason: 'it never answers');
      for (final subscription in subscriptions) {
        await subscription.cancel();
      }
      expect(cache.requestedUrls, [
        'https://img.example/a',
        'https://img.example/b',
      ]);
      expect(
        [for (final r in cache.requests) r.headers],
        [
          {'h': '1'},
          null,
        ],
      );
    });
  });

  group('the readers and the constant of the artwork on screen', () {
    testWidgets('posterArtwork is the poster that most tests show', (
      tester,
    ) async {
      expect(
        [
          posterArtwork.url,
          posterArtwork.kind,
          posterArtwork.width,
          posterArtwork.height,
          posterArtwork.fit,
        ],
        [u, ArtworkKind.poster, 112, 168, BoxFit.cover],
      );
    });

    testWidgets(
      'shownImage and shownRaw read the Image of the artwork and the RawImage that draws its picture',
      (tester) async {
        await scoped(tester, posterArtwork);
        expect(
          shownImage(tester),
          same(tester.widget<Image>(find.byType(Image))),
        );
        expect(shownRaw(tester).image, isNull); // loading
        await settle(tester);
        expect(
          [shownRaw(tester).image!.width, shownImage(tester).image],
          [347, provider(tester)],
        );
      },
    );
  });

  group('recordDecodes', () {
    // Tear-downs run last registered first: this one runs after the helper's own.
    testWidgets(
      'turns the audit on and empties it, and the end of the test turns it off',
      (tester) async {
        addTearDown(() {
          expect(ArtworkDecodeAudit.recording, isFalse);
          expect(ArtworkDecodeAudit.records, isEmpty);
        });
        ArtworkDecodeAudit.clear();
        ArtworkDecodeAudit.recording = true;
        recordArtworkDecode(_record());
        ArtworkDecodeAudit.recording = false;
        expect(ArtworkDecodeAudit.records, hasLength(1));
        recordDecodes();
        expect(
          [ArtworkDecodeAudit.recording, ArtworkDecodeAudit.records],
          [true, isEmpty],
        );
        // What it records while it is on stays, until the next test turns it off.
        recordArtworkDecode(_record());
        expect(ArtworkDecodeAudit.records, hasLength(1));
        ArtworkDecodeAudit.clear();
      },
    );
  });

  group('growingSlot', () {
    testWidgets(
      'is a slot the notifier sizes: 1.5 times as high as wide, or as high as it is told',
      (tester) async {
        final width = ValueNotifier(100.0);
        await scoped(tester, growingSlot(width));
        expect(tester.getSize(find.byType(NfArtwork)), const Size(100, 150));
        width.value = 120;
        await tester.pump();
        expect(tester.getSize(find.byType(NfArtwork)), const Size(120, 180));
        await scoped(tester, growingSlot(width, height: 450));
        expect(tester.getSize(find.byType(NfArtwork)), const Size(120, 450));
        width.value = 0;
        await tester.pump();
        expect(tester.getSize(find.byType(NfArtwork)), const Size(0, 450));
      },
    );

    testWidgets(
      'holds an expanding poster of the URL that scoped gives a file',
      (tester) async {
        await scoped(tester, growingSlot(ValueNotifier(112.0)));
        await settle(tester);
        final artwork = tester.widget<NfArtwork>(find.byType(NfArtwork));
        expect(
          [artwork.url, artwork.kind, artwork.width, artwork.height],
          [u, ArtworkKind.poster, null, null],
        );
        expect(shownRaw(tester).image, isNotNull);
      },
    );
  });

  group('what a test reads of what the artwork paints', () {
    testWidgets(
      'surfaceAt and pictureAt tell the surface and the picture apart by what is drawn and at what opacity',
      (tester) async {
        await scoped(tester, posterArtwork);
        // Loading: the surface, whole, and no picture.
        expect(artworkRender(tester), paints..something(surfaceAt(1)));
        expect(artworkRender(tester), isNot(paints..something(surfaceAt(.5))));
        expect(artworkRender(tester), isNot(paints..something(pictureAt(1))));
        await settle(tester);
        // The picture's first frame: whole surface, picture at nothing.
        expect(
          artworkRender(tester),
          paints
            ..something(surfaceAt(1))
            ..something(pictureAt(0)),
        );
        expect(artworkRender(tester), isNot(paints..something(pictureAt(1))));
        await tester.pumpAndSettle();
        // Faded in: the picture whole, and the surface gone.
        expect(artworkRender(tester), paints..something(pictureAt(1)));
        expect(artworkRender(tester), isNot(paints..something(surfaceAt(1))));
        expect(artworkRender(tester), isNot(paints..something(pictureAt(0))));
      },
    );

    testWidgets(
      'a rectangle of another colour is not the surface, whatever its opacity',
      (tester) async {
        await tester.pumpWidget(
          const Directionality(
            textDirection: TextDirection.ltr,
            child: ColoredBox(
              color: Color(0xFFFF0000),
              child: SizedBox(width: 10, height: 10),
            ),
          ),
        );
        final render = tester.renderObject(find.byType(ColoredBox));
        expect(render, paints..rect());
        expect(render, isNot(paints..something(surfaceAt(1))));
      },
    );
  });

  group('what the release tests share', () {
    testWidgets(
      'cacheFor holds a PNG of the size it is told for each URL, and a 404 for any other',
      (tester) async {
        final cache = await cacheFor(tester, [u, otherUrl], w: 40, h: 60);
        for (final url in [u, otherUrl]) {
          final file = (await cache.getFileStream(url).single) as FileInfo;
          // A PNG's header holds its width and height, from the 16th byte on.
          final header = ByteData.sublistView(
            file.file.readAsBytesSync(),
            16,
            24,
          );
          expect(
            [header.getUint32(0), header.getUint32(4)],
            [40, 60],
            reason: url,
          );
        }
        await expectLater(
          cache.getFileStream(missingUrl).toList(),
          throwsA(isA<HttpExceptionWithStatus>()),
        );
        expect(
          [for (final r in cache.requests) r.url],
          [u, otherUrl, missingUrl],
        );
      },
    );

    testWidgets(
      'coverablePage, coverFor and navigatorOf cover a page with an opaque route and uncover it, and artworkImage finds its Image under it',
      (tester) async {
        await scoped(tester, coverablePage(posterArtwork));
        await settle(tester);
        // The finder that looks offstage on the outer finder alone is blind to a
        // page that a route covers; artworkImage is not (1F Ruling 20).
        final blind = find.descendant(
          of: find.byType(NfArtwork),
          matching: find.byType(Image),
          skipOffstage: false,
        );
        expect(
          [artworkImage().evaluate().length, blind.evaluate().length],
          [1, 1],
        );
        await coverFor(tester, after: Duration.zero);
        expect(
          [artworkImage().evaluate().length, blind.evaluate().length],
          [1, 0],
        );
        navigatorOf(tester).pop();
        await tester.pumpAndSettle();
        expect(
          [artworkImage().evaluate().length, blind.evaluate().length],
          [1, 1],
        );
      },
    );

    testWidgets('coverFor waits for the second that artwork lets go after', (
      tester,
    ) async {
      await scoped(tester, coverablePage(posterArtwork));
      Duration took(DateTime since) =>
          tester.binding.clock.now().difference(since);
      // The push takes the time of its transition. What coverFor waits on top of
      // it is `after`, which is a second unless it is told another.
      var since = tester.binding.clock.now();
      await coverFor(tester, after: Duration.zero);
      final push = took(since);
      navigatorOf(tester).pop();
      await tester.pumpAndSettle();
      since = tester.binding.clock.now();
      await coverFor(tester);
      expect(
        took(since) - push,
        allOf(
          greaterThanOrEqualTo(const Duration(seconds: 1)),
          lessThanOrEqualTo(const Duration(milliseconds: 1100)),
        ),
      );
    });

    testWidgets('artworkImageAt finds the Image of the [index]th artwork', (
      tester,
    ) async {
      await scoped(
        tester,
        const Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            posterArtwork,
            NfArtwork(
              url: u,
              kind: ArtworkKind.poster,
              width: 100,
              height: 150,
            ),
          ],
        ),
      );
      final dpr = FormFactorPreset.phonePortrait.devicePixelRatio;
      int decoded(Size box) => artworkDecodeTarget(
        box: box,
        devicePixelRatio: dpr,
        kind: ArtworkKind.poster,
        fit: BoxFit.cover,
      ).width!;
      expect(
        [
          for (final index in [0, 1])
            (tester.widget<Image>(artworkImageAt(index)).image as ResizeImage)
                .width,
        ],
        [decoded(const Size(112, 168)), decoded(const Size(100, 150))],
      );
    });

    testWidgets(
      'artworkKey is the key that the image cache holds the [index]th artwork under',
      (tester) async {
        await scoped(
          tester,
          const Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              posterArtwork,
              NfArtwork(
                url: u,
                kind: ArtworkKind.poster,
                width: 100,
                height: 150,
              ),
            ],
          ),
        );
        await settle(tester);
        final first = await artworkKey(tester);
        final second = await artworkKey(tester, 1);
        final cache = PaintingBinding.instance.imageCache;
        expect(
          [
            first == second,
            cache.containsKey(first),
            cache.containsKey(second),
          ],
          [false, true, true],
        );
      },
    );

    testWidgets('hideable turns the tickers of its child off and on', (
      tester,
    ) async {
      final shown = ValueNotifier(true);
      late BuildContext inside;
      await tester.pumpWidget(
        hideable(
          shown,
          Builder(
            builder: (context) {
              inside = context;
              return const SizedBox();
            },
          ),
        ),
      );
      bool enabled() => TickerMode.getValuesNotifier(inside).value.enabled;
      expect(enabled(), isTrue);
      shown.value = false;
      await tester.pump();
      expect(enabled(), isFalse);
      shown.value = true;
      await tester.pump();
      expect(enabled(), isTrue);
    });
  });

  group('settle', () {
    const art = NfArtwork(
      url: u,
      kind: ArtworkKind.poster,
      width: 112,
      height: 168,
    );
    bool painted(WidgetTester tester, [Finder? finder]) =>
        tester.widget<RawImage>(finder ?? find.byType(RawImage)).image != null;

    testWidgets(
      'returns once the image is on screen, and well before its limit',
      (tester) async {
        await scoped(tester, art);
        final clock = Stopwatch()..start();
        await settle(tester);
        expect(
          [painted(tester), clock.elapsedMilliseconds < 1500],
          [true, true],
        );
      },
    );

    testWidgets(
      'waits for a load that takes a while: it never ends on the audit, which records nothing while it is off',
      (tester) async {
        ArtworkDecodeAudit.clear();
        expect(ArtworkDecodeAudit.recording, isFalse);
        final gate = await realCompleter<void>(tester);
        final cache = _HeldCacheManager(
          gate.future,
          held: {u},
          files: {
            u: [await pngFile(tester, 780, 1170)],
          },
        );
        await scoped(tester, art, reuse: cache);
        await tester.runAsync(() async {
          Timer(const Duration(milliseconds: 300), gate.complete);
        });
        final clock = Stopwatch()..start();
        await settle(tester);
        // The image is there, and could not be before the gate opened.
        expect(
          [
            painted(tester),
            clock.elapsedMilliseconds >= 290,
            ArtworkDecodeAudit.records,
          ],
          [true, true, isEmpty],
        );
      },
    );

    testWidgets('waits for every artwork on screen, and not for the first', (
      tester,
    ) async {
      const slow = 'https://img.example/slow.png';
      final gate = await realCompleter<void>(tester);
      final cache = _HeldCacheManager(
        gate.future,
        held: {slow},
        files: {
          u: [await pngFile(tester, 780, 1170)],
          slow: [await pngFile(tester, 780, 1170)],
        },
      );
      await scoped(
        tester,
        const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            art,
            NfArtwork(
              url: slow,
              kind: ArtworkKind.poster,
              width: 112,
              height: 168,
            ),
          ],
        ),
        reuse: cache,
      );
      await tester.runAsync(() async {
        Timer(const Duration(milliseconds: 300), gate.complete);
      });
      final clock = Stopwatch()..start();
      await settle(tester);
      expect(
        [
          for (final raw in find.byType(RawImage).evaluate())
            (raw.widget as RawImage).image != null,
          clock.elapsedMilliseconds >= 290,
        ],
        [true, true, true],
      );
    });

    testWidgets(
      'gives up after two seconds, and says nothing: the test\'s own expectations do',
      (tester) async {
        final gate = await realCompleter<void>(tester); // never opened
        final cache = _HeldCacheManager(
          gate.future,
          held: {u},
          files: {
            u: [await pngFile(tester, 780, 1170)],
          },
        );
        await scoped(tester, art, reuse: cache);
        final clock = Stopwatch()..start();
        await settle(tester);
        expect(
          [painted(tester), clock.elapsedMilliseconds],
          [false, inInclusiveRange(1900, 4000)],
        );
      },
    );

    testWidgets(
      'does not wait for artwork that shows no image: no URL, an empty one, or no box',
      (tester) async {
        await scoped(
          tester,
          const Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              NfArtwork(
                url: null,
                kind: ArtworkKind.poster,
                width: 112,
                height: 100,
              ),
              NfArtwork(
                url: '',
                kind: ArtworkKind.poster,
                width: 112,
                height: 100,
              ),
              SizedBox(
                width: 0,
                height: 100,
                child: NfArtwork.expand(url: u, kind: ArtworkKind.poster),
              ),
            ],
          ),
        );
        final clock = Stopwatch()..start();
        await settle(tester);
        expect(clock.elapsedMilliseconds, lessThan(1000));
      },
    );

    testWidgets(
      'until adds one more thing to wait for, where the old picture stays up through a change',
      (tester) async {
        final width = ValueNotifier(300.0);
        await scoped(
          tester,
          ValueListenableBuilder<double>(
            valueListenable: width,
            builder: (c, w, _) => SizedBox(
              width: w,
              height: w * 1.5,
              child: const NfArtwork.expand(url: u, kind: ArtworkKind.poster),
            ),
          ),
          preset: FormFactorPreset.desktop,
        );
        int shown() =>
            tester.widget<RawImage>(find.byType(RawImage)).image!.width;
        await settle(tester);
        expect(shown(), 305);
        // The new box asks for another decode, and the old picture shows all the
        // while: without `until` the wait ends with the first round.
        width.value = 330;
        await tester.pump();
        await settle(tester, until: () => shown() == 332);
        expect(shown(), 332);
        // A condition that never comes ends at the limit, with whatever is on
        // screen.
        final clock = Stopwatch()..start();
        await settle(tester, until: () => false);
        expect(
          [shown(), clock.elapsedMilliseconds],
          [332, inInclusiveRange(1900, 4000)],
        );
      },
    );

    testWidgets('a failed load ends the wait as an image does', (tester) async {
      await scoped(
        tester,
        const NfArtwork(
          url: 'https://img.example/404.png',
          kind: ArtworkKind.poster,
          width: 112,
          height: 168,
        ),
      );
      final clock = Stopwatch()..start();
      await settle(tester);
      expect(
        [
          find.byIcon(NfIcons.imageOff).evaluate().length,
          clock.elapsedMilliseconds < 1500,
        ],
        [1, true],
      );
    });

    // Artwork that is hidden (its `TickerMode` is off) shows its surface and
    // builds no `Image` once it has let its picture go, and when it was mounted
    // hidden: there is nothing of it on its way (1F-4).
    final surface = find.byKey(const ValueKey<String>('nf.surface'));

    testWidgets(
      'does not wait for artwork that is mounted hidden: it shows its surface and fetches nothing',
      (tester) async {
        final cache = await scoped(
          tester,
          const TickerMode(enabled: false, child: art),
        );
        final clock = Stopwatch()..start();
        await settle(tester);
        expect(
          [
            clock.elapsedMilliseconds < 1000,
            surface.evaluate().length,
            find.byType(Image).evaluate().length,
            cache.requests,
          ],
          [true, 1, 0, isEmpty],
        );
      },
    );

    testWidgets(
      'does not wait for artwork that has let its picture go: it shows its surface',
      (tester) async {
        final shown = ValueNotifier(true);
        await scoped(
          tester,
          ValueListenableBuilder<bool>(
            valueListenable: shown,
            builder: (c, on, _) => TickerMode(enabled: on, child: art),
          ),
        );
        await settle(tester);
        expect(painted(tester), isTrue);
        shown.value = false;
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
        await tester.pump();
        final clock = Stopwatch()..start();
        await settle(tester);
        expect(
          [
            clock.elapsedMilliseconds < 1000,
            surface.evaluate().length,
            find.byType(Image).evaluate().length,
          ],
          [true, 1, 0],
        );
      },
    );

    testWidgets(
      'still waits for the visible artwork that is loading, with a hidden one beside it',
      (tester) async {
        final gate = await realCompleter<void>(tester);
        final cache = _HeldCacheManager(
          gate.future,
          held: {u},
          files: {
            u: [await pngFile(tester, 780, 1170)],
          },
        );
        await scoped(
          tester,
          const Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              art,
              TickerMode(enabled: false, child: art),
            ],
          ),
          reuse: cache,
        );
        await tester.runAsync(() async {
          Timer(const Duration(milliseconds: 300), gate.complete);
        });
        final clock = Stopwatch()..start();
        await settle(tester);
        expect(
          [
            painted(tester),
            clock.elapsedMilliseconds >= 290,
            clock.elapsedMilliseconds < 1500,
          ],
          [true, true, true],
        );
      },
    );

    testWidgets(
      'still waits for hidden artwork that is loading: only one that builds no image has nothing on its way',
      (tester) async {
        final gate = await realCompleter<void>(tester);
        final cache = _HeldCacheManager(
          gate.future,
          held: {u},
          files: {
            u: [await pngFile(tester, 780, 1170)],
          },
        );
        final shown = ValueNotifier(true);
        await scoped(
          tester,
          ValueListenableBuilder<bool>(
            valueListenable: shown,
            builder: (c, on, _) => TickerMode(enabled: on, child: art),
          ),
          reuse: cache,
        );
        // Hidden, for no time at all: its `Image` is still there, loading.
        shown.value = false;
        await tester.pump();
        await tester.runAsync(() async {
          Timer(const Duration(milliseconds: 300), gate.complete);
        });
        final clock = Stopwatch()..start();
        await settle(tester);
        expect(
          [painted(tester), clock.elapsedMilliseconds >= 290],
          [true, true],
        );
      },
    );
  });
}

/// A fake cache manager that holds back the URLs in [held] until its [gate]
/// opens, and then answers as the fake does. The others it answers at once.
class _HeldCacheManager extends ScriptedArtworkCacheManager {
  _HeldCacheManager(this.gate, {required this.held, super.files});

  final Future<void> gate;
  final Set<String> held;

  @override
  Stream<FileResponse>? streamFor(String url, Map<String, String>? headers) =>
      held.contains(url) ? _afterGate(url, headers) : null;

  Stream<FileResponse> _afterGate(
    String url,
    Map<String, String>? headers,
  ) async* {
    await gate;
    yield* fakeStream(url, headers: headers);
  }
}

/// A scripted cache manager that answers [mine] with a progress report, and
/// [slow] with the fake's answer after a turn of the event loop.
class _TwoAnswers extends ScriptedArtworkCacheManager {
  _TwoAnswers({super.files});

  static const mine = 'https://img.example/mine';
  static const slow = 'https://img.example/slow';

  @override
  Stream<FileResponse>? streamFor(String url, Map<String, String>? headers) =>
      switch (url) {
        _TwoAnswers.mine => Stream<FileResponse>.value(
          DownloadProgress(url, 100, 10),
        ),
        _TwoAnswers.slow => _afterATurn(url, headers),
        _ => null,
      };

  Stream<FileResponse> _afterATurn(
    String url,
    Map<String, String>? headers,
  ) async* {
    await Future<void>.delayed(Duration.zero);
    yield* fakeStream(url, headers: headers);
  }
}

/// A record for the tests of the audit's helpers: what it says does not matter.
ArtworkDecodeRecord _record() => const ArtworkDecodeRecord(
  url: u,
  kind: ArtworkKind.poster,
  box: Size(112, 168),
  devicePixelRatio: 3,
  fit: BoxFit.cover,
  decoded: Size(347, 520),
);
