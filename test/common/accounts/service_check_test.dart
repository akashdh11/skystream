/// What becomes of a question to a service: yes, a clear no, or nobody knows,
/// and that it always ends.
library;

import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_test/sky_test.dart'
    show ScriptedAdapter, ScriptedAnswer, TestHttpServer;
import 'package:skystream/common/accounts/service_check.dart';

const _page = '<!DOCTYPE html><html><body>Just a moment...</body></html>';

/// A no with [status] 401, as most services say it.
ServiceRefusal? _on401(int status) => status == 401 ? ServiceRefusal.key : null;

/// Too many requests, said at 03:04:05 by the service's clock, which counts
/// those of a minute anew at [reset].
ScriptedAnswer _counted({
  required String reset,
  String leftInHour = '900',
  String leftInDay = '7000',
}) => ScriptedAnswer.json(
  {},
  status: 429,
  headers: {
    'date': ['Fri, 02 Jan 2026 03:04:05 GMT'],
    'x-ratelimit-reset': [reset],
    'x-ratelimit-remaining': ['0'],
    'x-ratelimit-remaining-hour': [leftInHour],
    'x-ratelimit-remaining-day': [leftInDay],
  },
);

ScriptedAnswer _html(int status) => ScriptedAnswer.bytes(
  utf8.encode(_page),
  status: status,
  headers: {
    'content-type': ['text/html; charset=utf-8'],
  },
);

void main() {
  late ScriptedAdapter net;
  late Dio client;

  setUp(() {
    net = ScriptedAdapter();
    client = Dio()..httpClientAdapter = net;
  });

  /// Asks once, by a call that takes any 200 whose body says so.
  Future<ServiceCheck> ask({
    Future<void>? stopped,
    ServiceRefusal? Function(int status) refusal = _on401,
  }) => askService(
    client,
    (dio) async {
      final answer = await dio.get<dynamic>('https://service.test/check');
      return (answer.data as Map<String, dynamic>)['ok'] == true;
    },
    refusal: refusal,
    stopped: stopped,
  );

  test('a yes is a yes', () async {
    net.enqueue(ScriptedAnswer.json({'ok': true}));
    expect(await ask(), isA<ServiceAccepted>());
  });

  test('says what each answer means, and is sure of a no only when the '
      'service gives it as data', () async {
    for (final (answer, means) in [
      (
        ScriptedAnswer.json({'error': 'who?'}, status: 401),
        'ServiceRefused(key)',
      ),
      (_html(401), 'ServiceNotChecked(blocked, null)'),
      (_html(200), 'ServiceNotChecked(blocked, null)'),
      (
        // A page that says it is something else.
        ScriptedAnswer.bytes(utf8.encode('\n  $_page'), status: 403),
        'ServiceNotChecked(blocked, null)',
      ),
      (
        ScriptedAnswer.json(
          {},
          status: 429,
          headers: {
            'retry-after': ['90'],
          },
        ),
        'ServiceNotChecked(tooOften, 0:01:30.000000)',
      ),
      (
        ScriptedAnswer.json({}, status: 429),
        'ServiceNotChecked(tooOften, null)',
      ),
      (
        // The moment when the minute's requests are counted anew.
        _counted(reset: '2026-01-02T03:04:45.000Z'),
        'ServiceNotChecked(tooOften, 0:00:40.000000)',
      ),
      (
        _counted(reset: '2026-01-02T03:04:45.000Z', leftInHour: '0'),
        'ServiceNotChecked(tooOften, null)',
      ),
      (
        _counted(reset: '2026-01-02T03:04:45.000Z', leftInDay: '0'),
        'ServiceNotChecked(tooOften, null)',
      ),
      (
        _counted(reset: '2026-01-02T03:04:04.000Z'),
        'ServiceNotChecked(tooOften, null)',
      ),
      (_counted(reset: 'soon'), 'ServiceNotChecked(tooOften, null)'),
      (
        ScriptedAnswer.json({}, status: 503),
        'ServiceNotChecked(unreadable, null)',
      ),
      (
        ScriptedAnswer.json({'ok': false}),
        'ServiceNotChecked(unreadable, null)',
      ),
      (
        ScriptedAnswer.json(['no', 'map']),
        'ServiceNotChecked(unreadable, null)',
      ),
      (
        ScriptedAnswer.bytes(
          utf8.encode('{"ok": tr'),
          headers: {
            'content-type': ['application/json'],
          },
        ),
        'ServiceNotChecked(unreadable, null)',
      ),
      (
        ScriptedAnswer.error(DioExceptionType.connectionError),
        'ServiceNotChecked(noAnswer, null)',
      ),
      (
        ScriptedAnswer.error(DioExceptionType.receiveTimeout),
        'ServiceNotChecked(noAnswer, null)',
      ),
    ]) {
      net.enqueue(answer);
      expect('${await ask()}', means);
    }
  });

  test('a request made in earnest is read the same way', () async {
    for (final (answer, means) in [
      (ScriptedAnswer.json({}, status: 401), 'ServiceRefused(key)'),
      (_html(401), 'ServiceNotChecked(blocked, null)'),
      (
        ScriptedAnswer.json({}, status: 429),
        'ServiceNotChecked(tooOften, null)',
      ),
      (
        ScriptedAnswer.error(DioExceptionType.connectionTimeout),
        'ServiceNotChecked(noAnswer, null)',
      ),
      (
        ScriptedAnswer.bytes(
          utf8.encode('{"ok": tr'),
          headers: {
            'content-type': ['application/json'],
          },
        ),
        'ServiceNotChecked(unreadable, null)',
      ),
    ]) {
      net.enqueue(answer);
      try {
        await client.get<dynamic>('https://service.test/film?api_key=a-key');
        fail('it ends in an error');
      } on DioException catch (error) {
        final check = serviceCheckOf(error, refusal: _on401);
        expect('$check', means);
        expect('$check', isNot(contains('a-key')));
      }
    }
  });

  test('a no that the caller swallows is still seen', () async {
    net.enqueue(ScriptedAnswer.json({}, status: 401));
    final check = await askService(client, (dio) async {
      try {
        await dio.get<dynamic>('https://service.test/check');
      } on DioException {
        // As the search's own calls do.
      }
      return false;
    }, refusal: _on401);
    expect('$check', 'ServiceRefused(key)');
  });

  test('goes through the client as it is, but opens no window for a bot '
      'check', () async {
    client.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          options.headers['x-own'] = 'here';
          handler.next(options);
        },
      ),
    );
    net.enqueue(ScriptedAnswer.json({'ok': true}));
    await ask();
    final sent = net.calls.single;
    expect(sent.headers['x-own'], 'here');
    expect(sent.extra, containsPair('clearance.enabled', false));
    expect(client.interceptors.whereType<InterceptorsWrapper>(), hasLength(1));
    expect(client.options.extra, isEmpty);
  });

  test('gives a service that never answers eight seconds', () {
    fakeAsync((time) {
      net.enqueue(ScriptedAnswer.hold(Completer()));
      ServiceCheck? check;
      unawaited(ask().then((value) => check = value));
      time.elapse(kServiceCheckLimit - const Duration(milliseconds: 1));
      expect(check, isNull);
      time.elapse(const Duration(milliseconds: 1));
      expect('$check', 'ServiceNotChecked(noAnswer, null)');
      expect(net.cancels, 1);
      expect(time.pendingTimers, isEmpty);
    });
  });

  test('ends as soon as nobody waits for it any more', () async {
    net.enqueue(ScriptedAnswer.hold(Completer()));
    final stopped = Completer<void>();
    final check = ask(stopped: stopped.future);
    await pumpEventQueue();
    expect(net.calls, hasLength(1));
    stopped.complete();
    expect('${await check}', 'ServiceNotChecked(noAnswer, null)');
    expect(net.cancels, 1);
  });

  test('reads no more than 4 MB of an answer', () async {
    final server = await TestHttpServer.start();
    addTearDown(server.close);
    var sent = 0;
    server.route('/check', (request) async {
      final answer = request.response..headers.set('content-type', 'text/json');
      final part = List.filled(256 * 1024, 0x20);
      try {
        for (; sent < 80; sent++) {
          answer.add(part);
          await answer.flush();
        }
        await answer.close();
      } on Object {
        // The app has hung up.
      }
    });
    final check = await askService(Dio(), (dio) async {
      await dio.get<dynamic>('${server.base.resolve('/check')}');
      return true;
    }, refusal: _on401);
    expect('$check', 'ServiceNotChecked(unreadable, null)');
    expect(sent, lessThan(80));
  });
}
