// A plugin's special addresses (plan 2D-12, facts §4.6): what the worker reads
// from each (`parseSkyStreamAddress`), and how the main isolate resolves it
// through the app's StreamAddresses with the site's clearance
// (`resolveSkyStreamAddress`). An address that will not decode or resolve is
// kept as the plugin gave it, as v2's `_resolveMagicUrl` kept it.
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_extensions/sky_extensions.dart';
import 'package:sky_extensions/src/skystream/special_addresses.dart';

import 'skystream_rig.dart';

String _b64(String text) => base64.encode(utf8.encode(text));

void main() {
  group('what the worker reads', () {
    test('an ordinary address is plain', () {
      expect(
        parseSkyStreamAddress('https://cdn.test/a.m3u8', null),
        isA<SkyStreamPlainAddress>(),
      );
    });

    test('magic_m3u8 carries its playlist, decoded; one that will not decode '
        'is plain', () {
      final playlist = parseSkyStreamAddress(
        'magic_m3u8:${_b64('#EXTM3U\n#EXT-X-ENDLIST')}',
        null,
      );
      expect(
        playlist,
        isA<SkyStreamInlinePlaylist>().having(
          (a) => a.playlist,
          'playlist',
          '#EXTM3U\n#EXT-X-ENDLIST',
        ),
      );
      expect(
        parseSkyStreamAddress('magic_m3u8:!!!', null),
        isA<SkyStreamPlainAddress>(),
      );
    });

    test("MAGIC_PROXY_v1 and MAGIC_PROXY: proxy their address with the entry's "
        'headers, and no rules', () {
      final headers = {'Referer': 'https://site.test/'};
      for (final prefix in ['MAGIC_PROXY_v1', 'MAGIC_PROXY:']) {
        final address = parseSkyStreamAddress(
          '$prefix${_b64('https://cdn.test/v')}',
          headers,
        ) as SkyStreamProxiedAddress;
        expect(address.url, 'https://cdn.test/v');
        expect(address.headers, headers);
        expect(address.rules, isNull);
        expect(address.original, '$prefix${_b64('https://cdn.test/v')}');
      }
    });

    test("MAGIC_PROXY_v2 takes its own headers, or else the entry's, and its "
        'options as rules', () {
      final entry = {'Referer': 'https://entry.test/'};
      final own = parseSkyStreamAddress(
        'MAGIC_PROXY_v2${_b64(jsonEncode({
          'url': 'https://cdn.test/m',
          'headers': {'Origin': 'https://site.test'},
          'options': {
            'mirrorHosts': ['a.test', 7],
            'keepCookies': ['hd'],
            'referer': 'https://site.test/',
          },
        }))}',
        entry,
      ) as SkyStreamProxiedAddress;
      expect(own.url, 'https://cdn.test/m');
      expect(own.headers, {'Origin': 'https://site.test'});
      expect(own.rules!.mirrorHosts, ['a.test', '7']);
      expect(own.rules!.keepCookies, ['hd']);
      expect(own.rules!.referer, 'https://site.test/');
      final bare = parseSkyStreamAddress(
        'MAGIC_PROXY_v2${_b64(jsonEncode({'url': 'https://cdn.test/n', 'options': <String, Object?>{}}))}',
        entry,
      ) as SkyStreamProxiedAddress;
      expect(bare.headers, entry);
      expect(bare.rules, isNotNull, reason: 'empty options are still rules');
      expect(bare.rules!.mirrorHosts, isEmpty);
      final none = parseSkyStreamAddress(
        'MAGIC_PROXY_v2${_b64(jsonEncode({'url': 'https://cdn.test/o'}))}',
        null,
      ) as SkyStreamProxiedAddress;
      expect(none.headers, isNull);
      expect(none.rules, isNull);
    });

    test('a MAGIC_PROXY address that will not decode is plain', () {
      for (final address in [
        'MAGIC_PROXY_v1!!',
        'MAGIC_PROXY_v2${_b64('not json')}',
        'MAGIC_PROXY_v2${_b64('[1]')}',
        'MAGIC_PROXY_v2${_b64(jsonEncode({'url': 3}))}',
        'MAGIC_PROXY_v2${_b64(jsonEncode({'url': 'u', 'options': 'x'}))}',
        'MAGIC_PROXY_v2${_b64(jsonEncode({
          'url': 'u',
          'options': {'mirrorHosts': 'a.test'},
        }))}',
        'MAGIC_PROXY_v2${_b64(jsonEncode({
          'url': 'u',
          'headers': {'A': 1},
        }))}',
      ]) {
        expect(
          parseSkyStreamAddress(address, null),
          isA<SkyStreamPlainAddress>(),
          reason: address,
        );
      }
    });
  });

  group('how the main isolate resolves it', () {
    late FakeStreamAddresses addresses;
    late FakeClearance clearance;

    setUp(() {
      addresses = FakeStreamAddresses();
      clearance = FakeClearance()
        ..cookies['site.test'] = {'cf_clearance': 'abc', 'hd': 'on'};
    });

    Future<String> resolve(SkyStreamAddress address, {String? mainUrl}) =>
        resolveSkyStreamAddress(
          address,
          addresses: addresses,
          clearance: clearance,
          mainUrl: mainUrl,
        );

    test('a plain address is itself, and a playlist is served', () async {
      expect(
        await resolve(const SkyStreamPlainAddress('https://cdn.test/a')),
        'https://cdn.test/a',
      );
      expect(
        await resolve(const SkyStreamInlinePlaylist('magic_m3u8:x', '#EXTM3U')),
        'http://127.0.0.1:9/1.m3u8',
      );
      expect(addresses.playlists, ['#EXTM3U']);
    });

    test("a proxied address carries its own site's clearance merged into its "
        "headers, and the clearance's cookie names", () async {
      const rules = ProxyRules(keepCookies: ['x']);
      final url = await resolve(
        const SkyStreamProxiedAddress(
          'MAGIC_PROXY_v2...',
          url: 'https://site.test/m',
          headers: {'Cookie': 'cf_clearance=old; s=1', 'User-Agent': 'Own'},
          rules: rules,
        ),
        mainUrl: 'https://site.test',
      );
      expect(url, 'http://127.0.0.1:9/proxy/1');
      final proxied = addresses.proxied.single;
      expect(proxied.url, 'https://site.test/m');
      expect(proxied.headers, {
        'User-Agent': 'Own',
        'Cookie': 'cf_clearance=abc; s=1; hd=on',
      });
      expect(proxied.rules, same(rules));
      expect(proxied.clearanceCookies, ['cf_clearance', 'hd']);
    });

    test("the plugin's site keeps its cookies when the stream is on another, "
        "and the stream has its own site's", () async {
      clearance.cookies['cdn.test'] = {'cdn': '1'};
      for (final (url, cookie, names) in [
        ('https://cdn.test/m', 'cdn=1', ['cdn']),
        ('https://far.test/m', null, <String>[]),
      ]) {
        addresses.proxied.clear();
        await resolve(
          SkyStreamProxiedAddress('MAGIC_PROXY_v1...', url: url),
          mainUrl: 'https://site.test',
        );
        final proxied = addresses.proxied.single;
        expect(proxied.headers['Cookie'], cookie, reason: url);
        expect(proxied.clearanceCookies, names, reason: url);
      }
    });

    test("the plugin's options take its site's cookies along: all to a mirror "
        'host, those it keeps to any other, and none for https alone over '
        'http', () async {
      clearance
        ..cookies['cdn.test'] = {'hd': 'cdn'}
        ..secure.add('cf_clearance');
      const mirror = ProxyRules(mirrorHosts: ['mirror.test']);
      const keep = ProxyRules(keepCookies: ['hd', 'none']);
      for (final (url, rules, cookie, names) in [
        (
          'https://s1.mirror.test/m',
          mirror,
          's=1; cf_clearance=abc; hd=on',
          ['cf_clearance', 'hd'],
        ),
        ('http://mirror.test/m', mirror, 's=1; hd=on', ['hd']),
        ('https://far.test/m', mirror, 's=1; hd=plugin', <String>[]),
        ('https://far.test/m', keep, 's=1; hd=on', ['hd']),
        // The stream's own site counts more.
        ('https://cdn.test/m', keep, 's=1; hd=cdn', ['hd']),
      ]) {
        addresses.proxied.clear();
        await resolve(
          SkyStreamProxiedAddress(
            'MAGIC_PROXY_v2...',
            url: url,
            headers: const {'cookie': 's=1; hd=plugin'},
            rules: rules,
          ),
          mainUrl: 'https://site.test',
        );
        final proxied = addresses.proxied.single;
        final reason = '$url, ${rules.mirrorHosts}';
        expect(
          proxied.headers.entries
              .where((header) => header.key.toLowerCase() == 'cookie')
              .single
              .value
              .split('; ')
              .toSet(),
          cookie.split('; ').toSet(),
          reason: reason,
        );
        expect(proxied.clearanceCookies, names, reason: reason);
      }
    });

    test('a stream has the agent the plugin names, else the one its own site '
        "or the plugin's was cleared with", () async {
      clearance.secure.addAll(['cf_clearance', 'hd']);
      Future<Map<String, String>> headersOf(
        Map<String, String>? headers,
        String mainUrl,
      ) async {
        addresses.proxied.clear();
        await resolve(
          SkyStreamProxiedAddress(
            'MAGIC_PROXY_v1...',
            url: 'http://cdn.test/m',
            headers: headers,
          ),
          mainUrl: mainUrl,
        );
        return addresses.proxied.single.headers;
      }

      // The site is cleared over https alone, however the plugin writes it.
      for (final site in ['https://site.test', 'http://site.test']) {
        expect(await headersOf(null, site), {
          'User-Agent': FakeClearance.agent,
        }, reason: site);
      }
      expect(await headersOf({'user-agent': 'Own'}, 'https://site.test'), {
        'user-agent': 'Own',
      });
      expect(await headersOf(null, 'https://other.test'), isEmpty);
    });

    test('a cookie for https alone goes to no stream over http, and to one '
        'over https whatever the plugin writes for its site', () async {
      clearance.secure.add('cf_clearance');
      for (final mainUrl in ['https://site.test', 'http://site.test']) {
        for (final (url, names) in [
          ('https://site.test/m', ['cf_clearance', 'hd']),
          ('http://site.test/m', ['hd']),
        ]) {
          addresses.proxied.clear();
          await resolve(
            SkyStreamProxiedAddress('MAGIC_PROXY_v1...', url: url),
            mainUrl: mainUrl,
          );
          final reason = '$url of $mainUrl';
          final proxied = addresses.proxied.single;
          expect(proxied.clearanceCookies, names, reason: reason);
          expect(
            proxied.headers['Cookie'],
            [for (final n in names) '$n=${n == 'hd' ? 'on' : 'abc'}']
                .join('; '),
            reason: reason,
          );
        }
      }
    });

    test('with no clearance, no base URL, or a base URL that is no address, '
        'the headers go as they are and no cookie is named', () async {
      for (final mainUrl in ['https://other.test', '', '::not an address']) {
        addresses.proxied.clear();
        await resolve(
          const SkyStreamProxiedAddress(
            'MAGIC_PROXY_v1...',
            url: 'https://cdn.test/v',
            headers: {'Referer': 'https://other.test/'},
          ),
          mainUrl: mainUrl,
        );
        expect(addresses.proxied.single.headers, {
          'Referer': 'https://other.test/',
        }, reason: mainUrl);
        expect(addresses.proxied.single.clearanceCookies, isEmpty);
      }
      addresses.proxied.clear();
      await resolve(
        const SkyStreamProxiedAddress(
          'MAGIC_PROXY:...',
          url: 'https://cdn.test/w',
        ),
        mainUrl: 'https://other.test',
      );
      expect(addresses.proxied.single.headers, isEmpty);
    });

    test(
      "a proxied address whose plugin's base URL cannot be read, or that the "
      'proxy fails, is kept as it was',
      () async {
        const address = SkyStreamProxiedAddress(
          'MAGIC_PROXY_v1kept',
          url: 'https://cdn.test/v',
        );
        expect(await resolve(address), 'MAGIC_PROXY_v1kept');
        expect(addresses.proxied, isEmpty);
        final failing = _FailingAddresses();
        expect(
          await resolveSkyStreamAddress(
            address,
            addresses: failing,
            clearance: clearance,
            mainUrl: 'https://site.test',
          ),
          'MAGIC_PROXY_v1kept',
        );
        expect(
          await resolveSkyStreamAddress(
            const SkyStreamInlinePlaylist('magic_m3u8:kept', '#EXTM3U'),
            addresses: failing,
            clearance: clearance,
            mainUrl: null,
          ),
          'magic_m3u8:kept',
        );
      },
    );

    test('an address that would not decode, or would not resolve, is warned '
        "of by its error's type, never by the address, and is kept", () async {
      final lines = <String>[];
      const undecodable = 'MAGIC_PROXY_v2not base64: https://secret.test/x';
      final decoded = parseSkyStreamAddress(undecodable, null);
      expect(
        await resolveSkyStreamAddress(
          decoded,
          addresses: addresses,
          clearance: clearance,
          mainUrl: 'https://site.test',
          warn: lines.add,
        ),
        undecodable,
      );
      expect(
        await resolveSkyStreamAddress(
          const SkyStreamProxiedAddress(
            'MAGIC_PROXY_v1kept',
            url: 'https://secret.test/v',
          ),
          addresses: _FailingAddresses(),
          clearance: clearance,
          mainUrl: 'https://site.test',
          warn: lines.add,
        ),
        'MAGIC_PROXY_v1kept',
      );
      expect(lines, [
        'a stream address would not decode (FormatException); it is kept as '
            'given',
        'a stream address would not resolve (StateError); it is kept as given',
      ]);
      // An ordinary address is no failure.
      await resolveSkyStreamAddress(
        parseSkyStreamAddress('https://cdn.test/a', null),
        addresses: addresses,
        clearance: clearance,
        mainUrl: 'https://site.test',
        warn: lines.add,
      );
      expect(lines, hasLength(2));
    });

    // The final review's P3: v2 failed every proxied address of a plugin
    // whose site could not be read, and kept it as given, as this does.
    test('a proxied address kept because its site could not be read is '
        'warned of, never by the address', () async {
      final lines = <String>[];
      expect(
        await resolveSkyStreamAddress(
          const SkyStreamProxiedAddress(
            'MAGIC_PROXY_v1kept',
            url: 'https://secret.test/v',
          ),
          addresses: addresses,
          clearance: clearance,
          mainUrl: null,
          warn: lines.add,
        ),
        'MAGIC_PROXY_v1kept',
      );
      expect(addresses.proxied, isEmpty);
      expect(lines, [
        "a proxied stream address is kept as given: the plugin's base URL is "
            'not text',
      ]);
    });

    test("the clearance's cookie names come from its Cookie header for no "
        'headers of the plugin', () {
      expect(
        clearanceCookieNames(clearance, Uri.parse('https://site.test/x')),
        ['cf_clearance', 'hd'],
      );
      expect(
        clearanceCookieNames(clearance, Uri.parse('https://other.test/')),
        isEmpty,
      );
    });
  });
}

final class _FailingAddresses implements StreamAddresses {
  @override
  Future<String> proxy(
    String url, {
    Map<String, String> headers = const {},
    ProxyRules? rules,
    List<String> clearanceCookies = const [],
  }) async => throw StateError('the proxy is down');

  @override
  Future<String> servePlaylist(String m3u8) async =>
      throw StateError('the proxy is down');
}
