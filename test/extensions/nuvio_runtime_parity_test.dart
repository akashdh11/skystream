// Nuvio's scraper environment and HTTP layer, through the real stack (plan
// 2E-7): the app's client (`createSkyDio`), `AppExtensionHttp`, a real
// `JsPool` on the host QuickJS library with the real `MainBridge`, which
// gives each `nuvio` slot the real `NuvioBridgeSlot`, `NuvioRuntime`, and
// sky_test's loopback server.
//
// The cases began as v2's: the six "scraper environment" cases and the two
// HTTP cases of v2's `test/core/nuvio/nuvio_runtime_parity_test.dart`, each
// scraper a Dart string on `127.0.0.1`, run through a fan-out of the runtime.
// Each expected text is v2's. With v2's file gone, they stay as the runtime's
// own.
//
// QuickJS is the library tool/check.sh points LIBQUICKJSC_TEST_PATH at.
@Timeout(Duration(seconds: 120))
library;

import 'dart:io';

import 'package:dio/dio.dart' show Dio;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_data/sky_data.dart'
    show
        AppDatabase,
        ExtensionDataStore,
        ExtensionFailureStore,
        NuvioSettingsStore;
import 'package:sky_extensions/sky_extensions.dart';
import 'package:sky_net/sky_net.dart' show SkyHttpConfig, createSkyDio;
import 'package:sky_test/sky_test.dart' show TestHttpServer;
import 'package:skystream/common/extensions/app_clearance_access.dart';
import 'package:skystream/common/extensions/app_extension_http.dart';

import '../support/memory_secure_store.dart';

/// The real stack of a Nuvio run, closed after the test.
final class _Stack {
  _Stack._(
    this.server,
    this.dio,
    this.db,
    this.scheduler,
    this.pool,
    this.runtime,
    this.folder,
  );

  static Future<_Stack> start() async {
    final server = await TestHttpServer.start();
    final dio = createSkyDio(const SkyHttpConfig());
    final http = AppExtensionHttp(() => dio);
    final db = AppDatabase.memory();
    final scheduler = LaneScheduler(
      limits: const LaneLimits(js: 2, cloudstream: 1, http: 4),
    );
    final pool = JsPool(
      scheduler: scheduler,
      limits: const RuntimeLimits(
        jsConcurrency: 2,
        cs3Concurrency: 1,
        jsHeapStartMb: 64,
        jsHeapSafeMaxMb: 256,
        botCheckPages: 1,
        imageMemoryCacheMb: 32,
      ),
      bridge: MainBridge(
        http: http,
        clearance: const AppClearanceAccess(),
        data: ExtensionDataStore(db),
      ),
      failures: ExtensionFailureStore(db),
      reportError: (worker, error, stack) {},
    );
    final folder = Directory.systemTemp.createTempSync('nuvio_parity');
    final runtime = NuvioRuntime(
      pool: pool,
      scheduler: scheduler,
      http: http,
      vault: NuvioSettingsVault(
        secrets: MemorySecureStore(),
        rows: NuvioSettingsStore(db),
      ),
      code: NuvioCodeStore(
        Directory('${folder.path}/nuvio_plugins'),
        http: http,
        scheduler: scheduler,
      ),
      tmdbKey: () => '',
      platform: 'android',
      ramClass: RamClass.high,
    );
    return _Stack._(server, dio, db, scheduler, pool, runtime, folder);
  }

  final TestHttpServer server;
  final Dio dio;
  final AppDatabase db;
  final LaneScheduler scheduler;
  final JsPool pool;
  final NuvioRuntime runtime;
  final Directory folder;

  int _scrapers = 0;

  /// `http://127.0.0.1:<port>`.
  String get base => 'http://127.0.0.1:${server.base.port}';

  /// Serves [text] at [path] as [type].
  void serve(String path, String text, {ContentType? type}) {
    server.route(path, (request) async {
      request.response.headers.contentType = type ?? ContentType.html;
      request.response.write(text);
      await request.response.close();
    });
  }

  /// Runs [code] as a scraper, through a fan-out, and gives the name of the
  /// stream it answers: v2's `run` and `nameOf` in one.
  Future<String> nameOf(String code) async => (await streamOf(code)).name!;

  /// The one stream [code] answers.
  Future<NuvioStream> streamOf(String code) async {
    final id = 'parity${_scrapers++}';
    serve('/$id.js', code, type: ContentType.text);
    final manifestUrl = '$base/manifest.json';
    runtime.setRepositories([
      NuvioRepository(
        manifestUrl: manifestUrl,
        manifest: NuvioManifest.parse({
          'name': 'Parity',
          'version': '1.0.0',
          'scrapers': [
            {
              'id': id,
              'name': 'Parity',
              'version': '1.0.0',
              'filename': '$id.js',
            },
          ],
        }, repositoryUrl: manifestUrl),
      ),
    ]);
    final snapshots = await runtime
        .streams(
          const NuvioStreamRequest(tmdbId: '1', mediaType: 'movie'),
          scope: CallScope(),
        )
        .toList();
    final last = snapshots.last;
    expect(
      last.streams,
      hasLength(1),
      reason:
          'statuses: ${[for (final s in last.statuses) '${s.outcome}'
                ' ${s.failure}']}',
    );
    return last.streams.single;
  }

  Future<void> close() async {
    await runtime.close();
    await pool.close();
    await scheduler.close();
    await server.close();
    dio.close(force: true);
    await db.close();
    if (folder.existsSync()) folder.deleteSync(recursive: true);
  }
}

Future<_Stack> _stack() async {
  final stack = await _Stack.start();
  addTearDown(stack.close);
  return stack;
}

void main() {
  group('the scraper environment', () {
    // HDPod4u collects an episode's links by walking the headings after it
    // until the <hr> that closes the episode, checking `.get(0).tagName`.
    // A node that had no tagName never matched "hr", so the first episode
    // took every episode's links - offered as that one episode.
    test('a node from get() has the tag name cheerio gives it', () async {
      final stack = await _stack();
      final stream = await stack.streamOf(r'''
        var cheerio = require('cheerio-without-node-native');
        function getStreams() {
          var $ = cheerio.load('<h3>Episode 1</h3><p><a href="/e1">1</a></p>' +
              '<hr><h3>Episode 2</h3><p><a href="/e2">2</a></p>');
          var links = [];
          var next = $('h3').first().next();
          while (next.length && next.get(0).tagName !== 'hr') {
            next.find('a').each(function (i, a) { links.push($(a).attr('href')); });
            next = next.next();
          }
          var each = [];
          $('p, hr').each(function (i, el) { each.push(el.name + ':' + el.type); });
          return Promise.resolve([{ url: 'https://x/' + links.join(','),
              name: next.get(0).tagName + '|' + each.join(',') + '|' +
                  $('a').get(0).attribs.href }]);
        }
        module.exports = { getStreams: getStreams };
      ''');
      expect(stream.url, 'https://x//e1');
      expect(stream.name, 'hr|p:tag,hr:tag,p:tag|/e1');
    });

    // HDPod4u moves a search result onto the site's current domain with
    // `url.hostname = ...` and then fetches `url.toString()`. The setter was
    // lost, so the page came from a domain that no longer resolves, and a
    // query that was only read came back re-encoded.
    test('URL setters change the address as the standard ones do', () async {
      final stack = await _stack();
      // What Node answers for the same script.
      expect(
        await stack.nameOf(r'''
        function getStreams() {
          var u = new URL('https://new1.old.af/f1-the-movie/?id=a+b/c=');
          var parts = [u.href];
          u.hostname = new URL('https://new6.new.cl/').hostname;
          parts.push(u.toString(), u.origin);
          u.search = '?p=1';
          u.searchParams.set('q', '2');
          parts.push(u.search + ',' + u.searchParams.get('id'));
          u.port = '8080';
          parts.push(u.host);
          u.port = '443';
          parts.push(u.host);
          u.hash = 'top';
          u.pathname = '/a/./b/../c';
          parts.push(u.href);
          parts.push(new URL('../y?z=1', 'https://a.com/b/c/d').href);
          parts.push(new URL('HTTPS://A.COM:443/X').href);
          parts.push(new URL('https://user:pw@a.com/').href);
          parts.push(new URL('\n https://A.com/x \t').href);
          return Promise.resolve([{ url: 'https://x/', name: parts.join('|') }]);
        }
        module.exports = { getStreams: getStreams };
      '''),
        'https://new1.old.af/f1-the-movie/?id=a+b/c=|'
        'https://new6.new.cl/f1-the-movie/?id=a+b/c=|https://new6.new.cl|'
        '?p=1&q=2,null|new6.new.cl:8080|new6.new.cl|'
        'https://new6.new.cl/a/c?p=1&q=2#top|https://a.com/b/y?z=1|'
        'https://a.com/X|https://user:pw@a.com/|https://a.com/x',
      );
    });

    test(':contains works from inside a scraper', () async {
      final stack = await _stack();
      expect(
        await stack.nameOf(r'''
        var cheerio = require('cheerio-without-node-native');
        function getStreams() {
          var $ = cheerio.load('<div class="c"><i class="f">Movie</i></div>' +
              '<div class="c"><i class="f">Series</i></div>');
          var cards = $('.c').filter(function (_, el) {
            return $(el).find('.f:contains("Series")').length > 0;
          });
          return Promise.resolve([{ url: 'https://x/', name: 'cards:' + cards.length }]);
        }
        module.exports = { getStreams: getStreams };
      '''),
        'cards:1',
      );
    });

    // Nuvio's fetch never rejects: a request that cannot be made resolves as
    // `{ok: false, status: 0}`. Scrapers written against that check `ok` and
    // carry on to their next mirror; here the rejection escaped them and took
    // the whole provider down.
    test('a request that cannot be made resolves as status 0', () async {
      final stack = await _stack();
      expect(
        await stack.nameOf(r'''
        function getStreams() {
          return fetch('http://127.0.0.1:1/nope').then(function (r) {
            return [{ url: 'https://x/', name: 'status:' + r.status + ':' + r.ok }];
          });
        }
        module.exports = { getStreams: getStreams };
      '''),
        'status:0:false',
      );
    });

    group('against a server', () {
      late _Stack stack;

      setUp(() async {
        stack = await _stack();
        stack.serve('/api', '<html><body>Just a moment...</body></html>');
        stack.serve('/page', '<html><body>Just a moment...</body></html>');
      });

      // Nuvio's json() answers null for a body that is not JSON - a
      // Cloudflare page, an error page - and scrapers test for null.
      test('json() of a page that is not JSON is null', () async {
        expect(
          await stack.nameOf('''
          function getStreams() {
            return fetch('${stack.base}/api').then(function (r) { return r.json(); })
                .then(function (data) {
                  return [{ url: 'https://x/', name: 'json:' + data }];
                });
          }
          module.exports = { getStreams: getStreams };
        '''),
          'json:null',
        );
      });

      // DVDReed and MarluMV copy the response headers with
      // `Object.fromEntries(response.headers)`, which needs Headers to be
      // iterable as the Fetch standard's is: it threw "{} is not iterable" and
      // every PodCloud link was lost.
      test(
        'headers and search params iterate as the standard ones do',
        () async {
          expect(
            await stack.nameOf('''
          function getStreams() {
            return fetch('${stack.base}/page').then(function (r) {
              var headers = Object.fromEntries(r.headers);
              var params = Object.fromEntries(new URLSearchParams('a=1&b=2'));
              var pairs = [];
              for (var pair of r.headers) { pairs.push(pair[0]); }
              return [{ url: 'https://x/', name: headers['content-type'] +
                  '|' + params.b + '|' + (pairs.indexOf('content-type') >= 0) }];
            });
          }
          module.exports = { getStreams: getStreams };
        '''),
            'text/html; charset=utf-8|2|true',
          );
        },
      );
    });
  });

  group('the plugin HTTP layer', () {
    late _Stack stack;

    setUp(() async {
      stack = await _stack();
      stack.server
        ..route('/encoding', (request) async {
          request.response.write(
            request.headers.value('accept-encoding') ?? 'none',
          );
          await request.response.close();
        })
        ..route('/video', (request) async {
          request.response.headers.contentType = ContentType(
            'video',
            'x-matroska',
          );
          final chunk = List<int>.filled(1024 * 1024, 65);
          try {
            for (var i = 0; i < 64; i++) {
              request.response.add(chunk);
              await request.response.flush();
            }
          } catch (_) {
            // The client hung up, which is the point.
          }
          try {
            await request.response.close();
          } catch (_) {}
        });
    });

    // DVDReed copies a browser's headers, `br` included, and Cloudflare then
    // answers in Brotli, which dart:io cannot decode: the page reached the
    // scraper as bytes and its search found nothing. Nuvio drops the header.
    test('never asks for an encoding it cannot decode', () async {
      final seen = await stack.nameOf('''
        function getStreams() {
          return fetch('${stack.base}/encoding', {
            headers: { 'Accept-Encoding': 'gzip, deflate, br' }
          }).then(function (r) { return r.text(); })
            .then(function (text) {
              return [{ url: 'https://x/', name: 'asked:' + text }];
            });
        }
        module.exports = { getStreams: getStreams };
      ''');
      expect(seen, startsWith('asked:'));
      expect(seen, isNot(contains('br')));
      expect(
        stack.server.requests.where((r) => r.path == '/encoding'),
        hasLength(1),
      );
    });

    // A scraper that asks for a video only wants to know it is there. The
    // whole file was read until the 30 second timeout, per link.
    test('stops reading a large body at the cap', () async {
      final watch = Stopwatch()..start();
      final seen = await stack.nameOf('''
        function getStreams() {
          return fetch('${stack.base}/video').then(function (r) {
            return r.text().then(function (text) {
              return [{ url: 'https://x/', name: r.status + ':' + text.length }];
            });
          });
        }
        module.exports = { getStreams: getStreams };
      ''');
      final [status, length] = seen.split(':');
      expect(status, '200');
      expect(int.parse(length), lessThanOrEqualTo(1024 * 1024));
      expect(int.parse(length), greaterThan(0));
      expect(watch.elapsed, lessThan(const Duration(seconds: 10)));
    });
  });
}
