// Plan 3F, Task 3F-7 (Rulings 3F-12 and 3F-13; Ruling 3F-33, M9): Explore's
// feed leaving and coming back, exploreFeedProvider's holder:
// - a leave (`ref.onCancel`: Explore's listener closed, or paused under a
//   covering page) cancels both modes' requests and makes new scopes; the
//   rows and heroes that were loading stay loading, since a leave sets no
//   state, and what the cancel throws lands nowhere;
// - AniList's queue then holds none of Explore's requests, so a title page's
//   details call goes at the next gap, kAniListMinGap after the cut send
//   ended;
// - the return (`ref.onResume`) asks the rows and heroes the leave cut,
//   once, a microtask on, while Explore shows, the Anime hero's mappings
//   among them: so a read's momentary listen asks nothing, a return with
//   nothing cut asks nothing, and a row cut in an older generation is never
//   asked; and once setMode or a refused key forgot the cut, the return
//   asks only what the page held after it: none of the rows of the mode
//   setMode stopped, and none of TMDB's when the page held nothing;
// - while Explore isn't watched, as under a covering page, a want is held:
//   the row or hero stays idle, nothing is sent, and the return asks it
//   once, beside what the leave cut (carry C-A; Ruling 3F-82, I1);
// - a build made while nothing listens is primed, so that the next listener
//   brings onResume (moved from Task 3F-6);
// - a drop after a leave forgets what the return owes, and the next build
//   asks nothing until the page wants rows.
//
// Every case but the third runs over TMDB's stand-in and AniList's on the
// loopback, through the app's own providers (metadataContainer), under
// test(): with a binding for the memory-pressure bus, its sockets held to the
// loopback, talker's history emptied before and after, and debugPrint
// silenced. TMDB's key is the stand-in's own, made up, read from it and never
// printed. A desk in front of skyDioProvider's interceptors sees each request
// the clients make, ahead of sky_net's sharing and its cache, by what it asks
// alone and never its query, and holds those a case names until it lets them
// go. AniList's client sends 2 s apart, so a case asks AniList little.
//
// The third case drives AniList's queue under fakeAsync with package:clock,
// as sky_data's anilist_gate_test.dart does: the app's providers again, with
// skyDioProvider's client over a scripted network, since a loopback server's
// sockets can't answer inside fake time. It reads kAniListMinGap, never its
// value. Every title, address and figure is made up.
import 'dart:async';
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
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show MemoryPressureLevel, TmdbConfig;
import 'package:sky_data/sky_data.dart'
    show AniListEndpoints, AniListSection, aniListSeasonOf, kAniListMinGap;
import 'package:sky_net/sky_net.dart' show SkyNetExtra;
import 'package:sky_test/sky_test.dart'
    show AniListStandIn, ScriptedAdapter, ScriptedAnswer, TmdbStandIn;
import 'package:skystream/common/data/data_providers.dart'
    show preferencesProvider;
import 'package:skystream/common/extensions/failure_reason.dart'
    show FailureReason;
import 'package:skystream/common/lifecycle/memory_pressure.dart'
    show memoryPressureBusProvider;
import 'package:skystream/common/metadata/explore_feed.dart';
import 'package:skystream/common/metadata/explore_words.dart';
import 'package:skystream/common/metadata/metadata_providers.dart'
    show aniListClientProvider, aniListEndpointsProvider;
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

/// TMDB's stand-in's API root, which every TMDB path starts with.
final RegExp _apiRoot = RegExp('^/3');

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

/// What the request [options] asks, as a case names it: AniList's
/// `section trending` or `details 42`, ani.zip's `mapping 3`, or TMDB's path
/// under its API's root, as `/trending/tv/week`. It holds no query, so a
/// failed comparison prints no key.
String _callOf(RequestOptions options) {
  final uri = options.uri;
  if (options.method == 'POST') {
    final variables =
        (options.data! as Map<String, Object?>)['variables']!
            as Map<String, Object?>;
    final id = variables['id'];
    return id == null
        ? 'section ${_sectionOf(variables)?.name}'
        : 'details $id';
  }
  if (uri.path.endsWith('/mappings')) {
    return 'mapping ${uri.queryParameters['anilist_id']}';
  }
  return uri.path.replaceFirst(_apiRoot, '');
}

/// A request the desk holds until the case lets it go, and whether its
/// cancel came first.
final class _Held {
  _Held(this.call, this._go);

  /// What it asks ([_callOf]).
  final String call;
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

/// The requests Explore's clients make, seen in front of skyDioProvider's
/// interceptors, ahead of sky_net's sharing and its cache: each one asked
/// ([asks]), and a hold on those a case names ([hold]).
final class _Desk extends Interceptor {
  _Desk._();

  /// A desk on [container]'s client, after dio's own content-type
  /// interceptor and ahead of sky_net's.
  factory _Desk.on(ProviderContainer container) {
    final desk = _Desk._();
    container.read(skyDioProvider).interceptors.insert(1, desk);
    return desk;
  }

  /// What every request asked, in order ([_callOf]).
  final List<String> asks = [];

  /// Every request held, in order.
  final List<_Held> held = [];

  final List<bool Function(String call)> _holds = [];

  /// How many requests asked [call].
  int count(String call) => asks.where((ask) => ask == call).length;

  /// Holds each request [which] takes, until [releaseAll].
  void hold(bool Function(String call) which) => _holds.add(which);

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
    final call = _callOf(options);
    asks.add(call);
    if (!_holds.any((which) => which(call))) {
      handler.next(options);
      return;
    }
    final request = _Held(call, () => handler.next(options));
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

  /// The feed, as Explore's controller calls it. A case reads it first while
  /// Explore shows, so that its read brings no lifecycle of its own.
  late final ExploreFeed feed = container.read(exploreFeedProvider.notifier);

  /// The feed's state now.
  ExploreFeedState get state => states.last;

  /// The feed's state now, live.
  ExploreFeedLive get live => states.last as ExploreFeedLive;

  /// Explore shows: the feed is listened to, as Explore's controller
  /// listens.
  void show() => _listener ??= container.listen(exploreFeedProvider, (_, _) {});

  /// Explore is left: its listener goes, as a tab switch disposes Explore's
  /// controller.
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
/// one let go reaches its stand-in and comes back.
Future<void> _settle() =>
    Future<void>.delayed(const Duration(milliseconds: 150));

/// Tells the app's memory-pressure bus a warning at [level], as the platform
/// does.
void _warn(ProviderContainer container, MemoryPressureLevel level) =>
    container.read(memoryPressureBusProvider).emit(level);

/// Whether [load] is still loading.
bool _loading(Object load) =>
    load is ExploreRowLoading || load is ExploreHeroLoading;

// -- The scripted network, for fake time ---------------------------------------

/// Where AniList's client asks in fake time: the loopback, which the
/// scripted network stands in for, so that nothing is ever sent.
const _scriptedEndpoints = AniListEndpoints(
  graphQl: 'http://127.0.0.1:9/',
  aniZip: 'http://127.0.0.1:9',
);

/// AniList as a fake-time case scripts it: each request takes the next
/// answer queued for the call it makes, and the network notes when each
/// came, in milliseconds since it was made.
final class _Network implements HttpClientAdapter {
  _Network() : _start = clock.now();

  final DateTime _start;
  final Map<String, ScriptedAdapter> _byCall = {};
  final List<String> _sends = [];

  /// Each request as it came: `'section trending at 0'`.
  List<String> get sends => List.unmodifiable(_sends);

  /// Queues [answer] for the next request for [call] ([_callOf]).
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

/// The details of one made-up anime, [id], as AniList answers them.
ScriptedAnswer _details(int id) => ScriptedAnswer.json({
  'data': {
    'Media': {
      'id': id,
      'title': {'romaji': 'Made-up $id'},
    },
  },
});

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late TmdbStandIn tmdb;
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
    _forgetKey();
    addTearDown(_forgetKey);
    tmdb = await TmdbStandIn.start();
    addTearDown(tmdb.close);
    aniList = await AniListStandIn.start();
    addTearDown(aniList.close);
    hook = RecordingClearanceHook();
    // The stand-in's own key, made up, never a real one: read from the
    // stand-in, so that no file holds it, and never printed.
    TmdbConfig.setUserApiKey(tmdb.key);
  });

  /// The app's providers over both stand-ins, with the preferences [stored]
  /// as a platform hands them back.
  Future<ProviderContainer> app([Map<String, Object> stored = const {}]) async {
    final preferences = await testPreferences(stored);
    return metadataContainer(
      tmdb: tmdb,
      aniList: aniList,
      hook: hook,
      overrides: [preferencesProvider.overrideWithValue(preferences)],
    );
  }

  test("a leave cancels both modes' requests; the rows stay loading, and what "
      'the cancel throws lands nowhere', () async {
    final container = await app();
    final desk = _Desk.on(container);
    final explore = _Explore(container)..show();
    final feed = explore.feed;
    // TMDB's row 2 and its hero, and Anime's row 3, wait in flight; Anime's
    // hero asks row 1, which waits in AniList's queue behind row 3.
    desk.hold((_) => true);
    feed
      ..want(ExploreMode.tmdb, 1)
      ..wantHero(ExploreMode.tmdb)
      ..want(ExploreMode.anime, 2)
      ..wantHero(ExploreMode.anime);
    await _until(() => desk.held.length == 3);
    expect(
      desk.asks,
      unorderedEquals([
        '/trending/tv/week',
        '/trending/all/day',
        'section topSeason',
      ]),
    );
    final loading = explore.live;
    expect(loading.tmdb.rows[1], const ExploreRowLoading());
    expect(loading.tmdb.hero, const ExploreHeroLoading());
    expect(loading.anime.rows[2], const ExploreRowLoading());
    expect(loading.anime.rows[0], const ExploreRowLoading());
    expect(loading.anime.hero, const ExploreHeroLoading());
    final heard = explore.states.length;

    explore.leave();
    // The leave sets nothing.
    expect(explore.states, hasLength(heard));
    // Both modes' requests cancelled: the three in flight, and Anime's row 1,
    // which leaves AniList's queue unsent.
    await _until(() => desk.held.every((request) => request.cancelled));
    desk.releaseAll();
    await _settle();
    // What the cancel threw landed nowhere: every row and hero that was
    // loading stays loading, and nothing reached a stand-in.
    expect(explore.states, hasLength(heard));
    expect(explore.live, loading);
    expect(desk.asks, hasLength(3), reason: "Anime's row 1 was never sent");
    expect(tmdb.requests, isEmpty);
    expect(aniList.requests, isEmpty);
  });

  test("a leave cancels the details of the TMDB hero's slides", () async {
    final container = await app();
    final desk = _Desk.on(container);
    final explore = _Explore(container)..show();
    // The day's list answers, and each slide's details wait in flight.
    desk.hold(RegExp(r'^/(movie|tv)/\d+$').hasMatch);
    explore.feed.wantHero(ExploreMode.tmdb);
    await _until(() => desk.held.length == kExploreHeroSlides);
    final heard = explore.states.length;

    explore.leave();
    await _settle();
    expect([
      for (final request in desk.held) request.cancelled,
    ], everyElement(isTrue));
    desk.releaseAll();
    await _settle();
    // The hero stays loading, and of all it asked only the list was sent.
    expect(explore.states, hasLength(heard));
    expect(explore.live.tmdb.hero, const ExploreHeroLoading());
    expect(tmdb.requests, hasLength(1));
  });

  test("once Explore is left or covered, AniList's queue holds none of its "
      "requests: a title's details call goes within 2 s of the cut send's "
      'end', () async {
    for (final covered in [false, true]) {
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
        final explore = _Explore(container);
        // Explore's controller listens.
        final listen = container.listen(exploreFeedProvider, (_, _) {});
        final feed = explore.feed;
        // Row 1's answer takes its time; the five rows behind it wait their
        // turns in AniList's queue.
        network
          ..enqueue(
            'section trending',
            ScriptedAnswer.hold(Completer<ScriptedAnswer>()),
          )
          ..enqueue('details 42', _details(42));
        for (var row = 0; row < kExploreAnimeRows.length; row++) {
          feed.want(ExploreMode.anime, row);
        }
        async.elapse(const Duration(milliseconds: 500));
        expect(network.sends, ['section trending at 0']);

        // Explore is left, by a tab switch, or covered by a title page: the
        // listen closed, or paused.
        if (covered) {
          listen.pause();
        } else {
          listen.close();
        }
        async.elapse(Duration.zero);
        // The title page opened from an Anime card asks its details.
        var answered = false;
        unawaited(
          container
              .read(aniListClientProvider)
              .details(42)
              .then((_) => answered = true),
        );
        async.elapse(Duration(milliseconds: _gap * 8));

        final how = covered ? 'covered' : 'left';
        // The cut send ended at 500: the details go one gap on, never behind
        // the five sections, which left the queue unsent.
        expect(network.sends, [
          'section trending at 0',
          'details 42 at ${500 + _gap}',
        ], reason: how);
        expect(answered, isTrue, reason: how);
        // The leave set nothing: the six rows stay loading.
        expect(
          explore.live.anime.rows,
          everyElement(const ExploreRowLoading()),
          reason: how,
        );
      }, initialTime: DateTime(2026, 11, 15, 12));
    }
  });

  test('the return asks the rows and heroes the leave cut, once, a microtask '
      'on, while Explore shows', () async {
    final container = await app();
    final desk = _Desk.on(container);
    final explore = _Explore(container)..show();
    final feed = explore.feed;
    // TMDB's row 4 lands; its row 2 and its hero wait in flight, and so does
    // Anime's row 1, which Anime's hero asks.
    feed.want(ExploreMode.tmdb, 3);
    await _until(() => explore.live.tmdb.rows[3] is ExploreRowShown);
    desk.hold(
      (call) =>
          call == '/trending/tv/week' ||
          call == '/trending/all/day' ||
          call == 'section trending',
    );
    feed
      ..want(ExploreMode.tmdb, 1)
      ..wantHero(ExploreMode.tmdb)
      ..wantHero(ExploreMode.anime);
    await _until(() => desk.held.length == 3);
    explore.leave();
    await _until(() => desk.held.every((request) => request.cancelled));
    desk.releaseAll();
    await _settle();
    final cut = explore.live;
    expect(cut.tmdb.rows[1], const ExploreRowLoading());
    expect(cut.tmdb.hero, const ExploreHeroLoading());
    expect(cut.anime.rows[0], const ExploreRowLoading());
    expect(cut.anime.hero, const ExploreHeroLoading());
    final asked = desk.asks.length;

    // Explore shows again, and is left and shown again within the same turn:
    // one return, a microtask on, asks what the leave cut.
    explore
      ..show()
      ..leave()
      ..show();
    expect(desk.asks, hasLength(asked));
    await _until(
      () =>
          explore.live.tmdb.rows[1] is ExploreRowShown &&
          explore.live.tmdb.hero is ExploreHeroShown &&
          explore.live.anime.rows[0] is ExploreRowShown &&
          explore.live.anime.hero is ExploreHeroShown,
    );
    await _settle();
    // Each cut request asked again once; the row that had landed, never.
    expect(desk.count('/trending/tv/week'), 2);
    expect(desk.count('/trending/all/day'), 2);
    expect(desk.count('section trending'), 2);
    expect(desk.count('/movie/now_playing'), 1);

    // The page builds its slots again: each finds its row or hero no longer
    // idle, and asks nothing.
    final settled = desk.asks.length;
    feed
      ..want(ExploreMode.tmdb, 1)
      ..wantHero(ExploreMode.tmdb)
      ..want(ExploreMode.anime, 0)
      ..wantHero(ExploreMode.anime);
    await _settle();
    expect(desk.asks, hasLength(settled));
  });

  test("the return asks again the Anime hero's mappings the leave cut, row 1 "
      'shown', () async {
    final container = await app();
    final desk = _Desk.on(container);
    final explore = _Explore(container)..show();
    final feed = explore.feed;
    // Row 1 lands; the hero's mappings, asked at once, wait in flight and in
    // ani.zip's queue when Explore is left (3F-7's review, I1).
    feed.want(ExploreMode.anime, 0);
    await _until(() => explore.live.anime.rows[0] is ExploreRowShown);
    desk.hold((call) => call.startsWith('mapping '));
    feed.wantHero(ExploreMode.anime);
    await _until(() => desk.held.isNotEmpty);
    explore.leave();
    await _until(() => desk.held.every((request) => request.cancelled));
    desk.releaseAll();
    await _settle();
    // The leave set nothing: row 1 shown, the hero loading.
    expect(explore.live.anime.rows[0], isA<ExploreRowShown>());
    expect(explore.live.anime.hero, const ExploreHeroLoading());

    // The return asks the mappings again, and row 1 no more.
    explore.show();
    await _until(() => explore.live.anime.hero is ExploreHeroShown);
    final hero = explore.live.anime.hero as ExploreHeroShown;
    expect(hero.slides, hasLength(kExploreHeroSlides));
    expect(desk.count('section trending'), 1);
  });

  test("a read's momentary listen asks nothing", () async {
    final container = await app();
    final desk = _Desk.on(container);
    final explore = _Explore(container)..show();
    final feed = explore.feed;
    desk.hold((call) => call == '/trending/tv/week');
    feed.want(ExploreMode.tmdb, 1);
    await _until(() => desk.held.length == 1);
    explore.leave();
    await _until(() => desk.held.single.cancelled);
    desk.releaseAll();
    await _settle();
    final asked = desk.asks.length;
    final heard = explore.states.length;

    // A read: its listen resumes the feed, and its close leaves it again,
    // within the one call. Its return, a microtask on, finds Explore hidden.
    expect(container.read(exploreFeedProvider), explore.live);
    await _settle();
    expect(desk.asks, hasLength(asked));
    expect(explore.states, hasLength(heard));
    expect(explore.live.tmdb.rows[1], const ExploreRowLoading());

    // Explore shows: the return asks the cut row.
    explore.show();
    await _until(() => explore.live.tmdb.rows[1] is ExploreRowShown);
    expect(desk.count('/trending/tv/week'), 2);
  });

  test('a return with nothing cut asks nothing', () async {
    final container = await app();
    final desk = _Desk.on(container);
    final explore = _Explore(container)..show();
    final feed = explore.feed;
    // TMDB's row 5 fails, its row 4 lands, and so does Anime's row 1; the
    // rest stay idle.
    tmdb.failNext(404);
    feed.want(ExploreMode.tmdb, 4);
    await _until(() => !_loading(explore.live.tmdb.rows[4]));
    feed
      ..want(ExploreMode.tmdb, 3)
      ..want(ExploreMode.anime, 0);
    await _until(
      () =>
          explore.live.tmdb.rows[3] is ExploreRowShown &&
          explore.live.anime.rows[0] is ExploreRowShown,
    );
    expect(
      explore.live.tmdb.rows[4],
      const ExploreRowFailed(FailureReason.other),
    );
    explore.leave();
    await _settle();
    final asked = desk.asks.length;
    final heard = explore.states.length;

    // Nothing was loading at the leave: the return asks nothing, neither
    // the failed row nor an idle one.
    explore.show();
    await _settle();
    expect(desk.asks, hasLength(asked));
    expect(explore.states, hasLength(heard));
  });

  test('a paused listen leaves as a closed one does, and its resume '
      'returns', () async {
    final container = await app();
    final desk = _Desk.on(container);
    final explore = _Explore(container);
    // Explore's controller listens.
    final listen = container.listen(exploreFeedProvider, (_, _) {});
    final feed = explore.feed;
    desk.hold(
      (call) => call == '/trending/tv/week' || call == 'section trending',
    );
    feed
      ..want(ExploreMode.tmdb, 1)
      ..want(ExploreMode.anime, 0);
    await _until(() => desk.held.length == 2);
    final loading = explore.live;
    final heard = explore.states.length;

    // A covering page pauses the listen: a leave, both requests cancelled
    // and the rows still loading.
    listen.pause();
    await _until(() => desk.held.every((request) => request.cancelled));
    desk.releaseAll();
    await _settle();
    expect(explore.states, hasLength(heard));
    expect(explore.live, loading);
    final asked = desk.asks.length;

    // The page pops: the listen's resume is the return.
    listen.resume();
    await _until(
      () =>
          explore.live.tmdb.rows[1] is ExploreRowShown &&
          explore.live.anime.rows[0] is ExploreRowShown,
    );
    expect(
      desk.asks.skip(asked),
      unorderedEquals(['/trending/tv/week', 'section trending']),
    );
  });

  // Ruling 3F-82 (I1; carry C-A): a page built again under a cover, at a
  // resize, a text size or a new generation, wants its slots while
  // Explore's listen is paused: the feed holds each want, and the return
  // asks it once.
  test("a want while Explore isn't watched is held: nothing is sent, the "
      'row or hero stays idle, and the return asks each once', () async {
    final container = await app();
    final desk = _Desk.on(container);
    final explore = _Explore(container);
    // Explore's controller listens: a want asks at once, and TMDB's row 4
    // lands.
    final listen = container.listen(exploreFeedProvider, (_, _) {});
    final feed = explore.feed;
    feed.want(ExploreMode.tmdb, 3);
    await _until(() => explore.live.tmdb.rows[3] is ExploreRowShown);
    final asked = desk.asks.length;

    // A covering page pauses the listen, and the page under it, built
    // again, wants its slots: twice, as a slot built twice does, in both
    // modes.
    listen.pause();
    await _settle();
    final heard = explore.states.length;
    for (var again = 0; again < 2; again++) {
      feed
        ..want(ExploreMode.tmdb, 1)
        ..wantHero(ExploreMode.tmdb)
        ..want(ExploreMode.anime, 2)
        ..wantHero(ExploreMode.anime);
    }
    await _settle();
    expect(desk.asks, hasLength(asked), reason: 'nothing sent while covered');
    expect(explore.states, hasLength(heard), reason: 'and nothing set');
    final held = explore.live;
    expect(held.tmdb.rows[1], const ExploreRowIdle());
    expect(held.tmdb.hero, const ExploreHeroIdle());
    expect(held.anime.rows[2], const ExploreRowIdle());
    expect(held.anime.hero, const ExploreHeroIdle());

    // A read's momentary listen, as the covered page's own reads make,
    // asks nothing either, and a want inside its turn is held.
    expect(container.read(exploreFeedProvider), held);
    feed.want(ExploreMode.tmdb, 1);
    await _settle();
    expect(desk.asks, hasLength(asked), reason: "a read's listen");

    // The page pops: the resume asks each held row and hero once, Anime's
    // hero on its row 1.
    listen.resume();
    await _until(
      () =>
          explore.live.tmdb.rows[1] is ExploreRowShown &&
          explore.live.tmdb.hero is ExploreHeroShown &&
          explore.live.anime.rows[2] is ExploreRowShown &&
          explore.live.anime.hero is ExploreHeroShown,
    );
    await _settle();
    expect(desk.count('/trending/tv/week'), 1);
    expect(desk.count('/trending/all/day'), 1);
    expect(desk.count('section topSeason'), 1);
    expect(desk.count('section trending'), 1);
    expect(desk.count('/movie/now_playing'), 1);

    // A second cover and pop asks nothing more: what was owed is spent.
    final spent = desk.asks.length;
    listen.pause();
    await _settle();
    listen.resume();
    await _settle();
    expect(desk.asks, hasLength(spent));
  });

  // Ruling 3F-86 (m1; Ruling 3F-82, I1): a slot built in the pop's first
  // frame wants its row in the return's own turn, before back()'s
  // microtask. The want is held while the return is pending, and the
  // return asks the row once: a want that asked at once would be asked
  // again by the return, which asks a loading row too.
  test("a want made in the return's own turn, before its microtask, is asked "
      'once', () async {
    final container = await app();
    final desk = _Desk.on(container);
    final explore = _Explore(container);
    // Explore's controller listens, and TMDB's row 4 lands.
    final listen = container.listen(exploreFeedProvider, (_, _) {});
    final feed = explore.feed;
    feed.want(ExploreMode.tmdb, 3);
    await _until(() => explore.live.tmdb.rows[3] is ExploreRowShown);

    // A covering page pauses the listen, and the page under it wants row 2:
    // held.
    listen.pause();
    await _settle();
    feed.want(ExploreMode.tmdb, 1);
    await _settle();
    expect(desk.count('/trending/tv/week'), 0, reason: 'held while covered');

    // The page pops, and in the resume's own turn a slot built in the pop's
    // first frame wants row 2 again.
    listen.resume();
    feed.want(ExploreMode.tmdb, 1);
    await _until(() => explore.live.tmdb.rows[1] is ExploreRowShown);
    await _settle();
    expect(desk.count('/trending/tv/week'), 1, reason: 'asked once');
  });

  test('a build made while nothing listens is primed: the next listener '
      'brings onResume', () async {
    final container = await app();
    final desk = _Desk.on(container);
    final explore = _Explore(container);
    // Explore's controller listens; a covering page pauses its listen, and
    // a critical warning under the page drops the feed at once.
    final listen = container.listen(exploreFeedProvider, (_, _) {});
    final feed = explore.feed;
    listen.pause();
    _warn(container, MemoryPressureLevel.critical);
    expect(explore.state, isA<ExploreFeedDropped>());

    // The covered screen's rebuild reads through the paused listen: the feed
    // is built again while nothing listens, with no listener coming or
    // going, and the page wants row 2 at once: the feed holds it, as
    // Explore isn't watched (Ruling 3F-82, I1).
    expect(listen.read(), isA<ExploreFeedLive>());
    feed.want(ExploreMode.tmdb, 1);
    expect(
      (listen.read() as ExploreFeedLive).tmdb.rows[1],
      const ExploreRowIdle(),
    );

    // A microtask on, the build's priming listens and closes: its close is
    // the holder's leave, which keeps what the page held.
    await _settle();
    expect(desk.asks, isEmpty);
    expect(tmdb.requests, isEmpty);
    expect(
      (listen.read() as ExploreFeedLive).tmdb.rows[1],
      const ExploreRowIdle(),
    );

    // The page pops: the listen's resume brings onResume, whose return asks
    // the held row, once.
    listen.resume();
    await _until(
      () => (listen.read() as ExploreFeedLive).tmdb.rows[1] is ExploreRowShown,
    );
    await _settle();
    expect(desk.count('/trending/tv/week'), 1);
    expect(tmdb.requests, hasLength(1));
  });

  test('a drop after a leave forgets what the return owes, and the next '
      'build asks nothing until the page wants rows', () async {
    final container = await app();
    final desk = _Desk.on(container);
    final explore = _Explore(container)..show();
    final feed = explore.feed;
    // TMDB's row 2 and Anime's row 1 wait in flight when Explore is left:
    // the leave cuts them. Under the cover the page wants TMDB's row 4,
    // which the feed holds (Ruling 3F-82, I1).
    desk.hold(
      (call) => call == '/trending/tv/week' || call == 'section trending',
    );
    feed
      ..want(ExploreMode.tmdb, 1)
      ..want(ExploreMode.anime, 0);
    await _until(() => desk.held.length == 2);
    explore.leave();
    await _until(() => desk.held.every((request) => request.cancelled));
    desk.releaseAll();
    await _settle();
    feed.want(ExploreMode.tmdb, 3);
    await _settle();
    expect(desk.asks, hasLength(2));

    // The drop, at once, as Explore isn't watched.
    _warn(container, MemoryPressureLevel.critical);
    expect(explore.state, isA<ExploreFeedDropped>());
    await _settle();
    expect(explore.state, isA<ExploreFeedDropped>());
    expect(tmdb.requests, isEmpty);
    expect(aniList.requests, isEmpty);
    final asked = desk.asks.length;

    // The next build: every row and hero idle, and nothing asked, neither
    // what the leave cut nor what the page held.
    explore.show();
    final live = explore.live;
    for (final mode in [live.tmdb, live.anime]) {
      expect(mode.rows, everyElement(const ExploreRowIdle()));
      expect(mode.hero, const ExploreHeroIdle());
    }
    await _settle();
    expect(desk.asks, hasLength(asked));

    // Until the page wants rows.
    feed
      ..want(ExploreMode.tmdb, 1)
      ..want(ExploreMode.anime, 0);
    await _until(
      () =>
          explore.live.tmdb.rows[1] is ExploreRowShown &&
          explore.live.anime.rows[0] is ExploreRowShown,
    );
    expect(
      desk.asks.skip(asked),
      unorderedEquals(['/trending/tv/week', 'section trending']),
    );
  });

  test("a leave, a new generation and a return ask the new generation's rows "
      'alone', () async {
    final container = await app();
    final desk = _Desk.on(container);
    final explore = _Explore(container)..show();
    final feed = explore.feed;
    desk.hold(
      (call) => call == '/trending/tv/week' || call == '/movie/now_playing',
    );
    feed
      ..want(ExploreMode.tmdb, 1)
      ..want(ExploreMode.tmdb, 3);
    await _until(() => desk.held.length == 2);
    final generation = explore.live.tmdb.generation;
    // A covering page, the person's Filters: Explore is left, rows 2 and 4
    // cut.
    explore.leave();
    await _until(() => desk.held.every((request) => request.cancelled));
    desk.releaseAll();

    // Under it, new filters: a new generation, whose row 3 the page, built
    // again under the cover, wants at once: the feed holds it (Ruling
    // 3F-82, I1), and sends nothing. Row 4 it wants no more.
    feed.applyFilters(ExploreMode.tmdb, const ExploreFilters(year: 2004));
    expect(explore.live.tmdb.generation, isNot(generation));
    expect(explore.live.tmdb.rows, everyElement(const ExploreRowIdle()));
    feed.want(ExploreMode.tmdb, 2);
    await _settle();
    expect(desk.asks, hasLength(2));

    // The page pops: the return asks the new generation's held row, once,
    // and none of the old generation's cut rows, row 4 among them.
    explore.show();
    await _until(() => explore.live.tmdb.rows[2] is ExploreRowShown);
    await _settle();
    expect(
      desk.asks.take(2),
      unorderedEquals(['/trending/tv/week', '/movie/now_playing']),
    );
    expect(desk.asks.skip(2), ['/discover/tv']);
  });

  // In the case above the page's want puts the old generation's note aside,
  // so it can't tell whether the return checks the generation itself.
  test('a return asks nothing cut in an older generation, though the page '
      'held nothing since', () async {
    final container = await app();
    final desk = _Desk.on(container);
    final explore = _Explore(container)..show();
    final feed = explore.feed;
    // TMDB's row 2 and its hero wait in flight when Explore is left: the
    // leave cuts them.
    desk.hold(
      (call) => call == '/trending/tv/week' || call == '/trending/all/day',
    );
    feed
      ..want(ExploreMode.tmdb, 1)
      ..wantHero(ExploreMode.tmdb);
    await _until(() => desk.held.length == 2);
    explore.leave();
    await _until(() => desk.held.every((request) => request.cancelled));
    desk.releaseAll();

    // Under the cover, new filters, and the page wants nothing of them yet.
    feed.applyFilters(ExploreMode.tmdb, const ExploreFilters(year: 2004));
    await _settle();

    // The return asks nothing: what was cut went with its generation.
    explore.show();
    await _settle();
    expect(desk.asks.skip(2), isEmpty);
    expect(explore.live.tmdb.rows, everyElement(const ExploreRowIdle()));
    expect(explore.live.tmdb.hero, const ExploreHeroIdle());
  });

  test("setMode drops the other mode's cut: the return asks no twin of a row "
      'the page wanted again', () async {
    final container = await app();
    final desk = _Desk.on(container);
    final explore = _Explore(container)..show();
    final feed = explore.feed;
    // TMDB's row 2 waits in flight when Explore is left: the leave cuts it.
    desk.hold((call) => call == '/trending/tv/week');
    feed.want(ExploreMode.tmdb, 1);
    await _until(() => desk.held.length == 1);
    explore.leave();
    await _until(() => desk.held.every((request) => request.cancelled));
    desk.releaseAll();

    // Anime and back, under the cover: row 2 idle, which the page, built
    // again in the same generation, wants again (3F-7's review, M2): the
    // feed holds it (Ruling 3F-82, I1).
    feed
      ..setMode(ExploreMode.anime)
      ..setMode(ExploreMode.tmdb)
      ..want(ExploreMode.tmdb, 1);
    await _settle();
    expect(desk.count('/trending/tv/week'), 1);
    expect(explore.live.tmdb.rows[1], const ExploreRowIdle());

    // The return asks it once, and no twin: setMode forgot the cut.
    explore.show();
    await _until(() => explore.live.tmdb.rows[1] is ExploreRowShown);
    await _settle();
    expect(desk.count('/trending/tv/week'), 2);
  });

  // Ruling 3F-82 (I1): the return asks an idle row it owes, as a held row
  // is, beside a loading one; so the cut of the mode setMode stopped, whose
  // rows go idle, must be forgotten, or the return would ask a row of a
  // mode that doesn't show.
  test("setMode drops the other mode's cut: the return asks none of the "
      "stopped mode's rows", () async {
    final container = await app();
    final desk = _Desk.on(container);
    final explore = _Explore(container)..show();
    final feed = explore.feed;
    // TMDB's row 2 waits in flight when Explore is left: the leave cuts it.
    desk.hold((call) => call == '/trending/tv/week');
    feed.want(ExploreMode.tmdb, 1);
    await _until(() => desk.held.length == 1);
    explore.leave();
    await _until(() => desk.held.every((request) => request.cancelled));
    desk.releaseAll();

    // Anime chosen: TMDB's row 2 stopped, idle.
    feed.setMode(ExploreMode.anime);
    await _settle();
    expect(explore.live.tmdb.rows[1], const ExploreRowIdle());

    // The return asks nothing: TMDB doesn't show, and Anime owes nothing.
    final asked = desk.asks.length;
    explore.show();
    await _settle();
    expect(desk.asks.skip(asked), isEmpty);
    expect(explore.live.tmdb.rows[1], const ExploreRowIdle());
  });

  test("a refused key drops TMDB's cut: after Retry, the return asks no twin "
      'of a row the page wanted again', () async {
    final container = await app();
    final desk = _Desk.on(container);
    final explore = _Explore(container)..show();
    final feed = explore.feed;
    // TMDB's row 4 fails while Explore shows; its row 2 waits in flight
    // when Explore is left: the leave cuts it.
    tmdb.failNext(404);
    feed.want(ExploreMode.tmdb, 3);
    await _until(() => explore.live.tmdb.rows[3] is ExploreRowFailed);
    desk.hold((call) => call == '/trending/tv/week');
    feed.want(ExploreMode.tmdb, 1);
    await _until(() => desk.held.length == 1);
    explore.leave();
    await _until(() => desk.held.every((request) => request.cancelled));
    desk.releaseAll();

    // Under the cover, Retry asks row 4 again, and TMDB refuses the key
    // with a 401; Retry again reads it usable, and the page, built again in
    // the same generation, wants row 2 again (3F-7's review, M2): the feed
    // holds it (Ruling 3F-82, I1).
    tmdb.failNext(401);
    feed.retry(ExploreMode.tmdb);
    await _until(() => explore.live.tmdb.key == ExploreKeyState.refused);
    feed.retry(ExploreMode.tmdb);
    expect(explore.live.tmdb.key, ExploreKeyState.usable);
    feed.want(ExploreMode.tmdb, 1);
    await _settle();
    expect(desk.count('/trending/tv/week'), 1);

    // The return asks it once, and no twin: the refused key forgot the cut.
    explore.show();
    await _until(() => explore.live.tmdb.rows[1] is ExploreRowShown);
    await _settle();
    expect(desk.count('/trending/tv/week'), 2);
  });

  // Ruling 3F-82 (I1): as with setMode, the return would ask an idle row the
  // cut still noted; so a refused key's cut is forgotten, and the return asks
  // only what the page held after it: here nothing.
  test("a refused key drops TMDB's cut: with nothing held after it, the "
      'return asks nothing', () async {
    final container = await app();
    final desk = _Desk.on(container);
    final explore = _Explore(container)..show();
    final feed = explore.feed;
    // TMDB's row 4 fails while Explore shows; its row 2 waits in flight
    // when Explore is left: the leave cuts it.
    tmdb.failNext(404);
    feed.want(ExploreMode.tmdb, 3);
    await _until(() => explore.live.tmdb.rows[3] is ExploreRowFailed);
    desk.hold((call) => call == '/trending/tv/week');
    feed.want(ExploreMode.tmdb, 1);
    await _until(() => desk.held.length == 1);
    explore.leave();
    await _until(() => desk.held.every((request) => request.cancelled));
    desk.releaseAll();

    // Under the cover, Retry asks row 4 again, and TMDB refuses the key with
    // a 401; Retry again reads it usable. The page holds nothing.
    tmdb.failNext(401);
    feed.retry(ExploreMode.tmdb);
    await _until(() => explore.live.tmdb.key == ExploreKeyState.refused);
    feed.retry(ExploreMode.tmdb);
    expect(explore.live.tmdb.key, ExploreKeyState.usable);
    expect(explore.live.tmdb.rows[1], const ExploreRowIdle());

    // The return asks nothing: the refused key forgot the cut.
    final asked = desk.asks.length;
    explore.show();
    await _settle();
    expect(desk.asks.skip(asked), isEmpty);
    expect(explore.live.tmdb.rows[1], const ExploreRowIdle());
  });
}
