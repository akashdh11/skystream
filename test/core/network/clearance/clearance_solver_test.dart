import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:challenge_browser/challenge_browser.dart';
import 'package:dio/dio.dart';
import 'package:flutter/services.dart' show MethodChannel;
import 'package:flutter/widgets.dart' show AppLifecycleState;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_extensions/sky_extensions.dart' show CallScope;
import 'package:skystream/core/network/clearance/clearance.dart';
import 'package:skystream/core/network/clearance/clearance_interceptor.dart';
import 'package:skystream/core/network/clearance/clearance_solver.dart';
import 'package:skystream/core/network/clearance/clearance_store.dart';
import 'package:skystream/core/network/clearance/site_checks.dart';
import 'package:skystream/core/network/clearance/site_keys.dart';
import 'package:skystream/core/network/clearance/widget_tap.dart';
import 'package:skystream/core/network/link_probe_service.dart';
import 'package:skystream/core/providers/device_info_provider.dart';

import 'fakes.dart';

final _keys = SiteKeys.parse(
  File('assets/clearance/public_suffix_list.dat').readAsStringSync(),
);

ClearanceSolver _solver(
  ClearanceStore store,
  Future<CheckPage> Function() open, {
  int parallel = 3,
  Duration needsPersonAfter = const Duration(milliseconds: 150),
  Duration workAfter = const Duration(milliseconds: 600),
  Duration giveUpAfter = const Duration(milliseconds: 400),
  Duration idlePages = const Duration(milliseconds: 300),
  Duration callLimit = const Duration(milliseconds: 100),
  Duration openLimit = const Duration(seconds: 5),
  Duration ineffectiveHold = const Duration(minutes: 10),
}) => ClearanceSolver(
  store: store,
  siteKeys: _keys,
  openPage: open,
  parallel: parallel,
  pollEvery: const Duration(milliseconds: 2),
  needsPersonAfter: needsPersonAfter,
  workAfter: workAfter,
  giveUpAfter: giveUpAfter,
  idlePages: idlePages,
  callLimit: callLimit,
  openLimit: openLimit,
  ineffectiveHold: ineffectiveHold,
);

/// How far into a check the first tap's slot is, and how far apart the slots
/// of the taps after it are: the solver's `tapAfter` and `tapEvery` in
/// [_tapper].
const _tapAfter = Duration(milliseconds: 40);
const _tapEvery = Duration(milliseconds: 30);

/// A solver that taps: first after [_tapAfter], then every [_tapEvery].
ClearanceSolver _tapper(
  ClearanceStore store,
  Future<CheckPage> Function() open, {
  bool canTap = true,
  bool isolatedWorlds = true,
  bool rtl = false,
  int parallel = 3,
}) => ClearanceSolver(
  store: store,
  siteKeys: _keys,
  openPage: open,
  parallel: parallel,
  pollEvery: const Duration(milliseconds: 2),
  needsPersonAfter: const Duration(milliseconds: 200),
  giveUpAfter: const Duration(milliseconds: 500),
  idlePages: const Duration(milliseconds: 300),
  callLimit: const Duration(milliseconds: 100),
  tapAfter: _tapAfter,
  tapEvery: _tapEvery,
  canTap: canTap,
  isolatedWorlds: isolatedWorlds,
  rtl: rtl,
);

const _box = WidgetBox(56, 304, 912, 68);

/// The check, then the site with a fresh clearance.
List<Step> _clears({String value = 'fresh'}) => [
  const Step.check(),
  const Step.check(),
  Step('Example', clearance: value),
];

void main() {
  late ClearanceStore store;

  setUp(() => store = ClearanceStore());

  group('an outdated Android System WebView', () {
    test('tries nothing: no page opens, and the row says so', () async {
      final pages = PageFactory([
        FakePage(const [Step.check()]),
      ]);
      final solver = _solver(store, pages.call)..engineOutdated = true;
      final outcome = await solver.solve(
        Uri.parse('https://www.example.com/'),
        personWaiting: true,
      );
      expect(outcome.result, SolveResult.outdated);
      expect(pages.opened, 0);
      expect(solver.checks['example.com']!.state, CheckState.outdated);
    });

    test('Verify still shows the check, for the person to try', () async {
      var shown = 0;
      final solver =
          _solver(
              store,
              PageFactory([
                FakePage(const [Step.check()]),
              ]).call,
            )
            ..engineOutdated = true
            ..presenter =
                ({required page, required site, required cleared}) async {
                  shown++;
                  return ChallengeSheetResult.closed;
                };
      await solver.verify('example.com');
      expect(shown, 1);
    });

    test("is older than 120, by the version's major", () {
      expect(ClearanceSolver.engineIsOutdated('119.0.6045.193'), isTrue);
      expect(ClearanceSolver.engineIsOutdated('69.0.3497.100'), isTrue);
      expect(ClearanceSolver.engineIsOutdated('120.0.1'), isFalse);
      expect(ClearanceSolver.engineIsOutdated('133.0.6943.137'), isFalse);
      expect(ClearanceSolver.engineIsOutdated(''), isFalse);
      expect(ClearanceSolver.engineIsOutdated('dev build'), isFalse);
    });
  });

  group("don't ask again", () {
    final url = Uri.parse('https://www.example.com/a');

    test('a person-waiting solve of a quiet site opens no sheet; Verify '
        'still does', () async {
      var shown = 0;
      final solver =
          _solver(
              store,
              PageFactory([
                FakePage(const [Step.check()]),
              ]).call,
            )
            ..presenter =
                ({required page, required site, required cleared}) async {
                  shown++;
                  return ChallengeSheetResult.closed;
                };
      store.setQuiet('example.com', true);
      final outcome = await solver.solve(url, personWaiting: true);
      expect(outcome.result, SolveResult.needsPerson);
      expect(shown, 0);
      expect(solver.checks['example.com']!.state, CheckState.needsYou);
      await solver.verify('example.com');
      expect(shown, 1);
    });

    test('a sheet closed with "don\'t open this automatically" makes the '
        'site quiet', () async {
      final solver =
          _solver(
              store,
              PageFactory([
                FakePage(const [Step.check()]),
              ]).call,
            )
            ..presenter = ({
              required page,
              required site,
              required cleared,
            }) async => ChallengeSheetResult.quiet;
      final outcome = await solver.solve(url, personWaiting: true);
      expect(outcome.result, SolveResult.needsPerson);
      expect(store.isQuiet('example.com'), isTrue);
      expect(solver.checks['example.com']!.state, CheckState.needsYou);
    });
  });

  group("Verify's loop guard", () {
    /// A check that mints a new clearance on every look and comes back.
    List<Step> looping() => [
      for (var i = 0; i < 400; i++) Step.check(clearance: 'loop${i ~/ 2}'),
    ];

    /// Shows the page for [shownFor], or until its check clears.
    CheckPresenter presenter(Duration shownFor) =>
        ({required page, required site, required cleared}) async {
          var done = false;
          await Future.any([
            cleared.then((_) => done = true),
            Future<void>.delayed(shownFor),
          ]);
          return done
              ? ChallengeSheetResult.verified
              : ChallengeSheetResult.closed;
        };

    test('after three loops it starts the check afresh, once, and a site that '
        'loops on says it keeps asking', () async {
      final page = FakePage(looping());
      final solver = _solver(store, PageFactory([page]).call)
        ..presenter = presenter(const Duration(milliseconds: 400));
      store.recordCheck('example.com', 'https://example.com/');
      final outcome = await solver.verify('example.com');
      expect(outcome.result, SolveResult.needsPerson);
      expect(page.loads, 2, reason: 'the first load, and one fresh start');
      expect([for (final d in page.deleted) d.name], ['cf_clearance']);
      expect(solver.checks['example.com']!.state, CheckState.keepsAsking);
    });

    test(
      'a check that clears after the fresh start counts as cleared',
      () async {
        final page = FakePage(looping(), clearsOnReload: true);
        final solver = _solver(store, PageFactory([page]).call)
          ..presenter = presenter(const Duration(milliseconds: 600));
        store.recordCheck('example.com', 'https://example.com/');
        final outcome = await solver.verify('example.com');
        expect(outcome.result, SolveResult.cleared);
        expect(page.loads, 2);
        expect(solver.checks['example.com']!.state, CheckState.cleared);
      },
    );

    test('a check that only waits on the person never restarts', () async {
      final page = FakePage(const [Step.check()]);
      final solver = _solver(store, PageFactory([page]).call)
        ..presenter = presenter(const Duration(milliseconds: 200));
      store.recordCheck('example.com', 'https://example.com/');
      await solver.verify('example.com');
      expect(page.loads, 1);
      expect(page.deleted, isEmpty);
      expect(solver.checks['example.com']!.state, CheckState.needsYou);
    });
  });

  // The root of its host is what the file in clear holds, and may show no check.
  group('Verify of a check that was filed at another address', () {
    final own = Uri.parse('https://api.example.com/of-one-person/list?for=x');
    final root = Uri.parse('https://api.example.com/');

    test('starts the page that waited for the person afresh where its check '
        'is', () async {
      final page = FakePage([
        for (var i = 0; i < 400; i++) Step.check(clearance: 'loop${i ~/ 2}'),
      ], clearsOnReload: true);
      final solver = _solver(store, PageFactory([page]).call)
        ..presenter = ({required page, required site, required cleared}) async {
          await cleared;
          return ChallengeSheetResult.verified;
        };
      final outcome = await solver.solve(
        own,
        filedAs: root,
        personWaiting: true,
      );
      expect(outcome.result, SolveResult.cleared);
      expect(page.loads, 2);
      expect(page.loaded, '$own');
      expect(page.deleted.single.url, '$own');
      expect(store['example.com']!.checkUrl, '$root');
      await solver.dispose();
    });

    test('opens it where the last try did once that page is gone, until the '
        'address is forgotten', () async {
      final pages = PageFactory([
        for (var i = 0; i < 4; i++) FakePage(const [Step.check()]),
      ]);
      final solver =
          _solver(store, pages.call, idlePages: const Duration(milliseconds: 5))
            ..presenter = ({
              required page,
              required site,
              required cleared,
            }) async => ChallengeSheetResult.closed;
      expect(
        (await solver.solve(own, filedAs: root)).result,
        SolveResult.needsPerson,
      );
      for (var i = 0; i < 400 && solver.parkedSites.isNotEmpty; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      await solver.verify('example.com');
      expect(pages.pages[1].loaded, '$own');
      expect(store['example.com']!.checkUrl, '$root');

      await store.forgetAddress('https://api.example.com/of-one-person');
      await solver.verify('example.com');
      expect(pages.pages[2].loaded, '$root');
      await solver.dispose();
    });

    /// A solver whose Verify never finds a page that still waits: it opens one.
    ClearanceSolver freshPages(Future<CheckPage> Function() open) =>
        _solver(store, open, idlePages: const Duration(milliseconds: 5))
          ..presenter = ({
            required page,
            required site,
            required cleared,
          }) async => ChallengeSheetResult.closed;

    /// What [solver]'s Verify opens, in a page of its own out of [pages].
    Future<String?> verified(ClearanceSolver solver, PageFactory pages) async {
      for (var i = 0; i < 400 && solver.parkedSites.isNotEmpty; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      final before = pages.opened;
      await solver.verify('example.com');
      expect(pages.opened, before + 1);
      return pages.pages[before].loaded;
    }

    const film = 'https://www.example.com/film/7';

    test('has the whole address of a page as long as the app runs, and after a '
        'restart the one without its query', () async {
      for (final captcha in [false, true]) {
        store.clear();
        final pages = PageFactory([
          for (var i = 0; i < 4; i++) FakePage(const [Step.check()]),
        ]);
        final solver = freshPages(pages.call);
        if (captcha) {
          solver.notePersonNeeded('example.com', '$film?for=x');
        } else {
          await solver.solve(Uri.parse('$film?for=x'));
        }
        // Verify leaves it as it is, for the next one.
        for (var i = 0; i < 2; i++) {
          expect(await verified(solver, pages), '$film?for=x');
        }
        expect(store['example.com']!.checkUrl, film);
        await solver.dispose();

        final restarted = freshPages(pages.call);
        expect(await verified(restarted, pages), film, reason: '$captcha');
        await restarted.dispose();
      }
    });

    test('has the address of the last try, whatever the store has', () async {
      const other = 'https://www.example.com/film/8';
      const root = 'https://www.example.com/';
      for (final (first, last) in [
        ('$film?for=x', '$other?for=y'),
        ('$film?for=x', other),
        (film, root),
        (film, '$film?for=x'),
      ]) {
        store.clear();
        final pages = PageFactory([
          FakePage(_clears()),
          FakePage(const [Step.check()]),
          FakePage(const [Step.check()]),
        ]);
        final solver = freshPages(pages.call);
        await solver.solve(Uri.parse(first));
        store.recordCheck('example.com', last);
        await solver.solve(Uri.parse(last));
        expect(await verified(solver, pages), last);
        await solver.dispose();
      }
    });

    test('has the address of this run for a check that was filed in an earlier '
        'one', () async {
      store.recordCheck('example.com', film);
      final pages = PageFactory([
        for (var i = 0; i < 2; i++) FakePage(const [Step.check()]),
      ]);
      final solver = freshPages(pages.call);
      const met = 'https://www.example.com/film/8';
      await solver.solve(Uri.parse(met));
      expect(await verified(solver, pages), met);
      expect(store['example.com']!.checkUrl, film);
      await solver.dispose();
    });

    test('has the address of the try when a captcha asks for a person as well, '
        'while it runs or after it', () async {
      const captcha = 'https://www.example.com/captcha?for=y';
      for (final isDuring in [true, false]) {
        store.clear();
        final pages = PageFactory([
          for (var i = 0; i < 2; i++) FakePage(const [Step.check()]),
        ]);
        final solver = freshPages(pages.call);
        final solve = solver.solve(Uri.parse('$film?for=x'));
        if (!isDuring) await solve;
        solver.notePersonNeeded('example.com', captcha);
        await solve;
        expect(await verified(solver, pages), '$film?for=x');
        await solver.dispose();
      }
    });

    test('has the address that waits for a person when a later try met no '
        'check', () async {
      const captcha = 'https://www.example.com/captcha?for=y';
      final pages = PageFactory([
        FakePage(const [Step.check()]),
      ]);
      var tries = 0;
      final solver = freshPages(() async {
        if (tries++ == 0) throw StateError('no page');
        return pages.call();
      });
      solver.notePersonNeeded('example.com', captcha);
      final outcome = await solver.solve(Uri.parse('$film?for=x'));
      expect(outcome.result, SolveResult.failed);
      solver.notePersonNeeded('example.com', '$film?for=z');
      expect(await verified(solver, pages), captcha);
      await solver.dispose();
    });

    test(
      'has the whole address where the WebView is too old for a try',
      () async {
        final pages = PageFactory([
          FakePage(const [Step.check()]),
        ]);
        final solver = freshPages(pages.call)..engineOutdated = true;
        store.recordCheck('example.com', '$film?for=x');
        await solver.solve(Uri.parse('$film?for=x'));
        expect(await verified(solver, pages), '$film?for=x');
        await solver.dispose();
      },
    );

    test('opens a page that was tried after it at its own', () async {
      final pages = PageFactory([
        FakePage(_clears()),
        FakePage(_clears()),
        FakePage(const [Step.check()]),
      ]);
      final solver = _solver(store, pages.call)
        ..presenter = ({
          required page,
          required site,
          required cleared,
        }) async => ChallengeSheetResult.closed;
      final film = Uri.parse('https://www.example.com/film/7');
      await solver.solve(own, filedAs: root);
      await solver.solve(film);
      store.recordCheck('example.com', '$film');
      await solver.verify('example.com');
      expect(pages.pages.last.loaded, '$film');
      await solver.dispose();
    });
  });

  group('taps the checkbox', () {
    final url = Uri.parse('https://www.example.com/a');

    test(
      'a check that clears by itself before the first tap gets none',
      () async {
        final page = FakePage(
          const [],
          clearsAfter: const Duration(milliseconds: 10),
          widget: _box,
        );
        final outcome = await _tapper(
          store,
          PageFactory([page]).call,
        ).solve(url);
        expect(outcome.result, SolveResult.cleared);
        expect(page.taps, isEmpty);
      },
    );

    test("the first tap comes after tapAfter, 25 px in from the widget's start edge", () async {
      final page = FakePage(
        const [Step.check()],
        widget: _box,
        clearsAfterTaps: 1,
      );
      final outcome = await _tapper(store, PageFactory([page]).call).solve(url);
      expect(outcome.result, SolveResult.cleared);
      expect(store['example.com']!.cookies.single.value, 'tapped');
      expect([for (final t in page.taps) (t.x, t.y)], [(81.0, 338.0)]);
      expect(page.taps.single.at, greaterThanOrEqualTo(_tapAfter));
    });

    test('at most three taps, none before its turn, then the person, with the page kept for Verify', () async {
      // A loaded machine runs a poll late: here the first tap's, by 20 ms.
      // The taps keep their turns from the check's start (tapAfter, then
      // every tapEvery), so a late tap is followed sooner by the next one;
      // none comes before its turn.
      final page = FakePage(
        const [Step.check()],
        widget: _box,
        onWidgetBox: (p) {
          if (p.taps.isEmpty) sleep(const Duration(milliseconds: 20));
        },
      );
      final outcome = await _tapper(store, PageFactory([page]).call).solve(url);
      expect(outcome.result, SolveResult.needsPerson);
      expect(page.taps, hasLength(3));
      // The solver gives the taps slots on one timeline from when the check
      // first showed: tapAfter in, then tapEvery apart. A tap goes out at the
      // first look at or after its slot, so on a busy machine one comes late,
      // never early, and a late one can leave the next slot passed already,
      // so that tap follows at the next look. The gap between two taps is
      // therefore not tapEvery under load (5 ms was measured against 30),
      // while the slots, which load can only be late for, hold: they are what
      // is asserted.
      for (var i = 0; i < page.taps.length; i++) {
        expect(
          page.taps[i].at,
          greaterThanOrEqualTo(_tapAfter + _tapEvery * i),
          reason: 'tap ${i + 1} waits for its slot, tapAfter + tapEvery × $i',
        );
      }
      expect(page.disposed, isFalse, reason: 'parked for the sheet');
    });

    test(
      'nothing taps where the platform can\'t (iOS): the person, as before',
      () async {
        final page = FakePage(const [Step.check()], widget: _box);
        final outcome = await _tapper(
          store,
          PageFactory([page]).call,
          canTap: false,
        ).solve(url);
        expect(outcome.result, SolveResult.needsPerson);
        expect(page.taps, isEmpty);
        expect(page.widgetAsked, isEmpty);
      },
    );

    test('a check that clears just before the tap gets none: the page is looked at again first', () async {
      final page = FakePage(
        const [Step.check()],
        widget: _box,
        onWidgetBox: (p) => p.clearNow(),
      );
      final outcome = await _tapper(store, PageFactory([page]).call).solve(url);
      expect(outcome.result, SolveResult.cleared);
      expect(page.taps, isEmpty);
      expect(page.widgetAsked, isNotEmpty);
    });

    test('a widget whose token is already filled gets no tap', () async {
      final page = FakePage(const [
        Step.check(),
      ], widget: const WidgetBox(56, 304, 912, 68, answered: true));
      await _tapper(store, PageFactory([page]).call).solve(url);
      expect(page.taps, isEmpty);
    });

    test("without an isolated world (Android) the tap goes to the widget's fixed place", () async {
      final page = FakePage(const [Step.check()], clearsAfterTaps: 1);
      final outcome = await _tapper(
        store,
        PageFactory([page]).call,
        isolatedWorlds: false,
      ).solve(url);
      expect(outcome.result, SolveResult.cleared);
      expect([for (final t in page.taps) (t.x, t.y)], [(81.0, 338.0)]);
    });

    test("a Cloudflare check that passes into another vendor's gets no more "
        'taps (kinolar.test: then HostAdmin\'s)', () async {
      // The tap itself is what passes the page into HostAdmin's check, not the
      // clock: a clock would give the solver a window to land its first tap
      // in, and a busy machine misses it. HostAdmin's check then shows for 60
      // looks, and looks are a poll (2 ms, at least a millisecond) apart, so
      // that outlasts two tapEvery: a solver that went on tapping would tap
      // again before it clears.
      final page = FakePage(
        const [Step.check()],
        stepsAfterTap: [
          for (var i = 0; i < 60; i++)
            const Step('Verification...', clearance: 'cf'),
          const Step('Kinolar', clearance: 'cf'),
        ],
      );
      final outcome = await _tapper(
        store,
        PageFactory([page]).call,
        isolatedWorlds: false,
      ).solve(url);
      expect(outcome.result, SolveResult.cleared);
      expect(
        page.taps,
        hasLength(1),
        reason:
            "Cloudflare's check is tapped, and not again once HostAdmin's "
            'check shows',
      );
    });

    test('in Arabic or Hebrew the blind taps start at the raised row, then '
        'try the other', () async {
      final page = FakePage(const [Step.check()]);
      final solver = _tapper(
        store,
        PageFactory([page]).call,
        isolatedWorlds: false,
        rtl: true,
      )..widgetRaised = true;
      await solver.solve(url);
      expect(
        [for (final t in page.taps) (t.x, t.y)],
        [(943.0, 314.5), (943.0, 314.5), (943.0, 338.0)],
      );
    });

    test('a right-to-left language mirrors the fixed place', () async {
      final page = FakePage(const [Step.check()], clearsAfterTaps: 1);
      await _tapper(
        store,
        PageFactory([page]).call,
        isolatedWorlds: false,
        rtl: true,
      ).solve(url);
      expect([for (final t in page.taps) (t.x, t.y)], [(943.0, 338.0)]);
    });

    test('with an isolated world, no widget found means no tap', () async {
      final page = FakePage(const [Step.check()]);
      final outcome = await _tapper(store, PageFactory([page]).call).solve(url);
      expect(outcome.result, SolveResult.needsPerson);
      expect(page.taps, isEmpty);
    });

    test(
      'a check that comes back after each new clearance stops the taps: a loop',
      () async {
        final page = FakePage(
          const [Step.check()],
          widget: _box,
          loopsOnTap: true,
        );
        final outcome = await _tapper(
          store,
          PageFactory([page]).call,
        ).solve(url);
        expect(outcome.result, SolveResult.needsPerson);
        expect(
          page.taps,
          hasLength(2),
          reason: 'two new clearances and the check back: no third tap',
        );
      },
    );

    test("Anubis's check clears by itself once its title goes, with no cf_clearance, and isn't tapped", () async {
      const anubis = Step("Making sure you're not a bot!");
      final page = FakePage([
        for (var i = 0; i < 6; i++) anubis,
        const Step(
          'Site',
          cookies: [
            StoredCookie(
              name: 'techaro.lol-anubis-auth-1',
              value: 'jwt',
              domain: 'www.example.com',
            ),
          ],
        ),
      ], widget: _box);
      final outcome = await _tapper(store, PageFactory([page]).call).solve(url);
      expect(outcome.result, SolveResult.cleared);
      expect(
        [for (final c in store['example.com']!.cookies) c.name],
        ['techaro.lol-anubis-auth-1'],
        reason: "recorded once past the check, not while it showed",
      );
      expect(page.taps, isEmpty);
    });

    test(
      "AWS WAF's untitled check page counts as a check, and isn't tapped",
      () async {
        final page = FakePage([
          for (var i = 0; i < 6; i++) const Step('', awsWaf: true),
          const Step(
            'IMDb',
            cookies: [
              StoredCookie(
                name: 'aws-waf-token',
                value: 't',
                domain: '.example.com',
              ),
            ],
          ),
        ], widget: _box);
        final outcome = await _tapper(
          store,
          PageFactory([page]).call,
        ).solve(url);
        expect(outcome.result, SolveResult.cleared);
        expect(
          [for (final c in store['example.com']!.cookies) c.name],
          ['aws-waf-token'],
        );
        expect(page.taps, isEmpty);
      },
    );

    test('a check that only computes (Anubis, HostAdmin, AWS WAF, Vercel) '
        'gets until workAfter before it needs a person', () async {
      for (final check in const [
        Step("Making sure you're not a bot!"),
        Step('Verification...'),
        Step('', awsWaf: true),
        Step('Vercel Security Checkpoint'),
      ]) {
        final page = FakePage(
          const [],
          clearsAfter: const Duration(milliseconds: 300),
          timedCheck: check,
        );
        final outcome = await _solver(
          ClearanceStore(),
          PageFactory([page]).call,
        ).solve(url);
        expect(outcome.result, SolveResult.cleared, reason: check.title);
      }
    });

    test("a computed check's page that can't be read for a while (busy, "
        'between documents) is not given up at giveUpAfter', () async {
      final page = FakePage(
        const [],
        timeline: const [
          (Duration.zero, Step("Making sure you're not a bot!")),
          (Duration(milliseconds: 100), Step.blank()),
          (Duration(milliseconds: 600), Step('Example', clearance: 'done')),
        ],
      );
      final outcome = await _solver(store, PageFactory([page]).call).solve(url);
      expect(outcome.result, SolveResult.cleared);
    });

    test('one still computing at workAfter needs a person, then', () async {
      final page = FakePage(
        const [],
        clearsAfter: const Duration(seconds: 5),
        timedCheck: const Step("Making sure you're not a bot!"),
      );
      final watch = Stopwatch()..start();
      final outcome = await _solver(
        store,
        PageFactory([page]).call,
        workAfter: const Duration(milliseconds: 300),
      ).solve(url);
      expect(outcome.result, SolveResult.needsPerson);
      expect(
        watch.elapsed,
        greaterThanOrEqualTo(const Duration(milliseconds: 300)),
      );
    });

    test("Cloudflare's and DDoS-Guard's checks still go to a person at "
        'needsPersonAfter', () async {
      for (final check in const [Step.check(), Step('DDoS-Guard')]) {
        final page = FakePage(
          const [],
          clearsAfter: const Duration(milliseconds: 300),
          timedCheck: check,
        );
        final outcome = await _solver(
          ClearanceStore(),
          PageFactory([page]).call,
        ).solve(url);
        expect(outcome.result, SolveResult.needsPerson, reason: check.title);
      }
    });

    test("DDoS-Guard's check is never tapped", () async {
      final page = FakePage(const [Step('DDoS-Guard')], widget: _box);
      await _tapper(store, PageFactory([page]).call).solve(url);
      expect(page.taps, isEmpty);
    });

    test(
      'beside other solves, the first tap waits on the stretched clock',
      () async {
        final pages = [
          for (var i = 0; i < 3; i++)
            FakePage(const [Step.check()], widget: _box),
        ];
        final solver = _tapper(store, PageFactory(pages).call);
        await Future.wait([
          for (final site in [
            'a.example.com',
            'b.example.org',
            'c.example.net',
          ])
            solver.solve(Uri.parse('https://$site/')),
        ]);
        for (final page in pages) {
          expect(page.taps, isNotEmpty);
          // Three at once run 1 + 0.5 × 2 = 2 times as long: the first tap at 2 × 40 ms.
          expect(
            page.taps.first.at,
            greaterThanOrEqualTo(const Duration(milliseconds: 70)),
          );
        }
      },
    );

    test('Verify while a solve is tapping waits for it, and nothing taps the page the sheet shows', () async {
      final page = FakePage(const [Step.check()], widget: _box);
      final solver = _tapper(store, PageFactory([page]).call);
      Duration? shownAt;
      final loadedAt = DateTime.now();
      solver.presenter =
          ({required page, required site, required cleared}) async {
            shownAt = DateTime.now().difference(loadedAt);
            return ChallengeSheetResult.closed;
          };
      final solving = solver.solve(url);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      final verified = solver.verify('example.com');
      expect((await solving).result, SolveResult.needsPerson);
      await verified;
      expect(shownAt, isNotNull);
      expect(page.taps, hasLength(3));
      final tapsAfter = page.taps.length;
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(
        page.taps,
        hasLength(tapsAfter),
        reason: 'no tap once the sheet has the page',
      );
    });
  });

  group('ClearanceSolver', () {
    test('a cleared check stores the cookies and the agent', () async {
      final pages = PageFactory([FakePage(_clears(), agent: 'WebView/148')]);
      final solver = _solver(store, pages.call);
      final outcome = await solver.solve(
        Uri.parse('https://www.example.com/a'),
      );
      expect(outcome.result, SolveResult.cleared);
      final entry = store['example.com']!;
      expect(entry.cookies.single.value, 'fresh');
      expect(entry.agent, 'WebView/148');
      expect(store.isFresh('example.com'), isTrue);
      expect(pages.pages.single.disposed, isTrue);
    });

    test(
      'a cleared check whose page never finishes loading still clears',
      () async {
        final pages = PageFactory([
          FakePage(const [
            Step.check(),
            Step.check(),
            Step('Example', ready: 'interactive', clearance: 'fresh'),
          ]),
        ]);
        // On real timers, and it asserts only that the check clears: bounds
        // far past the three polls, so that a loaded host cannot make the
        // check look like one that needs a person (the phase fix wave).
        final outcome = await _solver(
          store,
          pages.call,
          needsPersonAfter: const Duration(seconds: 10),
          giveUpAfter: const Duration(seconds: 20),
        ).solve(Uri.parse('https://example.com/'));
        expect(outcome.result, SolveResult.cleared);
        expect(store['example.com']!.cookies.single.value, 'fresh');
      },
    );

    test('one solve per site: later callers join it', () async {
      final pages = PageFactory([FakePage(_clears())]);
      final solver = _solver(store, pages.call);
      final outcomes = await Future.wait([
        solver.solve(Uri.parse('https://example.com/1')),
        solver.solve(Uri.parse('https://cdn.example.com/2')),
        solver.solve(Uri.parse('https://example.com/3')),
      ]);
      expect(outcomes.map((o) => o.result), everyElement(SolveResult.cleared));
      expect(pages.opened, 1);
    });

    test('a few sites at once, never more', () async {
      final pages = PageFactory([
        for (var i = 0; i < 6; i++) FakePage(_clears()),
      ]);
      final solver = _solver(store, pages.call, parallel: 3);
      await Future.wait([
        for (var i = 0; i < 6; i++)
          solver.solve(Uri.parse('https://site$i.com/')),
      ]);
      expect(pages.opened, 6);
      expect(pages.mostOpen, 3);
      expect(solver.activeSolves, 0);
    });

    // A slow computer's first page, which starts the browser too.
    test('a page that is long in opening is waited for, and the wait is no '
        'part of the time its check has', () async {
      final pages = PageFactory([FakePage(_clears())])
        ..gate = Completer<void>();
      final solver = _solver(
        store,
        pages.call,
        needsPersonAfter: const Duration(seconds: 1),
        giveUpAfter: const Duration(seconds: 1),
      );
      final outcome = solver.solve(Uri.parse('https://example.com/'));
      // Longer than one call may take, and than the check may.
      await Future<void>.delayed(const Duration(milliseconds: 1200));
      expect(solver.activeSolves, 1, reason: 'it still waits for its page');
      pages.gate!.complete();
      expect((await outcome).result, SolveResult.cleared);
    });

    test('a page that opens after its limit is closed, and its place was free '
        'meanwhile', () async {
      final late = FakePage(_clears());
      final gate = Completer<void>();
      final pages = PageFactory([late, FakePage(_clears())])..gate = gate;
      final solver = _solver(
        store,
        pages.call,
        parallel: 1,
        needsPersonAfter: const Duration(seconds: 10),
        giveUpAfter: const Duration(seconds: 10),
        openLimit: const Duration(milliseconds: 50),
      );
      final given = await solver.solve(Uri.parse('https://slow.com/'));
      expect(given.result, SolveResult.failed);
      expect(solver.openPages, 0);
      pages.gate = null;
      final next = await solver.solve(Uri.parse('https://example.com/'));
      expect(next.result, SolveResult.cleared);
      expect(late.disposed, isFalse, reason: 'it is still on its way');
      gate.complete();
      await pumpEventQueue();
      expect(late.disposed, isTrue);
      expect(solver.openPages, 0, reason: 'its place is given back once');
    });

    // An error that nobody caught would fail this test by itself.
    test('a page that fails after its limit is let go of', () async {
      final gate = Completer<CheckPage>();
      final solver = _solver(
        store,
        () => gate.future,
        openLimit: const Duration(milliseconds: 50),
      );
      final given = await solver.solve(Uri.parse('https://slow.com/'));
      expect(given.result, SolveResult.failed);
      gate.completeError(StateError('no browser'));
      await pumpEventQueue();
    });

    test('a page that fails at once gives its place up', () async {
      final solver = _solver(
        store,
        () => throw StateError('no browser'),
        parallel: 1,
      );
      final given = await solver.solve(Uri.parse('https://example.com/'));
      expect(given.result, SolveResult.failed);
      expect(solver.openPages, 0);
    });

    test('a page that stops answering gives its place up', () async {
      final pages = PageFactory([
        FakePage(const [Step.check()], hangs: true),
        FakePage(_clears()),
      ]);
      final solver = _solver(store, pages.call, parallel: 1);
      final outcomes = await Future.wait([
        solver.solve(Uri.parse('https://stuck.com/')),
        solver.solve(Uri.parse('https://example.com/')),
      ]).timeout(const Duration(seconds: 3));
      expect(outcomes.first.result, SolveResult.failed);
      expect(outcomes.last.result, SolveResult.cleared);
      expect(solver.activeSolves, 0);
    });

    test(
      'a browser-only site whose page stops answering fails its request',
      () async {
        final pages = PageFactory([
          FakePage(const [Step.check()], hangs: true),
        ]);
        final solver = _solver(store, pages.call);
        await expectLater(
          solver
              .fetchInPage(
                Uri.parse('https://example.com/x'),
                const InPageRequest('https://example.com/x'),
              )
              .timeout(const Duration(seconds: 3)),
          throwsA(isNot(isA<TimeoutException>())),
        );
      },
    );

    test(
      'few pages are kept for browser-only sites; the idle oldest goes',
      () async {
        final release = Completer<void>();
        Future<InPageResponse> answer(InPageRequest r) async {
          await release.future;
          return InPageResponse(
            status: 200,
            url: Uri.parse(r.url),
            headers: const {},
            body: r.url,
          );
        }

        final pages = PageFactory([
          for (var i = 0; i < 4; i++)
            FakePage(const [Step('Site')], onFetch: answer),
        ]);
        final solver = ClearanceSolver(
          store: store,
          siteKeys: _keys,
          openPage: pages.call,
          parallel: 3,
          keptOrigins: 2,
          pollEvery: const Duration(milliseconds: 2),
          idlePages: const Duration(seconds: 5),
        );
        final replies = [
          for (var i = 0; i < 4; i++)
            solver.fetchInPage(
              Uri.parse('https://site$i.com/x'),
              InPageRequest('https://site$i.com/x'),
            ),
        ];
        await Future<void>.delayed(const Duration(milliseconds: 100));
        expect(pages.opened, 2, reason: 'the others wait for a page');
        release.complete();
        final bodies = [for (final r in await Future.wait(replies)) r.body];
        expect(bodies, [for (var i = 0; i < 4; i++) 'https://site$i.com/x']);
        expect(pages.opened, 4);
        expect(pages.mostOpen, 2);
        await solver.dispose();
      },
    );

    test(
      'a page still loading its extras can send the site\'s requests',
      () async {
        final pages = PageFactory([
          FakePage(
            const [Step('Site', ready: 'interactive')],
            onFetch: (r) async => InPageResponse(
              status: 200,
              url: Uri.parse(r.url),
              headers: const {},
              body: 'ok',
            ),
          ),
        ]);
        final solver = _solver(store, pages.call);
        final reply = await solver.fetchInPage(
          Uri.parse('https://example.com/x'),
          const InPageRequest('https://example.com/x'),
        );
        expect(reply.body, 'ok');
        await solver.dispose();
      },
    );

    test(
      'a page sent off to another origin can\'t send the site\'s requests',
      () async {
        final pages = PageFactory([
          FakePage(const [
            Step('Elsewhere', href: 'https://other.com/'),
          ], onFetch: (r) async => throw StateError('should not be sent')),
        ]);
        final solver = _solver(store, pages.call);
        await expectLater(
          solver.fetchInPage(
            Uri.parse('https://example.com/x'),
            const InPageRequest('https://example.com/x'),
          ),
          throwsStateError,
        );
        expect(pages.pages.single.fetched, isEmpty);
        expect(pages.open, 0, reason: 'closed');
      },
    );

    test(
      'a check that loops (a clearance, then the check again) is no clearance',
      () async {
        final pages = PageFactory([
          FakePage([
            const Step.check(),
            const Step('Example', clearance: 'once'),
            const Step.check(clearance: 'once'),
          ]),
        ]);
        final solver = _solver(store, pages.call);
        final outcome = await solver.solve(Uri.parse('https://example.com/'));
        expect(outcome.result, SolveResult.needsPerson);
        expect(store['example.com']!.hasClearance, isFalse);
      },
    );

    test('an old clearance in the browser is not a fresh one', () async {
      final pages = PageFactory([
        FakePage([
          const Step.check(clearance: 'stale'),
          const Step('Example', clearance: 'stale'),
        ]),
      ]);
      final outcome = await _solver(
        store,
        pages.call,
      ).solve(Uri.parse('https://example.com/'));
      expect(outcome.result, isNot(SolveResult.cleared));
    });

    test('DDoS-Guard clears without a Cloudflare cookie', () async {
      final pages = PageFactory([
        FakePage(const [Step('DDoS-Guard'), Step('DDoS-Guard'), Step('Site')]),
      ]);
      final outcome = await _solver(
        store,
        pages.call,
      ).solve(Uri.parse('https://example.com/'));
      expect(outcome.result, SolveResult.cleared);
    });

    test(
      'a check still showing after a while needs a person; its page waits',
      () async {
        final pages = PageFactory([
          FakePage(const [Step.check()]),
        ]);
        final solver = _solver(store, pages.call);
        final outcome = await solver.solve(Uri.parse('https://example.com/x'));
        expect(outcome.result, SolveResult.needsPerson);
        expect(store['example.com']!.needsPerson, isTrue);
        expect(store['example.com']!.checkUrl, 'https://example.com/x');
        expect(solver.parkedSites, {'example.com'});
        expect(pages.pages.single.disposed, isFalse);
        await Future<void>.delayed(const Duration(milliseconds: 700));
        expect(
          pages.pages.single.disposed,
          isTrue,
          reason: 'parked pages expire',
        );
      },
    );

    test(
      'a site that wanted a person gets no new hidden solve for a while',
      () async {
        final pages = PageFactory([
          FakePage(const [Step.check()]),
        ]);
        final solver = _solver(store, pages.call);
        final url = Uri.parse('https://example.com/x');
        expect((await solver.solve(url)).result, SolveResult.needsPerson);
        expect((await solver.solve(url)).result, SolveResult.needsPerson);
        expect(pages.opened, 1, reason: 'the second fails fast');
      },
    );

    test('the blank page before the site\'s own is no page at all', () async {
      final pages = PageFactory([
        FakePage([
          for (var i = 0; i < 5; i++) const Step.blank(),
          ..._clears(),
        ]),
      ]);
      final outcome = await _solver(
        store,
        pages.call,
      ).solve(Uri.parse('https://example.com/'));
      expect(outcome.result, SolveResult.cleared);
      expect(store['example.com']!.cookies.single.value, 'fresh');
    });

    test(
      'a solve that failed or met a block page isn\'t tried again at once',
      () async {
        final pages = PageFactory([
          FakePage(const [Step.blank()]),
          FakePage(const [Step('Attention Required! | Cloudflare')]),
        ]);
        final solver = _solver(store, pages.call);
        final stuck = Uri.parse('https://stuck.com/');
        final blocked = Uri.parse('https://blocked.com/');
        expect((await solver.solve(stuck)).result, SolveResult.failed);
        expect((await solver.solve(blocked)).result, SolveResult.blocked);
        expect((await solver.solve(stuck)).result, SolveResult.failed);
        expect((await solver.solve(blocked)).result, SolveResult.blocked);
        expect(pages.opened, 2);
      },
    );

    test(
      'pages of every kind share one budget; parked pages go first',
      () async {
        final pages = PageFactory([
          FakePage(const [Step.check()]),
          FakePage(const [Step.check()]),
          FakePage(_clears()),
        ]);
        final solver = _solver(store, pages.call, parallel: 2);
        expect(
          (await solver.solve(Uri.parse('https://a.com/'))).result,
          SolveResult.needsPerson,
        );
        expect(
          (await solver.solve(Uri.parse('https://b.com/'))).result,
          SolveResult.needsPerson,
        );
        expect(solver.parkedSites, {'a.com', 'b.com'});
        expect(
          (await solver.solve(Uri.parse('https://example.com/'))).result,
          SolveResult.cleared,
        );
        expect(pages.mostOpen, 2, reason: 'never more pages than the budget');
        expect(solver.parkedSites, {
          'b.com',
        }, reason: 'the oldest parked page made room');
      },
    );

    test('a parked check that clears by itself clears its site', () async {
      final pages = PageFactory([
        FakePage([
          for (var i = 0; i < 120; i++) const Step.check(),
          ..._clears(value: 'late'),
        ]),
      ]);
      // The page's idle timer (twice idlePages) runs on the clock, the dozens
      // of looks the check still needs on polls: a busy machine polls slowly
      // and would let the timer drop the page first. So the timer is made to
      // outlast the wait below, which ends as soon as the page clears.
      final solver = _solver(
        store,
        pages.call,
        idlePages: const Duration(seconds: 5),
      );
      final outcome = await solver.solve(Uri.parse('https://example.com/'));
      expect(outcome.result, SolveResult.needsPerson);
      for (var i = 0; i < 400 && solver.parkedSites.isNotEmpty; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
      final entry = store['example.com']!;
      expect(entry.cookies.single.value, 'late');
      expect(entry.needsPerson, isFalse);
      expect(solver.parkedSites, isEmpty);
      expect(pages.pages.single.disposed, isTrue);
    });

    group('a check that stands before one address alone', () {
      final asked = Uri.parse('https://api.example.com/of-one-person/list?q=x');
      final root = Uri.parse('https://api.example.com/');

      /// [there] is what a page shows at [asked]: the root shows no check.
      Future<(ClearanceSolver, PageFactory)> solved(
        List<FakePage> there, {
        Duration ineffectiveHold = const Duration(minutes: 10),
      }) async {
        final pages = PageFactory([
          FakePage(const [Step('Example')]),
          ...there,
        ]);
        final solver = _solver(
          store,
          pages.call,
          ineffectiveHold: ineffectiveHold,
        );
        final outcome = await solver.solve(root);
        expect(outcome.result, SolveResult.cleared);
        expect(solver.showsNoCheck(root), isTrue);
        return (solver, pages);
      }

      test('is solved there, and the root stays what is filed', () async {
        final (solver, pages) = await solved([
          FakePage(_clears(value: 'good')),
        ]);
        final outcome = await solver.solveAt(asked, root: root);
        expect(outcome!.result, SolveResult.cleared);
        expect(outcome.clearance!.cookies.single.value, 'good');
        expect(
          [for (final page in pages.pages) (page.loaded, page.disposed)],
          [('$root', true), ('$asked', true)],
        );
        expect(store['example.com']!.checkUrl, '$root');
        expect(solver.checks['example.com']!.state, CheckState.cleared);
        await solver.dispose();
      });

      test('that wants a person waits for them there', () async {
        final (solver, pages) = await solved([
          FakePage(const [Step.check()]),
        ]);
        String? shown;
        solver.presenter =
            ({required page, required site, required cleared}) async {
              shown = pages.pages.last.loaded;
              pages.pages.last.clearNow();
              await cleared;
              return ChallengeSheetResult.verified;
            };
        final outcome = await solver.solveAt(
          asked,
          root: root,
          personWaiting: true,
        );
        expect(outcome!.result, SolveResult.cleared);
        expect(shown, '$asked');
        expect(pages.opened, 2);
        expect(store['example.com']!.checkUrl, '$root');
        await solver.dispose();
      });

      test('says nothing where the address leads elsewhere, is blocked, never '
          'comes or fails: the site is as the root has left it', () async {
        for (final there in [
          FakePage(const [Step('Another', href: 'https://another.test/')]),
          FakePage(const [Step('Attention Required! | Cloudflare')]),
          FakePage(const [Step.blank()]),
          FakePage(const [Step('Example')], hangs: true),
        ]) {
          store.clear();
          final (solver, pages) = await solved([there]);
          final reason = there.steps.single.title;
          expect(
            await solver.solveAt(asked, root: root),
            isNull,
            reason: reason,
          );
          expect(pages.opened, 2, reason: reason);
          expect(there.disposed, isTrue, reason: reason);
          expect(
            solver.checks['example.com']!.state,
            CheckState.cleared,
            reason: reason,
          );
          expect(store.isJustSolved('example.com'), isTrue, reason: reason);
          // Nothing holds the next one off.
          await solver.solve(root);
          expect(pages.opened, 3, reason: reason);
          await solver.dispose();
        }
      });

      test('is looked for once where there is none, and again once the site '
          'refuses its own page', () async {
        final (solver, pages) = await solved([
          FakePage(const [Step('Example')]),
        ], ineffectiveHold: Duration.zero);
        for (var i = 0; i < 2; i++) {
          expect(await solver.solveAt(asked, root: root), isNull);
          expect(pages.opened, 2);
        }
        // Nor at the root itself.
        expect(await solver.solveAt(root, root: root), isNull);
        expect(pages.opened, 2);
        solver.markIneffective('example.com');
        expect(await solver.solveAt(asked, root: root), isNull);
        expect(pages.opened, 3);
        await solver.dispose();
      });
    });

    // Its address can hold a person's key, and the store is a file in clear.
    test('a solve asked to file another address opens its own, and files that '
        'one however it ends', () async {
      final own = Uri.parse('https://api.example.com/of-one-person/list?for=x');
      final root = Uri.parse('https://api.example.com/');
      for (final (check, ends) in [
        (_clears(), SolveResult.cleared),
        // No check in the browser: the site turned only a plain client away.
        (const [Step('Example')], SolveResult.cleared),
        (const [Step.check()], SolveResult.needsPerson),
        (
          [for (var i = 0; i < 120; i++) const Step.check(), ..._clears()],
          SolveResult.needsPerson,
        ),
      ]) {
        final store = ClearanceStore();
        final pages = PageFactory([FakePage(check)]);
        final solver = _solver(
          store,
          pages.call,
          idlePages: const Duration(seconds: 5),
        );
        final outcome = await solver.solve(own, filedAs: root);
        expect(outcome.result, ends);
        expect(pages.pages.single.loaded, '$own');
        expect(store['example.com']!.checkUrl, '$root');
        if (check.length > 100) {
          // Kept warm for the person, it clears by itself after all.
          for (var i = 0; i < 400 && solver.parkedSites.isNotEmpty; i++) {
            await Future<void>.delayed(const Duration(milliseconds: 20));
          }
          expect(store['example.com']!.hasClearance, isTrue);
          expect(store['example.com']!.checkUrl, '$root');
        }
        await solver.dispose();
      }
    });

    test('a site whose page moves to another site is not cleared', () async {
      final pages = PageFactory([
        FakePage(const [
          Step('Domain for sale', href: 'https://www.atom.com/name'),
        ]),
      ]);
      final outcome = await _solver(
        store,
        pages.call,
      ).solve(Uri.parse('https://old-mirror.xyz/'));
      expect(outcome.result, SolveResult.sentElsewhere);
      expect(outcome.elsewhere, 'www.atom.com');
      expect(store['old-mirror.xyz']?.solvedAt, isNull);
    });

    test(
      'a check gets longer to clear while other solves share the device',
      () async {
        const slow = Duration(milliseconds: 220);
        final alone = PageFactory([FakePage(const [], clearsAfter: slow)]);
        final outcome = await _solver(
          store,
          alone.call,
        ).solve(Uri.parse('https://alone.com/'));
        expect(outcome.result, SolveResult.needsPerson);

        final shared = PageFactory([
          for (var i = 0; i < 3; i++) FakePage(const [], clearsAfter: slow),
        ]);
        final solver = _solver(store, shared.call, parallel: 3);
        final outcomes = await Future.wait([
          for (var i = 0; i < 3; i++)
            solver.solve(Uri.parse('https://site$i.com/')),
        ]);
        expect(
          outcomes.map((o) => o.result),
          everyElement(SolveResult.cleared),
        );
      },
    );

    test('a block page is reported, not waited on', () async {
      final pages = PageFactory([
        FakePage(const [Step('Attention Required! | Cloudflare')]),
      ]);
      final outcome = await _solver(
        store,
        pages.call,
      ).solve(Uri.parse('https://example.com/'));
      expect(outcome.result, SolveResult.blocked);
    });

    test(
      'a site that shows the browser no check is recorded as it is',
      () async {
        final pages = PageFactory([
          FakePage(const [Step('Example')]),
        ]);
        final outcome = await _solver(
          store,
          pages.call,
        ).solve(Uri.parse('https://example.com/'));
        expect(outcome.result, SolveResult.cleared);
      },
    );
  });

  group('check states', () {
    late SiteChecks checks;

    setUp(() => checks = SiteChecks());

    ClearanceSolver solverWith(
      PageFactory pages, {
      int parallel = 3,
      Duration failedHold = const Duration(minutes: 1),
    }) => ClearanceSolver(
      store: store,
      siteKeys: _keys,
      checks: checks,
      openPage: pages.call,
      parallel: parallel,
      pollEvery: const Duration(milliseconds: 2),
      needsPersonAfter: const Duration(milliseconds: 150),
      giveUpAfter: const Duration(milliseconds: 400),
      idlePages: const Duration(milliseconds: 300),
      callLimit: const Duration(milliseconds: 100),
      failedHold: failedHold,
    );

    test('a hidden try is checking, then cleared', () async {
      final solver = solverWith(PageFactory([FakePage(_clears())]));
      final solving = solver.solve(Uri.parse('https://example.com/'));
      await Future<void>.delayed(const Duration(milliseconds: 1));
      expect(checks['example.com']!.state, CheckState.checking);
      await solving;
      expect(checks['example.com']!.state, CheckState.cleared);
    });

    // Plan 3I, the review of 3I-6: met again, a site keeps the state of its
    // last check until the solver says another.
    test('a site that cleared before is checking from the moment it is tried '
        'again, also while it waits for a page', () async {
      // One page, which another site's hidden try holds until it wants a
      // person (150 ms).
      final pages = PageFactory([
        FakePage(_clears()),
        FakePage(const [Step.check()]),
        FakePage(_clears()),
      ]);
      final solver = solverWith(pages, parallel: 1);
      await solver.solve(Uri.parse('https://example.com/'));
      expect(checks['example.com']!.state, CheckState.cleared);
      final other = solver.solve(Uri.parse('https://other.com/'));
      await Future<void>.delayed(const Duration(milliseconds: 10));
      expect(pages.opened, 2);

      checks.met('example.com', source: 'js:made.up');
      final again = solver.solve(Uri.parse('https://example.com/'));
      expect(checks['example.com']!.state, CheckState.checking);
      await pumpEventQueue();
      expect(pages.opened, 2, reason: 'it waits for the one page');
      expect(checks['example.com']!.state, CheckState.checking);
      await other;
      await again;
      expect(checks['example.com']!.state, CheckState.cleared);
    });

    test('a check that wants a person needs you; a block page is blocked; '
        'a page that never settles is unreachable', () async {
      final solver = solverWith(
        PageFactory([
          FakePage(const [Step.check()]),
          FakePage(const [Step('Attention Required! | Cloudflare')]),
          FakePage(const [Step('', ready: 'loading')]),
        ]),
      );
      await solver.solve(Uri.parse('https://example.com/'));
      await solver.solve(Uri.parse('https://blocked.org/'));
      await solver.solve(Uri.parse('https://slow.net/'));
      expect(checks['example.com']!.state, CheckState.needsYou);
      expect(checks['blocked.org']!.state, CheckState.blocked);
      expect(checks['slow.net']!.state, CheckState.unreachable);
    });

    test('a browser sent to another site after its check is sent elsewhere, '
        'and nothing is recorded', () async {
      final solver = solverWith(
        PageFactory([
          FakePage(const [
            Step.check(),
            Step('Reviews', href: 'https://reviews.org/', clearance: 'x'),
          ]),
        ]),
      );
      final outcome = await solver.solve(Uri.parse('https://example.com/'));
      expect(outcome.result, SolveResult.sentElsewhere);
      expect(outcome.elsewhere, 'reviews.org');
      expect(checks['example.com']!.state, CheckState.sentElsewhere);
      expect(checks['example.com']!.elsewhere, 'reviews.org');
      expect(store.isFresh('example.com'), isFalse);
    });

    test('Verify is opening, then cleared when the check clears', () async {
      final solver = solverWith(PageFactory([FakePage(_clears())]));
      final states = <CheckState>[];
      final sub = checks.changes.listen(
        (_) => states.add(checks['example.com']!.state),
      );
      solver.presenter =
          ({required page, required site, required cleared}) async {
            await cleared;
            return ChallengeSheetResult.verified;
          };
      final outcome = await solver.verify('example.com');
      await pumpEventQueue();
      await sub.cancel();
      expect(outcome.result, SolveResult.cleared);
      expect(states.first, CheckState.opening);
      expect(checks['example.com']!.state, CheckState.cleared);
    });

    test('a closed sheet needs you again', () async {
      final solver = solverWith(
        PageFactory([
          FakePage(const [Step.check()]),
        ]),
      );
      solver.presenter = ({
        required page,
        required site,
        required cleared,
      }) async => ChallengeSheetResult.closed;
      await solver.verify('example.com');
      expect(checks['example.com']!.state, CheckState.needsYou);
    });

    test(
      'Done on a page still showing its check is still not cleared',
      () async {
        final solver = solverWith(
          PageFactory([
            FakePage(const [Step.check()]),
          ]),
        );
        solver.presenter = ({
          required page,
          required site,
          required cleared,
        }) async => ChallengeSheetResult.done;
        final outcome = await solver.verify('example.com');
        expect(outcome.result, SolveResult.needsPerson);
        expect(checks['example.com']!.state, CheckState.stillNotCleared);
        expect(store.isFresh('example.com'), isFalse);
      },
    );

    test(
      'a Verify whose page can\'t be opened goes back to needing a person',
      () async {
        final solver = ClearanceSolver(
          store: store,
          siteKeys: _keys,
          checks: checks,
          openPage: () async => throw StateError('no browser'),
          callLimit: const Duration(milliseconds: 100),
        );
        solver.presenter = ({
          required page,
          required site,
          required cleared,
        }) async => ChallengeSheetResult.done;
        final outcome = await solver.verify('example.com');
        expect(outcome.result, SolveResult.needsPerson);
        expect(checks['example.com']!.state, CheckState.needsYou);
      },
    );

    // The site gives a clearance and refuses all the same: a firewall's rule
    // comes after the check, or there was no check at all.
    for (final (name, steps) in [
      (
        'after its check',
        const [
          Step.check(),
          Step('Attention Required! | Cloudflare', clearance: 'new'),
        ],
      ),
      ('from the start', const [Step('Attention Required! | Cloudflare')]),
    ]) {
      for (final left in [
        ChallengeSheetResult.closed,
        ChallengeSheetResult.done,
        ChallengeSheetResult.quiet,
      ]) {
        test('a site that refuses $name isn\'t cleared: the sheet stays, and '
            '${left.name} leaves it blocked', () async {
          final pages = PageFactory([
            FakePage(steps),
            FakePage(const [Step.check()]),
          ]);
          final solver = solverWith(pages);
          var said = false;
          solver.presenter =
              ({required page, required site, required cleared}) async {
                unawaited(cleared.then((_) => said = true));
                await Future<void>.delayed(const Duration(milliseconds: 100));
                expect(said, isFalse, reason: 'it says Verified');
                return left;
              };
          final outcome = await solver.verify('example.com');
          expect(outcome.result, SolveResult.blocked);
          expect(checks['example.com']!.state, CheckState.blocked);
          expect(store.isFresh('example.com'), isFalse);
          // As after a hidden try that met such a page.
          final next = await solver.solve(Uri.parse('https://example.com/'));
          expect(next.result, SolveResult.blocked);
          expect(pages.opened, 1);
        });
      }
    }

    group('a look at a site that blocks:', () {
      Future<ClearanceSolver> blocked(List<FakePage> then) async {
        final solver = solverWith(
          PageFactory([
            FakePage(const [Step('Attention Required! | Cloudflare')]),
            ...then,
          ]),
        );
        await solver.solve(Uri.parse('https://example.com/'));
        expect(checks['example.com']!.state, CheckState.blocked);
        return solver;
      }

      test('left before anything came of it, its row is as it was', () async {
        for (final (how, page, stillWanted, left) in [
          (
            'the person went on',
            FakePage(const [Step('Example')]),
            false,
            ChallengeSheetResult.done,
          ),
          (
            'its page never came',
            FakePage(const [Step.blank()]),
            true,
            ChallengeSheetResult.closed,
          ),
          ('there was no page', null, true, ChallengeSheetResult.closed),
        ]) {
          final solver = await blocked([?page]);
          solver.presenter = ({
            required page,
            required site,
            required cleared,
          }) async => left;
          var asked = 0;
          await solver.verify(
            'example.com',
            // Gone as the page is there.
            stillWanted: () => stillWanted || ++asked < 2,
          );
          expect(checks['example.com']!.state, CheckState.blocked, reason: how);
          await solver.dispose();
        }
      });

      test('one that lets the person in is cleared by itself, also with the '
          'clearance it had', () async {
        final solver = await blocked([
          FakePage(const [Step('Example', clearance: 'old')]),
        ]);
        solver.presenter =
            ({required page, required site, required cleared}) async {
              await cleared.timeout(const Duration(seconds: 1));
              return ChallengeSheetResult.verified;
            };
        final outcome = await solver.verify('example.com');
        expect(outcome.result, SolveResult.cleared);
        expect(checks['example.com']!.state, CheckState.cleared);
      });

      test('not looked at, as the person had left before its turn, it is still '
          'blocked, also with its pause over', () async {
        final solver = solverWith(
          PageFactory([
            FakePage(const [Step('Attention Required! | Cloudflare')]),
          ]),
          failedHold: Duration.zero,
        );
        solver.presenter = ({
          required page,
          required site,
          required cleared,
        }) async => ChallengeSheetResult.closed;
        await solver.verify('example.com');
        expect(checks['example.com']!.state, CheckState.blocked);
        await Future<void>.delayed(const Duration(milliseconds: 5));
        await solver.verify('example.com', stillWanted: () => false);
        expect(checks['example.com']!.state, CheckState.blocked);
      });

      test('met by the hidden try that Verify waited for, too', () async {
        final solver = solverWith(
          PageFactory([
            FakePage(const [
              Step.blank(),
              Step.blank(),
              Step('Attention Required! | Cloudflare'),
            ]),
            FakePage(const [Step.blank()]),
          ]),
        );
        solver.presenter = ({
          required page,
          required site,
          required cleared,
        }) async => ChallengeSheetResult.closed;
        final solving = solver.solve(Uri.parse('https://example.com/'));
        await solver.verify('example.com');
        await solving;
        expect(checks['example.com']!.state, CheckState.blocked);
      });

      test('one that shows a check now needs the person', () async {
        final solver = await blocked([
          FakePage(const [Step.check(clearance: 'old')]),
        ]);
        solver.presenter =
            ({required page, required site, required cleared}) async {
              await Future<void>.delayed(const Duration(milliseconds: 30));
              return ChallengeSheetResult.closed;
            };
        await solver.verify('example.com');
        expect(checks['example.com']!.state, CheckState.needsYou);
      });
    });

    test('a person who left their VPN after a block page gets a new try soon: '
        'the hold is the short one', () async {
      final pages = PageFactory([
        FakePage(const [Step('Attention Required! | Cloudflare')]),
        FakePage(_clears()),
      ]);
      final solver = solverWith(
        pages,
        failedHold: const Duration(milliseconds: 20),
      );
      solver.presenter = ({
        required page,
        required site,
        required cleared,
      }) async => ChallengeSheetResult.closed;
      await solver.verify('example.com');
      await Future<void>.delayed(const Duration(milliseconds: 30));
      final next = await solver.solve(Uri.parse('https://example.com/'));
      expect(next.result, SolveResult.cleared);
    });

    test('two requests wait for a check, and the site refuses: the second '
        'leaves it blocked, and opens nothing', () async {
      final steps = [const Step.check()];
      final solver = solverWith(PageFactory([FakePage(steps)]));
      var shown = 0;
      solver.presenter =
          ({required page, required site, required cleared}) async {
            shown++;
            steps.add(const Step('Attention Required! | Cloudflare'));
            return ChallengeSheetResult.closed;
          };
      final url = Uri.parse('https://example.com/');
      final outcomes = await Future.wait([
        solver.solve(url, personWaiting: true),
        solver.solve(url, personWaiting: true),
      ]);
      expect(shown, 1);
      expect(
        [for (final outcome in outcomes) outcome.result],
        [SolveResult.blocked, SolveResult.blocked],
      );
      expect(checks['example.com']!.state, CheckState.blocked);
    });

    test('a check that said Verified stays cleared when its page moves on to '
        'one that refuses', () async {
      final steps = [
        const Step.check(),
        const Step('Example', clearance: 'new'),
      ];
      final solver = solverWith(PageFactory([FakePage(steps)]));
      solver.presenter =
          ({required page, required site, required cleared}) async {
            await cleared;
            steps.add(
              const Step('Attention Required! | Cloudflare', clearance: 'new'),
            );
            return ChallengeSheetResult.verified;
          };
      final outcome = await solver.verify('example.com');
      expect(outcome.result, SolveResult.cleared);
      expect(checks['example.com']!.state, CheckState.cleared);
      expect(store.isFresh('example.com'), isTrue);
    });

    test(
      'Done on a page past its check counts, on the person\'s word',
      () async {
        final solver = solverWith(
          PageFactory([
            FakePage(const [Step('Example')]),
          ]),
        );
        solver.presenter = ({
          required page,
          required site,
          required cleared,
        }) async => ChallengeSheetResult.done;
        expect(
          (await solver.verify('example.com')).result,
          SolveResult.cleared,
        );
      },
    );

    test('Verify on a site whose try is running joins it, and shows its '
        'page', () async {
      final pages = PageFactory([
        FakePage(const [Step.check()]),
      ]);
      final solver = solverWith(pages, parallel: 2);
      CheckPage? shown;
      solver.presenter =
          ({required page, required site, required cleared}) async {
            shown = page;
            return ChallengeSheetResult.closed;
          };
      final hidden = solver.solve(Uri.parse('https://example.com/'));
      await Future<void>.delayed(const Duration(milliseconds: 10));
      await solver.verify('example.com');
      await hidden;
      expect(pages.opened, 1, reason: 'no second page for the same site');
      expect(shown, isNotNull);
    });

    test('Verify waiting for room takes a page as soon as one is only kept '
        'warm', () async {
      // One page: another site's hidden try holds it until it wants a person
      // (150 ms), then keeps it warm. Verify, asked meanwhile, must not wait
      // for the warm page's idle timer (600 ms).
      final pages = PageFactory([
        FakePage(const [Step.check()]),
        FakePage(const [Step.check()]),
      ]);
      final solver = solverWith(pages, parallel: 1);
      solver.presenter = ({
        required page,
        required site,
        required cleared,
      }) async => ChallengeSheetResult.closed;
      unawaited(solver.solve(Uri.parse('https://other.com/')));
      await Future<void>.delayed(const Duration(milliseconds: 10));
      final watch = Stopwatch()..start();
      await solver.verify('example.com');
      expect(watch.elapsedMilliseconds, lessThan(450));
      expect(pages.opened, 2);
    });
  });

  // The local proxy answers on loopback, and its answers are the source's own:
  // a 403 it passes on is the engine's and recovery's, never a site of this
  // device to check (P2 Part 1, R16).
  test('a loopback answer is never taken for a check', () async {
    final pages = PageFactory([
      FakePage(const [Step.check()]),
    ]);
    final solver = _solver(store, pages.call);
    final dio = Dio()..httpClientAdapter = _LoopbackChallenge();
    dio.interceptors.add(
      ClearanceInterceptor(
        dio: dio,
        store: store,
        solver: solver,
        siteKeys: _keys,
        checks: solver.checks,
      ),
    );

    for (final host in ['127.0.0.1:47001', 'localhost:47001', '[::1]:47001']) {
      await expectLater(
        dio.get<String>('http://$host/s/0123/master.m3u8'),
        throwsA(
          isA<DioException>().having(
            (e) => e.response?.statusCode,
            'status',
            403,
          ),
        ),
        reason: host,
      );
    }
    expect(pages.opened, 0);
    for (final site in ['127.0.0.1', 'localhost', '::1']) {
      expect(solver.checks[site], isNull, reason: site);
    }
  });

  group('a clearance for https alone', () {
    late _HttpToo site;
    late Dio dio;
    late PageFactory pages;

    void build(_HttpToo adapter, {List<FakePage> pageList = const []}) {
      site = adapter;
      pages = PageFactory(pageList);
      final solver = _solver(store, pages.call);
      dio = Dio()..httpClientAdapter = site;
      dio.interceptors.add(
        ClearanceInterceptor(
          dio: dio,
          store: store,
          solver: solver,
          siteKeys: _keys,
          checks: solver.checks,
        ),
      );
    }

    void clear(String value) => store.recordSolve(
      'site.org',
      cookies: [
        StoredCookie(
          name: 'cf_clearance',
          value: value,
          domain: '.site.org',
          secure: true,
        ),
        const StoredCookie(name: 'seen', value: '1', domain: '.site.org'),
      ],
      agent: 'Engine/1.0',
      url: 'https://www.site.org/',
    );

    test('stays behind over http, and is there once the site sends the '
        'request on to https, with no new solve', () async {
      build(_HttpToo());
      clear('good');
      final response = await dio.get<String>('http://www.site.org/a');
      expect(response.data, 'results over https');
      expect(site.requests, [
        ('http://www.site.org/a', 'seen=1'),
        ('https://www.site.org/a', 'seen=1; cf_clearance=good'),
      ]);
      expect(pages.opened, 0);
      expect(store['site.org']!.browserOnly, isFalse);
    });

    test('that has lapsed at the site is solved again, and the site is not '
        'taken for one that lets only the browser through', () async {
      var now = DateTime(2026, 10, 10, 12);
      store = ClearanceStore(clock: () => now);
      build(
        _HttpToo(),
        pageList: [FakePage(_clears(value: 'good'), cookieDomain: '.site.org')],
      );
      clear('lapsed');
      now = now.add(const Duration(minutes: 10));
      final response = await dio.get<String>('http://www.site.org/a');
      expect(response.data, 'results over https');
      expect(pages.pages.single.loaded, 'https://www.site.org/a');
      expect(store['site.org']!.browserOnly, isFalse);
    });

    test('is asked again over https when http meets a check without it: '
        'nothing is solved, and nothing held against it', () async {
      var now = DateTime(2026, 10, 10, 12);
      store = ClearanceStore(clock: () => now);
      build(_HttpToo(sendsOn: false));
      clear('good');
      now = now.add(const Duration(minutes: 3));
      final response = await dio.get<String>(
        'http://www.site.org/a',
        queryParameters: {'q': '1'},
      );
      expect(response.data, 'results over https');
      expect(site.requests, [
        ('http://www.site.org/a?q=1', 'seen=1'),
        ('https://www.site.org/a?q=1', 'seen=1; cf_clearance=good'),
      ]);
      expect(pages.opened, 0);
      final held = store['site.org']!;
      expect(held.cookies, hasLength(2));
      expect(held.lifetime, isNull);
      expect(held.browserOnly, isFalse);
    });

    test('that has lapsed meanwhile is solved over https, though http met the '
        'check first', () async {
      var now = DateTime(2026, 10, 10, 12);
      store = ClearanceStore(clock: () => now);
      build(
        _HttpToo(sendsOn: false),
        pageList: [FakePage(_clears(value: 'good'), cookieDomain: '.site.org')],
      );
      clear('lapsed');
      now = now.add(const Duration(hours: 1));
      final response = await dio.get<String>('http://www.site.org/a');
      expect(response.data, 'results over https');
      expect(pages.pages.single.loaded, 'https://www.site.org/a');
      expect(store['site.org']!.browserOnly, isFalse);
    });

    test(
      'that a check over http earns takes its request to https, and the '
      'site is not taken for one that lets only the browser through',
      () async {
        build(
          _HttpToo(sendsOn: false),
          pageList: [
            FakePage(const [
              Step.check(),
              Step.check(),
              Step(
                'Example',
                cookies: [
                  StoredCookie(
                    name: 'cf_clearance',
                    value: 'good',
                    domain: '.site.org',
                    secure: true,
                  ),
                ],
              ),
            ]),
          ],
        );
        final response = await dio.get<String>('http://www.site.org/a');
        expect(response.data, 'results over https');
        expect(site.requests, [
          ('http://www.site.org/a', ''),
          ('https://www.site.org/a', 'cf_clearance=good'),
        ]);
        expect(pages.pages.single.loaded, 'http://www.site.org/a');
        expect(store['site.org']!.browserOnly, isFalse);
      },
    );

    test("that is another host's own has no say over http here: the check is "
        'solved where it was met', () async {
      var now = DateTime(2026, 10, 10, 12);
      store = ClearanceStore(clock: () => now);
      build(
        _HttpToo(sendsOn: false),
        pageList: [FakePage(_clears(value: 'good'), cookieDomain: '.site.org')],
      );
      store.recordSolve(
        'site.org',
        cookies: const [
          StoredCookie(
            name: 'cf_clearance',
            value: 'good',
            domain: 'www.site.org',
            secure: true,
          ),
        ],
        agent: 'Engine/1.0',
        url: 'https://www.site.org/',
      );
      now = now.add(const Duration(minutes: 10));
      final response = await dio.get<String>('http://old.site.org/a');
      expect(response.data, 'results over http');
      expect(pages.pages.single.loaded, 'http://old.site.org/a');
      expect(site.requests, [
        ('http://old.site.org/a', ''),
        ('http://old.site.org/a', 'cf_clearance=good'),
      ]);
    });

    test('has nowhere to go at an http address with a port of its own: the '
        'check is the answer, and nothing is sent twice', () async {
      build(_HttpToo(sendsOn: false));
      clear('good');
      final response = await dio.post<String>(
        'http://www.site.org:8080/a',
        data: 'x',
      );
      expect(response.statusCode, 403);
      expect(site.requests, [('http://www.site.org:8080/a', 'seen=1')]);
      expect(pages.opened, 0);
      expect(store['site.org']!.cookies, hasLength(2));
      expect(store['site.org']!.browserOnly, isFalse);
    });

    test('an answer over http is no proof of it, and an extension that sends '
        'one of its cookies itself takes it to https alone', () async {
      build(_HttpToo(sendsOn: false, open: true));
      clear('good');
      const own = {'Cookie': 'cf_clearance=good; own=1'};
      await dio.get<String>(
        'http://www.site.org/a',
        options: Options(headers: own),
      );
      expect(store['site.org']!.lastAcceptedAt, isNull);
      await dio.get<String>(
        'https://www.site.org/a',
        options: Options(headers: own),
      );
      expect(store['site.org']!.lastAcceptedAt, isNotNull);
      expect(site.requests, [
        ('http://www.site.org/a', 'own=1; seen=1'),
        ('https://www.site.org/a', 'cf_clearance=good; own=1; seen=1'),
      ]);
    });

    test('goes to no other host over http either, when an extension sends it '
        'there itself', () async {
      build(_HttpToo(sendsOn: false, open: true));
      clear('good');
      for (final address in [
        'http://cdn.other.com/a',
        'https://cdn.other.com/a',
      ]) {
        await dio.get<String>(
          address,
          options: Options(headers: {'Cookie': 'cf_clearance=good; own=1'}),
        );
      }
      expect(site.requests, [
        ('http://cdn.other.com/a', 'own=1'),
        ('https://cdn.other.com/a', 'cf_clearance=good; own=1'),
      ]);
    });

    test("a site's own Secure cookies stay off its http addresses, and off "
        "another site's too, but for a plain mark", () async {
      build(_HttpToo(sendsOn: false, open: true));
      store.recordSolve(
        'site.org',
        cookies: const [
          StoredCookie(
            name: 'age_verified',
            value: '1',
            domain: '.site.org',
            secure: true,
          ),
          StoredCookie(
            name: 'sid',
            value: 'a7',
            domain: '.site.org',
            secure: true,
          ),
        ],
        agent: 'Engine/1.0',
        url: 'https://www.site.org/',
      );
      for (final address in ['http://www.site.org/a', 'http://b.other.com/a']) {
        await dio.get<String>(
          address,
          options: Options(
            headers: {'Cookie': 'age_verified=1; sid=a7; own=1'},
          ),
        );
      }
      expect(site.requests, [
        ('http://www.site.org/a', 'own=1'),
        ('http://b.other.com/a', 'age_verified=1; own=1'),
      ]);
    });

    test('takes what signs in back to https with it, where a redirect had led '
        'off it to a check', () async {
      build(_HttpToo());
      clear('good');
      final links = _Links((options) {
        if (options.uri.path == '/b') return ResponseBody.fromString('b', 200);
        final open = Uri.parse('http://www.site.org/b');
        return ResponseBody.fromString(
          '<html><title>Just a moment...</title></html>',
          403,
          headers: {
            'server': ['cloudflare'],
            'cf-mitigated': ['challenge'],
          },
        )..redirects = [RedirectRecord(302, 'GET', open)];
      });
      dio.httpClientAdapter = links;
      final response = await dio.get<String>(
        'https://www.site.org/a',
        options: Options(headers: {'authorization': 'Bearer own'}),
      );
      expect(response.data, 'b');
      expect('${links.requests.last.uri}', 'https://www.site.org/b');
      expect(links.requests.last.headers['authorization'], 'Bearer own');
    });
  });

  group('moved sites', () {
    late _Moved site;
    late Dio dio;
    late PageFactory pages;
    late ClearanceSolver solver;

    void build(_Moved adapter, {List<FakePage>? pageList}) {
      site = adapter;
      pages = PageFactory(
        pageList ??
            [FakePage(_clears(value: 'good'), cookieDomain: '.new.org')],
      );
      solver = _solver(store, pages.call);
      dio = Dio()..httpClientAdapter = site;
      dio.interceptors.add(
        ClearanceInterceptor(
          dio: dio,
          store: store,
          solver: solver,
          siteKeys: _keys,
          checks: solver.checks,
        ),
      );
    }

    test(
      'a site that moved is checked and cleared on its new domain',
      () async {
        build(_Moved());
        final response = await dio.get<String>(
          'https://www.old.com/search?q=a',
        );
        expect(response.data, 'results from www.new.org');
        expect(store.movedTo('www.old.com'), Uri.parse('https://www.new.org'));
        expect(pages.pages.single.loaded, 'https://www.new.org/search?q=a');
        expect(site.requests.last.host, 'www.new.org');
        expect(solver.checks['new.org']!.movedFrom, 'old.com');
        expect(store.isFresh('new.org'), isTrue);
      },
    );

    test(
      'later requests to the old domain go straight to the new one',
      () async {
        build(_Moved());
        store
          ..recordMove('www.old.com', Uri.parse('https://www.new.org'))
          ..recordSolve(
            'new.org',
            cookies: const [
              StoredCookie(
                name: 'cf_clearance',
                value: 'good',
                domain: '.new.org',
              ),
            ],
            agent: 'Engine/1.0',
            url: 'https://www.new.org/',
          );
        final response = await dio.get<String>('https://www.old.com/a?b=1');
        expect(response.data, 'results from www.new.org');
        expect(site.requests.single, Uri.parse('https://www.new.org/a?b=1'));
        expect(pages.opened, 0);
      },
    );

    test('a temporary redirect in the chain is no move', () async {
      build(_Moved(codes: const [301, 302]));
      await dio.get<String>('https://www.old.com/search?q=a');
      expect(store.movedTo('www.old.com'), isNull);
    });

    test("a name and password in the old address stay behind: they were the "
        "old site's", () async {
      build(_Moved()..newOpen = true);
      store.recordMove('www.old.com', Uri.parse('https://www.new.org'));
      await dio.get<String>('https://me:word@www.old.com/a?b=1');
      expect(site.requests, [Uri.parse('https://www.new.org/a?b=1')]);
    });

    test('a dead new domain drops the move, and the old address is asked '
        'once', () async {
      build(_Moved()..newDown = true);
      store.recordMove('www.old.com', Uri.parse('https://www.new.org'));
      final response = await dio.get<String>('https://www.old.com/a');
      expect(response.data, 'results from www.old.com');
      expect(store.movedTo('www.old.com'), isNull);
      expect(site.requests, [
        Uri.parse('https://www.new.org/a'),
        Uri.parse('https://www.old.com/a'),
      ]);
    });

    test('a dead new domain: the old address gets the request as it was, and '
        'nothing of the new one\'s clearance', () async {
      build(_Moved()..newDown = true);
      store
        ..recordMove('www.old.com', Uri.parse('https://www.new.org'))
        ..recordSolve(
          'new.org',
          cookies: const [
            StoredCookie(
              name: 'cf_clearance',
              value: 'good',
              domain: '.new.org',
              secure: true,
            ),
          ],
          agent: 'Engine/1.0',
          url: 'https://www.new.org/',
        );
      await dio.get<String>(
        'http://www.old.com/a',
        options: Options(
          headers: {'Cookie': 'sid=1', 'authorization': 'Bearer old'},
        ),
      );
      expect(site.requests, [
        Uri.parse('https://www.new.org/a'),
        Uri.parse('http://www.old.com/a'),
      ]);
      expect(site.cookies, ['cf_clearance=good', 'sid=1']);
      expect(site.signedIn, [null, 'Bearer old']);
    });

    test('a move is its host\'s: the old site\'s other hosts stay where '
        'they are', () async {
      build(_Moved());
      await dio.get<String>('https://www.old.com/search?q=a');
      site.requests.clear();
      final response = await dio.get<String>('https://api.old.com/v1');
      expect(site.requests.first, Uri.parse('https://api.old.com/v1'));
      expect(response.data, 'results from api.old.com');
    });

    test('a site that moves again: its old address goes straight to the '
        'newest', () async {
      // Both behind Cloudflare: a check on each, cleared in turn.
      build(
        _Moved()..newerChecks = true,
        pageList: [
          FakePage(_clears(value: 'good'), cookieDomain: '.new.org'),
          FakePage(_clears(value: 'good'), cookieDomain: '.newer.org'),
        ],
      );
      await dio.get<String>('https://www.old.com/a');
      site.newerMove = true;
      await dio.get<String>('https://www.old.com/a');
      site.requests.clear();
      final response = await dio.get<String>('https://www.old.com/a');
      expect(site.requests.first.host, 'www.newer.org');
      expect(response.data, 'results from www.newer.org');
      expect(store.movedTo('www.old.com'), Uri.parse('https://www.newer.org'));
    });

    test('a redirect to a site whose clearance is fresh takes the '
        'clearance there, and is no refusal', () async {
      build(_Moved(codes: const [302]));
      store.recordSolve(
        'new.org',
        cookies: const [
          StoredCookie(name: 'cf_clearance', value: 'good', domain: '.new.org'),
        ],
        agent: 'Engine/1.0',
        url: 'https://www.new.org/',
      );
      final response = await dio.get<String>('https://www.old.com/a');
      expect(response.data, 'results from www.new.org');
      expect(store['new.org']!.browserOnly, isFalse);
      expect(pages.opened, 0);
      expect(solver.checks['new.org']?.pending ?? false, isFalse);
    });

    test('a request sent where its site moved leaves its own cookies '
        'behind, and what signs in there', () async {
      build(_Moved());
      final options = Options(
        headers: {
          'Cookie': 'session=old',
          'authorization': 'Bearer old',
          'X-Mine': '1',
        },
      );
      await dio.get<String>('https://www.old.com/a', options: options);
      expect(site.cookies.last, isNot(contains('session=old')));
      expect(site.signedIn, ['Bearer old', null]);
      await dio.get<String>('https://www.old.com/b', options: options);
      expect(site.requests.last.host, 'www.new.org');
      expect(site.cookies.last, isNot(contains('session=old')));
      expect(site.cookies.last, contains('cf_clearance=good'));
      expect(site.signedIn, ['Bearer old', null, null]);
    });

    test('what signs in stays out of a page of another site that a redirect '
        'led to', () async {
      final page = FakePage(
        const [Step('Example')],
        cookieDomain: '.new.org',
        onFetch: (request) async => InPageResponse(
          status: 200,
          url: Uri.parse(request.url),
          headers: const {},
          body: 'from the page',
        ),
      );
      build(_Moved(codes: const [302]), pageList: [page]);
      // Let through a moment ago without a cookie, and it checks again.
      store.recordSolve(
        'new.org',
        cookies: const [],
        agent: 'Engine/1.0',
        url: 'https://www.new.org/',
      );
      final response = await dio.get<String>(
        'https://www.old.com/a',
        options: Options(
          headers: {'authorization': 'Bearer old', 'X-Mine': '1'},
        ),
      );
      expect(response.data, 'from the page');
      final names = page.fetched.single.headers.keys.map(
        (name) => name.toLowerCase(),
      );
      expect(names, contains('x-mine'));
      expect(names, isNot(contains('authorization')));
    });

    // GitHub sends a repository's raw address to github.com, path kept, for
    // good: that's no site moving. Only a site behind a bot check is followed.
    test(
      'a permanent redirect to an answer that is no check is no move',
      () async {
        build(_Moved()..newOpen = true);
        final response = await dio.get<String>('https://www.old.com/a');
        expect(response.data, 'results from www.new.org');
        expect(store.movedTo('www.old.com'), isNull);
      },
    );

    test('a site that moved back is no longer sent away', () async {
      build(_Moved()..movedBack = true);
      store.recordMove('www.old.com', Uri.parse('https://www.new.org'));
      final response = await dio.get<String>('https://www.old.com/a');
      expect(response.data, 'results from www.old.com');
      expect(store.movedTo('www.old.com'), isNull);
    });

    test('a new domain whose TLS handshake fails is dead too', () async {
      build(_Moved()..newTlsFails = true);
      store.recordMove('www.old.com', Uri.parse('https://www.new.org'));
      final response = await dio.get<String>('https://www.old.com/a');
      expect(response.data, 'results from www.old.com');
      expect(store.movedTo('www.old.com'), isNull);
    });
  });

  group('Clearance', () {
    test('a low-end device gets two pages, others the platform\'s default', () {
      final solver = _solver(store, PageFactory(const []).call);
      Clearance.instance.debugUse(
        store: store,
        siteKeys: _keys,
        solver: solver,
      );
      Clearance.instance.fitTo(const DeviceProfile(tier: DeviceTier.low));
      expect(solver.parallel, 2);
      expect(solver.keptOrigins, 1);
      Clearance.instance.fitTo(const DeviceProfile());
      expect(solver.parallel, ClearanceSolver.defaultParallel);
      expect(solver.keptOrigins, ClearanceSolver.defaultParallel - 1);
    });

    testWidgets('back from the store with a newer browser, a site that stopped '
        'at the old one is asked again; with the old one it stays', (
      tester,
    ) async {
      const update = MethodChannel('skystream/browser_update');
      // Without an answer of the test's own the engine gives one, in its time.
      const browser =
          'dev.flutter.pigeon.challenge_browser.PageHostApi.capabilities';
      final messenger = tester.binding.defaultBinaryMessenger
        ..setMockMethodCallHandler(update, (_) async => true)
        ..setMockMessageHandler(browser, (_) async => null);
      addTearDown(
        () => messenger
          ..setMockMethodCallHandler(update, null)
          ..setMockMessageHandler(browser, null),
      );
      final solver = _solver(store, PageFactory(const []).call)
        ..engineOutdated = true;
      solver.checks
        ..update('old.example.com', CheckState.outdated)
        ..update('blocked.example.com', CheckState.blocked);
      Clearance.instance.debugUse(
        store: store,
        siteKeys: _keys,
        solver: solver,
      );
      Future<void> visitStore() async {
        await Clearance.instance.updateBrowser();
        for (final state in [
          AppLifecycleState.inactive,
          AppLifecycleState.hidden,
          AppLifecycleState.paused,
          AppLifecycleState.hidden,
          AppLifecycleState.inactive,
          AppLifecycleState.resumed,
        ]) {
          tester.binding.handleAppLifecycleStateChanged(state);
        }
        await tester.pump();
      }

      await visitStore();
      expect(solver.checks['old.example.com']!.state, CheckState.outdated);

      solver.engineOutdated = false;
      await visitStore();
      expect(solver.checks['old.example.com']!.state, CheckState.cleared);
      expect(solver.checks['blocked.example.com']!.state, CheckState.blocked);
    });
  });

  group('ClearanceInterceptor', () {
    late _Site site;
    late Dio dio;
    late PageFactory pages;
    late ClearanceSolver solver;

    void build({List<FakePage>? pageList}) {
      pages = PageFactory(pageList ?? [FakePage(_clears(value: 'good'))]);
      solver = _solver(store, pages.call);
      dio = Dio()..httpClientAdapter = site;
      dio.interceptors.add(
        ClearanceInterceptor(
          dio: dio,
          store: store,
          solver: solver,
          siteKeys: _keys,
          checks: solver.checks,
        ),
      );
    }

    setUp(() => site = _Site());

    test('a site on hold meets its check: its row says it couldn\'t be '
        'reached, not that it is checking', () async {
      build();
      solver.markIneffective('example.com');
      await dio.get<String>(
        'https://www.example.com/',
        options: Options(validateStatus: (_) => true),
      );
      expect(solver.checks['example.com']!.state, CheckState.ineffective);
    });

    test(
      'an API call on a site\'s own port is checked at that port\'s root',
      () async {
        build();
        await dio.get<String>(
          'https://www.example.com:8443/v1/search?q=a',
          options: Options(headers: {'Accept': 'application/json'}),
        );
        expect(pages.pages.single.loaded, 'https://www.example.com:8443/');
      },
    );

    // dart:io tells of such a redirect as the site wrote it, with no host.
    test('a check behind a redirect that names a path alone is solved on its '
        'site', () async {
      build();
      dio.httpClientAdapter = _Links((options) {
        if ('${options.headers['Cookie']}'.contains('cf_clearance=good')) {
          return ResponseBody.fromString('at ${options.uri}', 200);
        }
        return ResponseBody.fromString(
          '',
          403,
          headers: {
            'cf-mitigated': ['challenge'],
          },
        )..redirects = [RedirectRecord(302, 'GET', Uri.parse('/en/?a=b'))];
      });
      final response = await dio.get<String>('https://www.example.com/');
      expect(response.data, 'at https://www.example.com/en/?a=b');
      expect(pages.pages.single.loaded, 'https://www.example.com/en/?a=b');
      expect(store.all.single.site, 'example.com');
    });

    // The store is a file in clear, and such an address can hold a person's
    // key: an add-on's has it in its path, a scraper's in its query.
    test(
      'the try opens the root for an API call and files that, cleared or not; '
      'a page is opened whole, and filed without its query',
      () async {
        const page = 'https://www.example.com/of-one-person/list';
        const own = '$page?for=them';
        const root = 'https://www.example.com/';
        Future<(String?, String?)> openedAndFiledFor(
          Options options, {
          required List<Step> check,
        }) async {
          store.clear();
          build(pageList: [FakePage(check)]);
          await dio.request<String>(
            own,
            options: options.copyWith(validateStatus: (_) => true),
          );
          final filed = store['example.com']!.checkUrl;
          await solver.dispose();
          return (pages.pages.single.loaded, filed);
        }

        final json = Options(headers: {'Accept': 'application/json'});
        for (final check in [
          _clears(value: 'good'),
          const [Step.check()],
        ]) {
          for (final (options, opened, filed) in [
            (json, root, root),
            (Options(method: 'POST'), root, root),
            (Options(), own, page),
          ]) {
            expect(await openedAndFiledFor(options, check: check), (
              opened,
              filed,
            ));
          }
        }
      },
    );

    test(
      "an extension's request opens its own address once the root's clearance "
      "didn't help; an add-on's and the app's own never do",
      () async {
        const own = 'https://www.example.com/of-one-person/list?for=them';
        const root = 'https://www.example.com/';
        for (final (source, isOpened) in const [
          ('js:one', true),
          ('nuvio:one/two', true),
          ('stremio:www.example.com', false),
          (null, false),
        ]) {
          store.clear();
          build(
            pageList: [
              FakePage(const [Step('Example')]),
              FakePage(
                isOpened ? _clears(value: 'good') : const [Step('Example')],
              ),
            ],
          );
          final response = await dio.get<String>(
            own,
            options: Options(
              headers: {'Accept': 'application/json'},
              extra: {ClearanceExtra.source: ?source},
              validateStatus: (_) => true,
            ),
          );
          expect(response.statusCode == 200, isOpened, reason: '$source');
          expect(
            [for (final page in pages.pages) page.loaded],
            // A site that refuses all the same is asked from its own page.
            [root, if (isOpened) own else root],
            reason: '$source',
          );
          expect(pages.opened, 2, reason: '$source');
          expect(store['example.com']!.checkUrl, root, reason: '$source');
          expect(
            store['example.com']!.browserOnly,
            !isOpened,
            reason: '$source',
          );
          await solver.dispose();
        }
      },
    );

    test(
      "a 200 page that is Anubis's check is solved, and the request sent again",
      () async {
        final anubis = _AnubisSite();
        pages = PageFactory([FakePage(_clears(value: 'good'))]);
        solver = _solver(store, pages.call);
        dio = Dio()..httpClientAdapter = anubis;
        dio.interceptors.add(
          ClearanceInterceptor(
            dio: dio,
            store: store,
            solver: solver,
            siteKeys: _keys,
            checks: solver.checks,
          ),
        );
        final response = await dio.get<String>('https://www.example.com/');
        expect(response.data, 'results');
        expect(pages.opened, 1);
      },
    );

    test(
      "a 200 answer is read for a check only if it's HTML, and then only its "
      'first 16 KB',
      () async {
        // Phase 4's review: every 200 answer read as bytes was decoded whole
        // before its type was looked at (a poster, a subtitle file). Anubis'
        // and HostAdmin's marks are in a page's head, as the engine reads it.
        final read = <String, int>{};
        pages = PageFactory([FakePage(_clears(value: 'good'))]);
        solver = _solver(store, pages.call);
        dio = Dio()..httpClientAdapter = _Large();
        dio.interceptors
          ..add(
            InterceptorsWrapper(
              onResponse: (response, handler) {
                final path = response.requestOptions.uri.path;
                response.data = _Counted(response.data as List<int>, (index) {
                  read[path] = index > (read[path] ?? -1) ? index : read[path]!;
                });
                handler.next(response);
              },
            ),
          )
          ..add(
            ClearanceInterceptor(
              dio: dio,
              store: store,
              solver: solver,
              siteKeys: _keys,
              checks: solver.checks,
            ),
          );
        final bytes = Options(responseType: ResponseType.bytes);
        await dio.get<List<int>>(
          'https://www.example.com/poster.jpg',
          options: bytes,
        );
        await dio.get<List<int>>('https://www.example.com/', options: bytes);
        expect(read['/poster.jpg'], isNull, reason: 'not HTML: never read');
        expect(read['/'], lessThan(16 * 1024));
        expect(pages.opened, 0);
      },
    );

    test('a streamed 200 answer is never read to look for a check', () async {
      final anubis = _AnubisSite();
      pages = PageFactory([FakePage(_clears(value: 'good'))]);
      solver = _solver(store, pages.call);
      dio = Dio()..httpClientAdapter = anubis;
      dio.interceptors.add(
        ClearanceInterceptor(
          dio: dio,
          store: store,
          solver: solver,
          siteKeys: _keys,
          checks: solver.checks,
        ),
      );
      final response = await dio.get<ResponseBody>(
        'https://www.example.com/',
        options: Options(responseType: ResponseType.stream),
      );
      expect(response.statusCode, 200);
      expect(pages.opened, 0);
    });

    group("a link's test (4A-R11)", () {
      Options testing(void Function() onWait) => Options(
        responseType: ResponseType.stream,
        validateStatus: (_) => true,
        extra: {
          ClearanceExtra.linkTest: true,
          ClearanceExtra.onWait: ({required bool waiting}) => onWait(),
        },
      );

      test('that meets a check has it for its answer, unread: no page opens, '
          'nobody waits, and nothing is filed', () async {
        build();
        var waits = 0;
        final response = await dio.get<ResponseBody>(
          'https://www.example.com/film.mkv',
          options: testing(() => waits++),
        );
        expect(response.statusCode, 403);
        expect(
          await utf8.decodeStream(response.data!.stream),
          contains('Just a moment...'),
        );
        expect((pages.opened, waits), (0, 0));
        expect(site.requests, hasLength(1));
        expect(solver.checks['example.com'], isNull);
        expect(store['example.com'], isNull);
      });

      test('goes with the clearance of its site, but through no page of it, '
          'though every other request there does', () async {
        store
          ..recordSolve(
            'example.com',
            cookies: const [
              StoredCookie(
                name: 'cf_clearance',
                value: 'good',
                domain: '.example.com',
              ),
            ],
            agent: 'Engine/1.0',
            url: 'https://example.com/',
          )
          ..markBrowserOnly('example.com');
        build();
        var waits = 0;
        final response = await dio.get<ResponseBody>(
          'https://www.example.com/film.mkv',
          options: testing(() => waits++),
        );
        expect(await utf8.decodeStream(response.data!.stream), 'results');
        expect((pages.opened, waits), (0, 0));
        expect(
          site.requests.single.headers['Cookie'],
          contains('cf_clearance=good'),
        );
      });

      /// What a test of [url] finds among [links], asked with [headers].
      Future<LinkTestResult> tested(
        _Links links, {
        String url = 'https://www.example.com/film',
        Map<String, String>? headers,
      }) {
        build();
        dio.httpClientAdapter = links;
        return LinkProbeService(dio)
            .test(url, headers: headers, scope: CallScope());
      }

      /// [site] is cleared, and the person is signed in there, to all of it or
      /// to [signedInTo].
      void clear(String site, {String? signedInTo}) => store.recordSolve(
        site,
        cookies: [
          StoredCookie(
            name: 'cf_clearance',
            value: 'of-$site',
            domain: '.$site',
          ),
          StoredCookie(
            name: 'session',
            value: 'mine',
            domain: signedInTo ?? '.$site',
          ),
        ],
        agent: 'Engine/1.0',
        url: 'https://$site/',
      );

      const film = LinkTestResult(LinkTestOutcome.works, bytes: 9000000);

      test('gives each site on its way the cookies of its own check, and none '
          'a person\'s sign-in', () async {
        clear('example.com');
        clear('files.org');
        final links = _Links(
          (options) => options.uri.host == 'www.example.com'
              ? _Links.sendsTo('https://cdn.files.org/film')
              : _Links.film(),
        );
        expect(await tested(links), film);
        expect(
          [
            for (final RequestOptions(:uri, :headers) in links.requests)
              (uri.host, headers['Cookie'], headers['User-Agent']),
          ],
          [
            ('www.example.com', 'cf_clearance=of-example.com', 'Engine/1.0'),
            ('cdn.files.org', 'cf_clearance=of-files.org', 'Engine/1.0'),
          ],
        );
      });

      test('asks at the link\'s own address, as the player does, though its '
          'site is known to have moved: what proves who asks is for that '
          'address alone', () async {
        store.recordMove('www.example.com', Uri.parse('https://www.new.org'));
        final links = _Links(
          (options) => options.uri.host == 'www.example.com'
              ? _Links.sendsTo('https://www.new.org/film')
              : _Links.film(),
        );
        const headers = {'X-Api-Key': 'mine', 'Referer': 'https://a.test/'};
        expect(await tested(links, headers: headers), film);
        expect(
          [
            for (final RequestOptions(:uri, :headers) in links.requests)
              (uri.host, headers['X-Api-Key'], headers['Referer']),
          ],
          [
            ('www.example.com', 'mine', 'https://a.test/'),
            ('www.new.org', null, 'https://a.test/'),
          ],
        );
      });

      // A site that misses a sign-in says so in its own way, also with a 404.
      test('that gets anything but a video where a sign-in was kept back is '
          'untested: the player sends it. One that is for another address was '
          'not kept back', () async {
        const untested = LinkTestResult(LinkTestOutcome.untested);
        for (final (answer, result, untestedIfKept) in [
          for (final status in [401, 403, 404])
            (
              () => ResponseBody.fromString('', status),
              LinkTestResult(LinkTestOutcome.refused, status: status),
              true,
            ),
          (
            () => ResponseBody.fromString(
              '<html><title>Sign in</title>',
              200,
              headers: {
                'content-type': ['text/html'],
              },
            ),
            const LinkTestResult(LinkTestOutcome.notVideo),
            true,
          ),
          (_Links.film, film, false),
        ]) {
          for (final elsewhere in [null, 'account.example.com']) {
            clear('example.com', signedInTo: elsewhere);
            expect(
              await tested(_Links((_) => answer())),
              elsewhere == null && untestedIfKept ? untested : result,
              reason: 'signed in at ${elsewhere ?? 'all of it'}',
            );
          }
          // It was kept back at its first stop, and the next one, which the
          // person has no sign-in for, answers.
          clear('example.com');
          expect(
            await tested(
              _Links(
                (options) => options.uri.host == 'www.example.com'
                    ? _Links.sendsTo('https://files.test/film')
                    : answer(),
              ),
            ),
            untestedIfKept ? untested : result,
          );
        }
      });

      test('goes with the agent its link names, however it is written, and '
          'with its site\'s when it names none', () async {
        clear('example.com');
        for (final (headers, agent) in [
          ({'User-Agent': 'Own/1'}, 'Own/1'),
          ({'user-agent': 'Own/1'}, 'Own/1'),
          ({'Referer': 'https://a.test/'}, 'Engine/1.0'),
          (null, 'Engine/1.0'),
        ]) {
          final links = _Links((_) => _Links.film());
          expect(await tested(links, headers: headers), film);
          final sent = links.requests.single.headers;
          expect(sent['User-Agent'], agent);
          expect(sent['Cookie'], 'cf_clearance=of-example.com');
          expect('$sent'.toLowerCase(), isNot(contains('skystream')));
        }
      });
    });

    test('a challenge is met under the extension that asked', () async {
      build();
      await dio.get<String>(
        'https://www.example.com/',
        options: Options(extra: {ClearanceExtra.source: 'js:a'}),
      );
      expect(solver.checks['example.com']!.sources, {'js:a'});
    });

    test(
      'a challenge is solved and the request sent again with the clearance',
      () async {
        build();
        final response = await dio.get<String>(
          'https://www.example.com/search?q=a',
          options: Options(headers: {'User-Agent': 'Plugin/1'}),
        );
        expect(response.statusCode, 200);
        expect(response.data, 'results');
        final retry = site.requests.last;
        expect(retry.headers['Cookie'], contains('cf_clearance=good'));
        expect(retry.headers['User-Agent'], 'Engine/1.0');
        expect(pages.pages.single.loaded, 'https://www.example.com/search?q=a');
      },
    );

    test('a cleared site gets its cookies and agent with no solve', () async {
      store.recordSolve(
        'example.com',
        cookies: const [
          StoredCookie(
            name: 'cf_clearance',
            value: 'good',
            domain: '.example.com',
          ),
        ],
        agent: 'Engine/1.0',
        url: 'https://example.com/',
      );
      build();
      final response = await dio.get<String>(
        'https://api.example.com/x',
        options: Options(headers: {'Cookie': 'session=1; cf_clearance=old'}),
      );
      expect(response.data, 'results');
      expect(pages.opened, 0);
      final sent = site.requests.single.headers['Cookie'] as String;
      expect(sent, contains('session=1'));
      expect(sent, contains('cf_clearance=good'));
      expect(sent, isNot(contains('old')));
    });

    test('the plugin keeps its own agent when it asks to', () async {
      store.recordSolve(
        'example.com',
        cookies: const [
          StoredCookie(
            name: 'cf_clearance',
            value: 'good',
            domain: '.example.com',
          ),
        ],
        agent: 'Engine/1.0',
        url: 'https://example.com/',
      );
      site.needsAgent = false;
      build();
      await dio.get<String>(
        'https://example.com/x',
        options: Options(
          headers: {'User-Agent': 'Plugin/1', keepUserAgentHeader: '1'},
        ),
      );
      final sent = site.requests.single.headers;
      expect(sent['User-Agent'], 'Plugin/1');
      expect(sent.keys, isNot(contains(keepUserAgentHeader)));
    });

    test(
      'a site refusing a fresh clearance goes browser-only, through a page',
      () async {
        site.refusesClients = true;
        final inPage = FakePage(
          const [Step('Example')],
          onFetch: (r) async => InPageResponse(
            status: 200,
            url: Uri.parse(r.url),
            headers: const {'content-type': 'text/html'},
            body: 'from the page',
          ),
        );
        build(
          pageList: [
            FakePage(_clears(value: 'good')),
            inPage,
          ],
        );
        final response = await dio.get<String>('https://example.com/list');
        expect(response.data, 'from the page');
        expect(store['example.com']!.browserOnly, isTrue);
        // The next request goes straight to the page.
        final next = await dio.get<String>('https://example.com/other');
        expect(next.data, 'from the page');
        expect(inPage.fetched.map((r) => r.url), [
          'https://example.com/list',
          'https://example.com/other',
        ]);
      },
    );

    test('a site the browser sees no check on, that refuses clients, goes through the page', () async {
      site.refusesClients = true;
      final inPage = FakePage(
        const [Step('Example')],
        onFetch: (r) async => InPageResponse(
          status: 200,
          url: Uri.parse(r.url),
          headers: const {'content-type': 'text/html'},
          body: 'from the page',
        ),
      );
      build(
        pageList: [
          FakePage(const [Step('Example')]),
          inPage,
        ],
      );
      final response = await dio.get<String>('https://example.com/list');
      expect(response.data, 'from the page');
      final sent = site.requests.length;
      final next = await dio.get<String>('https://example.com/other');
      expect(next.data, 'from the page');
      expect(site.requests.length, sent, reason: 'straight to the page');
    });

    test(
      'a site whose page can\'t send its requests is left alone for a while, '
      'once it has refused the app again and its page had a second try',
      () async {
        site.refusesClients = true;
        FakePage inPage() => FakePage(
          const [Step('Example')],
          onFetch: (r) async =>
              throw const InPageFetchException('TypeError: Failed to fetch'),
        );
        final tries = [inPage(), inPage()];
        build(
          pageList: [
            FakePage(const [Step('Example')]),
            ...tries,
          ],
        );
        for (final (path, opened, state) in [
          // The network may have gone just then.
          ('a', 2, CheckState.cleared),
          ('b', 3, CheckState.ineffective),
          ('c', 3, CheckState.ineffective),
        ]) {
          final response = await dio.get<String>(
            'https://example.com/$path',
            options: Options(validateStatus: (_) => true),
          );
          expect(response.statusCode, 403, reason: path);
          expect(pages.opened, opened, reason: '$path: no new solve');
          expect(solver.checks['example.com']!.state, state, reason: path);
        }
        expect(
          [
            for (final page in tries)
              [for (final request in page.fetched) request.url],
          ],
          [
            ['https://example.com/a'],
            // Before that counts, whether it gets through to the site at all.
            ['https://example.com/b', 'https://example.com/'],
          ],
        );
      },
    );

    group('a browser-only site that refuses without a word of a check', () {
      const denied = '<html><h1>Access Denied</h1></html>';
      late DateTime now;

      /// The site is known to let only the browser through, and its clearance
      /// has run out.
      void know({
        required List<FakePage> pageList,
        required (int, String) refusal,
        bool isBrowserOnly = true,
      }) {
        now = DateTime(2026, 12, 25);
        store = ClearanceStore(clock: () => now);
        site
          ..refusesClients = true
          ..refusal = refusal;
        build(pageList: pageList);
        store
          ..recordSolve(
            'example.com',
            cookies: const [
              StoredCookie(
                name: 'cf_clearance',
                value: 'old',
                domain: '.example.com',
              ),
            ],
            agent: 'Engine/1.0',
            url: 'https://example.com/',
          )
          ..recordCheck('example.com', 'https://example.com/');
        if (isBrowserOnly) store.markBrowserOnly('example.com');
        now = now.add(const Duration(minutes: 5));
      }

      FakePage answers({int status = 200, String body = 'from the page'}) =>
          FakePage(
            const [Step('Example')],
            onFetch: (r) async => InPageResponse(
              status: status,
              url: Uri.parse(r.url),
              headers: const {'server': 'cloudflare'},
              body: body,
            ),
          );

      final any = Options(validateStatus: (_) => true);

      test('is solved, and its page asked', () async {
        know(
          refusal: (403, denied),
          pageList: [
            FakePage(_clears(value: 'good')),
            answers(),
          ],
        );
        final response = await dio.get<String>('https://example.com/a');
        expect(response.data, 'from the page');
        expect(solver.checks['example.com']!.state, CheckState.cleared);
      });

      test('needs a person where its check does', () async {
        know(
          refusal: (403, denied),
          pageList: [
            FakePage(const [Step.check()]),
          ],
        );
        final response = await dio.get<String>(
          'https://example.com/a',
          options: any,
        );
        expect(response.statusCode, 403);
        expect(response.data, denied);
        expect(solver.checks['example.com']!.state, CheckState.needsYou);
      });

      test(
        'and what its own page is refused is its answer, asked for once',
        () async {
          final page = answers(status: 403, body: denied);
          know(
            refusal: (403, denied),
            pageList: [
              FakePage(_clears(value: 'good')),
              page,
            ],
          );
          for (final path in ['a', 'b']) {
            final response = await dio.get<String>(
              'https://example.com/$path',
              options: any,
            );
            expect(response.statusCode, 403);
            expect(response.data, denied);
          }
          expect(page.fetched, hasLength(2));
          expect(
            pages.opened,
            2,
            reason: 'one solve, and one page to ask from',
          );
          expect(solver.checks['example.com']!.state, CheckState.cleared);
        },
      );

      test('nor when that comes as a stream', () async {
        final page = answers(status: 403, body: denied);
        know(
          refusal: (403, denied),
          pageList: [
            FakePage(_clears(value: 'good')),
            page,
          ],
        );
        final response = await dio.get<ResponseBody>(
          'https://example.com/a',
          options: Options(
            responseType: ResponseType.stream,
            validateStatus: (_) => true,
          ),
        );
        expect(response.statusCode, 403);
        expect(
          utf8.decode([
            await for (final part in response.data!.stream) ...part,
          ]),
          denied,
        );
        expect(page.fetched, hasLength(1));
        expect(pages.opened, 2);
      });

      test('while its clearance holds, a refusal is that request\'s own: no '
          'solve, and the clearance stays', () async {
        know(
          refusal: (403, denied),
          pageList: [
            FakePage(const [Step('Docs', href: 'https://docs.example.com/')]),
          ],
        );
        store
          ..recordSolve(
            'example.com',
            cookies: const [
              StoredCookie(
                name: 'cf_clearance',
                value: 'good',
                domain: '.example.com',
              ),
            ],
            agent: 'Engine/1.0',
            url: 'https://example.com/',
          )
          ..markBrowserOnly('example.com');
        now = now.add(const Duration(minutes: 3));
        for (var i = 0; i < 2; i++) {
          final response = await dio.get<String>(
            'https://api.example.com/a',
            options: any,
          );
          expect(response.data, denied);
        }
        expect(pages.opened, 1, reason: 'the look for its page');
        expect(site.requests, hasLength(2));
        expect(solver.isIneffective('example.com'), isFalse);
        expect(store.isFresh('example.com'), isTrue);

        // One that names its check is no reason either: no page could send it.
        site.refusal = null;
        await dio.get<String>('https://api.example.com/a', options: any);
        expect(pages.opened, 1);
        expect(store.isFresh('example.com'), isTrue);
        expect(
          solver.checks['example.com'],
          isNull,
          reason: 'no row waits for a check that nobody makes',
        );
      });

      test('nor is one that changes something sent from a page again: the site '
          'may have it, though the page said nothing', () async {
        for (final (method, tries) in [('POST', 1), ('GET', 2)]) {
          final posts = <InPageRequest>[];
          FakePage silent() => FakePage(
            const [Step('Example')],
            onFetch: (r) async {
              if (!r.url.endsWith('/a')) throw TimeoutException('gone');
              posts.add(r);
              throw TimeoutException('no answer');
            },
          );
          know(refusal: (403, denied), pageList: [silent(), silent()]);
          store
            ..recordSolve(
              'example.com',
              cookies: const [
                StoredCookie(
                  name: 'cf_clearance',
                  value: 'good',
                  domain: '.example.com',
                ),
              ],
              agent: 'Engine/1.0',
              url: 'https://example.com/',
            )
            ..markBrowserOnly('example.com');
          final response = await dio.request<String>(
            'https://example.com/a',
            data: method == 'POST' ? 'a=1' : null,
            options: any.copyWith(method: method),
          );
          expect(response.data, denied, reason: method);
          expect(posts, hasLength(tries), reason: method);
          expect(
            solver.isIneffective('example.com'),
            method == 'GET',
            reason: method,
          );
        }
      });

      test('one that no page can send isn\'t solved for', () async {
        for (final data in [
          FormData.fromMap({'a': '1'}),
          [0xFF, 0xFE],
        ]) {
          know(refusal: (403, denied), pageList: const []);
          final sent = site.requests.length;
          final response = await dio.post<String>(
            'https://example.com/a',
            data: data,
            options: any,
          );
          expect(response.statusCode, 403);
          expect(pages.opened, 0, reason: '${data.runtimeType}');
          expect(site.requests, hasLength(sent + 1));
        }
      });

      test('but not when it is another answer, or another site\'s', () async {
        for (final (what, refusal, isBrowserOnly) in [
          ('a block page', (403, 'Sorry, you have been blocked'), true),
          ('too much to do', (503, denied), true),
          ('nothing there', (404, denied), true),
          ('any site', (403, denied), false),
        ]) {
          know(
            refusal: refusal,
            isBrowserOnly: isBrowserOnly,
            pageList: [FakePage(_clears(value: 'good'))],
          );
          final response = await dio.get<String>(
            'https://example.com/a',
            options: any,
          );
          expect(response.statusCode, refusal.$1, reason: what);
          expect(pages.opened, 0, reason: what);
        }
      });
    });

    test('a site whose page can\'t send because the network is gone is asked '
        'again as soon as it is back', () async {
      site.refusesClients = true;
      FakePage inPage() => FakePage(
        const [Step('Example')],
        onFetch: (r) async => site.isGone
            ? throw const InPageFetchException('TypeError: Failed to fetch')
            : InPageResponse(
                status: 200,
                url: Uri.parse(r.url),
                headers: const {'content-type': 'text/html'},
                body: 'from the page',
              ),
      );
      build(
        pageList: [
          FakePage(const [Step('Example')]),
          inPage(),
          inPage(),
        ],
      );
      Future<String?> ask() async =>
          (await dio.get<String>('https://example.com/a')).data;
      expect(await ask(), 'from the page');

      site.isGone = true;
      for (var i = 0; i < 2; i++) {
        await expectLater(
          ask(),
          throwsA(
            isA<DioException>().having(
              (e) => e.type,
              'type',
              DioExceptionType.connectionError,
            ),
          ),
        );
      }
      expect(pages.opened, 2, reason: 'no page is waited for meanwhile');

      site.isGone = false;
      expect(await ask(), 'from the page');
      expect(pages.opened, 3);
      expect(
        solver.checks['example.com']!.state,
        isNot(CheckState.ineffective),
      );
    });

    test('an answer from before the network went says nothing of the page: a '
        'site that has only just refused the app is not held for it', () async {
      site.refusesClients = true;
      FakePage inPage() => FakePage(
        const [Step('Example')],
        onFetch: (r) async => site.isGone
            ? throw const InPageFetchException('TypeError: Failed to fetch')
            : InPageResponse(
                status: 200,
                url: Uri.parse(r.url),
                headers: const {'content-type': 'text/html'},
                body: 'from the page',
              ),
      );
      final first = inPage();
      build(
        pageList: [
          FakePage(_clears(value: 'good')),
          first,
          inPage(),
        ],
      );
      // Solved, refused all the same, and gone as its page is asked.
      site.goesAfter = 2;
      Future<Response<String>> ask() => dio.get<String>(
        'https://example.com/a',
        options: Options(validateStatus: (_) => true),
      );
      expect((await ask()).statusCode, 403);
      expect(first.fetched, hasLength(1));
      expect(solver.isIneffective('example.com'), isFalse);

      site
        ..isGone = false
        ..goesAfter = null;
      expect((await ask()).data, 'from the page');
      expect(solver.isIneffective('example.com'), isFalse);
      expect(pages.opened, 3);
    });

    test('a page that takes the solve past its freshness to fail gets its '
        'second try with the same clearance, and no new solve', () async {
      for (final isBack in [true, false]) {
        var now = DateTime(2026, 12, 25);
        store = ClearanceStore(clock: () => now);
        site = _Site()..refusesClients = true;
        store
          ..recordSolve(
            'example.com',
            cookies: const [
              StoredCookie(
                name: 'cf_clearance',
                value: 'good',
                domain: '.example.com',
              ),
            ],
            agent: 'Engine/1.0',
            url: 'https://example.com/',
          )
          ..markBrowserOnly('example.com');
        now = now.add(const Duration(seconds: 65));
        var tries = 0;
        FakePage slow() => FakePage(
          const [Step('Example')],
          onFetch: (r) async {
            if (++tries == 2 && isBack) {
              return InPageResponse(
                status: 200,
                url: Uri.parse(r.url),
                headers: const {'content-type': 'text/html'},
                body: 'from the page',
              );
            }
            now = now.add(const Duration(seconds: 30));
            throw const InPageFetchException('TypeError: Failed to fetch');
          },
        );
        build(pageList: [slow(), slow()]);
        final reply = await dio.get<String>(
          'https://example.com/a',
          options: Options(validateStatus: (_) => true),
        );
        final why = 'back: $isBack';
        expect(reply.statusCode, isBack ? 200 : 403, reason: why);
        expect(solver.isIneffective('example.com'), !isBack, reason: why);
        expect(pages.opened, 2, reason: '$why: its own page alone');
        expect(store.isFresh('example.com'), isTrue, reason: why);
      }
    });

    test(
      'a site even its page can\'t get through is left alone for a while',
      () async {
        site.refusesClients = true;
        final inPage = FakePage(
          const [Step('Example')],
          onFetch: (r) async => InPageResponse(
            status: 403,
            url: Uri.parse(r.url),
            headers: const {'cf-mitigated': 'challenge'},
            body: '<title>Just a moment...</title>',
          ),
        );
        build(
          pageList: [
            FakePage(const [Step('Example')]),
            inPage,
          ],
        );
        final options = Options(validateStatus: (_) => true);
        final first = await dio.get<String>(
          'https://example.com/a',
          options: options,
        );
        expect(first.statusCode, 403);
        expect(pages.opened, 2);
        final again = await dio.get<String>(
          'https://example.com/b',
          options: options,
        );
        expect(again.statusCode, 403);
        expect(pages.opened, 2, reason: 'no new solve, no page');
        expect(inPage.fetched, hasLength(1));
      },
    );

    test('requests that a browser-only site\'s page meets a check with share '
        'one solve, and are answered from the page after all', () async {
      var now = DateTime(2026, 12, 25);
      store = ClearanceStore(clock: () => now);
      site.refusesClients = true;
      var lapsed = false;
      final page = FakePage(
        const [Step('Example')],
        onFetch: (r) async => InPageResponse(
          status: lapsed ? 403 : 200,
          url: Uri.parse(r.url),
          headers: {if (lapsed) 'cf-mitigated': 'challenge'},
          body: 'from the page',
        ),
      );
      build(
        pageList: [
          FakePage(_clears(value: 'good')),
          page,
          FakePage(_clears(value: 'newer')),
        ],
      );
      await dio.get<String>('https://example.com/first');
      expect(store['example.com']!.browserOnly, isTrue);
      now = now.add(const Duration(minutes: 5));
      lapsed = true;
      // The site lets the page through again with the new clearance.
      store.changes.listen((_) {
        if (store['example.com']?.cookies.firstOrNull?.value == 'newer') {
          lapsed = false;
        }
      });
      final answers = await Future.wait([
        dio.get<String>('https://example.com/a'),
        dio.get<String>('https://example.com/b'),
      ]);
      expect(answers.map((a) => a.data), everyElement('from the page'));
      expect(pages.opened, 3, reason: 'one solve, and the page that was open');
      expect(solver.checks['example.com']!.state, CheckState.cleared);
    });

    test('a browser-only site whose check wants a person again says so at '
        'once, and goes on through the page once they verified', () async {
      var now = DateTime(2026, 12, 25);
      store = ClearanceStore(clock: () => now);
      site.refusesClients = true;
      final answers = FakePage(
        const [Step('Example')],
        onFetch: (r) async => InPageResponse(
          status: 200,
          url: Uri.parse(r.url),
          headers: const {'content-type': 'text/html'},
          body: 'from the page',
        ),
      );
      final asked = FakePage(const [Step.check()]);
      build(
        pageList: [
          // The clearance ran out on the site's side: its page shows the check.
          FakePage(const [Step.check()]),
          asked,
          answers,
        ],
      );
      store
        ..recordSolve(
          'example.com',
          cookies: const [
            StoredCookie(
              name: 'cf_clearance',
              value: 'old',
              domain: '.example.com',
            ),
          ],
          agent: 'Engine/1.0',
          url: 'https://example.com/',
        )
        ..markBrowserOnly('example.com');
      now = now.add(const Duration(minutes: 5));
      final options = Options(validateStatus: (_) => true);
      final first = await dio.get<String>(
        'https://example.com/list',
        options: options,
      );
      expect(first.statusCode, 403);
      expect(solver.checks['example.com']!.state, CheckState.needsYou);
      expect(solver.isIneffective('example.com'), isFalse);
      expect(asked.loaded, 'https://example.com/list');

      solver.presenter =
          ({required page, required site, required cleared}) async {
            asked.clearNow();
            await cleared;
            return ChallengeSheetResult.verified;
          };
      final verified = await solver.verify('example.com');
      expect(verified.result, SolveResult.cleared);
      final again = await dio.get<String>(
        'https://example.com/list',
        options: options,
      );
      expect(again.data, 'from the page');
      expect(solver.checks['example.com']!.state, CheckState.cleared);
    });

    test('a retry that fails leaves the challenge readable', () async {
      site.failCleared = true;
      build();
      final response = await dio.get<ResponseBody>(
        'https://example.com/list',
        options: Options(
          responseType: ResponseType.stream,
          validateStatus: (_) => true,
        ),
      );
      expect(response.statusCode, 403);
      final body = await utf8.decodeStream(response.data!.stream);
      expect(body, contains('Just a moment'));
    });

    test(
      'a streamed Cloudflare 403 without cf-mitigated is read and kept',
      () async {
        site.sendMitigated = false;
        build();
        final response = await dio.get<ResponseBody>(
          'https://example.com/list',
          options: Options(responseType: ResponseType.stream),
        );
        final body = await utf8.decodeStream(response.data!.stream);
        expect(body, 'results');

        // A plain 403 of the site's own is passed on, body intact.
        final forbidden = await dio.get<ResponseBody>(
          'https://example.com/forbidden',
          options: Options(
            responseType: ResponseType.stream,
            validateStatus: (_) => true,
          ),
        );
        expect(forbidden.statusCode, 403);
        expect(await utf8.decodeStream(forbidden.data!.stream), 'not yours');
      },
    );

    test('a check that wants a person passes the challenge on', () async {
      build(
        pageList: [
          FakePage(const [Step.check()]),
        ],
      );
      final response = await dio.get<String>(
        'https://example.com/list',
        options: Options(validateStatus: (_) => true),
      );
      expect(response.statusCode, 403);
      expect(store['example.com']!.needsPerson, isTrue);
    });

    test('any request starts a solve, home rows\' too', () async {
      build();
      final response = await dio.get<String>('https://www.example.com/');
      expect(response.data, 'results');
      expect(pages.opened, 1);
    });

    test('a lapsed clearance is learned from and solved again', () async {
      var time = DateTime(2026, 10, 1, 12);
      store = ClearanceStore(clock: () => time);
      store.recordSolve(
        'example.com',
        cookies: const [
          StoredCookie(
            name: 'cf_clearance',
            value: 'lapsed',
            domain: '.example.com',
          ),
        ],
        agent: 'Engine/1.0',
        url: 'https://example.com/',
      );
      time = time.add(const Duration(minutes: 31));
      build();
      final response = await dio.get<String>('https://example.com/list');
      expect(response.data, 'results');
      expect(store['example.com']!.lifetime, const Duration(minutes: 30));
      expect(store['example.com']!.cookies.single.value, 'good');
    });
  });

  group('sendFromPage', () {
    late DateTime now;

    setUp(() {
      now = DateTime(2026, 12, 25);
      store = ClearanceStore(clock: () => now);
    });

    FakePage origin(
      Future<InPageResponse> Function(InPageRequest request) answer,
    ) => FakePage(const [Step('Example')], onFetch: answer);

    /// The site, which lets only the browser through, is cleared now.
    void clear([String value = 'good']) => store
      ..recordSolve(
        'example.com',
        cookies: [
          StoredCookie(
            name: 'cf_clearance',
            value: value,
            domain: '.example.com',
          ),
        ],
        agent: 'Engine/1.0',
        url: 'https://example.com/',
      )
      ..markBrowserOnly('example.com');

    final url = Uri.parse('https://example.com/a');
    const request = InPageRequest('https://example.com/a');

    InPageResponse answered(InPageRequest request) => InPageResponse(
      status: 200,
      url: Uri.parse(request.url),
      headers: const {},
      body: 'from the page',
    );

    InPageResponse refused(InPageRequest request) => InPageResponse(
      status: 403,
      url: Uri.parse(request.url),
      headers: const {'cf-mitigated': 'challenge'},
      body: '',
    );

    test(
      'sends from a page on the origin, without the headers a page may not set',
      () async {
        final page = origin(
          (request) async => InPageResponse(
            status: 200,
            url: Uri.parse(request.url),
            headers: const {'content-type': 'text/html'},
            body: 'hello',
          ),
        );
        clear();
        final solver = _solver(store, PageFactory([page]).call);
        final reply = await solver.sendFromPage(
          Uri.parse('https://example.com/a'),
          const InPageRequest(
            'https://example.com/a',
            headers: {
              'Accept': 'text/html',
              'Cookie': 'a=1',
              'User-Agent': 'X',
              'Referer': 'https://example.com/',
            },
          ),
        );
        expect(reply?.body, 'hello');
        expect(page.loaded, 'https://example.com/');
        expect(page.fetched.single.headers, {'Accept': 'text/html'});
        await solver.dispose();
      },
    );

    test(
      'a site that refuses its own page right after a solve is held, and not '
      'asked again meanwhile',
      () async {
        clear();
        now = now.add(const Duration(seconds: 89));
        final page = origin((request) async => refused(request));
        final solver = _solver(store, PageFactory([page]).call);
        expect(await solver.sendFromPage(url, request), isNull);
        expect(solver.isIneffective('example.com'), isTrue);
        expect(await solver.sendFromPage(url, request), isNull);
        expect(page.fetched, hasLength(1));
        await solver.dispose();
      },
    );

    test(
      'a page that can\'t send it long after a solve, as on another network, '
      'counts as lapsed; right after one its clearance stays for a second try, '
      'as long again as a solve is fresh',
      () async {
        FakePage page() => origin(
          (_) async =>
              throw const InPageFetchException('TypeError: Failed to fetch'),
        );
        clear();
        now = now.add(const Duration(seconds: 91));
        var solver = _solver(store, PageFactory([page()]).call);
        expect(await solver.sendFromPage(url, request), isNull);
        expect(solver.isIneffective('example.com'), isFalse);
        expect(store['example.com']!.hasClearance, isFalse);
        await solver.dispose();

        for (final (later, held) in [
          (const Duration(seconds: 89), true),
          (const Duration(seconds: 90), false),
        ]) {
          clear();
          now = now.add(const Duration(seconds: 89));
          solver = _solver(store, PageFactory([page(), page()]).call);
          expect(solver.isJustSolved('example.com'), isTrue);
          expect(await solver.sendFromPage(url, request), isNull);
          expect(store['example.com']!.hasClearance, isTrue);
          now = now.add(later);
          expect(solver.isJustSolved('example.com'), held, reason: '$later');
          solver.heardFrom('example.com');
          expect(await solver.sendFromPage(url, request), isNull);
          expect(solver.isIneffective('example.com'), held, reason: '$later');
          expect(store['example.com']!.hasClearance, held, reason: '$later');
          await solver.dispose();
        }
      },
    );

    test('one that the site sends to its www. address, off it or to https is '
        'asked there', () async {
      for (final (from, to) in [
        ('https://example.com', 'https://www.example.com'),
        ('https://www.example.com', 'https://example.com'),
        ('http://example.com', 'https://example.com'),
      ]) {
        clear();
        final page = FakePage([
          Step('Example', href: '$to/home'),
        ], onFetch: (request) async => answered(request));
        final pages = PageFactory([page]);
        final solver = _solver(store, pages.call);
        for (final path in ['a?b=1', 'c']) {
          final reply = await solver.sendFromPage(
            Uri.parse('$from/$path'),
            InPageRequest('$from/$path'),
          );
          expect(reply?.body, 'from the page', reason: from);
        }
        expect(
          [for (final request in page.fetched) request.url],
          ['$to/a?b=1', '$to/c'],
        );
        expect(pages.opened, 1);
        await solver.dispose();
      }
    });

    test('a request that leads where no page may follow says nothing of the '
        'site: it is neither held nor counted as lapsed', () async {
      for (final age in const [Duration.zero, Duration(minutes: 5)]) {
        clear();
        now = now.add(age);
        final page = origin(
          (request) async => request.url.endsWith('/a')
              ? throw const InPageFetchException('TypeError: Failed to fetch')
              : answered(request),
        );
        final solver = _solver(store, PageFactory([page, page]).call);
        for (var i = 0; i < 3; i++) {
          expect(await solver.sendFromPage(url, request), isNull);
          solver.heardFrom('example.com');
        }
        expect(solver.isIneffective('example.com'), isFalse, reason: '$age');
        expect(store['example.com']!.hasClearance, isTrue, reason: '$age');
        final other = Uri.parse('https://example.com/b');
        final reply = await solver.sendFromPage(other, InPageRequest('$other'));
        expect(reply?.body, 'from the page', reason: '$age');
        await solver.dispose();
      }
    });

    test(
      'one of its hosts that has no page says nothing of the others',
      () async {
        clear();
        final pages = PageFactory([
          FakePage(const [Step('Docs', href: 'https://docs.example.com/')]),
          origin((request) async => answered(request)),
          FakePage(const [Step('Docs', href: 'https://docs.example.com/')]),
        ]);
        final solver = _solver(store, pages.call);
        final api = Uri.parse('https://api.example.com/a');
        for (var i = 0; i < 2; i++) {
          expect(await solver.sendFromPage(api, InPageRequest('$api')), isNull);
        }
        expect(pages.opened, 1);
        expect(solver.hasNoPage(api), isTrue);
        expect(solver.isIneffective('example.com'), isFalse);
        expect(solver.awaitsAnswer('example.com'), isFalse);
        expect(
          (await solver.sendFromPage(url, request))?.body,
          'from the page',
        );

        now = now.add(solver.ineffectiveHold);
        expect(solver.hasNoPage(api), isFalse);
        await solver.dispose();
      },
    );

    test('one that is sent to another address, as by a network that wants a '
        'sign-in first, holds the site only once it answered and that happens '
        'again', () async {
      clear();
      final pages = PageFactory([
        for (var i = 0; i < 2; i++)
          FakePage(const [Step('Sign in', href: 'http://portal.test/')]),
      ]);
      final solver = _solver(store, pages.call);
      expect(await solver.sendFromPage(url, request), isNull);
      expect(solver.isIneffective('example.com'), isFalse);
      solver.heardFrom('example.com');
      expect(await solver.sendFromPage(url, request), isNull);
      expect(solver.isIneffective('example.com'), isTrue);
      expect(pages.opened, 2);
      await solver.dispose();
    });

    test('one that nothing came to may have lost the network: no page is asked '
        'until the site answers from outside', () async {
      for (final isBack in [true, false]) {
        clear();
        var fails = true;
        FakePage page() => origin(
          (request) async => fails
              ? throw const InPageFetchException('TypeError: Failed to fetch')
              : answered(request),
        );
        final pages = PageFactory([page(), page()]);
        final solver = _solver(store, pages.call);
        expect(await solver.sendFromPage(url, request), isNull);
        expect(solver.isIneffective('example.com'), isFalse);
        expect(store.isFresh('example.com'), isTrue);
        // It would be waited for, and nothing comes.
        expect(await solver.sendFromPage(url, request), isNull);
        expect(pages.opened, 1);

        fails = !isBack;
        solver.heardFrom('example.com');
        final reply = await solver.sendFromPage(url, request);
        expect(reply?.body, isBack ? 'from the page' : null);
        expect(solver.isIneffective('example.com'), !isBack);
        expect(pages.opened, 2);
        await solver.dispose();
      }
    });

    test(
      'an answer counts after the page failed alone, for the same solve, and '
      'until the page got something through',
      () async {
        clear();
        var fails = false;
        FakePage page() => origin(
          (request) async => fails
              ? throw const InPageFetchException('TypeError: Failed to fetch')
              : answered(request),
        );
        final pages = PageFactory([for (var i = 0; i < 4; i++) page()]);
        final solver = _solver(store, pages.call)..heardFrom('example.com');
        fails = true;
        expect(await solver.sendFromPage(url, request), isNull);
        expect(solver.isIneffective('example.com'), isFalse, reason: 'before');
        solver.heardFrom('example.com');
        fails = false;
        expect(await solver.sendFromPage(url, request), isNotNull);
        solver.heardFrom('example.com');
        fails = true;
        expect(await solver.sendFromPage(url, request), isNull);
        expect(solver.isIneffective('example.com'), isFalse, reason: 'sent');

        solver.heardFrom('example.com');
        now = now.add(const Duration(seconds: 30));
        clear('newer');
        expect(await solver.sendFromPage(url, request), isNull);
        expect(solver.isIneffective('example.com'), isFalse);
        await solver.dispose();
      },
    );

    test('a page that never comes says nothing of the site', () async {
      clear();
      final page = FakePage(const [Step.blank()]);
      final solver = _solver(store, PageFactory([page]).call);
      expect(await solver.sendFromPage(url, request), isNull);
      expect(solver.isIneffective('example.com'), isFalse);
      expect(store.isFresh('example.com'), isTrue);
      await solver.dispose();
    });

    test(
      'a check that the page shows right after a solve is waited out',
      () async {
        clear();
        final page = FakePage(const [
          Step.check(),
          Step.check(),
          Step('Example'),
        ], onFetch: (request) async => answered(request));
        final solver = _solver(store, PageFactory([page]).call);
        final reply = await solver.sendFromPage(url, request);
        expect(reply?.body, 'from the page');
        await solver.dispose();
      },
    );

    test('one that stays there right after a solve holds the site', () async {
      clear();
      final page = FakePage(const [Step.check()]);
      final solver = _solver(store, PageFactory([page]).call);
      expect(await solver.sendFromPage(url, request), isNull);
      expect(solver.isIneffective('example.com'), isTrue);
      expect(store.isFresh('example.com'), isTrue);
      await solver.dispose();
    });

    test('a check that the page shows later says that the clearance has '
        'lapsed: it is dropped at once, and the site is not held', () async {
      // The site has shown before that its clearances hold for 45 minutes.
      clear();
      now = now.add(const Duration(minutes: 45));
      store.recordCheck('example.com', 'https://example.com/');
      clear();
      now = now.add(const Duration(seconds: 91));
      final page = FakePage(const [Step.check()]);
      final solver = _solver(
        store,
        PageFactory([page]).call,
        giveUpAfter: const Duration(minutes: 1),
      );
      expect(
        await solver
            .sendFromPage(url, request)
            .timeout(const Duration(seconds: 5)),
        isNull,
      );
      expect(page.disposed, isTrue);
      expect(solver.isIneffective('example.com'), isFalse);
      final entry = store['example.com']!;
      expect(entry.hasClearance, isFalse);
      expect(entry.browserOnly, isTrue);
      expect(entry.lifetime, const Duration(minutes: 45));
      expect(entry.checkUrl, 'https://example.com/');
      await solver.dispose();
    });

    test('so does a request that a page kept open sends later', () async {
      clear();
      var lapsed = false;
      final page = origin(
        (request) async => lapsed ? refused(request) : answered(request),
      );
      final solver = _solver(store, PageFactory([page]).call);
      expect(await solver.sendFromPage(url, request), isNotNull);
      now = now.add(const Duration(minutes: 5));
      lapsed = true;
      expect(await solver.sendFromPage(url, request), isNull);
      expect(solver.isIneffective('example.com'), isFalse);
      expect(store['example.com']!.hasClearance, isFalse);
      await solver.dispose();
    });

    test(
      'a page that could not send a request is not used for the next one',
      () async {
        clear();
        final broken = origin(
          (_) async => throw const InPageFetchException('the renderer ended'),
        );
        final pages = PageFactory([
          broken,
          origin((request) async => answered(request)),
        ]);
        final solver = _solver(store, pages.call);
        now = now.add(const Duration(minutes: 5));
        expect(await solver.sendFromPage(url, request), isNull);
        expect(broken.disposed, isTrue);
        clear('newer');
        expect(await solver.sendFromPage(url, request), isNotNull);
        expect(pages.opened, 2);
        await solver.dispose();
      },
    );

    test('a request refused while another earned a new clearance is sent once '
        'more, and the new one stays', () async {
      clear();
      now = now.add(const Duration(minutes: 5));
      final page = origin((request) async {
        final old = store['example.com']!.cookies.single.value == 'good';
        if (old) {
          now = now.add(const Duration(seconds: 5));
          clear('newer');
        }
        return old ? refused(request) : answered(request);
      });
      final solver = _solver(store, PageFactory([page]).call);
      expect((await solver.sendFromPage(url, request))?.body, 'from the page');
      expect(page.fetched, hasLength(2));
      expect(solver.isIneffective('example.com'), isFalse);
      expect(store['example.com']!.cookies.single.value, 'newer');
      await solver.dispose();
    });

    test('a request that waits for a page opened before the solve gets one of '
        'its own', () async {
      clear();
      now = now.add(const Duration(minutes: 5));
      final pages = PageFactory([
        FakePage(const [Step.check()]),
        origin((request) async => answered(request)),
      ])..gate = Completer<void>();
      final solver = _solver(
        store,
        pages.call,
        callLimit: const Duration(seconds: 5),
      );
      final before = solver.sendFromPage(url, request);
      await pumpEventQueue();
      expect(pages.opened, 1);
      clear('newer');
      final after = solver.sendFromPage(url, request);
      await pumpEventQueue();
      expect(pages.opened, 1, reason: 'it waits for the page on its way');
      pages.gate!.complete();
      expect((await after)?.body, 'from the page');
      expect((await before)?.body, 'from the page');
      expect(pages.opened, 2);
      expect(solver.isIneffective('example.com'), isFalse);
      expect(store['example.com']!.cookies.single.value, 'newer');
      await solver.dispose();
    });

    test('a site without a clearance is asked nothing, and no page opens for '
        'it', () async {
      clear();
      now = now.add(const Duration(minutes: 5));
      store.recordCheck('example.com', 'https://example.com/');
      final pages = PageFactory([origin((request) async => answered(request))]);
      final solver = _solver(store, pages.call);
      expect(await solver.sendFromPage(url, request), isNull);
      expect(pages.opened, 0);
      expect(solver.isIneffective('example.com'), isFalse);
      // A captcha of a film's asks for a person, and the clearance holds, though
      // longer than expected.
      clear();
      now = now.add(const Duration(hours: 2));
      expect(store.isFresh('example.com'), isFalse);
      store.markNeedsPerson('example.com', 'https://example.com/');
      expect(await solver.sendFromPage(url, request), isNotNull);
      await solver.dispose();
    });
  });
}

/// A site whose answers are 1 MB each: a JPEG at `/poster.jpg`, an HTML page
/// anywhere else.
class _Large implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final image = options.uri.path.endsWith('.jpg');
    return ResponseBody.fromBytes(
      Uint8List.fromList(List.filled(1024 * 1024, 0x61)),
      200,
      headers: {
        'content-type': [image ? 'image/jpeg' : 'text/html; charset=utf-8'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

/// [bytes], telling [onRead] each index anything reads.
class _Counted extends ListBase<int> {
  _Counted(this.bytes, this.onRead);

  final List<int> bytes;
  final void Function(int index) onRead;

  @override
  int get length => bytes.length;

  @override
  set length(int value) => throw UnsupportedError('fixed');

  @override
  int operator [](int index) {
    onRead(index);
    return bytes[index];
  }

  @override
  void operator []=(int index, int value) => bytes[index] = value;
}

/// A site behind Cloudflare: a challenge unless the request carries
/// `cf_clearance=good` and the engine's agent.
/// Anubis in front of a site: a 200 check page until the request carries the
/// clearance the fake browser earns (`cf_clearance=good`).
class _AnubisSite implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final cookie = options.headers['Cookie']?.toString() ?? '';
    if (cookie.contains('cf_clearance=good')) {
      return ResponseBody.fromString('results', 200);
    }
    return ResponseBody.fromString(
      '<!doctype html><html><head><title>Making sure you&#39;re not a bot!'
      '</title><link rel="stylesheet" href="/.within.website/x/xess/xess.min.css">',
      200,
      headers: {
        'content-type': ['text/html; charset=utf-8'],
        'server': ['nginx'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

class _Site implements HttpClientAdapter {
  final List<RequestOptions> requests = [];
  bool sendMitigated = true;
  bool refusesClients = false;

  /// The network is gone.
  bool isGone = false;

  /// After how many answers the network goes, if it does.
  int? goesAfter;

  /// What it refuses with, in place of a check: a status and a page.
  (int, String)? refusal;
  bool needsAgent = true;

  /// A request with the clearance fails on the way, with no response.
  bool failCleared = false;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    if (isGone) {
      throw DioException.connectionError(requestOptions: options, reason: '');
    }
    isGone = requests.length == goesAfter;
    if (options.uri.path == '/forbidden') {
      return ResponseBody.fromString(
        'not yours',
        403,
        headers: {
          'server': ['cloudflare'],
        },
      );
    }
    final cookie = options.headers['Cookie']?.toString() ?? '';
    final agent = options.headers['User-Agent']?.toString() ?? '';
    final cleared =
        cookie.contains('cf_clearance=good') &&
        (!needsAgent || agent == 'Engine/1.0') &&
        !refusesClients;
    if (cleared && failCleared) {
      throw DioException.connectionError(
        requestOptions: options,
        reason: 'reset',
      );
    }
    if (cleared) return ResponseBody.fromString('results', 200);
    if (refusal case (final status, final page)) {
      return ResponseBody.fromString(
        page,
        status,
        headers: {
          'server': ['cloudflare'],
        },
      );
    }
    return ResponseBody.fromString(
      '<html><title>Just a moment...</title><script>window._cf_chl_opt={}</script></html>',
      403,
      headers: {
        'server': ['cloudflare'],
        if (sendMitigated) 'cf-mitigated': ['challenge'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

/// Where a link leads: each request is answered as [answer] says, and kept.
class _Links implements HttpClientAdapter {
  _Links(this.answer);

  final ResponseBody Function(RequestOptions options) answer;
  final List<RequestOptions> requests = [];

  /// The first kilobyte of a film.
  static ResponseBody film() => ResponseBody.fromString(
    'film',
    206,
    headers: {
      'content-type': ['video/mp4'],
      'content-range': ['bytes 0-1023/9000000'],
    },
  );

  /// An answer that sends a request on to [address].
  static ResponseBody sendsTo(String address) => ResponseBody.fromString(
    '',
    302,
    headers: {
      'location': [address],
    },
  );

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    return answer(options);
  }

  @override
  void close({bool force = false}) {}
}

/// `www.old.com` moved to `www.new.org`: a request to it comes back from the
/// new domain through [codes] (one 301 by default), the way Dio reports
/// redirects it followed. `www.new.org` is behind Cloudflare, as [_Site] is;
/// every other host answers. With [newDown], the new domain doesn't answer
/// and the old one serves; with [newTlsFails], its TLS handshake fails. With
/// [newerMove], `www.new.org` itself moved on to `www.newer.org`.
class _Moved implements HttpClientAdapter {
  _Moved({this.codes = const [301]});

  final List<int> codes;
  bool newDown = false;
  bool newTlsFails = false;
  bool newerMove = false;

  /// `www.new.org` sends visitors back to `www.old.com`: the site moved back.
  bool movedBack = false;

  /// `www.new.org` answers without a bot check.
  bool newOpen = false;

  /// `www.newer.org` is behind Cloudflare too.
  bool newerChecks = false;
  final List<Uri> requests = [];

  /// The `Cookie` header of each request, in order, and its `Authorization`.
  final List<String> cookies = [];
  final List<String?> signedIn = [];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    var uri = options.uri;
    requests.add(uri);
    final cookie = options.headers['Cookie']?.toString() ?? '';
    cookies.add(cookie);
    signedIn.add(
      options.headers.entries
          .where((header) => header.key.toLowerCase() == 'authorization')
          .firstOrNull
          ?.value
          ?.toString(),
    );
    final redirects = <RedirectRecord>[];
    if (uri.host == 'www.old.com' && !newDown && !newTlsFails && !movedBack) {
      uri = uri.replace(host: 'www.new.org');
      redirects.addAll([
        for (final code in codes) RedirectRecord(code, 'GET', uri),
      ]);
    }
    if (uri.host == 'www.new.org' && newDown) {
      throw DioException.connectionError(
        requestOptions: options,
        reason: 'gone',
      );
    }
    if (uri.host == 'www.new.org' && newTlsFails) {
      throw const HandshakeException('CERTIFICATE_VERIFY_FAILED');
    }
    if (uri.host == 'www.new.org' && newerMove) {
      uri = uri.replace(host: 'www.newer.org');
      redirects.add(RedirectRecord(301, 'GET', uri));
    }
    if (uri.host == 'www.new.org' && movedBack) {
      uri = uri.replace(host: 'www.old.com');
      redirects.add(RedirectRecord(301, 'GET', uri));
    }
    final checked =
        uri.host == 'www.new.org' && !newOpen ||
        uri.host == 'www.newer.org' && newerChecks;
    // As dart:io follows redirects: a cookie doesn't go on to another origin.
    final carried = uri.host == options.uri.host ? cookie : '';
    final body = !checked || carried.contains('cf_clearance=good')
        ? ResponseBody.fromString('results from ${uri.host}', 200)
        : ResponseBody.fromString(
            '<html><title>Just a moment...</title><script>window._cf_chl_opt={}</script></html>',
            403,
            headers: {
              'server': ['cloudflare'],
              'cf-mitigated': ['challenge'],
            },
          );
    return body..redirects = redirects;
  }

  @override
  void close({bool force = false}) {}
}

/// `www.site.org`, behind Cloudflare, over http too: there it sends a request
/// on to https, or with [sendsOn] false checks it on the spot, unless it is
/// [open].
class _HttpToo implements HttpClientAdapter {
  _HttpToo({this.sendsOn = true, this.open = false});

  final bool sendsOn;
  final bool open;

  /// The address and the `Cookie` header of each request, in order.
  final List<(String, String)> requests = [];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    var uri = options.uri;
    var cookie = options.headers['Cookie']?.toString() ?? '';
    requests.add(('$uri', cookie));
    final redirects = <RedirectRecord>[];
    if (sendsOn && uri.isScheme('http')) {
      uri = uri.replace(scheme: 'https');
      redirects.add(RedirectRecord(301, 'GET', uri));
      // As dart:io follows it: no cookie goes on to another scheme.
      cookie = '';
    }
    final body = open || cookie.contains('cf_clearance=good')
        ? ResponseBody.fromString('results over ${uri.scheme}', 200)
        : ResponseBody.fromString(
            '<html><title>Just a moment...</title></html>',
            403,
            headers: {
              'server': ['cloudflare'],
              'cf-mitigated': ['challenge'],
            },
          );
    return body..redirects = redirects;
  }

  @override
  void close({bool force = false}) {}
}

/// Answers everything as a Cloudflare challenge would, from loopback.
class _LoopbackChallenge implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<List<int>>? requestStream,
    Future<void>? cancelFuture,
  ) async => ResponseBody.fromString(
    '<html><title>Just a moment...</title></html>',
    403,
    headers: {
      'cf-mitigated': ['challenge'],
      'server': ['cloudflare'],
      Headers.contentTypeHeader: ['text/html'],
    },
  );

  @override
  void close({bool force = false}) {}
}
