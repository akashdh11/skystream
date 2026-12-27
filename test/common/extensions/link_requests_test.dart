// By what a title's links are asked for (plan 2J, Ruling 2J-16; plan 3K,
// Ruling 3K-10; plan 4A, Task 4A-5): Stremio by a Stremio title's own ids, or
// by a TMDB title's IMDb id and its number there; Nuvio by the number, or by an
// IMDb id where there is a key to look it up with. Every id is synthetic, or a
// well-known title's.
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_extensions/sky_extensions.dart';
import 'package:skystream/common/extensions/link_gatherer.dart';
import 'package:skystream/common/extensions/title_service.dart'
    show AniListNoSources, LoadedTitle, StremioOrigin;

import '../../features/title/support/sources_fakes.dart';

/// Series 1001 of the TMDB stand-in, with an IMDb id unless [imdbId] says
/// otherwise.
LoadedTitle _tmdbSeries({String? imdbId = 'tt910001001'}) => tmdbLoaded(
  kind: TmdbKind.tv,
  id: 1001,
  title: 'Stand-in Series 1001',
  imdbId: imdbId,
  seasons: const [1, 2],
);

/// Episode 2 of its season 1, whose address is the history's key.
final _tmdbEpisode = Episode(
  name: 'Stand-in Episode 2',
  url: 'tmdb:tv:1001:1:2',
  season: 1,
  episode: 2,
);

/// [loaded] with a year, which TMDB's details give.
LoadedTitle _withYear(LoadedTitle loaded) =>
    LoadedTitle(loaded.item.copyWith(year: 2007), loaded.origin);

/// A Stremio title of [type] as its page loads it from its add-on's own JSON,
/// with its ids and year: one video for each of the names [videos], all with
/// the number [season] and [episode] make, and [hints] as its behaviour hints.
LoadedTitle _stremio(
  String type, {
  List<String> videos = const [],
  int? season,
  int? episode,
  Map<String, Object?> hints = const {},
}) {
  final meta = parseStremioMeta({
    'meta': {
      'id': 'rig:one',
      'type': type,
      'name': 'Rig One',
      'year': 2014,
      'imdb_id': 'tt7000001',
      'moviedb_id': 7001,
      'behaviorHints': hints,
      'videos': [
        for (final name in videos)
          {
            'id': 'rig:one:$name',
            'title': name,
            'season': ?season,
            'episode': ?episode,
          },
      ],
    },
  })!;
  return LoadedTitle(
    meta.toMultimediaItem(addonUrl: cinema.manifestUrl, addonName: cinema.name),
    StremioOrigin(meta: meta, addon: cinema),
  );
}

void main() {
  test("a Stremio film is asked for by its meta's ids, its name and its "
      'year', () {
    final asked = stremioRequestOf(stremioLoaded(moviedbId: 157336), null)!;
    expect(asked.type, 'movie');
    expect(asked.contentId, 'tt0816692');
    expect((asked.videoId, asked.season, asked.episode), (null, null, null));
    expect((asked.imdbId, asked.tmdbId), ('tt0816692', 157336));
    expect((asked.title, asked.year), ('Glass Harbor', 2014));
  });

  test("a Stremio episode is asked for by its video's id, season and "
      'number', () {
    final series = stremioLoaded(
      type: 'series',
      id: 'tt0944947',
      videos: const [
        StremioVideo(id: 'tt0944947:1:1', title: 'One', season: 1, episode: 1),
        StremioVideo(id: 'tt0944947:1:2', title: 'Two', season: 1, episode: 2),
      ],
    );
    final asked = stremioRequestOf(series, series.item.episodes![1])!;
    expect((asked.type, asked.contentId), ('series', 'tt0944947'));
    expect(asked.videoId, 'tt0944947:1:2');
    expect((asked.season, asked.episode), (1, 2));
  });

  test("a Stremio film with a video of its own is asked for by that video's "
      'id, and first of all', () {
    const own = StremioVideo(
      id: 'film-7:hd',
      title: 'The film',
      season: 1,
      episode: 1,
    );
    const extra = StremioVideo(id: 'film-7:extra', title: 'Behind it');
    for (final (videos, defaultVideoId, id) in [
      (const [own], null, 'film-7:hd'),
      (const [own, extra], 'film-7:hd', 'film-7:hd'),
      (const <StremioVideo>[], 'film-7:hd', 'film-7:hd'),
      // Which of them it is isn't known.
      (const [own, extra], null, null),
    ]) {
      final asked = stremioRequestOf(
        stremioLoaded(
          id: 'tmdb:7',
          defaultVideoId: defaultVideoId,
          videos: videos,
        ),
        null,
      )!;
      expect(asked.videoId, id);
      expect((asked.season, asked.episode), (null, null));
      expect(asked.idCandidates, [?id, 'tmdb:7']);
    }
  });

  test('a Stremio film whose one video has its own id is asked for once', () {
    final asked = stremioRequestOf(
      stremioLoaded(
        videos: const [StremioVideo(id: 'tt0816692', title: 'The film')],
      ),
      null,
    )!;
    expect(asked.idCandidates, ['tt0816692']);
  });

  // A bridge answers only on the type it published.
  test("a Stremio title is asked for as the type its add-on published, else "
      "as its meta's", () {
    expect(stremioRequestOf(stremioLoaded(type: 'Movie'), null)!.type, 'movie');
    final StremioOrigin(:meta, :addon) =
        stremioLoaded().origin as StremioOrigin;
    final untyped = LoadedTitle(
      MultimediaItem(title: 'Interstellar', url: 'tt0816692', posterUrl: ''),
      StremioOrigin(meta: meta, addon: addon),
    );
    expect(stremioRequestOf(untyped, null)!.type, 'movie');
  });

  // Plan 6G, 6G-5b: a show of a channel's name in Cinemeta is not the channel.
  test('a live Stremio title is asked for by its own id, as the type its '
      'add-on published, and by no name', () {
    for (final (type, live) in [
      ('tv', false),
      ('TV', false),
      ('channel', false),
      ('movie', true),
      ('other', true),
    ]) {
      final title = _stremio(
        type,
        videos: live ? const ['One', 'Two'] : const [],
        hints: {'isLive': live},
      );
      final asked = stremioRequestOf(title, null)!;
      expect((asked.type, asked.contentId), (type.toLowerCase(), 'rig:one'));
      expect((asked.videoId, asked.season, asked.episode), (null, null, null));
      expect((asked.imdbId, asked.tmdbId), (null, null), reason: type);
      expect((asked.title, asked.year), (null, null), reason: type);
      expect(asked.idCandidates, ['rig:one']);
      expect(nuvioRequestOf(title.item, null, hasTmdbKey: true), isNull);
    }
  });

  test("a channel's video is asked for by its own id, with no number and by "
      'no name, the only one too', () {
    for (final names in [
      ['One', 'Two', 'Three'],
      ['One'],
    ]) {
      final title = _stremio('Channel', videos: names, season: 1);
      // One thing to play has no episode to pick (`titleKindOf`).
      final picked = names.length > 1 ? title.item.episodes!.last : null;
      final asked = stremioRequestOf(title, picked)!;
      expect((asked.type, asked.contentId), ('channel', 'rig:one'));
      expect(asked.videoId, 'rig:one:${names.last}');
      expect((
        asked.season,
        asked.episode,
      ), picked == null ? (null, null) : (0, 0));
      expect((asked.imdbId, asked.tmdbId), (null, null));
      expect((asked.title, asked.year), (null, null), reason: '$names');
      expect(asked.idCandidates.first, asked.videoId);
    }
  });

  test("a channel's only video, which can be a programme of its guide, isn't "
      'asked for', () {
    final title = _stremio('tv', videos: const ['One']);
    expect(title.item.contentType, MultimediaContentType.livestream);
    expect(stremioRequestOf(title, null)!.idCandidates, ['rig:one']);
  });

  test('nor is the programme of its guide that its add-on says is on: a live '
      'title is asked for by the video that stands for it only where that is '
      'none', () {
    LoadedTitle live({required bool isProgramme}) {
      final meta = parseStremioMeta({
        'meta': {
          'id': 'rig:one',
          'type': 'tv',
          'name': 'Rig One',
          'behaviorHints': {'defaultVideoId': 'rig:one:now'},
          'videos': [
            {
              'id': 'rig:one:now',
              'title': 'Now',
              if (isProgramme) ...{
                'startTime': '2026-12-23T18:00:00.000Z',
                'endTime': '2026-12-23T19:00:00.000Z',
              },
            },
          ],
        },
      })!;
      return LoadedTitle(
        meta.toMultimediaItem(addonUrl: cinema.manifestUrl),
        StremioOrigin(meta: meta, addon: cinema),
      );
    }

    for (final isProgramme in [true, false]) {
      final title = live(isProgramme: isProgramme);
      expect(title.item.contentType, MultimediaContentType.livestream);
      expect(stremioRequestOf(title, null)!.idCandidates, [
        if (!isProgramme) 'rig:one:now',
        'rig:one',
      ]);
    }
  });

  test("a show's only entry without a number is asked for by its own id and "
      "the show's, never as an episode 0, and of Nuvio not at all", () {
    final title = _stremio('series', videos: const ['One']);
    expect(title.item.episodes, hasLength(1));
    final asked = stremioRequestOf(title, null)!;
    expect((asked.season, asked.episode), (null, null));
    expect(asked.idCandidates, contains('rig:one:One'));
    expect(asked.idCandidates, contains('tt7000001'));
    expect(asked.idCandidates.where((id) => id.endsWith(':0')), isEmpty);
    expect(nuvioRequestOf(title.item, null, hasTmdbKey: true), isNull);
    expect(nuvioGapOf(title.item, null), LinkGap.notHandled);
    expect(
      nuvioGapOf(title.item, title.item.episodes!.single),
      LinkGap.noId,
      reason: 'whoever names an episode asks by it',
    );
    expect(scrapedEpisodeOf(title.item, null), isNull);
  });

  test('a show with one episode so far is asked for by that one, of Nuvio too: '
      "a film with the show's TMDB number is another title. A film's only video "
      'has no place in a season, whatever it says', () {
    for (final (type, season, episode) in [
      ('series', 1, 1),
      ('tv', 1, 1),
      ('other', 2, 3),
      ('movie', null, null),
    ]) {
      final title = _stremio(
        type,
        videos: const ['One'],
        season: season ?? 1,
        episode: episode ?? 1,
      );
      final asked = stremioRequestOf(title, null)!;
      expect(asked.videoId, 'rig:one:One', reason: type);
      expect((asked.season, asked.episode), (season, episode), reason: type);
      final nuvio = nuvioRequestOf(title.item, null, hasTmdbKey: false)!;
      expect(
        (nuvio.tmdbId, nuvio.type),
        ('7001', season == null ? 'movie' : 'tv'),
        reason: type,
      );
      expect((nuvio.season, nuvio.episode), (season, episode), reason: type);
    }
  });

  test('in a tv title, only an entry with a number is asked for with a name, '
      'and in any other every one', () {
    (String?, int?) nameOf(String type, {int? season, int? episode}) {
      final title = _stremio(
        type,
        videos: const ['One', 'Two'],
        season: season,
        episode: episode,
      );
      final asked = stremioRequestOf(title, title.item.episodes!.first)!;
      expect(asked.imdbId, 'tt7000001', reason: 'a show has its own ids');
      return (asked.title, asked.year);
    }

    const named = ('Rig One', 2014);
    expect(nameOf('tv'), (null, null));
    expect(nameOf('TV'), (null, null));
    expect(nameOf('tv', season: 1), named);
    expect(nameOf('tv', episode: 1), named);
    expect(nameOf('tv', season: 1, episode: 1), named);
    expect(nameOf('series'), named);
    expect(nameOf('series', season: 1, episode: 1), named);
    expect(nameOf('other', season: 1, episode: 1), named);

    // Episodes of no season are season 1's, of a tv title as of a series: a
    // season 0 would ask every add-on for the show's specials.
    for (final type in ['tv', 'series']) {
      final show = _stremio(type, videos: ['One', 'Two'], episode: 5);
      final asked = stremioRequestOf(show, show.item.episodes!.first)!;
      expect((asked.season, asked.episode), (1, 5), reason: type);
      expect(asked.idCandidates, contains('tt7000001:1:5'), reason: type);
      expect(asked.idCandidates, isNot(contains('tt7000001:0:5')));
    }

    // A show with its first episode is asked for by that one.
    final first = _stremio('tv', videos: ['One'], season: 1, episode: 1);
    final asked = stremioRequestOf(first, null)!;
    expect((asked.videoId, asked.season, asked.episode), ('rig:one:One', 1, 1));
    expect((asked.title, asked.year), named);
  });

  test('a TMDB film is asked for by its IMDb id, trimmed, with its name and '
      'its year, and by its number', () {
    for (final id in ['tt900000001', ' tt900000001 ']) {
      final film = _withYear(tmdbLoaded(imdbId: id));
      final asked = stremioRequestOf(film, null)!;
      expect(asked.type, 'movie');
      expect((asked.contentId, asked.imdbId), ('tt900000001', 'tt900000001'));
      expect((asked.videoId, asked.season, asked.episode), (null, null, null));
      expect(asked.tmdbId, 1);
      expect((asked.title, asked.year), ('Stand-in Film 1', 2007));
      expect(asked.idCandidates, ['tt900000001', 'tmdb:1']);

      final nuvio = nuvioRequestOf(film.item, null, hasTmdbKey: false)!;
      expect((nuvio.tmdbId, nuvio.type), ('1', 'movie'));
      expect((nuvio.season, nuvio.episode), (null, null));
    }
  });

  // Its address is the history's key, which no add-on reads.
  test('a TMDB episode is asked for by its season and number, with no video '
      'id, and as a show', () {
    final asked = stremioRequestOf(_tmdbSeries(), _tmdbEpisode)!;
    expect((asked.type, asked.contentId), ('series', 'tt910001001'));
    expect(asked.videoId, isNull);
    expect((asked.season, asked.episode), (1, 2));
    expect((asked.imdbId, asked.tmdbId), ('tt910001001', 1001));
    expect(asked.title, 'Stand-in Series 1001');
    expect(asked.idCandidates, ['tt910001001:1:2', 'tmdb:1001:1:2']);

    final nuvio = nuvioRequestOf(
      _tmdbSeries().item,
      _tmdbEpisode,
      hasTmdbKey: false,
    )!;
    expect((nuvio.tmdbId, nuvio.type), ('1001', 'tv'));
    expect((nuvio.season, nuvio.episode), (1, 2));
  });

  test('a TMDB title without an IMDb id is asked for by tmdb:<id> alone, and '
      'nothing is looked up by its name', () {
    for (final (title, episode, ids) in [
      (tmdbLoaded(imdbId: null), null, ['tmdb:1']),
      (_tmdbSeries(imdbId: null), _tmdbEpisode, ['tmdb:1001:1:2']),
    ]) {
      final asked = stremioRequestOf(_withYear(title), episode)!;
      expect(asked.contentId, '');
      expect((asked.imdbId, asked.videoId), (null, null));
      expect((asked.title, asked.year), (null, null));
      expect(asked.idCandidates, ids);
    }
  });

  // The player holds the item alone, and asks for the next episode by it.
  test("a TMDB title's item is asked for as its page asks for it, and one "
      'without ids not at all', () {
    for (final (title, episode) in [
      (tmdbLoaded(), null),
      (tmdbLoaded(imdbId: null), null),
      (_tmdbSeries(), _tmdbEpisode),
      (_tmdbSeries(imdbId: null), _tmdbEpisode),
    ]) {
      final page = stremioRequestOf(_withYear(title), episode)!;
      final item = _withYear(title).item;
      final player = tmdbStremioRequestOf(
        item,
        episode,
        kind: tmdbKindOf(item),
      )!;
      expect(player.type, page.type);
      expect(player.contentId, page.contentId);
      expect(player.idCandidates, page.idCandidates);
      expect((player.imdbId, player.tmdbId), (page.imdbId, page.tmdbId));
      expect((player.title, player.year), (page.title, page.year));
      expect((player.season, player.episode), (page.season, page.episode));
    }
    final bare = MultimediaItem(title: 'A', url: 'tmdb:tv:7', posterUrl: '');
    expect(tmdbStremioRequestOf(bare, null, kind: TmdbKind.tv), isNull);
    expect(
      tmdbStremioRequestOf(
        bare.copyWith(imdbId: '  '),
        null,
        kind: TmdbKind.tv,
      ),
      isNull,
    );
  });

  test("a TMDB item's kind is its history key's, whatever its type says, and "
      "else its type's", () {
    TmdbKind kind(String url, MultimediaContentType type) => tmdbKindOf(
      MultimediaItem(title: 'A', url: url, posterUrl: '', contentType: type),
    );
    const film = MultimediaContentType.movie;
    const show = MultimediaContentType.series;
    expect(kind('tmdb:tv:7', film), TmdbKind.tv);
    expect(kind('tmdb:movie:7', show), TmdbKind.movie);
    expect(kind('https://site.test/7', film), TmdbKind.movie);
    expect(kind('https://site.test/7', show), TmdbKind.tv);
    expect(
      kind('https://site.test/7', MultimediaContentType.anime),
      TmdbKind.tv,
    );
  });

  test('Nuvio is asked by a TMDB id, or by an IMDb id alone where there is a '
      'key', () {
    String? by({int? tmdbId, String? imdbId, required bool key}) =>
        nuvioRequestOf(
          skyLoaded(tmdbId: tmdbId, imdbId: imdbId).item,
          null,
          hasTmdbKey: key,
        )?.tmdbId;
    expect(by(tmdbId: 5, key: false), '5');
    expect(by(tmdbId: 5, imdbId: 'tt1', key: false), '5');
    expect(by(imdbId: 'tt1', key: true), 'tt1');
    expect(by(imdbId: 'tt1', key: false), isNull);
    expect(by(imdbId: '  ', key: true), isNull);
    expect(by(key: true), isNull);
  });

  test("a provider's title is not Stremio's to ask about", () {
    expect(stremioRequestOf(skyLoaded(tmdbId: 5), null), isNull);
    expect(stremioRequestOf(csLoaded(), null), isNull);
  });

  test('an AniList title shown from its own details holds no id: nobody is '
      'asked', () {
    for (final why in AniListNoSources.values) {
      final title = aniListLoaded(why: why);
      expect(stremioRequestOf(title, null), isNull, reason: why.name);
      expect(
        nuvioRequestOf(title.item, null, hasTmdbKey: true),
        isNull,
        reason: why.name,
      );
    }
  });
}
