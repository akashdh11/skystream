// Cookies: how a Cookie header is read, and what a stream's servers set.
import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/features/player/data/proxy/cookie_jar.dart';

/// What the app's `SiteKeys` says of the names here: `test` and `co.uk` are
/// open to everyone.
String siteOf(String host) {
  final labels = host.split('.');
  final length = host.endsWith('co.uk') ? 3 : 2;
  return labels.length <= length
      ? host
      : labels.sublist(labels.length - length).join('.');
}

void main() {
  group('cookiePairs', () {
    test('reads the pairs in order, and drops a part with no name or '
        'no =', () {
      expect(cookiePairs('a=1; b=2=3;  ; c; =x;d=;\te = 4 '), [
        ('a', '1'),
        ('b', '2=3'),
        ('d', ''),
        ('e', '4'),
      ]);
      expect(cookiePairs(''), isEmpty);
      expect(cookiePairs(null), isEmpty);
    });

    test('leaves out a pair that no header can hold, that one alone', () {
      expect(
        cookiePairs('a=1; title=Füm; n\xfc=1; two=a\nb; del=\x7f; spaced=a b'),
        [('a', '1'), ('spaced', 'a b')],
      );
    });
  });

  group('SessionCookieJar', () {
    final cdn = Uri.parse('https://cdn.test/live/index.m3u8');
    late SessionCookieJar jar;

    setUp(() => jar = SessionCookieJar(siteOf));

    /// The cookies of a request to [host].
    String at(String host) => jar.header(Uri.parse('https://$host/seg0.ts'));

    test('what a server sets comes back to that host, and to no other', () {
      expect(jar.isEmpty, isTrue);
      jar.store(cdn, ['tok=a=b; Path=/; HttpOnly', 'two=2']);
      expect(jar.isEmpty, isFalse);
      expect(at('cdn.test'), 'tok=a=b; two=2');
      expect(at('CDN.test.'), 'tok=a=b; two=2');
      expect(at('sub.cdn.test'), '');
      expect(at('other.test'), '');
    });

    test('with a Domain it goes to that domain and all below it', () {
      jar.store(Uri.parse('https://a.cdn.test./'), [
        'tok=1; domain = .CDN.test.',
      ]);
      for (final host in ['a.cdn.test', 'x.b.cdn.test', 'cdn.test']) {
        expect(at(host), 'tok=1', reason: host);
      }
      expect(at('xcdn.test'), '');
      expect(at('test'), '');
      jar.store(Uri.parse('https://a.site.co.uk/'), [
        'tok=2; Domain=site.co.uk',
      ]);
      expect(at('b.site.co.uk'), 'tok=2');
    });

    test('a Secure one goes over https alone', () {
      jar.store(cdn, ['tok=1; Path=/;  secure ;HttpOnly', 'open=2']);
      expect(at('cdn.test'), 'tok=1; open=2');
      expect(jar.header(Uri.parse('http://cdn.test/seg0.ts')), 'open=2');
    });

    test('over http none is set as Secure, and none that is gets another value '
        'or an end', () {
      jar.store(cdn, ['tok=1; Secure', 'open=2']);
      jar.store(Uri.parse('http://cdn.test/'), [
        'tok=evil',
        'tok=; Max-Age=0',
        'late=3; Secure',
        'open=4',
      ]);
      expect(at('cdn.test'), 'tok=1; open=4');
      jar.store(cdn, ['tok=5']);
      expect(at('cdn.test'), 'open=4; tok=5');
    });

    test('over http none takes the place of a Secure one above it or '
        'below', () {
      for (final (held, sent) in [
        ('tok=1; Secure; Domain=cdn.test', 'tok=evil'),
        ('tok=1; Secure; Domain=cdn.test', 'tok=evil; Domain=a.cdn.test'),
        ('tok=1; Secure', 'tok=evil; Domain=cdn.test'),
      ]) {
        jar = SessionCookieJar(siteOf)
          ..store(Uri.parse('https://a.cdn.test/'), [held])
          ..store(Uri.parse('http://a.cdn.test/'), [sent, 'tick=2']);
        expect(at('a.cdn.test'), 'tok=1; tick=2', reason: '$held, then $sent');
        expect(at('b.cdn.test'), isNot(contains('evil')), reason: sent);
      }
      // Beside it, or on another site, the name is free.
      jar = SessionCookieJar(siteOf)
        ..store(Uri.parse('https://a.cdn.test/'), ['tok=1; Secure'])
        ..store(Uri.parse('http://b.cdn.test/'), ['tok=2'])
        ..store(Uri.parse('http://a.far.test/'), ['tok=3; Domain=far.test']);
      expect(at('a.cdn.test'), 'tok=1');
      expect(at('b.cdn.test'), 'tok=2');
      expect(at('far.test'), 'tok=3');
    });

    test('over http none hides a Secure one that comes later', () {
      final here = Uri.parse('https://a.cdn.test/');
      jar
        ..store(Uri.parse('http://a.cdn.test/'), ['tok=evil', 'tick=2'])
        ..store(here, ['tok=1; Domain=cdn.test; Secure']);
      expect(at('a.cdn.test'), 'tok=1; tick=2');
      expect(jar.header(Uri.parse('http://a.cdn.test/')), 'tok=evil; tick=2');
      // The host's own over https counts, Secure or not.
      jar.store(here, ['tok=own']);
      expect(at('a.cdn.test'), contains('tok=own'));
    });

    test('until it is told the sites, a server speaks for its own host and '
        'those below', () {
      jar = SessionCookieJar()
        ..store(Uri.parse('https://a.cdn.test/'), [
          'up=1; Domain=cdn.test',
          'own=2; Domain=a.cdn.test',
        ]);
      expect(at('a.cdn.test'), 'own=2; up=1');
      expect(at('b.a.cdn.test'), 'own=2');
      expect(at('cdn.test'), '');
    });

    test('a Domain that is not for the server to name leaves it the '
        "host's own", () {
      for (final (host, domain, others) in [
        ('a.cdn.test', 'evil.test', ['evil.test', 'a.evil.test']),
        ('a.cdn.test', 'b.a.cdn.test', ['b.a.cdn.test']),
        ('a.cdn.test', 'dn.test', ['dn.test', 'b.cdn.test']),
        ('a.cdn.test', 'test', ['test', 'cdn.test', 'other.test']),
        ('a.cdn.test', '.test.', ['test', 'cdn.test', 'other.test']),
        ('a.cdn.test', '', ['cdn.test', 'b.a.cdn.test']),
        ('a.site.co.uk', 'co.uk', ['co.uk', 'other.co.uk', 'b.site.co.uk']),
        ('localhost', 'localhost', ['a.localhost']),
        ('10.0.0.1', '10.0.0.1', ['1.10.0.0.1']),
        ('10.0.0.1', '0.0.1', ['0.0.1', '9.0.0.1']),
        // The same address, in ways that a system reads too.
        ('10.0.1', '0.1', ['0.1', '192.168.0.1']),
        ('0x0a.0.0.0x1', '0.0x1', ['0.0x1']),
        ('[::ffff:10.0.0.1]', '0.0.1', ['9.0.0.1']),
      ]) {
        jar = SessionCookieJar(siteOf)
          ..store(Uri.parse('https://$host/'), ['tok=1; Domain=$domain']);
        expect(at(host), 'tok=1', reason: '$domain for $host');
        for (final other in others) {
          expect(at(other), '', reason: '$domain for $host, at $other');
        }
      }
    });

    test("the source's cookies come first, and a server's takes the place of "
        'its namesake', () {
      jar.store(cdn, ['b=new', 'd=4']);
      expect(
        jar.header(cdn, source: 'a=1; b=old; c=3'),
        'a=1; b=new; c=3; d=4',
      );
    });

    test("of the source's a later one takes the place of its namesake", () {
      expect(jar.header(cdn, source: 'a=1; b=2; a=3'), 'a=3; b=2');
    });

    test("keep is asked about the source's alone", () {
      jar.store(cdn, ['srv=1']);
      expect(
        jar.header(cdn, source: 'a=1; b=2', keep: (name) => name == 'b'),
        'b=2; srv=1',
      );
    });

    test("a host's own cookie counts more than its domain's, and that one more "
        "than a wider domain's", () {
      final host = Uri.parse('https://a.cdn.test/');
      jar.store(host, [
        'tok=own',
        'tok=near; Domain=a.cdn.test',
        'tok=wide; Domain=cdn.test',
      ]);
      expect(at('a.cdn.test'), 'tok=own');
      expect(at('b.a.cdn.test'), 'tok=near');
      expect(at('cdn.test'), 'tok=wide');
      // One is taken away where it was set.
      jar.store(host, ['tok=; Max-Age=0']);
      expect(at('a.cdn.test'), 'tok=near');
    });

    test('one that is over is taken away', () {
      for (final over in [
        'Max-Age=0',
        'max-age = -1',
        'Expires=Thu, 01 Jan 1970 00:00:00 GMT',
        'expires=Thu, 01-Jan-1970 00:00:10 GMT',
        'Max-Age=0; Expires=Fri, 31 Dec 9999 23:59:59 GMT',
        'Max-Age=60; Max-Age=0',
      ]) {
        jar = SessionCookieJar()
          ..store(cdn, ['tok=1', 'other=2'])
          ..store(cdn, ['tok=1; $over']);
        expect(jar.header(cdn), 'other=2', reason: over);
        jar.store(cdn, ['other=; $over']);
        expect(jar.isEmpty, isTrue, reason: over);
      }
    });

    test('one that is not over stays, and what cannot be read says '
        'nothing', () {
      for (final lasting in [
        'Max-Age=60',
        'Expires=Fri, 31 Dec 9999 23:59:59 GMT',
        'Max-Age=60; Expires=Thu, 01 Jan 1970 00:00:00 GMT',
        'Max-Age=soon',
        'Max-Age=0x0',
        'Max-Age',
        'Expires=0',
        'Expires=never',
        'Expires',
      ]) {
        jar = SessionCookieJar()..store(cdn, ['tok=1; $lasting']);
        expect(jar.header(cdn), 'tok=1', reason: lasting);
      }
    });

    test('one goes when its time is over', () {
      var now = DateTime.utc(2026, 12, 22, 12);
      jar = SessionCookieJar(siteOf, () => now)
        ..store(cdn, [
          'age=1; Max-Age=60',
          'date=2; Expires=Tue, 22 Dec 2026 12:01:00 GMT',
          'both=3; Max-Age=61; Expires=Tue, 22 Dec 2026 12:00:10 GMT',
          'ever=4; Max-Age=99999999999999999',
          'gate=5; Max-Age=60; Secure',
        ]);
      now = now.add(const Duration(seconds: 59));
      expect(jar.header(cdn), 'age=1; date=2; both=3; ever=4; gate=5');
      now = now.add(const Duration(seconds: 1));
      expect(jar.header(cdn), 'both=3; ever=4');
      // A Secure one that is over keeps no name.
      jar.store(Uri.parse('http://cdn.test/'), ['gate=6']);
      expect(jar.header(cdn), 'both=3; ever=4; gate=6');
      now = now.add(const Duration(days: 401));
      expect(jar.header(cdn), 'gate=6');
    });

    test('a line that is no cookie is passed over', () {
      jar.store(cdn, ['', ';', 'novalue', '=x', '; tok=1', 'ok=1']);
      expect(jar.header(cdn), 'ok=1');
    });

    test('one that no header can hold is not kept, and costs no other', () {
      jar.store(cdn, ['tok=1', 'title=F\xc3\xbcm', 'tok=\xfc', 'two=a b']);
      expect(jar.header(cdn), 'tok=1; two=a b');
    });

    test('one of more than 4 KB is not kept', () {
      final most = 'x' * (4096 - 'tok'.length);
      jar
        ..store(cdn, ['tok=$most'])
        ..store(cdn, ['tok=${most}y', '${'n' * 4096}=y']);
      expect(jar.header(cdn), 'tok=$most');
    });

    test('of more than 50 for a place the last ones set are kept', () {
      jar
        ..store(cdn, [for (var i = 0; i < 50; i++) 'c$i=1'])
        ..store(cdn, ['c0=2', 'c50=1', 'all=1; Domain=cdn.test']);
      expect(cookiePairs(jar.header(cdn)), [
        ('all', '1'),
        for (var i = 2; i < 50; i++) ('c$i', '1'),
        ('c0', '2'),
        ('c50', '1'),
      ]);
    });

    test('of more than 50 places the last ones used are kept', () {
      for (var i = 0; i < 50; i++) {
        jar.store(Uri.parse('https://h$i.test/'), ['tok=$i']);
      }
      expect(at('h0.test'), 'tok=0');
      jar.store(Uri.parse('https://h50.test/'), ['tok=50']);
      expect(at('h0.test'), 'tok=0');
      expect(at('h1.test'), '');
      expect(at('h2.test'), 'tok=2');
      expect(at('h50.test'), 'tok=50');
    });

    test('many from plain http push no Secure one out', () {
      jar.store(cdn, ['tok=1; Secure']);
      jar.store(Uri.parse('http://cdn.test/'), [
        for (var i = 0; i < 60; i++) 'c$i=1',
        'tok=evil',
      ]);
      for (var i = 0; i < 60; i++) {
        jar.store(Uri.parse('http://h$i.test/'), ['a=1']);
      }
      final sent = cookiePairs(jar.header(cdn));
      expect(sent.first, ('tok', '1'));
      expect(sent, hasLength(50));
      // Among Secure ones alone the last ones set are kept.
      jar.store(cdn, [for (var i = 0; i < 60; i++) 's$i=1; Secure']);
      expect(cookiePairs(jar.header(cdn)), [
        for (var i = 10; i < 60; i++) ('s$i', '1'),
      ]);
    });

    test('its text shows no cookie', () {
      jar.store(cdn, ['tok=abc']);
      expect('$jar', "Instance of 'SessionCookieJar'");
    });
  });
}
