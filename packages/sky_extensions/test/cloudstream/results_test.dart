// The CloudStream result parsers, which run in the engine client's worker
// (plan 2F-3, Ruling 2F-9).
import 'dart:isolate';

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_extensions/sky_extensions.dart';

Map<String, dynamic> _item(int i) => {
  'name': 'Item $i',
  'url': 'https://site.test/$i',
  'type': 'Movie',
  'posterUrl': 'https://img.test/$i.jpg',
};

void main() {
  test('the caps are the ruling\'s', () {
    expect(kCloudStreamMaxItems, 5000);
    expect(kCloudStreamMaxStreams, 200);
    expect(kCloudStreamMaxEpisodes, 20000);
  });

  group('items', () {
    test('maps a search answer and its hasNext', () {
      final out = parseCloudStreamItems({
        'items': [
          _item(1),
          {'name': 'No type', 'url': 'u2'},
        ],
        'hasNext': true,
      });
      expect(out.hasNext, isTrue);
      expect(out.items.map((i) => i.title), ['Item 1', 'No type']);
      expect(out.items.first.contentType, MultimediaContentType.movie);
      expect(out.items.last.contentType, MultimediaContentType.other);
      expect(out.items.first.provider, isNull);
    });

    test('6,000 items give 5,000', () {
      final out = parseCloudStreamItems({
        'items': [for (var i = 0; i < 6000; i++) _item(i)],
      });
      expect(out.items, hasLength(5000));
      expect(out.hasNext, isFalse);
      expect(out.items.last.title, 'Item 4999');
    });

    test('an entry with no address is left out, an answer with no list '
        'has none', () {
      expect(
        parseCloudStreamItems({
          'items': [
            {'name': 'x'},
            _item(1),
          ],
        }).items,
        hasLength(1),
      );
      expect(parseCloudStreamItems(const {}).items, isEmpty);
    });

    test('home keeps its sections apart, in order, dropping a failed or '
        'an empty one', () {
      final home = parseCloudStreamHome({
        'sections': [
          {
            'name': 'A',
            'items': [_item(1)],
          },
          {
            'name': 'B',
            'error': 'boom',
            'items': [_item(2)],
          },
          {'name': 'C', 'items': <Object>[]},
        ],
      });
      expect(home.sections.map((s) => s.name), ['A']);
      expect(home.sections.single.items.single.title, 'Item 1');
      expect(home.sections.single.items.single.provider, isNull);
      expect(home.error, 'boom');
    });

    test("home's error is its first failed section's, and none without "
        'one', () {
      String? errorOf(List<Object?> sections) =>
          parseCloudStreamHome({'sections': sections}).error;

      expect(
        errorOf([
          {'name': 'A', 'items': <Object>[]},
          {'name': 'B', 'error': 'first'},
          {'name': 'C', 'error': 'second'},
        ]),
        'first',
      );
      expect(errorOf(const []), isNull);
      expect(
        errorOf([
          {'name': 'A', 'items': <Object>[]},
        ]),
        isNull,
        reason: 'empty is no failure',
      );
      expect(
        errorOf([
          {'name': 'A', 'error': 5},
        ]),
        '5',
        reason: 'a failure all the same',
      );
    });

    test('a null-section answer gives its sections, named, in order', () {
      final home = parseCloudStreamHome({
        'sections': [
          {
            'name': 'Trending',
            'items': [_item(1)],
          },
          {
            'name': 'New',
            'items': [_item(2), _item(3)],
          },
        ],
      });
      expect(home.sections.map((s) => s.name), ['Trending', 'New']);
      expect(home.sections.map((s) => s.items.length), [1, 2]);
    });

    test("a home section's pictures are wide when the engine says a plain "
        'true, and never otherwise', () {
      bool wide(Map<String, Object?> said) => parseCloudStreamHome({
        'sections': [
          {
            'name': 'A',
            'items': [_item(1)],
            ...said,
          },
        ],
      }).sections.single.widePictures;

      expect(wide({'horizontalImages': true}), isTrue);
      expect(wide({'horizontalImages': false}), isFalse);
      expect(wide(const {}), isFalse, reason: 'an older engine says nothing');
      for (final nonsense in [null, 'true', 1, <Object>[]]) {
        expect(
          wide({'horizontalImages': nonsense}),
          isFalse,
          reason: '$nonsense',
        );
      }
    });

    test('a home section goes on when the engine says a plain true, and never '
        'otherwise', () {
      bool goesOn(Map<String, Object?> said) => parseCloudStreamHome({
        'sections': [
          {
            'name': 'A',
            'items': [_item(1)],
            ...said,
          },
        ],
      }).sections.single.hasNext;

      expect(goesOn({'hasNext': true}), isTrue);
      for (final other in [false, null, 'true', 1]) {
        expect(goesOn({'hasNext': other}), isFalse, reason: '$other');
      }
      expect(goesOn(const {}), isFalse, reason: 'an older engine says nothing');
    });

    test('each home section is capped at 5,000', () {
      final home = parseCloudStreamHome({
        'sections': [
          for (final n in ['A', 'B'])
            {
              'name': n,
              'items': [for (var i = 0; i < 6000; i++) _item(i)],
            },
        ],
      });
      expect(home.sections.map((s) => s.items.length), [5000, 5000]);
    });

    test('a home section is equal by its name, its items in order, whether its '
        'pictures are wide and whether it goes on, a home part by its request '
        "and its sections in order; a part's toString names its request and "
        'its sections by name and count, no address', () {
      MultimediaItem item(int i) => MultimediaItem(
        title: 'Item $i',
        url: 'https://site.test/$i',
        posterUrl: 'https://img.test/$i.jpg',
      );
      CloudStreamHomeSection section(
        String name,
        List<int> items, {
        bool wide = false,
        bool more = false,
      }) => CloudStreamHomeSection(
        name,
        [for (final i in items) item(i)],
        widePictures: wide,
        hasNext: more,
      );
      CloudStreamHomePart part(int request, List<CloudStreamHomeSection> s) =>
          CloudStreamHomePart(request, s);

      final popular = section('Popular', [1, 2]);
      expect(section('Popular', [1, 2]), isNot(same(popular)));
      expect(section('Popular', [1, 2]), popular);
      expect(section('Popular', [1, 2]).hashCode, popular.hashCode);
      for (final other in [
        section('Hot', [1, 2]),
        section('Popular', [2, 1]),
        section('Popular', [1]),
        section('Popular', [1, 3]),
        section('Popular', [1, 2], wide: true),
        section('Popular', [1, 2], more: true),
      ]) {
        expect(other, isNot(popular), reason: '$other');
      }
      final more = section('Popular', [1, 2], more: true);
      expect(section('Popular', [1, 2], more: true), more);
      expect(section('Popular', [1, 2], more: true).hashCode, more.hashCode);
      expect(more.hashCode, isNot(popular.hashCode));
      final wide = section('Popular', [1, 2], wide: true);
      expect(section('Popular', [1, 2], wide: true), wide);
      expect(section('Popular', [1, 2], wide: true).hashCode, wide.hashCode);
      expect(wide.hashCode, isNot(popular.hashCode));

      final whole = part(2, [
        popular,
        section('New', [3]),
      ]);
      final again = part(2, [
        section('Popular', [1, 2]),
        section('New', [3]),
      ]);
      expect(again, isNot(same(whole)));
      expect(again, whole);
      expect(again.hashCode, whole.hashCode);
      for (final other in [
        part(3, whole.sections),
        part(2, [
          section('Popular (2)', [1, 2]),
          section('New', [3]),
        ]),
        part(2, [
          section('Popular', [2, 1]),
          section('New', [3]),
        ]),
        part(2, [
          section('New', [3]),
          popular,
        ]),
        part(2, [popular]),
      ]) {
        expect(other, isNot(whole), reason: '$other');
      }

      // No title's address or art, and an address in a name cut to its host.
      expect('$whole', 'CloudStreamHomePart(2, [Popular (2), New (1)])');
      expect('${part(2, [more])}', 'CloudStreamHomePart(2, [Popular (2+)])');
      final named = part(4, [
        section('See https://q.test/list?key=k3y', [1, 2]),
        section('New', [3]),
      ]);
      expect(
        '$named',
        'CloudStreamHomePart(4, [See https://q.test/… (2), New (1)])',
      );
      expect('${part(0, const [])}', 'CloudStreamHomePart(0, [])');
    });
  });

  group('details', () {
    test("a title of CloudStream's type for adults says so, as a film", () {
      for (final (type, isAdult) in [('NSFW', true), ('Movie', false)]) {
        final item = parseCloudStreamDetails({
          'name': 'One',
          'type': type,
          'url': 'u',
          'recommendations': [
            {..._item(1), 'type': type},
          ],
        });
        expect(item.isAdult, isAdult, reason: type);
        expect(item.contentType, MultimediaContentType.movie);
        expect(item.recommendations!.single.isAdult, isAdult);
      }
    });

    test('25,000 episodes give 20,000', () {
      final item = parseCloudStreamDetails({
        'name': 'Show',
        'type': 'TvSeries',
        'url': 'u',
        'episodes': [
          for (var i = 0; i < 25000; i++) {'data': 'e$i', 'episode': i + 1},
        ],
      });
      expect(item.episodes, hasLength(20000));
    });

    test('an entry without a number gets its place among those of its kind, '
        'as in CloudStream, and says that it is only that', () {
      Map<String, Object?> entry(String data, [String? dub, int? number]) => {
        'data': data,
        'dub': ?dub,
        'episode': ?number,
      };
      final item = parseCloudStreamDetails({
        'name': 'Show',
        'type': 'Anime',
        'url': 'u',
        // The engine hands the kinds over as one list.
        'episodes': [
          entry('s1', 'Subbed'),
          entry('s2', 'Subbed'),
          entry('s7', 'Subbed', 7),
          entry('s8', 'Subbed'),
          entry('d1', 'Dubbed'),
          entry('d2', 'Dubbed'),
          entry('n1'),
        ],
      });
      expect(
        [
          for (final episode in item.episodes!)
            (episode.dubStatus, episode.episode, episode.numberIsPlace),
        ],
        unorderedEquals([
          (DubStatus.subbed, 1, true),
          (DubStatus.subbed, 2, true),
          (DubStatus.subbed, 7, false),
          (DubStatus.subbed, 4, true),
          (DubStatus.dubbed, 1, true),
          (DubStatus.dubbed, 2, true),
          (DubStatus.none, 1, true),
        ]),
      );
    });

    test('an entry without a number has the one v2 gave it, its place in the '
        'whole list, unless another of its season and kind has that one', () {
      Map<String, Object?> entry(
        String data, {
        String? dub,
        int? season,
        int? number,
      }) => {
        'data': data,
        'name': data,
        'dub': ?dub,
        'season': ?season,
        'episode': ?number,
      };
      final item = parseCloudStreamDetails({
        'name': 'Show',
        'type': 'Anime',
        'url': 'u',
        'episodes': [
          entry('sub', dub: 'Subbed'),
          entry('sub 2', dub: 'Subbed'),
          entry('dub', dub: 'Dubbed'),
          entry('dub 2', dub: 'Dubbed'),
          // The fifth of the list, beside an episode 5 of its kind.
          entry('special'),
          entry('five', number: 5),
          entry('dub five', dub: 'Dubbed', number: 5),
          entry('of season 2', season: 2),
        ],
      });
      expect(
        {
          for (final episode in item.episodes!)
            episode.name: (episode.episode, episode.v2Number),
        },
        {
          'sub': (1, 1),
          'sub 2': (2, 2),
          'dub': (1, 3),
          'dub 2': (2, 4),
          'special': (1, null),
          'five': (5, null),
          'dub five': (5, null),
          'of season 2': (3, 8),
        },
      );
    });

    test('an entry without a name is named by its own number, and never by '
        'its place, so it stays the same one when the list grows', () {
      List<Episode> read(List<Map<String, Object?>> entries) =>
          parseCloudStreamDetails({
            'name': 'Show',
            'type': 'TvSeries',
            'url': 'u',
            'episodes': entries,
          }).episodes!;
      final sunday = {'data': 'sunday'};
      expect(
        [
          for (final episode in read([
            {'data': 'e3', 'episode': 3},
            {'data': 'e4', 'episode': 4, 'name': '  '},
            {'data': 'named', 'name': 'Fish &amp; chips'},
            sunday,
          ]))
            (episode.episode, episode.name),
        ],
        [(3, 'Episode 3'), (3, 'Fish & chips'), (4, 'Episode 4'), (4, '')],
      );
      // The newest on top, the day after.
      final before = read([sunday]).single;
      final after = read([
        {'data': 'monday'},
        sunday,
      ]).last;
      expect((before.episode, after.episode), (1, 2));
      expect((after.name, after.url), (before.name, before.url));
    });

    test('a recommendation whose apiName is no text is compared as v2 '
        'did, and left out', () {
      final parsed = parseCloudStreamDetails({
        'name': 'Show',
        'recommendations': [
          {'name': 'Odd', 'url': 'r1', 'apiName': 5},
          {'name': 'Mine', 'url': 'r2', 'apiName': 'P'},
        ],
      });
      final item = finishCloudStreamDetails(
        parsed,
        url: 'u',
        packageName: 'cs3:a/b/P',
        providerName: 'P',
      );
      expect(item.recommendations!.map((r) => r.title), ['Mine']);
    });

    test('recommendations are capped at 5,000', () {
      final item = parseCloudStreamDetails({
        'name': 'Show',
        'recommendations': [
          for (var i = 0; i < 6000; i++) {'name': 'R$i', 'url': 'r$i'},
        ],
      });
      expect(item.recommendations, hasLength(5000));
    });

    test('finishing gives the asked address, the provider and the '
        'provider\'s own recommendations', () {
      final parsed = parseCloudStreamDetails({
        'name': 'Show',
        'url': 'echoed',
        'recommendations': [
          {'name': 'Mine', 'url': 'r1', 'apiName': 'P'},
          {'name': 'Other', 'url': 'r2', 'apiName': 'Q'},
        ],
      });
      final item = finishCloudStreamDetails(
        parsed,
        url: 'asked',
        packageName: 'cs3:a/b/P',
        providerName: 'P',
      );
      expect(item.url, 'asked');
      expect(item.provider, 'cs3:a/b/P');
      expect(item.recommendations!.map((r) => r.title), ['Mine']);
      expect(item.recommendations!.single.provider, 'cs3:a/b/P');
    });
  });

  group('links', () {
    Map<String, dynamic> link(int i) => {
      'name': 'S$i',
      'url': 'https://cdn.test/$i.mp4',
      'type': 'VIDEO',
      'quality': 720,
    };

    test('300 links give 200', () {
      final out = parseCloudStreamLinks({
        'links': [for (var i = 0; i < 300; i++) link(i)],
      });
      expect(out.streams, hasLength(200));
      expect(out.screenTookPlay, isFalse);
      expect(out.partialError, isNull);
    });

    test('no links with fullScreen means the screen took Play', () {
      final out = parseCloudStreamLinks({
        'links': <Object>[],
        'fullScreen': true,
      });
      expect(out.screenTookPlay, isTrue);
      expect(out.streams, isEmpty);
      expect(
        parseCloudStreamLinks({
          'links': [link(1)],
          'fullScreen': true,
        }).screenTookPlay,
        isFalse,
      );
    });

    test('a link with no address is left out and the answer says so', () {
      final out = parseCloudStreamLinks({
        'links': [
          {'name': 'broken'},
          link(1),
        ],
      });
      expect(out.streams, hasLength(1));
      expect(out.partialError, isNotNull);
      expect(out.partialError, isNot(contains('broken')));
    });

    test('a link keeps its type and its interceptor handle', () {
      final out = parseCloudStreamLinks({
        'links': [
          {'url': 'https://a/m', 'type': 'DASH', 'interceptor': 'cs3:42'},
          {'url': 'https://a/p', 'type': 'M3U8'},
          {'url': 'https://a/f', 'type': 'VIDEO'},
          {'url': 'magnet:?xt=urn:btih:abc', 'type': 'MAGNET'},
          {'url': 'https://a/q'},
        ],
      });
      expect(out.streams.map((s) => s.mediaType), [
        'dash',
        'hls',
        'progressive',
        null,
        null,
      ]);
      expect(out.streams.map((s) => s.interceptorHandle), [
        'cs3:42',
        null,
        null,
        null,
        null,
      ]);
      final finished = out.toLinks(providerName: 'P').streams.first;
      expect(finished.mediaType, 'dash');
      expect(finished.interceptorHandle, 'cs3:42');
    });

    test('a protected link says which protection it has', () {
      const widevine = 'edef8ba9-79d6-4ace-a3c8-27dcd51d21ed';
      const playready = '9a04f079-9840-4286-ab92-e65be0885f95';
      const clearKey = 'e2719d58-a985-b3c9-781a-b030af78d30e';
      for (final (uuid, kind) in [
        (widevine, DrmKind.widevine),
        (widevine.toUpperCase(), DrmKind.widevine),
        (playready, DrmKind.playready),
        (playready.toUpperCase(), DrmKind.playready),
        (clearKey, DrmKind.clearKey),
        (clearKey.toUpperCase(), DrmKind.clearKey),
        // One that nobody here knows, and none at all.
        ('94ce86fb-07ff-4f43-adb8-93d2fa968ca2', null),
        ('', null),
        (7, null),
        (null, null),
      ]) {
        final out = parseCloudStreamLinks({
          'links': [
            {
              ...link(1),
              'drm': {'uuid': uuid, 'licenseUrl': 'https://l.test/get'},
            },
          ],
        });
        expect(out.streams.single.drmKind, kind, reason: '$uuid');
        expect(out.streams.single.licenseUrl, 'https://l.test/get');
        expect(out.toLinks(providerName: 'P').streams.single.drmKind, kind);
      }
      final plain = parseCloudStreamLinks({
        'links': [link(1)],
      });
      expect(plain.streams.single.drmKind, isNull);
    });

    test('subtitles are capped at 200', () {
      final out = parseCloudStreamLinks({
        'links': [link(1)],
        'subtitles': [
          for (var i = 0; i < 300; i++) {'url': 'https://s.test/$i.vtt'},
        ],
      });
      expect(out.subtitles, hasLength(200));
    });

    test('subtitles wait for the proxy, and finish into links', () {
      final out = parseCloudStreamLinks({
        'links': [link(1)],
        'subtitles': [
          {'url': 'https://s.test/a.vtt', 'lang': 'English'},
          {
            'url': 'https://s.test/b.vtt',
            'headers': {'Cookie': 'c=1'},
          },
        ],
      });
      expect(out.subtitles, hasLength(2));
      expect(out.subtitles[0].headers, isNull);
      expect(out.subtitles[1].headers, {'Cookie': 'c=1'});
      expect(out.subtitles[1].lang, 'Unknown');
      final links = out.toLinks(
        providerName: 'P',
        subtitles: [SubtitleFile(url: 'x', label: 'L', lang: 'en')],
      );
      expect(links.streams.single.providerName, 'P');
      expect(links.streams.single.subtitles!.single.url, 'x');
      expect(links.screenTookPlay, isFalse);
    });
  });

  test('a parser runs in the isolate that calls it, which a worker '
      'check can read', () async {
    debugCloudStreamParsedOn = null;
    final name = await Isolate.run(() {
      parseCloudStreamItems({
        'items': [_item(1)],
      });
      return debugCloudStreamParsedOn;
    }, debugName: 'cs3-worker-check');
    expect(name, 'cs3-worker-check');
    expect(debugCloudStreamParsedOn, isNull);
  });
}
