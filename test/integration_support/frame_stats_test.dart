import 'dart:ui' show FrameTiming;

import 'package:flutter_test/flutter_test.dart';

import '../../integration_test/perf/support/frame_stats.dart';

FrameTiming _frame(int buildMs, int rasterMs) => FrameTiming(
  vsyncStart: 0,
  buildStart: 1000,
  buildFinish: 1000 + buildMs * 1000,
  rasterStart: 2000 + buildMs * 1000,
  rasterFinish: 2000 + (buildMs + rasterMs) * 1000,
  rasterFinishWallTime: 2000 + (buildMs + rasterMs) * 1000,
);

void main() {
  test('percentiles use nearest rank', () {
    final s = FrameStats.of([for (var i = 1; i <= 10; i++) _frame(i, 2 * i)]);
    expect(
      (s.count, s.buildP90Ms, s.buildWorstMs, s.rasterP90Ms),
      (10, 9.0, 10.0, 18.0),
    );
  });
  test('p99 of a long run picks the slow tail', () {
    final s = FrameStats.of([
      for (var i = 0; i < 99; i++) _frame(4, 6),
      _frame(40, 45),
    ]);
    expect((s.buildP99Ms, s.rasterP99Ms, s.rasterWorstMs), (4.0, 6.0, 45.0));
  });
  test('an empty window counts no frames', () {
    final s = FrameStats.of(const []);
    expect(s.count, 0);
    expect(s.toMetrics(), containsPair('frames', 0));
  });

  // The tests below pin what the three above leave open.

  test('each statistic is reported under its own metric', () {
    // 100 frames, so the 90th and 99th percentiles and the worst all differ.
    final s = FrameStats.of([for (var i = 1; i <= 100; i++) _frame(i, 2 * i)]);
    expect(s.toMetrics(), {
      'frames': 100,
      'build_p90_ms': 90.0,
      'build_p99_ms': 99.0,
      'build_worst_ms': 100.0,
      'raster_p90_ms': 180.0,
      'raster_p99_ms': 198.0,
      'raster_worst_ms': 200.0,
    });
  });

  test('an empty window reports 0 for every statistic', () {
    expect(FrameStats.of(const []).toMetrics(), {
      'frames': 0,
      'build_p90_ms': 0,
      'build_p99_ms': 0,
      'build_worst_ms': 0,
      'raster_p90_ms': 0,
      'raster_p99_ms': 0,
      'raster_worst_ms': 0,
    });
  });

  test(
    'builds and rasters are ranked apart, in whatever order frames come',
    () {
      // The slowest build has the quickest raster, and the frames are shuffled.
      final s = FrameStats.of([
        for (final i in [7, 3, 10, 1, 5, 9, 2, 8, 4, 6]) _frame(i, 22 - 2 * i),
      ]);
      expect(
        (s.buildP90Ms, s.buildWorstMs, s.rasterP90Ms, s.rasterWorstMs),
        (9.0, 10.0, 18.0, 20.0),
      );
    },
  );

  test('the rank rounds up', () {
    // Of 11 frames, the 90th percentile is the 10th (9.9 rounds up to 10), and
    // the 99th is the 11th.
    final s = FrameStats.of([for (var i = 1; i <= 11; i++) _frame(i, i)]);
    expect((s.buildP90Ms, s.buildP99Ms), (10.0, 11.0));
  });

  test('times keep their microseconds, and one frame is every percentile', () {
    final s = FrameStats.of([
      FrameTiming(
        vsyncStart: 0,
        buildStart: 100,
        buildFinish: 1600,
        rasterStart: 2000,
        rasterFinish: 4250,
        rasterFinishWallTime: 4250,
      ),
    ]);
    expect(s.toMetrics(), {
      'frames': 1,
      'build_p90_ms': 1.5,
      'build_p99_ms': 1.5,
      'build_worst_ms': 1.5,
      'raster_p90_ms': 2.25,
      'raster_p99_ms': 2.25,
      'raster_worst_ms': 2.25,
    });
  });
}
