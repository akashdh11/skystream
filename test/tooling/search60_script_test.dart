// The search60 script (tool/perf/search60.sh) against a fake device: a fake
// `adb` that serves the fixtures and logs every call with its time, a fake
// `flutter` whose drive prints the suite's lines (the protocol of
// integration_test/perf/support/search60_steps.dart), and a fake `python3`
// whose http.server serves nothing and logs its start and its TERM. The runs
// go side by side, started in setUpAll; each test reads one.
@TestOn('!windows')
@Tags(['alone'])
@Timeout(Duration(minutes: 3))
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../../tool/perf/compare.dart' show runCompare;
import '../../tool/perf/src/perf_compare.dart' show scanResults;

const _pkg = 'dev.akash.skystream.preview';
const _script = 'tool/perf/search60.sh';

/// A dump as the script makes it, the tail of its adb call: one shell call that
/// writes the dump's mark, `SEARCH60_DUMP <n>-<k>`, into the log under the tag
/// search60, then dumps the app's memory.
final _dump = RegExp(
  "shell log -t search60 'SEARCH60_DUMP (\\d+-\\d+)'; dumpsys meminfo "
  '${RegExp.escape(_pkg)}\$',
);

String _fixture(String name) =>
    File('test/tooling/fixtures/$name').readAsStringSync();

/// [fixture] with its App Summary's [row] reading [kb]: the summary's line
/// that starts with `<row>:`, which the table above it never has.
String _withRow(String fixture, String row, int kb) {
  final line = RegExp(
    '^([ \\t]*${RegExp.escape(row)}:[ \\t]+)\\d+',
    multiLine: true,
  );
  expect(line.allMatches(fixture), hasLength(1), reason: row);
  return fixture.replaceFirstMapped(line, (m) => '${m[1]}$kb');
}

/// The fake device. adb shell on an older device ends lines with CR LF, so its
/// shell output does too. A `fail-<what>` file in the device's folder makes
/// that call fail.
///
/// - `pm list packages` lists the preview app when the device has
///   `installed`, and always a decoy whose name only starts with the app's, so
///   that only an exact line can count. `pm clear` answers `Success`, or
///   `Failed` with `fail-pm-clear`, with exit 0 either way, as an older
///   device's shell does.
/// - A dump is one shell call that writes the script's mark into the log, under
///   the tag `search60`, then dumps. It is numbered within the search whose
///   `start` the app's log last holds: `meminfo.<s>.<k>` is search s's k-th
///   dump in place of `meminfo`, and `slow-<s>-<k>` holds the seconds it
///   takes. Lines the app prints go into the log from `before-<s>-<k>` before
///   the mark, from `during-<s>-<k>` while it dumps, and from `after-<s>-<k>`
///   once it has returned, as the script checks the pid.
/// - The log is read with the mark's tag beside flutter's. The reads after
///   search s's k-th dump fail, as many as `fail-read-after-<s>-<k>` holds.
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
if [ "$*" = devices ]; then cat "$dev/devices"; exit 0; fi
[ "$serial" = fake-1 ] || { echo "adb: device '$serial' not found" >&2; exit 1; }
case "$*" in
  'logcat -c') [ ! -e "$dev/fail-logcat-c" ] || exit 1 ;;
  'logcat -b events -c') ;;
  'logcat -d -v threadtime -s flutter search60')
    left=$(cat "$dev/fail-reads" 2> /dev/null || echo 0)
    if [ "$left" -gt 0 ]; then echo $((left - 1)) > "$dev/fail-reads"; offline; fi
    cat "$dev/flutter.log" 2> /dev/null || true ;;
  'logcat -d -b events') [ ! -e "$dev/fail-events-d" ] || offline; cat "$dev/events.log" ;;
  'logcat -d -v threadtime') [ ! -e "$dev/fail-main-d" ] || offline; cat "$dev/main.log" ;;
  "shell pidof $pkg")
    last=$(cat "$dev/last-dump" 2> /dev/null || true)
    if [ -n "$last" ] && [ -e "$dev/after-$last" ]; then
      cat "$dev/after-$last" >> "$dev/flutter.log"
      rm -f "$dev/after-$last"
    fi
    [ -s "$dev/pid" ] || exit 1; crlf < "$dev/pid" ;;
  "shell pm list packages $pkg")
    { [ ! -e "$dev/installed" ] || echo "package:$pkg"; echo "package:$pkg.decoy"; } | crlf ;;
  "shell pm clear $pkg")
    if [ -e "$dev/fail-pm-clear" ]; then printf 'Failed\r\n'; else printf 'Success\r\n'; fi ;;
  "shell log -t search60 'SEARCH60_DUMP "*"'; dumpsys meminfo $pkg")
    all=$*
    mark=${all#*SEARCH60_DUMP }
    mark=${mark%%\'*}
    s=$(grep -a 'PERF_SEARCH60 search=[0-9]* start' "$dev/flutter.log" 2> /dev/null | tail -n 1 |
      sed 's/.*search=\([0-9]*\) start.*/\1/')
    s=${s:-0}
    k=$(($(cat "$dev/dumps-$s" 2> /dev/null || echo 0) + 1))
    echo "$k" > "$dev/dumps-$s"
    echo "$s-$k" > "$dev/last-dump"
    [ ! -e "$dev/before-$s-$k" ] || cat "$dev/before-$s-$k" >> "$dev/flutter.log"
    printf '11-06 10:02:00.000 23456 23456 I search60: SEARCH60_DUMP %s\n' "$mark" >> "$dev/flutter.log"
    [ ! -e "$dev/slow-$s-$k" ] || /bin/sleep "$(cat "$dev/slow-$s-$k")"
    [ ! -e "$dev/during-$s-$k" ] || cat "$dev/during-$s-$k" >> "$dev/flutter.log"
    [ ! -e "$dev/fail-read-after-$s-$k" ] || cp "$dev/fail-read-after-$s-$k" "$dev/fail-reads"
    if [ ! -s "$dev/pid" ]; then echo "No process found for: $pkg" | crlf
    elif [ -e "$dev/meminfo.$s.$k" ]; then crlf < "$dev/meminfo.$s.$k"
    else crlf < "$dev/meminfo"; fi ;;
  'shell getprop ro.product.model') echo 'Fake "TV" 4K' | crlf ;;
  'shell getprop ro.build.version.sdk') echo 34 | crlf ;;
  'shell getprop ro.product.cpu.abi') echo arm64-v8a | crlf ;;
  'shell getprop ro.config.low_ram') echo true | crlf ;;
  'shell cat /proc/meminfo') printf 'MemTotal:        2030148 kB\nMemFree:          123456 kB\n' | crlf ;;
  "shell dumpsys activity exit-info $pkg")
    i=1
    while [ "$i" -le 45 ]; do printf 'exit-info line %d\t"quoted" \\ back\n' "$i"; i=$((i + 1)); done | crlf ;;
  "shell am force-stop $pkg") : > "$dev/pid" ;;
  *) echo "fake adb: unexpected call: $*" >&2; exit 65 ;;
esac
''';

/// The fake drive: plays `$FAKE_DEVICE/drive`, one action a line. `print` adds
/// a flutter line to logcat, logged as `print` with the time before the line
/// is in the log and as `shown` with a time after it is, `pid` restarts the
/// app's process under another pid, `reads` waits until the script has begun that
/// many reads of the log since the last line (a minute at most), so the read
/// before the last one saw it, `hang` never ends by itself, and `reader`
/// starts a child that outlives the drive, as `flutter drive
/// --keep-app-running` leaves its device-log reader running. Its start and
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
      printf '%s print %s\n' "$at" "${action#print }" >> "$dev/calls"
      printf '%s shown %s\n' "$(now)" "${action#print }" >> "$dev/calls" ;;
    'pid '*) printf '%s\n' "${action#pid }" > "$dev/pid"; printf '%s pid %s\n' "$(now)" "${action#pid }" >> "$dev/calls" ;;
    'sleep '*) /bin/sleep "${action#sleep }" ;;
    'reads '*)
      for _ in $(seq 600); do
        read=$(awk '/ shown /{n=0} / logcat -d -v threadtime -s flutter search60$/{n++} END{print n+0}' "$dev/calls")
        [ "$read" -lt "${action#reads }" ] || break
        /bin/sleep 0.1
      done ;;
    reader) /bin/sleep 300 > /dev/null 2>&1 & echo $! > "$dev/reader_pid" ;;
    'hang '*)
      trap 'term; kill $! 2> /dev/null; exit 143' TERM
      /bin/sleep "${action#hang }" & wait $!
      exit 0 ;;
    'exit '*) exit "${action#exit }" ;;
  esac
done < "$dev/drive"
''';

/// The fake `python3`: an http.server alone, which serves nothing. Asked for
/// port 0 it picks one, as the real one's system does: [_firstPort], then the
/// next. It logs its call with its time, notes `<port> <pid>` in `servers`,
/// says which port it is serving on as the real one does, then waits until it
/// is sent TERM, which it logs as `server-term <port>`. With `serve-fails` it
/// ends as the real one does when it can't bind. Any other call fails
/// unlogged, so that lib.sh's clock falls back to perl.
const _fakePython = r'''#!/usr/bin/env bash
set -u
dev=$FAKE_DEVICE
now() { /usr/bin/perl -MTime::HiRes=time -e 'printf "%.3f", time'; }
port='' previous=''
for arg in "$@"; do
  [ "$previous" != http.server ] || port=$arg
  previous=$arg
done
[ -n "$port" ] || exit 1
printf '%s python3 %s\n' "$(now)" "$*" >> "$dev/calls"
touch "$dev/servers"
[ "$port" != 0 ] || port=$((49500 + $(wc -l < "$dev/servers")))
printf '%s %s\n' "$port" "$$" >> "$dev/servers"
if [ -e "$dev/serve-fails" ]; then
  echo 'Traceback (most recent call last):' >&2
  echo '  File "<frozen runpy>", line 198, in _run_module_as_main' >&2
  echo 'OSError: [Errno 48] Address already in use' >&2
  exit 1
fi
trap 'printf "%s server-term %s\n" "$(now)" "$port" >> "$dev/calls"; exit 0' TERM
echo "Serving HTTP on 127.0.0.1 port $port (http://127.0.0.1:$port/) ..."
while :; do /bin/sleep 1 & wait $!; done
''';

/// The port the fake `python3` serves on first; its next server has the next.
const _firstPort = 49500;

/// `sleep`, logged with its time and how long it was asked for, then waited for
/// in full by the real one.
const _loggedSleep = r'''#!/usr/bin/env bash
printf '%s sleep %s\n' "$(/usr/bin/perl -MTime::HiRes=time -e 'printf "%.3f", time')" "$*" >> "$FAKE_DEVICE/calls"
exec /bin/sleep "$@"
''';

/// `dart`, logged: the script's parser calls run the real one.
const _loggedDart = r'''#!/usr/bin/env bash
printf '%s dart %s\n' "$(/usr/bin/perl -MTime::HiRes=time -e 'printf "%.3f", time')" "$*" >> "$FAKE_DEVICE/calls"
exec "$REAL_DART" "$@"
''';

/// The bash the tests run the script with, by its full path.
final _bash =
    (Process.runSync('bash', ['-c', 'command -v bash']).stdout as String)
        .trim();

/// The `dart` on PATH when the tests started.
final _realDart =
    (Process.runSync('bash', ['-c', 'command -v dart']).stdout as String)
        .trim();

/// Two devices attached: only fake-1 may be used.
const _devices =
    'List of devices attached\nfake-1\tdevice\nemulator-5556\tdevice\n\n';

/// The previous instance's force-stop by the drive and its death (pid 4321),
/// the run's own start, and one low-memory event.
const _quietEvents =
    '''
--------- beginning of events
11-06 10:00:00.100  1234  1300 I am_kill : [0,4321,$_pkg,0,stop $_pkg due to from pid 777]
11-06 10:00:00.120  1234  1300 I am_proc_died: [0,4321,$_pkg,0,19]
11-06 10:00:05.104  1234  1300 I am_proc_start: [0,12345,10123,$_pkg,top-activity,{$_pkg/dev.akash.skystream.MainActivity}]
11-06 10:00:30.230  1234  1300 I am_low_memory: 3
''';

/// The suite's lines.
const _mix =
    'PERF_SEARCH60 mix=offline skystream=30 cloudstream=20 nuvio=5 stremio=5 '
    'sections=93';
const _note =
    'SEARCH60_NOTE the mix is offline though COMPAT_SET is given: the set '
    'does not hold all five pinned CloudStream plugins, pinned or rebuilt';
const _undo =
    "SEARCH60_UNDO could not take back cloudstream's rows: Bad state: the "
    'store is gone';
const _engine = '{"usedMb":64,"totalMb":128,"maxMb":512}';

String _start(int n) => 'PERF_SEARCH60 search=$n start';
String _end(int n) => 'PERF_SEARCH60 search=$n end';
String _engineNone(int n) => 'PERF_SEARCH60 search=$n engine none';
const _done = 'PERF_SEARCH60 done';

/// A short run that finishes: two searches of about 3 s each.
const _shortRun = [
  'sleep 1',
  'print $_mix',
  'print PERF_SEARCH60 search=1 start',
  'sleep 3',
  'print PERF_SEARCH60 search=1 engine none',
  'print PERF_SEARCH60 search=1 end',
  'sleep 1',
  'print PERF_SEARCH60 search=2 start',
  'sleep 3',
  'print PERF_SEARCH60 search=2 engine none',
  'print PERF_SEARCH60 search=2 end',
  'print $_done',
  'exit 0',
];

/// A run whose search 1 ends through a hook around its second dump (the fake
/// `adb`'s `before-1-2`, `during-1-2` or `after-1-2`): the drive prints search
/// 1's start and, 8 s on, search 2's, which ends by itself, with a result line.
const _hookedRun = [
  'sleep 1',
  'print PERF_SEARCH60 mix=pinned skystream=30 cloudstream=20 nuvio=5 '
      'stremio=5 sections=88',
  'sleep 1',
  'print PERF_SEARCH60 search=1 start',
  'sleep 8',
  'print PERF_SEARCH60 search=2 start',
  'sleep 3',
  'print PERF_SEARCH60 search=2 engine none',
  'print PERF_SEARCH60 search=2 end',
  'print SEARCH60_RESULT search=2 sections=88 failed=1 cloudstreamFailed=1',
  'print PERF_SEARCH60 done',
  'exit 0',
];

/// One call the fakes logged: when, who (`adb`, `flutter`, `python3`, `dart`,
/// `sleep`, the drive's `print`, `shown` or `pid`, a `term` the drive
/// received, or a `server-term` a server received), and its arguments.
typedef _Call = ({double at, String who, String args});

/// A fake device, drive and servers for one run of the script. [before],
/// [during] and [after] hold the app's lines that go into the log around
/// search s's k-th dump, keyed `<s>-<k>` (the fake `adb`).
class _Rig {
  _Rig({
    List<String> drive = const [],
    Map<String, String> meminfoAt = const {},
    Map<String, List<String>> before = const {},
    Map<String, List<String>> during = const {},
    Map<String, List<String>> after = const {},
    Map<String, num> slow = const {},
    Map<String, int> failReadsAfter = const {},
    Set<String> marks = const {},
    Map<String, String> outDir = const {},
    String events = _quietEvents,
  }) : root = Directory.systemTemp.createTempSync('search60_') {
    final bin = Directory('${root.path}/bin')..createSync();
    Directory('${root.path}/dev').createSync();
    Directory('${root.path}/tmp').createSync();
    for (final (name, body) in [
      ('adb', _fakeAdb),
      ('flutter', _fakeFlutter),
      ('python3', _fakePython),
      ('dart', _loggedDart),
      ('sleep', _loggedSleep),
    ]) {
      File('${bin.path}/$name').writeAsStringSync(body);
      Process.runSync('chmod', ['+x', '${bin.path}/$name']);
    }
    for (final (name, body) in [
      ('devices', _devices),
      ('pid', '12345\n'),
      ('meminfo', _fixture('meminfo_api34.txt')),
      ('events.log', events),
      ('main.log', '--------- beginning of main\n'),
      ('drive', drive.map((a) => '$a\n').join()),
      ('calls', ''),
      ('flutter.log', ''),
    ]) {
      File('${root.path}/dev/$name').writeAsStringSync(body);
    }
    meminfoAt.forEach(
      (at, text) =>
          File('${root.path}/dev/meminfo.$at').writeAsStringSync(text),
    );
    slow.forEach(
      (at, s) => File('${root.path}/dev/slow-$at').writeAsStringSync('$s\n'),
    );
    failReadsAfter.forEach(
      (at, reads) =>
          File('${root.path}/dev/fail-read-after-$at')
              .writeAsStringSync('$reads\n'),
    );
    for (final (moment, hooks) in [
      ('before', before),
      ('during', during),
      ('after', after),
    ]) {
      hooks.forEach(
        (at, lines) => File('${root.path}/dev/$moment-$at').writeAsStringSync(
          [
            for (final (i, line) in lines.indexed)
              '11-06 10:01:${'$i'.padLeft(2, '0')}.000 12345 12367 I flutter : '
                  '$line\n',
          ].join(),
        ),
      );
    }
    for (final mark in marks) {
      File('${root.path}/dev/$mark').createSync();
    }
    if (outDir.isNotEmpty) {
      Directory(dir).createSync();
      outDir.forEach((n, body) => File('$dir/$n').writeAsStringSync(body));
    }
    Directory(set).createSync();
    File('$set/fetched.json').writeAsStringSync('{"plugins": []}\n');
  }

  final Directory root;

  String get dir => '${root.path}/perf';
  String get out => '$dir/search60.json';

  /// A fetched set's folder, as tool/compat/fetch.dart leaves one.
  String get set => '${root.path}/compat';

  /// Runs the script with [args] and [env], a SIGTERM as each [signalOn] text
  /// appears in turn in its output or the fakes' log, and stops it if it has
  /// not ended within [timeout]. After the tests, once the run has ended, what
  /// it left running is killed and the rig deleted.
  Future<_Run> run(
    List<String> args, {
    Map<String, String> env = const {},
    List<String> signalOn = const [],
    Duration timeout = const Duration(seconds: 120),
  }) {
    final run = _run(args, env, signalOn, timeout);
    addTearDown(() async {
      await run;
      _killLeftovers();
      root.deleteSync(recursive: true);
    });
    return run;
  }

  Future<_Run> _run(
    List<String> args,
    Map<String, String> env,
    List<String> signalOn,
    Duration timeout,
  ) async {
    final startedMs = DateTime.now().millisecondsSinceEpoch;
    final watch = Stopwatch()..start();
    final process = await Process.start(
      _bash,
      [_script, ...args],
      environment: {
        'PATH': '${root.path}/bin:${Platform.environment['PATH']}',
        'FAKE_DEVICE': '${root.path}/dev',
        'REAL_DART': _realDart,
        'TMPDIR': '${root.path}/tmp',
        'PERF_RUN_STARTED_MS': '',
        'PERF_KILL_GRACE_S': '',
        ...env,
      },
    );
    final out = StringBuffer();
    final err = StringBuffer();
    final outDone = process.stdout.transform(utf8.decoder).forEach(out.write);
    final errDone = process.stderr.transform(utf8.decoder).forEach(err.write);
    var ended = false;
    var signalled = 0;
    if (signalOn.isNotEmpty) {
      unawaited(() async {
        final calls = File('${root.path}/dev/calls');
        var callsFrom = 0;
        var errFrom = 0;
        for (final text in signalOn) {
          while (!ended) {
            final c = calls.existsSync() ? calls.readAsStringSync() : '';
            final e = '$err';
            if (c.indexOf(text, callsFrom) >= 0 ||
                e.indexOf(text, errFrom) >= 0) {
              callsFrom = c.length;
              errFrom = e.length;
              if (process.kill(ProcessSignal.sigterm)) signalled++;
              break;
            }
            await Future<void>.delayed(const Duration(milliseconds: 50));
          }
          if (ended) return;
        }
      }());
    }
    var timedOut = false;
    final code = await process.exitCode.timeout(
      timeout,
      onTimeout: () {
        timedOut = true;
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
    final took = watch.elapsed;
    final driveAlive = _alive(_pidIn('flutter_pid'));
    // A process the script ended may wait a moment to be reaped, and one that
    // is not yet reaped still answers kill -0.
    var readerAlive = _alive(_pidIn('reader_pid'));
    var serversAlive = _serversAlive();
    for (var i = 0; (readerAlive || serversAlive.isNotEmpty) && i < 30; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 100));
      readerAlive = _alive(_pidIn('reader_pid'));
      serversAlive = _serversAlive();
    }
    await Future.wait([outDone, errDone])
        .timeout(const Duration(seconds: 5), onTimeout: () => <void>[]);
    return _Run(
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
      serversAlive,
      signalled,
    );
  }

  String? _pidIn(String name) {
    final file = File('${root.path}/dev/$name');
    return file.existsSync() ? file.readAsStringSync().trim() : null;
  }

  bool _alive(String? pid) =>
      pid != null && Process.runSync('kill', ['-0', pid]).exitCode == 0;

  /// Each server the fake python3 started, as `<port> <pid>`.
  List<String> get _servers {
    final file = File('${root.path}/dev/servers');
    return file.existsSync() ? file.readAsLinesSync() : const [];
  }

  /// The ports whose server is still running.
  List<String> _serversAlive() => [
    for (final server in _servers)
      if (_alive(server.split(' ').last)) server.split(' ').first,
  ];

  /// Kills a drive, its children, a reader and the servers the script left
  /// running.
  void _killLeftovers() {
    if (_pidIn('flutter_pid') case final pid? when _alive(pid)) {
      Process.runSync('pkill', ['-KILL', '-P', pid]);
      Process.runSync('kill', ['-KILL', pid]);
    }
    for (final pid in [
      _pidIn('reader_pid'),
      for (final server in _servers) server.split(' ').last,
    ]) {
      if (_alive(pid)) Process.runSync('kill', ['-KILL', pid!]);
    }
  }
}

/// One finished run.
class _Run {
  _Run(
    this.rig,
    this.exitCode,
    this.stdout,
    this.stderr,
    this.took,
    this.startedMs,
    this.driveAlive,
    this.readerAlive,
    this.serversAlive,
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

  /// Whether the child the drive's `reader` started was still running once
  /// the script had ended.
  final bool readerAlive;

  /// The ports whose server was still running once the script had ended.
  final List<String> serversAlive;

  /// How many SIGTERMs the run's `signalOn` texts sent and were delivered.
  final int signalledOn;

  Map<String, Object?> get json =>
      jsonDecode(File(rig.out).readAsStringSync()) as Map<String, Object?>;

  List<Map<String, Object?>> get searches =>
      (json['searches']! as List<Object?>).cast<Map<String, Object?>>();

  /// Search [n]'s entry in the file.
  Map<String, Object?> search(int n) =>
      searches.singleWhere((s) => s['search'] == n);

  /// Search [n]'s samples, in order.
  List<Map<String, Object?>> samples(int n) =>
      (search(n)['samples']! as List<Object?>).cast<Map<String, Object?>>();

  /// Search [n]'s dropped dumps: none when the file has no `dropped` for it.
  List<Map<String, Object?>> dropped(int n) => switch (search(n)['dropped']) {
    final List<Object?> list => list.cast<Map<String, Object?>>(),
    _ => const [],
  };

  List<_Call> get calls => [
    for (final line in File('${rig.root.path}/dev/calls').readAsLinesSync())
      if (RegExp(r'^(\S+) (\S+) ?(.*)$').firstMatch(line) case final m?)
        (at: double.parse(m[1]!), who: m[2]!, args: m[3]!),
  ];

  List<String> get adbCalls => [
    for (final c in calls)
      if (c.who == 'adb') c.args,
  ];

  /// Every dump of the app, in order: one shell call that writes its mark into
  /// the log, then runs `dumpsys meminfo`.
  List<_Call> get dumps => [
    for (final c in calls)
      if (c.who == 'adb' && _dump.hasMatch(c.args)) c,
  ];

  /// Each dump's mark, `<n>-<k>`, in order.
  List<String> get marks => [
    for (final d in dumps) _dump.firstMatch(d.args)![1]!,
  ];

  /// When the drive printed [line]: a time before the line is in the log.
  double printed(String line) => calls
      .firstWhere(
        (c) => c.who == 'print' && c.args == line,
        orElse: () => fail('the drive never printed "$line"'),
      )
      .at;

  /// A time after [line], which the drive printed, is in the log.
  double shown(String line) => calls
      .firstWhere(
        (c) => c.who == 'shown' && c.args == line,
        orElse: () => fail('the drive never printed "$line"'),
      )
      .at;

  /// The index in [calls] of the [nth] call that, written as `who args`, ends
  /// with [suffix].
  int indexOf(String suffix, {int nth = 1}) {
    var seen = 0;
    for (final (i, c) in calls.indexed) {
      if ('${c.who} ${c.args}'.endsWith(suffix) && ++seen == nth) return i;
    }
    fail('no call #$nth ending with "$suffix" in:\n${calls.join('\n')}');
  }

  /// The files in the out folder.
  Set<String> get files => {
    for (final f in Directory(rig.dir).listSync()) f.uri.pathSegments.last,
  };

  /// What the script left in its TMPDIR.
  List<String> get leftovers => [
    for (final f in Directory('${rig.root.path}/tmp').listSync()) f.path,
  ];

  String get why => 'exit $exitCode\nstderr:\n$stderr';
}

/// The command lines and environments the script refuses, each with what it
/// says. A `{root}` in an argument is the rig's own folder, whose `tmp` holds
/// no fetched.json.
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
    'set that is no folder',
    ['--serial', 'fake-1', '--set', '{root}/nowhere'],
    "--set needs the fetched set's folder, and {root}/nowhere is not a folder",
    <String, String>{},
  ),
  (
    'set with no fetched.json',
    ['--serial', 'fake-1', '--set', '{root}/tmp'],
    'holds no fetched.json',
    <String, String>{},
  ),
  (
    'word kill grace',
    ['--serial', 'fake-1'],
    'PERF_KILL_GRACE_S needs a whole number of seconds above 0, not soon',
    {'PERF_KILL_GRACE_S': 'soon'},
  ),
];

void main() {
  final runs = <String, Future<_Run>>{};
  late final _Rig completeRig;
  setUpAll(() {
    // Run alone into a folder that holds what an earlier search60 left, with
    // the fetched set, on a device that holds the preview app. Search 1's
    // second dump is its peak and takes 4 s; its first holds the run's largest
    // Java heap at a lower PSS. Search 2's second dump is 2 MB above search
    // 1's peak. Each search lasts a cadence longer than its cases need, so a
    // busy machine still leaves a dump to spare.
    completeRig = _Rig(
      drive: [
        'sleep 1',
        'print $_note',
        'print $_mix',
        'sleep 1',
        'print ${_start(1)}',
        'sleep 11',
        'print PERF_SEARCH60 search=1 engine $_engine',
        'print ${_end(1)}',
        'print SEARCH60_RESULT search=1 sections=93 failed=1 '
            'cloudstreamFailed=1 tmdb=results tmdbHits=20 maxGapMs=142.317',
        'sleep 3',
        'print ${_start(2)}',
        'sleep 7',
        'print ${_engineNone(2)}',
        'print ${_end(2)}',
        'print SEARCH60_RESULT search=2 sections=93 failed=2 '
            'cloudstreamFailed=1 tmdb=none tmdbHits=0 maxGapMs=97.5',
        'print $_done',
        // The suite's clean-up, after done. It lasts until the script has begun
        // to wait for the drive, however late a busy machine lets it see done.
        'reads 2',
        'print $_undo',
        'exit 0',
      ],
      meminfoAt: {
        '1.1': _withRow(_fixture('meminfo_api34.txt'), 'Java Heap', 20000),
        '1.2': _fixture('meminfo_api28.txt'),
        '2.2': _withRow(_fixture('meminfo_api28.txt'), 'TOTAL', 100813),
      },
      slow: {'1-2': 4},
      marks: {'installed'},
      outDir: {
        'run.json': '{"startedAtMs": 1}\n',
        'search60.json': '{"searches": []}\n',
        'search60.json.partial': '{"sear',
        'meminfo-search60-1-9.txt': 'an earlier run\n',
      },
    );
    runs['complete'] = completeRig.run([
      '--serial',
      'fake-1',
      '--set',
      completeRig.set,
      '--out',
      completeRig.out,
    ]);
    // Search 1's end reaches the log after the read before its second dump and
    // before that dump's mark: the dump began after the end. It would be the
    // run's largest. Then search 2, a result line for it alone, and done. The
    // folder is run_android.sh's: its run.json, and the memory tour's file and
    // dumps beside an earlier search60's dumps.
    final endBefore = _Rig(
      drive: _hookedRun,
      before: {
        '1-2': [_engineNone(1), _end(1)],
      },
      meminfoAt: {'1.2': _fixture('meminfo_api28.txt')},
      outDir: {
        'run.json': '{"startedAtMs": 1700000000000}\n',
        'memory_tour.json': '{"peakPssKb": 1}\n',
        'meminfo-3.txt': 'the memory tour\n',
        'meminfo-home.txt': 'the memory tour\n',
        'meminfo-search60-1-1.txt': 'an earlier run\n',
        'meminfo-search60-2-9.txt': 'an earlier run\n',
      },
    );
    runs['end before'] = endBefore.run(
      ['--serial', 'fake-1', '--out', endBefore.out],
      env: {'PERF_RUN_STARTED_MS': '1700000000000'},
    );
    // Search 1's end comes while its second dump runs, and, in the next rig,
    // once that dump has returned, as the script checks the pid (the review's
    // probe): both dumps began before the end.
    for (final (name, during, after) in [
      (
        'end during',
        {
          '1-2': [_engineNone(1), _end(1)],
        },
        const <String, List<String>>{},
      ),
      (
        'end after',
        const <String, List<String>>{},
        {
          '1-2': [_engineNone(1), _end(1)],
        },
      ),
    ]) {
      final rig = _Rig(
        drive: _hookedRun,
        during: during,
        after: after,
        meminfoAt: {'1.2': _fixture('meminfo_api28.txt')},
      );
      runs[name] = rig.run(['--serial', 'fake-1', '--out', rig.out]);
    }
    // As 'end before', but the five reads after that dump fail, about 2.5 s,
    // longer than the 2 s after which the next dump would be due.
    final readFails = _Rig(
      drive: _hookedRun,
      before: {
        '1-2': [_engineNone(1), _end(1)],
      },
      meminfoAt: {'1.2': _fixture('meminfo_api28.txt')},
      failReadsAfter: {'1-2': 5},
    );
    runs['read fails'] = readFails.run([
      '--serial',
      'fake-1',
      '--out',
      readFails.out,
    ]);
    // Every read after search 2's first dump fails, to the run's end: no read
    // ever holds that dump's mark (Ruling 2K-55).
    final neverRead = _Rig(drive: _shortRun, failReadsAfter: {'2-1': 100000});
    runs['never read'] = neverRead.run([
      '--serial',
      'fake-1',
      '--out',
      neverRead.out,
    ]);
    // No --set, and the preview app is not installed: the device lists only a
    // decoy whose name starts with its. The drive fails during search 2.
    // Search 1 runs 7 s, so that its first dump begins, and its mark lands,
    // before its end even under load (Ruling 2K-60).
    final ended = _Rig(
      drive: [
        'sleep 1',
        'print $_mix',
        'print ${_start(1)}',
        'sleep 7',
        'print ${_engineNone(1)}',
        'print ${_end(1)}',
        // TMDB's status, its hits and the gap malformed: F holds null for
        // each, and stays JSON.
        'print SEARCH60_RESULT search=1 sections=93 failed=0 '
            'cloudstreamFailed=0 tmdb=cut-short tmdbHits=-1 maxGapMs=1e3',
        'sleep 1',
        'print ${_start(2)}',
        'sleep 3',
        'exit 1',
      ],
    );
    runs['ended'] = ended.run(['--serial', 'fake-1', '--out', ended.out]);
    // Search 2's first dump has no App Summary.
    final unreadable = _Rig(
      drive: _shortRun,
      meminfoAt: {'2.1': _fixture('lmk_logcat.txt')},
    );
    runs['unreadable'] = unreadable.run([
      '--serial',
      'fake-1',
      '--out',
      unreadable.out,
    ]);
    // The app's process restarts under another pid during search 1, and the
    // drive carries on until it is stopped.
    final lost = _Rig(
      drive: [
        'sleep 1',
        'print $_mix',
        'print ${_start(1)}',
        'sleep 3',
        'pid 23456',
        'hang 60',
      ],
    );
    runs['lost'] = lost.run(['--serial', 'fake-1', '--out', lost.out]);
    // Search 2 starts while search 1 is still in progress.
    final order = _Rig(
      drive: [
        'sleep 1',
        'print $_mix',
        'print ${_start(1)}',
        'sleep 3',
        'print ${_start(2)}',
        'hang 60',
      ],
    );
    runs['order'] = order.run(['--serial', 'fake-1', '--out', order.out]);
    // A drive that never gets past search 1, and leaves a reader running.
    final deadline = _Rig(
      drive: [
        'sleep 1',
        'reader',
        'print $_mix',
        'print ${_start(1)}',
        'hang 60',
      ],
    );
    runs['deadline'] = deadline.run([
      '--serial',
      'fake-1',
      '--out',
      deadline.out,
      '--deadline-s',
      '6',
    ]);
    final interrupted = _Rig(
      drive: [
        'sleep 1',
        'reader',
        'print $_mix',
        'print ${_start(1)}',
        'hang 60',
      ],
    );
    runs['interrupted'] = interrupted.run(
      [
        '--serial',
        'fake-1',
        '--set',
        interrupted.set,
        '--out',
        interrupted.out,
      ],
      signalOn: const ['dumpsys meminfo'],
    );
    final clearFails = _Rig(
      drive: _shortRun,
      marks: {'installed', 'fail-pm-clear'},
    );
    runs['clear fails'] = clearFails.run([
      '--serial',
      'fake-1',
      '--out',
      clearFails.out,
    ]);
    final serveFails = _Rig(
      drive: _shortRun,
      marks: {'serve-fails', 'installed'},
    );
    runs['serve fails'] = serveFails.run([
      '--serial',
      'fake-1',
      '--set',
      serveFails.set,
      '--out',
      serveFails.out,
    ]);
    // --package names the production app, on a device that holds the preview
    // app. The fake answers nothing for the production app, so the run ends
    // with no pid to read.
    final otherPackage = _Rig(drive: _shortRun, marks: {'installed'});
    runs['other package'] = otherPackage.run([
      '--serial',
      'fake-1',
      '--package',
      'dev.akash.skystream',
      '--out',
      otherPackage.out,
    ]);
    // The events log holds a low-memory kill of the app's own pid, which the
    // fake's pid outlives.
    final killed = _Rig(
      drive: _shortRun,
      events:
          '$_quietEvents'
          '11-06 10:00:40.000  1234  1300 I am_kill : [0,12345,$_pkg,945,lmk]\n',
    );
    runs['killed'] = killed.run(['--serial', 'fake-1', '--out', killed.out]);
    // The events log, then the main log, cannot be read at the end.
    for (final (name, mark) in [
      ('no events', 'fail-events-d'),
      ('no main', 'fail-main-d'),
    ]) {
      final rig = _Rig(drive: _shortRun, marks: {mark});
      runs[name] = rig.run(['--serial', 'fake-1', '--out', rig.out]);
    }
    // Search 2's end reaches the log before its first dump's mark, and the
    // search prints nothing more: its only dump is dropped.
    final onlyDropped = _Rig(
      drive: [
        'sleep 1',
        'print $_mix',
        'print ${_start(1)}',
        'sleep 3',
        'print ${_engineNone(1)}',
        'print ${_end(1)}',
        'sleep 1',
        'print ${_start(2)}',
        'sleep 3',
        'print $_done',
        'exit 0',
      ],
      before: {
        '2-1': [_engineNone(2), _end(2)],
      },
    );
    runs['only dropped'] = onlyDropped.run([
      '--serial',
      'fake-1',
      '--out',
      onlyDropped.out,
    ]);
    // The app's process restarts after the last dump, once search 2 has ended
    // and before done.
    final lostAtEnd = _Rig(
      drive: [
        'sleep 1',
        'print $_mix',
        'print ${_start(1)}',
        'sleep 3',
        'print ${_engineNone(1)}',
        'print ${_end(1)}',
        'sleep 1',
        'print ${_start(2)}',
        'sleep 3',
        'print ${_engineNone(2)}',
        'print ${_end(2)}',
        'sleep 1',
        'pid 23456',
        'print $_done',
        'exit 0',
      ],
    );
    runs['lost at end'] = lostAtEnd.run([
      '--serial',
      'fake-1',
      '--out',
      lostAtEnd.out,
    ]);
    // Run alone, into a folder that holds the memory tour's dump.
    final foreign = _Rig(
      drive: _shortRun,
      outDir: {
        'run.json': '{"startedAtMs": 1}\n',
        'meminfo-3.txt': 'the memory tour\n',
      },
    );
    runs['foreign'] = foreign.run(['--serial', 'fake-1', '--out', foreign.out]);
    final help = _Rig();
    runs['help'] = help.run(['--help']);
    for (final (name, args, _, env) in _usageErrors) {
      final rig = _Rig(drive: _shortRun);
      runs[name] = rig.run([
        for (final arg in args) arg.replaceAll('{root}', rig.root.path),
        '--out',
        rig.out,
      ], env: env);
    }
  });

  test('it serves the fixture, and with --set the set, each on a port the '
      'system picks, passes the drive their addresses at 10.0.2.2, and stops '
      'both at its end', () async {
    final t = await runs['complete']!;
    expect(t.exitCode, 0, reason: t.why);
    final servers = [
      for (final c in t.calls)
        if (c.who == 'python3') c.args,
    ];
    expect(servers, [
      '-u -m http.server 0 --bind 127.0.0.1 --directory '
          '${Directory.current.path}/packages/cs3_engine/engine/test-fixtures',
      '-u -m http.server 0 --bind 127.0.0.1 --directory ${t.rig.set}',
    ], reason: 'port 0: the system picks a free one (plan 3I, Task 3I-3)');
    final drive = t.calls.where((c) => c.who == 'flutter').single;
    expect(
      drive.args,
      'drive --profile --flavor preview '
      '--dart-define=SKYSTREAM_CHANNEL=preview '
      '--dart-define=SKYSTREAM_NO_BACKGROUND_UPDATES=true '
      '--dart-define=CS3_TEST_EXTENSION='
      'http://10.0.2.2:$_firstPort/SkyStreamTest.cs3 '
      '--dart-define=COMPAT_SET=http://10.0.2.2:${_firstPort + 1} '
      '--no-dds --keep-app-running --driver test_driver/perf_driver.dart '
      '--target integration_test/perf/search60_test.dart -d fake-1',
    );
    final driveAt = t.calls.indexOf(drive);
    expect(
      t.calls.lastIndexWhere((c) => c.who == 'python3'),
      lessThan(driveAt),
      reason: 'both are served before the drive starts',
    );
    expect(
      t.calls.lastIndexWhere((c) => c.who == 'python3'),
      lessThan(t.calls.indexWhere((c) => c.who == 'adb')),
      reason: 'both are served before any device call (Ruling 2K-51, M3)',
    );
    // Both stopped at the end: after the drive's last line, each with TERM.
    final lastPrint = t.indexOf('print $_undo');
    for (final port in const [_firstPort, _firstPort + 1]) {
      expect(
        t.indexOf('server-term $port'),
        greaterThan(lastPrint),
        reason: 'the server on $port is stopped once the drive has ended',
      );
    }
    expect(t.serversAlive, isEmpty, reason: 'every server is stopped');
    // Without --set, the fixture alone, and no COMPAT_SET.
    final alone = await runs['ended']!;
    expect(
      [
        for (final c in alone.calls)
          if (c.who == 'python3') c.args,
      ],
      [
        '-u -m http.server 0 --bind 127.0.0.1 --directory '
            '${Directory.current.path}/packages/cs3_engine/engine/'
            'test-fixtures',
      ],
    );
    expect(
      alone.calls.where((c) => c.who == 'flutter').single.args,
      allOf(
        contains(
          '--dart-define=CS3_TEST_EXTENSION='
          'http://10.0.2.2:$_firstPort/SkyStreamTest.cs3 ',
        ),
        isNot(contains('COMPAT_SET')),
      ),
    );
    expect(alone.serversAlive, isEmpty);
  });

  test("between a search's start and end it saves dumps back to back, each "
      'starting at least 2 s after the last', () async {
    final t = await runs['complete']!;
    expect(t.exitCode, 0, reason: t.why);
    // Each start as the drive printed it, before it was in the log, and each
    // end once it was in the log.
    final starts = [t.printed(_start(1)), t.printed(_start(2))];
    final ends = [t.shown(_end(1)), t.shown(_end(2))];
    // A search's dumps are those after its start, up to the next search's.
    // The first of them, as many as the search has samples, are its samples,
    // each begun before its end was in the log. After them comes at most one
    // more: a dump begun once the end was in the log, ahead of the read that
    // would have shown it, whose mark the end precedes, which is no sample
    // (Review Focus 4). So no dump comes before search 1, and none between the
    // searches or after search 2 but that one.
    expect(t.dumps.first.at, greaterThan(starts[0]), reason: t.why);
    final bySearch = {
      for (final n in [1, 2])
        n: [
          for (final dump in t.dumps)
            if (dump.at > starts[n - 1] && (n == 2 || dump.at < starts[1]))
              dump.at,
        ],
    };
    for (final n in [1, 2]) {
      final kept = t.samples(n).length;
      expect(
        bySearch[n]!.length - kept,
        inInclusiveRange(0, 1),
        reason: 'search $n took ${bySearch[n]!.length} dumps for $kept samples',
      );
      for (final at in bySearch[n]!.take(kept)) {
        expect(
          at,
          lessThan(ends[n - 1]),
          reason: 'a sample of search $n began after its end was in the log',
        );
      }
    }
    expect(t.samples(1), hasLength(greaterThanOrEqualTo(3)), reason: t.why);
    expect(t.samples(2), hasLength(greaterThanOrEqualTo(2)), reason: t.why);
    // Each dump's mark names its search and its place in it, in order.
    expect(t.marks, [
      for (final n in [1, 2])
        for (var k = 1; k <= bySearch[n]!.length; k++) '$n-$k',
    ]);
    // The fakes note each dump as their process starts, a moment after the
    // script read its clock, and a busy machine slows that start-up unevenly:
    // so the dumps' own times are held to 1.5 s apart, and the script's clock
    // to the 2000 ms exactly, below.
    final all = t.dumps.map((d) => d.at).toList();
    for (var i = 1; i < all.length; i++) {
      expect(
        all[i] - all[i - 1],
        greaterThanOrEqualTo(1.5),
        reason:
            'dump ${i + 1} began ${(all[i] - all[i - 1]).toStringAsFixed(2)}'
            ' s after the one before',
      );
    }
    // Back to back: a dump begins as soon as it may, 2 s after the last began.
    for (final at in bySearch.values) {
      for (var i = 1; i < at.length; i++) {
        final gap = at[i] - at[i - 1];
        // Search 1's second dump takes 4 s: the next is held by the script's
        // own clock, below.
        if (identical(at, bySearch[1]) && i == 2) continue;
        expect(
          gap,
          lessThan(3.5),
          reason:
              'dump ${i + 1} of its search began '
              '${gap.toStringAsFixed(2)} s after the one before',
        );
      }
    }
    // Its own clock agrees, exactly: each sample's time is 2000 ms or more
    // after the last's.
    for (final n in [1, 2]) {
      final at = [for (final s in t.samples(n)) s['atMs']! as int];
      expect(at.first, greaterThanOrEqualTo(0));
      for (var i = 1; i < at.length; i++) {
        expect(at[i] - at[i - 1], greaterThanOrEqualTo(2000), reason: '$at');
      }
    }
    // After a dump that took longer than 2 s, search 1's second (4 s), the next
    // begins at once: about 4 s after the slow one began, by the script's own
    // clock. One that waited 2 s after the slow one ended would begin 6 s or
    // more after it (Ruling 2K-51, M4).
    final first = [for (final s in t.samples(1)) s['atMs']! as int];
    expect(
      first[2] - first[1],
      allOf(greaterThanOrEqualTo(4000), lessThan(6000)),
      reason: '$first',
    );
    // The log is read between dumps, and the pid checked right after each:
    // the script's next adb call, whatever the drive printed meanwhile.
    for (final (i, dump) in t.dumps.indexed) {
      final k = t.calls.indexOf(dump);
      expect(
        t.calls.skip(k + 1).firstWhere((c) => c.who == 'adb').args,
        '-s fake-1 shell pidof $_pkg',
        reason: 'the pid is checked right after dump ${i + 1}',
      );
      if (i + 1 < t.dumps.length) {
        expect(
          t.calls
              .sublist(k, t.calls.indexOf(t.dumps[i + 1]))
              .where(
                (c) => c.args.endsWith(
                  'logcat -d -v threadtime -s flutter search60',
                ),
              ),
          isNotEmpty,
          reason: 'the log is read between dumps ${i + 1} and ${i + 2}',
        );
      }
    }
  });

  test("search60.json holds every sample with its time, each search's peak "
      'and the Java heap at that peak, the engine lines, the mix and the '
      'kills', () async {
    final t = await runs['complete']!;
    expect(t.exitCode, 0, reason: t.why);
    final json = t.json;
    expect(
      {
        for (final key in json.keys)
          if (key != 'searches' && key != 'exitInfo') key: json[key],
      },
      {
        'package': _pkg,
        'pid': 12345,
        'device': {
          'model': 'Fake "TV" 4K',
          'sdk': 34,
          'abi': 'arm64-v8a',
          'lowRam': true,
          'totalRamMb': 1982,
        },
        'mix': 'offline',
        'sections': 93,
        'notes': [_note.substring('SEARCH60_NOTE '.length)],
        'killLines': <Object?>[],
        'lowMemoryEvents': 1,
        'processLost': false,
      },
    );
    expect(json['exitInfo'], [
      for (var i = 1; i <= 40; i++) 'exit-info line $i\t"quoted" \\ back',
    ]);
    // Search 1: the first dump holds the largest Java heap at a lower PSS, so
    // the heap at the peak is the second dump's, not the largest.
    final first = t.samples(1);
    expect(first.length, greaterThanOrEqualTo(3), reason: t.why);
    expect(first.take(3).toList(), [
      {
        'atMs': isA<int>(),
        'file': 'meminfo-search60-1-1.txt',
        'totalPssKb': 34805,
        'javaHeapKb': 20000,
      },
      {
        'atMs': isA<int>(),
        'file': 'meminfo-search60-1-2.txt',
        'totalPssKb': 98765,
        'javaHeapKb': 12345,
      },
      {
        'atMs': isA<int>(),
        'file': 'meminfo-search60-1-3.txt',
        'totalPssKb': 34805,
        'javaHeapKb': 6804,
      },
    ]);
    // A busy machine can begin a search's last dump just after its end reached
    // the log, a dump the file keeps under `dropped` (the cadence case): the
    // search is checked without it.
    Map<String, Object?> kept(int n) => {...t.search(n)}..remove('dropped');
    expect(kept(1), {
      'search': 1,
      'samples': first,
      'peakPssKb': 98765,
      'peakJavaHeapKb': 12345,
      'engine': {'usedMb': 64, 'totalMb': 128, 'maxMb': 512},
      'result': {
        'sections': 93,
        'failed': 1,
        'cloudstreamFailed': 1,
        'tmdb': 'results',
        'tmdbHits': 20,
        'maxGapMs': 142.317,
      },
    });
    final second = t.samples(2);
    expect(second.length, greaterThanOrEqualTo(2), reason: t.why);
    expect(second[1], {
      'atMs': isA<int>(),
      'file': 'meminfo-search60-2-2.txt',
      'totalPssKb': 100813,
      'javaHeapKb': 12345,
    });
    expect(kept(2), {
      'search': 2,
      'samples': second,
      'peakPssKb': 100813,
      'peakJavaHeapKb': 12345,
      'engine': null,
      'result': {
        'sections': 93,
        'failed': 2,
        'cloudstreamFailed': 1,
        'tmdb': 'none',
        'tmdbHits': 0,
        'maxGapMs': 97.5,
      },
    });
    final dropped = [...t.dropped(1), ...t.dropped(2)];
    for (final n in [1, 2]) {
      expect(t.dropped(n).length, lessThanOrEqualTo(1), reason: t.why);
    }
    // Each dump's file is its raw dump, beside the out file.
    for (final dump in [...first, ...second, ...dropped]) {
      final file = File('${t.rig.dir}/${dump['file']}');
      expect(file.existsSync(), isTrue, reason: '${dump['file']}');
    }
    expect(
      File('${t.rig.dir}/meminfo-search60-1-2.txt').readAsStringSync(),
      _fixture('meminfo_api28.txt'),
    );
    expect(t.files, {
      'run.json',
      'search60.json',
      for (final dump in [...first, ...second, ...dropped])
        dump['file']! as String,
    }, reason: 'the earlier run\'s files are gone, its .partial and dump too');
    expect(t.leftovers, isEmpty);
  });

  test("a sample taken after end is not that search's", () async {
    final t = await runs['end before']!;
    expect(t.exitCode, 0, reason: t.why);
    // Search 1's end precedes its second dump's mark in the log: that dump
    // began after the end. It is no sample, and its 98765 KB, the run's
    // largest, is no peak. Its raw file and its figure stay, as dropped.
    expect(t.samples(1), [
      {
        'atMs': isA<int>(),
        'file': 'meminfo-search60-1-1.txt',
        'totalPssKb': 34805,
        'javaHeapKb': 6804,
      },
    ]);
    expect(t.search(1)['peakPssKb'], 34805);
    expect(t.dropped(1), [
      {
        'atMs': isA<int>(),
        'file': 'meminfo-search60-1-2.txt',
        'totalPssKb': 98765,
        'javaHeapKb': 12345,
        'why': 'end before its mark',
      },
    ]);
    expect(
      File('${t.rig.dir}/meminfo-search60-1-2.txt').readAsStringSync(),
      _fixture('meminfo_api28.txt'),
    );
    expect(
      t.stderr,
      contains(
        'search 1: its end came before the mark of meminfo-search60-1-2.txt, '
        'so that dump is no sample',
      ),
    );
    // No dump begins once the end is in the log, until search 2 starts.
    final next = t.calls.indexOf(
      t.calls.firstWhere((c) => c.who == 'print' && c.args == _start(2)),
    );
    expect(
      t.calls
          .sublist(t.calls.indexOf(t.dumps[1]) + 1, next)
          .where((c) => c.who == 'adb' && _dump.hasMatch(c.args)),
      isEmpty,
      reason: t.calls.join('\n'),
    );
    // Search 2 ends by itself, 3 s on: a busy machine can begin its second
    // dump just after that end, which is dropped by the same rule. Its first
    // dump is its sample either way.
    expect(t.samples(2), isNotEmpty);
    expect(t.search(2)['peakPssKb'], 34805);
    expect(t.dropped(2).length, lessThanOrEqualTo(1), reason: t.why);
  });

  // Ruling 2K-51 (I1): a dump that began before the end is its search's
  // sample, whenever the end came after it began. It carries the search's
  // height, which Ruling 2K-12 places at its end.
  for (final (name, moment) in [
    ('end during', 'came while it ran'),
    ('end after', 'came once it had returned, as the pid was checked'),
  ]) {
    test('a dump that the end $moment is its search\'s sample', () async {
      final t = await runs[name]!;
      expect(t.exitCode, 0, reason: t.why);
      expect(t.samples(1), [
        {
          'atMs': isA<int>(),
          'file': 'meminfo-search60-1-1.txt',
          'totalPssKb': 34805,
          'javaHeapKb': 6804,
        },
        {
          'atMs': isA<int>(),
          'file': 'meminfo-search60-1-2.txt',
          'totalPssKb': 98765,
          'javaHeapKb': 12345,
        },
      ]);
      expect(
        (t.search(1)['peakPssKb'], t.search(1)['peakJavaHeapKb']),
        (98765, 12345),
      );
      expect(t.search(1).containsKey('dropped'), isFalse);
      // Search 1's alone: search 2, which ends by itself, can drop a last
      // dump begun just after its end on a busy machine.
      expect(t.stderr, isNot(contains('search 1: its end came before')));
    });
  }

  // Ruling 2K-51 (M2): a read that fails settles nothing, so the dump waits for
  // a read that holds its mark, and is judged by the log's order then.
  test('a log read that fails keeps a dump waiting, and the next read settles '
      'it by the log\'s order', () async {
    final t = await runs['read fails']!;
    expect(t.exitCode, 0, reason: t.why);
    expect(
      'could not read logcat'.allMatches(t.stderr),
      hasLength(1),
      reason: 'said once, for the five failures in a row\n${t.why}',
    );
    expect(t.samples(1), hasLength(1), reason: t.why);
    expect(t.search(1)['peakPssKb'], 34805);
    expect(t.dropped(1), [
      {
        'atMs': isA<int>(),
        'file': 'meminfo-search60-1-2.txt',
        'totalPssKb': 98765,
        'javaHeapKb': 12345,
        'why': 'end before its mark',
      },
    ]);
    // Six reads after the dump: the five that failed, about 2.5 s, past the
    // 2 s after which the next dump would have been due, and the one that
    // settled it, with no dump between them.
    final at = t.calls.indexOf(t.dumps[1]);
    final reads = [
      for (final (i, c) in t.calls.indexed)
        if (i > at &&
            c.args.endsWith('logcat -d -v threadtime -s flutter search60'))
          i,
    ];
    expect(reads.length, greaterThanOrEqualTo(6), reason: t.why);
    expect(
      t.calls
          .sublist(at + 1, reads[5])
          .where((c) => c.who == 'adb' && _dump.hasMatch(c.args)),
      isEmpty,
      reason: 'no dump begins while one waits',
    );
    // Search 1 took two dumps: none began while its second waited, nor after.
    expect(
      [
        for (final m in t.marks)
          if (m.startsWith('1-')) m,
      ],
      ['1-1', '1-2'],
    );
  });

  // Ruling 2K-55: a dump that no read ever settles, its mark never in the lines
  // read, never counts, and the file still lists it, so that a reader sees
  // what was left out.
  test("a dump still waiting at the run's end is recorded under dropped as "
      'unchecked, and never counted', () async {
    final t = await runs['never read']!;
    expect(t.exitCode, 1, reason: t.why);
    expect(t.samples(2), isEmpty, reason: t.why);
    expect(t.dropped(2), [
      {
        'atMs': isA<int>(),
        'file': 'meminfo-search60-2-1.txt',
        'totalPssKb': 34805,
        'javaHeapKb': 6804,
        'why': 'unchecked',
      },
    ]);
    expect(
      File('${t.rig.dir}/meminfo-search60-2-1.txt').existsSync(),
      isTrue,
      reason: 'its raw file stays',
    );
    expect(
      t.stderr,
      allOf(
        contains(
          'search 2: no log read held the mark of meminfo-search60-2-1.txt, '
          'so that dump is no sample',
        ),
        // Its log was never read again, so its search's end and done never
        // came, to the script's eye.
        contains('the drive ended (exit 0) before PERF_SEARCH60 done'),
      ),
    );
    expect(
      'could not read logcat'.allMatches(t.stderr),
      hasLength(1),
      reason: 'one streak of failures, to the end',
    );
    // No dump began while it waited, though search 2 ran on for 3 s.
    expect(
      [
        for (final m in t.marks)
          if (m.startsWith('2-')) m,
      ],
      ['2-1'],
    );
    for (final n in [1, 2]) {
      expect(t.search(n).containsKey('peakPssKb'), isFalse, reason: '$n');
    }
    expect(t.samples(1), isNotEmpty, reason: t.why);
  });

  test('a drive that ends before done writes no peak, and fails', () async {
    final t = await runs['ended']!;
    expect(t.exitCode, 1, reason: t.why);
    expect(
      t.stderr,
      allOf(
        contains('the drive ended (exit 1) before PERF_SEARCH60 done'),
        contains('the run did not finish, so ${t.rig.out} has no peaks'),
      ),
    );
    expect(t.searches.map((s) => s['search']), [1, 2]);
    for (final n in [1, 2]) {
      expect(t.samples(n), isNotEmpty, reason: 'search $n');
      for (final peak in ['peakPssKb', 'peakJavaHeapKb']) {
        expect(t.search(n).containsKey(peak), isFalse, reason: '$n $peak');
      }
    }
    expect(t.search(1), containsPair('engine', null), reason: 'engine none');
    expect(
      t.search(2).containsKey('engine'),
      isFalse,
      reason: 'no engine line came',
    );
    expect(
      scanResults(Directory(t.rig.dir)).metrics.keys,
      isNot(contains(startsWith('memory.search60_'))),
    );
    expect(t.adbCalls.last, '-s fake-1 shell am force-stop $_pkg');
    expect(t.leftovers, isEmpty);
  });

  test('an unreadable sample leaves the peaks out, and fails', () async {
    final t = await runs['unreadable']!;
    expect(t.exitCode, 1, reason: t.why);
    expect(
      t.stderr,
      allOf(
        contains('meminfo-search60-2-1.txt could not be read'),
        contains('No App Summary'),
        contains('a sample could not be read, so ${t.rig.out} has no peaks'),
      ),
    );
    expect(t.samples(2).first, {
      'atMs': isA<int>(),
      'file': 'meminfo-search60-2-1.txt',
      'totalPssKb': null,
      'javaHeapKb': null,
    });
    for (final n in [1, 2]) {
      expect(t.search(n).containsKey('peakPssKb'), isFalse, reason: '$n');
    }
    expect(
      scanResults(Directory(t.rig.dir)).metrics.keys,
      isNot(contains(startsWith('memory.search60_'))),
    );
  });

  test('a changed pid fails the run, and is recorded', () async {
    final t = await runs['lost']!;
    expect(t.exitCode, 1, reason: t.why);
    expect(
      t.stderr,
      matches(
        RegExp(
          "search60's process was lost: pidof $_pkg gave 23456 after search "
          "1's dump \\d, not 12345",
        ),
      ),
    );
    expect((t.json['pid'], t.json['processLost']), (12345, true));
    expect(t.search(1).containsKey('peakPssKb'), isFalse);
    expect(t.driveAlive, isFalse, reason: 'the drive is stopped then');
    // From the pid change: the next dump is due within 2 s, and the drive is
    // stopped once the log is read after it.
    final changed = t.calls.firstWhere((c) => c.who == 'pid').at;
    final term = t.calls.firstWhere((c) => c.who == 'term').at;
    expect(term - changed, lessThan(10), reason: t.why);
    expect(t.serversAlive, isEmpty);
    expect(t.adbCalls.last, '-s fake-1 shell am force-stop $_pkg');
  });

  test('only the named serial reaches adb', () async {
    final t = await runs['complete']!;
    expect(t.adbCalls, isNotEmpty);
    expect(t.adbCalls, everyElement(startsWith('-s fake-1 ')));
    expect(t.calls.map((c) => c.args).join('\n'), isNot(contains('emulator')));
    expect(
      t.calls.where((c) => c.who == 'flutter').single.args,
      endsWith(' -d fake-1'),
    );
  });

  test('an unusable command line exits 2 before any device call', () async {
    for (final (name, _, says, _) in _usageErrors) {
      final t = await runs[name]!;
      expect(t.exitCode, 2, reason: '$name\n${t.why}');
      expect(
        t.stderr,
        allOf(
          contains(says.replaceAll('{root}', t.rig.root.path)),
          contains('usage: tool/perf/search60.sh --serial S'),
        ),
        reason: name,
      );
      expect(t.calls, isEmpty, reason: name);
      expect(Directory(t.rig.dir).existsSync(), isFalse, reason: name);
    }
  });

  test('run alone, it writes run.json first, and compare.dart reads '
      'search60.json fresh', () async {
    final t = await runs['complete']!;
    expect(t.exitCode, 0, reason: t.why);
    final started = (jsonDecode(
      File('${t.rig.dir}/run.json').readAsStringSync(),
    ) as Map<String, Object?>)['startedAtMs'];
    expect(
      started,
      isA<int>().having(
        (ms) => ms,
        'ms',
        inInclusiveRange(t.startedMs, DateTime.now().millisecondsSinceEpoch),
      ),
      reason: "a fresh run.json in integer milliseconds, not the earlier one's",
    );
    final drive = t.calls.where((c) => c.who == 'flutter').single;
    expect(
      started! as int,
      lessThanOrEqualTo((drive.at * 1000).ceil()),
      reason: 'run.json comes before the drive',
    );
    final scan = scanResults(Directory(t.rig.dir));
    expect(scan.stale, isEmpty);
    // Both peaks hold 12345 KB of Java heap, so the growth net of it is the
    // whole PSS's, and the heap's own growth is 0 (Ruling 2K-64).
    expect(scan.metrics, {
      'memory.search60_pss_peak_mb': 98765 / 1024,
      'memory.search60_repeat_growth_mb': 2048 / 1024,
      'memory.search60_java_heap_mb': 12345 / 1024,
      'memory.search60_java_heap_growth_mb': 0,
    });
    final out = StringBuffer();
    final err = StringBuffer();
    final code = runCompare(
      [
        '--results',
        t.rig.dir,
        '--class',
        'tv_low',
        '--require',
        File('tool/perf/require/search60.txt').readAsLinesSync().join(','),
      ],
      out: out,
      err: err,
    );
    expect((code, '$err'), (0, ''), reason: '$out');
  });

  test('it refuses a folder holding another file, and accepts run.json, its '
      'out file, its .partial and its own dumps', () async {
    final accepted = await runs['complete']!;
    expect(accepted.exitCode, 0, reason: accepted.why);
    final t = await runs['foreign']!;
    expect(t.exitCode, 2, reason: t.why);
    expect(
      t.stderr,
      allOf(
        contains("${t.rig.dir} holds meminfo-3.txt, which is not search60's"),
        contains('Give --out a folder of its own'),
      ),
    );
    expect(t.calls, isEmpty, reason: 'refused before any device call');
    expect(
      File('${t.rig.dir}/run.json').readAsStringSync(),
      '{"startedAtMs": 1}\n',
    );
    expect(
      File('${t.rig.dir}/meminfo-3.txt').readAsStringSync(),
      'the memory tour\n',
    );
  });

  test("it deletes its own old dumps and leaves the tour's", () async {
    final t = await runs['end before']!;
    expect(t.exitCode, 0, reason: t.why);
    for (final name in ['meminfo-3.txt', 'meminfo-home.txt']) {
      expect(
        File('${t.rig.dir}/$name').readAsStringSync(),
        'the memory tour\n',
        reason: name,
      );
    }
    expect(
      File('${t.rig.dir}/memory_tour.json').readAsStringSync(),
      '{"peakPssKb": 1}\n',
    );
    expect(
      File('${t.rig.dir}/meminfo-search60-1-1.txt').readAsStringSync(),
      _fixture('meminfo_api34.txt'),
      reason: "this run's dump, not the earlier one",
    );
    expect(t.files, isNot(contains('meminfo-search60-2-9.txt')));
    expect(
      File('${t.rig.dir}/run.json').readAsStringSync(),
      '{"startedAtMs": 1700000000000}\n',
      reason: "with PERF_RUN_STARTED_MS the run.json is run_android.sh's",
    );
  });

  test("each search's SEARCH60_RESULT line is its result, said and no "
      "failure, TMDB's section's status and hits and the window's largest gap "
      'among its figures, one missing or malformed null; and a search with '
      'none has no result', () async {
    final t = await runs['complete']!;
    expect(t.exitCode, 0, reason: 'failed sections fail nothing\n${t.why}');
    expect(
      t.stderr,
      allOf(
        contains(
          'SEARCH60_RESULT search=1 sections=93 failed=1 cloudstreamFailed=1 '
          'tmdb=results tmdbHits=20 maxGapMs=142.317',
        ),
        contains(
          'SEARCH60_RESULT search=2 sections=93 failed=2 cloudstreamFailed=1 '
          'tmdb=none tmdbHits=0 maxGapMs=97.5',
        ),
      ),
    );
    expect(t.search(1)['result'], {
      'sections': 93,
      'failed': 1,
      'cloudstreamFailed': 1,
      'tmdb': 'results',
      'tmdbHits': 20,
      'maxGapMs': 142.317,
    });
    expect(t.search(2)['result'], {
      'sections': 93,
      'failed': 2,
      'cloudstreamFailed': 1,
      'tmdb': 'none',
      'tmdbHits': 0,
      'maxGapMs': 97.5,
    });
    // A line from before the fields came: each of them null.
    final none = await runs['end before']!;
    expect(none.search(1).containsKey('result'), isFalse);
    expect(none.search(2)['result'], {
      'sections': 88,
      'failed': 1,
      'cloudstreamFailed': 1,
      'tmdb': null,
      'tmdbHits': null,
      'maxGapMs': null,
    });
    final malformed = await runs['ended']!;
    expect(malformed.search(1)['result'], {
      'sections': 93,
      'failed': 0,
      'cloudstreamFailed': 0,
      'tmdb': null,
      'tmdbHits': null,
      'maxGapMs': null,
    }, reason: 'a malformed status, count or gap');
  });

  test('an installed preview app is cleared with pm clear before the drive, '
      'saying so, and one not installed is left alone', () async {
    final t = await runs['complete']!;
    expect(t.exitCode, 0, reason: t.why);
    final list = t.indexOf('shell pm list packages $_pkg');
    final clear = t.indexOf('shell pm clear $_pkg');
    expect(list, lessThan(clear));
    expect(clear, lessThan(t.calls.indexWhere((c) => c.who == 'flutter')));
    expect(t.stderr, contains("cleared $_pkg's data (pm clear)"));
    final alone = await runs['ended']!;
    expect(alone.adbCalls, contains('-s fake-1 shell pm list packages $_pkg'));
    expect(
      alone.adbCalls.where((c) => c.contains('pm clear')),
      isEmpty,
      reason: 'the decoy is not the preview app',
    );
    expect(alone.stderr, isNot(contains('pm clear')));
  });

  test('a pm clear that fails exits 2 before the drive', () async {
    final t = await runs['clear fails']!;
    expect(t.exitCode, 2, reason: t.why);
    expect(t.stderr, contains('pm clear of $_pkg said: Failed'));
    expect(t.adbCalls.last, '-s fake-1 shell pm clear $_pkg');
    expect(t.calls.where((c) => c.who == 'flutter'), isEmpty);
    expect(t.serversAlive, isEmpty, reason: 'the servers are stopped');
    expect(Directory(t.rig.dir).existsSync(), isFalse);
    expect(t.leftovers, isEmpty);
  });

  // Ruling 2K-51 (I2): the clear is the drive's own app's, the preview
  // flavor's, whatever --package names, so a --package that names the
  // production app never wipes a tester's v2.9 data.
  test('--package never reaches pm clear: the only clear is the preview '
      "app's", () async {
    final t = await runs['other package']!;
    expect(
      [
        for (final c in t.adbCalls)
          if (RegExp(r'\bpm (clear|uninstall)\b').hasMatch(c)) c,
      ],
      ['-s fake-1 shell pm clear $_pkg'],
      reason: t.why,
    );
    final production = RegExp(r'dev\.akash\.skystream(?![.\w])');
    final named = [
      for (final c in t.adbCalls)
        if (production.hasMatch(c)) c.replaceFirst('-s fake-1 ', ''),
    ];
    expect(
      named,
      isNotEmpty,
      reason: 'the run samples the app --package names',
    );
    expect(
      named,
      everyElement(
        anyOf(startsWith('shell pidof '), startsWith('shell am force-stop ')),
      ),
      reason: 'the production app is only ever sampled and stopped',
    );
    expect(t.stderr, contains("cleared $_pkg's data (pm clear)"));
    // The production app has no process here, so the run measures nothing.
    expect(
      t.stderr,
      contains('dev.akash.skystream has no process at the mix line'),
    );
    expect(t.exitCode, 1, reason: t.why);
  });

  test('a SEARCH60_NOTE line is kept in notes and said, and a SEARCH60_UNDO '
      'line is said, neither a failure', () async {
    final t = await runs['complete']!;
    expect(t.exitCode, 0, reason: t.why);
    expect(t.json['notes'], [_note.substring('SEARCH60_NOTE '.length)]);
    expect(t.stderr, allOf(contains(_note), contains(_undo)));
    final none = await runs['end before']!;
    expect(none.json['notes'], isEmpty);
  });

  // Ruling 2K-51 (M3): the servers start before any device call, so one that
  // can't start refuses before the device is reached, the preview app's clear
  // included.
  test('a server that cannot start exits 2 before any device call, and stops '
      'what it started', () async {
    final t = await runs['serve fails']!;
    expect(t.exitCode, 2, reason: t.why);
    expect(
      t.stderr,
      allOf(
        contains('could not serve'),
        contains('test-fixtures on 127.0.0.1'),
        contains('OSError: [Errno 48] Address already in use'),
      ),
    );
    expect(
      [
        for (final c in t.calls)
          if (c.who == 'python3') c.args,
      ],
      hasLength(1),
      reason: 'the set is never served',
    );
    expect(t.adbCalls, isEmpty, reason: 'no device call, the clear included');
    expect(t.calls.where((c) => c.who == 'flutter'), isEmpty);
    expect(Directory(t.rig.dir).existsSync(), isFalse);
    expect(t.serversAlive, isEmpty);
    expect(t.leftovers, isEmpty);
  });

  // Ruling 2K-51 (M1): compare.dart reads no search60 kill, so search60.sh's
  // exit code is the search verdict's only kill gate.
  test('a kill line that names the pid fails the run', () async {
    final t = await runs['killed']!;
    expect(t.exitCode, 1, reason: t.why);
    expect(t.json['killLines'], [
      '11-06 10:00:40.000  1234  1300 I am_kill : [0,12345,$_pkg,945,lmk]',
    ]);
    expect(
      t.stderr,
      contains("kill lines name search60's process (pid 12345)"),
    );
    expect(t.json['processLost'], isFalse);
  });

  test('a log it cannot read at the end fails the run, and leaves out what it '
      'feeds', () async {
    final events = await runs['no events']!;
    expect(events.exitCode, 1, reason: events.why);
    expect(events.stderr, contains('could not read the events log'));
    expect(events.json.containsKey('killLines'), isFalse);
    expect(events.json.containsKey('lowMemoryEvents'), isFalse);
    final main = await runs['no main']!;
    expect(main.exitCode, 1, reason: main.why);
    expect(main.stderr, contains('could not read the main log'));
    expect(main.json.containsKey('killLines'), isFalse);
    expect(main.json['lowMemoryEvents'], 1);
    // The peaks need neither log: both runs finished with every sample read.
    for (final t in [events, main]) {
      expect(t.search(1).containsKey('peakPssKb'), isTrue, reason: t.why);
    }
  });

  test('a search whose only dump is dropped has no sample, so the run writes '
      'no peaks, and fails', () async {
    final t = await runs['only dropped']!;
    expect(t.exitCode, 1, reason: t.why);
    expect(t.samples(2), isEmpty);
    expect(t.dropped(2), [
      {
        'atMs': isA<int>(),
        'file': 'meminfo-search60-2-1.txt',
        'totalPssKb': 34805,
        'javaHeapKb': 6804,
        'why': 'end before its mark',
      },
    ]);
    for (final n in [1, 2]) {
      expect(t.search(n).containsKey('peakPssKb'), isFalse, reason: '$n');
    }
    expect(
      t.stderr,
      contains('search 2 kept no sample, so ${t.rig.out} has no peaks'),
    );
    // Never a growth below zero, which would pass the 10 MB gate.
    expect(
      scanResults(Directory(t.rig.dir)).metrics.keys,
      isNot(contains(startsWith('memory.search60_'))),
    );
  });

  test('a pid that changes after the last dump fails the run', () async {
    final t = await runs['lost at end']!;
    expect(t.exitCode, 1, reason: t.why);
    expect(
      t.stderr,
      contains(
        "search60's process was lost: pidof $_pkg gave 23456 at the end, "
        'not 12345',
      ),
    );
    expect((t.json['pid'], t.json['processLost']), (12345, true));
    // The change came after every dump.
    final changed = t.calls.firstWhere((c) => c.who == 'pid').at;
    expect(t.dumps.last.at, lessThan(changed), reason: t.why);
  });

  test(
    'a marker out of order fails the run, and the drive is stopped',
    () async {
      final t = await runs['order']!;
      expect(t.exitCode, 1, reason: t.why);
      expect(
        t.stderr,
        contains(
          'PERF_SEARCH60 search=2 start came out of order, during search 1',
        ),
      );
      expect(t.driveAlive, isFalse);
      expect(t.searches.map((s) => s['search']), [1]);
      expect(t.samples(1), isNotEmpty);
      expect(t.search(1).containsKey('peakPssKb'), isFalse);
    },
  );

  // Ruling 2K-54, from Task 2K-13's Step 6: the suite's own 20-minute timeout,
  // and 20 minutes more for a cold runner's build and install.
  test("with no --deadline-s the deadline is 2400 s from the drive's start, "
      'and --help says so', () async {
    final t = await runs['complete']!;
    expect(t.exitCode, 0, reason: t.why);
    final grace = int.tryParse(
      RegExp(r'PERF_SEARCH60 done: giving the drive up to (\d+) s to end')
              .firstMatch(t.stderr)?[1] ??
          '',
    );
    // The rest of the deadline once done came: 2400 s less the whole seconds
    // the run had taken by then, and one more for bash's whole seconds.
    final least = 2400 - t.took.inSeconds - 2;
    expect(grace, inInclusiveRange(least, 2400), reason: t.why);
    final help = await runs['help']!;
    expect(help.exitCode, 0, reason: help.why);
    expect(
      help.stdout,
      allOf(
        startsWith(
          'usage: tool/perf/search60.sh --serial S [--package P] [--set DIR] '
          '[--out F] [--deadline-s N]\n',
        ),
        contains('--deadline-s N'),
        contains(
          '2400 s by default, the suite\'s\n                  own 20-minute '
          'timeout and 20 minutes more for a cold runner\'s build and install',
        ),
      ),
    );
    expect(help.calls, isEmpty);
  });

  test('a drive still running at the deadline is stopped, with what it left, '
      'and the run fails without peaks', () async {
    final t = await runs['deadline']!;
    expect(t.exitCode, 1, reason: t.why);
    expect(
      t.stderr,
      contains('the deadline (6 s) passed before PERF_SEARCH60 done'),
    );
    expect(t.driveAlive, isFalse);
    expect(t.readerAlive, isFalse);
    expect(t.serversAlive, isEmpty);
    expect(t.samples(1), isNotEmpty);
    expect(t.search(1).containsKey('peakPssKb'), isFalse);
    expect(t.json['processLost'], isFalse);
  });

  test('stopped by a signal, it stops the drive, both servers and the app, and '
      'leaves nothing behind', () async {
    final t = await runs['interrupted']!;
    expect(t.exitCode, 143, reason: t.why);
    expect(t.signalledOn, 1);
    expect(t.driveAlive, isFalse);
    expect(t.readerAlive, isFalse);
    expect(t.serversAlive, isEmpty);
    expect(t.adbCalls.last, '-s fake-1 shell am force-stop $_pkg');
    expect(t.leftovers, isEmpty);
    expect(File(t.rig.out).existsSync(), isFalse);
  });

  test('the script is executable, strict, and parses', () {
    final script = File(_script);
    expect(script.statSync().mode & 0x40, 0x40, reason: 'its owner can run it');
    expect(script.readAsLinesSync(), contains('set -euo pipefail'));
    final syntax = Process.runSync('bash', ['-n', _script]);
    expect((syntax.exitCode, syntax.stderr), (0, ''));
  });
}
