import 'dart:async';
import 'dart:io';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/features/player/data/over_ipv4.dart';

const _four = '203.0.113.7';
const _six = '2001:db8::7';

void main() {
  /// Whether [film] answers, whose host has [addresses]. A connection to one of
  /// them over IPv4 goes to 127.0.0.1, or is refused where it [takes] none.
  Future<bool> ask(
    String film, {
    List<String> addresses = const [_six, _four],
    String proxy = 'DIRECT',
    bool takes = true,
    Duration answers = const Duration(seconds: 30),
  }) => answersOverIPv4(
    Uri.parse(film),
    lookup: (_) async => [for (final it in addresses) InternetAddress(it)],
    proxyOf: (_) => proxy,
    answers: answers,
    start: (to, port) => switch (to) {
      InternetAddress(address: _four) when takes => Socket.startConnect(
        InternetAddress.loopbackIPv4,
        port,
      ),
      InternetAddress(address: _four) => throw const SocketException('Refused'),
      // It would get an answer there.
      _ => Socket.startConnect(InternetAddress.loopbackIPv4, port),
    },
  );

  group('a server with addresses of both kinds', () {
    late HttpServer server;
    late List<HttpRequest> asked;

    /// What it does with a request.
    late void Function(HttpRequest request) does;

    setUp(() async {
      asked = [];
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      server.listen((request) {
        asked.add(request);
        does(request);
      });
      addTearDown(() => server.close(force: true));
    });

    test('answers over IPv4 whatever it says there, and is asked for one '
        'byte', () async {
      for (final status in [206, 302, 403]) {
        does = (request) => request.response
          ..statusCode = status
          ..close().ignore();
        expect(await ask('http://film.test:${server.port}/a.mkv'), isTrue);
      }
      expect(asked, hasLength(3));
      expect(asked.first.uri.path, '/a.mkv');
      final headers = asked.first.headers;
      expect(headers.value('range'), 'bytes=0-0');
      expect(headers.value('accept-encoding'), 'identity');
      // It doesn't say who asks.
      expect(headers.value('user-agent'), isNull);
    });

    test('has no answer where IPv4 takes no connection, though it would have '
        'one over IPv6', () async {
      does = (request) => request.response.close().ignore();
      final film = 'http://film.test:${server.port}/a.mkv';
      expect(await ask(film, takes: false), isFalse);
      expect(asked, isEmpty);
    });

    test('has no answer where it says nothing there either', () async {
      does = (_) {};
      expect(
        await ask(
          'http://film.test:${server.port}/a.mkv',
          answers: const Duration(milliseconds: 300),
        ),
        isFalse,
      );
    });

    test('is asked nothing with addresses of one kind, by its number, nor '
        'behind a proxy', () async {
      final film = 'http://film.test:${server.port}/a.mkv';
      does = (request) => request.response.close().ignore();
      expect(await ask(film, addresses: const [_six]), isFalse);
      expect(await ask(film, addresses: const [_four]), isFalse);
      expect(await ask('http://127.0.0.1:${server.port}/a.mkv'), isFalse);
      expect(await ask('rtsp://film.test:${server.port}/1'), isFalse);
      expect(await ask(film, proxy: 'PROXY proxy.test:3128'), isFalse);
      expect(asked, isEmpty);
    });
  });

  test('a server has no answer where the system has no name for it, or takes '
      'too long', () {
    fakeAsync((async) {
      final said = <bool>[];
      for (final lookup in [
        (String _) => throw const SocketException('No address'),
        (String _) => Completer<List<InternetAddress>>().future,
      ]) {
        unawaited(
          answersOverIPv4(
            Uri.parse('https://film.test/'),
            lookup: lookup,
            proxyOf: (_) => 'DIRECT',
          ).then(said.add),
        );
      }
      async.elapse(const Duration(seconds: 3));
      expect(said, [false, false]);
    });
  });
}
