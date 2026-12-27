part of 'cs3_client.dart';

/// Builds the engine's transport, in the client's worker, from
/// [Cs3Client.start]'s arguments. A top-level function, since it's sent to the
/// worker. Tests pass a fake engine through [Cs3Client.transportFactory].
@visibleForTesting
typedef Cs3TransportFactory = Future<Cs3Transport> Function(
  String dataDir,
  String? java,
  List<String> jvmFlags,
);

/// How the client's worker reaches the engine: built there by a
/// [Cs3TransportFactory], and used only there. The desktops' owns the `java`
/// process, which can't leave the isolate that started it.
@visibleForTesting
abstract interface class Cs3Transport {
  /// Sends request [id], whose JSON text is [request], and completes with the
  /// engine's response, decoded: `{id, result}` or `{id, error}`. Fails with a
  /// [StateError] once the engine has ended.
  Future<Map<String, dynamic>> send(int id, String request);

  /// The engine's events, as the JSON text it wrote, where they reach the
  /// worker (the desktops'). Each goes to the root isolate as it is, and is
  /// decoded there.
  Stream<String> get events;

  /// Whether the engine's events reach the root isolate over the `cs3_engine`
  /// channel instead (Android, iOS): a worker can't receive platform messages,
  /// so the root isolate's handler does.
  bool get eventsOnChannel;

  /// The engine's own process, where it has one (the desktops'). Should the
  /// worker die, the client ends it.
  int? get pid;

  /// Completes when the engine has ended, closed or not, with what the requests
  /// it leaves fail with: before they fail, so the client is seen stopped
  /// first. Android's and iOS's engine lives as long as the app.
  Future<String> get ended;

  /// Stops the engine: the desktops' `java` process exits, releasing the files
  /// it held, before this completes.
  Future<void> close();
}

/// The platform's own transport: Android's and iOS's channel, the desktops'
/// `java` sidecar.
Future<Cs3Transport> _platformTransport(
  String dataDir,
  String? java,
  List<String> jvmFlags,
) async => Platform.isAndroid || Platform.isIOS
    ? _ChannelTransport(dataDir)
    : await _SidecarTransport.start(dataDir, java, jvmFlags);

/// What the root isolate starts the worker with.
final class _WorkerStart {
  const _WorkerStart({
    required this.root,
    required this.token,
    required this.transport,
    required this.dataDir,
    required this.java,
    required this.jvmFlags,
  });

  final SendPort root;

  /// Android's and iOS's: the worker's link to the platform goes through the
  /// root isolate's.
  final RootIsolateToken? token;
  final Cs3TransportFactory transport;
  final String dataDir;
  final String? java;
  final List<String> jvmFlags;
}

// The root isolate to the worker.

/// One request: [Cs3Client.request]'s.
final class _WorkerCall {
  const _WorkerCall(this.id, this.method, this.params, this.parse);

  final int id;
  final String method;
  final Map<String, Object?> params;
  final Cs3ResultParser? parse;
}

/// [Cs3Client.close]: stop the engine, then exit.
final class _WorkerClose {
  const _WorkerClose();
}

// The worker to the root isolate. Events go as the engine's JSON text, a bare
// string.

/// The transport is up: requests go to [commands].
final class _WorkerReady {
  const _WorkerReady(this.commands, this.pid, {required this.eventsOnChannel});

  final SendPort commands;
  final int? pid;
  final bool eventsOnChannel;
}

/// The transport didn't start; the worker exits.
final class _WorkerStartFailed {
  const _WorkerStartFailed(this.error);

  final Object error;
}

final class _WorkerAnswer {
  const _WorkerAnswer(this.id, this.value);

  final int id;
  final Object? value;
}

final class _WorkerFailure {
  const _WorkerFailure(this.id, this.error);

  final int id;
  final Object error;
}

/// The engine ended by itself, with [reason]; the worker exits.
final class _WorkerGone {
  const _WorkerGone(this.reason);

  final String reason;
}

/// The worker isolate's entry point.
Future<void> _workerMain(_WorkerStart start) async {
  final root = start.root;
  // Before the transport's first call: a channel in a worker goes through this.
  if (start.token case final token?) {
    BackgroundIsolateBinaryMessenger.ensureInitialized(token);
  }
  final Cs3Transport transport;
  try {
    transport = await start.transport(
      start.dataDir,
      start.java,
      start.jvmFlags,
    );
  } catch (error) {
    Isolate.exit(
      root,
      _WorkerStartFailed(
        error is Cs3EngineException ? error : _startError(error),
      ),
    );
  }
  var closing = false;
  final commands = RawReceivePort((Object? message) {
    switch (message) {
      case _WorkerCall call:
        unawaited(_run(transport, call, root));
      case _WorkerClose():
        closing = true;
        unawaited(_close(transport));
    }
  }, 'cs3-engine requests');
  transport.events.listen(root.send);
  // At once, before the calls it leaves fail here: the root isolate stops the
  // client, then fails them, so a caller sees it stopped. Answers the engine
  // wrote before it ended have gone already.
  unawaited(
    transport.ended.then((reason) {
      if (!closing) Isolate.exit(root, _WorkerGone(reason));
    }),
  );
  root.send(
    _WorkerReady(
      commands.sendPort,
      transport.pid,
      eventsOnChannel: transport.eventsOnChannel,
    ),
  );
}

Cs3EngineException _startError(Object error) =>
    Cs3EngineException('EngineStartError', '$error');

Future<void> _close(Cs3Transport transport) async {
  try {
    await transport.close();
  } catch (_) {
    // Gone already.
  }
  Isolate.exit();
}

/// Encodes [call], sends it, decodes the answer and runs its parser, then sends
/// the root isolate what came of it.
Future<void> _run(
  Cs3Transport transport,
  _WorkerCall call,
  SendPort root,
) async {
  Object message;
  try {
    final response = await transport.send(
      call.id,
      jsonEncode({'id': call.id, 'method': call.method, 'params': call.params}),
    );
    message = _answer(call, response);
  } catch (error) {
    message = _WorkerFailure(call.id, error);
  }
  try {
    root.send(message);
  } catch (error) {
    // What the parser made, or the error, can't leave the isolate (it holds a
    // socket, a port, a process).
    root.send(
      message is _WorkerAnswer
          ? _WorkerFailure(
              call.id,
              Cs3EngineException('ParseError', '${error.runtimeType}'),
            )
          : _WorkerFailure(call.id, StateError('$error')),
    );
  }
}

Object _answer(_WorkerCall call, Map<String, dynamic> response) {
  if (response['error'] case final Map<String, dynamic> error) {
    return _WorkerFailure(call.id, _engineError(error));
  }
  final result = response['result'];
  final decoded = result is Map<String, dynamic>
      ? result
      : <String, dynamic>{'value': result};
  final parse = call.parse;
  if (parse == null) return _WorkerAnswer(call.id, decoded);
  try {
    return _WorkerAnswer(call.id, parse(decoded));
  } catch (error) {
    // Its type only: the message may quote the payload, which may hold a secret
    // or an address with its token.
    return _WorkerFailure(
      call.id,
      Cs3EngineException('ParseError', '${error.runtimeType}'),
    );
  }
}

/// The engine's error object, as engine 0.4.0 writes it: `{type, message,
/// trace?, outOfMemory?, maxMemoryMb?}`.
Cs3EngineException _engineError(Map<String, dynamic> error) =>
    Cs3EngineException.named(
      error['type'] as String? ?? 'Error',
      error['message'] as String? ?? '',
      trace: error['trace'] as String?,
      outOfMemory: error['outOfMemory'] == true,
      maxMemoryMb: (error['maxMemoryMb'] as num?)?.toInt(),
    );
