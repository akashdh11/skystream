// A visit to a hub (plan 6C, R8): every row keeps its place while the person is
// there, says what happened where it stands, and is the very same object as long
// as it says the same.
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_data/sky_data.dart';
import 'package:sky_extensions/sky_extensions.dart';
import 'package:sky_test/sky_test.dart' show threadTime;
import 'package:skystream/features/extensions/domain/hub_facts.dart';
import 'package:skystream/features/extensions/domain/hub_rows.dart';
import 'package:skystream/features/extensions/domain/hub_search.dart'
    show HubFound;
import 'package:skystream/features/extensions/domain/hub_system.dart';
import 'package:skystream/features/extensions/domain/hub_visit.dart';

import 'support/hub_shelf.dart';

const _installed = HubSectionKind.installed;
const _inUse = HubSectionKind.inUse;
const _more = HubSectionKind.repositories;
final DateTime _at = DateTime.utc(2026, 12, 23, 12);

HubFacts _work(String id, HubWork work) => HubFacts(work: {idOf(id): work});

/// A shelf with b, c and d installed from `r`, and n new in it.
ShelfView _hub({
  List<ShelfInstalled>? installed,
  List<ShelfItem>? items,
  List<ShelfRepository> more = const [],
}) => shelfOf(
  installed:
      installed ??
      [
        for (final id in ['b', 'c', 'd']) installedOf(id, from: 'r'),
      ],
  repositories: [
    repositoryOf(
      'r',
      items:
          items ??
          [
            for (final id in ['b', 'c', 'd']) itemOf(id),
            itemOf('n', isNew: true),
          ],
    ),
    ...more,
  ],
);

List<ShelfInstalled> _and(List<ShelfInstalled> more) => [
  for (final id in ['b', 'c', 'd']) installedOf(id, from: 'r'),
  ...more,
];

void main() {
  late InstalledSteps steps;
  setUp(() => steps = InstalledSteps()..step(_hub()));

  group('a row stays where it stands', () {
    test('installed: it goes to the end and says so, and stands in its place '
        'the next time', () {
      final n = _hub(
        installed: [
          installedOf('a', from: 'r'),
          ..._and(const []),
        ],
      );
      final rows = steps.step(n);
      expect(rows.names(_installed), ['b', 'c', 'd', 'a']);
      expect(rows.extension('a').note, const HubSaid(HubDone.installed));

      final next = steps.step(n, visitEnds: true);
      expect(next.names(_installed), ['a', 'b', 'c', 'd']);
      expect(next.extension('a').note, isNull);
    });

    test('updated by a pass, with the person looking on', () {
      HubFacts pass({required bool done}) => HubFacts(
        pass: HubPass(
          run: HubPassRun(
            asker: HubAsker.app,
            items: {idOf('c'): HubPassItem(version: '2', done: done)},
          ),
        ),
      );
      ShelfView offered({String version = '1'}) => _hub(
        installed: [
          installedOf('b', from: 'r'),
          installedOf(
            'c',
            from: 'r',
            version: version,
            offered: version == '1' ? '2' : null,
          ),
          installedOf('d', from: 'r'),
        ],
      );
      expect(steps.step(offered()).extension('c').note, const HubNewer('2'));
      expect(
        steps.step(offered(), facts: pass(done: false)).extension('c').note,
        const HubWorking(HubAction.update, version: '2'),
      );
      const updated = HubSaid(HubDone.updated, version: '2');
      expect(
        steps.step(offered(), facts: pass(done: true)).extension('c').note,
        updated,
        reason: 'the shelf still reads',
      );
      expect(steps.step(offered(version: '2')).extension('c').note, updated);
      expect(steps.rows.names(_installed), ['b', 'c', 'd']);
    });

    test('a list that offers another version is no update', () {
      final rows = steps.step(
        _hub(
          installed: [
            installedOf('b', from: 'r', listed: '7'),
            installedOf('c', from: 'r'),
            installedOf('d', from: 'r'),
          ],
        ),
      );
      expect(rows.extension('b').note, isNull);
      expect(rows.extension('b').version, '1');
    });

    test("a person's update, and a pass's after it", () {
      HubFacts done(String version) =>
          _work('c', HubWorkDone(action: HubAction.update, version: version));
      ShelfView at(String version) => _hub(
        installed: [
          installedOf('b', from: 'r'),
          installedOf('c', from: 'r', version: version),
          installedOf('d', from: 'r'),
        ],
      );
      HubNote? note() => steps.rows.extension('c').note;
      steps.step(at('1'), facts: done('2'));
      expect(note(), const HubSaid(HubDone.updated, version: '2'));
      steps.step(at('2'), facts: done('2'));
      expect(note(), const HubSaid(HubDone.updated, version: '2'));
      steps.step(at('3'), facts: done('2'));
      expect(note(), const HubSaid(HubDone.updated, version: '3'));
    });

    test('work that the shelf shows already leaves the next change its own '
        'words', () {
      ShelfView at(String version) => _hub(
        installed: _and([installedOf('x', from: 'r', version: version)]),
      );
      final done = _work(
        'x',
        const HubWorkDone(action: HubAction.install, version: '2'),
      );
      steps
        ..step(at('2'), facts: done)
        ..step(at('3'), facts: done);
      expect(
        steps.rows.extension('x').note,
        const HubSaid(HubDone.updated, version: '3'),
      );
    });

    test('a copy taken from another repository is installed, not updated', () {
      final swapped = steps.step(
        _hub(
          installed: [
            installedOf('b', from: 'r'),
            installedOf('c', from: 's', version: '9'),
            installedOf('d', from: 'r'),
          ],
          more: [repositoryOf('s')],
        ),
      );
      expect(swapped.extension('c').note, const HubSaid(HubDone.installed));
    });

    test('switched off, and on again', () {
      ShelfView at({required bool on}) => _hub(
        installed: [
          installedOf('b', from: 'r', enabled: on),
          installedOf('c', from: 'r'),
          installedOf('d', from: 'r'),
        ],
      );
      final off = steps.step(at(on: false));
      expect(off.extension('b').note, const HubOff());
      expect(off.names(_installed), ['b', 'c', 'd']);
      expect(steps.step(at(on: true)).extension('b').note, isNull);
    });

    test('its settings saved: it says so for the visit, beside its gear', () {
      final saved = HubFacts(
        work: {idOf('b'): const HubWorkDone(action: HubAction.save)},
        settings: {idOf('b'): true},
      );
      final row = steps.step(_hub(), facts: saved).extension('b');
      expect(row.note, const HubSaid(HubDone.saved));
      expect(row.control, const HubSettings());
      expect(row.isFaded, isFalse);
      expect(steps.rows.extension('c').note, isNull);
      final next = steps.step(_hub(), facts: saved, visitEnds: true);
      expect(next.extension('b').note, isNull);
    });

    test('switched off after it was updated: "Off", for that came last', () {
      ShelfInstalled b({bool on = true}) =>
          installedOf('b', from: 'r', version: '2', enabled: on);
      steps
        ..step(_hub(installed: [b()]))
        ..step(_hub(installed: [b(on: false)]));
      expect(steps.rows.extension('b').note, const HubOff());
    });

    test('removed: it stays, says so, and is what it was', () {
      final done = _work('c', const HubWorkDone(action: HubAction.remove));
      final before = steps.step(_hub(), facts: done).extension('c');
      expect(before.note, const HubSaid(HubDone.removed));

      final left = _hub(
        installed: [
          installedOf('b', from: 'r'),
          installedOf('d', from: 'r'),
        ],
      );
      final after = steps.step(left, facts: done);
      expect(after.names(_installed), ['b', 'c', 'd']);
      final row = after.extension('c');
      expect(row.note, const HubSaid(HubDone.removed));
      expect((row.isFaded, row.installed, row.version), (true, null, '1'));
      expect(row.source?.name.shown, 'r');
      expect(row.control, const HubNoControl());
      expect(steps.page!.there, 2, reason: 'now');
      expect(steps.step(left, facts: done).sections, same(after.sections));

      expect(steps.step(left, visitEnds: true).names(_installed), ['b', 'd']);
    });

    test('the only one, removed: nothing is counted, and its row alone stands '
        'there until the visit ends', () {
      final one = InstalledSteps()
        ..step(_hub(installed: [installedOf('b', from: 'r')]));
      final left = _hub(installed: const []);
      final after = one.step(left);
      expect(after.names(_installed), ['b']);
      expect((one.page!.there, one.page!.isGone), (0, false));

      expect(one.step(left, visitEnds: true).sections, isEmpty);
      expect(one.page!.isGone, isTrue);
    });

    test('removed, and installed again in its place', () {
      final left = _hub(
        installed: [
          installedOf('b', from: 'r'),
          installedOf('d', from: 'r'),
        ],
      );
      steps.step(left);
      final again = steps.step(_hub());
      expect(again.names(_installed), ['b', 'c', 'd']);
      expect(again.extension('c').note, const HubSaid(HubDone.installed));
    });

    test(
      'one that was repaired says no more that its files are missing, though '
      'the shelf still does',
      () {
        final broken = _hub(
          installed: [
            installedOf(
              'b',
              from: 'r',
              filesMissing: true,
              failure: failureOf(
                ExtensionFailureKinds.install,
                CatalogFaultCode.filesMissing,
              ),
            ),
          ],
        );
        expect(steps.step(broken).extension('b').note, isA<HubFailed>());
        final done = steps.step(
          broken,
          facts: _work('b', const HubWorkDone(action: HubAction.install)),
        );
        expect(done.extension('b').note, const HubSaid(HubDone.installed));
      },
    );
  });

  // What the extensions of a removed repository leave behind (plan 6C, 6C-14).
  group('a removed repository whose extensions left settings', () {
    late HubSteps steps;
    HubFacts leaves(Map<String, Set<String>> left) => HubFacts(
      left: {
        for (final MapEntry(key: name, value: of) in left.entries)
          tokenOf(name): HubLeft(
            name: HubName.of(repositoryOf(name)),
            of: {for (final id in of) idOf(id)},
          ),
      },
    );
    final all = [
      for (final name in ['s', 't', 'u']) repositoryOf(name),
    ];
    final others = [
      for (final name in ['s', 't', 'u']) tokenOf(name),
    ];
    setUp(() => steps = HubSteps()..step(_hub(more: all)));

    test('says so where it stands, and counts none that is installed '
        'again', () {
      final facts = leaves({
        's': {'x', 'y'},
      });
      final shelf = _hub(more: [all[1], all[2]]);
      final rows = steps.step(shelf, facts: facts);
      expect(rows.keys(_more), others);
      final gone = rows.repository('s');
      expect((gone.state, gone.left), (HubListState.removed, 2));
      expect(rows.section(_more)!.count, 2, reason: 'there now');
      expect(steps.step(shelf, facts: facts).sections, same(rows.sections));

      final again = steps.step(
        _hub(
          installed: _and([installedOf('y', from: 't')]),
          more: [all[1], all[2]],
        ),
        facts: facts,
      );
      expect(again.repository('s').left, 1);
      final deleted = steps.step(shelf, facts: leaves({'s': {}}));
      expect(deleted.repository('s').left, 0);
      expect(deleted.keys(_more), others);
    });

    test('stands there in the next visit too, until nothing is left', () {
      final facts = leaves({
        's': {'x'},
        't': {'y'},
      });
      final shelf = _hub(more: [all[2]]);
      final rows = steps.step(shelf, facts: facts, visitEnds: true);
      expect(rows.keys(_more), others);
      expect(rows.repository('t').name.shown, 't');
      expect(
        steps
            .step(shelf, facts: leaves({'s': {}}), visitEnds: true)
            .keys(_more),
        [tokenOf('u')],
      );
    });

    test('is one again once it is added, and is in no search', () {
      final facts = leaves({
        's': {'x'},
      });
      final there = steps.step(_hub(more: all), facts: facts, visitEnds: true);
      expect(there.repository('s').state, isNot(HubListState.removed));
      expect(there.repository('s').left, 0);
      expect(there.keys(_more), others);
      final found = steps.step(
        _hub(more: [all[1], all[2]]),
        facts: facts,
        found: HubFound(
          query: 'b',
          installed: [idOf('b')],
          listed: const [],
          repositories: const [],
        ),
      );
      expect(found.keys(_more), isEmpty);
    });
  });

  group('what comes in the meantime', () {
    test('a list that brings something new moves nothing: its repository says '
        'it', () {
      final hub = HubSteps()..step(_hub(more: [repositoryOf('s')]));
      final rows = hub.step(
        _hub(
          items: [
            for (final id in ['b', 'c', 'd']) itemOf(id),
            itemOf('a', isNew: true),
            itemOf('n', isNew: true),
          ],
          more: [repositoryOf('s')],
        ),
      );
      expect(rows.repository('r').fresh, 2);
      expect(rows.keys(_inUse), [tokenOf('r')]);
      expect(rows.keys(_more), [tokenOf('s')]);
    });

    test('a repository that goes stands as removed, with nothing to press', () {
      final hub = HubSteps()
        ..step(
          _hub(
            more: [
              repositoryOf('s', items: [itemOf('y')]),
            ],
          ),
        );
      final rows = hub.step(_hub());
      final gone = rows.repository('s');
      expect((gone.state, gone.isFaded), (HubListState.removed, true));
      expect(gone.name.shown, 's');
      expect(gone.control, const HubNoControl());
      expect(hub.step(_hub()).sections, same(rows.sections));
      expect(
        hub.step(_hub(more: [repositoryOf('s')])).repository('s').state,
        HubListState.empty,
        reason: 'added again, in its place',
      );
    });

    test('how many are installed changes at once, and how many of them wait '
        'for the person', () {
      final hub = HubSteps()..step(_hub(installed: const []));
      expect((hub.rows!.installed, hub.rows!.waiting), (0, 0));
      final rows = hub.step(
        _hub(
          installed: [
            installedOf('b', from: 'r'),
            installedOf(
              'c',
              from: 'r',
              failure: failureOf(
                ExtensionFailureKinds.update,
                CatalogFaultCode.serverError,
                attempts: 2,
              ),
            ),
          ],
        ),
      );
      expect((rows.installed, rows.waiting), (2, 1));
    });

    test(
      'one that fails for good moves to the top with the next visit only',
      () {
        ShelfView failing() => _hub(
          installed: [
            installedOf('b', from: 'r'),
            installedOf('c', from: 'r'),
            installedOf(
              'd',
              from: 'r',
              failure: failureOf(
                ExtensionFailureKinds.update,
                CatalogFaultCode.serverError,
                attempts: 2,
              ),
            ),
          ],
        );
        expect(steps.step(failing()).names(_installed), ['b', 'c', 'd']);
        expect(steps.step(failing(), visitEnds: true).names(_installed), [
          'd',
          'b',
          'c',
        ]);
      },
    );
  });

  group('when a check ends', () {
    HubPassResult result({
      HubAsker asker = HubAsker.person,
      bool stopped = false,
      int minute = 0,
    }) => HubPassResult(
      asker: asker,
      at: _at.add(Duration(minutes: minute)),
      stopped: stopped,
    );
    const running = HubPass(run: HubPassRun(asker: HubAsker.person));

    bool ends(HubPass now, {bool atTop = true, HubPass before = running}) =>
        hubVisitEnds(before: before, now: now, atTop: atTop);

    test("a person's ends the visit at the top, and not further down", () {
      final over = HubPass(last: result());
      expect(ends(over), isTrue);
      expect(ends(over, atTop: false), isFalse);
      expect(ends(over, before: over), isFalse, reason: 'told before');
      expect(
        ends(HubPass(last: result(minute: 1)), before: over),
        isTrue,
        reason: 'the next one',
      );
    });

    test('no other pass does, nor one that was given up, nor its steps', () {
      expect(ends(HubPass(last: result(asker: HubAsker.app))), isFalse);
      expect(ends(HubPass(last: result(stopped: true))), isFalse);
      expect(ends(running), isFalse);
    });
  });

  group('a step of a pass', () {
    const count = 1200;

    /// Built anew at every call, as the shelf builds its rows: nothing in it is
    /// the same object twice.
    ShelfView big({int? updated}) => shelfOf(
      installed: [
        for (var i = 0; i < count; i++)
          installedOf(
            'x${'$i'.padLeft(4, '0')}',
            from: 'r${i % 40}',
            version: i == updated ? '2' : '1',
            authors: ['Mira', 'Tove'],
          ),
      ],
      repositories: [
        for (var r = 0; r < 40; r++)
          repositoryOf(
            'r$r',
            checkedAt: _at,
            items: [
              for (var i = r; i < count; i += 40)
                itemOf('x${'$i'.padLeft(4, '0')}'),
            ],
          ),
      ],
    );
    HubFacts pass({int checked = 0, bool done = false}) => HubFacts(
      pass: HubPass(
        run: HubPassRun(
          asker: HubAsker.app,
          checked: checked,
          total: 40,
          items: {
            if (checked > 1)
              idOf('x0700'): HubPassItem(version: '2', done: done),
          },
        ),
      ),
    );

    int changed(HubRows before, HubRows after) {
      final (a, b) = (
        before.section(_installed)!.rows,
        after.section(_installed)!.rows,
      );
      expect(b, hasLength(count));
      return [
        for (var i = 0; i < count; i++)
          if (!identical(a[i], b[i])) i,
      ].length;
    }

    test('makes one row anew, and leaves every other the same object', () {
      final steps = InstalledSteps();
      final first = steps.step(big(), facts: pass());
      // Another repository was checked: nothing but the status line.
      final checked = steps.step(big(), facts: pass(checked: 1));
      expect(checked.sections, same(first.sections));

      final updating = steps.step(big(), facts: pass(checked: 2));
      expect(changed(checked, updating), 1);
      expect(updating.extension('x0700').control, const HubBusy());

      final updated = steps.step(
        big(updated: 700),
        facts: pass(checked: 2, done: true),
      );
      expect(changed(updating, updated), 1);
      expect(
        updated.extension('x0700').note,
        const HubSaid(HubDone.updated, version: '2'),
      );
      expect(
        steps.step(big(updated: 700), facts: pass(checked: 3, done: true)),
        updated,
      );
    });

    test('leaves the hub as it was', () {
      final hub = HubSteps();
      final first = hub.step(big(), facts: pass());
      expect(first.section(_inUse)!.rows, hasLength(40));
      final updating = hub.step(big(), facts: pass(checked: 2));
      expect(updating.sections, same(first.sections));
      final updated = hub.step(
        big(updated: 700),
        facts: pass(checked: 2, done: true),
      );
      expect(updated.sections, same(first.sections));
    });

    test('is quick, and so are the first rows', () {
      final shelves = [for (var i = 0; i < 12; i++) big()];
      final facts = [
        for (var i = 0; i < 12; i++) pass(checked: i, done: i.isEven),
      ];
      var (first, step) = (
        const Duration(seconds: 1),
        const Duration(seconds: 1),
      );
      for (var round = 0; round < 12; round++) {
        // The hub, and the page of all that is installed with it.
        final (hub, installed) = (HubSteps(), InstalledSteps());
        void go(int i) {
          hub.step(shelves[i], facts: facts[i]);
          installed.step(shelves[i], facts: facts[i]);
        }

        final begun = threadTime(() => go(0));
        if (begun < first) first = begun;
        for (var i = 1; i < 12; i++) {
          final next = threadTime(() => go(i));
          if (next < step) step = next;
        }
      }
      printOnFailure('first $first, step $step');
      expect(first, lessThan(const Duration(milliseconds: 8)));
      expect(step, lessThan(const Duration(milliseconds: 4)));
    });
  });
}
