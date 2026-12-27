import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

void main() {
  tearDown(() => debugMonotonicMicros = null);

  test('the clock moves only while playing, at its rate', () {
    const c = PlaybackClock(
      anchor: Duration(seconds: 10),
      anchorMicros: 1000000,
      rate: 1.5,
      playing: true,
    );
    expect(c.positionAt(3000000), const Duration(seconds: 13));
    expect(
      c.copyWith(playing: false).positionAt(3000000),
      const Duration(seconds: 10),
    );
  });

  test('the clock never goes below zero', () {
    const c = PlaybackClock(
      anchor: Duration.zero,
      anchorMicros: 5000000,
      playing: true,
    );
    expect(c.positionAt(1000000), Duration.zero);
  });

  test('now reads the package clock, which tests can set', () {
    debugMonotonicMicros = 2000000;
    const c = PlaybackClock(
      anchor: Duration(seconds: 1),
      anchorMicros: 1000000,
      playing: true,
    );
    expect(c.now, const Duration(seconds: 2));
  });

  test('a stopped clock stands where it was, and keeps its rate', () {
    debugMonotonicMicros = 3000000;
    const c = PlaybackClock(
      anchor: Duration(seconds: 10),
      anchorMicros: 1000000,
      rate: 1.5,
      playing: true,
    );
    final stopped = c.stopped();
    debugMonotonicMicros = 9000000;
    expect(stopped.now, const Duration(seconds: 13));
    expect(stopped.playing, isFalse);
    expect(stopped.rate, 1.5);
    // Playing on from there doesn't jump.
    expect(stopped.anchorMicros, 3000000);
  });

  test('the package clock never goes backwards', () {
    final a = skyMonotonicMicros();
    final b = skyMonotonicMicros();
    expect(b, greaterThanOrEqualTo(a));
  });
}
