// Plan 4D (4D-R13; Task 4D-8): the ids of a title whose source sent none, found
// by its name at TMDB.
//
// v2's cases of `metadata_resolution_test.dart` are here by their names, where
// it chose among TMDB's answers. One of them is decided the other way: a title
// that only shares most of its words with another was near enough in v2.
import 'dart:async';

import 'package:dio/dio.dart' show Dio, DioExceptionType;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart'
    show
        Episode,
        MultimediaContentType,
        MultimediaItem,
        TmdbKind,
        kTmdbItemSource;
import 'package:sky_data/sky_data.dart'
    show TmdbClient, TmdbFailure, TmdbListItem, TmdbNoKey;
import 'package:sky_extensions/sky_extensions.dart' show CallScope;
import 'package:sky_test/sky_test.dart' show ScriptedAdapter, ScriptedAnswer;
import 'package:skystream/common/metadata/title_ids.dart';
import 'package:skystream/features/accounts/domain/sync_ids.dart' show hasOwnId;

TmdbListItem _item(
  String title, {
  int? year,
  int id = 1,
  TmdbKind kind = TmdbKind.movie,
  String? originalTitle,
}) => TmdbListItem(
  kind: kind,
  id: id,
  title: title,
  originalTitle: originalTitle,
  releaseDate: year == null ? null : DateTime.utc(year, 6),
);

MultimediaItem _site(
  String title, {
  int? year,
  MultimediaContentType type = MultimediaContentType.movie,
  List<int> seasons = const [],
  int? tmdbId,
  String? imdbId,
  Map<String, String>? syncData,
  String? addonType,
  bool isNumbered = true,
  int? minutes,
}) => MultimediaItem(
  duration: minutes,
  addonType: addonType,
  title: title,
  url: 'https://example.invalid/a',
  posterUrl: '',
  year: year,
  contentType: type,
  tmdbId: tmdbId,
  imdbId: imdbId,
  syncData: syncData,
  episodes: [
    for (final (index, season) in seasons.indexed)
      Episode(
        name: 'Part ${index + 1}',
        url: 'https://example.invalid/a/$index',
        season: season,
        episode: isNumbered ? index + 1 : 0,
      ),
  ],
);

/// TMDB behind a scripted wire, and a lookup for an anime.
final class _Finder {
  _Finder({this.key = 'made-up-key', this.anime});

  final String key;
  int? anime;
  final adapter = ScriptedAdapter();
  final animeAsked = <String>[];
  final filmsAsked = <String>[];
  bool asksAnime = true;

  late final finder = TitleIdFinder(
    tmdb: () => TmdbClient(
      dio: () => Dio()..httpClientAdapter = adapter,
      apiKey: () => key,
      log: (_, _) {},
    ),
    anime: () => asksAnime
        ? (imdbId, {required isFilm}) async {
            (isFilm ? filmsAsked : animeAsked).add(imdbId);
            return anime;
          }
        : null,
  );

  List<String> get asked => [
    for (final call in adapter.calls)
      call.uri.path.endsWith('/search/multi')
          ? 'search ${call.uri.queryParameters['query']}'
          : call.uri.path.split('/3/').last,
  ];

  /// TMDB answers a search with [results], each a kind, an id, a title and a
  /// year.
  void lists(
    List<(TmdbKind, int, String, int?)> results, {
    int pages = 1,
    String? language,
  }) => adapter.enqueue(
    ScriptedAnswer.json({
      'page': 1,
      'total_pages': pages,
      'total_results': results.length,
      'results': [
        for (final (kind, id, title, year) in results)
          {
            'media_type': kind.name,
            'id': id,
            'original_language': ?language,
            if (kind == TmdbKind.movie) 'title': title else 'name': title,
            if (year != null)
              if (kind == TmdbKind.movie)
                'release_date': '$year-06-01'
              else
                'first_air_date': '$year-06-01',
          },
      ],
    }),
  );

  /// And the details of the one it found.
  void details(int id, String title, {String? imdbId, bool isFilm = true}) =>
      adapter.enqueue(
        ScriptedAnswer.json({
          'id': id,
          if (isFilm) 'title': title else 'name': title,
          'external_ids': {'imdb_id': imdbId},
        }),
      );

  Future<List<TitleIds>> find(
    MultimediaItem item, {
    bool isAnime = false,
    KnownTitle? known,
    CallScope? scope,
  }) => finder
      .find(item, isAnime: isAnime, known: known, scope: scope ?? CallScope())
      .toList();
}

void main() {
  group('the same title', () {
    int? idIn(
      String name,
      List<TmdbListItem> found, {
      int? year,
      TmdbKind kind = TmdbKind.movie,
      bool isAll = true,
    }) => sameTitleIn(
      found,
      name: name,
      year: year,
      kind: kind,
      isAll: isAll,
    )?.id;

    test('is known by its year alone where not all that was found is here', () {
      final homes = [_item('Home', year: 2015), _item('Homeland', year: 2011)];
      for (final (year, isFound) in [
        (2015, true),
        (2016, false),
        (2009, false),
        (null, false),
      ]) {
        expect(
          idIn('Home', homes, year: year, isAll: false),
          isFound ? homes.first.id : isNull,
          reason: '$year',
        );
      }
      expect(idIn('Home', homes), homes.first.id);
      final series = [_item('Home', year: 2015, kind: TmdbKind.tv)];
      for (final isAll in [true, false]) {
        expect(
          idIn('Home', series, year: 2018, kind: TmdbKind.tv, isAll: isAll),
          isAll ? series.first.id : isNull,
        );
      }
    });

    test('rejects an unrelated first result rather than taking it', () {
      expect(
        idIn('The Ghillie Dhu (2024) Hindi Dubbed 720p WEB-DL', [
          _item('Unsuspicious', year: 2022),
          _item('Adam to Atom', year: 1952, id: 2),
        ], year: 2024),
        isNull,
      );
    });

    test('finds the right film through the release tagging', () {
      expect(
        idIn('The Ghillie Dhu (2024) Hindi Dubbed 720p WEB-DL', [
          _item('Unsuspicious', year: 2022),
          _item('The Ghillie Dhu', year: 2024, id: 3),
        ], year: 2024),
        3,
      );
    });

    test('is not fooled by the order results arrive in', () {
      expect(
        idIn('Dune Part Two 2024 1080p', [
          _item('Dune', year: 2021),
          _item('Dune: Part Two', year: 2024, id: 2),
        ], year: 2024),
        2,
      );
    });

    test('penalises a candidate whose year is far off', () {
      expect(idIn('Dune', [_item('Dune', year: 1984)], year: 2021), isNull);
    });

    test('tolerates a year that is off by one', () {
      expect(idIn('A Film', [_item('A Film', year: 2023)], year: 2024), 1);
    });

    test('still matches a title whose year lags by a couple of years', () {
      expect(
        idIn('The Ghillie Dhu', [
          _item('The Ghillie Dhu', year: 2024),
        ], year: 2026),
        1,
      );
    });

    test('matches on title alone when neither side has a year', () {
      expect(idIn('The Ghillie Dhu', [_item('The Ghillie Dhu')]), 1);
    });

    for (final title in ['Cam', 'Dual', 'Proper', '1917', '2012']) {
      test('still matches "$title", which cleans down to nothing', () {
        expect(idIn(title, [_item(title, year: 2020)], year: 2020), 1);
      });
    }

    test('stays at none when only junk words are shared', () {
      expect(
        idIn('Some Film 720p WEB-DL x264', [
          _item('Other Thing 720p WEB-DL x264', year: 2024),
        ], year: 2024),
        isNull,
      );
    });

    test('is not one that shares most of its words (v2 took it)', () {
      expect(idIn('Scary Movie 3', [_item('Scary Movie 4')]), isNull);
      expect(
        idIn('The Lord of the Rings: The Two Towers', [
          _item('The Lord of the Rings: The Return of the King'),
        ]),
        isNull,
      );
    });

    test('of a remake is the one of its year, and with no year neither', () {
      final both = [
        _item('Dune', year: 1984, id: 84),
        _item('Dune', year: 2021, id: 21),
      ];
      expect(idIn('Dune', both, year: 2021), 21);
      expect(idIn('Dune (1984) 1080p', both), 84);
      expect(idIn('Dune', both), isNull);
      expect(idIn('Dune', both, year: 2001), isNull);
    });

    test('of two in one year is neither', () {
      final both = [
        _item('Aftersun', year: 2022),
        _item('Aftersun', year: 2022, id: 2),
      ];
      expect(idIn('Aftersun', both, year: 2022), isNull);
      expect(
        idIn('Aftersun', [
          _item('Aftersun', year: 2021),
          _item('Aftersun', year: 2022, id: 2),
        ], year: 2022),
        2,
        reason: 'the same year is nearer than one apart',
      );
    });

    test('is a film for a film, and a series for a series', () {
      final both = [
        _item('Fargo', year: 1996, id: 96),
        _item('Fargo', year: 2014, id: 14, kind: TmdbKind.tv),
      ];
      expect(idIn('Fargo', both), 96);
      expect(idIn('Fargo', both, kind: TmdbKind.tv), 14);
      expect(idIn('Fargo', both, year: 2014), isNull);
    });

    test('of a series may have the year of a later season, not of an earlier '
        'one', () {
      final show = [_item('Severance', year: 2022, kind: TmdbKind.tv)];
      expect(idIn('Severance', show, year: 2025, kind: TmdbKind.tv), 1);
      expect(idIn('Severance', show, year: 2015, kind: TmdbKind.tv), isNull);
      final two = [
        _item('Fruits Basket', year: 2001, id: 1, kind: TmdbKind.tv),
        _item('Fruits Basket', year: 2019, id: 19, kind: TmdbKind.tv),
      ];
      expect(idIn('Fruits Basket', two, year: 2021, kind: TmdbKind.tv), isNull);
      expect(idIn('Fruits Basket', two, year: 2019, kind: TmdbKind.tv), 19);
    });

    test('is known by its name where it was made too', () {
      final film = [_item('Spirited Away', originalTitle: 'दंगल', year: 2016)];
      expect(idIn('दंगल (2016)', film), 1);
      expect(idIn('दंगल 2', film), isNull);
    });
  });

  group("what TMDB's page knew", () {
    KnownTitle known({
      String title = 'Harbour of Ice',
      int? year = 2024,
      TmdbKind kind = TmdbKind.movie,
      String? originalTitle,
      String? language,
      int? minutes,
    }) => (
      title: TmdbListItem(
        kind: kind,
        id: 7,
        title: title,
        originalTitle: originalTitle,
        originalLanguage: language,
        releaseDate: year == null ? null : DateTime.utc(year),
      ),
      imdbId: 'tt0000007',
      minutes: minutes,
    );
    const ids = TitleIds(tmdbId: 7, imdbId: 'tt0000007');
    const series = MultimediaContentType.series;
    final show = known(kind: TmdbKind.tv);
    MultimediaItem episodes(String title) =>
        _site(title, year: 2024, type: series, seasons: [1]);

    test('is of the title of that name, kind and very year', () {
      expect(idsOfKnown(_site('Harbour of Ice', year: 2024), known()), ids);
      expect(
        idsOfKnown(_site('Harbour of Ice (2024) Hindi 1080p'), known()),
        ids,
        reason: 'the year stands in the name',
      );
      for (final (minutes, atTmdb) in [(118, 121), (0, 121), (118, null)]) {
        expect(
          idsOfKnown(
            _site('Harbour of Ice [1080p]', year: 2024, minutes: minutes),
            known(minutes: atTmdb),
          ),
          ids,
          reason: '$minutes and $atTmdb minutes',
        );
      }
      expect(
        idsOfKnown(
          _site('Isens havn', year: 2024),
          known(originalTitle: 'Isens havn'),
        ),
        ids,
      );
      expect(
        idsOfKnown(
          _site('Harbour of Ice', year: 2024, type: series, seasons: [1, 1, 2]),
          known(kind: TmdbKind.tv),
        ),
        ids,
      );
    });

    final others = <String, (MultimediaItem, KnownTitle?)>{
      'a page that knew nothing': (_site('Harbour of Ice', year: 2024), null),
      'a remake': (_site('Harbour of Ice', year: 1984), known()),
      'the next year': (_site('Harbour of Ice', year: 2025), known()),
      'the year before': (_site('Harbour of Ice', year: 2023), known()),
      'no year at the extension': (_site('Harbour of Ice'), known()),
      'no year at TMDB': (
        _site('Harbour of Ice', year: 2024),
        known(year: null),
      ),
      'no year at all': (_site('Harbour of Ice'), known(year: null)),
      'another name': (_site('Harbour of Ice 2', year: 2024), known()),
      'a name that ends in a language': (
        _site('Harbour of Ice English', year: 2024),
        known(),
      ),
      'a name that ends in a word of a release': (
        _site('Harbour of Ice Line', year: 2024),
        known(),
      ),
      'a name written twice': (
        _site('Harbour of Ice Harbour of Ice', year: 2024),
        known(),
      ),
      'a name with a word before it': (
        _site('Watch Harbour of Ice', year: 2024),
        known(),
      ),
      'a second part behind the facts of its file': (
        _site('Harbour of Ice 1080p Part 2', year: 2024),
        known(),
      ),
      'a year in the name that is another one': (
        _site('Harbour of Ice (1984) Hindi', year: 2024),
        known(),
      ),
      'a film of the name and year that is much shorter': (
        _site('Harbour of Ice', year: 2024, minutes: 95),
        known(minutes: 160),
      ),
      'an episode with a page of its own': (
        episodes('Harbour of Ice Episode 5'),
        show,
      ),
      'an episode by its number': (episodes('Harbour of Ice S01E05'), show),
      'seasons as one': (episodes('Harbour of Ice Season 1-4'), show),
      'a season at TMDB': (
        episodes('Harbour of Ice'),
        known(title: 'Harbour of Ice Season 2', kind: TmdbKind.tv),
      ),
      "a series of a film's name": (
        _site('Harbour of Ice', year: 2024, type: series, seasons: [1]),
        known(),
      ),
      "a film of a series' name": (
        _site('Harbour of Ice', year: 2024),
        known(kind: TmdbKind.tv),
      ),
      'a season counted from 1': (
        _site(
          'Harbour of Ice Season 3',
          year: 2024,
          type: series,
          seasons: [1, 1],
        ),
        known(kind: TmdbKind.tv),
      ),
      'an anime': (
        _site(
          'Harbour of Ice',
          year: 2024,
          type: MultimediaContentType.anime,
          seasons: [1],
        ),
        known(kind: TmdbKind.tv),
      ),
      'a channel': (
        _site(
          'Harbour of Ice',
          year: 2024,
          type: MultimediaContentType.livestream,
        ),
        known(),
      ),
      'an id of its own': (
        _site('Harbour of Ice', year: 2024, imdbId: 'tt0000008'),
        known(),
      ),
    };
    for (final MapEntry(key: what, value: (item, it)) in others.entries) {
      test('is not for $what', () => expect(idsOfKnown(item, it), isNull));
    }

    test('spares the search, and an anime film is still looked up at '
        'AniList', () async {
      final it = _Finder(anime: 77);
      final film = _site('Harbour of Ice', year: 2024);
      expect(await it.find(film, known: known()), [ids]);
      expect(await it.find(film, known: known(language: 'ja')), [
        ids,
        const TitleIds(tmdbId: 7, imdbId: 'tt0000007', aniListId: 77),
      ]);
      expect(it.asked, isEmpty);
      expect(it.filmsAsked, ['tt0000007']);
    });
  });

  group('the finder', () {
    test('asks by the bare name, then for the IMDb id of the one it is, once '
        'for the app', () async {
      final it = _Finder()
        ..lists([
          (TmdbKind.tv, 9, 'Harbour of Ice', 2024),
          (TmdbKind.movie, 7, 'Harbour of Ice', 2024),
        ])
        ..details(7, 'Harbour of Ice', imdbId: 'tt0000007');
      final film = _site('Harbour of Ice (2024) Hindi 1080p', year: 2024);
      const ids = TitleIds(tmdbId: 7, imdbId: 'tt0000007');
      expect(await it.find(film), [ids]);
      expect(it.asked, ['search Harbour of Ice', 'movie/7']);
      expect(await it.find(film), [ids]);
      expect(it.adapter.calls, hasLength(2));
      final withEmpty = film.copyWith(imdbId: ' ');
      expect(await it.find(withEmpty), [ids], reason: 'it says nothing');
      expect(ids.on(withEmpty).imdbId, 'tt0000007');
    });

    test(
      'that is certain of nothing says so, and is not asked again',
      () async {
        final it = _Finder()
          ..lists([
            (TmdbKind.movie, 1, 'Dune', 1984),
            (TmdbKind.movie, 2, 'Dune', 2021),
          ]);
        expect(await it.find(_site('Dune')), isEmpty);
        expect(await it.find(_site('Dune')), isEmpty);
        expect(it.asked, ['search Dune']);
      },
    );

    test('knows that TMDB has more of the name than it sent', () async {
      for (final (pages, year, found) in [
        (1, null, true),
        (3, null, false),
        (3, 2024, true),
      ]) {
        final it = _Finder()
          ..lists([(TmdbKind.movie, 7, 'Home', 2024)], pages: pages);
        if (found) it.details(7, 'Home');
        expect(await it.find(_site('Home', year: year)), [
          if (found) const TitleIds(tmdbId: 7),
        ]);
      }
    });

    test('that failed is asked again the next time', () async {
      final it = _Finder();
      it.adapter.enqueue(
        ScriptedAnswer.error(DioExceptionType.connectionError),
      );
      await expectLater(
        it.find(_site('Harbour of Ice')),
        throwsA(isA<TmdbFailure>()),
      );
      it
        ..lists([(TmdbKind.movie, 7, 'Harbour of Ice', 2024)])
        ..details(7, 'Harbour of Ice');
      expect(await it.find(_site('Harbour of Ice')), [
        const TitleIds(tmdbId: 7),
      ]);
    });

    test('without a key asks nobody', () async {
      final it = _Finder(key: '');
      await expectLater(
        it.find(_site('Harbour of Ice')),
        throwsA(isA<TmdbNoKey>()),
      );
      expect(it.adapter.calls, isEmpty);
    });

    for (final (what, item) in [
      ('a title with a TMDB id', _site('Harbour of Ice', tmdbId: 4)),
      ('a title with an IMDb id', _site('Harbour of Ice', imdbId: 'tt0000004')),
      (
        'a live channel',
        _site('Channel One', type: MultimediaContentType.livestream),
      ),
      (
        "a Stremio channel's list of videos",
        _site(
          'Channel One',
          type: MultimediaContentType.series,
          addonType: 'channel',
          seasons: [0, 0],
          isNumbered: false,
        ),
      ),
      ('an event', _site('Harbour of Ice', addonType: 'events')),
      (
        'a live channel that lists two copies of itself',
        _site(
          'Channel One',
          type: MultimediaContentType.series,
          addonType: 'tv',
          seasons: [0, 0],
          isNumbered: false,
        ),
      ),
      (
        'a title of no type',
        _site('Harbour of Ice', type: MultimediaContentType.other),
      ),
      ('a name that is all release words', _site('720p WEB-DL x264')),
      ('a title without a name', _site(' ')),
      (
        'a series without episodes',
        _site('Severance', type: MultimediaContentType.series),
      ),
      (
        'a season with a page of its own, whose episodes say another',
        _site(
          'Attack on Titan Season 3',
          type: MultimediaContentType.anime,
          seasons: [1, 1],
        ),
      ),
      (
        'a last season',
        _site(
          'Attack on Titan Final Season Part 2',
          type: MultimediaContentType.anime,
          seasons: [1],
        ),
      ),
    ]) {
      test('leaves $what alone', () async {
        final it = _Finder();
        expect(await it.find(item), isEmpty);
        expect(it.adapter.calls, isEmpty);
      });
    }

    test('takes a show that its add-on published as tv', () async {
      final it = _Finder()
        ..lists([(TmdbKind.tv, 5, 'Severance', 2022)])
        ..details(5, 'Severance', isFilm: false);
      final item = _site(
        'Severance',
        type: MultimediaContentType.series,
        addonType: 'tv',
        seasons: [1, 1],
      );
      expect((await it.find(item)).single.tmdbId, 5);
    });

    test('takes a season that its episodes are in', () async {
      final it = _Finder()
        ..lists([(TmdbKind.tv, 5, 'Severance', 2022)])
        ..details(5, 'Severance', isFilm: false);
      final item = _site(
        'Severance Season 2',
        year: 2025,
        type: MultimediaContentType.series,
        seasons: [2, 2],
      );
      expect(await it.find(item), [const TitleIds(tmdbId: 5)]);
      expect(it.asked.first, 'search severance');
    });

    test(
      'looks an anime up by the IMDb id it found, and says both in turn',
      () async {
        final it = _Finder(anime: 77)
          ..lists([(TmdbKind.tv, 5, 'Frost Lantern', 2023)])
          ..details(5, 'Frost Lantern', imdbId: 'tt0000005', isFilm: false);
        final item = _site(
          'Frost Lantern',
          type: MultimediaContentType.anime,
          seasons: [1, 1],
        );
        const found = TitleIds(tmdbId: 5, imdbId: 'tt0000005');
        const whole = TitleIds(tmdbId: 5, imdbId: 'tt0000005', aniListId: 77);
        expect(await it.find(item, isAnime: true), [found, whole]);
        expect(await it.find(item, isAnime: true), [found, whole]);
        expect(it.animeAsked, ['tt0000005']);
      },
    );

    test(
      'looks up only what is a first season without an AniList id',
      () async {
        final it = _Finder(anime: 77);
        MultimediaItem anime(String title, {Map<String, String>? syncData}) =>
            _site(
              title,
              type: MultimediaContentType.anime,
              seasons: [1],
              imdbId: 'tt0000005',
              syncData: syncData,
            );
        expect(
          await it.find(anime('Frost Lantern Season 2'), isAnime: true),
          isEmpty,
        );
        expect(
          await it.find(anime('Frost Lantern Part 2'), isAnime: true),
          isEmpty,
        );
        for (final key in ['anilist', 'anilistId', 'anilist_id']) {
          expect(
            await it.find(
              anime('Frost Lantern', syncData: {key: '9'}),
              isAnime: true,
            ),
            isEmpty,
          );
        }
        expect(await it.find(anime('Frost Lantern')), isEmpty);
        expect(it.animeAsked, isEmpty);
        expect(await it.find(anime('Frost Lantern Season 1'), isAnime: true), [
          const TitleIds(aniListId: 77),
        ]);
        it.asksAnime = false;
        expect(await it.find(anime('Frost Lantern'), isAnime: true), isEmpty);
        expect(it.animeAsked, hasLength(1));
        expect(it.adapter.calls, isEmpty);
      },
    );

    test('looks a film up as one: an anime, and what TMDB knows as Japanese '
        'by its name', () async {
      const whole = TitleIds(tmdbId: 5, imdbId: 'tt0000005', aniListId: 77);
      final it = _Finder(anime: 77);
      Future<List<TitleIds>> named(String title, String? language) {
        it
          ..lists([(TmdbKind.movie, 5, title, 2023)], language: language)
          ..details(5, title, imdbId: 'tt0000005');
        return it.find(_site(title));
      }

      expect((await named('Frost Lantern', 'ja')).last, whole);
      expect(it.filmsAsked, ['tt0000005']);
      expect(await it.find(_site('Frost Lantern')), hasLength(2));
      expect(await named('Harbour of Ice', 'ko'), hasLength(1));
      expect(await named('Hollow Peak', null), hasLength(1));
      // An id that came with it says nothing of the language.
      expect(await it.find(_site('Hollow Peak', imdbId: 'tt0000006')), isEmpty);
      expect(it.filmsAsked, hasLength(1));
      expect(
        await it.find(
          _site('Hollow Peak Part 2', imdbId: 'tt0000006'),
          isAnime: true,
        ),
        [const TitleIds(aniListId: 77)],
        reason: 'a second film is an entry of its own there and at IMDb',
      );
      expect(it.filmsAsked, ['tt0000005', 'tt0000006']);
      expect(it.animeAsked, isEmpty);
    });

    test('keeps what it found for a film apart from a series of the same IMDb '
        'id', () async {
      final it = _Finder(anime: 77);
      final film = _site('Hollow Peak', imdbId: 'tt0000006');
      final series = _site(
        'Hollow Peak',
        type: MultimediaContentType.anime,
        seasons: [1],
        imdbId: 'tt0000006',
      );
      await it.find(film, isAnime: true);
      it.anime = null;
      expect(await it.find(series, isAnime: true), isEmpty);
      expect(await it.find(film, isAnime: true), [
        const TitleIds(aniListId: 77),
      ]);
      expect(it.animeAsked, ['tt0000006']);
      expect(it.filmsAsked, ['tt0000006']);
    });

    test('an anime nobody knows is asked for again: it may not have been able '
        'to ask', () async {
      final it = _Finder();
      final item = _site(
        'Frost Lantern',
        type: MultimediaContentType.anime,
        seasons: [1],
        imdbId: 'tt0000005',
      );
      expect(await it.find(item, isAnime: true), isEmpty);
      it.anime = 77;
      expect(await it.find(item, isAnime: true), [
        const TitleIds(aniListId: 77),
      ]);
    });

    test('ends with its scope', () async {
      final it = _Finder();
      it.adapter.enqueue(ScriptedAnswer.hold(Completer()));
      final scope = CallScope();
      final found = it.find(_site('Harbour of Ice'), scope: scope);
      await pumpEventQueue();
      expect(it.adapter.calls, hasLength(1));
      scope.cancel();
      await expectLater(found, throwsA(anything));
      expect(it.adapter.cancels, 1);
    });

    test('keeps the last hundred', () async {
      final it = _Finder();
      for (var i = 0; i <= 100; i++) {
        it.lists(const []);
        await it.find(_site('Film number $i of many'));
      }
      expect(it.adapter.calls, hasLength(101));
      await it.find(_site('Film number 100 of many'));
      await it.find(_site('Film number 1 of many'));
      expect(it.adapter.calls, hasLength(101));
      it.lists(const []);
      await it.find(_site('Film number 0 of many'));
      expect(it.adapter.calls, hasLength(102));
    });
  });

  test('go on an item where it has none, and change nothing else of it', () {
    const ids = TitleIds(tmdbId: 7, imdbId: 'tt0000007', aniListId: 77);
    final item = _site('Harbour of Ice', syncData: {'mal': '3'});
    final with_ = ids.on(item);
    expect(with_.toJson(), {
      ...item.toJson(),
      'tmdbId': 7,
      'imdbId': 'tt0000007',
      'syncData': {'mal': '3', 'anilistId': '77'},
    });
    // A tracker would take it for the source's own word on every episode.
    expect(hasOwnId(with_, 'anilist'), isFalse);
    final own = _site(
      'Harbour of Ice',
      tmdbId: 1,
      imdbId: 'tt0000001',
      syncData: {'anilist_id': '2'},
    );
    expect(ids.on(own).toJson(), own.toJson());
  });

  test('of AniList stay away from a Special, whose number is another '
      "episode's", () {
    const ids = TitleIds(tmdbId: 7, aniListId: 77);
    Episode episode(int season) => Episode(
      name: '',
      url: 'https://site.test/$season',
      season: season,
      episode: 1,
    );
    MultimediaItem anime(List<int> seasons, {String? source}) => MultimediaItem(
      title: 'Frost Lantern',
      url: 'https://site.test/frost',
      posterUrl: '',
      source: source,
      episodes: [for (final season in seasons) episode(season)],
    );
    for (final (item, season, isGiven) in [
      (anime([0, 1]), 1, true),
      (anime([0, 1]), 0, false),
      // No season was given: these are the show's.
      (anime([0]), 0, true),
      (anime([], source: kTmdbItemSource), 0, false),
      (anime([], source: kTmdbItemSource), 1, true),
    ]) {
      final played = ids.on(item, episode: episode(season));
      expect(played.syncData?['anilistId'], isGiven ? '77' : isNull);
      expect(played.tmdbId, 7);
    }
  });

  test('say nothing of themselves in a log', () {
    const ids = TitleIds(tmdbId: 7123, imdbId: 'tt0000007', aniListId: 77);
    expect('$ids', 'TitleIds(TMDB, IMDb, AniList)');
  });
}
