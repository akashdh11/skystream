import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/features/player/domain/live_window.dart';
import 'package:skystream/features/player/domain/playback_value.dart';

/// A live HLS value: a [lengthS]-second window from [start], [fraction] of the
/// way in.
PlaybackValue live({required int lengthS, double? fraction, Duration? start}) =>
    PlaybackValue(
      duration: Duration(seconds: lengthS),
      position: const Duration(seconds: 4000),
      windowFraction: fraction,
      windowStart: start,
      seekable: true,
    );

void main() {
  group('no window to move in', () {
    test('a feed that reports none: TS, UDP', () {
      expect(LiveWindow.of(const PlaybackValue(live: true)), isNull);
    });

    test('a window whose place has not arrived yet', () {
      expect(LiveWindow.of(live(lengthS: 120)), isNull);
    });

    test('a length that has not arrived yet', () {
      expect(LiveWindow.of(live(lengthS: 0, fraction: 0.5)), isNull);
    });
  });

  group('a window', () {
    const start = Duration(seconds: 3900);
    LiveWindow? of(int lengthS, double fraction) =>
        LiveWindow.of(live(lengthS: lengthS, fraction: fraction, start: start));

    test('can be moved in from its start to live', () {
      final window = of(30, 0.5)!;
      expect(window.step(const Duration(seconds: -10)), closeTo(1 / 6, 1e-9));
      expect(window.step(const Duration(seconds: -30)), 0);
      expect(window.step(const Duration(seconds: 30)), 1);
      expect(of(30, 1)!.step(const Duration(seconds: 10)), isNull);
      expect(window.step(const Duration(seconds: -10), from: 0), isNull);
    });

    test('is live up to ten seconds behind', () {
      expect(of(100, 0.9)!.atLive, isTrue);
      expect(of(100, 0.89)!.atLive, isFalse);
      expect(of(100, 0.7)!.behind, const Duration(seconds: 30));
    });

    test('counts from where the window begins, wherever playback is', () {
      // Paused for so long that the window has moved past it: 4,000 s is its
      // place by `live` above, and the window begins later.
      final window = LiveWindow.of(
        live(lengthS: 120, fraction: 0, start: const Duration(seconds: 4100)),
      )!;
      expect(window.placeAt(0.5), const Duration(seconds: 4160));
      expect(window.fractionAt(const Duration(seconds: 4130)), 0.25);
    });
  });

  test('the clock says how far behind live, with a real minus', () {
    expect(behindLiveClock(const Duration(seconds: 42)), '−0:42');
    expect(behindLiveClock(const Duration(minutes: 3, seconds: 5)), '−3:05');
    expect(
      behindLiveClock(const Duration(hours: 1, minutes: 2, seconds: 3)),
      '−1:02:03',
    );
  });
}
