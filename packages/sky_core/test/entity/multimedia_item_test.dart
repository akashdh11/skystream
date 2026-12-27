/// The item model's fields for what extensions provide (CloudStream details,
/// Part 1): each survives the JSON trip history and the library store items
/// on.
library;

import 'package:sky_core/sky_core.dart';
import 'package:test/test.dart';

MultimediaItem _roundTrip(MultimediaItem item) =>
    MultimediaItem.fromJson(item.toJson());

void main() {
  group('show status', () {
    test('is unknown when nothing says', () {
      expect(
        MultimediaItem(title: 'T', url: 'u', posterUrl: '').status,
        ShowStatus.unknown,
      );
      expect(
        MultimediaItem.fromJson({'title': 'T', 'url': 'u', 'posterUrl': ''})
            .status,
        ShowStatus.unknown,
      );
    });

    test('reads what a source says, and keeps unknown through JSON', () {
      MultimediaItem withStatus(String raw) => MultimediaItem.fromJson({
        'title': 'T',
        'url': 'u',
        'posterUrl': '',
        'status': raw,
      });
      expect(withStatus('Completed').status, ShowStatus.completed);
      expect(withStatus('Ongoing').status, ShowStatus.ongoing);
      expect(withStatus('unknown').status, ShowStatus.unknown);
      expect(
        _roundTrip(MultimediaItem(title: 'T', url: 'u', posterUrl: '')).status,
        ShowStatus.unknown,
      );
    });
  });

  test("other sources' words map, and one it doesn't know says nothing", () {
    ShowStatus status(String raw) => MultimediaItem.fromJson({
      'title': 'T',
      'url': 'u',
      'posterUrl': '',
      'status': raw,
    }).status;
    // TMDB, MAL and AniList words, as plugins pass them on.
    for (final raw in ['Ended', 'Finished Airing', 'Canceled', 'CANCELLED']) {
      expect(status(raw), ShowStatus.completed, reason: raw);
    }
    for (final raw in ['Currently Airing', 'Returning Series', 'RELEASING']) {
      expect(status(raw), ShowStatus.ongoing, reason: raw);
    }
    for (final raw in ['Not yet aired', 'NOT_YET_RELEASED', 'Planned']) {
      expect(status(raw), ShowStatus.upcoming, reason: raw);
    }
    for (final raw in ['Hiatus', 'Rumored', '']) {
      expect(status(raw), ShowStatus.unknown, reason: raw);
    }
  });

  test('a copy without its TMDB number has it nowhere, and keeps the rest', () {
    final item = MultimediaItem(
      title: 'A Film in Parts',
      url: 'https://site.test/film',
      posterUrl: '',
      tmdbId: 603,
      imdbId: 'tt0133093',
      syncData: const {'themoviedb': '603', 'tmdb': '603', 'mal': '30'},
    );
    expect(item.copyWith().toJson(), item.toJson());

    final copy = item.copyWith(keepTmdbId: false);
    expect(copy.toJson(), {
      ...item.toJson(),
      'tmdbId': null,
      'syncData': {'mal': '30'},
    });
    // It doesn't come back with the row that history keeps of it.
    expect(MultimediaItem.fromJson(copy.toJson()).tmdbId, isNull);
    expect(item.copyWith(keepTmdbId: false, tmdbId: 604).tmdbId, 604);
    expect(
      MultimediaItem(
        title: 'T',
        url: 'u',
        posterUrl: '',
      ).copyWith(keepTmdbId: false).syncData,
      isNull,
    );
  });

  test('coming soon and season names survive JSON and copyWith', () {
    final item = MultimediaItem(
      title: 'T',
      url: 'u',
      posterUrl: '',
      comingSoon: true,
      seasonNames: const [
        SeasonName(season: 1, name: 'First Arc'),
        SeasonName(season: 2, name: 'Second Arc', displaySeason: 2),
      ],
    );
    final back = _roundTrip(item);
    expect(back.comingSoon, isTrue);
    expect(back.seasonNames!.map((s) => (s.season, s.name, s.displaySeason)), [
      (1, 'First Arc', null),
      (2, 'Second Arc', 2),
    ]);
    expect(item.copyWith(title: 'U').seasonNames, hasLength(2));
    expect(item.copyWith(title: 'U').comingSoon, isTrue);
  });

  test("a cast member's role kind and a trailer's raw flag survive JSON", () {
    final item = _roundTrip(
      MultimediaItem(
        title: 'T',
        url: 'u',
        posterUrl: '',
        cast: [Actor(name: 'Frieren', role: 'Main', roleIsEnum: true)],
        trailers: [
          Trailer(
            url: 'https://x.test/t.m3u8',
            raw: true,
            referer: 'https://x.test/',
          ),
        ],
      ),
    );
    expect(item.cast!.single.roleIsEnum, isTrue);
    expect(item.trailers!.single.raw, isTrue);
    expect(item.trailers!.single.referer, 'https://x.test/');
  });

  test("an episode's air time survives JSON, in UTC", () {
    final aired = DateTime.utc(2025, 1, 4, 15);
    final episode = Episode.fromJson(
      Episode(name: 'E', url: 'e', airedAt: aired).toJson(),
    );
    expect(episode.airedAt, aired);
    expect(episode.airedAt!.isUtc, isTrue);
  });

  test("an episode's season start survives JSON, which leaves out a null", () {
    final numbered = Episode(
      name: 'E',
      url: 'e',
      season: 2,
      episode: 63,
      seasonStart: 62,
    );
    expect(Episode.fromJson(numbered.toJson()).seasonStart, 62);

    final plain = Episode(name: 'E', url: 'e', season: 2, episode: 1).toJson();
    expect(plain, isNot(contains('seasonStart')));
    expect(Episode.fromJson(plain).seasonStart, isNull);
    // An extension's own field of that name must not cost the title its list.
    expect(
      Episode.fromJson({...plain, 'seasonStart': '2024-04-01'}).seasonStart,
      isNull,
    );
  });

  test("a Stremio title's add-on and published type survive JSON and "
      'copyWith', () {
    // What the player asks for the next episode, and what Continue Watching
    // reopens the title with (Stremio direct play).
    final item = MultimediaItem(
      title: 'Money Heist',
      url: 'qrs:show',
      posterUrl: '',
      addonUrl: 'https://addon.test/u/x/manifest.json',
      addonType: 'other',
    );
    final back = _roundTrip(item);
    expect(back.addonUrl, 'https://addon.test/u/x/manifest.json');
    expect(back.addonType, 'other');
    final copy = back.copyWith(title: 'Money Heist (2017)');
    expect(copy.addonUrl, item.addonUrl);
    expect(copy.addonType, 'other');

    // The add-on whose link plays, which the player route carries as JSON.
    final playing = _roundTrip(
      item.copyWith(streamAddonUrl: 'https://lumentrio.test/manifest.json'),
    );
    expect(playing.streamAddonUrl, 'https://lumentrio.test/manifest.json');
    expect(playing.addonUrl, 'https://addon.test/u/x/manifest.json');

    // History written before them reads as no add-on at all.
    final old = MultimediaItem.fromJson({
      'title': 'T',
      'url': 'u',
      'posterUrl': '',
    });
    expect(old.addonUrl, isNull);
    expect(old.streamAddonUrl, isNull);
    expect(old.addonType, isNull);
  });

  // Plan 4B, 4B-R2: Dart's own sort shuffles equal elements in a list longer
  // than 32, and it ran at every copy, so a season whose episodes carry no
  // number changed its order from one screen to the next.
  group("a title's episodes", () {
    List<String> namesOf(MultimediaItem item) => [
      for (final episode in item.episodes!) episode.name,
    ];
    MultimediaItem titleOf(List<Episode> episodes) => MultimediaItem(
      title: 'T',
      url: 'u',
      posterUrl: '',
      contentType: MultimediaContentType.series,
      episodes: episodes,
    );

    test('are put in order by season, then by number', () {
      final item = titleOf([
        for (final (season, episode) in const [(2, 1), (1, 10), (1, 9), (0, 1)])
          Episode(
            name: 'S$season E$episode',
            url: '$season-$episode',
            season: season,
            episode: episode,
          ),
      ]);
      expect(namesOf(item), ['S0 E1', 'S1 E9', 'S1 E10', 'S2 E1']);
    });

    test('with no numbers stay as they were sent, after any number of copies, '
        'and through JSON', () {
      final sent = [for (var i = 0; i < 40; i++) 'Part $i'];
      var item = titleOf([
        for (final name in sent) Episode(name: name, url: name),
      ]);
      expect(namesOf(item), sent);
      for (var copy = 0; copy < 5; copy++) {
        item = item.copyWith(title: 'T$copy');
      }
      expect(namesOf(item), sent);
      expect(namesOf(_roundTrip(item)), sent);
    });

    test('that share a number, as a sub and its dub do, keep their own order '
        'when the list has to be sorted', () {
      final item = titleOf([
        for (var number = 40; number >= 1; number--)
          for (final kind in ['sub', 'dub'])
            Episode(name: '$number $kind', url: kind, episode: number),
      ]);
      expect(namesOf(item), [
        for (var number = 1; number <= 40; number++)
          for (final kind in ['sub', 'dub']) '$number $kind',
      ]);
    });

    test('are the title\'s own: a caller that changes its list later changes '
        'nothing here', () {
      final sent = [
        Episode(name: 'One', url: '1', episode: 1),
        Episode(name: 'Two', url: '2', episode: 2),
      ];
      final item = titleOf(sent);
      sent.removeAt(0);
      expect(namesOf(item), ['One', 'Two']);
    });

    test('that are in order already are looked at once, not sorted: a copy of '
        'a title with 1,200 of them stays cheap', () {
      _CountedEpisode.reads = 0;
      final item = titleOf([
        for (var i = 1; i <= 1200; i++) _CountedEpisode(i),
      ]);
      expect(namesOf(item).last, 'Episode 1200');
      expect(
        _CountedEpisode.reads,
        lessThanOrEqualTo(2 * 1200),
        reason: 'each number read once beside each of its neighbours',
      );
    });

    test('that came in another order, 1,200 of them, are sorted once: no copy '
        'sorts them again', () {
      _CountedEpisode.reads = 0;
      var item = titleOf([for (var i = 1200; i >= 1; i--) _CountedEpisode(i)]);
      expect(namesOf(item).first, 'Episode 1');
      expect(
        _CountedEpisode.reads,
        greaterThan(2 * 1200),
        reason: 'they were sorted as the title was made',
      );
      for (var copy = 1; copy <= 5; copy++) {
        _CountedEpisode.reads = 0;
        item = item.copyWith(title: 'T$copy');
        expect(
          _CountedEpisode.reads,
          lessThanOrEqualTo(2 * 1200),
          reason: 'copy $copy only looks whether they are in order',
        );
      }
      expect(namesOf(item).last, 'Episode 1200');
    });
  });

  group("a stream's quality", () {
    test('reads the forms plugins write', () {
      expect(parseStreamQuality(1080), 1080);
      expect(parseStreamQuality(720.0), 720);
      expect(parseStreamQuality('1080p'), 1080);
      expect(parseStreamQuality('720'), 720);
      expect(parseStreamQuality(' 480P '), 480);
      expect(parseStreamQuality('4K'), 2160);
      expect(parseStreamQuality('UHD'), 2160);
      expect(parseStreamQuality('2K'), 1440);
      expect(parseStreamQuality('1440p'), 1440);
      expect(parseStreamQuality('Auto'), 0);
      expect(parseStreamQuality(0), 0);
    });

    test("an extractor's Unknown is no quality, and nonsense is ignored", () {
      // Qualities.Unknown in skystream-extractors and CloudStream: plugins
      // pass extractor links on as they are.
      expect(parseStreamQuality(400), isNull);
      expect(parseStreamQuality(null), isNull);
      expect(parseStreamQuality('HD'), isNull);
      expect(parseStreamQuality('Server 2'), isNull);
      expect(parseStreamQuality(-1), isNull);
      expect(parseStreamQuality(99999), isNull);
      expect(parseStreamQuality(double.nan), isNull);
      expect(parseStreamQuality(true), isNull);
    });

    test('survives JSON and copyWith, so it reaches the player', () {
      const stream = StreamResult(
        url: 'https://cdn.test/master.m3u8',
        source: 'A',
        quality: 0,
      );
      expect(StreamResult.fromJson(stream.toJson()).quality, 0);
      expect(
        StreamResult.fromJson({'url': 'u', 'source': 's', 'quality': '720p'})
            .quality,
        720,
      );
      expect(
        StreamResult.fromJson({'url': 'u', 'source': 's'}).quality,
        isNull,
      );
      expect(stream.copyWith(source: 'B').quality, 0);
    });
  });

  test("a stream's type and its interceptor's handle survive JSON and "
      'copyWith', () {
    const stream = StreamResult(
      url: 'https://cdn.test/m',
      source: 'A',
      mediaType: 'dash',
      interceptorHandle: 'cs3:7',
    );
    final back = StreamResult.fromJson(stream.toJson());
    expect(back.mediaType, 'dash');
    expect(back.interceptorHandle, 'cs3:7');
    final copy = stream.copyWith(url: 'https://cdn.test/n');
    expect(copy.mediaType, 'dash');
    expect(copy.interceptorHandle, 'cs3:7');
    expect(stream.copyWith(mediaType: 'hls').mediaType, 'hls');

    // What was stored before there were such fields.
    final old = StreamResult.fromJson({'url': 'u', 'source': 's'});
    expect(old.mediaType, isNull);
    expect(old.interceptorHandle, isNull);
  });

  test("a stream's finder survives copyWith, and is in no JSON: it can hold a "
      "person's key", () {
    const finder = ExtensionId(
      ExtensionSystem.stremio,
      'https://addon.test/made-up-key/manifest.json',
    );
    const link = StreamResult(
      url: 'https://cdn.test/a.mkv',
      source: '1080p',
      finder: finder,
    );
    expect(link.copyWith(quality: 1080).finder, finder);
    expect('${link.toJson()}', isNot(contains('addon.test')));
    expect(StreamResult.fromJson(link.toJson()).finder, isNull);
  });

  test('what a debrid link was made from survives copyWith, and is in no JSON: '
      'it says what somebody watches', () {
    const madeFrom = (magnet: 'magnet:?xt=urn:btih:ab', filename: 'Film.mkv');
    const link = StreamResult(
      url: 'https://cdn.test/a.mkv',
      source: '1080p',
      madeFrom: madeFrom,
    );
    expect(link.copyWith(url: 'https://cdn.test/b.mkv').madeFrom, madeFrom);
    expect('${link.toJson()}', isNot(contains('magnet')));
    expect('${link.toJson()}', isNot(contains('Film.mkv')));
    expect(StreamResult.fromJson(link.toJson()).madeFrom, isNull);
  });

  test("an episode whose number is only its place says so in its JSON, and one "
      'with a number of its own stays as it was stored', () {
    final counted = Episode(name: 'Match', url: 'u', numberIsPlace: true);
    expect(Episode.fromJson(counted.toJson()).numberIsPlace, isTrue);
    final numbered = Episode(name: 'Pilot', url: 'u', episode: 1);
    expect(numbered.toJson().keys, isNot(contains('numberIsPlace')));
    expect(Episode.fromJson(numbered.toJson()).numberIsPlace, isFalse);
    expect(numbered.toJson().keys, isNot(contains('v2Number')));
    final known = Episode(
      name: 'A',
      url: 'u',
      numberIsPlace: true,
      v2Number: 4,
    );
    expect(Episode.fromJson(known.toJson()).v2Number, 4);
    expect(known.toJson().keys, isNot(contains('v2Season')));
    final moved = Episode(name: 'A', url: 'u', v2Number: 4, v2Season: 0);
    expect(Episode.fromJson(moved.toJson()).v2Season, 0);
    // Plugins write this JSON too: a word there must not fail the title.
    expect(
      Episode.fromJson({'name': 'A', 'numberIsPlace': 'yes'}).numberIsPlace,
      isFalse,
    );
    expect(
      Episode.fromJson({'name': 'A', 'v2Number': 'four'}).v2Number,
      isNull,
    );
    expect(Episode.fromJson({'name': 'A', 'v2Season': 'one'}).v2Season, isNull);
  });

  test(
    'an episode with a name and a picture found for it is else the same, and '
    "its source's headers go to no other host",
    () {
      final sent = Episode(
        name: '',
        url: 'u',
        season: 2,
        episode: 5,
        seasonStart: 4,
        v2Number: 7,
        v2Season: 1,
        description: 'Fog.',
        headers: {'Referer': 'https://site.test/'},
        rating: 7.1,
        runtime: 24,
        airDate: '2021-04-03',
        airedAt: DateTime.utc(2021, 4, 3),
        dubStatus: DubStatus.dubbed,
        playbackPolicy: 'policy',
        streams: const [StreamResult(url: 's', source: 'S')],
      );
      expect(sent.withFound().toJson(), sent.toJson());
      expect(sent.withFound(name: 'A').toJson(), {
        ...sent.toJson(),
        'name': 'A',
      });
      expect(sent.withFound(posterUrl: 'p').toJson(), {
        ...sent.toJson(),
        'posterUrl': 'p',
        'headers': null,
      });
      expect(
        Episode(name: 'A', url: 'u', numberIsPlace: true).withFound().hasNumber,
        isFalse,
      );
    },
  );

  test('an episode is known by its number only when that is its own: not a '
      'missing one, and not one that is only its place', () {
    expect(Episode(name: 'Pilot', url: 'u', episode: 1).hasNumber, isTrue);
    expect(Episode(name: 'Film', url: 'u').hasNumber, isFalse);
    expect(
      Episode(name: 'A', url: 'u', episode: 3, numberIsPlace: true).hasNumber,
      isFalse,
    );
  });

  group("a stream's binge group", () {
    test('survives copyWith and JSON, so a copy of a link and a stored one '
        'keep it', () {
      const link = StreamResult(
        url: 'https://cdn.test/s1e1.mkv',
        source: '1080p',
        bingeGroup: 'torrents-1080p',
      );
      expect(link.copyWith(quality: 1080).bingeGroup, 'torrents-1080p');
      expect(link.copyWith(bingeGroup: 'other').bingeGroup, 'other');
      expect(StreamResult.fromJson(link.toJson()).bingeGroup, 'torrents-1080p');
    });

    test('is in the JSON only when there is one, so a stored link stays as it '
        'was', () {
      const link = StreamResult(url: 'https://cdn.test/a.mp4', source: '1080p');
      expect(link.toJson().keys, isNot(contains('bingeGroup')));
      expect(StreamResult.fromJson(link.toJson()).bingeGroup, isNull);
    });

    test('that is no text is none: a plugin writes this JSON too, and its page '
        'loaded before the app read a group', () {
      final item = MultimediaItem.fromJson({
        'title': 'Series',
        'url': 'https://site.test/1',
        'episodes': [
          {
            'name': 'First',
            'url': 'https://site.test/watch/1',
            'streams': [
              {'url': 'https://cdn.test/a.mp4', 'bingeGroup': 7},
            ],
          },
        ],
      });
      expect(item.episodes!.single.streams!.single.bingeGroup, isNull);
    });
  });

  group('the protection a link names', () {
    const link = StreamResult(url: 'https://cdn.test/a.mpd', source: '1080p');

    test('stays with every copy of it, and comes back from its JSON', () {
      for (final kind in DrmKind.values) {
        final named = link.copyWith(drmKind: kind);
        expect(named.copyWith(quality: 1080).drmKind, kind);
        expect(StreamResult.fromJson(named.toJson()).drmKind, kind);
      }
    });

    test('is in the JSON only when there is one, so a link that an older '
        'version stored reads as before', () {
      expect(link.toJson().containsKey('drmKind'), isFalse);
      expect(StreamResult.fromJson(link.toJson()).drmKind, isNull);
    });

    test('that this version does not know is none', () {
      for (final kind in ['fairplay', '', 7, null]) {
        final json = {...link.toJson(), 'drmKind': kind};
        expect(StreamResult.fromJson(json).drmKind, isNull, reason: '$kind');
      }
    });
  });

  // Every plugin in the catalogue that carries ids at all files them under
  // `syncData` with Stremio-style keys. Nothing read them, so the app went to
  // TMDB to guess a title it had already been told the answer for.
  group('MultimediaItem.fromJson id promotion', () {
    test('promotes tmdb and imdb ids out of syncData', () {
      final item = MultimediaItem.fromJson({
        'title': 'The Ghillie Dhu',
        'url': 'https://example.invalid/a',
        'syncData': {'tmdb': '1234', 'imdb': 'tt7654321'},
      });

      expect(item.tmdbId, 1234);
      expect(item.imdbId, 'tt7654321');
    });

    test('keeps syncData itself intact', () {
      final item = MultimediaItem.fromJson({
        'title': 'A',
        'url': 'u',
        'syncData': {'tmdb': '1234', 'anilist': '99'},
      });

      expect(item.syncData, {'tmdb': '1234', 'anilist': '99'});
    });

    test('lets a top-level id win over syncData', () {
      final item = MultimediaItem.fromJson({
        'title': 'A',
        'url': 'u',
        'tmdbId': 11,
        'imdbId': 'tt1111111',
        'syncData': {'tmdb': '22', 'imdb': 'tt2222222'},
      });

      expect(item.tmdbId, 11);
      expect(item.imdbId, 'tt1111111');
    });

    test('accepts the alternate key spellings', () {
      final item = MultimediaItem.fromJson({
        'title': 'A',
        'url': 'u',
        'syncData': {'tmdb_id': '7', 'imdb_id': 'tt0000007'},
      });

      expect(item.tmdbId, 7);
      expect(item.imdbId, 'tt0000007');
    });

    // A promoted id is treated as authoritative from then on, so a malformed
    // one has to be dropped rather than passed to the scrapers and the
    // scrobble.
    test('rejects an imdb id that is not a well-formed tt id', () {
      for (final bad in ['1234567', 'tt', 'tt123', 'nm0000123', '']) {
        final item = MultimediaItem.fromJson({
          'title': 'A',
          'url': 'u',
          'syncData': {'imdb': bad},
        });
        expect(item.imdbId, isNull, reason: 'should have rejected "$bad"');
      }
    });

    test('rejects a tmdb id that is not a positive number', () {
      for (final bad in ['abc', '0', '-5', '']) {
        final item = MultimediaItem.fromJson({
          'title': 'A',
          'url': 'u',
          'syncData': {'tmdb': bad},
        });
        expect(item.tmdbId, isNull, reason: 'should have rejected "$bad"');
      }
    });

    // Stremio-style ids carry season and episode; the title's id is the head.
    test('takes the head of a compound stremio imdb id', () {
      final item = MultimediaItem.fromJson({
        'title': 'A',
        'url': 'u',
        'syncData': {'imdb': 'tt1234567:1:2'},
      });

      expect(item.imdbId, 'tt1234567');
    });

    test('leaves both null when there is no syncData', () {
      final item = MultimediaItem.fromJson({'title': 'A', 'url': 'u'});

      expect(item.tmdbId, isNull);
      expect(item.imdbId, isNull);
    });
  });
}

/// An episode that counts how often its number is read.
class _CountedEpisode extends Episode {
  _CountedEpisode(int number)
    : super(name: 'Episode $number', url: '$number', episode: number);

  static int reads = 0;

  @override
  int get episode {
    reads++;
    return super.episode;
  }
}
