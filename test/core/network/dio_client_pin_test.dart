/// What `dioClientProvider` does today (v2), pinned before the provider is
/// rebuilt on `sky_net` (plan 1H, task 1H-13). The same cases must pass again
/// once it is: a difference here is a change a caller can see.
///
/// The hosts are reserved `.test` names, which nobody can register. The public
/// suffix list has no rule for `test`, so its default rule makes `example.test`
/// one registrable site, and clearance finds it as it would a real domain.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:dio/io.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_net/sky_net.dart'
    show SkyHttpConfig, kDefaultBrowserUserAgent;
import 'package:sky_test/sky_test.dart';
import 'package:skystream/core/network/clearance/clearance.dart';
import 'package:skystream/core/network/clearance/clearance_solver.dart';
import 'package:skystream/core/network/clearance/clearance_store.dart';
import 'package:skystream/core/network/clearance/site_keys.dart';
import 'package:skystream/core/network/dio_client_provider.dart';

void main() {
  final keys = SiteKeys.parse(
    File('assets/clearance/public_suffix_list.dat').readAsStringSync(),
  );
  const cf = StoredCookie(
    name: 'cf_clearance',
    value: 'v1',
    domain: '.example.test',
    secure: true,
  );
  late TestHttpServer server;
  late ProviderContainer container;
  late ClearanceStore store;
  late _Scripted scripted;

  setUp(() async {
    server = await TestHttpServer.start();
    addTearDown(server.close);
    container = ProviderContainer();
    addTearDown(container.dispose);
    scripted = _Scripted();
    // Clearance is ready, and the client built after it, in every case: the
    // running app's state once `Clearance.init` has finished. `debugUse` cannot
    // be taken back, so it is called here with a store of each case's own.
    // Called only in the cleared-site case, it would leave every case after
    // it in another state than every case before it.
    store = ClearanceStore(clock: () => DateTime(2026, 10, 22, 12));
    Clearance.instance.debugUse(
      store: store,
      siteKeys: keys,
      solver: ClearanceSolver(store: store, siteKeys: keys),
    );
  });

  /// The app's client, closed when the case ends.
  Dio client() {
    final dio = container.read(dioClientProvider);
    addTearDown(() => dio.close(force: true));
    return dio;
  }

  group('dioClientProvider (pinned v2 behaviour)', () {
    test('options: connect 15 s, receive 15 s, browser user agent', () {
      final dio = client();
      expect(dio.options.connectTimeout, const Duration(seconds: 15));
      expect(dio.options.receiveTimeout, const Duration(seconds: 15));
      expect(dio.options.headers['User-Agent'], kDefaultBrowserUserAgent);
    });

    test('pool: idle 5 min, 10 per host, gzip on', () {
      final pool = (client().httpClientAdapter as IOHttpClientAdapter)
          .createHttpClient!();
      addTearDown(() => pool.close(force: true));
      expect(pool.idleTimeout, const Duration(minutes: 5));
      expect(pool.maxConnectionsPerHost, 10);
      expect(pool.autoUncompress, isTrue);
    });

    test(
      'on the wire: browser agent, gzip accepted, gzip body decoded',
      () async {
        server.route('/j', (r) async {
          final body = gzip.encode(utf8.encode('{"a":1}'));
          r.response.headers
            ..contentType = ContentType.json
            ..set('content-encoding', 'gzip');
          r.response.contentLength = body.length;
          r.response.add(body);
          await r.response.close();
        });
        final res = await client().get<dynamic>('${server.base}j');
        expect(res.data, {'a': 1});
        expect(
          server.requests.single.headers['user-agent'],
          kDefaultBrowserUserAgent,
        );
        expect(
          server.requests.single.headers['accept-encoding'],
          contains('gzip'),
        );
      },
    );

    test(
      'decoding: JSON map, text/plain JSON stays a String, empty JSON is null',
      () async {
        server
          ..route('/map', (r) => _reply(r, ContentType.json, '{"a":1}'))
          ..route('/text', (r) => _reply(r, ContentType.text, '{"a":1}'))
          ..route('/empty', (r) => _reply(r, ContentType.json, ''));
        final dio = client();
        expect((await dio.get<dynamic>('${server.base}map')).data, {'a': 1});
        expect((await dio.get<dynamic>('${server.base}text')).data, '{"a":1}');
        expect((await dio.get<dynamic>('${server.base}empty')).data, isNull);
      },
    );

    test('a cleared site carries its clearance cookie and agent', () async {
      store.recordSolve(
        'example.test',
        cookies: [cf],
        agent: 'Agent',
        url: 'https://w1.example.test/',
      );
      scripted.enqueue(200);
      final dio = client()..httpClientAdapter = scripted;
      await dio.get<dynamic>('https://w1.example.test/a.json');
      expect(scripted.calls.single.headers['Cookie'], 'cf_clearance=v1');
      expect(scripted.calls.single.headers['User-Agent'], 'Agent');
    });

    test('no retry: a 503 reaches the network once', () async {
      // The 200 is what a client that retried would be given.
      scripted
        ..enqueue(503)
        ..enqueue(200);
      final dio = client()..httpClientAdapter = scripted;
      await expectLater(
        dio.get<dynamic>('https://w1.example.test/a.json'),
        throwsA(
          isA<DioException>().having(
            (e) => e.response?.statusCode,
            'status',
            503,
          ),
        ),
      );
      expect(scripted.calls, hasLength(1));
    });

    test(
      'no coalescing: two identical GETs in flight reach the network twice',
      () async {
        // Neither is answered until both have been sent, so the two overlap.
        final gate = Completer<void>();
        scripted
          ..enqueue(200, after: gate.future)
          ..enqueue(200, after: gate.future);
        final dio = client()..httpClientAdapter = scripted;
        final first = dio.get<dynamic>('https://w1.example.test/a.json');
        final second = dio.get<dynamic>('https://w1.example.test/a.json');
        await pumpEventQueue();
        // Both have reached the network and neither has been answered.
        expect(scripted.calls, hasLength(2));
        gate.complete();
        await Future.wait([first, second]);
        expect(scripted.calls, hasLength(2));
      },
    );

    // The header comes from dio's own `ImplyContentTypeInterceptor`, which
    // Trakt's token calls rely on: they post Map bodies and set no type.
    test('a Map body goes out as JSON', () async {
      server.route('/post', (r) => r.response.close());
      await client().post<dynamic>('${server.base}post', data: {'a': 1});
      expect(
        server.requests.single.headers['content-type'],
        startsWith('application/json'),
      );
    });

    // Only an empty JSON body is null (see the decoding case).
    test('an empty text body and a 204 decode to the empty string', () async {
      server
        ..route('/blank', (r) => _reply(r, ContentType.text, ''))
        ..route('/nocontent', (r) async {
          r.response.statusCode = HttpStatus.noContent;
          await r.response.close();
        });
      final dio = client();
      expect((await dio.get<dynamic>('${server.base}blank')).data, '');
      expect((await dio.get<dynamic>('${server.base}nocontent')).data, '');
    });

    // Extensions send their own agent with a request, and a CDN may tie a
    // stream to the agent that resolved it.
    test('a per-request User-Agent wins over the default', () async {
      server.route('/ua', (r) => r.response.close());
      await client().get<dynamic>(
        '${server.base}ua',
        options: Options(headers: {'User-Agent': 'Plugin/1'}),
      );
      expect(server.requests.single.headers['user-agent'], 'Plugin/1');
    });

    test(
      'an https request starts a TLS handshake that names the host',
      () async {
        // A peer that is no TLS server: it keeps the first bytes it is sent and
        // hangs up, so the request is expected to fail.
        final peer = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
        final accepted = <Socket>[];
        addTearDown(() async {
          for (final socket in accepted) {
            socket.destroy();
          }
          await peer.close();
        });
        final firstBytes = Completer<List<int>>();
        peer.listen((socket) {
          accepted.add(socket);
          socket.listen((data) {
            if (!firstBytes.isCompleted) firstBytes.complete(data);
            socket.destroy();
          }, onError: (Object _) {});
        });
        await expectLater(
          client().get<dynamic>('https://localhost:${peer.port}/ok'),
          throwsA(isA<DioException>()),
        );
        expect(firstBytes.isCompleted, isTrue, reason: 'the peer got no bytes');
        final bytes = await firstBytes.future;
        // 0x16 opens a TLS handshake record; plain HTTP would open with "GET ".
        expect(bytes.first, 0x16);
        // The ClientHello carries the server name in the clear.
        expect(latin1.decode(bytes), contains('localhost'));
      },
    );

    // Added in 1H-13. The two constants outlive the inline client that used
    // them; the client's values now come from the config, so the constants
    // are pinned to it.
    test('the constants agree with the config', () {
      expect(kDioConnectTimeout, SkyHttpConfig.v2Compatible.connectTimeout);
      expect(kDohResolveGuard, SkyHttpConfig.v2Compatible.dohResolveGuard);
    });
  });
}

/// Answers [request] with [body] as [type], its length declared.
Future<void> _reply(HttpRequest request, ContentType type, String body) async {
  final bytes = utf8.encode(body);
  request.response
    ..headers.contentType = type
    ..contentLength = bytes.length
    ..add(bytes);
  await request.response.close();
}

/// A minimal adapter: it records each call's options and plays the answers
/// queued for it, in order. Task 1H-5 adds the shared `ScriptedAdapter` to
/// `sky_test`; this stands in until then.
class _Scripted implements HttpClientAdapter {
  /// The options of every call that reached the adapter, in order.
  final List<RequestOptions> calls = [];
  final List<({int status, Future<void>? after})> _answers = [];

  /// Queues an answer: [status] with an empty JSON object. The call that meets
  /// it is held until [after] completes.
  void enqueue(int status, {Future<void>? after}) =>
      _answers.add((status: status, after: after));

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    calls.add(options);
    if (_answers.isEmpty) {
      throw StateError(
        'No answer is queued for ${options.method} ${options.uri}.',
      );
    }
    final answer = _answers.removeAt(0);
    await answer.after;
    return ResponseBody.fromString(
      '{}',
      answer.status,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}
