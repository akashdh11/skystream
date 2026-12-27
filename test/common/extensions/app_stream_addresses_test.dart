// The app's stream addresses (plan 2D-13): AppStreamAddresses over v2's
// `LocalProxyService`, the player's facade. Its addresses must keep v2's
// format (facts §4.6), so `LocalProxyService.unwrap`, which a download and
// another player read them with, takes each one back apart: the source, its
// headers and its cookie rules.
//
// The proxy is the app's one instance, which `unwrap` reads: each test stops
// it after, so the next starts cold.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart' show DebugPrintCallback, debugPrint;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_extensions/sky_extensions.dart' show ProxyRules;
import 'package:skystream/common/extensions/app_stream_addresses.dart';
import 'package:skystream/core/services/local_proxy_service.dart';

void main() {
  final proxy = LocalProxyService.instance;

  tearDown(proxy.shutdown);

  test("a proxied address is taken back apart by LocalProxyService.unwrap: "
      'its source, its headers, and its rules, the clearance cookies kept '
      "beside the plugin's own", () async {
    final address = await AppStreamAddresses().proxy(
      'https://cdn.test/master.m3u8?sig=1',
      headers: const {
        'Referer': 'https://site.test/',
        'Cookie': 'session=1; cf_clearance=abc',
        'User-Agent': 'ClearedAgent/1.0',
      },
      rules: const ProxyRules(
        mirrorHosts: ['mirror.test'],
        keepCookies: ['hd'],
        referer: 'https://site.test/',
      ),
      clearanceCookies: const ['cf_clearance'],
    );
    final unwrapped = LocalProxyService.unwrap(Uri.parse(address))!;
    expect(unwrapped.url, Uri.parse('https://cdn.test/master.m3u8?sig=1'));
    expect(unwrapped.inline, isFalse);
    expect(unwrapped.headers, {
      'Referer': 'https://site.test/',
      'Cookie': 'session=1; cf_clearance=abc',
      'User-Agent': 'ClearedAgent/1.0',
    });
    expect(unwrapped.rules.keep, ['hd', 'cf_clearance']);
    expect(unwrapped.rules.mirrorHosts, ['mirror.test']);
    expect(unwrapped.rules.referer, 'https://site.test/');
    expect(unwrapped.rules.hdOn, isTrue);
  });

  test("the address is the proxy's own, in v2's format: what getProxyUrl "
      'gives for the same source', () async {
    final address = await AppStreamAddresses().proxy(
      'https://cdn.test/v.mp4',
      headers: const {'Referer': 'https://site.test/'},
      rules: const ProxyRules(keepCookies: ['session']),
      clearanceCookies: const ['cf_clearance', '__cf_bm'],
    );
    expect(
      address,
      proxy.getProxyUrl(
        'https://cdn.test/v.mp4',
        headers: const {'Referer': 'https://site.test/'},
        options: ProxyOptions(keepCookies: const ['session']),
        clearanceCookies: const ['cf_clearance', '__cf_bm'],
      ),
    );
    final uri = Uri.parse(address);
    expect(uri.host, '127.0.0.1');
    expect(uri.port, proxy.port);
    expect(uri.path, '/proxy');
    expect(uri.queryParameters.keys, ['url', 't', 'h', 'o', 'c']);
  });

  test('with no headers, rules or clearance, the address carries none of '
      'them, and the source is read back with no rules of its own', () async {
    final address = await AppStreamAddresses().proxy('https://cdn.test/v.mp4');
    expect(Uri.parse(address).queryParameters.keys, ['url', 't']);
    final unwrapped = LocalProxyService.unwrap(Uri.parse(address))!;
    expect(unwrapped.headers, isEmpty);
    expect(unwrapped.rules.keep, isEmpty);
    expect(unwrapped.rules.mirrorHosts, isEmpty);
    expect(unwrapped.rules.referer, 'https://cdn.test/');
  });

  test('a cold proxy is started first, once for every address asked for at '
      'once: none carries port 0, and every one is read back', () async {
    expect(proxy.port, 0, reason: 'cold');
    final addresses = AppStreamAddresses();
    final all = await Future.wait<String>([
      for (var i = 0; i < 8; i++) addresses.proxy('https://cdn.test/$i.m3u8'),
      addresses.servePlaylist('#EXTM3U\n'),
    ]);
    final port = proxy.port;
    expect(port, isNot(0));
    for (final address in all) {
      expect(Uri.parse(address).port, port, reason: address);
      expect(LocalProxyService.unwrap(Uri.parse(address)), isNotNull);
    }
  });

  test('a playlist is served on this device, read back as one the proxy '
      'holds, and answers with its text', () async {
    const playlist =
        '#EXTM3U\n#EXTINF:6,\nhttps://cdn.test/a.ts\n#EXT-X-ENDLIST\n';
    final address = await AppStreamAddresses().servePlaylist(playlist);
    final unwrapped = LocalProxyService.unwrap(Uri.parse(address))!;
    expect(unwrapped.inline, isTrue);
    expect(unwrapped.url, Uri.parse(address));
    final client = HttpClient()..findProxy = (_) => 'DIRECT';
    addTearDown(() => client.close(force: true));
    final response = await (await client.getUrl(Uri.parse(address))).close();
    expect(response.statusCode, 200);
    expect(await utf8.decoder.bind(response).join(), contains('#EXTM3U'));
  });

  test('a proxy that cannot start gives no address at all: never one on '
      'port 0', () async {
    // An address on no interface of this machine (TEST-NET-1, RFC 5737).
    final cold = LocalProxyService(bindAddress: InternetAddress('192.0.2.1'));
    addTearDown(cold.shutdown);
    final DebugPrintCallback printing = debugPrint;
    debugPrint = (String? message, {int? wrapWidth}) {};
    addTearDown(() => debugPrint = printing);
    final addresses = AppStreamAddresses(proxy: cold);
    await expectLater(
      addresses.proxy('https://cdn.test/v.mp4'),
      throwsA(isA<StateError>()),
    );
    await expectLater(
      addresses.servePlaylist('#EXTM3U\n'),
      throwsA(isA<StateError>()),
    );
    expect(cold.port, 0);
  });
}
