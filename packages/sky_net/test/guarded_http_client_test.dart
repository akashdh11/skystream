import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:dio/io.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_net/src/guarded_http_client.dart' show guardedHttpClient;
import 'package:sky_test/sky_test.dart';

final Uri _url = Uri.parse('http://skystream.test:8080/ok');

/// A connect timeout as dio reports it: its error is the [SocketException]
/// that says the connection timed out.
final Matcher _connectTimeout = isA<DioException>()
    .having(
      (DioException e) => e.type,
      'type',
      DioExceptionType.connectionTimeout,
    )
    .having((DioException e) => e.error, 'error', isA<SocketException>());

Future<void> _ok(HttpRequest request) async {
  request.response.write('ok');
  await request.response.close();
}

/// A request the fake client hands out. It counts its aborts; nothing else of
/// it is used.
class _FakeRequest implements HttpClientRequest {
  int aborts = 0;

  @override
  void abort([Object? exception, StackTrace? stackTrace]) {
    aborts++;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// How a request was opened on the fake client: through `open` or `openUrl`,
/// with which method, and to where.
typedef _Opened = ({Symbol via, String method, Uri url});

/// One of `HttpClient`'s shortcuts, such as `get` or `postUrl`, called on
/// [client].
typedef _Shortcut = Future<HttpClientRequest> Function(HttpClient client);

/// An `HttpClient` that opens nothing. Each `open` and `openUrl` call is noted
/// with a completer the test answers, and every call to a member it does not
/// declare is noted as the call it was.
class _FakeClient implements HttpClient {
  /// The requests opened so far, in order.
  final List<_Opened> opened = <_Opened>[];

  /// The answer to each request in [opened], in the same order. Its future is
  /// the one that `open` or `openUrl` returned.
  final List<Completer<HttpClientRequest>> answers =
      <Completer<HttpClientRequest>>[];

  /// Every call to a member this class does not declare, in order.
  final List<Invocation> calls = <Invocation>[];

  @override
  Duration? connectionTimeout;

  @override
  Duration idleTimeout = const Duration(seconds: 15);

  @override
  int? maxConnectionsPerHost;

  @override
  bool autoUncompress = true;

  @override
  String? userAgent;

  @override
  Future<HttpClientRequest> openUrl(String method, Uri url) =>
      _open(#openUrl, method, url);

  @override
  Future<HttpClientRequest> open(
    String method,
    String host,
    int port,
    String path,
  ) => _open(
    #open,
    method,
    Uri(scheme: 'http', host: host, port: port, path: path),
  );

  Future<HttpClientRequest> _open(Symbol via, String method, Uri url) {
    opened.add((via: via, method: method, url: url));
    final Completer<HttpClientRequest> answer = Completer<HttpClientRequest>();
    answers.add(answer);
    return answer.future;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) {
    calls.add(invocation);
    return null;
  }
}

void main() {
  group('over real sockets', () {
    late TestHttpServer server;

    setUp(() async {
      server = await TestHttpServer.start();
      addTearDown(server.close);
      server
        ..route('/first', _ok)
        ..route('/second', _ok);
    });

    /// A plain dio client whose pool is [client], guarded.
    Dio dioOver(HttpClient client) {
      final Dio dio = Dio()
        ..httpClientAdapter = IOHttpClientAdapter(
          createHttpClient: () => guardedHttpClient(client),
        );
      addTearDown(() => dio.close(force: true));
      return dio;
    }

    test('a connection that comes after dio gave up on it does not keep the '
        "host's only slot", () async {
      // The first connection is made at once but reaches the pool only when the
      // test hands it over, after dio has given up on it: the way one held up
      // by a slow DoH lookup comes. The socket is connected before that, so
      // dart:io's own connect timeout has nothing left to time.
      final Completer<void> handOver = Completer<void>();
      var connections = 0;
      Future<ConnectionTask<Socket>> connect(
        Uri uri,
        String? proxyHost,
        int? proxyPort,
      ) async {
        if (connections++ > 0) {
          return Socket.startConnect(uri.host, uri.port);
        }
        final Socket socket = await Socket.connect(uri.host, uri.port);
        await handOver.future;
        return ConnectionTask.fromSocket(
          Future<Socket>.value(socket),
          socket.destroy,
        );
      }

      final Dio dio = dioOver(
        HttpClient()
          ..maxConnectionsPerHost = 1
          ..connectionFactory = connect
          ..findProxy = (_) => 'DIRECT',
      )..options.connectTimeout = const Duration(milliseconds: 100);

      await expectLater(
        dio.get<String>('${server.base}first'),
        throwsA(_connectTimeout),
      );

      // Plenty of time: the slot is free a moment after the hand-over, or
      // never.
      dio.options.connectTimeout = const Duration(seconds: 5);
      handOver.complete();
      final Response<String> second = await dio.get<String>(
        '${server.base}second',
      );

      expect(second.statusCode, 200);
      expect(server.requests.map((RecordedRequest r) => r.path), <String>[
        '/second',
      ], reason: 'the request dio gave up on was never sent');
    });

    test('a request that timed out waiting for the host\'s only slot gives it '
        'back when its turn comes', () async {
      // The first request holds the slot until the test lets it be answered.
      final Completer<void> arrived = Completer<void>();
      final Completer<void> answer = Completer<void>();
      server.route('/held', (HttpRequest request) async {
        arrived.complete();
        await answer.future;
        await _ok(request);
      });
      final Dio dio = dioOver(
        HttpClient()
          ..maxConnectionsPerHost = 1
          ..findProxy = (_) => 'DIRECT',
      )..options.connectTimeout = const Duration(seconds: 5);
      final Future<Response<String>> held = dio.get<String>(
        '${server.base}held',
      );
      await arrived.future;

      // dart:io queues this one for the slot, and dio gives up on it there.
      dio.options.connectTimeout = const Duration(milliseconds: 100);
      await expectLater(
        dio.get<String>('${server.base}queued'),
        throwsA(_connectTimeout),
      );

      // The slot comes free, and the queued request is first in line for it.
      dio.options.connectTimeout = const Duration(seconds: 5);
      answer.complete();
      expect((await held).statusCode, 200);
      final Response<String> next = await dio.get<String>(
        '${server.base}second',
      );

      expect(next.statusCode, 200);
      expect(server.requests.map((RecordedRequest r) => r.path), <String>[
        '/held',
        '/second',
      ], reason: 'the request dio gave up on was never sent');
    });
  });

  group('in fake time', () {
    test('gives up when the connect timeout runs out, with a SocketException '
        'that says it timed out', () {
      fakeAsync((FakeAsync async) {
        final _FakeClient inner = _FakeClient()
          ..connectionTimeout = const Duration(seconds: 15);
        Object? failure;

        guardedHttpClient(inner)
            .openUrl('GET', _url)
            .then<void>((_) {}, onError: (Object e) => failure = e);
        async.elapse(
          const Duration(seconds: 15) - const Duration(milliseconds: 1),
        );
        expect(failure, isNull, reason: 'still inside the timeout');

        async.elapse(const Duration(milliseconds: 1));

        // dio reports it as a connection timeout because the message says
        // "timed out", and passes it on as the error.
        expect(
          failure,
          isA<SocketException>().having(
            (SocketException e) => e.message,
            'message',
            allOf(contains('timed out'), contains('skystream.test')),
          ),
        );
      });
    });

    test('a request that comes after that is aborted, which gives its '
        'connection back', () {
      fakeAsync((FakeAsync async) {
        final _FakeClient inner = _FakeClient()
          ..connectionTimeout = const Duration(seconds: 1);
        final _FakeRequest request = _FakeRequest();
        Object? failure;

        guardedHttpClient(inner)
            .openUrl('GET', _url)
            .then<void>((_) {}, onError: (Object e) => failure = e);
        async.elapse(const Duration(seconds: 1));
        expect(failure, isA<SocketException>());
        expect(request.aborts, 0);

        inner.answers.single.complete(request);
        async.flushMicrotasks();

        expect(request.aborts, 1);
      });
    });

    test('a failure that comes after that is dropped', () {
      fakeAsync((FakeAsync async) {
        final List<Object> uncaught = <Object>[];
        final _FakeClient inner = _FakeClient()
          ..connectionTimeout = const Duration(seconds: 1);
        runZonedGuarded(() {
          guardedHttpClient(inner)
              .openUrl('GET', _url)
              .then<void>((_) {}, onError: (Object _) {});
        }, (Object error, StackTrace _) => uncaught.add(error));
        async.elapse(const Duration(seconds: 1));

        inner.answers.single.completeError(
          const SocketException('Connection refused'),
        );
        async.flushMicrotasks();

        expect(uncaught, isEmpty, reason: 'nobody is left to hear it');
      });
    });

    test('a request that comes in time is handed over as it is', () {
      fakeAsync((FakeAsync async) {
        final _FakeClient inner = _FakeClient()
          ..connectionTimeout = const Duration(seconds: 15);
        final _FakeRequest request = _FakeRequest();
        HttpClientRequest? opened;

        guardedHttpClient(inner)
            .openUrl('GET', _url)
            .then<void>((HttpClientRequest r) => opened = r);
        async.elapse(const Duration(seconds: 14));
        inner.answers.single.complete(request);
        async.flushMicrotasks();

        expect(opened, same(request));
        expect(async.pendingTimers, isEmpty, reason: 'its timer was stopped');
        async.elapse(const Duration(minutes: 1));
        expect(request.aborts, 0);
      });
    });

    test('a failure that comes in time is passed on as it is', () {
      fakeAsync((FakeAsync async) {
        final _FakeClient inner = _FakeClient()
          ..connectionTimeout = const Duration(seconds: 15);
        const SocketException refused = SocketException('Connection refused');
        Object? failure;

        guardedHttpClient(inner)
            .openUrl('GET', _url)
            .then<void>((_) {}, onError: (Object e) => failure = e);
        inner.answers.single.completeError(refused);
        async.flushMicrotasks();

        expect(failure, same(refused));
        expect(async.pendingTimers, isEmpty, reason: 'its timer was stopped');
      });
    });

    test('each request is held to the timeout set when it was opened', () {
      // dio sets the client's connectionTimeout just before each request.
      fakeAsync((FakeAsync async) {
        final HttpClient client = guardedHttpClient(_FakeClient());
        final List<String> failed = <String>[];

        client.connectionTimeout = const Duration(seconds: 1);
        client
            .openUrl('GET', _url)
            .then<void>((_) {}, onError: (Object _) => failed.add('first'));
        client.connectionTimeout = const Duration(seconds: 5);
        client
            .openUrl('GET', _url)
            .then<void>((_) {}, onError: (Object _) => failed.add('second'));

        async.elapse(const Duration(seconds: 1));
        expect(failed, <String>['first']);

        async.elapse(const Duration(seconds: 4));
        expect(failed, <String>['first', 'second']);
      });
    });

    test('with no connect timeout, open and openUrl are the inner client\'s '
        'own', () {
      for (final Duration? timeout in <Duration?>[null, Duration.zero]) {
        fakeAsync((FakeAsync async) {
          final _FakeClient inner = _FakeClient()..connectionTimeout = timeout;
          final HttpClient client = guardedHttpClient(inner);
          final _FakeRequest request = _FakeRequest();

          final Future<HttpClientRequest> byUrl = client.openUrl('GET', _url);
          final Future<HttpClientRequest> byHost = client.open(
            'GET',
            'skystream.test',
            8080,
            '/ok',
          );

          expect(byUrl, same(inner.answers[0].future), reason: '$timeout');
          expect(byHost, same(inner.answers[1].future), reason: '$timeout');
          expect(async.pendingTimers, isEmpty, reason: '$timeout: no timer');

          // However late the connection comes, it is the caller's.
          async.elapse(const Duration(hours: 1));
          inner.answers[0].complete(request);
          async.flushMicrotasks();
          expect(request.aborts, 0, reason: '$timeout');
        });
      }
    });

    test('the shortcuts go through the guarded open and openUrl', () {
      // As dart:io's own do: `get` is `open('get', ...)`, `getUrl` is
      // `openUrl('get', ...)`, and so on.
      const String host = 'skystream.test';
      // The table is data, one case to a line. `dart format` would break every
      // case into several lines.
      // dart format off
      final List<(String, _Shortcut, _Opened)> shortcuts = <(String, _Shortcut, _Opened)>[
        ('get', (HttpClient c) => c.get(host, 8080, '/ok'), (via: #open, method: 'get', url: _url)),
        ('getUrl', (HttpClient c) => c.getUrl(_url), (via: #openUrl, method: 'get', url: _url)),
        ('post', (HttpClient c) => c.post(host, 8080, '/ok'), (via: #open, method: 'post', url: _url)),
        ('postUrl', (HttpClient c) => c.postUrl(_url), (via: #openUrl, method: 'post', url: _url)),
        ('put', (HttpClient c) => c.put(host, 8080, '/ok'), (via: #open, method: 'put', url: _url)),
        ('putUrl', (HttpClient c) => c.putUrl(_url), (via: #openUrl, method: 'put', url: _url)),
        ('delete', (HttpClient c) => c.delete(host, 8080, '/ok'), (via: #open, method: 'delete', url: _url)),
        ('deleteUrl', (HttpClient c) => c.deleteUrl(_url), (via: #openUrl, method: 'delete', url: _url)),
        ('patch', (HttpClient c) => c.patch(host, 8080, '/ok'), (via: #open, method: 'patch', url: _url)),
        ('patchUrl', (HttpClient c) => c.patchUrl(_url), (via: #openUrl, method: 'patch', url: _url)),
        ('head', (HttpClient c) => c.head(host, 8080, '/ok'), (via: #open, method: 'head', url: _url)),
        ('headUrl', (HttpClient c) => c.headUrl(_url), (via: #openUrl, method: 'head', url: _url)),
      ];
      // dart format on

      for (final (String name, _Shortcut shortcut, _Opened expected)
          in shortcuts) {
        fakeAsync((FakeAsync async) {
          final _FakeClient inner = _FakeClient()
            ..connectionTimeout = const Duration(seconds: 1);
          Object? failure;

          shortcut(guardedHttpClient(inner))
              .then<void>((_) {}, onError: (Object e) => failure = e);
          async.elapse(const Duration(seconds: 1));

          expect(inner.opened, <_Opened>[expected], reason: name);
          expect(inner.calls, isEmpty, reason: name);
          expect(failure, isA<SocketException>(), reason: '$name is guarded');
        });
      }
    });

    test('every other member is the inner client\'s', () {
      final _FakeClient inner = _FakeClient();
      final HttpClient client = guardedHttpClient(inner);

      client
        ..idleTimeout = const Duration(seconds: 7)
        ..connectionTimeout = const Duration(seconds: 8)
        ..maxConnectionsPerHost = 9
        ..autoUncompress = false
        ..userAgent = 'Guarded/1.0';
      expect(inner.idleTimeout, const Duration(seconds: 7));
      expect(inner.connectionTimeout, const Duration(seconds: 8));
      expect(inner.maxConnectionsPerHost, 9);
      expect(inner.autoUncompress, isFalse);
      expect(inner.userAgent, 'Guarded/1.0');

      inner
        ..idleTimeout = const Duration(seconds: 70)
        ..connectionTimeout = null
        ..maxConnectionsPerHost = 90
        ..autoUncompress = true
        ..userAgent = 'Inner/1.0';
      expect(client.idleTimeout, const Duration(seconds: 70));
      expect(client.connectionTimeout, isNull);
      expect(client.maxConnectionsPerHost, 90);
      expect(client.autoUncompress, isTrue);
      expect(client.userAgent, 'Inner/1.0');

      Future<ConnectionTask<Socket>> connect(
        Uri url,
        String? proxyHost,
        int? proxyPort,
      ) => Completer<ConnectionTask<Socket>>().future;
      String direct(Uri url) => 'DIRECT';
      Future<bool> authenticate(Uri url, String scheme, String? realm) async =>
          false;
      Future<bool> authenticateProxy(
        String host,
        int port,
        String scheme,
        String? realm,
      ) async => false;
      bool refuse(X509Certificate cert, String host, int port) => false;
      void keyLog(String line) {}
      final HttpClientCredentials credentials = HttpClientBasicCredentials(
        'user',
        'secret',
      );

      client
        ..connectionFactory = connect
        ..findProxy = direct
        ..authenticate = authenticate
        ..authenticateProxy = authenticateProxy
        ..badCertificateCallback = refuse
        ..keyLog = keyLog
        ..addCredentials(_url, 'realm', credentials)
        ..addProxyCredentials('proxy.test', 3128, 'realm', credentials)
        ..close(force: true);

      // Each reaches the inner client as the call it was, with what it was
      // given.
      final List<Invocation> calls = inner.calls;
      expect(calls.map((Invocation c) => c.memberName), <Symbol>[
        const Symbol('connectionFactory='),
        const Symbol('findProxy='),
        const Symbol('authenticate='),
        const Symbol('authenticateProxy='),
        const Symbol('badCertificateCallback='),
        const Symbol('keyLog='),
        #addCredentials,
        #addProxyCredentials,
        #close,
      ]);
      expect(calls[0].positionalArguments.single, same(connect));
      expect(calls[1].positionalArguments.single, same(direct));
      expect(calls[2].positionalArguments.single, same(authenticate));
      expect(calls[3].positionalArguments.single, same(authenticateProxy));
      expect(calls[4].positionalArguments.single, same(refuse));
      expect(calls[5].positionalArguments.single, same(keyLog));
      expect(calls[6].positionalArguments, <Object?>[
        _url,
        'realm',
        credentials,
      ]);
      expect(calls[7].positionalArguments, <Object?>[
        'proxy.test',
        3128,
        'realm',
        credentials,
      ]);
      expect(calls[8].namedArguments, <Symbol, Object?>{#force: true});
      expect(inner.opened, isEmpty);
    });
  });
}
