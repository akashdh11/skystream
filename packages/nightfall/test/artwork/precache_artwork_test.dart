// `precacheArtwork`: decodes, ahead of time, the image key that an `NfArtwork` of
// the same box asks for, so that the next hero slide shows on its first frame
// (spec §5.8: no other artwork is precached).
//
// Real decoding runs inside `runAsync`, which fails the test on an error that its
// callback's future ends with: what a test reads of a precache comes back from it
// as a value (1F Ruling 12). The one thing that has to be read while a precache
// is on its way, that its key is tracked by then, is noted in a variable by the
// closure that the test hands `_precached`, and read once the helper returns.

import 'dart:async' show StreamController, unawaited;

import 'package:flutter_cache_manager/flutter_cache_manager.dart'
    show FileResponse;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart';
import 'package:nightfall/src/artwork/artwork_registry.dart'
    show ArtworkRegistry;
import 'package:nightfall/src/artwork/nf_artwork_image.dart'
    show NfArtworkImage;
import 'package:nightfall/src/artwork/precache_artwork.dart'
    show artworkIsCached, artworkKeyOf;
import 'package:sky_test/sky_test.dart';

import '../support/artwork_fixtures.dart';
import '../support/fake_cache_manager.dart';
import '../support/kit_harness.dart';

void main() {
  testWidgets(
    'precache decodes the exact key NfArtwork asks for: the slide then shows on its first frame, unfaded',
    (tester) async {
      final cache = FakeArtworkCacheManager(
        files: {
          u: [await pngFile(tester, 1280, 720)],
        },
      );
      late BuildContext ctx;
      await pumpKit(
        tester,
        NfArtworkScope(
          resolver: const PassThroughArtworkUrlResolver(),
          cacheManager: cache,
          child: Builder(
            builder: (c) {
              ctx = c;
              return const SizedBox();
            },
          ),
        ),
        preset: FormFactorPreset.tv,
      );
      await _precached(
        tester,
        () => precacheArtwork(
          ctx,
          url: u,
          kind: ArtworkKind.backdrop,
          size: const Size(960, 540),
        ),
      );
      await pumpKit(
        tester,
        NfArtworkScope(
          resolver: const PassThroughArtworkUrlResolver(),
          cacheManager: cache,
          child: const NfArtwork(
            url: u,
            kind: ArtworkKind.backdrop,
            width: 960,
            height: 540,
          ),
        ),
        preset: FormFactorPreset.tv,
      );
      expect(
        [
          tester.widget<Image>(find.byType(Image)).opacity!.value,
          tester.binding.hasScheduledFrame,
          cache.requests.length,
        ],
        [1.0, false, 1],
      );
    },
  );

  // Plan 3E's lever 2 (Task 3E-13): a hero's backdrop decoded at a fraction
  // of its drawn width is precached at that fraction, so its slide's
  // artwork, at that scale, finds the decode in the image cache. The key is
  // worked out by hand: the decode at that fraction of the drawn width, on
  // the ladder. An artwork at another scale reads another entry.
  testWidgets(
    'a precache at a decode scale fills the cache entry the artwork at that scale reads, so the slide\'s picture needs no second decode',
    (tester) async {
      const scale = 0.75;
      const box = Size(960, 540);
      final cache = FakeArtworkCacheManager(
        files: {
          u: [await pngFile(tester, 1920, 1080)],
        },
      );
      final ctx = await _contextUnder(tester, cache);
      await _precached(
        tester,
        () => precacheArtwork(
          ctx,
          url: u,
          kind: ArtworkKind.backdrop,
          size: box,
          decodeScale: scale,
        ),
      );
      // A 16:9 box: the drawn width is the box's, in device pixels.
      final drawn = box.width * FormFactorPreset.tv.devicePixelRatio;
      Future<Object> keyAt(int width) => ResizeImage(
        NfArtworkImage(u, cacheManager: cache),
        width: width,
        allowUpscaling: false,
      ).obtainKey(ImageConfiguration.empty);
      final scaled = await keyAt(quantizeDecodeWidth(drawn * scale));
      final whole = await keyAt(quantizeDecodeWidth(drawn));
      expect(
        [
          imageCache.statusForKey(scaled).keepAlive,
          imageCache.statusForKey(whole).tracked,
        ],
        [true, false],
        reason: "decoded at the scale's width, and at no other",
      );
      // The artwork at that scale: on its first frame, from the memory cache,
      // whole, with nothing under it, and the precache's request the one.
      await scoped(
        tester,
        const NfArtwork(
          url: u,
          kind: ArtworkKind.backdrop,
          width: 960,
          height: 540,
          decodeScale: scale,
        ),
        preset: FormFactorPreset.tv,
        reuse: cache,
      );
      expect(
        [
          tester.widget<Image>(find.byType(Image)).opacity!.value,
          tester.binding.hasScheduledFrame,
          cache.requests.length,
        ],
        [1.0, false, 1],
      );
      expect(await artworkKey(tester), scaled);
      expect(artworkRender(tester), paints..something(pictureAt(1)));
      // A whole artwork of the slide reads another entry, which the precache
      // left empty: it asks for its own decode.
      await scoped(
        tester,
        const NfArtwork(
          url: u,
          kind: ArtworkKind.backdrop,
          width: 960,
          height: 540,
        ),
        preset: FormFactorPreset.tv,
        reuse: cache,
      );
      expect(await artworkKey(tester), whole);
      expect(cache.requests, hasLength(2), reason: 'a request of its own');
    },
  );

  group('the key it decodes', () {
    // Beyond the brief: every input of the key, one slide each. A slide is
    // precached, and then shown by an artwork of the same box, and its key is
    // checked two ways. Against the key that the decode target gives, made here
    // by hand: a precache and an artwork that drifted together would fail it.
    // And against the artwork: it has to show the slide on its first frame, from
    // the precache's one request, which a precache that drifted from the artwork
    // alone would fail.
    for (final slide in _slides) {
      testWidgets('${slide.name}: the artwork shows it from its first frame', (
        tester,
      ) async {
        final target = slide.target;
        final fetched = slide.fetched;
        final cache = FakeArtworkCacheManager(
          files: {
            fetched: [await pngFile(tester, 1600, 1600)],
          },
        );
        final resolver = TaggingArtworkResolver(withKind: true);
        final ctx = await _contextUnder(
          tester,
          cache,
          preset: slide.preset,
          ratio: slide.ratio,
          resolver: resolver,
        );
        await _precached(
          tester,
          () => precacheArtwork(
            ctx,
            url: u,
            kind: slide.kind,
            size: slide.size,
            fit: slide.fit,
            headers: slide.headers,
          ),
        );
        // The precache is in the image cache under the key the app asks for.
        final key = await slide.key(cache);
        expect(
          PaintingBinding.instance.imageCache.statusForKey(key).keepAlive,
          isTrue,
          reason: '${slide.name}: decoded under the key of the app',
        );
        await scoped(
          tester,
          _under(slide.ratio, slide.artwork),
          preset: slide.preset,
          resolver: resolver,
          reuse: cache,
        );
        // From the memory cache: its first frame, whole, with nothing under it,
        // and one request, which is the precache's.
        expect(
          [
            tester.widget<Image>(find.byType(Image)).opacity!.value,
            tester.binding.hasScheduledFrame,
            cache.requestedUrls,
            cache.requests.single.headers,
            resolver.widths,
          ],
          [
            1.0,
            false,
            [fetched],
            slide.headers,
            [target.resolverWidth, target.resolverWidth],
          ],
          reason: slide.name,
        );
        expect(artworkRender(tester), isNot(paints..rect()));
        expect(artworkRender(tester), paints..something(pictureAt(1)));
      });
    }

    testWidgets(
      'a precache holds nothing: the artwork that shows the slide is the only holder of its key',
      (tester) async {
        // Nothing owns a precache, so a hold of its would last for ever, and the
        // decode would never be released (1F Ruling 24).
        final cache = await cacheFor(tester, [u], w: 1280, h: 720);
        final ctx = await _contextUnder(tester, cache);
        await _precached(
          tester,
          () =>
              precacheArtwork(ctx, url: u, kind: _hero.kind, size: _hero.size),
        );
        final key = await _hero.key(cache, url: u);
        final precached = PaintingBinding.instance.imageCache
            .statusForKey(key)
            .keepAlive;
        final heldBefore = ArtworkRegistry.holderCount(key);
        await scoped(
          tester,
          const NfArtwork(
            url: u,
            kind: ArtworkKind.backdrop,
            width: 960,
            height: 540,
          ),
          preset: FormFactorPreset.tv,
          reuse: cache,
        );
        expect(
          [
            precached,
            heldBefore,
            ArtworkRegistry.holderCount(await artworkKey(tester)),
          ],
          [true, 0, 1],
        );
      },
    );

    testWidgets(
      'a slide that is precached again, or while it is on its way, is asked of the cache manager once',
      (tester) async {
        final cache = await cacheFor(tester, [u], w: 1280, h: 720);
        final ctx = await _contextUnder(tester, cache);
        Future<void> precache() =>
            precacheArtwork(ctx, url: u, kind: _hero.kind, size: _hero.size);
        // Two at once, the second while the first is on its way, and one more
        // when the decode is in the image cache.
        await _precached(tester, () => Future.wait([precache(), precache()]));
        await _precached(tester, precache);
        expect(cache.requests.length, 1);
      },
    );
  });

  group('what it does not precache', () {
    // An artwork of the same URL and box shows no picture and asks for none (1F
    // Ruling 11), so a precache of it asks for none either.
    testWidgets(
      'an empty size precaches nothing: the resolver is not asked, and no file is requested',
      (tester) async {
        final resolver = RecordingArtworkResolver();
        final cache = await cacheFor(tester, [u]);
        final ctx = await _contextUnder(tester, cache, resolver: resolver);
        for (final size in const [
          Size.zero,
          Size(0, 540),
          Size(960, 0),
          Size(-1, 540),
          Size(960, -1),
        ]) {
          await _precached(
            tester,
            () => precacheArtwork(
              ctx,
              url: u,
              kind: ArtworkKind.backdrop,
              size: size,
            ),
            reason: '$size completes',
          );
          expect(
            [resolver.widths, cache.requests],
            [isEmpty, isEmpty],
            reason: '$size asks for nothing',
          );
        }
      },
    );

    testWidgets(
      'a size that has no end is the caller\'s mistake: it asserts in debug, and nothing is asked',
      (tester) async {
        final resolver = RecordingArtworkResolver();
        final cache = await cacheFor(tester, [u]);
        final ctx = await _contextUnder(tester, cache, resolver: resolver);
        for (final size in const [
          Size(double.infinity, 540),
          Size(960, double.infinity),
          Size.infinite,
          Size(double.nan, 540),
          Size(960, double.nan),
        ]) {
          expect(
            () => precacheArtwork(
              ctx,
              url: u,
              kind: ArtworkKind.backdrop,
              size: size,
            ),
            // Its own: `artworkDecodeTarget` asserts on such a box too, and what
            // it says is about a box and not about the caller.
            throwsA(
              isA<AssertionError>().having(
                (e) => e.message,
                'message',
                contains('precacheArtwork'),
              ),
            ),
            reason: '$size',
          );
        }
        expect([resolver.widths, cache.requests], [isEmpty, isEmpty]);
      },
    );

    testWidgets(
      'an empty URL precaches nothing: an artwork with none shows no picture, and fetches nothing',
      (tester) async {
        final resolver = RecordingArtworkResolver();
        final cache = await cacheFor(tester, [u]);
        final ctx = await _contextUnder(tester, cache, resolver: resolver);
        await _precached(
          tester,
          () =>
              precacheArtwork(ctx, url: '', kind: _hero.kind, size: _hero.size),
        );
        expect([resolver.widths, cache.requests], [isEmpty, isEmpty]);
      },
    );

    testWidgets('without an NfArtworkScope it says what is missing', (
      tester,
    ) async {
      // As the artwork does: a precache that quietly did nothing would hide that
      // the app has not installed the scope its artwork needs.
      final ctx = await _contextWithoutScope(tester);
      expect(
        () => precacheArtwork(ctx, url: u, kind: _hero.kind, size: _hero.size),
        throwsA(
          isA<FlutterError>().having(
            (e) => e.message,
            'message',
            // It speaks to a caller of `precacheArtwork` as to an artwork.
            allOf(contains('NfArtworkScope'), contains('precacheArtwork')),
          ),
        ),
      );
    });

    testWidgets(
      'with nothing to fetch it needs no scope, as an artwork needs none',
      (tester) async {
        // The scope is looked up once there is something to fetch: an artwork of no
        // URL or of no box asks nothing of it, and nor does a precache of either.
        final ctx = await _contextWithoutScope(tester);
        await _precached(
          tester,
          () =>
              precacheArtwork(ctx, url: '', kind: _hero.kind, size: _hero.size),
          reason: 'an empty URL completes',
        );
        await _precached(
          tester,
          () => precacheArtwork(ctx, url: u, kind: _hero.kind, size: Size.zero),
          reason: 'an empty size completes',
        );
        expect(tester.takeException(), isNull);
      },
    );
  });

  testWidgets(
    'a failed precache completes, reports nothing and caches nothing: the artwork that shows the slide shows its own failure',
    (tester) async {
      // Every URL is a 404.
      final cache = FakeArtworkCacheManager();
      final ctx = await _contextUnder(tester, cache);
      final key = await _hero.key(cache, url: u);
      var onItsWay = false;
      await _precached(tester, () {
        final precache = precacheArtwork(
          ctx,
          url: u,
          kind: _hero.kind,
          size: _hero.size,
        );
        // The key is the one that the load is on: tracked while it is on its way.
        onItsWay = PaintingBinding.instance.imageCache
            .statusForKey(key)
            .pending;
        return precache;
      });
      // The helper has waited for the future, and for the turn of the event loop
      // in which `ResizeImage` evicts the key of a load that failed.
      expect(
        [
          onItsWay,
          tester.takeException(),
          PaintingBinding.instance.imageCache.statusForKey(key).tracked,
          cache.requests.length,
        ],
        [true, isNull, false, 1],
      );

      // Nothing is left of the failure for the artwork to find: it asks again,
      // and its own load fails the same way, which it shows.
      await scoped(
        tester,
        const NfArtwork(
          url: u,
          kind: ArtworkKind.backdrop,
          width: 960,
          height: 540,
        ),
        preset: FormFactorPreset.tv,
        reuse: cache,
      );
      await settle(tester);
      expect(
        [
          find.byIcon(NfIcons.imageOff).evaluate().length,
          cache.requests.length,
        ],
        [1, 2],
      );
    },
  );

  // Plan 3C, Task 3C-10 (Ruling 3C-33, with Ruling 3C-40's R2): what the hero
  // reads of its precache. Both are the kit's own, behind the barrel's show.
  group('the key and what is cached', () {
    testWidgets(
      'artworkKeyOf gives the key an NfArtwork of the same box, fit and headers resolves, and null for an empty URL or box',
      (tester) async {
        for (final slide in _slides) {
          // A file, so the artwork's load stays on its way under the fake clock
          // and its `Image` is there to read.
          final cache = FakeArtworkCacheManager(
            files: {
              slide.fetched: [await pngFile(tester, 64, 64)],
            },
          );
          final resolver = TaggingArtworkResolver(withKind: true);
          final ctx = await _contextUnder(
            tester,
            cache,
            preset: slide.preset,
            ratio: slide.ratio,
            resolver: resolver,
          );
          final key = artworkKeyOf(
            ctx,
            url: u,
            kind: slide.kind,
            size: slide.size,
            fit: slide.fit,
            headers: slide.headers,
          );
          // The key worked out by hand from the decode target, and the key the
          // artwork of that box resolves: a key that drifted from either fails.
          expect(key, await slide.key(cache), reason: slide.name);
          await scoped(
            tester,
            _under(slide.ratio, slide.artwork),
            preset: slide.preset,
            resolver: resolver,
            reuse: cache,
          );
          expect(key, await artworkKey(tester), reason: slide.name);
        }
        // Nothing to fetch, no key: an empty URL, and a box that cannot be
        // drawn in. Neither asks for the scope, which this context has none of.
        final ctx = await _contextWithoutScope(tester);
        for (final (url, size) in const [
          ('', Size(960, 540)),
          (u, Size.zero),
          (u, Size(0, 540)),
          (u, Size(960, 0)),
          (u, Size(-1, 540)),
          (u, Size.infinite),
        ]) {
          expect(
            artworkKeyOf(ctx, url: url, kind: _hero.kind, size: size),
            isNull,
            reason: "'$url' in $size",
          );
        }
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'artworkIsCached is false while a load is pending, though the cache marks it live from its start; true once it has decoded; and false for a failure checked as its future completes',
      (tester) async {
        imageCache
          ..clear()
          ..clearLiveImages();
        // On its way: a cache manager that never answers. The image cache
        // tracks the load as pending, and as live from its start
        // (image_cache.dart:368-369), so live alone says nothing of a decode.
        final silent = _Silent();
        final waiting = await _contextUnder(tester, silent);
        final pendingKey = artworkKeyOf(
          waiting,
          url: u,
          kind: _hero.kind,
          size: _hero.size,
        )!;
        unawaited(
          precacheArtwork(waiting, url: u, kind: _hero.kind, size: _hero.size),
        );
        final onItsWay = imageCache.statusForKey(pendingKey);
        expect(
          [onItsWay.pending, onItsWay.live, artworkIsCached(pendingKey)],
          [true, true, false],
        );
        imageCache.evict(pendingKey);

        // Decoded: kept alive, and cached.
        final cache = await cacheFor(tester, [u], w: 1280, h: 720);
        final decoding = await _contextUnder(tester, cache);
        final decodedKey = artworkKeyOf(
          decoding,
          url: u,
          kind: _hero.kind,
          size: _hero.size,
        )!;
        await _precached(
          tester,
          () => precacheArtwork(
            decoding,
            url: u,
            kind: _hero.kind,
            size: _hero.size,
          ),
        );
        expect(
          [
            imageCache.statusForKey(decodedKey).keepAlive,
            artworkIsCached(decodedKey),
          ],
          [true, true],
        );

        // Failed: every URL is a 404. Read as the precache's future completes,
        // before `ResizeImage`'s eviction microtask, the key is still pending
        // and live, and so not cached; after that turn it is untracked.
        final failing = FakeArtworkCacheManager();
        final failingAt = await _contextUnder(tester, failing);
        final failedKey = artworkKeyOf(
          failingAt,
          url: u,
          kind: _hero.kind,
          size: _hero.size,
        )!;
        ImageCacheStatus? atItsEnd;
        bool? cachedAtItsEnd;
        await _precached(
          tester,
          () =>
              precacheArtwork(
                failingAt,
                url: u,
                kind: _hero.kind,
                size: _hero.size,
              ).then((_) {
                atItsEnd = imageCache.statusForKey(failedKey);
                cachedAtItsEnd = artworkIsCached(failedKey);
              }),
        );
        expect(
          [atItsEnd!.pending, atItsEnd!.live, cachedAtItsEnd],
          [true, true, false],
        );
        expect(imageCache.statusForKey(failedKey).tracked, isFalse);
        expect(failing.requests, hasLength(1));
      },
    );
  });

  // The kit keeps the builder it shares with `NfArtwork` to itself (1F Ruling 3),
  // and the file is exported with a `show` list, as the other artwork files are.
  test('the barrel exports precacheArtwork, with a show list, and keeps the shared builder to the kit', () {
    final exports = barrelExports();
    expect(exports['src/artwork/precache_artwork.dart'], {'precacheArtwork'});
    expect(
      exports.keys.where((path) => path.endsWith('artwork_provider.dart')),
      isEmpty,
    );
  });
}

/// The slide of the hero, which the tests that are not about a key's inputs
/// precache: the backdrop of a TV's whole window.
const _Slide _hero = _Slide(
  'the next hero slide',
  ArtworkKind.backdrop,
  Size(960, 540),
  preset: FormFactorPreset.tv,
);

/// The slides that the key test precaches: each changes one input of the key,
/// and between them they use every kind and every device class's pixel ratio.
const List<_Slide> _slides = [
  _Slide(
    'a poster, cropped to fill, on a phone',
    ArtworkKind.poster,
    Size(112, 168),
  ),
  _Slide(
    'a backdrop in a box taller than its source, on a tablet',
    ArtworkKind.backdrop,
    Size(200, 400),
    preset: FormFactorPreset.tabletPortrait,
  ),
  _Slide(
    'a logo, contained, on a desktop',
    ArtworkKind.logo,
    Size(200, 80),
    preset: FormFactorPreset.desktop,
    fit: BoxFit.contain,
  ),
  _Slide(
    'a still, fitted to its height, on a phone on its side',
    ArtworkKind.still,
    Size(160, 90),
    preset: FormFactorPreset.phoneLandscape,
    fit: BoxFit.fitHeight,
  ),
  _Slide(
    'a card, filled, on a TV',
    ArtworkKind.card,
    Size(480, 270),
    preset: FormFactorPreset.tv,
    fit: BoxFit.fill,
  ),
  _Slide(
    'a poster with a plugin\'s headers, on a tablet',
    ArtworkKind.poster,
    Size(150, 225),
    preset: FormFactorPreset.tabletPortrait,
    headers: {'Referer': 'https://site.example/'},
  ),
  _Slide(
    'a backdrop under an app that sets the pixel ratio its own way',
    ArtworkKind.backdrop,
    Size(300, 169),
    ratio: 2.5,
  ),
  // An avatar has a poster's aspect, so it decodes as a poster does, and only
  // the kind that the resolver is asked for tells it from one: TMDB has other
  // sizes for a profile.
  _Slide(
    'an avatar, cropped to fill, on a phone',
    ArtworkKind.avatar,
    Size(72, 72),
  ),
  // The hero's likely form: an artwork that fills the slot it is given, a
  // 960 × 540 box on a TV, which `precacheArtwork` is given the size of.
  _Slide(
    'an expanding artwork in a 960 × 540 slot, on a TV',
    ArtworkKind.backdrop,
    Size(960, 540),
    preset: FormFactorPreset.tv,
    expand: true,
  ),
  // In a 16:9 slot the width sets the decode and the resolver's width, so a
  // height that came out a dp short would not show. In a slot taller than its
  // source the height sets them.
  _Slide(
    'an expanding artwork in a slot taller than its source, on a desktop',
    ArtworkKind.backdrop,
    Size(600, 540),
    preset: FormFactorPreset.desktop,
    expand: true,
  ),
];

/// What a test precaches and then shows: the artwork's inputs, and the key that
/// the app asks the image cache for, which it works out by hand.
class _Slide {
  const _Slide(
    this.name,
    this.kind,
    this.size, {
    this.preset = FormFactorPreset.phonePortrait,
    this.fit = BoxFit.cover,
    this.headers,
    this.ratio,
    this.expand = false,
  });

  final String name;
  final ArtworkKind kind;
  final Size size;
  final FormFactorPreset preset;
  final BoxFit fit;
  final Map<String, String>? headers;

  /// The pixel ratio of a `MediaQuery` that the app sets in its own way, which is
  /// not the view's; null when the app leaves the view's.
  final double? ratio;

  /// Whether the artwork fills a slot of [size], as `NfArtwork.expand` does,
  /// instead of being given [size].
  final bool expand;

  /// The decode that the artwork of this slide asks for.
  ArtworkDecodeTarget get target => artworkDecodeTarget(
    box: size,
    devicePixelRatio: ratio ?? preset.devicePixelRatio,
    kind: kind,
    fit: fit,
  );

  /// The artwork that shows this slide: one given its box, or one that fills a
  /// slot of that size.
  Widget get artwork => expand
      ? SizedBox(
          width: size.width,
          height: size.height,
          child: NfArtwork.expand(
            url: u,
            kind: kind,
            fit: fit,
            headers: headers,
          ),
        )
      : NfArtwork(
          url: u,
          kind: kind,
          width: size.width,
          height: size.height,
          fit: fit,
          headers: headers,
        );

  /// The URL that a [TaggingArtworkResolver] that tags the kind gives [u] for
  /// this slide.
  String get fetched => '$u?k=${kind.name}&w=${target.resolverWidth}';

  /// The key of the image cache for this slide, as the app asks for it: the
  /// provider of [url] (the URL that the resolver gave, by default) in the
  /// decode that [target] gives.
  Future<Object> key(FakeArtworkCacheManager cache, {String? url}) {
    final t = target;
    return ResizeImage(
      NfArtworkImage(url ?? fetched, cacheManager: cache, headers: headers),
      width: t.width,
      height: t.height,
      policy: t.policy,
      allowUpscaling: false,
    ).obtainKey(ImageConfiguration.empty);
  }
}

/// [child] in a `MediaQuery` of the pixel ratio [ratio], or as it is when [ratio]
/// is null.
Widget _under(double? ratio, Widget child) => ratio == null
    ? child
    : Builder(
        builder: (context) => MediaQuery(
          data: MediaQuery.of(context).copyWith(devicePixelRatio: ratio),
          child: child,
        ),
      );

/// The context of a widget under the artwork scope that [scoped] pumps, laid out
/// like [preset] and under a `MediaQuery` of the pixel ratio [ratio] when there
/// is one, which is what a hero calls `precacheArtwork` with.
Future<BuildContext> _contextUnder(
  WidgetTester tester,
  FakeArtworkCacheManager cache, {
  FormFactorPreset preset = FormFactorPreset.tv,
  double? ratio,
  RecordingArtworkResolver? resolver,
}) async {
  late BuildContext context;
  await scoped(
    tester,
    _under(
      ratio,
      Builder(
        builder: (c) {
          context = c;
          return const SizedBox();
        },
      ),
    ),
    preset: preset,
    resolver: resolver,
    reuse: cache,
  );
  return context;
}

/// The context of a widget that has no artwork scope above it, which a hero
/// would call `precacheArtwork` with in an app that has not installed one.
Future<BuildContext> _contextWithoutScope(WidgetTester tester) async {
  late BuildContext context;
  await pumpKit(
    tester,
    Builder(
      builder: (c) {
        context = c;
        return const SizedBox();
      },
    ),
  );
  return context;
}

/// Waits, in real time, for the precache that [precache] starts, and fails the
/// test when it has not completed within [realTimeGuard]: a precache that never
/// ended would otherwise hold the test for the binding's timeout, ten minutes.
///
/// [precache] is called inside `runAsync`, which a load that runs in real time
/// needs. The event loop then takes one more turn, so that what a load leaves for
/// after its end has run when the test looks at the image cache: `ResizeImage`
/// evicts the key of a load that failed in a microtask. [reason] says what the
/// test waited for, when the failure should name it.
Future<void> _precached(
  WidgetTester tester,
  Future<void> Function() precache, {
  String? reason,
}) async {
  final completed = await tester.runAsync(() async {
    final done = await precache()
        .then((_) => true)
        .timeout(realTimeGuard, onTimeout: () => false);
    await Future<void>.delayed(Duration.zero);
    return done;
  });
  expect(
    completed,
    isTrue,
    reason: reason ?? 'the precache completes within $realTimeGuard',
  );
}

/// A cache manager that never answers: every URL's stream waits for ever, so a
/// load of it stays on its way.
class _Silent extends ScriptedArtworkCacheManager {
  @override
  Stream<FileResponse>? streamFor(String url, Map<String, String>? headers) =>
      StreamController<FileResponse>().stream;
}
