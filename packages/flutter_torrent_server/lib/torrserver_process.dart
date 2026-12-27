import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import 'src/auth_token.dart';
import 'torrserver_binary.dart';

/// Where TorrServer listens on loopback, and the per-launch token its
/// privileged endpoints take. No record: one prints its token.
class TorrServerEndpoint {
  const TorrServerEndpoint(this.port, this.token);

  final int port;
  final String token;
}

/// TorrServer's process: its binary in `-app` mode. It ends when the app's end
/// of its stdin closes, so it never outlives the app, even one that crashed.
class TorrServerProcess {
  TorrServerProcess(
    this.binary, {
    this.startTimeout = const Duration(seconds: 30),
    this.stopGrace = const Duration(seconds: 3),
  });

  /// The binary it runs.
  final TorrServerBinary binary;

  /// How long a start waits for the `TORRSERVER <port>` line: TorrServer
  /// opens its database (bolt waits up to 5 s for its lock) and its client
  /// before it prints it.
  final Duration startTimeout;

  /// How long a stop gives the process to end after its stdin closes (it
  /// stops its client, which takes its router mappings away) before it is
  /// killed, and a killed one to be gone.
  final Duration stopGrace;

  static final RegExp _portLine = RegExp(r'^TORRSERVER (\d{1,5})$');

  /// How its log says why it did not start.
  static const String _whyNot = 'TorrServer did not start: ';

  Process? _process;

  /// Completes when [_process] ends.
  Future<void>? _processEnded;
  TorrServerEndpoint? _endpoint;

  /// The last start or stop asked for.
  Future<void> _last = Future<void>.value();

  /// Where the running TorrServer listens; null while none runs.
  TorrServerEndpoint? get endpoint => _endpoint;

  /// Starts TorrServer unless it runs, and returns where it listens. A start
  /// during a stop waits for it: the stop holds the database.
  Future<TorrServerEndpoint> start() => _inTurn(_start);

  /// Ends TorrServer: its stdin closes, which it takes as the app's end; one
  /// still running after [stopGrace] is killed. A stop during a start waits
  /// for the start.
  Future<void> stop() => _inTurn(_stop);

  Future<T> _inTurn<T>(Future<T> Function() call) {
    final result = _last.then((_) => call());
    _last = result.then<void>((_) {}, onError: (_) {});
    return result;
  }

  Future<TorrServerEndpoint> _start() async {
    final running = _endpoint;
    if (running != null) return running;
    final (:path, :folder) = await binary.ready();
    final token = generateAuthToken();
    debugPrint('Starting TorrServer');
    final ended = Completer<void>();
    final process = await binary.start(
      path,
      ['-app', '-d', folder],
      token: token,
      ended: ended.future,
    );
    final started = Completer<TorrServerEndpoint>();
    // Both streams are read for the process's whole life: a full pipe would
    // stop it. What it logs there goes no further, but for why it did not
    // start: it names torrents and this machine's addresses. Its stdout ending
    // is its death, on every OS (a detached process on Linux has no exit code
    // to wait for).
    process.stdout
        .transform(const Utf8Decoder(allowMalformed: true))
        .transform(const LineSplitter())
        .listen(
          (line) {
            final port = int.parse(_portLine.firstMatch(line)?[1] ?? '0');
            if (started.isCompleted || port == 0 || port > 65535) return;
            // Here, not in the start that waits for it: a process that dies
            // with this line must find its endpoint to take it away.
            _process = process;
            _processEnded = ended.future;
            started.complete(_endpoint = TorrServerEndpoint(port, token));
          },
          onError: (Object _) {}, // The end follows.
          onDone: () {
            ended.complete();
            if (!started.isCompleted) {
              started.completeError(Exception('it ended before its port line'));
            }
            if (!identical(_process, process)) return;
            _process = null;
            _processEnded = null;
            _endpoint = null;
            debugPrint('TorrServer ended');
          },
        );
    String? whyNot;
    process.stderr
        .transform(const Utf8Decoder(allowMalformed: true))
        .transform(const LineSplitter())
        .listen((line) {
          if (!line.startsWith(_whyNot)) return;
          debugPrint(line);
          whyNot = line;
        }, onError: (Object _) {});
    final limit = Timer(startTimeout, () {
      if (!started.isCompleted) {
        started.completeError(Exception('it printed no port'));
      }
    });
    try {
      return await started.future;
    } catch (e) {
      await _kill(process, ended.future);
      throw Exception(whyNot ?? '$_whyNot$e');
    } finally {
      limit.cancel();
    }
  }

  Future<void> _stop() async {
    final process = _process;
    final ended = _processEnded;
    _process = null;
    _processEnded = null;
    _endpoint = null;
    if (process == null || ended == null) return;
    try {
      await process.stdin.close();
    } catch (_) {
      // Gone already: its stdout closed too.
    }
    await ended.timeout(stopGrace, onTimeout: () => _kill(process, ended));
  }

  /// Ends [process] for good, and waits until it has let go of the database.
  /// A SIGTERM wouldn't do: `-app` takes one as it takes its stdin's end.
  Future<void> _kill(Process process, Future<void> ended) {
    process.kill(ProcessSignal.sigkill);
    return ended.timeout(stopGrace, onTimeout: () {});
  }
}
