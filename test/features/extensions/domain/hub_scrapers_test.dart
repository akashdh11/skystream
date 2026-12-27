// What a hub shows of a system whose extensions are there with their repository
// and are on or off (`HubSystem.nuvio`, plan 6G, R3, R4 and R5): its sections, a
// row's third line and control, the page of a repository and the detail. Every
// scraper and site is made up.
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show ExtensionId, ExtensionSystem;
import 'package:sky_data/sky_data.dart' show ExtensionFailureKinds;
import 'package:sky_extensions/sky_extensions.dart'
    show CatalogFaultCode, ShelfFailure, ShelfItem, ShelfMark, ShelfView;
import 'package:sky_test/sky_test.dart' show threadTime;
import 'package:skystream/common/extensions/extension_waits.dart'
    show hubWaiting;
import 'package:skystream/common/extensions/host_checks.dart'
    show HostCheckState;
import 'package:skystream/features/extensions/domain/hub_detail.dart';
import 'package:skystream/features/extensions/domain/hub_facts.dart';
import 'package:skystream/features/extensions/domain/hub_rows.dart';
import 'package:skystream/features/extensions/domain/hub_search.dart';
import 'package:skystream/features/extensions/domain/hub_status.dart';
import 'package:skystream/features/extensions/domain/hub_system.dart';
import 'package:skystream/features/extensions/domain/hub_visit.dart'
    show HubDone;
import 'package:skystream/features/extensions/presentation/hub_layout.dart';

import '../support/scraper_stage.dart';
import 'support/hub_shelf.dart' show faultOf, repositoryOf, tokenOf;

/// The hub, as far as these functions go.
final class _Hub {
  HubRows? rows;

  HubRows step(
    ShelfView? shelf, {
    HubFacts facts = const HubFacts(),
    HubFound? found,
  }) => rows = hubRowsOf(
    system: HubSystem.nuvio,
    shelf: shelf,
    facts: facts,
    last: rows,
    found: found,
  );
}

/// The page of all that is on.
final class _Enabled {
  HubRepositoryPage? page;

  HubRows get rows => page!.rows;

  HubRows step(
    ShelfView? shelf, {
    HubFacts facts = const HubFacts(),
    bool visitEnds = false,
  }) => (page = hubInstalledOf(
    system: HubSystem.nuvio,
    shelf: shelf,
    facts: facts,
    last: visitEnds ? null : page,
  )).rows;
}

HubRows _hub(ShelfView shelf, {HubFacts facts = const HubFacts()}) =>
    _Hub().step(shelf, facts: facts);

HubRows _on(ShelfView shelf, {HubFacts facts = const HubFacts()}) =>
    _Enabled().step(shelf, facts: facts);

/// What the page of the repository `orbit` shows.
HubRepositoryPage _orbit(
  ShelfView shelf, {
  HubFacts facts = const HubFacts(),
  HubRepositoryPage? last,
}) => hubRepositoryOf(
  tokenOf('orbit'),
  system: HubSystem.nuvio,
  shelf: shelf,
  facts: facts,
  last: last,
);

/// The row of `a`, which the repository `orbit` lists: among all that is on, or
/// on the repository's page when it is off.
HubExtensionRow _rowOfA(ShelfView shelf, HubFacts facts) =>
    (shelf.installed.any((one) => one.item.id == _a)
            ? _on(shelf, facts: facts)
            : _orbit(shelf, facts: facts).rows)
        .row('a');

HubDetail _detail(ShelfView shelf, HubExtensionRow row, HubFacts facts) =>
    hubDetailOf(row, system: HubSystem.nuvio, shelf: shelf, facts: facts);

extension on HubRows {
  List<String> names(HubSectionKind kind) => [
    for (final row in section(kind)?.rows ?? const <HubRow>[])
      (row as HubExtensionRow).item.name,
  ];

  HubExtensionRow row(String name) => [
    for (final section in sections)
      for (final row in section.rows)
        if (row is HubExtensionRow && row.item.name == name) row,
  ].single;
}

final ExtensionId _a = scraperId('a');
final ExtensionId _b = scraperId('b');

const _enabled = HubSectionKind.installed;
const _listed = HubSectionKind.listed;

ShelfFailure _failure({int attempts = 1, String? words}) => ShelfFailure(
  kind: ExtensionFailureKinds.load,
  fault: faultOf(CatalogFaultCode.loadFailed),
  attempts: attempts,
  words: words,
);

Map<String, HubCheck> _met(ExtensionId id, HostCheckState state) => {
  'films.test': HubCheck(host: 'films.test', state: state, extensions: {id}),
};

void main() {
  group('the hub', () {
    test('has the repositories, and says how many extensions are on', () {
      final shelf = scraperShelf(
        {
          'orbit': [scraperOf('b'), scraperOf('a'), scraperOf('c')],
          'nova': [scraperOf('z', repository: 'nova', isNew: true)],
        },
        on: {_a, _b},
      );
      final rows = _hub(shelf);
      expect(
        [for (final one in rows.sections) one.kind],
        [HubSectionKind.inUse, HubSectionKind.repositories],
      );
      final orbit = rows.section(HubSectionKind.inUse)!.rows.single;
      expect(orbit.key, tokenOf('orbit'));
      orbit as HubRepositoryRow;
      expect((orbit.lists, orbit.installed), (3, 2));
      final nova = rows.section(HubSectionKind.repositories)!.rows.single;
      expect(
        (nova.key, (nova as HubRepositoryRow).fresh),
        (tokenOf('nova'), 1),
      );
      expect((rows.installed, rows.waiting), (2, 0));

      final on = _on(shelf);
      expect(on.names(_enabled), ['a', 'b']);
      expect(on.row('a').toggle, const HubSwitch(isOn: true));
    });

    test('says how many of them wait for the person, who finds those on top of '
        'what is on', () {
      final shelf = scraperShelf(
        {
          'orbit': [scraperOf('a'), scraperOf('b')],
        },
        on: {_a, _b},
      );
      final facts = HubFacts(checks: _met(_b, HostCheckState.needsPerson));
      expect(_hub(shelf, facts: facts).waiting, 1);
      expect(_on(shelf, facts: facts).names(_enabled), ['b', 'a']);
    });

    test('says so when nothing is on', () {
      final rows = _hub(
        scraperShelf({
          'orbit': [scraperOf('a')],
        }),
      );
      expect((rows.installed, rows.isFirstRun), (0, false));
    });
  });

  group('a switch', () {
    test('that is turned off keeps its row where it was, until the visit '
        'ends', () {
      final page = _Enabled();
      final list = {
        'orbit': [scraperOf('a'), scraperOf('b')],
      };
      page.step(scraperShelf(list, on: {_a, _b}));
      final other = page.rows.row('b');

      final off = page.step(scraperShelf(list, on: {_b}));
      expect(off.names(_enabled), ['a', 'b']);
      expect(page.page!.there, 1);
      final row = off.row('a');
      expect(row.isOn, isFalse);
      expect(row.toggle, const HubSwitch(isOn: false));
      // Its switch says it. "Removed" would be wrong, and so would be a row that
      // steps back: it is there, and works again at one press.
      expect((row.note, row.isFaded), (null, false));
      expect(identical(off.row('b'), other), isTrue);

      final again = page.step(scraperShelf(list, on: {_a, _b}));
      expect((again.row('a').isOn, again.row('a').note), (true, null));

      page.step(scraperShelf(list, on: {_b}));
      final next = page.step(scraperShelf(list, on: {_b}), visitEnds: true);
      expect(next.names(_enabled), ['b']);
    });

    test('is said at once, before the shelf says it, and counted so', () {
      final shelf = scraperShelf(
        {
          'orbit': [scraperOf('a'), scraperOf('b')],
        },
        on: {_a},
      );
      final facts = HubFacts(switched: {_a: false, _b: true});
      final page = _orbit(shelf, facts: facts);
      expect((page.rows.row('a').isOn, page.rows.row('b').isOn), (false, true));
      expect(page.there, 1);
      expect(_hub(shelf, facts: facts).installed, 1);
      expect(_hub(shelf, facts: HubFacts(switched: {_a: false})).installed, 0);
    });

    test('stays what it is while the system is off, whatever else there would '
        'be to do, and at a safe start', () {
      for (final facts in [
        HubFacts(isOff: true, checks: _met(_a, HostCheckState.needsPerson)),
        HubFacts(safeStart: true, passwordsMissing: {_a}),
      ]) {
        final rows = _on(
          scraperShelf(
            {
              'orbit': [scraperOf('a')],
            },
            on: {_a},
          ),
          facts: facts,
        );
        final row = rows.row('a');
        expect(
          (row.control, row.toggle),
          (const HubNoControl(), const HubSwitch(isOn: true)),
        );
      }
    });

    test(
      'of one that this device can not run rests, says it is off, steps back '
      'and counts nowhere as on',
      () {
        final shelf = scraperShelf(
          {
            'orbit': [
              scraperOf('a', marks: {ShelfMark.notHere}),
              scraperOf('b'),
            ],
          },
          on: {_a, _b},
        );
        final page = _orbit(shelf);
        final row = page.rows.row('a');
        expect(row.toggle, const HubSwitch(isOn: false, isHere: false));
        expect((row.isOn, row.isFaded, row.isAway), (false, true, true));
        expect((page.there, page.row!.installed), (1, 1));
        expect(_hub(shelf).installed, 1);
        expect(_on(shelf).names(_enabled), ['b']);
      },
    );
  });

  group('the third line', () {
    HubExtensionRow lineOf(
      HubFacts facts, {
      ShelfFailure? failure,
      bool isOn = true,
    }) {
      final shelf = scraperShelf(
        {
          'orbit': [scraperOf('a')],
        },
        on: {if (isOn) _a},
        failures: {_a: ?failure},
      );
      return _rowOfA(shelf, facts);
    }

    test('is the first of these that applies', () {
      final wants = _met(_a, HostCheckState.needsPerson);
      final failure = _failure(words: 'no answer');
      const gave = HubTestGave(8, height: 1080);
      final all = HubFacts(
        checks: wants,
        passwordsMissing: {_a},
        tests: {_a: (test: gave, failure: failure)},
        leftOut: {_a: 'Orbit Films'},
        changed: {
          tokenOf('orbit'): HubChange(updated: {_a: '2.0'}),
        },
      );
      final site = lineOf(all, failure: failure);
      expect(site.note, isA<HubAtSite>());
      expect(site.control, isA<HubWay>());

      HubFacts without({
        Set<ExtensionId> locked = const {},
        Map<ExtensionId, HubTrial> tests = const {},
        Map<ExtensionId, String> leftOut = const {},
      }) => HubFacts(
        passwordsMissing: locked,
        tests: tests,
        leftOut: leftOut,
        changed: all.changed,
      );
      final running = lineOf(
        without(
          locked: {_a},
          tests: {_a: (test: const HubTestRuns(), failure: failure)},
          leftOut: all.leftOut,
        ),
        failure: failure,
      );
      expect(running.note, const HubTesting());
      expect(running.toggle, const HubSwitch(isOn: true));

      final locked = lineOf(
        without(
          locked: {_a},
          tests: {_a: (test: gave, failure: failure)},
          leftOut: all.leftOut,
        ),
        failure: failure,
      );
      expect(locked.note, const HubPasswordMissing());
      expect(locked.control, const HubSettings());
      expect(locked.toggle, const HubSwitch(isOn: true));

      // One that a test found shut offers the same, and says no more than that.
      final shut = lineOf(
        without(
          tests: {
            _a: (test: const HubTestLocked(isLost: false), failure: failure),
          },
          leftOut: all.leftOut,
        ),
        failure: failure,
      );
      expect(shut.note, const HubPasswordMissing(isLost: false));
      expect(shut.control, const HubSettings());

      final tested = lineOf(
        without(
          tests: {_a: (test: gave, failure: failure)},
          leftOut: all.leftOut,
        ),
        failure: failure,
      );
      expect(tested.note, const HubTested(8, height: 1080));

      final failed = lineOf(without(leftOut: all.leftOut), failure: failure);
      expect(
        failed.note,
        HubNotLoading(fault: failure.fault, words: 'no answer'),
      );
      expect(failed.toggle, const HubSwitch(isOn: true));

      final beside = lineOf(without(leftOut: all.leftOut));
      expect(beside.note, const HubLeftOut('Orbit Films'));

      expect(
        lineOf(without()).note,
        const HubSaid(HubDone.updated, version: '2.0'),
      );
      expect(lineOf(const HubFacts()).note, isNull);
    });

    test(
      'has the gear before its switch where there is something to set, on or '
      'off, and not while the system is off',
      () {
        final known = HubFacts(settings: {_a: true});
        for (final isOn in [true, false]) {
          final row = lineOf(known, isOn: isOn);
          expect(
            (row.control, row.toggle),
            (const HubSettings(), HubSwitch(isOn: isOn)),
          );
        }
        for (final facts in [
          HubFacts(settings: {_a: false}),
          HubFacts(settings: {_a: true}, isOff: true),
          HubFacts(settings: {_a: true}, safeStart: true),
        ]) {
          expect(lineOf(facts).control, const HubNoControl());
        }
      },
    );

    test('says what each answer of a test is', () {
      HubNote? noteOf(HubTest test, {bool isOn = true}) => lineOf(
        HubFacts(tests: {_a: (test: test, failure: null)}),
        isOn: isOn,
      ).note;
      expect(noteOf(const HubTestNone()), const HubTested(0));
      // One that is off can be tried too.
      expect(noteOf(const HubTestGave(1), isOn: false), const HubTested(1));
      final fault = faultOf(CatalogFaultCode.timeout);
      expect(noteOf(HubTestFailed(fault)), HubTestFault(fault: fault));
      expect(noteOf(const HubTestLocked()), const HubPasswordMissing());
      expect(
        noteOf(const HubTestLocked(isLost: false)),
        const HubPasswordMissing(isLost: false),
      );
      expect(noteOf(const HubTestBeside('Zeta')), const HubLeftOut('Zeta'));
    });

    test('gives way to what failed since the test', () {
      final before = _failure();
      final later = _failure(attempts: 2);
      final facts = HubFacts(
        tests: {_a: (test: const HubTestGave(3), failure: before)},
      );
      expect(lineOf(facts, failure: before).note, const HubTested(3));
      expect(lineOf(facts, failure: later).note, isA<HubNotLoading>());
      // It worked since then: what the test said still holds.
      expect(lineOf(facts).note, const HubTested(3));
    });

    test('says nothing of a failure, a clash or a lost password of one that is '
        'off', () {
      final row = lineOf(
        HubFacts(passwordsMissing: {_a}, leftOut: {_a: 'Zeta'}),
        failure: _failure(),
        isOn: false,
      );
      expect(
        (row.note, row.control, row.toggle),
        (null, const HubNoControl(), const HubSwitch(isOn: false)),
      );
    });

    test(
      'shows the check of a site that a test met, of one that is off too',
      () {
        final facts = HubFacts(
          checks: _met(_a, HostCheckState.needsPerson),
          tests: {_a: (test: const HubTestRuns(), failure: null)},
        );
        final row = lineOf(facts, isOn: false);
        expect(row.note, isA<HubAtSite>());
        expect(row.control, isA<HubWay>());
      },
    );
  });

  test(
    'one test, one switch or one new version makes one row anew of 1,200',
    () {
      final list = {
        for (var r = 0; r < 40; r++)
          'r$r': [
            for (var i = 0; i < 30; i++)
              scraperOf('s$i', repository: 'r$r', title: 'r$r s$i'),
          ],
      };
      final on = {
        for (final items in list.values)
          for (final item in items) item.id,
      };
      final shelf = scraperShelf(list, on: on);
      final page = _Enabled()..step(shelf);
      final one = scraperId('s3', repository: 'r7');

      void changesOne(ShelfView shelf, HubFacts facts, {bool isAnew = true}) {
        final before = page.rows.section(_enabled)!.rows;
        final after = page.step(shelf, facts: facts).section(_enabled)!.rows;
        expect(after, hasLength(1200));
        final anew = [
          for (var i = 0; i < 1200; i++)
            if (!identical(before[i], after[i]))
              (after[i] as HubExtensionRow).item.id,
        ];
        expect(anew, [if (isAnew) one]);
      }

      changesOne(
        shelf,
        HubFacts(tests: {one: (test: const HubTestRuns(), failure: null)}),
      );
      changesOne(shelf, const HubFacts());
      changesOne(shelf, HubFacts(switched: {one: false}));
      // As the shelf says it too, its row says what it said.
      changesOne(
        scraperShelf(list, on: {...on}..remove(one)),
        const HubFacts(),
        isAnew: false,
      );
      changesOne(
        scraperShelf(list, on: on),
        HubFacts(
          changed: {
            tokenOf('r7'): HubChange(updated: {one: '2.0'}),
          },
        ),
      );
    },
  );

  test('1,200 of 40 repositories are quick to show, to go on with, to lay out and '
      'to open one repository of', () {
    Map<String, List<ShelfItem>> lists() => {
      for (var r = 0; r < 40; r++)
        'r$r': [
          for (var i = 0; i < 30; i++)
            scraperOf(
              's$i',
              repository: 'r$r',
              title: 'r$r s$i',
              languages: ['en'],
              formats: ['mp4', 'mkv'],
              marks: {if (i.isEven) ShelfMark.offByDefault},
              isNew: i == 7,
            ),
        ],
    };
    final on = {
      for (final items in lists().values)
        for (final item in items) item.id,
    };
    // Each made anew, as the shelf gives them, so that nothing is identical.
    final shelves = [for (var i = 0; i < 6; i++) scraperShelf(lists(), on: on)];
    final one = scraperId('s3', repository: 'r7');
    HubFacts factsAt(int i) => HubFacts(
      switched: {if (i.isOdd) one: false},
      leftOut: {scraperId('s4', repository: 'r2'): 'Zeta'},
      tests: {one: (test: HubTestGave(i), failure: null)},
    );

    const second = Duration(seconds: 1);
    var (first, step, layout, page, pageStep) = (
      second,
      second,
      second,
      second,
      second,
    );
    Duration least(Duration before, void Function() act) {
      final took = threadTime(act);
      return took < before ? took : before;
    }

    HubRepositoryPage pageOf(int i, HubRepositoryPage? last) => hubRepositoryOf(
      tokenOf('r7'),
      system: HubSystem.nuvio,
      shelf: shelves[i],
      facts: factsAt(i),
      last: last,
    );

    for (var round = 0; round < 12; round++) {
      // The hub, and the page of all that is on with it.
      final (hub, enabled) = (_Hub(), _Enabled());
      void go(int i) {
        hub.step(shelves[i], facts: factsAt(i));
        enabled.step(shelves[i], facts: factsAt(i));
      }

      HubLayout lay(HubLayout before) =>
          HubLayout.of(enabled.rows, list: HubList.page, before: before);
      first = least(first, () => go(0));
      var lines = lay(HubLayout.none);
      HubRepositoryPage? open;
      page = least(page, () => open = pageOf(0, null));
      for (var i = 1; i < shelves.length; i++) {
        step = least(step, () => go(i));
        layout = least(layout, () => lines = lay(lines));
        pageStep = least(pageStep, () => open = pageOf(i, open));
      }
    }
    printOnFailure(
      'first $first, step $step, layout $layout, page $page, its step $pageStep',
    );
    const limit = Duration(milliseconds: 4);
    expect(first, lessThan(const Duration(milliseconds: 8)));
    expect(step, lessThan(limit));
    expect(layout, lessThan(limit));
    expect(page, lessThan(limit));
    expect(pageStep, lessThan(limit));
  });

  test('the hub counts what waits as the dot on Settings does', () {
    final shelf = scraperShelf(
      {
        'orbit': [
          for (final name in ['a', 'b', 'c', 'd', 'e']) scraperOf(name),
        ],
      },
      on: {_a, _b, scraperId('c'), scraperId('d')},
      failures: {scraperId('c'): _failure(attempts: 2)},
    );
    final checks = _met(_a, HostCheckState.needsPerson);
    final missing = {_b, scraperId('e')};
    final count = hubWaiting(shelf, checks, passwordsMissing: missing);
    final status = hubStatusOf(
      shelf: shelf,
      facts: HubFacts(checks: checks, passwordsMissing: missing),
      now: DateTime(2026, 12, 24),
    );
    expect(status, isA<HubNeedsPerson>());
    expect(count, 3);
    expect((status! as HubNeedsPerson).count, 3);
    // Those stand on top of all that is on, each with what to do about it.
    final facts = HubFacts(checks: checks, passwordsMissing: missing);
    expect(_hub(shelf, facts: facts).waiting, 3);
    expect(_on(shelf, facts: facts).names(_enabled).take(3).toSet(), {
      'a',
      'b',
      'c',
    });
  });

  group('a repository', () {
    final list = {
      'orbit': [
        scraperOf('a', marks: {ShelfMark.notHere}),
        scraperOf('b'),
        scraperOf('c'),
        scraperOf('d', isNew: true),
      ],
    };

    test('has all it lists by name, on or off, and what can not run here among '
        'them', () {
      final page = _orbit(scraperShelf(list, on: {_b}));
      expect(page.rows.names(_listed), ['a', 'b', 'c', 'd']);
      expect((page.listed, page.there), (4, 1));
      // "Turn all on" leaves alone what can't run.
      expect(page.toInstall, [scraperId('c'), scraperId('d')]);
    });

    test('keeps every row where it is as they are all switched on', () {
      final before = _orbit(scraperShelf(list, on: {_b}));
      // They have been seen, so the shelf calls the last one new no more.
      final after = _orbit(
        scraperShelf(
          {
            'orbit': [...list['orbit']!.take(3), scraperOf('d')],
          },
          on: {_b, scraperId('c'), scraperId('d')},
        ),
        last: before,
      );
      expect(after.rows.names(_listed), ['a', 'b', 'c', 'd']);
      expect(after.toInstall, isEmpty);
      expect(after.there, 3);
      // What was new keeps its mark until the person leaves, and has its switch as
      // any other.
      expect(after.rows.row('d').item.isNew, isTrue);
      expect(before.rows.row('d').toggle, const HubSwitch(isOn: false));
      expect(after.rows.row('d').toggle, const HubSwitch(isOn: true));
    });

    test('that lists one no more says so where it stood', () {
      final before = _orbit(scraperShelf(list, on: {_b}));
      final after = _orbit(
        scraperShelf({
          'orbit': [...list['orbit']!.where((one) => one.id != _b)],
        }),
        last: before,
      );
      final row = after.rows.row('b');
      expect(row.note, const HubNoLongerListed());
      expect((row.isOn, row.control), (null, const HubNoControl()));
    });

    test('whose check failed says so once, and a row among all that is on that '
        'it may be behind', () {
      final shelf = scraperShelf(
        list,
        on: {_b},
        make: (name, items) => repositoryOf(
          name,
          items: items,
          checkedAt: DateTime(2026, 12, 20),
          fault: faultOf(CatalogFaultCode.serverError),
        ),
      );
      expect(_on(shelf).row('b').isUnchecked, isTrue);
      expect(_orbit(shelf).rows.row('b').isUnchecked, isFalse);
    });

    test('says what its checks changed, for the visit', () {
      final change = HubChange(updated: {_b: '2.0'}, fresh: 1, gone: 2);
      final shelf = scraperShelf(list, on: {_b});
      final facts = HubFacts(changed: {tokenOf('orbit'): change});
      final row =
          _hub(shelf, facts: facts).section(HubSectionKind.inUse)!.rows.single
              as HubRepositoryRow;
      expect(row.changed, change);
      expect(
        _on(shelf, facts: facts).row('b').note,
        const HubSaid(HubDone.updated, version: '2.0'),
      );
    });
  });

  group('the detail', () {
    HubDetail detailOf({
      HubFacts facts = const HubFacts(),
      bool isOn = true,
      ShelfItem? item,
      ShelfFailure? failure,
    }) {
      final shelf = scraperShelf(
        {
          'orbit': [item ?? scraperOf('a')],
        },
        on: {if (isOn) _a},
        failures: {_a: ?failure},
      );
      return _detail(shelf, _rowOfA(shelf, facts), facts);
    }

    List<String> acts(HubDetail detail) => [
      for (final act in detail.own) act.id + (act.isOff ? ' off' : ''),
    ];

    test('of one that is off has a switch and Test, and nothing to remove', () {
      final detail = detailOf(isOn: false);
      expect((detail.enabled, detail.canSwitch), (false, true));
      expect(acts(detail), ['test']);
      expect(detail.others, isEmpty);
      expect(detail.stops, ['close', 'test', 'enabled']);
    });

    test('offers its settings where there are some, on or off', () {
      for (final isOn in [true, false]) {
        final facts = HubFacts(settings: {_a: true});
        expect(acts(detailOf(facts: facts, isOn: isOn)), ['test', 'settings']);
      }
      expect(acts(detailOf(facts: HubFacts(settings: {_a: false}))), ['test']);
    });

    test('says Verify first at a site, and Settings first without its '
        'password', () {
      expect(
        acts(
          detailOf(
            facts: HubFacts(checks: _met(_a, HostCheckState.needsPerson)),
          ),
        ),
        ['verify', 'test'],
      );
      expect(
        acts(
          detailOf(
            facts: HubFacts(passwordsMissing: {_a}, settings: {_a: true}),
          ),
        ),
        ['settings', 'test'],
      );
      expect(
        acts(
          detailOf(
            facts: HubFacts(
              tests: {
                _a: (test: const HubTestLocked(isLost: false), failure: null),
              },
              settings: {_a: true},
            ),
          ),
        ),
        ['settings', 'test'],
      );
    });

    test(
      'has Cancel where Test was while one runs, and nothing waits for it',
      () {
        final facts = HubFacts(
          tests: {_a: (test: const HubTestRuns(), failure: null)},
        );
        final before = detailOf();
        final detail = detailOf(facts: facts);
        expect(detail.own.single.kind, HubActKind.stopTest);
        expect(detail.stops, before.stops);
        expect((detail.isAtWork, detail.canSwitch), (false, true));
      },
    );

    test('dims Test where it could tell nothing: beside another one, and at a '
        'safe start', () {
      expect(acts(detailOf(facts: HubFacts(leftOut: {_a: 'Zeta'}))), [
        'test off',
      ]);
      expect(acts(detailOf(facts: const HubFacts(safeStart: true))), [
        'test off',
      ]);
    });

    test('of one that this device can not run has neither', () {
      final detail = detailOf(
        isOn: false,
        item: scraperOf('a', marks: {ShelfMark.notHere}),
      );
      expect(detail.canSwitch, isFalse);
      expect(acts(detail), isEmpty);
      expect(detail.stops, ['close']);
    });

    test('Test and Settings need the system, Cancel does not', () {
      expect(HubActKind.test.needsSystem, isTrue);
      expect(HubActKind.stopTest.needsSystem, isFalse);
    });
  });

  test(
    'SkyStream is as it was: it installs, tests nothing and has no switch in '
    'its rows',
    () {
      const hub = HubSystem.skystream;
      expect(hub.system, ExtensionSystem.skystream);
      expect((hub.installs, hub.tests, hub.keepsSources), (true, false, true));
    },
  );
}
