// Plan 3F, Task 3F-6 (Rulings 3F-8, 3F-12, 3F-35, 3F-36 and 3F-46): Explore's
// feed in TMDB mode, exploreFeedProvider:
// - its build reads the mode, the Explore language and the title language
//   from the preferences' cache, a language the table doesn't list as en-US,
//   and asks nothing; TMDB's key reads missing without a key;
// - a row asks once the page wants it, page 1 of its list with the mode's
//   filters in en-US, and lands its first 20 titles, empty, or failed with
//   its reason; a row that isn't idle asks nothing;
// - a 401 reads refused, cancels TMDB's requests and sets its rows and hero
//   idle; a 403 that is no bot check is a row's failure, offline;
// - the hero under a filter or a language asks the popular films and series,
//   and when a language alone gives fewer than three the day's trending,
//   unfiltered (plan 3S, decision 16; explore_feed_hero_test.dart has every
//   case of it); then its first five titles' details at once with the
//   language's images; a details call that fails leaves its slide on the
//   list's art;
// - the filters and the language are generations: new ones cancel what runs
//   and set the rows and hero idle, and no old answer lands; the mode's own
//   filters change nothing; setMode cancels the other mode's requests and
//   asks nothing; the retries ask what failed;
// - a critical warning drops the feed to its filters, at once while nothing
//   listens and once Explore is left while it shows; the next build keeps
//   them;
// - exploreFeedBytesOf and the states' toStrings.
// - Task 3F-7's fixes of Task 3F-6's Minors (Ruling 3F-53): a hero details
//   call that TMDB refuses is the key's failure (M1), and setLanguage
//   reads its code as the build does, a code the table doesn't list as
//   en-US (M3).
//
// Every case runs over TMDB's stand-in on the loopback, through the app's own
// providers (metadataContainer), under test(): with a binding for the
// memory-pressure bus, its sockets held to the loopback, talker's history
// emptied before and after, and debugPrint silenced. A desk in front of
// skyDioProvider's interceptors sees each request TMDB's client makes, ahead
// of sky_net's sharing of identical requests and its cache, and holds those a
// case names until it lets them go; it keeps a request's path and its query
// without its key. The person's key is the stand-in's own, made up, read from
// it and never printed: a text that could hold an address or the key is
// compared by truth values alone.
import 'dart:async';

import 'package:dio/dio.dart'
    show Interceptor, RequestInterceptorHandler, RequestOptions;
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart'
    show MemoryPressureLevel, TmdbConfig, TmdbKind;
import 'package:sky_data/sky_data.dart'
    show AniListMedia, AniListTitleLanguage, PrefKeys, TmdbListItem;
import 'package:sky_net/sky_net.dart' show SkyNetExtra;
import 'package:sky_test/sky_test.dart' show TmdbStandIn;
import 'package:skystream/common/data/data_providers.dart'
    show preferencesProvider;
import 'package:skystream/common/extensions/failure_reason.dart'
    show FailureReason;
import 'package:skystream/common/lifecycle/memory_pressure.dart'
    show memoryPressureBusProvider;
import 'package:skystream/common/metadata/explore_feed.dart';
import 'package:skystream/common/metadata/explore_words.dart';
import 'package:skystream/common/metadata/tmdb_key.dart' show keepTmdbKey;
import 'package:skystream/common/net/net_providers.dart' show skyDioProvider;
import 'package:skystream/core/logger/app_logger.dart' show talker;

import '../../app/support/test_preferences.dart';
import '../../support/loopback_only.dart';
import '../../support/metadata_container.dart';
import '../../support/recording_clearance_hook.dart';

/// `TmdbConfig` with neither the person's key nor Nuvio's.
void _forgetKeys() {
  TmdbConfig.setUserApiKey(null);
  TmdbConfig.setNuvioApiKey(null);
}

/// One request TMDB's client made, as a case reads it: its path under the
/// API's root, as `/discover/movie`, and its query without its key, so that
/// a failed comparison prints none.
final class _Ask {
  _Ask(Uri uri)
    : path = uri.path.replaceFirst(_apiRoot, ''),
      query = Map.unmodifiable(Map.of(uri.queryParameters)..remove('api_key'));

  final String path;
  final Map<String, String> query;

  /// Its path and its sort, the parts a failed comparison needs.
  @override
  String toString() => '$path ${query['sort_by'] ?? ''}'.trim();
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

/// Explore's feed in [container] as a case drives it: every state it gives,
/// heard through a weak listener, which neither keeps it listened to nor
/// builds it; and Explore shown while its own listener holds ([show]), until
/// it is left ([leave]).
final class _Explore {
  _Explore(this.container) {
    container.listen<ExploreFeedState>(
      exploreFeedProvider,
      (_, next) => states.add(next),
      weak: true,
    );
  }

  final ProviderContainer container;

  /// Each state the feed gave, in order.
  final states = <ExploreFeedState>[];

  ProviderSubscription<ExploreFeedState>? _listener;

  /// The feed, as Explore's controller calls it.
  late final ExploreFeed feed = container.read(exploreFeedProvider.notifier);

  /// The feed's state now.
  ExploreFeedState get state => states.last;

  /// The feed's state now, live.
  ExploreFeedLive get live => states.last as ExploreFeedLive;

  /// Explore shows: the feed is listened to, as Explore's controller
  /// listens.
  void show() => _listener ??= container.listen(exploreFeedProvider, (_, _) {});

  /// Explore is left: its listener goes.
  void leave() {
    _listener?.close();
    _listener = null;
  }
}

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

/// Tells the app's memory-pressure bus a warning at [level], as the platform
/// does.
void _warn(ProviderContainer container, MemoryPressureLevel level) =>
    container.read(memoryPressureBusProvider).emit(level);

/// Whether [load] is still loading.
bool _loading(Object load) =>
    load is ExploreRowLoading || load is ExploreHeroLoading;

/// A page of discover's films in TMDB's shape: [count] made-up films, ids 1
/// on, in that order.
Map<String, Object?> _filmsPage(int count) => {
  'page': 1,
  'results': [
    for (var id = 1; id <= count; id++)
      {
        'id': id,
        'title': 'Made-up Film $id',
        'original_language': 'hi',
        'poster_path': '/poster/f$id.png',
        'backdrop_path': '/backdrop/f$id.png',
        'release_date': '2010-01-01',
        'vote_average': 7.0,
      },
  ],
  'total_pages': 2,
  'total_results': count,
};

/// The film genre the stand-in files a film under when its place is 0 or 3
/// in fours: its film rows find titles, and its series rows none.
const _filmGenre = ExploreGenre('101', 'Stand-in Action');

// -- A full feed, for exploreFeedBytesOf ---------------------------------------

/// The lengths, in UTF-16 units, of each string of [_fullFeed]: a title, an
/// address, a genre, a language code, an AniList format and status.
const _titleUnits = 64;
const _addressUnits = 128;
const _genreUnits = 16;
const _codeUnits = 2;
const _formatUnits = 8;
const _statusUnits = 16;

/// [units] UTF-16 units of text.
String _text(int units) => 'a' * units;

/// A TMDB title [id] whose strings are each as long as [_fullFeed] says.
TmdbListItem _tmdbTitle(int id) => TmdbListItem(
  kind: TmdbKind.movie,
  id: id,
  title: _text(_titleUnits),
  posterUrl: _text(_addressUnits),
  backdropUrl: _text(_addressUnits),
  releaseDate: DateTime.utc(2020),
  voteAverage: 7.5,
  originalLanguage: _text(_codeUnits),
);

/// The units of [_tmdbTitle]'s strings.
const _tmdbTitleUnits = _titleUnits + 2 * _addressUnits + _codeUnits; // 322

/// An anime [id] whose strings are each as long as [_fullFeed] says, with
/// four genres.
AniListMedia _anime(int id) => AniListMedia(
  id: id,
  titleEnglish: _text(_titleUnits),
  titleRomaji: _text(_titleUnits),
  titleNative: _text(_titleUnits),
  coverUrl: _text(_addressUnits),
  bannerUrl: _text(_addressUnits),
  format: _text(_formatUnits),
  status: _text(_statusUnits),
  genres: [for (var genre = 0; genre < 4; genre++) _text(_genreUnits)],
);

/// The units of [_anime]'s strings.
const _animeUnits =
    3 * _titleUnits +
    2 * _addressUnits +
    _formatUnits +
    _statusUnits +
    4 * _genreUnits; // 536

/// The feed at its bound: TMDB's eight rows and Anime's six, each with 20
/// titles, and both heroes with five slides, a TMDB slide with a logo and
/// three genres, an Anime one with a logo and a fanart.
ExploreFeedLive _fullFeed() {
  ExploreModeFeed full(List<ExploreRowLoad> rows, List<ExploreSlide> slides) =>
      ExploreModeFeed(
        filters: const ExploreFilters(),
        generation: 1,
        key: ExploreKeyState.usable,
        hero: ExploreHeroShown(slides),
        rows: rows,
      );
  return ExploreFeedLive(
    mode: ExploreMode.tmdb,
    language: kExploreDefaultLanguage,
    titleLanguage: AniListTitleLanguage.english,
    tmdb: full(
      [
        for (var row = 0; row < kExploreTmdbRows.length; row++)
          ExploreRowShown([
            for (var n = 0; n < kExploreRowItems; n++)
              ExploreTmdbItem(_tmdbTitle(row * 100 + n)),
          ]),
      ],
      [
        for (var n = 0; n < kExploreHeroSlides; n++)
          ExploreTmdbSlide(
            item: _tmdbTitle(n),
            logoUrl: _text(_addressUnits),
            genres: [
              for (var genre = 0; genre < 3; genre++) _text(_genreUnits),
            ],
          ),
      ],
    ),
    anime: full(
      [
        for (var row = 0; row < kExploreAnimeRows.length; row++)
          ExploreRowShown([
            for (var n = 0; n < kExploreRowItems; n++)
              ExploreAniListItem(_anime(row * 100 + n)),
          ]),
      ],
      [
        for (var n = 0; n < kExploreHeroSlides; n++)
          ExploreAniListSlide(
            media: _anime(n),
            logoUrl: _text(_addressUnits),
            fanartUrl: _text(_addressUnits),
          ),
      ],
    ),
  );
}

/// The units of every string [_fullFeed] holds.
final int _fullUnits =
    kExploreTmdbRows.length * kExploreRowItems * _tmdbTitleUnits +
    kExploreAnimeRows.length * kExploreRowItems * _animeUnits +
    kExploreHeroSlides * (_tmdbTitleUnits + _addressUnits + 3 * _genreUnits) +
    kExploreHeroSlides * (_animeUnits + 2 * _addressUnits);

// -- toStrings -----------------------------------------------------------------

/// What no state's toString may hold: an address's scheme, the stand-in's
/// host and image path, and the parts of TMDB's and AniList's art paths.
const _addressNeedles = [
  '://',
  'http',
  '127.0.0.1',
  '/t/p/',
  '/poster/',
  '/backdrop/',
  '/logo/',
  '.png',
  '.svg',
  '.jpg',
  'api_key',
];

/// The toString of [state] and of each of its parts: each mode's feed, its
/// rows, their titles, its hero and its slides.
List<String> _textsOf(ExploreFeedState state) => [
  state.toString(),
  if (state case ExploreFeedLive(:final tmdb, :final anime))
    for (final feed in [tmdb, anime]) ...[
      feed.toString(),
      feed.hero.toString(),
      if (feed.hero case ExploreHeroShown(:final slides))
        for (final slide in slides) slide.toString(),
      for (final row in feed.rows) ...[
        row.toString(),
        if (row case ExploreRowShown(:final items))
          for (final item in items) item.toString(),
      ],
    ],
];

/// Anime's six rows and its hero as Task 3F-7's requests will land them, each
/// title with AniList's addresses: for the toStrings.
ExploreModeFeed _animeWithAddresses() {
  AniListMedia media(int id) => AniListMedia(
    id: id,
    titleEnglish: 'Made-up Anime $id',
    coverUrl: 'https://s4.anilist.co/file/anilistcdn/media/anime/cover/$id.jpg',
    bannerUrl:
        'https://s4.anilist.co/file/anilistcdn/media/anime/banner/$id.jpg',
    format: 'TV',
    status: 'FINISHED',
    genres: const ['Action'],
  );
  return ExploreModeFeed(
    filters: const ExploreFilters(),
    generation: 1,
    key: ExploreKeyState.usable,
    hero: ExploreHeroShown([
      for (var id = 1; id <= kExploreHeroSlides; id++)
        ExploreAniListSlide(
          media: media(id),
          logoUrl: 'https://assets.fanart.tv/fanart/tv/$id/hdtvlogo/$id.png',
          fanartUrl:
              'https://assets.fanart.tv/fanart/tv/$id/showbackground.jpg',
        ),
    ]),
    rows: [
      for (var row = 0; row < kExploreAnimeRows.length; row++)
        ExploreRowShown([
          for (var id = 1; id <= 3; id++) ExploreAniListItem(media(id)),
        ]),
    ],
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late TmdbStandIn tmdb;
  late RecordingClearanceHook hook;

  /// The stand-in's own key, made up, never a real one: read from the
  /// stand-in, so that no file holds it, and never printed.
  late String madeUpKey;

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
    tmdb = await TmdbStandIn.start();
    addTearDown(tmdb.close);
    madeUpKey = tmdb.key;
    hook = RecordingClearanceHook();
    TmdbConfig.setUserApiKey(madeUpKey);
  });

  /// The app's providers over [tmdb], with the preferences [stored] as a
  /// platform hands them back.
  Future<ProviderContainer> app([Map<String, Object> stored = const {}]) async {
    final preferences = await testPreferences(stored);
    return metadataContainer(
      tmdb: tmdb,
      hook: hook,
      overrides: [preferencesProvider.overrideWithValue(preferences)],
    );
  }

  test("build reads the mode, the language and the title language from the "
      "preferences' cache, and asks nothing", () async {
    final container = await app({
      'explore_mode': 'anime',
      'explore_language': 'kn-IN',
      'explore_anime_title_language': 'romaji',
    });
    final desk = _Desk.on(container);
    final explore = _Explore(container)..show();

    final live = explore.live;
    expect(live.mode, ExploreMode.anime);
    expect(live.language, 'kn-IN');
    expect(live.titleLanguage, AniListTitleLanguage.romaji);
    for (final (feed, rows) in [(live.tmdb, 8), (live.anime, 6)]) {
      expect(feed.filters, const ExploreFilters());
      expect(feed.key, ExploreKeyState.usable);
      expect(feed.hero, const ExploreHeroIdle());
      expect(feed.rows, List.filled(rows, const ExploreRowIdle()));
    }
    expect(exploreFeedBytesOf(live), 0);

    // Nothing stored: the defaults.
    final fresh = _Explore(await app())..show();
    expect(fresh.live.mode, ExploreMode.tmdb);
    expect(fresh.live.language, 'en-US');
    expect(fresh.live.titleLanguage, AniListTitleLanguage.english);

    await _settle();
    expect(desk.asks, isEmpty);
    expect(tmdb.requests, isEmpty);
  });

  test('with no key TMDB mode reads missing and asks nothing, whatever the '
      'page wants', () async {
    _forgetKeys();
    final container = await app();
    final desk = _Desk.on(container);
    final explore = _Explore(container)..show();
    final feed = explore.feed;
    expect(explore.live.tmdb.key, ExploreKeyState.missing);
    // Anime needs no key.
    expect(explore.live.anime.key, ExploreKeyState.usable);

    final heard = explore.states.length;
    for (var row = 0; row < kExploreTmdbRows.length; row++) {
      feed.want(ExploreMode.tmdb, row);
    }
    feed
      ..wantHero(ExploreMode.tmdb)
      ..retryRow(ExploreMode.tmdb, 0)
      ..retry(ExploreMode.tmdb);
    await _settle();
    // Whatever the page wants, the feed gives no new state: nothing loads.
    expect(explore.states, hasLength(heard));
    expect(explore.live.tmdb.key, ExploreKeyState.missing);
    expect(explore.live.tmdb.rows, everyElement(const ExploreRowIdle()));
    expect(explore.live.tmdb.hero, const ExploreHeroIdle());
    expect(desk.asks, isEmpty);
    expect(tmdb.requests, isEmpty);

    // A key that goes once the feed is built: the first ask meets TmdbNoKey
    // before it sends, and the key reads missing.
    TmdbConfig.setUserApiKey(madeUpKey);
    final later = _Explore(await app())..show();
    expect(later.live.tmdb.key, ExploreKeyState.usable);
    _forgetKeys();
    later.feed.want(ExploreMode.tmdb, 0);
    await _until(() => later.live.tmdb.key != ExploreKeyState.usable);
    expect(later.live.tmdb.key, ExploreKeyState.missing);
    expect(later.live.tmdb.rows, everyElement(const ExploreRowIdle()));
    final heardLater = later.states.length;
    later.feed.want(ExploreMode.tmdb, 1);
    await _settle();
    expect(later.states, hasLength(heardLater));
    expect(later.live.tmdb.rows, everyElement(const ExploreRowIdle()));
    expect(tmdb.requests, isEmpty);
  });

  test('want asks an idle row\'s list once, page 1 with the mode\'s filters in '
      'en-US, and lands its first 20 items', () async {
    final container = await app({'explore_language': 'hi-IN'});
    final desk = _Desk.on(container);
    final explore = _Explore(container)..show();
    final feed = explore.feed;
    const filters = ExploreFilters(genre: _filmGenre, year: 2003, rating: 6);
    feed.applyFilters(ExploreMode.tmdb, filters);
    // TMDB answers 25: the row keeps its first 20.
    tmdb.failNext(200, body: _filmsPage(25));

    feed.want(ExploreMode.tmdb, 0);
    expect(explore.live.tmdb.rows[0], const ExploreRowLoading());
    // Loading: a second want costs nothing.
    feed.want(ExploreMode.tmdb, 0);
    await _until(() => !_loading(explore.live.tmdb.rows[0]));
    // Shown: nor does a third.
    feed.want(ExploreMode.tmdb, 0);
    await _settle();

    expect(desk.asks, hasLength(1));
    final ask = desk.asks.single;
    expect(ask.path, '/discover/movie');
    expect(ask.query['page'], '1');
    expect(ask.query['language'], 'en-US');
    expect(ask.query['sort_by'], 'popularity.desc');
    expect(ask.query['with_genres'], '101');
    expect(ask.query['primary_release_year'], '2003');
    expect(ask.query['vote_average.gte'], '6.0');
    expect(ask.query['with_original_language'], 'hi');
    final row = explore.live.tmdb.rows[0];
    expect(row, isA<ExploreRowShown>());
    expect(
      [for (final item in (row as ExploreRowShown).items) _idOf(item)],
      [for (var id = 1; id <= kExploreRowItems; id++) id],
    );
    expect(
      explore.live.tmdb.rows.skip(1),
      everyElement(const ExploreRowIdle()),
    );
  });

  test('a row that answers no items lands empty; one that fails lands failed '
      'with its reason, and the others land as they come', () async {
    final container = await app();
    final desk = _Desk.on(container);
    final explore = _Explore(container)..show();
    final feed = explore.feed;
    // A film genre: the film rows, 1, 4 and 6, find titles; the series rows,
    // 3, 7 and 8, none; and rows 2 and 5 are gone, unasked (plan 3S,
    // decision 18).
    feed.applyFilters(
      ExploreMode.tmdb,
      const ExploreFilters(genre: _filmGenre),
    );
    // Row 6, the top-rated films, waits.
    desk.hold(
      (ask) =>
          ask.path == '/discover/movie' &&
          ask.query['sort_by'] == 'vote_average.desc',
    );
    for (var row = 0; row < kExploreTmdbRows.length; row++) {
      feed.want(ExploreMode.tmdb, row);
    }
    await _until(
      () =>
          desk.held.length == 1 &&
          explore.live.tmdb.rows.where(_loading).length == 1,
    );
    // The others landed as they came, row 6 still loading.
    var rows = explore.live.tmdb.rows;
    expect(rows[0], isA<ExploreRowShown>());
    expect(rows[3], isA<ExploreRowShown>());
    for (final row in [2, 6, 7]) {
      expect(rows[row], const ExploreRowEmpty(), reason: 'row ${row + 1}');
    }
    for (final row in [1, 4]) {
      expect(rows[row], const ExploreRowIdle(), reason: 'row ${row + 1}');
    }
    expect(rows[5], const ExploreRowLoading());

    // Row 6's answer is TMDB's 404.
    tmdb.failNext(404);
    desk.releaseAll();
    await _until(() => !_loading(explore.live.tmdb.rows[5]));
    rows = explore.live.tmdb.rows;
    expect(rows[5], const ExploreRowFailed(FailureReason.other));
    expect(rows[0], isA<ExploreRowShown>());
    expect(explore.live.tmdb.key, ExploreKeyState.usable);
  });

  test('a 401 reads refused, cancels TMDB\'s scope, and leaves its rows and '
      'hero idle', () async {
    final container = await app();
    final desk = _Desk.on(container);
    final explore = _Explore(container)..show();
    final feed = explore.feed;
    feed.want(ExploreMode.tmdb, 2);
    await _until(() => explore.live.tmdb.rows[2] is ExploreRowShown);
    // Row 2 and the hero wait in flight.
    desk.hold(
      (ask) =>
          ask.path == '/trending/tv/week' || ask.path == '/trending/all/day',
    );
    feed
      ..want(ExploreMode.tmdb, 1)
      ..wantHero(ExploreMode.tmdb);
    await _until(() => desk.held.length == 2);

    tmdb.failNext(401);
    feed.want(ExploreMode.tmdb, 0);
    await _until(() => explore.live.tmdb.key != ExploreKeyState.usable);
    final refused = explore.live;
    expect(refused.tmdb.key, ExploreKeyState.refused);
    expect(refused.tmdb.rows, everyElement(const ExploreRowIdle()));
    expect(refused.tmdb.hero, const ExploreHeroIdle());

    // The requests in flight let go: none lands, since each was cancelled.
    desk.releaseAll();
    await _settle();
    expect(explore.live, refused);
    expect([for (final request in desk.held) request.cancelled], [true, true]);

    // Refused, the page's wants ask nothing.
    final asked = desk.asks.length;
    feed
      ..want(ExploreMode.tmdb, 3)
      ..wantHero(ExploreMode.tmdb);
    await _settle();
    expect(desk.asks, hasLength(asked));
    expect(explore.live, refused);
  });

  test('a 403 that is no bot check lands its row failed, offline', () async {
    final container = await app();
    final explore = _Explore(container)..show();
    final feed = explore.feed;

    tmdb.failNext(403);
    feed.want(ExploreMode.tmdb, 0);
    await _until(() => !_loading(explore.live.tmdb.rows[0]));
    expect(
      explore.live.tmdb.rows[0],
      const ExploreRowFailed(FailureReason.offline),
    );
    expect(explore.live.tmdb.key, ExploreKeyState.usable);

    // The key stands: the next row lands.
    feed.want(ExploreMode.tmdb, 1);
    await _until(() => !_loading(explore.live.tmdb.rows[1]));
    expect(explore.live.tmdb.rows[1], isA<ExploreRowShown>());
    expect(
      explore.live.tmdb.rows[0],
      const ExploreRowFailed(FailureReason.offline),
    );
  });

  test('wantHero asks the popular films and series with the filters, then the '
      'first five\'s details with the language\'s images; a details '
      'call that fails leaves its slide on the list\'s art', () async {
    final container = await app({'explore_language': 'hi-IN'});
    final desk = _Desk.on(container);
    final explore = _Explore(container)..show();
    final feed = explore.feed;
    feed.applyFilters(ExploreMode.tmdb, const ExploreFilters(rating: 5));
    // Film 9's details wait, to fail once the others have answered.
    desk.hold((ask) => ask.path == '/movie/9');

    feed.wantHero(ExploreMode.tmdb);
    expect(explore.live.tmdb.hero, const ExploreHeroLoading());
    await _until(
      () =>
          desk.held.length == 1 &&
          tmdb.requests
                  .where((r) => RegExp(r'^/3/(movie|tv)/\d+$').hasMatch(r.path))
                  .length ==
              4,
    );
    tmdb.failNext(404);
    desk.releaseAll();
    await _until(() => !_loading(explore.live.tmdb.hero));

    // Rows 1's and 3's lists with the filters: discover's Hindi films and
    // series, rated 5 or more, the most popular first.
    final lists = desk.asks.take(2).toList();
    expect(
      [for (final list in lists) list.path],
      ['/discover/movie', '/discover/tv'],
    );
    for (final list in lists) {
      expect(list.query['sort_by'], 'popularity.desc');
      expect(list.query['vote_average.gte'], '5.0');
      expect(list.query['with_original_language'], 'hi');
      expect(list.query['language'], 'en-US');
    }
    // The first five's details, films and series in turn, in en-US with
    // Hindi's images.
    final details = desk.asks.skip(2).toList();
    expect(
      [for (final ask in details) ask.path],
      unorderedEquals([
        '/movie/3',
        '/tv/1003',
        '/movie/6',
        '/tv/1006',
        '/movie/9',
      ]),
    );
    for (final ask in details) {
      expect(ask.query['language'], 'en-US');
      expect(ask.query['include_image_language'], 'hi,null,en');
    }

    final hero = explore.live.tmdb.hero;
    expect(hero, isA<ExploreHeroShown>());
    final slides = [
      for (final slide in (hero as ExploreHeroShown).slides)
        slide as ExploreTmdbSlide,
    ];
    expect([for (final slide in slides) slide.item.id], [3, 1003, 6, 1006, 9]);
    for (final slide in slides.take(4)) {
      final kind = slide.item.kind == TmdbKind.movie ? 'm' : 't';
      expect(
        slide.logoUrl,
        '${tmdb.images}/w500/logo/$kind${slide.item.id}-hi.svg',
      );
    }
    expect(slides[0].genres, ['Stand-in Mystery', 'Stand-in Action']);
    // Film 9's details failed: its slide stays, on the list's art and
    // title.
    final nine = slides.last;
    expect(nine.logoUrl, isNull);
    expect(nine.genres, isEmpty);
    expect(nine.item.title, 'Stand-in Film 9');
    expect(nine.item.backdropUrl, '${tmdb.images}/w1280/backdrop/m9.png');
  });

  test('with fewer than three in a language other than en-US, the hero asks '
      'trendingAll, unfiltered', () async {
    final container = await app({'explore_language': 'kn-IN'});
    final desk = _Desk.on(container);
    final explore = _Explore(container)..show();
    final feed = explore.feed;

    // No title is Kannada's: the day's trending is asked, unfiltered.
    feed.wantHero(ExploreMode.tmdb);
    await _until(() => !_loading(explore.live.tmdb.hero));
    final lists = [
      for (final ask in desk.asks)
        if (!_isDetails(ask)) ask,
    ];
    expect(
      [for (final ask in lists) ask.path],
      ['/discover/movie', '/discover/tv', '/trending/all/day'],
    );
    expect(lists[0].query['with_original_language'], 'kn');
    expect(lists[1].query['with_original_language'], 'kn');
    expect(lists[2].query.containsKey('with_original_language'), isFalse);
    expect(lists[2].query['language'], 'en-US');
    // Its films and series, the person skipped, each with Kannada's images.
    final hero = explore.live.tmdb.hero as ExploreHeroShown;
    final slides = [for (final slide in hero.slides) slide as ExploreTmdbSlide];
    expect(
      [for (final slide in slides) (slide.item.kind, slide.item.id)],
      [
        (TmdbKind.movie, 1),
        (TmdbKind.tv, 1001),
        (TmdbKind.movie, 2),
        (TmdbKind.tv, 1002),
        (TmdbKind.movie, 3),
      ],
    );
    final details = [
      for (final ask in desk.asks)
        if (_isDetails(ask)) ask,
    ];
    expect(
      [for (final ask in details) ask.path],
      unorderedEquals([
        '/movie/1',
        '/tv/1001',
        '/movie/2',
        '/tv/1002',
        '/movie/3',
      ]),
    );
    for (final ask in details) {
      expect(ask.query['include_image_language'], 'kn,null,en');
    }
    expect(slides[1].logoUrl, '${tmdb.images}/w500/logo/t1001-kn.png');

    // Under a filter, fewer than three is what the hero shows.
    feed
      ..setLanguage('en-US')
      ..applyFilters(
        ExploreMode.tmdb,
        const ExploreFilters(year: 2001, rating: 9),
      );
    final before = desk.asks.length;
    feed.wantHero(ExploreMode.tmdb);
    await _until(() => !_loading(explore.live.tmdb.hero));
    expect(
      [for (final ask in desk.asks.skip(before)) ask.path],
      ['/discover/movie', '/discover/tv', '/movie/43'],
    );
    final one = explore.live.tmdb.hero as ExploreHeroShown;
    expect([for (final slide in one.slides) _idOf(slide)], [43]);
  });

  test('applyFilters with the mode\'s own filters asks nothing', () async {
    final container = await app();
    final desk = _Desk.on(container);
    final explore = _Explore(container)..show();
    final feed = explore.feed;
    feed
      ..applyFilters(ExploreMode.tmdb, const ExploreFilters(year: 2005))
      ..want(ExploreMode.tmdb, 0)
      ..wantHero(ExploreMode.tmdb);
    await _until(
      () =>
          !_loading(explore.live.tmdb.rows[0]) &&
          !_loading(explore.live.tmdb.hero),
    );
    final before = explore.live;
    final heard = explore.states.length;
    final asked = desk.asks.length;

    // Each mode's own filters, as new values.
    feed
      ..applyFilters(ExploreMode.tmdb, const ExploreFilters().withYear(2005))
      ..applyFilters(ExploreMode.anime, const ExploreFilters().withYear(null));
    await _settle();
    expect(explore.states, hasLength(heard));
    expect(explore.live, before);
    expect(desk.asks, hasLength(asked));
  });

  test('applyFilters with new ones is a new generation: the old requests '
      'cancelled, the rows and hero idle, and no old answer lands', () async {
    final container = await app();
    final desk = _Desk.on(container);
    final explore = _Explore(container)..show();
    final feed = explore.feed;
    feed.want(ExploreMode.tmdb, 0);
    await _until(() => explore.live.tmdb.rows[0] is ExploreRowShown);
    desk.hold(
      (ask) =>
          ask.path == '/trending/tv/week' || ask.path == '/trending/all/day',
    );
    feed
      ..want(ExploreMode.tmdb, 1)
      ..wantHero(ExploreMode.tmdb);
    await _until(() => desk.held.length == 2);
    final generation = explore.live.tmdb.generation;
    final anime = explore.live.anime;

    const filters = ExploreFilters(year: 2001);
    feed.applyFilters(ExploreMode.tmdb, filters);
    final applied = explore.live.tmdb;
    expect(applied.generation, isNot(generation));
    expect(applied.filters, filters);
    expect(applied.rows, everyElement(const ExploreRowIdle()));
    expect(applied.hero, const ExploreHeroIdle());
    expect(explore.live.anime, anime);

    // The old requests let go reach nothing: no old answer lands.
    desk.releaseAll();
    await _settle();
    expect(explore.live.tmdb, applied);
    expect([for (final request in desk.held) request.cancelled], [true, true]);

    // The new generation's rows ask with the new filters.
    feed.want(ExploreMode.tmdb, 2);
    await _until(() => !_loading(explore.live.tmdb.rows[2]));
    expect(desk.asks.last.path, '/discover/tv');
    expect(desk.asks.last.query['first_air_date_year'], '2001');
    expect(explore.live.tmdb.rows[2], isA<ExploreRowShown>());
  });

  test('setLanguage writes the preference, and another code is a new '
      'generation whose rows ask with_original_language', () async {
    final container = await app();
    final preferences = container.read(preferencesProvider);
    final desk = _Desk.on(container);
    final explore = _Explore(container)..show();
    final feed = explore.feed;
    feed.want(ExploreMode.tmdb, 0);
    await _until(() => explore.live.tmdb.rows[0] is ExploreRowShown);
    expect(
      desk.asks.single.query.containsKey('with_original_language'),
      isFalse,
    );
    final generation = explore.live.tmdb.generation;
    final anime = explore.live.anime;

    feed.setLanguage('hi-IN');
    expect(preferences.peek(PrefKeys.exploreLanguage), 'hi-IN');
    expect(explore.live.language, 'hi-IN');
    expect(explore.live.tmdb.generation, isNot(generation));
    expect(explore.live.tmdb.rows, everyElement(const ExploreRowIdle()));
    expect(explore.live.tmdb.hero, const ExploreHeroIdle());
    expect(explore.live.anime, anime);

    feed
      ..want(ExploreMode.tmdb, 0)
      ..want(ExploreMode.tmdb, 2);
    await _until(
      () =>
          !_loading(explore.live.tmdb.rows[0]) &&
          !_loading(explore.live.tmdb.rows[2]),
    );
    expect([
      for (final ask in desk.asks.skip(1))
        (ask.path, ask.query['with_original_language']),
    ], unorderedEquals([('/discover/movie', 'hi'), ('/discover/tv', 'hi')]));

    // The same code again starts nothing.
    final heard = explore.states.length;
    feed.setLanguage('hi-IN');
    await _settle();
    expect(explore.states, hasLength(heard));
    expect(preferences.peek(PrefKeys.exploreLanguage), 'hi-IN');
  });

  test('a language that the sync stores is a new generation as one that is '
      'chosen, and nothing is written for it', () async {
    final container = await app();
    final preferences = container.read(preferencesProvider);
    final desk = _Desk.on(container);
    final explore = _Explore(container)..show();
    explore.feed.want(ExploreMode.tmdb, 0);
    await _until(() => explore.live.tmdb.rows[0] is ExploreRowShown);
    final generation = explore.live.tmdb.generation;
    final anime = explore.live.anime;

    final written = <String>[];
    final writes = preferences.changes.listen(written.add);
    addTearDown(writes.cancel);
    await preferences.setRaw(PrefKeys.exploreLanguage.name, 'hi-IN');
    await _settle();
    expect(explore.live.language, 'hi-IN');
    expect(explore.live.tmdb.generation, isNot(generation));
    expect(explore.live.tmdb.rows, everyElement(const ExploreRowIdle()));
    expect(explore.live.anime, anime);
    expect(written, [PrefKeys.exploreLanguage.name]);

    explore.feed.want(ExploreMode.tmdb, 0);
    await _until(() => explore.live.tmdb.rows[0] is ExploreRowShown);
    expect(desk.asks.last.query['with_original_language'], 'hi');

    // A language that Explore doesn't have is English, which is another again.
    await preferences.setRaw(PrefKeys.exploreLanguage.name, 'xx-YY');
    await _settle();
    expect(explore.live.language, kExploreDefaultLanguage);
    expect(preferences.peek(PrefKeys.exploreLanguage), 'xx-YY');
  });

  test('setMode writes the preference, cancels the other mode\'s requests, and '
      'asks nothing', () async {
    final container = await app();
    final preferences = container.read(preferencesProvider);
    final desk = _Desk.on(container);
    final explore = _Explore(container)..show();
    final feed = explore.feed;
    feed.want(ExploreMode.tmdb, 0);
    await _until(() => explore.live.tmdb.rows[0] is ExploreRowShown);
    final shown = explore.live.tmdb.rows[0];
    desk.hold(
      (ask) =>
          ask.path == '/trending/tv/week' || ask.path == '/trending/all/day',
    );
    feed
      ..want(ExploreMode.tmdb, 1)
      ..wantHero(ExploreMode.tmdb);
    await _until(() => desk.held.length == 2);
    final asked = desk.asks.length;

    feed.setMode(ExploreMode.anime);
    expect(preferences.peek(PrefKeys.exploreMode), 'anime');
    expect(explore.live.mode, ExploreMode.anime);
    // TMDB's loading row and hero go idle; what landed stays.
    expect(explore.live.tmdb.rows[0], shown);
    expect(explore.live.tmdb.rows[1], const ExploreRowIdle());
    expect(explore.live.tmdb.hero, const ExploreHeroIdle());
    desk.releaseAll();
    await _settle();
    expect(explore.live.tmdb.rows[1], const ExploreRowIdle());
    expect(explore.live.tmdb.hero, const ExploreHeroIdle());
    expect([for (final request in desk.held) request.cancelled], [true, true]);

    // Back to TMDB: written, and the switch itself asks nothing.
    feed.setMode(ExploreMode.tmdb);
    expect(preferences.peek(PrefKeys.exploreMode), 'tmdb');
    expect(explore.live.mode, ExploreMode.tmdb);
    await _settle();
    expect(desk.asks, hasLength(asked));
    expect(explore.live.tmdb.rows[0], shown);
  });

  test('retryRow asks a failed row again; retry reads the key again and asks '
      'every failed row and a hero with none', () async {
    final container = await app();
    final desk = _Desk.on(container);
    final explore = _Explore(container)..show();
    final feed = explore.feed;

    // Row 1 fails and the hero finds none. Row 1's Retry leaves the hero,
    // which has a list of its own in TMDB mode (Ruling 3F-54).
    tmdb.failNext(404);
    feed.want(ExploreMode.tmdb, 0);
    await _until(() => explore.live.tmdb.rows[0] is ExploreRowFailed);
    tmdb.failNext(404);
    feed.wantHero(ExploreMode.tmdb);
    await _until(() => explore.live.tmdb.hero is ExploreHeroNone);
    feed.retryRow(ExploreMode.tmdb, 0);
    expect(explore.live.tmdb.rows[0], const ExploreRowLoading());
    await _until(() => explore.live.tmdb.rows[0] is ExploreRowShown);
    expect(
      explore.live.tmdb.hero,
      const ExploreHeroNone(ExploreNoSlides.failed),
    );
    // A row that hasn't failed: retryRow asks nothing.
    var asked = desk.asks.length;
    feed
      ..retryRow(ExploreMode.tmdb, 0)
      ..retryRow(ExploreMode.tmdb, 1);
    await _settle();
    expect(desk.asks, hasLength(asked));
    expect(explore.live.tmdb.rows[1], const ExploreRowIdle());

    // Rows 2 and 3 fail, beside the hero that has none.
    tmdb.failNext(404);
    feed.want(ExploreMode.tmdb, 1);
    await _until(() => explore.live.tmdb.rows[1] is ExploreRowFailed);
    tmdb.failNext(404);
    feed.want(ExploreMode.tmdb, 2);
    await _until(() => explore.live.tmdb.rows[2] is ExploreRowFailed);
    expect(
      explore.live.tmdb.hero,
      const ExploreHeroNone(ExploreNoSlides.failed),
    );

    // The key gone: retry reads it again, missing, and asks nothing.
    _forgetKeys();
    asked = desk.asks.length;
    feed.retry(ExploreMode.tmdb);
    expect(explore.live.tmdb.key, ExploreKeyState.missing);
    await _settle();
    expect(desk.asks, hasLength(asked));

    // The key back: retry reads it usable, and asks rows 2 and 3 and the
    // hero.
    TmdbConfig.setUserApiKey(madeUpKey);
    feed.retry(ExploreMode.tmdb);
    expect(explore.live.tmdb.key, ExploreKeyState.usable);
    await _until(
      () =>
          explore.live.tmdb.rows[1] is ExploreRowShown &&
          explore.live.tmdb.rows[2] is ExploreRowShown &&
          explore.live.tmdb.hero is ExploreHeroShown,
    );
    expect(
      [
        for (final ask in desk.asks.skip(asked))
          if (!_isDetails(ask)) ask.path,
      ],
      unorderedEquals([
        '/trending/tv/week',
        '/discover/tv',
        '/trending/all/day',
      ]),
    );
    expect(
      explore.live.tmdb.rows.skip(3),
      everyElement(const ExploreRowIdle()),
    );

    // A refused key: retry reads the key again as usable, and asks nothing
    // while nothing has failed.
    tmdb.failNext(401);
    feed.want(ExploreMode.tmdb, 3);
    await _until(() => explore.live.tmdb.key == ExploreKeyState.refused);
    asked = desk.asks.length;
    feed.retry(ExploreMode.tmdb);
    expect(explore.live.tmdb.key, ExploreKeyState.usable);
    await _settle();
    expect(desk.asks, hasLength(asked));
  });

  // Plan 6E, Ruling 6E-R11: nobody has to come back and press Retry.
  test('a key kept in Settings asks what failed without a good one, and only '
      'that', () async {
    _forgetKeys();
    final container = await app();
    final desk = _Desk.on(container);
    final explore = _Explore(container)..show();
    expect(explore.live.tmdb.key, ExploreKeyState.missing);
    await keepTmdbKey(container.read, madeUpKey);
    await _settle();
    expect(explore.live.tmdb.key, ExploreKeyState.usable);
    expect(desk.asks, isEmpty, reason: 'the page asks for what it shows');

    explore.feed.want(ExploreMode.tmdb, 0);
    await _until(() => explore.live.tmdb.rows[0] is ExploreRowShown);
    tmdb.failNext(401);
    explore.feed.want(ExploreMode.tmdb, 1);
    await _until(() => explore.live.tmdb.key == ExploreKeyState.refused);
    await keepTmdbKey(container.read, madeUpKey);
    await _settle();
    expect(explore.live.tmdb.key, ExploreKeyState.usable);

    // While nobody looks at Explore: at once, and not in the middle of the
    // build that shows it again, where no state may change.
    explore.leave();
    await keepTmdbKey(container.read, '');
    expect(explore.live.tmdb.key, ExploreKeyState.missing);
    final states = explore.states.length;
    explore.show();
    expect(explore.states, hasLength(states));
  });

  // Plan 6E, Ruling 6E-R11, and Ruling 3F-82, I1: a key comes from Settings,
  // which lies over Explore, or is a tab of its own.
  test('a new key asks nothing while Explore is hidden: the return asks what '
      'had failed, and in Anime mode the page does as it builds it', () async {
    final container = await app();
    final desk = _Desk.on(container);
    final explore = _Explore(container)..show();
    final feed = explore.feed;
    Future<void> failRowAndHero() async {
      tmdb.failNext(404);
      feed.want(ExploreMode.tmdb, 0);
      await _until(() => explore.live.tmdb.rows[0] is ExploreRowFailed);
      tmdb.failNext(404);
      feed.wantHero(ExploreMode.tmdb);
      await _until(() => explore.live.tmdb.hero is ExploreHeroNone);
    }

    await failRowAndHero();
    explore.leave();
    var asked = desk.asks.length;
    await keepTmdbKey(container.read, madeUpKey);
    await _settle();
    expect(desk.asks, hasLength(asked), reason: 'hidden');

    explore.show();
    await _until(
      () =>
          explore.live.tmdb.rows[0] is ExploreRowShown &&
          explore.live.tmdb.hero is ExploreHeroShown,
    );

    // The key goes while a row loads that a leave has cut: the page that
    // comes with another one asks for it, and finds no row that only waits.
    feed.want(ExploreMode.tmdb, 1);
    expect(explore.live.tmdb.rows[1], const ExploreRowLoading());
    explore.leave();
    await keepTmdbKey(container.read, '');
    expect(explore.live.tmdb.rows[1], const ExploreRowIdle());
    expect(explore.live.tmdb.rows[0], isA<ExploreRowShown>());
    explore.show();
    await keepTmdbKey(container.read, madeUpKey);
    feed.want(ExploreMode.tmdb, 1);
    await _until(() => explore.live.tmdb.rows[1] is ExploreRowShown);

    // Anime mode shows, and a list of the other mode has failed.
    feed.applyFilters(ExploreMode.tmdb, const ExploreFilters(year: 2020));
    await _settle();
    tmdb.failNext(404);
    feed.want(ExploreMode.tmdb, 0);
    await _until(() => explore.live.tmdb.rows[0] is ExploreRowFailed);
    feed.setMode(ExploreMode.anime);
    asked = desk.asks.length;
    await keepTmdbKey(container.read, madeUpKey);
    await _settle();
    expect(desk.asks, hasLength(asked), reason: 'Anime mode');
    expect(explore.live.tmdb.rows[0], const ExploreRowIdle());
  });

  test('a critical warning while nothing listens drops the feed to '
      'ExploreFeedDropped with both modes\' filters; the next build keeps '
      'them, every row idle', () async {
    final container = await app();
    final desk = _Desk.on(container);
    final explore = _Explore(container)..show();
    final feed = explore.feed;
    const tmdbFilters = ExploreFilters(year: 2004);
    const animeFilters = ExploreFilters(
      genre: ExploreGenre('Action', 'Action'),
      rating: 7,
    );
    feed
      ..applyFilters(ExploreMode.tmdb, tmdbFilters)
      ..applyFilters(ExploreMode.anime, animeFilters)
      ..want(ExploreMode.tmdb, 0);
    await _until(() => explore.live.tmdb.rows[0] is ExploreRowShown);
    // Row 3, filtered, waits in flight.
    desk.hold((ask) => ask.path == '/discover/tv');
    feed.want(ExploreMode.tmdb, 2);
    await _until(() => desk.held.length == 1);
    explore.leave();
    await _settle();
    expect(explore.state, isA<ExploreFeedLive>());

    _warn(container, MemoryPressureLevel.critical);
    const dropped = ExploreFeedDropped(
      tmdbFilters: tmdbFilters,
      animeFilters: animeFilters,
    );
    expect(explore.state, dropped);
    // The drop cancelled both scopes: the request in flight was cut, and
    // nothing lands once it is let go.
    desk.releaseAll();
    await _settle();
    expect(desk.held.single.cancelled, isTrue);
    expect(explore.state, dropped);
    expect(exploreFeedBytesOf(explore.state), 0);

    // The next build keeps both modes' filters, every row and hero idle.
    explore.show();
    final live = explore.live;
    expect(live.tmdb.filters, tmdbFilters);
    expect(live.anime.filters, animeFilters);
    for (final feed in [live.tmdb, live.anime]) {
      expect(feed.rows, everyElement(const ExploreRowIdle()));
      expect(feed.hero, const ExploreHeroIdle());
    }
    expect(exploreFeedBytesOf(live), 0);
  });

  test(
    'a critical warning while Explore shows drops it once Explore is left',
    () async {
      final container = await app();
      final explore = _Explore(container)..show();
      final feed = explore.feed;
      const filters = ExploreFilters(year: 2004);
      feed
        ..applyFilters(ExploreMode.tmdb, filters)
        ..want(ExploreMode.tmdb, 0);
      await _until(() => explore.live.tmdb.rows[0] is ExploreRowShown);
      final shown = explore.live;
      final heard = explore.states.length;

      // Explore shows: the warning drops nothing yet.
      _warn(container, MemoryPressureLevel.critical);
      await _settle();
      expect(explore.states, hasLength(heard));
      expect(explore.state, shown);

      // Explore left: the feed drops.
      explore.leave();
      await _settle();
      expect(
        explore.state,
        const ExploreFeedDropped(
          tmdbFilters: filters,
          animeFilters: ExploreFilters(),
        ),
      );
    },
  );

  test('exploreFeedBytesOf is 0 at the start, and at most 256 KiB with every '
      'row and both heroes full', () async {
    final explore = _Explore(await app())..show();
    expect(exploreFeedBytesOf(explore.state), 0);
    expect(
      exploreFeedBytesOf(
        const ExploreFeedDropped(
          tmdbFilters: ExploreFilters(year: 2004),
          animeFilters: ExploreFilters(),
        ),
      ),
      0,
    );

    // Each string's UTF-16 units, two bytes each.
    final full = _fullFeed();
    expect(exploreFeedBytesOf(full), 2 * _fullUnits);
    expect(exploreFeedBytesOf(full), lessThanOrEqualTo(256 * 1024));
  });

  test('no state\'s toString holds an address or a key', () async {
    final container = await app();
    final explore = _Explore(container)..show();
    final feed = explore.feed;
    tmdb.failNext(403);
    feed.want(ExploreMode.tmdb, 0);
    await _until(() => explore.live.tmdb.rows[0] is ExploreRowFailed);
    for (var row = 1; row < kExploreTmdbRows.length; row++) {
      feed.want(ExploreMode.tmdb, row);
    }
    feed.wantHero(ExploreMode.tmdb);
    await _until(
      () =>
          !explore.live.tmdb.rows.any(_loading) &&
          explore.live.tmdb.hero is ExploreHeroShown,
    );

    final live = explore.live;
    final states = [
      ...explore.states,
      // Anime's rows and hero, with AniList's and fanart's addresses.
      ExploreFeedLive(
        mode: ExploreMode.anime,
        language: live.language,
        titleLanguage: live.titleLanguage,
        tmdb: live.tmdb,
        anime: _animeWithAddresses(),
      ),
      const ExploreFeedDropped(
        tmdbFilters: ExploreFilters(genre: _filmGenre, year: 2004),
        animeFilters: ExploreFilters(genre: ExploreGenre('Action', 'Action')),
      ),
    ];
    var texts = 0;
    var holding = 0;
    for (final state in states) {
      for (final text in _textsOf(state)) {
        texts++;
        if (text.contains(madeUpKey) || _addressNeedles.any(text.contains)) {
          holding++;
        }
      }
    }
    expect(texts, greaterThan(300), reason: 'every part was read');
    expect(holding, 0, reason: 'a toString held an address or the key');
  });

  test("an Explore language the table doesn't list reads en-US", () async {
    final container = await app({'explore_language': 'xx-YY'});
    final desk = _Desk.on(container);
    final explore = _Explore(container)..show();
    final feed = explore.feed;
    expect(explore.live.language, kExploreDefaultLanguage);

    feed
      ..want(ExploreMode.tmdb, 0)
      ..want(ExploreMode.tmdb, 1)
      ..wantHero(ExploreMode.tmdb);
    await _until(
      () =>
          !_loading(explore.live.tmdb.rows[0]) &&
          !_loading(explore.live.tmdb.rows[1]) &&
          !_loading(explore.live.tmdb.hero),
    );
    expect(desk.asks, isNotEmpty);
    expect([
      for (final ask in desk.asks)
        if (ask.query.containsKey('with_original_language')) ask,
    ], isEmpty);
  });

  test('a hero details call that TMDB refuses reads refused, and leaves the '
      'rows and hero idle', () async {
    final container = await app();
    final desk = _Desk.on(container);
    final explore = _Explore(container)..show();
    final feed = explore.feed;
    feed.want(ExploreMode.tmdb, 2);
    await _until(() => explore.live.tmdb.rows[2] is ExploreRowShown);
    // Row 2 waits in flight; film 2's details wait, to be refused once the
    // hero's other four have answered.
    desk.hold(
      (ask) => ask.path == '/trending/tv/week' || ask.path == '/movie/2',
    );
    feed
      ..want(ExploreMode.tmdb, 1)
      ..wantHero(ExploreMode.tmdb);
    await _until(
      () =>
          desk.held.length == 2 &&
          tmdb.requests
                  .where(
                    (request) => _detailsPath.hasMatch(
                      request.path.replaceFirst(_apiRoot, ''),
                    ),
                  )
                  .length ==
              4,
    );

    tmdb.failNext(401);
    desk.held
        .singleWhere((request) => request.ask.path == '/movie/2')
        .release();
    await _until(() => explore.live.tmdb.key != ExploreKeyState.usable);
    final refused = explore.live;
    expect(refused.tmdb.key, ExploreKeyState.refused);
    expect(refused.tmdb.rows, everyElement(const ExploreRowIdle()));
    expect(refused.tmdb.hero, const ExploreHeroIdle());

    // Row 2's request was cancelled with TMDB's scope: let go, it lands
    // nowhere.
    desk.releaseAll();
    await _settle();
    expect(explore.live, refused);
    expect(
      desk.held
          .singleWhere((request) => request.ask.path == '/trending/tv/week')
          .cancelled,
      isTrue,
    );
  });

  test("setLanguage with a code the table doesn't list writes en-US, and is a "
      'new generation only from another language', () async {
    // From hi-IN: the code reads en-US, another language than the feed's.
    final container = await app({'explore_language': 'hi-IN'});
    final preferences = container.read(preferencesProvider);
    final explore = _Explore(container)..show();
    final generation = explore.live.tmdb.generation;
    explore.feed.setLanguage('xx-YY');
    expect(preferences.peekRaw(PrefKeys.exploreLanguage.name), 'en-US');
    expect(explore.live.language, 'en-US');
    expect(explore.live.tmdb.generation, isNot(generation));
    expect(explore.live.tmdb.rows, everyElement(const ExploreRowIdle()));

    // From en-US: written as en-US, the feed's own, so no new generation.
    final fromDefault = await app();
    final defaultPreferences = fromDefault.read(preferencesProvider);
    final unchanged = _Explore(fromDefault)..show();
    final live = unchanged.live;
    final heard = unchanged.states.length;
    unchanged.feed.setLanguage('xx-YY');
    expect(defaultPreferences.peekRaw(PrefKeys.exploreLanguage.name), 'en-US');
    await _settle();
    expect(unchanged.states, hasLength(heard));
    expect(unchanged.live, live);
  });
}

/// Whether [ask] is a title's details: `/movie/<id>` or `/tv/<id>`.
bool _isDetails(_Ask ask) => _detailsPath.hasMatch(ask.path);

/// A title's details path.
final RegExp _detailsPath = RegExp(r'^/(movie|tv)/\d+$');

/// The TMDB id of [part], a row's title or a hero's slide.
int _idOf(Object part) => switch (part) {
  ExploreTmdbItem(:final item) || ExploreTmdbSlide(:final item) => item.id,
  _ => throw ArgumentError.value(part, 'part', 'not a TMDB title'),
};
