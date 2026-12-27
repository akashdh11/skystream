// A Nuvio run's answers through a real worker (plan 2E-5, Ruling 2E-41): a
// `nuvio` slot on a real worker isolate with the host QuickJS library, which
// tool/check.sh points LIBQUICKJSC_TEST_PATH at, running 2E-4's polyfill,
// with `MainBridge` attaching the real `NuvioBridgeSlot` over fake ports. Each
// synthetic scraper reads what the slot answered as v2's scrapers read it:
// its `fetch`, its `XMLHttpRequest` and its `Cloudflare.solve`, through the
// worker's plumbing and the polyfill. Every scraper is a synthetic one, in a
// Dart string, and every host is synthetic.
@Timeout(Duration(seconds: 120))
library;

import 'dart:convert';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:clock/clock.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_data/sky_data.dart';
import 'package:sky_extensions/sky_extensions.dart';

/// What the port answers a request for a host it never reached.
const _connectionError = 'DioException [connection error]: SocketException';

void main() {
  late _Rig rig;

  setUp(() => rig = _Rig());
  tearDown(() async => rig.close());

  test('a redirected fetch reads ok, the status and its text, the address it '
      'ended at, redirected, a header and the body', () async {
    rig.http
      ..answer(
        'https://site.test/go',
        status: 302,
        headers: {
          'location': ['/final'],
          'set-cookie': ['a=1; Path=/'],
        },
      )
      ..answer(
        'https://site.test/final',
        headers: {
          'Content-Type': ['text/plain'],
        },
        body: 'héllo',
      );
    final name = await rig.run(r'''
      function getStreams() {
        return fetch('https://site.test/go', {
          headers: { 'Accept-Encoding': 'gzip, br' }
        }).then(function (r) {
          return r.text().then(function (text) {
            return [r.ok, r.status, r.statusText, r.url, r.redirected,
                r.headers.get('content-type'), text].join('|');
          });
        });
      }
    ''');
    expect(name, 'true|200|OK|https://site.test/final|true|text/plain|héllo');
    final [go, landed] = rig.http.sent;
    expect('${go.url}', 'https://site.test/go');
    expect(
      go.headers.keys.map((name) => name.toLowerCase()),
      isNot(contains('accept-encoding')),
    );
    expect(landed.headers['Cookie'], 'a=1');
  });

  test("redirect: 'manual' reads the 3xx itself, with its location", () async {
    rig.http.answer(
      'https://site.test/go',
      status: 302,
      headers: {
        'location': ['/final'],
      },
    );
    final name = await rig.run(r'''
      function getStreams() {
        return fetch('https://site.test/go', { redirect: 'manual' })
            .then(function (r) {
          return [r.ok, r.status, r.statusText, r.redirected, r.url,
              r.headers.get('location')].join('|');
        });
      }
    ''');
    expect(name, 'false|302|Found|false|https://site.test/go|/final');
    expect(rig.http.sent, hasLength(1));
  });

  test('a dead host resolves as v2 failed it: not ok, status 0, and the '
      "port's label as the status text", () async {
    final name = await rig.run(r'''
      function getStreams() {
        return fetch('https://dead.test/').then(function (r) {
          return [r.ok, r.status, r.statusText].join('|');
        });
      }
    ''');
    expect(name, 'false|0|ExtensionHttpException: $_connectionError');
    // Sent once more after 300 ms, as v2 sent a request whose socket failed.
    expect(rig.http.sent, hasLength(2));
  });

  test('an XMLHttpRequest reads a page, and calls onerror for a dead '
      'host', () async {
    rig.http.answer(
      'https://site.test/page',
      headers: {
        'content-type': ['text/plain'],
      },
      body: 'héllo',
    );
    final name = await rig.run(r'''
      function xhr(url) {
        return new Promise(function (resolve) {
          var x = new XMLHttpRequest();
          x.onload = function () {
            resolve(['onload', x.readyState, x.status,
                x.getResponseHeader('Content-Type'), x.responseText].join(':'));
          };
          x.onerror = function () { resolve('onerror:' + x.status); };
          x.open('GET', url);
          x.send();
        });
      }
      function getStreams() {
        return xhr('https://site.test/page').then(function (ok) {
          return xhr('https://dead.test/').then(function (dead) {
            return ok + '|' + dead;
          });
        });
      }
    ''');
    expect(name, 'onload:4:200:text/plain:héllo|onerror:0');
  });

  test('Cloudflare.solve rejects, with an Error, for a host that never '
      "refused the run, and resolves the clearance's headers after a "
      '403', () async {
    rig.http.answer('https://deny.test/x', status: 403, body: 'denied');
    final name = await rig.run(r'''
      function solve(url) {
        return Cloudflare.solve(url).then(
          function (h) { return 'solved:' + h.Cookie + ':' + h['User-Agent']; },
          function (e) {
            return 'rejected:' + (e instanceof Error) + ':' + e.message;
          });
      }
      function getStreams() {
        return solve('https://deny.test/').then(function (before) {
          return fetch('https://deny.test/x').then(function (r) {
            return solve('https://deny.test/').then(function (after) {
              return [before, r.status, r.statusText, after].join('|');
            });
          });
        });
      }
    ''');
    expect(
      name,
      'rejected:true:Cloudflare check not cleared|403|Forbidden|'
      'solved:cf_clearance=c:Cleared/1.0',
    );
    expect(rig.clearance.solved, [Uri.parse('https://deny.test/')]);
  });
}

// -- A pool on real workers ---------------------------------------------------

/// The scraper of every run here: an id as 2C gives one.
const _scraper = ExtensionId(ExtensionSystem.nuvio, '0123456789ab/worker');

final class _Rig {
  _Rig()
    : scheduler = LaneScheduler(
        limits: const LaneLimits(js: 4, cloudstream: 1, http: 4),
      ) {
    pool = JsPool(
      scheduler: scheduler,
      limits: const RuntimeLimits(
        jsConcurrency: 1,
        cs3Concurrency: 1,
        jsHeapStartMb: 64,
        jsHeapSafeMaxMb: 256,
        botCheckPages: 1,
        imageMemoryCacheMb: 32,
      ),
      bridge: MainBridge(
        http: http,
        clearance: clearance,
        data: ExtensionDataStore(_db),
      ),
      failures: ExtensionFailureStore(_db),
      reportError: (worker, error, stack) => reports.add(worker),
      clock: const Clock(),
      spawnWorker: _spawn,
    );
  }

  final _db = AppDatabase.memory();
  final LaneScheduler scheduler;
  late final JsPool pool;
  final http = _Http();
  final clearance = _Clearance();
  final reports = <String>[];

  Future<Isolate> _spawn(
    SendPort events, {
    required SendPort onExit,
    required SendPort onError,
    required String debugName,
  }) => Isolate.spawn(
    jsWorkerMain,
    events,
    onExit: onExit,
    onError: onError,
    errorsAreFatal: true,
    debugName: debugName,
  );

  /// One run of the scraper [code], as a runtime's: a fresh slot whose run may
  /// start checks with a person waiting, the scraper loaded through its
  /// wrapper, `run` called and parsed by `parseNuvioRun`, and the slot
  /// closed. The name of the one stream the scraper answers: the text its
  /// `getStreams` resolved.
  Future<String?> run(String code) async {
    final namespace = nuvioNamespaceOf(_scraper);
    final slot = await pool.openSlot(
      _scraper,
      JsSlotKind.nuvio,
      preferences: {
        'scraperId': 'worker',
        'scraperName': 'Worker',
        'personWaiting': 'true',
        'mayStartChecks': 'true',
        'checkSource': _scraper.label,
      },
    );
    try {
      await pool.evalIn(
        slot,
        namespace,
        buildNuvioWrapper('''
          $code
          var __get = getStreams;
          module.exports = {
            getStreams: function () {
              return __get().then(function (name) {
                return [{ url: 'https://x.test/', name: String(name) }];
              });
            }
          };
        ''', namespace: namespace),
      );
      final answer = await pool.invoke(
        slot,
        namespace,
        'run',
        const ['1', 'movie', null, null],
        priority: CallPriority.sources,
        scope: CallScope(),
        budget: const Duration(seconds: 20),
        timeout: const Duration(seconds: 30),
        parse: parseNuvioRun,
      );
      expect(reports, isEmpty);
      return (answer! as NuvioStreamsAnswer).streams.single.name;
    } finally {
      await pool.closeSlot(slot);
    }
  }

  Future<void> close() async {
    await pool.close();
    await scheduler.close();
    await _db.close();
  }
}

/// The app's port as the slot sees it: answers by address, and every request
/// the slot sent. An address with no answer is a host never reached.
final class _Http implements ExtensionHttp {
  final _answers =
      <
        String,
        ({int status, Map<String, List<String>> headers, String body})
      >{};
  final sent = <ExtensionHttpRequest>[];

  void answer(
    String url, {
    int status = 200,
    Map<String, List<String>> headers = const {},
    String body = '',
  }) => _answers[url] = (status: status, headers: headers, body: body);

  @override
  Future<ExtensionHttpResponse> send(
    ExtensionHttpRequest request, {
    required CallScope scope,
  }) async {
    sent.add(request);
    final answer = _answers['${request.url}'];
    if (answer == null) {
      throw const ExtensionHttpException(
        _connectionError,
        connectionFailed: true,
      );
    }
    final bytes = utf8.encode(answer.body);
    return ExtensionHttpResponse(
      statusCode: answer.status,
      headers: answer.headers,
      finalUrl: request.url,
      body: TransferableTypedData.fromList([bytes]),
      head: Uint8List.fromList(bytes),
    );
  }
}

/// The app's clearance as the slot sees it: no page is a check, and a solve
/// clears with a check cookie and the agent it was issued to.
final class _Clearance implements ClearanceAccess {
  final solved = <Uri>[];

  @override
  Map<String, String> withClearance(Uri url, Map<String, String> headers) =>
      headers;

  @override
  Future<bool> clearPageCheck(
    Uri url,
    int statusCode,
    String body, {
    Map<String, List<String>> headers = const {},
    bool personWaiting = false,
    bool Function()? stillWaiting,
    String? checkSource,
  }) async => false;

  @override
  Future<String?> solveCaptcha(
    String siteKey,
    Uri page, {
    required bool personWaiting,
    bool Function()? stillWaiting,
    String? checkSource,
  }) async => null;

  @override
  Future<SiteClearance?> solveSite(
    Uri url, {
    required bool personWaiting,
    bool Function()? stillWaiting,
    String? checkSource,
  }) async {
    solved.add(url);
    return const SiteClearance(
      cookies: {'cf_clearance': 'c'},
      userAgent: 'Cleared/1.0',
    );
  }
}
