import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_test/sky_test.dart';

void main() {
  late TestHttpServer server;
  late HttpClient client;

  setUp(() async {
    server = await TestHttpServer.start();
    addTearDown(server.close);
    // Straight to the server: left to itself the client follows `http_proxy`,
    // and dart:io has no exemption for loopback.
    client = HttpClient()..findProxy = (_) => 'DIRECT';
    // Registered second, so it runs first: the server outlives its client.
    addTearDown(() => client.close(force: true));
  });

  /// Sends [method] to [path] on the server and reads the answer whole.
  Future<({int status, String body})> send(
    String method,
    String path, {
    Map<String, String> headers = const {},
  }) async {
    final request = await client.openUrl(method, server.base.resolve(path));
    headers.forEach(
      (name, value) =>
          request.headers.set(name, value, preserveHeaderCase: true),
    );
    final response = await request.close();
    return (
      status: response.statusCode,
      body: await utf8.decodeStream(response),
    );
  }

  test('base is http on the loopback address, on a port the system chose', () {
    expect(server.base.scheme, 'http');
    expect(server.base.host, '127.0.0.1');
    expect(server.base.port, greaterThan(0));
    expect(server.base.path, '/');
  });

  test('a routed path runs its handler', () async {
    server.route('/hello', (request) async {
      request.response.write('hi');
      await request.response.close();
    });
    final answer = await send('GET', 'hello');
    expect(answer.status, HttpStatus.ok);
    expect(answer.body, 'hi');
  });

  test('a path nobody routed answers 404, and is still recorded', () async {
    final answer = await send('GET', 'nothing-here');
    expect(answer.status, HttpStatus.notFound);
    expect(server.requests.single.path, '/nothing-here');
  });

  test('a request is recorded with its method, its path without the query '
      'and its header names in lower case', () async {
    server.route('/hello', (request) => request.response.close());
    await send(
      'POST',
      'hello?x=1',
      headers: {'X-Custom-Header': 'A', 'Accept': 'text/plain'},
    );
    final recorded = server.requests.single;
    expect(recorded.method, 'POST');
    expect(recorded.path, '/hello');
    expect(recorded.headers['x-custom-header'], 'A');
    expect(recorded.headers['accept'], 'text/plain');
    expect(
      recorded.headers.keys,
      everyElement(predicate<String>((n) => n == n.toLowerCase())),
    );
  });

  test(
    'a recorded request cannot be changed by the test that reads it',
    () async {
      server.route('/hello', (request) => request.response.close());
      await send('GET', 'hello', headers: {'Accept': 'text/plain'});
      final recorded = server.requests.single;
      expect(() => recorded.headers['accept'] = 'x', throwsUnsupportedError);
      expect(() => recorded.headers.remove('accept'), throwsUnsupportedError);
      expect(recorded.headers['accept'], 'text/plain');
    },
  );

  // dart:io's own client puts a header added twice on one line, so the two
  // lines are written by hand.
  test('a header sent on two lines is recorded joined with a comma', () async {
    server.route('/hello', (request) => request.response.close());
    final socket = await Socket.connect('127.0.0.1', server.base.port);
    addTearDown(socket.destroy);
    socket.write(
      'GET /hello HTTP/1.1\r\n'
      'Host: 127.0.0.1\r\n'
      'X-Twice: a\r\n'
      'X-Twice: b\r\n'
      'Connection: close\r\n'
      '\r\n',
    );
    await socket.drain<void>();
    expect(server.requests.single.headers['x-twice'], 'a, b');
  });

  test('a later route for a path replaces the earlier one', () async {
    server.route('/hello', (request) async {
      request.response.write('first');
      await request.response.close();
    });
    server.route('/hello', (request) async {
      request.response.write('second');
      await request.response.close();
    });
    expect((await send('GET', 'hello')).body, 'second');
  });

  test('a prefix answers every path under it that has no route of its '
      'own', () async {
    Future<void> say(HttpRequest request, String text) async {
      request.response.write(text);
      await request.response.close();
    }

    server
      ..route('/shelf/own', (request) => say(request, 'own'))
      ..routeUnder('/shelf/', (request) => say(request, 'under'));
    expect((await send('GET', 'shelf/a/b.json?x=1')).body, 'under');
    expect((await send('GET', 'shelf/own')).body, 'own');
    for (final path in ['shelf', 'other/shelf/a']) {
      final answer = await send('GET', path);
      expect(answer.status, HttpStatus.notFound, reason: path);
    }
  });

  test('a route path must start with a slash', () {
    expect(
      () => server.route('hello', (request) => request.response.close()),
      throwsA(isA<AssertionError>()),
    );
  });

  test('requests are listed in the order they arrived', () async {
    await send('GET', 'b');
    await send('GET', 'c');
    await send('GET', 'a');
    expect(server.requests.map((r) => r.path), ['/b', '/c', '/a']);
  });

  test('close stops it listening', () async {
    final port = server.base.port;
    await server.close();
    await expectLater(
      Socket.connect('127.0.0.1', port),
      throwsA(isA<SocketException>()),
    );
  });
}
