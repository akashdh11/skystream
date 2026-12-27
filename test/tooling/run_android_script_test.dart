// The Android suite runner (tool/perf/run_android.sh) against a fake device, on the shared script rig
// (test/tooling/support/script_rig.dart). Each run copies the script and tool/perf/lib.sh into a scratch repository of
// fixture suites in the rig's root, with the rig's fake `adb`, `flutter` and `sleep` first on PATH, and stubs of
// memory_tour.sh and search60.sh that hand over to its fake `tour` and `search60`; the rig logs every call they get.
// What is pinned is what the script did, so a comment, an echo line or an array that is never run can't pass for a
// drive, a trace, a launch, the tour or search60.
@TestOn('!windows')
@Tags(['alone'])
@Timeout(Duration(minutes: 3))
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'support/script_rig.dart';

const _script = 'tool/perf/run_android.sh';
const _lib = 'tool/perf/lib.sh';
const _tourScript = 'tool/perf/memory_tour.sh';
const _search60Script = 'tool/perf/search60.sh';
const _pkg = 'dev.akash.skystream.preview';
const _activity = '$_pkg/dev.akash.skystream.MainActivity';

const _devices = 'adb -s fake-1 devices';
const _forceStop = 'adb -s fake-1 shell am force-stop $_pkg';
const _pmClear = 'adb -s fake-1 shell pm clear $_pkg';
const _clear = 'adb -s fake-1 logcat -c';
const _startupLog = 'adb -s fake-1 logcat -d -s flutter';
const _readLog = 'adb -s fake-1 logcat -d';
const _amStart = 'adb -s fake-1 shell am start -W -n $_activity';
const _compile =
    'adb -s fake-1 shell cmd package compile -m speed-profile -f $_pkg';
const _tour = 'tour --serial fake-1';
const _search60 = 'search60 --serial fake-1';

/// A start-up trace, as the script must run it.
const _trace =
    'flutter run --profile --flavor preview --dart-define=SKYSTREAM_CHANNEL=preview -d fake-1 --trace-startup';

/// One launch the script makes, waited for until the app's `Startup:` line has come, and 1 s more. The fake device
/// logs the line at once, so one look finds it.
const _waited = [_startupLog, 'sleep 1'];

/// The calls of the three traces, in order, each launch with logcat cleared first and stopped once it is waited for.
const _traceCalls = [
  _clear, _trace, ..._waited, _forceStop, //
  _pmClear,
  _clear, _trace, ..._waited, _forceStop,
  _clear, _trace, ..._waited, _forceStop,
];

/// One measured launch of the cold start: logcat cleared, a force-stop, `am start -W`, and the wait. Its Fully drawn
/// line is read after it.
const _launch = [_clear, _forceStop, _amStart, ..._waited];

/// The cold start's warm-up launch, kept up 10 s after its `Startup:` line, so that ART can record the profile the
/// compile reads.
const _warmUp = [_clear, _forceStop, _amStart, _startupLog, 'sleep 10'];

/// The calls of the cold start: a warm-up launch, the app stopped and compiled, then five measured launches, each
/// after the app is stopped and the device gets [settle] seconds to settle, since a launch made right after the
/// previous one's force-stop also measures that process's teardown and the launcher's return; then the app stopped.
List<String> _coldStart({int settle = 5}) => [
  ..._warmUp,
  _forceStop,
  _compile,
  for (var i = 0; i < 5; i++) ...[
    _forceStop,
    'sleep $settle',
    ..._launch,
    _readLog,
  ],
  _forceStop,
];

/// The cold start's calls with the settle's default, 5 s.
final _coldStartCalls = _coldStart();

/// The n in [mark] when it is [prefix] and a number, as `fail-stop-5`.
int? _nth(String mark, String prefix) => mark.startsWith(prefix)
    ? int.tryParse(mark.substring(prefix.length))
    : null;

/// The fake `adb`'s calls, by their words, for any serial.
const _devicesWords = ['-s', '*', 'devices'];
const _stopWords = ['-s', '*', 'shell', 'am', 'force-stop', _pkg];
const _pmClearWords = ['-s', '*', 'shell', 'pm', 'clear', _pkg];
const _compileWords = [
  '-s',
  '*',
  'shell',
  'cmd',
  'package',
  'compile',
  '-m',
  'speed-profile',
  '-f',
  _pkg,
];
const _clearWords = ['-s', '*', 'logcat', '-c'];
const _startupLogWords = ['-s', '*', 'logcat', '-d', '-s', 'flutter'];
const _readLogWords = ['-s', '*', 'logcat', '-d'];
const _startWords = ['-s', '*', 'shell', 'am', 'start', '-W', '-n', _activity];

/// The fake `adb`'s table. It answers `devices` with [devices], and takes a force-stop, a `pm clear`, a compile, a
/// logcat clear and dump, and an `am start` of the preview app, for any serial, so that the log shows which serial the
/// script named. Any other call is one the script should not make. The device's logs are files in [device].
///
/// - The n-th force-stop fails when [marks] has `fail-stop-<n>`.
/// - `pm clear` and the compile answer as an older device's shell does, with CR LF and exit 0 either way: `Success`,
///   or a failure with `fail-pm-clear` or `fail-compile`.
/// - The n-th `am start` logs a `Fully drawn` line with the n-th of [drawn] (+1s0ms when there is none), unless
///   [marks] has `no-drawn-start-<n>`, and the app's `Startup:` line, unless it has `no-startup-start-<n>`. Android
///   logs Fully drawn under `ActivityTaskManager` from API 29 and under `ActivityManager` before, so the tag comes from
///   [sdk]. Then it answers `Status: ok`.
/// - The n-th `am start` fails as a device's does with `error-start-<n>`: `Error:`, and exit 0, as `am start` exits
///   whatever it said; with `timeout-start-<n>` it answers `Status: timeout`, after the launch; and with
///   `exit-start-<n>` it exits 1 as adb does when the device has gone.
List<FakeCall> _adb({
  required String device,
  required String devices,
  required Set<String> marks,
  required List<String> drawn,
  required int sdk,
}) {
  final flutterLog = shellQuoted('$device/flutter.log');
  final systemLog = shellQuoted('$device/system.log');
  final tag = sdk >= 29 ? 'ActivityTaskManager' : 'ActivityManager';
  final startMark = RegExp(
    r'^(?:no-drawn|no-startup|error|timeout|exit)-start-(\d+)$',
  );
  // The am starts that answer as no other does: those with a Fully drawn time of their own, or a mark.
  final ownStarts = [
    drawn.length,
    for (final mark in marks)
      if (startMark.firstMatch(mark) case final match?) int.parse(match[1]!),
  ].fold(0, (last, n) => n > last ? n : last);
  // The n-th am start, or with no n every later one.
  FakeCall start(int? n) {
    if (marks.contains('exit-start-$n')) {
      return FakeCall(
        _startWords,
        count: n,
        stderr: 'adb: device offline\n',
        exitCode: 1,
      );
    }
    if (marks.contains('error-start-$n')) {
      return FakeCall(
        _startWords,
        count: n,
        stdout:
            'Starting: Intent { cmp=$_activity }\r\nError type 3\r\n'
            'Error: Activity class {$_activity} does not exist.\r\n',
      );
    }
    final at = '${n ?? 0}'.padLeft(2, '0');
    final time = n != null && n <= drawn.length ? drawn[n - 1] : '+1s0ms';
    final status = marks.contains('timeout-start-$n') ? 'timeout' : 'ok';
    return FakeCall(
      _startWords,
      count: n,
      sideEffect: [
        if (!marks.contains('no-drawn-start-$n'))
          "printf '%s\\r\\n' "
              "${shellQuoted('11-06 10:00:$at.000   650   672 I $tag: Fully drawn $_activity: $time')} "
              '>> $systemLog',
        if (!marks.contains('no-startup-start-$n'))
          "printf '%s\\r\\n' "
              "${shellQuoted('11-06 10:00:$at.500  4321  4350 I flutter : [info] | Startup: bootstrap 0 ms · firstIdle 2400 ms')} "
              '>> $flutterLog',
      ].join('\n'),
      stdout:
          'Starting: Intent { cmp=$_activity }\r\nStatus: $status\r\n'
          'LaunchState: COLD\r\nComplete\r\n',
    );
  }

  return [
    FakeCall(_devicesWords, stdout: devices),
    for (final mark in marks)
      if (_nth(mark, 'fail-stop-') case final n?)
        FakeCall(_stopWords, count: n, exitCode: 1),
    const FakeCall(_stopWords),
    FakeCall(
      _pmClearWords,
      stdout: marks.contains('fail-pm-clear') ? 'Failed\r\n' : 'Success\r\n',
    ),
    FakeCall(
      _compileWords,
      stdout: marks.contains('fail-compile')
          ? 'Failure: no profile\r\n'
          : 'Success\r\n',
    ),
    FakeCall(_clearWords, sideEffect: ': > $flutterLog\n: > $systemLog'),
    FakeCall(_startupLogWords, sideEffect: 'cat $flutterLog'),
    FakeCall(_readLogWords, sideEffect: 'cat $systemLog $flutterLog'),
    for (var n = 1; n <= ownStarts; n++) start(n),
    start(null),
  ];
}

/// What the fake `flutter`, `tour` and `search60` note of each call they get, in the device's `launches`, after the
/// call's kind and arguments: PERF_RUN_STARTED_MS, the text of build/perf/run.json and its modification time to the
/// microsecond, the working folder, how SIGINT is set (a command a script starts with `&` has it ignored, and Perl
/// reads that as IGNORE), whether the call leads a process group of its own, and its pid; then, for a start-up trace,
/// whether a build/start_up_info.json was already there, and `-` for the rest. It reads `kind` and `launches`.
const _noteLaunch = r'''
run_json=missing modified=missing
if [ -f build/perf/run.json ]; then
  run_json=$(tr -d '\n' < build/perf/run.json)
  modified=$(perl -MTime::HiRes=stat -e 'printf "%.6f", (stat $ARGV[0])[9]' build/perf/run.json)
fi
sigint=$(perl -e 'print defined $SIG{INT} ? $SIG{INT} : "DEFAULT"')
leader=no
[ "$(ps -o pgid= -p $$ | tr -d ' ')" != "$$" ] || leader=yes
left=-
if [ "$kind" = flutter ] && [ "${1:-}" = run ]; then
  left=none
  [ ! -e build/start_up_info.json ] || left=stale
fi
printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' "$kind" "$*" "${PERF_RUN_STARTED_MS-unset}" "$run_json" "$modified" \
  "$PWD" "$sigint" "$leader" "$$" "$left" >> "$launches"''';

/// The side effect that notes a call of the fake [kind] with [_noteLaunch].
String _noted(String kind, String device) =>
    'kind=$kind launches=${shellQuoted('$device/launches')}\n$_noteLaunch';

/// With the rig's `timed` mark, a drive or a trace notes the time it ends in the device's `times`, as
/// `<seconds> ended <key>`. It reads `ended_key` and `ended_in`.
const _noteEnd = r'''
ended() { printf '%s\tended %s\n' "$(perl -MTime::HiRes=time -e 'printf "%.6f", time')" "$ended_key" >> "$ended_in"; }
trap ended EXIT''';

String _ended(String key, String device) =>
    'ended_key=${shellQuoted(key)} ended_in=${shellQuoted('$device/times')}\n$_noteEnd';

/// What the step [key] leaves running, as flutter leaves its device-log reader: with `reader-<key>` a process that TERM
/// ends, and with `deaf-reader-<key>` one that ignores it. Their pids go into the device's `readers`.
List<String> _left(
  String key, {
  required String device,
  required Set<String> marks,
}) => [
  if (marks.contains('reader-$key'))
    '/bin/sleep 300 > /dev/null 2>&1 &\necho \$! >> ${shellQuoted('$device/readers')}',
  if (marks.contains('deaf-reader-$key'))
    "(trap '' TERM; exec /bin/sleep 300) > /dev/null 2>&1 &\n"
        'echo \$! >> ${shellQuoted('$device/readers')}',
];

/// How many start-up traces the fake `flutter` answers as traces: more than the three a run makes. Any later one is
/// unexpected.
const _traceRows = 9;

/// The fake `flutter`'s table: a drive of each of the rig's [files], the start-up traces, and any other call, which the
/// script should not make. Each notes its call with [_noteLaunch].
///
/// - A drive writes a result, as a drive does, and fails when [marks] has `fail-<suite>`. With `hang-<suite>` it
///   notes `started-<suite>` and does not end by itself for 60 s.
/// - The n-th trace writes build/start_up_info.json with n000 µs to the first frame, and the app's `Startup:` line,
///   as the launch of `flutter run --trace-startup` does. With `fail-trace-<n>` it exits 1 and writes neither; with
///   `nofile-trace-<n>` it writes no trace, and with `no-startup-trace-<n>` no line. With `cpfail-trace-<n>` it leaves
///   a read-only file where the script copies its trace.
/// - `reader-<key>` and `deaf-reader-<key>` leave a process running ([_left]), where the key is the suite, or
///   `trace-<n>`.
/// - With `timed`, a drive or a trace notes the time it ends ([_noteEnd]).
List<FakeCall> _flutter(
  Iterable<String> files, {
  required String device,
  required Set<String> marks,
}) {
  final flutterLog = shellQuoted('$device/flutter.log');
  final unexpected =
      '${_noted('flutter', device)}\n'
      r'''printf 'fake flutter: unexpected call: %s\n' "$*" >&2''';
  FakeCall drive(String file) {
    final name = file.endsWith('_test.dart')
        ? file.substring(0, file.length - '_test.dart'.length)
        : file;
    final hang = marks.contains('hang-$name');
    return FakeCall(
      ['drive', '*', '--target', 'integration_test/perf/$file', '*'],
      sideEffect: [
        _noted('flutter', device),
        if (marks.contains('timed')) _ended(name, device),
        r'''printf '{"name": "%s", "metrics": {"x": 1}}\n' '''
            '${shellQuoted(name)} > ${shellQuoted('build/perf/$name.perf.json')}',
        ..._left(name, device: device, marks: marks),
        if (hang) ': > ${shellQuoted('$device/started-$name')}',
      ].join('\n'),
      delay: hang ? const Duration(seconds: 60) : Duration.zero,
      exitCode: marks.contains('fail-$name') ? 1 : 0,
    );
  }

  FakeCall trace(int n) {
    final failed = marks.contains('fail-trace-$n');
    final copy = switch (n) {
      1 => 'start_up_info_after_update.json',
      2 => 'start_up_info_first_install.json',
      _ => 'start_up_info.json',
    };
    final at = '$n'.padLeft(2, '0');
    return FakeCall(
      const ['run', '*'],
      count: n,
      sideEffect: [
        _noted('flutter', device),
        if (marks.contains('timed')) _ended('trace-$n', device),
        ..._left('trace-$n', device: device, marks: marks),
        if (!failed) ...[
          if (!marks.contains('nofile-trace-$n'))
            r'''printf '{"timeToFirstFrameRasterizedMicros": %d000}\n' '''
                '$n > build/start_up_info.json',
          if (!marks.contains('no-startup-trace-$n'))
            r"printf '%s\n' "
                "${shellQuoted('11-06 10:01:$at.000  4321  4350 I flutter : [info] | Startup: bootstrap 0 ms · firstIdle 2400 ms')} "
                '>> $flutterLog',
          if (marks.contains('cpfail-trace-$n'))
            ': > ${shellQuoted('build/perf/$copy')}\n'
                'chmod a-w ${shellQuoted('build/perf/$copy')}',
        ],
      ].join('\n'),
      exitCode: failed ? 1 : 0,
    );
  }

  return [
    for (final file in files) drive(file),
    for (var n = 1; n <= _traceRows; n++) trace(n),
    FakeCall(const ['run', '*'], sideEffect: unexpected, exitCode: 65),
    FakeCall(const ['*'], sideEffect: unexpected, exitCode: 65),
  ];
}

/// The rig's memory_tour.sh hands over to its fake `tour`, which notes its call with [_noteLaunch], writes a tour
/// result, and exits 1 when [marks] has `fail-tour`.
List<FakeCall> _tourFake(String device, Set<String> marks) => [
  FakeCall(
    const ['*'],
    sideEffect:
        '${_noted('tour', device)}\n'
        r'''printf '{"steps": [], "processLost": false}\n' > build/perf/memory_tour.json''',
    exitCode: marks.contains('fail-tour') ? 1 : 0,
  ),
];

/// The rig's search60.sh hands over to its fake `search60`, which notes its call with [_noteLaunch], writes a search60
/// result, and exits 1 when [marks] has `fail-search60`.
List<FakeCall> _search60Fake(String device, Set<String> marks) => [
  FakeCall(
    const ['*'],
    sideEffect:
        '${_noted('search60', device)}\n'
        r'''printf '{"searches": [], "processLost": false}\n' > build/perf/search60.json''',
    exitCode: marks.contains('fail-search60') ? 1 : 0,
  ),
];

/// The fake `sleep`: it is logged, and returns at once.
const _sleepFake = [
  FakeCall(['*']),
];

/// The rig's suites. A run takes them in this order:
/// - `a_hold` calls traceAction;
/// - `b_comments` names it only in comment lines;
/// - `c_fails` fails, in the main rig;
/// - `d_after` comes after the failure.
///
/// The tour, which also calls traceAction and which memory_tour.sh drives, is never driven, nor is search60, which
/// search60.sh drives (plan 2K, Task 2K-13), and `helper.dart` is not a suite.
const _files = {
  'a_hold_test.dart': '''
void main() {
  binding.traceAction(() async {}, reportKey: 'rail_hold_timeline');
}
''',
  'b_comments_test.dart': '''
/// Unlike the hold, this suite never calls traceAction(...).
void main() {
  // await binding.traceAction(() async {});
      // traceAction( in an indented comment
}
''',
  'c_fails_test.dart': 'void main() {}\n',
  'd_after_test.dart': 'void main() {}\n',
  'memory_tour_test.dart': '''
void main() {
  binding.traceAction(() async {});
}
''',
  'search60_test.dart': 'void main() {}\n',
  'helper.dart': 'void main() {}\n',
};

/// The suites in the rig's folder that the loop leaves to their own scripts: the tour, and search60.
const _leftOut = [
  'integration_test/perf/memory_tour_test.dart',
  'integration_test/perf/search60_test.dart',
];

const _suites = [
  'integration_test/perf/a_hold_test.dart',
  'integration_test/perf/b_comments_test.dart',
  'integration_test/perf/c_fails_test.dart',
  'integration_test/perf/d_after_test.dart',
];

/// The three start-up traces' files in build/perf/, in the order the script takes them.
const _traceFiles = [
  'start_up_info_after_update.json',
  'start_up_info_first_install.json',
  'start_up_info.json',
];

/// Every step's key for the readers it can leave: the suites by name, and the traces by number.
const _stepKeys = [
  'a_hold',
  'b_comments',
  'c_fails',
  'd_after',
  'trace-1',
  'trace-2',
  'trace-3',
];

const _header = 'List of devices attached\n';
const _oneDevice = '${_header}fake-1\tdevice\n\n';

/// One call of the fake `flutter` (a drive or a trace) or of the fake tour or search60.
typedef _Launch = ({
  String kind,
  List<String> args,
  String env,
  String runJson,
  String modified,
  String pwd,
  String sigint,
  String leader,
  String pid,
  String leftTrace,
});

/// A fake device on the shared script rig: in the rig's root, a scratch repository that holds a copy of the script,
/// lib.sh, the stubs of the tour and search60, and the fixture suites, and the device's files, with the fakes on PATH.
/// [marks] tell the fakes what to do, [planted] are files under build/, [drawn] the Fully drawn times the `am start`s
/// log in turn, [sdk] the device's API level, which picks the tag they log it under, and [more] suites beside the
/// fixture's, by file name.
class _Rig {
  _Rig._(this.scriptRig);

  static Future<_Rig> create({
    String devices = _oneDevice,
    Set<String> marks = const {},
    Map<String, String> planted = const {},
    List<String> drawn = const [],
    int sdk = 34,
    Map<String, String> more = const {},
  }) async {
    final rig = _Rig._(await ScriptRig.create());
    final repo = rig.repo;
    final device = rig.device;
    Directory('$repo/tool/perf').createSync(recursive: true);
    File(_script).copySync('$repo/$_script');
    // The rig runs it by its shebang.
    final chmod = Process.runSync('chmod', ['755', '$repo/$_script']);
    expect(chmod.exitCode, 0, reason: '${chmod.stderr}');
    File(_lib).copySync('$repo/$_lib');
    File('$repo/$_tourScript')
        .writeAsStringSync('#!/usr/bin/env bash\nexec tour "\$@"\n');
    File('$repo/$_search60Script')
        .writeAsStringSync('#!/usr/bin/env bash\nexec search60 "\$@"\n');
    final suites = Directory('$repo/integration_test/perf')
      ..createSync(recursive: true);
    final files = {..._files, ...more};
    files.forEach(
      (name, body) => File('${suites.path}/$name').writeAsStringSync(body),
    );
    Directory(device).createSync();
    for (final name in ['flutter.log', 'system.log']) {
      File('$device/$name').writeAsStringSync('');
    }
    for (final MapEntry(key: path, value: body) in planted.entries) {
      File('$repo/build/$path')
        ..parent.createSync(recursive: true)
        ..writeAsStringSync(body);
    }
    rig.scriptRig
      ..fakeCommand(
        'adb',
        _adb(
          device: device,
          devices: devices,
          marks: marks,
          drawn: drawn,
          sdk: sdk,
        ),
      )
      ..fakeCommand(
        'flutter',
        _flutter(files.keys, device: device, marks: marks),
      )
      ..fakeCommand('sleep', _sleepFake)
      ..fakeCommand('tour', _tourFake(device, marks))
      ..fakeCommand('search60', _search60Fake(device, marks));
    return rig;
  }

  final ScriptRig scriptRig;

  /// The scratch repository's root, where the script drives, traces and tours from.
  String get repo => '${scriptRig.root.path}/repo';

  /// The fake device's files: its logs, the launches the fakes noted, and what they left running.
  String get device => '${scriptRig.root.path}/device';

  /// Runs the script for [serial] from the rig's root, outside the repository, with nothing from the test's
  /// environment but PATH and HOME, and [env], so that PERF_RUN_STARTED_MS can only come from the script. [path]
  /// replaces PATH.
  Future<_Run> run(
    String serial, {
    Map<String, String> env = const {},
    String? path,
  }) async {
    final startedMs = DateTime.now().millisecondsSinceEpoch;
    final watch = Stopwatch()..start();
    final run = await scriptRig.run(
      ['$repo/$_script', serial],
      env: {...env, 'PATH': ?path},
    );
    final code = await run.exitCode;
    final took = watch.elapsed;
    return _Run(
      this,
      code,
      run.stderr,
      startedMs,
      DateTime.now().millisecondsSinceEpoch,
      took,
    );
  }

  /// Starts the script for fake-1, sends it TERM once the device's file [mark] exists, and waits for it to end.
  Future<_Run> runAndSignal(String mark) async {
    final startedMs = DateTime.now().millisecondsSinceEpoch;
    final watch = Stopwatch()..start();
    final run = await scriptRig.run(['$repo/$_script', 'fake-1']);
    final marked = File('$device/$mark');
    for (var i = 0; i < 300 && !marked.existsSync(); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
    // To the script alone, as `kill PID` sends it: a TERM to its whole group would also reach what the script started
    // in its own group, and could end a step the script itself failed to stop.
    Process.killPid(run.pid, ProcessSignal.sigterm);
    final code = await run.exitCode.timeout(
      const Duration(seconds: 30),
      onTimeout: () {
        run.signal(ProcessSignal.sigkill);
        return -1;
      },
    );
    final took = watch.elapsed;
    return _Run(
      this,
      code,
      run.stderr,
      startedMs,
      DateTime.now().millisecondsSinceEpoch,
      took,
    );
  }

  File get runJson => File('$repo/build/perf/run.json');

  File perf(String name) => File('$repo/build/perf/$name');

  /// The pids the fakes logged: the readers they left, or one launch's.
  List<String> get readers {
    final file = File('$device/readers');
    return file.existsSync() ? file.readAsLinesSync() : const [];
  }

  /// Whether [pid] is a running process. One that has ended may wait a moment to be reaped, and a process that is
  /// not yet reaped still answers kill -0, so this looks again for up to 3 s.
  Future<bool> alive(String pid) async {
    for (var i = 0; i < 30; i++) {
      if (Process.runSync('kill', ['-0', pid]).exitCode != 0) return false;
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    return true;
  }

  /// Seconds from the end of the step [key] (a suite's name, or `trace-<n>`) to the force-stop that follows it: the
  /// end as the fakes noted it in a rig with the `timed` mark, and the force-stop, of whatever serial the fake `adb`
  /// takes one for, as the rig logged it.
  double stopAfter(String key) {
    final times = File('$device/times').readAsLinesSync();
    final stops = [
      for (final call in scriptRig.log)
        if (call.name == 'adb' && call.matches(_stopWords))
          call.time.microsecondsSinceEpoch / 1e6,
    ];
    final why = 'ends:\n${times.join('\n')}\nforce-stops:\n${stops.join('\n')}';
    final ended = [
      for (final line in times)
        if (line.split('\t').last == 'ended $key')
          double.parse(line.split('\t').first),
    ];
    expect(ended, isNotEmpty, reason: 'no end of $key in $why');
    final stop = stops.where((at) => at >= ended.first).firstOrNull;
    expect(stop, isNotNull, reason: 'no force-stop after $key in $why');
    return stop! - ended.first;
  }

  /// run.json's modification time to the microsecond, as the fake `flutter` reads it.
  String get runJsonModified =>
      (Process.runSync('perl', [
                '-MTime::HiRes=stat',
                '-e',
                r'printf "%.6f", (stat $ARGV[0])[9]',
                runJson.path,
              ]).stdout
              as String)
          .trim();
}

/// One finished run of the script.
class _Run {
  _Run(
    this.rig,
    this.exitCode,
    this.stderr,
    this.startedMs,
    this.endedMs,
    this.took,
  );

  final _Rig rig;
  final int exitCode;
  final String stderr;
  final int startedMs;
  final int endedMs;
  final Duration took;

  /// Every call the fakes got, in order, as `adb <args>`, `flutter <args>`, `sleep <args>`, `tour <args>` or
  /// `search60 <args>`.
  List<String> get calls => [
    for (final call in rig.scriptRig.log)
      '${call.name} ${call.words.join(' ')}',
  ];

  /// [calls] without the looks of a wait that did not find its line yet: a run of `logcat -d -s flutter` calls is
  /// one, and its half-second sleeps are left out.
  List<String> get quietCalls => [
    for (final (i, call) in calls.indexed)
      if (call != 'sleep 0.5' &&
          !(call == _startupLog &&
              calls
                      .skip(i + 1)
                      .firstWhere((c) => c != 'sleep 0.5', orElse: () => '') ==
                  _startupLog))
        call,
  ];

  /// Every drive, trace, tour and search60, in order, as the fakes noted them.
  List<_Launch> get launches {
    final noted = File('${rig.device}/launches');
    if (!noted.existsSync()) return const [];
    return [
      for (final line in noted.readAsLinesSync())
        if (line.split('\t') case final fields)
          (
            kind: fields[0] == 'flutter'
                ? fields[1].split(' ').first
                : fields[0],
            args: fields[1].split(' '),
            env: fields[2],
            runJson: fields[3],
            modified: fields[4],
            pwd: fields[5],
            sigint: fields[6],
            leader: fields[7],
            pid: fields[8],
            leftTrace: fields[9],
          ),
    ];
  }

  List<_Launch> get drives => [
    for (final l in launches)
      if (l.kind == 'drive') l,
  ];

  List<_Launch> get traces => [
    for (final l in launches)
      if (l.kind == 'run') l,
  ];

  List<_Launch> get tours => [
    for (final l in launches)
      if (l.kind == 'tour') l,
  ];

  List<_Launch> get search60s => [
    for (final l in launches)
      if (l.kind == 'search60') l,
  ];

  /// Each drive's `--target`, in order.
  List<String> get targets => [
    for (final d in drives) d.args[d.args.indexOf('--target') + 1],
  ];

  /// The calls after the device check and the suites' drives and force-stops.
  List<String> get afterSuites => calls.skip(1 + 2 * _suites.length).toList();

  List<String> get quietAfterSuites =>
      quietCalls.skip(1 + 2 * _suites.length).toList();

  Map<String, Object?> perfJson(String name) =>
      jsonDecode(rig.perf(name).readAsStringSync()) as Map<String, Object?>;

  String get why =>
      'exit $exitCode\ncalls:\n${calls.join('\n')}\nstderr:\n$stderr';
}

/// Whether [args] hold [name] followed by [value].
bool _hasPair(List<String> args, String name, String value) {
  final i = args.indexOf(name);
  return i >= 0 && i + 1 < args.length && args[i + 1] == value;
}

/// The first-frame time a trace file holds, which tells the fake's traces apart: n000 for the n-th.
Object? _traceOf(File file) =>
    (jsonDecode(file.readAsStringSync())
        as Map<String, Object?>)['timeToFirstFrameRasterizedMicros'];

/// A folder of the tools the script uses before it looks for perl, and bash, linked from where they are, for a PATH
/// that has no perl on it.
String _pathWithoutPerl(_Rig rig) {
  final root = rig.scriptRig.root.path;
  final dir = Directory('$root/noperl')..createSync();
  for (final tool in ['dirname', 'bash']) {
    final found =
        (Process.runSync('bash', ['-c', 'command -v $tool']).stdout as String)
            .trim();
    Link('${dir.path}/$tool').createSync(found);
  }
  return '$root/bin:${dir.path}';
}

void main() {
  late _Run run;
  setUpAll(() async {
    final rig = await _Rig.create(
      // A second device is attached, and only the named one may be used.
      devices: '${_header}fake-1\tdevice\nfake-12\tdevice\n\n',
      marks: {'fail-c_fails', for (final key in _stepKeys) 'reader-$key'},
      planted: {
        'perf/stale.perf.json': '{"name": "stale", "metrics": {"x": 1}}\n',
        // An earlier trace's file, as a manual start-up check leaves it.
        'start_up_info.json': '{"timeToFirstFrameRasterizedMicros": 9}\n',
      },
      // The warm-up's, then five launches' in both of Android's forms: 1200, 850, 2039, 1000 and 990 ms.
      drawn: ['+3s0ms', '+1s200ms', '+850ms', '+2s39ms', '+1s0ms', '+990ms'],
    );
    run = await rig.run('fake-1');
  });

  test('run.json is written once, in milliseconds, before the first drive, and each drive, trace, the tour and '
      'search60 gets its time', () {
    final launches = run.launches;
    expect(
      launches,
      hasLength(_suites.length + _traceFiles.length + 2),
      reason: run.why,
    );
    final first = launches.first;
    expect(
      first.runJson,
      isNot('missing'),
      reason: 'the first drive started before run.json was written',
    );
    final started =
        (jsonDecode(first.runJson) as Map<String, Object?>)['startedAtMs'];
    expect(started, isA<int>(), reason: first.runJson);
    expect(
      started! as int,
      greaterThan(100000000000),
      reason: 'below 1e11 is seconds, which compare.dart refuses',
    );
    expect(
      started as int,
      inInclusiveRange(run.startedMs, run.endedMs),
      reason: 'not the clock during the run',
    );
    for (final launch in launches) {
      final what = '${launch.kind} ${launch.args.last}';
      expect(
        launch.runJson,
        first.runJson,
        reason: 'run.json was written again before $what',
      );
      expect(
        launch.modified,
        first.modified,
        reason: 'run.json was written again before $what',
      );
      expect(
        launch.env,
        '$started',
        reason: 'PERF_RUN_STARTED_MS as $what saw it',
      );
    }
    expect(
      run.rig.runJson.readAsStringSync().trim(),
      first.runJson,
      reason: 'run.json was written after the drives',
    );
    expect(
      run.rig.runJsonModified,
      first.modified,
      reason: 'run.json was written after the drives',
    );
  });

  test('every drive keeps the app and skips DDS, and the app is force-stopped after each', () {
    expect(run.calls.take(1 + 2 * _suites.length).toList(), [
      _devices,
      for (final suite in _suites) ...[
        allOf(startsWith('flutter drive '), endsWith('--target $suite')),
        _forceStop,
      ],
    ], reason: run.why);
    for (final drive in run.drives) {
      expect(
        drive.args,
        containsAll(['--no-dds', '--keep-app-running']),
        reason: drive.args.join(' '),
      );
      expect(
        drive.args,
        containsAll(['--profile', '--dart-define=SKYSTREAM_CHANNEL=preview']),
      );
      expect(
        _hasPair(drive.args, '--flavor', 'preview'),
        isTrue,
        reason: drive.args.join(' '),
      );
      expect(
        _hasPair(drive.args, '--driver', 'test_driver/perf_driver.dart'),
        isTrue,
        reason: drive.args.join(' '),
      );
    }
    for (final launch in run.launches) {
      expect(
        Directory(launch.pwd).resolveSymbolicLinksSync(),
        Directory(run.rig.repo).resolveSymbolicLinksSync(),
        reason: 'the script drives, traces and tours from the repository root, wherever it is called from',
      );
    }
  });

  test("the suites' loop drives neither the tour nor search60", () {
    expect(run.targets, _suites, reason: run.why);
    for (final suite in _leftOut) {
      expect(
        run.targets,
        isNot(contains(suite)),
        reason: '$suite is driven by its own script, never by the loop',
      );
    }
  });

  // Ruling 3B-26: memory_tour.sh drives every memory suite, the tour itself and,
  // with --target, plan 3B's others, so the loop drives none of them.
  test('it leaves every memory_*_test.dart and search60 to their own scripts', () async {
    final rig = await _Rig.create(
      more: {
        'memory_calibration_test.dart': 'void main() {}\n',
        // A memory suite that calls traceAction, as the tour does, is left out all the same.
        'memory_trim_test.dart': '''
void main() {
  binding.traceAction(() async {});
}
''',
        // Neither name is a memory suite's, memory_<name>_test.dart, so the loop drives both.
        'e_memory_test.dart': 'void main() {}\n',
        'memoryless_test.dart': 'void main() {}\n',
      },
    );
    final run = await rig.run('fake-1');
    expect(run.targets, [
      ..._suites,
      'integration_test/perf/e_memory_test.dart',
      'integration_test/perf/memoryless_test.dart',
    ], reason: run.why);
    for (final name in [
      'memory_calibration',
      'memory_tour',
      'memory_trim',
      'search60',
    ]) {
      expect(
        run.targets,
        isNot(contains('integration_test/perf/${name}_test.dart')),
        reason: '$name is driven by its own script, never by the loop',
      );
    }
    expect(
      (run.tours.length, run.search60s.length),
      (1, 1),
      reason:
          'the tour and search60 still run, each through its own script\n${run.why}',
    );
  });

  // Plan 3E (I7; Ruling 3E-22): startup.home_cached_ms is a step of its own,
  // as memory_tour.sh --target is. home_cached.sh drives its suite once and
  // makes the cold launches, so the loop leaves the suite out by its name,
  // and this run never calls the script.
  test("the suites' loop leaves home_cached_test out, beside the memory "
      'suites and search60, and the run calls no home_cached.sh', () async {
    final rig = await _Rig.create(
      more: {
        'home_cached_test.dart': 'void main() {}\n',
        // Not the suite's name, so the loop drives it.
        'home_cached_two_test.dart': 'void main() {}\n',
      },
    );
    // A stub that hands over to a fake of its own, as the tour's does: a call
    // of the script would be logged.
    File('${rig.repo}/tool/perf/home_cached.sh')
        .writeAsStringSync('#!/usr/bin/env bash\nexec home_cached "\$@"\n');
    rig.scriptRig.fakeCommand('home_cached', const [
      FakeCall(['*']),
    ]);
    final run = await rig.run('fake-1');
    expect(run.exitCode, 0, reason: run.why);
    expect(run.targets, [
      ..._suites,
      'integration_test/perf/home_cached_two_test.dart',
    ], reason: run.why);
    expect(
      run.targets,
      isNot(contains('integration_test/perf/home_cached_test.dart')),
      reason: 'home_cached.sh drives it, never the loop',
    );
    expect(
      [
        for (final call in run.calls)
          if (call.startsWith('home_cached')) call,
      ],
      isEmpty,
      reason: 'a step of its own, which the run never takes',
    );
    expect(
      (run.tours.length, run.search60s.length),
      (1, 1),
      reason: 'the tour and search60 still run\n${run.why}',
    );
    // The loop says who drives what it leaves out.
    final script = File(_script).readAsStringSync();
    final loop = script.substring(
      script.indexOf('suites=()'),
      script.indexOf('done', script.indexOf('suites=()')),
    );
    expect(
      [
        for (final line in loop.split('\n'))
          if (line.trimLeft().startsWith('#')) line,
      ].join(' '),
      contains('home_cached.sh'),
      reason: "the loop's comment names the suite's driver",
    );
  });

  test(
    'only a suite whose code calls traceAction( gets an endless trace buffer',
    () {
      expect(
        {
          for (final d in run.drives)
            d.args[d.args.indexOf('--target') + 1]: d.args.contains(
              '--endless-trace-buffer',
            ),
        },
        {
          _suites[0]: true,
          _suites[1]: false,
          _suites[2]: false,
          _suites[3]: false,
        },
      );
    },
  );

  test('after the suites come three start-up traces, after the update, after pm clear of the preview app on the '
      'named serial, and once more; each launch with logcat cleared first, and stopped only once the app has logged '
      'its Startup: line, and 1 s more', () {
    expect(
      run.afterSuites.take(_traceCalls.length).toList(),
      _traceCalls,
      reason: run.why,
    );
  });

  test('each trace starts with no start_up_info.json left from before, and is copied to its own file', () {
    expect(
      [for (final t in run.traces) t.leftTrace],
      ['none', 'none', 'none'],
      reason: 'a trace that writes nothing must not pass off an earlier one as its own',
    );
    expect(
      [for (final name in _traceFiles) _traceOf(run.rig.perf(name))],
      [1000, 2000, 3000],
      reason: run.why,
    );
  });

  test('then the cold start: a warm-up launch kept up 10 s after its Startup: line, a speed-profile compile, and five '
      'launches from a force-stop and 5 s to settle, each waited for and its Fully drawn line read; then the tour and '
      'search60', () {
    expect(
      run.afterSuites
          .skip(_traceCalls.length)
          .take(_coldStartCalls.length)
          .toList(),
      _coldStartCalls,
      reason: run.why,
    );
    expect(
      run.afterSuites
          .skip(_traceCalls.length + _coldStartCalls.length)
          .toList(),
      [_tour, _forceStop, _search60, _forceStop],
      reason: run.why,
    );
  });

  test("the cold start's median of the five launches' Fully drawn times, read in both of Android's forms and "
      'without the warm-up, goes into cold_start.perf.json as compare.dart reads it', () {
    expect(run.perfJson('cold_start.perf.json'), {
      'name': 'cold_start',
      'metrics': {'fully_drawn_ms': 1000},
    }, reason: run.stderr);
    for (final ms in [1200, 850, 2039, 1000, 990]) {
      expect(run.stderr, contains('fully drawn after $ms ms'));
    }
    expect(run.stderr, contains("the cold start's median: 1000 ms"));
  });

  test('with tied values the median is the middle one', () async {
    final rig = await _Rig.create(
      drawn: ['+800ms', '+1s100ms', '+900ms', '+1s100ms', '+900ms', '+1s0ms'],
    );
    final tied = await rig.run('fake-1');
    expect(tied.exitCode, 0, reason: tied.why);
    expect(tied.perfJson('cold_start.perf.json'), {
      'name': 'cold_start',
      'metrics': {'fully_drawn_ms': 1000},
    }, reason: 'of 1100, 900, 1100, 900 and 1000 ms\n${tied.stderr}');
  });

  test('on API 28, whose Android logs Fully drawn under ActivityManager, the cold start is measured all the same', () async {
    final rig = await _Rig.create(
      sdk: 28,
      drawn: ['+3s0ms', '+1s100ms', '+900ms', '+1s0ms', '+950ms', '+1s50ms'],
    );
    final old = await rig.run('fake-1');
    expect(old.exitCode, 0, reason: old.why);
    expect(old.afterSuites.skip(_traceCalls.length).toList(), [
      ..._coldStartCalls,
      _tour,
      _forceStop,
      _search60,
      _forceStop,
    ], reason: old.why);
    expect(
      File('${rig.device}/system.log').readAsStringSync(),
      allOf(
        contains(' I ActivityManager: Fully drawn $_activity: +1s50ms'),
        isNot(contains('ActivityTaskManager')),
      ),
      reason: "the rig must log the older form, or this test proves nothing",
    );
    expect(old.perfJson('cold_start.perf.json'), {
      'name': 'cold_start',
      'metrics': {'fully_drawn_ms': 1000},
    }, reason: 'of 1100, 900, 1000, 950 and 1050 ms\n${old.stderr}');
    expect(old.stderr, contains('all 10 steps passed'));
  });

  test('PERF_COLD_SETTLE_S sets the settle before each measured launch, and empty is the default', () async {
    for (final (value, settle) in [('7', 7), ('', 5)]) {
      final rig = await _Rig.create();
      final set = await rig.run('fake-1', env: {'PERF_COLD_SETTLE_S': value});
      expect(set.exitCode, 0, reason: set.why);
      expect(
        set.afterSuites
            .skip(_traceCalls.length)
            .take(_coldStartCalls.length)
            .toList(),
        _coldStart(settle: settle),
        reason: 'PERF_COLD_SETTLE_S="$value"\n${set.why}',
      );
    }
  });

  test("the memory tour runs after the cold start, in the foreground, on the named serial, with the run's "
      'PERF_RUN_STARTED_MS', () {
    final tour = run.tours.single;
    expect(tour.args, ['--serial', 'fake-1']);
    expect(
      tour.sigint,
      'DEFAULT',
      reason: 'SIGINT is ignored in a command started with &, so Ctrl-C would not stop the tour (1J-3\'s review)',
    );
    expect(
      run.drives.first.sigint,
      'IGNORE',
      reason: 'the drives are background jobs, so the check above can tell',
    );
    expect(run.rig.perf('memory_tour.json').existsSync(), isTrue);
  });

  test('search60 runs last, after the tour, through search60.sh on the named serial, as a step of its own', () async {
    final search60 = run.search60s.single;
    expect(search60.args, ['--serial', 'fake-1']);
    expect(run.launches.last.kind, 'search60', reason: run.why);
    expect(
      run.afterSuites
          .skip(_traceCalls.length + _coldStartCalls.length)
          .toList(),
      [_tour, _forceStop, _search60, _forceStop],
      reason:
          'the tour, the app stopped, then search60, and the app stopped after it\n${run.why}',
    );
    expect(
      search60.sigint,
      'DEFAULT',
      reason: 'in the foreground, as the tour, so that Ctrl-C reaches it',
    );
    expect(
      search60.env,
      '${(jsonDecode(search60.runJson) as Map<String, Object?>)['startedAtMs']}',
      reason: "the run's PERF_RUN_STARTED_MS, so that search60.sh leaves run.json alone",
    );
    expect(run.rig.perf('search60.json').existsSync(), isTrue);
    expect(run.stderr, contains('passed: search60 (build/perf/search60.json)'));
    // Its own step: a search60 that fails is that step's failure alone, after a tour that passed.
    final rig = await _Rig.create(marks: {'fail-search60'});
    final failed = await rig.run('fake-1');
    expect(failed.exitCode, 1, reason: failed.why);
    expect(
      failed.stderr,
      allOf(
        contains('passed: the memory tour (build/perf/memory_tour.json)'),
        contains(
          'FAILED (search60.sh exited 1): search60 (build/perf/search60.json)',
        ),
        contains('1 of 10 steps failed'),
      ),
    );
    expect(failed.quietAfterSuites.last, _forceStop, reason: failed.why);
  });

  test('each drive and each trace leads a process group of its own, and neither the tour nor search60 does', () {
    expect(
      [for (final l in run.launches) '${l.kind} ${l.leader}'],
      [
        for (var i = 0; i < _suites.length; i++) 'drive yes',
        for (var i = 0; i < _traceFiles.length; i++) 'run yes',
        'tour no',
        'search60 no',
      ],
      reason: run.why,
    );
  });

  test('nothing a drive or a trace leaves running outlives its step', () async {
    final readers = run.rig.readers;
    expect(readers, hasLength(_stepKeys.length), reason: run.why);
    for (final pid in readers) {
      expect(
        await run.rig.alive(pid),
        isFalse,
        reason:
            'pid $pid outlived its step, as flutter drive --keep-app-running leaves its adb logcat (1J-7\'s '
            'rehearsal)',
      );
    }
  });

  test(
    'a failed suite does not stop the rest, and the run exits 1 with the count',
    () {
      expect(run.exitCode, 1, reason: run.why);
      expect(
        run.targets.indexOf(_suites[3]),
        greaterThan(run.targets.indexOf(_suites[2])),
      );
      expect(run.stderr, contains('1 of 10 steps failed'));
      expect(
        run.stderr,
        contains('FAILED (the drive exited 1): ${_suites[2]}'),
      );
      expect(
        run.stderr,
        allOf(
          contains(
            'passed: the start-up trace after the update (build/perf/start_up_info_after_update.json)',
          ),
          contains(
            'passed: the start-up trace after pm clear (build/perf/start_up_info_first_install.json)',
          ),
          contains(
            'passed: the cold start-up trace (build/perf/start_up_info.json)',
          ),
          contains('passed: the cold start (build/perf/cold_start.perf.json)'),
          contains('passed: the memory tour (build/perf/memory_tour.json)'),
          contains('passed: search60 (build/perf/search60.json)'),
        ),
      );
    },
  );

  test('a run starts from an empty build/perf', () {
    expect(run.rig.perf('stale.perf.json').existsSync(), isFalse);
  });

  test('only the named serial is ever passed to -s, -d or --serial', () {
    for (final call in run.calls) {
      final args = call.split(' ');
      // adb's own -s comes first; a later one, as in `logcat -s flutter`, names a log tag.
      final flag = switch (args.first) {
        'adb' => '-s',
        'flutter' => '-d',
        'tour' || 'search60' => '--serial',
        _ => null,
      };
      if (flag == null) continue;
      final i = args.indexOf(flag);
      expect(i, args.first == 'adb' ? 1 : greaterThan(0), reason: call);
      expect(args[i + 1], 'fake-1', reason: call);
    }
  });

  group('a step that fails is reported, nothing is written for it, and the run carries on', () {
    test('pm clear that fails skips the first-install trace', () async {
      final rig = await _Rig.create(marks: {'fail-pm-clear'});
      final failed = await rig.run('fake-1');
      expect(failed.exitCode, 1, reason: failed.why);
      expect(
        failed.afterSuites.take(11).toList(),
        [
          _clear, _trace, ..._waited, _forceStop, //
          _pmClear,
          _clear, _trace, ..._waited, _forceStop,
        ],
        reason: 'a trace after a failed pm clear would not be a first install',
      );
      expect(
        failed.afterSuites.skip(11).take(_coldStartCalls.length).toList(),
        _coldStartCalls,
        reason: 'the cold start comes next',
      );
      expect(
        failed.stderr,
        allOf(
          contains(
            'FAILED (pm clear said: Failed): the start-up trace after pm clear '
            '(build/perf/start_up_info_first_install.json)',
          ),
          contains('1 of 10 steps failed'),
        ),
      );
      expect(rig.perf(_traceFiles[1]).existsSync(), isFalse);
      // The fake numbers its traces as they come, so the cold one is its second.
      expect(_traceOf(rig.perf(_traceFiles[2])), 2000);
    });

    test('a trace that exits non-zero, or writes no file, copies nothing, and a failed tour counts', () async {
      final rig = await _Rig.create(
        marks: {'fail-trace-1', 'nofile-trace-3', 'fail-tour'},
      );
      final failed = await rig.run('fake-1');
      expect(failed.exitCode, 1, reason: failed.why);
      expect(
        failed.stderr,
        allOf(
          contains(
            'FAILED (flutter run exited 1): the start-up trace after the update '
            '(build/perf/start_up_info_after_update.json)',
          ),
          contains(
            'FAILED (it wrote no build/start_up_info.json): the cold start-up trace '
            '(build/perf/start_up_info.json)',
          ),
          contains(
            'FAILED (memory_tour.sh exited 1): the memory tour (build/perf/memory_tour.json)',
          ),
          contains('3 of 10 steps failed'),
        ),
      );
      expect(rig.perf(_traceFiles[0]).existsSync(), isFalse);
      expect(_traceOf(rig.perf(_traceFiles[1])), 2000);
      expect(rig.perf(_traceFiles[2]).existsSync(), isFalse);
      expect(failed.quietAfterSuites.last, _forceStop, reason: failed.why);
    });

    test('a launch whose Startup: line never comes fails its step after 30 s of looking, and the run carries on', () async {
      // The first-install trace's launch, and the cold start's third measured launch (its fourth am start).
      final rig = await _Rig.create(
        marks: {'no-startup-trace-2', 'no-startup-start-4'},
      );
      final failed = await rig.run('fake-1');
      expect(failed.exitCode, 1, reason: failed.why);
      const noLine =
          'the app logged no Startup: line within 30 s, so its start-up did not complete';
      expect(
        failed.stderr,
        allOf(
          contains(
            'FAILED ($noLine): the start-up trace after pm clear (build/perf/start_up_info_first_install.json)',
          ),
          contains(
            'FAILED ($noLine): the cold start (build/perf/cold_start.perf.json)',
          ),
          contains('2 of 10 steps failed'),
        ),
      );
      expect(rig.perf(_traceFiles[1]).existsSync(), isFalse);
      expect(rig.perf('cold_start.perf.json').existsSync(), isFalse);
      // A wait looks every half second, 61 times at most.
      final looks = failed.calls.where((c) => c == _startupLog).length;
      expect(
        looks,
        2 * 61 + 5,
        reason:
            'two waits that found nothing, and one look each for traces 1 and 3, the warm-up and the first two '
            'measured launches',
      );
      expect(
        failed.calls.where((c) => c == _amStart),
        hasLength(4),
        reason: 'the cold start stops at the launch that failed',
      );
      expect(failed.calls.last, _forceStop, reason: failed.why);
    });

    test('an am start that says Error, answers a Status other than ok, or exits non-zero fails the cold start at '
        'once, with no wait for a Startup: line', () async {
      // The warm-up's am start, and the second and third measured launches'.
      for (final (mark, starts, says) in [
        (
          'error-start-1',
          1,
          'am start said: Error: Activity class {$_activity} does not exist.',
        ),
        ('timeout-start-3', 3, 'am start said: Status: timeout'),
        ('exit-start-4', 4, 'am start exited 1: adb: device offline'),
      ]) {
        final rig = await _Rig.create(marks: {mark});
        final failed = await rig.run('fake-1');
        expect(failed.exitCode, 1, reason: failed.why);
        expect(
          failed.stderr,
          allOf(
            contains(
              'FAILED ($says): the cold start (build/perf/cold_start.perf.json)',
            ),
            contains('1 of 10 steps failed'),
          ),
          reason: mark,
        );
        expect(rig.perf('cold_start.perf.json').existsSync(), isFalse);
        expect(
          failed.calls.where((c) => c == _amStart),
          hasLength(starts),
          reason: 'the cold start stops at the launch that failed',
        );
        final last = failed.calls.lastIndexOf(_amStart);
        expect(
          failed.calls.skip(last + 1).take(2).toList(),
          [_forceStop, _tour],
          reason:
              '$mark: the step ends at once, with no look for a Startup: line\n${failed.why}',
        );
      }
    });

    test('a launch with no Fully drawn line, or a compile that fails, writes no cold start', () async {
      for (final (mark, says) in [
        ('no-drawn-start-2', 'launch 1 of 5 logged no Fully drawn line'),
        ('fail-compile', 'the speed-profile compile said: Failure: no profile'),
      ]) {
        final rig = await _Rig.create(marks: {mark});
        final failed = await rig.run('fake-1');
        expect(failed.exitCode, 1, reason: failed.why);
        expect(
          failed.stderr,
          contains(
            'FAILED ($says): the cold start (build/perf/cold_start.perf.json)',
          ),
          reason: mark,
        );
        expect(rig.perf('cold_start.perf.json').existsSync(), isFalse);
        expect(
          failed.calls.contains(_tour),
          isTrue,
          reason: 'the run carries on',
        );
      }
    });

    test('an app that cannot be stopped after a trace, the tour or search60 fails that step, and so does a trace that '
        'cannot be copied', () async {
      // Force-stops 1 to 4 follow the suites, 5 the first trace, 8 to 19 belong to the cold start's launches, 20
      // ends it, the 21st follows the tour, and the 22nd search60.
      final rig = await _Rig.create(
        marks: {
          'fail-stop-5',
          'fail-stop-21',
          'fail-stop-22',
          'cpfail-trace-2',
        },
      );
      final failed = await rig.run('fake-1');
      expect(failed.exitCode, 1, reason: failed.why);
      expect(
        failed.stderr,
        allOf(
          contains(
            'FAILED ($_pkg could not be stopped after it): the start-up trace after the update '
            '(build/perf/start_up_info_after_update.json)',
          ),
          contains(
            'FAILED (its build/start_up_info.json could not be copied): the start-up trace after pm clear '
            '(build/perf/start_up_info_first_install.json)',
          ),
          contains(
            'FAILED ($_pkg could not be stopped after it): the memory tour (build/perf/memory_tour.json)',
          ),
          contains(
            'FAILED ($_pkg could not be stopped after it): search60 (build/perf/search60.json)',
          ),
          contains('4 of 10 steps failed'),
        ),
      );
      expect(
        failed.calls.where((c) => c == _forceStop),
        hasLength(23),
        reason: 'the app is stopped again on the way out, after search60 left it running',
      );
    });
  });

  test('a leftover that ignores TERM is sent KILL once PERF_KILL_GRACE_S has passed', () async {
    final rig = await _Rig.create(
      marks: {'deaf-reader-b_comments', 'deaf-reader-trace-3', 'timed'},
    );
    final deaf = await rig.run('fake-1', env: {'PERF_KILL_GRACE_S': '1'});
    expect(deaf.exitCode, 0, reason: deaf.why);
    expect(rig.readers, hasLength(2));
    for (final pid in rig.readers) {
      expect(
        await rig.alive(pid),
        isFalse,
        reason: 'pid $pid ignored TERM, and KILL should have ended it',
      );
    }
    // Each step's own window, from its leader's end to the force-stop after
    // it, and not the whole run, whose many fakes a busy machine slows.
    for (final step in ['b_comments', 'trace-3']) {
      final gap = rig.stopAfter(step);
      expect(
        gap,
        lessThan(6),
        reason:
            'the app was stopped ${gap.toStringAsFixed(2)} s after $step '
            'ended: a 1 s grace takes about 1-2 s, and the default 10 s grace '
            'at least 10 s',
      );
    }
  });

  test(
    'a TERM mid-step stops the step and its process group at once, and the app',
    () async {
      final rig = await _Rig.create(
        marks: {'hang-b_comments', 'reader-b_comments'},
      );
      final signalled = await rig.runAndSignal('started-b_comments');
      expect(signalled.exitCode, 143, reason: signalled.why);
      expect(
        signalled.took,
        lessThan(const Duration(seconds: 10)),
        reason: 'the drive hangs for 60 s, and TERM must not wait for it',
      );
      final hung = signalled.drives.last;
      expect(hung.args.last, _suites[1]);
      expect(await rig.alive(hung.pid), isFalse, reason: 'the drive');
      for (final pid in rig.readers) {
        expect(await rig.alive(pid), isFalse, reason: "the drive's reader");
      }
      expect(signalled.calls.last, _forceStop, reason: signalled.why);
      expect(
        signalled.targets,
        _suites.take(2).toList(),
        reason: 'no later step starts',
      );
    },
  );

  group('a run that cannot start exits 2 before it calls the device', () {
    test('no perl on PATH', () async {
      final rig = await _Rig.create();
      final refused = await rig.run('fake-1', path: _pathWithoutPerl(rig));
      expect(refused.exitCode, 2, reason: refused.why);
      expect(refused.stderr, contains('needs perl on PATH'));
      expect(refused.calls, isEmpty);
    });
    for (final name in ['PERF_KILL_GRACE_S', 'PERF_COLD_SETTLE_S']) {
      for (final value in ['soon', '0', '05', '1.5']) {
        test('$name=$value', () async {
          final rig = await _Rig.create();
          final refused = await rig.run('fake-1', env: {name: value});
          expect(refused.exitCode, 2, reason: refused.why);
          expect(
            refused.stderr,
            contains(
              '$name needs a whole number of seconds above 0, not $value',
            ),
          );
          expect(refused.calls, isEmpty);
        });
      }
    }
  });

  group('an unusable serial exits 2 before build/perf is touched', () {
    for (final (what, devices, says) in [
      ('absent', 'emulator-5554\tdevice\n', 'fake-1 is not attached'),
      ('a prefix of another', 'fake-12\tdevice\n', 'fake-1 is not attached'),
      ('offline', 'fake-1\toffline\n', 'fake-1 is offline, not ready'),
      (
        'listed twice',
        'fake-1\tdevice\nfake-1\tdevice\n',
        'lists fake-1 2 times',
      ),
    ]) {
      test(what, () async {
        final rig = await _Rig.create(
          devices: '$_header$devices\n',
          planted: {'perf/planted.txt': 'an earlier run\n'},
        );
        final refused = await rig.run('fake-1');
        expect(refused.exitCode, 2, reason: refused.why);
        expect(refused.stderr, contains(says));
        expect(refused.calls, [
          _devices,
        ], reason: 'no drive, and no call that names a device');
        expect(rig.perf('planted.txt').readAsStringSync(), 'an earlier run\n');
        expect(rig.runJson.existsSync(), isFalse);
      });
    }
  });
}
