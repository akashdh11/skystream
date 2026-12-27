// Plan 3H (Task 3H-10; Ruling 3H-28, with Rulings 3D-16 and 3H-6): the drop
// at a critical memory warning that Home's three feeds share, PressureDrop;
// and Ruling 3H-38's pin, over the three feeds together.
//
// - The helper's cases run over a small fake notifier, keep-alive as the
//   three are, whose build makes a holder and hooks its drop as theirs do.
//   Its holder is watched while the notifier has an active listener, read as
//   `mounted && !isPaused`, as theirs are. Each warning goes through a
//   memory-pressure bus of the case's own, told through its emit. What
//   happens is heard in one list, in order, each line with the holder the
//   notifier held then: each state through a weak listener, which neither
//   builds the notifier nor keeps it listened to; the holder's leave and
//   drop; and the build's disposers, which `invalidateSelf` runs.
// - Ruling 3H-38's case runs the app's Home feed, Continue watching and
//   synced feed over homeContainer, Home's controller listening to the three
//   as HomeController does: an auto-dispose provider watched by a Consumer
//   under a TickerMode that is off while a page covers Home. The app's
//   memory-pressure bus is told through its emit.
//
// Every provider, title, address and id is made up.
@Timeout(Duration(seconds: 60))
library;

import 'dart:async';

import 'package:flutter/foundation.dart'
    show TargetPlatform, ValueNotifier, debugPrint, visibleForTesting;
import 'package:flutter/widgets.dart' show SizedBox, TickerMode, Widget;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart'
    show MemoryPressureHandler, MemoryPressureLevel;
import 'package:sky_data/sky_data.dart' show HistoryEntry;
import 'package:skystream/common/background/idle_scheduler_provider.dart'
    show idleSchedulerProvider;
import 'package:skystream/common/data/data_providers.dart'
    show historyStoreProvider, secureStoreProvider;
import 'package:skystream/common/extensions/searchable_providers.dart'
    show SearchableProviders, searchableProvidersProvider;
import 'package:skystream/common/home/continue_watching.dart'
    show ContinueWatchingItem, continueWatchingProvider;
import 'package:skystream/common/home/home_feed.dart'
    show HomeFeedDropped, HomeFeedShown, HomeFeedState, homeFeedProvider;
import 'package:skystream/common/home/home_providers.dart' show HomeProviders;
import 'package:skystream/common/home/home_sources.dart' show HomeAnswer;
import 'package:skystream/common/lifecycle/memory_pressure.dart'
    show MemoryPressureBus, memoryPressureBusProvider;
import 'package:skystream/common/lifecycle/pressure_drop.dart';
import 'package:skystream/common/tracking/synced_progress_feed.dart'
    show
        SyncedDropped,
        SyncedNotKnown,
        SyncedProgressState,
        kSyncedTaskId,
        syncedProgressFeedProvider;
import 'package:skystream/common/tracking/trakt_providers.dart'
    show traktClientIdProvider;
import 'package:skystream/core/logger/app_logger.dart' show talker;

import '../../support/memory_secure_store.dart';
import '../../support/recording_idle_scheduler.dart';
import '../home/support/feed_helpers.dart'
    show chosen, homeViews, liveSection, settle;
import '../home/support/home_fakes.dart'
    show FakeHomeSources, homeCs, homeContainer;

void main() {
  // The bus adds itself to the binding.
  TestWidgetsFlutterBinding.ensureInitialized();

  group('PressureDrop', () {
    test('a critical warning drops an unwatched holder at once: the dropped '
        "state, the holder's drop, the holder let go, then invalidateSelf, in "
        'that order', () async {
      // Built while watched, then left: unwatched.
      final world = _World()
        ..watch()
        ..leave();
      await pumpEventQueue();
      final holder = world.holder!;
      world.heard.clear();

      world.warn(MemoryPressureLevel.critical);
      expect(world.heard, [
        'told dropped, holder 1 held',
        'holder 1 dropped, holder 1 held',
        'build 1 disposed, none held',
      ]);
      expect(holder.closed, isTrue);
      expect(world.holder, isNull);

      // invalidateSelf on the paused notifier ran its disposers and scheduled
      // no rebuild: it keeps the dropped state.
      await pumpEventQueue();
      expect(world.heard, hasLength(3));
      expect(world.builds, 1);
    });

    test('a critical warning on a watched holder marks it due, and its leave '
        'drops it a microtask on', () async {
      final world = _World()..watch();
      await pumpEventQueue();
      final holder = world.holder!;
      world.heard.clear();

      // Watched: due, and nothing dropped.
      world.warn(MemoryPressureLevel.critical);
      expect(holder.dropDue, isTrue);
      await pumpEventQueue();
      expect(world.heard, isEmpty);
      expect(holder.closed, isFalse);

      // Its last watcher goes: the holder's leave at once, in the lifecycle
      // callback, which may set no state; the drop a microtask on.
      world.leave();
      expect(world.heard, ['holder 1 left, holder 1 held']);
      await Future<void>.microtask(() {});
      expect(world.heard, [
        'holder 1 left, holder 1 held',
        'told dropped, holder 1 held',
        'holder 1 dropped, holder 1 held',
        'build 1 disposed, none held',
      ]);
      await pumpEventQueue();
      expect(world.heard, hasLength(4));
      expect(world.builds, 1);
    });

    test(
      'a due holder watched again before the microtask is not dropped',
      () async {
        final world = _World()..watch();
        await pumpEventQueue();
        final holder = world.holder!;
        world.heard.clear();
        world.warn(MemoryPressureLevel.critical);

        // Left, and watched again within the same turn, as a read's momentary
        // listen does: the microtask finds it watched, and drops nothing.
        world
          ..leave()
          ..watch();
        await Future<void>.microtask(() {});
        await pumpEventQueue();
        expect(world.heard, ['holder 1 left, holder 1 held']);
        expect(holder.closed, isFalse);
        expect(world.holder, same(holder));

        // Still due: its next leave drops it.
        expect(holder.dropDue, isTrue);
        world.leave();
        await pumpEventQueue();
        expect(world.heard, [
          'holder 1 left, holder 1 held',
          'holder 1 left, holder 1 held',
          'told dropped, holder 1 held',
          'holder 1 dropped, holder 1 held',
          'build 1 disposed, none held',
        ]);
      },
    );

    // Task 3H-10's review, Minor 1 (its probes P1 and P2): the microtask's
    // re-check is exact, the same holder, not closed, not watched. A build
    // replaced before it, or a holder closed before it, drops nothing.
    test("a due holder's build replaced before the microtask: nothing drops, "
        "and build 2's holder stays open", () async {
      final world = _World()..watch();
      await pumpEventQueue();
      final first = world.holder!;
      world.heard.clear();
      world.warn(MemoryPressureLevel.critical);
      expect(first.dropDue, isTrue);

      // Left, then built again within the same turn: build 1's holder, still
      // open and now unwatched, is no longer the current one.
      world.leave();
      world.container.invalidate(world.provider);
      world.container.read(world.provider);
      final second = world.holder!;
      expect(second.number, 2);
      await Future<void>.microtask(() {});
      await pumpEventQueue();
      expect(
        world.heard.where((line) => line.startsWith('told $_dropped')),
        isEmpty,
        reason: 'no dropped state heard',
      );
      expect(world.heard, isNot(contains(startsWith('holder 2 dropped'))));
      expect(second.closed, isFalse);
      expect(world.holder, same(second));
    });

    test('a due holder closed before the microtask: nothing drops', () async {
      final world = _World()..watch();
      await pumpEventQueue();
      final holder = world.holder!;
      world.heard.clear();
      world.warn(MemoryPressureLevel.critical);
      expect(holder.dropDue, isTrue);

      // Left, then closed within the same turn, as a build's disposal closes
      // the feeds' holders.
      world.leave();
      holder.close();
      await Future<void>.microtask(() {});
      await pumpEventQueue();
      expect(world.heard, ['holder 1 left, holder 1 held']);
      expect(world.holder, same(holder));
      expect(world.builds, 1);
    });

    test('a background warning changes nothing', () async {
      final world = _World()..watch();
      await pumpEventQueue();
      final holder = world.holder!;
      world.heard.clear();

      // Watched: not due, so its leave drops nothing.
      world.warn(MemoryPressureLevel.background);
      expect(holder.dropDue, isFalse);
      world.leave();
      await pumpEventQueue();

      // Unwatched: nothing drops.
      world.warn(MemoryPressureLevel.background);
      await pumpEventQueue();
      expect(world.heard, ['holder 1 left, holder 1 held']);
      expect(holder.closed, isFalse);
      expect(world.holder, same(holder));
      expect(world.builds, 1);
    });

    test('a warning for a holder no longer current, or closed, changes '
        'nothing', () async {
      // No longer current: build 1's holder, still open, whose handler a
      // bus that keeps every handler tells after build 2 has replaced it.
      // The app's bus never tells a handler whose registration has ended:
      // the holder's identity is the drop's own guard.
      final replaced = _World(bus: _KeepingBus())..watch();
      await pumpEventQueue();
      final first = replaced.holder!;
      replaced.container.invalidate(replaced.provider);
      replaced.container.read(replaced.provider);
      final second = replaced.holder!;
      expect(second.number, 2);
      replaced.heard.clear();
      replaced.warn(MemoryPressureLevel.critical);
      await pumpEventQueue();
      // Build 1's holder is unwatched and open, yet neither due nor dropped;
      // build 2's, watched, is due.
      expect(first.watched, isFalse);
      expect(first.closed, isFalse);
      expect(first.dropDue, isFalse);
      expect(second.dropDue, isTrue);
      expect(second.closed, isFalse);
      expect(replaced.heard, isEmpty);

      // Closed: the current holder, unwatched, closed before the warning.
      final closed = _World()
        ..watch()
        ..leave();
      await pumpEventQueue();
      final holder = closed.holder!..close();
      closed.heard.clear();
      closed.warn(MemoryPressureLevel.critical);
      await pumpEventQueue();
      expect(holder.dropDue, isFalse);
      expect(closed.heard, isEmpty);
      expect(closed.holder, same(holder));
    });

    test("a leave with nothing due only calls the holder's leave", () async {
      final world = _World()..watch();
      await pumpEventQueue();
      final holder = world.holder!;
      world.heard.clear();

      world.leave();
      expect(world.heard, ['holder 1 left, holder 1 held']);
      await Future<void>.microtask(() {});
      await pumpEventQueue();
      expect(world.heard, ['holder 1 left, holder 1 held']);
      expect(holder.closed, isFalse);
      expect(world.holder, same(holder));
      expect(world.builds, 1);
    });

    // Ruling 3G-119 (Ruling 3G-45's priming, for every holder): Riverpod
    // brings onResume only to a provider cancelled since it was built, and a
    // drop resets that. A covered screen's rebuild builds the notifier again
    // through its paused watch, with no listener coming or going, so the pop
    // would bring none. The priming arms it.
    test(
      'a build made while nothing watches it, with no listener coming or '
      "going, is primed a microtask on: a momentary listen whose close is "
      "the holder's leave, so the watcher's return brings onResume",
      () async {
        // Built while watched; its watcher paused, as a covering page pauses a
        // screen's watch; a critical warning drops it at once.
        final world = _World()..watch();
        await pumpEventQueue();
        expect(world.primes, 0, reason: 'built while watched: none');
        world
          ..pause()
          ..warn(MemoryPressureLevel.critical);
        expect(world.holder, isNull, reason: 'dropped');

        // The paused watcher's read builds it again, as a covered screen's
        // rebuild does. The priming waits for a microtask: its listen, then
        // its close, which is the holder's leave.
        world.readThroughWatcher();
        expect(world.builds, 2);
        world.heard.clear();
        expect(world.primes, 0, reason: 'never in the build');
        await Future<void>.microtask(() {});
        expect(world.primes, 1);
        expect(world.heard, ['holder 2 left, holder 2 held']);

        // The watcher's return, as the page pops: onResume, once.
        final resumes = world.resumes;
        world.resume();
        expect(world.resumes, resumes + 1, reason: 'onResume at the return');
        await pumpEventQueue();
        expect(world.primes, 1, reason: 'one priming for the build');
        expect(world.builds, 2);
      },
    );

    test('a build dropped before its microtask is not primed: the priming '
        'never builds the notifier again', () async {
      final world = _World()..watch();
      await pumpEventQueue();
      world
        ..pause()
        ..warn(MemoryPressureLevel.critical);

      // Built again through the paused watch, and dropped again in the same
      // turn: its holder is no longer the current build's, and it closed.
      world
        ..readThroughWatcher()
        ..warn(MemoryPressureLevel.critical);
      expect(world.builds, 2);
      expect(world.holder, isNull);
      await pumpEventQueue();
      expect(world.primes, 0, reason: 'a dropped build is not primed');
      expect(world.builds, 2, reason: 'nothing built it again');
    });
  });

  // Ruling 3H-38 rests on this: the synced feed never drops alone. It drops
  // on the same critical warning, under the same rule, as Home's feed and
  // Continue watching, so a TV's landing after a drop under a covering page
  // is one on every TV.
  group('the three feeds together (Ruling 3H-38)', () {
    testWidgets("one critical warning while a page covers Home drops Home's "
        'feed, Continue watching and the synced feed at once; one while Home '
        'shows drops none until Home is left, then all three', (tester) async {
      final sources = FakeHomeSources();
      final views = homeViews();
      final searchable = StreamController<SearchableProviders>();
      addTearDown(() => unawaited(searchable.close()));
      final scheduler = RecordingIdleScheduler();
      final container = homeContainer(
        preferences: await chosen(homeCs),
        sources: sources,
        providers: views.stream,
        overrides: [
          searchableProvidersProvider.overrideWith((ref) => searchable.stream),
          traktClientIdProvider.overrideWithValue('made-up-client-3h10'),
          secureStoreProvider.overrideWithValue(MemorySecureStore()),
          idleSchedulerProvider.overrideWithValue(scheduler),
        ],
      );
      final feeds = _Feeds(container);
      await container.read(historyStoreProvider).saveProgress(_tmdbPlay(7));

      // Home shows: Home's feed lands a section, Continue watching lists its
      // row, and the synced feed's first sync waits on the scheduler.
      await tester.pumpWidget(_homeScreen(container));
      views.add(const HomeProviders([homeCs]));
      searchable.add(const SearchableProviders([]));
      await settle(tester);
      sources
        ..answer(HomeAnswer(0, [liveSection('A', homeCs)]))
        ..close();
      await settle(tester);
      final home = container.read(homeFeedProvider.notifier);
      final synced = container.read(syncedProgressFeedProvider.notifier);
      expect(feeds.home.last, isA<HomeFeedShown>());
      expect(home.debugHeldSections, 1);
      expect(feeds.history.last.value, hasLength(1));
      expect(feeds.synced.last, const SyncedNotKnown());
      expect(scheduler.pending(kSyncedTaskId), isNotNull);

      // A: a page covers Home, and one critical warning comes under it: all
      // three drop at once.
      await tester.pumpWidget(_homeScreen(container, covered: true));
      await settle(tester);
      expect(feeds.dropped, (home: false, history: false, synced: false));
      _warn(container, MemoryPressureLevel.critical);
      expect(feeds.dropped, (home: true, history: true, synced: true));
      expect(home.debugHeldSections, 0);
      expect(synced.debugHeldItems, 0);
      expect(scheduler.pending(kSyncedTaskId), isNull);
      await settle(tester);
      expect(feeds.dropped, (home: true, history: true, synced: true));

      // The page goes: Home builds all three again.
      await tester.pumpWidget(_homeScreen(container));
      await settle(tester);
      sources
        ..answer(HomeAnswer(0, [liveSection('A', homeCs)]))
        ..close();
      await settle(tester);
      expect(feeds.dropped, (home: false, history: false, synced: false));
      expect(feeds.history.last.value, hasLength(1));
      expect(feeds.synced.last, const SyncedNotKnown());

      // B: one critical warning while Home shows drops none of them: no
      // dropped state among those each feed gives after it, as a feed that
      // dropped while shown would be built again at once, its last state no
      // longer its drop's (Task 3H-10's review, Minor 2)...
      final home2 = container.read(homeFeedProvider.notifier);
      expect(home2.debugHeldSections, 1);
      final warned = feeds.mark();
      _warn(container, MemoryPressureLevel.critical);
      await settle(tester);
      expect(feeds.droppedSince(warned), (
        home: 0,
        history: 0,
        synced: 0,
      ), reason: 'no feed dropped while Home showed');
      expect(feeds.dropped, (home: false, history: false, synced: false));
      expect(home2.debugHeldSections, 1);

      // ...until a page covers Home: then all three, once each.
      await tester.pumpWidget(_homeScreen(container, covered: true));
      await settle(tester);
      expect(feeds.droppedSince(warned), (
        home: 1,
        history: 1,
        synced: 1,
      ), reason: 'each feed dropped once, at the leave');
      expect(feeds.dropped, (home: true, history: true, synced: true));
      expect(home2.debugHeldSections, 0);
      expect(scheduler.pending(kSyncedTaskId), isNull);

      await tester.pumpWidget(const SizedBox());
    });
  });
}

/// The drop's own state in the helper's cases.
const _dropped = 'dropped';

/// A case of the helper's: a container over a memory-pressure bus of its own
/// ([bus], [_bus]'s unless given), the fake notifier's provider, and
/// everything heard, in order, each line with the holder the notifier held
/// then. Each state is heard through a weak listener, from before the first
/// build. Watched while the case's own listener holds ([watch]), until it
/// goes ([leave]).
final class _World {
  _World({MemoryPressureBus? bus}) : bus = bus ?? _bus() {
    container = ProviderContainer(
      overrides: [memoryPressureBusProvider.overrideWithValue(this.bus)],
    );
    addTearDown(container.dispose);
    provider = NotifierProvider<_Drops, String>(() => _Drops(this));
    container.listen<String>(
      provider,
      (_, next) => hear('told $next'),
      weak: true,
    );
  }

  final MemoryPressureBus bus;
  late final ProviderContainer container;
  late final NotifierProvider<_Drops, String> provider;

  /// Everything heard, in order.
  final heard = <String>[];

  /// The notifier, once built.
  _Drops? notifier;

  ProviderSubscription<String>? _watcher;

  /// The holder the notifier holds now.
  _Holder? get holder => notifier?.debugHolder;

  /// How many times the notifier has been built.
  int get builds => notifier?.debugBuilds ?? 0;

  /// Adds [what] to [heard], with the holder the notifier holds now.
  void hear(String what) => heard.add(switch (holder) {
    null => '$what, none held',
    final held => '$what, holder ${held.number} held',
  });

  /// How many times a build's `onResume` was brought.
  int resumes = 0;

  /// How many times a build's priming listened ([PressureDrop.holdForDrop]'s
  /// `listenOnce`).
  int primes = 0;

  /// A watcher comes: an active listener of the notifier.
  void watch() => _watcher = container.listen(provider, (_, _) {});

  /// Its watcher goes.
  void leave() {
    _watcher?.close();
    _watcher = null;
  }

  /// Its watcher pauses, as a covering page pauses a screen's watch: still
  /// listening, no longer active.
  void pause() => _watcher!.pause();

  /// Its watcher resumes, as the covering page pops.
  void resume() => _watcher!.resume();

  /// Its watcher's read, paused or not, as a covered screen's rebuild reads
  /// through its paused watch: it builds the notifier again if it has to,
  /// with no listener coming or going.
  void readThroughWatcher() => _watcher!.read();

  /// Tells [bus] a warning at [level], with talker's line for it kept off
  /// the console.
  void warn(MemoryPressureLevel level) => _quietly(() => bus.emit(level));
}

/// A notifier as Home's three are: keep-alive, its build making a holder and
/// hooking its drop. Its state is `built <n>` after its n-th build, and
/// [_dropped] once it has dropped.
final class _Drops extends Notifier<String>
    with PressureDrop<_Holder, String, String> {
  _Drops(this._world);

  final _World _world;
  int _builds = 0;

  @override
  String build() {
    holdNone();
    _world.notifier = this;
    final number = ++_builds;
    final built = ref;
    final holder = _Holder(
      number,
      _world,
      watched: () => built.mounted && !built.isPaused,
    );
    ref
      ..onDispose(() => _world.hear('build $number disposed'))
      ..onResume(() => _world.resumes++);
    holdForDrop(
      holder,
      listenOnce: () {
        _world.primes++;
        built.container.listen(_world.provider, (_, _) {}).close();
      },
    );
    return 'built $number';
  }

  @override
  String get droppedState => _dropped;

  /// The holder it holds now. For the cases only.
  @visibleForTesting
  _Holder? get debugHolder => holder;

  /// How many times it has been built. For the cases only.
  @visibleForTesting
  int get debugBuilds => _builds;
}

/// The holder of build [number] of a case's notifier: watched while
/// [_watched] says so, closed once it drops or a case closes it ([close]),
/// and never with its build, so that a case can hold one that is no longer
/// current and still open. Its leave and its drop are heard.
final class _Holder extends PressureDropHolder {
  _Holder(this.number, this._world, {required bool Function() watched})
    : _watched = watched;

  final int number;
  final _World _world;
  final bool Function() _watched;
  bool _closed = false;

  @override
  bool get closed => _closed;

  @override
  bool get watched => !_closed && _watched();

  @override
  void leave() => _world.hear('holder $number left');

  @override
  void drop() {
    _world.hear('holder $number dropped');
    _closed = true;
  }

  /// Closes it, as a build's disposal closes the feeds' holders.
  void close() => _closed = true;
}

/// A memory-pressure bus of a case's own, on iOS, where a warning's level
/// comes from the foreground: no trim channel. Disposed at the case's end.
MemoryPressureBus _bus() {
  final bus = MemoryPressureBus(
    foreground: ValueNotifier(true),
    platform: TargetPlatform.iOS,
  );
  addTearDown(bus.dispose);
  return bus;
}

/// A bus that keeps every handler once its registration has ended, so that
/// a warning still reaches the handler of a build that has gone.
final class _KeepingBus extends MemoryPressureBus {
  _KeepingBus()
    : super(foreground: ValueNotifier(true), platform: TargetPlatform.iOS) {
    addTearDown(dispose);
  }

  @override
  void Function() register(MemoryPressureHandler handler) {
    super.register(handler);
    return () {};
  }
}

/// Runs [body] with talker's console lines silenced and its history emptied
/// after.
void _quietly(void Function() body) {
  final printing = debugPrint;
  debugPrint = (String? message, {int? wrapWidth}) {};
  try {
    body();
  } finally {
    debugPrint = printing;
    talker.cleanHistory();
  }
}

/// Tells the app's memory-pressure bus a warning at [level], as the platform
/// does, with talker's line for it kept off the console.
void _warn(ProviderContainer container, MemoryPressureLevel level) =>
    _quietly(() => container.read(memoryPressureBusProvider).emit(level));

/// A play of TMDB's film [id], stamped `Unknown` as the player stamps one: a
/// row Continue watching opens with no provider's label.
HistoryEntry _tmdbPlay(int id) => HistoryEntry(
  titleUrl: 'tmdb:movie:$id',
  title: 'Made-up Film $id',
  posterUrl: 'https://art.test/poster/$id.jpg',
  contentType: 'movie',
  provider: 'Unknown',
  source: 'tmdb',
  positionMs: 600000,
  durationMs: 3600000,
  updatedAtMs: DateTime(2026, 12, 3, 10).millisecondsSinceEpoch,
);

/// Home's three feeds in a container, every state each gives heard from
/// before its first build through a weak listener, which neither builds it
/// nor keeps it listened to.
final class _Feeds {
  _Feeds(ProviderContainer container) {
    container
      ..listen<HomeFeedState>(
        homeFeedProvider,
        (_, next) => home.add(next),
        weak: true,
      )
      ..listen<AsyncValue<List<ContinueWatchingItem>>>(
        continueWatchingProvider,
        (_, next) => history.add(next),
        weak: true,
      )
      ..listen<SyncedProgressState>(
        syncedProgressFeedProvider,
        (_, next) => synced.add(next),
        weak: true,
      );
  }

  final home = <HomeFeedState>[];
  final history = <AsyncValue<List<ContinueWatchingItem>>>[];
  final synced = <SyncedProgressState>[];

  /// Whether each feed's last state is its drop's own: [HomeFeedDropped],
  /// an empty list, and [SyncedDropped].
  ({bool home, bool history, bool synced}) get dropped => (
    home: home.last is HomeFeedDropped,
    history: _droppedHistory(history.last),
    synced: synced.last is SyncedDropped,
  );

  /// How many states each feed has given so far: what [droppedSince] counts
  /// from.
  ({int home, int history, int synced}) mark() =>
      (home: home.length, history: history.length, synced: synced.length);

  /// How many of its drop's own states each feed gave since [since], a
  /// [mark]: a feed built again at once after a drop shows its drop here,
  /// though its last state is no longer its drop's.
  ({int home, int history, int synced}) droppedSince(
    ({int home, int history, int synced}) since,
  ) => (
    home: home.skip(since.home).whereType<HomeFeedDropped>().length,
    history: history.skip(since.history).where(_droppedHistory).length,
    synced: synced.skip(since.synced).whereType<SyncedDropped>().length,
  );

  /// Whether [state] is Continue watching's drop's own: an empty list.
  static bool _droppedHistory(AsyncValue<List<ContinueWatchingItem>> state) =>
      switch (state) {
        AsyncData(:final value) => value.isEmpty,
        _ => false,
      };
}

/// Home's controller as HomeController listens: an auto-dispose provider
/// that listens to the three feeds.
final _controller = Provider.autoDispose<void>((ref) {
  ref
    ..listen(homeFeedProvider, (_, _) {}, fireImmediately: true)
    ..listen(continueWatchingProvider, (_, _) {}, fireImmediately: true)
    ..listen(syncedProgressFeedProvider, (_, _) {}, fireImmediately: true);
});

/// Home's screen in [container]'s scope: a Consumer that watches
/// [_controller], under a TickerMode that is off while a page has [covered]
/// it, as Flutter builds a route an opaque one covers.
Widget _homeScreen(ProviderContainer container, {bool covered = false}) =>
    UncontrolledProviderScope(
      container: container,
      child: TickerMode(
        enabled: !covered,
        child: Consumer(
          builder: (_, ref, _) {
            ref.watch(_controller);
            return const SizedBox();
          },
        ),
      ),
    );
