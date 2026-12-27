import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:dio/io.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_net/sky_net.dart';
import 'package:sky_net/src/doh/doh_connection_factory.dart'
    show dohConnectionFactoryOver;
import 'package:sky_test/sky_test.dart';

/// A resolver for the lookups a test makes itself: straight to loopback even
/// where the environment names a proxy (dart:io has no loopback exemption).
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

/// A port nothing listens on.
Future<int> _closedPort() async {
  final ServerSocket socket = await ServerSocket.bind(
    InternetAddress.loopbackIPv4,
    0,
  );
  final int port = socket.port;
  await socket.close();
  return port;
}

typedef _Answer = ({int status, String body});

/// Sends a GET through [client] and reads the answer.
Future<_Answer> _get(HttpClient client, Uri uri) async {
  final HttpClientRequest request = await client.getUrl(uri);
  final HttpClientResponse response = await request.close();
  final String body = await utf8.decoder.bind(response).join();
  return (status: response.statusCode, body: body);
}

/// A TCP listener that is no TLS server: it keeps the first bytes a client
/// sends and hangs up, so a TLS handshake against it is expected to fail.
class _RawPeer {
  _RawPeer._(this._server) {
    _server.listen((Socket socket) {
      _accepted.add(socket);
      var heard = false;
      socket.listen((List<int> data) {
        if (!heard) {
          heard = true;
          hellos.add(data);
        }
        socket.destroy();
      }, onError: (Object _) {});
    });
  }

  static Future<_RawPeer> start() async =>
      _RawPeer._(await ServerSocket.bind(InternetAddress.loopbackIPv4, 0));

  final ServerSocket _server;
  final List<Socket> _accepted = <Socket>[];

  /// What each client sent first, in the order the clients came.
  final List<List<int>> hellos = <List<int>>[];

  /// What the first client sent first, or null if none has sent anything.
  List<int>? get firstBytes => hellos.isEmpty ? null : hellos.first;

  int get port => _server.port;

  Future<void> close() async {
    for (final Socket socket in _accepted) {
      socket.destroy();
    }
    await _server.close();
  }
}

/// A stand-in for `Socket.startConnect` that notes where it was asked to
/// connect and hands back a connection that never completes. Real sockets do
/// not complete under `fakeAsync`.
class _Connects {
  final List<({Object host, int port})> started = <({Object host, int port})>[];

  Future<ConnectionTask<Socket>> call(Object host, int port) {
    started.add((host: host, port: port));
    return Future<ConnectionTask<Socket>>.value(
      ConnectionTask.fromSocket(Completer<Socket>().future, () {}),
    );
  }
}

/// A `Socket.startConnect` whose attempt starts at once and never connects, as
/// `Socket.startConnect`'s own does while it looks a name up or waits for an
/// answer: its task comes at once, and its socket never does. Only the
/// factory's own bound can end the wait.
Future<ConnectionTask<Socket>> _neverConnects(Object host, int port) =>
    Future<ConnectionTask<Socket>>.value(
      ConnectionTask.fromSocket(Completer<Socket>().future, () {}),
    );

/// A stand-in for `Socket.startConnect` whose attempts end as the test says.
class _Attempts {
  final List<_Attempt> all = <_Attempt>[];

  /// Where each one went, in order.
  List<Object> get hosts => <Object>[for (final _Attempt a in all) a.host];

  /// What the next ones wait for before there is anything to cancel.
  Future<void>? beginning;

  Future<ConnectionTask<Socket>> call(Object host, int port) async {
    final _Attempt attempt = _Attempt(host);
    all.add(attempt);
    await beginning;
    return ConnectionTask.fromSocket(
      attempt.socket.future,
      () => attempt.cancels++,
    );
  }
}

class _Attempt {
  _Attempt(this.host);

  final Object host;
  final Completer<Socket> socket = Completer<Socket>();
  int cancels = 0;
}

/// A socket that tells whether it was closed, and does nothing else.
class _FakeSocket extends Fake implements Socket {
  bool isClosed = false;

  @override
  void destroy() => isClosed = true;
}

/// A connection the factory opens, and how it ends.
class _Connection {
  ConnectionTask<Socket>? task;
  Socket? socket;
  Object? failure;
}

/// The socket of the connection [task] opens: where a connection that cannot
/// be made fails.
Future<Socket> _socketOf(Future<ConnectionTask<Socket>> task) =>
    task.then((ConnectionTask<Socket> t) => t.socket);

/// A resolver that fails the way a broken one would, to see that a connection
/// does not depend on it.
class _BrokenResolver extends DohResolver {
  @override
  Future<String?> resolve(String host) =>
      Future<String?>.error(StateError('the resolver is broken'));
}

/// A resolver that counts what a connection asks of it.
class _SpyResolver extends DohResolver {
  _SpyResolver(Dio transport) : super(transport: transport);

  int resolves = 0;
  int readyReads = 0;
  int enabledReads = 0;

  @override
  Future<String?> resolve(String host) {
    resolves++;
    return super.resolve(host);
  }

  @override
  Future<void> get ready {
    readyReads++;
    return super.ready;
  }

  @override
  bool get enabled {
    enabledReads++;
    return super.enabled;
  }
}

/// Runs [body] with a system resolver that sends every host name to loopback,
/// and notes in [asked] the names it was asked for.
///
/// This is how a test says what `Socket.startConnect` does with a name that
/// only the system resolver would know. Addresses pass through untouched, so
/// the lookups of the resolver under test are not noted.
///
/// With [atPort] a name leads to that port, whatever port was asked for. It
/// stands for a site the system knows at another address than DoH does: the
/// loopback interface has only one.
Future<T> _withSystemDns<T>(
  List<String> asked,
  Future<T> Function() body, {
  int? atPort,
}) {
  final Zone outside = Zone.current;
  return IOOverrides.runZoned(
    body,
    socketStartConnect:
        (dynamic host, int port, {dynamic sourceAddress, int sourcePort = 0}) {
          if (host is String && InternetAddress.tryParse(host) == null) {
            asked.add(host);
            return outside.run(
              () => Socket.startConnect(
                InternetAddress.loopbackIPv4,
                atPort ?? port,
              ),
            );
          }
          return outside.run(() => Socket.startConnect(host, port));
        },
  );
}

/// A server on the IPv6 loopback address, or null on a machine that has none.
Future<HttpServer?> _bindIPv6Loopback() async {
  try {
    return await HttpServer.bind(InternetAddress.loopbackIPv6, 0);
  } on SocketException {
    return null;
  }
}

const DohSettings _enabled = DohSettings(
  enabled: true,
  provider: DohProvider.custom,
  customUrl: 'https://doh.test/dns-query',
);

final Uri _target = Uri.parse('http://skystream.test:8080/ok');

ScriptedAnswer _anAnswerOf(String ip) => ScriptedAnswer.bytes(
  // It repeats no question, so it is an answer for every name.
  <int>[
    ...<int>[0, 0, 0x81, 0x80, 0, 0, 0, 1, 0, 0, 0, 0],
    ...<int>[0, 0, 1, 0, 1, 0, 0, 0x01, 0x2c, 0, 4],
    ...ip.split('.').map(int.parse),
  ],
  headers: <String, List<String>>{
    Headers.contentTypeHeader: <String>['application/dns-message'],
  },
);

void main() {
  group('over real sockets', () {
    late TestHttpServer server;
    late TestDohServer dns;

    DohResolver resolver({DohSettings? settings}) {
      final DohResolver r = DohResolver(transport: _directDio());
      if (settings != null) r.apply(settings);
      addTearDown(r.close);
      return r;
    }

    HttpClient client(
      DohResolver doh, {
      SkyHttpConfig config = const SkyHttpConfig(),
    }) {
      final HttpClient c = HttpClient()
        ..connectionFactory = dohConnectionFactory(doh, config)
        ..findProxy = (_) => 'DIRECT';
      addTearDown(() => c.close(force: true));
      return c;
    }

    Dio dioOver(SkyConnectionFactory factory) {
      final Dio dio = Dio()
        ..httpClientAdapter = IOHttpClientAdapter(
          createHttpClient: () => HttpClient()
            ..connectionFactory = factory
            ..findProxy = (_) => 'DIRECT',
        );
      addTearDown(() => dio.close(force: true));
      return dio;
    }

    setUp(() async {
      server = await TestHttpServer.start();
      addTearDown(server.close);
      server.route('/ok', _ok);
      dns = await TestDohServer.start(zone: {'skystream.test': '127.0.0.1'});
      addTearDown(dns.close);
    });

    Uri onServer(String host, {String scheme = 'http'}) =>
        Uri.parse('$scheme://$host:${server.base.port}/ok');

    test('a .test host reaches the loopback server through DoH', () async {
      final HttpClient http = client(resolver(settings: _via(dns)));

      final _Answer answer = await _get(http, onServer('skystream.test'));

      expect(answer, (status: 200, body: 'ok'));
      expect(dns.questions.single.name, 'skystream.test');
      expect(dns.questions.single.type, 1);
      expect(
        server.requests.singleWhere((r) => r.path == '/ok').headers['host'],
        'skystream.test:${server.base.port}',
        reason: 'the request still names the host it was made for',
      );
    });

    test('DoH off connects by host name', () async {
      // localhost is connected to directly whatever DoH says (see the group
      // below); the next test is this case for a name only the system knows.
      final HttpClient http = client(resolver(settings: const DohSettings()));

      final _Answer answer = await _get(http, onServer('localhost'));

      expect(answer, (status: 200, body: 'ok'));
      expect(server.requests.map((r) => r.path), <String>['/ok']);
      expect(
        dns.questions,
        isEmpty,
        reason: 'the resolver endpoint is never called',
      );
    });

    test('DoH off connects a host name through the system resolver', () async {
      final List<String> asked = <String>[];
      final HttpClient http = client(resolver(settings: const DohSettings()));

      final _Answer answer = await _withSystemDns(
        asked,
        () => _get(http, onServer('system-dns.test')),
      );

      expect(answer, (status: 200, body: 'ok'));
      expect(asked, <String>['system-dns.test']);
      expect(
        dns.questions,
        isEmpty,
        reason: 'the resolver endpoint is never called',
      );
    });

    test('DoH on connects by host name when the resolver does not know the '
        'name', () async {
      dns.zone.clear();
      final List<String> asked = <String>[];
      final HttpClient http = client(resolver(settings: _via(dns)));

      final _Answer answer = await _withSystemDns(
        asked,
        () => _get(http, onServer('skystream.test')),
      );

      expect(answer, (status: 200, body: 'ok'));
      expect(dns.questions, hasLength(1), reason: 'DoH was asked first');
      expect(asked, <String>['skystream.test'], reason: 'and then the system');
    });

    test('DoH on connects by host name when the resolver is down', () async {
      final DohResolver doh = resolver(
        settings: DohSettings(
          enabled: true,
          provider: DohProvider.custom,
          customUrl: 'http://127.0.0.1:${await _closedPort()}/dns-query',
        ),
      );
      final List<String> asked = <String>[];
      final HttpClient http = client(doh);

      final _Answer answer = await _withSystemDns(
        asked,
        () => _get(http, onServer('skystream.test')),
      );

      expect(answer, (status: 200, body: 'ok'));
      expect(asked, <String>['skystream.test']);
    });

    test('the first request waits for the settings to load', () async {
      // The settings are not in yet, as in the first moments after launch.
      final DohResolver doh = resolver();
      final HttpClient http = client(
        doh,
        // So long that only the settings can end the wait.
        config: const SkyHttpConfig(dohReadyGuard: Duration(minutes: 5)),
      );
      final Future<_Answer> answer = _get(http, onServer('skystream.test'));

      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(dns.questions, isEmpty, reason: 'nothing is sent before then');
      expect(server.requests, isEmpty);

      doh.apply(_via(dns));

      expect((await answer).status, 200);
      expect(dns.questions, hasLength(1));
    });

    test('requests that start together all wait for the settings', () async {
      final DohResolver doh = resolver();
      final HttpClient http = client(
        doh,
        config: const SkyHttpConfig(dohReadyGuard: Duration(minutes: 5)),
      );
      final List<Future<_Answer>> answers = <Future<_Answer>>[
        for (int i = 0; i < 3; i++) _get(http, onServer('skystream.test')),
      ];
      await Future<void>.delayed(const Duration(milliseconds: 100));

      doh.apply(_via(dns));

      expect((await Future.wait(answers)).map((a) => a.status), <int>[
        200,
        200,
        200,
      ]);
      expect(dns.questions, hasLength(1), reason: 'one lookup serves them all');
    });

    group('an address or localhost is connected to directly', () {
      // DoH is on and ready in all of these: it would answer, and is not asked.

      test('an IPv4 address reaches the loopback server, and DoH is not '
          'asked', () async {
        final HttpClient http = client(resolver(settings: _via(dns)));

        final _Answer answer = await _get(http, onServer('127.0.0.1'));

        expect(answer, (status: 200, body: 'ok'));
        expect(
          dns.questions,
          isEmpty,
          reason: 'the resolver endpoint is never called',
        );
        expect(server.requests.map((r) => r.path), <String>['/ok']);
      });

      test('localhost does too', () async {
        final HttpClient http = client(resolver(settings: _via(dns)));

        final _Answer answer = await _get(http, onServer('localhost'));

        expect(answer, (status: 200, body: 'ok'));
        expect(
          dns.questions,
          isEmpty,
          reason: 'the resolver endpoint is never called',
        );
        expect(server.requests.map((r) => r.path), <String>['/ok']);
      });

      test('an IPv6 address does too, where there is IPv6 loopback', () async {
        final HttpServer? v6 = await _bindIPv6Loopback();
        final HttpClient http = client(resolver(settings: _via(dns)));

        if (v6 != null) {
          addTearDown(() => v6.close(force: true));
          v6.listen((HttpRequest request) => unawaited(_ok(request)));
          final _Answer answer = await _get(
            http,
            Uri.parse('http://[::1]:${v6.port}/ok'),
          );
          expect(answer, (status: 200, body: 'ok'));
        } else {
          // No IPv6 loopback here: nothing listens, the request fails, and the
          // resolver must still not be asked.
          await expectLater(
            _get(http, Uri.parse('http://[::1]:${await _closedPort()}/ok')),
            throwsA(isA<IOException>()),
          );
        }

        expect(
          dns.questions,
          isEmpty,
          reason: 'the resolver endpoint is never called',
        );
      });

      test('a name beside them still goes through DoH', () async {
        final HttpClient http = client(resolver(settings: _via(dns)));

        await _get(http, onServer('127.0.0.1'));
        await _get(http, onServer('localhost'));
        expect(dns.questions, isEmpty);

        final _Answer answer = await _get(http, onServer('skystream.test'));

        expect(answer, (status: 200, body: 'ok'));
        expect(dns.questions.single.name, 'skystream.test');
        expect(dns.questions.single.type, 1);
      });

      test(
        'an https address and localhost are still upgraded to TLS',
        () async {
          final _RawPeer peer = await _RawPeer.start();
          addTearDown(peer.close);
          final HttpClient http = client(resolver(settings: _via(dns)));

          for (final String host in <String>['127.0.0.1', 'localhost']) {
            await expectLater(
              http
                  .getUrl(Uri.parse('https://$host:${peer.port}/ok'))
                  .then((HttpClientRequest request) => request.close()),
              throwsA(isA<IOException>()),
              reason: host,
            );
          }

          expect(dns.questions, isEmpty, reason: 'DoH is not asked');
          expect(peer.hellos, hasLength(2));
          for (final List<int> hello in peer.hellos) {
            // 0x16 opens a TLS handshake record; plain HTTP opens with "GET ".
            expect(hello.first, 0x16);
          }
          // An address carries no server name; localhost does.
          expect(latin1.decode(peer.hellos.last), contains('localhost'));
        },
      );
    });

    group('an address from DoH that leads nowhere', () {
      test('is no loss: the request goes by host name', () async {
        // Nothing listens at the address DoH has. The system knows a better
        // one.
        final int port = await _closedPort();
        final List<String> asked = <String>[];
        final HttpClient http = client(resolver(settings: _via(dns)));

        final _Answer answer = await _withSystemDns(
          asked,
          () => _get(http, Uri.parse('http://skystream.test:$port/ok')),
          atPort: server.base.port,
        );

        expect(answer, (status: 200, body: 'ok'));
        expect(dns.questions, hasLength(1), reason: 'DoH was asked first');
        expect(asked, <String>['skystream.test']);
      });

      test('ends the connection if the service blocks the name', () async {
        dns.zone['skystream.test'] = '0.0.0.0';
        final List<String> asked = <String>[];
        final Dio dio = dioOver(
          dohConnectionFactory(
            resolver(settings: _via(dns)),
            const SkyHttpConfig(),
          ),
        );

        await _withSystemDns(
          asked,
          () => expectLater(
            dio.getUri<dynamic>(onServer('skystream.test')),
            throwsA(
              isA<DioException>()
                  .having(
                    (e) => e.type,
                    'type',
                    DioExceptionType.connectionError,
                  )
                  .having(
                    (e) => '${e.error}',
                    'error',
                    allOf(
                      contains('Blocked by the DNS over HTTPS service'),
                      contains('skystream.test'),
                    ),
                  ),
            ),
          ),
        );

        expect(asked, isEmpty, reason: 'the filter would be worth nothing');
        expect(server.requests, isEmpty);
      });
    });

    group('TLS', () {
      test('a handshake that fails is not tried again by host name', () async {
        final _RawPeer peer = await _RawPeer.start();
        addTearDown(peer.close);
        final List<String> asked = <String>[];
        final HttpClient http = client(resolver(settings: _via(dns)));

        await _withSystemDns(
          asked,
          () => expectLater(
            _get(http, Uri.parse('https://skystream.test:${peer.port}/ok')),
            throwsA(isA<IOException>()),
          ),
        );

        expect(peer.hellos, hasLength(1));
        expect(asked, isEmpty);
      });

      test('a DoH-resolved https connection names the original host in the '
          'handshake', () async {
        final _RawPeer peer = await _RawPeer.start();
        addTearDown(peer.close);
        final HttpClient http = client(resolver(settings: _via(dns)));

        await expectLater(
          http
              .getUrl(Uri.parse('https://skystream.test:${peer.port}/ok'))
              .then((HttpClientRequest request) => request.close()),
          throwsA(isA<IOException>()),
          reason: 'the peer is no TLS server',
        );

        expect(
          dns.questions,
          hasLength(1),
          reason: 'it went by the DoH address',
        );
        final List<int>? bytes = peer.firstBytes;
        expect(bytes, isNotNull, reason: 'the peer got no bytes');
        // 0x16 opens a TLS handshake record; plain HTTP would open with "GET ".
        expect(bytes!.first, 0x16);
        // The ClientHello carries the server name in the clear. Connected by
        // an address, it names nothing unless the upgrade is told the host.
        expect(latin1.decode(bytes), contains('skystream.test'));
      });

      test('an https connection by host name names it too', () async {
        final _RawPeer peer = await _RawPeer.start();
        addTearDown(peer.close);
        final List<String> asked = <String>[];
        final HttpClient http = client(resolver(settings: const DohSettings()));

        await _withSystemDns(
          asked,
          () => expectLater(
            http
                .getUrl(Uri.parse('https://system-dns.test:${peer.port}/ok'))
                .then((HttpClientRequest request) => request.close()),
            throwsA(isA<IOException>()),
          ),
        );

        expect(asked, <String>['system-dns.test']);
        final List<int>? bytes = peer.firstBytes;
        expect(bytes, isNotNull, reason: 'the peer got no bytes');
        expect(bytes!.first, 0x16);
        expect(latin1.decode(bytes), contains('system-dns.test'));
      });
    });

    group('a failure reaches dio as an outage', () {
      test('a refused connection is a connection error', () async {
        final Dio dio = dioOver(
          dohConnectionFactory(
            resolver(settings: _via(dns)),
            const SkyHttpConfig(),
          ),
        );
        final int port = await _closedPort();
        final List<String> asked = <String>[];

        await _withSystemDns(
          asked,
          () => expectLater(
            dio.get<dynamic>('http://skystream.test:$port/ok'),
            throwsA(
              isA<DioException>()
                  .having(
                    (e) => e.type,
                    'type',
                    DioExceptionType.connectionError,
                  )
                  .having((e) => e.error, 'error', isA<SocketException>()),
            ),
          ),
        );
        expect(
          dns.questions,
          hasLength(1),
          reason: 'it went by the DoH address',
        );
        expect(asked, <String>['skystream.test'], reason: 'and by the name');
      });

      test('a refused connection by host name is a connection error', () async {
        final Dio dio = dioOver(
          dohConnectionFactory(
            resolver(settings: const DohSettings()),
            const SkyHttpConfig(),
          ),
        );
        final int port = await _closedPort();

        await expectLater(
          dio.get<dynamic>('http://localhost:$port/ok'),
          throwsA(
            isA<DioException>()
                .having((e) => e.type, 'type', DioExceptionType.connectionError)
                .having((e) => e.error, 'error', isA<SocketException>()),
          ),
        );
      });

      test('a socket that cannot connect in time is a connection timeout, not '
          'an unknown error', () async {
        // dio maps a SocketException to connectionError, or to
        // connectionTimeout when its message says "timed out". It does not map
        // a TimeoutException: that would come out as `unknown`, which neither
        // retry nor the cache's stale-if-error recognises as an outage.
        //
        // This client has no connect timeout of its own, so the factory's
        // bound is the only thing that can end the request.
        final Dio dio = dioOver(
          dohConnectionFactoryOver(
            resolver(settings: const DohSettings()),
            const SkyHttpConfig(
              socketConnectTimeout: Duration(milliseconds: 50),
            ),
            _neverConnects,
          ),
        );

        await expectLater(
          dio.get<dynamic>('http://stalled.test:81/x'),
          throwsA(
            isA<DioException>()
                .having(
                  (e) => e.type,
                  'type',
                  DioExceptionType.connectionTimeout,
                )
                .having((e) => e.error, 'error', isA<SocketException>()),
          ),
        );
      });
    });
  });

  group('in fake time', () {
    DohResolver scripted(ScriptedAdapter adapter, {Duration? resolveTimeout}) {
      final DohResolver r = DohResolver(
        transport: Dio()..httpClientAdapter = adapter,
        resolveTimeout: resolveTimeout ?? DohResolver.kResolveTimeout,
      );
      addTearDown(r.close);
      return r;
    }

    SkyConnectionFactory over(
      DohResolver doh,
      _Connects connects, {
      SkyHttpConfig config = const SkyHttpConfig(),
    }) => dohConnectionFactoryOver(doh, config, connects.call);

    _SpyResolver spy(ScriptedAdapter adapter) {
      final _SpyResolver r = _SpyResolver(Dio()..httpClientAdapter = adapter);
      addTearDown(r.close);
      return r;
    }

    test('a connection waits for ready, at most dohReadyGuard', () {
      // The settings arrive after 100 ms: the connection waits for them, and
      // then goes to the address DoH resolved.
      fakeAsync((FakeAsync async) {
        final ScriptedAdapter adapter = ScriptedAdapter()
          ..enqueue(_anAnswerOf('127.0.0.1'));
        final DohResolver doh = scripted(adapter);
        final _Connects connects = _Connects();

        unawaited(over(doh, connects)(_target, null, null));
        async.elapse(const Duration(milliseconds: 100));
        expect(connects.started, isEmpty, reason: 'waiting for the settings');
        expect(adapter.calls, isEmpty);

        doh.apply(_enabled);
        async.elapse(Duration.zero);

        expect(connects.started, <({Object host, int port})>[
          (host: '127.0.0.1', port: 8080),
        ]);
        expect(adapter.calls, hasLength(1));
      });

      // The settings never come: after dohReadyGuard it goes out by host name.
      fakeAsync((FakeAsync async) {
        final ScriptedAdapter adapter = ScriptedAdapter();
        final DohResolver doh = scripted(adapter);
        final _Connects connects = _Connects();
        const Duration guard = Duration(seconds: 1);
        expect(const SkyHttpConfig().dohReadyGuard, guard);

        unawaited(over(doh, connects)(_target, null, null));
        async.elapse(guard - const Duration(milliseconds: 1));
        expect(connects.started, isEmpty, reason: 'still inside the guard');

        async.elapse(const Duration(milliseconds: 1));

        expect(connects.started, <({Object host, int port})>[
          (host: 'skystream.test', port: 8080),
        ]);
        expect(adapter.calls, isEmpty, reason: 'DoH was never asked');
      });
    });

    test('a resolver that stalls falls back to the system resolver after '
        'dohResolveGuard', () {
      fakeAsync((FakeAsync async) {
        final ScriptedAdapter adapter = ScriptedAdapter()
          ..enqueue(ScriptedAnswer.hold(Completer<ScriptedAnswer>()));
        // A resolver that would wait a minute, so that only the guard ends the
        // wait.
        final DohResolver doh = scripted(
          adapter,
          resolveTimeout: const Duration(minutes: 1),
        )..apply(_enabled);
        final _Connects connects = _Connects();
        const Duration guard = Duration(seconds: 6);
        expect(const SkyHttpConfig().dohResolveGuard, guard);

        unawaited(over(doh, connects)(_target, null, null));
        async.elapse(guard - const Duration(milliseconds: 1));
        expect(adapter.calls, hasLength(1), reason: 'DoH was asked');
        expect(connects.started, isEmpty, reason: 'and is being waited for');

        async.elapse(const Duration(milliseconds: 1));

        expect(connects.started, <({Object host, int port})>[
          (host: 'skystream.test', port: 8080),
        ]);
      });
    });

    test('a resolver that was late is used by the connections after it', () {
      // The guard bounds one connection's wait. It does not write DoH off.
      fakeAsync((FakeAsync async) {
        final ScriptedAdapter adapter = ScriptedAdapter()
          ..enqueue(_anAnswerOf('192.0.2.9'));
        final DohResolver doh = scripted(adapter);
        final _Connects connects = _Connects();
        final SkyConnectionFactory connect = over(doh, connects);

        unawaited(connect(_target, null, null));
        async.elapse(const SkyHttpConfig().dohReadyGuard);
        expect(connects.started, <({Object host, int port})>[
          (host: 'skystream.test', port: 8080),
        ]);

        doh.apply(_enabled);
        unawaited(connect(_target, null, null));
        async.elapse(Duration.zero);

        expect(connects.started, <({Object host, int port})>[
          (host: 'skystream.test', port: 8080),
          (host: '192.0.2.9', port: 8080),
        ]);
      });
    });

    test('a resolver that gives up first is not waited for any longer', () {
      // The resolver's own budget (5 s) ends before the guard (6 s) does.
      fakeAsync((FakeAsync async) {
        final ScriptedAdapter adapter = ScriptedAdapter()
          ..enqueue(ScriptedAnswer.hold(Completer<ScriptedAnswer>()));
        final DohResolver doh = scripted(adapter)..apply(_enabled);
        final _Connects connects = _Connects();

        unawaited(over(doh, connects)(_target, null, null));
        async.elapse(DohResolver.kResolveTimeout);

        expect(connects.started, <({Object host, int port})>[
          (host: 'skystream.test', port: 8080),
        ]);
      });
    });

    test('a ready resolver adds no wait', () {
      fakeAsync((FakeAsync async) {
        final ScriptedAdapter adapter = ScriptedAdapter();
        final DohResolver doh = scripted(adapter)..apply(const DohSettings());
        final _Connects connects = _Connects();

        unawaited(over(doh, connects)(_target, null, null));
        async.elapse(Duration.zero);

        expect(connects.started, <({Object host, int port})>[
          (host: 'skystream.test', port: 8080),
        ]);
        expect(async.elapsed, Duration.zero);
        expect(adapter.calls, isEmpty, reason: 'DoH is off');
      });
    });

    test('an address from DoH is connected on the port of the URL', () {
      fakeAsync((FakeAsync async) {
        final ScriptedAdapter adapter = ScriptedAdapter()
          ..enqueue(_anAnswerOf('192.0.2.7'));
        final DohResolver doh = scripted(adapter)..apply(_enabled);
        final _Connects connects = _Connects();

        unawaited(
          over(doh, connects)(
            Uri.parse('https://skystream.test/ok'),
            null,
            null,
          ),
        );
        async.elapse(Duration.zero);

        expect(connects.started, <({Object host, int port})>[
          (host: '192.0.2.7', port: 443),
        ]);
      });
    });

    test('a resolver that fails does not fail the connection', () {
      fakeAsync((FakeAsync async) {
        final DohResolver doh = _BrokenResolver()..apply(_enabled);
        addTearDown(doh.close);
        final _Connects connects = _Connects();
        Object? failure;

        over(doh, connects)(
          _target,
          null,
          null,
        ).then<void>((_) {}, onError: (Object e) => failure = e);
        async.elapse(Duration.zero);

        expect(failure, isNull);
        expect(connects.started, <({Object host, int port})>[
          (host: 'skystream.test', port: 8080),
        ]);
      });
    });

    test('a socket that does not connect fails with a timeout after '
        'socketConnectTimeout', () {
      fakeAsync((FakeAsync async) {
        final DohResolver doh = DohResolver()..apply(const DohSettings());
        addTearDown(doh.close);
        const Duration limit = Duration(seconds: 10);
        expect(const SkyHttpConfig().socketConnectTimeout, limit);
        Object? failure;

        _socketOf(
          dohConnectionFactoryOver(doh, const SkyHttpConfig(), _neverConnects)(
            _target,
            null,
            null,
          ),
        ).then<void>((_) {}, onError: (Object e) => failure = e);
        async.elapse(limit - const Duration(milliseconds: 1));
        expect(failure, isNull, reason: 'still inside the limit');

        async.elapse(const Duration(milliseconds: 1));

        // A SocketException saying so, the kind dio reports as a connection
        // timeout (dart:io raises the same for its own connection timeout).
        expect(
          failure,
          isA<SocketException>().having(
            (e) => e.message,
            'message',
            contains('timed out'),
          ),
        );
      });
    });

    test('a socket that does not connect in time has its attempt '
        'cancelled', () {
      for (final String url in <String>[
        'http://skystream.test/ok',
        'https://skystream.test/ok',
      ]) {
        fakeAsync((FakeAsync async) {
          final DohResolver doh = DohResolver()..apply(const DohSettings());
          addTearDown(doh.close);
          var cancelled = 0;
          Object? failure;

          _socketOf(
            dohConnectionFactoryOver(
              doh,
              const SkyHttpConfig(),
              (Object host, int port) => Future<ConnectionTask<Socket>>.value(
                ConnectionTask.fromSocket(Completer<Socket>().future, () {
                  cancelled++;
                }),
              ),
            )(Uri.parse(url), null, null),
          ).then<void>((_) {}, onError: (Object e) => failure = e);
          async.elapse(
            const SkyHttpConfig().socketConnectTimeout -
                const Duration(milliseconds: 1),
          );
          expect(cancelled, 0, reason: url);

          async.elapse(const Duration(milliseconds: 1));

          expect(
            cancelled,
            1,
            reason: '$url: the attempt is stopped, not left to run on',
          );
          expect(failure, isA<SocketException>(), reason: url);
        });
      }
    });

    test('cancelling a TLS connection cancels the attempt behind it', () {
      fakeAsync((FakeAsync async) {
        final DohResolver doh = DohResolver()..apply(const DohSettings());
        addTearDown(doh.close);
        var cancelled = 0;
        ConnectionTask<Socket>? task;

        dohConnectionFactoryOver(
          doh,
          const SkyHttpConfig(),
          (Object host, int port) => Future<ConnectionTask<Socket>>.value(
            ConnectionTask.fromSocket(Completer<Socket>().future, () {
              cancelled++;
            }),
          ),
        )(Uri.parse('https://skystream.test/ok'), null, null).then(
          (ConnectionTask<Socket> t) => task = t,
        );
        async.elapse(Duration.zero);
        expect(cancelled, 0);

        task!.cancel();

        expect(cancelled, 1);
      });
    });

    test('a connection that is cancelled during its TLS handshake is closed '
        'when that ends', () {
      fakeAsync((FakeAsync async) {
        final DohResolver doh = DohResolver()..apply(const DohSettings());
        addTearDown(doh.close);
        final _Attempts attempts = _Attempts();
        final Completer<Socket> handshake = Completer<Socket>();
        late final ConnectionTask<Socket> task;
        unawaited(
          dohConnectionFactoryOver(
            doh,
            const SkyHttpConfig(),
            attempts.call,
            secure: (Socket socket, {Object? host}) => handshake.future,
          )(Uri.parse('https://skystream.test/ok'), null, null).then(
            (ConnectionTask<Socket> t) => task = t,
          ),
        );
        async.elapse(Duration.zero);
        attempts.all.single.socket.complete(_FakeSocket());
        async.elapse(Duration.zero);

        task.cancel();
        final _FakeSocket secured = _FakeSocket();
        handshake.complete(secured);
        async.elapse(Duration.zero);

        expect(secured.isClosed, isTrue);
      });
    });

    group('an address from DoH', () {
      late ScriptedAdapter adapter;
      late DohResolver doh;
      late _Attempts attempts;

      /// Runs [body] in fake time, with DoH on and [ip] the address of every
      /// name.
      void run(void Function(FakeAsync async) body, {String ip = '192.0.2.7'}) {
        fakeAsync((FakeAsync async) {
          adapter = ScriptedAdapter();
          for (int i = 0; i < 3; i++) {
            adapter.enqueue(_anAnswerOf(ip));
          }
          doh = scripted(adapter)..apply(_enabled);
          attempts = _Attempts();
          body(async);
        });
      }

      /// Opens a connection to [host], for `https` when [secure] makes the
      /// handshake.
      _Connection open(
        FakeAsync async, {
        String host = 'skystream.test',
        Future<Socket> Function(Socket socket, {Object? host})? secure,
      }) {
        final _Connection connection = _Connection();
        dohConnectionFactoryOver(
              doh,
              const SkyHttpConfig(),
              attempts.call,
              secure: secure ?? SecureSocket.secure,
            )(
              Uri.parse('${secure == null ? 'http' : 'https'}://$host/ok'),
              null,
              null,
            )
            .then<void>((ConnectionTask<Socket> task) {
              connection.task = task;
              return task.socket.then((Socket s) => connection.socket = s);
            })
            .catchError((Object e) => connection.failure = e);
        async.elapse(Duration.zero);
        return connection;
      }

      void refuse(FakeAsync async) {
        attempts.all.last.socket.completeError(
          const SocketException('Connection refused'),
        );
        async.elapse(Duration.zero);
      }

      _FakeSocket accept(FakeAsync async, _Attempt attempt) {
        final _FakeSocket socket = _FakeSocket();
        attempt.socket.complete(socket);
        async.elapse(Duration.zero);
        return socket;
      }

      test('that works is all a connection needs', () {
        run((FakeAsync async) {
          final _Connection connection = open(async);

          final _FakeSocket socket = accept(async, attempts.all.single);
          async.elapse(const Duration(minutes: 1));

          expect(connection.socket, same(socket));
          expect(socket.isClosed, isFalse);
          expect(attempts.hosts, <String>['192.0.2.7']);
        });
      });

      test('that refuses is followed by the name at once, and not tried again '
          'for a minute', () {
        run((FakeAsync async) {
          final _Connection connection = open(async);
          refuse(async);
          expect(attempts.hosts, <String>['192.0.2.7', 'skystream.test']);
          final _FakeSocket socket = accept(async, attempts.all.last);
          expect(connection.socket, same(socket));
          expect(socket.isClosed, isFalse);

          async.elapse(
            DohResolver.kNegativeCacheTtl - const Duration(seconds: 1),
          );
          open(async);
          expect(attempts.hosts.skip(2), <String>['skystream.test']);
          accept(async, attempts.all.last);

          async.elapse(const Duration(seconds: 1));
          open(async);
          expect(attempts.hosts.skip(3), <String>['192.0.2.7']);
          expect(adapter.calls, hasLength(2));
        });
      });

      // As where the provider's DNS lies: its own server answers by the name.
      Future<Socket> refusedCertificate(Socket _, {Object? host}) async =>
          throw const HandshakeException('CERTIFICATE_VERIFY_FAILED');

      test('that refuses once is tried again, if who answers by the name has '
          'the wrong certificate', () {
        run((FakeAsync async) {
          final _Connection connection = open(
            async,
            secure: refusedCertificate,
          );
          refuse(async);
          accept(async, attempts.all.last);

          expect(attempts.hosts, <String>['192.0.2.7', 'skystream.test']);
          // The first try's failure, which is an outage and so worth another.
          expect(
            connection.failure,
            isA<SocketException>().having(
              (e) => e.message,
              'message',
              'Connection refused',
            ),
          );

          open(async, secure: refusedCertificate);
          expect(attempts.hosts.last, '192.0.2.7');
        });
      });

      test('that does not answer in time is an outage too, if who answers by '
          'the name has the wrong certificate', () {
        run((FakeAsync async) {
          final _Connection connection = open(
            async,
            secure: refusedCertificate,
          );
          async.elapse(const Duration(seconds: 5));
          accept(async, attempts.all.last);

          expect(
            connection.failure,
            isA<SocketException>().having(
              (e) => e.message,
              'message',
              contains('timed out'),
            ),
          );
        });
      });

      test('that refuses is not tried again for a minute, if the name has the '
          'right certificate', () {
        run((FakeAsync async) {
          Future<Socket> secured(Socket socket, {Object? host}) async => socket;
          final _Connection connection = open(async, secure: secured);
          refuse(async);
          final _FakeSocket socket = accept(async, attempts.all.last);
          expect(connection.socket, same(socket));

          open(async, secure: secured);
          expect(attempts.hosts.skip(2), <String>['skystream.test']);
        });
      });

      test('that does not answer has half of the time, and the name the '
          'rest', () {
        run((FakeAsync async) {
          expect(
            const SkyHttpConfig().socketConnectTimeout,
            const Duration(seconds: 10),
          );
          final _Connection connection = open(async);
          async.elapse(const Duration(milliseconds: 4999));
          expect(attempts.all, hasLength(1));

          async.elapse(const Duration(milliseconds: 1));
          expect(attempts.hosts, <String>['192.0.2.7', 'skystream.test']);
          expect(attempts.all.first.cancels, 1);
          expect(
            accept(async, attempts.all.first).isClosed,
            isTrue,
            reason: 'it comes too late',
          );

          async.elapse(const Duration(milliseconds: 4999));
          expect(connection.failure, isNull);
          async.elapse(const Duration(milliseconds: 1));
          expect(
            connection.failure,
            isA<SocketException>().having(
              (e) => e.message,
              'message',
              contains('timed out'),
            ),
          );
          expect(attempts.all.last.cancels, 1);
          expect(accept(async, attempts.all.last).isClosed, isTrue);
        });
      });

      test('that fails early leaves the name more than half', () {
        run((FakeAsync async) {
          final _Connection connection = open(async);
          async.elapse(const Duration(seconds: 2));
          refuse(async);

          async.elapse(const Duration(milliseconds: 7999));
          expect(connection.failure, isNull);
          async.elapse(const Duration(milliseconds: 1));
          expect(connection.failure, isA<SocketException>());
        });
      });

      test('is not to blame if the name leads nowhere either', () {
        run((FakeAsync async) {
          final _Connection connection = open(async);
          refuse(async);
          const SocketException unknown = SocketException('Failed host lookup');
          attempts.all.last.socket.completeError(unknown);
          async.elapse(Duration.zero);
          expect(connection.failure, unknown);

          open(async);

          expect(attempts.hosts.last, '192.0.2.7');
        });
      });

      test('that leads nowhere is not held against the service', () {
        run((FakeAsync async) {
          for (int i = 0; i < DohResolver.kFailureThreshold; i++) {
            open(async, host: 'h$i.test');
            refuse(async);
            accept(async, attempts.all.last);
          }

          expect(attempts.all, hasLength(DohResolver.kFailureThreshold * 2));
          expect(doh.status, DohStatus.active);
        });
      });

      test('is tried no more once the connection is cancelled, nor is the '
          'name', () {
        run((FakeAsync async) {
          final _Connection connection = open(async);

          connection.task!.cancel();
          expect(attempts.all.single.cancels, 1);
          async.elapse(const Duration(minutes: 1));

          expect(attempts.all, hasLength(1));
          expect(accept(async, attempts.all.single).isClosed, isTrue);
        });
        // An attempt of dart:io's fails when it is cancelled.
        run((FakeAsync async) {
          final _Connection connection = open(async);

          connection.task!.cancel();
          refuse(async);

          expect(attempts.all, hasLength(1));
          expect(connection.failure, isA<SocketException>());
        });
      });

      test('is given up as well if the attempt is still to begin when the '
          'connection is cancelled', () {
        run((FakeAsync async) {
          final Completer<void> beginning = Completer<void>();
          attempts.beginning = beginning.future;
          final _Connection connection = open(async);

          connection.task!.cancel();
          beginning.complete();
          async.elapse(Duration.zero);

          expect(attempts.all.single.cancels, 1);
          expect(accept(async, attempts.all.single).isClosed, isTrue);
        });
      });

      test('leaves the name to be cancelled just the same', () {
        run((FakeAsync async) {
          final _Connection connection = open(async);
          refuse(async);

          connection.task!.cancel();

          expect(attempts.all.last.cancels, 1);
          expect(accept(async, attempts.all.last).isClosed, isTrue);
        });
      });

      test('that blocks the name fails at once, and nothing is tried', () {
        run(ip: '0.0.0.0', (FakeAsync async) {
          final _Connection connection = open(async);

          expect(async.elapsed, Duration.zero);
          expect(
            connection.failure,
            isA<SocketException>().having(
              (e) => e.message,
              'message',
              allOf(contains('Blocked by'), contains('skystream.test')),
            ),
          );
          expect(attempts.all, isEmpty);
        });
      });
    });

    group('an address or localhost is connected to directly', () {
      const Map<String, String> targets = <String, String>{
        'an IPv4 address': 'http://203.0.113.9:8080/ok',
        'a private IPv4 address': 'http://192.168.1.5:8080/ok',
        'the IPv4 loopback address': 'http://127.0.0.1:8080/ok',
        'an IPv6 address': 'http://[2001:db8::1]:8080/ok',
        'the IPv6 loopback address': 'http://[::1]:8080/ok',
        'localhost': 'http://localhost:8080/ok',
        'a name without a dot': 'http://nas:8080/ok',
        'a name that ends in .local': 'http://nas.local:8080/ok',
        'one with its last dot': 'http://nas.local.:8080/ok',
      };

      for (final MapEntry<String, String> target in targets.entries) {
        test('${target.key}: no wait for the settings, no question to '
            'DoH', () {
          fakeAsync((FakeAsync async) {
            final ScriptedAdapter adapter = ScriptedAdapter();
            // The settings have not arrived: a name would wait a second.
            final _SpyResolver doh = spy(adapter);
            final _Connects connects = _Connects();
            final Uri uri = Uri.parse(target.value);

            unawaited(over(doh, connects)(uri, null, null));
            async.elapse(Duration.zero);

            expect(connects.started, <({Object host, int port})>[
              (host: uri.host, port: 8080),
            ]);
            expect(async.elapsed, Duration.zero, reason: 'no wait at all');

            // With DoH on and ready it would answer, and is still not asked.
            doh.apply(_enabled);
            unawaited(over(doh, connects)(uri, null, null));
            async.elapse(Duration.zero);

            expect(connects.started, hasLength(2));
            expect(doh.resolves, 0);
            expect(doh.readyReads, 0);
            expect(doh.enabledReads, 0);
            expect(adapter.calls, isEmpty);
          });
        });
      }

      test('the socket timeout still applies', () {
        for (final String url in <String>[
          'http://127.0.0.1:8080/ok',
          'http://[::1]:8080/ok',
          'http://localhost:8080/ok',
        ]) {
          fakeAsync((FakeAsync async) {
            final _SpyResolver doh = spy(ScriptedAdapter());
            Object? failure;

            _socketOf(
              dohConnectionFactoryOver(
                doh,
                const SkyHttpConfig(),
                _neverConnects,
              )(Uri.parse(url), null, null),
            ).then<void>((_) {}, onError: (Object e) => failure = e);
            async.elapse(
              const SkyHttpConfig().socketConnectTimeout -
                  const Duration(milliseconds: 1),
            );
            expect(failure, isNull, reason: url);

            async.elapse(const Duration(milliseconds: 1));

            expect(
              failure,
              isA<SocketException>().having(
                (e) => e.message,
                'message',
                contains('timed out'),
              ),
              reason: url,
            );
          });
        }
      });

      test('names that only look like an address or one at home still go '
          'through DoH', () {
        for (final String host in <String>[
          'localhost.test',
          'nas.local.test',
          'mylocal.test',
          '127.0.0.1.test',
        ]) {
          fakeAsync((FakeAsync async) {
            final ScriptedAdapter adapter = ScriptedAdapter()
              ..enqueue(_anAnswerOf('192.0.2.9'));
            final DohResolver doh = scripted(adapter)..apply(_enabled);
            final _Connects connects = _Connects();

            unawaited(
              over(doh, connects)(
                Uri.parse('http://$host:8080/ok'),
                null,
                null,
              ),
            );
            async.elapse(Duration.zero);

            expect(connects.started, <({Object host, int port})>[
              (host: '192.0.2.9', port: 8080),
            ], reason: host);
            expect(adapter.calls, hasLength(1), reason: host);
          });
        }
      });
    });

    group('the guards come from the config', () {
      test('dohReadyGuard', () {
        fakeAsync((FakeAsync async) {
          final DohResolver doh = scripted(ScriptedAdapter());
          final _Connects connects = _Connects();
          const SkyHttpConfig config = SkyHttpConfig(
            dohReadyGuard: Duration(seconds: 2),
          );

          unawaited(over(doh, connects, config: config)(_target, null, null));
          async.elapse(const Duration(milliseconds: 1999));
          expect(connects.started, isEmpty);

          async.elapse(const Duration(milliseconds: 1));
          expect(connects.started, hasLength(1));
        });
      });

      test('dohResolveGuard', () {
        fakeAsync((FakeAsync async) {
          final ScriptedAdapter adapter = ScriptedAdapter()
            ..enqueue(ScriptedAnswer.hold(Completer<ScriptedAnswer>()));
          final DohResolver doh = scripted(
            adapter,
            resolveTimeout: const Duration(minutes: 1),
          )..apply(_enabled);
          final _Connects connects = _Connects();
          const SkyHttpConfig config = SkyHttpConfig(
            dohResolveGuard: Duration(seconds: 3),
          );

          unawaited(over(doh, connects, config: config)(_target, null, null));
          async.elapse(const Duration(milliseconds: 2999));
          expect(connects.started, isEmpty);

          async.elapse(const Duration(milliseconds: 1));
          expect(connects.started, hasLength(1));
        });
      });

      test('socketConnectTimeout', () {
        fakeAsync((FakeAsync async) {
          final DohResolver doh = DohResolver()..apply(const DohSettings());
          addTearDown(doh.close);
          const SkyHttpConfig config = SkyHttpConfig(
            socketConnectTimeout: Duration(seconds: 4),
          );
          Object? failure;

          _socketOf(
            dohConnectionFactoryOver(doh, config, _neverConnects)(
              _target,
              null,
              null,
            ),
          ).then<void>((_) {}, onError: (Object e) => failure = e);
          async.elapse(const Duration(milliseconds: 3999));
          expect(failure, isNull);

          async.elapse(const Duration(milliseconds: 1));
          expect(failure, isA<SocketException>());
        });
      });
    });
  });
}
