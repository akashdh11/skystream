// The 1080p wrapper (tool/perf/at_1080p.sh) against a fake device: a fake `adb` that keeps the display's two
// overrides as `wm` keeps them on a device, and a fake command, both of which log every call. The script runs by its
// shebang, `#!/usr/bin/env bash`, which finds the rig's `bash` first on PATH: the system's /bin/bash, logged with its
// version. On a Mac that is bash 3.2, which abandons an EXIT trap at its first failing command under `set -e` (plan
// 3C, Ruling 3C-65), the trap this script's display reset rests on.
@TestOn('!windows')
@Timeout(Duration(minutes: 1))
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

const _script = 'tool/perf/at_1080p.sh';
const _pkg = 'dev.akash.skystream.preview';
const _usage = 'usage: tool/perf/at_1080p.sh --serial S -- COMMAND [ARG...]';

const _devices = 'adb -s fake-1 devices';
const _setSize = 'adb -s fake-1 shell wm size 1920x1080';
const _setDensity = 'adb -s fake-1 shell wm density 320';
const _readSize = 'adb -s fake-1 shell wm size';
const _readDensity = 'adb -s fake-1 shell wm density';
const _forceStop = 'adb -s fake-1 shell am force-stop $_pkg';
const _resetSize = 'adb -s fake-1 shell wm size reset';
const _resetDensity = 'adb -s fake-1 shell wm density reset';

/// The calls before the command: the device check, the two settings, and both read back.
const _before = [_devices, _setSize, _setDensity, _readSize, _readDensity];

/// The EXIT trap's calls, in order: the preview app stopped, then both settings reset.
const _trap = [_forceStop, _resetSize, _resetDensity];

/// The rig's devices: the one the script is given, and a second that it must never name.
const _twoDevices =
    'List of devices attached\nfake-1\tdevice\nfake-12\tdevice\n\n';

/// The fake `adb`. It logs each call with its time, answers `devices` from the rig's list, and keeps the display's two
/// overrides in the rig's `size` and `density`, empty for none, as `wm` keeps them on a device. Read back, `wm` prints
/// the physical figure, then the override when there is one, each line ending in CR LF, as an older device's shell
/// ends them.
///
/// - With `ignore-size` or `ignore-density`, setting that override changes nothing, as on a device that did not take
///   it: whatever the rig planted, or nothing, reads back.
/// - `fail-set-size`, `fail-stop`, `fail-reset-size` and `fail-reset-density` make that call exit 1, as adb does once
///   the device has gone.
/// - With `slow-stop`, the force-stop takes 2 s, logged as it starts.
const _fakeAdb = r'''#!/bin/bash
set -u
rig=$FAKE_RIG
printf '%s\tadb %s\n' "$(/usr/bin/perl -MTime::HiRes=time -e 'printf "%.3f", time')" "$*" >> "$rig/calls"
crlf() { awk '{ printf "%s\r\n", $0 }'; }
fail() { if [ -e "$rig/fail-$1" ]; then echo 'error: device offline' >&2; exit 1; fi; }
[ "${1:-}" = -s ] || { echo 'fake adb: called without -s' >&2; exit 64; }
shift 2
case "$*" in
  devices) cat "$rig/devices" ;;
  'shell wm size 1920x1080') fail set-size; [ -e "$rig/ignore-size" ] || echo 1920x1080 > "$rig/size" ;;
  'shell wm density 320') [ -e "$rig/ignore-density" ] || echo 320 > "$rig/density" ;;
  'shell wm size')
    { echo 'Physical size: 3840x2160'; [ ! -s "$rig/size" ] || echo "Override size: $(cat "$rig/size")"; } | crlf ;;
  'shell wm density')
    { echo 'Physical density: 640'; [ ! -s "$rig/density" ] || echo "Override density: $(cat "$rig/density")"; } | crlf ;;
  'shell am force-stop dev.akash.skystream.preview') [ ! -e "$rig/slow-stop" ] || /bin/sleep 2; fail stop ;;
  'shell wm size reset') fail reset-size; : > "$rig/size" ;;
  'shell wm density reset') fail reset-density; : > "$rig/density" ;;
  *) echo "fake adb: unexpected call: $*" >&2; exit 65 ;;
esac
''';

/// The fake command. It logs its call as `command`, then writes what it saw into `saw`, a line each: the display's two
/// overrides, its folder, whether it leads a process group of its own, what its stdin held, and its pid; and its
/// arguments into `args`, one a line.
///
/// - It exits with the code in the rig's `exit`.
/// - With `reader` it leaves a process running, as `flutter drive` leaves its device-log reader; the pid goes into
///   `readers`.
/// - With `hang` it logs `start` and does not end by itself: a TERM ends it, logged as `term`.
const _fakeCommand = r'''#!/bin/bash
rig=$FAKE_RIG
now() { /usr/bin/perl -MTime::HiRes=time -e 'printf "%.3f", time'; }
printf '%s\tcommand\n' "$(now)" >> "$rig/calls"
leader=no
[ "$(ps -o pgid= -p $$ | tr -d ' ')" != "$$" ] || leader=yes
stdin=$(cat)
printf 'size=%s\ndensity=%s\npwd=%s\nleader=%s\nstdin=%s\npid=%s\n' "$(cat "$rig/size")" "$(cat "$rig/density")" \
  "$PWD" "$leader" "$stdin" "$$" > "$rig/saw"
printf '%s\n' "$@" > "$rig/args"
if [ -e "$rig/reader" ]; then
  /bin/sleep 300 > /dev/null 2>&1 &
  echo $! >> "$rig/readers"
fi
if [ -e "$rig/hang" ]; then
  trap 'printf "%s\tterm\n" "$(now)" >> "$rig/calls"; exit 143' TERM
  printf '%s\tstart\n' "$(now)" >> "$rig/calls"
  /bin/sleep 60 &
  wait $!
fi
exit "$(cat "$rig/exit")"
''';

/// The `bash` that the script's shebang finds first on PATH: the system's /bin/bash, logged with its version, which on
/// a Mac is 3.2.
const _bashShim = r'''#!/bin/bash
printf '%s\tbash %s\n' "$(/usr/bin/perl -MTime::HiRes=time -e 'printf "%.3f", time')" "$BASH_VERSION" \
  >> "$FAKE_RIG/calls"
exec /bin/bash "$@"
''';

/// perl, by its full path.
final _perl =
    (Process.runSync('bash', ['-c', 'command -v perl']).stdout as String)
        .trim();

/// A fake device, a fake command and the rig's bash, for one run of the script. [exit] is the command's exit code, and
/// [size] and [density] are overrides already on the device, as an earlier run can leave them.
class _Rig {
  _Rig({
    Set<String> marks = const {},
    int exit = 0,
    String size = '',
    String density = '',
  }) : root = Directory.systemTemp.createTempSync('at_1080p_') {
    addTearDown(() {
      // What a script that failed to stop it left: the command, its group
      // when it leads one, and what it started there.
      final saw = File('${root.path}/saw');
      if (saw.existsSync()) {
        final pid = RegExp(
          r'^pid=(\d+)$',
          multiLine: true,
        ).firstMatch(saw.readAsStringSync())?[1];
        if (pid != null) {
          Process.runSync('pkill', ['-KILL', '-P', pid]);
          Process.runSync('kill', ['-KILL', '--', '-$pid']);
          Process.runSync('kill', ['-KILL', pid]);
        }
      }
      for (final pid in readers) {
        Process.runSync('kill', ['-KILL', pid]);
      }
      root.deleteSync(recursive: true);
    });
    final bin = Directory('${root.path}/bin')..createSync();
    for (final (name, body) in [
      ('adb', _fakeAdb),
      ('bash', _bashShim),
      ('fake-command', _fakeCommand),
    ]) {
      File('${bin.path}/$name').writeAsStringSync(body);
      Process.runSync('chmod', ['+x', '${bin.path}/$name']);
    }
    for (final (name, body) in [
      ('devices', _twoDevices),
      ('calls', ''),
      ('size', size),
      ('density', density),
      ('exit', '$exit\n'),
    ]) {
      File('${root.path}/$name').writeAsStringSync(body);
    }
    for (final mark in marks) {
      File('${root.path}/$mark').createSync();
    }
    Directory('${root.path}/elsewhere').createSync();
  }

  final Directory root;

  /// The display's overrides as the run left them: size, then density, each empty for none.
  (String, String) get display => (
    File('${root.path}/size').readAsStringSync().trim(),
    File('${root.path}/density').readAsStringSync().trim(),
  );

  /// The pids of what the fake command left running.
  List<String> get readers {
    final file = File('${root.path}/readers');
    return file.existsSync() ? file.readAsLinesSync() : const [];
  }

  /// Whether [pid] is a running process. One that has ended may wait a moment to be reaped, and a process that is not
  /// yet reaped still answers kill -0, so this looks again for up to 3 s.
  Future<bool> alive(String pid) async {
    for (var i = 0; i < 30; i++) {
      if (Process.runSync('kill', ['-0', pid]).exitCode != 0) return false;
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    return true;
  }

  /// Runs the script by its shebang with [args], from a folder of its own, with nothing from the test's environment
  /// but PATH and HOME, and [stdin] written to it, as a person's typing would be. It starts through perl, which sets
  /// SIGINT to its default first: a test process that has it ignored would pass that on, and bash could not trap it.
  /// With [signal], the script is sent it once the fake command has logged `start`, and with [again] once more, when
  /// that text first shows in the calls.
  Future<_Run> run(
    List<String> args, {
    ProcessSignal? signal,
    String? again,
    ProcessSignal? againSignal,
    String stdin = 'typed at the terminal\n',
  }) async {
    final watch = Stopwatch()..start();
    final process = await Process.start(
      _perl,
      [
        '-e',
        r'$SIG{INT} = "DEFAULT"; exec @ARGV or die "cannot run $ARGV[0]: $!\n"',
        File(_script).absolute.path,
        ...args,
      ],
      workingDirectory: '${root.path}/elsewhere',
      environment: {
        'PATH': '${root.path}/bin:${Platform.environment['PATH']}',
        'HOME': Platform.environment['HOME'] ?? root.path,
        'FAKE_RIG': root.path,
      },
      includeParentEnvironment: false,
    );
    final out = StringBuffer();
    final err = StringBuffer();
    final outDone = process.stdout.transform(utf8.decoder).forEach(out.write);
    final errDone = process.stderr.transform(utf8.decoder).forEach(err.write);
    // A script that ended before reading its stdin leaves a broken pipe.
    unawaited(process.stdin.done.then<void>((_) {}, onError: (Object _) {}));
    try {
      process.stdin.write(stdin);
      await process.stdin.close();
    } on SocketException {
      // The script has ended; its exit code says how.
    }
    Duration? signalled;
    var sentAgain = false;
    if (signal != null) {
      final calls = File('${root.path}/calls');
      for (var i = 0; i < 300; i++) {
        if (calls.readAsStringSync().contains('\tstart\n')) break;
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }
      signalled = watch.elapsed;
      process.kill(signal);
      if (again != null) {
        for (var i = 0; i < 400; i++) {
          if (calls.readAsStringSync().contains(again)) break;
          await Future<void>.delayed(const Duration(milliseconds: 25));
        }
        // False when the script had already ended.
        sentAgain = process.kill(againSignal ?? signal);
      }
    }
    // Every run ends within seconds, so a script that has not in 20 s, as one
    // that waits out the command's 60 s, is stopped, within the file's
    // timeout, and its run fails on what it did.
    final code = await process.exitCode.timeout(
      const Duration(seconds: 20),
      onTimeout: () {
        process.kill(ProcessSignal.sigkill);
        return -1;
      },
    );
    final took = watch.elapsed;
    await Future.wait([outDone, errDone])
        .timeout(const Duration(seconds: 5), onTimeout: () => <void>[]);
    return _Run(
      this,
      code,
      '$out',
      '$err',
      signalled == null ? null : took - signalled,
      sentAgain: sentAgain,
    );
  }
}

/// One finished run of the script.
class _Run {
  _Run(
    this.rig,
    this.exitCode,
    this.stdout,
    this.stderr,
    this.afterSignal, {
    this.sentAgain = false,
  });

  final _Rig rig;
  final int exitCode;
  final String stdout;
  final String stderr;

  /// From the signal to the script's end, for a run that was sent one.
  final Duration? afterSignal;

  /// Whether a second signal reached the script while it still ran.
  final bool sentAgain;

  List<String> get _log => [
    for (final line in File('${rig.root.path}/calls').readAsLinesSync())
      line.substring(line.indexOf('\t') + 1),
  ];

  /// Every call the fakes logged, in order: `adb <args>`, `command`, and the command's `start` and `term`. The bash
  /// that ran the script is left out: [bash] has it.
  List<String> get calls => [
    for (final call in _log)
      if (!call.startsWith('bash ')) call,
  ];

  /// The version of the bash that ran the script, which its shebang found on PATH; null when the rig's never ran.
  String? get bash => [
    for (final call in _log)
      if (call.startsWith('bash ')) call.substring('bash '.length),
  ].firstOrNull;

  /// What the fake command saw, by name.
  Map<String, String> get saw => {
    for (final line in File('${rig.root.path}/saw').readAsLinesSync())
      line.substring(0, line.indexOf('=')): line.substring(
        line.indexOf('=') + 1,
      ),
  };

  /// The fake command's arguments, as it got them.
  List<String> get args => File('${rig.root.path}/args').readAsLinesSync();

  String get why =>
      'exit $exitCode\ncalls:\n${calls.join('\n')}\nstderr:\n$stderr';
}

void main() {
  test('it sets 1920x1080 and density 320 before the command, and resets both after it', () async {
    final rig = _Rig(marks: {'reader'});
    final command = [
      'drive',
      '--target',
      'a b.dart',
      '--serial',
      'other',
      '--',
      '-d',
      'fake-1',
      '',
    ];
    final run = await rig.run([
      '--serial',
      'fake-1',
      '--',
      'fake-command',
      ...command,
    ]);
    expect(run.exitCode, 0, reason: run.why);
    expect(run.calls, [..._before, 'command', ..._trap], reason: run.why);
    expect(
      run.bash,
      isNotNull,
      reason: 'the script runs by its shebang, under the bash on PATH',
    );
    final saw = run.saw;
    expect(
      (saw['size'], saw['density']),
      ('1920x1080', '320'),
      reason: 'the command runs at 1080p',
    );
    expect(
      Directory(saw['pwd']!).resolveSymbolicLinksSync(),
      Directory('${rig.root.path}/elsewhere').resolveSymbolicLinksSync(),
      reason: 'the command runs in the folder the script was called from',
    );
    expect(
      saw['leader'],
      'yes',
      reason:
          'the command leads a process group of its own, so that a '
          'signal reaches what it started',
    );
    expect(
      saw['stdin'],
      isEmpty,
      reason: "the command's stdin is /dev/null, never the terminal's",
    );
    expect(
      run.args,
      command,
      reason:
          'the command gets its arguments as they were given, a -- '
          'and an empty one among them',
    );
    expect(rig.display, ('', ''), reason: 'both overrides are reset');
    expect(run.stderr, contains('running fake-command'));
    for (final pid in rig.readers) {
      expect(
        await rig.alive(pid),
        isFalse,
        reason:
            'what the command left running in its group, as flutter '
            "drive's device-log reader, is ended once it has ended",
      );
    }
  });

  test("a command that fails still has the display reset and the app stopped, and its code is the script's", () async {
    const args = ['--serial', 'fake-1', '--', 'fake-command'];
    final failing = _Rig(exit: 3);
    var run = await failing.run(args);
    expect(run.exitCode, 3, reason: run.why);
    expect(run.calls, [..._before, 'command', ..._trap], reason: run.why);
    expect(failing.display, ('', ''));

    // Its force-stop fails too. Under `set -e`, a Mac's bash 3.2 abandons an
    // EXIT trap at its first failing command, so both resets would be
    // skipped, and the script would exit with the force-stop's code (Ruling
    // 3C-65): the trap begins `set +e`.
    final stopFails = _Rig(exit: 5, marks: {'fail-stop'});
    run = await stopFails.run(args);
    if (Platform.isMacOS) {
      expect(
        run.bash,
        startsWith('3.2.'),
        reason:
            "the trap is tested under the Mac's own bash, by the "
            "script's shebang",
      );
    }
    expect(run.exitCode, 5, reason: run.why);
    expect(run.calls, [..._before, 'command', ..._trap], reason: run.why);
    expect(run.stderr, contains('could not stop $_pkg'));
    expect(stopFails.display, ('', ''), reason: run.why);

    // A reset that fails skips not the other, and says how to make it by
    // hand.
    final resetFails = _Rig(exit: 4, marks: {'fail-reset-size'});
    run = await resetFails.run(args);
    expect(run.exitCode, 4, reason: run.why);
    expect(run.calls, [..._before, 'command', ..._trap], reason: run.why);
    expect(run.stderr, contains('adb -s fake-1 shell wm size reset'));
    expect(resetFails.display, ('1920x1080', ''), reason: run.why);
  });

  // Ruling 3B-62, I1 (Ruling 3B-61 (2), amending Ruling 3B-26): a display left
  // at 1080p after a run that succeeded would have the next run, at 4K,
  // measure at 1080p, so that run fails.
  test('a reset that fails after the command succeeded exits 3, and still makes the other reset', () async {
    const args = ['--serial', 'fake-1', '--', 'fake-command'];
    for (final (mark, byHand, left) in [
      (
        'fail-reset-size',
        'run adb -s fake-1 shell wm size reset',
        ('1920x1080', ''),
      ),
      (
        'fail-reset-density',
        'run adb -s fake-1 shell wm density reset',
        ('', '320'),
      ),
    ]) {
      final rig = _Rig(marks: {mark});
      final run = await rig.run(args);
      expect(run.exitCode, 3, reason: '$mark\n${run.why}');
      expect(run.calls, [
        ..._before,
        'command',
        ..._trap,
      ], reason: '$mark\n${run.why}');
      expect(run.stderr, contains(byHand), reason: mark);
      expect(rig.display, left, reason: '$mark: the other override is reset');
    }

    // A force-stop that fails leaves the display right, so the command's 0
    // stands, as the ruling says.
    final stopFails = _Rig(marks: {'fail-stop'});
    var run = await stopFails.run(args);
    expect(run.exitCode, 0, reason: run.why);
    expect(run.stderr, contains('could not stop $_pkg'));
    expect(stopFails.display, ('', ''));

    // A TERM keeps its 143 when a reset fails.
    final signalled = _Rig(marks: {'hang', 'fail-reset-density'});
    run = await signalled.run(args, signal: ProcessSignal.sigterm);
    expect(run.exitCode, 143, reason: run.why);
    expect(run.calls, [
      ..._before,
      'command',
      'start',
      'term',
      ..._trap,
    ], reason: run.why);
    expect(signalled.display, ('', '320'));
  });

  test('an override that does not read back stops it before the command, with the display reset', () async {
    for (final (what, rig, calls, says) in [
      (
        'a density the device did not take',
        _Rig(marks: {'ignore-density'}),
        [..._before, ..._trap],
        'Override density: 320',
      ),
      (
        'another size, left from before',
        _Rig(marks: {'ignore-size'}, size: '1280x720'),
        [..._before, ..._trap],
        'Override size: 1920x1080',
      ),
      (
        // Read as text that starts with the line, 3200 would pass for 320.
        'a density of 3200',
        _Rig(marks: {'ignore-density'}, density: '3200'),
        [..._before, ..._trap],
        'Override density: 320',
      ),
      (
        'a size that could not be set',
        _Rig(marks: {'fail-set-size'}),
        [_devices, _setSize, ..._trap],
        'could not set the display to 1920x1080',
      ),
    ]) {
      final run = await rig.run(['--serial', 'fake-1', '--', 'fake-command']);
      expect(run.exitCode, 2, reason: '$what\n${run.why}');
      expect(
        run.calls,
        calls,
        reason:
            '$what: the command never runs, and the trap still stops '
            'the app and resets the display\n${run.why}',
      );
      expect(run.stderr, contains(says), reason: '$what\n${run.why}');
      expect(rig.display, ('', ''), reason: what);
    }

    // A read-back that fails while a reset fails too keeps its 2: exit 3 is
    // for a command that succeeded (the 3B-11 re-review's N2). The reset that
    // failed is still said, with the command to run by hand.
    final rig = _Rig(marks: {'ignore-density', 'fail-reset-size'});
    final run = await rig.run(['--serial', 'fake-1', '--', 'fake-command']);
    expect(run.exitCode, 2, reason: run.why);
    expect(run.calls, [..._before, ..._trap], reason: run.why);
    expect(run.stderr, contains('Override density: 320'), reason: run.why);
    expect(
      run.stderr,
      contains('run adb -s fake-1 shell wm size reset'),
      reason: run.why,
    );
    expect(rig.display, ('1920x1080', ''));
  });

  test(
    'a TERM during the command resets the display and stops the app',
    () async {
      final rig = _Rig(marks: {'hang', 'reader'});
      final run = await rig.run([
        '--serial',
        'fake-1',
        '--',
        'fake-command',
      ], signal: ProcessSignal.sigterm);
      expect(run.exitCode, 143, reason: run.why);
      expect(
        run.calls,
        [..._before, 'command', 'start', 'term', ..._trap],
        reason:
            'the command is stopped, then the app, then the display is '
            'reset\n${run.why}',
      );
      expect(
        run.afterSignal,
        lessThan(const Duration(seconds: 10)),
        reason: 'the command hangs for 60 s, and the TERM must not wait for it',
      );
      expect(await rig.alive(run.saw['pid']!), isFalse, reason: 'the command');
      for (final pid in rig.readers) {
        expect(await rig.alive(pid), isFalse, reason: "the command's reader");
      }
      expect(rig.display, ('', ''));
    },
  );

  test(
    'an INT during the command, as Ctrl-C sends, does the same, with exit 130',
    () async {
      final rig = _Rig(marks: {'hang'});
      final run = await rig.run([
        '--serial',
        'fake-1',
        '--',
        'fake-command',
      ], signal: ProcessSignal.sigint);
      expect(run.exitCode, 130, reason: run.why);
      expect(run.calls, [
        ..._before,
        'command',
        'start',
        'term',
        ..._trap,
      ], reason: run.why);
      expect(run.afterSignal, lessThan(const Duration(seconds: 10)));
      expect(rig.display, ('', ''));
    },
  );

  // Ruling 3B-62, Minor 1: an operator's second Ctrl-C during the grace, or a
  // supervisor's second TERM, must not cut the trap short before the resets
  // (Ruling 3C-65). The pairs are the ones a dropped half of the trap's
  // `trap '' INT TERM` breaks (the 3B-11 re-review's N1): TERM then TERM, and
  // INT then TERM, for TERM's half; TERM then INT, a supervisor's TERM and an
  // operator's Ctrl-C during its grace, for INT's. INT then INT can break
  // under neither, since bash never runs the INT trap again while it runs.
  test('a second TERM or INT while the trap runs is ignored, and both overrides are still reset', () async {
    for (final (signal, second, code) in [
      (ProcessSignal.sigterm, ProcessSignal.sigterm, 143),
      (ProcessSignal.sigterm, ProcessSignal.sigint, 143),
      (ProcessSignal.sigint, ProcessSignal.sigterm, 130),
    ]) {
      final pair = '$signal, then $second';
      // The force-stop takes 2 s, and the second signal comes once it has
      // begun.
      final rig = _Rig(marks: {'hang', 'slow-stop'});
      final run = await rig.run(
        ['--serial', 'fake-1', '--', 'fake-command'],
        signal: signal,
        again: _forceStop,
        againSignal: second,
      );
      expect(
        run.sentAgain,
        isTrue,
        reason:
            '$pair: the second reached the script as its trap ran\n${run.why}',
      );
      expect(run.exitCode, code, reason: '$pair\n${run.why}');
      expect(run.calls, [
        ..._before,
        'command',
        'start',
        'term',
        ..._trap,
      ], reason: '$pair: the trap carries on to both resets\n${run.why}');
      expect(rig.display, ('', ''), reason: pair);
    }
  });

  test('it refuses a missing --serial or command with exit 2, before any device call', () async {
    for (final (args, says) in [
      (<String>[], 'name the device with --serial'),
      (['--serial'], '--serial needs a value'),
      (['--serial', '--', 'fake-command'], '--serial needs a value'),
      (['--', 'fake-command'], 'name the device with --serial'),
      (['--serial', 'fake-1'], 'name the command to run after --'),
      (['--serial', 'fake-1', '--'], 'name the command to run after --'),
      (
        ['--serial', 'fake-1', 'fake-command'],
        'unknown argument: fake-command',
      ),
      (
        ['--serial', 'fake-1', '--', 'no-such-command'],
        'cannot find the command no-such-command',
      ),
    ]) {
      final rig = _Rig();
      final run = await rig.run(args);
      final what = args.isEmpty ? '(no arguments)' : args.join(' ');
      expect(run.exitCode, 2, reason: '$what\n${run.why}');
      expect(run.stderr, allOf(contains(says), contains(_usage)), reason: what);
      expect(run.calls, isEmpty, reason: '$what: no device call, no command');
      expect(rig.display, ('', ''), reason: what);
    }

    // --help is no refusal: it prints the usage line and exits 0, before any
    // device call too.
    final rig = _Rig();
    final help = await rig.run(['--help']);
    expect(help.exitCode, 0, reason: help.why);
    expect(help.stdout.trim(), _usage);
    expect(help.calls, isEmpty);
  });
}
