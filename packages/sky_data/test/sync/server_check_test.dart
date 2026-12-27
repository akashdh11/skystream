// What the app asks an address before it keeps it: each answer that can come, and
// that nothing of the person goes there.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_data/sync.dart';
import 'package:sky_net/sky_net.dart' show ServerAddress;

void main() {
  late ServerAddress address;
  late Dio dio;
  final asked = <HttpRequest>[];

  /// What the next question is answered with.
  late FutureOr<void> Function(HttpResponse response) answers;

  void says(int status, Object? body) => answers = (response) {
    response
      ..statusCode = status
      ..write(body is String ? body : jsonEncode(body));
  };

  setUp(() async {
    asked.clear();
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) async {
      asked.add(request);
      try {
        await answers(request.response);
        await request.response.close();
      } on Object {
        // The app has hung up.
      }
    });
    address = ServerAddress.of('http://127.0.0.1:${server.port}')!;
    dio = Dio();
    addTearDown(() async {
      dio.close(force: true);
      await server.close(force: true);
    });
  });

  test(
    'a server for SkyStream says so, and hears nothing of the person',
    () async {
      says(200, {
        'now': 5,
        'server': 'sync-and-party',
        'version': 1,
        'sync': true,
        'party': true,
      });
      expect(await checkServer(dio, address), ServerCheck.ready);
      final request = asked.single;
      expect('${request.method} ${request.uri}', 'GET /v1/server');
      expect(request.headers.value('authorization'), isNull);
      expect(request.contentLength, lessThanOrEqualTo(0));
    },
  );

  test('one without parties will do, and a newer one', () async {
    says(200, {
      'now': 5,
      'server': 'sync-and-party',
      'version': 7,
      'sync': true,
      'party': false,
    });
    expect(await checkServer(dio, address), ServerCheck.ready);
  });

  test('one that is off, half set up or old is not ready', () async {
    for (final (status, body) in [
      (503, {'now': 5, 'error': 'closed'}),
      (404, {'now': 5, 'error': 'path'}),
      for (final party in [true, false])
        (
          200,
          {'now': 5, 'server': 'sync-and-party', 'sync': false, 'party': party},
        ),
    ]) {
      says(status, body);
      expect(
        await checkServer(dio, address),
        ServerCheck.unready,
        reason: '$body',
      );
    }
  });

  test('anything else is something else', () async {
    for (final (status, body) in <(int, Object?)>[
      (200, '<html>Hello</html>'),
      (200, ''),
      (200, [1, 2]),
      (200, {'server': 'sync-and-party', 'sync': true}),
      (200, {'now': 5, 'server': 'something', 'sync': true}),
      (404, 'Not found'),
      (401, {'error': 'closed'}),
    ]) {
      says(status, body);
      expect(
        await checkServer(dio, address),
        ServerCheck.other,
        reason: '$body',
      );
    }
  });

  test('one that sends it elsewhere is something else, and it stays', () async {
    answers = (response) => response
      ..statusCode = 302
      ..headers.set('location', '/other');
    expect(await checkServer(dio, address), ServerCheck.other);
    expect(asked, hasLength(1));
  });

  test('one that goes on without an end is left', () async {
    answers = (response) async {
      for (var i = 0; i < 1000; i++) {
        response.write('x' * 1000);
        await response.flush();
      }
    };
    expect(await checkServer(dio, address), ServerCheck.other);
  });

  test('nobody there, busy or silent can’t be reached', () async {
    says(502, 'Bad gateway');
    expect(await checkServer(dio, address), ServerCheck.unreachable);
    says(429, 'Too many');
    expect(await checkServer(dio, address), ServerCheck.unreachable);
    answers = (_) => Completer<void>().future;
    expect(
      await checkServer(
        dio,
        address,
        patience: const Duration(milliseconds: 50),
      ),
      ServerCheck.unreachable,
    );
    final free = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    final gone = ServerAddress.of('http://127.0.0.1:${free.port}')!;
    await free.close();
    expect(await checkServer(dio, gone), ServerCheck.unreachable);
  });
}
