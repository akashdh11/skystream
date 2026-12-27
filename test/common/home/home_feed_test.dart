// Plan 3D (Task 3D-6a; Rulings 3D-14 and 3D-15, with 3D-9 and 3D-20; I2 to
// I5, M11, N3, N5 and N9; Rulings 3D-31's and 3D-33's skipped names): Home's
// feed, its states and its merge. No choice, or None, shows nothing; a chosen
// provider shows its snapshot first, once the data layer is ready, then each
// live section in its place, never past 24 sections; a failure says why and
// keeps what shows; a provider that has gone is not available, and named;
// each of the view's transitions does what Ruling 3D-14's table says.
//
// - Each case is a testWidgets, the clock fixed at 2026-11-26 10:00.
// - The feed runs over homeContainer: FakeHomeSources, FakeHostChecks,
//   FakePluginRows, the real snapshot store over a database in memory (a
//   fake one where a case counts its reads or makes them fail), and a
//   Home-providers view the case gives through a stream. The data layer's
//   case runs over realViewContainer: the real view and searchable view, on
//   a database that counts what reaches it.
// - In a case's comments, a section marked * landed in this fetch: live.
//
// Every package, plugin, provider, title and address is made up.
@Timeout(Duration(seconds: 60))
library;

import 'dart:async';
import 'dart:typed_data' show Uint8List;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show ExtensionSystem;
import 'package:sky_data/sky_data.dart'
    show
        ExtensionPluginRecord,
        HomeSnapshot,
        HomeSnapshotStore,
        PrefKeys,
        Preferences;
import 'package:sky_extensions/sky_extensions.dart'
    show
        CallPriority,
        CallScope,
        ExtensionCancelled,
        ExtensionFailed,
        ExtensionFailure,
        ExtensionNeedsPerson,
        ExtensionNetworkFailed,
        ExtensionTimedOut;
import 'package:skystream/common/data/data_providers.dart'
    show appDatabaseProvider, dataReadyProvider, homeSnapshotStoreProvider;
import 'package:skystream/common/extensions/failure_reason.dart';
import 'package:skystream/common/extensions/host_checks.dart'
    show HostCheck, HostCheckState, checkSourceOfProvider;
import 'package:skystream/common/extensions/searchable_providers.dart'
    show SearchableState;
import 'package:skystream/common/home/home_check.dart';
import 'package:skystream/common/home/home_choice.dart';
import 'package:skystream/common/home/home_feed.dart';
import 'package:skystream/common/home/home_providers.dart';
import 'package:skystream/common/home/home_sources.dart';
import 'package:skystream/common/home/section_paging.dart';

import '../../app/support/test_preferences.dart';
import 'support/feed_helpers.dart';
import 'support/home_fakes.dart';

/// Saves [sections] as [provider]'s snapshot in the container's store.
Future<void> _store(
  ProviderContainer container,
  HomeProvider provider,
  List<HomeSection> sections,
) async {
  final saved = await container
      .read(homeSnapshotStoreProvider)
      .save(snapshotOf(provider, sections));
  expect(saved, isTrue, reason: 'the snapshot was stored');
}

/// A snapshot store in memory, for the cases that count its reads or make
/// them fail: [read] gives [stored]'s snapshot, or throws [readFailure].
final class _Snapshots extends Fake implements HomeSnapshotStore {
  final stored = <String, HomeSnapshot>{};

  /// What each read throws, when set.
  Object? readFailure;

  /// While set, each read waits for it before it answers.
  Completer<void>? hold;

  /// The provider of each read, in order.
  final reads = <String>[];

  @override
  Future<HomeSnapshot?> read(String providerId) async {
    reads.add(providerId);
    if (hold case final hold?) await hold.future;
    if (readFailure case final failure?) throw failure;
    return stored[providerId];
  }
}

/// A snapshot store in memory whose every read waits for a hold of its own
/// ([holds], in the order the reads came), then gives [stored]'s snapshot.
final class _QueuedSnapshots extends Fake implements HomeSnapshotStore {
  final stored = <String, HomeSnapshot>{};

  /// Each read's hold, in order.
  final holds = <Completer<void>>[];

  @override
  Future<HomeSnapshot?> read(String providerId) async {
    final hold = Completer<void>();
    holds.add(hold);
    await hold.future;
    return stored[providerId];
  }
}

/// Home's sources whose [sections] throws [error] at the call while it is
/// set, as a seam does at a caller's mistake, and as the app's did for a
/// runtime it couldn't read (the final review's M1), each throw counted in
/// [thrown]; else [inner]'s. Each call, thrown or not, is noted in [asked].
final class _ThrowingAtCall implements HomeSources {
  final inner = FakeHomeSources();

  /// What each [sections] call throws at the call, while set.
  Object? error;

  /// How many [sections] calls threw.
  var thrown = 0;

  /// The registration and the priority of each [sections] call, in order.
  final asked = <(String?, CallPriority)>[];

  @override
  Stream<HomeAnswer> sections(
    HomeProvider provider, {
    required CallScope scope,
    required CallPriority priority,
    int from = 0,
    Set<String> taken = const {},
    Set<String> skipped = const {},
  }) {
    asked.add((provider.registration, priority));
    if (error case final error?) {
      thrown++;
      throw error;
    }
    return inner.sections(
      provider,
      scope: scope,
      priority: priority,
      from: from,
      taken: taken,
      skipped: skipped,
    );
  }

  @override
  Future<HomeSectionPage?> section(
    HomeProvider provider,
    String key, {
    int page = 1,
    int? request,
    required CallScope scope,
    CallPriority priority = CallPriority.onScreen,
  }) => inner.section(
    provider,
    key,
    page: page,
    request: request,
    scope: scope,
    priority: priority,
  );
}

void main() {
  feedTest('no choice is idle, and None is idle showing nothing; neither '
      'reads nor asks anything', (tester) async {
    final sources = FakeHomeSources();
    final snapshots = _Snapshots();
    final plugins = FakePluginRows();
    var viewRead = false;
    final views = StreamController<HomeProviders>(
      onListen: () => viewRead = true,
    );
    addTearDown(() => unawaited(views.close()));
    final container = homeContainer(
      preferences: await testPreferences(),
      sources: sources,
      snapshots: snapshots,
      plugins: plugins,
      providers: views.stream,
    );
    final states = listenToFeed(container);
    await settle(tester);
    expect(states, [const HomeFeedIdle()]);

    await container.read(homeChoiceProvider.notifier).chooseNothing();
    await settle(tester);
    expect(states, [const HomeFeedIdle(), const HomeFeedIdle(nothing: true)]);

    expect(snapshots.reads, isEmpty, reason: 'no snapshot is read');
    expect(plugins.reads, isEmpty, reason: 'no plugin row is read');
    expect(viewRead, isFalse, reason: 'the view is not read');
    expect(sources.calls, isEmpty, reason: 'nothing is asked');
  });

  feedTest('nothing is read before the data layer is ready', (tester) async {
    final ready = Completer<void>();
    final (:container, :statements) = realViewContainer(
      preferences: await chosen(alphaBase),
      dataReady: ready.future,
    );
    final states = listenToFeed(container);
    await settle(tester);
    expect(states, [
      HomeFeedShown(
        providerId: alphaBase.id,
        name: 'dev.skystream.home.alpha',
        phase: HomeFeedPhase.restoring,
      ),
    ]);
    expect(statements.opens, 0, reason: 'the database is not even opened');
    expect(
      statements.statements,
      isEmpty,
      reason: 'no plugin-row read, no snapshot read, no retainPlugins',
    );

    ready.complete();
    await settle(tester);
    bool reads(String statement, String table) =>
        statement.startsWith('SELECT') && statement.contains('"$table"');
    expect(
      statements.statements.where((s) => reads(s, 'home_snapshots')),
      hasLength(1),
      reason: 'the snapshot is read once',
    );
    expect(
      statements.statements.where((s) => reads(s, 'extension_plugins')),
      isNotEmpty,
      reason: 'the plugin rows are read',
    );
    // Nothing is installed: the real view has no entry for the choice.
    expect(
      container.read(homeFeedProvider),
      HomeFeedUnavailable(
        providerId: alphaBase.id,
        name: 'dev.skystream.home.alpha',
      ),
    );
  });

  feedTest('while the data layer fails the feed stays restoring, and '
      "start-up's Retry restores it", (tester) async {
    var failing = true;
    final snapshots = _Snapshots()
      ..stored[homeCs.id] = snapshotOf(homeCs, [storedSection('A', homeCs)]);
    final container = homeContainer(
      preferences: await chosen(homeCs),
      snapshots: snapshots,
      overrides: [
        dataReadyProvider.overrideWith((ref) async {
          if (failing) throw StateError('the storage failed');
        }),
      ],
    );
    final states = listenToFeed(container);
    await settle(tester);
    expect(container.read(dataReadyProvider).hasError, isTrue);
    expect(states, [
      HomeFeedShown(
        providerId: homeCs.id,
        name: 'Home Provider',
        phase: HomeFeedPhase.restoring,
      ),
    ]);
    expect(snapshots.reads, isEmpty, reason: 'nothing is read');

    // Start-up's Retry invalidates the data layer, which now completes.
    failing = false;
    container.invalidate(dataReadyProvider);
    await settle(tester);
    expect(snapshots.reads, [homeCs.id]);
    expect(
      container.read(homeFeedProvider),
      HomeFeedShown(
        providerId: homeCs.id,
        name: 'Home Provider',
        sections: [storedSection('A', homeCs)],
        phase: HomeFeedPhase.waiting,
      ),
    );
  });

  feedTest('a chosen provider shows its snapshot first, then each live '
      'section in its place', (tester) async {
    final sources = FakeHomeSources();
    final views = homeViews();
    final container = homeContainer(
      preferences: await chosen(homeCs),
      sources: sources,
      providers: views.stream,
    );
    final snapshot = [
      storedSection('A', homeCs),
      storedSection('B', homeCs),
      storedSection('C', homeCs),
    ];
    await _store(container, homeCs, snapshot);
    final states = listenToFeed(container);
    await settle(tester);
    expect(states, [
      HomeFeedShown(
        providerId: homeCs.id,
        name: 'Home Provider',
        phase: HomeFeedPhase.restoring,
      ),
      HomeFeedShown(
        providerId: homeCs.id,
        name: 'Home Provider',
        sections: snapshot,
        phase: HomeFeedPhase.waiting,
      ),
    ]);

    // A view with no ready entry for the choice: still waiting.
    views.add(HomeProviders([pendingOf(homeCs)]));
    await settle(tester);
    expect(sources.calls, isEmpty);
    expect(shownIn(container).phase, HomeFeedPhase.waiting);

    // Ready: one call, at onScreen.
    views.add(const HomeProviders([homeCs]));
    await settle(tester);
    expect(sources.calls, hasLength(1));
    final call = sources.calls.single;
    expect(call.provider, homeCs);
    expect(call.priority, CallPriority.onScreen);
    expect(call.from, 0);
    expect(call.taken, isEmpty);
    expect(
      shownIn(container),
      HomeFeedShown(
        providerId: homeCs.id,
        name: 'Home Provider',
        provider: homeCs,
        sections: snapshot,
        phase: HomeFeedPhase.loading,
        load: HomeLoad.quiet,
      ),
    );

    // [A*, B, C]
    sources.answer(HomeAnswer(0, [liveSection('A', homeCs)]));
    await settle(tester);
    expect(shownIn(container).sections, [
      liveSection('A', homeCs),
      storedSection('B', homeCs),
      storedSection('C', homeCs),
    ]);
    // [A*, B, C*]
    sources.answer(HomeAnswer(1, [liveSection('C', homeCs)]));
    await settle(tester);
    expect(shownIn(container).sections, [
      liveSection('A', homeCs),
      storedSection('B', homeCs),
      liveSection('C', homeCs),
    ]);
    // [A*, B, C*, D*]
    sources.answer(HomeAnswer(2, [liveSection('D', homeCs)]));
    await settle(tester);
    expect(shownIn(container).sections, [
      liveSection('A', homeCs),
      storedSection('B', homeCs),
      liveSection('C', homeCs),
      liveSection('D', homeCs),
    ]);
    expect(shownIn(container).phase, HomeFeedPhase.loading);

    // The end, with no failure: [A*, C*, D*].
    sources.close();
    await settle(tester);
    expect(
      shownIn(container),
      HomeFeedShown(
        providerId: homeCs.id,
        name: 'Home Provider',
        provider: homeCs,
        sections: [
          liveSection('A', homeCs),
          liveSection('C', homeCs),
          liveSection('D', homeCs),
        ],
        phase: HomeFeedPhase.loaded,
        fetchedAt: ten,
      ),
    );
  });

  feedTest('the load never starts before the snapshot has been read, though '
      'the view is ready first', (tester) async {
    final sources = FakeHomeSources();
    final views = homeViews();
    final held = Completer<void>();
    final snapshots = _Snapshots()
      ..hold = held
      ..stored[homeCs.id] = snapshotOf(homeCs, [storedSection('A', homeCs)]);
    final container = homeContainer(
      preferences: await chosen(homeCs),
      sources: sources,
      snapshots: snapshots,
      providers: views.stream,
    );
    listenToFeed(container);
    views.add(const HomeProviders([homeCs]));
    await settle(tester);
    expect(snapshots.reads, [homeCs.id]);
    expect(sources.calls, isEmpty, reason: 'the snapshot is still being read');
    expect(shownIn(container).phase, HomeFeedPhase.restoring);

    held.complete();
    await settle(tester);
    expect(sources.calls, hasLength(1));
    expect(
      shownIn(container),
      HomeFeedShown(
        providerId: homeCs.id,
        name: 'Home Provider',
        provider: homeCs,
        sections: [storedSection('A', homeCs)],
        phase: HomeFeedPhase.loading,
        load: HomeLoad.quiet,
      ),
    );
  });

  feedTest("before the view's first value, and while the chosen plugin is "
      'pending, the feed waits with its snapshot and never reads as not '
      'available', (tester) async {
    final sources = FakeHomeSources();
    final views = homeViews();
    final container = homeContainer(
      preferences: await chosen(alphaSub, name: 'Alpha One'),
      sources: sources,
      providers: views.stream,
    );
    final snapshot = [
      storedSection('A', alphaSub),
      storedSection('B', alphaSub),
    ];
    await _store(container, alphaSub, snapshot);
    final states = listenToFeed(container);
    final waiting = HomeFeedShown(
      providerId: alphaSub.id,
      name: 'Alpha One',
      sections: snapshot,
      phase: HomeFeedPhase.waiting,
    );

    // No view yet.
    await settle(tester);
    expect(container.read(homeFeedProvider), waiting);
    // A view whose plugin-wide entry for the choice is pending.
    views.add(HomeProviders([pendingOf(alphaSub), homeCs]));
    await settle(tester);
    expect(container.read(homeFeedProvider), waiting);
    expect(states.whereType<HomeFeedUnavailable>(), isEmpty);
    expect(sources.calls, isEmpty);

    // The entry ready: a call.
    views.add(const HomeProviders([alphaSub]));
    await settle(tester);
    expect(sources.calls, hasLength(1));
    expect(sources.calls.single.provider, alphaSub);
    expect(states.whereType<HomeFeedUnavailable>(), isEmpty);
  });

  feedTest('a section whose live call failed keeps its snapshot copy until '
      'the next fetch', (tester) async {
    final sources = FakeHomeSources();
    final views = homeViews();
    final container = homeContainer(
      preferences: await chosen(homeCs),
      sources: sources,
      providers: views.stream,
    );
    await _store(container, homeCs, [
      storedSection('A', homeCs),
      storedSection('B', homeCs),
      storedSection('C', homeCs),
    ]);
    listenToFeed(container);
    views.add(const HomeProviders([homeCs]));
    await settle(tester);

    // A and C answer; B fails, after them.
    sources
      ..answer(HomeAnswer(0, [liveSection('A', homeCs)]))
      ..answer(HomeAnswer(2, [liveSection('C', homeCs)]))
      ..fail(ExtensionFailed(homeCs.plugin, 'B broke'));
    await settle(tester);
    expect(
      shownIn(container),
      HomeFeedShown(
        providerId: homeCs.id,
        name: 'Home Provider',
        provider: homeCs,
        sections: [
          liveSection('A', homeCs),
          storedSection('B', homeCs),
          liveSection('C', homeCs),
        ],
        phase: HomeFeedPhase.loaded,
        fetchedAt: ten,
      ),
    );

    // The next fetch lands all three.
    container.read(homeFeedProvider.notifier).retry();
    await settle(tester);
    expect(sources.calls, hasLength(2));
    sources
      ..answer(HomeAnswer(0, [liveSection('A', homeCs, 3)]))
      ..answer(HomeAnswer(1, [liveSection('B', homeCs, 3)]))
      ..answer(HomeAnswer(2, [liveSection('C', homeCs, 3)]))
      ..close();
    await settle(tester);
    expect(shownIn(container).sections, [
      liveSection('A', homeCs, 3),
      liveSection('B', homeCs, 3),
      liveSection('C', homeCs, 3),
    ]);
    expect(shownIn(container).phase, HomeFeedPhase.loaded);

    // B breaks again, and C's request gives another section now: B stays, whose
    // request said nothing, and C goes.
    container.read(homeFeedProvider.notifier).retry();
    await settle(tester);
    sources
      ..answer(HomeAnswer(0, [liveSection('A', homeCs)]))
      ..answer(HomeAnswer(2, [liveSection('D', homeCs)]))
      ..fail(ExtensionFailed(homeCs.plugin, 'B broke'));
    await settle(tester);
    expect(
      {for (final section in shownIn(container).sections) section.key},
      {'A', 'B', 'D'},
    );
    expect(shownIn(container).sections, contains(liveSection('B', homeCs, 3)));
  });

  feedTest('the shown list never holds more than 24 sections', (tester) async {
    final sources = FakeHomeSources();
    final views = homeViews();
    final container = homeContainer(
      preferences: await chosen(homeCs),
      sources: sources,
      providers: views.stream,
    );
    // A snapshot of 24 sections, whose keys all differ from the live 24's.
    final stored = [
      for (var s = 1; s <= 24; s++) storedSection('S$s', homeCs, 1),
    ];
    final live = [for (var l = 1; l <= 24; l++) liveSection('L$l', homeCs, 1)];
    await _store(container, homeCs, stored);
    listenToFeed(container);
    views.add(const HomeProviders([homeCs]));
    await settle(tester);
    expect(shownIn(container).sections, stored);

    for (var landed = 1; landed <= 24; landed++) {
      sources.answer(HomeAnswer(landed - 1, [live[landed - 1]]));
      await settle(tester);
      final sections = shownIn(container).sections;
      expect(sections.length, lessThanOrEqualTo(24));
      // Each landing takes the place of the last section not landed: the
      // live ones in order, then what is left of the snapshot.
      expect(sections, [
        ...live.take(landed),
        ...stored.take(24 - landed),
      ], reason: 'after landing $landed');
    }
    expect(shownIn(container).sections, hasLength(24));
    expect(shownIn(container).sections.take(2), [live[0], live[1]]);

    sources.close();
    await settle(tester);
    expect(shownIn(container).sections, live);
    expect(shownIn(container).phase, HomeFeedPhase.loaded);
  });

  feedTest('a removed, switched-off or failed provider is not available, '
      'named, with no snapshot shown', (tester) async {
    /// The feed's states for a choice of [provider] over [view] (given before
    /// the feed is read), with [preferences] and [plugins].
    Future<List<HomeFeedState>> unavailable(
      HomeProvider provider, {
      required Preferences preferences,
      required HomeProviders view,
      FakePluginRows? plugins,
    }) async {
      final sources = FakeHomeSources();
      // A store in memory: this case makes a container for each provider.
      final snapshots = _Snapshots()
        ..stored[provider.id] = snapshotOf(provider, [
          storedSection('A', provider),
        ]);
      final container = homeContainer(
        preferences: preferences,
        sources: sources,
        snapshots: snapshots,
        providers: Stream.value(view),
        plugins: plugins,
      );
      container.listen(homeProvidersProvider, (_, _) {});
      await settle(tester);
      final states = listenToFeed(container);
      await settle(tester);
      expect(sources.calls, isEmpty, reason: 'nothing is asked');
      expect(
        [
          for (final state in states)
            if (state is HomeFeedShown) ...state.sections,
        ],
        isEmpty,
        reason: 'no snapshot is shown',
      );
      return states;
    }

    // Failed: named by the view's entry, which it still lists.
    var states = await unavailable(
      alphaBase,
      preferences: await chosen(alphaBase, name: 'Stored Alpha'),
      view: HomeProviders([
        entryOf(
          alphaBase,
          name: 'Alpha Listed',
          registration: '',
          state: SearchableState.failed,
        ),
      ]),
    );
    expect(
      states.last,
      HomeFeedUnavailable(providerId: alphaBase.id, name: 'Alpha Listed'),
    );

    // Removed: named by the stored name.
    states = await unavailable(
      alphaSub,
      preferences: await chosen(alphaSub, name: 'Alpha One'),
      view: const HomeProviders([alphaBase]),
    );
    expect(
      states.last,
      HomeFeedUnavailable(providerId: alphaSub.id, name: 'Alpha One'),
    );

    // A SkyStream base provider removed with no stored name: named by its
    // plugin row's name, which an uninstall keeps.
    final plugins = FakePluginRows(
      records: [ExtensionPluginRecord(id: alphaBase.plugin, name: 'Alpha')],
    );
    states = await unavailable(
      alphaBase,
      preferences: await chosen(alphaBase),
      view: const HomeProviders([]),
      plugins: plugins,
    );
    expect(
      states.last,
      HomeFeedUnavailable(providerId: alphaBase.id, name: 'Alpha'),
    );
    expect(plugins.reads, isNotEmpty);

    // None of these: named from its id. CloudStream switched off, and a
    // SkyStream base provider whose row names nothing.
    states = await unavailable(
      homeCs,
      preferences: await chosen(homeCs),
      view: const HomeProviders([alphaBase]),
    );
    expect(
      states.last,
      HomeFeedUnavailable(providerId: homeCs.id, name: 'Home Provider'),
    );
    states = await unavailable(
      alphaBase,
      preferences: await chosen(alphaBase),
      view: const HomeProviders([]),
      plugins: FakePluginRows(
        records: [ExtensionPluginRecord(id: alphaBase.plugin, name: '  ')],
      ),
    );
    expect(
      states.last,
      HomeFeedUnavailable(
        providerId: alphaBase.id,
        name: homeProviderNameOf(alphaBase.id),
      ),
    );
    expect(homeProviderNameOf(alphaBase.id), 'dev.skystream.home.alpha');
  });

  feedTest('a choice that the sync brings, and its name after it: a provider '
      'that is not here goes by its own', (tester) async {
    final preferences = await chosen(alphaBase, name: 'Alpha');
    final container = homeContainer(
      preferences: preferences,
      sources: FakeHomeSources(),
      snapshots: _Snapshots(),
      providers: Stream.value(const HomeProviders([])),
    );
    container.listen(homeProvidersProvider, (_, _) {});
    await settle(tester);
    final states = listenToFeed(container);
    await settle(tester);
    expect(
      states.last,
      HomeFeedUnavailable(providerId: alphaBase.id, name: 'Alpha'),
    );
    await preferences.set(PrefKeys.activeProviderId, homeCs.id);
    await settle(tester);
    expect((states.last as HomeFeedUnavailable).providerId, homeCs.id);
    await preferences.set(PrefKeys.activeProviderName, 'Another one');
    await settle(tester);
    expect(
      states.last,
      HomeFeedUnavailable(providerId: homeCs.id, name: 'Another one'),
    );
  });

  feedTest('under safe start the feed is off', (tester) async {
    final sources = FakeHomeSources();
    final views = homeViews();
    final container = homeContainer(
      preferences: await chosen(homeCs),
      sources: sources,
      providers: views.stream,
    );
    listenToFeed(container);
    views.add(const HomeProviders([], safeStart: true));
    await settle(tester);
    expect(container.read(homeFeedProvider), const HomeFeedOff());
    expect(sources.calls, isEmpty);
  });

  feedTest('a failure says why, and the snapshot stays', (tester) async {
    final sources = FakeHomeSources();
    final checks = FakeHostChecks();
    final views = homeViews();
    final container = homeContainer(
      preferences: await chosen(alphaBase),
      sources: sources,
      checks: checks,
      providers: views.stream,
    );
    final snapshot = [storedSection('A', alphaBase)];
    await _store(container, alphaBase, snapshot);
    listenToFeed(container);
    views.add(const HomeProviders([alphaBase]));
    await settle(tester);
    final feed = container.read(homeFeedProvider.notifier);

    /// The load asked last fails with [failure], with no section landed.
    Future<HomeFeedShown> failsWith(Object failure) async {
      if (failure is ExtensionFailure) {
        sources.fail(failure);
      } else {
        sources.close();
      }
      await settle(tester);
      return shownIn(container);
    }

    for (final (failure, reason, host) in [
      (
        // One server that can't be reached, on a device with a connection.
        ExtensionNetworkFailed(alphaBase.plugin, 'no route'),
        FailureReason.other,
        null,
      ),
      (
        ExtensionTimedOut(alphaBase.plugin, const Duration(seconds: 90)),
        FailureReason.timeout,
        null,
      ),
      (ExtensionFailed(alphaBase.plugin, 'broke'), FailureReason.other, null),
      (
        ExtensionNeedsPerson(alphaBase.plugin, 'site.test'),
        FailureReason.needsCheck,
        'site.test',
      ),
    ]) {
      final shown = await failsWith(failure);
      expect(shown.phase, HomeFeedPhase.failed, reason: '$failure');
      expect(shown.failure, reason, reason: '$failure');
      expect(shown.check, checkWanted(host), reason: '$failure');
      expect(shown.sections, snapshot, reason: '$failure: the snapshot stays');
      expect(shown.fetchedAt, isNull, reason: '$failure');
      feed.retry();
      await settle(tester);
      expect(shownIn(container).phase, HomeFeedPhase.loading);
      expect(shownIn(container).failure, isNull);
    }

    // An empty answer after a check that wants a person, met since the
    // fetch's start by the provider's requests: the check's host.
    final source = checkSourceOfProvider(alphaBase.plugin, alphaBase.provider);
    HostCheck check(String host, HostCheckState state, DateTime at) =>
        HostCheck(
          host: host,
          state: state,
          since: at,
          metAt: at,
          sources: {source},
        );
    checks.checks.add(check('check.test', HostCheckState.needsPerson, ten));
    var shown = await failsWith('an empty answer');
    expect(shown.phase, HomeFeedPhase.failed);
    expect(shown.failure, FailureReason.needsCheck);
    expect(shown.check, checkWanted('check.test'));
    expect(shown.sections, snapshot);

    // One still under way counts too.
    checks.checks
      ..clear()
      ..add(check('pending.test', HostCheckState.checking, ten));
    feed.retry();
    await settle(tester);
    shown = await failsWith('an empty answer');
    expect(shown.failure, FailureReason.needsCheck);
    expect(
      shown.check,
      const HomeCheck('pending.test', HostCheckState.checking),
    );

    // One met before the fetch's start doesn't: nothing to show.
    checks.checks
      ..clear()
      ..add(
        check(
          'old.test',
          HostCheckState.needsPerson,
          ten.subtract(const Duration(minutes: 1)),
        ),
      );
    feed.retry();
    await settle(tester);
    shown = await failsWith('an empty answer');
    expect(
      shown,
      HomeFeedShown(
        providerId: alphaBase.id,
        name: 'Alpha',
        provider: alphaBase,
        phase: HomeFeedPhase.loaded,
        fetchedAt: ten,
      ),
    );
  });

  feedTest('sources that throw at the call end the load as a failure: the '
      'snapshot stays, nothing reaches the zone, and a Retry asks again '
      'without throwing into its caller', (tester) async {
    final sources = _ThrowingAtCall()
      ..error = StateError('the runtime could not be read');
    final views = homeViews();
    final container = homeContainer(
      preferences: await chosen(alphaBase),
      providers: views.stream,
      overrides: [homeSourcesProvider.overrideWithValue(sources)],
    );
    final snapshot = [storedSection('A', alphaBase)];
    await _store(container, alphaBase, snapshot);
    listenToFeed(container);
    views.add(const HomeProviders([alphaBase]));
    await settle(tester);
    expect(sources.thrown, 1, reason: 'the load asked once');
    HomeFeedShown failed(FailureReason reason) => HomeFeedShown(
      providerId: alphaBase.id,
      name: 'Alpha',
      provider: alphaBase,
      sections: snapshot,
      phase: HomeFeedPhase.failed,
      failure: reason,
    );
    expect(shownIn(container), failed(FailureReason.other));
    expect(tester.takeException(), isNull, reason: 'nothing reached the zone');

    // A Retry asks again. An extension's failure thrown at the call ends with
    // the reason failureReasonOf gives it.
    final timedOut = ExtensionTimedOut(
      alphaBase.plugin,
      const Duration(seconds: 90),
    );
    sources.error = timedOut;
    final feed = container.read(homeFeedProvider.notifier);
    expect(feed.retry, returnsNormally);
    await settle(tester);
    expect(sources.thrown, 2, reason: 'the Retry asked again');
    expect(shownIn(container), failed(failureReasonOf(timedOut)));
    expect(tester.takeException(), isNull, reason: 'nothing reached the zone');
    expect(
      await container.read(homeSnapshotStoreProvider).read(alphaBase.id),
      isNotNull,
      reason: 'the stored snapshot stays',
    );

    // Once the seam answers, a Retry loads.
    sources.error = null;
    feed.retry();
    await settle(tester);
    expect(sources.inner.calls, hasLength(1));
    expect(shownIn(container).phase, HomeFeedPhase.loading);
    sources.inner
      ..answer(HomeAnswer(0, [liveSection('B', alphaBase)]))
      ..close();
    await settle(tester);
    expect(shownIn(container).sections, [liveSection('B', alphaBase)]);
    expect(shownIn(container).phase, HomeFeedPhase.loaded);
  });

  feedTestMoving(
    "a person's refresh asks the provider again whatever the age "
    'of what shows, which stays till the answer lands; a second one joins it, '
    'and one that fails says so over it (plan 3S, decision 14)',
    (tester, at) async {
      final sources = FakeHomeSources();
      final views = homeViews();
      final container = homeContainer(
        preferences: await chosen(alphaBase),
        providers: views.stream,
        overrides: [homeSourcesProvider.overrideWithValue(sources)],
      );
      listenToFeed(container);
      final feed = container.read(homeFeedProvider.notifier);
      var done = <String>[];
      void refresh(String name) =>
          unawaited(feed.refresh().then((_) => done.add(name)));

      // Not ready to be asked: done at once.
      refresh('early');
      await settle(tester);
      expect(done, ['early']);
      expect(sources.calls, isEmpty);

      views.add(const HomeProviders([alphaBase]));
      await settle(tester);
      final old = [liveSection('A', alphaBase)];
      sources
        ..answer(HomeAnswer(0, old))
        ..close();
      await settle(tester);
      expect(shownIn(container).phase, HomeFeedPhase.loaded);

      // A minute on, long before what shows is stale.
      done = [];
      at(ten.add(const Duration(minutes: 1)));
      refresh('first');
      await settle(tester);
      refresh('second');
      await settle(tester);
      expect(sources.calls, hasLength(2), reason: 'the second joins the first');
      expect(sources.calls.last.priority, CallPriority.onScreen);
      expect(sources.calls.last.from, 0, reason: 'asked whole');
      expect(shownIn(container).phase, HomeFeedPhase.loading);
      expect(shownIn(container).sections, old);
      expect(done, isEmpty);
      final fresh = [
        liveSection('A', alphaBase, 3),
        liveSection('B', alphaBase),
      ];
      sources
        ..answer(HomeAnswer(0, fresh))
        ..close();
      await settle(tester);
      expect(done, ['first', 'second']);
      expect(shownIn(container).sections, fresh);
      expect(shownIn(container).phase, HomeFeedPhase.loaded);

      // One that fails: the rows stay, and the feed says why.
      done = [];
      refresh('failing');
      await settle(tester);
      sources.fail(
        ExtensionTimedOut(alphaBase.plugin, const Duration(seconds: 90)),
      );
      await settle(tester);
      expect(done, ['failing']);
      expect(shownIn(container).phase, HomeFeedPhase.failed);
      expect(shownIn(container).failure, FailureReason.timeout);
      expect(shownIn(container).sections, fresh);

      // One that a Retry cuts short is done with it, whoever waited for it.
      done = [];
      refresh('cut short');
      await settle(tester);
      expect(sources.calls, hasLength(4));
      expect(shownIn(container).phase, HomeFeedPhase.loading);
      expect(shownIn(container).failure, isNull);
      feed.retry();
      await settle(tester);
      expect(done, ['cut short']);
      expect(sources.calls, hasLength(5));
      sources
        ..answer(HomeAnswer(0, fresh))
        ..close();
      await settle(tester);
      expect(shownIn(container).phase, HomeFeedPhase.loaded);
    },
  );

  feedTestMoving("a person's refresh takes over the feed's own that runs: it "
      'asks nothing more, and from then on shows as a load', (
    tester,
    at,
  ) async {
    final sources = FakeHomeSources();
    final views = homeViews();
    final container = homeContainer(
      preferences: await chosen(alphaBase),
      providers: views.stream,
      overrides: [homeSourcesProvider.overrideWithValue(sources)],
    );
    listenToFeed(container);
    views.add(const HomeProviders([alphaBase]));
    await settle(tester);
    final old = [liveSection('A', alphaBase)];
    sources
      ..answer(HomeAnswer(0, old))
      ..close();
    await settle(tester);
    at(ten.add(const Duration(minutes: 40)));
    final feed = container.read(homeFeedProvider.notifier)..refreshIfStale();
    await settle(tester);
    expect(sources.calls, hasLength(2));
    expect(shownIn(container).phase, HomeFeedPhase.loaded);

    var done = false;
    unawaited(feed.refresh().then((_) => done = true));
    await settle(tester);
    expect(sources.calls, hasLength(2));
    expect(shownIn(container).phase, HomeFeedPhase.loading);
    sources.fail(
      ExtensionTimedOut(alphaBase.plugin, const Duration(seconds: 90)),
    );
    await settle(tester);
    expect(done, isTrue);
    expect(shownIn(container).failure, FailureReason.timeout);
    expect(shownIn(container).sections, old);

    // The same once more, after that failure and with the plugin's update, which
    // the feed asks by itself: as a load it says no failure of before.
    views.add(
      HomeProviders([
        HomeProvider(
          id: alphaBase.id,
          plugin: alphaBase.plugin,
          provider: alphaBase.provider,
          name: alphaBase.name,
          registration: '2',
          state: alphaBase.state,
        ),
      ]),
    );
    await settle(tester);
    expect(sources.calls, hasLength(3));
    expect(shownIn(container).phase, HomeFeedPhase.failed);
    unawaited(feed.refresh());
    await settle(tester);
    expect(sources.calls, hasLength(3), reason: 'joined');
    expect(shownIn(container).phase, HomeFeedPhase.loading);
    expect(shownIn(container).failure, isNull);
    sources
      ..answer(HomeAnswer(0, old))
      ..close();
    await settle(tester);
    expect(shownIn(container).phase, HomeFeedPhase.loaded);
  });

  feedTest('a refresh of a provider that never answers is done after 30 '
      'seconds, and what still comes lands', (tester) async {
    final sources = FakeHomeSources();
    final views = homeViews();
    final container = homeContainer(
      preferences: await chosen(alphaBase),
      providers: views.stream,
      overrides: [homeSourcesProvider.overrideWithValue(sources)],
    );
    listenToFeed(container);
    views.add(const HomeProviders([alphaBase]));
    await settle(tester);
    sources
      ..answer(HomeAnswer(0, [liveSection('A', alphaBase)]))
      ..close();
    await settle(tester);

    var done = false;
    final feed = container.read(homeFeedProvider.notifier);
    unawaited(feed.refresh().then((_) => done = true));
    await tester.pump(kHomeRefreshMost - const Duration(seconds: 1));
    expect(done, isFalse);
    await tester.pump(const Duration(seconds: 1));
    expect(done, isTrue);
    sources
      ..answer(HomeAnswer(0, [liveSection('B', alphaBase)]))
      ..close();
    await settle(tester);
    expect(shownIn(container).sections, [liveSection('B', alphaBase)]);
    expect(shownIn(container).phase, HomeFeedPhase.loaded);
  });

  feedTestMoving('sources that throw at the call end a refresh as one that '
      'fails: nothing on screen changes, nothing reaches the zone, and a '
      'later registration asks again, once', (tester, at) async {
    final sources = _ThrowingAtCall();
    final views = homeViews();
    final container = homeContainer(
      preferences: await chosen(alphaBase),
      providers: views.stream,
      overrides: [homeSourcesProvider.overrideWithValue(sources)],
    );
    listenToFeed(container);
    views.add(const HomeProviders([alphaBase]));
    await settle(tester);
    sources.inner
      ..answer(HomeAnswer(0, [liveSection('A', alphaBase)]))
      ..close();
    await settle(tester);

    /// What shows, the view's entry [entry]: the load's section, loaded at
    /// 10:00.
    HomeFeedShown loaded(HomeProvider entry) => HomeFeedShown(
      providerId: alphaBase.id,
      name: 'Alpha',
      provider: entry,
      sections: [liveSection('A', alphaBase)],
      phase: HomeFeedPhase.loaded,
      fetchedAt: ten,
    );
    expect(shownIn(container), loaded(alphaBase));

    // Five minutes on, the seam throws at the call, and the plugin is
    // registered anew: a refresh at background, which fails at the call, so
    // nothing on screen changes (Ruling 3D-16), fetchedAt the load's.
    sources.error = StateError('the runtime could not be read');
    at(ten.add(const Duration(minutes: 5)));
    final second = entryOf(alphaBase, registration: '2');
    views.add(HomeProviders([second]));
    await settle(tester);
    expect(sources.asked, [
      ('1', CallPriority.onScreen),
      ('2', CallPriority.background),
    ]);
    expect(sources.thrown, 1, reason: 'the refresh asked once');
    expect(tester.takeException(), isNull, reason: 'nothing reached the zone');
    expect(shownIn(container), loaded(second));

    // The refresh ended, so no fetch runs: a later registration asks again,
    // once, at background, and changes nothing either.
    at(ten.add(const Duration(minutes: 10)));
    final third = entryOf(alphaBase, registration: '3');
    views.add(HomeProviders([third]));
    await settle(tester);
    expect(sources.asked, [
      ('1', CallPriority.onScreen),
      ('2', CallPriority.background),
      ('3', CallPriority.background),
    ]);
    expect(sources.thrown, 2, reason: 'the later registration asked once');
    expect(tester.takeException(), isNull, reason: 'nothing reached the zone');
    expect(shownIn(container), loaded(third));
  });

  feedTest('a damaged snapshot is dropped, and live loads; a snapshot read '
      'that throws is no snapshot', (tester) async {
    // A body that won't decode.
    var sources = FakeHomeSources();
    var views = homeViews();
    var container = homeContainer(
      preferences: await chosen(homeCs),
      sources: sources,
      providers: views.stream,
    );
    await container.read(appDatabaseProvider).customStatement(
      'INSERT INTO home_snapshots '
      '(provider_id, plugin, saved_at_ms, version, body) '
      'VALUES (?, ?, ?, ?, ?)',
      [
        homeCs.id,
        homeCs.plugin.key,
        0,
        1,
        Uint8List.fromList([1, 2, 3]),
      ],
    );
    listenToFeed(container);
    await settle(tester);
    expect(shownIn(container).sections, isEmpty);
    expect(shownIn(container).phase, HomeFeedPhase.waiting);
    expect(
      await container.read(homeSnapshotStoreProvider).storedBytes(homeCs.id),
      isNull,
      reason: 'the damaged snapshot is deleted',
    );
    views.add(const HomeProviders([homeCs]));
    await settle(tester);
    sources
      ..answer(HomeAnswer(0, [liveSection('A', homeCs)]))
      ..close();
    await settle(tester);
    expect(shownIn(container).sections, [liveSection('A', homeCs)]);
    expect(shownIn(container).phase, HomeFeedPhase.loaded);

    // A read that throws.
    sources = FakeHomeSources();
    views = homeViews();
    final snapshots = _Snapshots()..readFailure = StateError('the disk failed');
    container = homeContainer(
      preferences: await chosen(homeCs),
      sources: sources,
      snapshots: snapshots,
      providers: views.stream,
    );
    listenToFeed(container);
    await settle(tester);
    expect(snapshots.reads, [homeCs.id]);
    expect(shownIn(container).sections, isEmpty);
    expect(shownIn(container).phase, HomeFeedPhase.waiting);
    views.add(const HomeProviders([homeCs]));
    await settle(tester);
    sources
      ..answer(HomeAnswer(0, [liveSection('A', homeCs)]))
      ..close();
    await settle(tester);
    expect(shownIn(container).sections, [liveSection('A', homeCs)]);
  });

  feedTest('a choice changed mid-fetch cancels the old fetch, and its answer '
      'never lands', (tester) async {
    final sources = FakeHomeSources();
    final views = homeViews();
    final container = homeContainer(
      preferences: await chosen(homeCs),
      sources: sources,
      providers: views.stream,
    );
    listenToFeed(container);
    views.add(const HomeProviders([alphaBase, homeCs]));
    await settle(tester);
    final old = sources.calls.single;
    old.answer(HomeAnswer(0, [liveSection('A', homeCs)]));
    await settle(tester);
    expect(shownIn(container).sections, [liveSection('A', homeCs)]);

    await container.read(homeChoiceProvider.notifier).choose(alphaBase);
    await settle(tester);
    expect(old.cancelled, isTrue, reason: 'its listener stopped listening');
    expect(old.scope.isCancelled, isTrue);
    expect(sources.calls, hasLength(2));
    expect(sources.calls.last.provider, alphaBase);

    // The old provider's answer, late.
    old.answer(HomeAnswer(1, [liveSection('Late', homeCs)]));
    await settle(tester);
    expect(
      shownIn(container),
      HomeFeedShown(
        providerId: alphaBase.id,
        name: 'Alpha',
        provider: alphaBase,
        phase: HomeFeedPhase.loading,
      ),
    );
  });

  feedTest('Retry asks again at onScreen', (tester) async {
    final sources = FakeHomeSources();
    final views = homeViews();
    final container = homeContainer(
      preferences: await chosen(alphaBase),
      sources: sources,
      providers: views.stream,
    );
    listenToFeed(container);
    views.add(const HomeProviders([alphaBase]));
    await settle(tester);
    sources.fail(
      ExtensionTimedOut(alphaBase.plugin, const Duration(seconds: 90)),
    );
    await settle(tester);
    expect(shownIn(container).phase, HomeFeedPhase.failed);

    final feed = container.read(homeFeedProvider.notifier)..retry();
    await settle(tester);
    expect(sources.calls, hasLength(2));
    expect(sources.calls.last.priority, CallPriority.onScreen);
    expect(sources.calls.last.from, 0);
    expect(shownIn(container).phase, HomeFeedPhase.loading);
    expect(shownIn(container).failure, isNull);

    // A Retry while a fetch runs cancels it, and asks again.
    feed.retry();
    await settle(tester);
    expect(sources.calls, hasLength(3));
    expect(sources.calls[1].cancelled, isTrue);
    expect(sources.calls[1].scope.isCancelled, isTrue);
    expect(sources.calls.last.priority, CallPriority.onScreen);
    sources
      ..answer(HomeAnswer(0, [liveSection('A', alphaBase)]))
      ..close();
    await settle(tester);
    expect(shownIn(container).sections, [liveSection('A', alphaBase)]);
    expect(shownIn(container).phase, HomeFeedPhase.loaded);
  });

  feedTest('Retry while the choice waits asks nothing until the view resolves '
      'ready, then once at onScreen', (tester) async {
    final sources = FakeHomeSources();
    final views = homeViews();
    final container = homeContainer(
      preferences: await chosen(alphaBase),
      sources: sources,
      providers: views.stream,
    );
    listenToFeed(container);
    views.add(const HomeProviders([alphaBase]));
    await settle(tester);
    sources.fail(ExtensionFailed(alphaBase.plugin, 'broke'));
    await settle(tester);
    expect(shownIn(container).phase, HomeFeedPhase.failed);

    // The plugin is loading again: the choice waits.
    views.add(HomeProviders([pendingOf(alphaBase)]));
    await settle(tester);
    container.read(homeFeedProvider.notifier).retry();
    await settle(tester);
    expect(sources.calls, hasLength(1), reason: 'nothing is asked yet');
    expect(shownIn(container).phase, HomeFeedPhase.waiting);

    views.add(const HomeProviders([alphaBase]));
    await settle(tester);
    expect(sources.calls, hasLength(2));
    expect(sources.calls.last.priority, CallPriority.onScreen);
    expect(shownIn(container).phase, HomeFeedPhase.loading);
  });

  feedTest('a view rebuilt with the chosen entry unchanged makes no call; a '
      'new name changes the shown name alone', (tester) async {
    final sources = FakeHomeSources();
    final views = homeViews();
    final container = homeContainer(
      preferences: await chosen(homeCs),
      sources: sources,
      providers: views.stream,
    );
    listenToFeed(container);
    views.add(const HomeProviders([homeCs]));
    await settle(tester);
    sources
      ..answer(HomeAnswer(0, [liveSection('A', homeCs)]))
      ..close();
    await settle(tester);
    final loaded = shownIn(container);
    expect(loaded.phase, HomeFeedPhase.loaded);

    // Another plugin's change rebuilds the view.
    views.add(const HomeProviders([alphaBase, homeCs]));
    await settle(tester);
    expect(sources.calls, hasLength(1));
    expect(container.read(homeFeedProvider), loaded);

    // The chosen entry under a new name.
    final renamed = entryOf(homeCs, name: 'Home Provider II');
    views.add(HomeProviders([alphaBase, renamed]));
    await settle(tester);
    expect(sources.calls, hasLength(1));
    expect(
      container.read(homeFeedProvider),
      HomeFeedShown(
        providerId: homeCs.id,
        name: 'Home Provider II',
        provider: renamed,
        sections: loaded.sections,
        phase: loaded.phase,
        fetchedAt: loaded.fetchedAt,
      ),
    );
  });

  feedTest('a new registration of the chosen plugin refreshes at background, '
      'once, after the running fetch ends', (tester) async {
    // A SkyStream plugin registered anew, and a CloudStream plugin whose
    // runtime registered its new version (N9, as Ruling 3D-28 amends it).
    for (final (provider, next) in [(alphaBase, '2'), (homeCs, '1.1.0')]) {
      final sources = FakeHomeSources();
      final views = homeViews();
      final container = homeContainer(
        preferences: await chosen(provider),
        sources: sources,
        // A store in memory: this case makes a container for each provider.
        snapshots: _Snapshots(),
        providers: views.stream,
      );
      listenToFeed(container);
      views.add(HomeProviders([provider]));
      await settle(tester);
      expect(sources.calls, hasLength(1), reason: provider.id);

      // Registered anew while the load runs: nothing more yet.
      final updated = entryOf(provider, registration: next);
      views.add(HomeProviders([updated]));
      await settle(tester);
      expect(sources.calls, hasLength(1), reason: provider.id);

      // The load ends: a refresh at background, the sections shown.
      sources
        ..answer(HomeAnswer(0, [liveSection('A', provider)]))
        ..close();
      await settle(tester);
      expect(sources.calls, hasLength(2), reason: provider.id);
      expect(sources.calls.last.provider, updated);
      expect(sources.calls.last.priority, CallPriority.background);
      expect(sources.calls.last.from, 0);
      expect(shownIn(container).phase, HomeFeedPhase.loaded);
      expect(shownIn(container).sections, [liveSection('A', provider)]);

      // Once: it ends, and the view as it stands asks nothing more.
      sources
        ..answer(HomeAnswer(0, [liveSection('A', provider, 3)]))
        ..close();
      await settle(tester);
      views.add(HomeProviders([updated, if (provider != alphaBase) alphaBase]));
      await settle(tester);
      expect(sources.calls, hasLength(2), reason: provider.id);
      expect(shownIn(container).sections, [liveSection('A', provider, 3)]);
    }
  });

  feedTest('ready to waiting keeps the sections and phase; the next ready '
      'resumes a cut fetch at its first unanswered request, and asks nothing '
      'when none was cut', (tester) async {
    final sources = FakeHomeSources();
    final views = homeViews();
    final container = homeContainer(
      preferences: await chosen(homeCs),
      sources: sources,
      providers: views.stream,
    );
    listenToFeed(container);
    views.add(const HomeProviders([homeCs]));
    await settle(tester);

    // Answers 0, 1 (which left out a section of no title with an address)
    // and 3, then an ExtensionCancelled the feed didn't ask for: the fetch
    // is cut.
    sources
      ..answer(
        HomeAnswer(0, [liveSection('A', homeCs), liveSection('B', homeCs)]),
      )
      ..answer(
        HomeAnswer(1, [liveSection('C', homeCs)], skipped: const {'Hidden'}),
      )
      ..answer(HomeAnswer(3, [liveSection('E', homeCs)]))
      ..fail(ExtensionCancelled(homeCs.plugin));
    await settle(tester);
    final cut = [
      liveSection('A', homeCs),
      liveSection('B', homeCs),
      liveSection('C', homeCs),
      liveSection('E', homeCs),
    ];
    expect(shownIn(container).sections, cut);
    expect(shownIn(container).phase, HomeFeedPhase.loading);
    expect(sources.calls, hasLength(1));

    // A view rebuilt with the same entry, as another plugin's change does,
    // asks nothing: a provider its runtime no longer serves is not asked
    // again and again, and only the next ready resumes the cut fetch.
    views.add(const HomeProviders([homeCs, alphaBase]));
    await settle(tester);
    expect(sources.calls, hasLength(1));

    // Ready to waiting: the sections and the phase stay.
    views.add(HomeProviders([pendingOf(homeCs)]));
    await settle(tester);
    expect(shownIn(container).sections, cut);
    expect(shownIn(container).phase, HomeFeedPhase.loading);
    expect(sources.calls, hasLength(1));

    // The next ready resumes it at request 2, with the keys of the answers
    // before it taken and their skipped name apart (Ruling 3D-33(a)).
    views.add(const HomeProviders([homeCs]));
    await settle(tester);
    expect(sources.calls, hasLength(2));
    final resumed = sources.calls.last;
    expect(resumed.from, 2);
    expect(resumed.taken, {'A', 'B', 'C'});
    expect(resumed.skipped, {'Hidden'});
    expect(resumed.priority, CallPriority.onScreen);
    expect(shownIn(container).sections, cut, reason: "answer 3's E stays");

    // Request 2's D lands after C; E lands again in its place.
    resumed.answer(HomeAnswer(2, [liveSection('D', homeCs)]));
    await settle(tester);
    expect(shownIn(container).sections, [
      liveSection('A', homeCs),
      liveSection('B', homeCs),
      liveSection('C', homeCs),
      liveSection('D', homeCs),
      liveSection('E', homeCs),
    ]);
    resumed
      ..answer(HomeAnswer(3, [liveSection('E', homeCs, 3)]))
      ..close();
    await settle(tester);
    expect(
      shownIn(container),
      HomeFeedShown(
        providerId: homeCs.id,
        name: 'Home Provider',
        provider: homeCs,
        sections: [
          liveSection('A', homeCs),
          liveSection('B', homeCs),
          liveSection('C', homeCs),
          liveSection('D', homeCs),
          liveSection('E', homeCs, 3),
        ],
        phase: HomeFeedPhase.loaded,
        fetchedAt: ten,
      ),
    );

    // With nothing cut, ready to waiting to ready asks nothing.
    final loaded = shownIn(container);
    views.add(HomeProviders([pendingOf(homeCs)]));
    await settle(tester);
    expect(shownIn(container).sections, loaded.sections);
    expect(shownIn(container).phase, HomeFeedPhase.loaded);
    views.add(const HomeProviders([homeCs]));
    await settle(tester);
    expect(sources.calls, hasLength(2));
    expect(container.read(homeFeedProvider), loaded);
  });

  feedTest('ready to unavailable cancels the fetch', (tester) async {
    final sources = FakeHomeSources();
    final views = homeViews();
    final container = homeContainer(
      preferences: await chosen(homeCs),
      sources: sources,
      providers: views.stream,
    );
    await _store(container, homeCs, [storedSection('A', homeCs)]);
    listenToFeed(container);
    views.add(const HomeProviders([homeCs]));
    await settle(tester);
    final call = sources.calls.single;
    call.answer(HomeAnswer(0, [liveSection('A', homeCs)]));
    await settle(tester);

    views.add(const HomeProviders([alphaBase]));
    await settle(tester);
    expect(call.cancelled, isTrue, reason: 'its listener stopped listening');
    expect(call.scope.isCancelled, isTrue);
    expect(
      container.read(homeFeedProvider),
      HomeFeedUnavailable(providerId: homeCs.id, name: 'Home Provider'),
    );
  });

  feedTest('unavailable to ready starts again: the snapshot, then live', (
    tester,
  ) async {
    final sources = FakeHomeSources();
    final views = homeViews();
    final container = homeContainer(
      preferences: await chosen(homeCs),
      sources: sources,
      providers: views.stream,
    );
    final snapshot = [storedSection('A', homeCs), storedSection('B', homeCs)];
    await _store(container, homeCs, snapshot);
    final states = listenToFeed(container);
    views.add(const HomeProviders([alphaBase]));
    await settle(tester);
    expect(
      states.last,
      HomeFeedUnavailable(providerId: homeCs.id, name: 'Home Provider'),
    );

    states.clear();
    views.add(const HomeProviders([alphaBase, homeCs]));
    await settle(tester);
    expect(states, [
      HomeFeedShown(
        providerId: homeCs.id,
        name: 'Home Provider',
        provider: homeCs,
        phase: HomeFeedPhase.restoring,
      ),
      HomeFeedShown(
        providerId: homeCs.id,
        name: 'Home Provider',
        provider: homeCs,
        sections: snapshot,
        phase: HomeFeedPhase.loading,
        load: HomeLoad.quiet,
      ),
    ]);
    expect(sources.calls, hasLength(1));
    expect(sources.calls.single.priority, CallPriority.onScreen);
    sources.answer(HomeAnswer(0, [liveSection('B', homeCs)]));
    await settle(tester);
    expect(shownIn(container).sections, [
      storedSection('A', homeCs),
      liveSection('B', homeCs),
    ]);
  });

  feedTest('unavailable to waiting starts again: the snapshot shows while '
      'waiting, and nothing is asked until ready', (tester) async {
    final sources = FakeHomeSources();
    final views = homeViews();
    final container = homeContainer(
      preferences: await chosen(homeCs),
      sources: sources,
      providers: views.stream,
    );
    final snapshot = [storedSection('A', homeCs)];
    await _store(container, homeCs, snapshot);
    final states = listenToFeed(container);
    // CloudStream switched off: the provider is not listed.
    views.add(const HomeProviders([alphaBase]));
    await settle(tester);
    expect(states.last, isA<HomeFeedUnavailable>());

    // Switched back on: its plugin is loading.
    states.clear();
    views.add(HomeProviders([alphaBase, pendingOf(homeCs)]));
    await settle(tester);
    expect(states, [
      HomeFeedShown(
        providerId: homeCs.id,
        name: 'Home Provider',
        phase: HomeFeedPhase.restoring,
      ),
      HomeFeedShown(
        providerId: homeCs.id,
        name: 'Home Provider',
        sections: snapshot,
        phase: HomeFeedPhase.waiting,
      ),
    ]);
    expect(sources.calls, isEmpty);

    views.add(const HomeProviders([alphaBase, homeCs]));
    await settle(tester);
    expect(sources.calls, hasLength(1));
    expect(sources.calls.single.priority, CallPriority.onScreen);
    expect(shownIn(container).phase, HomeFeedPhase.loading);
    expect(shownIn(container).sections, snapshot);
  });

  // Ruling 3D-34 (Task 3D-6a's review): a resume carries only the answers
  // before its first unanswered request; a late plugin-row read never names
  // over a newer name; and the guards and rules that had no case.

  feedTest('a resume carries only the answers before its first unanswered '
      'request: a section landed at or after it gives way first, lands again '
      'in place, and goes at a clean end unless given again', (tester) async {
    final sources = FakeHomeSources();
    final views = homeViews();
    final container = homeContainer(
      preferences: await chosen(homeCs),
      sources: sources,
      snapshots: _Snapshots(),
      providers: views.stream,
    );
    listenToFeed(container);
    views.add(const HomeProviders([homeCs]));
    await settle(tester);
    HomeSection k(String key, [int count = 1]) =>
        liveSection(key, homeCs, count);

    // Requests 0 to 19 answer K0 to K19, request 20 fails, and 21 to 23
    // answer K21 to K23; then a cancel the feed didn't ask for cuts it.
    for (var r = 0; r < 20; r++) {
      sources.answer(HomeAnswer(r, [k('K$r')]));
    }
    for (var r = 21; r <= 23; r++) {
      sources.answer(HomeAnswer(r, [k('K$r')]));
    }
    sources.fail(ExtensionCancelled(homeCs.plugin));
    await settle(tester);
    final before = [for (var r = 0; r < 20; r++) k('K$r')];
    expect(shownIn(container).sections, [
      ...before,
      k('K21'),
      k('K22'),
      k('K23'),
    ]);

    // Waiting, then ready: resumed at request 20, K0 to K19 taken.
    views.add(HomeProviders([pendingOf(homeCs)]));
    await settle(tester);
    views.add(const HomeProviders([homeCs]));
    await settle(tester);
    final resumed = sources.calls.last;
    expect(resumed.from, 20);
    expect(resumed.taken, {for (var r = 0; r < 20; r++) 'K$r'});

    // Request 20 now answers two sections, and 21 and 22 answer again; the
    // 24th section, K22, is the seam's last, and the walk closes. K20a takes
    // the 24th place; K20b takes K23's, the last section not landed since
    // the resume; K21 and K22 land again in place.
    final whole = [...before, k('K20a'), k('K20b'), k('K21', 2), k('K22', 2)];
    final landings = <List<HomeSection>>[];
    for (final answer in [
      HomeAnswer(20, [k('K20a'), k('K20b')]),
      HomeAnswer(21, [k('K21', 2)]),
      HomeAnswer(22, [k('K22', 2)]),
    ]) {
      resumed.answer(answer);
      await settle(tester);
      landings.add(shownIn(container).sections);
    }
    for (final (index, shown) in landings.indexed) {
      expect(shown.length, lessThanOrEqualTo(24), reason: 'landing $index');
    }
    expect(landings[0], [...before, k('K20a'), k('K20b'), k('K21'), k('K22')]);
    expect(landings[1], [
      ...before,
      k('K20a'),
      k('K20b'),
      k('K21', 2),
      k('K22'),
    ]);
    expect(landings[2], whole);

    // The clean end: a whole walk's list.
    resumed.close();
    await settle(tester);
    expect(shownIn(container).sections, whole);
    expect(shownIn(container).phase, HomeFeedPhase.loaded);
  });

  feedTest('a late plugin-row read never overwrites the name the view has '
      'given the provider since', (tester) async {
    final plugins = FakePluginRows(
      records: [ExtensionPluginRecord(id: alphaBase.plugin, name: 'Row Alpha')],
    )..hold = Completer<void>();
    final views = homeViews();
    final container = homeContainer(
      preferences: await chosen(alphaBase),
      snapshots: _Snapshots(),
      providers: views.stream,
      plugins: plugins,
    );
    final states = listenToFeed(container);

    // Removed, with no stored name: its row is read for the name, held.
    views.add(const HomeProviders([]));
    await settle(tester);
    expect(plugins.reads, contains(ExtensionSystem.skystream));
    expect(states.whereType<HomeFeedUnavailable>(), isEmpty);

    // Listed again, failed, under a name of its own: named by it at once.
    views.add(
      HomeProviders([
        entryOf(
          alphaBase,
          name: 'Listed Alpha',
          registration: '',
          state: SearchableState.failed,
        ),
      ]),
    );
    await settle(tester);
    final listed = HomeFeedUnavailable(
      providerId: alphaBase.id,
      name: 'Listed Alpha',
    );
    expect(container.read(homeFeedProvider), listed);

    // The held read lands late: the name stays the listed entry's.
    plugins.hold!.complete();
    await settle(tester);
    expect(container.read(homeFeedProvider), listed);
    expect([
      for (final state in states.whereType<HomeFeedUnavailable>()) state.name,
    ], everyElement('Listed Alpha'));
  });

  feedTest("an old start's snapshot read lands nothing after a start again, "
      "and no load starts before the new start's read has ended", (
    tester,
  ) async {
    // The old start's read released first, then last.
    for (final oldFirst in [true, false]) {
      final sources = FakeHomeSources();
      final views = homeViews();
      final snapshots = _QueuedSnapshots()
        ..stored[homeCs.id] = snapshotOf(homeCs, [storedSection('A', homeCs)]);
      final container = homeContainer(
        preferences: await chosen(homeCs),
        sources: sources,
        snapshots: snapshots,
        providers: views.stream,
      );
      listenToFeed(container);
      await settle(tester);
      expect(snapshots.holds, hasLength(1));

      // Not available while the first read runs, then ready: a start again,
      // whose read is held too.
      views.add(const HomeProviders([alphaBase]));
      await settle(tester);
      expect(container.read(homeFeedProvider), isA<HomeFeedUnavailable>());
      views.add(const HomeProviders([alphaBase, homeCs]));
      await settle(tester);
      expect(snapshots.holds, hasLength(2));

      final reason = oldFirst ? 'the old read first' : 'the old read last';
      final (old, current) = (snapshots.holds.first, snapshots.holds.last);
      if (oldFirst) {
        old.complete();
        await settle(tester);
        expect(sources.calls, isEmpty, reason: '$reason: it lands nothing');
        expect(shownIn(container).phase, HomeFeedPhase.restoring);
        expect(shownIn(container).sections, isEmpty, reason: reason);
      }
      current.complete();
      await settle(tester);
      expect(sources.calls, hasLength(1), reason: reason);
      final loading = shownIn(container);
      expect(loading.phase, HomeFeedPhase.loading, reason: reason);
      expect(loading.sections, [storedSection('A', homeCs)], reason: reason);
      if (!oldFirst) {
        old.complete();
        await settle(tester);
        expect(sources.calls, hasLength(1), reason: '$reason: nothing asked');
        expect(shownIn(container), loading, reason: reason);
      }
    }
  });

  feedTest('a build disposed while its snapshot read runs writes nothing, '
      'and asks nothing, after', (tester) async {
    final sources = FakeHomeSources();
    final views = homeViews();
    final snapshots = _QueuedSnapshots()
      ..stored[homeCs.id] = snapshotOf(homeCs, [storedSection('A', homeCs)]);
    final container = homeContainer(
      preferences: await chosen(homeCs),
      sources: sources,
      snapshots: snapshots,
      providers: views.stream,
    );
    final states = listenToFeed(container);
    views.add(const HomeProviders([homeCs]));
    await settle(tester);
    expect(snapshots.holds, hasLength(1));

    // None chosen while the read runs: the build is disposed.
    await container.read(homeChoiceProvider.notifier).chooseNothing();
    await settle(tester);
    expect(container.read(homeFeedProvider), const HomeFeedIdle(nothing: true));
    final heard = states.length;

    snapshots.holds.single.complete();
    await settle(tester);
    expect(container.read(homeFeedProvider), const HomeFeedIdle(nothing: true));
    expect(states, hasLength(heard), reason: 'nothing more is written');
    expect(sources.calls, isEmpty, reason: 'nothing is asked');
  });

  feedTestMoving('a refresh that fails with nothing landed changes nothing: '
      'the sections, the phase and fetchedAt stay', (tester, at) async {
    final sources = FakeHomeSources();
    final views = homeViews();
    final container = homeContainer(
      preferences: await chosen(homeCs),
      sources: sources,
      snapshots: _Snapshots(),
      providers: views.stream,
    );
    listenToFeed(container);
    views.add(const HomeProviders([homeCs]));
    await settle(tester);
    sources
      ..answer(HomeAnswer(0, [liveSection('A', homeCs)]))
      ..close();
    await settle(tester);
    expect(shownIn(container).fetchedAt, ten);

    // An hour on, a new registration's refresh fails with nothing landed.
    at(ten.add(const Duration(hours: 1)));
    final updated = entryOf(homeCs, registration: '1.1.0');
    views.add(HomeProviders([updated]));
    await settle(tester);
    expect(sources.calls, hasLength(2));
    expect(sources.calls.last.priority, CallPriority.background);
    sources.fail(ExtensionTimedOut(homeCs.plugin, const Duration(seconds: 60)));
    await settle(tester);
    expect(
      container.read(homeFeedProvider),
      HomeFeedShown(
        providerId: homeCs.id,
        name: 'Home Provider',
        provider: updated,
        sections: [liveSection('A', homeCs)],
        phase: HomeFeedPhase.loaded,
        fetchedAt: ten,
      ),
    );
  });

  feedTestMoving('a refresh that lands nothing, with no failure, ends as a '
      'load does: nothing to show, loaded, fetchedAt set', (tester, at) async {
    final sources = FakeHomeSources();
    final views = homeViews();
    final container = homeContainer(
      preferences: await chosen(homeCs),
      sources: sources,
      snapshots: _Snapshots(),
      providers: views.stream,
    );
    listenToFeed(container);
    views.add(const HomeProviders([homeCs]));
    await settle(tester);
    sources
      ..answer(HomeAnswer(0, [liveSection('A', homeCs)]))
      ..close();
    await settle(tester);

    // An hour on, a new registration's refresh answers nothing, cleanly.
    final eleven = ten.add(const Duration(hours: 1));
    at(eleven);
    final updated = entryOf(homeCs, registration: '1.1.0');
    views.add(HomeProviders([updated]));
    await settle(tester);
    expect(sources.calls, hasLength(2));
    sources.close();
    await settle(tester);
    expect(
      container.read(homeFeedProvider),
      HomeFeedShown(
        providerId: homeCs.id,
        name: 'Home Provider',
        provider: updated,
        phase: HomeFeedPhase.loaded,
        fetchedAt: eleven,
      ),
    );
  });

  feedTest('a new registration with no fetch running refreshes at '
      'background, at once', (tester) async {
    // A SkyStream plugin registered anew, and a CloudStream plugin whose
    // runtime registered its new version, each once Home has loaded.
    for (final (provider, next) in [(alphaBase, '2'), (homeCs, '1.1.0')]) {
      final sources = FakeHomeSources();
      final views = homeViews();
      final container = homeContainer(
        preferences: await chosen(provider),
        sources: sources,
        snapshots: _Snapshots(),
        providers: views.stream,
      );
      listenToFeed(container);
      views.add(HomeProviders([provider]));
      await settle(tester);
      sources
        ..answer(HomeAnswer(0, [liveSection('A', provider)]))
        ..close();
      await settle(tester);
      expect(sources.calls, hasLength(1), reason: provider.id);
      expect(shownIn(container).phase, HomeFeedPhase.loaded);

      final updated = entryOf(provider, registration: next);
      views.add(HomeProviders([updated]));
      await settle(tester);
      expect(sources.calls, hasLength(2), reason: provider.id);
      final refresh = sources.calls.last;
      expect(refresh.provider, updated, reason: provider.id);
      expect(refresh.priority, CallPriority.background, reason: provider.id);
      expect(refresh.from, 0, reason: provider.id);
      expect(shownIn(container).phase, HomeFeedPhase.loaded);
      expect(shownIn(container).sections, [liveSection('A', provider)]);
    }
  });

  feedTest('a Retry while restoring loads only once the snapshot read has '
      'ended', (tester) async {
    final sources = FakeHomeSources();
    final views = homeViews();
    final held = Completer<void>();
    final snapshots = _Snapshots()
      ..hold = held
      ..stored[homeCs.id] = snapshotOf(homeCs, [storedSection('A', homeCs)]);
    final container = homeContainer(
      preferences: await chosen(homeCs),
      sources: sources,
      snapshots: snapshots,
      providers: views.stream,
    );
    listenToFeed(container);
    views.add(const HomeProviders([homeCs]));
    await settle(tester);
    expect(shownIn(container).phase, HomeFeedPhase.restoring);

    container.read(homeFeedProvider.notifier).retry();
    await settle(tester);
    expect(sources.calls, isEmpty, reason: 'the snapshot is still being read');
    expect(shownIn(container).phase, HomeFeedPhase.restoring);

    held.complete();
    await settle(tester);
    expect(sources.calls, hasLength(1));
    expect(sources.calls.single.priority, CallPriority.onScreen);
    expect(
      shownIn(container),
      HomeFeedShown(
        providerId: homeCs.id,
        name: 'Home Provider',
        provider: homeCs,
        sections: [storedSection('A', homeCs)],
        phase: HomeFeedPhase.loading,
        load: HomeLoad.quiet,
      ),
    );
  });

  feedTest('an error of the view changes nothing', (tester) async {
    final sources = FakeHomeSources();
    final views = homeViews();
    final container = homeContainer(
      preferences: await chosen(homeCs),
      sources: sources,
      snapshots: _Snapshots(),
      providers: views.stream,
    );
    listenToFeed(container);
    views.add(const HomeProviders([homeCs]));
    await settle(tester);
    sources
      ..answer(HomeAnswer(0, [liveSection('A', homeCs)]))
      ..close();
    await settle(tester);
    final loaded = container.read(homeFeedProvider);

    views.addError(StateError('the view failed'));
    await settle(tester);
    expect(container.read(homeFeedProvider), loaded);
    expect(sources.calls, hasLength(1));

    // The view's next value is heard as before.
    final renamed = entryOf(homeCs, name: 'Home Provider II');
    views.add(HomeProviders([renamed]));
    await settle(tester);
    expect(shownIn(container).name, 'Home Provider II');
    expect(sources.calls, hasLength(1));
  });

  feedTest('a stored snapshot of 25 sections shows its first 24', (
    tester,
  ) async {
    final sources = FakeHomeSources();
    final views = homeViews();
    final container = homeContainer(
      preferences: await chosen(homeCs),
      sources: sources,
      providers: views.stream,
    );
    // Saved through the store directly, which bounds bytes, not sections.
    final stored = [
      for (var s = 1; s <= 25; s++) storedSection('S$s', homeCs, 1),
    ];
    await _store(container, homeCs, stored);
    listenToFeed(container);
    await settle(tester);
    expect(shownIn(container).sections, stored.take(24).toList());
    expect(shownIn(container).phase, HomeFeedPhase.waiting);
  });
}
