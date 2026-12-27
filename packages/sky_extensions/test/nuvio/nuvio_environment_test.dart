// The scraper's environment on the pool (plan 2E-4): v2's polyfill, its
// worker channels and the wrapper, in `nuvio` slots on real worker isolates
// with the host QuickJS library, which tool/check.sh points
// LIBQUICKJSC_TEST_PATH at. Each run opens a fresh slot, loads the scraper
// through `buildNuvioWrapper`, calls it with `parseNuvioRun`, and closes the
// slot, as a runtime's run does (Ruling 2E-1).
//
// The polyfill-text cases and the six "scraper environment" cases are v2's
// (`test/core/nuvio/nuvio_test.dart`, `nuvio_runtime_parity_test.dart`),
// their scripts kept and their hosts made synthetic. Until 2E-5 builds the
// run's main side, a canned bridge slot answers `nuvio_fetch` and
// `nuvio_cf_solve` as v2's engine did. Every scraper here is a synthetic one,
// in a Dart string.
@Timeout(Duration(seconds: 120))
library;

import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:clock/clock.dart';
import 'package:flutter_js_ng/flutter_js.dart' show JSError;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_data/sky_data.dart';
import 'package:sky_extensions/sky_extensions.dart';
import 'package:sky_extensions/src/nuvio/worker/nuvio_channels.dart';
import 'package:sky_extensions/src/nuvio/worker/nuvio_dom.dart';
import 'package:sky_extensions/src/nuvio/worker/nuvio_polyfill_js.dart';

import 'nuvio_name_rows.dart';

// The TMDB key and the debrid key below are made up: they count up.
void main() {
  group("the polyfill's text", () {
    const js = kNuvioPolyfillJs;

    test('the kind runs the plumbing, then the polyfill', () {
      expect(
        [for (final (name, _) in kNuvioScripts) name],
        ['plumbing', 'polyfill'],
      );
      expect(kNuvioScripts.last.$2, same(kNuvioPolyfillJs));
    });

    test('no placeholder is left: the run reads its values from '
        'nuvio_identity', () {
      for (final placeholder in [
        '__NUVIO_SCRAPER_ID__',
        '__NUVIO_SETTINGS__',
        '__NUVIO_TMDB_KEY__',
      ]) {
        expect(js, isNot(contains(placeholder)));
      }
      expect(
        js,
        contains(
          "var __NV_ID__ = JSON.parse(sendMessage('nuvio_identity', "
          'JSON.stringify({})));',
        ),
      );
      expect(js, contains('G.SCRAPER_ID = __NV_ID__.scraperId;'));
      expect(js, contains('G.SCRAPER_SETTINGS = __NV_ID__.settings;'));
      expect(js, contains('var TMDB_KEY_VALUE = __NV_ID__.tmdbKey;'));
    });

    test('exposes every global the real providers reach for', () {
      // The globals the 61 providers of All-in-One-Nuvio reach for.
      for (final api in [
        'G.setTimeout',
        'G.setInterval',
        'G.clearTimeout',
        'G.URL',
        'G.URLSearchParams',
        'G.Buffer',
        'G.XMLHttpRequest',
        'G.TextEncoder',
        'G.TextDecoder',
        'G.localStorage',
        'G.CryptoJS',
        'G.crypto',
        'G.fetch',
        'G.Headers',
        'G.Response',
        'G.AbortSignal',
        'G.cheerio',
        'G.require',
        'NuvioAbortSignal.timeout',
      ]) {
        expect(js, contains(api), reason: '$api missing from the runtime');
      }
    });

    test('require() answers the modules bundles ask for', () {
      for (final module in [
        "id.indexOf('cheerio') >= 0",
        "id === 'crypto-js'",
        "id === 'crypto'",
        "id === 'buffer'",
        "id === 'url'",
        "id === 'events'",
        "id === 'util'",
        "id === 'assert'",
      ]) {
        expect(js, contains(module));
      }
    });

    test('every sendMessage payload is JSON', () {
      // flutter_js decodes each message with jsonDecode before handing it to
      // Dart, so a bare string such as a log line makes that throw and kills
      // the plugin.
      final calls = RegExp(r"sendMessage\(\s*'([a-z_]+)'\s*,\s*([^;]+?)\)\s*;")
          .allMatches(js);
      expect(calls, isNotEmpty);
      for (final call in calls) {
        final channel = call.group(1)!;
        final payload = call.group(2)!.trim();
        expect(
          payload.startsWith('JSON.stringify(') || payload == 'payload',
          isTrue,
          reason: 'channel $channel sends a non-JSON payload: $payload',
        );
      }
    });

    test('console logging goes through JSON.stringify', () {
      expect(
        js,
        contains("sendMessage('nuvio_log', JSON.stringify(String(text)))"),
      );
      expect(js, isNot(contains("sendMessage('nuvio_log', fmt(")));
    });

    test('logging can never throw out of a scraper', () {
      expect(js, contains('function logLine(text)'));
      expect(js, contains('// Logging must never break a scraper.'));
    });
  });

  group("the slot's channels", () {
    test('a slot registers the identity, crypto, the nine DOM channels and '
        'the log', () {
      final host = _Host();
      registerNuvioChannels(host);
      expect(
        host.channels.keys,
        unorderedEquals([
          'nuvio_identity',
          'nuvio_crypto',
          'nuvio_dom_load',
          'nuvio_dom_query',
          'nuvio_dom_filter',
          'nuvio_dom_relation',
          'nuvio_dom_describe',
          'nuvio_dom_tag',
          'nuvio_dom_text',
          'nuvio_dom_html',
          'nuvio_dom_attr',
          'nuvio_log',
        ]),
      );
    });

    test('nuvio_identity answers the scraper id and name, the settings as an '
        'object and the TMDB key, and nothing else of the snapshot', () {
      final host = _Host(const {
        'scraperId': 'repo#a',
        'scraperName': 'A',
        'settings': '{"apiKey":"x","dubbed":true}',
        'tmdbKey': 'KEY',
        'personWaiting': 'true',
        'mayStartChecks': 'true',
        'checkSource': 'nuvio:repo.invalid',
      });
      registerNuvioChannels(host);
      expect(jsonDecode(host.call('nuvio_identity', const {})! as String), {
        'scraperId': 'repo#a',
        'scraperName': 'A',
        'settings': {'apiKey': 'x', 'dubbed': true},
        'tmdbKey': 'KEY',
      });
    });

    test('settings that are absent, unreadable or no object are {}; absent '
        'text is empty', () {
      for (final settings in [null, 'not json', '[1,2]', '"text"', 'null']) {
        final host = _Host({'settings': ?settings});
        registerNuvioChannels(host);
        expect(jsonDecode(host.call('nuvio_identity', const {})! as String), {
          'scraperId': '',
          'scraperName': '',
          'settings': <String, Object?>{},
          'tmdbKey': '',
        }, reason: '$settings');
      }
    });

    test('nuvio_crypto answers NuvioCrypto, hex in and hex out', () {
      final host = _Host();
      registerNuvioChannels(host);
      expect(
        host.call('nuvio_crypto', {
          'op': 'digest',
          'alg': 'MD5',
          'data': '616263',
        }),
        '900150983cd24fb0d6963f7d28e17f72',
      );
      expect(
        host.call('nuvio_crypto', 'no object'),
        startsWith('__NUVIO_ERR__'),
      );
    });

    test("the DOM channels answer as v2's engine did, over one document "
        'store per slot', () {
      final host = _Host();
      registerNuvioChannels(host);
      final doc = host.call('nuvio_dom_load', {
        'html': '<div class="c"><a href="/x">x</a><b>y</b></div>',
      });
      expect(doc, 'd1');
      final links = jsonDecode(
        host.call('nuvio_dom_query', {
              'doc': doc,
              'context': null,
              'selector': 'a',
            })!
            as String,
      ) as List<Object?>;
      expect(links, ['n1']);
      expect(
        host.call('nuvio_dom_filter', {
          'doc': doc,
          'nodes': links,
          'selector': '[href]',
        }),
        '["n1"]',
      );
      expect(
        host.call('nuvio_dom_relation', {
          'doc': doc,
          'nodes': links,
          'kind': 'next',
          'selector': null,
        }),
        '["n2"]',
      );
      expect(
        jsonDecode(
          host.call('nuvio_dom_describe', {'doc': doc, 'nodes': links})!
              as String,
        ),
        [
          {
            'id': 'n1',
            'tag': 'a',
            'text': 'x',
            'attrs': {'href': '/x'},
          },
        ],
      );
      expect(
        host.call('nuvio_dom_tag', {
          'doc': doc,
          'nodes': ['n1', 'n2', 'n9'],
        }),
        '["a","b",""]',
      );
      expect(
        host.call('nuvio_dom_text', {
          'doc': doc,
          'nodes': ['n1', 'n2'],
        }),
        'xy',
      );
      expect(host.call('nuvio_dom_html', {'doc': doc, 'node': 'n1'}), 'x');
      expect(
        host.call('nuvio_dom_html', {'doc': doc, 'node': ''}),
        contains('<div class="c">'),
      );
      expect(
        host.call('nuvio_dom_attr', {'doc': doc, 'node': 'n1', 'name': 'href'}),
        '/x',
      );
      expect(
        host.call('nuvio_dom_attr', {'doc': doc, 'node': 'n1', 'name': 'no'}),
        '',
      );
      // Another slot's store holds none of this slot's pages.
      final other = _Host();
      registerNuvioChannels(other);
      expect(
        other.call('nuvio_dom_query', {
          'doc': doc,
          'context': null,
          'selector': 'a',
        }),
        '[]',
      );
    });

    test('a DOM channel past a cap throws, as an error with the reason and '
        'no stack, which the polyfill raises in JS', () {
      final host = _Host();
      registerNuvioChannels(host);
      expect(
        () => host.call('nuvio_dom_load', {
          'html': 'x' * (kNuvioHtmlBudgetLow + 1),
        }),
        throwsA(
          isA<JSError>()
              .having(
                (error) => error.message,
                'message',
                'cheerio.load refused: a page may be at most '
                    '$kNuvioHtmlBudgetLow characters',
              )
              .having((error) => error.stack, 'stack', isEmpty),
        ),
      );
      final doc = host.call('nuvio_dom_load', {'html': '<p>p</p>'});
      expect(
        () => host.call('nuvio_dom_query', {
          'doc': doc,
          'context': null,
          'selector': ' ' * (kNuvioMaxSelectorLength + 1),
        }),
        throwsA(isA<JSError>()),
      );
    });

    test("the snapshot's htmlBudget is the run's: its page cap is the budget "
        'under 10 MiB; absent, unreadable or not positive it is the low '
        "device's", () {
      for (final (budget, cap) in [
        (null, kNuvioHtmlBudgetLow),
        ('1000', 1000),
        ('$kNuvioHtmlBudgetHigh', kNuvioMaxPageLength),
        ('abc', kNuvioHtmlBudgetLow),
        ('0', kNuvioHtmlBudgetLow),
        ('-5', kNuvioHtmlBudgetLow),
        ('1.5', kNuvioHtmlBudgetLow),
        ('', kNuvioHtmlBudgetLow),
      ]) {
        final host = _Host({kNuvioHtmlBudgetKey: ?budget});
        registerNuvioChannels(host);
        expect(
          () => host.call('nuvio_dom_load', {'html': 'x' * (cap + 1)}),
          throwsA(
            isA<JSError>().having(
              (error) => error.message,
              'message',
              'cheerio.load refused: a page may be at most $cap characters',
            ),
          ),
          reason: '$budget',
        );
      }
      final host = _Host(const {kNuvioHtmlBudgetKey: '1000'});
      registerNuvioChannels(host);
      expect(host.call('nuvio_dom_load', {'html': 'x' * 1000}), 'd1');
      expect(
        () => host.call('nuvio_dom_load', {'html': 'y'}),
        throwsA(
          isA<JSError>().having(
            (error) => error.message,
            'message',
            'cheerio.load refused: a run may hold at most 1000 characters of '
                'pages',
          ),
        ),
      );
    });

    // The re-review's Minor: a budget past the high device's is the high
    // device's, so a snapshot can't lift the run's budgets out of reach.
    test("the snapshot's htmlBudget is at most the high device's", () {
      final host = _Host(const {kNuvioHtmlBudgetKey: '9223372036854775807'});
      registerNuvioChannels(host);
      final half = 'x' * (kNuvioHtmlBudgetHigh ~/ 2);
      host.call('nuvio_dom_load', {'html': half});
      host.call('nuvio_dom_load', {'html': half});
      expect(
        () => host.call('nuvio_dom_load', {'html': 'y'}),
        throwsA(
          isA<JSError>().having(
            (error) => error.message,
            'message',
            'cheerio.load refused: a run may hold at most '
                '$kNuvioHtmlBudgetHigh characters of pages',
          ),
        ),
      );
    });

    // Ruling 2E-42: an answer past the run's budget is the cap's error, as the
    // scraper sees it.
    test('a DOM answer past the run\'s budget throws the cap\'s error', () {
      final host = _Host(const {kNuvioHtmlBudgetKey: '1000'});
      registerNuvioChannels(host);
      final doc = host.call('nuvio_dom_load', {
        'html': '<p>${'\u00A0' * 900}</p>',
      });
      expect(
        () => host.call('nuvio_dom_html', {'doc': doc, 'node': ''}),
        throwsA(
          isA<JSError>()
              .having(
                (error) => error.message,
                'message',
                'a DOM answer may hold at most 1000 characters',
              )
              .having((error) => error.stack, 'stack', isEmpty),
        ),
      );
      expect(host.lines, isEmpty);
    });

    test("an error a DOM call meets that is no bad selector nor a cap is told "
        "by its type on the slot's warning path: a query answers [], and any "
        'other call throws it', () {
      final host = _Host();
      registerNuvioChannels(host);
      final doc = host.call('nuvio_dom_load', {'html': '<object>' * 200000});
      expect(
        host.call('nuvio_dom_query', {
          'doc': doc,
          'context': null,
          'selector': 'object:contains(x)',
        }),
        '[]',
      );
      expect(host.lines, [
        ('nuvio_dom_query failed (StackOverflowError)', true),
      ]);
      final outer = (jsonDecode(
        host.call('nuvio_dom_query', {
              'doc': doc,
              'context': null,
              'selector': 'object',
            })!
            as String,
      ) as List<Object?>).first;
      expect(
        () => host.call('nuvio_dom_text', {
          'doc': doc,
          'nodes': [outer],
        }),
        throwsA(
          isA<JSError>().having(
            (error) => error.message,
            'message',
            'nuvio_dom_text failed (StackOverflowError)',
          ),
        ),
      );
      expect(host.lines.last, (
        'nuvio_dom_text failed (StackOverflowError)',
        true,
      ));
    });

    test("nuvio_log writes the polyfill's line to the slot's console; a "
        'payload that is no text is its JSON', () {
      final host = _Host();
      registerNuvioChannels(host);
      expect(host.call('nuvio_log', 'WARN a line'), isNull);
      expect(host.call('nuvio_log', {'a': 1}), isNull);
      expect(host.lines, [('WARN a line', false), ('{"a":1}', false)]);
    });

    // Ruling 2E-60: the logs' redaction knows what a secret is called, not
    // what a run holds. Ruling 2E-69: a line goes to the console whole, with
    // the run's scrub as the console's first step on its window, before the
    // redaction and the cut. A settings text that is the DOM error's type
    // shows the warnings take the same step.
    test("every console line, the scraper's and the warnings, goes whole, "
        "with the run's scrub of its TMDB key and settings texts", () {
      const tmdbKey = '101112131415161718191a1b1c1d1e1f';
      final host = _Host({
        'tmdbKey': tmdbKey,
        'settings': jsonEncode({
          'debridKey': 's3cr3tDebrid',
          'type': 'StackOverflowError',
        }),
      });
      registerNuvioChannels(host);
      host
        ..call('nuvio_log', 'tmdb $tmdbKey')
        ..call('nuvio_log', {'debridKey': 's3cr3tDebrid'})
        ..call('nuvio_log', '${'x' * 995}$tmdbKey')
        ..call('nuvio_log', '${'x' * 990}${tmdbKey.substring(0, 20)}');
      final doc = host.call('nuvio_dom_load', {'html': '<object>' * 200000});
      host.call('nuvio_dom_query', {
        'doc': doc,
        'context': null,
        'selector': 'object:contains(x)',
      });
      final outer = (jsonDecode(
        host.call('nuvio_dom_query', {
              'doc': doc,
              'context': null,
              'selector': 'object',
            })!
            as String,
      ) as List<Object?>).first;
      expect(
        () => host.call('nuvio_dom_text', {
          'doc': doc,
          'nodes': [outer],
        }),
        throwsA(isA<JSError>()),
      );
      expect(host.lines, [
        ('tmdb $tmdbKey', false),
        ('{"debridKey":"s3cr3tDebrid"}', false),
        ('${'x' * 995}$tmdbKey', false),
        ('${'x' * 990}${tmdbKey.substring(0, 20)}', false),
        ('nuvio_dom_query failed (StackOverflowError)', true),
        ('nuvio_dom_text failed (StackOverflowError)', true),
      ]);
      // One scrub for the slot.
      expect(host.scrubs.toSet(), hasLength(1));
      // As the console runs it: on the window, before the redaction and the
      // cut.
      expect(
        [
          for (final (i, (line, _)) in host.lines.indexed)
            redactAndCut(line, max: 1000, scrub: host.scrubs[i]),
        ],
        [
          'tmdb <redacted>',
          '{"debridKey":"<redacted>"}',
          // The key is whole in what the scrub reads, 1,000 characters and
          // the longest secret's 32, though the cut falls inside it...
          '${'x' * 995}<reda',
          // ...and a key cut before it came is taken out by its start.
          '${'x' * 990}<redacted>',
          'nuvio_dom_query failed (<redacted>)',
          'nuvio_dom_text failed (<redacted>)',
        ],
      );
    });
  });

  group("the run's identity", () {
    const probe = r'''
      function getStreams() {
        return [{ url: 'https://x.invalid/', name: JSON.stringify([
          SCRAPER_ID, NUVIO_SCRAPER_ID, SCRAPER_SETTINGS.apiKey,
          SETTINGS.dubbed, settings.apiKey, NUVIO_SETTINGS === SCRAPER_SETTINGS,
          getScraperSetting('apiKey', 'fb'), getScraperSetting('none', 'fb'),
          TMDB_API_KEY, TMDB_KEY, process.env.TMDB_API_KEY,
          typeof __NV_ID__, Object.keys(SCRAPER_SETTINGS).length
        ]) }];
      }
      module.exports = { getStreams: getStreams };
    ''';

    test('the scraper id, its settings and the TMDB key reach the globals v2 '
        'set', () async {
      final rig = _rig();
      final answer = await rig.run(
        probe,
        preferences: const {
          'scraperId': 'repo#a',
          'scraperName': 'A',
          'settings': '{"apiKey":"x","dubbed":true}',
          'tmdbKey': 'KEY',
          'personWaiting': 'true',
        },
      );
      expect(jsonDecode(_nameOf(answer)), [
        'repo#a',
        'repo#a',
        'x',
        true,
        'x',
        true,
        'x',
        'fb',
        'KEY',
        'KEY',
        'KEY',
        'undefined',
        2,
      ]);
      expect(rig.warnings, isEmpty);
    });

    test('settings that are unreadable reach the scraper as {}', () async {
      final rig = _rig();
      final answer = await rig.run(
        probe,
        preferences: const {'scraperId': 's', 'settings': 'not json'},
      );
      expect(jsonDecode(_nameOf(answer)), [
        's',
        's',
        null,
        null,
        null,
        true,
        'fb',
        'fb',
        '',
        '',
        '',
        'undefined',
        0,
      ]);
    });
  });

  group('the scraper environment', () {
    // HDPod4u collects an episode's links by walking the headings after it
    // until the <hr> that closes the episode, checking `.get(0).tagName`.
    test('a node from get() has the tag name cheerio gives it', () async {
      final rig = _rig();
      final result = await rig.run(r'''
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
      final stream = _streamsOf(result).single;
      expect(stream.url, 'https://x//e1');
      expect(stream.name, 'hr|p:tag,hr:tag,p:tag|/e1');
    });

    // HDPod4u moves a search result onto the site's current domain with
    // `url.hostname = ...` and then fetches `url.toString()`. The hosts are
    // synthetic; the answer is Node's for the same script (node v24).
    test('URL setters change the address as the standard ones do', () async {
      final rig = _rig();
      final result = await rig.run(r'''
        function getStreams() {
          var u = new URL('https://new1.old.invalid/f1-the-movie/?id=a+b/c=');
          var parts = [u.href];
          u.hostname = new URL('https://new6.new.invalid/').hostname;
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
          parts.push(new URL('../y?z=1', 'https://a.invalid/b/c/d').href);
          parts.push(new URL('HTTPS://A.INVALID:443/X').href);
          parts.push(new URL('https://user:pw@a.invalid/').href);
          parts.push(new URL('\n https://A.invalid/x \t').href);
          return Promise.resolve([{ url: 'https://x/', name: parts.join('|') }]);
        }
        module.exports = { getStreams: getStreams };
      ''');
      expect(
        _nameOf(result),
        'https://new1.old.invalid/f1-the-movie/?id=a+b/c=|'
        'https://new6.new.invalid/f1-the-movie/?id=a+b/c=|'
        'https://new6.new.invalid|'
        '?p=1&q=2,null|new6.new.invalid:8080|new6.new.invalid|'
        'https://new6.new.invalid/a/c?p=1&q=2#top|https://a.invalid/b/y?z=1|'
        'https://a.invalid/X|https://user:pw@a.invalid/|https://a.invalid/x',
      );
    });

    test(':contains works from inside a scraper', () async {
      final rig = _rig();
      final result = await rig.run(r'''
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
      ''');
      expect(_nameOf(result), 'cards:1');
    });

    // Nuvio's fetch never rejects: a request that cannot be made resolves as
    // `{ok: false, status: 0}`. The canned main side answers it as 2E-5
    // will, `{__nuvioError: <label>}`.
    test('a request that cannot be made resolves as status 0', () async {
      final rig = _rig();
      final result = await rig.run(r'''
        function getStreams() {
          return fetch('http://127.0.0.1:1/nope').then(function (r) {
            return [{ url: 'https://x/', name: 'status:' + r.status + ':' + r.ok }];
          });
        }
        module.exports = { getStreams: getStreams };
      ''');
      expect(_nameOf(result), 'status:0:false');
    });

    group('against a server', () {
      const page = _Page(
        headers: {'content-type': 'text/html; charset=utf-8'},
        body: '<html><body>Just a moment...</body></html>',
      );

      // Nuvio's json() answers null for a body that is not JSON - a
      // Cloudflare page, an error page - and scrapers test for null.
      test('json() of a page that is not JSON is null', () async {
        final rig = _rig()..bridge.pages['https://site.invalid/api'] = page;
        final result = await rig.run(r'''
          function getStreams() {
            return fetch('https://site.invalid/api').then(function (r) { return r.json(); })
                .then(function (data) {
                  return [{ url: 'https://x/', name: 'json:' + data }];
                });
          }
          module.exports = { getStreams: getStreams };
        ''');
        expect(_nameOf(result), 'json:null');
      });

      // DVDReed and MarluMV copy the response headers with
      // `Object.fromEntries(response.headers)`.
      test(
        'headers and search params iterate as the standard ones do',
        () async {
          final rig = _rig()..bridge.pages['https://site.invalid/page'] = page;
          final result = await rig.run(r'''
            function getStreams() {
              return fetch('https://site.invalid/page').then(function (r) {
                var headers = Object.fromEntries(r.headers);
                var params = Object.fromEntries(new URLSearchParams('a=1&b=2'));
                var pairs = [];
                for (var pair of r.headers) { pairs.push(pair[0]); }
                return [{ url: 'https://x/', name: headers['content-type'] +
                    '|' + params.b + '|' + (pairs.indexOf('content-type') >= 0) }];
              });
            }
            module.exports = { getStreams: getStreams };
          ''');
          expect(_nameOf(result), 'text/html; charset=utf-8|2|true');
        },
      );
    });
  });

  group("a run's answers from the main side, as v2's engine settled them", () {
    test('a failure, `{__nuvioError}`, resolves fetch as v2 failed it: status '
        '0 with the label, and an XMLHttpRequest calls onerror', () async {
      final rig = _rig();
      rig.bridge.pages['https://down.invalid/'] = const _Failure('refused');
      final result = await rig.run(r'''
        function getStreams() {
          var viaXhr = new Promise(function (resolve) {
            var x = new XMLHttpRequest();
            x.onload = function () { resolve('onload:' + x.status); };
            x.onerror = function () { resolve('onerror:' + x.status); };
            x.open('GET', 'https://down.invalid/');
            x.send();
          });
          return fetch('https://down.invalid/').then(function (r) {
            return viaXhr.then(function (xhr) {
              return [{ url: 'https://x/', name: [r.status, r.ok, r.statusText,
                  r.url, xhr].join('|') }];
            });
          });
        }
        module.exports = { getStreams: getStreams };
      ''');
      expect(
        _nameOf(result),
        '0|false|refused|https://down.invalid/|onerror:0',
      );
    });

    test("a page's ok, redirected, url, status text and body are the "
        "answer's", () async {
      final rig = _rig();
      rig.bridge.pages['https://a.invalid/start'] = const _Page(
        status: 201,
        statusText: 'Created',
        url: 'https://b.invalid/end',
        redirected: true,
        body: 'héllo',
      );
      final result = await rig.run(r'''
        function getStreams() {
          return fetch('https://a.invalid/start', { method: 'post', body: 'x=1',
              headers: { 'X-A': 'b' } }).then(function (r) {
            return r.text().then(function (text) {
              return [{ url: 'https://x/', name: [r.ok, r.redirected, r.url,
                  r.status, r.statusText, text].join('|') }];
            });
          });
        }
        module.exports = { getStreams: getStreams };
      ''');
      expect(
        _nameOf(result),
        'true|true|https://b.invalid/end|201|Created|héllo',
      );
      final (channel, payload) = rig.bridge.calls.single;
      expect(channel, 'nuvio_fetch');
      expect(payload, {
        'id': 'f1',
        'url': 'https://a.invalid/start',
        'method': 'POST',
        'headers': {'X-A': 'b'},
        'body': 'x=1',
        'follow': true,
      });
    });

    test("Cloudflare.solve resolves the main side's headers, and rejects its "
        'error, either way it comes', () async {
      final rig = _rig();
      rig.bridge.solves
        ..['https://ok.invalid/'] = const {
          'Cookie': 'cf_clearance=c',
          'User-Agent': 'UA',
        }
        ..['https://no.invalid/'] = null;
      final result = await rig.run(r'''
        function getStreams() {
          function tryOne(url) {
            return Cloudflare.solve(url).then(
              function (h) { return h.Cookie + ';' + h['User-Agent']; },
              function (e) { return 'rejected:' + (e instanceof Error) + ':' + e.message; });
          }
          return Promise.all([tryOne('https://ok.invalid/'),
              tryOne('https://no.invalid/'), tryOne('https://gone.invalid/')])
            .then(function (all) { return [{ url: 'https://x/', name: all.join('|') }]; });
        }
        module.exports = { getStreams: getStreams };
      ''');
      expect(
        _nameOf(result),
        'cf_clearance=c;UA|rejected:true:Cloudflare check not cleared|'
        'rejected:true:Cloudflare check not cleared',
      );
    });
  });

  group('the channels from JS', () {
    test("crypto: CryptoJS, WebCrypto and require('crypto') answer known "
        'vectors', () async {
      final rig = _rig();
      final result = await rig.run(r'''
        async function getStreams() {
          var CryptoJS = require('crypto-js');
          var out = [
            CryptoJS.SHA256('abc').toString(),
            CryptoJS.MD5('abc').toString(CryptoJS.enc.Hex),
            CryptoJS.HmacSHA256('abc', 'key').toString(),
            CryptoJS.PBKDF2('password', 'salt', { keySize: 160 / 32, iterations: 2 }).toString(),
            // v2's CipherParams keeps Object's toString, so the OpenSSL text
            // is asked for by name.
            CryptoJS.AES.decrypt(CryptoJS.format.OpenSSL.stringify(
                CryptoJS.AES.encrypt('Hello Nuvio', 'pass')), 'pass')
                .toString(CryptoJS.enc.Utf8),
            require('crypto').createHash('md5').update('abc').digest('hex'),
            Buffer.from(await crypto.subtle.digest('SHA-1', new TextEncoder().encode('abc'))).toString('hex'),
            crypto.getRandomValues(new Uint8Array(8)).length,
            /^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/.test(crypto.randomUUID())
          ];
          return [{ url: 'https://x/', name: out.join('|') }];
        }
        module.exports = { getStreams: getStreams };
      ''');
      expect(_nameOf(result).split('|'), [
        'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad',
        '900150983cd24fb0d6963f7d28e17f72',
        '9c196e32dc0175f86f4b1cb89289d6619de6bee699e4c378e68309ed97a1a6ab',
        'ea6c014dc72d6f8ccd1ed92ace1d41f0d8de8957',
        'Hello Nuvio',
        '900150983cd24fb0d6963f7d28e17f72',
        'a9993e364706816aba3e25717850c26c9cd0d89d',
        '8',
        'true',
      ]);
    });

    test("console: the scraper's lines reach the pool's debug log under the "
        "console's limits", () async {
      final rig = _rig();
      await rig.run(r'''
        function getStreams() {
          console.log('a line', { b: 1 }, 2);
          console.warn('a warning');
          console.error('an error');
          console.info('see https://a.invalid/path?api_key=hunter2');
          console.log('x'.repeat(5000));
          return [];
        }
        module.exports = { getStreams: getStreams };
      ''');
      final lines = rig.debugLogs;
      expect(lines, hasLength(5));
      expect(lines[0], endsWith(': a line {"b":1} 2'));
      expect(lines[1], endsWith(': WARN a warning'));
      expect(lines[2], endsWith(': ERROR an error'));
      expect(lines[3], isNot(contains('hunter2')));
      expect(lines[4], endsWith('... [Truncated]'));
      expect(lines[4].length, lessThan(1200));
    });

    // Ruling 2E-60, the 2E-6 review's probe P2: the logs' redaction knows
    // names such as api_key, not a settings field named debridKey nor a bare
    // hex key, so the slot takes the run's secrets out of every line before
    // the pool's debug log, and so the app's exportable log, takes it.
    test("console: no line holds the run's TMDB key or a settings text, "
        "whole, as JSON, or cut off by the console's cut", () async {
      const tmdbKey = '101112131415161718191a1b1c1d1e1f';
      const hexKey = '202122232425262728292a2b2c2d2e2f';
      const password = r'pa"ss\w0rd';
      final rig = _rig();
      await rig.run(
        r'''
        function getStreams() {
          console.log('settings', SCRAPER_SETTINGS);
          console.log('tmdb', TMDB_API_KEY);
          console.log(JSON.stringify({ debridKey: 's3cr3tDebrid' }));
          console.warn('rd ' + SCRAPER_SETTINGS.nested.list[0]);
          console.error('password ' + JSON.stringify(SCRAPER_SETTINGS.password));
          console.log('x'.repeat(990) + TMDB_API_KEY);
          console.log('pin ' + SCRAPER_SETTINGS.pin);
          return [];
        }
        module.exports = { getStreams: getStreams };
      ''',
        preferences: {
          'scraperId': 'parity',
          'scraperName': 'Parity',
          'tmdbKey': tmdbKey,
          'settings': jsonEncode({
            'debridKey': 's3cr3tDebrid',
            'nested': {
              'list': [hexKey, 7, true],
            },
            'password': password,
            'pin': 'abc',
          }),
        },
      );
      final lines = rig.debugLogs;
      expect(lines, hasLength(7));
      final quoted = jsonEncode(password);
      for (final secret in [
        tmdbKey,
        's3cr3tDebrid',
        hexKey,
        password,
        quoted.substring(1, quoted.length - 1),
      ]) {
        expect(lines.where((line) => line.contains(secret)), isEmpty);
      }
      expect(lines[0], contains('"debridKey":"<redacted>"'));
      expect(lines[0], contains('"list":["<redacted>",7,true]'));
      // A text under 4 characters stays.
      expect(lines[0], contains('"pin":"abc"'));
      expect(lines[1], endsWith(': tmdb <redacted>'));
      expect(lines[2], endsWith(': {"debridKey":"<redacted>"}'));
      expect(lines[3], endsWith(': WARN rd <redacted>'));
      expect(lines[4], endsWith(': ERROR password "<redacted>"'));
      // Not the key's first ten characters, where the console's cut fell.
      expect(lines[5], endsWith(': ${'x' * 990}<redacted>... [Truncated]'));
      expect(lines[6], endsWith(': pin abc'));
    });

    // Ruling 2E-65 (1), as Ruling 2E-69 settles it: the run's scrub reads
    // the console's whole window and cuts nothing, so the redaction still
    // reads a long line whole. A run always has a secret (the TMDB key falls
    // back to the build's), and round 4's scrub cut every long line to 1,000
    // characters and the longest secret: a quoted credential running past
    // that lost the closing quote the redaction's pattern needs, and the
    // re-check found 383 characters of a token in the log.
    test("console: a quoted credential running past 1,000 characters is "
        "redacted by the console's rules, with the run's secrets", () async {
      const tmdbKey = '101112131415161718191a1b1c1d1e1f';
      const debridKey = '202122232425262728292a2b2c2d2e2f';
      final rig = _rig();
      await rig.run(
        r'''
        function getStreams() {
          var token = '{"access_token":"ya29.' + 'Ab3'.repeat(300) + '"}';
          console.log('x'.repeat(600) + token);
          console.log(TMDB_API_KEY + ' ' + SCRAPER_SETTINGS.debridKey + ' ' +
            'x'.repeat(512) + token);
          return [];
        }
        module.exports = { getStreams: getStreams };
      ''',
        preferences: {
          'scraperId': 'parity',
          'scraperName': 'Parity',
          'tmdbKey': tmdbKey,
          'settings': jsonEncode({'debridKey': debridKey}),
        },
      );
      final lines = rig.debugLogs;
      expect(lines, hasLength(2));
      expect(
        lines[0],
        endsWith(': ${'x' * 600}{"access_token":"<redacted>"}... [Truncated]'),
      );
      expect(
        lines[1],
        endsWith(
          ': <redacted> <redacted> ${'x' * 512}'
          '{"access_token":"<redacted>"}... [Truncated]',
        ),
      );
      expect(lines.where((line) => line.contains('Ab3')), isEmpty);
    });

    // Ruling 2E-69: the scrub runs before the console's redaction, on the
    // whole window, and replaces only whole secrets, so a run secret the
    // redaction would split is taken out whole first. The redaction's value
    // stops at a quote, a comma and the like, and the tail it left behind
    // reached the log.
    test("console: a run secret the console's redaction would split is taken "
        'out whole, with no part of it left', () async {
      const password = r'pa"ss\w0rd';
      final rig = _rig();
      await rig.run(
        r'''
        function getStreams() {
          console.log(JSON.stringify({ password: SCRAPER_SETTINGS.password }));
          console.log('login password=' + SCRAPER_SETTINGS.login + ' done');
          return [];
        }
        module.exports = { getStreams: getStreams };
      ''',
        preferences: {
          'scraperId': 'parity',
          'scraperName': 'Parity',
          'tmdbKey': '101112131415161718191a1b1c1d1e1f',
          'settings': jsonEncode({'password': password, 'login': 'abc,defgh'}),
        },
      );
      final lines = rig.debugLogs;
      expect(lines, hasLength(2));
      expect(lines[0], endsWith(': {"password":"<redacted>"}'));
      expect(lines[1], endsWith(': login password=<redacted> done'));
      // No part of either secret, as it is or as JSON writes it: no four
      // characters of it in a row.
      final quoted = jsonEncode(password);
      for (final secret in [
        password,
        quoted.substring(1, quoted.length - 1),
        'abc,defgh',
      ]) {
        for (var i = 0; i + 4 <= secret.length; i++) {
          final part = secret.substring(i, i + 4);
          expect(
            lines.where((line) => line.contains(part)),
            isEmpty,
            reason: part,
          );
        }
      }
    });

    // Ruling 2E-70, re-check 5's five shapes: the scrub runs before the
    // redaction, so its placeholder sits inside the addresses the redaction
    // reads. The address pattern reads through it, and a secret that splits
    // an address's `://`, a URL-valued setting, takes the rest of the address
    // with it. Each line is logged cut to its host, as with no run secrets.
    test('console: an address holding a run secret is cut to its host, as '
        'with no run secrets, and no run secret is left', () async {
      const scraper = r"""
        function getStreams() {
          var s = SCRAPER_SETTINGS;
          console.log('GET https://cdn.example.net/u/' + s.debridKey +
            '/s/7f3a9c1e5b2d4f60/master.m3u8?sig=Zq8xR2mN5pL1vT7w');
          console.log('GET https://api.debrid.example/v4/magnet/upload' +
            '?agent=nuvio&apikey=' + s.debridKey + '&magnets[]=magnet:?xt=' +
            'urn:btih:0123456789abcdef0123456789abcdef01234567' +
            '&dn=Some.Movie.2024.1080p');
          console.log('GET https://' + s.cometHost + '/' +
            btoa(JSON.stringify({ debridApiKey: 'RD-1234567890' })) +
            '/stream/movie/tt0111161.json');
          console.log('fetching ' + s.proxyUrl +
            '/s/7f3a9c1e5b2d4f60aa/index.m3u8?sig=Zq8xR2mN5pL1vT7w&e=1731600000');
          console.log('GET https://alice:' + s.password + '@media.example.org' +
            '/library/sections/1/all?X-Plex-Client-Identifier=abc123def456');
          return [];
        }
        module.exports = { getStreams: getStreams };
      """;
      const settings = {
        'debridKey': '202122232425262728292a2b2c2d2e2f',
        'cometHost': 'comet.example.org',
        'proxyUrl': 'https://proxy.example.net',
        'password': 'hunter2pass',
      };
      final rig = _rig();
      await rig.run(
        scraper,
        preferences: {
          'scraperId': 'parity',
          'scraperName': 'Parity',
          'tmdbKey': '101112131415161718191a1b1c1d1e1f',
          'settings': jsonEncode(settings),
        },
      );
      expect(rig.debugLogs, [
        endsWith(': GET https://cdn.example.net/…'),
        endsWith(': GET https://api.debrid.example/…'),
        endsWith(': GET https://<redacted>/…'),
        endsWith(': fetching <redacted>'),
        endsWith(': GET https://media.example.org/…'),
      ]);
      // No run secret, and nothing of an address past its host.
      for (final text in [
        ...settings.values,
        'proxy.example.net',
        '7f3a9c1e5b2d4f60',
        'Zq8xR2mN5pL1vT7w',
        'urn:btih',
        'eyJkZWJy',
        'abc123def456',
        'alice',
      ]) {
        expect(
          rig.debugLogs.where((line) => line.contains(text)),
          isEmpty,
          reason: text,
        );
      }
    });

    // Ruling 2E-75, re-check 6's table: a settings text that is, or sits
    // inside, a credential's name or a scheme word. The scrub takes it out
    // first, and the placeholder then stands for the name or the word, so
    // the value still goes.
    test("console: a settings text that is a credential's name or a scheme "
        'word lets no value through', () async {
      for (final (setting, line, value) in [
        (
          'token',
          '{"access_token":"ya29.SECRETVALUE12345","expires_in":3600}',
          'SECRETVALUE12345',
        ),
        ('token', 'token=SECRETVALUE12345', 'SECRETVALUE12345'),
        ('password', 'password=hunter2xyz', 'hunter2xyz'),
        ('secret', 'client_secret=SECRETVALUE12345', 'SECRETVALUE12345'),
        (
          'Bearer',
          'Authorization: Bearer SECRETVALUE12345abcdef',
          'SECRETVALUE12345',
        ),
        (
          'Basic',
          'Authorization: Basic dXNlcjpzM2NyM3RwYXNzd29yZA==',
          'dXNlcjpz',
        ),
        (
          'alice123',
          '{"token_alice123":"SECRETVALUE12345"}',
          'SECRETVALUE12345',
        ),
        (
          'mysite',
          'mysite_cookie=SESSION123456789; other=1',
          'SESSION123456789',
        ),
        ('mysite', 'X-mysite-Cookie: SESSION123456789', 'SESSION123456789'),
        (
          'mysite',
          'mysiteCookies: a=SESSION123456789; b=SESSION987654321',
          'SESSION987654321',
        ),
        // A settings text as a value, just before a credential's name.
        ('alice123', 'user=alice123 password = hunter2xyz', 'hunter2xyz'),
        (
          'alice123',
          'user=alice123 access_token: SECRETVALUE12345',
          'SECRETVALUE12345',
        ),
        // Re-check 7's and 8's rows (Rulings 2E-85 and 2E-88).
        ...kRecheck7Rows,
      ]) {
        // One rig at a time: each has a database of its own.
        final rig = _Rig(cache: false);
        final List<String> debugLogs;
        try {
          await rig.run(
            '''
            function getStreams() {
              console.log(${jsonEncode(line)});
              return [];
            }
            module.exports = { getStreams: getStreams };
          ''',
            preferences: {
              'scraperId': 'parity',
              'scraperName': 'Parity',
              'settings': jsonEncode({'v': setting}),
            },
          );
          debugLogs = [...rig.debugLogs];
        } finally {
          await rig.close();
        }
        expect(debugLogs, hasLength(1), reason: line);
        final logged = debugLogs.single;
        expect(logged, contains(kRedactedPlaceholder), reason: line);
        expect(logged, isNot(contains(value)), reason: '$setting: $logged');
        expect(
          logged.substring(logged.indexOf(': ') + 2),
          isNot(contains(setting)),
          reason: '$setting: $logged',
        );
      }
    });

    // The same ruling: the console decides on HTML from the whole line, so
    // a page whose marker lies past 1,000 characters is still left out.
    test('console: HTML whose marker lies past 1,000 characters is left out, '
        "with the run's secrets", () async {
      final rig = _rig();
      await rig.run(
        r'''
        function getStreams() {
          var items = [];
          for (var i = 0; i < 4000; i++) {
            items.push('<li class="r"><a href="/t/' + i + '">Title ' + i +
              '</a></li>');
          }
          console.log('<ul>' + items.join('') + '</ul></div>');
          console.log('<!-- ' + 'license text '.repeat(200) + ' -->\n' +
            '<!DOCTYPE html><html><body><div>x</div></body></html>');
          return [];
        }
        module.exports = { getStreams: getStreams };
      ''',
        preferences: {
          'scraperId': 'parity',
          'scraperName': 'Parity',
          'tmdbKey': '101112131415161718191a1b1c1d1e1f',
          'settings': jsonEncode({
            'debridKey': '202122232425262728292a2b2c2d2e2f',
          }),
        },
      );
      expect(rig.debugLogs, [
        endsWith(': [HTML Content Omitted - Length: 201795]'),
        endsWith(': [HTML Content Omitted - Length: 2663]'),
      ]);
    });

    // Re-check 8 (Ruling 2E-88), as a scraper writes it: a setting or the
    // TMDB key, a header's name that ends in a scheme word, and a token the
    // scrub cannot know, as console.log's arguments, which the console joins
    // with a space; and the same name glued, then ` =` and a value.
    test('console: a header name ending in a scheme word, after a setting or '
        'the TMDB key, lets no token through', () async {
      const tmdbKey = '101112131415161718191a1b1c1d1e1f';
      final rig = _rig();
      await rig.run(
        r'''
        function getStreams() {
          var user = SCRAPER_SETTINGS.user;
          var token = '9a8b7c6d5e4f3a2b1c0d';
          console.log(user, 'X-Plex-Token', token);
          console.log(TMDB_API_KEY, 'X-Plex-Token', token);
          console.log(user + ' xy.Basic =' + 'SECRETVALUE12345');
          return [];
        }
        module.exports = { getStreams: getStreams };
      ''',
        preferences: {
          'scraperId': 'parity',
          'scraperName': 'Parity',
          'tmdbKey': tmdbKey,
          'settings': jsonEncode({'user': 'alice123'}),
        },
      );
      expect(rig.debugLogs, [
        endsWith(': <redacted> X-Plex-Token <redacted>'),
        endsWith(': <redacted> X-Plex-Token <redacted>'),
        endsWith(': <redacted> xy.Basic <redacted>'),
      ]);
    });

    test("__nuvio_result is v2's, and goes nowhere: the wrapper's answer "
        'stands', () async {
      final rig = _rig();
      final result = await rig.run(r'''
        function getStreams() {
          __nuvio_result(JSON.stringify({ streams: [{ url: 'https://y/', name: 'old' }] }));
          return [{ url: 'https://x/', name: typeof __nuvio_result }];
        }
        module.exports = { getStreams: getStreams };
      ''');
      expect(_nameOf(result), 'function');
      expect(rig.warnings, isEmpty);
    });

    test('a cap error reaches the scraper as an Error with the reason, and no '
        'Dart in its stack', () async {
      final rig = _rig();
      final result = await rig.run(r'''
        function getStreams() {
          try {
            cheerio.load('x'.repeat(10 * 1024 * 1024 + 1));
            return [{ url: 'https://x/', name: 'loaded' }];
          } catch (e) {
            return [{ url: 'https://x/', name: [e instanceof Error, e.message,
                String(e.stack || '').indexOf('.dart') >= 0].join('|') }];
          }
        }
        module.exports = { getStreams: getStreams };
      ''');
      expect(
        _nameOf(result),
        'true|cheerio.load refused: a page may be at most '
        '$kNuvioHtmlBudgetLow characters|false',
      );
    });

    // Ruling 2E-34's M3: v2's shell ran `module` and `exports` as top-level
    // vars, so they were the global object's too.
    test('module and exports are on the global object, as v2 had them, from '
        "the scraper's first line", () async {
      final rig = _rig();
      final result = await rig.run(r'''
        var seen = [this.module === module, globalThis.module === module,
            window.exports === exports, typeof globalThis.exports];
        module.exports = { getStreams: function () {
          return [{ url: 'https://x/', name: seen.join('|') + '|' +
              (globalThis.module === module) }];
        } };
      ''');
      expect(_nameOf(result), 'true|true|true|object|true');
    });
  });

  // Review Focus 4: a global, a timer, localStorage, a patched prototype or a
  // page from one run is absent from the next. Each run has a slot of its own,
  // and the second loads the scraper from the bytecode cache.
  test('two runs of one scraper in two fresh slots share nothing', () async {
    final rig = _rig(cache: true);
    final first = await rig.run(
      _stateful,
      args: const ['first', 'movie', null, null],
      preferences: const {'scraperId': 'parity', 'settings': '{"run":1}'},
    );
    expect(_nameOf(first), 'first|run:1|pending:1|doc:d1');
    // The first load's compiled wrapper is written before the second load.
    await rig.eventually(
      () => rig.cacheFiles().any((name) => name.endsWith('.qbc')),
    );
    expect(rig.pool.debugCacheWritesStarted, 1);
    final second = await rig.run(
      _stateful,
      args: const ['second', 'movie', null, null],
      preferences: const {'scraperId': 'parity', 'settings': '{"run":2}'},
    );
    expect(
      _nameOf(second),
      'second|run:2|pending:0|global:undefined|storage:null|timer:false|'
      'patch:undefined|page:[]',
    );
    // The second load ran the cached bytes: it compiled nothing to write.
    expect(rig.pool.debugCacheWritesStarted, 1);
    expect(rig.warnings, isEmpty);
  });

  group('Review Focus 2: a runaway or hostile scraper', () {
    test('an endless loop ends ExtensionTimedOut at its deadline, and the '
        'worker answers the next slot', () async {
      final rig = _rig();
      final watch = Stopwatch()..start();
      await expectLater(
        rig.run(
          'function getStreams() { for (;;) {} }\n'
          'module.exports = { getStreams: getStreams };',
          budget: const Duration(seconds: 1),
          timeout: const Duration(seconds: 5),
        ),
        throwsA(isA<ExtensionTimedOut>()),
      );
      expect(watch.elapsed, lessThan(const Duration(seconds: 4)));
      expect(watch.elapsed, greaterThan(const Duration(milliseconds: 900)));
      final next = await rig.run(
        "function getStreams() { return [{ url: 'https://x/', name: 'next' }]; }\n"
        'module.exports = { getStreams: getStreams };',
      );
      expect(_nameOf(next), 'next');
      expect(rig.isolates, hasLength(1));
      expect(rig.reports, isEmpty);
    });

    test('CryptoJS.PBKDF2 at 1,000,000 iterations throws in JS, and the '
        "scraper's catch sees it", () async {
      final rig = _rig();
      final result = await rig.run(r'''
        function getStreams() {
          try {
            CryptoJS.PBKDF2('p', 's', { iterations: 1000000 });
            return [{ url: 'https://x/', name: 'derived' }];
          } catch (e) {
            return [{ url: 'https://x/', name: 'caught:' + (e instanceof Error) + ':' + e.message }];
          }
        }
        module.exports = { getStreams: getStreams };
      ''');
      expect(_nameOf(result), 'caught:true:pbkdf2 iterations are over 100000');
    });

    test('a 12 MiB cheerio.load throws', () async {
      final rig = _rig();
      final result = await rig.run(
        preferences: const {
          'scraperId': 'parity',
          kNuvioHtmlBudgetKey: '16777216',
        },
        r'''
        function getStreams() {
          var page = '<p>' + 'x'.repeat(12 * 1024 * 1024) + '</p>';
          try {
            cheerio.load(page);
            return [{ url: 'https://x/', name: 'loaded' }];
          } catch (e) {
            return [{ url: 'https://x/', name: 'caught:' + e.message }];
          }
        }
        module.exports = { getStreams: getStreams };
      ''',
      );
      expect(
        _nameOf(result),
        'caught:cheerio.load refused: a page may be at most '
        '$kNuvioMaxPageLength characters',
      );
    });

    test('65 loads throw at the 65th', () async {
      final rig = _rig();
      final result = await rig.run(r'''
        function getStreams() {
          for (var i = 0; i < 70; i++) {
            try {
              cheerio.load('<p>' + i + '</p>');
            } catch (e) {
              return [{ url: 'https://x/', name: 'threw at load ' + (i + 1) + ': ' + e.message }];
            }
          }
          return [{ url: 'https://x/', name: 'never threw' }];
        }
        module.exports = { getStreams: getStreams };
      ''');
      expect(
        _nameOf(result),
        'threw at load 65: cheerio.load refused: a run may hold at most 64 '
        'pages',
      );
    });

    test('a 10,000-deep recursion ends RangeError, typed', () async {
      final rig = _rig();
      const recurse =
          'function deep(n) { return n === 0 ? 0 : 1 + deep(n - 1); }\n';
      final caught = await rig.run(
        '$recurse'
        'function getStreams() {\n'
        '  try { deep(10000); return []; }\n'
        "  catch (e) { return [{ url: 'https://x/', name: "
        "(e instanceof RangeError) + ':' + e.message }]; }\n"
        '}\n'
        'module.exports = { getStreams: getStreams };',
      );
      expect(_nameOf(caught), 'true:Maximum call stack size exceeded');
      final uncaught = await rig.run(
        '$recurse'
        'function getStreams() { return deep(10000); }\n'
        'module.exports = { getStreams: getStreams };',
      );
      expect(
        uncaught,
        isA<NuvioErrorAnswer>().having(
          (answer) => answer.message,
          'message',
          'Maximum call stack size exceeded',
        ),
      );
      expect(rig.isolates, hasLength(1));
      expect(rig.reports, isEmpty);
    });

    // Rulings 2E-27 and 2E-31: a page whose parse would hold the worker for
    // minutes (500 KB of nested <div>) ends at the real cap of 3 s, as an
    // Error in JS, within a second past it as the scraper times it, and the
    // same worker answers the next run.
    test('100,000 nested <div> at cheerio.load end at the real 3 s cap, '
        'typed, and the worker answers the next run', () async {
      final rig = _rig();
      final result = await rig.run(r'''
        function getStreams() {
          var start = Date.now();
          try {
            cheerio.load('<div>'.repeat(100000));
            return [{ url: 'https://x/', name: 'loaded' }];
          } catch (e) {
            return [{ url: 'https://x/',
                name: 'caught:' + e.message + '|' + (Date.now() - start) }];
          }
        }
        module.exports = { getStreams: getStreams };
      ''');
      final [caught, took] = _nameOf(result).split('|');
      expect(caught, 'caught:a DOM call may take at most 3 s');
      expect(int.parse(took), inInclusiveRange(3000, 3999));
      final next = await rig.run(
        "function getStreams() { return [{ url: 'https://x/', name: 'next' }]; }\n"
        'module.exports = { getStreams: getStreams };',
      );
      expect(_nameOf(next), 'next');
      expect(rig.isolates, hasLength(1));
      expect(rig.reports, isEmpty);
    });

    test('a selector over the cap throws in JS', () async {
      final rig = _rig();
      final result = await rig.run(r'''
        function getStreams() {
          var $ = cheerio.load('<p>p</p>');
          try {
            $('['.repeat(4096));
            return [{ url: 'https://x/', name: 'matched' }];
          } catch (e) {
            return [{ url: 'https://x/', name: 'caught:' + e.message }];
          }
        }
        module.exports = { getStreams: getStreams };
      ''');
      expect(
        _nameOf(result),
        'caught:a selector may be at most $kNuvioMaxSelectorLength characters',
      );
    });
  });

  // v2's step 4 (`integration_test/checks/nuvio_stremio_checks_test.dart`):
  // a scraper's own 5 s timer waits while the run waits 8 s on a check.
  test("the run clock: a scraper's 5 s timer, in a run held 8 s, fires after "
      'the release', () async {
    final rig = _rig();
    rig.bridge.pages['https://slow.invalid/'] = const _Page(
      holdFor: Duration(seconds: 8),
    );
    final watch = Stopwatch()..start();
    final result = await rig.run(
      r'''
        function getStreams() {
          var order = [];
          var timer = new Promise(function (resolve) {
            setTimeout(function () { order.push('timer'); resolve(); }, 5000);
          });
          var page = fetch('https://slow.invalid/').then(function (r) {
            order.push('fetch:' + r.status);
          });
          return Promise.all([timer, page]).then(function () {
            return [{ url: 'https://x/', name: order.join(',') }];
          });
        }
        module.exports = { getStreams: getStreams };
      ''',
      budget: const Duration(seconds: 20),
      timeout: const Duration(seconds: 40),
    );
    expect(_nameOf(result), 'fetch:200,timer');
    // 8 s held, then what was left of the 5 s.
    expect(watch.elapsed, greaterThan(const Duration(seconds: 12)));
    expect(rig.bridge.holds, [true, false]);
  });

  group('the envelopes', () {
    test('a syntax error fails the load, ExtensionFailed', () async {
      final rig = _rig();
      await expectLater(
        rig.run('function getStreams( {'),
        throwsA(isA<ExtensionFailed>()),
      );
    });

    test('a throw at the top level fails the load, ExtensionFailed', () async {
      final rig = _rig();
      await expectLater(
        rig.run("throw new Error('boom at the top');"),
        throwsA(
          isA<ExtensionFailed>().having(
            (failure) => failure.message,
            'message',
            contains('boom at the top'),
          ),
        ),
      );
    });

    test('no getStreams answers {error}', () async {
      final rig = _rig();
      final answer = await rig.run('module.exports = { other: 1 };');
      expect(
        answer,
        isA<NuvioErrorAnswer>().having(
          (answer) => answer.message,
          'message',
          'getStreams not found',
        ),
      );
    });

    test('a scraper with no onSettings answers {layout: []}', () async {
      final rig = _rig();
      final answer = await rig.run(
        'module.exports = { getStreams: function () { return []; } };',
        export: 'settings',
      );
      expect(
        answer,
        isA<NuvioLayoutAnswer>().having(
          (answer) => answer.layout,
          'layout',
          isEmpty,
        ),
      );
    });

    test("onSettings's layout, from module.exports or globalThis, and its "
        'error', () async {
      final rig = _rig();
      final layout = await rig.run(r'''
        module.exports = { onSettings: async function () {
          return [{ type: 'toggle', key: 'dubbed', label: 'Dubbed' }];
        } };
      ''', export: 'settings');
      expect((layout! as NuvioLayoutAnswer).layout.single.key, 'dubbed');
      final global = await rig.run(
        "globalThis.onSettings = function () { return null; };",
        export: 'settings',
      );
      expect((global! as NuvioLayoutAnswer).layout, isEmpty);
      final failed = await rig.run(
        "module.exports = { onSettings: function () { throw new Error('no form'); } };",
        export: 'settings',
      );
      expect((failed! as NuvioErrorAnswer).message, 'no form');
    });

    test("getStreams from globalThis, its throw as {error}, and v2's "
        'argument rules', () async {
      final rig = _rig();
      const reporter = r'''
        globalThis.getStreams = function (tmdbId, mediaType, season, episode) {
          return [{ url: 'https://x/', name: [typeof tmdbId, tmdbId, mediaType,
              typeof season, season, typeof episode, episode, arguments.length].join('|') }];
        };
      ''';
      expect(
        _nameOf(await rig.run(reporter, args: const ['603', 'tv', 2, 5])),
        'string|603|tv|number|2|number|5|4',
      );
      expect(
        _nameOf(
          await rig.run(reporter, args: const ['603', 'movie', null, null]),
        ),
        'string|603|movie|undefined||undefined||4',
      );
      final thrown = await rig.run(
        "module.exports = { getStreams: function () { throw 'plain'; } };",
      );
      expect((thrown! as NuvioErrorAnswer).message, 'plain');
      final empty = await rig.run(
        'module.exports = { getStreams: async function () { return null; } };',
      );
      expect(_streamsOf(empty), isEmpty);
    });
  });

  group('the wrapper', () {
    test('its top level only assigns the installer: the scraper runs when '
        'the install script calls it', () async {
      final rig = _rig();
      const ns = 'nv_0123456789ab';
      final wrapper = buildNuvioWrapper(
        'globalThis.ran = (globalThis.ran || 0) + 1;\n'
        'module.exports = { getStreams: function () { return []; } };',
        namespace: ns,
      );
      expect(
        wrapper,
        startsWith('globalThis["__nvInstall_$ns"] = function () {'),
      );
      expect(wrapper.trimRight(), endsWith('};'));
      final slot = await rig.pool.openSlot(
        _scraper('w'),
        JsSlotKind.nuvio,
        preferences: const {},
      );
      addTearDown(() => rig.pool.closeSlot(slot));
      // Loaded under another namespace, no install script finds it.
      await rig.pool.evalIn(slot, 'elsewhere', wrapper);
      await rig.pool.evalIn(slot, 'probe', _probe(ns));
      expect(await rig.call(slot, 'probe', 'state'), {
        'ran': 0,
        'installer': 'function',
        'exports': 'undefined',
      });
      await rig.pool.evalIn(slot, ns, wrapper);
      expect(await rig.call(slot, 'probe', 'state'), {
        'ran': 1,
        'installer': 'undefined',
        'exports': 'object',
      });
    });

    test('scrapers are wrapped in the CommonJS shell Nuvio uses, inside the '
        'installer', () {
      final wrapped = buildNuvioWrapper('var a = 1;', namespace: 'nv_x');
      expect(wrapped, contains('var module = { exports: {} };'));
      expect(wrapped, contains('var exports = module.exports;'));
      expect(wrapped, contains('(function() {\nvar a = 1;\n})();'));
      expect(wrapped.trim(), endsWith('};'));
    });

    test("a scraper's namespace is nv_ and 12 hex of its id's SHA-1", () {
      ExtensionId nuvio(String id) => ExtensionId(ExtensionSystem.nuvio, id);
      expect(
        nuvioNamespaceOf(nuvio('abcdef012345/4khdpod')),
        'nv_09e864cf2546',
      );
      expect(
        nuvioNamespaceOf(nuvio('abcdef012345/4KHDPod')),
        'nv_3c3e362de936',
      );
      expect(nuvioNamespaceOf(nuvio('0123456789ab/a')), 'nv_878958496465');
      expect(
        nuvioNamespaceOf(nuvio('0123456789ab/a')),
        nuvioNamespaceOf(nuvio('0123456789ab/a')),
      );
      expect(
        nuvioNamespaceOf(nuvio('x' * 5000)),
        matches(RegExp(r'^nv_[0-9a-f]{12}$')),
      );
    });
  });
}

// -- Scripts -------------------------------------------------------------------

/// A scraper whose run with the id `first` leaves a global, a `localStorage`
/// item, a timer still pending, an `Array.prototype` patch and a page behind,
/// and whose run with any other id looks for each of them, past the time the
/// first run's timer was due. Each run names the settings it was given.
const _stateful = r'''
  function getStreams(tmdbId) {
    if (tmdbId === 'first') {
      globalThis.leaked = 'first';
      localStorage.setItem('run', 'first');
      setTimeout(function () { globalThis.timerRan = true; }, 300);
      Array.prototype.leaked = function () { return 'patched'; };
      var $ = cheerio.load('<p>first</p>');
      return [{ url: 'https://x.invalid/', name: 'first|run:' +
          SCRAPER_SETTINGS.run + '|pending:' + __nuvio_tick() + '|doc:' +
          $.__docId }];
    }
    var pendingAtStart = __nuvio_tick();
    return new Promise(function (resolve) {
      setTimeout(function () {
        resolve([{ url: 'https://x.invalid/', name: [
          'second',
          'run:' + SCRAPER_SETTINGS.run,
          'pending:' + pendingAtStart,
          'global:' + typeof globalThis.leaked,
          'storage:' + localStorage.getItem('run'),
          'timer:' + (globalThis.timerRan === true),
          'patch:' + typeof [].leaked,
          'page:' + sendMessage('nuvio_dom_query',
              JSON.stringify({ doc: 'd1', context: null, selector: 'p' }))
        ].join('|') }]);
      }, 600);
    });
  }
  module.exports = { getStreams: getStreams };
''';

/// Namespace `probe`, which reports what the realm holds of namespace [ns].
String _probe(String ns) =>
    '''
globalThis.probe = {
  state: function (cb) {
    cb({
      ran: globalThis.ran || 0,
      installer: typeof globalThis["__nvInstall_$ns"],
      exports: typeof globalThis["$ns"]
    });
  }
};
''';

// -- Answers --------------------------------------------------------------------

/// The streams [answer] holds.
List<NuvioStream> _streamsOf(Object? answer) {
  expect(answer, isA<NuvioStreamsAnswer>());
  return (answer! as NuvioStreamsAnswer).streams;
}

/// The name of the one stream [answer] holds.
String _nameOf(Object? answer) => _streamsOf(answer).single.name!;

// -- A pool on real workers ----------------------------------------------------

ExtensionId _scraper(String name) =>
    ExtensionId(ExtensionSystem.nuvio, '0123456789ab/$name');

_Rig _rig({bool cache = false}) {
  final rig = _Rig(cache: cache);
  addTearDown(rig.close);
  return rig;
}

final class _Rig {
  _Rig({required bool cache})
    : scheduler = LaneScheduler(
        limits: const LaneLimits(js: 4, cloudstream: 1, http: 4),
      ),
      _cacheDir = cache
          ? Directory.systemTemp.createTempSync('nuvio_env')
          : null {
    final cacheDir = _cacheDir;
    bridge = _CannedBridge(
      http: _NoHttp(),
      clearance: _NoClearance(),
      data: ExtensionDataStore(_db),
    );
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
      bridge: bridge,
      failures: ExtensionFailureStore(_db),
      reportError: (worker, error, stack) => reports.add(worker),
      log: (line, {warning = false}) {
        if (warning) warnings.add(line);
      },
      debugLog: debugLogs.add,
      cache: cacheDir == null ? null : JsBytecodeCache(cacheDir),
      clock: const Clock(),
      spawnWorker: _spawn,
    );
  }

  final _db = AppDatabase.memory();
  final LaneScheduler scheduler;
  late final _CannedBridge bridge;
  late final JsPool pool;

  /// The bytecode cache's folder, when the rig has one.
  final Directory? _cacheDir;
  final reports = <String>[];
  final warnings = <String>[];

  /// The scrapers' console lines, as the pool's debug log took them.
  final debugLogs = <String>[];
  final isolates = <Isolate>[];

  Future<Isolate> _spawn(
    SendPort events, {
    required SendPort onExit,
    required SendPort onError,
    required String debugName,
  }) async {
    final isolate = await Isolate.spawn(
      jsWorkerMain,
      events,
      onExit: onExit,
      onError: onError,
      errorsAreFatal: true,
      debugName: debugName,
    );
    isolates.add(isolate);
    return isolate;
  }

  /// One run of [code], as a runtime's: a fresh slot opened with
  /// [preferences], the scraper loaded through its wrapper under its
  /// namespace, [export] called with [args] and parsed by `parseNuvioRun`,
  /// and the slot closed.
  Future<Object?> run(
    String code, {
    String export = 'run',
    List<Object?>? args,
    Map<String, String> preferences = const {
      'scraperId': 'parity',
      'scraperName': 'Parity',
    },
    Duration budget = const Duration(seconds: 20),
    Duration? timeout,
  }) async {
    final scraper = _scraper('parity');
    final namespace = nuvioNamespaceOf(scraper);
    final slot = await pool.openSlot(
      scraper,
      JsSlotKind.nuvio,
      preferences: preferences,
    );
    try {
      await pool.evalIn(
        slot,
        namespace,
        buildNuvioWrapper(code, namespace: namespace),
      );
      return await pool.invoke(
        slot,
        namespace,
        export,
        args ?? (export == 'run' ? const ['1', 'movie', null, null] : const []),
        priority: CallPriority.sources,
        scope: CallScope(),
        budget: budget,
        timeout: timeout ?? budget + const Duration(seconds: 10),
        parse: parseNuvioRun,
      );
    } finally {
      await pool.closeSlot(slot);
    }
  }

  /// The names of the files in the bytecode cache's folder.
  List<String> cacheFiles() => [
    for (final file in _cacheDir?.listSync() ?? const <FileSystemEntity>[])
      file.uri.pathSegments.last,
  ];

  Future<void> eventually(
    bool Function() done, {
    Duration within = const Duration(seconds: 10),
  }) async {
    final watch = Stopwatch()..start();
    while (!done()) {
      if (watch.elapsed > within) fail('it never happened');
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
  }

  Future<Object?> call(JsSlotRef slot, String namespace, String export) =>
      pool.invoke(
        slot,
        namespace,
        export,
        const [],
        priority: CallPriority.onScreen,
        scope: CallScope(),
      );

  Future<void> close() async {
    await pool.close();
    await scheduler.close();
    await _db.close();
    final dir = _cacheDir;
    if (dir != null && dir.existsSync()) dir.deleteSync(recursive: true);
  }
}

/// What the canned main side answers a `nuvio_fetch` of an address with.
sealed class _Answer {
  const _Answer();
}

/// A page, as v2's engine answered one: `{ok, status, statusText, url,
/// redirected, headers, body}`, the body as bytes the worker decodes. With
/// [holdFor] the run's clock is held that long first, as around a check.
final class _Page extends _Answer {
  const _Page({
    this.status = 200,
    this.statusText = 'OK',
    this.url,
    this.redirected = false,
    this.headers = const {},
    this.body = '',
    this.holdFor,
  });

  final int status;
  final String statusText;
  final String? url;
  final bool redirected;
  final Map<String, String> headers;
  final String body;
  final Duration? holdFor;
}

/// A request that could not be made, as 2E-5 answers one:
/// `{__nuvioError: <label>}`.
final class _Failure extends _Answer {
  const _Failure(this.label);

  final String label;
}

/// The real bridge, whose `nuvio` slots answer from [pages] and [solves]
/// as v2's engine did, recording every forwarded call and every hold.
final class _CannedBridge extends MainBridge {
  _CannedBridge({
    required super.http,
    required super.clearance,
    required super.data,
  });

  /// The answers to `nuvio_fetch`, by address. An address with none fails
  /// as a dead host does.
  final pages = <String, _Answer>{};

  /// The answers to `nuvio_cf_solve`, by address: the headers, or null for
  /// the error, sent as an error. An address with none is answered
  /// `{__nuvioError}`.
  final solves = <String, Map<String, String>?>{};

  /// Every forwarded call: its channel and payload.
  final calls = <(String, Map<String, Object?>)>[];

  /// Every hold and release the slots made of their run clock.
  final holds = <bool>[];

  @override
  BridgeSlot attach(
    ExtensionId owner, {
    required JsSlotKind kind,
    required Map<String, String> preferences,
    required void Function(BridgeReply reply) reply,
    required void Function({required bool held}) holdClock,
  }) {
    final slot = super.attach(
      owner,
      kind: kind,
      preferences: preferences,
      reply: reply,
      holdClock: holdClock,
    );
    if (kind != JsSlotKind.nuvio) return slot;
    return _CannedSlot(slot, this, reply, ({required bool held}) {
      holds.add(held);
      holdClock(held: held);
    });
  }
}

/// A `nuvio` slot's bridge slot, the real one's install script, answering
/// from its bridge's canned answers.
final class _CannedSlot implements BridgeSlot {
  _CannedSlot(this._slot, this._bridge, this._reply, this._holdClock);

  final BridgeSlot _slot;
  final _CannedBridge _bridge;
  final void Function(BridgeReply reply) _reply;
  final void Function({required bool held}) _holdClock;

  @override
  ExtensionId get owner => _slot.owner;

  @override
  String installScript(String namespace) => _slot.installScript(namespace);

  @override
  void Function() openCall(
    String namespace,
    String export, {
    bool background = false,
  }) => _slot.openCall(namespace, export, background: background);

  @override
  Future<void> handle(BridgeCall call) async {
    _bridge.calls.add((call.channel, call.payload));
    if (call.payload['id'] is! String) return;
    final url = call.payload['url'];
    switch (call.channel) {
      case 'nuvio_fetch':
        switch (_bridge.pages[url] ?? const _Failure('connection refused')) {
          case _Failure(:final label):
            _reply(BridgeReply(call.bridgeId, value: {'__nuvioError': label}));
          case final _Page page:
            final hold = page.holdFor;
            if (hold != null) {
              _holdClock(held: true);
              await Future<void>.delayed(hold);
            }
            _reply(
              BridgeReply(
                call.bridgeId,
                value: {
                  'ok': page.status >= 200 && page.status < 300,
                  'status': page.status,
                  'statusText': page.statusText,
                  'url': page.url ?? url,
                  'redirected': page.redirected,
                  'headers': page.headers,
                  'body': '',
                },
                bytes: TransferableTypedData.fromList([utf8.encode(page.body)]),
              ),
            );
            if (hold != null) _holdClock(held: false);
        }
      case 'nuvio_cf_solve':
        if (!_bridge.solves.containsKey(url)) {
          _reply(
            BridgeReply(
              call.bridgeId,
              value: const {'__nuvioError': 'Cloudflare check not cleared'},
            ),
          );
        } else if (_bridge.solves[url] case final headers?) {
          _reply(BridgeReply(call.bridgeId, value: headers));
        } else {
          _reply(
            BridgeReply(call.bridgeId, error: 'Cloudflare check not cleared'),
          );
        }
    }
  }

  @override
  void close() => _slot.close();
}

/// A slot's channel host, with no slot: what its channels registered, its
/// snapshot, and its console's lines.
final class _Host implements NuvioChannelHost {
  _Host([this.snapshot = const {}]);

  @override
  final Map<String, String> snapshot;

  final channels = <String, Object? Function(Object? payload)>{};
  final lines = <(String, bool)>[];

  /// The scrub each line of [lines] came with.
  final scrubs = <String Function(String text)?>[];

  @override
  void sync(String channel, Object? Function(Object? payload) handler) =>
      channels[channel] = handler;

  @override
  void console(
    String line, {
    bool warning = false,
    String Function(String text)? scrub,
  }) {
    lines.add((line, warning));
    scrubs.add(scrub);
  }

  /// [channel]'s answer to [payload], as flutter_js_ng hands a payload: the
  /// JSON the script sent, decoded.
  Object? call(String channel, Object? payload) =>
      channels[channel]!(jsonDecode(jsonEncode(payload)));
}

final class _NoHttp implements ExtensionHttp {
  @override
  Future<ExtensionHttpResponse> send(
    ExtensionHttpRequest request, {
    required CallScope scope,
  }) => throw const ExtensionHttpException('no HTTP in these tests');
}

final class _NoClearance implements ClearanceAccess {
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
  }) async => null;
}
