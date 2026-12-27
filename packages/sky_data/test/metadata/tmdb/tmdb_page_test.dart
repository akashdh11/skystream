// What a title page asks of TMDB (plan 4D, 4D-R2 to 4D-R4 and 4D-R10; Task
// 4D-1): the page of a film and of a series, its videos in another language,
// and the episode's and the season's own fields. Over a scripted adapter for
// each field present, missing, empty and of a wrong type, and against TMDB's
// stand-in on the loopback for whole titles and for a language with half its
// texts missing.
//
// After every case, each request is checked: it carried the key once, as its
// `api_key`, the clearance's opt-out and the client's own cache key, which
// holds neither. No check prints the key: each compares a truth value, or an
// address the key was taken out of.
import 'dart:async';
import 'dart:collection';
import 'dart:convert' show jsonEncode;

import 'package:clock/clock.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show TmdbKind;
import 'package:sky_data/sky_data.dart'
    show
        MetadataCancelled,
        TmdbCacheTimes,
        TmdbCastMember,
        TmdbClient,
        TmdbCompany,
        TmdbEndpoints,
        TmdbEpisode,
        TmdbListItem,
        TmdbNoKey,
        TmdbNotFound,
        TmdbSeasonDetails,
        TmdbSeasonSummary,
        TmdbTitleDetails,
        TmdbTitlePage,
        TmdbUnreadable,
        TmdbVideo,
        tmdbCacheKey;
import 'package:sky_net/sky_net.dart'
    show SkyHttpConfig, SkyNetExtra, createSkyDio;
import 'package:sky_test/sky_test.dart'
    show ScriptedAdapter, ScriptedAnswer, TmdbStandIn;

import '../support/metadata_rig.dart';

/// A made-up key, never a real one.
const String _key = 'made-up-key-of-the-page-tests';

const String _api = 'https://api.themoviedb.org/3';
const String _images = 'https://image.tmdb.org/t/p';

typedef _Json = Map<String, Object?>;

/// Every rig the running case made, checked after it.
final List<_Rig> _rigs = [];

/// A client over the app's HTTP client, whose cache is a recording store, whose
/// clearance is a recording hook, and whose log keeps its lines. Its network is
/// a scripted adapter, or, with [standIn], sky_net's own to the stand-in.
final class _Rig {
  _Rig({this.key = _key, this.standIn})
    : api = standIn == null ? _api : '${standIn.api}',
      images = standIn == null ? _images : '${standIn.images}' {
    _rigs.add(this);
  }

  /// A rig on a stand-in that serves title pages, closed when the case ends:
  /// the client first, then its server.
  static Future<_Rig> onStandIn() async {
    final standIn = await TmdbStandIn.start(key: _key, titlePages: true);
    addTearDown(standIn.close);
    final rig = _Rig(standIn: standIn);
    addTearDown(() => rig.dio.close(force: true));
    return rig;
  }

  final String key;
  final TmdbStandIn? standIn;

  /// The roots the client asks and builds its art on, read while the stand-in
  /// listens: it has no address once it has closed.
  final String api;
  final String images;
  final ScriptedAdapter adapter = ScriptedAdapter();
  final RecordingHttpCacheStore store = RecordingHttpCacheStore();
  final RecordingClearanceHook hook = RecordingClearanceHook();
  final RecordingLog log = RecordingLog();

  /// The address of each request that passed the clearance, in order.
  final List<Uri> asked = [];
  late final Dio dio =
      metadataDio(
          cache: store,
          adapter: standIn == null ? adapter : null,
          hook: hook,
        )
        ..interceptors.add(
          InterceptorsWrapper(
            onRequest: (options, handler) {
              asked.add(options.uri);
              handler.next(options);
            },
          ),
        );
  late final TmdbClient client = TmdbClient(
    dio: () => dio,
    apiKey: () => key,
    endpoints: TmdbEndpoints(api: api, images: images),
    log: log.call,
  );

  /// Queues [body] as a 200.
  void answer(Object body) => adapter.enqueue(ScriptedAnswer.json(body));

  /// The next id: a title asked before would be answered from the store.
  int _id = 100;

  /// The page the client reads of a film answered with [body].
  Future<TmdbTitlePage> film(_Json body) {
    answer(body);
    return client.page(TmdbKind.movie, _id++);
  }

  /// The page the client reads of a series answered with [body].
  Future<TmdbTitlePage> series(_Json body) {
    answer(body);
    return client.page(TmdbKind.tv, _id++);
  }
}

/// Every request [rig] sent carried the key once and nowhere but in its
/// `api_key`, the clearance's opt-out, and the client's own cache key.
void _expectEveryRequestKeyedAndOffTheClearance(_Rig rig) {
  expect(rig.asked.length, rig.hook.extras.length);
  for (final (n, address) in rig.asked.indexed) {
    final what = _withoutKey(address);
    final keys = address.queryParametersAll['api_key'];
    expect(keys?.length == 1 && keys!.single == rig.key, isTrue, reason: what);
    expect(what.contains(rig.key), isFalse, reason: 'elsewhere in the address');
    final extra = rig.hook.extras[n];
    expect(extra['clearance.enabled'], isFalse, reason: what);
    final own = extra[SkyNetExtra.cacheKey];
    expect(own == tmdbCacheKey(address), isTrue, reason: what);
    expect('$own'.contains(rig.key), isFalse, reason: what);
    expect('$own'.contains('api_key'), isFalse, reason: what);
  }
}

/// [address] as it is written, letter by letter, but for its `api_key`.
String _withoutKey(Uri address) =>
    '$address'.replaceFirst(RegExp('[?&]api_key=[^&]*'), '');

/// A person of a film's cast, as `credits.cast` lists one.
_Json _actor(int n, {Object? character, Object? photo = '/a.jpg'}) => {
  'adult': false,
  'cast_id': n,
  'character': character ?? 'Role $n',
  'credit_id': 'c$n',
  'gender': 0,
  'id': 5000 + n,
  'known_for_department': 'Acting',
  'name': 'Actor $n',
  'order': n - 1,
  'original_name': 'Actor $n',
  'popularity': 1.5,
  'profile_path': photo,
};

/// A person of a film's crew.
_Json _hand(String name, Object? job) => {
  'credit_id': '$name-$job',
  'department': 'Any',
  'id': name.hashCode,
  'job': job,
  'name': name,
  'profile_path': null,
};

/// A person of a series' cast, as `aggregate_credits.cast` lists one, with
/// [roles] as pairs of a character and its number of episodes.
_Json _regular(int n, List<(Object?, Object?)> roles) => {
  'id': 6000 + n,
  'name': 'Regular $n',
  'order': n - 1,
  'profile_path': '/r$n.jpg',
  'roles': [
    for (final (character, episodes) in roles)
      {'character': character, 'credit_id': 'r$n', 'episode_count': episodes},
  ],
  'total_episode_count': 10,
};

/// A video, as `videos.results` lists one.
_Json _video(
  String key,
  Object? type, {
  Object? official = true,
  Object? site = 'YouTube',
  Object? language = 'en',
}) => {
  'id': 'v-$key',
  'iso_3166_1': 'US',
  'iso_639_1': language,
  'key': key,
  'name': 'Video $key',
  'official': official,
  'published_at': '2024-01-01T00:00:00.000Z',
  'site': site,
  'size': 1080,
  'type': type,
};

/// A film with everything a page shows, in the shape `/movie/<id>` answers,
/// made up: [changes] replace fields, and those in [drop] are left out.
_Json _film({_Json changes = const {}, Set<String> drop = const {}}) =>
    _changed(
      {
        'adult': false,
        'backdrop_path': '/b.jpg',
        'belongs_to_collection': null,
        'budget': 63000000,
        'genres': [
          {'id': 1, 'name': 'Genre A'},
        ],
        'homepage': '',
        'id': 7,
        'imdb_id': 'tt0000007',
        'origin_country': ['US', 'GB', 'US'],
        'original_language': 'kn',
        'original_title': 'ಚಿತ್ರ ೭',
        'overview': 'An overview.',
        'poster_path': '/p.jpg',
        'production_companies': [
          {'id': 1, 'logo_path': '/c1.png', 'name': 'Studio One'},
          {'id': 2, 'logo_path': null, 'name': 'Studio Two'},
        ],
        'production_countries': [
          {'iso_3166_1': 'DE', 'name': 'Germany'},
          {'iso_3166_1': 'FR', 'name': 'France'},
          {'iso_3166_1': 'DE', 'name': 'Germany'},
        ],
        'release_date': '2024-05-01',
        'revenue': 100853753,
        'runtime': 139,
        'status': 'Released',
        'tagline': 'One line.',
        'title': 'Film 7',
        'vote_average': 8.4,
        'external_ids': {'imdb_id': 'tt0000007'},
        'images': {
          'logos': [
            {'aspect_ratio': 3.2, 'file_path': '/l.png', 'iso_639_1': 'en'},
          ],
        },
        'credits': {
          'cast': [_actor(1), _actor(2, character: '', photo: null)],
          'crew': [
            _hand('Dee', 'Director'),
            _hand('Pat', 'Producer'),
            _hand('Sam', 'Story'),
            _hand('Dee', 'Screenplay'),
          ],
        },
        'videos': {
          'results': [_video('teaser', 'Teaser'), _video('trailer', 'Trailer')],
        },
        'release_dates': {
          'results': [
            {
              'iso_3166_1': 'US',
              'release_dates': [
                {'certification': 'PG-13', 'note': '', 'type': 3},
              ],
            },
          ],
        },
      },
      changes,
      drop,
    );

/// A series with everything a page shows, in the shape `/tv/<id>` answers.
_Json _series({_Json changes = const {}, Set<String> drop = const {}}) =>
    _changed(
      {
        'backdrop_path': '/b.jpg',
        'created_by': [
          {'credit_id': 'x', 'id': 1, 'name': 'Cree One', 'profile_path': null},
          {'credit_id': 'y', 'id': 2, 'name': 'Cree Two', 'profile_path': null},
        ],
        'episode_run_time': [45, 60],
        'first_air_date': '2023-01-02',
        'genres': [
          {'id': 2, 'name': 'Genre B'},
        ],
        'id': 1001,
        'last_air_date': '2025-03-04',
        'last_episode_to_air': {
          'air_date': '2025-03-04',
          'episode_number': 8,
          'name': 'Episode 8',
          'runtime': 52,
          'season_number': 2,
        },
        'name': 'Series 1001',
        'next_episode_to_air': {
          'air_date': '2025-03-11',
          'episode_number': 9,
          'id': 9,
          'name': 'Episode 9',
          'overview': 'What comes next.',
          'runtime': 55,
          'season_number': 2,
          'still_path': '/e9.jpg',
          'vote_average': 7.5,
        },
        'origin_country': ['JP'],
        'original_language': 'ja',
        'original_name': 'シリーズ1001',
        'overview': 'An overview.',
        'poster_path': '/p.jpg',
        'production_companies': [
          {'id': 3, 'logo_path': '/c3.png', 'name': 'Studio Three'},
        ],
        'seasons': [
          {'episode_count': 9, 'name': 'Season 2', 'season_number': 2},
        ],
        'status': 'Returning Series',
        'tagline': 'Another line.',
        'vote_average': 7.9,
        'external_ids': {'imdb_id': 'tt0001001'},
        'images': {
          'logos': [
            {'aspect_ratio': 3.2, 'file_path': '/l.png', 'iso_639_1': 'en'},
          ],
        },
        'aggregate_credits': {
          'cast': [
            _regular(1, [('Guest', 1), ('Lead', 9)]),
            _regular(2, [('', 9)]),
          ],
          'crew': [_hand('Dee', 'Director')],
        },
        'videos': {
          'results': [_video('trailer', 'Trailer')],
        },
        'content_ratings': {
          'results': [
            {'descriptors': <Object?>[], 'iso_3166_1': 'US', 'rating': 'TV-MA'},
          ],
        },
      },
      changes,
      drop,
    );

_Json _changed(_Json title, _Json changes, Set<String> drop) => {
  for (final MapEntry(:key, :value) in {...title, ...changes}.entries)
    if (!drop.contains(key)) key: value,
};

/// Every field of [page] by its name, so that a case can say which one alone
/// a change took away.
Map<String, Object?> _fieldsOf(TmdbTitlePage page) => {
  'details': page.details,
  'status': page.status,
  'originalTitle': page.originalTitle,
  'originalLanguage': page.originalLanguage,
  'countries': page.countries,
  'runtimeMinutes': page.runtimeMinutes,
  'budget': page.budget,
  'revenue': page.revenue,
  'lastAirDate': page.lastAirDate,
  'nextEpisode': page.nextEpisode,
  'certificates': page.certificates,
  'cast': page.cast,
  'directors': page.directors,
  'writers': page.writers,
  'creators': page.creators,
  'companies': page.companies,
  'videos': page.videos,
};

/// What a field is when TMDB says nothing: null, or none in a list or a map.
Object? _nothing(String field) => switch (field) {
  'countries' ||
  'cast' ||
  'directors' ||
  'writers' ||
  'creators' ||
  'companies' ||
  'videos' => isEmpty,
  'certificates' => isEmpty,
  _ => isNull,
};

/// A list a test hands the client in place of a decoded one, which notes each
/// item that is read of it.
final class _Counted extends ListBase<Object?> {
  _Counted(this._items);

  final List<Object?> _items;

  /// The place of each item read, once for each time it was.
  final List<int> read = [];

  @override
  int get length => _items.length;

  @override
  set length(int length) => throw UnsupportedError('A list to read.');

  @override
  Object? operator [](int index) {
    read.add(index);
    return _items[index];
  }

  @override
  void operator []=(int index, Object? value) =>
      throw UnsupportedError('A list to read.');
}

/// A decoded answer a test hands the client, which starts [watch] when the
/// client first reads of it: so a reading is timed without the request or the
/// decoding of its JSON.
final class _Timed extends MapBase<String, Object?> {
  _Timed(this._answer, this.watch);

  final _Json _answer;
  final Stopwatch watch;

  @override
  Object? operator [](Object? key) {
    watch.start();
    return _answer[key];
  }

  @override
  bool containsKey(Object? key) {
    watch.start();
    return _answer.containsKey(key);
  }

  @override
  Iterable<String> get keys => _answer.keys;

  @override
  void operator []=(String key, Object? value) =>
      throw UnsupportedError('An answer to read.');

  @override
  Object? remove(Object? key) => throw UnsupportedError('An answer to read.');

  @override
  void clear() => throw UnsupportedError('An answer to read.');
}

/// A transformer that gives [answer] for whatever comes, so that the client
/// reads the test's own objects.
final class _Handing extends Transformer {
  _Handing(this.answer);

  final Object answer;

  @override
  Future<String> transformRequest(RequestOptions options) async =>
      Transformer.defaultTransformRequest(options, jsonEncode);

  @override
  Future<dynamic> transformResponse(
    RequestOptions options,
    ResponseBody responseBody,
  ) async {
    await responseBody.stream.drain<void>();
    return answer;
  }
}

/// The page the client reads of [kind]'s title when [answer] is what the
/// decoder gave it.
Future<TmdbTitlePage> _readOf(TmdbKind kind, Object answer) {
  final dio = createSkyDio(const SkyHttpConfig(coalesce: false))
    ..httpClientAdapter = (ScriptedAdapter()
      ..enqueue(ScriptedAnswer.json(const <String, Object?>{})))
    ..transformer = _Handing(answer);
  return TmdbClient(dio: () => dio, apiKey: () => _key).page(kind, 7);
}

void main() {
  setUp(() {
    holdToLoopback();
    _rigs.clear();
  });
  tearDown(() async {
    // A send nothing awaited reaches the network only after the case's last
    // await: let it, so the check below sees it.
    await pumpEventQueue();
    _rigs.forEach(_expectEveryRequestKeyedAndOffTheClearance);
  });

  group('the request', () {
    test('a page asks for a title and all it appends in one request, letter by '
        'letter', () async {
      final rig = _Rig()
        ..answer(_film())
        ..answer(_series())
        ..answer(_film())
        ..answer(_series())
        ..answer(_film());
      await rig.client.page(TmdbKind.movie, 7);
      await rig.client.page(TmdbKind.tv, 1001);
      await rig.client.page(TmdbKind.movie, 7, language: 'hi-IN');
      await rig.client.page(TmdbKind.tv, 1001, language: 'pt-BR');
      await rig.client.page(
        TmdbKind.movie,
        7,
        language: 'es',
        imageLanguage: 'kn-IN',
      );

      const film =
          'external_ids%2Cimages%2Ccredits%2Cvideos%2Crelease_dates'
          '%2Crecommendations';
      const series =
          'external_ids%2Cimages%2Caggregate_credits%2Cvideos'
          '%2Ccontent_ratings%2Crecommendations';
      expect(rig.asked.map(_withoutKey), [
        '$_api/movie/7?language=en-US&append_to_response=$film'
            '&include_image_language=en%2Cnull&include_video_language=en',
        '$_api/tv/1001?language=en-US&append_to_response=$series'
            '&include_image_language=en%2Cnull&include_video_language=en',
        '$_api/movie/7?language=hi-IN&append_to_response=$film'
            '&include_image_language=hi%2Cnull%2Cen'
            '&include_video_language=hi%2Cen',
        '$_api/tv/1001?language=pt-BR&append_to_response=$series'
            '&include_image_language=pt%2Cnull%2Cen'
            '&include_video_language=pt%2Cen',
        // The logo in the language Explore's hero takes it in; the words and
        // the trailers in the page's.
        '$_api/movie/7?language=es&append_to_response=$film'
            '&include_image_language=kn%2Cnull%2Cen'
            '&include_video_language=es%2Cen',
      ]);
      expect(rig.log.entries, isEmpty);
    });

    test(
      'named asks for one kind, one name and one year, letter by letter, and '
      'an empty name of nobody',
      () async {
        final rig = _Rig()
          ..answer({
            'page': 1,
            'total_pages': 1,
            'total_results': 3,
            'results': [
              {'id': 7, 'title': 'Film 7', 'release_date': '2024-05-01'},
              // No title, and so nothing to go by.
              {'id': 8, 'release_date': '2024-05-01'},
              {
                'id': 9,
                'title': 'Film 9',
                'original_title': 'ಚಿತ್ರ ೯',
                'release_date': '2024-06-01',
              },
            ],
          })
          ..answer({
            'page': 1,
            'total_pages': 2,
            'total_results': 21,
            'results': [
              {'id': 5, 'name': 'Series 5', 'first_air_date': '2023-01-02'},
            ],
          });
        final films = await rig.client.named(
          TmdbKind.movie,
          ' Film 7 ',
          year: 2024,
        );
        expect(
          [for (final item in films.items) (item.kind, item.id, item.title)],
          [(TmdbKind.movie, 7, 'Film 7'), (TmdbKind.movie, 9, 'Film 9')],
        );
        expect(films.items.last.originalTitle, 'ಚಿತ್ರ ೯');
        expect(films.hasMore, isFalse);
        final shows = await rig.client.named(
          TmdbKind.tv,
          'Series & 5',
          year: 2023,
          language: 'hi-IN',
        );
        expect(shows.items.single.kind, TmdbKind.tv);
        expect(shows.hasMore, isTrue);
        final none = await rig.client.named(TmdbKind.tv, '  ', year: 2023);
        expect(none.items, isEmpty);
        expect(none.hasMore, isFalse);
        expect(rig.asked.map(_withoutKey), [
          '$_api/search/movie?query=Film+7&primary_release_year=2024'
              '&language=en-US&include_adult=false',
          '$_api/search/tv?query=Series+%26+5&first_air_date_year=2023'
              '&language=hi-IN&include_adult=false',
        ]);
        // What somebody watches stays out of the store.
        expect(rig.store.writes, isEmpty);
      },
    );

    test('videos ask for a title\'s videos in one language, letter by letter, '
        'and rely on no include_video_language', () async {
      final rig = _Rig()
        ..answer({'id': 7, 'results': <Object?>[]})
        ..answer({'id': 1001, 'results': <Object?>[]});
      expect(await rig.client.videos(TmdbKind.movie, 7), isEmpty);
      expect(
        await rig.client.videos(TmdbKind.tv, 1001, language: 'hi-IN'),
        isEmpty,
      );
      expect(rig.asked.map(_withoutKey), [
        '$_api/movie/7/videos?language=en-US',
        '$_api/tv/1001/videos?language=hi-IN',
      ]);
    });

    test(
      'no key is TmdbNoKey for both, with no request and no log line',
      () async {
        for (final key in ['', '   ']) {
          final rig = _Rig(key: key);
          expect(
            await failureOf(rig.client.page(TmdbKind.movie, 1)),
            isA<TmdbNoKey>(),
          );
          expect(
            await failureOf(rig.client.videos(TmdbKind.tv, 1001)),
            isA<TmdbNoKey>(),
          );
          await pumpEventQueue();
          expect(rig.adapter.calls, isEmpty);
          expect(rig.store.writes, isEmpty);
          expect(rig.log.entries, isEmpty);
        }
      },
    );

    test("a page and its videos are stored for a day under addresses of their "
        "own, which hold no key, and details' stored answer stays", () async {
      final rig = _Rig();
      final now = DateTime.utc(2026, 12, 22, 12);
      await withClock(Clock(() => now), () async {
        rig.answer(_film(changes: {'title': 'As details ask'}));
        final details = await rig.client.details(TmdbKind.movie, 7);
        rig
          ..answer(_film())
          ..answer({
            'results': [_video('trailer', 'Trailer')],
          });
        final page = await rig.client.page(TmdbKind.movie, 7);
        final videos = await rig.client.videos(TmdbKind.movie, 7);

        final stored = [
          'GET $_api/movie/7?append_to_response=external_ids%2Cimages'
              '&include_image_language=en%2Cnull&language=en-US',
          'GET $_api/movie/7?append_to_response=external_ids%2Cimages'
              '%2Ccredits%2Cvideos%2Crelease_dates%2Crecommendations'
              '&include_image_language=en%2Cnull&include_video_language=en'
              '&language=en-US',
          'GET $_api/movie/7/videos?language=en-US',
        ];
        expect(rig.store.writes, stored);
        for (final written in stored) {
          final row = (await rig.store.read(written))!;
          expect(
            row.expiresAt.difference(row.storedAt),
            const TmdbCacheTimes().details,
            reason: written,
          );
        }

        // Each is answered from its own row, and nothing is asked again.
        expect(await rig.client.details(TmdbKind.movie, 7), details);
        expect(details.title, 'As details ask');
        expect(await rig.client.page(TmdbKind.movie, 7), page);
        expect(page.details.title, 'Film 7');
        expect(await rig.client.videos(TmdbKind.movie, 7), videos);
        expect(rig.asked, hasLength(3));
      });
    });

    test('a cancel while each runs is MetadataCancelled, logs nothing and '
        "leaves nothing of the request on the caller's token", () async {
      final rig = _Rig();
      for (final (what, call)
          in <(String, Future<Object?> Function(CancelToken))>[
            (
              'page',
              (token) => rig.client.page(TmdbKind.movie, 7, cancelToken: token),
            ),
            (
              'videos',
              (token) =>
                  rig.client.videos(TmdbKind.tv, 1001, cancelToken: token),
            ),
          ]) {
        final sent = rig.adapter.calls.length;
        final cancels = rig.adapter.cancels;
        rig.adapter.enqueue(ScriptedAnswer.hold(Completer<ScriptedAnswer>()));
        final token = CancelToken();
        final failed = failureOf(call(token));
        await pumpEventQueue();
        expect(rig.adapter.calls, hasLength(sent + 1), reason: '$what runs');
        token.cancel();
        expect(await failed, isA<MetadataCancelled>(), reason: what);
        expect(rig.adapter.cancels, cancels + 1, reason: '$what was heard');
        expect(token.requestOptions, isNull, reason: what);

        // One cancelled before asks nobody.
        final before = CancelToken()..cancel();
        expect(await failureOf(call(before)), isA<MetadataCancelled>());
        expect(rig.adapter.calls, hasLength(sent + 1), reason: what);
      }
      expect(rig.log.entries, isEmpty);
    });

    test('a title TMDB lacks is notFound, and an answer with no title, or with '
        'no list of videos, unreadable', () async {
      final rig = _Rig();
      ScriptedAnswer missing() => ScriptedAnswer.json({
        'status_code': 34,
        'success': false,
      }, status: 404);
      rig.adapter
        ..enqueue(missing())
        ..enqueue(missing());
      expect(
        await failureOf(rig.client.page(TmdbKind.movie, 1)),
        isA<TmdbNotFound>(),
      );
      expect(
        await failureOf(rig.client.videos(TmdbKind.movie, 1)),
        isA<TmdbNotFound>(),
      );
      for (final (n, body) in <Object>[
        _film(drop: {'title'}),
        ['Film 7'],
      ].indexed) {
        rig.answer(body);
        expect(
          await failureOf(rig.client.page(TmdbKind.movie, 20 + n)),
          isA<TmdbUnreadable>(),
        );
      }
      for (final (n, body) in <Object>[
        {'id': 7},
        {'results': 'none'},
        ['trailer'],
      ].indexed) {
        rig.answer(body);
        expect(
          await failureOf(rig.client.videos(TmdbKind.movie, 20 + n)),
          isA<TmdbUnreadable>(),
        );
      }
      expect(rig.log.lines, [
        'tmdb: page failed (notFound)',
        'tmdb: videos failed (notFound)',
        for (var n = 0; n < 2; n++)
          'tmdb: page failed (unreadable: FormatException)',
        for (var n = 0; n < 3; n++)
          'tmdb: videos failed (unreadable: FormatException)',
      ]);
    });
  });

  group('the reading', () {
    test('a film: every field, and none of a series\'', () async {
      final page = await _Rig().film(_film());
      expect(
        page,
        TmdbTitlePage(
          details: TmdbTitleDetails(
            kind: TmdbKind.movie,
            id: 100,
            title: 'Film 7',
            overview: 'An overview.',
            tagline: 'One line.',
            posterUrl: '$_images/w500/p.jpg',
            backdropUrl: '$_images/w1280/b.jpg',
            logoUrl: '$_images/w500/l.png',
            genres: const ['Genre A'],
            releaseDate: DateTime.utc(2024, 5, 1),
            voteAverage: 8.4,
            imdbId: 'tt0000007',
          ),
          status: 'Released',
          originalTitle: 'ಚಿತ್ರ ೭',
          originalLanguage: 'kn',
          countries: const ['US', 'GB'],
          runtimeMinutes: 139,
          budget: 63000000,
          revenue: 100853753,
          certificates: const {'US': 'PG-13'},
          cast: const [
            TmdbCastMember(
              name: 'Actor 1',
              part: 'Role 1',
              photoUrl: '$_images/w185/a.jpg',
            ),
            TmdbCastMember(name: 'Actor 2'),
          ],
          directors: const ['Dee'],
          writers: const ['Dee', 'Sam'],
          companies: const [
            TmdbCompany(name: 'Studio One', logoUrl: '$_images/w185/c1.png'),
            TmdbCompany(name: 'Studio Two'),
          ],
          videos: const [
            TmdbVideo(
              key: 'trailer',
              name: 'Video trailer',
              type: 'Trailer',
              official: true,
              language: 'en',
            ),
            TmdbVideo(
              key: 'teaser',
              name: 'Video teaser',
              type: 'Teaser',
              official: true,
              language: 'en',
            ),
          ],
        ),
      );
      expect(page.rating, 8.4);
      expect('$page', 'TmdbTitlePage(movie 100: Film 7)');

      // What is a series' alone is not read of a film.
      final odd = await _Rig().film(
        _film(
          changes: {
            for (final field in [
              'created_by',
              'last_air_date',
              'next_episode_to_air',
              'aggregate_credits',
              'content_ratings',
              'episode_run_time',
              'last_episode_to_air',
            ])
              field: _series()[field],
          },
        ),
      );
      expect(odd, page);
    });

    test("a series: every field, and none of a film's", () async {
      final page = await _Rig().series(_series());
      expect(
        page,
        TmdbTitlePage(
          details: TmdbTitleDetails(
            kind: TmdbKind.tv,
            id: 100,
            title: 'Series 1001',
            overview: 'An overview.',
            tagline: 'Another line.',
            posterUrl: '$_images/w500/p.jpg',
            backdropUrl: '$_images/w1280/b.jpg',
            logoUrl: '$_images/w500/l.png',
            genres: const ['Genre B'],
            releaseDate: DateTime.utc(2023, 1, 2),
            voteAverage: 7.9,
            imdbId: 'tt0001001',
            seasons: const [
              TmdbSeasonSummary(number: 2, name: 'Season 2', episodeCount: 9),
            ],
          ),
          status: 'Returning Series',
          originalTitle: 'シリーズ1001',
          originalLanguage: 'ja',
          countries: const ['JP'],
          runtimeMinutes: 45,
          lastAirDate: DateTime.utc(2025, 3, 4),
          nextEpisode: TmdbEpisode(
            season: 2,
            number: 9,
            name: 'Episode 9',
            overview: 'What comes next.',
            stillUrl: '$_images/w300/e9.jpg',
            airDate: DateTime.utc(2025, 3, 11),
            rating: 7.5,
            runtimeMinutes: 55,
          ),
          certificates: const {'US': 'TV-MA'},
          cast: const [
            TmdbCastMember(
              name: 'Regular 1',
              part: 'Lead',
              photoUrl: '$_images/w185/r1.jpg',
            ),
            TmdbCastMember(name: 'Regular 2', photoUrl: '$_images/w185/r2.jpg'),
          ],
          creators: const ['Cree One', 'Cree Two'],
          companies: const [
            TmdbCompany(name: 'Studio Three', logoUrl: '$_images/w185/c3.png'),
          ],
          videos: const [
            TmdbVideo(
              key: 'trailer',
              name: 'Video trailer',
              type: 'Trailer',
              official: true,
              language: 'en',
            ),
          ],
        ),
      );

      final odd = await _Rig().series(
        _series(
          changes: {
            for (final field in [
              'budget',
              'revenue',
              'runtime',
              'credits',
              'release_dates',
            ])
              field: _film()[field],
          },
        ),
      );
      expect(odd, page);
    });

    test('its details are what details read of the same answer', () async {
      final rig = _Rig();
      for (final (kind, body) in [
        (TmdbKind.movie, _film()),
        (TmdbKind.tv, _series()),
        (TmdbKind.movie, _film(changes: {'vote_average': 0, 'overview': ''})),
      ]) {
        rig
          ..answer(body)
          ..answer(body);
        final id = rig._id++;
        expect(
          (await rig.client.page(kind, id)).details,
          await rig.client.details(kind, id),
        );
      }
    });

    test('a title with nothing but a name has nothing else', () async {
      final rig = _Rig();
      final film = await rig.film({'title': 'Film 1'});
      expect(
        film,
        const TmdbTitlePage(
          details: TmdbTitleDetails(
            kind: TmdbKind.movie,
            id: 100,
            title: 'Film 1',
          ),
        ),
      );
      expect(film.rating, isNull);
      expect(
        await rig.series({'name': 'Series 1'}),
        const TmdbTitlePage(
          details: TmdbTitleDetails(
            kind: TmdbKind.tv,
            id: 101,
            title: 'Series 1',
          ),
        ),
      );
    });

    test(
      'a field that is missing, empty or of a wrong type costs itself alone',
      () async {
        final rig = _Rig();
        // The body's field, the page's it feeds, and what TMDB, or a fault of
        // its, may send there.
        const texts = <Object?>[
          '',
          '  ',
          7,
          true,
          ['x'],
          {'x': 1},
        ];
        const figures = <Object?>[
          0,
          -5,
          '139',
          139.5,
          [139],
          {'x': 1},
        ];
        const lists = <Object?>[
          'x',
          7,
          <Object?>[],
          {'x': 1},
          [null, 'x', 7],
        ];
        final cases = <(TmdbKind, String, List<String>, List<Object?>)>[
          for (final kind in TmdbKind.values) ...[
            (kind, 'status', ['status'], texts),
            (kind, 'original_language', ['originalLanguage'], texts),
            (
              kind,
              'production_companies',
              ['companies'],
              [
                ...lists,
                [
                  {'id': 1},
                  {'name': ''},
                  {'name': 7, 'logo_path': '/x.png'},
                ],
              ],
            ),
            (
              kind,
              'videos',
              ['videos'],
              [
                ...lists,
                for (final results in lists) {'results': results},
                {
                  'results': [
                    {'site': 'YouTube', 'type': 'Trailer'},
                    {'site': 'YouTube', 'key': ''},
                    {'site': 'YouTube', 'key': 7},
                    {'key': 'no-site'},
                  ],
                },
              ],
            ),
          ],
          (TmdbKind.movie, 'original_title', ['originalTitle'], texts),
          (TmdbKind.movie, 'runtime', ['runtimeMinutes'], figures),
          (TmdbKind.movie, 'budget', ['budget'], figures),
          (TmdbKind.movie, 'revenue', ['revenue'], figures),
          (
            TmdbKind.movie,
            'credits',
            ['cast', 'directors', 'writers'],
            [
              ...lists,
              for (final people in lists) {'cast': people, 'crew': people},
              {
                'cast': [
                  {'character': 'Nobody'},
                  {'name': ' ', 'character': 'Nobody'},
                ],
                'crew': [
                  {'job': 'Director'},
                  {'job': 'Writer', 'name': 7},
                  {'name': 'Pat'},
                  {'job': 7, 'name': 'Pat'},
                ],
              },
            ],
          ),
          (
            TmdbKind.movie,
            'release_dates',
            ['certificates'],
            [
              ...lists,
              for (final results in lists) {'results': results},
              {
                'results': [
                  {'iso_3166_1': 'US'},
                  {'iso_3166_1': 'US', 'release_dates': 'PG'},
                  {
                    'iso_3166_1': 'US',
                    'release_dates': [
                      null,
                      'PG',
                      {'type': 3},
                      {'certification': 13, 'type': 3},
                    ],
                  },
                  for (final code in <Object?>[null, '', 7])
                    {
                      'iso_3166_1': code,
                      'release_dates': [
                        {'certification': 'PG', 'type': 3},
                      ],
                    },
                ],
              },
            ],
          ),
          (TmdbKind.tv, 'original_name', ['originalTitle'], texts),
          (
            TmdbKind.tv,
            'last_air_date',
            ['lastAirDate'],
            [
              '',
              '2025-02-30',
              '04-03-2025',
              20250304,
              ['2025-03-04'],
            ],
          ),
          (
            TmdbKind.tv,
            'next_episode_to_air',
            ['nextEpisode'],
            [
              ...lists,
              {'episode_number': 9},
              {'season_number': 2},
              {'episode_number': '9', 'season_number': 2},
              {'episode_number': 9, 'season_number': '2'},
            ],
          ),
          (
            TmdbKind.tv,
            'created_by',
            ['creators'],
            [
              ...lists,
              [
                {'id': 1},
                {'name': ''},
                {'name': 7},
              ],
            ],
          ),
          (
            TmdbKind.tv,
            'aggregate_credits',
            ['cast'],
            [
              ...lists,
              for (final people in lists) {'cast': people},
            ],
          ),
          (
            TmdbKind.tv,
            'content_ratings',
            ['certificates'],
            [
              ...lists,
              for (final results in lists) {'results': results},
              {
                'results': [
                  {'iso_3166_1': 'US'},
                  {'iso_3166_1': 'US', 'rating': ''},
                  {'iso_3166_1': 'US', 'rating': 14},
                  {'rating': 'TV-14'},
                  {'iso_3166_1': '', 'rating': 'TV-14'},
                  {'iso_3166_1': 7, 'rating': 'TV-14'},
                ],
              },
            ],
          ),
        ];
        final whole = {
          TmdbKind.movie: _fieldsOf(await _Rig().film(_film())),
          TmdbKind.tv: _fieldsOf(await _Rig().series(_series())),
        };
        for (final (kind, sent, fields, values) in cases) {
          final film = kind == TmdbKind.movie;
          for (final field in fields) {
            expect(whole[kind]![field], isNot(_nothing(field)), reason: field);
          }
          Future<void> expectAlone(_Json body, String what) async {
            final read = _fieldsOf(
              film ? await rig.film(body) : await rig.series(body),
            )..['details'] = whole[kind]!['details'];
            for (final MapEntry(key: field, :value) in whole[kind]!.entries) {
              expect(
                read[field],
                fields.contains(field) ? _nothing(field) : value,
                reason: '${kind.name}, $what: $field',
              );
            }
          }

          await expectAlone(
            film ? _film(drop: {sent}) : _series(drop: {sent}),
            'no $sent',
          );
          for (final value in <Object?>[null, ...values]) {
            await expectAlone(
              film
                  ? _film(changes: {sent: value})
                  : _series(changes: {sent: value}),
              '$sent: $value',
            );
          }
        }
        expect(rig.log.entries, isEmpty, reason: 'every answer was read');
      },
    );

    test('a 0 is no budget, no revenue, no length and no score', () async {
      final rig = _Rig();
      final film = await rig.film(
        _film(
          changes: {'budget': 0, 'revenue': 0, 'runtime': 0, 'vote_average': 0},
        ),
      );
      expect(
        (film.budget, film.revenue, film.runtimeMinutes, film.rating),
        (null, null, null, null),
      );
      // The details read by Explore's reader keep the 0 it gives them.
      expect(film.details.voteAverage, 0);
      final next = (await rig.series(
        _series(
          changes: {
            'episode_run_time': [0],
            'last_episode_to_air': {'runtime': 0},
            'vote_average': 0.0,
            'next_episode_to_air': {
              'episode_number': 1,
              'runtime': 0,
              'season_number': 3,
              'vote_average': 0.0,
            },
          },
        ),
      ));
      expect((next.runtimeMinutes, next.rating), (null, null));
      expect(next.nextEpisode, const TmdbEpisode(season: 3, number: 1));
    });

    test('the countries are the origin\'s, else the producers\', each once in '
        'order', () async {
      final rig = _Rig();
      expect((await rig.film(_film())).countries, ['US', 'GB']);
      for (final origin in <Object?>[
        null,
        <Object?>[],
        'US',
        ['', null, 7],
      ]) {
        final page = await rig.film(_film(changes: {'origin_country': origin}));
        expect(page.countries, ['DE', 'FR'], reason: '$origin');
      }
      expect(
        (await rig.film(
          _film(
            changes: {
              'production_countries': [
                null,
                'DE',
                {'name': 'Germany'},
                {'iso_3166_1': ''},
              ],
            },
            drop: {'origin_country'},
          ),
        )).countries,
        isEmpty,
      );
    });

    test("a series' length is the first it gives, else its last aired "
        "episode's", () async {
      final rig = _Rig();
      for (final (lengths, last, read) in <(Object?, Object?, int?)>[
        ([45, 60], {'runtime': 52}, 45),
        (<Object?>[], {'runtime': 52}, 52),
        (null, {'runtime': 52}, 52),
        ('45', {'runtime': 52}, 52),
        ([0], {'runtime': 52}, 52),
        (['45'], {'runtime': 52}, 52),
        (<Object?>[], {'runtime': '52'}, null),
        (<Object?>[], null, null),
        (<Object?>[], 'x', null),
      ]) {
        final page = await rig.series(
          _series(
            changes: {'episode_run_time': lengths, 'last_episode_to_air': last},
          ),
        );
        expect(page.runtimeMinutes, read, reason: '$lengths, $last');
      }
    });

    test('the next episode keeps what it has of its fields', () async {
      final rig = _Rig();
      for (final (sent, read) in <(_Json, TmdbEpisode)>[
        (
          {'episode_number': 1, 'season_number': 3},
          const TmdbEpisode(season: 3, number: 1),
        ),
        (
          {
            'air_date': '2027-01-05',
            'episode_number': 0,
            'name': '',
            'overview': null,
            'runtime': null,
            'season_number': 0,
            'still_path': null,
            'vote_average': '7',
          },
          TmdbEpisode(season: 0, number: 0, airDate: DateTime.utc(2027, 1, 5)),
        ),
      ]) {
        final page = await rig.series(
          _series(changes: {'next_episode_to_air': sent}),
        );
        expect(page.nextEpisode, read);
      }
    });

    test('the cast is the first 30 with a name, in the order sent, and nobody '
        'after them is read, however many there are', () async {
      for (final kind in TmdbKind.values) {
        final film = kind == TmdbKind.movie;
        _Json person(int n) => film ? _actor(n) : _regular(n, [('Role $n', 1)]);
        final people = [
          person(1),
          null,
          {...person(2), 'name': ''},
          for (var n = 3; n <= 500; n++) person(n),
        ];
        for (final many in [40, 500]) {
          final cast = _Counted(people.sublist(0, many));
          final crew = _Counted([
            for (var n = 1; n < many; n++) _hand('Hand $n', 'Carpenter'),
            _hand('Dee', 'Director'),
          ]);
          final page = await _readOf(
            kind,
            film
                ? _film(
                    changes: {
                      'credits': {'cast': cast, 'crew': crew},
                    },
                  )
                : _series(
                    changes: {
                      'aggregate_credits': {'cast': cast, 'crew': crew},
                    },
                  ),
          );
          final what = '$many people of a ${kind.name}';
          expect(page.cast, hasLength(30), reason: what);
          expect(
            [for (final person in page.cast) person.part],
            ['Role 1', for (var n = 3; n <= 31; n++) 'Role $n'],
            reason: what,
          );
          // The 30 it keeps and the two it passes over, each once.
          expect(cast.read, [for (var n = 0; n < 32; n++) n], reason: what);
          // A director can stand anywhere, so a film's crew is gone through,
          // once; a series' makers aren't in it.
          expect(crew.read, hasLength(film ? many : 0), reason: what);
          expect(page.directors, film ? ['Dee'] : isEmpty, reason: what);
        }
      }
    });

    test(
      '500 people in the cast and 500 in the crew are read in under 4 ms',
      () async {
        final answer = _film(
          changes: {
            'credits': {
              'cast': [for (var n = 1; n <= 500; n++) _actor(n)],
              'crew': [
                for (var n = 1; n <= 500; n++)
                  _hand('Hand $n', n.isEven ? 'Carpenter' : 'Writer'),
              ],
            },
          },
        );
        final times = <Duration>[];
        for (var run = 0; run < 21; run++) {
          final watch = Stopwatch();
          final page = await _readOf(TmdbKind.movie, _Timed(answer, watch));
          watch.stop();
          expect(page.cast, hasLength(30));
          expect(page.writers, hasLength(250));
          times.add(watch.elapsed);
        }
        times.sort();
        expect(
          times[times.length ~/ 2],
          lessThan(const Duration(milliseconds: 4)),
          reason: 'the median of ${times.length} readings',
        );
      },
    );

    test(
      "a series' part is the role with the most episodes that has a name",
      () async {
        final rig = _Rig();
        for (final (roles, part) in <(List<(Object?, Object?)>, String?)>[
          ([('A', 1), ('B', 9), ('C', 3)], 'B'),
          ([('A', 4), ('B', 4)], 'A'),
          ([('', 20), ('B', 2)], 'B'),
          ([(null, 20), (7, 9), (' ', 8)], null),
          ([('A', null), ('B', '9'), ('C', 1)], 'C'),
          ([('A', null)], 'A'),
          ([('A', -3)], 'A'),
          ([], null),
        ]) {
          final page = await rig.series(
            _series(
              changes: {
                'aggregate_credits': {
                  'cast': [_regular(1, roles)],
                },
              },
            ),
          );
          expect(page.cast.single.part, part, reason: '$roles');
        }
        for (final roles in <Object?>[
          null,
          'x',
          {'character': 'A'},
          [null, 7],
        ]) {
          final page = await rig.series(
            _series(
              changes: {
                'aggregate_credits': {
                  'cast': [
                    {..._regular(1, []), 'roles': roles},
                  ],
                },
              },
            ),
          );
          expect(page.cast, [
            const TmdbCastMember(
              name: 'Regular 1',
              photoUrl: '$_images/w185/r1.jpg',
            ),
          ], reason: '$roles');
        }
      },
    );

    test('a person is a director once and a writer once, and the writers come '
        'by their job: screenplay, writer, story', () async {
      final page = await _Rig().film(
        _film(
          changes: {
            'credits': {
              'crew': [
                _hand('Sam', 'Story'),
                _hand('Wil', 'Writer'),
                _hand('Dee', 'Director'),
                _hand('Kim', 'Screenplay'),
                _hand('Dee', 'Writer'),
                _hand('Dee', 'Director'),
                _hand('Sam', 'Screenplay'),
                _hand('Dov', 'Director'),
                _hand('Kim', 'Story'),
                _hand('Ann', 'Novel'),
                _hand('Bob', 'Co-Director'),
              ],
            },
          },
        ),
      );
      expect(page.directors, ['Dee', 'Dov']);
      expect(page.writers, ['Kim', 'Sam', 'Wil', 'Dee']);
      expect(page.cast, isEmpty);
    });

    test("a film's certificate is the first with a text, of a release in "
        'cinemas before any other', () async {
      final rig = _Rig();
      Future<Map<String, String>> of(
        List<(Object?, List<(Object?, Object?)>)> countries,
      ) async => (await rig.film(
        _film(
          changes: {
            'release_dates': {
              'results': [
                for (final (country, releases) in countries)
                  {
                    'iso_3166_1': country,
                    'release_dates': [
                      for (final (certificate, type) in releases)
                        {'certification': certificate, 'type': type},
                    ],
                  },
              ],
            },
          },
        ),
      )).certificates;

      // Type 3 is a cinema release, 2 a limited one, 1 a premiere; 4 to 6 are
      // digital, on disc and on television.
      expect(
        await of([
          ('US', [('NR', 4), ('', 3), ('PG-13', 3), ('R', 3)]),
          ('IN', [('', 1), ('UA', 1), ('A', 2), ('', 3)]),
          ('DE', [('16', 5), ('12', 1)]),
          ('FR', [('TP', 6), ('12', null), ('16', 4)]),
          ('GB', [('', 3), ('', 4)]),
          ('JP', []),
        ]),
        {'US': 'PG-13', 'IN': 'A', 'DE': '12', 'FR': 'TP'},
      );
      // A country listed twice is one country.
      expect(
        await of([
          ('US', [('NR', 4)]),
          ('IN', [('UA', 3)]),
          ('US', [('PG', 3)]),
          ('US', [('R', 3)]),
          ('IN', [('A', 4)]),
        ]),
        {'US': 'PG', 'IN': 'UA'},
      );
    });

    test(
      "a series' certificates are its ratings by country, one with a text",
      () async {
        final page = await _Rig().series(
          _series(
            changes: {
              'content_ratings': {
                'results': [
                  {'iso_3166_1': 'GB', 'rating': ''},
                  {'iso_3166_1': 'US', 'rating': ''},
                  {'iso_3166_1': 'US', 'rating': 'TV-14'},
                  {'iso_3166_1': 'US', 'rating': 'TV-MA'},
                  {'iso_3166_1': 'IN', 'rating': 'UA 16+'},
                ],
              },
            },
          ),
        );
        expect(page.certificates, {'US': 'TV-14', 'IN': 'UA 16+'});
      },
    );

    test("the videos: official trailers, other trailers, teasers, the rest in "
        "TMDB's order, YouTube's alone and each key once", () async {
      final sent = [
        _video('clip-1', 'Clip'),
        _video('teaser-1', 'Teaser', official: false),
        _video('fan-1', 'Trailer', official: false),
        _video('other-site', 'Trailer', site: 'Vimeo'),
        _video('official-1', 'Trailer', language: 'hi'),
        _video('no-type', null, language: null),
        _video('teaser-2', 'Teaser'),
        _video('fan-2', 'Trailer', official: null),
        _video('featurette', 'Featurette'),
        // Listed as a clip first, then as an official trailer.
        _video('clip-1', 'Trailer', language: 'hi'),
        _video('official-1', 'Trailer', language: 'en'),
        'teaser-3',
      ];
      const read = [
        TmdbVideo(
          key: 'official-1',
          name: 'Video official-1',
          type: 'Trailer',
          official: true,
          language: 'hi',
        ),
        TmdbVideo(
          key: 'clip-1',
          name: 'Video clip-1',
          type: 'Trailer',
          official: true,
          language: 'hi',
        ),
        TmdbVideo(
          key: 'fan-1',
          name: 'Video fan-1',
          type: 'Trailer',
          language: 'en',
        ),
        TmdbVideo(
          key: 'fan-2',
          name: 'Video fan-2',
          type: 'Trailer',
          language: 'en',
        ),
        TmdbVideo(
          key: 'teaser-1',
          name: 'Video teaser-1',
          type: 'Teaser',
          language: 'en',
        ),
        TmdbVideo(
          key: 'teaser-2',
          name: 'Video teaser-2',
          type: 'Teaser',
          official: true,
          language: 'en',
        ),
        TmdbVideo(key: 'no-type', name: 'Video no-type', official: true),
        TmdbVideo(
          key: 'featurette',
          name: 'Video featurette',
          type: 'Featurette',
          official: true,
          language: 'en',
        ),
      ];
      final rig = _Rig();
      final page = await rig.film(
        _film(
          changes: {
            'videos': {'results': sent},
          },
        ),
      );
      expect(page.videos, read);
      // The call of their own reads them the same way.
      rig.answer({'id': 7, 'results': sent});
      expect(await rig.client.videos(TmdbKind.movie, 7), read);
    });

    test('the recommendations are films and series, as they came, and none for '
        'adults', () async {
      final page = await _Rig().film(
        _film(
          changes: {
            'recommendations': {
              'page': 1,
              'total_pages': 2,
              'total_results': 40,
              'results': [
                {
                  'media_type': 'movie',
                  'id': 11,
                  'title': 'Film 11',
                  'poster_path': '/11.jpg',
                  'release_date': '2020-02-03',
                  'adult': false,
                },
                {'media_type': 'tv', 'id': 12, 'name': 'Series 12'},
                {
                  'media_type': 'movie',
                  'id': 13,
                  'title': 'Film 13',
                  'adult': true,
                },
                {'media_type': 'person', 'id': 14, 'name': 'Actor 14'},
                {'media_type': 'movie', 'id': 15},
                'no title',
              ],
            },
          },
        ),
      );
      expect(page.recommendations, [
        TmdbListItem(
          kind: TmdbKind.movie,
          id: 11,
          title: 'Film 11',
          posterUrl: '$_images/w500/11.jpg',
          releaseDate: DateTime.utc(2020, 2, 3),
        ),
        const TmdbListItem(kind: TmdbKind.tv, id: 12, title: 'Series 12'),
      ]);
      for (final odd in <Object?>[
        null,
        'none',
        <Object?>[],
        {'results': 3},
      ]) {
        final page = await _Rig().series(
          _series(changes: {'recommendations': odd}),
        );
        expect(page.recommendations, isEmpty, reason: '$odd');
      }
    });

    test('what a page gives cannot be changed', () async {
      final page = await _Rig().film(_film());
      for (final list in <List<Object?>>[
        page.countries,
        page.cast,
        page.directors,
        page.writers,
        page.companies,
        page.videos,
        page.recommendations,
      ]) {
        expect(list.clear, throwsUnsupportedError);
      }
      expect(page.certificates.clear, throwsUnsupportedError);
    });
  });

  group('a season', () {
    test('has its overview, poster and date, and its episodes their score and '
        'length, each alone when it is missing or 0', () async {
      final rig = _Rig()
        ..answer({
          'air_date': '2024-01-01',
          'episodes': [
            {'episode_number': 1, 'runtime': 42, 'vote_average': 8},
            {'episode_number': 2, 'runtime': 0, 'vote_average': 0.0},
            {'episode_number': 3, 'runtime': '42', 'vote_average': '8'},
            {'episode_number': 4, 'runtime': -1, 'vote_average': 7.25},
          ],
          'name': 'Season 1',
          'overview': 'How it began.',
          'poster_path': '/s1.jpg',
          'season_number': 1,
        })
        ..answer({
          'air_date': '',
          'episodes': <Object?>[],
          'overview': '',
          'poster_path': null,
        });
      expect(
        await rig.client.season(42, 1),
        TmdbSeasonDetails(
          tvId: 42,
          number: 1,
          name: 'Season 1',
          overview: 'How it began.',
          posterUrl: '$_images/w500/s1.jpg',
          airDate: DateTime.utc(2024, 1, 1),
          episodes: const [
            TmdbEpisode(season: 1, number: 1, rating: 8, runtimeMinutes: 42),
            TmdbEpisode(season: 1, number: 2),
            TmdbEpisode(season: 1, number: 3),
            TmdbEpisode(season: 1, number: 4, rating: 7.25),
          ],
        ),
      );
      expect(
        await rig.client.season(42, 2),
        const TmdbSeasonDetails(tvId: 42, number: 2),
      );
    });
  });

  group("the stand-in's titles", () {
    test('a film with everything', () async {
      final rig = await _Rig.onStandIn();
      final page = await rig.client.page(TmdbKind.movie, 1);
      expect(page.details, await rig.client.details(TmdbKind.movie, 1));
      expect(page.details.tagline, 'The line of Stand-in Film 1.');
      expect(page.status, 'Released');
      expect(page.originalTitle, 'Stand-in Film 1');
      expect(page.originalLanguage, 'en');
      expect(page.countries, ['US']);
      expect(page.runtimeMinutes, 81);
      expect((page.budget, page.revenue), (2000000, 6000000));
      expect(page.certificates, {'US': 'PG-13', 'IN': 'UA 13+'});
      expect(page.cast, hasLength(30));
      expect(
        page.cast.first,
        TmdbCastMember(
          name: 'Stand-in Actor 1',
          part: 'Stand-in Role 1',
          photoUrl: '${rig.images}/w185/profile/1.png',
        ),
      );
      expect(page.directors, ['Stand-in Director']);
      expect(page.writers, [
        'Stand-in Writer 1',
        'Stand-in Director',
        'Stand-in Writer 2',
      ]);
      expect(page.companies, [
        TmdbCompany(
          name: 'Stand-in Pictures',
          logoUrl: '${rig.images}/w185/company/1.png',
        ),
        const TmdbCompany(name: 'Stand-in Films'),
      ]);
      expect(
        [for (final video in page.videos) '${video.type} ${video.official}'],
        ['Trailer true', 'Trailer false', 'Teaser true', 'Clip true'],
      );
      expect((page.lastAirDate, page.nextEpisode), (null, null));
      expect(page.creators, isEmpty);
    });

    test('a series with everything, and its season', () async {
      final rig = await _Rig.onStandIn();
      final page = await rig.client.page(TmdbKind.tv, 1001);
      expect(page.details, await rig.client.details(TmdbKind.tv, 1001));
      expect(page.status, 'Returning Series');
      expect(page.runtimeMinutes, 42);
      expect(page.lastAirDate, DateTime.utc(2008, 6, 26));
      expect(
        page.nextEpisode,
        TmdbEpisode(
          season: 2,
          number: 4,
          name: 'Stand-in Episode 4',
          airDate: DateTime.utc(2099, 12, 31),
        ),
      );
      expect(page.certificates, {'US': 'TV-14', 'IN': 'UA 16+'});
      expect(page.cast, hasLength(30));
      expect(page.cast.first.part, 'Stand-in Role 1');
      expect(page.creators, ['Stand-in Creator 1', 'Stand-in Creator 2']);
      expect((page.budget, page.revenue), (null, null));
      expect(page.directors, isEmpty);
      // An ended one has no next episode.
      final ended = await rig.client.page(TmdbKind.tv, 1002);
      expect((ended.status, ended.nextEpisode), ('Ended', null));

      final season = await rig.client.season(1001, 2);
      expect(season.overview, 'Season 2 of Stand-in Series 1001, made up.');
      expect(season.posterUrl, '${rig.images}/w500/poster/t1001s2.png');
      expect(season.airDate, DateTime.utc(2008, 6, 12));
      expect(season.episodes.first.rating, 8.7);
      expect(season.episodes.first.runtimeMinutes, 42);
    });

    test('one with nothing but a name', () async {
      final rig = await _Rig.onStandIn();
      expect(
        await rig.client.page(TmdbKind.movie, TmdbStandIn.bareFilm),
        const TmdbTitlePage(
          details: TmdbTitleDetails(
            kind: TmdbKind.movie,
            id: TmdbStandIn.bareFilm,
            title: 'Stand-in Film 9100',
            voteAverage: 0,
          ),
          status: 'Released',
          originalTitle: 'Stand-in Film 9100',
          originalLanguage: 'en',
        ),
      );
      expect(
        await rig.client.videos(TmdbKind.movie, TmdbStandIn.bareFilm),
        isEmpty,
      );
    });

    test('in two languages: in Hindi half the texts are missing, a title that '
        'has none there comes in its own, and an episode with no name '
        'numbered', () async {
      final rig = await _Rig.onStandIn();
      Future<TmdbTitlePage> hindi(TmdbKind kind, int id) =>
          rig.client.page(kind, id, language: 'hi-IN');

      final first = await hindi(TmdbKind.movie, 1);
      expect(first.details.title, 'Stand-in फ़िल्म 1');
      expect(
        first.details.overview,
        'Stand-in फ़िल्म 1 एक बनाई हुई फ़िल्म है।',
      );
      expect(first.details.tagline, isNull);
      expect(first.originalTitle, 'Stand-in Film 1');
      final second = await hindi(TmdbKind.movie, 2);
      expect(second.details.title, 'Stand-in Film 2');
      expect(second.details.overview, isNull);
      expect(second.details.tagline, 'Stand-in फ़िल्म 2 की पंक्ति।');
      // A Hindi film's own title is the Hindi one, in English too.
      final third = await rig.client.page(TmdbKind.movie, 3);
      expect(third.details.title, 'Stand-in Film 3');
      expect(third.originalTitle, 'Stand-in फ़िल्म 3');
      expect((third.originalLanguage, third.countries.single), ('hi', 'IN'));

      final season = await rig.client.season(1001, 1, language: 'hi-IN');
      expect(season.name, 'सीज़न 1');
      expect(season.overview, isNull);
      expect(
        [
          for (final episode in season.episodes)
            (episode.name, episode.overview),
        ],
        [
          ('Stand-in एपिसोड 1', 'Stand-in सीरीज़ 1001 का एपिसोड 1।'),
          ('एपिसोड 2', null),
          ('Stand-in एपिसोड 3', 'Stand-in सीरीज़ 1001 का एपिसोड 3।'),
        ],
      );

      // Trailers: a series' page brings both languages', a film's its own
      // language's alone, and the call of their own any language's.
      List<String?> languages(List<TmdbVideo> videos) =>
          {for (final video in videos) video.language}.toList();
      final series = await hindi(TmdbKind.tv, 1001);
      expect(languages(series.videos), unorderedEquals(['hi', 'en']));
      expect(languages(first.videos), ['hi']);
      expect(second.videos, isEmpty);
      final english = await rig.client.page(TmdbKind.movie, 1);
      expect(languages(english.videos), ['en']);
      expect(
        languages(
          await rig.client.videos(TmdbKind.movie, 1, language: 'hi-IN'),
        ),
        ['hi'],
      );
    });
  });

  test('the new models are equal by every field, lists and the certificates by '
      'their items, and print no long text', () {
    /// A model [build] makes equals another it makes, with the same hash
    /// code, and none of [changed], a copy with one field changed.
    void expectEqualByEveryField(
      Object Function() build,
      List<Object> changed,
    ) {
      final model = build();
      final copy = build();
      expect(identical(model, copy), isFalse);
      expect(copy, model);
      expect(copy.hashCode, model.hashCode);
      for (final (n, other) in changed.indexed) {
        expect(other, isNot(model), reason: 'the copy with field $n changed');
      }
    }

    TmdbCastMember person({
      String name = 'Actor 1',
      String? part = 'Role 1',
      String? photoUrl = '$_images/w185/a.jpg',
    }) => TmdbCastMember(name: name, part: part, photoUrl: photoUrl);
    TmdbCompany company({
      String name = 'Studio One',
      String? logoUrl = '$_images/w185/c1.png',
    }) => TmdbCompany(name: name, logoUrl: logoUrl);
    TmdbVideo video({
      String key = 'k1',
      String? name = 'Video k1',
      String? type = 'Trailer',
      bool official = true,
      String? language = 'en',
    }) => TmdbVideo(
      key: key,
      name: name,
      type: type,
      official: official,
      language: language,
    );
    TmdbEpisode episode({double? rating = 8.5, int? runtimeMinutes = 42}) =>
        TmdbEpisode(
          season: 1,
          number: 2,
          rating: rating,
          runtimeMinutes: runtimeMinutes,
        );
    TmdbSeasonDetails season({
      String? overview = 'How it began.',
      String? posterUrl = '$_images/w500/s1.jpg',
      DateTime? airDate,
    }) => TmdbSeasonDetails(
      tvId: 1001,
      number: 1,
      overview: overview,
      posterUrl: posterUrl,
      airDate: airDate ?? DateTime.utc(2024),
    );
    TmdbListItem other(int id) =>
        TmdbListItem(kind: TmdbKind.tv, id: id, title: 'Series $id');
    TmdbTitlePage page({
      String title = 'Series 1001',
      String? status = 'Ended',
      String? originalTitle = 'シリーズ1001',
      String? originalLanguage = 'ja',
      List<String>? countries,
      int? runtimeMinutes = 45,
      int? budget = 1,
      int? revenue = 2,
      DateTime? lastAirDate,
      TmdbEpisode? nextEpisode,
      Map<String, String>? certificates,
      List<TmdbCastMember>? cast,
      List<String>? directors,
      List<String>? writers,
      List<String>? creators,
      List<TmdbCompany>? companies,
      List<TmdbVideo>? videos,
      List<TmdbListItem>? recommendations,
    }) => TmdbTitlePage(
      details: TmdbTitleDetails(kind: TmdbKind.tv, id: 1001, title: title),
      status: status,
      originalTitle: originalTitle,
      originalLanguage: originalLanguage,
      countries: countries ?? ['JP', 'US'],
      runtimeMinutes: runtimeMinutes,
      budget: budget,
      revenue: revenue,
      lastAirDate: lastAirDate ?? DateTime.utc(2025),
      nextEpisode: nextEpisode ?? episode(),
      certificates: certificates ?? {'US': 'TV-14', 'IN': 'UA 16+'},
      cast: cast ?? [person(), person(name: 'Actor 2')],
      directors: directors ?? ['Dee'],
      writers: writers ?? ['Sam'],
      creators: creators ?? ['Cree'],
      companies: companies ?? [company()],
      videos: videos ?? [video(), video(key: 'k2')],
      recommendations: recommendations ?? [other(1), other(2)],
    );

    expectEqualByEveryField(person, [
      person(name: 'Actor 2'),
      person(part: null),
      person(photoUrl: null),
    ]);
    expectEqualByEveryField(company, [
      company(name: 'Studio Two'),
      company(logoUrl: null),
    ]);
    expectEqualByEveryField(video, [
      video(key: 'k2'),
      video(name: null),
      video(type: 'Teaser'),
      video(official: false),
      video(language: 'hi'),
    ]);
    expectEqualByEveryField(episode, [
      episode(rating: 8),
      episode(runtimeMinutes: null),
    ]);
    expectEqualByEveryField(season, [
      season(overview: null),
      season(posterUrl: null),
      season(airDate: DateTime.utc(2025)),
    ]);
    expectEqualByEveryField(page, [
      page(title: 'Series 1002'),
      page(status: 'Canceled'),
      page(originalTitle: null),
      page(originalLanguage: 'ko'),
      page(countries: ['US', 'JP']),
      page(runtimeMinutes: 46),
      page(budget: null),
      page(revenue: null),
      page(lastAirDate: DateTime.utc(2026)),
      page(nextEpisode: episode(rating: 1)),
      page(certificates: {'US': 'TV-14'}),
      page(certificates: {'US': 'TV-14', 'IN': 'A'}),
      page(cast: [person()]),
      page(directors: ['Dov']),
      page(writers: []),
      page(creators: ['Cree', 'Cray']),
      page(companies: []),
      page(
        videos: [
          video(key: 'k2'),
          video(),
        ],
      ),
      page(recommendations: [other(2), other(1)]),
    ]);

    expect('${page()}', 'TmdbTitlePage(tv 1001: Series 1001)');
    expect('${person()}', 'TmdbCastMember(Actor 1 as Role 1)');
    expect('${person(part: null)}', 'TmdbCastMember(Actor 1)');
    expect('${company()}', 'TmdbCompany(Studio One)');
    expect('${video()}', 'TmdbVideo(k1: Trailer)');
    expect('${video(type: null)}', 'TmdbVideo(k1)');
  });
}
