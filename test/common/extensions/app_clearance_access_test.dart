// The app's clearance access (plan 2D-13): AppClearanceAccess over v2's
// `Clearance.instance`, the one store and solver every extension kind shares.
//
// v2's engine was the oracle: its page check (`_clearedPageCheck`, which ran
// `triagePage` and `ClearanceBroker.solve`) and its captcha path
// (`_solveCaptcha`). AppClearanceAccess imports neither the triage nor the
// captcha solver (v2 files that new code may not import, facts §4.6), so
// the triage is checked against v2's own function here.
//
// `Clearance.instance` is the process's: the group that needs it before it is
// set up runs first, and each later test sets it up afresh.
import 'dart:io';

import 'package:challenge_browser/challenge_browser.dart'
    show ChallengeSheetResult;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_extensions/sky_extensions.dart' show ExtensionHttpException;
import 'package:skystream/common/extensions/app_clearance_access.dart';
import 'package:skystream/core/logger/app_logger.dart' show talker;
import 'package:skystream/core/network/clearance/captcha_solver.dart'
    show CaptchaException, Captchas;
import 'package:skystream/core/network/clearance/challenge_triage.dart'
    show Triage, triagePage;
import 'package:skystream/core/network/clearance/clearance.dart';
import 'package:skystream/core/network/clearance/clearance_solver.dart';
import 'package:skystream/core/network/clearance/clearance_store.dart';
import 'package:skystream/core/network/clearance/site_keys.dart';

import '../../core/network/clearance/fakes.dart';

/// The Public Suffix List, which the clearance reads site names with.
final _keys = SiteKeys.parse(
  File('assets/clearance/public_suffix_list.dat').readAsStringSync(),
);

/// The head of Anubis' check page, which answers 200: only the body tells it.
const _anubis =
    '<!doctype html><html><head><title>Making sure you&#39;re not a bot!'
    '</title><link rel="stylesheet" '
    'href="/.within.website/x/xess/xess.min.css">';

/// The head of HostAdmin's check page, a 200 that sets its own cookie.
const _hostAdmin = '<html><head><title>Verification...</title></head>';

/// A page that is no check.
const _results = '<html><head><title>Results</title></head><body>x</body>';

const _html = {
  'content-type': ['text/html; charset=utf-8'],
};

/// The agent a solve earned its cookies under.
const _agent = 'ClearedAgent/1.0';

/// A person's sign-in on the site, in the app's browser beside a check's
/// cookies: never a plugin's to have.
const _session = StoredCookie(
  name: 'sessionid',
  value: 'signed-in',
  domain: '.example.com',
);

/// Cloudflare's bot-management cookie: a check's own.
const _bm = StoredCookie(name: '__cf_bm', value: 'bm', domain: '.example.com');

/// Addresses that are no web address: schemes the challenge browser's native
/// loaders would open (a share on the network, a Windows handler, script),
/// and one with no host (Ruling 2E-38).
const _notWeb = [
  'file://evil.test/share',
  'smb://evil.test/x',
  'ms-msdt://x',
  'javascript://evil.test/%0Aalert(1)',
  'https:///no-host',
  // Outside any block-list: sky_net's one rule is an allow-list (Rulings
  // 2E-47 and 2E-48).
  'ws://evil.test/x',
  'gopher://evil.test/x',
  'ftp://evil.test/x',
  'data:text/html,x',
];

void main() {
  const access = AppClearanceAccess();

  group('before the clearance is ready', () {
    test('a check page is not cleared, the headers stay as they are, and a '
        "captcha is refused in v2's words", () async {
      expect(
        Clearance.instance.isReady,
        isFalse,
        reason: 'this group runs before the rest set the clearance up',
      );
      expect(
        await access.clearPageCheck(
          Uri.parse('https://a.site.test/x'),
          200,
          _anubis,
          headers: _html,
        ),
        isFalse,
      );
      final headers = {'Referer': 'https://site.test/'};
      expect(
        access.withClearance(Uri.parse('https://site.test/'), headers),
        headers,
      );
      await expectLater(
        access.solveCaptcha(
          '0x4AAAAAAAkB2nGLjpB0hLFZ',
          Uri.parse('https://site.test/get'),
          personWaiting: true,
        ),
        throwsA(
          isA<ExtensionHttpException>().having(
            (e) => e.message,
            'message',
            "Captchas can't be solved yet",
          ),
        ),
      );
    });

    test('a site is not solved for a plugin: the answer is null', () async {
      expect(Clearance.instance.isReady, isFalse);
      expect(
        await access.solveSite(
          Uri.parse('https://www.example.com/movie/1'),
          personWaiting: true,
          checkSource: 'nuvio:a',
        ),
        isNull,
      );
    });
  });

  group('once it is ready', () {
    late ClearanceStore store;
    late _Solver solver;

    setUp(() {
      store = ClearanceStore();
      solver = _Solver(store: store, siteKeys: _keys);
      Clearance.instance.debugUse(
        store: store,
        siteKeys: _keys,
        solver: solver,
      );
    });

    /// Gives [site] a clearance of [cookies], by name and value, for every
    /// path of the site and its subdomains.
    void clear(String site, Map<String, String> cookies) => store.recordSolve(
      site,
      cookies: [
        for (final MapEntry(:key, :value) in cookies.entries)
          StoredCookie(name: key, value: value, domain: '.$site'),
      ],
      agent: _agent,
      url: 'https://$site/',
    );

    group('withClearance', () {
      test("merges the site's clearance into the headers, as v2's did: its "
          'cookies win, and its agent goes where the plugin set none', () {
        clear('site.test', {'cf_clearance': 'abc'});
        expect(
          access.withClearance(Uri.parse('https://w1.site.test/x'), {
            'Referer': 'https://site.test/',
            'Cookie': 'session=1; cf_clearance=old',
          }),
          {
            'Referer': 'https://site.test/',
            'Cookie': 'session=1; cf_clearance=abc',
            'User-Agent': _agent,
          },
        );
        expect(
          access.withClearance(Uri.parse('https://other.test/'), {'A': 'b'}),
          {'A': 'b'},
          reason: 'a site with no clearance',
        );
      });

      test('a cookie for https alone goes to an https address, and stays '
          'behind over http', () {
        store.recordSolve(
          'site.test',
          cookies: const [
            StoredCookie(
              name: 'cf_clearance',
              value: 'abc',
              domain: '.site.test',
              secure: true,
            ),
          ],
          agent: _agent,
          url: 'https://site.test/',
        );
        expect(access.withClearance(Uri.parse('https://w1.site.test/x'), {}), {
          'Cookie': 'cf_clearance=abc',
          'User-Agent': _agent,
        });
        expect(
          access.withClearance(Uri.parse('http://w1.site.test/x'), {
            'Referer': 'http://site.test/',
          }),
          {'Referer': 'http://site.test/'},
        );
      });

      test('with no headers of its own, it gives one Cookie header whose names '
          "are the clearance's own cookies (Ruling 2D-47): what "
          '`clearanceCookieNames` reads', () {
        store.recordSolve(
          'site.test',
          cookies: const [
            StoredCookie(
              name: 'cf_clearance',
              value: 'abc',
              domain: '.site.test',
            ),
            StoredCookie(name: '__cf_bm', value: 'x=y', domain: '.site.test'),
            StoredCookie(
              name: 'elsewhere',
              value: '1',
              domain: '.site.test',
              path: '/other',
            ),
          ],
          agent: _agent,
          url: 'https://site.test/',
        );
        final site = Uri.parse('https://site.test');
        final headers = access.withClearance(site, const <String, String>{});
        final cookie = headers.entries
            .where((e) => e.key.toLowerCase() == 'cookie')
            .single
            .value;
        expect([
          for (final pair in cookie.split(';'))
            pair.substring(0, pair.indexOf('=')).trim(),
        ], Clearance.instance.forUri(site)!.cookies.keys.toList());
        expect(Clearance.instance.forUri(site)!.cookies.keys, [
          'cf_clearance',
          '__cf_bm',
        ]);
      });
    });

    group('clearPageCheck', () {
      test("an Anubis page answering 200 is solved through the clearance's "
          'solver, filed under its plugin, with the person asked only when one '
          'waits; the request then goes again', () async {
        final url = Uri.parse('https://a.site.test/search?q=x');
        expect(
          await access.clearPageCheck(
            url,
            200,
            _anubis,
            headers: _html,
            personWaiting: true,
            checkSource: 'js:com_a__sub1',
          ),
          isTrue,
        );
        expect(solver.solves, [(url: url, personWaiting: true)]);
        final met = Clearance.instance.checks.since(DateTime(2000)).single;
        expect(met.site, 'site.test');
        expect(met.sources, {'js:com_a__sub1'});
        expect(store['site.test']!.checkUrl, 'https://a.site.test/search');

        // A plugin searching: nobody waits.
        store.clear();
        expect(
          await access.clearPageCheck(
            Uri.parse('https://other.test/'),
            200,
            _anubis,
            headers: _html,
          ),
          isTrue,
        );
        expect(solver.solves.last.personWaiting, isFalse);
      });

      // Plan 4A, Ruling 4A-R7.
      test('the solver is given what says whether the plugin still '
          'waits', () async {
        bool waits() => true;
        await access.clearPageCheck(
          Uri.parse('https://a.site.test/'),
          200,
          _anubis,
          headers: _html,
          personWaiting: true,
          stillWaiting: waits,
        );
        expect(solver.stillWaiting, same(waits));
      });

      test("HostAdmin's page is a check only with its own cookie", () async {
        expect(
          await access.clearPageCheck(
            Uri.parse('https://site.test/'),
            200,
            _hostAdmin,
            headers: const {
              ..._html,
              'set-cookie': ['ha-waf-token=1; Path=/'],
            },
          ),
          isTrue,
        );
        expect(solver.solves, hasLength(1));
        store.clear();
        expect(
          await access.clearPageCheck(
            Uri.parse('https://site.test/'),
            200,
            _hostAdmin,
            headers: _html,
          ),
          isFalse,
        );
        expect(solver.solves, hasLength(1), reason: 'no cookie, no check');
      });

      test('a page that is no check, a status other than 200 or an answer '
          'that is not HTML is never solved', () async {
        final url = Uri.parse('https://site.test/');
        expect(
          await access.clearPageCheck(url, 200, _results, headers: _html),
          isFalse,
        );
        expect(
          await access.clearPageCheck(url, 403, _anubis, headers: _html),
          isFalse,
        );
        expect(
          await access.clearPageCheck(
            url,
            200,
            _anubis,
            headers: const {
              'content-type': ['application/json'],
            },
          ),
          isFalse,
        );
        expect(solver.solves, isEmpty);
        expect(Clearance.instance.checks.since(DateTime(2000)), isEmpty);
      });

      test('a site whose clearance is fresh is not solved again: the request '
          'goes again with it, as v2 sent it', () async {
        clear('site.test', {'cf_clearance': 'abc'});
        expect(
          await access.clearPageCheck(
            Uri.parse('https://site.test/x'),
            200,
            _anubis,
            headers: _html,
          ),
          isTrue,
        );
        expect(solver.solves, isEmpty);
      });

      test('a solve that leaves no clearance sends nothing again', () async {
        solver.clears = false;
        expect(
          await access.clearPageCheck(
            Uri.parse('https://site.test/x'),
            200,
            _anubis,
            headers: _html,
          ),
          isFalse,
        );
        expect(solver.solves, hasLength(1));
      });

      // The check page loads the address it is solved at, and the challenge
      // browser's native loaders take any scheme (Ruling 2E-38).
      test('an address that is no web address is no check: nothing is asked, '
          'and nothing noted; an http and an https one are', () async {
        for (final url in _notWeb) {
          expect(
            await access.clearPageCheck(
              Uri.parse(url),
              200,
              _anubis,
              headers: _html,
              personWaiting: true,
            ),
            isFalse,
            reason: url,
          );
        }
        expect(solver.solves, isEmpty);
        expect(Clearance.instance.checks.since(DateTime(2000)), isEmpty);
        expect(store.isFresh('evil.test'), isFalse);
        for (final url in ['http://web.test/x', 'https://other.test/x']) {
          expect(
            await access.clearPageCheck(
              Uri.parse(url),
              200,
              _anubis,
              headers: _html,
            ),
            isTrue,
            reason: url,
          );
        }
        expect(
          [for (final solve in solver.solves) '${solve.url}'],
          ['http://web.test/x', 'https://other.test/x'],
        );
      });
    });

    group('solveCaptcha', () {
      late _Captchas captchas;

      setUp(() {
        captchas = _Captchas();
        Clearance.instance.debugUseCaptchas(captchas);
      });
      tearDown(() => Clearance.instance.debugUseCaptchas(null));

      test('answers the token, asking with the person waiting and the plugin '
          'named, as v2 asked', () async {
        expect(
          await access.solveCaptcha(
            '0x4AAAAAAAkB2nGLjpB0hLFZ',
            Uri.parse('https://a.site.test/get'),
            personWaiting: true,
            checkSource: 'js:com_a__sub1',
          ),
          'tok',
        );
        expect(captchas.calls, [
          (
            siteKey: '0x4AAAAAAAkB2nGLjpB0hLFZ',
            url: 'https://a.site.test/get',
            personWaiting: true,
            source: 'js:com_a__sub1',
          ),
        ]);
      });

      // Plan 4A, Ruling 4A-R7.
      test('the captchas are given what says whether the plugin still '
          'waits', () async {
        bool waits() => true;
        await access.solveCaptcha(
          'k',
          Uri.parse('https://a.site.test/get'),
          personWaiting: true,
          stillWaiting: waits,
        );
        expect(captchas.stillWaiting, same(waits));
      });

      test("a captcha that gives no token refuses the plugin in v2's words: "
          "the reason alone", () async {
        captchas.error = const CaptchaException('No token');
        await expectLater(
          access.solveCaptcha(
            '0x4AAAAAAAkB2nGLjpB0hLFZ',
            Uri.parse('https://site.test/get'),
            personWaiting: false,
          ),
          throwsA(
            isA<ExtensionHttpException>().having(
              (e) => e.message,
              'message',
              'No token',
            ),
          ),
        );
        expect(captchas.calls.single.personWaiting, isFalse);
        expect(captchas.calls.single.source, isNull);
      });

      test(
        'any other failure is passed on as it is, as v2 passed it',
        () async {
          captchas.error = StateError('the page went away');
          await expectLater(
            access.solveCaptcha(
              '0x4AAAAAAAkB2nGLjpB0hLFZ',
              Uri.parse('https://site.test/get'),
              personWaiting: false,
            ),
            throwsA(isA<StateError>()),
          );
        },
      );
    });
  });

  // Ruling 2E-5: a scraper's own `Cloudflare.solve`.
  group("solveSite, over v2's own solver and store", () {
    late ClearanceStore store;
    late PageFactory pages;
    late ClearanceSolver solver;

    setUp(() {
      // v2's solver logs each solve through the app's logger, which prints
      // outside a release build. No test here reads the log, so it is off
      // while one runs.
      final logging = talker.settings.enabled;
      talker.settings.enabled = false;
      addTearDown(() => talker.settings.enabled = logging);
    });

    /// Sets the clearance up afresh, its hidden pages playing [list], with
    /// the short waits nuvio_check_answers_test.dart gives v2's solver.
    void ready(List<FakePage> list) {
      store = ClearanceStore();
      pages = PageFactory(list);
      solver = ClearanceSolver(
        store: store,
        siteKeys: _keys,
        openPage: pages.call,
        needsPersonAfter: const Duration(milliseconds: 100),
        giveUpAfter: const Duration(milliseconds: 150),
        pollEvery: const Duration(milliseconds: 2),
        callLimit: const Duration(milliseconds: 200),
      );
      addTearDown(solver.dispose);
      Clearance.instance.debugUse(
        store: store,
        siteKeys: _keys,
        solver: solver,
      );
    }

    /// A Cloudflare check that clears in its page, which holds a person's
    /// sign-in and another check cookie beside the clearance.
    List<FakePage> clearing() => [
      FakePage(
        const [Step.check(), Step('Example', clearance: 'fresh')],
        alsoHolds: const [_session, _bm],
      ),
    ];

    test("a check is solved in a hidden page and answered with the check's "
        'cookies and the agent, never the sign-in beside them: what v2 handed '
        'a scraper', () async {
      final url = Uri.parse('https://www.example.com/movie/1');
      ready(clearing());
      final cleared = await access.solveSite(
        url,
        personWaiting: false,
        checkSource: 'nuvio:a',
      );
      expect(cleared?.cookies, {'cf_clearance': 'fresh', '__cf_bm': 'bm'});
      expect(cleared?.userAgent, 'Engine/1.0');
      expect(pages.opened, 1);
    });

    test('a fresh clearance is answered as it is, its cookies for the address '
        'asked: nothing is solved, and no check filed', () async {
      void hold() => store.recordSolve(
        'example.com',
        cookies: const [
          StoredCookie(
            name: 'cf_clearance',
            value: 'held',
            domain: '.example.com',
          ),
          StoredCookie(
            name: '__cf_bm',
            value: 'api',
            domain: '.example.com',
            path: '/api',
          ),
          _session,
        ],
        agent: 'Browser/1.0',
        url: 'https://example.com/',
      );
      final url = Uri.parse('https://example.com/api/list');
      ready([
        FakePage(const [Step.check()]),
      ]);
      hold();
      final cleared = await access.solveSite(
        url,
        personWaiting: true,
        checkSource: 'nuvio:a',
      );
      expect(cleared?.cookies, {'cf_clearance': 'held', '__cf_bm': 'api'});
      expect(cleared?.userAgent, 'Browser/1.0');
      expect(pages.opened, 0);
      expect(Clearance.instance.checks['example.com'], isNull);
    });

    test('a check the solve leaves standing answers null, as v2 answered '
        'none', () async {
      final url = Uri.parse('https://www.example.com/');
      ready([
        FakePage(const [Step.check()]),
      ]);
      expect(
        await access.solveSite(
          url,
          personWaiting: false,
          checkSource: 'nuvio:a',
        ),
        isNull,
      );
      expect(pages.opened, 1);
    });

    test('the check is filed under the source given', () async {
      ready(clearing());
      await access.solveSite(
        Uri.parse('https://www.example.com/movie/1'),
        personWaiting: false,
        checkSource: 'nuvio:vixsrc',
      );
      expect(Clearance.instance.checks['example.com']!.sources, {
        'nuvio:vixsrc',
      });
    });

    // 2G's M4: the clearance store keeps the address a check was met or
    // solved at, in clearances.json, and a plugin's address can hold a key.
    test("the check is noted and solved at the site's root, never at the "
        'address asked; a port of its own is kept', () async {
      final keyed = Uri.parse(
        'https://www.example.com/c2VjcmV0/stream/movie/tt1.json?key=secret',
      );
      ready(clearing());
      await access.solveSite(
        keyed,
        personWaiting: false,
        checkSource: 'nuvio:a',
      );
      expect(store['example.com']!.checkUrl, 'https://www.example.com/');
      expect(pages.pages.single.loaded, 'https://www.example.com/');

      // A check left standing: the solve records nothing over the address
      // the check was noted at.
      ready([
        FakePage(const [Step.check()]),
      ]);
      await access.solveSite(
        keyed,
        personWaiting: false,
        checkSource: 'nuvio:a',
      );
      expect(store['example.com']!.checkUrl, 'https://www.example.com/');

      ready(clearing());
      await access.solveSite(
        Uri.parse('https://www.example.com:8443/api?key=secret'),
        personWaiting: false,
      );
      expect(store['example.com']!.checkUrl, 'https://www.example.com:8443/');
      expect(pages.pages.single.loaded, 'https://www.example.com:8443/');
    });

    test('an http address of a site that is cleared for https alone counts as '
        'cleared: what is sent again goes over https', () async {
      ready(const []);
      store.recordSolve(
        'example.com',
        cookies: const [
          StoredCookie(
            name: 'cf_clearance',
            value: 'held',
            domain: '.example.com',
            secure: true,
          ),
        ],
        agent: _agent,
        url: 'https://www.example.com/',
      );
      final url = Uri.parse('http://www.example.com/a');
      final held = await access.solveSite(url, personWaiting: false);
      expect(held?.cookies, {'cf_clearance': 'held'});
      expect(
        await access.clearPageCheck(url, 200, _anubis, headers: _html),
        isTrue,
      );
      expect(pages.opened, 0);
    });

    test('a check that wants a person opens the check sheet only when one '
        'waits', () async {
      ready([
        FakePage(const [Step.check()]),
      ]);
      var shown = 0;
      solver.presenter =
          ({required page, required site, required cleared}) async {
            shown++;
            return ChallengeSheetResult.closed;
          };
      final url = Uri.parse('https://www.example.com/');
      expect(await access.solveSite(url, personWaiting: false), isNull);
      expect(shown, 0);
      // Over by the time the check wants a person (plan 4A, Ruling 4A-R7).
      expect(
        await access.solveSite(
          url,
          personWaiting: true,
          stillWaiting: () => false,
        ),
        isNull,
      );
      expect(shown, 0);
      expect(await access.solveSite(url, personWaiting: true), isNull);
      expect(shown, 1);
    });

    test('an address with no host is answered null, and noted '
        'nowhere', () async {
      ready([
        FakePage(const [Step.check()]),
      ]);
      expect(
        await access.solveSite(
          Uri.parse('/stream/1'),
          personWaiting: true,
          checkSource: 'nuvio:a',
        ),
        isNull,
      );
      expect(pages.opened, 0);
      expect(Clearance.instance.checks.since(DateTime(2000)), isEmpty);
    });

    // A scraper's `Cloudflare.solve` names the address, and the check page
    // loads it: the challenge browser's native loaders take any scheme
    // (Ruling 2E-38).
    test('an address that is no web address is answered null: no page is '
        'opened, and nothing noted; an http and an https one are '
        'solved', () async {
      ready(clearing());
      for (final url in _notWeb) {
        expect(
          await access.solveSite(
            Uri.parse(url),
            personWaiting: true,
            checkSource: 'nuvio:a',
          ),
          isNull,
          reason: url,
        );
      }
      expect(pages.opened, 0);
      expect(Clearance.instance.checks.since(DateTime(2000)), isEmpty);
      final http = await access.solveSite(
        Uri.parse('http://www.example.com/a'),
        personWaiting: false,
      );
      expect(http?.cookies, {'cf_clearance': 'fresh', '__cf_bm': 'bm'});
      expect(pages.opened, 1);
      final https = await access.solveSite(
        Uri.parse('https://www.example.com/b'),
        personWaiting: false,
      );
      expect(https?.cookies, {'cf_clearance': 'fresh', '__cf_bm': 'bm'});
    });
  });

  test("the page check reads a page as v2's triage does (`triagePage`)", () {
    String? header(Map<String, List<String>> headers, String name) =>
        headers[name]?.join('\n');
    final cases = <(int, Map<String, List<String>>, String)>[
      (200, _html, _anubis),
      (200, const {}, _anubis),
      (
        200,
        const {
          'content-type': ['text/plain'],
        },
        _anubis,
      ),
      (
        200,
        const {
          'content-type': ['TEXT/HTML'],
        },
        _anubis,
      ),
      (404, _html, _anubis),
      (503, _html, _anubis),
      (200, _html, _results),
      (200, _html, _hostAdmin),
      (
        200,
        const {
          ..._html,
          'set-cookie': ['ha-waf-token=1'],
        },
        _hostAdmin,
      ),
      (
        200,
        const {
          ..._html,
          'set-cookie': ['session=1', 'ha-waf-token=1'],
        },
        _hostAdmin,
      ),
      (
        200,
        const {
          'set-cookie': ['ha-waf-token=1'],
        },
        _hostAdmin,
      ),
      (
        200,
        const {
          ..._html,
          'set-cookie': ['session=1'],
        },
        _hostAdmin,
      ),
      (200, _html, ''),
    ];
    for (final (status, headers, body) in cases) {
      expect(
        AppClearanceAccess.isPageCheck(status, headers, body),
        triagePage(status, (name) => header(headers, name), body) ==
            Triage.challenge,
        reason:
            '$status $headers ${body.length > 20 ? body.substring(0, 20) : body}',
      );
    }
  });
}

/// The clearance's solver, which records each solve and, unless [clears] is
/// false, clears the site as a browser would: a cookie under the agent.
final class _Solver extends ClearanceSolver {
  _Solver({required super.store, required super.siteKeys});

  final solves = <({Uri url, bool personWaiting})>[];

  /// What the last solve was given to ask whether the person still waits.
  bool Function()? stillWaiting;
  var clears = true;

  @override
  Future<SolveOutcome> solve(
    Uri url, {
    Uri? filedAs,
    bool personWaiting = false,
    bool Function()? stillWaiting,
  }) async {
    solves.add((url: url, personWaiting: personWaiting));
    this.stillWaiting = stillWaiting;
    if (!clears) return const SolveOutcome(SolveResult.failed);
    final site = siteKeys.siteOf(url.host);
    store.recordSolve(
      site,
      cookies: [
        StoredCookie(name: 'cf_clearance', value: 'solved', domain: '.$site'),
      ],
      agent: _agent,
      url: '$url',
    );
    return const SolveOutcome(SolveResult.cleared);
  }
}

/// Captchas that answer what the test sets, and record each ask.
final class _Captchas implements Captchas {
  final calls =
      <({String siteKey, String url, bool personWaiting, String? source})>[];
  Object? error;

  /// What the last ask was given to ask whether the person still waits.
  bool Function()? stillWaiting;

  @override
  Future<String> solve({
    required String siteKey,
    required String url,
    required bool personWaiting,
    bool Function()? stillWaiting,
    String? source,
  }) async {
    calls.add((
      siteKey: siteKey,
      url: url,
      personWaiting: personWaiting,
      source: source,
    ));
    this.stillWaiting = stillWaiting;
    if (error case final error?) throw error;
    return 'tok';
  }
}
