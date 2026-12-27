import 'package:sky_core/sky_core.dart';
import 'package:test/test.dart';

import 'best_of_five.dart';

void main() {
  test('a Stremio-style URL with a key in its path keeps only its host', () {
    expect(
      redactAddresses(
        'GET https://addon.invalid/realdebrid=KEY123/manifest.json',
      ),
      'GET https://addon.invalid/…',
    );
  });

  test('userinfo, path, query and fragment go; a port stays', () {
    expect(
      redactAddresses('see wss://user:pw@host.invalid:8443/a/b?x=1#frag now'),
      'see wss://host.invalid:8443/… now',
    );
  });

  test('a query token goes with the rest of the address', () {
    expect(redactAddresses('http://h.invalid?tok=abc'), 'http://h.invalid/…');
  });

  // No key is printed when one is left.
  group('what looks like a key in a host', () {
    const key = 'a1s2d3f4g5h6j7k8';

    test('gives way to …, with a port and with escaped slashes too', () {
      for (final (text, cut) in [
        ('at https://$key.addon.test/$key/x.', 'at https://….addon.test/…'),
        ('https://films-$key.addon.test', 'https://films-….addon.test/…'),
        ('https://$key.addon.test:8443/x', 'https://….addon.test:8443/…'),
        ('https://$key.addon.test:80a/x', 'https://….addon.test:…/…'),
        ('https://u:$key@$key.addon.test:1/x', 'https://….addon.test:1/…'),
        (
          r'https:\/\/a1s2d3f4g5h6j7k8.addon.test\/x',
          r'https:\/\/….addon.test\/…',
        ),
      ]) {
        expect(redactAddresses(text) == cut, isTrue, reason: cut);
      }
    });

    test('is not in an address of numbers, in localhost, in punycode or in '
        'the last two labels', () {
      for (final host in [
        '192.168.100.200',
        '192.168.100.200:8080',
        '[2001:db8:85a3:8d3:1319:8a2e:370:7348]',
        '[2001:db8:85a3:8d3:1319:8a2e:370:7348]:8443',
        'localhost:11470',
        'xn--80ak6aa92e.addon.test',
        '$key.test',
      ]) {
        expect(redactAddresses('http://$host/x'), 'http://$host/…');
      }
    });

    test('is gone behind a colon that brings no port, and in a bracket that '
        'holds no IPv6 address', () {
      for (final (host, left) in [
        ('us3r:$key', '…'),
        ('$key:us3r', '…'),
        ('addon.test:$key', 'addon.test:…'),
        ('$key.addon.test:80a', '….addon.test:…'),
        ('[$key', '…'),
        ('[$key]', '…'),
        ('[$key]:8443', '…'),
        ('[2001:db8::1]:$key', '…'),
        ('[2001:db8::1', '…'),
        ('$key.', '….'),
        ('$key.$key.$key', '….….…'),
        ('$key%20$key.test', '…'),
        ('$key,a.test', '…'),
        // The end of a sentence is no part of a host or a port.
        ('addon.test,', 'addon.test,'),
        ('addon.test:8443).', 'addon.test:8443).'),
      ]) {
        expect(
          redactAddresses('http://$host/x') == 'http://$left/…',
          isTrue,
          reason: left,
        );
      }
    });

    test('is gone for good: a second pass changes nothing', () {
      for (final text in [
        'https://us3r:a1s2d3f4g5h6j7k8/x and https://a.test:a1s2d3f4g5h6j7k8/',
        'https://[a1s2d3f4g5h6j7k8]:80/x',
        'https://$key.addon.test:8443/x',
        'https://films-$key.addon.test/x and ws://$key.$key.a.test',
        r'https:\/\/a1s2d3f4g5h6j7k8.addon.test\/x',
      ]) {
        final once = redactAddresses(text);
        expect(redactAddresses(once) == once, isTrue);
      }
    });
  });

  test('two URLs in one line are both cut', () {
    expect(
      redactAddresses('a https://one.invalid/k1 b http://two.invalid/k2/x c'),
      'a https://one.invalid/… b http://two.invalid/… c',
    );
  });

  test('text with no URL is unchanged', () {
    const text = 'nothing here: ftp-ish, http alone, key=1';
    expect(redactAddresses(text), text);
  });

  // The scoped re-review of 2B's final fixes: an add-on's own install link,
  // and an address a plugin wrote with escaped slashes, carry the key too.
  test('any scheme with an authority is cut to its host', () {
    expect(
      redactAddresses(
        'install stremio://addon.invalid/sekretkey/manifest.json',
      ),
      'install stremio://addon.invalid/…',
    );
    expect(
      redactAddresses('opened magnet://x.invalid/abc and ftp://f.invalid/k'),
      'opened magnet://x.invalid/… and ftp://f.invalid/…',
    );
  });

  test('an address written with escaped slashes is cut to its host', () {
    expect(
      redactAddresses(
        r'{"u":"https:\/\/addon.invalid\/sekretkey\/manifest.json"}',
      ),
      r'{"u":"https:\/\/addon.invalid\/…"}',
    );
  });

  // A player's engine names the address it failed on, in words of its own.
  group('an apostrophe', () {
    test('inside an address is part of it', () {
      for (final (address, host) in [
        ("https://cdn.invalid/o'brien/k1/x.m3u8", 'https://cdn.invalid/…'),
        ("https://cdn.invalid/items('4')/k1", 'https://cdn.invalid/…'),
        ("https://cdn.invalid/items('4')?k=k1", 'https://cdn.invalid/…'),
        ("https://cdn.invalid/o'<redacted>/k1", 'https://cdn.invalid/…'),
        ("https://us'er:pw@cdn.invalid/k1", 'https://cdn.invalid/…'),
        (r"https:\/\/cdn.invalid\/o'\/k1", r'https:\/\/cdn.invalid\/…'),
      ]) {
        expect(redactAddresses('GET $address now'), 'GET $host now');
      }
    });

    test('around an address ends it', () {
      for (final after in [
        '',
        ' now',
        ', then',
        ',"k":1',
        '; then',
        ': then',
        '.',
        '!',
        '?',
        ')',
        ']',
        '}',
        '"',
        '). Then',
        ').',
        r'\n then',
      ]) {
        expect(
          redactAddresses("open 'https://cdn.invalid/k1'$after"),
          "open 'https://cdn.invalid/…'$after",
        );
      }
    });
  });

  // Ruling 2E-70: a caller's scrub runs first, so its placeholder can sit
  // anywhere in an address. The pattern reads it as part of the scheme, the
  // authority and the rest, so the address is still cut to its host.
  group('a placeholder inside an address', () {
    test('in its path or query, the address is cut to its host', () {
      expect(
        redactAddresses(
          'GET https://cdn.invalid/u/<redacted>/s/7f3a/master.m3u8?sig=Zq8x',
        ),
        'GET https://cdn.invalid/…',
      );
      expect(
        redactAddresses(
          'GET https://api.invalid/v4/upload?apikey=<redacted>&magnets[]='
          'magnet:?xt=urn:btih:0123&dn=Some.Movie',
        ),
        'GET https://api.invalid/…',
      );
    });

    test('in its userinfo, the host after it stays and the rest goes', () {
      expect(
        redactAddresses(
          'GET https://alice:<redacted>@media.invalid/library?X-Id=abc123',
        ),
        'GET https://media.invalid/…',
      );
    });

    test('as its host, or in its scheme, the placeholder is the host or the '
        'scheme', () {
      expect(
        redactAddresses('GET https://<redacted>/eyJjb25maWciOjF9/stream/x'),
        'GET https://<redacted>/…',
      );
      expect(
        redactAddresses('GET <redacted>://cdn.invalid/u/k/x?sig=1'),
        'GET <redacted>://cdn.invalid/…',
      );
      expect(
        redactAddresses('GET h<redacted>://cdn.invalid/u/k'),
        'GET h<redacted>://cdn.invalid/…',
      );
    });

    test('with escaped slashes too', () {
      expect(
        redactAddresses(
          r'{"u":"https:\/\/addon.invalid\/<redacted>\/manifest.json"}',
        ),
        r'{"u":"https:\/\/addon.invalid\/…"}',
      );
    });

    test('any other `<` or `>` still ends an address', () {
      expect(
        redactAddresses('<div>see https://example.invalid/a<b>bold</b></div>'),
        '<div>see https://example.invalid/…<b>bold</b></div>',
      );
    });
  });

  // The repo's rule for patterns over plugin text: 100,000 characters of a
  // pattern's worst input in under 200 ms, the best of five warm runs
  // (Ruling 2E-85).
  group('stays fast on 100,000 characters', () {
    for (final (name, text) in [
      ('a long authority', 'https://${'a' * 100000}'),
      ('a long path', 'https://h/${'a' * 100000}'),
      ('placeholders as the authority', 'https://${'<redacted>' * 10000}'),
      ('placeholders as the path', 'https://h/${'<redacted>' * 10000}'),
      ('a placeholder cut short, over and over', 'x://${'<redacte' * 12500}'),
      (
        'placeholders and letters before one address',
        '${'<redacted>a' * 9090} x://y',
      ),
      ('placeholders before one address', '${'<redacted>' * 10000}x://y'),
      ('a long scheme', '${'a' * 100000}://h/p'),
      ('separators with no scheme', ':// ' * 25000),
      ('many short addresses', 'a://' * 25000),
      ('apostrophes all along the path', 'https://h/${"a'" * 50000}'),
      ('nothing but apostrophes', 'https://h/${"'" * 100000}'),
      ('closing punctuation after one', "https://h/'${')' * 100000}"),
      ('an apostrophe before each', 'https://h/${"')" * 50000}'),
    ]) {
      test(name, () {
        expect(
          bestOfFive(() => redactAddresses(text)),
          lessThan(const Duration(milliseconds: 200)),
        );
      });
    }
  });
}
