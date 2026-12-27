// Plan 3H (Task 3H-3a; Rulings 3H-3, 3H-5, 3H-7 and 3H-8's map; M2, M11,
// M12): the synced feed's states, one sync and Remove from Trakt. With no
// client id it is signed out and reads nothing; before the data layer it is
// not known; then a sync on the idle scheduler reads the token at its run,
// asks Trakt for the playback list once, and shows one card a title, newest
// paused first, each mapped to a TMDB title, through /find for an IMDb-only
// one, with its poster from TMDB's details; Remove deletes every playback id
// of a title. Whose list it is, Trakt's session says (plan 6E, 6E-5b): its
// own tests are tracker_sessions_test.dart, and a sign-in or a sign-out while
// the row shows is in synced_progress_account_test.dart.
//
// - Each case runs under test(), after the binding is up, the clock fixed at
//   2026-12-02 12:00 UTC until the case moves it. talker's history is
//   emptied before and after each, and debugPrint is silenced.
// - The feed is the app's own, over syncedContainer: Trakt's stand-in, TMDB's
//   stand-in with the person's key its made-up one, a store in memory and an
//   idle scheduler whose sync the case runs by hand. The feed is listened to
//   through container.listen, as Home's controller will listen to it.
// - flutter_test answers every HttpClient with a 400, so each case lifts
//   that, and lets a socket open to the loopback alone: one to any other host
//   is refused, and fails the case.
//
// Every token, client id and key is a plainly named fake, compared as a truth
// value and never printed: what talker logged is checked for them, quoting
// none, before any matcher reads it. Every title and id is made up.
@Timeout(Duration(seconds: 120))
library;

import 'dart:async';

import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_riverpod/flutter_riverpod.dart'
    show ProviderContainer, ProviderSubscription;
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart'
    show IdlePriority, IdleTask, TmdbConfig, TmdbKind, TmdbTitle;
import 'package:sky_data/sky_data.dart'
    show SecureKeys, TrackerTokens, skipClearanceExtra;
import 'package:sky_test/sky_test.dart'
    show
        LoopbackOnly,
        StandInRequest,
        TmdbStandIn,
        TraktStandIn,
        TraktStandInEntry,
        traktStandInEntries;
import 'package:skystream/common/background/idle_scheduler_provider.dart'
    show idleSchedulerProvider;
import 'package:skystream/common/data/data_providers.dart'
    show
        platformSecureStoreProvider,
        preferencesProvider,
        secureStore,
        secureStoreProvider;
import 'package:skystream/common/net/net_providers.dart'
    show clearanceHookProvider;
import 'package:skystream/common/tracking/synced_item.dart';
import 'package:skystream/common/tracking/synced_progress_feed.dart';
import 'package:skystream/common/tracking/tracker.dart'
    show Tracker, TrackerSession;
import 'package:skystream/common/tracking/tracker_sessions.dart'
    show trackerSessionProvider;
import 'package:skystream/core/logger/app_logger.dart' show talker;
import 'package:talker/talker.dart' as talker_api show LogLevel;

import '../../app/support/test_preferences.dart';
import '../../support/loopback_only.dart';
import '../../support/memory_secure_store.dart';
import '../../support/recording_clearance_hook.dart';
import '../../support/recording_idle_scheduler.dart';
import '../../support/test_logging.dart';
import 'support/synced_fakes.dart';

/// The token and the client id Trakt's stand-in takes, and a token it
/// refuses: made up, never a real token or id.
const _token = 'fake-3h3a-trakt-token-0301';
const _clientId = 'fake-3h3a-trakt-client-0301';
const _refused = 'fake-3h3a-refused-token-0302';

/// The person's TMDB key, the one TMDB's stand-in takes: made up too.
const _tmdbKey = 'fake-3h3a-tmdb-key-0303';

/// The clock at each case's start: 2026-12-02 12:00 UTC.
final _start = DateTime.utc(2026, 12, 2, 12);

/// The clock's time, which a case may move.
late DateTime _now;

/// The feed's case [description]: [body] under test(), the clock at [_start]
/// until the case moves [_now].
void _feedTest(String description, Future<void> Function() body) =>
    test(description, () {
      _now = _start;
      return withClock(Clock(() => _now), body);
    });

/// [hours] hours before the clock's start: when an entry was paused.
DateTime _ago(num hours) =>
    _start.subtract(Duration(minutes: (hours * 60).round()));

/// Every secure store the cases made, for the case that checks none was
/// written to or deleted from: none of [_accountStore]'s, whose person signs in
/// or out meanwhile.
final _stores = <MemorySecureStore>[];

/// A store holding [token] as Trakt's, or nothing when it is null.
MemorySecureStore _storeOf([String? token = _token]) {
  final store = MemorySecureStore({SecureKeys.traktAccessToken: ?token});
  _stores.add(store);
  return store;
}

/// A store holding the stand-in's token, for a case in which the person signs
/// in or out.
MemorySecureStore _accountStore([String token = _token]) =>
    MemorySecureStore({SecureKeys.traktAccessToken: token});

/// A film paused [ago] hours before the start.
TraktStandInEntry _film({
  required int id,
  required String title,
  int? tmdb,
  String? imdb,
  double progress = 50,
  required num ago,
}) => TraktStandInEntry.movie(
  id: id,
  title: title,
  tmdb: tmdb,
  imdb: imdb,
  progress: progress,
  pausedAt: _ago(ago),
);

/// An episode of [show] paused [ago] hours before the start.
TraktStandInEntry _episode({
  required int id,
  required String show,
  int? showTmdb,
  String? showImdb,
  int season = 1,
  int number = 1,
  String? imdb,
  double progress = 50,
  required num ago,
}) => TraktStandInEntry.episode(
  id: id,
  show: show,
  showTmdb: showTmdb,
  showImdb: showImdb,
  season: season,
  number: number,
  imdb: imdb,
  progress: progress,
  pausedAt: _ago(ago),
);

/// Each request a stand-in answered, as `<method> <path> <status>`: no
/// header, so no token, client id or key.
List<String> _asked(Iterable<StandInRequest> requests) => [
  for (final request in requests)
    '${request.method} ${request.path} ${request.status}',
];

/// What no log line may hold (Ruling 3H-9): the made-up token, client id and
/// key, the refused token, a bearer and the list's path.
const List<String> _logNeedles = [
  _token,
  _clientId,
  _refused,
  _tmdbKey,
  'Bearer ',
  '/sync/playback',
];

/// talker's warnings are [lines], once nothing it logged holds a needle:
/// `expectLogHoldsNone` checks first and quotes none, so the matcher after it
/// prints no made-up value, whatever a fault logs.
void _expectWarnings(List<String> lines, {String? reason}) {
  expectLogHoldsNone(_logNeedles);
  expect(loggedMessages(talker_api.LogLevel.warning), lines, reason: reason);
}

/// `/find`'s answer when TMDB knows the id of nothing.
const Map<String, Object?> _foundNothing = {
  'movie_results': <Object?>[],
  'person_results': <Object?>[],
  'tv_results': <Object?>[],
  'tv_episode_results': <Object?>[],
  'tv_season_results': <Object?>[],
};

/// `/find`'s answer for an episode's own IMDb id, as TMDB gives one: in a
/// list of its own, with its series' id.
Map<String, Object?> _foundEpisodeOf(int series) => {
  ..._foundNothing,
  'tv_episode_results': [
    {'id': 90000 + series, 'show_id': series},
  ],
};

/// `/find`'s answer naming a film [film] and a series [series] at once.
Map<String, Object?> _foundBoth({required int film, required int series}) => {
  ..._foundNothing,
  'movie_results': [
    {'id': film},
  ],
  'tv_results': [
    {'id': series},
  ],
};

/// What a card shows, its poster and playback ids aside, as plain values.
(TmdbKind, int, String?, String, String?, int?, int?) _shown(SyncedItem item) =>
    (
      item.target.kind,
      item.target.id,
      item.target.name,
      item.title,
      item.imdbId,
      item.season,
      item.episode,
    );

/// The feed of a case: the app's, in [container], listened to as Home's
/// controller will listen to it, with the scheduler and the store it runs on.
final class _Feed {
  _Feed(this.container, this.scheduler, this.store) {
    _subscription = container.listen<SyncedProgressState>(
      syncedProgressFeedProvider,
      (_, next) => states.add(next),
      fireImmediately: true,
    );
  }

  final ProviderContainer container;
  final RecordingIdleScheduler scheduler;
  final MemorySecureStore store;

  /// Each state the feed gave, from its first.
  final states = <SyncedProgressState>[];

  late final ProviderSubscription<SyncedProgressState> _subscription;

  /// The feed's state now.
  SyncedProgressState get state => _subscription.read();

  /// The cards it shows.
  List<SyncedItem> get items => (state as SyncedShown).items;

  /// When its list was fetched.
  DateTime get fetchedAt => (state as SyncedShown).fetchedAt;

  /// Lets the build, the data layer's readiness and the first schedule land.
  Future<void> settle() => pumpEventQueue();

  /// Runs the pending sync by hand, as the scheduler would at an idle moment.
  Future<void> sync({FakeIdleContext? context}) =>
      scheduler.run(kSyncedTaskId, context: context);

  /// Trakt's sign-in, as the trackers' page will use it.
  TrackerSession get session =>
      container.read(trackerSessionProvider(Tracker.trakt));

  /// Remove from Trakt, confirmed on [item].
  Future<bool> remove(SyncedItem item) =>
      container.read(syncedProgressFeedProvider.notifier).remove(item);
}

/// A card for film 1, as a press would give it.
final _filmOneCard = SyncedItem(
  target: const TmdbTitle(TmdbKind.movie, 1, name: 'Stand-in Film 1'),
  title: 'Stand-in Film 1',
  playbackIds: const [100],
  progress: 0.5,
  pausedAt: _start,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late TraktStandIn trakt;
  late TmdbStandIn tmdb;
  late LoopbackOnly guard;

  setUp(() async {
    final printing = debugPrint;
    debugPrint = (String? message, {int? wrapWidth}) {};
    addTearDown(() => debugPrint = printing);
    talker.cleanHistory();
    addTearDown(talker.cleanHistory);
    guard = holdSocketsToLoopback();
    void forgetKeys() {
      TmdbConfig.setUserApiKey(null);
      TmdbConfig.setNuvioApiKey(null);
    }

    forgetKeys();
    addTearDown(forgetKeys);
    TmdbConfig.setUserApiKey(_tmdbKey);
    trakt = await TraktStandIn.start(clientId: _clientId, token: _token);
    addTearDown(trakt.close);
    tmdb = await TmdbStandIn.start(key: _tmdbKey);
    addTearDown(tmdb.close);
  });

  /// The feed of a case over the stand-ins, settled: its store [store], or
  /// one holding the stand-in's token.
  Future<_Feed> feedOf({
    MemorySecureStore? store,
    RecordingIdleScheduler? scheduler,
    String? clientId,
    bool? signedIn,
    Future<void>? dataReady,
    List<Override> overrides = const [],
  }) async {
    final given = store ?? _storeOf();
    final runs = scheduler ?? RecordingIdleScheduler();
    final feed = _Feed(
      syncedContainer(
        trakt: trakt,
        tmdb: tmdb,
        store: given,
        scheduler: runs,
        dataReady: dataReady,
        clientId: clientId,
        signedIn: signedIn,
        overrides: overrides,
      ),
      runs,
      given,
    );
    await feed.settle();
    return feed;
  }

  /// TMDB's stand-in's poster [name] at w500, as details gives it.
  String poster(String name) => '${tmdb.images}/w500/poster/$name.png';

  _feedTest(
    'with no client id the feed is signed out: it reads no token, reads no '
    'idle scheduler (a counting override) and schedules nothing',
    () async {
      trakt.serve([_film(id: 100, title: 'Stand-in Film 1', tmdb: 1, ago: 0)]);
      for (final none in ['', ' \t ']) {
        var schedulerReads = 0;
        final scheduler = RecordingIdleScheduler();
        final store = _storeOf();
        final feed = await feedOf(
          store: store,
          scheduler: scheduler,
          clientId: none,
          overrides: [
            idleSchedulerProvider.overrideWith((ref) {
              schedulerReads++;
              return scheduler;
            }),
          ],
        );
        final what = 'a client id of ${none.length} white-space characters';
        expect(feed.states, [const SyncedSignedOut()], reason: what);
        expect(store.reads, 0, reason: what);
        expect(schedulerReads, 0, reason: what);
        expect(scheduler.scheduled, isEmpty, reason: what);
        // A press reads and asks nothing either.
        expect(await feed.remove(_filmOneCard), isFalse, reason: what);
        expect(feed.states, [const SyncedSignedOut()], reason: what);
        expect(store.reads, 0, reason: what);
        expect(schedulerReads, 0, reason: what);
      }
      expect(trakt.requests, isEmpty);
      expect(tmdb.requests, isEmpty);
    },
  );

  _feedTest(
    'before the data layer is ready the feed is not known and reads nothing',
    () async {
      trakt.serve([_film(id: 100, title: 'Stand-in Film 1', tmdb: 1, ago: 0)]);
      final ready = Completer<void>();
      var schedulerReads = 0;
      final scheduler = RecordingIdleScheduler();
      final store = _storeOf();
      final feed = await feedOf(
        store: store,
        scheduler: scheduler,
        dataReady: ready.future,
        overrides: [
          idleSchedulerProvider.overrideWith((ref) {
            schedulerReads++;
            return scheduler;
          }),
        ],
      );
      expect(feed.states, [const SyncedNotKnown()]);
      expect(store.reads, 0);
      expect(schedulerReads, 0);
      expect(scheduler.scheduled, isEmpty);
      expect(await feed.remove(_filmOneCard), isFalse);
      expect(
        store.reads,
        0,
        reason: 'a press before the data layer reads none',
      );
      expect(trakt.requests, isEmpty);
      expect(tmdb.requests, isEmpty);

      // Once it is ready, the first sync is scheduled, and still nothing is
      // read or asked: the token is read at the sync's run.
      ready.complete();
      await feed.settle();
      expect(scheduler.pending(kSyncedTaskId), isNotNull);
      expect(schedulerReads, 1);
      expect(store.reads, 0);
      expect(feed.states, [const SyncedNotKnown()]);
      expect(trakt.requests, isEmpty);
    },
  );

  _feedTest(
    'its first sync is scheduled at normal priority, and nothing is asked '
    'before it runs',
    () async {
      trakt.serve([_film(id: 100, title: 'Stand-in Film 1', tmdb: 1, ago: 0)]);
      final feed = await feedOf();
      expect(feed.scheduler.scheduled, hasLength(1));
      final task = feed.scheduler.pending(kSyncedTaskId);
      expect(task, isNotNull);
      expect(task!.id, kSyncedTaskId);
      expect(task.priority, IdlePriority.normal);
      expect(task.notBefore, isNull, reason: 'at the first idle moment');
      expect(task.runLimit, IdleTask.defaultRunLimit);
      // Nothing is read or asked until it runs, however long that is.
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(feed.store.reads, 0);
      expect(trakt.requests, isEmpty);
      expect(tmdb.requests, isEmpty);
      expect(feed.states, [const SyncedNotKnown()]);
      expect(feed.scheduler.scheduled, hasLength(1));
      expect(kSyncedTaskId, 'tracking.synced-progress');
      expect(kSyncedMaxItems, 20);
      expect(kSyncedFloor, const Duration(minutes: 15));
    },
  );

  _feedTest(
    'with nobody signed in a sync reads nothing, a sign-in with nothing in the '
    'store is over, and a store that throws fails it, logged once by its type',
    () async {
      trakt.serve([_film(id: 100, title: 'Stand-in Film 1', tmdb: 1, ago: 0)]);
      final cases =
          <
            (
              String,
              MemorySecureStore, {
              int reads,
              SyncedProgressState end,
              List<String> log,
            })
          >[
            (
              'nobody signed in',
              _storeOf(null),
              reads: 0,
              end: const SyncedSignedOut(),
              log: [],
            ),
            (
              'signed in, and blanks in the store',
              _storeOf(' \t\n '),
              reads: 3,
              end: const SyncedSignedOut(),
              log: ['Trakt: the sign-in has ended'],
            ),
            (
              'signed in, and a store that throws',
              _storeOf()..failReads = true,
              reads: 1,
              end: const SyncedFailed(),
              log: ['Trakt: the token could not be read (PlatformException)'],
            ),
          ];
      for (final (what, store, :reads, :end, :log) in cases) {
        talker.cleanHistory();
        final feed = await feedOf(store: store);
        await feed.sync();
        expect(feed.states, [const SyncedNotKnown(), end], reason: what);
        expect(store.reads, reads, reason: what);
        expectLogHoldsNone(_logNeedles);
        expect(
          [for (final entry in talker.history) entry.message],
          log,
          reason: what,
        );
      }
      expect(trakt.requests, isEmpty);
      expect(tmdb.requests, isEmpty);
    },
  );

  _feedTest(
    'a sync reads the token at its run, asks Trakt once and shows one card a '
    'title, newest paused first, at most 20',
    () async {
      // 30 titles with a TMDB title and a film with no id at all, as
      // traktStandInEntries makes them: films 1 to 14 (5 and 10 by their IMDb
      // id alone), film 15 with none, then series 1001 to 1016 (1005, 1010
      // and 1015 by their IMDb id alone), the last paused at two episodes.
      trakt.serve(traktStandInEntries(now: _start, movies: 15, episodes: 16));
      final store = _accountStore();
      final feed = await feedOf(store: store);
      expect(store.reads, 0, reason: 'nothing is read before the run');
      await feed.sync();
      expect(store.reads, 3, reason: 'the token, what renews it, and its end');
      expect(_asked(trakt.requests), ['GET /sync/playback 200']);
      expect(feed.states, hasLength(3));
      expect(feed.states[0], const SyncedNotKnown());
      expect(feed.states[1], const SyncedWaiting());
      expect(feed.fetchedAt, _start);

      final items = feed.items;
      expect(
        [for (final item in items) (item.target.kind, item.target.id)],
        [
          for (var n = 1; n <= 14; n++) (TmdbKind.movie, n),
          for (var k = 1; k <= 6; k++) (TmdbKind.tv, 1000 + k),
        ],
      );
      // One card a title, each its one entry, newest paused first.
      for (var i = 0; i < items.length; i++) {
        final entry = i < 14 ? i : i + 1; // film 15, the 15th, has no card
        expect(items[i].playbackIds, [100 + entry], reason: 'card $i');
        expect(items[i].pausedAt, _ago(entry), reason: 'card $i');
        expect(
          items[i].progress,
          (5 + entry * 37 % 79) / 100,
          reason: 'card $i',
        );
      }
      expect(
        items[0],
        (SyncedItem(
          target: const TmdbTitle(TmdbKind.movie, 1, name: 'Stand-in Film 1'),
          title: 'Stand-in Film 1',
          playbackIds: const [100],
          posterUrl: poster('m1'),
          progress: 0.05,
          imdbId: 'tt900000001',
          pausedAt: _start,
        )),
      );
      // Film 5, by its IMDb id through /find.
      expect(_shown(items[4]), (
        TmdbKind.movie,
        5,
        'Stand-in Film 5',
        'Stand-in Film 5',
        'tt900000005',
        null,
        null,
      ));
      // Series 1001's episode 2·2, and series 1005 through /find.
      expect(_shown(items[14]), (
        TmdbKind.tv,
        1001,
        'Stand-in Series 1001',
        'Stand-in Series 1001',
        'tt910001001',
        2,
        2,
      ));
      expect(items[14].posterUrl, poster('t1001'));
      expect(_shown(items[18]), (
        TmdbKind.tv,
        1005,
        'Stand-in Series 1005',
        'Stand-in Series 1005',
        'tt910001005',
        2,
        3,
      ));
      // TMDB was asked the three IMDb-only titles' /find, then each card's
      // details, newest first.
      expect(_asked(tmdb.requests), [
        'GET /3/find/tt900000005 200',
        'GET /3/find/tt900000010 200',
        'GET /3/find/tt910001005 200',
        for (var n = 1; n <= 14; n++) 'GET /3/movie/$n 200',
        for (var k = 1; k <= 6; k++) 'GET /3/tv/${1000 + k} 200',
      ]);

      // The next sync asks with what the session has by now; and once the
      // person has signed out, nothing is read or asked any more.
      await feed.sync();
      expect(store.reads, 3);
      expect(trakt.requests, hasLength(2));
      await feed.session.signOut();
      expect(feed.state, const SyncedSignedOut());
      await feed.sync();
      expect(store.reads, 3);
      expect(feed.state, const SyncedSignedOut());
      expect(trakt.requests, hasLength(2));
    },
  );

  _feedTest(
    "titles are mapped newest first until 20 cards are made: titles find can't "
    'place, or that merge, leave no gap an older title could fill; at most 40 '
    'titles are looked at',
    () async {
      // The second newest title /find places nowhere; the third merges into
      // the newest. Films 2 to 20 come after, then film 21, and film 22 by
      // its IMDb id alone.
      trakt.serve([
        _film(
          id: 400,
          title: 'Stand-in Film 1',
          tmdb: 1,
          imdb: 'tt900000001',
          ago: 0,
        ),
        _film(id: 401, title: 'Stand-in Unknown', imdb: 'tt0000000', ago: 1),
        _film(
          id: 402,
          title: 'Stand-in Film 1 Cut',
          imdb: 'tt900000001',
          ago: 2,
        ),
        for (var n = 2; n <= 20; n++)
          _film(id: 401 + n, title: 'Stand-in Film $n', tmdb: n, ago: n + 1),
        _film(id: 422, title: 'Stand-in Film 21', tmdb: 21, ago: 22),
        _film(id: 423, title: 'Stand-in Film 22', imdb: 'tt900000022', ago: 23),
      ]);
      final feed = await feedOf();
      await feed.sync();
      final items = feed.items;
      expect(items, hasLength(20));
      expect(
        [for (final item in items) item.target.id],
        [for (var n = 1; n <= 20; n++) n],
      );
      expect(items.first.playbackIds, [400, 402], reason: 'the two merged');
      expect(items.last.playbackIds, [421]);
      // Film 21 is never looked at, and film 22's /find never asked: the
      // map stopped at its 20th card.
      expect(_asked(tmdb.requests), [
        'GET /3/find/tt0000000 200',
        'GET /3/find/tt900000001 200',
        for (var n = 1; n <= 20; n++) 'GET /3/movie/$n 200',
      ]);

      // The 40th title is the last looked at: 39 titles /find places
      // nowhere, then film 41, then film 42 by its IMDb id, which /find would
      // place, and film 43.
      final asked = tmdb.requests.length;
      tmdb.failNext(200, times: 39, body: _foundNothing);
      trakt.serve([
        for (var n = 1; n <= 39; n++)
          _film(
            id: 500 + n,
            title: 'Stand-in Film $n',
            imdb: 'tt9${'$n'.padLeft(8, '0')}',
            ago: n,
          ),
        _film(id: 540, title: 'Stand-in Film 41', tmdb: 41, ago: 40),
        _film(id: 541, title: 'Stand-in Film 42', imdb: 'tt900000042', ago: 41),
        _film(id: 542, title: 'Stand-in Film 43', tmdb: 43, ago: 42),
      ]);
      final second = await feedOf();
      await second.sync();
      expect([for (final item in second.items) item.target.id], [41]);
      expect(_asked(tmdb.requests.skip(asked)), [
        for (var n = 1; n <= 39; n++)
          'GET /3/find/tt9${'$n'.padLeft(8, '0')} 200',
        'GET /3/movie/41 200',
      ]);
    },
  );

  _feedTest(
    "a show paused at three episodes is one card: its newest episode's S E and "
    'progress, its three playback ids',
    () async {
      final entries = [
        _episode(
          id: 600,
          show: 'Stand-in Series 1003',
          showTmdb: 1003,
          showImdb: 'tt910001003',
          progress: 90,
          ago: 5,
        ),
        _film(id: 601, title: 'Stand-in Film 2', tmdb: 2, progress: 20, ago: 2),
        _episode(
          id: 602,
          show: 'Stand-in Series 1003',
          showTmdb: 1003,
          showImdb: 'tt910001003',
          number: 2,
          progress: 30,
          ago: 1,
        ),
        _episode(
          id: 603,
          show: 'Stand-in Series 1003',
          showTmdb: 1003,
          showImdb: 'tt910001003',
          season: 2,
          progress: 62.5,
          ago: 0,
        ),
      ];
      trakt.serve(entries);
      // Trakt's answer scripted oldest first, an order the stand-in never
      // gives: the feed orders the entries by when each was paused.
      trakt.failNext(200, body: [for (final entry in entries) entry.toJson()]);
      final feed = await feedOf();
      await feed.sync();
      expect(feed.items, [
        SyncedItem(
          target: const TmdbTitle(
            TmdbKind.tv,
            1003,
            name: 'Stand-in Series 1003',
          ),
          title: 'Stand-in Series 1003',
          playbackIds: const [603, 602, 600],
          posterUrl: poster('t1003'),
          progress: 0.625,
          season: 2,
          episode: 1,
          imdbId: 'tt910001003',
          pausedAt: _ago(0),
        ),
        SyncedItem(
          target: const TmdbTitle(TmdbKind.movie, 2, name: 'Stand-in Film 2'),
          title: 'Stand-in Film 2',
          playbackIds: const [601],
          posterUrl: poster('m2'),
          progress: 0.2,
          pausedAt: _ago(2),
        ),
      ]);
      expect(_asked(trakt.requests), ['GET /sync/playback 200']);
      expect(_asked(tmdb.requests), [
        'GET /3/tv/1003 200',
        'GET /3/movie/2 200',
      ]);
    },
  );

  _feedTest(
    'a title with a TMDB id opens TmdbTitle of its kind; an IMDb-only film or '
    "show maps through find; an IMDb-only episode's series maps through its "
    "own IMDb id; one with no id, or that find doesn't place, has no card",
    () async {
      trakt.serve([
        // A film and a series by their TMDB ids: no /find.
        _film(
          id: 300,
          title: 'Stand-in Film 3',
          tmdb: 3,
          imdb: 'tt900000003',
          ago: 0,
        ),
        _episode(
          id: 301,
          show: 'Stand-in Series 1002',
          showTmdb: 1002,
          showImdb: 'tt910001002',
          number: 2,
          ago: 1,
        ),
        // An episode whose series has no id: its own IMDb id, which /find
        // answers as TMDB answers an episode's, with its series' id.
        _episode(
          id: 302,
          show: 'Stand-in Series 1007',
          season: 2,
          number: 3,
          imdb: 'tt900000050',
          ago: 2,
        ),
        // An episode whose series' IMDb id /find places nowhere: then its
        // own.
        _episode(
          id: 303,
          show: 'Stand-in Series 1006',
          showImdb: 'tt910001020',
          imdb: 'tt900000051',
          ago: 3,
        ),
        // A series and a film whose /find names a film and a series both:
        // each takes its own kind.
        _episode(
          id: 304,
          show: 'Stand-in Series 1009',
          showImdb: 'tt910001009',
          ago: 4,
        ),
        _film(id: 305, title: 'Stand-in Film 11', imdb: 'tt900000011', ago: 5),
        // A film whose /find names an id no TmdbTitle holds: no card.
        _film(
          id: 313,
          title: 'Stand-in Film 15',
          imdb: 'tt900000015',
          ago: 5.5,
        ),
        // A film and a series by their IMDb ids, as TMDB's stand-in finds
        // them.
        _film(id: 306, title: 'Stand-in Film 4', imdb: 'tt900000004', ago: 6),
        _episode(
          id: 307,
          show: 'Stand-in Series 1005',
          showImdb: 'tt910001005',
          ago: 7,
        ),
        // No card: an id /find places nowhere; an id /find fails on (the
        // stand-in's 404); a film and an episode with no id at all.
        _film(id: 308, title: 'Stand-in Film 12', imdb: 'tt0000000', ago: 8),
        _film(id: 309, title: 'Stand-in Film 13', imdb: 'tt0000001', ago: 9),
        _film(id: 310, title: 'Stand-in Film 14', ago: 10),
        _episode(id: 311, show: 'Stand-in Series 1010', ago: 11),
        // A series by its TMDB id alone.
        _episode(
          id: 312,
          show: 'Stand-in Series 1008',
          showTmdb: 1008,
          ago: 12,
        ),
      ]);
      // The first six /find requests, in the order the map asks them,
      // answer as scripted: TMDB's stand-in serves no episode's IMDb id, and
      // names one kind a find.
      tmdb
        ..failNext(200, body: _foundEpisodeOf(1007))
        ..failNext(200, body: _foundNothing)
        ..failNext(200, body: _foundEpisodeOf(1006))
        ..failNext(200, body: _foundBoth(film: 9, series: 1009))
        ..failNext(200, body: _foundBoth(film: 11, series: 1011))
        ..failNext(
          200,
          body: {
            ..._foundNothing,
            'movie_results': [
              {'id': 0},
            ],
          },
        );
      final feed = await feedOf();
      await feed.sync();
      expect(
        [for (final item in feed.items) _shown(item)],
        [
          (
            TmdbKind.movie,
            3,
            'Stand-in Film 3',
            'Stand-in Film 3',
            'tt900000003',
            null,
            null,
          ),
          (
            TmdbKind.tv,
            1002,
            'Stand-in Series 1002',
            'Stand-in Series 1002',
            'tt910001002',
            1,
            2,
          ),
          (
            TmdbKind.tv,
            1007,
            'Stand-in Series 1007',
            'Stand-in Series 1007',
            null,
            2,
            3,
          ),
          (
            TmdbKind.tv,
            1006,
            'Stand-in Series 1006',
            'Stand-in Series 1006',
            'tt910001020',
            1,
            1,
          ),
          (
            TmdbKind.tv,
            1009,
            'Stand-in Series 1009',
            'Stand-in Series 1009',
            'tt910001009',
            1,
            1,
          ),
          (
            TmdbKind.movie,
            11,
            'Stand-in Film 11',
            'Stand-in Film 11',
            'tt900000011',
            null,
            null,
          ),
          (
            TmdbKind.movie,
            4,
            'Stand-in Film 4',
            'Stand-in Film 4',
            'tt900000004',
            null,
            null,
          ),
          (
            TmdbKind.tv,
            1005,
            'Stand-in Series 1005',
            'Stand-in Series 1005',
            'tt910001005',
            1,
            1,
          ),
          (
            TmdbKind.tv,
            1008,
            'Stand-in Series 1008',
            'Stand-in Series 1008',
            null,
            1,
            1,
          ),
        ],
      );
      expect(
        [for (final item in feed.items) item.playbackIds],
        [
          [300],
          [301],
          [302],
          [303],
          [304],
          [305],
          [306],
          [307],
          [312],
        ],
      );
      // The stand-in's 404 for tt0000001 is the server's, not recorded.
      expect(_asked(tmdb.requests), [
        'GET /3/find/tt900000050 200',
        'GET /3/find/tt910001020 200',
        'GET /3/find/tt900000051 200',
        'GET /3/find/tt910001009 200',
        'GET /3/find/tt900000011 200',
        'GET /3/find/tt900000015 200',
        'GET /3/find/tt900000004 200',
        'GET /3/find/tt910001005 200',
        'GET /3/find/tt0000000 200',
        'GET /3/movie/3 200',
        'GET /3/tv/1002 200',
        'GET /3/tv/1007 200',
        'GET /3/tv/1006 200',
        'GET /3/tv/1009 200',
        'GET /3/movie/11 200',
        'GET /3/movie/4 200',
        'GET /3/tv/1005 200',
        'GET /3/tv/1008 200',
      ]);
      _expectWarnings(['tmdb: find failed (notFound)']);
    },
  );

  _feedTest(
    "two titles that come to one target are one card, the newer's",
    () async {
      final entries = [
        _episode(
          id: 700,
          show: 'Stand-in Series 1004',
          showTmdb: 1004,
          number: 2,
          progress: 40,
          ago: 0,
        ),
        _film(
          id: 701,
          title: 'Stand-in Film 6',
          tmdb: 6,
          imdb: 'tt900000006',
          progress: 45,
          ago: 1,
        ),
        _film(id: 702, title: 'Stand-in Film 7', tmdb: 7, ago: 2),
        // Older titles of their own, by IMDb id alone, that /find brings to
        // film 6 and series 1004.
        _film(
          id: 703,
          title: 'Stand-in Film 6: Extended',
          imdb: 'tt900000006',
          progress: 80,
          ago: 3,
        ),
        _episode(
          id: 704,
          show: 'Stand-in Series 1004 (Remastered)',
          showImdb: 'tt910001004',
          progress: 70,
          ago: 4,
        ),
      ];
      trakt.serve(entries);
      // Trakt's answer scripted oldest first, an order the stand-in never
      // gives: the newer title is the newer by its pause, not by its place.
      trakt.failNext(
        200,
        body: [for (final entry in entries.reversed) entry.toJson()],
      );
      final feed = await feedOf();
      await feed.sync();
      expect(feed.items, [
        SyncedItem(
          target: const TmdbTitle(
            TmdbKind.tv,
            1004,
            name: 'Stand-in Series 1004',
          ),
          title: 'Stand-in Series 1004',
          playbackIds: const [700, 704],
          posterUrl: poster('t1004'),
          progress: 0.4,
          season: 1,
          episode: 2,
          pausedAt: _ago(0),
        ),
        SyncedItem(
          target: const TmdbTitle(TmdbKind.movie, 6, name: 'Stand-in Film 6'),
          title: 'Stand-in Film 6',
          playbackIds: const [701, 703],
          posterUrl: poster('m6'),
          progress: 0.45,
          imdbId: 'tt900000006',
          pausedAt: _ago(1),
        ),
        SyncedItem(
          target: const TmdbTitle(TmdbKind.movie, 7, name: 'Stand-in Film 7'),
          title: 'Stand-in Film 7',
          playbackIds: const [702],
          posterUrl: poster('m7'),
          progress: 0.5,
          pausedAt: _ago(2),
        ),
      ]);
      expect(_asked(tmdb.requests), [
        'GET /3/find/tt900000006 200',
        'GET /3/find/tt910001004 200',
        'GET /3/tv/1004 200',
        'GET /3/movie/6 200',
        'GET /3/movie/7 200',
      ]);
    },
  );

  // Task 3H-3a's review, M3 (Ruling 3H-26): the kind is in each of the
  // feed's three keys, the title's, the card's and Remove's filter.
  _feedTest(
    'a film and a series of one TMDB id are two cards, and removing one '
    "never deletes the other's playback",
    () async {
      // TMDB numbers films and series apart, so film 1004 and series 1004
      // are two titles. TMDB's stand-in has no film 1004: its details is a
      // 404, and its card has no poster.
      trakt.serve([
        _film(id: 900, title: 'Stand-in Film 1004', tmdb: 1004, ago: 0),
        _episode(id: 901, show: 'Stand-in Series 1004', showTmdb: 1004, ago: 1),
        _episode(
          id: 902,
          show: 'Stand-in Series 1004',
          showTmdb: 1004,
          number: 2,
          ago: 2,
        ),
      ]);
      final feed = await feedOf();
      await feed.sync();
      expect(
        [for (final item in feed.items) (item.target.kind, item.target.id)],
        [(TmdbKind.movie, 1004), (TmdbKind.tv, 1004)],
      );
      expect(
        [for (final item in feed.items) item.playbackIds],
        [
          [900],
          [901, 902],
        ],
      );
      expect(
        [for (final item in feed.items) item.posterUrl],
        [null, poster('t1004')],
      );
      // Film 1004's details went to a path the stand-in doesn't route, whose
      // 404 it doesn't record.
      expect(_asked(tmdb.requests), ['GET /3/tv/1004 200']);

      // Removing the film deletes its playback alone, and leaves the
      // series' card.
      final [film, series] = feed.items;
      expect(await feed.remove(film), isTrue);
      expect(trakt.removed, [900]);
      expect(feed.items, [series]);

      // Removing the series deletes its two, and nothing else.
      expect(await feed.remove(series), isTrue);
      expect(trakt.removed, [900, 901, 902]);
      expect(feed.items, isEmpty);
      _expectWarnings(['tmdb: details failed (notFound)']);
    },
  );

  _feedTest(
    "each card's poster is details' w500 poster; a details that fails leaves "
    'it null and the card stays',
    () async {
      trakt.serve([
        _film(id: 800, title: 'Stand-in Film 1', tmdb: 1, ago: 0),
        _film(id: 801, title: 'Stand-in Film 2', tmdb: 2, ago: 1),
        // A TMDB id TMDB's stand-in lacks: its details is a 404.
        _film(id: 802, title: 'Stand-in Film 999', tmdb: 999, ago: 2),
        _episode(id: 803, show: 'Stand-in Series 1001', showTmdb: 1001, ago: 3),
      ]);
      // Film 1's details fails offline: a 500, and sky_net's two retries.
      tmdb.failNext(500, times: 3);
      final feed = await feedOf();
      await feed.sync();
      expect(
        [for (final item in feed.items) item.target.id],
        [1, 2, 999, 1001],
      );
      expect(
        [for (final item in feed.items) item.posterUrl],
        [null, poster('m2'), null, poster('t1001')],
      );
      expect(_asked(tmdb.requests), [
        'GET /3/movie/1 500',
        'GET /3/movie/1 500',
        'GET /3/movie/1 500',
        'GET /3/movie/2 200',
        'GET /3/tv/1001 200',
      ]);
      _expectWarnings([
        'tmdb: details failed (offline)',
        'tmdb: details failed (notFound)',
      ]);
    },
  );

  _feedTest(
    'with no TMDB key, titles with a TMDB id keep their cards with no poster, '
    'and IMDb-only ones have none',
    () async {
      TmdbConfig.setUserApiKey(null);
      expect(
        TmdbConfig.apiKey.isEmpty,
        isTrue,
        reason: 'a test run is given no TMDB_API_KEY',
      );
      trakt.serve([
        _film(id: 900, title: 'Stand-in Film 1', tmdb: 1, ago: 0),
        _film(id: 901, title: 'Stand-in Film 4', imdb: 'tt900000004', ago: 1),
        _episode(id: 902, show: 'Stand-in Series 1002', showTmdb: 1002, ago: 2),
        _episode(
          id: 903,
          show: 'Stand-in Series 1005',
          showImdb: 'tt910001005',
          ago: 3,
        ),
        _episode(
          id: 904,
          show: 'Stand-in Series 1007',
          imdb: 'tt900000050',
          ago: 4,
        ),
      ]);
      final feed = await feedOf();
      await feed.sync();
      expect(
        [for (final item in feed.items) _shown(item)],
        [
          (
            TmdbKind.movie,
            1,
            'Stand-in Film 1',
            'Stand-in Film 1',
            null,
            null,
            null,
          ),
          (
            TmdbKind.tv,
            1002,
            'Stand-in Series 1002',
            'Stand-in Series 1002',
            null,
            1,
            1,
          ),
        ],
      );
      expect([for (final item in feed.items) item.posterUrl], [null, null]);
      expect(tmdb.requests, isEmpty, reason: 'no key asks TMDB nothing');
      expectLogHoldsNone(_logNeedles);
      expect(talker.history.length, 0, reason: 'no key logs nothing');
    },
  );

  _feedTest('a token the service refuses, with none to renew it, ends the sign-in: '
      'signed out, and nobody asks with it again', () async {
    trakt.serve([
      _film(id: 100, title: 'Stand-in Film 1', tmdb: 1, ago: 0),
      _film(id: 101, title: 'Stand-in Film 2', tmdb: 2, ago: 1),
    ]);
    final store = _accountStore(_refused);
    final feed = await feedOf(store: store);
    await feed.sync();
    expect(feed.states, [
      const SyncedNotKnown(),
      const SyncedWaiting(),
      const SyncedSignedOut(),
    ]);
    expect(_asked(trakt.requests), ['GET /sync/playback 401']);
    _expectWarnings(['trakt: playback failed (refused)']);

    // The sign-in is over, since nothing renews it: nobody asks with it again,
    // not the next sync and not a press.
    await feed.sync();
    expect(await feed.remove(_filmOneCard), isFalse);
    expect(store.reads, 3, reason: 'its three names, once');
    expect(_asked(trakt.requests), ['GET /sync/playback 401']);
    expect(feed.state, const SyncedSignedOut());

    // The next sign-in asks again.
    await feed.session.connected(const TrackerTokens(access: _token));
    await feed.sync();
    expect(_asked(trakt.requests), [
      'GET /sync/playback 401',
      'GET /sync/playback 200',
    ]);
    expect([for (final item in feed.items) item.target.id], [1, 2]);
  });

  _feedTest(
    'the token as the plaintext preference alone, the secure store empty, is '
    'signed out: nothing asked',
    () async {
      trakt.serve([_film(id: 100, title: 'Stand-in Film 1', tmdb: 1, ago: 0)]);
      // The session asks its store alone. A plain copy is for the app's own
      // store to find (6E-R5), as in the case below; this one is a bare store.
      final prefs = await testPreferences();
      await prefs.setRaw(SecureKeys.traktAccessToken, _token);
      final store = _storeOf(null);
      final feed = await feedOf(
        store: store,
        signedIn: true,
        overrides: [preferencesProvider.overrideWithValue(prefs)],
      );
      await feed.sync();
      expect(feed.states, [const SyncedNotKnown(), const SyncedSignedOut()]);
      expect(await feed.remove(_filmOneCard), isFalse);
      expect(store.reads, 3);
      expect(trakt.requests, isEmpty);
      expect(tmdb.requests, isEmpty);
      expect(
        prefs.peekRaw(SecureKeys.traktAccessToken) == _token,
        isTrue,
        reason: 'the plaintext copy stays where the importer left it',
      );
    },
  );

  _feedTest(
    'a token that the platform refused and a plain copy keeps signs the feed '
    'in',
    () async {
      trakt.serve([_film(id: 100, title: 'Stand-in Film 1', tmdb: 1, ago: 0)]);
      // Ruling 6E-R5, where 3H-3 had the feed signed out: over the app's own
      // store, a person whose keychain refuses keeps the row.
      final prefs = await testPreferences();
      await prefs.setRaw(SecureKeys.traktAccessToken, _token);
      final feed = await feedOf(
        overrides: [
          preferencesProvider.overrideWithValue(prefs),
          platformSecureStoreProvider.overrideWithValue(
            MemorySecureStore()..failReads = true,
          ),
          secureStoreProvider.overrideWith(secureStore),
        ],
      );
      await feed.sync();
      expect([for (final item in feed.items) item.target.id], [1]);
      expect(_asked(trakt.requests), ['GET /sync/playback 200']);
      expectLogHoldsNone(_logNeedles);
    },
  );

  _feedTest(
    'the first sync failing offline is failed; a failure after a list keeps '
    'the list and its fetchedAt',
    () async {
      trakt.serve([_film(id: 100, title: 'Stand-in Film 1', tmdb: 1, ago: 0)]);
      // A 503, and sky_net's two retries.
      trakt.failNext(503, times: 3);
      final feed = await feedOf();
      await feed.sync();
      expect(feed.states, [
        const SyncedNotKnown(),
        const SyncedWaiting(),
        const SyncedFailed(),
      ]);
      expect(_asked(trakt.requests), [
        for (var i = 0; i < 3; i++) 'GET /sync/playback 503',
      ]);
      _expectWarnings(['trakt: playback failed (offline)']);
      expect(tmdb.requests, isEmpty);

      // The next try stays failed until its list lands: no waiting between.
      await feed.sync();
      expect(feed.states, hasLength(4));
      expect(feed.states[2], const SyncedFailed());
      expect([for (final item in feed.items) item.target.id], [1]);
      expect(feed.fetchedAt, _start);
      final shown = feed.state;

      // Failures after it, offline, a captive portal's page and a rate
      // limit past sky_net's wait, keep the list and when it was fetched.
      _now = _start.add(const Duration(minutes: 20));
      final failures = [
        ('offline', () => trakt.failNext(503, times: 3)),
        (
          'blocked',
          () => trakt.failNext(
            200,
            headers: {'content-type': 'text/html'},
            body: '<html><body>Sign in to the network</body></html>',
          ),
        ),
        (
          'rateLimited',
          () => trakt.failNext(429, headers: {'retry-after': '30'}),
        ),
      ];
      for (final (kind, arm) in failures) {
        arm();
        await feed.sync();
        expect(feed.state, shown, reason: kind);
        expect(feed.fetchedAt, _start, reason: kind);
      }
      expect(feed.states, hasLength(4), reason: 'nothing more was given');
      _expectWarnings([
        'trakt: playback failed (offline)',
        'trakt: playback failed (offline)',
        'trakt: playback failed (blocked)',
        'trakt: playback failed (rateLimited)',
      ]);
    },
  );

  _feedTest('an empty list is shown with no items', () async {
    trakt.serve(const []);
    final feed = await feedOf();
    await feed.sync();
    expect(feed.states, [
      const SyncedNotKnown(),
      const SyncedWaiting(),
      SyncedShown(items: const [], fetchedAt: _start),
    ]);
    expect(_asked(trakt.requests), ['GET /sync/playback 200']);
    expect(tmdb.requests, isEmpty);
  });

  _feedTest(
    'Remove from Trakt reads the token at the press, deletes every playback '
    'id of its title in turn, and the title leaves the list; a 404 counts as '
    'removed; it answers true',
    () async {
      final series = [
        _episode(
          id: 100,
          show: 'Stand-in Series 1003',
          showTmdb: 1003,
          season: 2,
          ago: 0,
        ),
        _episode(
          id: 101,
          show: 'Stand-in Series 1003',
          showTmdb: 1003,
          number: 2,
          ago: 1,
        ),
        _episode(id: 102, show: 'Stand-in Series 1003', showTmdb: 1003, ago: 2),
      ];
      final film = _film(id: 103, title: 'Stand-in Film 2', tmdb: 2, ago: 3);
      trakt.serve([...series, film]);
      final feed = await feedOf(store: _accountStore());
      await feed.sync();
      final [seriesCard, filmCard] = feed.items;
      expect(seriesCard.playbackIds, [100, 101, 102]);
      expect(feed.store.reads, 3);
      _now = _start.add(const Duration(minutes: 5));
      // Episode 101's entry went from another device meanwhile.
      trakt.serve([series[0], series[2], film]);

      expect(await feed.remove(seriesCard), isTrue);
      expect(feed.store.reads, 3, reason: 'the press reads nothing again');
      expect(_asked(trakt.requests), [
        'GET /sync/playback 200',
        'DELETE /sync/playback/100 204',
        'DELETE /sync/playback/101 404',
        'DELETE /sync/playback/102 204',
      ]);
      expect(trakt.removed, [100, 102]);
      expect(feed.state, SyncedShown(items: [filmCard], fetchedAt: _start));
      _expectWarnings(['trakt: remove failed (notFound)']);

      // Signed out, a press answers false, and nothing is read or asked.
      await feed.session.signOut();
      expect(feed.state, const SyncedSignedOut());
      expect(await feed.remove(filmCard), isFalse);
      expect(feed.store.reads, 3);
      expect(feed.state, const SyncedSignedOut());
      expect(trakt.requests, hasLength(4));
    },
  );

  _feedTest(
    'a failed remove keeps the title and answers false; a refused one signs '
    'the feed out',
    () async {
      trakt.serve([
        _episode(
          id: 100,
          show: 'Stand-in Series 1003',
          showTmdb: 1003,
          season: 2,
          progress: 60,
          ago: 0,
        ),
        _episode(
          id: 101,
          show: 'Stand-in Series 1003',
          showTmdb: 1003,
          number: 2,
          progress: 30,
          ago: 1,
        ),
        _episode(id: 102, show: 'Stand-in Series 1003', showTmdb: 1003, ago: 2),
        _film(id: 103, title: 'Stand-in Film 2', tmdb: 2, ago: 3),
      ]);
      final feed = await feedOf();
      await feed.sync();
      final shown = feed.state;
      final [seriesCard, filmCard] = feed.items;

      // The first entry's DELETE is answered, the second fails offline: the
      // third is never asked, and the title stays as it was.
      trakt
        ..failNext(200)
        ..failNext(503, times: 3);
      expect(await feed.remove(seriesCard), isFalse);
      expect(_asked(trakt.requests.skip(1)), [
        'DELETE /sync/playback/100 200',
        for (var i = 0; i < 3; i++) 'DELETE /sync/playback/101 503',
      ]);
      expect(feed.state, shown);
      // The next sync shows what remains: entry 100, which the stand-in
      // still lists, went.
      await feed.sync();
      expect(feed.items.first.playbackIds, [101, 102]);
      expect(
        (feed.items.first.season, feed.items.first.episode),
        (1, 2),
        reason: "the newest remaining entry's S E",
      );
      expect(feed.items.first.progress, 0.3);
      expect(feed.items.first.pausedAt, _ago(1));

      // A refused DELETE signs the feed out, and the token is asked with no
      // more: a sync that read the list before it, held before its first
      // TMDB call, lands nothing.
      final held = FakeIdleContext(shouldYield: true);
      final syncing = feed.sync(context: held);
      await held.whenWaiting();
      trakt.failNext(401);
      expect(await feed.remove(filmCard), isFalse);
      expect(feed.state, const SyncedSignedOut());
      expect(_asked([trakt.requests.last]), ['DELETE /sync/playback/103 401']);
      held.shouldYield = false;
      await syncing;
      expect(feed.state, const SyncedSignedOut());
      final asked = trakt.requests.length;
      await feed.sync();
      expect(trakt.requests, hasLength(asked));
      expect(feed.state, const SyncedSignedOut());
      _expectWarnings([
        'trakt: remove failed (offline)',
        'trakt: remove failed (refused)',
      ]);
    },
  );

  _feedTest(
    'a second remove of a title while the first runs joins it',
    () async {
      trakt.serve([
        _episode(id: 100, show: 'Stand-in Series 1003', showTmdb: 1003, ago: 0),
        _episode(
          id: 101,
          show: 'Stand-in Series 1003',
          showTmdb: 1003,
          number: 2,
          ago: 1,
        ),
        _film(id: 102, title: 'Stand-in Film 2', tmdb: 2, ago: 2),
      ]);
      final feed = await feedOf();
      await feed.sync();
      final [seriesCard, filmCard] = feed.items;

      final first = feed.remove(seriesCard);
      final again = feed.remove(seriesCard);
      final other = feed.remove(filmCard);
      expect(identical(again, first), isTrue, reason: "the first's future");
      expect(
        identical(other, first),
        isFalse,
        reason: 'another title is its own',
      );
      expect(await Future.wait([first, again, other]), [true, true, true]);
      final deletes = [
        for (final line in _asked(trakt.requests))
          if (line.startsWith('DELETE')) line,
      ];
      expect(deletes, hasLength(3), reason: 'each entry deleted once');
      expect(deletes.toSet(), {
        'DELETE /sync/playback/100 204',
        'DELETE /sync/playback/101 204',
        'DELETE /sync/playback/102 204',
      });
      expect(feed.state, SyncedShown(items: const [], fetchedAt: _start));

      // A press once the first has ended is a remove of its own.
      final later = feed.remove(seriesCard);
      expect(identical(later, first), isFalse);
      expect(await later, isTrue, reason: 'gone already: two 404s');
      expect(_asked(trakt.requests.skip(4)), [
        'DELETE /sync/playback/100 404',
        'DELETE /sync/playback/101 404',
      ]);
    },
  );

  _feedTest(
    "a sync that read the list before a remove's DELETEs lands without the "
    'removed title',
    () async {
      final entries = [
        _film(id: 100, title: 'Stand-in Film 1', tmdb: 1, ago: 0),
        _episode(id: 101, show: 'Stand-in Series 1003', showTmdb: 1003, ago: 1),
        _film(id: 102, title: 'Stand-in Film 2', tmdb: 2, ago: 2),
      ];
      trakt.serve(entries);
      final feed = await feedOf();
      await feed.sync();
      final [filmOne, seriesCard, filmTwo] = feed.items;

      // The next sync reads the list, then waits in yieldNow before its
      // first TMDB call while the app isn't idle.
      _now = _start.add(const Duration(minutes: 20));
      final held = FakeIdleContext(shouldYield: true);
      final syncing = feed.sync(context: held);
      await held.whenWaiting();
      expect(_asked(trakt.requests), [
        'GET /sync/playback 200',
        'GET /sync/playback 200',
      ]);

      // Meanwhile the person removes the series.
      expect(await feed.remove(seriesCard), isTrue);
      expect(trakt.removed, [101]);
      expect(feed.items, [filmOne, filmTwo]);

      // The sync goes on, and lands without it.
      held.shouldYield = false;
      await syncing;
      expect(
        feed.state,
        SyncedShown(items: [filmOne, filmTwo], fetchedAt: _now),
      );

      // And a later list that still holds its entry, as one read before the
      // DELETE reached Trakt might, never brings it back, nor lets it take a
      // card's place: the 21 other titles make 20 cards.
      trakt.serve([
        ...entries,
        for (var n = 3; n <= 21; n++)
          _film(id: 100 + n, title: 'Stand-in Film $n', tmdb: n, ago: n),
      ]);
      await feed.sync();
      expect(
        [for (final item in feed.items) item.target.id],
        [for (var n = 1; n <= 20; n++) n],
      );
    },
  );

  // Ruling 3H-43 (the final review's m1): a sync lands while the confirm is
  // up, with a newer paused entry of the card's title, as an episode paused
  // on another device a moment before. Remove deletes the shown item's ids
  // for that title as well as the card's own: else the entry left on Trakt
  // brings the title back at the next sync, after the row said it went.
  _feedTest(
    "Remove deletes the shown item's playback ids for the card's title, "
    "newest first, then the card's own not among them: a sync landed since "
    "the card's menu opened, with a newer entry, and the title doesn't come "
    'back at the next sync',
    () async {
      final film = _film(id: 102, title: 'Stand-in Film 2', tmdb: 2, ago: 3);
      final second = _episode(
        id: 100,
        show: 'Stand-in Series 1003',
        showTmdb: 1003,
        number: 2,
        ago: 1,
      );
      final first = _episode(
        id: 101,
        show: 'Stand-in Series 1003',
        showTmdb: 1003,
        ago: 2,
      );
      trakt.serve([second, first, film]);
      final feed = await feedOf();
      await feed.sync();
      final [seriesCard, filmCard] = feed.items;
      expect(seriesCard.playbackIds, [100, 101]);

      // The card's menu opens. Meanwhile episode 1's entry goes from another
      // device, episode 3 is paused on it, and a sync lands both.
      _now = _start.add(const Duration(minutes: 20));
      trakt.serve([
        _episode(
          id: 105,
          show: 'Stand-in Series 1003',
          showTmdb: 1003,
          number: 3,
          ago: 0,
        ),
        second,
        film,
      ]);
      await feed.sync();
      expect(feed.items.first.playbackIds, [105, 100]);

      // The confirm's Remove, on the card as the menu opened on it.
      expect(await feed.remove(seriesCard), isTrue);
      expect(trakt.removed, [105, 100]);
      expect(_asked(trakt.requests.skip(2)), [
        'DELETE /sync/playback/105 204',
        'DELETE /sync/playback/100 204',
        'DELETE /sync/playback/101 404',
      ]);
      expect(feed.items, [filmCard]);
      _expectWarnings(['trakt: remove failed (notFound)']);

      // The next sync doesn't bring the title back.
      await feed.sync();
      expect(feed.items, [filmCard]);
      expect(_asked(trakt.requests.skip(5)), ['GET /sync/playback 200']);
    },
  );

  _feedTest('nothing writes or deletes a secure entry', () async {
    // A run of its own over every path that reads the token: a sync that
    // lands, a remove, a refused remove, a refused token read again, and a
    // store whose reads fail.
    trakt.serve([
      _film(id: 100, title: 'Stand-in Film 1', tmdb: 1, ago: 0),
      _film(id: 101, title: 'Stand-in Film 2', tmdb: 2, ago: 1),
    ]);
    final feed = await feedOf();
    await feed.sync();
    final [one, two] = feed.items;
    expect(await feed.remove(one), isTrue);
    expect(trakt.removed, [100]);
    trakt.failNext(401);
    expect(await feed.remove(two), isFalse);
    // The refused press sent its DELETE, which took the armed 401: the sync
    // after it doesn't (Task 3H-3a's review, M1; Ruling 3H-26).
    expect(_asked([trakt.requests.last]), ['DELETE /sync/playback/101 401']);
    await feed.sync();
    final locked = _storeOf()..failReads = true;
    final failing = await feedOf(store: locked);
    await failing.sync();
    expect(await failing.remove(two), isFalse);
    expect(feed.store.reads, 3);
    expect(locked.reads, 2);

    // Every store this file's cases made, this one's among them.
    expect(_stores.length, greaterThanOrEqualTo(2));
    for (final (place, store) in _stores.indexed) {
      expect(store.writes, 0, reason: 'store $place was written to');
      expect(store.deletes, 0, reason: 'store $place was deleted from');
    }
  });

  _feedTest("no host but the stand-ins' is asked", () async {
    trakt.serve([
      _film(id: 100, title: 'Stand-in Film 1', tmdb: 1, ago: 0),
      _film(id: 101, title: 'Stand-in Film 4', imdb: 'tt900000004', ago: 1),
      _episode(id: 102, show: 'Stand-in Series 1002', showTmdb: 1002, ago: 2),
    ]);
    final feed = await feedOf();
    await feed.sync();
    expect(await feed.remove(feed.items.first), isTrue);
    final hook =
        feed.container.read(clearanceHookProvider) as RecordingClearanceHook;
    // Every request that reached the network was one the stand-ins
    // answered, and went off the clearance; no socket opened to another
    // host.
    expect(_asked(trakt.requests), [
      'GET /sync/playback 200',
      'DELETE /sync/playback/100 204',
    ]);
    expect(_asked(tmdb.requests), [
      'GET /3/find/tt900000004 200',
      'GET /3/movie/1 200',
      'GET /3/movie/4 200',
      'GET /3/tv/1002 200',
    ]);
    expect(
      hook.extras,
      hasLength(trakt.requests.length + tmdb.requests.length),
    );
    for (final extra in hook.extras) {
      expect(extra, containsPair(skipClearanceExtra.keys.single, false));
    }
    expect(guard.refused, isEmpty);
  });
}
