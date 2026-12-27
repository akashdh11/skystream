// `artworkAspectOf`: what shape a picture is, for a row whose cards take it
// (plan 3I, Task 3I-1a). It reads the file that the card asks for, decodes it
// small, and keeps none of it.
//
// Real decoding runs inside `runAsync`, and its answer comes back from there as
// a value (1F Ruling 12).

import 'dart:async' show Completer, unawaited;

import 'package:flutter_cache_manager/flutter_cache_manager.dart'
    show FileResponse;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nightfall/nightfall.dart';
import 'package:nightfall/src/artwork/artwork_registry.dart'
    show ArtworkRegistry;
import 'package:nightfall/src/artwork/nf_artwork_image.dart'
    show NfArtworkImage;

import '../support/artwork_fixtures.dart';
import '../support/fake_cache_manager.dart';

/// The box of a poster card, as a row asks with it.
const Size _poster = Size(130, 195);

void main() {
  // A case that leaves a picture on its way leaves it in the image cache, which
  // the next one counts.
  setUp(() {
    PaintingBinding.instance.imageCache
      ..clear()
      ..clearLiveImages();
  });

  testWidgets('a poster is as tall as it is, a wide picture as wide', (
    tester,
  ) async {
    final cache = FakeArtworkCacheManager(
      files: {
        u: [await pngFile(tester, 780, 1170)],
        otherUrl: [await pngFile(tester, 1280, 720)],
      },
    );
    final context = await _contextUnder(tester, cache);

    expect(await _aspect(tester, context, u), closeTo(2 / 3, .01));
    expect(await _aspect(tester, context, otherUrl), closeTo(16 / 9, .03));
  });

  testWidgets(
    'it asks once, for what the card asks for, headers and all, and whoever asks meanwhile gets the same answer',
    (tester) async {
      final cache = FakeArtworkCacheManager(
        files: {
          u: [await pngFile(tester, 780, 1170)],
        },
      );
      final resolver = RecordingArtworkResolver();
      final context = await _contextUnder(tester, cache, resolver: resolver);
      const headers = {'Referer': 'https://site.example/'};

      final both = await tester.runAsync(
        () => Future.wait([
          for (var asker = 0; asker < 2; asker++)
            artworkAspectOf(
              context,
              url: u,
              kind: ArtworkKind.poster,
              size: _poster,
              headers: headers,
            ),
        ]),
      );

      expect(both, [closeTo(2 / 3, .01), closeTo(2 / 3, .01)]);
      expect(cache.requests, hasLength(1));
      expect(cache.requests.single.headers, headers);
      final asked = resolver.widths.toSet();

      // The card itself asks the resolver for the same width.
      resolver.widths.clear();
      await scoped(
        tester,
        NfArtwork(
          url: u,
          kind: ArtworkKind.poster,
          width: _poster.width,
          height: _poster.height,
          headers: headers,
        ),
        resolver: resolver,
        reuse: cache,
      );
      expect(resolver.widths.toSet(), asked);
      expect(cache.requestedUrls.toSet(), hasLength(1));
    },
  );

  testWidgets('it leaves nothing in the image cache', (tester) async {
    final cache = FakeArtworkCacheManager(
      files: {
        u: [await pngFile(tester, 780, 1170)],
      },
    );
    final context = await _contextUnder(tester, cache);
    final images = PaintingBinding.instance.imageCache;
    final (count, bytes) = (images.currentSize, images.currentSizeBytes);

    expect(await _aspect(tester, context, u), isNotNull);
    expect(
      (images.currentSize, images.currentSizeBytes, images.pendingImageCount),
      (count, bytes, 0),
    );
  });

  testWidgets(
    'it decodes the picture 64 px wide, and what an artwork holds at that width stays',
    (tester) async {
      final cache = FakeArtworkCacheManager(
        files: {
          u: [await pngFile(tester, 780, 1170)],
        },
      );
      final context = await _contextUnder(tester, cache);
      final shown = ResizeImage(
        NfArtworkImage(u, cacheManager: cache),
        width: 64,
        allowUpscaling: false,
      );
      final key = ArtworkRegistry.keyOf(shown)!;
      ArtworkRegistry.hold(key);
      addTearDown(() => ArtworkRegistry.drop(key));
      final images = PaintingBinding.instance.imageCache;
      final before = images.currentSizeBytes;

      expect(await _aspect(tester, context, u), closeTo(2 / 3, .01));
      expect(ArtworkRegistry.cacheTracks(shown), isTrue);
      // 64 by 96, four bytes a pixel; the whole poster is 3.6 MB.
      expect(images.currentSizeBytes - before, 64 * 96 * 4);
      // It told at once, and that answer isn't what a later ask is given.
      expect(await _aspect(tester, context, u), closeTo(2 / 3, .01));
    },
  );

  testWidgets('a picture that cannot be loaded tells nothing', (tester) async {
    final context = await _contextUnder(tester, FakeArtworkCacheManager());

    expect(await _aspect(tester, context, missingUrl), isNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'an empty address and an empty box tell nothing, and nothing is asked',
    (tester) async {
      final cache = FakeArtworkCacheManager();
      final context = await _contextUnder(tester, cache);

      expect(await _aspect(tester, context, ''), isNull);
      expect(await _aspect(tester, context, u, size: Size.zero), isNull);
      expect(cache.requests, isEmpty);
    },
  );

  testWidgets('a host that never answers is waited for 15 s, then asked anew', (
    tester,
  ) async {
    final cache = NeverAnsweringCacheManager();
    final context = await _contextUnder(tester, cache);
    final told = <double?>[];
    void ask() => unawaited(
      artworkAspectOf(
        context,
        url: u,
        kind: ArtworkKind.poster,
        size: _poster,
      ).then(told.add),
    );

    ask();
    await tester.pump(const Duration(seconds: 14));
    expect(told, isEmpty);
    await tester.pump(const Duration(seconds: 1));
    expect(told, [null]);
    expect(PaintingBinding.instance.imageCache.pendingImageCount, 0);

    ask();
    await tester.pump();
    expect(cache.requests, hasLength(2));
    await tester.pump(const Duration(seconds: 15));
    expect(told, [null, null]);
  });

  testWidgets('a picture that comes at 14 s tells, one at 16 s is let go', (
    tester,
  ) async {
    final file = await pngFile(tester, 1280, 720);
    for (final (at, tells) in [(14, true), (16, false)]) {
      final cache = _Late(
        files: {
          u: [file],
        },
      );
      final context = await _contextUnder(tester, cache);
      final told = <double?>[];
      unawaited(
        artworkAspectOf(
          context,
          url: u,
          kind: ArtworkKind.poster,
          size: _poster,
        ).then(told.add),
      );
      await tester.pump(Duration(seconds: at));
      expect(told, tells ? isEmpty : [null], reason: 'at $at s');

      cache.held.complete();
      // The read runs in the test's own time, so it needs its frames too.
      await settle(tester, until: () => told.isNotEmpty);
      expect(told, [tells ? closeTo(16 / 9, .03) : isNull], reason: 'at $at s');
      final images = PaintingBinding.instance.imageCache;
      expect(
        (images.currentSize, images.pendingImageCount, images.liveImageCount),
        (0, 0, 0),
        reason: 'at $at s',
      );
    }
  });
}

/// A host whose answer waits for [held].
class _Late extends ScriptedArtworkCacheManager {
  _Late({super.files});

  final Completer<void> held = Completer<void>();

  @override
  Stream<FileResponse>? streamFor(
    String url,
    Map<String, String>? headers,
  ) async* {
    await held.future;
    yield* fakeStream(url, headers: headers);
  }
}

/// What [artworkAspectOf] tells of [url], read in real time.
Future<double?> _aspect(
  WidgetTester tester,
  BuildContext context,
  String url, {
  Size size = _poster,
}) => tester.runAsync<double?>(
  () => artworkAspectOf(
    context,
    url: url,
    kind: ArtworkKind.poster,
    size: size,
  ).timeout(realTimeGuard, onTimeout: () => fail('no answer for $url')),
);

/// A context under the artwork scope that holds [cache], with nothing drawn.
Future<BuildContext> _contextUnder(
  WidgetTester tester,
  FakeArtworkCacheManager cache, {
  RecordingArtworkResolver? resolver,
}) async {
  late BuildContext context;
  await scoped(
    tester,
    Builder(
      builder: (c) {
        context = c;
        return const SizedBox();
      },
    ),
    resolver: resolver,
    reuse: cache,
  );
  return context;
}
