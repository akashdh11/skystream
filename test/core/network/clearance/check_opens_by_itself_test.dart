// When a check's sheet opens by itself (plan 4A, ruling 4A-R7): only while a
// request that met the check, and that a person waits on, still waits; not for
// two minutes after the person closed that site's check; and not while they
// don't have the app before them. Verify opens it always, but once for presses
// that waited behind the same sheet, and for nobody who has gone meanwhile.
//
// The captcha's own sheet is in captcha_solver_test.dart.
import 'dart:async';
import 'dart:developer' show reachabilityBarrier;
import 'dart:io';
import 'dart:typed_data';

import 'package:challenge_browser/challenge_browser.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/core/network/clearance/clearance_interceptor.dart';
import 'package:skystream/core/network/clearance/clearance_solver.dart';
import 'package:skystream/core/network/clearance/clearance_store.dart';
import 'package:skystream/core/network/clearance/site_checks.dart';
import 'package:skystream/core/network/clearance/site_keys.dart';

import 'fakes.dart';

final _keys = SiteKeys.parse(
  File('assets/clearance/public_suffix_list.dat').readAsStringSync(),
);

/// The site most tests here ask.
const _site = 'example.com';

/// The three ways a request meets its site's check.
enum _Path {
  starts('starts the hidden try'),
  joins('joins a running try'),
  held('finds the site held');

  const _Path(this.words);

  final String words;
}

/// A page whose check stays until [FakePage.clearNow].
FakePage _check() => FakePage(const [Step.check()]);

void main() {
  late ClearanceStore store;
  late FakeSheets sheets;
  late PageFactory pages;
  late ClearanceSolver solver;

  /// The solver under test, over [pageList]: a check on every page unless a
  /// test says otherwise.
  void build({
    List<FakePage>? pageList,
    int parallel = 3,
    Duration closedHold = const Duration(minutes: 2),
    Duration failedHold = const Duration(minutes: 1),
  }) {
    pages = PageFactory(pageList ?? [for (var i = 0; i < 6; i++) _check()]);
    solver = ClearanceSolver(
      store: store,
      siteKeys: _keys,
      openPage: pages.call,
      parallel: parallel,
      pollEvery: const Duration(milliseconds: 2),
      needsPersonAfter: const Duration(milliseconds: 20),
      giveUpAfter: const Duration(seconds: 10),
      closedHold: closedHold,
      failedHold: failedHold,
    )..presenter = sheets.present;
    addTearDown(solver.dispose);
  }

  setUp(() {
    store = ClearanceStore();
    sheets = FakeSheets();
    build();
  });

  Future<SolveOutcome> ask(String site, _Request request) => solver.solve(
    Uri.parse('https://$site/'),
    personWaiting: true,
    stillWaiting: request.waits,
  );

  /// [request] meets [site]'s check by [path].
  Future<SolveOutcome> meet(String site, _Request request, _Path path) async {
    final hidden = Uri.parse('https://$site/');
    switch (path) {
      case _Path.starts:
        break;
      case _Path.joins:
        unawaited(solver.solve(hidden));
      case _Path.held:
        await solver.solve(hidden);
    }
    return ask(site, request);
  }

  CheckState? stateOf(String site) => solver.checks[site]?.state;

  group('a check opens by itself only while a request that met it waits:', () {
    for (final path in _Path.values) {
      test('one that ${path.words} gets the sheet while it waits', () async {
        await meet(_site, _Request(), path);
        expect(sheets.sites, [_site]);
      });

      test('one that ${path.words} gets none once it is over; the site needs '
          'you, and Verify shows the page kept warm', () async {
        final request = _Request();
        final meeting = meet(_site, request, path);
        request.over = true;
        expect((await meeting).result, SolveResult.needsPerson);
        expect(sheets.sites, isEmpty);
        expect(stateOf(_site), CheckState.needsYou);
        await solver.verify(_site);
        expect(sheets.sites, [_site]);
        expect(pages.opened, 1);
      });
    }

    test('one that has nothing to say so counts as waiting', () async {
      await solver.solve(Uri.parse('https://$_site/'), personWaiting: true);
      expect(sheets.sites, [_site]);
    });

    test('of several on one site, one that still waits is enough: one sheet, '
        'and what the person clears is its answer', () async {
      sheets.stay = true;
      final started = _Request();
      final joined = _Request();
      final outcomes = [
        ask(_site, started),
        ask(_site, joined),
        ask(_site, _Request()),
      ];
      started.over = joined.over = true;
      await until(() => sheets.sites.isNotEmpty);
      pages.pages.first.clearNow();
      await sheets.cleared;
      sheets.leave(ChallengeSheetResult.verified);
      expect(
        [for (final outcome in outcomes) (await outcome).result],
        [SolveResult.needsPerson, SolveResult.needsPerson, SolveResult.cleared],
      );
      expect(sheets.sites, [_site]);
    });

    test('a hidden try whose request is over runs to its end: what it clears '
        'counts', () async {
      build(
        pageList: [
          FakePage(const [
            Step.check(),
            Step.check(),
            Step('Example', clearance: 'fresh'),
          ]),
        ],
      );
      final request = _Request();
      final outcome = ask(_site, request);
      request.over = true;
      expect((await outcome).result, SolveResult.cleared);
      expect(store.isFresh(_site), isTrue);
    });
  });

  group('only while the person has the app before them:', () {
    for (final path in _Path.values) {
      test('one that ${path.words} gets none behind another app; the site '
          'needs you, and the next request after the return opens its warm '
          'page', () async {
        var seen = false;
        solver.appSeen = () => seen;
        final outcome = await meet(_site, _Request(), path);
        expect(outcome.result, SolveResult.needsPerson);
        expect(sheets.sites, isEmpty);
        expect(stateOf(_site), CheckState.needsYou);
        seen = true;
        await ask(_site, _Request());
        expect(sheets.sites, [_site]);
        expect(pages.opened, 1);
      });
    }

    test('one whose turn comes while they are away is passed over', () async {
      sheets.stay = true;
      var seen = true;
      solver.appSeen = () => seen;
      final first = ask('one.com', _Request());
      await until(() => sheets.sites.isNotEmpty);
      final second = ask('two.com', _Request());
      await until(() => stateOf('two.com') == CheckState.needsYou);
      seen = false;
      sheets.leave();
      await first;
      expect((await second).result, SolveResult.needsPerson);
      expect(sheets.sites, ['one.com']);
      expect(stateOf('two.com'), CheckState.needsYou);
    });

    test('Verify whose page comes once they have gone shows nothing and keeps '
        'it warm: the next press shows it', () async {
      var seen = false;
      solver.appSeen = () => seen;
      final outcome = await solver.verify(_site);
      expect(outcome.result, SolveResult.needsPerson);
      expect(sheets.sites, isEmpty);
      expect(stateOf(_site), CheckState.needsYou);
      seen = true;
      await solver.verify(_site);
      expect(sheets.sites, [_site]);
      expect(pages.opened, 1);
    });
  });

  group('Verify on a page that the person can leave:', () {
    test('they stay, and it opens', () async {
      final outcome = solver.verify(_site, stillWanted: () => true);
      await outcome;
      expect(sheets.sites, [_site]);
    });

    test('they leave before its turn comes, and nothing opens or loads: the '
        'site needs them', () async {
      sheets.stay = true;
      final first = solver.verify('one.com');
      await until(() => sheets.sites.isNotEmpty);
      final opened = pages.opened;
      var isThere = true;
      final second = solver.verify(_site, stillWanted: () => isThere);
      isThere = false;
      sheets
        ..stay = false
        ..leave();
      await first;
      expect((await second).result, SolveResult.needsPerson);
      expect(sheets.sites, ['one.com']);
      expect(pages.opened, opened);
      expect(stateOf(_site), CheckState.needsYou);
    });

    test('they leave while its page loads, and no sheet opens: the page is '
        'kept warm for the next press', () async {
      var asked = 0;
      final outcome = await solver.verify(
        _site,
        stillWanted: () => ++asked < 3,
      );
      expect(
        asked,
        3,
        reason: 'as its turn comes, before it loads, and with the page there',
      );
      expect(outcome.result, SolveResult.needsPerson);
      expect(sheets.sites, isEmpty);
      expect(stateOf(_site), CheckState.needsYou);
      await solver.verify(_site, stillWanted: () => true);
      expect(sheets.sites, [_site]);
      expect(pages.opened, 1);
    });

    test('they leave while a hidden try of the site runs, and nothing more '
        'loads', () async {
      final hidden = solver.solve(Uri.parse('https://$_site/'));
      await until(() => pages.opened == 1);
      var isThere = true;
      final pressed = solver.verify(_site, stillWanted: () => isThere);
      await until(() => stateOf(_site) == CheckState.opening);
      isThere = false;
      expect((await pressed).result, SolveResult.needsPerson);
      await hidden;
      expect(sheets.sites, isEmpty);
      expect(pages.opened, 1);
      expect(stateOf(_site), CheckState.needsYou);
    });

    test('one they left is no sheet they closed: the check of a request that '
        'waits still opens by itself', () async {
      await solver.verify(_site, stillWanted: () => false);
      await ask(_site, _Request());
      expect(sheets.sites, [_site]);
    });
  });

  group('Verify pressed before the sheet of the same check is there:', () {
    test('twice, opens one: the person who closes it has answered both, and '
        'a press after that opens it again', () async {
      sheets.stay = true;
      final first = solver.verify(_site);
      final second = solver.verify(_site);
      await until(() => sheets.sites.isNotEmpty);
      sheets
        ..stay = false
        ..leave();
      expect((await first).result, SolveResult.needsPerson);
      expect((await second).result, SolveResult.needsPerson);
      expect(sheets.sites, [_site]);
      await solver.verify(_site);
      expect(sheets.sites, [_site, _site]);
    });

    test('while it is about to open by itself, opens no second one, and the '
        'two minutes hold', () async {
      sheets.stay = true;
      final before = ask('one.com', _Request());
      await until(() => sheets.sites.isNotEmpty);
      final opening = ask(_site, _Request());
      await until(() => stateOf(_site) == CheckState.needsYou);
      final pressed = solver.verify(_site);
      sheets
        ..stay = false
        ..leave();
      await before;
      await opening;
      expect((await pressed).result, SolveResult.needsPerson);
      await ask(_site, _Request());
      expect(sheets.sites, ['one.com', _site]);
    });

    test("behind another site's, opens its own", () async {
      sheets.stay = true;
      final first = solver.verify('one.com');
      final second = solver.verify('two.com');
      await until(() => sheets.sites.isNotEmpty);
      sheets
        ..stay = false
        ..leave();
      await first;
      await second;
      expect(sheets.sites, ['one.com', 'two.com']);
    });
  });

  group('asked again right before it opens:', () {
    test('one that is over when its turn comes is passed over, and the next '
        'in line opens', () async {
      sheets.stay = true;
      final first = ask('one.com', _Request());
      await until(() => sheets.sites.isNotEmpty);
      // Each behind the first's sheet, in this order.
      final gone = _Request();
      final second = ask('two.com', gone);
      await until(() => stateOf('two.com') == CheckState.needsYou);
      final third = ask('three.com', _Request());
      await until(() => stateOf('three.com') == CheckState.needsYou);

      gone.over = true;
      sheets.leave();
      await until(() => sheets.sites.length == 2);
      expect(sheets.sites, ['one.com', 'three.com']);
      expect((await second).result, SolveResult.needsPerson);
      expect(stateOf('two.com'), CheckState.needsYou);
      expect(solver.parkedSites, {'two.com'});
      sheets.leave();
      await first;
      await third;
      expect(sheets.sites, hasLength(2));
    });

    test('one passed over holds up nobody: no page is got for it, though its '
        'warm one is gone', () async {
      sheets.stay = true;
      final first = ask('one.com', _Request());
      await until(() => sheets.sites.isNotEmpty);
      final gone = _Request();
      final second = ask('two.com', gone);
      await until(() => stateOf('two.com') == CheckState.needsYou);
      final third = ask('three.com', _Request());
      await until(() => stateOf('three.com') == CheckState.needsYou);
      // A page for other work takes the place of the one longest kept.
      final other = await solver.borrowPage();
      expect(solver.parkedSites, {'three.com'});

      gone.over = true;
      sheets.leave();
      await until(() => sheets.sites.length == 2);
      expect(sheets.sites, ['one.com', 'three.com']);
      expect(pages.opened, 4);
      sheets.leave();
      await Future.wait([first, second, third]);
      await other.dispose();
    });

    test('one that is over before it stands in line has its answer at once, '
        "though another site's sheet is open", () async {
      sheets.stay = true;
      final first = ask('one.com', _Request());
      await until(() => sheets.sites.isNotEmpty);
      SolveOutcome? answer;
      unawaited(
        ask(_site, _Request()..over = true).then((outcome) => answer = outcome),
      );
      await until(() => answer != null);
      expect(answer!.result, SolveResult.needsPerson);
      expect(stateOf('one.com'), CheckState.opening);
      sheets.leave();
      await first;
    });

    test('one passed over after its site was cleared is told so, and leaves '
        'the row as it is', () async {
      sheets.stay = true;
      final first = ask(_site, _Request());
      await until(() => sheets.sites.isNotEmpty);
      final gone = _Request();
      final second = ask(_site, gone);
      // In line by then.
      await pumpEventQueue();
      gone.over = true;
      pages.pages.first.clearNow();
      await sheets.cleared;
      sheets.leave(ChallengeSheetResult.verified);
      expect((await first).result, SolveResult.cleared);
      expect((await second).result, SolveResult.cleared);
      expect(stateOf(_site), CheckState.cleared);
    });

    test('one that is over by the time its page is there is passed over too, '
        'and the page is kept warm', () async {
      // One page at a time: the second site's try closes the first's warm
      // page, so the first's check needs a new one.
      build(
        pageList: [
          _check(),
          FakePage(const [Step('Example')]),
          _check(),
        ],
        parallel: 1,
      );
      await solver.solve(Uri.parse('https://one.com/'));
      await solver.solve(Uri.parse('https://two.com/'));
      expect(solver.parkedSites, isEmpty);

      final gate = pages.gate = Completer<void>();
      final request = _Request();
      final outcome = ask('one.com', request);
      await until(() => pages.opened == 3);
      request.over = true;
      gate.complete();
      expect((await outcome).result, SolveResult.needsPerson);
      expect(sheets.sites, isEmpty);
      expect(stateOf('one.com'), CheckState.needsYou);
      expect(solver.parkedSites, {'one.com'});
      await solver.verify('one.com');
      expect(sheets.sites, ['one.com']);
      expect(pages.opened, 3);
    });
  });

  group("after the person closed a site's check:", () {
    test('it stays shut for two minutes, unless told otherwise', () {
      expect(
        ClearanceSolver(store: store, siteKeys: _keys).closedHold,
        const Duration(minutes: 2),
      );
    });

    for (final path in _Path.values) {
      // Verify's sheet, so the site is on no hold and every path is open.
      test('one Verify opened counts: a request that ${path.words} opens '
          'none', () async {
        await solver.verify(_site);
        expect(
          (await meet(_site, _Request(), path)).result,
          SolveResult.needsPerson,
        );
        expect(sheets.sites, [_site]);
        expect(stateOf(_site), CheckState.needsYou);
        expect(solver.parkedSites, {_site});
      });
    }

    test("whoever asks gets none, and another site's still opens", () async {
      await ask(_site, _Request());
      await ask(_site, _Request());
      await ask('other.org', _Request());
      expect(sheets.sites, [_site, 'other.org']);
    });

    test('it opens by itself again once the time is over', () async {
      build(closedHold: const Duration(milliseconds: 50));
      await ask(_site, _Request());
      await until(() async {
        await ask(_site, _Request());
        return sheets.sites.length == 2;
      });
      expect(sheets.sites, [_site, _site]);
    });

    test('the others in line for that site get none either', () async {
      final outcomes = [for (var i = 0; i < 3; i++) ask(_site, _Request())];
      for (final outcome in outcomes) {
        expect((await outcome).result, SolveResult.needsPerson);
      }
      expect(sheets.sites, [_site]);
    });

    test(
      'Done on a page still showing its check counts as closing it',
      () async {
        sheets.how = ChallengeSheetResult.done;
        await ask(_site, _Request());
        expect(stateOf(_site), CheckState.stillNotCleared);
        await ask(_site, _Request());
        expect(sheets.sites, [_site]);
        expect(stateOf(_site), CheckState.needsYou);
      },
    );

    test('the site itself on its page counts as no closing: the next request '
        'gets its sheet', () async {
      sheets.stay = true;
      final first = ask(_site, _Request());
      await until(() => sheets.sites.isNotEmpty);
      // Past its check, and left before the solver has looked twice.
      pages.pages.first.clearNow();
      sheets.leave();
      expect((await first).result, SolveResult.needsPerson);
      final second = ask(_site, _Request());
      await until(() => sheets.sites.length == 2);
      sheets.leave();
      await second;
    });

    for (final (words, step, result) in const [
      (
        'a page still loading',
        Step('', ready: 'loading'),
        SolveResult.needsPerson,
      ),
      (
        'a block page',
        Step('Attention Required! | Cloudflare'),
        SolveResult.blocked,
      ),
    ]) {
      test('$words is not the site itself: once it is closed, the site stays '
          'shut for the two minutes', () async {
        build(
          pageList: [
            FakePage([step]),
            _check(),
          ],
        );
        await solver.verify(_site);
        final outcome = await ask(_site, _Request());
        expect(outcome.result, result);
        expect(sheets.sites, [_site]);
      });
    }

    test('a block page: tried again in hidden before the two minutes are over, '
        'a check found then opens none either', () async {
      build(
        pageList: [
          FakePage(const [Step('Attention Required! | Cloudflare')]),
          _check(),
        ],
        failedHold: Duration.zero,
      );
      await solver.verify(_site);
      final outcome = await ask(_site, _Request());
      expect(outcome.result, SolveResult.needsPerson);
      expect(stateOf(_site), CheckState.needsYou);
      expect(pages.opened, 2);
      expect(sheets.sites, [_site]);
    });

    test('Verify ends the two minutes at its turn, also when it finds the '
        'check cleared: the site opens by itself again', () async {
      sheets.stay = true;
      final first = ask(_site, _Request());
      await until(() => sheets.sites.isNotEmpty);
      // Asked for before the person closes the sheet open now.
      final verified = solver.verify(_site);
      store.recordSolve(
        _site,
        cookies: const [
          StoredCookie(name: 'cf_clearance', value: 'v', domain: _site),
        ],
        agent: 'Engine/1.0',
        url: 'https://$_site/',
      );
      sheets
        ..stay = false
        ..leave();
      expect((await first).result, SolveResult.needsPerson);
      expect((await verified).result, SolveResult.cleared);
      expect(sheets.sites, [_site]);
      // The site asks again: its clearance no longer holds.
      store.recordCheck(_site, 'https://$_site/');
      await ask(_site, _Request());
      expect(sheets.sites, [_site, _site]);
    });

    test('Verify opens it at once', () async {
      await ask(_site, _Request());
      await solver.verify(_site);
      expect(sheets.sites, [_site, _site]);
    });
  });

  test('a check the person cleared opens by itself when its site asks '
      'again', () async {
    sheets.stay = true;
    final first = ask(_site, _Request());
    await until(() => sheets.sites.isNotEmpty);
    pages.pages.first.clearNow();
    await sheets.cleared;
    sheets.leave(ChallengeSheetResult.verified);
    expect((await first).result, SolveResult.cleared);
    // The site asks again: its clearance no longer holds.
    store.recordCheck(_site, 'https://$_site/');
    final second = ask(_site, _Request());
    await until(() => sheets.sites.length == 2);
    sheets.leave();
    await second;
  });

  test('an open sheet stays when its request goes, and what the person clears '
      'counts', () async {
    sheets.stay = true;
    final request = _Request();
    final outcome = ask(_site, request);
    await until(() => sheets.sites.isNotEmpty);
    request.over = true;
    // Long enough for a look at the page, which would tell the sheet to close.
    final looks = pages.pages.first.looks;
    await until(() => pages.pages.first.looks > looks + 3);
    expect(sheets.isCleared, isFalse);
    expect(stateOf(_site), CheckState.opening);
    pages.pages.first.clearNow();
    await sheets.cleared;
    sheets.leave(ChallengeSheetResult.verified);
    expect((await outcome).result, SolveResult.cleared);
    expect(store.isFresh(_site), isTrue);
    expect(stateOf(_site), CheckState.cleared);
  });

  test('a hundred requests that are over leave nothing behind', () async {
    sheets.stay = true;
    final first = ask('one.com', _Request());
    await until(() => sheets.sites.isNotEmpty);
    // On one site, behind that sheet: the first starts its try, half join it,
    // and the rest find the site held.
    final requests = <_Request>[];
    final outcomes = <Future<SolveOutcome>>[];
    void askFifty() {
      for (var i = 0; i < 50; i++) {
        final request = _Request();
        requests.add(request);
        outcomes.add(ask(_site, request));
      }
    }

    askFifty();
    await until(() => stateOf(_site) == CheckState.needsYou);
    askFifty();
    // Apart, so that this test's own frame keeps none of them.
    List<WeakReference<_Request>> end() => [
      for (final request in requests) WeakReference(request..over = true),
    ];
    final gone = end();
    requests.clear();
    sheets
      ..stay = false
      ..leave();
    for (final outcome in outcomes) {
      expect((await outcome).result, SolveResult.needsPerson);
    }
    await first;
    expect(sheets.sites, ['one.com']);
    expect(solver.activeSolves, 0);
    expect(solver.openPages, 1, reason: 'the page kept warm for Verify');

    outcomes.clear();
    await _collect(gone);
    expect(gone.where((request) => request.target != null), isEmpty);
    expect(solver.parkedSites, {_site});
  });

  group('through the interceptor', () {
    /// A request a person waits on, to a site that answers with its check.
    Future<Response<String>> get({CancelToken? cancel}) {
      final dio = Dio()..httpClientAdapter = _Checked();
      dio.interceptors.add(
        ClearanceInterceptor(
          dio: dio,
          store: store,
          solver: solver,
          siteKeys: _keys,
          checks: solver.checks,
        ),
      );
      return dio.get<String>(
        'https://$_site/list',
        cancelToken: cancel,
        options: Options(
          extra: {ClearanceExtra.personWaiting: true},
          validateStatus: (_) => true,
        ),
      );
    }

    test('a request that is cancelled while its check is tried opens no '
        'sheet', () async {
      final cancel = CancelToken();
      final failed = expectLater(
        get(cancel: cancel),
        throwsA(
          isA<DioException>().having(
            (error) => error.type,
            'type',
            DioExceptionType.cancel,
          ),
        ),
      );
      await until(() => stateOf(_site) == CheckState.checking);
      cancel.cancel();
      await failed;
      await until(() => stateOf(_site) == CheckState.needsYou);
      // First in, first out: a sheet that still came would be there before it.
      await solver.verify('last.net');
      expect(sheets.sites, ['last.net']);
    });

    for (final (words, cancel) in [
      ('one that still waits gets it', CancelToken()),
      ('one with no token counts as waiting', null),
    ]) {
      test(words, () async {
        expect((await get(cancel: cancel)).statusCode, 403);
        expect(sheets.sites, [_site]);
      });
    }
  });
}

/// A request a person waits on, until it is [over]: cancelled, or at its time
/// limit.
final class _Request {
  bool over = false;

  bool waits() => !over;
}

/// A site that answers every request with Cloudflare's check.
final class _Checked implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async => ResponseBody.fromString(
    '<html><title>Just a moment...</title></html>',
    403,
    headers: {
      'server': ['cloudflare'],
      'cf-mitigated': ['challenge'],
    },
  );

  @override
  void close({bool force = false}) {}
}

/// Brings on collections until [references] have let go, or 16 have passed.
Future<void> _collect(List<WeakReference<Object>> references) async {
  final start = reachabilityBarrier;
  final churn = <List<int>>[];
  while (reachabilityBarrier - start < 16 &&
      references.any((reference) => reference.target != null)) {
    churn.add(List<int>.filled(1 << 16, 0));
    if (churn.length > 64) churn.clear();
    await Future<void>.delayed(Duration.zero);
  }
}
