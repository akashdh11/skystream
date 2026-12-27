// The soft colour that a title's page takes from its picture (`artworkTintOf`): one
// hue of the picture, always as dark, and none from a picture without a colour.
//
// Real decoding and the isolate run inside `runAsync` (1F Ruling 12).

import 'dart:typed_data' show Uint8List;

import 'package:flutter/painting.dart';
import 'package:flutter/widgets.dart' show BuildContext, SizedBox;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart';
import 'package:nightfall/src/artwork/artwork_tint.dart' show tintOf;

import '../support/artwork_fixtures.dart';
import '../support/contrast.dart';
import '../support/fake_cache_manager.dart';

const Color _black = Color(0xFF000000);
const Size _box = Size(800, 450);

/// The pixels of a picture that has so many of each colour.
Uint8List _pixels(Map<Color, int> colors) => Uint8List.fromList([
  for (final MapEntry(key: color, value: count) in colors.entries)
    for (var i = 0; i < count; i++)
      for (final part in [color.r, color.g, color.b, color.a])
        (part * 255).round(),
]);

double _hueOf(Color color) => HSVColor.fromColor(color).hue;

/// The tint of a picture on a page as black as the app's.
Color _tintOf(Uint8List pixels) => tintOf(pixels, ground: _black);

void main() {
  test(
    'a picture without a colour has none: black, white, grey and a film that '
    'was scanned a little warm',
    () {
      for (final color in const [
        _black,
        Color(0xFFFFFFFF),
        Color(0xFF808080),
        Color(0xFF7E7D7B),
      ]) {
        expect(_tintOf(_pixels({color: 500})), _black, reason: '$color');
      }
      expect(_tintOf(Uint8List(0)), _black);
      // Nothing is drawn there, whatever its colour says.
      expect(_tintOf(_pixels({const Color(0x00FF0000): 500})), _black);
    },
  );

  test(
    'every picture with a colour, the brightest and the most coloured too, has '
    'one of its own hue that is as dark, and the quietest ink reads on it',
    () {
      for (final color in const [
        Color(0xFFFF0000),
        Color(0xFFFF7A00),
        Color(0xFFFFFF00),
        Color(0xFF00FF00),
        Color(0xFF00FFFF),
        Color(0xFF0000FF),
        Color(0xFFFF00FF),
        Color(0xFFC08040),
        Color(0xFF6B2D3E),
        Color(0xFF1E3A5F),
        Color(0xFFFFE0C0),
      ]) {
        final tint = _tintOf(_pixels({color: 500}));
        expect(tint.a, 1);
        expect(
          tint.computeLuminance(),
          inInclusiveRange(.0075, .0091),
          reason: '$color gives $tint',
        );
        const colors = NfColors();
        expect(
          contrastRatio(colors.text3, tint),
          greaterThanOrEqualTo(4.5),
          reason: '$color',
        );
        final apart = (_hueOf(tint) - _hueOf(color)).abs();
        expect(
          apart > 180 ? 360 - apart : apart,
          // A dark blue has its hue a little elsewhere to the eye than in HSV.
          lessThan(35),
          reason: '$color gives $tint',
        );
      }
    },
  );

  test('the hue is that of the most of it, not the mean of all', () {
    // The mean of a red and a green is a brown that isn't in the picture.
    final tint = _tintOf(
      _pixels({
        const Color(0xFFB02020): 300,
        const Color(0xFF20A040): 200,
        const Color(0xFF101010): 400,
        const Color(0xFFF0F0F0): 100,
      }),
    );
    expect(tint.r, greaterThan(tint.g * 1.8));
    expect(tint.r, greaterThan(tint.b * 1.8));
  });

  test(
    'a picture that is grey but for a tone that is seen has one, so that its '
    'page isn\'t black beside the others',
    () {
      // Most of it dark, the rest of it a mist with a little green in it.
      final tint = _tintOf(
        _pixels({
          const Color(0xFF141615): 350,
          const Color(0xFF38403B): 350,
          const Color(0xFF7C8A82): 250,
          const Color(0xFFD8DEDA): 50,
        }),
      );
      expect(tint.computeLuminance(), greaterThan(.004));
      expect(tint.g, greaterThan(tint.r * 1.4));
      expect(tint.g, greaterThan(tint.b * 1.2));
    },
  );

  test('a little colour gives a little of it, and never a jump', () {
    double light(int red) => _tintOf(
      _pixels({
        const Color(0xFF404040): 1000 - red,
        const Color(0xFFB02020): red,
      }),
    ).computeLuminance();
    var last = 0.0;
    for (var red = 0; red <= 400; red += 4) {
      final now = light(red);
      expect(now, greaterThanOrEqualTo(last), reason: '$red');
      expect(now - last, lessThan(.0025), reason: '$red');
      last = now;
    }
    expect(light(0), 0);
    expect(last, greaterThan(.0075));
    // One that no screen shows is none: a page would draw it for nothing.
    for (var red = 0; red <= 120; red++) {
      final tint = _tintOf(
        _pixels({
          const Color(0xFF404040): 1000 - red,
          const Color(0xFFB02020): red,
        }),
      );
      if (tint.toARGB32() == _black.toARGB32()) {
        expect(tint, _black, reason: '$red');
      }
    }
  });

  testWidgets('it is read off the file that the picture on the page has, once, '
      'and leaves nothing in the image cache', (tester) async {
    final cache = FakeArtworkCacheManager(
      files: {
        u: [await pngFile(tester, 1280, 720, color: const Color(0xFFC08040))],
        otherUrl: [
          await pngFile(tester, 780, 1170, color: const Color(0xFF777777)),
        ],
      },
    );
    final context = await _contextUnder(tester, cache);
    final images = PaintingBinding.instance.imageCache;
    final before = (images.currentSize, images.liveImageCount);

    final brown = await _tint(tester, context, u);
    expect(brown, _tintOf(_pixels({const Color(0xFFC08040): 1})));
    expect(await _tint(tester, context, otherUrl), _black);
    expect((images.currentSize, images.liveImageCount), before);
    expect(cache.requestedUrls, [u, otherUrl]);
  });

  testWidgets(
    'a picture that can\'t be loaded, no address and an empty box tell '
    'nothing',
    (tester) async {
      final cache = FakeArtworkCacheManager();
      final context = await _contextUnder(tester, cache);

      expect(await _tint(tester, context, missingUrl), isNull);
      expect(await _tint(tester, context, ''), isNull);
      expect(await _tint(tester, context, u, size: Size.zero), isNull);
      expect(cache.requestedUrls, [missingUrl]);
      expect(tester.takeException(), isNull);
    },
  );
}

Future<Color?> _tint(
  WidgetTester tester,
  BuildContext context,
  String url, {
  Size size = _box,
}) => tester.runAsync<Color?>(
  () => artworkTintOf(
    context,
    url: url,
    kind: ArtworkKind.backdrop,
    size: size,
  ).timeout(realTimeGuard, onTimeout: () => fail('no answer for $url')),
);

Future<BuildContext> _contextUnder(
  WidgetTester tester,
  FakeArtworkCacheManager cache,
) async {
  const inside = SizedBox();
  await scoped(tester, inside, reuse: cache);
  return tester.element(find.byWidget(inside));
}
