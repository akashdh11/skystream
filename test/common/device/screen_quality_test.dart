/// Which quality of a film covers the screen, and who says how large that is.
library;

import 'dart:ui' show Size;

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show DeviceFacts, StreamQualityTier;
import 'package:skystream/common/device/device_facts_provider.dart';
import 'package:skystream/common/device/screen_quality.dart';
import 'package:skystream/common/playback/picture_decoders.dart';

void main() {
  for (final (what, size, tier) in [
    ('a 4K television', const Size(3840, 2160), StreamQualityTier.q4k),
    (
      'a television of 1080 lines',
      const Size(1920, 1080),
      StreamQualityTier.q1080,
    ),
    ('one of 768 lines', const Size(1366, 768), StreamQualityTier.q720),
    ('a phone held upright', const Size(1080, 2400), StreamQualityTier.q1080),
    (
      'an iPhone of 1179 lines',
      const Size(1179, 2556),
      StreamQualityTier.q1080,
    ),
    (
      'the largest iPhone, of 1320',
      const Size(1320, 2868),
      StreamQualityTier.q1080,
    ),
    ('a phone of 1440 lines', const Size(1440, 3120), StreamQualityTier.q1440),
    // The film leaves bars above and below: it is 1537 lines high there.
    ('an iPad of 2048 x 2732', const Size(2048, 2732), StreamQualityTier.q1440),
    (
      'a laptop of 1920 x 1200',
      const Size(1920, 1200),
      StreamQualityTier.q1080,
    ),
    ('a screen of 5K', const Size(5120, 2880), StreamQualityTier.q4k),
  ]) {
    test('$what is covered by ${tier.name}', () {
      for (final large in [true, false]) {
        expect(qualityCovering(size, large: large), tier);
      }
    });
  }

  test('a screen nobody knows counts as 4K when it is a large one', () {
    for (final size in [null, Size.zero]) {
      expect(qualityCovering(size, large: true), StreamQualityTier.q4k);
      expect(qualityCovering(size, large: false), StreamQualityTier.q1080);
    }
  });

  group('the size', () {
    Future<Size?> size({Future<Size?> Function()? onAndroid}) => readScreenSize(
      onAndroid: onAndroid ?? () => throw StateError('nobody asks Android'),
    );

    testWidgets(
      'is the display\'s own on Android, not the one its apps are drawn in',
      variant: TargetPlatformVariant.only(TargetPlatform.android),
      (tester) async {
        tester.view.physicalSize = const Size(1920, 1080);
        addTearDown(tester.view.reset);
        expect(
          await size(onAndroid: () async => const Size(3840, 2160)),
          const Size(3840, 2160),
        );
        expect(await size(onAndroid: () async => null), isNull);
        expect(await size(), isNull, reason: 'a failure is no answer');
      },
    );

    testWidgets(
      'is the screen\'s elsewhere, and on Linux in its own pixels',
      variant: const TargetPlatformVariant({
        TargetPlatform.macOS,
        TargetPlatform.windows,
        TargetPlatform.linux,
      }),
      (tester) async {
        final linux = defaultTargetPlatform == TargetPlatform.linux;
        tester.view.display
          ..size = linux ? const Size(1920, 1080) : const Size(3840, 2160)
          ..devicePixelRatio = 2;
        addTearDown(tester.view.display.reset);
        expect(await size(), const Size(3840, 2160));
      },
    );

    // GTK counts in logical pixels, and knows whole scales alone.
    for (final (what, logical, scale, lines) in const [
      ('1080 lines', Size(1920, 1080), 1.0, 1080),
      ('1080 lines at 125 %', Size(1536, 864), 2.0, 1080),
      ('1080 lines at 150 %', Size(1280, 720), 2.0, 1080),
      ('1080 lines at 175 %', Size(1097, 617), 2.0, 1080),
      ('1080 lines at 200 %', Size(960, 540), 2.0, 1080),
      ('1440 lines at 125 %', Size(2048, 1152), 2.0, 1440),
      ('4K at 125 %', Size(3072, 1728), 2.0, 2160),
      ('4K at 150 %', Size(2560, 1440), 2.0, 2160),
      ('4K at 200 %', Size(1920, 1080), 2.0, 2160),
      ('4K at 225 %', Size(1707, 960), 3.0, 2160),
      ('1200 lines at 125 %', Size(1536, 960), 2.0, 1200),
      ('1200 lines at 150 %', Size(1280, 800), 2.0, 1200),
      ('1600 lines at 125 %', Size(2048, 1280), 2.0, 1600),
      ('1600 lines at 150 %', Size(1707, 1067), 2.0, 1600),
      ('1800 lines at 200 %', Size(1440, 900), 2.0, 1800),
      ('an unusual one', Size(1000, 610), 2.0, 1220),
    ]) {
      testWidgets(
        'of a Linux screen of $what is found',
        variant: TargetPlatformVariant.only(TargetPlatform.linux),
        (tester) async {
          tester.view.display
            ..size = logical
            ..devicePixelRatio = scale;
          addTearDown(tester.view.display.reset);
          expect((await size())!.shortestSide, moreOrLessEquals(lines + 0.0));
        },
      );
    }
  });

  /// The decoders of a device, each with its most lines.
  Map<PictureFormat, PictureDecoder> decoding(Map<PictureFormat, int?> lines) =>
      {
        for (final MapEntry(key: format, value: most) in lines.entries)
          format: PictureDecoder(
            isHardware: true,
            hasTenBits: false,
            maxHeight: most,
          ),
      };

  test('the highest that is decoded is known only where every one says it', () {
    for (final (decoders, highest) in [
      (null, null),
      (const <PictureFormat, PictureDecoder>{}, null),
      (
        decoding({PictureFormat.avc: 1080, PictureFormat.hevc: 720}),
        StreamQualityTier.q1080,
      ),
      (
        decoding({PictureFormat.avc: 1080, PictureFormat.hevc: 2160}),
        StreamQualityTier.q4k,
      ),
      (decoding({PictureFormat.avc: 1080, PictureFormat.hevc: null}), null),
    ]) {
      expect(highestDecoded(decoders), highest);
    }
  });

  for (final (what, isTv, size, decoders, covering, highest) in [
    ('a television', true, null, null, StreamQualityTier.q4k, null),
    ('a phone', false, null, null, StreamQualityTier.q1080, null),
    (
      'a television of 1080 lines that says so',
      true,
      const Size(1920, 1080),
      decoding({PictureFormat.hevc: 2160}),
      StreamQualityTier.q1080,
      StreamQualityTier.q4k,
    ),
    (
      'one of 2160 that decodes 1080',
      true,
      const Size(3840, 2160),
      decoding({PictureFormat.avc: 1080}),
      StreamQualityTier.q1080,
      StreamQualityTier.q1080,
    ),
  ]) {
    test('$what is covered by ${covering.name}', () async {
      final container = ProviderContainer(
        overrides: [
          deviceFactsProvider.overrideWithValue(
            DeviceFacts(
              isTv: isTv,
              isDesktopOs: false,
              osLowRamFlag: false,
              is32BitUserland: false,
              totalRamMb: 2048,
            ),
          ),
          androidDisplaySizeProvider.overrideWithValue(() async => size),
          pictureDecodersProvider.overrideWith((_) async => decoders),
        ],
      );
      addTearDown(container.dispose);
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      expect(await container.read(deviceQualityProvider)(), (
        covering: covering,
        highest: highest,
      ));
    });
  }
}
