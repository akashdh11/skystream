import 'dart:ui' show Size;

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';
import 'package:skystream/features/player/domain/playback_value.dart';

PlayerSnapshot snap({
  PlaybackState state = PlaybackState.ready,
  bool paused = false,
  int positionMs = 60000,
  int durationMs = 300000,
  Duration? start,
  Duration? end,
  bool seekable = true,
  bool live = false,
  Duration? behind,
  int? w,
  int? h,
}) => PlayerSnapshot(
  state: state,
  paused: paused,
  clock: PlaybackClock(
    anchor: Duration(milliseconds: positionMs),
    anchorMicros: 0,
    playing: state == PlaybackState.ready && !paused,
  ),
  duration: Duration(milliseconds: durationMs),
  isSeekable: seekable,
  isLive: live,
  seekableStart: start,
  seekableEnd: end,
  liveOffset: behind,
  videoWidth: w,
  videoHeight: h,
);

PlaybackValue of(
  PlayerSnapshot s, {
  bool stalled = false,
  bool pictured = true,
}) => PlaybackValue.fromSnapshot(
  s,
  carried: const PlaybackValue(),
  stalled: stalled,
  pictured: pictured,
);

void main() {
  test('ready is playing unless it is paused, and failed is error', () {
    expect(of(snap()).phase, PlaybackPhase.playing);
    expect(of(snap(paused: true)).phase, PlaybackPhase.paused);
    expect(of(snap(state: PlaybackState.failed)).phase, PlaybackPhase.error);
    expect(of(snap(state: PlaybackState.ended)).phase, PlaybackPhase.ended);
    expect(of(snap(paused: true)).isRunning, isFalse);
  });

  test('buffering is the start until a picture was up, then still playing', () {
    PlaybackPhase phase({required bool pictured, bool paused = false}) => of(
      snap(state: PlaybackState.buffering, paused: paused),
      pictured: pictured,
    ).phase;
    expect(phase(pictured: false), PlaybackPhase.buffering);
    expect(phase(pictured: true), PlaybackPhase.playing);
    expect(phase(pictured: false, paused: true), PlaybackPhase.paused);
    expect(phase(pictured: true, paused: true), PlaybackPhase.paused);
  });

  test(
    'a pause is known while a source opens, and nothing moves during a seek',
    () {
      final opening = of(
        snap(state: PlaybackState.opening, paused: true),
        pictured: false,
      );
      expect(opening.phase, PlaybackPhase.opening);
      expect(opening.paused, isTrue);
      expect(of(snap()).moving, isTrue);
      expect(of(snap().seeking(const Duration(minutes: 2))).moving, isFalse);
      expect(
        of(snap().seeking(const Duration(minutes: 2))).position,
        const Duration(minutes: 2),
      );
    },
  );

  test('position, duration and size come from the snapshot', () {
    final v = of(snap(w: 1920, h: 1080));
    expect(v.position, const Duration(seconds: 60));
    expect(v.duration, const Duration(minutes: 5));
    expect(v.videoSize!.height, 1080);
  });

  test('seekable is the engine\'s word', () {
    expect(of(snap()).seekable, isTrue);
    expect(of(snap(seekable: false)).seekable, isFalse);
  });

  test(
    'a live window gives its length as the duration and the place inside it',
    () {
      final v = of(
        snap(
          durationMs: 0,
          live: true,
          positionMs: 90000,
          start: const Duration(seconds: 60),
          end: const Duration(seconds: 120),
        ),
      );
      expect(v.live, isTrue);
      expect(v.duration, const Duration(seconds: 60));
      expect(v.windowFraction, closeTo(0.5, 1e-9));
      expect(of(snap()).windowFraction, isNull);
    },
  );

  test('a live window ends where the engine goes back to live', () {
    PlaybackValue at(int position, {required int behind}) => of(
      snap(
        durationMs: 0,
        live: true,
        positionMs: position * 1000,
        start: const Duration(seconds: 60),
        end: const Duration(seconds: 120),
        behind: Duration(seconds: behind),
      ),
    );
    // The server lists 20 s more than what counts as live.
    final back = at(70, behind: 30);
    expect(back.duration, const Duration(seconds: 40));
    expect(back.windowFraction, closeTo(0.25, 1e-9));
    expect(back.windowStart, const Duration(seconds: 60));
    expect(at(100, behind: 0).windowFraction, 1);
    expect(
      at(110, behind: 30).duration,
      const Duration(seconds: 60),
      reason: 'no farther than the engine can seek',
    );
  });

  test('a live window of the port stays while its start moves on by whole '
      'segments', () {
    // Live is eight seconds before the end, and moves on with the clock.
    PlaybackValue after(int seconds, {required int segments}) {
      final gone = Duration(seconds: seconds ~/ 6 * 6);
      return of(
        snap(
          durationMs: 0,
          live: true,
          positionMs: (segments * 6 - 8 + seconds) * 1000,
          start: gone,
          end: gone + Duration(seconds: segments * 6),
          behind: Duration.zero,
        ),
      );
    }

    for (var s = 0; s < 12; s++) {
      expect(after(s, segments: 4).windowFraction, isNull, reason: '$s');
      final five = after(s, segments: 5);
      expect(five.windowFraction, 1, reason: '$s');
      expect(five.duration.inSeconds, inInclusiveRange(22, 27));
    }
  });

  test('a live window is never shorter than one step back', () {
    final all = of(
      snap(
        durationMs: 0,
        live: true,
        positionMs: 62000,
        start: const Duration(seconds: 60),
        end: const Duration(seconds: 90),
        behind: Duration.zero,
      ),
    );
    expect(all.duration, const Duration(seconds: 10));
  });

  test('a place before its live window leaves the window where it is', () {
    final v = of(
      snap(
        durationMs: 0,
        live: true,
        positionMs: 900000,
        start: const Duration(seconds: 1000),
        end: const Duration(seconds: 1120),
        behind: const Duration(seconds: 212),
      ),
    );
    expect(v.windowStart, const Duration(seconds: 1000));
    expect(v.duration, const Duration(seconds: 112));
    expect(v.windowFraction, 0);
  });

  test('what the snapshot does not carry is carried from the last value', () {
    const before = PlaybackValue(
      audioDelay: Duration(milliseconds: 120),
      activeAudioId: '2',
      trackRevision: 3,
    );
    final v = PlaybackValue.fromSnapshot(
      snap(),
      carried: before,
      stalled: true,
      pictured: true,
    );
    expect(v.audioDelay, const Duration(milliseconds: 120));
    expect(v.activeAudioId, '2');
    expect(v.trackRevision, 3);
    expect(v.stalled, isTrue);
  });

  test('values compare by content', () {
    expect(of(snap()), of(snap()));
    expect(of(snap()).hashCode, of(snap()).hashCode);
    expect(of(snap()), isNot(of(snap(positionMs: 61000))));
    expect(of(snap()).copyWith(activeTextId: '7').activeTextId, '7');
    expect(
      of(snap()).copyWith(activeTextId: '7').withNoActiveText().activeTextId,
      isNull,
    );
  });

  test(
    'the rest of a snapshot comes across, and what the engine said before goes',
    () {
      const before = PlaybackValue(
        subtitleDelay: Duration(milliseconds: -80),
        activeTextId: '7',
        errorDescription: 'HTTP 503',
        volume: 0.2,
      );
      final v = PlaybackValue.fromSnapshot(
        const PlayerSnapshot(
          state: PlaybackState.ready,
          clock: PlaybackClock(
            anchor: Duration(seconds: 5),
            anchorMicros: 0,
            rate: 1.5,
            playing: true,
          ),
          buffered: Duration(seconds: 30),
          volume: 1.2,
        ),
        carried: before,
        stalled: false,
        pictured: true,
      );
      expect(
        [v.volume, v.rate, v.buffered],
        [1.2, 1.5, const Duration(seconds: 30)],
      );
      expect(
        [v.subtitleDelay, v.activeTextId, v.errorDescription],
        [before.subtitleDelay, '7', 'HTTP 503'],
      );
      expect(v.videoSize, isNull);
    },
  );

  test('an engine with nothing open says what a new value does', () {
    expect(
      of(PlayerSnapshot.idle, pictured: false),
      const PlaybackValue(buffered: Duration.zero),
    );
  });

  test('a place outside its live window counts as the nearer end, and a window with no length is none', () {
    PlaybackValue live(int position, {Duration? start, Duration? end}) => of(
      snap(
        durationMs: 0,
        live: true,
        positionMs: position * 1000,
        start: start,
        end: end,
      ),
    );
    const from = Duration(seconds: 60), to = Duration(seconds: 120);
    expect(live(50, start: from, end: to).windowFraction, 0);
    expect(live(130, start: from, end: to).windowFraction, 1);
    for (final none in [
      live(60),
      live(60, start: from),
      live(60, start: from, end: from),
    ]) {
      expect([none.windowFraction, none.duration], [null, Duration.zero]);
    }
    expect(
      of(snap(start: from, end: to)).duration,
      const Duration(minutes: 5),
      reason: 'only a live stream is as long as its window',
    );
  });

  test('a film in the making has a stretch, once that is as long as a window '
      'and for as long as nobody knows a length', () {
    const from = Duration(seconds: 6), to = Duration(seconds: 33);
    PlaybackValue making({
      Duration? start = from,
      Duration? end = to,
      int durationMs = 0,
      bool seekable = true,
      bool live = false,
    }) => of(
      snap(
        durationMs: durationMs,
        start: start,
        end: end,
        seekable: seekable,
        live: live,
      ),
    );
    final value = making();
    expect(value.stretch, (from: from, to: to));
    expect(value.duration, Duration.zero);
    expect(making(live: true).stretch, isNull);
    expect(making(durationMs: 60000).stretch, isNull);
    expect(making(seekable: false).stretch, isNull);
    expect(making(start: null).stretch, isNull);
    expect(making(end: null).stretch, isNull);
    expect(making(end: to - const Duration(seconds: 1)).stretch, isNull);
  });

  test(
    'every field counts: copyWith sets it and keeps it, and == reads it',
    () {
      const plain = PlaybackValue();
      const size = Size(4, 3), time = Duration(seconds: 1);
      // Each made with one field, and copied with it.
      final fields = <String, (PlaybackValue, PlaybackValue)>{
        'phase': (
          const PlaybackValue(phase: PlaybackPhase.ended),
          plain.copyWith(phase: PlaybackPhase.ended),
        ),
        'position': (
          const PlaybackValue(position: time),
          plain.copyWith(position: time),
        ),
        'duration': (
          const PlaybackValue(duration: time),
          plain.copyWith(duration: time),
        ),
        'volume': (const PlaybackValue(volume: 2), plain.copyWith(volume: 2)),
        'rate': (const PlaybackValue(rate: 2), plain.copyWith(rate: 2)),
        'audioDelay': (
          const PlaybackValue(audioDelay: time),
          plain.copyWith(audioDelay: time),
        ),
        'subtitleDelay': (
          const PlaybackValue(subtitleDelay: time),
          plain.copyWith(subtitleDelay: time),
        ),
        'activeAudioId': (
          const PlaybackValue(activeAudioId: 'a'),
          plain.copyWith(activeAudioId: 'a'),
        ),
        'activeTextId': (
          const PlaybackValue(activeTextId: 'a'),
          plain.copyWith(activeTextId: 'a'),
        ),
        'trackRevision': (
          const PlaybackValue(trackRevision: 2),
          plain.copyWith(trackRevision: 2),
        ),
        'seekable': (
          const PlaybackValue(seekable: true),
          plain.copyWith(seekable: true),
        ),
        'live': (const PlaybackValue(live: true), plain.copyWith(live: true)),
        'stalled': (
          const PlaybackValue(stalled: true),
          plain.copyWith(stalled: true),
        ),
        'videoSize': (
          const PlaybackValue(videoSize: size),
          plain.copyWith(videoSize: size),
        ),
        'windowFraction': (
          const PlaybackValue(windowFraction: 0.5),
          plain.copyWith(windowFraction: 0.5),
        ),
        'windowStart': (
          const PlaybackValue(windowStart: time),
          plain.copyWith(windowStart: time),
        ),
        'stretch': (
          const PlaybackValue(stretch: (from: time, to: time)),
          plain.copyWith(stretch: (from: time, to: time)),
        ),
        'buffered': (
          const PlaybackValue(buffered: time),
          plain.copyWith(buffered: time),
        ),
        'errorDescription': (
          const PlaybackValue(errorDescription: 'a'),
          plain.copyWith(errorDescription: 'a'),
        ),
        'paused': (
          const PlaybackValue(paused: true),
          plain.copyWith(paused: true),
        ),
        'pictured': (
          const PlaybackValue(pictured: true),
          plain.copyWith(pictured: true),
        ),
        'moving': (
          const PlaybackValue(moving: true),
          plain.copyWith(moving: true),
        ),
      };
      for (final MapEntry(key: field, value: (made, copied))
          in fields.entries) {
        expect(copied, made, reason: field);
        expect(copied.hashCode, made.hashCode, reason: field);
        expect(made, isNot(plain), reason: field);
        expect(made.copyWith(), made, reason: field);
        if (!field.startsWith('active')) {
          expect(
            made.withNoActiveAudio().withNoActiveText(),
            made,
            reason: field,
          );
        }
      }
    },
  );

  test('one track is taken away without the other', () {
    const both = PlaybackValue(activeAudioId: '1', activeTextId: '2');
    expect(both.withNoActiveAudio(), const PlaybackValue(activeTextId: '2'));
    expect(both.withNoActiveText(), const PlaybackValue(activeAudioId: '1'));
  });
}
