import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

void main() {
  test('one import gives every type of the port', () {
    // Each line fails to compile if an export is missing.
    expect(MediaType.values, hasLength(3));
    expect(const SubtitleStyle(), isA<SubtitleStyle>());
    expect(DrmScheme.values, isNotEmpty);
    expect(const EngineOptions(), isA<EngineOptions>());
    expect(const EngineCapabilities(name: 'x'), isA<EngineCapabilities>());
    expect(const TrackRef.auto(TrackType.video), isA<TrackRef>());
    expect(PlaybackClock.zero, isA<PlaybackClock>());
    expect(PlayerSnapshot.idle, isA<PlayerSnapshot>());
    expect(const Ended(), isA<PlayerEvent>());
    expect(const PlaybackStats(), isA<PlaybackStats>());
    expect(BufferBudget.test, isA<BufferBudget>());
    expect(const OsdPointerLeave(), isA<OsdInput>());
    expect(const WindowCloseRequested(), isA<EngineWindowEvent>());
    expect(SkyPlayerPlatform.isRegistered, isFalse);
    expect(const Direct(), isA<Delivery>());
    const EngineCapabilities(name: 'x').checkVolume(1);
    expect(EngineReports().current, PlayerSnapshot.idle);
    expect(() => MpdProbe.parse(''), throwsFormatException);
  });
}
