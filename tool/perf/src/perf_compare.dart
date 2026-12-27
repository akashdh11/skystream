import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:path/path.dart' as p;
import 'package:yaml/yaml.dart';

/// The device classes a budget can name, besides `all`. `compare.dart --class`
/// takes these and `emulator`, which has no budgets of its own.
const List<String> kDeviceClasses = ['tv_low', 'phone_low', 'desktop', 'ios'];

/// How much worse than its baseline a metric may read before it regresses: more
/// than [relative] of the baseline and more than [absolute] on top of it. The
/// QoE suite's rule is "10 % and N ms worse" (`tool/qoe/report.py`).
class Tolerance {
  const Tolerance({this.relative = 0, this.absolute = 0});

  /// A fraction of the baseline: 0.10 is 10 %.
  final double relative;

  /// An amount in the metric's own unit.
  final num absolute;
}

/// The budgets file (`tool/perf/budgets.yaml`): a limit per metric and device
/// class, and the tolerances a baseline comparison allows.
class Budgets {
  const Budgets({required this.max, required this.tolerances});

  /// Each budgeted metric's limits, by device class: `all`, which applies to
  /// every class, or one of [kDeviceClasses].
  final Map<String, Map<String, num>> max;

  /// The tolerances by name: `time_ms`, `memory_mb`, `ratio` and `count`.
  final Map<String, Tolerance> tolerances;

  /// Reads the budgets from [yaml], and throws a [FormatException] for a file
  /// that would silently drop a budget, which would let a slow build through:
  ///
  /// - an unknown top-level key, or a duplicate key;
  /// - a metric that is not `{max: {<class>: <limit>}}` with a class;
  /// - a class that is neither `all` nor one of [kDeviceClasses], so `tv_lo`,
  ///   `TV_LOW` and `emulator` all fail;
  /// - a limit that is not a finite number, since nothing exceeds NaN or
  ///   infinity;
  /// - a tolerance that is malformed or negative.
  ///
  /// A tolerance name nobody uses is not an error: a metric whose tolerance is
  /// not defined allows no margin, which is the strict side.
  static Budgets parse(String yaml) {
    final Object? doc;
    try {
      doc = loadYaml(yaml);
    } on YamlException catch (e) {
      throw FormatException(e.toString());
    }
    if (doc is! YamlMap) {
      throw const FormatException(
        'The budgets must be a map of "metrics" and, optionally, "tolerances".',
      );
    }
    for (final key in doc.keys) {
      if (key != 'metrics' && key != 'tolerances') {
        throw FormatException(
          'Unknown key "$key": the budgets hold "metrics" and "tolerances".',
        );
      }
    }
    final metricsNode = doc['metrics'];
    if (metricsNode is! YamlMap) {
      throw const FormatException('"metrics" must be a map of metric names.');
    }
    final max = <String, Map<String, num>>{};
    for (final MapEntry(key: metric, value: node) in metricsNode.entries) {
      final Object? limitsNode = node is YamlMap && node.length == 1
          ? node['max']
          : null;
      if (limitsNode is! YamlMap || limitsNode.isEmpty) {
        throw FormatException(
          '"$metric" must be {max: {<class>: <limit>}}, naming at least one '
          'device class.',
        );
      }
      final limits = <String, num>{};
      for (final MapEntry(key: deviceClass, value: limit)
          in limitsNode.entries) {
        if (deviceClass != 'all' && !kDeviceClasses.contains(deviceClass)) {
          throw FormatException(
            '"$metric": "$deviceClass" is not a device class: use all or one '
            'of ${kDeviceClasses.join(', ')}.',
          );
        }
        if (limit is! num || !limit.isFinite) {
          throw FormatException(
            '"$metric": the limit for "$deviceClass" must be a finite number.',
          );
        }
        limits['$deviceClass'] = limit;
      }
      max['$metric'] = limits;
    }
    final tolerances = <String, Tolerance>{};
    final tolerancesNode = doc['tolerances'];
    if (tolerancesNode != null) {
      if (tolerancesNode is! YamlMap) {
        throw const FormatException(
          '"tolerances" must be a map of tolerance names.',
        );
      }
      for (final MapEntry(key: name, value: node) in tolerancesNode.entries) {
        if (node is! YamlMap ||
            node.keys.any((k) => k != 'relative' && k != 'absolute')) {
          throw FormatException(
            'Tolerance "$name" must be {relative: <fraction>, absolute: '
            '<amount>}.',
          );
        }
        final relative = node['relative'] ?? 0;
        final absolute = node['absolute'] ?? 0;
        if (relative is! num ||
            absolute is! num ||
            relative < 0 ||
            absolute < 0) {
          throw FormatException(
            'Tolerance "$name": relative and absolute must be numbers, zero or '
            'more.',
          );
        }
        tolerances['$name'] = Tolerance(
          relative: relative.toDouble(),
          absolute: absolute,
        );
      }
    }
    return Budgets(max: max, tolerances: tolerances);
  }

  /// The tolerance for [metric], by the end of its name: `_ms` is `time_ms`,
  /// `_mb` is `memory_mb`, `_ratio` is `ratio` and anything else is `count`. A
  /// tolerance the file does not define allows no margin.
  Tolerance toleranceFor(String metric) {
    final name = switch (metric) {
      _ when metric.endsWith('_ms') => 'time_ms',
      _ when metric.endsWith('_mb') => 'memory_mb',
      _ when metric.endsWith('_ratio') => 'ratio',
      _ => 'count',
    };
    return tolerances[name] ?? const Tolerance();
  }

  /// The limit on [metric] for [deviceClass]: the class's own, else the one for
  /// `all`, else null when no budget applies.
  num? limitFor(String metric, String deviceClass) {
    final limits = max[metric];
    return limits == null ? null : limits[deviceClass] ?? limits['all'];
  }
}

/// What [scanResults] found in a results folder.
typedef ResultsScan = ({
  /// The normalised metrics of the files that belong to this run.
  Map<String, num> metrics,

  /// The results files left out because they were last modified before the run
  /// started, or because there is no usable `run.json` to say when it did.
  List<String> stale,

  /// `run.json`'s `startedAtMs`, or null when `run.json` is missing, unreadable
  /// or does not hold whole milliseconds (see [scanResults]).
  int? startedAtMs,
});

/// Reads the results of the run that wrote [dir] and normalises them into
/// metrics by name. A stale file contributes nothing, so its metrics read as
/// missing. Throws a [FormatException] naming a fresh file that is not the JSON
/// it should be.
Map<String, num> collectResults(Directory dir) => scanResults(dir).metrics;

/// [collectResults], with the stale files named.
///
/// A file is stale when it was last modified before `run.json`'s `startedAtMs`,
/// and every file is stale when there is no usable `run.json`: a suite that
/// failed this time must not pass on the file an earlier run left behind. A
/// stale file is never read.
///
/// `startedAtMs` is usable when it is an integer, and either 0 (every file is
/// newer than it, as in the tests' fixtures) or at least 1e11. Epoch
/// milliseconds passed 1e11 in 1973, and epoch seconds reach it in the year
/// 5138, so a value between is in seconds, which would make every file look
/// fresh. A float, a negative number and a string are not usable either.
ResultsScan scanResults(Directory dir) {
  final startedAtMs = _startedAtMs(dir);
  final metrics = <String, num>{};
  final stale = <String>[];
  final files = [
    for (final entity in dir.listSync(followLinks: false))
      if (entity is File) entity,
  ]..sort((a, b) => a.path.compareTo(b.path));
  for (final file in files) {
    final name = p.basename(file.path);
    final reader = _readerFor(name, file.path);
    if (reader == null) continue;
    if (startedAtMs == null ||
        file.lastModifiedSync().millisecondsSinceEpoch < startedAtMs) {
      stale.add(name);
      continue;
    }
    reader(_decodeObject(file), metrics);
  }
  return (metrics: metrics, stale: stale, startedAtMs: startedAtMs);
}

typedef _Reader = void Function(
  Map<String, Object?> json,
  Map<String, num> into,
);

/// What the name of a held D-pad's timeline summary ends with, after the
/// hold's own name.
const _holdSummary = '_timeline.timeline_summary.json';

/// The reader for a results file, or null when [name] is not one. Each held
/// D-pad's timeline summary is read into its hold's metrics, by its name:
/// `home_hold_timeline` into `home_hold.*`, and so every other suite's.
_Reader? _readerFor(String name, String path) => switch (name) {
  _ when name.endsWith('_hold$_holdSummary') => _readHold(
    name.substring(0, name.length - _holdSummary.length),
  ),
  'start_up_info.json' => _readStartup('startup.engine_first_frame_ms'),
  'start_up_info_first_install.json' => _readStartup(
    'startup.first_install_engine_first_frame_ms',
  ),
  'start_up_info_after_update.json' => _readStartup(
    'startup.after_update_engine_first_frame_ms',
  ),
  'memory_tour.json' => _readMemoryTour,
  'search60.json' => _readSearch60,
  _ when name.endsWith(_perfSuffix) => (json, into) => _readPerf(
    path,
    name.substring(0, name.length - _perfSuffix.length),
    json,
    into,
  ),
  _ => null,
};

const _perfSuffix = '.perf.json';

/// The smallest `startedAtMs`, other than 0, that is milliseconds and not
/// seconds. See [scanResults].
const _firstMillis = 100000000000;

int? _startedAtMs(Directory dir) {
  final file = File(p.join(dir.path, 'run.json'));
  if (!file.existsSync()) return null;
  try {
    return switch (jsonDecode(file.readAsStringSync())) {
      {'startedAtMs': final int ms} when ms == 0 || ms >= _firstMillis => ms,
      _ => null,
    };
  } on FormatException {
    return null;
  }
}

Map<String, Object?> _decodeObject(File file) {
  final Object? json;
  try {
    json = jsonDecode(file.readAsStringSync());
  } on FormatException catch (e) {
    throw FormatException('${file.path} is not valid JSON: ${e.message}');
  }
  if (json is! Map<String, Object?>) {
    throw FormatException('${file.path} must hold a JSON object.');
  }
  return json;
}

/// `<name>.perf.json`, written by the driver as `{"name": n, "metrics": {k: v}}`:
/// the numbers become `n.k`.
void _readPerf(
  String path,
  String fileName,
  Map<String, Object?> json,
  Map<String, num> into,
) {
  final metrics = json['metrics'];
  if (metrics is! Map<String, Object?>) {
    throw FormatException('$path: "metrics" must be a JSON object.');
  }
  final name = switch (json['name']) {
    final String name => name,
    _ => fileName,
  };
  for (final MapEntry(:key, :value) in metrics.entries) {
    if (value is num) into['$name.$key'] = value;
  }
}

/// Flutter's `TimelineSummary` keys for a held D-pad, by the metric they
/// become: `<hold>.<key>`, as `rail_hold.build_p90_ms` for the kit's rail.
const _railKeys = {
  'build_p90_ms': '90th_percentile_frame_build_time_millis',
  'build_p99_ms': '99th_percentile_frame_build_time_millis',
  'build_worst_ms': 'worst_frame_build_time_millis',
  'raster_p90_ms': '90th_percentile_frame_rasterizer_time_millis',
  'raster_p99_ms': '99th_percentile_frame_rasterizer_time_millis',
  'raster_worst_ms': 'worst_frame_rasterizer_time_millis',
};

/// A held D-pad's `<hold>_timeline.timeline_summary.json`: each of
/// [_railKeys] as `<hold>.<key>`. A hold that drew no frames reports zeros,
/// which is not a measurement, so it reads nothing.
_Reader _readHold(String hold) => (json, into) {
  if (json['frame_count'] case final num frames when frames > 0) {
    for (final MapEntry(key: metric, value: source) in _railKeys.entries) {
      if (json[source] case final num value) into['$hold.$metric'] = value;
    }
  }
};

/// `flutter run --trace-startup`'s `start_up_info.json`: microseconds from
/// engine entry to the first rasterized frame, as milliseconds.
_Reader _readStartup(String metric) => (json, into) {
  if (json['timeToFirstFrameRasterizedMicros'] case final num micros) {
    into[metric] = micros / 1000;
  }
};

/// `memory_tour.json`: the peak of the spec's tour in KB as MB, the kill lines
/// counted, and 1 when the process was lost. A field the file lacks leaves its
/// metric out, since reading it as 0 would pass a tour that told us nothing.
///
/// What no budget judges is read too: the swap peak and the peak of PSS plus
/// swap over the same steps, the low-memory killer's kills of other processes
/// during the tour, and each step outside the spec's tour (`"budgeted": false`)
/// as `memory.tour_<name>_pss_mb`, the largest when a name comes twice.
void _readMemoryTour(Map<String, Object?> json, Map<String, num> into) {
  if (json['peakPssKb'] case final num kb) {
    into['memory.tour_pss_peak_mb'] = kb / 1024;
  }
  if (json['swapPssPeakKb'] case final num kb) {
    into['memory.tour_swap_pss_peak_mb'] = kb / 1024;
  }
  if (json['pssSwapPeakKb'] case final num kb) {
    into['memory.tour_pss_swap_peak_mb'] = kb / 1024;
  }
  if (json['killLines'] case final List<Object?> kills) {
    into['memory.lmk_kills'] = kills.length;
  }
  if (json['pressureKills'] case final num kills) {
    into['memory.pressure_kills'] = kills;
  }
  if (json['processLost'] case final bool lost) {
    into['memory.process_lost'] = lost ? 1 : 0;
  }
  if (json['steps'] case final List<Object?> steps) {
    for (final step in steps) {
      if (step case {
        'name': final String name,
        'budgeted': false,
        'totalPssKb': final num kb,
      }) {
        final metric =
            'memory.tour_${name.replaceAll(RegExp('[^A-Za-z0-9_]'), '_')}_pss_mb';
        final mb = kb / 1024;
        if (into[metric] case final num earlier when earlier >= mb) continue;
        into[metric] = mb;
      }
    }
  }
}

/// `search60.json` (`tool/perf/search60.sh`, Ruling 2K-11): spec §7's search
/// budget, from the two identical searches' peaks in KB, as MB:
///
/// - `memory.search60_pss_peak_mb`, the first search's peak PSS;
/// - `memory.search60_repeat_growth_mb`, what the second search's peak adds to
///   the first's, read as it is when it is below zero. When both searches give
///   the Java heap at their peak, it is net of it (Ruling 2K-64):
///   `(second PSS - second heap) - (first PSS - first heap)`, since spec §7
///   reports the CloudStream Java heap apart, as Android returns it lazily.
///   When either doesn't, it is the whole PSS's growth;
/// - `memory.search60_java_heap_mb`, the app's Java heap at the first peak,
///   which no budget judges;
/// - `memory.search60_java_heap_growth_mb`, the second peak's Java heap less
///   the first's, read as it is when it is below zero, which no budget judges
///   either, and only when both searches give theirs (Ruling 2K-64).
///
/// Each is left out when what feeds it is missing, since reading it as 0 would
/// pass a run that told us nothing: search60.sh writes the peaks only once the
/// run finished with every sample read. Its kills and a lost process fail
/// search60.sh's own exit code, and are not read here, where they would hide
/// the memory tour's `memory.lmk_kills` and `memory.process_lost` in a folder
/// that holds both files.
void _readSearch60(Map<String, Object?> json, Map<String, num> into) {
  final searches = switch (json['searches']) {
    final List<Object?> list => list,
    _ => const <Object?>[],
  };
  final first = searches.elementAtOrNull(0);
  final second = searches.elementAtOrNull(1);
  // Each search's Java heap at its peak, or null unless both give theirs.
  final heaps = switch ((first, second)) {
    (
      {'peakJavaHeapKb': final num firstHeapKb},
      {'peakJavaHeapKb': final num secondHeapKb},
    ) =>
      (first: firstHeapKb, second: secondHeapKb),
    _ => null,
  };
  if (first case {'peakPssKb': final num firstKb}) {
    into['memory.search60_pss_peak_mb'] = firstKb / 1024;
    if (second case {'peakPssKb': final num secondKb}) {
      into['memory.search60_repeat_growth_mb'] = heaps == null
          ? (secondKb - firstKb) / 1024
          : ((secondKb - heaps.second) - (firstKb - heaps.first)) / 1024;
    }
  }
  if (first case {'peakJavaHeapKb': final num heapKb}) {
    into['memory.search60_java_heap_mb'] = heapKb / 1024;
  }
  if (heaps != null) {
    into['memory.search60_java_heap_growth_mb'] =
        (heaps.second - heaps.first) / 1024;
  }
}

/// What a check found.
enum FindingKind {
  /// A value above its budget's limit.
  overBudget,

  /// A value worse than its baseline by more than the tolerance.
  regression,

  /// A metric that should have been measured and was not.
  missing,

  /// A results file last modified before the run started, or with no usable
  /// `run.json` to say when it did. [scanResults] left it out, so every metric
  /// it holds reads as missing. It is a finding of its own, because a suite that
  /// did not run this time must not pass on the file an earlier run left behind,
  /// whether or not anything requires its metrics.
  stale,
}

/// One failed check.
class Finding {
  const Finding({
    required this.metric,
    required this.kind,
    this.value,
    this.limit,
  });

  /// What was checked: a metric, or for [FindingKind.stale] the results file.
  final String metric;
  final FindingKind kind;

  /// The measured value, or null for a [FindingKind.missing] metric.
  final num? value;

  /// The largest value that would have passed: the budget's limit, or for a
  /// regression the baseline plus its tolerance. Null for a missing metric that
  /// no budget names.
  final num? limit;

  @override
  String toString() =>
      'Finding($metric, ${kind.name}, value: $value, limit: $limit)';
}

/// Checks [results] against the budgets for [deviceClass]. A value at its limit
/// passes. A budgeted metric that was not measured is reported as "not
/// measured" and passes, unless it is in [required], and a required metric that
/// was not measured is a [FindingKind.missing] finding whether a budget names it
/// or not. Findings come in metric order.
List<Finding> checkBudgets(
  Map<String, num> results,
  Budgets budgets, {
  required String deviceClass,
  Set<String> required = const {},
}) {
  final findings = <Finding>[];
  for (final metric in {...budgets.max.keys, ...required}.toList()..sort()) {
    final limit = budgets.limitFor(metric, deviceClass);
    final value = results[metric];
    if (value == null) {
      if (required.contains(metric)) {
        findings.add(
          Finding(metric: metric, kind: FindingKind.missing, limit: limit),
        );
      }
    } else if (limit != null && value > limit) {
      findings.add(
        Finding(
          metric: metric,
          kind: FindingKind.overBudget,
          value: value,
          limit: limit,
        ),
      );
    }
  }
  return findings;
}

/// Checks [results] against a [baseline] of an earlier run, in metric order.
///
/// A metric regresses when it is above `base * (1 + relative)` and above
/// `base + absolute`: worse by the relative margin and by the absolute one. Only
/// metrics with a line in the budgets are compared, and the others are left to
/// be reported. A baselined metric that [results] lacks is a
/// [FindingKind.missing] finding, budgeted or not, so a suite that stopped
/// producing it, or renamed it, cannot go quiet.
List<Finding> checkRegressions(
  Map<String, num> results,
  Map<String, num> baseline,
  Budgets budgets,
) {
  final findings = <Finding>[];
  final entries = baseline.entries.toList()
    ..sort((a, b) => a.key.compareTo(b.key));
  for (final MapEntry(key: metric, value: base) in entries) {
    final value = results[metric];
    if (value == null) {
      findings.add(Finding(metric: metric, kind: FindingKind.missing));
    } else if (budgets.max.containsKey(metric)) {
      final tolerance = budgets.toleranceFor(metric);
      final limit = math.max(
        base * (1 + tolerance.relative),
        base + tolerance.absolute,
      );
      if (value > limit) {
        findings.add(
          Finding(
            metric: metric,
            kind: FindingKind.regression,
            value: value,
            limit: limit,
          ),
        );
      }
    }
  }
  return findings;
}
