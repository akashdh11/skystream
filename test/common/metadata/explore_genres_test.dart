// Plan 3F, Task 3F-10 (Rulings 3F-9 and 3F-11; Ruling 3F-33, M4): the genres a
// mode's filters offer, exploreGenresProvider, and TMDB's merge,
// mergeTmdbGenres.
// - TMDB's are asked in the app's language (appLocaleProvider, through
//   exploreGenreLanguageOf), never in the Explore language: films' and
//   series', merged by id, en-US names filling blanks, blanks dropped, sorted
//   by name. The merge's rules are read through mergeTmdbGenres with
//   made-up lists, and the stand-in tells what is asked: two lists in
//   English, four in Hindi, each with its language. Through the provider,
//   with the stand-in naming its genres in Hindi (nameGenres), a genre
//   named there shows its Hindi name and one blank there its en-US name:
//   the language's lists lead, and en-US's fill (Ruling 3F-67).
// - Anime's are AniList's fixed 18, at once, and ask nothing.
// - No key, or a failure, fails the provider, which Riverpod doesn't run
//   again by itself (neverRetry): the overlay's Retry row asks again.
// - A provider disposed while its genres load cancels their requests, and
//   nothing lands: no answer reaches the client's memo, so the next build
//   asks again.
//
// Every case runs over TMDB's stand-in on the loopback, through the app's own
// providers (metadataContainer), under test(): with a binding for the
// memory-pressure bus, its sockets held to the loopback, talker's history
// emptied before and after, and debugPrint silenced. The Explore language
// stored is never the app's, so a genre asked in it would show. A desk in
// front of skyDioProvider's interceptors sees each request TMDB's client
// makes, ahead of sky_net's sharing and its cache, and holds those a case
// names until it lets them go, noting whether each was cancelled. The
// stand-in's key is made up, read from it and never printed: a request's
// query is kept without it.
import 'dart:async';

import 'package:dio/dio.dart'
    show Interceptor, RequestInterceptorHandler, RequestOptions;
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter/widgets.dart' show Locale;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show TmdbConfig;
import 'package:sky_data/sky_data.dart'
    show TmdbFailure, TmdbGenreItem, TmdbNoKey;
import 'package:sky_net/sky_net.dart' show SkyNetExtra;
import 'package:sky_test/sky_test.dart' show TmdbStandIn;
import 'package:skystream/common/data/data_providers.dart'
    show preferencesProvider;
import 'package:skystream/common/l10n/app_locale.dart' show appLocaleProvider;
import 'package:skystream/common/metadata/explore_genres.dart';
import 'package:skystream/common/metadata/explore_words.dart';
import 'package:skystream/common/net/net_providers.dart' show skyDioProvider;
import 'package:skystream/core/logger/app_logger.dart' show talker;

import '../../app/support/test_preferences.dart';
import '../../support/loopback_only.dart';
import '../../support/metadata_container.dart';
import '../../support/recording_clearance_hook.dart';

/// `TmdbConfig` with neither the person's key nor Nuvio's.
void _forgetKey() {
  TmdbConfig.setUserApiKey('');
  TmdbConfig.setNuvioApiKey('');
}

/// One request TMDB's client made, as a case reads it: its path under the
/// API's root, as `/genre/movie/list`, and its query without the key, so that
/// a failed comparison prints none.
final class _Ask {
  _Ask(Uri uri)
    : path = uri.path.replaceFirst(_apiRoot, ''),
      query = Map.unmodifiable(Map.of(uri.queryParameters)..remove('api_key'));

  final String path;
  final Map<String, String> query;

  /// Its path and its language, the parts a failed comparison needs.
  @override
  String toString() => '$path ${query['language'] ?? ''}'.trim();
}

/// The stand-in's API root, which every path starts with.
final RegExp _apiRoot = RegExp('^/3');

/// A request the desk holds until the case lets it go, and whether its
/// cancel came first.
final class _Held {
  _Held(this.ask, this._go);

  final _Ask ask;
  final void Function() _go;
  bool _gone = false;

  /// Whether its cancel token was cancelled while it was held.
  bool cancelled = false;

  /// Lets it go on, as it was asked: a cancelled one goes nowhere, since
  /// dio has failed it already.
  void release() {
    if (_gone) return;
    _gone = true;
    _go();
  }
}

/// TMDB's requests as its client makes them, seen in front of
/// skyDioProvider's interceptors, ahead of sky_net's sharing and its cache:
/// each one asked ([asks]), and a hold on those a case names ([hold]).
final class _Desk extends Interceptor {
  _Desk._();

  /// A desk on [container]'s client, after dio's own content-type
  /// interceptor and ahead of sky_net's.
  factory _Desk.on(ProviderContainer container) {
    final desk = _Desk._();
    container.read(skyDioProvider).interceptors.insert(1, desk);
    return desk;
  }

  /// Every request asked, in order.
  final List<_Ask> asks = [];

  /// Every request held, in order.
  final List<_Held> held = [];

  final List<bool Function(_Ask ask)> _holds = [];

  /// Holds each request [which] takes, until [releaseAll].
  void hold(bool Function(_Ask ask) which) => _holds.add(which);

  /// Holds nothing more, and lets every held request go on.
  void releaseAll() {
    _holds.clear();
    for (final request in held) {
      request.release();
    }
  }

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    // sky_net's own sends, the shared call and its retries, go on unseen.
    if (options.extra[SkyNetExtra.internal] == true) {
      handler.next(options);
      return;
    }
    final ask = _Ask(options.uri);
    asks.add(ask);
    if (!_holds.any((which) => which(ask))) {
      handler.next(options);
      return;
    }
    final request = _Held(ask, () => handler.next(options));
    held.add(request);
    unawaited(
      options.cancelToken?.whenCancel.then((_) => request.cancelled = true),
    );
  }
}

/// Whether [ask] is one of TMDB's genre lists.
bool _isGenres(_Ask ask) => ask.path.startsWith('/genre/');

/// The genre lists the stand-in answered, each as its path and its language,
/// sorted, since a build asks its lists at once.
List<String> _genreRequests(TmdbStandIn tmdb) => [
  for (final request in tmdb.requests)
    if (request.path.startsWith('/3/genre/'))
      '${request.path.replaceFirst(_apiRoot, '')} '
          '${request.query['language'] ?? ''}',
]..sort();

/// Waits until [done] holds, for at most 10 s.
Future<void> _until(bool Function() done) async {
  final deadline = DateTime.now().add(const Duration(seconds: 10));
  while (!done()) {
    if (DateTime.now().isAfter(deadline)) fail('timed out waiting');
    await Future<void>.delayed(const Duration(milliseconds: 5));
  }
}

/// Lets what a call set going run: a request it made reaches the desk, and
/// one let go reaches the stand-in and comes back.
Future<void> _settle() =>
    Future<void>.delayed(const Duration(milliseconds: 150));

/// [mode]'s genres in [container], listened to until they land, then let go.
Future<List<ExploreGenre>> _load(
  ProviderContainer container,
  ExploreMode mode,
) async {
  final listened = container.listen(exploreGenresProvider(mode), (_, _) {});
  try {
    return await container.read(exploreGenresProvider(mode).future);
  } finally {
    listened.close();
  }
}

/// The stand-in's eight genres, films' 101 to 104 and series' 201 to 204,
/// merged and sorted by name.
const _standInGenres = [
  ExploreGenre('101', 'Stand-in Action'),
  ExploreGenre('201', 'Stand-in Animation'),
  ExploreGenre('102', 'Stand-in Comedy'),
  ExploreGenre('202', 'Stand-in Crime'),
  ExploreGenre('203', 'Stand-in Documentary'),
  ExploreGenre('103', 'Stand-in Drama'),
  ExploreGenre('204', 'Stand-in Family'),
  ExploreGenre('104', 'Stand-in Mystery'),
];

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
    _forgetKey();
    addTearDown(_forgetKey);
    tmdb = await TmdbStandIn.start();
    addTearDown(tmdb.close);
    hook = RecordingClearanceHook();
    TmdbConfig.setUserApiKey(tmdb.key);
  });

  /// The app's providers over [tmdb], in the app's language [locale], with
  /// the preferences [stored] as a platform hands them back.
  Future<ProviderContainer> app({
    Locale locale = const Locale('en'),
    Map<String, Object> stored = const {},
  }) async {
    final preferences = await testPreferences(stored);
    return metadataContainer(
      tmdb: tmdb,
      hook: hook,
      overrides: [
        preferencesProvider.overrideWithValue(preferences),
        appLocaleProvider.overrideWithBuild((ref, _) => locale),
      ],
    );
  }

  test("TMDB's genres are films' and series' merged by id in the app's "
      "language, en-US names filling blanks, blanks dropped, sorted by "
      'name', () async {
    // The merge, over made-up lists in a made-up language.
    final merged = mergeTmdbGenres(
      films: const [
        TmdbGenreItem(28, 'Aksyon'),
        // Blank here: en-US's name fills it.
        TmdbGenreItem(12, ''),
        TmdbGenreItem(16, 'Animeshan'),
        // Blank here and in en-US: dropped.
        TmdbGenreItem(99, '  '),
      ],
      series: const [
        // An id in both lists keeps the first name, the films'.
        TmdbGenreItem(16, 'Other name'),
        TmdbGenreItem(10759, 'Saahas'),
        // Blank here: the series' en-US name fills it.
        TmdbGenreItem(37, ' '),
      ],
      filmsInEnglish: const [
        TmdbGenreItem(28, 'Action'),
        TmdbGenreItem(12, 'Adventure'),
        TmdbGenreItem(16, 'Animation'),
        TmdbGenreItem(99, ''),
        // Missing from the language's lists, as TMDB's client leaves out a
        // genre whose name is blank there: en-US's name fills it.
        TmdbGenreItem(80, 'Crime'),
      ],
      seriesInEnglish: const [
        TmdbGenreItem(16, 'Animation'),
        TmdbGenreItem(10759, 'Action & Adventure'),
        TmdbGenreItem(37, 'Western'),
      ],
    );
    expect(merged, const [
      ExploreGenre('12', 'Adventure'),
      ExploreGenre('28', 'Aksyon'),
      ExploreGenre('16', 'Animeshan'),
      ExploreGenre('80', 'Crime'),
      ExploreGenre('10759', 'Saahas'),
      ExploreGenre('37', 'Western'),
    ]);
    expect(
      () => merged.add(const ExploreGenre('1', 'One')),
      throwsUnsupportedError,
    );
    // In English there is nothing to fill from: a blank is dropped.
    expect(
      mergeTmdbGenres(
        films: const [TmdbGenreItem(2, 'Beta'), TmdbGenreItem(3, '')],
        series: const [TmdbGenreItem(1, 'Alpha'), TmdbGenreItem(2, 'Bravo')],
      ),
      const [ExploreGenre('1', 'Alpha'), ExploreGenre('2', 'Beta')],
    );

    // The provider, over the stand-in, in the app's Hindi while the Explore
    // language is Kannada: the stand-in's eight, merged and sorted, asked in
    // hi-IN with en-US's beside.
    final container = await app(
      locale: const Locale('hi'),
      stored: {'explore_language': 'kn-IN'},
    );
    expect(await _load(container, ExploreMode.tmdb), _standInGenres);
    expect(_genreRequests(tmdb), [
      '/genre/movie/list en-US',
      '/genre/movie/list hi-IN',
      '/genre/tv/list en-US',
      '/genre/tv/list hi-IN',
    ]);
  });

  test('in English it asks two lists, and in Hindi four', () async {
    // English, while the Explore language is Hindi: films' and series' in
    // en-US alone.
    final english = await app(stored: {'explore_language': 'hi-IN'});
    final desk = _Desk.on(english);
    expect(await _load(english, ExploreMode.tmdb), _standInGenres);
    expect(desk.asks.where(_isGenres).map((ask) => '$ask').toList()..sort(), [
      '/genre/movie/list en-US',
      '/genre/tv/list en-US',
    ]);
    expect(_genreRequests(tmdb), [
      '/genre/movie/list en-US',
      '/genre/tv/list en-US',
    ]);

    // Hindi, while the Explore language is English: the language's two
    // lists, and en-US's two to fill their blanks.
    final before = tmdb.requests.length;
    final hindi = await app(locale: const Locale('hi'));
    final hindiDesk = _Desk.on(hindi);
    expect(await _load(hindi, ExploreMode.tmdb), _standInGenres);
    expect(
      hindiDesk.asks.where(_isGenres).map((ask) => '$ask').toList()..sort(),
      [
        '/genre/movie/list en-US',
        '/genre/movie/list hi-IN',
        '/genre/tv/list en-US',
        '/genre/tv/list hi-IN',
      ],
    );
    expect(tmdb.requests.length - before, 4);
  });

  test('in Hindi a genre shows its Hindi name, and one with none there its '
      'en-US name', () async {
    // Made up, as every name here is: films' 101 named in Hindi, and series'
    // 202 blank in Hindi, as TMDB answers a genre with no Hindi name, which
    // TMDB's client leaves out.
    tmdb.nameGenres('hi-IN', {101: 'स्टैंड-इन ऐक्शन', 202: ''});
    final hindi = await app(locale: const Locale('hi'));
    expect(await _load(hindi, ExploreMode.tmdb), [
      for (final genre in _standInGenres)
        if (genre.id != '101') genre,
      // Sorted by name, after every English one.
      const ExploreGenre('101', 'स्टैंड-इन ऐक्शन'),
    ]);
    // In English the stand-in's English names, as asked.
    final english = await app();
    expect(await _load(english, ExploreMode.tmdb), _standInGenres);
  });

  test("Anime's are the fixed 18, and ask nothing", () async {
    // With TMDB's key there, so that anything asked would be sent.
    final container = await app(locale: const Locale('hi'));
    final desk = _Desk.on(container);
    final heard = <AsyncValue<List<ExploreGenre>>>[];
    final listened = container.listen(
      exploreGenresProvider(ExploreMode.anime),
      (_, next) => heard.add(next),
      fireImmediately: true,
    );
    addTearDown(listened.close);
    // At once, with no load before.
    expect(heard, hasLength(1));
    expect(heard.single, isA<AsyncData<List<ExploreGenre>>>());
    expect(heard.single.value, kExploreAniListGenres);
    expect(heard.single.value, hasLength(18));
    await _settle();
    expect(heard, hasLength(1));
    expect(desk.asks, isEmpty);
    expect(tmdb.requests, isEmpty);

    // With no key either: AniList's genres need none.
    _forgetKey();
    final keyless = await app();
    expect(await _load(keyless, ExploreMode.anime), kExploreAniListGenres);
    expect(tmdb.requests, isEmpty);
  });

  test('no key, or a failure, fails the provider', () async {
    // No key: TmdbNoKey, and nothing sent.
    _forgetKey();
    final keyless = await app();
    final desk = _Desk.on(keyless);
    await expectLater(
      _load(keyless, ExploreMode.tmdb),
      throwsA(isA<TmdbNoKey>()),
    );
    expect(desk.asks, isEmpty);
    expect(tmdb.requests, isEmpty);

    // A failure: TMDB answers both lists 404, which sky_net doesn't retry.
    TmdbConfig.setUserApiKey(tmdb.key);
    final container = await app();
    final heard = <AsyncValue<List<ExploreGenre>>>[];
    final listened = container.listen(
      exploreGenresProvider(ExploreMode.tmdb),
      (_, next) => heard.add(next),
    );
    addTearDown(listened.close);
    tmdb.failNext(404, times: 2);
    await expectLater(
      container.read(exploreGenresProvider(ExploreMode.tmdb).future),
      throwsA(isA<TmdbFailure>()),
    );
    final failed = listened.read();
    expect(failed, isA<AsyncError<List<ExploreGenre>>>());
    expect(failed.isLoading, isFalse, reason: 'it is not retrying');
    expect(failed.error, isA<TmdbFailure>());
    expect(tmdb.requests.map((request) => request.status), [404, 404]);
    // Riverpod doesn't run it again by itself: past its first retries'
    // delays, nothing more is asked and it stays failed.
    await Future<void>.delayed(const Duration(milliseconds: 700));
    expect(tmdb.requests, hasLength(2));
    expect(listened.read(), same(failed));
    expect(heard.last, same(failed));

    // The overlay's Retry, which invalidates it: asked again, and it lands.
    container.invalidate(exploreGenresProvider(ExploreMode.tmdb));
    await _until(() => listened.read().hasValue);
    expect(listened.read().value, _standInGenres);
    expect(tmdb.requests.map((request) => request.status), [
      404,
      404,
      200,
      200,
    ]);
  });

  test('a provider disposed while its genres load cancels their requests, '
      'and nothing lands', () async {
    final container = await app(locale: const Locale('hi'));
    final desk = _Desk.on(container)..hold(_isGenres);
    final heard = <AsyncValue<List<ExploreGenre>>>[];
    final listened = container.listen(
      exploreGenresProvider(ExploreMode.tmdb),
      (_, next) => heard.add(next),
      fireImmediately: true,
    );
    await _until(() => desk.held.length == 4);
    expect(listened.read(), isA<AsyncLoading<List<ExploreGenre>>>());
    expect(desk.held.any((request) => request.cancelled), isFalse);

    // The overlay closes mid-load: its listen goes, and the provider is
    // disposed with it.
    listened.close();
    await container.pump();
    await _settle();
    expect(
      [for (final request in desk.held) request.cancelled],
      [true, true, true, true],
      reason: 'each of ${desk.held} was cancelled',
    );
    // Let go, they go nowhere: dio has failed them already.
    desk.releaseAll();
    await _settle();
    expect(_genreRequests(tmdb), isEmpty);
    expect(heard, [isA<AsyncLoading<List<ExploreGenre>>>()]);

    // Nothing landed in the client's memo either: the next build asks its
    // four lists again, and lands.
    expect(await _load(container, ExploreMode.tmdb), _standInGenres);
    expect(_genreRequests(tmdb), hasLength(4));
    expect(desk.asks.where(_isGenres), hasLength(8));
  });
}
