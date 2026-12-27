import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show MultimediaContentType, TmdbConfig;
import 'package:sky_extensions/sky_extensions.dart';
import 'package:sky_test/thread_time.dart';

/// A meta payload is only ever as well-typed as the add-on that served it, so
/// these cover the shapes real manifests send rather than the shapes the
/// Stremio docs promise.
void main() {
  Map<String, Object?> meta(Map<String, Object?> extra) => {
    'id': 'tt0111161',
    'type': 'movie',
    'name': 'The Shawshank Redemption',
    ...extra,
  };

  StremioMeta read(Map<String, Object?> json) => StremioMeta.fromJson(json);

  group('StremioMeta.fromJson moviedb_id', () {
    test('reads a JSON number', () {
      expect(read(meta({'moviedb_id': 278})).moviedbId, 278);
    });

    test('reads a number that was quoted as a string', () {
      expect(read(meta({'moviedb_id': '278'})).moviedbId, 278);
      expect(read(meta({'moviedb_id': ' 278 '})).moviedbId, 278);
      expect(read(meta({'moviedb_id': '278.0'})).moviedbId, 278);
    });

    test('is null when absent or explicitly null', () {
      expect(read(meta(const {})).moviedbId, isNull);
      expect(read(meta({'moviedb_id': null})).moviedbId, isNull);
    });

    test('is null for garbage instead of throwing', () {
      for (final garbage in <Object>[
        'not-an-id',
        '',
        true,
        <String>['278'],
        {'id': 278},
        double.nan,
        double.infinity,
      ]) {
        expect(
          read(meta({'moviedb_id': garbage})).moviedbId,
          isNull,
          reason: 'moviedb_id: $garbage',
        );
      }
    });

    test('falls through to tmdb_id, then to a tmdb: prefixed id', () {
      expect(read(meta({'moviedb_id': 'x', 'tmdb_id': '278'})).moviedbId, 278);
      expect(read(meta({'id': 'tmdb:278', 'moviedb_id': 'x'})).moviedbId, 278);
    });
  });

  test('StremioMeta.fromJson reads the video that stands for a film, and '
      'nothing for what is no id', () {
    expect(
      read(
        meta({
          'behaviorHints': {'defaultVideoId': ' film-7:hd '},
        }),
      ).defaultVideoId,
      'film-7:hd',
    );
    for (final hints in <Object?>[
      null,
      'film-7:hd',
      const <String, Object?>{},
      {'defaultVideoId': '  '},
      {'defaultVideoId': null},
    ]) {
      expect(
        read(meta({'behaviorHints': hints})).defaultVideoId,
        isNull,
        reason: '$hints',
      );
    }
  });

  group('StremioMeta.fromJson string fields', () {
    test('stringifies numbers found in text fields', () {
      final parsed = read({
        'id': 550,
        'type': 'movie',
        'name': 2012,
        'description': 42,
        'releaseInfo': 1999,
        'imdbRating': 8.3,
        'runtime': 142,
        'country': 1984,
        'awards': 7,
      });

      expect(parsed.id, '550');
      expect(parsed.name, '2012');
      expect(parsed.description, '42');
      expect(parsed.releaseInfo, '1999');
      expect(parsed.year, 1999);
      expect(parsed.imdbRating, '8.3');
      expect(parsed.runtime, '142');
      expect(parsed.country, '1984');
      expect(parsed.awards, '7');
    });

    test('drops structured values rather than printing them at the user', () {
      final parsed = read(
        meta({
          'poster': <String>['a.jpg'],
          'background': {'url': 'b.jpg'},
          'description': true,
        }),
      );

      expect(parsed.poster, isNull);
      expect(parsed.background, isNull);
      expect(parsed.description, isNull);
    });

    test('keeps a whole meta parsing when nested text fields are numbers', () {
      final parsed = read(
        meta({
          'genres': [1980, 'Drama'],
          'cast': [
            {'name': 7, 'character': 12, 'profile_path': 3},
            {'name': 'Tim Robbins', 'character': 'Andy'},
          ],
          'director': ['Frank Darabont', 99],
          'writer': [42],
          'links': [
            {'category': 'cast', 'name': 1234},
            {'category': 'director', 'name': 'Frank Darabont'},
          ],
          'productionCompanies': [
            {'name': 5, 'logo_path': 6},
          ],
          'trailers': [
            {'source': 12345, 'type': 9, 'name': 10},
          ],
        }),
      );

      expect(parsed.genres, ['1980', 'Drama']);
      expect(parsed.cast, ['7', 'Tim Robbins', '1234']);
      expect(parsed.castMembers.first.character, '12');
      expect(parsed.castMembers.first.photo, '3');
      expect(parsed.directors, ['Frank Darabont', '99']);
      expect(parsed.writers, ['42']);
      expect(parsed.productionCompanies.single.name, '5');
      expect(parsed.productionCompanies.single.logoPath, '6');
      expect(parsed.trailers.single.key, '12345');
      expect(parsed.trailers.single.type, '9');
      expect(parsed.trailers.single.name, '10');
    });

    test('a field of the wrong type falls through to its alternative', () {
      final parsed = read(
        meta({
          'cast': 'Tim Robbins',
          'app_cast': ['Morgan Freeman'],
          'director': 5,
          'directors': ['Frank Darabont'],
        }),
      );
      expect(parsed.cast, ['Morgan Freeman']);
      expect(parsed.directors, ['Frank Darabont']);
    });
  });

  // Direct play: bridges publish shows as `other`, and only their numbered
  // episodes tell a show from a movie.
  group('a show is a title with numbered episodes, whatever its type', () {
    Map<String, Object?> other(List<Map<String, Object?>> videos) => {
      'id': 'qrs:show',
      'type': 'other',
      'name': 'Money Heist',
      'videos': videos,
    };

    test('other with numbered episodes is a show, its episodes in order', () {
      final parsed = read(
        other([
          {'id': 'qrs:e2', 'title': 'Two', 'season': '1', 'episode': '2'},
          {'id': 'qrs:e1', 'title': 'One', 'season': '1', 'episode': '1'},
          {'id': 'qrs:s2e1', 'title': 'Three', 'season': '2', 'episode': '1'},
        ]),
      );
      expect(parsed.contentType, MultimediaContentType.series);

      final item = parsed.toMultimediaItem(
        addonUrl: 'https://addon.test/manifest.json',
      );
      expect(item.contentType, MultimediaContentType.series);
      expect(item.episodes!.map((e) => e.url), [
        'qrs:e1',
        'qrs:e2',
        'qrs:s2e1',
      ]);
      expect(item.addonType, 'other');
      expect(item.addonUrl, 'https://addon.test/manifest.json');
    });

    test('other with no videos stays a movie', () {
      final parsed = read(other(const []));
      expect(parsed.contentType, MultimediaContentType.movie);

      final item = parsed.toMultimediaItem();
      expect(item.contentType, MultimediaContentType.movie);
      expect(item.episodes, isNull);
      expect(item.addonType, 'other');
      expect(item.addonUrl, isNull);
    });

    test('an add-on that takes a name the player uses itself has no name', () {
      final parsed = read(other(const []));
      for (final name in ['Remote', 'local', ' Torrent ', 'UNKNOWN']) {
        expect(
          parsed.toMultimediaItem(addonName: name).provider,
          'Add-on',
          reason: '"$name"',
        );
      }
      expect(
        parsed.toMultimediaItem(addonName: 'Remote Films').provider,
        'Remote Films',
      );
    });

    test('a series is a show before its episodes are listed', () {
      final parsed = read({
        'id': 'tt0944947',
        'type': 'series',
        'name': 'Game of Thrones',
      });
      expect(parsed.contentType, MultimediaContentType.series);
      expect(parsed.toMultimediaItem().addonType, 'series');
    });
  });

  group('imdbId', () {
    test('reads explicit imdb_id from scraper metas', () {
      final parsed = read({
        'id': 'qrs:abc',
        'type': 'other',
        'name': 'Hashira Training',
        'imdb_id': 'tt30395619',
      });
      expect(parsed.imdbId, 'tt30395619');
    });

    test('falls back to tt primary id', () {
      final parsed = read({
        'id': 'tt0111161',
        'type': 'movie',
        'name': 'Shawshank',
      });
      expect(parsed.imdbId, 'tt0111161');
    });

    test('the explicit field wins over the id, whatever key it came in', () {
      for (final key in ['imdb_id', 'imdbId', 'imdb']) {
        expect(
          read({'id': 'tt1111111', 'name': 'N', key: 'TT2222222'}).imdbId,
          'tt2222222',
          reason: key,
        );
      }
    });
  });

  group('a trailer link with a bad escape', () {
    // `queryParameters` throws on `%FF`; the parse must not.
    const bad = 'https://www.youtube.com/watch?v=%FF';

    test(
      'through trailers, trailerStreams and trailer, the meta still parses',
      () {
        for (final extra in <Map<String, Object?>>[
          {
            'trailers': [
              {'source': bad},
            ],
          },
          {
            'trailerStreams': [
              {'ytId': bad},
            ],
          },
          {'trailer': bad},
          {
            'trailers': [bad],
          },
          {'trailer': 'https://www.youtube.com/watch?v=abc&t=%E2%82'},
        ]) {
          final parsed = parseStremioMeta({'meta': meta(extra)});
          expect(parsed, isNotNull, reason: '$extra');
          expect(parsed!.name, 'The Shawshank Redemption');
          expect(parsed.trailers, hasLength(1), reason: '$extra');
        }
      },
    );

    test('keeps the link as the key when its query will not decode', () {
      final parsed = read(meta({'trailer': bad}));
      expect(parsed.trailers.single.key, bad);
    });
  });

  group('fields a screen draws', () {
    test('toMultimediaItem carries the logo and the description', () {
      final item = read(
        meta({
          'logo': 'https://img.invalid/logo.png',
          'description': 'Two imprisoned men bond.',
        }),
      ).toMultimediaItem();
      expect(item.logoUrl, 'https://img.invalid/logo.png');
      expect(item.description, 'Two imprisoned men bond.');
    });

    test('genres come from genres and genre, both', () {
      expect(
        read(
          meta({
            'genre': ['Drama', ' '],
          }),
        ).genres,
        ['Drama'],
      );
      expect(
        read(
          meta({
            'genres': ['Crime'],
            'genre': ['Drama'],
          }),
        ).genres,
        ['Crime', 'Drama'],
      );
      // Cinemeta says the same in both: each once, in the order they came.
      expect(
        read(
          meta({
            'genres': ['Thriller', 'Crime'],
            'genre': ['Crime', 'Thriller ', 'Drama'],
          }),
        ).genres,
        ['Thriller', 'Crime', 'Drama'],
      );
    });

    test('the year field is kept as the add-on wrote it', () {
      expect(read(meta({'year': '2005–2013'})).yearText, '2005–2013');
      expect(read(meta({'year': 2005})).yearText, '2005');
      expect(read(meta({'year': true})).yearText, isNull);
    });

    test("the shape of its picture is kept as the add-on wrote it, a catalog "
        "entry's and a full meta's", () {
      expect(
        StremioMetaPreview.fromJson(meta({'posterShape': 'landscape'}))
            .posterShape,
        'landscape',
      );
      expect(read(meta({'posterShape': 'landscape'})).posterShape, 'landscape');
      expect(read(meta({'posterShape': 'square'})).posterShape, 'square');
      expect(read(meta({})).posterShape, isNull);
      expect(read(meta({'posterShape': true})).posterShape, isNull);
    });
  });

  group('streamRequestType', () {
    test(
      'preserves other/tv so multi-provider bridges get the right /stream',
      () {
        expect(
          read(meta({'type': 'other', 'id': 'qrs:x'})).streamRequestType,
          'other',
        );
        expect(
          read(meta({'type': 'tv', 'id': 'qrs:y'})).streamRequestType,
          'tv',
        );
        expect(
          read(meta({'type': 'movie', 'id': 'tt1'})).streamRequestType,
          'movie',
        );
        expect(
          read(meta({'type': 'series', 'id': 'tt2'})).streamRequestType,
          'series',
        );
      },
    );
  });

  group('StremioVideo.fromJson', () {
    test('accepts season and episode numbers sent as strings', () {
      final parsed = read(
        meta({
          'type': 'series',
          'videos': [
            {
              'id': 'tt0111161:1:2',
              'season': '1',
              'episode': '2',
              'title': 'Two',
            },
            {'id': 'tt0111161:1:1', 'season': 1, 'number': 1, 'name': 3},
          ],
        }),
      );

      expect(parsed.videos.map((v) => v.id), [
        'tt0111161:1:1',
        'tt0111161:1:2',
      ]);
      expect(parsed.videos.first.title, '3');
      expect(parsed.videos.last.season, 1);
      expect(parsed.videos.last.episode, 2);
      expect(parsed.seasons, [1]);
    });

    test('names an episode from its number when the title is unusable', () {
      final parsed = read(
        meta({
          'videos': [
            {'id': 'x', 'episode': '4', 'title': <String>[]},
          ],
        }),
      );

      expect(parsed.videos.single.title, 'Episode 4');
    });

    test('videos with no numbers keep the order they came in', () {
      final parsed = read(
        meta({
          'videos': [
            for (var i = 0; i < 50; i++) {'id': 'v$i'},
          ],
        }),
      );
      expect(parsed.videos.map((v) => v.id), [
        for (var i = 0; i < 50; i++) 'v$i',
      ]);
    });
  });

  group("a catalog entry's preview", () {
    // Trimmed copy of a real meta from a catalog-only add-on's catalog.
    const metaJson = <String, Object?>{
      'imdb_id': 'tt9218128',
      'name': 'Gladiator II',
      'type': 'movie',
      'year': '2024',
      'moviedb_id': 558449,
      'poster': 'https://images.example.com/poster/344681920/s332/img',
      'background': 'https://images.example.com/background/tt9218128/img',
      'id': 'tt9218128',
      'releaseInfo': '2024',
      'genres': ['Action', 'Drama'],
      'imdbRating': '6.5',
    };

    test('maps onto a poster tile with a playable IMDb id', () {
      final preview = StremioMetaPreview.fromJson(metaJson);

      expect(preview.id, 'tt9218128');
      expect(preview.name, 'Gladiator II');
      expect(preview.poster, isNotNull);
      expect(preview.year, 2024);
      expect(preview.imdbId, 'tt9218128');

      final item = preview.toMultimediaItem();
      expect(item.title, 'Gladiator II');
      expect(item.imdbId, 'tt9218128');
      expect(item.source, kStremioItemSource);
      expect(kStremioItemSource, 'addon');
    });

    test('fills the item field for field, as v2 did', () {
      final item = StremioMetaPreview.fromJson(metaJson).toMultimediaItem(
        addonUrl: 'https://addon.test/manifest.json',
        addonName: 'Streaming Catalogs',
      );
      expect(item.url, 'tt9218128');
      expect(item.posterUrl, metaJson['poster']);
      expect(item.bannerUrl, metaJson['background']);
      expect(item.contentType, MultimediaContentType.movie);
      expect(item.provider, 'Streaming Catalogs');
      expect(item.year, 2024);
      expect(item.score, 6.5);
      expect(item.tags, ['Action', 'Drama']);
      expect(item.addonUrl, 'https://addon.test/manifest.json');
      expect(item.addonType, 'movie');

      final bare = StremioMetaPreview.fromJson(const {'id': 'x', 'name': 'N'})
          .toMultimediaItem();
      expect(bare.provider, 'Add-on');
      expect(bare.posterUrl, '');
      expect(bare.tags, isNull);
      expect(bare.score, isNull);
    });

    test('the year field is used strictly between 1800 and 2100', () {
      expect(
        StremioMetaPreview.fromJson(const {
          'id': 'a',
          'name': 'A',
          'year': 1700,
          'releaseInfo': '1999-2004',
        }).year,
        1999,
      );
      expect(
        StremioMetaPreview.fromJson(const {'id': 'a', 'name': 'A'}).year,
        isNull,
      );
    });

    test('imdbId: the id of a tt-prefixed episode id, else null', () {
      expect(
        StremioMetaPreview.fromJson(const {'id': 'tt0944947:1:5', 'name': 'A'})
            .imdbId,
        'tt0944947',
      );
      expect(
        StremioMetaPreview.fromJson(const {'id': 'kitsu:1', 'name': 'A'})
            .imdbId,
        isNull,
      );
    });
  });

  group('a full meta as an item', () {
    test('carries cast, trailers and the TMDB id', () {
      final item = read(
        meta({
          'moviedb_id': 278,
          'cast': [
            {
              'name': 'Tim Robbins',
              'character': 'Andy',
              'photo': 'https://p.example.com/a.jpg',
            },
            {'name': 'tim robbins'},
            {'name': 'Bob Gunton', 'profile_path': '/abc.jpg'},
          ],
          'trailers': [
            {'source': 'https://www.youtube.com/watch?v=K_tLp7T6U1c'},
          ],
          'trailerStreams': [
            {'ytId': 'abc123'},
          ],
          'trailer': 'https://youtu.be/abc123?t=4',
          'videos': [
            {'id': 'tt0111161', 'title': 'Movie'},
          ],
        }),
      ).toMultimediaItem(addonName: 'Cinema');

      expect(item.tmdbId, 278);
      expect(item.cast!.map((a) => a.name), ['Tim Robbins', 'Bob Gunton']);
      expect(item.cast!.first.role, 'Andy');
      expect(item.cast!.first.image, 'https://p.example.com/a.jpg');
      expect(item.cast!.last.role, isNull);
      expect(item.cast!.last.image, '${TmdbConfig.profileSizeUrl}/abc.jpg');
      expect(item.trailers!.map((t) => t.url), [
        'https://www.youtube.com/watch?v=K_tLp7T6U1c',
        'https://www.youtube.com/watch?v=abc123',
      ]);
      expect(item.provider, 'Cinema');
    });

    test('directors and writers come from comma strings and links', () {
      final parsed = read(
        meta({
          'director': 'A One, B Two, A One',
          'writers': ['W One'],
          'links': [
            {'category': 'Writers', 'name': 'W Two'},
            {'category': 'directors', 'name': 'B Two'},
          ],
          'production': 'Studio A, studio a, Studio B',
        }),
      );
      expect(parsed.directors, ['A One', 'B Two']);
      expect(parsed.writers, ['W One', 'W Two']);
      expect(parsed.productionCompanies.map((c) => c.name), [
        'Studio A',
        'Studio B',
      ]);
    });
  });

  // The final review's I2: the directors' and writers' dedupe scanned the
  // list for each name, quadratic in a parse worker that cannot be stopped,
  // and only the videos had a cap. Each list now dedupes with a set, as the
  // cast does, and keeps at most 500.
  group("a meta's lists", () {
    final names = [for (var i = 0; i < 200000; i++) 'Name $i'];

    void fast(Map<String, Object?> extra) {
      final json = {'meta': meta(extra)};
      final used = threadTime(() => expect(parseStremioMeta(json), isNotNull));
      expect(used.inMilliseconds, lessThan(200));
    }

    test('the cap', () {
      expect(kStremioMaxMetaListLength, 500);
    });

    test('200,000 distinct directors and writers parse in well under '
        '200 ms', () {
      fast({'director': names, 'writer': names});
      fast({'directors': names.join(', '), 'writers': names.join(', ')});
    });

    test('200,000 names over 499 distinct ones, which never fill a list, '
        'parse in well under 200 ms', () {
      final repeated = [for (var i = 0; i < 200000; i++) 'Name ${i % 499}'];
      fast({'director': repeated, 'writer': repeated});
      fast({'directors': repeated.join(', '), 'writers': repeated.join(', ')});
    });

    test('200,000 distinct names in links parse in well under 200 ms', () {
      fast({
        'links': [
          for (final (i, name) in names.indexed)
            {
              'category': ['directors', 'writers', 'cast'][i % 3],
              'name': name,
            },
        ],
      });
    });

    test('200,000 distinct cast, companies, trailers and genres parse in '
        'well under 200 ms', () {
      fast({
        'cast': names,
        'productionCompanies': names,
        'trailers': names,
        'genres': names,
      });
    });

    test('each keeps the first 500 it reads', () {
      final many = [for (var i = 0; i < 700; i++) 'Name $i'];
      final parsed = read(
        meta({
          'cast': many,
          'director': many,
          'writers': many.join(', '),
          'productionCompanies': many,
          'trailers': [for (final name in many) 'key-$name'],
          'genres': many,
        }),
      );
      expect(parsed.cast, many.take(500));
      expect(parsed.castMembers, hasLength(500));
      expect(parsed.directors, many.take(500));
      expect(parsed.writers, many.take(500));
      expect(parsed.productionCompanies.map((c) => c.name), many.take(500));
      expect(parsed.trailers.map((t) => t.key), [
        for (final name in many.take(500)) 'key-$name',
      ]);
      expect(parsed.genres, many.take(500));
    });

    test('a list filled from two places stops at 500 in all', () {
      final parsed = read(
        meta({
          'director': [for (var i = 0; i < 400; i++) 'D $i'],
          'cast': [for (var i = 0; i < 400; i++) 'C $i'],
          'genres': [for (var i = 0; i < 400; i++) 'G $i'],
          'genre': [for (var i = 0; i < 400; i++) 'H $i'],
          'links': [
            for (var i = 0; i < 200; i++)
              {'category': 'directors', 'name': 'L $i'},
            for (var i = 0; i < 200; i++) {'category': 'cast', 'name': 'K $i'},
          ],
        }),
      );
      expect(parsed.directors, hasLength(500));
      expect(parsed.directors.last, 'L 99');
      expect(parsed.cast, hasLength(500));
      expect(parsed.cast.last, 'K 99');
      expect(parsed.genres, hasLength(500));
      expect(parsed.genres.last, 'H 99');
    });

    test('only the first 500 links are read', () {
      final parsed = read(
        meta({
          'links': [
            for (var i = 0; i < 500; i++) {'category': 'cast', 'name': 'C $i'},
            {'category': 'directors', 'name': 'Late'},
            {'category': 'cast', 'name': 'Late cast'},
          ],
        }),
      );
      expect(parsed.directors, isEmpty);
      expect(parsed.cast, hasLength(500));
      expect(parsed.cast, isNot(contains('Late cast')));
    });

    test('repeats are still dropped as before: exact names for directors '
        'and writers, from their lists, strings and links alike', () {
      final parsed = read(
        meta({
          'director': ['A', 'B', 'A', ' A ', 'a'],
          'writer': 'W, W , V',
          'links': [
            {'category': 'directors', 'name': 'B'},
            {'category': 'directors', 'name': 'C'},
            {'category': 'directors', 'name': 'C'},
            {'category': 'writers', 'name': 'V'},
            {'category': 'writers', 'name': 'U'},
          ],
        }),
      );
      expect(parsed.directors, ['A', 'B', 'a', 'C']);
      expect(parsed.writers, ['W', 'V', 'U']);
    });
  });

  // Ruling 2G-4, as Ruling 2G-33 amends it: tolerance keeps more of what
  // add-ons send, never unbounded text.
  group('text caps at parse', () {
    test('the caps', () {
      expect(kStremioMaxMetaNameLength, 512);
      expect(kStremioMaxMetaDescriptionLength, 16384);
    });

    test("a meta's name is cut to 512 and its description to 16,384", () {
      final full = parseStremioMeta({
        'meta': meta({'name': 'n' * 600, 'description': 'd' * 20000}),
      })!;
      expect(full.name, 'n' * 512);
      expect(full.description, 'd' * 16384);
    });

    test("a catalog entry's name and description are cut the same", () {
      final items = parseStremioCatalog({
        'metas': [
          {'id': 'tt1', 'name': 'n' * 600, 'description': 'd' * 20000},
        ],
      })!;
      expect(items.single.name, 'n' * 512);
      expect(items.single.description, 'd' * 16384);
    });

    test('text at its cap, or under it, is kept as it is', () {
      final preview = StremioMetaPreview.fromJson({
        'id': 'tt1',
        'name': 'n' * 512,
        'description': 'A short one.',
      });
      expect(preview.name, 'n' * 512);
      expect(preview.description, 'A short one.');
    });

    test('a cut never splits a surrogate pair: one that the cap would split '
        'is left out whole', () {
      final preview = StremioMetaPreview.fromJson({
        'id': 'tt1',
        'name': '${'a' * 511}😀',
        'description': '${'d' * 16383}😀',
      });
      expect(preview.name, 'a' * 511);
      expect(preview.description, 'd' * 16383);
    });
  });

  // The final review's Recommendation 3: each pattern here that reads add-on
  // text, fed 100,000 characters of its worst input, in well under 200 ms.
  // Neither field is capped: each pattern is linear in it.
  group('every pattern over a meta\'s text stays fast on 100,000 characters '
      'of its worst input', () {
    void fast(Object? Function() read) =>
        expect(threadTime(read).inMilliseconds, lessThan(200));

    test('the year from releaseInfo: runs of three digits, over and over', () {
      final info = '123 ' * 25000;
      final preview = StremioMetaPreview.fromJson({
        'id': 'tt1',
        'name': 'x',
        'releaseInfo': info,
      });
      expect(info.length, 100000);
      fast(() => expect(preview.year, isNull));
    });

    test('the IMDb id from imdb_id: "tt" and four digits, over and over', () {
      final explicit = 'tt1234' * 16667;
      final preview = StremioMetaPreview.fromJson({
        'id': 'qrs:1',
        'name': 'x',
        'imdb_id': explicit,
      });
      expect(explicit.length, greaterThanOrEqualTo(100000));
      fast(() => preview.imdbId);
    });
  });

  group('parseStremioCatalog and parseStremioMeta', () {
    test('a catalog answer is a map with a metas list, else absent', () {
      expect(parseStremioCatalog(null), isNull);
      expect(parseStremioCatalog(const ['x']), isNull);
      expect(parseStremioCatalog(const {'metas': 'x'}), isNull);
      expect(
        parseStremioCatalog(const <String, Object?>{'other': <Object?>[]}),
        isNull,
      );
      expect(
        parseStremioCatalog(const <String, Object?>{'metas': <Object?>[]}),
        isEmpty,
      );
    });

    test('keeps entries with an id and a name, skips the rest alone', () {
      final out = parseStremioCatalog({
        'metas': [
          'junk',
          {'id': 'tt1', 'name': 'One'},
          {'id': 'tt2'},
          {'name': 'No id'},
          {'id': 3, 'name': 4},
        ],
      })!;
      expect(out.map((m) => m.id), ['tt1', '3']);
      expect(out.last.name, '4');
    });

    test('a catalog of 6,000 items keeps 5,000', () {
      final out = parseStremioCatalog({
        'metas': [
          for (var i = 0; i < 6000; i++) {'id': 'tt$i', 'name': 'Item $i'},
        ],
      })!;
      expect(out, hasLength(kStremioMaxCatalogItems));
      expect(out.first.id, 'tt0');
      expect(out.last.id, 'tt4999');
    });

    test('a page counts every entry the add-on sent, those left out too', () {
      expect(parseStremioCatalogPage(null), isNull);
      expect(parseStremioCatalogPage(const {'metas': 'x'}), isNull);

      final empty = parseStremioCatalogPage(const <String, Object?>{
        'metas': <Object?>[],
      })!;
      expect(empty.items, isEmpty);
      expect(empty.sent, 0);

      final junk = parseStremioCatalogPage({
        'metas': [
          'junk',
          {'id': 'tt1', 'name': 'One'},
          {'id': 'tt2'},
          {'name': 'No id'},
          {'id': 3, 'name': 4},
        ],
      })!;
      expect(junk.items.map((m) => m.id), ['tt1', '3']);
      expect(junk.sent, 5);

      final long = parseStremioCatalogPage({
        'metas': [
          for (var i = 0; i < 6000; i++) {'id': 'tt$i', 'name': 'Item $i'},
        ],
      })!;
      expect(long.items, hasLength(kStremioMaxCatalogItems));
      expect(long.sent, 6000);
    });

    test('a meta answer is a map with a meta map, else absent', () {
      expect(parseStremioMeta(null), isNull);
      expect(parseStremioMeta(const ['x']), isNull);
      expect(parseStremioMeta(const {'meta': 'x'}), isNull);
      expect(
        parseStremioMeta(const <String, Object?>{'metas': <String, Object?>{}}),
        isNull,
      );
      expect(
        parseStremioMeta(const {
          'meta': {'id': 'tt1', 'name': 'One'},
        })!.name,
        'One',
      );
    });

    test('a meta of 25,000 videos keeps 20,000', () {
      final parsed = parseStremioMeta({
        'meta': {
          'id': 'tt1',
          'type': 'series',
          'name': 'Long',
          'videos': [
            for (var i = 0; i < 25000; i++)
              {'id': 'v$i', 'season': 1, 'episode': i + 1},
          ],
        },
      })!;
      expect(parsed.videos, hasLength(kStremioMaxVideos));
      expect(parsed.videos.last.id, 'v${kStremioMaxVideos - 1}');
    });
  });
}
