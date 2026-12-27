// Plan 2J (Task 2J-6; Rulings 2J-5, 2J-6 and 2J-22 (7); Ruling 2J-23's I5,
// I6 and M16; Review Focus 2): the search fan-out the search screen drives.
//
// - One CallScope and one FanOutPacer per query. SkyStream's calls enter the
//   js lane and CloudStream's the cloudstream lane, each with its plugin as
//   the owner. Stremio's add-ons are searched in one stream, whose catalog
//   requests enter the http lane with the same pacer.
// - A section is known by its provider's id and keeps its place. Answers
//   land in place, a pending plugin's section becomes its providers', a
//   provider that joins takes its place, and one that leaves keeps its
//   section until the next query.
// - The cut is the fan-out's: a SkyStream or CloudStream answer goes through
//   the search feature's title words (keep), then the first 20 are kept.
//   Stremio's add-ons match for themselves.
// - Nuvio's one section (plan 3G, Task 3G-4, Ruling 3G-5) is TMDB's search,
//   one request outside the pacer, unjudged; with no key at the query's
//   start it has none; and while the fan-out is paused its request waits
//   for the resume.
//
// Its SearchSources is a fake whose answers the test completes. For the lane
// cases each of its calls runs as an ExtensionCall on the provider's lane of a
// real LaneScheduler(limits: LaneLimits(js: 2, cloudstream: 1, http: 4)), so
// the scheduler's books are real (I5).
import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_data/sky_data.dart'
    show
        ExtensionIds,
        MetadataCancelled,
        TmdbBlocked,
        TmdbNoKey,
        TmdbNotFound,
        TmdbOffline,
        TmdbRateLimited,
        TmdbRefused,
        TmdbUnreadable;
import 'package:sky_extensions/sky_extensions.dart';
import 'package:skystream/common/extensions/failure_reason.dart';
import 'package:skystream/common/extensions/search_fan_out.dart';
import 'package:skystream/common/extensions/search_sources.dart';
import 'package:skystream/common/extensions/searchable_providers.dart';
import 'package:skystream/common/extensions/stremio_addon_ref.dart';
import 'package:skystream/common/search/search_order.dart' show kOtherListsWait;
import 'package:skystream/common/search/search_scope.dart';

import '../../support/search_fakes.dart' show nuvioEntry;

const _searching = SearchSectionStatus.searching;
const _results = SearchSectionStatus.results;
const _none = SearchSectionStatus.none;
const _failed = SearchSectionStatus.failed;
const _cutShort = SearchSectionStatus.cutShort;

const _pending = SearchableState.pending;

/// SkyStream's [packageName]: its base provider, or its sub-provider [sub].
SearchableProvider _sky(
  String packageName, {
  String? sub,
  SearchableState state = SearchableState.ready,
}) {
  final plugin = ExtensionId(ExtensionSystem.skystream, packageName);
  return SearchableProvider(
    id: sub == null ? plugin.key : '${plugin.key}::$sub',
    system: ExtensionSystem.skystream,
    plugin: plugin,
    provider: sub,
    name: sub ?? packageName,
    state: state,
  );
}

/// The CloudStream plugin [name]'s provider [provider], or its one
/// plugin-wide entry.
SearchableProvider _cs(
  String name, {
  String? provider,
  SearchableState state = SearchableState.ready,
}) {
  final plugin = ExtensionId(ExtensionSystem.cloudstream, 'a1b2c3d4e5/$name');
  return SearchableProvider(
    id: provider == null
        ? plugin.key
        : CloudStreamProviderId.format(plugin, provider),
    system: ExtensionSystem.cloudstream,
    plugin: plugin,
    provider: provider,
    name: provider ?? name,
    state: state,
  );
}

/// The Stremio add-on at `https://<host>/manifest.json`.
SearchableProvider _addon(
  String host, {
  SearchableState state = SearchableState.ready,
}) {
  final addon = ExtensionIds.stremio('https://$host/manifest.json');
  return SearchableProvider(
    id: 'stremio:${stremioAddonRef(addon)}',
    system: ExtensionSystem.stremio,
    plugin: addon,
    name: host,
    state: state,
  );
}

SearchableProviders _view(List<SearchableProvider> entries) =>
    SearchableProviders(entries);

/// [count] titles, `t0` to `t<count - 1>`.
List<String> _titles(int count) => [for (var i = 0; i < count; i++) 't$i'];

List<String> _ids(List<SearchSection> sections) => [
  for (final section in sections) section.provider.id,
];

List<SearchSectionStatus> _statuses(List<SearchSection> sections) => [
  for (final section in sections) section.status,
];

List<String> _titlesOf(SearchSection section) => [
  for (final hit in section.hits) hit.title,
];

/// [provider]'s section in [sections].
SearchSection _sectionOf(
  List<SearchSection> sections,
  SearchableProvider provider,
) => sections.firstWhere((section) => section.provider.id == provider.id);

/// One provider's answer: [titles], each item made a hit only when asked.
final class _Answer implements ProviderAnswer {
  _Answer(this.titles);

  @override
  final List<String> titles;

  /// The indices made hits, in order.
  final made = <int>[];

  @override
  SearchHit hitAt(int index) {
    made.add(index);
    final title = titles[index];
    return SearchHit(
      title: title,
      target: ProviderTitle(
        const ExtensionId(ExtensionSystem.skystream, 'com.test.hits'),
        'https://site.test/$index',
        name: title,
      ),
    );
  }
}

/// One search the fake was asked; the test completes [answer].
final class _Call {
  _Call(this.provider, this.query, this.scope);

  final SearchableProvider provider;
  final String query;
  final CallScope scope;
  final answer = Completer<ProviderAnswer>();

  void answerWith(List<String> titles) => answer.complete(_Answer(titles));

  void fail(ExtensionFailure failure) => answer.completeError(failure);
}

/// One Stremio search the fake was asked; the test gives its events and
/// closes it.
final class _StremioSearch {
  _StremioSearch(this.query, this.addons, this.scope, this.pacer);

  final String query;
  final Set<ExtensionId> addons;
  final CallScope scope;
  final FanOutPacer pacer;
  final events = StreamController<CallResult<StremioSearchBatch>>();

  final _places = <ExtensionId, int>{};

  /// A catalog of [addon]'s answer: an item named for each of [names]. Its
  /// place is the next one of the add-on's, unless [place] says another.
  void batch(ExtensionId addon, List<String> names, {int? place}) => events.add(
    CallValue(
      addon,
      StremioSearchBatch(
        addon: StremioAddon(
          id: addon,
          manifestUrl: addon.id,
          manifest: const StremioManifest(name: 'Add-on'),
        ),
        catalog: const StremioCatalog(type: 'movie', id: 'top', name: 'Top'),
        place: place ?? _places.update(addon, (n) => n + 1, ifAbsent: () => 0),
        items: [
          for (final name in names)
            StremioMetaPreview(id: 'tt-$name', type: 'movie', name: name),
        ],
      ),
    ),
  );

  /// A catalog of [addon]'s failure.
  void fail(ExtensionId addon, ExtensionFailure failure) =>
      events.add(CallError(addon, failure));

  Future<void> close() => events.close();
}

/// One TMDB search the fake was asked, for Nuvio's section; the test
/// completes [answer].
final class _TmdbCall {
  _TmdbCall(this.query, this.scope);

  final String query;
  final CallScope scope;
  final answer = Completer<List<SearchHit>>();

  /// Answers a TMDB film for each of [titles], its id its place, from 1.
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

/// The sources, faked. With a [scheduler], each search runs as an
/// ExtensionCall on its provider's lane of it, until the test answers it.
final class _Sources implements SearchSources {
  _Sources({this.scheduler});

  final ExtensionScheduler? scheduler;

  /// Whether TMDB's key reads set: true unless the test says otherwise.
  @override
  bool canSearchTmdb = true;

  /// Every search asked, in order.
  final calls = <_Call>[];

  /// Every TMDB search asked, in order.
  final tmdb = <_TmdbCall>[];

  /// The provider of each search whose call started on [scheduler], in the
  /// order they started.
  final started = <String>[];

  /// Every Stremio search asked, in order.
  final stremio = <_StremioSearch>[];

  /// How many catalogs [stremioCatalogs] names for each add-on: one unless
  /// given.
  final catalogs = <ExtensionId, int>{};

  @override
  Future<ProviderAnswer> search(
    SearchableProvider provider,
    String query, {
    required CallScope scope,
    CallPriority priority = CallPriority.onScreen,
  }) {
    final call = _Call(provider, query, scope);
    calls.add(call);
    final scheduler = this.scheduler;
    if (scheduler == null) return call.answer.future;
    return scheduler.run(
      ExtensionCall<ProviderAnswer>(
        extension: provider.plugin,
        lane: provider.system == ExtensionSystem.cloudstream
            ? ExtensionLane.cloudstream
            : ExtensionLane.js,
        priority: priority,
        timeout: const Duration(minutes: 1),
        scope: scope,
        run: (_) {
          started.add(provider.id);
          return call.answer.future;
        },
      ),
    );
  }

  @override
  List<ExtensionId> stremioCatalogs(Set<ExtensionId> addons) => [
    for (final addon in addons)
      for (var i = 0; i < (catalogs[addon] ?? 1); i++) addon,
  ];

  @override
  Stream<CallResult<StremioSearchBatch>> searchStremio(
    String query, {
    required Set<ExtensionId> addons,
    required CallScope scope,
    required FanOutPacer pacer,
  }) {
    final search = _StremioSearch(query, addons, scope, pacer);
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

/// A test's scheduler and sources, and every list each fan-out told.
final class _Rig {
  _Rig(this.scheduler, this.sources);

  final LaneScheduler scheduler;
  final _Sources sources;

  /// Each list onChange gave, in order.
  final changes = <List<SearchSection>>[];

  /// A fan-out of [query] over [view], telling [into] (else [changes]),
  /// cancelled after the test.
  SearchFanOut start(
    String query,
    SearchableProviders view, {
    SearchTitleFilter? keep,
    List<List<SearchSection>>? into,
  }) {
    final fanOut = SearchFanOut(
      query: query,
      providers: view,
      sources: sources,
      scheduler: scheduler,
      onChange: (sections) => (into ?? changes).add(sections),
      keep: keep,
    );
    addTearDown(fanOut.cancel);
    return fanOut;
  }

  /// The last search asked of [provider].
  _Call callOf(SearchableProvider provider) =>
      sources.calls.lastWhere((call) => call.provider.id == provider.id);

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

/// A rig over `LaneScheduler(limits: LaneLimits(js: 2, cloudstream: 1, http:
/// 4))`. With [lanes], the sources' searches run on it.
_Rig _rig({bool lanes = false}) {
  final scheduler = LaneScheduler(
    limits: const LaneLimits(js: 2, cloudstream: 1, http: 4),
  );
  addTearDown(scheduler.close);
  return _Rig(scheduler, _Sources(scheduler: lanes ? scheduler : null));
}

void main() {
  test("every ready provider has a searching section at once, in the view's "
      'order', () {
    final rig = _rig();
    final view = _view([
      _sky('com.a'),
      _sky('com.b', sub: 'x'),
      _cs('C', provider: 'C1'),
      _addon('s.test'),
    ]);
    final fanOut = rig.start('dune', view);

    expect(_ids(fanOut.sections), [
      for (final entry in view.providers) entry.id,
    ]);
    expect(_statuses(fanOut.sections), everyElement(_searching));
    expect([for (final s in fanOut.sections) s.provider], view.providers);
    // Each asked at once: SkyStream's and CloudStream's searches, and
    // Stremio's one stream.
    expect(
      rig.sources.calls.map((call) => call.provider),
      view.providers.take(3),
    );
    expect(rig.sources.calls.map((call) => call.query).toSet(), {'dune'});
    expect(rig.sources.stremio.single.addons, {view.providers[3].plugin});
    expect(rig.sources.stremio.single.query, 'dune');
    expect(rig.changes, isEmpty, reason: 'the first sections are read');
  });

  test('answers land in place, in any order, and no section moves', () async {
    final rig = _rig();
    final a = _sky('com.a');
    final b = _cs('B', provider: 'B1');
    final c = _sky('com.c');
    final fanOut = rig.start('t', _view([a, b, c]));
    final order = [a.id, b.id, c.id];

    rig.callOf(c).answerWith(['c1']);
    await pumpEventQueue();
    expect(_ids(fanOut.sections), order);
    expect(_statuses(fanOut.sections), [_searching, _searching, _results]);

    rig.callOf(b).answerWith(const []);
    await pumpEventQueue();
    expect(_ids(fanOut.sections), order);
    expect(_statuses(fanOut.sections), [_searching, _none, _results]);

    rig.callOf(a).answerWith(['a1', 'a2']);
    await pumpEventQueue();
    expect(_ids(fanOut.sections), order);
    expect(_statuses(fanOut.sections), [_results, _none, _results]);
    expect(_titlesOf(fanOut.sections[0]), ['a1', 'a2']);
    expect(_titlesOf(fanOut.sections[2]), ['c1']);

    // Each answer told, each time in the same order.
    expect(rig.changes, hasLength(3));
    for (final change in rig.changes) {
      expect(_ids(change), order);
    }
    expect(rig.changes.last, fanOut.sections);
  });

  test("a pending plugin's section becomes its two providers' sections in "
      "its place; a provider that joins mid-query takes its place in the "
      "view's order and is searched; one that leaves keeps its section; "
      'every other section keeps its key', () async {
    final rig = _rig();
    final a = _sky('com.a');
    final p = _sky('com.p', state: _pending);
    final c1 = _cs('C', provider: 'C1');
    final l = _sky('com.l');
    final fanOut = rig.start('t', _view([a, p, c1, l]));
    expect(_ids(fanOut.sections), [a.id, p.id, c1.id, l.id]);
    // l answers, then leaves the view.
    rig.callOf(l).answerWith(['l1']);
    await pumpEventQueue();
    final before = {
      for (final section in fanOut.sections) section.provider.id: section,
    };

    final n = _sky('com.n');
    final px = _sky('com.p', sub: 'x');
    final py = _sky('com.p', sub: 'y');
    final j1 = _cs('J', provider: 'J1');
    fanOut.update(_view([a, n, px, py, c1, j1]));

    final after = [a.id, n.id, px.id, py.id, c1.id, j1.id, l.id];
    expect(_ids(fanOut.sections), after);
    expect(rig.changes.last, fanOut.sections, reason: 'the update is told');
    // Every other section keeps its key, its place and what it holds.
    for (final kept in [a, c1, l]) {
      expect(_sectionOf(fanOut.sections, kept), before[kept.id]);
    }
    expect(_titlesOf(_sectionOf(fanOut.sections, l)), ['l1']);
    for (final joined in [n, px, py, j1]) {
      expect(_sectionOf(fanOut.sections, joined).status, _searching);
      expect(_sectionOf(fanOut.sections, joined).provider, joined);
    }

    // Each new one is searched as its lane makes room, and answers move
    // nothing.
    await rig.answerAll();
    expect(
      rig.sources.calls.map((call) => call.provider.id),
      unorderedEquals([a.id, c1.id, l.id, n.id, px.id, py.id, j1.id]),
    );
    expect(_ids(fanOut.sections), after);
    expect(_statuses(fanOut.sections), everyElement(_results));
    expect(_titlesOf(_sectionOf(fanOut.sections, l)), ['l1']);
    expect(_titlesOf(_sectionOf(fanOut.sections, px)), ['${px.id} hit']);
  });

  test('5,000 items keep the first 100', () async {
    final rig = _rig();
    final fanOut = rig.start('t', _view([_sky('com.a')]));
    final answer = _Answer(_titles(5000));
    rig.sources.calls.single.answer.complete(answer);
    await pumpEventQueue();

    final section = fanOut.sections.single;
    expect(section.status, _results);
    expect(_titlesOf(section), _titles(100));
    expect(kSearchSectionMax, 100);
    expect(answer.made, [
      for (var i = 0; i < 100; i++) i,
    ], reason: 'a hit is made for each item kept, and no other');
  });

  group('the title words (Ruling 2J-22 (7))', () {
    test('keep runs before the cap', () async {
      final rig = _rig();
      final judged = <List<String>>[];
      Future<List<int>> everyTenth(String query, List<String> titles) async {
        judged.add(titles);
        return [for (var i = 0; i < titles.length; i += 10) i];
      }

      final fanOut = rig.start('t', _view([_sky('com.a')]), keep: everyTenth);
      rig.sources.calls.single.answerWith(_titles(5000));
      await pumpEventQueue();

      expect(judged.single, _titles(5000), reason: 'every title, uncut');
      // The 1st, the 11th, the 21st and on: 100 in all, in order.
      expect(_titlesOf(fanOut.sections.single), [
        for (var i = 0; i < 1000; i += 10) 't$i',
      ]);
    });

    test("keep runs for SkyStream and CloudStream answers, and never for "
        "Stremio's", () async {
      final rig = _rig();
      final queries = <String>[];
      final judged = <List<String>>[];
      Future<List<int>> holdingTheQuery(
        String query,
        List<String> titles,
      ) async {
        queries.add(query);
        judged.add(titles);
        return [
          for (final (i, title) in titles.indexed)
            if (title.toLowerCase().contains(query)) i,
        ];
      }

      final stremio = _addon('s.test');
      final fanOut = rig.start(
        'dune',
        _view([_sky('com.a'), _cs('B', provider: 'B1'), stremio]),
        keep: holdingTheQuery,
      );
      rig.sources.calls[0].answerWith(['Dune', 'Arrival', 'Dune: Part Two']);
      rig.sources.calls[1].answerWith(['Arrival', 'Dune']);
      final search = rig.sources.stremio.single;
      search.batch(stremio.plugin, ['Arrival', 'Dune']);
      await search.close();
      await pumpEventQueue();

      expect(queries, ['dune', 'dune']);
      expect(judged, [
        ['Dune', 'Arrival', 'Dune: Part Two'],
        ['Arrival', 'Dune'],
      ]);
      expect(_titlesOf(fanOut.sections[0]), ['Dune', 'Dune: Part Two']);
      expect(_titlesOf(fanOut.sections[1]), ['Dune']);
      // Stremio's add-ons match for themselves: none is left out, and the
      // nearest comes first.
      expect(_titlesOf(fanOut.sections[2]), ['Dune', 'Arrival']);
    });

    test('with no keep, every title is kept', () async {
      final rig = _rig();
      final fanOut = rig.start('dune', _view([_sky('com.a')]));
      rig.sources.calls.single.answerWith([
        'Dune',
        'Arrival',
        'Dune: Part Two',
      ]);
      await pumpEventQueue();
      expect(_titlesOf(fanOut.sections.single), [
        'Dune',
        'Arrival',
        'Dune: Part Two',
      ]);
    });

    test('a retry filters again; a cancel while keep runs changes '
        'nothing', () async {
      final rig = _rig();
      var judged = 0;
      Completer<List<int>>? held;
      Future<List<int>> firstTwo(String query, List<String> titles) {
        judged++;
        return held?.future ?? Future.value(const [0, 1]);
      }

      final a = _sky('com.a');
      final b = _sky('com.b');
      final fanOut = rig.start('t', _view([a, b]), keep: firstTwo);
      rig.callOf(a).answerWith(['a0', 'a1', 'a2']);
      rig
          .callOf(b)
          .fail(ExtensionTimedOut(b.plugin, const Duration(seconds: 90)));
      await pumpEventQueue();
      expect(judged, 1, reason: 'a failure has nothing to judge');
      expect(_statuses(fanOut.sections), [_results, _failed]);

      fanOut.retry(b.id);
      expect(_sectionOf(fanOut.sections, b).status, _searching);
      rig.callOf(b).answerWith(['b0', 'b1', 'b2']);
      await pumpEventQueue();
      expect(judged, 2, reason: "the retry's answer is judged too");
      expect(_titlesOf(_sectionOf(fanOut.sections, b)), ['b0', 'b1']);

      // Another query, cancelled while its answer is judged.
      final told = <List<SearchSection>>[];
      final second = rig.start('u', _view([a]), keep: firstTwo, into: told);
      held = Completer();
      rig.callOf(a).answerWith(['x0', 'x1']);
      await pumpEventQueue();
      expect(judged, 3);
      second.cancel();
      held.complete(const [0, 1]);
      await pumpEventQueue();
      expect(second.sections.single.status, _searching);
      expect(second.sections.single.hits, isEmpty);
      expect(told, isEmpty);
    });

    // Ruling 2J-44 (2): the words are judged outside the pacer's place, so
    // an isolate's round trip over 5,000 titles holds no lane.
    test('the title words are judged once the call has left the pacer: the '
        "next provider's call starts while they run", () async {
      final rig = _rig(lanes: true);
      final judging = Completer<List<int>>();
      var judged = 0;
      Future<List<int>> keep(String query, List<String> titles) {
        judged++;
        return judging.future;
      }

      final a = _sky('com.a');
      final b = _sky('com.b');
      final c = _sky('com.c');
      final fanOut = rig.start('t', _view([a, b, c]), keep: keep);
      await pumpEventQueue();
      // js has two slots: a and b are in, c waits.
      expect(rig.sources.started, [a.id, b.id]);
      expect(fanOut.debugPacer.debugWaiting(ExtensionLane.js), 1);

      rig.callOf(a).answerWith(['a0']);
      await pumpEventQueue();
      expect(judged, 1, reason: "a's words are being judged");
      expect(rig.sources.started, [
        a.id,
        b.id,
        c.id,
      ], reason: 'c went in as a left, before its words were judged');
      expect(fanOut.debugPacer.debugInside(ExtensionLane.js), 2);
      expect(fanOut.debugPacer.debugWaiting(ExtensionLane.js), 0);

      judging.complete(const [0]);
      await pumpEventQueue();
      expect(fanOut.sections[0].status, _results);
      expect(_titlesOf(fanOut.sections[0]), ['a0']);
    });
  });

  test('each failure reads its reason; never its message', () async {
    final rig = _rig();
    const said = 'the plugin said k3y=abc at https://h.test/k3y';
    final timeout = _sky('com.timeout');
    final check = _sky('com.check');
    final offline = _cs('Off', provider: 'O1');
    final other = _cs('Other', provider: 'X1');
    final fanOut = rig.start('t', _view([timeout, check, offline, other]));

    rig
        .callOf(timeout)
        .fail(ExtensionTimedOut(timeout.plugin, const Duration(seconds: 90)));
    rig.callOf(check).fail(ExtensionNeedsPerson(check.plugin, 'h.test'));
    rig.callOf(offline).fail(ExtensionNetworkFailed(offline.plugin, said));
    await pumpEventQueue();
    // CloudStream's lane has one slot: the next is asked now.
    rig.callOf(other).fail(ExtensionFailed(other.plugin, said));
    await pumpEventQueue();

    expect(_statuses(fanOut.sections), everyElement(_failed));
    expect(
      [for (final s in fanOut.sections) s.failure],
      [
        FailureReason.timeout,
        FailureReason.needsCheck,
        FailureReason.offline,
        FailureReason.other,
      ],
    );
    for (final section in fanOut.sections) {
      expect(section.hits, isEmpty);
      expect('$section', isNot(contains('said')));
      expect('$section', isNot(contains('k3y')));
      expect('$section', isNot(contains('h.test')));
    }
    // Each failed call gave its place back once (Ruling 2J-44 (1)).
    for (final lane in [ExtensionLane.js, ExtensionLane.cloudstream]) {
      expect(fanOut.debugPacer.debugInside(lane), 0, reason: '$lane');
      expect(fanOut.debugPacer.debugWaiting(lane), 0, reason: '$lane');
    }

    // Every kind of failure, by its reason.
    final plugin = timeout.plugin;
    expect(
      failureReasonOf(ExtensionTimedOut(plugin, const Duration(seconds: 1))),
      FailureReason.timeout,
    );
    expect(
      failureReasonOf(ExtensionNeedsPerson(plugin, 'h.test')),
      FailureReason.needsCheck,
    );
    expect(
      failureReasonOf(ExtensionNetworkFailed(plugin, said)),
      FailureReason.offline,
    );
    for (final failure in <ExtensionFailure>[
      ExtensionFailed(plugin, said),
      ExtensionCrashed(plugin, said),
      ExtensionOutOfMemory(plugin, 256),
      ExtensionTooLarge(plugin, 512, 256),
      ExtensionCancelled(plugin),
    ]) {
      expect(
        failureReasonOf(failure),
        FailureReason.other,
        reason: failure.kind,
      );
    }
  });

  test('an error that is no extension failure, a source\'s or the title '
      "filter's, reads failed, reason other; an index the filter gives that "
      'names no title is passed over', () async {
    final rig = _rig();
    var broken = true;
    Future<List<int>> keep(String query, List<String> titles) async {
      if (broken) throw StateError('the filter broke');
      return const [-1, 0, 99, 2];
    }

    final a = _sky('com.a');
    final b = _sky('com.b');
    final fanOut = rig.start('t', _view([a, b]), keep: keep);
    rig.callOf(a).answer.completeError(StateError('the source broke'));
    rig.callOf(b).answerWith(['b0', 'b1', 'b2']);
    await pumpEventQueue();
    expect(_statuses(fanOut.sections), [_failed, _failed]);
    expect(
      [for (final section in fanOut.sections) section.failure],
      [FailureReason.other, FailureReason.other],
    );

    // Each runs again on Try again.
    broken = false;
    fanOut
      ..retry(a.id)
      ..retry(b.id);
    rig.callOf(a).answerWith(['a0', 'a1', 'a2']);
    rig.callOf(b).answerWith(['b0', 'b1', 'b2']);
    await pumpEventQueue();
    expect(_titlesOf(fanOut.sections[0]), ['a0', 'a2']);
    expect(_titlesOf(fanOut.sections[1]), ['b0', 'b2']);
  });

  // Ruling 2J-44 (4): the screen's callback is no provider's failure.
  test('a throwing onChange never fails a provider that answered: the throw '
      'is the callback\'s alone, and the section keeps its titles', () async {
    final rig = _rig();
    final a = _sky('com.a');
    final errors = <Object>[];
    late final SearchFanOut fanOut;
    await runZonedGuarded(() async {
      fanOut = SearchFanOut(
        query: 't',
        providers: _view([a]),
        sources: rig.sources,
        scheduler: rig.scheduler,
        onChange: (sections) => throw StateError('the screen is gone'),
      );
      rig.callOf(a).answerWith(['a1', 'a2']);
      await pumpEventQueue();
    }, (error, stack) => errors.add(error));
    addTearDown(fanOut.cancel);

    expect(fanOut.sections.single.status, _results);
    expect(fanOut.sections.single.failure, isNull);
    expect(_titlesOf(fanOut.sections.single), ['a1', 'a2']);
    // Thrown once, where the callback was called, and swallowed nowhere.
    expect(errors, [isA<StateError>()]);
  });

  test('a cancel the query did not make is cut short; Try again re-runs '
      'that provider alone', () async {
    final rig = _rig();
    final a = _sky('com.a');
    final b = _sky('com.b');
    final fanOut = rig.start('t', _view([a, b]));

    // a's runtime closed, say: a cancel the query's scope did not make.
    rig.callOf(a).fail(ExtensionCancelled(a.plugin));
    await pumpEventQueue();
    expect(_statuses(fanOut.sections), [_cutShort, _searching]);
    expect(fanOut.sections[0].failure, isNull);
    // a gave its place back once, and b's is still taken (Ruling 2J-44 (1)).
    expect(fanOut.debugPacer.debugInside(ExtensionLane.js), 1);

    fanOut.retry(a.id);
    expect(_statuses(fanOut.sections), [_searching, _searching]);
    expect(rig.changes.last, fanOut.sections);
    expect(rig.sources.calls.map((call) => call.provider), [a, b, a]);
    rig.callOf(a).answerWith(['a1']);
    await pumpEventQueue();
    expect(_statuses(fanOut.sections), [_results, _searching]);
    expect(_titlesOf(fanOut.sections[0]), ['a1']);
    expect(fanOut.debugPacer.debugInside(ExtensionLane.js), 1);

    // Only a failed or cut-short section re-runs.
    fanOut
      ..retry(a.id)
      ..retry(b.id)
      ..retry('skystream:com.none');
    expect(rig.sources.calls, hasLength(3));
    // The retry runs under the query's scope: the query's cancel ends it.
    final retried = rig.sources.calls[2];
    expect(retried.scope.isCancelled, isFalse);
    fanOut.cancel();
    expect(retried.scope.isCancelled, isTrue);
  });

  test("a site's clear asks a section again that came back without titles, an "
      'empty one too, which retry leaves alone', () async {
    final rig = _rig();
    final empty = _sky('com.empty');
    final thrown = _cs('plug', provider: 'Thrown');
    final full = _addon('full.test');
    final cut = _addon('cut.test');
    final view = _view([empty, thrown, full, cut]);
    final fanOut = rig.start('t', view);
    List<bool> askAll() => [
      for (final entry in view.providers) fanOut.askAgain(entry.id),
    ];

    // Each still searches: nothing is asked twice at once.
    expect(askAll(), [false, false, false, false]);
    rig.callOf(empty).answerWith(const []);
    rig.callOf(thrown).fail(ExtensionFailed(thrown.plugin, 'down'));
    final stream = rig.sources.stremio.single..batch(full.plugin, ['f0']);
    await stream.close();
    await pumpEventQueue();
    expect(_statuses(fanOut.sections), [_none, _failed, _results, _cutShort]);

    // Try again is for what failed: an empty one has answered.
    fanOut.retry(empty.id);
    expect(_statuses(fanOut.sections).first, _none);
    expect(rig.sources.calls, hasLength(2));

    // The clear's ask: the three without titles, each alone, told once each.
    rig.changes.clear();
    expect(askAll(), [true, true, false, true]);
    expect(rig.changes, hasLength(3));
    expect(rig.changes.last, fanOut.sections);
    expect(_statuses(fanOut.sections), [
      _searching,
      _searching,
      _results,
      _searching,
    ]);
    expect(rig.sources.calls.map((call) => call.provider), [
      empty,
      thrown,
      empty,
      thrown,
    ]);
    expect(rig.sources.stremio, hasLength(2));
    expect(rig.sources.stremio.last.addons, {cut.plugin});
    rig.callOf(empty).answerWith(['e0']);
    rig.callOf(thrown).answerWith(const []);
    await pumpEventQueue();
    expect(_titlesOf(fanOut.sections[0]), ['e0']);
    expect(_titlesOf(fanOut.sections[2]), ['f0']);
    expect(fanOut.sections[1].status, _none);

    // Neither one out of the scope, nor one whose provider left the view, nor
    // one of no section, nor any once the query is over.
    fanOut.setScope(SearchScope.only(empty.id));
    expect(fanOut.askAgain(thrown.id), isFalse);
    fanOut
      ..setScope(const SearchScope.all())
      ..update(_view([empty, full, cut]));
    expect(fanOut.askAgain(thrown.id), isFalse);
    expect(fanOut.askAgain('skystream:com.none'), isFalse);
    fanOut.update(view);
    // Paused, it is held as any ask is, and goes at the resume.
    fanOut.pause();
    expect(fanOut.askAgain(thrown.id), isTrue);
    expect(rig.sources.calls, hasLength(4));
    fanOut.resume();
    await pumpEventQueue();
    expect(rig.sources.calls, hasLength(5));
    rig.callOf(thrown).answerWith(const []);
    await pumpEventQueue();
    fanOut.cancel();
    expect(fanOut.askAgain(thrown.id), isFalse);
    expect(rig.sources.calls, hasLength(5));
  });

  test('the sections asked are those in the scope whose providers were asked, '
      'however they ended', () async {
    final rig = _rig();
    final a = _sky('com.a');
    final p = _sky('com.p', state: _pending);
    final f = _sky('com.f', state: SearchableState.failed);
    final b = _cs('plug', provider: 'B');
    final fanOut = rig.start('t', _view([a, p, f, b]));
    List<String> asked() => _ids(fanOut.askedSections);

    // Not the one still loading, nor the one that couldn't.
    expect(_ids(fanOut.sections), [a.id, p.id, f.id, b.id]);
    expect(asked(), [a.id, b.id]);
    final ready = _sky('com.p');
    fanOut.update(_view([a, ready, f, b]));
    expect(asked(), [a.id, p.id, b.id]);

    // One that has ended is among them, whatever it came to, and so is one
    // whose provider left since.
    rig.callOf(a).answerWith(const []);
    rig.callOf(b).fail(ExtensionFailed(b.plugin, 'down'));
    await pumpEventQueue();
    fanOut.update(_view([ready, f, b]));
    expect(_statuses(fanOut.askedSections), [_none, _searching, _failed]);
    expect(asked(), [a.id, p.id, b.id]);

    // The scope's alone.
    fanOut.setScope(SearchScope.only(b.id));
    expect(asked(), [b.id]);
    fanOut.setScope(const SearchScope.all());
    expect(asked(), [a.id, p.id, b.id]);
  });

  test('Stremio: an add-on\'s catalogs make one section; a stream closing '
      'early is cut short; all failed is failed; items and a failure show '
      'the items', () async {
    final rig = _rig();
    final gathered = _addon('one.test');
    final early = _addon('two.test');
    final allFailed = _addon('three.test');
    final mixed = _addon('four.test');
    final empty = _addon('five.test');
    final halfFailed = _addon('six.test');
    final addons = [gathered, early, allFailed, mixed, empty, halfFailed];
    for (final addon in addons) {
      rig.sources.catalogs[addon.plugin] = 2;
    }
    final fanOut = rig.start('t', _view(addons));

    final search = rig.sources.stremio.single;
    expect(search.addons, {for (final addon in addons) addon.plugin});
    expect(search.pacer, same(fanOut.debugPacer));
    // Two catalogs gathered into one section, up to 100: the first's titles
    // wait for the second's.
    search.batch(gathered.plugin, [for (var i = 0; i < 60; i++) 'a$i']);
    await pumpEventQueue();
    expect(_sectionOf(fanOut.sections, gathered).status, _searching);
    search.batch(gathered.plugin, [for (var i = 0; i < 60; i++) 'b$i']);
    // One answer of two, then the stream closes.
    search.batch(early.plugin, const []);
    // Both catalogs failed: the first's reason.
    search.fail(
      allFailed.plugin,
      ExtensionTimedOut(allFailed.plugin, const Duration(seconds: 12)),
    );
    search.fail(allFailed.plugin, ExtensionFailed(allFailed.plugin, '500'));
    // Items and a failure.
    search.fail(mixed.plugin, ExtensionNetworkFailed(mixed.plugin, 'gone'));
    search.batch(mixed.plugin, ['m0']);
    // Two answers of nothing.
    search.batch(empty.plugin, const []);
    search.batch(empty.plugin, const []);
    // One failure of two, then the stream closes.
    search.fail(
      halfFailed.plugin,
      ExtensionNeedsPerson(halfFailed.plugin, 'h'),
    );
    await pumpEventQueue();
    // An add-on whose catalogs have all answered is settled at once; one
    // still owed an answer searches on.
    expect(_statuses(fanOut.sections), [
      _results,
      _searching,
      _failed,
      _results,
      _none,
      _searching,
    ]);

    await search.close();
    await pumpEventQueue();
    expect(_ids(fanOut.sections), [for (final addon in addons) addon.id]);
    expect(_statuses(fanOut.sections), [
      _results,
      _cutShort,
      _failed,
      _results,
      _none,
      _failed,
    ]);
    expect(_titlesOf(fanOut.sections[0]), [
      for (var i = 0; i < 50; i++) ...['a$i', 'b$i'],
    ]);
    expect(fanOut.sections[2].failure, FailureReason.timeout);
    expect(fanOut.sections[3].failure, isNull);
    // A failure, and an answer still owed as the stream closed: failed.
    expect(fanOut.sections[5].failure, FailureReason.needsCheck);
    expect(_titlesOf(fanOut.sections[3]), ['m0']);
    final hit = fanOut.sections[3].hits.single;
    expect(
      hit.target,
      StremioTitle(
        'movie',
        'tt-m0',
        addonRef: stremioAddonRef(mixed.plugin),
        name: 'm0',
      ),
    );

    // Try again: the cut-short add-on alone, in a stream of its own.
    fanOut.retry(early.id);
    expect(rig.sources.stremio, hasLength(2));
    final again = rig.sources.stremio.last;
    expect(again.addons, {early.plugin});
    expect(_sectionOf(fanOut.sections, early).status, _searching);
    again
      ..batch(early.plugin, ['e0'])
      ..batch(early.plugin, const []);
    await again.close();
    await pumpEventQueue();
    expect(_titlesOf(_sectionOf(fanOut.sections, early)), ['e0']);
  });

  group("the order of an add-on's titles", () {
    final s = _addon('one.test');

    /// Runs [body] over a search for "harbor" of [s] with [catalogs] catalogs,
    /// on a clock of its own. At its end nothing waits any more.
    void search(
      int catalogs,
      void Function(
        FakeAsync time,
        SearchFanOut fanOut,
        _StremioSearch search,
        _Rig rig,
      )
      body,
    ) => fakeAsync((time) {
      final rig = _rig();
      rig.sources.catalogs[s.plugin] = catalogs;
      final fanOut = rig.start('harbor', _view([s]));
      body(time, fanOut, rig.sources.stremio.single, rig);
      fanOut.cancel();
      expect(time.pendingTimers, isEmpty);
    });

    const films = ['Harbor Lights', 'The Light', 'Harbor'];
    const series = ['Old Harbor', 'A Boat'];

    test('is one, whichever catalog answers first, and nothing shows before '
        'all have answered', () {
      for (final filmsFirst in [true, false]) {
        search(2, (time, fanOut, search, rig) {
          void answer(int place) =>
              search.batch(s.plugin, [films, series][place], place: place);
          answer(filmsFirst ? 0 : 1);
          time.elapse(kOtherListsWait - const Duration(milliseconds: 1));
          expect(_statuses(fanOut.sections), [_searching]);
          expect(fanOut.sections.single.hits, isEmpty);
          expect(rig.changes, isEmpty);

          answer(filmsFirst ? 1 : 0);
          time.flushMicrotasks();
          expect(_statuses(fanOut.sections), [_results]);
          expect(_titlesOf(fanOut.sections.single), [
            'Harbor',
            'Harbor Lights',
            'Old Harbor',
            'The Light',
            'A Boat',
          ]);
          expect(rig.changes, hasLength(1));
        });
      }
    });

    test('a slow catalog is waited for a second, and then goes to the end: '
        'nothing that shows moves', () {
      search(3, (time, fanOut, search, rig) {
        search.batch(s.plugin, films, place: 2);
        time.elapse(kOtherListsWait);
        const first = ['Harbor', 'Harbor Lights', 'The Light'];
        expect(_titlesOf(fanOut.sections.single), first);

        search.batch(s.plugin, series, place: 0);
        time.flushMicrotasks();
        const second = [...first, 'Old Harbor', 'A Boat'];
        expect(_titlesOf(fanOut.sections.single), second);
        // A title that is there already is there once.
        search.batch(s.plugin, ['Harbor', 'My Harbor'], place: 1);
        time.flushMicrotasks();
        expect(_titlesOf(fanOut.sections.single), [...second, 'My Harbor']);
      });
    });

    test('while the page is covered the wait stands still, for its other '
        'catalogs are not asked; it begins anew as the page comes back', () {
      search(2, (time, fanOut, search, rig) {
        search.batch(s.plugin, films, place: 0);
        time.elapse(kOtherListsWait ~/ 2);
        fanOut.pause();
        time.elapse(kOtherListsWait * 5);
        expect(_statuses(fanOut.sections), [_searching]);

        fanOut.resume();
        time.elapse(kOtherListsWait - const Duration(milliseconds: 1));
        expect(_statuses(fanOut.sections), [_searching]);
        search.batch(s.plugin, series, place: 1);
        time.flushMicrotasks();
        expect(_titlesOf(fanOut.sections.single), [
          'Harbor',
          'Harbor Lights',
          'Old Harbor',
          'The Light',
          'A Boat',
        ]);
      });

      // One that answers first while the page is covered waits as well.
      search(2, (time, fanOut, search, rig) {
        fanOut.pause();
        search.batch(s.plugin, films, place: 0);
        time.elapse(kOtherListsWait * 5);
        expect(_statuses(fanOut.sections), [_searching]);
        fanOut.resume();
        time.elapse(kOtherListsWait);
        expect(_statuses(fanOut.sections), [_results]);
      });
    });

    test('a title that two of its catalogs have is there once', () {
      search(2, (time, fanOut, search, rig) {
        search
          ..batch(s.plugin, ['Boat', 'Harbor'])
          ..batch(s.plugin, ['Harbor', 'Boat', 'Coast']);
        time.flushMicrotasks();
        expect(_titlesOf(fanOut.sections.single), ['Harbor', 'Boat', 'Coast']);
      });
    });

    test('its place among the sections stays as a slow catalog comes', () {
      fakeAsync((time) {
        final rig = _rig();
        final a = _sky('com.a');
        rig.sources.catalogs[s.plugin] = 2;
        final fanOut = rig.start('harbor', _view([a, s]));
        final search = rig.sources.stremio.single..batch(s.plugin, films);
        time.elapse(kOtherListsWait);
        rig.callOf(a).answerWith(['Harbor']);
        time.flushMicrotasks();
        List<int?> landed() => [
          for (final section in fanOut.sections) section.landed,
        ];
        expect(landed(), [2, 1]);

        search.batch(s.plugin, series);
        time.flushMicrotasks();
        expect(_sectionOf(fanOut.sections, s).hits, hasLength(5));
        expect(landed(), [2, 1]);
        fanOut.cancel();
      });
    });

    test('a search that is cut while its first catalog waits starts again from '
        'nothing, with a wait of its own', () {
      fakeAsync((time) {
        final rig = _rig();
        final other = _addon('other.test');
        rig.sources.catalogs[s.plugin] = 2;
        final fanOut = rig.start('harbor', _view([s, other]));
        rig.sources.stremio.single.batch(s.plugin, ['Old']);
        time.elapse(kOtherListsWait ~/ 2);
        fanOut.update(_view([s]));
        expect(rig.sources.stremio, hasLength(2));
        time.elapse(kOtherListsWait * 2);
        SearchSection section() => _sectionOf(fanOut.sections, s);
        expect(section().status, _searching);

        rig.sources.stremio.last.batch(s.plugin, ['New']);
        time.elapse(kOtherListsWait - const Duration(milliseconds: 1));
        expect(section().status, _searching);
        time.elapse(const Duration(milliseconds: 1));
        expect(_titlesOf(section()), ['New']);
        fanOut.cancel();
        expect(time.pendingTimers, isEmpty);
      });
    });

    test('nobody waits for a catalog that failed, for one that found nothing, '
        'or once the stream has closed', () {
      for (final end in <void Function(_StremioSearch)>[
        (search) => search.fail(s.plugin, ExtensionFailed(s.plugin, 'down')),
        (search) => search.batch(s.plugin, const []),
        (search) => unawaited(search.close()),
      ]) {
        search(2, (time, fanOut, search, rig) {
          search.batch(s.plugin, films);
          time.flushMicrotasks();
          expect(_statuses(fanOut.sections), [_searching]);
          end(search);
          time.flushMicrotasks();
          expect(_statuses(fanOut.sections), [_results]);
          expect(_titlesOf(fanOut.sections.single).first, 'Harbor');
        });
      }
    });

    test('a query that ends takes the wait with it', () {
      search(2, (time, fanOut, search, rig) {
        search.batch(s.plugin, films);
        time.flushMicrotasks();
        fanOut.cancel();
        time.elapse(kOtherListsWait * 2);
        expect(rig.changes, isEmpty);
      });
    });

    test('and so does one that its caller ended', () {
      fakeAsync((time) {
        final rig = _rig();
        rig.sources.catalogs[s.plugin] = 2;
        final caller = CallScope();
        SearchFanOut(
          query: 'harbor',
          providers: _view([s]),
          sources: rig.sources,
          scheduler: rig.scheduler,
          onChange: rig.changes.add,
          parent: caller,
        );
        final search = rig.sources.stremio.single..batch(s.plugin, films);
        time.flushMicrotasks();
        caller.cancel();
        unawaited(search.close());
        time.flushMicrotasks();
        expect(time.pendingTimers, isEmpty);
        expect(rig.changes, isEmpty);
      });
    });

    test('up to a hundred titles, of all its catalogs', () {
      search(2, (time, fanOut, search, rig) {
        search
          ..batch(s.plugin, [for (var i = 0; i < 90; i++) 'a$i'])
          ..batch(s.plugin, [for (var i = 0; i < 90; i++) 'b$i']);
        time.flushMicrotasks();
        expect(_titlesOf(fanOut.sections.single), [
          for (var i = 0; i < 50; i++) ...['a$i', 'b$i'],
        ]);
      });
    });
  });

  group('the order the sections land in (plan 3I, decision 6)', () {
    /// Each section's number in [fanOut], by its provider's id: those that have
    /// one.
    Map<String, int> landed(SearchFanOut fanOut) => {
      for (final section in fanOut.sections)
        section.provider.id: ?section.landed,
    };

    test('each takes the next number as it first has titles, and the sections '
        'keep their places', () async {
      final rig = _rig();
      final a = _sky('com.a');
      final b = _cs('plug', provider: 'B');
      final c = _sky('com.c');
      final s = _addon('one.test');
      final entries = [a, b, c, s, nuvioEntry];
      rig.sources.catalogs[s.plugin] = 3;
      final fanOut = rig.start('t', _view(entries));
      expect(landed(fanOut), isEmpty);

      rig.callOf(c).answerWith(['c1']);
      await pumpEventQueue();
      expect(landed(fanOut), {c.id: 1});
      // An empty answer and a failure land nothing.
      rig.callOf(a).answerWith(const []);
      rig.callOf(b).fail(ExtensionFailed(b.plugin, 'down'));
      await pumpEventQueue();
      expect(landed(fanOut), {c.id: 1});

      // An add-on lands once its catalogs have all answered, not with the
      // first that brings titles.
      final search = rig.sources.stremio.single..batch(s.plugin, const []);
      await pumpEventQueue();
      expect(landed(fanOut), {c.id: 1});
      search.batch(s.plugin, ['s1']);
      await pumpEventQueue();
      expect(landed(fanOut), {c.id: 1});
      rig.sources.tmdb.single.answerWith(['Dune']);
      await pumpEventQueue();
      search.batch(s.plugin, ['s2']);
      await pumpEventQueue();
      expect(_titlesOf(_sectionOf(fanOut.sections, s)), ['s1', 's2']);
      expect(landed(fanOut), {c.id: 1, nuvioEntry.id: 2, s.id: 3});
      expect(_ids(fanOut.sections), [for (final entry in entries) entry.id]);
    });

    test('two that answer in one turn land in the order they came', () async {
      final rig = _rig();
      final a = _sky('com.a');
      final b = _sky('com.b');
      final fanOut = rig.start('t', _view([a, b]));
      rig.callOf(b).answerWith(['b1']);
      rig.callOf(a).answerWith(['a1']);
      await pumpEventQueue();
      expect(landed(fanOut), {b.id: 1, a.id: 2});
    });

    test('a number stays out of the scope and back, and as the provider leaves '
        'the view', () async {
      final rig = _rig();
      final a = _sky('com.a');
      final b = _sky('com.b');
      final fanOut = rig.start('t', _view([a, b]));
      rig.callOf(b).answerWith(['b1']);
      await pumpEventQueue();
      fanOut.setScope(SearchScope.only(a.id));
      rig.callOf(a).answerWith(['a1']);
      await pumpEventQueue();
      fanOut
        ..setScope(const SearchScope.all())
        ..update(_view([a]));
      expect(landed(fanOut), {b.id: 1, a.id: 2});
    });

    test(
      'one that lands after a retry comes after those that landed before it',
      () async {
        final rig = _rig();
        final a = _sky('com.a');
        final b = _sky('com.b');
        final c = _sky('com.c');
        final fanOut = rig.start('t', _view([a, b, c]));
        rig.callOf(a).fail(ExtensionFailed(a.plugin, 'down'));
        rig.callOf(b).answerWith(['b1']);
        await pumpEventQueue();
        fanOut.retry(a.id);
        expect(landed(fanOut), {b.id: 1});
        rig.callOf(c).answerWith(['c1']);
        await pumpEventQueue();
        rig.callOf(a).answerWith(['a1']);
        await pumpEventQueue();
        expect(landed(fanOut), {b.id: 1, c.id: 2, a.id: 3});
      },
    );

    test(
      "an add-on's number stays while its search, cut as another add-on left "
      'the view, runs again; it goes as that ends without titles, and is a '
      'new one once a retry brings some',
      () => fakeAsync((time) {
        final rig = _rig();
        final a = _sky('com.a');
        final s = _addon('s.test');
        final t = _addon('t.test');
        rig.sources.catalogs[s.plugin] = 2;
        final fanOut = rig.start('t', _view([a, s, t]));
        rig.sources.stremio.single.batch(s.plugin, ['s1']);
        // Its other catalog is slow, and waited for no longer.
        time.elapse(kOtherListsWait);
        rig.callOf(a).answerWith(['a1']);
        time.elapse(Duration.zero);
        expect(landed(fanOut), {s.id: 1, a.id: 2});

        // t leaves, still owed: the stream is cut, and s, which another catalog
        // was still to come for, is asked again where it stands.
        fanOut.update(_view([a, s]));
        expect(_sectionOf(fanOut.sections, s).status, _searching);
        expect(landed(fanOut), {s.id: 1, a.id: 2});

        // That stream closes before it answers.
        unawaited(rig.sources.stremio.last.close());
        time.elapse(Duration.zero);
        expect(_sectionOf(fanOut.sections, s).status, _cutShort);
        expect(landed(fanOut), {a.id: 2});

        fanOut.retry(s.id);
        expect(landed(fanOut), {a.id: 2});
        rig.sources.stremio.last.batch(s.plugin, ['s1']);
        time.elapse(kOtherListsWait);
        expect(landed(fanOut), {a.id: 2, s.id: 3});
        fanOut.cancel();
      }),
    );
  });

  group('a query superseded (Review Focus 2)', () {
    test("a second query cancels the first, and nothing of the first reaches "
        "the second's sections", () async {
      final rig = _rig();
      final a = _sky('com.a');
      final s = _addon('s.test');
      final w = _addon('w.test', state: _pending);
      final x = _addon('x.test', state: _pending);
      // What the screen shows: whatever either fan-out tells, as a
      // controller that kept the first's callback would.
      final shown = <List<SearchSection>>[];
      final first = rig.start('one', _view([a, s, w, x]), into: shown);
      final firstCall = rig.callOf(a);
      // s's stream closes before it answers: cut short.
      await rig.sources.stremio.single.close();
      await pumpEventQueue();
      expect(_sectionOf(first.sections, s).status, _cutShort);
      // w loads: it is asked in a stream of its own.
      first.update(_view([a, s, _addon('w.test'), x]));
      final firstStremio = rig.sources.stremio.last;
      expect(firstStremio.addons, {w.plugin});

      // The screen cancels the first, then starts the second.
      first.cancel();
      final told = shown.length;
      final second = rig.start('two', _view([a, s]), into: shown);
      expect(firstCall.scope.isCancelled, isTrue);
      expect(firstStremio.scope.isCancelled, isTrue);
      final secondCall = rig.callOf(a);
      final secondStremio = rig.sources.stremio.last;
      expect(secondCall.query, 'two');
      expect(secondCall.scope.isCancelled, isFalse);

      // The first's answers come late.
      firstCall.answerWith(['from one']);
      firstStremio.batch(w.plugin, ['from one']);
      await firstStremio.close();
      await pumpEventQueue();
      expect(shown, hasLength(told));
      expect(_statuses(first.sections), [
        _searching,
        _cutShort,
        _searching,
        _searching,
      ]);
      expect(_statuses(second.sections), [_searching, _searching]);
      // And it takes nothing more (Ruling 2J-44 (6)): neither an add-on that
      // loads, nor a retry of a section cut short before the cancel, asks
      // anything.
      final streams = rig.sources.stremio.length;
      final before = first.sections;
      first
        ..update(_view([a, s, _addon('w.test'), _addon('x.test')]))
        ..retry(s.id);
      expect(rig.sources.stremio, hasLength(streams));
      expect(rig.sources.calls, [firstCall, secondCall]);
      expect(first.sections, before);
      expect(shown, hasLength(told));

      secondCall.answerWith(['from two']);
      secondStremio.batch(s.plugin, ['from two']);
      await secondStremio.close();
      await pumpEventQueue();
      expect(_titlesOf(second.sections[0]), ['from two']);
      expect(_titlesOf(second.sections[1]), ['from two']);
      expect(shown.last, second.sections);
      expect([
        for (final sections in shown)
          for (final section in sections)
            for (final hit in section.hits) hit.title,
      ], everyElement('from two'));
    });

    test('three CloudStream providers on a lane of one: one in flight at a '
        'time, and none queued in the scheduler', () async {
      final rig = _rig(lanes: true);
      final providers = [
        _cs('A', provider: 'A1'),
        _cs('B', provider: 'B1'),
        _cs('C', provider: 'C1'),
      ];
      final fanOut = rig.start('t', _view(providers));
      final stats = rig.scheduler.stats;
      final pacer = fanOut.debugPacer;
      await pumpEventQueue();

      for (var i = 0; i < 3; i++) {
        expect(rig.sources.started, [
          for (final p in providers.take(i + 1)) p.id,
        ]);
        expect(stats.running(ExtensionLane.cloudstream), 1);
        expect(stats.queued(ExtensionLane.cloudstream), 0);
        expect(pacer.debugWaiting(ExtensionLane.cloudstream), 2 - i);
        rig.callOf(providers[i]).answerWith(['$i']);
        await pumpEventQueue();
      }
      expect(stats.running(ExtensionLane.cloudstream), 0);
      expect(pacer.debugInside(ExtensionLane.cloudstream), 0);
      expect(_statuses(fanOut.sections), everyElement(_results));
    });

    // Ruling 2J-44 (1): a place given back twice, or by a waiter that never
    // entered, would let the next query's calls past the lane's limit.
    test('a cancel gives back each place once: the call in flight leaves as it '
        'ends, and the waiters leave without having entered', () async {
      final rig = _rig(lanes: true);
      final providers = [
        _cs('A', provider: 'A1'),
        _cs('B', provider: 'B1'),
        _cs('C', provider: 'C1'),
      ];
      final fanOut = rig.start('t', _view(providers));
      final pacer = fanOut.debugPacer;
      await pumpEventQueue();
      expect(pacer.debugInside(ExtensionLane.cloudstream), 1);
      expect(pacer.debugWaiting(ExtensionLane.cloudstream), 2);

      fanOut.cancel();
      await pumpEventQueue();
      expect(pacer.debugInside(ExtensionLane.cloudstream), 0);
      expect(pacer.debugWaiting(ExtensionLane.cloudstream), 0);
      expect(rig.sources.started, [providers[0].id]);
      expect(rig.scheduler.stats.queued(ExtensionLane.cloudstream), 0);
    });

    test("a title's load waits for at most the search calls already in "
        'flight on its lane', () async {
      final rig = _rig(lanes: true);
      final providers = [
        _cs('A', provider: 'A1'),
        _cs('B', provider: 'B1'),
        _cs('C', provider: 'C1'),
      ];
      rig.start('t', _view(providers));
      await pumpEventQueue();
      expect(rig.sources.started, [providers[0].id]);

      // A title opened from a card mid-search: its load on the same lane.
      final loaded = Completer<String>();
      final load = rig.scheduler.run(
        ExtensionCall<String>(
          extension: const ExtensionId(
            ExtensionSystem.cloudstream,
            'a1b2c3d4e5/Title',
          ),
          lane: ExtensionLane.cloudstream,
          priority: CallPriority.onScreen,
          timeout: const Duration(minutes: 1),
          scope: CallScope(),
          run: (_) {
            rig.sources.started.add('load');
            return loaded.future;
          },
        ),
      );
      await pumpEventQueue();
      expect(rig.sources.started, [providers[0].id]);
      expect(rig.scheduler.stats.queued(ExtensionLane.cloudstream), 1);

      // It starts as the search in flight ends, before the next search.
      rig.callOf(providers[0]).answerWith(['a']);
      await pumpEventQueue();
      expect(rig.sources.started, [providers[0].id, 'load']);
      loaded.complete('the title');
      expect(await load, 'the title');
      await pumpEventQueue();
      expect(rig.sources.started, [providers[0].id, 'load', providers[1].id]);
    });

    test('paused, nothing new is submitted; calls in flight finish; resume '
        'goes on', () async {
      final rig = _rig(lanes: true);
      final a = _cs('A', provider: 'A1');
      final b = _cs('B', provider: 'B1');
      final c = _sky('com.c', state: _pending);
      final fanOut = rig.start('t', _view([a, b, c]));
      await pumpEventQueue();
      expect(rig.sources.started, [a.id]);

      fanOut.pause();
      // A provider made ready while paused waits too.
      final readyC = _sky('com.c');
      fanOut.update(_view([a, b, readyC]));
      rig.callOf(a).answerWith(['a1']);
      await pumpEventQueue();
      // The call in flight finished and landed; nothing new was submitted.
      expect(_sectionOf(fanOut.sections, a).status, _results);
      expect(rig.sources.calls.map((call) => call.provider), [a]);
      expect(rig.scheduler.stats.running(ExtensionLane.cloudstream), 0);
      expect(rig.scheduler.stats.queued(ExtensionLane.cloudstream), 0);
      expect(rig.scheduler.stats.running(ExtensionLane.js), 0);
      expect(fanOut.debugPacer.debugWaiting(ExtensionLane.cloudstream), 1);
      expect(fanOut.debugPacer.debugWaiting(ExtensionLane.js), 1);
      expect(_sectionOf(fanOut.sections, b).status, _searching);
      expect(_sectionOf(fanOut.sections, readyC).status, _searching);

      fanOut.resume();
      await pumpEventQueue();
      expect(rig.sources.started, unorderedEquals([a.id, b.id, readyC.id]));
      await rig.answerAll();
      expect(_statuses(fanOut.sections), everyElement(_results));
    });
  });

  test('a pending provider searches once ready, in its place; a failed one '
      'shows failed and is asked nothing', () async {
    final rig = _rig();
    final a = _sky('com.a');
    final p = _sky('com.p', state: _pending);
    final f = _cs('F', state: SearchableState.failed);
    final w = _addon('w.test', state: _pending);
    final fanOut = rig.start('t', _view([a, p, f, w]));

    expect(_statuses(fanOut.sections), [
      _searching,
      _searching,
      _failed,
      _searching,
    ]);
    expect(fanOut.sections[2].failure, FailureReason.other);
    expect(fanOut.sections[1].provider.state, _pending);
    expect(rig.sources.calls.map((call) => call.provider), [a]);
    expect(rig.sources.stremio, isEmpty);

    final readyP = _sky('com.p');
    final readyW = _addon('w.test');
    fanOut.update(_view([a, readyP, f, readyW]));
    expect(_ids(fanOut.sections), [a.id, p.id, f.id, w.id]);
    expect(fanOut.sections[1].provider, readyP);
    expect(fanOut.sections[1].status, _searching);
    expect(rig.sources.calls.map((call) => call.provider), [a, readyP]);
    // The add-on in a stream of its own, narrowed to it.
    expect(rig.sources.stremio.single.addons, {readyW.plugin});
    expect(rig.changes.last, fanOut.sections);

    rig.callOf(readyP).answerWith(['p1']);
    await pumpEventQueue();
    expect(_ids(fanOut.sections), [a.id, p.id, f.id, w.id]);
    expect(fanOut.sections[1].status, _results);
    // The failed one is never asked, a retry included.
    fanOut.retry(f.id);
    expect(rig.sources.calls, hasLength(2));
    expect(fanOut.sections[2].status, _failed);
  });

  // Ruling 2J-43: nothing will search a pending section whose entry left the
  // view, so it is cut short, and the query can finish.
  test('a pending section whose entry leaves the view is cut short, so the '
      'query can finish; back in the view, it waits again, and is asked once '
      'ready', () async {
    final rig = _rig();
    final a = _sky('com.a');
    final p = _sky('com.p', state: _pending);
    final w = _addon('w.test', state: _pending);
    final f = _cs('F', state: SearchableState.failed);
    final fanOut = rig.start('t', _view([a, p, w, f]));
    rig.callOf(a).answerWith(['a1']);
    await pumpEventQueue();
    expect(_statuses(fanOut.sections), [
      _results,
      _searching,
      _searching,
      _failed,
    ]);

    // p and w are uninstalled before they load, and f goes too.
    fanOut.update(_view([a]));
    expect(_ids(fanOut.sections), [a.id, p.id, w.id, f.id]);
    expect(_statuses(fanOut.sections), [
      _results,
      _cutShort,
      _cutShort,
      _failed,
    ]);
    expect(fanOut.sections[1].failure, isNull);
    expect(fanOut.sections[2].failure, isNull);
    expect(fanOut.sections[3].failure, FailureReason.other);
    expect(rig.changes.last, fanOut.sections);
    // Try again asks nothing of a provider that was never ready.
    fanOut
      ..retry(p.id)
      ..retry(w.id);
    expect(rig.sources.calls, hasLength(1));
    expect(rig.sources.stremio, isEmpty);

    // Installed again: still loading, each waits; loaded, each is asked.
    fanOut.update(_view([a, p, w]));
    expect(_statuses(fanOut.sections), [
      _results,
      _searching,
      _searching,
      _failed,
    ]);
    fanOut.update(_view([a, _sky('com.p'), _addon('w.test')]));
    expect(rig.sources.calls.map((call) => call.provider.id), [a.id, p.id]);
    expect(rig.sources.stremio.single.addons, {w.plugin});
    expect(_ids(fanOut.sections), [a.id, p.id, w.id, f.id]);
  });

  // Ruling 2J-47 (P7): a pending plugin cut short as it left the view is
  // still split in its place when its providers come straight in: as when
  // CloudStream is switched off while the plugin loads, its providers are
  // learned meanwhile, and CloudStream is switched back on.
  test('a pending plugin cut short as it left the view splits in its place '
      'when its providers come straight in, and they are asked', () async {
    final rig = _rig();
    final a = _sky('com.a');
    final p = _cs('P', state: _pending);
    final z = _sky('com.z');
    final fanOut = rig.start('t', _view([a, p, z]));

    // CloudStream switched off: its plugin, still loading, leaves the view.
    fanOut.update(_view([a, z]));
    expect(_statuses(fanOut.sections), [_searching, _cutShort, _searching]);

    // Switched back on, the plugin's providers learned meanwhile.
    final p1 = _cs('P', provider: 'P1');
    final p2 = _cs('P', provider: 'P2');
    fanOut.update(_view([a, p1, p2, z]));
    expect(_ids(fanOut.sections), [a.id, p1.id, p2.id, z.id]);
    expect(_statuses(fanOut.sections), everyElement(_searching));
    // CloudStream's lane has one slot: P1 is asked, and P2 waits for it.
    expect(rig.sources.calls.map((call) => call.provider.id), [
      a.id,
      z.id,
      p1.id,
    ]);
    rig.callOf(p1).answerWith(['p1 hit']);
    await pumpEventQueue();
    expect(rig.sources.calls.map((call) => call.provider.id), [
      a.id,
      z.id,
      p1.id,
      p2.id,
    ]);
    expect(_ids(fanOut.sections), [a.id, p1.id, p2.id, z.id]);
  });

  test('a hit and a section are equal by value (Ruling 2J-23, M16)', () {
    const target = ProviderTitle(
      ExtensionId(ExtensionSystem.skystream, 'com.a'),
      'https://site.test/1',
      name: 'One',
    );
    SearchHit hit({Map<String, String>? headers, String? poster}) => SearchHit(
      title: 'One',
      target: target,
      posterUrl: poster,
      posterHeaders: headers,
    );

    expect(
      hit(headers: {'a': '1', 'b': '2'}),
      hit(headers: {'b': '2', 'a': '1'}),
    );
    expect(
      hit(headers: {'a': '1', 'b': '2'}).hashCode,
      hit(headers: {'b': '2', 'a': '1'}).hashCode,
    );
    expect(hit(headers: {'a': '1'}), isNot(hit(headers: {'a': '2'})));
    expect(hit(poster: 'https://img.test/1'), isNot(hit()));

    final provider = _sky('com.a');
    SearchSection section(List<SearchHit> hits) =>
        SearchSection(provider: provider, status: _results, hits: hits);
    expect(
      section([
        hit(),
        hit(headers: {'a': '1'}),
      ]),
      section([
        hit(),
        hit(headers: {'a': '1'}),
      ]),
    );
    expect(section([hit()]).hashCode, section([hit()]).hashCode);
    expect(section([hit()]), isNot(section([hit(), hit()])));
    expect(
      SearchSection(provider: provider, status: _searching, landed: 1),
      isNot(SearchSection(provider: provider, status: _searching)),
    );
    expect(
      SearchSection(
        provider: provider,
        status: _failed,
        failure: FailureReason.timeout,
      ),
      isNot(
        SearchSection(
          provider: provider,
          status: _failed,
          failure: FailureReason.offline,
        ),
      ),
    );
    expect(
      SearchSection(provider: provider, status: _searching),
      isNot(
        SearchSection(
          provider: _sky('com.a', state: _pending),
          status: _searching,
        ),
      ),
    );
  });

  group("Nuvio's section (Ruling 3G-5)", () {
    test("Nuvio's section is asked through searchTmdb, outside the pacer, "
        'and comes last', () async {
      final rig = _rig(lanes: true);
      final a = _sky('com.a');
      final b = _sky('com.b');
      final c = _sky('com.c');
      final s = _addon('s.test');
      // Title words that keep nothing of any answer they judge.
      final judged = <List<String>>[];
      final fanOut = rig.start(
        'dune',
        _view([a, b, c, s, nuvioEntry]),
        keep: (query, titles) async {
          judged.add(titles);
          return const [];
        },
      );
      await pumpEventQueue();

      // Last, searching, and asked at once of searchTmdb, with the query.
      expect(_ids(fanOut.sections), [a.id, b.id, c.id, s.id, nuvioEntry.id]);
      expect(_sectionOf(fanOut.sections, nuvioEntry).status, _searching);
      expect([for (final call in rig.sources.tmdb) call.query], ['dune']);
      // Outside the pacer: the js lane holds two of SkyStream's calls and c
      // waits to be asked, while no lane, nor the scheduler, holds the TMDB
      // request.
      expect(rig.sources.calls.map((call) => call.provider), [a, b]);
      expect(rig.sources.started, [a.id, b.id]);
      expect(fanOut.debugPacer.debugInside(ExtensionLane.js), 2);
      expect(fanOut.debugPacer.debugWaiting(ExtensionLane.js), 1);
      for (final lane in [ExtensionLane.cloudstream, ExtensionLane.http]) {
        expect(fanOut.debugPacer.debugInside(lane), 0);
        expect(fanOut.debugPacer.debugWaiting(lane), 0);
        expect(rig.scheduler.stats.running(lane), 0);
        expect(rig.scheduler.stats.queued(lane), 0);
      }

      // Its titles land in its place, unjudged: the title words never see
      // them.
      rig.sources.tmdb.single.answerWith(['Dune', 'Dune: Part Two']);
      await pumpEventQueue();
      final section = _sectionOf(fanOut.sections, nuvioEntry);
      expect(section.status, _results);
      expect(_titlesOf(section), ['Dune', 'Dune: Part Two']);
      expect(_ids(fanOut.sections).last, nuvioEntry.id);
      await rig.answerAll();
      // Never asked of search, as SkyStream's three were.
      expect(rig.sources.calls.map((call) => call.provider), [a, b, c]);
      expect(judged, hasLength(3));
      expect(judged.expand((titles) => titles), isNot(contains('Dune')));

      // Under Nuvio's own scope, not the query's that SkyStream's calls run
      // under, and cancelled with the query.
      final scope = rig.sources.tmdb.single.scope;
      expect(identical(scope, rig.callOf(a).scope), isFalse);
      expect(scope.isCancelled, isFalse);
      fanOut.cancel();
      expect(scope.isCancelled, isTrue);
    });

    test("with no key, Nuvio's entry is in no section of the query", () async {
      final rig = _rig();
      final a = _sky('com.a');
      rig.sources.canSearchTmdb = false;
      final fanOut = rig.start('dune', _view([a, nuvioEntry]));
      expect(_ids(fanOut.sections), [a.id]);
      expect(rig.sources.tmdb, isEmpty);

      // The query's start decided: a key set while the entry stays in the
      // view brings no section, and a retry of its id asks nothing.
      rig.sources.canSearchTmdb = true;
      fanOut
        ..update(_view([a, nuvioEntry]))
        ..retry(nuvioEntry.id);
      await rig.answerAll();
      expect(_ids(fanOut.sections), [a.id]);
      expect(_statuses(fanOut.sections), [_results]);
      expect(rig.sources.tmdb, isEmpty);
      expect(rig.changes.expand(_ids), isNot(contains(nuvioEntry.id)));

      // An entry arriving later is read again: gone from the view and back,
      // with a key now, it is asked, in its place.
      fanOut
        ..update(_view([a]))
        ..update(_view([a, nuvioEntry]));
      expect(_ids(fanOut.sections), [a.id, nuvioEntry.id]);
      expect([for (final call in rig.sources.tmdb) call.query], ['dune']);

      // Without a key, one arriving mid-query is left out the same way.
      final other = _rig();
      other.sources.canSearchTmdb = false;
      final second = other.start('dune', _view([a]))
        ..update(_view([a, nuvioEntry]));
      expect(_ids(second.sections), [a.id]);
      expect(other.sources.tmdb, isEmpty);
    });

    test('TmdbOffline fails the section offline, another TMDB failure fails '
        'it other, and a cancel cuts it short', () async {
      final rig = _rig();
      final fanOut = rig.start('dune', _view([nuvioEntry]));
      SearchSection section() => _sectionOf(fanOut.sections, nuvioEntry);
      final cases = <(String, Object, SearchSectionStatus, FailureReason?)>[
        ('offline', const TmdbOffline(), _failed, FailureReason.offline),
        ('refused', const TmdbRefused(), _failed, FailureReason.other),
        (
          'rate limited',
          const TmdbRateLimited(retryAfter: Duration(seconds: 30)),
          _failed,
          FailureReason.other,
        ),
        ('not found', const TmdbNotFound(), _failed, FailureReason.other),
        ('unreadable', const TmdbUnreadable(), _failed, FailureReason.other),
        ('no key', const TmdbNoKey(), _failed, FailureReason.other),
        (
          'no TMDB failure',
          StateError('made up'),
          _failed,
          FailureReason.other,
        ),
        ('cancelled', const MetadataCancelled(), _cutShort, null),
      ];
      for (final (index, (what, failure, status, reason)) in cases.indexed) {
        if (index > 0) fanOut.retry(nuvioEntry.id);
        expect(rig.sources.tmdb, hasLength(index + 1), reason: what);
        expect(section().status, _searching, reason: what);
        rig.sources.tmdb.last.fail(failure);
        await pumpEventQueue();
        expect(section().status, status, reason: what);
        expect(section().failure, reason, reason: what);
        expect(section().hits, isEmpty, reason: what);
      }

      // Try again after the cut: it searches anew, and its titles land. One
      // with titles is asked nothing by a retry.
      fanOut.retry(nuvioEntry.id);
      rig.sources.tmdb.last.answerWith(['Dune']);
      await pumpEventQueue();
      expect(section().status, _results);
      expect(_titlesOf(section()), ['Dune']);
      fanOut.retry(nuvioEntry.id);
      expect(rig.sources.tmdb, hasLength(cases.length + 1));
    });

    // Plan 3F (Task 3F-5; Ruling 3F-7, with Ruling 3F-39's N3): TMDB's 403
    // that is no bot check is TmdbBlocked, a TmdbOffline, so it fails the
    // section offline, as an outage does, and no longer other. A guard,
    // green once written.
    test(
      "a TmdbBlocked from TMDB reads as the Nuvio section's offline",
      () async {
        final rig = _rig();
        final fanOut = rig.start('dune', _view([nuvioEntry]));
        SearchSection section() => _sectionOf(fanOut.sections, nuvioEntry);
        expect(rig.sources.tmdb, hasLength(1));
        expect(section().status, _searching);
        rig.sources.tmdb.single.fail(const TmdbBlocked());
        await pumpEventQueue();
        expect(section().status, _failed);
        expect(section().failure, FailureReason.offline);
        expect(section().hits, isEmpty);
      },
    );

    test("a paused fan-out holds Nuvio's request, its section searching, and "
        'asks it once at resume', () async {
      final rig = _rig();
      final a = _sky('com.a');
      final fanOut = rig.start('dune', _view([a, nuvioEntry]));
      SearchSection section() => _sectionOf(fanOut.sections, nuvioEntry);
      rig.sources.tmdb.single.fail(const TmdbOffline());
      await pumpEventQueue();
      expect(section().status, _failed);

      // Paused, its retry is held: its section searching, and nothing sent,
      // through another pause and another view.
      fanOut
        ..pause()
        ..retry(nuvioEntry.id);
      expect(section().status, _searching);
      expect(section().failure, isNull);
      fanOut
        ..pause()
        ..update(_view([a, nuvioEntry]));
      await pumpEventQueue();
      expect(section().status, _searching);
      expect(rig.sources.tmdb, hasLength(1));

      // At resume it is asked, once.
      fanOut.resume();
      expect(rig.sources.tmdb, hasLength(2));
      expect(rig.sources.tmdb.last.query, 'dune');
      fanOut
        ..resume()
        ..pause()
        ..resume();
      await pumpEventQueue();
      expect(rig.sources.tmdb, hasLength(2));
      rig.sources.tmdb.last.answerWith(['Dune']);
      await pumpEventQueue();
      expect(section().status, _results);
      expect(_titlesOf(section()), ['Dune']);

      // One held when its query is cancelled is never asked.
      final next = rig.start('arrival', _view([nuvioEntry]));
      expect(rig.sources.tmdb, hasLength(3));
      rig.sources.tmdb.last.fail(const TmdbOffline());
      await pumpEventQueue();
      next
        ..pause()
        ..retry(nuvioEntry.id)
        ..cancel()
        ..resume();
      await pumpEventQueue();
      expect(rig.sources.tmdb, hasLength(3));
    });

    test('a Nuvio entry joining the view while the fan-out is paused sends no '
        'TMDB request until resume', () async {
      final rig = _rig();
      final a = _sky('com.a');
      final fanOut = rig.start('dune', _view([a]))..pause();

      // A scraper switched on while Search is away: the entry joins, its
      // section last and searching, and nothing is sent, whatever views
      // come.
      fanOut.update(_view([a, nuvioEntry]));
      expect(_ids(fanOut.sections), [a.id, nuvioEntry.id]);
      expect(_sectionOf(fanOut.sections, nuvioEntry).status, _searching);
      fanOut.update(_view([a, nuvioEntry]));
      await pumpEventQueue();
      expect(rig.sources.tmdb, isEmpty);

      // At resume, one request, and no other at the next.
      fanOut.resume();
      expect([for (final call in rig.sources.tmdb) call.query], ['dune']);
      fanOut.resume();
      await pumpEventQueue();
      expect(rig.sources.tmdb, hasLength(1));
      rig.sources.tmdb.single.answerWith(['Dune']);
      await pumpEventQueue();
      expect(_sectionOf(fanOut.sections, nuvioEntry).status, _results);
    });
  });
}
