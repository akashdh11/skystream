import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_net/sky_net.dart';
import 'package:sky_test/sky_test.dart';

/// The question for the IPv4 address of `example.com` in the standard form.
const String _exampleCom = 'AAABAAABAAAAAAAAB2V4YW1wbGUDY29tAAABAAE';

const int _kilobyte = 1024;

/// Answers with a page, whatever it is asked: a portal that wants a sign-in.
const DohReply _page = DohReply.http(200, body: [0x3c, 0x70, 0x3e]);

/// A good answer to a question for `example.com`.
final Uint8List _message = dnsAnswer(
  'example.com',
  records: [const DnsRecord.a('192.0.2.7')],
);

/// A body that takes [length] bytes and has the address 192.0.2.7 at its front,
/// in the form [form].
DohReply _padded(DohForm form, int length) {
  final (type, front) = switch (form) {
    DohForm.standard => ('application/dns-message', _message),
    DohForm.json => (
      'application/dns-json',
      utf8.encode('{"Status":0,"Answer":[{"type":1,"data":"192.0.2.7"}]}'),
    ),
  };
  // Spaces mean nothing after JSON, and nothing after the first address of a
  // message is read.
  return DohReply.http(
    200,
    type: type,
    body: Uint8List(length)
      ..fillRange(0, length, 0x20)
      ..setAll(0, front),
  );
}

/// Whether a question failed, and for that reason.
Matcher _failsFor(DohFailureReason reason) =>
    throwsA(isA<DohFailure>().having((f) => f.reason, 'reason', reason));

/// An adapter whose every answer is a DNS message that never ends: a byte each
/// second, in the time of the test.
class _Trickling implements HttpClientAdapter {
  int cancelled = 0;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    unawaited(cancelFuture?.then((_) => cancelled++));
    return ResponseBody(
      Stream.periodic(const Duration(seconds: 1), (_) => Uint8List(1)),
      200,
      headers: {
        Headers.contentTypeHeader: ['application/dns-message'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  late TestDohServer server;
  late DohClient client;

  // The service is on the loopback interface, where no proxy of the shell's
  // belongs.
  setUpAll(() => HttpOverrides.global = LoopbackDirect());
  tearDownAll(() => HttpOverrides.global = null);

  setUp(() async {
    server = await TestDohServer.start(zone: {'example.com': '192.0.2.7'});
    addTearDown(server.close);
    client = DohClient();
    addTearDown(client.close);
  });

  Future<DohAnswer> ask([String host = 'example.com']) =>
      client.ask(server.endpoint, host);

  List<DohForm> forms() => [for (final q in server.questions) q.form];

  group('a service that speaks the standard form', () {
    test('is asked in it, with GET, and gives the address', () async {
      final answer = await ask();

      expect(answer.address, '192.0.2.7');
      expect(answer.lifetime, const Duration(minutes: 5));
      final question = server.questions.single;
      expect(question.form, DohForm.standard);
      expect(question.method, 'GET');
      expect(question.uri.toString(), '/dns-query?dns=$_exampleCom');
      expect(question.headers['accept'], 'application/dns-message');
    });

    test('is asked in no other, though it speaks both', () async {
      server.speaks = {DohForm.standard, DohForm.json};

      await ask();

      expect(forms(), [DohForm.standard]);
    });

    test('is not asked in JSON either because one answer was broken', () async {
      server.speaks = {DohForm.standard, DohForm.json};
      await ask();

      server.reply = (_) => _page;
      await expectLater(ask(), _failsFor(DohFailureReason.notDns));
      expect(forms(), [DohForm.standard, DohForm.standard]);

      server.reply = null;
      expect((await ask()).address, '192.0.2.7');
    });
  });

  group('a service that speaks JSON only', () {
    setUp(() => server.speaks = {DohForm.json});

    test('gives the address in JSON', () async {
      final answer = await ask();

      expect(answer.address, '192.0.2.7');
      expect(answer.lifetime, const Duration(minutes: 5));
      expect(forms(), [DohForm.standard, DohForm.json]);
      final question = server.questions.last;
      expect(question.method, 'GET');
      expect(question.uri.toString(), '/dns-query?name=example.com&type=A');
      expect(question.headers['accept'], 'application/dns-json');
    });

    test('is asked in JSON at once from then on, whatever the name', () async {
      server.zone['other.example'] = '192.0.2.8';
      await ask();

      expect((await ask('other.example')).address, '192.0.2.8');
      expect(forms(), [DohForm.standard, DohForm.json, DohForm.json]);

      // A broken answer doesn't change that.
      server.reply = (_) => _page;
      await expectLater(ask(), _failsFor(DohFailureReason.notDns));
      expect(forms().skip(3), [DohForm.json]);
    });
  });

  test('a service that speaks neither fails, and is asked in both forms '
      'again', () async {
    server.speaks = {};

    await expectLater(ask(), _failsFor(DohFailureReason.notDns));
    expect(forms(), [DohForm.standard, DohForm.json]);
    await expectLater(ask(), _failsFor(DohFailureReason.notDns));
    expect(forms(), [
      DohForm.standard,
      DohForm.json,
      DohForm.standard,
      DohForm.json,
    ]);
  });

  group('of two questions at a time', () {
    late Completer<DohReply> first;
    late Completer<DohReply> second;
    late Completer<void> bothArrived;

    setUp(() {
      first = Completer<DohReply>();
      second = Completer<DohReply>();
      bothArrived = Completer<void>();
      server
        ..speaks = {DohForm.standard, DohForm.json}
        ..zone['second.example'] = '192.0.2.8'
        ..reply = (question) {
          if (server.questions.length > 2) return null;
          if (server.questions.length == 2) bothArrived.complete();
          return DohReply.hold(
            question.name == 'example.com' ? first.future : second.future,
          );
        };
    });

    final good = DohReply.http(
      200,
      type: 'application/dns-message',
      body: _message,
    );

    test('one answered in the standard form keeps the other from '
        'JSON', () async {
      final answer = ask();
      final broken = expectLater(
        ask('second.example'),
        _failsFor(DohFailureReason.notDns),
      );
      await bothArrived.future;

      first.complete(good);
      await answer;
      second.complete(_page);

      await broken;
      expect(forms(), [DohForm.standard, DohForm.standard]);
    });

    test('the one answered first decides on the form', () async {
      final answer = ask();
      final other = ask('second.example');
      await bothArrived.future;

      // JSON comes to its aid, and is what the service has answered in first.
      second.complete(_page);
      expect((await other).address, '192.0.2.8');
      first.complete(good);
      expect((await answer).address, '192.0.2.7');

      await ask();
      expect(forms().skip(2), [DohForm.json, DohForm.json]);
    });
  });

  test('the form belongs to the service that answered in it', () async {
    server.speaks = {DohForm.json};
    final other = await TestDohServer.start(zone: {'example.com': '192.0.2.9'});
    addTearDown(other.close);
    await ask();

    expect(
      (await client.ask(other.endpoint, 'example.com')).address,
      '192.0.2.9',
    );
    expect(other.questions.single.form, DohForm.standard);
  });

  test('a query the address has is kept, in both forms', () async {
    server.speaks = {DohForm.json};
    final endpoint = server.endpoint.replace(query: 'id=a%2Fb&x');

    await client.ask(endpoint, 'example.com');

    final [standard, json] = server.questions;
    expect(standard.uri.query, 'id=a%2Fb&x&dns=$_exampleCom');
    expect(json.uri.query, 'id=a%2Fb&x&name=example.com&type=A');
  });

  test('the connection of a good answer serves the next question', () async {
    final service = await TestHttpServer.start();
    addTearDown(service.close);
    final ports = <int>[];
    service.route('/dns-query', (request) async {
      ports.add(request.connectionInfo!.remotePort);
      request.response
        ..headers.contentType = ContentType('application', 'dns-message')
        ..add(_message);
      await request.response.close();
    });
    final endpoint = service.base.resolve('/dns-query');

    await client.ask(endpoint, 'example.com');
    await client.ask(endpoint, 'example.com');

    expect(ports, hasLength(2));
    expect(ports.first, ports.last);
  });

  test('a fragment the address has is left out', () async {
    final endpoint = server.endpoint.replace(fragment: 'top');

    expect((await client.ask(endpoint, 'example.com')).address, '192.0.2.7');
  });

  group('what counts as no answer, and is not asked in JSON:', () {
    for (final status in [500, 502, 503, 504]) {
      test('status $status', () async {
        server.reply = (_) => DohReply.http(status);

        await expectLater(ask(), _failsFor(DohFailureReason.noAnswer));
        expect(forms(), [DohForm.standard]);
      });
    }

    test('a connection closed before the answer', () async {
      server.reply = (_) => const DohReply.hangUp();

      await expectLater(ask(), _failsFor(DohFailureReason.noAnswer));
      expect(forms(), [DohForm.standard]);
    });

    test('a connection closed in the middle of the answer', () async {
      server.reply = (_) => DohReply.hangUp(
        after: ascii.encode(
          'HTTP/1.1 200 OK\r\n'
          'Content-Type: application/dns-message\r\n'
          'Content-Length: 100\r\n'
          '\r\n'
          'not a hundred',
        ),
      );

      await expectLater(ask(), _failsFor(DohFailureReason.noAnswer));
      expect(forms(), [DohForm.standard]);
    });

    test('no connection', () async {
      await server.close();

      await expectLater(ask(), _failsFor(DohFailureReason.noAnswer));
    });
  });

  group('what counts as a refusal, and is not asked in JSON:', () {
    for (final status in [401, 403, 429, 505]) {
      test('status $status', () async {
        server.reply = (_) => DohReply.http(status);

        await expectLater(ask(), _failsFor(DohFailureReason.refused));
        expect(forms(), [DohForm.standard]);
      });
    }

    test('the DNS code for it', () async {
      server.reply = (_) => const DohReply.dns(code: 5);

      await expectLater(ask(), _failsFor(DohFailureReason.refused));
      expect(forms(), [DohForm.standard]);
    });

    test('the DNS code for it in JSON', () async {
      server
        ..speaks = {DohForm.json}
        ..reply = (question) =>
            question.form == DohForm.json ? const DohReply.dns(code: 5) : null;

      await expectLater(ask(), _failsFor(DohFailureReason.refused));
    });
  });

  group('what is no DNS, and is asked in JSON:', () {
    for (final (what, reply) in [
      ('a page for a missing address', const DohReply.http(404, body: [0x3c])),
      ('status 400', const DohReply.http(400)),
      ('status 415', const DohReply.http(415)),
      (
        'a success status that is not 200, whatever comes with it',
        DohReply.http(203, type: 'application/dns-message', body: _message),
      ),
      ('a page', _page),
      (
        'a message that is said to be something else',
        DohReply.http(200, type: 'application/octet-stream', body: _message),
      ),
      (
        'an answer of no bytes',
        const DohReply.http(200, type: 'application/dns-message'),
      ),
      (
        'an answer that can not be read',
        const DohReply.http(
          200,
          type: 'application/dns-message',
          body: [1, 2, 3],
        ),
      ),
      ('the DNS code for a format error', const DohReply.dns(code: 1)),
      ('the DNS code for not implemented', const DohReply.dns(code: 4)),
    ]) {
      test(what, () async {
        server
          ..speaks = {DohForm.json}
          ..reply = (question) =>
              question.form == DohForm.standard ? reply : null;

        expect((await ask()).address, '192.0.2.7');
        expect(forms(), [DohForm.standard, DohForm.json]);

        // And in JSON as well, it is no DNS.
        server.reply = (_) => reply;
        final other = DohClient();
        addTearDown(other.close);
        await expectLater(
          other.ask(server.endpoint, 'example.com'),
          _failsFor(DohFailureReason.notDns),
        );
      });
    }

    test('a redirect that leads round in circles', () async {
      server
        ..speaks = {DohForm.json}
        ..reply = (question) => question.form == DohForm.standard
            ? DohReply.hangUp(
                after: ascii.encode(
                  'HTTP/1.1 302 Found\r\n'
                  'Location: /dns-query?dns=$_exampleCom\r\n'
                  '\r\n',
                ),
              )
            : null;

      expect((await ask()).address, '192.0.2.7');
      expect(forms().last, DohForm.json);
    });
  });

  group('what is an answer, though it has no address:', () {
    for (final (what, reply) in [
      ('no such name', const DohReply.dns(code: 3)),
      ('a server failure', const DohReply.dns(code: 2)),
      ('no records', const DohReply.dns()),
      (
        'only another name for it',
        const DohReply.dns(records: [DnsRecord.cname('cdn.example.net')]),
      ),
      (
        'only an IPv6 address',
        const DohReply.dns(records: [DnsRecord.aaaa('2001:db8::7')]),
      ),
    ]) {
      test(what, () async {
        server.reply = (_) => reply;

        expect((await ask()).address, isNull);
        expect(forms(), [DohForm.standard], reason: 'JSON would say the same');
      });

      test('$what, in JSON', () async {
        server
          ..speaks = {DohForm.json}
          ..reply = (question) => question.form == DohForm.json ? reply : null;

        expect((await ask()).address, isNull);
      });
    }
  });

  test('an answer about another name is none', () async {
    server.reply = (_) => DohReply.http(
      200,
      type: 'application/dns-message',
      body: dnsAnswer(
        'other.example',
        records: [const DnsRecord.a('192.0.2.7')],
      ),
    );

    await expectLater(ask(), _failsFor(DohFailureReason.notDns));
  });

  group(
    'the time an answer has lain in a cache is taken off its lifetime:',
    () {
      for (final (age, left) in [
        ('250', const Duration(seconds: 50)),
        ('300', Duration.zero),
        ('4000', Duration.zero),
        // What is no age says nothing.
        ('-5', const Duration(minutes: 5)),
        ('soon', const Duration(minutes: 5)),
      ]) {
        test('Age: $age', () async {
          final adapter = ScriptedAdapter()
            ..enqueue(
              ScriptedAnswer.bytes(
                _message,
                headers: {
                  Headers.contentTypeHeader: ['application/dns-message'],
                  'age': [age],
                },
              ),
            );
          final cached = DohClient(
            transport: Dio()..httpClientAdapter = adapter,
          );
          addTearDown(cached.close);

          final answer = await cached.ask(server.endpoint, 'example.com');

          expect(answer.address, '192.0.2.7');
          expect(answer.lifetime, left);
        });
      }
    },
  );

  test('a content type is read without its parameters, in any case', () async {
    server.reply = (_) => DohReply.http(
      200,
      type: 'Application/DNS-Message; charset=binary',
      body: _message,
    );

    expect((await ask()).address, '192.0.2.7');
  });

  test('a content type is quoted in part only, however long it is', () async {
    // Once it has answered in the standard form, that one's failure counts.
    await ask();
    server.reply = (_) => DohReply.http(200, type: 'text/${'x' * 5000}');

    await expectLater(
      ask(),
      throwsA(
        isA<DohFailure>().having(
          (f) => f.detail,
          'detail',
          allOf(startsWith('content type "text/xxx'), hasLength(lessThan(90))),
        ),
      ),
    );
  });

  group('the limit of 64 KB', () {
    for (final form in DohForm.values) {
      /// Asks in [form], with [reply] for the answer.
      Future<DohAnswer> askFor(DohReply reply) {
        server
          ..speaks = {form}
          ..reply = (question) => question.form == form ? reply : null;
        return ask();
      }

      test('lets an answer of just that through, ${form.name}', () async {
        expect(
          (await askFor(_padded(form, 64 * _kilobyte))).address,
          '192.0.2.7',
        );
      });

      test('stops an answer of a byte more, ${form.name}', () async {
        await expectLater(
          askFor(_padded(form, 64 * _kilobyte + 1)),
          _failsFor(DohFailureReason.notDns),
        );
      });

      test('drops the connection in the middle of 20 MB, '
          '${form.name}', () async {
        await expectLater(
          askFor(_padded(form, 20 * _kilobyte * _kilobyte)),
          _failsFor(DohFailureReason.notDns),
        );

        // This completes only if the client left before the end.
        await server.questions.lastWhere((q) => q.form == form).dropped;
      });
    }
  });

  test('an answer that can only be wrong is not waited for', () async {
    server
      ..speaks = {DohForm.json}
      ..reply = (question) => question.form == DohForm.standard
          ? const DohReply.endless(status: 404, type: 'text/html')
          : null;

    expect((await ask()).address, '192.0.2.7');
    await server.questions.first.dropped;
  });

  group('the time limit', () {
    test('ends an answer that never ends, and its connection', () async {
      client = DohClient(timeout: const Duration(seconds: 2));
      addTearDown(client.close);
      server.reply = (_) => const DohReply.endless();

      await expectLater(ask(), _failsFor(DohFailureReason.noAnswer));

      expect(await server.questions.single.dropped, greaterThan(0));
    });

    test('is 5 seconds, however much still comes in', () {
      fakeAsync((async) {
        final adapter = _Trickling();
        final client = DohClient(transport: Dio()..httpClientAdapter = adapter);
        Object? failure;
        unawaited(
          client
              .ask(Uri.parse('https://doh.test/dns-query'), 'example.com')
              .then<void>((_) {}, onError: (Object e) => failure = e),
        );

        async.elapse(const Duration(milliseconds: 4999));
        expect(failure, isNull);
        expect(adapter.cancelled, 0);

        async.elapse(const Duration(milliseconds: 1));
        expect(
          failure,
          isA<DohFailure>().having(
            (f) => f.reason,
            'reason',
            DohFailureReason.noAnswer,
          ),
        );
        expect(adapter.cancelled, 1);
      });
    });

    test('is one for both forms', () {
      fakeAsync((async) {
        final first = Completer<ScriptedAnswer>();
        final adapter = ScriptedAdapter()
          ..enqueue(ScriptedAnswer.hold(first))
          ..enqueue(ScriptedAnswer.hold(Completer()));
        final client = DohClient(transport: Dio()..httpClientAdapter = adapter);
        Object? failure;
        unawaited(
          client
              .ask(Uri.parse('https://doh.test/dns-query'), 'example.com')
              .then<void>((_) {}, onError: (Object e) => failure = e),
        );

        async.elapse(const Duration(seconds: 3));
        first.complete(ScriptedAnswer.bytes(const [], status: 404));
        async.elapse(const Duration(milliseconds: 1999));
        expect(adapter.calls, hasLength(2), reason: 'JSON is being tried');
        expect(failure, isNull);

        async.elapse(const Duration(milliseconds: 1));
        expect(failure, isA<DohFailure>());
        expect(adapter.cancels, 1);
      });
    });
  });

  test('a name that can not be asked for is not, and has no address', () async {
    for (final host in ['', '${'a' * 64}.example', 'b%c3%bc.example']) {
      expect((await ask(host)).address, isNull);
    }

    expect(server.questions, isEmpty);
  });

  group('close', () {
    // Not one of its own, which would end with it, and any question too.
    late Dio transport;

    setUp(() {
      transport = Dio();
      addTearDown(() => transport.close(force: true));
      client = DohClient(transport: transport);
    });

    test('ends the questions on their way at once', () {
      fakeAsync((async) {
        final adapter = ScriptedAdapter()
          ..enqueue(ScriptedAnswer.hold(Completer()));
        final client = DohClient(transport: Dio()..httpClientAdapter = adapter);
        Object? failure;
        unawaited(
          client
              .ask(Uri.parse('https://doh.test/dns-query'), 'example.com')
              .then<void>((_) {}, onError: (Object e) => failure = e),
        );
        async.elapse(const Duration(seconds: 1));
        expect(adapter.calls, hasLength(1));

        client.close();
        async.elapse(Duration.zero);

        expect(failure, isA<DohFailure>());
        expect(adapter.cancels, 1);
      });
    });

    test('leaves nothing to ask', () async {
      client.close();

      await expectLater(ask(), _failsFor(DohFailureReason.noAnswer));
      expect(server.questions, isEmpty);
    });

    test('leaves a transport it was given as it is', () async {
      client.close();

      client = DohClient(transport: transport);

      expect((await ask()).address, '192.0.2.7');
    });
  });

  group('a failure names the service by its host only', () {
    /// The words of the failure of a question to [endpoint].
    Future<String> wordsOf(Uri endpoint) async {
      try {
        await client.ask(endpoint, 'example.com');
      } on DohFailure catch (failure) {
        return '$failure';
      }
      fail('The question should have failed.');
    }

    for (final (what, reply) in [
      ('is no DNS', const DohReply.http(404)),
      ('refuses', const DohReply.http(403)),
      ('hangs up', const DohReply.hangUp()),
      ('sends its client round in circles', null),
    ]) {
      test('when it $what', () async {
        // The address of many a service has an id of its user's in it, in the
        // path or elsewhere.
        final endpoint = server.endpoint.replace(
          userInfo: 'personal-id',
          queryParameters: {'user': 'personal-id'},
        );
        server.reply = (_) =>
            reply ??
            DohReply.hangUp(
              after: ascii.encode(
                'HTTP/1.1 302 Found\r\nLocation: $endpoint\r\n\r\n',
              ),
            );

        final words = await wordsOf(endpoint);

        expect(words, contains('127.0.0.1'));
        expect(words, isNot(contains('personal-id')));
        expect(words, isNot(contains('dns=')));
        expect(words, isNot(contains('dns-query')));
      });
    }

    test('when its path is wrong', () async {
      final words = await wordsOf(
        server.endpoint.replace(path: '/personal-id'),
      );

      expect(words, isNot(contains('personal-id')));
    });

    test('when there is no connection', () async {
      final endpoint = server.endpoint.replace(path: '/personal-id');
      await server.close();

      final words = await wordsOf(endpoint);

      expect(words, contains('127.0.0.1'));
      expect(words, isNot(contains('personal-id')));
    });
  });
}
