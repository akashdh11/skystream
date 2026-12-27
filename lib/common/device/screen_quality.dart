/// The screen a film is shown on, and which quality of a film covers it.
library;

import 'dart:math' as math;
import 'dart:ui' show Size;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show WidgetsBinding;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sky_core/sky_core.dart'
    show StreamQualityTier, streamQualityTierForHeight;

import '../playback/picture_decoders.dart';
import 'device_facts_provider.dart';

/// Asks Android for the size of its display's current mode, in pixels, or null
/// where it doesn't say. The app's start puts the engine's own answer here.
///
/// Many 4K televisions draw their apps in 1080 lines, and that is all Flutter
/// hears of them.
final androidDisplaySizeProvider = Provider<Future<Size?> Function()>(
  (ref) =>
      () async => null,
);

/// So much of the screen's height is enough: a phone of 1179 lines gains
/// nothing from a film of more than 1080.
const double _kEnough = 0.8;

/// The lowest quality that covers a screen of [size] pixels, whichever way it is
/// held, with a film of 16:9. The highest where none does.
///
/// Where the size isn't known a [large] screen, a television's or a computer's,
/// counts as 4K, and one in the hand as 1080p.
StreamQualityTier qualityCovering(Size? size, {required bool large}) {
  if (size == null || size.isEmpty) {
    return large ? StreamQualityTier.q4k : StreamQualityTier.q1080;
  }
  final lines = math.min(size.shortestSide, size.longestSide * 9 / 16);
  return switch (lines * _kEnough) {
    <= 720 => StreamQualityTier.q720,
    <= 1080 => StreamQualityTier.q1080,
    <= 1440 => StreamQualityTier.q1440,
    _ => StreamQualityTier.q4k,
  };
}

/// The pixels of a screen that GTK says is [size] at [scale].
///
/// That is in logical pixels, and the scale is the next whole number: a screen of
/// 1080 lines at 125 % is 864 high at a scale of 2. People set quarters, so it is
/// taken for the smallest usual screen that a quarter leads to. Too small a guess
/// puts a link first that is a little less sharp, too large a one 4K on a small
/// laptop. The engine for Windows and Linux guesses in the same way.
Size _pixelsOnLinux(Size size, double scale) {
  final height = size.shortestSide;
  if (scale <= 1 || height <= 0) return size;
  // Many laptops have a screen of 16:10.
  final usual = (size.longestSide / height - 1.6).abs() < 0.01
      ? const [800, 1200, 1600, 1800, 2400]
      : const [720, 1080, 1440, 2160, 4320];
  for (final lines in usual) {
    final quarters = lines / height * 4;
    if (quarters > (scale - 1) * 4 + 0.01 &&
        quarters < scale * 4 + 0.01 &&
        (quarters - quarters.round()).abs() < 0.01) {
      return size * (lines / height);
    }
  }
  return size * scale;
}

/// The screen's own size in pixels now, on a computer the largest one's. Null
/// where nobody says it. Never throws. Android is asked by [onAndroid].
Future<Size?> readScreenSize({
  required Future<Size?> Function() onAndroid,
}) async {
  try {
    if (defaultTargetPlatform == TargetPlatform.android) {
      return await onAndroid();
    }
    final dispatcher = WidgetsBinding.instance.platformDispatcher;
    final sizes = [
      for (final screen in dispatcher.displays)
        defaultTargetPlatform == TargetPlatform.linux
            ? _pixelsOnLinux(screen.size, screen.devicePixelRatio)
            : screen.size,
      // An app can have a part of the screen only, but never more than it.
      if (defaultTargetPlatform == TargetPlatform.iOS)
        ?dispatcher.implicitView?.physicalSize,
    ].where((size) => !size.isEmpty);
    return sizes.isEmpty
        ? null
        : sizes.reduce((a, b) => b.shortestSide > a.shortestSide ? b : a);
  } on Object {
    return null;
  }
}

/// The highest quality that one of the device's own [decoders] takes in time.
/// Null where that isn't plain: nothing is known, or one doesn't say its limit.
StreamQualityTier? highestDecoded(
  Map<PictureFormat, PictureDecoder>? decoders,
) {
  if (decoders == null || decoders.isEmpty) return null;
  var most = 0;
  for (final decoder in decoders.values) {
    final height = decoder.maxHeight;
    if (height == null) return null;
    most = math.max(most, height);
  }
  return streamQualityTierForHeight(most);
}

/// What automatic quality goes by: the quality that is [covering] the screen,
/// and the [highest] one that the device decodes, or null where nobody knows.
typedef DeviceQuality = ({
  StreamQualityTier covering,
  StreamQualityTier? highest,
});

/// Asks for it now: a computer can get another screen while the app runs.
final deviceQualityProvider = Provider<Future<DeviceQuality> Function()>(
  (ref) => () async {
    final facts = ref.read(deviceFactsProvider);
    final (size, decoders) = await (
      readScreenSize(onAndroid: ref.read(androidDisplaySizeProvider)),
      ref.read(pictureDecodersProvider.future),
    ).wait;
    final covering = qualityCovering(
      size,
      large: facts.isTv || facts.isDesktopOs,
    );
    final highest = highestDecoded(decoders);
    return (
      // More than it decodes would cover nothing.
      covering: highest != null && highest.index < covering.index
          ? highest
          : covering,
      highest: highest,
    );
  },
);
