// What the page of an anime that isn't linked to TMDB shows (plan 4D, 4D-R4
// and 4D-R12; Task 4D-1): in AniList's details its characters, studios,
// trailer, country, end, next airing and streaming episodes, and the episode a
// streaming title names; and ani.zip's episodes, and how many there are. The
// reads are pure, over JSON written here, of made-up titles, in the shape
// AniList and ani.zip answer. The client's call goes over a scripted adapter,
// and whole titles come from AniList's stand-in on the loopback.
import 'dart:async';

import 'package:dio/dio.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show LogLevel;
import 'package:sky_data/sky_data.dart'
    show
        AniListCharacter,
        AniListClient,
        AniListDetails,
        AniListEndpoints,
        AniListNotFound,
        AniListOffline,
        AniListRateLimited,
        AniListRefused,
        AniListSection,
        AniListStreamingEpisode,
        AniListTitleLanguage,
        AniListUnreadable,
        AniZipEpisode,
        AniZipMapping,
        MetadataCancelled,
        aniListEpisodeOf,
        numberOfEpisodes;
// The package's inside names: the reads of an answer, and the weight rule.
import 'package:sky_data/src/metadata/anilist/anilist_models.dart'
    show readAniListDetails, readAniZipEpisodes;
import 'package:sky_data/src/metadata/bounded_memo.dart'
    show listWeight, objectWeight, stringWeight;
import 'package:sky_net/sky_net.dart' show SkyNetExtra;
import 'package:sky_test/sky_test.dart'
    show AniListStandIn, ScriptedAdapter, ScriptedAnswer;

import '../support/metadata_rig.dart';

typedef _Json = Map<String, Object?>;

/// A character of a title, as `characters.edges` gives one.
_Json _edge(
  int n, {
  Object? role = 'MAIN',
  _Json node = const {},
  Object? voices = const [
    {
      'name': {'full': 'Voice 1'},
      'image': {'large': 'https://art.test/voice/1.png'},
    },
  ],
}) => {
  'role': role,
  'node': {
    'name': {'full': 'Character $n'},
    'image': {'large': 'https://art.test/character/$n.png'},
    ...node,
  },
  'voiceActors': voices,
};

/// What is read of [_edge].
AniListCharacter _character(int n, {String? role = 'MAIN'}) => AniListCharacter(
  name: 'Character $n',
  imageUrl: 'https://art.test/character/$n.png',
  role: role,
  voiceName: 'Voice 1',
  voiceImageUrl: 'https://art.test/voice/1.png',
);

/// A title's `Media` with what its page shows: [changes] replace fields, and
/// those in [drop] are left out.
_Json _media({_Json changes = const {}, Set<String> drop = const {}}) => {
  for (final MapEntry(:key, :value) in <String, Object?>{
    'id': 1,
    'title': {'romaji': 'Sutandoin 1', 'english': null, 'native': null},
    'description': 'A made-up anime.',
    'episodes': 12,
    'startDate': {'year': 2026, 'month': 10, 'day': 2},
    'endDate': {'year': 2026, 'month': 12, 'day': 18},
    'countryOfOrigin': 'JP',
    'studios': {
      'nodes': [
        {'name': 'Studio One'},
        {'name': 'Studio Two'},
      ],
    },
    'trailer': {'id': 'made-up-key', 'site': 'youtube'},
    'nextAiringEpisode': {'airingAt': 1800000000, 'episode': 7},
    'characters': {
      'edges': [_edge(1), _edge(2, role: 'SUPPORTING')],
    },
    'streamingEpisodes': [
      {
        'title': 'Episode 2 - The Harbor',
        'thumbnail': 'https://art.test/still/2.jpg',
      },
      {'title': 'Episode 1', 'thumbnail': null},
    ],
    ...changes,
  }.entries)
    if (!drop.contains(key)) key: value,
};

/// The details read of [media].
AniListDetails _read(_Json media) => readAniListDetails({
  'data': {'Media': media},
})!;

/// Every field of [details] a title's page adds, by its name.
Map<String, Object?> _fieldsOf(AniListDetails details) => {
  'nextEpisode': details.nextEpisode,
  'nextAiringAt': details.nextAiringAt,
  'startDate': details.startDate,
  'endDate': details.endDate,
  'country': details.country,
  'studios': details.studios,
  'trailerKey': details.trailerKey,
  'characters': details.characters,
  'streamingEpisodes': details.streamingEpisodes,
};

/// What a field is when AniList says nothing: null, or none in a list.
Matcher _nothing(String field) => switch (field) {
  'studios' || 'characters' || 'streamingEpisodes' => isEmpty,
  _ => isNull,
};

/// An episode of ani.zip's, as `episodes` gives one: [changes] replace
/// fields, and those in [drop] are left out.
_Json _entry(int n, {_Json changes = const {}, Set<String> drop = const {}}) =>
    {
      for (final MapEntry(:key, :value) in <String, Object?>{
        'tvdbShowId': 1,
        'seasonNumber': 1,
        'episodeNumber': n,
        'title': {'en': 'The Harbor $n', 'x-jat': 'Minato $n', 'ja': '港$n'},
        'airDate': '2026-10-02',
        'airDateUtc': '2026-10-01T15:30:00Z',
        'airdate': '2026-10-03',
        'runtime': 25,
        'length': 24,
        'overview': 'What happens in $n.',
        'summary': 'In short, $n.',
        'image': 'https://art.test/episode/$n.jpg',
        'episode': '$n',
        'rating': '7.54',
        ...changes,
      }.entries)
        if (!drop.contains(key)) key: value,
    };

/// What is read of [_entry].
AniZipEpisode _episode(int n, {bool special = false}) => AniZipEpisode(
  number: n,
  special: special,
  nameEnglish: 'The Harbor $n',
  nameRomaji: 'Minato $n',
  nameNative: '港$n',
  imageUrl: 'https://art.test/episode/$n.jpg',
  overview: 'What happens in $n.',
  rating: 7.54,
  airDate: DateTime.utc(2026, 10),
  runtimeMinutes: 25,
);

/// ani.zip's answer with [episodes], beside its mappings.
_Json _answer(Object? episodes) => {
  'titles': {'en': 'Made-up'},
  'episodes': episodes,
  'episodeCount': 12,
  'mappings': {'anilist_id': 1, 'themoviedb_id': 5001},
};

/// The one episode read of [changes] to an entry.
AniZipEpisode _one({_Json changes = const {}, Set<String> drop = const {}}) =>
    readAniZipEpisodes(_answer({'1': _entry(1, changes: changes, drop: drop)}))
        .single;

/// A client over the app's HTTP client, whose network is a scripted adapter,
/// whose cache is a recording store, whose clearance is a recording hook, and
/// whose log keeps its lines. Its gaps are the client's own.
final class _Rig {
  final ScriptedAdapter adapter = ScriptedAdapter();
  final RecordingHttpCacheStore store = RecordingHttpCacheStore();
  final RecordingClearanceHook hook = RecordingClearanceHook();
  final RecordingLog log = RecordingLog();
  late final Dio dio = metadataDio(cache: store, adapter: adapter, hook: hook);
  late final AniListClient client = AniListClient(
    dio: () => dio,
    log: log.call,
  );

  /// Queues [body] as a 200.
  void answer(Object body) => adapter.enqueue(ScriptedAnswer.json(body));

  /// Queues an answer of [status].
  void refuse(int status, {Map<String, List<String>> headers = const {}}) =>
      adapter.enqueue(
        ScriptedAnswer.json(
          {'error': 'A made-up failure.'},
          status: status,
          headers: headers,
        ),
      );
}

/// What [call] came to under fake time, given time for a gap and for sky_net's
/// retries.
Object? _settled(FakeAsync async, Future<Object?> Function() call) =>
    settle(async, call, time: const Duration(seconds: 5));

void main() {
  setUp(holdToLoopback);

  group("AniList's details", () {
    test('read the characters with their voices, the studios, the trailer, the '
        'country, the end, the next airing and the streaming episodes', () {
      final details = _read(_media());
      expect(
        details,
        AniListDetails(
          id: 1,
          titleRomaji: 'Sutandoin 1',
          startYear: 2026,
          description: 'A made-up anime.',
          episodes: 12,
          nextEpisode: 7,
          nextAiringAt: DateTime.utc(2027, 1, 15, 8),
          startDate: DateTime.utc(2026, 10, 2),
          endDate: DateTime.utc(2026, 12, 18),
          country: 'JP',
          studios: const ['Studio One', 'Studio Two'],
          trailerKey: 'made-up-key',
          characters: [
            _character(1),
            _character(2, role: 'SUPPORTING'),
          ],
          streamingEpisodes: const [
            AniListStreamingEpisode(
              title: 'Episode 2 - The Harbor',
              thumbnailUrl: 'https://art.test/still/2.jpg',
            ),
            AniListStreamingEpisode(title: 'Episode 1'),
          ],
        ),
      );
      expect(details.nextAiringAt!.isUtc, isTrue);
      expect(details.originalLanguage, 'ja');
      for (final list in <List<Object?>>[
        details.studios,
        details.characters,
        details.streamingEpisodes,
      ]) {
        expect(list.clear, throwsUnsupportedError);
      }
    });

    test(
      'of a title with none of them are what they were, and weigh no more',
      () {
        const names = {
          'endDate',
          'countryOfOrigin',
          'studios',
          'trailer',
          'nextAiringEpisode',
          'characters',
          'streamingEpisodes',
        };
        const bare = AniListDetails(
          id: 1,
          titleRomaji: 'Sutandoin 1',
          description: 'A made-up anime.',
          episodes: 12,
        );
        for (final (what, media) in [
          ('left out', _media(drop: names)),
          ('null', _media(changes: {for (final name in names) name: null})),
          // As AniList says it has none.
          (
            'empty',
            _media(
              changes: {
                'endDate': {'year': null, 'month': null, 'day': null},
                'countryOfOrigin': null,
                'studios': {'nodes': <Object?>[]},
                'trailer': null,
                'nextAiringEpisode': null,
                'characters': {'edges': <Object?>[]},
                'streamingEpisodes': <Object?>[],
              },
            ),
          ),
        ]) {
          final read = _read(media..remove('startDate'));
          expect(read, bare, reason: what);
          expect(read.weight, bare.weight, reason: what);
          expect(read.originalLanguage, isNull, reason: what);
        }
        expect(
          bare.weight,
          objectWeight +
              stringWeight('Sutandoin 1') +
              listWeight(0) +
              stringWeight('A made-up anime.'),
        );
      },
    );

    test('keep every field but the one that is of a wrong type', () {
      const wrong = <Object?>[
        'x',
        7,
        true,
        <Object?>[],
        [null, 'x', 7],
        {'x': 1},
      ];
      final whole = _fieldsOf(_read(_media()));
      for (final MapEntry(key: field, :value) in whole.entries) {
        expect(value, isNot(_nothing(field)), reason: field);
      }
      for (final (sent, fields, values)
          in <(String, List<String>, List<Object?>)>[
            (
              'characters',
              ['characters'],
              [
                ...wrong,
                for (final edges in wrong) {'edges': edges},
                {
                  'edges': [
                    {'role': 'MAIN'},
                    {'node': 'x'},
                    {
                      'node': {'name': 'x'},
                    },
                    {
                      'node': {
                        'name': {'full': ' '},
                      },
                    },
                  ],
                },
              ],
            ),
            (
              'studios',
              ['studios'],
              [
                ...wrong,
                for (final nodes in wrong) {'nodes': nodes},
                {
                  'nodes': [
                    {'name': ''},
                    {'name': 7},
                    {'id': 1},
                  ],
                },
              ],
            ),
            (
              'trailer',
              ['trailerKey'],
              [
                ...wrong,
                {'site': 'youtube'},
                {'id': '', 'site': 'youtube'},
                {'id': 7, 'site': 'youtube'},
                {'id': 'made-up-key'},
                {'id': 'made-up-key', 'site': 7},
              ],
            ),
            (
              'countryOfOrigin',
              ['country'],
              [
                '',
                ' ',
                7,
                true,
                ['JP'],
              ],
            ),
            (
              'endDate',
              ['endDate'],
              [
                ...wrong,
                {'year': 2026, 'month': null, 'day': null},
                {'year': 2026, 'month': 2, 'day': 30},
              ],
            ),
            ('nextAiringEpisode', ['nextEpisode', 'nextAiringAt'], wrong),
            (
              'streamingEpisodes',
              ['streamingEpisodes'],
              [
                ...wrong,
                [
                  {'thumbnail': 'https://art.test/still/1.jpg'},
                  {'title': ''},
                  {'title': 7},
                ],
              ],
            ),
          ]) {
        for (final value in <Object?>[null, ...values]) {
          final read = _fieldsOf(_read(_media(changes: {sent: value})));
          for (final MapEntry(key: field, value: kept) in whole.entries) {
            expect(
              read[field],
              fields.contains(field) ? _nothing(field) : kept,
              reason: '$sent: $value: $field',
            );
          }
        }
      }
    });

    test('a character keeps what AniList has of them, in the order sent, '
        'however many come', () {
      List<AniListCharacter> of(List<Object?> edges) => _read(
        _media(
          changes: {
            'characters': {'edges': edges},
          },
        ),
      ).characters;
      expect(
        of([
          _edge(1, node: {'image': null}, voices: null),
          _edge(
            2,
            node: {
              'image': {'large': ''},
            },
            role: null,
          ),
          _edge(
            3,
            node: {
              'name': {'full': null},
            },
          ),
          // The first voice with a name.
          _edge(
            4,
            role: 'BACKGROUND',
            voices: [
              {
                'image': {'large': 'https://art.test/voice/0.png'},
              },
              {
                'name': {'full': 'Voice 2'},
                'image': null,
              },
              {
                'name': {'full': 'Voice 3'},
              },
            ],
          ),
        ]),
        const [
          AniListCharacter(name: 'Character 1', role: 'MAIN'),
          AniListCharacter(
            name: 'Character 2',
            voiceName: 'Voice 1',
            voiceImageUrl: 'https://art.test/voice/1.png',
          ),
          AniListCharacter(
            name: 'Character 4',
            imageUrl: 'https://art.test/character/4.png',
            role: 'BACKGROUND',
            voiceName: 'Voice 2',
          ),
        ],
      );
      // AniList may send fewer than are asked, or more.
      for (final many in [1, 25, 40]) {
        expect(of([for (var n = 1; n <= many; n++) _edge(n)]), [
          for (var n = 1; n <= many; n++) _character(n),
        ]);
      }
    });

    test('a trailer is on YouTube, or it is none', () {
      for (final (site, key) in [
        ('youtube', 'made-up-key'),
        ('YouTube', 'made-up-key'),
        ('dailymotion', null),
        ('youtube.example', null),
        ('', null),
      ]) {
        expect(
          _read(
            _media(
              changes: {
                'trailer': {'id': 'made-up-key', 'site': site},
              },
            ),
          ).trailerKey,
          key,
          reason: site,
        );
      }
    });

    test('the original language follows the country, and is null for one '
        'nobody expects', () {
      for (final (country, language) in [
        ('JP', 'ja'),
        ('KR', 'ko'),
        ('CN', 'zh'),
        ('TW', 'zh'),
        ('FR', null),
        ('XX', null),
        ('jp', null),
        (null, null),
      ]) {
        final details = _read(_media(changes: {'countryOfOrigin': country}));
        expect(details.country, country);
        expect(details.originalLanguage, language, reason: '$country');
      }
    });

    test('the next airing is a moment in UTC; one that is none leaves the '
        "episode's number", () {
      for (final (airingAt, moment) in <(Object?, DateTime?)>[
        (1800000000, DateTime.utc(2027, 1, 15, 8)),
        (1, DateTime.utc(1970, 1, 1, 0, 0, 1)),
        (253402300799, DateTime.utc(9999, 12, 31, 23, 59, 59)),
        (253402300800, null),
        (0x7fffffffffffffff, null),
        (0, null),
        (-1800000000, null),
        (1800000000.5, null),
        ('1800000000', null),
        (null, null),
      ]) {
        final details = _read(
          _media(
            changes: {
              'nextAiringEpisode': {'airingAt': airingAt, 'episode': 7},
            },
          ),
        );
        expect(details.nextAiringAt, moment, reason: '$airingAt');
        expect(details.nextEpisode, 7, reason: '$airingAt');
      }
    });

    test('weigh their characters, studios, trailer, country and streaming '
        'episodes', () {
      final before = _read(
        _media(
          drop: {
            'countryOfOrigin',
            'studios',
            'trailer',
            'characters',
            'streamingEpisodes',
          },
        ),
      ).weight;
      final character =
          objectWeight +
          stringWeight('Character 1') +
          stringWeight('https://art.test/character/1.png') +
          stringWeight('Voice 1') +
          stringWeight('https://art.test/voice/1.png');
      expect(
        _read(_media()).weight,
        before +
            stringWeight('JP') +
            stringWeight('made-up-key') +
            listWeight(2) +
            stringWeight('Studio One') +
            stringWeight('Studio Two') +
            listWeight(2) +
            2 * character +
            stringWeight('MAIN') +
            stringWeight('SUPPORTING') +
            listWeight(2) +
            2 * objectWeight +
            stringWeight('Episode 2 - The Harbor') +
            stringWeight('https://art.test/still/2.jpg') +
            stringWeight('Episode 1'),
      );
    });

    test('compare by value over the new fields, and print none of them', () {
      AniListDetails build({
        DateTime? nextAiringAt,
        DateTime? endDate,
        String? country = 'JP',
        List<String>? studios,
        String? trailerKey = 'made-up-key',
        List<AniListCharacter>? characters,
        List<AniListStreamingEpisode>? streamingEpisodes,
        String episode = 'Episode 1',
      }) => AniListDetails(
        id: 1,
        titleRomaji: 'Sutandoin 1',
        nextAiringAt: nextAiringAt ?? DateTime.utc(2027),
        endDate: endDate ?? DateTime.utc(2026, 12, 18),
        country: country,
        studios: studios ?? ['Studio One'],
        trailerKey: trailerKey,
        characters: characters ?? [_character(1)],
        streamingEpisodes:
            streamingEpisodes ?? [AniListStreamingEpisode(title: episode)],
      );
      expect(build(), build());
      expect(build().hashCode, build().hashCode);
      for (final (field, other) in [
        ('nextAiringAt', build(nextAiringAt: DateTime.utc(2028))),
        ('endDate', build(endDate: DateTime.utc(2028))),
        ('country', build(country: 'KR')),
        ('studios', build(studios: ['Studio Two'])),
        ('trailerKey', build(trailerKey: null)),
        ('characters', build(characters: [_character(1), _character(2)])),
        ('streamingEpisodes', build(streamingEpisodes: [])),
        ('a streaming episode', build(episode: 'Episode 2')),
      ]) {
        expect(build(), isNot(other), reason: field);
      }

      AniListCharacter person({
        String name = 'Character 1',
        String? imageUrl = 'https://art.test/character/1.png',
        String? role = 'MAIN',
        String? voiceName = 'Voice 1',
        String? voiceImageUrl = 'https://art.test/voice/1.png',
      }) => AniListCharacter(
        name: name,
        imageUrl: imageUrl,
        role: role,
        voiceName: voiceName,
        voiceImageUrl: voiceImageUrl,
      );
      expect(person(), _character(1));
      expect(person().hashCode, _character(1).hashCode);
      for (final (field, other) in [
        ('name', person(name: 'Character 2')),
        ('imageUrl', person(imageUrl: null)),
        ('role', person(role: 'BACKGROUND')),
        ('voiceName', person(voiceName: null)),
        ('voiceImageUrl', person(voiceImageUrl: null)),
      ]) {
        expect(person(), isNot(other), reason: field);
      }
      const still = AniListStreamingEpisode(title: 'Episode 1');
      expect(still, isNot(const AniListStreamingEpisode(title: 'Episode 2')));
      expect(
        still,
        isNot(
          const AniListStreamingEpisode(
            title: 'Episode 1',
            thumbnailUrl: 'https://art.test/still/1.jpg',
          ),
        ),
      );

      expect('${build()}', 'AniListDetails(1: Sutandoin 1)');
      expect('${person()}', 'AniListCharacter(Character 1, MAIN)');
      expect('${person(role: null)}', 'AniListCharacter(Character 1)');
      expect('$still', 'AniListStreamingEpisode(Episode 1)');
    });
  });

  test(
    'a streaming title names its episode and what it is called, or neither',
    () {
      for (final (title, episode) in <(String, ({int number, String? name})?)>[
        ('Episode 5 - The Harbor', (number: 5, name: 'The Harbor')),
        (
          'Episode 1064 - A Name - In Two Parts',
          (number: 1064, name: 'A Name - In Two Parts'),
        ),
        ('Episode 5 – The Harbor', (number: 5, name: 'The Harbor')),
        ('Episode 5: The Harbor', (number: 5, name: 'The Harbor')),
        ('episode 05 -  港 ', (number: 5, name: '港')),
        ('  Episode 5  ', (number: 5, name: null)),
        ('Episode 5 -', (number: 5, name: null)),
        ('Episode 5 - ', (number: 5, name: null)),
        ('Episode 0 - Prologue', (number: 0, name: 'Prologue')),
        // No number, half a number, another form, or a number past an int's.
        ('The Harbor', null),
        ('Episode', null),
        ('Episode - The Harbor', null),
        ('Episode Five - The Harbor', null),
        ('Episode 13.5 - Recap', null),
        ('Episode 5a - The Harbor', null),
        ('Episode 5 The Harbor', null),
        ('Season 2 Episode 5 - The Harbor', null),
        ('Special Episode 5 - The Harbor', null),
        ('Episode 99999999999999999999 - The Harbor', null),
        ('', null),
      ]) {
        expect(aniListEpisodeOf(title), episode, reason: '"$title"');
      }
    },
  );

  group("ani.zip's episodes", () {
    test('are read whole: the episodes by number, then the specials', () {
      final episodes = readAniZipEpisodes(
        _answer({
          'S2': _entry(2),
          '10': _entry(10),
          '2': _entry(2),
          'S1': _entry(1),
          '1': _entry(1),
        }),
      );
      expect(episodes, [
        _episode(1),
        _episode(2),
        _episode(10),
        _episode(1, special: true),
        _episode(2, special: true),
      ]);
      expect(episodes.first.airDate!.isUtc, isTrue);
      expect(episodes.clear, throwsUnsupportedError);
    });

    test('are only those whose key is a number, or a number after an S', () {
      final episodes = readAniZipEpisodes(
        _answer({
          for (final key in [
            '',
            'x',
            '1.5',
            '-1',
            ' 1',
            '1 ',
            'S',
            's1',
            'S1.5',
            'SS1',
            'C1',
            '99999999999999999999',
          ])
            key: _entry(1),
          '3': _entry(3),
          '4': null,
          '5': 'x',
          '6': [_entry(6)],
          'S7': 7,
          '0': _entry(0),
          '008': _entry(8),
        }),
      );
      expect(episodes, [_episode(0), _episode(3), _episode(8)]);
    });

    test('are none when the answer has no map of them, and no answer at all '
        'when it is no object', () {
      for (final body in <_Json>[
        {},
        _answer(null),
        _answer(<String, Object?>{}),
        _answer([_entry(1)]),
        _answer('x'),
        _answer(12),
      ]) {
        expect(readAniZipEpisodes(body), isEmpty, reason: '$body');
      }
      for (final body in <Object?>[
        null,
        'x',
        7,
        <Object?>[_answer(null)],
      ]) {
        expect(() => readAniZipEpisodes(body), throwsFormatException);
      }
    });

    test(
      'are named in the language shown, else in the next that has a name',
      () {
        for (final (names, english, romaji, native)
            in <(Object?, String?, String?, String?)>[
              (
                {'en': 'Harbor', 'x-jat': 'Minato', 'ja': '港'},
                'Harbor',
                'Minato',
                '港',
              ),
              ({'x-jat': 'Minato', 'ja': '港'}, 'Minato', 'Minato', '港'),
              ({'en': 'Harbor', 'ja': '港'}, 'Harbor', 'Harbor', '港'),
              ({'ja': '港'}, '港', '港', '港'),
              ({'en': '', 'x-jat': ' ', 'ja': '港'}, '港', '港', '港'),
              ({'en': 7, 'x-jat': 'Minato'}, 'Minato', 'Minato', 'Minato'),
              ({'de': 'Hafen'}, null, null, null),
              ('Harbor', null, null, null),
              (null, null, null, null),
            ]) {
          final episode = _one(changes: {'title': names});
          expect(
            [
              for (final language in AniListTitleLanguage.values)
                episode.name(language),
            ],
            [english, romaji, native],
            reason: '$names',
          );
        }
      },
    );

    test('keep every field but the one that is missing or of a wrong type', () {
      Map<String, Object?> fieldsOf(AniZipEpisode episode) => {
        'number': episode.number,
        'special': episode.special,
        'names': (episode.nameEnglish, episode.nameRomaji, episode.nameNative),
        'imageUrl': episode.imageUrl,
        'overview': episode.overview,
        'rating': episode.rating,
        'airDate': episode.airDate,
        'runtimeMinutes': episode.runtimeMinutes,
      };
      final whole = fieldsOf(_episode(1));
      const wrong = <Object?>[
        null,
        '',
        ' ',
        'x',
        true,
        <Object?>[],
        {'x': 1},
      ];
      for (final (sent, field, values, expected)
          in <(List<String>, String, List<Object?>, Object?)>[
            (['title'], 'names', wrong, (null, null, null)),
            (
              ['image'],
              'imageUrl',
              [null, '', ' ', 7, true, <Object?>[]],
              null,
            ),
            (
              ['overview', 'summary'],
              'overview',
              [null, '', ' ', 7, true, <Object?>[]],
              null,
            ),
            (['rating'], 'rating', wrong, null),
            (['airDateUtc', 'airDate', 'airdate'], 'airDate', wrong, null),
            (['runtime', 'length'], 'runtimeMinutes', wrong, null),
          ]) {
        for (final (what, read) in [
          ('no $sent', _one(drop: sent.toSet())),
          for (final value in values)
            (
              '$sent: $value',
              _one(changes: {for (final one in sent) one: value}),
            ),
        ]) {
          final fields = fieldsOf(read);
          for (final MapEntry(:key, :value) in whole.entries) {
            expect(
              fields[key],
              key == field ? expected : value,
              reason: '$what: $key',
            );
          }
        }
      }
    });

    test('take each field from the first place that has it', () {
      expect(_one(changes: {'overview': ''}).overview, 'In short, 1.');
      expect(_one(drop: {'overview'}).overview, 'In short, 1.');
      for (final (runtime, length, minutes) in <(Object?, Object?, int?)>[
        (25, 24, 25),
        (0, 24, 24),
        (null, 24, 24),
        ('25', 24, 24),
        (-1, 0, null),
        (null, null, null),
      ]) {
        expect(
          _one(changes: {'runtime': runtime, 'length': length}).runtimeMinutes,
          minutes,
          reason: '$runtime, $length',
        );
      }
      for (final (utc, day, small, read)
          in <(Object?, Object?, Object?, DateTime?)>[
            (
              '2026-10-01T15:30:00Z',
              '2026-10-02',
              '2026-10-03',
              DateTime.utc(2026, 10),
            ),
            ('2026-10-01', '2026-10-02', null, DateTime.utc(2026, 10)),
            (null, '2026-10-02', '2026-10-03', DateTime.utc(2026, 10, 2)),
            ('', '', '2026-10-03', DateTime.utc(2026, 10, 3)),
            (
              '2026-02-30T00:00:00Z',
              '2026-10-02',
              '',
              DateTime.utc(2026, 10, 2),
            ),
            ('2026-1-5', '2026-13-01', '2026-10-0x', null),
            (20261001, '01-10-2026', '2026-10-011', null),
          ]) {
        expect(
          _one(changes: {'airDateUtc': utc, 'airDate': day, 'airdate': small})
              .airDate,
          read,
          reason: '$utc, $day, $small',
        );
      }
    });

    test('a rating is a score from 0 to 10, as text or as a number, and one '
        'that is no number, or 0, is none', () {
      for (final (sent, rating) in <(Object?, double?)>[
        ('7.54', 7.54),
        ('8', 8),
        (8, 8),
        (6.5, 6.5),
        ('10', 10),
        ('0.00', null),
        (0, null),
        ('-1', null),
        ('75.4', null),
        ('N/A', null),
        ('NaN', null),
        ('Infinity', null),
        ('7,54', null),
        ('', null),
      ]) {
        expect(_one(changes: {'rating': sent}).rating, rating, reason: '$sent');
      }
    });

    test('of a title with 1,200 of them are read in order, in less than a '
        "frame's 16 ms", () {
      final answer = _answer({
        for (var n = 1200; n >= 1; n--) '$n': _entry(n),
        for (var n = 1; n <= 40; n++) 'S$n': _entry(n),
      });
      final times = <Duration>[];
      for (var run = 0; run < 21; run++) {
        final watch = Stopwatch()..start();
        final episodes = readAniZipEpisodes(answer);
        watch.stop();
        times.add(watch.elapsed);
        expect(episodes, hasLength(1240));
        if (run > 0) continue;
        expect(episodes.take(1200), [
          for (var n = 1; n <= 1200; n++) _episode(n),
        ]);
        expect(episodes.last, _episode(40, special: true));
      }
      times.sort();
      expect(
        times[times.length ~/ 2],
        lessThan(const Duration(milliseconds: 16)),
        reason: 'the median of ${times.length} readings',
      );
    });

    test('compare by value over every field, and print no text', () {
      AniZipEpisode build({
        int number = 1,
        bool special = false,
        String? nameEnglish = 'Harbor',
        String? nameRomaji = 'Minato',
        String? nameNative = '港',
        String? imageUrl = 'https://art.test/episode/1.jpg',
        String? overview = 'What happens.',
        double? rating = 7.54,
        DateTime? airDate,
        int? runtimeMinutes = 25,
      }) => AniZipEpisode(
        number: number,
        special: special,
        nameEnglish: nameEnglish,
        nameRomaji: nameRomaji,
        nameNative: nameNative,
        imageUrl: imageUrl,
        overview: overview,
        rating: rating,
        airDate: airDate ?? DateTime.utc(2026, 10),
        runtimeMinutes: runtimeMinutes,
      );
      expect(build(), build());
      expect(build().hashCode, build().hashCode);
      for (final (field, other) in [
        ('number', build(number: 2)),
        ('special', build(special: true)),
        ('nameEnglish', build(nameEnglish: null)),
        ('nameRomaji', build(nameRomaji: null)),
        ('nameNative', build(nameNative: null)),
        ('imageUrl', build(imageUrl: null)),
        ('overview', build(overview: null)),
        ('rating', build(rating: 8)),
        ('airDate', build(airDate: DateTime.utc(2027))),
        ('runtimeMinutes', build(runtimeMinutes: 24)),
      ]) {
        expect(build(), isNot(other), reason: field);
      }
      expect('${build()}', 'AniZipEpisode(1: Harbor)');
      expect('${build(special: true)}', 'AniZipEpisode(S1: Harbor)');
      expect('${const AniZipEpisode(number: 3)}', 'AniZipEpisode(3)');
    });
  });

  test('the number of episodes: those that have aired, else AniList\'s count, '
      'never fewer than ani.zip names, and null when nobody knows', () {
    for (final (next, count, zip, number)
        in <(int?, int?, List<AniZipEpisode>, int?)>[
          (7, 12, const [], 6),
          (7, null, const [], 6),
          (null, 12, const [], 12),
          // None has aired yet.
          (1, 12, const [], 0),
          // ani.zip is ahead of AniList, and then behind it.
          (7, 12, [_episode(1), _episode(8), _episode(2)], 8),
          (7, 12, [_episode(1), _episode(2)], 6),
          (null, null, [_episode(1), _episode(3)], 3),
          (null, 12, [_episode(13)], 13),
          // A special is no episode of the title's.
          (null, null, [_episode(4, special: true)], null),
          (7, 12, [_episode(20, special: true)], 6),
          // Figures that say nothing.
          (0, 12, const [], 12),
          (-3, null, const [], null),
          (null, 0, const [], null),
          (null, null, const [], null),
        ]) {
      expect(
        numberOfEpisodes(
          AniListDetails(
            id: 1,
            titleRomaji: 'Sutandoin 1',
            nextEpisode: next,
            episodes: count,
          ),
          zip,
        ),
        number,
        reason: 'next $next, count $count, ani.zip $zip',
      );
    }
  });

  group("the client's episodes", () {
    test('ask the address the mapping asks, off the clearance, and are kept '
        'nowhere: the page holds them', () {
      fakeAsync((async) {
        final rig = _Rig()
          ..answer(_answer({'1': _entry(1), 'S1': _entry(1)}))
          ..answer(_answer({'2': _entry(2)}))
          ..answer(_answer({'2': _entry(2)}));
        expect(_settled(async, () => rig.client.episodes(4242)), [
          _episode(1),
          _episode(1, special: true),
        ]);
        expect(rig.client.cachedEntries, 0);
        expect(rig.client.cachedBytes, 0);
        // Asked again, sent again; and the mapping is asked for itself.
        expect(_settled(async, () => rig.client.episodes(4242)), [_episode(2)]);
        expect(
          _settled(async, () => rig.client.mapping(4242)),
          const AniZipMapping(anilistId: 4242, tmdbId: 5001),
        );
        expect(rig.client.cachedEntries, 1, reason: 'the mapping, as ever');

        expect(rig.adapter.calls, hasLength(3));
        for (final call in rig.adapter.calls) {
          expect(call.method, 'GET');
          expect('${call.uri}', 'https://api.ani.zip/mappings?anilist_id=4242');
          expect(call.extra, containsPair('clearance.enabled', false));
          expect(call.extra, isNot(contains(SkyNetExtra.cache)));
        }
        expect(rig.store.writes, isEmpty);
        expect(rig.log.entries, isEmpty);
      });
    });

    test("are asked for by MyAnimeList's id where nobody gave AniList's", () {
      fakeAsync((async) {
        final rig = _Rig()..answer(_answer({'1': _entry(1)}));
        expect(_settled(async, () => rig.client.episodesOfMyAnimeList(99)), [
          _episode(1),
        ]);
        final call = rig.adapter.calls.single;
        expect('${call.uri}', 'https://api.ani.zip/mappings?mal_id=99');
        expect(call.extra, containsPair('clearance.enabled', false));
        expect(rig.client.cachedEntries, 0);
      });
    });

    test('come with the mapping, in one answer, which keeps the mapping '
        'alone; from the memo they are not to be had', () {
      fakeAsync((async) {
        (AniZipMapping, List<AniZipEpisode> Function()?) ask(_Rig rig) =>
            _settled(async, () => rig.client.mappingAndEpisodes(4242))!
                as (AniZipMapping, List<AniZipEpisode> Function()?);
        final rig = _Rig()..answer(_answer({'1': _entry(1), 'S1': _entry(1)}));
        final (mapping, episodes) = ask(rig);
        expect(mapping, const AniZipMapping(anilistId: 4242, tmdbId: 5001));
        expect(episodes!(), [_episode(1), _episode(1, special: true)]);
        expect(rig.client.cachedEntries, 1);
        final (again, none) = ask(rig);
        expect(again, mapping);
        expect(none, isNull);
        expect(_settled(async, () => rig.client.mapping(4242)), mapping);
        expect(rig.adapter.calls, hasLength(1));
      });
    });

    test("wait their turn in ani.zip's queue, and never in AniList's", () {
      fakeAsync((async) {
        final rig = _Rig();
        rig.adapter
          ..enqueue(ScriptedAnswer.hold(Completer<ScriptedAnswer>()))
          ..enqueue(ScriptedAnswer.json(_answer(null)))
          ..enqueue(ScriptedAnswer.json(_answer({'1': _entry(1)})));
        // AniList is slow, and holds its own queue alone.
        unawaited(rig.client.section(AniListSection.trending));
        async.elapse(Duration.zero);
        expect(rig.adapter.calls, hasLength(1));

        List<AniZipEpisode>? read;
        unawaited(rig.client.mapping(1));
        unawaited(rig.client.episodes(1).then((episodes) => read = episodes));
        async.elapse(const Duration(milliseconds: 249));
        expect(rig.adapter.calls, hasLength(2), reason: 'the mapping alone');
        async.elapse(const Duration(milliseconds: 1));
        expect(rig.adapter.calls, hasLength(3));
        expect(read, [_episode(1)]);
      });
    });

    test('are none for a title ani.zip lacks, its 404, and that is no '
        'failure', () {
      fakeAsync((async) {
        final rig = _Rig()..refuse(404);
        expect(
          _settled(async, () => rig.client.episodes(4242)),
          <AniZipEpisode>[],
        );
        expect(rig.client.cachedEntries, 0);
        expect(rig.log.entries, isEmpty);
      });
    });

    test("fail as the mapping does, each logged once by its kind, with "
        'nothing of the address', () {
      fakeAsync((async) {
        final rig = _Rig()
          ..answer(['no', 'object'])
          ..refuse(401)
          ..refuse(500)
          ..refuse(500)
          ..refuse(500)
          ..refuse(
            429,
            headers: {
              'retry-after': ['30'],
            },
          );
        final failures = [
          for (var n = 0; n < 4; n++)
            _settled(async, () => rig.client.episodes(4242)),
        ];
        expect(failures, [
          isA<AniListUnreadable>(),
          isA<AniListRefused>(),
          isA<AniListOffline>(),
          isA<AniListRateLimited>(),
        ]);
        expect(rig.log.entries, const [
          (
            LogLevel.warning,
            'ani.zip: episodes failed (unreadable: FormatException)',
          ),
          (LogLevel.warning, 'ani.zip: episodes failed (refused)'),
          (LogLevel.warning, 'ani.zip: episodes failed (offline)'),
          (LogLevel.warning, 'ani.zip: episodes failed (rateLimited)'),
        ]);
        for (final text in [
          ...rig.log.lines,
          for (final one in failures) '$one',
        ]) {
          expect(text, isNot(contains('4242')));
          expect(text, isNot(contains('mappings')));
        }
        // The 429 holds the queue: the next call sends nothing.
        final sent = rig.adapter.calls.length;
        expect(
          _settled(async, () => rig.client.episodes(4242)),
          isA<AniListRateLimited>(),
        );
        expect(rig.adapter.calls, hasLength(sent));
      });
    });

    test('are cancelled while they run, while they wait and before they ask, '
        'and log nothing', () {
      fakeAsync((async) {
        final rig = _Rig();
        rig.adapter.enqueue(ScriptedAnswer.hold(Completer<ScriptedAnswer>()));

        final before = CancelToken()..cancel();
        expect(
          _settled(async, () => rig.client.episodes(1, cancelToken: before)),
          isA<MetadataCancelled>(),
        );
        expect(rig.adapter.calls, isEmpty);

        final ended = <Object>[];
        void ask(int id, CancelToken token) => unawaited(
          rig.client
              .episodes(id, cancelToken: token)
              .then<void>(
                (_) => fail('the call for $id was answered'),
                onError: ended.add,
              ),
        );
        final running = CancelToken();
        final waiting = CancelToken();
        ask(1, running);
        ask(2, waiting);
        async.elapse(Duration.zero);
        expect(rig.adapter.calls, hasLength(1));
        waiting.cancel();
        async.elapse(Duration.zero);
        expect(ended, [isA<MetadataCancelled>()]);
        running.cancel();
        async.elapse(Duration.zero);
        expect(ended, [isA<MetadataCancelled>(), isA<MetadataCancelled>()]);
        expect(rig.adapter.cancels, 1);
        expect(running.requestOptions, isNull);

        // The one that waited never asks, and neither is a failure.
        async.elapse(const Duration(seconds: 5));
        expect(rig.adapter.calls, hasLength(1));
        expect(rig.log.entries, isEmpty);
      });
    });
  });

  test(
    "the stand-in's titles: one on the air with characters and episodes, one "
    'that ended, and one that has not begun',
    () async {
      final standIn = await AniListStandIn.start(
        now: DateTime(2027, 5, 20),
        titlePages: true,
      );
      addTearDown(standIn.close);
      final dio = metadataDio();
      addTearDown(() => dio.close(force: true));
      final client = AniListClient(
        dio: () => dio,
        endpoints: AniListEndpoints(
          graphQl: '${standIn.graphQl}',
          aniZip: '${standIn.aniZip}',
        ),
        minGap: Duration.zero,
        aniZipGap: Duration.zero,
      );
      final art = '${standIn.graphQl}';

      final airing = await client.details(1);
      expect(airing.characters, hasLength(30));
      expect(
        airing.characters.first,
        AniListCharacter(
          name: 'Stand-in Character 1',
          imageUrl: '${art}character/1.png',
          role: 'MAIN',
          voiceName: 'Stand-in Voice 1',
          voiceImageUrl: '${art}voice/1.png',
        ),
      );
      expect(
        {for (final character in airing.characters) character.role},
        {'MAIN', 'SUPPORTING', 'BACKGROUND'},
      );
      expect(
        airing.characters.where((character) => character.imageUrl == null),
        isNotEmpty,
      );
      expect(
        airing.characters.where((character) => character.voiceName == null),
        isNotEmpty,
      );
      expect(airing.studios, ['Stand-in Studio 1']);
      expect(airing.trailerKey, 'stand-in-1');
      expect((airing.country, airing.originalLanguage), ('JP', 'ja'));
      expect(airing.startDate, DateTime.utc(2027, 4, 2));
      expect((airing.nextEpisode, airing.endDate), (7, null));
      expect(airing.nextAiringAt, DateTime.utc(2027, 5, 21, 15));
      expect(airing.streamingEpisodes, hasLength(6));
      expect(
        airing.streamingEpisodes.first,
        AniListStreamingEpisode(
          title: 'Episode 6 - Stand-in Episode 6',
          thumbnailUrl: '${art}streaming/1-6.png',
        ),
      );

      final episodes = await client.episodes(1);
      expect(
        [for (final episode in episodes) (episode.number, episode.special)],
        [for (var n = 1; n <= 6; n++) (n, false), (1, true)],
      );
      expect(
        episodes.first,
        AniZipEpisode(
          number: 1,
          nameEnglish: 'Stand-in Episode 1',
          nameRomaji: 'Sutandoin wa 1',
          nameNative: 'テスト話1',
          imageUrl: '${art}episode/1-1.jpg',
          overview: 'Episode 1 of Stand-in Anime 1, made up.',
          rating: 7.5,
          airDate: DateTime.utc(2027, 4, 9),
          runtimeMinutes: 24,
        ),
      );
      // The third has no English name, and its text is its summary.
      expect(episodes[2].nameEnglish, isNull);
      expect(episodes[2].name(AniListTitleLanguage.english), 'Sutandoin wa 3');
      expect(episodes[2].overview, 'Episode 3 of Stand-in Anime 1, in short.');
      expect(numberOfEpisodes(airing, episodes), 6);

      final ended = await client.details(2);
      expect((ended.country, ended.originalLanguage), ('KR', 'ko'));
      expect((ended.nextEpisode, ended.nextAiringAt), (null, null));
      expect(ended.endDate, DateTime.utc(2027, 5, 15));
      expect(numberOfEpisodes(ended, await client.episodes(2)), 10);

      final coming = await client.details(3);
      expect(coming.nextEpisode, 1);
      expect(coming.streamingEpisodes, isEmpty);
      expect(await client.episodes(3), isEmpty);
      expect(numberOfEpisodes(coming, const []), 0);

      expect(await failureOf(client.details(999)), isA<AniListNotFound>());
      expect(await client.episodes(999), isEmpty);
    },
  );
}
