/// How the perf suites report, check and wait. [reportPerf] hands a suite's
/// metrics to the driver, and [expectAnimationsOn] checks that a run measures
/// with animations on. [waitForIdle], [pollUntil], [pressWhile], [realDelay] and
/// [realDelayAndFrame] wait in real time and never pump, since a pump draws a
/// frame the app did not ask for. The QoE suite's `pumpUntil`
/// (`integration_test/cloudstream/support.dart`) pumps, so it is not used here.
// The PERF and PERF_HOLD lines are the suite's report in the device log.
// ignore_for_file: avoid_print
library;

import 'dart:convert';

import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'perf_binding.dart';

/// How often a wait looks again: about once a frame.
const _poll = Duration(milliseconds: 16);

/// Hands [metrics] to the driver under [name], and prints them as one
/// `PERF {"name": name, …metrics}` line for the device log. The line goes
/// through `print`, which isn't throttled and doesn't depend on the app's
/// logging set-up, as `debugPrint` does.
///
/// The metrics are merged into the binding's report data, which
/// `test_driver/perf_driver.dart` writes to `build/perf/<name>.perf.json`.
/// Other names keep their data, and a name reported again keeps the metrics
/// it had, under the new ones. A metric called `name` is an [ArgumentError],
/// since the PERF line takes that key for the name.
void reportPerf(
  IntegrationTestWidgetsFlutterBinding binding,
  String name,
  Map<String, num> metrics,
) {
  if (metrics.containsKey('name')) {
    throw ArgumentError.value(
      metrics,
      'metrics',
      'has a metric called "name", which the PERF line takes for the name',
    );
  }
  final data = binding.reportData ??= <String, dynamic>{};
  data[name] = <String, num>{
    if (data[name] case final Map<String, num> earlier) ...earlier,
    ...metrics,
  };
  print('PERF ${jsonEncode({'name': name, ...metrics})}');
}

/// Fails unless animations are on where [finder] finds its one widget.
///
/// Flutter turns Reduce Motion on (`MediaQuery.disableAnimationsOf`) when the
/// device's animation scale is 0, as an emulator's `disable-animations`
/// default sets it. A run would then measure the app's Reduce Motion fades, or
/// read as idle an animation that Reduce Motion stops. [why] says which, as
/// what the run would get wrong: "this run would measure fades" unless given.
void expectAnimationsOn(WidgetTester tester, Finder finder, {String? why}) {
  expect(
    MediaQuery.disableAnimationsOf(tester.element(finder)),
    isFalse,
    reason:
        'Reduce Motion is on, so ${why ?? 'this run would measure fades'}. '
        'Keep disable-animations: false (perf.yml).',
  );
}

/// Waits until the app is idle: [PerfBinding.requests] unchanged and no
/// transient frame callback, such as an animation's ticker, for [quiet] in a
/// row.
///
/// It looks every 16 ms and never pumps. At [timeout] it fails with a
/// [TestFailure] that gives the frame requests made in that time, and names
/// [what] it waited for when given.
Future<void> waitForIdle(
  PerfBinding binding, {
  Duration quiet = const Duration(seconds: 1),
  Duration timeout = const Duration(seconds: 15),
  String? what,
}) async {
  final clock = Stopwatch()..start();
  final first = binding.requests.total;
  var last = first;
  var quietSince = Duration.zero;
  while (true) {
    final total = binding.requests.total;
    final callbacks = SchedulerBinding.instance.transientCallbackCount;
    if (total != last || callbacks > 0) {
      last = total;
      quietSince = clock.elapsed;
    } else if (clock.elapsed - quietSince >= quiet) {
      return;
    }
    if (clock.elapsed >= timeout) {
      throw TestFailure(
        'Not idle within ${_seconds(timeout)}'
        '${what == null ? '' : ', waiting for $what'}: ${total - first} '
        'frame requests in that time, and $callbacks transient frame '
        'callbacks now (idle is no request and no transient callback for '
        '${_seconds(quiet)}).',
      );
    }
    await Future<void>.delayed(_poll);
  }
}

/// Waits until [done] returns true, looking every 16 ms. It never pumps.
///
/// At [within] it fails with a [TestFailure] that names [what] it waited for
/// and up to 60 of the texts on screen, as `pumpUntil` does.
Future<void> pollUntil(
  bool Function() done, {
  required Duration within,
  required String what,
}) async {
  final clock = Stopwatch()..start();
  while (!done()) {
    if (clock.elapsed >= within) {
      final texts = find
          .byType(Text)
          .evaluate()
          .map((e) => (e.widget as Text).data)
          .whereType<String>()
          .take(60)
          .join(' | ');
      throw TestFailure('Timed out waiting for $what. On screen: $texts');
    }
    await Future<void>.delayed(_poll);
  }
}

/// Presses with [press] while [up] holds, at most [times] times, and returns how
/// many presses it made: the memory tour's Back, while the player is still up.
///
/// It presses at once. Before each press after the first it waits up to [apart],
/// in real time and looking every 16 ms, for [up] to turn false, and presses no
/// more once it has. It returns as soon as it has made the last press: the
/// caller waits for that one. It never pumps itself, though [press] may.
Future<int> pressWhile(
  bool Function() up,
  Future<void> Function() press, {
  int times = 3,
  Duration apart = const Duration(seconds: 2),
}) async {
  var presses = 0;
  while (presses < times && up()) {
    if (presses > 0) {
      final clock = Stopwatch()..start();
      while (up() && clock.elapsed < apart) {
        await Future<void>.delayed(_poll);
      }
      if (!up()) break;
    }
    await press();
    presses++;
  }
  return presses;
}

/// Waits [duration] in real time: the `wait` a device suite gives sky_test's
/// `hold`, so a held key's repeats are spaced as a remote's, and only the app
/// draws frames.
Future<void> realDelay(Duration duration) => Future<void>.delayed(duration);

/// Waits [duration] in real time, as [realDelay] does, and then for the frame
/// of the press just made, while that frame is still due: the `wait` Home's and
/// Explore's hold suites give off a TV, where a Down that finds the next row
/// not built yet moves nothing. A hold sent at the key's own rate to a device
/// whose frames fall behind would end short there, though the app is right
/// (plan 3F's final review, lens C's finding 1).
///
/// The frame is due when none has been drawn since the call, which comes right
/// after the press, and the framework has asked for one. A press that needs no
/// frame waits for none, and none is asked for on its behalf. [onLate] hears
/// each press whose frame was still due after [duration]: from there on the
/// presses come at the pace of the frames, not at the key's own rate.
///
/// Give it to a hold only where frames are drawn without the hold's help: a
/// host test whose `wait` pumps nothing would never get the frame.
Future<void> realDelayAndFrame(
  Duration duration, {
  required void Function() onLate,
}) async {
  final scheduler = SchedulerBinding.instance;
  var drawn = false;
  scheduler.addPostFrameCallback((_) => drawn = true);
  await Future<void>.delayed(duration);
  if (drawn || !scheduler.hasScheduledFrame) return;
  onLate();
  await scheduler.endOfFrame;
}

/// Prints how many of the [presses] of the hold [hold] waited past their delay
/// for their own frame ([realDelayAndFrame]), as one `PERF_HOLD` line for the
/// device log: above 0, the hold's rate was not the key's own.
void printWaited(String hold, {required int waited, required int presses}) =>
    print(
      'PERF_HOLD $hold: $waited of $presses presses waited past their delay '
      'for their own frame',
    );

String _seconds(Duration d) => '${d.inMilliseconds / 1000} s';
