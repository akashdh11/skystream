// What the suites of plan 3S's Task 3S-5 share of Explore's feed: the app's
// own metadata providers over TMDB's and AniList's stand-ins on the loopback,
// each request their clients make, by what it asks ([ExploreApp.asks]), and
// the network under sky_net's sharing and its cache, which a case cuts,
// scripts or holds by what is asked ([Wire]).
//
// A case names a request by its list, as `popularMovies`, whichever address
// TMDB's client gives it: never by its query, which holds the key. The key is
// the stand-in's own made-up one, read from it and never printed.
import 'dart:async';
import 'dart:convert' show jsonEncode;
import 'dart:io' show SocketException;
import 'dart:typed_data' show Uint8List;

import 'package:clock/clock.dart';
import 'package:dio/dio.dart'
    show
        Headers,
        HttpClientAdapter,
        Interceptor,
        RequestInterceptorHandler,
        RequestOptions,
        ResponseBody;
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show TmdbConfig, TmdbKind;
import 'package:sky_data/sky_data.dart' show AniListSection, aniListSeasonOf;
import 'package:sky_net/sky_net.dart' show SkyNetExtra;
import 'package:sky_test/sky_test.dart' show AniListStandIn, TmdbStandIn;
import 'package:skystream/common/data/data_providers.dart'
    show preferencesProvider;
import 'package:skystream/common/metadata/explore_feed.dart';
import 'package:skystream/common/metadata/explore_words.dart';
import 'package:skystream/common/net/net_providers.dart' show skyDioProvider;
import 'package:skystream/core/logger/app_logger.dart' show talker;

import '../../../app/support/test_preferences.dart';
import '../../../support/loopback_only.dart';
import '../../../support/metadata_container.dart';
import '../../../support/recording_clearance_hook.dart';

/// Both stand-ins for one test, started in its `setUp`: TMDB's with its own
/// made-up key as the person's, the sockets held to the loopback, and the
/// logs kept quiet and empty.
final class ExploreStandIns {
  ExploreStandIns._(this.tmdb, this.aniList);

  static Future<ExploreStandIns> start() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final printing = debugPrint;
    debugPrint = (String? message, {int? wrapWidth}) {};
    addTearDown(() => debugPrint = printing);
    talker.cleanHistory();
    addTearDown(talker.cleanHistory);
    holdSocketsToLoopback();
    _forgetKeys();
    addTearDown(_forgetKeys);
    final tmdb = await TmdbStandIn.start();
    addTearDown(tmdb.close);
    final aniList = await AniListStandIn.start();
    addTearDown(aniList.close);
    TmdbConfig.setUserApiKey(tmdb.key);
    return ExploreStandIns._(tmdb, aniList);
  }

  static void _forgetKeys() {
    TmdbConfig.setUserApiKey('');
    TmdbConfig.setNuvioApiKey('');
  }

  final TmdbStandIn tmdb;
  final AniListStandIn aniList;

  /// The app's providers over both, with the preferences [stored] and the
  /// case's own [overrides], and Explore shown.
  Future<ExploreApp> open([
    Map<String, Object> stored = const {},
    List<Override> overrides = const [],
  ]) async {
    final preferences = await testPreferences(stored);
    return ExploreApp._(
      metadataContainer(
        tmdb: tmdb,
        aniList: aniList,
        hook: RecordingClearanceHook(),
        overrides: [
          preferencesProvider.overrideWithValue(preferences),
          ...overrides,
        ],
      ),
    )..show();
  }
}

/// Explore's feed as a case drives it: what its clients ask, every state it
/// gives, and Explore shown ([show]) until it is left ([leave]).
final class ExploreApp {
  ExploreApp._(this.container) {
    final dio = container.read(skyDioProvider);
    // After dio's own content-type interceptor, ahead of sky_net's.
    dio.interceptors.insert(1, _Desk(asks));
    dio.httpClientAdapter = wire = Wire._(dio.httpClientAdapter);
    container.listen<ExploreFeedState>(
      exploreFeedProvider,
      (_, next) => states.add(next),
      weak: true,
    );
  }

  final ProviderContainer container;

  /// What each request the clients made asked, in order, answered by the
  /// cache or shared though it may be.
  final List<String> asks = [];

  /// The network under the clients.
  late final Wire wire;

  /// Each state the feed gave, in order.
  final List<ExploreFeedState> states = [];

  ProviderSubscription<ExploreFeedState>? _listener;

  /// The feed, as Explore's controller calls it.
  late final ExploreFeed feed = container.read(exploreFeedProvider.notifier);

  ExploreFeedLive get live => states.last as ExploreFeedLive;
  ExploreModeFeed get tmdb => live.tmdb;
  ExploreModeFeed get anime => live.anime;

  /// The lists asked: every ask but a title's details or its mapping.
  List<String> get lists => [
    for (final ask in asks)
      if (!isArt(ask)) ask,
  ];

  /// How often the list [list] was asked.
  int timesAsked(String list) => asks.where((ask) => ask == list).length;

  /// Forgets what was asked and what reached the network so far.
  void forgetAsks() {
    asks.clear();
    wire.calls.clear();
    wire.cancelled.clear();
  }

  /// Explore shows: the feed is listened to, as its controller listens.
  void show() => _listener ??= container.listen(exploreFeedProvider, (_, _) {});

  /// Explore is left, its listener gone.
  void leave() {
    _listener?.close();
    _listener = null;
  }

  /// The page builds the slots of [rows] of [mode].
  void build(Iterable<int> rows, {ExploreMode mode = ExploreMode.tmdb}) {
    for (final row in rows) {
      feed.slotBuilt(mode, row);
    }
  }

  /// The slots of [rows] of [mode] scroll away.
  void scrollAway(Iterable<int> rows, {ExploreMode mode = ExploreMode.tmdb}) {
    for (final row in rows) {
      feed.slotGone(mode, row);
    }
  }

  /// Waits until nothing of [mode] loads.
  Future<void> untilLanded([ExploreMode mode = ExploreMode.tmdb]) => until(() {
    final feed = live.feedOf(mode);
    return feed.hero is! ExploreHeroLoading &&
        !feed.rows.any((row) => row is ExploreRowLoading);
  });

  /// [mode]'s row [row], the titles it shows named as [nameOf] names them.
  List<String> titlesOf(int row, [ExploreMode mode = ExploreMode.tmdb]) =>
      switch (live.feedOf(mode).rows[row]) {
        ExploreRowShown(:final items) => [
          for (final item in items) nameOf(item),
        ],
        final other => fail('row $row is $other'),
      };

  /// The titles of [mode]'s hero, named as [nameOf] names them.
  List<String> slidesOf([ExploreMode mode = ExploreMode.tmdb]) =>
      switch (live.feedOf(mode).hero) {
        ExploreHeroShown(:final slides) => [
          for (final slide in slides) nameOf(slide),
        ],
        final other => fail('the hero is $other'),
      };
}

/// Notes what each request of the clients asks, and none of sky_net's own
/// sends: the shared call and its retries.
final class _Desk extends Interceptor {
  _Desk(this._asks);

  final List<String> _asks;

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    if (options.extra[SkyNetExtra.internal] != true) {
      _asks.add(_callOf(options));
    }
    handler.next(options);
  }
}

/// The network: each request that sky_net's sharing and its cache let
/// through, by what it asks, and what a case makes of it.
final class Wire implements HttpClientAdapter {
  Wire._(this._inner);

  final HttpClientAdapter _inner;

  /// What reached the network, in order: a retry once more.
  final List<String> calls = [];

  /// What was cancelled on the network, in order.
  final List<String> cancelled = [];

  /// Whether every request fails, as with no network.
  bool down = false;

  final Map<String, (int, Object?)> _answers = {};
  final Map<String, Completer<void>> _holds = {};

  int count(String call) => calls.where((made) => made == call).length;

  /// Answers [call] with [status] and [body] as JSON from now on, in place of
  /// the stand-in. A 404 is asked once; sky_net retries a 5xx.
  void answer(String call, Object? body, {int status = 200}) =>
      _answers[call] = (status, body);

  /// Leaves [call] to the stand-in again.
  void restore(String call) => _answers.remove(call);

  /// Holds [call] until [release].
  void hold(String call) => _holds[call] = Completer<void>();

  void release(String call) => _holds.remove(call)!.complete();

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final call = _callOf(options);
    calls.add(call);
    unawaited(cancelFuture?.then((_) => cancelled.add(call)));
    if (_holds[call] case final held?) await held.future;
    if (down) throw const SocketException('the made-up network is down');
    if (_answers[call] case (final status, final body)?) {
      return ResponseBody.fromString(
        jsonEncode(body),
        status,
        headers: {
          Headers.contentTypeHeader: [Headers.jsonContentType],
        },
      );
    }
    return _inner.fetch(options, requestStream, cancelFuture);
  }

  @override
  void close({bool force = false}) => _inner.close(force: force);
}

/// What the request [options] asks: a list by its name (`popularMovies`), a
/// title's details (`movie 43`), a section (`section trending`) or a mapping
/// (`mapping 3`).
String _callOf(RequestOptions options) {
  final uri = options.uri;
  if (options.method == 'POST') {
    final body = options.data! as Map<String, Object?>;
    final section = _sectionOf(body['variables']! as Map<String, Object?>);
    return 'section ${section?.name}';
  }
  if (uri.path.endsWith('/mappings')) {
    return 'mapping ${uri.queryParameters['anilist_id']}';
  }
  final path = uri.path.replaceFirst(RegExp('^/3/'), '');
  final sort = uri.queryParameters['sort_by'];
  return switch ((path, sort)) {
    ('trending/all/day', _) => 'trendingAll',
    ('trending/tv/week', _) => 'trendingTv',
    ('tv/on_the_air', _) => 'onTheAirTv',
    ('discover/movie', 'popularity.desc') => 'popularMovies',
    ('discover/tv', 'popularity.desc') => 'popularTv',
    ('movie/now_playing', _) ||
    ('discover/movie', 'release_date.desc') => 'nowPlayingMovies',
    ('tv/airing_today', _) ||
    ('discover/tv', 'first_air_date.desc') => 'airingTodayTv',
    ('discover/movie', 'vote_average.desc') => 'topRatedMovies',
    ('discover/tv', 'vote_average.desc') => 'topRatedTv',
    _ => path.replaceAll('/', ' '),
  };
}

/// The section [variables] ask, by their sort, and a score's by its format or
/// its quarter.
AniListSection? _sectionOf(Map<String, Object?> variables) {
  final sort = switch (variables['sort']) {
    final List<Object?> sorts => sorts.join(','),
    final other => '$other',
  };
  final (season, _) = aniListSeasonOf(clock.now());
  return switch (sort) {
    'TRENDING_DESC' => AniListSection.trending,
    'START_DATE_DESC' => AniListSection.airedRecently,
    'POPULARITY_DESC' => AniListSection.comingSoon,
    'SCORE_DESC' when variables['format'] == 'MOVIE' => AniListSection.movies,
    'SCORE_DESC' when variables['season'] == season.graphQl =>
      AniListSection.topSeason,
    'SCORE_DESC' => AniListSection.bestLastSeason,
    _ => null,
  };
}

/// Whether [ask] is for a slide's art: a title's details, or its mapping.
bool isArt(String ask) => RegExp(r'^(movie|tv|mapping) \d+$').hasMatch(ask);

/// [title], a row's or a slide's, by its kind and its id: `film 43`.
String nameOf(Object title) => switch (title) {
  ExploreTmdbItem(:final item) || ExploreTmdbSlide(:final item) =>
    '${item.kind == TmdbKind.movie ? 'film' : 'series'} ${item.id}',
  ExploreAniListItem(:final media) ||
  ExploreAniListSlide(:final media) => 'anime ${media.id}',
  _ => throw ArgumentError.value(title, 'title', 'no title of Explore'),
};

/// A page of a TMDB list that holds [ids], films or [series], each naming its
/// kind, as those of `/trending/all/day` do.
Map<String, Object?> page(List<int> ids, {bool series = false}) => {
  'page': 1,
  'results': [
    for (final id in ids)
      {
        'id': id,
        'media_type': series ? 'tv' : 'movie',
        series ? 'name' : 'title': 'Made-up title $id',
        'original_language': 'hi',
        'poster_path': '/poster/$id.png',
        'backdrop_path': '/backdrop/$id.png',
        series ? 'first_air_date' : 'release_date': '2010-01-01',
        'vote_average': 7.0,
      },
  ],
  'total_pages': 1,
  'total_results': ids.length,
};

/// Runs [body] under `package:clock` with a clock that goes on as time does,
/// and jumps ahead by what [body] passes.
Future<void> withTime(
  Future<void> Function(void Function(Duration time) pass) body,
) {
  var ahead = Duration.zero;
  return withClock(
    Clock(() => DateTime.now().add(ahead)),
    () => body((time) => ahead += time),
  );
}

/// Waits until [done] holds, for at most 10 s.
Future<void> until(bool Function() done) async {
  final deadline = DateTime.now().add(const Duration(seconds: 10));
  while (!done()) {
    if (DateTime.now().isAfter(deadline)) fail('timed out waiting');
    await Future<void>.delayed(const Duration(milliseconds: 5));
  }
}

/// Lets what a call set going run, for a case that expects nothing of it: a
/// while, and then turns of the event loop, which are all that an answer from
/// the cache in memory needs, however busy the machine is.
Future<void> settle() async {
  await Future<void>.delayed(const Duration(milliseconds: 150));
  await pumpEventQueue(times: 100);
}
