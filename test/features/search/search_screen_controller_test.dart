// Plan 3G (Task 3G-7; Ruling 3G-9, with Rulings 3G-37, 3G-38, 3G-48, 3G-52,
// 3G-54 and 3G-55; Task 3G-13's Ruling 3G-56), over plan 2J's cases (Task
// 2J-7; Rulings 2J-5, 2J-6 and 2J-22 (7); Ruling 2J-23's I4): the search
// screen's controller. It listens, and never watches, to the search's holder
// (SearchResults, Ruling 3G-7), the searchable-providers view and the
// history, and makes Search's view state of them a microtask after it hears
// them:
// - **The phases:** searching while a section in scope searches; then done
//   with any results, none when every section in scope answered none or none
//   is in scope, offline only when every section in scope failed offline,
//   failed otherwise, and failed too for a query over a view that failed
//   before it gave any; noExtensions while the picker's entries (the view's,
//   Nuvio's left out with no TMDB key) are none and the query has no
//   section; safeStart under safe start.
// - **The scope:** the sections, the shown ones, the summary and the check
//   rows are those in scope.
// - **What a person does:** submit and pick run the holder's query and write
//   the history, a blank one neither, and a failed write is logged by its
//   type alone; setText makes the panel's recents; restore runs the field's
//   kept query over an empty holder, with no history.
// - **The suggestions** (Task 3G-8; Ruling 3G-10): setText listens to the
//   field's text's suggestion member, closing the last text's, so typing fast
//   asks once, for the last text; the panel shows them without a shown
//   recent's repeat. Under a cover nothing is asked: the member's wait stops
//   and is made again at the pop, and a text told under the cover makes its
//   member at the pop.
// - **A drop:** droppedState reads as not known yet. The rebuilt empty state
//   runs the kept query once, a microtask on, through the holder, with no
//   history, and only while the controller is watched: under a covering page
//   the run waits for the controller's own return.
// - **View all** (Task 3G-9; Ruling 3G-11): viewAll pushes the section's
//   Search-section grid through the app's navigator, faked, of the holder's
//   query and named for the section's provider.
// - **A clear** (plan 3T, Task 3T-4; Rulings 3T-10 and 3T-22): Back's on a
//   TV. At once it keeps a blank query, empties the panel's text and
//   suggestions, closes the suggestions' subscription and clears the holder.
//   It writes no history; after it a drop owes no run and a return runs
//   nothing; and nothing it leaves or raises holds the made-up key.
//
// The runtimes are faked at the provider level: searchSourcesProvider gives a
// SearchSources whose answers the case gives, searchableProvidersProvider the
// views of the case's stream, extensionSchedulerProvider a real LaneScheduler
// with fixed lanes, hostChecksProvider host checks the case sets,
// memoryPressureBusProvider a bus of the case's own, and tmdbClientProvider
// 3A's client over a scripted network, with no key unless a case sets one, so
// that a text's suggestion member answers none at once. The history is faked:
// its lists are the case's, and each write is noted, never stored, then fails
// should the case say so. The suggestion cases run under fake time
// (fakeAsync), their rig made inside it. The screen shows while a listener of
// the controller holds, and a page covers it while that listener is paused, as
// Flutter's ticker mode pauses the screen's watch; one case builds that tree
// for real. A weak listener of the controller and one of the holder hear
// what each gives, neither keeping it listened to nor building it, so a
// drop's case reads nothing that would build the holder again. Every
// provider, title, query and host is made up.
library;

import 'dart:async';

import 'package:clock/clock.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart'
    show ExtensionSystem, MemoryPressureLevel, ProviderTitle, SearchSectionGrid;
import 'package:sky_extensions/sky_extensions.dart'
    show
        ExtensionCancelled,
        ExtensionNeedsPerson,
        ExtensionNetworkFailed,
        ExtensionTimedOut,
        LaneLimits;
import 'package:sky_test/sky_test.dart' show ScriptedAnswer;
import 'package:skystream/common/extensions/failure_reason.dart';
import 'package:skystream/common/extensions/host_checks.dart'
    show HostCheck, HostCheckState, checkSourceOfProvider, hostChecksProvider;
import 'package:skystream/common/extensions/search_fan_out.dart';
import 'package:skystream/common/extensions/search_sources.dart' show SearchHit;
import 'package:skystream/common/extensions/searchable_providers.dart';
import 'package:skystream/common/lifecycle/memory_pressure.dart'
    show MemoryPressureBus, memoryPressureBusProvider;
import 'package:skystream/common/metadata/search_suggestions.dart';
import 'package:skystream/common/navigation/app_navigator_provider.dart';
import 'package:skystream/common/search/search_checks.dart';
import 'package:skystream/common/search/search_history.dart';
import 'package:skystream/common/search/search_results.dart';
import 'package:skystream/common/search/search_choice.dart';
import 'package:skystream/common/search/search_scope.dart';
import 'package:skystream/common/search/search_summary.dart';
import 'package:skystream/core/logger/app_logger.dart' show talker;
import 'package:skystream/features/search/application/search_screen_controller.dart';
import 'package:skystream/features/search/application/search_view_state.dart';

import '../../support/fake_connection.dart';
import '../../support/search_fakes.dart';
import '../../support/test_logging.dart' show expectLogHoldsNone;
import '../developer/support/fakes.dart' show FakeNavigator;
import 'support/held_search.dart' show heldSearch, heldSearchState;

/// The lanes of every case unless it says otherwise: two JavaScript slots,
/// one CloudStream slot.
const _lanes = LaneLimits(js: 2, cloudstream: 1, http: 4);

/// When the check case's query is submitted.
final _at = DateTime.utc(2026, 12, 4, 9);

/// A case's providers: the controller over the search's holder, over
/// [fake]'s answers, the views the case gives ([give]), a scheduler of
/// [lanes], a memory-pressure bus of the case's own, the host checks the
/// case sets ([checks]), the history faked ([history]) and TMDB's client over
/// a scripted network ([tmdb]), with no key until the case sets one. The
/// search screen shows while the case's own listener holds ([show]); a page
/// covers it while that listener is paused ([cover]), until it is resumed
/// ([uncover]).
final class _Rig {
  _Rig({
    LaneLimits lanes = _lanes,
    Stream<SearchableProviders>? views,
    List<Override> overrides = const [],
  }) : bus = _bus() {
    addTearDown(_views.close);
    addTearDown(history.close);
    container = ProviderContainer.test(
      overrides: [
        ...searchOverrides(
          sources: fake,
          views: views ?? _views.stream,
          limits: lanes,
        ),
        memoryPressureBusProvider.overrideWithValue(bus),
        hostChecksProvider.overrideWithValue(checks),
        searchHistoryProvider.overrideWith(() => _History(history)),
        tmdb.override,
        ...overrides,
      ],
    );
    container.listen<SearchResultsState>(
      searchResultsProvider,
      (_, next) => held.add(next),
      weak: true,
    );
  }

  final fake = FakeSearchSources();
  final checks = FakeSearchHostChecks();
  final history = _HistoryLog();
  final tmdb = KeyedTmdb(key: '');
  final MemoryPressureBus bus;
  final _views = StreamController<SearchableProviders>.broadcast();
  late final ProviderContainer container;

  /// Every state the controller gave while the screen showed, in order, each
  /// build's first among them: [show]'s weak listener, added before its
  /// watch, hears that too.
  final states = <SearchViewState>[];

  /// Every state the holder gave, in order, its first build's among them.
  final held = <SearchResultsState>[];

  ProviderSubscription<SearchViewState>? _screen;

  /// The weak listener that notes [states], from [show] to [leave].
  ProviderSubscription<SearchViewState>? _noting;

  /// The controller, as the screen's [show] made it.
  late SearchScreenController controller;

  /// The search screen shows: its watch of the controller, a new controller
  /// after a [leave], with the weak listener noting [states] added first.
  void show() {
    _noting ??= container.listen<SearchViewState>(
      searchScreenControllerProvider,
      (_, next) => states.add(next),
      weak: true,
    );
    _screen = container.listen<SearchViewState>(
      searchScreenControllerProvider,
      (_, _) {},
    );
    controller = container.read(searchScreenControllerProvider.notifier);
  }

  /// A page covers the screen: its watch paused, as its ticker mode pauses
  /// it.
  void cover() => _screen!.pause();

  /// The page is popped: the screen's watch resumed.
  void uncover() => _screen!.resume();

  /// The screen goes, as a switch of tabs makes it go: its watch closes, and
  /// so does the weak listener noting [states], so nothing listens to the
  /// auto-dispose controller and Riverpod disposes it, its kept query and
  /// text with it (3G-7's review, Minor 4). The next [show] makes a new one.
  void leave() {
    _screen?.close();
    _screen = null;
    _noting?.close();
    _noting = null;
  }

  /// The controller's state, read through the screen's watch.
  SearchViewState get state => _screen!.read();

  /// The view of [entries] comes, and is heard.
  Future<void> give(List<SearchableProvider> entries) async {
    put(entries);
    await pumpEventQueue();
  }

  /// The view of [entries] comes: a widget case pumps it.
  void put(List<SearchableProvider> entries) => putView(viewOf(entries));

  /// [view] comes, as a case made it.
  void putView(SearchableProviders view) => _views.add(view);

  /// Tells [bus] a warning at [level], with talker's line kept off the
  /// console.
  void warn(MemoryPressureLevel level) => _quietly(() => bus.emit(level));
}

/// What the faked history was asked, and the lists it gives ([give]).
final class _HistoryLog {
  /// Each query added, in order.
  final added = <String>[];

  /// Each query removed, in order.
  final removed = <String>[];

  /// How many times it was cleared.
  var cleared = 0;

  /// What each write throws once it is noted, should a case set it: no
  /// write is stored then.
  Object? failWith;

  final _lists = StreamController<List<String>>.broadcast();

  /// Throws [failWith], should a case have set it.
  void _fail() {
    if (failWith case final Object failure) throw failure;
  }

  /// Gives [queries], newest first, as the store would, and lets them be
  /// heard.
  Future<void> give(List<String> queries) async {
    _lists.add(List.unmodifiable(queries));
    await pumpEventQueue();
  }

  /// Gives [queries], newest first, as the store would: a case under fake
  /// time flushes them.
  void put(List<String> queries) => _lists.add(List.unmodifiable(queries));

  Future<void> close() => _lists.close();
}

/// The search history, faked: its lists are [log]'s, and each write is noted
/// in [log], never stored.
final class _History extends SearchHistory {
  _History(this.log);

  final _HistoryLog log;

  @override
  Stream<List<String>> build() => log._lists.stream;

  @override
  Future<void> add(String query) async {
    log.added.add(query);
    log._fail();
  }

  @override
  Future<void> remove(String query) async {
    log.removed.add(query);
    log._fail();
  }

  @override
  Future<void> clear() async {
    log.cleared++;
    log._fail();
  }
}

/// A history write's failure, made up: its text names nothing but its type.
final class _HistoryWriteFailure implements Exception {
  const _HistoryWriteFailure();
}

/// A made-up TMDB key. No real key reaches a test, and no case prints it.
const _tmdbKey = 'made-up-3g8-key-0451';

/// [entry]'s section, standing at [status], with [hits] titles.
SearchSection _section(
  SearchableProvider entry,
  SearchSectionStatus status, {
  int hits = 0,
  int? landed,
  FailureReason? failure,
}) => SearchSection(
  provider: entry,
  status: status,
  landed: landed,
  failure: failure,
  hits: [
    for (var index = 0; index < hits; index++)
      SearchHit(
        title: 'Title $index',
        target: ProviderTitle(
          entry.plugin,
          'https://site.test/${entry.plugin.id}/$index',
          name: 'Title $index',
        ),
      ),
  ],
);

/// The ids of [sections], in their order.
List<String> _ids(List<SearchSection> sections) => [
  for (final section in sections) section.provider.id,
];

List<String> _titles(SearchSection section) => [
  for (final hit in section.hits) hit.title,
];

/// [entry]'s check source, as the holder takes it (Ruling 3D-32(c)).
String _sourceOf(SearchableProvider entry) =>
    checkSourceOfProvider(entry.plugin, entry.provider);

/// [host]'s check, wanting a person since a minute after [_at], met by
/// requests of [sources].
HostCheck _check(String host, Set<String> sources) {
  final metAt = _at.add(const Duration(minutes: 1));
  return HostCheck(
    host: host,
    state: HostCheckState.needsPerson,
    since: metAt,
    metAt: metAt,
    sources: sources,
  );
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

/// A route of [child] that comes and goes with no transition.
PageRouteBuilder<void> _page(Widget child) => PageRouteBuilder<void>(
  pageBuilder: (_, _, _) => child,
  transitionDuration: Duration.zero,
  reverseTransitionDuration: Duration.zero,
);

/// The search screen as its controller sees it: a widget that reads its
/// size, as a layout does, and watches the controller.
final class _Screen extends ConsumerWidget {
  const _Screen();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    MediaQuery.sizeOf(context);
    ref.watch(searchScreenControllerProvider);
    return const SizedBox();
  }
}

/// Submits "dune" over a and b, gives a's answer, and leaves b searching:
/// two searches asked, one history row added. Answers a and b.
Future<(SearchableProvider, SearchableProvider)> _searching(_Rig rig) async {
  final a = skyEntry('com.a');
  final b = skyEntry('com.b');
  await rig.give([a, b]);
  rig.controller.submit('dune');
  await pumpEventQueue();
  rig.fake.searchOf(a).answer(['Dune']);
  await pumpEventQueue();
  return (a, b);
}

void main() {
  test('searching while a section in scope searches, then done with any '
      'results', () async {
    final rig = _Rig()..show();
    final a = skyEntry('com.a');
    final b = skyEntry('com.b');
    await rig.give([a, b]);
    expect(rig.state.phase, SearchPhase.idle);

    rig.controller.submit('dune');
    await pumpEventQueue();
    expect(rig.state.phase, SearchPhase.searching);
    rig.fake.searchOf(a).answer(['Dune']);
    await pumpEventQueue();
    expect(rig.state.phase, SearchPhase.searching, reason: 'b searches');

    // b out of the scope, its call running on: a's results are all the
    // scope waits for.
    rig.controller.chooseProvider(a);
    await pumpEventQueue();
    expect(rig.state.phase, SearchPhase.done);
    rig.controller.chooseProvider(null);
    await pumpEventQueue();
    expect(
      rig.state.phase,
      SearchPhase.searching,
      reason: 'b in the scope again, still searching',
    );

    rig.fake.searchOf(b).answer(const []);
    await pumpEventQueue();
    expect(rig.state.phase, SearchPhase.done, reason: "a's results, b none");
  });

  test('with nothing found, none when every section answered none, and failed '
      'otherwise, a mix with none and a server out of reach included; offline, '
      'whatever they say, when the device has no connection', () async {
    final device = FakeConnection()..use();
    final rig = _Rig()..show();
    final a = skyEntry('com.a');
    final b = skyEntry('com.b');
    await rig.give([a, b]);

    void none(FakeSearch search) => search.answer(const []);
    void results(FakeSearch search) => search.answer(['Dune']);
    void offline(FakeSearch search) => search.fail(
      ExtensionNetworkFailed(search.provider.plugin, 'made-up cause'),
    );
    void timeout(FakeSearch search) => search.fail(
      ExtensionTimedOut(search.provider.plugin, const Duration(seconds: 30)),
    );
    void cancelled(FakeSearch search) =>
        search.fail(ExtensionCancelled(search.provider.plugin));

    for (final (why, first, second, connected, alone) in [
      ('both none', none, none, SearchPhase.none, SearchPhase.offline),
      ('both out of reach', offline, offline, SearchPhase.failed, null),
      ('none, out of reach', none, offline, SearchPhase.failed, null),
      ('out of reach, none', offline, none, SearchPhase.failed, null),
      ('none, a timeout', none, timeout, SearchPhase.failed, null),
      ('cut short', offline, cancelled, SearchPhase.failed, null),
      ('results', results, offline, SearchPhase.done, SearchPhase.done),
    ]) {
      for (final away in [false, true]) {
        device.offline = away;
        rig.controller.submit('dune');
        await pumpEventQueue();
        first(rig.fake.searchOf(a));
        second(rig.fake.searchOf(b));
        await pumpEventQueue();
        expect(
          rig.state.phase,
          away ? alone ?? SearchPhase.offline : connected,
          reason: '$why, ${away ? 'no connection' : 'connected'}',
        );
      }
    }
  });

  test('the device is asked once a query, when its last section has ended, and '
      'it searches until the answer is here; a Retry asks anew', () async {
    final device = FakeConnection()
      ..holds = true
      ..use();
    final rig = _Rig()..show();
    final a = skyEntry('com.a');
    final b = skyEntry('com.b');
    await rig.give([a, b]);
    rig.controller.submit('dune');
    await pumpEventQueue();
    rig.fake.searchOf(a).answer(const []);
    await pumpEventQueue();
    expect(device.asks, 0, reason: 'b searches');
    rig.fake
        .searchOf(b)
        .fail(ExtensionNetworkFailed(b.plugin, 'made-up cause'));
    await pumpEventQueue();
    expect(device.asks, 1);
    expect(rig.state.phase, SearchPhase.searching);
    // The recents and the panel change the view, and ask nothing.
    rig.controller.setText('dun');
    await pumpEventQueue();
    expect(device.asks, 1);
    device.land(offline: true);
    await pumpEventQueue();
    expect(rig.state.phase, SearchPhase.offline);

    rig.controller.retryFailed();
    await pumpEventQueue();
    expect(rig.state.phase, SearchPhase.searching);
    rig.fake
        .searchOf(b)
        .fail(ExtensionNetworkFailed(b.plugin, 'made-up cause'));
    await pumpEventQueue();
    expect(device.asks, 2);
    device.land(offline: false);
    await pumpEventQueue();
    expect(rig.state.phase, SearchPhase.failed);
  });

  test("the device's answer to an earlier query is nobody's", () async {
    final device = FakeConnection()
      ..holds = true
      ..use();
    final rig = _Rig()..show();
    final a = skyEntry('com.a');
    final b = skyEntry('com.b');
    await rig.give([a, b]);
    Future<void> endsWithNothing(String query) async {
      rig.controller.submit(query);
      await pumpEventQueue();
      rig.fake.searchOf(a).answer(const []);
      rig.fake.searchOf(b).answer(const []);
      await pumpEventQueue();
    }

    await endsWithNothing('dune');
    rig.controller.submit('meadow');
    await pumpEventQueue();
    device.land(offline: true);
    await pumpEventQueue();
    expect(rig.state.phase, SearchPhase.searching, reason: 'another query');
    rig.fake.searchOf(a).answer(const []);
    rig.fake.searchOf(b).answer(const []);
    await pumpEventQueue();
    expect(device.asks, 2);

    // The one provider chosen meanwhile: the device is being asked already.
    rig.controller.chooseProvider(a);
    await pumpEventQueue();
    expect(rig.state.phase, SearchPhase.searching);
    expect(device.asks, 2);
    device.land(offline: false);
    await pumpEventQueue();
    expect(rig.state.phase, SearchPhase.none);
  });

  test(
    'a scope with no section in the query reads none, never searching',
    () async {
      // Ruling 3G-55: the TMDB key is set after a query, then Nuvio's entry is
      // picked. The query has no section of Nuvio's, as the key was missing as
      // its entry came into the query's view, so its scope holds none, and
      // nothing is asked for it.
      final rig = _Rig();
      rig.fake.canSearchTmdb = false;
      rig.show();
      final a = skyEntry('com.a');
      await rig.give([a, nuvioEntry]);
      rig.controller.submit('dune');
      await pumpEventQueue();
      rig.fake.searchOf(a).answer(['Dune']);
      await pumpEventQueue();
      expect(_ids(rig.state.sections), [a.id]);
      expect(rig.state.providers, [a]);
      expect(rig.state.phase, SearchPhase.done);

      // A page over Search sets the key, and is popped: the picker offers
      // Nuvio's entry, the query still has no section of it.
      rig.cover();
      rig.fake.canSearchTmdb = true;
      rig.uncover();
      await pumpEventQueue();
      expect(rig.state.providers, [a, nuvioEntry]);
      expect(_ids(rig.held.last.sections), [a.id]);

      final from = rig.states.length;
      rig.controller.chooseProvider(nuvioEntry);
      await pumpEventQueue();
      final scoped = rig.state;
      expect(scoped.choice, onlyOf(nuvioEntry));
      expect(scoped.sections, isEmpty);
      expect(scoped.shown, isEmpty);
      expect(scoped.summary, const SearchSummary(providers: 0, answered: 0));
      expect(scoped.phase, SearchPhase.none);
      final since = [for (final state in rig.states.skip(from)) state.phase];
      expect(since, isNotEmpty);
      expect(since, isNot(contains(SearchPhase.searching)));
      expect(rig.fake.tmdb, isEmpty, reason: 'TMDB is asked nothing');
      expect(rig.fake.asked, [a.id]);

      // All again: a's results.
      rig.controller.chooseProvider(null);
      await pumpEventQueue();
      expect(_ids(rig.state.sections), [a.id]);
      expect(rig.state.phase, SearchPhase.done);
    },
  );

  test('a view whose first event is an error reads failed once a query is '
      'submitted, never searching, until a value comes', () async {
    // Ruling 3G-56 (Task 3G-13, by Ruling 3G-65): no provider can be listed,
    // so nothing can be searched, and the query would read searching for
    // ever.
    final views = StreamController<SearchableProviders>.broadcast();
    addTearDown(views.close);
    final rig = _Rig(views: views.stream)..show();
    views.addError(StateError('made-up view failure'));
    await pumpEventQueue();
    expect(rig.state.phase, SearchPhase.idle, reason: 'no query yet');
    expect(rig.state.providers, isEmpty);

    final from = rig.states.length;
    rig.controller.submit('dune');
    await pumpEventQueue();
    expect(rig.state.query, 'dune');
    expect(rig.state.phase, SearchPhase.failed);
    expect(rig.state.sections, isEmpty, reason: 'no provider to search');
    final since = [for (final state in rig.states.skip(from)) state.phase];
    expect(since, isNotEmpty);
    expect(since, isNot(contains(SearchPhase.searching)));
    expect(rig.fake.asked, isEmpty);

    // A second submit, as the failed state's Retry makes with no section:
    // failed again, never searching.
    final again = rig.states.length;
    rig.controller.submit('dune');
    await pumpEventQueue();
    expect(rig.state.phase, SearchPhase.failed);
    expect([
      for (final state in rig.states.skip(again)) state.phase,
    ], isNot(contains(SearchPhase.searching)));

    // The view comes after all: the query searches its providers.
    final a = skyEntry('com.a');
    views.add(viewOf([a]));
    await pumpEventQueue();
    expect(_ids(rig.state.sections), [a.id]);
    expect(rig.state.phase, SearchPhase.searching);
    rig.fake.searchOf(a).answer(['Dune']);
    await pumpEventQueue();
    expect(rig.state.phase, SearchPhase.done);

    // A query submitted before the view's first event reads searching, as
    // the view may still come; the error that comes then reads failed.
    final late = StreamController<SearchableProviders>.broadcast();
    addTearDown(late.close);
    final early = _Rig(views: late.stream)..show();
    early.controller.submit('dune');
    await pumpEventQueue();
    expect(early.state.query, 'dune');
    expect(
      early.state.phase,
      SearchPhase.searching,
      reason: 'no event yet: the view may still come',
    );
    late.addError(StateError('made-up view failure'));
    await pumpEventQueue();
    expect(early.state.phase, SearchPhase.failed);
    expect(early.state.sections, isEmpty, reason: 'no provider to search');
    expect(early.fake.asked, isEmpty);
  });

  test('shown holds the sections that have landed, in the order they did, then '
      'those that search, in source order', () async {
    final rig = _Rig(overrides: [heldSearch])..show();
    final entries = [for (final name in 'abcdefg'.split('')) skyEntry(name)];
    await rig.give(entries);
    final [a, b, c, d, e, f, g] = entries;
    const searching = SearchSectionStatus.searching;
    const results = SearchSectionStatus.results;
    SearchResultsState query([SearchableProvider? only]) => SearchResultsState(
      query: 'dune',
      scope: only == null ? const SearchScope.all() : onlyScopeOf(only),
      generation: 1,
      sections: [
        _section(a, searching),
        _section(b, results, hits: 1, landed: 3),
        _section(c, SearchSectionStatus.none),
        // Cut short with titles, it is asked again, and stands where they did.
        _section(d, searching, landed: 1),
        _section(e, searching),
        _section(f, results, hits: 2, landed: 2),
        _section(g, SearchSectionStatus.failed),
      ],
    );
    rig.container.read(heldSearchState.notifier).give(query());
    await pumpEventQueue();
    expect(_ids(rig.state.shown), [d.id, f.id, b.id, a.id, e.id]);
    // The chips', the summary's and the checks' order is the source's.
    expect(_ids(rig.state.sections), [for (final entry in entries) entry.id]);
    rig.container.read(heldSearchState.notifier).give(query(b));
    await pumpEventQueue();
    expect(_ids(rig.state.shown), [b.id]);
  });

  test('shown holds the searching sections, those with results and those cut '
      'short with hits', () async {
    // The fan-out ends no cut-short section with hits today: the holder's
    // state is the case's.
    final rig = _Rig(overrides: [heldSearch])..show();
    final entries = [for (final name in 'abcdef'.split('')) skyEntry(name)];
    await rig.give(entries);
    final [a, b, c, d, e, f] = entries;
    rig.container
        .read(heldSearchState.notifier)
        .give(
          SearchResultsState(
            query: 'dune',
            generation: 1,
            sections: [
              _section(a, SearchSectionStatus.results, hits: 2),
              _section(b, SearchSectionStatus.none),
              _section(
                c,
                SearchSectionStatus.failed,
                failure: FailureReason.timeout,
              ),
              _section(d, SearchSectionStatus.searching),
              _section(e, SearchSectionStatus.cutShort, hits: 1),
              _section(f, SearchSectionStatus.cutShort),
            ],
          ),
        );
    await pumpEventQueue();
    expect(_ids(rig.state.shown), [a.id, d.id, e.id]);
    expect(_ids(rig.state.sections), [a.id, b.id, c.id, d.id, e.id, f.id]);

    // Only one provider: the one shown, should it stand.
    rig.container
        .read(heldSearchState.notifier)
        .give(
          SearchResultsState(
            query: 'dune',
            scope: onlyScopeOf(e),
            generation: 1,
            sections: rig.held.last.sections,
          ),
        );
    await pumpEventQueue();
    expect(_ids(rig.state.shown), [e.id]);
    expect(_ids(rig.state.sections), [e.id]);
    // Ruling 3G-57: a section cut short with hits counts as results, so the
    // query in its scope is done, never failed.
    expect(rig.state.phase, SearchPhase.done, reason: 'cut short with hits');

    // Only f, cut short with none: no results, so a failure.
    rig.container
        .read(heldSearchState.notifier)
        .give(
          SearchResultsState(
            query: 'dune',
            scope: onlyScopeOf(f),
            generation: 1,
            sections: rig.held.last.sections,
          ),
        );
    await pumpEventQueue();
    expect(_ids(rig.state.shown), isEmpty);
    expect(rig.state.phase, SearchPhase.failed, reason: 'cut short, no hits');
  });

  test(
    'away holds a failed section whose provider then left the view, and '
    'one whose provider failed to load, as it holds a cut-short one',
    () async {
      // Ruling 3G-62: running one of them again would ask nothing, so its chip
      // offers no Retry. A failed section whose provider is ready is not away,
      // nor is one with results whose provider left.
      final rig = _Rig()..show();
      final a = skyEntry('com.a');
      final b = skyEntry('com.b', state: SearchableState.failed);
      final c = skyEntry('com.c');
      final d = skyEntry('com.d');
      final e = skyEntry('com.e');
      await rig.give([a, b, c, d, e]);
      rig.controller.submit('dune');
      await pumpEventQueue();
      // Two JavaScript slots: a and c first, then d and e.
      rig.fake
          .searchOf(a)
          .fail(ExtensionTimedOut(a.plugin, const Duration(seconds: 30)));
      rig.fake
          .searchOf(c)
          .fail(ExtensionTimedOut(c.plugin, const Duration(seconds: 30)));
      await pumpEventQueue();
      rig.fake.searchOf(d).fail(ExtensionCancelled(d.plugin));
      rig.fake.searchOf(e).answer(['Dune']);
      await pumpEventQueue();
      expect(
        [for (final section in rig.state.sections) section.status],
        [
          SearchSectionStatus.failed,
          SearchSectionStatus.failed,
          SearchSectionStatus.failed,
          SearchSectionStatus.cutShort,
          SearchSectionStatus.results,
        ],
      );
      expect(rig.state.away, {b.id}, reason: "b's provider failed to load");

      // a, d and e leave the view.
      await rig.give([b, c]);
      expect(rig.state.away, {a.id, b.id, d.id});
    },
  );

  test('sections and the summary follow the scope', () async {
    final rig = _Rig()..show();
    final a = skyEntry('com.a');
    final b = skyEntry('com.b');
    final c = skyEntry('com.c');
    await rig.give([a, b, c]);
    rig.controller.submit('dune');
    await pumpEventQueue();
    // Two js slots: c waits until a and b answer, then is asked.
    rig.fake.searchOf(a).answer(['Dune']);
    rig.fake.searchOf(b).answer(const []);
    await pumpEventQueue();
    expect(rig.fake.asked, [a.id, b.id, c.id]);
    expect(rig.state.choice, const SearchChoice());
    expect(_ids(rig.state.sections), [a.id, b.id, c.id]);
    expect(rig.state.summary, const SearchSummary(providers: 3, answered: 2));

    rig.controller.chooseProvider(b);
    await pumpEventQueue();
    expect(rig.state.choice, onlyOf(b));
    expect(_ids(rig.state.sections), [b.id]);
    expect(rig.state.summary, const SearchSummary(providers: 1, answered: 1));
    expect(rig.state.phase, SearchPhase.none);

    rig.controller.chooseProvider(c);
    await pumpEventQueue();
    expect(_ids(rig.state.sections), [c.id]);
    expect(rig.state.summary, const SearchSummary(providers: 1, answered: 0));
    expect(rig.state.summary.ended, isFalse);
    expect(rig.state.phase, SearchPhase.searching);

    rig.controller.chooseProvider(null);
    await pumpEventQueue();
    expect(_ids(rig.state.sections), [a.id, b.id, c.id]);
    expect(rig.state.summary, const SearchSummary(providers: 3, answered: 2));
  });

  test('under Live TV a provider that still loads reads as searching, and with '
      'none left that is live, films and shows are asked', () async {
    final rig = _Rig()..show();
    final films = skyEntry('com.films');
    final loads = skyEntry('com.loads', state: SearchableState.pending);
    final live = skyEntry('com.live', kinds: liveKinds);
    await rig.give([films, live]);
    expect(rig.state.offersLive, isTrue);
    rig.controller.chooseLive(live: true);

    // Every live extension updates at once: the choice, and its pill, stay.
    await rig.give([films, loads]);
    expect(rig.state.offersLive, isTrue);
    rig.controller.submit('news');
    await pumpEventQueue();
    expect(rig.state.choice, const SearchChoice(live: true));
    expect(rig.state.phase, SearchPhase.searching);
    expect(rig.state.sections, isEmpty);
    expect(rig.fake.asked, isEmpty);
    expect(rig.state.summary.ended, isFalse);

    // Loaded as films: there is no Live TV any more, and both are asked.
    await rig.give([films, skyEntry('com.loads')]);
    expect(rig.state.offersLive, isFalse);
    expect(rig.state.choice, const SearchChoice());
    expect(rig.fake.asked, [films.id, 'skystream:com.loads']);
  });

  test('under Live TV a search whose live providers have all answered has not '
      'ended while another plugin loads', () async {
    final rig = _Rig()..show();
    final live = skyEntry('com.live', kinds: liveKinds);
    final films = skyEntry('com.films');
    await rig.give([live, films]);
    rig.controller.chooseLive(live: true);
    await rig.give([
      live,
      films,
      skyEntry('com.loads', state: SearchableState.pending),
    ]);
    rig.controller.submit('news');
    await pumpEventQueue();
    rig.fake.searchOf(live).answer(const []);
    await pumpEventQueue();
    expect(rig.state.phase, SearchPhase.searching);
    expect(
      rig.state.summary,
      const SearchSummary(providers: 1, answered: 1, more: true),
    );
    expect(rig.state.summary.ended, isFalse);

    await rig.give([live, films, skyEntry('com.loads')]);
    expect(rig.state.summary, const SearchSummary(providers: 1, answered: 1));
    expect(rig.state.phase, SearchPhase.none);
  });

  test('a plugin that updates while its answers are shown leaves no section of '
      'its own behind', () async {
    final rig = _Rig(lanes: const LaneLimits(js: 4, cloudstream: 1, http: 4))
      ..show();
    final film = skyEntry('com.film');
    final one = skyEntry('com.a', sub: 'one');
    final two = skyEntry('com.a', sub: 'two');
    await rig.give([film, one, two]);
    rig.controller.submit('dune');
    await pumpEventQueue();
    for (final entry in [film, one, two]) {
      rig.fake.searchOf(entry).answer(['Dune']);
    }
    await pumpEventQueue();
    await rig.give([film, skyEntry('com.a', state: SearchableState.pending)]);
    await rig.give([film, one, two]);
    expect(_ids(rig.state.sections), [film.id, one.id, two.id]);
    expect(rig.state.summary, const SearchSummary(providers: 3, answered: 3));
    expect(rig.state.phase, SearchPhase.done);
  });

  test("one provider's section is its own, or while its plugin loads and it "
      'has nothing to show, the one that stands in for it', () async {
    final rig = _Rig()..show();
    final anime = skyEntry('com.a', sub: 'anime');
    final loads = skyEntry('com.a', state: SearchableState.pending);
    await rig.give([anime]);
    rig.controller
      ..chooseProvider(anime)
      ..submit('dune');
    await pumpEventQueue();
    expect(rig.state.sections.single.provider.id, anime.id);

    // Its plugin is replaced before it answered.
    await rig.give([loads]);
    expect(rig.state.choice, onlyOf(anime));
    expect(rig.state.sections, hasLength(1));
    expect(rig.state.phase, SearchPhase.searching);

    // Back, asked, and answered; replaced again, its titles stay.
    await rig.give([anime]);
    rig.fake.searchOf(anime).answer(['Dune']);
    await pumpEventQueue();
    expect(rig.state.sections.single.hits.single.title, 'Dune');
    await rig.give([loads]);
    expect(rig.state.sections.single.provider.id, anime.id);
    expect(rig.state.sections.single.hits.single.title, 'Dune');
  });

  test("the view's checks are the holder's: the rows with a section in scope, "
      'each naming its sections in scope', () async {
    final rig = _Rig(lanes: const LaneLimits(js: 4, cloudstream: 1, http: 4))
      ..show();
    final a = skyEntry('com.a');
    final b = skyEntry('com.b');
    final c = skyEntry('com.c');
    final d = skyEntry('com.d');
    await rig.give([a, b, c, d]);
    rig.checks
      ..put(_check('one.site.test', {_sourceOf(a), _sourceOf(b)}))
      ..put(_check('two.site.test', {_sourceOf(c)}));
    withClock(Clock.fixed(_at), () => rig.controller.submit('dune'));
    await pumpEventQueue();
    rig.fake.searchOf(a).fail(ExtensionNeedsPerson(a.plugin, 'one.site.test'));
    rig.fake.searchOf(b).fail(ExtensionNeedsPerson(b.plugin, 'one.site.test'));
    rig.fake.searchOf(c).fail(ExtensionNeedsPerson(c.plugin, 'two.site.test'));
    rig.fake.searchOf(d).answer(['Dune']);
    await pumpEventQueue();
    final one = SearchCheck(
      host: 'one.site.test',
      state: HostCheckState.needsPerson,
      sectionIds: {a.id, b.id},
    );
    final two = SearchCheck(
      host: 'two.site.test',
      state: HostCheckState.needsPerson,
      sectionIds: {c.id},
    );
    expect(rig.held.last.checks, [one, two], reason: "the holder's rows");
    expect(rig.state.checks, [one, two], reason: 'All: every row as it is');

    rig.controller.chooseProvider(a);
    await pumpEventQueue();
    expect(rig.state.checks, [
      SearchCheck(
        host: 'one.site.test',
        state: HostCheckState.needsPerson,
        sectionIds: {a.id},
      ),
    ], reason: "Only a: a's row, narrowed to a; c's row out of the scope");
    expect(rig.held.last.checks, rig.state.checks);

    rig.controller.chooseProvider(d);
    await pumpEventQueue();
    expect(rig.state.checks, isEmpty, reason: 'no row has d in it');

    rig.controller.chooseProvider(null);
    await pumpEventQueue();
    expect(rig.state.checks, [one, two], reason: 'All again: every row');
  });

  test(
    'a section without titles whose site is being checked still searches, '
    "to the eye, and waits at the check while its site needs the person; one "
    'with titles, and one a nameless check met, stand as they ended',
    () async {
      // Plan 3I, decisions 9 and 12.
      final rig = _Rig(lanes: const LaneLimits(js: 4, cloudstream: 1, http: 4))
        ..show();
      final a = skyEntry('com.a');
      final b = skyEntry('com.b');
      final c = skyEntry('com.c');
      final cs = csEntry('Delta');
      await rig.give([a, b, c, cs]);
      void stand(HostCheckState state) => rig.checks
        ..put(hostCheckOf('one.site.test', [a, b, c], state: state))
        ..put(
          hostCheckOf('two.site.test', const [], state: state, nameless: true),
        )
        ..emit();
      stand(HostCheckState.checking);
      withClock(Clock.fixed(checkQueryAt), () => rig.controller.submit('dune'));
      await pumpEventQueue();
      rig.fake.searchOf(a).answer(const []);
      rig.fake.searchOf(b).fail(ExtensionCancelled(b.plugin));
      rig.fake.searchOf(c).answer(['Dune']);
      rig.fake.searchOf(cs).answer(const []);
      await pumpEventQueue();
      List<SearchSectionStatus> statuses() => [
        for (final section in rig.state.sections) section.status,
      ];
      const searching = SearchSectionStatus.searching;
      const none = SearchSectionStatus.none;
      const results = SearchSectionStatus.results;
      expect(statuses(), [searching, searching, results, none]);
      expect(rig.state.atCheck, {a.id, b.id});
      // c has landed: it stands before those that search (decision 6).
      expect(_ids(rig.state.shown), [c.id, a.id, b.id]);
      expect(
        rig.state.summary,
        const SearchSummary(providers: 4, answered: 2, atCheck: 2),
      );
      expect(rig.state.phase, SearchPhase.searching);
      expect(rig.held.last.sections.first.status, none, reason: "the holder's");

      // It needs the person: they stand as they ended, waiting at the check.
      final ended = [
        for (final section in rig.held.last.sections) section.status,
      ];
      stand(HostCheckState.needsPerson);
      await pumpEventQueue();
      expect(statuses(), ended);
      expect(rig.state.atCheck, {a.id, b.id});
      expect(_ids(rig.state.shown), [c.id]);
      expect(rig.state.phase, SearchPhase.done);

      // Nothing more will come of it: no section waits.
      stand(HostCheckState.blocked);
      await pumpEventQueue();
      expect(statuses(), ended);
      expect(rig.state.atCheck, isEmpty);
      expect(rig.state.checks, hasLength(2));
    },
  );

  test('a section that has landed keeps its place as it is asked again and '
      "meets a site's check", () async {
    final rig = _Rig(overrides: [heldSearch])..show();
    final entries = [for (final name in 'abc'.split('')) skyEntry(name)];
    await rig.give(entries);
    final [a, b, c] = entries;
    const results = SearchSectionStatus.results;
    rig.container
        .read(heldSearchState.notifier)
        .give(
          SearchResultsState(
            query: 'dune',
            scope: const SearchScope.all(),
            generation: 1,
            sections: [
              _section(a, results, hits: 1, landed: 3),
              _section(b, SearchSectionStatus.searching, landed: 1),
              _section(c, results, hits: 1, landed: 2),
            ],
            checks: [
              SearchCheck(
                host: 'one.site.test',
                state: HostCheckState.checking,
                sectionIds: {b.id},
              ),
            ],
          ),
        );
    await pumpEventQueue();
    expect(_ids(rig.state.shown), [b.id, c.id, a.id]);
    expect(rig.state.shown.first.status, SearchSectionStatus.searching);
  });

  test('submit adds the trimmed query to history, and a blank one neither '
      'searches nor adds', () async {
    final rig = _Rig()..show();
    final a = skyEntry('com.a');
    await rig.give([a]);

    rig.controller.submit('  dune ');
    expect(rig.history.added, ['dune'], reason: 'trimmed');
    expect(rig.held.last.query, 'dune', reason: "the holder's submit");
    await pumpEventQueue();
    expect(rig.fake.searches.single.query, 'dune');
    expect(rig.state.query, 'dune');
    expect(rig.state.phase, SearchPhase.searching);

    final generation = rig.held.last.generation;
    for (final blank in ['', ' ', '   ', '\t \n']) {
      rig.controller.submit(blank);
      await pumpEventQueue();
    }
    expect(rig.fake.searches, hasLength(1), reason: 'blanks search nothing');
    expect(rig.history.added, ['dune'], reason: 'and add nothing');
    expect(rig.held.last.generation, generation);
    expect(rig.state.query, 'dune');
  });

  test('pick submits the picked query and adds it to history, as submit '
      'does', () async {
    final rig = _Rig()..show();
    final a = skyEntry('com.a');
    await rig.give([a]);
    rig.controller.submit('dune');
    await pumpEventQueue();
    final first = rig.fake.searchOf(a);

    rig.controller.pick(' Dune: Part Two ');
    expect(rig.history.added, ['dune', 'Dune: Part Two']);
    await pumpEventQueue();
    expect(rig.fake.searches.last.query, 'Dune: Part Two');
    expect(first.scope.isCancelled, isTrue, reason: 'the last query ends');
    expect(rig.state.query, 'Dune: Part Two');

    rig.controller.pick('  ');
    await pumpEventQueue();
    expect(rig.fake.searches, hasLength(2), reason: 'a blank pick, nothing');
    expect(rig.history.added, ['dune', 'Dune: Part Two']);
  });

  test('setText gives 10 recents for an empty field and 4 matching while '
      'typing', () async {
    final rig = _Rig()..show();
    await rig.give([skyEntry('com.a')]);
    const history = [
      'Dune',
      'Arrival',
      'Dune: Part Two',
      'Blade Runner',
      'Dunkirk',
      'Interstellar',
      'Sand Dunes',
      'Tenet',
      'Dune Messiah',
      'Memento',
      'Inception',
      'Oppenheimer',
    ];
    await rig.history.give(history);
    expect(rig.state.panel.text, '');
    expect(
      rig.state.panel.recents,
      history.take(10),
      reason: 'an empty field, from the start',
    );

    rig.controller.setText('dun');
    expect(rig.state.panel.text, 'dun');
    expect(rig.state.panel.recents, [
      'Dune',
      'Dune: Part Two',
      'Dunkirk',
      'Dune Messiah',
    ], reason: 'those that start with it, then those that hold it: four');
    expect(rig.state.panel.suggestions, isEmpty);

    rig.controller.setText('sand');
    expect(rig.state.panel.recents, ['Sand Dunes']);

    rig.controller.setText('  ');
    expect(rig.state.panel.recents, history.take(10), reason: 'blank: empty');

    // A history that changes is heard for the text as it stands.
    rig.controller.setText('dun');
    await rig.history.give(['Dune 2', ...history]);
    expect(rig.state.panel.recents, [
      'Dune 2',
      'Dune',
      'Dune: Part Two',
      'Dunkirk',
    ]);
    expect(rig.history.added, isEmpty, reason: 'typing writes nothing');
    expect(rig.fake.searches, isEmpty, reason: 'and searches nothing');
  });

  test("the panel's suggestions are the field's text's, without a shown "
      "recent's repeat", () {
    fakeAsync((async) {
      final rig = _Rig()..show();
      rig.tmdb.key = _tmdbKey;
      rig
        ..put([skyEntry('com.a')])
        ..history.put(const [
          'Dune',
          'Arrival',
          'Dune: Part Two',
          'Dune Messiah',
          'Dunkirk',
          'Dune Again',
        ]);
      async.flushMicrotasks();
      expect(rig.state.panel.suggestions, isEmpty, reason: 'an empty field');

      // Typing: four recents show, and the fifth that matches doesn't.
      rig.tmdb.titles(const [
        'Dune',
        'Dunes of Mars',
        'DUNE: PART TWO',
        'Dune Again',
        'dunkirk',
      ]);
      rig.controller.setText('dun');
      expect(rig.state.panel.recents, [
        'Dune',
        'Dune: Part Two',
        'Dune Messiah',
        'Dunkirk',
      ]);
      expect(
        rig.state.panel.suggestions,
        isEmpty,
        reason: 'none before 350 ms',
      );
      async.elapse(kSearchSuggestionDelay);
      expect(rig.tmdb.asked, ['dun']);
      expect(
        rig.state.panel.suggestions,
        ['Dunes of Mars', 'Dune Again'],
        reason:
            "a shown recent's repeat goes, whatever its case; a recent "
            'not shown stays',
      );

      // The history changes: the suggestions are those the recents shown now
      // don't repeat.
      rig.history.put(const [
        'Dunes of Mars',
        'Dune',
        'Arrival',
        'Dune: Part Two',
        'Dune Messiah',
        'Dunkirk',
        'Dune Again',
      ]);
      async.flushMicrotasks();
      expect(rig.state.panel.recents, [
        'Dunes of Mars',
        'Dune',
        'Dune: Part Two',
        'Dune Messiah',
      ]);
      expect(rig.state.panel.suggestions, ['Dune Again', 'dunkirk']);
      expect(rig.tmdb.asked, ['dun'], reason: 'asking nothing again');

      // A new text: the last text's suggestions go at once, and its own come
      // 350 ms on.
      rig.tmdb.titles(const ['Arrival', 'Arrival of the Stand-in']);
      rig.controller.setText('arr');
      expect(
        rig.state.panel.suggestions,
        isEmpty,
        reason: "the last text's never show for another",
      );
      async.elapse(kSearchSuggestionDelay);
      expect(rig.tmdb.asked, ['dun', 'arr']);
      expect(rig.state.panel.recents, ['Arrival']);
      expect(rig.state.panel.suggestions, ['Arrival of the Stand-in']);

      // Under 2 characters: none at once, and nothing asked.
      rig.controller.setText('a');
      expect(rig.state.panel.suggestions, isEmpty);
      async.elapse(const Duration(seconds: 1));
      expect(rig.tmdb.asked, ['dun', 'arr']);
      expect(
        rig.history.added,
        isEmpty,
        reason: 'a suggestion is never stored',
      );
      expect(rig.fake.searches, isEmpty, reason: 'nor searched');
    });
  });

  test("a new text closes the last text's suggestion subscription, so typing "
      'fast past 350 ms asks once, for the last text', () {
    fakeAsync((async) {
      final rig = _Rig()..show();
      rig.tmdb
        ..key = _tmdbKey
        ..titles(const ['Dune', 'Dune: Part Two']);
      rig.put([skyEntry('com.a')]);
      async.flushMicrotasks();

      // A key each 150 ms: 450 ms of typing, past 350 ms.
      for (final text in const ['d', 'du', 'dun', 'dune']) {
        rig.controller.setText(text);
        async.elapse(const Duration(milliseconds: 150));
      }
      expect(
        rig.tmdb.asked,
        isEmpty,
        reason: "each last text's member went before its 350 ms",
      );
      for (final text in const ['d', 'du', 'dun']) {
        expect(
          rig.container.read(searchSuggestionsProvider(text).exists),
          isFalse,
          reason: 'the member of "$text" is disposed',
        );
      }

      // "dune", told at 450 ms, asks at 800.
      async.elapse(const Duration(milliseconds: 199));
      expect(rig.tmdb.asked, isEmpty);
      async.elapse(const Duration(milliseconds: 1));
      expect(rig.tmdb.asked, ['dune'], reason: 'once, for the last text');
      expect(rig.state.panel.suggestions, ['Dune', 'Dune: Part Two']);
      async.elapse(const Duration(seconds: 5));
      expect(rig.tmdb.asked, ['dune']);
    });
  });

  test(
    'under a cover the suggestions ask nothing: the wait stops and is made '
    'again at the pop, and a text told under the cover waits for the pop',
    () {
      fakeAsync((async) {
        final rig = _Rig()..show();
        rig.tmdb
          ..key = _tmdbKey
          ..titles(const ['Dune'])
          ..titles(const ['Arrival']);
        rig.put([skyEntry('com.a')]);
        async.flushMicrotasks();

        rig.controller.setText('dune');
        async.elapse(const Duration(milliseconds: 200));
        rig.cover();
        async.elapse(const Duration(seconds: 2));
        expect(rig.tmdb.asked, isEmpty, reason: 'the wait stopped under it');
        rig.uncover();
        async.elapse(kSearchSuggestionDelay - const Duration(milliseconds: 1));
        expect(rig.tmdb.asked, isEmpty, reason: 'a fresh 350 ms from the pop');
        async.elapse(const Duration(milliseconds: 1));
        expect(rig.tmdb.asked, ['dune']);
        expect(rig.state.panel.suggestions, ['Dune']);

        // A text told under the cover makes no member there.
        rig.cover();
        async.flushMicrotasks();
        rig.controller.setText('arrival');
        expect(
          rig.state.panel.suggestions,
          isEmpty,
          reason: "the last text's go",
        );
        async.elapse(const Duration(seconds: 2));
        expect(rig.tmdb.asked, [
          'dune',
        ], reason: 'nothing asked under the cover');
        expect(
          rig.container.read(searchSuggestionsProvider('arrival').exists),
          isFalse,
          reason: 'no member made under it',
        );
        rig.uncover();
        async.elapse(kSearchSuggestionDelay - const Duration(milliseconds: 1));
        expect(rig.tmdb.asked, ['dune']);
        async.elapse(const Duration(milliseconds: 1));
        expect(rig.tmdb.asked, [
          'dune',
          'arrival',
        ], reason: '350 ms after the pop');
        expect(rig.state.panel.suggestions, ['Arrival']);
      });
    },
  );

  // Ruling 3G-58: the member is the trimmed text's, the text TMDB's client
  // asks with and keys its memo by; the panel keeps the text as told.
  test("the suggestions follow the typed text trimmed: a space before or "
      'after it keeps its member, its suggestions at once, asked once', () {
    fakeAsync((async) {
      final rig = _Rig()..show();
      rig.tmdb
        ..key = _tmdbKey
        ..titles(const ['Dune', 'Dune: Part Two']);
      rig.put([skyEntry('com.a')]);
      async.flushMicrotasks();

      rig.controller.setText(' dune ');
      expect(
        rig.container.read(searchSuggestionsProvider('dune').exists),
        isTrue,
        reason: "the trimmed text's member",
      );
      expect(
        rig.container.read(searchSuggestionsProvider(' dune ').exists),
        isFalse,
      );
      async.elapse(kSearchSuggestionDelay);
      expect(rig.tmdb.asked, ['dune']);
      expect(rig.state.panel.suggestions, ['Dune', 'Dune: Part Two']);
      expect(rig.state.panel.text, ' dune ', reason: 'the panel keeps it');

      // A space less, or more: the same member, its suggestions kept.
      rig.controller.setText('dune');
      expect(rig.state.panel.suggestions, ['Dune', 'Dune: Part Two']);
      rig.controller.setText('dune  ');
      expect(rig.state.panel.suggestions, [
        'Dune',
        'Dune: Part Two',
      ], reason: 'never blank while the trimmed text stands');
      async.elapse(kSearchSuggestionDelay * 2);
      expect(rig.tmdb.asked, ['dune'], reason: 'asked once');
    });
  });

  // 3G-8's review, M2: the subscription's immediate value, pinned.
  test('a text that comes back in the same turn, its member answered, shows '
      'its suggestions at once and asks nothing again', () {
    fakeAsync((async) {
      final rig = _Rig()..show();
      rig.tmdb
        ..key = _tmdbKey
        ..titles(const ['Dune']);
      rig.put([skyEntry('com.a')]);
      async.flushMicrotasks();
      rig.controller.setText('dune');
      async.elapse(kSearchSuggestionDelay);
      expect(rig.state.panel.suggestions, ['Dune']);

      // A key off and back in one turn: the member of "dune", its listen
      // closed, is not disposed yet, and its answer is heard at once.
      rig.controller
        ..setText('dun')
        ..setText('dune');
      expect(rig.state.panel.suggestions, ['Dune'], reason: 'at once');
      async.elapse(kSearchSuggestionDelay * 2);
      expect(rig.tmdb.asked, ['dune'], reason: 'one request');
      expect(rig.state.panel.suggestions, ['Dune']);
    });
  });

  // 3G's final review, lens A's M1: after a tab return the panel is the
  // field's query's, its recents local, and no suggestion is asked for a text
  // the person didn't type, neither at the return nor at a later pop.
  test("restore sets the panel's text for its recents, and asks no "
      'suggestion for it, at once or at a pop: the suggestions follow only '
      'what the person types', () {
    fakeAsync((async) {
      final rig = _Rig()..show();
      rig.tmdb
        ..key = _tmdbKey
        ..titles(const ['Dune', 'Dunes of Mars']);
      rig
        ..put([skyEntry('com.a')])
        ..history.put(const ['Arrival', 'Dune', 'Tenet', 'Dune: Part Two']);
      async.flushMicrotasks();
      expect(rig.state.panel.text, '');

      rig.controller.restore('dune');
      async.flushMicrotasks();
      expect(rig.state.panel.text, 'dune', reason: "the field's kept query");
      expect(rig.state.panel.recents, [
        'Dune',
        'Dune: Part Two',
      ], reason: 'the recents that match it, as before the leave');
      async.elapse(kSearchSuggestionDelay * 2);
      expect(rig.tmdb.asked, isEmpty, reason: 'no suggestion asked for it');
      expect(rig.state.panel.suggestions, isEmpty);
      expect(
        rig.container.read(searchSuggestionsProvider('dune').exists),
        isFalse,
        reason: 'no member made for a restored text',
      );

      // A page covers the screen and is popped: the controller's return
      // follows no restored text either.
      rig.cover();
      async.flushMicrotasks();
      rig.uncover();
      async.elapse(kSearchSuggestionDelay * 2);
      expect(rig.tmdb.asked, isEmpty, reason: 'nor at the pop');
      expect(rig.state.panel.text, 'dune');
      expect(rig.state.panel.recents, ['Dune', 'Dune: Part Two']);

      // What the person types is followed, as ever.
      rig.controller.setText('dune');
      async.elapse(kSearchSuggestionDelay);
      expect(rig.tmdb.asked, ['dune'], reason: 'a typed text is asked');
      expect(rig.state.panel.suggestions, ['Dunes of Mars']);
    });
  });

  test('a change of the view reaches the controller with no widget watching '
      'the view', () async {
    // Nothing but the screen's watch of the controller listens: the view
    // reaches it through its own listen, and the holder's.
    final rig = _Rig()..show();
    final a = skyEntry('com.a');
    final b = skyEntry('com.b');
    final c = skyEntry('com.c');
    await rig.give([a]);
    expect(rig.state.providers, [a]);
    expect(rig.state.phase, SearchPhase.idle);

    await rig.give([a, b]);
    expect(rig.state.providers, [a, b]);
    rig.controller.submit('dune');
    await pumpEventQueue();
    expect(_ids(rig.state.sections), [a.id, b.id]);

    await rig.give([a, b, c]);
    expect(rig.state.providers, [a, b, c]);
    expect(_ids(rig.state.sections), [a.id, b.id, c.id]);
    expect(rig.fake.asked, [a.id, b.id], reason: 'c waits for a js slot');
    rig.fake.searchOf(a).answer(['Dune']);
    await pumpEventQueue();
    expect(rig.fake.asked, [a.id, b.id, c.id]);
  });

  test("providers are the view's entries in source order, Nuvio's left out "
      'while canSearchTmdb is false and back once it is true', () async {
    final rig = _Rig();
    rig.fake.canSearchTmdb = false;
    rig.show();
    final a = skyEntry('com.a');
    final b = csEntry('plug-b', provider: 'Prov B');
    final c = addonEntry('addon.test');
    await rig.give([a, b, nuvioEntry]);
    expect(rig.state.providers, [a, b]);

    // Read as each state is made: here, as the field's text changes.
    rig.fake.canSearchTmdb = true;
    rig.controller.setText('');
    expect(rig.state.providers, [a, b, nuvioEntry]);

    // And as a view comes.
    rig.fake.canSearchTmdb = false;
    await rig.give([a, b, c, nuvioEntry]);
    expect(rig.state.providers, [a, b, c]);
  });

  test(
    "a view of Nuvio's entry alone with no TMDB key reads noExtensions",
    () async {
      final rig = _Rig();
      rig.fake.canSearchTmdb = false;
      rig.show();
      await rig.give([nuvioEntry]);
      expect(rig.state.phase, SearchPhase.noExtensions);
      expect(rig.state.providers, isEmpty);

      rig.controller.submit('dune');
      await pumpEventQueue();
      expect(rig.state.phase, SearchPhase.noExtensions, reason: 'no section');
      expect(rig.fake.tmdb, isEmpty, reason: 'TMDB is asked nothing');
      expect(rig.fake.searches, isEmpty);

      // With a key, the same view searches TMDB.
      final keyed = _Rig()..show();
      await keyed.give([nuvioEntry]);
      expect(keyed.state.phase, SearchPhase.idle);
      expect(keyed.state.providers, [nuvioEntry]);
      keyed.controller.submit('dune');
      await pumpEventQueue();
      expect(keyed.state.phase, SearchPhase.searching);
      expect(keyed.fake.tmdb.single.query, 'dune');
    },
  );

  test("restore runs the field's kept query once, with no history, over an "
      'empty holder, and does nothing over a holder that holds a query or for '
      'a blank one', () async {
    final rig = _Rig()..show();
    final a = skyEntry('com.a');
    await rig.give([a]);
    // The holder's first state, which its weak listener hears as it builds.
    final heard = rig.held.length;

    expect(rig.controller.restore(''), isFalse);
    expect(rig.controller.restore('   '), isFalse);
    await pumpEventQueue();
    expect(rig.fake.searches, isEmpty, reason: 'a blank one runs nothing');
    expect(rig.held, hasLength(heard), reason: 'and sets no holder state');

    expect(rig.controller.restore('  dune '), isTrue, reason: 'it ran');
    expect(rig.held.last.query, 'dune');
    await pumpEventQueue();
    expect(rig.fake.searches.map((search) => search.query), ['dune']);
    expect(rig.state.query, 'dune');
    expect(rig.history.added, isEmpty, reason: 'no history');

    // Over a holder that holds a query, nothing.
    final generation = rig.held.last.generation;
    expect(rig.controller.restore('arrival'), isFalse, reason: 'it ran none');
    await pumpEventQueue();
    expect(rig.fake.searches, hasLength(1));
    expect(rig.held.last.generation, generation);
    expect(rig.state.query, 'dune');

    // A tab's return after a drop: the holder, dropped while Search was
    // away, is empty, and the field's query runs again, once.
    rig.leave();
    await pumpEventQueue();
    rig.warn(MemoryPressureLevel.critical);
    expect(identical(rig.held.last, SearchResultsState.droppedState), isTrue);
    rig.show();
    expect(rig.state.query, isEmpty);
    expect(rig.controller.restore('dune'), isTrue, reason: 'it ran again');
    await pumpEventQueue();
    await pumpEventQueue();
    expect(rig.fake.searches.map((search) => search.query), ['dune', 'dune']);
    expect(rig.state.query, 'dune');
    expect(rig.history.added, isEmpty);
  });

  test("droppedState heard while the controller's listen is deactivated "
      'leaves its view as it was and runs nothing', () async {
    final rig = _Rig()..show();
    final a = skyEntry('com.a');
    final b = skyEntry('com.b');
    await rig.give([a, b]);
    rig.controller.submit('dune');
    await pumpEventQueue();
    rig.fake.searchOf(a).answer(['Dune']);
    await pumpEventQueue();
    final before = rig.state;
    expect(before.phase, SearchPhase.searching, reason: 'b searches');

    // A page covers Search: the controller's listen is deactivated, and the
    // holder, unwatched, drops at once.
    rig.cover();
    await pumpEventQueue();
    final made = rig.states.length;
    rig.warn(MemoryPressureLevel.critical);
    expect(identical(rig.held.last, SearchResultsState.droppedState), isTrue);
    await pumpEventQueue();

    expect(rig.states, hasLength(made), reason: 'no view made of it');
    expect(rig.states.last, before, reason: 'the view as it was');
    expect(rig.fake.searches, hasLength(2), reason: 'nothing asked');
    expect(
      identical(rig.held.last, SearchResultsState.droppedState),
      isTrue,
      reason: 'nothing ran, nor built the holder again',
    );
    expect(rig.history.added, ['dune']);
  });

  test('the rebuilt empty state heard as the listen comes back runs the kept '
      'query once, a microtask on, with no history', () async {
    final rig = _Rig()..show();
    final a = skyEntry('com.a');
    final b = skyEntry('com.b');
    await rig.give([a, b]);
    rig.controller.submit('dune');
    await pumpEventQueue();
    rig.fake.searchOf(a).answer(['Dune']);
    await pumpEventQueue();
    rig.cover();
    await pumpEventQueue();
    rig.warn(MemoryPressureLevel.critical);
    expect(identical(rig.held.last, SearchResultsState.droppedState), isTrue);
    await pumpEventQueue();

    // The page goes: the listen comes back, and the holder, built again,
    // tells it its empty state.
    rig.uncover();
    expect(rig.held.last, const SearchResultsState());
    expect(
      rig.held.last.query,
      isEmpty,
      reason: 'nothing runs as the empty state is heard',
    );
    await Future<void>.microtask(() {});
    expect(
      rig.held.last.query,
      'dune',
      reason: 'the kept query, a microtask on',
    );
    await pumpEventQueue();
    expect(rig.fake.searches.skip(2).map((search) => search.query), [
      'dune',
      'dune',
    ], reason: 'a and b asked again, once each');
    expect(rig.history.added, ['dune'], reason: 'no history');
    expect(rig.state.query, 'dune');
    expect(rig.state.phase, SearchPhase.searching);

    // Once a drop: covered and back again, nothing more runs.
    rig.cover();
    await pumpEventQueue();
    rig.uncover();
    await pumpEventQueue();
    expect(rig.fake.searches, hasLength(4));
    expect(rig.history.added, ['dune']);
  });

  testWidgets('the rebuilt empty state heard under a cover runs nothing until '
      'the pop, then the kept query once', (tester) async {
    final rig = _Rig();
    final size = ValueNotifier(const Size(400, 800));
    addTearDown(size.dispose);
    final navigator = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: rig.container,
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: ValueListenableBuilder<Size>(
            valueListenable: size,
            builder: (_, value, child) => MediaQuery(
              data: MediaQueryData(size: value),
              child: child!,
            ),
            child: Navigator(
              key: navigator,
              onGenerateRoute: (_) => _page(const _Screen()),
            ),
          ),
        ),
      ),
    );
    Future<void> push() async {
      unawaited(navigator.currentState!.push(_page(const SizedBox())));
      await tester.pump();
      await tester.pump();
    }

    Future<void> pop() async {
      navigator.currentState!.pop();
      await tester.pump();
      await tester.pump();
    }

    final controller = rig.container.read(
      searchScreenControllerProvider.notifier,
    );
    final a = skyEntry('com.a');
    final b = skyEntry('com.b');
    rig.put([a, b]);
    await tester.pump();
    controller.submit('dune');
    await tester.pump();
    expect(rig.fake.asked, [a.id, b.id]);
    rig.fake.searchOf(a).answer(['Dune']);
    await tester.pump();

    // A title opened and closed: the controller has come back once.
    await push();
    await pop();
    expect(rig.fake.searches, hasLength(2));

    // Another: the holder, unwatched, drops at a critical warning, and the
    // covered controller hears droppedState.
    await push();
    rig.warn(MemoryPressureLevel.critical);
    expect(identical(rig.held.last, SearchResultsState.droppedState), isTrue);
    await tester.pump();

    // A rotation under the page builds the covered screen again, which
    // builds the holder again, empty, under the page: the controller hears
    // its empty state there.
    size.value = size.value.flipped;
    await tester.pump();
    expect(
      rig.held.last,
      const SearchResultsState(),
      reason: 'the holder built again under the page',
    );
    await tester.pump();
    await tester.pump();
    expect(rig.fake.searches, hasLength(2), reason: 'nothing asked under it');
    expect(rig.held.last.query, isEmpty, reason: 'and nothing run');

    await pop();
    expect(rig.held.last.query, 'dune', reason: 'the pop runs the kept query');
    expect(rig.fake.searches.skip(2).map((search) => search.query), [
      'dune',
      'dune',
    ], reason: 'its calls, once each');
    await tester.pump();
    await tester.pump();
    expect(rig.fake.searches, hasLength(4), reason: 'once');
    expect(rig.history.added, ['dune'], reason: 'no history');
    rig.fake.searchOf(a).answer(const []);
    rig.fake.searchOf(b).answer(const []);
    await tester.pump();
    await tester.pumpWidget(const SizedBox());
  });

  // 3G-7's review, Minor 5: the cover's paths the review's probes passed,
  // pinned (P8, P2a and P6).
  test('a warning while Search shows drops the holder at the cover, a '
      'microtask on; built again under it, it owes the run, and the pop runs '
      'it once', () async {
    final rig = _Rig()..show();
    await _searching(rig);
    rig.warn(MemoryPressureLevel.critical);
    expect(rig.held.last.dropped, isFalse, reason: 'watched: the drop is due');

    rig.cover();
    await pumpEventQueue();
    expect(
      identical(rig.held.last, SearchResultsState.droppedState),
      isTrue,
      reason: 'dropped at the cover, its last watcher gone',
    );
    rig.container.read(searchResultsProvider);
    await pumpEventQueue();
    expect(rig.held.last.query, isEmpty, reason: 'built again, nothing run');
    expect(rig.fake.searches, hasLength(2), reason: 'nothing asked under it');

    rig.uncover();
    await pumpEventQueue();
    expect(rig.fake.searches, hasLength(4), reason: 'once: a and b');
    expect(rig.held.last.query, 'dune');
    expect(rig.history.added, ['dune'], reason: 'no history');
  });

  test('two drops under one cover, each built again by a read before the '
      'pop, run the kept query once, at the pop', () async {
    final rig = _Rig()..show();
    await _searching(rig);
    rig.cover();
    await pumpEventQueue();
    rig.warn(MemoryPressureLevel.critical);
    expect(identical(rig.held.last, SearchResultsState.droppedState), isTrue);
    rig.container.read(searchResultsProvider);
    await pumpEventQueue();
    expect(rig.held.last.query, isEmpty, reason: 'built again, nothing run');

    rig.warn(MemoryPressureLevel.critical);
    expect(
      identical(rig.held.last, SearchResultsState.droppedState),
      isTrue,
      reason: 'the second drop',
    );
    rig.container.read(searchResultsProvider);
    await pumpEventQueue();
    expect(rig.held.last.query, isEmpty);
    expect(rig.fake.searches, hasLength(2), reason: 'nothing asked under it');

    rig.uncover();
    await pumpEventQueue();
    expect(rig.fake.searches, hasLength(4), reason: 'once: a and b');
    expect(rig.held.last.query, 'dune');
    expect(rig.history.added, ['dune'], reason: 'no history');
  });

  test('a controller first built under a cover, handed the query by restore, '
      'then a drop and a build of the holder under it: the pop runs the query '
      'once', () async {
    final rig = _Rig()..show();
    final (a, _) = await _searching(rig);
    rig.leave();
    await pumpEventQueue();
    expect(
      rig.container.read(searchScreenControllerProvider.exists),
      isFalse,
      reason: 'the tab switch disposed it',
    );

    // Back on the tab under a page from its first frame: flutter_riverpod
    // pauses a covered screen's new watch at once, and the controller's
    // paused listen joins the inactive holder (riverpod 3.4.3's
    // element.dart:1039-1047).
    rig
      ..show()
      ..cover();
    expect(
      rig.controller.restore('dune'),
      isFalse,
      reason: 'the holder holds the query: restore runs nothing',
    );
    await pumpEventQueue();
    expect(rig.fake.searches, hasLength(2));
    rig.warn(MemoryPressureLevel.critical);
    expect(identical(rig.held.last, SearchResultsState.droppedState), isTrue);
    rig.container.read(searchResultsProvider);
    await pumpEventQueue();
    expect(rig.fake.searches, hasLength(2), reason: 'nothing under the cover');

    rig.uncover();
    await pumpEventQueue();
    expect(rig.fake.searches, hasLength(4), reason: 'the pop runs it once');
    expect(rig.fake.searchOf(a).query, 'dune');
    expect(rig.history.added, ['dune'], reason: 'no history');
  });

  test('settled is true for done, none, failed and offline', () {
    const settled = {
      SearchPhase.done,
      SearchPhase.none,
      SearchPhase.failed,
      SearchPhase.offline,
    };
    for (final phase in SearchPhase.values) {
      expect(
        SearchViewState(phase: phase).settled,
        settled.contains(phase),
        reason: phase.name,
      );
    }
  });

  test("the view state's toString holds no query", () async {
    const query = 'made up query https://secret.site.test/path?token=abc123';
    const typed = 'made up typed text';
    const recent = 'made up recent query';
    final a = skyEntry('com.a');
    final made = SearchViewState(
      query: query,
      phase: SearchPhase.done,
      sections: [_section(a, SearchSectionStatus.results, hits: 2)],
      shown: [_section(a, SearchSectionStatus.results, hits: 2)],
      summary: const SearchSummary(providers: 1, answered: 1),
      panel: const SearchPanelState(
        text: typed,
        recents: [recent],
        suggestions: [recent],
      ),
      providers: [a],
    );
    final text = made.toString();
    for (final secret in [query, typed, recent, 'secret.site.test', 'abc123']) {
      expect(text.contains(secret), isFalse);
    }
    expect(text.contains('sections: 1'), isTrue, reason: 'counts, as they are');

    // The controller's own, after a submit of it.
    final rig = _Rig()..show();
    await rig.give([a]);
    await rig.history.give([recent]);
    rig.controller
      ..setText(typed)
      ..submit(query);
    await pumpEventQueue();
    final own = rig.state.toString();
    for (final secret in [query, typed, recent, 'secret.site.test', 'abc123']) {
      expect(own.contains(secret), isFalse);
    }
  });

  test('an empty view is allOff when providers were switched off, until one is '
      'on again; a query meanwhile asks nobody', () async {
    final rig = _Rig()..show();
    final a = skyEntry('com.a');
    const off = SearchableProviders([], offIn: {ExtensionSystem.skystream});
    rig.putView(off);
    await pumpEventQueue();
    expect(rig.state.phase, SearchPhase.allOff);
    rig.controller.submit('dune');
    await pumpEventQueue();
    expect(rig.state.phase, SearchPhase.allOff);
    expect(rig.fake.searches, isEmpty);

    await rig.give([a]);
    expect(rig.state.phase, SearchPhase.searching);
    rig.fake.searchOf(a).answer(['Dune']);
    await pumpEventQueue();
    // Switched off with results on the screen: they stay.
    rig.putView(off);
    await pumpEventQueue();
    expect(rig.state.phase, SearchPhase.done);
  });

  test('Nuvio alone with no TMDB key is noExtensions, whatever else is off: '
      'its key would do too', () async {
    final rig = _Rig();
    rig.fake.canSearchTmdb = false;
    rig
      ..show()
      ..putView(
        const SearchableProviders(
          [nuvioEntry],
          offIn: {ExtensionSystem.skystream},
        ),
      );
    await pumpEventQueue();
    expect(rig.state.providers, isEmpty);
    expect(rig.state.phase, SearchPhase.noExtensions);
  });

  test('an empty view is noExtensions; safe start is safeStart', () async {
    final rig = _Rig()..show();
    // Before the first view comes, the tab is at rest: no "no extensions".
    expect(rig.state.phase, SearchPhase.idle);

    await rig.give(const []);
    expect(rig.state.phase, SearchPhase.noExtensions);
    rig.controller.submit('dune');
    await pumpEventQueue();
    expect(rig.state.phase, SearchPhase.noExtensions);
    expect(rig.state.query, 'dune');
    expect(rig.fake.searches, isEmpty);

    // A provider that comes is searched for the query that waits.
    final a = skyEntry('com.a');
    await rig.give([a]);
    expect(rig.state.phase, SearchPhase.searching);
    expect(rig.fake.asked, [a.id]);

    final safe = _Rig(
      views: Stream.value(const SearchableProviders([], safeStart: true)),
    )..show();
    await pumpEventQueue();
    expect(safe.state.phase, SearchPhase.safeStart);
    safe.controller.submit('dune');
    await pumpEventQueue();
    expect(safe.state.phase, SearchPhase.safeStart);
    expect(safe.fake.searches, isEmpty);
  });

  test('built with the view already there, as on a second visit to the tab, '
      'it is at rest, and searches what the view lists', () async {
    // The view has its value as the controller builds, and fireImmediately
    // hands it over in the build.
    final rig = _Rig();
    rig.container.listen(searchableProvidersProvider, (_, _) {});
    final a = skyEntry('com.a');
    await rig.give([a]);
    rig.show();
    expect(rig.state.phase, SearchPhase.idle);
    expect(rig.state.query, isEmpty);
    expect(rig.state.providers, [a]);
    rig.controller.submit('dune');
    await pumpEventQueue();
    expect(rig.fake.asked, [a.id]);
  });

  test('a second submit cancels the first query', () async {
    final rig = _Rig()..show();
    final a = skyEntry('com.a');
    final b = skyEntry('com.b');
    await rig.give([a, b]);

    rig.controller.submit('alien');
    await pumpEventQueue();
    final first = [...rig.fake.searches];
    expect(first.map((search) => search.query), ['alien', 'alien']);
    first[0].answer(['Alien']);
    await pumpEventQueue();
    expect(rig.state.sections.first.status, SearchSectionStatus.results);

    rig.controller.submit('dune');
    await pumpEventQueue();
    expect(
      first.every((search) => search.scope.isCancelled),
      isTrue,
      reason: "the first query's scope is cancelled",
    );
    final state = rig.state;
    expect(state.query, 'dune');
    expect(state.phase, SearchPhase.searching);
    expect(
      state.sections.map((section) => section.status),
      everyElement(SearchSectionStatus.searching),
    );

    // The first query's late answer lands nowhere.
    first[1].answer(['Alien: Romulus']);
    await pumpEventQueue();
    expect(rig.state, state);
    expect(rig.state.sections.expand(_titles), isEmpty);
  });

  test("a view that empties during a query keeps the query's sections: the "
      "tab doesn't turn to no extensions", () async {
    final rig = _Rig()..show();
    final a = skyEntry('com.a');
    await rig.give([a]);
    rig.controller.submit('dune');
    await pumpEventQueue();
    rig.fake.searchOf(a).answer(['Dune']);
    await pumpEventQueue();
    final answered = rig.state;
    expect(answered.phase, SearchPhase.done);

    // Its one plugin uninstalled: the section stays until the next query.
    await rig.give(const []);
    expect(rig.state.sections, answered.sections);
    expect(rig.state.phase, SearchPhase.done);
    expect(rig.state.providers, isEmpty);
  });

  test('a SkyStream answer of Dune, Arrival and Dune: Part Two to dune shows '
      'Dune and Dune: Part Two; a Stremio batch shows all it gave, the nearest '
      'first', () async {
    final rig = _Rig()..show();
    final sky = skyEntry('com.sky');
    final addon = addonEntry('addon.test');
    await rig.give([sky, addon]);

    rig.controller.submit('dune');
    await pumpEventQueue();
    rig.fake.searchOf(sky).answer(['Dune', 'Arrival', 'Dune: Part Two']);
    final stremio = rig.fake.stremio.single;
    expect(stremio.addons, {addon.plugin});
    stremio.batch(addon.plugin, ['Arrival', 'Dune', 'Blade Runner']);
    await pumpEventQueue();

    final state = rig.state;
    expect(_titles(state.sections[0]), ['Dune', 'Dune: Part Two']);
    expect(_titles(state.sections[1]), ['Dune', 'Arrival', 'Blade Runner']);
    expect(state.phase, SearchPhase.done);
  });

  test('a view change after a submit keeps the query and the sections, and '
      'cancels nothing', () async {
    final rig = _Rig()..show();
    final a = skyEntry('com.a');
    final p = skyEntry('com.p', state: SearchableState.pending);
    await rig.give([a, p]);
    rig.controller.submit('dune');
    await pumpEventQueue();
    rig.fake.searchOf(a).answer(['Dune']);
    await pumpEventQueue();
    final before = rig.state;
    expect(before.sections[0].status, SearchSectionStatus.results);
    expect(before.sections[1].status, SearchSectionStatus.searching);
    expect(rig.fake.asked, [a.id], reason: 'a pending provider waits');

    // The pending plugin loads: its one section becomes its provider's, in
    // its place, and is searched. Nothing is cancelled.
    final px = skyEntry('com.p', sub: 'x');
    await rig.give([a, px]);
    final after = rig.state;
    expect(after.query, 'dune');
    expect(_ids(after.sections), [a.id, px.id]);
    expect(after.sections[0], before.sections[0]);
    expect(rig.fake.asked, [a.id, px.id]);
    expect(
      rig.fake.searches.any((search) => search.scope.isCancelled),
      isFalse,
    );

    rig.fake.searchOf(px).answer(['Dune: Part Two']);
    await pumpEventQueue();
    expect(_titles(rig.state.sections[1]), ['Dune: Part Two']);
    expect(rig.state.phase, SearchPhase.done);
  });

  test('a view that goes through AsyncLoading keeps its last value: the '
      'sections and the phase stay', () async {
    final rig = _Rig()..show();
    final a = skyEntry('com.a');
    await rig.give([a]);
    expect(rig.state.phase, SearchPhase.idle);

    // At rest, a view built again leaves the tab at rest.
    rig.container.invalidate(searchableProvidersProvider);
    await pumpEventQueue();
    expect(rig.state.phase, SearchPhase.idle);
    await rig.give([a]);
    expect(
      rig.states.map((state) => state.phase),
      isNot(contains(SearchPhase.noExtensions)),
    );

    rig.controller.submit('dune');
    await pumpEventQueue();
    rig.fake.searchOf(a).answer(['Dune']);
    await pumpEventQueue();
    final answered = rig.state;
    expect(answered.phase, SearchPhase.done);
    rig.states.clear();

    // A runtime built again builds the view again: it is loading, with its
    // last value, until the new one comes.
    rig.container.invalidate(searchableProvidersProvider);
    await pumpEventQueue();
    final reloading = rig.container.read(searchableProvidersProvider);
    expect(reloading.isLoading, isTrue);
    expect(reloading.value, viewOf([a]));
    expect(rig.state, answered);
    await rig.give([a]);
    expect(rig.state, answered);
    expect(
      rig.states.map((state) => state.phase),
      isNot(contains(SearchPhase.noExtensions)),
    );
    expect(rig.fake.searchOf(a).scope.isCancelled, isFalse);
  });

  test('retry re-runs a failed section alone, under the query', () async {
    final rig = _Rig()..show();
    final a = skyEntry('com.a');
    final b = skyEntry('com.b');
    await rig.give([a, b]);
    rig.controller.submit('dune');
    await pumpEventQueue();
    rig.fake
        .searchOf(a)
        .fail(ExtensionTimedOut(a.plugin, const Duration(seconds: 30)));
    rig.fake.searchOf(b).answer(['Dune']);
    await pumpEventQueue();
    expect(rig.state.sections[0].failure, FailureReason.timeout);

    rig.controller.retry(a.id);
    await pumpEventQueue();
    expect(rig.fake.asked, [a.id, b.id, a.id]);
    expect(rig.fake.searches.last.query, 'dune');
    expect(rig.state.sections[0].status, SearchSectionStatus.searching);
    expect(rig.state.phase, SearchPhase.searching);
  });

  test("retryFailed, verify and verifyAll are the holder's; removeRecent and "
      "clearRecents are the history's", () async {
    final rig = _Rig()..show();
    final a = skyEntry('com.a');
    final b = skyEntry('com.b');
    final c = skyEntry('com.c');
    await rig.give([a, b, c]);
    rig.controller.submit('dune');
    await pumpEventQueue();
    rig.fake
        .searchOf(a)
        .fail(ExtensionTimedOut(a.plugin, const Duration(seconds: 30)));
    rig.fake.searchOf(b).answer(['Dune']);
    await pumpEventQueue();
    rig.fake.searchOf(c).fail(ExtensionCancelled(c.plugin));
    await pumpEventQueue();

    rig.controller.retryFailed();
    await pumpEventQueue();
    expect(rig.fake.asked, [a.id, b.id, c.id, a.id, c.id]);

    // No row stands for the host: false, and nothing asked. With one it is
    // asked, its silence taken back, and its rows opened and closed.
    expect(await rig.controller.verify('one.site.test'), isFalse);
    await rig.controller.verifyAll(stands: () async => true);
    expect(rig.checks.verifyCalls, isEmpty);
    rig.checks.put(_check('one.site.test', {_sourceOf(a)}));
    withClock(Clock.fixed(_at), () => rig.controller.submit('dune'));
    await pumpEventQueue();
    expect(rig.state.checksOpen, isFalse);
    rig.controller.setChecksOpen(open: true);
    expect(rig.held.last.checksOpen, isTrue);
    await pumpEventQueue();
    expect(rig.state.checksOpen, isTrue);
    rig.controller.setChecksOpen(open: false);
    await pumpEventQueue();
    expect(rig.state.checksOpen, isFalse);
    rig.controller.unsilence('one.site.test');
    expect(rig.checks.unsilenceCalls, ['one.site.test']);
    final verified = rig.controller.verify('one.site.test');
    expect(rig.checks.verifyCalls, ['one.site.test']);
    rig.checks.answer('one.site.test', cleared: false);
    expect(await verified, isFalse);

    await rig.controller.removeRecent('Dune');
    await rig.controller.clearRecents();
    expect(rig.history.removed, ['Dune']);
    expect(rig.history.cleared, 1);
  });

  test("viewAll pushes SearchSectionGrid(query, id, name: the provider's "
      'name) through openGrid', () async {
    final navigator = FakeNavigator();
    final rig = _Rig(
      overrides: [appNavigatorProvider.overrideWithValue(navigator)],
    )..show();
    final a = skyEntry('com.a', name: 'Alpha');
    final b = skyEntry('com.b', sub: 'films', name: 'Films');
    // Before any query: nothing to open, and nothing pushed.
    await rig.controller.viewAll(a.id);
    expect(navigator.grids, isEmpty);

    await rig.give([a, b, nuvioEntry]);
    rig.controller.submit('  dune ');
    await pumpEventQueue();
    rig.fake.searchOf(a).answer(['Dune']);
    rig.fake.searchOf(b).answer(['Dune']);
    rig.fake.tmdb.single.answer(['Dune']);
    await pumpEventQueue();
    // A text typed since, not run, is not the query the sections are of.
    rig.controller.setText('arrival');
    await pumpEventQueue();

    // The holder's query, as it ran, the section's id, and its provider's
    // name.
    await rig.controller.viewAll(b.id);
    await rig.controller.viewAll(kNuvioSectionId);
    expect(navigator.grids, [
      SearchSectionGrid('dune', b.id, name: 'Films'),
      const SearchSectionGrid('dune', kNuvioSectionId, name: 'Nuvio'),
    ]);
    // It runs nothing, and writes no history.
    expect(rig.fake.asked, [a.id, b.id]);
    expect(rig.fake.tmdb, hasLength(1));
    expect(rig.history.added, ['dune']);
  });

  test(
    'a failed history write is logged by its type, and the search still runs',
    () async {
      // The query is made up, and compared as truth values: no failure
      // prints it. Talker's console lines are kept off the run's output.
      const query = 'made up query https://secret.site.test/path?token=abc123';
      talker.cleanHistory();
      addTearDown(talker.cleanHistory);
      final printing = debugPrint;
      debugPrint = (String? message, {int? wrapWidth}) {};
      final List<String> logged;
      try {
        final rig = _Rig()..show();
        final a = skyEntry('com.a');
        await rig.give([a]);
        rig.history.failWith = const _HistoryWriteFailure();

        rig.controller.submit(query);
        await pumpEventQueue();
        expect(
          rig.history.added.length == 1 && rig.history.added.single == query,
          isTrue,
          reason: 'the write was asked, and failed',
        );
        expect(rig.fake.searches, hasLength(1), reason: 'the search runs');
        expect(rig.fake.searches.single.query == query, isTrue);
        expect(rig.held.last.query == query, isTrue);
        expect(rig.state.query == query, isTrue);
        expect(rig.state.phase, SearchPhase.searching);
        rig.fake.searchOf(a).answer(const []);
        await pumpEventQueue();
        expect(rig.state.phase, SearchPhase.none, reason: 'and settles');

        // The panel's writes fail the same way, and complete.
        await rig.controller.removeRecent(query);
        await rig.controller.clearRecents();
        expect(rig.history.removed.length, 1);
        expect(rig.history.cleared, 1);

        logged = [
          for (final data in talker.history) data.generateTextMessage(),
        ];
      } finally {
        debugPrint = printing;
      }
      expect(
        logged.where((line) => line.contains('_HistoryWriteFailure')).length,
        3,
        reason: 'one line a failed write, by its type',
      );
      for (final secret in [
        query,
        'made up query',
        'secret.site.test',
        'abc123',
      ]) {
        expect(logged.any((line) => line.contains(secret)), isFalse);
      }
    },
  );

  // Plan 3T (Task 3T-4; Rulings 3T-10 and 3T-22): the clear, Back's on a TV.
  test("clear keeps a blank query, empties the panel's text and suggestions, "
      "closes the suggestions' subscription and clears the holder", () {
    fakeAsync((async) {
      final rig = _Rig()..show();
      rig.tmdb
        ..key = _tmdbKey
        ..titles(const ['Dune', 'Dunes of Mars']);
      final a = skyEntry('com.a');
      final b = skyEntry('com.b');
      rig
        ..put([a, b])
        ..history.put(const ['Arrival', 'Dune', 'Tenet']);
      async.flushMicrotasks();

      // A query held, a's results in and b searching; the typed text's
      // suggestions shown.
      rig.controller.setText('dune');
      async.elapse(kSearchSuggestionDelay);
      rig.controller.submit('dune');
      async.flushMicrotasks();
      rig.fake.searchOf(a).answer(['Dune']);
      async.flushMicrotasks();
      expect(rig.state.query, 'dune');
      expect(rig.state.phase, SearchPhase.searching);
      expect(rig.state.panel.suggestions, ['Dunes of Mars']);
      final held = rig.held.last;
      final running = rig.fake.searchOf(b);

      // More typed: its member waits to ask.
      rig.controller.setText('dune part');
      async.elapse(const Duration(milliseconds: 200));
      expect(
        rig.container.read(searchSuggestionsProvider('dune part').exists),
        isTrue,
      );

      rig.controller.clear();
      // At once: a blank query, and an empty field's panel with no
      // suggestion.
      final cleared = rig.state;
      expect(cleared.query, isEmpty);
      expect(cleared.phase, SearchPhase.idle);
      expect(cleared.sections, isEmpty);
      expect(cleared.shown, isEmpty);
      expect(cleared.checks, isEmpty);
      expect(cleared.panel.text, isEmpty);
      expect(cleared.panel.suggestions, isEmpty);
      expect(cleared.panel.recents, [
        'Arrival',
        'Dune',
        'Tenet',
      ], reason: "an empty field's recents");
      // The holder cleared: its query blank under a new generation, its
      // fan-out cancelled.
      expect(rig.held.last.query, isEmpty);
      expect(rig.held.last.generation, greaterThan(held.generation));
      expect(cleared.generation, rig.held.last.generation);
      expect(running.scope.isCancelled, isTrue);

      // The subscription closed: the member goes, its wait with it, and
      // none is opened for the blank text. Riverpod disposes it on a
      // timer of no length.
      async.elapse(Duration.zero);
      expect(
        rig.container.read(searchSuggestionsProvider('dune part').exists),
        isFalse,
      );
      expect(rig.container.read(searchSuggestionsProvider('').exists), isFalse);

      // A page covers Search and is popped: the controller's return follows
      // the text typed, which the clear made blank, so it opens no member for
      // the text typed before the clear. A spare answer is queued, should
      // anything ask.
      rig.tmdb.titles(const ['Dune: Part Two']);
      rig.cover();
      async.flushMicrotasks();
      rig.uncover();
      async.flushMicrotasks();
      async.elapse(const Duration(seconds: 2));
      expect(rig.tmdb.asked, [
        'dune',
      ], reason: 'nothing asked for the text typed before the clear');
      expect(
        rig.state.panel.suggestions,
        isEmpty,
        reason: 'and no suggestion shown for it',
      );
      expect(rig.state, cleared, reason: 'nothing shown after');
      expect(rig.fake.searches, hasLength(2), reason: 'nor searched');
    });
  });

  test('clear writes no history row and deletes none', () async {
    final rig = _Rig()..show();
    final a = skyEntry('com.a');
    await rig.give([a]);
    await rig.history.give(const ['Arrival', 'Dune']);
    rig.controller
      ..setText('dune')
      ..submit('dune');
    await pumpEventQueue();
    expect(rig.history.added, ['dune']);

    rig.controller.clear();
    await pumpEventQueue();
    expect(rig.history.added, ['dune'], reason: 'no row written');
    expect(rig.history.removed, isEmpty, reason: 'none deleted');
    expect(rig.history.cleared, 0, reason: 'nor every one');
    // The recents stand as they were: an empty field's.
    expect(rig.state.panel.recents, ['Arrival', 'Dune']);
  });

  test('after a clear a drop owes no run, and a return runs nothing', () async {
    final rig = _Rig()..show();
    await _searching(rig);
    rig.controller.clear();
    await pumpEventQueue();
    expect(rig.state.query, isEmpty);
    expect(rig.fake.searches, hasLength(2));

    // A drop under a cover: the holder, unwatched, drops at once, and a read
    // builds it again, empty, under the cover. The empty state owes no run,
    // and the pop, the controller's return, runs nothing.
    rig.cover();
    await pumpEventQueue();
    rig.warn(MemoryPressureLevel.critical);
    expect(identical(rig.held.last, SearchResultsState.droppedState), isTrue);
    rig.container.read(searchResultsProvider);
    await pumpEventQueue();
    expect(rig.held.last, const SearchResultsState());
    rig.uncover();
    await pumpEventQueue();
    expect(rig.held.last.query, isEmpty, reason: 'the drop owed no run');
    expect(rig.fake.searches, hasLength(2), reason: 'nothing asked');
    expect(rig.state.phase, SearchPhase.idle);

    // A tab's return, and one after a drop while away. This half pins nothing
    // of the clear's own: `restore('')` is false by 3G's blank guard whatever
    // the clear did, and a return after a leave makes a new controller, its
    // kept query blank. What keeps a tab's return from running the cleared
    // query is the screen's write of '' to its page storage ('search-query')
    // with the clear: Task 3T-8b's (Ruling 3T-10, rung 2).
    rig.leave();
    await pumpEventQueue();
    rig.show();
    expect(rig.controller.restore(''), isFalse);
    await pumpEventQueue();
    rig.leave();
    await pumpEventQueue();
    rig.warn(MemoryPressureLevel.critical);
    expect(identical(rig.held.last, SearchResultsState.droppedState), isTrue);
    rig.show();
    await pumpEventQueue();
    expect(rig.held.last.query, isEmpty);
    expect(rig.fake.searches, hasLength(2), reason: 'the return ran nothing');
    expect(rig.state.query, isEmpty);
    expect(rig.state.phase, SearchPhase.idle);
    expect(rig.history.added, ['dune'], reason: 'no history');
  });

  test("neither clear's state nor any failure it raises holds a key", () {
    fakeAsync((async) {
      final rig = _Rig()..show();
      // The made-up key, planted in TMDB's stand-in, and compared as a truth
      // value alone.
      rig.tmdb.key = _tmdbKey;
      final a = skyEntry('com.a');
      rig
        ..put([a])
        ..history.put(const ['Dune']);
      async.flushMicrotasks();

      // The key in play: the typed text's suggestions asked with it, and the
      // query submitted.
      rig.tmdb.titles(const ['Dune', 'Dunes of Mars']);
      rig.controller.setText('dune');
      async.elapse(kSearchSuggestionDelay);
      expect(rig.tmdb.adapter.calls.length, 1);
      expect(
        rig.tmdb.adapter.calls.single.uri.queryParameters['api_key'] ==
            _tmdbKey,
        isTrue,
        reason: 'the suggestions were asked with the key',
      );
      rig.controller.submit('dune');
      async.flushMicrotasks();

      // A longer text's request is in flight as the clear comes.
      final gate = Completer<ScriptedAnswer>();
      rig.tmdb.adapter.enqueue(ScriptedAnswer.hold(gate));
      rig.controller.setText('dune part');
      async.elapse(kSearchSuggestionDelay);
      expect(rig.tmdb.adapter.calls.length, 2);

      talker.cleanHistory();
      final raised = <Object>[];
      runZonedGuarded(rig.controller.clear, (error, _) => raised.add(error));
      async.elapse(const Duration(seconds: 1));
      // The failure it raises is the request it cancels, which TMDB's client
      // logs nothing of and the member keeps: nothing thrown, nothing logged
      // with the key, and nothing asked again.
      expect(rig.tmdb.adapter.cancels, 1, reason: 'the request cancelled');
      expect(rig.tmdb.adapter.calls.length, 2, reason: 'nothing asked');
      expect(raised.length, 0, reason: 'nothing thrown');
      expect(
        raised.any((error) => '$error'.contains(_tmdbKey)),
        isFalse,
        reason: 'no failure holds the key',
      );
      expectLogHoldsNone([_tmdbKey]);

      // The states it leaves, each text compared as a truth value.
      final state = rig.state;
      final texts = [
        state.toString(),
        rig.held.last.toString(),
        state.query,
        state.panel.text,
        ...state.panel.recents,
        ...state.panel.suggestions,
      ];
      for (final text in texts) {
        expect(text.contains(_tmdbKey), isFalse, reason: 'a text of the state');
      }
      expect(state.query, isEmpty);
      expect(state.panel.text, isEmpty);
      talker.cleanHistory();
    });
  });

  test("endEdit makes the panel's text the query and asks nothing, with "
      "TMDB's memo cold", () {
    // Plan 3T, Rulings 3T-45 and 3T-48: Back's rung 1 on a TV, with the panel
    // over held results.
    fakeAsync((async) {
      final rig = _Rig()..show();
      rig.tmdb
        ..key = _tmdbKey
        ..titles(const ['Dune', 'Dunes of Mars']);
      final a = skyEntry('com.a');
      rig
        ..put([a])
        ..history.put(const ['Arrival', 'Dune', 'Dune Messiah', 'Tenet']);
      async.flushMicrotasks();

      // A query held, its suggestions asked as it was typed.
      rig.controller.setText('dune');
      async.elapse(kSearchSuggestionDelay);
      rig.controller.submit('dune');
      async.flushMicrotasks();
      rig.fake.searchOf(a).answer(['Dune']);
      async.flushMicrotasks();
      expect(rig.state.query, 'dune');
      expect(rig.tmdb.asked, ['dune']);

      // TMDB's memo emptied, as a critical warning empties it (Ruling
      // 3A-11): the app's provider registers the client on the memory bus,
      // this rig's override does not, so the warning is sent to it directly.
      // Spare answers are queued, should anything ask.
      rig.tmdb.client.onMemoryPressure(MemoryPressureLevel.critical);
      for (var n = 0; n < 4; n++) {
        rig.tmdb.titles(const ['Dune: Part Two']);
      }

      // Typed over the query: the typed text's member waits to ask.
      rig.controller.setText('dun');
      async.elapse(const Duration(milliseconds: 200));
      expect(
        rig.container.read(searchSuggestionsProvider('dun').exists),
        isTrue,
      );

      rig.controller.endEdit('dune');
      // At once: the panel's text is the query, its recents those that match
      // it, and no suggestion.
      final ended = rig.state;
      expect(ended.query, 'dune');
      expect(ended.panel.text, 'dune', reason: "the panel's text is the query");
      expect(ended.panel.recents, [
        'Dune',
        'Dune Messiah',
      ], reason: 'the recents that match it');
      expect(ended.panel.suggestions, isEmpty, reason: 'no suggestion');

      // The typed text's subscription closed, its member's wait with it, and
      // none opened for the query. Riverpod disposes the member on a timer of
      // no length.
      async.elapse(Duration.zero);
      expect(
        rig.container.read(searchSuggestionsProvider('dun').exists),
        isFalse,
      );
      expect(
        rig.container.read(searchSuggestionsProvider('dune').exists),
        isFalse,
      );
      async.elapse(const Duration(seconds: 2));
      expect(rig.tmdb.asked, ['dune'], reason: 'nothing asked, the memo cold');
      expect(rig.state, ended, reason: 'nothing shown after');
      expect(rig.history.added, ['dune'], reason: 'no history row');
      expect(rig.fake.searches, hasLength(1), reason: 'nor searched');

      // A page covers Search and is popped, the memo still cold (Ruling
      // 3T-48): the controller's return follows the typed text, '' since
      // endEdit, so no member is made for the query, TMDB is asked
      // nothing, and the view is as it was.
      rig.cover();
      async.flushMicrotasks();
      rig.uncover();
      async.flushMicrotasks();
      async.elapse(const Duration(seconds: 2));
      expect(rig.tmdb.asked, ['dune'], reason: 'nothing asked at the return');
      expect(
        rig.container.read(searchSuggestionsProvider('dune').exists),
        isFalse,
        reason: 'no member made for the query at the return',
      );
      expect(rig.state, ended, reason: 'the view as it was');

      // A subscription that follows the query already stays: told the typed
      // text's own query, endEdit asks nothing more, and its suggestions
      // stand.
      rig.controller.setText('dune ');
      async.elapse(kSearchSuggestionDelay);
      expect(rig.tmdb.asked, ['dune', 'dune'], reason: "the typed text's own");
      expect(rig.state.panel.suggestions, ['Dune: Part Two']);
      rig.controller.endEdit('dune');
      async.elapse(const Duration(seconds: 2));
      expect(
        rig.container.read(searchSuggestionsProvider('dune').exists),
        isTrue,
      );
      expect(rig.tmdb.asked, ['dune', 'dune'], reason: 'nothing more asked');
      expect(rig.state.panel.text, 'dune');
      expect(rig.state.panel.suggestions, ['Dune: Part Two']);
    });
  });
}
