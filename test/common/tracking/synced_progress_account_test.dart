// Plan 6E, task 6E-5b: Home's row and Trakt's sign-in. The feed asks Trakt's
// session for each request and hears what becomes of the sign-in: the row goes
// at once when it is over, comes with the first sync after the next one, never
// shows one person what another had, and outlives a token that ended while
// nobody watched a film.
//
// - The feed is the app's own, over syncedContainer: Trakt's and TMDB's
//   stand-ins, the stores in memory, and an idle scheduler whose sync the case
//   runs by hand. Where a token is renewed, the sessions are the app's too, on a
//   Trakt that renews in memory.
// - The rest of a sync is in synced_progress_feed_test.dart, the feed's life in
//   synced_progress_life_test.dart, the session itself in
//   tracker_sessions_test.dart.
//
// Every token and id is made up, and none is printed.
@Timeout(Duration(seconds: 120))
library;

import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_riverpod/flutter_riverpod.dart'
    show ProviderContainer, ProviderSubscription;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show TmdbConfig;
import 'package:sky_data/sky_data.dart'
    show SecureKeys, TrackerRefused, TrackerTokens;
import 'package:sky_test/sky_test.dart'
    show TmdbStandIn, TraktStandIn, TraktStandInEntry;
import 'package:skystream/common/data/data_providers.dart'
    show secureStoreProvider, trackerSyncStoreProvider;
import 'package:skystream/common/tracking/kept_tracker_session.dart'
    show TrackerLink;
import 'package:skystream/common/tracking/synced_progress_feed.dart';
import 'package:skystream/common/tracking/tracker.dart';
import 'package:skystream/common/tracking/tracker_sessions.dart';
import 'package:skystream/core/logger/app_logger.dart' show talker;

import '../../support/loopback_only.dart';
import '../../support/memory_secure_store.dart';
import '../../support/recording_idle_scheduler.dart';
import 'support/session_rig.dart' show msOf, secretNames;
import 'support/synced_fakes.dart';

/// The token Trakt's stand-in takes.
const _good = 'fake-account-test-token';
const _tmdbKey = 'fake-account-test-key';

final _start = DateTime.utc(2026, 12, 22, 12);
late DateTime _now;

void _accountTest(String description, Future<void> Function() body) =>
    test(description, () {
      _now = _start;
      return withClock(Clock(() => _now), body);
    });

/// Film [n], paused [n] hours ago under the playback id 100 + [n].
TraktStandInEntry _film(int n) => TraktStandInEntry.movie(
  id: 100 + n,
  title: 'Stand-in Film $n',
  tmdb: n,
  progress: 50,
  pausedAt: _start.subtract(Duration(hours: n)),
);

/// Episode [n] of one series, under the playback id 200 + [n].
TraktStandInEntry _episode(int n) => TraktStandInEntry.episode(
  id: 200 + n,
  show: 'Stand-in Series 1003',
  showTmdb: 1003,
  season: 1,
  number: n,
  progress: 50,
  pausedAt: _start.subtract(Duration(hours: n)),
);

/// The feed while Home shows it.
final class _Home {
  _Home(this.container, this.scheduler, this.store) {
    _listening = container.listen<SyncedProgressState>(
      syncedProgressFeedProvider,
      (_, next) => states.add(next),
      fireImmediately: true,
    );
  }

  final ProviderContainer container;
  final RecordingIdleScheduler scheduler;
  final MemorySecureStore store;
  final states = <SyncedProgressState>[];
  late final ProviderSubscription<SyncedProgressState> _listening;

  SyncedProgressState get state => _listening.read();

  /// The titles of the cards that show.
  List<String> get titles => [
    for (final item in (state as SyncedShown).items) item.title,
  ];

  SyncedProgressFeed get feed =>
      container.read(syncedProgressFeedProvider.notifier);

  /// Trakt's sign-in, as the trackers' page will use it.
  TrackerSession get session =>
      container.read(trackerSessionProvider(Tracker.trakt));

  /// The next sync's time: null at the next idle moment.
  DateTime? get due => scheduler.pending(kSyncedTaskId)!.notBefore;

  Future<void> sync({FakeIdleContext? context}) =>
      scheduler.run(kSyncedTaskId, context: context);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late TraktStandIn trakt;
  late TmdbStandIn tmdb;

  setUp(() async {
    final printing = debugPrint;
    debugPrint = (String? message, {int? wrapWidth}) {};
    addTearDown(() => debugPrint = printing);
    talker.cleanHistory();
    addTearDown(talker.cleanHistory);
    holdSocketsToLoopback();
    void forgetKeys() {
      TmdbConfig.setUserApiKey(null);
      TmdbConfig.setNuvioApiKey(null);
    }

    forgetKeys();
    addTearDown(forgetKeys);
    TmdbConfig.setUserApiKey(_tmdbKey);
    trakt = await TraktStandIn.start(token: _good);
    addTearDown(trakt.close);
    tmdb = await TmdbStandIn.start(key: _tmdbKey);
    addTearDown(tmdb.close);
  });

  /// Home with its row, over [store], or one that holds the good token. With
  /// [renewals] the token can be renewed, for the good one, and each renewal
  /// token that was used is put there.
  Future<_Home> homeOf({
    MemorySecureStore? store,
    List<String>? renewals,
  }) async {
    final held =
        store ?? MemorySecureStore({SecureKeys.traktAccessToken: _good});
    final scheduler = RecordingIdleScheduler();
    final container = syncedContainer(
      trakt: trakt,
      tmdb: tmdb,
      store: held,
      scheduler: scheduler,
      overrides: [
        if (renewals != null)
          trackerSessionsProvider.overrideWith((ref) {
            final sessions = TrackerSessions(
              marks: ref.watch(trackerSyncStoreProvider),
              secrets: ref.watch(secureStoreProvider),
              links: {
                for (final MapEntry(key: tracker, value: names)
                    in secretNames.entries)
                  tracker: TrackerLink(
                    accessName: names.access,
                    refreshName: names.refresh,
                    expiryName: names.expiry,
                    renew: (refresh) async {
                      renewals.add(refresh);
                      return const TrackerTokens(access: _good);
                    },
                  ),
              },
              appVersion: () async => '3.0.0 +50',
              dropReports: (_) async {},
              askOwner: (_) async {},
            );
            ref.onDispose(sessions.close);
            return sessions;
          }),
      ],
    );
    final home = _Home(container, scheduler, held);
    await pumpEventQueue();
    return home;
  }

  /// Each request Trakt answered, as `<method> <path> <status>`.
  List<String> asked() => [
    for (final request in trakt.requests)
      '${request.method} ${request.path} ${request.status}',
  ];

  _accountTest('a sign-out takes the row away at once, and what a sync still '
      'brings lands nowhere', () async {
    trakt.serve([_film(1), _film(2)]);
    final home = await homeOf();
    await home.sync();
    expect(home.titles, ['Stand-in Film 1', 'Stand-in Film 2']);

    // A sync that has Trakt's list waits before it asks TMDB.
    _now = _start.add(const Duration(minutes: 20));
    final context = FakeIdleContext(shouldYield: true);
    final syncing = home.sync(context: context);
    await context.whenWaiting();

    final signingOut = home.session.signOut();
    expect(home.state, const SyncedSignedOut(), reason: 'before any store');
    await signingOut;
    context.shouldYield = false;
    await syncing;
    expect(home.states, [
      const SyncedNotKnown(),
      const SyncedWaiting(),
      isA<SyncedShown>(),
      const SyncedSignedOut(),
    ]);
    expect(home.due, _now.add(kSyncedFloor));

    // Nobody is asked as long as nobody is signed in.
    final requests = trakt.requests.length;
    await home.sync();
    expect(trakt.requests, hasLength(requests));
    expect(home.state, const SyncedSignedOut());
  });

  _accountTest('the row comes with the first sync after a sign-in, and shows '
      "nothing of the last person's", () async {
    trakt.serve([_film(1)]);
    final home = await homeOf();
    await home.sync();
    expect(home.titles, ['Stand-in Film 1']);

    // The first person's sync is on its way while another signs in.
    _now = _start.add(const Duration(minutes: 20));
    final context = FakeIdleContext(shouldYield: true);
    final first = home.sync(context: context);
    await context.whenWaiting();
    await home.session.signOut();
    trakt.serve([_film(2)]);
    await home.session.connected(const TrackerTokens(access: _good));
    await pumpEventQueue();
    expect(home.state, const SyncedSignedOut());
    expect(home.due, isNull, reason: 'at the next idle moment');

    await home.sync();
    expect(home.titles, ['Stand-in Film 2']);
    context.shouldYield = false;
    await first;
    expect(home.titles, ['Stand-in Film 2']);

    // A sign-in without a sign-out before it, over a list that shows.
    trakt.serve([_film(3)]);
    await home.session.connected(const TrackerTokens(access: _good));
    await pumpEventQueue();
    expect(home.state, const SyncedSignedOut());
    expect(home.due, isNull);
    await home.sync();
    expect(home.titles, ['Stand-in Film 3']);
  });

  _accountTest('the row outlives a week without a film: its own sync renews a '
      'token that has ended', () async {
    trakt.serve([_film(1)]);
    final renewals = <String>[];
    final names = secretNames[Tracker.trakt]!;
    final home = await homeOf(
      store: MemorySecureStore({
        names.access: 'first',
        names.refresh!: 'first renewal',
        names.expiry!: msOf(_start.subtract(const Duration(days: 6))),
      }),
      renewals: renewals,
    );
    await home.sync();
    expect(home.titles, ['Stand-in Film 1']);
    expect(renewals, hasLength(1));
    expect(asked(), ['GET /sync/playback 200'], reason: 'never the old one');

    // And another device's sign-out there: refused once, renewed, shown.
    trakt.failNext(401);
    await home.sync();
    expect(renewals, hasLength(2));
    expect(asked().skip(1), [
      'GET /sync/playback 401',
      'GET /sync/playback 200',
    ]);
    expect(home.states, everyElement(isNot(const SyncedSignedOut())));
  });

  _accountTest('a sign-in that ends elsewhere takes the row away at once, also '
      'while Home is hidden', () async {
    trakt.serve([_film(1)]);
    final home = await homeOf();
    await home.sync();
    home._listening.close();
    final heard = <SyncedProgressState>[];
    home.container.listen(
      syncedProgressFeedProvider,
      (_, next) => heard.add(next),
      weak: true,
    );
    // A film's report was refused, say, and nothing renews this sign-in.
    await expectLater(
      home.session.call((_) async => throw const TrackerRefused()),
      throwsA(anything),
    );
    expect(heard, [const SyncedSignedOut()]);
    expect(asked(), ['GET /sync/playback 200']);
  });

  _accountTest('a store that will not say who is signed in is a failed sync, '
      'and the row comes once it does', () async {
    trakt.serve([_film(1)]);
    final home = await homeOf();
    home.store.failReads = true;
    await home.sync();
    expect(home.state, const SyncedFailed());
    expect(home.due, _start.add(kSyncedFloor));

    // A press on the trackers' row found the store open again.
    home.store.failReads = false;
    await home.session.look(pressed: true);
    await pumpEventQueue();
    expect(home.due, isNull, reason: 'at the next idle moment');
    await home.sync();
    expect(home.titles, ['Stand-in Film 1']);
    expect(home.states, everyElement(isNot(const SyncedSignedOut())));
  });

  _accountTest('a removal that Trakt refuses halfway goes on with the renewed '
      'token, and asks for no entry twice', () async {
    trakt.serve([_episode(1), _episode(2), _episode(3), _film(4)]);
    final renewals = <String>[];
    final names = secretNames[Tracker.trakt]!;
    final home = await homeOf(
      store: MemorySecureStore({
        names.access: _good,
        names.refresh!: 'first renewal',
      }),
      renewals: renewals,
    );
    await home.sync();
    final series = (home.state as SyncedShown).items.first;
    expect(series.playbackIds, [201, 202, 203]);

    trakt
      ..failNext(200)
      ..failNext(401);
    expect(await home.feed.remove(series), isTrue);
    expect(renewals, hasLength(1));
    expect(asked().skip(1), [
      'DELETE /sync/playback/201 200',
      'DELETE /sync/playback/202 401',
      'DELETE /sync/playback/202 204',
      'DELETE /sync/playback/203 204',
    ]);
    expect(home.titles, ['Stand-in Film 4']);
  });

  _accountTest('a removal that a sign-out overtakes answers no, and leaves the '
      "next person's row alone", () async {
    trakt.serve([_film(1), _film(2)]);
    final home = await homeOf();
    await home.sync();
    final card = (home.state as SyncedShown).items.first;
    final removing = home.feed.remove(card);
    final signingOut = home.session.signOut();
    final signingIn = home.session.connected(
      const TrackerTokens(access: _good),
    );
    expect(await removing, isFalse);
    await signingOut;
    await signingIn;
    await home.sync();
    expect(home.state, isA<SyncedShown>());
  });

  _accountTest('signedOut takes the row away without a skeleton, and syncSoon '
      'brings it back before the floor', () async {
    trakt.serve([_film(1)]);
    final home = await homeOf();
    await home.sync();
    home.feed.signedOut();
    expect(home.state, const SyncedSignedOut());
    expect(home.due, _start.add(kSyncedFloor));
    home.feed.syncSoon();
    await pumpEventQueue();
    expect(home.due, isNull);
    await home.sync();
    expect(home.titles, ['Stand-in Film 1']);
  });
}
