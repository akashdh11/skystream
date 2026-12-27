// What "For you" is reckoned from (batch 2, part E), and what it leaves out as
// known. Every title is made up.
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show TmdbKind;
import 'package:sky_data/sky_data.dart' show Bookmark, HistoryEntry;
import 'package:skystream/common/for_you/for_you_seeds.dart';

import 'support/for_you_fakes.dart';

List<ForYouSeed> _seeds({
  List<HistoryEntry> finished = const [],
  List<HistoryEntry> begun = const [],
  List<Bookmark> bookmarks = const [],
}) => forYouSeedsOf(
  finished: finished,
  begun: begun,
  bookmarks: bookmarks,
  now: forYouNow,
);

List<String> _names(List<ForYouSeed> seeds) => [
  for (final seed in seeds) seed.saved.title,
];

void main() {
  test('what was finished counts most, then a bookmark, then what is past the '
      'middle', () {
    final seeds = _seeds(
      finished: [filmRow(1)],
      begun: [filmRow(2, part: 0.5), filmRow(3, part: 0.49)],
      bookmarks: [filmBookmark(4)],
    );
    expect(_names(seeds), ['Film 1', 'Film 4', 'Film 2']);
    expect([for (final it in seeds) it.fromHistory], [true, false, true]);
  });

  test('newer counts more: after half a year half as much', () {
    final seeds = _seeds(
      finished: [filmRow(1, days: 180), filmRow(2, days: 400)],
      bookmarks: [filmBookmark(3)],
    );
    expect(_names(seeds), ['Film 3', 'Film 1', 'Film 2']);
    expect(seeds[1].weight, closeTo(1.5, 1e-9));
  });

  test('a row from a clock that ran ahead counts as one of now', () {
    final seeds = _seeds(finished: [filmRow(1, days: -400)]);
    expect(seeds.single.weight, 3);
  });

  test('a title that is there twice counts once, by what counts more', () {
    final seeds = _seeds(
      finished: [filmRow(1, days: 700)],
      bookmarks: [filmBookmark(1)],
    );
    expect(seeds.single.weight, 2);
    expect(seeds.single.fromHistory, isFalse);
    // The bookmark has no ids: the row gives its own.
    expect(seeds.single.tmdbId, 1);
  });

  test('a series counts once somebody is past its first episode', () {
    HistoryEntry at(String name, int season, int episode) => siteRow(
      'https://films.test/$name',
      title: name,
      contentType: 'series',
      season: season,
      episode: episode,
      part: 0.1,
    );
    expect(
      _names(_seeds(begun: [at('a', 1, 1), at('b', 1, 2), at('c', 2, 1)])),
      unorderedEquals(['b', 'c']),
    );
  });

  test(
    'a channel, a file of another kind and a film without a length are none',
    () {
      expect(
        _seeds(
          finished: [
            siteRow('https://films.test/live', contentType: 'livestream'),
            siteRow('https://films.test/other', contentType: 'other'),
          ],
          begun: [
            HistoryEntry(
              titleUrl: 'https://films.test/x',
              title: 'x',
              posterUrl: '',
              contentType: 'movie',
              positionMs: 10,
              durationMs: 0,
              updatedAtMs: msAgo(),
            ),
          ],
          bookmarks: [
            siteBookmark('https://films.test/l', contentType: 'livestream'),
          ],
        ),
        isEmpty,
      );
    },
  );

  test('an id of IMDb comes from the row, or is the address itself', () {
    final seeds = _seeds(
      finished: [
        siteRow('https://films.test/1', title: 'a', imdbId: ' tt0000001 '),
        siteRow('tt0000002', title: 'b'),
        siteRow('https://films.test/3', title: 'c', imdbId: 'no id'),
      ],
    );
    expect(
      {for (final it in seeds) it.saved.title: it.imdbId},
      {'a': 'tt0000001', 'b': 'tt0000002', 'c': null},
    );
  });

  test('nobody can say of an anime whether it is a film', () {
    final anime = _seeds(
      bookmarks: [siteBookmark('https://films.test/1', contentType: 'anime')],
    ).single;
    expect((anime.kind, anime.isKindSure), (TmdbKind.tv, false));
  });

  test('a mark tells two titles apart, and says neither name nor address', () {
    final seeds = _seeds(finished: [filmRow(1), filmRow(2)]);
    expect(seeds.first.mark, isNot(seeds.last.mark));
    expect(seeds.first.mark, matches(RegExp(r'^[0-9a-f]{16}$')));
  });

  group('what is known already', () {
    bool knows(ForYouSeen seen, int id, String name, [TmdbKind? kind]) =>
        seen.knows(kind ?? TmdbKind.movie, id, [name]);

    test('is known by the id, and by the name of its kind', () {
      final seen = ForYouSeen()
        ..addRow(filmRow(1, title: 'The First'))
        ..addRow(siteRow('https://films.test/1', title: 'The Second (2019)'))
        ..addBookmark(siteBookmark('https://films.test/2', title: 'Third'));
      expect(knows(seen, 1, 'Anything'), isTrue);
      expect(knows(seen, 50, 'The Second'), isTrue);
      expect(knows(seen, 51, 'THIRD'), isTrue);
      expect(knows(seen, 52, 'The Fourth'), isFalse);
      // A series of a film's name is another title.
      expect(knows(seen, 1, 'Third', TmdbKind.tv), isFalse);
    });

    test('an anime is known as a film and as a series', () {
      final seen = ForYouSeen()
        ..addRow(
          siteRow('https://films.test/1', title: 'Tale', contentType: 'anime'),
        );
      expect(knows(seen, 1, 'Tale'), isTrue);
      expect(knows(seen, 1, 'Tale', TmdbKind.tv), isTrue);
    });

    test('and so is what "Not interested" was pressed for', () {
      final seen = ForYouSeen()..addKeys(['movie/7']);
      expect(knows(seen, 7, 'Anything'), isTrue);
      expect(knows(seen, 7, 'Anything', TmdbKind.tv), isFalse);
    });

    test('a title in letters that no word is made of knows nothing', () {
      final seen = ForYouSeen()
        ..addRow(siteRow('https://films.test/1', title: '...'));
      expect(knows(seen, 1, '???'), isFalse);
    });
  });
}
