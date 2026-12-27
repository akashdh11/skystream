// The way of a stream that has an extension's interceptor, end to end: a reader
// or a session of the app's proxy, the engine's endpoint in a Java process, the
// outlet, a site. Everything but the site is real, the extension too: it is
// SkyStream's own test extension, which signs what goes through it.
//
// The engine is the one the app ships. To test another, name the folder with
// its jars in CS3_ENGINE_JARS (`gradlew :engine-jvm:dist` in the engine's
// folder fills engine-jvm/build/dist/lib).
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/features/player/data/proxy/interceptor_fetch.dart';
import 'package:skystream/features/player/data/proxy/proxy_addresses.dart';
import 'package:skystream/features/player/data/proxy/proxy_server.dart';
import 'package:skystream/features/player/data/proxy/proxy_session.dart';
import 'package:skystream/features/player/domain/written_uri.dart';

import 'origin.dart';
import 'raw_origin.dart';
import 'raw_reader.dart';

/// Headers as the endpoint's `h` carries them.
String _packed(List<List<String>> headers) =>
    base64Url.encode(utf8.encode(jsonEncode(headers)));

/// A head's text in small letters. [RawReader] gives a letter for every byte.
String _utf8(List<String> head) =>
    utf8.decode(latin1.encode(head.join('\n'))).toLowerCase();

/// A Java 17 or newer of this machine; null when there is none.
Future<String?> _findJava() async {
  final home = Platform.environment['JAVA_HOME'];
  for (final java in [
    ?Platform.environment['CS3_JAVA'],
    if (home != null) '$home/bin/java',
    if (Platform.isMacOS)
      '/Applications/Android Studio.app/Contents/jbr/Contents/Home/bin/java'
    else
      'java',
  ]) {
    try {
      final said = await Process.run(java, ['-version']);
      final version = RegExp(r'version "(\d+)').firstMatch('${said.stderr}');
      if (version != null && int.parse(version[1]!) >= 17) return java;
    } on ProcessException {
      // Not there.
    }
  }
  return null;
}

/// The engine as the desktops run it: a request a line, an answer a line.
final class _Engine {
  _Engine._(this._process) {
    _process.stdout
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .listen((line) {
          final said = jsonDecode(line) as Map<String, Object?>;
          _asked.remove(said['id'])?.complete(said);
        }, onDone: _ended);
    _process.stderr
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .listen(log.add);
  }

  static Future<_Engine> start(String java, String jars, String data) async =>
      _Engine._(
        await Process.start(java, [
          '-XX:+UseSerialGC',
          '-Xms64m',
          '-cp',
          '$jars${Platform.pathSeparator}*',
          'dev.akash.cs3engine.jvm.MainKt',
          '--stdio',
          data,
        ]),
      );

  final Process _process;
  final Map<Object?, Completer<Map<String, Object?>>> _asked = {};
  int _last = 0;

  /// What it logged so far.
  final List<String> log = [];

  void _ended() {
    for (final waiting in _asked.values) {
      waiting.completeError(StateError('The engine ended: ${log.join('\n')}'));
    }
    _asked.clear();
  }

  /// Its whole answer to [method]: a `result`, or an `error`.
  Future<Map<String, Object?>> answer(
    String method, [
    Map<String, Object?> params = const {},
  ]) {
    final id = ++_last;
    final said = _asked[id] = Completer();
    _process.stdin.writeln(
      jsonEncode({'id': id, 'method': method, 'params': params}),
    );
    return said.future;
  }

  /// Its result, which has to be one.
  Future<Map<String, Object?>> ask(
    String method,
    Map<String, Object?> params,
  ) async {
    final said = await answer(method, params);
    return said['result'] as Map<String, Object?>? ??
        (throw StateError('$method: ${said['error']}'));
  }

  /// Ends it as the app does, by closing its input.
  Future<void> close() async {
    await _process.stdin.close();
    await _process.exitCode.timeout(
      const Duration(seconds: 10),
      onTimeout: () {
        _process.kill(ProcessSignal.sigkill);
        return -1;
      },
    );
  }
}

void main() {
  /// Why there is nothing to test here, when that is so.
  String? missing;

  _Engine? engine;
  late String handle;
  late int port;
  late String token;

  setUpAll(() async {
    final java = await _findJava();
    if (java == null) {
      missing = 'needs Java 17 or newer (JAVA_HOME or CS3_JAVA)';
      return;
    }
    final data = await Directory.systemTemp.createTemp('engine_flow');
    addTearDown(() => data.delete(recursive: true));
    final running = engine = await _Engine.start(
      java,
      Platform.environment['CS3_ENGINE_JARS'] ??
          'packages/cs3_engine/assets/engine',
      data.path,
    );
    addTearDown(running.close);
    final error = (await running.answer('video'))['error'];
    if ('$error'.contains('unknown method')) {
      missing =
          "this engine doesn't know `video` yet; CS3_ENGINE_JARS can name "
          'another';
      return;
    }

    // The link and its handle, as the app gets them.
    final site = await Origin.start((request, _) => answer(request, ''));
    addTearDown(site.close);
    final extension = await File(
      'packages/cs3_engine/engine/test-fixtures/SkyStreamTest.cs3',
    ).copy('${data.path}/SkyStreamTest.cs3');
    await running.ask('loadPlugin', {'path': extension.path});
    final links = await running.ask('loadLinks', {
      'provider': 'SkyStream Test A',
      'plugin': extension.path,
      'data': '${site.url('/signed/live.m3u8')}#fetch',
    });
    final link = (links['links']! as List).single as Map;
    handle = link['interceptor'] as String;
    final video = await running.ask('video', {
      'handle': handle,
      'endpoint': true,
    });
    expect(video['plugin'], extension.path);
    port = video['port']! as int;
    token = video['token']! as String;
  });

  late ProxyServer proxy;

  /// Starts [proxy], whose outlet gives up a site silent for [patience].
  Future<void> start({Duration patience = const Duration(seconds: 30)}) async {
    proxy = ProxyServer(
      token: 'the-proxy-token-of-this-launch',
      upstreamIdleTimeout: patience,
    );
    addTearDown(proxy.close);
    await proxy.bind();
  }

  setUp(start);

  void flow(String description, Future<void> Function() body) =>
      test(description, () async {
        if (missing case final why?) return markTestSkipped(why);
        await body();
      });

  /// A site for this test alone, speaking HTTP by hand.
  Future<RawOrigin> serve(
    FutureOr<void> Function(RawRequest request) handler,
  ) async {
    final site = await RawOrigin.start(handler);
    addTearDown(site.close);
    return site;
  }

  String addressFor(String url, List<List<String>> headers) =>
      '/v1/fetch?${Uri(queryParameters: {'handle': handle, 'url': url, 'h': _packed(headers)}).query}';

  String outlet() => '${proxy.port} ${proxy.outletToken}';

  /// Asks the endpoint for [url] as the app's proxy will, with dart:io. The
  /// request leaves through [by], else through [proxy]'s outlet.
  Future<HttpClientResponse> open(
    String url, {
    String method = 'GET',
    List<List<String>> headers = const [],
    String? by,
  }) async {
    final client = HttpClient()..autoUncompress = false;
    addTearDown(() => client.close(force: true));
    final request = await client.openUrl(
      method,
      Uri.parse('http://127.0.0.1:$port${addressFor(url, headers)}'),
    );
    request.headers
      ..set('X-Sky-Token', token)
      ..set('X-Sky-Outlet', by ?? outlet());
    return request.close();
  }

  /// The same with a bare socket, for a reader who leaves.
  Future<RawReader> dial(String url) async {
    final reader = await RawReader.connect(port);
    addTearDown(reader.leave);
    reader.send([
      'GET ${addressFor(url, const [])} HTTP/1.1',
      'Host: 127.0.0.1:$port',
      'X-Sky-Token: $token',
      'X-Sky-Outlet: ${outlet()}',
    ]);
    return reader;
  }

  flow('a request arrives signed by the extension, and its answer as the site '
      'gave it', () async {
    final site = await serve((request) {
      if (request.lines.first.startsWith('HEAD')) {
        return request.answer(['HTTP/1.1 200 OK', 'Content-Length: 100']);
      }
      if (request.target == '/refused') {
        return request.answer([
          'HTTP/1.1 403 Forbidden',
          'Content-Length: 2',
        ], 'no');
      }
      request.answer([
        'HTTP/1.1 206 Partial Content',
        'Content-Type: video/mp2t',
        'Content-Range: bytes 5-9/100',
        'Content-Length: 5',
        'Set-Cookie: a=1',
        'Set-Cookie: b=2',
      ], '56789');
    });
    // A site that signs its addresses knows them only as it wrote them.
    const signed = '/film.ts?acl=%2f*~hmac=1';
    final answer = await open(
      site.url(signed),
      headers: [
        ['Range', 'bytes=5-9'],
        ['x-OwN', '1'],
        ['x-OwN', '2'],
      ],
    );
    expect(answer.statusCode, 206);
    expect(answer.contentLength, 5);
    expect(answer.headers.value('content-type'), 'video/mp2t');
    expect(answer.headers.value('content-range'), 'bytes 5-9/100');
    expect(answer.headers['set-cookie'], ['a=1', 'b=2']);
    expect(answer.headers.value('x-sky-final-url'), site.url(signed));
    expect(await utf8.decodeStream(answer), '56789');

    final asked = site.seen.single;
    expect(asked.target, signed);
    expect(asked.named('X-Sky-Signature'), ['X-Sky-Signature: signed']);
    expect(asked.named('Range'), ['Range: bytes=5-9']);
    expect(asked.named('x-own'), ['x-OwN: 1', 'x-OwN: 2']);
    // Nothing of ours but the signature.
    expect('${asked.lines}', isNot(contains(token)));
    expect(asked.named('X-Sky-Token'), isEmpty);
    expect(asked.named('X-Sky-Outlet'), isEmpty);

    final head = await open(site.url('/film.ts'), method: 'HEAD');
    expect((head.statusCode, head.contentLength), (200, 100));
    expect(site.seen.last.named('X-Sky-Signature'), hasLength(1));

    // A site's own refusal says where it came from, which no answer of the
    // endpoint's or the outlet's does.
    final refused = await open(site.url('/refused'));
    expect(refused.statusCode, 403);
    expect(refused.headers.value('x-sky-final-url'), site.url('/refused'));
    await site.close();
    final gone = await open(site.url('/film.ts'));
    expect(gone.statusCode, 502);
    expect(gone.headers.value('x-sky-final-url'), isNull);
  });

  flow(
    'a session plays through the extension: the playlist, its key, a segment '
    'and a jump into it',
    () async {
      const film = [
        'HTTP/1.1 206 Partial Content',
        'Content-Type: video/mp2t',
        'Content-Range: bytes 5-9/100',
        'Content-Length: 5',
      ];
      final site = await serve((request) {
        if (!request.target.contains('.m3u8')) {
          return request.named('Range').isEmpty
              ? request.answer(['HTTP/1.1 200 OK', 'Content-Length: 4'], 'film')
              : request.answer(film, '56789');
        }
        const playlist =
            '#EXTM3U\n'
            '#EXT-X-KEY:METHOD=AES-128,URI="/key?id=%2f"\n'
            '#EXTINF:6,\n'
            'seg%2f0.ts\n';
        request.answer([
          'HTTP/1.1 200 OK',
          'Content-Type: application/vnd.apple.mpegurl',
          'Content-Length: ${playlist.length}',
          'Set-Cookie: seen=1; Path=/',
        ], playlist);
      });
      final source = parseAsWritten(site.url('/a%2fb/i.m3u8?t=%3d'))!;
      final session = proxy.sessions.open(
        ProxySessionSpec(
          source: source,
          headers: const {'Referer': 'https://page.test/', 'Cookie': 'sid=1'},
          interceptor: ProxyInterceptorRoute(
            port: port,
            token: token,
            handle: handle,
          ),
        ),
      );
      final list = await fetch(
        sessionAddress(
          port: proxy.port,
          token: proxy.token,
          sessionId: session.id,
          upstream: source,
        ),
      );
      final [key, segment] = addressesIn(list.body);
      expect((await fetch('$key')).body, 'film');
      expect((await fetch('$segment')).body, 'film');
      final jump = await fetch('$segment', headers: {'Range': 'bytes=5-9'});
      expect((jump.status, jump.body), (206, '56789'));
      expect(jump.headers.value('content-range'), 'bytes 5-9/100');

      expect(site.seen.map((asked) => asked.target), [
        '/a%2fb/i.m3u8?t=%3d',
        '/key?id=%2f',
        '/a%2fb/seg%2f0.ts',
        '/a%2fb/seg%2f0.ts',
      ]);
      for (final asked in site.seen) {
        expect(asked.named('X-Sky-Signature'), hasLength(1));
        expect(asked.named('Referer'), ['Referer: https://page.test/']);
        expect('${asked.lines}', isNot(contains(token)));
        expect('${asked.lines}', isNot(contains(proxy.token)));
      }
      expect(site.seen.first.named('Cookie'), ['Cookie: sid=1']);
      expect(site.seen.last.named('Cookie'), ['Cookie: sid=1; seen=1']);
      expect(site.seen.last.named('Range'), ['Range: bytes=5-9']);
    },
  );

  flow('requests leave through the outlet alone: once that is gone, so is the '
      'site', () async {
    final site = await serve(
      (request) =>
          request.answer(['HTTP/1.1 200 OK', 'Content-Length: 2'], 'ok'),
    );
    final last = outlet();
    expect((await open(site.url('/film.ts'), by: last)).statusCode, 200);
    await proxy.close();
    expect((await open(site.url('/film.ts'), by: last)).statusCode, 502);
    expect(site.seen, hasLength(1));
  });

  flow("a slow body's first piece is there before its last is sent", () async {
    for (final known in [true, false]) {
      final sendLast = Completer<void>();
      final site = await serve((request) async {
        request.answer([
          'HTTP/1.1 200 OK',
          'Content-Type: video/mp2t',
          known ? 'Content-Length: 9' : 'Transfer-Encoding: chunked',
        ], known ? 'first' : '5\r\nfirst\r\n');
        await sendLast.future;
        request.send(known ? 'last' : '4\r\nlast\r\n0\r\n\r\n');
      });
      final reader = await dial(site.url('/live.ts'));
      await reader.read('first');
      sendLast.complete();
      await reader.read('last');
    }
  });

  flow('a body the site cuts short is never taken for a whole one', () async {
    for (final known in [true, false]) {
      final site = await serve(
        (request) => request.answer([
          'HTTP/1.1 200 OK',
          'Content-Type: video/mp2t',
          known ? 'Content-Length: 9' : 'Transfer-Encoding: chunked',
        ], known ? 'first' : '5\r\nfirst\r\n'),
      );
      final body = StreamIterator(await open(site.url('/film.ts')));
      expect(await body.moveNext(), isTrue);
      expect(utf8.decode(body.current), 'first');
      site.seen.single.hangUp();
      await expectLater(body.moveNext(), throwsA(isA<HttpException>()));
    }
  });

  flow('a reader that stops reading stops the site: no hop holds a film, and '
      'the rest comes when it reads on', () async {
    // The sockets' buffers on the way take in up to 4 MiB each on a Mac, some
    // 25 MiB in all.
    final piece = Uint8List(64 * 1024);
    const pieces = 2048;
    var sent = 0;
    Stream<List<int>> film() async* {
      for (; sent < pieces; sent++) {
        yield piece;
      }
    }

    final site = await Origin.start((request, _) {
      request.response.headers.set('content-type', 'video/mp2t');
      request.response.contentLength = pieces * piece.length;
      return request.response.addStream(film());
    });
    addTearDown(site.close);
    final body = StreamIterator(await open(site.url('/film.ts')));
    expect(await body.moveNext(), isTrue);
    var got = body.current.length;
    for (var before = -1; before != sent;) {
      before = sent;
      await Future<void>.delayed(const Duration(seconds: 2));
    }
    expect(sent, lessThan(pieces ~/ 2));
    while (await body.moveNext()) {
      got += body.current.length;
    }
    expect(got, pieces * piece.length);
  });

  for (final reset in [false, true]) {
    final how = reset ? 'with a reset' : 'in good order';

    flow(
      "a reader who leaves $how in mid-body ends the site's request",
      () async {
        final site = await serve((request) {
          request.answer([
            'HTTP/1.1 200 OK',
            'Content-Type: video/mp2t',
            'Transfer-Encoding: chunked',
          ]);
          return request.drip('1\r\nx\r\n');
        });
        final reader = await dial(site.url('/film.ts'));
        await reader.read('x\r\n');
        reader.leave(reset: reset);
        await site.seen.single.gone;
      },
    );

    flow("one who leaves $how before the site has answered ends its request "
        'with the first piece of the answer', () async {
      final asked = Completer<void>();
      final left = Completer<void>();
      final site = await serve((request) async {
        asked.complete();
        await left.future;
        request.answer([
          'HTTP/1.1 200 OK',
          'Content-Type: video/mp2t',
          'Transfer-Encoding: chunked',
        ]);
        await request.drip('1\r\nx\r\n');
      });
      final reader = await dial(site.url('/film.ts'));
      await asked.future;
      reader.leave(reset: reset);
      left.complete();
      await site.seen.single.gone;
    });
  }

  flow(
    'and when no answer comes, once the outlet has waited its time',
    () async {
      // 30 s in the app.
      await start(patience: const Duration(seconds: 2));
      final asked = Completer<void>();
      final site = await serve((_) => asked.complete());
      final reader = await dial(site.url('/film.ts'));
      await asked.future;
      reader.leave();
      await site.seen.single.gone;
    },
  );

  flow('ten seeks in a row leave one request running', () async {
    final site = await serve((request) {
      request.answer([
        'HTTP/1.1 200 OK',
        'Content-Type: video/mp2t',
        'Transfer-Encoding: chunked',
      ]);
      return request.drip('1\r\nx\r\n');
    });
    var reader = await dial(site.url('/film.ts'));
    for (var seek = 0; seek < 10; seek++) {
      await reader.read('x\r\n');
      reader.leave();
      reader = await dial(site.url('/film.ts'));
    }
    await reader.read('x\r\n');
    expect(site.seen, hasLength(11));
    await Future.wait([for (final left in site.seen.take(10)) left.gone]);
    var ended = false;
    unawaited(site.seen.last.gone.then((_) => ended = true));
    // The last goes on: this comes from the site only now.
    await reader.read('x\r\n');
    await reader.read('x\r\n');
    expect(ended, isFalse);
  });

  flow(
    'a site silent for 12 seconds and then going on costs nothing',
    () async {
      const silence = Duration(seconds: 12);
      final site = await serve((request) async {
        const head = [
          'HTTP/1.1 200 OK',
          'Content-Type: video/mp2t',
          'Content-Length: 9',
        ];
        if (request.target == '/before') {
          await Future<void>.delayed(silence);
          request.answer(head, 'firstlast');
        } else {
          request.answer(head, 'first');
          await Future<void>.delayed(silence);
          request.send('last');
        }
      });
      final answers = await Future.wait([
        for (final when in ['/before', '/amid'])
          open(site.url(when)).then(utf8.decodeStream),
      ]);
      expect(answers, ['firstlast', 'firstlast']);
      expect(site.seen, hasLength(2), reason: 'nobody asked again');
    },
  );

  flow('a title in UTF-8 gets through, in a file name and in an address a '
      'redirect leads to', () async {
    final site = await serve((request) {
      if (request.target == '/film') {
        return request.answer([
          'HTTP/1.1 302 Found',
          'Location: /Käse-日本.mkv',
          'Content-Length: 0',
        ]);
      }
      request.answer([
        'HTTP/1.1 200 OK',
        'Content-Type: video/x-matroska',
        'Content-Disposition: inline; filename="Käse 日本.mkv"',
        'Content-Length: 2',
      ], 'ok');
    });
    final reader = await dial(site.url('/film'));
    final head = _utf8(await reader.head());
    const path = '/K%C3%A4se-%E6%97%A5%E6%9C%AC.mkv';
    expect(head, startsWith('http/1.1 200'));
    expect(
      head,
      contains('content-disposition: inline; filename="käse 日本.mkv"'),
    );
    expect(head, contains('x-sky-final-url: ${site.url(path)}'.toLowerCase()));
    expect(await reader.read('ok'), 'ok');
    expect(site.seen.last.target, path);
  });

  flow('no line of the engine names an address, a header or a token', () async {
    final site = await serve(
      (request) => request.answer([
        'HTTP/1.1 200 OK',
        'Content-Type: video/mp2t',
        'Content-Length: 9',
      ], 'first'),
    );
    final body = StreamIterator(
      await open(
        site.url('/secret/film.ts'),
        headers: [
          ['Cookie', 'secret=1'],
        ],
      ),
    );
    expect(await body.moveNext(), isTrue);
    site.seen.single.hangUp();
    await expectLater(body.moveNext(), throwsA(isA<HttpException>()));
    await site.close();
    expect((await open(site.url('/secret/film.ts'))).statusCode, 502);

    final log = engine!.log;
    bool said(String what) => log.any((line) => line.contains(what));
    while (!said('video endpoint: cut') || !said('video endpoint: 502')) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
    for (final secret in [
      'secret',
      '127.0.0.1',
      handle,
      token,
      proxy.outletToken,
    ]) {
      expect(said(secret), isFalse);
    }
  });
}
