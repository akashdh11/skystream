// The CloudStream runtime as an ExtensionRuntime (plan 2F-5, Rulings 2F-1 and
// 2F-5): critical memory pressure, the idle tick and its one gc, hooks that
// return at once, and the Java heap's figures; and an engine that outlives
// its runtime, as Android's and iOS's does (Ruling 2F-95): what it kept is
// unloaded at a start, and what a runtime loaded at its close. Each test runs
// the client's real worker isolate, with the engine played by the rig
// (cloudstream_rig.dart), and the idle time on the rig's clock. The test
// binding is there for a process-wide engine's client, which sets the
// channel's handler as Android's and iOS's does.
@Timeout(Duration(seconds: 60))
library;

import 'package:cs3_engine/cs3_engine.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_extensions/sky_extensions.dart';

import 'cloudstream_rig.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('it is an ExtensionRuntime named cloudstream, which a RuntimeHub '
      'reaches', () async {
    final rig = cloudStreamRig();
    expect(rig.runtime, isA<ExtensionRuntime>());
    expect(rig.runtime.name, 'cloudstream');
    await rig.run(() async {
      final a = rig.register('A');
      await rig.loadThroughCall(a);
      (RuntimeHub()..add(rig.runtime)).onMemoryPressure(
        MemoryPressureLevel.critical,
      );
      await rig.eventually(() => rig.unloads.isNotEmpty);
      expect(rig.unloads, [rig.pathOf(a)]);
    });
  });

  test('critical pressure unloads only the plugins not in use, then calls gc; '
      'background pressure frees nothing', () async {
    final rig = cloudStreamRig(lane: 2);
    await rig.run(() async {
      final a = rig.register('A');
      final b = rig.register('B');
      final c = rig.register('C');
      for (final id in [a, b, c]) {
        await rig.loadThroughCall(id);
      }
      final busy = rig.search(b);
      final held = await rig.next('search', path: rig.pathOf(b));
      rig.runtime.onMemoryPressure(MemoryPressureLevel.background);
      await rig.settle();
      expect(rig.unloads, isEmpty);
      expect(rig.requestsOf('gc'), isEmpty);
      rig.runtime.onMemoryPressure(MemoryPressureLevel.critical);
      await rig.eventually(() => rig.requestsOf('gc').isNotEmpty);
      expect(rig.unloads, [rig.pathOf(a), rig.pathOf(c)]);
      final gc = rig.requests.indexOf(rig.requestsOf('gc').single);
      for (final unload in rig.requestsOf('unloadPlugin')) {
        expect(rig.requests.indexOf(unload), lessThan(gc));
      }
      held.answer(<String, Object?>{});
      await busy;
      await rig.loadThroughCall(b);
      expect(
        rig.loads.where((path) => path == rig.pathOf(b)),
        hasLength(1),
        reason: 'B stayed loaded',
      );
    });
  });

  test('a plugin whose call waits in the queue is in use: critical pressure '
      'keeps it', () async {
    final rig = cloudStreamRig(lane: 1);
    await rig.run(() async {
      final a = rig.register('A');
      final b = rig.register('B');
      final c = rig.register('C');
      for (final id in [a, b, c]) {
        await rig.loadThroughCall(id);
      }
      final running = rig.search(b);
      final held = await rig.next('search', path: rig.pathOf(b));
      final queued = rig.search(a);
      await rig.eventually(
        () => rig.scheduler.stats.queued(ExtensionLane.cloudstream) == 1,
      );
      rig.runtime.onMemoryPressure(MemoryPressureLevel.critical);
      await rig.eventually(() => rig.requestsOf('gc').isNotEmpty);
      expect(rig.unloads, [rig.pathOf(c)]);
      held.answer(<String, Object?>{});
      await running;
      (await rig.next('search', path: rig.pathOf(a))).answer({'ok': true});
      expect(await queued, {'ok': true});
      expect(
        rig.loads.where((path) => path == rig.pathOf(a)),
        hasLength(1),
        reason: 'A was never unloaded',
      );
    });
  });

  test('the idle tick, a timer only while anything is loaded, unloads at 10 '
      'minutes and calls gc once when nothing is left', () async {
    final rig = cloudStreamRig();
    await rig.run(() async {
      final a = rig.register('A');
      final b = rig.register('B');
      expect(rig.time.pending, isEmpty, reason: 'nothing is loaded');
      await rig.loadThroughCall(a);
      expect(rig.time.pending, [const Duration(minutes: 1)]);
      await rig.time.advance(const Duration(minutes: 5));
      await rig.loadThroughCall(b);
      expect(rig.time.pending, [const Duration(minutes: 1)], reason: 'one');
      await rig.time.advance(const Duration(minutes: 4, seconds: 59));
      await rig.settle();
      expect(rig.unloads, isEmpty);
      await rig.time.advance(const Duration(seconds: 1));
      await rig.eventually(() => rig.unloads.isNotEmpty);
      await rig.settle();
      expect(rig.unloads, [rig.pathOf(a)]);
      expect(rig.requestsOf('gc'), isEmpty, reason: 'B is still loaded');
      await rig.time.advance(const Duration(minutes: 5));
      await rig.eventually(() => rig.requestsOf('gc').isNotEmpty);
      expect(rig.unloads, [rig.pathOf(a), rig.pathOf(b)]);
      expect(rig.time.pending, isEmpty, reason: 'the tick stops when empty');
      await rig.time.advance(const Duration(minutes: 30));
      await rig.settle();
      expect(rig.requestsOf('gc'), hasLength(1));
      await rig.loadThroughCall(a);
      expect(rig.time.pending, [const Duration(minutes: 1)], reason: 'again');
    });
  });

  test('each hook returns in under 1 ms, leaving the engine work running; '
      'pause and resume do nothing; an engine that fails the work is only '
      'logged', () async {
    const bound = Duration(milliseconds: 1);
    final rig = cloudStreamRig();
    await rig.run(() async {
      final ids = [for (final n in 'ABCD'.split('')) rig.register(n)];
      for (final id in ids) {
        await rig.loadThroughCall(id);
      }
      Duration timed(void Function() hook) {
        final watch = Stopwatch()..start();
        hook();
        return watch.elapsed;
      }

      // The fastest of three runs: the first run of any code compiles it, and
      // a busy machine can stall any one run. A hook that waited on the
      // engine would miss the bound every time.
      Duration fastest(void Function() hook) =>
          [for (var i = 0; i < 3; i++) timed(hook)]
              .reduce((a, b) => a < b ? a : b);
      final before = rig.requests.length;
      expect(fastest(rig.runtime.pause), lessThan(bound));
      expect(fastest(rig.runtime.resume), lessThan(bound));
      expect(
        fastest(
          () => rig.runtime.onMemoryPressure(MemoryPressureLevel.background),
        ),
        lessThan(bound),
      );
      await rig.settle();
      expect(rig.requests, hasLength(before), reason: 'they did nothing');
      // Critical pressure has work each time only once its plugins are back.
      var critical = const Duration(days: 1);
      for (var round = 1; round <= 3; round++) {
        if (round > 1) {
          for (final id in ids) {
            await rig.loadThroughCall(id);
          }
        }
        if (round == 3) {
          rig.failing['unloadPlugin'] = (
            'java.lang.IllegalStateException',
            'unload refused',
          );
          rig.failing['gc'] = ('java.lang.IllegalStateException', 'gc refused');
        }
        final took = timed(
          () => rig.runtime.onMemoryPressure(MemoryPressureLevel.critical),
        );
        if (took < critical) critical = took;
        await rig.eventually(() => rig.requestsOf('gc').length == round);
      }
      expect(critical, lessThan(bound));
      expect(rig.requestsOf('unloadPlugin'), hasLength(12));
      await rig.settle();
      expect(rig.logs.where((l) => l.contains('unload refused')), hasLength(4));
      expect(rig.logs.where((l) => l.contains('gc refused')), hasLength(1));
    });
  });

  group('an engine that outlives its runtime (Ruling 2F-95)', () {
    test('an engine whose hello says it has plugins loaded, as a process-wide '
        'one a runtime before left them in does, is told to unload every '
        'registered plugin before the first load; 10 s at most, the rest '
        'going on, each failure logged by its label', () async {
      final rig = cloudStreamRig();
      await rig.run(() async {
        rig.helloPlugins = 3;
        final ids = [
          for (final n in ['A', 'B', 'C']) rig.register(n),
        ];
        rig.heldUnloads.add(rig.pathOf(ids.last));
        final call = rig.search(ids.first);
        final held = await rig.next('unloadPlugin', path: rig.pathOf(ids.last));
        await rig.settle();
        expect(rig.unloads, [for (final id in ids) rig.pathOf(id)]);
        expect(rig.loads, isEmpty, reason: 'the start waits for the unloads');
        await rig.time.advance(const Duration(seconds: 9));
        await rig.settle();
        expect(rig.loads, isEmpty, reason: 'within its 10 s');
        await rig.time.advance(const Duration(seconds: 1));
        (await rig.next('search')).answer({'ok': true});
        expect(await call, {'ok': true});
        expect(rig.loads, [rig.pathOf(ids.first)]);
        held.fail('java.lang.IllegalStateException', 'unload refused');
        await rig.eventually(
          () => rig.logs.any(
            (line) => line.startsWith('${ids.last.label}: its unload failed'),
          ),
        );
      });
    });

    test('an engine whose hello has no plugins loaded is told nothing more '
        'at its start', () async {
      final rig = cloudStreamRig();
      await rig.run(() async {
        rig.helloPlugins = 0;
        final a = rig.register('A');
        rig.register('B');
        await rig.loadThroughCall(a);
        await rig.settle();
        expect(rig.unloads, isEmpty);
      });
    });

    test("on a process-wide engine, as Android's and iOS's is, close also "
        "force-closes the runtime's screens and unloads what it loaded, "
        'before its client closes', () async {
      final rig = cloudStreamRig(processWide: true);
      await rig.run(() async {
        final a = rig.register('A');
        final b = rig.register('B');
        rig.register('C');
        await rig.loadThroughCall(a);
        await rig.loadThroughCall(b);
        rig.engine.emit({
          'event': 'uiOpened',
          'session': 4,
          'plugin': rig.pathOf(a),
          'why': 'waiting',
        });
        await rig.heardEvents();
        final engine = rig.engine;
        await rig.runtime.close();
        final closes = [
          for (final request in engine.requests)
            if (request.method == 'closeUi') request,
        ];
        final unloads = [
          for (final request in engine.requests)
            if (request.method == 'unloadPlugin') request,
        ];
        expect(
          [for (final r in closes) r.params],
          [
            {'session': 4, 'force': true},
          ],
        );
        expect([
          for (final r in unloads) r.path,
        ], unorderedEquals([rig.pathOf(a), rig.pathOf(b)]));
        for (final request in [...closes, ...unloads]) {
          expect(request.answered, isTrue, reason: 'before the client closed');
        }
        for (final unload in unloads) {
          expect(
            engine.requests.indexOf(unload),
            greaterThan(engine.requests.indexOf(closes.single)),
            reason: 'the screens first',
          );
        }
        await rig.eventually(() => engine.closed);
      });
    });

    test(
      "a desktop engine goes with its client: close tells it nothing",
      () async {
        final rig = cloudStreamRig();
        await rig.run(() async {
          final a = rig.register('A');
          await rig.loadThroughCall(a);
          rig.engine.emit({
            'event': 'uiOpened',
            'session': 4,
            'plugin': rig.pathOf(a),
            'why': 'waiting',
          });
          await rig.heardEvents();
          final engine = rig.engine;
          final sent = engine.requests.length;
          await rig.runtime.close();
          await rig.eventually(() => engine.closed);
          expect(engine.requests, hasLength(sent));
        });
      },
    );
  });

  test("memory() reads the engine's heap, and starts no engine", () async {
    final rig = cloudStreamRig();
    await rig.run(() async {
      expect(await rig.runtime.memory(), isNull);
      expect(rig.starts, 0);
      final a = rig.register('A');
      await rig.loadThroughCall(a);
      expect(
        await rig.runtime.memory(),
        const Cs3Memory(maxMb: 512, usedMb: 64, totalMb: 128),
      );
    });
  });
}
