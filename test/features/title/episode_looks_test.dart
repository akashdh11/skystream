// What a title page shows of each of its episodes (plan 4C, Task 4C-1; 4C-R5):
// one value each, and only those that show something else are new ones. The
// words are title_words_test.dart's to test, the standing
// episode_standing_test.dart's.
import 'package:flutter/widgets.dart' show Locale;
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart' show initializeDateFormatting;
import 'package:sky_core/sky_core.dart' show Episode;
import 'package:sky_data/sky_data.dart'
    show EpisodeKind, EpisodeMark, HistoryEntry, episodeMarkKey;
import 'package:skystream/common/playback/filler_marks.dart' show FillerMarks;
import 'package:skystream/features/title/application/title_shelf.dart';
import 'package:skystream/features/title/application/title_watch.dart';
import 'package:skystream/features/title/domain/episode_scores.dart';
import 'package:skystream/features/title/domain/episode_shelf.dart';
import 'package:skystream/features/title/domain/episode_standing.dart';
import 'package:skystream/features/title/domain/play_plan.dart';
import 'package:skystream/features/title/presentation/episode_looks.dart';
import 'package:skystream/common/extensions/title_kind.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

import 'support/watch_fakes.dart';

const _url = 'https://site.test/title';
final _now = DateTime(2026, 12, 22, 12);
final _en = lookupAppLocalizations(const Locale('en'));
final _hi = lookupAppLocalizations(const Locale('hi'));

final _season = [
  for (var n = 1; n <= 20; n++)
    Episode(
      name: 'Name $n',
      url: 'https://site.test/$n',
      season: 1,
      episode: n,
      runtime: 52,
      description: n == 1 ? ' What happens. ' : ' ',
      airDate: n == 20 ? '2027-01-16' : null,
    ),
];

final _shelf = TitleShelfState(
  TitleKind.series,
  seasons: const [1],
  shown: EpisodeShelf.of(_season),
);

/// What was watched when the person was last at [last] and has seen [seen].
TitleWatchState _watched({
  Episode? last,
  HistoryEntry? row,
  List<Episode> seen = const [],
}) {
  final keys = Map<Episode, List<String>>.identity();
  final marks = <String, EpisodeMark>{};
  for (final episode in _season) {
    keys[episode] = [episodeMarkKey(_url, episode)];
  }
  for (final episode in seen) {
    marks[keys[episode]!.first] = (watched: true, atMs: 1);
  }
  return TitleWatchState(
    last: row ?? (last == null ? null : rowOf(_url, last)),
    lastPlayed: last,
    marks: {1: SeasonMarks(keys, marks)},
  );
}

List<EpisodeLook> _looks({
  TitleWatchState? watched,
  Episode? plays,
  AppLocalizations? l10n,
  TitleShelfState? shelf,
  EpisodeScores scores = const {},
  FillerMarks fillers = FillerMarks.none,
  List<EpisodeLook> before = const [],
}) => episodeLooksOf(
  shelf ?? _shelf,
  watched: watched ?? _watched(),
  plan: PlayThis(plays ?? _season.first),
  l10n: l10n ?? _en,
  now: _now,
  scores: scores,
  fillers: fillers,
  before: before,
);

/// How many of [now] are the very values that [before] has.
int _kept(List<EpisodeLook> before, List<EpisodeLook> now) =>
    now.where((look) => before.any((old) => identical(old, look))).length;

void main() {
  setUpAll(initializeDateFormatting);

  test('has all of an episode, in words', () {
    final looks = _looks(
      watched: _watched(last: _season[2], seen: _season.sublist(0, 2)),
      plays: _season[2],
    );
    expect(looks.map((look) => look.episode), _season);
    final [first, _, third, fourth, ...] = looks;
    expect(first.title, '1. Name 1');
    expect((first.facts, first.status), ('52 min', 'Watched'));
    expect((first.text, fourth.text), ('What happens.', null));
    expect(third.status, '36 min left');
    expect(third.standing, isA<EpisodeUnderWay>());
    expect([first.isPlays, third.isPlays], [false, true]);
    expect((fourth.status, fourth.isPlays), (null, false));
    expect(looks.last.status, 'Airs Jan 16, 2027');
  });

  test('the one the player only moved on to is not "Last watched"', () {
    String? third({required bool movedOn}) {
      final next = _season[2];
      final row = rowOf(_url, next, at: 0, movedOn: movedOn);
      return _looks(
        watched: _watched(last: next, row: row, seen: [_season[1]]),
        plays: next,
      )[2].status;
    }

    expect(third(movedOn: true), isNull);
    expect(third(movedOn: false), 'Last watched');
  });

  test('one mark gives one new value, and nineteen that are the same', () {
    final before = _looks();
    final now = _looks(
      watched: _watched(seen: [_season[4]]),
      before: before,
    );
    expect(_kept(before, now), 19);
    expect(identical(before[4], now[4]), isFalse);
    expect(now[4].status, 'Watched');
  });

  test('Play going on gives two', () {
    final before = _looks();
    final now = _looks(plays: _season[1], before: before);
    expect(_kept(before, now), 18);
    expect(now[1].isPlays, isTrue);
  });

  test('with nothing changed the list is the same one', () {
    final before = _looks();
    expect(identical(_looks(before: before), before), isTrue);
  });

  test('the order turned keeps each value', () {
    final before = _looks();
    final now = _looks(
      shelf: TitleShelfState(
        TitleKind.series,
        seasons: const [1],
        shown: EpisodeShelf.of(_season, ascending: false),
      ),
      before: before,
    );
    expect(_kept(before, now), 20);
    expect(now, before.reversed);
  });

  test('another language says it anew', () {
    final before = _looks();
    final now = _looks(l10n: _hi, before: before);
    expect(_kept(before, now), 0);
    expect(now.first.facts, '52 मिनट');
  });

  group('a filler episode', () {
    const fillers = FillerMarks({
      (1, 2): EpisodeKind.filler,
      (1, 3): EpisodeKind.recap,
    });
    final aired = TitleShelfState(
      TitleKind.series,
      seasons: const [1],
      shown: EpisodeShelf.of([
        for (final episode in _season.take(4))
          Episode(
            name: episode.name,
            url: episode.url,
            season: 1,
            episode: episode.episode,
            runtime: 24,
            rating: 6.1,
            airDate: '2026-03-0${episode.episode}',
          ),
      ]),
    );

    test('has a tag before its facts, which go without the day, and is spoken '
        'so', () {
      final [first, second, third, _] = _looks(shelf: aired, fillers: fillers);
      expect((first.tag, first.facts), (null, '★ 6.1 · 24 min · Mar 1, 2026'));
      expect((second.tag, second.facts), ('Filler', '★ 6.1 · 24 min'));
      expect((third.tag, third.facts), ('Recap', '★ 6.1 · 24 min'));
      expect(second.spoken, 'Episode 2, Name 2, Filler, Rated 6.1, 24 minutes');
      expect(second.atFirst, isNull);
    });

    test('that is known late keeps what the card showed at first, before and '
        'after a score', () {
      const scores = {2: 8.4};
      const first = (tag: null, facts: '52 min');
      final before = _looks();
      final tagged = _looks(fillers: fillers, before: before);
      expect(_kept(before, tagged), 18);
      expect((tagged[1].tag, tagged[1].atFirst), ('Filler', first));
      final both = _looks(fillers: fillers, scores: scores, before: tagged);
      expect((both[1].facts, both[1].atFirst), ('★ 8.4 · 52 min', first));

      final scored = _looks(scores: scores);
      expect(
        _looks(fillers: fillers, scores: scores, before: scored)[1].atFirst,
        (tag: null, facts: '★ 8.4 · 52 min'),
      );
    });
  });

  group("TMDB's score for an episode that came without one", () {
    const scores = {2: 8.36, 3: 7.0};

    test('is one of its facts, and is spoken', () {
      final [first, second, third, ...] = _looks(scores: scores);
      expect((first.facts, second.facts), ('52 min', '★ 8.4 · 52 min'));
      expect(third.facts, '★ 7.0 · 52 min');
      expect(second.spoken, 'Episode 2, Name 2, Rated 8.4, 52 minutes');
      // It was there with the card.
      expect([first.atFirst, second.atFirst], [null, null]);
    });

    test('that comes late gives as many new values, which keep what the card '
        'showed at first', () {
      final before = _looks();
      final now = _looks(scores: scores, before: before);
      expect(_kept(before, now), 18);
      expect(now[1].facts, '★ 8.4 · 52 min');
      expect(now[1].atFirst, (tag: null, facts: '52 min'));

      // A mark after it, and then the score going: nothing jumps by either.
      final marked = _looks(
        scores: scores,
        watched: _watched(seen: [_season[1]]),
        before: now,
      );
      expect(_kept(now, marked), 19);
      expect(marked[1].atFirst, (tag: null, facts: '52 min'));
      expect(_looks(before: marked), before);
    });

    test('never takes the place of its own', () {
      final own = Episode(
        name: 'Name 1',
        url: 'https://site.test/1',
        season: 1,
        episode: 1,
        rating: 6.1,
        runtime: 52,
      );
      final [look] = _looks(
        shelf: TitleShelfState(
          TitleKind.series,
          seasons: const [1],
          shown: EpisodeShelf.of([own]),
        ),
        scores: const {1: 9.9},
      );
      expect(look.facts, '★ 6.1 · 52 min');
      expect(look.spoken, contains('Rated 6.1'));
    });
  });
}
