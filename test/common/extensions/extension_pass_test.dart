// Plan 6C-3 (R6, R10 and R14): who goes first of a person's check, a page's
// reading of the lists nobody has read, and the app's own background pass;
// what a page is told of them; and what a close ends. How each system's own
// catalog does its part is packages/sky_extensions/test/catalog's.
//
// The catalogs are fakes whose lists the test holds and lets go, so each order
// is forced, never waited for: pumpEventQueue only lets happen what is decided
// already. Every address is synthetic.
import 'dart:async';

import 'package:clock/clock.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderContainer;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_extensions/sky_extensions.dart';
import 'package:skystream/common/diagnostics/diagnostics_providers.dart'
    show safeStartDecisionProvider;
import 'package:skystream/common/extensions/catalog_providers.dart'
    show extensionCatalogsProvider;
import 'package:skystream/common/extensions/extension_pass.dart';
import 'package:skystream/common/extensions/extension_providers.dart'
    show extensionLogProvider;
import 'package:skystream/common/extensions/extension_updates.dart';

const _sky = ExtensionSystem.skystream;
const _cs = ExtensionSystem.cloudstream;
const _nuvio = ExtensionSystem.nuvio;
const _stremio = ExtensionSystem.stremio;

/// One system's catalog, over two repositories, `a` and `b`, unless the test
/// gives others. Its pass fetches the lists that its reach covers, one after
/// another, each after the pass's `beforeStep`, and notes each in [journal].
/// A list answers at once, unless the test [hold]s it.
final class _Catalog extends Fake implements ExtensionCatalog, CatalogUpkeep {
  _Catalog(this.system, this.journal);

  @override
  final ExtensionSystem system;

  /// What all catalogs of a test did, in order.
  final List<String> journal;

  /// Its repositories, by their stored address, in the person's order.
  List<String> lists = ['a', 'b'];

  /// Those of [lists] nobody has read yet.
  Set<String> unread = {};

  /// Those whose fetch fails.
  Set<String> failing = {};

  /// What each brings to a new version, once.
  final brings = <String, List<String>>{};

  /// How often the row of each has changed, but for its checks.
  final changes = <String, int>{};

  /// The passes given, in order.
  final passes = <CatalogPass>[];

  /// What a pass does more once a list has answered.
  void Function(CatalogPass pass, String list)? onList;

  /// What a check of each changes in it, once.
  final listChanges = <String, CatalogListChange>{};

  /// What it does without a network once a day, when set.
  Future<void> Function(bool Function() stop)? work;

  final _held = <String, Completer<void>>{};

  /// Holds the next fetch of [list] back until the answer completes, or its
  /// pass is cancelled.
  Completer<void> hold(String list) => _held[list] = Completer<void>();

  @override
  Future<void> upkeep({required bool Function() stop}) async =>
      await work?.call(stop);

  @override
  Future<CatalogSystemReport> update(CatalogPass pass) async {
    passes.add(pass);
    final reach = pass.reach;
    final failures = <CatalogError>[];
    final updated = <String>[];
    final changed = <CatalogListChange>[];
    var checked = 0;
    CatalogSystemReport report({bool stopped = false}) => CatalogSystemReport(
      system: system,
      updated: List.of(updated),
      changes: List.of(changed),
      failures: List.of(failures),
      checked: checked,
      unreached: failures.length,
      stopped: stopped,
    );
    final all = [
      for (final list in lists)
        if (reach is! CatalogReachOne || reach.url == list) list,
    ];
    List<String> left() => reach is CatalogReachUnread
        ? reach.leftOf({
            for (final list in lists)
              if (unread.contains(list)) list: changes[list],
          })
        : all.sublist(checked);
    pass.onStep?.call(CatalogChecked(0, left().length));
    for (;;) {
      final list = reach is CatalogReachUnread
          ? reach.next(left())
          : left().firstOrNull;
      if (list == null) return report();
      if (!await pass.beforeStep()) return report(stopped: true);
      journal.add('${system.name} $list');
      if (_held.remove(list) case final held?) {
        await Future.any([held.future, pass.scope.whenCancelled]);
      }
      if (pass.scope.isCancelled) {
        journal.add('${system.name} $list given up');
        return report(stopped: true);
      }
      checked++;
      if (failing.contains(list)) {
        failures.add(
          CatalogUnreachable(system: system, subject: '${system.name}:h.test'),
        );
      } else {
        unread.remove(list);
        updated.addAll(brings.remove(list) ?? const []);
        if (listChanges.remove(list) case final change?) changed.add(change);
      }
      if (reach is CatalogReachUnread) reach.triedOne(list);
      onList?.call(pass, list);
      pass.onStep?.call(CatalogChecked(checked, checked + left().length));
    }
  }
}

/// An idle run: the app is idle, unless it [holds], until [goOn].
final class _Idle implements IdleContext {
  _Idle({this.holds = false});

  bool holds;
  final _idle = Completer<void>();

  /// The app is idle again.
  void goOn() {
    holds = false;
    _idle.complete();
  }

  @override
  bool get shouldYield => holds;

  @override
  bool isCancelled = false;

  @override
  Future<void> yieldNow() => holds ? _idle.future : Future<void>.value();
}

/// The four systems' catalogs in pass order, and the passes over them. The
/// catalog of [missing], when it is given, isn't there.
final class _Rig {
  _Rig({bool skipExtensions = false, ExtensionSystem? missing}) {
    updates = ExtensionUpdates(
      catalogs: [
        for (final catalog in catalogs)
          if (catalog.system != missing) catalog,
      ],
      skipExtensions: skipExtensions,
      log: (line, {warning = false}) {
        if (logError case final error?) {
          logError = null;
          throw error;
        }
        log.add(line);
      },
    );
    addTearDown(updates.close);
  }

  final journal = <String>[];
  final log = <String>[];

  /// What the log throws at its next line, once, when set.
  Object? logError;
  late final catalogs = [
    for (final system in const [_sky, _cs, _nuvio, _stremio])
      _Catalog(system, journal),
  ];
  late final ExtensionUpdates updates;

  _Catalog of(ExtensionSystem system) =>
      catalogs.singleWhere((catalog) => catalog.system == system);

  /// The background pass; the person uses the app the whole time when it is
  /// [busy].
  Future<CatalogUpdateReport?> background({bool busy = false}) =>
      updates.runInBackground(_Idle(holds: busy));

  /// What runs or waits for [system].
  ExtensionPassRun? run(ExtensionSystem system) => updates.stateOf(system).run;

  /// What the journal has gained since the last call.
  List<String> did() {
    final did = List.of(journal);
    journal.clear();
    return did;
  }
}

/// The system and the stop of each of [report]'s parts.
List<(ExtensionSystem, bool)> _parts(CatalogUpdateReport report) => [
  for (final system in report.systems) (system.system, system.stopped),
];

void main() {
  group(
    'a check pressed while the background pass runs takes over at once',
    () {
      test('at the same system: only that one is done for the day', () async {
        final rig = _Rig();
        rig.of(_sky).hold('b');
        final background = rig.background();
        await pumpEventQueue();
        expect(rig.did(), ['skystream a', 'skystream b']);

        final report = await rig.updates.checkForUpdates(_sky);
        expect(report.stopped, isFalse);
        expect(report.checked, 2);
        expect(rig.did(), [
          'skystream b given up',
          'skystream a',
          'skystream b',
        ]);
        expect(_parts((await background)!), [(_sky, true)]);

        // What the pass didn't reach stays due, and that alone.
        await rig.background();
        expect(rig.did(), [
          'cloudstream a',
          'cloudstream b',
          'nuvio a',
          'nuvio b',
          'stremio a',
          'stremio b',
        ]);
        expect(await rig.background(), isNull, reason: 'nothing is due');
      });

      test('at another system: the one it was at stays due with those behind '
          'it', () async {
        final rig = _Rig();
        rig.of(_cs).hold('a');
        final background = rig.background();
        await pumpEventQueue();
        expect(rig.did(), ['skystream a', 'skystream b', 'cloudstream a']);

        await rig.updates.checkForUpdates(_stremio);
        expect(rig.did(), ['cloudstream a given up', 'stremio a', 'stremio b']);
        expect(_parts((await background)!), [(_sky, false), (_cs, true)]);

        await rig.background();
        expect(rig.did(), [
          'cloudstream a',
          'cloudstream b',
          'nuvio a',
          'nuvio b',
        ]);
      });

      test(
        'while it waits for the app to be idle, which it never is',
        () async {
          final rig = _Rig();
          final background = rig.background(busy: true);
          await pumpEventQueue();
          expect(rig.did(), isEmpty);
          expect(rig.run(_sky)!.kind, ExtensionPassKind.background);

          await rig.updates.checkForUpdates(_cs);
          expect(rig.did(), ['cloudstream a', 'cloudstream b']);
          expect(_parts((await background)!), [(_sky, true)]);

          await rig.background();
          expect(rig.did(), [
            'skystream a',
            'skystream b',
            'nuvio a',
            'nuvio b',
            'stremio a',
            'stremio b',
          ]);
        },
      );

      test(
        'and no background pass begins while a check waits or runs',
        () async {
          final rig = _Rig();
          final held = rig.of(_nuvio).hold('a');
          final check = rig.updates.checkForUpdates(_nuvio);
          expect(await rig.background(), isNull);
          await pumpEventQueue();
          expect(await rig.background(), isNull);
          held.complete();
          await check;
          expect(rig.did(), ['nuvio a', 'nuvio b']);
        },
      );
    },
  );

  group('two checks', () {
    test('two hubs pressed one after the other: the second is checking from '
        'the press on, and has its turn once the first is done', () async {
      final rig = _Rig();
      final held = rig.of(_sky).hold('b');
      final first = rig.updates.checkForUpdates(_sky);
      final second = rig.updates.checkForUpdates(_cs);
      // Told in the press itself, not once something has answered.
      expect(rig.updates.stateOf(_cs).checking, isTrue);
      expect(rig.run(_cs)!.waiting, isTrue);

      await pumpEventQueue();
      expect(rig.did(), ['skystream a', 'skystream b']);
      expect(rig.run(_sky)!.waiting, isFalse);
      expect(rig.updates.stateOf(_cs).checking, isTrue);
      expect(rig.run(_cs)!.waiting, isTrue);
      expect(rig.updates.stateOf(_nuvio).checking, isFalse);

      held.complete();
      expect((await first).stopped, isFalse, reason: 'nobody took over');
      expect((await second).system, _cs);
      expect(rig.did(), ['cloudstream a', 'cloudstream b']);
      expect(rig.updates.stateOf(_cs).checking, isFalse);
    });

    test('the same system twice is one check, whose report both get, while it '
        'waits and while it runs', () async {
      final rig = _Rig();
      final (sky, cs) = (rig.of(_sky).hold('a'), rig.of(_cs).hold('a'));
      final first = rig.updates.checkForUpdates(_sky);
      final waiting = rig.updates.checkForUpdates(_cs);
      final joined = rig.updates.checkForUpdates(_cs);
      sky.complete();
      await first;
      await pumpEventQueue();
      final late = rig.updates.checkForUpdates(_cs);
      cs.complete();
      final report = await waiting;
      expect(await joined, same(report));
      expect(await late, same(report));
      expect(rig.of(_cs).passes, hasLength(1));
      // Once it is over, a press is a new check.
      expect(await rig.updates.checkForUpdates(_cs), isNot(same(report)));
      expect(rig.of(_cs).passes, hasLength(2));
    });

    test("a repository's check while its whole system is checked is that "
        'check', () async {
      final rig = _Rig();
      final held = rig.of(_cs).hold('a');
      final whole = rig.updates.checkForUpdates(_cs);
      await pumpEventQueue();
      final one = rig.updates.checkForUpdates(_cs, only: 'b');
      held.complete();
      expect(await one, same(await whole));
      expect(rig.did(), ['cloudstream a', 'cloudstream b']);
    });

    test("one repository's check that waits grows to the whole system when "
        'that is asked for; one that runs is followed by it', () async {
      final rig = _Rig();
      final held = rig.of(_sky).hold('a');
      final before = rig.updates.checkForUpdates(_sky);
      final one = rig.updates.checkForUpdates(_cs, only: 'b');
      final whole = rig.updates.checkForUpdates(_cs);
      held.complete();
      await before;
      expect(await one, same(await whole));
      expect(rig.did(), [
        'skystream a',
        'skystream b',
        'cloudstream a',
        'cloudstream b',
      ]);

      final slow = rig.of(_cs).hold('b');
      final running = rig.updates.checkForUpdates(_cs, only: 'b');
      await pumpEventQueue();
      final after = rig.updates.checkForUpdates(_cs);
      slow.complete();
      expect((await running).checked, 1);
      expect((await after).checked, 2);
      expect(rig.did(), ['cloudstream b', 'cloudstream a', 'cloudstream b']);
    });

    test(
      "one that nobody asked for asks nobody, and is the app's own",
      () async {
        final rig = _Rig();
        final held = rig.of(_sky).hold('a');
        final own = rig.updates.checkForUpdates(_sky, byPerson: false);
        await pumpEventQueue();
        final pass = rig.of(_sky).passes.single;
        expect(pass.priority, CallPriority.background);
        expect(pass.retryFailed, isFalse);
        expect(rig.run(_sky)!.kind, ExtensionPassKind.background);
        expect(rig.updates.stateOf(_sky).checking, isFalse);
        held.complete();
        expect((await own).checked, 2);
        expect(
          rig.updates.stateOf(_sky).last!.kind,
          ExtensionPassKind.background,
        );
      },
    );

    test("a person's press makes it theirs: it starts again as they wait, and "
        'both hear all that it brought', () async {
      final rig = _Rig();
      final sky = rig.of(_sky)
        ..lists = ['a', 'b', 'c']
        ..failing = {'a'}
        ..brings.addAll({
          'b': ['Alpha'],
          'c': ['Beta'],
        });
      final held = sky.hold('c');
      final own = rig.updates.checkForUpdates(_sky, byPerson: false);
      await pumpEventQueue();
      expect(rig.did(), ['skystream a', 'skystream b', 'skystream c']);

      final pressed = rig.updates.checkForUpdates(_sky);
      expect(rig.updates.stateOf(_sky).checking, isTrue);
      sky.failing = {};
      await pumpEventQueue();
      held.complete();
      final report = await pressed;
      expect(await own, same(report));
      expect(rig.did(), [
        'skystream c given up',
        'skystream a',
        'skystream b',
        'skystream c',
      ]);
      expect(sky.passes.last.priority, CallPriority.onScreen);
      expect(sky.passes.last.retryFailed, isTrue);
      expect((report.checked, report.stopped), (3, false));
      expect(report.failures, isEmpty);
      expect(report.updated, ['Alpha', 'Beta']);
      expect(rig.updates.stateOf(_sky).last!.kind, ExtensionPassKind.check);
    });

    test('and what its lists changed is one entry for each list', () async {
      ExtensionId id(String name) => ExtensionId(_nuvio, name);
      final rig = _Rig();
      final nuvio = rig.of(_nuvio)
        ..lists = ['a', 'b', 'c']
        ..listChanges.addAll({
          'a': CatalogListChange(
            url: 'a',
            updated: {id('one'): '2', id('left'): '2'},
            added: {id('new'), id('short')},
          ),
          'b': CatalogListChange(url: 'b', added: {id('short')}),
        });
      final held = nuvio.hold('c');
      final own = rig.updates.checkForUpdates(_nuvio, byPerson: false);
      await pumpEventQueue();
      final pressed = rig.updates.checkForUpdates(_nuvio);
      // The lists have moved on when it starts again.
      nuvio.listChanges.addAll({
        'a': CatalogListChange(
          url: 'a',
          updated: {id('one'): '3'},
          removed: {id('left'), id('short')},
        ),
        'b': CatalogListChange(url: 'b', removed: {id('short')}),
        'c': CatalogListChange(url: 'c', added: {id('late')}),
      });
      held.complete();
      await own;
      // What came and went again in `b` is no change.
      final [a, c] = (await pressed).changes;
      expect((a.url, c.url), ('a', 'c'));
      expect(a.updated, {id('one'): '3'});
      expect(a.added, {id('new')});
      expect(a.removed, {id('left')});
      expect(c.added, {id('late')});
    });

    test('one that still waits becomes theirs without starting twice, and '
        'theirs stays theirs', () async {
      final rig = _Rig();
      final held = rig.of(_sky).hold('a');
      final before = rig.updates.checkForUpdates(_sky);
      final own = rig.updates.checkForUpdates(_cs, byPerson: false);
      final pressed = rig.updates.checkForUpdates(_cs, only: 'b');
      final later = rig.updates.checkForUpdates(_cs, byPerson: false);
      held.complete();
      await before;
      expect(await own, same(await pressed));
      expect(await later, same(await pressed));
      final pass = rig.of(_cs).passes.single;
      expect(pass.priority, CallPriority.onScreen);
    });

    test("a person's goes before the app's own of another system: the one that "
        'runs gives way, starts again behind it, and reports all that it '
        'brought', () async {
      final rig = _Rig();
      final sky = rig.of(_sky)
        ..brings.addAll({
          'a': ['Alpha'],
          'b': ['Beta'],
        });
      sky.hold('b');
      final own = rig.updates.checkForUpdates(_sky, byPerson: false);
      final waits = rig.updates.checkForUpdates(_nuvio, byPerson: false);
      await pumpEventQueue();
      expect(rig.did(), ['skystream a', 'skystream b']);

      final pressed = rig.updates.checkForUpdates(_cs);
      expect((await pressed).stopped, isFalse);
      expect(rig.did(), [
        'skystream b given up',
        'cloudstream a',
        'cloudstream b',
      ]);
      final report = await own;
      expect((report.stopped, report.checked), (false, 2));
      expect(report.updated, ['Alpha', 'Beta']);
      expect(
        rig.updates.stateOf(_sky).last!.kind,
        ExtensionPassKind.background,
      );
      await waits;
      expect(rig.did(), ['skystream a', 'skystream b', 'nuvio a', 'nuvio b']);
    });

    test(
      "people's go in the order they were pressed, before what the app does "
      'by itself; an own one that a person asks for goes with them',
      () async {
        final rig = _Rig();
        rig.of(_sky).hold('a');
        final done = <ExtensionSystem>[];
        Future<void> check(ExtensionSystem system, {bool byPerson = true}) =>
            rig.updates
                .checkForUpdates(system, byPerson: byPerson)
                .then((_) => done.add(system));
        final all = [
          check(_sky, byPerson: false),
          check(_stremio, byPerson: false),
          check(_nuvio, byPerson: false),
        ];
        await pumpEventQueue();
        all.addAll([check(_cs), check(_nuvio), check(_sky)]);
        // The own check that a person asked for, and that ran, waits its turn.
        expect(rig.run(_sky)!.kind, ExtensionPassKind.check);
        await Future.wait(all);
        expect(done.toSet().toList(), [_cs, _nuvio, _sky, _stremio]);
        expect(rig.of(_sky).passes.last.priority, CallPriority.onScreen);
        expect(rig.of(_nuvio).passes, hasLength(1));
        expect(
          rig.of(_stremio).passes.single.priority,
          CallPriority.background,
        );
      },
    );

    test(
      'while an own one that gave way waits, nothing is under way for it',
      () async {
        final rig = _Rig();
        final sky = rig.of(_sky)..hold('b');
        CatalogItemStep step(String id, CatalogItemState state) =>
            CatalogItemStep(
              id: ExtensionId(_sky, id),
              name: id,
              version: '2',
              state: state,
            );
        final own = rig.updates.checkForUpdates(_sky, byPerson: false);
        await pumpEventQueue();
        sky.passes.single.onStep!
          ..call(step('alpha', CatalogItemState.updated))
          ..call(step('beta', CatalogItemState.updating));
        expect(rig.run(_sky)!.updating.single.id.id, 'beta');

        final held = rig.of(_cs).hold('a');
        final pressed = rig.updates.checkForUpdates(_cs);
        await pumpEventQueue();
        final waiting = rig.run(_sky)!;
        expect(waiting.waiting, isTrue);
        expect(waiting.updating, isEmpty);
        expect(waiting.items.single.id.id, 'alpha', reason: 'that is done');
        held.complete();
        await Future.wait([own, pressed]);
      },
    );

    test('one that gives way before it has begun runs once, behind', () async {
      final rig = _Rig();
      // The background pass is at its first step: it hears the stop there, and
      // has done nothing.
      final background = rig.background();
      final own = rig.updates.checkForUpdates(_sky, byPerson: false);
      final pressed = rig.updates.checkForUpdates(_cs);
      await Future.wait([own, pressed, background]);
      expect(rig.did(), [
        'cloudstream a',
        'cloudstream b',
        'skystream a',
        'skystream b',
      ]);
    });

    test('closed as one gives way, both end', () async {
      final rig = _Rig();
      rig.of(_sky).hold('a');
      final own = rig.updates.checkForUpdates(_sky, byPerson: false);
      await pumpEventQueue();
      final pressed = rig.updates.checkForUpdates(_cs);
      rig.updates.close();
      expect((await own).stopped, isTrue);
      expect((await pressed).stopped, isTrue);
      expect(rig.of(_cs).passes, isEmpty);
    });

    test('closed as it starts again, it ends', () async {
      final rig = _Rig();
      rig.of(_sky).hold('a');
      final own = rig.updates.checkForUpdates(_sky, byPerson: false);
      await pumpEventQueue();
      final pressed = rig.updates.checkForUpdates(_sky);
      rig.updates.close();
      expect((await own).stopped, isTrue);
      expect((await pressed).stopped, isTrue);
      expect(rig.of(_sky).passes, hasLength(1));
    });

    test('two repositories of one system are two checks, one after the '
        'other', () async {
      final rig = _Rig();
      final held = rig.of(_cs).hold('b');
      final first = rig.updates.checkForUpdates(_cs, only: 'b');
      final second = rig.updates.checkForUpdates(_cs, only: 'a');
      await pumpEventQueue();
      expect(rig.did(), ['cloudstream b']);
      expect(rig.run(_cs)!.only, 'b', reason: 'the one that runs is told');
      held.complete();
      expect((await first).checked, 1);
      expect((await second).checked, 1);
      expect(rig.did(), ['cloudstream a']);
    });
  });

  group('a pass always ends', () {
    test('though the log throws: each is answered, and the next one has its '
        'turn', () async {
      final rig = _Rig()..logError = StateError('no room');
      final first = rig.updates.checkForUpdates(_sky);
      final second = rig.updates.checkForUpdates(_cs);
      final report = await first;
      expect(rig.logError, isNull, reason: 'it threw');
      expect(report.checked, 2);
      expect(report.failures, isEmpty);
      expect((await second).checked, 2);
      expect(rig.updates.stateOf(_sky).checking, isFalse);
      expect(
        await rig.updates.checkForUpdates(_sky),
        isNot(same(report)),
        reason: 'it is a check of its own',
      );

      rig.logError = StateError('no room');
      expect((await rig.background())!.completed, isTrue);
      rig
        ..logError = StateError('no room')
        ..of(_cs).unread = {'a'};
      expect((await rig.updates.readLists(_cs)).checked, 1);
      expect(rig.logError, isNull);
    });

    test("though its turn breaks: it fails by the error's type alone, its page "
        'is told, and the next one has its turn', () async {
      final rig = _Rig(missing: _sky);
      final told = <bool>[];
      rig.updates.listen(
        _sky,
        () => told.add(rig.updates.stateOf(_sky).run != null),
      );
      final broken = [
        rig.updates.checkForUpdates(_sky),
        rig.updates.readLists(_sky),
      ];
      final next = rig.updates.checkForUpdates(_cs);
      for (final report in await Future.wait(broken)) {
        expect(
          report.failures.single,
          isA<CatalogUnexpected>().having(
            (failure) => failure.message,
            'message',
            contains('StateError'),
          ),
        );
      }
      expect((await next).checked, 2);
      await pumpEventQueue();
      expect(told.last, isFalse);
      expect(
        rig.log,
        contains(startsWith('Extension updates: skystream failed')),
      );
      // It isn't joined later: a press is a new check.
      final again = await rig.updates.checkForUpdates(_sky);
      expect(again, isNot(same(await broken.first)));
    });
  });

  group('a reading of the lists nobody has read', () {
    test('takes the one asked for first, on any link, as a pass that nobody '
        'is asked about and that retries nothing', () async {
      final rig = _Rig();
      final cs = rig.of(_cs)
        ..lists = ['a', 'b', 'c', 'd']
        ..unread = {'a', 'b', 'd'};
      final report = await rig.updates.readLists(_cs, first: 'd');
      expect(rig.did(), ['cloudstream d', 'cloudstream a', 'cloudstream b']);
      expect((report.checked, report.stopped), (3, false));
      final pass = cs.passes.single;
      expect(pass.reach, isA<CatalogReachUnread>());
      expect(
        (pass.priority, pass.retryFailed),
        (CallPriority.background, false),
      );
      // It is no check: the system's day hasn't begun.
      await rig.background();
      expect(rig.did(), contains('cloudstream c'));
    });

    test('one asked for meanwhile is next: the list being fetched is given up '
        'for it, and comes again', () async {
      final rig = _Rig();
      rig.of(_cs)
        ..lists = ['a', 'b', 'c']
        ..unread = {'a', 'b', 'c'}
        ..hold('a');
      final reading = rig.updates.readLists(_cs);
      await pumpEventQueue();
      expect(rig.did(), ['cloudstream a']);

      final again = rig.updates.readLists(_cs, first: 'c');
      final report = await reading;
      expect(await again, same(report), reason: 'it is the same reading');
      expect(rig.did(), [
        'cloudstream a given up',
        'cloudstream c',
        'cloudstream a',
        'cloudstream b',
      ]);
      expect((report.checked, report.stopped), (3, false));
    });

    test(
      'asked for the list it is fetching, or for none, it goes on',
      () async {
        final rig = _Rig();
        rig.of(_cs).unread = {'a', 'b'};
        final held = rig.of(_cs).hold('a');
        final reading = rig.updates.readLists(_cs);
        await pumpEventQueue();
        unawaited(rig.updates.readLists(_cs, first: 'a'));
        unawaited(rig.updates.readLists(_cs));
        held.complete();
        await reading;
        expect(rig.did(), ['cloudstream a', 'cloudstream b']);
      },
    );

    test('one that fails is no matter to the next, and is tried once a '
        'reading', () async {
      final rig = _Rig();
      rig.of(_cs)
        ..unread = {'a', 'b'}
        ..failing = {'a'};
      final report = await rig.updates.readLists(_cs);
      expect(rig.did(), ['cloudstream a', 'cloudstream b']);
      expect((report.checked, report.unreached), (2, 1));
      expect(report.failures.single.kind, 'unreachable');

      await rig.updates.readLists(_cs);
      expect(rig.did(), ['cloudstream a'], reason: 'the page opened again');
    });

    test('gives way to a check, and goes on after it', () async {
      final rig = _Rig();
      rig.of(_cs)
        ..unread = {'a', 'b'}
        ..hold('b');
      final reading = rig.updates.readLists(_cs);
      await pumpEventQueue();
      expect(rig.did(), ['cloudstream a', 'cloudstream b']);

      await rig.updates.checkForUpdates(_sky);
      expect(rig.did().take(3), [
        'cloudstream b given up',
        'skystream a',
        'skystream b',
      ]);
      final report = await reading;
      expect(rig.of(_cs).unread, isEmpty);
      expect(
        (report.checked, report.stopped),
        (2, false),
        reason: 'it tells of both of its turns',
      );
      expect(rig.of(_cs).passes, hasLength(2));
    });

    test("ends with a check of its own system, which reads every list, and "
        "gets that one's report", () async {
      final rig = _Rig();
      rig.of(_cs)
        ..unread = {'a', 'b'}
        ..hold('a');
      final reading = rig.updates.readLists(_cs);
      await pumpEventQueue();
      final check = rig.updates.checkForUpdates(_cs);
      expect(await reading, same(await check));
      expect(rig.did(), [
        'cloudstream a',
        'cloudstream a given up',
        'cloudstream a',
        'cloudstream b',
      ]);
    });

    test("goes on after a check of one of its system's repositories", () async {
      final rig = _Rig();
      rig.of(_cs)
        ..unread = {'a', 'b'}
        ..hold('a');
      final reading = rig.updates.readLists(_cs);
      await pumpEventQueue();
      await rig.updates.checkForUpdates(_cs, only: 'b');
      expect(
        (await reading).checked,
        1,
        reason: 'the check has read the other',
      );
      expect(rig.did(), [
        'cloudstream a',
        'cloudstream a given up',
        'cloudstream b',
        'cloudstream a',
      ]);
    });

    test('stops the background pass once there is a list to fetch, and '
        'leaves it alone when there is none', () async {
      final rig = _Rig();
      final held = rig.of(_sky).hold('a');
      final background = rig.background();
      await pumpEventQueue();
      final nothing = await rig.updates.readLists(_cs);
      expect((nothing.checked, nothing.stopped), (0, false));
      expect(rig.did(), ['skystream a']);
      held.complete();
      expect((await background)!.completed, isTrue);
      rig.did();

      final other = _Rig();
      other.of(_sky).hold('a');
      other.of(_nuvio).unread = {'b'};
      final stopped = other.background();
      await pumpEventQueue();
      await other.updates.readLists(_nuvio);
      expect(other.did(), ['skystream a', 'skystream a given up', 'nuvio b']);
      expect(_parts((await stopped)!), [(_sky, true)]);
    });

    test('of the page opened last comes first', () async {
      final rig = _Rig();
      rig.of(_cs)
        ..unread = {'a', 'b'}
        ..hold('a');
      rig.of(_nuvio).unread = {'a'};
      final first = rig.updates.readLists(_cs);
      await pumpEventQueue();
      final second = rig.updates.readLists(_nuvio);
      await second;
      expect(rig.did().take(3), [
        'cloudstream a',
        'cloudstream a given up',
        'nuvio a',
      ]);
      expect((await first).checked, 2);
      expect(rig.of(_cs).unread, isEmpty);
    });
  });

  // As a page does that asks from its `build`: whatever it is told, it asks
  // again. One that never came to an end would hold the queue for good, so it
  // is cut off here.
  group('a page that asks for its lists at each change it is told of', () {
    /// How often such a page of [system] has asked since it was opened, for the
    /// list of [first] before the others, and how it is left.
    ({int Function() asked, void Function() leave}) open(
      _Rig rig,
      ExtensionSystem system, {
      String? first,
    }) {
      var asked = 0;
      void ask() {
        if (++asked > 50) return;
        unawaited(rig.updates.readLists(system, first: first));
      }

      final leave = rig.updates.listen(system, ask);
      ask();
      return (asked: () => asked, leave: leave);
    }

    for (final (what, first) in [
      ('for none before the others', null),
      ('for the one that fails', 'b'),
      ('for one that has been read', 'c'),
    ]) {
      test('$what comes to an end, though one fails each time: each is tried '
          'once', () async {
        final rig = _Rig();
        rig.of(_cs)
          ..lists = ['a', 'b', 'c']
          ..unread = {'a', 'b'}
          ..failing = {'b'};
        final page = open(rig, _cs, first: first);
        await pumpEventQueue();
        expect(page.asked(), inInclusiveRange(2, 10));
        expect(rig.did(), unorderedEquals(['cloudstream a', 'cloudstream b']));
        expect(rig.run(_cs), isNull);
      });
    }

    test('for one that failed before it was opened has it tried once more, and '
        'again when its row has changed', () async {
      final rig = _Rig();
      rig.of(_cs)
        ..unread = {'a', 'b'}
        ..failing = {'a'};
      final hub = open(rig, _cs);
      await pumpEventQueue();
      expect(rig.did(), ['cloudstream a', 'cloudstream b']);

      final page = open(rig, _cs, first: 'a');
      await pumpEventQueue();
      expect(rig.did(), ['cloudstream a']);
      page.leave();
      open(rig, _cs, first: 'a').leave();
      await pumpEventQueue();
      expect(rig.did(), isEmpty, reason: "the hub's page stands all the while");

      // A person's check is told to the page as well, and it fails too.
      open(rig, _cs, first: 'a');
      await rig.updates.checkForUpdates(_cs, only: 'a');
      await pumpEventQueue();
      expect(rig.did(), ['cloudstream a']);

      rig.of(_cs).changes['a'] = 1;
      open(rig, _cs);
      await pumpEventQueue();
      expect(rig.did(), ['cloudstream a']);
      expect(hub.asked(), lessThan(20));
    });

    test('opened anew, once nobody else listens, has it tried again', () async {
      final rig = _Rig();
      rig.of(_cs)
        ..unread = {'a'}
        ..failing = {'a'};
      open(rig, _cs).leave();
      await pumpEventQueue();
      expect(rig.did(), ['cloudstream a']);
      open(rig, _cs);
      await pumpEventQueue();
      expect(rig.did(), ['cloudstream a']);
    });

    test('beside another one that waits for another list: each has its turn, '
        'the last one first', () async {
      final rig = _Rig();
      rig.of(_cs)
        ..lists = ['a', 'b', 'c']
        ..unread = {'a', 'b', 'c'}
        ..failing = {'b', 'c'}
        ..hold('b');
      open(rig, _cs, first: 'b');
      await pumpEventQueue();
      open(rig, _cs, first: 'c');
      await pumpEventQueue();
      expect(rig.did(), [
        'cloudstream b',
        'cloudstream b given up',
        'cloudstream c',
        'cloudstream b',
        'cloudstream a',
      ]);
    });

    test('and has nothing left to fetch takes no turn from the page of another '
        'system', () async {
      final rig = _Rig();
      rig.of(_cs)
        ..unread = {'a'}
        ..failing = {'a'};
      open(rig, _cs, first: 'a');
      await pumpEventQueue();
      rig.did();
      rig.of(_nuvio).unread = {'a', 'b'};
      final held = rig.of(_nuvio).hold('a');
      open(rig, _nuvio);
      await pumpEventQueue();
      final again = rig.updates.readLists(_cs, first: 'a');
      await pumpEventQueue();
      held.complete();
      expect((await again).checked, 0);
      expect(rig.did(), ['nuvio a', 'nuvio b']);
    });

    test('is told of its reading once that has found a list: with none, or '
        'when its pass breaks, it has asked once', () async {
      final rig = _Rig(missing: _stremio);
      final held = rig.of(_sky).hold('a');
      final check = rig.updates.checkForUpdates(_sky);
      rig.of(_nuvio).unread = {'a'};
      final (cs, nuvio, stremio) = (
        open(rig, _cs),
        open(rig, _nuvio),
        open(rig, _stremio),
      );
      await pumpEventQueue();
      expect(rig.run(_nuvio), isNull, reason: 'it waits behind the check');
      final list = rig.of(_nuvio).hold('a');
      held.complete();
      await check;
      await pumpEventQueue();
      final run = rig.run(_nuvio)!;
      expect(
        (run.kind, run.waiting, run.checked, run.total),
        (ExtensionPassKind.reading, false, 0, 1),
      );
      list.complete();
      await pumpEventQueue();
      expect((cs.asked(), stremio.asked()), (1, 1));
      expect(nuvio.asked(), inInclusiveRange(2, 6));
      expect(rig.run(_nuvio), isNull);
    });
  });

  group('what the checks changed in the lists', () {
    ExtensionId id(String name) => ExtensionId(_nuvio, name);

    test('stands until a person was told, of each check and of one that was '
        'stopped', () async {
      final rig = _Rig();
      final nuvio = rig.of(_nuvio)
        ..lists = ['a', 'b', 'c']
        ..listChanges.addAll({
          'a': CatalogListChange(url: 'a', updated: {id('one'): '2'}),
          'b': CatalogListChange(url: 'b', removed: {id('gone')}),
          'c': CatalogListChange(url: 'c', removed: {id('late')}),
        });
      Map<String, CatalogListChange> untold() =>
          rig.updates.stateOf(_nuvio).changes;
      final held = nuvio.hold('b');
      final idle = _Idle();
      final background = rig.updates.runInBackground(idle);
      await pumpEventQueue();
      idle.isCancelled = true;
      held.complete();
      final last = (await background)!.systems.last;
      expect((last.system, last.stopped), (_nuvio, true));
      expect(untold().keys, ['a', 'b']);

      nuvio.listChanges
        ..remove('c')
        ..['a'] = CatalogListChange(url: 'a', added: {id('new')});
      await rig.updates.checkForUpdates(_nuvio);
      // One that finds nothing takes nothing away.
      await rig.updates.checkForUpdates(_nuvio);
      expect(untold().keys, ['a', 'b']);
      expect(untold()['a']!.updated, {id('one'): '2'});
      expect(untold()['a']!.added, {id('new')});

      rig.updates.toldChanges(_nuvio, only: 'a');
      expect(untold().keys, ['b']);
      rig.updates.toldChanges(_nuvio);
      expect(untold(), isEmpty);
      expect(rig.updates.stateOf(_sky).changes, isEmpty);
    });

    for (final byPerson in [true, false]) {
      test('is not said of a repository that was removed while '
          '${byPerson ? 'a check' : 'the background pass'} ran', () async {
        final rig = _Rig();
        final nuvio = rig.of(_nuvio)
          ..lists = ['a', 'b', 'c']
          ..listChanges.addAll({
            for (final url in ['a', 'c'])
              url: CatalogListChange(url: url, updated: {id(url): '2'}),
          });
        Iterable<String> untold() => rig.updates.stateOf(_nuvio).changes.keys;
        final held = nuvio.hold('b');
        final pass = byPerson
            ? rig.updates.checkForUpdates(_nuvio)
            : rig.background();
        await pumpEventQueue();
        rig.updates.toldChanges(_nuvio, only: 'a');
        held.complete();
        await pass;
        expect(untold(), ['c']);

        // Added again, it has news of its own.
        nuvio.listChanges['a'] = CatalogListChange(url: 'a', added: {id('a')});
        await rig.updates.checkForUpdates(_nuvio);
        expect(untold(), unorderedEquals(['a', 'c']));
      });
    }
  });

  group('what a page is told', () {
    CatalogItemStep item(CatalogItemState state, {String id = 'alpha'}) =>
        CatalogItemStep(
          id: ExtensionId(_sky, id),
          name: id,
          version: '2',
          state: state,
        );

    test('how many repositories were looked at, what is being updated, and '
        'then how it ended and when', () async {
      final at = DateTime.utc(2026, 12, 23, 12);
      await withClock(Clock.fixed(at), () async {
        final rig = _Rig();
        final sky = rig.of(_sky);
        final (a, b) = (sky.hold('a'), sky.hold('b'));
        sky.onList = (pass, list) {
          if (list != 'a') {
            pass.onStep!(item(CatalogItemState.updated));
            return;
          }
          pass.onStep!(item(CatalogItemState.updating));
          pass.onStep!(item(CatalogItemState.updating, id: 'beta'));
          pass.onStep!(item(CatalogItemState.dropped, id: 'beta'));
        };
        expect(rig.updates.stateOf(_sky), const ExtensionPassState());
        final check = rig.updates.checkForUpdates(_sky);
        await pumpEventQueue();
        expect(
          rig.run(_sky),
          const ExtensionPassRun(kind: ExtensionPassKind.check, total: 2),
        );
        a.complete();
        await pumpEventQueue();
        expect(
          rig.run(_sky),
          ExtensionPassRun(
            kind: ExtensionPassKind.check,
            checked: 1,
            total: 2,
            items: [item(CatalogItemState.updating)],
          ),
          reason: 'one that came to nothing is not told',
        );
        expect(rig.run(_sky)!.updating, [item(CatalogItemState.updating)]);
        b.complete();
        final report = await check;
        final state = rig.updates.stateOf(_sky);
        expect(state.run, isNull);
        expect(state.last!.report, same(report));
        expect(
          (state.last!.kind, state.last!.only, state.last!.at),
          (ExtensionPassKind.check, null, at),
        );
      });
    });

    test('nothing more once it was stopped, whatever its catalog still '
        'says', () async {
      final rig = _Rig();
      final sky = rig.of(_sky)..hold('a');
      final background = rig.background();
      await pumpEventQueue();
      final pass = sky.passes.single;
      final held = rig.of(_cs).hold('a');
      final check = rig.updates.checkForUpdates(_cs);
      pass.onStep!(const CatalogChecked(1, 2));
      expect(rig.run(_sky)?.checked, isNot(1));
      await background;
      pass.onStep!(const CatalogChecked(2, 2));
      expect(rig.run(_sky), isNull);
      held.complete();
      await check;
    });

    test("a check's last word stays when a reading follows, or a background "
        'pass that is stopped; one that ends replaces it', () async {
      final rig = _Rig();
      final check = await rig.updates.checkForUpdates(_sky, only: 'b');
      rig.of(_sky).unread = {'a'};
      await rig.updates.readLists(_sky);
      rig.of(_sky).hold('a');
      final stopped = rig.background();
      await pumpEventQueue();
      await rig.updates.checkForUpdates(_cs);
      expect(_parts((await stopped)!), [(_sky, true)]);
      final last = rig.updates.stateOf(_sky).last!;
      expect(last.report, same(check));
      expect(last.only, 'b');
      await rig.background();
      expect(
        rig.updates.stateOf(_sky).last!.kind,
        ExtensionPassKind.background,
      );
    });

    test('who listens hears of its own system soon after, never inside the '
        'press; one that throws stops nothing, and one that left hears '
        'nothing', () async {
      final rig = _Rig();
      final held = rig.of(_sky).hold('a');
      final heard = <String>[];
      rig.updates.listen(_sky, () => throw StateError('a page of its own'));
      final leave = rig.updates.listen(_sky, () => heard.add('left'));
      rig.updates.listen(_sky, () => heard.add('sky'));
      rig.updates.listen(_cs, () => heard.add('cs'));
      final check = rig.updates.checkForUpdates(_sky);
      expect(heard, isEmpty);
      await pumpEventQueue();
      expect(heard.toSet(), {'left', 'sky'});
      leave();
      heard.clear();
      held.complete();
      expect((await check).stopped, isFalse);
      await pumpEventQueue();
      expect(heard, isNotEmpty);
      expect(heard.toSet(), {'sky'});
    });

    test("its provider gives a system's own, and keeps it for a page that "
        'comes back', () async {
      final rig = _Rig();
      final container = ProviderContainer(
        overrides: [
          extensionCatalogsProvider.overrideWithValue(
            List<ExtensionCatalog>.of(rig.catalogs),
          ),
          safeStartDecisionProvider.overrideWithValue(SafeStartDecision.normal),
          extensionLogProvider.overrideWithValue((line, {warning = false}) {}),
        ],
      );
      addTearDown(container.dispose);
      final held = rig.of(_sky).hold('a');
      final skySaid = <bool>[];
      final csSaid = <ExtensionPassState>[];
      final page = container.listen(
        extensionPassProvider(_sky),
        (_, next) => skySaid.add(next.checking),
      );
      container.listen(
        extensionPassProvider(_cs),
        (_, next) => csSaid.add(next),
      );
      final check = container
          .read(extensionUpdatesProvider)
          .checkForUpdates(_sky);
      await pumpEventQueue();
      expect(skySaid.last, isTrue);

      // The person leaves the page, and comes back while it still runs.
      page.close();
      await pumpEventQueue();
      final back = container.listen(extensionPassProvider(_sky), (_, _) {});
      expect(back.read().checking, isTrue);
      held.complete();
      final report = await check;
      await pumpEventQueue();
      expect(back.read().checking, isFalse);
      expect(back.read().last!.report, same(report));
      expect(csSaid, isEmpty);
    });

    test('its text holds no address', () async {
      final rig = _Rig();
      const keyed = 'https://h.test/k3y/repo.json';
      rig.of(_sky)
        ..lists = [keyed]
        ..unread = {keyed}
        ..hold(keyed);
      final check = rig.updates.checkForUpdates(_sky, only: keyed);
      await pumpEventQueue();
      expect('${rig.updates.stateOf(_sky)}', isNot(contains('k3y')));
      rig.updates.close();
      await check;
      expect('${rig.updates.stateOf(_sky)}', isNot(contains('k3y')));
      expect(rig.log.join('\n'), isNot(contains('k3y')));
      expect('${CatalogReachUnread(first: keyed)}', isNot(contains('k3y')));
      expect('${rig.of(_sky).passes.single.reach}', isNot(contains('k3y')));
    });
  });

  group('closing the app', () {
    test('ends what runs and what waits, each told as stopped, and nothing '
        'starts after it', () async {
      final rig = _Rig();
      rig.of(_nuvio).unread = {'a'};
      rig.of(_sky).hold('b');
      final running = rig.updates.checkForUpdates(_sky);
      final waiting = rig.updates.checkForUpdates(_cs);
      final reading = rig.updates.readLists(_nuvio);
      await pumpEventQueue();
      expect(rig.did(), ['skystream a', 'skystream b']);

      rig.updates.close();
      for (final (report, checked) in [
        (await running, 1),
        (await waiting, 0),
        (await reading, 0),
      ]) {
        expect((report.stopped, report.checked), (true, checked));
      }
      expect((await rig.updates.checkForUpdates(_cs)).stopped, isTrue);
      expect((await rig.updates.readLists(_nuvio)).stopped, isTrue);
      expect(await rig.background(), isNull);
      await rig.updates.upkeep(_Idle());
      await pumpEventQueue();
      expect(rig.did(), ['skystream b given up']);
      for (final system in ExtensionSystem.values) {
        expect(rig.run(system), isNull, reason: system.name);
      }
    });

    test('a reading that was given up for a check goes on no more', () async {
      final rig = _Rig();
      rig.of(_cs)
        ..unread = {'a'}
        ..hold('a');
      final reading = rig.updates.readLists(_cs);
      await pumpEventQueue();
      rig.of(_sky).hold('a');
      final check = rig.updates.checkForUpdates(_sky);
      await pumpEventQueue();
      expect(rig.did(), [
        'cloudstream a',
        'cloudstream a given up',
        'skystream a',
      ]);
      rig.updates.close();
      expect((await check).stopped, isTrue);
      expect((await reading).stopped, isTrue);
      expect(rig.did(), ['skystream a given up']);
    });
  });

  // 6G-R1: what v2 left of Nuvio's passwords is encrypted while Nuvio is off
  // too, and no pass goes over it then.
  group('the upkeep, once a day', () {
    test(
      'has each catalog do what takes no network, which holds up neither its '
      'run, nor a check, nor the next one, and ends once that is closed or '
      'cancelled',
      () async {
        for (final closes in [true, false]) {
          final rig = _Rig();
          final silent = Completer<void>();
          rig.of(_nuvio).work = (stop) async {
            rig.journal.add('nuvio works');
            await silent.future;
            rig.journal.add('nuvio stops: ${stop()}');
          };
          final idle = _Idle();
          await rig.updates.upkeep(idle);
          expect(rig.did(), ['nuvio works']);
          expect(rig.catalogs.expand((catalog) => catalog.passes), isEmpty);
          expect((await rig.updates.checkForUpdates(_nuvio)).stopped, isFalse);
          await rig.background();
          rig.did();
          await rig.updates.upkeep(_Idle());
          expect(rig.did(), ['nuvio works']);

          closes ? rig.updates.close() : idle.isCancelled = true;
          silent.complete();
          await pumpEventQueue();
          expect(rig.did(), ['nuvio stops: true', 'nuvio stops: $closes']);
        }
      },
    );

    test('begins beside a pass that runs', () async {
      final rig = _Rig();
      rig.of(_nuvio).work = (_) async => rig.journal.add('nuvio works');
      final held = rig.of(_sky).hold('a');
      final background = rig.background();
      await pumpEventQueue();
      await rig.updates.upkeep(_Idle());
      expect(rig.did(), ['skystream a', 'nuvio works']);
      held.complete();
      expect((await background)!.completed, isTrue);
    });

    test('rests while the app is not idle, and ends with its run', () async {
      final rig = _Rig();
      rig.of(_nuvio).work = (_) async => rig.journal.add('nuvio works');
      final idle = _Idle(holds: true);
      final upkeep = rig.updates.upkeep(idle);
      await pumpEventQueue();
      expect(rig.did(), isEmpty);
      idle.isCancelled = true;
      idle.goOn();
      await upkeep;
      expect(rig.did(), isEmpty);
      await rig.updates.upkeep(_Idle());
      expect(rig.did(), ['nuvio works']);
    });

    test('leaves everything as it is under safe start', () async {
      final rig = _Rig(skipExtensions: true);
      rig.of(_nuvio).work = (_) async => rig.journal.add('nuvio works');
      await rig.updates.upkeep(_Idle());
      expect(rig.did(), isEmpty);
    });
  });
}
