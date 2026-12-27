/// The engine's client (plan 2F, Ruling 2F-2): requests, replies, JSON decoding
/// and result parsers run in one worker isolate per client; events stay with
/// the root isolate, decoded once each.
///
/// One library in four files: the root isolate's side here, the worker's in
/// `cs3_worker.dart`, and the transports it builds in `channel_transport.dart`
/// (Android, iOS) and `sidecar_transport.dart` (the desktops).
library;

import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:ffi' show Abi;
import 'dart:io';
import 'dart:isolate';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

part 'channel_transport.dart';
part 'cs3_worker.dart';
part 'sidecar_transport.dart';

/// What the desktops' `java` process starts with, before `-cp` (Rulings 2F-15
/// and 2F-87): the serial collector, a heap one full collection shrinks all
/// the way, and a 64 MB floor for it to shrink to, as iOS's VM has. So
/// [Cs3Client.gc] gives memory back to the system once the app is idle: a heap
/// never shrinks below its initial size, which without `-Xms` is a sixty-fourth
/// of the machine's memory (256 MB on 16 GB). No `-Xmx`: the heap's limit stays
/// the JVM's default, a quarter of the machine's memory.
const kCs3DesktopJvmFlags = <String>[
  '-XX:+UseSerialGC',
  '-XX:-ShrinkHeapInSteps',
  '-Xms64m',
];

/// Turns a request's decoded `result` into what [Cs3Request.result] completes
/// with, in the client's worker isolate: a large answer is decoded and mapped
/// there, off the UI isolate. A top-level or static function, since it's sent
/// to the worker, and what it returns is sent back, so it must be sendable
/// between isolates (no sockets, ports or processes). A `result` that isn't a
/// map comes as `{'value': result}`. A throw fails the request with a
/// `ParseError` [Cs3EngineException] that names only the error's type: its
/// message may quote the payload.
typedef Cs3ResultParser = Object? Function(Map<String, dynamic> result);

/// An error the engine answered a request with, or the client's own:
/// `JavaNotFound` (the desktops' Java couldn't start), `ParseError` (a
/// [Cs3ResultParser] threw), `EngineStartError`.
///
/// `Cancelled` is the engine's answer to a request [Cs3Request.cancel] ended.
/// From `loadPlugin`, `reloadPlugin` or `unloadPlugin` it doesn't say whether
/// the plugin changed: `providers` says, or a `loadPlugin`, which is cheap once
/// it's loaded.
class Cs3EngineException implements Exception {
  Cs3EngineException(this.type, this.message, [this.trace])
    : outOfMemory = false,
      maxMemoryMb = null;

  /// The same, with what the engine's error object marks an out-of-memory error
  /// with. Dart has no constructor with both optional positional and named
  /// parameters, so the named ones are here, and the one above keeps its form.
  Cs3EngineException.named(
    this.type,
    this.message, {
    this.trace,
    this.outOfMemory = false,
    this.maxMemoryMb,
  });

  /// The class of what the engine threw (`java.lang.IllegalStateException`), or
  /// one of the names above.
  final String type;
  final String message;

  /// The first frames of the engine's stack, when it sent them.
  final String? trace;

  /// Whether the engine ran out of memory (engine 0.4.0 marks it, whatever the
  /// class: `outOfMemory: true`).
  final bool outOfMemory;

  /// The heap's limit the engine ran out of memory at, in whole megabytes, when
  /// it could say.
  final int? maxMemoryMb;

  @override
  String toString() => '$type: $message';
}

/// The engine's heap, in whole megabytes ([Cs3Client.memory], [Cs3Client.gc]).
@immutable
final class Cs3Memory {
  const Cs3Memory({required this.maxMb, required this.usedMb, this.totalMb});

  /// The heap's limit: where the engine runs out of memory.
  final int maxMb;

  /// What's in use.
  final int usedMb;

  /// The heap the engine has committed: what it holds of the system's memory
  /// now, in use or not, the engine's `totalMemoryMb`. Null when its answer
  /// lacks it.
  final int? totalMb;

  @override
  bool operator ==(Object other) =>
      other is Cs3Memory &&
      other.maxMb == maxMb &&
      other.usedMb == usedMb &&
      other.totalMb == totalMb;

  @override
  int get hashCode => Object.hash(maxMb, usedMb, totalMb);

  @override
  String toString() =>
      'Cs3Memory(maxMb: $maxMb, usedMb: $usedMb, totalMb: $totalMb)';
}

/// One request to the engine ([Cs3Client.request]).
final class Cs3Request {
  Cs3Request._(this.id, this.result, this._client);

  /// Unique in the process: the client's number times 2^32, plus the request's
  /// own count. One engine serves the whole process on Android and iOS, so two
  /// clients' ids must never meet there (Ruling 2F-23).
  final int id;

  /// Completes with the parser's value, or the decoded `result` when no parser
  /// was given: a map, and a `result` that isn't one comes as `{'value':
  /// result}`. Fails with a [Cs3EngineException] for the engine's error,
  /// `Cancelled` once [cancel] ended it, or a [StateError] once the engine or
  /// the client's worker has stopped.
  final Future<Object?> result;

  final Cs3Client _client;

  /// Asks the engine to end this request (`cancel{id}`), and completes with its
  /// answer: true when it found it running, and [result] then fails with
  /// `Cancelled`. False when it didn't: the request had ended, or the cancel
  /// overtook it (the hosts run requests side by side), and it then runs to its
  /// end; [result] still comes. False too, without asking, once [result] has
  /// come or the client has stopped. Never fails. [result]'s error is no longer
  /// reported as unhandled: whoever cancels has given up on it.
  Future<bool> cancel() => _client._cancel(this);
}

/// The engine, through a worker isolate of its own (debug name `cs3-engine`).
/// Requests, replies, JSON decoding and [Cs3ResultParser]s run there; events
/// stay with the root isolate, which every client starts on.
///
/// - Android and iOS: the worker calls the native plugin over the `cs3_engine`
///   channel through [BackgroundIsolateBinaryMessenger], and the plugin answers
///   from the engine's thread. The root isolate keeps the channel's one
///   handler, for events, which every client shares: a worker can't receive
///   platform messages.
/// - The desktops: the worker owns the `java` process for the engine's whole
///   life, and sends each event line to the root isolate as it is (strings are
///   shared between isolates, not copied).
///
/// It doesn't restart itself: once the engine or the worker has died, [exited]
/// completes, and the app starts another.
final class Cs3Client {
  Cs3Client._(this._number, this._onWorkerError);

  /// The transport the worker builds instead of the platform's own: tests pass
  /// a fake engine through it, as a top-level function.
  @visibleForTesting
  static Cs3TransportFactory? transportFactory;

  /// How the root isolate decodes each event, once, whatever the number of
  /// clients and listeners: tests count it.
  @visibleForTesting
  static Map<String, dynamic> Function(String json) decodeEvent = _decodeEvent;

  /// The clients started in this process (on the root isolate): each one's
  /// number.
  static int _started = 0;

  /// The span of each client's request ids.
  static const _idSpan = 1 << 32;

  /// How long [close] waits for the worker to stop the engine and exit before
  /// ending both: the desktops' engine gets 2 s to exit by itself, then 3 s
  /// more after a SIGTERM.
  static const _closeLimit = Duration(seconds: 10);

  /// Starts a client and its worker, and the engine's transport there.
  /// [dataDir] holds converted plugins and plugin settings. On the desktops,
  /// [java] is the `java` executable to run it with (17 or newer); without it,
  /// the `CS3_JAVA` environment variable, then the Java runtime the build
  /// bundles (see tool/build_runtime.dart), then the machine's Java. [jvmFlags]
  /// go before its `-cp`. Throws a [Cs3EngineException] (`JavaNotFound`) when
  /// `java` can't start.
  ///
  /// On Android and iOS it runs on the root isolate, once the binding is set
  /// up: the root isolate holds the `cs3_engine` channel's handler, which hears
  /// the engine's events. Off the root isolate it throws a [StateError]; with
  /// no binding yet, the error setting the handler gave.
  ///
  /// [onWorkerError] hears the worker's death: its uncaught error, or its exit
  /// (a [StateError], with no stack). Every pending request then fails with a
  /// [StateError], and [exited] completes.
  static Future<Cs3Client> start({
    required String dataDir,
    String? java,
    List<String> jvmFlags = kCs3DesktopJvmFlags,
    void Function(Object error, StackTrace? stack)? onWorkerError,
  }) async {
    final mobile = Platform.isAndroid || Platform.isIOS;
    // Android's and iOS's worker reaches the platform through the root
    // isolate, whose handler hears the engine's events too.
    if (mobile && RootIsolateToken.instance == null) {
      throw StateError('a Cs3Client starts on the root isolate');
    }
    final client = Cs3Client._(++_started, onWorkerError);
    try {
      client._isolate = await Isolate.spawn(
        _workerMain,
        _WorkerStart(
          root: client._port.sendPort,
          token: mobile ? RootIsolateToken.instance : null,
          transport: transportFactory ?? _platformTransport,
          dataDir: dataDir,
          java: java,
          jvmFlags: jvmFlags,
        ),
        debugName: 'cs3-engine',
        errorsAreFatal: true,
        onExit: client._port.sendPort,
        onError: client._port.sendPort,
      );
      await client._ready.future;
      // Here, where a throw fails the start: no binding yet, or not the root
      // isolate, and the channel's handler can't be set.
      if (client._eventsOnChannel) {
        _ChannelEvents.add(client);
        client._onChannel = true;
      }
    } catch (_) {
      client._endEngine();
      client._stop('the engine did not start');
      rethrow;
    }
    return client;
  }

  final int _number;
  final void Function(Object error, StackTrace? stack)? _onWorkerError;

  /// Everything from the worker, in the order it was sent: its messages,
  /// uncaught errors and exit.
  late final _port = RawReceivePort(_onMessage, 'cs3-engine');
  final _ready = Completer<void>();
  final _pending = <int, Completer<Object?>>{};
  final _events = StreamController<Map<String, dynamic>>.broadcast();
  final _exited = Completer<void>();
  Isolate? _isolate;
  SendPort? _worker;

  /// The engine's own process, while it has one (the desktops'): the worker
  /// owns it, and should the worker die, its pipes close only once the dead
  /// worker's objects are collected, seconds later.
  int? _enginePid;
  bool _eventsOnChannel = false;
  bool _onChannel = false;
  int _count = 0;
  bool _closing = false;
  Future<void>? _closed;

  /// Why requests fail, once the client has stopped.
  String? _stopped;

  /// Whether the worker died after the start: [workerDied].
  bool _workerGone = false;

  /// What the engine reports unprompted, as it happens: each event decoded
  /// once, on the root isolate, and the same map given to every listener. It is
  /// read-only, its maps and lists too: changing any of it throws an
  /// [UnsupportedError]. A map or list in it read twice is the same object. A
  /// broadcast stream, which ends once the client has stopped. Android's and
  /// iOS's engine serves the whole process, so every client there hears all of
  /// its events. See engine/engine-core's `Engine.kt` for what they are.
  Stream<Map<String, dynamic>> get events => _events.stream;

  /// False once the client has stopped: closed, or the engine or its worker
  /// died. The plugins the engine had loaded are gone with a desktop engine;
  /// start another client to go on.
  bool get isRunning => _stopped == null && !_closing;

  /// Why the client stopped: null while it runs, and while [close] is under
  /// way. Once it has stopped, what its pending requests failed with: the
  /// engine's exit (on the desktops, its exit code and the last lines of its
  /// error output), the worker's death, or the close. The engine's lines can
  /// quote plugins' own logs, so whoever stores or logs it redacts it first.
  String? get stopReason => _stopped;

  /// Whether the client stopped because its worker died once started: its
  /// uncaught error, or its exit. That is the death `onWorkerError` hears,
  /// given or not; a worker that dies while starting fails the start instead.
  /// False while the client runs, and after the engine's own death or a
  /// close. Whoever also watches [exited] can tell from it that the worker's
  /// death has been reported already, and report it once.
  bool get workerDied => _workerGone;

  /// Whether the engine outlives this client: Android's and iOS's, which the
  /// whole process shares, and whose events come on the channel. [close]
  /// ends only the worker there, and what the engine loaded stays loaded.
  /// False for the desktops' `java`, which ends with its client.
  bool get processWide => _eventsOnChannel;

  /// Completes once the client has stopped: the engine died (the desktops'
  /// `java` exited), the worker died, or [close] ended them.
  Future<void> get exited => _exited.future;

  /// Sends one request: [method] with [params], which must be sendable between
  /// isolates (JSON values are); the worker encodes it. [parse] runs on the
  /// decoded `result` there. Fails through [Cs3Request.result], never here.
  Cs3Request request(
    String method,
    Map<String, Object?> params, {
    Cs3ResultParser? parse,
  }) {
    final id = _number * _idSpan + ++_count;
    final completer = Completer<Object?>();
    final request = Cs3Request._(id, completer.future, this);
    final worker = _worker;
    if (!isRunning || worker == null) {
      completer.completeError(StateError(_stopped ?? _closedReason));
      return request;
    }
    _pending[id] = completer;
    try {
      worker.send(_WorkerCall(id, method, params, parse));
    } catch (error) {
      // Params or a parser that can't leave the isolate.
      _pending.remove(id);
      completer.completeError(error);
    }
    return request;
  }

  /// The engine's heap ([Cs3Memory]).
  Future<Cs3Memory> memory() async =>
      (await request('memory', const {}, parse: _memoryOf).result)!
          as Cs3Memory;

  /// A full collection, then the engine's heap: on the JVM engines (the
  /// desktops, iOS) the heap then shrinks, and gives memory back to the system.
  /// On Android `System.gc()` is only a hint.
  Future<Cs3Memory> gc() async =>
      (await request('gc', const {}, parse: _memoryOf).result)! as Cs3Memory;

  /// Stops the client: the desktops' `java` process exits, releasing the files
  /// it held, before this completes. It gets 2 s to finish the calls it is
  /// running, whose answers still come; then it's ended. Android's and iOS's
  /// engine lives in the app process; only the worker goes, and calls in flight
  /// there fail at once (the engine's answers to them are dropped). Requests
  /// still pending then fail with a [StateError].
  Future<void> close() => _closed ??= _close();

  Future<void> _close() async {
    if (_stopped != null) return;
    _closing = true;
    _worker?.send(const _WorkerClose());
    await _exited.future.timeout(
      _closeLimit,
      onTimeout: () {
        // Stuck: a parser that doesn't return, or a transport that doesn't
        // close.
        _isolate?.kill(priority: Isolate.immediate);
        _endEngine();
        _stop(_closedReason);
      },
    );
  }

  static const _closedReason = 'the engine was closed';

  Future<bool> _cancel(Cs3Request request) async {
    request.result.ignore();
    if (!_pending.containsKey(request.id) || !isRunning) return false;
    try {
      final answer = await this.request('cancel', {'id': request.id}).result;
      return answer is Map && answer['cancelled'] == true;
    } catch (_) {
      // The engine stopped meanwhile, or doesn't know cancel: nothing was
      // cancelled.
      return false;
    }
  }

  void _onMessage(Object? message) {
    switch (message) {
      case String json:
        _addEvent(json);
      case _WorkerAnswer(:final id, :final value):
        _pending.remove(id)?.complete(value);
      case _WorkerFailure(:final id, :final error):
        _pending.remove(id)?.completeError(error);
      case _WorkerReady(:final commands, :final pid, :final eventsOnChannel):
        _worker = commands;
        _enginePid = pid;
        _eventsOnChannel = eventsOnChannel;
        _ready.complete();
      case _WorkerStartFailed(:final error):
        _ready.completeError(error);
      case _WorkerGone(:final reason):
        // The engine ended by itself, and the worker with it.
        _enginePid = null;
        if (!_closing) _stop(reason);
      case [final Object? error, final Object? stack]:
        _workerDied(
          RemoteError('$error', '${stack ?? ''}'),
          stack == null ? null : StackTrace.fromString('$stack'),
        );
      case null:
        if (_closing) {
          _stop(_closedReason);
        } else {
          _workerDied(StateError("the engine's worker exited"), null);
        }
    }
  }

  void _addEvent(String json) {
    final Map<String, dynamic> event;
    try {
      event = _ReadOnlyMap.of(decodeEvent(json));
    } catch (_) {
      // Not an event the engine wrote.
      return;
    }
    if (!_events.isClosed) _events.add(event);
  }

  void _workerDied(Object error, StackTrace? stack) {
    if (_stopped != null) return;
    final started = _ready.isCompleted;
    // Before the stop completes [exited], so whoever hears that reads it set.
    _workerGone = started;
    _endEngine();
    final how = error is RemoteError ? 'failed: $error' : 'exited';
    _stop("the engine's worker $how");
    // A worker that dies while starting fails the start instead.
    if (started) _onWorkerError?.call(error, stack);
  }

  /// Ends the engine's own process, which the worker owned.
  void _endEngine() {
    final pid = _enginePid;
    _enginePid = null;
    if (pid != null) Process.killPid(pid);
  }

  void _stop(String reason) {
    if (_stopped != null) return;
    _stopped = reason;
    if (!_ready.isCompleted) {
      // Heard by start, unless spawning the worker failed first.
      _ready.future.ignore();
      _ready.completeError(StateError(reason));
    }
    final pending = _pending.values.toList();
    _pending.clear();
    for (final completer in pending) {
      completer.completeError(StateError(reason));
    }
    if (_onChannel) _ChannelEvents.remove(this);
    unawaited(_events.close());
    _port.close();
    _isolate?.kill(priority: Isolate.immediate);
    _exited.complete();
  }
}

Map<String, dynamic> _decodeEvent(String json) =>
    jsonDecode(json) as Map<String, dynamic>;

Cs3Memory _memoryOf(Map<String, dynamic> result) => Cs3Memory(
  maxMb: (result['maxMemoryMb'] as num).toInt(),
  usedMb: (result['usedMemoryMb'] as num).toInt(),
  totalMb: (result['totalMemoryMb'] as num?)?.toInt(),
);

/// An event as its listeners get it: read-only all the way down, and copied
/// nowhere. Each map or list in it is wrapped when first read, so wrapping
/// costs the same however large the event is, and only once: the event keeps
/// its views, so a nested value read twice is the same object, which
/// `indexOf`, `contains` and sets find. Changing any of it throws an
/// [UnsupportedError].
final class _ReadOnlyMap extends UnmodifiableMapBase<String, dynamic> {
  _ReadOnlyMap._(this._map, this._views);

  /// [map], read-only, unless it is already: an event's own view, which keeps
  /// the views of the maps and lists in it.
  factory _ReadOnlyMap.of(Map<String, dynamic> map) => map is _ReadOnlyMap
      ? map
      : _ReadOnlyMap._(map, HashMap<Object, Object>.identity());

  final Map<String, dynamic> _map;

  /// The event's views of the maps and lists in it, by what each wraps: they
  /// live as long as the event does.
  final Map<Object, Object> _views;

  @override
  dynamic operator [](Object? key) => _readOnly(_map[key], _views);

  @override
  Iterable<String> get keys => _map.keys;

  @override
  int get length => _map.length;

  @override
  bool containsKey(Object? key) => _map.containsKey(key);
}

/// A list in an event: read-only, and its maps and lists as they're read.
final class _ReadOnlyList extends ListBase<dynamic> {
  _ReadOnlyList._(this._list, this._views);

  final List<dynamic> _list;

  /// The event's views ([_ReadOnlyMap._views]).
  final Map<Object, Object> _views;

  @override
  int get length => _list.length;

  @override
  set length(int _) => throw UnsupportedError('Cannot change an event');

  @override
  dynamic operator [](int index) => _readOnly(_list[index], _views);

  @override
  void operator []=(int index, dynamic value) =>
      throw UnsupportedError('Cannot change an event');
}

/// [value], read from an event with [views]: a map or a list gets its one view,
/// made when it's first read.
Object? _readOnly(Object? value, Map<Object, Object> views) => switch (value) {
  _ReadOnlyMap() || _ReadOnlyList() => value,
  Map<String, dynamic>() => views.putIfAbsent(
    value,
    () => _ReadOnlyMap._(value, views),
  ),
  List<dynamic>() => views.putIfAbsent(
    value,
    () => _ReadOnlyList._(value, views),
  ),
  _ => value,
};

/// The root isolate's handler for the `cs3_engine` channel, which Android's and
/// iOS's engines send events on. A channel has one handler, so every client
/// shares it, and each event is decoded once for all of them.
abstract final class _ChannelEvents {
  static const _channel = MethodChannel('cs3_engine');
  static final _clients = <Cs3Client>{};

  static void add(Cs3Client client) {
    if (_clients.isEmpty) _channel.setMethodCallHandler(_handle);
    _clients.add(client);
  }

  static void remove(Cs3Client client) {
    if (_clients.remove(client) && _clients.isEmpty) {
      _channel.setMethodCallHandler(null);
    }
  }

  static Future<void> _handle(MethodCall call) async {
    if (call.method != 'event') return;
    final Map<String, dynamic> event;
    try {
      event = _ReadOnlyMap.of(Cs3Client.decodeEvent(call.arguments as String));
    } catch (_) {
      return;
    }
    for (final client in _clients) {
      if (!client._events.isClosed) client._events.add(event);
    }
  }
}
