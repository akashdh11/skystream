import 'dart:async' show Zone;
import 'dart:convert' show jsonDecode, jsonEncode, latin1, utf8;
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:skystream/core/network/clearance/challenge_triage.dart';
import 'package:skystream/core/network/clearance/clearance_solver.dart';
import 'package:skystream/core/network/clearance/clearance_store.dart';
import 'package:skystream/core/network/clearance/site_keys.dart';

/// A file that is there and can't be read, for now or for good.
final class _ClosedFile extends Fake implements File {
  _ClosedFile(this.path);

  @override
  final String path;

  /// The real one, so that a save would reach the file.
  @override
  Directory get parent => Directory(p.dirname(path));

  @override
  Future<bool> exists() async => true;

  @override
  Future<Uint8List> readAsBytes() async =>
      throw const FileSystemException('closed');
}

void main() {
  group('SiteKeys', () {
    final keys = SiteKeys.parse(
      File('assets/clearance/public_suffix_list.dat').readAsStringSync(),
    );

    test('a site is its registrable domain', () {
      expect(keys.siteOf('www.example.com'), 'example.com');
      expect(keys.siteOf('a.b.example.com'), 'example.com');
      expect(keys.siteOf('example.com'), 'example.com');
      expect(keys.siteOf('cdn.example.co.uk'), 'example.co.uk');
      expect(keys.siteOf('W1.Films4U.Example'), 'films4u.example');
    });

    test('hosting platforms keep their tenants apart', () {
      expect(keys.siteOf('a.pages.dev'), 'a.pages.dev');
      expect(keys.siteOf('x.a.pages.dev'), 'a.pages.dev');
      expect(keys.siteOf('b.workers.dev'), 'b.workers.dev');
      expect(keys.siteOf('user.github.io'), 'user.github.io');
    });

    test('wildcards and their exceptions', () {
      // *.ck and !www.ck
      expect(keys.siteOf('foo.bar.ck'), 'foo.bar.ck');
      expect(keys.siteOf('www.ck'), 'www.ck');
      expect(keys.siteOf('a.www.ck'), 'www.ck');
    });

    test('addresses and bare names are their own site', () {
      expect(keys.siteOf('127.0.0.1'), '127.0.0.1');
      expect(keys.siteOf('::1'), '::1');
      expect(keys.siteOf('localhost'), 'localhost');
      expect(keys.siteOf('com'), 'com');
    });
  });

  group('triage', () {
    String? Function(String) headers(Map<String, String> map) =>
        (name) => map[name];

    test('cf-mitigated is a challenge, whatever the body', () {
      expect(
        triageHeaders(403, headers({'cf-mitigated': 'challenge'})),
        Triage.challenge,
      );
    });

    test('a Cloudflare 403 without it is decided by the body', () {
      final cf = headers({'server': 'cloudflare'});
      expect(triageHeaders(403, cf), Triage.unsure);
      expect(triageHeaders(503, cf), Triage.unsure);
      expect(triageHeaders(200, cf), Triage.none);
      expect(
        triageBody('<script>window._cf_chl_opt={}</script>'),
        Triage.challenge,
      );
      expect(
        triageBody('<title>Attention Required! | Cloudflare</title>'),
        Triage.block,
      );
      expect(triageBody('{"error":"forbidden"}'), Triage.none);
    });

    test('Cloudflare\'s detection script is in every kind of page', () {
      const script =
          '<script src="/cdn-cgi/challenge-platform/scripts/jsd/main.js">'
          '</script>';
      expect(
        triageBody(
          '<title>Attention Required! | Cloudflare</title>'
          '<div id="cf-error-details"></div>$script',
        ),
        Triage.block,
      );
      expect(triageBody('<title>Site</title>$script'), Triage.none);
      expect(
        triageBody(
          '<title>Just a moment...</title><script src="/cdn-cgi/'
          'challenge-platform/h/b/orchestrate/chl_page/v1"></script>',
        ),
        Triage.challenge,
      );
    });

    test('other servers are left alone, DDoS-Guard aside', () {
      expect(triageHeaders(403, headers({'server': 'nginx'})), Triage.none);
      expect(
        triageHeaders(403, headers({'server': 'ddos-guard'})),
        Triage.unsure,
      );
    });

    test("AWS WAF's and Vercel's challenge headers, whatever the server", () {
      expect(
        triageHeaders(
          202,
          headers({'x-amzn-waf-action': 'challenge', 'server': 'Server'}),
        ),
        Triage.challenge,
      );
      expect(
        triageHeaders(
          429,
          headers({'x-vercel-mitigated': 'challenge', 'server': 'Vercel'}),
        ),
        Triage.challenge,
      );
      expect(triageHeaders(429, headers({'server': 'Vercel'})), Triage.none);
    });

    const anubis =
        '<!doctype html><html lang="en"><head><title>Making sure you&#39;re '
        'not a bot!</title><link rel="stylesheet" '
        'href="/.within.website/x/xess/xess.min.css?cachebuster=v1.27.0">';
    const hostAdmin =
        '<!DOCTYPE html><html lang="en"><head><meta charset="UTF-8">'
        '<title>Verification...</title></head><body>Checking your browser '
        'before accessing the website...';

    test("a 200 page can be Anubis's check, or HostAdmin's", () {
      expect(
        triagePage(200, headers({'content-type': 'text/html'}), anubis),
        Triage.challenge,
      );
      expect(
        triagePage(
          200,
          headers({
            'content-type': 'text/html; charset=UTF-8',
            'set-cookie': 'ha-waf-ticket=b2f2; Path=/; HttpOnly',
          }),
          hostAdmin,
        ),
        Triage.challenge,
      );
      expect(
        triagePage(200, headers({}), anubis),
        Triage.challenge,
        reason: 'no content type: the markers decide',
      );
    });

    test('a page that only looks like one, or no 200 page, is not a check', () {
      expect(
        triagePage(200, headers({'content-type': 'text/html'}), hostAdmin),
        Triage.none,
        reason: "HostAdmin's title without its cookie",
      );
      expect(
        triagePage(
          200,
          headers({'content-type': 'text/html'}),
          '<title>Email verification</title><p>HostAdmin</p>',
        ),
        Triage.none,
      );
      expect(
        triagePage(
          200,
          headers({'content-type': 'application/json'}),
          '{"a": "/.within.website/"}',
        ),
        Triage.none,
      );
      expect(
        triagePage(403, headers({'content-type': 'text/html'}), anubis),
        Triage.none,
      );
    });

    test('check titles, translated', () {
      expect(checkTitle.hasMatch('Just a moment...'), isTrue);
      expect(checkTitle.hasMatch('Un instant…'), isTrue);
      expect(checkTitle.hasMatch('DDoS-Guard'), isTrue);
      expect(checkTitle.hasMatch('Animes VF et VOSTFR'), isFalse);
    });

    test("each vendor's check, from what a glance reads", () {
      PageGlance glance(
        String title, {
        bool cloudflare = false,
        bool awsWaf = false,
      }) => PageGlance(
        title: title,
        href: 'https://example.com/',
        ready: 'complete',
        cloudflare: cloudflare,
        awsWaf: awsWaf,
      );
      expect(glance('Site', cloudflare: true).vendor, CheckVendor.cloudflare);
      expect(glance('Just a moment...').vendor, CheckVendor.cloudflare);
      expect(glance('Un instant…').vendor, CheckVendor.cloudflare);
      expect(glance('', awsWaf: true).vendor, CheckVendor.awsWaf);
      expect(glance('Vercel Security Checkpoint').vendor, CheckVendor.vercel);
      expect(
        glance("Making sure you're not a bot!").vendor,
        CheckVendor.anubis,
      );
      expect(glance('Проверяем, что вы не бот!').vendor, CheckVendor.anubis);
      expect(glance('Verification...').vendor, CheckVendor.hostAdmin);
      expect(glance('DDoS-Guard').vendor, CheckVendor.ddosGuard);
      expect(glance('Checking your browser...').vendor, CheckVendor.other);
      expect(glance('Animes VF et VOSTFR').vendor, isNull);
      for (final title in [
        'Vercel Security Checkpoint',
        "Making sure you're not a bot!",
        'Verification...',
      ]) {
        expect(glance(title).checking, isTrue, reason: title);
      }
      expect(glance('Animes VF et VOSTFR').checking, isFalse);
    });
  });

  group('ClearanceStore', () {
    late DateTime time;
    late ClearanceStore store;
    const cookie = StoredCookie(
      name: 'cf_clearance',
      value: 'v1',
      domain: '.example.com',
    );

    setUp(() {
      time = DateTime(2026, 10, 1, 12);
      store = ClearanceStore(clock: () => time);
    });

    test('fresh until the lifetime, less a margin', () {
      store.recordSolve(
        'example.com',
        cookies: [cookie],
        agent: 'A',
        url: 'https://example.com/',
      );
      expect(store.isFresh('example.com'), isTrue);
      time = time.add(const Duration(minutes: 27));
      expect(store.isFresh('example.com'), isTrue);
      time = time.add(const Duration(minutes: 2));
      expect(store.isFresh('example.com'), isFalse);
    });

    test('a lapse teaches the lifetime and drops the cookies', () {
      store.recordSolve(
        'example.com',
        cookies: [cookie],
        agent: 'A',
        url: 'https://example.com/',
      );
      time = time.add(const Duration(minutes: 20));
      store.recordAccepted('example.com');
      time = time.add(const Duration(minutes: 41)); // 61 min after the solve
      store.recordCheck('example.com', 'https://example.com/x');
      final entry = store['example.com']!;
      expect(entry.hasClearance, isFalse);
      expect(entry.lifetime, const Duration(minutes: 60));
      expect(entry.lastCheckAt, time);
    });

    // What is no page load files the root of its host, which may show no check:
    // Verify needs the page that does.
    test(
      'a check keeps the first address it was met at, but a page in place of '
      'a bare root',
      () {
        String? filed() => store['example.com']!.checkUrl;
        void met(String address, {required bool byPerson}) => byPerson
            ? store.markNeedsPerson('example.com', address)
            : store.recordCheck('example.com', address);
        for (final byPerson in [false, true]) {
          for (final root in const [
            'https://api.example.com/',
            'https://api.example.com',
          ]) {
            store.clear();
            store.recordCheck('example.com', root);
            expect(filed(), root);
            met('https://example.com/film/7', byPerson: byPerson);
            expect(filed(), 'https://example.com/film/7');
            store.recordCheck('example.com', 'https://example.com/film/8');
            store.recordCheck('example.com', root);
            expect(filed(), 'https://example.com/film/7');
          }
        }
        // A captcha's page, on a site that waits for the person already.
        store
          ..clear()
          ..markNeedsPerson('example.com', 'https://api.example.com/')
          ..markNeedsPerson('example.com', 'https://example.com/captcha');
        expect(filed(), 'https://example.com/captcha');
        store
          ..clear()
          ..recordCheck('example.com', 'https://example.com/?page=2')
          ..recordCheck('example.com', 'https://example.com/film/7');
        // Without its query that is a bare root too.
        expect(filed(), 'https://example.com/film/7');
      },
    );

    test('the shortest lapse wins, never below what was accepted', () {
      expect(
        learnLifetime(known: null, lapsedAfter: const Duration(minutes: 33)),
        const Duration(minutes: 30),
      );
      expect(
        learnLifetime(
          known: const Duration(minutes: 60),
          lapsedAfter: const Duration(minutes: 31),
        ),
        const Duration(minutes: 30),
      );
      expect(
        learnLifetime(
          known: const Duration(minutes: 30),
          lapsedAfter: const Duration(minutes: 90),
        ),
        const Duration(minutes: 30),
      );
      expect(
        learnLifetime(
          known: null,
          lapsedAfter: const Duration(minutes: 33),
          acceptedFor: const Duration(minutes: 44),
        ),
        const Duration(minutes: 44),
      );
      expect(
        learnLifetime(known: null, lapsedAfter: const Duration(minutes: 2)),
        const Duration(minutes: 5),
      );
    });

    test('a learned lifetime decides freshness', () {
      store.recordSolve(
        'example.com',
        cookies: [cookie],
        agent: 'A',
        url: 'https://example.com/',
      );
      time = time.add(const Duration(minutes: 61));
      store.recordCheck('example.com', 'https://example.com/');
      store.recordSolve(
        'example.com',
        cookies: [cookie],
        agent: 'A',
        url: 'https://example.com/',
      );
      time = time.add(const Duration(minutes: 50));
      expect(store.isFresh('example.com'), isTrue);
    });

    test('a browser-only site turned away outside the browser keeps its '
        'lifetime, however often', () {
      for (var i = 0; i < 6; i++) {
        store
          ..recordSolve(
            'example.com',
            cookies: [cookie],
            agent: 'A',
            url: 'https://example.com/',
          )
          ..markBrowserOnly('example.com');
        time = time.add(const Duration(minutes: 27));
        expect(store.isFresh('example.com'), isTrue, reason: 'solve ${i + 1}');
        time = time.add(const Duration(minutes: 2));
        expect(store.isFresh('example.com'), isFalse);
        store.recordCheck('example.com', 'https://example.com/');
        expect(store['example.com']!.hasClearance, isFalse);
      }
    });

    test('what a site taught before it was known as browser-only does not '
        'count', () {
      void solve() => store.recordSolve(
        'example.com',
        cookies: [cookie],
        agent: 'A',
        url: 'https://example.com/',
      );
      solve();
      // The first request outside the browser, turned away a little later.
      time = time.add(const Duration(minutes: 3));
      store.recordCheck('example.com', 'https://example.com/');
      expect(store['example.com']!.lifetime, const Duration(minutes: 5));
      solve();
      store.markBrowserOnly('example.com');
      time = time.add(const Duration(minutes: 27));
      expect(store.isFresh('example.com'), isTrue);
    });

    test('a solve under another agent drops the old clearances', () {
      store.recordSolve(
        'a.com',
        cookies: [cookie],
        agent: 'Engine/1',
        url: 'https://a.com/',
      );
      store.recordSolve(
        'b.com',
        cookies: [cookie],
        agent: 'Engine/2',
        url: 'https://b.com/',
      );
      expect(store['a.com']!.hasClearance, isFalse);
      expect(store['b.com']!.hasClearance, isTrue);
    });

    test('sites not to ask about by themselves are saved, read back, and '
        'can be asked about again', () async {
      final dir = await Directory.systemTemp.createTemp('clearance');
      addTearDown(() => dir.delete(recursive: true));
      final file = File('${dir.path}/clearances.json');
      final first = ClearanceStore(file: file, clock: () => time);
      expect(first.isQuiet('a.com'), isFalse);
      first.setQuiet('a.com', true);
      expect(first.isQuiet('a.com'), isTrue);
      await first.flush();
      final second = ClearanceStore(file: file, clock: () => time);
      await second.load();
      expect(second.isQuiet('a.com'), isTrue);
      second.setQuiet('a.com', false);
      await second.flush();
      final third = ClearanceStore(file: file, clock: () => time);
      await third.load();
      expect(third.isQuiet('a.com'), isFalse);
    });

    test('saved and read back', () async {
      final dir = await Directory.systemTemp.createTemp('clearance');
      addTearDown(() => dir.delete(recursive: true));
      final file = File('${dir.path}/clearances.json');
      final first = ClearanceStore(file: file, clock: () => time);
      first.recordSolve(
        'example.com',
        cookies: [cookie],
        agent: 'A',
        url: 'https://example.com/',
      );
      first.markBrowserOnly('example.com');
      first.markNeedsPerson('other.com', 'https://other.com/');
      await first.flush();
      final second = ClearanceStore(file: file, clock: () => time);
      await second.load();
      final entry = second['example.com']!;
      expect(entry.cookies.single.value, 'v1');
      expect(entry.agent, 'A');
      expect(entry.browserOnly, isTrue);
      expect(second.isFresh('example.com'), isTrue);
    });

    test('a needs-a-person mark is not saved', () async {
      final dir = await Directory.systemTemp.createTemp('clearance');
      addTearDown(() => dir.delete(recursive: true));
      final file = File('${dir.path}/clearances.json');
      final first = ClearanceStore(file: file, clock: () => time)
        ..markNeedsPerson('a.com', 'https://a.com/');
      await first.flush();
      final second = ClearanceStore(file: file, clock: () => time);
      await second.load();
      expect(second['a.com']?.needsPerson, isFalse);
    });

    // Earlier development builds learned "moves" from any permanent
    // redirect, GitHub's raw host to github.com among them, which broke
    // every download from it. Those aren't read.
    test('moves saved by earlier builds are not read', () async {
      final dir = Directory.systemTemp.createTempSync('clr');
      addTearDown(() => dir.deleteSync(recursive: true));
      final file = File('${dir.path}/clearances.json')
        ..writeAsStringSync(
          '{"version": 1, "sites": [], "moves": '
          '{"raw.githubusercontent.com": "https://github.com"}}',
        );
      final store = ClearanceStore(file: file);
      await store.load();
      expect(store.movedTo('raw.githubusercontent.com'), isNull);
    });

    test('moves are saved and read back, and forgotten', () async {
      final dir = Directory.systemTemp.createTempSync('clr');
      addTearDown(() => dir.deleteSync(recursive: true));
      final file = File('${dir.path}/clearances.json');
      final first = ClearanceStore(file: file)
        ..recordMove('old.com', Uri.parse('https://www.new.org'));
      await first.flush();
      final second = ClearanceStore(file: file);
      await second.load();
      expect(second.movedTo('old.com'), Uri.parse('https://www.new.org'));
      second.forgetMove('old.com');
      expect(second.movedTo('old.com'), isNull);
    });

    // Released v2.9.0 filed a check with the whole address that met it, whatever
    // key was in it, and v3 reads the same file. TMDB's requests went through the
    // clearance too: their records go (plan 3A, Rulings 3A-58 and 3A-59; D1). Of
    // every other one the address alone is cut, once: without the record its site
    // would be solved again.
    group('a file that v2.9.0 wrote', () {
      // Made up, never printed: a check reads them as truth values.
      const tmdbKey = 'made-up-residual-key-1';
      const proxyKey = 'made-up-residual-key-2';
      const otherKey = 'made-up-residual-key-3';
      const pathKey = 'made-up-residual-key-4';
      const keys = [tmdbKey, proxyKey, otherKey, pathKey];

      /// The sites that stay, each with the root of the host its check was met
      /// at.
      const kept = {
        'example.com': 'https://example.com/',
        'source.test': 'https://api.source.test:8443/',
        'addon.test': 'https://addon.test/',
        'tmdb.org': 'https://api.tmdb.org/',
        'none.test': null,
        'hostless.test': 'https://hostless.test/',
      };

      /// A store over clearances.json in a folder of the test's own.
      ClearanceStore storeIn(Directory dir) => ClearanceStore(
        file: File('${dir.path}/clearances.json'),
        clock: () => time,
      );

      Directory folder() {
        final dir = Directory.systemTemp.createTempSync('clearance_scrub_');
        addTearDown(() => dir.deleteSync(recursive: true));
        return dir;
      }

      /// Writes the file as v2.9.0 did:
      /// - to stay: a solved site; a solved site of another service with a key in
      ///   its query as `API_Key%3D`, naming no TMDB host; a solved add-on with
      ///   one in its path; TMDB's other host asked with no key; a site without
      ///   an address, and one whose address names no host; the quiet set and a
      ///   move;
      /// - to go, unless [tmdb] is false: TMDB's site with its key as `api_key=`,
      ///   and a proxy's site whose query carries a TMDB address, its host in
      ///   capitals and its key in it, percent-encoded.
      File write(Directory dir, {bool tmdb = true}) {
        Map<String, Object?> record(
          String site,
          String? url, {
          bool solved = true,
        }) => {
          'site': site,
          if (solved) ...{
            'cookies': [
              StoredCookie(
                name: 'cf_clearance',
                value: 'v2',
                domain: '.$site',
              ).toJson(),
            ],
            'agent': 'A',
            'solvedAt': time.millisecondsSinceEpoch,
            'lifetimeMin': 45,
            'acceptedAt': time.millisecondsSinceEpoch,
            'browserOnly': true,
          },
          'checkAt': time.millisecondsSinceEpoch,
          'checkUrl': ?url,
        };
        return File('${dir.path}/clearances.json')..writeAsStringSync(
          jsonEncode({
            'version': 1,
            'sites': [
              record('example.com', 'https://example.com/check?ref=1'),
              record(
                'source.test',
                'https://api.source.test:8443/list?q=1&next=https%3A%2F%2F'
                    'source.test%2Fpage%3FAPI_Key%3D$otherKey',
              ),
              record('addon.test', 'https://addon.test/$pathKey/top.json'),
              record(
                'tmdb.org',
                'https://api.tmdb.org/3/configuration',
                solved: false,
              ),
              record('none.test', null),
              record('hostless.test', '/list?token=$otherKey'),
              if (tmdb) ...[
                record(
                  'themoviedb.org',
                  'https://api.themoviedb.org/3/movie/550'
                      '?api_key=$tmdbKey&language=en-US',
                ),
                record(
                  'proxy.test',
                  'https://proxy.test/fetch?url='
                      '${Uri.encodeQueryComponent('https://API.TMDB.org/3/find/'
                      'tt1?api_key=$proxyKey&external_source=imdb_id')}',
                ),
              ],
            ],
            'checkedMoves': {'old.test': 'https://new.test'},
            'quietSites': ['example.com'],
          }),
        );
      }

      /// The records in [file], by their sites.
      Map<String, Map<String, Object?>> recordsIn(File file) {
        final json = jsonDecode(file.readAsStringSync()) as Map;
        return {
          for (final record in json['sites'] as List<Object?>)
            (record! as Map)['site'] as String: (record as Map).cast(),
        };
      }

      /// That [store] has the sites that stay, each as [before] has it but for
      /// its address. Truth values: a failure would print a record, and with it
      /// a key.
      void expectCut(
        ClearanceStore store,
        Map<String, Map<String, Object?>> before,
      ) {
        expect(store.all.map((record) => record.site).toSet(), {...kept.keys});
        for (final MapEntry(key: site, value: root) in kept.entries) {
          expect(
            jsonEncode(store[site]!.toJson()) ==
                jsonEncode({...before[site]!, 'checkUrl': ?root}),
            isTrue,
            reason: site,
          );
        }
        expect(store.isFresh('source.test'), isTrue);
        expect(store.isFresh('addon.test'), isTrue);
        expect(store.isQuiet('example.com'), isTrue);
        expect(store.movedTo('old.test'), Uri.parse('https://new.test'));
      }

      test("loses TMDB's records and every address but its root as it is "
          'loaded, and keeps all the rest, in the file too', () async {
        for (final tmdb in [true, false]) {
          final dir = folder();
          final file = write(dir, tmdb: tmdb);
          final before = recordsIn(file);
          final text = file.readAsStringSync();
          for (final key in tmdb ? keys : [otherKey, pathKey]) {
            expect(text.contains(key), isTrue, reason: 'the file before');
          }

          final store = storeIn(dir);
          await store.load();
          expectCut(store, before);
          final after = file.readAsStringSync();
          expect(
            [for (final key in keys) after.contains(key)],
            [for (final _ in keys) false],
          );
          final next = storeIn(dir);
          await next.load();
          expectCut(next, before);
        }
      });

      test('is written again once: later loads write nothing, and leave the '
          'page that v3 filed', () async {
        final dir = folder();
        final file = write(dir);
        final first = storeIn(dir);
        await first.load();
        first.recordCheck('page.test', 'https://page.test/film/7?t=1#top');
        await first.flush();
        final stamp = DateTime(2026, 1, 2, 3, 4, 5);
        file.setLastModifiedSync(stamp);
        final bytes = file.readAsBytesSync();

        for (final load in ['second', 'third']) {
          final store = storeIn(dir);
          await store.load();
          expect(
            store['page.test']!.checkUrl,
            'https://page.test/film/7',
            reason: load,
          );
          expect(store['source.test']!.hasClearance, isTrue, reason: load);
          expect(file.readAsBytesSync(), bytes, reason: load);
          expect(file.lastModifiedSync(), stamp, reason: load);
          expect(File('${file.path}.tmp').existsSync(), isFalse, reason: load);
        }
      });

      test('fails no load when it can not be written again: memory has it '
          'right, and the next load does it again', () async {
        final dir = folder();
        final file = write(dir);
        final before = recordsIn(file);
        // The store writes through a file beside its own, then renames it: a
        // folder in that file's place fails the write, as a disk that can't
        // be written does.
        final blocker = Directory('${file.path}.tmp')..createSync();

        final second = storeIn(dir);
        await expectLater(second.load(), completes);
        expectCut(second, before);
        expect(
          file.readAsStringSync().contains(tmdbKey),
          isTrue,
          reason: 'the rewrite failed, so the file is as it was',
        );

        blocker.deleteSync();
        final third = storeIn(dir);
        await third.load();
        expectCut(third, before);
        final after = file.readAsStringSync();
        expect(keys.any(after.contains), isFalse);
      });
    });

    group('no whole address stays at rest', () {
      // Made up, never printed: a check reads it as a truth value.
      const key = 'made-up-residual-key-5';
      const whole = 'https://example.com/$key/list?token=$key';
      late File file;
      late File cutOff;

      setUp(() {
        final dir = Directory.systemTemp.createTempSync('clearance_rest_');
        addTearDown(() => dir.deleteSync(recursive: true));
        file = File('${dir.path}/clearances.json');
        cutOff = File('${file.path}.tmp');
      });

      ClearanceStore open() => ClearanceStore(file: file, clock: () => time);

      Map<String, Object?> record(String site) => {
        'site': site,
        'cookies': [cookie.toJson()],
        'agent': 'A',
        'solvedAt': time.millisecondsSinceEpoch,
        'checkUrl': whole,
      };

      bool holdsKey(File one) =>
          latin1.decode(one.readAsBytesSync()).contains(key);

      test('in a file that is damaged: it is written again with what could be '
          'read', () async {
        final good = jsonEncode({
          'version': 1,
          'sites': [record('example.com')],
        });
        for (final (name, bytes, stays) in [
          ('cut off', utf8.encode(good.substring(0, good.length - 3)), false),
          ('no JSON', utf8.encode('$whole\n'), false),
          ('another shape', utf8.encode(jsonEncode([whole])), false),
          (
            'a record that is none after a good one',
            utf8.encode(
              jsonEncode({
                'version': 1,
                'sites': [record('example.com'), whole],
                'quietSites': ['quiet.test'],
              }),
            ),
            true,
          ),
          (
            'a byte that is no text',
            [
              ...utf8.encode(good.substring(0, good.length - 1)),
              ...utf8.encode(',"note":"'),
              0xff,
              ...utf8.encode('"}'),
            ],
            false,
          ),
          (
            'a byte that is no text behind it',
            [...utf8.encode(good), 0xff],
            false,
          ),
        ]) {
          file.writeAsBytesSync(bytes);
          final store = open();
          await store.load();
          expect(holdsKey(file), isFalse, reason: name);
          expect(store.all.length, stays ? 1 : 0, reason: name);
          if (stays) {
            expect(store.isQuiet('quiet.test'), isTrue, reason: name);
            expect(store.isFresh('example.com'), isTrue, reason: name);
            expect(
              store['example.com']!.checkUrl == 'https://example.com/',
              isTrue,
              reason: name,
            );
          }
          final again = open();
          await again.load();
          expect(again.all.length, store.all.length, reason: name);
        }
      });

      test(
        'in a file that v2 wrote after v3, for a person who went back to it, '
        'nor in one that does not say its version',
        () async {
          for (final version in [1, null, '2']) {
            final first = open()
              ..clear()
              ..recordSolve(
                'v3.test',
                cookies: [cookie],
                agent: 'A',
                url: 'https://v3.test/film/7',
              );
            await first.flush();
            final v3 = jsonDecode(file.readAsStringSync()) as Map;
            file.writeAsStringSync(
              jsonEncode({
                ...v3,
                'version': version,
                'sites': [
                  ...v3['sites'] as List<Object?>,
                  record('example.com'),
                ],
              }),
            );
            final store = open();
            await store.load();
            expect(holdsKey(file), isFalse, reason: '$version');
            for (final site in ['v3.test', 'example.com']) {
              expect(store.isFresh(site), isTrue, reason: '$version $site');
              expect(
                store[site]!.checkUrl == 'https://$site/',
                isTrue,
                reason: '$version $site',
              );
            }
          }
        },
      );

      test('beside the file, where a save was cut off', () async {
        for (final hasFile in [true, false]) {
          if (hasFile) {
            final store = open()..recordCheck('example.com', whole);
            await store.flush();
          } else {
            file.deleteSync();
          }
          cutOff.writeAsStringSync(whole);
          await open().load();
          expect(cutOff.existsSync(), isFalse, reason: '$hasFile');
          expect(file.existsSync(), hasFile);
        }
      });

      test('but a file that can not be read stays as it is', () async {
        file.writeAsStringSync(
          jsonEncode({
            'version': 1,
            'sites': [record('example.com')],
          }),
        );
        final bytes = file.readAsBytesSync();
        await IOOverrides.runZoned(
          () async {
            final store = ClearanceStore(file: File(file.path));
            await store.load();
            expect(store.all, isEmpty);
          },
          createFile: (path) => path == file.path
              ? _ClosedFile(path)
              : Zone.root.run(() => File(path)),
        );
        expect(file.readAsBytesSync(), bytes);
      });
    });

    test('a check is filed without its query, its fragment and a user, and '
        'an address that is none ends where a query would begin', () async {
      final dir = Directory.systemTemp.createTempSync('clearance_filed_');
      addTearDown(() => dir.deleteSync(recursive: true));
      final file = File('${dir.path}/clearances.json');
      final filing = ClearanceStore(file: file, clock: () => time);
      const key = 'made-up-key-1';
      const url = 'https://$key@example.com:8443/a%20b/c?token=$key#$key';
      const filed = 'https://example.com:8443/a%20b/c';
      final ways = <String, void Function(String address)>{
        'met': (address) => filing.recordCheck('example.com', address),
        'solved': (address) => filing.recordSolve(
          'example.com',
          cookies: [cookie],
          agent: 'A',
          url: address,
        ),
        'for a person': (address) =>
            filing.markNeedsPerson('example.com', address),
      };
      for (final MapEntry(key: way, value: fileAs) in ways.entries) {
        for (final (address, expected) in [
          (url, filed),
          ('https://example.com?token=$key', 'https://example.com'),
          ('/list?token=$key', '/list'),
          ('http://[bad?token=$key', 'http://[bad'),
        ]) {
          filing.clear();
          fileAs(address);
          expect(
            filing['example.com']!.checkUrl == expected,
            isTrue,
            reason: '$way: $expected',
          );
          await filing.flush();
          expect(file.readAsStringSync().contains(key), isFalse, reason: way);
        }
      }
    });

    test('cookies match their domain and path', () {
      const site = StoredCookie(name: 'a', value: '1', domain: '.example.com');
      const host = StoredCookie(name: 'b', value: '2', domain: 'example.com');
      const path = StoredCookie(
        name: 'c',
        value: '3',
        domain: '.example.com',
        path: '/api',
      );
      bool goes(StoredCookie cookie, String address) =>
          cookie.matches(Uri.parse(address));
      expect(goes(site, 'https://cdn.example.com/x'), isTrue);
      expect(goes(site, 'https://notexample.com/'), isFalse);
      expect(goes(host, 'https://cdn.example.com/'), isFalse);
      expect(goes(path, 'https://example.com/api/v1'), isTrue);
      expect(goes(path, 'https://example.com/apix'), isFalse);
    });

    test('a Secure cookie goes over https alone, also once it was saved; one '
        'saved without a word of that goes as it always did', () {
      const given = StoredCookie(
        name: 'a',
        value: '1',
        domain: '.example.com',
        secure: true,
      );
      final saved = StoredCookie.fromJson(given.toJson());
      for (final cookie in [given, saved]) {
        for (final (address, goes) in [
          ('https://example.com/', true),
          ('https://cdn.example.com:8443/x', true),
          ('http://example.com/', false),
          ('http://example.com:443/', false),
        ]) {
          expect(cookie.matches(Uri.parse(address)), goes, reason: address);
        }
      }
      final older = StoredCookie.fromJson(const {
        'n': 'a',
        'v': '1',
        'd': '.example.com',
      });
      expect(older.matches(Uri.parse('http://example.com/')), isTrue);
      expect(older.matches(Uri.parse('https://example.com/')), isTrue);
    });
  });
}
