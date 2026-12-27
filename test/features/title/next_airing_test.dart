// When a title's next episode airs, and how long that still is (plan 4B, Task
// 4B-5; DET-06).
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show NextAiring;
import 'package:skystream/features/title/domain/next_airing.dart';

final _now = DateTime(2026, 12, 22, 12);

/// What a provider sends for an episode [ahead] of now, in seconds.
NextAiring _sent(Duration ahead, {int episode = 9, int? season}) => NextAiring(
  episode: episode,
  unixTime: _now.add(ahead).millisecondsSinceEpoch ~/ 1000,
  season: season,
);

NextAiring _at(int time) => NextAiring(episode: 9, unixTime: time);

void main() {
  group('the next episode', () {
    test('is told with the time of this device', () {
      expect(
        nextEpisodeOf(_sent(const Duration(days: 2), season: 3), _now),
        NextEpisode(at: DateTime(2026, 12, 24, 12), season: 3, episode: 9),
      );
    });

    test('may have no number, or no season', () {
      final next = nextEpisodeOf(
        _sent(const Duration(hours: 1), episode: 0, season: 0),
        _now,
      );
      expect((next?.episode, next?.season), (null, null));
    });

    test('is not shown once its time has passed, whoever sent it', () {
      expect(nextEpisodeOf(_sent(Duration.zero), _now), isNull);
      expect(nextEpisodeOf(_sent(const Duration(days: -3)), _now), isNull);
      expect(nextEpisodeOf(_sent(const Duration(seconds: 1)), _now), isNotNull);
    });

    test('is not shown for a time that makes no sense', () {
      expect(nextEpisodeOf(null, _now), isNull);
      for (final time in [0, -1, 1, 1 << 62, -(1 << 62)]) {
        expect(nextEpisodeOf(_at(time), _now), isNull, reason: '$time');
      }
      expect(nextEpisodeOf(_sent(const Duration(days: 900)), _now), isNull);
    });

    test('is understood when it was sent in milliseconds', () {
      final at = _now.add(const Duration(days: 2));
      expect(nextEpisodeOf(_at(at.millisecondsSinceEpoch), _now)?.at, at);
    });
  });

  test('what is left is days and hours, hours and minutes, or minutes', () {
    TimeLeft left(Duration time) => timeLeftUntil(_now.add(time), _now);
    expect(left(const Duration(days: 2, hours: 14, minutes: 6, seconds: 31)), (
      days: 2,
      hours: 14,
      minutes: 0,
    ));
    expect(left(const Duration(days: 1)), (days: 1, hours: 0, minutes: 0));
    expect(left(const Duration(hours: 23, minutes: 59)), (
      days: 0,
      hours: 23,
      minutes: 59,
    ));
    expect(left(const Duration(hours: 5, seconds: 1)), (
      days: 0,
      hours: 5,
      minutes: 1,
    ));
    expect(left(const Duration(milliseconds: 1)), (
      days: 0,
      hours: 0,
      minutes: 1,
    ));
    expect(left(Duration.zero), (days: 0, hours: 0, minutes: 0));
    expect(left(const Duration(days: -1)), (days: 0, hours: 0, minutes: 0));
  });

  group('it is looked at again', () {
    // Walks from [left] to the episode's own time as the page does, and checks
    // that each stop shows something new and nothing new was missed between.
    int stopsFrom(Duration left) {
      final at = _now.add(left);
      var now = _now, stops = 0;
      for (
        var holds = timeLeftHolds(at, now);
        holds != null;
        holds = timeLeftHolds(at, now)
      ) {
        final shown = timeLeftUntil(at, now);
        final justBefore = now.add(holds - const Duration(microseconds: 1));
        expect(timeLeftUntil(at, justBefore), shown);
        now = now.add(holds);
        expect(timeLeftUntil(at, now), isNot(shown));
        stops++;
      }
      expect(now, at);
      return stops;
    }

    test('once a minute in its last day', () {
      expect(stopsFrom(const Duration(seconds: 59)), 1);
      expect(stopsFrom(const Duration(minutes: 2)), 2);
      expect(
        stopsFrom(const Duration(hours: 23, minutes: 59, seconds: 7)),
        1440,
      );
    });

    test('once an hour before that', () {
      // From "1 day 14 h" to "1 day" and on to "23 h 59 min" are 15 looks, and
      // from there to its time 1,439.
      expect(stopsFrom(const Duration(days: 1, hours: 14, minutes: 3)), 1454);
    });

    test('and never again once it has come', () {
      expect(timeLeftHolds(_now, _now), isNull);
      expect(timeLeftHolds(_now, _now.add(const Duration(days: 1))), isNull);
    });
  });
}
