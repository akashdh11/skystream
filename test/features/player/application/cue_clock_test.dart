import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';
import 'package:skystream/features/player/application/cue_clock.dart';

void main() {
  late SnapshotCueClock clock;
  setUp(() {
    debugMonotonicMicros = 0;
    clock = SnapshotCueClock();
  });
  tearDown(() {
    clock.dispose();
    debugMonotonicMicros = null;
  });

  void pass(int milliseconds) =>
      debugMonotonicMicros = debugMonotonicMicros! + milliseconds * 1000;

  /// What a report says that is made now.
  PlaybackClock at(int milliseconds, {double rate = 1, bool playing = true}) =>
      PlaybackClock(
        anchor: Duration(milliseconds: milliseconds),
        anchorMicros: debugMonotonicMicros!,
        rate: rate,
        playing: playing,
      );

  test('between two reports it runs on, as fast as playback', () {
    clock.take(at(10000, rate: 2));
    pass(3000);
    expect(clock.position, const Duration(seconds: 16));
    expect(
      clock.timeUntil(const Duration(seconds: 20)),
      const Duration(seconds: 2),
    );
  });

  test('a line that is reached or past is due now, and nothing comes while it stands still', () {
    for (final standing in [at(10000, playing: false), at(10000, rate: 0)]) {
      clock.take(standing);
      expect(clock.timeUntil(const Duration(seconds: 9)), Duration.zero);
      expect(clock.timeUntil(const Duration(seconds: 10)), Duration.zero);
      expect(clock.timeUntil(const Duration(seconds: 11)), isNull);
    }
  });

  // A line that is just gone would come back.
  test('a small correction back holds it until playback has caught up', () {
    const ms = Duration(milliseconds: 1);
    clock.take(at(10000));
    pass(500);
    clock.take(at(10300));
    expect(clock.position, ms * 10500);
    expect(clock.timeUntil(ms * 10400), Duration.zero);
    expect(clock.timeUntil(ms * 10500), Duration.zero);
    expect(
      clock.timeUntil(ms * 11000),
      ms * 700,
      reason: 'a line comes when playback gets there',
    );
    pass(100);
    clock.take(at(10200));
    expect(clock.position, ms * 10500, reason: 'one more on top of it');
    pass(250);
    expect(clock.position, ms * 10500);
    pass(100);
    expect(clock.position, ms * 10550);
  });

  test('a pause, a new rate and a seek let it go back, and are told', () {
    var heard = 0;
    clock.addListener(() => heard++);
    for (final (turn, position) in [
      (at(10300, playing: false), 10300),
      (at(10300, rate: 2), 10300),
      (at(4000), 4000),
    ]) {
      clock.take(at(10500));
      clock.take(at(10300));
      final before = heard;
      clock.take(turn);
      expect(clock.position, Duration(milliseconds: position));
      expect(heard, before + 1);
    }
  });

  test('it tells of a start, a seek, a new rate and a pause, and of no report that fits', () {
    var heard = 0;
    clock.addListener(() => heard++);
    int after(PlaybackClock report) {
      clock.take(report);
      return heard;
    }

    expect(after(at(10000)), 1);
    pass(250);
    expect(after(at(10250)), 1);
    pass(250);
    expect(
      after(at(10300)),
      1,
      reason: 'the engine corrects itself by a little',
    );
    expect(after(at(60000)), 2);
    expect(after(at(60000, rate: 1.5)), 3);
    expect(after(at(60000, playing: false)), 4);
    expect(
      after(at(90000, playing: false)),
      5,
      reason: 'a seek while it is paused',
    );
  });
}
