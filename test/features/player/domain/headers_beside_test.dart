// What goes along with a request for a file beside a video: its subtitles, or
// its licence.
//
// `Clearance.instance` is the process's, so the test of the time before it is
// set up comes first.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart' show MockClient;
import 'package:sky_core/sky_core.dart' show StreamResult;
import 'package:skystream/core/network/clearance/clearance.dart';
import 'package:skystream/core/network/clearance/clearance_solver.dart';
import 'package:skystream/core/network/clearance/clearance_store.dart';
import 'package:skystream/core/network/clearance/site_keys.dart';
import 'package:skystream/core/services/local_proxy_service.dart';
import 'package:skystream/features/player/domain/clear_key.dart'
    show fetchClearKeys;
import 'package:skystream/features/player/domain/stream_resolver.dart'
    show headersBeside, playbackHeaders;

/// What an extension sets for whoever asks, and what signs in.
const _open = {
  'User-Agent': 'UA',
  'Referer': 'https://a.example/',
  'Origin': 'https://a.example',
  'X-Site': 'a',
};
const _signIn = {'Cookie': 'sid=1', 'Authorization': 'Basic x'};
const _all = {..._open, ..._signIn};

StreamResult _video(String url, {Map<String, String> headers = _all}) =>
    StreamResult(url: url, source: 'S', headers: headers);

Map<String, String> _beside(
  String to, {
  String video = 'https://cdn.a.example/x.mp4',
  bool signIn = false,
}) => headersBeside(_video(video), Uri.parse(to), signIn: signIn);

void main() {
  test("before the clearance is set up the sign-in stays on the video's own "
      'host', () {
    expect(
      Clearance.instance.isReady,
      isFalse,
      reason: 'this test runs before the rest set the clearance up',
    );
    expect(_beside('https://cdn.a.example/en.vtt'), _all);
    expect(_beside('https://subs.a.example/en.vtt'), _open);
    expect(_beside('https://b.example/en.vtt'), _open);
  });

  group('once it is', () {
    const agent = 'ClearedAgent/1.0';
    final siteKeys = SiteKeys.parse(
      File('assets/clearance/public_suffix_list.dat').readAsStringSync(),
    );
    late ClearanceStore store;

    /// The person passed [site]'s check.
    void passed(String site) => store.recordSolve(
      site,
      cookies: [StoredCookie(name: 'passed', value: site, domain: '.$site')],
      agent: agent,
      url: 'https://$site/',
    );

    setUp(() {
      store = ClearanceStore();
      Clearance.instance.debugUse(
        store: store,
        siteKeys: siteKeys,
        solver: ClearanceSolver(store: store, siteKeys: siteKeys),
      );
    });

    test("the sign-in goes to every host of the video's site, and to no other "
        'site', () {
      expect(_beside('https://subs.a.example/en.vtt'), _all);
      expect(_beside('https://b.example/en.vtt'), _open);
      // The player reads a link without the spaces around it.
      expect(
        _beside('https://a.example/en.vtt', video: ' https://a.example/x '),
        _all,
      );
      // A torrent is on no site.
      expect(_beside('https://b.example/en.vtt', video: 'magnet:?a'), _open);
    });

    test("a site check's Secure cookie stays off plain http, whoever put it "
        "there and wherever it goes; the extension's own go along", () {
      store.recordSolve(
        'b.example',
        cookies: const [
          StoredCookie(
            name: 'cf_clearance',
            value: 'good',
            domain: '.b.example',
            secure: true,
          ),
        ],
        agent: agent,
        url: 'https://b.example/',
      );
      Map<String, String> sent(String url, String cookies) =>
          playbackHeaders(_video(url, headers: {'cookie': cookies}));
      const both = 'sid=1; cf_clearance=good;q; t=2';
      for (final (url, cookies) in [
        ('https://b.example/x.mp4', 'sid=1; cf_clearance=good; t=2'),
        ('http://b.example/x.mp4', 'sid=1; q; t=2'),
        // Another of its hosts, which an extension hands it to.
        ('https://cdn.other.example/x.mp4', both),
        ('http://cdn.other.example/x.mp4', 'sid=1; q; t=2'),
      ]) {
        final headers = sent(url, both);
        expect(headers['cookie'] ?? headers['Cookie'], cookies, reason: url);
      }
      final none = sent('http://b.example/x.mp4', 'cf_clearance=good');
      expect(none.keys.map((name) => name.toLowerCase()), ['user-agent']);
      // Of the same name, but not the check's.
      expect(
        sent('http://b.example/x.mp4', 'cf_clearance=mine')['cookie'],
        'cf_clearance=mine',
      );
    });

    test('it goes over a connection as safe as the video had', () {
      const safe = 'https://a.example/x.mp4';
      const open = 'http://a.example/x.mp4';
      expect(_beside('http://a.example/en.vtt', video: safe), _open);
      expect(_beside('http://a.example/en.vtt', video: open), _all);
      expect(_beside('https://a.example/en.vtt', video: open), _all);
    });

    test('however the extension spelled it', () {
      final video = _video(
        'https://a.example/x.mp4',
        headers: const {
          'user-agent': 'UA',
          'cookie': 'sid=1',
          'AUTHORIZATION': 'Basic x',
        },
      );
      expect(headersBeside(video, Uri.parse('https://b.example/en.vtt')), {
        'user-agent': 'UA',
      });
      expect(
        headersBeside(video, Uri.parse('https://a.example/en.vtt')),
        video.headers,
      );
    });

    test('under any name an extension gives it', () {
      const named = {
        'X-Emby-Token': '1',
        'X-EMBY-AUTHORIZATION': '1',
        'X-Session-Id': '1',
        'Client-Secret': '1',
        'X-Password': '1',
        'X-Credential': '1',
        'x-jwt-assertion': '1',
        'X-Api-Key': '1',
        'apikey': '1',
        'api_key': '1',
      };
      const all = {..._open, ...named};
      final video = _video('https://a.example/x.mp4', headers: all);
      for (final (to, signIn, headers) in [
        ('https://subs.a.example/en.vtt', false, all),
        ('http://a.example/en.vtt', false, _open),
        ('https://b.example/en.vtt', false, _open),
        ('https://lic.example/get', true, all),
      ]) {
        expect(
          headersBeside(video, Uri.parse(to), signIn: signIn),
          headers,
          reason: to,
        );
      }
    });

    test("a clearance goes to its own site alone, the video's too", () {
      passed('a.example');
      passed('b.example');
      String? cookie(String to) => _beside(to)['Cookie'];
      expect(cookie('https://subs.a.example/x'), 'sid=1; passed=a.example');
      expect(cookie('https://b.example/x'), 'passed=b.example');
      expect(cookie('https://c.example/x'), isNull);
      // Over http it is the extension's own that stays behind.
      expect(cookie('http://a.example/x'), 'passed=a.example');
    });

    // It holds only under the agent it was earned with.
    test("a clearance brings its own agent, whatever the video's is", () {
      passed('b.example');
      for (final headers in const [
        <String, String>{},
        {'User-Agent': 'UA'},
        {'user-agent': 'UA'},
      ]) {
        final video = _video('https://a.example/x.mp4', headers: headers);
        expect(
          headersBeside(video, Uri.parse('https://subs.b.example/en.vtt')),
          {'Cookie': 'passed=b.example', 'User-Agent': agent},
        );
        expect(
          headersBeside(video, Uri.parse('https://c.example/en.vtt')),
          playbackHeaders(video),
        );
      }
    });

    test('and only where its cookies go', () {
      store.recordSolve(
        'b.example',
        cookies: const [
          StoredCookie(
            name: 'passed',
            value: 'b',
            domain: '.b.example',
            path: '/app',
          ),
        ],
        agent: agent,
        url: 'https://b.example/app',
      );
      expect(_beside('https://b.example/app/x')['User-Agent'], agent);
      expect(_beside('https://b.example/x')['User-Agent'], 'UA');
    });

    test("the video's agent is its clearance's, on a site without one too", () {
      passed('a.example');
      final video = _video('https://a.example/x.mp4', headers: const {});
      final agents = {
        for (final host in ['a.example', 'b.example'])
          headersBeside(video, Uri.parse('https://$host/x'))['User-Agent'],
      };
      expect(agents, {agent});
    });

    test('a licence server gets the sign-in wherever it is, but no clearance '
        'other than its own', () {
      passed('a.example');
      const licence = 'http://lic.example/get';
      expect(_beside(licence, signIn: true), _all);
      passed('lic.example');
      expect(_beside(licence, signIn: true), {
        ..._all,
        'User-Agent': agent,
        'Cookie': 'sid=1; passed=lic.example',
      });
    });

    test(
      "the app's own request for a ClearKey licence goes out with that",
      () async {
        passed('a.example');
        passed('lic.example');
        final sent = <Map<String, String>>[];
        await fetchClearKeys(
          const StreamResult(
            url: 'https://a.example/x.mpd',
            source: 'S',
            headers: _all,
            licenseUrl: 'https://lic.example/clearkey',
          ),
          client: MockClient((request) async {
            sent.add(request.headers);
            return http.Response('{}', 200);
          }),
        );
        expect(sent.single, {
          ..._all,
          'User-Agent': agent,
          'Cookie': 'sid=1; passed=lic.example',
        });
      },
    );

    group("one of the app's own proxies", () {
      final proxy = LocalProxyService.instance;
      setUpAll(proxy.startServer);
      tearDownAll(proxy.shutdown);

      test('counts as what it stands for, in front of either of the two', () {
        const film = 'https://a.example/x.mp4';
        for (final video in [film, proxy.getProxyUrl(film)]) {
          for (final (to, headers) in [
            ('https://subs.a.example/en.vtt', _all),
            ('https://b.example/en.vtt', _open),
          ]) {
            expect(_beside(to, video: video), headers);
            expect(_beside(proxy.getProxyUrl(to), video: video), headers);
          }
        }
      });

      // It is the app's own text: which sites its parts are on is not known.
      test('a playlist an extension wrote is on the site of no subtitle', () {
        final playlist = proxy.serveM3u8('#EXTM3U');
        final to = proxy.getProxyUrl('https://b.example/en.vtt');
        expect(Uri.parse(to).host, Uri.parse(playlist).host);
        expect(_beside(to, video: playlist), _open);
      });
    });
  });
}
