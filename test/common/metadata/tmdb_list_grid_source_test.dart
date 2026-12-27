// Plan 3F, Task 3F-4 (Rulings 3F-3 and 3F-4; Review Focus 2): the grid of a
// TMDB list, as a TMDB row's View all opens it. gridSourceProvider gives a
// TmdbListGrid a TmdbListGridSource:
// - page n asks TMDB's page n + 1 of the list, with the target's genre, year
//   and least rating and the Explore language's part, in en-US whatever the
//   app's language; its items are tmdbBrowseItemOf's, and more is TMDB's
//   hasMore;
// - its title is the target's name, else the row's title in the app's
//   language as it is read; two caption lines, no subtitle, no filter;
// - a list that names no TmdbList, or a genre that isn't a decimal id, has
//   UnavailableGridSource;
// - no key, a refused key and a not-found give GridUnavailable; TmdbOffline,
//   a TMDB 403 that is no bot check among them, gives
//   GridFetchFailed(offline), and any other failure GridFetchFailed(other);
//   a cancel goes on as it is;
// - it reads TMDB's client at each call: a page asked after the client is
//   built again lands, through the new one (Task 3F-4's fix round 1; Ruling
//   3F-49, M1);
// - under the grid page's controller, a later page that fails keeps the
//   pages before it, with Retry (R3-49);
// - neither its toString nor its failures hold an address or the key.
//
// Every case runs over TMDB's stand-in on the loopback, with 100 films,
// through the app's own providers (metadataContainer), under test(): with a
// binding for the memory-pressure bus, its sockets held to the loopback,
// talker's history emptied before and after, and debugPrint silenced. The
// person's key is the stand-in's. Every key and address is made up, and none
// is printed: a request's query is compared without its key, and a text that
// could hold one by truth values alone.
import 'dart:ui' show Locale;

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderContainer;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart'
    show MultimediaContentType, TmdbConfig, TmdbKind, TmdbListGrid, TmdbTitle;
import 'package:sky_data/sky_data.dart' show MetadataCancelled, TmdbList;
import 'package:sky_extensions/sky_extensions.dart' show CallScope;
import 'package:sky_test/sky_test.dart' show StandInRequest, TmdbStandIn;
import 'package:skystream/common/browse/browse_item.dart';
import 'package:skystream/common/browse/grid_page_controller.dart';
import 'package:skystream/common/browse/grid_page_state.dart';
import 'package:skystream/common/browse/grid_source.dart';
import 'package:skystream/common/browse/grid_sources.dart';
import 'package:skystream/common/extensions/failure_reason.dart'
    show FailureReason;
import 'package:skystream/common/l10n/app_locale.dart'
    show AppLocale, appLocaleProvider;
import 'package:skystream/common/metadata/explore_row_titles.dart'
    show exploreTmdbRowTitleOf;
import 'package:skystream/common/metadata/metadata_providers.dart'
    show tmdbClientProvider;
import 'package:skystream/common/metadata/tmdb_list_grid_source.dart';
import 'package:skystream/core/logger/app_logger.dart' show talker;
import 'package:skystream/l10n/generated/app_localizations.dart'
    show lookupAppLocalizations;
import 'package:skystream/l10n/generated/app_localizations_en.dart';

import '../../support/loopback_only.dart';
import '../../support/metadata_container.dart';
import '../../support/recording_clearance_hook.dart';
import '../../support/test_logging.dart' show expectLogHoldsNone;

final _l10n = AppLocalizationsEn();

/// The one key the stand-in takes, set as the person's: made up, never a
/// real key.
const _madeUpKey = 'made-up-3f-4-tmdb-key';

/// A key the stand-in refuses, set as the person's: made up too.
const _madeUpRefusedKey = 'made-up-3f-4-refused-key';

/// `TmdbConfig` with neither the person's key nor Nuvio's.
void _forgetKeys() {
  TmdbConfig.setUserApiKey(null);
  TmdbConfig.setNuvioApiKey(null);
}

/// The app's language, which [moveTo] moves while the app runs, as Settings
/// would.
final class _AppLocale extends AppLocale {
  _AppLocale(this._first);

  final Locale _first;

  @override
  Locale build() => _first;

  /// Moves the app to [locale].
  void moveTo(Locale locale) => state = locale;
}

/// The grid's page [page], counted from 0, under [scope], as the grid page
/// asks it: after the 20 items of each page before it.
GridRequest _page(int page, {CallScope? scope}) => GridRequest(
  page: page,
  loaded: page * 20,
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

/// A [GridFetchFailed] for [reason].
Matcher _fetchFailed(FailureReason reason) => isA<GridFetchFailed>().having(
  (failure) => failure.reason,
  'reason',
  reason,
);

/// [request]'s query without its `api_key`, so that a failed comparison
/// prints no key.
Map<String, String> _withoutKey(StandInRequest request) =>
    Map.of(request.query)..remove('api_key');

/// Waits until [done] holds, for at most 10 s.
Future<void> _until(bool Function() done) async {
  final deadline = DateTime.now().add(const Duration(seconds: 10));
  while (!done()) {
    if (DateTime.now().isAfter(deadline)) fail('timed out waiting');
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late TmdbStandIn tmdb;
  late RecordingClearanceHook hook;

  setUp(() async {
    final printing = debugPrint;
    debugPrint = (String? message, {int? wrapWidth}) {};
    addTearDown(() => debugPrint = printing);
    talker.cleanHistory();
    addTearDown(talker.cleanHistory);
    // flutter_test answers every HttpClient's request with a 400 once its
    // binding is up: the client gets real sockets, the loopback's alone.
    holdSocketsToLoopback();
    _forgetKeys();
    addTearDown(_forgetKeys);
    tmdb = await TmdbStandIn.start(key: _madeUpKey, movies: 100);
    addTearDown(tmdb.close);
    hook = RecordingClearanceHook();
    TmdbConfig.setUserApiKey(_madeUpKey);
  });

  /// The app's providers over [tmdb], in [locale] unless [language] is given
  /// to move it.
  ProviderContainer app({
    Locale locale = const Locale('en'),
    _AppLocale? language,
  }) => metadataContainer(
    tmdb: tmdb,
    hook: hook,
    overrides: [
      appLocaleProvider.overrideWith(() => language ?? _AppLocale(locale)),
    ],
  );

  /// [target]'s source, as gridSourceProvider gives it to the grid page:
  /// listened to for the rest of the test.
  GridSource sourceOf(ProviderContainer container, TmdbListGrid target) =>
      container.listen(gridSourceProvider(target), (_, _) {}).read();

  /// Each request the stand-in answered: its path, its page and its status.
  List<String> asked() => [
    for (final request in tmdb.requests)
      '${request.path} ${request.query['page']} ${request.status}',
  ];

  test("page 0 asks the list's page 1 with the target's filters in en-US, "
      'gives its items as BrowseItems, and more while hasMore', () async {
    // The app in Hindi: TMDB's titles are asked in en-US all the same.
    final container = app(locale: const Locale('hi'));
    const filtered = TmdbListGrid(
      'popularMovies',
      genre: '101',
      year: 2008,
      minRating: 7.0,
      name: 'Popular movies',
    );
    final page = await sourceOf(container, filtered).fetch(_page(0));
    final request = tmdb.requests.single;
    expect(request.path, '/3/discover/movie');
    final query = _withoutKey(request);
    expect(query['page'], '1');
    expect(query['language'], 'en-US');
    expect(query['with_genres'], '101');
    expect(query['primary_release_year'], '2008');
    expect(query['vote_average.gte'], '7.0');
    // The Explore language is en-US's, which filters by none.
    expect(query.containsKey('with_original_language'), isFalse);
    // The stand-in's films of genre 101 out in 2008 and rated 7 or more,
    // the most popular first, each as tmdbBrowseItemOf gives it.
    expect(
      [for (final item in page.items) item.title],
      ['Stand-in Film 4', 'Stand-in Film 24', 'Stand-in Film 44'],
    );
    expect(
      page.items.first,
      BrowseItem(
        title: 'Stand-in Film 4',
        target: const TmdbTitle(TmdbKind.movie, 4, name: 'Stand-in Film 4'),
        posterUrl: '${tmdb.images}/w500/poster/m4.png',
        backdropUrl: '${tmdb.images}/w1280/backdrop/m4.png',
        type: MultimediaContentType.movie,
        year: 2008,
        score: 9.8,
      ),
    );
    // TMDB's only page: no more.
    expect(page.more, isFalse);

    // The list unfiltered: its 100 films in five pages, more after each but
    // the last.
    final all = sourceOf(container, const TmdbListGrid('popularMovies'));
    final first = await all.fetch(_page(0));
    expect(
      [for (final item in first.items) item.title],
      [for (var id = 1; id <= 20; id++) 'Stand-in Film $id'],
    );
    expect(first.more, isTrue);
    final last = await all.fetch(_page(4));
    expect(
      [for (final item in last.items) item.title],
      [for (var id = 81; id <= 100; id++) 'Stand-in Film $id'],
    );
    expect(last.more, isFalse);
    expect(asked(), [
      '/3/discover/movie 1 200',
      '/3/discover/movie 1 200',
      '/3/discover/movie 5 200',
    ]);
    for (final request in tmdb.requests) {
      expect(_withoutKey(request)['language'], 'en-US');
    }
  });

  test('a language other than en-US filters by its part, and page n asks '
      'page n + 1', () async {
    final container = app();

    // Hindi: the stand-in's 33 Hindi films, every third, in two pages.
    final hindi = sourceOf(
      container,
      const TmdbListGrid('popularMovies', language: 'hi-IN'),
    );
    final second = await hindi.fetch(_page(1));
    final askedHindi = _withoutKey(tmdb.requests.last);
    expect(tmdb.requests.last.path, '/3/discover/movie');
    expect(askedHindi['with_original_language'], 'hi');
    expect(askedHindi['page'], '2');
    expect(askedHindi['language'], 'en-US');
    expect(
      [for (final item in second.items) item.title],
      [for (var id = 63; id <= 99; id += 3) 'Stand-in Film $id'],
    );
    expect(second.more, isFalse);

    // Kannada, `kn`: none of the stand-in's films, so an empty page.
    final kannada = sourceOf(
      container,
      const TmdbListGrid('topRatedMovies', language: 'kn-IN'),
    );
    final fourth = await kannada.fetch(_page(3));
    final askedKannada = _withoutKey(tmdb.requests.last);
    expect(askedKannada['with_original_language'], 'kn');
    expect(askedKannada['page'], '4');
    expect(fourth.items, isEmpty);
    expect(fourth.more, isFalse);

    // A list with a path of its own asks discover once a language filters
    // it, as TMDB's client chooses.
    final onTheAir = sourceOf(
      container,
      const TmdbListGrid('onTheAirTv', language: 'hi-IN'),
    );
    final series = await onTheAir.fetch(_page(0));
    expect(tmdb.requests.last.path, '/3/discover/tv');
    expect(_withoutKey(tmdb.requests.last)['with_original_language'], 'hi');
    expect(_withoutKey(tmdb.requests.last)['page'], '1');
    expect(series.items, isNotEmpty);
    expect(
      series.items.every((item) => item.type == MultimediaContentType.series),
      isTrue,
    );
  });

  test("the title is the target's name, else the row's title in the app's "
      'language; two caption lines, no subtitle, no filters', () {
    final language = _AppLocale(const Locale('en'));
    final container = app(language: language);
    final en = lookupAppLocalizations(const Locale('en'));
    final hi = lookupAppLocalizations(const Locale('hi'));

    final named = sourceOf(
      container,
      const TmdbListGrid('popularMovies', name: 'Popular picks'),
    );
    final unnamed = sourceOf(container, const TmdbListGrid('popularMovies'));
    expect(named.title, 'Popular picks');
    expect(unnamed.title, exploreTmdbRowTitleOf(TmdbList.popularMovies, en));
    for (final source in [named, unnamed]) {
      expect(source.subtitle, isNull);
      expect(source.filters, isEmpty);
      expect(source.initialFilter, isNull);
      expect(source.captionLines, 2);
    }
    // Each list's own row title, the hero's list among them.
    for (final list in TmdbList.values) {
      expect(
        sourceOf(container, TmdbListGrid(list.name)).title,
        exploreTmdbRowTitleOf(list, en),
        reason: list.name,
      );
    }

    // The app's language moves: the same source reads Hindi's title as it
    // is read, and a name stays as given.
    language.moveTo(const Locale('hi'));
    expect(unnamed.title, exploreTmdbRowTitleOf(TmdbList.popularMovies, hi));
    expect(
      unnamed.title,
      isNot(exploreTmdbRowTitleOf(TmdbList.popularMovies, en)),
    );
    expect(named.title, 'Popular picks');
    expect(tmdb.requests, isEmpty, reason: 'a header asks nothing');
  });

  // Plan 3S, decision 18: narrowed, that list is the newest series.
  test('the series airing today are "New TV Shows" once a filter or a '
      'language narrows the grid', () {
    final container = app();
    String? titleOf(TmdbListGrid target) => sourceOf(container, target).title;
    for (final target in const [
      TmdbListGrid('airingTodayTv', genre: '10762'),
      TmdbListGrid('airingTodayTv', year: 2024),
      TmdbListGrid('airingTodayTv', minRating: 7),
      TmdbListGrid('airingTodayTv', language: 'kn-IN'),
    ]) {
      expect(titleOf(target), _l10n.newTVShows, reason: '$target');
    }
    // A language the table doesn't list filters by nothing.
    for (final target in const [
      TmdbListGrid('airingTodayTv'),
      TmdbListGrid('airingTodayTv', language: 'en-US'),
      TmdbListGrid('airingTodayTv', language: 'xx-YY'),
    ]) {
      expect(titleOf(target), _l10n.exploreAiringToday, reason: '$target');
    }
  });

  test('no key, a refused key and a title TMDB lacks each give '
      'GridUnavailable', () async {
    final container = app();
    final source = sourceOf(container, const TmdbListGrid('popularMovies'));

    // No key: nothing is asked.
    _forgetKeys();
    expect(await _failureOf(source.fetch(_page(0))), isA<GridUnavailable>());
    expect(tmdb.requests, isEmpty);

    // A key TMDB refuses: a 401.
    TmdbConfig.setUserApiKey(_madeUpRefusedKey);
    expect(await _failureOf(source.fetch(_page(0))), isA<GridUnavailable>());

    // TMDB lacks what is asked: a 404.
    TmdbConfig.setUserApiKey(_madeUpKey);
    tmdb.failNext(404);
    expect(await _failureOf(source.fetch(_page(0))), isA<GridUnavailable>());
    expect(asked(), ['/3/discover/movie 1 401', '/3/discover/movie 1 404']);
  });

  test("a list that names no TmdbList, or a genre that isn't a decimal id, "
      'gives UnavailableGridSource', () async {
    final container = app();
    for (final target in const [
      // Ruling 3B-35's case: no TmdbList is named `popular`.
      TmdbListGrid('popular'),
      TmdbListGrid('PopularMovies'),
      TmdbListGrid('popularMovies '),
      TmdbListGrid('popularMovies', genre: 'Action'),
      TmdbListGrid('popularMovies', genre: '28.0'),
      TmdbListGrid('popularMovies', genre: '-28'),
      TmdbListGrid('popularMovies', genre: '+28'),
      TmdbListGrid('popularMovies', genre: ' 28'),
      TmdbListGrid('popularMovies', genre: '0x1c'),
      TmdbListGrid('popularMovies', genre: '99999999999999999999'),
    ]) {
      final source = sourceOf(container, target);
      expect(source, isA<UnavailableGridSource>(), reason: '$target');
      expect(
        await _failureOf(source.fetch(_page(0))),
        isA<GridUnavailable>(),
        reason: '$target',
      );
    }
    // The targets they spoil have a source of their own, each list.
    expect(
      sourceOf(container, const TmdbListGrid('popularMovies', genre: '28')),
      isA<TmdbListGridSource>(),
    );
    for (final list in TmdbList.values) {
      expect(
        sourceOf(container, TmdbListGrid(list.name)),
        isA<TmdbListGridSource>(),
        reason: list.name,
      );
    }
    expect(tmdb.requests, isEmpty, reason: 'nothing is asked');
  });

  // Ruling 3F-4's failures, the 403's by Ruling 3F-35. A 5xx is TmdbOffline
  // in sky_data's triage (`metadataOutcomeOf`'s row 3, pinned by
  // tmdb_client_test.dart's "a 500 three times is offline, after sky_net's
  // two retries"), so a 500 reads offline here; an answer the client can't
  // read, a 400, is the other failure beside the 429.
  test('offline gives GridFetchFailed(offline), and a 400 or a 429 '
      'GridFetchFailed(other)', () async {
    final container = app();
    final source = sourceOf(container, const TmdbListGrid('popularMovies'));
    Future<Object?> failure() => _failureOf(source.fetch(_page(0)));

    // A 403 that is no bot check: a network or a region refusing TMDB,
    // TmdbBlocked, read as offline as every TmdbOffline is.
    tmdb.failNext(403);
    expect(await failure(), _fetchFailed(FailureReason.offline));
    // An outage: a 500 that asks a longer wait than sky_net's retries take,
    // so none is sent again.
    tmdb.failNext(500, headers: const {'retry-after': '30'});
    expect(await failure(), _fetchFailed(FailureReason.offline));
    // TMDB asks for fewer requests, longer than sky_net waits.
    tmdb.failNext(429, headers: const {'retry-after': '30'});
    expect(await failure(), _fetchFailed(FailureReason.other));
    // A status the client can't read.
    tmdb.failNext(400);
    expect(await failure(), _fetchFailed(FailureReason.other));
    expect(asked(), [
      '/3/discover/movie 1 403',
      '/3/discover/movie 1 500',
      '/3/discover/movie 1 429',
      '/3/discover/movie 1 400',
    ]);
  });

  test('a page under a cancelled scope throws MetadataCancelled and asks '
      'nothing more', () async {
    final container = app();
    final source = sourceOf(container, const TmdbListGrid('popularMovies'));
    final scope = CallScope();
    final first = await source.fetch(_page(0, scope: scope));
    expect(first.items, hasLength(20));
    expect(scope.isCancelled, isFalse, reason: 'the page owns its scope');
    expect(tmdb.requests, hasLength(1));

    // The page cancels its scope, as when it goes: a page asked under it is
    // cut before it asks.
    scope.cancel();
    expect(
      await _failureOf(source.fetch(_page(1, scope: scope))),
      isA<MetadataCancelled>(),
    );
    // A scope cancelled before the first page: the same.
    expect(
      await _failureOf(source.fetch(_page(0, scope: CallScope()..cancel()))),
      isA<MetadataCancelled>(),
    );
    expect(tmdb.requests, hasLength(1), reason: 'nothing more is asked');
  });

  test(
    'page 1 lands after the client is built again, read at the call',
    () async {
      final container = app();
      final source = sourceOf(container, const TmdbListGrid('popularMovies'));
      final first = await source.fetch(_page(0));
      expect(first.items, hasLength(20));
      final client = container.read(tmdbClientProvider);

      // TMDB's client built again, as its provider is when its endpoints or
      // the memory-pressure bus change: the old client's provider is gone, so a
      // source that kept that client would fail its next page.
      container.invalidate(tmdbClientProvider);
      expect(container.read(tmdbClientProvider), isNot(same(client)));
      final second = await source.fetch(_page(1));
      expect(
        [for (final item in second.items) item.title],
        [for (var id = 21; id <= 40; id++) 'Stand-in Film $id'],
      );
      expect(second.more, isTrue);
      expect(asked(), ['/3/discover/movie 1 200', '/3/discover/movie 2 200']);
    },
  );

  test("under the grid page's controller, a failure after page 1 keeps page "
      '1, with Retry (R3-49)', () async {
    final container = app();
    const target = TmdbListGrid('popularMovies', name: 'Popular movies');
    final controller = gridPageControllerProvider(target, 'route-3f-4');
    final page = container.listen(controller, (_, _) {});
    await _until(() => page.read().phase != GridPhase.loading);
    final one = page.read();
    expect(one.phase, GridPhase.loaded);
    expect(one.items, hasLength(20));
    expect(one.paging, GridPaging.more);

    // Page 2 fails: an outage, a 500 that asks a longer wait than sky_net's
    // retries take.
    tmdb.failNext(500, headers: const {'retry-after': '30'});
    container.read(controller.notifier).loadMore();
    await _until(() => page.read().paging != GridPaging.loading);
    final failed = page.read();
    expect(failed.phase, GridPhase.loaded);
    expect(failed.items, one.items, reason: 'page 1 is kept');
    expect(failed.paging, GridPaging.failed);
    expect(failed.reason, FailureReason.offline);

    // Retry asks page 2 again, and it lands after page 1.
    container.read(controller.notifier).retry();
    await _until(() => page.read().paging != GridPaging.loading);
    final two = page.read();
    expect(two.phase, GridPhase.loaded);
    expect(two.items.take(20), one.items);
    expect(
      [for (final item in two.items.skip(20)) item.title],
      [for (var id = 21; id <= 40; id++) 'Stand-in Film $id'],
    );
    expect(two.paging, GridPaging.more);
    expect(asked(), [
      '/3/discover/movie 1 200',
      '/3/discover/movie 2 500',
      '/3/discover/movie 2 200',
    ]);
  });

  test("neither the source's toString nor its failures hold an address or "
      'the key', () async {
    final container = app();
    // A name holding an address with the key in its query, as a link could
    // give one.
    final source = sourceOf(
      container,
      const TmdbListGrid(
        'popularMovies',
        genre: '101',
        name: 'http://127.0.0.1:9/n?api_key=$_madeUpKey',
      ),
    );
    final failures = <Object?>[];
    for (final (status, headers) in const [
      (403, <String, String>{}),
      (500, {'retry-after': '30'}),
      (429, {'retry-after': '30'}),
      (400, <String, String>{}),
      (404, <String, String>{}),
    ]) {
      tmdb.failNext(status, headers: headers);
      failures.add(await _failureOf(source.fetch(_page(0))));
    }
    TmdbConfig.setUserApiKey(_madeUpRefusedKey);
    failures.add(await _failureOf(source.fetch(_page(0))));
    _forgetKeys();
    failures.add(await _failureOf(source.fetch(_page(0))));
    expect(failures, hasLength(7));
    expect(failures.every((failure) => failure is GridFailure), isTrue);

    final needles = [
      _madeUpKey,
      _madeUpRefusedKey,
      'api_key',
      '${tmdb.api}',
      '${tmdb.images}',
      ':${tmdb.api.port}',
    ];
    for (final text in [
      '$source',
      for (final failure in failures) '$failure',
    ]) {
      for (final needle in needles) {
        expect(text.contains(needle), isFalse);
      }
    }
    expectLogHoldsNone(needles);
  });
}
