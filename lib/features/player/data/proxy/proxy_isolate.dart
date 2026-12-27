/// Where the proxy's server runs: in an isolate of its own, so that no byte of
/// a video passes through the one that draws the app.
library;

import 'dart:async';
import 'dart:isolate';

import 'package:flutter/foundation.dart';
import 'package:sky_net/sky_net.dart' show trustNewerRoots;

import 'proxy_server.dart';
import 'server_habit.dart';

/// What the app wants of the server. It runs where the server is, and is copied
/// on its way there: so it may hold plain values alone. Make it in a function
/// that has nothing else, because a closure takes along what is around it.
typedef ProxyCall<T> = FutureOr<T> Function(ProxyServer server);

/// A place for a [ProxyServer] to run in, once.
abstract interface class ProxyHost {
  /// Lets the server that [make] makes listen, and gives its port; 0 when it
  /// can't, and then nothing is left of it. It never throws. [make] is a
  /// [ProxyCall] in what it may hold.
  Future<int> start(ProxyServer Function() make);

  /// Has [call] done, if the server still runs.
  void tell(ProxyCall<void> call);

  /// What [call] gives. A [StateError] when the server has gone, or goes
  /// meanwhile, or doesn't answer. [takes] is how long the call itself may take
  /// when that is more than a moment.
  ///
  /// Calls are begun in the order they were made, and none waits for the one
  /// before it.
  Future<T> ask<T>(ProxyCall<T> call, {Duration takes = Duration.zero});

  /// Closes the server.
  Future<void> stop();
}

/// An isolate named `sky-proxy`. It ends with the app's own, which on Android
/// may be long before the process does.
final class ProxyIsolate implements ProxyHost {
  /// [onDown] is called when the server has gone without [stop]. An isolate
  /// that is silent for longer than [patience] counts as dead. [onHabit] is
  /// [ProxyServer.onHabit].
  ProxyIsolate({
    required this._onDown,
    this._onHabit,
    this._patience = const Duration(seconds: 5),
  });

  final void Function() _onDown;
  final HabitFound? _onHabit;
  final Duration _patience;

  final ReceivePort _messages = ReceivePort('sky-proxy');
  final Completer<int> _up = Completer<int>();
  final Map<int, Completer<Object?>> _asked = {};
  int _questions = 0;
  Isolate? _isolate;

  /// Where the calls go, while the server runs.
  SendPort? _calls;

  @override
  Future<int> start(ProxyServer Function() make) async {
    _messages.listen(_hear);
    try {
      _isolate = await Isolate.spawn(
        _serve,
        _Start(_messages.sendPort, Isolate.current, make),
        debugName: 'sky-proxy',
        // One request's stray error must not end every stream.
        errorsAreFatal: false,
        onError: _messages.sendPort,
        onExit: _messages.sendPort,
      );
    } on Object catch (error) {
      if (kDebugMode) debugPrint('[PROXY] no isolate: ${error.runtimeType}');
      _end();
      return 0;
    }
    return _up.future.timeout(
      _patience,
      onTimeout: () {
        _end();
        return 0;
      },
    );
  }

  void _hear(Object? message) {
    switch (message) {
      case _Up(:final calls, :final port):
        _calls = calls;
        _up.complete(port);
        if (calls == null) _end();
      case _Answer(:final id, :final value):
        _asked.remove(id)?.complete(value);
      case _Failure(:final id, :final error):
        _asked.remove(id)?.completeError(StateError('in the proxy: $error'));
      case _Habit(:final server, :final habit, :final isSo):
        _onHabit?.call(server, habit, isSo: isSo);
      case _Down() || null:
        // Null is the isolate's end.
        final ran = _calls != null;
        _end();
        if (ran) _onDown();
      case [_, final stack]:
        // An error that nothing caught. Its text may name an address.
        if (kDebugMode) debugPrint('[PROXY] an error nobody caught:\n$stack');
    }
  }

  /// Lets go of the isolate, whether it still runs or not.
  void _end() {
    _calls = null;
    _messages.close();
    _isolate?.kill(priority: Isolate.immediate);
    if (!_up.isCompleted) _up.complete(0);
    final open = [..._asked.values];
    _asked.clear();
    for (final asked in open) {
      asked.completeError(StateError('the proxy has stopped'));
    }
  }

  @override
  void tell(ProxyCall<void> call) => _calls?.send((null, call));

  @override
  Future<T> ask<T>(ProxyCall<T> call, {Duration takes = Duration.zero}) async {
    final calls = _calls;
    if (calls == null) throw StateError('the proxy does not run');
    final id = ++_questions;
    calls.send((id, call));
    final asked = _asked[id] = Completer<Object?>();
    final answer = await asked.future.timeout(
      takes + _patience,
      onTimeout: () {
        _asked.remove(id);
        throw StateError('the proxy does not answer');
      },
    );
    return answer as T;
  }

  @override
  Future<void> stop() async {
    try {
      await ask<void>(_close);
    } on StateError {
      // It has gone already, or hangs.
    }
    _end();
  }

  static Future<void> _close(ProxyServer server) => server.close();
}

/// What the isolate gets to begin with.
final class _Start {
  const _Start(this.messages, this.app, this.make);

  final SendPort messages;
  final Isolate app;
  final ProxyServer Function() make;
}

/// The first message: the server listens on [port]. Without [calls] it can't.
final class _Up {
  const _Up(this.calls, this.port);

  final SendPort? calls;
  final int port;
}

final class _Answer {
  const _Answer(this.id, this.value);

  final int id;
  final Object? value;
}

final class _Failure {
  const _Failure(this.id, this.error);

  final int id;

  /// The error's type: its text may hold an address, or a header.
  final String error;
}

/// The listener is lost, and can't be opened again.
final class _Down {
  const _Down();
}

/// What [ProxyServer.onHabit] was told.
final class _Habit {
  const _Habit(this.server, this.habit, {required this.isSo});

  final String server;
  final ServerHabit habit;
  final bool isSo;
}

/// The isolate's life.
Future<void> _serve(_Start start) async {
  final _Start(:messages, :app, :make) = start;
  final calls = ReceivePort('sky-proxy');
  // First of all: the app's isolate may end before the server listens.
  app.addOnExitListener(calls.sendPort);
  trustNewerRoots();
  final server = make()
    ..onDown = (() => messages.send(const _Down()))
    ..onHabit = (server, habit, {required isSo}) =>
        messages.send(_Habit(server, habit, isSo: isSo));
  final port = await server.bind();
  if (port == 0) {
    calls.close();
    messages.send(const _Up(null, 0));
    return;
  }
  calls.listen((message) async {
    if (message case (final int? id, final ProxyCall<Object?> call)) {
      try {
        final value = await call(server);
        if (id != null) messages.send(_Answer(id, value));
      } on Object catch (error) {
        if (id != null) messages.send(_Failure(id, '${error.runtimeType}'));
      }
    } else {
      // The app's isolate has ended.
      calls.close();
      await server.close();
    }
  });
  messages.send(_Up(calls.sendPort, port));
}

/// The isolate that asks. For tests whose server holds what can't be copied, as
/// a client that counts.
final class ProxyInProcess implements ProxyHost {
  ProxyInProcess({required this._onDown, this._onHabit});

  final void Function() _onDown;
  final HabitFound? _onHabit;
  ProxyServer? _server;

  @override
  Future<int> start(ProxyServer Function() make) async {
    final server = make()
      ..onDown = _onDown
      ..onHabit = _onHabit;
    final port = await server.bind();
    if (port != 0) _server = server;
    return port;
  }

  @override
  void tell(ProxyCall<void> call) {
    if (_server case final server?) call(server);
  }

  @override
  Future<T> ask<T>(ProxyCall<T> call, {Duration takes = Duration.zero}) async =>
      call(_server ?? (throw StateError('the proxy does not run')));

  @override
  Future<void> stop() async {
    final server = _server;
    _server = null;
    await server?.close();
  }
}
