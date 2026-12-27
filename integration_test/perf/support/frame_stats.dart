/// Frame statistics for the perf suites: nearest-rank percentiles and the
/// worst build and raster times of a window of frames. Pure, so
/// `test/integration_support/frame_stats_test.dart` pins it without a device.
library;

import 'dart:ui' show FrameTiming;

import 'package:flutter/foundation.dart' show immutable;

/// How long the frames of a window took to build and to rasterize, in
/// milliseconds.
@immutable
class FrameStats {
  const FrameStats._({
    required this.count,
    required this.buildP90Ms,
    required this.buildP99Ms,
    required this.buildWorstMs,
    required this.rasterP90Ms,
    required this.rasterP99Ms,
    required this.rasterWorstMs,
  });

  /// How many frames the window holds.
  final int count;

  /// The 90th and 99th percentile and the worst of the time to build a frame
  /// on the UI thread ([FrameTiming.buildDuration]).
  final double buildP90Ms, buildP99Ms, buildWorstMs;

  /// The 90th and 99th percentile and the worst of the time to rasterize a
  /// frame on the raster thread ([FrameTiming.rasterDuration]).
  final double rasterP90Ms, rasterP99Ms, rasterWorstMs;

  /// The statistics of [frames].
  ///
  /// A percentile is the nearest rank: the p-th of n sorted values is the one
  /// at index ceil(p·n) − 1. No frames give a count of 0 and every value 0.
  static FrameStats of(List<FrameTiming> frames) {
    final build = _sortedMs([for (final f in frames) f.buildDuration]);
    final raster = _sortedMs([for (final f in frames) f.rasterDuration]);
    return FrameStats._(
      count: frames.length,
      buildP90Ms: _nearestRank(build, 90),
      buildP99Ms: _nearestRank(build, 99),
      buildWorstMs: _nearestRank(build, 100),
      rasterP90Ms: _nearestRank(raster, 90),
      rasterP99Ms: _nearestRank(raster, 99),
      rasterWorstMs: _nearestRank(raster, 100),
    );
  }

  /// The statistics as a suite reports them (`reportPerf`): `frames`,
  /// `build_p90_ms`, `build_p99_ms`, `build_worst_ms`, `raster_p90_ms`,
  /// `raster_p99_ms` and `raster_worst_ms`.
  Map<String, num> toMetrics() => {
    'frames': count,
    'build_p90_ms': buildP90Ms,
    'build_p99_ms': buildP99Ms,
    'build_worst_ms': buildWorstMs,
    'raster_p90_ms': rasterP90Ms,
    'raster_p99_ms': rasterP99Ms,
    'raster_worst_ms': rasterWorstMs,
  };
}

/// [durations] in milliseconds, from the shortest.
List<double> _sortedMs(List<Duration> durations) =>
    [for (final d in durations) d.inMicroseconds / 1000]..sort();

/// The [percent]-th percentile of [sorted] by nearest rank, or 0 when it is
/// empty. The rank, ceil(percent·n / 100), is worked out in integers: in
/// doubles a product such as 0.07 × 100 comes out just above 7, and its
/// ceiling is one rank too far.
double _nearestRank(List<double> sorted, int percent) {
  if (sorted.isEmpty) return 0;
  final rank = (percent * sorted.length + 99) ~/ 100;
  return sorted[rank - 1];
}
