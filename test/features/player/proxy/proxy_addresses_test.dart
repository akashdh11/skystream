// The proxy's addresses: built on the app's isolate, read in the proxy's.
import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/features/player/data/proxy/proxy_addresses.dart';
import 'package:skystream/features/player/data/proxy/proxy_options.dart';
import 'package:skystream/features/player/domain/written_uri.dart';

import 'raw_reader.dart';

const _t = 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';

/// The start of every address of session 7 below.
const _prefix = 'http://127.0.0.1:4000/s/$_t/7';

void main() {
  group('the token', () {
    test('a new token is 32 lowercase hex characters, and no two are '
        'alike', () {
      final a = newLaunchToken();
      final b = newLaunchToken();
      expect(a, matches(RegExp(r'^[0-9a-f]{32}$')));
      expect(a, isNot(b));
    });

    test('only the exact token matches', () {
      expect(tokenMatches(_t, _t), isTrue);
      expect(tokenMatches(null, _t), isFalse);
      expect(tokenMatches('', _t), isFalse);
      expect(tokenMatches(_t.substring(1), _t), isFalse);
      expect(tokenMatches('${_t.substring(0, 31)}b', _t), isFalse);
      expect(tokenMatches('$_t ', _t), isFalse);
    });
  });

  group('facade addresses', () {
    test('facadeAddress is what getProxyUrl always built', () {
      expect(
        facadeAddress(
          port: 4000,
          token: _t,
          target: 'https://cdn.test/v.mp4?a=1',
        ),
        'http://127.0.0.1:4000/proxy?url=https%3A%2F%2Fcdn.test%2Fv.mp4%3Fa%3D1&t=$_t',
      );
      final full = Uri.parse(
        facadeAddress(
          port: 4000,
          token: _t,
          target: 'https://cdn.test/v.m3u8',
          headers: const {'Referer': 'https://s.test/'},
          options: ProxyOptions(keepCookies: const ['hd']),
          clearanceCookies: const ['cf_clearance'],
          forceM3u8Extension: true,
        ),
      );
      expect(full.queryParameters.keys, [
        'url',
        't',
        'h',
        'o',
        'c',
        'extension',
      ]);
      expect(stickyHeadersOf(full.queryParameters['h']), {
        'Referer': 'https://s.test/',
      });
      expect(optionsOf(full.queryParameters['o'])!.keepCookies, ['hd']);
      expect(clearanceNamesOf(full.queryParameters['c']), ['cf_clearance']);
    });

    test('parts that will not decode count as absent', () {
      expect(stickyHeadersOf('not base64!'), isEmpty);
      expect(stickyHeadersOf(null), isEmpty);
      expect(optionsOf('not base64!'), isNull);
      expect(optionsOf(null), isNull);
      expect(clearanceNamesOf(null), isEmpty);
      expect(clearanceNamesOf(''), isEmpty);
    });

    test('only http and https addresses with a host may be fetched', () {
      expect(isProxyableUrl('https://cdn.test/a'), isTrue);
      expect(isProxyableUrl('HTTP://cdn.test/a'), isTrue);
      for (final bad in [
        'file:///etc/hosts',
        'javascript:alert(1)',
        'data:text/plain,x',
        'ftp://cdn.test/a',
        'cdn.test/a',
        'https:///a',
        '',
      ]) {
        expect(isProxyableUrl(bad), isFalse, reason: bad);
      }
    });

    test("an inline playlist's address", () {
      expect(
        inlineAddress(port: 4000, token: _t, id: '17_42'),
        'http://127.0.0.1:4000/17_42.m3u8?t=$_t',
      );
    });
  });

  group('an address in a manifest', () {
    final base = Uri.parse('https://cdn.test/live/index.m3u8?tok=1');

    test('is resolved against where the manifest was', () {
      for (final (reference, address) in [
        ('seg0.ts', 'https://cdn.test/live/seg0.ts'),
        ('../my film/ü.ts?x=1', 'https://cdn.test/my%20film/%C3%BC.ts?x=1'),
        ('/abs/seg0.ts', 'https://cdn.test/abs/seg0.ts'),
        ('//cdn2.test/seg0.ts', 'https://cdn2.test/seg0.ts'),
        ('?part=2', 'https://cdn.test/live/index.m3u8?part=2'),
        ('HTTP://cdn2.test:8080/seg0.ts', 'http://cdn2.test:8080/seg0.ts'),
        ('http://[::1]:65535/seg0.ts', 'http://[::1]:65535/seg0.ts'),
      ]) {
        expect('${resolveProxyable(base, reference)}', address);
      }
    });

    test("keeps its escapes as they are written, and the manifest's", () {
      final signed = parseAsWritten('https://cdn.test/acl=%2f*/%7ea/m.mpd')!;
      for (final (base, reference, address) in [
        (base, 'a%2fb/%7ec.ts', 'https://cdn.test/live/a%2fb/%7ec.ts'),
        (
          base,
          'https://cdn2.test/a?acl=%2f*~x=%2F',
          'https://cdn2.test/a?acl=%2f*~x=%2F',
        ),
        (signed, 'seg0.ts', 'https://cdn.test/acl=%2f*/%7ea/seg0.ts'),
        (signed, '../b%2fc.ts', 'https://cdn.test/acl=%2f*/b%2fc.ts'),
      ]) {
        expect('${resolveProxyable(base, reference)}', address);
      }
    });

    test('is null where the proxy could never ask for it', () {
      for (final reference in [
        'skd://license',
        'data:text/plain;base64,AAAA',
        'rtmp://cdn.test:1935/live',
        'https:seg0.ts',
        'https:///seg0.ts',
        'https://?a=1',
        'http://cdn.test:port/seg0.ts',
        'http://cdn.test:0/seg0.ts',
        'http://cdn.test:65536/seg0.ts',
        // Dart reads such a port only when somebody asks for it, and throws
        // then.
        'http://cdn.test:99999999999999999999/seg0.ts',
        'http://[bad/seg0.ts',
        ':seg0.ts',
        '12:30.ts',
      ]) {
        // Once as Dart's own Uri, once as one with an escape that it respells.
        for (final address in [reference, '$reference%2f']) {
          expect(resolveProxyable(base, address), isNull, reason: address);
        }
      }
    });
  });

  group('session addresses', () {
    String of(String upstream) => sessionAddress(
      port: 4000,
      token: _t,
      sessionId: '7',
      upstream: parseAsWritten(upstream)!,
    );
    String? ofText(String absolute) => sessionAddressOfText(
      port: 4000,
      token: _t,
      sessionId: '7',
      absolute: absolute,
    );

    test("the upstream is mirrored under the session's prefix", () {
      for (final (upstream, address) in [
        (
          'https://cdn.test/live/index.m3u8?tok=1',
          '/https/cdn.test/443/live/index.m3u8?tok=1',
        ),
        ('http://10.0.0.5:8080/a.mpd', '/http/10.0.0.5/8080/a.mpd'),
        ('https://cdn.test', '/https/cdn.test/443/'),
        ('http://[::1]:9000/x.ts', '/http/%3A%3A1/9000/x.ts'),
        ('https://cdn.test/a%2Fb?c=%3D', '/https/cdn.test/443/a%2Fb?c=%3D'),
        ('http://me:p%2Fw@cdn.test/a', '/http/me%3Ap%252Fw%40cdn.test/80/a'),
      ]) {
        expect(of(upstream), '$_prefix$address');
      }
    });

    test('one with an escape that Dart would write another way is marked, and '
        'every percent sign in it is escaped', () {
      for (final (upstream, address) in [
        ('https://cdn.test/a%2fb', '/https~/cdn.test/443/a%25%252fb'),
        ('http://cdn.test/a%7Eb', '/http~/cdn.test/80/a%25%257Eb'),
        (
          'https://cdn.test/a%20b?acl=%2f*&c=%25',
          '/https~/cdn.test/443/a%25%2520b?acl=%25%252f*&c=%25%2525',
        ),
        ('https://cdn.test?acl=%2f*', '/https~/cdn.test/443/?acl=%25%252f*'),
      ]) {
        expect(of(upstream), '$_prefix$address');
      }
    });

    test('a relative address resolves under the same prefix', () {
      final playlist = Uri.parse(
        of('https://cdn.test/live/hd/index.m3u8?tok=1'),
      );
      final segment = playlist.resolve('../audio/seg1.aac');
      expect(
        parseSessionAddress(segment)!.upstream,
        Uri.parse('https://cdn.test/live/audio/seg1.aac'),
      );
    });

    test('template tokens are copied as written', () {
      expect(
        ofText(
          r'https://cdn.test/v/$RepresentationID$/seg-$Number%05d$.m4s?a=1&b=2',
        ),
        '$_prefix/https/cdn.test/443/v/\$RepresentationID\$/seg-\$Number%05d\$.m4s?a=1&b=2',
      );
      expect(ofText('HTTPS://CDN.test:8443'), '$_prefix/https/cdn.test/8443/');
      expect(
        ofText(r'https://me:pw@cdn.test/$Time$.m4s'),
        '$_prefix/https/me%3Apw%40cdn.test/443/\$Time\$.m4s',
      );
      expect(ofText(r'seg-$Number$.m4s'), isNull);
      expect(ofText('skd://key'), isNull);
    });

    test('a template is marked too, around its tokens', () {
      for (final (template, address) in [
        (
          r'https://cdn.test/acl=%2f*/$Number%05d$.m4s?a=%20b',
          r'/https~/cdn.test/443/acl=%25%252f*/$Number%05d$.m4s?a=%25%2520b',
        ),
        (
          r'http://cdn.test/{$path}/seg%7e1.ts?{$a%2f}',
          r'/http~/cdn.test/80/{$path}/seg%25%257e1.ts?{$a%2f}',
        ),
        // No escape of the address itself: a token's own, or none at all.
        (
          r'https://cdn.test/$Time%0d$.m4s',
          r'/https/cdn.test/443/$Time%0d$.m4s',
        ),
        (
          r'https://cdn.test/%$Time$2f.m4s',
          r'/https/cdn.test/443/%$Time$2f.m4s',
        ),
      ]) {
        expect(ofText(template), '$_prefix$address');
      }
    });

    test("one with a token in its server's name is left alone", () {
      expect(ofText(r'https://$RepresentationID$.cdn.test/1.m4s'), isNull);
      expect(ofText(r'https://{$cdn}/seg0.ts'), isNull);
    });

    test('what is not a session address is not read', () {
      for (final path in [
        '/proxy',
        '/s/',
        '/s/$_t',
        '/s/$_t/7/ftp/cdn.test/21/a',
        '/s/$_t/7/ftp~/cdn.test/21/a',
        '/s/$_t/7/https~~/cdn.test/443/a',
        '/s/$_t/7/~/cdn.test/443/a',
        '/s/$_t/7/https/cdn.test/notaport/a',
        '/s/$_t/7/https//443/a',
        '/s/$_t/7/https/me%40/443/a',
        '/s/$_t/7/https/%ff/443/a',
        '/s/$_t/7/https/cdn.test/0/a',
        '/s/$_t/7/https/cdn.test/65536/a',
      ]) {
        expect(parseSessionAddress(Uri.parse(path)), isNull, reason: path);
      }
    });

    // The proxy reads a request's address from dart:io, which gives it as
    // Dart's own Uri. So these come over a socket, letter for letter as a
    // player sends them.
    group('over HTTP', () {
      late HttpServer server;
      late RawReader player;
      final asked = <Uri>[];

      setUp(() async {
        asked.clear();
        server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
        addTearDown(() => server.close(force: true));
        server.listen((request) {
          asked.add(request.uri);
          unawaited(request.response.close());
        });
        player = await RawReader.connect(server.port);
        addTearDown(player.leave);
      });

      /// What the proxy reads when a player asks for [address].
      Future<SessionTarget?> arriving(String address) async {
        final target = address.substring('http://127.0.0.1:4000'.length);
        player.send(['GET $target HTTP/1.1', 'Host: 127.0.0.1']);
        await player.read('\r\n\r\n');
        return parseSessionAddress(asked.removeLast());
      }

      test('an address is read back as the upstream it names, letter for '
          'letter', () async {
        for (final upstream in [
          'https://cdn.test/live/index.m3u8?tok=1&x=a%20b',
          'http://10.0.0.5:8080/a.mpd',
          'https://cdn.test/',
          'http://[::1]:9000/x.ts',
          'https://cdn.test/a%2Fb/c.ts',
          'https://cdn.test/100%2541.ts?a=%2525',
          'https://cdn.test/v/seg-00042.m4s?a=1&b=2',
          'https://me:p%2Fw@cdn.test/a',
          'https://cdn.test/a%2fb/%7ec.ts',
          'https://cdn.test/a?acl=%2f*~x=%7e&b=%2F%3D%25%252f',
          'http://cdn.test:8080/acl=%2f*/a%20b/100%25.ts?c=/d?e',
          'https://me:p%2fw@cdn.test/a%2fb',
          'https://cdn.test/a?',
          'https://cdn.test/a%2fb?',
        ]) {
          final got = (await arriving(of(upstream)))!;
          expect(got.token, _t);
          expect(got.sessionId, '7');
          expect('${got.upstream}', upstream);
          expect(got.upstream, parseAsWritten(upstream));
        }
      });

      test('so is one that a player has resolved against it', () async {
        final playlist = of('https://cdn.test/acl=%2f*/hd/index.m3u8?b=%7e');
        final folder = playlist.substring(0, playlist.lastIndexOf('/') + 1);
        for (final (child, upstream) in [
          ('seg-1.m4s?a=1', 'https://cdn.test/acl=%2f*/hd/seg-1.m4s?a=1'),
          ('a%20b/%C3%BC.ts', 'https://cdn.test/acl=%2f*/hd/a%20b/%C3%BC.ts'),
          ('../en/1.aac', 'https://cdn.test/acl=%2f*/en/1.aac'),
          ('100%2541.ts', 'https://cdn.test/acl=%2f*/hd/100%2541.ts'),
        ]) {
          expect('${(await arriving('$folder$child'))!.upstream}', upstream);
        }
      });

      test("a template's address too, once the player has filled it "
          'in', () async {
        for (final source in ['/v/', '/acl=%2f*/']) {
          final template = ofText(
            'https://cdn.test$source\$Number%05d\$.m4s?a=%3D',
          )!;
          final segment = template.replaceFirst(r'$Number%05d$', '00042');
          expect(
            '${(await arriving(segment))!.upstream}',
            'https://cdn.test${source}00042.m4s?a=%3D',
          );
        }
      });
    });
  });
}
