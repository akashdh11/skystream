import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_mpv/src/engine/request_headers.dart';

void main() {
  test("a source's headers go out as it spells them", () {
    const own = {
      'Referer': 'https://film.example/',
      'cookie': 'made=up; more="1, 2"',
      'X-Pass': '\tmade up ~',
      'Host': 'film.example',
      r"!#$%&'*+-.^_`|~0aZ": '1',
    };
    expect(sendableHeaders(own), own);
  });

  test('what HTTP cannot carry, and what has no value, is left out', () {
    for (final name in [
      '',
      ' ',
      'Not a name',
      'X-Pass:',
      'X-Ü',
      'X\n',
      'X\x00',
    ]) {
      expect(sendableHeaders({name: '1'}), isEmpty, reason: '"$name"');
    }
    for (final value in [
      ...['', ' ', '\t', 'a\r\nX-More: b', 'a\nb', 'a\r', 'a\n'],
      ...['a\x00b', 'a\x1b', 'a\x7f'],
    ]) {
      expect(sendableHeaders({'X-Pass': value}), isEmpty, reason: '"$value"');
    }
  });

  test('letters outside ASCII are for mpv, not for dart:io', () {
    for (final value in ['ü', 'a हिन्दी b', '😀']) {
      final own = {'X-Pass': value, 'X-Next': '1'};
      expect(sendableHeaders(own), own);
      expect(headersForHop([Uri.parse('http://1.example/a')], own), {
        'X-Next': '1',
      });
    }
  });

  test('what each request says by itself is left out', () {
    for (final name in [
      ...['Range', 'IF-RANGE', 'If-Match', 'If-None-Match'],
      ...['If-Modified-Since', 'if-unmodified-since', 'Accept-Encoding'],
      ...['Connection', 'Content-Length', 'Transfer-Encoding'],
    ]) {
      expect(sendableHeaders({name: '1'}), isEmpty, reason: name);
    }
  });

  group('on the way through redirects', () {
    const own = {
      'Cookie': 'made=up',
      'AUTHORIZATION': 'made up',
      'host': 'film.example',
      'Range': 'bytes=0-9',
    };
    List<String> namesFor(List<String> hops) => [
      ...headersForHop([for (final hop in hops) Uri.parse(hop)], own).keys,
    ];
    const everywhere = ['Cookie'];
    const all = ['Cookie', 'AUTHORIZATION', 'host'];
    const source = 'http://1.example/a';

    test('all of them go to the source itself', () {
      expect(namesFor([source]), all);
      for (final same in [
        'http://1.example/b?c',
        'http://1.example:80/',
        'HTTP://1.EXAMPLE',
      ]) {
        expect(namesFor([source, same]), all, reason: same);
      }
    });

    test(
      'another scheme, host or port gets neither Authorization nor Host',
      () {
        for (final other in [
          'https://1.example/a',
          'http://2.example/a',
          'http://sub.1.example/a',
          'http://1.example:8080/a',
        ]) {
          expect(namesFor([source, other]), everywhere, reason: other);
          expect(namesFor([other, source]), everywhere, reason: other);
        }
      },
    );

    test('back at the source, Host goes along again, Authorization never', () {
      const away = 'https://2.example/a';
      expect(namesFor([source, away, source]), ['Cookie', 'host']);
      expect(namesFor([source, away, source, source]), ['Cookie', 'host']);
      expect(namesFor([source, away, away]), everywhere);
    });
  });
}
