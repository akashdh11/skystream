import 'dart:convert';
import 'dart:io';

import 'package:challenge_browser/challenge_browser.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_net/sky_net.dart';
import 'package:sky_test/sky_test.dart';
import 'package:skystream/common/net/app_clearance_hook.dart';
import 'package:skystream/common/net/net_providers.dart';
import 'package:skystream/core/network/clearance/clearance.dart';
import 'package:skystream/core/network/clearance/clearance_interceptor.dart';
import 'package:skystream/core/network/clearance/clearance_solver.dart';
import 'package:skystream/core/network/clearance/clearance_store.dart';
import 'package:skystream/core/network/clearance/site_keys.dart';

import '../../core/network/clearance/fakes.dart';

/// The Public Suffix List, which the clearance code reads site names with.
final _keys = SiteKeys.parse(
  File('assets/clearance/public_suffix_list.dat').readAsStringSync(),
);

// `.test` is reserved (RFC 6761): no real site is named in these tests.
const _site = 'example.test';
const _host = 'w1.example.test';

const _agent = 'Agent';
const _clearance = StoredCookie(
  name: 'cf_clearance',
  value: 'v1',
  domain: '.example.test',
  secure: true,
);

/// The page Cloudflare answers a request that carries no clearance with.
const _checkPage =
    '<html><title>Just a moment...</title>'
    '<script>window._cf_chl_opt={}</script></html>';

/// A request waits no longer than this for anything these tests start, so a
/// request that waits for itself fails the test instead of hanging it.
const _limit = Duration(seconds: 10);

/// The page of a site that let the request through.
ScriptedAnswer _page(String text) => ScriptedAnswer.bytes(
  utf8.encode(text),
  headers: {
    'content-type': ['text/html; charset=utf-8'],
  },
);

/// Cloudflare's answer to a request that carries no clearance.
ScriptedAnswer _check() => ScriptedAnswer.bytes(
  utf8.encode(_checkPage),
  status: 403,
  headers: {
    'content-type': ['text/html; charset=utf-8'],
    'server': ['cloudflare'],
    'cf-mitigated': ['challenge'],
  },
);

/// The check, then the site with a fresh clearance.
List<Step> _clears() => [
  const Step.check(),
  const Step.check(),
  const Step('Example', clearance: 'good'),
];

/// The error [request] ends in.
Future<DioException> _failureOf(Future<Response<dynamic>> request) async {
  try {
    await request.timeout(_limit);
  } on DioException catch (e) {
    return e;
  }
  fail('the request was expected to fail');
}

void main() {
  late ClearanceStore store;
  late ScriptedAdapter scripted;

  setUp(() {
    store = ClearanceStore();
    scripted = ScriptedAdapter();
    // Every test sets Clearance up for itself, so none depends on the order
    // they run in or on what an earlier one left.
    Clearance.instance.debugUse(
      store: store,
      siteKeys: _keys,
      solver: ClearanceSolver(store: store, siteKeys: _keys),
    );
  });

  /// A client over [scripted] with the gate on the app hook, as the app's
  /// client has it. [coalescing] puts `CoalescingInterceptor` ahead of it.
  Dio clientWithGate({bool coalescing = false}) {
    final dio = Dio()..httpClientAdapter = scripted;
    if (coalescing) {
      dio.interceptors.add(CoalescingInterceptor(dio: dio));
    }
    dio.interceptors.add(
      ClearanceGate(hook: const AppClearanceHook(), dio: dio),
    );
    return dio;
  }

  /// Makes Clearance use a solver that opens [pages] to solve checks.
  ClearanceSolver solverOver(PageFactory pages) {
    final solver = ClearanceSolver(
      store: store,
      siteKeys: _keys,
      openPage: pages.call,
      parallel: 3,
      pollEvery: const Duration(milliseconds: 2),
      needsPersonAfter: const Duration(milliseconds: 150),
      workAfter: const Duration(milliseconds: 600),
      giveUpAfter: const Duration(milliseconds: 400),
      idlePages: const Duration(milliseconds: 300),
      callLimit: const Duration(milliseconds: 100),
    );
    addTearDown(solver.dispose);
    Clearance.instance.debugUse(store: store, siteKeys: _keys, solver: solver);
    return solver;
  }

  /// The site's own page, which the solver opens to send a request from it. It
  /// answers every request with [body].
  FakePage origin(String body) => FakePage(
    const [Step('Example')],
    cookieDomain: '.example.test',
    onFetch: (request) async => InPageResponse(
      status: 200,
      url: Uri.parse(request.url),
      headers: const {'content-type': 'text/html; charset=utf-8'},
      body: body,
    ),
  );

  group('AppClearanceHook', () {
    test('ready is the init of Clearance', () {
      expect(const AppClearanceHook().ready(), same(Clearance.instance.init()));
    });

    test('interceptorFor gives the interceptor Clearance makes for the '
        'client', () {
      final dio = Dio();

      final interceptor = const AppClearanceHook().interceptorFor(dio);

      expect(
        interceptor,
        isA<ClearanceInterceptor>()
            .having((i) => i.dio, 'dio', same(dio))
            .having((i) => i.store, 'store', same(store)),
      );
    });

    test('the app hook applies a solved site clearance', () async {
      store.recordSolve(
        _site,
        cookies: [_clearance],
        agent: _agent,
        url: 'https://$_host/',
      );
      scripted.enqueue(_page('results'));
      final dio = clientWithGate();

      await dio.get<dynamic>('https://$_host/x');

      expect(scripted.calls.single.headers['Cookie'], 'cf_clearance=v1');
      expect(scripted.calls.single.headers['User-Agent'], _agent);
    });
  });

  group('clearanceHookProvider', () {
    test('gives the app hook, and keeps it when nobody listens', () async {
      final c = ProviderContainer();
      addTearDown(c.dispose);

      expect(c.read(clearanceHookProvider), isA<AppClearanceHook>());

      c.listen(clearanceHookProvider, (_, _) {}).close();
      await c.pump();
      expect(c.read(clearanceHookProvider.exists), isTrue);
    });
  });

  group('a bot check behind the gate', () {
    test('is solved, and the request sent again keeps its extra: behind '
        'coalescing it is not coalesced into itself', () async {
      final pages = PageFactory([
        FakePage(_clears(), cookieDomain: '.example.test'),
      ]);
      solverOver(pages);
      scripted
        ..enqueue(_check())
        ..enqueue(_page('results'));
      final dio = clientWithGate(coalescing: true);

      // A repeat that lost SkyNetExtra.internal would join the shared call it
      // belongs to, and wait for it.
      final response = await dio
          .get<String>(
            'https://$_host/search?q=a',
            options: Options(extra: {'probe': 7}),
          )
          .timeout(_limit);

      expect(response.data, 'results');
      expect(scripted.calls, hasLength(2));
      final repeat = scripted.calls.last;
      expect(repeat.headers['Cookie'], contains('cf_clearance=good'));
      for (final call in scripted.calls) {
        expect(call.extra, containsPair('probe', 7));
        expect(call.extra, containsPair(SkyNetExtra.internal, true));
      }
      expect(repeat.extra, containsPair(ClearanceExtra.retried, true));
      expect(pages.pages.single.loaded, 'https://$_host/search?q=a');
    });

    group('that stays unsolved', () {
      setUp(() {
        // The solver holds the site as one it cannot clear: no page opens.
        Clearance.instance.solver.markIneffective(_site);
        scripted.enqueue(_check());
      });

      test('comes back as a response on a client without coalescing', () async {
        final response = await clientWithGate()
            .get<dynamic>('https://$_host/x')
            .timeout(_limit);

        expect(response.statusCode, 403);
        expect(response.data, _checkPage);
      });

      test('reaches a caller with the default validateStatus as a bad '
          'response behind coalescing', () async {
        final failure = await _failureOf(
          clientWithGate(coalescing: true).get<dynamic>('https://$_host/x'),
        );

        expect(failure.type, DioExceptionType.badResponse);
        expect(failure.response?.statusCode, 403);
        expect(failure.response?.data, _checkPage);
      });

      test('reaches a caller that accepts the status as a response behind '
          'coalescing', () async {
        final response = await clientWithGate(coalescing: true)
            .get<dynamic>(
              'https://$_host/x',
              options: Options(validateStatus: (_) => true),
            )
            .timeout(_limit);

        expect(response.statusCode, 403);
        expect(response.data, _checkPage);
      });

      test('reaches a request kept out of coalescing as a response', () async {
        final response = await clientWithGate(coalescing: true)
            .get<dynamic>(
              'https://$_host/x',
              options: Options(extra: {SkyNetExtra.noCoalesce: true}),
            )
            .timeout(_limit);

        expect(response.statusCode, 403);
        expect(response.data, _checkPage);
      });
    });
  });

  group('a site that moved', () {
    test('a request sent back to its old address keeps its extra: behind '
        'coalescing it is not coalesced into itself', () async {
      // `www.old.test` moved to `www.new.test`, which has stopped answering:
      // the request goes back to the address the extension asked for.
      store.recordMove('www.old.test', Uri.parse('https://www.new.test'));
      scripted
        ..enqueue(ScriptedAnswer.error(DioExceptionType.connectionError))
        ..enqueue(_page('results'));
      final dio = clientWithGate(coalescing: true);

      final response = await dio
          .get<String>(
            'https://www.old.test/search?q=a',
            options: Options(extra: {'probe': 7}),
          )
          .timeout(_limit);

      expect(response.data, 'results');
      expect(scripted.calls.map((call) => call.uri.host), [
        'www.new.test',
        'www.old.test',
      ]);
      for (final call in scripted.calls) {
        expect(call.extra, containsPair('probe', 7));
        expect(call.extra, containsPair(SkyNetExtra.internal, true));
      }
      expect(store.movedTo('www.old.test'), isNull, reason: 'the move is gone');
    });
  });

  // The one network call that coalesced requests share is a request of
  // ResponseType.bytes, and CoalescingInterceptor fails every request that
  // shares it if the answer carries anything but bytes. These pin what the
  // clearance interceptor's replacement answers carry, so that the gate has
  // no need to convert them.
  group('bytes for coalescing', () {
    final bytes = Options(responseType: ResponseType.bytes);

    test('the answer of a check that stays unsolved carries bytes', () async {
      Clearance.instance.solver.markIneffective(_site);
      scripted.enqueue(_check());

      final response = await clientWithGate()
          .get<List<int>>('https://$_host/x', options: bytes)
          .timeout(_limit);

      expect(response.statusCode, 403);
      expect(response.data, isA<List<int>>());
      expect(utf8.decode(response.data!), _checkPage);
    });

    test('the answer sent from a page carries bytes', () async {
      final pages = PageFactory([origin('in-page results')]);
      solverOver(pages);
      store
        ..recordSolve(
          _site,
          cookies: [_clearance],
          agent: _agent,
          url: 'https://$_host/',
        )
        ..markBrowserOnly(_site);

      final response = await clientWithGate()
          .get<List<int>>('https://$_host/x', options: bytes)
          .timeout(_limit);

      expect(scripted.calls, isEmpty, reason: 'it went through the page');
      expect(response.statusCode, 200);
      expect(response.data, isA<List<int>>());
      expect(utf8.decode(response.data!), 'in-page results');
    });

    test('behind coalescing, a page that sent the request answers every '
        'waiter', () async {
      final pages = PageFactory([origin('in-page results')]);
      solverOver(pages);
      store
        ..recordSolve(
          _site,
          cookies: [_clearance],
          agent: _agent,
          url: 'https://$_host/',
        )
        ..markBrowserOnly(_site);
      final dio = clientWithGate(coalescing: true);

      final answers = await Future.wait([
        dio.get<String>('https://$_host/x'),
        dio.get<String>('https://$_host/x'),
      ]).timeout(_limit);

      expect(scripted.calls, isEmpty);
      expect(answers.map((r) => r.data), [
        'in-page results',
        'in-page results',
      ]);
      expect(answers.map((r) => r.extra[SkyNetExtra.coalesced]), [
        null,
        true,
      ], reason: 'the second request shared the first one\'s call');
    });
  });
}
