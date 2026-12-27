// The app's plugin HTTP (plan 2D-13): AppExtensionHttp over the app's client,
// against a real server on the loopback interface (sky_test's
// TestHttpServer).
//
// The client is `createSkyDio` over the default config, as skyDioProvider
// builds the app's own, with the root's recording clearance hook, which notes
// what the clearance interceptor would read: the whole stack (coalescing, the
// clearance gate, retry) is the app's. v2's three cap tests (audit W24) run
// here on real bytes on a socket: a body past the 8 MB cap is refused without
// being transferred.
//
// Plan 2E's options (Ruling 2E-4) run here too: what a Nuvio run's requests
// will meet. The check-wait signal (Ruling 2E-3) has its own file,
// app_extension_http_check_wait_test.dart.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:dio/io.dart' show IOHttpClientAdapter;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart'
    show ExtensionId, ExtensionSystem, TmdbConfig;
import 'package:sky_extensions/sky_extensions.dart'
    show
        CallPriority,
        CallScope,
        CatalogErrorKind,
        CatalogFault,
        CatalogFaultCode,
        CatalogFetcher,
        CatalogUnreachable,
        ExtensionHttpException,
        ExtensionHttpReason,
        ExtensionHttpRequest,
        LaneLimits,
        LaneScheduler,
        kExtensionHttpHeadBytes,
        kExtensionHttpMaxBytes;
import 'package:sky_net/sky_net.dart'
    show DohBlockedException, SkyHttpConfig, SkyNetExtra, createSkyDio;
import 'package:sky_test/sky_test.dart'
    show LoopbackOnly, ScriptedAdapter, ScriptedAnswer, TestHttpServer;
import 'package:skystream/common/extensions/app_clearance_access.dart';
import 'package:skystream/common/extensions/app_extension_http.dart';
import 'package:skystream/core/network/clearance/clearance_interceptor.dart'
    show ClearanceExtra;

import '../../support/recording_clearance_hook.dart';

const _mib = 1024 * 1024;
const _chunk = 512 * 1024;

void main() {
  late TestHttpServer server;
  late Dio dio;
  late RecordingClearanceHook hook;
  late AppExtensionHttp http;

  /// Released at the end of each test: what a route holds back.
  late Completer<void> released;

  setUp(() async {
    server = await TestHttpServer.start();
    hook = RecordingClearanceHook();
    dio = createSkyDio(const SkyHttpConfig(), clearance: hook);
    _goDirect(dio);
    http = AppExtensionHttp(() => dio);
    released = Completer<void>();
  });

  tearDown(() async {
    if (!released.isCompleted) released.complete();
    dio.close(force: true);
    await server.close();
  });

  /// A request for [path] on the server, as the bridge hands one over.
  ExtensionHttpRequest request(
    String path, {
    String method = 'GET',
    Map<String, String> headers = const {},
    String? body,
    bool personWaiting = false,
    String? checkSource,
    bool retried = false,
    Duration? timeout,
    bool followRedirects = true,
    bool cutAtCap = false,
    int? mediaMaxBytes,
  }) => ExtensionHttpRequest(
    method: method,
    url: server.base.resolve(path.substring(1)),
    headers: headers,
    body: body,
    personWaiting: personWaiting,
    checkSource: checkSource,
    retried: retried,
    timeout: timeout,
    followRedirects: followRedirects,
    cutAtCap: cutAtCap,
    mediaMaxBytes: mediaMaxBytes,
  );

  /// Answers [path] with [text], as HTML, and status [status].
  void page(String path, String text, {int status = 200}) =>
      server.route(path, (request) async {
        request.response
          ..statusCode = status
          ..headers.contentType = ContentType.html
          ..write(text);
        await request.response.close();
      });

  // The bodies are far bigger than what the loopback's buffers take in before
  // a hang-up reaches the server (some 30 MiB on a Mac), so a client that
  // drains a body, rather than hanging up, is seen.
  group("the 8 MB cap (v2's, audit W24), on a socket", () {
    test(
      'a body past the cap, with no declared length, is cut off '
      'mid-stream: the client hangs up, and the rest is never sent',
      () async {
        final sent = _Sender();
        // 256 MiB that end with the connection: a video address the plugin
        // took for a page.
        server.route('/video', (request) => sent.serve(request, chunks: 512));
        await expectLater(
          http.send(request('/video'), scope: CallScope()),
          throwsA(
            isA<ExtensionHttpException>().having(
              (e) => e.message,
              'message',
              contains('over the $kExtensionHttpMaxBytes-byte limit'),
            ),
          ),
        );
        await sent.done.timeout(const Duration(seconds: 10));
        expect(
          sent.hungUp,
          isTrue,
          reason: 'all ${sent.chunks} of 512 chunks went out: it was drained',
        );
        expect(sent.chunks, lessThan(512));
        expect(sent.chunks, greaterThanOrEqualTo(16), reason: 'up to the cap');
      },
    );

    test('a declared length past the cap is refused before the body is read: '
        'the client hangs up at the headers', () async {
      final sent = _Sender();
      server.route(
        '/huge',
        (request) => sent.serve(request, chunks: 512, declared: 256 * _mib),
      );
      await expectLater(
        http.send(request('/huge'), scope: CallScope()),
        throwsA(
          isA<ExtensionHttpException>().having(
            (e) => e.message,
            'message',
            contains('Content-Length: ${256 * _mib}'),
          ),
        ),
      );
      await sent.done.timeout(const Duration(seconds: 10));
      expect(
        sent.hungUp,
        isTrue,
        reason: 'all ${sent.chunks} of 512 chunks went out: it was drained',
      );
      expect(sent.chunks, lessThan(512));
    });

    test('a body exactly at the cap is delivered, as bytes that cross to the '
        'worker, with its first 16 KiB kept aside as its head', () async {
      final bytes = Uint8List(kExtensionHttpMaxBytes);
      for (var i = 0; i < bytes.length; i += 4093) {
        bytes[i] = i % 251;
      }
      server.route('/exact', (request) async {
        request.response
          ..contentLength = bytes.length
          ..add(bytes);
        await request.response.close();
      });
      final response = await http.send(request('/exact'), scope: CallScope());
      final body = response.body.materialize().asUint8List();
      expect(body, bytes);
      expect(response.head, bytes.sublist(0, kExtensionHttpHeadBytes));
      expect(response.truncated, isFalse);
    });
  });

  group("plan 2E's options (Ruling 2E-4), on a socket", () {
    test('a request that follows no redirect gets the 3xx back, with its '
        'location, and never asks where it points', () async {
      page('/page', 'the page');
      server.route('/moved', (request) async {
        await request.response.redirect(server.base.resolve('page'));
      });
      final response = await http.send(
        request('/moved', followRedirects: false),
        scope: CallScope(),
      );
      expect(response.statusCode, HttpStatus.movedTemporarily);
      expect(response.headers['location'], ['${server.base.resolve('page')}']);
      expect(response.finalUrl, server.base.resolve('moved'));
      expect(server.requests.map((sent) => sent.path), ['/moved']);
    });

    test('a request cut at its cap gets the first 8 MiB of a 9 MiB body, '
        'marked truncated, where it would fail: the length it declares is '
        'no refusal', () async {
      final bytes = Uint8List(9 * _mib);
      for (var i = 0; i < bytes.length; i += 4093) {
        bytes[i] = i % 251;
      }
      server.route('/nine', (request) async {
        request.response
          ..contentLength = bytes.length
          ..add(bytes);
        try {
          await request.response.close();
        } on Object {
          // The client hung up at its cap.
        }
      });
      final response = await http.send(
        request('/nine', cutAtCap: true),
        scope: CallScope(),
      );
      expect(response.truncated, isTrue);
      expect(
        response.body.materialize().asUint8List(),
        bytes.sublist(0, kExtensionHttpMaxBytes),
      );
      expect(response.head, bytes.sublist(0, kExtensionHttpHeadBytes));
    });

    // As the refusal's test above: the body is far bigger than what the
    // loopback's buffers take in before a hang-up reaches the server.
    test('a request cut at its cap hangs up there, as one refused at it does: '
        'the rest of the body is never sent', () async {
      final sent = _Sender();
      server.route('/video', (request) => sent.serve(request, chunks: 512));
      final response = await http.send(
        request('/video', cutAtCap: true),
        scope: CallScope(),
      );
      expect(response.truncated, isTrue);
      expect(response.body.materialize().lengthInBytes, kExtensionHttpMaxBytes);
      await sent.done.timeout(const Duration(seconds: 10));
      expect(
        sent.hungUp,
        isTrue,
        reason: 'all ${sent.chunks} of 512 chunks went out: it was drained',
      );
      expect(sent.chunks, lessThan(512));
    });

    test('a media cap cuts a video at 1 MiB, and lets an HTML page through '
        'whole', () async {
      final body = Uint8List(3 * _mib);
      for (final (path, type) in [
        ('/video', ContentType('video', 'mp4')),
        ('/page', ContentType.html),
      ]) {
        server.route(path, (request) async {
          request.response
            ..headers.contentType = type
            ..add(body);
          try {
            await request.response.close();
          } on Object {
            // The client hung up at its cap.
          }
        });
      }
      final video = await http.send(
        request('/video', cutAtCap: true, mediaMaxBytes: _mib),
        scope: CallScope(),
      );
      expect(video.truncated, isTrue);
      expect(video.body.materialize().lengthInBytes, _mib);
      final page = await http.send(
        request('/page', cutAtCap: true, mediaMaxBytes: _mib),
        scope: CallScope(),
      );
      expect(page.truncated, isFalse);
      expect(page.body.materialize().lengthInBytes, 3 * _mib);
    });

    test('a request that never reached its host says so, and one that timed '
        'out does not', () async {
      // A port that nothing listens on.
      final closed = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      final port = closed.port;
      await closed.close();
      await expectLater(
        http.send(
          ExtensionHttpRequest(
            method: 'GET',
            url: Uri.parse('http://127.0.0.1:$port/page'),
            headers: const {},
          ),
          scope: CallScope(),
        ),
        throwsA(
          isA<ExtensionHttpException>().having(
            (e) => e.connectionFailed,
            'connectionFailed',
            isTrue,
          ),
        ),
      );
      server.route('/broken', (request) async {
        final socket = await request.response.detachSocket(writeHeaders: false);
        socket.destroy();
      });
      await expectLater(
        http.send(request('/broken'), scope: CallScope()),
        throwsA(
          isA<ExtensionHttpException>().having(
            (e) => e.connectionFailed,
            'connectionFailed',
            isTrue,
          ),
        ),
      );
      server.route('/hang', (request) async {
        await released.future;
        try {
          await request.response.close();
        } on Object {
          // The client is gone.
        }
      });
      await expectLater(
        http.send(
          request('/hang', timeout: const Duration(milliseconds: 200)),
          scope: CallScope(),
        ),
        throwsA(
          isA<ExtensionHttpException>()
              .having(
                (e) => e.message,
                'message',
                'DioException [receive timeout]',
              )
              .having((e) => e.connectionFailed, 'connectionFailed', isFalse),
        ),
      );
    });

    // Ruling 2E-26: the app's client sets no `validateCertificate`, so dio
    // never raises its own `badCertificate`. dart:io refuses the certificate
    // in the TLS handshake, and v2 sent any HandshakeException once more.
    test('a certificate the client refuses fails the TLS handshake, which '
        'counts as never reaching the host', () async {
      final security = SecurityContext(withTrustedRoots: false)
        ..useCertificateChainBytes(utf8.encode(_selfSignedCert))
        ..usePrivateKeyBytes(utf8.encode(_selfSignedKey));
      final impostor = await HttpServer.bindSecure(
        InternetAddress.loopbackIPv4,
        0,
        security,
      );
      addTearDown(() => impostor.close(force: true));
      final reached = <String>[];
      impostor.listen(
        (request) {
          reached.add(request.uri.path);
          request.response.write('the page');
          unawaited(request.response.close());
        },
        // The refused handshake surfaces here as an error of the server's
        // stream: left unhandled, it would fail the test for the wrong reason.
        onError: (Object _) {},
      );
      await expectLater(
        http.send(
          ExtensionHttpRequest(
            method: 'GET',
            url: Uri.parse('https://127.0.0.1:${impostor.port}/page'),
            headers: const {},
          ),
          scope: CallScope(),
        ),
        throwsA(
          isA<ExtensionHttpException>()
              .having(
                (e) => e.message,
                'message',
                'DioException [unknown]: HandshakeException',
              )
              .having((e) => e.connectionFailed, 'connectionFailed', isTrue),
        ),
      );
      expect(reached, isEmpty, reason: 'the handshake failed first');
    });

    // Plan 6C-R5: what a person can do differs, so the four are told apart.
    // dart:io refuses such a host before it asks anybody, and with an error
    // that says nothing of a host: the port has no reason for it.
    test('words typed as an address are told as no address by a catalog, and '
        'an address of a file as the file\'s fault', () async {
      final url = Uri.parse('https://two words.invalid/manifest.json');
      final scheduler = LaneScheduler(
        limits: const LaneLimits(js: 1, cloudstream: 1, http: 2),
      );
      addTearDown(scheduler.close);
      final fetcher = CatalogFetcher(
        http: http,
        scheduler: scheduler,
        clearance: const AppClearanceAccess(),
      );
      for (final (typed, code) in [
        (true, CatalogFaultCode.badAddress),
        (false, CatalogFaultCode.broken),
      ]) {
        try {
          await IOOverrides.runWithIOOverrides(
            () => fetcher.fetch(
              url,
              source: ExtensionId(ExtensionSystem.nuvio, '$url'),
              maxBytes: 1024,
              priority: CallPriority.onScreen,
              scope: CallScope(),
              typed: typed,
            ),
            _LooksUp(url.host),
          );
          fail('it was answered');
        } on CatalogUnreachable catch (error) {
          expect(error.message, contains('FormatException'));
          expect(
            error.fault,
            CatalogFault(kind: CatalogErrorKind.unreachable, code: code),
          );
        }
      }
    });

    test('a failure says why: no such host, no connection, no answer in time, '
        'or no safe connection', () async {
      // No resolver asks anybody for a name with a label of 64 letters.
      final nobody = Uri.parse('http://${'a' * 64}.invalid/page');
      final sockets = _LooksUp(nobody.host);
      Future<ExtensionHttpException> failing(
        Uri url, {
        Duration? timeout,
      }) async {
        try {
          await IOOverrides.runWithIOOverrides(
            () => http.send(
              ExtensionHttpRequest(
                method: 'GET',
                url: url,
                headers: const {},
                timeout: timeout,
              ),
              scope: CallScope(),
            ),
            sockets,
          );
        } on ExtensionHttpException catch (error) {
          return error;
        }
        fail('it was answered');
      }

      /// A port whose server does [meet] with each connection.
      Future<int> port(void Function(Socket socket) meet) async {
        final met = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
        addTearDown(met.close);
        met.listen(meet);
        return met.port;
      }

      expect((await failing(nobody)).reason, ExtensionHttpReason.noHost);

      final closed = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      final unheard = closed.port;
      await closed.close();
      expect(
        (await failing(Uri.parse('http://127.0.0.1:$unheard/page'))).reason,
        ExtensionHttpReason.refused,
      );

      // A server that reads the request and hangs up, over http and in the
      // middle of the TLS handshake, which is how some networks block a site.
      final hangsUp = await port(
        (socket) => socket.listen((_) => socket.destroy(), onError: (_) {}),
      );
      for (final scheme in ['http', 'https']) {
        expect(
          (await failing(Uri.parse('$scheme://127.0.0.1:$hangsUp/p'))).reason,
          ExtensionHttpReason.refused,
          reason: scheme,
        );
      }

      // One that hangs up in the middle of its answer.
      final breaksOff = await port(
        (socket) => socket.listen((_) async {
          socket.write('HTTP/1.1 200 OK\r\nContent-Length: 100\r\n\r\nhalf');
          await socket.flush();
          socket.destroy();
        }, onError: (_) {}),
      );
      expect(
        (await failing(Uri.parse('http://127.0.0.1:$breaksOff/p'))).reason,
        ExtensionHttpReason.refused,
      );

      // One that says nothing.
      final silent = await port((socket) {
        socket.listen((_) {}, onError: (_) {});
      });
      expect(
        (await failing(
          Uri.parse('http://127.0.0.1:$silent/p'),
          timeout: const Duration(milliseconds: 200),
        )).reason,
        ExtensionHttpReason.timeout,
      );

      // One that speaks no TLS, and one whose certificate nobody trusts.
      final plain = await port(
        (socket) => socket.listen(
          (_) => socket.write('HTTP/1.1 400 Bad Request\r\n\r\n'),
          onError: (_) {},
        ),
      );
      final impostor = await HttpServer.bindSecure(
        InternetAddress.loopbackIPv4,
        0,
        SecurityContext(withTrustedRoots: false)
          ..useCertificateChainBytes(utf8.encode(_selfSignedCert))
          ..usePrivateKeyBytes(utf8.encode(_selfSignedKey)),
      );
      addTearDown(() => impostor.close(force: true));
      impostor.listen((_) {}, onError: (Object _) {});
      for (final unsafe in [plain, impostor.port]) {
        expect(
          (await failing(Uri.parse('https://127.0.0.1:$unsafe/p'))).reason,
          ExtensionHttpReason.insecure,
        );
      }

      // A redirect to another host that fails: that one is named, not the one
      // that was asked.
      for (final (path, to, reason) in [
        (
          '/to-closed',
          'http://localhost:$unheard/x',
          ExtensionHttpReason.refused,
        ),
        (
          '/to-hang-up',
          'http://localhost:$hangsUp/x',
          ExtensionHttpReason.refused,
        ),
        ('/to-nobody', '$nobody', ExtensionHttpReason.noHost),
      ]) {
        server.route(path, (request) async {
          await request.response.redirect(Uri.parse(to));
        });
        final error = await failing(server.base.resolve(path));
        expect(error.reason, reason, reason: path);
        expect(error.host, Uri.parse(to).host, reason: path);
        expect('$error', isNot(contains(Uri.parse(to).host)));
      }

      // An answer that leads round in a circle is none of the four.
      server.route('/round', (request) async {
        await request.response.redirect(server.base.resolve('round'));
      });
      expect(
        (await failing(server.base.resolve('round'))).reason,
        ExtensionHttpReason.other,
      );
    });

    // SkyStream's bridge and Stremio's fetcher name none of the options.
    test('a request that names none of them goes byte for byte as it went '
        'before them, asking dio for what it asked then', () async {
      final raw = await _RawServer.start();
      addTearDown(raw.close);
      final seen = <RequestOptions>[];
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            seen.add(options);
            handler.next(options);
          },
        ),
      );
      final url = raw.base.resolve('search?q=1');
      const headers = {
        'User-Agent': 'Agent/1.0',
        'Content-Type': 'application/x-www-form-urlencoded',
        'Accept-Encoding': 'identity',
        'Cookie': 'session=1',
      };
      // What AppExtensionHttp asked of dio for this request before plan 2E.
      final before = await dio.request<ResponseBody>(
        '$url',
        data: 'a=1&b=two',
        options: Options(
          method: 'POST',
          headers: headers,
          responseType: ResponseType.stream,
          validateStatus: (_) => true,
          followRedirects: true,
          sendTimeout: const Duration(seconds: 15),
          receiveTimeout: const Duration(seconds: 15),
          extra: {
            ClearanceExtra.personWaiting: false,
            ClearanceExtra.source: 'js:com_a',
            SkyNetExtra.noRetry: true,
          },
        ),
      );
      await before.data!.stream.drain<void>();
      await http.send(
        ExtensionHttpRequest(
          method: 'POST',
          url: url,
          headers: headers,
          body: 'a=1&b=two',
          checkSource: 'js:com_a',
        ),
        scope: CallScope(),
      );
      final [then, now] = raw.requests;
      expect(now, then);
      expect(latin1.decode(now), startsWith('POST /search?q=1 HTTP/1.1'));
      final [asked, sent] = seen;
      expect(sent.extra, asked.extra);
      expect(
        [
          sent.method,
          sent.followRedirects,
          sent.maxRedirects,
          sent.sendTimeout,
          sent.receiveTimeout,
          sent.responseType,
          sent.headers,
        ],
        [
          asked.method,
          asked.followRedirects,
          asked.maxRedirects,
          asked.sendTimeout,
          asked.receiveTimeout,
          asked.responseType,
          asked.headers,
        ],
      );
    });

    // dio opens the request, then sets its headers, and aborts an opened
    // request only on a cancel (dio-5.11.1 io_adapter.dart:80-111). A header
    // dart:io refuses failed the request there with its connection still held,
    // one of the client's connections to the host (Ruling 2E-39). As many such
    // failures as the client has connections to a host take them all, so the
    // count is the client's own, whatever its default becomes (Ruling 2E-45).
    test('a request that fails before an answer gives its connection back, '
        'its failure told as it came: after as many refused for a header as '
        'the client holds connections to a host, an ordinary one to the same '
        'host answers at once', () async {
      page('/ok', 'ok');
      for (var i = 0; i < const SkyHttpConfig().maxConnectionsPerHost; i++) {
        await expectLater(
          http.send(
            request('/ok', headers: const {'X-Bad': 'välue'}),
            scope: CallScope(),
          ),
          throwsA(
            isA<ExtensionHttpException>()
                .having(
                  (e) => e.message,
                  'message',
                  'DioException [unknown]: FormatException',
                )
                .having((e) => e.connectionFailed, 'connectionFailed', isFalse),
          ),
        );
      }
      final answer = await http
          .send(request('/ok'), scope: CallScope())
          .timeout(const Duration(seconds: 5));
      expect(answer.statusCode, 200);
      expect(utf8.decode(answer.head), 'ok');
      expect(server.requests.where((sent) => sent.path == '/ok'), hasLength(1));
    });

    // dio gives a text body that names no type `application/json`; v2's Nuvio
    // client, dart:io's, sent none (Ruling 2E-37).
    test('a request that implies no type sends its text body with none, '
        'byte for byte; left at its default, the type dio implies goes as '
        'today, and a type the request names goes either way', () async {
      final bodies = <String>[];
      server.route('/echo', (request) async {
        bodies.add(await utf8.decoder.bind(request).join());
        request.response.write('ok');
        await request.response.close();
      });
      ExtensionHttpRequest post({
        Map<String, String> headers = const {},
        bool impliedContentType = true,
      }) => ExtensionHttpRequest(
        method: 'POST',
        url: server.base.resolve('echo'),
        headers: headers,
        body: 'a=1 é',
        impliedContentType: impliedContentType,
      );
      await http.send(post(), scope: CallScope());
      await http.send(post(impliedContentType: false), scope: CallScope());
      await http.send(
        post(
          headers: const {'Content-Type': 'text/plain'},
          impliedContentType: false,
        ),
        scope: CallScope(),
      );
      final [implied, none, named] = [
        for (final sent in server.requests)
          if (sent.path == '/echo') sent,
      ];
      expect(implied.headers['content-type'], 'application/json');
      expect(none.headers.containsKey('content-type'), isFalse);
      expect(none.headers['content-length'], '${utf8.encode('a=1 é').length}');
      expect(named.headers['content-type'], 'text/plain');
      expect(bodies, ['a=1 é', 'a=1 é', 'a=1 é']);
    });
  });

  group('only a web address is sent (Rulings 2E-47 and 2E-48)', () {
    test('a scheme outside any block-list, or an address with no host, fails '
        'before anything is sent', () async {
      var asked = 0;
      server.route('/', (request) async {
        asked++;
        await request.response.close();
      });
      for (final address in [
        'ws://${server.base.authority}/',
        'gopher://${server.base.authority}/',
        'file:///etc/hosts',
        'ftp://${server.base.authority}/',
        'data:text/plain,x',
        'javascript:alert(1)',
        'http:///no-host',
      ]) {
        await expectLater(
          http.send(
            ExtensionHttpRequest(
              method: 'GET',
              url: Uri.parse(address),
              headers: const {},
            ),
            scope: CallScope(),
          ),
          throwsA(
            isA<ExtensionHttpException>().having(
              (failure) => failure.message,
              'message',
              'the address is no web address',
            ),
          ),
          reason: address,
        );
      }
      expect(asked, 0);
      expect(hook.extras, isEmpty, reason: 'none reached the client');
      // An http address in upper case is one.
      final answer = await http.send(
        ExtensionHttpRequest(
          method: 'GET',
          url: Uri.parse('HTTP://${server.base.authority}/'),
          headers: const {},
        ),
        scope: CallScope(),
      );
      expect(answer.statusCode, 200);
      expect(asked, 1);
    });
  });

  group('what the plugin is given back', () {
    test('every status is an answer, with its body: never a failure', () async {
      for (final status in [200, 404, 500, 503]) {
        page('/s$status', 'status $status', status: status);
        final response = await http.send(
          request('/s$status'),
          scope: CallScope(),
        );
        expect(response.statusCode, status);
        expect(
          utf8.decode(response.body.materialize().asUint8List()),
          'status $status',
        );
      }
    });

    test(
      'redirects are followed, and the answer says where it ended, also after '
      'one that names a path alone',
      () async {
        page('/page', 'the page');
        for (final to in [server.base.resolve('page'), Uri.parse('/page')]) {
          server.route('/moved', (request) async {
            await request.response.redirect(to);
          });
          final response = await http.send(
            request('/moved'),
            scope: CallScope(),
          );
          expect(response.statusCode, 200);
          expect(response.finalUrl, server.base.resolve('page'));
          expect(utf8.decode(response.head), 'the page');
        }
      },
    );

    test('each header comes back with every value: two cookies set stay '
        'two', () async {
      server.route('/cookies', (request) async {
        request.response.headers
          ..add('set-cookie', 'a=1; Path=/')
          ..add('set-cookie', 'b=2; Path=/')
          ..set('x-thing', 'yes');
        await request.response.close();
      });
      final response = await http.send(request('/cookies'), scope: CallScope());
      expect(response.headers['set-cookie'], ['a=1; Path=/', 'b=2; Path=/']);
      expect(response.headers['x-thing'], ['yes']);
    });

    test('the request goes as the bridge made it: its method, its headers and '
        'its body', () async {
      server.route('/echo', (request) async {
        final body = await utf8.decoder.bind(request).join();
        request.response.write(
          jsonEncode({
            'method': request.method,
            'agent': request.headers.value('user-agent'),
            'thing': request.headers.value('x-thing'),
            'type': request.headers.value('content-type'),
            'encoding': request.headers.value('accept-encoding'),
            'body': body,
          }),
        );
        await request.response.close();
      });
      final response = await http.send(
        request(
          '/echo',
          method: 'POST',
          headers: const {
            'User-Agent': 'Agent/1.0',
            'X-Thing': 'yes',
            'Content-Type': 'application/x-www-form-urlencoded',
            'Accept-Encoding': 'identity',
          },
          body: 'a=1&b=two',
        ),
        scope: CallScope(),
      );
      expect(
        jsonDecode(utf8.decode(response.body.materialize().asUint8List())),
        {
          'method': 'POST',
          'agent': 'Agent/1.0',
          'thing': 'yes',
          'type': 'application/x-www-form-urlencoded',
          'encoding': 'identity',
          'body': 'a=1&b=two',
        },
      );
    });
  });

  test("a failure's text is a label the plugin reads: the head of v2's, dio's "
      'kind of failure, and the type of its cause, never an address or a '
      'port', () async {
    // A port that nothing listens on.
    final closed = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    final port = closed.port;
    await closed.close();
    final refused = ExtensionHttpRequest(
      method: 'GET',
      url: Uri.parse('http://127.0.0.1:$port/page'),
      headers: const {},
    );
    await expectLater(
      http.send(refused, scope: CallScope()),
      throwsA(
        isA<ExtensionHttpException>().having(
          (e) => e.message,
          'message',
          'DioException [connection error]: SocketException',
        ),
      ),
    );
    server.route('/broken', (request) async {
      final socket = await request.response.detachSocket(writeHeaders: false);
      socket.destroy();
    });
    await expectLater(
      http.send(request('/broken'), scope: CallScope()),
      throwsA(
        isA<ExtensionHttpException>().having(
          (e) => e.message,
          'message',
          allOf(
            startsWith('DioException [connection error]'),
            isNot(contains('127.0.0.1')),
            isNot(contains('${server.base.port}')),
          ),
        ),
      ),
    );
  });

  test('a failure that is not the network\'s keeps its label and its own '
      'stack', () async {
    final broken = AppExtensionHttp(_brokenClient);
    try {
      await broken.send(request('/page'), scope: CallScope());
      fail('it answered');
    } on ExtensionHttpException catch (error, stack) {
      expect(error.message, 'the request failed (StateError)');
      expect('$stack', contains('_brokenClient'));
    }
  });

  group('on a scripted client', () {
    late Dio scripted;
    late ScriptedAdapter adapter;
    late AppExtensionHttp over;

    setUp(() {
      scripted = createSkyDio(const SkyHttpConfig());
      adapter = ScriptedAdapter();
      scripted.httpClientAdapter = adapter;
      over = AppExtensionHttp(() => scripted);
    });

    tearDown(() => scripted.close(force: true));

    ExtensionHttpRequest to(
      String url, {
      bool personWaiting = false,
      Duration? timeout,
    }) => ExtensionHttpRequest(
      method: 'GET',
      url: Uri.parse(url),
      headers: const {},
      personWaiting: personWaiting,
      timeout: timeout,
    );

    test("a request's own timeout is the one sent", () async {
      adapter
        ..enqueue(ScriptedAnswer.bytes(const [1]))
        ..enqueue(ScriptedAnswer.bytes(const [1]));
      await over.send(
        to('https://a.test/x', timeout: const Duration(seconds: 45)),
        scope: CallScope(),
      );
      await over.send(to('https://a.test/y'), scope: CallScope());
      expect(adapter.calls[0].sendTimeout, const Duration(seconds: 45));
      expect(adapter.calls[0].receiveTimeout, const Duration(seconds: 45));
      expect(adapter.calls[1].sendTimeout, const Duration(seconds: 15));
      expect(adapter.calls[1].receiveTimeout, const Duration(seconds: 15));
    });

    // The flag on the second request's `extra` is what pins the carry (carry
    // 2): a streamed request is never shared in any case, so reaching the
    // adapter alone would prove nothing.
    test('a person-waiting request never joins a coalesced call', () async {
      final first = Completer<ScriptedAnswer>();
      final second = Completer<ScriptedAnswer>();
      adapter
        ..enqueue(ScriptedAnswer.hold(first))
        ..enqueue(ScriptedAnswer.hold(second));
      final plain = scripted.get<Object?>('https://a.test/x');
      await pumpEventQueue();
      expect(adapter.calls, hasLength(1));

      final waiting = over.send(
        to('https://a.test/x', personWaiting: true),
        scope: CallScope(),
      );
      await pumpEventQueue();
      expect(adapter.calls, hasLength(2));
      expect(adapter.calls[1].extra[SkyNetExtra.noCoalesce], isTrue);
      expect(adapter.calls[1].extra[ClearanceExtra.personWaiting], isTrue);

      final joined = scripted.get<Object?>('https://a.test/x');
      await pumpEventQueue();
      expect(
        adapter.calls,
        hasLength(2),
        reason: 'the plain twin joined the first call: coalescing is on',
      );

      first.complete(ScriptedAnswer.bytes(const [1]));
      second.complete(ScriptedAnswer.bytes(const [1]));
      await Future.wait<Object?>([plain, waiting, joined]);
    });

    test('a request nobody waits on adds no noCoalesce', () async {
      adapter.enqueue(ScriptedAnswer.bytes(const [1]));
      await over.send(to('https://a.test/x'), scope: CallScope());
      expect(
        adapter.calls.single.extra.containsKey(SkyNetExtra.noCoalesce),
        isFalse,
      );
    });

    // Ruling 2E-4 retries a request once on a connection failure, as v2
    // retried a SocketException or a HandshakeException: never one that
    // timed out, which could have reached the site. A refused certificate is
    // a handshake failure, pinned on a real TLS server in the socket group.
    test("a failure is a connection failure when it is dio's connection "
        'error, or an unnamed failure of a socket or a TLS handshake; never '
        'a timeout or a cancel', () async {
      for (final (type, failed) in const [
        (DioExceptionType.connectionError, true),
        (DioExceptionType.connectionTimeout, false),
        (DioExceptionType.sendTimeout, false),
        (DioExceptionType.receiveTimeout, false),
        (DioExceptionType.transformTimeout, false),
        (DioExceptionType.cancel, false),
        (DioExceptionType.unknown, false),
      ]) {
        adapter.enqueue(ScriptedAnswer.error(type));
        await expectLater(
          over.send(to('https://a.test/x'), scope: CallScope()),
          throwsA(
            isA<ExtensionHttpException>().having(
              (e) => e.connectionFailed,
              '$type',
              failed,
            ),
          ),
        );
      }
      for (final (cause, failed) in <(Object, bool)>[
        (const SocketException('Connection reset by peer'), true),
        (const HandshakeException('Handshake error in client'), true),
        (const TlsException('Bad TLS record'), false),
        (const HttpException('Connection closed while receiving data'), false),
        (StateError('broken'), false),
      ]) {
        scripted.httpClientAdapter = _Failing(cause);
        await expectLater(
          over.send(to('https://a.test/x'), scope: CallScope()),
          throwsA(
            isA<ExtensionHttpException>().having(
              (e) => e.connectionFailed,
              '$cause',
              failed,
            ),
          ),
        );
      }
    });

    test('a failure says why in the same way on every system', () async {
      Future<ExtensionHttpReason> reasonOf(Object cause) async {
        scripted.httpClientAdapter = _Failing(cause);
        try {
          await over.send(to('https://a.test/x'), scope: CallScope());
        } on ExtensionHttpException catch (error) {
          return error.reason;
        }
        fail('it was answered');
      }

      SocketException socket(int errno) =>
          SocketException('Connection failed', osError: OSError('', errno));
      for (final (cause, reason) in <(Object, ExtensionHttpReason)>[
        // dart:io's own words, whatever number the system's resolver gives.
        for (final code in [7, 8, -2, -3, 11001, 11002])
          (
            SocketException(
              "Failed host lookup: 'a.test'",
              osError: OSError('', code),
            ),
            ExtensionHttpReason.noHost,
          ),
        // The DNS service the person chose blocks it.
        (
          DohBlockedException(host: 'a.test', port: 443),
          ExtensionHttpReason.noHost,
        ),
        // ECONNREFUSED, ECONNRESET, ENETUNREACH and EHOSTUNREACH: on Apple's
        // systems, on Linux and Android, and on Windows.
        for (final errno in [
          ...[61, 54, 51, 65],
          ...[111, 104, 101, 113],
          ...[1225, 10061, 64, 10054, 1231, 10051, 1232, 10065],
        ])
          (socket(errno), ExtensionHttpReason.refused),
        (
          const SocketException('Connection reset by peer'),
          ExtensionHttpReason.refused,
        ),
        for (final errno in [60, 110, 121, 10060])
          (socket(errno), ExtensionHttpReason.timeout),
        // dart:io's own, as it comes from a redirect's address.
        (
          const SocketException(
            'HTTP connection timed out after 0:00:10.000000, '
            'host: files.test, port: 443',
          ),
          ExtensionHttpReason.timeout,
        ),
        (
          const HandshakeException('Connection terminated during handshake'),
          ExtensionHttpReason.refused,
        ),
        (
          const HandshakeException(
            'Handshake error in client',
            OSError(
              'CERTIFICATE_VERIFY_FAILED: certificate has expired',
              268435581,
            ),
          ),
          ExtensionHttpReason.insecure,
        ),
        (const TlsException('Bad TLS record'), ExtensionHttpReason.insecure),
        (
          const HttpException('Connection closed while receiving data'),
          ExtensionHttpReason.refused,
        ),
        (
          const RedirectException('Redirect limit exceeded', []),
          ExtensionHttpReason.other,
        ),
        (StateError('broken'), ExtensionHttpReason.other),
      ]) {
        expect(await reasonOf(cause), reason, reason: '$cause');
      }
    });

    test('a failure names the host it ended at where the network does, and '
        'its text never', () async {
      final named = (await InternetAddress.lookup('localhost')).first;
      for (final (cause, host) in <(Object, String?)>[
        (
          const SocketException("Failed host lookup: 'files.test'"),
          'files.test',
        ),
        (DohBlockedException(host: 'files.test', port: 443), 'files.test'),
        (
          const SocketException(
            'HTTP connection timed out after 0:00:10.000000, '
            'host: files.test, port: 443',
          ),
          'files.test',
        ),
        (SocketException('Connection refused', address: named), 'localhost'),
        // Over DNS over HTTPS the address is all there is.
        (
          SocketException(
            'Connection refused',
            address: InternetAddress('192.0.2.7'),
          ),
          null,
        ),
        (const SocketException('Connection reset by peer'), null),
        (
          HttpException(
            'Connection closed before full header was received',
            uri: Uri.parse('https://files.test/k3y/x'),
          ),
          'files.test',
        ),
        (const HandshakeException('Handshake error in client'), null),
        (StateError('broken'), null),
      ]) {
        scripted.httpClientAdapter = _Failing(cause);
        try {
          await over.send(to('https://a.test/x'), scope: CallScope());
          fail('it was answered');
        } on ExtensionHttpException catch (error) {
          expect(error.host, host, reason: '$cause');
          expect('$error', isNot(contains('files.test')));
        }
      }
    });

    test("a media cap is v2's: video, audio, binary, Matroska and zip "
        'answers, whatever their case and parameters, and no other', () async {
      final body = List<int>.filled(_mib + 1, 0x61);
      for (final (type, media) in const [
        ('video/mp4', true),
        ('audio/mpeg', true),
        ('application/octet-stream', true),
        ('application/x-matroska', true),
        ('application/zip', true),
        ('Video/MP4; codecs="avc1.42E01E"', true),
        ('AUDIO/webm;codecs=opus', true),
        ('text/html; charset=utf-8', false),
        ('application/json', false),
        ('application/zip-compressed', false),
        ('text/video', false),
        (null, false),
      ]) {
        adapter.enqueue(
          ScriptedAnswer.bytes(
            body,
            headers: {
              if (type != null) 'content-type': [type],
            },
          ),
        );
        final response = await over.send(
          ExtensionHttpRequest(
            method: 'GET',
            url: Uri.parse('https://a.test/x'),
            headers: const {},
            cutAtCap: true,
            mediaMaxBytes: _mib,
          ),
          scope: CallScope(),
        );
        expect(response.truncated, media, reason: '$type');
        expect(
          response.body.materialize().lengthInBytes,
          media ? _mib : _mib + 1,
          reason: '$type',
        );
      }
    });

    test('a media cap never raises the cap, and past it a request that is '
        'not cut fails, as past the cap', () async {
      final body = List<int>.filled(_mib + 1, 0x61);
      const video = {
        'content-type': ['video/mp4'],
      };
      adapter
        ..enqueue(ScriptedAnswer.bytes(body, headers: video))
        ..enqueue(ScriptedAnswer.bytes(body, headers: video));
      final under = await over.send(
        ExtensionHttpRequest(
          method: 'GET',
          url: Uri.parse('https://a.test/x'),
          headers: const {},
          maxBytes: _chunk,
          cutAtCap: true,
          mediaMaxBytes: _mib,
        ),
        scope: CallScope(),
      );
      expect(under.truncated, isTrue);
      expect(under.body.materialize().lengthInBytes, _chunk);
      await expectLater(
        over.send(
          ExtensionHttpRequest(
            method: 'GET',
            url: Uri.parse('https://a.test/x'),
            headers: const {},
            mediaMaxBytes: _mib,
          ),
          scope: CallScope(),
        ),
        throwsA(
          isA<ExtensionHttpException>().having(
            (e) => e.message,
            'message',
            contains('over the $_mib-byte limit'),
          ),
        ),
      );
    });
  });

  group("v2's request options", () {
    test('15 s to send and to receive, as v2 gave them, redirects followed, '
        'every status valid, and the body read as a stream', () async {
      final seen = <RequestOptions>[];
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            seen.add(options);
            handler.next(options);
          },
        ),
      );
      page('/page', 'the page');
      await http.send(request('/page'), scope: CallScope());
      final options = seen.single;
      expect(options.sendTimeout, const Duration(seconds: 15));
      expect(options.receiveTimeout, const Duration(seconds: 15));
      expect(options.connectTimeout, const Duration(seconds: 15));
      expect(options.followRedirects, isTrue);
      expect(options.responseType, ResponseType.stream);
      expect([
        for (final status in [200, 301, 403, 404, 500, 503])
          options.validateStatus(status),
      ], everyElement(isTrue));
      expect(options.extra[SkyNetExtra.noRetry], isTrue);
    });

    test('a request that fails is sent once, as v2 sent it: a retry is the '
        "plugin's own", () async {
      server.route('/broken', (request) async {
        final socket = await request.response.detachSocket(writeHeaders: false);
        socket.destroy();
      });
      await expectLater(
        http.send(request('/broken'), scope: CallScope()),
        throwsA(isA<ExtensionHttpException>()),
      );
      expect(
        server.requests.where((sent) => sent.path == '/broken'),
        hasLength(1),
      );
    });
  });

  test('it hands the clearance interceptor what v2 gave it in '
      '`ClearanceExtra`: the person waiting, the plugin, and the resend after '
      'a page check (Rulings 2D-24 and 2D-27)', () async {
    page('/page', 'the page');
    await http.send(
      request('/page', personWaiting: true, checkSource: 'js:com_a__sub1'),
      scope: CallScope(),
    );
    await http.send(request('/page'), scope: CallScope());
    await http.send(
      request('/page', checkSource: 'js:com_a', retried: true),
      scope: CallScope(),
    );
    final [opening, quiet, resent] = hook.extras;
    expect(opening[ClearanceExtra.personWaiting], isTrue);
    expect(opening[ClearanceExtra.source], 'js:com_a__sub1');
    expect(opening.containsKey(ClearanceExtra.retried), isFalse);
    expect(quiet[ClearanceExtra.personWaiting], isFalse);
    expect(quiet.containsKey(ClearanceExtra.source), isFalse);
    expect(quiet.containsKey(ClearanceExtra.retried), isFalse);
    expect(resent[ClearanceExtra.personWaiting], isFalse);
    expect(resent[ClearanceExtra.source], 'js:com_a');
    expect(resent[ClearanceExtra.retried], isTrue);
  });

  // Nuvio's `/find` and a scraper's own TMDB request hold the key in their
  // addresses, which a check met on one would file in the clearance store's
  // plain-text file (Ruling 3A-27; M10). The client is the app's, with the
  // recording hook as its clearance, on a scripted network: no request leaves
  // the process.
  group("TMDB's API hosts skip the clearance (Ruling 3A-27)", () {
    late Dio scripted;
    late ScriptedAdapter adapter;
    late AppExtensionHttp over;

    setUp(() {
      scripted = createSkyDio(const SkyHttpConfig(), clearance: hook);
      adapter = ScriptedAdapter();
      scripted.httpClientAdapter = adapter;
      over = AppExtensionHttp(() => scripted);
    });

    tearDown(() => scripted.close(force: true));

    /// The `extra` the clearance saw on [request].
    Future<Map<String, Object?>> extraOf(ExtensionHttpRequest request) async {
      adapter.enqueue(ScriptedAnswer.bytes(const [1]));
      final seen = hook.extras.length;
      await over.send(request, scope: CallScope());
      expect(hook.extras, hasLength(seen + 1), reason: '$request');
      return hook.extras.last;
    }

    /// A GET of [url], with nothing else set.
    ExtensionHttpRequest get(String url) => ExtensionHttpRequest(
      method: 'GET',
      url: Uri.parse(url),
      headers: const {},
    );

    test("a request to either of TMDB's API hosts skips the clearance; a "
        'request to any other host does not', () async {
      // A request whose address holds a key is named in a reason by its
      // toString, its method and host alone.
      for (final host in ['api.themoviedb.org', 'api.tmdb.org']) {
        final find = Uri.https(host, '/3/find/tt1234567', {
          'api_key': 'made-up-key',
          'external_source': 'imdb_id',
        });
        for (final request in [
          // Nuvio's `/find`, as its runtime sends it.
          ExtensionHttpRequest(
            method: 'GET',
            url: find,
            headers: const {},
            maxBytes: 256 * 1024,
            timeout: const Duration(seconds: 15),
          ),
          // A scraper's own request, as its `fetch` sends one, whatever its
          // method: a person waiting, the resend after a page check, and
          // every option of plan 2E's.
          ExtensionHttpRequest(
            method: 'POST',
            url: find,
            headers: const {'Content-Type': 'application/json'},
            body: '{}',
            personWaiting: true,
            checkSource: 'js:com_a',
            retried: true,
            followRedirects: false,
            cutAtCap: true,
            mediaMaxBytes: _mib,
            onCheckWait: ({required bool waiting}) {},
            checkCookiesOnly: true,
            impliedContentType: false,
          ),
        ]) {
          expect(
            await extraOf(request),
            containsPair(ClearanceExtra.enabled, false),
            reason: '$request',
          );
        }
      }
      for (final url in [
        // The address's host, whatever its case, port or scheme.
        'https://API.TheMovieDB.org/3/movie/1',
        'https://api.tmdb.org:8443/3/movie/1',
        'http://api.themoviedb.org/3/movie/1',
        // A fully qualified name, its trailing dots dropped however many
        // (the final fix wave, item 22): TLS takes the name, and `Uri` keeps
        // the dots, decoding `%2E` to one.
        'https://api.themoviedb.org./3/find/tt1234567',
        'https://api.themoviedb.org../3/find/tt1234567',
        'https://api.tmdb.org./3/movie/1',
        'https://API.TheMovieDB.ORG.:443/3/movie/1',
        'https://api.themoviedb.org%2E/3/movie/1',
      ]) {
        expect(
          await extraOf(get(url)),
          containsPair(ClearanceExtra.enabled, false),
          reason: url,
        );
      }
      for (final url in [
        'https://example.test/3/find/tt1234567',
        // A lookalike, and TMDB's host where it is no host.
        'https://api.themoviedb.org.evil.test/3/find/tt1234567',
        'https://api.themoviedb.org.evil.test./3/find/tt1234567',
        'https://evil.test.api.themoviedb.org/3/find/tt1234567',
        'https://.api.themoviedb.org/3/find/tt1234567',
        'https://api.themoviedb.org@evil.test/3/find/tt1234567',
        'https://evil.test/api.themoviedb.org/3/find/tt1234567',
        // TMDB's other hosts, which are no API.
        'https://www.themoviedb.org/movie/1',
        'https://image.tmdb.org/t/p/w500/poster.png',
      ]) {
        expect(
          (await extraOf(get(url))).containsKey(ClearanceExtra.enabled),
          isFalse,
          reason: url,
        );
      }
    });

    test("TMDB's hosts hold TmdbConfig.baseUrl's host", () async {
      // The host TMDB's clients ask, TmdbEndpoints' default among them.
      expect(
        await extraOf(get('${TmdbConfig.baseUrl}/find/tt1234567')),
        containsPair(ClearanceExtra.enabled, false),
      );
    });
  });

  group("a cancel of the call's scope ends the request", () {
    test('a scope cancelled already sends nothing, and asks for no '
        'client', () async {
      page('/page', 'the page');
      var reads = 0;
      final counted = AppExtensionHttp(() {
        reads++;
        return dio;
      });
      final scope = CallScope()..cancel();
      await expectLater(
        counted.send(request('/page'), scope: scope),
        throwsA(isA<ExtensionHttpException>()),
      );
      expect(server.requests, isEmpty);
      expect(reads, 0);
    });

    test('a cancel while the answer is awaited ends it at once', () async {
      final arrived = Completer<void>();
      server.route('/hang', (request) async {
        arrived.complete();
        await released.future;
        try {
          await request.response.close();
        } on Object {
          // The client is gone.
        }
      });
      final scope = CallScope();
      final watch = Stopwatch()..start();
      final sending = http.send(request('/hang'), scope: scope);
      await arrived.future;
      scope.cancel();
      await expectLater(sending, throwsA(isA<ExtensionHttpException>()));
      expect(
        watch.elapsed,
        lessThan(const Duration(seconds: 5)),
        reason: 'not at the 15 s receive timeout',
      );
    });

    test('a cancel while the body streams in ends it at once', () async {
      final answered = Completer<void>();
      dio.interceptors.add(
        InterceptorsWrapper(
          onResponse: (response, handler) {
            if (!answered.isCompleted) answered.complete();
            handler.next(response);
          },
        ),
      );
      server.route('/trickle', (request) async {
        request.response
          ..headers.contentType = ContentType.binary
          ..add(Uint8List(1024));
        await request.response.flush();
        await released.future;
        try {
          await request.response.close();
        } on Object {
          // The client is gone.
        }
      });
      final scope = CallScope();
      final watch = Stopwatch()..start();
      final sending = http.send(request('/trickle'), scope: scope);
      await answered.future;
      scope.cancel();
      await expectLater(sending, throwsA(isA<ExtensionHttpException>()));
      expect(watch.elapsed, lessThan(const Duration(seconds: 5)));
    });

    test('a scope that covers many requests keeps nothing of one that '
        'ended', () async {
      page('/page', 'the page');
      server.route('/broken', (request) async {
        final socket = await request.response.detachSocket(writeHeaders: false);
        socket.destroy();
      });
      final search = CallScope();
      for (var i = 0; i < 3; i++) {
        await http.send(request('/page'), scope: search);
      }
      await expectLater(
        http.send(request('/broken'), scope: search),
        throwsA(isA<ExtensionHttpException>()),
      );
      expect(search.debugChildCount, 0);
    });
  });

  test("the client is read for each request: a client built again is the one "
      'used', () async {
    page('/page', 'the page');
    var reads = 0;
    final counted = AppExtensionHttp(() {
      reads++;
      return dio;
    });
    await counted.send(request('/page'), scope: CallScope());
    await counted.send(request('/page'), scope: CallScope());
    expect(reads, 2);
  });
}

/// A route that sends [chunks] chunks of 512 KiB, flushing each, and counts
/// those that went out before the client hung up.
///
/// It writes the body on the connection's socket itself: an `HttpResponse`
/// drops what it can no longer send, so only the socket says that the client
/// hung up, as a write that fails.
final class _Sender {
  var chunks = 0;
  var hungUp = false;
  final _done = Completer<void>();

  /// Completes when the route has stopped sending, all of it or not.
  Future<void> get done => _done.future;

  /// Sends the chunks with a body of [declared] bytes, or, with none
  /// declared, one that ends with the connection, as a stream's does.
  Future<void> serve(
    HttpRequest request, {
    required int chunks,
    int? declared,
  }) async {
    final response = request.response
      ..headers.contentType = ContentType.binary
      ..headers.chunkedTransferEncoding = false;
    if (declared != null) {
      response.contentLength = declared;
    } else {
      response.headers.set(HttpHeaders.connectionHeader, 'close');
    }
    final socket = await response.detachSocket();
    try {
      for (var i = 0; i < chunks; i++) {
        socket.add(Uint8List(_chunk));
        await socket.flush();
        this.chunks++;
      }
      await socket.close();
    } on SocketException {
      hungUp = true;
    } finally {
      socket.destroy();
      _done.complete();
    }
  }
}

/// A client that cannot be had: a programming error, not the network's.
Dio _brokenClient() => throw StateError('no client');

/// Sends [dio]'s requests straight to loopback whatever proxy the environment
/// names (dart:io has no loopback exemption), as the app's tests of its client
/// do.
void _goDirect(Dio dio) {
  final adapter = dio.httpClientAdapter as IOHttpClientAdapter;
  final create = adapter.createHttpClient!;
  adapter.createHttpClient = () => create()..findProxy = (_) => 'DIRECT';
}

/// Sockets held to the loopback, as the suite's own guard holds them, but for
/// [host]: a connection to that one looks its name up, and must fail there.
final class _LooksUp extends IOOverrides {
  _LooksUp(this.host);

  final String host;
  final _guard = LoopbackOnly();

  @override
  Future<Socket> socketConnect(
    host,
    int port, {
    sourceAddress,
    int sourcePort = 0,
    Duration? timeout,
  }) => _guard.socketConnect(
    host,
    port,
    sourceAddress: sourceAddress,
    sourcePort: sourcePort,
    timeout: timeout,
  );

  @override
  Future<ConnectionTask<Socket>> socketStartConnect(
    host,
    int port, {
    sourceAddress,
    int sourcePort = 0,
  }) => host == this.host
      ? super.socketStartConnect(host, port)
      : _guard.socketStartConnect(
          host,
          port,
          sourceAddress: sourceAddress,
          sourcePort: sourcePort,
        );
}

/// A client's adapter that fails every request with [error], as dart:io's
/// does with a failure dio has no name for: dio hands it on as the `error` of
/// a [DioException] of type `unknown`.
final class _Failing implements HttpClientAdapter {
  _Failing(this.error);

  final Object error;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async => throw error;

  @override
  void close({bool force = false}) {}
}

/// A server on the loopback that keeps each request's bytes as they came,
/// head and body, and answers each with `ok`, closing the connection.
final class _RawServer {
  _RawServer._(this._socket) {
    _socket.listen(_serve);
  }

  static Future<_RawServer> start() async =>
      _RawServer._(await ServerSocket.bind(InternetAddress.loopbackIPv4, 0));

  final ServerSocket _socket;

  /// Each request's bytes, in the order they came.
  final requests = <Uint8List>[];

  Uri get base =>
      Uri(scheme: 'http', host: '127.0.0.1', port: _socket.port, path: '/');

  Future<void> close() => _socket.close();

  void _serve(Socket client) {
    final bytes = BytesBuilder();
    var answered = false;
    client.listen((chunk) {
      bytes.add(chunk);
      if (answered || !_whole(bytes.toBytes())) return;
      answered = true;
      requests.add(bytes.toBytes());
      client.add(
        ascii.encode(
          'HTTP/1.1 200 OK\r\ncontent-length: 2\r\nconnection: close\r\n\r\nok',
        ),
      );
      unawaited(client.close().then<void>((_) {}, onError: (Object _) {}));
    }, onError: (Object _) {});
  }

  /// Whether [bytes] hold a whole request: its head, and as much body as its
  /// `Content-Length` says.
  static bool _whole(Uint8List bytes) {
    final text = latin1.decode(bytes);
    final end = text.indexOf('\r\n\r\n');
    if (end < 0) return false;
    final declared = RegExp(
      r'^content-length:\s*(\d+)',
      caseSensitive: false,
      multiLine: true,
    ).firstMatch(text.substring(0, end));
    return bytes.length >= end + 4 + int.parse(declared?.group(1) ?? '0');
  }
}

// A throwaway self-signed certificate for 127.0.0.1, valid until 2126: v2's,
// the blob test/core/services/local_proxy_service_test.dart holds too. It is
// in no trust store, so a client must refuse it. Copied here so that no test
// depends on another's file.
const String _selfSignedCert = '''
-----BEGIN CERTIFICATE-----
MIIDHDCCAgSgAwIBAgIUZwxDUHTdlfONWD3vF1XEbMJcghkwDQYJKoZIhvcNAQEL
BQAwFDESMBAGA1UEAwwJMTI3LjAuMC4xMCAXDTI2MDkxMzAxMDQzMloYDzIxMjYw
ODIwMDEwNDMyWjAUMRIwEAYDVQQDDAkxMjcuMC4wLjEwggEiMA0GCSqGSIb3DQEB
AQUAA4IBDwAwggEKAoIBAQCgRvjl1BzFC9hK7hd34+/E2mApz58hYCSxhF2zUrde
wvOjacj9Fy/+ObWXliVGRS4nJrryiLu7iPsSs6Tcft9M5OI6J1akTl3uOLnhsV6c
uXsoyRht9sXk7r1whzePLt6HPTbXXk3ImteXWz/kvoP9ltYCpX1ohlx8VZn/izlw
tEkNcOhogOE9mXxmE7HFhajxCtj0pmbLwknQyf3MQB/fS9WY6BQNs85cINYawAlq
9NneQBDRFVOQ/Rk4ILwFdGbMn1ODjT2dA/tNWZoSTrIXfvM8yb596palcgOCFk+9
jKcK9jhfHOIuwUcQQw+RHqsY7JLXtjKOmAs019LBqIIvAgMBAAGjZDBiMB0GA1Ud
DgQWBBR0BIOzOVioE/ut8yOi79dzay/cSzAfBgNVHSMEGDAWgBR0BIOzOVioE/ut
8yOi79dzay/cSzAPBgNVHRMBAf8EBTADAQH/MA8GA1UdEQQIMAaHBH8AAAEwDQYJ
KoZIhvcNAQELBQADggEBADASqexZmix/IbxTdaEDGnTu0Kezzh2nUQ/SyJA+XM1V
WwkINN1Yo9V4acKPLJOMeQZ+AkhCUN8whC4KZdSL0FpgElHOvkDZneGLrVsfJw09
RR8SxAi9ia8UOxZ5NE0ZMM/btfDrQN1XryEY8NtbAKuTQJGWqgKzzcBxwwHHXnaq
dHzDfid0g3jCxCF7AHeViA1SabTgqlaDXV7l5Rxkn2V42gs9rapO2Tv1kZiXh9eq
MxDj0RX8Qi6cTxvSEGkz4Iaimj4OX+C0+rjsnTJ2PoXS0eV4TR1EwF3T0/zWY2xz
ZHtRVP1CXusbr7tSj+A5YZrRf/uAwaunBVmHGZTqm2E=
-----END CERTIFICATE-----
''';

const String _selfSignedKey = '''
-----BEGIN PRIVATE KEY-----
MIIEvQIBADANBgkqhkiG9w0BAQEFAASCBKcwggSjAgEAAoIBAQCgRvjl1BzFC9hK
7hd34+/E2mApz58hYCSxhF2zUrdewvOjacj9Fy/+ObWXliVGRS4nJrryiLu7iPsS
s6Tcft9M5OI6J1akTl3uOLnhsV6cuXsoyRht9sXk7r1whzePLt6HPTbXXk3ImteX
Wz/kvoP9ltYCpX1ohlx8VZn/izlwtEkNcOhogOE9mXxmE7HFhajxCtj0pmbLwknQ
yf3MQB/fS9WY6BQNs85cINYawAlq9NneQBDRFVOQ/Rk4ILwFdGbMn1ODjT2dA/tN
WZoSTrIXfvM8yb596palcgOCFk+9jKcK9jhfHOIuwUcQQw+RHqsY7JLXtjKOmAs0
19LBqIIvAgMBAAECggEAFXa7sUeRHMBD1HEDGo6fVuzpsN+5j0YpU86Gn9Olc97G
su0hOeeHiVOgIm88iacNEbgpk/5Eqc4j1XLSUqb473q9Yw1OmI1YHeVh2zweD/30
5NbdWyiPguOH4hBxm86qhVDozbm2z/UQhxf0vATZdzXibhNMcpl/vDTYfTTfWdzM
pBMvgJANM8sCAbwgNL55GbXrz88mlqnMIphETdfI9RVhCbjZKCZ+Snf3wUzcFDXO
WeOLaynqjkAQH5MEnQOHRFMeGQYW1pSNK486WbBiqO0ElSBvrCzVTHrpHyEMG2eV
JSBPr5p4IS79pjTMjaHMFHcI6fxj+sAYH0FAY32kQQKBgQDMoV6rPyC9ifd0aN2f
rZNfIektM6whmCW8oK1s92E8ufJeguRt+WYuYsYN0Pu0upMfI29447FyxUUym6yP
6PzGcg8QYa1itobw80X5ApB8tx455DgWBWElKOQouEbEwZbBwfReZOwu7gFIIOzG
0LeUE7zxDOFJ/W1WqocNf+DxwQKBgQDIgzyAk/xnUcttddW+D+BEO4Ws7a4OIuaw
ndj0lev5rsD/DazgBe7movaym6A1cnltYgroUzVrnq2jGJAcTQAC8te2prfiHVux
dOo6Bm5oNWgw490yUcG9Z18YFd0KinHRXxMf+GgKjPqov/umLmcRtDIOeYPGxVj/
9exD5pyP7wKBgQCKQ7btyrfamfBj7b9h9yyOqSEe870o7d8Btye3aud+2r2Tcqna
TRvn18Gu8DhDA5YJAi595out2vFIortUeb7ib4sSLI21F1PSVu4+tKbgPfLkdvoW
lwfuzdRsVycqJwwwW1c8uMCFbTfcfrK+G6UPHs8ZqPRIxD4uwwaB7pgVgQKBgDiz
zBc8QiNhoRpqOTCPQsdo4at+Zzs+KWiGqsS35Mxt28wErP+JDf8Q1Jy7n7mdjrMd
B6KdbTzq2YWGu7IVIEy1KcVQLi32SWjMfDQ+f1heygERXwsMzbHnGqAwBpslfXxM
25at45YgOf4glGRxONprz8ACIv7B7iIsBE1LWLjnAoGASA1FfeijhzhFu+2bqZOz
KA8BKyN6WDb3MlnuyAwLSksELvtonFz0YUE8oEO622kOylfrJJ0JPU2a8TOu22+N
k513+xm/TgBonbpOV0Zc6P9ezZtGSDRXMx8qv6SixPByvcugN7VHjF+KkRvUeT/A
ebCRe6aAS1PlHhTFzCTC5RA=
-----END PRIVATE KEY-----
''';
