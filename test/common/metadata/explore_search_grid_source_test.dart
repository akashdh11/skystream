// Explore's search over TMDB and AniList, as a grid's source (plan 3S, Task
// 3S-11): its pages, its end, its languages and its failures. Every case runs
// over a stand-in on the loopback through the app's own providers. The key is
// made up, and no request's address is printed.

import 'dart:convert' show jsonDecode;

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderContainer;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart'
    show AniListTitle, ExploreSearchGrid, TmdbConfig, TmdbTitle;
import 'package:sky_data/sky_data.dart' show PrefKeys;
import 'package:sky_extensions/sky_extensions.dart' show CallScope;
import 'package:sky_test/sky_test.dart'
    show AniListStandIn, ScriptedAnswer, TmdbStandIn;
import 'package:skystream/common/browse/grid_source.dart';
import 'package:skystream/common/browse/grid_sources.dart';
import 'package:skystream/common/data/data_providers.dart'
    show preferencesProvider;
import 'package:skystream/common/metadata/explore_suggestions.dart';
import 'package:skystream/core/logger/app_logger.dart' show talker;

import '../../support/loopback_only.dart';
import '../../support/metadata_container.dart';
import '../../support/recording_clearance_hook.dart';
import '../../support/search_fakes.dart' show KeyedTmdb;
import '../../support/test_logging.dart' show expectLogHoldsNone;
import '../../app/support/test_preferences.dart';

/// Made up, never a real one.
const _madeUpKey = 'made-up-key';

GridRequest _page(int page, {CallScope? scope}) => GridRequest(
  page: page,
  loaded: page * 20,
  sent: page,
  filter: null,
  scope: scope ?? CallScope(),
);

/// What [future] failed with, or null when it gave a value.
Future<Object?> _failureOf(Future<Object?> future) async {
  try {
    await future;
  } on Object catch (failure) {
    return failure;
  }
  return null;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late RecordingClearanceHook hook;

  setUp(() {
    final printing = debugPrint;
    debugPrint = (String? message, {int? wrapWidth}) {};
    addTearDown(() => debugPrint = printing);
    // flutter_test answers every HttpClient's request with a 400 once its
    // binding is up: the client gets real sockets, the loopback's alone.
    holdSocketsToLoopback();
    hook = RecordingClearanceHook();
  });

  GridSource sourceOf(ProviderContainer container, ExploreSearchGrid target) =>
      container.listen(gridSourceProvider(target), (_, _) {}).read();

  group('TMDB', () {
    late TmdbStandIn tmdb;

    setUp(() async {
      tmdb = await TmdbStandIn.start(
        key: _madeUpKey,
        movies: 30,
        series: 15,
        searchFindsAll: true,
      );
      addTearDown(tmdb.close);
      TmdbConfig.setUserApiKey(_madeUpKey);
      addTearDown(() => TmdbConfig.setUserApiKey(''));
    });

    Future<ProviderContainer> app([
      Map<String, Object> stored = const {},
    ]) async => metadataContainer(
      tmdb: tmdb,
      hook: hook,
      overrides: [
        preferencesProvider.overrideWithValue(await testPreferences(stored)),
      ],
    );

    test("its pages are the search's, in Explore's language, until the service "
        'has no more', () async {
      final container = await app({PrefKeys.exploreLanguage.name: 'kn-IN'});
      const target = ExploreSearchGrid('tmdb', 'harbor');
      final source = sourceOf(container, target);

      final first = await source.fetch(_page(0));
      final request = tmdb.requests.single;
      expect(request.path, '/3/search/multi');
      expect(request.query['query'], 'harbor');
      expect(request.query['page'], '1');
      expect(request.query['language'], 'kn-IN');
      expect(first.items, isNotEmpty);
      expect(first.items.first.target, isA<TmdbTitle>());
      expect(first.more, isTrue);

      final last = await source.fetch(_page(2));
      expect(tmdb.requests.last.query['page'], '3');
      expect(last.more, isFalse);

      expect(source, sourceOf(container, target));
      expect(source.captionLines, 2);
      expect('$source', isNot(contains('harbor')));
    });

    test(
      'a page whose titles the list has already asks the next one',
      () async {
        final source = sourceOf(
          await app(),
          const ExploreSearchGrid('tmdb', 'harbor'),
        );
        final first = await source.fetch(_page(0));
        final held = {for (final item in first.items) item.target};
        final next = await source.fetch(
          GridRequest(
            page: 0,
            loaded: 0,
            filter: null,
            scope: CallScope(),
            holds: held.contains,
          ),
        );
        expect(
          [for (final request in tmdb.requests) request.query['page']],
          ['1', '1', '2'],
        );
        expect(next.items, isNotEmpty);
        expect(
          next.items.map((item) => item.target),
          everyElement(isNot(isIn(held))),
        );
      },
    );

    test('a refused key is not available, and a service in trouble is a '
        'failure', () async {
      final source = sourceOf(
        await app(),
        const ExploreSearchGrid('tmdb', 'harbor'),
      );
      talker.cleanHistory();
      // An outage: a 500 that asks a longer wait than sky_net's retries take.
      tmdb.failNext(500, headers: const {'retry-after': '30'});
      expect(await _failureOf(source.fetch(_page(0))), isA<GridFetchFailed>());
      expectLogHoldsNone(['harbor']);
      TmdbConfig.setUserApiKey('another-made-up-key');
      expect(await _failureOf(source.fetch(_page(0))), isA<GridUnavailable>());
    });

    test('a page with no title asks the next one, and the suggestions, for '
        'which a letter asks once, do not', () async {
      final scripted = KeyedTmdb();
      for (var n = 0; n < 2; n++) {
        scripted.adapter.enqueue(
          ScriptedAnswer.json({
            'page': 1,
            'results': [
              {
                'id': 7,
                'media_type': 'person',
                'name': 'Nobody',
                'known_for': <Object?>[],
              },
            ],
            'total_pages': 3,
            'total_results': 41,
          }),
        );
      }
      final container = metadataContainer(
        hook: hook,
        overrides: [
          scripted.override,
          preferencesProvider.overrideWithValue(await testPreferences({})),
        ],
      );
      const target = ExploreSearchGrid('tmdb', 'harbor');
      final lists = await container
          .read(exploreSuggesterProvider)(target, CallScope())
          .toList();
      expect(lists, [isEmpty]);
      expect(scripted.asked, ['harbor']);

      // The second person's page, then one with titles.
      scripted.titles(['Harbor Lights']);
      final page = await sourceOf(container, target).fetch(_page(0));
      expect([for (final item in page.items) item.title], ['Harbor Lights']);
      expect(
        [
          for (final call in scripted.adapter.calls)
            call.uri.queryParameters['page'],
        ],
        ['1', '1', '2'],
      );
    });

    test('pages with no title are asked once: the next page starts after '
        'them, and five in a row end the list, not five in all', () async {
      final scripted = KeyedTmdb();
      void nobody() => scripted.adapter.enqueue(
        ScriptedAnswer.json({
          'page': 1,
          'results': [
            {
              'id': 7,
              'media_type': 'person',
              'name': 'Nobody',
              'known_for': <Object?>[],
            },
          ],
          'total_pages': 40,
          'total_results': 800,
        }),
      );
      void film(int id) => scripted.adapter.enqueue(
        ScriptedAnswer.json({
          'page': 1,
          'results': [
            {'id': id, 'media_type': 'movie', 'title': 'Harbor $id'},
          ],
          'total_pages': 40,
          'total_results': 800,
        }),
      );
      final container = metadataContainer(
        hook: hook,
        overrides: [
          scripted.override,
          preferencesProvider.overrideWithValue(await testPreferences({})),
        ],
      );
      final source = sourceOf(
        container,
        const ExploreSearchGrid('tmdb', 'harbor'),
      );

      // Pages 1 to 3 have none and 4 has one; then 5 to 7, and 8.
      var sent = 0;
      for (final (number, id) in const [11, 12].indexed) {
        for (var n = 0; n < 3; n++) {
          nobody();
        }
        film(id);
        final batch = await source.fetch(
          GridRequest(
            page: number,
            loaded: number,
            sent: sent,
            filter: null,
            scope: CallScope(),
          ),
        );
        expect(batch.items.single.title, 'Harbor $id');
        expect(batch.more, isTrue);
        sent += batch.sent;
      }
      expect(
        [
          for (final call in scripted.adapter.calls)
            call.uri.queryParameters['page'],
        ],
        ['1', '2', '3', '4', '5', '6', '7', '8'],
      );
    });

    test("the suggestions are the search's first page", () async {
      final container = await app();
      final suggest = container.read(exploreSuggesterProvider);
      final lists = await suggest(
        const ExploreSearchGrid('tmdb', 'harbor'),
        CallScope(),
      ).toList();
      // The page's twenty, less the person, whose film the page has already.
      expect(lists.single, hasLength(19));
      expect(tmdb.requests.single.path, '/3/search/multi');
    });
  });

  group('AniList', () {
    late AniListStandIn aniList;

    setUp(() async {
      aniList = await AniListStandIn.start(now: DateTime(2026, 11, 15));
      addTearDown(aniList.close);
    });

    test("its pages are the search's, named in the title language", () async {
      final container = metadataContainer(
        aniList: aniList,
        hook: hook,
        overrides: [
          preferencesProvider.overrideWithValue(
            await testPreferences({
              PrefKeys.exploreAnimeTitleLanguage.name: 'romaji',
            }),
          ),
        ],
      );
      final everything = sourceOf(
        container,
        const ExploreSearchGrid('anime', 'a'),
      );
      final page = await everything.fetch(_page(0));
      final body =
          jsonDecode(aniList.requests.single.body!) as Map<String, Object?>;
      expect((body['variables']! as Map<String, Object?>)['search'], 'a');
      expect(page.items, isNotEmpty);
      expect(page.items.first.target, isA<AniListTitle>());
      expect('$everything', contains('1 characters'));

      final next = await everything.fetch(_page(1));
      final second =
          jsonDecode(aniList.requests.last.body!) as Map<String, Object?>;
      expect((second['variables']! as Map<String, Object?>)['page'], 2);
      final shown = {for (final item in page.items) item.target};
      expect(
        shown.intersection({for (final i in next.items) i.target}),
        isEmpty,
      );

      // One the list has already, as AniList's order moved between two asks.
      final held = page.items.first.target;
      final again = await everything.fetch(
        GridRequest(
          page: 0,
          loaded: 0,
          filter: null,
          scope: CallScope(),
          holds: (title) => title == held,
        ),
      );
      expect(again.items, page.items.skip(1));

      final none = await sourceOf(
        container,
        const ExploreSearchGrid('anime', 'zqxj no such anime'),
      ).fetch(_page(0));
      expect(none.items, isEmpty);
      expect(none.more, isFalse);
    });

    test('a failure is told, its words in no log, and the next ask goes out '
        'again', () async {
      final container = metadataContainer(
        aniList: aniList,
        hook: hook,
        overrides: [
          preferencesProvider.overrideWithValue(await testPreferences({})),
        ],
      );
      final source = sourceOf(container, const ExploreSearchGrid('anime', 'a'));
      talker.cleanHistory();
      final quiet = sourceOf(
        container,
        const ExploreSearchGrid('anime', 'quietlantern'),
      );
      aniList.failNext(500, headers: const {'retry-after': '30'});
      expect(await _failureOf(quiet.fetch(_page(0))), isA<GridFetchFailed>());
      aniList.failNext(404);
      expect(await _failureOf(quiet.fetch(_page(0))), isA<GridUnavailable>());
      expectLogHoldsNone(['quietlantern']);
      expect((await source.fetch(_page(0))).items, isNotEmpty);
    });
  });

  test('a source that names none of the modes is not available, and suggests '
      'nothing', () async {
    final container = metadataContainer(
      hook: hook,
      overrides: [
        preferencesProvider.overrideWithValue(await testPreferences({})),
      ],
    );
    const search = ExploreSearchGrid('none of them', 'harbor');
    expect(
      await _failureOf(sourceOf(container, search).fetch(_page(0))),
      isA<GridUnavailable>(),
    );
    expect(
      await container
          .read(exploreSuggesterProvider)(search, CallScope())
          .toList(),
      isEmpty,
    );
  });
}
