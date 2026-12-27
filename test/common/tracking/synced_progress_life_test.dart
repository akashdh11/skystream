// Plan 3H (Task 3H-3b; Ruling 3H-6, with Rulings 3H-3, 3H-5 and 3H-7; I4,
// M7): the synced feed's life on the idle scheduler, by 3D's pattern. Home
// shows while the feed has an active listener. Leaving Home cancels the
// pending sync and cuts the running one, which is no attempt; coming back
// decides a microtask on: a sync at the next idle moment when 15 minutes have
// passed since the last attempt ended, or none has, else one at that end plus
// 15 minutes. While Home shows, each attempt's end schedules the next at the
// floor: a list landed, a failure, a sign-out, or a run the scheduler gave up
// at its limit. A critical warning drops an unwatched feed now and a watched
// one once Home is left; syncSoon waives the floor.
//
// - Each case is a testWidgets, its clock at 2026-12-02 12:00 UTC until the
//   case moves it, through withClock round its body. debugPrint is silenced
//   and talker's history emptied inside the body.
// - The feed is the app's own, over syncedContainer: Trakt's stand-in, or a
//   server of the case's own that holds a request while the case leaves Home
//   or drops the feed (_HeldTrakt); TMDB's stand-in with the person's key its
//   made-up one; a store in memory, or one that holds a token read while the
//   case leaves Home and comes back (_HeldStore); an idle scheduler whose sync
//   the case runs by hand; and the app's memory-pressure bus, told through its
//   emit.
// - Home shows while a Consumer under UncontrolledProviderScope watches an
//   auto-dispose provider that listens to the feed, as HomeController will
//   (3D-7's harness). Another tab replacing it leaves Home, and so does a
//   page covering it, its TickerMode off. _Home hears every state through a
//   weak listener, which neither keeps the feed listened to nor builds it.
// - Each sync's run and each remove go inside tester.runAsync (M7), which
//   forks the case's zone and so keeps its clock: the stand-ins' sockets never
//   complete in the fake-async zone. A run or a remove left in flight goes on
//   only inside a later runAsync.
// - flutter_test answers every HttpClient with a 400, so each case lifts
//   that, and lets a socket open to the loopback alone.
//
// Every token, client id and key is a plainly named fake, compared as a truth
// value and never printed: what talker logged is checked for them at each
// case's end, quoting none. Every title and id is made up.
@Timeout(Duration(seconds: 120))
library;

import 'dart:async';
import 'dart:convert' show jsonEncode;
import 'dart:io' show ContentType, HttpRequest, HttpStatus;

import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter/widgets.dart'
    show AppLifecycleState, SizedBox, TickerMode, Widget;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart'
    show IdlePriority, IdleTask, MemoryPressureLevel, TmdbConfig;
import 'package:sky_data/sky_data.dart'
    show SecureKeys, SecureStore, TrackerTokens, TraktEndpoints;
import 'package:sky_test/sky_test.dart'
    show
        StandInRequest,
        TestHttpServer,
        TmdbStandIn,
        TraktStandIn,
        TraktStandInEntry;
import 'package:skystream/common/data/data_providers.dart'
    show dataReadyProvider, secureStoreProvider;
import 'package:skystream/common/lifecycle/memory_pressure.dart'
    show memoryPressureBusProvider;
import 'package:skystream/common/tracking/synced_item.dart' show SyncedItem;
import 'package:skystream/common/tracking/synced_progress_feed.dart';
import 'package:skystream/common/tracking/tracker.dart'
    show Tracker, TrackerSession;
import 'package:skystream/common/tracking/tracker_sessions.dart'
    show trackerSessionProvider;
import 'package:skystream/common/tracking/trakt_providers.dart'
    show traktEndpointsProvider;
import 'package:skystream/core/logger/app_logger.dart' show talker;

import '../../app/support/lifecycle_walk.dart';
import '../../support/loopback_only.dart';
import '../../support/memory_secure_store.dart';
import '../../support/recording_idle_scheduler.dart';
import '../../support/test_logging.dart';
import 'support/synced_fakes.dart';

/// The token and the client id the stand-ins take, and a token Trakt's
/// stand-in refuses: made up, never a real token or id.
const _token = 'fake-3h3b-trakt-token-0401';
const _clientId = 'fake-3h3b-trakt-client-0401';
const _refused = 'fake-3h3b-refused-token-0402';

/// The person's TMDB key, the one TMDB's stand-in takes: made up too.
const _tmdbKey = 'fake-3h3b-tmdb-key-0403';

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

/// The clock at each case's start: 2026-12-02 12:00 UTC.
final _start = DateTime.utc(2026, 12, 2, 12);

/// The clock's time, which a case moves with [_clockAt].
late DateTime _now;

/// [minutes] and [seconds] past the start.
DateTime _past(int minutes, [int seconds = 0]) =>
    _start.add(Duration(minutes: minutes, seconds: seconds));

/// Moves the clock to [minutes] and [seconds] past the start.
void _clockAt(int minutes, [int seconds = 0]) => _now = _past(minutes, seconds);

/// How long a case waits for what goes on inside runAsync: far longer than
/// a request to the loopback takes.
const _wait = Duration(seconds: 5);

/// The life's case [description]: [body] in a testWidgets under a moving
/// clock, at [_start] until the case moves it. debugPrint is silenced and
/// talker's history emptied inside the body, where flutter_test wants them
/// put back; at its end nothing talker logged holds a needle, checked
/// quoting none, and Home's tree goes.
void _lifeTest(
  String description,
  Future<void> Function(WidgetTester tester) body,
) => testWidgets(description, (tester) {
  _now = _start;
  return withClock(Clock(() => _now), () async {
    final printing = debugPrint;
    debugPrint = (String? message, {int? wrapWidth}) {};
    talker.cleanHistory();
    try {
      await body(tester);
      expectLogHoldsNone(_logNeedles);
    } finally {
      await tester.pumpWidget(const SizedBox());
      debugPrint = printing;
      talker.cleanHistory();
    }
  });
});

/// Film [n]: TMDB's film [n], under playback id 99 + [n], paused [n] - 1
/// hours before the start, so film 1, at 100, is the newest.
TraktStandInEntry _film(int n) => TraktStandInEntry.movie(
  id: 99 + n,
  title: 'Stand-in Film $n',
  tmdb: n,
  progress: 50,
  pausedAt: _start.subtract(Duration(hours: n - 1)),
);

/// Films 1 to [count], newest first.
List<TraktStandInEntry> _films(int count) => [
  for (var n = 1; n <= count; n++) _film(n),
];

/// The cards of films 1 to [count], by their titles, newest first.
List<String> _filmTitles(int count) => [
  for (var n = 1; n <= count; n++) 'Stand-in Film $n',
];

/// Each request a stand-in answered, as `<method> <path> <status>`: no
/// header, so no token, client id or key.
List<String> _asked(Iterable<StandInRequest> requests) => [
  for (final request in requests)
    '${request.method} ${request.path} ${request.status}',
];

/// When the pending sync may start: `'now'` at the next idle moment, else
/// its notBefore; `'none'` when no sync is pending.
Object _due(IdleTask? task) => switch (task) {
  null => 'none',
  IdleTask(:final notBefore?) => notBefore,
  IdleTask() => 'now',
};

/// Home's controller as HomeController will be (3D-7's harness): an
/// auto-dispose provider that listens to the feed.
final _controller = Provider.autoDispose<void>((ref) {
  ref.listen(syncedProgressFeedProvider, (_, _) {}, fireImmediately: true);
});

/// Home's screen as 3E draws it, in [container]'s scope: a Consumer that
/// watches [_controller], under a TickerMode that is off while a page has
/// [covered] it, as Flutter builds a route an opaque one covers. [onBuild]
/// runs in its build, once the controller is watched.
Widget _homeScreen(
  ProviderContainer container, {
  bool covered = false,
  void Function()? onBuild,
}) => UncontrolledProviderScope(
  container: container,
  child: TickerMode(
    enabled: !covered,
    child: Consumer(
      builder: (_, ref, _) {
        ref.watch(_controller);
        onBuild?.call();
        return const SizedBox();
      },
    ),
  ),
);

/// Another tab, in [container]'s scope: Home's branch unmounted, as the
/// shell's tab switch unmounts it.
Widget _otherTab(ProviderContainer container) =>
    UncontrolledProviderScope(container: container, child: const SizedBox());

/// Lets what is in flight in the fake-async zone land: the microtasks, and
/// the frames Riverpod's scope runs its work at, a few turns.
Future<void> _settle(WidgetTester tester) async {
  for (var turn = 0; turn < 6; turn++) {
    await tester.pump(Duration.zero);
  }
}

/// Starts [begin] inside runAsync, and leaves it in flight once the future
/// [until] gives completes, or [begin]'s does, [_wait] at most. [until] is
/// called inside runAsync, just before [begin]: a future made in the
/// fake-async zone would complete there alone, which runAsync never lets run.
Future<_Running<T>> _begin<T>(
  WidgetTester tester,
  Future<T> Function() begin, {
  required Future<void> Function() until,
}) async {
  late final Future<T> done;
  await tester.runAsync(() async {
    final reached = until();
    done = begin();
    await Future.any<void>([reached, done.then((_) {})]).timeout(_wait);
  });
  await _settle(tester);
  return _Running(tester, done);
}

/// A sync or a remove a case started and left in flight: it goes on only
/// inside a runAsync, which [end] is.
final class _Running<T> {
  _Running(this._tester, this._done);

  final WidgetTester _tester;
  final Future<T> _done;

  /// Lets it go on to its end, [_wait] at most, then lets what that decided
  /// land: what it gave, or null when it didn't end in time, which runAsync
  /// reports as the case's failure.
  Future<T?> end() async {
    final result = await _tester.runAsync(() => _done.timeout(_wait));
    await _settle(_tester);
    return result;
  }
}

/// The synced feed of a case as Home drives it: the app's, in [container],
/// with the idle scheduler and the store it runs on. Every state it gives is
/// heard from before its first build through a weak listener, which neither
/// keeps it listened to nor builds it; Home shows while [show]'s screen is
/// up, until [leave] or [cover].
final class _Home {
  _Home(this.tester, this.container, this.scheduler, this.store) {
    container.listen<SyncedProgressState>(
      syncedProgressFeedProvider,
      (_, next) => states.add(next),
      weak: true,
    );
  }

  final WidgetTester tester;
  final ProviderContainer container;
  final RecordingIdleScheduler scheduler;
  final MemorySecureStore store;

  /// Each state the feed gave, in order.
  final states = <SyncedProgressState>[];

  SyncedProgressFeed? _feed;

  /// The feed's notifier, read the first time it is asked for, through a
  /// read's momentary listen: [show] takes it while Home shows, unless a case
  /// means to build the feed by that read. One for the container's life.
  SyncedProgressFeed get feed => _feed ??= container.read<SyncedProgressFeed>(
    syncedProgressFeedProvider.notifier,
  );

  /// The feed's state now.
  SyncedProgressState get state => states.last;

  /// The cards it shows, by their titles.
  List<String> get titles => [
    for (final item in (state as SyncedShown).items) item.title,
  ];

  /// When its list was fetched.
  DateTime get fetchedAt => (state as SyncedShown).fetchedAt;

  /// The sync pending on the idle scheduler.
  IdleTask? get pending => scheduler.pending(kSyncedTaskId);

  /// When the pending sync may start ([_due]).
  Object get due => _due(pending);

  /// Home's screen up, its controller listening to the feed, and what that
  /// decided landed. [onBuild] runs in the screen's build.
  Future<void> show({void Function()? onBuild}) async {
    await tester.pumpWidget(_homeScreen(container, onBuild: onBuild));
    await _settle(tester);
    feed;
  }

  /// A page covers Home: its TickerMode off.
  Future<void> cover() async {
    await tester.pumpWidget(_homeScreen(container, covered: true));
    await _settle(tester);
  }

  /// Another tab replaces Home.
  Future<void> leave() async {
    await tester.pumpWidget(_otherTab(container));
    await _settle(tester);
  }

  /// Trakt's sign-in, as the trackers' page will use it.
  TrackerSession get _session =>
      container.read(trackerSessionProvider(Tracker.trakt));

  /// Somebody signs in at Trakt, with the token its stand-in takes, and what
  /// that decided lands.
  Future<void> signIn() async {
    await tester.runAsync(
      () => _session.connected(const TrackerTokens(access: _token)),
    );
    await _settle(tester);
  }

  /// And signs out.
  Future<void> signOut() async {
    await tester.runAsync(_session.signOut);
    await _settle(tester);
  }

  /// Runs the pending sync by hand to its end, inside runAsync, as the
  /// scheduler would at an idle moment, handing it [context]; then lets what
  /// it decided land.
  Future<void> sync({FakeIdleContext? context}) async {
    await tester.runAsync(
      () => scheduler.run(kSyncedTaskId, context: context).timeout(_wait),
    );
    await _settle(tester);
  }

  /// Starts the pending sync by hand inside runAsync, handing it [context],
  /// and leaves it in flight once [until]'s future completes.
  Future<_Running<void>> startSync({
    FakeIdleContext? context,
    required Future<void> Function() until,
  }) => _begin(
    tester,
    () => scheduler.run(kSyncedTaskId, context: context),
    until: until,
  );

  /// Remove from Trakt, confirmed on [item], started inside runAsync and left
  /// in flight once [until]'s future completes.
  Future<_Running<bool>> startRemove(
    SyncedItem item, {
    required Future<void> Function() until,
  }) => _begin(tester, () => feed.remove(item), until: until);
}

/// Tells the app's memory-pressure bus a warning at [level], as the platform
/// does.
void _warn(_Home home, MemoryPressureLevel level) =>
    home.container.read(memoryPressureBusProvider).emit(level);

/// The platform's steps from the foreground to the background, and back.
const _toBackground = [
  AppLifecycleState.inactive,
  AppLifecycleState.hidden,
  AppLifecycleState.paused,
];
const _toForeground = [
  AppLifecycleState.hidden,
  AppLifecycleState.inactive,
  AppLifecycleState.resumed,
];

/// Puts the app back in front by the platform's steps from where it stands,
/// since the binding keeps its state from one case to the next.
void _backToFront(WidgetTester tester) =>
    walk(tester, switch (tester.binding.lifecycleState) {
      AppLifecycleState.paused => _toForeground,
      AppLifecycleState.hidden => const [
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ],
      AppLifecycleState.inactive ||
      AppLifecycleState.detached => const [AppLifecycleState.resumed],
      AppLifecycleState.resumed || null => const [],
    });

/// Trakt's list and its DELETEs on a loopback server of the case's own, for
/// the cases that leave Home, or drop the feed, while a request waits: each
/// request for a path held ([hold]) waits until [release].
///
/// It serves [serve]'s entries in the order given, newest paused first, as
/// Trakt's stand-in does, and deletes as it does, 204 or 404; it checks no
/// header, and records each request by its method and path alone, never a
/// header, so no record holds the token or the client id. A request whose
/// client went away while it waited is answered to nobody, quietly.
final class _HeldTrakt {
  _HeldTrakt._(this._server) {
    _server.route('/sync/playback', (request) => _answer(request, _list));
  }

  /// The zone it was started in, a real one: its completers are made there,
  /// so they complete on the real event loop, which runAsync lets run,
  /// whichever zone completes them.
  final Zone _zone = Zone.current;

  /// Starts it on the IPv4 loopback address, serving nothing.
  static Future<_HeldTrakt> start() async =>
      _HeldTrakt._(await TestHttpServer.start());

  final TestHttpServer _server;
  final List<Map<String, Object?>> _entries = [];
  final Set<String> _holding = {};
  final Map<String, Completer<void>> _arrivals = {};
  late Completer<void> _gate = _zone.run(Completer<void>.new);

  /// Each request, as `<method> <path>`, in the order they came.
  final List<String> asked = [];

  /// Where its API is, with no trailing slash, as Trakt's endpoints take it.
  String get api => '${_server.base.replace(path: '')}';

  /// Serves [entries], newest paused first, each with its DELETE.
  void serve(List<TraktStandInEntry> entries) {
    _entries
      ..clear()
      ..addAll([for (final entry in entries) entry.toJson()]);
    for (final entry in _entries) {
      final id = entry['id']! as int;
      _server.route(
        '/sync/playback/$id',
        (request) => _answer(request, (request) => _remove(request, id)),
      );
    }
  }

  /// Holds each request for [path] from now until [release].
  void hold(String path) => _holding.add(path);

  /// Completes once the next request for a held [path] has come and waits.
  Future<void> arrived(String path) =>
      (_arrivals[path] = _zone.run(Completer<void>.new)).future;

  /// Lets every request that waits go on, and holds none from now.
  void release() {
    _holding.clear();
    final gate = _gate;
    _gate = _zone.run(Completer<void>.new);
    gate.complete();
  }

  /// Lets every request that waits go on, then stops listening.
  Future<void> close() {
    release();
    return _server.close();
  }

  Future<void> _answer(
    HttpRequest request,
    Future<void> Function(HttpRequest request) reply,
  ) async {
    final path = request.uri.path;
    asked.add('${request.method} $path');
    if (_holding.contains(path)) {
      final gate = _gate.future;
      _arrivals.remove(path)?.complete();
      await gate;
    }
    try {
      await reply(request);
    } on Object {
      // Its client went away while it waited: nobody to answer.
    }
  }

  Future<void> _list(HttpRequest request) async {
    final response = request.response
      ..statusCode = HttpStatus.ok
      ..headers.contentType = ContentType.json
      ..write(jsonEncode(_entries));
    await response.close();
  }

  Future<void> _remove(HttpRequest request, int id) async {
    final held = _entries.length;
    _entries.removeWhere((entry) => entry['id'] == id);
    request.response.statusCode = _entries.length == held
        ? HttpStatus.notFound
        : HttpStatus.noContent;
    await request.response.close();
  }
}

/// A secure store whose reads a case can hold ([hold]) while it leaves Home
/// and comes back, as a slow keyring's take their time: a read held waits
/// until [release]. What it holds, and what it counts, are [inner]'s.
final class _HeldStore implements SecureStore {
  _HeldStore(this.inner);

  /// The store each read, write and delete goes on to.
  final MemorySecureStore inner;

  /// The zone it was made in, a real one, as [_HeldTrakt]'s.
  final Zone _zone = Zone.current;

  bool _holding = false;
  Completer<void>? _arrival;
  late Completer<void> _gate = _zone.run(Completer<void>.new);

  /// Holds each read from now until [release].
  void hold() => _holding = true;

  /// Completes once the next held read has come and waits.
  Future<void> arrived() {
    final arrival = _zone.run(Completer<void>.new);
    _arrival = arrival;
    return arrival.future;
  }

  /// Lets every read that waits go on, and holds none from now.
  void release() {
    _holding = false;
    final gate = _gate;
    _gate = _zone.run(Completer<void>.new);
    gate.complete();
  }

  @override
  Future<String?> read(String key) async {
    if (_holding) {
      final gate = _gate.future;
      final arrival = _arrival;
      _arrival = null;
      arrival?.complete();
      await gate;
    }
    return inner.read(key);
  }

  @override
  Future<void> write(String key, String value) => inner.write(key, value);

  @override
  Future<void> delete(String key) => inner.delete(key);
}

void main() {
  late TraktStandIn trakt;
  late TmdbStandIn tmdb;
  late _HeldTrakt held;
  late _HeldStore heldStore;

  setUp(() async {
    holdSocketsToLoopback();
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
    held = await _HeldTrakt.start();
    addTearDown(held.close);
    // Made here, in a real zone, as the held server is; it holds no token.
    heldStore = _HeldStore(MemorySecureStore());
  });

  /// The feed of a case, its data layer ready, with Home shown unless
  /// [shown] is false: over Trakt's stand-in, or over [over]'s server when
  /// given; its store [store], or [secure]'s, whose reads the case can hold,
  /// or else one holding the stand-in's token.
  Future<_Home> homeOf(
    WidgetTester tester, {
    MemorySecureStore? store,
    _HeldStore? secure,
    _HeldTrakt? over,
    bool shown = true,
  }) async {
    final given =
        store ??
        secure?.inner ??
        MemorySecureStore({SecureKeys.traktAccessToken: _token});
    final scheduler = RecordingIdleScheduler();
    final container = syncedContainer(
      trakt: trakt,
      tmdb: tmdb,
      store: given,
      scheduler: scheduler,
      overrides: [
        if (over != null)
          traktEndpointsProvider.overrideWithValue(
            TraktEndpoints(api: over.api, auth: over.api),
          ),
        if (secure != null) secureStoreProvider.overrideWithValue(secure),
      ],
    );
    final home = _Home(tester, container, scheduler, given);
    // The data layer ready, as it is by the time Home shows: the provider is
    // the app's, kept alive.
    container.read(dataReadyProvider);
    await _settle(tester);
    if (shown) await home.show();
    return home;
  }

  _lifeTest(
    'leaving Home cancels the pending sync and cuts the running one; what '
    'landed stays; nothing is asked while Home is hidden',
    (tester) async {
      held.serve(_films(2));
      final home = await homeOf(tester, over: held);
      await home.sync();
      expect(home.titles, _filmTitles(2));
      final landed = home.state;
      final floor = home.pending!;
      expect(_due(floor), _past(15));

      // Left at 12:05: the pending sync is cancelled; what landed stays.
      _clockAt(5);
      await home.leave();
      expect(home.due, 'none');
      expect(home.scheduler.cancelled, [kSyncedTaskId]);
      expect(home.state, same(landed));

      // Hidden past the floor, nothing is scheduled or asked. The task the
      // leave cancelled, run all the same, as a scheduler that had started it
      // at that moment would, reads no token and asks nothing.
      _clockAt(30);
      await _settle(tester);
      expect(home.due, 'none');
      await tester.runAsync(() => floor.run(FakeIdleContext()).timeout(_wait));
      await _settle(tester);
      expect(home.store.reads, 3);
      expect(held.asked, ['GET /sync/playback']);
      expect(home.scheduler.scheduled, hasLength(2));
      expect(home.states, [
        const SyncedNotKnown(),
        const SyncedWaiting(),
        same(landed),
      ]);

      // Back at 12:31, past the floor: a sync at the next idle moment. It asks
      // with what the session has, and waits for Trakt's list, which is held; a
      // list shows, so no waiting state.
      _clockAt(31);
      await home.show();
      expect(home.due, 'now');
      held.hold('/sync/playback');
      final running = await home.startSync(
        until: () => held.arrived('/sync/playback'),
      );
      expect(home.store.reads, 3);
      expect(home.state, same(landed));

      // Left at 12:32: the running sync is cut, its request cancelled, so it
      // ends though Trakt never answers. Nothing is pending, and what landed
      // stays, nothing more given.
      _clockAt(32);
      await home.leave();
      await running.end();
      expect(home.due, 'none');
      expect(home.scheduler.cancelled, [kSyncedTaskId, kSyncedTaskId]);
      expect(home.states, [
        const SyncedNotKnown(),
        const SyncedWaiting(),
        same(landed),
      ]);
      expect(held.asked, ['GET /sync/playback', 'GET /sync/playback']);
    },
  );

  _lifeTest(
    'a sync cut by leaving Home is no attempt: back on Home a sync runs at '
    'the next idle moment, not at the floor, and a SyncedWaiting it set lasts '
    'until that one lands',
    (tester) async {
      held
        ..serve(_films(1))
        ..hold('/sync/playback');
      final home = await homeOf(tester, over: held);
      expect(home.due, 'now');

      // The first sync reads the token and waits for Trakt's list: a reserved
      // row waits.
      final running = await home.startSync(
        until: () => held.arrived('/sync/playback'),
      );
      expect(home.states, [const SyncedNotKnown(), const SyncedWaiting()]);

      // Left at 12:01: cut. Back at 12:05, before the cut sync has ended: a
      // sync at the next idle moment, not 15 minutes after the cut.
      _clockAt(1);
      await home.leave();
      _clockAt(5);
      await home.show();
      expect(home.due, 'now');

      // The cut sync ends now, with Home shown again: no attempt, so nothing
      // more is given, and the sync stays due at the next idle moment.
      await running.end();
      expect(home.states, [const SyncedNotKnown(), const SyncedWaiting()]);
      expect(home.due, 'now');

      // It lands: the waiting state lasted until it did, nothing between.
      held.release();
      await home.sync();
      expect(home.states, hasLength(3));
      expect(home.states.take(2), [
        const SyncedNotKnown(),
        const SyncedWaiting(),
      ]);
      expect(home.titles, ['Stand-in Film 1']);
      expect(home.fetchedAt, _past(5));
      expect(home.due, _past(20));

      // Left at 12:06 and back at 12:10: the next at 12:20, the end of the
      // last attempt plus the floor.
      _clockAt(6);
      await home.leave();
      _clockAt(10);
      await home.show();
      expect(home.due, _past(20));

      // The sync at 12:20 waits for Trakt, and leaving at 12:21 cuts it. Back
      // at 12:22, the floor's clock is still the attempt's of 12:05: a sync
      // at the next idle moment, not at 12:36.
      _clockAt(20);
      held.hold('/sync/playback');
      final again = await home.startSync(
        until: () => held.arrived('/sync/playback'),
      );
      _clockAt(21);
      await home.leave();
      await again.end();
      _clockAt(22);
      await home.show();
      expect(home.due, 'now');
      expect(home.states, hasLength(3));
      expect(home.fetchedAt, _past(5));

      // A sync cut while the session reads its store is no attempt either,
      // whatever the read gives once Home is back. A second feed has its first
      // sync's read held as Home is left at 12:23 and shown again at 12:24: the
      // read then ends, and the feed gives nothing, a sync still due at the
      // next idle moment. That sync lands: the attempt the floor counts from.
      trakt.serve(_films(1));
      heldStore.inner.entries[SecureKeys.traktAccessToken] = _token;
      final other = await homeOf(tester, secure: heldStore);
      expect(other.due, 'now');
      heldStore.hold();
      final reading = await other.startSync(until: heldStore.arrived);
      _clockAt(23);
      await other.leave();
      _clockAt(24);
      await other.show();
      expect(other.due, 'now');
      heldStore.release();
      await reading.end();
      expect(other.states, [const SyncedNotKnown()]);
      expect(other.due, 'now');
      await other.sync();
      expect(other.states, [
        const SyncedNotKnown(),
        const SyncedWaiting(),
        isA<SyncedShown>(),
      ]);
      expect(other.due, _past(39));
    },
  );

  _lifeTest(
    'a page covering Home, TickerMode off, leaves it; on again, Home is back',
    (tester) async {
      trakt.serve(_films(1));
      final home = await homeOf(tester);
      await home.sync();
      final landed = home.state;
      expect(home.due, _past(15));

      // A page covers Home at 12:05: its TickerMode off, the controller's
      // listen pauses, so the feed is left: the pending sync is cancelled,
      // and what landed stays.
      _clockAt(5);
      await home.cover();
      expect(home.due, 'none');
      expect(home.scheduler.cancelled, [kSyncedTaskId]);
      expect(home.state, same(landed));

      // Uncovered at 12:10: Home is back, the next sync at the floor.
      _clockAt(10);
      await home.show();
      expect(home.due, _past(15));

      // It runs at 12:15, and its list lands.
      _clockAt(15);
      await home.sync();
      expect(home.fetchedAt, _past(15));
      expect(home.due, _past(30));
      expect(_asked(trakt.requests), [
        'GET /sync/playback 200',
        'GET /sync/playback 200',
      ]);
    },
  );

  _lifeTest(
    'a return at 14 minutes asks nothing and schedules the next sync for 15 '
    'minutes after the last ended; at 16 it syncs at the next idle moment',
    (tester) async {
      trakt.serve(_films(1));
      final home = await homeOf(tester, shown: false);
      var atBuild = -1;
      void noteBuild() => atBuild = home.scheduler.scheduled.length;

      // Home's first showing decides a microtask on, not in the build.
      await home.show(onBuild: noteBuild);
      expect(atBuild, 0, reason: 'nothing is decided in the build');
      expect(home.due, 'now');
      await home.sync();
      expect(home.due, _past(15));

      // Left at 12:01.
      _clockAt(1);
      await home.leave();
      expect(home.due, 'none');

      // A read at 12:10, its momentary listen resuming and cancelling the
      // hidden feed within one call, decides nothing.
      _clockAt(10);
      home.container.read(syncedProgressFeedProvider);
      await _settle(tester);
      expect(home.scheduler.scheduled, hasLength(2));
      expect(home.due, 'none');

      // Back at 12:14, decided a microtask on: nothing asked, the next sync
      // at 12:15, 15 minutes after the last ended.
      _clockAt(14);
      atBuild = -1;
      await home.show(onBuild: noteBuild);
      expect(atBuild, 2, reason: 'nothing is decided in the build');
      expect(home.scheduler.scheduled, hasLength(3));
      expect(home.due, _past(15));
      expect(home.store.reads, 3);
      expect(_asked(trakt.requests), ['GET /sync/playback 200']);

      // Left at 12:14:30, and back at 12:16, decided a microtask on: a sync
      // at the next idle moment.
      _clockAt(14, 30);
      await home.leave();
      _clockAt(16);
      atBuild = -1;
      await home.show(onBuild: noteBuild);
      expect(atBuild, 3, reason: 'nothing is decided in the build');
      expect(home.due, 'now');
      await home.sync();
      expect(home.fetchedAt, _past(16));
      expect(home.due, _past(31));
      expect(_asked(trakt.requests), [
        'GET /sync/playback 200',
        'GET /sync/playback 200',
      ]);
    },
  );

  _lifeTest(
    "while Home shows, each sync's end schedules the next 15 minutes on, by "
    'package:clock',
    (tester) async {
      trakt.serve(_films(1));
      final home = await homeOf(tester);
      final first = home.pending!;
      expect(_due(first), 'now');
      expect(first.priority, IdlePriority.normal);
      expect(first.runLimit, IdleTask.defaultRunLimit);

      // A list lands at 12:00: the next at 12:15.
      await home.sync();
      expect(home.fetchedAt, _start);
      expect(home.due, _past(15));

      // Another at 12:15:30: the next 15 minutes after its end.
      _clockAt(15, 30);
      await home.sync();
      expect(home.fetchedAt, _past(15, 30));
      expect(home.due, _past(30, 30));

      // A sign-out at 12:31: no row, and the next at 12:46.
      _clockAt(31);
      await home.signOut();
      expect(home.state, const SyncedSignedOut());
      expect(home.due, _past(46));

      // One task of one id at a time, nothing else scheduled.
      expect([
        for (final task in home.scheduler.scheduled) task.id,
      ], List.filled(4, kSyncedTaskId));
    },
  );

  _lifeTest(
    'a failed sync schedules the next try at the floor while Home shows, and '
    'that try leaves the state failed until its list lands',
    (tester) async {
      trakt
        ..serve(_films(2))
        // A captive portal's page: unreadable, which sky_net doesn't retry.
        ..failNext(
          200,
          headers: {'content-type': 'text/html'},
          body: '<html><body>Sign in to the network</body></html>',
        );
      final home = await homeOf(tester);
      await home.sync();
      expect(home.states, [
        const SyncedNotKnown(),
        const SyncedWaiting(),
        const SyncedFailed(),
      ]);
      expect(home.due, _past(15));

      // The try at 12:15 has Trakt's list and waits in yieldNow before its
      // first TMDB call: still failed, with no waiting between.
      _clockAt(15);
      final context = FakeIdleContext(shouldYield: true);
      final running = await home.startSync(
        context: context,
        until: context.whenWaiting,
      );
      expect(home.states, hasLength(3));
      expect(home.state, const SyncedFailed());

      // Its list lands at 12:16: the next at 12:31.
      _clockAt(16);
      context.shouldYield = false;
      await running.end();
      expect(home.states, hasLength(4));
      expect(home.titles, _filmTitles(2));
      expect(home.fetchedAt, _past(16));
      expect(home.due, _past(31));
    },
  );

  _lifeTest(
    'a signed-out feed comes back at the floor, and a sign-in while Home is '
    'hidden waives it',
    (tester) async {
      trakt.serve(_films(1));
      final store = MemorySecureStore();
      final home = await homeOf(tester, store: store);
      await home.sync();
      expect(home.state, const SyncedSignedOut());
      expect(home.due, _past(15));

      // Left at 12:01, and back at 12:10, before the floor: the next sync at
      // 12:15. Left at 12:11, and back at 12:16: a sync at the next idle
      // moment, which finds nobody signed in. None of it reads the store.
      _clockAt(1);
      await home.leave();
      _clockAt(10);
      await home.show();
      expect(home.due, _past(15));
      _clockAt(11);
      await home.leave();
      _clockAt(16);
      await home.show();
      expect(home.due, 'now');
      await home.sync();
      expect(home.states, [const SyncedNotKnown(), const SyncedSignedOut()]);
      expect(home.due, _past(31));
      expect(store.reads, 0);

      // Left at 12:17, for the page where the person signs in. Nothing is asked
      // while Home is hidden; back at 12:18, before the floor, a sync at the
      // next idle moment.
      _clockAt(17);
      await home.leave();
      await home.signIn();
      expect(home.due, 'none');
      expect(trakt.requests, isEmpty);
      _clockAt(18);
      await home.show();
      expect(home.due, 'now');
      await home.sync();
      expect(home.states, [
        const SyncedNotKnown(),
        const SyncedSignedOut(),
        const SyncedWaiting(),
        isA<SyncedShown>(),
      ]);
      expect(home.titles, ['Stand-in Film 1']);
      expect(_asked(trakt.requests), ['GET /sync/playback 200']);
      expect(home.due, _past(33));
    },
  );

  _lifeTest(
    'a sign-in that Trakt refused is over: it is asked with once, and the next '
    'sign-in syncs at once',
    (tester) async {
      trakt.serve(_films(1));
      final store = MemorySecureStore({SecureKeys.traktAccessToken: _refused});
      final home = await homeOf(tester, store: store);
      await home.sync();
      expect(home.states, [
        const SyncedNotKnown(),
        const SyncedWaiting(),
        const SyncedSignedOut(),
      ]);
      expect(_asked(trakt.requests), ['GET /sync/playback 401']);
      expect(home.due, _past(15));

      // The sync at 12:15 asks nothing.
      _clockAt(15);
      await home.sync();
      expect(store.reads, 3);
      expect(home.state, const SyncedSignedOut());
      expect(_asked(trakt.requests), hasLength(1));
      expect(home.due, _past(30));

      // Left at 12:20 and back at 12:40, past the floor: a sync at the next
      // idle moment, which asks nothing either.
      _clockAt(20);
      await home.leave();
      _clockAt(40);
      await home.show();
      expect(home.due, 'now');
      await home.sync();
      expect(store.reads, 3);
      expect(_asked(trakt.requests), hasLength(1));
      expect(home.due, _past(55));

      // The person signs in again at 12:45: no waiting for the floor.
      _clockAt(45);
      await home.signIn();
      expect(home.due, 'now');
      await home.sync();
      expect(store.reads, 3);
      expect(_asked(trakt.requests), [
        'GET /sync/playback 401',
        'GET /sync/playback 200',
      ]);
      expect(home.titles, ['Stand-in Film 1']);
      expect(home.states, hasLength(5));
    },
  );

  _lifeTest(
    'syncSoon waives the floor; called while Home is hidden it asks nothing '
    'until the return',
    (tester) async {
      trakt.serve(_films(1));
      final home = await homeOf(tester, shown: false);

      // Before Home ever shows, a read builds the feed, its momentary listen
      // ended before the build's decision, a microtask on; syncSoon then
      // schedules nothing and reads no token.
      final feed = home.feed;
      feed.syncSoon();
      await _settle(tester);
      expect(home.states, [const SyncedNotKnown()]);
      expect(home.scheduler.scheduled, isEmpty);
      expect(home.store.reads, 0);

      // Home shows: the first sync at the next idle moment; its list lands,
      // the next at the floor.
      await home.show();
      expect(home.due, 'now');
      await home.sync();
      expect(home.due, _past(15));

      // At 12:05, with Home shown, the floor is waived: a sync at the next
      // idle moment, and once it lands, the floor again.
      _clockAt(5);
      feed.syncSoon();
      await _settle(tester);
      expect(home.due, 'now');
      await home.sync();
      expect(home.fetchedAt, _past(5));
      expect(home.due, _past(20));

      // Hidden at 12:06, it schedules nothing and reads no token.
      _clockAt(6);
      await home.leave();
      final scheduled = home.scheduler.scheduled.length;
      feed.syncSoon();
      await _settle(tester);
      expect(home.scheduler.scheduled, hasLength(scheduled));
      expect(home.due, 'none');
      expect(home.store.reads, 3);

      // Back at 12:07, before the floor: a sync at the next idle moment;
      // once it lands, the floor again.
      _clockAt(7);
      await home.show();
      expect(home.due, 'now');
      await home.sync();
      expect(home.store.reads, 3);
      expect(home.fetchedAt, _past(7));
      expect(home.due, _past(22));

      // At 12:22 a sync runs, waiting before its TMDB call, when syncSoon is
      // called at 12:23: a sync due at the next idle moment, behind it. The
      // waiver outlasts the sync that began before it: once that one lands,
      // the next is still due at the next idle moment, not at the floor. The
      // sync after it spends the waiver: the floor again.
      _clockAt(22);
      final context = FakeIdleContext(shouldYield: true);
      final running = await home.startSync(
        context: context,
        until: context.whenWaiting,
      );
      _clockAt(23);
      feed.syncSoon();
      await _settle(tester);
      expect(home.due, 'now');
      context.shouldYield = false;
      await running.end();
      expect(home.fetchedAt, _past(23));
      expect(home.due, 'now');
      _clockAt(24);
      await home.sync();
      expect(home.fetchedAt, _past(24));
      expect(home.due, _past(39));
    },
  );

  _lifeTest(
    'a critical warning drops an unwatched feed now: SyncedDropped through a '
    'weak listener, its list let go and its task cancelled; its next watcher '
    'builds it, and its first sync runs at the next idle moment',
    (tester) async {
      held.serve(_films(2));
      final home = await homeOf(tester, over: held);
      await home.sync();
      expect(home.titles, _filmTitles(2));
      expect(home.feed.debugHeldItems, 2);

      // Film 1's remove, confirmed, waits at Trakt as Home is left at 12:05.
      final filmOne = (home.state as SyncedShown).items.first;
      held.hold('/sync/playback/100');
      final removing = await home.startRemove(
        filmOne,
        until: () => held.arrived('/sync/playback/100'),
      );
      _clockAt(5);
      await home.leave();
      final cancels = home.scheduler.cancelled.length;

      // A critical warning at 12:06 drops it now: the weak listener hears
      // SyncedDropped, the feed holds no list, and its task is cancelled. The
      // remove's request is cancelled with it, so the remove ends, false,
      // though Trakt never answered.
      _clockAt(6);
      _warn(home, MemoryPressureLevel.critical);
      expect(home.state, const SyncedDropped());
      expect(home.feed.debugHeldItems, 0);
      expect(home.scheduler.cancelled, hasLength(cancels + 1));
      expect(home.due, 'none');
      expect(await removing.end(), isFalse);
      expect(home.state, const SyncedDropped());

      // Its next watcher, Home at 12:07, builds it again: no list, and its
      // first sync at the next idle moment, though 15 minutes haven't passed
      // since the last ended.
      _clockAt(7);
      await home.show();
      expect(home.state, const SyncedNotKnown());
      expect(home.due, 'now');
      await home.sync();
      expect(home.titles, _filmTitles(2));
      expect(home.fetchedAt, _past(7));
      expect(home.feed.debugHeldItems, 2);
    },
  );

  _lifeTest(
    'a critical warning while Home shows waits: the feed drops once Home is '
    'left',
    (tester) async {
      trakt.serve(_films(1));
      final home = await homeOf(tester);
      await home.sync();
      final landed = home.state;
      final task = home.pending;

      // Told at 12:01 while Home shows: the list and its task stay.
      _clockAt(1);
      _warn(home, MemoryPressureLevel.critical);
      await _settle(tester);
      expect(home.state, same(landed));
      expect(home.feed.debugHeldItems, 1);
      expect(home.pending, same(task));

      // Left at 12:05: the feed drops.
      _clockAt(5);
      await home.leave();
      expect(home.state, const SyncedDropped());
      expect(home.feed.debugHeldItems, 0);
      expect(home.due, 'none');

      // Back at 12:06: built again, its first sync at the next idle moment.
      _clockAt(6);
      await home.show();
      expect(home.state, const SyncedNotKnown());
      expect(home.due, 'now');
    },
  );

  _lifeTest('a background warning keeps the list', (tester) async {
    trakt.serve(_films(1));
    final home = await homeOf(tester);
    await home.sync();
    final landed = home.state;

    // Told while Home shows, and at 12:05 while it is hidden: the list stays.
    _warn(home, MemoryPressureLevel.background);
    await _settle(tester);
    expect(home.state, same(landed));
    _clockAt(5);
    await home.leave();
    _warn(home, MemoryPressureLevel.background);
    await _settle(tester);
    expect(home.state, same(landed));
    expect(home.feed.debugHeldItems, 1);

    // Back at 12:10: the same list, and the floor kept: the next at 12:15.
    _clockAt(10);
    await home.show();
    expect(home.states, [
      const SyncedNotKnown(),
      const SyncedWaiting(),
      same(landed),
    ]);
    expect(home.due, _past(15));
  });

  _lifeTest(
    'a run whose context reads cancelled stops at its next step and lands '
    'nothing',
    (tester) async {
      trakt.serve(_films(1));
      final home = await homeOf(tester);
      await home.sync();
      final landed = home.state;
      final asked = tmdb.requests.length;

      // At 12:15 Trakt holds a second film. The sync has the list, and waits
      // in yieldNow before its first TMDB call.
      trakt.serve(_films(2));
      _clockAt(15);
      final context = FakeIdleContext(shouldYield: true);
      final running = await home.startSync(
        context: context,
        until: context.whenWaiting,
      );
      expect(context.yields, 1);

      // Its context reads cancelled: it stops at that step, asks TMDB nothing
      // more and lands nothing.
      context.isCancelled = true;
      await running.end();
      expect(context.yields, 1);
      expect(tmdb.requests, hasLength(asked));
      expect(home.states, [
        const SyncedNotKnown(),
        const SyncedWaiting(),
        same(landed),
      ]);
      expect(_asked(trakt.requests), [
        'GET /sync/playback 200',
        'GET /sync/playback 200',
      ]);
    },
  );

  _lifeTest(
    'a run the scheduler gives up at its limit while Home shows, the feed '
    'having cut nothing, is a failed attempt: failed with no list, else the '
    'list and its fetchedAt kept; the next sync at the floor',
    (tester) async {
      trakt.serve(_films(2));
      final home = await homeOf(tester);

      // The first sync has Trakt's list and waits in yieldNow. At 12:02, its
      // run limit, the scheduler gives it up while Home shows: its context
      // reads cancelled. Failed, with no list, and the next at 12:17.
      final first = FakeIdleContext(shouldYield: true);
      final running = await home.startSync(
        context: first,
        until: first.whenWaiting,
      );
      _clockAt(2);
      first.isCancelled = true;
      await running.end();
      expect(home.states, [
        const SyncedNotKnown(),
        const SyncedWaiting(),
        const SyncedFailed(),
      ]);
      expect(home.due, _past(17));

      // The try at 12:17 lands.
      _clockAt(17);
      await home.sync();
      expect(home.titles, _filmTitles(2));
      expect(home.fetchedAt, _past(17));
      final landed = home.state;
      expect(home.due, _past(32));

      // The sync at 12:32 is given up at 12:34: the list and its fetchedAt
      // kept, the next at 12:49.
      _clockAt(32);
      final second = FakeIdleContext(shouldYield: true);
      final again = await home.startSync(
        context: second,
        until: second.whenWaiting,
      );
      _clockAt(34);
      second.isCancelled = true;
      await again.end();
      expect(home.states, hasLength(4));
      expect(home.state, same(landed));
      expect(home.fetchedAt, _past(17));
      expect(home.due, _past(49));
    },
  );

  _lifeTest(
    "a run waits in yieldNow between its TMDB calls while the app isn't idle",
    (tester) async {
      trakt.serve(_films(3));
      final home = await homeOf(tester);

      // The app isn't idle: the sync has Trakt's list, and waits before its
      // first TMDB call.
      final context = FakeIdleContext(shouldYield: true);
      final running = await home.startSync(
        context: context,
        until: context.whenWaiting,
      );
      expect(context.yields, 1);
      expect(tmdb.requests, isEmpty);

      // Idle for a moment at a time: one call goes, then the run waits again
      // before the next.
      for (var calls = 1; calls < 3; calls++) {
        await tester.runAsync(() {
          context
            ..shouldYield = false
            ..shouldYield = true;
          return context.whenWaiting().timeout(_wait);
        });
        expect(context.yields, calls + 1);
        expect(_asked(tmdb.requests), [
          for (var n = 1; n <= calls; n++) 'GET /3/movie/$n 200',
        ]);
        expect(home.state, const SyncedWaiting());
      }

      // Idle again: the last call goes, and the list lands.
      context.shouldYield = false;
      await running.end();
      expect(context.yields, 3);
      expect(_asked(tmdb.requests), [
        for (var n = 1; n <= 3; n++) 'GET /3/movie/$n 200',
      ]);
      expect(home.titles, _filmTitles(3));
    },
  );

  _lifeTest(
    'the app going to the background and back while Home shows schedules '
    'nothing more: its one task stays queued',
    (tester) async {
      _backToFront(tester);
      trakt.serve(_films(1));
      final home = await homeOf(tester);
      await home.sync();
      final task = home.pending;
      expect(home.due, _past(15));
      final scheduled = home.scheduler.scheduled.length;
      final cancelled = home.scheduler.cancelled.length;

      // To the background at 12:05, and back at 12:20, past the floor.
      _clockAt(5);
      walk(tester, _toBackground);
      await _settle(tester);
      _clockAt(20);
      walk(tester, _toForeground);
      await _settle(tester);

      expect(home.pending, same(task));
      expect(home.scheduler.scheduled, hasLength(scheduled));
      expect(home.scheduler.cancelled, hasLength(cancelled));
      expect(home.states, hasLength(3));
      expect(_asked(trakt.requests), ['GET /sync/playback 200']);
    },
  );

  _lifeTest(
    'a remove confirmed before Home is left runs to its end, and its title '
    'leaves the list',
    (tester) async {
      held.serve(_films(2));
      final home = await homeOf(tester, over: held);
      await home.sync();
      expect(home.titles, _filmTitles(2));

      // Film 1's remove, confirmed, waits at Trakt as Home is left at 12:05.
      final filmOne = (home.state as SyncedShown).items.first;
      held.hold('/sync/playback/100');
      final removing = await home.startRemove(
        filmOne,
        until: () => held.arrived('/sync/playback/100'),
      );
      _clockAt(5);
      await home.leave();

      // Trakt answers: the remove runs to its end, true, and the title
      // leaves the list, its fetchedAt kept.
      held.release();
      expect(await removing.end(), isTrue);
      expect(home.titles, ['Stand-in Film 2']);
      expect(home.fetchedAt, _start);
      expect(held.asked, ['GET /sync/playback', 'DELETE /sync/playback/100']);

      // Back at 12:20, past the floor: Trakt's list no longer holds it.
      _clockAt(20);
      await home.show();
      expect(home.due, 'now');
      await home.sync();
      expect(home.titles, ['Stand-in Film 2']);
      expect(home.fetchedAt, _past(20));
    },
  );

  // Ruling 3H-29, Minor 1 of Task 3H-3b's review: a title of two playback
  // ids, its first DELETE held across the leave.
  _lifeTest(
    'a remove confirmed before Home is left deletes every playback id of its '
    'title, those after the leave too, and the title leaves the list',
    (tester) async {
      // Series 1001 paused at two episodes, the newer at the start and the
      // older 2 hours before it, with film 2 between them: the series' card
      // holds both playback ids, newest first.
      TraktStandInEntry episode(int id, int number, int hoursBefore) =>
          TraktStandInEntry.episode(
            id: id,
            show: 'Stand-in Series 1001',
            showTmdb: 1001,
            season: 1,
            number: number,
            progress: 50,
            pausedAt: _start.subtract(Duration(hours: hoursBefore)),
          );
      held.serve([episode(201, 2, 0), _film(2), episode(200, 1, 2)]);
      final home = await homeOf(tester, over: held);
      await home.sync();
      expect(home.titles, ['Stand-in Series 1001', 'Stand-in Film 2']);
      final series = (home.state as SyncedShown).items.first;
      expect(series.playbackIds, [201, 200]);

      // Its remove, confirmed: the newer episode's DELETE waits at Trakt as
      // Home is left at 12:05.
      held.hold('/sync/playback/201');
      final removing = await home.startRemove(
        series,
        until: () => held.arrived('/sync/playback/201'),
      );
      _clockAt(5);
      await home.leave();

      // Trakt answers: with Home hidden, the remove goes on to the older
      // episode's DELETE, then answers true, and the title leaves the list,
      // its fetchedAt kept.
      held.release();
      expect(await removing.end(), isTrue);
      expect(held.asked, [
        'GET /sync/playback',
        'DELETE /sync/playback/201',
        'DELETE /sync/playback/200',
      ]);
      expect(home.titles, ['Stand-in Film 2']);
      expect(home.fetchedAt, _start);

      // Back at 12:20, past the floor: Trakt's list holds neither episode.
      _clockAt(20);
      await home.show();
      expect(home.due, 'now');
      await home.sync();
      expect(home.titles, ['Stand-in Film 2']);
      expect(home.fetchedAt, _past(20));
    },
  );

  // Ruling 3H-29, Minor 2: the drop under a covering page, where the
  // controller's listen is paused, not closed, and the uncover's resume is
  // what builds the feed again.
  _lifeTest(
    'a critical warning drops the feed under a covering page, at once, or once '
    'the page covers Home when told while it showed; uncovered, Home builds '
    'it again, its first sync at the next idle moment, and its list lands',
    (tester) async {
      trakt.serve(_films(1));

      // A: a page covers Home at 12:05, and a critical warning comes at 12:06
      // under it: the feed drops at once.
      final covered = await homeOf(tester);
      await covered.sync();
      _clockAt(5);
      await covered.cover();
      _clockAt(6);
      _warn(covered, MemoryPressureLevel.critical);
      expect(covered.state, const SyncedDropped());
      expect(covered.feed.debugHeldItems, 0);
      expect(covered.due, 'none');

      // Uncovered at 12:07: Home builds it again, with no list, its first
      // sync at the next idle moment though 15 minutes haven't passed since
      // the last ended; its list lands.
      _clockAt(7);
      await covered.show();
      expect(covered.state, const SyncedNotKnown());
      expect(covered.due, 'now');
      await covered.sync();
      expect(covered.titles, ['Stand-in Film 1']);
      expect(covered.fetchedAt, _past(7));

      // B: a second feed, its list landed at 12:10. A critical warning at
      // 12:11 while Home shows waits: the list and its task stay. A page
      // covers Home at 12:12: the feed drops.
      _clockAt(10);
      final shown = await homeOf(tester);
      await shown.sync();
      final landed = shown.state;
      final task = shown.pending;
      _clockAt(11);
      _warn(shown, MemoryPressureLevel.critical);
      await _settle(tester);
      expect(shown.state, same(landed));
      expect(shown.pending, same(task));
      _clockAt(12);
      await shown.cover();
      expect(shown.state, const SyncedDropped());
      expect(shown.feed.debugHeldItems, 0);
      expect(shown.due, 'none');

      // Uncovered at 12:13: built again, its first sync at the next idle
      // moment, and its list lands.
      _clockAt(13);
      await shown.show();
      expect(shown.state, const SyncedNotKnown());
      expect(shown.due, 'now');
      await shown.sync();
      expect(shown.titles, ['Stand-in Film 1']);
      expect(shown.fetchedAt, _past(13));
      expect(_asked(trakt.requests), List.filled(4, 'GET /sync/playback 200'));
    },
  );

  // Ruling 3G-119 (the final review's lens A, Q1): the covered screen's
  // rebuild after a drop builds the feed again with no listener coming or
  // going, so Riverpod would bring no onResume at the pop. PressureDrop's
  // priming arms it: the pop schedules the first sync.
  _lifeTest(
    'a drop under a covering page, then a covered rebuild: the feed built '
    'again under the page schedules nothing there, and the pop schedules its '
    'first sync for the next idle moment',
    (tester) async {
      trakt.serve(_films(1));
      final home = await homeOf(tester);
      await home.sync();
      _clockAt(1);
      await home.cover();
      expect(home.due, 'none');
      _clockAt(2);
      _warn(home, MemoryPressureLevel.critical);
      await _settle(tester);
      expect(home.state, const SyncedDropped());

      // The covered screen builds again: a new Consumer under the same
      // cover, whose watch builds the feed again while nothing watches it.
      // It schedules nothing under the page.
      await home.cover();
      expect(home.state, const SyncedNotKnown(), reason: 'built again');
      expect(home.due, 'none', reason: 'nothing scheduled under the page');

      // The page pops at 12:03: the first sync at the next idle moment, and
      // its list lands.
      _clockAt(3);
      await home.show();
      expect(home.due, 'now', reason: 'the first sync, at the pop');
      await home.sync();
      expect(home.titles, ['Stand-in Film 1']);
      expect(home.fetchedAt, _past(3));
      expect(_asked(trakt.requests), List.filled(2, 'GET /sync/playback 200'));
    },
  );

  // Ruling 3H-29, Minor 3, turned round by Ruling 6E-R2: the end is the
  // sign-in's own, in the database, and no longer the feed's to forget.
  _lifeTest(
    'the drop forgets no end of a sign-in: built again, the feed asks Trakt '
    'nothing',
    (tester) async {
      trakt.serve(_films(1));
      final store = MemorySecureStore({SecureKeys.traktAccessToken: _refused});
      final home = await homeOf(tester, store: store);
      await home.sync();
      expect(home.state, const SyncedSignedOut());
      expect(_asked(trakt.requests), ['GET /sync/playback 401']);

      // Left at 12:05, and dropped by a critical warning at 12:06.
      _clockAt(5);
      await home.leave();
      _clockAt(6);
      _warn(home, MemoryPressureLevel.critical);
      expect(home.state, const SyncedDropped());

      // Home again at 12:07: built again, its first sync at the next idle
      // moment, which finds the sign-in over.
      _clockAt(7);
      await home.show();
      expect(home.due, 'now');
      await home.sync();
      expect(store.reads, 3);
      expect(_asked(trakt.requests), ['GET /sync/playback 401']);
      expect(home.states, [
        const SyncedNotKnown(),
        const SyncedWaiting(),
        const SyncedSignedOut(),
        const SyncedDropped(),
        const SyncedNotKnown(),
        const SyncedSignedOut(),
      ]);
    },
  );
}
