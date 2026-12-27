import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:dio/io.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_net/sky_net.dart';
import 'package:sky_test/sky_test.dart';

/// A clearance hook that is ready at once and has no interceptor: all the gate
/// needs to be in the chain.
class _IdleHook implements ClearanceHook {
  /// The client each `interceptorFor` call was given.
  final List<Dio> asked = <Dio>[];

  @override
  Future<void> ready() async {}

  @override
  Interceptor? interceptorFor(Dio dio) {
    asked.add(dio);
    return null;
  }
}

/// A clearance hook whose saved clearances never finish loading.
class _NeverReadyHook implements ClearanceHook {
  @override
  Future<void> ready() => Completer<void>().future;

  @override
  Interceptor? interceptorFor(Dio dio) => null;
}

/// A resolver that is ready, has DoH on and answers 127.0.0.1 for every name,
/// but holds its first answer until [answer] is called: a slow lookup.
class _SlowFirstResolver extends DohResolver {
  final Completer<void> _first = Completer<void>();
  var _lookups = 0;

  /// Lets the first lookup answer.
  void answer() => _first.complete();

  @override
  Future<void> get ready => Future<void>.value();

  @override
  bool get enabled => true;

  @override
  Future<String?> resolve(String host) async {
    if (_lookups++ == 0) {
      await _first.future;
    }
    return '127.0.0.1';
  }
}

/// A loopback server that resets the first connection it gets, once the
/// request has come in, and answers every later request with a 200 and
/// `{"ok":true}`.
///
/// The reset is the kernel's: a socket closed while the request still sits
/// unread in it is reset, not closed in order. So the client has sent its
/// request when the reset comes, as when a pooled connection is reset.
class _ResettingServer {
  _ResettingServer._(this._server) {
    _server.listen(_serve);
  }

  /// Starts a server, closed when the test ends.
  static Future<_ResettingServer> start() async {
    final _ResettingServer server = _ResettingServer._(
      await RawServerSocket.bind(InternetAddress.loopbackIPv4, 0),
    );
    addTearDown(server._close);
    return server;
  }

  final RawServerSocket _server;
  final List<RawSocket> _sockets = <RawSocket>[];

  /// The connections the server has had.
  int connections = 0;

  /// The request line of each request it answered, in order.
  final List<String> answered = <String>[];

  Uri get base => Uri.parse('http://127.0.0.1:${_server.port}/');

  void _serve(RawSocket socket) {
    _sockets.add(socket);
    final bool resets = connections++ == 0;
    final List<int> request = <int>[];
    var replied = false;
    var unsent = <int>[];
    void flush() {
      unsent = unsent.sublist(socket.write(unsent));
      if (unsent.isEmpty) {
        socket.shutdown(SocketDirection.send);
      } else {
        // Write events stop after each one. Ask for the next.
        socket.writeEventsEnabled = true;
      }
    }

    socket.listen((RawSocketEvent event) {
      if (event == RawSocketEvent.read && resets) {
        // The request is left unread, which makes the close a reset.
        unawaited(socket.close());
      } else if (event == RawSocketEvent.read) {
        request.addAll(socket.read() ?? const <int>[]);
        final String text = latin1.decode(request);
        if (replied || !text.contains('\r\n\r\n')) {
          return;
        }
        replied = true;
        answered.add(text.substring(0, text.indexOf('\r\n')));
        final List<int> body = utf8.encode('{"ok":true}');
        unsent = <int>[
          ...latin1.encode(
            'HTTP/1.1 200 OK\r\n'
            'content-type: application/json\r\n'
            'content-length: ${body.length}\r\n'
            'connection: close\r\n\r\n',
          ),
          ...body,
        ];
        flush();
      } else if (event == RawSocketEvent.write && unsent.isNotEmpty) {
        flush();
      } else if (event == RawSocketEvent.readClosed) {
        unawaited(socket.close());
      }
    }, onError: (Object _) {});
  }

  Future<void> _close() async {
    await Future.wait(<Future<RawSocket>>[
      for (final RawSocket socket in _sockets) socket.close(),
    ]);
    await _server.close();
  }
}

/// The type of the one interceptor a fresh [Dio] starts with: dio's own
/// `ImplyContentTypeInterceptor`, which `package:dio` does not export.
Type get _builtIn => Dio().interceptors.single.runtimeType;

/// The types of [dio]'s interceptors, in the order dio runs them, without the
/// built-in one.
List<Type> _added(Dio dio) {
  final Type builtIn = _builtIn;
  return <Type>[
    for (final Interceptor interceptor in dio.interceptors)
      if (interceptor.runtimeType != builtIn) interceptor.runtimeType,
  ];
}

/// The `HttpClient` that [dio]'s adapter pools, as `createSkyDio` set it up.
/// Each call makes a new one.
HttpClient _pooledClient(Dio dio) {
  final HttpClient client =
      (dio.httpClientAdapter as IOHttpClientAdapter).createHttpClient!();
  addTearDown(() => client.close(force: true));
  return client;
}

/// Sends [dio]'s requests straight to loopback whatever proxy the environment
/// names (dart:io has no loopback exemption), and leaves everything else
/// `createSkyDio` set on the pooled client as it is.
void _goDirect(Dio dio) {
  final IOHttpClientAdapter adapter =
      dio.httpClientAdapter as IOHttpClientAdapter;
  final HttpClient Function() create = adapter.createHttpClient!;
  adapter.createHttpClient = () => create()..findProxy = (_) => 'DIRECT';
}

/// A client built by `createSkyDio` that talks to loopback only.
Dio _skyDio(
  SkyHttpConfig config, {
  HttpCacheStore? cache,
  ClearanceHook? clearance,
  DohResolver? doh,
}) {
  final Dio dio = createSkyDio(
    config,
    cache: cache,
    clearance: clearance,
    doh: doh,
  );
  _goDirect(dio);
  addTearDown(() => dio.close(force: true));
  return dio;
}

Future<TestHttpServer> _startServer() async {
  final TestHttpServer server = await TestHttpServer.start();
  addTearDown(server.close);
  return server;
}

/// A client for the lookups a test makes itself, straight to loopback.
Dio _directDio() => Dio()
  ..httpClientAdapter = IOHttpClientAdapter(
    createHttpClient: () => HttpClient()..findProxy = (_) => 'DIRECT',
  );

/// The settings that point DoH at [dns].
DohSettings _via(TestDohServer dns) => DohSettings(
  enabled: true,
  provider: DohProvider.custom,
  customUrl: '${dns.endpoint}',
);

Future<void> _ok(HttpRequest request) async {
  request.response.write('ok');
  await request.response.close();
}

final ScriptedAnswer _okAnswer = ScriptedAnswer.json(<String, Object?>{
  'ok': true,
});

/// A 503 with a JSON body, which dio refuses by default and retry repeats.
final ScriptedAnswer _busyAnswer = ScriptedAnswer.json(<String, Object?>{
  'error': 'busy',
}, status: 503);

/// A JSON object with [count] items: about 100 KB once it is text, and a few
/// KB once it is gzipped.
Map<String, Object?> _catalogue(int count) => <String, Object?>{
  'items': <Object?>[
    for (var i = 0; i < count; i++)
      <String, Object?>{
        'id': i,
        'title': 'Item number $i',
        'overview':
            'A line of text that comes again and again, as it does in an '
            'answer from a catalogue.',
      },
  ],
};

void main() {
  test('full stack: interceptor order is coalescing, cache, clearance, retry, '
      'cache write, stale-if-error', () {
    final DohResolver resolver = DohResolver();
    addTearDown(resolver.close);
    final Dio dio = createSkyDio(
      const SkyHttpConfig(),
      cache: MemoryHttpCacheStore(),
      clearance: _IdleHook(),
      doh: resolver,
    );
    addTearDown(() => dio.close(force: true));

    expect(
      '$_builtIn',
      'ImplyContentTypeInterceptor',
      reason:
          'the premise: a fresh Dio starts with dio\'s content type implier',
    );
    expect(
      dio.interceptors.where((Interceptor i) => i.runtimeType == _builtIn),
      hasLength(1),
      reason:
          'dio\'s built-in JSON content type stays (Trakt posts Map bodies)',
    );
    expect(_added(dio), <Type>[
      CoalescingInterceptor,
      HttpCacheInterceptor,
      ClearanceGate,
      RetryInterceptor,
      HttpCacheWriteInterceptor,
      StaleIfErrorInterceptor,
    ]);
    expect(dio.transformer, isA<BackgroundJsonTransformer>());
  });

  test('v2Compatible with clearance only has the clearance gate', () {
    final Dio dio = createSkyDio(
      SkyHttpConfig.v2Compatible,
      clearance: _IdleHook(),
    );
    addTearDown(() => dio.close(force: true));

    expect(_added(dio), <Type>[ClearanceGate]);
  });

  test('the config alone gives coalescing and retry, and no cache or gate', () {
    final Dio dio = createSkyDio(const SkyHttpConfig());
    addTearDown(() => dio.close(force: true));

    expect(_added(dio), <Type>[CoalescingInterceptor, RetryInterceptor]);
  });

  test('v2Compatible alone adds no interceptor', () {
    final Dio dio = createSkyDio(SkyHttpConfig.v2Compatible);
    addTearDown(() => dio.close(force: true));

    expect(_added(dio), isEmpty);
    expect(
      dio.interceptors,
      hasLength(1),
      reason: 'only dio\'s built-in content type implier is left',
    );
  });

  test('a cache adds its three interceptors, whatever else is off', () {
    final Dio dio = createSkyDio(
      SkyHttpConfig.v2Compatible,
      cache: MemoryHttpCacheStore(),
    );
    addTearDown(() => dio.close(force: true));

    expect(_added(dio), <Type>[
      HttpCacheInterceptor,
      HttpCacheWriteInterceptor,
      StaleIfErrorInterceptor,
    ]);
  });

  test('options and pool follow the config', () {
    final Dio dio = createSkyDio(const SkyHttpConfig());
    addTearDown(() => dio.close(force: true));
    final HttpClient client = _pooledClient(dio);

    expect(dio.options.connectTimeout, const Duration(seconds: 15));
    expect(dio.options.receiveTimeout, const Duration(seconds: 30));
    expect(dio.options.headers['User-Agent'], kDefaultBrowserUserAgent);
    expect(client.maxConnectionsPerHost, 6);
    expect(client.idleTimeout, const Duration(minutes: 5));
    expect(client.autoUncompress, isTrue);
  });

  test('every value of a non-default config is carried over', () {
    // The defaults above are also what dart:io and the transformer start from
    // (autoUncompress, the 64 KB threshold), so only values that differ from
    // all of them show that each one is read from the config.
    const SkyHttpConfig config = SkyHttpConfig(
      connectTimeout: Duration(seconds: 4),
      receiveTimeout: Duration(seconds: 9),
      userAgent: 'SkyStreamTest/1.0',
      gzip: false,
      maxConnectionsPerHost: 3,
      idleTimeout: Duration(seconds: 20),
      jsonIsolateThreshold: 1234,
    );
    final Dio dio = createSkyDio(config);
    addTearDown(() => dio.close(force: true));
    final HttpClient client = _pooledClient(dio);

    expect(dio.options.connectTimeout, const Duration(seconds: 4));
    expect(dio.options.receiveTimeout, const Duration(seconds: 9));
    expect(dio.options.headers['User-Agent'], 'SkyStreamTest/1.0');
    expect(client.maxConnectionsPerHost, 3);
    expect(client.idleTimeout, const Duration(seconds: 20));
    expect(client.autoUncompress, isFalse);
    expect(
      (dio.transformer as BackgroundJsonTransformer).isolateThreshold,
      1234,
    );
  });

  test('gzip on the wire; a 100 KB gzip JSON comes back as a Map', () async {
    final Map<String, Object?> catalogue = _catalogue(1100);
    final List<int> decoded = utf8.encode(jsonEncode(catalogue));
    final List<int> packed = gzip.encode(decoded);
    final TestHttpServer server = await _startServer();
    server.route('/catalogue', (HttpRequest request) async {
      request.response.headers
        ..contentType = ContentType.json
        ..set(HttpHeaders.contentEncodingHeader, 'gzip');
      request.response
        ..contentLength = packed.length
        ..add(packed);
      await request.response.close();
    });
    final Dio dio = _skyDio(const SkyHttpConfig());

    final Response<dynamic> res = await dio.get<dynamic>(
      '${server.base}catalogue',
    );

    expect(
      decoded.length,
      greaterThan(100 * 1024),
      reason: 'the premise: the JSON is more than 100 KB',
    );
    expect(
      packed.length,
      lessThan(64 * 1024),
      reason: 'the premise: it is under the threshold on the wire',
    );
    expect(server.requests.single.headers['accept-encoding'], contains('gzip'));
    expect(
      res.headers.value(Headers.contentLengthHeader),
      '${packed.length}',
      reason: 'the Content-Length the caller sees is the compressed size',
    );
    expect(res.data, isA<Map<String, dynamic>>());
    expect(res.data, catalogue, reason: 'every item came through');
    expect(
      (dio.transformer as BackgroundJsonTransformer).isolateThreshold,
      64 * 1024,
    );
  });

  test('with a resolver, a .test host is reached through DoH', () async {
    final TestHttpServer server = await _startServer();
    server.route('/ok', _ok);
    final TestDohServer dns = await TestDohServer.start(
      zone: {'skystream.test': '127.0.0.1'},
    );
    addTearDown(dns.close);
    final DohResolver resolver = DohResolver(transport: _directDio())
      ..apply(_via(dns));
    addTearDown(resolver.close);
    final Dio dio = _skyDio(const SkyHttpConfig(), doh: resolver);
    final int port = server.base.port;

    final Response<dynamic> res = await dio.get<dynamic>(
      'http://skystream.test:$port/ok',
    );

    expect(res.statusCode, 200);
    expect(res.data, 'ok');
    expect(dns.questions.single.name, 'skystream.test');
    expect(dns.questions.single.type, 1);
    expect(
      server.requests.singleWhere((r) => r.path == '/ok').headers['host'],
      'skystream.test:$port',
      reason: 'the request still names the host it was made for',
    );
  });

  test('a connection that comes after the connect timeout gives the host\'s '
      'slot back', () async {
    // A DoH lookup that answers only after dio has given up on the request:
    // its connection then comes late, and must not keep the only slot.
    final TestHttpServer server = await _startServer();
    server
      ..route('/first', _ok)
      ..route('/second', _ok);
    final _SlowFirstResolver resolver = _SlowFirstResolver();
    addTearDown(resolver.close);
    final Dio dio = _skyDio(
      const SkyHttpConfig(
        connectTimeout: Duration(milliseconds: 100),
        maxConnectionsPerHost: 1,
        retry: RetryPolicy.none,
        coalesce: false,
      ),
      doh: resolver,
    );
    final int port = server.base.port;

    await expectLater(
      dio.get<dynamic>('http://late.test:$port/first'),
      throwsA(
        isA<DioException>()
            .having(
              (DioException e) => e.type,
              'type',
              DioExceptionType.connectionTimeout,
            )
            .having(
              (DioException e) => e.error,
              'error',
              isA<SocketException>(),
            ),
      ),
    );

    dio.options.connectTimeout = const Duration(seconds: 5);
    resolver.answer();
    final Response<dynamic> second = await dio.get<dynamic>(
      'http://late.test:$port/second',
    );

    expect(second.statusCode, 200);
    expect(server.requests.map((RecordedRequest r) => r.path), <String>[
      '/second',
    ], reason: 'the request dio gave up on was never sent');
  });

  test('a 503 then a 200 over a real socket is retried', () async {
    var answers = 0;
    final TestHttpServer server = await _startServer();
    server.route('/flaky', (HttpRequest request) async {
      final bool first = answers++ == 0;
      request.response
        ..statusCode = first ? HttpStatus.serviceUnavailable : HttpStatus.ok
        ..headers.contentType = ContentType.json
        ..write(jsonEncode(<String, Object?>{'ok': !first}));
      await request.response.close();
    });
    final Dio dio = _skyDio(const SkyHttpConfig());
    // Behind all six, so it sees every send that goes through the whole chain.
    final List<Object?> sends = <Object?>[];
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (RequestOptions options, RequestInterceptorHandler handler) {
          sends.add(options.extra[SkyNetExtra.attempt]);
          handler.next(options);
        },
      ),
    );

    final Response<dynamic> res = await dio.get<dynamic>('${server.base}flaky');

    expect(res.statusCode, 200);
    expect(res.data, <String, Object?>{'ok': true});
    expect(server.requests.map((RecordedRequest r) => r.path), <String>[
      '/flaky',
      '/flaky',
    ], reason: 'one send, and one retry');
    expect(
      sends,
      <Object?>[null, 1],
      reason:
          'the retry came back through the whole chain, as the first send did',
    );
  });

  test('a connection the server resets once is retried over a real '
      'socket', () async {
    // dio reports a reset after the request went out as `unknown`, with
    // dart:io's `HttpException: Connection reset by peer` inside.
    final _ResettingServer server = await _ResettingServer.start();
    final Dio dio = _skyDio(const SkyHttpConfig());
    // Behind all six, so it sees every send that goes through the whole chain.
    final List<Object?> sends = <Object?>[];
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (RequestOptions options, RequestInterceptorHandler handler) {
          sends.add(options.extra[SkyNetExtra.attempt]);
          handler.next(options);
        },
      ),
    );

    final Response<dynamic> res = await dio.get<dynamic>('${server.base}reset');

    expect(res.statusCode, 200);
    expect(res.data, <String, Object?>{'ok': true});
    expect(
      server.connections,
      2,
      reason: 'the connection that was reset, and the retry\'s',
    );
    expect(server.answered, <String>['GET /reset HTTP/1.1']);
    expect(sends, <Object?>[null, 1], reason: 'one send, and one retry');
  });

  test('a request\'s own User-Agent wins over the default', () async {
    final TestHttpServer server = await _startServer();
    server.route('/ok', _ok);
    final Dio dio = _skyDio(const SkyHttpConfig());

    await dio.get<dynamic>('${server.base}ok');
    await dio.get<dynamic>(
      '${server.base}ok',
      options: Options(
        headers: <String, Object?>{'User-Agent': 'Extension/1.0'},
      ),
    );

    expect(
      server.requests.map((RecordedRequest r) => r.headers['user-agent']),
      <String>[kDefaultBrowserUserAgent, 'Extension/1.0'],
    );
  });

  test('without DoH the pooled client keeps dart:io\'s proxy lookup', () async {
    final TestHttpServer server = await _startServer();
    server.route('/ok', _ok);
    final List<Uri> lookups = <Uri>[];

    await HttpOverrides.runZoned(
      () async {
        // Not built by `_skyDio`, which sets the proxy lookup itself.
        final Dio dio = createSkyDio(const SkyHttpConfig());
        addTearDown(() => dio.close(force: true));
        await dio.get<dynamic>('${server.base}ok');
      },
      findProxyFromEnvironment: (Uri url, Map<String, String>? environment) {
        lookups.add(url);
        return 'DIRECT';
      },
    );

    expect(
      lookups.map((Uri url) => url.path),
      contains('/ok'),
      reason: 'the request asked dart:io\'s default lookup for its proxy',
    );
  });

  test('a Map body is posted as JSON: dio\'s content type implier is '
      'still in the chain', () async {
    String? posted;
    final TestHttpServer server = await _startServer();
    server.route('/token', (HttpRequest request) async {
      posted = await utf8.decoder.bind(request).join();
      request.response
        ..headers.contentType = ContentType.json
        ..write('{"ok":true}');
      await request.response.close();
    });
    final Dio dio = _skyDio(const SkyHttpConfig());

    final Response<dynamic> res = await dio.post<dynamic>(
      '${server.base}token',
      data: <String, Object?>{'code': 'abc'},
    );

    expect(res.statusCode, 200);
    expect(
      server.requests.single.headers['content-type'],
      startsWith('application/json'),
    );
    expect(jsonDecode(posted!), <String, Object?>{'code': 'abc'});
  });

  test('a cache-opted GET is stored by the first request and answered from '
      'the store to the second', () async {
    final TestHttpServer server = await _startServer();
    server.route('/movie', (HttpRequest request) async {
      request.response
        ..headers.contentType = ContentType.json
        ..write(jsonEncode(<String, Object?>{'title': 'Heat'}));
      await request.response.close();
    });
    final Dio dio = _skyDio(
      const SkyHttpConfig(),
      cache: MemoryHttpCacheStore(),
      clearance: _IdleHook(),
    );
    final Options options = Options(
      extra: <String, Object?>{
        SkyNetExtra.cache: const HttpCachePolicy(ttl: Duration(hours: 1)),
      },
    );

    final Response<dynamic> first = await dio.get<dynamic>(
      '${server.base}movie',
      options: options,
    );
    final Response<dynamic> second = await dio.get<dynamic>(
      '${server.base}movie',
      options: options,
    );

    expect(first.extra[SkyNetExtra.cacheResult], 'stored');
    expect(second.extra[SkyNetExtra.cacheResult], 'fresh');
    expect(second.data, <String, Object?>{'title': 'Heat'});
    expect(
      server.requests,
      hasLength(1),
      reason: 'the second answer never left the device',
    );
  });

  test('the clearance hook is given the client itself', () async {
    final _IdleHook hook = _IdleHook();
    final Dio dio = createSkyDio(SkyHttpConfig.v2Compatible, clearance: hook)
      ..httpClientAdapter = (ScriptedAdapter()..enqueue(_okAnswer));

    await dio.get<dynamic>('http://hook.test/a');

    expect(
      hook.asked,
      isNotEmpty,
      reason: 'the gate asked for the interceptor of its client',
    );
    expect(
      hook.asked,
      everyElement(same(dio)),
      reason: 'what the hook sends again goes through the whole chain',
    );
  });

  test('the retry policy of the config is the one that retries', () {
    fakeAsync((FakeAsync async) {
      final ScriptedAdapter adapter = ScriptedAdapter();
      for (var i = 0; i < 3; i++) {
        adapter.enqueue(_busyAnswer);
      }
      final Dio dio = createSkyDio(
        const SkyHttpConfig(retry: RetryPolicy(maxRetries: 1)),
      )..httpClientAdapter = adapter;
      Object? failure;
      unawaited(
        dio
            .get<dynamic>('http://retry.test/a')
            .then<void>((_) {}, onError: (Object error) => failure = error),
      );

      async.elapse(const Duration(seconds: 5));

      expect(
        adapter.calls,
        hasLength(2),
        reason: 'one send and one retry, not the two retries of the default',
      );
      expect(
        failure,
        isA<DioException>().having(
          (DioException e) => e.response?.statusCode,
          'status',
          503,
        ),
      );
    });
  });

  test('the clearance guard of the config bounds the wait for the hook', () {
    fakeAsync((FakeAsync async) {
      final ScriptedAdapter adapter = ScriptedAdapter()..enqueue(_okAnswer);
      final Dio dio = createSkyDio(
        const SkyHttpConfig(clearanceReadyGuard: Duration(seconds: 1)),
        clearance: _NeverReadyHook(),
      )..httpClientAdapter = adapter;
      Response<dynamic>? response;
      unawaited(
        dio
            .get<dynamic>('http://guard.test/a')
            .then<void>((Response<dynamic> r) => response = r),
      );

      async.elapse(const Duration(milliseconds: 999));
      expect(adapter.calls, isEmpty, reason: 'still waiting for the hook');

      async.elapse(const Duration(milliseconds: 1));
      expect(
        response?.statusCode,
        200,
        reason: 'the guard ran out, and the request went without the hook',
      );
    });
  });
}
