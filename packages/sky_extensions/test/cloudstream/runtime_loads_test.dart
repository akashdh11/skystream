// The CloudStream runtime's loads (plan 2F-5, Rulings 2F-5 to 2F-7): load,
// reloadAfresh, unload and the loads stream for 2H, the failed load
// remembered with its row, registration's changes, the switch, the loaded
// set's cap, prepareLinks, and a load given up on. Each test runs the
// client's real worker isolate, with the engine played by the rig
// (cloudstream_rig.dart).
@Timeout(Duration(seconds: 60))
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_data/sky_data.dart';
import 'package:sky_extensions/sky_extensions.dart';

import '../support/registry_reader.dart';
import 'cloudstream_rig.dart';

/// The plugins the engines have loaded or loading, after each request in the
/// order they came: a load counts from its request, and an unload ends it.
List<int> _heldOverTime(CloudStreamRig rig) {
  final held = <String>{};
  return [
    for (final request in rig.requests)
      if (request.method case 'loadPlugin' || 'reloadPlugin' || 'unloadPlugin')
        (request.method == 'unloadPlugin'
                ? (held..remove(request.path))
                : (held..add(request.path!)))
            .length,
  ];
}

/// The most plugins the engines had loaded or loading at once.
int _peak(CloudStreamRig rig) =>
    _heldOverTime(rig).fold(0, (most, n) => n > most ? n : most);

/// How many plugins the engines have loaded or loading now.
int _heldNow(CloudStreamRig rig) {
  final over = _heldOverTime(rig);
  return over.isEmpty ? 0 : over.last;
}

void main() {
  test("load gives the plugin's providers, extractors, settings and time, "
      'and loads hears each successful load; reloadAfresh and unload reach '
      'the engine', () async {
    final rig = cloudStreamRig();
    await rig.run(() async {
      final a = rig.register(
        'A',
        providers: ['Alpha', 'Alpha Two'],
        extractors: 2,
        hasSettings: true,
      );
      final heard = <(ExtensionId, CloudStreamLoad)>[];
      final listening = rig.runtime.loads.listen(heard.add);
      final load = await rig.runtime.load(a);
      expect([for (final p in load.providers) p.name], ['Alpha', 'Alpha Two']);
      expect(load.providers.first.mainUrl, 'https://a.test');
      expect(load.providers.first.types, ['Movie']);
      expect(load.extractors, 2);
      expect(load.hasSettings, isTrue);
      expect(load.took, const Duration(milliseconds: 12));
      expect(await rig.runtime.load(a), same(load), reason: 'loaded already');
      expect(rig.loads, [rig.pathOf(a)]);
      final afresh = await rig.runtime.reloadAfresh(a);
      expect(rig.requestsOf('reloadPlugin').single.params, {
        'path': rig.pathOf(a),
        'url': 'https://repo.test/A.cs3',
      });
      await rig.eventually(() => heard.length == 2);
      expect([for (final (id, _) in heard) id], [a, a]);
      expect(heard.first.$2, same(load));
      expect(heard.last.$2, same(afresh));
      await rig.runtime.unload(a);
      expect(rig.unloads, [rig.pathOf(a)]);
      await rig.loadThroughCall(a);
      expect(rig.loads, [rig.pathOf(a), rig.pathOf(a)]);
      await listening.cancel();
      expect(rig.runtime.sources.single.id, a);
    });
  });

  test('a failed load is remembered with a load row: later calls fail at once '
      'until register with a new version, or a reload', () async {
    final rig = cloudStreamRig();
    await rig.run(() async {
      final a = rig.register('A');
      rig.loadErrors[rig.pathOf(a)] = (
        'java.lang.IllegalStateException',
        'A failed to load from https://a.test/init?key=s3cret',
      );
      final first = await failureOf(rig.search(a));
      expect(
        first,
        isA<ExtensionFailed>().having(
          (f) => f.message,
          'message',
          'A failed to load from https://a.test/…',
        ),
      );
      await rig.eventually(() => rig.failures.rows.isNotEmpty);
      final row = rig.failures.rows.single;
      expect(row.id, a);
      expect(row.kind, ExtensionFailureKinds.load);
      expect(row.app, kRigAppVersion);
      final told = loadFaultOf(row.message);
      expect(told.fault.code, CatalogFaultCode.loadFailed);
      expect(told.words, first.message);
      expect(await failureOf(rig.search(a)), same(first));
      expect(await failureOf(rig.runtime.load(a)), same(first));
      rig.runtime.register(rig.source('A'));
      expect(await failureOf(rig.search(a)), same(first), reason: 'unchanged');
      expect(rig.loads, [rig.pathOf(a)], reason: 'it never loaded again');
      expect(rig.scheduler.calls, isEmpty);
      rig.loadErrors.clear();
      rig.runtime.register(rig.source('A', version: 2));
      await rig.loadThroughCall(a);
      expect(rig.loads, [rig.pathOf(a), rig.pathOf(a)]);
      expect(rig.failures.rows, hasLength(1));

      final b = rig.register('B');
      rig.loadErrors[rig.pathOf(b)] = ('java.lang.LinkageError', 'broken');
      await failureOf(rig.runtime.load(b));
      rig.loadErrors.clear();
      final reloaded = await rig.runtime.reloadAfresh(b);
      expect(reloaded.providers.single.name, 'B');
      await rig.loadThroughCall(b);
      expect(rig.requestsOf('reloadPlugin'), hasLength(1));
    });
  });

  test(
    'reloads counts each reload that succeeded, once, before the registry '
    'tells of it; none that failed, no plain load, and it never goes back',
    () async {
      final rig = cloudStreamRig();
      await rig.run(() async {
        final a = rig.register('A', hasSettings: true);
        final registry = RegistryReader(
          rig.runtime.registryChanged,
          () => rig.runtime.reloads(a),
        );
        expect(rig.runtime.reloads(csId('Nobody')), 0);
        await rig.runtime.load(a);
        expect(await registry.news(), [0]);
        await rig.runtime.reloadAfresh(a);
        expect(await registry.news(), [1]);

        rig.loadErrors[rig.pathOf(a)] = ('java.lang.LinkageError', 'broken');
        await failureOf(rig.runtime.reloadAfresh(a));
        expect(await registry.news(), isEmpty);
        expect(rig.runtime.reloads(a), 1);

        rig.loadErrors.clear();
        await rig.runtime.reloadAfresh(a);
        expect(await registry.news(), [2]);

        // Taken away and back at the same version, as one whose file was gone.
        rig.runtime.unregister(a);
        rig.register('A', hasSettings: true);
        expect(await registry.news(), [2, 2]);
      });
    },
  );

  test('hasSettings is what the last load told, else what the source keeps; '
      'null when neither knows, and without asking the engine', () async {
    final rig = cloudStreamRig();
    await rig.run(() async {
      expect(rig.runtime.hasSettings(csId('Nobody')), isNull);
      final known = rig.register('Known', hasSettings: true);
      final unknown = rig.register('Unknown');
      expect(rig.runtime.hasSettings(known), isTrue);
      expect(rig.runtime.hasSettings(unknown), isNull);
      expect(rig.starts, 0);
      rig.heldLoads.add(rig.pathOf(unknown));
      final loading = rig.runtime.load(unknown);
      final load = await rig.next('loadPlugin');
      load.answer({...rig.loadAnswerFor(load.path!), 'hasSettings': false});
      await loading;
      expect(rig.runtime.hasSettings(unknown), isFalse);
      // An update: what its old version had is its own.
      rig.register('Unknown', version: 2);
      expect(rig.runtime.hasSettings(unknown), isNull);
    });
  });

  test('an updated one keeps the answer of the version before it until its '
      'first load tells (plan 6D-R8)', () async {
    final rig = cloudStreamRig();
    await rig.run(() async {
      final id = rig.register('A', version: 2, hadSettings: true);
      expect(rig.runtime.hasSettings(id), isTrue);
      expect(rig.runtime.sources.single.hasSettings, isNull);
      rig.heldLoads.add(rig.pathOf(id));
      final loading = rig.runtime.load(id);
      final load = await rig.next('loadPlugin');
      load.answer({...rig.loadAnswerFor(load.path!), 'hasSettings': false});
      await loading;
      expect(rig.runtime.hasSettings(id), isFalse);
    });
  });

  test('one whose load failed, registered again as it is after its row was '
      'taken away, as the switch does, begins anew', () async {
    final rig = cloudStreamRig();
    await rig.run(() async {
      final a = rig.register('A');
      rig.loadErrors[rig.pathOf(a)] = ('java.lang.LinkageError', 'broken');
      await failureOf(rig.search(a));
      await rig.eventually(() => rig.failures.rows.isNotEmpty);

      await rig.failures.clear(a, kind: ExtensionFailureKinds.load);
      rig.runtime.register(rig.source('A'));
      await rig.settle();
      await failureOf(rig.search(a));
      expect(rig.loads, hasLength(2));
      expect(rig.failures.rows, hasLength(2), reason: 'and it is said again');

      rig.runtime.register(rig.source('A'));
      await rig.settle();
      await failureOf(rig.search(a));
      expect(rig.loads, hasLength(2), reason: 'its row is there');
    });
  });

  test('one that ran out of memory, registered again as it is after its row '
      'was taken away, has its row back, and is refused as before', () async {
    final rig = cloudStreamRig();
    await rig.run(() async {
      final a = rig.register('A');
      rig.loadErrors[rig.pathOf(a)] = (
        'java.lang.OutOfMemoryError',
        'Java heap space',
      );
      final first = await failureOf(rig.search(a));
      expect(first, isA<ExtensionOutOfMemory>());
      await rig.eventually(() => rig.failures.rows.isNotEmpty);

      await rig.failures.clear(a, kind: ExtensionFailureKinds.load);
      rig.runtime.register(rig.source('A'));
      await rig.settle();
      expect(await rig.failures.has(a, kind: ExtensionFailureKinds.load), true);
      expect(rig.failures.rows, hasLength(2));
      expect(await failureOf(rig.search(a)), same(first));

      rig.runtime.register(rig.source('A'));
      await rig.settle();
      expect(rig.failures.rows, hasLength(2), reason: 'it has one');
      expect(rig.loads, hasLength(1));
    });
  });

  test('register with the same version and path keeps a loaded plugin loaded, '
      'with the new source: the next call needs no load (what the app does '
      'when a load tells of a settings screen its row lacked)', () async {
    final rig = cloudStreamRig();
    await rig.run(() async {
      final a = rig.register('A', hasSettings: false);
      await rig.loadThroughCall(a);
      rig.runtime.register(rig.source('A', hasSettings: true));
      expect(rig.runtime.sources.single.hasSettings, isTrue);
      await rig.loadThroughCall(a);
      await rig.settle();
      expect(rig.loads, [rig.pathOf(a)], reason: 'loaded once');
      expect(rig.unloads, isEmpty);
    });
  });

  test('register with a changed path unloads the file the engine holds, and '
      'the next call loads the new one', () async {
    final rig = cloudStreamRig();
    await rig.run(() async {
      final a = rig.register('A');
      final before = rig.pathOf(a);
      await rig.loadThroughCall(a);
      rig.runtime.register(rig.source('A', version: 2, path: '/new/A.cs3'));
      await rig.eventually(() => rig.unloads.isNotEmpty);
      expect(rig.unloads, [before]);
      await rig.loadThroughCall(a);
      expect(rig.loads, [before, '/new/A.cs3']);
    });
  });

  test(
    'register with a changed version or path lets the old file go only '
    "once the plugin's calls end, as an out-of-memory unload does: the "
    "engine's unload would close its jar under them (Ruling 2F-96)",
    () async {
      final rig = cloudStreamRig(lane: 2);
      await rig.run(() async {
        final a = rig.register('A');
        final before = rig.pathOf(a);
        await rig.loadThroughCall(a);
        final running = rig.search(a);
        final search = await rig.next('search');
        rig.runtime.register(rig.source('A', version: 2, path: '/new/A.cs3'));
        await rig.settle();
        expect(rig.unloads, isEmpty, reason: 'its call runs on the old file');
        final next = rig.search(a);
        final fresh = await rig.next('search', path: '/new/A.cs3');
        expect(rig.loads, [before, '/new/A.cs3'], reason: 'the new one loads');
        search.answer({'old': true});
        expect(await running, {'old': true});
        fresh.answer({'new': true});
        expect(await next, {'new': true});
        await rig.eventually(() => rig.unloads.isNotEmpty);
        await rig.settle();
        expect(rig.unloads, [before]);
      });
    },
  );

  test('a new version at the same path, loaded while a call runs on the old '
      'one: the engine lets the old one go as the new one loads, so nothing '
      'unloads the path after (it would unload the new one)', () async {
    final rig = cloudStreamRig(lane: 2);
    await rig.run(() async {
      final a = rig.register('A');
      final path = rig.pathOf(a);
      await rig.loadThroughCall(a);
      final running = rig.search(a);
      final search = await rig.next('search');
      rig.runtime.register(rig.source('A', version: 2));
      await rig.loadThroughCall(a);
      expect(rig.loads, [path, path]);
      search.answer(<String, Object?>{});
      await running;
      await rig.settle();
      expect(rig.unloads, isEmpty);
      rig.runtime.onMemoryPressure(MemoryPressureLevel.critical);
      await rig.eventually(() => rig.unloads.isNotEmpty);
      await rig.settle();
      expect(rig.unloads, [path], reason: 'once, as any idle plugin');
    });
  });

  test('register with a changed version or path while the plugin loads: '
      'that load is given up, and the calls waiting for it move on to the new '
      'one (Ruling 2F-96)', () async {
    final rig = cloudStreamRig();
    await rig.run(() async {
      final a = rig.register('A');
      final before = rig.pathOf(a);
      rig.heldLoads.add(before);
      final waiting = rig.search(a);
      final old = await rig.next('loadPlugin', path: before);
      rig.runtime.register(rig.source('A', version: 2, path: '/new/A.cs3'));
      expect((await rig.next('cancel')).params, {'id': old.id});
      await rig.next('loadPlugin', path: '/new/A.cs3');
      (await rig.next('search', path: '/new/A.cs3')).answer({'new': true});
      expect(await waiting, {'new': true});
      await rig.eventually(() => rig.unloads.contains(before));
      expect(rig.failures.rows, isEmpty);
    });
  });

  test('unregister unloads the plugin, ends its calls, and refuses later ones '
      'as ExtensionCancelled', () async {
    final rig = cloudStreamRig();
    await rig.run(() async {
      final a = rig.register('A');
      final path = rig.pathOf(a);
      await rig.loadThroughCall(a);
      final pending = failureOf(rig.search(a));
      final search = await rig.next('search');
      rig.runtime.unregister(a);
      expect(await pending, isA<ExtensionCancelled>());
      expect((await rig.next('cancel')).params, {'id': search.id});
      await rig.eventually(() => rig.unloads.isNotEmpty);
      expect(rig.unloads, [path]);
      expect(rig.runtime.sources, isEmpty);
      expect(
        await failureOf(
          rig.runtime.call(
            a,
            'search',
            {'provider': 'A', 'query': 'q'},
            scope: CallScope(),
            priority: CallPriority.onScreen,
            engineBound: const Duration(seconds: 60),
          ),
        ),
        isA<ExtensionCancelled>(),
      );
      await rig.settle();
      expect(rig.loads, [path]);
    });
  });

  test('setEnabled(false) ends the calls in flight, unloads every plugin, '
      'and refuses calls as ExtensionCancelled until it is on again', () async {
    final rig = cloudStreamRig();
    await rig.run(() async {
      final a = rig.register('A');
      final b = rig.register('B');
      await rig.loadThroughCall(a);
      await rig.loadThroughCall(b);
      final pending = failureOf(rig.search(a));
      final search = await rig.next('search');
      await rig.runtime.setEnabled(false);
      expect(await pending, isA<ExtensionCancelled>());
      expect((await rig.next('cancel')).params, {'id': search.id});
      expect(rig.unloads, unorderedEquals([rig.pathOf(a), rig.pathOf(b)]));
      await rig.settle();
      final before = rig.requests.length;
      expect(await failureOf(rig.search(a)), isA<ExtensionCancelled>());
      expect(await failureOf(rig.runtime.load(b)), isA<ExtensionCancelled>());
      await rig.runtime.prepareLinks();
      await rig.settle();
      expect(rig.requests, hasLength(before));
      await rig.runtime.setEnabled(true);
      await rig.loadThroughCall(a);
      expect(rig.loads, [rig.pathOf(a), rig.pathOf(b), rig.pathOf(a)]);
    });
  });

  group('the cap on calls (Ruling 2F-93)', () {
    test('a fan-out over ten plugins on a one-slot lane never has more than '
        'the cap of six loaded or loading, and is within it once its calls '
        'end', () async {
      final rig = cloudStreamRig(); // a lane of 1, low RAM: a cap of 6
      await rig.run(() async {
        final ids = [for (var i = 0; i < 10; i++) rig.register('P$i')];
        final scope = CallScope();
        final calls = [for (final id in ids) rig.search(id, scope: scope)];
        await rig.next('search');
        await rig.settle();
        expect(rig.loads, hasLength(6), reason: 'the seventh waits for room');
        expect(rig.requestsOf('search'), hasLength(1));
        rig.requestsOf('search').single.answer({'items': <Object?>[]});
        for (var i = 1; i < ids.length; i++) {
          (await rig.next('search')).answer({'items': <Object?>[]});
        }
        await Future.wait(calls);
        await rig.settle();
        expect(_peak(rig), 6);
        expect(_heldNow(rig), 6, reason: 'within the cap at the end');
        expect(rig.loads.toSet(), hasLength(10), reason: 'each loaded once');
        expect(rig.loads, hasLength(10));
      });
    });

    test("a call's load waits for room outside the lane: on a one-slot lane, "
        'a call whose plugin is held at the gate by six loaded plugins, each '
        'with a call queued, lets those run, then completes', () async {
      final rig = cloudStreamRig();
      await rig.run(() async {
        final loaded = [for (var i = 1; i <= 6; i++) rig.register('P$i')];
        final q = rig.register('Q');
        for (final id in loaded) {
          await rig.loadThroughCall(id);
        }
        // The one slot runs a call of P1, and each of the six has a call
        // queued: every one is in use.
        final running = rig.search(
          loaded.first,
          priority: CallPriority.sources,
        );
        final first = await rig.next('search', path: rig.pathOf(loaded.first));
        final queued = [
          for (final id in loaded)
            rig.search(id, query: 'queued', priority: CallPriority.sources),
        ];
        await rig.eventually(
          () => rig.scheduler.stats.queued(ExtensionLane.cloudstream) == 6,
        );
        // The person's call would run before those (onScreen); its plugin
        // waits for room at the gate instead, holding no place in the lane.
        final call = rig.search(q);
        await rig.settle();
        expect(rig.loads, isNot(contains(rig.pathOf(q))), reason: 'no room');
        expect(rig.scheduler.stats.queued(ExtensionLane.cloudstream), 6);
        first.answer(<String, Object?>{});
        await running;
        final served = <String>[];
        for (var i = 0; i < 7; i++) {
          final search = await rig.next('search');
          served.add(search.path!);
          search.answer({'from': search.path});
        }
        expect(await call, {'from': rig.pathOf(q)});
        await Future.wait(queued);
        expect(served.first, rig.pathOf(loaded.first));
        final loadQ = rig.requests.indexWhere(
          (r) => r.method == 'loadPlugin' && r.path == rig.pathOf(q),
        );
        final p1Done = rig.requests.lastIndexWhere(
          (r) => r.method == 'search' && r.path == rig.pathOf(loaded.first),
        );
        final unloadP1 = rig.requests.indexWhere(
          (r) => r.method == 'unloadPlugin',
        );
        expect(rig.unloads, [
          rig.pathOf(loaded.first),
        ], reason: 'P1 made room once its calls ended');
        expect(p1Done, lessThan(unloadP1));
        expect(unloadP1, lessThan(loadQ));
        expect(_peak(rig), 6);
      });
    });

    test(
      "loads waiting for room go by their call's priority, then by "
      'arrival; a cancel leaves the gate at once, and loads nothing',
      () async {
        final rig = cloudStreamRig(lane: 6);
        await rig.run(() async {
          final busy = [for (var i = 1; i <= 6; i++) rig.register('P$i')];
          final [x, y, w, z] = [
            for (final n in ['X', 'Y', 'W', 'Z']) rig.register(n),
          ];
          final running = [for (final id in busy) rig.search(id)];
          final held = [
            for (final id in busy)
              await rig.next('search', path: rig.pathOf(id)),
          ];
          final later = rig.search(x, priority: CallPriority.background);
          final sooner = rig.search(y, priority: CallPriority.sources);
          final scope = CallScope();
          final cancelled = failureOf(rig.search(w, scope: scope));
          final soonest = rig.search(z);
          await rig.settle();
          expect(rig.loads, hasLength(6), reason: 'four wait for room');
          scope.cancel();
          expect(await cancelled, isA<ExtensionCancelled>());
          for (final (i, search) in held.indexed) {
            search.answer(<String, Object?>{});
            await running[i];
            if (i < 3) await rig.eventually(() => rig.loads.length == 7 + i);
          }
          for (final id in [z, y, x]) {
            (await rig.next(
              'search',
              path: rig.pathOf(id),
            )).answer({'from': id.id});
          }
          await Future.wait([later, sooner, soonest]);
          expect(rig.loads.skip(6), [
            rig.pathOf(z),
            rig.pathOf(y),
            rig.pathOf(x),
          ]);
          expect(rig.loads, isNot(contains(rig.pathOf(w))));
        });
      },
    );

    test('what passed the cap while in use comes back to it as the uses end: '
        'the least recently used plugin not in use unloads', () async {
      final rig = cloudStreamRig();
      await rig.run(() async {
        final ids = [
          for (var i = 1; i <= 7; i++) rig.register('S$i', hasSettings: true),
        ];
        final screens = [
          for (final id in ids) await rig.runtime.openSettings(id),
        ];
        expect(
          rig.loads,
          hasLength(7),
          reason:
              "a screen's load is no call's, and each screen keeps its "
              'plugin in use',
        );
        expect(rig.unloads, isEmpty);
        for (final (i, id) in ids.indexed) {
          rig.engine.emit({
            'event': 'uiClosed',
            'session': screens[i].id,
            'plugin': rig.pathOf(id),
            'reason': 'closed',
            'actions': 0,
          });
          await screens[i].done.timeout(const Duration(seconds: 5));
        }
        await rig.eventually(() => rig.unloads.isNotEmpty);
        await rig.settle();
        expect(rig.unloads, [rig.pathOf(ids.first)]);
        expect(_heldNow(rig), 6);
      });
    });

    test(
      "a plugin's links are never held at the gate, though extractor-only "
      'plugins fill the cap: the links keep them in use from before they '
      "load to the links' end, and the set comes back to the cap after",
      () async {
        final rig = cloudStreamRig(lane: 2);
        await rig.run(() async {
          final a = rig.register('A');
          final b = rig.register('B');
          final extractors = [
            for (var i = 1; i <= 6; i++)
              rig.register('E$i', providers: const [], extractors: 1),
          ];
          await rig.loadThroughCall(b);
          final busy = rig.search(b);
          final held = await rig.next('search', path: rig.pathOf(b));
          final provider = rig.runtime.providers().firstWhere(
            (p) => p.plugin == a,
          );
          final links = provider.loadStreams(
            CloudStreamTokens.episode('d'),
            scope: CallScope(),
          );
          final request = await rig.next('loadLinks');
          expect(rig.loads, [
            rig.pathOf(b),
            for (final id in extractors) rig.pathOf(id),
            rig.pathOf(a),
          ]);
          expect(
            rig.unloads,
            isEmpty,
            reason: 'the extractor-only plugins stay in use until the links',
          );
          request.answer({'links': <Object?>[]});
          await links;
          await rig.eventually(() => rig.unloads.length == 2);
          held.answer(<String, Object?>{});
          await busy;
          await rig.settle();
          expect(
            rig.unloads,
            [rig.pathOf(extractors[0]), rig.pathOf(extractors[1])],
            reason:
                'the extractor-only plugins first: the plugin played from '
                'stays the most recently used (Ruling 2F-99)',
          );
          expect(_heldNow(rig), 6);
        });
      },
    );

    test('a run its caller gave up on, which the engine never ends, holds no '
        "room under the cap past the scheduler's grace: a later search is "
        'served, and what the run keeps in use stays loaded until it ends '
        '(Ruling 2F-101)', () async {
      final rig = cloudStreamRig(lane: 2);
      await rig.run(() async {
        final a = rig.register('A');
        final b = rig.register('B');
        for (var i = 1; i <= 6; i++) {
          rig.register('E$i', providers: const [], extractors: 1);
        }
        final provider = rig.runtime.providers().firstWhere(
          (p) => p.plugin == a,
        );
        // The engine never ends this loadLinks: its cancel comes too early,
        // twice.
        rig.cancelsOvertaken = 2;
        final scope = CallScope();
        final links = failureOf(
          provider.loadStreams(CloudStreamTokens.episode('d'), scope: scope),
        );
        final stuck = await rig.next('loadLinks');
        scope.cancel();
        expect(await links, isA<ExtensionCancelled>());
        await rig.time.advance(const Duration(seconds: 30));
        await rig.settle();
        final search = rig.search(b);
        (await rig.next('search', path: rig.pathOf(b))).answer({'from': 'B'});
        expect(await search, {'from': 'B'});
        expect(stuck.answered, isFalse);
        expect(rig.unloads, isEmpty, reason: 'the stuck run keeps its own');
        stuck.answer({'links': <Object?>[]});
        await rig.eventually(() => _heldNow(rig) == 6);
        expect(rig.unloads, hasLength(2), reason: 'the cap, once it ended');
      });
    });

    test('a call that waits at the gate for room no use frees ends at its own '
        'timeout, as it would on the lane, never reaching it; room that comes '
        'after loads nothing for it (Ruling 2F-101)', () async {
      final rig = cloudStreamRig();
      await rig.run(() async {
        final ids = [
          for (var i = 1; i <= 6; i++) rig.register('S$i', hasSettings: true),
        ];
        // Six open screens keep the cap's six plugins in use.
        final screens = [
          for (final id in ids) await rig.runtime.openSettings(id),
        ];
        final g = rig.register('G');
        var ended = false;
        final call = failureOf(rig.search(g)).whenComplete(() => ended = true);
        await rig.time.advance(const Duration(seconds: 389));
        await rig.settle();
        expect(ended, isFalse);
        await rig.time.advance(const Duration(seconds: 1));
        await rig.settle();
        expect(ended, isTrue, reason: "a search's 60 s, hold and margin");
        expect(
          await call,
          isA<ExtensionTimedOut>().having(
            (f) => f.after,
            'after',
            const Duration(seconds: 390),
          ),
        );
        expect(rig.scheduler.calls, isEmpty);
        rig.engine.emit({
          'event': 'uiClosed',
          'session': screens.first.id,
          'plugin': rig.pathOf(ids.first),
          'reason': 'closed',
          'actions': 0,
        });
        await screens.first.done.timeout(const Duration(seconds: 5));
        await rig.settle();
        expect(rig.loads, isNot(contains(rig.pathOf(g))));
      });
    });

    test("a person's title call is never held at the gate behind "
        "lower-priority calls that hold the cap: its load makes what room it "
        'can, it runs before them, and the trim restores the cap after '
        '(Ruling 2F-101)', () async {
      final rig = cloudStreamRig(); // a lane of 1, low RAM: a cap of 6
      await rig.run(() async {
        final busy = [for (var i = 1; i <= 6; i++) rig.register('P$i')];
        final q = rig.register('Q');
        for (final id in busy) {
          await rig.loadThroughCall(id);
        }
        // Two background calls each, as a background refresh makes: the
        // first runs, the other eleven wait in the lane.
        final background = [
          for (final id in busy)
            for (var n = 0; n < 2; n++)
              rig.search(id, query: 'bg$n', priority: CallPriority.background),
        ];
        final first = await rig.next('search', path: rig.pathOf(busy.first));
        final person = rig.search(q, method: 'load');
        await rig.next('loadPlugin', path: rig.pathOf(q));
        await rig.eventually(
          () => rig.scheduler.stats.queued(ExtensionLane.cloudstream) == 12,
        );
        first.answer({'items': <Object?>[]});
        final title = await rig.next('load');
        expect(
          [
            for (final r in rig.requestsOf('search'))
              if ('${r.params['query']}'.startsWith('bg')) r.answered,
          ],
          [true],
          reason: 'of the background calls, only the one that was running',
        );
        title.answer({'name': 'Q'});
        expect(await person, {'name': 'Q'});
        for (var i = 1; i < background.length; i++) {
          (await rig.next('search')).answer({'items': <Object?>[]});
        }
        await Future.wait(background);
        await rig.eventually(() => _heldNow(rig) == 6);
        expect(_peak(rig), 7, reason: 'past the cap by the title, a while');
      });
    });
  });

  test('after links over the cap, the plugin played from stays the most '
      'recently used: the trim takes an extractor-only plugin, never the '
      "call's own plugin first (Ruling 2F-99)", () async {
    final rig = cloudStreamRig();
    await rig.run(() async {
      final a = rig.register('A');
      final extractors = [
        for (var i = 1; i <= 6; i++)
          rig.register('E$i', providers: const [], extractors: 1),
      ];
      final links = rig.runtime.providers().single.loadStreams(
        CloudStreamTokens.episode('d'),
        scope: CallScope(),
      );
      (await rig.next('loadLinks')).answer({'links': <Object?>[]});
      await links;
      await rig.eventually(() => rig.unloads.isNotEmpty);
      await rig.settle();
      expect(rig.unloads, [rig.pathOf(extractors.first)]);
      expect(_heldNow(rig), 6);
      await rig.loadThroughCall(a);
      expect(
        rig.loads.where((path) => path == rig.pathOf(a)),
        hasLength(1),
        reason: 'it stayed loaded',
      );
    });
  });

  test('a load past the cap first unloads the least recently used plugin not '
      'in use, and skips a busy one', () async {
    final rig = cloudStreamRig(lane: 2);
    await rig.run(() async {
      final ids = [for (final n in 'ABCDEF'.split('')) rig.register(n)];
      for (final id in ids) {
        await rig.loadThroughCall(id);
      }
      expect(rig.unloads, isEmpty, reason: 'six is the low cap');
      final busy = rig.search(ids.first);
      final held = await rig.next('search', path: rig.pathOf(ids.first));
      for (final id in ids.skip(1)) {
        await rig.loadThroughCall(id);
      }
      final g = rig.register('G');
      await rig.loadThroughCall(g);
      expect(rig.unloads, [rig.pathOf(ids[1])], reason: 'A is older, but busy');
      held.answer(<String, Object?>{});
      await busy;
    });
  });

  test('prepareLinks loads only the extractor-only plugins not loaded, and '
      'skips one with any remembered failure', () async {
    final rig = cloudStreamRig();
    await rig.run(() async {
      final e1 = rig.register('E1', providers: const [], extractors: 3);
      final e2 = rig.register('E2', providers: const [], extractors: 1);
      final broken = rig.register('E3', providers: const [], extractors: 1);
      final heavy = rig.register('E4', providers: const [], extractors: 1);
      final stuck = rig.register('E5', providers: const [], extractors: 1);
      rig
        ..register('P')
        ..register('U', providers: const []);
      rig.loadErrors
        ..[rig.pathOf(broken)] = ('java.lang.IllegalStateException', 'broken')
        ..[rig.pathOf(heavy)] = ('java.lang.OutOfMemoryError', 'Java heap')
        ..[rig.pathOf(stuck)] = (
          'java.util.concurrent.TimeoutException',
          'E5.cs3 did not finish loading in 120 s',
        );
      for (final failing in [broken, heavy, stuck]) {
        await failureOf(rig.runtime.load(failing));
      }
      await rig.runtime.load(e2);
      await rig.runtime.prepareLinks();
      expect(rig.loads, [
        for (final id in [broken, heavy, stuck, e2, e1]) rig.pathOf(id),
      ]);
      await rig.runtime.prepareLinks();
      await rig.settle();
      expect(rig.loads, hasLength(5), reason: 'loaded, or remembered failing');
    });
  });

  test('prepareLinks loads one plugin at a time', () async {
    final rig = cloudStreamRig();
    await rig.run(() async {
      final ids = [
        for (final n in ['E1', 'E2', 'E3'])
          rig.register(n, providers: const [], extractors: 1),
      ];
      rig.heldLoads.addAll(ids.map(rig.pathOf));
      var done = false;
      final preparing = rig.runtime.prepareLinks().then((_) => done = true);
      for (final (i, id) in ids.indexed) {
        final load = await rig.next('loadPlugin', path: rig.pathOf(id));
        await rig.settle();
        expect(rig.requestsOf('loadPlugin'), hasLength(i + 1), reason: 'one');
        expect(done, isFalse);
        rig.answerLoad(load);
      }
      await preparing;
      expect(rig.loads, [for (final id in ids) rig.pathOf(id)]);
    });
  });

  test("a load the engine's own bound timed out is remembered as a failed "
      'load is, with a load row: later calls fail at once, until a reload or '
      'a new version (Ruling 2F-28)', () async {
    final rig = cloudStreamRig();
    await rig.run(() async {
      const timedOut = (
        'java.util.concurrent.TimeoutException',
        'the plugin did not finish loading in 120 s',
      );
      final a = rig.register('A');
      rig.loadErrors[rig.pathOf(a)] = timedOut;
      final first = await failureOf(rig.search(a));
      expect(
        first,
        isA<ExtensionTimedOut>().having(
          (f) => f.after,
          'after',
          const Duration(seconds: 120),
        ),
      );
      await rig.settle();
      final row = rig.failures.rows.single;
      expect(row.id, a);
      expect(row.kind, ExtensionFailureKinds.load);
      expect(row.app, kRigAppVersion);
      expect(row.message, storedLoadFailure(first));
      expect(loadFaultOf(row.message).fault.code, CatalogFaultCode.timeout);
      expect(await failureOf(rig.search(a)), same(first));
      expect(await failureOf(rig.runtime.load(a)), same(first));
      expect(rig.loads, [rig.pathOf(a)], reason: 'it never loaded again');
      expect(rig.scheduler.calls, isEmpty);
      rig.loadErrors.clear();
      await rig.runtime.reloadAfresh(a);
      await rig.loadThroughCall(a);

      final b = rig.register('B');
      rig.loadErrors[rig.pathOf(b)] = timedOut;
      final second = await failureOf(rig.runtime.load(b));
      expect(await failureOf(rig.search(b)), same(second));
      rig.loadErrors.clear();
      rig.runtime.register(rig.source('B', version: 2));
      await rig.loadThroughCall(b);
      expect(rig.failures.rows, hasLength(2));
    });
  });

  test('a new version, or a reload, forgets an out-of-memory failure and its '
      'incident: the new version running out of memory writes its own row '
      '(Ruling 2F-30)', () async {
    final rig = cloudStreamRig();
    await rig.run(() async {
      final a = rig.register('A');
      rig.loadErrors[rig.pathOf(a)] = (
        'java.lang.OutOfMemoryError',
        'Java heap space',
      );
      final first = await failureOf(rig.search(a));
      expect(first, isA<ExtensionOutOfMemory>());
      await rig.settle();
      expect(rig.failures.rows, hasLength(1));
      expect(await failureOf(rig.search(a)), same(first), reason: 'at once');
      rig.runtime.register(rig.source('A', version: 2));
      final second = await failureOf(rig.search(a));
      expect(second, isA<ExtensionOutOfMemory>());
      expect(second, isNot(same(first)));
      await rig.settle();
      expect(rig.failures.rows, hasLength(2), reason: "version 2's own row");
      expect(
        await failureOf(rig.runtime.reloadAfresh(a)),
        isA<ExtensionOutOfMemory>(),
      );
      await rig.settle();
      expect(rig.failures.rows, hasLength(3), reason: "the reload's own row");
      expect(rig.loads, [rig.pathOf(a), rig.pathOf(a)]);
      expect(rig.requestsOf('reloadPlugin'), hasLength(1));
    });
  });

  test('a reload that finishes after an out-of-memory incident refused its '
      'plugin fails with that failure, as later calls do, and the '
      "incident's late event writes no second row", () async {
    final rig = cloudStreamRig(lane: 2);
    await rig.run(() async {
      final a = rig.register('A');
      await rig.loadThroughCall(a);
      final running = failureOf(rig.search(a));
      final search = await rig.next('search');
      rig.heldLoads.add(rig.pathOf(a));
      final reload = failureOf(rig.runtime.reloadAfresh(a));
      final held = await rig.next('reloadPlugin');
      search.fail(
        'java.lang.OutOfMemoryError',
        'Java heap space',
        outOfMemory: true,
        maxMemoryMb: 512,
      );
      final failure = await running;
      rig.answerLoad(held);
      expect(await reload, same(failure), reason: 'no success: it is refused');
      expect(rig.runtime.reloads(a), 0);
      rig.engine.emit({
        'event': 'outOfMemory',
        'plugin': rig.pathOf(a),
        'where': 'call',
        'maxMemoryMb': 512,
        'usedMemoryMb': 500,
      });
      await rig.heardEvents();
      await rig.settle();
      expect(rig.failures.rows, hasLength(1));
      expect(await failureOf(rig.search(a)), same(failure));
    });
  });

  test('a first load that finishes after an out-of-memory event refused its '
      'plugin fails with that failure, and the plugin unloads', () async {
    final rig = cloudStreamRig();
    await rig.run(() async {
      final b = rig.register('B');
      await rig.loadThroughCall(rig.register('A'));
      rig.heldLoads.add(rig.pathOf(b));
      final loading = failureOf(rig.runtime.load(b));
      final load = await rig.next('loadPlugin', path: rig.pathOf(b));
      rig.engine.emit({
        'event': 'outOfMemory',
        'plugin': rig.pathOf(b),
        'where': 'thread',
        'maxMemoryMb': 512,
        'usedMemoryMb': 511,
      });
      await rig.heardEvents();
      rig.answerLoad(load);
      expect(
        await loading,
        isA<ExtensionOutOfMemory>().having((f) => f.limitMb, 'limit', 512),
      );
      await rig.eventually(() => rig.unloads.contains(rig.pathOf(b)));
      expect(rig.failures.rows, hasLength(1));
    });
  });

  test(
    'a load failing after its plugin ran out of memory leaves the '
    'out-of-memory failure remembered, and writes no row of its own',
    () async {
      final rig = cloudStreamRig();
      await rig.run(() async {
        final a = rig.register('A');
        rig.heldLoads.add(rig.pathOf(a));
        final waiting = failureOf(rig.search(a));
        final load = await rig.next('loadPlugin');
        rig.engine.emit({
          'event': 'outOfMemory',
          'plugin': rig.pathOf(a),
          'where': 'thread',
          'maxMemoryMb': 512,
          'usedMemoryMb': 511,
        });
        await rig.heardEvents();
        load.fail('java.lang.IllegalStateException', 'broken');
        expect(
          await waiting,
          isA<ExtensionFailed>().having((f) => f.message, 'message', 'broken'),
        );
        await rig.settle();
        expect(rig.failures.rows, hasLength(1));
        expect(
          await failureOf(rig.search(a)),
          isA<ExtensionOutOfMemory>().having((f) => f.limitMb, 'limit', 512),
        );
      });
    },
  );

  test('setEnabled(false) returns once every unload has answered or after 10 '
      's, whichever comes first; an unload still pending goes on, and its '
      'failure is logged (Ruling 2F-31)', () async {
    final rig = cloudStreamRig();
    await rig.run(() async {
      final a = rig.register('A');
      final b = rig.register('B');
      await rig.loadThroughCall(a);
      await rig.loadThroughCall(b);
      rig.heldUnloads.add(rig.pathOf(b));
      var off = false;
      final switching = rig.runtime.setEnabled(false).then((_) => off = true);
      final held = await rig.next('unloadPlugin', path: rig.pathOf(b));
      await rig.settle();
      expect(off, isFalse, reason: "B's unload has not answered");
      expect(
        await failureOf(rig.search(a)),
        isA<ExtensionCancelled>(),
        reason: 'refused at once all the same',
      );
      await rig.time.advance(const Duration(seconds: 9));
      await rig.settle();
      expect(off, isFalse);
      await rig.time.advance(const Duration(seconds: 1));
      await rig.settle();
      expect(off, isTrue, reason: 'it returned at 10 s');
      await switching;
      held.fail('java.lang.IllegalStateException', 'unload refused late');
      await rig.eventually(
        () => rig.logs.any((line) => line.contains('unload refused late')),
      );
    });
  });

  test('a load the engine never answers is given up at its backstop: its '
      'calls fail ExtensionTimedOut, it is cancelled, and once the engine '
      'answers Cancelled it is unloaded', () async {
    final rig = cloudStreamRig();
    await rig.run(() async {
      final a = rig.register('A');
      rig.heldLoads.add(rig.pathOf(a));
      final ends = failureOf(rig.search(a));
      final load = await rig.next('loadPlugin');
      await rig.time.advance(const Duration(minutes: 9, seconds: 59));
      await rig.settle();
      expect(rig.requestsOf('cancel'), isEmpty);
      await rig.time.advance(const Duration(seconds: 1));
      expect(
        await ends,
        isA<ExtensionTimedOut>().having(
          (f) => f.after,
          'after',
          const Duration(minutes: 10),
        ),
      );
      expect((await rig.next('cancel')).params, {'id': load.id});
      await rig.eventually(() => rig.unloads.isNotEmpty);
      expect(rig.unloads, [rig.pathOf(a)]);
      expect(rig.scheduler.calls, isEmpty, reason: 'it never reached the lane');
      rig.heldLoads.clear();
      await rig.loadThroughCall(a);
      expect(rig.loads, [rig.pathOf(a), rig.pathOf(a)]);
      expect(rig.failures.rows, isEmpty, reason: 'no failed load');
    });
  });

  test('a reload is in use while it runs, so the idle tick leaves it; given '
      "up, it leaves its plugin out of the loaded set, the engine's Cancelled "
      'answer unloads it, and the next tick collects once and stops', () async {
    final rig = cloudStreamRig();
    await rig.run(() async {
      final a = rig.register('A');
      await rig.loadThroughCall(a);
      rig.heldLoads.add(rig.pathOf(a));
      final reload = failureOf(rig.runtime.reloadAfresh(a));
      final held = await rig.next('reloadPlugin');
      await rig.time.advance(const Duration(minutes: 10));
      expect(
        await reload,
        isA<ExtensionTimedOut>(),
        reason: 'its backstop, not the idle tick, ended it',
      );
      expect((await rig.next('cancel')).params, {'id': held.id});
      await rig.eventually(() => rig.unloads.isNotEmpty);
      await rig.settle();
      expect(rig.unloads, [rig.pathOf(a)]);
      expect(rig.requestsOf('gc'), isEmpty);
      await rig.time.advance(const Duration(minutes: 1));
      await rig.eventually(() => rig.requestsOf('gc').isNotEmpty);
      expect(rig.time.pending, isEmpty);
    });
  });

  group('for 2H (plan 2H-7)', () {
    test("a load tells the version of the source it loaded: the join's fence "
        'against an update', () async {
      final rig = cloudStreamRig();
      await rig.run(() async {
        final a = rig.register('A', version: 12);
        expect((await rig.runtime.load(a)).version, '12');
        rig.runtime.register(rig.source('A', version: 13, path: '/p/A@13.cs3'));
        expect((await rig.runtime.load(a)).version, '13');
      });
    });

    test("load's scope ends that caller's wait as ExtensionCancelled: the "
        'load goes on for its other waiters, uncancelled, and is heard on '
        'loads', () async {
      final rig = cloudStreamRig();
      await rig.run(() async {
        final a = rig.register('A');
        rig.heldLoads.add(rig.pathOf(a));
        final heard = <(ExtensionId, CloudStreamLoad)>[];
        final listening = rig.runtime.loads.listen(heard.add);
        final scope = CallScope();
        final cancelled = failureOf(rig.runtime.load(a, scope: scope));
        final other = rig.runtime.load(a);
        final load = await rig.next('loadPlugin');
        scope.cancel();
        expect(await cancelled, isA<ExtensionCancelled>());
        await rig.settle();
        expect(rig.requestsOf('cancel'), isEmpty, reason: 'the load goes on');
        rig.answerLoad(load);
        final loaded = await other;
        await rig.eventually(() => heard.isNotEmpty);
        expect(heard.single.$1, a);
        expect(heard.single.$2, same(loaded));
        final path = rig.pathOf(a);
        expect(rig.loads, [path]);
        // Cancelled before it asks: refused at once, and nothing more loads.
        rig.runtime.register(rig.source('A', version: 2, path: '/p/A@2.cs3'));
        expect(
          await failureOf(rig.runtime.load(a, scope: scope)),
          isA<ExtensionCancelled>(),
        );
        await rig.settle();
        expect(rig.loads, [path]);
        await listening.cancel();
      });
    });

    test("openSettings' scope ends the wait: one cancelled while its plugin "
        'loads ends at once, and the load goes on; one cancelled while the '
        'engine opens the screen ends at once too, and the screen it still '
        'opens is closed', () async {
      final rig = cloudStreamRig();
      await rig.run(() async {
        final a = rig.register('A', hasSettings: true);
        final path = rig.pathOf(a);
        rig.heldLoads.add(path);
        final scope = CallScope();
        final loading = failureOf(rig.runtime.openSettings(a, scope: scope));
        final load = await rig.next('loadPlugin');
        scope.cancel();
        expect(await loading, isA<ExtensionCancelled>());
        rig.answerLoad(load);
        await rig.runtime.load(a);
        expect(rig.loads, [path], reason: 'the one load went on');
        expect(rig.requestsOf('openSettings'), isEmpty);

        rig.held.add('openSettings');
        final second = CallScope();
        final opening = failureOf(rig.runtime.openSettings(a, scope: second));
        final open = await rig.next('openSettings');
        second.cancel();
        expect(await opening, isA<ExtensionCancelled>());
        // The engine isn't told, and the plugin stays until it has answered.
        rig.runtime.onMemoryPressure(MemoryPressureLevel.critical);
        await rig.settle();
        expect(rig.requestsOf('cancel'), isEmpty);
        expect(rig.unloads, isEmpty);
        open.answer({'session': 1});
        expect((await rig.next('closeUi')).params, {
          'session': 1,
          'force': true,
        });
        // Neither open keeps the plugin in use: pressure unloads it.
        rig.runtime.onMemoryPressure(MemoryPressureLevel.critical);
        await rig.eventually(() => rig.unloads.isNotEmpty);
        expect(rig.unloads, [path]);
      });
    });

    test('an old file is released only after its calls end (Review Focus '
        '5): a new version at a new path loads and answers while a call of '
        'the old one runs, and the old path comes on releasedFiles once the '
        'engine has answered its unload, never before', () async {
      final rig = cloudStreamRig(lane: 2);
      await rig.run(() async {
        final released = <String>[];
        final listening = rig.runtime.releasedFiles.listen(released.add);
        final a = rig.register('A');
        final before = rig.pathOf(a);
        await rig.loadThroughCall(a);
        final running = rig.search(a);
        final search = await rig.next('search', path: before);
        rig.runtime.register(rig.source('A', version: 2, path: '/p/A@2.cs3'));
        final fresh = rig.search(a);
        (await rig.next('search', path: '/p/A@2.cs3')).answer({'new': true});
        expect(await fresh, {'new': true});
        await rig.settle();
        expect(released, isEmpty, reason: 'its call runs on the old file');
        expect(rig.unloads, isEmpty);
        rig.heldUnloads.add(before);
        search.answer({'old': true});
        expect(await running, {'old': true});
        final unload = await rig.next('unloadPlugin', path: before);
        await rig.settle();
        expect(released, isEmpty, reason: 'not before the engine answers');
        unload.answer({'unloaded': true});
        await rig.eventually(() => released.isNotEmpty);
        await rig.settle();
        expect(released, [before]);
        await listening.cancel();
      });
    });

    test("an unregistered plugin's file is released: once the engine has "
        'answered its unload, or at once when no engine holds it', () async {
      final rig = cloudStreamRig();
      await rig.run(() async {
        final released = <String>[];
        final listening = rig.runtime.releasedFiles.listen(released.add);
        final a = rig.register('A');
        final pathA = rig.pathOf(a);
        await rig.loadThroughCall(a);
        rig.heldUnloads.add(pathA);
        rig.runtime.unregister(a);
        final unload = await rig.next('unloadPlugin', path: pathA);
        await rig.settle();
        expect(released, isEmpty, reason: 'not before the engine answers');
        unload.answer({'unloaded': true});
        await rig.eventually(() => released.isNotEmpty);
        expect(released, [pathA]);
        // Never loaded: no engine holds it.
        final b = rig.register('B');
        final pathB = rig.pathOf(b);
        rig.runtime.unregister(b);
        await rig.eventually(() => released.length == 2);
        expect(released.last, pathB);
        // Loaded on an engine that has died since: the death let it go.
        final c = rig.register('C');
        final pathC = rig.pathOf(c);
        await rig.loadThroughCall(c);
        rig.engine.die('engine exited with code 1');
        await rig.eventually(() => rig.reports.isNotEmpty);
        rig.runtime.unregister(c);
        await rig.eventually(() => released.length == 3);
        expect(released.last, pathC);
        expect(rig.unloads, [pathA], reason: 'nothing sent for B or C');
        await listening.cancel();
      });
    });
  });

  group('releases, fix round 1 (Ruling 2H-49)', () {
    /// What [rig]'s runtime releases, from now.
    List<String> releasedOf(CloudStreamRig rig) {
      final released = <String>[];
      final listening = rig.runtime.releasedFiles.listen(released.add);
      addTearDown(listening.cancel);
      return released;
    }

    test('a release waits for an unload the runtime sent on its own: '
        "memory pressure's unload is held, the plugin is unregistered, and "
        'its file comes once that unload is answered (P2a)', () async {
      final rig = cloudStreamRig();
      await rig.run(() async {
        final released = releasedOf(rig);
        final a = rig.register('A');
        final path = rig.pathOf(a);
        await rig.loadThroughCall(a);
        rig.heldUnloads.add(path);
        rig.runtime.onMemoryPressure(MemoryPressureLevel.critical);
        final unload = await rig.next('unloadPlugin', path: path);
        rig.runtime.unregister(a);
        await rig.settle();
        expect(released, isEmpty, reason: 'its unload is unanswered');
        expect(rig.unloads, [path], reason: 'the one unload');
        unload.answer({'unloaded': true});
        await rig.eventually(() => released.isNotEmpty);
        await rig.settle();
        expect(released, [path]);
      });
    });

    test('a release waits for an unload the runtime sent on its own: '
        "memory pressure's unload is held, an update comes at a new path, "
        'and the old file comes once that unload is answered (P2b)', () async {
      final rig = cloudStreamRig();
      await rig.run(() async {
        final released = releasedOf(rig);
        final a = rig.register('A');
        final before = rig.pathOf(a);
        await rig.loadThroughCall(a);
        rig.heldUnloads.add(before);
        rig.runtime.onMemoryPressure(MemoryPressureLevel.critical);
        final unload = await rig.next('unloadPlugin', path: before);
        rig.runtime.register(rig.source('A', version: 2, path: '/p/A@2.cs3'));
        await rig.settle();
        expect(released, isEmpty, reason: 'its unload is unanswered');
        unload.answer({'unloaded': true});
        await rig.eventually(() => released.isNotEmpty);
        await rig.settle();
        expect(released, [before]);
        expect((await rig.runtime.load(a)).version, '2');
      });
    });

    test('a load under way that an update replaces releases its file, once '
        'the engine has answered its unload (X3)', () async {
      final rig = cloudStreamRig();
      await rig.run(() async {
        final released = releasedOf(rig);
        final a = rig.register('A');
        final before = rig.pathOf(a);
        rig.heldLoads.add(before);
        final loading = rig.runtime.load(a);
        await rig.next('loadPlugin', path: before);
        rig.runtime.register(rig.source('A', version: 2, path: '/p/A@2.cs3'));
        await rig.eventually(() => released.isNotEmpty);
        expect(released, [before]);
        expect(rig.unloads, contains(before));
        expect((await loading).version, '2', reason: 'its waiter moved on');
      });
    });

    test(
      'a load still waiting for its engine to start, which an update '
      'replaces, releases its file at once: no engine holds it (X4)',
      () async {
        final rig = cloudStreamRig();
        await rig.run(() async {
          final released = releasedOf(rig);
          final a = rig.register('A');
          final before = rig.pathOf(a);
          rig.held.add('hello');
          final loading = rig.runtime.load(a);
          final hello = await rig.next('hello');
          rig.runtime.register(rig.source('A', version: 2, path: '/p/A@2.cs3'));
          await rig.eventually(() => released.isNotEmpty);
          expect(released, [before], reason: 'before the engine has started');
          hello.answer({'engine': '0.4.0', 'platform': 'fake'});
          expect((await loading).version, '2', reason: 'its waiter moved on');
          expect(rig.loads, ['/p/A@2.cs3']);
          expect(rig.unloads, isEmpty, reason: 'no engine held the old file');
        });
      },
    );

    test("an old version's file whose engine died before the plugin's calls "
        'ended is released, with no unload sent (X5)', () async {
      final rig = cloudStreamRig(lane: 2);
      await rig.run(() async {
        final released = releasedOf(rig);
        final a = rig.register('A');
        final before = rig.pathOf(a);
        await rig.loadThroughCall(a);
        final running = failureOf(rig.search(a));
        await rig.next('search', path: before);
        rig.runtime.register(rig.source('A', version: 2, path: '/p/A@2.cs3'));
        await rig.settle();
        expect(released, isEmpty, reason: 'its call runs on the old file');
        rig.engine.die('engine exited with code 1');
        expect(await running, isA<ExtensionCrashed>());
        await rig.eventually(() => released.isNotEmpty);
        expect(released, [before]);
        expect(rig.unloads, isEmpty, reason: 'its engine was gone');
      });
    });

    test("two unloads of one path in flight, unregister's own and the "
        "cancelled load's late one: its file comes only once both are "
        "answered (RP20, 2H-7's N1)", () async {
      final rig = cloudStreamRig();
      await rig.run(() async {
        final released = releasedOf(rig);
        final a = rig.register('A');
        final path = rig.pathOf(a);
        rig
          ..heldLoads.add(path)
          ..heldUnloads.add(path);
        final loading = failureOf(rig.runtime.load(a));
        await rig.next('loadPlugin', path: path);
        // Unregistered while it loads: unregister's own unload, then the
        // cancelled load's late answer unloads it again.
        rig.runtime.unregister(a);
        final first = await rig.next('unloadPlugin', path: path);
        final second = await rig.next('unloadPlugin', path: path);
        first.answer({'unloaded': true});
        await rig.settle();
        expect(released, isEmpty, reason: 'the second is unanswered');
        second.answer({'unloaded': false});
        await rig.eventually(() => released.isNotEmpty);
        await rig.settle();
        expect(released, [path]);
        expect(await loading, isA<ExtensionCancelled>());
      });
    });

    test('releasedFiles ends at close (X6)', () async {
      final rig = cloudStreamRig();
      await rig.run(() async {
        var ended = false;
        final listening = rig.runtime.releasedFiles.listen(
          null,
          onDone: () => ended = true,
        );
        rig.register('A');
        await rig.runtime.close();
        await rig.eventually(() => ended);
        await listening.cancel();
      });
    });
  });

  test('a load given up whose cancel came too early still ends: it is then '
      'unloaded, so the engine and the runtime agree', () async {
    final rig = cloudStreamRig();
    await rig.run(() async {
      final a = rig.register('A');
      rig.heldLoads.add(rig.pathOf(a));
      rig.cancelsOvertaken = 2;
      final ends = failureOf(rig.search(a));
      final load = await rig.next('loadPlugin');
      await rig.time.advance(const Duration(minutes: 10));
      expect(await ends, isA<ExtensionTimedOut>());
      await rig.next('cancel');
      await rig.next('cancel');
      await rig.settle();
      expect(rig.unloads, isEmpty);
      rig.answerLoad(load);
      await rig.eventually(() => rig.unloads.isNotEmpty);
      expect(rig.unloads, [rig.pathOf(a)]);
    });
  });

  group('the change signal (Ruling 2J-4)', () {
    /// A reader of [rig]'s signal that reads, at each event, the names of
    /// the providers the runtime lists.
    RegistryReader<List<String>> readerOf(CloudStreamRig rig) => RegistryReader(
      rig.runtime.registryChanged,
      () => [
        for (final provider in rig.runtime.providers()) provider.info.name,
      ],
    );

    test('registryChanged fires on a new registration, a switch change and a '
        'successful load', () async {
      final rig = cloudStreamRig();
      await rig.run(() async {
        final reader = readerOf(rig);
        final a = rig.register('A');
        expect(await reader.news(), [
          ['A'],
        ]);

        await rig.runtime.setEnabled(false);
        await rig.runtime.setEnabled(false);
        expect(await reader.news(), [
          ['A'],
        ], reason: 'once: the second left the switch as it was');
        await rig.runtime.setEnabled(true);
        expect(await reader.news(), hasLength(1));

        // A load that tells of more providers than the stored list.
        rig.loadedProviders[rig.pathOf(a)] = ['A', 'A Two'];
        await rig.runtime.load(a);
        expect(await reader.news(), [
          ['A', 'A Two'],
        ]);
        await rig.runtime.load(a);
        expect(await reader.news(), isEmpty, reason: 'loaded already');
        await rig.runtime.reloadAfresh(a);
        expect(await reader.news(), hasLength(1), reason: 'a reload loads');
      });
    });

    test('registryChanged fires on a changed source and an unregister, and not '
        'on an unchanged register, an unknown unregister or a failed '
        'load', () async {
      final rig = cloudStreamRig();
      await rig.run(() async {
        final reader = readerOf(rig);
        final a = rig.register('A');
        expect(await reader.news(), hasLength(1));

        // The same plugin, read again: equal, though not the same object.
        rig.runtime.register(rig.source('A'));
        expect(await reader.news(), isEmpty, reason: 'an unchanged register');

        rig.runtime.register(rig.source('A', version: 2));
        expect(await reader.news(), hasLength(1), reason: 'a new version');
        rig.runtime.register(rig.source('A', version: 2, path: '/new/A.cs3'));
        expect(await reader.news(), hasLength(1), reason: 'a new path');
        rig.runtime.register(
          rig.source(
            'A',
            version: 2,
            path: '/new/A.cs3',
            providers: ['A', 'A Two'],
          ),
        );
        expect(await reader.news(), [
          ['A', 'A Two'],
        ], reason: 'its stored providers, at the same version and path');
        rig.runtime.register(
          rig.source(
            'A',
            version: 2,
            path: '/new/A.cs3',
            providers: ['A', 'A Two'],
            hasSettings: true,
          ),
        );
        expect(
          await reader.news(),
          hasLength(1),
          reason: 'what a load told, kept: its settings screen',
        );

        rig.loadErrors[rig.pathOf(a)] = ('java.lang.LinkageError', 'broken');
        await failureOf(rig.runtime.load(a));
        expect(await reader.news(), isEmpty, reason: 'a failed load');

        rig.runtime.unregister(a);
        rig.runtime.unregister(a);
        expect(await reader.news(), [
          <String>[],
        ], reason: 'once: the second had nothing to take out');
      });
    });

    // Ruling 2J-35 (4): the comparison is the classes' one equality, and
    // each field it covers is pinned here.
    test('registryChanged fires on a change in any one field of the source '
        'or of a provider, and on its change back', () async {
      final rig = cloudStreamRig();
      await rig.run(() async {
        CloudStreamProviderInfo info({
          String name = 'A',
          String mainUrl = 'https://a.test',
          String? lang = 'en',
          List<String> types = const ['Movie'],
          bool hasMainPage = false,
          List<String> sections = const [],
        }) => CloudStreamProviderInfo(
          name: name,
          mainUrl: mainUrl,
          lang: lang,
          types: types,
          hasMainPage: hasMainPage,
          sections: sections,
        );
        CloudStreamPluginSource source({
          ExtensionId? id,
          String name = 'A',
          String version = '1',
          String repositoryUrl = 'https://repo.test/plugins.json',
          String filePath = '/data/cloudstream/plugins/A.cs3',
          String? url = 'https://repo.test/A.cs3',
          List<CloudStreamProviderInfo>? providers,
          int extractors = 0,
          bool? hasSettings,
          bool? hadSettings,
        }) => CloudStreamPluginSource(
          id: id ?? csId('A'),
          name: name,
          version: version,
          repositoryUrl: repositoryUrl,
          filePath: filePath,
          url: url,
          providers: providers ?? [info()],
          extractors: extractors,
          hasSettings: hasSettings,
          hadSettings: hadSettings,
        );

        // Equal in every field: equal, with equal hashes. Another id is
        // another plugin.
        expect(source(), source());
        expect(source().hashCode, source().hashCode);
        expect(source(id: csId('B')), isNot(source()));

        final changes = [
          ('name', source(name: 'A2')),
          ('version', source(version: '2')),
          ('repositoryUrl', source(repositoryUrl: 'https://b.test/repo.json')),
          ('filePath', source(filePath: '/data/cloudstream/plugins/A2.cs3')),
          ('url', source(url: null)),
          ('extractors', source(extractors: 1)),
          ('hasSettings', source(hasSettings: false)),
          ('hadSettings', source(hadSettings: false)),
          (
            'a provider more',
            source(
              providers: [
                info(),
                info(name: 'B'),
              ],
            ),
          ),
          ("a provider's name", source(providers: [info(name: 'A2')])),
          (
            "a provider's mainUrl",
            source(providers: [info(mainUrl: 'https://a2.test')]),
          ),
          ("a provider's lang", source(providers: [info(lang: 'hi')])),
          (
            "a provider's types",
            source(
              providers: [
                info(types: ['Movie', 'TvSeries']),
              ],
            ),
          ),
          (
            "a provider's hasMainPage",
            source(providers: [info(hasMainPage: true)]),
          ),
          (
            "a provider's sections",
            source(
              providers: [
                info(sections: ['Trending']),
              ],
            ),
          ),
        ];
        final reader = RegistryReader(
          rig.runtime.registryChanged,
          () => rig.runtime.sources.single,
        );
        rig.runtime.register(source());
        expect(await reader.news(), [source()]);
        for (final (field, changed) in changes) {
          expect(changed, isNot(source()), reason: field);
          rig.runtime.register(changed);
          expect(await reader.news(), [changed], reason: field);
          rig.runtime.register(source());
          expect(await reader.news(), [source()], reason: '$field, back');
        }
      });
    });

    // Ruling 2J-35 (4): the review's probe P4, for CloudStream.
    test(
      'an event comes after the call that fired it, never inside it',
      () async {
        final rig = cloudStreamRig();
        await rig.run(() async {
          final reader = readerOf(rig);
          rig.register('A');
          expect(reader.heard, 0, reason: 'nothing inside register');
          expect(await reader.news(), hasLength(1));
          final switching = rig.runtime.setEnabled(false);
          expect(reader.heard, 1, reason: 'nothing inside setEnabled');
          await switching;
          expect(await reader.news(), hasLength(1));
        });
      },
    );

    test('the signal closes with the runtime', () async {
      final rig = cloudStreamRig();
      await rig.run(() async {
        final reader = readerOf(rig);
        final a = rig.register('A');
        expect(await reader.news(), hasLength(1));

        await rig.runtime.close();
        await pumpEventQueue();
        expect(reader.ended, isTrue);
        // The plugin it still holds, unregistered, a registration and the
        // switch.
        rig.runtime.unregister(a);
        rig.register('B');
        await rig.runtime.setEnabled(false);
        expect(await reader.news(), isEmpty, reason: 'nothing fires after');
      });
    });
  });
}
