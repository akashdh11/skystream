import 'dart:async' show Completer;
import 'dart:convert' show base64Decode;
import 'dart:io' show ProcessInfo, gzip;
import 'dart:typed_data' show Uint8List;
import 'dart:ui' as ui show ImmutableBuffer, TargetImageSize;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart' show ArtworkKind;
import 'package:nightfall/src/artwork/artwork_provider.dart'
    show buildArtworkProvider;
import 'package:nightfall/src/artwork/artwork_resize.dart' show decodeAndLetGo;

import '../support/artwork_fixtures.dart'
    show RecordingArtworkResolver, twoFrameGifBase64, writeTemp;
import '../support/fake_cache_manager.dart' show FakeArtworkCacheManager;

/// A progressive JPEG of one colour, 1920 by 1080, with as many pixels for its
/// colours as for its light: its decoder holds 12.5 MB. Packed with gzip.
const String _jpeg =
    'H4sIAAAAAAAC/+3bPU7DMBiA4e+z+enQwZbgAL0CCx0qRaiSJZiydMnCzEBnL0hVbtADcA'
    'Y2JFbUoUfoz9K9M7NxEBICAkHM75N3ifMpyQHstEo7cVfhMoiqiOZL0lbGUp6PwuisDBeh'
    'mpTXcVnH6TS+PDzNl+lv8kt0UlXxJu7rep/+51l872B4PLPqxXi1XtNCTt9+9RPbLOu3ZU'
    '0b6VsV46zLd/czAQAAAAAAAAAAAAAAAAAAAAAA7dJCTtzXrfm7tJGequihuRs0E759wqoW'
    '+uuE+Zj48StHhemY0GKQJ96PC4jNT9z29pGIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiFrrOA'
    'vgOs8CuM6d/s3E+hUqdOAq+mAAAA==';

List<int> _bytes() => gzip.decode(base64Decode(_jpeg));

/// The app's memory, in MB.
double _memory() => ProcessInfo.currentRss / (1 << 20);

void main() {
  // Read on a TV, 28 December 2026: a title's page took 14 MB more for as long as
  // it lay at rest, and for a while after it was left.
  testWidgets('a picture that is there has left nothing of its decoder', (
    tester,
  ) async {
    final file = await writeTemp(_bytes());
    final cache = FakeArtworkCacheManager(
      files: {
        for (var at = 0; at < 13; at++) 'https://img.example/$at.jpg': [file],
      },
    );
    Future<void> show(int at) async {
      final (target: _, :image) = buildArtworkProvider(
        resolver: RecordingArtworkResolver(),
        cacheManager: cache,
        devicePixelRatio: 1,
        url: 'https://img.example/$at.jpg',
        kind: ArtworkKind.backdrop,
        size: const Size(64, 36),
        fit: BoxFit.cover,
        headers: null,
      );
      await tester.runAsync(() {
        final shown = Completer<void>();
        image
            .resolve(ImageConfiguration.empty)
            .addListener(
              ImageStreamListener((info, _) {
                info.dispose();
                shown.complete();
              }, onError: shown.completeError),
            );
        return shown.future;
      });
    }

    // The first ones bring the engine's own along.
    await show(0);
    await show(1);
    await show(2);
    final before = _memory();
    for (var at = 3; at < 13; at++) {
      await show(at);
    }
    // Ten decoders are 125 MB.
    expect(_memory() - before, lessThan(50));
  });

  testWidgets('its codec gives what Flutter\'s gives', (tester) async {
    Future<(int, int, int, int)> of(
      ImageDecoderCallback decode,
      List<int> bytes,
      ui.TargetImageSize? size,
    ) async {
      final buffer = await ui.ImmutableBuffer.fromUint8List(
        Uint8List.fromList(bytes),
      );
      final codec = await decode(
        buffer,
        getTargetSize: size == null ? null : (_, _) => size,
      );
      final image = (await codec.getNextFrame()).image;
      final found = (
        image.width,
        image.height,
        codec.frameCount,
        codec.repetitionCount,
      );
      image.dispose();
      codec.dispose();
      expect(buffer.debugDisposed, isTrue);
      return found;
    }

    await tester.runAsync(() async {
      final flutters = PaintingBinding.instance.instantiateImageCodecWithSize;
      for (final (bytes, size) in [
        (_bytes(), null),
        (_bytes(), const ui.TargetImageSize(width: 64)),
        (_bytes(), const ui.TargetImageSize(width: 64, height: 64)),
        (base64Decode(twoFrameGifBase64), null),
      ]) {
        expect(
          await of(decodeAndLetGo, bytes, size),
          await of(flutters, bytes, size),
        );
      }
      await expectLater(of(decodeAndLetGo, [1, 2, 3], null), throwsException);
    });
  });
}
