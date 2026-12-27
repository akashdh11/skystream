import 'dart:io';

import 'package:dio/dio.dart';
import 'package:dio/io.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_test/sky_test.dart';

/// A JSON object, as dio parses one.
typedef _Json = Map<String, dynamic>;

/// The objects under [name] in [answer].
List<_Json> _listOf(_Json answer, String name) =>
    (answer[name] as List<dynamic>).cast<_Json>();

/// The numbers of [titles], which end their ids.
List<int> _numbersOf(Iterable<_Json> titles) => [
  for (final title in titles)
    int.parse((title['id'] as String).split(':').last),
];

/// The numbers [first] to [last].
List<int> _run(int first, int last) => [for (var n = first; n <= last; n++) n];

/// Waits until [done] holds, for at most 10 s.
Future<void> _until(bool Function() done) async {
  final deadline = DateTime.now().add(const Duration(seconds: 10));
  while (!done()) {
    if (DateTime.now().isAfter(deadline)) fail('timed out waiting');
    await Future<void>.delayed(const Duration(milliseconds: 1));
  }
}

void main() {
  late StremioStandIn standIn;
  late Dio dio;

  setUp(() async {
    standIn = await StremioStandIn.start();
    addTearDown(standIn.close);
    // A plain client that goes straight to the loopback server, whatever
    // http_proxy says, and hands back every status rather than throw on one.
    dio = Dio(BaseOptions(validateStatus: (_) => true))
      ..httpClientAdapter = IOHttpClientAdapter(
        createHttpClient: () => HttpClient()..findProxy = (_) => 'DIRECT',
      );
    // Registered second, so it runs first: the stand-in outlives its client.
    addTearDown(() => dio.close(force: true));
  });

  /// GETs [path] beside the manifest of [of], or of the stand-in every case
  /// has.
  Future<Response<dynamic>> get(String path, {StremioStandIn? of}) =>
      dio.getUri<dynamic>(Uri.parse((of ?? standIn).manifestUrl).resolve(path));

  /// The titles of the page [catalog] answers to [extra], once it is seen to
  /// be a 200.
  Future<List<_Json>> titles(
    String catalog, {
    String? extra,
    StremioStandIn? of,
  }) async {
    final path = extra == null ? catalog : '$catalog/$extra';
    final answer = await get('catalog/$path.json', of: of);
    expect(answer.statusCode, HttpStatus.ok, reason: path);
    return _listOf(answer.data as _Json, 'metas');
  }

  test(
    'its manifest lists every catalog, with the extras each takes',
    () async {
      final answer = await get('manifest.json');
      expect(answer.statusCode, HttpStatus.ok);
      final manifest = answer.data as _Json;
      expect(manifest['id'], isNotEmpty);
      expect(manifest['name'], 'Stand-in Add-on');
      expect(manifest['version'], isNotEmpty);
      expect(manifest['resources'], ['catalog']);
      expect(manifest['types'], ['movie', 'series']);
      final catalogs = _listOf(manifest, 'catalogs');
      expect(
        [for (final catalog in catalogs) '${catalog['type']}/${catalog['id']}'],
        [
          'movie/popular',
          'series/popular',
          'movie/wide',
          'movie/doubles',
          'movie/stuck',
          'movie/empty',
          'movie/slow',
          'movie/failing',
          // Listed twice.
          'movie/wide',
          'movie/search',
          'movie/by-genre',
        ],
      );
      expect([
        for (final catalog in catalogs) catalog['name'],
      ], everyElement(startsWith('Stand-in')));
      expect(catalogs.first['extra'], [
        {'name': 'genre', 'options': stremioStandInGenres},
        {'name': 'skip'},
      ]);
      expect(catalogs[2]['extra'], isEmpty);
      expect(catalogs[4]['extra'], [
        {'name': 'skip'},
      ]);
      expect(catalogs[9]['extra'], [
        {'name': 'search', 'isRequired': true},
        {'name': 'skip'},
      ]);
      expect(catalogs[10]['extra'], [
        {'name': 'genre', 'isRequired': true, 'options': stremioStandInGenres},
        {'name': 'skip'},
      ]);
    },
  );

  test('a page starts after the entries skip counts: the last is short, and '
      'there is nothing past it', () async {
    final pages = [
      await titles('movie/popular'),
      await titles('movie/popular', extra: 'skip=100'),
      await titles('movie/popular', extra: 'skip=200'),
    ];
    expect(pages.map((page) => page.length), [100, 100, 50]);
    expect(_numbersOf(pages.expand((page) => page)), _run(1, 250));
    expect(
      _numbersOf(await titles('movie/popular', extra: 'skip=97')),
      _run(98, 197),
    );
    expect(await titles('movie/popular', extra: 'skip=250'), isEmpty);
    for (final wrong in ['skip=-1', 'skip=x', 'genre=%ff']) {
      final refused = await get('catalog/movie/popular/$wrong.json');
      expect(refused.statusCode, HttpStatus.badRequest, reason: wrong);
    }
  });

  test('a title has an id of its own, its pictures and its years', () async {
    final films = await titles('movie/popular');
    expect(films.first['id'], 'stand-in:movie:1');
    expect(films.first['type'], 'movie');
    expect(films.first['name'], 'Stand-in Film 1');
    expect(films.first['releaseInfo'], matches(RegExp(r'^20[01]\d$')));
    expect(films.first.containsKey('posterShape'), isFalse);
    expect(films.first['poster'], endsWith('/poster/1.png'));
    expect(films.first['background'], endsWith('/backdrop/1.png'));
    // Every third has no background, every tenth no picture.
    for (final n in [3, 6, 9]) {
      expect(films[n - 1].containsKey('poster'), isTrue);
      expect(films[n - 1].containsKey('background'), isFalse);
    }
    for (final n in [10, 20, 30]) {
      expect(films[n - 1].containsKey('poster'), isFalse);
      expect(films[n - 1].containsKey('background'), isFalse);
    }

    final series = await titles('series/popular');
    expect(series, hasLength(20));
    expect(series.first['name'], 'Stand-in Series 1');
    expect(series[0]['releaseInfo'], matches(RegExp(r'^\d{4}–\d{4}$')));
    expect(series[1]['releaseInfo'], matches(RegExp(r'^\d{4}–$')));
  });

  test("a genre's pages hold its titles alone", () async {
    // As the app writes one: a name may hold what an address may not.
    final genre = stremioStandInGenres.last;
    expect(genre, contains('&'));
    final extra = 'genre=${Uri.encodeComponent(genre)}';
    final few = await StremioStandIn.start(
      catalogs: const [
        StremioStandInCatalog(
          'movie',
          'few',
          name: 'Stand-in Few',
          titles: 100,
          pageSize: 20,
          genres: stremioStandInGenres,
        ),
      ],
    );
    addTearDown(few.close);
    final first = await titles('movie/few', extra: extra, of: few);
    final second = await titles('movie/few', extra: 'skip=20&$extra', of: few);
    expect(first, hasLength(20));
    expect(second, hasLength(5));
    expect(
      [...first, ...second].map((title) => title['genres']),
      everyElement(contains(genre)),
    );
    expect(
      _numbersOf(await titles('movie/few', of: few)),
      _run(1, 20),
      reason: 'every genre',
    );
    expect(await titles('movie/few', extra: 'genre=None', of: few), isEmpty);
  });

  test(
    'a wide catalog says so of each title, whose picture is a wide one',
    () async {
      final wide = await titles('movie/wide');
      expect(wide, isNotEmpty);
      expect(
        wide.map((title) => title['posterShape']),
        everyElement('landscape'),
      );
      expect(wide.first['poster'], endsWith('/backdrop/1.png'));
    },
  );

  test('doubles come in one page and across two', () async {
    final first = await titles('movie/doubles');
    final second = await titles('movie/doubles', extra: 'skip=20');
    expect(_numbersOf(first), [1, ..._run(1, 19)]);
    expect(_numbersOf(second), _run(19, 30));
  });

  test('a stuck catalog takes skip and answers its first page again', () async {
    final first = await titles('movie/stuck');
    expect(_numbersOf(first), _run(1, 20));
    expect(await titles('movie/stuck', extra: 'skip=20'), first);
  });

  test('an empty catalog has no title, nor has one that needs a search or a '
      'genre and gets none', () async {
    expect(await titles('movie/empty'), isEmpty);
    expect(await titles('movie/search'), isEmpty);
    expect(await titles('movie/by-genre'), isEmpty);
    expect(_numbersOf(await titles('movie/search', extra: 'search=fILM%201')), [
      1,
      ..._run(10, 19),
    ]);
    expect(
      await titles(
        'movie/by-genre',
        extra: 'genre=${Uri.encodeComponent(stremioStandInGenres.first)}',
      ),
      isNotEmpty,
    );
  });

  test('a slow catalog keeps a request waiting until it is released, while the '
      'others answer', () async {
    var answered = false;
    final slow = titles('movie/slow').whenComplete(() => answered = true);
    await _until(() => standIn.waiting == 1);
    expect(await titles('movie/wide'), isNotEmpty);
    expect(answered, isFalse);

    standIn.release('movie/slow');
    expect(_numbersOf(await slow), _run(1, 20));
    expect(standIn.waiting, 0);
    expect(await titles('movie/slow'), hasLength(20));
    expect(() => standIn.release('movie/wide'), throwsArgumentError);
  });

  test('a failing catalog answers 500 until it is mended', () async {
    for (var n = 0; n < 2; n++) {
      final failed = await get('catalog/movie/failing.json');
      expect(failed.statusCode, HttpStatus.internalServerError);
    }
    expect(await titles('movie/wide'), isNotEmpty);
    standIn.mend('movie/failing');
    expect(await titles('movie/failing'), hasLength(20));
    expect(() => standIn.mend('movie/wide'), throwsArgumentError);
  });

  test('failNext fails the next requests, whatever they ask', () async {
    standIn.failNext(
      HttpStatus.serviceUnavailable,
      times: 2,
      headers: {'retry-after': '7'},
      body: 'busy',
    );
    for (final path in ['manifest.json', 'catalog/movie/wide.json']) {
      final failed = await get(path);
      expect(failed.statusCode, HttpStatus.serviceUnavailable);
      expect(failed.headers.value('retry-after'), '7');
      expect(failed.data, 'busy');
    }
    expect(await titles('movie/wide'), isNotEmpty);
  });

  test('another catalog, resource or key is a 404', () async {
    for (final path in [
      'catalog/movie/none.json',
      'catalog/series/wide.json',
      'catalog/movie/popular',
      'catalog/movie.json',
      'catalog/movie/popular/skip=20/more.json',
      'meta/movie/stand-in:movie:1.json',
      '/another/manifest.json',
      '/another/catalog/movie/wide.json',
    ]) {
      expect((await get(path)).statusCode, HttpStatus.notFound, reason: path);
    }
  });

  test('requests tells what was asked, and nothing it gives names the '
      'key', () async {
    final manifest = await get('manifest.json');
    await titles('movie/popular', extra: 'skip=100');
    await get('catalog/movie/failing.json');
    await get('catalog/movie/none.json');
    expect(
      [
        for (final request in standIn.requests)
          '${request.method} ${request.path} ${request.status}',
      ],
      [
        'GET /manifest.json 200',
        'GET /catalog/movie/popular/skip=100.json 200',
        'GET /catalog/movie/failing.json 500',
        'GET /catalog/movie/none.json 404',
      ],
    );
    // Truth values, so that a failure prints no key.
    expect(standIn.manifestUrl.contains('/${standIn.key}/'), isTrue);
    final given = [
      ...standIn.requests,
      manifest.data,
      ...await titles('movie/popular'),
    ].join('\n');
    expect(given.contains(standIn.key), isFalse);
  });

  test("a test's own add-on has its name, its key and its catalogs", () async {
    final own = await StremioStandIn.start(
      key: 'a key/with ä',
      name: 'Stand-in Other',
      catalogs: const [
        StremioStandInCatalog(
          'channel',
          'all',
          name: 'Stand-in All',
          titles: 217,
          pageSize: 97,
          shape: 'square',
        ),
      ],
    );
    addTearDown(own.close);
    final manifest = (await get('manifest.json', of: own)).data as _Json;
    expect(manifest['name'], 'Stand-in Other');
    final first = (await get('manifest.json')).data as _Json;
    expect(manifest['id'], isNot(first['id']), reason: 'an add-on of its own');
    expect(manifest['types'], ['channel']);
    final last = await titles('channel/all', extra: 'skip=194', of: own);
    expect(_numbersOf(last), _run(195, 217));
    expect(last.first['name'], 'Stand-in channel 195');
    expect(last.first['posterShape'], 'square');
    expect(own.requests.last.path, '/catalog/channel/all/skip=194.json');
  });

  test('start refuses an empty key', () async {
    await expectLater(StremioStandIn.start(key: ''), throwsArgumentError);
  });

  test('close ends a request that waits', () async {
    final slow = expectLater(
      get('catalog/movie/slow.json'),
      throwsA(isA<DioException>()),
    );
    await _until(() => standIn.waiting == 1);
    await standIn.close();
    await slow;
  });

  test('told to, it answers the pages of its titles, their pictures where a '
      'test has them', () async {
    final art = Uri.parse('http://127.0.0.1:9/art');
    final own = await StremioStandIn.start(art: art, titlePages: true);
    addTearDown(own.close);
    final manifest = (await get('manifest.json', of: own)).data as _Json;
    expect(manifest['resources'], ['catalog', 'meta']);

    Future<_Json> page(String type, int n) async {
      final answer = await get('meta/$type/stand-in:$type:$n.json', of: own);
      expect(answer.statusCode, HttpStatus.ok, reason: '$type $n');
      return (answer.data as _Json)['meta'] as _Json;
    }

    final listed = (await titles('movie/popular', of: own)).first;
    final film = await page('movie', 1);
    expect(film, containsPair('description', isNotEmpty));
    expect(film..remove('description'), listed);
    expect(film['poster'], '$art/poster/1.png');
    expect(film['background'], '$art/backdrop/1.png');
    expect(film, isNot(contains('videos')));
    // The highest number any of the type's catalogs has.
    expect((await page('movie', 250))['name'], 'Stand-in Film 250');

    final series = await page('series', 40);
    expect(
      [for (final episode in _listOf(series, 'videos')) episode['id']],
      ['stand-in:series:40:1:1', 'stand-in:series:40:1:2'],
    );
    for (final missing in ['movie/stand-in:movie:251', 'movie/tt1', 'movie']) {
      final answer = await get('meta/$missing.json', of: own);
      expect(answer.statusCode, HttpStatus.notFound, reason: missing);
    }

    // It has no pages until it is told to.
    final answer = await get('meta/movie/stand-in:movie:1.json');
    expect(answer.statusCode, HttpStatus.notFound);
  });
}
