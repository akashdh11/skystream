// What "For you" asks TMDB of one title (batch 2, part E): what the title is, and
// what TMDB recommends after it, without titles for adults.
//
// Every title is made up, and so is the key, which no check prints.
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show TmdbKind;
import 'package:sky_data/sky_data.dart'
    show TmdbClient, TmdbNotFound, TmdbRelated;
import 'package:sky_net/sky_net.dart' show MemoryHttpCacheStore;
import 'package:sky_test/sky_test.dart' show ScriptedAdapter, ScriptedAnswer;

import '../support/metadata_rig.dart';

const _key = 'made-up-key-of-the-related-tests';

({TmdbClient client, ScriptedAdapter adapter}) _rig(List<Object> answers) {
  final adapter = ScriptedAdapter();
  for (final answer in answers) {
    adapter.enqueue(
      answer is int
          ? ScriptedAnswer.json(const <String, Object?>{}, status: answer)
          : ScriptedAnswer.json(answer),
    );
  }
  final dio = metadataDio(adapter: adapter, cache: MemoryHttpCacheStore());
  addTearDown(() => dio.close(force: true));
  return (
    client: TmdbClient(dio: () => dio, apiKey: () => _key),
    adapter: adapter,
  );
}

Map<String, Object?> _film(
  int id, {
  Object? kind = 'movie',
  Object? adult = false,
}) => {
  'id': id,
  'media_type': kind,
  'adult': adult,
  'title': 'Film $id',
  'name': 'Series $id',
  'poster_path': '/p$id.jpg',
  'release_date': '2021-05-01',
  'genre_ids': [18, 'x', 35],
  'original_language': 'kn',
};

Map<String, Object?> _answer({
  Object? adult = false,
  List<Object?> after = const [],
}) => {
  'id': 7,
  'title': 'The Film',
  'original_title': 'ಆ ಚಿತ್ರ',
  'release_date': '2020-02-03',
  'original_language': 'kn',
  'adult': adult,
  'genres': [
    {'id': 18, 'name': 'Drama'},
    {'name': 'none'},
  ],
  'recommendations': {'results': after},
};

void main() {
  setUp(holdToLoopback);

  test(
    'it asks for the title and what is recommended in one request',
    () async {
      final (:client, :adapter) = _rig([_answer()]);
      final related = await client.related(TmdbKind.movie, 7);

      final asked = adapter.calls.single.uri;
      expect(asked.path, '/3/movie/7');
      expect(asked.queryParameters['append_to_response'], 'recommendations');
      expect(
        related,
        const TmdbRelated(
          kind: TmdbKind.movie,
          id: 7,
          title: 'The Film',
          originalTitle: 'ಆ ಚಿತ್ರ',
          year: 2020,
          originalLanguage: 'kn',
          genres: {18},
        ),
      );
    },
  );

  test('films and series come as they are listed, and neither a title for '
      'adults nor a person', () async {
    final (:client, adapter: _) = _rig([
      _answer(
        after: [
          _film(3),
          _film(4, adult: true),
          _film(5, kind: 'tv'),
          _film(6, kind: 'person'),
          'nothing',
          _film(8, kind: null),
        ],
      ),
    ]);
    final related = await client.related(TmdbKind.movie, 7);
    expect(
      [for (final it in related.titles) (it.item.kind, it.item.id)],
      [(TmdbKind.movie, 3), (TmdbKind.tv, 5)],
    );
    expect(related.titles.first.genres, {18, 35});
    expect(related.titles.first.item.originalLanguage, 'kn');
  });

  test('a title for adults says so', () async {
    final (:client, adapter: _) = _rig([_answer(adult: true)]);
    expect((await client.related(TmdbKind.movie, 7)).isAdult, isTrue);
  });

  test('a second question of the week is answered from the cache', () async {
    final (:client, :adapter) = _rig([_answer()]);
    final first = await client.related(TmdbKind.movie, 7);
    await pumpEventQueue();
    expect(await client.related(TmdbKind.movie, 7), first);
    expect(adapter.calls, hasLength(1));
  });

  test('a title that TMDB lacks is not found', () async {
    final (:client, adapter: _) = _rig([404]);
    await expectLater(
      client.related(TmdbKind.movie, 7),
      throwsA(isA<TmdbNotFound>()),
    );
  });
}
