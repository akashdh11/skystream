import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'src/perf_compare.dart';

/// The budgets a run is judged against unless `--budgets` names others.
const _defaultBudgets = 'tool/perf/budgets.yaml';

const _usage =
    '''
Usage: dart run tool/perf/compare.dart --results <dir> --class <class> [options]
       dart run tool/perf/compare.dart --results <dir> --write-baseline <file>

Judges the results of a perf run against the budgets and, with a baseline,
against an earlier run. Run it from the repository root.

  --results <dir>          the run's results folder (build/perf), with its run.json
  --class <class>          tv_low, phone_low, desktop, ios or emulator. An emulator
                           is judged on regressions only, and its table shows the
                           tv_low limits, in brackets, for reference
  --budgets <file>         the budgets (default $_defaultBudgets)
  --baseline <file>        a baseline written by --write-baseline: a budgeted metric
                           worse than it regresses, and a metric it holds that the
                           run did not measure is missing
  --require <a,b>          metrics the run must have measured
  --write-baseline <file>  record the run's metrics as a baseline. This needs only
                           --results; with --class it also judges the run. Nothing
                           is written, and an existing file is left alone, if the
                           run measured nothing or a results file is stale (its
                           metrics would be missing from the baseline)

Exit code: 0 when nothing failed, 1 for a finding, a stale results file, a baseline
that was refused, or when nothing was measured, 2 when the command line or a file
could not be used.
''';

/// The perf harness's judge: reads a run's results, checks them against the
/// budgets and a baseline, prints one table row per metric, and exits 1 on any
/// finding. `--help` says how to call it.
void main(List<String> args) {
  exitCode = runCompare(args, out: stdout, err: stderr);
}

/// Runs the tool with [args], writes its report to [out] and its complaints to
/// [err], and returns the exit code: 0 when nothing failed, 1 for a finding, a
/// stale results file, a baseline that was refused, or a run that measured
/// nothing, 2 for a command line or file that could not be used. It writes
/// nothing to [out] until every input has been read.
int runCompare(
  List<String> args, {
  required StringSink out,
  required StringSink err,
}) {
  try {
    return _compare(args, out);
  } on _UsageError catch (e) {
    err
      ..writeln('compare: ${e.message}')
      ..writeln()
      ..write(_usage);
    return 2;
  } on FormatException catch (e) {
    err.writeln('compare: ${e.message}');
    return 2;
  } on FileSystemException catch (e) {
    final os = e.osError?.message;
    err.writeln(
      'compare: ${e.message}: ${e.path}${os == null ? '' : ' ($os)'}',
    );
    return 2;
  }
}

class _UsageError implements Exception {
  _UsageError(this.message);

  final String message;
}

const _valueOptions = {
  'results',
  'budgets',
  'class',
  'baseline',
  'require',
  'write-baseline',
};

/// The command line, checked.
class _Options {
  _Options._(
    this.resultsPath,
    this.deviceClass,
    this.budgetsPath,
    this.baselinePath,
    this.requiredMetrics,
    this.writeBaselinePath,
  );

  factory _Options.parse(List<String> args) {
    final values = <String, String>{};
    for (var i = 0; i < args.length; i++) {
      final arg = args[i];
      if (!arg.startsWith('--')) {
        throw _UsageError('Unexpected argument "$arg".');
      }
      final equals = arg.indexOf('=');
      final name = arg.substring(2, equals < 0 ? arg.length : equals);
      if (!_valueOptions.contains(name)) {
        throw _UsageError('Unknown option "--$name".');
      }
      if (equals >= 0) {
        values[name] = arg.substring(equals + 1);
      } else if (i + 1 < args.length && !args[i + 1].startsWith('--')) {
        values[name] = args[++i];
      } else {
        throw _UsageError('Option "--$name" needs a value.');
      }
    }
    final results = values['results'];
    if (results == null) throw _UsageError('--results is required.');
    final deviceClass = values['class'];
    if (deviceClass == null) {
      if (!values.containsKey('write-baseline')) {
        throw _UsageError(
          '--class is required, unless the run only writes a baseline with '
          '--write-baseline.',
        );
      }
      for (final judging in ['budgets', 'baseline', 'require']) {
        if (values.containsKey(judging)) {
          throw _UsageError('--$judging judges the run, so it needs --class.');
        }
      }
    } else if (deviceClass != 'emulator' &&
        !kDeviceClasses.contains(deviceClass)) {
      throw _UsageError(
        '--class must be one of ${[...kDeviceClasses, 'emulator'].join(', ')}, '
        'not "$deviceClass".',
      );
    }
    return _Options._(
      results,
      deviceClass,
      values['budgets'] ?? _defaultBudgets,
      values['baseline'],
      {
        for (final metric in (values['require'] ?? '').split(','))
          if (metric.trim().isNotEmpty) metric.trim(),
      },
      values['write-baseline'],
    );
  }

  final String resultsPath;

  /// Null when the run only writes a baseline.
  final String? deviceClass;
  final String budgetsPath;
  final String? baselinePath;
  final Set<String> requiredMetrics;
  final String? writeBaselinePath;
}

int _compare(List<String> args, StringSink out) {
  if (args.contains('--help') || args.contains('-h')) {
    out.write(_usage);
    return 0;
  }
  final options = _Options.parse(args);
  final dir = Directory(options.resultsPath);
  if (!dir.existsSync()) {
    throw FileSystemException(
      'The results folder does not exist',
      options.resultsPath,
    );
  }
  final scan = scanResults(dir);
  // Every input is read before anything is written.
  final deviceClass = options.deviceClass;
  final budgets = deviceClass == null
      ? null
      : _loadBudgets(options.budgetsPath);
  final baselinePath = options.baselinePath;
  final baseline = baselinePath == null ? null : _loadBaseline(baselinePath);

  var failed = false;
  final writePath = options.writeBaselinePath;
  if (writePath != null) {
    if (scan.stale.isNotEmpty) {
      // Written from a run with stale files, the baseline would lack their
      // metrics, and every later comparison would skip them without a word. So
      // nothing is written, and an existing baseline is left as it is. The
      // notes below name the files.
      out.writeln(
        'No baseline was written to $writePath: some results files are stale '
        '(from before the run), so it would leave their metrics out, and every '
        'later comparison would skip them without a word.',
      );
      failed = true;
    } else if (scan.metrics.isEmpty) {
      out.writeln(
        'Nothing was measured, so no baseline was written to $writePath.',
      );
      failed = true;
    } else {
      _writeBaseline(writePath, scan.metrics);
      out.writeln('Recorded ${scan.metrics.length} metrics in $writePath.');
    }
    if (deviceClass == null) _notes(scan).forEach(out.writeln);
  }
  if (deviceClass != null && budgets != null) {
    failed =
        _judge(deviceClass, options, scan, budgets, baseline, out) || failed;
  }
  return failed ? 1 : 0;
}

Budgets _loadBudgets(String path) {
  try {
    return Budgets.parse(File(path).readAsStringSync());
  } on FormatException catch (e) {
    throw FormatException('$path: ${e.message}');
  }
}

Map<String, num> _loadBaseline(String path) {
  final Object? json;
  try {
    json = jsonDecode(File(path).readAsStringSync());
  } on FormatException catch (e) {
    throw FormatException('$path is not valid JSON: ${e.message}');
  }
  if (json is! Map<String, Object?>) {
    throw FormatException('$path must hold a JSON object of metric values.');
  }
  // Nothing in an empty baseline can be compared, so it would pass any run.
  // --write-baseline never writes one, for the same reason.
  if (json.isEmpty) {
    throw FormatException(
      '$path holds no metrics, so it would compare nothing: write a baseline '
      'with --write-baseline.',
    );
  }
  return {
    for (final MapEntry(:key, :value) in json.entries)
      key: value is num
          ? value
          : throw FormatException('$path: "$key" is not a number.'),
  };
}

/// Writes [results] as `{metric: value}` with sorted keys, so two baselines of
/// the same run are the same file.
void _writeBaseline(String path, Map<String, num> results) {
  final sorted = Map.fromEntries(
    results.entries.toList()..sort((a, b) => a.key.compareTo(b.key)),
  );
  File(path)
    ..parent.createSync(recursive: true)
    ..writeAsStringSync(
      '${const JsonEncoder.withIndent('  ').convert(sorted)}\n',
    );
}

List<String> _notes(ResultsScan scan) => [
  if (scan.startedAtMs == null)
    'note: run.json is missing, unreadable, or its startedAtMs is not whole '
        'milliseconds since the epoch (a value in seconds does not count), so '
        'every results file counts as stale.',
  if (scan.stale.isNotEmpty)
    'note: stale results (from before the run) were left out, so their metrics '
        'read as missing: ${scan.stale.join(', ')}.',
];

/// Prints the table and the verdict, and returns whether the run failed.
bool _judge(
  String deviceClass,
  _Options options,
  ResultsScan scan,
  Budgets budgets,
  Map<String, num>? baseline,
  StringSink out,
) {
  final results = scan.metrics;
  final emulator = deviceClass == 'emulator';
  final seen = <(String, FindingKind)>{};
  final findings = [
    ...checkBudgets(
      results,
      budgets,
      deviceClass: deviceClass,
      required: options.requiredMetrics,
    )
    // An emulator is a regression signal: its limits are not judged, but a
    // metric the run must have measured is still missing without a value.
    .where((f) => !emulator || f.kind == FindingKind.missing),
    if (baseline != null) ...checkRegressions(results, baseline, budgets),
    // A results file from before the run is a finding of its own, named by the
    // file, for every class and whether or not anything requires its metrics:
    // a suite that did not run this time must not pass on the file an earlier
    // run left behind.
    for (final file in scan.stale)
      Finding(metric: file, kind: FindingKind.stale),
  ].where((f) => seen.add((f.metric, f.kind))).toList();

  out
    ..writeln(
      emulator
          ? 'device class: emulator (regressions only; the limits in brackets '
                "are tv_low's, for reference)"
          : 'device class: $deviceClass',
    )
    ..writeln('results: ${options.resultsPath} (${results.length} metrics)')
    ..writeln('budgets: ${options.budgetsPath}');
  if (options.baselinePath != null) {
    out.writeln('baseline: ${options.baselinePath}');
  }
  _notes(scan).forEach(out.writeln);
  out
    ..writeln()
    ..writeAll(
      _table(
        results: results,
        budgets: budgets,
        deviceClass: deviceClass,
        baseline: baseline,
        requiredMetrics: options.requiredMetrics,
        findings: findings,
      ),
      '\n',
    )
    ..writeln()
    ..writeln();

  final failures = [
    if (results.isEmpty) 'nothing was measured, so there is nothing to judge',
    if (findings.isNotEmpty)
      '${findings.length} ${findings.length == 1 ? 'finding' : 'findings'}',
  ];
  out.writeln(
    failures.isEmpty ? 'PASS: no findings.' : 'FAIL: ${failures.join(', ')}.',
  );
  return failures.isNotEmpty;
}

/// One row per metric: every one measured, budgeted for the class (or, for an
/// emulator, for tv_low), in the baseline, or required. A stale results file is
/// a row too, named by the file.
List<String> _table({
  required Map<String, num> results,
  required Budgets budgets,
  required String deviceClass,
  required Map<String, num>? baseline,
  required Set<String> requiredMetrics,
  required List<Finding> findings,
}) {
  final emulator = deviceClass == 'emulator';
  final limitClass = emulator ? 'tv_low' : deviceClass;
  final metrics = {
    ...results.keys,
    ...budgets.max.keys.where((m) => budgets.limitFor(m, limitClass) != null),
    ...?baseline?.keys,
    ...requiredMetrics,
    for (final f in findings)
      if (f.kind == FindingKind.stale) f.metric,
  }.toList()..sort();

  List<String> rowFor(String metric) {
    final value = results[metric];
    final limit = budgets.limitFor(metric, limitClass);
    final base = baseline?[metric];
    final mine = findings.where((f) => f.metric == metric).toList();
    // Judged: a limit applied, or a baseline was compared. Otherwise the value
    // is only reported.
    final judged =
        (!emulator && limit != null) ||
        (base != null && budgets.max.containsKey(metric));
    // A failing row shows every digit, so that rounding cannot make a breach
    // read as equal to its limit: 8.0004 against 8, not 8 against 8.
    String show(num n) => _format(n, exact: mine.isNotEmpty);
    return [
      metric,
      value == null ? '-' : show(value),
      limit == null
          ? '-'
          : emulator
          ? '(${show(limit)})'
          : show(limit),
      base == null ? '-' : show(base),
      if (mine.isNotEmpty)
        'FAIL ${mine.map((f) => _label(f.kind)).join(' + ')}'
      else if (value == null)
        'not measured'
      else if (judged)
        'ok'
      else
        'reported',
    ];
  }

  final rows = [
    ['metric', 'value', 'limit', 'baseline', 'status'],
    for (final metric in metrics) rowFor(metric),
  ];
  final widths = [
    for (var c = 0; c < 5; c++) rows.map((r) => r[c].length).reduce(math.max),
  ];
  String pad(String cell, int column) => column >= 1 && column <= 3
      ? cell.padLeft(widths[column])
      : cell.padRight(widths[column]);
  return [
    for (final row in rows)
      [for (var c = 0; c < 5; c++) pad(row[c], c)].join('  ').trimRight(),
  ];
}

String _label(FindingKind kind) => switch (kind) {
  FindingKind.overBudget => 'over budget',
  FindingKind.regression => 'regression',
  FindingKind.missing => 'missing',
  FindingKind.stale => 'stale',
};

/// To three decimals without trailing zeros, so a whole number prints as one.
/// A value too small for that keeps all its digits. With [exact], every digit
/// the number has, so `1.0504` stays `1.0504`, and a whole number is still
/// printed as one.
String _format(num n, {bool exact = false}) {
  if (n == 0) return '0';
  if (exact) return n == n.truncateToDouble() ? n.toStringAsFixed(0) : '$n';
  final trimmed = n.toStringAsFixed(3).replaceFirst(RegExp(r'\.?0+$'), '');
  return trimmed == '0' || trimmed == '-0' ? '$n' : trimmed;
}
