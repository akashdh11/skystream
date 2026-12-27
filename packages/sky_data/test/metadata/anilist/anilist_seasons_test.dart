// AniList's seasons from the date (plan 3A, Ruling 3A-21, upheld by Ruling
// 3A-34): the calendar's quarters, January to March winter, April to June
// spring, July to September summer and October to December fall, each of the
// date's own year; and the quarter before each, winter's being fall of the
// year before. Pure: fixed dates at every quarter's turn, the year's among
// them.
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_data/sky_data.dart'
    show AniListSeason, aniListSeasonBefore, aniListSeasonOf;

const AniListSeason _winter = AniListSeason.winter;
const AniListSeason _spring = AniListSeason.spring;
const AniListSeason _summer = AniListSeason.summer;
const AniListSeason _fall = AniListSeason.fall;

void main() {
  test('each quarter is its season, of its year', () {
    expect(aniListSeasonOf(DateTime(2027, 1, 15)), (_winter, 2027));
    expect(aniListSeasonOf(DateTime(2027, 3, 31)), (_winter, 2027));
    expect(aniListSeasonOf(DateTime(2027, 4)), (_spring, 2027));
    expect(aniListSeasonOf(DateTime(2027, 10)), (_fall, 2027));
    expect(aniListSeasonOf(DateTime(2027, 12, 31)), (_fall, 2027));
    // Each quarter's turn, to the second, the year's among them: a quarter's
    // last moment is its season, and the next quarter's first the next.
    for (final (last, first, before, after) in [
      (
        DateTime(2026, 12, 31, 23, 59, 59),
        DateTime(2027),
        (_fall, 2026),
        (_winter, 2027),
      ),
      (
        DateTime(2027, 3, 31, 23, 59, 59),
        DateTime(2027, 4),
        (_winter, 2027),
        (_spring, 2027),
      ),
      (
        DateTime(2027, 6, 30, 23, 59, 59),
        DateTime(2027, 7),
        (_spring, 2027),
        (_summer, 2027),
      ),
      (
        DateTime(2027, 9, 30, 23, 59, 59),
        DateTime(2027, 10),
        (_summer, 2027),
        (_fall, 2027),
      ),
    ]) {
      expect(aniListSeasonOf(last), before, reason: '$last');
      expect(aniListSeasonOf(first), after, reason: '$first');
    }
    // Every month, at its first moment and its last day, and a leap day.
    const byMonth = [
      _winter,
      _winter,
      _winter,
      _spring,
      _spring,
      _spring,
      _summer,
      _summer,
      _summer,
      _fall,
      _fall,
      _fall,
    ];
    for (var month = 1; month <= 12; month++) {
      final first = DateTime(2026, month);
      final lastDay = DateTime(2026, month + 1, 0, 23, 59, 59);
      expect(aniListSeasonOf(first), (
        byMonth[month - 1],
        2026,
      ), reason: '$first');
      expect(aniListSeasonOf(lastDay), (
        byMonth[month - 1],
        2026,
      ), reason: '$lastDay');
    }
    expect(aniListSeasonOf(DateTime(2028, 2, 29)), (_winter, 2028));
    // A date is read by its own fields: the client gives clock.now(), in
    // local time, and a UTC date is not moved into the local one.
    expect(aniListSeasonOf(DateTime.utc(2026, 12, 31, 23, 30)), (_fall, 2026));
    expect(aniListSeasonOf(DateTime.utc(2027, 1, 1, 0, 30)), (_winter, 2027));
    // Each season's name in AniList's `MediaSeason`.
    expect(
      [for (final season in AniListSeason.values) season.graphQl],
      ['WINTER', 'SPRING', 'SUMMER', 'FALL'],
    );
  });

  test('aniListSeasonBefore: the season before winter is fall of the year '
      'before, and before spring is winter of the same year', () {
    expect(aniListSeasonBefore(_winter, 2027), (_fall, 2026));
    expect(aniListSeasonBefore(_spring, 2027), (_winter, 2027));
    expect(aniListSeasonBefore(_summer, 2027), (_spring, 2027));
    expect(aniListSeasonBefore(_fall, 2027), (_summer, 2027));
    // Two years back, a quarter at a time, from winter 2027.
    var quarter = (_winter, 2027);
    final visited = <(AniListSeason, int)>[];
    for (var step = 0; step < 8; step++) {
      quarter = aniListSeasonBefore(quarter.$1, quarter.$2);
      visited.add(quarter);
    }
    expect(visited, [
      (_fall, 2026),
      (_summer, 2026),
      (_spring, 2026),
      (_winter, 2026),
      (_fall, 2025),
      (_summer, 2025),
      (_spring, 2025),
      (_winter, 2025),
    ]);
    // The quarter before a date's is the quarter of the day before its own
    // began, for every day of two years.
    for (
      var day = DateTime(2026);
      day.year < 2028;
      day = DateTime(day.year, day.month, day.day + 1)
    ) {
      final (season, year) = aniListSeasonOf(day);
      final began = DateTime(day.year, 1 + 3 * ((day.month - 1) ~/ 3));
      expect(
        aniListSeasonBefore(season, year),
        aniListSeasonOf(DateTime(began.year, began.month, began.day - 1)),
        reason: '$day',
      );
    }
  });
}
