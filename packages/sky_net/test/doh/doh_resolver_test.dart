import 'dart:async';
import 'dart:convert';
import 'dart:io'
    show
        ConnectionTask,
        HttpClient,
        HttpOverrides,
        InternetAddress,
        ServerSocket,
        Socket,
        SocketException;

import 'package:dio/dio.dart';
import 'package:dio/io.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_net/sky_net.dart';
import 'package:sky_net/src/doh/doh_adapter.dart' show DohAdapter;
import 'package:sky_net/src/doh/doh_transport.dart' show dohTransport;
import 'package:sky_test/sky_test.dart';

/// The DoH endpoint as most tests here see it.
extension on TestDohServer {
  /// How many questions reached it.
  int get calls => questions.length;

  /// Whether every question fails, as at an endpoint an ISP blocks. If not,
  /// [zone] answers.
  set blocked(bool blocked) =>
      reply = blocked ? (_) => const DohReply.hangUp() : null;
}

/// A clock the test drives by hand, so cooldowns can lapse without waiting.
class _FakeClock {
  DateTime now = DateTime.utc(2026, 1, 1, 12);
  DateTime call() => now;
  void advance(Duration d) => now = now.add(d);
}

/// For the tests whose endpoint is a [ScriptedAdapter]: they run in fake time,
/// in which real sockets do not complete.
const DohSettings _viaAdapter = DohSettings(
  enabled: true,
  provider: DohProvider.custom,
  customUrl: 'https://doh.test/dns-query',
);

/// The answer of such an endpoint: the address [ip], kept for 5 minutes. It
/// repeats no question, so it is one for every name.
ScriptedAnswer _anAnswerOf(String ip) => ScriptedAnswer.bytes(
  [
    ...[0, 0, 0x81, 0x80, 0, 0, 0, 1, 0, 0, 0, 0],
    ...[0, 0, 1, 0, 1, 0, 0, 0x01, 0x2c, 0, 4, ...ip.split('.').map(int.parse)],
  ],
  headers: {
    Headers.contentTypeHeader: ['application/dns-message'],
  },
);

/// A request it never answers.
ScriptedAnswer _silence() => ScriptedAnswer.hold(Completer<ScriptedAnswer>());

void main() {
  late TestDohServer endpoint;
  late DohSettings viaEndpoint;
  late _FakeClock fakeClock;
  late DohResolver doh;

  /// A resolver over [endpoint] with DoH switched on, closed when the test
  /// ends. Pass [applied] false for one that has not had its settings yet.
  DohResolver build({bool applied = true}) {
    final DohResolver resolver = DohResolver(clock: fakeClock.call);
    if (applied) resolver.apply(viaEndpoint);
    addTearDown(resolver.close);
    return resolver;
  }

  /// A resolver with DoH switched on whose endpoint is [adapter], in the time
  /// of `package:clock`.
  DohResolver over(ScriptedAdapter adapter, {Duration? resolveTimeout}) {
    final DohResolver resolver = DohResolver(
      transport: Dio()..httpClientAdapter = adapter,
      resolveTimeout: resolveTimeout ?? DohResolver.kResolveTimeout,
    )..apply(_viaAdapter);
    addTearDown(resolver.close);
    return resolver;
  }

  /// Has the endpoint hold its next question, and tells when that came. What
  /// [gate] completes with is the answer.
  Future<void> holdNext(Completer<DohReply> gate) {
    final Completer<void> arrived = Completer<void>();
    endpoint.reply = (_) {
      endpoint.reply = null;
      arrived.complete();
      return DohReply.hold(gate.future);
    };
    return arrived.future;
  }

  // The endpoint is on the loopback interface, where no proxy of the shell's
  // belongs.
  setUpAll(() => HttpOverrides.global = LoopbackDirect());
  tearDownAll(() => HttpOverrides.global = null);

  setUp(() async {
    endpoint = await TestDohServer.start();
    endpoint.blocked = true;
    addTearDown(endpoint.close);
    viaEndpoint = DohSettings(
      enabled: true,
      provider: DohProvider.custom,
      customUrl: '${endpoint.endpoint}',
    );
    fakeClock = _FakeClock();
    doh = build();
  });

  group('negative cache', () {
    test(
      'a failed lookup is not retried on the very next request for that host',
      () async {
        expect(await doh.resolve('api.example.test'), isNull);
        expect(endpoint.calls, 1);

        expect(await doh.resolve('api.example.test'), isNull);
        expect(
          endpoint.calls,
          1,
          reason:
              'the second request must be served from the negative cache, '
              'not re-pay the full DoH timeout',
        );
      },
    );

    test(
      'the negative entry expires so a recovered host resolves again',
      () async {
        expect(await doh.resolve('api.example.test'), isNull);
        expect(endpoint.calls, 1);

        endpoint.blocked = false;
        endpoint.zone['api.example.test'] = '203.0.113.7';

        // Still inside the negative TTL: no network, still null.
        fakeClock.advance(
          DohResolver.kNegativeCacheTtl - const Duration(seconds: 1),
        );
        expect(await doh.resolve('api.example.test'), isNull);
        expect(endpoint.calls, 1);

        fakeClock.advance(const Duration(seconds: 2));
        expect(await doh.resolve('api.example.test'), '203.0.113.7');
        expect(endpoint.calls, 2);
      },
    );

    test('a successful lookup is still cached for its TTL', () async {
      endpoint.blocked = false;
      endpoint.zone['cdn.example.test'] = '198.51.100.9';

      expect(await doh.resolve('cdn.example.test'), '198.51.100.9');
      expect(await doh.resolve('cdn.example.test'), '198.51.100.9');
      expect(endpoint.calls, 1);
    });
  });

  test('concurrent lookups for one host share a single query', () async {
    endpoint.blocked = false;
    endpoint.zone['many.example.test'] = '192.0.2.5';

    final List<String?> results = await Future.wait(<Future<String?>>[
      doh.resolve('many.example.test'),
      doh.resolve('many.example.test'),
      doh.resolve('many.example.test'),
    ]);

    expect(results, <String?>['192.0.2.5', '192.0.2.5', '192.0.2.5']);
    expect(endpoint.calls, 1);
  });

  group('circuit breaker', () {
    test('stops touching a blocked endpoint after the failure threshold, '
        'and closes again once it recovers', () async {
      // Distinct hosts, so the negative cache cannot be what suppresses these.
      for (int i = 0; i < DohResolver.kFailureThreshold; i++) {
        expect(await doh.resolve('host$i.example.test'), isNull);
      }
      expect(endpoint.calls, DohResolver.kFailureThreshold);
      expect(doh.isDegraded, isTrue);
      expect(doh.status, DohStatus.degraded);

      // Every further host now falls straight through to the system resolver.
      for (int i = 0; i < 20; i++) {
        expect(await doh.resolve('later$i.example.test'), isNull);
      }
      expect(
        endpoint.calls,
        DohResolver.kFailureThreshold,
        reason: 'the breaker must keep the blocked endpoint off the hot path',
      );

      // The portal gets signed into. The breaker must let a probe through
      // on its own: no restart, no setting change.
      endpoint.blocked = false;
      endpoint.zone['after.example.test'] = '203.0.113.42';
      fakeClock.advance(
        DohResolver.kBreakerCooldown + const Duration(seconds: 1),
      );

      expect(await doh.resolve('after.example.test'), '203.0.113.42');
      expect(doh.isDegraded, isFalse);
      expect(doh.status, DohStatus.active);
    });

    test('a still-blocked endpoint costs one probe per cooldown, not one per '
        'request', () async {
      for (int i = 0; i < DohResolver.kFailureThreshold; i++) {
        await doh.resolve('host$i.example.test');
      }
      expect(endpoint.calls, DohResolver.kFailureThreshold);

      fakeClock.advance(
        DohResolver.kBreakerCooldown + const Duration(seconds: 1),
      );

      // Half-open: exactly one of these ten reaches the wire.
      for (int i = 0; i < 10; i++) {
        expect(await doh.resolve('probe$i.example.test'), isNull);
      }
      expect(endpoint.calls, DohResolver.kFailureThreshold + 1);
      expect(doh.isDegraded, isTrue);
    });

    test(
      'lookups that arrive together after the cooldown send one probe',
      () async {
        for (int i = 0; i < DohResolver.kFailureThreshold; i++) {
          await doh.resolve('host$i.example.test');
        }
        fakeClock.advance(
          DohResolver.kBreakerCooldown + const Duration(seconds: 1),
        );

        // Half-open: the probe is still on the wire when the others arrive.
        final List<String?> answers = await Future.wait(<Future<String?>>[
          for (int i = 0; i < 10; i++) doh.resolve('probe$i.example.test'),
        ]);

        expect(answers, everyElement(isNull));
        expect(endpoint.calls, DohResolver.kFailureThreshold + 1);
      },
    );

    test('the cooldown backs off, but never past the ceiling', () async {
      for (int i = 0; i < DohResolver.kFailureThreshold; i++) {
        await doh.resolve('h$i.example.test');
      }

      // First cooldown: 30 s. Not yet lapsed at 29 s.
      fakeClock.advance(
        DohResolver.kBreakerCooldown - const Duration(seconds: 1),
      );
      await doh.resolve('a.example.test');
      expect(endpoint.calls, DohResolver.kFailureThreshold);

      // Lapsed: one probe, which fails, so the breaker re-opens for longer.
      fakeClock.advance(const Duration(seconds: 2));
      await doh.resolve('b.example.test');
      expect(endpoint.calls, DohResolver.kFailureThreshold + 1);

      // Second cooldown must exceed the first.
      fakeClock.advance(
        DohResolver.kBreakerCooldown + const Duration(seconds: 1),
      );
      await doh.resolve('c.example.test');
      expect(
        endpoint.calls,
        DohResolver.kFailureThreshold + 1,
        reason: 'the second cooldown should be longer than the first',
      );

      fakeClock.advance(DohResolver.kBreakerMaxCooldown);
      await doh.resolve('d.example.test');
      expect(endpoint.calls, DohResolver.kFailureThreshold + 2);
    });

    test(
      'changing the DoH provider gives the new endpoint a clean slate',
      () async {
        // Quad9 itself is never asked.
        final ScriptedAdapter adapter = ScriptedAdapter();
        for (int i = 0; i < DohResolver.kFailureThreshold; i++) {
          adapter.enqueue(
            ScriptedAnswer.error(DioExceptionType.connectionError),
          );
        }
        doh = over(adapter);
        for (int i = 0; i < DohResolver.kFailureThreshold; i++) {
          await doh.resolve('h$i.example.test');
        }
        expect(doh.isDegraded, isTrue);

        doh.apply(
          const DohSettings(enabled: true, provider: DohProvider.quad9),
        );

        expect(doh.isDegraded, isFalse);
        expect(doh.status, DohStatus.active);
      },
    );

    test('startOver is an explicit retry: it closes the breaker', () async {
      for (int i = 0; i < DohResolver.kFailureThreshold; i++) {
        await doh.resolve('h$i.example.test');
      }
      expect(doh.isDegraded, isTrue);

      doh.startOver();

      expect(doh.isDegraded, isFalse);
      endpoint.blocked = false;
      endpoint.zone['fresh.example.test'] = '192.0.2.77';
      expect(await doh.resolve('fresh.example.test'), '192.0.2.77');
    });

    // A phone that comes back from a tunnel asked for many names in it.
    test('after startOver a name that had just failed is asked for again, and '
        'a question that was on its way leaves nothing behind', () async {
      expect(await doh.resolve('film.example.test'), isNull);
      endpoint
        ..blocked = false
        ..zone['film.example.test'] = '192.0.2.78'
        ..zone['slow.example.test'] = '192.0.2.79';
      final Completer<DohReply> late = Completer<DohReply>();
      final Future<void> arrived = holdNext(late);
      final Future<String?> before = doh.resolve('slow.example.test');
      await arrived;

      doh.startOver();

      expect(await before, isNull, reason: 'it ends at once');
      expect(await doh.resolve('film.example.test'), '192.0.2.78');
      expect(await doh.resolve('slow.example.test'), '192.0.2.79');
      late.complete(const DohReply.hangUp());
      await pumpEventQueue();
      expect(doh.status, DohStatus.active);
      expect(await doh.resolve('slow.example.test'), '192.0.2.79');
    });

    test(
      'questions that were on their way when it opened lengthen its pause no '
      'further',
      () async {
        // Ten at a time: the third failure opens it, the other seven are of
        // questions asked before that.
        await Future.wait(<Future<String?>>[
          for (int i = 0; i < 10; i++) doh.resolve('h$i.example.test'),
        ]);

        expect(endpoint.calls, 10);
        expect(
          doh.pausedUntil,
          fakeClock.now.add(DohResolver.kBreakerCooldown),
        );

        // The probe is asked after it opened, and counts.
        fakeClock.advance(DohResolver.kBreakerCooldown);
        await doh.resolve('probe.example.test');
        expect(
          doh.pausedUntil,
          fakeClock.now.add(DohResolver.kBreakerCooldown * 2),
        );
      },
    );

    /// Sends as many questions as it takes to trip the breaker, and leaves them
    /// on their way. What comes back makes them fail. The questions after them
    /// get [later], or what the zone says.
    Future<Future<void> Function()> sendEnough({DohReply? later}) async {
      final Completer<DohReply> gate = Completer<DohReply>();
      final Completer<void> arrived = Completer<void>();
      endpoint.reply = (_) {
        if (endpoint.calls > DohResolver.kFailureThreshold) return later;
        if (endpoint.calls == DohResolver.kFailureThreshold) arrived.complete();
        return DohReply.hold(gate.future);
      };
      final List<Future<String?>> answers = <Future<String?>>[
        for (int i = 0; i < DohResolver.kFailureThreshold; i++)
          doh.resolve('early$i.example.test'),
      ];
      await arrived.future;
      return () async {
        gate.complete(const DohReply.hangUp());
        await Future.wait(answers);
      };
    }

    test('questions that were on their way when it closed do not open it '
        'again', () async {
      final Future<void> Function() fail = await sendEnough(
        later: const DohReply.hangUp(),
      );
      for (int i = 0; i < DohResolver.kFailureThreshold; i++) {
        await doh.resolve('h$i.example.test');
      }
      expect(doh.isDegraded, isTrue);
      doh.startOver();

      await fail();

      expect(doh.isDegraded, isFalse);
    });

    test('questions that were on their way when another one was answered still '
        'open it', () async {
      final Future<void> Function() fail = await sendEnough();
      endpoint.zone['up.example.test'] = '192.0.2.62';
      expect(await doh.resolve('up.example.test'), '192.0.2.62');

      await fail();

      expect(doh.isDegraded, isTrue);
    });

    test('only consecutive failures trip the breaker', () async {
      // Two failures, an answer, two more failures: never three in a row.
      int n = 0;
      for (final bool blocked in <bool>[true, true, false, true, true]) {
        endpoint.blocked = blocked;
        await doh.resolve('c${n++}.example.test');
      }
      expect(doh.isDegraded, isFalse);

      endpoint.blocked = true;
      await doh.resolve('third.example.test');

      expect(doh.isDegraded, isTrue);
    });

    test('the cooldown stops growing at the ceiling, however long the outage '
        'lasts', () async {
      // Every probe fails, so every probe doubles the cooldown. Left alone,
      // 30 s doubled 69 times would be absurd (and would overflow an int); the
      // ceiling and the cap on doublings keep it at 5 minutes.
      for (int i = 0; i < DohResolver.kFailureThreshold; i++) {
        await doh.resolve('h$i.example.test');
      }
      for (int trip = 2; trip <= 70; trip++) {
        fakeClock.advance(
          DohResolver.kBreakerMaxCooldown + const Duration(seconds: 1),
        );
        await doh.resolve('probe$trip.example.test');
      }
      final int calls = endpoint.calls;

      fakeClock.advance(
        DohResolver.kBreakerMaxCooldown - const Duration(seconds: 1),
      );
      await doh.resolve('early.example.test');
      expect(endpoint.calls, calls, reason: 'still cooling down');

      fakeClock.advance(const Duration(seconds: 2));
      await doh.resolve('late.example.test');
      expect(endpoint.calls, calls + 1, reason: 'capped at the ceiling');
    });

    test('applying the same settings again leaves the breaker alone', () async {
      for (int i = 0; i < DohResolver.kFailureThreshold; i++) {
        await doh.resolve('h$i.example.test');
      }
      expect(doh.isDegraded, isTrue);

      doh.apply(viaEndpoint);

      expect(doh.isDegraded, isTrue);
      expect(doh.status, DohStatus.degraded);
      await doh.resolve('h0.example.test');
      expect(
        endpoint.calls,
        DohResolver.kFailureThreshold,
        reason: 'the negative cache was not thrown away either',
      );
    });

    test('a recovery starts the back-off over', () async {
      for (int i = 0; i < DohResolver.kFailureThreshold; i++) {
        await doh.resolve('h$i.example.test');
      }
      // The first probe fails, so the second cooldown is twice the first.
      fakeClock.advance(
        DohResolver.kBreakerCooldown + const Duration(seconds: 1),
      );
      await doh.resolve('probe.example.test');
      // The second probe succeeds and closes the breaker.
      endpoint.blocked = false;
      endpoint.zone['ok.example.test'] = '192.0.2.80';
      fakeClock.advance(DohResolver.kBreakerCooldown * 2);
      expect(await doh.resolve('ok.example.test'), '192.0.2.80');
      expect(doh.isDegraded, isFalse);

      // It trips again. The cooldown is the first one's, not a third trip's.
      endpoint.blocked = true;
      for (int i = 0; i < DohResolver.kFailureThreshold; i++) {
        await doh.resolve('again$i.example.test');
      }
      expect(doh.isDegraded, isTrue);
      final int calls = endpoint.calls;
      fakeClock.advance(
        DohResolver.kBreakerCooldown + const Duration(seconds: 1),
      );
      await doh.resolve('probe2.example.test');
      expect(endpoint.calls, calls + 1, reason: 'a probe after 31 s');
    });

    test('turning DoH off reports off, not degraded', () async {
      for (int i = 0; i < DohResolver.kFailureThreshold; i++) {
        await doh.resolve('h$i.example.test');
      }
      expect(doh.status, DohStatus.degraded);

      doh.apply(viaEndpoint.copyWith(enabled: false));
      expect(doh.status, DohStatus.off);
      expect(await doh.resolve('anything.example.test'), isNull);
    });
  });

  test('a stalled endpoint is abandoned at the resolve budget', () {
    // Fake time: the budget is exact and nothing waits on a real clock.
    fakeAsync((FakeAsync async) {
      final ScriptedAdapter adapter = ScriptedAdapter()
        ..enqueue(_silence())
        ..enqueue(_silence())
        ..enqueue(_silence());
      doh = over(adapter, resolveTimeout: const Duration(milliseconds: 40));

      final List<String?> answers = <String?>[];
      void ask(String host) => unawaited(doh.resolve(host).then(answers.add));

      ask('slow.example.test');
      async.elapse(const Duration(milliseconds: 39));
      expect(answers, isEmpty, reason: 'the budget has not run out yet');
      async.elapse(const Duration(milliseconds: 1));
      expect(answers, <String?>[
        null,
      ], reason: 'resolve() must not outlive its own budget');

      // And the timeout counts against the endpoint, not the name.
      ask('slow2.example.test');
      async.elapse(const Duration(milliseconds: 40));
      ask('slow3.example.test');
      async.elapse(const Duration(milliseconds: 40));
      expect(answers, <String?>[null, null, null]);
      expect(doh.isDegraded, isTrue);
    });
  });

  test('the DoH guard is a backstop: the resolver gives up first', () {
    // That the guard, with the wait for the settings, stays inside the connect
    // budget is pinned in sky_http_config_test.dart.
    for (final SkyHttpConfig config in <SkyHttpConfig>[
      const SkyHttpConfig(),
      SkyHttpConfig.v2Compatible,
    ]) {
      expect(
        config.dohResolveGuard,
        greaterThanOrEqualTo(DohResolver.kResolveTimeout),
        reason: 'the guard is a backstop; the resolver must time out first',
      );
    }
  });

  test('the limits are the values the resolver had in v2', () {
    // The tests above read these through their names, so a changed value
    // would pass them. These are the numbers themselves.
    expect(DohResolver.kResolveTimeout, const Duration(seconds: 5));
    expect(DohResolver.kNegativeCacheTtl, const Duration(seconds: 60));
    expect(DohResolver.kBreakerCooldown, const Duration(seconds: 30));
    expect(DohResolver.kBreakerMaxCooldown, const Duration(minutes: 5));
    expect(DohResolver.kFailureThreshold, 3);
    expect(DohResolver.kMaxCacheEntries, 512);
  });

  group('the lookup', () {
    test('asks the endpoint for the A records of the name', () async {
      endpoint.blocked = false;
      endpoint.zone['q.example.test'] = '192.0.2.9';

      expect(await doh.resolve('q.example.test'), '192.0.2.9');

      final DohQuestion question = endpoint.questions.single;
      expect(question.method, 'GET');
      expect(question.form, DohForm.standard);
      expect(question.name, 'q.example.test');
      expect(question.type, 1);
      expect(question.headers['accept'], 'application/dns-message');
    });

    test('asks for them as DNS JSON where the standard form is not '
        'spoken', () async {
      endpoint
        ..blocked = false
        ..speaks = {DohForm.json}
        ..zone['q.example.test'] = '192.0.2.9';

      expect(await doh.resolve('q.example.test'), '192.0.2.9');

      final DohQuestion question = endpoint.questions.last;
      expect(question.uri.toString(), '/dns-query?name=q.example.test&type=A');
      expect(question.headers['accept'], 'application/dns-json');
    });

    test('queries the endpoint of the selected provider', () async {
      final ScriptedAdapter adapter = ScriptedAdapter()
        ..enqueue(_anAnswerOf('192.0.2.9'));
      doh = over(adapter)
        ..apply(const DohSettings(enabled: true, provider: DohProvider.quad9));

      await doh.resolve('p.example.test');

      expect(
        adapter.calls.single.uri.toString(),
        startsWith('https://dns.quad9.net/dns-query?dns='),
      );
    });

    test('makes no request while DoH is off', () async {
      doh.apply(viaEndpoint.copyWith(enabled: false));

      expect(await doh.resolve('off.example.test'), isNull);
      expect(endpoint.calls, 0);
    });

    test('takes the first A record and skips the other types', () async {
      endpoint.reply = (_) => const DohReply.dns(
        records: <DnsRecord>[
          DnsRecord.cname('edge.example.test', ttl: 60),
          DnsRecord.a('192.0.2.44', ttl: 120),
          DnsRecord.a('192.0.2.45', ttl: 120),
        ],
      );

      expect(await doh.resolve('cname.example.test'), '192.0.2.44');
    });

    test('keeps an answer for the TTL it carries', () async {
      endpoint.reply = (_) => const DohReply.dns(
        records: <DnsRecord>[DnsRecord.a('192.0.2.50', ttl: 10)],
      );

      expect(await doh.resolve('short.example.test'), '192.0.2.50');
      fakeClock.advance(const Duration(seconds: 9));
      expect(await doh.resolve('short.example.test'), '192.0.2.50');
      expect(endpoint.calls, 1, reason: 'still inside its 10 s');

      fakeClock.advance(const Duration(seconds: 2));
      expect(await doh.resolve('short.example.test'), '192.0.2.50');
      expect(endpoint.calls, 2, reason: 'past its 10 s');
    });

    test('keeps an answer without a TTL for 300 seconds', () async {
      // Only JSON can leave it out.
      endpoint
        ..speaks = {DohForm.json}
        ..reply = (DohQuestion question) => question.form == DohForm.json
            ? DohReply.http(
                200,
                type: 'application/dns-json',
                body: utf8.encode(
                  '{"Status":0,"Answer":[{"type":1,"data":"192.0.2.51"}]}',
                ),
              )
            : null;
      int asked() =>
          endpoint.questions.where((q) => q.form == DohForm.json).length;

      await doh.resolve('nottl.example.test');
      fakeClock.advance(const Duration(seconds: 299));
      await doh.resolve('nottl.example.test');
      expect(asked(), 1);

      fakeClock.advance(const Duration(seconds: 2));
      await doh.resolve('nottl.example.test');
      expect(asked(), 2);
    });

    test('a name that does not exist is remembered but never trips the '
        'breaker', () async {
      endpoint.blocked = false;

      // The endpoint answered: the name is missing, not the endpoint.
      for (int i = 0; i < DohResolver.kFailureThreshold * 3; i++) {
        expect(await doh.resolve('missing$i.example.test'), isNull);
      }

      expect(endpoint.calls, DohResolver.kFailureThreshold * 3);
      expect(doh.isDegraded, isFalse);
      expect(doh.status, DohStatus.active);

      await doh.resolve('missing0.example.test');
      expect(
        endpoint.calls,
        DohResolver.kFailureThreshold * 3,
        reason: 'a missing name is remembered like a failed lookup',
      );
    });

    test('a name with no A record is such a name too', () async {
      endpoint.reply = (_) => const DohReply.dns(
        records: <DnsRecord>[DnsRecord.aaaa('2001:db8::1', ttl: 60)],
      );

      for (int i = 0; i < DohResolver.kFailureThreshold; i++) {
        expect(await doh.resolve('v6only.example.test'), isNull);
        fakeClock.advance(DohResolver.kNegativeCacheTtl);
      }

      expect(doh.isDegraded, isFalse);
    });

    test('a name with no answer section is such a name too', () async {
      // "No data": the name exists, it has no A record. Common for a name that
      // only has an AAAA record.
      endpoint.reply = (_) => const DohReply.dns();
      for (int i = 0; i < DohResolver.kFailureThreshold; i++) {
        expect(await doh.resolve('nodata$i.example.test'), isNull);
      }

      expect(doh.isDegraded, isFalse);
    });

    test('an answer that is not DNS counts against the endpoint', () async {
      endpoint.reply = (_) =>
          DohReply.http(200, body: utf8.encode('<html>captive portal</html>'));
      for (int i = 0; i < DohResolver.kFailureThreshold; i++) {
        expect(await doh.resolve('junk$i.example.test'), isNull);
      }

      expect(doh.isDegraded, isTrue);
      expect(doh.status, DohStatus.degraded);
    });

    test('an answer of the wrong shape counts against the endpoint', () async {
      endpoint
        ..speaks = {DohForm.json}
        ..reply = (DohQuestion question) => question.form == DohForm.json
            ? DohReply.http(
                200,
                type: 'application/dns-json',
                body: utf8.encode('{"Status":0,"Answer":"not a list"}'),
              )
            : null;
      for (int i = 0; i < DohResolver.kFailureThreshold; i++) {
        expect(await doh.resolve('shape$i.example.test'), isNull);
      }

      expect(doh.isDegraded, isTrue);
    });

    test('an answer that is not a 200 counts against the endpoint, even if '
        'it is a success status', () async {
      endpoint.reply = (_) =>
          const DohReply.http(204, type: 'application/dns-message');

      for (final String host in <String>[
        'empty.example.test',
        'empty2.example.test',
        'empty3.example.test',
      ]) {
        expect(await doh.resolve(host), isNull);
      }

      expect(doh.isDegraded, isTrue);
    });

    test('an HTTP error from the endpoint counts against it', () async {
      endpoint.reply = (_) => const DohReply.http(503);

      for (int i = 0; i < DohResolver.kFailureThreshold; i++) {
        expect(await doh.resolve('err$i.example.test'), isNull);
      }

      expect(doh.isDegraded, isTrue);
    });
  });

  group('the cache bound', () {
    // Every case fills the cache with fresh answers through the fake endpoint.
    Future<void> fill(String prefix, int count) async {
      endpoint.blocked = false;
      for (int i = 0; i < count; i++) {
        endpoint.zone['$prefix$i.example.test'] = '192.0.2.1';
        await doh.resolve('$prefix$i.example.test');
      }
    }

    test('keeps what is fresh when pruning the expired is enough', () async {
      await fill('old', 300);
      fakeClock.advance(const Duration(seconds: 301));

      // The 513th entry goes over the bound; the 300 expired ones go.
      await fill('new', DohResolver.kMaxCacheEntries - 300 + 1);
      final int calls = endpoint.calls;

      expect(await doh.resolve('new0.example.test'), '192.0.2.1');
      expect(
        await doh.resolve(
          'new${DohResolver.kMaxCacheEntries - 300}.example.test',
        ),
        '192.0.2.1',
      );
      expect(endpoint.calls, calls, reason: 'the fresh answers survived');
    });

    test('empties the cache when nothing has expired and it is still over the '
        'bound', () async {
      await fill('h', DohResolver.kMaxCacheEntries);
      final int calls = endpoint.calls;
      expect(await doh.resolve('h0.example.test'), '192.0.2.1');
      expect(endpoint.calls, calls, reason: 'at the bound, nothing is dropped');

      // The 513th fresh entry cannot be made room for.
      await fill('extra', 1);
      expect(endpoint.calls, calls + 1);

      expect(await doh.resolve('h0.example.test'), '192.0.2.1');
      expect(
        endpoint.calls,
        calls + 2,
        reason: 'a cache that stays over its bound is dropped whole',
      );
    });
  });

  group('settings', () {
    test('start as DoH off with Cloudflare selected', () {
      final DohResolver fresh = build(applied: false);

      expect(fresh.settings, const DohSettings());
      expect(fresh.enabled, isFalse);
      expect(fresh.status, DohStatus.off);
      expect(fresh.isDegraded, isFalse);
    });

    test('are what the last apply said', () {
      const DohSettings chosen = DohSettings(
        enabled: true,
        provider: DohProvider.google,
        customUrl: 'https://doh.test/q',
      );

      doh.apply(chosen);

      expect(doh.settings, chosen);
      expect(doh.enabled, isTrue);
    });

    test('compare by value', () {
      const DohSettings a = DohSettings(
        enabled: true,
        provider: DohProvider.google,
        customUrl: 'u',
      );
      const DohSettings b = DohSettings(
        enabled: true,
        provider: DohProvider.google,
        customUrl: 'u',
      );

      expect(a, b);
      expect(a.hashCode, b.hashCode);
      expect(a.copyWith(enabled: false), isNot(a));
      expect(a.copyWith(provider: DohProvider.quad9), isNot(a));
      expect(a.copyWith(customUrl: 'v'), isNot(a));
      expect(const DohSettings(), const DohSettings());
    });

    test('copyWith changes only what it is given', () {
      const DohSettings a = DohSettings(
        enabled: true,
        provider: DohProvider.google,
        customUrl: 'u',
      );

      expect(
        a.copyWith(provider: DohProvider.quad9),
        const DohSettings(
          enabled: true,
          provider: DohProvider.quad9,
          customUrl: 'u',
        ),
      );
      expect(a.copyWith(), a);
    });

    test('names every provider by its public resolver', () {
      const String typed = 'https://doh.example/q';

      expect(
        <DohProvider, String>{
          for (final DohProvider p in DohProvider.values) p: p.endpoint(typed),
        },
        <DohProvider, String>{
          DohProvider.cloudflare: 'https://cloudflare-dns.com/dns-query',
          DohProvider.google: 'https://dns.google/dns-query',
          DohProvider.adguard: 'https://dns.adguard-dns.com/dns-query',
          DohProvider.dnsWatch: 'https://resolver2.dns.watch/dns-query',
          DohProvider.quad9: 'https://dns.quad9.net/dns-query',
          DohProvider.dnsSb: 'https://doh.dns.sb/dns-query',
          DohProvider.canadianShield:
              'https://private.canadianshield.cira.ca/dns-query',
          DohProvider.custom: typed,
        },
      );
    });

    test('name a custom resolver by its host only', () {
      // Its address may hold an id of the user's, in any part of it.
      for (final String typed in <String>[
        'https://doh.example/personal-id',
        'https://doh.example/dns-query?user=personal-id',
        'https://personal-id@doh.example/dns-query',
        'https://doh.example/dns-query#personal-id',
      ]) {
        final String words =
            '${DohSettings(enabled: true, provider: DohProvider.custom, customUrl: typed)}';

        expect(words, contains('doh.example'));
        expect(words, isNot(contains('personal-id')));
      }
      // One that is no address has no host, and is not repeated either.
      for (final String typed in <String>[
        'personal-id',
        'https://[personal-id',
      ]) {
        expect(
          '${DohSettings(customUrl: typed)}',
          isNot(contains('personal-id')),
        );
      }
    });
  });

  group('the form of the questions', () {
    List<DohForm> forms() => [for (final q in endpoint.questions) q.form];

    setUp(() {
      endpoint
        ..blocked = false
        ..speaks = {DohForm.json};
    });

    test('is the endpoint\'s, not a name\'s', () async {
      for (final String host in <String>['a.test', 'b.test', 'c.test']) {
        await doh.resolve(host);
      }

      expect(forms(), [
        DohForm.standard,
        DohForm.json,
        DohForm.json,
        DohForm.json,
      ]);
    });

    test('is forgotten with the settings', () async {
      await doh.resolve('a.test');
      doh
        ..apply(viaEndpoint.copyWith(enabled: false))
        ..apply(viaEndpoint);

      await doh.resolve('b.test');

      expect(forms(), [
        DohForm.standard,
        DohForm.json,
        DohForm.standard,
        DohForm.json,
      ]);
    });
  });

  group('a name that can not be asked for', () {
    final String tooLong = '${'a' * 64}.example.test';

    test('has no address, and no question goes out', () async {
      endpoint.blocked = false;

      expect(await doh.resolve(tooLong), isNull);
      expect(await doh.resolve('b%c3%bc.example.test'), isNull);

      expect(endpoint.calls, 0);
    });

    test('counts neither as a failure nor as an answer', () async {
      for (int i = 0; i < DohResolver.kFailureThreshold - 1; i++) {
        await doh.resolve('h$i.example.test');
      }
      for (int i = 0; i < DohResolver.kFailureThreshold; i++) {
        await doh.resolve('b%c3%bc$i.example.test');
      }
      expect(doh.isDegraded, isFalse);

      await doh.resolve('last.example.test');

      expect(doh.isDegraded, isTrue);
    });

    test('does not use up the probe after a cooldown', () async {
      for (int i = 0; i < DohResolver.kFailureThreshold; i++) {
        await doh.resolve('h$i.example.test');
      }
      fakeClock.advance(DohResolver.kBreakerCooldown);
      endpoint
        ..blocked = false
        ..zone['back.example.test'] = '192.0.2.61';

      await doh.resolve(tooLong);

      expect(await doh.resolve('back.example.test'), '192.0.2.61');
    });
  });

  group('time', () {
    test('without a clock argument follows package:clock', () {
      // fakeAsync swaps package:clock for fake time, so a resolver that reads
      // clock.now() sees the negative entry expire; one that reads
      // DateTime.now() would not.
      fakeAsync((FakeAsync async) {
        final ScriptedAdapter adapter = ScriptedAdapter()
          ..enqueue(ScriptedAnswer.error(DioExceptionType.connectionError))
          ..enqueue(ScriptedAnswer.error(DioExceptionType.connectionError));
        final DohResolver resolver = over(adapter);
        void ask() => unawaited(resolver.resolve('t.example.test'));

        ask();
        async.elapse(Duration.zero);
        expect(adapter.calls, hasLength(1));

        async.elapse(
          DohResolver.kNegativeCacheTtl - const Duration(seconds: 1),
        );
        ask();
        async.elapse(Duration.zero);
        expect(adapter.calls, hasLength(1), reason: 'still remembered');

        async.elapse(const Duration(seconds: 2));
        ask();
        async.elapse(Duration.zero);
        expect(adapter.calls, hasLength(2), reason: 'remembered no longer');
      });
    });
  });

  group('status', () {
    test('statusChanges emits only when the status changes', () async {
      final DohResolver r = build(applied: false);
      final List<DohStatus> seen = <DohStatus>[];
      final StreamSubscription<DohStatus> sub = r.statusChanges.listen(
        seen.add,
      );
      addTearDown(sub.cancel);

      r.apply(const DohSettings()); // still off: nothing to say
      r.apply(viaEndpoint); // off -> active
      r.apply(viaEndpoint); // the same again: nothing to say
      for (int i = 0; i < DohResolver.kFailureThreshold; i++) {
        await r.resolve('h$i.example.test'); // the third trips the breaker
      }
      for (int i = 0; i < 5; i++) {
        await r.resolve('more$i.example.test'); // lookups do not announce
      }
      endpoint.blocked = false;
      endpoint.zone['back.example.test'] = '192.0.2.60';
      fakeClock.advance(
        DohResolver.kBreakerCooldown + const Duration(seconds: 1),
      );
      expect(await r.resolve('back.example.test'), '192.0.2.60');
      await r.resolve('back.example.test'); // a cached hit: nothing to say
      await pumpEventQueue();

      expect(seen, <DohStatus>[
        DohStatus.active,
        DohStatus.degraded,
        DohStatus.active,
      ]);
    });

    test('statusChanges also reports DoH being switched off, and clearing a '
        'tripped breaker', () async {
      final List<DohStatus> seen = <DohStatus>[];
      final StreamSubscription<DohStatus> sub = doh.statusChanges.listen(
        seen.add,
      );
      addTearDown(sub.cancel);

      for (int i = 0; i < DohResolver.kFailureThreshold; i++) {
        await doh.resolve('h$i.example.test');
      }
      doh.startOver(); // degraded -> active
      doh.startOver(); // already active: nothing to say
      doh.apply(const DohSettings()); // active -> off
      await pumpEventQueue();

      expect(seen, <DohStatus>[
        DohStatus.degraded,
        DohStatus.active,
        DohStatus.off,
      ]);
    });

    test('status is current as soon as apply returns', () {
      final DohResolver r = build(applied: false);
      expect(r.status, DohStatus.off);

      r.apply(viaEndpoint);

      expect(r.status, DohStatus.active);
    });

    test('statusChanges can be listened to more than once', () async {
      final List<DohStatus> first = <DohStatus>[];
      final List<DohStatus> second = <DohStatus>[];
      final DohResolver r = build(applied: false);
      final StreamSubscription<DohStatus> a = r.statusChanges.listen(first.add);
      final StreamSubscription<DohStatus> b = r.statusChanges.listen(
        second.add,
      );
      addTearDown(a.cancel);
      addTearDown(b.cancel);

      r.apply(viaEndpoint);
      await pumpEventQueue();

      expect(first, <DohStatus>[DohStatus.active]);
      expect(second, <DohStatus>[DohStatus.active]);
    });
  });

  group('ready', () {
    test('ready completes on the first apply', () async {
      final DohResolver r = build(applied: false);
      var done = false;
      unawaited(r.ready.then((_) => done = true));
      await pumpEventQueue();
      expect(done, isFalse);
      r.apply(const DohSettings());
      await pumpEventQueue();
      expect(done, isTrue);
    });

    test('a later apply does not disturb it', () async {
      final DohResolver r = build(applied: false);
      r.apply(const DohSettings());
      await r.ready;

      expect(() => r.apply(viaEndpoint), returnsNormally);
      await r.ready;
    });

    test('is already complete for a resolver that has been applied', () async {
      var done = false;
      unawaited(doh.ready.then((_) => done = true));
      await pumpEventQueue();
      expect(done, isTrue);
    });

    test('the settings are in place by the time it completes', () async {
      final DohResolver r = build(applied: false);
      DohSettings? seenWhenReady;
      unawaited(r.ready.then((_) => seenWhenReady = r.settings));

      r.apply(viaEndpoint);
      await pumpEventQueue();

      expect(seenWhenReady, viaEndpoint);
    });
  });

  group('the default transport', () {
    // 1H's Ruling 35 (d) and (f): dio gives its own client a 3 s idle timeout
    // when it is given none, and v2's DoH client had dio's.
    test('is what a resolver given none sends through: 5 s timeouts, over a '
        'client whose idle connections close after 3 s', () async {
      final resolver = DohResolver();
      addTearDown(resolver.close);
      final Dio transport = resolver.debugTransport;
      expect(transport.options.connectTimeout, const Duration(seconds: 5));
      expect(transport.options.receiveTimeout, const Duration(seconds: 5));
      final DohAdapter adapter = transport.httpClientAdapter as DohAdapter;
      final HttpClient client = adapter.overHttp1.createHttpClient!();
      addTearDown(() => client.close(force: true));
      expect(client.idleTimeout, const Duration(seconds: 3));
    });

    test('lets go of a connection that comes after its connect timeout, '
        'unsent', () async {
      // A loopback server that notes what a connection brought by the time it
      // ended.
      final ServerSocket server = await ServerSocket.bind(
        InternetAddress.loopbackIPv4,
        0,
      );
      addTearDown(server.close);
      final Completer<List<int>> ended = Completer<List<int>>();
      server.listen((Socket socket) {
        final List<int> received = <int>[];
        void end() {
          if (!ended.isCompleted) ended.complete(received);
          socket.destroy();
        }

        socket.listen(
          received.addAll,
          onDone: end,
          onError: (Object _) => end(),
        );
      });

      final Dio transport = dohTransport();
      addTearDown(() => transport.close(force: true));
      expect(transport.options.connectTimeout, const Duration(seconds: 5));
      expect(transport.options.receiveTimeout, const Duration(seconds: 5));

      // The connection is made at once but reaches the pool only when the test
      // hands it over, after dio has given up on the request.
      final Completer<void> handOver = Completer<void>();
      final IOHttpClientAdapter adapter =
          (transport.httpClientAdapter as DohAdapter).overHttp1;
      // What the adapter makes when it is given no client of its own.
      final HttpClient Function() create =
          adapter.createHttpClient ?? HttpClient.new;
      adapter.createHttpClient = () => create()
        ..findProxy = ((_) => 'DIRECT')
        ..connectionFactory =
            (Uri uri, String? proxyHost, int? proxyPort) async {
              final Socket socket = await Socket.connect(
                InternetAddress.loopbackIPv4,
                server.port,
              );
              await handOver.future;
              return ConnectionTask.fromSocket(
                Future<Socket>.value(socket),
                socket.destroy,
              );
            };
      transport.options.connectTimeout = const Duration(milliseconds: 100);

      await expectLater(
        transport.get<dynamic>('http://doh.test:${server.port}/dns-query'),
        throwsA(
          isA<DioException>()
              .having(
                (DioException e) => e.type,
                'type',
                DioExceptionType.connectionTimeout,
              )
              .having(
                (DioException e) => e.error,
                'error',
                isA<SocketException>(),
              ),
        ),
      );

      handOver.complete();

      expect(
        await ended.future,
        isEmpty,
        reason: 'the connection came late, and was closed with nothing sent',
      );
    });
  });

  group('the active endpoint', () {
    // The real services named here are never asked.
    setUp(() => doh = over(ScriptedAdapter()));

    // A player engine that looks hosts up by itself is given this with each
    // stream it opens.
    test('is the https address in use while DoH is on', () {
      doh.apply(_viaAdapter);
      expect(doh.activeEndpoint, Uri.parse('https://doh.test/dns-query'));

      doh.apply(const DohSettings(provider: DohProvider.google));
      expect(doh.activeEndpoint, isNull, reason: 'off');

      doh.apply(const DohSettings(enabled: true, provider: DohProvider.google));
      expect(doh.activeEndpoint, Uri.parse('https://dns.google/dns-query'));

      doh.apply(
        const DohSettings(
          enabled: true,
          provider: DohProvider.custom,
          customUrl: 'http://plain.test/dns-query',
        ),
      );
      expect(doh.activeEndpoint, isNull, reason: 'not https');

      doh.apply(const DohSettings(enabled: true, provider: DohProvider.custom));
      expect(doh.activeEndpoint, isNull, reason: 'no custom address');
    });

    test(
      'settingsChanges reports each change of settings, and only then',
      () async {
        final List<DohSettings> seen = <DohSettings>[];
        final StreamSubscription<DohSettings> sub = doh.settingsChanges.listen(
          seen.add,
        );
        addTearDown(sub.cancel);
        const DohSettings google = DohSettings(
          enabled: true,
          provider: DohProvider.google,
        );

        doh.apply(_viaAdapter); // the same again: nothing to say
        doh.apply(google); // another endpoint, DoH still on
        doh.apply(const DohSettings()); // off
        await pumpEventQueue();

        expect(seen, <DohSettings>[google, const DohSettings()]);
      },
    );
  });

  group('a change of settings while questions are on their way', () {
    late TestDohServer other;
    late DohSettings viaOther;

    setUp(() async {
      other = await TestDohServer.start(
        zone: {'name.example.test': '192.0.2.2'},
      );
      addTearDown(other.close);
      viaOther = viaEndpoint.copyWith(customUrl: '${other.endpoint}');
    });

    /// Has [server] hold every question for good, and tells when one came.
    Future<void> hold(TestDohServer server) {
      final Completer<void> arrived = Completer<void>();
      server.reply = (_) {
        if (!arrived.isCompleted) arrived.complete();
        return DohReply.hold(Completer<DohReply>().future);
      };
      return arrived.future;
    }

    test('ends them at once: whoever waits has no address', () {
      fakeAsync((FakeAsync async) {
        final ScriptedAdapter adapter = ScriptedAdapter()..enqueue(_silence());
        final DohResolver resolver = over(adapter);
        final List<String?> answers = <String?>[];
        unawaited(resolver.resolve('name.example.test').then(answers.add));
        async.elapse(const Duration(seconds: 1));
        expect(adapter.calls, hasLength(1));

        resolver.apply(viaOther);
        async.elapse(Duration.zero);

        expect(answers, <String?>[null]);
        expect(adapter.cancels, 1);
      });
    });

    test('nobody who asks after it joins them', () async {
      final Future<void> arrived = hold(endpoint);
      final Future<String?> old = doh.resolve('name.example.test');
      await arrived;

      doh.apply(viaOther);

      expect(await doh.resolve('name.example.test'), '192.0.2.2');
      expect(await old, isNull);
      // The old question has left nothing behind for the name.
      expect(await doh.resolve('name.example.test'), '192.0.2.2');
      expect(other.calls, 1);
    });

    test('they no longer count against the endpoint', () async {
      final Future<void> arrived = hold(endpoint);
      final Future<String?> old = doh.resolve('name.example.test');
      await arrived;

      doh.apply(viaOther);
      other.blocked = true;
      for (int i = 0; i < DohResolver.kFailureThreshold - 1; i++) {
        await doh.resolve('h$i.example.test');
      }
      await old;

      expect(doh.isDegraded, isFalse);
    });

    test('an answer in JSON says nothing of the new endpoint', () async {
      // It is on its way back when the settings change.
      final Completer<DohReply> gate = Completer<DohReply>();
      final Completer<void> arrived = Completer<void>();
      endpoint
        ..speaks = {DohForm.json}
        ..reply = (DohQuestion question) {
          if (question.form == DohForm.standard) return null;
          arrived.complete();
          return DohReply.hold(gate.future);
        };
      final Future<String?> old = doh.resolve('name.example.test');
      await arrived.future;

      doh.apply(viaOther);
      gate.complete(
        const DohReply.dns(records: <DnsRecord>[DnsRecord.a('192.0.2.1')]),
      );

      expect(await old, isNull);
      expect(await doh.resolve('name.example.test'), '192.0.2.2');
      expect(other.questions.single.form, DohForm.standard);
    });

    test('they leave the probe after a cooldown alone', () async {
      final List<Future<String?>> probes = <Future<String?>>[];
      Future<void> tripThenProbe(TestDohServer server) async {
        server.blocked = true;
        for (int i = 0; i < DohResolver.kFailureThreshold; i++) {
          await doh.resolve('h$i.example.test');
        }
        fakeClock.advance(DohResolver.kBreakerCooldown);
        final Future<void> arrived = hold(server);
        probes.add(doh.resolve('probe.example.test'));
        await arrived;
      }

      await tripThenProbe(endpoint);
      doh.apply(viaOther);
      await tripThenProbe(other);
      // The probe of the old endpoint ends while the new one's is out.
      expect(await probes.first, isNull);
      final int calls = other.calls;

      expect(await doh.resolve('next.example.test'), isNull);

      expect(other.calls, calls, reason: 'one probe at a time');
    });
  });

  group('check', () {
    late List<String> systemAsked;

    /// What the system's DNS says to a name.
    late Future<List<InternetAddress>> Function() systemSays;

    final List<InternetAddress> known = <InternetAddress>[
      InternetAddress('192.0.2.99'),
    ];
    Future<List<InternetAddress>> offline() =>
        Future<List<InternetAddress>>.error(
          const SocketException('Failed host lookup'),
        );

    setUp(() {
      systemAsked = <String>[];
      systemSays = () async => known;
      doh = DohResolver(
        clock: fakeClock.call,
        systemLookup: (String host) {
          systemAsked.add(host);
          return systemSays();
        },
      )..apply(viaEndpoint);
      addTearDown(doh.close);
      endpoint.zone['example.com'] = '192.0.2.10';
    });

    Future<void> trip() async {
      endpoint.blocked = true;
      for (int i = 0; i < DohResolver.kFailureThreshold; i++) {
        await doh.resolve('h$i.example.test');
      }
      expect(doh.status, DohStatus.degraded);
    }

    test('does nothing while DoH is off', () async {
      doh.apply(viaEndpoint.copyWith(enabled: false));

      await doh.check();

      expect(endpoint.calls, 0);
      expect(systemAsked, isEmpty);
      expect(doh.status, DohStatus.off);
    });

    test('asks for example.com, whatever the cache has', () async {
      endpoint.blocked = false;
      await doh.resolve('example.com');

      await doh.check();

      expect(
        [for (final q in endpoint.questions) q.name],
        ['example.com', 'example.com'],
      );
      expect(systemAsked, isEmpty, reason: 'the endpoint has answered');
      expect(doh.status, DohStatus.active);
    });

    test('is nobody\'s lookup: its answer is not kept', () async {
      endpoint.blocked = false;
      await doh.check();

      await doh.resolve('example.com');

      expect(endpoint.calls, 2);
    });

    test('asks though the breaker is open, and closes it on an '
        'address', () async {
      await trip();
      endpoint.blocked = false;

      await doh.check();

      expect(doh.status, DohStatus.active);
      expect(doh.pausedUntil, isNull);
      endpoint.zone['next.example.test'] = '192.0.2.11';
      expect(await doh.resolve('next.example.test'), '192.0.2.11');
    });

    for (final (String what, DohReply reply, bool hasAnswered)
        in <(String, DohReply, bool)>[
          (
            'no answer, if the system\'s DNS knows the name',
            const DohReply.hangUp(),
            false,
          ),
          ('a refusal', const DohReply.http(403), true),
          ('no such name', const DohReply.dns(code: 3), true),
          ('a server failure', const DohReply.dns(code: 2), true),
          ('a page', const DohReply.http(200), true),
        ]) {
      test('opens the breaker at once on $what', () async {
        endpoint.reply = (_) => reply;
        // Whoever has had an answer is online, whatever the system says.
        if (hasAnswered) systemSays = offline;

        await doh.check();

        expect(systemAsked, hasAnswered ? isEmpty : <String>['example.com']);
        expect(doh.status, DohStatus.degraded);
        expect(doh.isKnownBroken, isTrue);
        expect(
          doh.pausedUntil,
          fakeClock.now.add(DohResolver.kBreakerCooldown),
          reason: 'as after the third failure',
        );
        final int calls = endpoint.calls;
        await doh.resolve('next.example.test');
        expect(endpoint.calls, calls);

        fakeClock.advance(DohResolver.kBreakerCooldown);
        await doh.resolve('next.example.test');
        expect(endpoint.calls, greaterThan(calls), reason: 'the probe');
      });
    }

    test('changes nothing while the device is offline', () async {
      systemSays = offline;

      await doh.check();
      expect(systemAsked, <String>['example.com']);
      expect(doh.status, DohStatus.active);

      // Nor does it once the breaker is open.
      await trip();
      final DateTime? pause = doh.pausedUntil;
      fakeClock.advance(DohResolver.kBreakerCooldown * 2);
      await doh.check();
      expect(doh.status, DohStatus.degraded);
      expect(doh.pausedUntil, pause);
      expect(doh.isKnownBroken, isFalse);
    });

    test(
      'finds the endpoint at fault during a pause too, until an answer comes '
      'or the network goes',
      () async {
        await trip();
        expect(doh.isKnownBroken, isFalse, reason: 'nobody has looked');

        await doh.check();
        expect(doh.isKnownBroken, isTrue);

        systemSays = offline;
        await doh.check();
        expect(doh.isKnownBroken, isFalse);

        systemSays = () async => known;
        await doh.check();
        expect(doh.isKnownBroken, isTrue);
        endpoint.blocked = false;
        endpoint.zone['back.example.test'] = '192.0.2.13';
        fakeClock.advance(DohResolver.kBreakerCooldown);
        expect(await doh.resolve('back.example.test'), '192.0.2.13');
        expect(doh.isKnownBroken, isFalse);
      },
    );

    test('takes no address from the system\'s DNS for offline too', () async {
      systemSays = () async => <InternetAddress>[];

      await doh.check();

      expect(doh.status, DohStatus.active);
    });

    test('does not count a failure while offline', () async {
      systemSays = offline;
      for (int i = 0; i < DohResolver.kFailureThreshold - 1; i++) {
        await doh.resolve('h$i.example.test');
      }

      await doh.check();
      expect(doh.status, DohStatus.active);

      await doh.resolve('third.example.test');
      expect(doh.status, DohStatus.degraded);
    });

    test('waits for the system\'s DNS no longer than for the endpoint', () {
      fakeAsync((FakeAsync async) {
        final ScriptedAdapter adapter = ScriptedAdapter()
          ..enqueue(ScriptedAnswer.error(DioExceptionType.connectionError));
        final DohResolver resolver = DohResolver(
          transport: Dio()..httpClientAdapter = adapter,
          systemLookup: (_) => Completer<List<InternetAddress>>().future,
        )..apply(_viaAdapter);
        addTearDown(resolver.close);
        var done = false;
        unawaited(resolver.check().then((_) => done = true));

        async.elapse(
          DohResolver.kResolveTimeout - const Duration(milliseconds: 1),
        );
        expect(done, isFalse);
        async.elapse(const Duration(milliseconds: 1));

        expect(done, isTrue);
        expect(resolver.status, DohStatus.active, reason: 'offline');
      });
    });

    test('is asked once for two calls at a time', () async {
      endpoint.reply = (_) => const DohReply.http(503);

      await Future.wait(<Future<void>>[doh.check(), doh.check()]);
      expect(endpoint.calls, 1);
      expect(systemAsked, hasLength(1));

      await doh.check();
      expect(endpoint.calls, 2, reason: 'the first one is over');
    });

    test('leaves the pause of an open breaker as it is, and makes the next one '
        'longer', () async {
      await trip();
      final DateTime? pause = doh.pausedUntil;

      fakeClock.advance(DohResolver.kBreakerCooldown ~/ 2);
      await doh.check();
      expect(doh.pausedUntil, pause);

      fakeClock.advance(DohResolver.kBreakerCooldown);
      await doh.check();
      expect(
        doh.pausedUntil,
        fakeClock.now.add(DohResolver.kBreakerCooldown * 2),
      );
    });

    for (final bool checkFirst in <bool>[true, false]) {
      test('and the probe make the next pause longer once if both fail, the '
          '${checkFirst ? 'check' : 'probe'} first', () async {
        await trip();
        fakeClock.advance(DohResolver.kBreakerCooldown);
        final Completer<DohReply> checkGate = Completer<DohReply>();
        final Future<void> checkArrived = holdNext(checkGate);
        final Future<void> check = doh.check();
        await checkArrived;
        final Completer<DohReply> probeGate = Completer<DohReply>();
        final Future<void> probeArrived = holdNext(probeGate);
        final Future<String?> probe = doh.resolve('probe.example.test');
        await probeArrived;

        final List<(Completer<DohReply>, Future<void>)> both =
            <(Completer<DohReply>, Future<void>)>[
              (checkGate, check),
              (probeGate, probe),
            ];
        for (final (Completer<DohReply> gate, Future<void> end)
            in checkFirst ? both : both.reversed) {
          gate.complete(const DohReply.hangUp());
          await end;
        }

        expect(
          doh.pausedUntil,
          fakeClock.now.add(DohResolver.kBreakerCooldown * 2),
        );
      });
    }

    test('that fails after a lookup has closed the breaker leaves it '
        'closed', () async {
      await trip();
      fakeClock.advance(DohResolver.kBreakerCooldown);
      final Completer<DohReply> gate = Completer<DohReply>();
      final Future<void> arrived = holdNext(gate);
      final Future<void> check = doh.check();
      await arrived;
      endpoint.zone['back.example.test'] = '192.0.2.13';
      expect(await doh.resolve('back.example.test'), '192.0.2.13');
      expect(doh.status, DohStatus.active);

      gate.complete(const DohReply.http(503));
      await check;

      expect(doh.status, DohStatus.active);
      expect(doh.isKnownBroken, isFalse);
    });

    test('and a lookup of the same name are two questions', () async {
      final Completer<DohReply> gate = Completer<DohReply>();
      final Future<void> arrived = holdNext(gate);
      final Future<String?> address = doh.resolve('example.com');
      await arrived;

      await doh.check();
      expect(endpoint.calls, 2);
      expect(doh.status, DohStatus.active);

      gate.complete(
        const DohReply.dns(records: <DnsRecord>[DnsRecord.a('192.0.2.12')]),
      );
      expect(await address, '192.0.2.12');
    });

    test('says nothing of an endpoint chosen while it runs', () async {
      final TestDohServer other = await TestDohServer.start();
      addTearDown(other.close);
      final Future<void> arrived = holdNext(Completer<DohReply>());
      final Future<void> old = doh.check();
      await arrived;

      doh.apply(viaEndpoint.copyWith(customUrl: '${other.endpoint}'));
      // Not the old one's: this one asks the new endpoint, which has no
      // address for the name.
      final Future<void> check = doh.check();
      await old;
      expect(systemAsked, isEmpty, reason: 'the old one is over at once');
      expect(doh.status, DohStatus.active);

      await check;
      expect(other.calls, 1);
      expect(doh.status, DohStatus.degraded);
    });

    test('nor when the system\'s DNS is still to answer', () async {
      final Completer<void> systemIsAsked = Completer<void>();
      final Completer<List<InternetAddress>> system =
          Completer<List<InternetAddress>>();
      systemSays = () {
        systemIsAsked.complete();
        return system.future;
      };
      final Future<void> old = doh.check();
      await systemIsAsked.future;

      doh
        ..apply(viaEndpoint.copyWith(enabled: false))
        ..apply(viaEndpoint);
      system.complete(known);
      await old;

      expect(doh.status, DohStatus.active);
    });

    test('ends quietly when the resolver is closed', () async {
      final Future<void> arrived = holdNext(Completer<DohReply>());
      final Future<void> check = doh.check();
      await arrived;

      await doh.close();
      await check;
      await doh.check();

      expect(systemAsked, isEmpty);
      expect(endpoint.calls, 1);
    });
  });

  test('pausedUntil is when the breaker asks again', () async {
    expect(doh.pausedUntil, isNull);

    for (int i = 0; i < DohResolver.kFailureThreshold; i++) {
      await doh.resolve('h$i.example.test');
    }
    expect(doh.pausedUntil, fakeClock.now.add(DohResolver.kBreakerCooldown));

    doh.startOver();
    expect(doh.pausedUntil, isNull);
  });

  group('forgetAddress', () {
    setUp(() {
      endpoint
        ..blocked = false
        ..zone['moved.example.test'] = '192.0.2.20';
    });

    test('leaves the name without one for as long as a failed '
        'lookup', () async {
      await doh.resolve('moved.example.test');

      doh.forgetAddress('moved.example.test', '192.0.2.20');

      expect(await doh.resolve('moved.example.test'), isNull);
      fakeClock.advance(
        DohResolver.kNegativeCacheTtl - const Duration(seconds: 1),
      );
      expect(await doh.resolve('moved.example.test'), isNull);
      expect(endpoint.calls, 1);

      fakeClock.advance(const Duration(seconds: 1));
      expect(await doh.resolve('moved.example.test'), '192.0.2.20');
      expect(endpoint.calls, 2);
    });

    test('is nothing the endpoint has done wrong', () async {
      for (int i = 0; i < DohResolver.kFailureThreshold; i++) {
        endpoint.zone['h$i.example.test'] = '192.0.2.21';
        await doh.resolve('h$i.example.test');
        doh.forgetAddress('h$i.example.test', '192.0.2.21');
      }

      expect(doh.isDegraded, isFalse);
    });

    test('works for an address that has outlived its time meanwhile', () async {
      // A connection that takes 5 seconds to fail can take longer than that.
      endpoint.reply = (_) => const DohReply.dns(
        records: <DnsRecord>[DnsRecord.a('192.0.2.20', ttl: 1)],
      );
      await doh.resolve('moved.example.test');
      fakeClock.advance(const Duration(seconds: 5));

      doh.forgetAddress('moved.example.test', '192.0.2.20');

      expect(await doh.resolve('moved.example.test'), isNull);
      expect(endpoint.calls, 1);
    });

    test('leaves an address alone that is another one by now', () async {
      await doh.resolve('moved.example.test');

      doh
        ..forgetAddress('moved.example.test', '192.0.2.19')
        ..forgetAddress('new.example.test', '192.0.2.20');

      expect(await doh.resolve('moved.example.test'), '192.0.2.20');
      endpoint.zone['new.example.test'] = '192.0.2.22';
      expect(await doh.resolve('new.example.test'), '192.0.2.22');
    });
  });

  group('close', () {
    test('ends settingsChanges', () async {
      final Completer<void> ended = Completer<void>();
      doh.settingsChanges.listen((_) {}, onDone: ended.complete);

      await doh.close();

      await ended.future;
    });

    test('ends statusChanges and closes the transport', () async {
      final Completer<void> ended = Completer<void>();
      doh.statusChanges.listen((_) {}, onDone: ended.complete);

      await doh.close();

      await ended.future;
      await expectLater(
        doh.debugTransport.get<void>(viaEndpoint.customUrl),
        throwsA(isA<DioException>()),
      );
      expect(endpoint.calls, 0);
    });

    test('is harmless to repeat', () async {
      await doh.close();
      await doh.close();
    });

    test('lets go of anything waiting for ready', () async {
      final DohResolver r = build(applied: false);
      var released = false;
      unawaited(r.ready.then((_) => released = true));

      await r.close();
      await pumpEventQueue();

      expect(released, isTrue);
    });

    test(
      'leaves a closed resolver resolving nothing and ignoring settings',
      () async {
        endpoint.blocked = false;
        endpoint.zone['x.example.test'] = '192.0.2.70';
        await doh.close();

        expect(await doh.resolve('x.example.test'), isNull);
        expect(endpoint.calls, 0);
        expect(() => doh.apply(const DohSettings()), returnsNormally);
        expect(doh.settings, viaEndpoint);
        expect(doh.startOver, returnsNormally);
        for (int i = 0; i < DohResolver.kFailureThreshold; i++) {
          await doh.resolve('late$i.example.test');
        }
        expect(
          doh.isDegraded,
          isFalse,
          reason: 'a closed resolver counts nothing',
        );
      },
    );

    test('lets lookups still on the wire end quietly', () {
      // Three lookups are in flight when the resolver closes. When they end
      // the third failure trips the breaker, which would announce a status on
      // the closed stream.
      fakeAsync((FakeAsync async) {
        final ScriptedAdapter adapter = ScriptedAdapter()
          ..enqueue(_silence())
          ..enqueue(_silence())
          ..enqueue(_silence());
        doh = over(adapter);
        final List<String?> answers = <String?>[];
        final List<Object> errors = <Object>[];
        for (int i = 0; i < DohResolver.kFailureThreshold; i++) {
          doh
              .resolve('wire$i.example.test')
              .then(answers.add, onError: errors.add);
        }
        async.elapse(const Duration(seconds: 1));
        unawaited(doh.close());

        async.elapse(const Duration(seconds: 10));

        expect(errors, isEmpty);
        expect(answers, <String?>[null, null, null]);
      });
    });
  });
}
