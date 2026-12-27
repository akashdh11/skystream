import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_android/sky_player_android.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

/// The names of [flags] that aren't [expected].
Iterable<String> _other(Map<String, bool> flags, {required bool expected}) => [
  for (final MapEntry(:key, :value) in flags.entries)
    if (value != expected) key,
];

void main() {
  const c = kAndroidInitialCapabilities;

  test('says yes to what every Android device can do', () {
    final flags = {
      'hls': c.hls,
      'dash': c.dash,
      'dashLive': c.dashLive,
      'dashMultiPeriod': c.dashMultiPeriod,
      'clearKey': c.clearKey,
      'clearKeyMultiKey': c.clearKeyMultiKey,
      'widevine': c.widevine,
      'dnsOverHttps': c.dnsOverHttps,
      'serverCookies': c.serverCookies,
      'authorizationStays': c.authorizationStays,
      'byteBudget': c.byteBudget,
      'backBuffer': c.backBuffer,
      'diskCache': c.diskCache,
      'adaptiveBitrate': c.adaptiveBitrate,
      'keepsPicture': c.keepsPicture,
      'scrubbing': c.scrubbing,
      'liveEdgeSeek': c.liveEdgeSeek,
      'dvrWindow': c.dvrWindow,
      'audioPassthrough': c.audioPassthrough,
      'audioCompressor': c.audioCompressor,
      'tunneling': c.tunneling,
      'frameRateMatching': c.frameRateMatching,
      'hdrOutput': c.hdrOutput,
      'videoTransform': c.videoTransform,
      'rendersTextSubtitles': c.rendersTextSubtitles,
      'externalSubtitles': c.externalSubtitles,
      'externalSubtitlesWithoutReload': c.externalSubtitlesWithoutReload,
      'subtitleDelay': c.subtitleDelay,
      'embeddedSubtitleDelay': c.embeddedSubtitleDelay,
      'subtitleEncoding': c.subtitleEncoding,
      'backgroundAudio': c.backgroundAudio,
      'mediaSession': c.mediaSession,
      'stats': c.stats,
    };
    expect(_other(flags, expected: true), isEmpty);

    expect(c.name, 'media3');
    expect(c.headers, HeaderSupport.all);
    expect(c.videoSelection, VideoSelection.pin);
    expect([c.minRate, c.maxRate, c.maxVolume], [0.25, 4.0, 2.0]);
    expect(c.decoderModes, DecoderMode.values.toSet());
    expect(c.videoFits, {VideoFit.fit, VideoFit.crop, VideoFit.stretch});
    expect(c.subtitleStyleFields, SubtitleStyleField.values.toSet());
  });

  test('says no to what the engine leaves out', () {
    final flags = {
      'frameStep': c.frameStep,
      'audioDelay': c.audioDelay,
      'toneMapping': c.toneMapping,
      'deinterlace': c.deinterlace,
      'secondarySubtitles': c.secondarySubtitles,
      'pip': c.pip,
      'controlsDrawnByEngine': c.controlsDrawnByEngine,
      'ownsWindow': c.ownsWindow,
    };
    expect(_other(flags, expected: false), isEmpty);
  });

  test('leaves to the native side what depends on the device or the app', () {
    final flags = {
      'videoInterceptor': c.videoInterceptor,
      'seekPreviews': c.seekPreviews,
      'preload': c.preload,
      'assStyleOverride': c.assStyleOverride,
    };
    expect(_other(flags, expected: false), isEmpty);
  });
}
