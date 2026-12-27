// The app's CloudStream web port (plan 2F-7, Ruling 2F-8): AppCloudStreamWeb
// over v2's `Clearance.instance`, the one store and solver every extension
// kind shares.
//
// v2 was the oracle: its engine's web answers (`CloudStreamWeb`, in
// lib/core/cloudstream/cloudstream_web.dart), its broker's `solve` and
// `sendFromPage`, its `resolvePage`, and its engine host's moves and
// browser-only bookkeeping. AppCloudStreamWeb imported none of them (v2
// files that new code might not import, which went with v2's engine in plan
// 2I), so the cases of v2's tests (`clearance_broker_test.dart`,
// `page_resolver_test.dart`) are its cases here.
//
// `Clearance.instance` is the process's: the group that needs it before it is
// set up runs first, and each later test sets it up afresh. Every line the
// port logs, in any test, is checked after the test for a secret or a full
// address.
import 'dart:async';
import 'dart:io';
import 'dart:ui' show Locale;

import 'package:challenge_browser/challenge_browser.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show ExtensionSystem;
import 'package:sky_data/sky_data.dart' show ExtensionRepository;
import 'package:skystream/common/extensions/app_cloudstream_web.dart';
import 'package:skystream/core/network/clearance/clearance.dart';
import 'package:skystream/core/network/clearance/clearance_solver.dart';
import 'package:skystream/core/network/clearance/clearance_store.dart';
import 'package:skystream/core/network/clearance/site_keys.dart';
import 'package:skystream/core/network/clearance/widget_tap.dart'
    show WidgetBox;

/// The Public Suffix List, which the clearance reads site names with.
final _keys = SiteKeys.parse(
  File('assets/clearance/public_suffix_list.dat').readAsStringSync(),
);

/// The agent a solve earned its cookies under.
const _agent = 'ClearedAgent/1.0';

/// What the plugin that met a check is filed under.
const _source = 'cs3:a1b2c3d4e5/A/A';

/// Every line any port logged.
final _logs = <String>[];

/// The lines of [_logs] logged as warnings.
final _warnings = <String>[];

/// An address with more than its host: a path, query or fragment that
/// `redactAndCut` did not cut to `/…`.
final _fullAddress = RegExp(
  r'[a-z][a-z0-9+.\-]*://[^\s/?#]+[/?#](?!…)',
  caseSensitive: false,
);

/// A port speaking [locale] (English), with [rows] as the store's CloudStream
/// rows, whose clearance is set up once [ready] completes.
AppCloudStreamWeb _web({
  Locale locale = const Locale('en'),
  Stream<Locale>? localeChanges,
  List<ExtensionRepository> rows = const [],
  Future<void>? ready,
}) => AppCloudStreamWeb(
  locale: () => locale,
  localeChanges: localeChanges ?? const Stream.empty(),
  repositoryRows: () async => rows,
  clearanceReady: () => ready ?? Future.value(),
  log: (line, {bool warning = false}) {
    _logs.add(line);
    if (warning) _warnings.add(line);
  },
);

/// A `webRequest` event of [op] on [url], with [fields].
Map<String, dynamic> _request(
  String op,
  String url, [
  Map<String, dynamic> fields = const {},
]) => {'event': 'webRequest', 'rid': 1, 'op': op, 'url': url, ...fields};

void main() {
  tearDown(() {
    for (final line in _logs) {
      expect(line, isNot(contains('SECRET')), reason: line);
      expect(line, isNot(matches(_fullAddress)), reason: line);
    }
    _logs.clear();
    _warnings.clear();
  });

  group('before the clearance is ready', () {
    test('nothing is solved, sent or resolved, the snapshot is empty, the '
        'bookkeeping waits, and a site is its host without www.', () async {
      expect(
        Clearance.instance.isReady,
        isFalse,
        reason: 'this group runs before the rest set the clearance up',
      );
      final web = _web();
      Future<Map<String, Object?>> ask(String op) => web.answer(
        _request(op, 'https://www.site.test/x'),
        personWaiting: true,
        checkSource: _source,
        onRequest: (_, _) async => true,
      );
      expect(await ask('solve'), isEmpty);
      expect(await ask('fetch'), isEmpty);
      expect(await ask('resolve'), isEmpty);
      expect(web.clearances(), {
        'sites': <Object?>[],
        'moves': <String, String>{},
      });
      web
        ..siteMoved('https://a.test/x', 'https://b.test/x')
        ..siteMoveDropped('https://a.test/x')
        ..siteBrowserOnly('https://a.test/x');
      expect(web.siteOf('https://WWW.Site.test/x'), 'site.test');
      expect(web.siteOf('https://a.b.site.test/x'), 'a.b.site.test');
    });

    test('its changes wait for the clearance: once it is set up they fire, '
        'for what it loaded, then for each change', () async {
      expect(Clearance.instance.isReady, isFalse);
      final ready = Completer<void>();
      final web = _web(ready: ready.future);
      var fired = 0;
      final changes = web.clearancesChanged.listen((_) => fired++);
      addTearDown(changes.cancel);
      await pumpEventQueue();
      expect(fired, 0);
      final store = ClearanceStore();
      final solver = _Solver(store: store, siteKeys: _keys);
      addTearDown(solver.dispose);
      Clearance.instance.debugUse(
        store: store,
        siteKeys: _keys,
        solver: solver,
      );
      ready.complete();
      await pumpEventQueue();
      expect(fired, 1, reason: 'what it loaded');
      store.markNeedsPerson('site.test', 'https://site.test/');
      await pumpEventQueue();
      expect(fired, 2);
    });
  });

  group('once it is ready', () {
    late ClearanceStore store;
    late _Solver solver;
    late _Pages pages;
    late AppCloudStreamWeb web;

    /// Sets the clearance up with [opened] as the pages its solver opens, in
    /// turn, and [parallel] pages at once.
    void use(List<_Page> opened, {int parallel = 3, ClearanceStore? with_}) {
      store = with_ ?? ClearanceStore();
      pages = _Pages(opened);
      solver = _Solver(
        store: store,
        siteKeys: _keys,
        openPage: pages.call,
        parallel: parallel,
      );
      Clearance.instance.debugUse(
        store: store,
        siteKeys: _keys,
        solver: solver,
      );
    }

    /// Gives [site] a clearance of [cookies], by name and value, for every
    /// path of the site and its subdomains.
    void clear(
      String site, [
      Map<String, String> cookies = const {'cf_clearance': 'ok'},
    ]) => store.recordSolve(
      site,
      cookies: [
        for (final MapEntry(:key, :value) in cookies.entries)
          StoredCookie(name: key, value: value, domain: '.$site'),
      ],
      agent: _agent,
      url: 'https://$site/',
    );

    Future<Map<String, Object?>> solve(
      String url, {
      Map<String, String>? failed,
      bool personWaiting = false,
      bool Function()? stillWaiting,
    }) => web.answer(
      _request('solve', url, {'failed': ?failed}),
      personWaiting: personWaiting,
      stillWaiting: stillWaiting,
      checkSource: _source,
    );

    setUp(() {
      use(const []);
      web = _web();
    });

    tearDown(() => Clearance.instance.solver.dispose());

    group('solve, as v2 answered it', () {
      test('a fresh clearance goes back as it is, opening no page', () async {
        var now = DateTime(2026, 10, 10, 12);
        use(const [], with_: ClearanceStore(clock: () => now));
        clear('example.com');
        now = now.add(const Duration(minutes: 2));
        expect(await solve('https://www.example.com/a'), {
          'cookies': {'cf_clearance': 'ok'},
          'userAgent': _agent,
          'earned': false,
        });
        expect(solver.solves, isEmpty);
      });

      test(
        'an uncleared site is filed under its plugin and solved, the '
        'person asked when one waits; the clearance goes back as earned',
        () async {
          expect(
            await solve('https://www.example.com/a', personWaiting: true),
            {
              'cookies': {'cf_clearance': 'solved'},
              'userAgent': _agent,
              'earned': true,
            },
          );
          expect(solver.solves, [
            (url: Uri.parse('https://www.example.com/a'), personWaiting: true),
          ]);
          expect(Clearance.instance.checks['example.com']!.sources, {_source});
          expect(store['example.com']!.checkUrl, 'https://www.example.com/a');
        },
      );

      // Its address can hold a person's key, and the store is a file in clear.
      test('a check is solved at the address of its request, and filed without '
          'the query for a page load, else at the root of its host', () async {
        const page = 'https://api.example.com:8443/of-one-person/list';
        const own = '$page?for=x';
        const root = 'https://api.example.com:8443/';
        for (final outcome in [SolveResult.cleared, SolveResult.needsPerson]) {
          for (final (isPage, filedAs, filed) in [
            (false, root, root),
            (true, own, page),
          ]) {
            use(const []);
            solver.outcome = outcome;
            await web.answer(
              _request('solve', own, {if (!isPage) 'isPage': false}),
              personWaiting: false,
              checkSource: _source,
            );
            expect(solver.solves.single.url, Uri.parse(own));
            expect('${solver.filedAs}', filedAs);
            expect(store['example.com']!.checkUrl, filed);
          }
        }
      });

      // Plan 4A, Ruling 4A-R7.
      test('the solver is given what says whether the engine still '
          'waits', () async {
        bool waits() => true;
        await solve(
          'https://www.example.com/a',
          personWaiting: true,
          stillWaiting: waits,
        );
        expect(solver.stillWaiting, same(waits));
      });

      test('a site whose check wants a person, with nobody waiting, is filed '
          'under its plugin and answers no clearance', () async {
        solver.outcome = SolveResult.needsPerson;
        expect(await solve('https://www.example.com/a'), isEmpty);
        expect(solver.solves, [
          (url: Uri.parse('https://www.example.com/a'), personWaiting: false),
        ]);
        expect(Clearance.instance.checks['example.com']!.sources, {_source});
      });

      test('a refused clearance it holds has lapsed, however fresh: solved '
          'again, its lifetime learned', () async {
        var now = DateTime(2026, 10, 10, 12);
        use(const [], with_: ClearanceStore(clock: () => now));
        clear('example.com');
        now = now.add(const Duration(minutes: 16));
        expect(
          await solve(
            'https://www.example.com/a',
            failed: {'cf_clearance': 'ok'},
          ),
          {
            'cookies': {'cf_clearance': 'solved'},
            'userAgent': _agent,
            'earned': true,
          },
        );
        expect(solver.solves, hasLength(1));
        expect(store['example.com']!.lifetime, const Duration(minutes: 15));
      });

      test('a refused clearance it no longer holds leaves the fresh one it '
          'holds to go back', () async {
        var now = DateTime(2026, 10, 10, 12);
        use(const [], with_: ClearanceStore(clock: () => now));
        clear('example.com');
        now = now.add(const Duration(minutes: 2));
        expect(
          await solve(
            'https://www.example.com/a',
            failed: {'cf_clearance': 'older'},
          ),
          {
            'cookies': {'cf_clearance': 'ok'},
            'userAgent': _agent,
            'earned': false,
          },
        );
        expect(solver.solves, isEmpty);
      });

      test("a refused clearance solved moments ago didn't lapse: it goes back "
          'as earned, opening no page', () async {
        clear('example.com');
        expect(
          await solve(
            'https://www.example.com/a',
            failed: {'cf_clearance': 'ok'},
          ),
          {
            'cookies': {'cf_clearance': 'ok'},
            'userAgent': _agent,
            'earned': true,
          },
        );
        expect(solver.solves, isEmpty);
        expect(store['example.com']!.lifetime, isNull);
      });

      test('two requests naming the same refused clearance at once both get '
          'the new one, as earned, its lifetime learned once', () async {
        var now = DateTime(2026, 10, 10, 12);
        use(const [], with_: ClearanceStore(clock: () => now));
        clear('example.com');
        now = now.add(const Duration(minutes: 16));
        final answers = await Future.wait([
          solve('https://www.example.com/a', failed: {'cf_clearance': 'ok'}),
          solve('https://www.example.com/a', failed: {'cf_clearance': 'ok'}),
        ]);
        for (final answer in answers) {
          expect(answer['cookies'], {'cf_clearance': 'solved'});
          expect(answer['earned'], isTrue);
        }
        expect(store['example.com']!.lifetime, const Duration(minutes: 15));
      });

      test('a refused clearance is the one held only when every cookie it '
          'names matches', () async {
        var now = DateTime(2026, 10, 10, 12);
        use(const [], with_: ClearanceStore(clock: () => now));
        clear('example.com', {'cf_clearance': 'ok', '__cf_bm': 'a'});
        now = now.add(const Duration(minutes: 2));
        final other = await solve(
          'https://www.example.com/a',
          failed: {'cf_clearance': 'ok', '__cf_bm': 'b'},
        );
        expect(solver.solves, isEmpty);
        expect(other['earned'], isFalse);
        final named = await solve(
          'https://www.example.com/a',
          failed: {'cf_clearance': 'ok'},
        );
        expect(solver.solves, hasLength(1));
        expect(named['earned'], isTrue);
      });

      test(
        'reached through a move the app knows, its check says where from',
        () async {
          store.recordMove('old.test', Uri.parse('https://new.test'));
          await solve('https://www.new.test/a');
          expect(Clearance.instance.checks['new.test']!.movedFrom, 'old.test');
        },
      );
    });

    group('fetch', () {
      test("goes out from a page on the request's site, with its method, its "
          "body and the headers a page may set: the browser's own cookies, "
          'clearance among them, and agent go in place of the rest; the '
          "page's answer comes back, and the site is not marked browser-only, "
          'which the engine says itself', () async {
        final page = _Page(
          onFetch: (request) async => InPageResponse(
            status: 200,
            url: Uri.parse(request.url),
            headers: const {'content-type': 'text/html'},
            body: 'the list',
          ),
        );
        use([page]);
        clear('site.test');
        web = _web();
        final answer = await web.answer(
          _request('fetch', 'https://www.site.test/list?page=2', {
            'method': 'POST',
            'headers': {
              'Referer': 'https://site.test/',
              'Cookie': 'cf_clearance=old',
              'User-Agent': 'Engine/9',
              'X-Requested-With': 'XMLHttpRequest',
            },
            'body': 'q=1',
          }),
          personWaiting: false,
          checkSource: _source,
        );
        expect(page.loaded, 'https://www.site.test/');
        final sent = page.fetched.single;
        expect(sent.url, 'https://www.site.test/list?page=2');
        expect(sent.method, 'POST');
        expect(sent.headers, {'X-Requested-With': 'XMLHttpRequest'});
        expect(sent.body, 'q=1');
        expect(answer, {
          'status': 200,
          'url': 'https://www.site.test/list?page=2',
          'headers': {'content-type': 'text/html'},
          'body': 'the list',
        });
        expect(store['site.test']!.browserOnly, isFalse);
      });

      test('a check met from its page with an older clearance answers '
          'nothing, and the solve that the engine asks for next earns a new '
          'one, though the engine names none that failed', () async {
        var now = DateTime(2026, 10, 10, 12);
        final page = _Page(
          onFetch: (request) async => InPageResponse(
            status: 403,
            url: Uri.parse(request.url),
            headers: const {'cf-mitigated': 'challenge'},
            body: '',
          ),
        );
        use([page], with_: ClearanceStore(clock: () => now));
        clear('example.com');
        store.markBrowserOnly('example.com');
        now = now.add(const Duration(minutes: 5));
        expect(
          await web.answer(
            _request('fetch', 'https://example.com/list', {'method': 'GET'}),
            personWaiting: false,
            checkSource: _source,
          ),
          isEmpty,
        );
        expect(await solve('https://example.com/list'), {
          'cookies': {'cf_clearance': 'solved'},
          'userAgent': _agent,
          'earned': true,
        });
        expect(solver.solves, hasLength(1));
      });

      test('a solve is no answer to what comes after it: a page that can\'t '
          'send right then holds nothing', () async {
        use([_Page()]);
        web = _web();
        expect((await solve('https://site.test/list'))['earned'], isTrue);
        expect(solver.solves, hasLength(1));
        expect(
          await web.answer(
            _request('fetch', 'https://site.test/list', {'method': 'GET'}),
            personWaiting: false,
            checkSource: _source,
          ),
          isEmpty,
        );
        expect(solver.isIneffective('site.test'), isFalse);
      });

      test(
        "a page that can't send it answers nothing, and holds the site only "
        'when that has just answered the engine: the network may be gone',
        () async {
          use([_Page(), _Page()]);
          clear('site.test');
          web = _web();
          Future<Map<String, Object?>> fetch() => web.answer(
            _request('fetch', 'https://site.test/list', {'method': 'GET'}),
            personWaiting: false,
            checkSource: _source,
          );
          expect(await fetch(), isEmpty);
          expect(solver.isIneffective('site.test'), isFalse);
          // The site refused the engine, which asks for its clearance.
          expect((await solve('https://site.test/list'))['earned'], isTrue);
          expect(await fetch(), isEmpty);
          expect(solver.isIneffective('site.test'), isTrue);
        },
      );
    });

    group('resolve, as v2 resolved a page', () {
      Future<Map<String, Object?>> resolve(
        String url, {
        Map<String, String> headers = const {},
        String? script,
        int? timeoutMs = 5000,
        Future<bool> Function()? onOpened,
        Future<bool> Function(String url, String? method)? onRequest,
        Future<void> Function(String result)? onScript,
      }) => web.answer(
        _request('resolve', url, {
          'headers': headers,
          'script': ?script,
          'timeoutMs': ?timeoutMs,
        }),
        personWaiting: false,
        checkSource: _source,
        onOpened: onOpened,
        onRequest: onRequest ?? (_, _) async => false,
        onScript: onScript,
      );

      CapturedRequest captured(String url, [String? method = 'GET']) =>
          CapturedRequest(Uri.parse(url), method: method);

      test('loads the page with its headers, and hands its requests over in '
          'order until one is the answer; the page goes back', () async {
        final page = _Page();
        use([page]);
        final seen = <(String, String?)>[];
        final resolving = resolve(
          'https://host.example/embed/1',
          headers: const {
            'Referer': 'https://site.example/',
            'User-Agent': 'Engine/9',
            'Cookie': 'a=1',
          },
          onRequest: (url, method) async {
            seen.add((url, method));
            return url.endsWith('.m3u8');
          },
        );
        await pumpEventQueue();
        expect(page.capturing, isTrue);
        expect(page.loaded, 'https://host.example/embed/1');
        // The browser sends its own agent and cookies.
        expect(page.loadedHeaders, {'Referer': 'https://site.example/'});
        page
          ..emit(captured('https://host.example/player.js'))
          ..emit(captured('https://cdn.example/master.m3u8', null))
          ..emit(captured('https://cdn.example/seg-1.ts'));
        expect(await resolving, isEmpty);
        expect(seen, [
          ('https://host.example/player.js', 'GET'),
          ('https://cdn.example/master.m3u8', null),
        ]);
        expect(page.disposed, isTrue);
        expect(pages.open, 0);
      });

      test('a page that never makes the request it waits for closes at the '
          'deadline', () async {
        final page = _Page();
        use([page]);
        final watch = Stopwatch()..start();
        expect(await resolve('https://host.example/', timeoutMs: 150), isEmpty);
        expect(watch.elapsedMilliseconds, greaterThanOrEqualTo(140));
        expect(page.disposed, isTrue);
        expect(pages.open, 0);
      });

      test('the script runs after a request, one run at a time, and its '
          'results are handed over', () async {
        final run = Completer<String>();
        final page = _Page(onEvaluate: (_) => run.future);
        use([page]);
        final results = <String>[];
        final resolving = resolve(
          'https://host.example/',
          script: 'document.title',
          onRequest: (url, _) async => Uri.parse(url).path == '/done',
          onScript: (result) async => results.add(result),
        );
        await pumpEventQueue();
        page
          ..emit(captured('https://host.example/a.js'))
          ..emit(captured('https://host.example/b.js'));
        await pumpEventQueue();
        expect(page.evaluated, ['document.title']);
        run.complete('"Player"');
        await pumpEventQueue();
        expect(results, ['"Player"']);
        page.emit(captured('https://host.example/done'));
        await resolving;
        expect(page.evaluated, hasLength(2));
      });

      test('a renderer that ends ends it', () async {
        final page = _Page();
        use([page]);
        final resolving = resolve('https://host.example/');
        await pumpEventQueue();
        page.emit(const RendererGone(crashed: true));
        await resolving;
        expect(page.disposed, isTrue);
      });

      test('whoever asked going away ends it', () async {
        final page = _Page();
        use([page]);
        final resolving = resolve(
          'https://host.example/',
          onRequest: (_, _) async => throw StateError('the engine stopped'),
        );
        await pumpEventQueue();
        page.emit(captured('https://host.example/a.js'));
        await resolving;
        expect(page.disposed, isTrue);
      });

      test('it waits for room in the page budget, and its time begins once '
          'its page is there', () async {
        use([_Page(), _Page()], parallel: 1);
        final held = await solver.borrowPage();
        var opened = 0;
        final resolving = resolve(
          'https://host.example/',
          timeoutMs: 100,
          onOpened: () async {
            opened++;
            return true;
          },
          onRequest: (url, _) async => url.endsWith('.m3u8'),
        );
        await Future<void>.delayed(const Duration(milliseconds: 150));
        expect(opened, 0, reason: 'no room yet');
        final watch = Stopwatch()..start();
        await held.dispose();
        await resolving;
        expect(opened, 1);
        expect(pages.pages[1].loaded, 'https://host.example/');
        expect(watch.elapsedMilliseconds, greaterThanOrEqualTo(90));
        expect(pages.open, 0);
      });

      test('a page that nobody waits for once it is there goes straight '
          'back, as does one whose engine has stopped', () async {
        for (final onOpened in [
          () async => false,
          () async => throw StateError('the engine stopped'),
        ]) {
          final page = _Page();
          use([page]);
          await resolve('https://host.example/', onOpened: onOpened);
          expect(page.loaded, isNull);
          expect(page.disposed, isTrue);
          expect(pages.open, 0);
        }
      });

      test('a page given back leaves its room', () async {
        use([_Page(), _Page()], parallel: 1);
        final held = await solver.borrowPage();
        final resolving = resolve(
          'https://host.example/',
          onOpened: () async => false,
        );
        await held.dispose();
        await resolving;
        expect(pages.opened, 2);
        expect(pages.pages[1].loaded, isNull);
        expect(pages.open, 0);
        expect(solver.openPages, 0);
      });

      test('with no way to hand the engine its requests, no page is '
          'borrowed', () async {
        use([_Page()]);
        expect(
          await web.answer(
            _request('resolve', 'https://host.example/', {'timeoutMs': 5000}),
            personWaiting: false,
            checkSource: _source,
          ),
          isEmpty,
        );
        expect(pages.opened, 0);
      });
    });

    group('cookies for https alone', () {
      void clearSecure() => store.recordSolve(
        'example.com',
        cookies: const [
          StoredCookie(
            name: 'cf_clearance',
            value: 'ok',
            domain: '.example.com',
            secure: true,
          ),
          StoredCookie(name: 'seen', value: '1', domain: '.example.com'),
        ],
        agent: _agent,
        url: 'https://example.com/',
      );

      test('are told apart to the engine, which sends its own requests', () {
        clearSecure();
        expect(web.clearances()['sites'], [
          {
            'site': 'example.com',
            'cookies': {'cf_clearance': 'ok', 'seen': '1'},
            'secure': ['cf_clearance'],
            'userAgent': _agent,
          },
        ]);
      });

      test('go back for an http address too, which the engine asks again over '
          'https; once they have lapsed they are solved there', () async {
        var now = DateTime(2026, 10, 10, 12);
        use(const [], with_: ClearanceStore(clock: () => now));
        clearSecure();
        now = now.add(const Duration(minutes: 2));
        for (final scheme in ['https', 'http']) {
          expect(await solve('$scheme://www.example.com/a'), {
            'cookies': {'cf_clearance': 'ok', 'seen': '1'},
            'secure': ['cf_clearance'],
            'userAgent': _agent,
            'earned': false,
          }, reason: scheme);
        }
        expect(solver.solves, isEmpty);
        now = now.add(const Duration(hours: 1));
        expect(await solve('http://www.example.com/a'), {
          'cookies': {'cf_clearance': 'solved'},
          'userAgent': _agent,
          'earned': true,
        });
        expect(solver.solves, [
          (url: Uri.parse('https://www.example.com/a'), personWaiting: false),
        ]);
      });
    });

    group('the clearances and the bookkeeping', () {
      test('the snapshot is every site holding a clearance, browser-only '
          'ones marked, and every move, by host, to its origin', () {
        clear('example.com');
        store
          ..recordCheck('other.com', 'https://other.com/')
          ..markBrowserOnly('example.com')
          ..recordMove('old.test', Uri.parse('https://new.test:8443'));
        expect(web.clearances(), {
          'sites': [
            {
              'site': 'example.com',
              'cookies': {'cf_clearance': 'ok'},
              'userAgent': _agent,
              'browserOnly': true,
            },
          ],
          'moves': {'old.test': 'https://new.test:8443'},
        });
      });

      test('a move is kept by host, to the new origin; a move back to its '
          "own site forgets it, and an address with no scheme is no move; a "
          'dropped move is forgotten', () {
        web.siteMoved(
          'https://www.old.test/movie/1?q=2',
          'https://new.test:8443/movie/1?q=2',
        );
        expect(store.moves, {
          'www.old.test': Uri.parse('https://new.test:8443'),
        });
        web.siteMoved(
          'https://www.old.test/movie/1',
          'https://old.test/movie/1',
        );
        expect(store.moves, isEmpty);
        web.siteMoved('https://a.test/x', 'b.test/x');
        expect(store.moves, isEmpty);
        web.siteMoved('https://a.test/x', 'https://b.test/x');
        web.siteMoveDropped('https://a.test/y');
        expect(store.moves, isEmpty);
      });

      test("a site that lets only the browser through is marked, by its "
          'registrable domain', () {
        clear('example.com');
        web.siteBrowserOnly('https://cdn.example.com/x');
        expect(store['example.com']!.browserOnly, isTrue);
      });

      test('a site is its registrable domain', () {
        expect(web.siteOf('https://a.b.example.co.uk/x'), 'example.co.uk');
        expect(web.siteOf('https://www.example.com/'), 'example.com');
        expect(web.siteOf('http://127.0.0.1:8123/api'), '127.0.0.1');
      });

      test('its changes are the store\'s', () async {
        var fired = 0;
        final changes = web.clearancesChanged.listen((_) => fired++);
        addTearDown(changes.cancel);
        await pumpEventQueue();
        clear('example.com');
        await pumpEventQueue();
        expect(fired, 1);
        web.siteBrowserOnly('https://example.com/');
        await pumpEventQueue();
        expect(fired, 2);
      });
    });

    test('the language is the locale\'s tag, and follows it', () async {
      final locales = StreamController<Locale>.broadcast();
      addTearDown(locales.close);
      final speaking = _web(
        locale: const Locale('pt', 'BR'),
        localeChanges: locales.stream,
      );
      expect(speaking.language, 'pt-BR');
      final told = <String>[];
      final changes = speaking.languageChanges.listen(told.add);
      addTearDown(changes.cancel);
      locales
        ..add(const Locale('hi'))
        ..add(const Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hant'));
      await pumpEventQueue();
      expect(told, ['hi', 'zh-Hant']);
    });

    test('the repositories are the active CloudStream rows in use, each its '
        'address and name, the address when it has no name', () async {
      ExtensionRepository row(
        String url, {
        String? name,
        String state = ExtensionRepository.activeState,
        bool enabled = true,
        ExtensionSystem system = ExtensionSystem.cloudstream,
      }) => ExtensionRepository(
        system: system,
        url: url,
        kind: ExtensionRepository.repositoryKind,
        state: state,
        name: name,
        enabled: enabled,
        addedAt: DateTime.utc(2026, 11, 1),
      );
      final listing = _web(
        rows: [
          row('https://one.test/repo.json', name: 'One'),
          row('https://two.test/repo.json'),
          row(
            'https://gone.test/repo.json',
            name: 'Gone',
            state: ExtensionRepository.removedState,
          ),
          row('https://off.test/repo.json', name: 'Off', enabled: false),
          row(
            'https://js.test/repo.json',
            name: 'JS',
            system: ExtensionSystem.skystream,
          ),
        ],
      );
      expect(await listing.repositories(), [
        {'url': 'https://one.test/repo.json', 'name': 'One'},
        {
          'url': 'https://two.test/repo.json',
          'name': 'https://two.test/repo.json',
        },
      ]);
    });

    test(
      'nothing it logs carries a cookie or a full address: a page it '
      'could not borrow, or a resolve that failed, names the site alone',
      () async {
        final failing = _Page(failsToLoad: true);
        use([failing]);
        final opening = _Pages([]);
        Future<Map<String, Object?>> resolve(String url) => web.answer(
          _request('resolve', url, {
            'headers': {'Cookie': 'cf_clearance=SECRET-cookie'},
            'timeoutMs': 5000,
          }),
          personWaiting: false,
          checkSource: _source,
          onRequest: (_, _) async => false,
        );
        expect(
          await resolve('https://cdn.host.example/SECRET-path?SECRET-query'),
          isEmpty,
        );
        expect(failing.disposed, isTrue);
        solver = _Solver(store: store, siteKeys: _keys, openPage: opening.call);
        Clearance.instance.debugUse(
          store: store,
          siteKeys: _keys,
          solver: solver,
        );
        expect(
          await resolve('https://cdn.host.example/SECRET-path?SECRET-query'),
          isEmpty,
        );
        expect(_logs, hasLength(2));
        for (final line in _logs) {
          expect(line, contains('host.example'));
        }
        expect(
          _warnings,
          isEmpty,
          reason:
              "at the log's lowest level: v2 logged them at debug "
              '(page_resolver.dart:37, :91)',
        );
      },
    );
  });
}

/// The clearance's solver: its pages are the test's, and each solve is
/// recorded and, unless [outcome] says otherwise, clears the site as a
/// browser would, with a cookie under the agent.
final class _Solver extends ClearanceSolver {
  _Solver({
    required super.store,
    required super.siteKeys,
    super.openPage,
    super.parallel,
  }) : super(
         pollEvery: const Duration(milliseconds: 2),
         giveUpAfter: const Duration(milliseconds: 500),
         callLimit: const Duration(milliseconds: 200),
       );

  final solves = <({Uri url, bool personWaiting})>[];

  /// Where the last solve was told to file its check.
  Uri? filedAs;

  /// What the last solve was given to ask whether the person still waits.
  bool Function()? stillWaiting;

  /// How each solve ends.
  SolveResult outcome = SolveResult.cleared;

  @override
  Future<SolveOutcome> solve(
    Uri url, {
    Uri? filedAs,
    bool personWaiting = false,
    bool Function()? stillWaiting,
  }) async {
    solves.add((url: url, personWaiting: personWaiting));
    this.filedAs = filedAs;
    this.stillWaiting = stillWaiting;
    if (outcome != SolveResult.cleared) return SolveOutcome(outcome);
    final site = siteKeys.siteOf(url.host);
    store.recordSolve(
      site,
      cookies: [
        StoredCookie(name: 'cf_clearance', value: 'solved', domain: '.$site'),
      ],
      agent: _agent,
      url: '${filedAs ?? url}',
    );
    return const SolveOutcome(SolveResult.cleared);
  }
}

/// Opens [pages] in turn, counting how many are open.
final class _Pages {
  _Pages(this.pages);

  final List<_Page> pages;
  int opened = 0;
  int open = 0;

  Future<CheckPage> call() async {
    if (pages.isEmpty) throw StateError('no page for SECRET-nobody');
    final page = pages[opened.clamp(0, pages.length - 1)];
    opened++;
    open++;
    page.onDispose = () => open--;
    return page;
  }
}

/// A page on whatever it loaded, which answers in-page requests with
/// [onFetch] and scripts with [onEvaluate], and plays the requests the test
/// [emit]s.
final class _Page implements CheckPage {
  _Page({this.onFetch, this.onEvaluate, this.failsToLoad = false});

  final Future<InPageResponse> Function(InPageRequest request)? onFetch;
  final Future<String> Function(String script)? onEvaluate;

  /// Its load fails, quoting the address.
  final bool failsToLoad;

  void Function()? onDispose;
  String? loaded;
  Map<String, String>? loadedHeaders;
  bool capturing = false;
  bool disposed = false;
  final fetched = <InPageRequest>[];
  final evaluated = <String>[];
  final _events = StreamController<BrowserEvent>.broadcast();

  /// Plays [event] as the page's own.
  void emit(BrowserEvent event) => _events.add(event);

  @override
  Future<void> load(
    String url, {
    Map<String, String> headers = const {},
  }) async {
    if (failsToLoad) throw StateError('could not load $url SECRET-reason');
    loaded = url;
    loadedHeaders = headers;
  }

  @override
  Future<PageGlance?> glance() async => PageGlance(
    title: 'Site',
    href: loaded ?? 'about:blank',
    ready: 'complete',
    cloudflare: false,
  );

  @override
  Future<List<StoredCookie>> cookies(String url) async => const [];

  @override
  Future<void> deleteCookies(String url, {String? name}) async {}

  @override
  Future<String> userAgent() async => _agent;

  @override
  Future<InPageResponse> fetch(InPageRequest request) async {
    fetched.add(request);
    final answer = onFetch;
    if (answer == null) throw StateError('no in-page fetch');
    return answer(request);
  }

  @override
  Stream<BrowserEvent> get events => _events.stream;

  @override
  Future<void> setCapture(bool enabled) async => capturing = enabled;

  @override
  Future<String> evaluate(String script) async {
    evaluated.add(script);
    final answer = onEvaluate;
    return answer == null ? 'null' : answer(script);
  }

  @override
  Future<void> tap(double x, double y) async {}

  @override
  Future<WidgetBox?> widgetBox() async => null;

  @override
  ChallengeBrowser? get browser => null;

  @override
  Future<void> dispose() async {
    if (disposed) return;
    disposed = true;
    onDispose?.call();
  }
}
