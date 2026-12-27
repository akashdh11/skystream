import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

void main() {
  test('auto and off are special ids', () {
    expect(const TrackRef.auto(TrackType.video).isAuto, isTrue);
    expect(const TrackRef.off(TrackType.text).isOff, isTrue);
    expect(const TrackRef(TrackType.audio, 'a:0:1').isAuto, isFalse);
    expect(
      const TrackRef(TrackType.audio, 'a:0:1'),
      const TrackRef(TrackType.audio, 'a:0:1'),
    );
  });

  test('a track compares by content, flags included', () {
    TrackInfo make() => const TrackInfo(
      ref: TrackRef(TrackType.text, 't:1:0'),
      label: 'English',
      language: 'en',
      flags: {TrackFlag.forced},
    );
    expect(make(), make());
    expect(make().hashCode, make().hashCode);
  });

  test('a track can be marked as selected and keeps all else', () {
    const track = TrackInfo(
      ref: TrackRef(TrackType.video, 'v1'),
      label: '1080p',
      language: 'en',
      codec: 'hvc1',
      width: 1920,
      height: 1080,
      frameRate: 23.976,
      bitrate: 6000000,
      channels: 6,
      hdr: 'hdr10',
      flags: {TrackFlag.isDefault},
    );
    final selected = track.withSelected(true);
    expect(selected.selected, isTrue);
    expect(selected, isNot(track));
    expect(selected.withSelected(false), track);
  });
}
