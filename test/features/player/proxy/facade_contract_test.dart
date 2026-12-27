// What plugins rely on from the proxy's /proxy route and its inline playlists.
//
// Written against the code as it was before plan NP-05 moved it, and passing
// there: every later task keeps these as they are.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/core/services/local_proxy_service.dart';

import 'origin.dart';

const _hls = 'application/vnd.apple.mpegurl';

void main() {
  late LocalProxyService proxy;

  setUp(() async {
    proxy = LocalProxyService();
    addTearDown(proxy.shutdown);
    await proxy.startServer();
  });

  /// A source for this test alone.
  Future<Origin> serve(
    FutureOr<void> Function(HttpRequest request, Origin origin) handler,
  ) async {
    final origin = await Origin.start(handler);
    addTearDown(origin.close);
    return origin;
  }

  /// A source whose /a.ts, asked by its number, leads to /b.ts under its other
  /// name: two hosts to the proxy.
  Future<Origin> serveUnderTwoNames() => serve((request, origin) {
    if (request.uri.path == '/a.ts') {
      request.response
        ..statusCode = 302
        ..headers.set('location', 'http://localhost:${origin.port}/b.ts');
    } else {
      answer(request, 'x');
    }
  });

  test('the address keeps its format', () {
    final address = proxy.getProxyUrl(
      'https://cdn.test/a b.m3u8?x=1&y=2',
      headers: const {'Referer': 'https://site.test/'},
      options: ProxyOptions(
        mirrorHosts: const ['m.test'],
        keepCookies: const ['hd'],
        referer: 'https://r.test/',
      ),
      clearanceCookies: const ['cf_clearance', '__cf_bm'],
      forceM3u8Extension: true,
    );
    final launch = Uri.parse(address).queryParameters['t'];
    expect(launch, matches(RegExp(r'^[0-9a-f]{32}$')));
    String packed(Object json) =>
        base64Url.encode(utf8.encode(jsonEncode(json)));
    expect(
      address,
      'http://127.0.0.1:${proxy.port}/proxy'
      '?url=https%3A%2F%2Fcdn.test%2Fa%20b.m3u8%3Fx%3D1%26y%3D2'
      '&t=$launch'
      '&h=${packed({'Referer': 'https://site.test/'})}'
      '&o=${packed({
        'mirrorHosts': ['m.test'],
        'keepCookies': ['hd'],
        'referer': 'https://r.test/',
      })}'
      '&c=cf_clearance%2C__cf_bm'
      // Last, so that the address ends in .m3u8.
      '&extension=.m3u8',
    );
    // Each part only when it is given.
    expect(
      proxy.getProxyUrl('https://cdn.test/v.mp4'),
      'http://127.0.0.1:${proxy.port}/proxy'
      '?url=https%3A%2F%2Fcdn.test%2Fv.mp4&t=$launch',
    );
  });

  test('a second start keeps the port, and the addresses given out', () async {
    final origin = await serve((request, _) => answer(request, 'x'));
    final port = proxy.port;
    final file = proxy.getProxyUrl(origin.url('/a.ts'));
    final playlist = proxy.serveM3u8('#EXTM3U\n');
    await proxy.startServer();
    expect(proxy.port, port);
    expect((await fetch(file)).body, 'x');
    expect((await fetch(playlist)).body, '#EXTM3U\n');
  });

  test("sticky headers reach the origin and replace the player's", () async {
    final origin = await serve((request, _) => answer(request, 'x'));
    final address = proxy.getProxyUrl(
      origin.url('/film.mp4'),
      headers: const {
        'User-Agent': 'Plugin/1',
        'Referer': 'https://site.test/',
        'X-Token': 'plugin',
      },
    );
    await fetch(
      address,
      headers: const {
        'User-Agent': 'Player/1',
        'Referer': 'http://player.test/',
        'X-Token': 'player',
        'X-Player': 'p',
      },
    );
    final seen = origin.seen.single.headers;
    expect(seen['user-agent'], 'Plugin/1');
    expect(seen['referer'], 'https://site.test/');
    expect(seen['x-token'], 'plugin');
    expect(seen['x-player'], 'p');
    expect(seen['accept-encoding'], 'identity');
  });

  test("the player's own identity stays behind", () async {
    final origin = await serve((request, _) => answer(request, 'x'));
    await fetch(
      proxy.getProxyUrl(origin.url('/film.mp4')),
      headers: const {
        'User-Agent': 'Player/1',
        'Referer': 'http://player.test/',
        'Icy-MetaData': '1',
        'X-Player': 'p',
      },
    );
    final seen = origin.seen.single.headers;
    expect(seen['user-agent'], isNot(contains('Player/1')));
    expect(seen['referer'], isNot(contains('player.test')));
    expect(seen.containsKey('icy-metadata'), isFalse);
    expect(seen['host'], '127.0.0.1:${origin.port}');
    expect(seen['x-player'], 'p', reason: 'what is not its identity goes on');
  });

  test("the player's Range goes on for a file, never for a playlist "
      'address', () async {
    final origin = await serve((request, _) => answer(request, '#EXTM3U\n'));
    await fetch(
      proxy.getProxyUrl(origin.url('/film.mp4')),
      headers: const {'Range': 'bytes=10-19'},
    );
    await fetch(
      proxy.getProxyUrl(origin.url('/list.m3u8')),
      headers: const {'Range': 'bytes=0-'},
    );
    expect(origin.at('/film.mp4').single.headers['range'], 'bytes=10-19');
    expect(
      origin.at('/list.m3u8').single.headers.containsKey('range'),
      isFalse,
    );
  });

  test("the Referer defaults to the option, then to the source's "
      'origin', () async {
    final origin = await serve((request, _) => answer(request, 'x'));
    final options = ProxyOptions(referer: 'https://r.test/');
    await fetch(proxy.getProxyUrl(origin.url('/a.ts')));
    await fetch(proxy.getProxyUrl(origin.url('/b.ts'), options: options));
    await fetch(
      proxy.getProxyUrl(
        origin.url('/c.ts'),
        headers: const {'Referer': 'https://site.test/'},
        options: options,
      ),
    );
    String? refererAt(String path) => origin.at(path).single.headers['referer'];
    // The source's origin without its port, as the code builds it.
    expect(refererAt('/a.ts'), 'http://127.0.0.1/');
    expect(refererAt('/b.ts'), 'https://r.test/');
    expect(refererAt('/c.ts'), 'https://site.test/');
  });

  test('kept cookies go everywhere, the rest only to mirror hosts', () async {
    final origin = await serve((request, _) => answer(request, 'x'));
    const sticky = {'Cookie': 'session=1; other=2'};
    await fetch(
      proxy.getProxyUrl(
        origin.url('/kept.ts'),
        headers: sticky,
        options: ProxyOptions(keepCookies: const ['session']),
      ),
    );
    await fetch(
      proxy.getProxyUrl(
        origin.url('/mirror.ts'),
        headers: sticky,
        options: ProxyOptions(
          keepCookies: const ['session'],
          mirrorHosts: const ['127.0.0.1'],
        ),
      ),
    );
    // The player's own cookies join the address's.
    await fetch(
      proxy.getProxyUrl(
        origin.url('/both.ts'),
        headers: const {'Cookie': 'session=1'},
        options: ProxyOptions(keepCookies: const ['p', 'session']),
      ),
      headers: const {'Cookie': 'p=1'},
    );
    String? cookieAt(String path) => origin.at(path).single.headers['cookie'];
    expect(cookieAt('/kept.ts'), 'session=1');
    expect(cookieAt('/mirror.ts'), 'session=1; other=2');
    expect(cookieAt('/both.ts'), 'p=1; session=1');
  });

  test('a redirect off a mirror host takes only the kept cookies '
      'along', () async {
    // Of the two names only the number is a mirror.
    final origin = await serveUnderTwoNames();
    await fetch(
      proxy.getProxyUrl(
        origin.url('/a.ts'),
        headers: const {'Cookie': 'session=1; other=2'},
        options: ProxyOptions(
          keepCookies: const ['session'],
          mirrorHosts: const ['127.0.0.1'],
        ),
      ),
    );
    String? cookieAt(String path) => origin.at(path).single.headers['cookie'];
    expect(cookieAt('/a.ts'), 'session=1; other=2');
    expect(cookieAt('/b.ts'), 'session=1');
  });

  test("a plugin's Host goes to the asked address, and another host a "
      'redirect leads to gets its own', () async {
    final origin = await serveUnderTwoNames();
    await fetch(
      proxy.getProxyUrl(
        origin.url('/a.ts'),
        headers: const {'Host': 'film.test'},
      ),
    );
    String? hostAt(String path) => origin.at(path).single.headers['host'];
    expect(hostAt('/a.ts'), 'film.test');
    expect(hostAt('/b.ts'), 'localhost:${origin.port}');
  });

  test('hd among the kept cookies adds hd=on', () async {
    final origin = await serve((request, _) => answer(request, 'x'));
    const sticky = {'Cookie': 'session=1'};
    await fetch(
      proxy.getProxyUrl(
        origin.url('/a.ts'),
        headers: sticky,
        options: ProxyOptions(keepCookies: const ['hd']),
      ),
    );
    await fetch(
      proxy.getProxyUrl(
        origin.url('/b.ts'),
        headers: sticky,
        options: ProxyOptions(keepCookies: const ['hd', 'session']),
      ),
    );
    expect(origin.at('/a.ts').single.headers['cookie'], 'hd=on');
    expect(origin.at('/b.ts').single.headers['cookie'], 'session=1; hd=on');
  });

  test('with no options and no clearance names, no cookie is sent', () async {
    final origin = await serve((request, _) => answer(request, 'x'));
    await fetch(
      proxy.getProxyUrl(
        origin.url('/a.ts'),
        headers: const {'Cookie': 'session=1'},
      ),
    );
    expect(origin.seen.single.headers.containsKey('cookie'), isFalse);
  });

  test("a playlist's addresses come back as proxy addresses", () async {
    final origin = await serve(
      (request, _) => answer(
        request,
        '#EXTM3U\n'
        '#EXT-X-KEY:METHOD=AES-128,URI="key.bin",IV=0x01\n'
        '#EXT-X-MAP:URI="init.mp4"\n'
        '#EXTINF:6,\n'
        'seg0.ts\n'
        '#EXTINF:6,\n'
        'https://other.example/seg1.ts?x=1\n'
        '#EXT-X-ENDLIST\n',
        type: _hls,
      ),
    );
    final parent = Uri.parse(
      proxy.getProxyUrl(
        '${origin.url('/hls/index.m3u8')}?tok=9',
        headers: const {'X-Token': 'plugin'},
        options: ProxyOptions(keepCookies: const ['session']),
      ),
    );
    final got = await fetch('$parent');
    expect(got.status, 200);
    expect(got.headers.value('content-type'), '$_hls; charset=utf-8');

    final children = addressesIn(got.body);
    expect(children.map((child) => child.queryParameters['url']), [
      // Same host, no query of its own: the playlist's query is taken.
      '${origin.url('/hls/key.bin')}?tok=9',
      '${origin.url('/hls/init.mp4')}?tok=9',
      '${origin.url('/hls/seg0.ts')}?tok=9',
      'https://other.example/seg1.ts?x=1',
    ]);
    for (final child in children) {
      expect(child.path, '/proxy');
      expect(child.port, proxy.port);
      for (final part in ['t', 'h', 'o']) {
        expect(
          child.queryParameters[part],
          parent.queryParameters[part],
          reason: '$part of $child',
        );
      }
    }
    // An address line ends in .ts, for FFmpeg's extension check, which reads
    // what follows the last dot. A tag's address does not.
    expect(children.map((child) => '$child'.endsWith('&_ext=.ts')), [
      false,
      false,
      true,
      true,
    ]);
    // All but the addresses is as the source wrote it.
    expect(
      got.body.replaceAll(
        RegExp(r'http://127\.0\.0\.1:\d+/proxy\?[^"\n]+'),
        '*',
      ),
      '#EXTM3U\n'
      '#EXT-X-KEY:METHOD=AES-128,URI="*",IV=0x01\n'
      '#EXT-X-MAP:URI="*"\n'
      '#EXTINF:6,\n'
      '*\n'
      '#EXTINF:6,\n'
      '*\n'
      '#EXT-X-ENDLIST\n',
    );
  });

  test("a child with no query takes the playlist's", () async {
    final origin = await serve(
      (request, _) => answer(
        request,
        '#EXTM3U\n'
        '#EXTINF:6,\n'
        'https://mirror.test/a.ts\n'
        '#EXTINF:6,\n'
        'https://far.test/b.ts\n'
        '#EXTINF:6,\n'
        'own.ts?x=1\n',
        type: _hls,
      ),
    );
    final got = await fetch(
      proxy.getProxyUrl(
        '${origin.url('/hls/index.m3u8')}?in=7',
        options: ProxyOptions(mirrorHosts: const ['mirror.test']),
      ),
    );
    expect(addressesIn(got.body).map((child) => child.queryParameters['url']), [
      'https://mirror.test/a.ts?in=7',
      'https://far.test/b.ts',
      '${origin.url('/hls/own.ts')}?x=1',
    ]);
  });

  test('a playlist at play.php is rewritten, and so at index.php and '
      'playlist.php', () async {
    final origin = await serve(
      (request, _) =>
          answer(request, '#EXTM3U\n#EXTINF:6,\nseg0.ts\n', type: 'text/plain'),
    );
    for (final script in ['play.php', 'index.php', 'playlist.php']) {
      final got = await fetch(proxy.getProxyUrl(origin.url('/live/$script')));
      expect(
        addressesIn(got.body).single.queryParameters['url'],
        origin.url('/live/seg0.ts'),
        reason: script,
      );
    }
  });

  test('a packed playlist is unpacked and rewritten', () async {
    final origin = await serve(
      (request, _) => answer(
        request,
        gzip.encode(utf8.encode('#EXTM3U\n#EXTINF:6,\nseg0.ts\n')),
        type: _hls,
        headers: const {'content-encoding': 'gzip'},
      ),
    );
    final got = await fetch(proxy.getProxyUrl(origin.url('/hls/index.m3u8')));
    expect(got.headers.value('content-encoding'), isNull);
    expect(
      addressesIn(got.body).single.queryParameters['url'],
      origin.url('/hls/seg0.ts'),
    );
  });

  test('a playlist at play.php that comes as a range answer goes on whole, '
      'rewritten', () async {
    const playlist = '#EXTM3U\n#EXTINF:6,\nseg0.ts\n';
    final origin = await serve(
      (request, _) => answer(
        request,
        playlist,
        status: 206,
        type: 'text/plain',
        headers: const {
          'content-range': 'bytes 0-${playlist.length - 1}/${playlist.length}',
        },
      ),
    );
    final got = await fetch(
      proxy.getProxyUrl(origin.url('/live/play.php')),
      headers: const {'Range': 'bytes=0-'},
    );
    // The address doesn't say playlist, so the source gets the Range.
    expect(origin.seen.single.headers['range'], 'bytes=0-');
    expect(got.status, 200);
    expect(
      addressesIn(got.body).single.queryParameters['url'],
      origin.url('/live/seg0.ts'),
    );
  });

  test('a playlist with #EXT lines but no #EXTM3U is rewritten', () async {
    final origin = await serve(
      (request, _) => answer(
        request,
        '# made by a script\n#EXTINF:6,\nseg0.ts\n',
        type: _hls,
      ),
    );
    final got = await fetch(proxy.getProxyUrl(origin.url('/hls/index.m3u8')));
    expect(
      addressesIn(got.body).single.queryParameters['url'],
      origin.url('/hls/seg0.ts'),
    );
  });

  test("what is no playlist goes on byte for byte, at a playlist's address "
      'too', () async {
    // As the sixteen bytes of a key, which a site serves from its one script.
    final sent = [for (var i = 0; i < 16; i++) 255 - 17 * i];
    final origin = await serve((request, _) => answer(request, sent));
    for (final path in ['/index.php?file=1', '/hls/index.m3u8']) {
      final got = await fetch(proxy.getProxyUrl(origin.url(path)));
      expect(got.status, 200, reason: path);
      expect(got.bytes, sent, reason: path);
    }
  });

  test('an address with the extension mark still serves', () async {
    final origin = await serve((request, _) => answer(request, 'x'));
    final got = await fetch(
      proxy.getProxyUrl(origin.url('/a.ts'), forceM3u8Extension: true),
    );
    expect(got.body, 'x');
  });

  test('an inline playlist is served as written, and the 51st drops the '
      'first', () async {
    // An id is the millisecond and the length modulo 1000: the lengths differ,
    // so the ids do.
    String playlist(int i) =>
        '#EXTM3U\n#EXTINF:6,\nhttps://cdn.test/a.ts\n${'#' * i}';
    final addresses = [
      for (var i = 0; i < 51; i++) proxy.serveM3u8(playlist(i)),
    ];
    expect(
      addresses[1],
      matches(
        RegExp(
          '^http://127\\.0\\.0\\.1:${proxy.port}/[^/?]+\\.m3u8'
          r'\?t=[0-9a-f]{32}$',
        ),
      ),
    );
    final second = await fetch(addresses[1]);
    expect(second.status, 200);
    expect(second.body, playlist(1));
    expect(second.headers.value('content-type'), '$_hls; charset=utf-8');
    expect((await fetch(addresses[0])).status, 404);
    expect((await fetch(addresses[50])).status, 200);
  });

  test('a redirect is followed with the same headers', () async {
    // Four in a row, which the code has always followed, one of each kind: the
    // other redirects here are 302.
    const kinds = [301, 303, 307, 308];
    final origin = await serve((request, _) {
      final hop = int.parse(request.uri.path.substring(1));
      if (hop < kinds.length) {
        request.response
          ..statusCode = kinds[hop]
          ..headers.set('location', '/${hop + 1}');
      } else {
        answer(request, 'moved');
      }
    });
    final got = await fetch(
      proxy.getProxyUrl(origin.url('/0'), headers: const {'X-Token': 'plugin'}),
    );
    expect(got.body, 'moved');
    expect(origin.seen.map((seen) => seen.path), [
      '/0',
      '/1',
      '/2',
      '/3',
      '/4',
    ]);
    for (final seen in origin.seen) {
      expect(seen.headers['x-token'], 'plugin', reason: seen.path);
    }
  });

  test('a redirect is followed at once, even when its body never '
      'ends', () async {
    final over = Completer<void>();
    final origin = await serve((request, _) async {
      if (request.uri.path == '/a.ts') {
        request.response
          ..statusCode = 302
          ..headers.set('location', '/b.ts')
          ..write('moved');
        await request.response.flush();
        await over.future;
      } else {
        answer(request, 'x');
      }
    });
    addTearDown(over.complete);
    expect((await fetch(proxy.getProxyUrl(origin.url('/a.ts')))).body, 'x');
  });

  test('what it will not fetch is refused', () async {
    for (final target in ['file:///etc/hosts', 'data:text/plain,x']) {
      expect(
        (await fetch(proxy.getProxyUrl(target))).status,
        400,
        reason: target,
      );
    }
    expect((await fetch('http://127.0.0.1:${proxy.port}/nothing')).status, 404);
  });

  test("a file's status, length and range answer pass through", () async {
    final origin = await serve(
      (request, _) => answer(
        request,
        '0123456789',
        status: 206,
        headers: const {'content-range': 'bytes 10-19/100'},
      ),
    );
    final got = await fetch(
      proxy.getProxyUrl(origin.url('/film.mp4')),
      headers: const {'Range': 'bytes=10-19'},
    );
    expect(got.status, 206);
    expect(got.headers.value('content-range'), 'bytes 10-19/100');
    expect(got.headers.contentLength, 10);
    expect(got.body, '0123456789');
  });

  test("a file's type, its Accept-Ranges and its cookies reach the "
      'player', () async {
    final origin = await serve((request, _) {
      request.response.headers
        ..add('set-cookie', 'a=1; Path=/')
        ..add('set-cookie', 'b=2; Path=/');
      answer(
        request,
        'x',
        type: 'video/mp4',
        headers: const {'accept-ranges': 'bytes'},
      );
    });
    final got = await fetch(proxy.getProxyUrl(origin.url('/film.mp4')));
    expect(got.headers.value('content-type'), 'video/mp4');
    expect(got.headers.value('accept-ranges'), 'bytes');
    expect(got.headers['set-cookie'], ['a=1; Path=/', 'b=2; Path=/']);
  });

  test('a range answer that gives the packed size goes on as the whole '
      'file', () async {
    // A CDN that unpacks at its edge: chunked, no length, and the range of the
    // packed file. FFmpeg would stop reading at that size.
    final origin = await serve((request, _) {
      request.response
        ..statusCode = 206
        ..headers.set('content-range', 'bytes 0-3/4')
        ..write('0123456789');
    });
    final got = await fetch(
      proxy.getProxyUrl(origin.url('/film.mp4')),
      headers: const {'Range': 'bytes=0-'},
    );
    expect(got.status, 200);
    expect(got.headers.value('content-range'), isNull);
    expect(got.body, '0123456789');
  });

  test("a source's refusal reaches the player, for a playlist address "
      'too', () async {
    final origin = await serve(
      (request, _) =>
          answer(request, 'link expired', status: 403, type: 'text/html'),
    );
    for (final path in ['/film.mp4', '/hls/index.m3u8']) {
      final got = await fetch(proxy.getProxyUrl(origin.url(path)));
      expect(got.status, 403, reason: path);
      expect(got.body, 'link expired', reason: path);
    }
  });
}
