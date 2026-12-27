import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:dio/io.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_net/sky_net.dart';
import 'package:sky_test/sky_test.dart';

/// The error [request] ends in. The request is observed from this call on, so
/// an error that comes before the test awaits it is not left unhandled.
Future<DioException> _failureOf(Future<Response<dynamic>> request) async {
  try {
    await request;
  } on DioException catch (e) {
    return e;
  }
  fail('the request was expected to fail');
}

/// A request to send with the client under test.
typedef _Send = Future<Response<dynamic>> Function(Dio client);

/// A GET with the parts that decide whether two requests are identical.
_Send _get({
  String path = '/t',
  Map<String, Object?>? query,
  Map<String, Object?>? headers,
  bool? followRedirects,
  int? maxRedirects,
}) =>
    (client) => client.get<dynamic>(
      path,
      queryParameters: query,
      options: Options(
        headers: headers,
        followRedirects: followRedirects,
        maxRedirects: maxRedirects,
      ),
    );

/// A GET whose cache policy asks past what was stored before [moment].
_Send _getSince(
  DateTime? moment, {
  Duration ttl = const Duration(hours: 1),
  bool staleIfError = true,
}) =>
    (client) => client.get<dynamic>(
      '/t',
      options: Options(
        extra: {
          SkyNetExtra.cache: HttpCachePolicy(
            ttl: ttl,
            notBefore: moment,
            staleIfError: staleIfError,
          ),
        },
      ),
    );

/// A handler that records what the interceptor did with a request, for a test
/// that calls `onRequest` itself.
class _SpyHandler extends RequestInterceptorHandler {
  final List<RequestOptions> passedOn = [];
  final List<({Response<dynamic> response, bool callFollowing})> resolved = [];
  final List<({DioException error, bool callFollowing})> rejected = [];
  final Completer<void> _used = Completer<void>();

  /// Completes when the handler has been used.
  Future<void> get used => _used.future;

  void _markUsed() {
    if (!_used.isCompleted) {
      _used.complete();
    }
  }

  @override
  void next(RequestOptions requestOptions) {
    passedOn.add(requestOptions);
    _markUsed();
  }

  @override
  void resolve(
    Response<dynamic> response, [
    bool callFollowingResponseInterceptor = false,
  ]) {
    resolved.add((
      response: response,
      callFollowing: callFollowingResponseInterceptor,
    ));
    _markUsed();
  }

  @override
  void reject(
    DioException error, [
    bool callFollowingErrorInterceptor = false,
  ]) {
    rejected.add((error: error, callFollowing: callFollowingErrorInterceptor));
    _markUsed();
  }
}

/// An adapter that answers once, with a redirected response, when told to.
class _RedirectedAdapter implements HttpClientAdapter {
  final Completer<void> release = Completer<void>();
  int calls = 0;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    calls++;
    await release.future;
    return ResponseBody.fromString(
        '{"moved":true}',
        203,
        statusMessage: 'Non-Authoritative',
        isRedirect: true,
        headers: {
          'content-type': ['application/json'],
          'x-site': ['b'],
        },
      )
      ..redirects = [
        RedirectRecord(301, 'GET', Uri.parse('http://moved.test/t')),
      ];
  }

  @override
  void close({bool force = false}) {}
}

/// A client whose every fetch fails with [failure], which is not a
/// [DioException].
class _FailingDio extends Fake implements Dio {
  _FailingDio(this.failure);

  final Object failure;

  @override
  late Transformer transformer = BackgroundJsonTransformer();

  @override
  Future<Response<T>> fetch<T>(RequestOptions requestOptions) =>
      Future<Response<T>>.error(failure);
}

void main() {
  late ScriptedAdapter adapter;
  late CoalescingInterceptor coalescing;
  late Dio dio;

  /// A client over [over] with the interceptor under test first and the
  /// interceptors [behind] it, which [behind] makes for the client.
  ({Dio dio, CoalescingInterceptor coalescing}) buildClient(
    HttpClientAdapter over, {
    List<Interceptor> Function(Dio client)? behind,
    Transformer? transformer,
  }) {
    final client = Dio(BaseOptions(baseUrl: 'http://coalesce.test'))
      ..httpClientAdapter = over
      ..transformer = transformer ?? BackgroundJsonTransformer();
    final interceptor = CoalescingInterceptor(dio: client);
    client.interceptors
      ..add(interceptor)
      ..addAll(behind?.call(client) ?? const []);
    return (dio: client, coalescing: interceptor);
  }

  /// Queues an answer that the adapter holds until the returned gate completes.
  Completer<ScriptedAnswer> hold() {
    final gate = Completer<ScriptedAnswer>();
    adapter.enqueue(ScriptedAnswer.hold(gate));
    return gate;
  }

  setUp(() {
    adapter = ScriptedAdapter();
    final built = buildClient(adapter);
    dio = built.dio;
    coalescing = built.coalescing;
  });

  tearDown(() async {
    await pumpEventQueue();
    expect(coalescing.inFlight, 0, reason: 'no call is left in flight');
  });

  /// How many network calls [first] and [second] make when both are sent at
  /// once.
  Future<int> callsForTwo(_Send first, _Send second) async {
    final gates = [hold(), hold()];
    final a = first(dio), b = second(dio);
    await pumpEventQueue();
    final calls = adapter.calls.length;
    for (final (i, gate) in gates.indexed) {
      gate.complete(ScriptedAnswer.json({'n': i}));
    }
    await (a, b).wait;
    return calls;
  }

  group('sharing a call', () {
    test('two identical GETs share one network call', () async {
      final gate = hold();
      final a = dio.get<dynamic>('/t'), b = dio.get<dynamic>('/t');
      await pumpEventQueue();
      expect(adapter.calls, hasLength(1));
      expect(coalescing.inFlight, 1);
      gate.complete(
        ScriptedAnswer.json({
          'k': [1, 2],
        }),
      );
      final (ra, rb) = await (a, b).wait;
      expect(ra.data, rb.data);
      expect(
        identical(ra.data, rb.data),
        isFalse,
        reason: 'each caller gets its own copy',
      );
      expect(rb.extra[SkyNetExtra.coalesced], isTrue);
    });

    test('every identical request that arrives while the call is in flight '
        'joins it', () async {
      final gate = hold();
      final first = dio.get<dynamic>('/t');
      await pumpEventQueue();
      final later = [for (var i = 0; i < 4; i++) dio.get<dynamic>('/t')];
      await pumpEventQueue();
      expect(adapter.calls, hasLength(1));
      gate.complete(ScriptedAnswer.json({'n': 1}));
      final responses = await Future.wait([first, ...later]);
      expect(responses.map((r) => r.data), everyElement({'n': 1}));
    });

    test('the request that started the call is not marked coalesced, and '
        'every request that joined it is', () async {
      final gate = hold();
      final first = dio.get<dynamic>('/t');
      await pumpEventQueue();
      final second = dio.get<dynamic>('/t'), third = dio.get<dynamic>('/t');
      await pumpEventQueue();
      gate.complete(ScriptedAnswer.json({'n': 1}));
      final (r1, r2, r3) = await (first, second, third).wait;
      expect(r1.extra.containsKey(SkyNetExtra.coalesced), isFalse);
      expect(r2.extra[SkyNetExtra.coalesced], isTrue);
      expect(r3.extra[SkyNetExtra.coalesced], isTrue);
    });

    test('a request nobody joins is not marked coalesced', () async {
      final gate = hold();
      final only = dio.get<dynamic>('/t');
      await pumpEventQueue();
      gate.complete(ScriptedAnswer.json({'n': 1}));
      expect((await only).extra.containsKey(SkyNetExtra.coalesced), isFalse);
    });

    test(
      'a later identical GET after completion goes to the network again',
      () async {
        final first = hold();
        final a = dio.get<dynamic>('/t');
        await pumpEventQueue();
        first.complete(ScriptedAnswer.json({'n': 1}));
        expect((await a).data, {'n': 1});
        expect(coalescing.inFlight, 0);

        final second = hold();
        final b = dio.get<dynamic>('/t');
        await pumpEventQueue();
        expect(adapter.calls, hasLength(2));
        second.complete(ScriptedAnswer.json({'n': 2}));
        final rb = await b;
        expect(rb.data, {'n': 2});
        expect(rb.extra.containsKey(SkyNetExtra.coalesced), isFalse);
        expect(coalescing.inFlight, 0);
      },
    );

    test('the call ends with the network answer, not with the callers\' '
        'decoding: a request that comes during the decoding starts its own '
        'call', () async {
      final decoding = Completer<void>();
      var firstDecode = true;
      final built = buildClient(
        adapter,
        transformer: BackgroundJsonTransformer(
          isolateThreshold: 0,
          offIsolate: (bytes, {required json}) async {
            if (firstDecode) {
              firstDecode = false;
              await decoding.future;
            }
            return jsonDecode(utf8.decode(bytes));
          },
        ),
      );
      final gate = hold();
      final a = built.dio.get<dynamic>('/t');
      await pumpEventQueue();
      gate.complete(ScriptedAnswer.json({'n': 1}));
      await pumpEventQueue();
      expect(built.coalescing.inFlight, 0, reason: 'the network call is over');

      adapter.enqueue(ScriptedAnswer.json({'n': 2}));
      final b = await built.dio.get<dynamic>('/t');
      expect(b.data, {'n': 2});
      expect(adapter.calls, hasLength(2));
      expect(b.extra.containsKey(SkyNetExtra.coalesced), isFalse);

      decoding.complete();
      expect((await a).data, {'n': 1});
    });
  });

  group('every caller gets its own answer', () {
    test('each waiter decodes for its own response type', () async {
      final gate = hold();
      final text = dio.get<String>('/t');
      final map = dio.get<Map<String, dynamic>>('/t');
      final bytes = dio.get<List<int>>(
        '/t',
        options: Options(responseType: ResponseType.bytes),
      );
      await pumpEventQueue();
      expect(adapter.calls, hasLength(1));
      gate.complete(
        ScriptedAnswer.json({
          'k': [1, 2],
        }),
      );
      expect((await text).data, '{"k":[1,2]}');
      expect((await map).data, {
        'k': [1, 2],
      });
      expect(utf8.decode((await bytes).data!), '{"k":[1,2]}');
    });

    test('a ResponseType.bytes waiter gets bytes of its own, never the '
        'shared list', () async {
      final gate = hold();
      Future<Response<List<int>>> getBytes() => dio.get<List<int>>(
        '/t',
        options: Options(responseType: ResponseType.bytes),
      );
      final a = getBytes(), b = getBytes();
      final text = dio.get<String>('/t');
      await pumpEventQueue();
      gate.complete(ScriptedAnswer.bytes(utf8.encode('hello')));
      final (ra, rb, rt) = await (a, b, text).wait;
      expect(ra.data, utf8.encode('hello'));
      expect(identical(ra.data, rb.data), isFalse);
      ra.data![0] = 0;
      expect(
        rb.data,
        utf8.encode('hello'),
        reason: 'changing one caller\'s bytes does not reach another',
      );
      expect(rt.data, 'hello');
    });

    test('waiters get decoded values of their own', () async {
      final gate = hold();
      final a = dio.get<dynamic>('/t'), b = dio.get<dynamic>('/t');
      await pumpEventQueue();
      gate.complete(
        ScriptedAnswer.json({
          'k': [1, 2],
          'deep': {'x': 1},
        }),
      );
      final (ra, rb) = await (a, b).wait;
      final mine = ra.data as Map<String, dynamic>;
      final yours = rb.data as Map<String, dynamic>;
      (mine['k'] as List<dynamic>).add(3);
      (mine['deep'] as Map<String, dynamic>)['x'] = 2;
      mine['new'] = true;
      expect(yours, {
        'k': [1, 2],
        'deep': {'x': 1},
      });
    });

    test('headers and extra are the waiter\'s own', () async {
      final gate = hold();
      final a = dio.get<dynamic>('/t'), b = dio.get<dynamic>('/t');
      await pumpEventQueue();
      gate.complete(
        ScriptedAnswer.json(
          {'ok': true},
          headers: {
            'x-seen': ['a'],
          },
        ),
      );
      final (ra, rb) = await (a, b).wait;
      expect(identical(ra.headers, rb.headers), isFalse);
      ra.headers['x-seen']!.add('b');
      ra.headers.set('x-added', 'yes');
      ra.extra['mine'] = true;
      expect(rb.headers['x-seen'], ['a']);
      expect(rb.headers['x-added'], isNull);
      expect(rb.extra.containsKey('mine'), isFalse);
    });

    test('the response keeps the answer\'s status, message, headers and '
        'redirects', () async {
      final redirected = _RedirectedAdapter();
      final built = buildClient(redirected);
      final a = built.dio.get<dynamic>('/t'), b = built.dio.get<dynamic>('/t');
      await pumpEventQueue();
      redirected.release.complete();
      final (ra, rb) = await (a, b).wait;
      expect(redirected.calls, 1);
      for (final r in [ra, rb]) {
        expect(r.statusCode, 203);
        expect(r.statusMessage, 'Non-Authoritative');
        expect(r.isRedirect, isTrue);
        expect(r.headers.value('x-site'), 'b');
        expect(r.realUri, Uri.parse('http://moved.test/t'));
        expect(r.data, {'moved': true});
        expect(r.requestOptions.uri, Uri.parse('http://coalesce.test/t'));
      }
      expect(identical(ra.redirects, rb.redirects), isFalse);
    });

    test('headers follow the waiter\'s own preserveHeaderCase', () async {
      final gate = hold();
      final a = dio.get<dynamic>(
        '/t',
        options: Options(preserveHeaderCase: true),
      );
      final b = dio.get<dynamic>('/t');
      await pumpEventQueue();
      gate.complete(ScriptedAnswer.json({'ok': true}));
      final (ra, rb) = await (a, b).wait;
      expect(ra.headers.preserveHeaderCase, isTrue);
      expect(rb.headers.preserveHeaderCase, isFalse);
    });

    test('a waiter\'s decoder is handed the answer\'s status, headers and '
        'redirects', () async {
      final redirected = _RedirectedAdapter();
      final built = buildClient(redirected);
      late ResponseBody handed;
      final a = built.dio.get<dynamic>('/t');
      final b = built.dio.get<String>(
        '/t',
        options: Options(
          responseDecoder: (bytes, options, body) {
            handed = body;
            return utf8.decode(bytes);
          },
        ),
      );
      await pumpEventQueue();
      redirected.release.complete();
      await (a, b).wait;
      expect(handed.statusCode, 203);
      expect(handed.statusMessage, 'Non-Authoritative');
      expect(handed.isRedirect, isTrue);
      expect(handed.headers['x-site'], ['b']);
      expect(handed.redirects?.map((r) => r.location), [
        Uri.parse('http://moved.test/t'),
      ]);
      expect(handed.extra[SkyNetExtra.coalesced], isTrue);
    });

    test('each response belongs to its own request', () async {
      final gate = hold();
      final a = dio.get<dynamic>('/t', options: Options(extra: {'who': 'a'}));
      final b = dio.get<dynamic>('/t', options: Options(extra: {'who': 'b'}));
      await pumpEventQueue();
      gate.complete(ScriptedAnswer.json({'ok': true}));
      final (ra, rb) = await (a, b).wait;
      expect(ra.requestOptions.extra['who'], 'a');
      expect(rb.requestOptions.extra['who'], 'b');
      expect(
        ra.requestOptions.extra.containsKey(SkyNetExtra.internal),
        isFalse,
      );
    });

    test('a waiter\'s own responseDecoder decodes its copy, and the shared '
        'call does not run it', () async {
      final gate = hold();
      var decoderCalls = 0;
      final custom = dio.get<String>(
        '/t',
        options: Options(
          responseDecoder: (bytes, options, body) {
            decoderCalls++;
            return 'decoded:${utf8.decode(bytes)}';
          },
        ),
      );
      final plain = dio.get<String>('/t');
      await pumpEventQueue();
      gate.complete(ScriptedAnswer.json({'k': 1}));
      expect((await custom).data, 'decoded:{"k":1}');
      expect((await plain).data, '{"k":1}');
      expect(decoderCalls, 1);
    });

    test('a body that cannot be decoded fails only the waiter that decodes it '
        'as JSON', () async {
      final gate = hold();
      final asJson = _failureOf(
        dio.get<dynamic>('/t', options: Options(extra: {'who': 'json'})),
      );
      final asText = dio.get<String>('/t');
      await pumpEventQueue();
      gate.complete(
        ScriptedAnswer.bytes(
          utf8.encode('{broken'),
          headers: {
            'content-type': ['application/json'],
          },
        ),
      );
      final failure = await asJson;
      expect(failure.type, DioExceptionType.unknown);
      expect(failure.error, isA<FormatException>());
      expect(failure.requestOptions.extra['who'], 'json');
      expect((await asText).data, '{broken');
    });

    test('an empty answer without a content type stays \'\' for every waiter, '
        'and one labelled JSON stays null', () async {
      final unlabelled = hold();
      final a = dio.get<dynamic>('/t'), b = dio.get<dynamic>('/t');
      final c = dio.get<void>('/t');
      await pumpEventQueue();
      unlabelled.complete(ScriptedAnswer.bytes(const [], status: 204));
      final (ra, rb, _) = await (a, b, c).wait;
      expect(ra.data, '');
      expect(rb.data, '');

      final labelled = hold();
      final d = dio.get<dynamic>('/t'), e = dio.get<dynamic>('/t');
      await pumpEventQueue();
      labelled.complete(
        ScriptedAnswer.bytes(
          const [],
          headers: {
            'content-type': ['application/json'],
          },
        ),
      );
      final (rd, re) = await (d, e).wait;
      expect(rd.data, isNull);
      expect(re.data, isNull);
    });
  });

  group('which requests are shared', () {
    final sharedCases = <String, (_Send, _Send)>{
      'the same address and headers': (_get(), _get()),
      'headers in another order, with names in another case': (
        _get(headers: {'Accept': 'application/json', 'X-Token': 'a'}),
        _get(headers: {'x-token': 'a', 'accept': 'application/json'}),
      ),
      'a relative path and the same address spelled out': (
        _get(),
        _get(path: 'http://coalesce.test/t'),
      ),
      'options that are not part of the key': (
        (client) => client.get<dynamic>(
          '/t',
          options: Options(
            receiveTimeout: const Duration(seconds: 3),
            validateStatus: (status) => status == 200,
            extra: {'one': 1},
          ),
        ),
        (client) => client.get<dynamic>(
          '/t',
          options: Options(
            receiveTimeout: const Duration(seconds: 9),
            extra: {'two': 2},
          ),
        ),
      ),
      'the same moment, in two policies that differ otherwise': (
        _getSince(DateTime.utc(2026, 12, 21, 12)),
        _getSince(
          DateTime.utc(2026, 12, 21, 12).toLocal(),
          ttl: const Duration(hours: 3),
        ),
      ),
      'a policy without a moment and no policy': (_getSince(null), _get()),
    };
    for (final MapEntry(:key, :value) in sharedCases.entries) {
      test('$key: one call', () async {
        expect(await callsForTwo(value.$1, value.$2), 1);
      });
    }

    final separateCases = <String, (_Send, _Send)>{
      'a different path': (_get(), _get(path: '/other')),
      'a different query': (_get(query: {'page': 1}), _get(query: {'page': 2})),
      'a different Authorization header': (
        _get(headers: {'Authorization': 'Bearer a'}),
        _get(headers: {'Authorization': 'Bearer b'}),
      ),
      'a header value in another case': (
        _get(headers: {'X-Token': 'abc'}),
        _get(headers: {'X-Token': 'ABC'}),
      ),
      'a header only one of them has': (
        _get(headers: {'X-Token': 'abc'}),
        _get(),
      ),
      'a different followRedirects': (
        _get(followRedirects: false),
        _get(followRedirects: true),
      ),
      'a different maxRedirects': (
        _get(maxRedirects: 2),
        _get(maxRedirects: 5),
      ),
      'a moment to ask past that only one of them has': (
        _getSince(null),
        _getSince(DateTime.utc(2026, 12, 21, 12)),
      ),
      'a later moment to ask past': (
        _getSince(DateTime.utc(2026, 12, 21, 12)),
        _getSince(DateTime.utc(2026, 12, 21, 12, 5)),
      ),
      'an old copy for a failure that only one of them takes': (
        _getSince(null),
        _getSince(null, staleIfError: false),
      ),
      'a POST': (
        (client) => client.post<dynamic>('/t'),
        (client) => client.post<dynamic>('/t'),
      ),
      'a PUT': (
        (client) => client.put<dynamic>('/t'),
        (client) => client.put<dynamic>('/t'),
      ),
      'a HEAD': (
        (client) => client.head<dynamic>('/t'),
        (client) => client.head<dynamic>('/t'),
      ),
      'a GET with a body': (
        (client) => client.get<dynamic>('/t', data: {'q': 1}),
        (client) => client.get<dynamic>('/t', data: {'q': 1}),
      ),
      'a stream': (
        (client) => client.get<ResponseBody>(
          '/t',
          options: Options(responseType: ResponseType.stream),
        ),
        (client) => client.get<ResponseBody>(
          '/t',
          options: Options(responseType: ResponseType.stream),
        ),
      ),
      'an onReceiveProgress': (
        (client) => client.get<dynamic>('/t', onReceiveProgress: (_, _) {}),
        (client) => client.get<dynamic>('/t', onReceiveProgress: (_, _) {}),
      ),
      'noCoalesce': (
        (client) => client.get<dynamic>(
          '/t',
          options: Options(extra: {SkyNetExtra.noCoalesce: true}),
        ),
        (client) => client.get<dynamic>(
          '/t',
          options: Options(extra: {SkyNetExtra.noCoalesce: true}),
        ),
      ),
      'noCoalesce on one of the two': (
        _get(),
        (client) => client.get<dynamic>(
          '/t',
          options: Options(extra: {SkyNetExtra.noCoalesce: true}),
        ),
      ),
      'the internal mark': (
        (client) => client.get<dynamic>(
          '/t',
          options: Options(extra: {SkyNetExtra.internal: true}),
        ),
        (client) => client.get<dynamic>(
          '/t',
          options: Options(extra: {SkyNetExtra.internal: true}),
        ),
      ),
    };
    for (final MapEntry(:key, :value) in separateCases.entries) {
      test('$key: a call each', () async {
        expect(await callsForTwo(value.$1, value.$2), 2);
      });
    }

    test(
      'noCoalesce keeps only that request out: others still share',
      () async {
        final gates = [hold(), hold()];
        final a = dio.get<dynamic>('/t');
        final marked = dio.get<dynamic>(
          '/t',
          options: Options(extra: {SkyNetExtra.noCoalesce: true}),
        );
        final c = dio.get<dynamic>('/t');
        await pumpEventQueue();
        expect(adapter.calls, hasLength(2));
        for (final gate in gates) {
          gate.complete(ScriptedAnswer.json({'ok': true}));
        }
        final (_, rm, rc) = await (a, marked, c).wait;
        expect(rm.extra.containsKey(SkyNetExtra.coalesced), isFalse);
        expect(rc.extra[SkyNetExtra.coalesced], isTrue);
      },
    );
  });

  group('status checks', () {
    test('each waiter applies its own validateStatus to a 404', () async {
      final gate = hold();
      final strict = _failureOf(dio.get<dynamic>('/t'));
      final lenient = dio.get<dynamic>(
        '/t',
        options: Options(validateStatus: (status) => status == 404),
      );
      await pumpEventQueue();
      expect(adapter.calls, hasLength(1));
      gate.complete(ScriptedAnswer.json({'gone': true}, status: 404));
      final failure = await strict;
      expect(failure.type, DioExceptionType.badResponse);
      expect(failure.response?.statusCode, 404);
      expect(failure.response?.data, {'gone': true});
      final response = await lenient;
      expect(response.statusCode, 404);
      expect(response.data, {'gone': true});
    });

    test('and the same when the lenient request is the one that started the '
        'call', () async {
      final gate = hold();
      final lenient = dio.get<dynamic>(
        '/t',
        options: Options(validateStatus: (status) => status == 404),
      );
      final strict = _failureOf(dio.get<dynamic>('/t'));
      await pumpEventQueue();
      expect(adapter.calls, hasLength(1));
      gate.complete(ScriptedAnswer.json({'gone': true}, status: 404));
      final failure = await strict;
      expect(failure.type, DioExceptionType.badResponse);
      expect(failure.response?.data, {'gone': true});
      expect((await lenient).data, {'gone': true});
    });

    test('a status nobody accepts fails every waiter with a response of its '
        'own', () async {
      final gate = hold();
      final a = _failureOf(
        dio.get<dynamic>('/t', options: Options(extra: {'who': 'a'})),
      );
      final b = _failureOf(
        dio.get<dynamic>('/t', options: Options(extra: {'who': 'b'})),
      );
      await pumpEventQueue();
      gate.complete(ScriptedAnswer.json({'busy': true}, status: 500));
      final (ea, eb) = await (a, b).wait;
      for (final e in [ea, eb]) {
        expect(e.type, DioExceptionType.badResponse);
        expect(e.response?.statusCode, 500);
        expect(e.response?.data, {'busy': true});
        expect(e.response?.requestOptions, same(e.requestOptions));
      }
      expect(ea.requestOptions.extra['who'], 'a');
      expect(eb.requestOptions.extra['who'], 'b');
      expect(identical(ea.response, eb.response), isFalse);
      expect(identical(ea.response?.data, eb.response?.data), isFalse);
    });

    test('a waiter that does not want the body of a refused status does not '
        'get it', () async {
      final gate = hold();
      final wants = _failureOf(dio.get<dynamic>('/t'));
      final declines = _failureOf(
        dio.get<dynamic>(
          '/t',
          options: Options(receiveDataWhenStatusError: false),
        ),
      );
      await pumpEventQueue();
      gate.complete(ScriptedAnswer.json({'gone': true}, status: 404));
      final (ew, ed) = await (wants, declines).wait;
      expect(ew.response?.data, {'gone': true});
      expect(ed.response?.data, isNull);
      expect(ed.response?.statusCode, 404);
    });

    test('a waiter that wants the body of a refused status gets it even when '
        'the request that started the call did not ask for it', () async {
      final gate = hold();
      final declines = _failureOf(
        dio.get<dynamic>(
          '/t',
          options: Options(receiveDataWhenStatusError: false),
        ),
      );
      final lenient = dio.get<dynamic>(
        '/t',
        options: Options(validateStatus: (status) => status == 404),
      );
      await pumpEventQueue();
      gate.complete(ScriptedAnswer.json({'gone': true}, status: 404));
      expect((await declines).response?.data, isNull);
      expect((await lenient).data, {'gone': true});
    });

    test('a bad response made by an interceptor behind it is judged by each '
        'waiter too', () async {
      final built = buildClient(
        adapter,
        behind: (_) => [
          InterceptorsWrapper(
            onRequest: (options, handler) => handler.reject(
              DioException.badResponse(
                statusCode: 418,
                requestOptions: options,
                response: Response<dynamic>(
                  requestOptions: options,
                  statusCode: 418,
                  data: Uint8List.fromList(utf8.encode('{"tea":true}')),
                  headers: Headers.fromMap({
                    'content-type': ['application/json'],
                  }),
                ),
              ),
            ),
          ),
        ],
      );
      final strict = _failureOf(built.dio.get<dynamic>('/t'));
      final lenient = built.dio.get<dynamic>(
        '/t',
        options: Options(validateStatus: (status) => status == 418),
      );
      final failure = await strict;
      expect(failure.type, DioExceptionType.badResponse);
      expect(failure.response?.data, {'tea': true});
      expect((await lenient).data, {'tea': true});
      expect(adapter.calls, isEmpty);
    });
  });

  group('failures', () {
    test('an error reaches every waiter with its own requestOptions', () async {
      final gate = hold();
      final a = _failureOf(
        dio.get<dynamic>('/t', options: Options(extra: {'who': 'a'})),
      );
      final b = _failureOf(
        dio.get<dynamic>('/t', options: Options(extra: {'who': 'b'})),
      );
      await pumpEventQueue();
      gate.complete(ScriptedAnswer.error(DioExceptionType.connectionError));
      final (ea, eb) = await (a, b).wait;
      expect(ea.type, DioExceptionType.connectionError);
      expect(eb.type, DioExceptionType.connectionError);
      expect(ea.requestOptions, isNot(same(eb.requestOptions)));
      expect(ea.requestOptions.extra['who'], 'a');
      expect(eb.requestOptions.extra['who'], 'b');
      expect(
        ea.requestOptions.extra.containsKey(SkyNetExtra.internal),
        isFalse,
      );
      expect(ea.message, 'Scripted connectionError.');
      expect(ea.response, isNull);
      expect(
        ea.stackTrace,
        isNot(same(eb.stackTrace)),
        reason: 'each leads to the code that sent its own request',
      );
    });

    for (final type in [
      DioExceptionType.connectionTimeout,
      DioExceptionType.receiveTimeout,
      DioExceptionType.badCertificate,
      DioExceptionType.unknown,
    ]) {
      test('a ${type.name} error reaches every waiter', () async {
        final gate = hold();
        final a = _failureOf(dio.get<dynamic>('/t'));
        final b = _failureOf(dio.get<dynamic>('/t'));
        await pumpEventQueue();
        gate.complete(ScriptedAnswer.error(type));
        final (ea, eb) = await (a, b).wait;
        expect(ea.type, type);
        expect(eb.type, type);
      });
    }

    test(
      'a failure that is not a DioException still answers the waiter',
      () async {
        final interceptor = CoalescingInterceptor(
          dio: _FailingDio(StateError('boom')),
        );
        final options = RequestOptions(
          path: '/t',
          baseUrl: 'http://coalesce.test',
        );
        final spy = _SpyHandler();
        interceptor.onRequest(options, spy);
        await spy.used;
        final error = spy.rejected.single.error;
        expect(error.type, DioExceptionType.unknown);
        expect(error.error, isA<StateError>());
        expect(error.requestOptions, same(options));
        expect(interceptor.inFlight, 0);
      },
    );

    test('an error that is not a bad response is no answer, even with a '
        'response attached', () async {
      final built = buildClient(
        adapter,
        behind: (_) => [
          InterceptorsWrapper(
            onRequest: (options, handler) => handler.reject(
              DioException(
                requestOptions: options,
                type: DioExceptionType.unknown,
                error: 'odd',
                response: Response<dynamic>(
                  requestOptions: options,
                  statusCode: 200,
                  data: Uint8List.fromList(utf8.encode('{"fine":true}')),
                ),
              ),
            ),
          ),
        ],
      );
      final failure = await _failureOf(built.dio.get<dynamic>('/t'));
      expect(failure.type, DioExceptionType.unknown);
      expect(failure.error, 'odd');
      expect(failure.response, isNull);
    });

    test(
      'a shared answer that is not bytes fails the waiters, not the app',
      () async {
        final built = buildClient(
          adapter,
          behind: (_) => [
            InterceptorsWrapper(
              onRequest: (options, handler) => handler.resolve(
                Response<dynamic>(
                  requestOptions: options,
                  statusCode: 200,
                  data: 'already text',
                ),
              ),
            ),
          ],
        );
        final a = _failureOf(built.dio.get<dynamic>('/t'));
        final b = _failureOf(built.dio.get<dynamic>('/t'));
        final (ea, eb) = await (a, b).wait;
        expect(ea.type, DioExceptionType.unknown);
        expect(ea.error, isA<StateError>());
        expect(eb.type, DioExceptionType.unknown);
      },
    );

    test('a shared answer with no data is an empty body, and a plain list of '
        'ints is bytes', () async {
      final built = buildClient(
        adapter,
        behind: (_) => [
          InterceptorsWrapper(
            onRequest: (options, handler) => handler.resolve(
              Response<dynamic>(
                requestOptions: options,
                statusCode: 200,
                data: options.path == '/none' ? null : <int>[123, 125],
                headers: Headers.fromMap({
                  'content-type': ['application/json'],
                }),
              ),
            ),
          ),
        ],
      );
      expect((await built.dio.get<dynamic>('/none')).data, isNull);
      expect((await built.dio.get<dynamic>('/ints')).data, <String, dynamic>{});
    });
  });

  group('cancelling', () {
    test('one waiter cancelling leaves the other running', () async {
      final gate = hold();
      final t = CancelToken();
      final a = dio.get<dynamic>('/t', cancelToken: t),
          b = dio.get<dynamic>('/t');
      await pumpEventQueue();
      t.cancel();
      gate.complete(ScriptedAnswer.json({'ok': true}));
      await expectLater(
        a,
        throwsA(
          isA<DioException>().having(
            (e) => e.type,
            'type',
            DioExceptionType.cancel,
          ),
        ),
      );
      expect((await b).data, {'ok': true});
      expect(adapter.cancels, 0);
    });

    test('the request that started the call can cancel without stopping the '
        'ones that joined it', () async {
      final gate = hold();
      final first = CancelToken();
      final a = _failureOf(dio.get<dynamic>('/t', cancelToken: first));
      await pumpEventQueue();
      final b = dio.get<dynamic>('/t');
      await pumpEventQueue();
      first.cancel();
      await pumpEventQueue();
      expect(coalescing.inFlight, 1);
      gate.complete(ScriptedAnswer.json({'ok': true}));
      expect((await a).type, DioExceptionType.cancel);
      expect((await b).data, {'ok': true});
      expect(adapter.cancels, 0);
    });

    test('when every waiter cancels, the network call is cancelled', () async {
      hold();
      final t1 = CancelToken(), t2 = CancelToken();
      final a = _failureOf(dio.get<dynamic>('/t', cancelToken: t1));
      final b = _failureOf(dio.get<dynamic>('/t', cancelToken: t2));
      await pumpEventQueue();
      t1.cancel();
      await pumpEventQueue();
      expect(adapter.cancels, 0, reason: 'one waiter is still waiting');
      expect(coalescing.inFlight, 1);
      t2.cancel();
      final (ea, eb) = await (a, b).wait;
      await pumpEventQueue();
      expect(ea.type, DioExceptionType.cancel);
      expect(eb.type, DioExceptionType.cancel);
      expect(adapter.cancels, 1);
      expect(coalescing.inFlight, 0);
    });

    test('the call that every waiter cancelled fails with a cancel error that '
        'names its request', () async {
      final errors = <DioException>[];
      final built = buildClient(
        adapter,
        behind: (_) => [
          InterceptorsWrapper(
            onError: (error, handler) {
              errors.add(error);
              handler.next(error);
            },
          ),
        ],
      );
      hold();
      final t = CancelToken();
      final a = _failureOf(built.dio.get<dynamic>('/t', cancelToken: t));
      await pumpEventQueue();
      t.cancel();
      await a;
      await pumpEventQueue();
      final shared = errors.where(
        (e) => e.requestOptions.extra[SkyNetExtra.internal] == true,
      );
      expect(shared, hasLength(1));
      expect(shared.single.type, DioExceptionType.cancel);
      expect(
        shared.single.requestOptions.uri,
        Uri.parse('http://coalesce.test/t'),
      );
    });

    test('a waiter that cancels while its copy decodes fails at once, and the '
        'finished call is left alone', () async {
      final decoding = Completer<void>();
      final built = buildClient(
        adapter,
        transformer: BackgroundJsonTransformer(
          isolateThreshold: 0,
          offIsolate: (bytes, {required json}) async {
            await decoding.future;
            return jsonDecode(utf8.decode(bytes));
          },
        ),
      );
      final gate = hold();
      final t = CancelToken();
      final a = _failureOf(built.dio.get<dynamic>('/t', cancelToken: t));
      final b = built.dio.get<dynamic>('/t');
      await pumpEventQueue();
      gate.complete(ScriptedAnswer.json({'n': 1}));
      await pumpEventQueue();
      expect(built.coalescing.inFlight, 0, reason: 'the network call is over');
      t.cancel();
      expect((await a).type, DioExceptionType.cancel);
      expect(adapter.calls.single.cancelToken!.isCancelled, isFalse);
      decoding.complete();
      expect((await b).data, {'n': 1});
      await pumpEventQueue();
    });

    test('the only waiter cancelling while its copy decodes leaves the '
        'finished call alone', () async {
      final decoding = Completer<void>();
      final built = buildClient(
        adapter,
        transformer: BackgroundJsonTransformer(
          isolateThreshold: 0,
          offIsolate: (bytes, {required json}) async {
            await decoding.future;
            return jsonDecode(utf8.decode(bytes));
          },
        ),
      );
      final gate = hold();
      final t = CancelToken();
      final a = _failureOf(built.dio.get<dynamic>('/t', cancelToken: t));
      await pumpEventQueue();
      gate.complete(ScriptedAnswer.json({'n': 1}));
      await pumpEventQueue();
      t.cancel();
      expect((await a).type, DioExceptionType.cancel);
      expect(adapter.calls.single.cancelToken!.isCancelled, isFalse);
      expect(built.coalescing.inFlight, 0);
      decoding.complete();
      await pumpEventQueue();
    });

    test('a request without a token keeps the call alive however many others '
        'cancel', () async {
      final gate = hold();
      final t1 = CancelToken(), t2 = CancelToken();
      final a = _failureOf(dio.get<dynamic>('/t', cancelToken: t1));
      final b = _failureOf(dio.get<dynamic>('/t', cancelToken: t2));
      final c = dio.get<dynamic>('/t');
      await pumpEventQueue();
      t1.cancel();
      t2.cancel();
      await (a, b).wait;
      await pumpEventQueue();
      expect(adapter.cancels, 0);
      gate.complete(ScriptedAnswer.json({'ok': true}));
      expect((await c).data, {'ok': true});
    });

    test(
      'one token shared by two waiters cancels both, and the call',
      () async {
        hold();
        final t = CancelToken();
        final a = _failureOf(dio.get<dynamic>('/t', cancelToken: t));
        final b = _failureOf(dio.get<dynamic>('/t', cancelToken: t));
        await pumpEventQueue();
        t.cancel();
        final (ea, eb) = await (a, b).wait;
        await pumpEventQueue();
        expect(ea.type, DioExceptionType.cancel);
        expect(eb.type, DioExceptionType.cancel);
        expect(adapter.cancels, 1);
      },
    );

    test('cancelling after the answer changes nothing', () async {
      final gate = hold();
      final t = CancelToken();
      final a = dio.get<dynamic>('/t', cancelToken: t),
          b = dio.get<dynamic>('/t');
      await pumpEventQueue();
      gate.complete(ScriptedAnswer.json({'ok': true}));
      final (ra, rb) = await (a, b).wait;
      t.cancel();
      await pumpEventQueue();
      expect(ra.data, {'ok': true});
      expect(rb.data, {'ok': true});
      expect(adapter.cancels, 0);
      expect(coalescing.inFlight, 0);
    });

    test(
      'the shared call carries a token of its own, not any waiter\'s',
      () async {
        final gate = hold();
        final t = CancelToken();
        final a = dio.get<dynamic>('/t', cancelToken: t),
            b = dio.get<dynamic>('/t');
        await pumpEventQueue();
        final shared = adapter.calls.single.cancelToken;
        expect(shared, isNotNull);
        expect(shared, isNot(same(t)));
        gate.complete(ScriptedAnswer.json({'ok': true}));
        await (a, b).wait;
      },
    );

    test('a request that comes after every waiter cancelled starts its own '
        'call', () async {
      hold();
      final t = CancelToken();
      final a = _failureOf(dio.get<dynamic>('/t', cancelToken: t));
      await pumpEventQueue();
      t.cancel();
      await a;
      expect(coalescing.inFlight, 0);

      final second = hold();
      final b = dio.get<dynamic>('/t');
      await pumpEventQueue();
      expect(adapter.calls, hasLength(2));
      second.complete(ScriptedAnswer.json({'ok': true}));
      final rb = await b;
      expect(rb.data, {'ok': true});
      expect(rb.extra.containsKey(SkyNetExtra.coalesced), isFalse);
    });

    test('a cancelled call that is slow to wind down does not take the next '
        'call with it', () async {
      final windDown = Completer<void>();
      final built = buildClient(
        adapter,
        behind: (_) => [
          InterceptorsWrapper(
            onError: (error, handler) async {
              await windDown.future;
              handler.next(error);
            },
          ),
        ],
      );
      hold();
      final t = CancelToken();
      // Dio runs the slow error handler on the cancelled request's own error
      // too, so `a` is awaited only once the handler is let go.
      final a = _failureOf(built.dio.get<dynamic>('/t', cancelToken: t));
      await pumpEventQueue();
      t.cancel();
      await pumpEventQueue();
      expect(built.coalescing.inFlight, 0, reason: 'dropped at once');

      final second = hold();
      final b = built.dio.get<dynamic>('/t');
      final c = built.dio.get<dynamic>('/t');
      await pumpEventQueue();
      expect(adapter.calls, hasLength(2));
      expect(built.coalescing.inFlight, 1);

      windDown.complete();
      await pumpEventQueue();
      expect(
        built.coalescing.inFlight,
        1,
        reason: 'the old call ending must not remove the new one',
      );
      final d = built.dio.get<dynamic>('/t');
      await pumpEventQueue();
      expect(adapter.calls, hasLength(2), reason: 'd joins the new call');

      second.complete(ScriptedAnswer.json({'ok': true}));
      final responses = await Future.wait([b, c, d]);
      expect(responses.map((r) => r.data), everyElement({'ok': true}));
      expect((await a).type, DioExceptionType.cancel);
    });
  });

  group('the rest of the chain', () {
    test('the shared call is the first caller\'s request, sent as bytes under '
        'a token of its own', () async {
      final gate = hold();
      final a = dio.get<dynamic>(
        '/t',
        queryParameters: {'q': 1},
        options: Options(
          headers: {'X-Who': 'first'},
          extra: {'who': 'first'},
          receiveTimeout: const Duration(seconds: 7),
        ),
      );
      final b = dio.get<dynamic>(
        '/t',
        queryParameters: {'q': 1},
        options: Options(headers: {'x-who': 'first'}, extra: {'who': 'second'}),
      );
      await pumpEventQueue();
      final sent = adapter.calls.single;
      expect(sent.method, 'GET');
      expect(sent.uri, Uri.parse('http://coalesce.test/t?q=1'));
      expect(sent.headers['x-who'], 'first');
      expect(sent.responseType, ResponseType.bytes);
      expect(sent.extra['who'], 'first');
      expect(sent.extra[SkyNetExtra.internal], isTrue);
      expect(sent.receiveTimeout, const Duration(seconds: 7));
      gate.complete(ScriptedAnswer.json({'ok': true}));
      await (a, b).wait;
    });

    test('the interceptors behind it see the shared call once, and the '
        'waiters\' answers skip them', () async {
      var requests = 0, responses = 0;
      final built = buildClient(
        adapter,
        behind: (_) => [
          InterceptorsWrapper(
            onRequest: (options, handler) {
              requests++;
              handler.next(options);
            },
            onResponse: (response, handler) {
              responses++;
              handler.next(response);
            },
          ),
        ],
      );
      final gate = hold();
      final a = built.dio.get<dynamic>('/t'), b = built.dio.get<dynamic>('/t');
      await pumpEventQueue();
      gate.complete(ScriptedAnswer.json({'ok': true}));
      final (ra, rb) = await (a, b).wait;
      expect(ra.data, {'ok': true});
      expect(rb.data, {'ok': true});
      expect(requests, 1);
      expect(responses, 1);
    });

    test('the shared call judges a status as the first caller does, so an '
        'interceptor behind it sees a refused status as an error', () async {
      DioException? seen;
      final built = buildClient(
        adapter,
        behind: (_) => [
          InterceptorsWrapper(
            onError: (error, handler) {
              seen = error;
              handler.next(error);
            },
          ),
        ],
      );
      final gate = hold();
      final strict = _failureOf(built.dio.get<dynamic>('/t'));
      final lenient = built.dio.get<dynamic>(
        '/t',
        options: Options(validateStatus: (_) => true),
      );
      await pumpEventQueue();
      gate.complete(ScriptedAnswer.json({'busy': true}, status: 503));
      await strict;
      expect(seen?.type, DioExceptionType.badResponse);
      expect(seen?.response?.statusCode, 503);
      expect((await lenient).statusCode, 503);
    });

    test('a 304 that an interceptor behind it settles in onError reaches every '
        'waiter as that interceptor answered', () async {
      final built = buildClient(
        adapter,
        behind: (_) => [
          InterceptorsWrapper(
            onError: (error, handler) {
              if (error.response?.statusCode != 304) {
                handler.next(error);
                return;
              }
              handler.resolve(
                Response<dynamic>(
                  requestOptions: error.requestOptions,
                  statusCode: 200,
                  data: Uint8List.fromList(utf8.encode('{"cached":true}')),
                  headers: Headers.fromMap({
                    'content-type': ['application/json'],
                  }),
                  extra: {SkyNetExtra.cacheResult: 'revalidated'},
                ),
              );
            },
          ),
        ],
      );
      final gate = hold();
      final a = built.dio.get<dynamic>('/t'), b = built.dio.get<dynamic>('/t');
      await pumpEventQueue();
      gate.complete(ScriptedAnswer.bytes(const [], status: 304));
      final (ra, rb) = await (a, b).wait;
      expect(ra.data, {'cached': true});
      expect(rb.data, {'cached': true});
      expect(ra.extra[SkyNetExtra.cacheResult], 'revalidated');
      expect(rb.extra[SkyNetExtra.cacheResult], 'revalidated');
      expect(identical(ra.data, rb.data), isFalse);
    });

    group('with the retry interceptor behind it', () {
      const quick = RetryPolicy(
        baseDelay: Duration(milliseconds: 1),
        jitter: 0,
      );

      ({Dio dio, CoalescingInterceptor coalescing}) withRetry(
        ScriptedAdapter over,
      ) => buildClient(
        over,
        behind: (client) => [
          RetryInterceptor(dio: client, policy: quick, random: () => 0.5),
        ],
      );

      test('a retry runs once for all the waiters, and is not shared '
          'again', () async {
        final scripted = ScriptedAdapter();
        final gate = Completer<ScriptedAnswer>();
        scripted
          ..enqueue(ScriptedAnswer.hold(gate))
          ..enqueue(ScriptedAnswer.json({'ok': true}));
        final built = withRetry(scripted);
        final a = built.dio.get<dynamic>('/t'),
            b = built.dio.get<dynamic>('/t');
        await pumpEventQueue();
        gate.complete(ScriptedAnswer.error(DioExceptionType.connectionError));
        final (ra, rb) = await (a, b).wait;
        expect(ra.data, {'ok': true});
        expect(rb.data, {'ok': true});
        expect(scripted.calls, hasLength(2));
        expect(scripted.calls[1].extra[SkyNetExtra.attempt], 1);
        expect(scripted.calls[1].extra[SkyNetExtra.internal], isTrue);
        expect(built.coalescing.inFlight, 0);
      });

      test('a 503 then a 200 is retried once, for everyone', () async {
        final scripted = ScriptedAdapter();
        final gate = Completer<ScriptedAnswer>();
        scripted
          ..enqueue(ScriptedAnswer.hold(gate))
          ..enqueue(ScriptedAnswer.json({'ok': true}));
        final built = withRetry(scripted);
        final a = built.dio.get<dynamic>('/t'),
            b = built.dio.get<dynamic>('/t');
        await pumpEventQueue();
        gate.complete(ScriptedAnswer.json({'busy': true}, status: 503));
        final (ra, rb) = await (a, b).wait;
        expect(ra.data, {'ok': true});
        expect(rb.data, {'ok': true});
        expect(scripted.calls, hasLength(2));
      });

      test('when the retries fail too, every waiter gets the last error with '
          'its own requestOptions', () async {
        final scripted = ScriptedAdapter();
        final gate = Completer<ScriptedAnswer>();
        scripted
          ..enqueue(ScriptedAnswer.hold(gate))
          ..enqueue(ScriptedAnswer.error(DioExceptionType.connectionError))
          ..enqueue(ScriptedAnswer.error(DioExceptionType.connectionError));
        final built = withRetry(scripted);
        final a = _failureOf(
          built.dio.get<dynamic>('/t', options: Options(extra: {'who': 'a'})),
        );
        final b = _failureOf(
          built.dio.get<dynamic>('/t', options: Options(extra: {'who': 'b'})),
        );
        await pumpEventQueue();
        gate.complete(ScriptedAnswer.error(DioExceptionType.connectionError));
        final (ea, eb) = await (a, b).wait;
        expect(scripted.calls, hasLength(3), reason: 'one send, two retries');
        expect(ea.type, DioExceptionType.connectionError);
        expect(ea.requestOptions.extra['who'], 'a');
        expect(eb.requestOptions.extra['who'], 'b');
      });
    });
  });

  group('using the handler', () {
    RequestOptions optionsFor({
      String path = '/t',
      CancelToken? cancelToken,
      Map<String, dynamic>? extra,
    }) => RequestOptions(
      path: path,
      baseUrl: 'http://coalesce.test',
      cancelToken: cancelToken,
      extra: extra,
    );

    test('a request that cannot be shared is passed on untouched', () async {
      final options = optionsFor(extra: {SkyNetExtra.noCoalesce: true});
      final spy = _SpyHandler();
      coalescing.onRequest(options, spy);
      expect(spy.passedOn, [same(options)]);
      expect(spy.resolved, isEmpty);
      expect(spy.rejected, isEmpty);
      expect(coalescing.inFlight, 0);
      expect(adapter.calls, isEmpty);
    });

    test('a waiter is resolved without the interceptors that follow', () async {
      adapter.enqueue(ScriptedAnswer.json({'ok': true}));
      final options = optionsFor();
      final spy = _SpyHandler();
      coalescing.onRequest(options, spy);
      await spy.used;
      expect(spy.passedOn, isEmpty);
      expect(spy.rejected, isEmpty);
      final (:response, :callFollowing) = spy.resolved.single;
      expect(callFollowing, isFalse);
      expect(response.data, {'ok': true});
      expect(response.requestOptions, same(options));
    });

    test('a waiter is rejected without the interceptors that follow', () async {
      adapter.enqueue(ScriptedAnswer.error(DioExceptionType.connectionError));
      final options = optionsFor();
      final spy = _SpyHandler();
      coalescing.onRequest(options, spy);
      await spy.used;
      expect(spy.passedOn, isEmpty);
      expect(spy.resolved, isEmpty);
      final (:error, :callFollowing) = spy.rejected.single;
      expect(callFollowing, isFalse);
      expect(error.type, DioExceptionType.connectionError);
      expect(error.requestOptions, same(options));
    });

    test('a waiter whose token is cancelled is rejected at once with a cancel '
        'error of its own', () async {
      hold();
      final token = CancelToken();
      final options = optionsFor(cancelToken: token);
      final spy = _SpyHandler();
      coalescing.onRequest(options, spy);
      await pumpEventQueue();
      expect(spy.rejected, isEmpty, reason: 'still waiting');
      token.cancel('screen closed');
      await spy.used;
      final (:error, :callFollowing) = spy.rejected.single;
      expect(callFollowing, isFalse);
      expect(error.type, DioExceptionType.cancel);
      expect(error.error, 'screen closed');
      expect(error.requestOptions, same(options));
      await pumpEventQueue();
      expect(adapter.cancels, 1, reason: 'it was the only waiter');
      expect(spy.rejected, hasLength(1));
      expect(spy.resolved, isEmpty);
    });

    test('a waiter that is cancelled already starts nothing', () async {
      final token = CancelToken()..cancel();
      final options = optionsFor(cancelToken: token);
      final spy = _SpyHandler();
      coalescing.onRequest(options, spy);
      expect(spy.rejected, hasLength(1));
      expect(spy.rejected.single.error.type, DioExceptionType.cancel);
      expect(spy.rejected.single.error.requestOptions, same(options));
      expect(spy.rejected.single.callFollowing, isFalse);
      expect(coalescing.inFlight, 0);
      await pumpEventQueue();
      expect(adapter.calls, isEmpty);
    });
  });

  group('over a real socket', () {
    late TestHttpServer server;

    setUp(() async => server = await TestHttpServer.start());
    tearDown(() => server.close());

    String url(String path) => server.base.resolve(path).toString();

    ({Dio dio, CoalescingInterceptor coalescing}) overSocket({
      RetryPolicy? retry,
    }) => buildClient(
      IOHttpClientAdapter(
        createHttpClient: () => HttpClient()..findProxy = (_) => 'DIRECT',
      ),
      behind: (client) => [
        if (retry != null) RetryInterceptor(dio: client, policy: retry),
      ],
    );

    /// Serves `/slow` by keeping its connection open: [onOpen] gets the raw
    /// socket, and [clientLeft] completes when the client closes it.
    void holdConnection(
      void Function(Socket socket) onOpen,
      Completer<void> clientLeft,
    ) {
      void left() {
        if (!clientLeft.isCompleted) {
          clientLeft.complete();
        }
      }

      server.route('/slow', (request) async {
        final socket = await request.response.detachSocket(writeHeaders: false);
        addTearDown(socket.destroy);
        socket.listen((_) {}, onDone: left, onError: (Object _) => left());
        onOpen(socket);
      });
    }

    test('a 503 then a 200 is retried once, for both callers', () async {
      var hits = 0;
      server.route('/x', (request) async {
        hits++;
        request.response
          ..statusCode = hits == 1 ? 503 : 200
          ..headers.contentType = ContentType.json
          ..write(jsonEncode({'hit': hits}));
        await request.response.close();
      });
      final client = overSocket(
        retry: const RetryPolicy(
          baseDelay: Duration(milliseconds: 5),
          jitter: 0,
        ),
      );
      final (a, b) = await (
        client.dio.get<dynamic>(url('/x')),
        client.dio.get<dynamic>(url('/x')),
      ).wait;
      expect(a.data, {'hit': 2});
      expect(b.data, {'hit': 2});
      expect(server.requests.where((r) => r.path == '/x'), hasLength(2));
    });

    test('the connection stays open while a waiter is left, and answers '
        'it', () async {
      final opened = Completer<Socket>();
      final clientLeft = Completer<void>();
      holdConnection(opened.complete, clientLeft);
      final client = overSocket();
      final t = CancelToken();
      final a = _failureOf(
        client.dio.get<dynamic>(url('/slow'), cancelToken: t),
      );
      final b = client.dio.get<dynamic>(url('/slow'));
      final socket = await opened.future;
      t.cancel();
      expect((await a).type, DioExceptionType.cancel);
      expect(clientLeft.isCompleted, isFalse);
      socket
        ..write(
          'HTTP/1.1 200 OK\r\ncontent-type: application/json\r\n'
          'content-length: 11\r\nconnection: close\r\n\r\n{"ok":true}',
        )
        ..close().ignore();
      expect((await b).data, {'ok': true});
      expect(server.requests.where((r) => r.path == '/slow'), hasLength(1));
    });

    test('the connection is closed when the last waiter cancels', () async {
      final opened = Completer<Socket>();
      final clientLeft = Completer<void>();
      holdConnection(opened.complete, clientLeft);
      final client = overSocket();
      final t1 = CancelToken(), t2 = CancelToken();
      final a = _failureOf(
        client.dio.get<dynamic>(url('/slow'), cancelToken: t1),
      );
      final b = _failureOf(
        client.dio.get<dynamic>(url('/slow'), cancelToken: t2),
      );
      await opened.future;
      t1.cancel();
      expect((await a).type, DioExceptionType.cancel);
      expect(clientLeft.isCompleted, isFalse);
      t2.cancel();
      expect((await b).type, DioExceptionType.cancel);
      await clientLeft.future.timeout(const Duration(seconds: 5));
      expect(server.requests.where((r) => r.path == '/slow'), hasLength(1));
      expect(client.coalescing.inFlight, 0);
    });
  });
}
