// Plan 3D (Task 3D-7; Ruling 3D-16, with Rulings 3D-14, 3D-29(c), 3D-32,
// 3D-33(b), 3D-34(b), 3D-35(d), 3D-36, 3D-37(a) and 3D-38; I1, I4, I7, M11,
// M12, N4, N6, N8 and N9): Home's feed's life. Leaving Home, by a tab switch
// or a page covering it, cuts the running fetch, its listener stopped before
// its scope is cancelled, and keeps what landed; coming back runs one fetch
// at most, a cut one resumed where it stopped, or asked again whole at a
// newer registration. A loaded feed 30 minutes old or more refreshes when
// Home is back, or when the app comes back to the foreground while Home
// shows, and never while Home is hidden. A critical warning drops an
// unwatched feed to HomeFeedDropped, a watched one once Home is left, and
// release() drops it now, telling its listeners before its disposers close
// its subscription to the view; its next watcher gets the snapshot, then
// live. A cleared check asks again, at Home's return when it cleared while
// Home was hidden.
//
// - Each case is a testWidgets, its clock at 2026-11-26 10:00 until the case
//   moves it.
// - The feed runs over homeContainer: FakeHomeSources, FakeHostChecks,
//   FakePluginRows, the real snapshot store over a database in memory, and a
//   Home-providers view the case gives through a stream; and the app's own
//   memory-pressure bus, told through its emit, and lifecycle controller,
//   driven through the binding. Two cases run over realViewContainer: the
//   real view and searchable view, and the rigs' runtimes, where a plugin is
//   registered anew while Home is hidden. The feed keeps the view active
//   while it lives, so a hidden feed hears it, and Home's return decides a
//   microtask on.
// - Home shows while a listener of the feed holds (_Home.show); or, where a
//   case listens as 3E will (I7, N6), while a Consumer under
//   UncontrolledProviderScope watches an auto-dispose provider that listens
//   to the feed. _Home hears every state through a weak listener, which
//   neither keeps the feed listened to nor builds it.
// - In a case's comments, a section marked * landed in this fetch: live.
//
// Every package, plugin, provider, title and address is made up.
@Timeout(Duration(seconds: 60))
library;

import 'dart:async';

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter/widgets.dart'
    show AppLifecycleState, SizedBox, TickerMode, Widget;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show MemoryPressureLevel;
import 'package:sky_data/sky_data.dart' show AppDatabase, HomeSnapshotStore;
import 'package:sky_extensions/sky_extensions.dart'
    show
        CallPriority,
        CloudStreamPluginSource,
        CloudStreamProviderInfo,
        ExtensionCancelled,
        ExtensionNeedsPerson,
        ExtensionTimedOut;
import 'package:skystream/common/data/data_providers.dart'
    show extensionPluginStoreProvider, homeSnapshotStoreProvider;
import 'package:skystream/common/extensions/cloudstream_providers.dart'
    show cloudStreamRuntimeProvider;
import 'package:skystream/common/extensions/host_checks.dart'
    show HostCheck, HostCheckState;
import 'package:skystream/common/home/home_feed.dart';
import 'package:skystream/common/home/home_providers.dart';
import 'package:skystream/common/home/home_sources.dart';
import 'package:skystream/common/lifecycle/memory_pressure.dart'
    show memoryPressureBusProvider;
import 'package:skystream/core/logger/app_logger.dart' show talker;

import '../../app/support/lifecycle_walk.dart';
import 'support/feed_helpers.dart';
import 'support/home_fakes.dart';

/// [minutes] past 10:00, the day of every case.
DateTime _past(int minutes) => ten.add(Duration(minutes: minutes));

/// Home's feed in [container] as a case drives it: every state the feed
/// gives, heard from before its first build through a weak listener, which
/// neither keeps it listened to nor builds it; and Home shown while its own
/// listener holds ([show]), until Home is left ([leave]).
final class _Home {
  _Home(this.container) {
    container.listen<HomeFeedState>(
      homeFeedProvider,
      (_, next) => states.add(next),
      weak: true,
    );
  }

  final ProviderContainer container;

  /// Each state the feed gave, in order.
  final states = <HomeFeedState>[];

  ProviderSubscription<HomeFeedState>? _listener;

  /// The feed's state now.
  HomeFeedState get state => states.last;

  /// The feed's state now, shown.
  HomeFeedShown get shown => states.last as HomeFeedShown;

  /// Each state the feed gave after its first [count].
  List<HomeFeedState> after(int count) => states.sublist(count);

  /// Home shows: the feed is listened to, as Home's controller listens.
  void show() => _listener = container.listen(homeFeedProvider, (_, _) {});

  /// Home is left: its listener goes.
  void leave() {
    _listener?.close();
    _listener = null;
  }
}

/// What a case's Home holds: its container, its feed as the case drives it,
/// the sources it asks and the view the case gives.
typedef _Case = ({
  ProviderContainer container,
  _Home home,
  FakeHomeSources sources,
  StreamController<HomeProviders> views,
});

/// A case's Home: [provider] chosen; its feed over homeContainer, with
/// [checks] and [snapshots] when given; Home shown, and the view resolving
/// the choice ready, so its load is asked.
Future<_Case> _showing(
  WidgetTester tester,
  HomeProvider provider, {
  FakeHostChecks? checks,
  HomeSnapshotStore? snapshots,
}) async {
  final sources = FakeHomeSources();
  final views = homeViews();
  final container = homeContainer(
    preferences: await chosen(provider),
    sources: sources,
    checks: checks,
    snapshots: snapshots,
    providers: views.stream,
  );
  final home = _Home(container)..show();
  views.add(HomeProviders([provider]));
  await settle(tester);
  return (container: container, home: home, sources: sources, views: views);
}

/// Answers the fetch asked last with [sections], one request each from 0,
/// as a CloudStream provider's walk answers, then ends it.
Future<void> _answerAll(
  WidgetTester tester,
  FakeHomeSources sources,
  List<HomeSection> sections,
) async {
  for (final (request, section) in sections.indexed) {
    sources.answer(HomeAnswer(request, [section]));
  }
  sources.close();
  await settle(tester);
}

/// [provider]'s home as it shows once a load that landed [sections] has
/// ended at [at] (10:00 unless given), with no failure: rule 3's list.
HomeFeedShown _loaded(
  HomeProvider provider,
  List<HomeSection> sections, {
  DateTime? at,
}) => HomeFeedShown(
  providerId: provider.id,
  name: provider.name,
  provider: provider,
  sections: sections,
  phase: HomeFeedPhase.loaded,
  fetchedAt: at ?? ten,
);

/// Home's controller as 3E's will be (OV3 §4.4 rule 4; N6): an auto-dispose
/// provider that listens to the feed. Its value is each state it was told,
/// in order.
Provider<List<HomeFeedState>> _controller() =>
    Provider.autoDispose<List<HomeFeedState>>((ref) {
      final told = <HomeFeedState>[];
      ref.listen(
        homeFeedProvider,
        (_, next) => told.add(next),
        fireImmediately: true,
      );
      return told;
    });

/// Home's screen as 3E will draw it, in [container]'s scope: a Consumer that
/// watches [controller], under a TickerMode that is off while a page has
/// [covered] it, as Flutter builds a route an opaque one covers.
Widget _homeScreen(
  ProviderContainer container,
  Provider<List<HomeFeedState>> controller, {
  bool covered = false,
}) => UncontrolledProviderScope(
  container: container,
  child: TickerMode(
    enabled: !covered,
    child: Consumer(
      builder: (_, ref, _) {
        ref.watch(controller);
        return const SizedBox();
      },
    ),
  ),
);

/// Another tab, in [container]'s scope: Home's branch unmounted, as the
/// shell's tab switch unmounts it.
Widget _otherTab(ProviderContainer container) =>
    UncontrolledProviderScope(container: container, child: const SizedBox());

/// Tells the app's memory-pressure bus a warning at [level], as the platform
/// does, with talker's line for it kept off the console.
void _warn(ProviderContainer container, MemoryPressureLevel level) {
  final printing = debugPrint;
  debugPrint = (String? message, {int? wrapWidth}) {};
  try {
    container.read(memoryPressureBusProvider).emit(level);
  } finally {
    debugPrint = printing;
    talker.cleanHistory();
  }
}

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

/// A store over a database in memory, closed at the case's end: one that
/// several containers of a case share, so no two databases are open.
HomeSnapshotStore _sharedStore() {
  final db = AppDatabase.memory();
  addTearDown(db.close);
  return HomeSnapshotStore(db, runInWorker: inlineWorker);
}

/// homeCs's CloudStream plugin at [version], as a load registers it in the
/// runtime: its one provider, with a main page.
CloudStreamPluginSource _homePluginAt(String version) =>
    CloudStreamPluginSource(
      id: homeCs.plugin,
      name: 'HomePlugin',
      version: version,
      repositoryUrl: 'https://repo.home.test/plugins.json',
      filePath:
          '/data/support/extensions/cloudstream/a1b2c3d4e5/HomePlugin.cs3',
      providers: const [
        CloudStreamProviderInfo(name: 'Home Provider', hasMainPage: true),
      ],
    );

/// homeCs's plugin installed in [container]'s plugin store and registered in
/// its CloudStream runtime at 1.0.0, so the real view lists homeCs ready.
Future<void> _installHomePlugin(ProviderContainer container) async {
  await container
      .read(extensionPluginStoreProvider)
      .setInstalled(homeCs.plugin, version: '1.0.0', name: 'HomePlugin');
  container.read(cloudStreamRuntimeProvider).register(_homePluginAt('1.0.0'));
}

/// Pumps zero-time turns until [done], 100 at most, for the real view, whose
/// values its timers and drift's streams give a few turns on; then expects
/// [done], with [what] as the reason.
Future<void> _pumpUntil(
  WidgetTester tester,
  bool Function() done,
  String what,
) async {
  for (var turn = 0; turn < 100 && !done(); turn++) {
    await tester.pump(Duration.zero);
  }
  expect(done(), isTrue, reason: what);
}

void main() {
  feedTestMoving('leaving Home cancels its fetch and keeps what landed; '
      'coming back resumes it at onScreen where it stopped', (
    tester,
    at,
  ) async {
    final (:home, :sources, container: _, views: _) = await _showing(
      tester,
      homeCs,
    );
    expect(sources.calls, hasLength(1));
    final load = sources.calls.single;

    // Answers 0 and 1 land, 1 having left out a section of no title with an
    // address: [A*, B*, C*].
    sources
      ..answer(
        HomeAnswer(0, [liveSection('A', homeCs), liveSection('B', homeCs)]),
      )
      ..answer(
        HomeAnswer(1, [liveSection('C', homeCs)], skipped: const {'Hidden'}),
      );
    await settle(tester);
    final landed = [
      liveSection('A', homeCs),
      liveSection('B', homeCs),
      liveSection('C', homeCs),
    ];
    expect(home.shown.sections, landed);

    // Home left: the call's listener stops, then its scope is cancelled
    // (Ruling 3D-29(c)); what landed stays, and nothing more is asked.
    home.leave();
    expect(load.cancelled, isTrue, reason: 'its listener stopped');
    expect(load.scope.isCancelled, isTrue);
    await settle(tester);
    expect(home.shown.sections, landed);
    expect(home.shown.phase, HomeFeedPhase.loading);
    expect(sources.calls, hasLength(1));

    // Back: one call at onScreen from request 2, the keys of the answers
    // before it taken and their skipped name apart (Ruling 3D-33(a)).
    home.show();
    await settle(tester);
    expect(sources.calls, hasLength(2));
    final resumed = sources.calls.last;
    expect(resumed.priority, CallPriority.onScreen);
    expect(resumed.from, 2);
    expect(resumed.taken, {'A', 'B', 'C'});
    expect(resumed.skipped, {'Hidden'});

    // Its sections land in place, and its end with no failure keeps them
    // all, those landed before the cut among them (rule 3).
    resumed.answer(HomeAnswer(2, [liveSection('D', homeCs)]));
    await settle(tester);
    expect(home.shown.sections, [...landed, liveSection('D', homeCs)]);
    resumed
      ..answer(HomeAnswer(3, [liveSection('E', homeCs)]))
      ..close();
    await settle(tester);
    expect(
      home.shown,
      _loaded(homeCs, [
        ...landed,
        liveSection('D', homeCs),
        liveSection('E', homeCs),
      ]),
    );
    expect(sources.calls, hasLength(2));
  });

  feedTestMoving('a SkyStream load cut by leaving asks again whole at the '
      'return', (tester, at) async {
    final (:home, :sources, container: _, views: _) = await _showing(
      tester,
      alphaBase,
    );
    final load = sources.calls.single;

    // Home left before its one answer: cut.
    home.leave();
    expect(load.cancelled, isTrue);
    expect(load.scope.isCancelled, isTrue);
    await settle(tester);

    // Back: its one call asked again whole, at onScreen.
    home.show();
    await settle(tester);
    expect(sources.calls, hasLength(2));
    final again = sources.calls.last;
    expect(again.provider, alphaBase);
    expect(again.priority, CallPriority.onScreen);
    expect(again.from, 0);
    expect(again.taken, isEmpty);
    expect(again.skipped, isEmpty);
    again
      ..answer(
        HomeAnswer(0, [
          liveSection('A', alphaBase),
          liveSection('B', alphaBase),
        ]),
      )
      ..close();
    await settle(tester);
    expect(
      home.shown,
      _loaded(alphaBase, [
        liveSection('A', alphaBase),
        liveSection('B', alphaBase),
      ]),
    );
  });

  feedTestMoving('a CloudStream load cut by leaving asks again whole when its '
      'plugin was updated meanwhile', (tester, at) async {
    final (:home, :sources, :views, container: _) = await _showing(
      tester,
      homeCs,
    );
    final load = sources.calls.single;
    sources
      ..answer(HomeAnswer(0, [liveSection('A', homeCs)]))
      ..answer(
        HomeAnswer(1, [liveSection('B', homeCs)], skipped: const {'Hidden'}),
      );
    await settle(tester);
    home.leave();
    expect(load.cancelled, isTrue);
    expect(load.scope.isCancelled, isTrue);

    // The plugin updated while Home is hidden: its runtime registers its new
    // version, so the view's entry has a new registration (N9, as Ruling
    // 3D-28 amends it). Nothing is asked while Home is hidden.
    final updated = entryOf(homeCs, registration: '1.1.0');
    views.add(HomeProviders([updated]));
    await settle(tester);
    expect(sources.calls, hasLength(1));

    // Back: one call at onScreen, asked again whole, so no index or name of
    // the old version's walk carries over.
    home.show();
    await settle(tester);
    expect(sources.calls, hasLength(2));
    final again = sources.calls.last;
    expect(again.provider, updated);
    expect(again.priority, CallPriority.onScreen);
    expect(again.from, 0);
    expect(again.taken, isEmpty);
    expect(again.skipped, isEmpty);

    // It lands and ends: no second call for the new registration.
    await _answerAll(tester, sources, [
      liveSection('A', homeCs, 3),
      liveSection('B', homeCs, 3),
    ]);
    expect(sources.calls, hasLength(2));
    expect(home.shown.sections, [
      liveSection('A', homeCs, 3),
      liveSection('B', homeCs, 3),
    ]);
    expect(home.shown.phase, HomeFeedPhase.loaded);
  });

  feedTestMoving('a page covering Home leaves it: under TickerMode(enabled: '
      'false) the fetch is cut, and enabled again it resumes', (
    tester,
    at,
  ) async {
    final sources = FakeHomeSources();
    final views = homeViews();
    final container = homeContainer(
      preferences: await chosen(homeCs),
      sources: sources,
      providers: views.stream,
    );
    final controller = _controller();
    try {
      await tester.pumpWidget(_homeScreen(container, controller));
      views.add(const HomeProviders([homeCs]));
      await settle(tester);
      expect(sources.calls, hasLength(1));
      final load = sources.calls.single;
      sources.answer(HomeAnswer(0, [liveSection('A', homeCs)]));
      await settle(tester);

      // A View all pushed over Home, its transition complete: Flutter builds
      // Home's route with its tickers off, which pauses the Consumer's watch,
      // so the controller's listen to the feed goes inactive, and the fetch
      // is cut.
      await tester.pumpWidget(
        _homeScreen(container, controller, covered: true),
      );
      expect(load.cancelled, isTrue);
      expect(load.scope.isCancelled, isTrue);
      await settle(tester);
      expect(sources.calls, hasLength(1));

      // The page popped: Home's tickers on again, and the cut fetch resumes
      // at onScreen where it stopped.
      await tester.pumpWidget(_homeScreen(container, controller));
      await settle(tester);
      expect(sources.calls, hasLength(2));
      final resumed = sources.calls.last;
      expect(resumed.priority, CallPriority.onScreen);
      expect(resumed.from, 1);
      expect(resumed.taken, {'A'});
      expect(resumed.skipped, isEmpty);
    } finally {
      await tester.pumpWidget(const SizedBox());
    }
  });

  feedTestMoving('a tab switch leaves Home: the watcher removed cuts the '
      'fetch, and mounted again resumes it', (tester, at) async {
    final sources = FakeHomeSources();
    final views = homeViews();
    final container = homeContainer(
      preferences: await chosen(homeCs),
      sources: sources,
      providers: views.stream,
    );
    final controller = _controller();
    try {
      await tester.pumpWidget(_homeScreen(container, controller));
      views.add(const HomeProviders([homeCs]));
      await settle(tester);
      final load = sources.calls.single;
      sources.answer(HomeAnswer(0, [liveSection('A', homeCs)]));
      await settle(tester);

      // Another tab: the shell unmounts Home's branch, its Consumer with it,
      // and the fetch is cut.
      await tester.pumpWidget(_otherTab(container));
      expect(load.cancelled, isTrue);
      expect(load.scope.isCancelled, isTrue);
      await settle(tester);
      expect(sources.calls, hasLength(1));

      // Home's tab again: a new controller listens, and the cut fetch
      // resumes at onScreen where it stopped.
      await tester.pumpWidget(_homeScreen(container, controller));
      await settle(tester);
      expect(sources.calls, hasLength(2));
      final resumed = sources.calls.last;
      expect(resumed.priority, CallPriority.onScreen);
      expect(resumed.from, 1);
      expect(resumed.taken, {'A'});
      expect(resumed.skipped, isEmpty);
    } finally {
      await tester.pumpWidget(const SizedBox());
    }
  });

  feedTestMoving('a finished feed refreshes when Home comes back after 30 '
      'minutes, at onScreen, its sections staying until each new one lands', (
    tester,
    at,
  ) async {
    expect(kHomeFeedMaxAge, const Duration(minutes: 30));
    final (:home, :sources, container: _, views: _) = await _showing(
      tester,
      homeCs,
    );
    await _answerAll(tester, sources, [
      liveSection('A', homeCs),
      liveSection('B', homeCs),
    ]);
    final loaded = home.shown;
    expect(loaded.fetchedAt, ten);

    // Back at 10:29: not stale yet, so nothing is asked.
    home.leave();
    at(_past(29));
    home.show();
    await settle(tester);
    expect(sources.calls, hasLength(1));
    expect(home.shown, loaded);

    // Back at 10:31: a refresh at onScreen, what shows as it was.
    home.leave();
    at(_past(31));
    home.show();
    await settle(tester);
    expect(sources.calls, hasLength(2));
    final refresh = sources.calls.last;
    expect(refresh.priority, CallPriority.onScreen);
    expect(refresh.from, 0);
    expect(home.shown, loaded);

    // Each new section lands in place, the other staying until its own
    // lands; the end is fetched at 10:31.
    refresh.answer(HomeAnswer(0, [liveSection('A', homeCs, 3)]));
    await settle(tester);
    expect(home.shown.sections, [
      liveSection('A', homeCs, 3),
      liveSection('B', homeCs),
    ]);
    expect(home.shown.phase, HomeFeedPhase.loaded);
    refresh
      ..answer(HomeAnswer(1, [liveSection('B', homeCs, 3)]))
      ..close();
    await settle(tester);
    expect(
      home.shown,
      _loaded(homeCs, [
        liveSection('A', homeCs, 3),
        liveSection('B', homeCs, 3),
      ], at: _past(31)),
    );
  });

  feedTestMoving('the feed is stale at 30 minutes exactly: Home back at '
      '10:29:59 asks nothing, and at 10:30:00 it refreshes at onScreen', (
    tester,
    at,
  ) async {
    final (:home, :sources, container: _, views: _) = await _showing(
      tester,
      homeCs,
    );
    await _answerAll(tester, sources, [liveSection('A', homeCs)]);
    final loaded = home.shown;
    expect(loaded.fetchedAt, ten);

    // A second short of 30 minutes: not stale.
    home.leave();
    at(ten.add(const Duration(minutes: 29, seconds: 59)));
    home.show();
    await settle(tester);
    expect(sources.calls, hasLength(1), reason: '29:59 is not stale');
    expect(home.shown, loaded);

    // 30 minutes exactly: stale, a refresh at onScreen.
    home.leave();
    at(_past(30));
    home.show();
    await settle(tester);
    expect(sources.calls, hasLength(2), reason: '30:00 is stale');
    expect(sources.calls.last.priority, CallPriority.onScreen);
    expect(sources.calls.last.from, 0);
    await _answerAll(tester, sources, [liveSection('A', homeCs, 3)]);
    expect(home.shown.fetchedAt, _past(30));
  });

  feedTestMoving('refreshIfStale while Home is hidden asks nothing until Home '
      'is back, then refreshes at onScreen', (tester, at) async {
    final (:home, :sources, :container, views: _) = await _showing(
      tester,
      homeCs,
    );
    await _answerAll(tester, sources, [liveSection('A', homeCs)]);
    home.leave();

    // At 10:31 the feed is stale, but Home is hidden: nothing is asked.
    at(_past(31));
    container.read(homeFeedProvider.notifier).refreshIfStale();
    await settle(tester);
    expect(sources.calls, hasLength(1));

    // Back at 10:32: Home's own check runs it, once, at onScreen.
    at(_past(32));
    home.show();
    await settle(tester);
    expect(sources.calls, hasLength(2));
    expect(sources.calls.last.priority, CallPriority.onScreen);
    expect(sources.calls.last.from, 0);
    expect(home.shown.phase, HomeFeedPhase.loaded);
    await _answerAll(tester, sources, [liveSection('A', homeCs, 3)]);
    expect(home.shown.fetchedAt, _past(32));

    // Called while Home shows, as 3E calls it: nothing at 11:01, 29 minutes
    // on, and a refresh at onScreen at 11:03.
    final feed = container.read(homeFeedProvider.notifier);
    at(_past(61));
    feed.refreshIfStale();
    await settle(tester);
    expect(sources.calls, hasLength(2));
    at(_past(63));
    feed.refreshIfStale();
    await settle(tester);
    expect(sources.calls, hasLength(3));
    expect(sources.calls.last.priority, CallPriority.onScreen);
    expect(home.shown.phase, HomeFeedPhase.loaded);
  });

  feedTestMoving('a return to the foreground while Home shows runs the same '
      'check', (tester, at) async {
    try {
      final (:home, :sources, container: _, views: _) = await _showing(
        tester,
        homeCs,
      );
      await _answerAll(tester, sources, [liveSection('A', homeCs)]);

      // The app away at 10:20 and back at 10:29, Home showing: not stale,
      // so nothing is asked.
      at(_past(20));
      walk(tester, _toBackground);
      at(_past(29));
      walk(tester, _toForeground);
      await settle(tester);
      expect(sources.calls, hasLength(1));

      // Away again, and back at 10:31: a refresh at onScreen.
      walk(tester, _toBackground);
      at(_past(31));
      walk(tester, _toForeground);
      await settle(tester);
      expect(sources.calls, hasLength(2));
      expect(sources.calls.last.priority, CallPriority.onScreen);
      expect(sources.calls.last.from, 0);
      expect(home.shown.phase, HomeFeedPhase.loaded);
    } finally {
      _backToFront(tester);
    }
  });

  feedTestMoving('a return to the foreground while Home is hidden asks '
      "nothing; Home's return then refreshes once, at onScreen", (
    tester,
    at,
  ) async {
    try {
      final (:home, :sources, container: _, views: _) = await _showing(
        tester,
        homeCs,
      );
      await _answerAll(tester, sources, [liveSection('A', homeCs)]);
      home.leave();
      await settle(tester);

      // The app away, and back at 10:31 with Home hidden: the feed is
      // stale, but nothing is asked while Home is hidden (N4).
      walk(tester, _toBackground);
      at(_past(31));
      walk(tester, _toForeground);
      await settle(tester);
      expect(sources.calls, hasLength(1), reason: 'Home is hidden');

      // Home back: its own check refreshes, once, at onScreen.
      home.show();
      await settle(tester);
      expect(sources.calls, hasLength(2));
      expect(sources.calls.last.priority, CallPriority.onScreen);
      expect(sources.calls.last.from, 0);
      await _answerAll(tester, sources, [liveSection('A', homeCs, 3)]);
      expect(sources.calls, hasLength(2));
      expect(home.shown.fetchedAt, _past(31));
    } finally {
      _backToFront(tester);
    }
  });

  feedTestMoving('a refresh that fails with nothing landed changes nothing on '
      'screen', (tester, at) async {
    final (:home, :sources, container: _, views: _) = await _showing(
      tester,
      homeCs,
    );
    await _answerAll(tester, sources, [
      liveSection('A', homeCs),
      liveSection('B', homeCs),
    ]);
    final loaded = home.shown;

    // Back at 10:31: the refresh times out with nothing landed. The
    // sections, the phase and fetchedAt are as they were, and no state
    // follows.
    home.leave();
    at(_past(31));
    home.show();
    await settle(tester);
    expect(sources.calls, hasLength(2));
    final heard = home.states.length;
    sources.fail(ExtensionTimedOut(homeCs.plugin, const Duration(seconds: 30)));
    await settle(tester);
    expect(home.shown, loaded);
    expect(home.states, hasLength(heard));
  });

  feedTestMoving('a feed whose last load failed is not refreshed past 30 '
      'minutes: only a loaded feed goes stale, and the failure keeps its '
      'Retry', (tester, at) async {
    final (:home, :sources, :container, views: _) = await _showing(
      tester,
      homeCs,
    );
    await _answerAll(tester, sources, [liveSection('A', homeCs)]);

    // A Retry's load times out with nothing landed: failed, the first
    // load's sections and fetchedAt kept.
    container.read(homeFeedProvider.notifier).retry();
    await settle(tester);
    expect(sources.calls, hasLength(2));
    sources.fail(ExtensionTimedOut(homeCs.plugin, const Duration(seconds: 30)));
    await settle(tester);
    expect(home.shown.phase, HomeFeedPhase.failed);
    expect(home.shown.sections, [liveSection('A', homeCs)]);
    expect(home.shown.fetchedAt, ten);

    // Back at 10:31, past 30 minutes since that fetchedAt: nothing is asked
    // (3D-7's Deviation 5).
    home.leave();
    at(_past(31));
    home.show();
    await settle(tester);
    expect(sources.calls, hasLength(2), reason: 'a failed feed is not stale');
    expect(home.shown.phase, HomeFeedPhase.failed);
  });

  feedTestMoving('a refresh cut by leaving resumes through refreshIfStale at '
      'the return', (tester, at) async {
    final (:home, :sources, container: _, views: _) = await _showing(
      tester,
      homeCs,
    );
    await _answerAll(tester, sources, [
      liveSection('A', homeCs),
      liveSection('B', homeCs),
    ]);

    // A refresh at 10:31, cut after its answer 0: fetchedAt stays 10:00.
    home.leave();
    at(_past(31));
    home.show();
    await settle(tester);
    final refresh = sources.calls.last;
    refresh.answer(HomeAnswer(0, [liveSection('A', homeCs, 3)]));
    await settle(tester);
    home.leave();
    expect(refresh.cancelled, isTrue);
    expect(refresh.scope.isCancelled, isTrue);
    expect(home.shown.fetchedAt, ten);

    // Back at 10:35: still stale, so the cut refresh resumes at onScreen
    // from its request 1 (M11(b)).
    at(_past(35));
    home.show();
    await settle(tester);
    expect(sources.calls, hasLength(3));
    final resumed = sources.calls.last;
    expect(resumed.priority, CallPriority.onScreen);
    expect(resumed.from, 1);
    expect(resumed.taken, {'A'});
    expect(resumed.skipped, isEmpty);
    resumed
      ..answer(HomeAnswer(1, [liveSection('B', homeCs, 3)]))
      ..close();
    await settle(tester);
    expect(
      home.shown,
      _loaded(homeCs, [
        liveSection('A', homeCs, 3),
        liveSection('B', homeCs, 3),
      ], at: _past(35)),
    );
  });

  feedTestMoving('a critical warning drops an unwatched feed to nothing; its '
      'next watcher gets the snapshot, then live', (tester, at) async {
    final (:home, :sources, :container, :views) = await _showing(
      tester,
      homeCs,
    );
    // Its load's end saves its snapshot.
    await _answerAll(tester, sources, [
      liveSection('A', homeCs),
      liveSection('B', homeCs),
    ]);
    final feed = container.read(homeFeedProvider.notifier);
    expect(feed.debugHeldSections, 2);
    home.leave();
    await settle(tester);
    // Home hidden, the feed keeps the view active: Riverpod pauses the
    // view's stream only once nothing listens to it (Ruling 3D-37(a)).
    expect(views.isPaused, isFalse, reason: 'the feed keeps the view active');
    final heard = home.states.length;
    // The drop's order: its listeners are told HomeFeedDropped before its
    // disposers run, so the view is still active when they hear it.
    bool? viewPausedWhenTold;
    container.listen<HomeFeedState>(homeFeedProvider, (_, next) {
      if (next is HomeFeedDropped) viewPausedWhenTold = views.isPaused;
    }, weak: true);

    // The warning: HomeFeedDropped, holding no section, and its references
    // cleared; no build runs until a watcher returns (N8).
    _warn(container, MemoryPressureLevel.critical);
    expect(home.after(heard), [const HomeFeedDropped()]);
    expect(viewPausedWhenTold, isFalse, reason: 'told before its disposers');
    expect(feed.debugHeldSections, 0);
    await settle(tester);
    expect(home.after(heard), [const HomeFeedDropped()]);
    // Its disposers closed its subscription to the view: nothing keeps the
    // view active any more.
    expect(views.isPaused, isTrue, reason: 'nothing keeps the view active');

    // Its next watcher: restoring, the snapshot, then live.
    home.show();
    await settle(tester);
    expect(home.after(heard + 1), [
      HomeFeedShown(
        providerId: homeCs.id,
        name: 'Home Provider',
        phase: HomeFeedPhase.restoring,
      ),
      HomeFeedShown(
        providerId: homeCs.id,
        name: 'Home Provider',
        provider: homeCs,
        sections: [
          storedSection('A', homeCs, 2),
          storedSection('B', homeCs, 2),
        ],
        phase: HomeFeedPhase.loading,
        load: HomeLoad.quiet,
      ),
    ]);
    expect(sources.calls, hasLength(2));
    expect(sources.calls.last.priority, CallPriority.onScreen);
    expect(sources.calls.last.from, 0);
    sources.answer(HomeAnswer(0, [liveSection('A', homeCs, 3)]));
    await settle(tester);
    expect(home.shown.sections, [
      liveSection('A', homeCs, 3),
      storedSection('B', homeCs, 2),
    ]);
  });

  feedTestMoving('a critical warning while Home shows waits: the feed drops '
      'once Home is left', (tester, at) async {
    final (:home, :sources, :container, views: _) = await _showing(
      tester,
      homeCs,
    );
    await _answerAll(tester, sources, [liveSection('A', homeCs)]);
    final feed = container.read(homeFeedProvider.notifier);
    final heard = home.states.length;

    // Home shows: the warning drops nothing yet.
    _warn(container, MemoryPressureLevel.critical);
    await settle(tester);
    expect(home.states, hasLength(heard));
    expect(feed.debugHeldSections, 1);

    // Home left: the feed drops.
    home.leave();
    await settle(tester);
    expect(home.after(heard), [const HomeFeedDropped()]);
    expect(feed.debugHeldSections, 0);
  });

  feedTestMoving('a background warning keeps the feed', (tester, at) async {
    final (:home, :sources, :container, views: _) = await _showing(
      tester,
      homeCs,
    );
    await _answerAll(tester, sources, [liveSection('A', homeCs)]);
    final feed = container.read(homeFeedProvider.notifier);
    final loaded = home.shown;

    // A background trim, Home showing and then hidden: no sign the process
    // goes, so nothing drops.
    _warn(container, MemoryPressureLevel.background);
    home.leave();
    _warn(container, MemoryPressureLevel.background);
    await settle(tester);
    expect(home.state, loaded);
    expect(feed.debugHeldSections, 1);

    // Back: nothing is due, nothing asked, and the feed is as it was.
    home.show();
    await settle(tester);
    expect(sources.calls, hasLength(1));
    expect(home.state, loaded);
  });

  feedTestMoving('after a needed check clears, the feed asks again at '
      'onScreen', (tester, at) async {
    final checks = FakeHostChecks();
    final (:home, :sources, container: _, views: _) = await _showing(
      tester,
      homeCs,
      checks: checks,
    );
    sources.fail(ExtensionNeedsPerson(homeCs.plugin, 'site.test'));
    await settle(tester);
    expect(home.shown.phase, HomeFeedPhase.failed);
    expect(home.shown.check, checkWanted('site.test'));

    // Another host's check clears: nothing is asked.
    HostCheck cleared(String host) => HostCheck(
      host: host,
      state: HostCheckState.cleared,
      since: ten,
      metAt: ten,
      sources: const {'cs3:a1b2c3d4e5/HomePlugin/Home Provider'},
    );
    checks.checks.add(cleared('other.test'));
    checks.emit();
    await settle(tester);
    expect(sources.calls, hasLength(1));

    // site.test's check clears: a load at onScreen, the failure cleared.
    checks.checks.add(cleared('site.test'));
    checks.emit();
    await settle(tester);
    expect(sources.calls, hasLength(2));
    expect(sources.calls.last.priority, CallPriority.onScreen);
    expect(sources.calls.last.from, 0);
    expect(home.shown.phase, HomeFeedPhase.loading);
    expect(home.shown.failure, isNull);
    expect(home.shown.check, isNull);
  });

  feedTestMoving('a check that clears while Home is hidden asks nothing until '
      'Home is back', (tester, at) async {
    final checks = FakeHostChecks();
    final (:home, :sources, container: _, views: _) = await _showing(
      tester,
      homeCs,
      checks: checks,
    );
    sources.fail(ExtensionNeedsPerson(homeCs.plugin, 'site.test'));
    await settle(tester);
    final failed = home.shown;
    home.leave();

    // Cleared while Home is hidden: noted, nothing asked.
    checks.checks.add(
      HostCheck(
        host: 'site.test',
        state: HostCheckState.cleared,
        since: ten,
        metAt: ten,
      ),
    );
    checks.emit();
    await settle(tester);
    expect(sources.calls, hasLength(1));
    expect(home.shown, failed);

    // Back: one load at onScreen.
    home.show();
    await settle(tester);
    expect(sources.calls, hasLength(2));
    expect(sources.calls.last.priority, CallPriority.onScreen);
    expect(sources.calls.last.from, 0);
    expect(home.shown.phase, HomeFeedPhase.loading);
  });

  feedTestMoving('before the host checks are ready, each failure listens to a '
      'stream of its own, which forwards their changes from readiness on', (
    tester,
    at,
  ) async {
    final checks = FakeHostChecks(ready: false);
    final (:home, :sources, :container, views: _) = await _showing(
      tester,
      homeCs,
      checks: checks,
    );
    sources.fail(ExtensionNeedsPerson(homeCs.plugin, 'site.test'));
    await settle(tester);

    // A Retry fails the same way: the second failure listens to a stream of
    // its own, as each read of the checks' changes is before they're ready.
    container.read(homeFeedProvider.notifier).retry();
    await settle(tester);
    sources.fail(ExtensionNeedsPerson(homeCs.plugin, 'site.test'));
    await settle(tester);
    expect(home.shown.check, checkWanted('site.test'));

    // Ready: the stream reaches the checks' changes, and site.test's check
    // then clears: a load at onScreen.
    checks.makeReady();
    await settle(tester);
    checks.checks.add(
      HostCheck(
        host: 'site.test',
        state: HostCheckState.cleared,
        since: ten,
        metAt: ten,
      ),
    );
    checks.emit();
    await settle(tester);
    expect(sources.calls, hasLength(3));
    expect(sources.calls.last.priority, CallPriority.onScreen);
    expect(home.shown.phase, HomeFeedPhase.loading);
  });

  feedTestMoving("a check that clears before the feed's listen reaches it "
      'still counts: the feed reads the checks once after it listens', (
    tester,
    at,
  ) async {
    final checks = FakeHostChecks(ready: false);
    final (:home, :sources, container: _, views: _) = await _showing(
      tester,
      homeCs,
      checks: checks,
    );

    // While the load runs, before the checks are ready, its request meets
    // site.test's check, which clears; its change is heard by nobody, and
    // the checks become ready.
    checks.checks.add(
      HostCheck(
        host: 'site.test',
        state: HostCheckState.cleared,
        since: ten,
        metAt: ten,
      ),
    );
    checks
      ..emit()
      ..makeReady();
    await settle(tester);

    // The load fails for the check: the feed listens to the checks'
    // changes, and its one read after it finds the host cleared, so it asks
    // again at once.
    sources.fail(ExtensionNeedsPerson(homeCs.plugin, 'site.test'));
    await settle(tester);
    expect(sources.calls, hasLength(2));
    expect(sources.calls.last.priority, CallPriority.onScreen);
    expect(sources.calls.last.from, 0);
    expect(home.shown.phase, HomeFeedPhase.loading);
  });

  feedTestMoving('a new registration seen while Home is hidden refreshes at '
      'background at the return, or at onScreen when the feed is stale too', (
    tester,
    at,
  ) async {
    final store = _sharedStore();
    for (final (back, priority) in [
      (_past(10), CallPriority.background),
      (_past(40), CallPriority.onScreen),
    ]) {
      at(ten);
      final (:home, :sources, :views, container: _) = await _showing(
        tester,
        homeCs,
        snapshots: store,
      );
      // The last fetch ended at 10:00.
      await _answerAll(tester, sources, [liveSection('A', homeCs)]);
      home.leave();

      // A new registration while Home is hidden: nothing asked.
      final updated = entryOf(homeCs, registration: '1.1.0');
      views.add(HomeProviders([updated]));
      await settle(tester);
      expect(sources.calls, hasLength(1), reason: '$back');

      // Back: one refresh, of the new registration.
      at(back);
      home.show();
      await settle(tester);
      expect(sources.calls, hasLength(2), reason: '$back');
      final refresh = sources.calls.last;
      expect(refresh.provider, updated, reason: '$back');
      expect(refresh.priority, priority, reason: '$back');
      expect(refresh.from, 0, reason: '$back');
      expect(home.shown.phase, HomeFeedPhase.loaded, reason: '$back');

      // It ends, and no other call follows.
      await _answerAll(tester, sources, [liveSection('A', homeCs, 3)]);
      expect(sources.calls, hasLength(2), reason: '$back');
      home.leave();
    }
  });

  feedTestMoving('release drops the feed now, as the warning does, and its '
      'next read loads the snapshot', (tester, at) async {
    final (:home, :sources, :container, views: _) = await _showing(
      tester,
      homeCs,
    );
    await _answerAll(tester, sources, [
      liveSection('A', homeCs),
      liveSection('B', homeCs),
    ]);
    final feed = container.read(homeFeedProvider.notifier);
    home.leave();
    await settle(tester);
    final heard = home.states.length;

    // 3E's release while Home isn't shown: HomeFeedDropped first, its
    // references cleared, and no build.
    container.read(homeFeedProvider.notifier).release();
    expect(home.after(heard), [const HomeFeedDropped()]);
    expect(feed.debugHeldSections, 0);
    await settle(tester);
    expect(home.after(heard), [const HomeFeedDropped()]);

    // Its next read builds it again: restoring, then its snapshot, asking
    // nothing while Home is hidden.
    expect(
      container.read(homeFeedProvider),
      HomeFeedShown(
        providerId: homeCs.id,
        name: 'Home Provider',
        phase: HomeFeedPhase.restoring,
      ),
    );
    await settle(tester);
    expect(home.shown.sections, [
      storedSection('A', homeCs, 2),
      storedSection('B', homeCs, 2),
    ]);
    expect(sources.calls, hasLength(1));

    // Home back: the load, at onScreen.
    home.show();
    await settle(tester);
    expect(sources.calls, hasLength(2));
    expect(sources.calls.last.priority, CallPriority.onScreen);
    expect(home.shown.phase, HomeFeedPhase.loading);
  });

  feedTestMoving("a covered Home's live watcher sees the drop as "
      'HomeFeedDropped, never as HomeFeedIdle', (tester, at) async {
    final sources = FakeHomeSources();
    final views = homeViews();
    final container = homeContainer(
      preferences: await chosen(homeCs),
      sources: sources,
      providers: views.stream,
    );
    final controller = _controller();
    try {
      await tester.pumpWidget(_homeScreen(container, controller));
      final told = container.read(controller);
      views.add(const HomeProviders([homeCs]));
      await settle(tester);
      await _answerAll(tester, sources, [
        liveSection('A', homeCs),
        liveSection('B', homeCs),
      ]);
      expect(
        told.last,
        _loaded(homeCs, [liveSection('A', homeCs), liveSection('B', homeCs)]),
      );

      // A title page covers Home: its controller stays alive, its listen to
      // the feed inactive but still told. The warning: told
      // HomeFeedDropped, and no build follows.
      await tester.pumpWidget(
        _homeScreen(container, controller, covered: true),
      );
      await settle(tester);
      final heard = told.length;
      _warn(container, MemoryPressureLevel.critical);
      expect(told.sublist(heard), [const HomeFeedDropped()]);
      await settle(tester);
      expect(told.sublist(heard), [const HomeFeedDropped()]);

      // The page popped: told restoring, the snapshot, then live.
      await tester.pumpWidget(_homeScreen(container, controller));
      await settle(tester);
      expect(told.sublist(heard + 1), [
        HomeFeedShown(
          providerId: homeCs.id,
          name: 'Home Provider',
          phase: HomeFeedPhase.restoring,
        ),
        HomeFeedShown(
          providerId: homeCs.id,
          name: 'Home Provider',
          provider: homeCs,
          sections: [
            storedSection('A', homeCs, 2),
            storedSection('B', homeCs, 2),
          ],
          phase: HomeFeedPhase.loading,
          load: HomeLoad.quiet,
        ),
      ]);
      expect(sources.calls, hasLength(2));
      sources.answer(HomeAnswer(0, [liveSection('A', homeCs, 3)]));
      await settle(tester);
      expect((told.last as HomeFeedShown).sections, [
        liveSection('A', homeCs, 3),
        storedSection('B', homeCs, 2),
      ]);
      expect(told.whereType<HomeFeedIdle>(), isEmpty);
    } finally {
      await tester.pumpWidget(const SizedBox());
    }
  });

  // Ruling 3G-119 (the final review's lens A, Q1): the covered screen's
  // rebuild after a drop builds the feed again with no listener coming or
  // going, so Riverpod would bring no onResume at the pop. PressureDrop's
  // priming arms it: the pop asks the load.
  feedTestMoving('a drop under a covering page, then a covered rebuild: the '
      'feed built again under the page reads its snapshot and asks nothing '
      'there, and the pop asks the load', (tester, at) async {
    final sources = FakeHomeSources();
    final views = homeViews();
    final container = homeContainer(
      preferences: await chosen(homeCs),
      sources: sources,
      providers: views.stream,
    );
    final controller = _controller();
    try {
      await tester.pumpWidget(_homeScreen(container, controller));
      final told = container.read(controller);
      views.add(const HomeProviders([homeCs]));
      await settle(tester);
      await _answerAll(tester, sources, [
        liveSection('A', homeCs),
        liveSection('B', homeCs),
      ]);
      await tester.pumpWidget(
        _homeScreen(container, controller, covered: true),
      );
      await settle(tester);
      final heard = told.length;
      _warn(container, MemoryPressureLevel.critical);
      await settle(tester);
      expect(told.sublist(heard), [const HomeFeedDropped()]);

      // The covered screen builds again (a rotation, a resize, a locale
      // change): a new Consumer under the same cover, whose watch builds the
      // feed again while nothing watches it. It reads its snapshot, and
      // asks nothing under the page.
      await tester.pumpWidget(
        _homeScreen(container, controller, covered: true),
      );
      await settle(tester);
      expect(
        [
          for (final state in told.sublist(heard + 1))
            (state as HomeFeedShown).phase,
        ],
        [HomeFeedPhase.restoring, HomeFeedPhase.waiting],
        reason: 'built again under the page: its snapshot, then waiting',
      );
      expect(sources.calls, hasLength(1), reason: 'nothing asked under it');

      // The page pops: the load is asked, at onScreen.
      await tester.pumpWidget(_homeScreen(container, controller));
      await settle(tester);
      expect(sources.calls, hasLength(2), reason: 'the load, at the pop');
      expect(sources.calls.last.priority, CallPriority.onScreen);
      expect((told.last as HomeFeedShown).phase, HomeFeedPhase.loading);
      expect((told.last as HomeFeedShown).sections, [
        storedSection('A', homeCs, 2),
        storedSection('B', homeCs, 2),
      ]);
    } finally {
      await tester.pumpWidget(const SizedBox());
    }
  });

  feedTestMoving('a registration refresh cut by leaving, with the feed not '
      'stale, resumes at background at the return', (tester, at) async {
    final (:home, :sources, :views, container: _) = await _showing(
      tester,
      homeCs,
    );
    await _answerAll(tester, sources, [
      liveSection('A', homeCs),
      liveSection('B', homeCs),
    ]);

    // At 10:05 the plugin's runtime registers its new version: a refresh at
    // background, cut by leaving after its answer 0.
    at(_past(5));
    final updated = entryOf(homeCs, registration: '1.1.0');
    views.add(HomeProviders([updated]));
    await settle(tester);
    expect(sources.calls, hasLength(2));
    final refresh = sources.calls.last;
    expect(refresh.priority, CallPriority.background);
    refresh.answer(HomeAnswer(0, [liveSection('A', homeCs, 3)]));
    await settle(tester);
    home.leave();
    expect(refresh.cancelled, isTrue);
    expect(refresh.scope.isCancelled, isTrue);

    // Back at 10:10, the feed not stale: the cut refresh resumes at
    // background where it stopped (Ruling 3D-35(d)).
    at(_past(10));
    home.show();
    await settle(tester);
    expect(sources.calls, hasLength(3));
    final resumed = sources.calls.last;
    expect(resumed.provider, updated);
    expect(resumed.priority, CallPriority.background);
    expect(resumed.from, 1);
    expect(resumed.taken, {'A'});
    expect(resumed.skipped, isEmpty);
    resumed
      ..answer(HomeAnswer(1, [liveSection('B', homeCs, 3)]))
      ..close();
    await settle(tester);
    expect(
      home.shown,
      _loaded(updated, [
        liveSection('A', homeCs, 3),
        liveSection('B', homeCs, 3),
      ], at: _past(10)),
    );
    expect(sources.calls, hasLength(3));
  });

  feedTestMoving('a load cut by a cancel the feed did not ask for stays '
      "loading, and Home's return resumes it at onScreen where it stopped", (
    tester,
    at,
  ) async {
    final (:home, :sources, container: _, views: _) = await _showing(
      tester,
      homeCs,
    );
    sources
      ..answer(HomeAnswer(0, [liveSection('A', homeCs)]))
      ..fail(ExtensionCancelled(homeCs.plugin));
    await settle(tester);
    expect(home.shown.phase, HomeFeedPhase.loading);
    expect(sources.calls, hasLength(1));

    // Left, then back: the cut load resumes at onScreen where it stopped,
    // whatever cut it (Ruling 3D-33(b)).
    home.leave();
    await settle(tester);
    home.show();
    await settle(tester);
    expect(sources.calls, hasLength(2));
    final resumed = sources.calls.last;
    expect(resumed.priority, CallPriority.onScreen);
    expect(resumed.from, 1);
    expect(resumed.taken, {'A'});
    expect(resumed.skipped, isEmpty);
  });

  feedTest("a start's own load over saved rows, left while it says nothing "
      'yet, says nothing at the return either, for two seconds', (
    tester,
  ) async {
    final sources = FakeHomeSources();
    final views = homeViews();
    final container = homeContainer(
      preferences: await chosen(homeCs),
      sources: sources,
      providers: views.stream,
    );
    await tester.runAsync(
      () => container
          .read(homeSnapshotStoreProvider)
          .save(snapshotOf(homeCs, [storedSection('A', homeCs)])),
    );
    final home = _Home(container)..show();
    views.add(const HomeProviders([homeCs]));
    await settle(tester);
    expect(home.shown.load, HomeLoad.quiet);

    home.leave();
    final left = home.states.length;
    await tester.pump(kHomeQuietLoad * 2);
    expect(home.after(left), isEmpty, reason: 'nothing runs while it is away');
    home.show();
    await settle(tester);
    expect(sources.calls, hasLength(2));
    expect(home.shown.load, HomeLoad.quiet);
    await tester.pump(kHomeQuietLoad);
    expect(home.shown.load, HomeLoad.shown);
  });

  feedTestMoving('Home left mid-load twice: the second return resumes where '
      'the resumed walk stopped, as a whole walk would', (tester, at) async {
    final (:home, :sources, container: _, views: _) = await _showing(
      tester,
      homeCs,
    );
    // Requests 0, 1 and 2 give K0, K1 and K2. The first walk hears 0 and 2,
    // and Home is left: cut.
    final load = sources.calls.single;
    sources
      ..answer(HomeAnswer(0, [liveSection('K0', homeCs)]))
      ..answer(HomeAnswer(2, [liveSection('K2', homeCs)]));
    await settle(tester);
    home.leave();
    expect(load.cancelled, isTrue);
    expect(load.scope.isCancelled, isTrue);
    await settle(tester);

    // Back: resumed from request 1, K0 taken. It hears 1, and Home is left
    // again before it ends: [K0*, K1*, K2], K2 shown from the first walk.
    home.show();
    await settle(tester);
    expect(sources.calls, hasLength(2));
    final first = sources.calls.last;
    expect(first.from, 1);
    expect(first.taken, {'K0'});
    first.answer(HomeAnswer(1, [liveSection('K1', homeCs)]));
    await settle(tester);
    expect(home.shown.sections, [
      liveSection('K0', homeCs),
      liveSection('K1', homeCs),
      liveSection('K2', homeCs),
    ]);
    home.leave();
    expect(first.cancelled, isTrue);
    expect(first.scope.isCancelled, isTrue);
    await settle(tester);

    // Back again: from request 2, K0 and K1 taken, as a whole walk would
    // ask; request 2, answered by the first walk alone, is asked again
    // (Ruling 3D-34(b)).
    home.show();
    await settle(tester);
    expect(sources.calls, hasLength(3));
    final second = sources.calls.last;
    expect(second.priority, CallPriority.onScreen);
    expect(second.from, 2);
    expect(second.taken, {'K0', 'K1'});
    expect(second.skipped, isEmpty);

    // It gives K2 and ends: the whole walk's list.
    second
      ..answer(HomeAnswer(2, [liveSection('K2', homeCs, 3)]))
      ..close();
    await settle(tester);
    expect(
      home.shown,
      _loaded(homeCs, [
        liveSection('K0', homeCs),
        liveSection('K1', homeCs),
        liveSection('K2', homeCs, 3),
      ]),
    );
  });

  // Ruling 3D-37(a): over the real view, which the feed keeps active while it
  // lives, a plugin's new registration reaches the feed while Home is hidden,
  // and Home's return decides within its own microtask.
  feedTestMoving('over the real view, a plugin registered anew while Home is '
      'hidden reaches the hidden feed, and the return refreshes a loaded feed '
      'at background within its microtask', (tester, at) async {
    final sources = FakeHomeSources();
    final (:container, statements: _) = realViewContainer(
      preferences: await chosen(homeCs),
      dataReady: Future<void>.value(),
      sources: sources,
    );
    await _installHomePlugin(container);
    final home = _Home(container)..show();
    await _pumpUntil(
      tester,
      () => sources.calls.isNotEmpty,
      'the real view resolves the choice ready, and the load is asked',
    );
    await _answerAll(tester, sources, [liveSection('A', homeCs)]);
    expect(home.shown.phase, HomeFeedPhase.loaded);
    home.leave();
    await settle(tester);

    // The plugin's new version, registered while Home is hidden: the view,
    // kept active, gives it, and the hidden feed notes it, asking nothing.
    container.read(cloudStreamRuntimeProvider).register(_homePluginAt('1.1.0'));
    await _pumpUntil(
      tester,
      () => home.shown.provider?.registration == '1.1.0',
      'the hidden feed hears the new registration',
    );
    expect(sources.calls, hasLength(1));

    // Back: within the return's microtask, with no timer let run, one
    // refresh at background, of the new registration.
    home.show();
    await tester.pump();
    expect(sources.calls, hasLength(2));
    final refresh = sources.calls.last;
    expect(refresh.priority, CallPriority.background);
    expect(refresh.provider.registration, '1.1.0');
    expect(refresh.from, 0);

    // It lands and ends, and nothing more is asked.
    await _answerAll(tester, sources, [liveSection('A', homeCs, 3)]);
    await settle(tester);
    expect(sources.calls, hasLength(2));
    expect(home.shown.provider?.registration, '1.1.0');
    expect(home.shown.phase, HomeFeedPhase.loaded);
  });

  feedTestMoving('over the real view, a load cut by leaving, its plugin '
      'registered anew while Home is hidden, asks again whole at onScreen '
      "within the return's microtask, and nothing more", (tester, at) async {
    final sources = FakeHomeSources();
    final (:container, statements: _) = realViewContainer(
      preferences: await chosen(homeCs),
      dataReady: Future<void>.value(),
      sources: sources,
    );
    await _installHomePlugin(container);
    final home = _Home(container)..show();
    await _pumpUntil(
      tester,
      () => sources.calls.isNotEmpty,
      'the real view resolves the choice ready, and the load is asked',
    );
    final load = sources.calls.single;
    sources
      ..answer(HomeAnswer(0, [liveSection('A', homeCs)]))
      ..answer(
        HomeAnswer(1, [liveSection('B', homeCs)], skipped: const {'Hidden'}),
      );
    await settle(tester);
    home.leave();
    expect(load.cancelled, isTrue);
    expect(load.scope.isCancelled, isTrue);

    // Registered anew while Home is hidden: heard, noted, nothing asked.
    container.read(cloudStreamRuntimeProvider).register(_homePluginAt('1.1.0'));
    await _pumpUntil(
      tester,
      () => home.shown.provider?.registration == '1.1.0',
      'the hidden feed hears the new registration',
    );
    expect(sources.calls, hasLength(1));

    // Back: within the return's microtask, one call at onScreen asking whole
    // (N9).
    home.show();
    await tester.pump();
    expect(sources.calls, hasLength(2));
    final again = sources.calls.last;
    expect(again.priority, CallPriority.onScreen);
    expect(again.provider.registration, '1.1.0');
    expect(again.from, 0);
    expect(again.taken, isEmpty);
    expect(again.skipped, isEmpty);

    // It lands and ends: no second call.
    await _answerAll(tester, sources, [
      liveSection('A', homeCs, 3),
      liveSection('B', homeCs, 3),
    ]);
    await settle(tester);
    expect(sources.calls, hasLength(2));
    expect(home.shown.sections, [
      liveSection('A', homeCs, 3),
      liveSection('B', homeCs, 3),
    ]);
  });

  feedTestMoving("a momentary read of the hidden feed asks nothing; Home's "
      'return resumes its cut load', (tester, at) async {
    final (:home, :sources, :container, views: _) = await _showing(
      tester,
      homeCs,
    );
    sources.answer(HomeAnswer(0, [liveSection('A', homeCs)]));
    await settle(tester);
    // Home left: the load's listener stops, then its scope is cancelled.
    home.leave();
    expect(sources.calls.single.cancelled, isTrue, reason: 'listener stopped');
    expect(sources.calls.single.scope.isCancelled, isTrue);

    // Reads while Home is hidden: each listens and stops within the call, so
    // the feed is resumed and cancelled at once, and nothing is asked.
    container.read(homeFeedProvider);
    container.read(homeFeedProvider.notifier).refreshIfStale();
    await settle(tester);
    expect(sources.calls, hasLength(1));

    // Home back: one call, the cut load resumed at onScreen.
    home.show();
    await settle(tester);
    expect(sources.calls, hasLength(2));
    final resumed = sources.calls.last;
    expect(resumed.priority, CallPriority.onScreen);
    expect(resumed.from, 1);
    expect(resumed.taken, {'A'});
    expect(resumed.skipped, isEmpty);
  });

  feedTestMoving("a view value landing in the return's own turn is noted, and "
      'the return decides: one refresh at onScreen for a stale feed, of the '
      'new registration', (tester, at) async {
    final (:home, :sources, :views, container: _) = await _showing(
      tester,
      homeCs,
    );
    await _answerAll(tester, sources, [liveSection('A', homeCs)]);
    home.leave();
    at(_past(40));

    // The plugin's new registration and Home's return in one turn: the view's
    // value lands after the return begins and before it decides.
    final updated = entryOf(homeCs, registration: '1.1.0');
    views.add(HomeProviders([updated]));
    home.show();
    await settle(tester);
    expect(sources.calls, hasLength(2));
    expect(sources.calls.last.provider, updated);
    expect(sources.calls.last.priority, CallPriority.onScreen);

    // It ends, and no other call follows.
    await _answerAll(tester, sources, [liveSection('A', homeCs, 3)]);
    expect(sources.calls, hasLength(2));
  });
}
