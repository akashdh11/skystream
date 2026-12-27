import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_data/src/sync/sync_client.dart';
import 'package:sky_data/src/sync/sync_space.dart';

typedef _Asked = ({String line, String? token, Object? body});

void main() {
  final space = SyncSpace.fresh();
  late HttpServer server;
  late HttpSyncClient client;
  late List<_Asked> asked;

  /// What the next call is answered with.
  late (int, Object?) next;

  /// Where it sends whoever asks, or null.
  String? leads;

  setUp(() async {
    asked = [];
    leads = null;
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) async {
      final text = await utf8.decodeStream(request);
      asked.add((
        line: '${request.method} ${request.uri.path}',
        token: request.headers.value('authorization'),
        body: text.isEmpty ? null : jsonDecode(text),
      ));
      final (status, body) = next;
      if (status == 0) return;
      if (leads case final to?) request.response.headers.set('location', to);
      request.response
        ..statusCode = status
        ..headers.contentType = body is String
            ? ContentType.html
            : ContentType.json
        ..write(body is String ? body : jsonEncode(body));
      await request.response.close();
    });
    final dio = Dio();
    addTearDown(() async {
      dio.close(force: true);
      await server.close(force: true);
    });
    client = HttpSyncClient(
      dio,
      (path) => Uri.parse('http://127.0.0.1:${server.port}$path'),
    );
  });

  test('asks as the server wants to be asked', () async {
    next = (200, {'now': 5, 'n': 3, 'new': <Object>[]});
    await client.ask(space, after: 2, make: true, add: 'abc');
    await client.ask(space, after: 2, copy: (upto: 2, body: 'x' * 250001));
    await client.leave(space, 'code', 'sealed');
    await client.take('code');
    await client.forget(space);
    expect(asked.map((one) => one.line), [
      'POST /v1/sync/${space.id}',
      'POST /v1/sync/${space.id}',
      'POST /v1/pair/code',
      'POST /v1/pair/code/take',
      'DELETE /v1/sync/${space.id}',
    ]);
    expect(asked[0].body, {'after': 2, 'make': true, 'add': 'abc'});
    expect(asked[1].body, {
      'after': 2,
      'full': {
        'upto': 2,
        'parts': ['x' * 250000, 'x'],
      },
    });
    expect(asked[2].body, {'space': space.id, 'body': 'sealed'});
    final word = 'Bearer ${space.token}';
    expect(asked.map((one) => one.token), [word, word, word, null, word]);
  });

  test('reads what is new', () async {
    next = (
      200,
      {
        'now': 1000,
        'n': 9,
        'new': [
          {'n': 8, 'at': 500, 'body': 'eight'},
          {'n': 9, 'at': 900, 'body': 'nine'},
          'something else',
        ],
        'full': {
          'upto': 7,
          'parts': ['ab', 'cd'],
        },
        'alone': true,
        'pack': true,
        'kept': true,
      },
    );
    final told = await client.ask(space, after: 0) as SyncTold;
    expect(told.now, DateTime.fromMillisecondsSinceEpoch(1000, isUtc: true));
    expect(told.n, 9);
    expect(told.news.map((one) => one.body), ['eight', 'nine']);
    expect(told.copy, (upto: 7, body: 'abcd'));
    expect((told.isAlone, told.shallPack, told.isKept), (true, true, true));
  });

  test('tells every refusal by its word', () async {
    for (final why in SyncRefusal.values) {
      next = (404, {'now': 1, 'error': why.name, 'retry': 60});
      final refused = await client.ask(space, after: 0) as SyncRefused;
      expect(refused.why, why);
      expect(refused.retry, const Duration(minutes: 1));
      expect(refused.told, isNull);
    }
    next = (409, {'now': 1, 'error': 'pack', 'n': 4, 'new': <Object>[]});
    final full = await client.ask(space, after: 0) as SyncRefused;
    expect(full.told?.n, 4);
    next = (400, {'now': 1, 'error': 'a new word'});
    expect(
      (await client.take('code')).$2,
      isA<SyncRefused>().having((one) => one.why, 'why', SyncRefusal.closed),
    );
  });

  test('takes nobody else’s answer for the server’s', () async {
    for (final answer in [
      (200, '<html>Sign in to the network</html>'),
      (200, {'n': 3, 'new': <Object>[]}),
      (200, <Object>[]),
      (429, 'error code: 1027'),
      (302, 'elsewhere'),
      (500, {'error': 'gone'}),
      (200, {'now': 1}),
    ]) {
      next = answer;
      expect(
        await client.ask(space, after: 0),
        isA<SyncUnreachable>(),
        reason: '$answer',
      );
    }
    await server.close(force: true);
    expect(await client.forget(space), isA<SyncUnreachable>());
  });

  test('goes to no other server, wherever this one sends it: the secret goes '
      'with what it asks', () async {
    final other = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => other.close(force: true));
    var visits = 0;
    other.listen((request) async {
      visits++;
      await request.response.close();
    });
    for (final status in [301, 302, 303, 307, 308]) {
      leads = 'http://127.0.0.1:${other.port}/';
      next = (status, 'elsewhere');
      expect(await client.ask(space, after: 0), isA<SyncUnreachable>());
      expect(await client.forget(space), isA<SyncUnreachable>());
      expect((await client.take('code')).$2, isA<SyncUnreachable>());
    }
    expect(visits, 0);
  });

  test('gives up when it is told to', () async {
    next = (0, null);
    final asking = client.ask(space, after: 0);
    while (asked.isEmpty) {
      await Future<void>.delayed(const Duration(milliseconds: 1));
    }
    client.giveUp();
    expect(await asking, isA<SyncUnreachable>());
    next = (200, {'now': 1, 'n': 0, 'new': <Object>[]});
    expect(await client.ask(space, after: 0), isA<SyncTold>());
  });
}
