// The shared rig for the host tests of the tool scripts (Ruling 3B-68's carry, plan 3E's Task 3E-11a): a temporary
// root whose bin/ holds fake commands, `adb` above all, each answering by a table of calls and answers and logging
// every call with its time, and the script under test run by its shebang through perl, with only PATH and HOME.
// What is pinned is what the script did, as the fakes saw it.
//
// Its parts: ScriptRig (the root, its fakes, its runs and its call log), FakeCall (a row of a fake's table),
// ScriptRun (a run in progress, then ended) and LoggedCall (a call a fake got, which matches a row's words as the fake
// does: LoggedCall.matches). shellQuoted puts a value in a side effect's shell as one word.
//
// A fake is a bash script that logs its call through perl, then answers by its table: a row's side effect, its delay,
// then its stdout and stderr and its exit code. At the test's tear-down the rig ends every process group its runs led
// or its fakes ran in, as a script under test that fails to stop a step can leave one, then removes its root.
//
// It needs perl on PATH when the rig is made, which it then runs by that path; ps, to find the test's own process
// group, which it never signals; and /bin/bash and /bin/sleep for the fakes.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// How a run starts: perl puts itself in a process group of its own, sets SIGINT to its default, then hands over to
/// the command, whose shebang picks what runs it. A test process with SIGINT ignored would otherwise give the script,
/// and every child, SIGINT ignored, and a script that tells the foreground from the background by it could not.
///
/// A script named by a path must start with `#!`, or the run ends at once, 255, saying so: perl's exec falls back to
/// /bin/sh for a file it can't exec, which is bash on a Mac and dash on Ubuntu, so a lost shebang would pass here and
/// fail there.
const _launcher =
    r'setpgrp(0, 0); $SIG{INT} = "DEFAULT"; '
    r'if ($ARGV[0] =~ m{/}) { open my $f, "<", $ARGV[0] or die "script_rig: cannot read $ARGV[0]: $!\n"; '
    r'read $f, my $head, 2; $head eq "#!" or die "script_rig: $ARGV[0] has no shebang\n" } '
    r'exec { $ARGV[0] } @ARGV or die "script_rig: cannot run $ARGV[0]: $!\n"';

/// What every fake runs first, through perl, with the rig's state folder, its name and the call's words: it logs the
/// call, notes the process group it ran in, takes the call by the first of its table's word lists that matches it,
/// counts it among that list's calls, and prints the index of the row that answers it, or `-` when none does.
///
/// The log holds, for each call and each ended by NUL: its time in microseconds, the fake's name, the number of its
/// words, then the words. The table holds, for each row and each ended by NUL: its count (empty for none), the number
/// of its words, then the words.
const _prologue = r'''
use strict;
use warnings;
use Fcntl qw(:flock O_RDWR O_CREAT SEEK_SET);
use Time::HiRes qw(time);
my ($dir, $name, @words) = @ARGV;
my $at = sprintf "%.0f", time * 1e6;
sub append {
  my ($file, $text) = @_;
  open my $fh, ">>", "$dir/$file" or die "fake $name: cannot write $file: $!\n";
  flock $fh, LOCK_EX or die "fake $name: cannot lock $file: $!\n";
  defined syswrite $fh, $text or die "fake $name: cannot write $file: $!\n";
  close $fh;
}
append("log", join "", map { "$_\0" } $at, $name, scalar @words, @words);
append("groups", getpgrp() . "\n");
open my $tf, "<", "$dir/$name.table" or die "fake $name: cannot read its table: $!\n";
my @fields = do { local $/; split /\0/, <$tf> // "", -1 };
close $tf;
pop @fields;
my @rows;
while (@fields) {
  my $count = shift @fields;
  my $n = shift @fields;
  push @rows, { count => length $count ? $count : undef, words => [splice @fields, 0, $n] };
}
sub matches {
  my ($pattern, $call) = @_;
  return !@$call unless @$pattern;
  my ($first, @rest) = @$pattern;
  if ($first eq "*") {
    for my $k (0 .. @$call) {
      return 1 if matches(\@rest, [@$call[$k .. $#$call]]);
    }
    return 0;
  }
  return @$call && $call->[0] eq $first && matches(\@rest, [@$call[1 .. $#$call]]);
}
my $key = sub { join "\0", scalar @{$_[0]}, @{$_[0]} };
my ($taken) = grep { matches($rows[$_]{words}, \@words) } 0 .. $#rows;
unless (defined $taken) {
  print "-\n";
  exit 0;
}
# The first row that matches is its word list's first row, whose index names the list's count.
my $list = $key->($rows[$taken]{words});
sysopen my $cf, "$dir/$name.$taken.count", O_RDWR | O_CREAT or die "fake $name: cannot count: $!\n";
flock $cf, LOCK_EX or die "fake $name: cannot lock its count: $!\n";
my $seen = <$cf>;
my $count = (defined $seen ? $seen : 0) + 1;
seek $cf, 0, SEEK_SET;
truncate $cf, 0;
print {$cf} "$count\n";
close $cf;
my @answering = grep { $key->($rows[$_]{words}) eq $list } 0 .. $#rows;
my ($row) = grep { defined $rows[$_]{count} && $rows[$_]{count} == $count } @answering;
($row) = grep { !defined $rows[$_]{count} } @answering unless defined $row;
print defined $row ? "$row\n" : "-\n";
''';

/// [text] as one word for bash, in single quotes: what a test interpolates into a side effect's shell, a path or a
/// line of a fake log, goes in this way.
String shellQuoted(String text) => "'${text.replaceAll("'", r"'\''")}'";

/// A temporary root with `bin/`, whose fake commands answer by their tables and log every call, and the runs of the
/// scripts under test, which find those fakes first on PATH.
final class ScriptRig {
  ScriptRig._(this.root, this._perl, this._ownGroup);

  /// Makes a rig in a new temporary folder, with an empty `bin/`. At the tear-down of the test that makes it (of its
  /// group, when made in `setUpAll`), the rig sends KILL to every process group its runs led or its fakes ran in, waits
  /// for its runs to end, and removes its root.
  static Future<ScriptRig> create() async {
    final perl =
        (Process.runSync('bash', ['-c', 'command -v perl']).stdout as String)
            .trim();
    if (perl.isEmpty) throw StateError('the script rig needs perl on PATH');
    // The test's own group, which a fake called from the test itself would note, and which is never signalled.
    final ownGroup = int.tryParse(
      (Process.runSync('ps', ['-o', 'pgid=', '-p', '$pid']).stdout as String)
          .trim(),
    );
    if (ownGroup == null) {
      throw StateError("the script rig can't read the test's process group");
    }
    final root = await Directory.systemTemp.createTemp('script_rig_');
    final rig = ScriptRig._(root, perl, ownGroup);
    addTearDown(rig._tearDown);
    rig._bin.createSync();
    rig._state.createSync();
    return rig;
  }

  /// The rig's temporary root. Its `bin/` holds the fakes and its `.rig/` the rig's own state: the call log, the fakes'
  /// tables and their counts. A test puts what else it needs anywhere in it. A run starts in it.
  final Directory root;

  final String _perl;
  final int _ownGroup;
  final _runs = <ScriptRun>[];

  Directory get _bin => Directory('${root.path}/bin');
  Directory get _state => Directory('${root.path}/.rig');

  /// Writes `bin/<name>`, a fake command that logs every call it gets and answers it by [table]: by the rows of the
  /// first word list in the table that matches the call, the row whose count is the call's count among the calls that
  /// list matched, else that list's row with no count. A call no row answers is unexpected: the fake says so on stderr,
  /// `fake <name>: unexpected call: <words>`, and exits 65.
  ///
  /// Calling it again for [name] replaces that fake, and starts its counts again.
  void fakeCommand(String name, List<FakeCall> table) {
    if (!RegExp(r'^[A-Za-z0-9_][A-Za-z0-9._+-]*$').hasMatch(name)) {
      throw ArgumentError.value(name, 'name', 'is not a plain command name');
    }
    final rows = <String>{};
    for (final row in table) {
      final texts = [...row.words, row.stdout, row.stderr, row.sideEffect];
      if (texts.any((text) => text.contains('\u0000'))) {
        throw ArgumentError.value(row, 'table', 'holds a NUL');
      }
      if (row.count case final count? when count < 1) {
        throw ArgumentError.value(count, 'count', 'counts from 1');
      }
      if (row.exitCode < 0 || row.exitCode > 255) {
        throw ArgumentError.value(row.exitCode, 'exitCode', 'is not 0 to 255');
      }
      if (row.delay.isNegative) {
        throw ArgumentError.value(row.delay, 'delay', 'is negative');
      }
      final call = [row.count ?? '', row.words.length, ...row.words];
      if (!rows.add(call.join('\u0000'))) {
        throw ArgumentError.value(
          row,
          'table',
          'answers the same call as an earlier row',
        );
      }
    }
    final tableText = StringBuffer();
    for (final row in table) {
      tableText.write('${row.count ?? ''}\u0000${row.words.length}\u0000');
      for (final word in row.words) {
        tableText.write('$word\u0000');
      }
    }
    final counts = RegExp('^${RegExp.escape(name)}\\.\\d+\\.count\$');
    for (final file in _state.listSync().whereType<File>()) {
      if (counts.hasMatch(file.path.split('/').last)) file.deleteSync();
    }
    File('${_state.path}/$name.table').writeAsStringSync('$tableText');
    final script = File('${_bin.path}/$name')
      ..writeAsStringSync(_fakeScript(name, table));
    final chmod = Process.runSync('chmod', ['755', script.path]);
    if (chmod.exitCode != 0) {
      throw StateError('chmod of ${script.path} failed: ${chmod.stderr}');
    }
  }

  String _fakeScript(String name, List<FakeCall> table) {
    final script = StringBuffer()
      ..writeln('#!/bin/bash')
      ..writeln(
        '# The fake $name of a script rig (test/tooling/support/script_rig.dart): '
        'it logs the call, then answers by its table.',
      )
      ..writeln(
        '__rig_row=\$(${shellQuoted(_perl)} -e ${shellQuoted(_prologue)} '
        '${shellQuoted(_state.path)} ${shellQuoted(name)} "\$@") || exit 70',
      )
      ..writeln(r'case $__rig_row in');
    for (final (i, row) in table.indexed) {
      script.writeln('$i)');
      if (row.sideEffect.isNotEmpty) script.writeln(row.sideEffect);
      if (row.delay > Duration.zero) {
        script.writeln('/bin/sleep ${row.delay.inMicroseconds / 1000000}');
      }
      if (row.stdout.isNotEmpty) {
        script.writeln("printf '%s' ${shellQuoted(row.stdout)}");
      }
      if (row.stderr.isNotEmpty) {
        script.writeln("printf '%s' ${shellQuoted(row.stderr)} >&2");
      }
      script
        ..writeln('exit ${row.exitCode}')
        ..writeln(';;');
    }
    script
      ..writeln('*)')
      ..writeln(
        "printf 'fake %s: unexpected call: %s\\n' ${shellQuoted(name)} \"\$*\" >&2",
      )
      ..writeln('exit 65')
      ..writeln(';;')
      ..writeln('esac');
    return '$script';
  }

  /// Starts [command], a script and its arguments, by the script's shebang through perl, which first makes the run a
  /// process group of its own. It starts in [root], with an empty stdin, and with nothing of the test's environment
  /// but PATH, with `bin/` first, and HOME; [env] adds to them, or replaces either. A script named by a path that
  /// doesn't start with `#!` never runs: the run ends at once, 255, saying so on stderr.
  Future<ScriptRun> run(
    List<String> command, {
    Map<String, String> env = const {},
  }) async {
    if (command.isEmpty) {
      throw ArgumentError.value(command, 'command', 'names nothing to run');
    }
    final testPath = Platform.environment['PATH'] ?? '';
    final process = await Process.start(
      _perl,
      ['-e', _launcher, ...command],
      workingDirectory: root.path,
      environment: {
        'PATH': [_bin.path, if (testPath.isNotEmpty) testPath].join(':'),
        'HOME': Platform.environment['HOME'] ?? root.path,
        ...env,
      },
      includeParentEnvironment: false,
    );
    final run = ScriptRun._(process);
    _runs.add(run);
    return run;
  }

  /// Every call the fakes got, in the order they got them, each with its time.
  List<LoggedCall> get log {
    final file = File('${_state.path}/log');
    if (!file.existsSync()) return const [];
    final fields = utf8
        .decode(file.readAsBytesSync(), allowMalformed: true)
        .split('\u0000');
    // The text after the last NUL ends no field.
    final ended = fields.length - 1;
    final calls = <LoggedCall>[];
    var i = 0;
    while (i + 3 <= ended) {
      final at = int.parse(fields[i]);
      final count = int.parse(fields[i + 2]);
      if (i + 3 + count > ended) break;
      calls.add(
        LoggedCall(
          fields[i + 1],
          List.unmodifiable(fields.sublist(i + 3, i + 3 + count)),
          DateTime.fromMicrosecondsSinceEpoch(at),
        ),
      );
      i += 3 + count;
    }
    return List.unmodifiable(calls);
  }

  /// The process groups the fakes noted they ran in.
  Set<int> get _loggedGroups {
    final file = File('${_state.path}/groups');
    if (!file.existsSync()) return const {};
    return {for (final line in file.readAsLinesSync()) ?int.tryParse(line)};
  }

  Future<void> _tearDown() async {
    final groups = {for (final run in _runs) run.pid, ..._loggedGroups}
      ..removeWhere((group) => group <= 1 || group == _ownGroup);
    for (final group in groups) {
      Process.killPid(-group, ProcessSignal.sigkill);
    }
    await Future.wait([
      for (final run in _runs)
        run.exitCode.timeout(const Duration(seconds: 10), onTimeout: () => -1),
    ]);
    // A process killed a moment ago may still be closing a file in the root.
    for (var attempt = 1; root.existsSync(); attempt++) {
      try {
        root.deleteSync(recursive: true);
      } on FileSystemException {
        if (attempt == 20) rethrow;
        await Future<void>.delayed(const Duration(milliseconds: 100));
      }
    }
  }
}

/// A row of a fake command's table: the words of a call, and the answer the fake gives it, to every such call or to
/// the n-th alone.
final class FakeCall {
  const FakeCall(
    this.words, {
    this.count,
    this.stdout = '',
    this.stderr = '',
    this.exitCode = 0,
    this.delay = Duration.zero,
    this.sideEffect = '',
  });

  /// The call's words, after the command's name. A word `*` stands for any number of words, none included; every other
  /// word matches itself alone.
  final List<String> words;

  /// The call this row answers, by its count among the calls its [words] matched, 1 for the first; null for every call
  /// that no row with a count answers.
  final int? count;

  /// What the answer prints on stdout.
  final String stdout;

  /// What the answer prints on stderr, after its stdout.
  final String stderr;

  /// The code the fake exits with.
  final int exitCode;

  /// How long the answer waits, after the side effect, before it prints.
  final Duration delay;

  /// A short shell snippet the fake runs before it answers, for what an answer does beyond printing: writing a file,
  /// leaving a process running, printing what a file holds, or setting a trap for the fake's end. It runs in the fake's
  /// own bash, with the call's words as `"$@"`, in the caller's working directory, so a relative path in it is the
  /// script's: the rig sets no other.
  final String sideEffect;

  @override
  String toString() => 'FakeCall(${words.join(' ')}, count: $count)';
}

/// A run the rig started, in a process group of its own.
final class ScriptRun {
  ScriptRun._(Process process) : pid = process.pid {
    final outDone = process.stdout
        .transform(const Utf8Decoder(allowMalformed: true))
        .forEach(_stdout.write)
        .catchError((Object _) {});
    final errDone = process.stderr
        .transform(const Utf8Decoder(allowMalformed: true))
        .forEach(_stderr.write)
        .catchError((Object _) {});
    unawaited(process.stdin.close().then<void>((_) {}, onError: (Object _) {}));
    _exitCode = process.exitCode.then((code) async {
      _ended = true;
      // Something the run left running can hold its stdout and stderr open.
      await Future.wait([outDone, errDone])
          .timeout(const Duration(seconds: 5), onTimeout: () => const []);
      return code;
    });
  }

  /// The run's process id: perl's, then the script's, once perl has handed over to it. It is also the id of the process
  /// group the run leads, so a signal to it alone reaches the script alone.
  final int pid;

  final _stdout = StringBuffer();
  final _stderr = StringBuffer();
  late final Future<int> _exitCode;
  var _ended = false;

  /// Completes once the run has ended, with its exit code, and once its stdout and stderr have closed, or 5 s after it
  /// ended: something it left running may hold them open.
  Future<int> get exitCode => _exitCode;

  /// What the run has printed on stdout, as UTF-8: all of it once [exitCode] has completed.
  String get stdout => '$_stdout';

  /// What the run has printed on stderr, as UTF-8: all of it once [exitCode] has completed.
  String get stderr => '$_stderr';

  /// Sends [signal] to the run's process group: the script, and whatever it started that leads no group of its own. In
  /// the moment before perl has made the group, it goes to perl alone. False when it reached nothing.
  bool signal(ProcessSignal signal) =>
      Process.killPid(-pid, signal) ||
      (!_ended && Process.killPid(pid, signal));
}

/// A call a fake command got.
final class LoggedCall {
  const LoggedCall(this.name, this.words, this.time);

  /// The fake's name: the command that was called.
  final String name;

  /// The call's words, after the name.
  final List<String> words;

  /// When the fake got the call, to the microsecond.
  final DateTime time;

  /// Whether a table's row of [pattern] takes this call, as the fake matches its rows: a word `*` stands for any
  /// number of words, none included, and every other word matches itself alone. A test picks calls from the
  /// [ScriptRig.log] by the words its fake's table gives, so the two never read a call apart.
  bool matches(List<String> pattern) => _wordsMatch(pattern, words);

  @override
  String toString() => [name, ...words].join(' ');
}

/// Whether [pattern] takes [words], as the fakes' prologue does: `*` stands for any number of words, none included.
bool _wordsMatch(List<String> pattern, List<String> words) {
  if (pattern.isEmpty) return words.isEmpty;
  final rest = pattern.sublist(1);
  if (pattern.first == '*') {
    for (var k = 0; k <= words.length; k++) {
      if (_wordsMatch(rest, words.sublist(k))) return true;
    }
    return false;
  }
  return words.isNotEmpty &&
      words.first == pattern.first &&
      _wordsMatch(rest, words.sublist(1));
}
