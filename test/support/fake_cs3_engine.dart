// A CloudStream engine for the tests of the app's wiring (plan 2F-8), which
// run the app's own CloudStream runtime.
//
// `Cs3Client` is final, so its engine is faked where the client lets a test
// fake it: `Cs3Client.transportFactory` builds the transport in the client's
// worker isolate, which is real. The transport here relays each request to
// the test's isolate, where [FakeCs3Engine] answers it as the engine would,
// and keeps it. Each client the runtime starts gets an engine of its own.
// fake_async can't drive isolates: a widget test lets them talk in
// `tester.runAsync`.
import 'dart:async';
import 'dart:convert';
import 'dart:isolate';

import 'package:cs3_engine/cs3_engine.dart'
    show Cs3Client, Cs3Transport, Cs3TransportFactory;
import 'package:flutter_test/flutter_test.dart' show fail;

/// The engine of every client started from its making to [close].
///
/// It answers by itself: `hello`, the start-up's sends, a plugin's load (one
/// provider named after its file, the link extractors [extractors] gives, and
/// the settings screen [hasSettings] gives; or the error [loadErrors] gives),
/// an unload, a cancel (nothing to cancel), `memory` and `gc`. A method in
/// [held] waits for the test. Any other request answers `{}`.
final class FakeCs3Engine {
  FakeCs3Engine() {
    _inbox.listen(_onMessage);
    Cs3Client.transportFactory = relayCs3Engine(_inbox.sendPort);
  }

  final _inbox = ReceivePort();

  /// Each engine's relay, in the order the clients started.
  final _engines = <SendPort>[];

  /// The data folder each client was started with, in order.
  final dataDirs = <String>[];

  /// Every request any client sent, in order.
  final requests = <FakeCs3Request>[];

  /// What a plugin's load says of its settings screen, by the plugin's path:
  /// false when not given.
  final hasSettings = <String, bool>{};

  /// How many link extractors a plugin's load says it has, by the plugin's
  /// path: none when not given.
  final extractors = <String, int>{};

  /// The plugins, by path, whose load tells that their provider has a main
  /// page.
  final mainPages = <String>{};

  /// What a plugin's load fails with, by its path: an error's type and
  /// message, as the engine sends them.
  final loadErrors = <String, (String, String)>{};

  /// Methods whose requests wait for the test.
  final held = <String>{};

  /// How many engines were started.
  int get starts => _engines.length;

  /// The requests of [method], in order.
  List<FakeCs3Request> requestsOf(String method) => [
    for (final request in requests)
      if (request.method == method) request,
  ];

  /// The paths the engines were asked to load, in order.
  List<String> get loads => [
    for (final request in requestsOf('loadPlugin'))
      request.params['path']! as String,
  ];

  /// The paths the engines were asked to unload, in order.
  List<String> get unloads => [
    for (final request in requestsOf('unloadPlugin'))
      request.params['path']! as String,
  ];

  /// Sends [event] from the engine started last, as the engine's events
  /// come.
  void emit(Map<String, Object?> event) =>
      _engines.last.send(['event', jsonEncode(event)]);

  /// Crashes the worker of the client started last, the relay's home, with an
  /// error nothing catches: the worker dies, not the engine.
  void crashWorker() => _engines.last.send(const ['crash']);

  /// Waits, in real time, until [done], 10 s at most.
  Future<void> until(bool Function() done) async {
    final watch = Stopwatch()..start();
    while (!done()) {
      if (watch.elapsed > const Duration(seconds: 10)) fail('it never came');
      await Future<void>.delayed(const Duration(milliseconds: 2));
    }
  }

  /// Puts back the platform's transport. The engines' relays end with their
  /// clients.
  void close() {
    Cs3Client.transportFactory = null;
    _inbox.close();
  }

  void _onMessage(Object? message) {
    switch (message) {
      case ['up', final SendPort engine, final String dataDir]:
        _engines.add(engine);
        dataDirs.add(dataDir);
      case ['request', final SendPort engine, final int id, final String json]:
        final decoded = jsonDecode(json) as Map<String, dynamic>;
        final request = FakeCs3Request._(
          engine,
          id,
          decoded['method'] as String,
          Map<String, dynamic>.from(decoded['params'] as Map),
        );
        requests.add(request);
        if (!held.contains(request.method)) _answer(request);
    }
  }

  void _answer(FakeCs3Request request) {
    switch (request.method) {
      case 'hello':
        request.answer({
          'engine': '0.4.0',
          'platform': 'fake',
          'maxMemoryMb': 512,
          'usedMemoryMb': 10,
        });
      case 'loadPlugin' || 'reloadPlugin':
        final path = request.params['path']! as String;
        if (loadErrors[path] case (final type, final message)) {
          request.fail(type, message);
          return;
        }
        final name = path.split('/').last.replaceAll('.cs3', '');
        request.answer({
          'providers': [
            {
              'name': name,
              'mainUrl': 'https://${name.toLowerCase()}.test',
              if (mainPages.contains(path)) 'hasMainPage': true,
            },
          ],
          'extractors': extractors[path] ?? 0,
          'hasSettings': hasSettings[path] ?? false,
          'ms': 1,
        });
      case 'unloadPlugin':
        request.answer({'unloaded': true});
      case 'cancel':
        request.answer({'cancelled': false});
      case 'memory' || 'gc':
        request.answer({
          'maxMemoryMb': 512,
          'totalMemoryMb': 128,
          'usedMemoryMb': 64,
        });
      default:
        request.answer(<String, Object?>{});
    }
  }
}

/// One request an engine was sent.
final class FakeCs3Request {
  FakeCs3Request._(this._engine, this.id, this.method, this.params);

  final SendPort _engine;
  final int id;
  final String method;
  final Map<String, dynamic> params;

  bool answered = false;

  void answer(Object? result) => _send({'id': id, 'result': result});

  /// Fails it as the engine fails one: with its error object.
  void fail(String type, String message) => _send({
    'id': id,
    'error': {'type': type, 'message': message},
  });

  void _send(Map<String, Object?> response) {
    if (answered) return;
    answered = true;
    _engine.send(['answer', id, jsonEncode(response)]);
  }

  @override
  String toString() => 'FakeCs3Request($method #$id)';
}

/// The transport the client's worker builds: every request goes to [engine],
/// on the test's isolate, and its answer comes back. A closure holding only
/// [engine], so it can be sent to the worker.
Cs3TransportFactory relayCs3Engine(SendPort engine) =>
    (dataDir, _, _) async => _Relay(engine, dataDir);

/// A request's way to the test's isolate and back, in the client's worker.
final class _Relay implements Cs3Transport {
  _Relay(this._engine, String dataDir) {
    _engine.send(['up', _inbox.sendPort, dataDir]);
  }

  final SendPort _engine;
  late final RawReceivePort _inbox = RawReceivePort(_onEngine, 'fake engine');
  final _pending = <int, Completer<Map<String, dynamic>>>{};
  final _events = StreamController<String>.broadcast();
  final _ended = Completer<String>();

  @override
  bool get eventsOnChannel => false;

  @override
  int? get pid => null;

  @override
  Stream<String> get events => _events.stream;

  @override
  Future<String> get ended => _ended.future;

  @override
  Future<Map<String, dynamic>> send(int id, String request) {
    if (_ended.isCompleted) {
      return Future.error(StateError('the fake engine has ended'));
    }
    final answer = _pending[id] = Completer<Map<String, dynamic>>();
    _engine.send(['request', _inbox.sendPort, id, request]);
    return answer.future;
  }

  void _onEngine(Object? message) {
    switch (message) {
      case ['answer', final int id, final String json]:
        _pending.remove(id)?.complete(jsonDecode(json) as Map<String, dynamic>);
      case ['event', final String json]:
        _events.add(json);
      case ['crash']:
        // Uncaught in the worker, whose errors are fatal: the worker dies.
        Timer.run(() => throw StateError('a bug in the worker'));
    }
  }

  @override
  Future<void> close() async {
    if (!_ended.isCompleted) _ended.complete('the engine was closed');
    final left = [..._pending.values];
    _pending.clear();
    for (final answer in left) {
      answer.completeError(StateError('the engine was closed'));
    }
    _inbox.close();
  }
}
