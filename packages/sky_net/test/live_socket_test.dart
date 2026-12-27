// The connection that stays open: it opens and talks, says why it was refused, and
// never waits without an end.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_net/sky_net.dart';

void main() {
  late HttpServer last;
  late Uri address;

  Future<void> serve(void Function(HttpRequest request) answer) async {
    final server = last = await HttpServer.bind(
      InternetAddress.loopbackIPv4,
      0,
    );
    address = Uri.parse('ws://127.0.0.1:${server.port}/v1/party/abc');
    server.listen(answer);
    addTearDown(() => server.close(force: true));
  }

  Matcher refusedWith(int? status) => throwsA(
    isA<LiveSocketRefused>().having((it) => it.status, 'status', status),
  );

  test('it opens with its headers, and both sides write', () async {
    String? hello, extensions;
    await serve((request) async {
      hello = request.headers.value('x-hello');
      extensions = request.headers.value('sec-websocket-extensions');
      final there = await WebSocketTransformer.upgrade(request);
      there.listen((said) => there.add('heard $said'));
    });
    final socket = await openLiveSocket(
      address,
      headers: const {'x-hello': 'made-up'},
    );
    expect(hello, 'made-up');
    expect(extensions, isNull, reason: 'a few bytes could unpack to many');
    expect(socket.pingInterval, const Duration(seconds: 25));
    socket.add('one');
    expect(await socket.first, 'heard one');
    // Else the SDK keeps its timer for another two of them.
    socket.pingInterval = null;
    await socket.close();
  });

  test('a refusal says what the server answered, and no address', () async {
    for (final status in [403, 404, 429, 503, 200]) {
      await serve(
        (request) => request.response
          ..statusCode = status
          ..close(),
      );
      await expectLater(openLiveSocket(address), refusedWith(status));
    }
    expect('${const LiveSocketRefused(404)}', isNot(contains('127')));
  });

  test('a server that sends it elsewhere has refused', () async {
    var came = 0;
    await serve((request) => came++);
    final other = address;
    await serve(
      (request) => request.response
        ..statusCode = 302
        ..headers.set('location', '${other.replace(scheme: 'http')}')
        ..close(),
    );
    await expectLater(openLiveSocket(address), refusedWith(302));
    expect(came, 0);
  });

  test('a server that is not there is no answer', () async {
    await serve((_) {});
    await last.close(force: true);
    await expectLater(openLiveSocket(address), refusedWith(null));
  });

  test('an address of another kind opens nothing', () async {
    await serve((_) {});
    await expectLater(
      openLiveSocket(address.replace(scheme: 'http')),
      refusedWith(null),
    );
  });

  test('one that never answers is given up', () async {
    await serve((_) {});
    await expectLater(
      openLiveSocket(address, timeout: const Duration(milliseconds: 200)),
      refusedWith(null),
    );
  });

  // The SDK gives a socket's address on with port 0 where it names none, and a
  // factory that takes it at its word reaches nobody. A server on this device
  // always has a port in its address, so only a real one would show it.
  test('an address without a port goes to the port of its kind', () async {
    final asked = <(Object, int)>[];
    final doh = DohResolver()..apply(const DohSettings());
    addTearDown(doh.close);
    await IOOverrides.runZoned(
      () async {
        for (final address in [
          'wss://party.test/v1/party/abc',
          'ws://party.test/v1/party/abc',
          'wss://party.test:8443/v1/party/abc',
        ]) {
          await expectLater(
            openLiveSocket(Uri.parse(address), doh: doh),
            refusedWith(null),
          );
        }
      },
      socketStartConnect: (host, port, {sourceAddress, sourcePort = 0}) async {
        asked.add((host, port));
        throw const SocketException('nobody here');
      },
    );
    expect(asked, [
      ('party.test', 443),
      ('party.test', 80),
      ('party.test', 8443),
    ]);
  });
}
