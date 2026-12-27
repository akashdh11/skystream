// The memory tour script (tool/perf/memory_tour.sh) against a fake device: a fake `adb` that serves the
// fixtures and logs every call with its time, and a fake `flutter` whose drive prints the PERF_TOUR lines.
// The tours run side by side, started in setUpAll; each test reads one.
@TestOn('!windows')
@Tags(['alone'])
@Timeout(Duration(minutes: 3))
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../../tool/perf/src/meminfo.dart';
import '../../tool/perf/src/perf_compare.dart' show collectResults;

const _pkg = 'dev.akash.skystream.preview';
const _script = 'tool/perf/memory_tour.sh';

String _fixture(String name) =>
    File('test/tooling/fixtures/$name').readAsStringSync();

/// The step as the tour writes it: its name, whether the budget counts it, then
/// the sample's fields.
Map<String, Object?> _step(
  String name,
  String fixture, {
  bool budgeted = true,
}) => {
  'name': name,
  'budgeted': budgeted,
  ...parseMeminfo(_fixture(fixture)).toJson(),
};

/// The fake device. adb shell on an older device ends lines with CR LF, so its
/// shell output does too. A `fail-<what>` file in the device's folder makes
/// that call fail, and `meminfo.<n>` is the n-th dumpsys output in place of
/// `meminfo`.
///
/// `am send-trim-memory` is refused as the system refuses it for a process
/// still in the foreground, the number of times `trim-refusals` holds, or
/// every time with `fail-trim`. A trim it takes makes the app's tour test print
/// `PERF_TOUR pressure=critical`, unless `fail-pressure` is there. With
/// `critical-while-refused`, each refusal is followed by a critical level the
/// app hears from the system (a TRIM_MEMORY_RUNNING_CRITICAL), as a device
/// short of memory sends one.
///
/// The main log is in threadtime form, with each line's time, only when asked
/// for with `-v threadtime`. Asked for without, it comes in brief form, with no
/// time, as an older device's logcat prints it by default.
const _fakeAdb = r'''#!/usr/bin/env bash
set -u
dev=$FAKE_DEVICE
pkg=dev.akash.skystream.preview
printf '%s adb %s\n' "$(/usr/bin/perl -MTime::HiRes=time -e 'printf "%.3f", time')" "$*" >> "$dev/calls"
crlf() { awk '{ printf "%s\r\n", $0 }'; }
offline() { echo 'error: device offline' >&2; exit 1; }
[ "${1:-}" = -s ] || { echo 'fake adb: called without -s' >&2; exit 64; }
serial=$2
shift 2
# adb shell forwards stdin to the device, as the real one does when it is not a terminal.
[ "$1" != shell ] || cat > /dev/null
if [ "$*" = devices ]; then [ ! -e "$dev/fail-devices" ] || exit 1; cat "$dev/devices"; exit 0; fi
[ "$serial" = fake-1 ] || { echo "adb: device '$serial' not found" >&2; exit 1; }
case "$*" in
  'logcat -c') [ ! -e "$dev/fail-logcat-c" ] || exit 1 ;;
  'logcat -b events -c') [ ! -e "$dev/fail-events-c" ] || exit 1 ;;
  'logcat -d -v threadtime -s flutter') cat "$dev/flutter.log" 2> /dev/null || true ;;
  'logcat -d -b events') [ ! -e "$dev/fail-events-d" ] || offline; cat "$dev/events.log" ;;
  'logcat -d -v threadtime') [ ! -e "$dev/fail-main-d" ] || offline; cat "$dev/main.log" ;;
  'logcat -d')
    [ ! -e "$dev/fail-main-d" ] || offline
    # Bytes as they are: a full logcat can hold some that are not UTF-8.
    LC_ALL=C sed -E 's/^[0-9]{2}-[0-9]{2} [0-9:.]+ +([0-9]+) +[0-9]+ ([A-Z]) ([^:]*): /\2\/\3(\1): /' "$dev/main.log" ;;
  "shell pidof $pkg") [ -s "$dev/pid" ] || exit 1; crlf < "$dev/pid" ;;
  "shell dumpsys meminfo $pkg")
    n=$(($(cat "$dev/dumps" 2> /dev/null || echo 0) + 1))
    echo "$n" > "$dev/dumps"
    if [ ! -s "$dev/pid" ]; then echo "No process found for: $pkg" | crlf
    elif [ -e "$dev/meminfo.$n" ]; then crlf < "$dev/meminfo.$n"
    else crlf < "$dev/meminfo"; fi ;;
  'shell getprop ro.product.model') echo 'Fake "TV" 4K' | crlf ;;
  'shell getprop ro.build.version.sdk') crlf < "$dev/sdk" ;;
  'shell getprop ro.product.cpu.abi') echo arm64-v8a | crlf ;;
  'shell getprop ro.config.low_ram') echo true | crlf ;;
  'shell cat /proc/meminfo') printf 'MemTotal:        2030148 kB\nMemFree:          123456 kB\n' | crlf ;;
  "shell dumpsys activity exit-info $pkg")
    i=1
    while [ "$i" -le 45 ]; do printf 'exit-info line %d\t"quoted" \\ back\n' "$i"; i=$((i + 1)); done | crlf ;;
  "shell am send-trim-memory $pkg COMPLETE")
    refusals=$(cat "$dev/trim-refusals" 2> /dev/null || echo 0)
    if [ -e "$dev/fail-trim" ] || [ "$refusals" -gt 0 ]; then
      [ "$refusals" -le 0 ] || echo $((refusals - 1)) > "$dev/trim-refusals"
      [ ! -e "$dev/critical-while-refused" ] ||
        printf '11-06 10:00:58.%03d 12345 12367 I flutter : PERF_TOUR pressure=critical\n' "$refusals" \
          >> "$dev/flutter.log"
      { echo; echo "Exception occurred while executing 'send-trim-memory':"
        echo 'java.lang.IllegalArgumentException: Unable to set a background trim level on a foreground process'
        echo '	at com.android.server.am.ActivityManagerService.setProcessMemoryTrimLevel(ActivityManagerService.java:3176)'
      } | crlf
      exit 255
    fi
    [ -e "$dev/fail-pressure" ] ||
      echo '11-06 10:00:59.500 12345 12367 I flutter : PERF_TOUR pressure=critical' >> "$dev/flutter.log" ;;
  'shell input keyevent KEYCODE_HOME' | "shell am start -n $pkg/dev.akash.skystream.MainActivity") ;;
  "shell am force-stop $pkg") : > "$dev/pid" ;;
  *) echo "fake adb: unexpected call: $*" >&2; exit 65 ;;
esac
''';

/// The fake drive: plays `$FAKE_DEVICE/drive`, one action a line. `print` adds
/// a flutter line to logcat, `pid` restarts the app's process under another
/// pid, `gone` ends it, `hang` never ends by itself, and `stubborn` never ends
/// and carries on through TERM. `reader` starts a child that outlives the
/// drive, as `flutter drive --keep-app-running` leaves its device-log reader
/// (an adb logcat) running, and `deaf-reader` one that ignores TERM too.
/// `exit-noted` exits as `exit` does, and logs the time first. Its start and
/// every TERM it receives are logged with their times. It waits with
/// /bin/sleep, so that the rig's `sleep` logs only the script's waits.
const _fakeFlutter = r'''#!/usr/bin/env bash
set -u
dev=$FAKE_DEVICE
now() { /usr/bin/perl -MTime::HiRes=time -e 'printf "%.3f", time'; }
term() { printf '%s term\n' "$(now)" >> "$dev/calls"; }
printf '%s flutter %s\n' "$(now)" "$*" >> "$dev/calls"
echo $$ > "$dev/flutter_pid"
n=0
while IFS= read -r action; do
  case $action in
    'print '*)
      n=$((n + 1))
      at=$(now)
      printf '11-06 10:00:%02d.000 12345 12367 I flutter : %s\n' "$n" "${action#print }" >> "$dev/flutter.log"
      printf '%s print %s\n' "$at" "${action#print }" >> "$dev/calls" ;;
    'pid '*) printf '%s\n' "${action#pid }" > "$dev/pid"; printf '%s pid %s\n' "$(now)" "${action#pid }" >> "$dev/calls" ;;
    gone) : > "$dev/pid" ;;
    stubborn) trap term TERM; while :; do /bin/sleep 1 & wait $!; done ;;
    'sleep '*) /bin/sleep "${action#sleep }" ;;
    reader) /bin/sleep 300 > /dev/null 2>&1 & echo $! > "$dev/reader_pid" ;;
    deaf-reader) (trap '' TERM; exec /bin/sleep 300) > /dev/null 2>&1 & echo $! > "$dev/reader_pid" ;;
    'hang '*)
      trap 'term; kill $! 2> /dev/null; exit 143' TERM
      /bin/sleep "${action#hang }" & wait $!
      exit 0 ;;
    'exit '*) exit "${action#exit }" ;;
    'exit-noted '*) printf '%s exit\n' "$(now)" >> "$dev/calls"; exit "${action#exit-noted }" ;;
  esac
done < "$dev/drive"
''';

/// `sleep`, logged with its time and how long it was asked for, then waited for
/// in full by the real one.
const _loggedSleep = r'''#!/usr/bin/env bash
printf '%s sleep %s\n' "$(/usr/bin/perl -MTime::HiRes=time -e 'printf "%.3f", time')" "$*" >> "$FAKE_DEVICE/calls"
exec /bin/sleep "$@"
''';

/// A tool that is on PATH but fails.
const _failing = '#!/usr/bin/env bash\nexit 1\n';

/// `dart`, logged: the script's parser calls run the real one.
const _loggedDart = r'''#!/usr/bin/env bash
printf '%s dart %s\n' "$(/usr/bin/perl -MTime::HiRes=time -e 'printf "%.3f", time')" "$*" >> "$FAKE_DEVICE/calls"
exec "$REAL_DART" "$@"
''';

/// `dart` whose sample call fails outright, as a parser that crashed would.
const _brokenSample = r'''#!/usr/bin/env bash
[ "$2" != sample ] || { echo 'meminfo: cannot read the dumps: Permission denied' >&2; exit 2; }
exec "$REAL_DART" "$@"
''';

/// The bash the tests run the script with, by its full path, so that a run
/// whose PATH holds no bash still starts.
final _bash =
    (Process.runSync('bash', ['-c', 'command -v bash']).stdout as String)
        .trim();

/// The `dart` on PATH when the tests started.
final _realDart =
    (Process.runSync('bash', ['-c', 'command -v dart']).stdout as String)
        .trim();

const _devices =
    'List of devices attached\nfake-1\tdevice\nemulator-5556\tdevice\n\n';

/// The previous instance's force-stop by the drive and its death (pid 4321),
/// the tour's own start, and one low-memory event.
const _quietEvents =
    '''
--------- beginning of events
11-06 10:00:00.100  1234  1300 I am_kill : [0,4321,$_pkg,0,stop $_pkg due to from pid 777]
11-06 10:00:00.120  1234  1300 I am_proc_died: [0,4321,$_pkg,0,19]
11-06 10:00:05.104  1234  1300 I am_proc_start: [0,12345,10123,$_pkg,top-activity,{$_pkg/dev.akash.skystream.MainActivity}]
11-06 10:00:30.230  1234  1300 I am_low_memory: 3
''';

/// The main log of a tour whose first step line is at 10:00:01.000 and whose
/// done is at 10:00:05.000: the low-memory killer kills one process before the
/// tour, one during it and one after it.
const _pressureMain = '''
--------- beginning of main
11-06 10:00:00.500   219   219 I lowmemorykiller: Kill 'com.android.tv.settings' (1014), uid 1000, oom_score_adj 905 to free 9788kB rss, 52612kB swap; reason: device is low on swap
11-06 10:00:03.500   219   219 I lowmemorykiller: Kill 'com.google.android.youtube.tv' (2582), uid 10093, oom_score_adj 965 to free 8728kB rss, 76784kB swap; reason: device is low on swap
11-06 10:00:30.000   219   219 I lowmemorykiller: Kill 'com.google.android.tts' (2517), uid 10080, oom_score_adj 975 to free 7948kB rss, 51956kB swap; reason: device is low on swap
''';

/// One call the fakes logged: when, who (`adb`, `flutter`, `dart`, the drive's
/// `print` or a `term` the drive received), and its arguments.
typedef _Call = ({double at, String who, String args});

/// What a copy of the script needs beside it: lib.sh, and the parsers it runs.
const _copied = [
  _script,
  'tool/perf/lib.sh',
  'tool/perf/meminfo.dart',
  'tool/perf/src/meminfo.dart',
];

/// A fake device and drive for one run of the script.
///
/// With a [tree] or [links], the run is of a copy of the script, with what it
/// needs beside it, in a repository of the rig's own that holds those files
/// and links, each under its path from that repository's root.
class _Rig {
  _Rig({
    String devices = _devices,
    int sdk = 34,
    String meminfo = 'meminfo_api34.txt',
    String events = _quietEvents,
    String main = '--------- beginning of main\n',
    List<String> drive = const [],
    Map<String, String> outDir = const {},
    Set<String> failing = const {},
    Map<String, String> tools = const {},
    String pid = '12345',
    bool malformedMain = false,
    Map<int, String> meminfoAt = const {},
    int trimRefusals = 0,
    bool criticalWhileRefused = false,
    Map<String, String> tree = const {},
    Map<String, String> links = const {},
  }) : root = Directory.systemTemp.createTempSync('memory_tour_') {
    final repo = '${root.path}/repo';
    final copy = tree.isNotEmpty || links.isNotEmpty;
    script = copy ? '$repo/$_script' : _script;
    if (copy) {
      for (final path in _copied) {
        File('$repo/$path').parent.createSync(recursive: true);
        File(path).copySync('$repo/$path');
      }
      tree.forEach(
        (path, body) => File('$repo/$path')
          ..parent.createSync(recursive: true)
          ..writeAsStringSync(body),
      );
      links.forEach(
        (path, target) => Link('$repo/$path')
          ..parent.createSync(recursive: true)
          ..createSync(target),
      );
    }
    final bin = Directory('${root.path}/bin')..createSync();
    Directory('${root.path}/dev').createSync();
    Directory('${root.path}/tmp').createSync();
    for (final (name, body) in [
      ('adb', _fakeAdb),
      ('flutter', _fakeFlutter),
      ('dart', _loggedDart),
      ('sleep', _loggedSleep),
      ...tools.entries.map((e) => (e.key, e.value)),
    ]) {
      File('${bin.path}/$name').writeAsStringSync(body);
      Process.runSync('chmod', ['+x', '${bin.path}/$name']);
    }
    for (final (name, body) in [
      ('devices', devices),
      ('pid', pid.isEmpty ? '' : '$pid\n'),
      ('sdk', '$sdk\n'),
      ('meminfo', _fixture(meminfo)),
      ('events.log', events),
      ('main.log', main),
      ('drive', drive.map((a) => '$a\n').join()),
      ('calls', ''),
      ('trim-refusals', '$trimRefusals\n'),
    ]) {
      File('${root.path}/dev/$name').writeAsStringSync(body);
    }
    meminfoAt.forEach(
      (n, fixture) =>
          File('${root.path}/dev/meminfo.$n')
              .writeAsStringSync(_fixture(fixture)),
    );
    if (malformedMain) {
      // A full logcat can hold bytes that are not UTF-8.
      File('${root.path}/dev/main.log')
          .writeAsBytesSync([0xff, 0xfe, 10], mode: FileMode.append);
    }
    for (final what in failing) {
      File('${root.path}/dev/fail-$what').createSync();
    }
    if (criticalWhileRefused) {
      File('${root.path}/dev/critical-while-refused').createSync();
    }
    if (outDir.isNotEmpty) {
      Directory(dir).createSync();
      outDir.forEach((n, body) => File('$dir/$n').writeAsStringSync(body));
    }
  }

  final Directory root;

  /// The script the run starts: the repository's own, or the rig's copy.
  late final String script;

  String get dir => '${root.path}/perf';
  String get out => '$dir/memory_tour.json';

  /// Runs the script with [args], giving it [stdin], a SIGTERM at each of
  /// [signals], a SIGTERM as each [signalOn] text appears in turn, and stops
  /// it if it has not ended within [timeout]. After the
  /// tests, once the run has ended, a drive left running is killed and the rig
  /// deleted.
  /// [path] replaces the PATH the script gets.
  Future<_Tour> run(
    List<String> args, {
    String stdin = '',
    Map<String, String> env = const {},
    List<Duration> signals = const [],
    List<String> signalOn = const [],
    Duration timeout = const Duration(seconds: 120),
    String? path,
  }) {
    final tour = _run(args, stdin, env, signals, signalOn, timeout, path);
    addTearDown(() async {
      await tour;
      _killDrive();
      root.deleteSync(recursive: true);
    });
    return tour;
  }

  Future<_Tour> _run(
    List<String> args,
    String stdin,
    Map<String, String> env,
    List<Duration> signals,
    List<String> signalOn,
    Duration timeout,
    String? path,
  ) async {
    final startedMs = DateTime.now().millisecondsSinceEpoch;
    final watch = Stopwatch()..start();
    final process = await Process.start(
      _bash,
      [script, ...args],
      environment: {
        'PATH': path ?? '${root.path}/bin:${Platform.environment['PATH']}',
        'FAKE_DEVICE': '${root.path}/dev',
        'REAL_DART': _realDart,
        'TMPDIR': '${root.path}/tmp',
        'PERF_RUN_STARTED_MS': '',
        'MEMORY_TOUR_DONE_GRACE_S': '',
        'PERF_KILL_GRACE_S': '',
        ...env,
      },
    );
    final out = StringBuffer();
    final err = StringBuffer();
    final outDone = process.stdout.transform(utf8.decoder).forEach(out.write);
    final errDone = process.stderr.transform(utf8.decoder).forEach(err.write);
    final timers = [
      for (final at in signals)
        Timer(at, () => process.kill(ProcessSignal.sigterm)),
    ];
    // Each [signalOn] text gets a SIGTERM when it first appears, after the
    // previous signal, in the script's stdout, its stderr or the fake drive's
    // log, each with its own offset. A first TERM that reaches the drive
    // before its `trap` is set leaves no `term` line, so a second text waiting
    // on it never appears and the run ends at its timeout (a small window).
    // [signalled] counts the SIGTERMs sent this way that were delivered (the
    // script was still running), so a test can tell that each of its texts
    // got its signal: a tour caught in that window fails such a test rather
    // than passing on its first signal alone.
    var ended = false;
    var signalled = 0;
    if (signalOn.isNotEmpty) {
      unawaited(() async {
        final calls = File('${root.path}/dev/calls');
        var outFrom = 0;
        var errFrom = 0;
        var callsFrom = 0;
        for (final text in signalOn) {
          while (!ended) {
            final o = '$out';
            final e = '$err';
            final c = calls.existsSync() ? calls.readAsStringSync() : '';
            if (o.indexOf(text, outFrom) >= 0 ||
                e.indexOf(text, errFrom) >= 0 ||
                c.indexOf(text, callsFrom) >= 0) {
              outFrom = o.length;
              errFrom = e.length;
              callsFrom = c.length;
              if (process.kill(ProcessSignal.sigterm)) signalled++;
              break;
            }
            await Future<void>.delayed(const Duration(milliseconds: 50));
          }
          if (ended) return;
        }
      }());
    }
    // A script that ended before reading its stdin leaves a broken pipe.
    unawaited(process.stdin.done.then<void>((_) {}, onError: (Object _) {}));
    try {
      process.stdin.write(stdin);
      await process.stdin.close();
    } on SocketException {
      // The script has ended; its exit code says how.
    }
    var timedOut = false;
    final code = await process.exitCode.timeout(
      timeout,
      onTimeout: () {
        timedOut = true;
        // Its traps stop the drive and the app; KILL if they have not in 15 s.
        process.kill(ProcessSignal.sigterm);
        return process.exitCode.timeout(
          const Duration(seconds: 15),
          onTimeout: () {
            process.kill(ProcessSignal.sigkill);
            return process.exitCode;
          },
        );
      },
    );
    ended = true;
    for (final timer in timers) {
      timer.cancel();
    }
    final took = watch.elapsed;
    // Taken as the script ends: a drive it left running holds its stdout and
    // stderr open, and could end by itself before they close. For the same
    // reason their end is awaited only briefly.
    final driveAlive = _driveAlive();
    // A reader the script ended may wait a moment to be reaped, and a process
    // that is not yet reaped still answers kill -0.
    var readerAlive = _readerAlive();
    for (var i = 0; readerAlive && i < 30; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 100));
      readerAlive = _readerAlive();
    }
    await Future.wait([outDone, errDone])
        .timeout(const Duration(seconds: 5), onTimeout: () => <void>[]);
    return _Tour(
      this,
      code,
      '$out',
      timedOut
          ? '$err\n(not ended within ${timeout.inSeconds} s, so the test '
                'stopped it)'
          : '$err',
      took,
      startedMs,
      driveAlive,
      readerAlive,
      signalled,
    );
  }

  String? _pidIn(String name) {
    final file = File('${root.path}/dev/$name');
    return file.existsSync() ? file.readAsStringSync().trim() : null;
  }

  String? get _drivePid => _pidIn('flutter_pid');

  bool _alive(String? pid) =>
      pid != null && Process.runSync('kill', ['-0', pid]).exitCode == 0;

  /// Whether the drive's process is running.
  bool _driveAlive() => _alive(_drivePid);

  /// Whether the child that the drive's `reader` or `deaf-reader` started is
  /// running.
  bool _readerAlive() => _alive(_pidIn('reader_pid'));

  /// Kills a drive the script left running, and its children first, and a
  /// reader it left.
  void _killDrive() {
    if (_drivePid case final pid? when _driveAlive()) {
      Process.runSync('pkill', ['-KILL', '-P', pid]);
      Process.runSync('kill', ['-KILL', pid]);
    }
    if (_readerAlive()) {
      Process.runSync('kill', ['-KILL', _pidIn('reader_pid')!]);
    }
  }
}

/// One finished run.
class _Tour {
  _Tour(
    this.rig,
    this.exitCode,
    this.stdout,
    this.stderr,
    this.took,
    this.startedMs,
    this.driveAlive,
    this.readerAlive,
    this.signalledOn,
  );

  final _Rig rig;
  final int exitCode;
  final String stdout;
  final String stderr;
  final Duration took;
  final int startedMs;

  /// Whether the drive was still running when the script ended.
  final bool driveAlive;

  /// Whether the child that the drive's `reader` or `deaf-reader` started was
  /// still running once the script had ended.
  final bool readerAlive;

  /// How many SIGTERMs the run's `signalOn` texts sent the script and were
  /// delivered: one for each text that appeared in turn while it ran.
  final int signalledOn;

  Map<String, Object?> get json =>
      jsonDecode(File(rig.out).readAsStringSync()) as Map<String, Object?>;

  List<String> get stepNames => [
    for (final step in json['steps']! as List<Object?>)
      (step! as Map<String, Object?>)['name']! as String,
  ];

  List<_Call> get calls => [
    for (final line in File('${rig.root.path}/dev/calls').readAsLinesSync())
      if (RegExp(r'^(\S+) (\S+) ?(.*)$').firstMatch(line) case final m?)
        (at: double.parse(m[1]!), who: m[2]!, args: m[3]!),
  ];

  List<String> get adbCalls => [
    for (final c in calls)
      if (c.who == 'adb') c.args,
  ];

  /// Seconds from the drive's start to the first TERM it received, or null
  /// when it never received one.
  double? get termGap => termAfter('flutter');

  /// Seconds from the first call by [who] (the drive's `flutter` start, or its
  /// `pid` change) to the first TERM the drive received, or null when either
  /// is missing.
  double? termAfter(String who) {
    final c = calls;
    final start = c.where((x) => x.who == who).firstOrNull;
    final term = c.where((x) => x.who == 'term').firstOrNull;
    return start == null || term == null ? null : term.at - start.at;
  }

  /// The index in [calls] of the [nth] call that, written as `who args`, ends
  /// with [suffix].
  int indexOf(String suffix, {int nth = 1}) {
    var seen = 0;
    for (final (i, c) in calls.indexed) {
      if ('${c.who} ${c.args}'.endsWith(suffix) && ++seen == nth) return i;
    }
    fail('no call #$nth ending with "$suffix" in:\n${calls.join('\n')}');
  }

  /// What the script left in its TMPDIR.
  List<String> get leftovers => [
    for (final f in Directory('${rig.root.path}/tmp').listSync()) f.path,
  ];

  String get why => 'exit $exitCode\nstderr:\n$stderr';
}

/// Fails unless the drive received TERM within [bound] seconds of its start.
void _expectTermWithin(
  _Tour t,
  double bound,
  String why, {
  String from = 'flutter',
}) {
  final gap = t.termAfter(from);
  expect(gap, isNotNull, reason: 'the drive was never sent TERM\n${t.why}');
  expect(
    gap,
    lessThan(bound),
    reason:
        'the drive received TERM ${gap!.toStringAsFixed(2)} s after its '
        '$from call; $why',
  );
}

const _tourDrive = [
  'sleep 1',
  'print PERF_TOUR step=home',
  'print PERF_TOUR step=player budget=no',
  'print PERF_TOUR step=background action=background',
  'print PERF_TOUR step=home',
  'print PERF_TOUR done',
  'exit 0',
];

/// A drive that prints one step and done, then ends.
const _shortDrive = [
  'sleep 1',
  'print PERF_TOUR step=home',
  'print PERF_TOUR done',
  'exit 0',
];

/// A memory suite other than the tour, which a `--target` test writes into its
/// own copy of the scripts: plan 3B's two come with Task 3B-12b.
const _probeSuite = 'integration_test/perf/memory_probe_test.dart';

/// A memory suite's drive: three steps, each outside the spec's tour, then
/// budget=done and done, the tour's protocol (plan 3B, Task 3B-12b).
const _suiteDrive = [
  'sleep 1',
  'print PERF_TOUR step=bare budget=no',
  'print PERF_TOUR step=art budget=no',
  'print PERF_TOUR step=freed budget=no',
  'print PERF_TOUR budget=done',
  'print PERF_TOUR done',
  'exit 0',
];

/// `--target` with `--manual`, in either order.
const _targetWithManual = [
  [
    '--serial',
    'fake-1',
    '--manual',
    '--target',
    'integration_test/perf/memory_tour_test.dart',
  ],
  [
    '--serial',
    'fake-1',
    '--target',
    'integration_test/perf/memory_tour_test.dart',
    '--manual',
  ],
];

/// One thing `--target` may not name: the case, the rig's copy of the
/// repository (its files and links, both empty for a run of the script in
/// place), the arguments after `--serial fake-1`, and what the script says.
typedef _BadTarget = ({
  String name,
  Map<String, String> tree,
  Map<String, String> links,
  List<String> args,
  String says,
});

/// What a standalone tour leaves in build/perf/: its run.json, its result and a
/// raw dump, under their paths from the repository's root.
const _tourResult = {
  'build/perf/run.json': '{"startedAtMs": 1}\n',
  'build/perf/memory_tour.json': '{"peakPssKb": 1}\n',
  'build/perf/meminfo-home.txt': "the tour's dump\n",
};

/// A file that a path climbing out of integration_test/perf can reach.
const _elsewhere = {
  'integration_test/device/tv_density_test.dart': 'void main() {}\n',
};

/// What `--target` may not name, each refused before any device call.
final List<_BadTarget> _badTargets = [
  (
    name: 'a suite that is not a memory suite',
    tree: const {},
    links: const {},
    args: ['--target', 'integration_test/perf/kit_idle_test.dart'],
    says: 'from the repository root, not integration_test/perf/kit_idle_test',
  ),
  (
    name: 'a memory suite that is not there',
    tree: const {},
    links: const {},
    args: ['--target', 'integration_test/perf/memory_gone_test.dart'],
    says:
        'names a memory suite that is not there: '
        'integration_test/perf/memory_gone_test.dart',
  ),
  (
    name: 'a memory suite by its absolute path',
    tree: const {},
    links: const {},
    args: [
      '--target',
      '${Directory.current.path}/integration_test/perf/memory_tour_test.dart',
    ],
    says: 'from the repository root, not ${Directory.current.path}/',
  ),
  (
    // A path that matches integration_test/perf/memory_*_test.dart when `*`
    // can hold a slash, as it can in a `case` pattern.
    name: 'a path that climbs out of integration_test/perf',
    tree: {..._elsewhere, 'integration_test/perf/memory_x/keep.txt': ''},
    links: const {},
    args: [
      '--target',
      'integration_test/perf/memory_x/../../device/tv_density_test.dart',
    ],
    says: 'not integration_test/perf/memory_x/../../device/tv_density_test',
  ),
  (
    // A memory suite's name, in a folder that is not integration_test/perf/.
    name: 'a memory suite outside integration_test/perf',
    tree: const {
      'integration_test/device/memory_x_test.dart': 'void main() {}\n',
    },
    links: const {},
    args: ['--target', 'integration_test/device/memory_x_test.dart'],
    says: 'from the repository root, not integration_test/device/memory_x_test',
  ),
  (
    name: 'a link to a file elsewhere',
    tree: _elsewhere,
    links: const {
      'integration_test/perf/memory_link_test.dart':
          '../device/tv_density_test.dart',
    },
    args: ['--target', 'integration_test/perf/memory_link_test.dart'],
    says:
        "names a link, not a suite's own file: "
        'integration_test/perf/memory_link_test.dart',
  ),
  (
    name: 'no file at all',
    tree: const {},
    links: const {},
    args: ['--target'],
    says: '--target needs a value',
  ),
];

/// Command lines and environments the script refuses, each with what it says.
const _usageErrors = [
  (
    'no serial',
    <String>[],
    'name the device with --serial',
    <String, String>{},
  ),
  (
    'serial without a value',
    ['--serial'],
    '--serial needs a value',
    <String, String>{},
  ),
  (
    'zero deadline',
    ['--serial', 'fake-1', '--deadline-s', '0'],
    '--deadline-s needs a whole number of seconds above 0, not 0',
    <String, String>{},
  ),
  (
    'word deadline',
    ['--serial', 'fake-1', '--deadline-s', 'soon'],
    '--deadline-s needs a whole number of seconds above 0, not soon',
    <String, String>{},
  ),
  (
    'deadline with --manual',
    ['--serial', 'fake-1', '--manual', '--deadline-s', '60'],
    '--deadline-s has no meaning with --manual',
    <String, String>{},
  ),
  (
    'word kill grace',
    ['--serial', 'fake-1'],
    'PERF_KILL_GRACE_S needs a whole number of seconds above 0, not soon',
    {'PERF_KILL_GRACE_S': 'soon'},
  ),
  (
    'zero kill grace',
    ['--serial', 'fake-1'],
    'PERF_KILL_GRACE_S needs a whole number of seconds above 0, not 0',
    {'PERF_KILL_GRACE_S': '0'},
  ),
  (
    'word grace',
    ['--serial', 'fake-1'],
    'MEMORY_TOUR_DONE_GRACE_S needs a whole number of seconds above 0, not '
        'soon',
    {'MEMORY_TOUR_DONE_GRACE_S': 'soon'},
  ),
  (
    'bad package',
    ['--serial', 'fake-1', '--package', 'not a package'],
    'not a package name: not a package',
    <String, String>{},
  ),
  (
    'unknown option',
    ['--serial', 'fake-1', '--fast'],
    'unknown argument: --fast',
    <String, String>{},
  ),
  (
    'step list without --manual',
    ['--serial', 'fake-1', '--steps', 'home'],
    '--steps names the steps that --manual asks for, so it needs --manual',
    <String, String>{},
  ),
  (
    'bad step name',
    ['--serial', 'fake-1', '--manual', '--steps', 'home ti/tle'],
    'not a step name: ti/tle',
    <String, String>{},
  ),
  (
    'empty step list',
    ['--serial', 'fake-1', '--manual', '--steps', ''],
    '--steps needs at least one step name',
    <String, String>{},
  ),
  (
    'blank step list',
    ['--serial', 'fake-1', '--manual', '--steps', ' \t '],
    '--steps needs at least one step name',
    <String, String>{},
  ),
  (
    'step list that is an option',
    ['--serial', 'fake-1', '--manual', '--steps', '--out', 'x'],
    '--steps needs its step names in one argument, and --out is an option',
    <String, String>{},
  ),
  (
    'step name that reads as an option',
    ['--serial', 'fake-1', '--manual', '--steps', 'home --out'],
    'not a step name: --out, which reads as an option',
    <String, String>{},
  ),
];

/// Phase 1's tour, which `--steps` names at 1J-8: the five tabs, then Home
/// again.
const _phase1Steps = [
  'home',
  'search',
  'explore',
  'library',
  'settings',
  'home',
];

/// A suite's result, as run_android.sh leaves one beside the tour's file.
const _idleKitResult = '{"name": "idle_kit", "metrics": {"requests_5s": 0}}\n';

/// The steps the operator was asked for, in order.
List<String?> _prompts(String stderr) =>
    RegExp(r'Now open (\S+), then press Enter')
        .allMatches(stderr)
        .map((m) => m[1])
        .toList();

const _manualSteps = [
  'home',
  'search',
  'explore',
  'library',
  'settings',
  'title-1',
  'title-2',
  'title-3',
  'title-4',
  'title-5',
  'search-results',
];

void main() {
  final tours = <String, Future<_Tour>>{};
  late final _Rig completeRig;
  setUpAll(() {
    completeRig = _Rig(
      drive: _tourDrive,
      malformedMain: true,
      // The largest sample is the player's, a step outside the spec's tour, so
      // it stays out of the peak.
      meminfoAt: {2: 'meminfo_api28.txt'},
      // The drive's first step line is at 10:00:01.000 and done at 10:00:05.000.
      main: _pressureMain,
      // What an earlier tour leaves, a write it never finished included.
      outDir: {
        'run.json': '{"startedAtMs": 1}\n',
        'memory_tour.json': '{"peakPssKb": 1}\n',
        'memory_tour.json.partial': '{"peak',
        'meminfo-devpage.txt': 'an earlier run\n',
      },
    );
    tours['complete'] = completeRig.run([
      '--serial',
      'fake-1',
      '--out',
      completeRig.out,
    ]);
    final [events, main] = _fixture('lmk_logcat.txt')
        .split(RegExp('(?=--------- beginning of main)'));
    final kills = _Rig(
      sdk: 28,
      meminfo: 'meminfo_api28.txt',
      events: events,
      main: main,
      drive: _shortDrive,
    );
    tours['kills'] = kills.run(['--serial', 'fake-1', '--out', kills.out]);
    final lost = _Rig(
      // The app's process restarts after the first step's sample, before the
      // second step.
      drive: [
        'sleep 1',
        'print PERF_TOUR step=home',
        'sleep 4',
        'pid 23456',
        'print PERF_TOUR step=search',
        'hang 60',
      ],
    );
    tours['lost'] = lost.run(['--serial', 'fake-1', '--out', lost.out]);
    // run_android.sh's folder: its run.json, and a suite's result beside it.
    final ended = _Rig(
      drive: ['exit 3'],
      outDir: {
        'run.json': '{"startedAtMs": 1700000000000}\n',
        'memory_tour.json': '{"peakPssKb": 1}\n',
        'idle_kit.perf.json': _idleKitResult,
      },
    );
    tours['ended'] = ended.run(
      ['--serial', 'fake-1', '--out', ended.out],
      env: {'PERF_RUN_STARTED_MS': '1700000000000'},
    );
    // The drive and the child it started both ignore TERM.
    final deadline = _Rig(
      drive: [
        'sleep 1',
        'deaf-reader',
        'print PERF_TOUR step=home',
        'stubborn',
      ],
    );
    tours['deadline'] = deadline.run([
      '--serial',
      'fake-1',
      '--out',
      deadline.out,
      '--deadline-s',
      '4',
    ]);
    // The process goes after the last sample, before done.
    final vanished = _Rig(
      drive: [
        'sleep 1',
        'print PERF_TOUR step=home',
        'sleep 4',
        'gone',
        'print PERF_TOUR done',
        'exit 0',
      ],
    );
    tours['vanished'] = vanished.run([
      '--serial',
      'fake-1',
      '--out',
      vanished.out,
    ]);
    final nopid = _Rig(
      pid: '',
      drive: ['sleep 1', 'print PERF_TOUR step=home', 'hang 60'],
    );
    tours['nopid'] = nopid.run(['--serial', 'fake-1', '--out', nopid.out]);
    final interrupted = _Rig(
      drive: ['sleep 1', 'reader', 'print PERF_TOUR step=home', 'hang 60'],
    );
    // The drive ends by itself, and leaves its reader running.
    final leftover = _Rig(
      drive: [
        'sleep 1',
        'reader',
        'print PERF_TOUR step=home',
        'print PERF_TOUR done',
        'exit 0',
      ],
    );
    tours['leftover'] = leftover.run([
      '--serial',
      'fake-1',
      '--out',
      leftover.out,
    ]);
    // The same, with a reader that ignores TERM, and a grace of 1 s.
    final deaf = _Rig(
      drive: [
        'sleep 1',
        'deaf-reader',
        'print PERF_TOUR step=home',
        'print PERF_TOUR done',
        'exit-noted 0',
      ],
    );
    tours['deaf leftover'] = deaf.run(
      ['--serial', 'fake-1', '--out', deaf.out],
      env: {'PERF_KILL_GRACE_S': '1'},
    );
    // No perl on PATH: only the fakes, and what the script needs before it
    // looks for perl.
    final noPerl = _Rig(drive: _shortDrive);
    final tools = Directory('${noPerl.root.path}/noperl')..createSync();
    for (final tool in ['dirname', 'bash']) {
      Link('${tools.path}/$tool').createSync(
        (Process.runSync('bash', ['-c', 'command -v $tool']).stdout as String)
            .trim(),
      );
    }
    tours['no perl'] = noPerl.run([
      '--serial',
      'fake-1',
      '--out',
      noPerl.out,
    ], path: '${noPerl.root.path}/bin:${tools.path}');
    tours['interrupted'] = interrupted.run(
      ['--serial', 'fake-1', '--out', interrupted.out],
      signalOn: const ['print PERF_TOUR step=home'],
    );
    // A second TERM lands while the cleanup waits out a drive that ignores
    // the first.
    final twice = _Rig(
      drive: ['sleep 1', 'print PERF_TOUR step=home', 'stubborn'],
    );
    tours['signalled twice'] = twice.run(
      ['--serial', 'fake-1', '--out', twice.out],
      // The drive's own log: its print of the home step, then the TERM it
      // logs on receiving the first signal, when the cleanup is waiting.
      signalOn: const ['print PERF_TOUR step=home', ' term'],
    );
    final hung = _Rig(
      drive: [
        'sleep 1',
        'print PERF_TOUR step=home',
        'print PERF_TOUR done',
        'hang 60',
      ],
    );
    tours['hung'] = hung.run(
      ['--serial', 'fake-1', '--out', hung.out, '--deadline-s', '5'],
      env: {'MEMORY_TOUR_DONE_GRACE_S': '3'},
    );
    // done comes about 5 s before the deadline, and the drive ends 8 s after
    // done, 3 s past the deadline: only the least grace lets it end. A 10 s
    // deadline fires 9 to 10 s after the drive starts (Bash's SECONDS counts
    // whole seconds), so done comes 4 s before it can, and the 8 s leave the
    // script's reads after done room under load (Ruling 2K-58).
    final lateDone = _Rig(
      drive: [
        'sleep 1',
        'print PERF_TOUR step=home',
        'sleep 4',
        'print PERF_TOUR done',
        'sleep 8',
        'exit 0',
      ],
    );
    tours['late done'] = lateDone.run([
      '--serial',
      'fake-1',
      '--out',
      lateDone.out,
      '--deadline-s',
      '10',
    ]);
    // done comes early, and the drive ends 10 s after it: after the 2 s grace,
    // well before the deadline. The grace is given only while the drive is
    // up, and the 10 s leave the home sample and the reads after done room
    // under load (Rulings 2K-58 and 2K-59).
    final earlyDone = _Rig(
      drive: [
        'sleep 1',
        'print PERF_TOUR step=home',
        'print PERF_TOUR done',
        'sleep 10',
        'exit 0',
      ],
    );
    tours['early done'] = earlyDone.run(
      ['--serial', 'fake-1', '--out', earlyDone.out, '--deadline-s', '30'],
      env: {'MEMORY_TOUR_DONE_GRACE_S': '2'},
    );
    // The same drive with no --deadline-s: the default deadline gives the
    // drive the rest of it after done.
    final defaultDeadline = _Rig(
      drive: [
        'sleep 1',
        'print PERF_TOUR step=home',
        'print PERF_TOUR done',
        'sleep 10',
        'exit 0',
      ],
    );
    tours['default deadline'] = defaultDeadline.run([
      '--serial',
      'fake-1',
      '--out',
      defaultDeadline.out,
    ]);
    final failed = _Rig(
      drive: [
        'sleep 1',
        'print PERF_TOUR step=home',
        'print PERF_TOUR done',
        'exit 1',
      ],
    );
    tours['failed'] = failed.run(['--serial', 'fake-1', '--out', failed.out]);
    // The drive ends after budget=done, before done, as an uncaught async
    // error raised in a step after the budgeted ones ends the test at once
    // (Ruling 2J-61). The developer page's sample, outside the spec's tour, is
    // the run's largest. Every sample can be read, so only the unfinished tour
    // can fail it (Ruling 2K-47, M3).
    final afterBudget = _Rig(
      drive: [
        'sleep 1',
        'print PERF_TOUR step=home',
        'print PERF_TOUR step=search',
        'print PERF_TOUR step=home',
        'print PERF_TOUR budget=done',
        'print PERF_TOUR step=devpage budget=no',
        'print PERF_TOUR step=extensions budget=no',
        'exit 1',
      ],
      meminfoAt: {4: 'meminfo_api28.txt'},
    );
    tours['ends after budget=done'] = afterBudget.run([
      '--serial',
      'fake-1',
      '--out',
      afterBudget.out,
    ]);
    // The drive ends during the spec's tour, before budget=done.
    final beforeBudget = _Rig(
      drive: [
        'sleep 1',
        'print PERF_TOUR step=home',
        'print PERF_TOUR step=search',
        'exit 1',
      ],
    );
    tours['ends before budget=done'] = beforeBudget.run([
      '--serial',
      'fake-1',
      '--out',
      beforeBudget.out,
    ]);
    // The same end after budget=done, with a budgeted sample that cannot be
    // read: search's.
    final unreadBudget = _Rig(
      drive: [
        'sleep 1',
        'print PERF_TOUR step=home',
        'print PERF_TOUR step=search',
        'print PERF_TOUR budget=done',
        'exit 1',
      ],
      meminfoAt: {2: 'lmk_logcat.txt'},
    );
    tours['budget=done, a budgeted sample unread'] = unreadBudget.run([
      '--serial',
      'fake-1',
      '--out',
      unreadBudget.out,
    ]);
    // A complete tour whose sample outside the spec's tour, the developer
    // page's after budget=done, cannot be read (Ruling 2K-47, M3).
    final unreadOutside = _Rig(
      drive: [
        'sleep 1',
        'print PERF_TOUR step=home',
        'print PERF_TOUR step=search',
        'print PERF_TOUR budget=done',
        'print PERF_TOUR step=devpage budget=no',
        'print PERF_TOUR done',
        'exit 0',
      ],
      meminfoAt: {3: 'lmk_logcat.txt'},
    );
    tours['budget=done, a sample outside the tour unread'] = unreadOutside.run([
      '--serial',
      'fake-1',
      '--out',
      unreadOutside.out,
    ]);
    // After budget=done the app's process dies and comes back, and the new one
    // runs the tour test from the top: it prints a Home line again, which the
    // script reads before it sees the drive end (Ruling 2K-47, M1). The
    // restarted process's sample is the run's largest.
    final restarted = _Rig(
      drive: [
        'sleep 1',
        'print PERF_TOUR step=home',
        'print PERF_TOUR budget=done',
        'print PERF_TOUR step=devpage budget=no',
        'sleep 10',
        'pid 99999',
        'print PERF_TOUR step=home',
        'hang 60',
      ],
      meminfoAt: {3: 'meminfo_api28.txt'},
    );
    tours['restarted after budget=done'] = restarted.run([
      '--serial',
      'fake-1',
      '--out',
      restarted.out,
    ]);
    for (final (name, failing) in [
      ('no events', {'events-d'}),
      ('no main', {'main-d'}),
    ]) {
      final rig = _Rig(drive: _shortDrive, failing: failing);
      tours[name] = rig.run(['--serial', 'fake-1', '--out', rig.out]);
    }
    final early = _Rig();
    tours['early'] = early.run([
      '--serial',
      'fake-1',
      '--manual',
      '--out',
      early.out,
    ], stdin: '\n\n');
    final manual = _Rig();
    tours['manual'] = manual.run([
      '--serial',
      'fake-1',
      '--manual',
      '--out',
      manual.out,
    ], stdin: '\n' * _manualSteps.length);
    final manualSteps = _Rig();
    tours['manual steps'] = manualSteps.run([
      '--serial',
      'fake-1',
      '--manual',
      '--steps',
      _phase1Steps.join(' '),
      '--out',
      manualSteps.out,
    ], stdin: '\n' * _phase1Steps.length);
    // A tour run alone, into a folder that holds a suite's result: the README's
    // build/perf after run_android.sh.
    final foreign = _Rig(
      drive: _tourDrive,
      outDir: {
        'run.json': '{"startedAtMs": 1}\n',
        'idle_kit.perf.json': _idleKitResult,
      },
    );
    tours['foreign out'] = foreign.run([
      '--serial',
      'fake-1',
      '--manual',
      '--out',
      foreign.out,
    ], stdin: '\n' * _manualSteps.length);
    for (final (name, serial, devices) in [
      (
        'twice',
        'fake-1',
        'List of devices attached\nfake-1\tdevice\nfake-1\tdevice\n',
      ),
      ('absent', 'fake-1', 'List of devices attached\nemulator-5554\tdevice\n'),
      ('unready', 'fake-1', 'List of devices attached\nfake-1\tunauthorized\n'),
      // awk compares two numbers as numbers, so 0123456789 would match.
      (
        'all digits',
        '0123456789',
        'List of devices attached\n123456789\tdevice\n',
      ),
    ]) {
      final rig = _Rig(devices: devices, drive: _tourDrive);
      tours[name] = rig.run(['--serial', serial, '--out', rig.out]);
    }
    for (final (name, args, _, env) in _usageErrors) {
      final rig = _Rig(drive: _tourDrive);
      tours[name] = rig.run([...args, '--out', rig.out], env: env);
    }
    for (final (name, rig) in [
      ('adb fails', _Rig(drive: _tourDrive, failing: {'devices'})),
      ('no clear', _Rig(drive: _tourDrive, failing: {'logcat-c'})),
      (
        'no clock',
        _Rig(drive: _tourDrive, tools: {'python3': _failing, 'perl': _failing}),
      ),
    ]) {
      tours[name] = rig.run(['--serial', 'fake-1', '--out', rig.out]);
    }
    for (final (name, rig) in [
      // Refused three times, as for an app still in front after Home.
      ('trim refused', _Rig(drive: _tourDrive, trimRefusals: 3)),
      ('trim never taken', _Rig(drive: _tourDrive, failing: {'trim'})),
      ('no pressure', _Rig(drive: _tourDrive, failing: {'pressure'})),
      // A critical level the system sends while the trim is refused, and none
      // after the trim is taken.
      (
        'critical while refused',
        _Rig(
          drive: _tourDrive,
          trimRefusals: 2,
          criticalWhileRefused: true,
          failing: {'pressure'},
        ),
      ),
      // Every step is outside the spec's tour.
      (
        'all unbudgeted',
        _Rig(
          drive: [
            'sleep 1',
            'print PERF_TOUR step=devpage budget=no',
            'print PERF_TOUR step=player budget=no',
            'print PERF_TOUR done',
            'exit 0',
          ],
        ),
      ),
      // A step line with a field after `budget=no`, as the drive's
      // play-template line carries `v2js=` (Ruling 2I-25), and the run's
      // largest sample: the peak, were the step counted.
      (
        'field after budget=no',
        _Rig(
          drive: [
            'sleep 1',
            'print PERF_TOUR step=home',
            'print PERF_TOUR step=play-template budget=no v2js=gone',
            'print PERF_TOUR done',
            'exit 0',
          ],
          meminfoAt: {2: 'meminfo_api28.txt'},
        ),
      ),
      // Home's step lines carry a field the script doesn't know. The second
      // Home's sample is the run's largest, so it is the peak only while the
      // step keeps its budget.
      (
        'unknown field',
        _Rig(
          drive: [
            'sleep 1',
            'print PERF_TOUR step=home visit=first',
            'print PERF_TOUR step=search',
            'print PERF_TOUR step=home visit=second',
            'print PERF_TOUR budget=done',
            'print PERF_TOUR step=devpage budget=no',
            'print PERF_TOUR done',
            'exit 0',
          ],
          meminfoAt: {3: 'meminfo_api28.txt'},
        ),
      ),
      // The app reports a critical level of its own during the tabs, and none
      // after the trim.
      (
        'stale pressure',
        _Rig(
          drive: [
            'sleep 1',
            'print PERF_TOUR step=home',
            'print PERF_TOUR pressure=critical',
            'print PERF_TOUR step=background action=background',
            'print PERF_TOUR done',
            'exit 0',
          ],
          failing: {'pressure'},
        ),
      ),
    ]) {
      tours[name] = rig.run(['--serial', 'fake-1', '--out', rig.out]);
    }
    final parserFails = _Rig(
      drive: _shortDrive,
      tools: {'dart': _brokenSample},
    );
    tours['parser fails'] = parserFails.run([
      '--serial',
      'fake-1',
      '--out',
      parserFails.out,
    ]);
    final unreadable = _Rig(
      meminfo: 'lmk_logcat.txt',
      failing: {'events-c'},
      drive: _shortDrive,
    );
    tours['unreadable'] = unreadable.run([
      '--serial',
      'fake-1',
      '--out',
      unreadable.out,
    ]);
    // Another memory suite, in a copy of the scripts; its second sample is
    // the largest.
    final target = _Rig(
      tree: {_probeSuite: 'void main() {}\n'},
      drive: _suiteDrive,
      meminfoAt: {2: 'meminfo_api28.txt'},
    );
    tours['target'] = target.run([
      '--serial',
      'fake-1',
      '--target',
      _probeSuite,
      '--out',
      target.out,
    ]);
    for (final (i, args) in _targetWithManual.indexed) {
      final rig = _Rig(drive: _tourDrive);
      tours['target with --manual $i'] = rig.run([
        ...args,
        '--out',
        rig.out,
      ], stdin: '\n' * _manualSteps.length);
    }
    // --target with no --out, in a copy of the scripts, whose build/perf/ is
    // the rig's: first an empty one, then one that holds a tour's result.
    final targetDefault = _Rig(
      tree: {_probeSuite: 'void main() {}\n'},
      drive: _suiteDrive,
    );
    tours['target, no --out'] = targetDefault.run([
      '--serial',
      'fake-1',
      '--target',
      _probeSuite,
    ]);
    final besideTour = _Rig(
      tree: {_probeSuite: 'void main() {}\n', ..._tourResult},
      drive: _suiteDrive,
    );
    tours['target, no --out, beside the tour'] = besideTour.run([
      '--serial',
      'fake-1',
      '--target',
      _probeSuite,
    ]);
    for (final bad in _badTargets) {
      final rig = _Rig(drive: _tourDrive, tree: bad.tree, links: bad.links);
      tours['bad target: ${bad.name}'] = rig.run([
        '--serial',
        'fake-1',
        ...bad.args,
        '--out',
        rig.out,
      ]);
    }
  });

  group('a complete tour', () {
    test('exits 0 and writes every field', () async {
      final t = await tours['complete']!;
      expect(t.exitCode, 0, reason: t.why);
      expect(t.json, {
        'package': _pkg,
        'pid': 12345,
        'device': {
          'model': 'Fake "TV" 4K',
          'sdk': 34,
          'abi': 'arm64-v8a',
          'lowRam': true,
          'totalRamMb': 1982,
        },
        'steps': [
          _step('home', 'meminfo_api34.txt'),
          _step('player', 'meminfo_api28.txt', budgeted: false),
          _step('background', 'meminfo_api34.txt', budgeted: false),
          _step('trimmed', 'meminfo_api34.txt', budgeted: false),
          _step('home', 'meminfo_api34.txt'),
        ],
        // The spec's tour only: the player's 98765 KB, the run's largest
        // sample, stays out of the peak, as the background's samples do.
        'peakPssKb': 34805,
        'swapPssPeakKb': 158,
        'pssSwapPeakKb': 34805 + 158,
        'killLines': <Object?>[],
        'lowMemoryEvents': 1,
        // The kill at 10:00:03.500, between the first step and done.
        'pressureKills': 1,
        'processLost': false,
        'exitInfo': [
          for (var i = 1; i <= 40; i++) 'exit-info line $i\t"quoted" \\ back',
        ],
      });
    });

    test('saves each sample raw beside the out file, a revisit in its own '
        'file, and replaces the last run\'s files', () async {
      final t = await tours['complete']!;
      final files = {
        for (final f in Directory(completeRig.dir).listSync())
          f.uri.pathSegments.last,
      };
      expect(files, {
        'run.json',
        'memory_tour.json',
        'meminfo-home.txt',
        'meminfo-player.txt',
        'meminfo-background.txt',
        'meminfo-trimmed.txt',
        'meminfo-home-2.txt',
      }, reason: t.why);
      expect(
        File('${completeRig.dir}/meminfo-home-2.txt').readAsStringSync(),
        _fixture('meminfo_api34.txt'),
      );
    });

    test('writes a fresh run.json in integer milliseconds', () async {
      final t = await tours['complete']!;
      final run = jsonDecode(
        File('${completeRig.dir}/run.json').readAsStringSync(),
      ) as Map<String, Object?>;
      expect(
        run['startedAtMs'],
        isA<int>().having(
          (ms) => ms,
          'ms',
          inInclusiveRange(t.startedMs, DateTime.now().millisecondsSinceEpoch),
        ),
      );
    });

    test('is what compare.dart reads: the peak in MB, no kill, the process '
        'intact, and the unbudgeted samples, the swap peaks and the pressure '
        'kills reported', () async {
      final t = await tours['complete']!;
      expect(collectResults(Directory(completeRig.dir)), {
        'memory.tour_pss_peak_mb': 34805 / 1024,
        'memory.tour_swap_pss_peak_mb': 158 / 1024,
        'memory.tour_pss_swap_peak_mb': (34805 + 158) / 1024,
        'memory.tour_player_pss_mb': 98765 / 1024,
        'memory.tour_background_pss_mb': 34805 / 1024,
        'memory.tour_trimmed_pss_mb': 34805 / 1024,
        'memory.lmk_kills': 0,
        'memory.process_lost': 0,
        'memory.pressure_kills': 1,
      }, reason: t.why);
    });

    test('drives the tour test with the brief\'s command and --no-dds, after '
        'clearing the logs, and talks only to its own device', () async {
      final t = await tours['complete']!;
      final drive = t.calls.where((c) => c.who == 'flutter').single;
      expect(
        drive.args,
        'drive --profile --flavor preview '
        '--dart-define=SKYSTREAM_CHANNEL=preview --no-dds --keep-app-running '
        '--driver test_driver/perf_driver.dart '
        '--target integration_test/perf/memory_tour_test.dart -d fake-1',
      );
      expect(t.adbCalls, everyElement(startsWith('-s fake-1 ')));
      expect(t.leftovers, isEmpty);
      expect(t.adbCalls.join('\n'), isNot(contains('emulator-5556')));
      final driveAt = t.calls.indexOf(drive);
      expect(t.indexOf('logcat -c'), lessThan(driveAt));
      expect(t.indexOf('logcat -b events -c'), lessThan(driveAt));
    });

    test('samples 1.5 s after a step, checks the pid after each sample, and '
        'goes Home, samples, trims, waits for the app to report the trim, '
        'samples and reopens for the background step', () async {
      final t = await tours['complete']!;
      final calls = t.calls;
      const dump = 'shell dumpsys meminfo $_pkg';
      final home = t.indexOf('print PERF_TOUR step=home');
      final first = t.indexOf(dump);
      final settled = calls[first].at - calls[home].at;
      expect(
        settled,
        greaterThanOrEqualTo(1.5),
        reason:
            'the first sample came ${settled.toStringAsFixed(2)} s after its '
            'step; it waits 1.5 s',
      );
      // The first step's pid is read as soon as a logcat read returns it.
      final noticed = calls[t.indexOf('shell pidof $_pkg')].at - calls[home].at;
      expect(
        noticed,
        lessThan(2.5),
        reason:
            'the step was noticed ${noticed.toStringAsFixed(2)} s after it was '
            'printed. logcat is read every 0.5 s: one poll took 0.55-0.57 s '
            'with these fakes, and a poll every 5 s notices about 4 s after',
      );
      final pressHome = t.indexOf('shell input keyevent KEYCODE_HOME');
      final background = t.indexOf(dump, nth: 3);
      final trim = t.indexOf('shell am send-trim-memory $_pkg COMPLETE');
      final trimmed = t.indexOf(dump, nth: 4);
      final reopen = t.indexOf(
        'shell am start -n $_pkg/dev.akash.skystream.MainActivity',
      );
      final order = [
        first,
        t.indexOf(dump, nth: 2),
        pressHome,
        background,
        trim,
        trimmed,
        reopen,
        t.indexOf(dump, nth: 5),
      ];
      expect(order, [...order]..sort());
      expect(
        [
          for (final c in calls.sublist(trim + 1, trimmed))
            if (c.args.endsWith('logcat -d -v threadtime -s flutter')) c,
        ],
        isNotEmpty,
        reason:
            'the trimmed sample waits until the log shows the trim reached '
            'the app',
      );
      final afterHome = calls[background].at - calls[pressHome].at;
      expect(
        afterHome,
        greaterThanOrEqualTo(1.5),
        reason:
            'the background sample came ${afterHome.toStringAsFixed(2)} s '
            'after Home; it waits 1.5 s',
      );
      final afterTrim = calls[trimmed].at - calls[trim].at;
      expect(
        afterTrim,
        greaterThanOrEqualTo(1.5),
        reason:
            'the trimmed sample came ${afterTrim.toStringAsFixed(2)} s after '
            'the trim; it waits 1.5 s',
      );
      for (var nth = 1; nth <= 5; nth++) {
        expect(
          calls[t.indexOf(dump, nth: nth) + 1].args,
          '-s fake-1 shell pidof $_pkg',
          reason: 'the pid is checked right after sample $nth',
        );
      }
    });

    test('reads the main log with each line\'s time, which the window of the '
        'pressure kills needs', () async {
      final t = await tours['complete']!;
      expect(
        t.adbCalls,
        contains('-s fake-1 logcat -d -v threadtime'),
        reason: t.why,
      );
      expect(
        t.adbCalls,
        isNot(contains('-s fake-1 logcat -d')),
        reason: 'a log without times would leave every kill outside the window',
      );
      // The kill at 10:00:03.500 is counted from its threadtime line.
      expect(t.json['pressureKills'], 1);
    });

    test('parses its samples and logs with four plain dart calls', () async {
      final t = await tours['complete']!;
      expect(
        [
          for (final c in t.calls)
            if (c.who == 'dart') c.args,
        ],
        [
          'tool/perf/meminfo.dart sample '
              '${completeRig.dir}/meminfo-home.txt '
              '${completeRig.dir}/meminfo-player.txt '
              '${completeRig.dir}/meminfo-background.txt '
              '${completeRig.dir}/meminfo-trimmed.txt '
              '${completeRig.dir}/meminfo-home-2.txt',
          'tool/perf/meminfo.dart kills $_pkg 12345',
          'tool/perf/meminfo.dart lowmem',
          // The window: the first step line, and done.
          'tool/perf/meminfo.dart pressure 12345 11-06 10:00:01.000 '
              '11-06 10:00:05.000',
        ],
        reason: 'one call for every sample, without dart run and its hooks',
      );
    });

    test(
      'stops the app itself, once, after reading the logs and exit-info',
      () async {
        final t = await tours['complete']!;
        expect(t.adbCalls.where((c) => c.contains('force-stop')), [
          '-s fake-1 shell am force-stop $_pkg',
        ]);
        expect(t.adbCalls.last, '-s fake-1 shell am force-stop $_pkg');
        final stop = t.calls.length - 1;
        for (final read in [
          'logcat -d -b events',
          ' logcat -d -v threadtime',
          'shell dumpsys activity exit-info $_pkg',
        ]) {
          expect(t.indexOf(read), lessThan(stop), reason: read);
        }
      },
    );
  });

  group('kills', () {
    test("a kill of the tour's pid fails the tour, and the harness's own "
        'force-stop and another pid do not count', () async {
      final t = await tours['kills']!;
      expect(t.exitCode, 1, reason: t.why);
      expect(
        t.stderr,
        contains("kill lines name the tour's process (pid 12345)"),
      );
      expect(t.json['killLines'], [
        '11-06 10:00:41.512  1234  1300 I am_kill : [0,12345,$_pkg,945,lmk]',
        '11-06 10:00:41.498   250   250 I lowmemorykiller: '
            "Kill '$_pkg' (12345), uid 10123, oom_score_adj 0 to free 123456kB",
      ]);
      expect(
        (t.json['processLost'], t.json['peakPssKb'], t.json['lowMemoryEvents']),
        (false, 98765, 1),
      );
      expect(t.json['steps'], [_step('home', 'meminfo_api28.txt')]);
      // The other app's kill at 10:00:41.602 came after done (10:00:02.000).
      expect(t.json['pressureKills'], 0);
      expect(collectResults(Directory(t.rig.dir)), {
        'memory.tour_pss_peak_mb': 98765 / 1024,
        'memory.tour_swap_pss_peak_mb': 12 / 1024,
        'memory.tour_pss_swap_peak_mb': (98765 + 12) / 1024,
        'memory.lmk_kills': 2,
        'memory.process_lost': 0,
        'memory.pressure_kills': 0,
      });
    });

    test('Android 9 has no exit-info, so none is asked for', () async {
      final t = await tours['kills']!;
      expect(t.json, containsPair('exitInfo', null));
      expect(t.adbCalls.join('\n'), isNot(contains('exit-info')));
    });

    test('a pid that changes is a lost process: the tour ends there, without '
        'a peak, and the drive is stopped then', () async {
      final t = await tours['lost']!;
      expect(t.exitCode, 1, reason: t.why);
      expect(
        t.stderr,
        contains('pidof $_pkg gave 23456 after search, not 12345'),
      );
      expect((t.json['pid'], t.json['processLost']), (12345, true));
      expect(t.stepNames, ['home', 'search']);
      expect(t.json.containsKey('peakPssKb'), isFalse);
      expect(t.driveAlive, isFalse);
      // Measured from the pid change, not the run's start, so a slow start
      // under load does not count. The critical path from the change to the
      // TERM: the script's 0.5 s log poll that reads the next step, the 1.5 s
      // wait before its sample, then the end's pid_now, `logcat -d -b events`,
      // `logcat -d -v threadtime` and `dumpsys activity exit-info`, each a
      // fake-adb call that starts perl, before stop_drive sends the TERM. That
      // is about 2 s of waits plus four calls, so 10 s leaves slack for a busy
      // machine, and still proves the change is caught at a sample, not at
      // the run's end.
      _expectTermWithin(
        t,
        10,
        'the pid changes, the next step is read within 0.5 s, its sample '
        'comes 1.5 s later, and four adb calls follow, so the drive is '
        'stopped then',
        from: 'pid',
      );
      expect(collectResults(Directory(t.rig.dir)), {
        'memory.lmk_kills': 0,
        'memory.process_lost': 1,
      });
      expect(t.leftovers, isEmpty);
    });

    test(
      'while it waits for the next step it reads logcat every 0.5 s',
      () async {
        final t = await tours['lost']!;
        const read = 'logcat -d -v threadtime -s flutter';
        // The script's own calls, without the drive's lines between them.
        final mine = [
          for (final c in t.calls)
            if (c.who == 'adb' || c.who == 'sleep') c,
        ];
        // A sleep between two reads of the flutter log is the poll's: a step's
        // 1.5 s comes before a sample, and the trim's 0.5 s after a send.
        final polls = [
          for (var i = 1; i + 1 < mine.length; i++)
            if (mine[i].who == 'sleep' &&
                mine[i - 1].args.endsWith(read) &&
                mine[i + 1].args.endsWith(read))
              mine[i].args,
        ];
        expect(
          polls,
          isNotEmpty,
          reason: 'the drive idles 4 s between its steps',
        );
        expect(
          polls,
          everyElement('0.5'),
          reason:
              'the step lines are polled every 0.5 s, and a sample waits 1.5 s '
              'after its line, so a slower poll lets a sample fall outside the '
              "tour test's 6 s dwell",
        );
      },
    );

    test(
      'a process that is gone by the end is lost too, though done came',
      () async {
        final t = await tours['vanished']!;
        expect(t.exitCode, 1, reason: t.why);
        expect(
          t.stderr,
          contains('pidof $_pkg gave nothing at the end, not 12345'),
        );
        expect((t.json['processLost'], t.json['peakPssKb']), (true, 34805));
        expect(t.stepNames, ['home']);
      },
    );

    test('an app with no process at the first step is not measured', () async {
      final t = await tours['nopid']!;
      expect(t.exitCode, 1, reason: t.why);
      expect(t.stderr, contains('$_pkg has no process at step home'));
      expect(File(t.rig.out).existsSync(), isFalse);
      expect(t.driveAlive, isFalse);
      expect(t.adbCalls.last, '-s fake-1 shell am force-stop $_pkg');
    });
  });

  group('a log it cannot read at the end', () {
    test('the events log: killLines and lowMemoryEvents are left out, the '
        'rest is kept, and the tour fails', () async {
      final t = await tours['no events']!;
      expect(t.exitCode, 1, reason: t.why);
      expect(
        t.stderr,
        allOf(
          contains('could not read the events log'),
          contains('error: device offline'),
        ),
      );
      expect(t.json.keys, isNot(contains('killLines')));
      expect(t.json.keys, isNot(contains('lowMemoryEvents')));
      expect(
        (t.json['pid'], t.json['peakPssKb'], t.json['processLost']),
        (12345, 34805, false),
      );
      expect(t.stepNames, ['home']);
      expect(t.json['exitInfo'], hasLength(40));
      expect(collectResults(Directory(t.rig.dir)), {
        'memory.tour_pss_peak_mb': 34805 / 1024,
        'memory.tour_swap_pss_peak_mb': 158 / 1024,
        'memory.tour_pss_swap_peak_mb': (34805 + 158) / 1024,
        'memory.process_lost': 0,
        'memory.pressure_kills': 0,
      });
      expect(t.adbCalls.last, '-s fake-1 shell am force-stop $_pkg');
    });

    test('the main log: killLines and pressureKills are left out, '
        'lowMemoryEvents is kept, and the tour fails', () async {
      final t = await tours['no main']!;
      expect(t.exitCode, 1, reason: t.why);
      expect(
        t.stderr,
        allOf(
          contains('could not read the main log'),
          contains('error: device offline'),
        ),
      );
      expect(t.json.keys, isNot(contains('killLines')));
      expect(t.json.keys, isNot(contains('pressureKills')));
      expect(
        (
          t.json['lowMemoryEvents'],
          t.json['pid'],
          t.json['peakPssKb'],
          t.json['processLost'],
        ),
        (1, 12345, 34805, false),
      );
      expect(t.stepNames, ['home']);
      expect(collectResults(Directory(t.rig.dir)), {
        'memory.tour_pss_peak_mb': 34805 / 1024,
        'memory.tour_swap_pss_peak_mb': 158 / 1024,
        'memory.tour_pss_swap_peak_mb': (34805 + 158) / 1024,
        'memory.process_lost': 0,
      });
    });
  });

  test('a tour whose every step is outside the spec\'s tour writes no peak '
      'and fails, saying so, and still reports its samples', () async {
    final t = await tours['all unbudgeted']!;
    expect(t.exitCode, 1, reason: t.why);
    expect(
      t.stderr,
      contains(
        "no step of the spec's tour was sampled, every one was budget=no",
      ),
    );
    expect(t.json['steps'], [
      _step('devpage', 'meminfo_api34.txt', budgeted: false),
      _step('player', 'meminfo_api34.txt', budgeted: false),
    ]);
    for (final peak in ['peakPssKb', 'swapPssPeakKb', 'pssSwapPeakKb']) {
      expect(t.json.containsKey(peak), isFalse, reason: peak);
    }
    expect(collectResults(Directory(t.rig.dir)), {
      'memory.tour_devpage_pss_mb': 34805 / 1024,
      'memory.tour_player_pss_mb': 34805 / 1024,
      'memory.lmk_kills': 0,
      'memory.process_lost': 0,
      'memory.pressure_kills': 0,
    });
  });

  // Ruling 2I-25 (the 2I-1 review's Minor 3): the script takes a step's name up
  // to the line's first space and finds `budget=no` anywhere after it, so a
  // field after it, as play-template's `v2js=gone`, leaves the step outside
  // the spec's tour. A parse anchored at the line's end would count the step,
  // and its sample, the run's largest here, would become the peak.
  test('a step line with a field after budget=no is still outside the '
      "spec's tour: named by its first word, kept out of the peak, and "
      'reported by compare.dart under that name (Ruling 2I-25)', () async {
    final t = await tours['field after budget=no']!;
    expect(t.exitCode, 0, reason: t.why);
    expect(t.json['steps'], [
      _step('home', 'meminfo_api34.txt'),
      _step('play-template', 'meminfo_api28.txt', budgeted: false),
    ]);
    // Home's 34805 KB, not the play's 98765 KB.
    expect(t.json['peakPssKb'], 34805);
    final results = collectResults(Directory(t.rig.dir));
    expect(results['memory.tour_pss_peak_mb'], 34805 / 1024);
    expect(results['memory.tour_play_template_pss_mb'], 98765 / 1024);
  });

  // Ruling 2K-22: a field the script doesn't know is left alone, as `v2js=`
  // is: the step is still `home`, its revisit's dump `meminfo-home-2.txt`, and
  // still the spec's, so its sample, the run's largest here, is the peak.
  test('a field of a step line that the script does not know is left alone: '
      'the step keeps its name and its budget', () async {
    final t = await tours['unknown field']!;
    expect(t.exitCode, 0, reason: t.why);
    expect(t.json['steps'], [
      _step('home', 'meminfo_api34.txt'),
      _step('search', 'meminfo_api34.txt'),
      _step('home', 'meminfo_api28.txt'),
      _step('devpage', 'meminfo_api34.txt', budgeted: false),
    ]);
    expect(
      {
        for (final file in Directory(t.rig.dir).listSync())
          if (file.uri.pathSegments.last.startsWith('meminfo-'))
            file.uri.pathSegments.last,
      },
      {
        'meminfo-home.txt',
        'meminfo-search.txt',
        'meminfo-home-2.txt',
        'meminfo-devpage.txt',
      },
    );
    // The second Home's 98765 KB, and its 12 KB of swap with it.
    expect(
      (t.json['peakPssKb'], t.json['swapPssPeakKb'], t.json['pssSwapPeakKb']),
      (98765, 158, 98765 + 12),
    );
    expect(collectResults(Directory(t.rig.dir)), {
      'memory.tour_pss_peak_mb': 98765 / 1024,
      'memory.tour_swap_pss_peak_mb': 158 / 1024,
      'memory.tour_pss_swap_peak_mb': (98765 + 12) / 1024,
      'memory.tour_devpage_pss_mb': 34805 / 1024,
      'memory.lmk_kills': 0,
      'memory.process_lost': 0,
      'memory.pressure_kills': 0,
    });
  });

  group("the background step's trim", () {
    List<double> trims(_Tour t) => [
      for (final c in t.calls)
        if (c.who == 'adb' &&
            c.args.endsWith('shell am send-trim-memory $_pkg COMPLETE'))
          c.at,
    ];

    test('a trim the system refuses is sent again every 0.5 s until it is '
        'taken, and the tour goes on', () async {
      final t = await tours['trim refused']!;
      expect(t.exitCode, 0, reason: t.why);
      final at = trims(t);
      expect(
        at,
        hasLength(4),
        reason: 'three refusals, then the trim\n${t.why}',
      );
      for (var i = 1; i < at.length; i++) {
        expect(
          at[i] - at[i - 1],
          greaterThanOrEqualTo(0.5),
          reason:
              'try ${i + 1} came ${(at[i] - at[i - 1]).toStringAsFixed(2)} '
              's after the one before',
        );
      }
      expect(t.stderr, contains('trim-memory was refused'));
      expect(t.stderr, contains('trim-memory taken on try 4'));
      expect(t.stepNames, ['home', 'player', 'background', 'trimmed', 'home']);
    });

    test('a trim refused for at least 10 s fails the tour, saying why, and no '
        'untrimmed sample is saved as trimmed', () async {
      final t = await tours['trim never taken']!;
      expect(t.exitCode, 1, reason: t.why);
      expect(
        t.stderr,
        allOf(
          contains('the system refused trim-memory for at least 10 s'),
          contains(
            'Unable to set a background trim level on a foreground process',
          ),
        ),
      );
      final at = trims(t);
      expect(at.last - at.first, greaterThanOrEqualTo(9.5), reason: t.why);
      expect(t.stepNames, ['home', 'player', 'background']);
      expect(File('${t.rig.dir}/meminfo-trimmed.txt').existsSync(), isFalse);
      expect(t.json.containsKey('peakPssKb'), isFalse);
      expect(
        t.adbCalls.where((c) => c.contains('am start -n')),
        isEmpty,
        reason: 'the tour ends at the failed trim',
      );
    });

    test('a critical level heard between two refused sends is not the '
        "trim's: only a line after the send the system took counts", () async {
      final t = await tours['critical while refused']!;
      expect(t.exitCode, 1, reason: t.why);
      expect(trims(t), hasLength(3), reason: 'two refusals, then the trim');
      expect(
        t.stderr,
        contains(
          'the app reported no pressure=critical in at least 10 s after',
        ),
      );
      expect(t.stepNames, ['home', 'player', 'background']);
      expect(File('${t.rig.dir}/meminfo-trimmed.txt').existsSync(), isFalse);
    });

    test('a critical level the app reported before the trim is not the '
        "trim's", () async {
      final t = await tours['stale pressure']!;
      expect(t.exitCode, 1, reason: t.why);
      expect(
        t.stderr,
        contains(
          'the app reported no pressure=critical in at least 10 s after',
        ),
      );
      expect(t.stepNames, ['home', 'background']);
    });

    test('a taken trim that the app never reports fails the tour after at '
        'least 10 s, and no trimmed sample is saved', () async {
      final t = await tours['no pressure']!;
      expect(t.exitCode, 1, reason: t.why);
      expect(
        t.stderr,
        contains(
          'the app reported no pressure=critical in at least 10 s after',
        ),
      );
      final taken = trims(t).single;
      final looks = [
        for (final c in t.calls)
          if (c.args.endsWith('logcat -d -v threadtime -s flutter') &&
              c.at > taken)
            c.at,
      ];
      expect(looks.last - taken, greaterThanOrEqualTo(9.5), reason: t.why);
      expect(t.stepNames, ['home', 'player', 'background']);
      expect(File('${t.rig.dir}/meminfo-trimmed.txt').existsSync(), isFalse);
      expect(t.json.containsKey('peakPssKb'), isFalse);
    });
  });

  group('a tour that does not finish', () {
    test('fails when the drive ends first, and writes nothing when no step '
        'came, leaving run.json to PERF_RUN_STARTED_MS', () async {
      final t = await tours['ended']!;
      expect(t.exitCode, 1, reason: t.why);
      expect(
        t.stderr,
        allOf(
          contains('the drive ended (exit 3) before PERF_TOUR done'),
          contains('nothing was measured'),
        ),
      );
      expect(File(t.rig.out).existsSync(), isFalse);
      expect(
        File('${t.rig.dir}/run.json').readAsStringSync(),
        '{"startedAtMs": 1700000000000}\n',
      );
      expect(
        File('${t.rig.dir}/idle_kit.perf.json').readAsStringSync(),
        _idleKitResult,
        reason:
            "with PERF_RUN_STARTED_MS the folder is run_android.sh's, so the "
            "suites' results beside the tour's file are no reason to refuse it",
      );
      expect(t.adbCalls.last, '-s fake-1 shell am force-stop $_pkg');
      expect(t.adbCalls.join('\n'), isNot(contains('dumpsys meminfo')));
      expect(t.leftovers, isEmpty);
    });

    test('fails at the deadline, stops even a drive that ignores TERM, and '
        'leaves out the peak', () async {
      final t = await tours['deadline']!;
      expect(t.exitCode, 1, reason: t.why);
      expect(
        t.stderr,
        contains('the deadline (4 s) passed before PERF_TOUR done'),
      );
      expect(t.stepNames, ['home']);
      expect(t.json['processLost'], isFalse);
      expect(t.json.containsKey('peakPssKb'), isFalse);
      expect(t.driveAlive, isFalse);
      expect(
        t.readerAlive,
        isFalse,
        reason:
            'KILL goes to the drive\'s process group, so a child of the drive '
            'that ignores TERM ends too',
      );
      _expectTermWithin(t, 10, 'the deadline is 4 s');
      expect(t.leftovers, isEmpty);
    });

    test('stopped by a signal, it stops the drive and the app, and leaves '
        'nothing behind', () async {
      final t = await tours['interrupted']!;
      expect(t.exitCode, 143, reason: t.why);
      expect(t.driveAlive, isFalse);
      expect(
        t.readerAlive,
        isFalse,
        reason:
            'TERM goes to the drive\'s process group, so the drive\'s own '
            'children end with it (backlog j4)',
      );
      expect(t.adbCalls.last, '-s fake-1 shell am force-stop $_pkg');
      expect(t.leftovers, isEmpty);
      expect(File(t.rig.out).existsSync(), isFalse);
    });

    test('a leftover that ignores TERM, after a drive that ends by itself, is '
        'sent KILL once PERF_KILL_GRACE_S has passed', () async {
      final t = await tours['deaf leftover']!;
      expect(t.exitCode, 0, reason: t.why);
      expect(t.readerAlive, isFalse, reason: 'KILL should have ended it');
      // Up to the first parser call, which comes once the drive's group is
      // ended: the parsers compile as they start, and a busy machine slows
      // them far more than it slows the grace.
      final exited = t.calls.singleWhere((c) => c.who == 'exit').at;
      final parsing = t.calls.firstWhere((c) => c.who == 'dart').at;
      expect(
        parsing - exited,
        lessThan(8),
        reason:
            "the first parser call came ${(parsing - exited).toStringAsFixed(2)}"
            " s after the drive's end: the end's log reads and a 1 s grace "
            'take about 3-4 s, and the default 10 s grace at least 10 s',
      );
    });

    test('a drive that ends by itself leaves nothing of its own behind', () async {
      final t = await tours['leftover']!;
      expect(t.exitCode, 0, reason: t.why);
      expect(
        t.readerAlive,
        isFalse,
        reason:
            'flutter drive --keep-app-running never stops its device-log '
            'reader, which then outlives the drive (1J-7\'s rehearsal), so the '
            'tour ends what is left of the drive\'s process group',
      );
      expect(t.json['peakPssKb'], 34805);
    });

    test('a second signal does not cut its cleanup short', () async {
      final t = await tours['signalled twice']!;
      expect(
        t.signalledOn,
        2,
        reason:
            'both signals were sent: the second only once the drive logged '
            'the first TERM, while the cleanup waited on it\n${t.why}',
      );
      expect(t.exitCode, 143, reason: t.why);
      expect(
        t.driveAlive,
        isFalse,
        reason: 'the drive ignores TERM, so KILL ends it',
      );
      expect(t.adbCalls.last, '-s fake-1 shell am force-stop $_pkg');
      expect(t.leftovers, isEmpty);
    });

    test('a drive that does not end within the grace after done fails the '
        'tour, but the file keeps the peak', () async {
      final t = await tours['hung']!;
      expect(t.exitCode, 1, reason: t.why);
      expect(
        t.stderr,
        contains('the drive did not end within 3 s after PERF_TOUR done'),
      );
      expect((t.json['peakPssKb'], t.json['processLost']), (34805, false));
      expect(t.driveAlive, isFalse);
    });

    test(
      'done just before the deadline still gives the drive 60 s to end',
      () async {
        final t = await tours['late done']!;
        expect(t.exitCode, 0, reason: t.why);
        expect(
          t.stderr,
          contains('PERF_TOUR done: giving the drive up to 60 s to end'),
        );
        expect(t.json['peakPssKb'], 34805);
      },
    );

    test(
      'done well before the deadline gives the drive the rest of it',
      () async {
        final t = await tours['early done']!;
        expect(t.exitCode, 0, reason: t.why);
        final grace = RegExp(r'giving the drive up to (\d+) s to end')
            .firstMatch(t.stderr)?[1];
        expect(
          int.tryParse(grace ?? ''),
          greaterThan(20),
          reason:
              'done came about 3 s into a 30 s deadline, with a 2 s least '
              'grace\n${t.why}',
        );
      },
    );

    test("with no --deadline-s the deadline is 1320 s from the drive's "
        'start, so a 12-minute tour test fits after its build', () async {
      final t = await tours['default deadline']!;
      expect(t.exitCode, 0, reason: t.why);
      final grace = int.tryParse(
        RegExp(r'giving the drive up to (\d+) s to end')
                .firstMatch(t.stderr)?[1] ??
            '',
      );
      // The rest of the deadline once done came: 1320 s less the whole
      // seconds the tour had run by then, fewer than the run took. Bash's
      // SECONDS counts whole seconds, hence one more of slack, and 1200 s,
      // the old default, would leave less than 1200.
      final least = 1320 - t.took.inSeconds - 2;
      expect(
        grace,
        inInclusiveRange(least, 1320),
        reason:
            'the run took ${t.took.inSeconds} s, so the rest of a 1320 s '
            'deadline after done is at least $least s\n${t.why}',
      );
    });

    test('fails when the drive fails after done, but keeps the peak', () async {
      final t = await tours['failed']!;
      expect(t.exitCode, 1, reason: t.why);
      expect(
        t.stderr,
        contains('the drive failed (exit 1) after PERF_TOUR done'),
      );
      expect((t.json['peakPssKb'], t.json['processLost']), (34805, false));
    });

    // Ruling 2K-22 (2J-61's carry): an uncaught async error raised in a step
    // after the budgeted ones ends the tour test at once, and the drive with
    // it, before done. budget=done says the spec's tour is behind it.
    test('a drive that ends after budget=done, but before done, keeps the '
        'three peaks and fails', () async {
      final t = await tours['ends after budget=done']!;
      // Every sample was read and nothing was killed or lost, so the exit is
      // the unfinished tour's alone (Ruling 2K-47, M3).
      expect(t.exitCode, 1, reason: t.why);
      expect(
        t.stderr,
        allOf(
          contains('the drive ended (exit 1) before PERF_TOUR done'),
          contains(
            "the tour did not finish, but it had sampled the spec's tour "
            '(PERF_TOUR budget=done), so ${t.rig.out} keeps the peaks',
          ),
          isNot(contains('could not be read')),
        ),
      );
      // The developer page's 98765 KB, the run's largest, stays out of the
      // peaks.
      expect(t.json['steps'], [
        _step('home', 'meminfo_api34.txt'),
        _step('search', 'meminfo_api34.txt'),
        _step('home', 'meminfo_api34.txt'),
        _step('devpage', 'meminfo_api28.txt', budgeted: false),
        _step('extensions', 'meminfo_api34.txt', budgeted: false),
      ]);
      expect(
        (t.json['peakPssKb'], t.json['swapPssPeakKb'], t.json['pssSwapPeakKb']),
        (34805, 158, 34805 + 158),
      );
      expect(
        t.json.containsKey('pressureKills'),
        isFalse,
        reason: 'its window ends at done',
      );
      expect(collectResults(Directory(t.rig.dir)), {
        'memory.tour_pss_peak_mb': 34805 / 1024,
        'memory.tour_swap_pss_peak_mb': 158 / 1024,
        'memory.tour_pss_swap_peak_mb': (34805 + 158) / 1024,
        'memory.tour_devpage_pss_mb': 98765 / 1024,
        'memory.tour_extensions_pss_mb': 34805 / 1024,
        'memory.lmk_kills': 0,
        'memory.process_lost': 0,
      });
    });

    // Ruling 2K-47 (the 2K-11 review's M1): the tour test is the APK's
    // entrypoint, so a process that dies after budget=done and comes back runs
    // the tour from the top and prints a Home line again. No step after the
    // marker is the spec's tour, so that sample is reported beside the peaks
    // and never reaches them.
    test("a step line after budget=done is never budgeted: a restarted "
        "process's Home line stays out of the peaks, which stay the tour's own "
        "process's", () async {
      final t = await tours['restarted after budget=done']!;
      expect(t.exitCode, 1, reason: t.why);
      expect(
        t.stderr,
        allOf(
          contains('pidof $_pkg gave 99999 after home, not 12345'),
          contains(
            "the tour did not finish, but it had sampled the spec's tour "
            '(PERF_TOUR budget=done), so ${t.rig.out} keeps the peaks',
          ),
        ),
      );
      // The restarted process's 98765 KB, the run's largest, is no budgeted
      // sample.
      expect(t.json['steps'], [
        _step('home', 'meminfo_api34.txt'),
        _step('devpage', 'meminfo_api34.txt', budgeted: false),
        _step('home', 'meminfo_api28.txt', budgeted: false),
      ]);
      expect(
        (t.json['peakPssKb'], t.json['swapPssPeakKb'], t.json['pssSwapPeakKb']),
        (34805, 158, 34805 + 158),
      );
      expect(t.json['processLost'], isTrue);
      expect(collectResults(Directory(t.rig.dir)), {
        'memory.tour_pss_peak_mb': 34805 / 1024,
        'memory.tour_swap_pss_peak_mb': 158 / 1024,
        'memory.tour_pss_swap_peak_mb': (34805 + 158) / 1024,
        'memory.tour_devpage_pss_mb': 34805 / 1024,
        'memory.tour_home_pss_mb': 98765 / 1024,
        'memory.lmk_kills': 0,
        'memory.process_lost': 1,
      });
    });

    test('a drive that ends before budget=done writes no peak', () async {
      final t = await tours['ends before budget=done']!;
      expect(t.exitCode, 1, reason: t.why);
      expect(
        t.stderr,
        allOf(
          contains('the drive ended (exit 1) before PERF_TOUR done'),
          contains('the tour did not finish, so ${t.rig.out} has no peakPssKb'),
        ),
      );
      expect(t.json['steps'], [
        _step('home', 'meminfo_api34.txt'),
        _step('search', 'meminfo_api34.txt'),
      ]);
      for (final peak in ['peakPssKb', 'swapPssPeakKb', 'pssSwapPeakKb']) {
        expect(t.json.containsKey(peak), isFalse, reason: peak);
      }
      expect(collectResults(Directory(t.rig.dir)), {
        'memory.lmk_kills': 0,
        'memory.process_lost': 0,
      });
    });

    test('a drive that ends after budget=done writes no peak when a budgeted '
        'sample could not be read', () async {
      final t = await tours['budget=done, a budgeted sample unread']!;
      expect(t.exitCode, 1, reason: t.why);
      expect(
        t.stderr,
        allOf(
          contains('the drive ended (exit 1) before PERF_TOUR done'),
          contains('meminfo-search.txt could not be read'),
          contains(
            'a sample could not be read, so ${t.rig.out} has no '
            'peakPssKb',
          ),
        ),
      );
      expect(t.json['steps'], [_step('home', 'meminfo_api34.txt')]);
      for (final peak in ['peakPssKb', 'swapPssPeakKb', 'pssSwapPeakKb']) {
        expect(t.json.containsKey(peak), isFalse, reason: peak);
      }
    });
  });

  group('the device', () {
    for (final (name, serial, says) in [
      ('twice', 'fake-1', 'adb devices lists fake-1 2 times'),
      ('absent', 'fake-1', 'fake-1 is not attached'),
      ('unready', 'fake-1', 'fake-1 is unauthorized'),
      ('all digits', '0123456789', '0123456789 is not attached'),
    ]) {
      test('is refused when it is $name, before anything touches it', () async {
        final t = await tours[name]!;
        expect(t.exitCode, 2, reason: t.why);
        expect(t.stderr, contains(says));
        expect(t.adbCalls, ['-s $serial devices']);
        expect(t.calls.where((c) => c.who != 'adb'), isEmpty);
        expect(Directory(t.rig.dir).existsSync(), isFalse);
      });
    }

    for (final (name, _, says, _) in _usageErrors) {
      test('is never reached with a $name', () async {
        final t = await tours[name]!;
        expect(t.exitCode, 2, reason: t.why);
        expect(
          t.stderr,
          allOf(
            contains(says),
            contains('usage: tool/perf/memory_tour.sh --serial S'),
          ),
        );
        expect(t.calls, isEmpty);
      });
    }

    test('is never reached when a tour run alone would share its folder with '
        'a file that is not the tour\'s, which it leaves as it was', () async {
      final t = await tours['foreign out']!;
      expect(t.exitCode, 2, reason: t.why);
      expect(
        t.stderr,
        allOf(
          contains(
            "${t.rig.dir} holds idle_kit.perf.json, which is not this run's",
          ),
          contains('Give --out a folder of its own'),
        ),
      );
      expect(t.calls, isEmpty, reason: 'refused before any device call');
      expect(
        File('${t.rig.dir}/run.json').readAsStringSync(),
        '{"startedAtMs": 1}\n',
        reason: 'a new run.json would have made the suite\'s result stale',
      );
      expect(
        File('${t.rig.dir}/idle_kit.perf.json').readAsStringSync(),
        _idleKitResult,
      );
    });
  });

  group('what it cannot rely on', () {
    for (final (name, says) in [
      ('adb fails', 'adb devices failed'),
      ('no clear', 'could not clear logcat'),
      ('no clock', 'could not read the clock in milliseconds'),
    ]) {
      test('refuses the tour when $name, before the drive starts', () async {
        final t = await tours[name]!;
        expect(t.exitCode, 2, reason: t.why);
        expect(t.stderr, contains(says));
        expect(t.calls.where((c) => c.who != 'adb'), isEmpty);
        expect(File(t.rig.out).existsSync(), isFalse);
        expect(t.leftovers, isEmpty);
      });
    }

    test(
      'refuses the tour when perl is not on PATH, before any device call',
      () async {
        final t = await tours['no perl']!;
        expect(t.exitCode, 2, reason: t.why);
        expect(t.stderr, contains('needs perl on PATH'));
        expect(t.calls, isEmpty);
      },
    );

    test('a parser that fails outright fails the tour, saying why', () async {
      final t = await tours['parser fails']!;
      expect(t.exitCode, 1, reason: t.why);
      expect(
        t.stderr,
        contains('meminfo: cannot read the dumps: Permission denied'),
      );
      expect(File(t.rig.out).existsSync(), isFalse);
      expect(t.adbCalls.last, '-s fake-1 shell am force-stop $_pkg');
      expect(t.leftovers, isEmpty);
    });

    test('a sample it cannot read leaves out the peak and fails the tour, '
        'and an events log it cannot clear is only a warning', () async {
      final t = await tours['unreadable']!;
      expect(t.exitCode, 1, reason: t.why);
      expect(
        t.stderr,
        allOf(
          contains('could not clear the events log'),
          contains('meminfo-home.txt could not be read'),
          contains('No App Summary'),
          contains('a sample could not be read, so'),
        ),
      );
      expect(t.json['steps'], isEmpty);
      expect(t.json.containsKey('peakPssKb'), isFalse);
      expect(t.json['processLost'], isFalse);
    });

    // Ruling 2K-47 (the 2K-11 review's M3): once budget=done came, the peaks
    // need only the budgeted samples read, and they read none other, so a
    // sample outside the spec's tour that can't be read leaves them alone.
    // It still fails the tour, which finished.
    test("a sample outside the spec's tour that can't be read, after "
        'budget=done, fails the tour but keeps the three peaks', () async {
      final t = await tours['budget=done, a sample outside the tour unread']!;
      expect(t.exitCode, 1, reason: t.why);
      expect(
        t.stderr,
        allOf(
          contains('meminfo-devpage.txt could not be read'),
          isNot(contains('did not finish')),
          isNot(contains('has no peakPssKb')),
        ),
      );
      expect(t.json['steps'], [
        _step('home', 'meminfo_api34.txt'),
        _step('search', 'meminfo_api34.txt'),
      ]);
      expect(
        (t.json['peakPssKb'], t.json['swapPssPeakKb'], t.json['pssSwapPeakKb']),
        (34805, 158, 34805 + 158),
      );
      expect(collectResults(Directory(t.rig.dir)), {
        'memory.tour_pss_peak_mb': 34805 / 1024,
        'memory.tour_swap_pss_peak_mb': 158 / 1024,
        'memory.tour_pss_swap_peak_mb': (34805 + 158) / 1024,
        'memory.lmk_kills': 0,
        'memory.process_lost': 0,
        'memory.pressure_kills': 0,
      });
    });
  });

  group('--manual', () {
    test('asks for each step of the spec\'s tour and samples it', () async {
      final t = await tours['manual']!;
      expect(t.exitCode, 0, reason: t.why);
      expect(_prompts(t.stderr), _manualSteps);
      expect(t.stepNames, _manualSteps);
      expect((t.json['peakPssKb'], t.json['processLost']), (34805, false));
      expect(
        [
          for (final step in t.json['steps']! as List<Object?>)
            (step! as Map<String, Object?>)['budgeted'],
        ],
        everyElement(isTrue),
        reason: "every step the operator is asked for is the spec's tour",
      );
      // No PERF_TOUR line bounds an operator's tour: the whole log counts.
      expect(t.json['pressureKills'], 0);
      expect(
        t.calls.where((c) => c.who == 'flutter'),
        isEmpty,
        reason: 'there is no drive with --manual',
      );
      expect(t.adbCalls.last, '-s fake-1 shell am force-stop $_pkg');
    });

    test('with --steps asks for those steps in place of the spec\'s tour, in '
        'order, and samples each, a step named twice in a file of its '
        'own', () async {
      final t = await tours['manual steps']!;
      expect(t.exitCode, 0, reason: t.why);
      expect(_prompts(t.stderr), _phase1Steps);
      expect(t.stepNames, _phase1Steps);
      expect(
        [
          for (final step in t.json['steps']! as List<Object?>)
            (step! as Map<String, Object?>)['budgeted'],
        ],
        everyElement(isTrue),
        reason: 'the operator walks the tour the budget judges',
      );
      expect((t.json['peakPssKb'], t.json['processLost']), (34805, false));
      expect(
        File('${t.rig.dir}/meminfo-home-2.txt').existsSync(),
        isTrue,
        reason: t.why,
      );
      expect(collectResults(Directory(t.rig.dir)), {
        'memory.tour_pss_peak_mb': 34805 / 1024,
        'memory.tour_swap_pss_peak_mb': 158 / 1024,
        'memory.tour_pss_swap_peak_mb': (34805 + 158) / 1024,
        'memory.lmk_kills': 0,
        'memory.process_lost': 0,
        'memory.pressure_kills': 0,
      });
    });

    test('ends, without a peak, when the operator stops answering', () async {
      final t = await tours['early']!;
      expect(t.exitCode, 1, reason: t.why);
      expect(_prompts(t.stderr), ['home', 'search', 'explore']);
      expect(t.stderr, contains('the operator ended the tour before explore'));
      expect(t.stepNames, ['home', 'search']);
      expect(t.json.containsKey('peakPssKb'), isFalse);
      expect(t.adbCalls.last, '-s fake-1 shell am force-stop $_pkg');
    });
  });

  // Ruling 3B-26: the memory suites of plan 3B (the calibration and the trim's
  // proof) are driven through the tour's script, which samples their step
  // lines as it samples the tour's.
  test('with --target it drives that suite in place of the tour test, and '
      'samples its step lines the same way', () async {
    final t = await tours['target']!;
    expect(t.exitCode, 0, reason: t.why);
    final drive = t.calls.where((c) => c.who == 'flutter').single;
    expect(
      drive.args,
      'drive --profile --flavor preview '
      '--dart-define=SKYSTREAM_CHANNEL=preview --no-dds --keep-app-running '
      '--driver test_driver/perf_driver.dart '
      '--target $_probeSuite -d fake-1',
      reason: "the tour's own drive, with the suite as its target",
    );
    expect(t.json, {
      'package': _pkg,
      'pid': 12345,
      'device': {
        'model': 'Fake "TV" 4K',
        'sdk': 34,
        'abi': 'arm64-v8a',
        'lowRam': true,
        'totalRamMb': 1982,
      },
      'steps': [
        _step('bare', 'meminfo_api34.txt', budgeted: false),
        _step('art', 'meminfo_api28.txt', budgeted: false),
        _step('freed', 'meminfo_api34.txt', budgeted: false),
      ],
      'killLines': <Object?>[],
      'lowMemoryEvents': 1,
      'pressureKills': 0,
      'processLost': false,
      'exitInfo': [
        for (var i = 1; i <= 40; i++) 'exit-info line $i\t"quoted" \\ back',
      ],
    }, reason: 'every step says budget=no, so no peak is written');
    const dump = 'shell dumpsys meminfo $_pkg';
    for (final (n, step) in ['bare', 'art', 'freed'].indexed) {
      final printed = t.indexOf('print PERF_TOUR step=$step budget=no');
      final sampled = t.indexOf(dump, nth: n + 1);
      expect(
        t.calls[sampled].at - t.calls[printed].at,
        greaterThanOrEqualTo(1.5),
        reason: '$step is sampled 1.5 s after its line',
      );
      expect(
        t.calls[sampled + 1].args,
        '-s fake-1 shell pidof $_pkg',
        reason: 'the pid is checked right after the sample of $step',
      );
      expect(
        File('${t.rig.dir}/meminfo-$step.txt').existsSync(),
        isTrue,
        reason: 'its raw dump is kept beside the out file',
      );
    }
    expect(collectResults(Directory(t.rig.dir)), {
      'memory.tour_bare_pss_mb': 34805 / 1024,
      'memory.tour_art_pss_mb': 98765 / 1024,
      'memory.tour_freed_pss_mb': 34805 / 1024,
      'memory.lmk_kills': 0,
      'memory.process_lost': 0,
      'memory.pressure_kills': 0,
    });
    expect(
      t.stderr,
      isNot(contains("no step of the spec's tour was sampled")),
      reason:
          'a memory suite samples no step of the spec\'s tour, which '
          'fails the tour alone',
    );
    expect(t.adbCalls.last, '-s fake-1 shell am force-stop $_pkg');
    expect(t.leftovers, isEmpty);
  });

  test('--target with --manual is refused', () async {
    for (final (i, args) in _targetWithManual.indexed) {
      final t = await tours['target with --manual $i']!;
      final what = args.join(' ');
      expect(t.exitCode, 2, reason: '$what\n${t.why}');
      expect(
        t.stderr,
        allOf(
          contains(
            '--target names the suite the drive runs, and --manual has no '
            'drive',
          ),
          contains('usage: tool/perf/memory_tour.sh --serial S'),
        ),
        reason: what,
      );
      expect(t.calls, isEmpty, reason: '$what: no device call');
      expect(_prompts(t.stderr), isEmpty, reason: '$what: no step asked');
    }
  });

  test('--target naming no memory suite, or a file that is not there, is '
      'refused before any device call', () async {
    for (final bad in _badTargets) {
      final t = await tours['bad target: ${bad.name}']!;
      expect(t.exitCode, 2, reason: '${bad.name}\n${t.why}');
      expect(
        t.stderr,
        allOf(
          contains(bad.says),
          contains('usage: tool/perf/memory_tour.sh --serial S'),
        ),
        reason: bad.name,
      );
      expect(t.calls, isEmpty, reason: '${bad.name}: no device call');
      expect(
        Directory(t.rig.dir).existsSync(),
        isFalse,
        reason: '${bad.name}: nothing written',
      );
    }
  });

  // Ruling 3B-62, Minor 6: a suite's result takes the suite's name, so it never
  // replaces the tour's, and compare.dart never reads it as the tour's.
  test(
    'with --target and no --out it writes build/perf/<suite>.memory_tour.json, '
    "and never the tour's memory_tour.json",
    () async {
      final t = await tours['target, no --out']!;
      expect(t.exitCode, 0, reason: t.why);
      final perf = '${t.rig.root.path}/repo/build/perf';
      expect(
        {for (final f in Directory(perf).listSync()) f.uri.pathSegments.last},
        {
          'run.json',
          'memory_probe.memory_tour.json',
          'meminfo-bare.txt',
          'meminfo-art.txt',
          'meminfo-freed.txt',
        },
        reason: t.why,
      );
      final json = jsonDecode(
        File('$perf/memory_probe.memory_tour.json').readAsStringSync(),
      ) as Map<String, Object?>;
      expect(
        [
          for (final step in json['steps']! as List<Object?>)
            (step! as Map<String, Object?>)['name'],
        ],
        ['bare', 'art', 'freed'],
      );
      expect(t.stderr, contains('wrote $perf/memory_probe.memory_tour.json'));

      // A build/perf/ that holds a tour's result is not this run's folder: it
      // is refused before any device call, and the tour's files stay as they
      // were.
      final beside = await tours['target, no --out, beside the tour']!;
      expect(beside.exitCode, 2, reason: beside.why);
      expect(
        beside.stderr,
        allOf(
          contains('holds memory_tour.json, which is not this run\'s'),
          contains('Give --out a folder of its own'),
        ),
      );
      expect(beside.calls, isEmpty, reason: 'refused before any device call');
      for (final MapEntry(key: path, value: body) in _tourResult.entries) {
        expect(
          File('${beside.rig.root.path}/repo/$path').readAsStringSync(),
          body,
          reason: "$path is the tour's, and stays as it was",
        );
      }
    },
  );

  test("lib.sh gives a process group 10 s after TERM when PERF_KILL_GRACE_S is "
      'unset or empty', () {
    for (final (what, set) in [
      ('unset', 'unset PERF_KILL_GRACE_S'),
      ('empty', 'PERF_KILL_GRACE_S='),
    ]) {
      final grace = Process.runSync(_bash, [
        '-c',
        'set -euo pipefail; $set; . tool/perf/lib.sh; perf_check_grace; '
            r'printf %s "$perf_kill_grace_s"',
      ]);
      expect(
        (grace.exitCode, grace.stdout, grace.stderr),
        (0, '10', ''),
        reason: 'PERF_KILL_GRACE_S $what',
      );
    }
  });

  test('the script is executable, strict, and parses', () {
    final script = File(_script);
    expect(
      script.statSync().mode & 0x40,
      0x40,
      reason:
          'its owner can run it (git keeps 755; the group bits follow the '
          'umask)',
    );
    expect(script.readAsLinesSync(), contains('set -euo pipefail'));
    final syntax = Process.runSync('bash', ['-n', _script]);
    expect((syntax.exitCode, syntax.stderr), (0, ''));
  });
}
