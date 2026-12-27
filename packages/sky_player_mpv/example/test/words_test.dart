import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_mpv_example/words.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

void main() {
  test('every capability is shown', () {
    final code = File(
      '../../sky_player_platform_interface/lib/src/capabilities.dart',
    ).readAsStringSync();
    final names = [
      for (final field in RegExp(
        r'^  final [\w<>]+ (\w+);',
        multiLine: true,
      ).allMatches(code))
        field[1]!,
    ];
    expect(names, containsAll(['name', 'hls', 'ownsWindow']));
    expect(
      capabilitiesByName(const EngineCapabilities(name: 'any')).keys,
      unorderedEquals(names),
    );
  });

  test('an address is shown without what may be secret', () {
    String shown(String address) => shownAddress(Uri.parse(address));
    expect(
      shown('https://a:b@c.org:81/film.mkv?d=e#f'),
      'https://c.org:81/film.mkv',
    );
    // Some servers have the login in the path.
    expect(shown('http://tv.org/user/word/7.ts'), 'http://tv.org/…/7.ts');
    // Our own servers have none.
    expect(
      shown('http://127.0.0.1:18981/accept/hls_aes/index.m3u8?x=y'),
      'http://127.0.0.1:18981/accept/hls_aes/index.m3u8',
    );
    expect(shown('http://[::1]:90/a/b'), 'http://[::1]:90/a/b');
    expect(shown('file:///films/a%20film.mkv'), '/films/a%20film.mkv');
    // An old server's address, which is not UTF-8.
    expect(shown('http://tv.org/films/caf%E9.ts'), 'http://tv.org/…/caf%E9.ts');
    expect(shown('magnet:?xt=urn:btih:abc'), 'magnet:…');
    // Here the last part is the key.
    expect(shown('rtmp://live.org/app/key'), 'rtmp://live.org/…');
  });

  test('a time is shown to the millisecond', () {
    expect(time(Duration.zero), '0:00.000');
    expect(time(const Duration(milliseconds: 62345)), '1:02.345');
    expect(
      time(const Duration(hours: 1, minutes: 2, seconds: 3)),
      '1:02:03.000',
    );
    expect(time(const Duration(milliseconds: -1500)), '-0:01.500');
  });

  test('the rate and the volume are told when they change', () {
    const before = PlayerSnapshot(state: PlaybackState.ready);
    expect(describeSnapshot(before, before), 'ready, at 0:00.000');
    expect(
      describeSnapshot(
        before.copyWith(paused: true, volume: 1.5),
        before.copyWith(clock: PlaybackClock.zero.copyWith(rate: 2)),
      ),
      'ready, paused, at 0:00.000, rate 1.0, volume 150 %',
    );
  });

  test('every event has its words', () {
    const track = TrackInfo(
      ref: TrackRef(TrackType.audio, 'a1'),
      label: 'English',
      selected: true,
    );
    for (final (event, words) in const [
      (Ended(), 'Ended'),
      (
        Failed(kind: FailureKind.drm, message: 'no key', recoverable: true),
        'Failed drm, tries again: no key',
      ),
      (
        TracksChanged([track]),
        'TracksChanged: 0 video, 1 audio, 0 text, plays audio a1',
      ),
      (VideoSizeChanged(1920, 1080), 'VideoSizeChanged: 1920 × 1080'),
      (
        CuesChanged([
          TextCue([CueSpan('one\ntwo')]),
        ]),
        'CuesChanged: "one / two"',
      ),
      (
        DecoderSelected(type: TrackType.video, name: 'hevc', hardware: true),
        'DecoderSelected: video hevc, hardware',
      ),
      (SoundMissing(), 'SoundMissing'),
      (PipChanged(true), 'PipChanged: on'),
      (
        RemoteCommand(RemoteAction.next),
        'RemoteCommand: next, for the app to do',
      ),
      (
        CapabilitiesChanged(EngineCapabilities(name: 'any')),
        'CapabilitiesChanged',
      ),
    ]) {
      expect(describeEvent(event), words);
    }
  });
}
