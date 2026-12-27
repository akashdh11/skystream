import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sky_player_mpv/src/engine/subtitle_fetch.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

const _srt = '1\n00:00:01,000 --> 00:00:02,000\nGood evening.\n';
const _mostBytes = 10 * 1024 * 1024;

/// The two files of a VobSub.
const _pictures = [0, 0, 1, 0xba];
const _index = '# VobSub index file, v7 (do not modify this line!)\n';

/// Far longer than any test: only the tests of the time limit wait for it.
const _long = Duration(hours: 1);

void main() {
  /// A server on this computer that gives each request to [answer].
  Future<HttpServer> serve(
    FutureOr<void> Function(HttpRequest request) answer,
  ) async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    server.listen(answer);
    return server;
  }

  Uri at(HttpServer server, String path) =>
      Uri.parse('http://127.0.0.1:${server.port}$path');

  /// A server that leads from each of [paths] to its address. Anything else is
  /// the subtitle.
  Future<HttpServer> leading(
    Map<String, String> paths, [
    void Function(HttpRequest request)? see,
  ]) => serve((request) {
    see?.call(request);
    final response = request.response;
    if (paths[request.uri.path] case final address?) {
      response
        ..statusCode = 302
        ..headers.set('location', address);
    } else {
      response.write(_srt);
    }
    return response.close();
  });

  Future<void> send(HttpRequest request, List<int> body) {
    request.response.add(body);
    return request.response.close();
  }

  Future<FetchedSubtitle?> fetch(
    Uri uri, {
    Map<String, String> headers = const {},
  }) => SubtitleFetch(
    ExternalSubtitle(uri: uri, headers: headers),
    limit: _long,
    waits: const [Duration.zero, Duration.zero],
  ).result;

  /// A folder of the test's own.
  Directory folder() {
    final folder = Directory.systemTemp.createTempSync('subtitle_fetch_test_');
    addTearDown(() => folder.deleteSync(recursive: true));
    return folder;
  }

  /// What mpv gets, by the ends of their names: first the one to open.
  Future<Map<String, String>> filesOf(FetchedSubtitle fetched) =>
      fetched.withFile((path) async {
        final others = File(path).parent.listSync().cast<File>();
        return {
          for (final file in [File(path), ...others])
            file.path.replaceFirst(p.withoutExtension(path), ''): latin1.decode(
              file.readAsBytesSync(),
            ),
        };
      });

  // Names only: a value in the output of a test would be a secret given away.
  List<String> namesOf(HttpHeaders headers) {
    final names = <String>[];
    headers.forEach((name, _) => names.add(name));
    return names..sort();
  }

  group('over the network', () {
    test('a subtitle is fetched with its own headers only', () async {
      late HttpHeaders seen;
      final server = await serve((request) {
        seen = request.headers;
        return send(request, utf8.encode(_srt));
      });
      final own = {
        'Referer': 'https://film.example/',
        'Cookie': 'made=up',
        'X-Pass': 'made up',
        'User-Agent': 'Made/1.0',
      };

      final fetched = await fetch(at(server, '/1.srt'), headers: own);

      expect(utf8.decode(fetched!.bytes), _srt);
      expect(namesOf(seen), [
        ...['accept-encoding', 'cookie', 'host', 'referer'],
        ...['user-agent', 'x-pass'],
      ]);
      for (final MapEntry(key: name, :value) in own.entries) {
        expect(seen.value(name) == value, isTrue, reason: name);
      }
    });

    test('a header the connection makes itself, or that HTTP cannot carry, is '
        'left out', () async {
      late HttpHeaders seen;
      final server = await serve((request) {
        seen = request.headers;
        return send(request, utf8.encode(_srt));
      });
      final fetched = await fetch(
        at(server, '/1.srt'),
        headers: {
          'Range': 'bytes=0-9',
          'If-None-Match': '"1"',
          'If-Modified-Since': 'Tue, 22 Dec 2026 00:00:00 GMT',
          'Accept-Encoding': 'br',
          'Connection': 'Upgrade',
          'Content-Length': '5',
          'Transfer-Encoding': 'chunked',
          'Not a name': '1',
          'X-Letter': 'ü',
          'X-Break': 'a\r\nX-More: b',
          'X-Empty': ' ',
          'X-Good': '1',
        },
      );
      expect(utf8.decode(fetched!.bytes), _srt);
      expect(namesOf(seen), [
        ...['accept-encoding', 'host', 'user-agent', 'x-good'],
      ]);
      expect(seen.host, '127.0.0.1');
      expect(seen.value('accept-encoding'), 'gzip');
    });

    test('its headers go to every host, but Authorization and Host stay at the '
        'source', () async {
      const own = {
        'Cookie': 'made=up',
        'Referer': 'https://film.example/',
        'User-Agent': 'Made/1.0',
        'Host': 'film.example',
        'Authorization': 'made up',
      };
      final seen = <String, List<String>>{};
      void see(HttpRequest request) => seen[request.uri.path] = [
        for (final MapEntry(key: name, :value) in own.entries)
          if (request.headers.value(name) == value) name,
      ];
      final there = <String, String>{'/subs/1.srt': '2.srt'};
      final elsewhere = <String, String>{'/files/3': '4'};
      final source = await leading(there, see);
      final other = await leading(elsewhere, see);
      there['/subs/2.srt'] = '${at(other, '/files/3')}';
      elsewhere['/files/4'] = '${at(source, '/subs/5.srt')}';

      expect(await fetch(at(source, '/subs/1.srt'), headers: own), isNotNull);
      const everywhere = ['Cookie', 'Referer', 'User-Agent'];
      expect(seen, {
        '/subs/1.srt': [...everywhere, 'Host', 'Authorization'],
        '/subs/2.srt': [...everywhere, 'Host', 'Authorization'],
        '/files/3': everywhere,
        '/files/4': everywhere,
        '/subs/5.srt': [...everywhere, 'Host'],
      });
    });

    group('a server that', () {
      const waits = [Duration(milliseconds: 1), Duration(milliseconds: 2)];

      /// What comes of a subtitle whose server gives these answers one after the
      /// other, and how often it was asked. It hangs up in the middle of a 0.
      Future<(String?, int)> fetchFrom(List<int> answers) async {
        var asked = 0;
        final server = await serve((request) async {
          final status = answers[asked++];
          if (status == 200) return send(request, utf8.encode(_srt));
          if (status > 0) {
            request.response.statusCode = status;
            return send(request, utf8.encode('Not now.'));
          }
          final socket = await request.response.detachSocket(
            writeHeaders: false,
          );
          socket.write('HTTP/1.1 200 OK\r\nContent-Length: 999\r\n\r\n1\n00:');
          await socket.close();
        });
        final fetched = await SubtitleFetch(
          ExternalSubtitle(uri: at(server, '/1.srt')),
          limit: _long,
          waits: waits,
        ).result;
        return (fetched == null ? null : utf8.decode(fetched.bytes), asked);
      }

      test('is busy or hangs up is asked again', () async {
        expect(await fetchFrom([503, 200]), (_srt, 2));
        expect(await fetchFrom([0, 429, 200]), (_srt, 3));
      });

      test('stays so is asked three times', () async {
        expect(await fetchFrom([503, 502, 500, 200]), (null, 3));
        expect(await fetchFrom([0, 0, 0, 200]), (null, 3));
      });

      test('has no such file, or gives it to nobody, is asked once', () async {
        for (final status in [401, 403, 404, 410]) {
          expect(await fetchFrom([status, 200]), (null, 1), reason: '$status');
        }
      });

      test('is busy is left alone once nobody wants the subtitle', () async {
        var asked = 0;
        final wasAsked = Completer<void>();
        final server = await serve((request) async {
          asked++;
          request.response.statusCode = 503;
          await request.response.close();
          if (!wasAsked.isCompleted) wasAsked.complete();
        });
        final it = SubtitleFetch(
          ExternalSubtitle(uri: at(server, '/1.srt')),
          limit: _long,
          waits: const [Duration(milliseconds: 50)],
        );
        await wasAsked.future;
        it.cancel();
        expect(await it.result, isNull);
        await Future<void>.delayed(const Duration(milliseconds: 150));
        expect(asked, 1);
      });
    });

    test('only an answer that says where to leads on', () async {
      final server = await serve((request) {
        final path = request.uri.path;
        if (path == '/1.srt') return send(request, utf8.encode(_srt));
        request.response.statusCode = int.parse(path.substring(1, 4));
        if (!path.endsWith('nowhere')) {
          request.response.headers.set('location', '/1.srt');
        }
        return request.response.close();
      });
      for (final status in [301, 302, 303, 307, 308]) {
        expect(
          await fetch(at(server, '/$status')),
          isNotNull,
          reason: '$status',
        );
      }
      for (final path in ['/300', '/304', '/201', '/302nowhere']) {
        final fetched = await fetch(at(server, path));
        expect(fetched?.bytes ?? [], isEmpty, reason: path);
      }
    });

    test('an address with letters of its own leads on as well', () async {
      final asked = <String>[];
      final server = await serve((request) async {
        asked.add('${request.uri}');
        if (asked.length > 1) return send(request, utf8.encode(_srt));
        final socket = await request.response.detachSocket(writeHeaders: false);
        socket.add(
          utf8.encode(
            'HTTP/1.1 302 Found\r\nContent-Length: 0\r\nConnection: close\r\n'
            'Location: /фильм 1.srt?a=%2Fü\r\n\r\n',
          ),
        );
        await socket.flush();
        await socket.close();
      });
      expect(await fetch(at(server, '/1')), isNotNull);
      expect(asked.last, '${Uri.parse('/фильм 1.srt?a=%2Fü')}');
    });

    test('ten redirects are followed, but not one more', () async {
      var asked = 0;
      final server = await serve((request) {
        asked++;
        final left = int.tryParse(request.uri.path.substring(1));
        return switch (left) {
          0 => send(request, utf8.encode(_srt)),
          final left? => request.response.redirect(Uri(path: '/${left - 1}')),
          // In a circle.
          null => request.response.redirect(Uri(path: request.uri.path)),
        };
      });
      expect(await fetch(at(server, '/10')), isNotNull);
      for (final path in ['/11', '/round']) {
        asked = 0;
        expect(await fetch(at(server, path)), isNull, reason: path);
        expect(asked, 11, reason: path);
      }
    });

    test('a redirect leads to http and https only', () async {
      final file = File(p.join(folder().path, 'own.srt'))
        ..writeAsStringSync(_srt);
      final paths = <String, String>{};
      final server = await leading(paths);
      for (final address in [
        '${file.uri}',
        'edl://${file.path}',
        'data:text/plain,hello',
        'ftp://127.0.0.1/1.srt',
        'http:///1.srt',
        '//',
        'http://[',
      ]) {
        paths['/1.srt'] = address;
        expect(await fetch(at(server, '/1.srt')), isNull, reason: address);
      }
    });

    test('nobody waits for what comes with a redirect', () async {
      final left = Completer<void>();
      final server = await serve((request) async {
        if (request.uri.path != '/1.srt') {
          // The first connection must have ended by now.
          await left.future;
          return send(request, utf8.encode(_srt));
        }
        final socket = await request.response.detachSocket(writeHeaders: false);
        final gone = socket.drain<void>().then<void>((_) {}, onError: (_) {});
        unawaited(gone.then(left.complete));
        unawaited(socket.done.then<void>((_) {}, onError: (_) {}));
        socket.write(
          'HTTP/1.1 302 Found\r\nLocation: /2.srt\r\nContent-Length: 1000\r\n'
          '\r\nIt is not here any more, and',
        );
        await socket.flush();
        await left.future;
        socket.destroy();
      });
      expect(await fetch(at(server, '/1.srt')), isNotNull);
    });

    test('a refusal is no subtitle', () async {
      final server = await serve((request) {
        request.response.statusCode = int.parse(request.uri.path.substring(1));
        return send(request, utf8.encode(_srt));
      });
      for (final status in [401, 403, 404, 500]) {
        expect(await fetch(at(server, '/$status')), isNull, reason: '$status');
      }
    });

    test('nobody there is no subtitle', () async {
      final server = await serve((_) {});
      final gone = at(server, '/1.srt');
      await server.close(force: true);
      expect(await fetch(gone), isNull);
    });

    test(
      'what is packed for the way is unpacked, a packed file is not',
      () async {
        final packed = gzip.encode(utf8.encode(_srt));
        final server = await serve((request) {
          if (request.uri.path == '/way') {
            request.response.headers.set('content-encoding', 'gzip');
          }
          return send(request, packed);
        });
        expect(utf8.decode((await fetch(at(server, '/way')))!.bytes), _srt);
        expect((await fetch(at(server, '/1.gz')))!.bytes, packed);
      },
    );

    test('ten mebibytes are taken, but not one more', () async {
      final server = await serve((request) async {
        final response = request.response;
        switch (request.uri.path) {
          case '/most':
            await send(request, Uint8List(_mostBytes));
          case '/said':
            // It says so and sends no more: nobody waits for it.
            response
              ..contentLength = _mostBytes + 1
              ..add([0]);
            await response.flush();
          case '/unsaid':
            await send(request, Uint8List(_mostBytes + 1));
          case '/packed':
            response.headers.set('content-encoding', 'gzip');
            await send(request, gzip.encode(Uint8List(_mostBytes + 1)));
        }
      });
      expect((await fetch(at(server, '/most')))?.bytes, hasLength(_mostBytes));
      for (final path in ['/said', '/unsaid', '/packed']) {
        expect(await fetch(at(server, path)), isNull, reason: path);
      }
    });

    test('an endless one is broken off', () async {
      final brokenOff = Completer<void>();
      final server = await serve((request) async {
        request.response.headers.chunkedTransferEncoding = false;
        final socket = await request.response.detachSocket();
        final gone = socket.drain<void>().then<void>((_) {}, onError: (_) {});
        unawaited(gone.then(brokenOff.complete));
        unawaited(socket.done.then<void>((_) {}, onError: (_) {}));
        while (!brokenOff.isCompleted) {
          socket.add(Uint8List(1 << 16));
          try {
            await socket.flush();
          } on SocketException {
            break;
          }
        }
        socket.destroy();
      });
      expect(await fetch(at(server, '/1.srt')), isNull);
      await brokenOff.future;
    });

    test('less than was promised is no subtitle', () async {
      final server = await serve((request) async {
        request.response.contentLength = _srt.length + 1;
        final socket = await request.response.detachSocket();
        socket.write(_srt);
        await socket.flush();
        socket.destroy();
      });
      expect(await fetch(at(server, '/1.srt')), isNull);
    });

    test('a subtitle has fifteen seconds in all', () {
      fakeAsync((async) {
        final client = _Silent();
        Object? result = 'nothing yet';
        HttpOverrides.runZoned(
          () => SubtitleFetch(
            ExternalSubtitle(uri: Uri.parse('https://subs.example/1.srt')),
          ).result.then((fetched) => result = fetched),
          createHttpClient: (_) => client,
        );
        async.elapse(const Duration(milliseconds: 14999));
        expect(result, 'nothing yet');
        expect(client.closed, isFalse);
        async.elapse(const Duration(milliseconds: 1));
        expect(result, isNull);
        expect(client.closed, isTrue);
      });
    });

    test('a server that only drips gets no more time', () async {
      final server = await serve((request) async {
        final socket = await request.response.detachSocket();
        var isThere = true;
        void end(Object? _) => isThere = false;
        unawaited(socket.drain<void>().then(end, onError: end));
        unawaited(socket.done.then(end, onError: end));
        while (isThere) {
          socket.write('.');
          await Future<void>.delayed(const Duration(milliseconds: 5));
        }
      });
      final fetching = SubtitleFetch(
        ExternalSubtitle(uri: at(server, '/1.srt')),
        limit: const Duration(milliseconds: 300),
      );
      expect(await fetching.result, isNull);
    });

    test('all redirects together get no more time', () async {
      var asked = 0;
      final server = await serve((request) async {
        asked++;
        await Future<void>.delayed(const Duration(milliseconds: 100));
        final left = int.parse(request.uri.path.substring(1));
        if (left == 0) return send(request, utf8.encode(_srt));
        return request.response.redirect(Uri(path: '/${left - 1}'));
      });
      final fetching = SubtitleFetch(
        ExternalSubtitle(uri: at(server, '/9')),
        limit: const Duration(milliseconds: 300),
      );
      expect(await fetching.result, isNull);
      expect(asked, lessThan(10));
    });

    test(
      'one that is called off between two redirects asks no further',
      () async {
        var asked = 0;
        final server = await serve((request) {
          asked++;
          return request.response.redirect(Uri(path: '/2.srt'));
        });
        late final SubtitleFetch fetching;
        final client = _Interrupted(() => fetching.cancel());
        HttpOverrides.runZoned(
          () => fetching = SubtitleFetch(
            ExternalSubtitle(uri: at(server, '/1.srt')),
            limit: _long,
          ),
          createHttpClient: (_) => client,
        );
        expect(await fetching.result, isNull);
        await expectLater(client.second.future, throwsStateError);
        expect(asked, 1);
      },
    );

    test('one that is called off ends at once', () async {
      // While it waits for its answer, and while TLS isn't set up yet.
      for (final scheme in ['http', 'https']) {
        final asked = Completer<Socket>(), left = Completer<void>();
        final server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
        addTearDown(server.close);
        server.listen((socket) {
          addTearDown(socket.destroy);
          socket.listen(
            (_) => asked.complete(socket),
            onError: (_) {},
            onDone: left.complete,
          );
        });
        final fetching = SubtitleFetch(
          ExternalSubtitle(
            uri: Uri.parse('$scheme://127.0.0.1:${server.port}/1.srt'),
          ),
          limit: _long,
        );
        await asked.future;
        fetching.cancel();
        expect(await fetching.result, isNull, reason: scheme);
        // The connection ends as well. Dart keeps a half-made one until the
        // server says something.
        if (scheme == 'http') await left.future;
      }
    });

    test('one that is there already cannot be called off', () async {
      final server = await serve((request) => send(request, utf8.encode(_srt)));
      final fetching = SubtitleFetch(
        ExternalSubtitle(uri: at(server, '/1.srt')),
      );
      final fetched = await fetching.result;
      fetching.cancel();
      expect(fetched, isNotNull);
      expect(await fetching.result, same(fetched));
    });
  });

  group('from this computer', () {
    test('a file is read', () async {
      final file = File(p.join(folder().path, 'Film №1 100%.srt'))
        ..writeAsStringSync(_srt);
      final fetched = await fetch(file.uri);
      expect(utf8.decode(fetched!.bytes), _srt);
      expect(fetched.ending, '.srt');
    });

    test('what is no file or too large is no subtitle', () async {
      final own = folder();
      expect(await fetch(own.uri), isNull);
      expect(await fetch(own.uri.resolve('missing.srt')), isNull);
      final large = File(p.join(own.path, 'large.srt'));
      large.openSync(mode: FileMode.write)
        ..truncateSync(_mostBytes + 1)
        ..closeSync();
      expect(await fetch(large.uri), isNull);
      large.openSync(mode: FileMode.append)
        ..truncateSync(_mostBytes)
        ..closeSync();
      expect((await fetch(large.uri))?.bytes, hasLength(_mostBytes));
    });

    test('a VobSub comes with the index beside it', () async {
      final own = folder();
      final pictures = File(p.join(own.path, 'Film.en.sub'))
        ..writeAsBytesSync(_pictures);
      Future<Map<String, String>> files() async =>
          filesOf((await fetch(pictures.uri))!);

      const alone = {'.sub': '\x00\x00\x01\xba'};
      expect(await files(), alone);

      final beside = File(p.join(own.path, 'Film.en.idx'))
        ..writeAsStringSync(_index);
      File(p.join(own.path, 'Film.idx')).writeAsStringSync('${_index}another');
      expect(await files(), {'.idx': _index, ...alone});
      expect((await files()).keys.first, '.idx');

      // It would be opened as whatever it is.
      for (final other in ['', '#EXTM3U\n', '${_index}c=IN IP4 10.0.0.1\n']) {
        beside.writeAsStringSync(other);
        expect(await files(), alone, reason: other);
      }
    });

    test('and by its index too, with the pictures beside that', () async {
      final own = folder();
      final index = File(p.join(own.path, 'Film.idx'))
        ..writeAsStringSync(_index);
      expect(await fetch(index.uri), isNull, reason: 'it shows nothing');

      File(p.join(own.path, 'Film.sub')).writeAsBytesSync(_pictures);
      final files = await filesOf((await fetch(index.uri))!);
      expect(files, {'.idx': _index, '.sub': '\x00\x00\x01\xba'});
      expect(files.keys.first, '.idx');
    });

    test('an address of another kind is not followed', () async {
      final path = File(p.join(folder().path, '1.srt'))
        ..writeAsStringSync(_srt);
      for (final address in [
        path.path,
        'edl://${path.path}',
        'data:text/plain,hello',
        'ftp://127.0.0.1/1.srt',
        'http:///1.srt',
        '',
      ]) {
        expect(await fetch(Uri.parse(address)), isNull, reason: address);
      }
    });
  });

  group('a VobSub from the net', () {
    const alone = {'.sub': '\x00\x00\x01\xba'};
    const both = {'.idx': _index, ...alone};

    /// A server that has [files], by their addresses. It keeps in [asked] what it
    /// was asked for, with the names of our headers.
    Future<HttpServer> having(Map<String, Object> files, List<String> asked) =>
        serve((request) async {
          final names = namesOf(
            request.headers,
          ).where((name) => const {'authorization', 'cookie'}.contains(name));
          asked.add('${request.uri} ${names.join(' ')}'.trim());
          switch (files['${request.uri}']) {
            case final String text:
              await send(request, latin1.encode(text));
            case final List<int> bytes:
              await send(request, bytes);
            case final Uri next:
              request.response
                ..statusCode = 302
                ..headers.set('location', '$next');
              await request.response.close();
            case final other:
              request.response.statusCode = other is int ? other : 404;
              await request.response.close();
          }
        });
    const headers = {'Cookie': 'a=b', 'Authorization': 'made up'};

    test('brings the index of the same address along, asked for once and with '
        'the same headers', () async {
      for (final (first, second) in [
        (
          '/a%20b/Film.en.sub?sign=x%2Fy.sub',
          '/a%20b/Film.en.idx?sign=x%2Fy.sub',
        ),
        ('/FILM.SUB', '/FILM.IDX'),
        // By its index, and then for the pictures.
        ('/Film.idx?a=1', '/Film.sub?a=1'),
      ]) {
        final asked = <String>[];
        Object content(String path) =>
            path.toLowerCase().contains('.idx') ? _index : _pictures;
        final server = await having({
          first: content(first),
          second: content(second),
        }, asked);
        final fetched = await fetch(at(server, first), headers: headers);
        final files = await filesOf(fetched!);
        expect(files, both);
        expect(files.keys.first, '.idx');
        expect(asked, [
          '$first authorization cookie',
          '$second authorization cookie',
        ]);
      }
    });

    test('comes alone where there is none, or something else', () async {
      for (final other in <Object>[
        404,
        503,
        '<html></html>',
        '${_index}c=IN IP4 10.0.0.1\n',
      ]) {
        final asked = <String>[];
        final server = await having({
          '/1.sub': _pictures,
          '/1.idx': other,
        }, asked);
        final fetched = await fetch(at(server, '/1.sub'));
        expect(await filesOf(fetched!), alone, reason: '$other');
        expect(asked, ['/1.sub', '/1.idx'], reason: '$other');
      }
    });

    test('is no matter for any other subtitle, and an index without pictures '
        'is none', () async {
      final asked = <String>[];
      final server = await having({
        '/1.sub': '{1}{25}Good evening.',
        '/1.idx': _index,
        '/pictures': _pictures,
        '/2.idx': _index,
      }, asked);
      expect((await fetch(at(server, '/1.sub')))?.ending, '.sub');
      // There is no name to put another ending on.
      expect((await fetch(at(server, '/pictures')))?.bytes, _pictures);
      expect(asked, ['/1.sub', '/pictures']);
      expect(await fetch(at(server, '/2.idx')), isNull);
    });

    test('that only the last address of a way has a name for: there, and with '
        'no more than went there before', () async {
      final asked = <String>[], askedFirst = <String>[];
      final last = await having({
        '/f/Film.sub?t=1': _pictures,
        '/f/Film.idx?t=1': _index,
      }, asked);
      final first = await having({
        '/download?id=5': at(last, '/f/Film.sub?t=1'),
      }, askedFirst);
      final fetched = await fetch(
        at(first, '/download?id=5'),
        headers: headers,
      );
      expect(await filesOf(fetched!), both);
      expect(askedFirst, ['/download?id=5 authorization cookie']);
      expect(asked, ['/f/Film.sub?t=1 cookie', '/f/Film.idx?t=1 cookie']);
    });

    test('shows without its index where that takes too long, and not at all '
        'once it is called off', () async {
      for (final isCalledOff in [false, true]) {
        final hangs = Completer<void>();
        final server = await serve((request) {
          if (request.uri.path == '/1.sub') return send(request, _pictures);
          hangs.complete();
        });
        late void Function() timeIsUp;
        final fetching = runZoned(
          () => SubtitleFetch(
            ExternalSubtitle(uri: at(server, '/1.sub')),
            limit: _long,
          ),
          zoneSpecification: ZoneSpecification(
            createTimer: (self, parent, zone, after, call) {
              if (after == _long) timeIsUp = call;
              return parent.createTimer(zone, after, call);
            },
          ),
        );
        await hangs.future;
        isCalledOff ? fetching.cancel() : timeIsUp();
        final fetched = await fetching.result;
        expect(fetched?.bytes, isCalledOff ? isNull : _pictures);
      }
    });
  });

  group('what leads elsewhere is no subtitle:', () {
    // mpv would go there with the cookie of the film, or open files of this
    // computer: it trusts what lies on the disk.
    Future<void> expectRefused(String text) async {
      final file = File(p.join(folder().path, '1.srt'))
        ..writeAsStringSync(text);
      final fetched = await fetch(file.uri);
      expect(fetched, isNull, reason: text.trim().split('\n').first);
    }

    test('a playlist', () async {
      await expectRefused(
        '#EXTM3U\n#EXT-X-TARGETDURATION:9\nhttp://other.example/1.vtt\n',
      );
      await expectRefused('\uFEFF\n#EXTM3U\n1.vtt\n');
    });

    test("mpv's EDL", () {
      return expectRefused('# mpv EDL v0\nhttp://other.example/1.srt\n');
    });

    test('DASH', () async {
      await expectRefused(
        '<?xml version="1.0"?>\n<MPD profiles="urn:mpeg:dash:profile">',
      );
      await expectRefused('<MPD profiles="urn:3GPP:PSS:profile:DASH1">');
      // FFmpeg looks for both words, wherever they are.
      await expectRefused(
        '<!-- URN:MPEG:DASH:PROFILE -->\n${' ' * 100000}<mpd>',
      );
    });

    test('SDP', () async {
      const media = 'm=video 5004 RTP/AVP 96\r\n';
      await expectRefused('v=0\r\nc=IN IP4 127.0.0.1\r\n$media');
      await expectRefused('v=0\nc=IN IP6 ::1\n$media');
    });

    test("FFmpeg's list of files", () {
      return expectRefused('ffconcat version 1.0\nfile 1.srt\n');
    });

    test('a cue sheet, whichever command comes first', () async {
      const file = 'FILE "/film.wav" WAVE\nTRACK 01 AUDIO\nINDEX 01 00:00:00\n';
      for (final command in [
        ...['CATALOG', 'CDTEXTFILE', 'FILE', 'FLAGS', 'INDEX', 'ISRC', 'MCN'],
        ...['MESSAGE', 'PERFORMER', 'POSTGAP', 'PREGAP', 'REM', 'SONGWRITER'],
        ...['TITLE', 'TRACK'],
      ]) {
        await expectRefused('$command 1\n$file');
      }
      await expectRefused('REM\n$file');
      // mpv takes a no-break space for a blank.
      await expectRefused('\uFEFF\n\u00A0 ${file.toLowerCase()}');
      await expectRefused(file.replaceAll(' ', '\u00A0'));
    });
  });

  test('a subtitle may speak of all that', () async {
    final file = File(p.join(folder().path, '1.srt'));
    for (final text in [
      '$_srt\n#EXTM3U or urn:mpeg:dash:profile?\n',
      '$_srt\nFILE "1" IS GONE\nffconcat version 1.0\n',
      // An MPsub begins with a word too.
      'TITLE=1\nFORMAT=TIME\n1 2\nGood evening.\n',
    ]) {
      file.writeAsStringSync(text);
      expect(await fetch(file.uri), isNotNull, reason: text);
    }
  });

  test('an image subtitle may hold any bytes', () async {
    // In ten mebibytes these four turn up by chance now and then.
    final file = File(p.join(folder().path, '1.sup'))
      ..writeAsBytesSync([...'PG'.codeUnits, 0, 200, ...'<mPd'.codeUnits, 0]);
    expect(await fetch(file.uri), isNotNull);
  });

  group('the file mpv gets', () {
    /// Runs [body] with a folder of the test's own as the system's. What is in
    /// it seems as old as [ages] says by name, else as [age].
    Future<T> inTemp<T>(
      Directory temp,
      Future<T> Function() body, {
      Map<String, Duration> ages = const {},
      Duration age = Duration.zero,
    }) => IOOverrides.runZoned(
      body,
      getSystemTempDirectory: () => temp,
      stat: (path) async => _Aged(ages[p.basename(path)] ?? age),
    );

    final subtitle = FetchedSubtitle(utf8.encode(_srt), ending: '.srt');

    test(
      'keeps an ending mpv knows, of the address or of where it leads',
      () async {
        final server = await serve(
          (request) => switch (request.uri.path) {
            '/get/7' => request.response.redirect(Uri(path: '/real.ass')),
            '/7.srt' => request.response.redirect(Uri(path: '/real.php')),
            _ => send(request, utf8.encode(_srt)),
          },
        );
        for (final (path, ending) in [
          ('/a.b/One.SRT?as=x.ass', '.srt'),
          ('/%E0%A4.vtt', '.vtt'),
          ('/subtitle.php?file=1.srt', ''),
          ('/1.zip', ''),
          ('/1', ''),
          ('/get/7', '.ass'),
          ('/7.srt', '.srt'),
        ]) {
          final fetched = await fetch(at(server, path));
          expect(fetched?.ending, ending, reason: path);
        }
      },
    );

    test('is there while it is used and gone afterwards', () async {
      final temp = folder();
      final path = await inTemp(temp, () {
        return subtitle.withFile((path) async {
          expect(p.isWithin(temp.path, path), isTrue);
          expect(await File(path).readAsString(), _srt);
          return path;
        });
      });
      expect(p.extension(path), '.srt');
      expect(temp.listSync(), isEmpty);

      // mpv refuses it.
      final refused = inTemp(
        temp,
        () => subtitle.withFile<void>((_) => throw StateError('refused')),
      );
      await expectLater(refused, throwsStateError);
      expect(temp.listSync(), isEmpty);
    });

    test('has a name of its own each time', () async {
      final temp = folder();
      await inTemp(temp, () async {
        await subtitle.withFile((first) async {
          await subtitle.withFile((second) async {
            // The engine finds its subtitles in mpv's list by these names.
            expect(p.basename(second), isNot(p.basename(first)));
            expect(await File(first).exists(), isTrue);
          });
          expect(await File(first).exists(), isTrue);
        });
      });
    });

    test(
      'is cleared away after a crash, but not under a player at work',
      () async {
        final temp = folder();
        Directory make(String name) =>
            Directory(p.join(temp.path, name))..createSync();
        final left = make('sky_player_mpv_left');
        File(p.join(left.path, 'left.srt')).writeAsStringSync(_srt);
        final used = make('sky_player_mpv_used');
        final others = make('others');
        final film = make('film');
        final link = Link(p.join(temp.path, 'sky_player_mpv_link'))
          ..createSync(film.path);
        const ages = {
          'sky_player_mpv_left': Duration(minutes: 11),
          'sky_player_mpv_used': Duration(minutes: 9),
          'sky_player_mpv_link': Duration(days: 1),
          'others': Duration(days: 1),
        };

        await inTemp(temp, deleteLeftovers, ages: ages);
        expect(left.existsSync(), isFalse);
        expect(used.existsSync(), isTrue);
        expect(others.existsSync(), isTrue);
        expect(link.existsSync() && film.existsSync(), isTrue);

        // It knows its own by the name.
        await inTemp(temp, () {
          return subtitle.withFile((path) async {
            await inTemp(
              temp,
              deleteLeftovers,
              age: const Duration(minutes: 11),
            );
            expect(File(path).existsSync(), isFalse);
          });
        });
        used.createSync();

        // The next subtitle sees to it.
        left.createSync();
        await inTemp(temp, ages: ages, () async {
          await subtitle.withFile((_) async {
            while (left.existsSync()) {
              await Future<void>.delayed(const Duration(milliseconds: 5));
            }
          });
        });
        expect(used.existsSync(), isTrue);
      },
    );
  });
}

/// A real client. Right before its second request something happens.
final class _Interrupted implements HttpClient {
  _Interrupted(this._happens);

  final void Function() _happens;
  final _client = HttpClient();
  final second = Completer<HttpClientRequest>();
  var _asked = 0;

  @override
  Future<HttpClientRequest> getUrl(Uri url) {
    if (++_asked == 1) return _client.getUrl(url);
    _happens();
    second.complete(Future.sync(() => _client.getUrl(url)));
    return second.future;
  }

  @override
  void close({bool force = false}) => _client.close(force: force);

  @override
  Object? noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// A client whose connection never comes about.
final class _Silent implements HttpClient {
  bool closed = false;

  @override
  Future<HttpClientRequest> getUrl(Uri url) =>
      Completer<HttpClientRequest>().future;

  @override
  void close({bool force = false}) => closed = force;

  @override
  Object? noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

final class _Aged implements FileStat {
  _Aged(Duration age) : modified = DateTime.now().subtract(age);

  @override
  final DateTime modified;

  @override
  Object? noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
