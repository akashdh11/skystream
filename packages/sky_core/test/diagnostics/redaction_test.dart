import 'dart:math' show Random;

import 'package:sky_core/sky_core.dart';
import 'package:test/test.dart';

import 'best_of_five.dart';

const corpus = <String>[
  'GET https://api.themoviedb.org/3/movie/550?api_key=supersecret123 failed with 401',
  'Authorization: Bearer abcdefghij0123456789',
  'header Basic dXNlcjpwYXNzd29yZA==',
  'jwt eyJhbGciOiJIUzI1NiJ9.eyJzdWIiOiIxMjM0NSJ9.c2lnbmF0dXJl',
  '"client_secret": "CCC"',
  'password=hunter2&next=1',
  'X-Amz-Signature=abcdef0123',
  'refresh_token: RRRRRR',
  'AUTH_TOKEN=zzz',
  'sent Bearer abcdefghij0123456789',
  'authorization=abcdef0123',
  'apikey=abc12345',
  'GET https://api.themoviedb.org/3/account?session_id=abc123 failed',
  '{"session_id":"abc123"}',
  'plain line with nothing to hide',
  'Bootstrap: loaded 12 extensions in 340 ms',
  '',
  // Cookies (Ruling 2F-48): a header dump, a JSON field, a map's toString(),
  // a query-style field, and a clearance on its own.
  'Cookie: cf_clearance=abc123; __cf_bm=def456',
  'Set-Cookie: session=s3ss; Path=/; HttpOnly',
  '{"cookies":"a=b; c=d","url":"x"}',
  "{'cookie': 'a=b; c=d'}",
  '{Cookie: a=b; c=d, User-Agent: Engine/9}',
  'headers {cookies: {cf_clearance: abc123}}',
  'cookie=a%3Db&next=1',
  'sent cf_clearance=abc123 to the site',
  '{"cf_clearance":"abc123","x":1}',
  'cookie consent banner shown',
  'the clearance lapsed after 15 min',
  // Cloudflare's cookies (Ruling 2F-56): by name anywhere, as name/value
  // records (JSON either way round, StoredCookie's own, Kotlin's), and fields
  // whose compound name ends in cookie or cookies; then lines that must stay.
  'cookies cf_clearance=abc123; __cf_bm=def456',
  '[cf_clearance=abc (domain .a.test, path /), __cf_bm=def (domain .a.test)]',
  'cf_chl_rc_ni=1; cf_chl_prog=x2; __cflb=0H28vzQ7jj; _cfuvid=AbC.1-x',
  '{cf_clearance: abc, __cf_bm: def}',
  '[{"name":"cf_clearance","value":"abc","domain":".a.test"}]',
  '{"value":"abc","name":"__cf_bm"}',
  '{ "name" : "_cfuvid" , "value" : "abc" }',
  '{n: cf_clearance, v: abc, d: .a.test}',
  '{"n":"cf_chl_2","v":"abc","d":".a.test"}',
  'Cookie(name=__cflb, value=abc, domain=.a.test)',
  'requestCookies: session=abc',
  'X-Cookie: session=abc',
  'Set-Cookie2: session=abc',
  '{"sessionCookie":"abc","x":1}',
  'Cookies: none',
  'cfg=1',
  'scfx=2',
  'fortunecookie: 3 left',
  'cookiesEnabled=true; next=1',
  'cf_clearance_missing: true',
  // A credential percent-encoded inside another address (plan 3A, Task
  // 3A-8's fix round): a redirect's target naming the original.
  'uri = http://block.test/?url=https%3A%2F%2Fapi.themoviedb.org%2F3%2Fmovie'
      '%2F550%3Fapi_key%3Dsupersecret123%26language%3Den-US',
];
void main() {
  test(
    'the keyword check never lets through a secret the full patterns catch',
    () {
      for (final a in corpus) {
        for (final b in corpus) {
          final line = '$a $b';
          expect(
            redactSecrets(line),
            redactSecretsUnfiltered(line),
            reason: line,
          );
        }
      }
    },
  );
  test('ordinary entries run no pattern at all', () {
    debugRedactionPasses = 0;
    for (var i = 0; i < 1000; i++) {
      redactSecrets('player: buffered 12.4 s at 1080p, entry $i');
    }
    expect(redactSecrets(''), '');
    expect(debugRedactionPasses, 0);
  });
  test('an entry with a credential runs the patterns once and is redacted', () {
    debugRedactionPasses = 0;
    expect(
      redactSecrets('url?api_key=abc'),
      'url?api_key=$kRedactedPlaceholder',
    );
    expect(debugRedactionPasses, 1);
  });
  test(
    "a session at TMDB, which travels in its addresses, loses its value",
    () {
      expect(
        redactSecrets('/3/account?session_id=abc123&page=1'),
        '/3/account?session_id=$kRedactedPlaceholder&page=1',
      );
      expect(redactSecrets('session 4 began'), 'session 4 began');
    },
  );
  test(
    'stays fast on a long line that has a keyword and nothing to redact',
    () {
      final line = '${'x' * 20000} token';
      expect(
        bestOfFive(() => redactSecrets(line)),
        lessThan(const Duration(milliseconds: 1000)),
      );
    },
  );

  group('cookies (Ruling 2F-48)', () {
    test('a Cookie, Set-Cookie, cookie or cookies header or field loses its '
        "whole value: to its closing quote when quoted, else to the line's "
        'end', () {
      const cases = {
        'Cookie: cf_clearance=abc123; __cf_bm=def456': 'Cookie: <redacted>',
        'Set-Cookie: session=s3ss; Path=/; HttpOnly\nthe next line':
            'Set-Cookie: <redacted>\nthe next line',
        '{"cookies":"a=b; c=d","url":"x"}':
            '{"cookies":"<redacted>","url":"x"}',
        r'{"Cookie": "a=\"b\"; c=d", "n": 1}':
            '{"Cookie": "<redacted>", "n": 1}',
        "{'cookie': 'a=b; c=d'}": "{'cookie': '<redacted>'}",
        '{Cookie: a=b; c=d, User-Agent: Engine/9}': '{Cookie: <redacted>',
        'headers {cookies: {cf_clearance: abc123}}':
            'headers {cookies: <redacted>',
        'cookie=a%3Db&next=1': 'cookie=<redacted>',
        'in {"cookies":{"cf_clearance":"abc123"}}': 'in {"cookies":<redacted>',
        '"cookies":"a=b, cut short': '"cookies":<redacted>',
      };
      for (final MapEntry(key: line, value: redacted) in cases.entries) {
        expect(redactSecrets(line), redacted, reason: line);
      }
    });

    test('a cf_clearance loses its value wherever it is', () {
      const cases = {
        'sent cf_clearance=abc123 to the site':
            'sent cf_clearance=<redacted> to the site',
        'pairs a=1; cf_clearance=abc123; b=2':
            'pairs a=1; cf_clearance=<redacted>; b=2',
        '{"cf_clearance":"abc123","x":1}':
            '{"cf_clearance":"<redacted>","x":1}',
        'CF_CLEARANCE: abc123': 'CF_CLEARANCE: <redacted>',
      };
      for (final MapEntry(key: line, value: redacted) in cases.entries) {
        expect(redactSecrets(line), redacted, reason: line);
      }
    });

    test('a line that names a cookie or a clearance without one stays as it '
        'is', () {
      for (final line in [
        'cookie consent banner shown',
        'the clearance lapsed after 15 min',
        'X-Cookie-Id: 5',
        'cookie_consent=yes',
        'mycookie=1',
      ]) {
        expect(redactSecrets(line), line);
      }
    });

    test(
      'the keyword check sends a cookie or a clearance on to the patterns',
      () {
        debugRedactionPasses = 0;
        redactSecrets('Cookie: a=b');
        redactSecrets('cf_clearance=abc');
        expect(debugRedactionPasses, 2);
      },
    );

    test("Cloudflare's cookies lose their value by name anywhere, with = or : "
        '(Ruling 2F-56)', () {
      const cases = {
        'cookies cf_clearance=abc123; __cf_bm=def456':
            'cookies cf_clearance=<redacted>; __cf_bm=<redacted>',
        '[cf_clearance=abc (domain .a.test, path /), __cf_bm=def (domain .a.test)]':
            '[cf_clearance=<redacted> (domain .a.test, path /), '
            '__cf_bm=<redacted> (domain .a.test)]',
        'cf_chl_rc_ni=1; cf_chl_prog=x2; __cflb=0H28vzQ7jj; _cfuvid=AbC.1-x':
            'cf_chl_rc_ni=<redacted>; cf_chl_prog=<redacted>; '
            '__cflb=<redacted>; _cfuvid=<redacted>',
        '{cf_clearance: abc, __cf_bm: def}':
            '{cf_clearance: <redacted>, __cf_bm: <redacted>}',
        '{"__cf_bm":"abc","x":1}': '{"__cf_bm":"<redacted>","x":1}',
      };
      for (final MapEntry(key: line, value: redacted) in cases.entries) {
        expect(redactSecrets(line), redacted, reason: line);
      }
    });

    test("a name/value record of a Cloudflare cookie loses its value: JSON "
        "either way round and any spacing, StoredCookie's {n, v}, and "
        "Kotlin's Cookie(name=, value=) (Ruling 2F-56)", () {
      const cases = {
        '[{"name":"cf_clearance","value":"abc","domain":".a.test"}]':
            '[{"name":"cf_clearance","value":"<redacted>","domain":".a.test"}]',
        '{"value":"abc","name":"__cf_bm"}':
            '{"value":"<redacted>","name":"__cf_bm"}',
        '{ "name" : "_cfuvid" , "value" : "abc" }':
            '{ "name" : "_cfuvid" , "value" : "<redacted>" }',
        '{n: cf_clearance, v: abc, d: .a.test}':
            '{n: cf_clearance, v: <redacted>, d: .a.test}',
        '{v: abc, n: cf_clearance}': '{v: <redacted>, n: cf_clearance}',
        '{"n":"cf_chl_2","v":"abc","d":".a.test"}':
            '{"n":"cf_chl_2","v":"<redacted>","d":".a.test"}',
        'Cookie(name=__cflb, value=abc, domain=.a.test)':
            'Cookie(name=__cflb, value=<redacted>, domain=.a.test)',
      };
      for (final MapEntry(key: line, value: redacted) in cases.entries) {
        expect(redactSecrets(line), redacted, reason: line);
      }
    });

    test('a field whose compound name ends in cookie or cookies is a cookie '
        'field: words joined by -, _ or a capital (Ruling 2F-56)', () {
      const cases = {
        'requestCookies: session=abc': 'requestCookies: <redacted>',
        'X-Cookie: session=abc': 'X-Cookie: <redacted>',
        'Set-Cookie2: session=abc': 'Set-Cookie2: <redacted>',
        'Cookie2: a=b': 'Cookie2: <redacted>',
        '{"sessionCookie":"abc","x":1}': '{"sessionCookie":"<redacted>","x":1}',
        'request_cookies=a%3Db&x=1': 'request_cookies=<redacted>',
        'SET-COOKIE: a=b': 'SET-COOKIE: <redacted>',
        // A cookie field is a cookie field, whatever it holds: "none" goes
        // too, so no value has to be judged harmless.
        'Cookies: none': 'Cookies: <redacted>',
      };
      for (final MapEntry(key: line, value: redacted) in cases.entries) {
        expect(redactSecrets(line), redacted, reason: line);
      }
    });

    test('lines that only look like those stay as they are', () {
      for (final line in [
        'cfg=1',
        'scfx=2',
        'fortunecookie: 3 left',
        'cookiesEnabled=true; next=1',
        'Cookie Policy: accepted',
        'cf_clearance_missing: true',
        'site has no cf_clearance yet',
        'n: 3, v: 4',
        '{"name":"cf_clearance"}',
      ]) {
        expect(redactSecrets(line), line);
      }
    });

    test('stays fast on long lines with a cookie keyword, closed or not', () {
      for (final line in [
        '${'x' * 20000} cookie',
        '${'x' * 20000} clearance',
        '"cookies":"${'x' * 20000}',
        'Cookie: ${'x' * 20000}',
        '${'x' * 20000} cf_bm',
        '${'a' * 20000}Cookie: x',
        '${'a-' * 10000}Cookie: x',
        'n: cf_clearance, ' * 1250,
        '"value":"${'x' * 20000}',
        'v: ${'x' * 20000}',
      ]) {
        expect(
          bestOfFive(() => redactSecrets(line)),
          lessThan(const Duration(milliseconds: 1000)),
          reason: line.length.toString(),
        );
      }
    });
  });

  // Ruling 2E-70: a caller's scrub runs before the patterns, so its
  // placeholder can sit inside a credential. A token or a JWT reads it as part
  // of the match, so the credential goes whole; the values of the other
  // patterns already read it, as their classes stop at neither `<` nor `>`.
  group('a placeholder inside a credential', () {
    test('a bearer token goes whole', () {
      expect(
        redactSecrets('sent Bearer abc<redacted>defghij0123 now'),
        'sent Bearer <redacted> now',
      );
      expect(
        redactSecrets('sent Token ab<redacted>cd now'),
        'sent Token <redacted> now',
      );
      // A short word after Token, with no placeholder, stays, as before.
      expect(redactSecrets('Token ab'), 'Token ab');
    });

    test('a JWT goes whole', () {
      expect(
        redactSecrets(
          'jwt eyJhb<redacted>Ci.eyJzdWIiOiIxMjM0NSJ9.c2lnbm<redacted>F0dXJl',
        ),
        'jwt <redacted>',
      );
      expect(
        redactSecrets('jwt eyJ<redacted>.<redacted>.<redacted> end'),
        'jwt <redacted> end',
      );
    });

    test('a credential value, bare or quoted, goes whole', () {
      expect(
        redactSecrets('token=abc<redacted>def&next=1'),
        'token=<redacted>&next=1',
      );
      expect(
        redactSecrets('{"token":"abc<redacted>def","x":1}'),
        '{"token":"<redacted>","x":1}',
      );
      expect(
        redactSecrets('cf_clearance=ab<redacted>cd; x=1'),
        'cf_clearance=<redacted>; x=1',
      );
      expect(redactSecrets('Cookie: a=<redacted>; b=c'), 'Cookie: <redacted>');
    });

    // On these lines. Not on every text that already holds a placeholder:
    // one glued to a word can join a run on a second pass, which then takes
    // out more (re-check 6, Minor 1, accepted).
    test('redacting twice gives what redacting once does, on the corpus and '
        'placeholders inside a credential', () {
      for (final line in [
        ...corpus,
        'sent Bearer abc<redacted>defghij0123 now',
        'jwt eyJhb<redacted>Ci.eyJzdWIiOiIxMjM0NSJ9.c2lnbm<redacted>F0dXJl',
        'token=abc<redacted>def&next=1',
        '{"token":"abc<redacted>def"}',
      ]) {
        final once = redactSecrets(line);
        expect(redactSecrets(once), once, reason: line);
      }
    });
  });

  // The repo's rule for patterns over plugin text: 100,000 characters of a
  // pattern's worst input in under 200 ms, the best of five warm runs
  // (Ruling 2E-85), each pattern alone (redactSecrets runs every pattern, and
  // the credential name pattern's own cost over a long word is another
  // matter).
  group('each widened pattern, and the JWT scan, stays fast on 100,000 '
      'characters', () {
    String fill(String unit, int length) {
      final out = StringBuffer();
      while (out.length < length) {
        out.write(unit);
      }
      return out.toString().substring(0, length);
    }

    String Function(String) by(String name) {
      final pattern = debugPlaceholderPatterns[name]!;
      return (text) => text.replaceAll(pattern, kRedactedPlaceholder);
    }

    final bearer = by('bearer');
    final assignment = by('assignment');
    final cookie = by('cookie');
    final cloudflare = by('cloudflare');
    final recordByName = by('recordByName');
    final recordByValue = by('recordByValue');
    const jwt = debugRedactJsonWebTokens;
    for (final (name, redact, text) in [
      ('a long bearer token', bearer, 'Bearer ${'a' * 100000}'),
      (
        'a bearer token of placeholders',
        bearer,
        'Bearer ${'<redacted>' * 10000}',
      ),
      (
        'a bearer token of cut placeholders',
        bearer,
        'Bearer ${'a<redacte' * 11111}',
      ),
      ('many token words', bearer, 'Token ' * 16666),
      ('a token word before letters', bearer, '${'Token a' * 14285} x'),
      ('placeholders as the scheme word', bearer, fill('<redacted> ', 100000)),
      ('a placeholder, then spaces', bearer, '<redacted>${' ' * 99990}'),
      (
        'a name and its separator after each placeholder',
        bearer,
        fill('<redacted> access_token = ', 100000),
      ),
      (
        'a placeholder, a long word, then spaces before a separator',
        bearer,
        '<redacted> ${'a' * 50000}${' ' * 49988}=',
      ),
      (
        'a placeholder, then placeholders before a separator',
        bearer,
        '<redacted> ${'<redacted>' * 9998}:',
      ),
      ('a long first JWT part', jwt, 'eyJ${'a' * 100000}'),
      ('a first JWT part of placeholders', jwt, 'eyJ${'<redacted>' * 10000}'),
      ('placeholders and letters in a JWT', jwt, 'eyJ${'a<redacted>' * 9090}'),
      ('a long second JWT part', jwt, 'eyJaaaaa.${'a' * 100000}'),
      (
        'a long third JWT part of placeholders',
        jwt,
        'eyJaaaaa.aaaaa.${'<redacted>' * 10000}',
      ),
      ('many JWT starts', jwt, ' eyJ' * 25000),
      ('many short JWT starts', jwt, ' eyJaaaaa.a' * 9090),
      ('`eyJ-` repeated', jwt, fill('eyJ-', 100000)),
      ('`eyJ<redacted>` repeated', jwt, fill('eyJ<redacted>', 100000)),
      ('`token` repeated', assignment, fill('token', 100000)),
      ('a word run holding `key`', assignment, 'key ${fill('a', 99996)}'),
      ('placeholders as keywords', assignment, fill('<redacted>=', 100000)),
      (
        '`token_` then placeholders',
        assignment,
        'token_${fill('<redacted>', 99994)}',
      ),
      (
        'a placeholder, then spaces, as a keyword',
        assignment,
        '<redacted>${' ' * 99990}',
      ),
      ('a run of name characters', cookie, fill('a', 100000)),
      ('`cookie` repeated', cookie, fill('cookie', 100000)),
      ('placeholders as name words', cookie, fill('<redacted>_', 100000)),
      ('placeholders in joined names', cookie, fill('X-<redacted>-', 100000)),
      ('placeholders before Cookie', cookie, fill('<redacted>Cookie', 100000)),
      // Ruling 2E-85's shapes: a placeholder as the whole cookie name, and
      // the bearer pattern's guard and its separator after a run.
      ('placeholders as cookie names', cookie, fill('<redacted>=', 100000)),
      (
        'joined placeholders as cookie names',
        cookie,
        fill('a_<redacted>:', 100000),
      ),
      (
        'placeholders as Cloudflare names',
        cloudflare,
        fill('<redacted>=', 100000),
      ),
      ('placeholders, Cloudflare', cloudflare, fill('<redacted>', 100000)),
      (
        'a run and a separator after each placeholder',
        bearer,
        fill('<redacted> Q1A2B3C4D5: ', 100000),
      ),
      (
        'a run ending in = with a value after each placeholder',
        bearer,
        fill('<redacted> password="', 100000),
      ),
      (
        'a placeholder, a run, then spaces before a separator',
        bearer,
        '<redacted> Q1A2B3C4D5${' ' * 99978}:',
      ),
      // Ruling 2E-86: a placeholder as a Cloudflare record's name, its head
      // over and over with no value to take.
      (
        "a name-first record's head after a placeholder",
        recordByName,
        fill('<redacted>{"name":"<redacted>","value":}', 100000),
      ),
      (
        "a bare name-first record's head after a placeholder",
        recordByName,
        fill('<redacted> n: <redacted>, v: ,', 100000),
      ),
      (
        'a value-first record with a placeholder for its name',
        recordByValue,
        fill('<redacted>{"value":,"name":"<redacted>"}', 100000),
      ),
      (
        'a bare value-first record with a placeholder for its name',
        recordByValue,
        fill('v: <redacted>, n: <redacted>x', 100000),
      ),
      // Ruling 2E-88: the bearer pattern's guard after a run that ends in a
      // scheme word, and the cookie word's suffixes after a placeholder.
      (
        'a run ending in a scheme word, then a token, after each placeholder',
        bearer,
        fill('<redacted> X-Plex-Token ', 100000),
      ),
      (
        'placeholders as plural cookie names',
        cookie,
        fill('<redacted>s: ', 100000),
      ),
    ]) {
      test(name, () {
        expect(
          bestOfFive(() => redact(text)),
          lessThan(const Duration(milliseconds: 200)),
        );
      });
    }
  });

  // Ruling 2E-75: a caller's scrub can take out a settings text that is, or
  // sits inside, a credential's name or a scheme word. The placeholder then
  // stands where the name or the word would be, so the value still goes.
  group('a placeholder where a name or a scheme word would be', () {
    for (final (line, redacted) in [
      // A settings text `token`, in an OAuth answer and an assignment.
      (
        '{"access_<redacted>":"ya29.SECRETVALUE12345","expires_in":3600}',
        '{"access_<redacted>":"<redacted>","expires_in":3600}',
      ),
      ('<redacted>=SECRETVALUE12345', '<redacted>=<redacted>'),
      // `password` and `secret`.
      ('<redacted>=hunter2xyz', '<redacted>=<redacted>'),
      ('client_<redacted>=SECRETVALUE12345', 'client_<redacted>=<redacted>'),
      // `Bearer` and `Basic`, the scheme word.
      (
        'Authorization: <redacted> SECRETVALUE12345abcdef',
        'Authorization: <redacted> <redacted>',
      ),
      (
        'Authorization: <redacted> dXNlcjpzM2NyM3RwYXNzd29yZA==',
        'Authorization: <redacted> <redacted>',
      ),
      // A user id after the keyword, and before it.
      (
        '{"token_<redacted>":"SECRETVALUE12345"}',
        '{"token_<redacted>":"<redacted>"}',
      ),
      (
        '{"<redacted>_token":"SECRETVALUE12345"}',
        '{"<redacted>_token":"<redacted>"}',
      ),
      // A site name in a cookie's name.
      (
        '<redacted>_cookie=SESSION123456789; other=1',
        '<redacted>_cookie=<redacted>',
      ),
      (
        'X-<redacted>-Cookie: SESSION123456789',
        'X-<redacted>-Cookie: <redacted>',
      ),
      // Before the capital, where the camel prefix is: the whole value goes,
      // every pair of it, as `mysiteCookies: …`'s would.
      (
        '<redacted>Cookies: a=SESSION123456789; b=SESSION987654321',
        '<redacted>Cookies: <redacted>',
      ),
    ]) {
      test(line, () => expect(redactSecrets(line), redacted));
    }

    test('the check passes a text that holds only a placeholder', () {
      debugRedactionPasses = 0;
      expect(redactSecrets('<redacted>=x1'), '<redacted>=<redacted>');
      expect(debugRedactionPasses, 1);
    });

    // A placeholder as the scheme word takes a whole run as its token, and
    // never a credential's name, whatever separator follows it: else the
    // name's value would be left.
    test('a word after a placeholder that is a name keeps its value out', () {
      for (final (line, redacted) in [
        (
          'api_key=<redacted> access_token: SECRETVALUE1',
          'api_key=<redacted> access_token: <redacted>',
        ),
        (
          '<redacted> access_token : SECRETVALUE1',
          '<redacted> access_token : <redacted>',
        ),
        (
          'user=<redacted> password = hunter2xyz',
          'user=<redacted> password = <redacted>',
        ),
        (
          "user=<redacted> access_token' = 'SECRETVALUE1'",
          "user=<redacted> access_token' = '<redacted>'",
        ),
        (
          'user=<redacted> access_token\t=\tSECRETVALUE1',
          'user=<redacted> access_token\t=\t<redacted>',
        ),
        (
          '<redacted> Set-Cookie = SESSION123456789; b=1',
          '<redacted> Set-Cookie = <redacted>',
        ),
      ]) {
        expect(redactSecrets(line), redacted, reason: line);
      }
    });

    // A cookie's name may start right after a placeholder (Ruling 2E-85;
    // the refusal Ruling 2E-75 had is gone, which linear time never needed):
    // one glued to `cookie` is a cookie's name, so its whole value goes, as
    // a placeholder that is the whole name's would.
    test("a placeholder glued to cookie: the cookie's whole value goes", () {
      expect(
        redactSecrets('<redacted>cookie=a; b=c'),
        '<redacted>cookie=<redacted>',
      );
    });

    // The patterns' own placeholders are marks while they run: on a text that
    // holds none, they are no names, and the old answers stand.
    test("the patterns' own placeholders are no names", () {
      expect(redactSecrets('Token abcdefgh1: x'), 'Token <redacted>: x');
      expect(
        redactSecrets('Bearer abcdefgh1:"x" and more'),
        'Bearer <redacted>:"x" and more',
      );
    });

    // The word after a placeholder can be taken out when it needn't be: the
    // safe direction.
    test('a word after a placeholder may go too', () {
      expect(
        redactSecrets('<redacted> downloaded1234 files'),
        '<redacted> <redacted> files',
      );
    });
  });

  // The repo's rule for patterns over plugin text holds each pattern alone
  // to 200 ms on 100,000 characters of its worst input, the best of five
  // warm runs (Ruling 2E-85; the group above). Here the whole of
  // redactSecrets runs on the same text: seven patterns and the JWT scan,
  // eight passes since the encoded `=` became a pass of its own (plan 3A's
  // final fix wave), and its bound stays 400 ms (Ruling 2E-88). Under load,
  // re-check 8 saw it reach 241 ms where each pattern alone stayed under
  // 200 ms; a quadratic regression still costs seconds.
  group('every pattern stays fast on 100,000 characters (Ruling 2E-75)', () {
    String fill(String unit, int length) {
      final out = StringBuffer();
      while (out.length < length) {
        out.write(unit);
      }
      return out.toString().substring(0, length);
    }

    for (final (name, text) in [
      ('`eyJ-` repeated', fill('eyJ-', 100000)),
      ('`eyJ<redacted>` repeated', fill('eyJ<redacted>', 100000)),
      ('`token` repeated', fill('token', 100000)),
      ('`tokenx` repeated', fill('tokenx', 100000)),
      ('a word run holding `key`', 'key ${fill('a', 99996)}'),
      (
        'random letters and digits after `key`',
        'key ${fill('a1b2C3d4', 99996)}',
      ),
      ('`token` and 40 letters, repeated', fill('token${'x' * 40}', 100000)),
      ('placeholders', fill('<redacted>', 100000)),
      ('placeholders and spaces', fill('<redacted> ', 100000)),
      ('a placeholder, then spaces', '<redacted>${' ' * 99990}'),
      ('placeholders as keywords', fill('<redacted>=', 100000)),
      ('placeholders as name words', fill('<redacted>_', 100000)),
      ('placeholders as cookie name words', fill('X-<redacted>-', 100000)),
      ('placeholders before Cookie', fill('<redacted>Cookie', 100000)),
      ('`token_` then placeholders', 'token_${fill('<redacted>', 99994)}'),
      ('placeholders as cookie names', fill('<redacted>=', 100000)),
      (
        'a run and a separator after placeholders',
        fill('<redacted> Q1A2B3C4D5: ', 100000),
      ),
      (
        'names ending in = after placeholders',
        fill('<redacted> password="', 100000),
      ),
      (
        'a run ending in a scheme word, then a token, after placeholders',
        fill('<redacted> X-Plex-Token ', 100000),
      ),
      ('placeholders as plural cookie names', fill('<redacted>s: ', 100000)),
    ]) {
      test(name, () {
        expect(
          bestOfFive(() => redactSecrets(text)),
          lessThan(const Duration(milliseconds: 400)),
          reason:
              'redactSecrets makes eight passes, seven patterns and the JWT '
              'scan, each held alone to 200 ms',
        );
      });
    }
  });

  // Re-check 7 (Ruling 2E-85): a run secret the scrub took out stands where a
  // name, a scheme word or a cookie's name would be. Each row is a text as
  // the scrub leaves it, and its value must go as the redaction with no
  // secrets takes it.
  group('a placeholder before a name and its value (Ruling 2E-85)', () {
    test("a name ending in = with a value right after it keeps that value "
        "out: it is no bearer token", () {
      for (final (line, redacted) in [
        (
          'login <redacted> password="hunter2xyz"',
          'login <redacted> password="<redacted>"',
        ),
        (
          "login <redacted> password='hunter2xyz'",
          "login <redacted> password='<redacted>'",
        ),
        (
          'login <redacted> access_token="ya29SECRETVALUE"',
          'login <redacted> access_token="<redacted>"',
        ),
        (
          'key <redacted> api_key={SECRETVALUE12345}',
          'key <redacted> api_key=<redacted>}',
        ),
        (
          'login <redacted> refresh_token=>SECRETVALUE12345',
          'login <redacted> refresh_token=<redacted>',
        ),
        (
          'login <redacted> client_secret=(SECRETVALUE12345)',
          'login <redacted> client_secret=<redacted>)',
        ),
      ]) {
        expect(redactSecrets(line), redacted, reason: line);
      }
    });

    test('a token after a placeholder scheme word goes, whatever separator '
        'follows it: the gap closed', () {
      for (final (line, redacted) in [
        (
          'Authorization: <redacted> Q1A2B3C4D5E6F7A8: x',
          'Authorization: <redacted> <redacted>: x',
        ),
        (
          'Authorization: <redacted> Q1A2B3C4D5E6F7A8 : x',
          'Authorization: <redacted> <redacted> : x',
        ),
        (
          'Authorization: <redacted> Q1A2B3C4D5E6F7A8 = x',
          'Authorization: <redacted> <redacted> = x',
        ),
        ('<redacted> Q1A2B3C4D5E6F7A8": x', '<redacted> <redacted>": x'),
      ]) {
        expect(redactSecrets(line), redacted, reason: line);
      }
    });

    test('both earlier guards hold: a name after a placeholder keeps its '
        'value out', () {
      for (final (line, redacted) in [
        (
          'user=<redacted> password = hunter2xyz',
          'user=<redacted> password = <redacted>',
        ),
        (
          '<redacted> access_token: SECRETVALUE12345',
          '<redacted> access_token: <redacted>',
        ),
      ]) {
        expect(redactSecrets(line), redacted, reason: line);
      }
    });

    // The accepted gap: a token that itself holds a credential's word, after
    // a placeholder scheme word, with a separator after it, reads as a name.
    test('a token that holds a credential word, with a separator after it, '
        'stays: the accepted gap', () {
      expect(
        redactSecrets('Authorization: <redacted> SECRETVALUE12345abcdef: x'),
        'Authorization: <redacted> SECRETVALUE12345abcdef: <redacted>',
      );
    });

    test("a placeholder is a whole cookie's name: the rest of the line goes, "
        'every pair, an unclosed quoted value and a quoted one', () {
      for (final (line, redacted) in [
        ('<redacted>=a1b2c3; b=SESSION987654321', '<redacted>=<redacted>'),
        (
          '{"<redacted>":"SESSION123456789 and the rest',
          '{"<redacted>":<redacted>',
        ),
        ("<redacted>'='SESSION123456789' x=1", "<redacted>'='<redacted>' x=1"),
        (
          'Set-<redacted>: a=1; b=SESSION987654321',
          'Set-<redacted>: <redacted>',
        ),
        ('x_<redacted>=SESSION123456789; b=2', 'x_<redacted>=<redacted>'),
        // Glued to a word, no cookie's name: Cloudflare's pattern takes the
        // value, to where a cookie's ends.
        ('ab<redacted>=SESSION123456789; b=2', 'ab<redacted>=<redacted>; b=2'),
      ]) {
        expect(redactSecrets(line), redacted, reason: line);
      }
    });

    // Ruling 2E-86: a placeholder stands for a Cloudflare record's name too,
    // in each of its four forms, the value quoted or bare.
    test("a placeholder is a Cloudflare cookie record's name: its value "
        'goes, in each form, quoted or bare', () {
      for (final (line, redacted) in [
        (
          '{"name":"<redacted>","value":"V1234567"}',
          '{"name":"<redacted>","value":"<redacted>"}',
        ),
        (
          '{"name":"<redacted>","value":V1234567}',
          '{"name":"<redacted>","value":<redacted>}',
        ),
        (
          '{"value":"V1234567","name":"<redacted>"}',
          '{"value":"<redacted>","name":"<redacted>"}',
        ),
        (
          '{"value":V1234567,"name":"<redacted>"}',
          '{"value":<redacted>,"name":"<redacted>"}',
        ),
        (
          'Cookie(name=<redacted>, value=V1234567)',
          'Cookie(name=<redacted>, value=<redacted>)',
        ),
        (
          'Cookie(name=<redacted>, value="V1234567")',
          'Cookie(name=<redacted>, value="<redacted>")',
        ),
        ('{n: <redacted>, v: V1234567}', '{n: <redacted>, v: <redacted>}'),
        ("{n: <redacted>, v: 'V1234567'}", "{n: <redacted>, v: '<redacted>'}"),
      ]) {
        expect(redactSecrets(line), redacted, reason: line);
      }
    });

    test('an input holding all 32 noncharacters reads them as U+FFFD, and its '
        'answers are those of the same text without them', () {
      final all = String.fromCharCodes([
        for (var unit = 0xFDD0; unit <= 0xFDEF; unit++) unit,
      ]);
      final mapped = '\uFFFD' * 32;
      for (final line in [
        'basic <redacted>:api_key: VALUE1234',
        'Token abcdefgh1: x',
        'user=<redacted> password = hunter2xyz',
        'Cookie: a=1; b=2',
      ]) {
        expect(
          redactSecrets('$all $line'),
          redactSecrets('$mapped $line'),
          reason: line,
        );
        expect(redactSecrets('$all $line'), startsWith(mapped));
      }
      expect(
        redactSecrets('$all basic <redacted>:api_key: VALUE1234'),
        isNot(contains('VALUE1234')),
      );
      // One short of all 32 is read as it is.
      final most = all.substring(1);
      expect(redactSecrets('$most Token abcdefgh1'), '$most Token <redacted>');
    });
  });

  // Re-check 8 (Ruling 2E-88): a run secret the scrub took out, then a
  // header's name that ends in a scheme word, as `console.log(user,
  // 'X-Plex-Token', token)` logs it; and a settings text that is the cookie
  // word, inside a plural or suffixed cookie name. Each row is a text as the
  // scrub leaves it, and its value must go as the redaction with no secrets
  // takes it.
  group('a scheme word at the end of a run after a placeholder, and the '
      'cookie word in a plural name (Ruling 2E-88)', () {
    test('a run that ends in a scheme word, with a token after it, is no '
        "token: the scheme word takes the token, and the header's name "
        'stays (form a)', () {
      for (final (line, redacted) in [
        (
          '<redacted> X-Plex-Token 9a8b7c6d5e4f3a2b1c0d',
          '<redacted> X-Plex-Token <redacted>',
        ),
        (
          '<redacted> X-Emby-Token 9a8b7c6d5e4f3a2b1c0d',
          '<redacted> X-Emby-Token <redacted>',
        ),
        (
          '<redacted> auth.token QF27589D7FB12',
          '<redacted> auth.token <redacted>',
        ),
        (
          '<redacted> /v1/Basic dXNlcjpwYXNzd29yZA==',
          '<redacted> /v1/Basic <redacted>',
        ),
        (
          '<redacted> hdr-Bearer SECRETVALUE12345abcdef',
          '<redacted> hdr-Bearer <redacted>',
        ),
        // A run that ends in a placeholder after `-`, a setting that is the
        // scheme word: that placeholder takes the token.
        (
          '<redacted> X-Plex-<redacted> QF27589D7FB12',
          '<redacted> X-Plex-<redacted> <redacted>',
        ),
      ]) {
        expect(redactSecrets(line), redacted, reason: line);
      }
    });

    test('a run that ends in a scheme word, with a space, `=` and a value '
        'after it, loses the value (form b)', () {
      expect(
        redactSecrets('<redacted> xy.Basic =SECRETVALUE12345'),
        '<redacted> xy.Basic <redacted>',
      );
    });

    // Under the setting `cookie` or `Cookie`: `cookies: …`, `{"cookies":…}`
    // and `Set-Cookie2: …` as the scrub leaves them.
    test('a placeholder that is the cookie word takes its plural and its '
        'suffix: every pair goes', () {
      for (final (line, redacted) in [
        (
          '<redacted>s: a=SESSION123456789; b=SESSION987654321',
          '<redacted>s: <redacted>',
        ),
        (
          '{"<redacted>s":"SESSION123456789; b=SESSION987654321"}',
          '{"<redacted>s":"<redacted>"}',
        ),
        (
          'Set-<redacted>2: a=SESSION123456789; b=SESSION987654321',
          'Set-<redacted>2: <redacted>',
        ),
      ]) {
        expect(redactSecrets(line), redacted, reason: line);
      }
    });

    // The accepted gaps: a setting that is a scheme word, right after
    // another (`Bearer Token abcdefgh123` under the setting `Token`); and a
    // camel name glued to a placeholder (`requestCookie: …` under the
    // setting `Cookie`), no cookie's name, as the pin above keeps it.
    test('the accepted gaps stay: a scheme word right after another, and a '
        'camel name glued to a placeholder', () {
      expect(
        redactSecrets('Bearer <redacted> abcdefgh123'),
        'Bearer <redacted> abcdefgh123',
      );
      expect(
        redactSecrets(
          'request<redacted>: a=SESSION123456789; b=SESSION987654321',
        ),
        'request<redacted>: <redacted>; b=SESSION987654321',
      );
    });
  });

  // Plan 3A, Task 3A-8's fix round (Ruling 3A-50, I1): an address carried in
  // another's query is percent-encoded, its `=` written `%3D`. A redirect's
  // target or a block page's address can name the original so, its key with
  // it, and dart:io's failure text quotes that address whole.
  group("a credential's name before a percent-encoded `=` (plan 3A)", () {
    const asked = 'https%3A%2F%2Fapi.themoviedb.org%2F3%2Fmovie%2F550%3F';

    test('loses its value, %3D in either case, and the rest of its encoded '
        'query with it', () {
      for (final (line, redacted) in [
        (
          'uri = http://block.test/?url=${asked}api_key%3Dsupersecret123'
              '%26language%3Den-US',
          'uri = http://block.test/?url=${asked}api_key%3D<redacted>',
        ),
        (
          'uri = http://block.test/?url=${asked}api_key%3dsupersecret123 then',
          'uri = http://block.test/?url=${asked}api_key%3d<redacted> then',
        ),
        ('access_token%3DRRRRRR&next=1', 'access_token%3D<redacted>&next=1'),
        ('{"u":"x%3Fpassword%3Dhunter2"}', '{"u":"x%3Fpassword%3D<redacted>"}'),
      ]) {
        expect(redactSecrets(line), redacted, reason: line);
      }
    });

    test('stays fast on 100,000 characters of encoded names', () {
      final out = StringBuffer();
      while (out.length < 100000) {
        out.write('api_key%3D');
      }
      final text = out.toString().substring(0, 100000);
      expect(
        bestOfFive(() => redactSecrets(text)),
        lessThan(const Duration(milliseconds: 400)),
      );
    });
  });

  // Plan 3A's final fix wave (item 20; Ruling 3A-57): the `%3D` separator is a
  // second pass after the plain pattern, which is round 1's exactly. As one
  // alternative of a single pattern it made a match start earlier: its value
  // swallowed a second name, and the second assignment's secret stayed.
  group('the encoded `=` as a pass of its own, after the plain one', () {
    test("a secret after an encoded value that runs into a second name's "
        'separator still goes', () {
      // The smallest such line: round 1 took `S` out, and a single pattern
      // with both separators left it.
      expect(
        redactSecrets('api_key%3Dxsecret: S'),
        'api_key%3D<redacted> <redacted>',
      );
      expect(
        redactSecrets('token%3Dpassword ="hunter2" next'),
        'token%3D<redacted> ="<redacted>" next',
      );
    });

    // A differential over random lines, its seed fixed (the final review's,
    // 20261126). Each line is built of credential names, separators plain and
    // encoded, filler and secrets (`SEC<n>`, each once a line), none of which
    // any other pattern reads: no scheme word, cookie, Cloudflare name, `eyJ`
    // or placeholder.
    //
    // - No secret round 1 took out is left: round 1 is a frozen copy of its
    //   pattern, plain separators alone, run on the line.
    // - Every encoded form is caught: no credential's name before `%3D` is
    //   left in the output with a secret in its value.
    //
    // Task 3A-8's single pattern, a frozen copy too, shows the lines meet the
    // regression's shape. It is no bound on the passes: where round 1's value
    // swallows a second name, a secret after that name's plain separator stays,
    // as it did in round 1, and the single pattern took some of those out only
    // by starting its matches elsewhere. So this line keeps `SEC2`, as round 1
    // does: `access_token%3DSEC0apikeyq =SEC1secret : SEC2`.
    test('over 50,000 random lines, no secret round 1 took out is left, and '
        'no encoded value keeps a secret', () {
      const names = [
        'api_key',
        'apikey',
        'secret',
        'password',
        'access_token',
        'x',
        'q',
        'id',
        'lang',
      ];
      const separators = [
        '=',
        ':',
        ': ',
        ' : ',
        ' =',
        '="',
        '%3D',
        '%3d',
        '%3D"',
        '%253D',
        '&',
        '?',
        ' ',
        ' "',
        '%26',
        '"',
        "'",
        ',',
        ';',
        '',
      ];
      const filler = [
        'a',
        'xsecret',
        'xpassword',
        'b9',
        '-',
        '.',
        '_',
        'http://h/p',
        '%2F',
        '/',
      ];
      final random = Random(20261126);
      String line() {
        final out = StringBuffer();
        var secrets = 0;
        for (var part = 3 + random.nextInt(10); part > 0; part--) {
          final pick = random.nextInt(20);
          if (pick < 6) {
            out.write(names[random.nextInt(names.length)]);
          } else if (pick < 12) {
            out.write(separators[random.nextInt(separators.length)]);
          } else if (pick < 15) {
            out.write(filler[random.nextInt(filler.length)]);
          } else {
            out.write('SEC${secrets++}');
          }
        }
        return out.toString();
      }

      // The frozen copies: round 1's name, separator and value, with the
      // separator either round 1's or Task 3A-8's.
      const credentialNames =
          r'api[_-]?key|apikey|access[_-]?token|refresh[_-]?token|'
          r'id[_-]?token|auth[_-]?token|client[_-]?secret|authorization|'
          r'password|passwd|token|secret|signature';
      final held = RegExp.escape(kRedactedPlaceholder);
      RegExp assignment(String separator) => RegExp(
        '((?:$credentialNames|$held)(?:$held|[A-Za-z0-9_.\\-]){0,40})'
        '(["\']?\\s*(?:$separator)\\s*)'
        r'''(["']?)([^\s"'&,;}\)\]]+)\3''',
        caseSensitive: false,
      );
      final roundOne = assignment('[:=]');
      final taskEight = assignment('[:=]|%3D');
      // A credential's name, written out, before `%3D`, and its value.
      final encodedForm = RegExp(
        '((?:$credentialNames)[A-Za-z0-9_.\\-]{0,40})'
        r'''(["']?\s*%3D\s*)(["']?)([^\s"'&,;}\)\]]+)\3''',
        caseSensitive: false,
      );
      String redactedBy(RegExp pattern, String text) => text.replaceAllMapped(
        pattern,
        (m) => '${m[1]}${m[2]}${m[3]}$kRedactedPlaceholder${m[3]}',
      );
      final secret = RegExp(r'SEC\d+');
      Set<String> left(String text) => {
        for (final match in secret.allMatches(text)) match[0]!,
      };
      bool holdsEncodedSecret(String text) =>
          encodedForm.allMatches(text).any((form) => secret.hasMatch(form[4]!));

      var shaped = 0;
      var encoded = 0;
      final keptFromRoundOne = <String>[];
      final keptInEncoded = <String>[];
      for (var n = 0; n < 50000; n++) {
        final text = line();
        final redacted = redactSecrets(text);
        final byRoundOne = left(redactedBy(roundOne, text));
        if (left(redactedBy(taskEight, text))
            .difference(byRoundOne)
            .isNotEmpty) {
          shaped++;
        }
        if (holdsEncodedSecret(text)) encoded++;
        if (left(redacted).difference(byRoundOne).isNotEmpty) {
          keptFromRoundOne.add(text);
        }
        if (holdsEncodedSecret(redacted)) keptInEncoded.add(text);
      }
      // The lines are made up, so the first few may be named.
      expect(
        keptFromRoundOne.take(5),
        isEmpty,
        reason:
            '${keptFromRoundOne.length} line(s) keep a secret round 1 took out',
      );
      expect(
        keptInEncoded.take(5),
        isEmpty,
        reason:
            '${keptInEncoded.length} line(s) keep a secret in an encoded value',
      );
      // Neither check is empty: the lines meet the regression's shape, where
      // the single pattern kept a secret round 1 took out, and encoded values
      // that hold a secret.
      expect(shaped, greaterThan(0), reason: "lines of the regression's shape");
      expect(encoded, greaterThan(0), reason: 'lines with an encoded secret');
    });

    // The repo's rule for a pattern over plugin text, as the group of each
    // pattern alone holds it: 100,000 characters of its worst input in under
    // 200 ms, the best of five warm runs (Ruling 2E-85).
    for (final (name, unit) in [
      ('`api_key%3D` repeated', 'api_key%3D'),
      ('`token%3D` and 40 letters, repeated', 'token${'x' * 40}%3D'),
      ('placeholders before an encoded separator', '<redacted>%3D'),
      ('an encoded separator with spaces and quotes', 'secret" %3D "'),
    ]) {
      test('alone, it stays fast on $name', () {
        final pattern = debugPlaceholderPatterns['encodedAssignment'];
        expect(pattern, isNotNull, reason: 'the pass is timed by its name');
        final out = StringBuffer();
        while (out.length < 100000) {
          out.write(unit);
        }
        final text = out.toString().substring(0, 100000);
        expect(
          bestOfFive(() => text.replaceAll(pattern!, kRedactedPlaceholder)),
          lessThan(const Duration(milliseconds: 200)),
        );
      });
    }
  });
}
