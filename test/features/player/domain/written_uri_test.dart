// An address keeps its percent-escapes as the site wrote them: a CDN that
// signs an address's text answers another spelling with 403. In everything else
// it is what Dart's own Uri makes of it, so many of these tests hold the two
// against each other.
import 'dart:isolate';

import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/features/player/domain/written_uri.dart';

void main() {
  Uri read(String address) => parseAsWritten(address)!;

  /// Every way to write an escape: 22 letters at each of its two places.
  final escapes = [
    for (final high in '0123456789ABCDEFabcdef'.split(''))
      for (final low in '0123456789ABCDEFabcdef'.split('')) '%$high$low',
  ];

  test('dartRespells finds the escapes that Dart writes in its own way', () {
    for (final escape in escapes) {
      final address = 'http://h/a${escape}b?c${escape}d';
      expect(
        dartRespells(address),
        '${Uri.parse(address)}' != address,
        reason: escape,
      );
    }
    // A percent sign that starts no escape is none of them: it has to be
    // escaped itself, by anybody.
    for (final text in ['', '%', 'a%', 'a%2', '%zz', '%g0', '100%.ts', '%%']) {
      expect(dartRespells(text), isFalse, reason: text);
    }
    expect(dartRespells('%%2f'), isTrue);
    expect(dartRespells('a%2Fb%7e'), isTrue);
  });

  group('parseAsWritten', () {
    test('an escape stays as it was written, in every part', () {
      for (final address in [
        'https://h/a%2fb/c%7ed.ts',
        'https://h/a?acl=%2f*~x%7e&b=%2F%2f',
        'https://h/a#x%2fy%7e',
        'https://u%2fv:p%7e@h/a',
        'http://h:8080/%e3%81%82%E3%81%82/',
        'http://[::1]:8080/a%2fb',
        'https://h?acl=%2f*',
        'https://h/a%252fb%2f%25',
      ]) {
        expect('${read(address)}', address);
      }
      final uri = read('https://u%2fv@h:8443/a%2fb/c%7e.ts?acl=%2f*#x%2fy');
      expect(uri.userInfo, 'u%2fv');
      expect(uri.authority, 'u%2fv@h:8443');
      expect(uri.path, '/a%2fb/c%7e.ts');
      expect(uri.query, 'acl=%2f*');
      expect(uri.fragment, 'x%2fy');
    });

    test('whichever escape it is', () {
      for (final escape in escapes) {
        final address = 'http://h/a${escape}b?c${escape}d#e${escape}f';
        expect('${read(address)}', address);
      }
    });

    test('a letter that no address may hold is escaped, as Dart does it', () {
      expect(
        '${read('https://h/a|b [c]/%2f?x=[ü]"<>%2f#^%2f')}',
        'https://h/a%7Cb%20%5Bc%5D/%2f?x=%5B%C3%BC%5D%22%3C%3E%2f#%5E%2f',
      );
      expect('${read(r'https://h/a\b%2f?c\d')}', 'https://h/a/b%2f?c%5Cd');
      // A percent sign that starts no escape.
      expect(
        '${read('https://h/100%/%2f%?x=5%&y=%zz%2f&z=%2')}',
        'https://h/100%25/%2f%25?x=5%25&y=%25zz%2f&z=%252',
      );
    });

    test('dot segments are taken out, also those written as escapes', () {
      for (final (address, clean) in [
        ('https://h/a/../b%2f/./c', 'https://h/b%2f/c'),
        ('https://h/a/%2e%2E/b%2f/%2e/c', 'https://h/b%2f/c'),
        ('https://h/a/.%2e/b%2f', 'https://h/b%2f'),
        ('https://h/a/%2e./b%2f', 'https://h/b%2f'),
        (r'https://h/a\%2e%2e\b%2f', 'https://h/b%2f'),
        ('https://h/a%2f/%2e%2e', 'https://h/'),
        ('https://h/a%2f/b/%2e', 'https://h/a%2f/b/'),
        ('https://h/a%2f/b/%2e?x', 'https://h/a%2f/b/?x'),
        // These are none.
        ('https://h/a/%2e%2e%2f/b', 'https://h/a/%2e%2e%2f/b'),
        ('https://h/a/%2e%2e%2e/b', 'https://h/a/%2e%2e%2e/b'),
        ('https://h/a/b%2e/c%2e%2e/d', 'https://h/a/b%2e/c%2e%2e/d'),
        ('https://h/a?b=/c/%2e%2e/d', 'https://h/a?b=/c/%2e%2e/d'),
        ('https://h/a#/c/%2e%2e/d', 'https://h/a#/c/%2e%2e/d'),
      ]) {
        expect('${read(address)}', clean, reason: address);
        expect('${Uri.parse(clean)}', '${Uri.parse(address)}');
      }
    });

    test("where Dart would change no escape, it is Dart's own Uri", () {
      for (final address in [
        'https://h/a/b.m3u8?x=1&y=2',
        'HTTPS://H.Example:443/a/../b',
        'https://h/a%2Fb%20c?d=%3D%2B',
        'https://h/a|b ü?[x]',
        'https://h/100%.ts',
        // Its one other spelling goes with the dot segment.
        'https://h/a%2fb/../c',
        'https://h/a%2fb/../c%2Fd',
        '',
      ]) {
        final dart = Uri.parse(address);
        expect(read(address), dart);
        expect(read(address).runtimeType, dart.runtimeType, reason: address);
      }
    });

    test('so is one that is not http or https, and one whose host holds an '
        'escape', () {
      for (final address in [
        'rtmp://h/a%2fb',
        'file:///a%2fb',
        'data:text/plain,a%2fb',
        'magnet:?xt=%2f',
        'a%2fb/c',
        '//h/a%2fb',
        'https:a%2fb',
        'https:///a%2fb',
        'https://h%2ex/a%2fb',
        'https://h%c3%bc/a%2fb',
        'https://[fe80::1%25en0]/a%2fb',
      ]) {
        final dart = Uri.parse(address);
        expect(read(address), dart);
        expect(read(address).runtimeType, dart.runtimeType, reason: address);
      }
    });

    test('what Dart cannot read is null', () {
      for (final address in [
        'http://[/a%2fb',
        'http://h:port/a%2fb',
        'http://h:port/a',
        '://h/a%2fb',
        '%68ttp://h/a',
      ]) {
        expect(Uri.tryParse(address), isNull, reason: address);
        expect(parseAsWritten(address), isNull, reason: address);
      }
    });
  });

  group('resolveAsWritten', () {
    test('a reference keeps its escapes, and so does what it is read '
        'against', () {
      final base = read('https://h/a%2fb/c/list.m3u8?acl=%2f*#x%2f');
      for (final (reference, full) in [
        ('x.ts', 'https://h/a%2fb/c/x.ts'),
        ('x%2fy.ts?t=%7e', 'https://h/a%2fb/c/x%2fy.ts?t=%7e'),
        ('./x.ts', 'https://h/a%2fb/c/x.ts'),
        ('../x.ts', 'https://h/a%2fb/x.ts'),
        ('%2e%2E/x.ts', 'https://h/a%2fb/x.ts'),
        ('../../../x%7e.ts', 'https://h/x%7e.ts'),
        ('/x%7e.ts', 'https://h/x%7e.ts'),
        ('//k/x%7e.ts', 'https://k/x%7e.ts'),
        ('http://k/x%7e.ts', 'http://k/x%7e.ts'),
        ('?t=%7e', 'https://h/a%2fb/c/list.m3u8?t=%7e'),
        ('#f', 'https://h/a%2fb/c/list.m3u8?acl=%2f*#f'),
        ('', 'https://h/a%2fb/c/list.m3u8?acl=%2f*'),
      ]) {
        expect('${resolveAsWritten(base, reference)}', full);
      }
      // The same against one of Dart's own.
      final plain = Uri.parse('https://h/a%2F%2541/c?d=%3D%25');
      for (final (reference, full) in [
        ('x%2fy', 'https://h/a%2F%2541/x%2fy'),
        ('/x%2fy', 'https://h/x%2fy'),
        ('?t=%7e', 'https://h/a%2F%2541/c?t=%7e'),
        ('#%7e', 'https://h/a%2F%2541/c?d=%3D%25#%7e'),
        ('http://k/x%2fy', 'http://k/x%2fy'),
      ]) {
        expect('${resolveAsWritten(plain, reference)}', full);
      }
    });

    test("where Dart would change no escape, it is Dart's own Uri", () {
      for (final (base, reference) in [
        ('https://h/a/b?c=d', 'e.ts'),
        ('https://h/a%2Fb/c', 'e%20f.ts'),
        ('https://h/a/b?acl=%2f*', 'e.ts'),
        ('https://h/a%2Fb/c?acl=%2f*', 'e%20f.ts'),
        ('https://h/a%2fb/c', '/e.ts'),
        ('https://h/a%2fb/c', 'https://k/e.ts'),
      ]) {
        final got = resolveAsWritten(read(base), reference)!;
        final dart = Uri.parse(base).resolve(reference);
        expect(got, dart);
        expect(got.runtimeType, _dartsOwn);
      }
      for (final (base, reference) in [
        ('https://h/a%2fb', 'data:text/plain,a%2fb'),
        ('https://h/a%2fb', 'skd://k%2fl'),
        ('https://h/a', 'rtmp://k/a%2fb'),
        ('https://h/a%2fb', 'https://k%2el/a%2fb'),
        ('rtmp://h/a', 'b%2fc'),
        ('a/b', 'c%2fd'),
      ]) {
        expect(
          resolveAsWritten(read(base), reference),
          Uri.parse(base).resolve(reference),
        );
      }
    });

    test('what Dart cannot read is null', () {
      for (final base in ['https://h/a', 'https://h/a%2fb']) {
        for (final reference in [
          'http://[',
          'http://[/a%2fb',
          'http://h:port/',
          ':/a',
          '%68ttp://h/a',
        ]) {
          expect(resolveAsWritten(read(base), reference), isNull);
        }
      }
    });
  });

  // Whatever is put together, it is the address that Dart reads too, only
  // spelled as it was written, and no letter of it is one that an engine would
  // refuse.
  test('any mix of parts leads where Dart says, by a legal address', () {
    const parts = [
      '',
      'a',
      'a%2fb',
      'a%2Fb%7e',
      '%2525%2f',
      '.',
      '..',
      '%2e',
      '%2E.',
      '%2e%2f',
      '5%',
      '%%2f%4',
      r'[ü|\ ]%c3',
    ];
    final legal = RegExp(
      r"^http://h(/([\w\-.~!$&'()*+,;=:@/]|%[0-9A-Fa-f]{2})*)?"
      r"(\?([\w\-.~!$&'()*+,;=:@/?]|%[0-9A-Fa-f]{2})*)?$",
    );
    final bases = [
      Uri.parse('http://h/d/e?f'),
      Uri.parse('http://h/d%2Fe/f'),
      read('http://h/d%2fe/f?g=%7e'),
      read('http://h?g=%7e'),
    ];
    // Dart overlooks a `.` right before a query where nothing else is to be
    // mended, so here that one counts as taken out.
    Uri dart(Object? address) =>
        Uri.parse('$address'.replaceFirst('/.?', '/?'));

    for (final first in parts) {
      for (final second in parts) {
        for (final query in ['', '?$first', '?$first/$second']) {
          final rooted = '/a/$first/$second$query';
          final address = 'http://h$rooted';
          final got = read(address);
          expect('$got', matches(legal), reason: address);
          expect(read('$got'), got);
          expect(dart(got), dart(address));
          for (final base in bases) {
            for (final reference in [rooted, './$first/$second$query']) {
              final got = resolveAsWritten(base, reference);
              final reason = '$base $reference';
              expect('$got', matches(legal), reason: reason);
              final there = Uri.parse('$base').resolve(reference);
              expect(dart(got), dart(there), reason: reason);
            }
          }
        }
      }
    }
  });

  group('a written address is a Uri like any other:', () {
    const text = 'https://u%2fv:w@h.example:8443/a%2fb/%7ec?d=e+f&d=%2f&g#h%2f';
    final uri = read(text);
    final dart = Uri.parse(text);

    test('it goes by its text', () {
      expect(uri, read(text));
      expect(uri.hashCode, read(text).hashCode);
      expect({uri, read(text)}, hasLength(1));
      expect(uri == read(text.replaceFirst('%2f', '%2F')), isFalse);
      // From both sides, or a set would depend on who came first.
      expect(uri == dart, isFalse);
      expect(dart == uri, isFalse);
    });

    test('what escapes do not touch is as Dart has it', () {
      expect(uri.scheme, 'https');
      expect(uri.host, 'h.example');
      expect(uri.port, 8443);
      expect(uri.origin, dart.origin);
      expect(uri.isScheme('HTTPS'), isTrue);
      expect(uri.isScheme('http'), isFalse);
      expect(uri.pathSegments, ['a/b', '~c']);
      expect(uri.queryParameters, {'d': '/', 'g': ''});
      expect(uri.queryParametersAll, {
        'd': ['e f', '/'],
        'g': [''],
      });
      expect(uri.data, isNull);
      expect(uri.toFilePath, throwsUnsupportedError);
      for (final other in [text, 'http://h/%2f', 'http://h?%2f']) {
        final (ours, its) = (read(other), Uri.parse(other));
        expect(ours.isAbsolute, its.isAbsolute);
        expect(ours.hasScheme, its.hasScheme);
        expect(ours.hasAuthority, its.hasAuthority);
        expect(ours.hasPort, its.hasPort);
        expect(ours.port, its.port);
        expect(ours.hasQuery, its.hasQuery);
        expect(ours.hasFragment, its.hasFragment);
        expect(ours.hasEmptyPath, its.hasEmptyPath);
        expect(ours.hasAbsolutePath, its.hasAbsolutePath);
      }
    });

    test('resolving against it keeps the escapes of both', () {
      final to = read('https://h.example/a%2fb/i%2fj');
      final base = read('https://h.example/a%2fb/c?d=%2f');
      expect(base.resolve('i%2fj'), to);
      expect(base.resolveUri(to), to);
      expect(base.resolveUri(Uri(path: 'k')), base.resolve('k'));
      expect(() => base.resolve('http://['), throwsFormatException);
    });

    test('replacing a part keeps the others, and the new one, as they are '
        'written', () {
      final base = read('https://h/a%2fb?c=%2f#d%2f');
      for (final (got, now) in [
        (base.replace(query: 'x=%7e'), 'https://h/a%2fb?x=%7e#d%2f'),
        (base.replace(query: '/%2e%2e/'), 'https://h/a%2fb?/%2e%2e/#d%2f'),
        (base.replace(path: 'x%7e/%2e/y'), 'https://h/x%7e/y?c=%2f#d%2f'),
        (base.replace(fragment: '%7e'), 'https://h/a%2fb?c=%2f#%7e'),
        (base.replace(userInfo: '%7e'), 'https://%7e@h/a%2fb?c=%2f#d%2f'),
        (base.replace(host: 'k', port: 1), 'https://k:1/a%2fb?c=%2f#d%2f'),
        (base.replace(scheme: 'http'), 'http://h/a%2fb?c=%2f#d%2f'),
        (base.replace(scheme: 'ftp'), 'ftp://h/a%2Fb?c=%2F#d%2F'),
        // Dart writes these out, and what stands in them is no escape yet.
        (
          base.replace(pathSegments: ['x/y', '100%25']),
          'https://h/x%2Fy/100%2525?c=%2f#d%2f',
        ),
        (
          base.replace(queryParameters: {'x': '%2f'}),
          'https://h/a%2fb?x=%252f#d%2f',
        ),
        (base.replace(), 'https://h/a%2fb?c=%2f#d%2f'),
      ]) {
        expect('$got', now);
      }
      expect(
        () => base.replace(path: 'x', pathSegments: ['x']),
        throwsArgumentError,
      );
      expect(
        () => base.replace(query: 'x', queryParameters: {'x': 'y'}),
        throwsArgumentError,
      );
      expect('${base.removeFragment()}', 'https://h/a%2fb?c=%2f');
      expect('${base.normalizePath()}', '$base');
    });

    test('it travels between isolates', () async {
      final back = await Isolate.run(() => uri.resolve('/i%2fj'));
      expect('$back', 'https://u%2fv:w@h.example:8443/i%2fj');
      expect(await Isolate.run(() => uri), uri);
    });
  });
}

/// The two classes that Dart's own [Uri] comes in for an http address.
final _dartsOwn = anyOf(
  Uri.parse('http://h/a').runtimeType,
  Uri.parse('http://h/a%2Fb').runtimeType,
);
