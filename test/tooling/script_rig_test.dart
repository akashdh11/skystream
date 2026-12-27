// The shared fake-command rig (test/tooling/support/script_rig.dart) itself: a fake answers by its table and logs each
// call with its time, a run reaches its script by its shebang through perl with PATH and HOME alone, and a signal
// reaches the run's process group, whose leftovers the tear-down ends before it removes the rig. Since Task 3E-11a's
// review (Ruling 3E-61): a side effect runs in the caller's folder, `*` takes no word too, a logged call matches a row's
// words as the fake does, a script with no shebang never runs, and a table the fake can't write is refused.
@TestOn('!windows')
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'support/script_rig.dart';

/// Writes [body] to [path] as a script its shebang runs.
File _script(String path, String body) {
  final file = File(path)..writeAsStringSync(body);
  final chmod = Process.runSync('chmod', ['+x', path]);
  expect(chmod.exitCode, 0, reason: '${chmod.stderr}');
  return file;
}

/// Whether [pid] is a running process. One that has ended may wait a moment to be reaped, and a process that is not
/// yet reaped still answers kill -0, so this looks again for up to 3 s.
Future<bool> _alive(String pid) async {
  for (var i = 0; i < 30; i++) {
    if (Process.runSync('kill', ['-0', pid]).exitCode != 0) return false;
    await Future<void>.delayed(const Duration(milliseconds: 100));
  }
  return true;
}

/// Whether [pid] is running at this moment.
bool _running(String pid) => Process.runSync('kill', ['-0', pid]).exitCode == 0;

void main() {
  test('a fake command answers by its table, its n-th call by the n-th answer, and logs each call with its time', () async {
    final rig = await ScriptRig.create();
    final root = rig.root.path;
    const start = ['shell', 'am', 'start'];
    const anySerial = ['-s', '*', 'logcat'];
    const table = [
      FakeCall(['devices'], stdout: 'List of devices attached\n'),
      // Listed out of order: the call's count picks the answer, not the row's place.
      FakeCall(start, count: 2, stderr: 'second\n', exitCode: 3),
      FakeCall(start, count: 1, stdout: 'first\n'),
      FakeCall(
        start,
        count: 3,
        stdout: 'third\n',
        delay: Duration(milliseconds: 400),
        // It sees the call's words, and runs before the answer, in the caller's folder: the root, which the script
        // below works from.
        sideEffect: 'printf "effect of %s\\n" "\$*"; : > effect',
      ),
      FakeCall(start, stdout: 'later\n'),
      FakeCall(anySerial, stdout: 'any serial\n'),
      FakeCall(['install'], count: 1, stdout: 'once\n'),
    ];
    rig.fakeCommand('adb', table);
    const calls = [
      'shell am start',
      'devices',
      'shell am start',
      'devices',
      'shell am start',
      'shell am start',
      'shell am start',
      '-s fake-1 logcat',
      '-s other logcat',
      // A `*` takes no word too.
      '-s logcat',
      'install',
      'install',
      'reboot now',
    ];
    File('$root/calls.txt').writeAsStringSync(calls.map((c) => '$c\n').join());
    Directory('$root/answers').createSync();
    // Makes each call in turn, from the fake on PATH, and keeps its answer.
    final script = _script('$root/calls.sh', r'''#!/bin/bash
cd "$(dirname "$0")" || exit 2
n=0
while IFS= read -r call; do
  n=$((n + 1))
  # shellcheck disable=SC2086 # the call's words, split
  adb $call > "answers/$n.out" 2> "answers/$n.err"
  echo $? > "answers/$n.code"
done < calls.txt
''');
    final before = DateTime.now();
    final run = await rig.run([script.path]);
    expect(await run.exitCode, 0, reason: run.stderr);
    final after = DateTime.now();

    List<String> answer(int n) => [
      for (final part in ['out', 'err', 'code'])
        File('$root/answers/$n.$part').readAsStringSync(),
    ];
    expect(
      [for (var n = 1; n <= calls.length; n++) answer(n)],
      [
        ['first\n', '', '0\n'],
        ['List of devices attached\n', '', '0\n'],
        ['', 'second\n', '3\n'],
        ['List of devices attached\n', '', '0\n'],
        ['effect of shell am start\nthird\n', '', '0\n'],
        ['later\n', '', '0\n'],
        ['later\n', '', '0\n'],
        ['any serial\n', '', '0\n'],
        ['any serial\n', '', '0\n'],
        ['any serial\n', '', '0\n'],
        ['once\n', '', '0\n'],
        ['', 'fake adb: unexpected call: install\n', '65\n'],
        ['', 'fake adb: unexpected call: reboot now\n', '65\n'],
      ],
      reason:
          'the n-th start gets the n-th answer whatever comes between, '
          'later ones the fixed answer, and a call no row takes is unexpected',
    );
    expect(
      File('$root/effect').existsSync(),
      isTrue,
      reason: "the side effect's relative file, in the caller's folder",
    );

    final log = rig.log;
    expect(
      [for (final call in log) '${call.name} ${call.words.join(' ')}'],
      [for (final call in calls) 'adb $call'],
      reason: 'every call, in order, the unexpected ones among them',
    );
    expect(log[9].words, ['-s', 'logcat']);
    expect(log[10].words, ['install']);
    expect(log[12].words, ['reboot', 'now']);
    // A logged call matches a row's words as the fake matched them: the first row whose words take it is the one that
    // answered it, and a call no row takes matches none.
    String? takenBy(LoggedCall call) {
      for (final row in table) {
        if (call.matches(row.words)) return row.words.join(' ');
      }
      return null;
    }

    expect(
      [for (final call in log) takenBy(call)],
      [
        'shell am start',
        'devices',
        'shell am start',
        'devices',
        'shell am start',
        'shell am start',
        'shell am start',
        '-s * logcat',
        '-s * logcat',
        '-s * logcat',
        'install',
        'install',
        null,
      ],
    );
    expect(log[7].matches(const ['-s', 'fake-1', 'logcat']), isTrue);
    expect(
      log[7].matches(const ['-s', 'fake-1']),
      isFalse,
      reason: 'every word',
    );
    expect(
      log[7].matches(const ['*']),
      isTrue,
      reason: '`*` alone takes any call',
    );
    expect(log[9].matches(const ['-s', '*', '*', 'logcat']), isTrue);
    expect(log[9].matches(const ['-s', '*', 'logcat', '*']), isTrue);
    expect(log[9].matches(const ['*', 'logcat', 'now']), isFalse);
    for (final call in log) {
      expect(
        call.time.isBefore(before) || call.time.isAfter(after),
        isFalse,
        reason:
            '$call was logged at ${call.time}, outside the run ($before to $after)',
      );
    }
    for (var i = 1; i < log.length; i++) {
      expect(
        log[i].time.isBefore(log[i - 1].time),
        isFalse,
        reason: 'logged out of order: ${log[i - 1]} then ${log[i]}',
      );
    }
    expect(
      log[5].time.difference(log[4].time),
      greaterThanOrEqualTo(const Duration(milliseconds: 400)),
      reason: "the third start's answer waits 400 ms, and the next call comes after it",
    );
  });

  test('a run reaches its script by shebang through perl and sees only PATH and HOME', () async {
    final rig = await ScriptRig.create();
    final root = rig.root.path;
    // Perl, which neither bash nor sh can run: only the shebang's perl can.
    final script = _script('$root/report.pl', r'''#!/usr/bin/env perl
use strict;
use warnings;
use Cwd qw(getcwd);
print "$_=$ENV{$_}\n" for sort keys %ENV;
print STDERR join("\n",
  'args=' . join('|', @ARGV),
  'cwd=' . getcwd(),
  'leader=' . (getpgrp() == $$ ? 'yes' : 'no'),
  'sigint=' . ($SIG{INT} // 'DEFAULT')), "\n";
exit 3;
''');
    final home = Platform.environment['HOME'] ?? root;
    final testPath = Platform.environment['PATH'] ?? '';
    final path = ['$root/bin', if (testPath.isNotEmpty) testPath].join(':');

    final plain = await rig.run([script.path, 'one', 'two words']);
    expect(await plain.exitCode, 3, reason: plain.stderr);
    expect(
      plain.stdout,
      'HOME=$home\nPATH=$path\n',
      reason: "nothing of the test's environment but PATH, with the fakes first, and HOME",
    );
    expect(plain.stderr.split('\n'), [
      'args=one|two words',
      'cwd=${rig.root.resolveSymbolicLinksSync()}',
      // perl started it, in a process group of its own, with SIGINT at its default.
      'leader=yes',
      'sigint=DEFAULT',
      '',
    ]);

    final more = await rig.run([script.path], env: {'SCRIPT_RIG_X': 'y z'});
    expect(await more.exitCode, 3, reason: more.stderr);
    expect(more.stdout, 'HOME=$home\nPATH=$path\nSCRIPT_RIG_X=y z\n');
  });

  test("a signal reaches the run's process group, and tear-down ends what is left of it and removes the root", () async {
    late final ScriptRig rig;
    final left = <String>[];
    // Added before the rig's own tear-down, so it runs after it.
    addTearDown(() async {
      for (final pid in left) {
        expect(
          await _alive(pid),
          isFalse,
          reason: "pid $pid outlived the rig's tear-down",
        );
      }
      expect(rig.root.existsSync(), isFalse, reason: 'the root is left');
    });
    rig = await ScriptRig.create();
    final root = rig.root.path;
    // A call that leaves a process TERM can't end, in whatever group it ran in.
    rig.fakeCommand('leave', [
      FakeCall(
        const [],
        sideEffect:
            "(trap '' TERM; exec /bin/sleep 300) > /dev/null 2>&1 &\n"
            "echo \$! >> '$root/left'",
      ),
    ]);
    final script = _script('$root/group.sh', r'''#!/bin/bash
here=$(cd "$(dirname "$0")" && pwd)
trap 'echo "the script heard TERM" >> "$here/heard"; exit 143' TERM
# In the run's group: a child that hears TERM, and one that ignores it.
(trap 'echo "its child heard TERM" >> "$here/heard"; exit 0' TERM; /bin/sleep 300 & wait) &
(trap '' TERM; exec /bin/sleep 300) > /dev/null 2>&1 &
echo $! >> "$here/left"
# In a group of its own, as a step's: a fake call that leaves a process behind.
perl -e 'setpgrp(0, 0); exec @ARGV' leave
: > "$here/ready"
wait
''');
    final run = await rig.run([script.path]);
    final ready = File('$root/ready');
    for (var i = 0; i < 200 && !ready.existsSync(); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
    expect(ready.existsSync(), isTrue, reason: run.stderr);

    expect(run.signal(ProcessSignal.sigterm), isTrue);
    expect(await run.exitCode, 143, reason: run.stderr);
    final heardFile = File('$root/heard');
    List<String> heard() =>
        heardFile.existsSync() ? heardFile.readAsLinesSync() : const [];
    for (var i = 0; i < 40 && heard().length < 2; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
    expect(
      [...heard()]..sort(),
      ['its child heard TERM', 'the script heard TERM'],
      reason:
          'the signal reaches every process in the group, not the script alone',
    );
    left.addAll(File('$root/left').readAsLinesSync());
    expect(left, hasLength(2));
    for (final pid in left) {
      expect(
        _running(pid),
        isTrue,
        reason: 'pid $pid ignores TERM, so the tear-down has it to end',
      );
    }
    expect(
      rig.log.single.name,
      'leave',
      reason: 'the call in a group of its own, logged',
    );
  });

  // Ruling 3E-61 (Task 3E-11a's review, M2): perl's exec runs a file it can't exec under /bin/sh, bash on a Mac and
  // dash on Ubuntu, so a script that lost its shebang would pass here and fail there.
  test('a script named by a path with no shebang never runs: the run ends at once, 255, saying so', () async {
    final rig = await ScriptRig.create();
    final root = rig.root.path;
    // Its body, which /bin/sh would run, writes a file in the run's folder, the root.
    final bare = _script('$root/bare.sh', ': > ran\n');
    final run = await rig.run([bare.path]);
    expect(await run.exitCode, 255, reason: run.stderr);
    expect(run.stderr, 'script_rig: ${bare.path} has no shebang\n');
    expect(
      File('$root/ran').existsSync(),
      isFalse,
      reason: 'its body never ran',
    );
  });

  // Ruling 3E-61 (M7): each check of fakeCommand's arguments.
  test("fakeCommand refuses a name that isn't a plain command's, and a table it can't write or answer by: a NUL, a "
      'count below 1, an exit code outside 0 to 255, a negative delay, or two rows for one call', () async {
    final rig = await ScriptRig.create();
    for (final name in ['', '-x', '../adb', 'a/b', 'adb now']) {
      expect(
        () => rig.fakeCommand(name, const []),
        throwsArgumentError,
        reason: 'the name "$name"',
      );
    }
    for (final (why, table) in [
      (
        'a NUL in a word',
        const [
          FakeCall(['a\u0000b']),
        ],
      ),
      (
        'a NUL in its stdout',
        const [
          FakeCall(['x'], stdout: 'a\u0000b'),
        ],
      ),
      (
        'a NUL in its stderr',
        const [
          FakeCall(['x'], stderr: 'a\u0000b'),
        ],
      ),
      (
        'a NUL in its side effect',
        const [
          FakeCall(['x'], sideEffect: 'a\u0000b'),
        ],
      ),
      (
        'a count of 0',
        const [
          FakeCall(['x'], count: 0),
        ],
      ),
      (
        'an exit code of -1',
        const [
          FakeCall(['x'], exitCode: -1),
        ],
      ),
      (
        'an exit code of 256',
        const [
          FakeCall(['x'], exitCode: 256),
        ],
      ),
      (
        'a negative delay',
        const [
          FakeCall(['x'], delay: Duration(milliseconds: -1)),
        ],
      ),
      (
        'two rows for the second call',
        const [
          FakeCall(['x'], count: 2),
          FakeCall(['x'], count: 2, stdout: 'b'),
        ],
      ),
      (
        'two rows for every call',
        const [
          FakeCall(['x']),
          FakeCall(['x'], stdout: 'b'),
        ],
      ),
    ]) {
      expect(
        () => rig.fakeCommand('adb', table),
        throwsArgumentError,
        reason: why,
      );
    }
    expect(
      File('${rig.root.path}/bin/adb').existsSync(),
      isFalse,
      reason: 'and no fake was written for any',
    );
  });

  test('calling fakeCommand again for a name replaces that fake, and its counts start again from 1', () async {
    final rig = await ScriptRig.create();
    final script = _script(
      '${rig.root.path}/calls.sh',
      '#!/bin/bash\nadb x\nadb x\n',
    );
    rig.fakeCommand('adb', const [
      FakeCall(['x'], count: 1, stdout: 'first\n'),
      FakeCall(['x'], stdout: 'later\n'),
    ]);
    final first = await rig.run([script.path]);
    expect(await first.exitCode, 0, reason: first.stderr);
    expect(first.stdout, 'first\nlater\n');
    rig.fakeCommand('adb', const [
      FakeCall(['x'], count: 1, stdout: 'again\n'),
      FakeCall(['x'], stdout: 'then\n'),
    ]);
    final second = await rig.run([script.path]);
    expect(await second.exitCode, 0, reason: second.stderr);
    expect(
      second.stdout,
      'again\nthen\n',
      reason: "the new fake's first call is its first",
    );
  });
}
