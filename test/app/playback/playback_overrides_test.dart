/// What Android's engine knows of the device reaches the app: how large the
/// screen really is, and what it decodes.
library;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/app/playback/playback_overrides.dart';
import 'package:skystream/common/device/screen_quality.dart';
import 'package:skystream/common/playback/last_film.dart';
import 'package:skystream/common/playback/picture_decoders.dart';

const _display = MethodChannel('dev.akash.skyplayer/display');
const _decoders = MethodChannel('dev.akash.skyplayer/decoders');
const _films = MethodChannel('dev.akash.skyplayer/disk_cache');

void main() {
  final messenger =
      TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;

  void answers(MethodChannel channel, Object? Function() answer) {
    messenger.setMockMethodCallHandler(channel, (_) async => answer());
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
  }

  ProviderContainer on(TargetPlatform platform) {
    debugDefaultTargetPlatformOverride = platform;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    final container = ProviderContainer(overrides: playbackOverrides());
    addTearDown(container.dispose);
    return container;
  }

  test('whoever deletes the last film from the history reaches the engine '
      'that keeps it', () async {
    var asked = 0;
    answers(_films, () => ++asked);
    await on(TargetPlatform.android).read(forgetLastFilmProvider)();
    expect(asked, 1);
  });

  test("Android's answers are handed on", () async {
    answers(_display, () => {'width': 3840, 'height': 2160});
    answers(
      _decoders,
      () => {
        'hevc': {'isHardware': true, 'hasTenBits': false, 'height': 2160},
        'dolbyVision': {
          'isHardware': false,
          'hasTenBits': true,
          'height': null,
        },
      },
    );
    final container = on(TargetPlatform.android);
    expect(
      await container.read(androidDisplaySizeProvider)(),
      const Size(3840, 2160),
    );
    final decoders = (await container.read(pictureDecodersProvider.future))!;
    expect(
      {
        for (final MapEntry(key: format, value: it) in decoders.entries)
          format: (it.isHardware, it.hasTenBits, it.maxHeight),
      },
      {
        PictureFormat.hevc: (true, false, 2160),
        PictureFormat.dolbyVision: (false, true, null),
      },
    );
  });

  test('where Android names no decoders nothing is known', () async {
    answers(_decoders, () => throw PlatformException(code: 'none'));
    final container = on(TargetPlatform.android);
    expect(await container.read(pictureDecodersProvider.future), isNull);
  });

  test('no other system is asked', () async {
    answers(_decoders, () => fail('asked'));
    for (final platform in [
      TargetPlatform.iOS,
      TargetPlatform.macOS,
      TargetPlatform.windows,
      TargetPlatform.linux,
    ]) {
      final container = on(platform);
      expect(await container.read(pictureDecodersProvider.future), isNull);
    }
  });
}
