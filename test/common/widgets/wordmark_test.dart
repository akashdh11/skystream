// The app's wordmark (the owner, 26 and 27 December 2026): "SkyStream", as the app is
// written, beside the cloud of the app's icon, alone.
import 'dart:math' as math;
import 'dart:ui' show ImageByteFormat;

import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/common/widgets/wordmark.dart';

import '../../support/app_golden.dart';

const _cloud = 'assets/images/wordmark.png';

void main() {
  setUpAll(loadAppTestFonts);

  Future<void> pump(WidgetTester tester, {bool markOnly = false}) =>
      pumpAppScreen(tester, Center(child: Wordmark(markOnly: markOnly)));

  testWidgets("it is the icon's cloud and the app's name as it is written", (
    tester,
  ) async {
    await pump(tester);
    expect(find.text('SkyStream'), findsOneWidget);
    final icon = tester.widget<Image>(find.byType(Image));
    expect(icon.image, const ExactAssetImage(_cloud));
    // Drawn, and not still on its way.
    expect(tester.widget<RawImage>(find.byType(RawImage)).image, isNotNull);

    final word = tester.getRect(find.byType(Wordmark));
    final mark = tester.getRect(find.byType(Image));
    expect(mark.size, const Size(Wordmark.markWidth, Wordmark.height));
    expect(word.height, Wordmark.height);
    expect(
      word.width,
      closeTo(Wordmark.widthOf(tester.element(find.byType(Wordmark))), .1),
    );
    // The name stands on the cloud's middle, 8 dp after it.
    expect(tester.getRect(find.text('SkyStream')).left - mark.right, 8);
    expect(
      tester.getCenter(find.text('SkyStream')).dy,
      closeTo(mark.center.dy, .1),
    );
  });

  testWidgets(
    'its cloud stands alone where a window has no room for the name',
    (tester) async {
      await pump(tester, markOnly: true);
      expect(find.byType(Text), findsNothing);
      // Still there for the second test of a file (`loadAppTestFonts`).
      expect(tester.widget<RawImage>(find.byType(RawImage)).image, isNotNull);
      expect(
        tester.getSize(find.byType(Wordmark)),
        const Size(Wordmark.markWidth, Wordmark.height),
      );
    },
  );

  testWidgets('nothing stands behind it or round it', (tester) async {
    await pump(tester);
    for (final type in [DecoratedBox, ColoredBox, CustomPaint, ClipPath]) {
      expect(
        find.descendant(of: find.byType(Wordmark), matching: find.byType(type)),
        findsNothing,
        reason: '$type',
      );
    }
  });

  testWidgets(
    'it is the cloud alone, cut to its own edges, with no shadow under it, '
    'and sharp at four pixels to a dp',
    (tester) async {
      await tester.runAsync(() async {
        final data = await rootBundle.load(_cloud);
        final image = await decodeImageFromList(data.buffer.asUint8List());
        final (width, height) = (image.width, image.height);
        expect(width, greaterThanOrEqualTo(Wordmark.markWidth * 4));
        // As wide as its box, and not quite as high.
        expect(
          Wordmark.markWidth * height / width,
          inInclusiveRange(Wordmark.height - 3, Wordmark.height),
        );
        final pixels = (await image.toByteData(
          format: ImageByteFormat.rawStraightRgba,
        ))!;
        int alpha(int x, int y) => pixels.getUint8((y * width + x) * 4 + 3);
        final (right, foot) = (width - 1, height - 1);
        for (final (x, y) in [(0, 0), (right, 0), (0, foot), (right, foot)]) {
          expect(alpha(x, y), 0, reason: 'the corner at $x, $y');
        }
        // The cloud reaches each side.
        expect([
          for (final x in [0, right])
            [for (var y = 0; y < height; y++) alpha(x, y)].any((a) => a > 24),
          for (final y in [0, foot])
            [for (var x = 0; x < width; x++) alpha(x, y)].any((a) => a > 24),
        ], everyElement(isTrue));
        // Its darkest colour is a deep violet, and a shadow is black.
        var darkest = 255;
        for (var at = 0; at < width * height * 4; at += 4) {
          if (pixels.getUint8(at + 3) == 0) continue;
          final brightest = [
            for (var i = 0; i < 3; i++) pixels.getUint8(at + i),
          ].reduce(math.max);
          darkest = math.min(darkest, brightest);
        }
        expect(darkest, greaterThan(60));
        image.dispose();
      });
    },
  );
}
