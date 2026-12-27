// tool/perf/home_cached.sh, startup.home_cached_ms's producer (plan 3E, Ruling 3E-22), against a fake device on the
// shared script rig (test/tooling/support/script_rig.dart). Each run copies the script and tool/perf/lib.sh into a
// scratch repository in the rig's root, with the rig's fake `adb`, `flutter` and `sleep` first on PATH; the rig logs
// every call they get. The fake device's flutter log is a file: the fake `adb` writes the app's lines there as each
// launch makes them, and reads it back for logcat. Whether the preview app is installed is a file there too: a fresh
// device's has none (plan 3E's exit, Ruling 3E-69). What is pinned is what the script did, as the fakes saw it.
@TestOn('!windows')
@Tags(['alone'])
@Timeout(Duration(minutes: 3))
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../../tool/perf/src/perf_compare.dart' show scanResults;
import 'support/script_rig.dart';

const _script = 'tool/perf/home_cached.sh';
const _lib = 'tool/perf/lib.sh';
const _pkg = 'dev.akash.skystream.preview';
const _activity = '$_pkg/dev.akash.skystream.MainActivity';
const _apk = 'build/app/outputs/flutter-apk/app-preview-profile.apk';
const _onDevice =
    '/data/misc/perfetto-traces/home_cached_launch.perfetto-trace';
const _traceFile = 'home_cached_launch.perfetto-trace';

const _devices = 'adb -s fake-1 devices';
const _listPackages = 'adb -s fake-1 shell pm list packages $_pkg';
const _pmClear = 'adb -s fake-1 shell pm clear $_pkg';
const _forceStop = 'adb -s fake-1 shell am force-stop $_pkg';
const _clear = 'adb -s fake-1 logcat -c';
const _look = 'adb -s fake-1 logcat -d -s flutter';
const _amStart = 'adb -s fake-1 shell am start -W -n $_activity';
const _compile =
    'adb -s fake-1 shell cmd package compile -m speed-profile -f $_pkg';
const _install = 'adb -s fake-1 install -r $_apk';
const _perfetto =
    'adb -s fake-1 shell perfetto -o $_onDevice -t 20s sched freq gfx view am '
    'dalvik';
const _rmTrace = 'adb -s fake-1 shell rm -f $_onDevice';

/// The suite's one drive, as the script must make it.
const _drive =
    'flutter drive --profile --flavor preview '
    '--dart-define=SKYSTREAM_CHANNEL=preview --no-dds --keep-app-running '
    '-d fake-1 --driver test_driver/perf_driver.dart '
    '--target integration_test/perf/home_cached_test.dart';

/// The app's own profile build, as the script must make it.
const _build =
    'flutter build apk --profile --flavor preview '
    '--dart-define=SKYSTREAM_CHANNEL=preview';

/// What comes before the launches: the device checked, the app found installed and its data cleared, the suite driven
/// once, the app it left running stopped, the app's own profile build made, and installed over the suite's.
const _prepared = [
  _devices,
  _listPackages,
  _pmClear,
  _drive,
  _forceStop,
  _build,
  _install,
];

/// One launch: logcat cleared, the app stopped, `am start -W`, then the app's lines looked for until both have come
/// (one comes at once and the other a look later, so it takes two looks), and [after] seconds more.
List<String> _launch({int after = 1}) => [
  _clear,
  _forceStop,
  _amStart,
  _look,
  'sleep 0.5',
  _look,
  'sleep $after',
];

/// The warm-up launch, kept up 10 s after its lines, and the compile.
final _warmUp = [..._launch(after: 10), _forceStop, _compile];

/// One of the five launches: from a force-stop and [settle] seconds to settle.
List<String> _measured({int settle = 5}) => [
  _forceStop,
  'sleep $settle',
  ..._launch(),
];

/// The end, however the run ends once it has touched the app: the app stopped, found installed, and its data cleared.
const _end = [_forceStop, _listPackages, _pmClear];

/// A whole run that passes, without `--trace`.
final _passing = [
  ..._prepared,
  ..._warmUp,
  for (var k = 0; k < 5; k++) ..._measured(),
  ..._end,
];

/// The fake `adb`'s calls, by their words, for any serial.
const _devicesWords = ['-s', '*', 'devices'];
const _listWords = ['-s', '*', 'shell', 'pm', 'list', 'packages', _pkg];
const _pmClearWords = ['-s', '*', 'shell', 'pm', 'clear', _pkg];
const _stopWords = ['-s', '*', 'shell', 'am', 'force-stop', _pkg];
const _clearWords = ['-s', '*', 'logcat', '-c'];
const _lookWords = ['-s', '*', 'logcat', '-d', '-s', 'flutter'];
const _startWords = ['-s', '*', 'shell', 'am', 'start', '-W', '-n', _activity];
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

/// A package on the fake device whose name holds the preview's, which `pm list packages` lists beside it, as its filter
/// matches any package whose name holds the filter: never the preview app itself.
const _decoy = '$_pkg.decoy';

const _header = 'List of devices attached\n';
const _oneDevice = '${_header}fake-1\tdevice\n\n';

/// The fake `adb`'s table. It answers `devices` with [devices], and takes the preview app's `pm clear`, force-stop,
/// compile and `am start`, logcat's clear and dump, an install, and Perfetto's trace, its pull and its removal, for
/// any serial, so the log shows which serial and package the script named. Any other call is one the script should
/// not make. The device's files are in [device].
///
/// - The n-th `am start`, of the first eight and any [cached] or [marks] name, logs the app's `Home cached: +<ms> ms`
///   line, `ms` the n-th of [cached] (1000 + n when there is none), unless [marks] has `no-cached-start-<n>`, and its
///   `Startup:` line, unless it has `no-startup-start-<n>`.
///   On an odd n the Home cached line comes a look later than Startup, and on an even n the other way round: a line
///   held back goes to the device's `pending`, which the next logcat dump moves into the log after it reads it.
/// - `pm list packages` lists [_decoy], and the preview app while it is installed: the device's `installed` file, there
///   unless the rig was made with `not-installed`, and made by the drive and the install. With `pm-list-error` it says
///   only that the package manager can't be reached, as a device's shell does, and exits 0. With `pm-list-exit` it
///   lists nothing, and adb says the connection closed and exits 1, as when the device drops the call.
/// - `pm clear` and the compile answer as an older device's shell does, with CR LF and exit 0 either way: `Success`,
///   or a failure with `fail-pm-clear-<n>` for the n-th clear, or `fail-compile`. A `pm clear` of the preview app while
///   it isn't installed says `Failed`, as a device's does.
/// - The install fails when its APK isn't there, as adb does, or with `fail-install`; else it installs the app.
/// - Perfetto's trace writes the trace on the device as it ends on its own, 0.3 s on, and none when it is stopped
///   before that, as a TERM to its group stops it; the pull copies the trace to its last word.
List<FakeCall> _adb({
  required String device,
  required String devices,
  required Set<String> marks,
  required List<int> cached,
}) {
  final log = shellQuoted('$device/flutter.log');
  final pending = shellQuoted('$device/pending');
  final onDevice = shellQuoted('$device/trace.bin');
  final installed = shellQuoted('$device/installed');
  final startMark = RegExp(r'^no-(?:cached|startup)-start-(\d+)$');
  final ownStarts = [
    8,
    cached.length,
    for (final mark in marks)
      if (startMark.firstMatch(mark) case final match?) int.parse(match[1]!),
  ].fold(0, (last, n) => n > last ? n : last);
  FakeCall start(int? n) {
    final at = '${n ?? 0}'.padLeft(2, '0');
    final ms = n != null && n <= cached.length
        ? cached[n - 1]
        : 1000 + (n ?? 0);
    final (cachedTo, startupTo) = (n ?? 0).isOdd
        ? (pending, log)
        : (log, pending);
    return FakeCall(
      _startWords,
      count: n,
      sideEffect: [
        if (!marks.contains('no-startup-start-$n'))
          "printf '%s\\n' ${shellQuoted('11-06 10:00:$at.500  4321  4350 I flutter : [info] | Startup: bootstrap 0 ms · firstIdle 2400 ms')} >> $startupTo",
        if (!marks.contains('no-cached-start-$n'))
          "printf '%s\\n' ${shellQuoted('11-06 10:00:$at.400  4321  4350 I flutter : [info] | Home cached: +$ms ms')} >> $cachedTo",
      ].join('\n'),
      stdout:
          'Starting: Intent { cmp=$_activity }\r\nStatus: ok\r\n'
          'LaunchState: COLD\r\nComplete\r\n',
    );
  }

  return [
    FakeCall(_devicesWords, stdout: devices),
    if (marks.contains('pm-list-exit'))
      const FakeCall(_listWords, stderr: 'error: closed\n', exitCode: 1)
    else
      FakeCall(
        _listWords,
        sideEffect: marks.contains('pm-list-error')
            ? "printf 'Error: Could not access the Package Manager.  Is the "
                  "system running?\\r\\n'"
            : [
                "printf 'package:%s\\r\\n' ${shellQuoted(_decoy)}",
                'if [ -f $installed ]; then '
                    "printf 'package:%s\\r\\n' ${shellQuoted(_pkg)}; fi",
              ].join('\n'),
      ),
    for (final mark in marks)
      if (RegExp(r'^fail-pm-clear-(\d+)$').firstMatch(mark) case final match?)
        FakeCall(
          _pmClearWords,
          count: int.parse(match[1]!),
          stdout: 'Failed\r\n',
        ),
    FakeCall(
      _pmClearWords,
      sideEffect: "[ -f $installed ] || { printf 'Failed\\r\\n'; exit 0; }",
      stdout: 'Success\r\n',
    ),
    const FakeCall(_stopWords),
    FakeCall(
      _compileWords,
      stdout: marks.contains('fail-compile')
          ? 'Failure: no profile\r\n'
          : 'Success\r\n',
    ),
    FakeCall(_clearWords, sideEffect: ': > $log\nrm -f $pending'),
    FakeCall(
      _lookWords,
      sideEffect:
          'cat $log\n'
          'if [ -f $pending ]; then cat $pending >> $log; rm -f $pending; fi',
    ),
    for (var n = 1; n <= ownStarts; n++) start(n),
    start(null),
    FakeCall(
      const ['-s', '*', 'install', '-r', '*'],
      sideEffect: marks.contains('fail-install')
          ? "printf 'Performing Streamed Install\\nadb: failed to install %s: "
                "Failure [INSTALL_FAILED_UPDATE_INCOMPATIBLE]\\n' \"\${@: -1}\"; "
                'exit 1'
          : '[ -f "\${@: -1}" ] || { printf \'adb: failed to stat %s: No such '
                'file or directory\\n\' "\${@: -1}" >&2; exit 1; }\n'
                'touch $installed',
      stdout: 'Performing Streamed Install\nSuccess\n',
    ),
    FakeCall(const [
      '-s',
      '*',
      'shell',
      'perfetto',
      '*',
    ], sideEffect: '/bin/sleep 0.3\nprintf TRACE > $onDevice'),
    FakeCall(
      const ['-s', '*', 'pull', '*'],
      sideEffect: 'cp $onDevice "\${@: -1}" || exit 1',
      stdout: '1 file pulled.\n',
    ),
    const FakeCall(['-s', '*', 'shell', 'rm', '-f', '*']),
  ];
}

/// The fake `flutter`'s table: the suite's drive, which notes in the device's `drive-saw` the run.json its folder held
/// as it began, and installs the app on the device, as a drive does before it runs the suite; it fails with
/// `fail-drive` before it installs anything, as a drive whose build fails does, or with `hang-drive` notes its pid in
/// `drive-pid` and runs 60 s; and the app's build, which writes its APK, relative to the folder it runs in, unless
/// `fail-build`. Anything else is unexpected.
List<FakeCall> _flutter({required String device, required Set<String> marks}) {
  final saw = shellQuoted('$device/drive-saw');
  final hang = marks.contains('hang-drive');
  return [
    FakeCall(
      const ['drive', '*'],
      sideEffect: [
        'cat build/perf/run.json > $saw 2> /dev/null || echo missing > $saw',
        if (!marks.contains('fail-drive'))
          'touch ${shellQuoted('$device/installed')}',
        if (hang) 'echo \$\$ > ${shellQuoted('$device/drive-pid')}',
      ].join('\n'),
      delay: hang ? const Duration(seconds: 60) : Duration.zero,
      exitCode: marks.contains('fail-drive') ? 1 : 0,
    ),
    FakeCall(
      const ['build', 'apk', '*'],
      sideEffect: marks.contains('fail-build')
          ? ''
          : 'mkdir -p build/app/outputs/flutter-apk\n'
                'printf APK > ${shellQuoted(_apk)}',
      exitCode: marks.contains('fail-build') ? 1 : 0,
    ),
    const FakeCall(['*'], exitCode: 65),
  ];
}

/// A fake device on the shared script rig: a scratch repository in the rig's root, holding a copy of the script and
/// lib.sh, and the device's files, with the fakes on PATH. [marks] tell the fakes what to do, [cached] are the
/// Home cached times the `am start`s log in turn, and [planted] files under the repository's build/. The preview app is
/// installed unless [marks] holds `not-installed`, as on a fresh boot.
class _Rig {
  _Rig._(this.scriptRig);

  static Future<_Rig> create({
    String devices = _oneDevice,
    Set<String> marks = const {},
    List<int> cached = const [],
    Map<String, String> planted = const {},
  }) async {
    final rig = _Rig._(await ScriptRig.create());
    final repo = rig.repo;
    Directory('$repo/tool/perf').createSync(recursive: true);
    File(_script).copySync('$repo/$_script');
    // The rig runs it by its shebang.
    final chmod = Process.runSync('chmod', ['755', '$repo/$_script']);
    expect(chmod.exitCode, 0, reason: '${chmod.stderr}');
    File(_lib).copySync('$repo/$_lib');
    Directory(rig.device).createSync();
    File('${rig.device}/flutter.log').writeAsStringSync('');
    if (!marks.contains('not-installed')) {
      File('${rig.device}/installed').writeAsStringSync('');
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
          device: rig.device,
          devices: devices,
          marks: marks,
          cached: cached,
        ),
      )
      ..fakeCommand('flutter', _flutter(device: rig.device, marks: marks))
      ..fakeCommand('sleep', const [
        FakeCall(['*']),
      ]);
    return rig;
  }

  final ScriptRig scriptRig;

  /// The scratch repository's root, where the script works from.
  String get repo => '${scriptRig.root.path}/repo';

  /// The fake device's files.
  String get device => '${scriptRig.root.path}/device';

  File perf(String name) => File('$repo/build/perf/$name');

  /// Runs the script with [args] from the rig's root, outside the repository, with nothing of the test's environment
  /// but PATH, HOME and [env].
  Future<_Run> run(
    List<String> args, {
    Map<String, String> env = const {},
  }) async {
    final startedMs = DateTime.now().millisecondsSinceEpoch;
    final run = await scriptRig.run(['$repo/$_script', ...args], env: env);
    final code = await run.exitCode;
    return _Run(
      this,
      code,
      run.stderr,
      startedMs,
      DateTime.now().millisecondsSinceEpoch,
    );
  }
}

/// One finished run of the script.
class _Run {
  _Run(this.rig, this.exitCode, this.stderr, this.startedMs, this.endedMs);

  final _Rig rig;
  final int exitCode;
  final String stderr;
  final int startedMs;
  final int endedMs;

  /// Every call the fakes got, in order, as `adb <args>`, `flutter <args>` or `sleep <args>`.
  List<String> get calls => [
    for (final call in rig.scriptRig.log)
      '${call.name} ${call.words.join(' ')}',
  ];

  String get why =>
      'exit $exitCode\ncalls:\n${calls.join('\n')}\nstderr:\n$stderr';
}

/// The JSON object in [file].
Map<String, Object?> _json(File file) =>
    jsonDecode(file.readAsStringSync()) as Map<String, Object?>;

/// Whether [pid] is a running process. One that has ended may wait a moment to be reaped, and a process that is not
/// yet reaped still answers kill -0, so this looks again for up to 3 s.
Future<bool> _alive(String pid) async {
  for (var i = 0; i < 30; i++) {
    if (Process.runSync('kill', ['-0', pid]).exitCode != 0) return false;
    await Future<void>.delayed(const Duration(milliseconds: 100));
  }
  return true;
}

void main() {
  test("it clears the preview app's data, drives home_cached_test once with --keep-app-running, then installs the "
      "app's profile build over it with adb install -r", () async {
    final rig = await _Rig.create();
    final run = await rig.run(['--serial', 'fake-1']);
    expect(run.exitCode, 0, reason: run.why);
    expect(
      run.calls.take(_prepared.length).toList(),
      _prepared,
      reason: run.why,
    );
    final drives = [
      for (final call in rig.scriptRig.log)
        if (call.name == 'flutter' && call.matches(const ['drive', '*'])) call,
    ];
    expect(
      drives,
      hasLength(1),
      reason: 'one drive: a second empties the install (Ruling 3D-45)',
    );
    expect(
      drives.single.words,
      containsAll(['--keep-app-running', '--no-dds', '--profile']),
      reason: 'kept installed, as the launches after it need',
    );
    // The app's build comes after the drive, whose own build of the suite goes to the same APK, and is the one
    // installed, over the suite's, its data kept.
    expect(run.calls.indexOf(_build), greaterThan(run.calls.indexOf(_drive)));
    expect(File('${rig.repo}/$_apk').readAsStringSync(), 'APK');
    expect(
      [
        for (final call in rig.scriptRig.log)
          if (call.matches(const ['-s', '*', 'install', '*']))
            call.words.join(' '),
      ],
      ['-s fake-1 install -r $_apk'],
      reason: 'installed once, over the suite, keeping its data',
    );
  });

  test('it warms up and compiles, then makes five launches from a force-stop, each waiting for Home cached and '
      'Startup', () async {
    final rig = await _Rig.create();
    final run = await rig.run(['--serial', 'fake-1']);
    expect(run.exitCode, 0, reason: run.why);
    expect(run.calls, _passing, reason: run.why);
    // Each launch waited for both its lines, whichever came last, and its time was read: the second to the sixth am
    // start's.
    expect(
      [
        for (final line in run.stderr.split('\n'))
          if (line.contains(' of 5: Home cached after ')) line,
      ],
      [
        for (var k = 1; k <= 5; k++)
          'home_cached: launch $k of 5: Home cached after ${1001 + k} ms',
      ],
    );
    // PERF_COLD_SETTLE_S sets the settle before each, and empty is the default.
    for (final (settle, env) in [
      (9, const {'PERF_COLD_SETTLE_S': '9'}),
      (5, const {'PERF_COLD_SETTLE_S': ''}),
    ]) {
      final settled = await (await _Rig.create()).run([
        '--serial',
        'fake-1',
      ], env: env);
      expect(settled.exitCode, 0, reason: settled.why);
      expect(settled.calls, [
        ..._prepared,
        ..._warmUp,
        for (var k = 0; k < 5; k++) ..._measured(settle: settle),
        ..._end,
      ], reason: settled.why);
    }
  });

  test("it writes the five launches' median into its out file as startup.home_cached_ms", () async {
    // The warm-up's time, then the five launches': 1500, 1200, 2100, 900 and 1200, in Home cached's form.
    final rig = await _Rig.create(cached: [9999, 1500, 1200, 2100, 900, 1200]);
    final run = await rig.run(['--serial', 'fake-1']);
    expect(run.exitCode, 0, reason: run.why);
    final out = rig.perf('home_cached.perf.json');
    expect(
      _json(out),
      {
        'name': 'startup',
        'metrics': {'home_cached_ms': 1200},
      },
      reason:
          'the middle of 900, 1200, 1200, 1500 and 2100, the warm-up left out',
    );
    // As compare.dart reads it: fresh beside the run's run.json, startup.home_cached_ms.
    final scan = scanResults(Directory('${rig.repo}/build/perf'));
    expect(scan.stale, isEmpty);
    expect(scan.metrics, {'startup.home_cached_ms': 1200});
    expect(
      run.stderr,
      contains(
        "home_cached: the median: 1200 ms, of 1500 1200 2100 900 1200 ms",
      ),
    );
  });

  test('it writes a fresh run.json in integer milliseconds beside its out file, unless PERF_RUN_STARTED_MS is set, '
      'and refuses a folder that holds other results', () async {
    // Its own folder, absent before: run.json written there once, in milliseconds, before the drive.
    var rig = await _Rig.create();
    var run = await rig.run(['--serial', 'fake-1']);
    expect(run.exitCode, 0, reason: run.why);
    final runJson = _json(rig.perf('run.json'));
    final started = runJson['startedAtMs'];
    expect(started, isA<int>(), reason: '$runJson');
    expect(
      started! as int,
      greaterThan(100000000000),
      reason: 'below 1e11 is seconds, which compare.dart refuses',
    );
    expect(started as int, inInclusiveRange(run.startedMs, run.endedMs));
    expect(
      File('${rig.device}/drive-saw').readAsStringSync().trim(),
      rig.perf('run.json').readAsStringSync().trim(),
      reason: 'written before the drive, and not again',
    );
    expect(
      rig
          .perf('home_cached.perf.json')
          .lastModifiedSync()
          .millisecondsSinceEpoch,
      greaterThanOrEqualTo(started),
    );

    // --out names another folder, from the caller's: its run.json goes beside it.
    rig = await _Rig.create();
    run = await rig.run([
      '--serial',
      'fake-1',
      '--out',
      'results/home.perf.json',
    ]);
    expect(run.exitCode, 0, reason: run.why);
    final results = '${rig.scriptRig.root.path}/results';
    expect(_json(File('$results/home.perf.json'))['metrics'], {
      'home_cached_ms': 1004,
    });
    expect(_json(File('$results/run.json'))['startedAtMs'], isA<int>());
    expect(
      rig.perf('run.json').existsSync(),
      isFalse,
      reason: 'and none in build/perf',
    );

    // A folder of its own that holds only what a run of it leaves: taken, the old file and trace gone first.
    rig = await _Rig.create(
      planted: {
        'perf/run.json': '{"startedAtMs": 100000000000}\n',
        'perf/home_cached.perf.json':
            '{"name": "startup", "metrics": {"home_cached_ms": 1}}\n',
        'perf/$_traceFile': 'OLD',
      },
    );
    run = await rig.run(['--serial', 'fake-1']);
    expect(run.exitCode, 0, reason: run.why);
    expect(
      _json(rig.perf('run.json'))['startedAtMs'],
      greaterThanOrEqualTo(run.startedMs),
    );
    expect(_json(rig.perf('home_cached.perf.json'))['metrics'], {
      'home_cached_ms': 1004,
    });
    expect(
      rig.perf(_traceFile).existsSync(),
      isFalse,
      reason: 'no trace of this run',
    );

    // With PERF_RUN_STARTED_MS, another script owns the folder and its run.json: both are left as they are.
    const ownerRunJson = '{"startedAtMs": 100000000000}\n';
    rig = await _Rig.create(
      planted: {
        'perf/run.json': ownerRunJson,
        'perf/cold_start.perf.json': '{"name": "cold_start", "metrics": {}}\n',
      },
    );
    run = await rig.run(
      ['--serial', 'fake-1'],
      env: {'PERF_RUN_STARTED_MS': '100000000000'},
    );
    expect(run.exitCode, 0, reason: run.why);
    expect(rig.perf('run.json').readAsStringSync(), ownerRunJson);
    expect(rig.perf('cold_start.perf.json').existsSync(), isTrue);
    expect(_json(rig.perf('home_cached.perf.json'))['metrics'], {
      'home_cached_ms': 1004,
    });

    // Without it, a folder that holds another result is refused, before any device call: a new run.json there would
    // make that file stale.
    rig = await _Rig.create(
      planted: {
        'perf/cold_start.perf.json': '{"name": "cold_start", "metrics": {}}\n',
      },
    );
    run = await rig.run(['--serial', 'fake-1']);
    expect(run.exitCode, 2, reason: run.why);
    expect(
      run.stderr,
      contains('build/perf holds cold_start.perf.json, which is not this run'),
    );
    expect(run.calls, isEmpty, reason: 'nothing on the device is touched');
    expect(rig.perf('run.json').existsSync(), isFalse);
    expect(rig.perf('cold_start.perf.json').existsSync(), isTrue);
  });

  test('a launch with no Home cached line within 30 s fails the step and writes no file', () async {
    // The third of the five launches, the fourth am start.
    var rig = await _Rig.create(marks: {'no-cached-start-4'});
    var run = await rig.run(['--serial', 'fake-1']);
    expect(run.exitCode, 1, reason: run.why);
    expect(
      run.stderr,
      contains(
        'home_cached: FAILED: launch 3 of 5: the app logged no Home cached: line within 30 s',
      ),
    );
    expect(rig.perf('home_cached.perf.json').existsSync(), isFalse);
    // Its wait looked every half second, 61 times at most, then the step ended.
    final last = run.calls.lastIndexOf(_amStart);
    final after = run.calls.skip(last + 1).toList();
    expect(after.where((c) => c == _look), hasLength(61), reason: run.why);
    expect(after.where((c) => c == 'sleep 0.5'), hasLength(60));
    expect(
      run.calls.where((c) => c == _amStart),
      hasLength(4),
      reason: 'no launch after it',
    );
    expect(after.skip(121).toList(), _end, reason: run.why);

    // The warm-up's likewise, with no compile after it.
    rig = await _Rig.create(marks: {'no-cached-start-1'});
    run = await rig.run(['--serial', 'fake-1']);
    expect(run.exitCode, 1, reason: run.why);
    expect(
      run.stderr,
      contains(
        'home_cached: FAILED: the warm-up launch: the app logged no Home cached: line within 30 s',
      ),
    );
    expect(run.calls, isNot(contains(_compile)));
    expect(rig.perf('home_cached.perf.json').existsSync(), isFalse);
  });

  test('--trace adds one launch under a Perfetto trace and pulls the trace beside the out file', () async {
    // The traced launch's time, 100, is no part of the median: counted, it would make it 1200.
    final rig = await _Rig.create(
      cached: [9999, 1500, 1200, 2100, 900, 1300, 100],
    );
    final run = await rig.run(['--serial', 'fake-1', '--trace']);
    expect(run.exitCode, 0, reason: run.why);
    expect(_json(rig.perf('home_cached.perf.json'))['metrics'], {
      'home_cached_ms': 1300,
    });
    final pulled = rig.perf(_traceFile);
    expect(
      pulled.readAsStringSync(),
      'TRACE',
      reason: "the trace pulled once Perfetto had written it, at its end",
    );
    // The trace starts in the background, so its call may log a moment after the next one: the rest is in order.
    final pull =
        'adb -s fake-1 pull $_onDevice ${rig.repo}/build/perf/$_traceFile';
    expect(run.calls.where((c) => c != _perfetto).toList(), [
      ..._prepared,
      ..._warmUp,
      for (var k = 0; k < 5; k++) ..._measured(),
      _forceStop,
      'sleep 5',
      'sleep 2',
      ..._launch(),
      pull,
      _rmTrace,
      ..._end,
    ], reason: run.why);
    expect(
      run.calls.where((c) => c == _perfetto),
      hasLength(1),
      reason: 'sched, freq, gfx, view, am and dalvik, 20 s',
    );
    expect(
      run.calls.indexOf(_perfetto),
      lessThan(run.calls.lastIndexOf(_amStart)),
      reason: 'the trace runs while the app starts',
    );

    // Without it, no trace.
    final plain = await (await _Rig.create()).run(['--serial', 'fake-1']);
    expect(plain.exitCode, 0, reason: plain.why);
    expect(plain.calls.where((c) => c.contains('perfetto')), isEmpty);
  });

  test("it clears the app's data again at its end, however it ends, and names the preview package alone", () async {
    final runs = <_Run>[];
    // It passes; its drive fails; a launch has no Home cached line; its build fails.
    for (final marks in [
      <String>{},
      {'fail-drive'},
      {'no-cached-start-3'},
      {'fail-build'},
      {'fail-install'},
    ]) {
      final rig = await _Rig.create(marks: marks);
      final run = await rig.run(['--serial', 'fake-1']);
      expect(run.exitCode, marks.isEmpty ? 0 : 1, reason: '$marks\n${run.why}');
      expect(
        run.calls.skip(run.calls.length - _end.length).toList(),
        _end,
        reason: '$marks\n${run.why}',
      );
      runs.add(run);
    }

    // A TERM to the script alone mid-drive: the drive stopped with its process group, the app stopped, its data
    // cleared, and the run ended at once.
    final rig = await _Rig.create(marks: {'hang-drive'});
    final started = await rig.scriptRig.run([
      '${rig.repo}/$_script',
      '--serial',
      'fake-1',
    ]);
    final pidFile = File('${rig.device}/drive-pid');
    for (var i = 0; i < 300 && !pidFile.existsSync(); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
    expect(pidFile.existsSync(), isTrue, reason: started.stderr);
    Process.killPid(started.pid, ProcessSignal.sigterm);
    final code = await started.exitCode.timeout(
      const Duration(seconds: 30),
      onTimeout: () {
        started.signal(ProcessSignal.sigkill);
        return -1;
      },
    );
    final calls = [
      for (final call in rig.scriptRig.log)
        '${call.name} ${call.words.join(' ')}',
    ];
    expect(code, 143, reason: started.stderr);
    expect(
      calls.skip(calls.length - _end.length).toList(),
      _end,
      reason: calls.join('\n'),
    );
    expect(
      await _alive(pidFile.readAsStringSync().trim()),
      isFalse,
      reason: 'the drive outlived the run',
    );

    // Every call that names a package names the preview app's, and every build its flavor.
    for (final call in [
      for (final run in runs) ...run.rig.scriptRig.log,
      ...rig.scriptRig.log,
    ]) {
      for (final word in call.words) {
        if (word.contains('dev.akash.skystream')) {
          expect([_pkg, _activity], contains(word), reason: '$call');
        }
      }
      if (call.name == 'flutter') {
        expect(
          call.words,
          containsAll([
            '--flavor',
            'preview',
            '--dart-define=SKYSTREAM_CHANNEL=preview',
          ]),
        );
      }
    }
  });

  // Plan 3E's exit (Ruling 3E-69): on a fresh boot the preview app isn't installed, and pm clear of it says Failed. The
  // step asks pm list packages first: a package that isn't installed has no data to clear, at the start and at the
  // end, and a package whose name merely holds the preview's is not it.
  test("a package that isn't installed has no data to clear: the clear is skipped, the drive goes on, and the end is "
      'clean', () async {
    // A fresh device: the drive installs the app, and the end clears it.
    var rig = await _Rig.create(marks: {'not-installed'});
    var run = await rig.run(['--serial', 'fake-1']);
    expect(run.exitCode, 0, reason: run.why);
    expect(run.calls.take(5).toList(), [
      _devices,
      _listPackages,
      _drive,
      _forceStop,
      _build,
    ], reason: 'no clear before the drive\n${run.why}');
    expect(
      run.calls.skip(run.calls.length - _end.length).toList(),
      _end,
      reason: run.why,
    );
    expect(
      run.calls.where((call) => call == _pmClear),
      hasLength(1),
      reason: "the end's clear alone",
    );
    expect(
      run.stderr,
      contains(
        "home_cached: $_pkg isn't installed, so it has no data to clear",
      ),
    );
    expect(_json(rig.perf('home_cached.perf.json'))['metrics'], {
      'home_cached_ms': 1004,
    });

    // Its drive fails before it installs anything: the end finds nothing to clear, and the step fails for its drive
    // alone.
    rig = await _Rig.create(marks: {'not-installed', 'fail-drive'});
    run = await rig.run(['--serial', 'fake-1']);
    expect(run.exitCode, 1, reason: run.why);
    expect(run.calls, [
      _devices,
      _listPackages,
      _drive,
      _forceStop,
      _listPackages,
    ], reason: run.why);
    expect(
      run.stderr,
      contains(
        'home_cached: FAILED: the drive of '
        'integration_test/perf/home_cached_test.dart exited 1',
      ),
    );
    expect(run.stderr, isNot(contains('pm clear')), reason: run.why);
    // What its end says (M2, Ruling 3E-70): that the app has no data to clear, as its start said, and no failed clear.
    expect(
      "isn't installed, so it has no data to clear"
          .allMatches(run.stderr)
          .length,
      2,
      reason: 'the start and the end each say it\n${run.why}',
    );
    expect(
      run.stderr,
      isNot(
        contains("a later step would start with HomeSteps' provider chosen"),
      ),
      reason: run.why,
    );
  });

  test('an installed package whose pm clear fails fails the step, as before: at the start, before the drive, and at '
      'the end', () async {
    // At the start: the step stops at once, and its end clears the app.
    var rig = await _Rig.create(marks: {'fail-pm-clear-1'});
    var run = await rig.run(['--serial', 'fake-1']);
    expect(run.exitCode, 1, reason: run.why);
    expect(
      run.stderr,
      contains('home_cached: FAILED: pm clear of $_pkg said: Failed'),
    );
    expect(run.calls, [
      _devices,
      _listPackages,
      _pmClear,
      ..._end,
    ], reason: run.why);

    // At the end, after five launches that passed: the step fails, its file written.
    rig = await _Rig.create(marks: {'fail-pm-clear-2'});
    run = await rig.run(['--serial', 'fake-1']);
    expect(run.exitCode, 1, reason: run.why);
    expect(
      run.stderr,
      contains(
        'home_cached: FAILED: pm clear of $_pkg said: Failed, so a later step '
        "would start with HomeSteps' provider chosen",
      ),
    );
    expect(run.calls, _passing, reason: run.why);
    expect(rig.perf('home_cached.perf.json').existsSync(), isTrue);
  });

  // Beyond the brief: a device that answers pm list packages with anything but packages can't say whether the app is
  // installed, so its answer is never read as "not installed", which would leave a chosen provider behind unsaid.
  test("a device whose package manager can't say what is installed fails the step, at the start and at its "
      'end', () async {
    final rig = await _Rig.create(marks: {'pm-list-error'});
    final run = await rig.run(['--serial', 'fake-1']);
    expect(run.exitCode, 1, reason: run.why);
    expect(run.calls, [
      _devices,
      _listPackages,
      _forceStop,
      _listPackages,
    ], reason: run.why);
    expect(
      run.stderr,
      contains(
        'home_cached: FAILED: pm list packages $_pkg said: Error: Could not '
        'access the Package Manager.',
      ),
    );
    expect(
      run.stderr,
      contains("so a later step would start with HomeSteps' provider chosen"),
      reason: 'its end says it could not clear',
    );
  });

  // M4 (Ruling 3E-70): a pm list packages that exits non-zero can't say either. It listed nothing, which is never read
  // as "not installed": the step fails at its start, naming the call and its exit, and its end can't clear.
  test('a pm list packages that exits non-zero fails the step at the start, naming it, and at its end', () async {
    final rig = await _Rig.create(marks: {'pm-list-exit'});
    final run = await rig.run(['--serial', 'fake-1']);
    expect(run.exitCode, 1, reason: run.why);
    expect(run.calls, [
      _devices,
      _listPackages,
      _forceStop,
      _listPackages,
    ], reason: run.why);
    expect(
      LineSplitter.split(run.stderr),
      containsAllInOrder([
        'home_cached: FAILED: pm list packages $_pkg exited 1: error: closed',
        'home_cached: FAILED: pm list packages $_pkg exited 1: error: closed, '
            "so a later step would start with HomeSteps' provider chosen",
      ]),
      reason: run.why,
    );
  });

  // Beyond the brief's seven: what it refuses before it touches anything.
  test('with no --serial, a word it does not know, a settle that is no whole number of seconds, or a device that is '
      'not attached, it exits 2 and touches no data', () async {
    for (final (args, env, devices) in [
      (<String>[], const <String, String>{}, _oneDevice),
      (['--serial', 'fake-1', '--fast'], const <String, String>{}, _oneDevice),
      (['--serial', 'fake-1'], const {'PERF_COLD_SETTLE_S': '0'}, _oneDevice),
      (
        ['--serial', 'fake-1'],
        const <String, String>{},
        '${_header}fake-2\tdevice\n\n',
      ),
    ]) {
      final rig = await _Rig.create(devices: devices);
      final run = await rig.run(args, env: env);
      expect(run.exitCode, 2, reason: '$args $env\n${run.why}');
      expect(
        run.calls,
        isNot(contains(_pmClear)),
        reason: '$args $env\n${run.why}',
      );
      expect(rig.perf('run.json').existsSync(), isFalse, reason: '$args $env');
    }
  });
}
