import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_torrent_server/torrserver_binary.dart';

/// A process the tests start in place of TorrServer's: it prints what the test
/// tells it to, and ends when its stdin closes, as the real one does.
class FakeProcess implements Process {
  FakeProcess(this.pid, this.events, {this.onEnd}) {
    _stdin.stream.listen(
      null,
      onDone: () {
        stdinClosed = true;
        if (!runsOn) end();
      },
    );
  }

  final void Function()? onEnd;

  @override
  final int pid;

  /// Every process's story, in order: shared with [FakeProcesses].
  final List<String> events;

  bool killed = false;

  /// What it was killed with, once it was.
  ProcessSignal? killedWith;
  bool stdinClosed = false;

  /// It runs on after its stdin closed, until it is killed or the test ends
  /// it.
  bool runsOn = false;

  /// It runs on after it was killed too, until the test ends it.
  bool diesLate = false;

  /// The system holds it a while after its output ended, until [letGo].
  bool exitsLate = false;

  final _out = StreamController<List<int>>();
  final _err = StreamController<List<int>>();
  final _stdin = StreamController<List<int>>();
  final _exit = Completer<int>();

  /// Writes [line] and a newline to stdout.
  void say(String line) => _out.add(utf8.encode('$line\n'));

  /// Writes [line] and a newline to stderr, where TorrServer logs.
  void log(String line) => _err.add(utf8.encode('$line\n'));

  /// Writes [text] to stdout as it is, newline or not.
  void write(String text) => _out.add(utf8.encode(text));

  /// Writes [bytes] to stdout as they are, text or not.
  void writeBytes(List<int> bytes) => _out.add(bytes);

  /// The process ends: its stdout and stderr close.
  void end() {
    if (outputEnded) return;
    events.add('end $pid');
    onEnd?.call();
    _out.close();
    _err.close();
    if (!exitsLate) letGo();
  }

  /// Whether its stdout and stderr have closed.
  bool get outputEnded => _out.isClosed;

  /// The system lets go of it.
  void letGo() => _exit.complete(0);

  @override
  Future<int> get exitCode => _exit.future;

  @override
  Stream<List<int>> get stdout => _out.stream;

  @override
  Stream<List<int>> get stderr => _err.stream;

  @override
  late final IOSink stdin = IOSink(_stdin);

  /// Completes when its stdin closes.
  Future<void> get stdinDone => _stdin.done;

  /// Whether somebody reads its stderr: a full pipe would stop it.
  bool get logIsRead => _err.hasListener;

  @override
  bool kill([ProcessSignal signal = ProcessSignal.sigterm]) {
    events.add('kill $pid');
    killed = true;
    killedWith = signal;
    if (!diesLate) end();
    return true;
  }
}

/// The machine's processes, as the tests stand in for them: what `/bin/ps`
/// lists, each process started and each ended.
class FakeProcesses implements TorrServerProcesses {
  /// The command line of each process `/bin/ps` lists, by pid: what the test
  /// puts there, and each one started, as long as it runs.
  final Map<int, String> running = {};

  /// The pids of processes that take no notice of a SIGTERM.
  final Set<int> deaf = {};

  /// Holds `/bin/ps` until completed.
  Completer<void>? holdPs;

  /// What `/bin/ps` fails with, if it does.
  Object? psError;

  /// Every command run, process started and process ended, in order.
  final List<String> events = [];

  /// Each process started: its binary, its arguments, its environment.
  final List<
    ({String binary, List<String> arguments, Map<String, String>? environment})
  >
  starts = [];

  final List<FakeProcess> started = [];

  /// The port the next process prints in its TORRSERVER line.
  int torrServerPort = 47800;

  /// What a process does once started; by default it prints its port.
  void Function(FakeProcess process)? onStart;

  @override
  Future<ProcessResult> run(String executable, List<String> arguments) async {
    events.add([executable, ...arguments].join(' '));
    if (executable == '/bin/ps') await holdPs?.future;
    if (psError case final error? when executable == '/bin/ps') throw error;
    final listing = executable == '/bin/ps'
        ? [
            for (final MapEntry(:key, :value) in running.entries)
              '${'$key'.padLeft(5)} $value',
          ].join('\n')
        : '';
    return ProcessResult(0, 0, listing, '');
  }

  @override
  Future<Process> start(
    String binary,
    List<String> arguments, {
    Map<String, String>? environment,
  }) async {
    final id = 7000 + started.length;
    final process = FakeProcess(id, events, onEnd: () => running.remove(id));
    running[id] = [binary, ...arguments].join(' ');
    events.add('start $id');
    starts.add((
      binary: binary,
      arguments: arguments,
      environment: environment,
    ));
    started.add(process);
    final line = 'TORRSERVER $torrServerPort';
    final act = onStart ?? (process) => process.say(line);
    scheduleMicrotask(() => act(process));
    return process;
  }

  @override
  bool kill(int pid, ProcessSignal signal) {
    final forGood = signal == ProcessSignal.sigkill;
    events.add(forGood ? 'kill -9 $pid' : 'kill $pid');
    if (deaf.contains(pid) && !forGood) return true;
    for (final process in started) {
      if (process.pid == pid) process.end();
    }
    return running.remove(pid) != null;
  }
}
