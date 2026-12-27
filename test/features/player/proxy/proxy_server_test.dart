// The proxy's server by itself: no facade, no plugin, no engine.
import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/features/player/data/proxy/proxy_addresses.dart';
import 'package:skystream/features/player/data/proxy/proxy_server.dart';

import 'origin.dart';
import 'raw_reader.dart';

final _token = 'a' * 32;

void main() {
  test('it serves the facade route with no LocalProxyService', () async {
    final origin = await Origin.start(
      (request, _) => request.uri.path == '/list.m3u8'
          ? answer(request, '#EXTM3U\n#EXTINF:6,\n1.ts\n')
          : answer(request, 'film'),
    );
    addTearDown(origin.close);
    final server = ProxyServer(token: _token);
    addTearDown(server.close);
    expect(server.port, 0);

    final port = await server.bind();
    expect(port, isNot(0));
    expect(server.port, port);
    expect(await server.bind(), port, reason: 'it listens already');

    final target = Uri.encodeComponent(origin.url('/list.m3u8'));
    final address = 'http://127.0.0.1:$port/proxy?url=$target';
    expect((await fetch(address)).status, HttpStatus.forbidden);
    expect(origin.seen, isEmpty);

    // The addresses it writes itself lead back to it.
    final playlist = await fetch('$address&t=$_token');
    final [segment] = addressesIn(playlist.body);
    expect(segment.port, port);
    expect((await fetch('$segment')).body, 'film');
  });

  test('a server that cannot bind gives port 0 and does not throw', () async {
    // An address on no interface of this machine (TEST-NET-1, RFC 5737).
    final server = ProxyServer(
      token: _token,
      bindAddress: InternetAddress('192.0.2.1'),
    );
    addTearDown(server.close);
    expect(await server.bind(), 0);
    expect(server.port, 0);
  });

  test(
    'close lets go of the port and the playlists, and a new bind works',
    () async {
      final server = ProxyServer(token: _token);
      addTearDown(server.close);
      String live(int port) => 'http://127.0.0.1:$port/live.m3u8?t=$_token';

      final first = await server.bind();
      server.storePlaylist('live', '#EXTM3U\n');
      expect((await fetch(live(first))).body, '#EXTM3U\n');

      await server.close();
      expect(server.port, 0);
      await expectLater(fetch(live(first)), throwsA(isA<SocketException>()));

      final second = await server.bind();
      expect(second, isNot(0));
      expect(server.port, second);
      expect((await fetch(live(second))).status, HttpStatus.notFound);
    },
  );

  group('the listener', () {
    late ProxyServer server;
    late int port;

    /// The ports it asked for, in their order.
    late List<int> asked;

    /// What it gets for a port; null is the port itself.
    Future<ServerSocket> Function(int port)? given;

    /// Whether nobody gets through to it.
    late bool deaf;

    setUp(() async {
      asked = [];
      given = null;
      deaf = false;
      server = ProxyServer(token: _token);
      addTearDown(server.close);
      port = await server.bind();
    });

    /// Runs [body] where the server asks this test for its sockets.
    Future<T> watched<T>(Future<T> Function() body) => IOOverrides.runZoned(
      body,
      serverSocketBind:
          (address, port, {backlog = 0, v6Only = false, shared = false}) {
            asked.add(port);
            return given?.call(port) ?? _listen(address, port);
          },
      socketConnect: (host, port, {sourceAddress, sourcePort = 0, timeout}) =>
          deaf
          ? Future.error(const SocketException('nobody there'))
          : _DartIo().socketConnect(host, port, timeout: timeout),
    );

    Future<bool> answers() async {
      try {
        return (await fetch('http://127.0.0.1:${server.port}/')).status == 404;
      } on SocketException {
        return false;
      }
    }

    test('that takes connections is left alone', () async {
      expect(await server.checkListener(), port);
      expect(server.stats().relistens, 0);
      await server.close();
      // One that doesn't run isn't started.
      expect(await server.checkListener(), 0);
      expect(server.port, 0);
    });

    test('that the system ends is opened again on the same port', () async {
      var down = 0;
      server.onDown = () => down++;
      await server.debugDropListener();
      // The look waits until it is there again.
      expect(await server.checkListener(), port);
      expect(await answers(), isTrue);
      expect(server.stats().relistens, 1);
      expect(down, 0);
    });

    test('that takes no connection is replaced on the same port, once for any '
        'number of looks', () async {
      await server.close();
      // One that iOS has taken: it never says that it has closed.
      given = (port) async =>
          _Taken(await _listen(InternetAddress.loopbackIPv4, port));
      await watched(() async {
        port = await server.bind();
        given = null;
        deaf = true;
        expect(
          await Future.wait([server.checkListener(), server.checkListener()]),
          [port, port],
        );
      });
      expect(asked, [0, port]);
      expect(server.stats().relistens, 1);
      expect(await answers(), isTrue);
    });

    test('moves to another port when its own is taken', () async {
      await server.close();
      await watched(() async {
        port = await server.bind();
        deaf = true;
        given = (port) => port == 0
            ? _listen(InternetAddress.loopbackIPv4, 0)
            : Future.error(const SocketException('taken'));
        expect(await server.checkListener(), isNot(anyOf(0, port)));
      });
      expect(asked, [0, port, 0]);
      expect(await answers(), isTrue);
    });

    test('that nobody can open again is told of, after three tries, and who '
        'still reads is let go', () async {
      final origin = await Origin.start((request, _) async {
        request.response.write('x' * (1 << 16));
        await request.response.flush();
        await Completer<void>().future;
      });
      addTearDown(origin.close);
      await server.close();
      final down = Completer<void>();
      server.onDown = down.complete;
      await watched(() async {
        late ServerSocket listener;
        given = (port) async =>
            listener = await _listen(InternetAddress.loopbackIPv4, port);
        port = await server.bind();
        given = (_) => Future.error(const SocketException('no'));
        final film = Uri.parse(
          facadeAddress(
            port: port,
            token: _token,
            target: origin.url('/film.ts'),
          ),
        );
        final reader = await RawReader.connect(port)
          ..send(['GET ${film.path}?${film.query} HTTP/1.1', 'Host: x']);
        await reader.read('\r\n\r\n');
        // The listener alone: the connections that it has given stay.
        await listener.close();
        await down.future;
        await reader.rest();
        expect(server.port, 0);
        expect(asked, [0, port, port, port]);
        // The next start begins anew.
        given = null;
        expect(await server.bind(), isNot(0));
      });
      expect(await answers(), isTrue);
    });

    test('stays closed when it is closed while it is opened again', () async {
      await server.close();
      final opening = Completer<void>();
      final opened = Completer<ServerSocket>();
      server.onDown = () => fail('nobody lost it');
      await watched(() async {
        port = await server.bind();
        given = (port) {
          opening.complete();
          return opened.future;
        };
        await server.debugDropListener();
        await opening.future;
        await server.close();
        final late = await _listen(InternetAddress.loopbackIPv4, 0);
        opened.complete(late);
        // It is let go of.
        await late.toList();
      });
      expect(server.port, 0);
      expect(server.stats().relistens, 0);
    });

    test('stays closed when it is closed while it is replaced', () async {
      await server.close();
      final opening = Completer<void>();
      final opened = Completer<ServerSocket>();
      await watched(() async {
        port = await server.bind();
        deaf = true;
        given = (_) {
          given = null;
          opening.complete();
          return opened.future;
        };
        final looked = server.checkListener();
        await opening.future;
        await server.close();
        final late = await _listen(InternetAddress.loopbackIPv4, 0);
        opened.complete(late);
        await late.toList();
        expect(await looked, 0);
      });
      expect(asked, [0, port]);
      expect(server.port, 0);
      expect(server.stats().relistens, 0);
    });
  });
}

/// dart:io's own sockets, whatever a test puts in their place.
final class _DartIo extends IOOverrides {}

Future<ServerSocket> _listen(Object? address, int port) =>
    _DartIo().serverSocketBind(address, port);

/// A listener that never says that it has closed.
final class _Taken extends StreamView<Socket> implements ServerSocket {
  _Taken(this._real) : super(_real);

  final ServerSocket _real;

  @override
  InternetAddress get address => _real.address;

  @override
  int get port => _real.port;

  @override
  Future<ServerSocket> close() {
    unawaited(_real.close());
    return Completer<ServerSocket>().future;
  }
}
