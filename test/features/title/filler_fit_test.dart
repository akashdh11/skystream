// Batch 2, part D: which of a title's episodes a list from the web means, and that a
// list which isn't surely the title's marks nothing.
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show Episode;
import 'package:sky_data/sky_data.dart' show EpisodeKind, FillerList;
import 'package:skystream/features/title/domain/filler_fit.dart';

const _filler = EpisodeKind.filler, _recap = EpisodeKind.recap;

/// The first day of the show, and what time it is now: years later.
final _began = DateTime(2007, 2, 15);
final _now = DateTime(2026, 12, 28, 12);

/// The day of the show's episode [n], counted through: one a week.
DateTime _day(int n, {DateTime? from}) {
  final start = from ?? _began;
  return DateTime(start.year, start.month, start.day + 7 * (n - 1));
}

FillerList _list(
  int count, {
  Map<int, EpisodeKind> kinds = const {},
  bool hasDays = true,
  DateTime? from,
}) => FillerList(
  count: count,
  kinds: kinds,
  airDays: {
    if (hasDays)
      for (var n = 1; n <= count; n++) n: FillerList.dayOf(_day(n, from: from)),
  },
);

/// [count] episodes of [season], numbered from [first] on. With [through] they have
/// days: those of the show's episodes from that one on, [late] by some.
List<Episode> _season(
  int season,
  int count, {
  int first = 1,
  int? through,
  int late = 0,
  DateTime? from,
}) => [
  for (var i = 0; i < count; i++)
    Episode(
      name: 'Name',
      url: 'https://site.test/$season/$i',
      season: season,
      episode: first + i,
      airedAt: through == null
          ? null
          : _day(through + i, from: from).add(Duration(days: late)),
    ),
];

Map<int, SeasonFillers> _in(
  FillerList list,
  Map<int, List<Episode>> here, {
  Map<int, int> counts = const {},
  DateTime? now,
}) => fillersIn(list, here: here, counts: counts, now: now ?? _now);

void main() {
  group('by their days', () {
    test('a season that the ones before it lead to', () {
      final list = _list(40, kinds: {12: _filler, 27: _filler, 28: _recap});
      expect(
        _in(
          list,
          {3: _season(3, 10, through: 26, late: 1)},
          counts: const {0: 4, 1: 12, 2: 13, 3: 15},
        ),
        {
          3: {(3, 2): _filler, (3, 3): _recap},
        },
      );
    });

    test('one that is numbered straight through', () {
      final list = _list(40, kinds: {27: _filler});
      expect(
        _in(list, {
          1: _season(1, 25, through: 1),
          2: _season(2, 15, first: 26, through: 26),
        }),
        {
          1: const <Object, Object>{},
          2: {(2, 27): _filler},
        },
      );
    });

    test("one whose list is the season's own", () {
      final its = DateTime(2012, 4, 5);
      expect(
        _in(
          _list(12, kinds: {7: _recap}, from: its),
          {2: _season(2, 12, through: 1, from: its)},
          counts: const {1: 12, 2: 12},
        ),
        {
          2: {(2, 7): _recap},
        },
      );
    });

    test('where the two count the seasons before otherwise', () {
      // TMDB has a special more among the first ones than the list.
      expect(
        _in(
          _list(40, kinds: {27: _filler}),
          {2: _season(2, 15, through: 26)},
          counts: const {1: 26, 2: 15},
        ),
        {
          2: {(2, 2): _filler},
        },
      );
    });

    test('never where they are of other days, whatever the numbers', () {
      final list = _list(12, kinds: {7: _filler});
      expect(
        _in(list, {1: _season(1, 12, through: 1, from: DateTime(1999, 10))}),
        isEmpty,
        reason: 'a show of the same name and length',
      );
      // Of two seasons as long as each other the list is the first one's.
      expect(
        _in(list, {
          1: _season(1, 12, through: 1),
          2: _season(2, 12, through: 1, from: DateTime(2009)),
        }).keys,
        [1],
      );
    });

    test('an episode that aired on another day has no mark', () {
      // One was left out in the middle: all after it are a week off.
      final own = [
        ..._season(1, 17, through: 1),
        ..._season(1, 3, first: 18, through: 19),
      ];
      expect(
        _in(_list(21, kinds: {4: _filler, 18: _filler, 19: _filler}), {1: own}),
        {
          1: {(1, 4): _filler},
        },
      );
    });
  });

  group('by their number, where nobody gave a day', () {
    final list = _list(
      25,
      kinds: {4: _filler, 13: _recap, 14: _filler},
      hasDays: false,
    );

    test('all seasons together are as many as the list', () {
      final marks = {
        1: {(1, 4): _filler, (1, 13): _recap},
        2: {(2, 1): _filler},
      };
      expect(_in(list, {1: _season(1, 13), 2: _season(2, 12)}), marks);
      expect(
        _in(list, {
          0: _season(0, 3),
          1: _season(1, 13),
          2: _season(2, 12, first: 14),
        }),
        {
          1: marks[1],
          2: {(2, 14): _filler},
        },
      );
      expect(_in(list, {1: _season(1, 25)})[1], hasLength(3));
    });

    test('a Sub and a Dub of one number are both', () {
      expect(
        _in(list, {
          1: [..._season(1, 25), ..._season(1, 25)],
        })[1],
        hasLength(3),
      );
    });

    test('nothing where they are more or fewer', () {
      for (final count in [12, 24, 26]) {
        expect(_in(_ended(list), {1: _season(1, count)}), isEmpty);
      }
      // A season of the show under the whole show's name.
      expect(_in(list, {2: _season(2, 13)}), isEmpty);
      expect(
        _in(list, {1: _season(1, 13)}, counts: const {1: 13, 2: 12}),
        isEmpty,
        reason: 'the second season is not here',
      );
    });

    test('a site may lack the newest ones of a show that runs', () {
      final from = DateTime(2026, 7, 5);
      final running = _list(25, kinds: {4: _filler}, from: from);
      expect(running.runsAt(_now), isTrue);
      expect(_in(running, {1: _season(1, 22)})[1], hasLength(1));
      expect(_in(running, {1: _season(1, 21)}), isEmpty);
      expect(_in(running, {1: _season(1, 26)}), isEmpty);
      expect(
        _in(_ended(list), {1: _season(1, 24)}),
        isEmpty,
        reason: 'it ended long ago',
      );
    });
  });

  test(
    'the Specials, and episodes without a number or with a gap, have none',
    () {
      final list = _list(12, kinds: {1: _filler, 2: _filler});
      expect(_in(list, {0: _season(0, 12, through: 1)}), isEmpty);
      expect(
        _in(list, {
          1: [
            ..._season(1, 11, through: 1),
            Episode(
              name: 'One',
              url: 'https://site.test/x',
              season: 1,
              episode: 0,
            ),
          ],
        }),
        isEmpty,
      );
      expect(
        _in(list, {
          1: [..._season(1, 4), ..._season(1, 8, first: 6)],
        }),
        isEmpty,
      );
    },
  );

  test("a show's name as it stands in an address", () {
    for (final (title, name) in [
      ('Made Up: The Tale', 'made-up-the-tale'),
      ("Nobody's Fool (2011) [Dub]", 'nobodys-fool'),
      ('Nobody’s Fool Season 2', 'nobodys-fool'),
      ('Pokérun', 'pokerun'),
      ('作り物', null),
      ('', null),
    ]) {
      expect(showNameInAddress(title), name, reason: title);
    }
  });
}

/// [list], whose last episode aired long ago.
FillerList _ended(FillerList list) => FillerList(
  count: list.count,
  kinds: list.kinds,
  airDays: {list.count: FillerList.dayOf(DateTime(2012))},
);
