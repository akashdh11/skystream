// The perf suites' report and waits, on the host under PerfBinding, the binding
// the suites install. Its count of frame requests also shows that a wait never
// pumps, since a pump asks for a frame.

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../integration_test/perf/support/perf_binding.dart';
import '../../integration_test/perf/support/perf_report.dart';

/// Fails with a [TestFailure] whose message matches [message].
Matcher _failsWith(Object message) =>
    throwsA(isA<TestFailure>().having((e) => e.message, 'message', message));

/// Runs [body], and returns what it printed.
List<String> _printed(void Function() body) {
  final lines = <String>[];
  runZoned(
    body,
    zoneSpecification: ZoneSpecification(
      print: (_, _, _, line) => lines.add(line),
    ),
  );
  return lines;
}

void main() {
  final binding = PerfBinding.ensureInitialized();
  // The integration binding reports the results to its native side once the
  // tests end. The host has none.
  binding.defaultBinaryMessenger.setMockMethodCallHandler(
    const MethodChannel('plugins.flutter.io/integration_test'),
    (_) async => null,
  );
  tearDown(() => binding.reportData = null);

  group('reportPerf', () {
    test('merges each name into reportData, and prints a PERF line', () {
      binding.reportData = {'screenshots': <Object?>[]};
      final printed = _printed(() {
        reportPerf(binding, 'idle_kit', {'requests_5s': 0});
        reportPerf(binding, 'key_to_focus', {'p90_ms': 12.5, 'max_ms': 31});
        reportPerf(binding, 'idle_kit', {'requests_1s': 2});
      });
      expect(binding.reportData, {
        'screenshots': <Object?>[],
        'idle_kit': {'requests_5s': 0, 'requests_1s': 2},
        'key_to_focus': {'p90_ms': 12.5, 'max_ms': 31},
      });
      expect(printed, [
        'PERF {"name":"idle_kit","requests_5s":0}',
        'PERF {"name":"key_to_focus","p90_ms":12.5,"max_ms":31}',
        'PERF {"name":"idle_kit","requests_1s":2}',
      ]);
    });

    test('a metric reported again under its name takes the new value', () {
      _printed(() {
        reportPerf(binding, 'decode', {'urls': 40});
        reportPerf(binding, 'decode', {'urls': 50});
      });
      expect(binding.reportData, {
        'decode': {'urls': 50},
      });
    });

    test('refuses a metric called name, which the PERF line takes', () {
      expect(
        () => reportPerf(binding, 'startup', {'name': 1}),
        throwsArgumentError,
      );
      expect(binding.reportData, isNull);
    });

    test('prints the line itself, so a silenced debugPrint loses nothing', () {
      // The line goes through print, which isn't throttled and doesn't depend
      // on the app's logging set-up, as debugPrint does. Silencing debugPrint
      // here stands for any set-up that replaces it.
      final debugPrintBefore = debugPrint;
      debugPrint = (String? message, {int? wrapWidth}) {};
      addTearDown(() => debugPrint = debugPrintBefore);
      expect(
        _printed(() => reportPerf(binding, 'startup', {'first_frame_ms': 12})),
        ['PERF {"name":"startup","first_frame_ms":12}'],
      );
    });
  });

  group('expectAnimationsOn', () {
    /// A screen whose animations are off under Reduce Motion, as a device
    /// with its animation scale at 0 has them.
    Widget screen({required bool reduceMotion}) => MediaQuery(
      data: MediaQueryData(disableAnimations: reduceMotion),
      child: const Text('shell', textDirection: TextDirection.ltr),
    );

    testWidgets('passes while animations are on', (tester) async {
      await tester.pumpWidget(screen(reduceMotion: false));
      expectAnimationsOn(tester, find.text('shell'));
      expectAnimationsOn(tester, find.text('shell'), why: 'it would fail');
    }, timeout: const Timeout(Duration(seconds: 30)));

    testWidgets('fails under Reduce Motion, saying what the run would get '
        'wrong, and how to keep animations on', (tester) async {
      await tester.pumpWidget(screen(reduceMotion: true));
      expect(
        () => expectAnimationsOn(tester, find.text('shell')),
        _failsWith(
          contains(
            'Reduce Motion is on, so this run would measure fades. Keep '
            'disable-animations: false (perf.yml).',
          ),
        ),
      );
      expect(
        () => expectAnimationsOn(
          tester,
          find.text('shell'),
          why: 'an animation it stops would read as idle',
        ),
        _failsWith(
          contains(
            'Reduce Motion is on, so an animation it stops would read as '
            'idle. Keep disable-animations: false (perf.yml).',
          ),
        ),
      );
    }, timeout: const Timeout(Duration(seconds: 30)));
  });

  group('waitForIdle', () {
    testWidgets(
      'returns once nothing asks for a frame for quiet; never pumps',
      (tester) async {
        await tester.pumpWidget(
          const MaterialApp(home: Center(child: Text('static'))),
        );
        await waitForIdle(binding, quiet: const Duration(milliseconds: 200));
        final before = binding.requests.total;
        final clock = Stopwatch()..start();
        await waitForIdle(binding, quiet: const Duration(milliseconds: 300));
        expect(
          clock.elapsed,
          greaterThanOrEqualTo(const Duration(milliseconds: 300)),
        );
        expect(
          binding.requests.total,
          before,
          reason: 'a pump asks for a frame',
        );
      },
      timeout: const Timeout(Duration(seconds: 30)),
    );

    testWidgets(
      'fails at its timeout while an animation runs, with the count',
      (tester) async {
        await tester.pumpWidget(
          const MaterialApp(home: Center(child: CircularProgressIndicator())),
        );
        final before = binding.requests.total;
        await expectLater(
          waitForIdle(
            binding,
            quiet: const Duration(milliseconds: 200),
            timeout: const Duration(milliseconds: 600),
          ),
          _failsWith(
            predicate<String>((message) {
              final count = RegExp(
                r'^Not idle within 0\.6 s: (\d+) frame requests in that time',
              ).firstMatch(message);
              if (count == null) return false;
              final n = int.parse(count[1]!);
              return n > 0 && n <= binding.requests.total - before;
            }, 'gives the frame requests made while it waited'),
          ),
        );
      },
      timeout: const Timeout(Duration(seconds: 30)),
    );

    // Plan 3E (Ruling 3E-69): a suite's wait names what it waits for, as
    // home_idle_test's for Home at rest before its rotating window.
    testWidgets('names what it waited for at its timeout, when given', (
      tester,
    ) async {
      await tester.pumpWidget(
        const MaterialApp(home: Center(child: CircularProgressIndicator())),
      );
      await expectLater(
        waitForIdle(
          binding,
          quiet: const Duration(milliseconds: 200),
          timeout: const Duration(milliseconds: 600),
          what: 'Home at rest',
        ),
        _failsWith(
          startsWith('Not idle within 0.6 s, waiting for Home at rest: '),
        ),
      );
    }, timeout: const Timeout(Duration(seconds: 30)));

    testWidgets('quiet counts from the last frame request', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(home: Center(child: Text('static'))),
      );
      await waitForIdle(binding, quiet: const Duration(milliseconds: 200));
      // For 400 ms each frame asks for the next, with no transient callback.
      // The bound counts from the last request the counter saw, not from the
      // 400 ms: a raster stall ends the requests early while the timer, on
      // the UI thread, still fires on time.
      final clock = Stopwatch()..start();
      var lastAsk = Duration.zero;
      var asking = true;
      void ask(Duration _) {
        if (!asking) return;
        binding.addPostFrameCallback(ask);
        final before = binding.requests.total;
        binding.scheduleFrame();
        if (binding.requests.total != before) lastAsk = clock.elapsed;
      }

      ask(Duration.zero);
      final stop = Timer(
        const Duration(milliseconds: 400),
        () => asking = false,
      );
      // A failure before the timer fires must not leave ask() asking for a
      // frame on every frame: the next test's wait for idle would fail at its
      // timeout, far from the cause.
      addTearDown(() {
        stop.cancel();
        asking = false;
      });
      await waitForIdle(binding, quiet: const Duration(milliseconds: 300));
      expect(
        clock.elapsed,
        greaterThanOrEqualTo(lastAsk + const Duration(milliseconds: 300)),
      );
    }, timeout: const Timeout(Duration(seconds: 30)));

    testWidgets('a transient callback that asks for no frame is not idle', (
      tester,
    ) async {
      await tester.pumpWidget(
        const MaterialApp(home: Center(child: Text('static'))),
      );
      await waitForIdle(binding, quiet: const Duration(milliseconds: 200));
      // A callback that keeps itself scheduled without asking for a frame:
      // the binding's own frames run it. A failure before the end of the test
      // must not leave it scheduled, or every later wait for idle fails.
      var running = true;
      addTearDown(() => running = false);
      void tick(Duration _) {
        if (running) {
          SchedulerBinding.instance.scheduleFrameCallback(
            tick,
            scheduleNewFrame: false,
          );
        }
      }

      SchedulerBinding.instance.scheduleFrameCallback(
        tick,
        scheduleNewFrame: false,
      );
      final before = binding.requests.total;
      await expectLater(
        waitForIdle(
          binding,
          quiet: const Duration(milliseconds: 200),
          timeout: const Duration(milliseconds: 600),
        ),
        _failsWith(contains(', and 1 transient frame callbacks')),
      );
      expect(binding.requests.total, before, reason: 'it asked for no frame');
      running = false;
      binding.scheduleFrame();
      await pollUntil(
        () => SchedulerBinding.instance.transientCallbackCount == 0,
        within: const Duration(seconds: 5),
        what: 'the callback to stop',
      );
    }, timeout: const Timeout(Duration(seconds: 30)));
  });

  group('pollUntil', () {
    testWidgets('returns once done, looking again without pumping', (
      tester,
    ) async {
      await tester.pumpWidget(
        const MaterialApp(home: Center(child: Text('static'))),
      );
      await waitForIdle(binding, quiet: const Duration(milliseconds: 200));
      final before = binding.requests.total;
      var looks = 0;
      await pollUntil(
        () => ++looks == 4,
        within: const Duration(seconds: 10),
        what: 'the fourth look',
      );
      expect(looks, 4);
      expect(binding.requests.total, before, reason: 'a pump asks for a frame');
    }, timeout: const Timeout(Duration(seconds: 30)));

    testWidgets(
      'fails at within with what it waited for and 60 on-screen texts',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            home: Wrap(children: [for (var i = 0; i < 70; i++) Text('t$i')]),
          ),
        );
        final clock = Stopwatch()..start();
        await expectLater(
          pollUntil(
            () => false,
            within: const Duration(milliseconds: 100),
            what: 'the shell',
          ),
          _failsWith(
            'Timed out waiting for the shell. On screen: '
            '${[for (var i = 0; i < 60; i++) 't$i'].join(' | ')}',
          ),
        );
        expect(
          clock.elapsed,
          greaterThanOrEqualTo(const Duration(milliseconds: 100)),
        );
      },
      timeout: const Timeout(Duration(seconds: 30)),
    );
  });

  group('pressWhile', () {
    test('presses once, when the first press does it', () async {
      var up = true;
      var presses = 0;
      final pressed = await pressWhile(() => up, () async {
        presses++;
        up = false;
      });
      expect((pressed, presses), (1, 1));
    });

    test('presses again while it stays up, after waiting apart for it to '
        'go', () async {
      var up = true;
      final at = <Duration>[];
      final clock = Stopwatch()..start();
      final pressed = await pressWhile(() => up, () async {
        at.add(clock.elapsed);
        if (at.length == 2) up = false;
      }, apart: const Duration(milliseconds: 150));
      expect(pressed, 2);
      expect(
        at[1] - at[0],
        greaterThanOrEqualTo(const Duration(milliseconds: 145)),
      );
    });

    test('stops pressing as soon as it goes while it waits', () async {
      var up = true;
      var presses = 0;
      final clock = Stopwatch()..start();
      // It goes 50 ms after the first press, inside the wait.
      final pressed = await pressWhile(() => up, () async {
        presses++;
        Timer(const Duration(milliseconds: 50), () => up = false);
      }, apart: const Duration(seconds: 5));
      expect((pressed, presses), (1, 1));
      expect(clock.elapsed, lessThan(const Duration(seconds: 2)));
    });

    test('presses nothing when it is already gone', () async {
      var presses = 0;
      expect(await pressWhile(() => false, () async => presses++), 0);
      expect(presses, 0);
    });

    test('by default presses at most three times, 2 s apart, and returns at '
        'once after the last', () async {
      final at = <Duration>[];
      final clock = Stopwatch()..start();
      final pressed = await pressWhile(
        () => true,
        () async => at.add(clock.elapsed),
      );
      final took = clock.elapsed;
      expect(pressed, 3);
      expect(at, hasLength(3));
      for (var i = 1; i < at.length; i++) {
        expect(
          at[i] - at[i - 1],
          greaterThanOrEqualTo(const Duration(milliseconds: 1990)),
          reason: 'press ${i + 1}',
        );
      }
      expect(
        took - at.last,
        lessThan(const Duration(milliseconds: 500)),
        reason: 'the caller waits for the last press itself',
      );
    }, timeout: const Timeout(Duration(seconds: 30)));
  });

  test('realDelay waits in real time', () async {
    final clock = Stopwatch()..start();
    await realDelay(const Duration(milliseconds: 60));
    // A timer may fire up to a millisecond before its time.
    expect(
      clock.elapsed,
      greaterThanOrEqualTo(const Duration(milliseconds: 55)),
    );
  });

  // What the wait does with a frame drawn in time, a late one and none is in
  // hold_waits_test.dart, on a fake clock that can make a frame late. Here it
  // runs under the suites' own binding, where the engine draws the frame.
  group('realDelayAndFrame', () {
    testWidgets(
      'returns with the frame asked for just before it drawn, however short '
      'its delay',
      (tester) async {
        // Flutter allows no frame until a widget is attached.
        await tester.pumpWidget(const SizedBox());
        var drawn = false;
        binding
          ..scheduleFrame()
          ..addPostFrameCallback((_) => drawn = true);
        await realDelayAndFrame(Duration.zero, onLate: () {});
        expect(drawn, isTrue);
      },
      timeout: const Timeout(Duration(seconds: 30)),
    );

    test('waits in real time alone when no frame is asked for', () async {
      await waitForIdle(binding, quiet: const Duration(milliseconds: 100));
      final asked = binding.requests.total;
      var late = 0;
      final clock = Stopwatch()..start();
      await realDelayAndFrame(
        const Duration(milliseconds: 60),
        onLate: () => late++,
      );
      expect(
        clock.elapsed,
        greaterThanOrEqualTo(const Duration(milliseconds: 55)),
      );
      expect((late, binding.requests.total - asked), (0, 0));
    });
  });

  test('printWaited says how many of a hold\'s presses waited, on one line', () {
    expect(_printed(() => printWaited('home_hold', waited: 7, presses: 30)), [
      'PERF_HOLD home_hold: 7 of 30 presses waited past their delay for their '
          'own frame',
    ]);
  });
}
