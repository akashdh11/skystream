import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_test/sky_test.dart';

/// RFC 8484's own example of a question (section 4.1.1): the IPv4 address of
/// `www.example.com`.
const String _wwwExampleCom = 'AAABAAABAAAAAAAAA3d3dwdleGFtcGxlA2NvbQAAAQAB';

/// The bytes written out in [hex], with a space between two of them.
Uint8List _bytes(String hex) => Uint8List.fromList([
  for (final byte in hex.trim().split(RegExp(r'\s+')))
    int.parse(byte, radix: 16),
]);

void main() {
  late TestDohServer server;
  late HttpClient client;

  setUp(() async {
    server = await TestDohServer.start(zone: {'www.example.com': '192.0.2.7'});
    addTearDown(server.close);
    // Straight to the server, as in the tests of TestHttpServer.
    client = HttpClient()..findProxy = (_) => 'DIRECT';
    addTearDown(() => client.close(force: true));
  });

  /// Sends [query] to the service and returns the answer, its body unread.
  Future<HttpClientResponse> open(Map<String, String> query) async {
    final request = await client.getUrl(
      server.endpoint.replace(queryParameters: query),
    );
    return request.close();
  }

  /// Sends [query] and reads the answer whole.
  Future<({int status, String? type, Uint8List body})> ask(
    Map<String, String> query,
  ) async {
    final response = await open(query);
    final body = await response.fold(
      BytesBuilder(),
      (bytes, piece) => bytes..add(piece),
    );
    return (
      status: response.statusCode,
      type: response.headers.contentType?.mimeType,
      body: body.takeBytes(),
    );
  }

  Future<Object?> askJson(String name) async =>
      jsonDecode(utf8.decode((await ask({'name': name, 'type': 'A'})).body));

  test('endpoint is a plain address on the loopback interface', () {
    expect(server.endpoint.scheme, 'http');
    expect(server.endpoint.host, '127.0.0.1');
    expect(server.endpoint.path, '/dns-query');
  });

  group('the standard form', () {
    test('a name of the zone is answered with its address', () async {
      final answer = await ask({'dns': _wwwExampleCom});

      expect(answer.status, HttpStatus.ok);
      expect(answer.type, 'application/dns-message');
      expect(
        answer.body,
        _bytes(
          // Id, flags (an answer, recursion desired and available, no error),
          // and the four counts.
          '00 00  81 80  00 01  00 01  00 00  00 00 '
          // The question: www.example.com, A, IN.
          '03 77 77 77  07 65 78 61 6d 70 6c 65  03 63 6f 6d  00  00 01  00 01 '
          // The answer: the name at byte 12, A, IN, 300 s, 192.0.2.7.
          'c0 0c  00 01  00 01  00 00 01 2c  00 04  c0 00 02 07',
        ),
      );
    });

    test('any other name does not exist', () async {
      server.zone.clear();

      final answer = await ask({'dns': _wwwExampleCom});

      expect(answer.status, HttpStatus.ok);
      expect(answer.body.sublist(2, 8), _bytes('81 83  00 01  00 00'));
    });

    test('a question with padding, which the standard forbids, gets a '
        '400', () async {
      // Four bytes more, so that base64 needs two signs of padding.
      final padded = base64Url.encode([
        ...base64Url.decode(_wwwExampleCom),
        ...[0, 0, 0, 0],
      ]);
      expect(padded, endsWith('=='));

      expect((await ask({'dns': padded})).status, HttpStatus.badRequest);
    });

    test('a question that is no DNS message gets a 400', () async {
      expect((await ask({'dns': 'AAAB'})).status, HttpStatus.badRequest);
    });
  });

  group('JSON', () {
    setUp(() => server.speaks = {DohForm.json});

    test('a name of the zone is answered with its address', () async {
      expect(
        (await ask({'name': 'www.example.com', 'type': 'A'})).type,
        'application/dns-json',
      );
      expect(
        await askJson('www.example.com'),
        allOf(
          containsPair('Status', 0),
          containsPair('Answer', [
            {
              'name': 'www.example.com',
              'type': 1,
              'TTL': 300,
              'data': '192.0.2.7',
            },
          ]),
        ),
      );
    });

    test('any other name does not exist, and has no answer section', () async {
      final answer = await askJson('nobody.example');

      expect(answer, containsPair('Status', 3));
      expect(answer, isNot(contains('Answer')));
    });
  });

  test('a form it does not speak gets a 400', () async {
    Future<List<int>> statuses() async => [
      (await ask({'dns': _wwwExampleCom})).status,
      (await ask({'name': 'www.example.com', 'type': 'A'})).status,
    ];

    expect(await statuses(), [200, 400], reason: 'the standard form only');
    server.speaks = {DohForm.json};
    expect(await statuses(), [400, 200]);
    server.speaks = {DohForm.standard, DohForm.json};
    expect(await statuses(), [200, 200]);
    server.speaks = {};
    expect(await statuses(), [400, 400]);
  });

  test(
    'each question is kept with its form, its name and what came with it',
    () async {
      server.speaks = {DohForm.json};
      await ask({'id': 'mine', 'dns': _wwwExampleCom});
      await ask({'name': 'other.example', 'type': 'A'});

      final [first, second] = server.questions;
      expect(first.method, 'GET');
      expect(first.form, DohForm.standard);
      expect(first.name, 'www.example.com');
      expect(first.type, 1);
      expect(first.message, base64Url.decode(_wwwExampleCom));
      expect(first.uri.queryParameters, {'id': 'mine', 'dns': _wwwExampleCom});
      expect(first.headers, containsPair('host', contains('127.0.0.1')));
      expect(second.method, 'GET');
      expect(second.form, DohForm.json);
      expect(second.name, 'other.example');
      expect(second.type, 1);
      expect(second.message, isNull);
    },
  );

  group('reply', () {
    test('comes before the zone, and null leaves the question to it', () async {
      server.reply = (question) => server.questions.length == 1
          ? const DohReply.http(503, type: 'text/plain', body: [0x6e, 0x6f])
          : null;

      final first = await ask({'dns': _wwwExampleCom});
      expect(first.status, 503);
      expect(first.type, 'text/plain');
      expect(first.body, [0x6e, 0x6f]);
      expect((await ask({'dns': _wwwExampleCom})).status, 200);
    });

    test('a DNS answer goes out in the form of its question', () async {
      server.reply = (_) => const DohReply.dns(
        records: [
          DnsRecord.cname('cdn.example.net', ttl: 60),
          DnsRecord.a('192.0.2.8', ttl: 20),
          DnsRecord.aaaa('2001:db8::8', ttl: 10),
        ],
      );

      expect(
        (await ask({'dns': _wwwExampleCom})).body,
        _bytes(
          '00 00  81 80  00 01  00 03  00 00  00 00 '
          '03 77 77 77  07 65 78 61 6d 70 6c 65  03 63 6f 6d  00  00 01  00 01 '
          // Another name for the first, spelled out from byte 45 on.
          'c0 0c  00 05  00 01  00 00 00 3c  00 11 '
          '03 63 64 6e  07 65 78 61 6d 70 6c 65  03 6e 65 74  00 '
          // The addresses belong to that name.
          'c0 2d  00 01  00 01  00 00 00 14  00 04  c0 00 02 08 '
          'c0 2d  00 1c  00 01  00 00 00 0a  00 10 '
          '20 01 0d b8 00 00 00 00 00 00 00 00 00 00 00 08',
        ),
      );
      expect(
        await askJson('www.example.com'),
        containsPair('Answer', [
          {
            'name': 'www.example.com',
            'type': 5,
            'TTL': 60,
            'data': 'cdn.example.net',
          },
          {
            'name': 'cdn.example.net',
            'type': 1,
            'TTL': 20,
            'data': '192.0.2.8',
          },
          {
            'name': 'cdn.example.net',
            'type': 28,
            'TTL': 10,
            'data': '2001:db8::8',
          },
        ]),
      );
    });

    test('a DNS answer can carry a code', () async {
      server.reply = (_) => const DohReply.dns(code: 5);

      expect(
        (await ask({'dns': _wwwExampleCom})).body.sublist(2, 8),
        _bytes('81 85  00 01  00 00'),
      );
      expect(await askJson('www.example.com'), containsPair('Status', 5));
    });

    test('a held question waits for its answer', () async {
      final gate = Completer<DohReply>();
      final arrived = Completer<void>();
      server.reply = (_) {
        arrived.complete();
        return DohReply.hold(gate.future);
      };
      var answered = false;
      final answer = ask({'dns': _wwwExampleCom})
          .whenComplete(() => answered = true);

      await arrived.future;
      // Another question goes there and back in the meantime.
      server.reply = null;
      await ask({'dns': _wwwExampleCom});
      expect(answered, isFalse);

      gate.complete(const DohReply.http(418));
      expect((await answer).status, 418);
    });

    test('hanging up leaves the client without an answer', () async {
      server.reply = (_) => const DohReply.hangUp();

      await expectLater(
        ask({'dns': _wwwExampleCom}),
        throwsA(isA<HttpException>()),
      );
    });

    test('hanging up after some bytes cuts the answer off', () async {
      server.reply = (_) => DohReply.hangUp(
        after: ascii.encode(
          'HTTP/1.1 200 OK\r\nContent-Length: 100\r\n\r\nonly this',
        ),
      );
      final response = await open({'dns': _wwwExampleCom});

      expect(response.statusCode, 200);
      await expectLater(response.drain<void>(), throwsA(isA<HttpException>()));
    });
  });

  group('a client that leaves', () {
    /// Asks, reads [atLeast] bytes of the answer, and leaves.
    Future<void> leaveAfter(int atLeast) async {
      final response = await open({'dns': _wwwExampleCom});
      var read = 0;
      await for (final piece in response) {
        read += piece.length;
        if (read >= atLeast) break;
      }
      client.close(force: true);
    }

    test('ends an answer without end', () async {
      server.reply = (_) => const DohReply.endless();

      await leaveAfter(3);

      expect(await server.questions.single.dropped, greaterThanOrEqualTo(3));
    });

    test('is noticed in the middle of a large answer', () async {
      const size = 20 * 1024 * 1024;
      server.reply = (_) => DohReply.http(200, body: Uint8List(size));

      await leaveAfter(1);

      expect(await server.questions.single.dropped, lessThan(size));
    });

    test('is noticed while its question is held', () async {
      final arrived = Completer<void>();
      server.reply = (_) {
        arrived.complete();
        return DohReply.hold(Completer<DohReply>().future);
      };
      final answer = expectLater(
        ask({'dns': _wwwExampleCom}),
        throwsA(isA<HttpException>()),
      );
      await arrived.future;

      client.close(force: true);

      expect(await server.questions.single.dropped, 0);
      await answer;
    });

    test('has not left if it took the whole answer', () async {
      var dropped = false;
      await ask({'dns': _wwwExampleCom});
      unawaited(server.questions.single.dropped.then((_) => dropped = true));

      // The next question comes over a connection of its own, opened when the
      // first one was closed at both ends.
      await ask({'dns': _wwwExampleCom});

      expect(dropped, isFalse);
    });
  });

  test('close drops the questions it still holds', () async {
    final arrived = Completer<void>();
    server.reply = (_) {
      arrived.complete();
      return DohReply.hold(Completer<DohReply>().future);
    };
    final answer = expectLater(
      ask({'dns': _wwwExampleCom}),
      throwsA(isA<HttpException>()),
    );
    await arrived.future;

    await server.close();

    await answer;
  });

  test('dnsAnswer is the message a service would send', () {
    expect(
      dnsAnswer('a.example', code: 2),
      _bytes(
        '00 00  81 82  00 01  00 00  00 00  00 00 '
        '01 61  07 65 78 61 6d 70 6c 65  00  00 01  00 01',
      ),
    );
  });
}
