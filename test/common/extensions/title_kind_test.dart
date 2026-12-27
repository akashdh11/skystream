// Plan 4B (4B-R2): what a loaded title is, the one question that its page, its
// play and its sources ask.
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_extensions/sky_extensions.dart'
    show StremioMeta, StremioVideo;
import 'package:skystream/common/extensions/title_kind.dart';
import 'package:skystream/common/extensions/title_service.dart'
    show LoadedTitle, StremioOrigin;

import '../../features/title/support/sources_fakes.dart';

void main() {
  test("a provider's title with one episode is a film and with more a series, "
      'whatever type it was sent with; with none its type says', () {
    for (final type in MultimediaContentType.values) {
      if (type == MultimediaContentType.livestream) continue;
      expect(
        [
          for (final count in [0, 1, 2, 40])
            titleKindOf(
              skyLoaded(
                type: type,
                episodes: episodesAt('https://site.test', count),
              ),
            ),
        ],
        [
          switch (type) {
            MultimediaContentType.series ||
            MultimediaContentType.anime => TitleKind.series,
            _ => TitleKind.film,
          },
          TitleKind.film,
          TitleKind.series,
          TitleKind.series,
        ],
        reason: type.name,
      );
    }
  });

  test('a live channel is one, whatever entries its provider sent with it', () {
    for (final count in [0, 1, 3]) {
      expect(
        titleKindOf(
          skyLoaded(
            type: MultimediaContentType.livestream,
            episodes: episodesAt('https://site.test', count),
          ),
        ),
        TitleKind.live,
        reason: '$count entries',
      );
    }
  });

  test(
    "a Stremio title goes by its videos, as a provider's by its episodes",
    () {
      expect(titleKindOf(stremioLoaded()), TitleKind.film);
      expect(
        titleKindOf(
          stremioLoaded(
            type: 'series',
            id: 'tt0944947',
            videos: const [
              StremioVideo(
                id: 'tt0944947:1:1',
                title: 'One',
                season: 1,
                episode: 1,
              ),
              StremioVideo(
                id: 'tt0944947:1:2',
                title: 'Two',
                season: 1,
                episode: 2,
              ),
            ],
          ),
        ),
        TitleKind.series,
      );
    },
  );

  // Ruling 3K-13: never by how many episodes it has, which its item never
  // holds.
  test(
    'a TMDB title is what TMDB says, a series with no season to list too',
    () {
      expect(titleKindOf(tmdbLoaded()), TitleKind.film);
      for (final seasons in const [
        [1, 2],
        <int>[],
      ]) {
        expect(
          titleKindOf(
            tmdbLoaded(kind: TmdbKind.tv, id: 1001, seasons: seasons),
          ),
          TitleKind.series,
          reason: '$seasons',
        );
      }
    },
  );

  // Plan 4D, 4D-R12: its page lists them, though nothing plays from it.
  test(
    "a Stremio title is TMDB's film or show by what its add-on published: a "
    'show with one episode so far is a show there, and a channel is neither',
    () {
      TmdbKind? kindOf(String type, List<(int?, int?)> numbers) {
        final meta = StremioMeta(
          id: 'rig:one',
          type: type,
          name: 'Rig One',
          videos: [
            for (final (index, (season, episode)) in numbers.indexed)
              StremioVideo(
                id: 'rig:one:$index',
                title: 'Video $index',
                season: season,
                episode: episode,
              ),
          ],
        );
        return stremioTmdbKindOf(
          LoadedTitle(
            meta.toMultimediaItem(),
            StremioOrigin(meta: meta, addon: cinema),
          ),
        );
      }

      expect(kindOf('movie', []), TmdbKind.movie);
      expect(kindOf('movie', [(1, 1)]), TmdbKind.movie);
      expect(kindOf('other', [(null, null)]), TmdbKind.movie);
      for (final type in ['series', 'tv', 'other']) {
        expect(kindOf(type, [(1, 1)]), TmdbKind.tv, reason: type);
        expect(kindOf(type, [(1, 1), (1, 2)]), TmdbKind.tv, reason: type);
      }
      expect(kindOf('series', []), TmdbKind.tv);
      for (final numbers in [
        <(int?, int?)>[],
        [(null, null)],
        [(null, null), (null, null)],
      ]) {
        expect(kindOf('channel', numbers), isNull);
        expect(kindOf('events', numbers), isNull);
      }
      expect(kindOf('tv', []), isNull);
      expect(kindOf('tv', [(null, null)]), isNull);
    },
  );

  test("an AniList title shown from AniList's own details is a series, unless "
      'it is a film or has one episode', () {
    TitleKind kindOf(MultimediaContentType type, int episodes) {
      final bare = aniListLoaded();
      final title = LoadedTitle(
        bare.item.copyWith(
          contentType: type,
          episodes: [
            for (var number = 1; number <= episodes; number++)
              Episode(name: '', url: '', season: 1, episode: number),
          ],
        ),
        bare.origin,
      );
      expect(sourcesOf(title), isEmpty);
      return titleKindOf(title);
    }

    expect(kindOf(MultimediaContentType.anime, 12), TitleKind.series);
    expect(kindOf(MultimediaContentType.anime, 0), TitleKind.series);
    expect(kindOf(MultimediaContentType.anime, 1), TitleKind.film);
    expect(kindOf(MultimediaContentType.movie, 0), TitleKind.film);
  });

  // The review of 4B-1, 2: the player keeps one place for copies of a film,
  // and plays none of them after another.
  group('copies of one film', () {
    Episode named(String name, {int number = 0, int season = 0}) => Episode(
      name: name,
      url: 'https://site.test/$name',
      season: season,
      episode: number,
    );
    Episode counted(String name, int place, {DubStatus dub = DubStatus.none}) =>
        Episode(
          name: name,
          url: 'https://site.test/$name${dub.name}',
          season: 1,
          episode: place,
          numberIsPlace: true,
          dubStatus: dub,
        );

    for (final (what, entries) in [
      (
        'a sub and a dub of one number',
        [named('Film', number: 1, season: 1), named('Film', number: 1)],
      ),
      ('a quality each', [named('1080p'), named('720p'), named('4K HDR')]),
      (
        'the name with a quality and a size',
        [
          named('The Film (1080p) [2.1 GB]'),
          named('The.Film.720p.WEB-DL'),
          named('the film HD'),
        ],
      ),
      (
        'one with a quality, one without',
        [named('फ़िल्म'), named('फ़िल्म 480p')],
      ),
      ('a server each', [named('Server 1'), named('Server 2')]),
      (
        'a language each',
        [
          named('The Film (Hindi)'),
          named('The Film (Tamil)'),
          named('The Film [Dual Audio] 1080p'),
        ],
      ),
      (
        'a language at the end, before a quality, in brackets with another',
        [
          named('The Film Bangla'),
          named('The.Film.Tamil.Dubbed.720p'),
          named('The Film [Hindi + English] 1080p'),
          named('The Film (Hindi 480p) HD'),
        ],
      ),
      (
        'a language alone',
        [named('Hindi'), named('Bhojpuri 720p'), named('Server 1 - Tamil')],
      ),
      (
        'numbers that are only places',
        [counted('1080p', 1), counted('720p', 2)],
      ),
      // CloudStream's anime film: each kind counted by itself, no name.
      (
        'one sub and one dub without a number',
        [
          counted('', 1, dub: DubStatus.subbed),
          counted('', 1, dub: DubStatus.dubbed),
        ],
      ),
    ]) {
      test(what, () => expect(areCopiesOfOne(entries), isTrue));
    }

    test('they are a film with sources, unless it came as a series', () {
      final copies = [named('1080p'), named('720p')];
      for (final type in MultimediaContentType.values) {
        final title = skyLoaded(type: type, episodes: copies);
        final (kind, sources) = switch (type) {
          .series || .anime => (TitleKind.series, const <Episode>[]),
          .livestream => (TitleKind.live, copies),
          _ => (TitleKind.film, copies),
        };
        expect(titleKindOf(title), kind, reason: type.name);
        expect(sourcesOf(title), sources, reason: type.name);
      }
      final one = skyLoaded(episodes: copies.take(1).toList());
      expect(sourcesOf(one), isEmpty, reason: 'nothing to choose from');
      final parts = skyLoaded(episodes: [named('Part 1'), named('Part 2')]);
      expect(sourcesOf(parts), isEmpty, reason: 'a series');
    });

    test('with no entry at all the type is all there is, as in v2', () {
      for (final type in MultimediaContentType.values) {
        expect(titleKindOf(skyLoaded(type: type)), switch (type) {
          .series || .anime => TitleKind.series,
          .livestream => TitleKind.live,
          _ => TitleKind.film,
        }, reason: type.name);
        // One is a film, however it is called: its provider lists it so.
        final one = skyLoaded(type: type, episodes: [named('Film')]);
        expect(titleKindOf(one), switch (type) {
          .livestream => TitleKind.live,
          _ => TitleKind.film,
        }, reason: type.name);
      }
    });

    for (final (what, entries) in [
      ('one entry', [named('1080p')]),
      ('no entry', <Episode>[]),
      (
        'two numbers',
        [named('1080p', number: 1, season: 1), named('720p', number: 2)],
      ),
      (
        'one number in two seasons',
        [
          named('Pilot', number: 1, season: 1),
          named('Pilot', number: 1, season: 2),
        ],
      ),
      ('a part each', [named('Part 1'), named('Part 2')]),
      (
        'a language that belongs to the name',
        [named('Hindi Medium'), named('English Medium')],
      ),
      (
        'a language that belongs to the name, with a quality',
        [named('Italian Grand Prix 1080p'), named('Spanish Grand Prix 1080p')],
      ),
      (
        'two parts in two qualities',
        [
          named('Part 1 1080p'),
          named('Part 1 720p'),
          named('Part 2 1080p'),
          named('Part 2 720p'),
        ],
      ),
      ('one name that says nothing', [named('Part'), named('Part')]),
      ('no names', [named(''), named('')]),
      (
        'two subs and a dub without a number',
        [
          counted('', 1, dub: DubStatus.subbed),
          counted('', 2, dub: DubStatus.subbed),
          counted('', 1, dub: DubStatus.dubbed),
        ],
      ),
      (
        'a number, and none',
        [named('Film 1080p', number: 1), named('Film 720p')],
      ),
    ]) {
      test('not: $what', () => expect(areCopiesOfOne(entries), isFalse));
    }
  });
}
