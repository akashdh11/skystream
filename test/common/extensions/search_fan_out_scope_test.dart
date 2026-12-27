// Plan 3G (Task 3G-5; Rulings 3G-6, 3G-39 and 3G-41 to 3G-44, with the
// pre-flight's I3 and M5; Review Focus 1): the search fan-out's scopes.
//
// - The query's CallScope is a child of the caller's parent, where one is
//   given. Each system's is a child of the query's, made with its first call.
//   Each SkyStream or CloudStream call runs under a child of its system's,
//   and a section's last call's scope is detached as its next call starts
//   (Ruling 3G-44). Stremio's stream runs under Stremio's scope, and Nuvio's
//   TMDB request under Nuvio's.
// - Every SkyStream and CloudStream call is asked at the fan-out's priority.
// - setScope narrows and widens a running query. An ask out of the scope that
//   has not started (a call waiting for its lane, the admission gap included,
//   or Nuvio's request or a Stremio add-on's ask held while paused) is
//   withdrawn, and its section held, searching, not cut short. A call already
//   running, Stremio's stream and Nuvio's request sent run on, and what they
//   bring is kept. A widening asks every held section once, and the scope it
//   has asks nothing. While scoped, nothing out of the scope is asked.
// - A view may bring its scope along (plan 3I, decision 2): both are taken up
//   in one step, so a provider that turns out to be of another sort as it
//   loads is asked only where the new scope has it.
// - A provider that leaves the view keeps its section in its place until the
//   next query (I3), and a retry of it asks nothing (Ruling 3G-42). Its
//   running call runs on. An ask not started is withdrawn and its section cut
//   short, and so is a section never asked or withdrawn, which follows its
//   entry again should it come back (Rulings 3G-39 and 3G-41). An add-on that
//   Stremio's stream still owes an answer cuts the stream, which is asked
//   again for the rest (Ruling 3G-43).
// - A fan-out made paused asks nothing until resume, and opens no Stremio
//   stream: resume asks the add-ons then in the view (Ruling 3G-43).
//
// Its SearchSources is a fake whose answers the test completes. Each search
// runs as an ExtensionCall at the priority asked, under the scope asked, on a
// RecordingScheduler (test/support/recording_scheduler.dart, read as it is)
// over LaneLimits(js: 2, cloudstream: 1, http: 4), or http: 2 where a case
// says so, so the lanes' books are real and each call's lane, priority and
// scope are noted. Its Stremio searches run as the runtime's do: each
// catalog's request, one an add-on unless a case gives it more, enters the
// pacer's http lane, holds its place until it is answered or cancelled, and
// gives it back once.
import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_data/sky_data.dart' show TmdbOffline;
import 'package:sky_extensions/sky_extensions.dart';
import 'package:skystream/common/extensions/search_fan_out.dart';
import 'package:skystream/common/extensions/search_sources.dart';
import 'package:skystream/common/extensions/searchable_providers.dart';
import 'package:skystream/common/extensions/stremio_addon_ref.dart';
import 'package:skystream/common/search/search_order.dart' show kOtherListsWait;
import 'package:skystream/common/search/search_scope.dart';

import '../../support/recording_scheduler.dart';
import '../../support/search_fakes.dart'
    show addonEntry, csEntry, liveKinds, nuvioEntry, skyEntry, viewOf;

const _searching = SearchSectionStatus.searching;
const _results = SearchSectionStatus.results;
const _failed = SearchSectionStatus.failed;
const _cutShort = SearchSectionStatus.cutShort;

const _js = ExtensionLane.js;
const _cloudStream = ExtensionLane.cloudstream;
const _http = ExtensionLane.http;

const _pending = SearchableState.pending;

List<String> _ids(List<SearchSection> sections) => [
  for (final section in sections) section.provider.id,
];

List<SearchSectionStatus> _statuses(List<SearchSection> sections) => [
  for (final section in sections) section.status,
];

List<String> _titlesOf(SearchSection section) => [
  for (final hit in section.hits) hit.title,
];

/// [entry]'s section in [sections].
SearchSection _sectionOf(
  List<SearchSection> sections,
  SearchableProvider entry,
) => sections.firstWhere((section) => section.provider.id == entry.id);

/// Every status [entry]'s section was told in, in order.
List<SearchSectionStatus> _toldOf(
  List<List<SearchSection>> changes,
  SearchableProvider entry,
) => [
  for (final sections in changes)
    for (final section in sections)
      if (section.provider.id == entry.id) section.status,
];

/// One provider's answer: [titles], each made a hit only when asked.
final class _Answer implements ProviderAnswer {
  _Answer(this.provider, this.titles);

  final SearchableProvider provider;

  @override
  final List<String> titles;

  @override
  SearchHit hitAt(int index) => SearchHit(
    title: titles[index],
    target: ProviderTitle(
      provider.plugin,
      'https://site.test/${provider.plugin.id}/$index',
      provider: provider.provider,
      name: titles[index],
    ),
  );
}

/// One search the fake was asked, as it was asked; the test completes
/// [answer].
final class _Call {
  _Call(this.provider, this.query, this.scope, this.priority);

  final SearchableProvider provider;
  final String query;
  final CallScope scope;
  final CallPriority priority;
  final answer = Completer<ProviderAnswer>();

  void answerWith(List<String> titles) =>
      answer.complete(_Answer(provider, titles));

  void fail(ExtensionFailure failure) => answer.completeError(failure);
}

/// One Stremio search the fake was asked, run as the Stremio runtime runs its
/// `search`:
/// - listened to, each of its catalogs, one per add-on unless [catalogs]
///   gives an add-on more, asks under a child of [scope], first entering
///   [pacer]'s `http` lane, its add-on the owner;
/// - one let in under a live scope is sent, and holds its place until the
///   test answers it ([batch]) or the child is cancelled: by [scope]'s
///   cancel, the subscription's, or [close];
/// - each gives its place back once, as it ends, and a cancel gives no event;
/// - the stream closes once every catalog has ended.
final class _StremioSearch {
  _StremioSearch(
    this.query,
    this.addons,
    this.scope,
    this.pacer, {
    this.catalogs = const {},
  }) : pacerPaused = pacer.paused {
    events = StreamController(
      onListen: _listen,
      onCancel: () => _child?.cancel(),
    );
  }

  final String query;
  final Set<ExtensionId> addons;
  final CallScope scope;

  /// The pacer its catalogs' requests enter on the `http` lane, as the
  /// Stremio runtime's do.
  final FanOutPacer pacer;

  /// Whether [pacer] was paused as the search was asked: then none of its
  /// catalogs' requests goes until it resumes.
  final bool pacerPaused;

  /// How many catalogs an add-on has, where it has more than one.
  final Map<ExtensionId, int> catalogs;

  late final StreamController<CallResult<StremioSearchBatch>> events;

  /// The add-ons whose catalog's request was sent: let into the lane under a
  /// live scope.
  final sent = <ExtensionId>{};

  /// Each catalog whose request was sent, by its add-on and its index.
  final sentCatalogs = <(ExtensionId, int)>{};

  /// Each catalog's answer, by its add-on and its index, as [batch] gives
  /// it.
  final _answers = <(ExtensionId, int), Completer<List<String>>>{};

  /// The scope its catalogs ask under, a child of [scope], once listened to.
  CallScope? _child;

  void _listen() {
    final child = _child = CallScope(parent: scope);
    unawaited(
      Future.wait([
        for (final addon in addons)
          for (var catalog = 0; catalog < (catalogs[addon] ?? 1); catalog++)
            _ask(addon, catalog, child),
      ]).whenComplete(() {
        child.detach();
        unawaited(events.close());
      }),
    );
  }

  /// [addon]'s catalog [catalog], asked under [under].
  Future<void> _ask(ExtensionId addon, int catalog, CallScope under) async {
    try {
      final entered = pacer.enter(ExtensionLane.http, addon, under);
      if (entered != null) await entered;
    } on ExtensionCancelled {
      return;
    }
    List<String>? names;
    try {
      if (under.isCancelled) return;
      sent.add(addon);
      sentCatalogs.add((addon, catalog));
      names = await Future.any<List<String>?>([
        _answers.putIfAbsent((addon, catalog), Completer.new).future,
        under.whenCancelled.then((_) => null),
      ]);
    } finally {
      pacer.leave(ExtensionLane.http);
    }
    if (names == null) return;
    events.add(
      CallValue(
        addon,
        StremioSearchBatch(
          addon: StremioAddon(
            id: addon,
            manifestUrl: addon.id,
            manifest: const StremioManifest(name: 'Add-on'),
          ),
          catalog: StremioCatalog(
            type: 'movie',
            id: 'top$catalog',
            name: 'Top $catalog',
          ),
          place: catalog,
          items: [
            for (final name in names)
              StremioMetaPreview(id: 'tt-$name', type: 'movie', name: name),
          ],
        ),
      ),
    );
  }

  /// [addon]'s catalog [catalog] answers: an item named for each of [names],
  /// given once its request is sent. One ended already, by a cancel, gives
  /// nothing, as the runtime's would.
  void batch(ExtensionId addon, List<String> names, {int catalog = 0}) {
    final answer = _answers.putIfAbsent((addon, catalog), Completer.new);
    if (!answer.isCompleted) answer.complete(names);
  }

  /// The runtime closes: every catalog not answered yet ends, with no event,
  /// and the stream closes.
  Future<void> close() {
    _child?.cancel();
    return events.done;
  }
}

/// One TMDB search the fake was asked, for Nuvio's section; the test
/// completes [answer].
final class _TmdbCall {
  _TmdbCall(this.query, this.scope);

  final String query;
  final CallScope scope;
  final answer = Completer<List<SearchHit>>();

  /// Answers a TMDB film of 2024 for each of [titles], its id its place.
  void answerWith(List<String> titles) => answer.complete([
    for (final (index, title) in titles.indexed)
      SearchHit(
        title: title,
        target: TmdbTitle(TmdbKind.movie, index + 1, name: title),
        type: MultimediaContentType.movie,
        year: 2024,
      ),
  ]);

  void fail(Object failure) => answer.completeError(failure);
}

/// The sources, faked: each search runs as an ExtensionCall on its
/// provider's lane of [scheduler], at the priority and under the scope it was
/// asked with, until the test answers it.
final class _Sources implements SearchSources {
  _Sources(this.scheduler);

  final ExtensionScheduler scheduler;

  /// Whether TMDB's key reads set: true unless the test says otherwise.
  @override
  bool canSearchTmdb = true;

  /// Every search asked, in order.
  final calls = <_Call>[];

  /// Every Stremio search asked, in order.
  final stremio = <_StremioSearch>[];

  /// Every TMDB search asked, in order.
  final tmdb = <_TmdbCall>[];

  /// The providers asked of [search], by id, in order.
  List<String> get asked => [for (final call in calls) call.provider.id];

  /// How many searches [entry] was asked.
  int askedOf(SearchableProvider entry) =>
      calls.where((call) => call.provider.id == entry.id).length;

  @override
  Future<ProviderAnswer> search(
    SearchableProvider provider,
    String query, {
    required CallScope scope,
    CallPriority priority = CallPriority.onScreen,
  }) {
    final call = _Call(provider, query, scope, priority);
    calls.add(call);
    return scheduler.run(
      ExtensionCall<ProviderAnswer>(
        extension: provider.plugin,
        lane: provider.system == ExtensionSystem.cloudstream
            ? ExtensionLane.cloudstream
            : ExtensionLane.js,
        priority: priority,
        timeout: const Duration(minutes: 1),
        scope: scope,
        run: (_) => call.answer.future,
      ),
    );
  }

  /// How many catalogs an add-on has, where a case gives it more than one.
  final catalogCount = <ExtensionId, int>{};

  @override
  List<ExtensionId> stremioCatalogs(Set<ExtensionId> addons) => [
    for (final addon in addons)
      for (var catalog = 0; catalog < (catalogCount[addon] ?? 1); catalog++)
        addon,
  ];

  @override
  Stream<CallResult<StremioSearchBatch>> searchStremio(
    String query, {
    required Set<ExtensionId> addons,
    required CallScope scope,
    required FanOutPacer pacer,
  }) {
    final search = _StremioSearch(
      query,
      addons,
      scope,
      pacer,
      catalogs: {...catalogCount},
    );
    stremio.add(search);
    return search.events.stream;
  }

  @override
  List<SearchHit> stremioHits(StremioSearchBatch batch) => [
    for (final item in batch.items.take(kSearchSectionMax))
      SearchHit(
        title: item.name,
        target: StremioTitle(
          item.type,
          item.id,
          addonRef: stremioAddonRef(batch.addon.id),
          name: item.name,
        ),
      ),
  ];

  @override
  Future<List<SearchHit>> searchTmdb(String query, {required CallScope scope}) {
    final call = _TmdbCall(query, scope);
    tmdb.add(call);
    return call.answer.future;
  }
}

/// A test's scheduler and sources, and every list its fan-outs told.
final class _Rig {
  _Rig(this.scheduler, this.sources);

  final RecordingScheduler scheduler;
  final _Sources sources;

  /// Each list onChange gave, in order.
  final changes = <List<SearchSection>>[];

  /// A fan-out of [query] over [entries], cancelled after the test.
  SearchFanOut start(
    String query,
    List<SearchableProvider> entries, {
    SearchScope scope = const SearchScope.all(),
    CallScope? parent,
    CallPriority priority = CallPriority.onScreen,
    bool paused = false,
  }) {
    final fanOut = SearchFanOut(
      query: query,
      providers: viewOf(entries),
      sources: sources,
      scheduler: scheduler,
      onChange: changes.add,
      scope: scope,
      parent: parent,
      priority: priority,
      paused: paused,
    );
    addTearDown(fanOut.cancel);
    return fanOut;
  }

  /// The last search asked of [entry].
  _Call callOf(SearchableProvider entry) =>
      sources.calls.lastWhere((call) => call.provider.id == entry.id);

  /// Answers each search not answered yet with one title, its provider's id,
  /// until every one asked is answered.
  Future<void> answerAll() async {
    for (;;) {
      final open = [
        for (final call in sources.calls)
          if (!call.answer.isCompleted) call,
      ];
      if (open.isEmpty) return;
      for (final call in open) {
        call.answerWith(['${call.provider.id} hit']);
      }
      await pumpEventQueue();
    }
  }
}

/// A rig over LaneLimits(js: 2, cloudstream: 1, http: [http]).
_Rig _rig({int http = 4}) {
  final scheduler = RecordingScheduler(
    LaneLimits(js: 2, cloudstream: 1, http: http),
  );
  addTearDown(scheduler.close);
  return _Rig(scheduler, _Sources(scheduler));
}

/// The system scopes [fanOut] has made, each system's or null.
List<CallScope?> _systemScopesOf(SearchFanOut fanOut) => [
  for (final system in ExtensionSystem.values) fanOut.debugSystemScope(system),
];

void main() {
  final a = skyEntry('com.test.a');
  final b = skyEntry('com.test.b');
  final c = skyEntry('com.test.c');
  final d = skyEntry('com.test.d');
  final x = csEntry('X', provider: 'X1');
  final y = csEntry('Y', provider: 'Y1');
  final z = csEntry('Z', provider: 'Z1');
  final s = addonEntry('s.test');

  test("each system's calls run under a child of the query's scope, and each "
      "SkyStream or CloudStream call under a child of its system's", () async {
    // Made with its system's first call: none for a system not asked yet.
    final first = _rig();
    final p = csEntry('P', state: _pending);
    final early = first.start('dune', [a, p]);
    expect(early.debugSystemScope(ExtensionSystem.skystream), isNotNull);
    expect(early.debugSystemScope(ExtensionSystem.cloudstream), isNull);
    expect(early.debugSystemScope(ExtensionSystem.stremio), isNull);
    expect(early.debugSystemScope(ExtensionSystem.nuvio), isNull);
    early.update(viewOf([a, csEntry('P', provider: 'P1')]));
    expect(early.debugSystemScope(ExtensionSystem.cloudstream), isNotNull);

    final rig = _rig();
    final fanOut = rig.start('dune', [a, b, x, y, s, nuvioEntry]);
    await pumpEventQueue();
    // js holds a and b, and CloudStream's lane x, while y waits.
    expect(rig.sources.asked, [a.id, b.id, x.id]);
    expect(fanOut.debugPacer.debugWaiting(_cloudStream), 1);
    final skyStream = fanOut.debugSystemScope(ExtensionSystem.skystream)!;
    final cloudStream = fanOut.debugSystemScope(ExtensionSystem.cloudstream)!;
    final stremio = fanOut.debugSystemScope(ExtensionSystem.stremio)!;
    final nuvio = fanOut.debugSystemScope(ExtensionSystem.nuvio)!;
    final systems = [skyStream, cloudStream, stremio, nuvio];
    expect(Set<CallScope>.identity()..addAll(systems), hasLength(4));

    // Stremio's one stream runs under Stremio's scope, and Nuvio's request
    // under Nuvio's.
    expect(rig.sources.stremio.single.scope, same(stremio));
    expect(rig.sources.tmdb.single.scope, same(nuvio));

    // Each SkyStream or CloudStream call under a scope of its own, which the
    // scheduler ran it under: no system's, and no other call's.
    final calls = [for (final call in rig.sources.calls) call.scope];
    expect(Set<CallScope>.identity()..addAll(calls), hasLength(3));
    for (final call in calls) {
      for (final system in systems) {
        expect(call, isNot(same(system)));
      }
    }
    expect([for (final run in rig.scheduler.runs) run.scope], calls);
    final [ofA, ofB, ofX] = calls;

    // One call's scope cancelled cancels that call alone.
    ofA.cancel();
    expect([ofB.isCancelled, ofX.isCancelled], [false, false]);
    expect([
      for (final system in systems) system.isCancelled,
    ], everyElement(false));

    // SkyStream's scope cancelled cancels its calls alone.
    skyStream.cancel();
    expect(ofB.isCancelled, isTrue);
    expect(ofX.isCancelled, isFalse);
    expect([cloudStream, stremio, nuvio].map((s) => s.isCancelled), [
      false,
      false,
      false,
    ]);
    await pumpEventQueue();
    expect(fanOut.debugPacer.debugWaiting(_cloudStream), 1);

    // CloudStream's cancels x's call, and y's waiting one with it, which
    // leaves the lane's waiters without having searched.
    cloudStream.cancel();
    expect(ofX.isCancelled, isTrue);
    await pumpEventQueue();
    expect(fanOut.debugPacer.debugWaiting(_cloudStream), 0);
    expect(fanOut.debugPacer.debugInside(_cloudStream), 0);
    expect(rig.sources.asked, [a.id, b.id, x.id]);
    expect([stremio.isCancelled, nuvio.isCancelled], [false, false]);

    // Stremio's and Nuvio's leave each other alone.
    stremio.cancel();
    expect(nuvio.isCancelled, isFalse);
  });

  test("cancelling the query cancels every system's and every call's scope, "
      "and a parent's cancel cancels the query", () async {
    final rig = _rig();
    final parent = CallScope();
    final fanOut = rig.start('dune', [
      a,
      b,
      c,
      x,
      y,
      s,
      nuvioEntry,
    ], parent: parent);
    await pumpEventQueue();
    // a, b and x run; c and y wait for their lanes.
    expect(rig.sources.asked, [a.id, b.id, x.id]);
    final systems = _systemScopesOf(fanOut).nonNulls.toList();
    expect(systems, hasLength(4));

    fanOut.cancel();
    expect([
      for (final scope in systems) scope.isCancelled,
    ], everyElement(true));
    expect([
      for (final call in rig.sources.calls) call.scope.isCancelled,
    ], everyElement(true));
    expect(rig.sources.stremio.single.scope.isCancelled, isTrue);
    expect(rig.sources.tmdb.single.scope.isCancelled, isTrue);
    await pumpEventQueue();
    // The waiting calls left the lanes' waiters, the running ones gave their
    // places back, and none waits in the scheduler.
    for (final lane in ExtensionLane.values) {
      expect(fanOut.debugPacer.debugWaiting(lane), 0, reason: '$lane');
      expect(fanOut.debugPacer.debugInside(lane), 0, reason: '$lane');
      expect(rig.scheduler.stats.queued(lane), 0, reason: '$lane');
    }
    expect(rig.sources.asked, [a.id, b.id, x.id]);
    // The caller's scope is the caller's: the query's cancel leaves it alone.
    expect(parent.isCancelled, isFalse);

    // A parent's cancel cancels the query.
    final second = _rig();
    final page = CallScope();
    final under = second.start('dune', [
      a,
      b,
      c,
      x,
      y,
      s,
      nuvioEntry,
    ], parent: page);
    await pumpEventQueue();
    second
        .callOf(b)
        .fail(ExtensionTimedOut(b.plugin, const Duration(seconds: 9)));
    await pumpEventQueue();
    // b failed, and c went in as it left: c and x run, and y waits.
    expect(_sectionOf(under.sections, b).status, _failed);
    expect(second.sources.asked, [a.id, b.id, x.id, c.id]);
    final before = under.sections;
    final told = second.changes.length;
    final secondSystems = _systemScopesOf(under).nonNulls.toList();
    expect(secondSystems, hasLength(4));

    page.cancel();
    expect([
      for (final scope in secondSystems) scope.isCancelled,
    ], everyElement(true));
    expect([
      for (final call in second.sources.calls) call.scope.isCancelled,
    ], everyElement(true));
    expect(second.sources.stremio.single.scope.isCancelled, isTrue);
    expect(second.sources.tmdb.single.scope.isCancelled, isTrue);
    await pumpEventQueue();
    for (final lane in ExtensionLane.values) {
      expect(under.debugPacer.debugWaiting(lane), 0, reason: '$lane');
      expect(under.debugPacer.debugInside(lane), 0, reason: '$lane');
    }
    // And the query is over: what comes late changes nothing, and neither a
    // retry, a view, a scope, nor a pause and a resume asks anything.
    second.callOf(a).answerWith(['late']);
    second.sources.stremio.single.batch(s.plugin, ['late']);
    await second.sources.stremio.single.close();
    second.sources.tmdb.single.answerWith(['late']);
    under
      ..retry(b.id)
      ..update(viewOf([a, b, c, d, x, y, s, nuvioEntry]))
      ..setScope(SearchScope.only(c.id))
      ..pause()
      ..resume();
    await pumpEventQueue();
    expect(under.sections, before);
    expect(second.changes, hasLength(told));
    expect(second.sources.asked, [a.id, b.id, x.id, c.id]);
    expect(second.sources.stremio, hasLength(1));
    expect(second.sources.tmdb, hasLength(1));

    // A query made under a parent already cancelled asks nothing.
    final third = _rig();
    final gone = third.start('dune', [
      a,
      x,
      s,
      nuvioEntry,
    ], parent: CallScope()..cancel());
    await pumpEventQueue();
    expect(third.sources.calls, isEmpty);
    expect(third.sources.stremio, isEmpty);
    expect(third.sources.tmdb, isEmpty);
    expect(third.scheduler.runs, isEmpty);
    expect(third.changes, isEmpty);
    expect(_statuses(gone.sections), everyElement(_searching));
  });

  test('the priority reaches every SkyStream and CloudStream call', () async {
    // The default: onScreen.
    final first = _rig();
    final byDefault = SearchFanOut(
      query: 'dune',
      providers: viewOf([a, x]),
      sources: first.sources,
      scheduler: first.scheduler,
      onChange: (_) {},
    );
    addTearDown(byDefault.cancel);
    expect(
      [for (final call in first.sources.calls) call.priority],
      [CallPriority.onScreen, CallPriority.onScreen],
    );
    expect(first.scheduler.calls, [
      (_js, CallPriority.onScreen),
      (_cloudStream, CallPriority.onScreen),
    ]);

    // Background: every call, a retry's and a widening's among them.
    final rig = _rig();
    final fanOut = rig.start('dune', [
      a,
      b,
      c,
      x,
      y,
      s,
      nuvioEntry,
    ], priority: CallPriority.background);
    await pumpEventQueue();
    expect(rig.sources.asked, [a.id, b.id, x.id]);
    rig.callOf(a).fail(ExtensionTimedOut(a.plugin, const Duration(seconds: 9)));
    await pumpEventQueue();
    // c goes in as a leaves; a is retried, and waits.
    expect(rig.sources.asked, [a.id, b.id, x.id, c.id]);
    fanOut.retry(a.id);
    // Only x withdraws y; All asks it again.
    fanOut.setScope(SearchScope.only(x.id));
    await pumpEventQueue();
    fanOut.setScope(const SearchScope.all());
    await rig.answerAll();
    expect(rig.sources.asked, [a.id, b.id, x.id, c.id, a.id, y.id]);
    expect([
      for (final call in rig.sources.calls) call.priority,
    ], everyElement(CallPriority.background));
    expect(rig.scheduler.calls, [
      (_js, CallPriority.background),
      (_js, CallPriority.background),
      (_cloudStream, CallPriority.background),
      (_js, CallPriority.background),
      (_js, CallPriority.background),
      (_cloudStream, CallPriority.background),
    ]);
    // Stremio's search and Nuvio's TMDB request take none: each asked once.
    expect(rig.sources.stremio, hasLength(1));
    expect(rig.sources.tmdb, hasLength(1));
  });

  test('narrowing withdraws the calls out of scope that wait for a lane or '
      "haven't started, holds their sections, and cuts none short", () async {
    final rig = _rig();
    final p = skyEntry('com.test.p', state: _pending);
    final fanOut = rig.start('dune', [a, b, c, d, x, y, p]);
    final pacer = fanOut.debugPacer;
    await pumpEventQueue();
    // a and b run, c and d wait for js; x runs, and y waits for CloudStream's
    // lane; p is loading.
    expect(rig.sources.asked, [a.id, b.id, x.id]);
    expect(pacer.debugWaiting(_js), 2);
    expect(pacer.debugWaiting(_cloudStream), 1);
    expect(fanOut.scope, const SearchScope.all());

    fanOut.setScope(SearchScope.only(a.id));
    expect(fanOut.scope, SearchScope.only(a.id));
    await pumpEventQueue();
    // c, d and y are out of the lanes' waiters, holding nothing, and in no
    // scheduler queue.
    expect(pacer.debugWaiting(_js), 0);
    expect(pacer.debugWaiting(_cloudStream), 0);
    expect(rig.scheduler.stats.queued(_js), 0);
    expect(rig.scheduler.stats.queued(_cloudStream), 0);
    // Their sections are held: searching, each in its place.
    expect(_ids(fanOut.sections), [a.id, b.id, c.id, d.id, x.id, y.id, p.id]);
    expect(_statuses(fanOut.sections), everyElement(_searching));
    // b's and x's calls, running, run on.
    expect(rig.callOf(b).scope.isCancelled, isFalse);
    expect(rig.callOf(x).scope.isCancelled, isFalse);

    // They end, and their places go to no one: no held call starts.
    rig.callOf(b).answerWith(['b1']);
    rig.callOf(x).answerWith(['x1']);
    await pumpEventQueue();
    expect(pacer.debugInside(_js), 1);
    expect(pacer.debugInside(_cloudStream), 0);
    expect(rig.sources.asked, [a.id, b.id, x.id]);

    // p, loaded while out of the scope, is held, and never started.
    final readyP = skyEntry('com.test.p');
    fanOut.update(viewOf([a, b, c, d, x, y, readyP]));
    await pumpEventQueue();
    expect(_sectionOf(fanOut.sections, readyP).provider, readyP);
    expect(rig.sources.asked, [a.id, b.id, x.id]);

    // a answers. Out of the scope, c, d, y and p are held, never cut short.
    rig.callOf(a).answerWith(['a1']);
    await pumpEventQueue();
    expect(_statuses(fanOut.sections), [
      _results,
      _results,
      _searching,
      _searching,
      _results,
      _searching,
      _searching,
    ]);
    for (final held in [c, d, y, p]) {
      expect(_toldOf(rig.changes, held), everyElement(_searching));
    }
    expect(pacer.debugInside(_js), 0);
    expect(rig.sources.asked, [a.id, b.id, x.id]);
    expect(rig.scheduler.runs, hasLength(3));
  });

  test("narrowing lets a running call, Stremio's stream and Nuvio's request "
      'run on, and keeps what they bring', () async {
    final rig = _rig();
    final s2 = addonEntry('s2.test');
    final fanOut = rig.start('dune', [a, b, c, x, s, s2, nuvioEntry]);
    await pumpEventQueue();
    // a and b run and c waits for js; x runs.
    expect(rig.sources.asked, [a.id, b.id, x.id]);
    expect(fanOut.debugPacer.debugWaiting(_js), 1);
    final stream = rig.sources.stremio.single;
    expect(stream.addons, {s.plugin, s2.plugin});
    // Stremio's stream half answered: s's catalog in, s2's owed.
    stream.batch(s.plugin, ['s hit']);
    await pumpEventQueue();
    expect(_sectionOf(fanOut.sections, s).status, _results);
    expect(_sectionOf(fanOut.sections, s2).status, _searching);

    // Only b: c, waiting, is withdrawn. a's and x's calls run, Stremio's
    // stream is half answered, and Nuvio's request is out: none of those is.
    fanOut.setScope(SearchScope.only(b.id));
    await pumpEventQueue();
    expect(fanOut.debugPacer.debugWaiting(_js), 0);
    expect(rig.callOf(a).scope.isCancelled, isFalse);
    expect(rig.callOf(x).scope.isCancelled, isFalse);
    expect(stream.scope.isCancelled, isFalse);
    expect(rig.sources.tmdb.single.scope.isCancelled, isFalse);

    // What they bring lands in their places, a failure as it is, and c's
    // section stays held.
    rig.callOf(a).answerWith(['a hit']);
    rig.callOf(x).fail(ExtensionTimedOut(x.plugin, const Duration(seconds: 9)));
    stream.batch(s2.plugin, ['s2 hit']);
    await stream.close();
    rig.sources.tmdb.single.answerWith(['Dune']);
    rig.callOf(b).answerWith(['b hit']);
    await pumpEventQueue();
    expect(rig.sources.asked, [a.id, b.id, x.id]);
    expect(_statuses(fanOut.sections), [
      _results,
      _results,
      _searching,
      _failed,
      _results,
      _results,
      _results,
    ]);
    final kept = {
      for (final section in fanOut.sections)
        section.provider.id: _titlesOf(section),
    };
    expect(kept, {
      a.id: ['a hit'],
      b.id: ['b hit'],
      c.id: <String>[],
      x.id: <String>[],
      s.id: ['s hit'],
      s2.id: ['s2 hit'],
      nuvioEntry.id: ['Dune'],
    });

    // Kept for All: the widening asks c alone, none of them again, and they
    // hold what they brought.
    fanOut.setScope(const SearchScope.all());
    await pumpEventQueue();
    expect(rig.sources.asked, [a.id, b.id, x.id, c.id]);
    expect(rig.sources.stremio, hasLength(1));
    expect(rig.sources.tmdb, hasLength(1));
    expect({
      for (final section in fanOut.sections)
        section.provider.id: _titlesOf(section),
    }, kept);
    expect(_sectionOf(fanOut.sections, x).status, _failed);
  });

  test('widening asks every held section now in scope, once', () async {
    final rig = _rig();
    final p = skyEntry('com.test.p', state: _pending);
    final w = addonEntry('w.test', state: _pending);
    final fanOut = rig.start('dune', [a, b, c, d, x, y, p, w]);
    await pumpEventQueue();
    expect(rig.sources.asked, [a.id, b.id, x.id]);

    // Only a withdraws c, d and y. p and w load, and Nuvio's entry comes,
    // while out of the scope: each held.
    fanOut.setScope(SearchScope.only(a.id));
    final readyP = skyEntry('com.test.p');
    final readyW = addonEntry('w.test');
    final view = viewOf([a, b, c, d, x, y, readyP, readyW, nuvioEntry]);
    fanOut.update(view);
    await pumpEventQueue();
    expect(rig.sources.asked, [a.id, b.id, x.id]);
    expect(rig.sources.stremio, isEmpty);
    expect(rig.sources.tmdb, isEmpty);
    rig.callOf(b).answerWith(['b1']);
    rig.callOf(x).answerWith(['x1']);
    await pumpEventQueue();
    expect(rig.sources.asked, [a.id, b.id, x.id]);

    // All: every held section is asked, in the sections' order, as its lane
    // makes room. w in a stream of its own, and Nuvio's request.
    fanOut.setScope(const SearchScope.all());
    expect(rig.sources.stremio.single.addons, {readyW.plugin});
    expect(rig.sources.tmdb, hasLength(1));
    await pumpEventQueue();
    // js holds a and c, while d and p wait; y has CloudStream's lane.
    expect(rig.sources.asked, [a.id, b.id, x.id, c.id, y.id]);
    expect(fanOut.debugPacer.debugWaiting(_js), 2);

    // All again, the view again, and a pause and a resume ask nothing more.
    fanOut
      ..setScope(const SearchScope.all())
      ..update(view)
      ..pause()
      ..resume();
    await pumpEventQueue();
    expect(rig.sources.asked, [a.id, b.id, x.id, c.id, y.id]);
    expect(rig.sources.stremio, hasLength(1));
    expect(rig.sources.tmdb, hasLength(1));

    await rig.answerAll();
    rig.sources.stremio.single.batch(readyW.plugin, ['w1']);
    await rig.sources.stremio.single.close();
    rig.sources.tmdb.single.answerWith(['Dune']);
    await pumpEventQueue();
    expect(rig.sources.asked, [a.id, b.id, x.id, c.id, y.id, d.id, p.id]);
    for (final entry in [a, b, c, d, x, y, readyP]) {
      expect(rig.sources.askedOf(entry), 1, reason: entry.id);
    }
    expect(rig.sources.stremio, hasLength(1));
    expect(rig.sources.tmdb, hasLength(1));
    expect(_statuses(fanOut.sections), everyElement(_results));
    expect(_ids(fanOut.sections), [
      for (final entry in view.providers) entry.id,
    ]);
  });

  test(
    'a view and the scope it leads to are taken up in one step: a provider '
    'that loads as live only is not asked for films, nor held for Live TV',
    () async {
      final rig = _rig();
      final live = skyEntry('com.test.live', kinds: liveKinds);
      final loads = skyEntry('com.test.p', state: _pending);
      final fanOut = rig.start('dune', [
        a,
        loads,
      ], scope: const SearchScope.all());
      await pumpEventQueue();
      expect(rig.sources.asked, [a.id]);

      // It loads as a second sort: films alone are asked from here on, and the
      // section is held, out of the scope.
      final loaded = skyEntry('com.test.p', kinds: liveKinds);
      fanOut.update(viewOf([a, loaded]), scope: const SearchScope.titles());
      await pumpEventQueue();
      expect(fanOut.scope, const SearchScope.titles());
      expect(rig.sources.asked, [a.id]);
      expect(fanOut.debugPacer.debugWaiting(_js), 0);

      // Another that comes live only isn't asked either, and one with films is.
      fanOut.update(viewOf([a, b, loaded, live]));
      await pumpEventQueue();
      expect(rig.sources.asked, [a.id, b.id]);

      // Live TV asks the two held, once.
      fanOut.setScope(const SearchScope.live());
      await rig.answerAll();
      expect(rig.sources.asked, [a.id, b.id, loaded.id, live.id]);
    },
  );

  test(
    "what a provider has is the view's newest word, after its ask too: one "
    'updated to live channels alone leaves the films with its section kept',
    () async {
      final rig = _rig();
      final fanOut = rig.start('dune', [
        a,
        b,
      ], scope: const SearchScope.titles());
      await rig.answerAll();
      expect(fanOut.askedSections.map((section) => section.provider.id), [
        a.id,
        b.id,
      ]);

      final live = skyEntry(b.plugin.id, kinds: liveKinds);
      fanOut.update(viewOf([a, live]));
      await pumpEventQueue();
      expect(fanOut.askedSections.map((section) => section.provider.id), [
        a.id,
      ]);
      expect(_statuses(fanOut.sections), [_results, _results]);
      fanOut.setScope(const SearchScope.live());
      await pumpEventQueue();
      expect(rig.sources.asked, [a.id, b.id], reason: 'its answer is kept');
      expect(fanOut.askedSections.single.provider, live);
    },
  );

  test("a call that waits for its lane is withdrawn as a view's scope leaves "
      'its provider out, and its section held', () async {
    final rig = _rig();
    final live = skyEntry('com.test.live', kinds: liveKinds);
    final fanOut = rig.start('dune', [a, b, live]);
    await pumpEventQueue();
    expect(rig.sources.asked, [a.id, b.id]);
    expect(fanOut.debugPacer.debugWaiting(_js), 1);

    fanOut.update(viewOf([a, b, live]), scope: const SearchScope.titles());
    await pumpEventQueue();
    expect(fanOut.debugPacer.debugWaiting(_js), 0);
    await rig.answerAll();
    expect(rig.sources.asked, [a.id, b.id]);
    expect(_statuses(fanOut.sections), [_results, _results, _searching]);
  });

  test('the one section of a plugin that updates goes as its providers come '
      'back, each with the section it had', () async {
    final rig = _rig();
    final one = skyEntry('com.test.p', sub: 'one');
    final two = skyEntry('com.test.p', sub: 'two');
    final three = skyEntry('com.test.p', sub: 'three');
    final loads = skyEntry('com.test.p', state: _pending);
    final fanOut = rig.start('dune', [a, one, two]);
    await rig.answerAll();
    expect(_statuses(fanOut.sections), [_results, _results, _results]);

    fanOut.update(viewOf([a, loads]));
    await pumpEventQueue();
    expect(_ids(fanOut.sections), contains(loads.id));
    fanOut.update(viewOf([a, one, two]));
    await pumpEventQueue();
    expect(_ids(fanOut.sections), [a.id, one.id, two.id]);
    expect(_statuses(fanOut.sections), [_results, _results, _results]);

    // One more than it had takes the place.
    fanOut.update(viewOf([a, loads]));
    await pumpEventQueue();
    fanOut.update(viewOf([a, one, two, three]));
    await rig.answerAll();
    expect(
      _ids(fanOut.sections),
      unorderedEquals([a.id, one.id, two.id, three.id]),
    );
    expect(_statuses(fanOut.sections), everyElement(_results));
    expect(rig.sources.asked, [a.id, one.id, two.id, three.id]);
  });

  test('while scoped nothing out of scope is asked, and a retry out of scope '
      'does nothing', () async {
    final rig = _rig();
    final fanOut = rig.start('dune', [a, b, x, y, s, nuvioEntry]);
    await pumpEventQueue();
    expect(rig.sources.asked, [a.id, b.id, x.id]);

    // Only a. What runs on ends while scoped: b failed, s cut short as its
    // stream closes with its answer owed, and Nuvio's request failed.
    fanOut.setScope(SearchScope.only(a.id));
    await pumpEventQueue();
    rig.callOf(b).fail(ExtensionTimedOut(b.plugin, const Duration(seconds: 9)));
    rig.callOf(x).answerWith(['x1']);
    await rig.sources.stremio.single.close();
    rig.sources.tmdb.single.fail(const TmdbOffline());
    await pumpEventQueue();
    SearchSection section(SearchableProvider entry) =>
        _sectionOf(fanOut.sections, entry);
    expect([b, s, nuvioEntry].map((entry) => section(entry).status), [
      _failed,
      _cutShort,
      _failed,
    ]);

    // A retry of each, out of the scope, does nothing. Neither does a
    // provider that joins, one that loads, an add-on that comes, nor a pause
    // and a resume.
    fanOut
      ..retry(b.id)
      ..retry(s.id)
      ..retry(nuvioEntry.id);
    final n = skyEntry('com.test.n');
    final w = addonEntry('w.test');
    fanOut
      ..update(viewOf([a, b, x, y, s, n, w, nuvioEntry]))
      ..pause()
      ..resume();
    await pumpEventQueue();
    expect(rig.sources.asked, [a.id, b.id, x.id]);
    expect(rig.sources.stremio, hasLength(1));
    expect(rig.sources.tmdb, hasLength(1));
    expect([b, s, nuvioEntry, n, w, y].map((entry) => section(entry).status), [
      _failed,
      _cutShort,
      _failed,
      _searching,
      _searching,
      _searching,
    ]);

    // In the scope, a retry runs.
    rig.callOf(a).fail(ExtensionFailed(a.plugin, 'down'));
    await pumpEventQueue();
    fanOut.retry(a.id);
    expect(rig.sources.asked, [a.id, b.id, x.id, a.id]);

    // All: the held sections are asked, and the retries out of the scope
    // stay undone.
    fanOut.setScope(const SearchScope.all());
    await pumpEventQueue();
    expect(rig.sources.asked, [a.id, b.id, x.id, a.id, y.id, n.id]);
    expect(rig.sources.stremio, hasLength(2));
    expect(rig.sources.stremio.last.addons, {w.plugin});
    expect(rig.sources.tmdb, hasLength(1));
    expect([b, s, nuvioEntry].map((entry) => section(entry).status), [
      _failed,
      _cutShort,
      _failed,
    ]);
  });

  test("Only A to Only B withdraws A's waiting call and asks B's held "
      'section', () async {
    final rig = _rig();
    final fanOut = rig.start('dune', [x, y, z]);
    final pacer = fanOut.debugPacer;
    await pumpEventQueue();
    // CloudStream's lane of one: x runs, y and z wait.
    expect(rig.sources.asked, [x.id]);
    expect(pacer.debugWaiting(_cloudStream), 2);

    // Only y: z is withdrawn, and y waits on behind x, which runs on.
    fanOut.setScope(SearchScope.only(y.id));
    await pumpEventQueue();
    expect(pacer.debugWaiting(_cloudStream), 1);

    // Only z: y's waiting call is withdrawn, and z's held section asked, to
    // wait behind x.
    fanOut.setScope(SearchScope.only(z.id));
    await pumpEventQueue();
    expect(pacer.debugWaiting(_cloudStream), 1);
    expect(rig.sources.asked, [x.id]);

    // x ends: z goes in, and y never does.
    rig.callOf(x).answerWith(['x1']);
    await pumpEventQueue();
    expect(rig.sources.asked, [x.id, z.id]);
    rig.callOf(z).answerWith(['z1']);
    await pumpEventQueue();
    expect(rig.sources.asked, [x.id, z.id]);
    expect(pacer.debugInside(_cloudStream), 0);
    expect(pacer.debugWaiting(_cloudStream), 0);
    expect(_statuses(fanOut.sections), [_results, _searching, _results]);
    expect(_toldOf(rig.changes, y), everyElement(_searching));

    // All asks y, once.
    fanOut.setScope(const SearchScope.all());
    await pumpEventQueue();
    expect(rig.sources.asked, [x.id, z.id, y.id]);
  });

  test('a waiting call is withdrawn by its own scope, which enter was given, '
      'and its ExtensionCancelled ends nothing: the section stays '
      'held', () async {
    final rig = _rig();
    final fanOut = rig.start('dune', [x, y]);
    final pacer = fanOut.debugPacer;
    await pumpEventQueue();
    // x runs, and y waits for CloudStream's lane of one.
    expect(rig.sources.asked, [x.id]);
    expect(pacer.debugWaiting(_cloudStream), 1);
    final cloudStream = fanOut.debugSystemScope(ExtensionSystem.cloudstream)!;

    fanOut.setScope(SearchScope.only(x.id));
    // y's own scope alone is cancelled: x's call and CloudStream's scope
    // live on.
    expect(rig.callOf(x).scope.isCancelled, isFalse);
    expect(cloudStream.isCancelled, isFalse);
    // The lane's gate takes out a waiter whose scope is cancelled, a turn on:
    // y's, which enter was given.
    await Future<void>.delayed(Duration.zero);
    expect(pacer.debugWaiting(_cloudStream), 0);
    expect(pacer.debugInside(_cloudStream), 1);
    // Its ExtensionCancelled ended nothing: y's section is held, searching,
    // and nothing was told.
    expect(_sectionOf(fanOut.sections, y).status, _searching);
    expect(rig.changes, isEmpty);

    // x ends, and its place goes to no one.
    rig.callOf(x).answerWith(['x1']);
    await pumpEventQueue();
    expect(pacer.debugInside(_cloudStream), 0);
    expect(pacer.debugWaiting(_cloudStream), 0);
    expect(rig.sources.asked, [x.id]);
    expect(rig.scheduler.runs, hasLength(1));
    expect(_statuses(fanOut.sections), [_results, _searching]);
    expect(_toldOf(rig.changes, y), everyElement(_searching));

    // All asks it again, under a new scope of its own, and it lands.
    fanOut.setScope(const SearchScope.all());
    await pumpEventQueue();
    expect(rig.sources.asked, [x.id, y.id]);
    expect(rig.callOf(y).scope.isCancelled, isFalse);
    rig.callOf(y).answerWith(['y1']);
    await pumpEventQueue();
    expect(_statuses(fanOut.sections), [_results, _results]);
    expect(_titlesOf(_sectionOf(fanOut.sections, y)), ['y1']);
  });

  test('a withdrawal in the same turn its call is let into the lane holds the '
      'section: the call leaves the lane without searching', () async {
    // Withdrawn just after the pacer lets it in, before it goes on.
    final rig = _rig();
    final fanOut = rig.start('dune', [x, y, z]);
    final pacer = fanOut.debugPacer;
    await pumpEventQueue();
    expect(rig.sources.asked, [x.id]);
    // Covered: x ends, and its place stays free while y and z wait.
    fanOut.pause();
    rig.callOf(x).answerWith(['x1']);
    await pumpEventQueue();
    expect(pacer.debugInside(_cloudStream), 0);
    expect(pacer.debugWaiting(_cloudStream), 2);

    // In one turn the resume lets y into the lane, and Only z withdraws it.
    fanOut
      ..resume()
      ..setScope(SearchScope.only(z.id));
    expect(pacer.debugInside(_cloudStream), 1, reason: 'y was let in');
    expect(pacer.debugWaiting(_cloudStream), 1);
    await pumpEventQueue();
    // y left the lane at once, without searching, and z took its place.
    expect(rig.sources.asked, [x.id, z.id]);
    expect(
      [for (final run in rig.scheduler.runs) run.extension],
      [x.plugin, z.plugin],
    );
    expect(pacer.debugInside(_cloudStream), 1);
    expect(pacer.debugWaiting(_cloudStream), 0);
    expect(_sectionOf(fanOut.sections, y).status, _searching);
    expect(_toldOf(rig.changes, y), everyElement(_searching));

    // Withdrawn in the turn it is let in, just before.
    final other = _rig();
    final second = other.start('dune', [x, y]);
    final secondPacer = second.debugPacer;
    await pumpEventQueue();
    second.pause();
    other.callOf(x).answerWith(['x1']);
    await pumpEventQueue();
    expect(secondPacer.debugWaiting(_cloudStream), 1);
    second
      ..setScope(SearchScope.only(x.id))
      ..resume();
    expect(secondPacer.debugInside(_cloudStream), 1, reason: 'y was let in');
    await pumpEventQueue();
    expect(other.sources.asked, [x.id]);
    expect(other.scheduler.runs, hasLength(1));
    expect(secondPacer.debugInside(_cloudStream), 0);
    expect(secondPacer.debugWaiting(_cloudStream), 0);
    expect(_sectionOf(second.sections, y).status, _searching);
    expect(_toldOf(other.changes, y), everyElement(_searching));

    // Held, each is asked once All, and searches.
    second.setScope(const SearchScope.all());
    await pumpEventQueue();
    expect(other.sources.asked, [x.id, y.id]);
    other.callOf(y).answerWith(['y1']);
    await pumpEventQueue();
    expect(_statuses(second.sections), [_results, _results]);
    rig.callOf(z).answerWith(['z1']);
    await pumpEventQueue();
    fanOut.setScope(const SearchScope.all());
    await pumpEventQueue();
    expect(rig.sources.asked, [x.id, z.id, y.id]);
  });

  test('a provider that leaves the view mid-search keeps its section until '
      'the next query, its running call running on', () async {
    final rig = _rig();
    final p = skyEntry('com.test.p', state: _pending);
    final fanOut = rig.start('dune', [a, b, c, p]);
    await pumpEventQueue();
    // a and b run, c waits for js, and p is loading.
    expect(rig.sources.asked, [a.id, b.id]);

    // a, c and p are uninstalled mid-search. Each keeps its section in its
    // place: a's call runs on; c's, waiting for its lane, is withdrawn and
    // its section cut short (Ruling 3G-41); and p, never asked, is cut short
    // (Ruling 2J-43).
    fanOut.update(viewOf([b]));
    await pumpEventQueue();
    expect(_ids(fanOut.sections), [a.id, b.id, c.id, p.id]);
    expect(_statuses(fanOut.sections), [
      _searching,
      _searching,
      _cutShort,
      _cutShort,
    ]);
    expect(rig.callOf(a).scope.isCancelled, isFalse);
    expect(fanOut.debugPacer.debugWaiting(_js), 0);
    rig.callOf(a).answerWith(['a1']);
    await pumpEventQueue();
    expect(_sectionOf(fanOut.sections, a).status, _results);
    expect(_titlesOf(_sectionOf(fanOut.sections, a)), ['a1']);
    // a's place goes to no one: c never reaches the source.
    expect(rig.sources.asked, [a.id, b.id]);
    await rig.answerAll();
    expect(_statuses(fanOut.sections), [
      _results,
      _results,
      _cutShort,
      _cutShort,
    ]);

    // Scoped to b, whose plugin goes too (the holder falls back to All,
    // Ruling 3G-7): its running call runs on and lands, d, held and never
    // asked, is cut short as it leaves, and a, held, is asked once All.
    final scoped = _rig();
    final under = scoped.start('dune', [
      a,
      b,
      d,
    ], scope: SearchScope.only(b.id));
    await pumpEventQueue();
    expect(scoped.sources.asked, [b.id]);
    under.update(viewOf([a]));
    await pumpEventQueue();
    expect(scoped.callOf(b).scope.isCancelled, isFalse);
    expect(_statuses(under.sections), [_searching, _searching, _cutShort]);
    scoped.callOf(b).answerWith(['b1']);
    await pumpEventQueue();
    expect(_sectionOf(under.sections, b).status, _results);
    expect(_titlesOf(_sectionOf(under.sections, b)), ['b1']);
    under.setScope(const SearchScope.all());
    await pumpEventQueue();
    expect(scoped.sources.asked, [b.id, a.id]);
    expect(_statuses(under.sections), [_searching, _results, _cutShort]);

    // The next query: the view's entries alone.
    fanOut.cancel();
    final next = rig.start('dune', [b]);
    expect(_ids(next.sections), [b.id]);
    expect(rig.callOf(b).query, 'dune');
    expect(rig.callOf(b).scope.isCancelled, isFalse);
  });

  test('a withdrawn section whose provider leaves the view is cut short, and '
      'a widening asks nothing of it; its entry coming back follows it '
      'again', () async {
    // Ruling 3G-39: a withdrawn section has no answer and no running call,
    // so it leaves the view as one never asked (Ruling 2J-43).
    final rig = _rig();
    final fanOut = rig.start('dune', [a, b, c, d]);
    final pacer = fanOut.debugPacer;
    await pumpEventQueue();
    // a and b run, and c and d wait for js.
    expect(rig.sources.asked, [a.id, b.id]);
    expect(pacer.debugWaiting(_js), 2);

    // Only a withdraws c's and d's waiting calls, and holds their sections.
    fanOut.setScope(SearchScope.only(a.id));
    await pumpEventQueue();
    expect(pacer.debugWaiting(_js), 0);
    expect(_statuses(fanOut.sections), everyElement(_searching));

    // c is switched off: its section, withdrawn, is cut short in its place,
    // while d, still listed, stays held.
    fanOut.update(viewOf([a, b, d]));
    await pumpEventQueue();
    expect(_ids(fanOut.sections), [a.id, b.id, c.id, d.id]);
    expect(_statuses(fanOut.sections), [
      _searching,
      _searching,
      _cutShort,
      _searching,
    ]);

    // All asks d alone, and nothing of c; nor does a retry of it. The query
    // can finish.
    fanOut
      ..setScope(const SearchScope.all())
      ..retry(c.id);
    await rig.answerAll();
    expect(rig.sources.asked, [a.id, b.id, d.id]);
    expect(rig.scheduler.runs, hasLength(3));
    expect(_statuses(fanOut.sections), [
      _results,
      _results,
      _cutShort,
      _results,
    ]);

    // c comes back: its section follows it again, and is asked, once.
    fanOut.update(viewOf([a, b, c, d]));
    await pumpEventQueue();
    expect(rig.sources.asked, [a.id, b.id, d.id, c.id]);
    expect(_sectionOf(fanOut.sections, c).status, _searching);
    rig.callOf(c).answerWith(['c1']);
    await pumpEventQueue();
    fanOut.update(viewOf([a, b, c, d]));
    await pumpEventQueue();
    expect(rig.sources.askedOf(c), 1);
    expect(_titlesOf(_sectionOf(fanOut.sections, c)), ['c1']);
    expect(_statuses(fanOut.sections), everyElement(_results));

    // Out of the scope as it comes back, it follows it held, and the
    // widening asks it, once.
    final scoped = _rig();
    final under = scoped.start('dune', [a, b, c]);
    await pumpEventQueue();
    expect(scoped.sources.asked, [a.id, b.id]);
    under
      ..setScope(SearchScope.only(a.id))
      ..update(viewOf([a, b]));
    await pumpEventQueue();
    expect(_sectionOf(under.sections, c).status, _cutShort);
    under.update(viewOf([a, b, c]));
    await pumpEventQueue();
    expect(_sectionOf(under.sections, c).status, _searching);
    expect(scoped.sources.asked, [a.id, b.id]);
    under.setScope(const SearchScope.all());
    await scoped.answerAll();
    expect(scoped.sources.asked, [a.id, b.id, c.id]);
    expect(_statuses(under.sections), everyElement(_results));
  });

  test("Nuvio's request held while paused, or withdrawn, whose entry leaves "
      'the view is cut short, and never sent at resume', () async {
    // Held while paused, in the scope: Nuvio is switched off, and its section
    // is cut short. Neither the resume nor a retry sends it.
    final rig = _rig();
    final fanOut = rig.start('dune', [a, nuvioEntry], paused: true);
    await pumpEventQueue();
    expect(rig.sources.tmdb, isEmpty);
    expect(_sectionOf(fanOut.sections, nuvioEntry).status, _searching);
    fanOut.update(viewOf([a]));
    await pumpEventQueue();
    expect(_sectionOf(fanOut.sections, nuvioEntry).status, _cutShort);
    fanOut
      ..resume()
      ..retry(nuvioEntry.id);
    await pumpEventQueue();
    await rig.answerAll();
    expect(rig.sources.asked, [a.id]);
    expect(rig.sources.tmdb, isEmpty);
    expect(_statuses(fanOut.sections), [_results, _cutShort]);

    // Switched on again, it follows its entry, and is asked, once.
    fanOut.update(viewOf([a, nuvioEntry]));
    await pumpEventQueue();
    expect(rig.sources.tmdb, hasLength(1));
    rig.sources.tmdb.single.answerWith(['Dune']);
    await pumpEventQueue();
    expect(_statuses(fanOut.sections), [_results, _results]);

    // Withdrawn by a narrowing while paused: the same, and the widening asks
    // nothing of it.
    final other = _rig();
    final second = other.start('dune', [a, nuvioEntry], paused: true);
    await pumpEventQueue();
    second
      ..setScope(SearchScope.only(a.id))
      ..update(viewOf([a]))
      ..setScope(const SearchScope.all())
      ..resume();
    await pumpEventQueue();
    await other.answerAll();
    expect(other.sources.asked, [a.id]);
    expect(other.sources.tmdb, isEmpty);
    expect(_statuses(second.sections), [_results, _cutShort]);
  });

  test('a call waiting for a lane when its provider leaves the view is '
      'withdrawn and cut short, even while paused; a running call runs on; '
      'its entry coming back follows it again', () async {
    // Ruling 3G-41: a call not started as its provider leaves is withdrawn,
    // as a narrowing withdraws one; a running call runs on.
    final rig = _rig();
    final fanOut = rig.start('dune', [x, y, z]);
    final pacer = fanOut.debugPacer;
    await pumpEventQueue();
    // CloudStream's lane of one: x runs, and y and z wait.
    expect(rig.sources.asked, [x.id]);
    expect(pacer.debugWaiting(_cloudStream), 2);

    // x and y are switched off. x's call, running, runs on; y's, waiting, is
    // withdrawn, and its section cut short in its place. z, still listed,
    // waits on.
    fanOut.update(viewOf([z]));
    await pumpEventQueue();
    expect(pacer.debugWaiting(_cloudStream), 1);
    expect(rig.callOf(x).scope.isCancelled, isFalse);
    expect(_ids(fanOut.sections), [x.id, y.id, z.id]);
    expect(_statuses(fanOut.sections), [_searching, _cutShort, _searching]);

    // x lands, and z goes in as it leaves: y never reaches the source.
    rig.callOf(x).answerWith(['x1']);
    await pumpEventQueue();
    expect(_titlesOf(_sectionOf(fanOut.sections, x)), ['x1']);
    expect(rig.sources.asked, [x.id, z.id]);
    rig.callOf(z).answerWith(['z1']);
    await pumpEventQueue();
    expect(rig.sources.asked, [x.id, z.id]);
    expect(rig.scheduler.runs, hasLength(2));
    expect(_statuses(fanOut.sections), [_results, _cutShort, _results]);

    // y comes back: its section follows it again, and is asked, once.
    fanOut.update(viewOf([x, y, z]));
    await pumpEventQueue();
    expect(rig.sources.asked, [x.id, z.id, y.id]);
    rig.callOf(y).answerWith(['y1']);
    await pumpEventQueue();
    fanOut.update(viewOf([x, y, z]));
    await pumpEventQueue();
    expect(rig.sources.askedOf(y), 1);
    expect(_statuses(fanOut.sections), everyElement(_results));

    // Paused, the same: a runs and c waits at the paused pacer as both are
    // switched off. a lands; c is cut short, and the resume lets d in, never
    // c.
    final other = _rig();
    final second = other.start('dune', [a, b, c, d]);
    final secondPacer = second.debugPacer;
    await pumpEventQueue();
    expect(other.sources.asked, [a.id, b.id]);
    second
      ..pause()
      ..update(viewOf([b, d]));
    await pumpEventQueue();
    expect(secondPacer.debugWaiting(_js), 1);
    expect(_statuses(second.sections), [
      _searching,
      _searching,
      _cutShort,
      _searching,
    ]);
    other.callOf(a).answerWith(['a1']);
    other.callOf(b).answerWith(['b1']);
    await pumpEventQueue();
    expect(_titlesOf(_sectionOf(second.sections, a)), ['a1']);
    expect(other.sources.asked, [a.id, b.id]);
    second.resume();
    await pumpEventQueue();
    expect(other.sources.asked, [a.id, b.id, d.id]);
    await other.answerAll();
    expect(other.scheduler.runs, hasLength(3));
    expect(_statuses(second.sections), [
      _results,
      _results,
      _cutShort,
      _results,
    ]);

    // c comes back out of the scope: it follows it, held, and the widening
    // asks it, once.
    second
      ..setScope(SearchScope.only(b.id))
      ..update(viewOf([a, b, c, d]));
    await pumpEventQueue();
    expect(_sectionOf(second.sections, c).status, _searching);
    expect(other.sources.asked, [a.id, b.id, d.id]);
    second.setScope(const SearchScope.all());
    await pumpEventQueue();
    await other.answerAll();
    expect(other.sources.asked, [a.id, b.id, d.id, c.id]);
    expect(_statuses(second.sections), everyElement(_results));

    // Let into the lane in the turn its provider leaves: the call leaves the
    // lane at once, without searching, and its section is cut short.
    final third = _rig();
    final gap = third.start('dune', [x, y, z]);
    final gapPacer = gap.debugPacer;
    await pumpEventQueue();
    gap.pause();
    third.callOf(x).answerWith(['x1']);
    await pumpEventQueue();
    expect(gapPacer.debugWaiting(_cloudStream), 2);
    gap
      ..resume()
      ..update(viewOf([x, z]));
    expect(gapPacer.debugInside(_cloudStream), 1, reason: 'y was let in');
    await pumpEventQueue();
    expect(third.sources.asked, [x.id, z.id]);
    expect(_statuses(gap.sections), [_results, _cutShort, _searching]);
  });

  test('pause holds every waiting call and Nuvio\'s request, and resume lets '
      'them in, none lost or doubled', () async {
    final rig = _rig();
    final fanOut = rig.start('dune', [a, b, c, d, x, y, nuvioEntry]);
    final pacer = fanOut.debugPacer;
    await pumpEventQueue();
    // a, b and x run; c, d and y wait; Nuvio's request fails.
    expect(rig.sources.asked, [a.id, b.id, x.id]);
    rig.sources.tmdb.single.fail(const TmdbOffline());
    await pumpEventQueue();

    // Covered: the running calls end, no waiting call starts, and Nuvio's
    // retry is held, its section searching. A provider that joins waits.
    final n = skyEntry('com.test.n');
    fanOut
      ..pause()
      ..retry(nuvioEntry.id)
      ..update(viewOf([a, b, c, d, x, y, nuvioEntry, n]));
    rig.callOf(a).answerWith(['a1']);
    rig.callOf(x).answerWith(['x1']);
    await pumpEventQueue();
    expect(rig.sources.asked, [a.id, b.id, x.id]);
    expect(rig.sources.tmdb, hasLength(1));
    expect(_sectionOf(fanOut.sections, nuvioEntry).status, _searching);
    expect(pacer.debugInside(_js), 1);
    expect(pacer.debugWaiting(_js), 3);
    expect(pacer.debugInside(_cloudStream), 0);
    expect(pacer.debugWaiting(_cloudStream), 1);

    // A scope change while covered: Only b withdraws c, d, n and y, and
    // Nuvio's held request; All asks each again, the pause holding them.
    fanOut.setScope(SearchScope.only(b.id));
    await pumpEventQueue();
    expect(pacer.debugWaiting(_js), 0);
    expect(pacer.debugWaiting(_cloudStream), 0);
    fanOut.setScope(const SearchScope.all());
    await pumpEventQueue();
    expect(pacer.debugWaiting(_js), 3);
    expect(pacer.debugWaiting(_cloudStream), 1);
    expect(rig.sources.asked, [a.id, b.id, x.id]);
    expect(rig.sources.tmdb, hasLength(1));

    // Back: Nuvio's request goes, and each waiting call goes in as its lane
    // makes room, once.
    fanOut.resume();
    expect(rig.sources.tmdb, hasLength(2));
    await pumpEventQueue();
    expect(rig.sources.asked, [a.id, b.id, x.id, c.id, y.id]);
    fanOut
      ..resume()
      ..pause()
      ..resume();
    await rig.answerAll();
    rig.sources.tmdb.last.answerWith(['Dune']);
    await pumpEventQueue();
    expect(rig.sources.asked, [a.id, b.id, x.id, c.id, y.id, d.id, n.id]);
    for (final entry in [a, b, c, d, x, y, n]) {
      expect(rig.sources.askedOf(entry), 1, reason: entry.id);
    }
    expect(rig.sources.tmdb, hasLength(2));
    expect(_statuses(fanOut.sections), everyElement(_results));

    // Covered and scoped: the resume lets in nothing out of the scope, and
    // holds Nuvio's request, which the widening asks once.
    final other = _rig();
    final second = other.start('dune', [a, b, c, nuvioEntry]);
    await pumpEventQueue();
    other.sources.tmdb.single.fail(const TmdbOffline());
    await pumpEventQueue();
    second
      ..pause()
      ..retry(nuvioEntry.id)
      ..setScope(SearchScope.only(a.id));
    other.callOf(b).answerWith(['b1']);
    await pumpEventQueue();
    second.resume();
    await pumpEventQueue();
    expect(other.sources.asked, [a.id, b.id]);
    expect(other.sources.tmdb, hasLength(1));
    expect(_sectionOf(second.sections, nuvioEntry).status, _searching);
    second.setScope(const SearchScope.all());
    expect(other.sources.tmdb, hasLength(2));
    await pumpEventQueue();
    expect(other.sources.asked, [a.id, b.id, c.id]);
    second
      ..pause()
      ..resume();
    await pumpEventQueue();
    expect(other.sources.tmdb, hasLength(2));
    expect(other.sources.askedOf(c), 1);
  });

  test("a fan-out made paused asks nothing, Nuvio's request included, until "
      'resume', () async {
    final rig = _rig();
    final fanOut = rig.start('dune', [a, b, c, x, s, nuvioEntry], paused: true);
    final pacer = fanOut.debugPacer;
    await pumpEventQueue();
    expect(pacer.paused, isTrue);
    expect(rig.sources.calls, isEmpty);
    expect(rig.scheduler.runs, isEmpty);
    expect(rig.sources.tmdb, isEmpty);
    // Nor is Stremio's stream opened: it is held, as Nuvio's request is
    // (Ruling 3G-43).
    expect(rig.sources.stremio, isEmpty);
    expect(pacer.debugWaiting(_http), 0);
    expect(pacer.debugWaiting(_js), 3);
    expect(pacer.debugWaiting(_cloudStream), 1);
    expect(_statuses(fanOut.sections), everyElement(_searching));
    expect(rig.changes, isEmpty);

    // Nor does a provider that joins, nor the view again.
    final n = skyEntry('com.test.n');
    fanOut
      ..update(viewOf([a, b, c, x, s, nuvioEntry, n]))
      ..update(viewOf([a, b, c, x, s, nuvioEntry, n]));
    await pumpEventQueue();
    expect(rig.sources.calls, isEmpty);
    expect(rig.sources.tmdb, isEmpty);
    expect(pacer.debugWaiting(_js), 4);

    // At resume, Nuvio's request goes, once, Stremio's stream is opened on
    // the pacer running again, and the calls go in as their lanes make room.
    fanOut.resume();
    expect([for (final call in rig.sources.tmdb) call.query], ['dune']);
    expect(rig.sources.stremio, hasLength(1));
    expect(rig.sources.stremio.single.addons, {s.plugin});
    expect(rig.sources.stremio.single.pacer, same(pacer));
    expect(rig.sources.stremio.single.pacerPaused, isFalse);
    await pumpEventQueue();
    expect(rig.sources.asked, [a.id, b.id, x.id]);
    fanOut.resume();
    await rig.answerAll();
    expect(rig.sources.asked, [a.id, b.id, x.id, c.id, n.id]);
    expect(rig.sources.tmdb, hasLength(1));
    expect(rig.sources.stremio, hasLength(1));
  });

  test('a retry of a section whose provider left the view asks nothing: '
      "SkyStream, CloudStream, a Stremio add-on and Nuvio's", () async {
    // Ruling 3G-42: a retry reads the view the fan-out last took up, so no
    // query reaches a provider switched off or removed (the aim of Rulings
    // 3G-39 and 3G-41).
    final rig = _rig();
    final fanOut = rig.start('dune', [a, x, s, nuvioEntry]);
    await pumpEventQueue();
    expect(rig.sources.asked, [a.id, x.id]);
    // Each ends failed or cut short: a times out, x fails, s's stream closes
    // with its answer owed, and TMDB is offline.
    rig.callOf(a).fail(ExtensionTimedOut(a.plugin, const Duration(seconds: 9)));
    rig.callOf(x).fail(ExtensionFailed(x.plugin, 'down'));
    await rig.sources.stremio.single.close();
    rig.sources.tmdb.single.fail(const TmdbOffline());
    await pumpEventQueue();
    const ended = [_failed, _failed, _cutShort, _failed];
    expect(_statuses(fanOut.sections), ended);

    // All four are switched off: each keeps its section in its place, and a
    // retry of each asks nothing, and tells nothing.
    fanOut.update(viewOf(const []));
    final before = fanOut.sections;
    final told = rig.changes.length;
    fanOut
      ..retry(a.id)
      ..retry(x.id)
      ..retry(s.id)
      ..retry(nuvioEntry.id);
    await pumpEventQueue();
    expect(rig.sources.asked, [a.id, x.id]);
    expect(rig.scheduler.runs, hasLength(2));
    expect(rig.sources.stremio, hasLength(1));
    expect(rig.sources.tmdb, hasLength(1));
    expect(fanOut.sections, before);
    expect(_statuses(fanOut.sections), ended);
    expect(rig.changes, hasLength(told));

    // Switched on again, each is in the view: its section stands as it was,
    // and a retry of each asks it again, once.
    fanOut.update(viewOf([a, x, s, nuvioEntry]));
    await pumpEventQueue();
    expect(_statuses(fanOut.sections), ended);
    expect(rig.sources.asked, [a.id, x.id]);
    fanOut
      ..retry(a.id)
      ..retry(x.id)
      ..retry(s.id)
      ..retry(nuvioEntry.id);
    await pumpEventQueue();
    expect(rig.sources.asked, [a.id, x.id, a.id, x.id]);
    expect(rig.sources.stremio, hasLength(2));
    expect(rig.sources.stremio.last.addons, {s.plugin});
    expect(rig.sources.tmdb, hasLength(2));
    await rig.answerAll();
    rig.sources.stremio.last.batch(s.plugin, ['s hit']);
    rig.sources.tmdb.last.answerWith(['Dune']);
    await pumpEventQueue();
    expect(_statuses(fanOut.sections), everyElement(_results));

    // Each section's last call scope was detached from its system's as its
    // next ask started (Ruling 3G-44, m-1): SkyStream's and CloudStream's
    // scopes keep one each, the last call's, which the query's cancel still
    // reaches.
    final skyStream = fanOut.debugSystemScope(ExtensionSystem.skystream)!;
    final cloudStream = fanOut.debugSystemScope(ExtensionSystem.cloudstream)!;
    expect([skyStream.debugChildCount, cloudStream.debugChildCount], [1, 1]);
    fanOut.cancel();
    expect(rig.callOf(a).scope.isCancelled, isTrue);
    expect(rig.callOf(x).scope.isCancelled, isTrue);
  });

  test('a fan-out made paused opens no Stremio stream until resume, which '
      'asks the add-ons then in the view', () async {
    // Ruling 3G-43 (1): Nuvio's hold, extended to Stremio.
    final rig = _rig();
    final s1 = addonEntry('s1.test');
    final s2 = addonEntry('s2.test');
    final s3 = addonEntry('s3.test');
    final w = addonEntry('w.test', state: _pending);
    final fanOut = rig.start('dune', [a, s1, s2, w, nuvioEntry], paused: true);
    final pacer = fanOut.debugPacer;
    await pumpEventQueue();
    // No stream: no Stremio scope, and nothing at the http lane.
    expect(rig.sources.stremio, isEmpty);
    expect(fanOut.debugSystemScope(ExtensionSystem.stremio), isNull);
    expect(pacer.debugWaiting(_http), 0);
    expect(_statuses(fanOut.sections), everyElement(_searching));

    // While paused, s2 is removed: never sent, its section is cut short, and
    // a retry of it asks nothing. w loads, and s3 joins: each is held, its
    // section searching.
    final readyW = addonEntry('w.test');
    fanOut
      ..update(viewOf([a, s1, w, nuvioEntry]))
      ..retry(s2.id)
      ..update(viewOf([a, s1, readyW, s3, nuvioEntry]));
    await pumpEventQueue();
    expect(rig.sources.stremio, isEmpty);
    expect(_ids(fanOut.sections), [
      a.id,
      s1.id,
      s2.id,
      w.id,
      s3.id,
      nuvioEntry.id,
    ]);
    expect(_statuses(fanOut.sections), [
      _searching,
      _searching,
      _cutShort,
      _searching,
      _searching,
      _searching,
    ]);

    // A narrowing and a widening while paused hold them still.
    fanOut
      ..setScope(SearchScope.only(a.id))
      ..setScope(const SearchScope.all());
    await pumpEventQueue();
    expect(rig.sources.stremio, isEmpty);
    expect(rig.sources.tmdb, isEmpty);

    // At resume, one stream of the add-ons then in the view, under Stremio's
    // scope, on the pacer running again: s2 is in none.
    fanOut.resume();
    expect(rig.sources.stremio, hasLength(1));
    final stream = rig.sources.stremio.single;
    expect(stream.addons, {s1.plugin, readyW.plugin, s3.plugin});
    expect(
      stream.scope,
      same(fanOut.debugSystemScope(ExtensionSystem.stremio)),
    );
    expect(stream.pacerPaused, isFalse);
    expect(rig.sources.tmdb, hasLength(1));
    await pumpEventQueue();
    expect(stream.sent, {s1.plugin, readyW.plugin, s3.plugin});
    stream
      ..batch(s1.plugin, ['s1 hit'])
      ..batch(readyW.plugin, ['w hit'])
      ..batch(s3.plugin, ['s3 hit']);
    rig.sources.tmdb.single.answerWith(['Dune']);
    await rig.answerAll();
    await pumpEventQueue();
    expect(_statuses(fanOut.sections), [
      _results,
      _results,
      _cutShort,
      _results,
      _results,
      _results,
    ]);

    // Another resume, and a pause and a resume, ask nothing more.
    fanOut
      ..resume()
      ..pause()
      ..resume();
    await pumpEventQueue();
    expect(rig.sources.stremio, hasLength(1));
    expect(rig.sources.tmdb, hasLength(1));

    // Paused before Stremio's first ask: an add-on that loads while paused
    // is held, and asked at resume.
    final other = _rig();
    final p = addonEntry('p.test', state: _pending);
    final second = other.start('dune', [a, p]);
    await pumpEventQueue();
    second.pause();
    final readyP = addonEntry('p.test');
    second.update(viewOf([a, readyP]));
    await pumpEventQueue();
    expect(other.sources.stremio, isEmpty);
    expect(_sectionOf(second.sections, readyP).status, _searching);
    second.resume();
    expect(other.sources.stremio, hasLength(1));
    expect(other.sources.stremio.single.addons, {readyP.plugin});
    expect(other.sources.stremio.single.pacerPaused, isFalse);
  });

  test("an add-on that leaves while Stremio's stream still owes it is cut "
      'short, and the stream is asked again for the rest: answered sections '
      'kept, no lane place lost or doubled, held while paused', () async {
    // Ruling 3G-43 (2): the runtime can't drop one add-on from a stream, so
    // the stream is cut whole, under Stremio's own scope, and asked again of
    // the add-ons still in the view and still owed.
    final s1 = addonEntry('s1.test');
    final s2 = addonEntry('s2.test');
    final s3 = addonEntry('s3.test');
    final s4 = addonEntry('s4.test');
    final s5 = addonEntry('s5.test');
    // The http lane has two places.
    final rig = _rig(http: 2);
    final fanOut = rig.start('dune', [a, s1, s2, s3, s4, s5]);
    final pacer = fanOut.debugPacer;
    await pumpEventQueue();
    final first = rig.sources.stremio.single;
    final firstScope = fanOut.debugSystemScope(ExtensionSystem.stremio)!;
    expect(first.scope, same(firstScope));
    expect(first.addons, {
      s1.plugin,
      s2.plugin,
      s3.plugin,
      s4.plugin,
      s5.plugin,
    });
    // s1 and s2 answer, and s3 and s4 take their places, while s5 waits.
    first
      ..batch(s1.plugin, ['s1 hit'])
      ..batch(s2.plugin, ['s2 hit']);
    await pumpEventQueue();
    expect(first.sent, {s1.plugin, s2.plugin, s3.plugin, s4.plugin});
    expect(pacer.debugInside(_http), 2);
    expect(pacer.debugWaiting(_http), 1);
    final answered = {
      for (final entry in [s1, s2])
        entry.id: _sectionOf(fanOut.sections, entry),
    };
    expect([
      for (final section in answered.values) section.status,
    ], everyElement(_results));

    // s2 leaves the view: answered, it keeps its section, and the stream,
    // which owes it nothing, runs on.
    fanOut.update(viewOf([a, s1, s3, s4, s5]));
    await pumpEventQueue();
    expect(firstScope.isCancelled, isFalse);
    expect(rig.sources.stremio, hasLength(1));
    expect(_sectionOf(fanOut.sections, s2), answered[s2.id]);

    // s3 leaves while the stream still owes it: its section is cut short,
    // and s4 and s5, still owed and in the view, are asked again in a new
    // stream. s1 and s2 keep what they hold.
    fanOut.update(viewOf([a, s1, s4, s5]));
    expect(_ids(fanOut.sections), [a.id, s1.id, s2.id, s3.id, s4.id, s5.id]);
    expect(_statuses(fanOut.sections), [
      _searching,
      _results,
      _results,
      _cutShort,
      _searching,
      _searching,
    ]);
    for (final entry in [s1, s2]) {
      expect(_sectionOf(fanOut.sections, entry), answered[entry.id]);
    }
    expect(rig.sources.stremio, hasLength(2));
    final second = rig.sources.stremio.last;
    expect(second.addons, {s4.plugin, s5.plugin});
    expect(second.pacerPaused, isFalse);
    await pumpEventQueue();
    // Every place the old stream held was given back once, and its waiter
    // went: the new stream's two catalogs hold the lane's two places.
    expect(pacer.debugInside(_http), 2);
    expect(pacer.debugWaiting(_http), 0);
    expect(second.sent, {s4.plugin, s5.plugin});
    // The old stream was cut under Stremio's own scope, and the new one runs
    // under a new Stremio scope. The old one's end ended nothing.
    expect(firstScope.isCancelled, isTrue);
    final secondScope = fanOut.debugSystemScope(ExtensionSystem.stremio)!;
    expect(secondScope, isNot(same(firstScope)));
    expect(secondScope.isCancelled, isFalse);
    expect(second.scope, same(secondScope));
    expect(first.events.isClosed, isTrue);
    for (final owed in [s4, s5]) {
      expect(
        _toldOf(rig.changes, owed),
        isNot(contains(_cutShort)),
        reason: owed.id,
      );
    }
    // A retry of s3, gone, asks nothing.
    fanOut.retry(s3.id);
    expect(rig.sources.stremio, hasLength(2));

    // The new stream's answers land, and each place is given back once.
    second
      ..batch(s4.plugin, ['s4 hit'])
      ..batch(s5.plugin, ['s5 hit']);
    rig.callOf(a).answerWith(['a1']);
    await pumpEventQueue();
    expect(_statuses(fanOut.sections), [
      _results,
      _results,
      _results,
      _cutShort,
      _results,
      _results,
    ]);
    expect(
      {
        for (final entry in [s1, s2, s3, s4, s5])
          entry.id: _titlesOf(_sectionOf(fanOut.sections, entry)),
      },
      {
        s1.id: ['s1 hit'],
        s2.id: ['s2 hit'],
        s3.id: <String>[],
        s4.id: ['s4 hit'],
        s5.id: ['s5 hit'],
      },
    );
    expect(pacer.debugInside(_http), 0);
    expect(pacer.debugWaiting(_http), 0);
    expect(rig.sources.stremio, hasLength(2));

    // Covered: s3 leaves while the stream owes it, and s4's catalog waits at
    // the paused pacer. The stream is cut, s3 cut short, and the new ask of
    // s2 and s4 held, their sections searching: no stream until resume.
    final other = _rig(http: 2);
    final covered = other.start('dune', [s1, s2, s3, s4]);
    final coveredPacer = covered.debugPacer;
    await pumpEventQueue();
    final open = other.sources.stremio.single;
    final openScope = covered.debugSystemScope(ExtensionSystem.stremio)!;
    open.batch(s1.plugin, ['s1 hit']);
    await pumpEventQueue();
    // s1 answered: s2 and s3 hold the places, and s4 waits.
    expect(open.sent, {s1.plugin, s2.plugin, s3.plugin});
    expect(coveredPacer.debugInside(_http), 2);
    expect(coveredPacer.debugWaiting(_http), 1);
    final kept = _sectionOf(covered.sections, s1);
    covered
      ..pause()
      ..update(viewOf([s1, s2, s4]));
    expect(_statuses(covered.sections), [
      _results,
      _searching,
      _cutShort,
      _searching,
    ]);
    expect(_sectionOf(covered.sections, s1), kept);
    await pumpEventQueue();
    expect(other.sources.stremio, hasLength(1));
    expect(coveredPacer.debugInside(_http), 0);
    expect(coveredPacer.debugWaiting(_http), 0);
    expect(openScope.isCancelled, isTrue);
    // Through another view, still held.
    covered.update(viewOf([s1, s2, s4]));
    await pumpEventQueue();
    expect(other.sources.stremio, hasLength(1));

    // At resume, s2 and s4 are asked in one stream, under a new Stremio
    // scope, on the pacer running again.
    covered.resume();
    expect(other.sources.stremio, hasLength(2));
    final again = other.sources.stremio.last;
    expect(again.addons, {s2.plugin, s4.plugin});
    expect(again.pacerPaused, isFalse);
    expect(again.scope, isNot(same(openScope)));
    expect(again.scope.isCancelled, isFalse);
    await pumpEventQueue();
    expect(coveredPacer.debugInside(_http), 2);
    again
      ..batch(s2.plugin, ['s2 hit'])
      ..batch(s4.plugin, ['s4 hit']);
    await pumpEventQueue();
    expect(_statuses(covered.sections), [
      _results,
      _results,
      _cutShort,
      _results,
    ]);
    expect(_sectionOf(covered.sections, s1), kept);
    expect(coveredPacer.debugInside(_http), 0);
    expect(coveredPacer.debugWaiting(_http), 0);
  });

  test('setScope to the scope it already has asks nothing while sections are '
      'held', () async {
    final rig = _rig();
    final fanOut = rig.start('dune', [a, b, c, d]);
    final pacer = fanOut.debugPacer;
    await pumpEventQueue();
    // a and b run; c and d wait for js.
    expect(rig.sources.asked, [a.id, b.id]);
    expect(pacer.debugWaiting(_js), 2);

    // Only a withdraws c and d, and holds their sections; an add-on and
    // Nuvio's entry join, held too.
    fanOut
      ..setScope(SearchScope.only(a.id))
      ..update(viewOf([a, b, c, d, s, nuvioEntry]));
    await pumpEventQueue();
    expect(pacer.debugWaiting(_js), 0);
    final held = fanOut.sections;
    final told = rig.changes.length;

    // Only a again, equal and not the same: nothing is asked or withdrawn,
    // and nothing is told.
    fanOut.setScope(SearchScope.only(a.id));
    await pumpEventQueue();
    expect(pacer.debugWaiting(_js), 0);
    expect(rig.sources.asked, [a.id, b.id]);
    expect(rig.sources.stremio, isEmpty);
    expect(rig.sources.tmdb, isEmpty);
    expect(fanOut.sections, held);
    expect(rig.changes, hasLength(told));
    // b ends, and its place goes to no one.
    rig.callOf(b).answerWith(['b1']);
    await pumpEventQueue();
    expect(rig.sources.asked, [a.id, b.id]);

    // All, then All again: each held section is asked once.
    fanOut
      ..setScope(const SearchScope.all())
      ..setScope(const SearchScope.all());
    await rig.answerAll();
    expect(rig.sources.asked, [a.id, b.id, c.id, d.id]);
    expect(rig.sources.stremio, hasLength(1));
    expect(rig.sources.tmdb, hasLength(1));
  });

  test('an add-on cut short as it left, its catalog never sent, follows its '
      'entry again should it come back: asked again, once, as a withdrawn '
      "ask is (Ruling 3G-49's N-2; 3G-5's re-review, X2)", () async {
    final s1 = addonEntry('s1.test');
    final s3 = addonEntry('s3.test');
    // The http lane has one place: s1's catalog takes it, and s3's waits.
    final rig = _rig(http: 1);
    final fanOut = rig.start('dune', [s1, s3]);
    final pacer = fanOut.debugPacer;
    await pumpEventQueue();
    final first = rig.sources.stremio.single;
    expect(first.sent, {s1.plugin});

    // s3 leaves while the stream owes it, and comes back in the same turn:
    // cut short as it left, it follows its entry again, searching.
    fanOut
      ..update(viewOf([s1]))
      ..update(viewOf([s1, s3]));
    expect(_statuses(fanOut.sections), [_searching, _searching]);
    await pumpEventQueue();
    expect(first.events.isClosed, isTrue);
    expect(
      [for (final stream in rig.sources.stremio) stream.addons],
      [
        {s1.plugin, s3.plugin},
        {s1.plugin},
        {s3.plugin},
      ],
      reason: 's1 asked again at the cut, and s3 as it came back',
    );
    rig.sources.stremio[1].batch(s1.plugin, ['s1 hit']);
    await pumpEventQueue();
    rig.sources.stremio[2].batch(s3.plugin, ['s3 hit']);
    await pumpEventQueue();
    expect(_statuses(fanOut.sections), [_results, _results]);
    expect(_titlesOf(_sectionOf(fanOut.sections, s3)), ['s3 hit']);
    // Another view asks it nothing more.
    fanOut.update(viewOf([s1, s3]));
    await pumpEventQueue();
    expect(rig.sources.stremio, hasLength(3));
    expect(pacer.debugInside(_http), 0);
    expect(pacer.debugWaiting(_http), 0);
  });

  // 3G-5's re-review, N-1 (Ruling 3G-49): the cut's three paths the cases
  // above leave open, from the re-review's probes C1b, C2, and X1 with I3's
  // late answer.

  test("the cut takes a newly ready add-on's stream too: every owed add-on "
      "still in the view is asked again in one stream (3G-5's re-review, "
      'C1b)', () async {
    final s1 = addonEntry('s1.test');
    final s2 = addonEntry('s2.test');
    final w = addonEntry('w.test', state: _pending);
    final rig = _rig();
    final fanOut = rig.start('dune', [s1, s2, w]);
    final pacer = fanOut.debugPacer;
    await pumpEventQueue();
    final first = rig.sources.stremio.single;
    expect(first.addons, {s1.plugin, s2.plugin});
    // w becomes ready: asked in a stream of its own.
    final readyW = addonEntry('w.test');
    fanOut.update(viewOf([s1, s2, readyW]));
    expect(rig.sources.stremio, hasLength(2));
    final wStream = rig.sources.stremio[1];
    expect(wStream.addons, {readyW.plugin});
    await pumpEventQueue();
    expect(pacer.debugInside(_http), 3);

    // s2 leaves while the first stream owes it: both streams are cut, under
    // Stremio's one scope, and s1 and w are asked again in one stream.
    fanOut.update(viewOf([s1, readyW]));
    expect(rig.sources.stremio, hasLength(3));
    final third = rig.sources.stremio[2];
    expect(third.addons, {s1.plugin, readyW.plugin});
    expect(_statuses(fanOut.sections), [_searching, _cutShort, _searching]);
    await pumpEventQueue();
    expect(first.events.isClosed, isTrue);
    expect(wStream.events.isClosed, isTrue);
    expect(_statuses(fanOut.sections), [_searching, _cutShort, _searching]);
    third
      ..batch(s1.plugin, ['s1 new'])
      ..batch(readyW.plugin, ['w new']);
    await pumpEventQueue();
    expect(_statuses(fanOut.sections), [_results, _cutShort, _results]);
    expect(_titlesOf(_sectionOf(fanOut.sections, readyW)), ['w new']);
    expect(pacer.debugInside(_http), 0);
    expect(pacer.debugWaiting(_http), 0);
  });

  test('at the cut, an owed add-on out of the scope follows its entry again, '
      "held until a widening asks it, once (3G-5's re-review, C2)", () async {
    final s1 = addonEntry('s1.test');
    final s2 = addonEntry('s2.test');
    final s3 = addonEntry('s3.test');
    final rig = _rig();
    final fanOut = rig.start('dune', [a, s1, s2, s3]);
    final pacer = fanOut.debugPacer;
    await pumpEventQueue();
    final first = rig.sources.stremio.single;
    fanOut.setScope(SearchScope.only(a.id));
    await pumpEventQueue();
    expect(first.events.isClosed, isFalse, reason: 'a narrowing cuts nothing');

    // s3 leaves while the stream owes it: the stream is cut, s3 cut short,
    // and s1 and s2, owed and out of the scope, held, not cut short as the
    // old stream closes.
    fanOut.update(viewOf([a, s1, s2]));
    await pumpEventQueue();
    expect(rig.sources.stremio, hasLength(1));
    expect(first.events.isClosed, isTrue);
    expect(pacer.debugInside(_http), 0);
    expect(pacer.debugWaiting(_http), 0);
    expect(_statuses(fanOut.sections), [
      _searching,
      _searching,
      _searching,
      _cutShort,
    ]);
    for (final held in [s1, s2]) {
      expect(
        _toldOf(rig.changes, held),
        isNot(contains(_cutShort)),
        reason: held.id,
      );
    }
    // Out of the scope, a retry does nothing; another view keeps them held.
    fanOut
      ..retry(s1.id)
      ..update(viewOf([a, s1, s2]));
    await pumpEventQueue();
    expect(rig.sources.stremio, hasLength(1));
    // A held one that leaves is cut short as one never asked (Ruling 3G-39).
    fanOut.update(viewOf([a, s1]));
    await pumpEventQueue();
    expect(_statuses(fanOut.sections), [
      _searching,
      _searching,
      _cutShort,
      _cutShort,
    ]);

    // A widening asks the one still held, once.
    fanOut
      ..setScope(const SearchScope.all())
      ..setScope(const SearchScope.all());
    expect(rig.sources.stremio, hasLength(2));
    expect(rig.sources.stremio.last.addons, {s1.plugin});
    await pumpEventQueue();
    rig.sources.stremio.last.batch(s1.plugin, ['s1 new']);
    await rig.answerAll();
    expect(_statuses(fanOut.sections), [
      _results,
      _results,
      _cutShort,
      _cutShort,
    ]);
    expect(pacer.debugInside(_http), 0);
    expect(pacer.debugWaiting(_http), 0);
  });

  test(
    'an answer given as its add-on leaves, in the same turn, lands '
    'nothing once the stream is cut, and the same view again in that turn '
    "cuts nothing more (3G-5's re-review, X1 with I3's late answer)",
    () async {
      final s1 = addonEntry('s1.test');
      final s2 = addonEntry('s2.test');
      final s3 = addonEntry('s3.test');
      final rig = _rig();
      final fanOut = rig.start('dune', [s1, s2, s3]);
      final pacer = fanOut.debugPacer;
      await pumpEventQueue();
      final first = rig.sources.stremio.single;
      expect(first.sent, {s1.plugin, s2.plugin, s3.plugin});

      // s1 and s3 answer, and s3 leaves before the answers land: the stream
      // still owes both. The same view comes twice more in the turn.
      first
        ..batch(s1.plugin, ['s1 old'])
        ..batch(s3.plugin, ['s3 late']);
      fanOut
        ..update(viewOf([s1, s2]))
        ..update(viewOf([s1, s2]))
        ..update(viewOf([s1, s2]));
      expect(rig.sources.stremio, hasLength(2));
      final second = rig.sources.stremio.last;
      expect(second.addons, {s1.plugin, s2.plugin});
      await pumpEventQueue();
      // The answers given before the cut land nothing: s3 stays cut short, and
      // s1 waits on the new stream.
      expect(first.events.isClosed, isTrue);
      expect(rig.sources.stremio, hasLength(2));
      expect(_statuses(fanOut.sections), [_searching, _searching, _cutShort]);
      expect(_sectionOf(fanOut.sections, s3).hits, isEmpty);

      second
        ..batch(s1.plugin, ['s1 new'])
        ..batch(s2.plugin, ['s2 new']);
      await pumpEventQueue();
      expect(_statuses(fanOut.sections), [_results, _results, _cutShort]);
      expect(
        {
          for (final entry in [s1, s2, s3])
            entry.id: _titlesOf(_sectionOf(fanOut.sections, entry)),
        },
        {
          s1.id: ['s1 new'],
          s2.id: ['s2 new'],
          s3.id: <String>[],
        },
      );
      expect(pacer.debugInside(_http), 0);
      expect(pacer.debugWaiting(_http), 0);
    },
  );

  test(
    'a two-catalog add-on, owed and partly answered, still in the view at '
    "the cut is asked again from empty, nothing doubled (3G-5's re-review, "
    'C3a)',
    () => fakeAsync((time) {
      final m = addonEntry('m.test');
      final s3 = addonEntry('s3.test');
      final rig = _rig();
      rig.sources.catalogCount[m.plugin] = 2;
      final fanOut = rig.start('dune', [m, s3]);
      final pacer = fanOut.debugPacer;
      time.elapse(Duration.zero);
      final first = rig.sources.stremio.single;
      expect(first.sentCatalogs, hasLength(3));
      first.batch(m.plugin, ['m0 old']);
      time.elapse(kOtherListsWait);
      expect(_sectionOf(fanOut.sections, m).status, _results);

      // s3 leaves while the stream owes it, and m's second catalog: m follows
      // its entry again from empty, asked in a new stream.
      fanOut.update(viewOf([m]));
      expect(_sectionOf(fanOut.sections, m).status, _searching);
      expect(_sectionOf(fanOut.sections, m).hits, isEmpty);
      expect(_sectionOf(fanOut.sections, s3).status, _cutShort);
      expect(rig.sources.stremio, hasLength(2));
      final second = rig.sources.stremio.last;
      expect(second.addons, {m.plugin});
      time.elapse(Duration.zero);
      expect(second.sentCatalogs, {(m.plugin, 0), (m.plugin, 1)});
      // The old stream's late answer lands nothing.
      first.batch(m.plugin, ['m1 old'], catalog: 1);
      time.elapse(kOtherListsWait);
      expect(_sectionOf(fanOut.sections, m).hits, isEmpty);
      second.batch(m.plugin, ['m0 new']);
      time.elapse(kOtherListsWait);
      expect(_sectionOf(fanOut.sections, m).status, _results);
      second.batch(m.plugin, ['m1 new'], catalog: 1);
      time.elapse(Duration.zero);
      expect(_titlesOf(_sectionOf(fanOut.sections, m)), ['m0 new', 'm1 new']);
      expect(pacer.debugInside(_http), 0);
      expect(pacer.debugWaiting(_http), 0);
      fanOut.cancel();
    }),
  );

  test(
    'a two-catalog add-on, owed and partly answered, that leaves keeps its '
    'hits as results, a late answer of its other catalog landing nothing, '
    "and coming back it is asked nothing (3G-5's re-review, C3b; Ruling "
    "3G-49's N-2: only an add-on cut short follows its entry again)",
    () async {
      final m = addonEntry('m.test');
      final s1 = addonEntry('s1.test');
      final rig = _rig();
      rig.sources.catalogCount[m.plugin] = 2;
      final fanOut = rig.start('dune', [m, s1]);
      final pacer = fanOut.debugPacer;
      await pumpEventQueue();
      final first = rig.sources.stremio.single;
      first.batch(m.plugin, ['m0']);
      await pumpEventQueue();

      // m leaves while the stream owes its second catalog: it keeps its hits,
      // and s1 is asked again.
      fanOut.update(viewOf([s1]));
      expect(_sectionOf(fanOut.sections, m).status, _results);
      expect(_titlesOf(_sectionOf(fanOut.sections, m)), ['m0']);
      expect(rig.sources.stremio, hasLength(2));
      expect(rig.sources.stremio.last.addons, {s1.plugin});
      await pumpEventQueue();
      first.batch(m.plugin, ['m1 late'], catalog: 1);
      rig.sources.stremio.last.batch(s1.plugin, ['s1 new']);
      await pumpEventQueue();
      expect(_titlesOf(_sectionOf(fanOut.sections, m)), ['m0']);
      expect(_statuses(fanOut.sections), [_results, _results]);

      // m comes back: what it holds stays, and nothing asks it.
      final kept = _sectionOf(fanOut.sections, m);
      fanOut.update(viewOf([m, s1]));
      await pumpEventQueue();
      expect(rig.sources.stremio, hasLength(2));
      expect(_sectionOf(fanOut.sections, m), kept);
      expect(pacer.debugInside(_http), 0);
      expect(pacer.debugWaiting(_http), 0);
    },
  );
}
