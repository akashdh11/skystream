// The builder that `NfArtwork` and `precacheArtwork` both make their provider
// with, and the rule for what neither of them fetches (1F Rulings 11 and 28).

import 'package:flutter/painting.dart' show BoxFit, Size;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart';
import 'package:nightfall/src/artwork/artwork_provider.dart';
import 'package:nightfall/src/artwork/nf_artwork_image.dart'
    show NfArtworkImage;

import '../support/artwork_fixtures.dart';
import '../support/fake_cache_manager.dart';

void main() {
  group('buildArtworkProvider', () {
    test('makes the provider from the inputs it is given, with no tree to read: no widget, no scope and no MediaQuery', () {
      // A plain test. The builder takes the resolver, the cache manager and the
      // pixel ratio as arguments, so that what a caller keeps its decision on is
      // all that the decode depends on (1F Ruling 28): were it to read the tree
      // again, this call would not compile.
      final resolver = TaggingArtworkResolver(withKind: true);
      final cache = FakeArtworkCacheManager();
      const box = Size(300, 169);
      const headers = {'Referer': 'https://site.example/'};
      final (:target, :image) = buildArtworkProvider(
        resolver: resolver,
        cacheManager: cache,
        devicePixelRatio: 2.5,
        url: u,
        kind: ArtworkKind.backdrop,
        size: box,
        fit: BoxFit.cover,
        headers: headers,
      );
      final decode = artworkDecodeTarget(
        box: box,
        devicePixelRatio: 2.5,
        kind: ArtworkKind.backdrop,
      );
      // The width that the resolver is asked for is the drawn one, and not the
      // rung of the ladder that the decode is put on.
      expect(decode.resolverWidth, isNot(decode.width));
      final fetched = image.imageProvider as NfArtworkImage;
      expect(
        [
          target,
          image.width,
          image.height,
          image.policy,
          image.allowUpscaling,
          fetched.url,
          identical(fetched.cacheManager, cache),
          fetched.headers,
          resolver.widths,
        ],
        [
          decode,
          decode.width,
          decode.height,
          decode.policy,
          false,
          '$u?k=backdrop&w=${decode.resolverWidth}',
          true,
          headers,
          [decode.resolverWidth],
        ],
      );
    });

    // Plan 3S's decision 8. A phone's hero is 500 dp high, so its backdrop is
    // drawn 889 dp wide, 2,667 px at 3x, and decodes at a part of that. The
    // resolver is asked for the width it needs then, or TMDB would send the
    // original file for a decode that its w1280 serves.
    test('a decode scale asks the resolver for no more than it decodes: the drawn width at that scale, not put on the ladder', () {
      final resolver = RecordingArtworkResolver();
      final (:target, :image) = buildArtworkProvider(
        resolver: resolver,
        cacheManager: FakeArtworkCacheManager(),
        devicePixelRatio: 3,
        url: u,
        kind: ArtworkKind.backdrop,
        size: const Size(390, 500),
        fit: BoxFit.cover,
        headers: null,
        decodeScale: 0.45,
      );
      expect(resolver.widths, [1200]);
      expect(target.resolverWidth, 1200);
      expect(image.width, quantizeDecodeWidth(1200));
      expect(image.width, isNot(1200), reason: 'the decode is on the ladder');
    });
  });

  // One rule, made once: `NfArtwork` and `precacheArtwork` both ask it, so a
  // change to it reaches both (1F Ruling 11).
  group('what artwork fetches', () {
    const box = Size(112, 168);

    test('a URL and a box that a picture can be drawn in', () {
      expect(
        [
          hasArtworkUrl(u),
          isDrawableArtworkBox(box),
          hasArtworkToFetch(u, box),
        ],
        [true, true, true],
      );
    });

    test('a URL that is missing or empty names no picture', () {
      for (final url in const <String?>[null, '']) {
        expect(hasArtworkUrl(url), isFalse, reason: '$url');
      }
      expect(hasArtworkToFetch('', box), isFalse);
    });

    test(
      'a box that is empty, or has a side that has no end, cannot be drawn in',
      () {
        for (final bad in const [
          Size.zero,
          Size(0, 168),
          Size(112, 0),
          Size(-1, 168),
          Size(112, -1),
          Size(double.infinity, 168),
          Size(112, double.infinity),
          Size.infinite,
          Size(double.nan, 168),
          Size(112, double.nan),
        ]) {
          expect(
            [isDrawableArtworkBox(bad), hasArtworkToFetch(u, bad)],
            [false, false],
            reason: '$bad',
          );
        }
      },
    );

    test('a box smaller than a pixel can be drawn in: it decodes at one', () {
      expect(isDrawableArtworkBox(const Size(0.4, 0.4)), isTrue);
    });
  });

  // `NfArtwork` asks the two halves of the rule for its placeholder as well: a
  // box that cannot be drawn in shows the surface, whole, and only a box that can
  // shows the title of artwork that has no URL.
  testWidgets(
    'no URL in a box that cannot be drawn in shows the surface and not the title',
    (tester) async {
      await scoped(
        tester,
        const NfArtwork(
          url: null,
          kind: ArtworkKind.poster,
          width: 0,
          height: 168,
          fallbackTitle: 'Hollow Peak',
        ),
      );
      expect(find.text('HOLLOW PEAK'), findsNothing);
      // The same artwork, in a box that can be drawn in, shows it.
      await scoped(
        tester,
        const NfArtwork(
          url: null,
          kind: ArtworkKind.poster,
          width: 112,
          height: 168,
          fallbackTitle: 'Hollow Peak',
        ),
      );
      expect(find.text('HOLLOW PEAK'), findsOneWidget);
    },
  );
}
