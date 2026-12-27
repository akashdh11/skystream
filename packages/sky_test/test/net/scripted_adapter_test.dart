import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_test/sky_test.dart';

/// A [DioException] of the given [type].
TypeMatcher<DioException> _dioError(DioExceptionType type) =>
    isA<DioException>().having((e) => e.type, 'type', type);

void main() {
  late ScriptedAdapter adapter;
  late Dio dio;

  setUp(() {
    adapter = ScriptedAdapter();
    dio = Dio(BaseOptions(baseUrl: 'http://scripted.test'))
      ..httpClientAdapter = adapter;
  });

  group('json and bytes answers', () {
    test('json answers with its status and a body dio parses', () async {
      adapter.enqueue(
        ScriptedAnswer.json({
          'a': [1, 2],
        }, status: 201),
      );
      final response = await dio.get<dynamic>('/x');
      expect(response.statusCode, 201);
      expect(response.data, {
        'a': [1, 2],
      });
    });

    test('json is labelled application/json unless the answer sets its own '
        'content type', () async {
      adapter
        ..enqueue(ScriptedAnswer.json({'a': 1}))
        ..enqueue(
          ScriptedAnswer.json(
            {'a': 1},
            headers: {
              'Content-Type': ['text/plain'],
            },
          ),
        );
      final labelled = await dio.get<dynamic>('/x');
      expect(labelled.headers['content-type'], [
        'application/json; charset=utf-8',
      ]);
      final own = await dio.get<dynamic>('/x');
      expect(own.headers['content-type'], ['text/plain']);
      expect(own.data, '{"a":1}', reason: 'text/plain is not parsed');
    });

    test('a json answer with its own content type has no second one', () async {
      adapter.enqueue(
        ScriptedAnswer.json(
          {'a': 1},
          headers: {
            'Content-Type': ['text/plain'],
          },
        ),
      );
      final body = await adapter.fetch(RequestOptions(path: '/x'), null, null);
      final contentTypes = body.headers.entries.where(
        (e) => e.key.toLowerCase() == 'content-type',
      );
      expect(contentTypes.map((e) => e.value), [
        ['text/plain'],
      ]);
    });

    test('headers reach the response with every value, whatever the case of '
        'their names', () async {
      adapter.enqueue(
        ScriptedAnswer.json(
          {},
          headers: {
            'Retry-After': ['3'],
            'x-seen': ['a', 'b'],
          },
        ),
      );
      final response = await dio.get<dynamic>('/x');
      expect(response.headers['retry-after'], ['3']);
      expect(response.headers['X-Seen'], ['a', 'b']);
    });

    test('a status dio rejects reaches the caller as a bad response that '
        'holds the answer', () async {
      adapter.enqueue(
        ScriptedAnswer.json(
          {'why': 'busy'},
          status: 503,
          headers: {
            'retry-after': ['3'],
            'cf-mitigated': ['challenge'],
          },
        ),
      );
      await expectLater(
        dio.get<dynamic>('/x'),
        throwsA(
          _dioError(DioExceptionType.badResponse)
              .having((e) => e.response?.statusCode, 'status', 503)
              .having((e) => e.response?.data, 'data', {'why': 'busy'})
              .having(
                (e) => e.response?.headers.value('retry-after'),
                'retry-after',
                '3',
              )
              .having(
                (e) => e.response?.headers.value('cf-mitigated'),
                'cf-mitigated',
                'challenge',
              ),
        ),
      );
    });

    test('bytes answers with the bytes as given, their status and headers, '
        'and no content type of its own', () async {
      adapter.enqueue(
        ScriptedAnswer.bytes(
          [1, 2, 3],
          status: 206,
          headers: {
            'x-part': ['1'],
          },
        ),
      );
      final response = await dio.get<List<int>>(
        '/x',
        options: Options(responseType: ResponseType.bytes),
      );
      expect(response.data, [1, 2, 3]);
      expect(response.statusCode, 206);
      expect(response.headers['x-part'], ['1']);
      expect(response.headers['content-type'], isNull);
    });

    test('bytes may be empty, as in a 304', () async {
      adapter.enqueue(ScriptedAnswer.bytes(const [], status: 304));
      await expectLater(
        dio.get<dynamic>('/x'),
        throwsA(
          _dioError(DioExceptionType.badResponse)
              .having((e) => e.response?.statusCode, 'status', 304),
        ),
      );
    });

    test('an answer keeps the headers it was given when the caller changes '
        'its map afterwards', () async {
      final headers = <String, List<String>>{
        'x-seen': ['a'],
      };
      adapter.enqueue(ScriptedAnswer.json({}, headers: headers));
      headers['x-seen']!.add('b');
      headers['x-late'] = ['c'];
      final response = await dio.get<dynamic>('/x');
      expect(response.headers['x-seen'], ['a']);
      expect(response.headers['x-late'], isNull);
    });

    test('an answer keeps the bytes it was given when the caller changes '
        'its list afterwards', () async {
      final bytes = [1, 2, 3];
      adapter.enqueue(ScriptedAnswer.bytes(bytes));
      bytes[0] = 9;
      final response = await dio.get<List<int>>(
        '/x',
        options: Options(responseType: ResponseType.bytes),
      );
      expect(response.data, [1, 2, 3]);
    });
  });

  test(
    'one reply queued twice gives each request a response of its own',
    () async {
      final reply = ScriptedAnswer.bytes(
        [1, 2, 3],
        headers: {
          'x-seen': ['a'],
        },
      );
      adapter
        ..enqueue(reply)
        ..enqueue(reply);
      final options = Options(responseType: ResponseType.bytes);
      final first = await dio.get<List<int>>('/x', options: options);
      // In place, on the list and the bytes the first response was built from.
      first.headers.add('x-seen', 'b');
      first.data![0] = 9;
      final second = await dio.get<List<int>>('/x', options: options);
      expect(second.headers['x-seen'], ['a']);
      expect(second.data, [1, 2, 3]);
    },
  );

  group('the queue', () {
    test('answers play one per call, in the order they were queued', () async {
      adapter
        ..enqueue(ScriptedAnswer.json({'n': 1}))
        ..enqueue(ScriptedAnswer.json({'n': 2}))
        ..enqueue(ScriptedAnswer.json({'n': 3}));
      expect((await dio.get<dynamic>('/a')).data, {'n': 1});
      expect((await dio.get<dynamic>('/b')).data, {'n': 2});
      expect((await dio.get<dynamic>('/c')).data, {'n': 3});
    });

    test('an answer queued after calls were made plays next', () async {
      adapter.enqueue(ScriptedAnswer.json({'n': 1}));
      await dio.get<dynamic>('/a');
      adapter.enqueue(ScriptedAnswer.json({'n': 2}));
      expect((await dio.get<dynamic>('/b')).data, {'n': 2});
    });

    test('with nothing queued the request fails loudly: a StateError that '
        'names the request', () async {
      await expectLater(
        dio.get<dynamic>('/x', queryParameters: {'q': '1'}),
        throwsA(
          isA<DioException>().having(
            (e) => e.error,
            'error',
            isA<StateError>().having(
              (s) => s.message,
              'message',
              'no scripted answer for GET http://scripted.test/x?q=1',
            ),
          ),
        ),
      );
    });

    test('a call with no answer queued is still recorded', () async {
      await expectLater(dio.get<dynamic>('/x'), throwsA(isA<DioException>()));
      expect(adapter.calls.single.path, '/x');
    });

    test('an exhausted queue fails the same way', () async {
      adapter.enqueue(ScriptedAnswer.json({}));
      await dio.get<dynamic>('/a');
      await expectLater(
        dio.post<dynamic>('/b'),
        throwsA(
          isA<DioException>().having(
            (e) => e.error,
            'error',
            isA<StateError>().having(
              (s) => s.message,
              'message',
              'no scripted answer for POST http://scripted.test/b',
            ),
          ),
        ),
      );
    });
  });

  group('calls', () {
    test('records the options of every request, in order', () async {
      adapter
        ..enqueue(ScriptedAnswer.json({}))
        ..enqueue(ScriptedAnswer.json({}));
      await dio.get<dynamic>('/a');
      await dio.post<dynamic>(
        '/b',
        data: {'k': 'v'},
        options: Options(headers: {'X-Seen': '1'}),
      );
      expect(adapter.calls.map((o) => '${o.method} ${o.path}'), [
        'GET /a',
        'POST /b',
      ]);
      expect(adapter.calls[1].data, {'k': 'v'});
      expect(adapter.calls[1].headers['X-Seen'], '1');
    });

    test('is the live list: a list read earlier shows later calls', () async {
      final calls = adapter.calls;
      adapter.enqueue(ScriptedAnswer.json({}));
      await dio.get<dynamic>('/a');
      expect(calls, hasLength(1));
    });

    test('cannot be changed by the test that reads it', () async {
      adapter.enqueue(ScriptedAnswer.json({}));
      await dio.get<dynamic>('/a');
      expect(() => adapter.calls.clear(), throwsUnsupportedError);
      expect(adapter.calls, hasLength(1));
    });
  });

  group('error answers', () {
    for (final type in DioExceptionType.values) {
      test('${type.name} fails the request with that type, carrying that '
          'request', () async {
        adapter.enqueue(ScriptedAnswer.error(type));
        await expectLater(
          dio.get<dynamic>('/x', queryParameters: {'id': 7}),
          throwsA(
            _dioError(type).having(
              (e) => identical(e.requestOptions, adapter.calls.single),
              'is the request the adapter was given',
              isTrue,
            ),
          ),
        );
      });
    }

    test('are played in turn with the other answers', () async {
      adapter
        ..enqueue(ScriptedAnswer.error(DioExceptionType.connectionError))
        ..enqueue(ScriptedAnswer.json({'ok': true}));
      await expectLater(
        dio.get<dynamic>('/x'),
        throwsA(_dioError(DioExceptionType.connectionError)),
      );
      expect((await dio.get<dynamic>('/x')).data, {'ok': true});
    });
  });

  group('hold', () {
    test('waits for its gate, then plays the answer the gate gets', () async {
      final gate = Completer<ScriptedAnswer>();
      adapter.enqueue(ScriptedAnswer.hold(gate));
      var answered = false;
      final result = dio.get<dynamic>('/x').whenComplete(() => answered = true);
      await pumpEventQueue();
      expect(adapter.calls, hasLength(1), reason: 'the request is in flight');
      expect(answered, isFalse);
      gate.complete(ScriptedAnswer.json({'ok': true}));
      expect((await result).data, {'ok': true});
    });

    test('a gate may answer with an error', () async {
      final gate = Completer<ScriptedAnswer>();
      adapter.enqueue(ScriptedAnswer.hold(gate));
      final result = expectLater(
        dio.get<dynamic>('/x'),
        throwsA(_dioError(DioExceptionType.receiveTimeout)),
      );
      await pumpEventQueue();
      gate.complete(ScriptedAnswer.error(DioExceptionType.receiveTimeout));
      await result;
    });

    test('a gate that is already complete answers at once', () async {
      adapter.enqueue(
        ScriptedAnswer.hold(
          Completer<ScriptedAnswer>()..complete(ScriptedAnswer.json({'n': 1})),
        ),
      );
      expect((await dio.get<dynamic>('/x')).data, {'n': 1});
    });

    test('a cancel that fires first fails the fetch with a cancel error '
        'carrying the request, and is counted', () async {
      adapter.enqueue(ScriptedAnswer.hold(Completer<ScriptedAnswer>()));
      final cancel = Completer<void>();
      final options = RequestOptions(path: '/x');
      final held = expectLater(
        adapter.fetch(options, null, cancel.future),
        throwsA(
          _dioError(DioExceptionType.cancel)
              .having((e) => e.requestOptions, 'requestOptions', same(options)),
        ),
      );
      await pumpEventQueue();
      expect(adapter.cancels, 0, reason: 'still waiting');
      cancel.complete();
      await held;
      expect(adapter.cancels, 1);
    });

    test('cancelling through a CancelToken is counted once', () async {
      adapter.enqueue(ScriptedAnswer.hold(Completer<ScriptedAnswer>()));
      final token = CancelToken();
      final result = expectLater(
        dio.get<dynamic>('/x', cancelToken: token),
        throwsA(_dioError(DioExceptionType.cancel)),
      );
      await pumpEventQueue();
      token.cancel();
      await result;
      await pumpEventQueue();
      expect(adapter.cancels, 1);
    });

    test(
      'a cancel that comes after the gate answered is not counted',
      () async {
        final gate = Completer<ScriptedAnswer>();
        adapter.enqueue(ScriptedAnswer.hold(gate));
        final cancel = Completer<void>();
        final fetched = adapter.fetch(
          RequestOptions(path: '/x'),
          null,
          cancel.future,
        );
        gate.complete(ScriptedAnswer.json({'ok': true}));
        expect((await fetched).statusCode, 200);
        cancel.complete();
        await pumpEventQueue();
        expect(adapter.cancels, 0);
      },
    );

    test(
      'a request that no cancel reaches simply waits for its gate',
      () async {
        final gate = Completer<ScriptedAnswer>();
        adapter.enqueue(ScriptedAnswer.hold(gate));
        final fetched = adapter.fetch(RequestOptions(path: '/x'), null, null);
        await pumpEventQueue();
        gate.complete(ScriptedAnswer.bytes([7]));
        expect((await fetched).statusCode, 200);
        expect(adapter.cancels, 0);
      },
    );

    test('answers that are not held ignore a cancel', () async {
      adapter.enqueue(ScriptedAnswer.json({'ok': true}));
      final token = CancelToken();
      final response = await dio.get<dynamic>('/x', cancelToken: token);
      token.cancel();
      await pumpEventQueue();
      expect(response.data, {'ok': true});
      expect(adapter.cancels, 0);
    });
  });

  group('close', () {
    test('is a no-op: the adapter answers after it', () async {
      adapter
        ..close()
        ..close(force: true)
        ..enqueue(ScriptedAnswer.json({'ok': true}));
      expect((await dio.get<dynamic>('/x')).data, {'ok': true});
    });
  });
}
