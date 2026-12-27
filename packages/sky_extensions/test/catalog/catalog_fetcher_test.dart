// The catalog fetcher (plan 2H-2, Rulings 2H-6 and 2H-7): one `http`-lane
// call per fetch, conditional on a stored etag, capped, and past a 200 bot
// check as Stremio's fetcher gets past one.

import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_extensions/sky_extensions.dart';

import 'catalog_rig.dart';

final _repo = Uri.parse('https://r.test/repo.json');
const _source = ExtensionId(
  ExtensionSystem.skystream,
  'https://r.test/repo.json',
);

/// A page that answers 200 and is a check all the same (Anubis').
const _checkPage =
    '<html><head><script src="/.within.website/x/cmd/anubis/static/js/'
    'main.mjs"></script></head></html>';

/// A page that answers 200, and is no check.
const _plainPage = '<html><body>Sign in to see this list</body></html>';

void main() {
  /// [url] (the rig's repository unless given) fetched for [source] (the
  /// repository's id unless given).
  Future<CatalogFetch> fetch(
    CatalogRig rig, {
    Uri? url,
    ExtensionId source = _source,
    int maxBytes = kCatalogListingMaxBytes,
    CallPriority priority = CallPriority.background,
    CallScope? scope,
    String? etag,
  }) => rig.fetcher.fetch(
    url ?? _repo,
    source: source,
    maxBytes: maxBytes,
    priority: priority,
    scope: scope ?? CallScope(),
    etag: etag,
  );

  test('an etag is sent, and a 304 is unchanged', () async {
    final rig = catalogRig();
    rig.http.answer(_repo, FakeAnswer(status: 304));

    final fetched = await fetch(rig, etag: '"e1"');

    expect(rig.http.requests.single.headers['If-None-Match'], '"e1"');
    expect(fetched, isA<CatalogUnchanged>());

    // With no etag there is nothing to be unchanged from: no header goes, and
    // a 304 is a status like any other. An empty etag is none.
    await expectLater(fetch(rig), throwsA(isA<CatalogUnreachable>()));
    expect(rig.http.requests.last.headers, isNot(contains('If-None-Match')));
    await expectLater(fetch(rig, etag: ''), throwsA(isA<CatalogUnreachable>()));
    expect(rig.http.requests.last.headers, isNot(contains('If-None-Match')));
  });

  test('a 200 gives its bytes and its etag', () async {
    final rig = catalogRig();
    for (final name in ['ETag', 'etag', 'ETAG']) {
      final url = Uri.parse('https://r.test/$name/repo.json');
      rig.http.answer(
        url,
        FakeAnswer.text(
          '{"name":"Rig"}',
          headers: {
            ...jsonHeaders,
            name: ['"e2"'],
          },
        ),
      );

      final fetched = await fetch(rig, url: url, etag: '"e1"');

      expect(fetched, isA<CatalogFetched>(), reason: name);
      fetched as CatalogFetched;
      expect(utf8.decode(fetched.body), '{"name":"Rig"}', reason: name);
      expect(fetched.etag, '"e2"', reason: name);
      expect(fetched.finalUrl, url, reason: name);
    }

    // Where a redirect ended is where it was fetched from; no etag is none.
    final moved = Uri.parse('https://mirror.test/repo.json');
    rig.http.answer(_repo, FakeAnswer.text('{}', finalUrl: moved));
    final fetched = await fetch(rig) as CatalogFetched;
    expect(fetched.finalUrl, moved);
    expect(fetched.etag, isNull);

    // An empty etag is none either: it is never kept to be sent.
    rig.http.answer(
      _repo,
      FakeAnswer.text(
        '{}',
        headers: {
          'ETag': [''],
        },
      ),
    );
    expect((await fetch(rig) as CatalogFetched).etag, isNull);
  });

  test('a host with letters beyond ASCII, as a file names it, is asked for as '
      'the name servers know it', () async {
    final rig = catalogRig();
    final known = Uri.parse('https://xn--bcher-kva.example/ü/list.json');
    rig.http.answer(known, FakeAnswer.text('[]'));
    final named = Uri.parse('https://bücher.example/ü/list.json');
    expect(await fetch(rig, url: named), isA<CatalogFetched>());
    expect(rig.http.requests.single.url, known);
  });

  test('a body past its cap is too large', () async {
    final rig = catalogRig();
    final over = Uri.parse('https://r.test/over.json');
    final exact = Uri.parse('https://r.test/exact.json');
    rig.http
      ..answer(over, FakeAnswer(body: Uint8List(kCatalogListingMaxBytes + 1)))
      ..answer(exact, FakeAnswer(body: Uint8List(kCatalogListingMaxBytes)));

    await expectLater(
      fetch(rig, url: over),
      throwsA(
        isA<CatalogTooLarge>()
            .having((error) => error.limitBytes, 'limitBytes', 4194304)
            .having((error) => error.subject, 'subject', 'skystream:r.test'),
      ),
    );
    final cut = rig.http.sentTo(over).single;
    expect(cut.request.cutAtCap, isTrue);
    expect(cut.request.maxBytes, 4194304);
    expect(cut.cut, isTrue, reason: 'the request was cut at its cap');

    final fetched = await fetch(rig, url: exact);
    expect((fetched as CatalogFetched).body, hasLength(4194304));
    expect(rig.http.sentTo(exact).single.cut, isFalse);
  });

  test('a 200 check page is cleared once and sent again', () async {
    final rig = catalogRig();
    rig.clearance.clears = true;
    rig.http.route(
      _repo,
      (request) => request.retried
          ? FakeAnswer.json({'name': 'Rig'})
          : FakeAnswer.text(_checkPage, headers: htmlHeaders),
    );

    final fetched = await fetch(rig, priority: CallPriority.onScreen);

    final check = rig.clearance.pageChecks.single;
    expect(check.url, Uri.parse('https://r.test/'));
    expect(check.statusCode, 200);
    expect(check.body, _checkPage);
    expect(check.checkSource, _source.label);
    expect(check.personWaiting, isTrue);
    expect(rig.http.requests.map((request) => request.retried), [false, true]);
    expect(rig.http.requests.first.personWaiting, isTrue);
    expect(jsonDecode(utf8.decode((fetched as CatalogFetched).body)), {
      'name': 'Rig',
    });

    // A check still standing after the one resend is not asked about again:
    // only a person can pass it.
    final standing = Uri.parse('https://r.test/standing.json');
    rig.http.answer(
      standing,
      FakeAnswer.text(_checkPage, headers: htmlHeaders),
    );
    await expectLater(
      fetch(rig, url: standing, priority: CallPriority.onScreen),
      throwsA(
        isA<CatalogNeedsPerson>().having(
          (error) => error.subject,
          'subject',
          'r.test',
        ),
      ),
    );
    expect(rig.clearance.pageChecks, hasLength(2));
    expect(rig.http.sentTo(standing).map((one) => one.request.retried), [
      false,
      true,
    ]);
  });

  test('a challenge needs a person', () async {
    final rig = catalogRig();
    rig.http.answer(
      _repo,
      FakeAnswer(
        status: 403,
        headers: {
          'cf-mitigated': ['challenge'],
        },
      ),
    );

    await expectLater(
      fetch(rig, priority: CallPriority.onScreen),
      throwsA(
        isA<CatalogNeedsPerson>()
            .having((error) => error.subject, 'subject', 'r.test')
            .having(
              (error) => error.system,
              'system',
              ExtensionSystem.skystream,
            )
            .having((error) => error.message, 'message', contains('r.test')),
      ),
    );
    expect(rig.clearance.pageChecks, isEmpty);

    // The host is the one the request ended on.
    rig.http.answer(
      _repo,
      FakeAnswer(
        status: 403,
        headers: {
          'cf-mitigated': ['challenge'],
        },
        finalUrl: Uri.parse('https://check.test/r'),
      ),
    );
    await expectLater(
      fetch(rig, priority: CallPriority.onScreen),
      throwsA(
        isA<CatalogNeedsPerson>().having(
          (error) => error.subject,
          'subject',
          'check.test',
        ),
      ),
    );
  });

  test('a background fetch waits on nobody', () async {
    final rig = catalogRig();
    rig.http.answer(_repo, FakeAnswer.text(_plainPage, headers: htmlHeaders));

    final fetched = await fetch(rig, priority: CallPriority.background);

    expect(rig.http.requests.single.personWaiting, isFalse);
    expect(rig.clearance.pageChecks.single.personWaiting, isFalse);
    // A page that may have been a check, but is none: it is the answer.
    expect(utf8.decode((fetched as CatalogFetched).body), _plainPage);
  });

  test('a check page not cleared needs a person', () async {
    final rig = catalogRig();
    rig.http.answer(_repo, FakeAnswer.text(_checkPage, headers: htmlHeaders));

    for (final priority in [CallPriority.background, CallPriority.onScreen]) {
      await expectLater(
        fetch(rig, priority: priority),
        throwsA(
          isA<CatalogNeedsPerson>()
              .having((error) => error.subject, 'subject', 'r.test')
              .having(
                (error) => error.system,
                'system',
                ExtensionSystem.skystream,
              ),
        ),
        reason: priority.name,
      );
    }
    expect(rig.clearance.pageChecks.map((check) => check.personWaiting), [
      false,
      true,
    ]);
    expect(rig.http.requests.map((request) => request.retried), [false, false]);
  });

  // Plan 4A, Ruling 4A-R7: a check opens by itself only while the fetch that
  // met it still waits.
  test('a page check asks whether its fetch still waits: not once it is '
      'cancelled', () async {
    final rig = catalogRig();
    rig.http.answer(_repo, FakeAnswer.text(_checkPage, headers: htmlHeaders));
    rig.clearance.hold = Completer<bool>();
    final scope = CallScope();

    final fetching = fetch(rig, scope: scope, priority: CallPriority.onScreen);
    await rig.clearance.asked;
    final waits = rig.clearance.pageChecks.single.stillWaiting!;
    expect(waits(), isTrue);
    scope.cancel();
    await expectLater(fetching, throwsA(isA<ExtensionCancelled>()));
    expect(waits(), isFalse);
  });

  // A person who adds a repository may be at its site's check for longer than
  // the fetch has: that is no slowness of the site's.
  for (final (name, byPort) in [
    ('the port meets', true),
    ('a page is', false),
  ]) {
    test("the time of a check that $name doesn't count while a person waits, "
        'and the time after it does', () {
      for (final late in [false, true]) {
        final rig = catalogRig();
        fakeAsync((time) {
          final passed = rig.clearance.hold = Completer<bool>();
          rig.http.route(_repo, (request) async {
            if (byPort) {
              request.onCheckWait!(waiting: true);
              await passed.future;
              request.onCheckWait!(waiting: false);
            }
            if (!byPort && !request.retried) {
              return FakeAnswer.text(_checkPage, headers: htmlHeaders);
            }
            await Future<void>.delayed(Duration(seconds: late ? 41 : 39));
            return FakeAnswer.json({'name': 'Rig'});
          });
          Object? came;
          fetch(rig, priority: CallPriority.onScreen).then<void>(
            (fetched) => came = fetched,
            onError: (Object error) => came = error,
          );
          time.elapse(const Duration(seconds: 90));
          expect(came, isNull);
          passed.complete(true);
          time.elapse(const Duration(seconds: 40));
          expect(
            came,
            late ? isA<CatalogUnreachable>() : isA<CatalogFetched>(),
          );
          time.elapse(const Duration(seconds: 20));
        });
      }
    });
  }

  test('nobody waits on a background fetch, so its time goes on during a '
      'check', () {
    final rig = catalogRig();
    rig.http.answer(_repo, FakeAnswer.text(_checkPage, headers: htmlHeaders));
    fakeAsync((time) {
      rig.clearance.hold = Completer<bool>();
      Object? came;
      fetch(rig).then<void>(
        (fetched) => came = fetched,
        onError: (Object error) => came = error,
      );
      time.elapse(kCatalogFetchTimeout);
      expect(came, isA<CatalogUnreachable>());
      expect(rig.http.requests.single.onCheckWait, isNull);
      time.elapse(const Duration(seconds: 20));
    });
  });

  test('a cancel during the page check sends nothing more', () async {
    final rig = catalogRig();
    rig.http.answer(_repo, FakeAnswer.text(_checkPage, headers: htmlHeaders));
    final answer = rig.clearance.hold = Completer<bool>();
    final scope = CallScope();

    final fetching = fetch(rig, scope: scope, priority: CallPriority.onScreen);
    await rig.clearance.asked;
    scope.cancel();
    await expectLater(fetching, throwsA(isA<ExtensionCancelled>()));

    // The check is solved after all: the request is not sent again.
    answer.complete(true);
    await pumpEventQueue();
    expect(rig.http.sent, hasLength(1));
  });

  test('the fetch is one http-lane call', () async {
    final rig = catalogRig();
    rig.http.answer(_repo, FakeAnswer.text('{}'));
    final scope = CallScope();

    await rig.fetcher.fetch(
      _repo,
      source: _source,
      maxBytes: 1024,
      priority: CallPriority.sources,
      scope: scope,
      timeout: const Duration(seconds: 7),
    );

    final call = rig.scheduler.calls.single;
    expect(call.lane, ExtensionLane.http);
    expect(call.priority, CallPriority.sources);
    expect(call.timeout, const Duration(seconds: 7));
    expect(call.scope, same(scope));
    expect(call.extension, _source);
    final request = rig.http.requests.single;
    expect(request.method, 'GET');
    expect(request.url, _repo);
    expect(request.timeout, const Duration(seconds: 7));
    expect(request.maxBytes, 1024);
    // The app's clearance files a check the request meets under it.
    expect(request.checkSource, _source.label);

    // Unless given, a fetch has a listing's timeout: one a person waits on
    // has longer, for a bot check it meets to ask them.
    for (final (priority, seconds) in [
      (CallPriority.background, 30),
      (CallPriority.onScreen, 40),
    ]) {
      await fetch(rig, scope: scope, priority: priority);
      final timeout = Duration(seconds: seconds);
      expect(rig.scheduler.calls.last.timeout, timeout);
      expect(rig.http.requests.last.timeout, timeout);
    }

    // An address that is no web address is no repository: nothing is sent. Who
    // wrote it says whose it is to mend.
    for (final (typed, code) in [
      (true, CatalogFaultCode.badAddress),
      (false, CatalogFaultCode.broken),
    ]) {
      await expectLater(
        rig.fetcher.fetch(
          Uri.parse('ftp://r.test/repo.json'),
          source: _source,
          maxBytes: 1024,
          priority: CallPriority.onScreen,
          scope: scope,
          typed: typed,
        ),
        throwsA(
          isA<CatalogNotARepository>().having(
            (error) => error.fault.code,
            'code',
            code,
          ),
        ),
      );
    }
    expect(rig.scheduler.calls, hasLength(3));
    expect(rig.http.requests, hasLength(3));
  });

  test('a cancel passes through untyped', () async {
    final rig = catalogRig();
    final hold = rig.http.hold(_repo);
    final scope = CallScope();

    final fetching = fetch(rig, scope: scope);
    await hold.reached;
    scope.cancel();

    await expectLater(
      fetching,
      throwsA(
        isA<ExtensionCancelled>().having(
          (failure) => failure.extension,
          'extension',
          _source,
        ),
      ),
    );
    expect(rig.http.sent.single.cancelled, isTrue);

    // A scope cancelled before the fetch sends nothing.
    await expectLater(
      fetch(rig, scope: scope),
      throwsA(isA<ExtensionCancelled>()),
    );
    expect(rig.http.sent, hasLength(1));
    expect(rig.scheduler.calls, hasLength(1));
  });

  test('a failure names the host and no key', () async {
    final rig = catalogRig();
    final keyed = Uri.parse('https://r.test/k3y5ecret/repo.json');
    final source = ExtensionId(ExtensionSystem.skystream, '$keyed');

    /// The error a fetch of [keyed] fails with when it is answered by
    /// [route].
    Future<CatalogError> failure(
      FakeRoute route, {
      int maxBytes = kCatalogListingMaxBytes,
      Duration timeout = kCatalogFetchTimeout,
    }) async {
      rig.http.route(keyed, route);
      try {
        await rig.fetcher.fetch(
          keyed,
          source: source,
          maxBytes: maxBytes,
          priority: CallPriority.onScreen,
          scope: CallScope(),
          timeout: timeout,
        );
      } on CatalogError catch (error) {
        return error;
      }
      fail('the fetch did not fail');
    }

    final errors = [
      await failure((_) => throw ExtensionHttpException('no route to $keyed')),
      await failure((_) => FakeAnswer.text('gone: $keyed', status: 404)),
      await failure(
        (_) => FakeAnswer.text(
          'Sorry, you have been blocked from $keyed',
          status: 403,
          headers: {
            'server': ['cloudflare'],
          },
        ),
      ),
      await failure(
        (_) => FakeAnswer(
          status: 403,
          headers: {
            'cf-mitigated': ['challenge'],
          },
        ),
      ),
      await failure((_) => FakeAnswer(body: Uint8List(65)), maxBytes: 64),
      await failure(
        (_) => Completer<FakeAnswer>().future,
        timeout: const Duration(milliseconds: 50),
      ),
    ];
    // The check a person must pass, met on a 200 page and not cleared: the
    // check is given the site's root, and the label as its source.
    errors.add(
      await failure((_) => FakeAnswer.text(_checkPage, headers: htmlHeaders)),
    );
    final check = rig.clearance.pageChecks.single;
    expect('${check.url}', 'https://r.test/');
    expect(check.checkSource, 'skystream:r.test');

    expect(
      [for (final error in errors) error.runtimeType],
      [
        CatalogUnreachable,
        CatalogUnreachable,
        CatalogUnreachable,
        CatalogNeedsPerson,
        CatalogTooLarge,
        CatalogUnreachable,
        CatalogNeedsPerson,
      ],
    );
    // A block is told as a block, and a status as its status.
    expect(errors[1].message, endsWith(': HTTP 404 from r.test'));
    expect(errors[2].message, endsWith(': r.test blocked this connection'));
    for (final error in errors) {
      expect(error.message, contains('r.test'), reason: error.kind);
      for (final text in [error.message, error.subject, '$error']) {
        expect(text, isNot(contains('k3y5ecret')), reason: error.kind);
      }
    }
  });
}
