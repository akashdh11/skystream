// The hub's search (plan 6C, §4): what comes before what, in slices, and the
// newest one alone.
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_extensions/sky_extensions.dart';
import 'package:sky_test/sky_test.dart' show threadTime;
import 'package:skystream/features/extensions/domain/hub_facts.dart';
import 'package:skystream/features/extensions/domain/hub_rows.dart';
import 'package:skystream/features/extensions/domain/hub_search.dart';
import 'package:skystream/features/extensions/domain/hub_system.dart';
import 'package:skystream/features/extensions/domain/hub_visit.dart';

import 'support/hub_shelf.dart';

HubFound _find(ShelfView shelf, String typed) {
  final search = HubSearch(shelf, hubQueryOf(typed));
  while (search.step()) {}
  return search.found!;
}

List<String> _listed(HubFound found) => [
  for (final one in found.listed) one.id.id,
];

ShelfView _one(List<ShelfItem> items, {String title = 'Shelf'}) => shelfOf(
  repositories: [repositoryOf('r', title: title, items: items)],
);

/// 40 repositories with 1,200 extensions, each with a description.
ShelfView _big({int each = 30, String description = 'Films and series. '}) =>
    shelfOf(
      installed: [
        for (var i = 0; i < 60; i++) installedOf('x$i', from: 'r${i % 40}'),
      ],
      repositories: [
        for (var r = 0; r < 40; r++)
          repositoryOf(
            'r$r',
            items: [
              for (var i = 0; i < each; i++)
                itemOf(
                  'pack.r$r.${'$i'.padLeft(5, '0')}',
                  name: 'Name ${'$i'.padLeft(5, '0')}',
                  description: description * 22,
                ),
            ],
          ),
      ],
    );

void main() {
  test("only what is installed is found too by its repository's name", () {
    final shelf = shelfOf(
      installed: [
        installedOf('ash', from: 'first'),
        installedOf('bay', from: 'r'),
      ],
      repositories: [
        repositoryOf('first', title: 'Orbit', items: [itemOf('fern')]),
        repositoryOf('r', items: [itemOf('orbit')]),
      ],
    );
    final search = HubSearch(shelf, hubQueryOf('orbit'), onlyInstalled: true);
    while (search.step()) {}
    expect(search.found!.installed, [idOf('ash')]);
    expect(search.found!.listed, isEmpty);
    expect(search.found!.repositories, isEmpty);
  });

  group('the order', () {
    test('name starts, name contains, author, language, package id, '
        'description, repository; and by name in each', () {
      final shelf = shelfOf(
        repositories: [
          repositoryOf('first', title: 'Orbit', items: [itemOf('a7')]),
          repositoryOf(
            'r',
            items: [
              itemOf('a6', description: 'Goes round an orbit'),
              itemOf('orbit.a5', name: 'A5'),
              itemOf('a4', languages: ['en', 'orbit']),
              itemOf('a3', authors: ['Mira', 'Orbit']),
              itemOf('a2', name: 'The Orbit'),
              itemOf('a2b', name: 'An Orbit'),
              itemOf('a1', name: 'Orbit'),
              itemOf('none'),
            ],
          ),
        ],
      );
      expect(_listed(_find(shelf, ' ORBIT ')), [
        'a1',
        'a2b',
        'a2',
        'a3',
        'a4',
        'orbit.a5',
        'a6',
        'a7',
      ]);
    });

    test('two with one name by id, whatever their lists look like', () {
      final items = [
        itemOf('c', name: 'Same', authors: ['A']),
        itemOf('a', name: 'Same', authors: ['B']),
        itemOf('b', name: 'Same', authors: ['C']),
      ];
      expect(_listed(_find(_one(items), 'same')), ['a', 'b', 'c']);
      expect(_listed(_find(_one([...items.reversed]), 'same')), [
        'a',
        'b',
        'c',
      ]);
    });

    test('repositories by name, host and description, collections too', () {
      final shelf = shelfOf(
        repositories: [
          repositoryOf('a', title: 'A', description: 'Films of the orbit'),
          repositoryOf('orbit', title: 'B'),
          repositoryOf('c', title: 'New Orbit'),
          collectionOf('orbits'),
          repositoryOf('e', title: 'E'),
        ],
      );
      expect(_find(shelf, 'orbit').repositories, [
        for (final name in ['orbits', 'c', 'orbit', 'a']) tokenOf(name),
      ]);
    });
  });

  group('what it finds', () {
    final shelf = shelfOf(
      installed: [installedOf('lumen', name: 'Lumen', from: 'picks')],
      repositories: [
        repositoryOf('picks', items: [itemOf('lumen', name: 'Lumen')]),
        repositoryOf(
          'nimbus',
          items: [
            itemOf('ember', name: 'Ember'),
            itemOf('lumen', name: 'Lumen'),
          ],
        ),
        repositoryOf('third', items: [itemOf('ember', name: 'Ember')]),
      ],
    );

    test('a row for each repository that lists one, but not once more for the '
        'copy that is installed', () {
      final lumen = _find(shelf, 'lumen');
      expect(lumen.installed, [idOf('lumen')]);
      expect(
        [for (final one in lumen.listed) one.key],
        [listedKey('nimbus', 'lumen')],
      );
      expect(
        [for (final one in _find(shelf, 'ember').listed) one.key],
        [listedKey('nimbus', 'ember'), listedKey('third', 'ember')],
      );
    });

    test('the rows of it: "Install this copy" for one from elsewhere', () {
      final rows = rowsOf(shelf, found: _find(shelf, 'lumen'));
      expect(
        [for (final one in rows.sections) one.kind],
        [HubSectionKind.installed, HubSectionKind.listed],
      );
      final copy = rows.listed('nimbus', 'lumen');
      expect(copy.control, HubInstall(from: tokenOf('nimbus'), copy: true));
      expect((copy.installed, copy.source?.name.shown), (null, 'nimbus'));
      expect(
        rowsOf(
          shelf,
          found: _find(shelf, 'ember'),
        ).listed('third', 'ember').control,
        HubInstall(from: tokenOf('third')),
      );
    });

    test('a copy of another repository leaves its own its source', () {
      final own = shelfOf(
        installed: [installedOf('x', from: 'gone', own: false)],
        repositories: [
          repositoryOf('gone', items: [itemOf('x')]),
        ],
      );
      expect(
        _find(own, 'x').listed,
        hasLength(1),
        reason: 'what is installed did not come from there',
      );
    });

    test('nothing', () {
      final found = _find(shelf, 'zeta');
      expect(found.isEmpty, isTrue);
      final rows = rowsOf(shelf, found: found);
      expect((rows.foundNothing, rows.isFirstRun), (true, false));
      expect(rows.sections, isEmpty);
      final reading = shelfOf(repositories: null);
      expect(
        rowsOf(reading, found: _find(reading, 'zeta')).foundNothing,
        isFalse,
        reason: 'the lists are still being read',
      );
    });
  });

  group('a visit to the results', () {
    final items = [itemOf('ember'), itemOf('embers')];
    ShelfView hub({List<ShelfInstalled> installed = const []}) => shelfOf(
      installed: installed,
      repositories: [
        repositoryOf('a', items: items),
        repositoryOf('b', items: [itemOf('ember')]),
      ],
    );

    test('installed from a row: it says so there, and the other copy offers '
        'itself', () {
      final steps = HubSteps();
      final found = _find(hub(), 'ember');
      steps.step(hub(), found: found);
      final work = {
        idOf('ember'): HubWorkRuns(
          action: HubAction.install,
          from: tokenOf('b'),
        ),
      };
      final running = steps.step(
        hub(),
        found: found,
        facts: HubFacts(work: work),
      );
      expect(running.listed('b', 'ember').control, const HubBusy());
      expect(running.listed('a', 'ember').control, const HubNoControl());

      final now = hub(installed: [installedOf('ember', from: 'b')]);
      final keys = running.keys(HubSectionKind.listed);
      final done = steps.step(now, found: found);
      expect(done.listed('b', 'ember').note, const HubSaid(HubDone.installed));
      expect(done.listed('a', 'ember').note, isNull);
      expect(
        done.listed('a', 'ember').control,
        HubInstall(from: tokenOf('a'), copy: true),
      );
      expect(done.keys(HubSectionKind.listed), keys);

      // The same query again, over what is there now, moves nothing either.
      final again = steps.step(now, found: _find(now, 'ember'));
      expect(again.keys(HubSectionKind.listed), keys);
      expect(again.section(HubSectionKind.installed), isNull);
    });

    test('an install that failed is said at the copy it was', () {
      final found = _find(hub(), 'ember');
      final rows = rowsOf(
        hub(),
        found: found,
        facts: HubFacts(
          work: {
            idOf('ember'): HubWorkFailed(
              action: HubAction.install,
              from: tokenOf('b'),
              fault: faultOf(CatalogFaultCode.serverError),
            ),
          },
        ),
      );
      expect(rows.listed('b', 'ember').note, isA<HubFailed>());
      expect(rows.listed('a', 'ember').note, isNull);
      expect(rows.listed('a', 'ember').control, HubInstall(from: tokenOf('a')));
    });

    test('a removed one stands under Installed, once', () {
      final now = hub(installed: [installedOf('ember', from: 'a')]);
      final steps = HubSteps()..step(now, found: _find(now, 'ember'));
      final rows = steps.step(hub(), found: _find(hub(), 'ember'));
      expect(
        (rows.section(HubSectionKind.installed)!.rows.single as HubExtensionRow)
            .note,
        const HubSaid(HubDone.removed),
      );
      expect(rows.keys(HubSectionKind.listed), [
        listedKey('b', 'ember'),
        listedKey('a', 'embers'),
      ]);
      expect(
        rows.listed('b', 'ember').control,
        HubInstall(from: tokenOf('b'), copy: true),
        reason: 'what the copy of a stored is still there',
      );
    });

    test('what a list brings while the query stands comes at the end', () {
      final steps = HubSteps()..step(hub(), found: _find(hub(), 'ember'));
      final keys = steps.rows!.keys(HubSectionKind.listed);
      final more = shelfOf(
        repositories: [
          repositoryOf(
            'a',
            items: [
              itemOf('ember.a', name: 'ember'),
              ...items,
            ],
          ),
          repositoryOf('b', items: [itemOf('ember')]),
        ],
      );
      final rows = steps.step(more, found: _find(more, 'ember'));
      expect(rows.keys(HubSectionKind.listed), [
        ...keys,
        listedKey('a', 'ember.a'),
      ]);
    });

    test('another query is a new visit', () {
      final now = hub(installed: [installedOf('ember', from: 'a')]);
      final steps = HubSteps()
        ..step(hub(), found: _find(hub(), 'ember'))
        ..step(now, found: _find(now, 'ember'));
      expect(
        steps.rows!.listed('a', 'ember').note,
        const HubSaid(HubDone.installed),
      );
      final other = steps.step(now, found: _find(now, 'embe'));
      expect(other.extension('ember').note, isNull);
    });

    test('and none is the hub as it was', () {
      final steps = HubSteps();
      final before = steps.step(hub());
      steps.step(hub(), found: _find(hub(), 'ember'));
      expect(steps.step(hub()), before);
    });
  });

  group('any query', () {
    test('is cleaned as the texts it looks in', () {
      expect(hubQueryOf('  Two\n\twords '), 'two words');
      expect(hubQueryOf('\u202Eabc'), 'abc');
      expect(hubQueryOf(' \n '), isEmpty);
      expect(hubQueryOf('zeta '), hubQueryOf('Zeta'));
    });

    test('of 200 characters, right to left, or of long emoji, finds what holds '
        'it whole', () {
      final long = 'long name ' * 20;
      const arabic = 'شبكة الأفلام';
      const family = '👨‍👩‍👧‍👦';
      final shelf = _one([
        itemOf('a', description: long),
        itemOf('b', name: arabic),
        itemOf('c', name: '$family films'),
      ]);
      expect(_listed(_find(shelf, long)), ['a']);
      expect(_listed(_find(shelf, '${long}x')), isEmpty);
      expect(_listed(_find(shelf, 'الأفلام')), ['b']);
      expect(_listed(_find(shelf, family)), ['c']);
      expect('${_find(shelf, family)}', isNot(contains(family)));
    });

    test('never matches across two lines of a text', () {
      final shelf = _one([
        itemOf('pack', name: 'One', authors: ['Two']),
      ]);
      expect(_listed(_find(shelf, 'one\ntwo')), isEmpty);
    });
  });

  group('in slices', () {
    test('it lets the isolate go between them, and ends with everything', () {
      final search = HubSearch(_big(), 'name');
      var slices = 1;
      while (search.step()) {
        expect(search.found, isNull);
        slices++;
      }
      expect(slices, greaterThan(3));
      expect(search.found!.listed, hasLength(1200));
      final names = [for (final one in search.found!.listed) one.id.id];
      expect(names.take(2), ['pack.r0.00000', 'pack.r1.00000']);
    });

    /// The longest slice of a search for [query], the lowest of a few runs.
    Duration longest(ShelfView shelf, String query) {
      var lowest = const Duration(seconds: 1);
      for (var run = 0; run < 8; run++) {
        final search = HubSearch(shelf, query);
        var (most, more) = (Duration.zero, true);
        while (more) {
          final slice = threadTime(() => more = search.step());
          if (slice > most) most = slice;
        }
        if (most < lowest) lowest = most;
      }
      printOnFailure('$lowest for a query of ${query.length}');
      return lowest;
    }

    const limit = Duration(milliseconds: 4);

    test('none holds it for long: many hits, none, and many extensions', () {
      final big = _big();
      expect(longest(big, 'n'), lessThan(limit));
      expect(longest(big, 'zeta'), lessThan(limit));
      expect(longest(_big(each: 250), 'name'), lessThan(limit));
    });

    test('nor for texts and a query of one letter over and over', () {
      final same = _big(description: 'aaaaaaaaaaaaaaaaaa');
      expect(longest(same, '${'a' * 199}b'), lessThan(limit));
    });
  });

  group('the newest alone', () {
    test('a newer query drops the older, however far that was', () async {
      final pauses = <Completer<void>>[];
      final searcher = HubSearcher(
        pause: () => (pauses..add(Completer())).last.future,
      );
      final shelf = _big();
      final older = searcher.find(shelf, 'name');
      expect(pauses, hasLength(1));
      final newer = searcher.find(shelf, 'zeta');
      while (pauses.any((one) => !one.isCompleted)) {
        for (final one in [...pauses]) {
          if (!one.isCompleted) one.complete();
        }
        await Future<void>.value();
        await Future<void>.value();
      }
      expect(await older, isNull);
      expect((await newer)!.query, 'zeta');
    });

    test('nothing typed finds nothing, and drops what runs', () async {
      final searcher = HubSearcher();
      final older = searcher.find(_big(), 'name');
      expect(await searcher.find(_big(), '  '), isNull);
      expect(await older, isNull);
      final left = searcher.find(_big(), 'name');
      searcher.stop();
      expect(await left, isNull);
      expect((await searcher.find(_big(), 'name'))!.listed, hasLength(1200));
    });
  });
}
