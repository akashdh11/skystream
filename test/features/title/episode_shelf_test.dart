// Which episodes a title page shows (plan 4C, Task 4C-1).
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show DubStatus, Episode;
import 'package:sky_test/thread_time.dart';
import 'package:skystream/features/title/domain/episode_shelf.dart';

List<Episode> _season(
  int count, {
  int first = 1,
  DubStatus dub = DubStatus.none,
  bool place = false,
}) => [
  for (var number = first; number < first + count; number++)
    Episode(
      name: 'Episode $number',
      url: '$number/${dub.name}',
      season: 1,
      episode: number,
      numberIsPlace: place,
      dubStatus: dub,
    ),
];

List<int> _numbers(EpisodeShelf shelf) => [
  for (final episode in shelf.episodes) episode.episode,
];

/// The names of [shelf]'s ranges: "1–20", "21".
List<String> _names(EpisodeShelf shelf) => [
  for (final EpisodeRange(:from, :to) in shelf.ranges)
    from == to ? '$from' : '$from–$to',
];

List<int> _from(int first, int last) => [for (var n = first; n <= last; n++) n];

void main() {
  group('ranges', () {
    test('up to 20 episodes are shown at once, with nothing to pick', () {
      final empty = EpisodeShelf.of(const []);
      expect((empty.count, empty.hasRanges, empty.next), (0, false, null));
      expect(empty.episodes, isEmpty);
      expect(empty.ranges, isEmpty);

      final all = EpisodeShelf.of(_season(20));
      expect(_numbers(all), _from(1, 20));
      expect((all.count, all.hasRanges, all.next), (20, false, null));
    });

    test('from 21 on there are ranges, and the last is as long as it is', () {
      final shelf = EpisodeShelf.of(_season(21), range: 1);
      expect(_names(shelf), ['1–20', '21']);
      expect((shelf.count, shelf.hasRanges), (21, true));
      expect(_numbers(shelf), [21]);
    });

    test('a long anime has sixty', () {
      final season = _season(1200);
      final shelf = EpisodeShelf.of(season, range: 17);
      expect(shelf.ranges, hasLength(60));
      expect(_names(shelf).last, '1181–1200');
      expect(_numbers(shelf), _from(341, 360));
      expect(shelf.count, 1200);
    });

    test('are called by the episodes\' own numbers', () {
      expect(_names(EpisodeShelf.of(_season(35, first: 62))), [
        '62–81',
        '82–96',
      ]);
      // Two of each: the names still say what is in it.
      final twice = [
        for (final episode in _season(12)) ...[episode, episode],
      ];
      expect(_names(EpisodeShelf.of(twice)), ['1–10', '11–12']);
    });

    test('and by their places when one has no number of its own', () {
      final extra = Episode(name: 'Extra', url: 'x', season: 1);
      expect(_names(EpisodeShelf.of([extra, ..._season(24, first: 62)])), [
        '1–20',
        '21–25',
      ]);
      expect(_names(EpisodeShelf.of(_season(24, first: 62, place: true))), [
        '1–20',
        '21–24',
      ]);
    });

    test('one that is no longer there opens the last', () {
      expect(_numbers(EpisodeShelf.of(_season(25), range: 7)), _from(21, 25));
      expect(EpisodeShelf.of(const [], range: 7).episodes, isEmpty);
    });
  });

  group('the order', () {
    test('turns the open range and nothing else', () {
      final season = _season(45);
      final shelf = EpisodeShelf.of(season, range: 1, ascending: false);
      expect(_numbers(shelf), _from(21, 40).reversed);
      expect(_names(shelf), ['1–20', '21–40', '41–45']);
      expect(season.first.episode, 1);
    });

    test('what goes on from the last one shown is after it, or before it when '
        'the order is turned, and nothing at the end', () {
      final season = _season(45);
      int? next(int range, {required bool ascending}) => EpisodeShelf.of(
        season,
        range: range,
        ascending: ascending,
      ).next?.index;
      expect(
        [for (var i = 0; i < 3; i++) next(i, ascending: true)],
        [1, 2, null],
      );
      expect(
        [for (var i = 0; i < 3; i++) next(i, ascending: false)],
        [null, 0, 1],
      );
    });
  });

  group('Sub and Dub', () {
    final subs = _season(24, dub: DubStatus.subbed);
    final dubs = _season(12, dub: DubStatus.dubbed);

    test('a season with both shows one, and opens on Sub', () {
      final both = [...subs, ...dubs];
      final first = EpisodeShelf.of(both);
      expect((first.kind, first.count), (DubStatus.subbed, 24));
      expect(_names(first), ['1–20', '21–24']);
      final other = EpisodeShelf.of(both, kind: DubStatus.dubbed, range: 1);
      expect((other.kind, other.count), (DubStatus.dubbed, 12));
      expect(other.episodes, dubs);
    });

    test('a season with one has nothing to switch', () {
      final shelf = EpisodeShelf.of(dubs, kind: DubStatus.subbed);
      expect((shelf.kind, shelf.count), (null, 12));
    });
  });

  test(
    'a page is told of a change only when something it shows has changed',
    () {
      final season = _season(45);
      expect(EpisodeShelf.of(season), EpisodeShelf.of(season));
      expect(
        EpisodeShelf.of(season).hashCode,
        EpisodeShelf.of(season).hashCode,
      );
      for (final other in [
        EpisodeShelf.of(season, range: 1),
        EpisodeShelf.of(season, ascending: false),
        EpisodeShelf.of([...season, ..._season(1, first: 46)]),
        // Loaded again: equal by address and number, perhaps with other names.
        EpisodeShelf.of(_season(45)),
      ]) {
        expect(other, isNot(EpisodeShelf.of(season)));
      }
    },
  );

  test('what is no season\'s is all there, as it was sent', () {
    final copies = _season(24, dub: DubStatus.subbed);
    final shelf = EpisodeShelf.all([...copies, ..._season(1)]);
    expect(shelf.episodes, hasLength(25));
    expect((shelf.kind, shelf.hasRanges, shelf.next), (null, false, null));
    expect(EpisodeShelf.all(const []), EpisodeShelf.none);
    expect(EpisodeShelf.of(const []), EpisodeShelf.none);
  });

  group('where an episode is shown', () {
    final subs = _season(45, dub: DubStatus.subbed);
    final dubs = _season(45, dub: DubStatus.dubbed);
    final plain = _season(30);
    final extra = _season(3);
    final seasons = [
      (number: 1, episodes: plain),
      (number: 2, episodes: [...subs, ...dubs]),
      (number: 3, episodes: null),
      (number: 0, episodes: extra),
    ];

    test('its season, its range, and its own kind', () {
      expect(shelfPlaceOf(plain[29], seasons), (
        season: 1,
        kind: null,
        range: 1,
      ));
      expect(shelfPlaceOf(dubs[40], seasons), (
        season: 2,
        kind: DubStatus.dubbed,
        range: 2,
      ));
      expect(shelfPlaceOf(extra[0], seasons)?.season, 0);
    });

    test('the kind that is shown, when it doesn\'t say its own', () {
      expect(
        shelfPlaceOf(plain[0], seasons, kind: DubStatus.dubbed)?.kind,
        (DubStatus.dubbed),
      );
      expect(
        shelfPlaceOf(subs[0], seasons, kind: DubStatus.dubbed)?.kind,
        (DubStatus.subbed),
      );
    });

    test('nowhere, when the title no longer has it', () {
      expect(shelfPlaceOf(_season(1).single, seasons), isNull);
    });
  });

  group('a thousand episodes', () {
    final random = math.Random(4);
    const kinds = DubStatus.values;
    List<Episode> mixed(int count, {int season = 1}) => [
      for (var n = 1; n <= count; n++)
        Episode(
          name: '',
          url: '$season/$n',
          season: season,
          episode: n,
          dubStatus: kinds[random.nextInt(kinds.length)],
        ),
    ];

    test('each is in one range of its season and its kind, in one season or in '
        'sixty', () {
      for (final seasons in [
        [mixed(1200)],
        [
          for (var season = 1; season <= 60; season++)
            mixed(20, season: season),
        ],
      ]) {
        for (final season in seasons) {
          for (final kind in [DubStatus.subbed, DubStatus.dubbed]) {
            final first = EpisodeShelf.of(season, kind: kind);
            final seen = [
              for (final range in first.ranges)
                ...EpisodeShelf.of(
                  season,
                  kind: kind,
                  range: range.index,
                ).episodes,
            ];
            final wanted = [
              for (final episode in season)
                if (first.kind == null ||
                    episode.dubStatus == kind ||
                    episode.dubStatus == DubStatus.none)
                  episode,
            ];
            expect(seen, hasLength(first.count));
            expect(seen, wanted);
          }
        }
      }
    });

    test('and a change of range takes no more than a frame has for it', () {
      final season = mixed(1200);
      EpisodeShelf.of(season);
      final spent = threadTime(() {
        for (var range = 0; range < 10; range++) {
          EpisodeShelf.of(season, range: range, kind: DubStatus.dubbed);
        }
      });
      // A weak TV takes ten to twenty times as long as this Mac, and has 16 ms
      // for all of a frame.
      expect(spent ~/ 10, lessThan(const Duration(milliseconds: 1)));
    });
  });
}
