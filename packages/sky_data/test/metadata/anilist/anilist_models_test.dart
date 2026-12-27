// AniList's models and the reads of its answers (plan 3A, Rulings 3A-6, 3A-9,
// 3A-19 and 3A-22 to 3A-24; Review Focus 1): a page and its hasNextPage, a
// title by its language, forgiving reads, the details and ani.zip's mapping,
// what each weighs in a memo, the filters' value equality, and the failure
// family. Pure: each answer is JSON written here, of made-up titles, in the
// shape AniList and ani.zip answer.
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_data/sky_data.dart'
    show
        AniListDetails,
        AniListEndpoints,
        AniListFailure,
        AniListFilters,
        AniListMedia,
        AniListNotFound,
        AniListOffline,
        AniListPage,
        AniListRateLimited,
        AniListRefused,
        AniListSeason,
        AniListTitleLanguage,
        AniListUnreadable,
        AniZipMapping;
// The package's inside names: the reads of an answer, and the weight rule.
import 'package:sky_data/src/metadata/anilist/anilist_models.dart'
    show readAniListDetails, readAniListPage, readAniZipMapping;
import 'package:sky_data/src/metadata/bounded_memo.dart'
    show listWeight, objectWeight, stringWeight;

typedef _Json = Map<String, Object?>;

/// A title as a list gives it, every field set, the stand-in's way: [changes]
/// replace or add fields, and the fields named in [drop] are left out.
_Json _item(int id, {_Json changes = const {}, Set<String> drop = const {}}) =>
    {
      for (final MapEntry(:key, :value) in <String, Object?>{
        'id': id,
        'title': {
          'romaji': 'Sutandoin $id',
          'english': 'Stand-in Anime $id',
          'native': 'テスト作品$id',
        },
        'coverImage': {
          'extraLarge': 'https://art.test/cover/$id.png',
          'large': 'https://art.test/cover/$id-large.png',
        },
        'bannerImage': 'https://art.test/banner/$id.jpg',
        'format': 'TV',
        'status': 'RELEASING',
        'season': 'FALL',
        'seasonYear': 2026,
        'startDate': {'year': 2026},
        'averageScore': 77,
        'genres': ['Comedy', 'Drama'],
        ...changes,
      }.entries)
        if (!drop.contains(key)) key: value,
    };

/// [items] as AniList answers a page of them.
_Json _pageBody(List<Object?> items, {Object? hasNextPage = false}) => {
  'data': {
    'Page': {
      'pageInfo': {'hasNextPage': hasNextPage},
      'media': items,
    },
  },
};

/// The title [_item] gives for [id], as it is read.
AniListMedia _media(int id) => AniListMedia(
  id: id,
  titleEnglish: 'Stand-in Anime $id',
  titleRomaji: 'Sutandoin $id',
  titleNative: 'テスト作品$id',
  coverUrl: 'https://art.test/cover/$id.png',
  bannerUrl: 'https://art.test/banner/$id.jpg',
  format: 'TV',
  status: 'RELEASING',
  season: AniListSeason.fall,
  seasonYear: 2026,
  startYear: 2026,
  averageScore: 77,
  genres: const ['Comedy', 'Drama'],
);

/// Title [id]'s details, the stand-in's way: a list's fields, the start date
/// whole, and four more.
_Json _detailsItem(int id, {_Json changes = const {}}) => _item(
  id,
  changes: {
    'description':
        '<i>Stand-in Anime $id</i> is a made-up anime, served to tests &amp; '
        'nothing else.<br><br>It&#039;s テスト作品$id in Japanese.',
    'episodes': 12,
    'duration': 24,
    'startDate': {'year': 2026, 'month': 10, 'day': 2},
    'nextAiringEpisode': {'episode': 7},
    ...changes,
  },
);

/// A title with only the names given, in an answer read as a list's item.
AniListMedia? _named({String? english, String? romaji, String? native}) =>
    readAniListPage(
      _pageBody([
        _item(
          1,
          changes: {
            'title': {'english': english, 'romaji': romaji, 'native': native},
          },
        ),
      ]),
      page: 1,
    ).items.firstOrNull;

/// Details built at run time, every field set unless given.
AniListDetails _details({
  int id = 1,
  String? titleEnglish = 'Stand-in Anime 1',
  String? titleRomaji = 'Sutandoin 1',
  String? titleNative = 'テスト作品1',
  String? coverUrl = 'https://art.test/cover/1.png',
  String? bannerUrl = 'https://art.test/banner/1.jpg',
  String? format = 'TV',
  String? status = 'RELEASING',
  AniListSeason? season = AniListSeason.fall,
  int? seasonYear = 2026,
  int? startYear = 2026,
  int? averageScore = 77,
  List<String> genres = const ['Comedy', 'Drama'],
  String? description = 'A made-up anime.',
  int? episodes = 12,
  int? durationMinutes = 24,
  int? nextEpisode = 7,
  DateTime? startDate,
}) => AniListDetails(
  id: id,
  titleEnglish: titleEnglish,
  titleRomaji: titleRomaji,
  titleNative: titleNative,
  coverUrl: coverUrl,
  bannerUrl: bannerUrl,
  format: format,
  status: status,
  season: season,
  seasonYear: seasonYear,
  startYear: startYear,
  averageScore: averageScore,
  genres: genres,
  description: description,
  episodes: episodes,
  durationMinutes: durationMinutes,
  nextEpisode: nextEpisode,
  startDate: startDate ?? DateTime.utc(2026, 10, 2),
);

/// A mapping built at run time, every field set unless given.
AniZipMapping _mapping({
  int anilistId = 1,
  int? tmdbId = 5001,
  String? imdbId = 'tt9200001',
  String? logoUrl = 'https://art.test/clearlogo/1.png',
  String? fanartUrl = 'https://art.test/fanart/1.jpg',
}) => AniZipMapping(
  anilistId: anilistId,
  tmdbId: tmdbId,
  imdbId: imdbId,
  logoUrl: logoUrl,
  fanartUrl: fanartUrl,
);

/// Filters built at run time, so that two with the same fields are two
/// objects, not one canonical constant.
AniListFilters _filters({String? genre, int? year, int? minScore}) =>
    AniListFilters(genre: genre, year: year, minScore: minScore);

/// Endpoints built at run time, for the same reason.
AniListEndpoints _endpoints(String graphQl, String aniZip) =>
    AniListEndpoints(graphQl: graphQl, aniZip: aniZip);

void main() {
  test('a page reads its media and hasNextPage', () {
    final page = readAniListPage(
      _pageBody([_item(1), _item(2)], hasNextPage: true),
      page: 3,
    );
    expect(page.page, 3);
    expect(page.hasNextPage, isTrue);
    expect(page.items, [_media(1), _media(2)]);
    final first = page.items.first;
    expect(first.id, 1);
    expect(first.titleEnglish, 'Stand-in Anime 1');
    expect(first.titleRomaji, 'Sutandoin 1');
    expect(first.titleNative, 'テスト作品1');
    expect(first.coverUrl, 'https://art.test/cover/1.png');
    expect(first.bannerUrl, 'https://art.test/banner/1.jpg');
    expect(first.format, 'TV');
    expect(first.isMovie, isFalse);
    expect(first.status, 'RELEASING');
    expect(first.season, AniListSeason.fall);
    expect(first.seasonYear, 2026);
    expect(first.startYear, 2026);
    expect(first.averageScore, 77);
    expect(first.genres, ['Comedy', 'Drama']);
    expect(() => page.items.add(_media(3)), throwsUnsupportedError);
    expect(() => first.genres.add('Action'), throwsUnsupportedError);
    // A film is a film by its format; each season by AniList's name.
    final film = readAniListPage(
      _pageBody([
        for (final (id, season) in const [
          (4, 'WINTER'),
          (5, 'SPRING'),
          (6, 'SUMMER'),
        ])
          _item(id, changes: {'format': 'MOVIE', 'season': season}),
      ]),
      page: 1,
    ).items;
    expect([for (final media in film) media.isMovie], [true, true, true]);
    expect(
      [for (final media in film) media.season],
      [AniListSeason.winter, AniListSeason.spring, AniListSeason.summer],
    );
    // hasNextPage is AniList's word, not the page's size: a full page may be
    // the last, and a short one may not.
    final full = readAniListPage(
      _pageBody([for (var id = 1; id <= 20; id++) _item(id)]),
      page: 1,
    );
    expect(full.items, hasLength(20));
    expect(full.hasNextPage, isFalse);
    expect(readAniListPage(_pageBody([]), page: 2).hasNextPage, isFalse);
    expect(
      readAniListPage(_pageBody([], hasNextPage: true), page: 2).hasNextPage,
      isTrue,
    );
    // Without a true one, there is no next page.
    for (final pageInfo in <Object?>[
      null,
      'yes',
      <String, Object?>{},
      {'hasNextPage': null},
      {'hasNextPage': 'true'},
      {'hasNextPage': 1},
    ]) {
      final body = {
        'data': {
          'Page': {
            'pageInfo': pageInfo,
            'media': [_item(1)],
          },
        },
      };
      final read = readAniListPage(body, page: 1);
      expect(read.hasNextPage, isFalse, reason: '$pageInfo');
      expect(read.items, [_media(1)], reason: '$pageInfo');
    }
  });

  test('a title follows the language: english, romaji, native, each falling '
      'back', () {
    const english = AniListTitleLanguage.english;
    const romaji = AniListTitleLanguage.romaji;
    const native = AniListTitleLanguage.native;
    // Every set of names a title can have, and what each language shows:
    // v2's orders (lib/features/explore/data/anilist_repository.dart
    // at `a59437fb`).
    for (final (names, shown) in const [
      (('E', 'R', 'N'), ('E', 'R', 'N')),
      ((null, 'R', 'N'), ('R', 'R', 'N')),
      (('E', null, 'N'), ('E', 'E', 'N')),
      (('E', 'R', null), ('E', 'R', 'E')),
      ((null, null, 'N'), ('N', 'N', 'N')),
      ((null, 'R', null), ('R', 'R', 'R')),
      (('E', null, null), ('E', 'E', 'E')),
    ]) {
      final media = AniListMedia(
        id: 1,
        titleEnglish: names.$1,
        titleRomaji: names.$2,
        titleNative: names.$3,
      );
      expect(
        (media.title(english), media.title(romaji), media.title(native)),
        shown,
        reason: '$names',
      );
    }
    // The language's name is what 3F stores (R3-40).
    expect(
      [for (final language in AniListTitleLanguage.values) language.name],
      ['english', 'romaji', 'native'],
    );
    // A null English title, as AniList gives many, reads as none.
    final read = _named(romaji: 'Sutandoin 1', native: 'テスト作品1')!;
    expect(read.titleEnglish, isNull);
    expect(read.title(english), 'Sutandoin 1');
    expect(read.title(native), 'テスト作品1');
  });

  test('a media with no id or no title is skipped, and a field of the wrong '
      'type is absent', () {
    final page = readAniListPage(
      _pageBody([
        _item(1, drop: {'id'}),
        _item(2, changes: {'id': '2'}),
        _item(3, changes: {'id': 3.0}),
        _item(4, drop: {'title'}),
        _item(5, changes: {'title': null}),
        _item(6, changes: {'title': 'Stand-in Anime 6'}),
        _item(7, changes: {'title': <String, Object?>{}}),
        _item(
          8,
          changes: {
            'title': {'english': '', 'romaji': '  ', 'native': 8},
          },
        ),
        null,
        'Stand-in Anime 9',
        [_item(10)],
        _item(11),
      ]),
      page: 1,
    );
    expect(page.items, [_media(11)]);
    // Review Focus 1: a null English title, a null cover and an averageScore
    // of "80" leave the rest of the title.
    final odd = readAniListPage(
      _pageBody([
        _item(
          12,
          changes: {
            'title': {'english': null, 'romaji': 'Sutandoin 12'},
            'coverImage': null,
            'averageScore': '80',
          },
        ),
      ]),
      page: 1,
    ).items.single;
    expect(odd.id, 12);
    expect(odd.titleEnglish, isNull);
    expect(odd.titleRomaji, 'Sutandoin 12');
    expect(odd.titleNative, isNull);
    expect(odd.coverUrl, isNull);
    expect(odd.averageScore, isNull);
    expect(odd.bannerUrl, 'https://art.test/banner/12.jpg');
    expect(odd.genres, ['Comedy', 'Drama']);
    // Every other field of the wrong type, each absent alone.
    for (final (field, value, read)
        in <(String, Object?, Object? Function(AniListMedia))>[
          (
            'coverImage',
            'https://art.test/cover/13.png',
            (media) => media.coverUrl,
          ),
          (
            'coverImage',
            {'extraLarge': 13, 'large': null},
            (media) => media.coverUrl,
          ),
          ('bannerImage', {'url': 'x'}, (media) => media.bannerUrl),
          ('bannerImage', '', (media) => media.bannerUrl),
          ('format', 4, (media) => media.format),
          ('status', true, (media) => media.status),
          ('season', 'AUTUMN', (media) => media.season),
          ('season', 'fall', (media) => media.season),
          ('seasonYear', '2026', (media) => media.seasonYear),
          ('seasonYear', 2026.0, (media) => media.seasonYear),
          ('startDate', 2026, (media) => media.startYear),
          ('startDate', {'year': '2026'}, (media) => media.startYear),
          ('averageScore', 80.5, (media) => media.averageScore),
          ('averageScore', -1, (media) => media.averageScore),
          ('averageScore', 101, (media) => media.averageScore),
        ]) {
      final media = readAniListPage(
        _pageBody([
          _item(13, changes: {field: value}),
        ]),
        page: 1,
      ).items.single;
      expect(read(media), isNull, reason: '$field: $value');
      expect(media.titleEnglish, 'Stand-in Anime 13', reason: '$field: $value');
    }
    // A cover falls back to large; genres keep the names among them.
    final fallback = readAniListPage(
      _pageBody([
        _item(
          14,
          changes: {
            'coverImage': {
              'extraLarge': null,
              'large': 'https://art.test/cover/14-large.png',
            },
            'genres': ['Action', 7, null, '', 'Romance'],
          },
        ),
        _item(15, changes: {'genres': 'Action'}),
        _item(16, drop: {'genres'}),
      ]),
      page: 1,
    ).items;
    expect(fallback[0].coverUrl, 'https://art.test/cover/14-large.png');
    expect(fallback[0].genres, ['Action', 'Romance']);
    expect(fallback[1].genres, isEmpty);
    expect(fallback[2].genres, isEmpty);
    // A score at either end of 0 to 100 is one.
    for (final score in [0, 100]) {
      expect(
        readAniListPage(
          _pageBody([
            _item(17, changes: {'averageScore': score}),
          ]),
          page: 1,
        ).items.single.averageScore,
        score,
      );
    }
  });

  test('data with errors is read; errors with no data, or a wrong shape, throw '
      'FormatException', () {
    const errors = [
      {'message': 'Something went wrong.', 'status': 500},
    ];
    // Data beside errors is read, as v2 read it.
    final page = readAniListPage({
      'errors': errors,
      ..._pageBody([_item(1)], hasNextPage: true),
    }, page: 1);
    expect(page.items, [_media(1)]);
    expect(page.hasNextPage, isTrue);
    final details = readAniListDetails({
      'errors': errors,
      'data': {'Media': _detailsItem(1)},
    });
    expect(details?.id, 1);
    // Errors with no data, and every other shape, are unreadable.
    for (final body in <Object?>[
      {'errors': errors},
      {'errors': errors, 'data': null},
      null,
      'Not JSON',
      42,
      [_pageBody([])],
      <String, Object?>{},
      {'data': 'Page'},
      {'data': <Object?>[]},
      {'data': <String, Object?>{}},
      {
        'data': {'Page': null},
      },
      {
        'data': {'Page': <Object?>[]},
      },
      {
        'data': {
          'Page': {
            'pageInfo': {'hasNextPage': true},
          },
        },
      },
      {
        'data': {
          'Page': {'media': null},
        },
      },
      {
        'data': {
          'Page': {'media': <String, Object?>{}},
        },
      },
      {
        'data': {
          'Page': {'media': 'id'},
        },
      },
    ]) {
      expect(
        () => readAniListPage(body, page: 1),
        throwsFormatException,
        reason: '$body',
      );
    }
    for (final body in <Object?>[
      {'errors': errors},
      {'errors': errors, 'data': null},
      null,
      'Not JSON',
      [_detailsItem(1)],
      {'data': <String, Object?>{}},
      {
        'data': {'Media': <Object?>[]},
      },
      {
        'data': {'Media': 'Stand-in Anime 1'},
      },
      {
        'data': {
          'Media': _detailsItem(1, changes: {'id': '1'}),
        },
      },
      {
        'data': {
          'Media': _detailsItem(1, changes: {'title': null}),
        },
      },
    ]) {
      expect(
        () => readAniListDetails(body),
        throwsFormatException,
        reason: '$body',
      );
    }
  });

  test('details read the description as plain text, episodes, duration and '
      'start date; a null Media is null', () {
    final details = readAniListDetails({
      'data': {'Media': _detailsItem(1)},
    })!;
    final media = _media(1);
    expect(
      details,
      AniListDetails(
        id: 1,
        titleEnglish: media.titleEnglish,
        titleRomaji: media.titleRomaji,
        titleNative: media.titleNative,
        coverUrl: media.coverUrl,
        bannerUrl: media.bannerUrl,
        format: media.format,
        status: media.status,
        season: media.season,
        seasonYear: media.seasonYear,
        startYear: 2026,
        averageScore: media.averageScore,
        genres: media.genres,
        description:
            'Stand-in Anime 1 is a made-up anime, served to tests & nothing '
            "else.\n\nIt's テスト作品1 in Japanese.",
        episodes: 12,
        durationMinutes: 24,
        nextEpisode: 7,
        startDate: DateTime.utc(2026, 10, 2),
      ),
    );
    expect(details.title(AniListTitleLanguage.english), 'Stand-in Anime 1');
    expect(details.startDate, DateTime.utc(2026, 10, 2));
    expect(details.startDate!.isUtc, isTrue);
    // Details are no list's title: the same fields, but not equal.
    expect(details, isNot(media));
    expect(media, isNot(details));
    // A null Media, AniList's answer for an id it doesn't hold, is null.
    expect(
      readAniListDetails({
        'data': {'Media': null},
      }),
      isNull,
    );
    expect(
      readAniListDetails({
        'errors': [
          {'message': 'Not Found.', 'status': 404},
        ],
        'data': {'Media': null},
      }),
      isNull,
    );
    // A field of the wrong type is absent, and so is a start date in part or
    // a day its month lacks; a film has finished airing.
    for (final (changes, check) in <(_Json, void Function(AniListDetails))>[
      ({'description': null}, (read) => expect(read.description, isNull)),
      ({'description': 7}, (read) => expect(read.description, isNull)),
      (
        {'description': '<br> <br/>'},
        (read) => expect(read.description, isNull),
      ),
      ({'episodes': '12'}, (read) => expect(read.episodes, isNull)),
      ({'duration': 24.5}, (read) => expect(read.durationMinutes, isNull)),
      ({'nextAiringEpisode': null}, (read) => expect(read.nextEpisode, isNull)),
      (
        {
          'nextAiringEpisode': {'episode': '7'},
        },
        (read) => expect(read.nextEpisode, isNull),
      ),
      (
        {
          'startDate': {'year': 2027, 'month': 4},
        },
        (read) {
          expect(read.startDate, isNull);
          expect(read.startYear, 2027);
        },
      ),
      (
        {
          'startDate': {'year': 2027, 'month': 2, 'day': 29},
        },
        (read) => expect(read.startDate, isNull),
      ),
      (
        {
          'startDate': {'year': 2027, 'month': 13, 'day': 1},
        },
        (read) => expect(read.startDate, isNull),
      ),
      (
        {
          'startDate': {'year': 300000, 'month': 1, 'day': 1},
        },
        (read) => expect(read.startDate, isNull),
      ),
      (
        {
          'startDate': {'year': 2027, 'month': 1, 'day': 4000000000000000},
        },
        (read) => expect(read.startDate, isNull),
      ),
      (
        {
          'startDate': {'year': 2027, 'month': 4, 'day': 31},
        },
        (read) => expect(read.startDate, isNull),
      ),
      (
        {
          'startDate': {'year': 2028, 'month': 2, 'day': 29},
        },
        (read) => expect(read.startDate, DateTime.utc(2028, 2, 29)),
      ),
    ]) {
      final read = readAniListDetails({
        'data': {'Media': _detailsItem(2, changes: changes)},
      })!;
      check(read);
      expect(read.titleEnglish, 'Stand-in Anime 2', reason: '$changes');
    }
  });

  test('a mapping reads the TMDB id, an int or a string of digits, the IMDb id '
      'when it starts tt, the Clearlogo and the Fanart', () {
    _Json body({
      Object? tmdbId = 5001,
      Object? imdbId = 'tt9200001',
      Object? malId = 7001,
      Object? images = const [
        {'coverType': 'Fanart', 'url': 'https://art.test/fanart/1.jpg'},
        {'coverType': 'Clearlogo', 'url': 'https://art.test/clearlogo/1.png'},
      ],
    }) => {
      'mappings': {
        'anilist_id': 999,
        'themoviedb_id': tmdbId,
        'imdb_id': imdbId,
        'mal_id': malId,
      },
      'images': images,
    };

    expect(
      readAniZipMapping(1, body()),
      const AniZipMapping(
        anilistId: 1,
        malId: 7001,
        tmdbId: 5001,
        imdbId: 'tt9200001',
        logoUrl: 'https://art.test/clearlogo/1.png',
        fanartUrl: 'https://art.test/fanart/1.jpg',
      ),
    );
    for (final given in const [0, -7001, 'none', null]) {
      expect(readAniZipMapping(1, body(malId: given)).malId, isNull);
    }
    // The TMDB id: an int, or a string of digits, above zero. None at or
    // below zero is an id, so it is no mapping (Ruling 3A-46).
    for (final (given, read) in const [
      (5001, 5001),
      ('5001', 5001),
      ('05001', 5001),
      (1, 1),
      ('1', 1),
      (0, null),
      (-5001, null),
      ('0', null),
      ('000', null),
      ('50a1', null),
      ('', null),
      (' 5001', null),
      ('5001\n', null),
      ('-5001', null),
      ('99999999999999999999', null),
      (5001.0, null),
      (null, null),
    ]) {
      expect(
        readAniZipMapping(1, body(tmdbId: given)).tmdbId,
        read,
        reason: '$given',
      );
    }
    // The IMDb id, when it starts tt.
    for (final (given, read) in const [
      ('tt9200001', 'tt9200001'),
      ('nm9200001', null),
      ('9200001', null),
      (9200001, null),
      (null, null),
    ]) {
      expect(
        readAniZipMapping(1, body(imdbId: given)).imdbId,
        read,
        reason: '$given',
      );
    }
    // The first Clearlogo and the first Fanart with an address; any other
    // image, or one of the wrong shape, is skipped.
    final images = readAniZipMapping(
      1,
      body(
        images: [
          'https://art.test/loose.png',
          {'coverType': 'Clearlogo'},
          {'coverType': 'Clearlogo', 'url': ''},
          {'coverType': 'Poster', 'url': 'https://art.test/poster/1.jpg'},
          {'coverType': 'clearlogo', 'url': 'https://art.test/lower/1.png'},
          {'coverType': 'Clearlogo', 'url': 'https://art.test/clearlogo/a.png'},
          {'coverType': 'Fanart', 'url': 'https://art.test/fanart/a.jpg'},
          {'coverType': 'Clearlogo', 'url': 'https://art.test/clearlogo/b.png'},
          {'coverType': 'Fanart', 'url': 'https://art.test/fanart/b.jpg'},
        ],
      ),
    );
    expect(images.logoUrl, 'https://art.test/clearlogo/a.png');
    expect(images.fanartUrl, 'https://art.test/fanart/a.jpg');
    // Mappings or images of the wrong shape are none, and the id is always
    // the one asked.
    for (final answer in <_Json>[
      {},
      {'mappings': null, 'images': null},
      {'mappings': 'tt9200001', 'images': 'Clearlogo'},
      {
        'mappings': <Object?>[],
        'images': {'coverType': 'Fanart'},
      },
    ]) {
      expect(
        readAniZipMapping(7, answer),
        const AniZipMapping(anilistId: 7),
        reason: '$answer',
      );
    }
    // An answer that is no object is unreadable.
    for (final answer in <Object?>[null, 'mappings', 5001, <Object?>[]]) {
      expect(
        () => readAniZipMapping(1, answer),
        throwsFormatException,
        reason: '$answer',
      );
    }
  });

  test("each model's weight follows the rule", () {
    // A media of known strings: the object, each string and its genres.
    const media = AniListMedia(
      id: 1,
      titleEnglish: 'Stand-in Anime 1',
      titleRomaji: 'Sutandoin 1',
      titleNative: 'テスト作品1',
      coverUrl: 'https://art.test/cover/1.png',
      bannerUrl: 'https://art.test/banner/1.jpg',
      format: 'TV',
      status: 'RELEASING',
      season: AniListSeason.fall,
      seasonYear: 2026,
      startYear: 2026,
      averageScore: 77,
      genres: ['Comedy', 'Drama'],
    );
    final mediaWeight =
        objectWeight +
        stringWeight('Stand-in Anime 1') +
        stringWeight('Sutandoin 1') +
        stringWeight('テスト作品1') +
        stringWeight('https://art.test/cover/1.png') +
        stringWeight('https://art.test/banner/1.jpg') +
        stringWeight('TV') +
        stringWeight('RELEASING') +
        listWeight(2) +
        stringWeight('Comedy') +
        stringWeight('Drama');
    expect(media.weight, mediaWeight);
    // The same, in bytes: 64, then 16 and two a character for each string,
    // then 32 and eight an element for the list.
    expect(mediaWeight, 64 + 16 * 9 + 2 * 112 + 32 + 8 * 2);
    // A title with one name and nothing else: the object, the name and an
    // empty list of genres.
    expect(
      const AniListMedia(id: 2, titleRomaji: 'ab').weight,
      objectWeight + stringWeight('ab') + listWeight(0),
    );
    // A page: the object, its list, and each item's weight.
    const page = AniListPage(
      items: [
        media,
        AniListMedia(id: 2, titleRomaji: 'ab'),
      ],
      page: 1,
      hasNextPage: true,
    );
    expect(
      page.weight,
      objectWeight +
          listWeight(2) +
          mediaWeight +
          const AniListMedia(id: 2, titleRomaji: 'ab').weight,
    );
    expect(
      const AniListPage(items: [], page: 1, hasNextPage: false).weight,
      objectWeight + listWeight(0),
    );
    // Details: a list's title and its description.
    final details = readAniListDetails({
      'data': {'Media': _detailsItem(1)},
    })!;
    expect(details.weight, mediaWeight + stringWeight(details.description));
    // A mapping: the object and its three strings.
    expect(
      const AniZipMapping(
        anilistId: 1,
        tmdbId: 5001,
        imdbId: 'tt9200001',
        logoUrl: 'https://art.test/clearlogo/1.png',
        fanartUrl: 'https://art.test/fanart/1.jpg',
      ).weight,
      objectWeight +
          stringWeight('tt9200001') +
          stringWeight('https://art.test/clearlogo/1.png') +
          stringWeight('https://art.test/fanart/1.jpg'),
    );
    expect(const AniZipMapping(anilistId: 1).weight, objectWeight);
  });

  test('each model compares by value, over every field', () {
    // Details hold every field of a list's title and five more, so changing
    // each alone checks both equalities.
    final details = _details();
    expect(details, _details());
    expect(details.hashCode, _details().hashCode);
    for (final (field, other) in [
      ('id', _details(id: 2)),
      ('titleEnglish', _details(titleEnglish: 'Other')),
      ('titleRomaji', _details(titleRomaji: 'Other')),
      ('titleNative', _details(titleNative: 'Other')),
      ('coverUrl', _details(coverUrl: 'https://art.test/other.png')),
      ('bannerUrl', _details(bannerUrl: 'https://art.test/other.jpg')),
      ('format', _details(format: 'MOVIE')),
      ('status', _details(status: 'FINISHED')),
      ('season', _details(season: AniListSeason.winter)),
      ('seasonYear', _details(seasonYear: 2025)),
      ('startYear', _details(startYear: 2025)),
      ('averageScore', _details(averageScore: 78)),
      ('genres', _details(genres: ['Comedy'])),
      ('description', _details(description: 'Other')),
      ('episodes', _details(episodes: 13)),
      ('durationMinutes', _details(durationMinutes: 25)),
      ('nextEpisode', _details(nextEpisode: 8)),
      ('startDate', _details(startDate: DateTime.utc(2026, 10, 3))),
    ]) {
      expect(details, isNot(other), reason: field);
      expect(other, isNot(details), reason: field);
    }
    // A page, by its items, its number and its flag.
    final page = AniListPage(items: [_media(1)], page: 1, hasNextPage: true);
    expect(page, AniListPage(items: [_media(1)], page: 1, hasNextPage: true));
    expect(
      page.hashCode,
      AniListPage(items: [_media(1)], page: 1, hasNextPage: true).hashCode,
    );
    for (final other in [
      AniListPage(items: [_media(2)], page: 1, hasNextPage: true),
      AniListPage(items: [_media(1), _media(2)], page: 1, hasNextPage: true),
      AniListPage(items: [_media(1)], page: 2, hasNextPage: true),
      AniListPage(items: [_media(1)], page: 1, hasNextPage: false),
    ]) {
      expect(page, isNot(other), reason: '$other');
    }
    // A mapping, by each of its five fields.
    final mapping = _mapping();
    expect(mapping, _mapping());
    expect(mapping.hashCode, _mapping().hashCode);
    for (final (field, other) in [
      ('anilistId', _mapping(anilistId: 2)),
      ('tmdbId', _mapping(tmdbId: 5002)),
      ('imdbId', _mapping(imdbId: 'tt9200002')),
      ('logoUrl', _mapping(logoUrl: 'https://art.test/clearlogo/2.png')),
      ('fanartUrl', _mapping(fanartUrl: 'https://art.test/fanart/2.jpg')),
    ]) {
      expect(mapping, isNot(other), reason: field);
    }
  });

  test("AniListFilters' equality covers its three fields", () {
    final every = _filters(genre: 'Action', year: 2020, minScore: 75);
    final same = _filters(genre: 'Action', year: 2020, minScore: 75);
    expect(identical(every, same), isFalse);
    expect(every, same);
    expect(every.hashCode, same.hashCode);
    for (final other in [
      _filters(year: 2020, minScore: 75),
      _filters(genre: 'Comedy', year: 2020, minScore: 75),
      _filters(genre: 'Action', minScore: 75),
      _filters(genre: 'Action', year: 2021, minScore: 75),
      _filters(genre: 'Action', year: 2020),
      _filters(genre: 'Action', year: 2020, minScore: 76),
    ]) {
      expect(every, isNot(other));
    }
    expect(_filters(), const AniListFilters());
    expect(_filters().hashCode, const AniListFilters().hashCode);
  });

  test("AniListEndpoints are AniList's and ani.zip's own by default, and "
      'compare by value', () {
    const endpoints = AniListEndpoints();
    expect(endpoints.graphQl, 'https://graphql.anilist.co');
    expect(endpoints.aniZip, 'https://api.ani.zip');
    expect(
      _endpoints('https://graphql.anilist.co', 'https://api.ani.zip'),
      endpoints,
    );
    final standIn = _endpoints(
      'http://127.0.0.1:4000/',
      'http://127.0.0.1:4000',
    );
    expect(
      standIn,
      _endpoints('http://127.0.0.1:4000/', 'http://127.0.0.1:4000'),
    );
    expect(
      standIn.hashCode,
      _endpoints('http://127.0.0.1:4000/', 'http://127.0.0.1:4000').hashCode,
    );
    expect(
      standIn,
      isNot(_endpoints('http://127.0.0.1:4001/', 'http://127.0.0.1:4000')),
    );
    expect(
      standIn,
      isNot(_endpoints('http://127.0.0.1:4000/', 'http://127.0.0.1:4001')),
    );
  });

  test(
    'AniListFailure has five kinds, with no noKey, each named in its text',
    () {
      const failures = <AniListFailure>[
        AniListRefused(),
        AniListRateLimited(retryAfter: Duration(seconds: 30)),
        AniListOffline(),
        AniListNotFound(),
        AniListUnreadable(),
      ];
      // A switch over the family names all five and needs no default.
      String kindOf(AniListFailure failure) => switch (failure) {
        AniListRefused() => 'refused',
        AniListRateLimited() => 'rateLimited',
        AniListOffline() => 'offline',
        AniListNotFound() => 'notFound',
        AniListUnreadable() => 'unreadable',
      };
      expect(
        [for (final failure in failures) failure.kind],
        ['refused', 'rateLimited', 'offline', 'notFound', 'unreadable'],
      );
      expect(
        [for (final failure in failures) kindOf(failure)],
        [for (final failure in failures) failure.kind],
      );
      expect(
        [for (final failure in failures) '$failure'],
        [
          'AniListFailure(refused)',
          'AniListFailure(rateLimited)',
          'AniListFailure(offline)',
          'AniListFailure(notFound)',
          'AniListFailure(unreadable)',
        ],
      );
      expect(failures, everyElement(isA<Exception>()));
      expect(
        (failures[1] as AniListRateLimited).retryAfter,
        const Duration(seconds: 30),
      );
      expect(const AniListRateLimited().retryAfter, isNull);
    },
  );
}
