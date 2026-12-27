import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

void main() {
  test('an engine can do nothing until it says so', () {
    const c = EngineCapabilities(name: 'x');
    expect(c.hls, isFalse);
    expect(c.headers, HeaderSupport.none);
    expect(c.maxVolume, 1.0);
    expect(c.minRate, 1.0);
    expect(c.maxRate, 1.0);
    expect(c.decoderModes, {DecoderMode.auto});
    expect(c.videoFits, {VideoFit.fit});
    expect(c.videoSelection, VideoSelection.none);
    expect(c.subtitleStyleFields, isEmpty);
    expect(c.audioDelayMost, isNull);
  });

  test('copyWith changes one flag and equality sees it', () {
    const a = EngineCapabilities(name: 'x', hls: true);
    final b = a.copyWith(dash: true);
    expect(b.hls, isTrue);
    expect(b.dash, isTrue);
    expect(b, isNot(a));
    expect(a.copyWith(), a);
    const most = Duration(seconds: 2);
    final c = a.copyWith(audioDelayMost: most);
    expect(c.audioDelayMost, most);
    expect(c.copyWith(dash: true).audioDelayMost, most);
    expect(c, isNot(a));
  });
}
