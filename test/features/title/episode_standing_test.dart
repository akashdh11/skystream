// How an episode stands with the person (plan 4C, Task 4C-1).
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show Episode;
import 'package:skystream/features/title/domain/episode_standing.dart';

const _hour = 60 * 60 * 1000;
final _now = DateTime(2026, 12, 22, 12);

Episode _ep({String? airDate, DateTime? airs}) => Episode(
  name: 'Pilot',
  url: 'p',
  season: 1,
  episode: 1,
  airDate: airDate,
  airedAt: airs,
);

EpisodeStanding _stand({
  bool? marked,
  int markedAt = 500,
  double? left,
  int leftAt = 1000,
  bool isLast = false,
  String? airDate,
}) => standingOf(
  _ep(airDate: airDate),
  now: _now,
  mark: marked == null ? null : (watched: marked, atMs: markedAt),
  point: left == null
      ? null
      : (positionMs: (left * _hour).round(), durationMs: _hour, atMs: leftAt),
  isLast: isLast,
);

EpisodeUnderWay _at(double left) =>
    EpisodeUnderWay((left * _hour).round(), _hour);

void main() {
  test('by where it was left: a look at it is nothing, 85 % is all of it', () {
    expect(_stand(), const EpisodeUntouched());
    expect(_stand(left: 0.019), const EpisodeUntouched());
    expect(_stand(left: 0.02), _at(0.02));
    expect(_stand(left: 0.84), _at(0.84));
    expect(_stand(left: 0.85), const EpisodeWatched());
    expect(_at(0.5).fraction, 0.5);
  });

  test('by its mark, when that is the later one', () {
    expect(_stand(marked: true), const EpisodeWatched());
    expect(
      _stand(marked: true, markedAt: 2000, left: 0.3),
      const EpisodeWatched(),
    );
    expect(
      _stand(marked: false, markedAt: 2000, left: 0.95),
      const EpisodeUntouched(),
    );
  });

  test('begun again after it was marked, it is under way; a look at it changes '
      'nothing', () {
    expect(_stand(marked: true, left: 0.3), _at(0.3));
    expect(_stand(marked: true, left: 0.01), const EpisodeWatched());
    expect(_stand(marked: false, left: 0.95), const EpisodeWatched());
  });

  test('a place without a length says nothing', () {
    expect(
      standingOf(
        _ep(),
        now: _now,
        point: (positionMs: 5, durationMs: 0, atMs: 1),
      ),
      const EpisodeUntouched(),
    );
  });

  test('the one the history names is the last watched, when nothing else is '
      'to be said', () {
    expect(_stand(isLast: true), const EpisodeLastWatched());
    expect(_stand(isLast: true, left: 0.01), const EpisodeLastWatched());
    expect(_stand(isLast: true, left: 0.5), _at(0.5));
    expect(_stand(isLast: true, marked: true), const EpisodeWatched());
    expect(_stand(isLast: true, marked: false), const EpisodeUntouched());
  });

  test('one that is still to come says so, unless the person has begun it', () {
    final day = DateTime(2026, 12, 23);
    expect(_stand(airDate: '2026-12-23'), EpisodeUpcoming(day));
    expect(_stand(airDate: '2026-12-22'), const EpisodeUntouched());
    expect(_stand(airDate: '2026-12-23', left: 0.4), _at(0.4));
    expect(_stand(airDate: '2026-12-23', marked: true), const EpisodeWatched());
  });
}
