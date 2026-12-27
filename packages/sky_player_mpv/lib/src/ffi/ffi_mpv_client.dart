import 'dart:async';
import 'dart:ffi';
import 'dart:isolate';

import 'package:ffi/ffi.dart';
import 'package:flutter/foundation.dart';

import '../client/mpv_client.dart';
import '../client/mpv_error.dart';
import '../client/mpv_event.dart';
import 'event_decoder.dart';
import 'event_isolate.dart';
import 'libmpv.dart';
import 'library_locator.dart';
import 'node_codec.dart';
import 'structs.dart';

/// mpv through libmpv.
///
/// A helper isolate starts mpv, waits for what it says and frees it ([runMpv]).
/// This side makes only the calls that don't wait for mpv. It holds the handle
/// for as long as it may use it: the helper frees mpv only when this side has
/// let the handle go and said so.
final class FfiMpvClient implements MpvClient {
  /// For an mpv that runs already. [_port] gets what its [helper] tells.
  @visibleForTesting
  FfiMpvClient(this._mpv, MpvStarted started, this._port, {this.helper})
    : _library = started.library,
      _handle = Pointer.fromAddress(started.handle),
      clientName = started.clientName,
      refusedOptions = started.refusedOptions {
    _port.handler = _receive;
  }

  /// Starts an mpv. [options] are its start-up options, with those of [plan].
  /// Fails with an [MpvStartException] when mpv can't start.
  static Future<FfiMpvClient> start(
    MpvLibraryPlan plan, {
    required Map<String, String> options,
    required String logLevel,
  }) async {
    final first = Completer<Object?>();
    final port = RawReceivePort(first.complete);
    final helper = await Isolate.spawn(
      runMpv,
      MpvLaunch(
        app: port.sendPort,
        plan: plan,
        options: options,
        logLevel: logLevel,
      ),
      onExit: port.sendPort,
      onError: port.sendPort,
      debugName: 'mpv',
    );
    final message = await first.future;
    if (message is MpvStarted) {
      final mpv = LibMpv.open(message.library);
      return FfiMpvClient(mpv, message, port, helper: helper);
    }
    port.close();
    if (message is MpvStartException) throw message;
    // The helper has died.
    if (message case [_, final stack]) _logFailure(stack);
    throw const MpvStartException('The player could not start.');
  }

  final LibMpv _mpv;
  final String _library;
  final RawReceivePort _port;

  @visibleForTesting
  final Isolate? helper;

  /// Null from the moment on when mpv may be freed.
  Pointer<MpvHandle>? _handle;

  final _events = StreamController<MpvEvent>.broadcast();
  bool _isAlive = true;

  /// The requests that wait for their answer, by the number they were sent with.
  final Map<int, ({String what, Completer<Object?> answer})> _waiting = {};
  int _lastId = 0;

  /// Ends when mpv has been freed.
  final _gone = Completer<void>();
  Future<void>? _destroyed;

  @override
  final String clientName;

  @override
  final Map<String, int> refusedOptions;

  @override
  Stream<MpvEvent> get events => _events.stream;

  @override
  bool get isAlive => _isAlive;

  @override
  Future<Object?> command(List<Object?> command) => _request(
    'command ${command.first}',
    (handle, id, arena) =>
        _mpv.commandNodeAsync(handle, id, encodeNode(command, arena)),
  );

  @override
  Future<Object?> commandNamed(String name, Map<String, Object?> args) =>
      _request(
        'command $name',
        (handle, id, arena) => _mpv.commandNodeAsync(
          handle,
          id,
          encodeNamedCommand(name, args, arena),
        ),
      );

  @override
  Future<void> setProperty(String name, Object value) => _request(
    'set $name',
    (handle, id, arena) => _mpv.setPropertyAsync(
      handle,
      id,
      name.toNativeUtf8(allocator: arena),
      MpvFormat.node,
      encodeNode(value, arena).cast(),
    ),
  );

  @override
  Future<Object?> getProperty(String name) => _request(
    'get $name',
    (handle, id, arena) => _mpv.getPropertyAsync(
      handle,
      id,
      name.toNativeUtf8(allocator: arena),
      MpvFormat.node,
    ),
  );

  @override
  void observeProperty(String name) => _call(
    'observe $name',
    (handle, arena) => _mpv.observeProperty(
      handle,
      0,
      name.toNativeUtf8(allocator: arena),
      MpvFormat.node,
    ),
  );

  @override
  Future<void> destroy() => _destroyed ??= _destroy();

  Future<void> _destroy() async {
    _refuseRequests();
    unawaited(_events.close());
    _quit();
    await _gone.future.timeout(
      const Duration(seconds: 5),
      onTimeout: () => _log('it has not ended within five seconds.'),
    );
  }

  /// Until mpv takes it: with 1,000 requests unanswered it refuses this one too.
  /// Also when [destroy] has given up, or an mpv that comes back would play on.
  void _quit() {
    final handle = _handle;
    if (handle == null || askToQuit(_mpv, handle)) return;
    Timer(const Duration(milliseconds: 100), _quit);
  }

  Future<Object?> _request(
    String what,
    int Function(Pointer<MpvHandle> handle, int id, Arena arena) call,
  ) async {
    final id = ++_lastId;
    _call(what, (handle, arena) => call(handle, id, arena));
    final answer = Completer<Object?>();
    _waiting[id] = (what: what, answer: answer);
    return answer.future;
  }

  /// Every call to mpv but [_quit] is made here. [what] names it in the error.
  void _call(
    String what,
    int Function(Pointer<MpvHandle> handle, Arena arena) call,
  ) {
    final handle = _handle;
    if (!_isAlive || handle == null) throw _ended();
    final code = using((arena) => call(handle, arena));
    if (code < MpvError.success) throw MpvException(code, what);
  }

  /// Takes a message of the helper's, each in a turn of the event loop of its own.
  void _receive(Object? message) {
    switch (message) {
      case MpvReply():
        _answer(message);
      case MpvEvent():
        if (_isAlive) _events.add(message);
      case MpvEnded(:final mayFree):
        _letGo();
        mayFree.send(null);
      case [_, final stack]:
        _logFailure(stack);
      case null:
        _helperHasGone();
    }
  }

  void _answer(MpvReply reply) {
    final request = _waiting.remove(reply.id);
    if (request == null) return;
    reply.error < MpvError.success
        ? request.answer.completeError(MpvException(reply.error, request.what))
        : request.answer.complete(reply.value);
  }

  void _helperHasGone() {
    _port.close();
    final handle = _handle;
    if (handle == null) return _gone.complete();
    // It has died, and mpv still runs.
    _letGo();
    unawaited(_free(_library, handle.address).whenComplete(_gone.complete));
  }

  static Future<void> _free(String library, int handle) => Isolate.run(
    () => quitAndFree(LibMpv.open(library), Pointer.fromAddress(handle)),
    debugName: 'mpv',
  );

  /// mpv has ended. After this no call can reach it, and it may be freed.
  void _letGo() {
    _handle = null;
    if (!_isAlive) return;
    _refuseRequests();
    // Those who made the failed requests hear of it first. If one of them calls
    // [destroy], there is nothing more to tell.
    scheduleMicrotask(() {
      if (_destroyed == null) _events.add(const MpvShutdown());
      unawaited(_events.close());
    });
  }

  /// No answer counts any more, and no new request is made.
  void _refuseRequests() {
    _isAlive = false;
    for (final (what: _, :answer) in _waiting.values) {
      answer.completeError(_ended());
    }
    _waiting.clear();
  }

  static StateError _ended() => StateError('mpv has ended.');

  /// The helper had an error it didn't catch, here with its text and its stack.
  /// The text isn't logged, since it can hold a part of an event.
  static void _logFailure(Object? stack) =>
      _log('the helper isolate has failed.\n$stack');

  static void _log(String line) {
    if (kDebugMode) debugPrint('mpv: $line');
  }
}
