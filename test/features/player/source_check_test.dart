import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:clock/clock.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_net/sky_net.dart' show kDefaultBrowserUserAgent;
import 'package:skystream/core/network/clearance/clearance.dart';
import 'package:skystream/core/network/clearance/clearance_solver.dart';
import 'package:skystream/core/network/clearance/clearance_store.dart';
import 'package:skystream/core/network/clearance/site_keys.dart';
import 'package:skystream/features/player/data/known_servers.dart';
import 'package:skystream/features/player/data/proxy/server_habit.dart';
import 'package:skystream/features/player/domain/source_check.dart';
import 'package:skystream/features/player/domain/stream_resolver.dart';

import '../../app/support/test_preferences.dart' show testPreferences;

StreamResult _film([String name = 'film.mp4']) => StreamResult(
  url: 'https://cdn.test/$name',
  source: 'Test',
  headers: const {'Referer': 'https://site.test/'},
);

/// Runs [checkSource] for [stream] against [handler], counting the requests by
/// method.
Future<(CheckResult, Map<String, int>, List<http.BaseRequest>)> _check(
  Future<http.StreamedResponse> Function(http.BaseRequest request) handler, {
  StreamResult? stream,
  bool headAfterError = false,
  KnownServers? known,
  Duration timeout = kCheckTimeout,
}) async {
  final counts = <String, int>{};
  final seen = <http.BaseRequest>[];
  final result = await http.runWithClient(
    () => checkSource(
      stream ?? _film(),
      headAfterError: headAfterError,
      known: known,
      timeout: timeout,
    ),
    () => MockClient.streaming((request, _) {
      counts[request.method] = (counts[request.method] ?? 0) + 1;
      seen.add(request);
      return handler(request);
    }),
  );
  return (result, counts, seen);
}

Future<http.StreamedResponse> _answer(
  int status, {
  Map<String, String> headers = const {},
  List<int> body = const [],
}) async => http.StreamedResponse(
  Stream<List<int>>.value(body),
  status,
  headers: headers,
);

void main() {
  group('a status, classed', () {
    test('below 400, and 416, answer', () {
      for (final status in [200, 204, 206, 302, 304, 416]) {
        expect(
          checkClassOfStatus(status),
          CheckClass.answers,
          reason: '$status',
        );
      }
    });

    test('401, 403, 404, 410 and any other 4xx are gone', () {
      for (final status in [400, 401, 403, 404, 405, 410, 451]) {
        expect(checkClassOfStatus(status), CheckClass.gone, reason: '$status');
      }
    });

    test('408, 425, 429 and 5xx are busy', () {
      for (final status in [408, 425, 429, 500, 502, 503, 504, 599]) {
        expect(checkClassOfStatus(status), CheckClass.busy, reason: '$status');
      }
    });
  });

  group('a network error, by kind', () {
    test('a failed host lookup is dns', () {
      expect(
        networkFaultOf(const SocketException("Failed host lookup: 'cdn.test'")),
        NetworkFault.dns,
      );
    });

    test(
      'a refused connection is refused, whichever platform errno it has',
      () {
        for (final code in [61, 111, 10061]) {
          expect(
            networkFaultOf(
              SocketException(
                'Connection refused',
                osError: OSError('Connection refused', code),
              ),
            ),
            NetworkFault.refused,
            reason: '$code',
          );
        }
      },
    );

    test('a reset, and a connection closed before the headers, are reset', () {
      for (final code in [54, 104, 10054]) {
        expect(
          networkFaultOf(
            SocketException('Connection reset', osError: OSError('', code)),
          ),
          NetworkFault.reset,
          reason: '$code',
        );
      }
      expect(
        networkFaultOf(
          http.ClientException(
            'Connection closed before full header was received',
          ),
        ),
        NetworkFault.reset,
      );
    });

    test('an unreachable network or host is unreachable', () {
      for (final code in [51, 65, 101, 113, 10051, 10065]) {
        expect(
          networkFaultOf(SocketException('', osError: OSError('', code))),
          NetworkFault.unreachable,
          reason: '$code',
        );
      }
    });

    test('a timeout is timeout', () {
      expect(networkFaultOf(TimeoutException('3 s')), NetworkFault.timeout);
      for (final code in [60, 110, 10060]) {
        expect(
          networkFaultOf(SocketException('', osError: OSError('', code))),
          NetworkFault.timeout,
          reason: '$code',
        );
      }
    });

    test('a TLS failure is tls', () {
      expect(networkFaultOf(const HandshakeException('bad')), NetworkFault.tls);
      expect(networkFaultOf(const TlsException('bad')), NetworkFault.tls);
      expect(
        networkFaultOf(
          const HandshakeException(
            'Connection terminated during handshake',
            OSError('Connection reset by peer', 104),
          ),
        ),
        NetworkFault.tls,
      );
    });

    test('a certificate nobody can trust is certificate', () {
      for (final why in [
        'self signed certificate',
        'certificate has expired',
      ]) {
        expect(
          networkFaultOf(
            HandshakeException(
              'Handshake error in client',
              OSError('\n\tCERTIFICATE_VERIFY_FAILED: $why(handshake.cc:295)'),
            ),
          ),
          NetworkFault.certificate,
        );
      }
    });

    test('anything else is other', () {
      expect(networkFaultOf(StateError('?')), NetworkFault.other);
      expect(networkFaultOf(const SocketException('?')), NetworkFault.other);
    });
  });

  group('Retry-After', () {
    final now = DateTime.utc(2026, 10, 15, 12);

    test('is read in seconds', () {
      expect(retryAfterOf('4', now: now), const Duration(seconds: 4));
      expect(retryAfterOf(' 120 ', now: now), const Duration(minutes: 2));
    });

    test('is read as an HTTP date against now', () {
      expect(
        retryAfterOf('Thu, 15 Oct 2026 12:00:09 GMT', now: now),
        const Duration(seconds: 9),
      );
    });

    test('is a day at the most, however much a server writes', () {
      for (final much in [
        '86401',
        '9000000000000',
        '9223372036854775807',
        'Fri, 31 Dec 9999 23:59:59 GMT',
      ]) {
        expect(
          retryAfterOf(much, now: now),
          const Duration(days: 1),
          reason: much,
        );
      }
    });

    test(
      'a date in the past, zero, or a value that cannot be read is none',
      () {
        expect(retryAfterOf('Thu, 15 Oct 2026 11:59:00 GMT', now: now), isNull);
        expect(retryAfterOf('0', now: now), isNull);
        expect(retryAfterOf('soon', now: now), isNull);
        expect(retryAfterOf('', now: now), isNull);
        expect(retryAfterOf(null, now: now), isNull);
      },
    );
  });

  group('the check', () {
    test('sends the source headers and a 1 KB range', () async {
      final (result, counts, seen) = await _check((_) => _answer(206));

      expect(result.kind, CheckClass.answers);
      expect(result.status, 206);
      expect(counts, {'GET': 1});
      expect(seen.single.headers['Range'], 'bytes=0-1023');
      expect(seen.single.headers['Referer'], 'https://site.test/');
      expect(seen.single.headers['User-Agent'], isNotEmpty);
    });

    test('a 200 or a redirect answers', () async {
      for (final status in [200, 302]) {
        final (result, _, _) = await _check((_) => _answer(status));
        expect(result.kind, CheckClass.answers, reason: '$status');
      }
    });

    test(
      'a redirect is followed with the source headers on every hop',
      () async {
        // dart:io's own redirects put its Dart agent on the next hop (review
        // I9): every hop carries the agent and Referer the first did.
        final (result, _, seen) = await _check(
          (request) => request.url.host == 'cdn.test'
              ? _answer(
                  302,
                  headers: const {'location': 'https://edge.test/film.mp4'},
                )
              : _answer(206),
        );

        expect(result.kind, CheckClass.answers);
        expect(result.status, 206);
        expect(seen.map((request) => request.url.toString()), [
          'https://cdn.test/film.mp4',
          'https://edge.test/film.mp4',
        ]);
        final agent = seen.first.headers['User-Agent'];
        expect(agent, isNot(startsWith('Dart')));
        expect(seen.last.headers['User-Agent'], agent);
        expect(seen.last.headers['Referer'], 'https://site.test/');
        expect(seen.last.headers['Range'], 'bytes=0-1023');
      },
    );

    test(
      'what signs in to the asked server goes to no other, nor back again',
      () async {
        const hops = {
          'https://cdn.test/film.mp4': '/signed/film.mp4',
          'https://cdn.test/signed/film.mp4': 'https://edge.test/film.mp4',
          'https://edge.test/film.mp4': 'https://cdn.test/last.mp4',
        };
        final (result, _, seen) = await _check(
          stream: _film().copyWith(
            headers: const {
              'authorization': 'Basic made-up',
              'Cookie': 'a=1',
              'Host': 'cdn.test',
            },
          ),
          (request) => switch (hops['${request.url}']) {
            final to? => _answer(302, headers: {'location': to}),
            null => _answer(206),
          },
        );

        expect(result.kind, CheckClass.answers);
        expect(
          [
            for (final request in seen)
              request.headers.containsKey('authorization'),
          ],
          [true, true, false, false],
        );
        expect(
          [for (final request in seen) request.headers.containsKey('Host')],
          [true, true, false, false],
        );
        expect(seen.map((request) => request.headers['Cookie']).toSet(), {
          'a=1',
        });
      },
    );

    test('the address is asked for as the site wrote it', () async {
      // Dart's own Uri makes `%2F` of the first and `~` of the second, and a
      // server that signs the text refuses that.
      const signed = 'https://cdn.test/f.mp4?acl=%2f*%7ehmac=1';
      const moved = 'https://edge.test/f.mp4?acl=%2f*%7ehmac=2';
      final (_, _, seen) = await _check(
        stream: _film().copyWith(url: signed),
        (request) => request.url.host == 'cdn.test'
            ? _answer(302, headers: const {'location': moved})
            : _answer(206),
      );
      expect(seen.map((request) => '${request.url}'), [signed, moved]);
    });

    test(
      "a site check's cookie for https alone stays off plain http",
      () async {
        final keys = SiteKeys.parse('test');
        final store = ClearanceStore();
        Clearance.instance.debugUse(
          store: store,
          siteKeys: keys,
          solver: ClearanceSolver(store: store, siteKeys: keys),
        );
        addTearDown(store.clear);
        store.recordSolve(
          'cdn.test',
          cookies: const [
            StoredCookie(
              name: 'cf_clearance',
              value: 'good',
              domain: '.cdn.test',
              secure: true,
            ),
          ],
          agent: 'Engine/1.0',
          url: 'https://cdn.test/',
        );
        const next = {
          'https://cdn.test/film.mp4': 'https://cdn.test/2',
          'https://cdn.test/2': 'http://cdn.test/3',
          'http://cdn.test/3': 'https://edge.test/4',
          'https://edge.test/4': 'https://cdn.test/5',
        };
        final (_, _, seen) = await _check(
          (request) => switch (next['${request.url}']) {
            final to? => _answer(302, headers: {'location': to}),
            null => _answer(206),
          },
          stream: const StreamResult(
            url: 'https://cdn.test/film.mp4',
            source: 'Test',
            headers: {'authorization': 'Bearer x', 'Cookie': 'sid=1'},
          ),
        );
        expect(
          [
            for (final http.BaseRequest(:url, :headers) in seen)
              (url.path, headers['authorization'], headers['Cookie']),
          ],
          const [
            ('/film.mp4', 'Bearer x', 'sid=1; cf_clearance=good'),
            ('/2', 'Bearer x', 'sid=1; cf_clearance=good'),
            ('/3', null, 'sid=1'),
            ('/4', null, 'sid=1; cf_clearance=good'),
            ('/5', null, 'sid=1; cf_clearance=good'),
          ],
        );
      },
    );

    test('a 416 answers: an empty file', () async {
      final (result, _, _) = await _check((_) => _answer(416));

      expect(result.kind, CheckClass.answers);
      expect(result.outcome, ProbeOutcome.healthy);
    });

    test('401, 403, 404 and 410 are gone, with no HEAD', () async {
      for (final status in [401, 403, 404, 410]) {
        final (result, counts, _) = await _check((_) => _answer(status));
        expect(result.kind, CheckClass.gone, reason: '$status');
        expect(result.status, status);
        // Nobody can be sure of the other two: some servers refuse such a
        // request, and play the film.
        expect(
          result.outcome,
          status == 404 || status == 410
              ? ProbeOutcome.gone
              : ProbeOutcome.unhealthy,
        );
        expect(counts, {'GET': 1}, reason: '$status');
      }
    });

    // Android's player sends each request through it, and a check can't.
    test("a refusal says nothing against a link with an extension's "
        'interceptor', () async {
      final link = _film().copyWith(interceptorHandle: 'cs3:1');
      for (final status in [401, 403, 410]) {
        final (result, counts, _) = await _check(
          (_) => _answer(status),
          stream: link,
          headAfterError: true,
        );
        expect(result.kind, CheckClass.answers, reason: '$status');
        expect(result.outcome, ProbeOutcome.healthy, reason: '$status');
        expect(result.status, status);
        expect(counts, {'GET': 1}, reason: '$status');
      }
      // A 404 counts, but it isn't told as a link that is dead.
      final (result, _, _) = await _check((_) => _answer(404), stream: link);
      expect(result.outcome, ProbeOutcome.unhealthy);
      for (final (status, kind) in [
        (404, CheckClass.gone),
        (503, CheckClass.busy),
      ]) {
        final (result, _, _) = await _check(
          (_) => _answer(status),
          stream: link,
        );
        expect(result.kind, kind);
      }
    });

    group('a refusal for the name of who asks', () {
      const server = 'cdn.test:443', ffmpeg = 'Lavf/61.7.100';
      late KnownServers known;
      setUp(() async => known = KnownServers(await testPreferences()));

      String agentOf(http.BaseRequest request) =>
          request.headers['User-Agent']!;

      /// A server that lets in whom [lets] says, and refuses with [status].
      Future<http.StreamedResponse> Function(http.BaseRequest) serving(
        bool Function(String agent) lets, {
        int status = 403,
      }) =>
          (request) => _answer(lets(agentOf(request)) ? 206 : status);
      bool isBrowser(String agent) => agent.contains('Mozilla/');

      test('is asked once more under another in the race: the source is good '
          'then, and its server is remembered', () async {
        for (final (own, lets, other, habit) in [
          (null, false, ffmpeg, ServerHabit.refusesBrowsers),
          ('TV/1', true, kDefaultBrowserUserAgent, ServerHabit.onlyBrowsers),
        ]) {
          for (final status in [403, 428]) {
            known = KnownServers(await testPreferences());
            final (result, counts, seen) = await _check(
              serving((agent) => isBrowser(agent) == lets, status: status),
              stream: _film().copyWith(
                headers: {'Referer': 'https://site.test/', 'User-Agent': ?own},
              ),
              headAfterError: true,
              known: known,
            );
            expect(result.outcome, ProbeOutcome.healthy, reason: '$status');
            expect(result.kind, CheckClass.answers);
            expect(counts, {'GET': 2});
            expect(seen.map(agentOf), [own ?? kDefaultBrowserUserAgent, other]);
            expect(
              {...seen[1].headers, 'User-Agent': agentOf(seen[0])},
              {...seen[0].headers},
            );
            expect(known.habitOfNames(server), habit);
          }
        }
      });

      test(
        'is one for good where the other name is refused too, and nothing is '
        'remembered',
        () async {
          final (result, counts, _) = await _check(
            serving((_) => false),
            headAfterError: true,
            known: known,
          );
          expect(result.outcome, ProbeOutcome.unhealthy);
          expect((result.kind, result.status), (CheckClass.gone, 403));
          expect(counts, {'GET': 2, 'HEAD': 1});
          expect(known.habitOfNames(server), isNull);
          expect(known.hasTriedNames(server), isTrue);
        },
      );

      test('is none that a web page answers, but is one that a playlist does '
          'which calls itself a page', () async {
        for (final (body, isLetIn) in [
          ('<!DOCTYPE html><html><body>Not for you</body></html>', false),
          ('#EXTM3U\n#EXTINF:6,\none.ts\n', true),
        ]) {
          known = KnownServers(await testPreferences());
          final (result, counts, _) = await _check(
            (request) => isBrowser(agentOf(request))
                ? _answer(403)
                : _answer(
                    200,
                    headers: const {'content-type': 'text/html'},
                    body: utf8.encode(body),
                  ),
            headAfterError: true,
            known: known,
          );
          expect(result.kind, isLetIn ? CheckClass.answers : CheckClass.gone);
          expect(result.status, isLetIn ? 200 : 403);
          expect(counts, {'GET': 2, if (!isLetIn) 'HEAD': 1});
          expect(
            known.habitOfNames(server),
            isLetIn ? ServerHabit.refusesBrowsers : isNull,
          );
          expect(known.hasTriedNames(server), isTrue);
        }
      });

      test('costs a server that is known nothing: it is asked under the name '
          'that it lets in, by recovery too', () async {
        known.keepHabit(server, ServerHabit.refusesBrowsers, isSo: true);
        for (final headAfterError in [true, false]) {
          final (result, _, seen) = await _check(
            serving((agent) => !isBrowser(agent)),
            headAfterError: headAfterError,
            known: known,
          );
          expect(result.kind, CheckClass.answers);
          expect(seen.map(agentOf), [ffmpeg]);
        }
      });

      test('is no question after a failure: the source has played, or the '
          'engine has asked', () async {
        final (result, counts, _) = await _check(
          serving((agent) => !isBrowser(agent)),
          known: known,
        );
        expect(result.kind, CheckClass.gone);
        expect(counts, {'GET': 1});
      });

      test('is none where the source holds only under its own, where an '
          "interceptor asks in another way, or for the app's own "
          'proxy', () async {
        known
          ..keepHabit(server, ServerHabit.refusesBrowsers, isSo: true)
          ..keepHabit(
            '127.0.0.1:41000',
            ServerHabit.refusesBrowsers,
            isSo: true,
          );
        for (final stream in [
          _film().copyWith(headers: {'Cookie': 'sid=1; cf_clearance=good'}),
          _film().copyWith(interceptorHandle: 'cs3:1'),
          const StreamResult(url: 'http://127.0.0.1:41000/x', source: 'Test'),
        ]) {
          final (_, counts, seen) = await _check(
            serving((agent) => !isBrowser(agent)),
            stream: stream,
            headAfterError: true,
            known: known,
          );
          expect(counts['GET'], 1, reason: stream.url);
          expect(seen.map(agentOf), everyElement(kDefaultBrowserUserAgent));
        }
      });

      test('takes no longer with it than the GET may', () {
        fakeAsync((time) {
          CheckResult? result;
          unawaited(
            _check(
              (request) async {
                if (request.method == 'HEAD') return _answer(403);
                await Future<void>.delayed(
                  isBrowser(agentOf(request))
                      ? const Duration(seconds: 2)
                      : const Duration(minutes: 1),
                );
                return _answer(403);
              },
              headAfterError: true,
              known: known,
            ).then((found) => result = found.$1),
          );
          time.elapse(kCheckTimeout - const Duration(milliseconds: 1));
          expect(result, isNull);
          time.elapse(const Duration(milliseconds: 1));
          expect(result?.status, 403);
          expect(result?.elapsed, kCheckTimeout);
        });
      });
    });

    test('another 4xx is gone unless the HEAD answers', () async {
      final (refused, _, _) = await _check(
        (request) => _answer(request.method == 'HEAD' ? 405 : 400),
      );
      expect(refused.kind, CheckClass.gone);

      final (passed, counts, _) = await _check(
        (request) => _answer(request.method == 'HEAD' ? 200 : 400),
      );
      expect(passed.kind, CheckClass.answers);
      expect(passed.outcome, ProbeOutcome.healthy);
      expect(counts, {'GET': 1, 'HEAD': 1});
    });

    test('408, 425, 429 and 5xx are busy, with their Retry-After', () async {
      await withClock(Clock.fixed(DateTime.utc(2026, 10, 15)), () async {
        for (final status in [408, 425, 429, 500, 503]) {
          final (result, counts, _) = await _check(
            (_) => _answer(status, headers: const {'retry-after': '4'}),
          );
          expect(result.kind, CheckClass.busy, reason: '$status');
          expect(result.retryAfter, const Duration(seconds: 4));
          expect(counts, {'GET': 1}, reason: '$status');
        }
      });
    });

    const cloudflare = {'server': 'cloudflare', 'retry-after': '4'};
    const justAMoment = '<html><head><title>Just a moment...</title>';
    for (final (what, status, headers, body) in [
      ('that its headers name', 429, {'x-vercel-mitigated': 'challenge'}, ''),
      ('that its page shows', 503, cloudflare, justAMoment),
      (
        'that its page shows further down',
        503,
        {'server': 'ddos-guard'},
        '${' ' * 4000}<script src="https://check.ddos-guard.net/check.js">',
      ),
    ]) {
      test("a site's check $what is a refusal, however busy it says it is, "
          'with no HEAD', () async {
        Future<http.StreamedResponse> check(http.BaseRequest _) =>
            _answer(status, headers: headers, body: utf8.encode(body));
        final (result, counts, _) = await _check(check);
        expect(result.kind, CheckClass.gone);
        expect(result.isSiteCheck, isTrue);
        expect(result.status, status);
        expect(result.outcome, ProbeOutcome.unhealthy);
        expect(result.retryAfter, isNull);
        expect(counts, {'GET': 1});

        // An extension's interceptor may pass it.
        final (theirs, _, _) = await _check(
          check,
          stream: _film().copyWith(interceptorHandle: 'cs3:1'),
        );
        expect(theirs.kind, CheckClass.answers);
      });
    }

    test('a busy server behind the same protection is busy, also when its page '
        'breaks off', () async {
      final (result, _, _) = await _check(
        (_) => _answer(
          503,
          headers: cloudflare,
          body: utf8.encode('<title>503 Service Unavailable</title>'),
        ),
      );
      expect(result.kind, CheckClass.busy);
      expect(result.isSiteCheck, isFalse);
      expect(result.retryAfter, const Duration(seconds: 4));

      final (cut, _, _) = await _check(
        (_) async => http.StreamedResponse(
          Stream.error(const SocketException('gone')),
          503,
          headers: cloudflare,
        ),
      );
      expect(cut.kind, CheckClass.busy);
    });

    test('the page of a refusal is not waited for', () async {
      var isRead = false;
      final page = StreamController<List<int>>(onListen: () => isRead = true);
      final (result, _, _) = await _check(
        (_) async =>
            http.StreamedResponse(page.stream, 403, headers: cloudflare),
        timeout: const Duration(milliseconds: 50),
      );
      expect(result.kind, CheckClass.gone);
      expect(isRead, isFalse);
    });

    test('a network error returns at once, with no HEAD', () async {
      final (result, counts, _) = await _check(
        (_) => throw const SocketException(
          'Connection refused',
          osError: OSError('Connection refused', 61),
        ),
      );

      expect(result.kind, CheckClass.network);
      expect(result.fault, NetworkFault.refused);
      expect(result.outcome, ProbeOutcome.unhealthy);
      expect(counts, {'GET': 1});
    });

    test('no headers within the timeout is network, timeout', () async {
      final (result, _, _) = await _check(
        (_) => Completer<http.StreamedResponse>().future,
        timeout: const Duration(milliseconds: 10),
      );

      expect(result.kind, CheckClass.network);
      expect(result.fault, NetworkFault.timeout);
    });

    test('the race keeps its HEAD after a network error', () async {
      final (result, counts, _) = await _check((request) {
        if (request.method == 'GET') {
          throw http.ClientException('refused', request.url);
        }
        return _answer(200);
      }, headAfterError: true);

      expect(result.outcome, ProbeOutcome.healthy);
      expect(counts, {'GET': 1, 'HEAD': 1});
    });

    test('from a HEAD alone nobody knows whether a server sends parts, unless '
        'it says so', () async {
      Future<bool> isUnknown(
        StreamResult stream, {
        Map<String, String> said = const {'content-type': 'video/mp4'},
        bool answersTheGet = false,
      }) async {
        final (result, _, _) = await _check(
          (request) => request.method == 'HEAD'
              ? _answer(200, headers: said)
              : answersTheGet
              ? _answer(206, headers: said)
              : throw http.ClientException('late', request.url),
          stream: stream,
          headAfterError: true,
        );
        expect(result.outcome, ProbeOutcome.healthy);
        return partsAreUnknown(stream.url);
      }

      StreamResult at(String name) =>
          StreamResult(url: 'https://parts.test/$name', source: 'A');
      expect(await isUnknown(at('silent.mp4')), isTrue);
      expect(
        await isUnknown(at('sure.mp4'), said: const {'accept-ranges': 'bytes'}),
        isFalse,
      );
      // It goes anywhere by its list.
      expect(await isUnknown(at('list.m3u8')), isFalse);
      // A later answer to the GET settles it.
      expect(await isUnknown(at('silent.mp4'), answersTheGet: true), isFalse);
    });

    test('a page is notVideo, a playlist is healthy, a server that ignores '
        'ranges is unseekable, as the race reads them', () async {
      final (page, _, _) = await _check(
        (_) => _answer(
          200,
          headers: const {'content-type': 'text/html'},
          body: '<!doctype html><html><body>Link Generator</body></html>'
              .codeUnits,
        ),
      );
      expect(page.kind, CheckClass.answers);
      expect(page.outcome, ProbeOutcome.notVideo);

      final (playlist, _, _) = await _check(
        (_) => _answer(
          200,
          headers: const {'content-type': 'application/vnd.apple.mpegurl'},
          body: '#EXTM3U\n'.codeUnits,
        ),
        stream: _film('index.m3u8'),
      );
      expect(playlist.outcome, ProbeOutcome.healthy);

      final (whole, _, _) = await _check(
        (_) => _answer(200, headers: const {'content-type': 'video/mp4'}),
      );
      expect(whole.outcome, ProbeOutcome.unseekable);
    });

    for (final (type, body) in const [
      ('application/octet-stream', '#EXTM3U\n#EXT-X-VERSION:3\n'),
      ('video/mp2t', '#EXTM3U\n#EXT-X-VERSION:3\n'),
      ('application/xml', '<?xml version="1.0"?>\n<MPD type="static">'),
    ]) {
      test('a playlist sent as $type, and whole, is healthy', () async {
        final (result, _, _) = await _check(
          (_) => _answer(
            200,
            headers: {'content-type': type},
            body: body.codeUnits,
          ),
        );
        expect(result.outcome, ProbeOutcome.healthy);
        expect(result.sentWhole, isFalse);
      });
    }

    for (final (how, end) in [
      ('stands still', () => Completer<void>().future),
      ('breaks off', () => throw http.ClientException('gone')),
    ]) {
      test('a body that $how is judged by what came', () async {
        Future<CheckResult> after(String came) async {
          final (result, _, _) = await _check(
            (_) async => http.StreamedResponse(
              () async* {
                if (came.isNotEmpty) yield came.codeUnits;
                await end();
              }(),
              200,
              headers: const {'content-type': 'video/mp2t'},
            ),
            timeout: const Duration(milliseconds: 50),
          );
          expect(result.kind, CheckClass.answers);
          return result;
        }

        final playlist = await after('#EXTM3U\n');
        expect(playlist.outcome, ProbeOutcome.healthy);
        expect(playlist.sentWhole, isFalse);
        expect((await after('Gfilm')).sentWhole, isTrue);
        expect((await after('')).outcome, ProbeOutcome.unseekable);
      });
    }

    group('bytes of no type', () {
      // As a raw sound stream may go on.
      final sound = List.generate(1000, (at) => at.isEven ? 0xff : at % 251);
      Future<http.StreamedResponse> part(List<int> start) => _answer(
        206,
        headers: const {
          'content-type': 'application/octet-stream',
          'content-range': 'bytes 0-1023/9000000000',
          'accept-ranges': 'bytes',
        },
        body: [...start, ...sound],
      );

      for (final (what, start) in const [
        ('a ZIP', [0x50, 0x4b, 0x03, 0x04]),
        ('an empty ZIP', [0x50, 0x4b, 0x05, 0x06]),
        ('a ZIP in parts', [0x50, 0x4b, 0x07, 0x08]),
        ('a RAR', [0x52, 0x61, 0x72, 0x21, 0x1a, 0x07]),
        ('a 7z', [0x37, 0x7a, 0xbc, 0xaf, 0x27, 0x1c]),
      ]) {
        test(
          'that are $what are no video, and nothing waits for one',
          () async {
            final (result, counts, _) = await _check(
              (_) => part(start),
              stream: _film('get'),
            );
            expect(result.kind, CheckClass.gone);
            expect(result.outcome, ProbeOutcome.notVideo);
            expect(result.isArchive, isTrue);
            expect(result.isSiteCheck, isFalse);
            expect(counts, {'GET': 1});
            expect(probedSizeOf(_film('get').url), isNull);
          },
        );
      }

      test('that are a film are reachable, with their size', () async {
        for (final (name, start) in [
          ('mp4', [0, 0, 0, 0x20, ...'ftypisom'.codeUnits]),
          ('mkv', const [0x1a, 0x45, 0xdf, 0xa3, 0x01, 0x00]),
        ]) {
          final (result, counts, _) = await _check(
            (_) => part(start),
            stream: _film(name),
          );
          expect(result.kind, CheckClass.answers, reason: name);
          expect(result.outcome, ProbeOutcome.healthy, reason: name);
          expect(counts, {'GET': 1}, reason: name);
          expect(probedSizeOf(_film(name).url), 9000000000, reason: name);
        }
      });

      test('are an archive when they are sent whole too', () async {
        final (result, _, _) = await _check(
          (_) => _answer(
            200,
            headers: const {'content-type': 'application/octet-stream'},
            body: [0x50, 0x4b, 0x03, 0x04, ...sound],
          ),
        );
        expect(result.isArchive, isTrue);
      });

      test('are what an interceptor makes of them', () async {
        final (result, _, _) = await _check(
          (_) => part(const [0x50, 0x4b, 0x03, 0x04]),
          stream: const StreamResult(
            url: 'https://cdn.test/film.mp4',
            source: 'Test',
            interceptorHandle: 'cs3:1',
          ),
        );
        expect(result.outcome, ProbeOutcome.healthy);
      });

      test('that never come are not waited for', () async {
        final watch = Stopwatch()..start();
        final (result, counts, _) = await _check(
          (_) async => http.StreamedResponse(
            StreamController<List<int>>().stream,
            206,
            headers: const {'content-type': 'application/octet-stream'},
          ),
        );
        expect(result.outcome, ProbeOutcome.healthy);
        expect(counts, {'GET': 1});
        expect(watch.elapsed, lessThan(kCheckTimeout));
      });
    });

    test('it says who sends the whole file for a part of it', () async {
      Future<CheckResult> sent(
        int status,
        Map<String, String> headers, {
        List<int>? body,
      }) async {
        final (result, _, _) = await _check(
          (_) => _answer(
            status,
            headers: {'content-type': 'video/mp4', ...headers},
            body: body ?? List.filled(64, 0),
          ),
        );
        return result;
      }

      expect((await sent(200, const {})).sentWhole, isTrue);
      final itsWord = await sent(200, const {'accept-ranges': 'bytes'});
      expect(itsWord.sentWhole, isTrue);
      expect(itsWord.outcome, ProbeOutcome.healthy);
      final playlist = await sent(200, const {
        'accept-ranges': 'bytes',
      }, body: '#EXTM3U\n'.codeUnits);
      expect(playlist.sentWhole, isFalse);
      final part = await sent(206, const {'content-range': 'bytes 0-63/900'});
      expect(part.sentWhole, isFalse);
    });

    test('a torrent or a local file passes with no request', () async {
      for (final url in ['magnet:?xt=urn:btih:abc', '/data/film.mkv']) {
        final (result, counts, _) = await _check(
          (_) => _answer(500),
          stream: StreamResult(url: url, source: 'Test'),
        );
        expect(result.kind, CheckClass.answers, reason: url);
        expect(counts, isEmpty, reason: url);
      }
    });

    test('probeSource gives the race its outcome for every class', () async {
      Future<ProbeOutcome> probe(int status) => http.runWithClient(
        () => probeSource(_film()),
        () => MockClient((request) async => http.Response('', status)),
      );

      expect(await probe(206), ProbeOutcome.healthy);
      expect(await probe(404), ProbeOutcome.gone);
      expect(await probe(410), ProbeOutcome.gone);
      // Some servers refuse a request like this one, and play the film.
      expect(await probe(403), ProbeOutcome.unhealthy);
      expect(await probe(503), ProbeOutcome.unhealthy);
    });
  });
}
