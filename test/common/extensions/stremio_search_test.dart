// The add-ons' search for Explore (plan 3S, Task 3S-11, decisions 27 and 28):
// as a grid's source, one search for them all, whose slower answers are pages
// of their own; and as suggestions, four catalogs at the most.

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show ExploreSearchGrid, StremioTitle;
import 'package:sky_extensions/sky_extensions.dart' show CallScope;
import 'package:skystream/common/browse/browse_item.dart';
import 'package:skystream/common/browse/grid_source.dart';
import 'package:skystream/common/browse/grid_sources.dart'
    show gridSourceProvider;
import 'package:skystream/common/browse/kept_place.dart' show titleIdOf;
import 'package:skystream/common/extensions/failure_reason.dart';
import 'package:skystream/common/extensions/host_checks.dart';
import 'package:skystream/common/metadata/explore_suggestions.dart'
    show exploreSuggesterProvider;

import '../../support/stremio_catalog_fakes.dart';
import '../home/support/home_fakes.dart' show FakeHostChecks;

/// Waits until [done] holds, for at most 10 s.
Future<void> _until(bool Function() done) async {
  final deadline = DateTime.now().add(const Duration(seconds: 10));
  while (!done()) {
    if (DateTime.now().isAfter(deadline)) fail('timed out waiting');
    await Future<void>.delayed(const Duration(milliseconds: 5));
  }
}

/// What [future] failed with, or null when it gave a value.
Future<Object?> _failureOf(Future<Object?> future) async {
  try {
    await future;
  } on Object catch (failure) {
    return failure;
  }
  return null;
}

/// A catalog of films that takes a search.
Map<String, Object?> _searchable(String id) => catalogOf(
  'movie',
  id,
  extra: [
    {'name': 'search', 'isRequired': true},
  ],
);

/// The request for "harbor" of [host]'s catalog [id].
String _ask(String host, [String id = 'find']) =>
    '$host movie/$id search=harbor';

/// Two add-ons with one searchable catalog each, whose answers wait.
CatalogRig _twoAddons({HostChecks? checks}) {
  final rig = CatalogRig(
    overrides: [
      if (checks != null) hostChecksProvider.overrideWithValue(checks),
    ],
    addons: [
      for (final host in ['a.test', 'b.test'])
        addonAt(host, catalogs: [_searchable('find')]),
    ],
  );
  rig.http
    ..hold(_ask('a.test'))
    ..hold(_ask('b.test'));
  return rig;
}

/// The add-ons' source for "harbor", as a grid's page has it, until [end].
({GridSource source, void Function() end}) _sourceOf(CatalogRig rig) {
  final listening = rig.container.listen(
    gridSourceProvider(const ExploreSearchGrid('stremio', 'harbor')),
    (_, _) {},
  );
  return (source: listening.read(), end: listening.close);
}

/// A grid over [source], as the grid's controller asks it.
final class _Grid {
  _Grid(this.source, [Iterable<BrowseItem> kept = const []])
    : items = [...kept];

  final GridSource source;
  final List<BrowseItem> items;
  int pages = 0;

  /// The names of the titles so far.
  List<String> get names => [for (final item in items) item.title];

  Future<GridBatch> ask({CallScope? scope}) => askPage(pages, scope: scope);

  Future<GridBatch> askPage(
    int page, {
    CallScope? scope,
    bool background = false,
  }) => source.fetch(
    GridRequest(
      page: page,
      loaded: items.length,
      filter: null,
      scope: scope ?? CallScope(),
      background: background,
      holds: (title) =>
          items.any((item) => titleIdOf(item.target) == titleIdOf(title)),
    ),
  );

  /// Takes the next page and gives whether more come.
  Future<bool> next() async {
    final batch = await ask();
    items.addAll(batch.items);
    pages++;
    return batch.more;
  }
}

void main() {
  setUp(() {
    final printing = debugPrint;
    debugPrint = (String? message, {int? wrapWidth}) {};
    addTearDown(() => debugPrint = printing);
  });

  group('as a grid', () {
    test('the first answer waits for the others, and they are one page in one '
        'order, whichever was first', () async {
      final answers = {
        'a.test': [
          entryOf('a1', {'name': 'Old Harbor'}),
          entryOf('a2', {'name': 'The Light'}),
          entryOf('a3', {'name': 'Harbor'}),
        ],
        // It has one of the other's too.
        'b.test': [
          entryOf('b1', {'name': 'Harbor Lights'}),
          entryOf('a3', {'name': 'Harbor'}),
        ],
      };
      for (final hosts in [
        ['a.test', 'b.test'],
        ['b.test', 'a.test'],
      ]) {
        final rig = _twoAddons();
        final grid = _Grid(_sourceOf(rig).source);
        var paged = false;
        final page = grid.next().whenComplete(() => paged = true);
        await _until(() => rig.http.asks.length == 2);
        rig.http.last(_ask(hosts.first)).answer(answers[hosts.first]!);
        // How long it waits is the fan-out's test, on a clock of its own.
        await pumpEventQueue();
        expect(paged, isFalse);
        rig.http.last(_ask(hosts.last)).answer(answers[hosts.last]!);
        await page;
        expect(grid.names, [
          'Harbor',
          'Old Harbor',
          'Harbor Lights',
          'The Light',
        ], reason: '${hosts.first} was first');
      }
    });

    test('a slower answer is a page of its own, at the end of what shows, and '
        'the last ends the list; every add-on is asked once', () async {
      final rig = _twoAddons();
      final grid = _Grid(_sourceOf(rig).source);

      final first = grid.next();
      await _until(() => rig.http.asks.length == 2);
      expect(rig.http.asked, unorderedEquals([_ask('a.test'), _ask('b.test')]));
      // The second add-on is the faster one.
      rig.http.last(_ask('b.test')).answer(entriesOf(2, prefix: 'b'));
      expect(await first, isTrue);
      expect(grid.names, ['Made-up b1', 'Made-up b2']);

      final second = grid.next();
      rig.http.last(_ask('a.test')).answer(entriesOf(1, prefix: 'a'));
      await second;
      expect(grid.names, ['Made-up b1', 'Made-up b2', 'Made-up a1']);

      final end = await grid.ask();
      expect(end.items, isEmpty);
      expect(end.more, isFalse);
      expect(rig.http.asks, hasLength(2));
    });

    test('a title that two add-ons have is the first one\'s; an answer with '
        'nothing new is no page', () async {
      final rig = _twoAddons();
      final grid = _Grid(_sourceOf(rig).source);

      final first = grid.next();
      await _until(() => rig.http.asks.length == 2);
      rig.http.last(_ask('b.test')).answer(entriesOf(2));
      await first;
      final second = grid.ask();
      rig.http.last(_ask('a.test')).answer(entriesOf(2));
      final end = await second;
      expect(end.items, isEmpty);
      expect(end.more, isFalse);
      expect(
        [for (final item in grid.items) (item.target as StremioTitle).addonRef],
        [addonRefAt('b.test'), addonRefAt('b.test')],
      );
    });

    test('an add-on that fails is left out; when all fail the page does, and '
        'its Retry asks them all again', () async {
      final rig = _twoAddons();
      final grid = _Grid(_sourceOf(rig).source);

      final failing = _failureOf(grid.ask());
      await _until(() => rig.http.asks.length == 2);
      rig.http.last(_ask('a.test')).fail();
      rig.http.last(_ask('b.test')).fail();
      expect(
        await failing,
        isA<GridFetchFailed>().having(
          (failure) => failure.reason,
          'reason',
          FailureReason.offline,
        ),
      );

      final again = grid.next();
      await _until(() => rig.http.asks.length == 4);
      rig.http.last(_ask('a.test')).fail();
      rig.http.last(_ask('b.test')).answer(entriesOf(1));
      await again;
      expect(grid.names, ['Made-up tt1']);
      expect((await grid.ask()).more, isFalse);
    });

    // Plan 3S, Task 3S-16.
    test(
      'with every add-on failed, the failure has the host of the first one '
      "that waits for its site's check, and none while one answers",
      () async {
        final checks = FakeHostChecks();
        final rig = _twoAddons(checks: checks);
        HostCheck check(String host, HostCheckState state) {
          final at = DateTime(2026, 12, 23, 9);
          return HostCheck(
            host: host,
            state: state,
            since: at,
            metAt: at,
            sources: {'stremio:$host'},
          );
        }

        const standing = HostCheckState.needsPerson;
        const cleared = HostCheckState.cleared;
        final grid = _Grid(_sourceOf(rig).source);
        for (final (a, b, first, checked, reason, host) in [
          // Both wait: the first that failed, whichever the search lists first.
          (
            standing,
            standing,
            'b.test',
            true,
            FailureReason.needsCheck,
            'b.test',
          ),
          // The first one's has cleared meanwhile.
          (
            standing,
            cleared,
            'b.test',
            true,
            FailureReason.needsCheck,
            'a.test',
          ),
          (cleared, cleared, 'b.test', true, FailureReason.needsCheck, null),
          // Another failure beside it: the check is what a person can lift.
          (
            standing,
            standing,
            'b.test',
            false,
            FailureReason.needsCheck,
            'a.test',
          ),
          (cleared, cleared, 'b.test', false, FailureReason.other, null),
        ]) {
          checks.checks
            ..clear()
            ..addAll([check('a.test', a), check('b.test', b)]);
          final before = rig.http.asks.length;
          final failing = _failureOf(grid.ask());
          await _until(() => rig.http.asks.length == before + 2);
          final ask = rig.http.last(_ask(first));
          checked ? ask.wantCheck() : ask.fail();
          await pumpEventQueue();
          rig.http.last(_ask('a.test')).wantCheck();
          final failure = (await failing)! as GridFetchFailed;
          expect((failure.reason, failure.host), (reason, host));
        }

        // One answers: its titles, and no failure.
        final before = rig.http.asks.length;
        final next = grid.next();
        await _until(() => rig.http.asks.length == before + 2);
        rig.http.last(_ask('a.test')).wantCheck();
        rig.http.last(_ask('b.test')).answer(entriesOf(1));
        await next;
        expect((await grid.ask()).more, isFalse);
      },
    );

    test(
      'with the last add-on gone, other words find no list to show, a list '
      'that shows keeps its titles, and an add-on that is back is asked',
      () async {
        final rig = _twoAddons();
        final sources = <GridSource>[];
        rig.container.listen(
          gridSourceProvider(const ExploreSearchGrid('stremio', 'harbor')),
          (_, next) => sources.add(next),
          fireImmediately: true,
        );
        final shown = _Grid(sources.single);
        final first = shown.next();
        await _until(() => rig.http.asks.length == 2);
        rig.http.last(_ask('b.test')).answer(entriesOf(2));
        await first;

        rig.register(const []);
        await pumpEventQueue();
        expect(sources, hasLength(1), reason: 'its titles stay');
        final asked = rig.http.asks.length;
        final end = await shown.askPage(1);
        expect(end.items, isEmpty);
        expect(end.more, isFalse);
        expect(
          await _failureOf(shown.askPage(0, background: true)),
          isA<GridFetchFailed>(),
          reason: 'a list fetched again behind what shows leaves it',
        );
        expect(sources, hasLength(1));
        expect(rig.http.asks, hasLength(asked));

        final others = <GridSource>[];
        rig.container.listen(
          gridSourceProvider(const ExploreSearchGrid('stremio', 'meadow')),
          (_, next) => others.add(next),
          fireImmediately: true,
        );
        expect(others.single, isA<EveryAddonGridSource>());
        expect(
          await _failureOf(_Grid(others.single).ask()),
          isA<GridUnavailable>(),
        );
        expect(rig.http.asks, hasLength(asked));

        rig.http.give('a.test movie/find search=meadow', entriesOf(1));
        rig.register([
          addonAt('a.test', catalogs: [_searchable('find')]),
        ]);
        await pumpEventQueue();
        expect(others, hasLength(2), reason: 'the page starts again');
        expect(sources, hasLength(1));
        expect((await _Grid(others.last).ask()).items, hasLength(1));
      },
    );

    test('page 0 starts the search anew, and shares the requests that are on '
        'their way; disposing the source ends the one that runs', () async {
      final rig = _twoAddons();
      final (:source, :end) = _sourceOf(rig);
      final grid = _Grid(source);

      final gone = CallScope();
      final dropped = grid.ask(scope: gone);
      await _until(() => rig.http.asks.length == 2);
      gone.cancel();
      await dropped;
      // The search is the source's, not the page's: it goes on.
      expect(rig.http.asks.every((ask) => ask.waiting), isTrue);

      final first = grid.ask();
      await pumpEventQueue();
      expect(rig.http.asks, hasLength(2));
      expect(rig.http.asks.every((ask) => ask.waiting), isTrue);
      rig.http.last(_ask('b.test')).answer(entriesOf(2));
      expect((await first).items, hasLength(2));

      // Asked again, it gives them again: the runtime keeps what has answered.
      final again = await grid.ask().timeout(const Duration(seconds: 10));
      expect(again.items, hasLength(2));
      expect(again.more, isTrue);

      final last = rig.http.last(_ask('a.test'));
      expect(last.waiting, isTrue);
      end();
      await _until(() => last.cancelled);
    });

    test('a later page over a kept list starts a search of its own, and gives '
        'only what the list has not', () async {
      final rig = _twoAddons();
      final before = _Grid(_sourceOf(rig).source);
      final first = before.next();
      await _until(() => rig.http.asks.length == 2);
      rig.http.last(_ask('b.test')).answer(entriesOf(2));
      await first;

      // The tab came back: a new source, and the list that was kept.
      final after = _Grid(_sourceOf(rig).source, before.items)..pages = 1;
      final next = after.next();
      await pumpEventQueue();
      rig.http.last(_ask('a.test')).answer(entriesOf(3));
      await next;
      expect(after.names, ['Made-up tt1', 'Made-up tt2', 'Made-up tt3']);
      // One add-on's answer is kept and the other's request shared.
      expect(rig.http.asks, hasLength(2));
    });

    test('its toString holds no word of the search', () {
      expect('${_sourceOf(_twoAddons()).source}', isNot(contains('harbor')));
    });
  });

  group('as suggestions', () {
    /// The lists that come for "harbor", as they come.
    Stream<List<String>> suggest(CatalogRig rig, CallScope scope) => rig
        .container
        .read(exploreSuggesterProvider)(
          const ExploreSearchGrid('stremio', ' harbor '),
          scope,
        )
        .map((titles) => [for (final item in titles) item.title]);

    test('four catalogs are asked at the most, in turns between the add-ons, '
        'at the address a submit asks', () async {
      final rig = CatalogRig(
        addons: [
          addonAt(
            'a.test',
            catalogs: [for (var i = 1; i <= 5; i++) _searchable('find$i')],
          ),
          addonAt('b.test', catalogs: [_searchable('find1')]),
        ],
      );
      await suggest(rig, CallScope()).drain<void>();
      expect(rig.http.asked, [
        _ask('a.test', 'find1'),
        _ask('b.test', 'find1'),
        _ask('a.test', 'find2'),
        _ask('a.test', 'find3'),
      ]);
    });

    test("a slower add-on's titles go below, a title is listed once, and one "
        'that fails gives none', () async {
      final rig = _twoAddons();
      final lists = <List<String>>[];
      final done = suggest(rig, CallScope()).forEach(lists.add);
      await _until(() => rig.http.asks.length == 2);
      rig.http.last(_ask('b.test')).answer(entriesOf(1));
      await _until(() => lists.length == 1);
      rig.http.last(_ask('a.test')).answer(entriesOf(2));
      await done;
      expect(lists, [
        ['Made-up tt1'],
        ['Made-up tt1', 'Made-up tt2'],
      ]);

      final failing = _twoAddons();
      final none = suggest(failing, CallScope()).toList();
      await _until(() => failing.http.asks.length == 2);
      failing.http.last(_ask('a.test')).fail();
      failing.http.last(_ask('b.test')).fail();
      expect(await none, isEmpty);
    });

    test(
      'they stand in one order, the nearest first, whichever add-on answered '
      'first',
      () async {
        List<Map<String, Object?>> named(List<String> names) => [
          for (final name in names) entryOf(name, {'name': name}),
        ];
        for (final came in [
          ['a.test', 'b.test'],
          ['b.test', 'a.test'],
        ]) {
          final rig = _twoAddons();
          final lists = <List<String>>[];
          final done = suggest(rig, CallScope()).forEach(lists.add);
          await _until(() => rig.http.asks.length == 2);
          for (final host in came) {
            rig.http
                .last(_ask(host))
                .answer(
                  named(switch (host) {
                    'a.test' => ['Harbor Lights', 'Old Harbor'],
                    _ => ['The Harbor (2016)', 'Harbor Boats'],
                  }),
                );
            await pumpEventQueue();
          }
          await done;
          expect(lists, [
            [
              'The Harbor (2016)',
              'Harbor Lights',
              'Harbor Boats',
              'Old Harbor',
            ],
          ], reason: 'first ${came.first}');
        }
      },
    );

    test('its scope ends what runs', () async {
      final rig = _twoAddons();
      final scope = CallScope();
      final done = suggest(rig, scope).drain<void>();
      await _until(() => rig.http.asks.length == 2);
      scope.cancel();
      await done;
      expect(rig.http.asks.every((ask) => ask.cancelled), isTrue);
    });
  });
}
