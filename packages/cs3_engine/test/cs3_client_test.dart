import 'dart:async';
import 'dart:convert';
import 'dart:isolate';

import 'package:cs3_engine/cs3_engine.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// The engine, played in the client's worker: built there by [_fakeEngine] (or
/// [_channelFakeEngine]), as the platform's own transport would be. It answers
/// by method:
/// - `echo`: its params;
/// - `wait`: `{n}`, after `ms` milliseconds;
/// - `hold`: nothing, until a `cancel` names it and ends it as the engine
///   does, with `Cancelled`;
/// - `cancel`: `{cancelled}`, whether it ended a held request;
/// - `heard`: `{requests}`, every request it was sent, as sent;
/// - `emit`: sends its params as an event through the worker (the desktops'
///   way), then `true`;
/// - `oom` and `fail`: an out-of-memory error and another, as the engine
///   writes them;
/// - `secret`: `{token}`, a payload a parser fails on;
/// - `die`: the engine ends, as when the desktops' `java` exits;
/// - the engine's own `hello`, `providers`, `memory`, `gc`, `openSettings`,
///   `webCaptured` and `setClearances`. `memory` and `gc` give the committed
///   heap, `totalMemoryMb`, unless [committedHeap] is false;
/// - anything else: `{method, params}`.
final class _FakeEngine implements Cs3Transport {
  _FakeEngine({this.eventsOnChannel = false, this.committedHeap = true});

  @override
  final bool eventsOnChannel;

  /// Whether `memory` and `gc` answer `totalMemoryMb`, as the engine does.
  final bool committedHeap;

  final _events = StreamController<String>.broadcast();
  final _ended = Completer<String>();
  final _held = <int, Completer<Map<String, dynamic>>>{};
  final _heard = <Object?>[];

  @override
  Stream<String> get events => _events.stream;

  @override
  int? get pid => null;

  @override
  Future<String> get ended => _ended.future;

  @override
  Future<Map<String, dynamic>> send(int id, String request) async {
    if (_ended.isCompleted) throw StateError(await _ended.future);
    final message = jsonDecode(request) as Map<String, dynamic>;
    _heard.add(message);
    final params = message['params'] as Map<String, dynamic>;
    Map<String, dynamic> result(Object? value) => {'id': id, 'result': value};
    Map<String, dynamic> error(Map<String, Object?> error) => {
      'id': id,
      'error': error,
    };
    switch (message['method']) {
      case 'echo':
        return result(params);
      case 'wait':
        await Future<void>.delayed(Duration(milliseconds: params['ms'] as int));
        return result({'n': params['n']});
      case 'hold':
        return (_held[id] = Completer()).future;
      case 'cancel':
        final target = params['id'] as int;
        final held = _held.remove(target);
        held?.complete({
          'id': target,
          'error': {'type': 'Cancelled', 'message': 'the app cancelled it'},
        });
        return result({'cancelled': held != null});
      case 'heard':
        return result({'requests': _heard});
      case 'emit':
        _events.add(jsonEncode(params));
        return result(true);
      case 'oom':
        return error({
          'type': 'java.lang.OutOfMemoryError',
          'message': 'Java heap space',
          'trace': 'at dev.akash.cs3test.Limits.fill(Limits.kt:12)',
          'outOfMemory': true,
          'maxMemoryMb': 512,
        });
      case 'fail':
        return error({
          'type': 'java.lang.IllegalStateException',
          'message': 'boom',
          'trace':
              'at dev.akash.cs3test.TestProvider.search(TestProvider.kt:40)',
        });
      case 'secret':
        return result({'token': 'hunter2'});
      case 'die':
        const reason = 'engine exited with code 1:\nthe fake was told to';
        _ended.complete(reason);
        for (final held in _held.values) {
          held.completeError(StateError(reason));
        }
        _held.clear();
        throw StateError(reason);
      case 'hello':
        return result({'engine': '0.4.0', 'platform': 'fake'});
      case 'providers':
        return result([
          {'name': 'Fake', 'plugin': '/plugins/fake.cs3'},
        ]);
      case 'memory':
        return result({
          'maxMemoryMb': 512,
          if (committedHeap) 'totalMemoryMb': 256,
          'usedMemoryMb': 100,
        });
      case 'gc':
        return result({
          'maxMemoryMb': 512,
          if (committedHeap) 'totalMemoryMb': 64,
          'usedMemoryMb': 40,
        });
      case 'openSettings':
        return result({'session': 3});
      case 'webCaptured':
        return result(true);
      case 'setClearances':
        return result(2);
      default:
        return result({'method': message['method'], 'params': params});
    }
  }

  @override
  Future<void> close() async {
    if (!_ended.isCompleted) _ended.complete('the engine was closed');
  }
}

Future<Cs3Transport> _fakeEngine(String _, String? _, List<String> _) async =>
    _FakeEngine();

Future<Cs3Transport> _channelFakeEngine(
  String _,
  String? _,
  List<String> _,
) async => _FakeEngine(eventsOnChannel: true);

/// An engine whose `memory` and `gc` answer no `totalMemoryMb`.
Future<Cs3Transport> _engineWithoutCommittedHeap(
  String _,
  String? _,
  List<String> _,
) async => _FakeEngine(committedHeap: false);

Future<Cs3Transport> _brokenEngine(String _, String? _, List<String> _) =>
    throw StateError('no engine here');

Future<Cs3Transport> _missingJava(String _, String? _, List<String> _) =>
    throw Cs3EngineException('JavaNotFound', 'no Java 17 here');

// Parsers: they run in the client's worker.

Object? _isolateName(Map<String, dynamic> _) => Isolate.current.debugName;

Object? _token(Map<String, dynamic> result) {
  final token = result['token'] as String;
  throw FormatException('not a token we know: $token');
}

Object? _crashWorker(Map<String, dynamic> _) {
  // An error nothing catches, as a bug in the worker would throw.
  Timer.run(() => throw StateError('a bug in the worker'));
  return null;
}

Object? _exitWorker(Map<String, dynamic> _) => Isolate.exit();

/// Sends `{"event": ...}` to the root isolate as Android's and iOS's engines
/// do: a call of `event` on the `cs3_engine` channel.
Future<void> _platformEvent(Map<String, Object?> event) async {
  await TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .handlePlatformMessage(
        'cs3_engine',
        const StandardMethodCodec().encodeMethodCall(
          MethodCall('event', jsonEncode(event)),
        ),
        (_) {},
      );
}

Matcher _stateError(String message) => throwsA(
  isA<StateError>().having((e) => e.message, 'message', contains(message)),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late int decodes;

  setUp(() {
    Cs3Client.transportFactory = _fakeEngine;
    decodes = 0;
    final decode = Cs3Client.decodeEvent;
    Cs3Client.decodeEvent = (json) {
      decodes++;
      return decode(json);
    };
    addTearDown(() {
      Cs3Client.transportFactory = null;
      Cs3Client.decodeEvent = decode;
    });
  });

  Future<Cs3Client> start({
    void Function(Object error, StackTrace? stack)? onWorkerError,
  }) async {
    final client = await Cs3Client.start(
      dataDir: '/data/cs3',
      onWorkerError: onWorkerError,
    );
    addTearDown(client.close);
    return client;
  }

  group('Cs3Client', () {
    test("a parser runs in the client's worker, cs3-engine", () async {
      final client = await start();
      expect(
        await client.request('echo', {}, parse: _isolateName).result,
        'cs3-engine',
      );
      expect(Isolate.current.debugName, isNot('cs3-engine'));
    });

    test('eight concurrent requests each get their own answer', () async {
      final client = await start();
      // Answered in the reverse order of asking.
      final requests = [
        for (var n = 0; n < 8; n++)
          client.request('wait', {'ms': (8 - n) * 15, 'n': n}),
      ];
      expect(requests.map((r) => r.id).toSet(), hasLength(8));
      expect(await Future.wait(requests.map((r) => r.result)), [
        for (var n = 0; n < 8; n++) {'n': n},
      ]);
    });

    test("cancel sends cancel{id}, and the request ends with the engine's "
        'Cancelled', () async {
      final client = await start();
      final held = client.request('hold', {});
      expect(await held.cancel(), isTrue);
      await expectLater(
        held.result,
        throwsA(
          isA<Cs3EngineException>().having((e) => e.type, 'type', 'Cancelled'),
        ),
      );
      final heard = await client.request('heard', {}).result;
      expect(
        (heard! as Map<String, dynamic>)['requests'],
        contains(
          allOf(
            containsPair('method', 'cancel'),
            containsPair('params', {'id': held.id}),
          ),
        ),
      );
    });

    test('a cancel the engine finds nothing to end for answers false, and the '
        'request runs to its end', () async {
      final client = await start();
      // As when the cancel overtakes its request in the engine.
      final slow = client.request('wait', {'ms': 100, 'n': 1});
      expect(await slow.cancel(), isFalse);
      expect(await slow.result, {'n': 1});
      // One that has answered isn't asked about: the engine is done with it.
      final heard = await client.request('heard', {}).result;
      expect(await slow.cancel(), isFalse);
      final again = await client.request('heard', {}).result;
      int cancels(Object? heard) =>
          ((heard! as Map<String, dynamic>)['requests'] as List)
              .where((r) => (r as Map<String, dynamic>)['method'] == 'cancel')
              .length;
      expect(cancels(again), cancels(heard));
    });

    test('one event reaches three listeners after one decode', () async {
      final client = await start();
      final heard = [for (var i = 0; i < 3; i++) client.events.first];
      await client.request('emit', {'event': 'toast', 'text': 'hi'}).result;
      final events = await Future.wait(heard);
      expect(events.first, {'event': 'toast', 'text': 'hi'});
      expect(events[1], same(events.first));
      expect(events[2], same(events.first));
      expect(decodes, 1);
    });

    test('an event is read-only for every listener, its nested maps and lists '
        'too', () async {
      final client = await start();
      final first = client.events.first;
      final second = client.events.first;
      final sent = {
        'event': 'ui',
        'session': 3,
        'windows': [
          {'id': 1, 'title': 'Sign in'},
        ],
      };
      await client.request('emit', sent).result;
      final event = await first;
      expect(() => event['session'] = 4, throwsUnsupportedError);
      expect(() => event.remove('session'), throwsUnsupportedError);
      final windows = event['windows'] as List<dynamic>;
      expect(() => windows.add(<String, dynamic>{}), throwsUnsupportedError);
      expect(() => windows[0] = <String, dynamic>{}, throwsUnsupportedError);
      expect(windows.clear, throwsUnsupportedError);
      final window = windows.first as Map<String, dynamic>;
      expect(() => window['title'] = 'Changed', throwsUnsupportedError);
      // The others see what the engine sent.
      expect(await second, same(event));
      expect(await second, sent);
    });

    test("a nested map or list read twice from an event is the same object, "
        'which indexOf, contains and sets find', () async {
      final client = await start();
      final heard = client.events.first;
      await client.request('emit', {
        'event': 'ui',
        'a': {'b': 1},
        'windows': [
          {'id': 1},
          {'id': 2},
        ],
      }).result;
      final event = await heard;
      final windows = event['windows'] as List<dynamic>;
      expect(windows.indexOf(windows.first), 0);
      expect(windows.indexOf(windows.last), 1);
      expect(windows.contains(windows[1]), isTrue);
      expect(identical(event['a'], event['a']), isTrue);
      expect(identical(event['windows'], windows), isTrue);
      expect(identical(windows[0], windows.first), isTrue);
      final seen = {for (final window in windows) window};
      expect(seen, hasLength(2));
      expect(seen.contains(windows.first), isTrue);
      expect(seen.contains((event['windows'] as List<dynamic>)[1]), isTrue);
      // Still read-only.
      expect(
        () => (windows.first as Map<String, dynamic>)['id'] = 3,
        throwsUnsupportedError,
      );
      expect(() => windows.add(<String, dynamic>{}), throwsUnsupportedError);
      expect(
        () => (event['a'] as Map<String, dynamic>)['b'] = 2,
        throwsUnsupportedError,
      );
    });

    test(
      'an out-of-memory error arrives with outOfMemory and maxMemoryMb',
      () async {
        final client = await start();
        await expectLater(
          client.request('oom', {}).result,
          throwsA(
            isA<Cs3EngineException>()
                .having((e) => e.type, 'type', 'java.lang.OutOfMemoryError')
                .having((e) => e.message, 'message', 'Java heap space')
                .having((e) => e.trace, 'trace', contains('Limits.kt'))
                .having((e) => e.outOfMemory, 'outOfMemory', isTrue)
                .having((e) => e.maxMemoryMb, 'maxMemoryMb', 512),
          ),
        );
        await expectLater(
          client.request('fail', {}).result,
          throwsA(
            isA<Cs3EngineException>()
                .having(
                  (e) => e.type,
                  'type',
                  'java.lang.IllegalStateException',
                )
                .having((e) => e.outOfMemory, 'outOfMemory', isFalse)
                .having((e) => e.maxMemoryMb, 'maxMemoryMb', isNull),
          ),
        );
      },
    );

    test("the engine's death fails pending requests with StateError, turns "
        'isRunning false and completes exited', () async {
      final workerErrors = <Object>[];
      final client = await start(
        onWorkerError: (error, _) => workerErrors.add(error),
      );
      final pending = [
        client.request('hold', {}).result,
        client.request('hold', {}).result,
      ];
      // Stopped by the time a caller hears its call failed.
      final runningWhenFailed = pending.first.then(
        (_) => true,
        onError: (Object _) => client.isRunning,
      );
      final dying = client.request('die', {}).result;
      // Each heard before the death: an error nobody listens for is uncaught.
      await Future.wait([
        for (final request in [...pending, dying])
          expectLater(request, _stateError('engine exited')),
      ]);
      expect(await runningWhenFailed, isFalse);
      await client.exited.timeout(const Duration(seconds: 5));
      expect(client.isRunning, isFalse);
      await expectLater(
        client.request('echo', {}).result,
        _stateError('engine exited'),
      );
      expect(workerErrors, isEmpty);
    });

    test(
      "a parser's throw becomes ParseError without the payload's text",
      () async {
        final client = await start();
        await expectLater(
          client.request('secret', {}, parse: _token).result,
          throwsA(
            isA<Cs3EngineException>()
                .having((e) => e.type, 'type', 'ParseError')
                .having((e) => e.message, 'message', 'FormatException')
                .having((e) => '$e', 'toString', isNot(contains('hunter2'))),
          ),
        );
        // The client goes on.
        expect(await client.request('echo', {'a': 1}).result, {'a': 1});
      },
    );

    test("the worker's uncaught error fails pending requests, reaches "
        'onWorkerError, and ends the client', () async {
      final workerErrors = <(Object, StackTrace?)>[];
      final client = await start(
        onWorkerError: (error, stack) => workerErrors.add((error, stack)),
      );
      final pending = client.request('hold', {}).result;
      client.request('echo', {}, parse: _crashWorker).result.ignore();
      await expectLater(pending, _stateError('worker'));
      await client.exited.timeout(const Duration(seconds: 5));
      expect(client.isRunning, isFalse);
      expect(workerErrors, hasLength(1));
      expect('${workerErrors.single.$1}', contains('a bug in the worker'));
      expect(workerErrors.single.$2, isNotNull);
      await expectLater(
        client.request('echo', {}).result,
        _stateError('worker'),
      );
    });

    test("the worker's exit fails pending requests, reaches onWorkerError, and "
        'ends the client', () async {
      final workerErrors = <Object>[];
      final client = await start(
        onWorkerError: (error, _) => workerErrors.add(error),
      );
      final pending = client.request('hold', {}).result;
      final exiting = client.request('echo', {}, parse: _exitWorker).result;
      await Future.wait([
        expectLater(exiting, _stateError('worker')),
        expectLater(pending, _stateError('worker')),
      ]);
      await client.exited.timeout(const Duration(seconds: 5));
      expect(client.isRunning, isFalse);
      expect(workerErrors.single, isA<StateError>());
    });

    test(
      "a transport that doesn't start fails start, as the engine's error",
      () async {
        Cs3Client.transportFactory = _brokenEngine;
        await expectLater(
          Cs3Client.start(dataDir: '/data/cs3'),
          throwsA(
            isA<Cs3EngineException>()
                .having((e) => e.type, 'type', 'EngineStartError')
                .having(
                  (e) => e.message,
                  'message',
                  contains('no engine here'),
                ),
          ),
        );
        Cs3Client.transportFactory = _missingJava;
        await expectLater(
          Cs3Client.start(dataDir: '/data/cs3'),
          throwsA(
            isA<Cs3EngineException>().having(
              (e) => e.type,
              'type',
              'JavaNotFound',
            ),
          ),
        );
      },
    );

    test('memory keeps the committed heap when the engine gives it', () async {
      final client = await start();
      final memory = await client.memory();
      expect(memory, const Cs3Memory(maxMb: 512, usedMb: 100, totalMb: 256));
      expect(
        memory.hashCode,
        const Cs3Memory(maxMb: 512, usedMb: 100, totalMb: 256).hashCode,
      );
      expect(
        memory.hashCode,
        isNot(const Cs3Memory(maxMb: 512, usedMb: 100, totalMb: 255).hashCode),
        reason: 'the committed heap is part of the hash',
      );
      expect('$memory', 'Cs3Memory(maxMb: 512, usedMb: 100, totalMb: 256)');
      expect(
        memory,
        isNot(const Cs3Memory(maxMb: 512, usedMb: 100, totalMb: 255)),
        reason: 'the committed heap is part of the value',
      );
      expect(
        await client.gc(),
        const Cs3Memory(maxMb: 512, usedMb: 40, totalMb: 64),
      );
    });

    test('an answer without it reads null', () async {
      Cs3Client.transportFactory = _engineWithoutCommittedHeap;
      final client = await start();
      final memory = await client.memory();
      expect(memory.totalMb, isNull);
      expect(memory, const Cs3Memory(maxMb: 512, usedMb: 100));
      expect(
        memory,
        isNot(const Cs3Memory(maxMb: 512, usedMb: 100, totalMb: 0)),
      );
      expect('$memory', 'Cs3Memory(maxMb: 512, usedMb: 100, totalMb: null)');
      expect(await client.gc(), const Cs3Memory(maxMb: 512, usedMb: 40));
    });

    test("request ids are unique in the process: the client's number times "
        "2^32, plus the request's count", () async {
      final a = await start();
      final b = await start();
      const span = 1 << 32;
      final a1 = a.request('echo', {});
      final a2 = a.request('echo', {});
      final b1 = b.request('echo', {});
      expect(a1.id % span, 1);
      expect(a2.id, a1.id + 1);
      expect(b1.id % span, 1);
      expect(a1.id ~/ span, greaterThan(0));
      expect(b1.id ~/ span, greaterThan(a1.id ~/ span));
      await Future.wait([a1.result, a2.result, b1.result]);
    });

    test('close stops the client: requests fail with StateError, exited '
        'completes, and events end', () async {
      final client = await start();
      final eventsDone = client.events.isEmpty;
      expect(client.isRunning, isTrue);
      await client.close();
      expect(client.isRunning, isFalse);
      await client.exited.timeout(const Duration(seconds: 5));
      expect(await eventsDone, isTrue);
      await expectLater(
        client.request('echo', {}).result,
        _stateError('closed'),
      );
      // Closing again does nothing.
      await client.close();
    });

    test('stopReason is null while the client runs, and once it stops says '
        "why: the engine's exit, the worker's death, or the close", () async {
      final dead = await start();
      expect(dead.stopReason, isNull);
      await expectLater(
        dead.request('die', {}).result,
        _stateError('engine exited'),
      );
      await dead.exited.timeout(const Duration(seconds: 5));
      expect(
        dead.stopReason,
        'engine exited with code 1:\nthe fake was told to',
      );
      final crashed = await start();
      crashed.request('echo', {}, parse: _crashWorker).result.ignore();
      await crashed.exited.timeout(const Duration(seconds: 5));
      expect(
        crashed.stopReason,
        allOf(contains('worker failed'), contains('a bug in the worker')),
      );
      final closed = await start();
      expect(closed.stopReason, isNull);
      await closed.close();
      expect(closed.stopReason, 'the engine was closed');
    });

    test("processWide says whether the engine outlives the client: Android's "
        "and iOS's, which the whole process shares (their events come on the "
        "channel), and not the desktops' java, which ends with it", () async {
      final desktop = await start();
      expect(desktop.processWide, isFalse);
      Cs3Client.transportFactory = _channelFakeEngine;
      final mobile = await start();
      expect(mobile.processWide, isTrue);
      await mobile.close();
      expect(mobile.processWide, isTrue, reason: 'it stays what it was');
    });

    test('workerDied is true once the worker died after starting, the case '
        "onWorkerError hears, and false while it runs, after the engine's "
        'death and after a close (Ruling 2F-49)', () async {
      final heard = <Object>[];
      final dead = await start(onWorkerError: (error, _) => heard.add(error));
      expect(dead.workerDied, isFalse);
      await expectLater(
        dead.request('die', {}).result,
        _stateError('engine exited'),
      );
      await dead.exited.timeout(const Duration(seconds: 5));
      expect(
        dead.workerDied,
        isFalse,
        reason: 'the engine died, not the worker',
      );
      expect(heard, isEmpty);

      final crashed = await start(
        onWorkerError: (error, _) => heard.add(error),
      );
      crashed.request('echo', {}, parse: _crashWorker).result.ignore();
      await crashed.exited.timeout(const Duration(seconds: 5));
      expect(crashed.workerDied, isTrue);
      expect(heard, hasLength(1));

      final exited = await start(onWorkerError: (error, _) => heard.add(error));
      exited.request('echo', {}, parse: _exitWorker).result.ignore();
      await exited.exited.timeout(const Duration(seconds: 5));
      expect(exited.workerDied, isTrue);
      expect(heard, hasLength(2));

      // With no one to hear it, a worker's death is still one.
      final unheard = await start();
      unheard.request('echo', {}, parse: _crashWorker).result.ignore();
      await unheard.exited.timeout(const Duration(seconds: 5));
      expect(unheard.workerDied, isTrue);

      final closed = await start();
      await closed.close();
      expect(closed.workerDied, isFalse);
    });

    test(
      'a start off the root isolate fails, and never hangs: the root handler '
      "can't be set there",
      () async {
        // Each start in a spawned isolate, whose own statics have no fake yet.
        final outcomes = await Isolate.run(() async {
          Cs3Client.transportFactory = _channelFakeEngine;
          Future<String> outcome(Future<Object> start) async {
            try {
              await start.timeout(const Duration(seconds: 10));
              return 'started';
            } on TimeoutException {
              return 'hung';
            } catch (error) {
              final kind = error is AssertionError
                  ? 'AssertionError'
                  : '${error.runtimeType}';
              return '$kind: $error';
            }
          }

          return [
            await outcome(Cs3Client.start(dataDir: '/data/cs3')),
            // A second start fails the same way, and never hangs: the first
            // left no client registered, so this one tries the handler again.
            await outcome(Cs3Client.start(dataDir: '/data/cs3')),
          ];
        });
        expect(outcomes, [
          for (var i = 0; i < 2; i++)
            allOf(
              startsWith('AssertionError'),
              contains('setMethodCallHandler'),
            ),
        ]);
      },
    );

    test("Android's and iOS's events reach every client through one handler, "
        'decoded once', () async {
      Cs3Client.transportFactory = _channelFakeEngine;
      final a = await start();
      final b = await Cs3Client.start(dataDir: '/data/cs3');
      addTearDown(b.close);
      final heard = [a.events.first, b.events.first];
      await _platformEvent({'event': 'uiClosed', 'session': 3});
      final events = await Future.wait(heard);
      expect(events.first, {'event': 'uiClosed', 'session': 3});
      expect(events.last, same(events.first));
      expect(decodes, 1);

      // Closing one leaves the handler to the other.
      await b.close();
      final next = a.events.first;
      await _platformEvent({'event': 'toast', 'text': 'hi'});
      expect(await next, {'event': 'toast', 'text': 'hi'});
      expect(decodes, 2);

      // With none left, nothing listens.
      await a.close();
      await _platformEvent({'event': 'toast', 'text': 'again'});
      expect(decodes, 2);
    });
  });
}
