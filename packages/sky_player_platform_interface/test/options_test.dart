import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

void main() {
  test('default options change nothing', () {
    const o = EngineOptions();
    expect(o.decoderMode, DecoderMode.auto);
    expect(o.passthrough, PassthroughMode.auto);
    expect(o.tunneling, isFalse);
    expect(o.frameRateMatching, FrameRateMatching.seamlessOnly);
    expect(o.compressor, isNull);
    expect(o.dohUrl, isNull);
    expect(o.dohAddresses, isEmpty);
    expect(o.seekPreviews, isFalse);
  });

  test('the compressor defaults are CloudStream\'s', () {
    const c = AudioCompressor();
    expect(
      [c.thresholdDb, c.ratio, c.attackMs, c.releaseMs, c.makeupDb],
      [-24, 8, 5, 400, 12],
    );
  });

  test('metadata offers no other episode until it is told of one', () {
    const m = MediaMetadata(title: 'Episode 1');
    expect(m.hasNext, isFalse);
    expect(m.hasPrevious, isFalse);
    expect(m, isNot(const MediaMetadata(title: 'Episode 1', hasNext: true)));
  });

  test('the controls may seek until the app says that they may not', () {
    const m = MediaMetadata(title: 'Episode 1');
    expect(m.canSeek, isTrue);
    expect(m, isNot(const MediaMetadata(title: 'Episode 1', canSeek: false)));
  });

  test('options and preferences compare by content', () {
    expect(
      const EngineOptions(decoderMode: DecoderMode.hwOnly),
      const EngineOptions(decoderMode: DecoderMode.hwOnly),
    );
    expect(
      const EngineOptions(seekPreviews: true),
      isNot(const EngineOptions()),
    );
    final addresses = ['192.0.2.1'];
    expect(
      EngineOptions(dohAddresses: addresses),
      EngineOptions(dohAddresses: [...addresses]),
    );
    expect(
      const EngineOptions(dohAddresses: ['192.0.2.1']),
      isNot(const EngineOptions()),
    );
    expect(
      const TrackPreferences(audioLanguages: ['hi', 'en']),
      const TrackPreferences(audioLanguages: ['hi', 'en']),
    );
    expect(
      const TrackPreferences(audioLanguages: ['hi']),
      isNot(const TrackPreferences(audioLanguages: ['en'])),
    );
    expect(
      const TrackPreferences(maxVideoHeight: 720),
      isNot(const TrackPreferences()),
    );
  });
}
