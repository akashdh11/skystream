// The loopback guard (plan 3A, Tasks 3A-8 and 3A-10; the final fix wave, item
// 23): what holds a test's sockets to the loopback interface, so a wrong
// address fails the test rather than reaching a host, and what keeps a shell's
// proxy off the loopback (3A-5's review). One guard for test/, the packages'
// tests and integration_test/.
//
// The refused sockets ask 0.0.0.0, which is no loopback address but stays on
// this machine: a guard that let one through would still meet no host off it.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_test/sky_test.dart';

/// A proxy as a shell's environment names one: dart:io reads `http_proxy` for
/// an http address, and `https_proxy` for an https one.
const _proxied = {
  'http_proxy': 'proxy.test:3128',
  'https_proxy': 'proxy.test:3128',
};

void main() {
  test('LoopbackOnly opens a socket to the loopback, by address or by name, '
      'and refuses nothing', () async {
    final server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(server.close);
    final guard = LoopbackOnly();
    await IOOverrides.runWithIOOverrides(() async {
      (await Socket.connect(
        InternetAddress.loopbackIPv4,
        server.port,
      )).destroy();
      final task = await Socket.startConnect('127.0.0.1', server.port);
      (await task.socket).destroy();
      final named = await Socket.startConnect('localhost', server.port);
      // localhost may name ::1 first, where nothing listens: that it was let
      // through is what counts here.
      await named.socket.then((socket) => socket.destroy(), onError: (_) {});
    }, guard);
    expect(guard.refused, isEmpty);
  });

  test('LoopbackOnly refuses a socket to any other address before it opens, '
      'and keeps the address', () async {
    final guard = LoopbackOnly();
    await IOOverrides.runWithIOOverrides(() async {
      await expectLater(
        Socket.connect('0.0.0.0', 9),
        throwsA(
          isA<SocketException>().having(
            (error) => error.message,
            'message',
            'refused: 0.0.0.0 is off the loopback interface',
          ),
        ),
      );
      await expectLater(
        Socket.startConnect(InternetAddress.anyIPv4, 9),
        throwsA(isA<SocketException>()),
      );
    }, guard);
    expect(guard.refused, ['0.0.0.0', '0.0.0.0']);
  });

  test('LoopbackDirect sends 127.0.0.1, localhost and ::1 direct, and leaves '
      "every other host to the environment's proxy", () {
    String proxyFor(String address) => HttpClient.findProxyFromEnvironment(
      Uri.parse(address),
      environment: _proxied,
    );

    // dart:io's own lookup has no loopback exemption: the shell's proxy would
    // take a stand-in's request.
    expect(proxyFor('http://127.0.0.1:8080/3'), 'PROXY proxy.test:3128');

    HttpOverrides.runWithHttpOverrides(() {
      for (final loopback in [
        'http://127.0.0.1:8080/3/movie/1',
        'http://127.0.0.2/',
        'http://localhost:8080/',
        'http://[::1]:8080/mappings',
      ]) {
        expect(proxyFor(loopback), 'DIRECT', reason: loopback);
      }
      for (final other in [
        'http://example.test/',
        'https://api.themoviedb.org/3/movie/1',
        'http://10.0.2.2:8080/',
      ]) {
        expect(proxyFor(other), 'PROXY proxy.test:3128', reason: other);
      }
    }, LoopbackDirect());
  });

  test('LoopbackDirect with a guard refuses a plain HttpClient every other '
      'host, over https too, and lets it reach the loopback', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    server.listen((request) => request.response.close());
    final guard = LoopbackOnly();
    await IOOverrides.runWithIOOverrides(
      () => HttpOverrides.runWithHttpOverrides(() async {
        final client = HttpClient();
        addTearDown(() => client.close(force: true));
        final request = await client.getUrl(
          Uri.parse('http://127.0.0.1:${server.port}/'),
        );
        expect((await request.close()).statusCode, 200);
        expect(guard.refused, isEmpty);
        for (final other in ['https://0.0.0.0:9/', 'http://0.0.0.0:9/']) {
          await expectLater(
            client.getUrl(Uri.parse(other)),
            throwsA(
              isA<SocketException>().having(
                (error) => error.message,
                'message',
                'refused: 0.0.0.0 is off the loopback interface',
              ),
            ),
            reason: other,
          );
        }
      }, LoopbackDirect(guard)),
      guard,
    );
    expect(guard.refused, ['0.0.0.0', '0.0.0.0']);
  });
}
