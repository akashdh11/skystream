// A Nuvio run's main side (plan 2E-5; Rulings 2E-3, 2E-4 and 2E-5): the
// bridge slot that answers a scraper's `fetch` with v2's HTTP semantics over
// the app's port, and its `Cloudflare.solve` over the app's clearance,
// holding the run's clock while a check waits.
//
// Each case drives the slot through `handle`, with the payloads 2E-4's
// polyfill sends (`{id, url, method, headers, body, follow}` on `nuvio_fetch`,
// `{id, url}` on `nuvio_cf_solve`), and reads each answer as the worker does:
// the body's bytes decoded as UTF-8 into the answer's `body`. The port, the
// clearance and the run clock are fakes that record what the slot asks.
//
// Ported from v2's tests of `NuvioEngineHttp`
// (`lib/core/nuvio/data/nuvio_engine.dart`):
// - `test/core/nuvio/nuvio_test.dart`, "plugin HTTP layer": the answer's
//   status, body and headers; the agent; the jar; redirects followed and
//   manual; POST; a dead host. A loopback server stood behind v2's own
//   client; here the port stands in for the app's.
// - `test/core/nuvio/nuvio_clearance_test.dart`, the cases Ruling 2E-5 keeps:
//   `Cloudflare.solve` gated by block pages and by hosts that never refused;
//   a learned clearance serving the run's later requests; the clock held
//   while the main side works; the wait cap running out; a run that may not
//   start checks. A challenge on a request is the client's clearance
//   interceptor's now (Ruling 2E-5), pinned in the app's tests.
// The rest is new. Every host is synthetic.
import 'dart:async';
import 'dart:convert';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:clock/clock.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_data/sky_data.dart' show AppDatabase, ExtensionDataStore;
import 'package:sky_extensions/sky_extensions.dart';
import 'package:sky_extensions/src/nuvio/nuvio_bridge_slot.dart';
import 'package:sky_net/sky_net.dart' show kDefaultBrowserUserAgent;

/// The scraper every run here is of: an id as 2C gives one, `<slug12>/<id>`.
const _scraper = ExtensionId(ExtensionSystem.nuvio, '0123456789ab/alpha');

/// The run's TMDB key and a setting it holds: neither may reach a request, a
/// check, an answer or a log line.
const _tmdbKey = 'tmdb-s3cr3t-key';
const _debridKey = 's3cr3t-debrid';

/// What the slot answers a solve it refuses, or one that clears nothing.
const _notCleared = {'__nuvioError': 'Cloudflare check not cleared'};

/// What the slot answers a fetch whose address it cannot send.
const _noAddress = {
  '__nuvioError': 'the address is missing, or is no web address',
};

/// The port's label for a host it never reached, as the app's port gives it.
const _connectionError = 'DioException [connection error]: SocketException';

/// The start of Anubis' check page, which answers 200: only its body tells
/// it is a check.
const _anubis =
    "<title>Making sure you're not a bot!</title>"
    '<link rel="stylesheet" href="/.within.website/x/xess/xess.min.css">';

/// A plain text answer's headers: no page check looks at it.
const _text = {
  'content-type': ['text/plain'],
};

const _granted = SiteClearance(
  cookies: {'cf_clearance': 'granted'},
  userAgent: 'Granted/1.0',
);

/// A run's snapshot as 2E-6 writes it: the scraper's values, and the run's
/// flags.
Map<String, String> _run({
  bool personWaiting = false,
  bool mayStartChecks = true,
  String? maxCheckWaitMs,
}) => {
  'scraperId': 'alpha',
  'scraperName': 'Alpha',
  'settings': jsonEncode({'debridKey': _debridKey}),
  'tmdbKey': _tmdbKey,
  'personWaiting': '$personWaiting',
  'mayStartChecks': '$mayStartChecks',
  'checkSource': _scraper.label,
  'maxCheckWaitMs': ?maxCheckWaitMs,
};

void main() {
  group("a fetch, as v2's NuvioEngineHttp answered it", () {
    test("answers a page in v2's shape: ok, status, its text, the address, "
        'whether it was redirected, its headers lower-cased with one value '
        'each, and its body as bytes', () async {
      final rig = _Rig();
      rig.http.page(
        'https://site.test/plain',
        headers: {
          'Content-Type': ['text/plain'],
          'X-Many': ['one', 'two'],
        },
        body: 'héllo',
      );
      final answer = await rig.fetch(rig.attach(), 'https://site.test/plain');
      expect(answer, {
        'ok': true,
        'status': 200,
        'statusText': 'OK',
        'url': 'https://site.test/plain',
        'redirected': false,
        'headers': {'content-type': 'text/plain', 'x-many': 'one'},
        'body': 'héllo',
      });
      // v2's key order, which a scraper that stringifies the answer sees.
      expect(answer!.keys, [
        'ok',
        'status',
        'statusText',
        'url',
        'redirected',
        'headers',
        'body',
      ]);
      // The body crosses as bytes, which the worker decodes into its place.
      final reply = rig.replies.single;
      expect(reply.bytes, isNotNull);
      expect((reply.value! as Map<Object?, Object?>)['body'], '');
    });

    test("ok is a status from 200 to 299, and the text is the status's "
        'own', () async {
      final rig = _Rig();
      final run = rig.attach();
      final seen = <(Object?, Object?, Object?)>[];
      for (final status in [199, 200, 204, 299, 300, 404, 503, 599]) {
        rig.http.page('https://site.test/s$status', status: status);
        final answer = await rig.fetch(run, 'https://site.test/s$status');
        seen.add((answer!['status'], answer['ok'], answer['statusText']));
      }
      expect(seen, [
        (199, false, ''),
        (200, true, 'OK'),
        (204, true, 'No Content'),
        (299, true, ''),
        (300, false, 'Multiple Choices'),
        (404, false, 'Not Found'),
        (503, false, 'Service Unavailable'),
        (599, false, ''),
      ]);
    });

    test("sends a browser agent by default, and the scraper's own when it "
        'gives one', () async {
      final rig = _Rig();
      final run = rig.attach();
      rig.http.page('https://site.test/echo-agent', headers: _text);
      await rig.fetch(run, 'https://site.test/echo-agent');
      await rig.fetch(
        run,
        'https://site.test/echo-agent',
        headers: {'user-agent': 'Scraper/1.0'},
      );
      final [byDefault, own] = rig.http.sent;
      expect(_named(byDefault.headers, 'user-agent'), [
        kDefaultBrowserUserAgent,
      ]);
      expect(kDefaultBrowserUserAgent, contains('Mozilla/5.0'));
      expect(_named(own.headers, 'user-agent'), ['Scraper/1.0']);
    });

    test('keeps cookies for the rest of the run', () async {
      final rig = _Rig();
      final run = rig.attach();
      rig.http
        ..page(
          'https://site.test/set-cookie',
          headers: {
            'set-cookie': ['sid=abc123; Path=/'],
          },
          body: 'ok',
        )
        ..page('https://site.test/echo-cookie', headers: _text);
      await rig.fetch(run, 'https://site.test/set-cookie');
      await rig.fetch(run, 'https://site.test/echo-cookie');
      expect(_named(rig.http.sent.first.headers, 'cookie'), isEmpty);
      expect(_named(rig.http.sent.last.headers, 'cookie'), ['sid=abc123']);
    });

    test('follows redirects by hand, and answers the 3xx when asked not '
        'to', () async {
      final rig = _Rig();
      final run = rig.attach();
      rig.http
        ..redirect('https://site.test/redirect', '/plain')
        ..page('https://site.test/plain', headers: _text, body: 'hello');

      final followed = await rig.fetch(run, 'https://site.test/redirect');
      expect(followed, containsPair('status', 200));
      expect(followed, containsPair('body', 'hello'));
      expect(followed, containsPair('redirected', true));
      expect(followed, containsPair('url', 'https://site.test/plain'));
      expect(
        [for (final request in rig.http.sent) '${request.url}'],
        ['https://site.test/redirect', 'https://site.test/plain'],
      );
      // The client follows none itself: the slot does, hop by hop.
      expect([
        for (final request in rig.http.sent) request.followRedirects,
      ], everyElement(isFalse));

      rig.http.sent.clear();
      final manual = await rig.fetch(
        run,
        'https://site.test/redirect',
        follow: false,
      );
      expect(manual, containsPair('status', 302));
      expect(manual, containsPair('ok', false));
      expect(manual, containsPair('redirected', false));
      expect(manual, containsPair('url', 'https://site.test/redirect'));
      expect(manual!['headers'], containsPair('location', '/plain'));
      expect(rig.http.sent.single.followRedirects, isFalse);
    });

    test('posts a body', () async {
      final rig = _Rig();
      rig.http.page('https://site.test/echo-body', headers: _text);
      await rig.fetch(
        rig.attach(),
        'https://site.test/echo-body',
        method: 'POST',
        body: 'a=1',
      );
      final sent = rig.http.sent.single;
      expect(sent.method, 'POST');
      expect(sent.body, 'a=1');
    });

    test('a dead host is an error answer, never a throw, after one more '
        'try', () async {
      final rig = _Rig();
      rig.http.routes['https://dead.test/nope'] = (request, _) async =>
          throw const ExtensionHttpException(
            _connectionError,
            connectionFailed: true,
          );
      final answer = await rig.fetch(rig.attach(), 'https://dead.test/nope');
      // The port's label, with no address in it: v2's failure form, which
      // the polyfill turns into `{ok: false, status: 0}`.
      expect(answer, {
        '__nuvioError': 'ExtensionHttpException: $_connectionError',
      });
      expect(rig.replies.single.bytes, isNull);
      expect(rig.http.sent, hasLength(2));
    });
  });

  group('the jar', () {
    test('is per exact host, and no cookie crosses to another run', () async {
      final rig = _Rig();
      final run = rig.attach();
      rig.http.page(
        'https://a.test/set',
        headers: {
          'set-cookie': ['sid=1'],
        },
      );
      for (final url in [
        'https://b.test/echo',
        'https://sub.a.test/echo',
        'https://a.test/echo',
      ]) {
        rig.http.page(url, headers: _text);
      }
      await rig.fetch(run, 'https://a.test/set');
      await rig.fetch(run, 'https://b.test/echo');
      await rig.fetch(run, 'https://sub.a.test/echo');
      await rig.fetch(run, 'https://a.test/echo');
      expect(
        [
          for (final request in rig.http.sent)
            _named(request.headers, 'cookie'),
        ],
        [
          <String>[],
          <String>[],
          <String>[],
          ['sid=1'],
        ],
      );

      final next = rig.attach();
      await rig.fetch(next, 'https://a.test/echo');
      expect(_named(rig.http.sent.last.headers, 'cookie'), isEmpty);
    });

    test('takes every set-cookie of every hop, name=value before the first '
        ';, each under the host that set it', () async {
      final rig = _Rig();
      final run = rig.attach();
      rig.http
        ..redirect(
          'https://a.test/start',
          'https://b.test/land',
          headers: {
            'set-cookie': [
              'hop=1; Path=/; HttpOnly',
              'two = 2 ; Secure',
              'noequals',
              '=nameless',
              'eq=x=y; Max-Age=5',
            ],
          },
        )
        ..redirect(
          'https://b.test/land',
          'https://a.test/end',
          headers: {
            'Set-Cookie': ['land=2'],
          },
        )
        ..page('https://a.test/end', headers: _text)
        ..page('https://b.test/again', headers: _text);
      await rig.fetch(run, 'https://a.test/start');
      await rig.fetch(run, 'https://b.test/again');
      expect(
        [
          for (final request in rig.http.sent)
            ['${request.url}', ..._named(request.headers, 'cookie')],
        ],
        [
          ['https://a.test/start'],
          ['https://b.test/land'],
          ['https://a.test/end', 'hop=1; two=2; eq=x=y'],
          ['https://b.test/again', 'land=2'],
        ],
      );
    });

    test("a scraper's own Cookie replaces the jar's for that request, "
        'whatever its case, and the jar still takes what comes back', () async {
      final rig = _Rig();
      final run = rig.attach();
      rig.http
        ..page(
          'https://a.test/set',
          headers: {
            'set-cookie': ['sid=1'],
          },
        )
        ..page(
          'https://a.test/echo',
          headers: {
            ..._text,
            'set-cookie': ['sid=2'],
          },
        );
      await rig.fetch(run, 'https://a.test/set');
      await rig.fetch(
        run,
        'https://a.test/echo',
        headers: {'cookie': 'mine=7'},
      );
      await rig.fetch(run, 'https://a.test/echo', headers: {'Cookie': ''});
      // One the client could not send is left out, and still replaces the
      // jar's: the request goes with no cookie.
      await rig.fetch(
        run,
        'https://a.test/echo',
        headers: {'COOKIE': 'name=välue'},
      );
      await rig.fetch(run, 'https://a.test/echo');
      expect(
        [
          for (final request in rig.http.sent.skip(1))
            _named(request.headers, 'cookie'),
        ],
        [
          ['mine=7'],
          [''],
          <String>[],
          ['sid=2'],
        ],
      );
    });

    // Kept, it would go with every later request to its host, which the
    // client then refuses whole.
    test(
      'a cookie the client could not send back is not kept: the next '
      'request to its host goes, with the cookies that can be sent',
      () async {
        final rig = _Rig();
        final run = rig.attach();
        rig.http
          ..page(
            'https://a.test/set',
            headers: {
              'set-cookie': ['bad=välue', 'good=1'],
            },
          )
          ..page('https://a.test/echo', headers: _text);
        await rig.fetch(run, 'https://a.test/set');
        expect(
          await rig.fetch(run, 'https://a.test/echo'),
          containsPair('status', 200),
        );
        expect(_named(rig.http.sent.last.headers, 'cookie'), ['good=1']);
      },
    );
  });

  group('redirects', () {
    test('a 303 keeps the method and the body, as v2 kept them', () async {
      final rig = _Rig();
      rig.http
        ..redirect('https://site.test/form', '/result', status: 303)
        ..page('https://site.test/result', headers: _text, body: 'done');
      final answer = await rig.fetch(
        rig.attach(),
        'https://site.test/form',
        method: 'POST',
        headers: {'Content-Type': 'application/x-www-form-urlencoded'},
        body: 'q=1',
      );
      expect(answer, containsPair('body', 'done'));
      expect(
        [
          for (final request in rig.http.sent)
            (request.method, request.body, request.headers['Content-Type']),
        ],
        [
          ('POST', 'q=1', 'application/x-www-form-urlencoded'),
          ('POST', 'q=1', 'application/x-www-form-urlencoded'),
        ],
      );
    });

    test('301, 302, 303, 307 and 308 with a location are followed; another '
        '3xx, or one with no location, is the answer', () async {
      final rig = _Rig();
      final run = rig.attach();
      const statuses = [300, 301, 302, 303, 304, 305, 307, 308];
      rig.http.page('https://site.test/plain', headers: _text, body: 'landed');
      for (final status in statuses) {
        rig.http.redirect(
          'https://site.test/r$status',
          '/plain',
          status: status,
        );
      }
      rig.http.page('https://site.test/nowhere', status: 302);
      final answered = <int, Object?>{};
      for (final status in statuses) {
        final answer = await rig.fetch(run, 'https://site.test/r$status');
        answered[status] = answer!['status'];
      }
      expect(answered, {
        300: 300,
        301: 200,
        302: 200,
        303: 200,
        304: 304,
        305: 305,
        307: 200,
        308: 200,
      });
      final nowhere = await rig.fetch(run, 'https://site.test/nowhere');
      expect(nowhere, containsPair('status', 302));
      expect(nowhere, containsPair('redirected', false));
    });

    test('five hops at most: the sixth redirect is the answer', () async {
      final rig = _Rig();
      for (var i = 0; i < 6; i++) {
        rig.http.redirect('https://site.test/hop$i', '/hop${i + 1}');
      }
      rig.http.page('https://site.test/hop6', headers: _text, body: 'far');
      final answer = await rig.fetch(rig.attach(), 'https://site.test/hop0');
      expect(answer, containsPair('status', 302));
      expect(answer, containsPair('redirected', true));
      expect(answer, containsPair('url', 'https://site.test/hop5'));
      expect(answer!['headers'], containsPair('location', '/hop6'));
      expect(
        [for (final request in rig.http.sent) request.url.path],
        ['/hop0', '/hop1', '/hop2', '/hop3', '/hop4', '/hop5'],
      );
    });

    test('a location resolves against the address it came from', () async {
      final rig = _Rig();
      rig.http
        ..redirect('https://site.test/a/b/c', '../d?x=1')
        ..redirect('https://site.test/a/d?x=1', '//other.test/e/f')
        ..redirect('https://other.test/e/f', 'g')
        ..page('https://other.test/e/g', headers: _text, body: 'g');
      final answer = await rig.fetch(rig.attach(), 'https://site.test/a/b/c');
      expect(answer, containsPair('url', 'https://other.test/e/g'));
      expect(answer, containsPair('body', 'g'));
      expect(
        [for (final request in rig.http.sent) '${request.url}'],
        [
          'https://site.test/a/b/c',
          'https://site.test/a/d?x=1',
          'https://other.test/e/f',
          'https://other.test/e/g',
        ],
      );
    });

    test('a redirect to no web address fails the fetch, with no address in '
        'its label', () async {
      final rig = _Rig();
      rig.http.redirect('https://site.test/app', 'magnet:?xt=urn:btih:0123');
      final answer = await rig.fetch(rig.attach(), 'https://site.test/app');
      expect(answer, {'__nuvioError': 'a redirect led to no web address'});
      expect(rig.http.sent, hasLength(1));
    });
  });

  group('the request', () {
    test("goes with v2's options: no redirect followed by the client, a body "
        "cut at 8 MiB and 1 MiB for media, 30 s, the run's person and check "
        'source, a wait callback, the check cookies only and no implied '
        'type', () async {
      final rig = _Rig();
      rig.http.page('https://site.test/x', headers: _text);
      await rig.fetch(
        rig.attach(_run(personWaiting: true)),
        'https://site.test/x',
      );
      final sent = rig.http.sent.single;
      expect(sent.method, 'GET');
      expect(sent.url, Uri.parse('https://site.test/x'));
      expect(sent.body, isNull);
      expect(sent.followRedirects, isFalse);
      expect(sent.cutAtCap, isTrue);
      expect(sent.maxBytes, 8 * 1024 * 1024);
      expect(sent.mediaMaxBytes, 1024 * 1024);
      expect(sent.timeout, const Duration(seconds: 30));
      expect(sent.personWaiting, isTrue);
      expect(sent.checkSource, _scraper.label);
      expect(sent.retried, isFalse);
      expect(sent.onCheckWait, isNotNull);
      // A scraper is third-party code: no sign-in from the clearance store
      // rides on its request (Ruling 2E-40), and its text body goes with no
      // type, as v2's dart:io client sent it (Ruling 2E-37).
      expect(sent.checkCookiesOnly, isTrue);
      expect(sent.impliedContentType, isFalse);
    });

    test('every hop, retry and resend carries the check cookies only, with '
        'no implied type', () {
      fakeAsync((async) {
        final rig = _Rig()..clearance.pageCheckAnswer = (_) async => true;
        var failures = 1;
        rig.http
          ..redirect('https://site.test/go', '/page')
          ..routes['https://site.test/page'] = (request, _) async {
            if (failures-- > 0) {
              throw const ExtensionHttpException(
                _connectionError,
                connectionFailed: true,
              );
            }
            return _answer(
              request,
              headers: {
                'content-type': ['text/html'],
              },
              body: request.retried ? 'movie' : _anubis,
            );
          };
        final call = rig.startFetch(
          rig.attach(),
          'https://site.test/go',
          method: 'POST',
          body: 'q=1',
        );
        async.elapse(const Duration(milliseconds: 300));
        async.flushMicrotasks();
        expect(rig.answerTo(call), containsPair('body', 'movie'));
        // The hops, a retry after the failure, then the resend after the page
        // check, hop by hop.
        expect(
          [
            for (final request in rig.http.sent)
              '${request.url.path} ${request.retried}',
          ],
          [
            '/go false',
            '/page false',
            '/go false',
            '/page false',
            '/go true',
            '/page true',
          ],
        );
        for (final request in rig.http.sent) {
          expect(request.checkCookiesOnly, isTrue);
          expect(request.impliedContentType, isFalse);
        }
      });
    });

    test("the scraper's Content-Length is dropped too, whatever its case: the "
        'client writes the true one when it sends a body, and dart:io 0 when '
        'it sends none', () async {
      final rig = _Rig();
      final run = rig.attach();
      rig.http.page('https://site.test/x', headers: _text);
      await rig.fetch(
        run,
        'https://site.test/x',
        headers: {'Content-Length': 'abc'},
      );
      await rig.fetch(
        run,
        'https://site.test/x',
        method: 'POST',
        headers: {'content-length': '5'},
        body: 'x',
      );
      await rig.fetch(
        run,
        'https://site.test/x',
        headers: {'CONTENT-LENGTH': '7', 'X-Kept': 'yes'},
      );
      for (final request in rig.http.sent) {
        expect(_named(request.headers, 'content-length'), isEmpty);
      }
      expect(rig.http.sent[1].body, 'x');
      expect(rig.http.sent[2].headers, containsPair('X-Kept', 'yes'));
    });

    test("the scraper's Accept-Encoding is dropped, with no identity added; "
        'Accept is */* only when it gives none', () async {
      final rig = _Rig();
      final run = rig.attach();
      rig.http.page('https://site.test/x', headers: _text);
      await rig.fetch(
        run,
        'https://site.test/x',
        headers: {
          'Accept-Encoding': 'gzip, deflate, br',
          'Accept': 'text/html',
        },
      );
      await rig.fetch(
        run,
        'https://site.test/x',
        headers: {'accept-encoding': 'br'},
      );
      final [own, none] = rig.http.sent;
      expect(_named(own.headers, 'accept-encoding'), isEmpty);
      expect(_named(own.headers, 'accept'), ['text/html']);
      expect(_named(none.headers, 'accept-encoding'), isEmpty);
      expect(_named(none.headers, 'accept'), ['*/*']);
    });

    test('a body past the cap is answered cut, not failed', () async {
      final rig = _Rig();
      final cut = 'x' * 4096;
      rig.http.routes['https://site.test/big'] = (request, _) async => _answer(
        request,
        headers: {
          'content-type': ['video/mp4'],
        },
        body: cut,
        truncated: true,
      );
      final answer = await rig.fetch(rig.attach(), 'https://site.test/big');
      expect(answer, containsPair('ok', true));
      expect(answer, containsPair('status', 200));
      expect(answer, containsPair('body', cut));
    });

    test("a GET's body, or an empty one, is not sent, as v2 sent none; the "
        'method is upper-cased', () async {
      final rig = _Rig();
      final run = rig.attach();
      rig.http.page('https://site.test/x', headers: _text);
      await rig.fetch(run, 'https://site.test/x', body: 'ignored');
      await rig.fetch(run, 'https://site.test/x', method: 'POST', body: '');
      await rig.fetch(run, 'https://site.test/x', method: 'put', body: 'b');
      expect(
        [for (final request in rig.http.sent) (request.method, request.body)],
        [('GET', null), ('POST', null), ('PUT', 'b')],
      );
    });

    test('a header the client could not send is left out, as v2 left it, '
        'and the request goes', () async {
      final rig = _Rig();
      rig.http.page('https://site.test/x', headers: _text);
      final answer = await rig.fetch(
        rig.attach(),
        'https://site.test/x',
        headers: {
          'X-Fine': 'yes',
          'X-Tab': 'a\tb',
          'Bad Name': 'x',
          'X-Colon:': 'x',
          'Referer': 'https://site.test/фильм',
          'X-Line': 'a\r\nInjected: 1',
        },
      );
      expect(answer, containsPair('status', 200));
      final headers = rig.http.sent.single.headers;
      expect(headers, containsPair('X-Fine', 'yes'));
      expect(headers, containsPair('X-Tab', 'a\tb'));
      for (final name in ['Bad Name', 'X-Colon:', 'Referer', 'X-Line']) {
        expect(headers.containsKey(name), isFalse, reason: name);
      }
    });

    test('an address that is none, or no web address, fails at once, with no '
        'address in its label', () async {
      final rig = _Rig();
      final run = rig.attach();
      for (final url in [
        '',
        'not an address',
        'ftp://files.test/a',
        'https:///nohost',
        '/relative',
      ]) {
        expect(await rig.fetch(run, url), _noAddress, reason: url);
      }
      final bridgeId = rig.nextId();
      await run.handle(
        BridgeCall(bridgeId, 1, 'nuvio_fetch', const {'id': 'f'}),
      );
      expect(rig.answerTo(bridgeId), _noAddress);
      expect(rig.http.sent, isEmpty);
    });
  });

  group('the retry', () {
    test('a connection failure is sent once more, 300 ms on, whatever the '
        'method', () {
      fakeAsync((async) {
        final rig = _Rig();
        var failures = 1;
        rig.http.routes['https://site.test/flaky'] = (request, _) async {
          if (failures-- > 0) {
            throw const ExtensionHttpException(
              _connectionError,
              connectionFailed: true,
            );
          }
          return _answer(request, headers: _text, body: 'second time');
        };
        final call = rig.startFetch(
          rig.attach(),
          'https://site.test/flaky',
          method: 'POST',
          body: 'a=1',
        );
        async.flushMicrotasks();
        expect(rig.http.sent, hasLength(1));
        async.elapse(const Duration(milliseconds: 299));
        expect(rig.http.sent, hasLength(1));
        async.elapse(const Duration(milliseconds: 1));
        async.flushMicrotasks();
        expect(
          [for (final request in rig.http.sent) (request.method, request.body)],
          [('POST', 'a=1'), ('POST', 'a=1')],
        );
        expect(rig.answerTo(call), containsPair('body', 'second time'));
      });
    });

    test("the retry sends the whole fetch again, from its first address, as "
        "v2's did", () {
      fakeAsync((async) {
        final rig = _Rig();
        var failures = 1;
        rig.http
          ..redirect('https://a.test/go', 'https://b.test/land')
          ..routes['https://b.test/land'] = (request, _) async {
            if (failures-- > 0) {
              throw const ExtensionHttpException(
                _connectionError,
                connectionFailed: true,
              );
            }
            return _answer(request, headers: _text, body: 'landed');
          };
        final call = rig.startFetch(rig.attach(), 'https://a.test/go');
        async.elapse(const Duration(milliseconds: 300));
        async.flushMicrotasks();
        expect(
          [for (final request in rig.http.sent) '${request.url}'],
          [
            'https://a.test/go',
            'https://b.test/land',
            'https://a.test/go',
            'https://b.test/land',
          ],
        );
        expect(rig.answerTo(call), containsPair('body', 'landed'));
      });
    });

    test('a timeout, or any failure past the connection, is not sent '
        'again', () async {
      final rig = _Rig();
      rig.http.routes['https://site.test/slow'] = (request, _) async =>
          throw const ExtensionHttpException('DioException [receive timeout]');
      final answer = await rig.fetch(rig.attach(), 'https://site.test/slow');
      expect(answer, {
        '__nuvioError':
            'ExtensionHttpException: DioException [receive timeout]',
      });
      expect(rig.http.sent, hasLength(1));
    });
  });

  group('a 200 check page', () {
    test("a 200 page with no type, or HTML, goes to the page check once, with "
        "its head, the run's person and source; cleared, it is sent again "
        'marked retried', () async {
      final rig = _Rig()..clearance.pageCheckAnswer = (_) async => true;
      final checkHeaders = {
        'Content-Type': ['text/html; charset=utf-8'],
        'set-cookie': ['within=1'],
      };
      rig.http.routes['https://site.test/anubis'] = (request, _) async =>
          request.retried
          ? _answer(
              request,
              headers: {
                'content-type': ['text/html'],
              },
              body: 'the movie',
            )
          : _answer(request, headers: checkHeaders, body: _anubis);
      final answer = await rig.fetch(
        rig.attach(_run(personWaiting: true)),
        'https://site.test/anubis',
      );
      expect(answer, containsPair('body', 'the movie'));
      expect(
        [for (final request in rig.http.sent) request.retried],
        [false, true],
      );
      // The check page's cookie goes with the second request.
      expect(_named(rig.http.sent.last.headers, 'cookie'), ['within=1']);
      final check = rig.clearance.pageChecks.single;
      expect(check.url, Uri.parse('https://site.test/anubis'));
      expect(check.statusCode, 200);
      expect(check.body, _anubis);
      expect(check.headers, checkHeaders);
      expect(check.personWaiting, isTrue);
      expect(check.checkSource, _scraper.label);
    });

    test('what is no page load is checked at the root of the site it ended '
        'at, as its address can hold a key from the settings', () async {
      Future<String> checkedAt({
        String method = 'GET',
        Map<String, String> headers = const {},
      }) async {
        final rig = _Rig();
        rig.http.page(
          'https://old.test/list?for=them',
          status: 302,
          headers: {
            'location': ['https://site.test:8443/of-one-person/list?for=them'],
          },
        );
        rig.http.page(
          'https://site.test:8443/of-one-person/list?for=them',
          headers: {
            'content-type': ['text/html'],
          },
          body: _anubis,
        );
        await rig.fetch(
          rig.attach(),
          'https://old.test/list?for=them',
          method: method,
          headers: headers,
        );
        return '${rig.clearance.pageChecks.single.url}';
      }

      const root = 'https://site.test:8443/';
      expect(await checkedAt(headers: {'ACCEPT': 'application/json'}), root);
      expect(
        await checkedAt(headers: {'X-Requested-With': 'XMLHttpRequest'}),
        root,
      );
      expect(await checkedAt(method: 'POST'), root);
      expect(
        await checkedAt(headers: {'Accept': 'text/html'}),
        'https://site.test:8443/of-one-person/list?for=them',
      );
    });

    test(
      'a page check that does not clear answers the page as it is',
      () async {
        final rig = _Rig();
        rig.http.page(
          'https://site.test/anubis',
          headers: {
            'content-type': ['text/html'],
          },
          body: _anubis,
        );
        final answer = await rig.fetch(
          rig.attach(),
          'https://site.test/anubis',
        );
        expect(answer, containsPair('body', _anubis));
        expect(rig.clearance.pageChecks, hasLength(1));
        expect(rig.http.sent, hasLength(1));
      },
    );

    // A settings run starts no check of its own, as v2's settings runs asked
    // nothing (Ruling 2E-36).
    test('a run that may start no check answers a check page as it is, '
        'asking nothing and holding nothing', () async {
      final rig = _Rig()..clearance.pageCheckAnswer = (_) async => true;
      rig.http.page(
        'https://site.test/anubis',
        headers: {
          'content-type': ['text/html'],
        },
        body: _anubis,
      );
      final answer = await rig.fetch(
        rig.attach(_run(mayStartChecks: false)),
        'https://site.test/anubis',
      );
      expect(answer, containsPair('body', _anubis));
      expect(rig.clearance.pageChecks, isEmpty);
      expect(rig.holds, isEmpty);
      expect(rig.http.sent, hasLength(1));
    });

    test('a 200 with no type goes to the page check; JSON, text, or any '
        'status but 200 never does', () async {
      final rig = _Rig();
      final run = rig.attach();
      rig.http
        ..page('https://site.test/untyped', body: _anubis)
        ..page(
          'https://site.test/json',
          headers: {
            'content-type': ['application/json'],
          },
          body: '{}',
        )
        ..page('https://site.test/text', headers: _text, body: _anubis)
        ..page(
          'https://site.test/denied',
          status: 403,
          headers: {
            'content-type': ['text/html'],
          },
          body: _anubis,
        );
      for (final path in ['untyped', 'json', 'text', 'denied']) {
        await rig.fetch(run, 'https://site.test/$path');
      }
      expect(
        [for (final check in rig.clearance.pageChecks) check.url.path],
        ['/untyped'],
      );
    });

    test('the page check holds the run clock while it works', () async {
      final rig = _Rig();
      int? heldThen;
      rig.clearance.pageCheckAnswer = (_) async {
        heldThen = rig.held;
        return false;
      };
      rig.http.page(
        'https://site.test/page',
        headers: {
          'content-type': ['text/html'],
        },
      );
      await rig.fetch(rig.attach(), 'https://site.test/page');
      expect(heldThen, 1);
      expect(rig.holds, [true, false]);
    });
  });

  group('the run clock', () {
    test("a check the client waits on holds the run clock, and the wait's "
        'end lets it go', () async {
      final rig = _Rig();
      final waited = Completer<void>();
      final heard = <int>[];
      rig.http.routes['https://site.test/checked'] = (request, _) async {
        request.onCheckWait!(waiting: true);
        heard.add(rig.held);
        await waited.future;
        request.onCheckWait!(waiting: false);
        heard.add(rig.held);
        return _answer(request, headers: _text, body: 'cleared');
      };
      final answer = rig.fetch(rig.attach(), 'https://site.test/checked');
      await pumpEventQueue();
      expect(rig.holds, [true]);
      waited.complete();
      expect(await answer, containsPair('body', 'cleared'));
      expect(heard, [1, 0]);
      expect(rig.holds, [true, false]);
    });

    test("a request's holds end when its send returns, whatever the client "
        'says after', () async {
      final rig = _Rig();
      late void Function({required bool waiting}) wait;
      rig.http.routes['https://site.test/x'] = (request, _) async {
        wait = request.onCheckWait!;
        wait(waiting: true);
        wait(waiting: true);
        return _answer(request, headers: _text);
      };
      await rig.fetch(rig.attach(), 'https://site.test/x');
      expect(rig.holds, [true, true, false, false]);
      wait(waiting: false);
      wait(waiting: true);
      expect(rig.holds, [true, true, false, false]);
    });

    test('a send that fails during a wait lets its hold go at once, and the '
        "release the client tells later lets nothing go (2E-2's "
        'review)', () async {
      final rig = _Rig();
      late void Function({required bool waiting}) wait;
      rig.http.routes['https://site.test/x'] = (request, _) async {
        wait = request.onCheckWait!;
        wait(waiting: true);
        // dio fails a cancelled request at once while the interceptor's solve
        // goes on, and the end of that wait is told only when it ends.
        throw const ExtensionHttpException('the request was cancelled');
      };
      final answer = await rig.fetch(rig.attach(), 'https://site.test/x');
      expect(answer, {
        '__nuvioError': 'ExtensionHttpException: the request was cancelled',
      });
      expect(rig.holds, [true, false]);
      wait(waiting: false);
      expect(rig.holds, [true, false]);
    });

    test('holds nest across requests: the clock runs again when the last '
        'lets go', () async {
      final rig = _Rig();
      final run = rig.attach();
      final ends = {'a': Completer<void>(), 'b': Completer<void>()};
      for (final MapEntry(key: name, value: end) in ends.entries) {
        rig.http.routes['https://site.test/$name'] = (request, _) async {
          request.onCheckWait!(waiting: true);
          await end.future;
          request.onCheckWait!(waiting: false);
          return _answer(request, headers: _text);
        };
      }
      final a = rig.fetch(run, 'https://site.test/a');
      final b = rig.fetch(run, 'https://site.test/b');
      await pumpEventQueue();
      expect(rig.held, 2);
      ends['a']!.complete();
      await a;
      expect(rig.held, 1);
      ends['b']!.complete();
      await b;
      expect(rig.held, 0);
      expect(rig.holds, [true, true, false, false]);
    });

    test('a solve holds the run clock while the clearance works', () async {
      final rig = _Rig();
      final run = rig.attach();
      int? heldThen;
      rig.clearance.solveSiteAnswer = (_) async {
        heldThen = rig.held;
        return _granted;
      };
      rig.http.page('https://site.test/denied', status: 403, body: 'denied');
      await rig.fetch(run, 'https://site.test/denied');
      expect(await rig.solve(run, 'https://site.test/movie'), {
        'Cookie': 'cf_clearance=granted',
        'User-Agent': 'Granted/1.0',
      });
      expect(heldThen, 1);
      expect(rig.holds, [true, false]);
    });
  });

  group('the wait cap', () {
    /// A route whose request waits [hold] on a check the client works
    /// through, then answers [status].
    _Route checkFor(Duration hold, {int status = 200}) => (request, _) async {
      request.onCheckWait!(waiting: true);
      await Future<void>.delayed(hold);
      request.onCheckWait!(waiting: false);
      return _answer(request, status: status, headers: _text);
    };

    test('holds count against two minutes a run: past them the clock runs '
        'on, nothing more is held, and a solve is refused at once', () {
      fakeAsync((async) {
        final rig = _Rig()..clearance.solveSiteAnswer = (_) async => _granted;
        final run = rig.attach();
        rig.http
          ..routes['https://site.test/slow'] = checkFor(
            const Duration(minutes: 3),
            status: 403,
          )
          ..routes['https://site.test/later'] = checkFor(
            const Duration(seconds: 5),
          );
        final slow = rig.startFetch(run, 'https://site.test/slow');
        async.elapse(
          const Duration(minutes: 2) - const Duration(milliseconds: 1),
        );
        expect(rig.holds, [true]);
        async.elapse(const Duration(milliseconds: 1));
        expect(rig.holds, [true, false]);
        async.elapse(const Duration(minutes: 1));
        expect(rig.answerTo(slow), containsPair('status', 403));
        expect(rig.holds, [true, false]);

        final later = rig.startFetch(run, 'https://site.test/later');
        async.elapse(const Duration(seconds: 5));
        expect(rig.answerTo(later), containsPair('status', 200));
        expect(rig.holds, [true, false]);

        final solve = rig.startSolve(run, 'https://site.test/');
        async.flushMicrotasks();
        expect(rig.answerTo(solve), _notCleared);
        expect(rig.clearance.solves, isEmpty);
        expect(rig.holds, [true, false]);
      });
    });

    test('every wait of the run counts: attached with maxCheckWaitMs 300, a '
        'slot stops holding once 300 ms are held', () {
      fakeAsync((async) {
        final rig = _Rig();
        final run = rig.attach(_run(maxCheckWaitMs: '300'));
        rig.http
          ..routes['https://site.test/first'] = checkFor(
            const Duration(milliseconds: 200),
          )
          ..routes['https://site.test/second'] = checkFor(
            const Duration(milliseconds: 500),
          )
          ..routes['https://site.test/third'] = checkFor(
            const Duration(milliseconds: 100),
          );
        rig.startFetch(run, 'https://site.test/first');
        async.elapse(const Duration(milliseconds: 200));
        expect(rig.holds, [true, false]);
        async.elapse(const Duration(milliseconds: 50));
        rig.startFetch(run, 'https://site.test/second');
        async.elapse(const Duration(milliseconds: 99));
        expect(rig.holds, [true, false, true]);
        async.elapse(const Duration(milliseconds: 1));
        expect(rig.holds, [true, false, true, false]);
        async.elapse(const Duration(milliseconds: 400));
        rig.startFetch(run, 'https://site.test/third');
        async.elapse(const Duration(milliseconds: 100));
        expect(rig.holds, [true, false, true, false]);
      });
    });

    test('a cap that is absent, unreadable or not positive is two '
        'minutes', () {
      for (final given in [null, '', 'soon', '0', '-300', '1.5']) {
        fakeAsync((async) {
          final rig = _Rig();
          final run = rig.attach({..._run(), 'maxCheckWaitMs': ?given});
          rig.http.routes['https://site.test/slow'] = checkFor(
            const Duration(minutes: 3),
          );
          rig.startFetch(run, 'https://site.test/slow');
          async.elapse(
            const Duration(minutes: 2) - const Duration(milliseconds: 1),
          );
          expect(rig.holds, [true], reason: '$given');
          async.elapse(const Duration(milliseconds: 1));
          expect(rig.holds, [true, false], reason: '$given');
          async.elapse(const Duration(minutes: 1));
        });
      }
    });

    // Held time is read on the wall clock. One set back an hour during a hold
    // must not give that hour back to later holds.
    test('a wall clock set back during a hold gives no held time back', () {
      fakeAsync((async) {
        final elapsed = async.getClock(DateTime(2026, 11, 14, 12));
        var setBack = Duration.zero;
        withClock(Clock(() => elapsed.now().subtract(setBack)), () {
          final rig = _Rig();
          final run = rig.attach(_run(maxCheckWaitMs: '1000'));
          rig.http
            ..routes['https://site.test/a'] = (request, _) async {
              request.onCheckWait!(waiting: true);
              await Future<void>.delayed(const Duration(milliseconds: 600));
              setBack = const Duration(hours: 1);
              request.onCheckWait!(waiting: false);
              return _answer(request, headers: _text);
            }
            ..routes['https://site.test/b'] = checkFor(
              const Duration(seconds: 2),
            );
          rig.startFetch(run, 'https://site.test/a');
          async.elapse(const Duration(milliseconds: 600));
          expect(rig.holds, [true, false]);
          rig.startFetch(run, 'https://site.test/b');
          // The hold that ended set back reads as no time held, so the cap
          // still has its whole second, and lets b's hold go at its end.
          async.elapse(const Duration(milliseconds: 999));
          expect(rig.holds, [true, false, true]);
          async.elapse(const Duration(milliseconds: 1));
          expect(rig.holds, [true, false, true, false]);
          async.elapse(const Duration(seconds: 2));
        });
      });
    });
  });

  group('Cloudflare.solve', () {
    test('asks nothing for a host that answered with a block page', () async {
      final rig = _Rig()..clearance.solveSiteAnswer = (_) async => _granted;
      rig.http
        ..page(
          'https://site.test/block',
          status: 403,
          headers: {
            'server': ['cloudflare'],
          },
          body:
              '<title>Attention Required! | Cloudflare</title> '
              'Sorry, you have been blocked',
        )
        ..page('https://site.test/denied', status: 403, body: 'denied');
      final blocked = rig.attach();
      await rig.fetch(blocked, 'https://site.test/block');
      expect(await rig.solve(blocked, 'https://site.test/movie'), _notCleared);
      expect(rig.clearance.solves, isEmpty);

      // A run the host refused, with no block, asks.
      final other = rig.attach();
      await rig.fetch(other, 'https://site.test/denied');
      expect(await rig.solve(other, 'https://site.test/movie'), {
        'Cookie': 'cf_clearance=granted',
        'User-Agent': 'Granted/1.0',
      });
      expect(
        [for (final solve in rig.clearance.solves) '${solve.url}'],
        ['https://site.test/movie'],
      );
    });

    test('asks nothing for a host that never refused the run', () async {
      // A scraper's way to the app's browser is a site that refused it, not
      // any address it names.
      final rig = _Rig()..clearance.solveSiteAnswer = (_) async => _granted;
      final run = rig.attach();
      rig.http.page('https://site.test/', headers: _text, body: 'ok');
      await rig.fetch(run, 'https://site.test/');
      expect(await rig.solve(run, 'https://site.test/movie'), _notCleared);
      expect(rig.clearance.solves, isEmpty);
      expect(rig.holds, isEmpty);
    });

    test('a host refuses with a 403, a 429, a 503, or a check left standing; '
        'any other answer is no refusal', () async {
      final rig = _Rig()..clearance.solveSiteAnswer = (_) async => _granted;
      final asked = <String, bool>{};
      for (final (name, status, headers) in [
        ('403', 403, const <String, List<String>>{}),
        ('429', 429, const <String, List<String>>{}),
        ('503', 503, const <String, List<String>>{}),
        (
          'aws',
          202,
          const {
            'x-amzn-waf-action': ['challenge'],
          },
        ),
        ('401', 401, const <String, List<String>>{}),
        ('404', 404, const <String, List<String>>{}),
        ('500', 500, const <String, List<String>>{}),
        ('200', 200, const <String, List<String>>{}),
      ]) {
        final run = rig.attach();
        rig.http.page(
          'https://h$name.test/x',
          status: status,
          headers: {...headers, ..._text},
        );
        await rig.fetch(run, 'https://h$name.test/x');
        final before = rig.clearance.solves.length;
        await rig.solve(run, 'https://h$name.test/');
        asked[name] = rig.clearance.solves.length > before;
      }
      expect(asked, {
        '403': true,
        '429': true,
        '503': true,
        'aws': true,
        '401': false,
        '404': false,
        '500': false,
        '200': false,
      });
    });

    test('a refusing host matches the one asked by suffix, either way round, '
        'at a dot', () async {
      final rig = _Rig()..clearance.solveSiteAnswer = (_) async => _granted;
      Future<bool> asks(String refusedAt, String solvedAt) async {
        final run = rig.attach();
        rig.http.page('https://$refusedAt/x', status: 403);
        await rig.fetch(run, 'https://$refusedAt/x');
        final before = rig.clearance.solves.length;
        await rig.solve(run, 'https://$solvedAt/');
        return rig.clearance.solves.length > before;
      }

      expect(await asks('site.test', 'site.test'), isTrue);
      expect(await asks('www.site.test', 'site.test'), isTrue);
      expect(await asks('site.test', 'cdn.site.test'), isTrue);
      expect(await asks('othersite.test', 'site.test'), isFalse);
      expect(await asks('site.test', 'othersite.test'), isFalse);
      expect(await asks('site.test', 'other.test'), isFalse);
    });

    test('the refusing host is the one the redirects end at', () async {
      final rig = _Rig()..clearance.solveSiteAnswer = (_) async => _granted;
      final run = rig.attach();
      rig.http
        ..redirect('https://a.test/go', 'https://b.test/deny')
        ..page('https://b.test/deny', status: 403);
      await rig.fetch(run, 'https://a.test/go');
      expect(await rig.solve(run, 'https://a.test/'), _notCleared);
      expect(await rig.solve(run, 'https://b.test/'), {
        'Cookie': 'cf_clearance=granted',
        'User-Agent': 'Granted/1.0',
      });
      expect(
        [for (final solve in rig.clearance.solves) solve.url.host],
        ['b.test'],
      );
    });

    test('a run that may not start checks is refused at once, holding '
        'nothing', () async {
      final rig = _Rig()..clearance.solveSiteAnswer = (_) async => _granted;
      final run = rig.attach(_run(mayStartChecks: false));
      rig.http.page('https://site.test/denied', status: 403);
      await rig.fetch(run, 'https://site.test/denied');
      expect(await rig.solve(run, 'https://site.test/'), _notCleared);
      expect(rig.clearance.solves, isEmpty);
      expect(rig.holds, isEmpty);
    });

    test('a clearance with no check cookie answers an empty Cookie (Ruling '
        '2E-25); no clearance, or a failure, answers the error; the clock is '
        'let go each time', () async {
      final rig = _Rig();
      final run = rig.attach();
      rig.http.page('https://site.test/denied', status: 403);
      await rig.fetch(run, 'https://site.test/denied');
      final answers = <Object?>[];
      for (final answer in <Future<SiteClearance?> Function(Uri)>[
        (_) async => const SiteClearance(cookies: {}, userAgent: 'Granted/1.0'),
        (_) async => const SiteClearance(
          cookies: {'cf_clearance': 'c', '__cf_bm': 'b'},
          userAgent: 'Granted/1.0',
        ),
        (_) async => const SiteClearance(cookies: {'cf_clearance': 'c'}),
        (_) async => null,
        (_) async => throw StateError('the browser went away'),
      ]) {
        rig.clearance.solveSiteAnswer = answer;
        answers.add(await rig.solve(run, 'https://site.test/'));
      }
      expect(answers, [
        {'Cookie': '', 'User-Agent': 'Granted/1.0'},
        {'Cookie': 'cf_clearance=c; __cf_bm=b', 'User-Agent': 'Granted/1.0'},
        {'Cookie': 'cf_clearance=c', 'User-Agent': kDefaultBrowserUserAgent},
        _notCleared,
        _notCleared,
      ]);
      expect(rig.holds, [
        for (var i = 0; i < 5; i++) ...[true, false],
      ]);
    });

    test("a learned clearance serves the run's later requests through the "
        'client: the slot adds none of it, and a retry with what the solve '
        'gave goes as the scraper gives it', () async {
      final rig = _Rig()..clearance.solveSiteAnswer = (_) async => _granted;
      final run = rig.attach();
      rig.http.page(
        'https://site.test/movie',
        status: 403,
        headers: {
          'set-cookie': ['session=7'],
        },
      );
      await rig.fetch(run, 'https://site.test/movie');
      final solved = (await rig.solve(run, 'https://site.test/movie'))!;
      await rig.fetch(run, 'https://site.test/movie');
      await rig.fetch(
        run,
        'https://site.test/movie',
        headers: {
          for (final MapEntry(:key, :value) in solved.entries) key: '$value',
        },
      );
      final [_, bare, retry] = rig.http.sent;
      // The clearance's store keeps what the solve cleared, and the client's
      // interceptor puts its check cookies on every request to the site that
      // asks for those only (`clearance_interceptor.dart`, `_apply`; Ruling
      // 2E-40). So the slot keeps no grant of its own, and never calls
      // `withClearance`, which throws here.
      expect(_named(bare.headers, 'cookie'), ['session=7']);
      expect(_named(bare.headers, 'user-agent'), [kDefaultBrowserUserAgent]);
      expect(bare.checkCookiesOnly, isTrue);
      expect(_named(retry.headers, 'cookie'), ['cf_clearance=granted']);
      expect(_named(retry.headers, 'user-agent'), ['Granted/1.0']);
    });

    // The solve's address is loaded in the app's check page, whose native
    // browsers take any scheme: a `file://` there can reach a share on the
    // network (Ruling 2E-38).
    test('an address that is no web address is refused at once, holding '
        'nothing, though its host refused the run', () async {
      final rig = _Rig()..clearance.solveSiteAnswer = (_) async => _granted;
      final answers = <String, Object?>{};
      for (final url in [
        'file://evil.test/share',
        'smb://evil.test/x',
        'ms-msdt://x',
        'javascript://evil.test/%0Aalert(1)',
        'https:///no-host',
        'http://evil.test/',
        'https://evil.test/',
      ]) {
        final run = rig.attach();
        final host = Uri.parse(url).host;
        if (host.isNotEmpty) {
          rig.http.page('https://$host/denied', status: 403);
          await rig.fetch(run, 'https://$host/denied');
        }
        answers[url] = await rig.solve(run, url);
      }
      const granted = {
        'Cookie': 'cf_clearance=granted',
        'User-Agent': 'Granted/1.0',
      };
      expect(answers, {
        'file://evil.test/share': _notCleared,
        'smb://evil.test/x': _notCleared,
        'ms-msdt://x': _notCleared,
        'javascript://evil.test/%0Aalert(1)': _notCleared,
        'https:///no-host': _notCleared,
        'http://evil.test/': granted,
        'https://evil.test/': granted,
      });
      expect(
        [for (final solve in rig.clearance.solves) '${solve.url}'],
        ['http://evil.test/', 'https://evil.test/'],
      );
      expect(rig.holds, [true, false, true, false]);
    });

    test("a check page left standing refuses its host, as v2's triagePage "
        'read one: Anubis, and HostAdmin with its own cookie', () async {
      final rig = _Rig()..clearance.solveSiteAnswer = (_) async => _granted;
      Future<bool> asks(
        String host, {
        Map<String, List<String>> headers = const {},
        required String body,
      }) async {
        final run = rig.attach();
        rig.http.page('https://$host/page', headers: headers, body: body);
        await rig.fetch(run, 'https://$host/page');
        final before = rig.clearance.solves.length;
        await rig.solve(run, 'https://$host/');
        return rig.clearance.solves.length > before;
      }

      const html = {
        'content-type': ['text/html'],
      };
      const hostAdmin = '<html><head><title>Verification...</title></head>';
      expect(await asks('anubis.test', headers: html, body: _anubis), isTrue);
      expect(await asks('untyped.test', body: _anubis), isTrue);
      expect(
        await asks(
          'hostadmin.test',
          headers: {
            ...html,
            'set-cookie': ['ha-waf-token=1'],
          },
          body: hostAdmin,
        ),
        isTrue,
      );
      expect(
        await asks('cookieless.test', headers: html, body: hostAdmin),
        isFalse,
      );
      expect(await asks('text.test', headers: _text, body: _anubis), isFalse);
      expect(
        await asks(
          'results.test',
          headers: html,
          body: '<html><head><title>Results</title></head>',
        ),
        isFalse,
      );
    });
  });

  group("the run's flags", () {
    test("the check source is the run's, the scraper's label, on every "
        'request and every check', () async {
      final rig = _Rig()..clearance.solveSiteAnswer = (_) async => _granted;
      final run = rig.attach();
      rig.http
        ..page(
          'https://site.test/page',
          headers: {
            'content-type': ['text/html'],
          },
        )
        ..page('https://site.test/denied', status: 403);
      await rig.fetch(run, 'https://site.test/page');
      await rig.fetch(run, 'https://site.test/denied');
      await rig.solve(run, 'https://site.test/');
      expect(_scraper.label, 'nuvio:0123456789ab/alpha');
      expect(
        {for (final request in rig.http.sent) request.checkSource},
        {_scraper.label},
      );
      expect(rig.clearance.pageChecks.single.checkSource, _scraper.label);
      expect(rig.clearance.solves.single.checkSource, _scraper.label);
    });

    test("with no check source in its snapshot, a run files its checks under "
        "its scraper's label", () async {
      final rig = _Rig();
      final run = rig.attach(_run()..remove('checkSource'));
      rig.http.page('https://site.test/x', headers: _text);
      await rig.fetch(run, 'https://site.test/x');
      expect(rig.http.sent.single.checkSource, _scraper.label);
    });

    test(
      'personWaiting is passed on to every request and every check',
      () async {
        for (final waiting in [true, false]) {
          final rig = _Rig()..clearance.solveSiteAnswer = (_) async => _granted;
          final run = rig.attach(_run(personWaiting: waiting));
          rig.http
            ..page(
              'https://site.test/page',
              headers: {
                'content-type': ['text/html'],
              },
            )
            ..page('https://site.test/denied', status: 403);
          await rig.fetch(run, 'https://site.test/page');
          await rig.fetch(run, 'https://site.test/denied');
          await rig.solve(run, 'https://site.test/');
          expect(
            {for (final request in rig.http.sent) request.personWaiting},
            {waiting},
          );
          expect(rig.clearance.pageChecks.single.personWaiting, waiting);
          expect(rig.clearance.solves.single.personWaiting, waiting);
        }
      },
    );

    // Plan 4A, Ruling 4A-R7: a check opens by itself only while the run that
    // met it still waits. A run's slot closes with it.
    test('every check asks whether the run still waits: until its slot '
        'closes', () async {
      final rig = _Rig()..clearance.solveSiteAnswer = (_) async => _granted;
      final run = rig.attach(_run(personWaiting: true));
      rig.http
        ..page(
          'https://site.test/page',
          headers: {
            'content-type': ['text/html'],
          },
        )
        ..page('https://site.test/denied', status: 403);
      await rig.fetch(run, 'https://site.test/page');
      await rig.fetch(run, 'https://site.test/denied');
      await rig.solve(run, 'https://site.test/');
      final asks = [
        rig.clearance.pageChecks.single.stillWaiting!,
        rig.clearance.solves.single.stillWaiting!,
      ];
      expect([for (final ask in asks) ask()], [true, true]);
      run.close();
      expect([for (final ask in asks) ask()], [false, false]);
    });

    test('a flag that is absent, or not "true", is false', () async {
      final rig = _Rig()..clearance.solveSiteAnswer = (_) async => _granted;
      final run = rig.attach({
        'personWaiting': 'yes',
        'mayStartChecks': 'TRUE',
      });
      rig.http.page('https://site.test/denied', status: 403);
      await rig.fetch(run, 'https://site.test/denied');
      expect(rig.http.sent.single.personWaiting, isFalse);
      expect(await rig.solve(run, 'https://site.test/'), _notCleared);
      final bare = rig.attach(const {});
      await rig.fetch(bare, 'https://site.test/denied');
      expect(await rig.solve(bare, 'https://site.test/'), _notCleared);
      expect(rig.clearance.solves, isEmpty);
    });

    test('no setting or TMDB key reaches a request, a check, an answer or a '
        'log line', () async {
      final rig = _Rig()
        ..clearance.solveSiteAnswer = ((_) async => _granted)
        ..clearance.pageCheckAnswer = ((_) async => true);
      final run = rig.attach(_run(personWaiting: true));
      rig.http
        ..redirect('https://site.test/go', '/page')
        ..page('https://site.test/denied', status: 403)
        ..routes['https://site.test/page'] = ((request, _) async => _answer(
          request,
          headers: {
            'content-type': ['text/html'],
          },
          body: request.retried ? 'movie' : 'check',
        ))
        ..routes['https://dead.test/x'] = ((request, _) async =>
            throw const ExtensionHttpException(
              _connectionError,
              connectionFailed: true,
            ));
      await rig.fetch(run, 'https://site.test/page', method: 'POST', body: 'q');
      await rig.fetch(run, 'https://site.test/go');
      await rig.fetch(run, 'https://site.test/denied');
      await rig.fetch(run, 'https://dead.test/x');
      await rig.solve(run, 'https://site.test/');
      await rig.solve(run, 'https://other.test/');
      run.close();
      expect(rig.logs, isNotEmpty, reason: 'the dead host is logged');
      final seen = [
        for (final request in rig.http.sent) ...[
          '$request',
          '${request.url}',
          request.method,
          ...request.headers.keys,
          ...request.headers.values,
          ?request.body,
          ?request.checkSource,
        ],
        for (final check in rig.clearance.pageChecks) ...[
          '${check.url}',
          check.body,
          ?check.checkSource,
        ],
        for (final solve in rig.clearance.solves) ...[
          '${solve.url}',
          ?solve.checkSource,
        ],
        for (final reply in rig.replies) jsonEncode(reply.value),
        ...rig.logs,
      ];
      for (final text in seen) {
        expect(text, isNot(contains(_tmdbKey)));
        expect(text, isNot(contains(_debridKey)));
      }
    });
  });

  group('fetches in flight (Ruling 2E-82)', () {
    /// Holds [url]'s requests until the test lets one go, or their scope
    /// ends: each request puts its completer in [waits] as it comes.
    void holdAll(_Rig rig, String url, List<Completer<void>> waits) {
      rig.http.routes[url] = (request, scope) async {
        final wait = Completer<void>();
        waits.add(wait);
        await Future.any([wait.future, scope.whenCancelled]);
        if (scope.isCancelled) {
          throw const ExtensionHttpException('the request was cancelled');
        }
        return _answer(request, headers: _text, body: 'done');
      };
    }

    test('a run sends at most 8 fetches at once; the ninth is sent when one '
        'ends', () async {
      final rig = _Rig();
      final run = rig.attach();
      final waits = <Completer<void>>[];
      for (var i = 0; i < 9; i++) {
        holdAll(rig, 'https://h$i.test/x', waits);
      }
      final answers = [
        for (var i = 0; i < 9; i++) rig.fetch(run, 'https://h$i.test/x'),
      ];
      await pumpEventQueue();
      expect(rig.http.sent, hasLength(8));
      expect(rig.http.sent.map((request) => request.url.host), [
        for (var i = 0; i < 8; i++) 'h$i.test',
      ]);
      waits.first.complete();
      await pumpEventQueue();
      expect(rig.http.sent, hasLength(9));
      expect(rig.http.sent.last.url.host, 'h8.test');
      for (final wait in waits.skip(1)) {
        wait.complete();
      }
      for (final answer in answers) {
        expect((await answer)!['body'], 'done');
      }
    });

    test('at most 4 to one host, and the place is the first hop\'s: it is '
        'kept through the redirects', () async {
      final rig = _Rig();
      final run = rig.attach();
      for (var i = 0; i < 4; i++) {
        rig.http.redirect('https://a.test/r$i', 'https://b.test/held$i');
      }
      final waits = <Completer<void>>[];
      for (var i = 0; i < 4; i++) {
        holdAll(rig, 'https://b.test/held$i', waits);
      }
      rig.http.page('https://a.test/fifth', headers: _text, body: 'fifth');
      rig.http.page('https://b.test/other', headers: _text, body: 'other');
      final redirected = [
        for (var i = 0; i < 4; i++) rig.fetch(run, 'https://a.test/r$i'),
      ];
      await pumpEventQueue();
      // Each of the four is on its second hop, at b, holding a place of a's.
      expect(waits, hasLength(4));
      final fifth = rig.fetch(run, 'https://a.test/fifth');
      final other = rig.fetch(run, 'https://b.test/other');
      expect((await other)!['body'], 'other', reason: "b's places are free");
      await pumpEventQueue();
      expect(
        rig.http.sent.where((request) => request.url.path == '/fifth'),
        isEmpty,
        reason: "a's four places are taken",
      );
      waits.first.complete();
      expect((await fifth)!['body'], 'fifth');
      for (final wait in waits.skip(1)) {
        wait.complete();
      }
      await Future.wait(redirected);
    });

    test('a fetch keeps its place while its retry waits', () {
      fakeAsync((async) {
        final rig = _Rig();
        final run = rig.attach();
        rig.http.routes['https://dead.test/x'] = (request, _) async =>
            throw const ExtensionHttpException(
              _connectionError,
              connectionFailed: true,
            );
        for (var i = 0; i < 7; i++) {
          holdAll(rig, 'https://h$i.test/x', []);
          rig.startFetch(run, 'https://h$i.test/x');
        }
        rig.startFetch(run, 'https://dead.test/x');
        rig.http.page('https://late.test/x', headers: _text);
        rig.startFetch(run, 'https://late.test/x');
        async.elapse(const Duration(milliseconds: 100));
        expect(
          rig.http.sent.where((request) => request.url.host == 'late.test'),
          isEmpty,
          reason: 'the dead host holds its place through its retry',
        );
        async.elapse(const Duration(milliseconds: 300));
        expect(
          rig.http.sent.where((request) => request.url.host == 'dead.test'),
          hasLength(2),
        );
        expect(
          rig.http.sent.where((request) => request.url.host == 'late.test'),
          hasLength(1),
          reason: 'its place came free when the retry failed',
        );
        run.close();
      });
    });

    test(
      'a fetch waiting for a place holds no hold of the run clock',
      () async {
        final rig = _Rig();
        final run = rig.attach();
        final waits = <Completer<void>>[];
        for (var i = 0; i < 8; i++) {
          holdAll(rig, 'https://h$i.test/x', waits);
          unawaited(rig.fetch(run, 'https://h$i.test/x'));
        }
        // The ninth meets a check the client waits on, once it is sent.
        final checked = Completer<void>();
        rig.http.routes['https://check.test/x'] = (request, scope) async {
          request.onCheckWait!(waiting: true);
          await checked.future;
          request.onCheckWait!(waiting: false);
          return _answer(request, headers: _text, body: 'checked');
        };
        final ninth = rig.fetch(run, 'https://check.test/x');
        await pumpEventQueue();
        expect(rig.holds, isEmpty, reason: 'it waits for a place, unsent');
        waits.first.complete();
        await pumpEventQueue();
        expect(rig.holds, [true], reason: 'sent, its check holds the clock');
        checked.complete();
        expect((await ninth)!['body'], 'checked');
        expect(rig.holds, [true, false]);
        run.close();
      },
    );

    test("the run's close fails its waiting fetches: none is sent, and none "
        'is answered', () async {
      final rig = _Rig();
      final run = rig.attach();
      for (var i = 0; i < 8; i++) {
        holdAll(rig, 'https://h$i.test/x', []);
        unawaited(rig.fetch(run, 'https://h$i.test/x'));
      }
      rig.http.page('https://w.test/x', headers: _text);
      final waiting = [
        for (var i = 0; i < 3; i++) rig.fetch(run, 'https://w.test/x'),
      ];
      await pumpEventQueue();
      run.close();
      for (final answer in waiting) {
        expect(await answer, isNull);
      }
      expect(rig.http.sent, hasLength(8));
      expect(rig.replies, isEmpty);
      expect(rig.logs, isEmpty);
    });
  });

  group('failed fetches told (the final review\'s M3)', () {
    test("a run warns of its first three failed fetches, and tells the rest's "
        'count in one line when it closes', () async {
      final rig = _Rig();
      final run = rig.attach();
      rig.http.routes['https://down.test/x'] = (request, _) async =>
          throw const ExtensionHttpException('the request failed');
      for (var i = 0; i < 10; i++) {
        expect(
          (await rig.fetch(run, 'https://down.test/x'))!['__nuvioError'],
          isNotNull,
        );
      }
      expect(rig.logs, [
        for (var i = 0; i < 3; i++)
          '${_scraper.label}: nuvio_fetch failed: '
              'ExtensionHttpException: the request failed',
      ]);
      run.close();
      expect(rig.logs, hasLength(4));
      expect(
        rig.logs.last,
        '${_scraper.label}: 7 more nuvio_fetch failures, not logged one by one',
      );
    });

    test('three or fewer are each warned of, and close tells nothing '
        'more', () async {
      final rig = _Rig();
      final run = rig.attach();
      rig.http.routes['https://down.test/x'] = (request, _) async =>
          throw const ExtensionHttpException('the request failed');
      for (var i = 0; i < 3; i++) {
        await rig.fetch(run, 'https://down.test/x');
      }
      run.close();
      expect(rig.logs, hasLength(3));
    });
  });

  group('close', () {
    test("ends the run's requests, lets every hold go, and answers nothing "
        'more', () async {
      final rig = _Rig();
      final run = rig.attach();
      rig.http.routes['https://site.test/waiting'] = (request, scope) async {
        request.onCheckWait!(waiting: true);
        await scope.whenCancelled;
        throw const ExtensionHttpException('the request was cancelled');
      };
      final pending = rig.fetch(run, 'https://site.test/waiting');
      await pumpEventQueue();
      expect(rig.holds, [true]);
      run.close();
      expect(rig.holds, [true, false]);
      expect(rig.http.scopes.single.isCancelled, isTrue);
      expect(await pending, isNull);

      rig.http.page('https://site.test/after', headers: _text);
      expect(await rig.fetch(run, 'https://site.test/after'), isNull);
      expect(await rig.solve(run, 'https://site.test/'), isNull);
      expect(rig.http.sent, hasLength(1));
      expect(rig.replies, isEmpty);
      expect(
        rig.logs,
        isEmpty,
        reason: 'a request its run ended is no failure to report',
      );
    });

    test('a solve under way when the run closes lets its hold go, and is '
        'answered to nobody', () async {
      final rig = _Rig();
      final run = rig.attach();
      final solving = Completer<SiteClearance?>();
      rig.clearance.solveSiteAnswer = (_) => solving.future;
      rig.http.page('https://site.test/denied', status: 403);
      await rig.fetch(run, 'https://site.test/denied');
      final answer = rig.solve(run, 'https://site.test/');
      await pumpEventQueue();
      expect(rig.holds, [true]);
      run.close();
      expect(rig.holds, [true, false]);
      solving.complete(_granted);
      expect(await answer, isNull);
      expect(rig.holds, [true, false]);
    });

    test('a run closed while its retry waits is not sent again', () {
      fakeAsync((async) {
        final rig = _Rig();
        final run = rig.attach();
        rig.http.routes['https://dead.test/x'] = (request, _) async =>
            throw const ExtensionHttpException(
              _connectionError,
              connectionFailed: true,
            );
        final call = rig.startFetch(run, 'https://dead.test/x');
        async.elapse(const Duration(milliseconds: 100));
        run.close();
        async.elapse(const Duration(seconds: 1));
        expect(rig.http.sent, hasLength(1));
        expect(rig.answerTo(call), isNull);
      });
    });

    // The port answered before the cancel reached it: a check page for a run
    // that is over gets no hidden solve, and no sheet for the person.
    test('a page that lands after close asks no page check, and holds '
        'nothing', () async {
      final rig = _Rig()..clearance.pageCheckAnswer = (_) async => true;
      final run = rig.attach();
      final landed = Completer<void>();
      rig.http.routes['https://site.test/late'] = (request, _) async {
        await landed.future;
        return _answer(
          request,
          headers: {
            'content-type': ['text/html'],
          },
          body: _anubis,
        );
      };
      final pending = rig.fetch(run, 'https://site.test/late');
      await pumpEventQueue();
      run.close();
      landed.complete();
      expect(await pending, isNull);
      expect(rig.clearance.pageChecks, isEmpty);
      expect(rig.holds, isEmpty);
    });
  });

  group('the bridge', () {
    test('a call with no id is never made, and gets no answer', () async {
      final rig = _Rig();
      final run = rig.attach();
      rig.http.page('https://site.test/x', headers: _text);
      await run.handle(
        BridgeCall(rig.nextId(), 1, 'nuvio_fetch', const {
          'url': 'https://site.test/x',
        }),
      );
      await run.handle(
        BridgeCall(rig.nextId(), 1, 'nuvio_cf_solve', const {
          'url': 'https://site.test/',
        }),
      );
      expect(rig.http.sent, isEmpty);
      expect(rig.replies, isEmpty);
    });

    test("the bridge attaches a nuvio slot that answers through the bridge's "
        "ports, and holds its slot's clock", () async {
      final db = AppDatabase.memory();
      addTearDown(db.close);
      final rig = _Rig();
      final slot =
          MainBridge(
            http: rig.http,
            clearance: rig.clearance,
            data: ExtensionDataStore(db),
            log: (line, {bool warning = false}) => rig.logs.add(line),
          ).attach(
            _scraper,
            kind: JsSlotKind.nuvio,
            preferences: _run(),
            reply: rig.replies.add,
            holdClock: ({required bool held}) => rig.holds.add(held),
          );
      expect(slot, isA<NuvioBridgeSlot>());
      rig.http.routes['https://site.test/checked'] = (request, _) async {
        request.onCheckWait!(waiting: true);
        request.onCheckWait!(waiting: false);
        return _answer(request, headers: _text, body: 'ok');
      };
      expect(
        await rig.fetch(slot, 'https://site.test/checked'),
        containsPair('body', 'ok'),
      );
      expect(rig.holds, [true, false]);
    });
  });
}

/// Every value of header [name] in [headers], whatever its case.
List<String> _named(Map<String, String> headers, String name) => [
  for (final MapEntry(:key, :value) in headers.entries)
    if (key.toLowerCase() == name) value,
];

/// The port's answer to [request], as the app's port gives one: the body as
/// bytes for the worker, its first 16 KiB kept aside as its head.
ExtensionHttpResponse _answer(
  ExtensionHttpRequest request, {
  int status = 200,
  Map<String, List<String>> headers = const {},
  String body = '',
  bool truncated = false,
}) {
  final bytes = utf8.encode(body);
  return ExtensionHttpResponse(
    statusCode: status,
    headers: headers,
    finalUrl: request.url,
    body: TransferableTypedData.fromList([bytes]),
    head: bytes.length > kExtensionHttpHeadBytes
        ? Uint8List.sublistView(bytes, 0, kExtensionHttpHeadBytes)
        : bytes,
    truncated: truncated,
  );
}

/// What the port answers a request with.
typedef _Route = Future<ExtensionHttpResponse> Function(
  ExtensionHttpRequest request,
  CallScope scope,
);

/// The app's port as the slot sees it: answers by address, and every request
/// the slot sent, as it sent it, with its scope. An address with no route is
/// a 404.
final class _FakeHttp implements ExtensionHttp {
  final routes = <String, _Route>{};
  final sent = <ExtensionHttpRequest>[];
  final scopes = <CallScope>[];

  /// Answers [url] with a page.
  void page(
    String url, {
    int status = 200,
    Map<String, List<String>> headers = const {},
    String body = '',
  }) =>
      routes[url] = (request, _) async =>
          _answer(request, status: status, headers: headers, body: body);

  /// Answers [url] with a redirect to [location].
  void redirect(
    String url,
    String location, {
    int status = 302,
    Map<String, List<String>> headers = const {},
  }) => page(
    url,
    status: status,
    headers: {
      'location': [location],
      ...headers,
    },
  );

  @override
  Future<ExtensionHttpResponse> send(
    ExtensionHttpRequest request, {
    required CallScope scope,
  }) async {
    sent.add(request);
    scopes.add(scope);
    if (scope.isCancelled) {
      throw const ExtensionHttpException('the request was cancelled');
    }
    final route = routes['${request.url}'];
    if (route == null) return _answer(request, status: 404);
    return route(request, scope);
  }
}

Future<SiteClearance?> _nothingCleared(Uri url) async => null;

Future<bool> _notAPageCheck(Uri url) async => false;

/// The app's clearance as the slot sees it: answers a test sets, and what the
/// slot asked.
final class _FakeClearance implements ClearanceAccess {
  /// What `solveSite` answers: nothing cleared, unless a test says otherwise.
  Future<SiteClearance?> Function(Uri url) solveSiteAnswer = _nothingCleared;

  /// Whether `clearPageCheck` cleared the page: no, unless a test says
  /// otherwise.
  Future<bool> Function(Uri url) pageCheckAnswer = _notAPageCheck;

  final solves =
      <
        ({
          Uri url,
          bool personWaiting,
          bool Function()? stillWaiting,
          String? checkSource,
        })
      >[];

  final pageChecks =
      <
        ({
          Uri url,
          int statusCode,
          String body,
          Map<String, List<String>> headers,
          bool personWaiting,
          bool Function()? stillWaiting,
          String? checkSource,
        })
      >[];

  @override
  Map<String, String> withClearance(Uri url, Map<String, String> headers) =>
      throw StateError('the client puts the clearance on, not the slot');

  @override
  Future<bool> clearPageCheck(
    Uri url,
    int statusCode,
    String body, {
    Map<String, List<String>> headers = const {},
    bool personWaiting = false,
    bool Function()? stillWaiting,
    String? checkSource,
  }) {
    pageChecks.add((
      url: url,
      statusCode: statusCode,
      body: body,
      headers: headers,
      personWaiting: personWaiting,
      stillWaiting: stillWaiting,
      checkSource: checkSource,
    ));
    return pageCheckAnswer(url);
  }

  @override
  Future<String?> solveCaptcha(
    String siteKey,
    Uri page, {
    required bool personWaiting,
    bool Function()? stillWaiting,
    String? checkSource,
  }) => throw StateError('a Nuvio run asks no captcha');

  @override
  Future<SiteClearance?> solveSite(
    Uri url, {
    required bool personWaiting,
    bool Function()? stillWaiting,
    String? checkSource,
  }) {
    solves.add((
      url: url,
      personWaiting: personWaiting,
      stillWaiting: stillWaiting,
      checkSource: checkSource,
    ));
    return solveSiteAnswer(url);
  }
}

/// The fakes a run's slot is attached with, and what it did with them.
final class _Rig {
  final http = _FakeHttp();
  final clearance = _FakeClearance();
  final replies = <BridgeReply>[];

  /// Every hold (true) and release (false) the slots made of the run clock,
  /// in order.
  final holds = <bool>[];
  final logs = <String>[];
  var _lastId = 0;

  /// The holds of the run clock taken and not yet let go.
  int get held => holds.fold(0, (count, held) => held ? count + 1 : count - 1);

  int nextId() => ++_lastId;

  /// A run's slot, opened with [preferences], the run's snapshot.
  NuvioBridgeSlot attach([Map<String, String>? preferences]) => NuvioBridgeSlot(
    _scraper,
    http: http,
    clearance: clearance,
    preferences: preferences ?? _run(),
    reply: replies.add,
    holdClock: ({required bool held}) => holds.add(held),
    log: (line, {bool warning = false}) => logs.add(line),
  );

  /// Hands [slot] a fetch of [url] as the polyfill sends one, and gives the
  /// call's bridge id and the future of its handling.
  (int, Future<void>) _fetchCall(
    BridgeSlot slot,
    String url, {
    String method = 'GET',
    Map<String, String> headers = const {},
    String? body,
    bool follow = true,
  }) {
    final bridgeId = nextId();
    final done = slot.handle(
      BridgeCall(bridgeId, 1, 'nuvio_fetch', {
        'id': 'f$bridgeId',
        'url': url,
        'method': method,
        'headers': headers,
        'body': body,
        'follow': follow,
      }),
    );
    return (bridgeId, done);
  }

  /// [slot]'s answer to a fetch of [url], or null when it gave none.
  Future<Map<String, Object?>?> fetch(
    BridgeSlot slot,
    String url, {
    String method = 'GET',
    Map<String, String> headers = const {},
    String? body,
    bool follow = true,
  }) async {
    final (bridgeId, done) = _fetchCall(
      slot,
      url,
      method: method,
      headers: headers,
      body: body,
      follow: follow,
    );
    await done;
    return answerTo(bridgeId);
  }

  /// Starts a fetch of [url] in fake time: its bridge id, for [answerTo].
  int startFetch(
    BridgeSlot slot,
    String url, {
    String method = 'GET',
    String? body,
  }) {
    final (bridgeId, done) = _fetchCall(slot, url, method: method, body: body);
    unawaited(done);
    return bridgeId;
  }

  /// Starts a solve of [url] in fake time: its bridge id, for [answerTo].
  int startSolve(BridgeSlot slot, String url) {
    final bridgeId = nextId();
    unawaited(
      slot.handle(
        BridgeCall(bridgeId, 1, 'nuvio_cf_solve', {
          'id': 'c$bridgeId',
          'url': url,
        }),
      ),
    );
    return bridgeId;
  }

  /// [slot]'s answer to a solve of [url], or null when it gave none.
  Future<Map<String, Object?>?> solve(BridgeSlot slot, String url) async {
    final bridgeId = nextId();
    await slot.handle(
      BridgeCall(bridgeId, 1, 'nuvio_cf_solve', {
        'id': 'c$bridgeId',
        'url': url,
      }),
    );
    return answerTo(bridgeId);
  }

  /// The answer to call [bridgeId] as the worker reads it: its body's bytes
  /// decoded as UTF-8 into its `body`. Null when it got none.
  Map<String, Object?>? answerTo(int bridgeId) {
    final reply = replies
        .where((reply) => reply.bridgeId == bridgeId)
        .singleOrNull;
    if (reply == null) return null;
    // Every answer is a value, a failure too: v2's `{__nuvioError}`.
    expect(reply.error, isNull);
    final value = reply.value! as Map<String, Object?>;
    // The worker settles the scraper's promise with the value as JSON.
    expect(() => jsonEncode(value), returnsNormally);
    final bytes = reply.bytes;
    if (bytes == null) return value;
    return {
      ...value,
      'body': utf8.decode(
        bytes.materialize().asUint8List(),
        allowMalformed: true,
      ),
    };
  }
}
