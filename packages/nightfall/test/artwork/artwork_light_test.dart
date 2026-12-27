import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/src/artwork/artwork_light.dart'
    show posterLightTarget, softened;
import 'package:nightfall/src/artwork/nf_artwork_image.dart'
    show NfArtworkImage;

import '../support/artwork_fixtures.dart';
import '../support/fake_cache_manager.dart';

/// A picture of [width] by [height] pixels, white over black.
Future<ui.Image> _halves(int width, int height) {
  final recorder = ui.PictureRecorder();
  final (w, h) = (width.toDouble(), height.toDouble());
  ui.Canvas(recorder)
    ..drawRect(
      ui.Rect.fromLTWH(0, 0, w, h),
      ui.Paint()..color = const Color(0xFF000000),
    )
    ..drawRect(
      ui.Rect.fromLTWH(0, 0, w, h / 2),
      ui.Paint()..color = const Color(0xFFFFFFFF),
    );
  return recorder.endRecording().toImage(width, height);
}

void main() {
  testWidgets(
    'a softened picture has its size, its colours where they were and '
    'no edge between them',
    (tester) async {
      await tester.runAsync(() async {
        final sharp = await _halves(48, 72);
        final soft = await softened(sharp);
        expect((soft.width, soft.height), (48, 72));
        final bytes = (await soft.toByteData())!;
        final down = [
          for (var y = 0; y < 72; y++) bytes.getUint8((y * 48 + 24) * 4),
        ];
        expect(down.first, greaterThan(240));
        expect(down.last, lessThan(15));
        for (var y = 1; y < 72; y++) {
          expect(down[y], lessThanOrEqualTo(down[y - 1] + 1), reason: '$y');
          expect(down[y - 1] - down[y], lessThan(24), reason: '$y');
        }
        sharp.dispose();
        soft.dispose();
      });
    },
  );

  testWidgets('the soft picture of an address is another one than the sharp to '
      'the image cache, and both come of one address', (tester) async {
    final file = await pngFile(tester, 200, 300);
    final cache = FakeArtworkCacheManager(
      files: {
        u: [file],
      },
    );
    final sharp = NfArtworkImage(u, cacheManager: cache);
    final soft = NfArtworkImage(u, cacheManager: cache, isSoft: true);
    const light = posterLightTarget;
    expect(soft, isNot(sharp));
    expect(soft, NfArtworkImage(u, cacheManager: cache, isSoft: true));
    final sizes = await tester.runAsync(() async {
      Future<(int, int)> load(ImageProvider image) {
        final done = Completer<(int, int)>();
        image
            .resolve(ImageConfiguration.empty)
            .addListener(
              ImageStreamListener(
                (info, _) =>
                    done.complete((info.image.width, info.image.height)),
                onError: done.completeError,
              ),
            );
        return done.future.timeout(const Duration(seconds: 5));
      }

      return [
        await load(sharp),
        await load(
          ResizeImage(
            soft,
            width: light.width,
            height: light.height,
            policy: light.policy,
          ),
        ),
      ];
    });
    expect(sizes, [(200, 300), (48, 72)]);
    expect(cache.requestedUrls, [u, u]);
  });
}
