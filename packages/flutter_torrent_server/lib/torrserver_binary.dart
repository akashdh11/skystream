import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// The processes TorrServer's desktop binary needs: one object, so a test can
/// stand in for every one of them.
class TorrServerProcesses {
  const TorrServerProcesses();

  /// Runs [executable] to its end.
  Future<ProcessResult> run(String executable, List<String> arguments) =>
      Process.run(executable, arguments);

  /// Starts the binary: see [TorrServerBinary.startProcess].
  Future<Process> start(
    String binary,
    List<String> arguments, {
    Map<String, String>? environment,
  }) => TorrServerBinary.startProcess(
    binary,
    arguments,
    environment: environment,
  );

  /// Ends the process [pid].
  bool kill(int pid, ProcessSignal signal) => Process.killPid(pid, signal);
}

/// TorrServer's desktop binary: its install, the processes of it, and its end
/// for good. One object for an app run; TorrServerProcess runs it.
class TorrServerBinary {
  TorrServerBinary({
    this.processes = const TorrServerProcesses(),
    this.leftoverGrace = const Duration(seconds: 3),
    Future<Directory> Function()? supportDirectory,
    Future<ByteData> Function(String key)? loadAsset,
  }) : supportDirectory = supportDirectory ?? getApplicationSupportDirectory,
       loadAsset = loadAsset ?? rootBundle.load;

  /// The processes it is started, found and ended with.
  final TorrServerProcesses processes;

  /// How long a process that an earlier run left gets to end by itself before
  /// it is killed, and a killed one to be gone.
  final Duration leftoverGrace;

  /// The folder the binary and its database live in.
  final Future<Directory> Function() supportDirectory;

  /// The binary's bytes, from the plugin's assets.
  final Future<ByteData> Function(String key) loadAsset;

  /// How long a [shutDown] takes at most: four fifths of it for everything to
  /// end by itself, the rest for what it killed to let go of its files.
  @visibleForTesting
  Duration shutDownLimit = const Duration(seconds: 10);

  Future<({String path, String folder})>? _readying;
  bool _endedOurs = false;

  /// Each process of this binary that runs.
  final Set<Process> _running = {};

  /// Each process of this binary from the ask for it to its end.
  final Set<Future<void>> _untilEnded = {};

  bool _isShutDown = false;
  Future<void>? _shuttingDown;

  /// Whether [shutDown] was asked for: nothing of this binary starts any more.
  bool get isShutDown => _isShutDown;

  /// The binary this run installed, or found byte for byte the asset, and its
  /// length: a later start runs it again unread, while it is still that length
  /// (to compare its 13 MB takes a debug build a second).
  ({String path, int length})? _installed;

  /// Readies the binary for a start: servers of ours that an earlier run left
  /// behind are ended, and it is installed. Returns its path, and the folder
  /// it and its database live in. Two calls at the same time share one go: the
  /// process of one that didn't wait would be taken for a leftover.
  Future<({String path, String folder})> ready() =>
      _readying ??= _ready().whenComplete(() => _readying = null);

  Future<({String path, String folder})> _ready() async {
    refuseOnceShutDown();
    final name = binaryName;
    if (name == null) throw Exception('Unsupported platform for TorrServer');
    final dir = await supportDirectory();
    final binary = p.join(dir.path, name);

    // A process of ours that an earlier run left (the app crashed, or was an
    // older version, whose helper ran the binary with `-loader`) still holds
    // the binary and the database. It goes, and nothing else does: a process
    // is ended only when it runs this binary, from this app's own folder. A
    // TorrServer the user runs, or another SkyStream's, is never touched. Once
    // per app run: a process of this run that died is gone already, and one
    // that runs is no leftover.
    if (!_endedOurs) {
      _endedOurs = true;
      await _endOurServers(binary);
    }
    await _install(binary, name);
    return (path: binary, folder: dir.path);
  }

  /// Starts the installed binary at [path] in the mode [arguments] name, with
  /// [token] for its privileged endpoints. The caller reads its stdout, and
  /// completes [ended] when that closes: the process has ended then.
  Future<Process> start(
    String path,
    List<String> arguments, {
    required String token,
    required Future<void> ended,
  }) async {
    refuseOnceShutDown();
    final gone = Completer<void>();
    _untilEnded.add(gone.future);
    void letGo() {
      _untilEnded.remove(gone.future);
      gone.complete();
    }

    final Process process;
    try {
      // The token goes through the environment, never argv: argv is readable
      // by every process on the machine via `ps`.
      process = await processes.start(
        path,
        arguments,
        environment: {'TORRSERVER_AUTH_TOKEN': token},
      );
    } catch (_) {
      letGo();
      rethrow;
    }
    _running.add(process);
    unawaited(
      _exited(process, ended).whenComplete(() {
        _running.remove(process);
        letGo();
      }),
    );
    // Shut down while the system started it: it has nothing to finish yet.
    if (_isShutDown) process.kill(ProcessSignal.sigkill);
    return process;
  }

  /// Completes when [process] has [ended] and the system has let go of it: on
  /// Windows its binary can't be deleted before. A detached one (Linux's, see
  /// [startProcess]) has no exit code to wait for.
  static Future<void> _exited(Process process, Future<void> ended) async {
    await ended;
    if (!Platform.isLinux) await process.exitCode;
  }

  /// Throws once [shutDown] was asked for.
  void refuseOnceShutDown() {
    if (_isShutDown) throw Exception('TorrServer was shut down');
  }

  /// Ends every process of this binary, for good: nothing of it starts any
  /// more, and a start under way fails. Each process's stdin closes, which it
  /// takes as the app's end (it stops TorrServer, then itself); one that still
  /// runs when most of [shutDownLimit] is over is killed. It completes when
  /// they have ended and no install writes any more, at the limit at the
  /// latest, and never throws. A second call is the first one's.
  Future<void> shutDown() {
    _isShutDown = true;
    return _shuttingDown ??= _shutDown();
  }

  Future<void> _shutDown() async {
    final ended = Future.wait<void>([
      ..._untilEnded,
      ?_readying?.then<void>((_) {}, onError: (_) {}),
    ]);
    for (final process in _running) {
      unawaited(_closeStdin(process));
    }
    final byItself = shutDownLimit * 0.8;
    if (await ended
        .then((_) => true)
        .timeout(byItself, onTimeout: () => false)) {
      return;
    }
    for (final process in _running.toList()) {
      debugPrint('TorrServer did not end by itself');
      process.kill(ProcessSignal.sigkill);
    }
    await ended.timeout(shutDownLimit - byItself, onTimeout: () => const []);
  }

  static Future<void> _closeStdin(Process process) async {
    try {
      await process.stdin.close();
    } catch (_) {
      // Gone already: its stdout closed too.
    }
  }

  /// Copies the binary from the assets unless the one in [binary]'s place is
  /// byte for byte the asset (a new build can have the old one's size), and
  /// makes it executable.
  Future<void> _install(String binary, String name) async {
    final installed = _installed;
    if (installed != null && installed.path == binary) {
      final file = File(binary);
      if (await file.exists() && await file.length() == installed.length) {
        return;
      }
    }
    final asset = await loadAsset(
      'packages/flutter_torrent_server/assets/torrserver/$name',
    );
    final bytes = asset.buffer.asUint8List(
      asset.offsetInBytes,
      asset.lengthInBytes,
    );
    final file = File(binary);
    if (!await _holds(file, bytes)) {
      refuseOnceShutDown();
      // Not written into the old one: what a Mac starts from a file that was
      // changed while a process ran it is killed at once, at every start.
      final fresh = Platform.isWindows ? file : File('$binary.new');
      await fresh.create(recursive: true);
      await fresh.writeAsBytes(bytes, flush: true);
      if (!Platform.isWindows) {
        await processes.run('/bin/chmod', ['+x', fresh.path]);
        await fresh.rename(binary);
      }
    }
    _installed = (path: binary, length: bytes.length);
  }

  /// Whether [file] is [bytes], read a chunk at a time.
  static Future<bool> _holds(File file, Uint8List bytes) async {
    if (!await file.exists() || await file.length() != bytes.length) {
      return false;
    }
    var at = 0;
    await for (final chunk in file.openRead()) {
      for (var i = 0; i < chunk.length; i++) {
        if (chunk[i] != bytes[at + i]) return false;
      }
      at += chunk.length;
    }
    return at == bytes.length;
  }

  /// Starts the binary's process. On Linux it runs detached, not as the app's
  /// child: while Dart waits on a child it started, it collects any child of
  /// the app that ends, and a native library that runs a helper of its own then
  /// waits for it forever, which froze the player (2026-10-03). Its output,
  /// stdin and [Process.kill] work the same either way.
  static Future<Process> startProcess(
    String binary,
    List<String> arguments, {
    Map<String, String>? environment,
  }) => Process.start(
    binary,
    arguments,
    environment: environment,
    mode: Platform.isLinux
        ? ProcessStartMode.detachedWithStdio
        : ProcessStartMode.normal,
  );

  /// Ends every process that runs [binaryPath], and nothing else. They are gone
  /// when it completes, since their binary and database are taken next: one
  /// that doesn't end by itself within [leftoverGrace] is killed.
  Future<void> _endOurServers(String binaryPath) async {
    var servers = await serversRunning(binaryPath);
    for (final signal in [ProcessSignal.sigterm, ProcessSignal.sigkill]) {
      for (final pid in servers) {
        processes.kill(pid, signal);
      }
      final waited = Stopwatch()..start();
      while (servers.isNotEmpty && waited.elapsed < leftoverGrace) {
        await Future<void>.delayed(const Duration(milliseconds: 100));
        servers = await serversRunning(binaryPath);
      }
    }
  }

  /// The processes that run [binaryPath]: `ps` on macOS and Linux, PowerShell
  /// on Windows, each by its full path (one found on PATH can be anyone's). A
  /// process counts by the program it runs, by its full path - never by a
  /// name another program, or another app's copy, shares.
  Future<List<int>> serversRunning(String binaryPath) async {
    _notListed = null;
    try {
      if (Platform.isWindows) {
        final result = await processes
            .run(powershellFor(Platform.environment), [
              '-NoProfile',
              '-NonInteractive',
              '-Command',
              windowsServersQuery(binaryPath),
            ]);
        return [
          for (final line in LineSplitter.split('${result.stdout}'))
            ?int.tryParse(line.trim()),
        ];
      }
      // Each line is a pid and its command line, which for ours starts with
      // the binary's path.
      final result = await processes.run('/bin/ps', [
        '-A',
        '-ww',
        '-o',
        'pid=,args=',
      ]);
      return [
        for (final line in LineSplitter.split('${result.stdout}'))
          if (RegExp(r'^\s*(\d+) (.*)$').firstMatch(line) case final match?
              when match[2] == binaryPath ||
                  match[2]!.startsWith('$binaryPath '))
            int.parse(match[1]!),
      ];
    } catch (e) {
      debugPrint("Could not list TorrServer processes: $e");
      _notListed = e;
      return const [];
    }
  }

  /// Why [serversRunning] could not list them the last time, if it couldn't. An
  /// old server may run on then, and keep its binary and its database to itself.
  Object? get notListed => _notListed;
  Object? _notListed;

  /// Windows PowerShell's full path, under the system's own folder.
  static String powershellFor(Map<String, String> environment) =>
      '${environment['SystemRoot'] ?? r'C:\Windows'}'
      r'\System32\WindowsPowerShell\v1.0\powershell.exe';

  /// The PowerShell that prints the id of every process running
  /// [binaryPath] on Windows, one a line.
  static String windowsServersQuery(String binaryPath) {
    String quoted(String text) => "'${text.replaceAll("'", "''")}'";
    return 'Get-Process -Name ${quoted(p.windows.basenameWithoutExtension(binaryPath))}'
        ' -ErrorAction SilentlyContinue'
        ' | Where-Object { \$_.Path -eq ${quoted(binaryPath)} }'
        ' | ForEach-Object { \$_.Id }';
  }

  /// The binary for this machine, from the plugin's assets.
  static String? get binaryName {
    final version = Platform.version.toLowerCase();
    final isArm64 = version.contains("arm64") || version.contains("aarch64");

    if (Platform.isMacOS) {
      return isArm64 ? "TorrServer-darwin-arm64" : "TorrServer-darwin-amd64";
    }
    if (Platform.isLinux) {
      return isArm64 ? "TorrServer-linux-arm64" : "TorrServer-linux-amd64";
    }
    if (Platform.isWindows) {
      return isArm64
          ? "TorrServer-windows-arm64.exe"
          : "TorrServer-windows-amd64.exe";
    }
    return null;
  }
}
