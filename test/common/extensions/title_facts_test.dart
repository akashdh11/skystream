// Plan 4D (Task 4D-2a): what is known of a title, field by field, as each of
// the three services gives it: in the item where the item has a field for it,
// else in its facts. Then an anime that isn't linked, its episodes, the season
// a linked one stands for, and the names providers are asked by.
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart'
    show Episode, MultimediaItem, ShowStatus, TmdbKind;
import 'package:sky_data/sky_data.dart'
    show
        AniListCharacter,
        AniListDetails,
        AniListTitleLanguage,
        AniZipEpisode,
        TmdbCastMember,
        TmdbCompany,
        TmdbEpisode,
        TmdbSeasonDetails,
        TmdbSeasonSummary,
        TmdbTitleDetails,
        TmdbTitlePage,
        TmdbVideo,
        episodeMarkKey;
import 'package:sky_extensions/sky_extensions.dart' show StremioMeta;
import 'package:skystream/common/extensions/asked_names.dart';
import 'package:skystream/common/extensions/metadata_titles.dart';
import 'package:skystream/common/extensions/title_facts.dart';
import 'package:skystream/common/extensions/title_kind.dart';
import 'package:skystream/common/extensions/title_service.dart';

import '../../features/title/support/title_fakes.dart' show loadedTitle;

const _english = AniListTitleLanguage.english;

TmdbTitlePage _film({
  String? status,
  Map<String, String> certificates = const {},
}) => TmdbTitlePage(
  details: const TmdbTitleDetails(kind: TmdbKind.movie, id: 1, title: 'Film 1'),
  status: status,
  certificates: certificates,
);

TmdbTitlePage _series({
  String? status,
  TmdbEpisode? next,
  List<TmdbSeasonSummary> seasons = const [],
}) => TmdbTitlePage(
  details: TmdbTitleDetails(
    kind: TmdbKind.tv,
    id: 1001,
    title: 'Series 1001',
    seasons: seasons,
  ),
  status: status,
  nextEpisode: next,
);

TmdbSeasonSummary _season(int number, {DateTime? began, int? episodes = 12}) =>
    TmdbSeasonSummary(number: number, episodeCount: episodes, airDate: began);

AniListDetails _anime({
  String? english = 'The Seventh Stand-in',
  String? romaji = 'Nanabanme no Daiyaku',
  String? native = '七番目の代役',
  String? format = 'TV',
  String? status,
  DateTime? start,
  int? episodes,
  int? nextEpisode,
  DateTime? nextAiringAt,
}) => AniListDetails(
  id: 7,
  titleEnglish: english,
  titleRomaji: romaji,
  titleNative: native,
  format: format,
  status: status,
  startDate: start,
  episodes: episodes,
  nextEpisode: nextEpisode,
  nextAiringAt: nextAiringAt,
);

int _secondsOf(DateTime at) => at.millisecondsSinceEpoch ~/ 1000;

void main() {
  group('a TMDB title', () {
    test('its item has all of the page that an item has a field for', () {
      final item = tmdbPageItemOf(
        TmdbTitlePage(
          details: TmdbTitleDetails(
            kind: TmdbKind.tv,
            id: 1001,
            title: 'Series 1001',
            overview: 'An overview.',
            releaseDate: DateTime.utc(2024, 3, 5),
          ),
          status: 'Returning Series',
          runtimeMinutes: 45,
          certificates: const {'US': 'TV-14'},
          cast: const [
            TmdbCastMember(name: 'Pat', part: 'Sam', photoUrl: 'https://i/p'),
            TmdbCastMember(name: 'Kim'),
          ],
          videos: const [
            TmdbVideo(key: 'one', type: 'Trailer'),
            TmdbVideo(key: 'two', type: 'Teaser'),
          ],
        ),
      );
      expect(item.title, 'Series 1001');
      expect(item.description, 'An overview.');
      expect(item.year, 2024);
      expect(item.duration, 45);
      expect(item.contentRating, 'TV-14');
      expect(item.status, ShowStatus.ongoing);
      expect(
        [for (final person in item.cast!) (person.name, person.role)],
        [('Pat', 'Sam'), ('Kim', null)],
      );
      expect(item.cast!.first.image, 'https://i/p');
      expect(item.cast!.first.roleIsEnum, isFalse);
      expect(
        [for (final trailer in item.trailers!) trailer.url],
        [
          'https://www.youtube.com/watch?v=one',
          'https://www.youtube.com/watch?v=two',
        ],
      );
    });

    test('what TMDB says nothing of stays out of the item', () {
      final item = tmdbPageItemOf(
        const TmdbTitlePage(
          details: TmdbTitleDetails(
            kind: TmdbKind.movie,
            id: 1,
            title: 'Film 1',
            voteAverage: 0,
          ),
        ),
      );
      expect(item.duration, isNull);
      expect(item.contentRating, isNull);
      expect(item.status, ShowStatus.unknown);
      expect(item.cast, isNull);
      expect(item.trailers, isNull);
      expect(item.nextAiring, isNull);
      expect(item.score, isNull, reason: 'nobody has rated it');
    });

    test('its status, a new word of TMDB among them', () {
      const known = {
        'Returning Series': ShowStatus.ongoing,
        'Ended': ShowStatus.completed,
        'Canceled': ShowStatus.completed,
        'Planned': ShowStatus.upcoming,
        'In Production': ShowStatus.upcoming,
        'Pilot': ShowStatus.upcoming,
        'On a Break': ShowStatus.unknown,
        null: ShowStatus.unknown,
      };
      for (final MapEntry(key: word, value: status) in known.entries) {
        final item = tmdbPageItemOf(_series(status: word));
        expect(item.status, status, reason: '$word');
        // It would take Play from the page, and Find sources with it.
        expect(item.comingSoon, isFalse, reason: '$word');
      }
      for (final word in ['Released', 'Planned', 'In Production']) {
        expect(
          tmdbPageItemOf(_film(status: word)).status,
          ShowStatus.unknown,
          reason: 'a film, $word',
        );
      }
    });

    test("its certificate: the person's country's, else the American one", () {
      const certificates = {'US': 'PG-13', 'IN': 'UA 13+', 'GB': ''};
      String? inCountry(String? country, [Map<String, String>? of]) =>
          tmdbPageItemOf(
            _film(certificates: of ?? certificates),
            country: country,
          ).contentRating;
      expect(inCountry('IN'), 'UA 13+');
      expect(inCountry('in'), 'UA 13+');
      expect(inCountry('FR'), 'PG-13', reason: 'a country TMDB lacks');
      expect(inCountry('GB'), 'PG-13', reason: 'one with an empty text');
      expect(inCountry(null), 'PG-13', reason: 'a device that names none');
      expect(inCountry('FR', {'IN': 'UA 13+'}), isNull);
    });

    test(
      'its next episode counts to the midnight its day begins with here',
      () {
        final item = tmdbPageItemOf(
          _series(
            next: TmdbEpisode(
              season: 3,
              number: 5,
              airDate: DateTime.utc(2027, 1, 14),
            ),
          ),
        );
        expect(item.nextAiring!.season, 3);
        expect(item.nextAiring!.episode, 5);
        expect(item.nextAiring!.unixTime, _secondsOf(DateTime(2027, 1, 14)));
        expect(
          tmdbPageItemOf(_series(next: const TmdbEpisode(season: 3, number: 5)))
              .nextAiring,
          isNull,
          reason: 'without a day there is nothing to count to',
        );
      },
    );

    test(
      "a linked anime's takes AniList's moment when that is within a day",
      () {
        int? at(DateTime moment) => tmdbPageItemOf(
          _series(
            next: TmdbEpisode(
              season: 3,
              number: 5,
              airDate: DateTime.utc(2027, 1, 14),
            ),
          ),
          airsAt: moment,
        ).nextAiring?.unixTime;
        final midnight = _secondsOf(DateTime(2027, 1, 14));
        for (final near in [
          // Half past midnight in Japan, and late in the evening there.
          DateTime.utc(2027, 1, 13, 15, 30),
          DateTime.utc(2027, 1, 14, 14),
          DateTime.utc(2027, 1, 15),
        ]) {
          expect(at(near), _secondsOf(near), reason: '$near');
        }
        expect(at(DateTime.utc(2027, 1, 15, 0, 1)), midnight);
        expect(at(DateTime.utc(2027, 1, 7, 15)), midnight);
      },
    );

    test('its facts, for a film and for a series', () {
      final facts = tmdbFactsOf(
        TmdbTitlePage(
          details: TmdbTitleDetails(
            kind: TmdbKind.movie,
            id: 1,
            title: 'Film 1',
            tagline: 'One line.',
            releaseDate: DateTime.utc(2024, 3, 5),
          ),
          status: 'Released',
          originalTitle: 'ಚಿತ್ರ ೧',
          originalLanguage: 'kn',
          countries: const ['IN'],
          budget: 7,
          revenue: 9,
          directors: const ['Dee'],
          writers: const ['Wim'],
          companies: const [TmdbCompany(name: 'Co', logoUrl: 'https://i/c')],
          videos: const [
            TmdbVideo(key: 'a', name: 'First', type: 'Trailer', official: true),
            TmdbVideo(key: 'b', type: 'Teaser'),
            TmdbVideo(key: 'c', type: 'Featurette'),
          ],
        ),
      );
      expect(
        facts,
        TitleFacts(
          source: const TmdbSource(),
          tagline: 'One line.',
          status: 'Released',
          releaseDate: DateTime.utc(2024, 3, 5),
          originalTitle: 'ಚಿತ್ರ ೧',
          originalLanguage: 'kn',
          countries: const ['IN'],
          budget: 7,
          revenue: 9,
          directors: const ['Dee'],
          writers: const ['Wim'],
          companies: const [CompanyFacts('Co', logoUrl: 'https://i/c')],
          trailers: const [
            TitleTrailer('a', name: 'First', official: true),
            TitleTrailer('b', kind: TrailerKind.teaser),
            TitleTrailer('c', kind: TrailerKind.other),
          ],
        ),
      );
      expect('$facts', isNot(contains('https')));

      final series = tmdbFactsOf(
        TmdbTitlePage(
          details: TmdbTitleDetails(
            kind: TmdbKind.tv,
            id: 1001,
            title: 'Series 1001',
            seasons: [
              const TmdbSeasonSummary(number: 0, name: 'Specials'),
              TmdbSeasonSummary(
                number: 2,
                name: 'The Second',
                episodeCount: 9,
                posterUrl: 'https://i/s2',
                airDate: DateTime.utc(2025, 1, 2),
              ),
              _season(1),
              _season(3, episodes: 0),
            ],
          ),
          lastAirDate: DateTime.utc(2025, 3, 4),
          creators: const ['Cee'],
        ),
      );
      expect(series.creators, ['Cee']);
      expect(series.lastAirDate, DateTime.utc(2025, 3, 4));
      expect(series.seasons, [
        const SeasonFacts(1, episodeCount: 12),
        SeasonFacts(
          2,
          name: 'The Second',
          posterUrl: 'https://i/s2',
          episodeCount: 9,
          airDate: DateTime.utc(2025, 1, 2),
        ),
        const SeasonFacts(0, name: 'Specials'),
      ]);
    });

    test('its seasons: the Specials last, wherever TMDB lists them', () {
      List<int> of(List<TmdbSeasonSummary> seasons) =>
          tmdbSeasonsOf(_series(seasons: seasons).details);
      expect(of([_season(0), _season(1), _season(2)]), [1, 2, 0]);
      expect(of([_season(2), _season(0), _season(1)]), [1, 2, 0]);
      expect(of([_season(0)]), [0], reason: 'Specials alone');
      expect(of([_season(0, episodes: 0), _season(1)]), [1]);
    });

    test("an episode's score and length come with it", () {
      final [first, second] = tmdbEpisodesOf(
        const TmdbSeasonDetails(
          tvId: 1001,
          number: 1,
          episodes: [
            TmdbEpisode(season: 1, number: 1, rating: 8.1, runtimeMinutes: 47),
            TmdbEpisode(season: 1, number: 2),
          ],
        ),
      );
      expect((first.rating, first.runtime), (8.1, 47));
      expect((second.rating, second.runtime), (null, null));
    });
  });

  group("an anime that isn't linked", () {
    test('its item: length, status, characters with their voices, trailer and '
        'next episode', () {
      final item = aniListItemOf(
        AniListDetails(
          id: 7,
          titleEnglish: 'The Seventh Stand-in',
          status: 'RELEASING',
          durationMinutes: 24,
          trailerKey: 'abc',
          nextEpisode: 5,
          nextAiringAt: DateTime.utc(2027, 1, 14, 15),
          characters: const [
            AniListCharacter(
              name: 'Nana',
              imageUrl: 'https://i/n',
              role: 'MAIN',
              voiceName: 'Aoi',
              voiceImageUrl: 'https://i/a',
            ),
            AniListCharacter(name: 'Hachi', role: 'SUPPORTING'),
            AniListCharacter(name: 'Ku', role: 'BACKGROUND'),
            AniListCharacter(name: 'Ju', role: 'NARRATOR'),
          ],
        ),
        _english,
      );
      expect(item.duration, 24);
      expect(item.status, ShowStatus.ongoing);
      expect(
        [
          for (final person in item.cast!)
            (person.name, person.role, person.roleIsEnum),
        ],
        [
          ('Nana', 'Main', true),
          ('Hachi', 'Supporting', true),
          ('Ku', 'Background', true),
          ('Ju', null, false),
        ],
      );
      expect(item.cast!.first.image, 'https://i/n');
      expect(item.cast!.first.voiceActor!.name, 'Aoi');
      expect(item.cast!.first.voiceActor!.image, 'https://i/a');
      expect(item.cast![1].voiceActor, isNull);
      expect(item.trailers!.single.url, 'https://www.youtube.com/watch?v=abc');
      expect(item.nextAiring!.episode, 5);
      expect(
        item.nextAiring!.unixTime,
        _secondsOf(DateTime.utc(2027, 1, 14, 15)),
      );
      expect(item.contentRating, isNull);
      expect(item.comingSoon, isFalse);
    });

    test('its status, a new word among them, and nothing where AniList says '
        'nothing', () {
      const known = {
        'RELEASING': ShowStatus.ongoing,
        'HIATUS': ShowStatus.ongoing,
        'FINISHED': ShowStatus.completed,
        'CANCELLED': ShowStatus.completed,
        'NOT_YET_RELEASED': ShowStatus.upcoming,
        'PAUSED': ShowStatus.unknown,
        null: ShowStatus.unknown,
      };
      for (final MapEntry(key: word, value: status) in known.entries) {
        final item = aniListItemOf(_anime(status: word), _english);
        expect(item.status, status, reason: '$word');
        expect(item.comingSoon, isFalse, reason: '$word');
      }
      final bare = aniListItemOf(_anime(), _english);
      expect(bare.duration, isNull);
      expect(bare.cast, isNull);
      expect(bare.trailers, isNull);
      expect(bare.nextAiring, isNull);
      expect(bare.episodes, isNull);
    });

    test('its name in the language Explore names anime in, else in the next it '
        'has one in', () {
      String named(AniListDetails anime, AniListTitleLanguage language) =>
          aniListItemOf(anime, language).title;
      expect(named(_anime(), _english), 'The Seventh Stand-in');
      expect(
        named(_anime(), AniListTitleLanguage.romaji),
        'Nanabanme no Daiyaku',
      );
      expect(named(_anime(), AniListTitleLanguage.native), '七番目の代役');
      expect(named(_anime(english: null), _english), 'Nanabanme no Daiyaku');
      expect(
        named(_anime(native: null), AniListTitleLanguage.native),
        isNotEmpty,
      );
    });

    test('its facts', () {
      final facts = aniListFactsOf(
        AniListDetails(
          id: 7,
          titleEnglish: 'The Seventh Stand-in',
          titleRomaji: 'Nanabanme no Daiyaku',
          titleNative: '七番目の代役',
          status: 'FINISHED',
          startDate: DateTime.utc(2024, 4, 7),
          endDate: DateTime.utc(2024, 6, 23),
          country: 'JP',
          studios: const ['Studio Seven'],
          trailerKey: 'abc',
        ),
      );
      expect(
        facts,
        TitleFacts(
          source: const AniListSource(),
          status: 'FINISHED',
          releaseDate: DateTime.utc(2024, 4, 7),
          lastAirDate: DateTime.utc(2024, 6, 23),
          originalTitle: '七番目の代役',
          originalLanguage: 'ja',
          countries: const ['JP'],
          companies: const [CompanyFacts('Studio Seven')],
          trailers: const [TitleTrailer('abc')],
          entry: const AnimeNames(
            english: 'The Seventh Stand-in',
            romaji: 'Nanabanme no Daiyaku',
            native: '七番目の代役',
          ),
        ),
      );
    });

    test("its episodes: ani.zip's in English, as one season, then its "
        'Specials', () {
      final episodes = aniListEpisodesOf(_anime(episodes: 3), [
        AniZipEpisode(
          number: 1,
          nameEnglish: 'The First',
          nameRomaji: 'Saisho',
          imageUrl: 'https://i/1',
          overview: 'It begins.',
          rating: 7.5,
          airDate: DateTime.utc(2024, 4, 7),
          runtimeMinutes: 24,
        ),
        const AniZipEpisode(number: 2, nameRomaji: 'Tsugi'),
        const AniZipEpisode(number: 1, special: true, nameEnglish: 'A Picnic'),
      ]);
      expect(
        [for (final e in episodes) (e.season, e.episode, e.name, e.url)],
        [
          (1, 1, 'The First', ''),
          (1, 2, 'Tsugi', ''),
          (1, 3, '', ''),
          (0, 1, 'A Picnic', ''),
        ],
      );
      final first = episodes.first;
      expect(first.posterUrl, 'https://i/1');
      expect(first.description, 'It begins.');
      expect((first.rating, first.runtime), (7.5, 24));
      expect(first.airedAt, DateTime.utc(2024, 4, 7));
    });

    test('without them its episodes are as many numbers as have aired, else '
        'none', () {
      int count(AniListDetails anime, [List<AniZipEpisode> named = const []]) =>
          aniListEpisodesOf(anime, named).length;
      expect(count(_anime(episodes: 12)), 12);
      expect(count(_anime(episodes: 12, nextEpisode: 5)), 4);
      expect(count(_anime()), 0);
      expect(count(_anime(format: 'MOVIE', episodes: 1)), 0);
      expect(
        count(_anime(episodes: 2000000000)),
        lessThan(10000),
        reason: 'a wrong count must not fill the memory',
      );
      expect(
        count(_anime(), const [AniZipEpisode(number: 999999999)]),
        lessThan(10000),
      );
    });

    test('its episodes are no copies of a film to play, and their marks are '
        "no provider's", () {
      final anime = _anime(episodes: 3);
      final title = LoadedTitle(
        aniListItemOf(
          anime,
          _english,
          episodes: aniListEpisodesOf(anime, const []),
        ),
        const AniListOrigin(id: 7, why: AniListNoSources.notLinked),
      );
      expect(sourcesOf(title), isEmpty);
      Set<String> keys(String url, List<Episode> episodes) => {
        for (final episode in episodes) episodeMarkKey(url, episode),
      };
      final own = keys(title.item.url, title.item.episodes!);
      expect(own, hasLength(3), reason: 'each has a mark of its own');
      final provided = [
        for (var n = 1; n <= 3; n++)
          Episode(name: '', url: '', season: 1, episode: n),
      ];
      for (final other in ['https://provider.test/7', 'tmdb:tv:7', '7', '']) {
        expect(own.intersection(keys(other, provided)), isEmpty);
      }
    });
  });

  group('the season an anime stands for', () {
    // A show with seasons as TMDB lists them: a year apart, Specials first.
    final show = _series(
      seasons: [
        _season(0, began: DateTime.utc(2023, 6, 1)),
        _season(1, began: DateTime.utc(2023, 4, 9)),
        _season(2, began: DateTime.utc(2024, 1, 6)),
        _season(3, began: DateTime.utc(2025, 1, 11)),
      ],
    ).details;
    int? of(DateTime? start, [TmdbTitleDetails? title]) =>
        seasonOfEntry(_anime(start: start), title ?? show);

    test('is the last one that began by a month after the entry', () {
      expect(of(DateTime.utc(2023, 4, 9)), 1);
      expect(of(DateTime.utc(2025, 1, 11)), 3);
      // AniList counts from the first broadcast, TMDB from a later one.
      expect(of(DateTime.utc(2024, 12, 14)), 3);
      expect(of(DateTime.utc(2024, 12, 1)), 2);
      // The second half of the second season, an entry of its own.
      expect(of(DateTime.utc(2024, 7, 6)), 2, reason: 'Part 2');
    });

    test('is none where no rule fits', () {
      expect(of(null), isNull, reason: 'an entry with a year only');
      expect(of(DateTime.utc(2022, 4, 9)), isNull, reason: 'a year before');
      expect(
        of(DateTime.utc(2024), _series(seasons: [_season(1)]).details),
        isNull,
        reason: 'a season without a date',
      );
      expect(
        of(
          DateTime.utc(2024),
          _series(seasons: [_season(0, began: DateTime.utc(2023))]).details,
        ),
        isNull,
        reason: 'Specials alone',
      );
      expect(of(DateTime.utc(2024), _film().details), isNull);
      // One without a date between two that have one is passed over.
      expect(
        of(
          DateTime.utc(2025, 1, 11),
          _series(
            seasons: [
              _season(1, began: DateTime.utc(2023, 4, 9)),
              _season(2),
              _season(3, began: DateTime.utc(2025, 1, 11)),
            ],
          ).details,
        ),
        3,
      );
    });
  });

  group('a Stremio title', () {
    test('its facts are what the add-on sends', () {
      final facts = stremioFactsOf(
        StremioMeta.fromJson(const {
          'id': 'tt0111161',
          'type': 'series',
          'name': 'Series',
          'releaseInfo': '2024–2025',
          'director': ['Dee'],
          'writer': 'Wim, Una',
          'country': 'India, United States',
          'awards': 'Won 2 awards',
          'productionCompanies': [
            {'name': 'Co', 'logo_path': '/co.png'},
            {'name': 'Else', 'logo': 'https://i/else.png'},
            'Plain',
          ],
          'trailers': [
            {'source': 'abc', 'type': 'Trailer'},
            {'source': 'def', 'type': 'Clip', 'name': 'A look'},
          ],
        }),
        addonName: 'Stand-in Add-on',
      );
      expect(
        facts,
        const TitleFacts(
          source: AddonSource('Stand-in Add-on'),
          releaseText: '2024–2025',
          directors: ['Dee'],
          writers: ['Wim', 'Una'],
          countries: ['India', 'United States'],
          awards: 'Won 2 awards',
          companies: [
            CompanyFacts(
              'Co',
              logoUrl: 'https://image.tmdb.org/t/p/w185/co.png',
            ),
            CompanyFacts('Else', logoUrl: 'https://i/else.png'),
            CompanyFacts('Plain'),
          ],
          trailers: [
            TitleTrailer('abc'),
            TitleTrailer('def', name: 'A look', kind: TrailerKind.other),
          ],
        ),
      );
    });

    test('one that sends a name alone has no fact but its source', () {
      expect(
        stremioFactsOf(
          StremioMeta.fromJson(const {
            'id': 'x',
            'name': 'Film',
            'releaseInfo': ' ',
            'country': ',',
            'awards': '',
          }),
          addonName: 'Stand-in Add-on',
        ),
        const TitleFacts(source: AddonSource('Stand-in Add-on')),
      );
    });
  });

  group('the names providers are asked by', () {
    List<String> names(
      String title,
      TitleOrigin origin, {
      String? original,
      AnimeNames? entry,
    }) => askedNamesOf(
      LoadedTitle(
        MultimediaItem(title: title, url: 'x', posterUrl: ''),
        origin,
        facts: TitleFacts(
          source: const TmdbSource(),
          originalTitle: original,
          entry: entry,
        ),
      ),
    );
    const film = TmdbOrigin(kind: TmdbKind.movie, id: 1);
    const show = TmdbOrigin(kind: TmdbKind.tv, id: 1);
    const unlinked = AniListOrigin(id: 7, why: AniListNoSources.notLinked);

    test('TMDB: its title, then the original one in Latin letters', () {
      expect(names('Money Heist', show, original: 'La casa de papel'), [
        'Money Heist',
        'La casa de papel',
      ]);
      expect(names('Amélie', film, original: "Le Fabuleux Destin d'Amélie"), [
        'Amélie',
        "Le Fabuleux Destin d'Amélie",
      ]);
      expect(names('Parasite', film, original: '기생충'), ['Parasite']);
      expect(names('Leo', film, original: 'லியோ (Leo)'), ['Leo']);
      expect(names('Up', film, original: ' UP! '), ['Up']);
      expect(names('Up', film, original: ' '), ['Up']);
      expect(names('Up', film), ['Up']);
      expect(names('+', film, original: '-'), ['+', '-']);
      expect(names(' ', film), isEmpty);
    });

    test("a linked anime: TMDB's title, then the entry's romaji", () {
      expect(
        names(
          'Stand-in',
          show,
          original: 'Daiyaku',
          entry: const AnimeNames(
            english: 'Stand-in Season 3',
            romaji: 'Daiyaku 3rd Season',
          ),
        ),
        ['Stand-in', 'Daiyaku 3rd Season'],
      );
      expect(names('Stand-in', show, entry: const AnimeNames(native: '代役')), [
        'Stand-in',
      ]);
    });

    test('one that is not linked: English, then romaji, whatever is shown', () {
      const all = AnimeNames(english: 'Seven', romaji: 'Nana', native: '七');
      expect(names('七', unlinked, entry: all), ['Seven', 'Nana']);
      expect(names('七', unlinked, entry: const AnimeNames(romaji: 'Nana')), [
        'Nana',
      ]);
      expect(names('七', unlinked, entry: const AnimeNames(native: '七')), ['七']);
      expect(
        names(
          'NANA',
          unlinked,
          entry: const AnimeNames(english: 'NANA', romaji: 'Nana'),
        ),
        ['NANA'],
      );
    });

    test("any other title: its own, without facts", () {
      expect(askedNamesOf(loadedTitle(title: 'A Provided One')), [
        'A Provided One',
      ]);
    });
  });
}
