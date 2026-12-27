import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:challenge_browser/challenge_browser.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/core/network/clearance/captcha_solver.dart';
import 'package:skystream/core/network/clearance/clearance_solver.dart';
import 'package:skystream/core/network/clearance/clearance_store.dart';
import 'package:skystream/core/network/clearance/site_checks.dart';
import 'package:skystream/core/network/clearance/site_keys.dart';
import 'package:skystream/core/network/clearance/widget_tap.dart';

import 'fakes.dart';

final _keys = SiteKeys.parse(
  File('assets/clearance/public_suffix_list.dat').readAsStringSync(),
);

const _turnstileKey = '0x4AAAAAAAkB2nGLjpB0hLFZ';
const _hcaptchaKey = '10000000-ffff-ffff-ffff-000000000001';
const _recaptchaKey = '6LeIxAcTAAAAAJcZVRqyHh71UMIEGNQ_MXjiZKhI';
const _url = 'https://www.example.com/download';
const _source = 'js:com_a__sub1';

/// A page with a captcha widget: [token] answers its response field, and
/// [render] what rendering one for a key ended in. [widget] is where its
/// widget is, read in an isolated world or, with [readInPage], by a script
/// in the page itself.
FakePage _page({
  required String? Function(FakePage page) token,
  String render = 'rendered',
  bool hasWidget = true,
  WidgetBox? widget = const WidgetBox(10, 10, 300, 65),
  WidgetBox? readInPage,
  List<Step> steps = const [Step('Downloads')],
}) {
  late FakePage page;
  page = FakePage(
    steps,
    widget: widget,
    onEvaluate: (script) async {
      if (script == widgetBoxScript) {
        final box = readInPage;
        return box == null
            ? 'null'
            : jsonEncode([
                box.left,
                box.top,
                box.width,
                box.height,
                false,
                false,
              ]);
      }
      if (script.contains('__skyCaptcha')) return jsonEncode(render);
      if (script.contains('querySelector(') && script.contains('!!')) {
        return jsonEncode(hasWidget);
      }
      if (script.contains('-response')) return jsonEncode(token(page));
      return 'null';
    },
  );
  return page;
}

/// A page whose check stays.
FakePage _check() => FakePage(const [Step.check()]);

/// A sheet that waits for the token, as a person solving it would; [sites]
/// collects the sites it showed.
CheckPresenter _person(List<String> sites) =>
    ({required page, required site, required cleared}) async {
      sites.add(site);
      await cleared;
      return ChallengeSheetResult.verified;
    };

void main() {
  late ClearanceStore store;

  setUp(() => store = ClearanceStore());

  ClearanceSolver solverFor(
    List<FakePage> pages, {
    bool canTap = true,
    bool isolatedWorlds = true,
  }) => ClearanceSolver(
    store: store,
    siteKeys: _keys,
    openPage: PageFactory(pages).call,
    pollEvery: const Duration(milliseconds: 2),
    tapEvery: const Duration(milliseconds: 20),
    canTap: canTap,
    isolatedWorlds: isolatedWorlds,
  );

  CaptchaSolver captchas(ClearanceSolver solver) => CaptchaSolver(
    solver,
    tokenWait: const Duration(milliseconds: 20),
    giveUpAfter: const Duration(milliseconds: 300),
    pollEvery: const Duration(milliseconds: 2),
  );

  group('captchaKindOf', () {
    test('tells the three apart by their keys', () {
      expect(captchaKindOf(_turnstileKey), CaptchaKind.turnstile);
      // Cloudflare's test keys, which demo pages use.
      expect(captchaKindOf('1x00000000000000000000AA'), CaptchaKind.turnstile);
      expect(captchaKindOf('3x00000000000000000000FF'), CaptchaKind.turnstile);
      expect(captchaKindOf(_hcaptchaKey), CaptchaKind.hcaptcha);
      expect(captchaKindOf(_recaptchaKey), CaptchaKind.recaptcha);
      expect(captchaKindOf('6Labc'), isNull);
      expect(captchaKindOf('abc'), isNull);
      expect(captchaKindOf(''), isNull);
    });
  });

  group('Turnstile', () {
    test('a token that comes by itself is returned, with no tap', () async {
      final page = _page(token: (_) => 'tok');
      final token = await captchas(solverFor([page]))
          .solve(siteKey: _turnstileKey, url: _url, personWaiting: false);
      expect(token, 'tok');
      expect(page.taps, isEmpty);
      expect(page.loaded, _url);
      expect(page.disposed, isTrue);
    });

    test('a widget that waits gets tapped, and its token returned', () async {
      final page = _page(token: (p) => p.taps.isEmpty ? '' : 'tapped');
      final token = await captchas(solverFor([page]))
          .solve(siteKey: _turnstileKey, url: _url, personWaiting: false);
      expect(token, 'tapped');
      expect([for (final t in page.taps) (t.x, t.y)], [(35.0, 42.5)]);
    });

    test('no token after three taps, and nobody waiting: it fails, and the '
        'site needs a check', () async {
      final page = _page(token: (_) => '');
      final solver = solverFor([page]);
      await expectLater(
        captchas(solver).solve(
          siteKey: _turnstileKey,
          url: _url,
          personWaiting: false,
          source: _source,
        ),
        throwsA(isA<CaptchaException>()),
      );
      expect(page.taps, hasLength(3));
      expect(page.disposed, isTrue);
      expect(solver.checks['example.com']!.state, CheckState.needsYou);
      expect(solver.checks['example.com']!.sources, {_source});
    });

    test('where nothing can tap (iOS), it waits for the token by itself, '
        'then fails', () async {
      final page = _page(token: (_) => '');
      await expectLater(
        captchas(solverFor([page], canTap: false))
            .solve(siteKey: _turnstileKey, url: _url, personWaiting: false),
        throwsA(isA<CaptchaException>()),
      );
      expect(page.taps, isEmpty);
    });

    test('without an isolated world (Android), the widget is found by a '
        'script in the page', () async {
      final page = _page(
        token: (p) => p.taps.isEmpty ? '' : 'tapped',
        widget: null,
        readInPage: const WidgetBox(20, 30, 300, 65),
      );
      final token = await captchas(solverFor([page], isolatedWorlds: false))
          .solve(siteKey: _turnstileKey, url: _url, personWaiting: false);
      expect(token, 'tapped');
      expect([for (final t in page.taps) (t.x, t.y)], [(45.0, 62.5)]);
      expect(page.widgetAsked, isEmpty);
    });

    test('a page without the widget gets one rendered for the key', () async {
      final page = _page(token: (_) => 'tok', hasWidget: false);
      await captchas(solverFor([page]))
          .solve(siteKey: _turnstileKey, url: _url, personWaiting: false);
      expect(
        page.evaluated.where((s) => s.contains('turnstile/v0/api.js')),
        isNotEmpty,
      );
      expect(
        page.evaluated.where((s) => s.contains(_turnstileKey)),
        isNotEmpty,
      );
    });

    test('with a person waiting where nothing can tap, the sheet shows the '
        'widget and their token is returned', () async {
      final sites = <String>[];
      final page = _page(token: (_) => sites.isEmpty ? '' : 'solved');
      final solver = solverFor([page], canTap: false)
        ..presenter = _person(sites);
      final token = await captchas(solver)
          .solve(siteKey: _turnstileKey, url: _url, personWaiting: true);
      expect(token, 'solved');
      expect(sites, ['example.com']);
      expect(page.taps, isEmpty);
    });

    test('with a person waiting, the sheet comes once the taps are done, '
        'long before the browser would give up', () async {
      final sites = <String>[];
      final page = _page(token: (_) => sites.isEmpty ? '' : 'solved');
      final solver = solverFor([page])..presenter = _person(sites);
      final token =
          await CaptchaSolver(
                solver,
                tokenWait: const Duration(milliseconds: 20),
                pollEvery: const Duration(milliseconds: 2),
              )
              .solve(siteKey: _turnstileKey, url: _url, personWaiting: true)
              .timeout(const Duration(seconds: 5));
      expect(token, 'solved');
    });

    test('with a person waiting, three taps come first, then the '
        'sheet', () async {
      final sites = <String>[];
      final page = _page(token: (_) => sites.isEmpty ? '' : 'solved');
      final solver = solverFor([page])..presenter = _person(sites);
      final token = await captchas(solver)
          .solve(siteKey: _turnstileKey, url: _url, personWaiting: true);
      expect(token, 'solved');
      expect(page.taps, hasLength(3));
      expect(sites, ['example.com']);
    });
  });

  group('hCaptcha and reCAPTCHA', () {
    test('without a person waiting, it fails and the site needs a '
        'check', () async {
      final pages = PageFactory([_page(token: (_) => 'tok')]);
      final solver = ClearanceSolver(
        store: store,
        siteKeys: _keys,
        openPage: pages.call,
      );
      await expectLater(
        captchas(solver).solve(
          siteKey: _hcaptchaKey,
          url: _url,
          personWaiting: false,
          source: _source,
        ),
        throwsA(isA<CaptchaException>()),
      );
      expect(pages.opened, 0);
      expect(solver.checks['example.com']!.state, CheckState.needsYou);
      expect(solver.checks['example.com']!.sources, {_source});
      expect(store['example.com']!.checkUrl, _url);
    });

    test('with a person waiting, the sheet shows it and the token they earn '
        'is returned', () async {
      final sites = <String>[];
      final page = _page(token: (_) => sites.isEmpty ? '' : 'solved');
      final solver = solverFor([page])..presenter = _person(sites);
      final token = await captchas(solver)
          .solve(siteKey: _recaptchaKey, url: _url, personWaiting: true);
      expect(token, 'solved');
      expect(sites, ['example.com']);
      expect(page.taps, isEmpty, reason: 'only Turnstile is tapped');
      expect(page.disposed, isTrue);
    });

    test('a sheet closed with no token fails', () async {
      final page = _page(token: (_) => '');
      final solver = solverFor([page])
        ..presenter = ({
          required page,
          required site,
          required cleared,
        }) async => ChallengeSheetResult.closed;
      await expectLater(
        captchas(solver)
            .solve(siteKey: _hcaptchaKey, url: _url, personWaiting: true),
        throwsA(isA<CaptchaException>()),
      );
    });

    test("don't ask again in its sheet fails, and quiets the site", () async {
      final page = _page(token: (_) => '');
      final solver = solverFor([page])
        ..presenter = ({
          required page,
          required site,
          required cleared,
        }) async => ChallengeSheetResult.quiet;
      await expectLater(
        captchas(solver)
            .solve(siteKey: _hcaptchaKey, url: _url, personWaiting: true),
        throwsA(isA<CaptchaException>()),
      );
      expect(store.isQuiet('example.com'), isTrue);
    });

    test('a quiet site is not asked, as if nobody were waiting', () async {
      final pages = PageFactory([_page(token: (_) => 'tok')]);
      final sites = <String>[];
      final solver = ClearanceSolver(
        store: store,
        siteKeys: _keys,
        openPage: pages.call,
      )..presenter = _person(sites);
      store.setQuiet('example.com', true);
      await expectLater(
        captchas(solver)
            .solve(siteKey: _hcaptchaKey, url: _url, personWaiting: true),
        throwsA(isA<CaptchaException>()),
      );
      expect(pages.opened, 0);
      expect(sites, isEmpty);
      expect(solver.checks['example.com']!.state, CheckState.needsYou);
    });

    test('a key that renders no widget (reCAPTCHA v3) fails at once', () async {
      final sites = <String>[];
      final page = _page(token: (_) => '', hasWidget: false, render: 'failed');
      final solver = solverFor([page])..presenter = _person(sites);
      await expectLater(
        captchas(solver)
            .solve(siteKey: _recaptchaKey, url: _url, personWaiting: true),
        throwsA(isA<CaptchaException>()),
      );
      expect(sites, isEmpty);
      expect(page.disposed, isTrue);
    });

    test('its sheet waits for one already showing', () async {
      final sites = <String>[];
      final verifyLeft = Completer<ChallengeSheetResult>();
      final captchaPage = _page(token: (_) => sites.length > 1 ? 'solved' : '');
      final solver =
          solverFor([
              FakePage(const [Step.check()]),
              captchaPage,
            ])
            ..presenter =
                ({required page, required site, required cleared}) async {
                  sites.add(site);
                  if (site == 'other.com') return verifyLeft.future;
                  await cleared;
                  return ChallengeSheetResult.verified;
                };
      final verified = solver.verify('other.com');
      await pumpEventQueue();
      final token = captchas(solver)
          .solve(siteKey: _hcaptchaKey, url: _url, personWaiting: true);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(sites, ['other.com']);
      verifyLeft.complete(ChallengeSheetResult.closed);
      expect(await token, 'solved');
      expect(sites, ['other.com', 'example.com']);
      await verified;
    });
  });

  // As a check's own sheet (check_opens_by_itself_test.dart; plan 4A, Ruling
  // 4A-R7).
  group('its sheet, by itself,', () {
    late FakeSheets sheets;

    setUp(() => sheets = FakeSheets());

    /// Fails to solve a captcha of the site's, for a call that still waits as
    /// long as [waits] says.
    Future<void> fails(
      ClearanceSolver solver, {
      String key = _hcaptchaKey,
      bool Function()? waits,
    }) => expectLater(
      captchas(solver).solve(
        siteKey: key,
        url: _url,
        personWaiting: true,
        stillWaiting: waits,
        source: _source,
      ),
      throwsA(isA<CaptchaException>()),
    );

    /// The site's row asks for Verify, on the captcha's page.
    void expectNeedsYou(ClearanceSolver solver) {
      final check = solver.checks['example.com']!;
      expect(check.state, CheckState.needsYou);
      expect(check.sources, {_source});
      expect(store['example.com']!.checkUrl, _url);
    }

    test("opens only while the call that asked still waits: Turnstile's tries "
        'run to their end, and a call over by then gets none', () async {
      var waits = true;
      final page = _page(
        token: (page) {
          // Over with the last tap: the person would be asked next.
          if (page.taps.length == 3) waits = false;
          return '';
        },
      );
      final solver = solverFor([page])..presenter = sheets.present;
      await fails(solver, key: _turnstileKey, waits: () => waits);
      expect(page.taps, hasLength(3));
      expect(page.disposed, isTrue);
      expect(sheets.sites, isEmpty);
      expectNeedsYou(solver);
    });

    test('is asked again when its turn comes: a call that is over by then '
        'gets none', () async {
      sheets.stay = true;
      var waits = true;
      var asked = false;
      final solver = solverFor([
        FakePage(const [Step.check()]),
        _page(
          token: (_) {
            // Read only once the person is asked: it is in line by then.
            asked = true;
            return '';
          },
        ),
      ])..presenter = sheets.present;
      final verified = solver.verify('other.com');
      await until(() => sheets.sites.isNotEmpty);
      final failed = fails(solver, waits: () => waits);
      await until(() => asked);
      waits = false;
      sheets
        ..stay = false
        ..leave();
      await failed;
      await verified;
      expect(sheets.sites, ['other.com']);
      expectNeedsYou(solver);
    });

    ClearanceSolver over(List<FakePage> pages) => ClearanceSolver(
      store: store,
      siteKeys: _keys,
      openPage: PageFactory(pages).call,
      pollEvery: const Duration(milliseconds: 2),
      needsPersonAfter: const Duration(milliseconds: 20),
    )..presenter = sheets.present;

    test('stays once it is open, also when the call ends right then: what the '
        'person solves there counts', () async {
      sheets.stay = true;
      var waits = true;
      var solved = false;
      final page = _page(token: (_) => solved ? 'earned' : '');
      final solver = over([page])
        ..presenter = ({required page, required site, required cleared}) {
          waits = false;
          return sheets.present(page: page, site: site, cleared: cleared);
        };
      final token = captchas(solver).solve(
        siteKey: _hcaptchaKey,
        url: _url,
        personWaiting: true,
        stillWaiting: () => waits,
      );
      await until(() => sheets.sites.isNotEmpty);
      final reads = page.evaluated.length;
      await until(() => page.evaluated.length > reads + 3);
      expect(page.disposed, isFalse);
      solved = true;
      await sheets.cleared;
      sheets.leave(ChallengeSheetResult.verified);
      expect(await token, 'earned');
    });

    test("closed, counts as the site's check closed: the site needs you, and "
        'neither a captcha nor the check opens by itself for two '
        'minutes', () async {
      final solver = over([_page(token: (_) => ''), _check()]);
      await fails(solver);
      expect(sheets.sites, ['example.com']);
      expectNeedsYou(solver);
      await fails(solver);
      final check = await solver.solve(
        Uri.parse('https://www.example.com/'),
        personWaiting: true,
      );
      expect(check.result, SolveResult.needsPerson);
      expect(sheets.sites, ['example.com']);
    });

    test('closed, keeps the next in line for its site shut too', () async {
      sheets.stay = true;
      final inLine = <FakePage>{};
      final solver = solverFor([
        for (var i = 0; i < 2; i++)
          _page(
            token: (page) {
              // Read only once the person is asked: it is in line by then.
              inLine.add(page);
              return '';
            },
          ),
      ])..presenter = sheets.present;
      final failed = [fails(solver), fails(solver)];
      await until(() => inLine.length == 2);
      sheets
        ..stay = false
        ..leave();
      await Future.wait(failed);
      expect(sheets.sites, ['example.com']);
    });

    test("stays shut for two minutes after the site's check was "
        'closed', () async {
      final solver = over([_check()]);
      await solver.verify('example.com');
      await fails(solver);
      expect(sheets.sites, ['example.com']);
      expectNeedsYou(solver);
    });

    test('closed by mistake, opens again after Verify, which finds no check '
        'on its page', () async {
      final solver = over([
        _page(token: (_) => ''),
        FakePage(const [Step('Downloads')]),
        _page(token: (_) => sheets.sites.length == 3 ? 'solved' : ''),
      ]);
      await fails(solver);
      sheets.stay = true;
      final verified = solver.verify('example.com');
      await until(() => sheets.sites.length == 2);
      await sheets.cleared;
      sheets.leave(ChallengeSheetResult.verified);
      expect((await verified).result, SolveResult.cleared);
      final token = captchas(solver)
          .solve(siteKey: _hcaptchaKey, url: _url, personWaiting: true);
      await until(() => sheets.sites.length == 3);
      await sheets.cleared;
      sheets.leave(ChallengeSheetResult.verified);
      expect(await token, 'solved');
    });

    test('opens for the next captcha when the last was solved', () async {
      final sites = <String>[];
      final solver = solverFor([
        for (var i = 1; i <= 2; i++)
          _page(token: (_) => sites.length == i ? 'solved' : ''),
      ])..presenter = _person(sites);
      for (var i = 0; i < 2; i++) {
        await captchas(solver)
            .solve(siteKey: _hcaptchaKey, url: _url, personWaiting: true);
      }
      expect(sites, ['example.com', 'example.com']);
    });
  });

  // The line that every sheet stands in, a check's or a captcha's.
  group('in line behind another sheet,', () {
    late FakeSheets sheets;
    late PageFactory pages;
    late ClearanceSolver solver;

    /// The captchas' pages whose token was read: they stand in line by then.
    final inLine = <FakePage>{};

    /// The captchas' pages a script ran in while they showed a bot check.
    final readEarly = <FakePage>{};

    /// How many sheets the test has waited for ([opens]).
    var seen = 0;

    setUp(() {
      seen = 0;
      sheets = FakeSheets()..stay = true;
      inLine.clear();
      readEarly.clear();
    });

    void build(List<FakePage> pageList, {int parallel = 2}) {
      pages = PageFactory(pageList);
      solver = ClearanceSolver(
        store: store,
        siteKeys: _keys,
        openPage: pages.call,
        parallel: parallel,
        pollEvery: const Duration(milliseconds: 2),
        needsPersonAfter: const Duration(milliseconds: 20),
        tapEvery: const Duration(milliseconds: 20),
      )..presenter = sheets.present;
      addTearDown(solver.dispose);
    }

    /// A page with a captcha, solved once [site]'s sheet is open; its first
    /// [checks] looks show a bot check.
    FakePage captcha([String? site, int checks = 0]) => _page(
      steps: [
        for (var i = 0; i < checks; i++) const Step.check(),
        const Step('Downloads'),
      ],
      token: (page) {
        inLine.add(page);
        if (page.looks <= checks) readEarly.add(page);
        return site != null && sheets.sites.last == site ? 'of $site' : '';
      },
    );

    Future<String> ask(String site, {bool Function()? waits}) =>
        captchas(solver).solve(
          siteKey: _hcaptchaKey,
          url: 'https://$site/download',
          personWaiting: true,
          stillWaiting: waits,
          source: _source,
        );

    /// Waits for the next sheet, open by now or not: [site]'s.
    Future<void> opens(String site) async {
      await until(() => sheets.sites.length > seen);
      expect(sheets.sites[seen++], site);
    }

    /// The person solves the captcha in the sheet open now.
    Future<void> solves() async {
      await sheets.cleared;
      sheets.leave(ChallengeSheetResult.verified);
    }

    test('captchas that hold every page give one up to a check at the front '
        'that has none, the last in line first, and it gets another at its '
        'turn', () async {
      final going = _SlowToClose();
      final a = captcha('a.com');
      final b = captcha();
      final again = captcha('b.com', 3);
      build([going, _check(), a, b, _check(), again]);
      final first = solver.verify('first.com');
      await opens('first.com');
      final checked = solver.solve(
        Uri.parse('https://check.org/'),
        personWaiting: true,
      );
      await until(() => solver.parkedSites.isNotEmpty);
      final tokenOfA = ask('a.com');
      await until(() => inLine.contains(a));
      expect(solver.parkedSites, isEmpty);
      final tokenOfB = ask('b.com');
      sheets.leave();
      await until(() => inLine.contains(b));
      going.gone.complete();
      await opens('check.org');
      expect([a.disposed, b.disposed], [false, true]);
      await first;

      sheets.leave();
      expect((await checked).result, SolveResult.needsPerson);
      await opens('a.com');
      await solves();
      expect(await tokenOfA, 'of a.com');
      await opens('b.com');
      expect(again.loaded, 'https://b.com/download');
      expect(readEarly, isEmpty);
      await solves();
      expect(await tokenOfB, 'of b.com');
      expect(pages.open, 0);
    });

    test('one that joins it while the front waits for room gives its page '
        'up: to a check, and to a captcha that gave its own up', () async {
      final a = captcha();
      final b = captcha();
      build([
        _check(),
        _check(),
        a,
        _check(),
        b,
        captcha('a.com'),
        captcha('b.com'),
      ], parallel: 1);
      // Kept warm, until first.com needs the only page.
      await solver.solve(Uri.parse('https://check.org/'));
      final first = solver.verify('first.com');
      await opens('first.com');
      final checked = solver.solve(
        Uri.parse('https://check.org/'),
        personWaiting: true,
      );
      final tokenA = ask('a.com');
      sheets.leave();
      await opens('check.org');
      expect([a.loaded, a.disposed], ['https://a.com/download', true]);
      await first;
      final tokenB = ask('b.com');
      sheets.leave();
      await checked;
      await opens('a.com');
      expect([b.loaded, b.disposed], ['https://b.com/download', true]);
      await solves();
      expect(await tokenA, 'of a.com');
      await opens('b.com');
      await solves();
      expect(await tokenB, 'of b.com');
    });

    test('the page of one that was shown is closed before the next has its '
        'turn: the others keep theirs', () async {
      final last = captcha('b.com');
      build([captcha('a.com'), last, _check()]);
      final tokenA = ask('a.com');
      await opens('a.com');
      final verified = solver.verify('check.org');
      final tokenB = ask('b.com');
      await until(() => inLine.contains(last));
      await solves();
      expect(await tokenA, 'of a.com');
      await opens('check.org');
      expect(last.disposed, isFalse);
      sheets.leave();
      await verified;
      await opens('b.com');
      await solves();
      expect(await tokenB, 'of b.com');
      expect(pages.opened, 3);
    });

    for (final (words, before) in [
      ('waits for room', const <String>[]),
      ("waits behind another site's, which does", const ['other.org']),
    ]) {
      test("one gives its page up when the front waits for its own site's "
          'hidden try, which $words', () async {
        final going = _SlowToClose();
        final a = captcha();
        final tried = _check();
        build([
          going,
          a,
          for (final _ in before) _check(),
          tried,
          captcha('a.com'),
        ], parallel: 1);
        final first = solver.verify('first.com');
        await opens('first.com');
        final token = ask('a.com');
        final verified = solver.verify('check.org');
        for (final site in [...before, 'check.org']) {
          unawaited(solver.solve(Uri.parse('https://$site/')));
        }
        sheets.leave();
        await until(() => inLine.contains(a));
        going.gone.complete();
        await opens('check.org');
        expect([a.disposed, tried.disposed], [true, false]);
        await first;
        sheets.leave();
        await verified;
        await opens('a.com');
        await solves();
        expect(await token, 'of a.com');
      });
    }

    test('one gives its page to the front, not to the hidden tries of other '
        'sites that wait for room as well', () async {
      var waits = true;
      final a = captcha();
      final front = _check();
      build([_check(), _check(), a, _check(), front, _check()]);
      final first = solver.verify('first.com');
      await opens('first.com');
      final checked = solver.solve(
        Uri.parse('https://check.org/'),
        personWaiting: true,
      );
      await until(() => solver.parkedSites.isNotEmpty);
      final failed = expectLater(
        ask('a.com', waits: () => waits),
        throwsA(isA<CaptchaException>()),
      );
      await until(() => inLine.contains(a));
      // The first takes the place of first.com's page, the second finds none.
      final tries = [
        for (final site in ['one.org', 'two.org'])
          solver.solve(Uri.parse('https://$site/')),
      ];
      await pumpEventQueue();
      sheets.leave();
      await opens('check.org');
      expect([a.disposed, front.loaded], [true, 'https://check.org/']);

      waits = false;
      await failed;
      sheets.leave();
      await Future.wait([first, checked, ...tries]);
      expect(sheets.sites, ['first.com', 'check.org']);
    });

    test('one whose request is over leaves at once, and its page with it; '
        'nobody else gets that page before', () async {
      var waits = true;
      final a = captcha();
      final other = _check();
      build([_check(), a, other, _check()]);
      final first = solver.verify('first.com');
      await opens('first.com');
      final failed = expectLater(
        ask('a.com', waits: () => waits),
        throwsA(isA<CaptchaException>()),
      );
      await until(() => inLine.contains(a));
      final tried = solver.solve(Uri.parse('https://other.org/'));
      final reads = a.evaluated.length;
      await until(() => a.evaluated.length > reads + 3);
      expect([a.disposed, pages.opened], [false, 2]);

      waits = false;
      await failed;
      expect(a.disposed, isTrue);
      expect(solver.checks['a.com']!.state, CheckState.needsYou);
      expect((await tried).result, SolveResult.needsPerson);
      expect(other.loaded, 'https://other.org/');
      expect(solver.checks['first.com']!.state, CheckState.opening);
      // Its turn passes it over: the next in line opens.
      final last = solver.verify('last.net');
      sheets.leave();
      await first;
      await opens('last.net');
      sheets.leave();
      await last;
      expect(sheets.sites, ['first.com', 'last.net']);
    });

    for (final (words, renders) in [
      ('one that is over by the time its new page is there opens none', true),
      ('one whose new page fails opens none', false),
    ]) {
      test('$words: its site needs you, and the next in line opens', () async {
        var waits = true;
        final a = captcha();
        final again = renders
            ? captcha()
            : _page(token: (_) => '', hasWidget: false, render: 'failed');
        build([_check(), _check(), a, _check(), again, _check()], parallel: 1);
        await solver.solve(Uri.parse('https://check.org/'));
        final first = solver.verify('first.com');
        await opens('first.com');
        final checked = solver.solve(
          Uri.parse('https://check.org/'),
          personWaiting: true,
        );
        final failed = expectLater(
          ask('a.com', waits: () => waits),
          throwsA(isA<CaptchaException>()),
        );
        sheets.leave();
        await opens('check.org');
        await first;
        final last = solver.verify('last.net');
        // Until its turn: its new page takes a while.
        final gate = pages.gate = Completer<void>();
        sheets.leave();
        await checked;
        await until(() => pages.opened == 5);
        if (renders) waits = false;
        pages.gate = null;
        gate.complete();
        await failed;
        expect(solver.checks['a.com']!.state, CheckState.needsYou);
        await opens('last.net');
        expect(again.disposed, isTrue);
        sheets.leave();
        await last;
        expect(sheets.sites, ['first.com', 'check.org', 'last.net']);
      });
    }

    test('a token it gets there is its answer at once, whatever becomes of '
        "its site's sheet before it", () async {
      var got = '';
      final page = _page(
        token: (page) {
          inLine.add(page);
          return got;
        },
      );
      build([captcha(), page]);
      final failed = expectLater(
        ask('a.com'),
        throwsA(isA<CaptchaException>()),
      );
      await opens('a.com');
      final token = ask('a.com');
      await until(() => inLine.contains(page));
      got = 'by itself';
      expect(await token.timeout(const Duration(seconds: 5)), 'by itself');
      expect(page.disposed, isTrue);
      sheets.leave();
      await failed;
      expect(sheets.sites, ['a.com']);
    });

    test('one whose site was made quiet while it was tried does not even '
        'stand in it', () async {
      final a = _page(
        token: (page) {
          // With the last tap: the person would be asked next.
          if (page.taps.length == 3) store.setQuiet('a.com', true);
          return '';
        },
      );
      build([_check(), a]);
      solver.canTap = solver.isolatedWorlds = true;
      final first = solver.verify('first.com');
      await opens('first.com');
      await expectLater(
        captchas(solver)
            .solve(
              siteKey: _turnstileKey,
              url: 'https://a.com/download',
              personWaiting: true,
            )
            .timeout(const Duration(seconds: 5)),
        throwsA(isA<CaptchaException>()),
      );
      expect(a.disposed, isTrue);
      expect(solver.checks['first.com']!.state, CheckState.opening);
      sheets.leave();
      await first;
    });
  });

  test('an unknown key, or no page to solve it on, fails at once', () async {
    final pages = PageFactory([_page(token: (_) => 'tok')]);
    final solver = ClearanceSolver(
      store: store,
      siteKeys: _keys,
      openPage: pages.call,
    );
    await expectLater(
      captchas(solver).solve(siteKey: 'abc', url: _url, personWaiting: true),
      throwsA(isA<CaptchaException>()),
    );
    await expectLater(
      captchas(solver)
          .solve(siteKey: _turnstileKey, url: '', personWaiting: true),
      throwsA(isA<CaptchaException>()),
    );
    expect(pages.opened, 0);
  });
}

/// A check's page whose browser is not [gone] until the test says so: its
/// place is free before, as with a real one.
final class _SlowToClose extends FakePage {
  _SlowToClose() : super(const [Step.check()]);

  final gone = Completer<void>();

  @override
  Future<void> dispose() async {
    await super.dispose();
    await gone.future;
  }
}
