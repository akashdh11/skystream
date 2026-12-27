// "Install all" on a repository's page (plan 6C-8): two at a time in the page's
// order, stopped and taken up again, beside a person who installs, removes and
// swaps, and with four hundred extensions.
//
// It runs over the app's own queue and works, and a catalog whose installs end
// when the test says so.
import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderContainer;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart'
    show ExtensionId, ExtensionSystem, SafeStartDecision;
import 'package:sky_extensions/sky_extensions.dart';
import 'package:sky_test/sky_test.dart' show kFrameBudget, lowestMaxHold;
import 'package:skystream/features/extensions/application/hub_controller.dart';
import 'package:skystream/features/extensions/application/install_all.dart';
import 'package:skystream/features/extensions/domain/hub_facts.dart';
import 'package:skystream/features/extensions/domain/hub_system.dart';

import '../../../app/support/test_preferences.dart';
import '../domain/support/hub_shelf.dart';
import '../support/hub_fakes.dart';

const _system = ExtensionSystem.skystream;

/// The repository "one" with [names], in the page's order, and "two", which
/// lists them too.
ShelfView _shelf(Iterable<String> names, {bool isThere = true}) => shelfOf(
  repositories: [
    if (isThere)
      repositoryOf('one', items: [for (final name in names) itemOf(name)]),
    repositoryOf('two', items: [for (final name in names) itemOf(name)]),
  ],
);

final class _Bench {
  _Bench(
    this.time,
    this.names, {
    SafeStartDecision decision = SafeStartDecision.normal,
  }) : stage = HubStage(shelf: _shelf(names)) {
    late final ProviderContainer made;
    unawaited(
      testPreferences(const {}).then(
        (prefs) => made = ProviderContainer(
          overrides: stage.overrides(prefs, decision: decision),
          retry: (_, _) => null,
        ),
      ),
    );
    time.flushMicrotasks();
    container = made;
    addTearDown(() {
      container.dispose();
      time.flushMicrotasks();
    });
    stage.catalog.onInstall = (id, scope) async {
      final gate = _gates[id.id] = Completer();
      final cancel = scope.whenCancelled.then<void>(
        (_) => throw ExtensionCancelled(id),
      );
      await Future.any([gate.future, cancel]);
    };
    all.shows(this, _one, isShown: true);
    settle();
  }

  static final _one = tokenOf('one');

  final FakeAsync time;
  final List<String> names;
  final HubStage stage;
  late final ProviderContainer container;
  final _gates = <String, Completer<void>>{};

  /// What each press of "Install all" was told in the end.
  final ends = <InstallAllCount?>[];

  InstallAll get all => container.read(installAllProvider(_system).notifier);
  HubWorks get works => container.read(hubWorksProvider(_system).notifier);
  InstallAllCount? get count =>
      container.read(installAllProvider(_system))[_one];

  /// Those whose install began, in order.
  List<String> get begun => [for (final id in stage.catalog.begun) id.id];

  void press([List<String>? of]) {
    unawaited(
      all
          .start(
            repository: _one,
            url: addressOf('one'),
            of: [for (final name in of ?? names) idOf(name)],
          )
          .then(ends.add),
    );
    settle();
  }

  /// A person's own press on [name], from the repository [from].
  void install(String name, {String from = 'one'}) {
    unawaited(
      works.install(idOf(name), url: addressOf(from), from: tokenOf(from)),
    );
    settle();
  }

  /// The install of [name] that runs ends: it stands installed [from] there, or
  /// it failed.
  void end(String name, {String from = 'one', bool fails = false}) {
    final gate = _gates.remove(name)!;
    if (fails) {
      gate.completeError(
        const CatalogUnreachable(system: _system, subject: 'one.test'),
      );
    } else {
      stage.plugins.put(name, version: '1', from: from);
      gate.complete();
    }
    settle();
  }

  void settle() => time
    ..flushMicrotasks()
    ..elapse(Duration.zero);
}

void _bench(
  String what,
  List<String> names,
  void Function(_Bench bench) body, {
  SafeStartDecision decision = SafeStartDecision.normal,
}) => test(
  what,
  () => fakeAsync((time) => body(_Bench(time, names, decision: decision))),
);

void main() {
  _bench(
    "it installs two at a time, in the page's order, and tells once how it "
    'ended',
    ['a', 'b', 'c'],
    (bench) {
      bench.press();
      expect(bench.begun, ['a', 'b']);
      expect(bench.count, const InstallAllCount(total: 3));
      expect(bench.count!.at, 1);
      expect(
        bench.works.isShown(),
        isFalse,
        reason: 'its rows say each end, and not a toast',
      );

      bench.end('b');
      expect(bench.begun, ['a', 'b', 'c']);
      expect(bench.count!.at, 2);
      bench
        ..end('c')
        ..end('a');
      expect(bench.ends, [
        const InstallAllCount(total: 3, installed: 3, isOver: true),
      ]);
      expect(bench.count, bench.ends.single, reason: 'the page still says so');
    },
  );

  _bench(
    'one that fails says so where it stands, and stops none of the others',
    ['a', 'b', 'c', 'd'],
    (bench) {
      bench
        ..press()
        ..end('a', fails: true)
        ..end('b')
        ..end('c')
        ..end('d');
      expect(bench.ends.single, isA<InstallAllCount>());
      expect([bench.ends.single!.installed, bench.ends.single!.failed], [3, 1]);
      expect(bench.works.endOf(idOf('a')), isA<HubWorkFailed>());
      expect(bench.works.endOf(idOf('b')), isA<HubWorkDone>());
    },
  );

  group('"Stop"', () {
    _bench(
      'lets the two that run finish, and begins nothing more',
      ['a', 'b', 'c', 'd'],
      (bench) {
        bench.press();
        bench.all.stop(tokenOf('one'));
        bench
          ..settle()
          ..end('a');
        expect(bench.count!.isStopped, isTrue);
        expect(bench.ends, isEmpty, reason: 'one still runs');
        bench.end('b', fails: true);
        expect(bench.begun, ['a', 'b']);
        expect(bench.ends, [
          const InstallAllCount(
            total: 4,
            installed: 1,
            failed: 1,
            isStopped: true,
            isOver: true,
          ),
        ]);
      },
    );

    _bench(
      'and "Install all" again while they run takes up what still waited',
      ['a', 'b', 'c', 'd'],
      (bench) {
        bench.press();
        bench.all.stop(tokenOf('one'));
        // What runs isn't among those that stand to install.
        bench.press(['c', 'd']);
        expect(bench.ends, [null], reason: 'the first press tells of it');
        for (final name in ['a', 'b', 'c', 'd']) {
          bench.end(name);
        }
        expect(bench.begun, ['a', 'b', 'c', 'd']);
        expect(bench.ends, [
          null,
          const InstallAllCount(total: 4, installed: 4, isOver: true),
        ]);
      },
    );

    _bench(
      'and again once it is over begins another, the failed one too',
      ['a', 'b', 'c'],
      (bench) {
        bench.press();
        bench.all.stop(tokenOf('one'));
        bench
          ..end('a', fails: true)
          ..end('b')
          ..press(['a', 'c'])
          ..end('a')
          ..end('c');
        expect(bench.begun, ['a', 'b', 'a', 'c']);
        expect(
          bench.ends.last,
          const InstallAllCount(total: 2, installed: 2, isOver: true),
        );
      },
    );

    _bench(
      'gives back what waited behind a person in the queue, at its place, '
      'and loses none of it',
      ['a', 'b', 'c', 'd'],
      (bench) {
        bench
          ..install('x')
          ..install('y')
          ..press();
        expect(bench.begun, ['x', 'y'], reason: 'the person goes first');
        bench.all.stop(tokenOf('one'));
        bench.end('x');
        expect(bench.begun, ['x', 'y'], reason: 'nobody wants it now');
        // Pressed again with one of the two still in the queue.
        bench
          ..press()
          ..end('y');
        for (final name in ['a', 'b', 'c', 'd']) {
          bench.end(name);
        }
        expect(bench.begun.skip(2), unorderedEquals(['a', 'b', 'c', 'd']));
        expect(bench.ends.last?.installed ?? bench.ends.first?.installed, 4);
        expect(bench.ends.nonNulls.last.total, 4);
      },
    );
  });

  group('beside a person', () {
    _bench(
      'one that they install themselves goes first, and is one install '
      'with one end',
      ['a', 'b', 'c', 'd'],
      (bench) {
        bench
          ..press()
          ..install('d')
          ..end('a');
        expect(bench.begun, ['a', 'b', 'd']);
        for (final name in ['b', 'd', 'c']) {
          bench.end(name);
        }
        expect(bench.begun, ['a', 'b', 'd', 'c']);
        expect(
          bench.ends.single,
          const InstallAllCount(total: 4, installed: 4, isOver: true),
        );
      },
    );

    _bench(
      'one that failed for them just now is not tried a second time',
      ['a', 'b', 'c'],
      (bench) {
        bench
          ..press()
          ..install('c')
          ..end('a')
          ..end('c', fails: true)
          ..end('b');
        expect(bench.begun, ['a', 'b', 'c']);
        expect(
          [bench.ends.single!.installed, bench.ends.single!.failed],
          [2, 1],
        );
      },
    );

    _bench(
      'a copy that they took from another repository meanwhile stays, '
      'also when this one waits in the queue already',
      ['a', 'b', 'c'],
      (bench) {
        bench
          ..press()
          ..install('x')
          // c is handed to the queue, behind x.
          ..end('a')
          ..install('c', from: 'two')
          ..end('b')
          ..end('x')
          ..end('c', from: 'two');
        expect(bench.begun, ['a', 'b', 'x', 'c']);
        expect(
          bench.stage.catalog.installs
              .where((one) => one.plugin == idOf('c'))
              .last
              .repositoryUrl,
          addressOf('two'),
        );
        expect(
          bench.ends.single,
          const InstallAllCount(
            total: 2,
            installed: 2,
            elsewhere: 1,
            isOver: true,
          ),
        );
      },
    );

    _bench(
      'one that they installed and removed again is left alone',
      ['a', 'b', 'd', 'c'],
      (bench) {
        // Theirs goes before `d`, and is over before its turn here comes.
        bench
          ..press()
          ..install('c')
          ..end('a')
          ..end('c');
        bench.stage.catalog.onUninstall = (id) async =>
            bench.stage.plugins.rows.remove(id);
        unawaited(bench.works.remove(idOf('c')));
        bench
          ..settle()
          ..end('b')
          ..end('d');
        expect(bench.begun, ['a', 'b', 'c', 'd']);
        expect(
          bench.ends.single,
          const InstallAllCount(total: 3, installed: 3, isOver: true),
        );
      },
    );
  });

  group('another repository', () {
    _bench(
      "'s copy that stands is left out and counted, and one that was removed is "
      'installed, whatever it left: the store sets that aside',
      ['a', 'b', 'c', 'd'],
      (bench) {
        bench.stage.plugins
          ..put('a', version: '1', from: 'two')
          ..left('b', from: 'two')
          ..left('c', from: 'one')
          ..left('d', from: 'two');
        bench.stage.catalog.keeping
          ..add(idOf('b'))
          ..add(idOf('c'));
        bench.press();
        expect(bench.begun, ['b', 'c']);
        bench
          ..end('b')
          ..end('c')
          ..end('d');
        expect(
          bench.ends.single,
          const InstallAllCount(
            total: 3,
            installed: 3,
            elsewhere: 1,
            isOver: true,
          ),
        );
      },
    );
  });

  group('it ends without a word', () {
    _bench('when its repository goes', ['a', 'b', 'c'], (bench) {
      bench.press();
      bench.stage.shelve(_shelf(bench.names, isThere: false));
      bench
        ..settle()
        ..end('a')
        ..end('b');
      expect(bench.begun, ['a', 'b']);
      expect(bench.ends, [null]);
      expect(bench.count, isNull);
    });

    _bench('when that is told before the shelf knows it', ['a', 'b', 'c'], (
      bench,
    ) {
      bench.press();
      bench.all.giveUp(tokenOf('one'));
      bench
        ..settle()
        ..end('a')
        ..end('b');
      expect(bench.begun, ['a', 'b']);
      expect(bench.ends, [null]);
      expect(bench.count, isNull);
    });

    _bench('when the app closes', ['a', 'b', 'c'], (bench) {
      bench.press();
      bench.container.dispose();
      bench.settle();
      expect(bench.begun, ['a', 'b']);
      expect(bench.ends, [null]);
    });
  });

  _bench(
    'it goes on when the page is left, and its end is kept for no page',
    ['a', 'b', 'c'],
    (bench) {
      bench.press();
      bench.all.shows(bench, tokenOf('one'), isShown: false);
      bench
        ..settle()
        ..end('a')
        ..end('b');
      expect(bench.count!.at, 3);
      bench.end('c');
      expect(bench.ends.single!.installed, 3);
      expect(bench.count, isNull);
      expect(bench.all.isShown(tokenOf('one')), isFalse);
    },
  );

  // Nobody listens to the run then.
  _bench(
    'one that failed and that the person installed since is told as installed, '
    'with no page of the repository open',
    ['a', 'b', 'c'],
    (bench) {
      bench.press();
      bench.all.shows(bench, tokenOf('one'), isShown: false);
      bench
        ..settle()
        ..end('a', fails: true)
        ..install('a')
        // Two at a time: the person's own is next.
        ..end('b')
        ..end('a')
        ..end('c');
      expect(
        bench.ends.single,
        const InstallAllCount(total: 3, installed: 3, isOver: true),
      );
    },
  );

  _bench(
    'its end goes with the page that said it, and not as a window turns',
    ['a'],
    (bench) {
      final other = Object();
      bench
        ..press()
        ..end('a');
      bench.all
        ..shows(bench, tokenOf('one'), isShown: false)
        ..shows(other, tokenOf('one'), isShown: true);
      bench.settle();
      expect(bench.count, isNotNull);
      bench.all.shows(other, tokenOf('one'), isShown: false);
      bench.settle();
      expect(bench.count, isNull);
    },
  );

  _bench('under a safe start it does nothing', ['a'], (bench) {
    bench.press();
    expect(bench.stage.catalog.installs, isEmpty);
    expect(bench.ends, [null]);
  }, decision: hubSafeStart);

  test('four hundred are never asked for at once, each is installed once, and '
      'none of it holds the isolate for a frame', () async {
    final names = [for (var i = 0; i < 400; i++) 'e${'$i'.padLeft(3, '0')}'];
    final before = _shelf(names);
    final copies = {
      for (final name in names) idOf(name): installedOf(name, from: 'one'),
    };
    final stage = HubStage(shelf: before);
    final container = ProviderContainer(
      overrides: stage.overrides(await testPreferences(const {})),
      retry: (_, _) => null,
    );
    addTearDown(container.dispose);
    // The hub's page stands: every install changes its rows.
    container.listen(hubControllerProvider(HubSystem.skystream), (_, _) {});
    final done = <ExtensionId>[];
    var atOnce = 0;
    var most = 0;
    stage.catalog.onInstall = (id, _) async {
      most = most < ++atOnce ? atOnce : most;
      await Future<void>.delayed(Duration.zero);
      atOnce--;
      done.add(id);
      stage.plugins.put(id.id, version: '1', from: 'one');
      stage.shelve(
        shelfOf(
          installed: [for (final one in done) copies[one]!],
          repositories: before.repositories,
        ),
      );
    };
    InstallAllCount? end;
    final hold = await lowestMaxHold(() async {
      done.clear();
      stage.catalog.installs.clear();
      stage.plugins.rows.clear();
      stage.shelve(before);
      end = await container
          .read(installAllProvider(_system).notifier)
          .start(
            repository: tokenOf('one'),
            url: addressOf('one'),
            of: [for (final name in names) idOf(name)],
          );
    });
    expect(end!.installed, 400);
    expect([for (final id in done) id.id], names);
    expect(stage.catalog.installs, hasLength(400));
    expect(most, 2);
    expect(hold, lessThan(kFrameBudget));
  }, timeout: const Timeout(Duration(minutes: 3)));
}
