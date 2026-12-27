import 'package:flutter/scheduler.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../integration_test/perf/support/frame_recorder.dart';

/// The wall clock now, in microseconds, as the engine stamps a frame's
/// `rasterFinishWallTime`.
int _wallNow() => DateTime.now().microsecondsSinceEpoch;

/// A frame whose vsync came 2 ms before it started building at [build] on the
/// timeline clock, which finished rasterizing 10 ms later, at [wall] on the
/// wall clock.
FrameTiming _frame({int build = 0, int wall = 0}) => FrameTiming(
  vsyncStart: build - 2000,
  buildStart: build,
  buildFinish: build + 4000,
  rasterStart: build + 4000,
  rasterFinish: build + 10000,
  rasterFinishWallTime: wall,
);

/// Hands [frames] to the timings callbacks, as the engine does with a batch.
void _report(List<FrameTiming> frames) =>
    SchedulerBinding.instance.platformDispatcher.onReportTimings!(frames);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'stop keeps the frames rastered between start and the stop call',
    () async {
      final before = _frame(build: 1, wall: _wallNow() - 1000000);
      final recorder = FrameRecorder()..start();
      final first = _frame(build: 2, wall: _wallNow());
      _report([before, first]);
      final last = _frame(build: 3, wall: _wallNow());
      final stopping = recorder.stop();
      // The batch that holds the window's last frame comes after the call,
      // with a frame rastered 50 ms after it, while stop still waits.
      _report([last, _frame(build: 4, wall: _wallNow() + 50000)]);
      expect(await stopping, [first, last]);
    },
  );

  test('stop waits 250 ms for the last batch', () async {
    final recorder = FrameRecorder()..start();
    final clock = Stopwatch()..start();
    await recorder.stop();
    // A timer may fire up to a millisecond before its time.
    expect(
      clock.elapsed,
      greaterThanOrEqualTo(const Duration(milliseconds: 245)),
    );
  });

  test('a recorder started again records each frame once', () async {
    final recorder = FrameRecorder()..start();
    _report([_frame(wall: _wallNow())]);
    await recorder.stop();
    recorder.start();
    final frame = _frame(build: 5, wall: _wallNow());
    _report([frame]);
    expect(await recorder.stop(), [frame]);
  });

  test('a recorder started again forgets the frames it had', () async {
    final recorder = FrameRecorder()..start();
    _report([_frame(build: 5000, wall: _wallNow())]);
    await recorder.stop();
    recorder.start();
    expect(
      await recorder.firstFrameBuiltAfter(
        1000,
        timeout: const Duration(milliseconds: 50),
      ),
      isNull,
    );
    await recorder.stop();
  });

  test('starting twice, or stopping first, is a mistake', () async {
    final recorder = FrameRecorder();
    await expectLater(recorder.stop(), throwsStateError);
    recorder.start();
    expect(recorder.start, throwsStateError);
    await recorder.stop();
  });

  test('firstFrameBuiltAfter takes the first frame that began building at or after the time', () async {
    const t = 1000000;
    final recorder = FrameRecorder()..start();
    // In flight at t: it rasterizes after t, but began building before it.
    final inFlight = _frame(build: t - 5000);
    final atT = _frame(build: t);
    final later = _frame(build: t + 16000);
    _report([inFlight, atT, later]);
    expect(await recorder.firstFrameBuiltAfter(t), same(atT));
    expect(await recorder.firstFrameBuiltAfter(t + 1), same(later));
    await recorder.stop();
  });

  test('firstFrameBuiltAfter waits for a frame still to come', () async {
    final recorder = FrameRecorder()..start();
    final found = recorder.firstFrameBuiltAfter(2000);
    final frame = _frame(build: 2500);
    _report([_frame(build: 1000), frame]);
    expect(await found, same(frame));
    await recorder.stop();
  });

  // Plan 3C, Ruling 3C-66 (n3): the recorder's wait, over a list a suite
  // fills with its own timings callback, as the rotating kit idle test does.
  test('firstFrameBuiltAfterIn reads a list filled after the call, and gives null when none comes within its timeout', () async {
    final frames = [_frame(build: 1000)];
    final found = firstFrameBuiltAfterIn(frames, 2000);
    final frame = _frame(build: 2500);
    frames.addAll([_frame(build: 1500), frame]);
    expect(await found, same(frame));
    final clock = Stopwatch()..start();
    expect(
      await firstFrameBuiltAfterIn(
        frames,
        3000,
        timeout: const Duration(milliseconds: 50),
      ),
      isNull,
    );
    expect(
      clock.elapsed,
      greaterThanOrEqualTo(const Duration(milliseconds: 50)),
    );
  });

  test(
    'firstFrameBuiltAfter gives null when none comes within its timeout',
    () async {
      final recorder = FrameRecorder()..start();
      _report([_frame(build: 1000)]);
      final clock = Stopwatch()..start();
      expect(
        await recorder.firstFrameBuiltAfter(
          2000,
          timeout: const Duration(milliseconds: 100),
        ),
        isNull,
      );
      expect(
        clock.elapsed,
        greaterThanOrEqualTo(const Duration(milliseconds: 100)),
      );
      await recorder.stop();
    },
  );
}
