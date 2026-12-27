import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';
import 'package:sky_player_platform_interface/testing.dart';

void main() {
  const bare = EngineCapabilities(name: 'bare');
  const full = FakePlayerEngine.everything;
  const second = Duration(seconds: 1);

  /// The calls the port refuses, by the capability each needs.
  final guarded = <String, void Function(EngineCapabilities)>{
    'scrubbing': (c) => c.checkScrubbing(true),
    'frameStep': (c) => c.checkFrameStep(),
    'liveEdgeSeek': (c) => c.checkLiveEdgeSeek(),
    'minRate': (c) => c.checkRate(0.5),
    'maxRate': (c) => c.checkRate(2),
    'maxVolume': (c) => c.checkVolume(1.5),
    'secondarySubtitles': (c) =>
        c.checkSecondarySubtitle(const TrackRef(TrackType.text, 't:1')),
    'externalSubtitles': (c) => c.checkAddSubtitle(),
    'subtitleEncoding': (c) => c.checkSubtitleEncoding(),
    'audioDelay': (c) => c.checkDelays(audio: second, subtitles: Duration.zero),
    'subtitleDelay': (c) =>
        c.checkDelays(audio: Duration.zero, subtitles: second),
    'videoFits': (c) => c.checkVideoFit(VideoFit.crop),
    'videoTransform': (c) => c.checkVideoTransform(scale: 2, panX: 0, panY: 0),
    'pip': (c) => c.checkPictureInPicture(),
    'pip, automatic': (c) => c.checkAutoPip(true),
    'backgroundAudio': (c) => c.checkBackgroundPlayback(true),
    'stats': (c) => c.checkStats(),
  };

  for (final MapEntry(key: capability, value: check) in guarded.entries) {
    test('a call is refused without its capability: $capability', () {
      expect(() => check(bare), throwsUnsupportedError);
      check(full);
    });
  }

  test('what changes nothing is never refused', () {
    bare
      ..checkScrubbing(false)
      ..checkRate(1)
      ..checkVolume(0)
      ..checkVolume(1)
      ..checkSecondarySubtitle(null)
      ..checkDelays(audio: Duration.zero, subtitles: Duration.zero)
      ..checkVideoFit(VideoFit.fit)
      ..checkVideoTransform(scale: 1, panX: 0, panY: 0)
      ..checkAutoPip(false)
      ..checkBackgroundPlayback(false);
  });

  test('the range ends are allowed, and what lies beyond them is not', () {
    full
      ..checkRate(full.minRate)
      ..checkRate(full.maxRate)
      ..checkVolume(full.maxVolume);
    expect(() => full.checkRate(full.maxRate + 0.1), throwsUnsupportedError);
    expect(() => full.checkRate(full.minRate - 0.1), throwsUnsupportedError);
    expect(
      () => full.checkVolume(full.maxVolume + 0.1),
      throwsUnsupportedError,
    );
  });

  test('a refusal names the call and the engine', () {
    expect(
      () => bare.checkRate(2),
      throwsA(
        isA<UnsupportedError>().having(
          (e) => e.message,
          'message',
          allOf(contains('setRate(2.0)'), contains('bare')),
        ),
      ),
    );
  });
}
