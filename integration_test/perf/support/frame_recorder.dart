/// Collects the engine's frame timings for the perf suites, and finds the
/// first frame built after an event.
library;

import 'dart:ui' show FramePhase, FrameTiming;

import 'package:flutter/scheduler.dart';

/// Records the [FrameTiming]s the engine reports, through
/// [SchedulerBinding.addTimingsCallback], from [start] until [stop].
///
/// A profile build reports timings in batches, every 100 ms
/// (engine `shell/common/shell.cc:1775-1811`), so a frame is seen up to about
/// 100 ms after it was drawn.
class FrameRecorder {
  final List<FrameTiming> _frames = [];

  /// When [start] was called, on the wall clock in microseconds, or null when
  /// the recorder is not recording.
  int? _startedAt;

  /// Starts recording, from no frames. A recorder that is recording can't be
  /// started again: it would see each frame twice.
  void start() {
    if (_startedAt != null) {
      throw StateError('The FrameRecorder is already recording.');
    }
    _frames.clear();
    _startedAt = DateTime.now().microsecondsSinceEpoch;
    SchedulerBinding.instance.addTimingsCallback(_record);
  }

  /// Stops recording, and returns the frames whose
  /// [FramePhase.rasterFinishWallTime] falls between [start] and this call.
  ///
  /// It first waits 250 ms, so that the batch holding the last of those frames
  /// has come.
  Future<List<FrameTiming>> stop() async {
    final startedAt = _startedAt;
    if (startedAt == null) {
      throw StateError('The FrameRecorder was stopped before it was started.');
    }
    final stoppedAt = DateTime.now().microsecondsSinceEpoch;
    await Future<void>.delayed(const Duration(milliseconds: 250));
    SchedulerBinding.instance.removeTimingsCallback(_record);
    _startedAt = null;
    return [
      for (final frame in _frames)
        if (frame.timestampInMicroseconds(FramePhase.rasterFinishWallTime)
            case final wall when wall >= startedAt && wall <= stoppedAt)
          frame,
    ];
  }

  /// The first frame, of those recorded and those still to come, that began
  /// building at or after [timelineMicros], a `Timeline.now` reading; or null
  /// when none has come within [timeout]: [firstFrameBuiltAfterIn] over the
  /// recorded frames.
  Future<FrameTiming?> firstFrameBuiltAfter(
    int timelineMicros, {
    Duration timeout = const Duration(seconds: 3),
  }) => firstFrameBuiltAfterIn(_frames, timelineMicros, timeout: timeout);

  void _record(List<FrameTiming> timings) => _frames.addAll(timings);
}

/// The first frame of [frames], of those in it and those still to come into
/// it, that began building at or after [timelineMicros], a `Timeline.now`
/// reading; or null when none has come within [timeout].
///
/// The engine's clock is Dart's timeline clock
/// (`engine/src/flutter/runtime/dart_vm_initializer.cc:108`), so a frame's
/// [FramePhase.buildStart] compares with [timelineMicros] directly. A frame
/// already in flight at [timelineMicros] began building before it, so it is
/// never taken, however late it rasterizes. [frames] is looked at again every
/// 16 ms, so a list that a timings callback fills is read as the engine
/// reports: [FrameRecorder]'s own, or a suite's that keeps every frame for
/// itself, as the rotating kit idle test does (plan 3C, Ruling 3C-66).
Future<FrameTiming?> firstFrameBuiltAfterIn(
  List<FrameTiming> frames,
  int timelineMicros, {
  Duration timeout = const Duration(seconds: 3),
}) async {
  final clock = Stopwatch()..start();
  var looked = 0;
  while (true) {
    for (; looked < frames.length; looked++) {
      final frame = frames[looked];
      if (frame.timestampInMicroseconds(FramePhase.buildStart) >=
          timelineMicros) {
        return frame;
      }
    }
    if (clock.elapsed >= timeout) return null;
    await Future<void>.delayed(const Duration(milliseconds: 16));
  }
}
