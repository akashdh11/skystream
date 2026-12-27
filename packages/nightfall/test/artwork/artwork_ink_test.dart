// Whether a logo is dark or light ink drawn on nothing (`artworkInkOf`), which is lost
// on a ground like itself.
//
// Real decoding runs inside `runAsync` (1F Ruling 12).
import 'dart:typed_data' show Uint8List;
import 'dart:ui' show Brightness;

import 'package:flutter/painting.dart';
import 'package:flutter/widgets.dart' show BuildContext, SizedBox;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart';
import 'package:nightfall/src/artwork/artwork_ink.dart' show inkOf;

import '../support/artwork_fixtures.dart';
import '../support/fake_cache_manager.dart';

const Color _none = Color(0x00000000);
const Color _black = Color(0xFF000000);
const Color _white = Color(0xFFFFFFFF);
const Color _red = Color(0xFFE02020);

/// The pixels of a logo that has so many of each colour.
Uint8List _pixels(Map<Color, int> colors) => Uint8List.fromList([
  for (final MapEntry(key: color, value: count) in colors.entries)
    for (var i = 0; i < count; i++)
      for (final part in [color.r, color.g, color.b, color.a])
        (part * 255).round(),
]);

void main() {
  test('dark letters on nothing are dark ink and white ones light, with a little of '
      'another colour too', () {
    for (final (pixels, ink) in [
      ({_none: 60, _black: 40}, Brightness.dark),
      ({_none: 60, const Color(0xFF1B2A41): 40}, Brightness.dark),
      ({_none: 60, _black: 34, _red: 6}, Brightness.dark),
      ({_none: 60, _white: 40}, Brightness.light),
      ({_none: 60, const Color(0xFFFFD54F): 34, _black: 6}, Brightness.light),
    ]) {
      expect(inkOf(_pixels(pixels)), ink, reason: '$pixels');
    }
  });

  test('a logo with a ground of its own is lost nowhere, nor one of both inks, of a '
      'colour between them, or with nothing drawn', () {
    for (final pixels in [
      {_black: 100},
      {_white: 60, _black: 40},
      // Round corners alone are no missing ground.
      {_none: 8, _black: 92},
      {_none: 60, _black: 20, _white: 20},
      {_none: 60, _red: 40},
      {_none: 100},
      <Color, int>{},
    ]) {
      expect(inkOf(_pixels(pixels)), isNull, reason: '$pixels');
    }
  });

  testWidgets(
    'it is read off the file that the logo on the page has, once, and '
    'leaves nothing in the image cache; one that can\'t be loaded tells nothing',
    (tester) async {
      final cache = FakeArtworkCacheManager(
        files: {
          u: [await pngFile(tester, 128, 128, color: _black)],
        },
      );
      const inside = SizedBox();
      await scoped(tester, inside, reuse: cache);
      final context = tester.element(find.byWidget(inside));
      final images = PaintingBinding.instance.imageCache;
      final before = (images.currentSize, images.liveImageCount);

      // Black all over: a ground of its own.
      expect(await _ink(tester, context, u), isNull);
      expect(await _ink(tester, context, missingUrl), isNull);
      expect(await _ink(tester, context, ''), isNull);
      expect((images.currentSize, images.liveImageCount), before);
      expect(cache.requestedUrls, [u, missingUrl]);
      expect(tester.takeException(), isNull);
    },
  );
}

Future<Brightness?> _ink(
  WidgetTester tester,
  BuildContext context,
  String url,
) => tester.runAsync<Brightness?>(
  () => artworkInkOf(
    context,
    url: url,
    kind: ArtworkKind.logo,
    size: const Size.square(44),
  ).timeout(realTimeGuard, onTimeout: () => fail('no answer for $url')),
);
