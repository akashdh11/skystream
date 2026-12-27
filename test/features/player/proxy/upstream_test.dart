// Fetching from a source: what the site sees of a request, and where its
// redirects lead.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/features/player/data/proxy/upstream.dart';
import 'package:skystream/features/player/domain/written_uri.dart';

import 'origin.dart';
import 'raw_origin.dart';

void main() {
  group('fetchUpstream', () {
    late HttpClient client;

    setUp(() {
      // It ends no connection of its own accord, just for being idle.
      client = HttpClient()..idleTimeout = const Duration(days: 1);
      addTearDown(() => client.close(force: true));
    });

    /// A source for this test alone.
    Future<Origin> serve(
      FutureOr<void> Function(HttpRequest request, Origin origin) handler,
    ) async {
      final origin = await Origin.start(handler);
      addTearDown(origin.close);
      return origin;
    }

    /// The same, speaking HTTP by hand.
    Future<RawOrigin> serveRaw(
      FutureOr<void> Function(RawRequest request) handler,
    ) async {
      final origin = await RawOrigin.start(handler);
      addTearDown(origin.close);
      return origin;
    }

    void redirect(HttpRequest request, String to, {int status = 302}) =>
        request.response
          ..statusCode = status
          ..headers.set('location', to);

    /// Fetches [url] with [headers], and leaves the body to the test.
    Future<UpstreamAnswer> ask(
      String url, {
      String method = 'GET',
      List<(String, String)> headers = const [],
      bool keepSpelling = false,
      bool ignoreUserInfo = false,
      Duration? within,
    }) => fetchUpstream(
      client,
      method: method,
      uri: parseAsWritten(url)!,
      headersFor: (_) => headers,
      keepSpelling: keepSpelling,
      ignoreUserInfo: ignoreUserInfo,
      within: within,
    );

    /// The same, and reads the answer to its end.
    Future<({int status, Uri finalUri, String body})> get(
      String url, {
      String method = 'GET',
      List<(String, String)> headers = const [],
      bool keepSpelling = false,
      bool ignoreUserInfo = false,
      Duration? within,
    }) async {
      final got = await ask(
        url,
        method: method,
        headers: headers,
        keepSpelling: keepSpelling,
        ignoreUserInfo: ignoreUserInfo,
        within: within,
      );
      return (
        status: got.response.statusCode,
        finalUri: got.finalUri,
        body: await utf8.decoder.bind(got.body).join(),
      );
    }

    test('it follows redirects and says where it ended', () async {
      final origin = await serve((request, _) {
        switch (request.uri.path) {
          case '/a':
            redirect(request, '/dir/b?x=1');
          case '/dir/b':
            redirect(request, 'c', status: 307);
          default:
            answer(request, 'end');
        }
      });
      final got = await get(origin.url('/a'));
      expect(got.finalUri, Uri.parse(origin.url('/dir/c')));
      expect(got.body, 'end');
      expect(origin.seen.map((s) => s.path), ['/a', '/dir/b', '/dir/c']);
    });

    test('every hop gets the headers asked for it, each set once', () async {
      final origin = await serve((request, _) {
        if (request.uri.path == '/a') {
          redirect(request, '/b');
        } else {
          answer(request, 'end');
        }
      });
      final got = await fetchUpstream(
        client,
        method: 'GET',
        uri: Uri.parse(origin.url('/a')),
        headersFor: (hop) => [('User-Agent', 'Sky/1'), ('X-Hop', hop.path)],
      );
      await got.body.drain<void>();
      expect(origin.seen, hasLength(2));
      for (final seen in origin.seen) {
        expect(seen.headers['user-agent'], 'Sky/1', reason: seen.path);
        expect(seen.headers['x-hop'], seen.path);
      }
    });

    test('it gives up after five redirects, or after as many as it is '
        'told', () async {
      var n = 0;
      final origin = await serve(
        (request, _) => redirect(request, '/loop${++n}'),
      );
      await expectLater(
        get(origin.url('/loop0')),
        throwsA(isA<HttpException>()),
      );
      expect(origin.seen, hasLength(6));

      origin.seen.clear();
      await expectLater(
        fetchUpstream(
          client,
          method: 'GET',
          uri: Uri.parse(origin.url('/loop0')),
          headersFor: (_) => const [],
          maxRedirects: 20,
        ),
        throwsA(isA<HttpException>()),
      );
      expect(origin.seen, hasLength(21));
    });

    test('each Set-Cookie is handed over with the hop that set it, before the '
        "next one's headers are made", () async {
      final origin = await serve((request, _) {
        if (request.uri.path == '/a') {
          redirect(request, '/b');
          request.response.headers.add('set-cookie', 'a=1; Path=/');
        } else {
          answer(request, 'end', headers: const {'set-cookie': 'b=2'});
        }
      });
      final set = <String>[];
      final got = await fetchUpstream(
        client,
        method: 'GET',
        uri: Uri.parse(origin.url('/a')),
        headersFor: (_) => [('X-Set', set.join())],
        onSetCookie: (hop, cookies) =>
            set.add('${hop.path}: ${cookies.join('|')}'),
      );
      await got.body.drain<void>();
      expect(set, ['/a: a=1; Path=/', '/b: b=2']);
      expect(origin.at('/b').single.headers['x-set'], '/a: a=1; Path=/');
    });

    test('a HEAD stays a HEAD', () async {
      final origin = await serve(
        (request, _) => request.uri.path == '/a'
            ? redirect(request, '/b')
            : answer(request, 'x'),
      );
      await get(origin.url('/a'), method: 'HEAD');
      expect(origin.seen.map((s) => s.method), ['HEAD', 'HEAD']);
    });

    group('Authorization and Host', () {
      const given = [
        ('Authorization', 'made up'),
        ('Host', 'site.test'),
        ('Cookie', 'a=1'),
      ];

      /// What each request to [origins] said of the headers in [given].
      List<String> sent(List<Origin> origins) => [
        for (final origin in origins)
          for (final seen in origin.seen)
            '${seen.path} ${seen.headers['authorization']} '
                '${seen.headers['host']} ${seen.headers['cookie']}',
      ];

      test('stay on a redirect within one origin', () async {
        final origin = await serve(
          (request, _) => request.uri.path == '/a'
              ? redirect(request, '/b')
              : answer(request, 'x'),
        );
        await get(origin.url('/a'), headers: given);
        expect(sent([origin]), [
          '/a made up site.test a=1',
          '/b made up site.test a=1',
        ]);
      });

      test('are dropped when a redirect changes the host, and nothing else '
          'is', () async {
        // One server under two names.
        final origin = await serve(
          (request, origin) => request.uri.path == '/a'
              ? redirect(request, 'http://localhost:${origin.port}/b')
              : answer(request, 'x'),
        );
        await get(origin.url('/a'), headers: given);
        expect(sent([origin]), [
          '/a made up site.test a=1',
          '/b null localhost:${origin.port} a=1',
        ]);
      });

      test('are dropped when a redirect changes the port', () async {
        final other = await serve((request, _) => answer(request, 'x'));
        final origin = await serve(
          (request, _) => redirect(request, other.url('/b')),
        );
        await get(origin.url('/a'), headers: given);
        expect(sent([origin, other]), [
          '/a made up site.test a=1',
          '/b null 127.0.0.1:${other.port} a=1',
        ]);
      });

      test('are dropped when a redirect changes the scheme', () async {
        // No TLS: only the address says https, on the same host and port.
        client.connectionFactory = (uri, _, _) =>
            Socket.startConnect(uri.host, uri.port);
        final origin = await serve(
          (request, origin) => request.uri.path == '/a'
              ? redirect(request, 'https://127.0.0.1:${origin.port}/b')
              : answer(request, 'x'),
        );
        await get(origin.url('/a'), headers: given);
        expect(sent([origin]), [
          '/a made up site.test a=1',
          '/b null 127.0.0.1:${origin.port} a=1',
        ]);
      });

      test('do not come back with a redirect to the first host, in no '
          'spelling', () async {
        late final Origin first;
        final other = await serve(
          (request, _) => redirect(request, first.url('/c')),
        );
        first = await serve(
          (request, _) => switch (request.uri.path) {
            '/a' => redirect(request, other.url('/b')),
            '/c' => redirect(request, '/d'),
            _ => answer(request, 'x'),
          },
        );
        final got = await fetchUpstream(
          client,
          method: 'GET',
          uri: Uri.parse(first.url('/a')),
          headersFor: (hop) => [
            (hop.path == '/a' ? 'Authorization' : 'aUTHORIZATION', 'made up'),
            (hop.path == '/a' ? 'Host' : 'hOST', 'site.test'),
            ('Cookie', 'a=1'),
          ],
        );
        await got.body.drain<void>();
        expect(sent([first, other]), [
          '/a made up site.test a=1',
          '/c null 127.0.0.1:${first.port} a=1',
          '/d null 127.0.0.1:${first.port} a=1',
          '/b null 127.0.0.1:${other.port} a=1',
        ]);
      });

      test("an address's user part signs in at its own origin, and stays there "
          'with a redirect that leaves it out', () async {
        final origin = await serve((request, origin) {
          final here = 'http://127.0.0.1:${origin.port}';
          switch (request.uri.path) {
            case '/a':
              // As nginx and Apache write a redirect: the whole address.
              redirect(request, '$here/dir/b');
            case '/to-other':
              redirect(request, 'http://localhost:${origin.port}/c');
            case '/to-its-own':
              redirect(request, 'http://cdn:key@localhost:${origin.port}/d');
            case '/d':
              redirect(request, 'http://localhost:${origin.port}/e');
            case '/e':
              redirect(request, '$here/f');
            default:
              answer(request, 'x');
          }
        });
        final address = 'http://me:pw@127.0.0.1:${origin.port}';
        String basic(String user) =>
            'Basic ${base64.encode(utf8.encode(user))}';
        List<String?> taken() {
          final values = [
            for (final seen in origin.seen) seen.headers['authorization'],
          ];
          origin.seen.clear();
          return values;
        }

        final there = await get('$address/a');
        expect(taken(), [basic('me:pw'), basic('me:pw')]);
        // A playlist's own addresses sign in too.
        expect('${there.finalUri}', '$address/dir/b');

        await get('$address/to-other');
        expect(taken(), [basic('me:pw'), null]);

        final its = await get('$address/to-its-own');
        expect(taken(), [
          basic('me:pw'),
          basic('cdn:key'),
          basic('cdn:key'),
          null,
        ]);
        expect(its.finalUri.userInfo, isEmpty);

        // The given one replaces it where that goes, and nowhere else.
        await get('$address/to-its-own', headers: given);
        expect(taken().take(2), ['made up', basic('cdn:key')]);

        final without = await get('$address/a', ignoreUserInfo: true);
        expect(taken(), [null, null]);
        expect(without.finalUri.userInfo, isEmpty);
      });

      test('a user part signs in as its address means it', () async {
        final origin = await serve((request, _) => answer(request, 'x'));
        for (final (written, meant) in [
          ('me%40mail.test:p%3Aw%25', 'me@mail.test:p:w%'),
          ('m%C3%A9:pw', 'mé:pw'),
          ('key', 'key:'),
          ('%ff:pw', '%ff:pw'),
        ]) {
          await get('http://$written@127.0.0.1:${origin.port}/a');
          expect(
            origin.seen.removeLast().headers['authorization'],
            'Basic ${base64.encode(utf8.encode(meant))}',
            reason: written,
          );
        }
      });
    });

    group('on the wire', () {
      const ok = ['HTTP/1.1 200 OK', 'Content-Length: 0'];

      test('is what the list says and a Host, spelled as asked', () async {
        final origin = await serveRaw((request) => request.answer(ok));
        const headers = [
          ('Referer', 'https://site.test/'),
          ('x-lower', '1'),
          ('X-UPPER', '2'),
        ];
        await get(origin.url('/a'), headers: headers, keepSpelling: true);
        // Nothing of dart:io's own: no agent, no encoding, no length.
        expect(
          origin.seen.single.lines,
          unorderedEquals([
            'GET /a HTTP/1.1',
            'Host: 127.0.0.1:${origin.port}',
            'Referer: https://site.test/',
            'x-lower: 1',
            'X-UPPER: 2',
          ]),
        );

        origin.seen.clear();
        await get(origin.url('/a'), headers: headers);
        expect(
          origin.seen.single.lines,
          unorderedEquals([
            'GET /a HTTP/1.1',
            'host: 127.0.0.1:${origin.port}',
            'referer: https://site.test/',
            'x-lower: 1',
            'x-upper: 2',
          ]),
        );
      });

      test('the address is as it was written', () async {
        final origin = await serveRaw((request) => request.answer(ok));
        for (final path in [
          '/a%2fb/%7ec',
          '/a?acl=%2f*~x=%7e',
          '/a%2Fb/%7Ec?d=%2f%2F',
        ]) {
          final got = await get(origin.url('$path#e%2f'));
          expect(origin.seen.last.target, path);
          expect('${got.finalUri}', origin.url('$path#e%2f'));
        }
      });

      test('two pairs of a name are two lines, in order', () async {
        final origin = await serveRaw((request) => request.answer(ok));
        await get(
          origin.url('/a'),
          headers: const [
            ('X-Two', '2'),
            ('X-Other', 'x'),
            ('X-Two', '1'),
            ('Cookie', 'a=1'),
            ('Cookie', 'b=2'),
          ],
          keepSpelling: true,
        );
        final seen = origin.seen.single;
        expect(seen.named('x-two'), ['X-Two: 2', 'X-Two: 1']);
        expect(seen.named('cookie'), ['Cookie: a=1', 'Cookie: b=2']);
      });

      test('a Host of the list takes the place of the own one', () async {
        final origin = await serveRaw((request) => request.answer(ok));
        await get(
          origin.url('/a'),
          headers: const [('Host', 'Site.test:81')],
          keepSpelling: true,
        );
        expect(origin.seen.single.named('host'), ['Host: Site.test:81']);
      });

      test('a header dart:io cannot write is left out, that one '
          'alone', () async {
        final origin = await serveRaw((request) => request.answer(ok));
        await get(
          origin.url('/a'),
          headers: const [
            ('X-Before', '1'),
            ('X-Title', 'Füm'),
            ('X Space', '1'),
            ('X-Lines', 'a\r\nX-Evil: 1'),
            ('Host', 'füm.test'),
            ('X-After', '2'),
          ],
          keepSpelling: true,
        );
        expect(
          origin.seen.single.lines,
          unorderedEquals([
            'GET /a HTTP/1.1',
            'Host: 127.0.0.1:${origin.port}',
            'X-Before: 1',
            'X-After: 2',
          ]),
        );
      });
    });

    group('a redirect', () {
      test('is each of the statuses OkHttp takes for one, and no '
          'other', () async {
        final origin = await serve((request, _) {
          final status = int.tryParse(request.uri.path.substring(1));
          if (status == null) return answer(request, 'end');
          redirect(request, '/end', status: status);
        });
        for (final status in [300, 301, 302, 303, 307, 308]) {
          final got = await get(origin.url('/$status'));
          expect(got.finalUri.path, '/end', reason: '$status');
        }
        for (final status in [201, 304, 305, 306]) {
          final got = await get(origin.url('/$status'));
          expect(got.status, status);
          expect(got.finalUri.path, '/$status');
        }
      });

      test('that names two addresses leads to the last, as in '
          'OkHttp', () async {
        final origin = await serveRaw(
          (request) => request.answer(
            request.target == '/a'
                ? [
                    'HTTP/1.1 302 Found',
                    'Location: /b',
                    'Location: /c',
                    'Content-Length: 0',
                  ]
                : ['HTTP/1.1 200 OK', 'Content-Length: 0'],
          ),
        );
        expect((await get(origin.url('/a'))).finalUri.path, '/c');
      });

      test('to letters outside ASCII leads where its bytes say', () async {
        final origin = await serveRaw((request) {
          if (request.target != '/a') {
            return request.answer(['HTTP/1.1 200 OK', 'Content-Length: 0']);
          }
          // ü once as UTF-8, and once as the one byte an old server sends.
          request.send([
            ...ascii.encode('HTTP/1.1 302 Found\r\nLocation: /f'),
            0xc3,
            0xbc,
            ...ascii.encode('m?t=f'),
            0xfc,
            ...ascii.encode('m\r\nContent-Length: 0\r\n\r\n'),
          ]);
        });
        final got = await get(origin.url('/a'));
        expect(origin.seen.last.target, '/f%C3%BCm?t=f%FCm');
        expect('${got.finalUri}', origin.url('/f%C3%BCm?t=f%FCm'));
      });

      test('leads to the address as the site writes it, a whole one or a '
          'relative one', () async {
        var location = '';
        final origin = await serveRaw(
          (request) => request.answer(
            request.target.endsWith('/a')
                ? [
                    'HTTP/1.1 302 Found',
                    'Location: $location',
                    'Content-Length: 0',
                  ]
                : ['HTTP/1.1 200 OK', 'Content-Length: 0'],
          ),
        );
        for (final folder in ['/dir', '/dir%2f1']) {
          for (final (to, target) in [
            (origin.url('/b%2fc/%7ed?e'), '/b%2fc/%7ed?e'),
            (origin.url('/b?acl=%2f*~x=%7e'), '/b?acl=%2f*~x=%7e'),
            ('/b%2fc/%7ed', '/b%2fc/%7ed'),
            ('b%2fc?x=%7e', '$folder/b%2fc?x=%7e'),
            ('?x=%7e', '$folder/a?x=%7e'),
            ('b', '$folder/b'),
          ]) {
            location = to;
            final got = await get(origin.url('$folder/a'));
            expect(origin.seen.last.target, target, reason: to);
            expect('${got.finalUri}', origin.url(target), reason: to);
          }
        }
      });

      test('that leads nowhere is the answer itself', () async {
        for (final location in [
          null,
          'intent://film#Intent;end',
          'http://[bad',
          'http:/b',
          'http://site.test:99999/b',
        ]) {
          final origin = await serveRaw(
            (request) => request.answer([
              'HTTP/1.1 302 Found',
              if (location != null) 'Location: $location',
              'Content-Length: 5',
            ], 'moved'),
          );
          final got = await get(origin.url('/a'));
          expect(got.status, 302, reason: location);
          expect(got.body, 'moved', reason: location);
          expect('${got.finalUri}', origin.url('/a'), reason: location);
          expect(origin.seen, hasLength(1), reason: location);
        }
      });

      test('with a short body leaves its connection for the next '
          'request', () async {
        final origin = await serveRaw(
          (request) => request.target == '/a'
              ? request.answer([
                  'HTTP/1.1 301 Moved Permanently',
                  'Location: /b',
                  'Content-Length: 5',
                ], 'moved')
              : request.answer(['HTTP/1.1 200 OK', 'Content-Length: 3'], 'end'),
        );
        expect((await get(origin.url('/a'))).body, 'end');
        expect(origin.connections, 1);
      });

      test('whose body never ends is followed at once, and its connection '
          'dropped', () async {
        final origin = await serveRaw((request) {
          switch (request.target) {
            case '/silent': // No length, and the connection stays open.
              request.answer(['HTTP/1.1 302 Found', 'Location: /endless']);
            case '/endless':
              request.answer([
                'HTTP/1.1 302 Found',
                'Location: /end',
                'Transfer-Encoding: chunked',
              ]);
              unawaited(request.drip('1\r\nx\r\n'));
            default:
              request.answer(['HTTP/1.1 200 OK', 'Content-Length: 3'], 'end');
          }
        });
        // On a clock that stands still, whatever waits for a time never ends.
        final got = await runZoned(
          () => get(origin.url('/silent')),
          zoneSpecification: ZoneSpecification(
            createTimer: (_, parent, zone, time, callback) =>
                parent.createTimer(
                  zone,
                  time > Duration.zero ? const Duration(days: 1) : time,
                  callback,
                ),
          ),
        );
        expect(got.body, 'end');
        for (final redirect in origin.seen.take(2)) {
          await redirect.gone;
        }
      });

      test('that is one too many ends like the others', () async {
        final origin = await serveRaw(
          // No length, and the connection stays open.
          (request) => request.answer(['HTTP/1.1 302 Found', 'Location: /a']),
        );
        await expectLater(get(origin.url('/a')), throwsA(isA<HttpException>()));
        expect(origin.seen, hasLength(6));
        await origin.seen.last.gone;
      });
    });

    group('a body with neither a length nor chunks', () {
      const head = ['HTTP/1.1 200 OK', 'Connection: close'];

      test('is whole when the site closes the connection in good order, and '
          'then ours closes too', () async {
        final origin = await serveRaw(
          (request) => request
            ..answer(head, 'film')
            ..finish(),
        );
        expect((await get(origin.url('/a'))).body, 'film');
        await origin.seen.single.gone;
      });

      test('fails when the connection breaks, and names no address', () async {
        final origin = await serveRaw(
          (request) => request.answer(head, 'first'),
        );
        final body = StreamIterator((await ask(origin.url('/a'))).body);
        expect(await body.moveNext(), isTrue);
        expect(utf8.decode(body.current), 'first');
        origin.seen.single.hangUp(reset: true);
        await expectLater(
          body.moveNext(),
          throwsA(
            isA<HttpException>().having(
              (error) => '$error',
              'text',
              isNot(contains('127.0.0.1')),
            ),
          ),
        );
      });

      test('ends its connection when it is cancelled, unread or in the '
          'middle', () async {
        final origin = await serveRaw(
          (request) => request.answer(head, 'first'),
        );
        await (await ask(origin.url('/a'))).body.listen(null).cancel();
        await origin.seen.single.gone;

        final body = StreamIterator((await ask(origin.url('/a'))).body);
        expect(await body.moveNext(), isTrue);
        await body.cancel();
        await origin.seen.last.gone;
      });

      test('waits for its reader', () async {
        final piece = Uint8List(64 * 1024);
        const pieces = 512;
        var sent = 0;
        Stream<List<int>> film() async* {
          for (; sent < pieces; sent++) {
            yield piece;
          }
        }

        final origin = await serve((request, _) {
          request.response
            ..persistentConnection = false
            ..headers.chunkedTransferEncoding = false;
          return request.response.addStream(film());
        });
        final got = await ask(origin.url('/film'));
        expect(got.response.contentLength, -1);
        var bytes = 0;
        final end = Completer<void>();
        final reading = got.body.listen(
          (piece) => bytes += piece.length,
          onDone: end.complete,
        )..pause();
        for (var before = -1; before != sent;) {
          before = sent;
          await Future<void>.delayed(const Duration(milliseconds: 500));
        }
        // All of it is in the sockets' buffers, up to 4 MiB in each on a Mac.
        expect(bytes, 0);
        expect(sent, lessThan(pieces ~/ 2));

        reading.resume();
        await end.future;
        expect(bytes, pieces * piece.length);
      });

      test('is unpacked when the client unpacks', () async {
        final packed = gzip.encode(utf8.encode('#EXTM3U\n'));
        final origin = await serveRaw(
          (request) => request
            ..answer([...head, 'Content-Encoding: gzip'])
            ..send(packed)
            ..finish(),
        );
        expect((await get(origin.url('/a'))).body, '#EXTM3U\n');

        client.autoUncompress = false;
        final got = await ask(origin.url('/a'));
        expect(await got.body.expand((piece) => piece).toList(), packed);
      });

      test('is not one whose chunks are announced in another '
          'spelling', () async {
        final origin = await serveRaw(
          (request) => request.answer([
            'HTTP/1.1 200 OK',
            'Transfer-Encoding: ${request.target.substring(1)}',
          ], '4\r\nfilm\r\n0\r\n\r\n'),
        );
        for (final chunks in ['chunked', 'Chunked', 'x,chunked']) {
          final got = await get(origin.url('/$chunks'));
          expect(got.body, 'film', reason: chunks);
        }
        expect(origin.connections, 1);
      });

      test('is not what an answer without any has: its connection takes the '
          'next request', () async {
        final origin = await serveRaw(
          (request) => request.answer([
            switch (request.target) {
              '/none' => 'HTTP/1.1 204 No Content',
              '/same' => 'HTTP/1.1 304 Not Modified',
              _ => 'HTTP/1.1 200 OK',
            },
          ]),
        );
        for (final (method, path) in [
          ('HEAD', '/film'),
          ('GET', '/none'),
          ('GET', '/same'),
          ('HEAD', '/film'),
        ]) {
          expect((await get(origin.url(path), method: method)).body, '');
        }
        expect(origin.connections, 1);
      });
    });

    group('a request that gets no answer', () {
      const ok = ['HTTP/1.1 200 OK', 'Content-Length: 0'];

      test('because the site was just closing the connection goes out once '
          'more', () async {
        for (final method in ['GET', 'HEAD']) {
          for (final reset in [false, true]) {
            var asked = 0;
            final origin = await serveRaw(
              (request) => ++asked == 2
                  ? request.hangUp(reset: reset)
                  : request.answer(ok),
            );
            for (var i = 0; i < 2; i++) {
              final got = await get(origin.url('/a'), method: method);
              expect(got.status, 200);
            }
            expect(origin.seen, hasLength(3));
            expect(origin.connections, 2);
          }
        }
      });

      test('is made twice at most, and once when it is neither a GET nor a '
          'HEAD', () async {
        final origin = await serveRaw((request) => request.hangUp());
        for (final (method, times) in [('GET', 2), ('HEAD', 2), ('POST', 1)]) {
          origin.seen.clear();
          await expectLater(
            get(origin.url('/a'), method: method),
            throwsA(isA<HttpException>()),
          );
          expect(origin.seen, hasLength(times), reason: method);
        }
      });

      test('is made again at each hop of a redirect', () async {
        final before = <String>{};
        final origin = await serveRaw((request) {
          if (before.add(request.target)) return request.hangUp();
          request.answer(
            request.target == '/a'
                ? ['HTTP/1.1 302 Found', 'Location: /b', 'Content-Length: 0']
                : ok,
          );
        });
        final got = await get(origin.url('/a'));
        expect(got.finalUri.path, '/b');
        expect(origin.seen.map((s) => s.target), ['/a', '/a', '/b', '/b']);
      });

      test('has no time of its own the second time', () async {
        const limit = Duration(milliseconds: 500);
        var asked = 0;
        final origin = await serveRaw((request) async {
          final first = ++asked == 1;
          await Future<void>.delayed(limit * 0.6);
          if (first) return request.hangUp();
          request.answer(ok);
        });
        await expectLater(
          get(origin.url('/a'), within: limit),
          throwsA(isA<TimeoutException>()),
        );
        expect(origin.seen, hasLength(2));
      });

      test('but one below 200 has failed, with its connection', () async {
        final origin = await serveRaw(
          (request) => request.answer(
            request.target == '/a'
                ? ok
                : ['HTTP/1.1 ${request.target.substring(1)} x'],
          ),
        );
        // Its real answer would come over this connection, to someone else.
        for (final status in [101, 102, 103]) {
          await expectLater(
            get(origin.url('/$status')),
            throwsA(isA<HttpException>()),
            reason: '$status',
          );
          await origin.seen.last.gone;
        }
        expect(origin.seen, hasLength(3));
        expect((await get(origin.url('/a'))).status, 200);
      });
    });

    test('whatever fails after the answer has come ends its '
        'connection', () async {
      final origin = await serveRaw((request) {
        request.answer([
          'HTTP/1.1 200 OK',
          'Set-Cookie: a=1',
          'Transfer-Encoding: chunked',
        ]);
        return request.drip('1\r\nx\r\n');
      });
      await expectLater(
        fetchUpstream(
          client,
          method: 'GET',
          uri: Uri.parse(origin.url('/a')),
          headersFor: (_) => const [],
          onSetCookie: (_, _) => throw const FormatException(),
        ),
        throwsA(isA<FormatException>()),
      );
      await origin.seen.single.gone;
    });

    test('a source that does not answer in time is given up, and so is its '
        'request', () async {
      final origin = await serveRaw((request) {
        // The first hop answers, the next one never does.
        if (request.target == '/a') {
          request.answer([
            'HTTP/1.1 302 Found',
            'Location: /b',
            'Content-Length: 0',
          ]);
        }
      });
      await expectLater(
        get(origin.url('/a'), within: const Duration(seconds: 1)),
        throwsA(isA<TimeoutException>()),
      );
      expect(origin.seen.last.target, '/b');
      await origin.seen.last.gone;
    });

    test('all the redirects have one time between them', () async {
      const limit = Duration(milliseconds: 500);
      final origin = await serveRaw((request) async {
        await Future<void>.delayed(limit * 0.3);
        request.answer([
          'HTTP/1.1 302 Found',
          'Location: /a',
          'Content-Length: 0',
        ]);
      });
      // Six hops of 150 ms each, which are too many.
      await expectLater(
        get(origin.url('/a'), within: limit),
        throwsA(isA<TimeoutException>()),
      );
    });

    test('time that runs out while it connects counts too', () async {
      const limit = Duration(milliseconds: 100);
      client.connectionFactory = (uri, _, _) async {
        await Future<void>.delayed(limit * 2);
        return Socket.startConnect(uri.host, uri.port);
      };
      final origin = await serveRaw((_) {});
      await expectLater(
        get(origin.url('/a'), within: limit),
        throwsA(isA<TimeoutException>()),
      );
      expect(origin.seen, isEmpty);
    });

    test('one that nobody waits for any more is ended, before its answer or '
        'on its way there; and later that ends no body', () async {
      final gone = Completer<void>();
      final origin = await serveRaw((request) {
        if (request.target == '/a') {
          request.answer(['HTTP/1.1 200 OK', 'Content-Length: 10'], 'first');
        }
      });
      Future<UpstreamAnswer> ask(String path, Future<void> gone) =>
          fetchUpstream(
            client,
            method: 'GET',
            uri: Uri.parse(origin.url(path)),
            headersFor: (_) => const [],
            gone: gone,
          );
      final answered = await ask('/a', gone.future);
      final waiting = expectLater(
        ask('/b', gone.future),
        throwsA(isA<Exception>()),
      );
      while (origin.seen.length < 2) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      gone.complete();
      await waiting;
      await origin.seen.last.gone;
      // It isn't sent a second time.
      expect(origin.seen, hasLength(2));
      origin.seen.first.send('later');
      expect(await utf8.decoder.bind(answered.body).join(), 'firstlater');
    });

    test('a limit that is kept cuts no body', () async {
      final sendRest = Completer<void>();
      final origin = await serveRaw((request) async {
        request.answer(['HTTP/1.1 200 OK', 'Content-Length: 10'], 'first');
        await sendRest.future;
        request.send('later');
      });
      const limit = Duration(milliseconds: 500);
      final got = await fetchUpstream(
        client,
        method: 'GET',
        uri: Uri.parse(origin.url('/a')),
        headersFor: (_) => const [],
        within: limit,
      );
      Timer(limit * 2, sendRest.complete);
      expect(await utf8.decoder.bind(got.body).join(), 'firstlater');
    });
  });
}
