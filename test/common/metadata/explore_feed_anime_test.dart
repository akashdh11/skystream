// Plan 3F, Task 3F-7 (Rulings 3F-12, 3F-13 and 3F-36): Explore's feed in
// Anime mode, exploreFeedProvider:
// - a row asks once the page wants it, page 1 of its AniList section with the
//   mode's genre, year and least score, and lands its first 20 titles; a row
//   that isn't idle asks nothing;
// - the hero asks nothing of its own: it rides on row 1, asking row 1 while
//   it is idle and no more while it loads, even when its answer fails; once
//   row 1 lands it takes the first five, each with its ani.zip mapping
//   asked at once; a mapping that fails leaves its slide on AniList's
//   banner, and row 1 failed or empty gives no hero, which Retry, or row
//   1's own, asks again;
// - the title language is written and asks nothing;
// - a 429 is a row's failure, other, with no wait, and a Retry while its hold
//   lasts fails at once, sending nothing;
// - Anime mode reads no TMDB key;
// - AniList's rows go kAniListMinGap apart, in the order the page wants
//   them.
//
// Every case but the last runs over AniList's stand-in on the loopback, with
// 120 anime, through the app's own providers (metadataContainer), under
// test(): with a binding for the memory-pressure bus, its sockets held to the
// loopback, talker's history emptied before and after, debugPrint silenced,
// and no TMDB key at all. AniList's client sends 2 s apart, so a case that
// asks one client twice takes 2 s: each scenario has a container, and so a
// client, of its own. A desk in front of skyDioProvider's interceptors sees
// each request AniList's client makes, ahead of sky_net's sharing and its
// cache, and holds those a case names until it lets them go.
//
// The last case drives AniList's queue under fakeAsync with package:clock, as
// sky_data's anilist_gate_test.dart does: the app's providers again, with
// skyDioProvider's client over a scripted network, since a loopback server's
// sockets can't answer inside fake time. It reads kAniListMinGap, never its
// value. Every title, address and figure is made up.
import 'dart:async';
import 'dart:convert' show jsonDecode;
import 'dart:typed_data' show Uint8List;

import 'package:clock/clock.dart';
import 'package:dio/dio.dart'
    show
        HttpClientAdapter,
        Interceptor,
        RequestInterceptorHandler,
        RequestOptions,
        ResponseBody;
import 'package:fake_async/fake_async.dart';
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show TmdbConfig;
import 'package:sky_data/sky_data.dart'
    show
        AniListEndpoints,
        AniListSection,
        AniListTitleLanguage,
        PrefKeys,
        TmdbClient,
        aniListSeasonOf,
        kAniListMinGap;
import 'package:sky_net/sky_net.dart' show SkyNetExtra;
import 'package:sky_test/sky_test.dart'
    show AniListStandIn, ScriptedAdapter, ScriptedAnswer, StandInRequest;
import 'package:skystream/common/data/data_providers.dart'
    show preferencesProvider;
import 'package:skystream/common/extensions/failure_reason.dart'
    show FailureReason;
import 'package:skystream/common/metadata/explore_feed.dart';
import 'package:skystream/common/metadata/explore_words.dart';
import 'package:skystream/common/metadata/metadata_providers.dart'
    show aniListEndpointsProvider, tmdbClientProvider;
import 'package:skystream/common/net/net_providers.dart' show skyDioProvider;
import 'package:skystream/core/logger/app_logger.dart' show talker;

import '../../app/support/test_preferences.dart';
import '../../support/loopback_only.dart';
import '../../support/metadata_container.dart';
import '../../support/recording_clearance_hook.dart';

/// `TmdbConfig` with neither the person's TMDB key nor Nuvio's.
void _forgetKey() {
  TmdbConfig.setUserApiKey(null);
  TmdbConfig.setNuvioApiKey(null);
}

/// AniList's gap, in milliseconds.
final int _gap = kAniListMinGap.inMilliseconds;

/// The section [variables] ask, as AniList's client names them: by their
/// sort, and a score's by its format or its quarter, this one's or the one
/// before, by `clock.now()`.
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

/// The variables of AniList's request [options], as its client sent them.
Map<String, Object?> _variablesIn(RequestOptions options) =>
    (options.data! as Map<String, Object?>)['variables']!
        as Map<String, Object?>;

/// One request AniList's client made, as a case reads it: a section's page,
/// or ani.zip's mapping of a title.
final class _Ask {
  _Ask(RequestOptions options)
    : section = options.method == 'POST'
          ? _sectionOf(_variablesIn(options))
          : null,
      mapped = options.uri.path.endsWith('/mappings')
          ? int.tryParse(options.uri.queryParameters['anilist_id'] ?? '')
          : null;

  /// The section a page was asked of, or null for a mapping.
  final AniListSection? section;

  /// The AniList id a mapping was asked for, or null for a page.
  final int? mapped;

  @override
  String toString() =>
      section == null ? 'mapping $mapped' : 'section ${section!.name}';
}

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

/// AniList's requests as its client makes them, seen in front of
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

  /// The ids asked to be mapped, in order.
  List<int> get mapped => [for (final ask in asks) ?ask.mapped];

  /// The sections asked, in order.
  List<AniListSection> get sections => [for (final ask in asks) ?ask.section];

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
    final ask = _Ask(options);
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
/// builds it; and Explore shown while its own listener holds ([show]).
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

  /// The feed's state now, live.
  ExploreFeedLive get live => states.last as ExploreFeedLive;

  /// Explore shows: the feed is listened to, as Explore's controller
  /// listens.
  void show() => _listener ??= container.listen(exploreFeedProvider, (_, _) {});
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

/// Whether [load] is still loading.
bool _loading(Object load) =>
    load is ExploreRowLoading || load is ExploreHeroLoading;

/// The AniList id of [part], a row's title or a hero's slide.
int _idOf(Object part) => switch (part) {
  ExploreAniListItem(:final media) ||
  ExploreAniListSlide(:final media) => media.id,
  _ => throw ArgumentError.value(part, 'part', 'not an anime'),
};

/// The ids of [row]'s first [count] titles, which must be shown.
List<int> _firstIds(ExploreRowLoad row, int count) => [
  for (final item in (row as ExploreRowShown).items.take(count)) _idOf(item),
];

/// A page of a section in AniList's shape: [count] made-up anime, ids 1 on,
/// in that order.
Map<String, Object?> _animePage(int count) => {
  'data': {
    'Page': {
      'pageInfo': {'hasNextPage': true},
      'media': [
        for (var id = 1; id <= count; id++)
          {
            'id': id,
            'title': {'romaji': 'Made-up Anime $id'},
            'format': 'TV',
            'status': 'FINISHED',
          },
      ],
    },
  },
};

/// The variables [request] sent AniList: its body's `variables`.
Map<String, Object?> _variablesOf(StandInRequest request) =>
    (jsonDecode(request.body!) as Map<String, Object?>)['variables']!
        as Map<String, Object?>;

// -- The scripted network, for fake time ---------------------------------------

/// Where AniList's client asks in fake time: the loopback, which the
/// scripted network stands in for, so that nothing is ever sent.
const _scriptedEndpoints = AniListEndpoints(
  graphQl: 'http://127.0.0.1:9/',
  aniZip: 'http://127.0.0.1:9',
);

/// AniList and ani.zip as a fake-time case scripts them: each request takes
/// the next answer queued for the call it makes, and the network notes when
/// each came, in milliseconds since it was made.
final class _Network implements HttpClientAdapter {
  _Network() : _start = clock.now();

  final DateTime _start;
  final Map<String, ScriptedAdapter> _byCall = {};
  final List<String> _sends = [];

  /// Each request as it came: `'section trending at 2000'`.
  List<String> get sends => List.unmodifiable(_sends);

  /// Queues [answer] for the next request for [call]: `'section trending'`,
  /// `'details 42'` or `'mapping 7'`.
  void enqueue(String call, ScriptedAnswer answer) =>
      _byCall.putIfAbsent(call, ScriptedAdapter.new).enqueue(answer);

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) {
    final call = _callOf(options);
    _sends.add('$call at ${clock.now().difference(_start).inMilliseconds}');
    return _byCall
        .putIfAbsent(call, ScriptedAdapter.new)
        .fetch(options, requestStream, cancelFuture);
  }

  @override
  void close({bool force = false}) {}
}

/// The call [options] makes, as [_Network.enqueue] names it.
String _callOf(RequestOptions options) {
  if (options.method == 'GET') {
    return 'mapping ${options.uri.queryParameters['anilist_id']}';
  }
  return 'section ${_sectionOf(_variablesIn(options))?.name}';
}

/// A page of one made-up anime, [id], as AniList answers one.
ScriptedAnswer _page(int id) => ScriptedAnswer.json({
  'data': {
    'Page': {
      'pageInfo': {'hasNextPage': false},
      'media': [
        {
          'id': id,
          'title': {'romaji': 'Made-up $id'},
        },
      ],
    },
  },
});

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AniListStandIn aniList;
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
    // Anime mode needs no TMDB key: there is none.
    _forgetKey();
    addTearDown(_forgetKey);
    aniList = await AniListStandIn.start();
    addTearDown(aniList.close);
    hook = RecordingClearanceHook();
  });

  /// The app's providers over [aniList], with the preferences [stored] as a
  /// platform hands them back, then [overrides].
  Future<ProviderContainer> app([
    Map<String, Object> stored = const {},
    List<Override> overrides = const [],
  ]) async {
    final preferences = await testPreferences(stored);
    return metadataContainer(
      aniList: aniList,
      hook: hook,
      overrides: [
        preferencesProvider.overrideWithValue(preferences),
        ...overrides,
      ],
    );
  }

  test("want asks the section's page 1 with the mode's genre, year and "
      'minScore, and lands its first 20', () async {
    final container = await app({'explore_mode': 'anime'});
    final explore = _Explore(container)..show();
    final feed = explore.feed;
    const filters = ExploreFilters(
      genre: ExploreGenre('Action', 'Action'),
      year: 2025,
      rating: 7,
    );
    feed.applyFilters(ExploreMode.anime, filters);
    // AniList answers 25: the row keeps its first 20.
    aniList.failNext(200, body: _animePage(25));

    feed.want(ExploreMode.anime, 0);
    expect(explore.live.anime.rows[0], const ExploreRowLoading());
    // Loading: a second want costs nothing.
    feed.want(ExploreMode.anime, 0);
    await _until(() => !_loading(explore.live.anime.rows[0]));
    // Shown: nor does a third.
    feed.want(ExploreMode.anime, 0);
    await _settle();

    final request = aniList.requests.single;
    expect(request.method, 'POST');
    expect(
      (jsonDecode(request.body!) as Map<String, Object?>)['query'],
      startsWith(r'query Section($page: Int'),
    );
    // Trending's page 1, with the genre by its name, the year, and the
    // rating × 10 as the score a title's average must be above.
    expect(_variablesOf(request), {
      'page': 1,
      'perPage': 20,
      'sort': ['TRENDING_DESC'],
      'seasonYear': 2025,
      'genre': 'Action',
      'minScore': 70,
    });
    final row = explore.live.anime.rows[0];
    expect(row, isA<ExploreRowShown>());
    expect(_firstIds(row, 25), [
      for (var id = 1; id <= kExploreRowItems; id++) id,
    ]);
    expect(
      explore.live.anime.rows.skip(1),
      everyElement(const ExploreRowIdle()),
    );
    expect(explore.live.anime.hero, const ExploreHeroIdle());
    expect(explore.live.tmdb.rows, everyElement(const ExploreRowIdle()));
  });

  test('the Anime hero asks nothing of its own: once row 1 lands it takes the '
      'first five, each mapping asked at once', () async {
    // Row 1 idle: the hero asks it.
    final container = await app();
    final desk = _Desk.on(container);
    final explore = _Explore(container)..show();
    final feed = explore.feed;
    desk.hold((ask) => ask.section == AniListSection.trending);

    feed.wantHero(ExploreMode.anime);
    expect(explore.live.anime.hero, const ExploreHeroLoading());
    expect(explore.live.anime.rows[0], const ExploreRowLoading());
    // The page builds row 1 in the same frame: it finds it loading.
    feed.want(ExploreMode.anime, 0);
    await _until(() => desk.held.length == 1);
    await _settle();
    expect(desk.sections, [AniListSection.trending]);
    expect(desk.mapped, isEmpty, reason: 'nothing before row 1 lands');

    desk.releaseAll();
    await _until(() => !_loading(explore.live.anime.hero));
    final row = explore.live.anime.rows[0];
    final firstFive = _firstIds(row, kExploreHeroSlides);
    expect(firstFive, hasLength(kExploreHeroSlides));
    // Its five mappings, each of row 1's first five, in that order, on
    // ani.zip's own queue; and no section of its own.
    expect(desk.mapped, firstFive);
    expect(desk.sections, [AniListSection.trending]);
    expect(
      [
        for (final request in aniList.requests)
          if (request.path == '/mappings') request.query['anilist_id'],
      ],
      [for (final id in firstFive) '$id'],
    );
    final hero = explore.live.anime.hero;
    expect(hero, isA<ExploreHeroShown>());
    final slides = [
      for (final slide in (hero as ExploreHeroShown).slides)
        slide as ExploreAniListSlide,
    ];
    final items = (row as ExploreRowShown).items;
    for (final (place, slide) in slides.indexed) {
      // The title row 1 holds, with what its mapping gives.
      expect(slide.media, (items[place] as ExploreAniListItem).media);
      expect(slide.fanartUrl, '${aniList.graphQl}fanart/${slide.media.id}.jpg');
      expect(
        slide.logoUrl,
        '${aniList.graphQl}clearlogo/${slide.media.id}.png',
      );
    }

    // Row 1 shown already: the hero asks its mappings alone.
    final shown = _Explore(await app())..show();
    final shownDesk = _Desk.on(shown.container);
    shown.feed.want(ExploreMode.anime, 0);
    await _until(() => shown.live.anime.rows[0] is ExploreRowShown);
    expect(shownDesk.sections, [AniListSection.trending]);
    shown.feed.wantHero(ExploreMode.anime);
    expect(shown.live.anime.hero, const ExploreHeroLoading());
    await _until(() => !_loading(shown.live.anime.hero));
    expect(shown.live.anime.hero, isA<ExploreHeroShown>());
    expect(shownDesk.sections, [AniListSection.trending]);
    expect(
      shownDesk.mapped,
      _firstIds(shown.live.anime.rows[0], kExploreHeroSlides),
    );
  });

  test("wantHero while row 1 loads asks row 1 no more, even when row 1's "
      'answer fails', () async {
    // Row 1's first answer fails, so that no memo can answer a twin: a second
    // ask of row 1 would be sent at AniList's next gap (3F-7's review, I1).
    final container = await app();
    final desk = _Desk.on(container);
    final explore = _Explore(container)..show();
    final feed = explore.feed;
    desk.hold((ask) => ask.section == AniListSection.trending);
    feed
      ..want(ExploreMode.anime, 0)
      ..wantHero(ExploreMode.anime);
    expect(explore.live.anime.rows[0], const ExploreRowLoading());
    expect(explore.live.anime.hero, const ExploreHeroLoading());
    await _until(() => desk.held.length == 1);
    aniList.failNext(404);
    desk.releaseAll();
    await _until(() => !_loading(explore.live.anime.hero));
    // Past AniList's gap, where a twin would have gone.
    await Future<void>.delayed(kAniListMinGap + const Duration(seconds: 1));

    expect(desk.sections, [AniListSection.trending]);
    expect(aniList.requests, hasLength(1));
    expect(
      explore.live.anime.rows[0],
      const ExploreRowFailed(FailureReason.other),
    );
    expect(
      explore.live.anime.hero,
      const ExploreHeroNone(ExploreNoSlides.failed),
    );
    expect(desk.mapped, isEmpty);
  });

  test("a mapping that fails leaves its slide on AniList's banner, and row 1 "
      'failed or empty gives no hero', () async {
    // The third mapping fails: ani.zip refuses it, a 401.
    final container = await app();
    final desk = _Desk.on(container);
    final explore = _Explore(container)..show();
    final feed = explore.feed;
    desk.hold((ask) => ask.mapped != null && desk.mapped.length == 3);
    feed.wantHero(ExploreMode.anime);
    await _until(() => desk.held.length == 1);
    aniList.failNext(401);
    desk.releaseAll();
    await _until(() => !_loading(explore.live.anime.hero));

    final firstFive = _firstIds(explore.live.anime.rows[0], kExploreHeroSlides);
    final hero = explore.live.anime.hero;
    expect(hero, isA<ExploreHeroShown>());
    final slides = [
      for (final slide in (hero as ExploreHeroShown).slides)
        slide as ExploreAniListSlide,
    ];
    expect([for (final slide in slides) slide.media.id], firstFive);
    for (final (place, slide) in slides.indexed) {
      final id = slide.media.id;
      if (place == 2) {
        // Its mapping failed: the slide stays, on AniList's banner.
        expect(slide.fanartUrl, isNull);
        expect(slide.logoUrl, isNull);
        expect(slide.media.bannerUrl, '${aniList.graphQl}banner/$id.jpg');
      } else {
        expect(slide.fanartUrl, '${aniList.graphQl}fanart/$id.jpg');
        expect(slide.logoUrl, '${aniList.graphQl}clearlogo/$id.png');
      }
    }
    // A failure, logged by its kind: not ani.zip's empty mapping.
    expect([
      for (final entry in talker.history) entry.message,
    ], contains('ani.zip: mapping failed (refused)'));

    // Row 1 empty: no title of the stand-in is Mecha.
    final empty = _Explore(await app())..show();
    final emptyDesk = _Desk.on(empty.container);
    empty.feed
      ..applyFilters(
        ExploreMode.anime,
        const ExploreFilters(genre: ExploreGenre('Mecha', 'Mecha')),
      )
      ..wantHero(ExploreMode.anime);
    await _until(() => !_loading(empty.live.anime.hero));
    expect(empty.live.anime.rows[0], const ExploreRowEmpty());
    expect(
      empty.live.anime.hero,
      const ExploreHeroNone(ExploreNoSlides.nothingMatches),
    );
    expect(emptyDesk.mapped, isEmpty);

    // Row 1 failed: AniList's 404.
    final failed = _Explore(await app())..show();
    final failedDesk = _Desk.on(failed.container);
    aniList.failNext(404);
    failed.feed.wantHero(ExploreMode.anime);
    await _until(() => !_loading(failed.live.anime.hero));
    expect(
      failed.live.anime.rows[0],
      const ExploreRowFailed(FailureReason.other),
    );
    expect(
      failed.live.anime.hero,
      const ExploreHeroNone(ExploreNoSlides.failed),
    );
    expect(failedDesk.mapped, isEmpty);

    // Retry asks row 1 again, and the hero rides on it.
    failed.feed.retry(ExploreMode.anime);
    expect(failed.live.anime.rows[0], const ExploreRowLoading());
    expect(failed.live.anime.hero, const ExploreHeroLoading());
    await _until(() => !_loading(failed.live.anime.hero));
    expect(failed.live.anime.rows[0], isA<ExploreRowShown>());
    expect(failed.live.anime.hero, isA<ExploreHeroShown>());
    expect(failedDesk.sections, [
      AniListSection.trending,
      AniListSection.trending,
    ]);
    expect(
      failedDesk.mapped,
      _firstIds(failed.live.anime.rows[0], kExploreHeroSlides),
    );
  });

  test('a row-1 Retry brings the Anime hero back with row 1', () async {
    // Row 1 fails, AniList's 404, and the hero, which rides on it, is none.
    final container = await app();
    final desk = _Desk.on(container);
    final explore = _Explore(container)..show();
    final feed = explore.feed;
    aniList.failNext(404);
    feed.wantHero(ExploreMode.anime);
    await _until(() => !_loading(explore.live.anime.hero));
    expect(
      explore.live.anime.rows[0],
      const ExploreRowFailed(FailureReason.other),
    );
    expect(
      explore.live.anime.hero,
      const ExploreHeroNone(ExploreNoSlides.failed),
    );

    // Row 1's own Retry asks it again, and the hero with it, which rides on
    // row 1 once it lands (3F-7's review, M1).
    feed.retryRow(ExploreMode.anime, 0);
    expect(explore.live.anime.rows[0], const ExploreRowLoading());
    expect(explore.live.anime.hero, const ExploreHeroLoading());
    await _until(() => !_loading(explore.live.anime.hero));
    final row = explore.live.anime.rows[0];
    expect(row, isA<ExploreRowShown>());
    final hero = explore.live.anime.hero;
    expect(hero, isA<ExploreHeroShown>());
    expect((hero as ExploreHeroShown).slides, hasLength(kExploreHeroSlides));
    expect(desk.sections, [AniListSection.trending, AniListSection.trending]);
    expect(desk.mapped, _firstIds(row, kExploreHeroSlides));
  });

  test('setTitleLanguage writes the preference and asks nothing', () async {
    final container = await app();
    final preferences = container.read(preferencesProvider);
    final desk = _Desk.on(container);
    final explore = _Explore(container)..show();
    final feed = explore.feed;
    feed.want(ExploreMode.anime, 0);
    await _until(() => explore.live.anime.rows[0] is ExploreRowShown);
    final anime = explore.live.anime;
    final tmdb = explore.live.tmdb;
    final asked = desk.asks.length;

    feed.setTitleLanguage(AniListTitleLanguage.romaji);
    expect(
      preferences.peek(PrefKeys.exploreAnimeTitleLanguage),
      AniListTitleLanguage.romaji.name,
    );
    expect(explore.live.titleLanguage, AniListTitleLanguage.romaji);
    // Nothing asked: Anime's rows, hero and generation as they were, its
    // titles shown in the new language by the page.
    expect(explore.live.anime, anime);
    expect(explore.live.tmdb, tmdb);
    await _settle();
    expect(desk.asks, hasLength(asked));
    expect(aniList.requests, hasLength(asked));
    expect(explore.live.anime, anime);

    // The same language again changes nothing; another is written too.
    final heard = explore.states.length;
    feed.setTitleLanguage(AniListTitleLanguage.romaji);
    await _settle();
    expect(explore.states, hasLength(heard));
    feed.setTitleLanguage(AniListTitleLanguage.native);
    expect(
      preferences.peek(PrefKeys.exploreAnimeTitleLanguage),
      AniListTitleLanguage.native.name,
    );
    expect(explore.live.titleLanguage, AniListTitleLanguage.native);
    await _settle();
    expect(desk.asks, hasLength(asked));
    expect(explore.live.anime, anime);

    // One that the sync stores is no different.
    await preferences.set(
      PrefKeys.exploreAnimeTitleLanguage,
      AniListTitleLanguage.english.name,
    );
    await _settle();
    expect(explore.live.titleLanguage, AniListTitleLanguage.english);
    expect(desk.asks, hasLength(asked));
    expect(explore.live.anime, anime);
  });

  test('a 429 lands its row failed, other, with no wait', () async {
    final container = await app();
    final explore = _Explore(container)..show();
    final feed = explore.feed;
    // AniList's 429 asks two minutes, past what sky_net waits inside a turn:
    // the client's own, which holds AniList's queue.
    aniList.failNext(429, headers: {'retry-after': '120'});

    feed.want(ExploreMode.anime, 0);
    await _until(() => !_loading(explore.live.anime.rows[0]));
    expect(
      explore.live.anime.rows[0],
      const ExploreRowFailed(FailureReason.other),
    );
    // At once, sent once: the row waits out nothing.
    expect(aniList.requests, hasLength(1));
    // No wait is shown: the row holds its reason alone.
    expect('${explore.live.anime.rows[0]}', 'ExploreRowFailed(other)');

    // Retry while the hold lasts fails at once, sending nothing. The page
    // never wanted the hero, and row 1's Retry asks only one that has none
    // (Ruling 3F-54).
    feed.retryRow(ExploreMode.anime, 0);
    expect(explore.live.anime.rows[0], const ExploreRowLoading());
    await _until(() => !_loading(explore.live.anime.rows[0]));
    expect(
      explore.live.anime.rows[0],
      const ExploreRowFailed(FailureReason.other),
    );
    expect(aniList.requests, hasLength(1));
    expect(explore.live.anime.hero, const ExploreHeroIdle());
  });

  test('Anime mode reads no TMDB key', () async {
    // TMDB's client as the app builds it, counting each read of its key:
    // there is none.
    var keyReads = 0;
    final container = await app(const {}, [
      tmdbClientProvider.overrideWith(
        (ref) => TmdbClient(
          dio: () => ref.read(skyDioProvider),
          apiKey: () {
            keyReads++;
            return '';
          },
        ),
      ),
    ]);
    final explore = _Explore(container)..show();
    final feed = explore.feed;
    expect(explore.live.tmdb.key, ExploreKeyState.missing);
    expect(explore.live.anime.key, ExploreKeyState.usable);
    final readByBuild = keyReads;

    feed
      ..want(ExploreMode.anime, 0)
      ..want(ExploreMode.anime, 1)
      ..wantHero(ExploreMode.anime);
    await _until(
      () =>
          !_loading(explore.live.anime.rows[0]) &&
          !_loading(explore.live.anime.rows[1]) &&
          !_loading(explore.live.anime.hero),
    );
    expect(explore.live.anime.rows[0], isA<ExploreRowShown>());
    expect(explore.live.anime.rows[1], isA<ExploreRowShown>());
    expect(explore.live.anime.hero, isA<ExploreHeroShown>());
    feed
      ..retryRow(ExploreMode.anime, 2)
      ..retry(ExploreMode.anime);
    await _settle();

    expect(keyReads, readByBuild, reason: 'Anime read no TMDB key');
    expect(explore.live.tmdb.key, ExploreKeyState.missing);
    expect(explore.live.anime.key, ExploreKeyState.usable);
  });

  test(
    "AniList's rows go 2 s apart, in the order the page wants them",
    () async {
      final preferences = await testPreferences({'explore_mode': 'anime'});
      fakeAsync((async) {
        final container = metadataContainer(
          hook: hook,
          overrides: [
            preferencesProvider.overrideWithValue(preferences),
            aniListEndpointsProvider.overrideWithValue(_scriptedEndpoints),
          ],
        );
        final network = _Network();
        container.read(skyDioProvider).httpClientAdapter = network;
        final explore = _Explore(container)..show();
        final feed = explore.feed;
        // The page wants its rows in its own order. Row n's page holds one
        // anime, 100 + n.
        const order = [5, 2, 0, 4, 1, 3];
        for (final row in order) {
          network.enqueue(
            'section ${kExploreAnimeRows[row].name}',
            _page(100 + row),
          );
        }
        for (final row in order) {
          feed.want(ExploreMode.anime, row);
        }
        expect(
          explore.live.anime.rows,
          everyElement(const ExploreRowLoading()),
        );

        // The first goes at once and lands; the others wait their turns.
        async.elapse(Duration.zero);
        expect(network.sends, ['section ${kExploreAnimeRows[5].name} at 0']);
        expect(explore.live.anime.rows[5], isA<ExploreRowShown>());
        async.elapse(Duration(milliseconds: _gap - 1));
        expect(network.sends, hasLength(1), reason: 'not inside the gap');
        expect(explore.live.anime.rows[2], const ExploreRowLoading());
        async.elapse(const Duration(milliseconds: 1));
        expect(network.sends, hasLength(2));
        expect(explore.live.anime.rows[2], isA<ExploreRowShown>());

        async.elapse(Duration(milliseconds: _gap * order.length));
        expect(network.sends, [
          for (final (turn, row) in order.indexed)
            'section ${kExploreAnimeRows[row].name} at ${turn * _gap}',
        ]);
        for (final row in order) {
          expect(_firstIds(explore.live.anime.rows[row], 1), [100 + row]);
        }
      }, initialTime: DateTime(2026, 11, 15, 12));
    },
  );
}
