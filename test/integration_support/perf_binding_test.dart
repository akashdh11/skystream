// PerfBinding on the host. It is the live integration binding the perf suites
// install, and here on flutter_tester it draws a frame every vsync as it does
// on a device, so its count can be checked against frames nobody asked for.

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../integration_test/perf/support/counting_image_cache.dart';
import '../../integration_test/perf/support/perf_binding.dart';
import '../../integration_test/perf/support/perf_report.dart';

void main() {
  final binding = PerfBinding.ensureInitialized();
  // The integration binding reports the results to its native side once the
  // tests end. The host has none.
  binding.defaultBinaryMessenger.setMockMethodCallHandler(
    const MethodChannel('plugins.flutter.io/integration_test'),
    (_) async => null,
  );

  test('ensureInitialized makes one binding, which draws every frame', () {
    expect(PerfBinding.ensureInitialized(), same(binding));
    expect(WidgetsBinding.instance, same(binding));
    expect(
      binding.framePolicy,
      LiveTestWidgetsFlutterBindingFramePolicy.fullyLive,
    );
    binding.framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.onlyPumps;
    PerfBinding.ensureInitialized();
    expect(
      binding.framePolicy,
      LiveTestWidgetsFlutterBindingFramePolicy.fullyLive,
    );
  });

  // Plan 3B (Ruling 3B-27): every perf suite's image cache counts the loads
  // that missed it, and a suite reads it as imageLoads. The binding makes it
  // once, as it is made, and the framework loads every image through it.
  test("the binding's image cache is a CountingImageCache, as imageLoads", () {
    expect(binding.imageCache, isA<CountingImageCache>());
    expect(binding.imageLoads, same(binding.imageCache));
  });

  testWidgets(
    'a request while one is pending counts once, and a forced frame always',
    (tester) async {
      await pollUntil(
        () => !binding.hasScheduledFrame,
        within: const Duration(seconds: 10),
        what: 'no frame pending',
      );
      final before = binding.requests.total;
      binding
        ..scheduleFrame()
        ..scheduleFrame();
      expect(binding.requests.total - before, 1);
      binding.scheduleForcedFrame();
      expect(binding.requests.total - before, 2);
    },
    timeout: const Timeout(Duration(seconds: 30)),
  );

  // Plan 3C (Ruling 3C-25): the kit idle suite sets the predicate to whether
  // the hero is changing slide, so it is read at each request, not when it is
  // set.
  testWidgets('excluding decides whether a scheduled frame is outside', (
    tester,
  ) async {
    addTearDown(() => binding.excluding = null);
    final counted = binding.requests;
    // A scheduled frame and a forced one, asked for with none pending, so
    // each is a request: how many count, in all and outside.
    Future<({int total, int outside})> ask() async {
      await pollUntil(
        () => !binding.hasScheduledFrame,
        within: const Duration(seconds: 10),
        what: 'no frame pending',
      );
      final (total, outside) = (counted.total, counted.outside);
      binding
        ..scheduleFrame()
        ..scheduleForcedFrame();
      return (total: counted.total - total, outside: counted.outside - outside);
    }

    var changing = true;
    binding.excluding = () => changing;
    expect(await ask(), (
      total: 2,
      outside: 0,
    ), reason: 'asked while it returns true');
    changing = false;
    expect(await ask(), (
      total: 2,
      outside: 2,
    ), reason: 'the same predicate, read again at each request');
    binding.excluding = null;
    expect(await ask(), (
      total: 2,
      outside: 2,
    ), reason: 'with none, every request is outside');
  }, timeout: const Timeout(Duration(seconds: 30)));

  testWidgets(
    "the binding's own frames are not counted, and an animation's are",
    (tester) async {
      var drawn = 0;
      var counting = false;
      binding.addPersistentFrameCallback((_) {
        if (counting) drawn++;
      });
      await tester.pumpWidget(
        const MaterialApp(home: Center(child: Text('static'))),
      );
      await waitForIdle(binding, quiet: const Duration(milliseconds: 200));
      final still = binding.requests.total;
      counting = true;
      await Future<void>.delayed(const Duration(milliseconds: 500));
      counting = false;
      expect(
        drawn,
        greaterThan(0),
        reason: 'the live binding draws frames nobody asked for',
      );
      expect(
        binding.requests.total - still,
        0,
        reason: 'a static tree asks for no frame',
      );

      await tester.pumpWidget(
        const MaterialApp(home: Center(child: CircularProgressIndicator())),
      );
      final spinning = binding.requests.total;
      await Future<void>.delayed(const Duration(milliseconds: 500));
      expect(
        binding.requests.total - spinning,
        greaterThan(2),
        reason: 'a running animation asks for a frame every frame',
      );
    },
    timeout: const Timeout(Duration(seconds: 30)),
  );
}
