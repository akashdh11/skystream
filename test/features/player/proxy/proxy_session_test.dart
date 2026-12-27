// What a session says of its source, without a server.
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_net/sky_net.dart';
import 'package:skystream/features/player/data/proxy/cookie_jar.dart';
import 'package:skystream/features/player/data/proxy/proxy_session.dart';
import 'package:skystream/features/player/domain/written_uri.dart';

final _film = Uri.parse('https://a.test/film.mp4');

ProxySession _session({
  Uri? source,
  Map<String, String> headers = const {},
  Map<Uri, Map<String, String>> subtitleHeaders = const {},
  Set<(String, String)> httpsOnly = const {},
}) => ProxySession(
  'id',
  ProxySessionSpec(
    source: source ?? _film,
    headers: headers,
    subtitleHeaders: subtitleHeaders,
    httpsOnly: httpsOnly,
  ),
  everyHostItsOwn,
);

/// What [session] says for [asked], by the names as they are spelled.
Map<String, String> _said(
  ProxySession session, {
  Uri? asked,
  Uri? hop,
  String? range,
}) => {
  for (final (name, value) in session.headersFor(
    hop ?? asked ?? _film,
    asked: asked ?? _film,
    range: range,
  ))
    name: value,
};

void main() {
  group('the headers', () {
    test('of a source that names none are the browser agent and no '
        'packing', () {
      expect(_said(_session()), {
        'User-Agent': kDefaultBrowserUserAgent,
        'Accept-Encoding': 'identity',
      });
    });

    test('are spelled as the source spells them, each once; the last word on a '
        'name counts', () {
      final said = _said(
        _session(
          headers: const {
            'user-agent': 'Sky/1',
            'REFERER': 'https://one/',
            'Referer': 'https://two/',
          },
        ),
      );
      expect(said, {
        'user-agent': 'Sky/1',
        'Referer': 'https://two/',
        'Accept-Encoding': 'identity',
      });
    });

    test('never say how the request is sent, or which part of the file it '
        'wants: that is the player\'s', () {
      final said = _said(
        _session(
          headers: const {
            'Accept-Encoding': 'gzip',
            'Connection': 'close',
            'Content-Length': '3',
            'If-Range': '"1"',
            'Range': 'bytes=7-',
            'Transfer-Encoding': 'chunked',
          },
        ),
        range: 'bytes=0-',
      );
      expect(said, {
        'User-Agent': kDefaultBrowserUserAgent,
        'Accept-Encoding': 'identity',
        'Range': 'bytes=0-',
      });
    });

    test('that no header can hold are left out, each alone', () {
      final said = _said(
        _session(
          headers: const {
            'X-Title': 'Amélie',
            'X-Split': 'a\r\nX-Other: b',
            'User-Agent': 'Skÿ',
            'X-Good': 'yes',
          },
        ),
      );
      expect(said, {
        // As if the source had named none.
        'User-Agent': kDefaultBrowserUserAgent,
        'X-Good': 'yes',
        'Accept-Encoding': 'identity',
      });
    });

    test('hold a Host for the source\'s own server, on every address of it and '
        'on no other', () {
      final session = _session(headers: const {'Host': 'live.test'});
      for (final (address, host) in [
        ('https://a.test/film.mp4', 'live.test'),
        ('https://a.test/other/seg.ts', 'live.test'),
        ('https://a.test:8443/film.mp4', null),
        ('http://a.test/film.mp4', null),
        ('https://b.test/film.mp4', null),
      ]) {
        final uri = Uri.parse(address);
        expect(_said(session, asked: uri)['Host'], host, reason: address);
        // Where a redirect led.
        expect(_said(session, hop: uri)['Host'], host, reason: address);
      }
    });
  });

  test("an Authorization goes to the source's own server however many others a "
      'manifest names, and to the last of those', () {
    final session = _session(headers: const {'authorization': 'Bearer x'});
    Uri at(int number) => Uri.parse('https://n$number.test/seg.ts');
    for (var number = 0; number <= 4096; number++) {
      session.trusted!.add(at(number));
    }
    String? said(Uri asked) => _said(session, asked: asked)['authorization'];
    expect(said(_film), 'Bearer x');
    expect(said(at(4096)), 'Bearer x');
    expect(said(at(0)), isNull);
  });

  group('the cookies', () {
    test('of the source go out as they are written until a server sets '
        'one', () {
      const odd = 'sid="a b" ; t=2;; q';
      final session = _session(headers: const {'cookie': odd});
      expect(_said(session)['cookie'], odd);
      session.jar.store(_film, ['t=3; Path=/', 'n=1; Path=/']);
      final cookies = _said(session)['Cookie']!;
      expect(cookies, contains('n=1'));
      expect(cookies, contains('t=3'));
      expect(cookies, isNot(contains('t=2')));
      // Those that its server set are for its server.
      final elsewhere = _said(session, asked: Uri.parse('https://b.test/'));
      expect(elsewhere.toString(), isNot(contains('n=1')));
    });

    test('that no header can hold don\'t cost the others', () {
      final said = _said(_session(headers: const {'Cookie': 'a=1; b=é; c=3'}));
      expect(said['Cookie'], allOf(contains('a=1'), contains('c=3')));
      expect(said['Cookie'], isNot(contains('b=')));
    });
  });

  group("a site check's cookie for https alone", () {
    final subtitle = Uri.parse('https://a.test/en.vtt');
    ProxySession checked() => _session(
      headers: const {'cookie': 'sid=1;q; cf_clearance=good'},
      subtitleHeaders: {
        subtitle: const {'Cookie': 'cf_clearance=good'},
      },
      httpsOnly: const {('cf_clearance', 'good')},
    );

    test('goes to every https address and to no http one, on its own site or '
        "another, named by a playlist or by a redirect; the source's others "
        'go along', () {
      final session = checked();
      for (final (address, cookies) in [
        ('https://a.test/2.ts', 'sid=1;q; cf_clearance=good'),
        ('https://b.test/2.ts', 'sid=1;q; cf_clearance=good'),
        ('http://a.test/2.ts', 'sid=1; q'),
        ('http://b.test/2.ts', 'sid=1; q'),
      ]) {
        final there = Uri.parse(address);
        for (final asked in [there, _film]) {
          final said = _said(session, asked: asked, hop: there);
          expect(said['cookie'], cookies, reason: '$asked to $there');
        }
      }
    });

    test('is not in what a server adds to over http, and a subtitle that has '
        'nothing else sends none there', () {
      final session = checked();
      final open = Uri.parse('http://a.test/2.ts');
      session.jar.store(open, ['n=1; Path=/']);
      expect(_said(session, asked: open)['Cookie'], 'sid=1; n=1');
      final said = _said(
        session,
        asked: subtitle,
        hop: Uri.parse('http://b.test/en.vtt'),
      );
      expect(said.keys, isNot(contains('Cookie')));
    });

    test("stays off plain http on an interceptor's way too", () {
      final session = checked();
      session.lend(session.headersFor(_film, asked: _film), asked: _film);
      const cookie = ('cf_clearance', 'good');
      expect(session.asSentTo(_film, cookie), cookie);
      expect(session.asSentTo(Uri.parse('https://b.test/2'), cookie), cookie);
      for (final open in ['http://a.test/2', 'http://b.test/2']) {
        expect(session.asSentTo(Uri.parse(open), cookie), isNull);
        expect(session.asSentTo(Uri.parse(open), ('sid', '1')), ('sid', '1'));
      }
    });

    test("stays off plain http on an interceptor's way also once the server "
        'has set another in its place', () {
      final session = checked();
      session.jar.store(_film, ['cf_clearance=new; Path=/; Secure']);
      session.lend(session.headersFor(_film, asked: _film), asked: _film);
      const renewed = ('cf_clearance', 'new');
      expect(session.asSentTo(_film, renewed), renewed);
      expect(session.asSentTo(Uri.parse('http://a.test/2'), renewed), isNull);
    });
  });

  test("the source's own cookie stays its own when a server sets it again, "
      'also for a subtitle that has none', () {
    final subtitle = Uri.parse('https://a.test/en.vtt');
    final session = _session(
      headers: const {'Cookie': 'sid=1'},
      subtitleHeaders: {
        subtitle: const {'Referer': 'https://site.test/'},
      },
    );
    session.jar.store(_film, ['sid=1; Path=/', 'n=1; Path=/']);
    for (final asked in [_film, subtitle]) {
      session.lend(session.headersFor(asked, asked: asked), asked: asked);
    }
    final elsewhere = Uri.parse('https://cdn.test/2.ts');
    expect(session.asSentTo(elsewhere, ('sid', '1')), ('sid', '1'));
    expect(session.asSentTo(elsewhere, ('n', '1')), isNull);
  });

  test("a subtitle's own cookie stays its own when a server sets it again for "
      'the film', () {
    final subtitle = Uri.parse('https://a.test/en.vtt');
    final session = _session(
      headers: const {'Referer': 'https://site.test/'},
      subtitleHeaders: {
        subtitle: const {'Cookie': 'sid=1'},
      },
    );
    session.jar.store(_film, ['sid=1; Path=/']);
    session.lend(session.headersFor(_film, asked: _film), asked: _film);
    final elsewhere = Uri.parse('https://cdn.test/fr.vtt');
    expect(session.asSentTo(elsewhere, ('sid', '1')), ('sid', '1'));
  });

  test('a subtitle is known by its address, however the app writes it', () {
    for (final (written, asked) in [
      ('https://s.test/a.vtt', 'https://s.test/a.vtt'),
      ('https://s.test:443/a.vtt#here', 'https://s.test/a.vtt'),
      ('https://s.test', 'https://s.test/'),
      ('https://s.test/%2fa.vtt?k=%7e', 'https://s.test/%2fa.vtt?k=%7e'),
    ]) {
      final session = _session(
        headers: const {'Cookie': 'film=1'},
        subtitleHeaders: {
          parseAsWritten(written)!: const {'Referer': 'https://s.test/'},
        },
      );
      final said = _said(session, asked: parseAsWritten(asked));
      expect(said, {
        'User-Agent': kDefaultBrowserUserAgent,
        'Referer': 'https://s.test/',
        'Accept-Encoding': 'identity',
      }, reason: written);
    }
  });

  group('the store', () {
    const spec = {'X': '1'};
    ProxySession open(SessionStore store) =>
        store.open(ProxySessionSpec(source: _film, headers: spec));

    test('gives ids that nobody can guess', () {
      final store = SessionStore(everyHostItsOwn, max: 100);
      final ids = {for (var i = 0; i < 100; i++) open(store).id};
      expect(ids, hasLength(100));
      for (final id in ids) {
        expect(id, matches(RegExp(r'^[0-9a-f]{16}$')));
      }
    });

    test('gives the session that is there for an id that it knows, with its '
        'cookies only to who joins it', () {
      final store = SessionStore(everyHostItsOwn);
      const id = '0123456789abcdef';
      final spec = ProxySessionSpec(source: _film);
      final first = store.open(spec, id: id);
      expect(first.id, id);
      first.jar.store(_film, ['seen=1']);
      expect(store.open(spec, id: id, joins: true), same(first));
      expect(_said(first)['Cookie'], 'seen=1');
      expect(store.open(spec, id: id), same(first));
      expect(_said(first), isNot(contains('Cookie')));
      first.jar.store(_film, ['seen=2']);
      store.close(id);
      expect(_said(store.open(spec, id: id)), isNot(contains('Cookie')));
    });

    test('drops the one that was used longest ago', () {
      final store = SessionStore(everyHostItsOwn, max: 3);
      final [first, second, third] = [for (var i = 0; i < 3; i++) open(store)];
      expect(store.find(first.id), same(first));
      final fourth = open(store);
      expect(store.length, 3);
      expect(store.find(second.id), isNull);
      for (final kept in [first, third, fourth]) {
        expect(store.find(kept.id), same(kept));
      }
      store.close(first.id);
      expect(store.find(first.id), isNull);
      store.clear();
      expect(store.length, 0);
    });
  });
}
