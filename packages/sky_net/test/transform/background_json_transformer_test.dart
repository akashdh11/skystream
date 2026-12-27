import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:dio/io.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_net/sky_net.dart';
import 'package:sky_test/sky_test.dart';

/// Today's transformer: dio's default, `Dio.transformer` in dio 5.11.1
/// (`dio_mixin.dart`). The parity group holds the new transformer to its
/// result shapes. Where the decoding runs differs by design.
final FusedTransformer _v2 = FusedTransformer(
  contentLengthIsolateThreshold: 50 * 1024,
);

const int _sixtyFourKb = 64 * 1024;

void main() {
  test('decides on the decoded length, not Content-Length', () async {
    final calls = <int>[];
    final t = BackgroundJsonTransformer(
      offIsolate: (b, {required json}) async {
        calls.add(b.length);
        return jsonDecode(utf8.decode(b));
      },
    );
    final big = utf8.encode(
      jsonEncode({'items': List.filled(9000, 'abcdefgh')}),
    ); // ~100 KB
    final body = ResponseBody.fromBytes(
      big,
      200,
      headers: {
        'content-type': ['application/json'],
        'content-length': ['20000'], // what a gzip answer advertises
      },
    );
    final data = await t.transformResponse(RequestOptions(path: '/'), body);
    expect(calls, [big.length]);
    expect((data as Map<String, dynamic>)['items'], hasLength(9000));
  });

  test('a body of 64 KB or less decodes on the calling isolate', () async {
    final spy = _OffIsolateSpy();
    final t = BackgroundJsonTransformer(offIsolate: spy.call);
    final small = utf8.encode(
      jsonEncode({'items': List.filled(900, 'abcdefgh')}),
    ); // ~10 KB
    final data = await t.transformResponse(
      _options(),
      _body(small, type: 'application/json'),
    );
    expect(spy.calls, isEmpty);
    expect((data as Map<String, dynamic>)['items'], hasLength(900));
  });

  test('large plain text is decoded off the isolate too', () async {
    final spy = _OffIsolateSpy();
    final t = BackgroundJsonTransformer(offIsolate: spy.call);
    final text = 'plain text. ' * 9000; // ~108 KB
    final data = await t.transformResponse(_options(), _text(text));
    expect(spy.calls, [(length: text.length, json: false)]);
    expect(data, text);
  });

  test('keepRawBody stores the decoded bytes in extra', () async {
    final t = BackgroundJsonTransformer();
    final bytes = utf8.encode('{"a":[1,2,3]}');
    final options = _options(extra: {SkyNetExtra.keepRawBody: true});
    final data = await t.transformResponse(
      options,
      _body(bytes, type: 'application/json'),
    );
    expect(data, {
      'a': [1, 2, 3],
    });
    expect(options.extra[SkyNetExtra.rawBody], isA<Uint8List>());
    expect(options.extra[SkyNetExtra.rawBody], orderedEquals(bytes));
  });

  group('parity with FusedTransformer', () {
    for (final c in _parityCases) {
      test(c.name, () async {
        final mine = await _outcome(BackgroundJsonTransformer(), c);
        final v2 = await _outcome(_v2, c);
        expect(mine.error, v2.error, reason: 'the same failure, or none');
        expect(mine.value, v2.value, reason: 'the same value');
        expect(
          mine.value.runtimeType,
          v2.value.runtimeType,
          reason: 'the same shape',
        );
        // The case is what its name says: v2 is the yardstick.
        final failure = c.failure;
        if (failure == null) {
          expect(v2.value, c.expected);
        } else {
          expect(v2.error, startsWith(failure));
        }
      });
    }

    test('ResponseType.stream returns the body itself, unread', () async {
      final mineBody = _body(utf8.encode('{"a":1}'), type: 'application/json');
      final v2Body = _body(utf8.encode('{"a":1}'), type: 'application/json');
      final options = _options(type: ResponseType.stream);
      expect(
        await BackgroundJsonTransformer().transformResponse(options, mineBody),
        same(mineBody),
      );
      expect(await _v2.transformResponse(options, v2Body), same(v2Body));
    });

    group('transformRequest', () {
      final requests = <String, RequestOptions Function()>{
        'a Map body as JSON': () => RequestOptions(
          path: '/',
          method: 'POST',
          contentType: Headers.jsonContentType,
          data: {
            'a': 1,
            'b': [1, 'two'],
            'c': {'d': null},
          },
        ),
        'a Map body as a form': () => RequestOptions(
          path: '/',
          method: 'POST',
          contentType: Headers.formUrlEncodedContentType,
          data: <String, dynamic>{'a': 1, 'b': 'x y&z', 'c': ''},
        ),
        'a Map body with no content type': () => RequestOptions(
          path: '/',
          method: 'POST',
          data: <String, dynamic>{'a': 1},
        ),
        'a List body as JSON': () => RequestOptions(
          path: '/',
          method: 'POST',
          contentType: Headers.jsonContentType,
          data: [1, 'two', null],
        ),
        'a String body': () => RequestOptions(
          path: '/',
          method: 'POST',
          contentType: Headers.jsonContentType,
          data: '{"already":"text"}',
        ),
        'no body': () => RequestOptions(path: '/', method: 'POST'),
      };
      requests.forEach((name, options) {
        test(name, () async {
          expect(
            await BackgroundJsonTransformer().transformRequest(options()),
            await _v2.transformRequest(options()),
          );
        });
      });

      test('a Map body is encoded as JSON text', () async {
        final options = RequestOptions(
          path: '/',
          method: 'POST',
          contentType: Headers.jsonContentType,
          data: {'a': 1},
        );
        expect(
          await BackgroundJsonTransformer().transformRequest(options),
          '{"a":1}',
        );
      });
    });
  });

  group('where a body is decoded', () {
    test('the default threshold is 64 KB', () {
      expect(BackgroundJsonTransformer().isolateThreshold, _sixtyFourKb);
    });

    test('64 KB exactly stays, one byte more leaves', () async {
      final spy = _OffIsolateSpy();
      final t = BackgroundJsonTransformer(offIsolate: spy.call);
      await t.transformResponse(
        _options(),
        _body(_jsonOfLength(_sixtyFourKb), type: 'application/json'),
      );
      expect(
        spy.calls,
        isEmpty,
        reason: '65,536 bytes is not longer than 64 KB',
      );
      await t.transformResponse(
        _options(),
        _body(_jsonOfLength(_sixtyFourKb + 1), type: 'application/json'),
      );
      expect(spy.calls, [(length: _sixtyFourKb + 1, json: true)]);
    });

    test('isolateThreshold moves the line', () async {
      final spy = _OffIsolateSpy();
      final t = BackgroundJsonTransformer(
        isolateThreshold: 100,
        offIsolate: spy.call,
      );
      await t.transformResponse(
        _options(),
        _body(_jsonOfLength(100), type: 'application/json'),
      );
      expect(spy.calls, isEmpty);
      await t.transformResponse(
        _options(),
        _body(_jsonOfLength(101), type: 'application/json'),
      );
      expect(spy.calls, [(length: 101, json: true)]);
    });

    test('an empty body never leaves the calling isolate', () async {
      final spy = _OffIsolateSpy();
      final t = BackgroundJsonTransformer(
        isolateThreshold: 0,
        offIsolate: spy.call,
      );
      expect(await t.transformResponse(_options(), _json('')), isNull);
      expect(await t.transformResponse(_options(), _text('')), '');
      expect(spy.calls, isEmpty);
      // One byte is already longer than a threshold of 0.
      await t.transformResponse(_options(), _json('1'));
      expect(spy.calls, [(length: 1, json: true)]);
    });

    test(
      'what the off-isolate decoder answers is what the caller gets',
      () async {
        const answer = {'from': 'the worker'};
        final t = BackgroundJsonTransformer(
          offIsolate: (bytes, {required json}) async => answer,
        );
        final data = await t.transformResponse(
          _options(),
          _body(_bigJson(), type: 'application/json'),
        );
        expect(data, same(answer));
      },
    );

    test('the off-isolate decoder is told whether to parse JSON', () async {
      final spy = _OffIsolateSpy();
      final t = BackgroundJsonTransformer(offIsolate: spy.call);
      final big = _bigJson();
      await t.transformResponse(
        _options(),
        _body(big, type: 'application/json'),
      );
      await t.transformResponse(
        _options(type: ResponseType.plain),
        _body(big, type: 'application/json'),
      );
      await t.transformResponse(_options(), _body(big, type: 'text/plain'));
      await t.transformResponse(_options(), _body(big));
      expect(spy.calls, [
        (length: big.length, json: true),
        (length: big.length, json: false),
        (length: big.length, json: false),
        (length: big.length, json: false),
      ]);
    });

    test('a ResponseType.bytes body is handed back as it is', () async {
      final spy = _OffIsolateSpy();
      final t = BackgroundJsonTransformer(offIsolate: spy.call);
      final big = _bigJson();
      final data = await t.transformResponse(
        _options(type: ResponseType.bytes),
        _body(big, type: 'application/json'),
      );
      expect(data, isA<Uint8List>());
      expect(data, orderedEquals(big));
      expect(spy.calls, isEmpty);
    });

    test('a request that brings its own decoder is decoded here', () async {
      final spy = _OffIsolateSpy();
      final t = BackgroundJsonTransformer(offIsolate: spy.call);
      List<int>? seenBytes;
      ResponseBody? seenBody;
      final data = await t.transformResponse(
        _options(
          decoder: (bytes, options, body) {
            seenBytes = bytes;
            seenBody = body;
            return utf8.decode(bytes);
          },
        ),
        _body(_bigJson(), type: 'application/json'),
      );
      expect(
        spy.calls,
        isEmpty,
        reason: 'the decoder is the caller\'s function',
      );
      expect((data as Map<String, dynamic>)['items'], hasLength(9000));
      expect(seenBytes, orderedEquals(_bigJson()));
      expect(await seenBody!.stream.isEmpty, isTrue);
    });

    test('a stream response is returned unread and keeps nothing', () async {
      final spy = _OffIsolateSpy();
      final t = BackgroundJsonTransformer(offIsolate: spy.call);
      var listened = false;
      final body = ResponseBody(
        Stream<Uint8List>.multi((controller) {
          listened = true;
          unawaited(controller.close());
        }),
        200,
        headers: {
          'content-type': ['application/json'],
        },
      );
      final options = _options(
        type: ResponseType.stream,
        extra: {SkyNetExtra.keepRawBody: true},
      );
      expect(await t.transformResponse(options, body), same(body));
      expect(listened, isFalse, reason: 'a stream is the caller\'s to read');
      expect(options.extra, isNot(contains(SkyNetExtra.rawBody)));
      expect(spy.calls, isEmpty);
    });
  });

  group('keepRawBody', () {
    test('is off unless a request asks for it', () async {
      final t = BackgroundJsonTransformer();
      final plain = _options();
      final no = _options(extra: {SkyNetExtra.keepRawBody: false});
      await t.transformResponse(plain, _json('{"a":1}'));
      await t.transformResponse(no, _json('{"a":1}'));
      expect(plain.extra, isNot(contains(SkyNetExtra.rawBody)));
      expect(no.extra, isNot(contains(SkyNetExtra.rawBody)));
    });

    test('keeps the bytes of text, bytes and chunked bodies too', () async {
      final t = BackgroundJsonTransformer();
      final extra = {SkyNetExtra.keepRawBody: true};

      final text = _options(extra: {...extra});
      await t.transformResponse(text, _text('h\u00e9llo'));
      expect(
        text.extra[SkyNetExtra.rawBody],
        orderedEquals(utf8.encode('h\u00e9llo')),
      );

      final bytes = _options(type: ResponseType.bytes, extra: {...extra});
      await t.transformResponse(bytes, _body([1, 2, 3], type: 'image/png'));
      expect(bytes.extra[SkyNetExtra.rawBody], orderedEquals([1, 2, 3]));

      final chunked = _options(extra: {...extra});
      final data = await t.transformResponse(
        chunked,
        _chunks([
          utf8.encode('{"a":'),
          utf8.encode('[1,'),
          utf8.encode('2]}'),
        ], type: 'application/json'),
      );
      expect(data, {
        'a': [1, 2],
      });
      expect(
        chunked.extra[SkyNetExtra.rawBody],
        orderedEquals(utf8.encode('{"a":[1,2]}')),
      );
    });

    test('keeps the bytes as they came, not a re-encoding', () async {
      final t = BackgroundJsonTransformer();
      // A byte order mark, then a byte that is not UTF-8: the text loses both.
      final raw = [0xef, 0xbb, 0xbf, 0x68, 0xff, 0x69];
      final options = _options(extra: {SkyNetExtra.keepRawBody: true});
      final data = await t.transformResponse(
        options,
        _body(raw, type: 'text/plain'),
      );
      expect(data, 'h\uFFFDi');
      expect(options.extra[SkyNetExtra.rawBody], orderedEquals(raw));
    });

    test('keeps the bytes when the request decodes them itself', () async {
      final t = BackgroundJsonTransformer();
      final raw = utf8.encode('{"a":1}');
      final options = _options(
        decoder: (bytes, options, body) => utf8.decode(bytes).toUpperCase(),
        extra: {SkyNetExtra.keepRawBody: true},
      );
      final data = await t.transformResponse(
        options,
        _body(raw, type: 'application/json'),
      );
      expect(data, {'A': 1});
      expect(options.extra[SkyNetExtra.rawBody], orderedEquals(raw));
    });

    test('keeps an empty body as empty bytes', () async {
      final t = BackgroundJsonTransformer();
      final options = _options(extra: {SkyNetExtra.keepRawBody: true});
      expect(await t.transformResponse(options, _json('')), isNull);
      expect(options.extra[SkyNetExtra.rawBody], isA<Uint8List>());
      expect(options.extra[SkyNetExtra.rawBody], isEmpty);
    });

    test('still holds the whole body after a decode off the isolate', () async {
      final t = BackgroundJsonTransformer();
      final big = _bigJson();
      final options = _options(extra: {SkyNetExtra.keepRawBody: true});
      final data = await t.transformResponse(
        options,
        _body(big, type: 'application/json'),
      );
      expect((data as Map<String, dynamic>)['items'], hasLength(9000));
      expect(options.extra[SkyNetExtra.rawBody], orderedEquals(big));
    });
  });

  group('transformTimeout', () {
    test(
      'a decode that outlasts it fails with a transformTimeout error',
      () async {
        final never = Completer<Object?>();
        final t = BackgroundJsonTransformer(
          offIsolate: (bytes, {required json}) => never.future,
        );
        final options = _options(
          transformTimeout: const Duration(milliseconds: 20),
        );
        await expectLater(
          t.transformResponse(
            options,
            _body(_bigJson(), type: 'application/json'),
          ),
          throwsA(
            isA<DioException>()
                .having(
                  (e) => e.type,
                  'type',
                  DioExceptionType.transformTimeout,
                )
                .having(
                  (e) => e.requestOptions,
                  'requestOptions',
                  same(options),
                )
                .having((e) => e.error, 'error', isA<TimeoutException>()),
          ),
        );
      },
    );

    test('fails the way FusedTransformer fails', () async {
      const timeout = Duration(milliseconds: 1);
      // What dio's FusedTransformer throws when its worker is too slow: the
      // error it builds in `fused_transformer.dart` (dio 5.11.1, line 159) from
      // this factory, around the TimeoutException that the worker's timeout
      // gives it. It is built here, not provoked. Provoking it would start dio's
      // real worker: an isolate to spawn, nine megabytes to copy into it and a
      // kill to wait out, all racing a one-millisecond timer on a machine that
      // may be busy with other tests.
      final v2 = DioException.transformTimeout(
        timeout: timeout,
        requestOptions: _options(transformTimeout: timeout),
        error: TimeoutException(
          'Computation timed out after $timeout.',
          timeout,
        ),
      );

      final mine = BackgroundJsonTransformer(
        // A worker that never answers.
        offIsolate: (bytes, {required json}) => Completer<Object?>().future,
      );
      DioException? failure;
      try {
        await mine.transformResponse(
          _options(transformTimeout: timeout),
          _body(_bigJson(), type: 'application/json'),
        );
      } on DioException catch (e) {
        failure = e;
      }
      expect(failure, isNotNull, reason: 'the transformer did not time out');
      expect(failure!.type, DioExceptionType.transformTimeout);
      expect(
        (
          failure.type,
          failure.message,
          failure.response,
          failure.error.runtimeType,
        ),
        (v2.type, v2.message, v2.response, v2.error.runtimeType),
      );
    });

    test('no timeout when it is null or zero', () async {
      for (final timeout in [null, Duration.zero]) {
        final t = BackgroundJsonTransformer(
          offIsolate: (bytes, {required json}) async {
            await Future<void>.delayed(const Duration(milliseconds: 30));
            return 'late but fine';
          },
        );
        final data = await t.transformResponse(
          _options(transformTimeout: timeout),
          _body(_bigJson(), type: 'application/json'),
        );
        expect(data, 'late but fine', reason: 'timeout: $timeout');
      }
    });

    test('a decode that finishes in time is left alone', () async {
      final t = BackgroundJsonTransformer(
        offIsolate: (bytes, {required json}) async => 'in time',
      );
      final data = await t.transformResponse(
        _options(transformTimeout: const Duration(seconds: 30)),
        _body(_bigJson(), type: 'application/json'),
      );
      expect(data, 'in time');
    });
  });

  group('with the default off-isolate decoder', () {
    // Nine megabytes of JSON take tens of milliseconds to parse. That is how
    // long the parse holds the calling isolate when it runs there, the control
    // below; when it runs somewhere else, the calling isolate has little to do.
    //
    // This test cannot inject `offIsolate`, which is what makes the other
    // tests fast and exact: what it proves is that the default worker is a real
    // isolate, and a stand-in would prove nothing about that. So it measures on
    // a real machine, but only the processor time that the calling isolate uses
    // between two turns of its event loop, which other load does not add to.
    // (It once counted the turns: 86 at a load average of 16, and 2 on a busier
    // night, where the control has 1.)

    // Before the measured work: making the body holds the isolate as well.
    setUpAll(() => _hugeJson);

    test(
      'the calling isolate keeps running while a large body decodes',
      () async {
        late dynamic data;
        final hold = await lowestMaxHold(() async {
          data = await BackgroundJsonTransformer().transformResponse(
            _options(),
            _body(_hugeJson, type: 'application/json'),
          );
        });
        expect(
          hold,
          lessThan(kFrameBudget),
          reason: 'the event loop was free while the worker parsed',
        );
        expect((data as Map<String, dynamic>)['items'], hasLength(800000));
      },
    );

    test(
      'control: a body decoded in place holds the calling isolate',
      () async {
        late dynamic data;
        final hold = await lowestMaxHold(() async {
          data =
              await BackgroundJsonTransformer(
                isolateThreshold: _hugeJson.length,
              ).transformResponse(
                _options(),
                _body(_hugeJson, type: 'application/json'),
              );
        }, attempts: 1);
        expect(
          hold,
          greaterThan(const Duration(milliseconds: 16)),
          reason: 'nothing else could run until the parse was over',
        );
        expect((data as Map<String, dynamic>)['items'], hasLength(800000));
      },
    );

    test(
      'a body that is a window into a larger buffer decodes whole',
      () async {
        final json = _bigJson();
        // The way dart:io hands out a chunk: a view into a bigger buffer, with
        // bytes that are not JSON on both sides of it.
        final buffer = Uint8List(json.length + 12)
          ..fillRange(0, 7, 0xff)
          ..setRange(7, 7 + json.length, json)
          ..fillRange(7 + json.length, json.length + 12, 0xff);
        final window = Uint8List.sublistView(buffer, 7, 7 + json.length);
        final options = _options(extra: {SkyNetExtra.keepRawBody: true});
        final data = await BackgroundJsonTransformer().transformResponse(
          options,
          _body(window, type: 'application/json'),
        );
        expect((data as Map<String, dynamic>)['items'], hasLength(9000));
        expect(options.extra[SkyNetExtra.rawBody], orderedEquals(json));
      },
    );
  });

  group('over the wire', () {
    late TestHttpServer server;
    late List<int> decoded;
    late List<int> packed;

    setUp(() async {
      server = await TestHttpServer.start();
      addTearDown(server.close);
      decoded = _bigJson();
      packed = gzip.encode(decoded);
      server.route('/big', (r) async {
        r.response.headers
          ..contentType = ContentType.json
          ..set('content-encoding', 'gzip');
        r.response.contentLength = packed.length;
        r.response.add(packed);
        await r.response.close();
      });
    });

    Dio client(Transformer transformer) {
      final dio = Dio()
        ..httpClientAdapter = IOHttpClientAdapter(
          // Straight to the loopback server, whatever http_proxy says.
          createHttpClient: () => HttpClient()..findProxy = (_) => 'DIRECT',
        )
        ..transformer = transformer;
      addTearDown(() => dio.close(force: true));
      return dio;
    }

    test('a gzip answer is measured decoded, not as sent', () async {
      final spy = _OffIsolateSpy();
      final res = await client(BackgroundJsonTransformer(offIsolate: spy.call))
          .get<dynamic>('${server.base}big');
      expect(
        packed.length,
        lessThan(_sixtyFourKb),
        reason: 'the premise: the answer is small on the wire',
      );
      expect(
        res.headers.value(Headers.contentLengthHeader),
        '${packed.length}',
        reason: 'the Content-Length the client sees is the compressed one',
      );
      expect(spy.calls, [(length: decoded.length, json: true)]);
      expect((res.data as Map<String, dynamic>)['items'], hasLength(9000));
    });

    test('the default decoder returns the same Map as the old one', () async {
      final mine = await client(BackgroundJsonTransformer())
          .get<dynamic>('${server.base}big');
      final v2 = await client(_v2).get<dynamic>('${server.base}big');
      expect(mine.data, isA<Map<String, dynamic>>());
      expect(mine.data, v2.data);
    });
  });
}

/// Stands in for the isolate hop: records each call, then decodes on the spot.
class _OffIsolateSpy {
  final List<({int length, bool json})> calls = [];

  Future<Object?> call(Uint8List bytes, {required bool json}) async {
    calls.add((length: bytes.length, json: json));
    return json ? jsonDecode(utf8.decode(bytes)) : utf8.decode(bytes);
  }
}

ResponseBody _body(
  List<int> bytes, {
  String? type,
  int status = 200,
  Map<String, List<String>> headers = const {},
}) => ResponseBody.fromBytes(
  bytes,
  status,
  headers: {
    if (type != null) 'content-type': [type],
    ...headers,
  },
);

ResponseBody _json(String text) =>
    _body(utf8.encode(text), type: 'application/json');

ResponseBody _text(String text) => _body(utf8.encode(text), type: 'text/plain');

/// A body that arrives in several chunks.
ResponseBody _chunks(List<List<int>> chunks, {String? type}) => ResponseBody(
  Stream.fromIterable(chunks.map(Uint8List.fromList)),
  200,
  headers: {
    if (type != null) 'content-type': [type],
  },
);

RequestOptions _options({
  ResponseType type = ResponseType.json,
  ResponseDecoder? decoder,
  Map<String, dynamic>? extra,
  Duration? transformTimeout,
}) => RequestOptions(
  path: '/',
  responseType: type,
  responseDecoder: decoder,
  extra: extra,
  transformTimeout: transformTimeout,
);

/// About 100 KB of JSON, far past the threshold.
List<int> _bigJson() =>
    utf8.encode(jsonEncode({'items': List.filled(9000, 'abcdefgh')}));

/// About nine megabytes of JSON: parsing it takes tens of milliseconds.
final List<int> _hugeJson = utf8.encode(
  jsonEncode({'items': List.filled(800000, 'abcdefgh')}),
);

/// A JSON document of exactly [length] bytes: one string value.
List<int> _jsonOfLength(int length) =>
    utf8.encode(jsonEncode('a' * (length - 2)));

/// What a transformer gave for a case: a value, or the failure it threw.
class _Outcome {
  const _Outcome(this.value, this.error);

  final Object? value;
  final String? error;
}

Future<_Outcome> _outcome(Transformer transformer, _Case c) async {
  try {
    return _Outcome(
      await transformer.transformResponse(c.options(), c.body()),
      null,
    );
  } catch (e) {
    return _Outcome(null, '${e.runtimeType}: $e');
  }
}

/// One response for the parity group. Both transformers get a fresh body and
/// fresh options each, as a body is read once and a decoder may change it.
class _Case {
  _Case.returns(
    this.name,
    this.body,
    this.expected, {
    RequestOptions Function()? options,
  }) : failure = null,
       options = options ?? _options;

  _Case.fails(
    this.name,
    this.body,
    this.failure, {
    RequestOptions Function()? options,
  }) : expected = null,
       options = options ?? _options;

  final String name;
  final ResponseBody Function() body;
  final RequestOptions Function() options;

  /// What the old transformer gives (a value or a matcher), unless it fails.
  final Object? expected;

  /// How the text of the old transformer's failure starts, if it fails.
  final String? failure;
}

final List<_Case> _parityCases = [
  _Case.returns(
    'a JSON object',
    () => _json('{"a":1,"b":[1,2.5,"x",null,true],"c":{"d":{}}}'),
    isA<Map<String, dynamic>>(),
  ),
  _Case.returns(
    'a JSON array',
    () => _json('[1,"two",{"three":3},[4],null,false]'),
    isA<List<dynamic>>(),
  ),
  _Case.returns(
    'a JSON string',
    () => _json('"just a string"'),
    'just a string',
  ),
  _Case.returns('a JSON null', () => _json('null'), isNull),
  _Case.returns('an empty JSON body', () => _json(''), isNull),
  _Case.returns(
    'an empty JSON body with Content-Length 0',
    () => _body(
      [],
      type: 'application/json',
      headers: {
        'content-length': ['0'],
      },
    ),
    isNull,
  ),
  _Case.returns('an empty text/plain body', () => _text(''), ''),
  _Case.returns(
    'a 204 with no content type',
    () => ResponseBody.fromBytes([], 204),
    '',
  ),
  _Case.returns(
    'JSON labelled text/plain stays a String',
    () => _text('{"a":1}'),
    '{"a":1}',
  ),
  _Case.returns(
    'JSON with no content type stays a String',
    () => _body(utf8.encode('{"a":1}')),
    '{"a":1}',
  ),
  _Case.returns(
    'malformed UTF-8 text',
    () => _body([0x68, 0xff, 0x69, 0xc3], type: 'text/plain'),
    'h\uFFFDi\uFFFD',
  ),
  _Case.fails(
    'malformed UTF-8 in a JSON body',
    () => _body([
      ...utf8.encode('{"a":"'),
      0xff,
      ...utf8.encode('"}'),
    ], type: 'application/json'),
    'FormatException',
  ),
  _Case.fails('malformed JSON', () => _json('{"a":'), 'FormatException'),
  _Case.fails('a blank JSON body', () => _json('  '), 'FormatException'),
  _Case.returns(
    'ResponseType.bytes',
    () => _body([1, 2, 3, 255], type: 'application/json'),
    isA<Uint8List>(),
    options: () => _options(type: ResponseType.bytes),
  ),
  _Case.returns(
    'ResponseType.bytes on an empty body',
    () => _body([], type: 'application/json'),
    isA<Uint8List>(),
    options: () => _options(type: ResponseType.bytes),
  ),
  _Case.returns(
    'ResponseType.plain on a JSON body',
    () => _json('{"a":1}'),
    '{"a":1}',
    options: () => _options(type: ResponseType.plain),
  ),
  _Case.returns(
    'ResponseType.plain on an empty JSON body',
    () => _json(''),
    '',
    options: () => _options(type: ResponseType.plain),
  ),
  _Case.returns(
    'a JSON content type with a charset',
    () => _body(utf8.encode('[1]'), type: 'application/json; charset=utf-8'),
    [1],
  ),
  _Case.returns(
    'a +json content type',
    () => _body(utf8.encode('[1]'), type: 'application/vnd.api+json'),
    [1],
  ),
  _Case.returns(
    'text/json',
    () => _body(utf8.encode('[1]'), type: 'text/json'),
    [1],
  ),
  _Case.returns(
    'a content type in capitals',
    () => _body(utf8.encode('[1]'), type: 'Application/JSON'),
    [1],
  ),
  _Case.returns(
    'a content type that does not parse',
    () => _body(utf8.encode('[1]'), type: 'garbage'),
    '[1]',
  ),
  _Case.returns(
    'newline-delimited JSON stays a String',
    () =>
        _body(utf8.encode('{"a":1}\n{"a":2}\n'), type: 'application/x-ndjson'),
    '{"a":1}\n{"a":2}\n',
  ),
  _Case.returns(
    'JSON with a Content-Length',
    () => _body(
      utf8.encode('{"a":1}'),
      type: 'application/json',
      headers: {
        'content-length': ['7'],
      },
    ),
    {'a': 1},
  ),
  _Case.returns(
    'a byte order mark before JSON',
    () => _body([
      0xef,
      0xbb,
      0xbf,
      ...utf8.encode('{"a":1}'),
    ], type: 'application/json'),
    {'a': 1},
  ),
  _Case.returns(
    'a byte order mark before text',
    () => _body([0xef, 0xbb, 0xbf, ...utf8.encode('abc')], type: 'text/plain'),
    'abc',
  ),
  _Case.returns(
    'a multi-byte character split between chunks',
    () => _chunks([
      [...utf8.encode('{"s":"'), 0xc3],
      [0xa9, ...utf8.encode('"}')],
    ], type: 'application/json'),
    {'s': '\u00e9'},
  ),
  _Case.returns(
    'JSON in several chunks',
    () => _chunks([
      utf8.encode('{"a":'),
      utf8.encode('[1,'),
      utf8.encode('2]}'),
    ], type: 'application/json'),
    {
      'a': [1, 2],
    },
  ),
  // A request's own responseDecoder.
  _Case.returns(
    'a custom decoder on JSON: its text is parsed',
    () => _json('{"a":"x"}'),
    {'A': 'X'},
    options: () => _options(
      decoder: (bytes, options, body) => utf8.decode(bytes).toUpperCase(),
    ),
  ),
  _Case.fails(
    'a custom decoder on JSON whose text is not JSON',
    () => _json('{"a":1}'),
    'FormatException',
    options: () => _options(decoder: (bytes, options, body) => 'not json'),
  ),
  _Case.returns(
    'a custom decoder on text: its text is returned',
    () => _text('hi'),
    'HI',
    options: () => _options(
      decoder: (bytes, options, body) => utf8.decode(bytes).toUpperCase(),
    ),
  ),
  _Case.returns(
    'a custom decoder is asked about an empty body too',
    () => _text(''),
    'empty',
    options: () => _options(
      decoder: (bytes, options, body) => bytes.isEmpty ? 'empty' : 'full',
    ),
  ),
  _Case.returns(
    'a custom decoder that answers null',
    () => _json('{"a":1}'),
    isNull,
    options: () => _options(decoder: (bytes, options, body) => null),
  ),
  _Case.returns(
    'a custom decoder that answers an empty string on JSON',
    () => _json('{"a":1}'),
    '',
    options: () => _options(decoder: (bytes, options, body) => ''),
  ),
  _Case.returns(
    'a custom decoder that answers later',
    () => _json('{"a":1}'),
    {'a': 1},
    options: () =>
        _options(decoder: (bytes, options, body) async => utf8.decode(bytes)),
  ),
  _Case.returns(
    'a custom decoder with ResponseType.plain',
    () => _json('{"a":1}'),
    '{"a":1}!',
    options: () => _options(
      type: ResponseType.plain,
      decoder: (bytes, options, body) => '${utf8.decode(bytes)}!',
    ),
  ),
  _Case.returns(
    'a custom decoder is not asked for ResponseType.bytes',
    () => _json('{"a":1}'),
    isA<Uint8List>(),
    options: () => _options(
      type: ResponseType.bytes,
      decoder: (bytes, options, body) => 'never',
    ),
  ),
  _Case.fails(
    'a custom decoder that throws',
    () => _json('{"a":1}'),
    'StateError',
    options: () =>
        _options(decoder: (bytes, options, body) => throw StateError('boom')),
  ),
  // Bodies past the threshold: the new transformer decodes them in a worker
  // isolate, and dio's own does too. The results must still agree.
  _Case.returns(
    'a large JSON object',
    () => _body(_bigJson(), type: 'application/json'),
    isA<Map<String, dynamic>>(),
  ),
  _Case.returns('a large JSON body in many chunks', () {
    final json = _bigJson();
    return _chunks([
      for (var i = 0; i < json.length; i += 1000)
        json.sublist(i, i + 1000 > json.length ? json.length : i + 1000),
    ], type: 'application/json');
  }, isA<Map<String, dynamic>>()),
  _Case.returns(
    'a large JSON array',
    () => _json(
      jsonEncode(List.generate(20000, (i) => {'id': i, 'ok': i.isEven})),
    ),
    isA<List<dynamic>>(),
  ),
  _Case.returns(
    'a large JSON object whose Content-Length says it is small',
    () => _body(
      _bigJson(),
      type: 'application/json',
      headers: {
        'content-length': ['256'],
      },
    ),
    isA<Map<String, dynamic>>(),
  ),
  _Case.returns(
    'a large text/plain body',
    () => _text('some text, \u00e9 and \u4e2d and \u{1F600}. ' * 6000),
    isA<String>(),
  ),
  _Case.returns(
    'a large text body with malformed UTF-8',
    () => _body([
      ...utf8.encode('text ' * 20000),
      0xff,
      0xc3,
      ...utf8.encode(' more text ' * 2000),
    ], type: 'text/plain'),
    isA<String>(),
  ),
  _Case.returns(
    'a large JSON body read as plain text',
    () => _body(_bigJson(), type: 'application/json'),
    isA<String>(),
    options: () => _options(type: ResponseType.plain),
  ),
  _Case.returns(
    'a large ResponseType.bytes body',
    () => _body(_bigJson(), type: 'application/json'),
    isA<Uint8List>(),
    options: () => _options(type: ResponseType.bytes),
  ),
  _Case.fails(
    'a large JSON body that is cut short',
    () => _body(
      utf8.encode('{"items": ${'1,' * 40000}'),
      type: 'application/json',
    ),
    'FormatException',
  ),
  _Case.fails(
    'a large JSON body with malformed UTF-8',
    () => _body([
      ...utf8.encode('{"items": ["'),
      ...utf8.encode('x' * 70000),
      0xff,
      ...utf8.encode('"]}'),
    ], type: 'application/json'),
    'FormatException',
  ),
  _Case.returns(
    'a large body with a custom decoder',
    () => _body(_bigJson(), type: 'application/json'),
    isA<Map<String, dynamic>>(),
    options: () =>
        _options(decoder: (bytes, options, body) => utf8.decode(bytes)),
  ),
];
