// What Play plays (plan 4B, Task 4B-2; R10 of the phase's overview).
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show DubStatus, Episode;
import 'package:sky_data/sky_data.dart'
    show EpisodeMark, EpisodeProgressEntry, HistoryEntry;
import 'package:skystream/features/title/domain/play_plan.dart';

const _hour = 60 * 60 * 1000;
final _now = DateTime(2026, 12, 22, 12);

Episode _ep(
  int season,
  int number, {
  String? name,
  DubStatus dub = DubStatus.none,
  DateTime? airs,
  String? airDate,
  bool place = false,
}) => Episode(
  name: name ?? 'Episode $number',
  url: 'https://site.example/$season/$number/${dub.name}/${name ?? ''}',
  season: season,
  episode: number,
  numberIsPlace: place,
  dubStatus: dub,
  airedAt: airs,
  airDate: airDate,
);

List<Episode> _season(
  int season,
  int count, {
  DubStatus dub = DubStatus.none,
}) => [for (var i = 1; i <= count; i++) _ep(season, i, dub: dub)];

HistoryEntry _row(
  Episode? episode, {
  double at = 0.4,
  int time = 1000,
  bool movedOn = false,
  int durationMs = _hour,
  String? name,
}) => HistoryEntry(
  titleUrl: 'https://site.example/title',
  title: 'Glass Harbor',
  posterUrl: '',
  contentType: episode == null ? 'movie' : 'series',
  positionMs: (at * durationMs).round(),
  durationMs: durationMs,
  lastStreamUrl: movedOn ? null : 'https://cdn.example/film.mp4',
  lastEpisodeUrl: episode?.url,
  season: episode?.season,
  episode: episode?.episode,
  episodeTitle: name ?? episode?.name,
  updatedAtMs: time,
);

Map<String, EpisodeProgressEntry> _points(
  Map<Episode, double> places, {
  int time = 500,
}) => {
  for (final MapEntry(key: episode, value: at) in places.entries)
    episode.url: EpisodeProgressEntry(
      episodeUrl: episode.url,
      titleUrl: 'https://site.example/title',
      season: episode.season,
      episode: episode.episode,
      positionMs: (at * _hour).round(),
      durationMs: _hour,
      updatedAtMs: time,
    ),
};

/// Marks by the episode's address: when it was marked as watched, or minus that
/// time when it was marked as not watched.
EpisodeMark? Function(Episode) _marks(Map<Episode, int> times) {
  final byUrl = {
    for (final MapEntry(:key, :value) in times.entries) key.url: value,
  };
  // An episode that isn't here has no address.
  final byNumber = {
    for (final MapEntry(:key, :value) in times.entries)
      (key.season, key.episode): value,
  };
  return (episode) => switch (episode.url.isEmpty
      ? byNumber[(episode.season, episode.episode)]
      : byUrl[episode.url]) {
    null => null,
    final time => (watched: time >= 0, atMs: time.abs()),
  };
}

PlayPlan _plan(
  List<List<Episode>?> seasons, {
  int first = 1,
  HistoryEntry? last,
  Map<String, EpisodeProgressEntry> points = const {},
  Map<Episode, int> marks = const {},
  Map<int, int> watchedIn = const {},
  DubStatus? kind,
  ({int season, int episode})? card,
  int? from,
  ({int season, int episode})? asked,
  Set<Episode> fillers = const {},
}) => seriesPlan(
  seasons: [
    for (final (index, episodes) in seasons.indexed)
      (number: first + index, episodes: episodes),
  ],
  now: _now,
  last: last,
  points: points,
  markOf: _marks(marks),
  watchedIn: (season) => watchedIn[season],
  kind: kind,
  card: card,
  from: from,
  asked: asked,
  passes: fillers.isEmpty ? null : fillers.contains,
);

/// The episode [plan] plays.
Episode? _played(PlayPlan plan) => (plan as PlayThis).episode;

void main() {
  // The rule is sky_core's, which the player asks too (resume_rule.dart).
  group('a place is resumed', () {
    test('from 2 % to under 95 %, in something of 30 seconds or longer', () {
      expect(resumeAt(0, _hour), isNull);
      expect(resumeAt(_hour ~/ 50 - 1, _hour), isNull);
      expect(resumeAt(_hour ~/ 50, _hour), isNotNull);
      expect(resumeAt((0.95 * _hour).round() - 1, _hour), isNotNull);
      expect(resumeAt((0.95 * _hour).round(), _hour), isNull);
      expect(resumeAt(15000, 29999), isNull);
      expect(resumeAt(15000, 30000), isNotNull);
      expect(resumeAt(0, 0), isNull);
    });

    test('with how far it is and how much is left', () {
      final at = resumeAt(_hour ~/ 4, _hour)!;
      expect(at.fraction, 0.25);
      expect(at.left, const Duration(minutes: 45));
    });
  });

  group('a film', () {
    test('goes on where it was left, also with its last minutes to go, and '
        'from the start once nothing is left', () {
      expect(filmPlan(null), const PlayThis(null));
      expect(
        filmPlan(_row(null, at: 0.4)),
        const PlayThis(
          null,
          resume: ResumeAt(positionMs: 1440000, durationMs: _hour),
        ),
      );
      expect(
        filmPlan(_row(null, at: 0.9)),
        const PlayThis(
          null,
          resume: ResumeAt(positionMs: 3240000, durationMs: _hour),
        ),
      );
      expect(filmPlan(_row(null, at: 0.95)), const PlayThis(null));
    });

    test('goes on in the copy that was watched, known by its name', () {
      Episode copy(String name, String at) =>
          Episode(name: name, url: 'https://site.test/$at');
      final sub = copy('Film (Sub)', 'sub'), dub = copy('Film (Dub)', 'dub');
      Episode? of(String? name, List<Episode> copies) => (filmPlan(
        _row(null, name: name),
        copies: copies,
      ) as PlayThis).episode;
      expect(of('Film (Dub)', [sub, dub]), same(dub));
      expect(of('Film (Sub)', [sub, dub]), same(sub));
      expect(of('Gone', [sub, dub]), isNull);
      expect(of(null, [sub, dub]), isNull);
      expect(of('Film (Dub)', [dub, sub, copy('Film (Dub)', '2')]), isNull);
      expect(of('Film (Dub)', const []), isNull);
      expect(
        filmPlan(null, copies: [sub, dub]),
        const PlayThis(null),
        reason: 'nobody has chosen one',
      );
    });
  });

  group('with a history', () {
    test('Play goes on with the episode it names', () {
      final s1 = _season(1, 5);
      expect(
        _plan([s1], last: _row(s1[2]), points: _points({s1[2]: 0.4})),
        PlayThis(
          s1[2],
          resume: const ResumeAt(positionMs: 1440000, durationMs: _hour),
        ),
      );
    });

    test('begun in the third season, it goes on there, whatever was never '
        'watched before it', () {
      final seasons = [_season(1, 3), _season(2, 3), _season(3, 3)];
      expect(_played(_plan(seasons, last: _row(seasons[2][0]))), seasons[2][0]);
    });

    test('the next one, which the player has moved on to, plays from the '
        'start', () {
      final s1 = _season(1, 5);
      expect(
        _plan(
          [s1],
          last: _row(s1[3], at: 0, movedOn: true),
          points: _points({s1[2]: 0.95, s1[3]: 0}),
          marks: {s1[2]: 900},
        ),
        PlayThis(s1[3]),
      );
    });

    test('left at 85 % or more, it goes on with the next one', () {
      final s1 = _season(1, 5);
      expect(
        _plan(
          [s1],
          last: _row(s1[2], at: 0.85),
          points: _points({s1[2]: 0.85}),
          marks: {s1[2]: 900},
        ),
        PlayThis(s1[3]),
      );
      expect(
        _played(_plan([s1], last: _row(s1[2], at: 0.8499))),
        s1[2],
        reason: 'under 85 % it is not finished',
      );
    });

    test(
      'so does one that another device left there, whose row names no link',
      () {
        final s1 = _season(1, 5);
        expect(
          _plan([s1], last: _row(s1[2], at: 0.9, movedOn: true)),
          PlayThis(s1[3]),
        );
      },
    );

    test('marked as watched since, it goes on with the next one, and marked '
        'before that it doesn\'t', () {
      final s1 = _season(1, 5);
      final last = _row(s1[2], at: 0.4, time: 1000);
      expect(_played(_plan([s1], last: last, marks: {s1[2]: 1001})), s1[3]);
      expect(_played(_plan([s1], last: last, marks: {s1[2]: 999})), s1[2]);
    });

    test('marked as not watched since, it plays again although it was left at '
        'its end', () {
      final s1 = _season(1, 5);
      expect(
        _played(
          _plan([s1], last: _row(s1[2], at: 0.95), marks: {s1[2]: -2000}),
        ),
        s1[2],
      );
    });

    test('it passes over the ones after it that were watched, into the next '
        'season', () {
      final seasons = [_season(1, 3), _season(2, 3)];
      final [s1, s2] = seasons;
      expect(
        _played(
          _plan(
            seasons,
            last: _row(s1[1], at: 0.95),
            marks: {s1[1]: 900, s1[2]: 950, s2[0]: 960},
          ),
        ),
        s2[1],
      );
    });

    test('and a next one that was begun is resumed', () {
      final s1 = _season(1, 3);
      final plan = _plan(
        [s1],
        last: _row(s1[0], at: 0.95),
        points: _points({s1[0]: 0.95, s1[1]: 0.5}),
      );
      expect((plan as PlayThis).episode, s1[1]);
      expect(plan.resume?.fraction, 0.5);
    });

    test(
      'an episode is found by its address, else by its season and number',
      () {
        final s1 = _season(1, 5);
        final moved = Episode(name: 'x', url: 'old', season: 1, episode: 4);
        expect(_played(_plan([s1], last: _row(moved))), s1[3]);
        // Of two with one number, the one of that name.
        final two = [
          _ep(1, 1, name: 'Episode 1 Hindi'),
          _ep(1, 1, name: 'Episode 1 English'),
        ];
        final was = Episode(
          name: 'Episode 1 English',
          url: 'old',
          season: 1,
          episode: 1,
        );
        expect(_played(_plan([two], last: _row(was))), two[1]);
      },
    );

    test('but never by a number that is only its place in the list', () {
      // The list grew at its top: what was the first is the second now.
      final list = [
        _ep(1, 1, name: 'New', place: true),
        _ep(1, 2, place: true),
      ];
      final was = Episode(name: 'Old', url: 'gone', season: 1, episode: 1);
      expect(
        _plan([list], last: _row(was, at: 0.95)),
        PlayThis(list[0]),
        reason: 'as with no history: nothing of it was watched',
      );
    });

    test('an episode the title no longer has counts as no history', () {
      final s1 = _season(1, 2);
      final gone = Episode(name: 'x', url: 'old', season: 1, episode: 9);
      expect(_played(_plan([s1], last: _row(gone))), s1[0]);
    });
  });

  group('dubs and languages', () {
    test('after a dub comes the next dub', () {
      final list = [
        ..._season(1, 3, dub: DubStatus.subbed),
        ..._season(1, 3, dub: DubStatus.dubbed),
      ];
      final dubs = [
        for (final e in list)
          if (e.dubStatus == .dubbed) e,
      ];
      expect(_played(_plan([list], last: _row(dubs[1], at: 0.95))), dubs[2]);
    });

    test('of a kind with nothing left the other kind is not offered', () {
      final subs = _season(1, 3, dub: DubStatus.subbed);
      final dubs = _season(1, 2, dub: DubStatus.dubbed);
      final plan = _plan(
        [
          [...subs, ...dubs],
        ],
        last: _row(dubs[1], at: 0.95),
        marks: {dubs[0]: 800, dubs[1]: 900},
      );
      expect(plan, PlayThis(dubs[0], opensAt: dubs[1]));
    });

    test('after "Episode 1 Hindi" comes "Episode 2 Hindi"', () {
      final list = [
        for (var i = 1; i <= 3; i++) ...[
          _ep(1, i, name: 'Episode $i English'),
          _ep(1, i, name: 'Episode $i Hindi'),
        ],
      ];
      Episode? after(Episode episode) =>
          _played(_plan([list], last: _row(episode, at: 0.95)));
      expect(after(list[1])?.name, 'Episode 2 Hindi');
      expect(after(list[0])?.name, 'Episode 2 English');
    });

    test('and the only "Episode 2" when there is no Hindi one', () {
      final list = [
        _ep(1, 1, name: 'Episode 1 English'),
        _ep(1, 1, name: 'Episode 1 Hindi'),
        _ep(1, 2, name: 'Episode 2 English'),
      ];
      expect(_played(_plan([list], last: _row(list[1], at: 0.95))), list[2]);
    });

    test('episodes without a number are each their own', () {
      final list = [
        for (final n in ['a', 'b', 'c']) _ep(0, 0, name: n),
      ];
      expect(_played(_plan([list], last: _row(list[0], at: 0.95))), list[1]);
    });

    test('an entry that says neither is one of both', () {
      final list = [
        _ep(1, 1, dub: DubStatus.subbed),
        _ep(1, 1, dub: DubStatus.dubbed),
        _ep(1, 2),
        _ep(1, 3, dub: DubStatus.subbed),
        _ep(1, 3, dub: DubStatus.dubbed),
      ];
      expect(_played(_plan([list], last: _row(list[1], at: 0.95))), list[2]);
      expect(_played(_plan([list], last: _row(list[0], at: 0.95))), list[2]);
      // It doesn't say how to go on, so what the person has chosen does.
      final after = _row(list[2], at: 0.95);
      expect(_played(_plan([list], last: after)), list[3]);
      expect(
        _played(_plan([list], last: after, kind: DubStatus.dubbed)),
        list[4],
      );
    });

    test('a season that has one kind is shown whole, and played whole', () {
      final dubs = _season(1, 2, dub: DubStatus.dubbed);
      final both = [
        ..._season(2, 2, dub: DubStatus.subbed),
        ..._season(2, 2, dub: DubStatus.dubbed),
      ];
      final subs = _season(3, 2, dub: DubStatus.subbed);
      final seasons = [dubs, both, subs];
      // It begins with the first season, not with the first Sub.
      expect(_played(_plan(seasons)), dubs[0]);
      expect(_played(_plan(seasons, kind: DubStatus.subbed)), dubs[0]);
      expect(_played(_plan(seasons, last: _row(dubs[1], at: 0.95))), both[2]);
      // The third season has no dub, and is still what comes next.
      expect(_played(_plan(seasons, last: _row(both[3], at: 0.95))), subs[0]);
      // Ticked by hand, with the other kind chosen for what follows.
      final ticked = {dubs[0]: 5, dubs[1]: 6};
      expect(_played(_plan(seasons, marks: ticked)), both[2]);
      expect(
        _played(_plan(seasons, marks: ticked, kind: DubStatus.subbed)),
        both[0],
      );
    });

    test('a season whose dubs lag behind its subs isn\'t left for one that has '
        'no dub yet', () {
      final dubs = _season(1, 2, dub: DubStatus.dubbed);
      final first = [..._season(1, 4, dub: DubStatus.subbed), ...dubs];
      first.sort((a, b) => a.episode.compareTo(b.episode));
      final subs = _season(2, 2, dub: DubStatus.subbed);
      final last = _row(dubs[1], at: 0.95);
      final marks = {dubs[0]: 800, dubs[1]: 900};
      expect(
        _plan([first, subs], last: last, marks: marks),
        PlayThis(dubs[0], opensAt: dubs[1]),
      );
      // But for one that has: a sub without a dub can be an extra.
      final later = _season(3, 2, dub: DubStatus.dubbed);
      expect(
        _played(_plan([first, subs, later], last: last, marks: marks)),
        later[0],
      );
    });

    test('with no history it is Sub, unless the person has chosen, or last '
        'watched the other', () {
      final subs = _season(1, 3, dub: DubStatus.subbed);
      final dubs = _season(1, 3, dub: DubStatus.dubbed);
      final list = [...dubs, ...subs];
      expect(_played(_plan([list])), subs[0]);
      expect(_played(_plan([list], kind: DubStatus.dubbed)), dubs[0]);
      expect(_played(_plan([list], marks: {dubs[0]: 5})), dubs[1]);
      expect(
        _played(_plan([list], marks: {dubs[0]: 5}, kind: DubStatus.subbed)),
        subs[0],
      );
    });
  });

  group('without a history', () {
    test('Play plays the first', () {
      final seasons = [_season(1, 3), _season(2, 3)];
      expect(_plan(seasons), PlayThis(seasons[0][0]));
    });

    test('after the finale the first unwatched after the last watched one, so '
        'a new episode plays', () {
      final s1 = _season(1, 4);
      final seen = {for (final e in s1.take(3)) e: 10};
      expect(_plan([s1], marks: seen), PlayThis(s1[3]));
      // One that was skipped before doesn't hold it back.
      expect(_plan([s1], marks: {s1[0]: 1, s1[2]: 3}), PlayThis(s1[3]));
    });
  });

  group('with nothing left after it', () {
    test('Play plays the first unwatched, and the page opens at the end', () {
      final s1 = _season(1, 4);
      expect(
        _plan(
          [s1],
          last: _row(s1[3], at: 0.95),
          marks: {s1[0]: 1, s1[2]: 3, s1[3]: 900},
        ),
        PlayThis(s1[1], opensAt: s1[3]),
      );
    });

    test('and the first when all of it was watched', () {
      final s1 = _season(1, 3);
      expect(
        _plan(
          [s1],
          last: _row(s1[2], at: 0.95),
          marks: {for (final (i, e) in s1.indexed) e: 10 + i},
        ),
        PlayThis(s1[0], opensAt: s1[2]),
      );
    });
  });

  group('a series seen a second time', () {
    final seasons = [_season(1, 8), _season(2, 4)];
    final [s1, s2] = seasons;
    final firstTime = {for (final (i, e) in s1.indexed) e: 10 + i};

    test('goes on with the next one, not with the season that is new', () {
      final marks = {...firstTime, s1[0]: 500, s1[1]: 600, s1[2]: 900};
      expect(
        _played(
          _plan(
            seasons,
            last: _row(s1[2], at: 0.93),
            points: _points({s1[0]: 0.97, s1[1]: 0.97}, time: 610),
            marks: marks,
          ),
        ),
        s1[3],
      );
    });

    test('from its first episode on', () {
      expect(
        _played(
          _plan(
            seasons,
            last: _row(s1[0], at: 0.93),
            marks: {...firstTime, s1[0]: 900},
          ),
        ),
        s1[1],
      );
    });

    test('and with the one the player has moved on to, which was watched '
        'before', () {
      expect(
        _plan(
          seasons,
          last: _row(s1[3], at: 0, movedOn: true),
          points: _points({s1[3]: 0}),
          marks: {...firstTime, s1[0]: 500, s1[1]: 600, s1[2]: 900},
        ),
        PlayThis(s1[3]),
      );
    });

    test('but one favourite seen again changes nothing: what is new comes '
        'next', () {
      expect(
        _played(
          _plan(
            seasons,
            last: _row(s1[4], at: 0.93),
            marks: {...firstTime, s1[4]: 900},
          ),
        ),
        s2[0],
      );
    });

    test('nor does the first episode of a season', () {
      final three = [_season(1, 2), _season(2, 2), _season(3, 2)];
      final [a, b, c] = three;
      expect(
        _played(
          _plan(
            three,
            last: _row(b[0], at: 0.93),
            marks: {a[0]: 1, a[1]: 2, b[0]: 900, b[1]: 4},
          ),
        ),
        c[0],
      );
    });

    test('and with all of it watched before, the one after it', () {
      final marks = {
        for (final (i, e) in [...s1, ...s2].indexed) e: 10 + i,
        s1[4]: 900,
      };
      expect(
        _played(_plan(seasons, last: _row(s1[4], at: 0.93), marks: marks)),
        s1[5],
      );
    });

    test('but not one whose marks were set by hand, in whatever order: the '
        'player never came to the end of what they are on', () {
      final three = [...seasons, _season(3, 2)];
      final [_, _, s3] = three;
      // The player ended the first four, and was in the fifth.
      final played = _points({for (final e in s1.take(4)) e: 0.96}, time: 100);
      final last = _row(s1[4], at: 0.4, time: 200);
      for (final (first, second) in [(s1, s2), (s2, s1)]) {
        final marks = {
          for (final e in first) e: 800,
          for (final e in second) e: 900,
        };
        expect(
          _played(_plan(three, last: last, points: played, marks: marks)),
          s3[0],
        );
        // With nothing new it starts again, and the page opens at the end.
        expect(
          _plan(seasons, last: last, points: played, marks: marks),
          PlayThis(s1[0], opensAt: s2.last),
        );
      }
    });

    test('a season marked by hand at one time is watched, all of it', () {
      expect(
        _played(
          _plan(
            seasons,
            last: _row(s1[2], at: 0.4, time: 700),
            marks: {for (final e in s1) e: 800},
          ),
        ),
        s2[0],
      );
    });
  });

  group('an episode that has not aired', () {
    Episode coming(int number) =>
        _ep(1, number, airs: _now.add(const Duration(days: 3)));

    test('is passed over, also when the player has moved on to it', () {
      final list = [_ep(1, 1), _ep(1, 2), coming(3)];
      final plan = _plan(
        [list],
        last: _row(list[2], at: 0, movedOn: true),
        marks: {list[0]: 1, list[1]: 900},
      );
      expect(plan, PlayThis(list[0], opensAt: list[2]));
    });

    test('plays once the person has begun it', () {
      final list = [_ep(1, 1), coming(2)];
      expect(
        _played(
          _plan([list], last: _row(list[1]), points: _points({list[1]: 0.4})),
        ),
        list[1],
      );
    });

    test('plays when there is no other', () {
      final list = [coming(1), coming(2)];
      expect(_played(_plan([list])), list[0]);
    });

    test('is one whose day is still to come; today\'s has aired, and so has '
        'one whose date is no more than a text', () {
      final list = [
        _ep(1, 1),
        _ep(1, 2, airDate: '2026-12-23'),
        _ep(1, 3, airDate: '2026-12-22'),
      ];
      Episode? after(List<Episode> episodes) =>
          _played(_plan([episodes], last: _row(episodes[0], at: 0.95)));
      expect(after(list), list[2]);
      final text = [_ep(1, 1), _ep(1, 2, airDate: 'Dec 30')];
      expect(after(text), text[1]);
    });
  });

  group('Specials', () {
    test('are never picked while there is a season', () {
      final seasons = [_season(0, 2), _season(1, 2)];
      expect(_played(_plan(seasons, first: 0)), seasons[1][0]);
      expect(
        _played(
          _plan(
            seasons,
            first: 0,
            marks: {for (final e in seasons[1]) e: 5},
            last: _row(seasons[1][1], at: 0.95),
          ),
        ),
        seasons[1][0],
      );
    });

    test('play when the history names one, and after the last of them the '
        'series goes on', () {
      final seasons = [_season(0, 2), _season(1, 2)];
      final [specials, s1] = seasons;
      expect(
        _played(_plan(seasons, first: 0, last: _row(specials[0]))),
        specials[0],
      );
      expect(
        _played(_plan(seasons, first: 0, last: _row(specials[0], at: 0.95))),
        specials[1],
      );
      expect(
        _played(_plan(seasons, first: 0, last: _row(specials[1], at: 0.95))),
        s1[0],
      );
    });

    test('play when there is nothing else', () {
      final specials = _season(0, 2);
      expect(_played(_plan([specials], first: 0)), specials[0]);
    });
  });

  group('a season that isn\'t here yet', () {
    test('is asked for when the history names it, and no other is', () {
      final s3 = _season(3, 3);
      expect(
        _plan([null, null, null], last: _row(s3[1])),
        const PlayNeedsSeason(3),
      );
      expect(_played(_plan([null, null, s3], last: _row(s3[1]))), s3[1]);
    });

    test('is asked for after the last one of the season before', () {
      final s1 = _season(1, 2);
      final last = _row(s1[1], at: 0.95);
      expect(
        _plan([s1, null], last: last),
        const PlayNeedsSeason(2, mayGoOn: true),
      );
    });

    test('is asked for when it is the first and nothing was watched', () {
      expect(_plan([null, null]), const PlayNeedsSeason(1));
    });

    test('is not waited for while one that is here has something left', () {
      final s2 = _season(2, 2);
      expect(
        _plan([null, s2], last: _row(s2[1], at: 0.95)),
        PlayThis(s2[0], opensAt: s2[1]),
      );
    });

    // It was the first of the last season, and another one as soon as the
    // person looked at season 2.
    test('is asked for to start again from the first, and no other is', () {
      final s1 = _season(1, 2), s3 = _season(3, 2);
      final last = _row(s3[1], at: 0.95);
      final marks = {s3[0]: 1};
      expect(
        _plan([null, null, s3], last: last, marks: marks),
        PlayNeedsSeason(1, opensAt: s3[1]),
      );
      expect(
        _plan(
          [s1, null, s3],
          last: last,
          marks: {...marks, for (final episode in s1) episode: 1},
        ),
        PlayThis(s1[0], opensAt: s3[1]),
      );
      expect(
        _plan([s1, null, s3], last: last, marks: {...marks, s1[0]: 1}),
        PlayThis(s1[1], opensAt: s3[1]),
      );
    });

    test('is not asked for when it has come with nothing in it', () {
      final s2 = _season(2, 2);
      expect(
        _plan([const [], s2], last: _row(s2[1], at: 0.95), marks: {s2[0]: 1}),
        PlayThis(s2[0], opensAt: s2[1]),
      );
    });
  });

  // Only a TMDB series' seasons come one at a time, and their marks are known
  // before them (plan 4D, 4D-R3).
  group('without a history, and marks in seasons that aren\'t here', () {
    test('the one of the newest mark is asked for, and Play goes on in it', () {
      final s1 = _season(1, 2), s4 = _season(4, 3);
      final marks = {for (final e in s1) e: 1, s4[0]: 9, s4[1]: 9};
      const elsewhere = {2: 5, 3: 7, 4: 9};
      expect(
        _plan([null, null, null, null], watchedIn: elsewhere),
        const PlayNeedsSeason(4),
        reason: 'before the first is here',
      );
      expect(
        _plan([s1, null, null, null], marks: marks, watchedIn: elsewhere),
        const PlayNeedsSeason(4),
      );
      expect(
        _played(
          _plan([s1, null, null, s4], marks: marks, watchedIn: elsewhere),
        ),
        s4[2],
      );
    });

    test('the page can\'t open at one that another comes after: Play may go '
        'on in that', () {
      expect(
        _plan([null, null, null], watchedIn: const {1: 3, 2: 5}),
        const PlayNeedsSeason(2, mayGoOn: true),
      );
    });

    test('of two marked at one time the later one counts', () {
      final s1 = _season(1, 2);
      expect(
        _plan(
          [s1, null, null],
          marks: {for (final e in s1) e: 5},
          watchedIn: const {2: 5, 3: 5},
        ),
        const PlayNeedsSeason(3),
      );
    });

    // What Play plays may not change because a person looked at a season.
    test('it is the same once the others are here', () {
      final all = [_season(1, 2), _season(2, 3), _season(3, 2)];
      final marks = {for (final e in all[0]) e: 5, all[1][0]: 8, all[2][0]: 3};
      const elsewhere = {1: 5, 2: 8, 3: 3};
      for (final shown in [
        [all[0], all[1], null],
        [null, all[1], null],
        [null, all[1], all[2]],
        all,
      ]) {
        expect(
          _played(_plan(shown, marks: marks, watchedIn: elsewhere)),
          all[1][1],
        );
      }
    });

    test('a history that names an episode is what counts', () {
      final s1 = _season(1, 3);
      expect(
        _played(
          _plan([s1, null], last: _row(s1[1]), watchedIn: const {2: 9999}),
        ),
        s1[1],
      );
    });
  });

  group('a row whose season isn\'t here', () {
    final named = _ep(2, 3);
    PlayPlan of(HistoryEntry row, {Map<Episode, int> marks = const {}}) =>
        _plan([null, null, null], last: row, marks: marks);

    test('is where the page opens, begun or next in line', () {
      expect(of(_row(named)), const PlayNeedsSeason(2));
      expect(of(_row(named, at: 0, movedOn: true)), const PlayNeedsSeason(2));
    });

    test('may not be, once its episode is over', () {
      const over = PlayNeedsSeason(2, mayGoOn: true);
      expect(of(_row(named, at: 0.95)), over);
      expect(of(_row(named), marks: {named: 2000}), over);
      expect(of(_row(named), marks: {named: 500}), const PlayNeedsSeason(2));
    });
  });

  group('a card that stood for an episode', () {
    const card = (season: 2, episode: 2);
    final s1 = _season(1, 2), s2 = _season(2, 3);

    test('has that one played, whose season is asked for', () {
      expect(_plan([null, null], card: card), const PlayNeedsSeason(2));
      expect(_played(_plan([null, s2], card: card)), s2[1]);
    });

    test('or the next, once it was watched', () {
      final marks = {s2[1]: 5};
      expect(
        _plan([null, null], card: card, marks: marks),
        const PlayNeedsSeason(2, mayGoOn: true),
      );
      expect(_played(_plan([null, s2], card: card, marks: marks)), s2[2]);
    });

    test('says nothing where the history does, or the title hasn\'t it', () {
      expect(_played(_plan([s1, s2], card: card, last: _row(s1[1]))), s1[1]);
      for (final gone in const [
        (season: 7, episode: 1),
        (season: 2, episode: 9),
      ]) {
        expect(_played(_plan([s1, s2], card: gone)), s1[0]);
      }
    });
  });

  group('an episode that was asked for from somewhere else', () {
    const asked = (season: 2, episode: 2);
    final s1 = _season(1, 2), s2 = _season(2, 3);

    test(
      'is played whatever the history and the marks say, from its place',
      () {
        for (final last in [null, _row(s1[1]), _row(s2[0], at: 0.95)]) {
          final plan = _plan(
            [s1, s2],
            asked: asked,
            last: last,
            marks: {s2[1]: 5},
            points: _points({s2[1]: 0.5}),
          );
          expect(_played(plan), s2[1]);
          expect((plan as PlayThis).resume?.fraction, 0.5);
        }
      },
    );

    test('has its season asked for, and nothing after it', () {
      expect(
        _plan([s1, null], asked: asked, last: _row(s1[1]), marks: {s2[1]: 5}),
        const PlayNeedsSeason(2),
      );
    });

    test('counts for nothing where the title has not got it', () {
      for (final gone in const [
        (season: 7, episode: 1),
        (season: 2, episode: 9),
      ]) {
        expect(_played(_plan([s1, s2], asked: gone, last: _row(s1[1]))), s1[1]);
      }
      // One whose number is only its place in the list isn't known by it.
      expect(
        _played(
          _plan(
            [
              [_ep(1, 1), _ep(1, 2, place: true)],
            ],
            asked: (season: 1, episode: 2),
          ),
        ),
        _ep(1, 1),
      );
    });

    test('is the Sub or the Dub that is shown, or the one there is', () {
      final both = [
        ..._season(1, 3, dub: DubStatus.subbed),
        ..._season(1, 2, dub: DubStatus.dubbed),
      ];
      Episode? of(int number, DubStatus? kind) => _played(
        _plan([both], asked: (season: 1, episode: number), kind: kind),
      );
      expect(of(2, null), both[1]);
      expect(of(2, DubStatus.dubbed), both[4]);
      expect(of(3, DubStatus.dubbed), both[2]);
    });

    test('of no season is in the first where there are no Specials', () {
      const special = (season: 0, episode: 2);
      expect(_played(_plan([s1], asked: special)), s1[1]);
      final specials = _season(0, 2);
      expect(
        _played(_plan([specials, s1], first: 0, asked: special)),
        specials[1],
      );
    });
  });

  // 4D-R12: an anime's entry stands for one season of the TMDB series.
  group('from the season an entry stands for', () {
    final all = [_season(1, 2), _season(2, 2), _season(3, 2)];

    test('Play plays the first that wasn\'t watched', () {
      expect(_plan([null, null, null], from: 2), const PlayNeedsSeason(2));
      expect(_played(_plan([null, all[1], null], from: 2)), all[1][0]);
      expect(
        _played(_plan([null, all[1], null], from: 2, marks: {all[1][0]: 1})),
        all[1][1],
      );
    });

    test('and goes on in the next one, whatever is left before it', () {
      final marks = {for (final e in all[1]) e: 1};
      expect(
        _plan([null, all[1], null], from: 2, marks: marks),
        const PlayNeedsSeason(3),
      );
      expect(_played(_plan(all, from: 2, marks: marks)), all[2][0]);
    });

    test('the page can\'t open there before it is known what was watched of '
        'it', () {
      expect(
        _plan([null, null, null], from: 2, watchedIn: const {2: 4}),
        const PlayNeedsSeason(2, mayGoOn: true),
      );
    });

    test('with all of it watched it is as without one', () {
      final marks = {for (final e in all[2]) e: 1};
      expect(_plan(all, from: 3, marks: marks), _plan(all, marks: marks));
    });

    test('that hasn\'t aired, the page opens there and Play starts at the '
        'first', () {
      final soon = [
        for (var i = 1; i <= 2; i++) _ep(3, i, airs: DateTime(2027, 1, i)),
      ];
      expect(
        _plan([null, null, soon], from: 3),
        PlayNeedsSeason(1, opensAt: soon[0]),
      );
      expect(
        _plan([all[0], null, soon], from: 3),
        PlayThis(all[0][0], opensAt: soon[0]),
      );
    });

    test('the history wins, and a season the title hasn\'t says nothing', () {
      expect(_played(_plan(all, from: 3, last: _row(all[0][1]))), all[0][1]);
      expect(_played(_plan(all, from: 9)), all[0][0]);
      expect(
        _played(_plan([_season(0, 2), all[0]], first: 0, from: 1)),
        all[0][0],
      );
    });
  });

  test('a title without an episode has nothing to play', () {
    expect(_plan(const []), const PlayNothing());
    expect(_plan([const []]), const PlayNothing());
    expect(
      _plan([const []], last: _row(_ep(1, 1), at: 0.95)),
      const PlayNothing(),
    );
  });

  test('a plan\'s text holds no address', () {
    final s1 = _season(1, 2);
    final text = '${_plan([s1], last: _row(s1[1]))}';
    expect(text, contains('S1 E2'));
    expect(text, isNot(contains('site.example')));
  });

  group('filler episodes that the person skips', () {
    final one = _season(1, 5), two = _season(2, 3);

    test('are passed, also over the end of a season', () {
      expect(
        _played(
          _plan([one, two], last: _row(one[0], at: 1), fillers: {one[1]}),
        ),
        one[2],
      );
      expect(
        _played(
          _plan(
            [one, two],
            last: _row(one[2], at: 1),
            fillers: {one[3], one[4], two[0]},
          ),
        ),
        two[1],
      );
      // The player had moved on to it before anybody knew.
      expect(
        _played(
          _plan(
            [one],
            last: _row(one[1], at: 0, movedOn: true),
            fillers: {one[1], one[2]},
          ),
        ),
        one[3],
      );
      expect(
        _played(_plan([one], marks: {one[0]: 1000}, fillers: {one[1]})),
        one[2],
      );
      expect(_played(_plan([one], fillers: {one[0]})), one[1]);
      expect(_played(_plan([one, two], from: 2, fillers: {two[0]})), two[1]);
      expect(
        _plan(
          [one, null],
          last: _row(one[2], at: 1),
          fillers: {one[3], one[4]},
        ),
        const PlayNeedsSeason(2, mayGoOn: true),
      );
    });

    test(
      'are played where they were begun or asked for, or stand on the card',
      () {
        expect(
          _played(_plan([one], last: _row(one[1]), fillers: {one[1]})),
          one[1],
        );
        expect(
          _played(
            _plan([one], asked: (season: 1, episode: 2), fillers: {one[1]}),
          ),
          one[1],
        );
        expect(
          _played(
            _plan([one], card: (season: 1, episode: 2), fillers: {one[1]}),
          ),
          one[1],
        );
      },
    );

    test('are played when nothing else is left', () {
      expect(
        _played(
          _plan([one], last: _row(one[2], at: 1), fillers: {one[3], one[4]}),
        ),
        one[3],
      );
      expect(
        _played(
          _plan(
            [one],
            last: _row(one[4], at: 0, movedOn: true),
            fillers: {one[4]},
          ),
        ),
        one[4],
      );
    });

    test("are passed by Home's row too, unless nothing else is left", () {
      HomeStep home(Set<Episode> fillers) => homeAfterMarks(
        seasons: [(number: 1, episodes: one)],
        last: _row(one[2]),
        markOf: _marks({one[2]: 2000}),
        passes: fillers.contains,
      );
      expect(home({one[3]}), HomeGoesTo(one[4]));
      expect(home({one[3], one[4]}), HomeGoesTo(one[3]));
    });
  });

  group('where Home goes on to after marks set by hand', () {
    /// The step from the [last] episode, once [marks] are what they are.
    HomeStep home(
      List<List<Episode>?> seasons,
      Episode last, {
      int first = 1,
      double at = 0.4,
      Map<String, EpisodeProgressEntry> points = const {},
      Map<Episode, int> marks = const {},
      DubStatus? kind,
    }) => homeAfterMarks(
      seasons: [
        for (final (index, episodes) in seasons.indexed)
          (number: first + index, episodes: episodes),
      ],
      last: _row(last, at: at),
      points: points,
      markOf: _marks(marks),
      kind: kind,
    );
    final one = _season(1, 3), two = _season(2, 2);

    test('nowhere while the episode it names isn\'t watched', () {
      expect(home([one], one[0]), const HomeStays());
      expect(home([one], one[0], marks: {one[1]: 2000}), const HomeStays());
      expect(home([one], one[0], marks: {one[0]: -2000}), const HomeStays());
      expect(home([one], _ep(5, 9)), const HomeStays());
    });

    test('to the next that is left, over the end of a season', () {
      expect(
        home([one, two], one[0], marks: {one[0]: 2000}),
        HomeGoesTo(one[1]),
      );
      expect(
        home([one, two], one[0], marks: {one[0]: 2000, one[1]: 2000}),
        HomeGoesTo(one[2]),
      );
      expect(
        home([one, two], one[0], marks: {for (final e in one) e: 2000}),
        HomeGoesTo(two[0]),
      );
      expect(
        home([one, const [], two], one[2], marks: {one[2]: 2000}),
        HomeGoesTo(two[0]),
      );
      expect(
        home(
          [one, two],
          one[0],
          marks: {one[0]: 2000},
          points: _points({one[1]: 0.95}),
        ),
        HomeGoesTo(one[2]),
        reason: 'one played to its end is watched too',
      );
    });

    test('to one that hasn\'t aired, where Play has nothing', () {
      final toCome = _ep(1, 2, airs: _now.add(const Duration(days: 7)));
      final season = [one[0], toCome];
      expect(home([season], one[0], marks: {one[0]: 2000}), HomeGoesTo(toCome));
      expect(
        _played(_plan([season], last: _row(one[0]), marks: {one[0]: 2000})),
        one[0],
      );
    });

    test('to a season that has to come first, but not to one before', () {
      expect(
        home([one, null, two], one[2], marks: {one[2]: 2000}),
        const HomeNeedsSeason(2),
      );
      expect(
        home([one, null], one[0], marks: {one[0]: 2000}),
        HomeGoesTo(one[1]),
      );
      expect(
        home([null, two], two[1], marks: {two[1]: 2000}),
        const HomeEnds(),
      );
    });

    test('nowhere more when nothing is left after it, whatever is left '
        'before', () {
      expect(home([one, two], two[1], marks: {two[1]: 2000}), const HomeEnds());
      expect(
        home(
          [one, two],
          one[0],
          marks: {
            for (final e in [...one, ...two]) e: 2000,
          },
        ),
        const HomeEnds(),
      );
    });

    test('along the dubs, and along one language', () {
      final subs = _season(1, 3, dub: DubStatus.subbed);
      final dubs = _season(1, 3, dub: DubStatus.dubbed);
      expect(
        home(
          [
            [...subs, ...dubs],
          ],
          dubs[0],
          marks: {dubs[0]: 2000},
        ),
        HomeGoesTo(dubs[1]),
      );
      expect(
        home(
          [
            [...subs, ...dubs],
          ],
          subs[2],
          marks: {subs[2]: 2000},
          kind: DubStatus.dubbed,
        ),
        const HomeEnds(),
        reason: 'the row says which it is',
      );
      final both = [
        for (var n = 1; n <= 2; n++)
          for (final name in ['Hindi', 'English']) _ep(1, n, name: name),
      ];
      expect(
        home([both], both[0], marks: {both[0]: 2000}),
        HomeGoesTo(both[2]),
      );
    });

    test('never to a Special, but from one to the next, and then to what is '
        'left of the series', () {
      final specials = _season(0, 2);
      expect(
        home([specials, one], one[2], first: 0, marks: {one[2]: 2000}),
        const HomeEnds(),
      );
      expect(
        home(
          [specials, one],
          specials[0],
          first: 0,
          marks: {specials[0]: 2000},
        ),
        HomeGoesTo(specials[1]),
      );
      expect(
        home(
          [specials, one],
          specials[1],
          first: 0,
          marks: {specials[1]: 2000, one[0]: 100},
        ),
        HomeGoesTo(one[1]),
      );
      expect(
        home(
          [specials, null],
          specials[1],
          first: 0,
          marks: {specials[1]: 2000},
        ),
        const HomeNeedsSeason(1),
      );
      expect(
        home(
          [specials, one],
          specials[1],
          first: 0,
          marks: {
            for (final e in [...specials, ...one]) e: 2000,
          },
        ),
        const HomeEnds(),
      );
    });

    test('the second time through, past the marks of the first', () {
      final marks = {
        for (final e in [...one, ...two]) e: 100,
      };
      final points = _points({one[0]: 0.95}, time: 500);
      expect(
        home(
          [one, two],
          one[1],
          marks: {...marks, one[1]: 2000},
          points: points,
        ),
        HomeGoesTo(one[2]),
      );
    });
  });
}
