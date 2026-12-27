// A Nuvio run's secrets and their scrub (Ruling 2E-60): the TMDB key and every
// settings text of 4 or more characters, at any depth, taken out of a text
// before it reaches a log, whole, as JSON writes it, and cut off at the end of
// what is read, in work bounded by what the log keeps plus the longest secret.
// The 2E-6 review measured the runtime's earlier scrub at 502 ms for ten
// repetitive values of 2,000 characters over 64 KiB.

import 'dart:convert';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show redactAndCut;
import 'package:sky_extensions/src/nuvio/nuvio_secrets.dart';
import 'package:sky_test/thread_time.dart';

import 'nuvio_name_rows.dart';

const _r = '<redacted>';

// The TMDB key below is made up: it counts up.
void main() {
  group('a secret', () {
    test('the TMDB key and a settings text become <redacted> wherever they '
        'are whole; a key of the settings is no secret', () {
      final secrets = NuvioSecrets('101112131415161718191a1b1c1d1e1f', {
        'debridKey': 's3cr3tDebrid',
      });
      expect(
        secrets.scrub(
          'tmdb 101112131415161718191a1b1c1d1e1f, s3cr3tDebrid and '
          '{"debridKey":"s3cr3tDebrid"}',
          keep: 1000,
        ),
        'tmdb $_r, $_r and {"debridKey":"$_r"}',
      );
    });

    test('so is a text as JSON writes it inside a string', () {
      const value = 'pa"ss\\w0rd\n\u0001';
      final secrets = NuvioSecrets('', {'password': value});
      // What a scraper's JSON.stringify prints: {"password":"pa\"ss\\w0rd\n\u0001"}.
      final printed = jsonEncode({'password': value});
      expect(printed, r'{"password":"pa\"ss\\w0rd\n\u0001"}');
      expect(
        secrets.scrub('settings $printed', keep: 1000),
        'settings {"password":"$_r"}',
      );
      expect(secrets.scrub('raw $value!', keep: 1000), 'raw $_r!');
    });

    test('its start of 4 or more characters that ends the text becomes '
        '<redacted>; a shorter one, or one inside the text, stays', () {
      final secrets = NuvioSecrets('', {'k': 'abcdefgh'});
      expect(secrets.scrub('cut at abcd', keep: 1000), 'cut at $_r');
      expect(secrets.scrub('cut at abcdefg', keep: 1000), 'cut at $_r');
      expect(secrets.scrub('cut at abc', keep: 1000), 'cut at abc');
      expect(
        secrets.scrub('abcdefg, then more', keep: 1000),
        'abcdefg, then more',
      );
      // The JSON form's start too.
      final quoted = NuvioSecrets('', {'k': 'ab"cdefgh'});
      expect(quoted.scrub(r'cut at ab\"c', keep: 1000), 'cut at $_r');
    });

    test('a text in the settings is one at any depth, in maps and lists', () {
      Object? deep = 'deepSecret';
      for (var i = 0; i < 10000; i++) {
        deep = i.isEven ? {'k$i': deep} : [1, deep, true];
      }
      final secrets = NuvioSecrets('', {
        'nested': deep,
        'list': [
          'inList',
          ['inInner', null],
        ],
      });
      expect(
        secrets.scrub('deepSecret, inList, inInner', keep: 1000),
        '$_r, $_r, $_r',
      );
    });

    test('a text under 4 characters, a number, a flag and null stay', () {
      final secrets = NuvioSecrets('key', {
        'pin': '123',
        'code': 'wxyz',
        'port': 8080,
        'on': true,
        'none': null,
        'empty': '',
      });
      expect(
        secrets.scrub('key 123 wxyz 8080 true null', keep: 1000),
        'key 123 $_r 8080 true null',
      );
    });

    test('secrets that overlap or touch become one <redacted>, with no part '
        'of either left', () {
      final secrets = NuvioSecrets('', {
        'a': 'abcdef',
        'b': 'defghi',
        'c': 'WXYZ',
      });
      expect(
        secrets.scrub('1 abcdefghi 2 WXYZWXYZ 3 abcdefWXYZ', keep: 1000),
        '1 $_r 2 $_r 3 $_r',
      );
    });

    test('a run without secrets, or a text without any, comes back whole', () {
      final none = NuvioSecrets('', const {});
      final long = 'z' * 5000;
      expect(identical(none.scrub(long, keep: 10), long), isTrue);
      final some = NuvioSecrets('', {'k': 'SECRET'});
      expect(some.scrub('a short line', keep: 1000), 'a short line');
    });
  });

  group('what is read', () {
    // The longest secret is 6 characters, so 10 + 6 are read.
    final secrets = NuvioSecrets('', {'k': 'SECRET'});

    test('a secret that starts in the part kept is whole in what is read', () {
      expect(
        secrets.scrub('${'x' * 9}SECRET${'y' * 100}', keep: 10),
        '${'x' * 9}${_r}y',
      );
    });

    test('a longer text comes back cut at the part read, a secret cut there '
        'taken out by its start', () {
      expect(
        secrets.scrub('${'x' * 20}SECRET${'y' * 100}', keep: 10),
        'x' * 16,
      );
      expect(secrets.scrub('${'x' * 12}SECRET', keep: 10), '${'x' * 12}$_r');
      expect(secrets.scrub('${'x' * 13}SECRET', keep: 10), '${'x' * 13}SEC');
    });

    test('the cut never parts a surrogate pair', () {
      expect(
        secrets.scrub('${'x' * 15}\u{1F600}tail', keep: 10),
        '${'x' * 15}\u{1F600}',
      );
      expect(
        secrets.scrub('${'x' * 14}\u{1F600}tail', keep: 10),
        '${'x' * 14}\u{1F600}',
      );
    });

    test('a keep under 0 reads only as far as the longest secret', () {
      expect(secrets.scrub('SECRETxyz', keep: -5), _r);
    });
  });

  test('the scrub matches a plain reading of its rule over 20,000 seeded '
      'texts', () {
    final random = Random(2060);
    const letters = ['a', 'b', '"', r'\', '\n'];
    String word(int length) => [
      for (var i = 0; i < length; i++) letters[random.nextInt(letters.length)],
    ].join();
    var redacted = 0;
    var cut = 0;
    var tail = 0;
    for (var round = 0; round < 20000; round++) {
      final values = [
        for (var i = random.nextInt(4); i > 0; i--) word(1 + random.nextInt(8)),
      ];
      final tmdbKey = random.nextBool() ? word(random.nextInt(9)) : '';
      final text = StringBuffer();
      for (var piece = random.nextInt(8); piece > 0; piece--) {
        final value = [tmdbKey, ...values][random.nextInt(values.length + 1)];
        final quoted = jsonEncode(value);
        text.write(switch (random.nextInt(4)) {
          0 => word(random.nextInt(6)),
          1 => value,
          2 => quoted.substring(1, quoted.length - 1),
          _ => value.substring(0, random.nextInt(value.length + 1)),
        });
      }
      final keep = random.nextInt(40);
      final scrubbed = NuvioSecrets(tmdbKey, {
        for (final (i, value) in values.indexed) 'v$i': value,
      }).scrub(text.toString(), keep: keep);
      expect(
        scrubbed,
        _plainScrub(text.toString(), [tmdbKey, ...values], keep),
        reason: 'round $round: ${jsonEncode([tmdbKey, values, '$text', keep])}',
      );
      final longest = [tmdbKey, ...values]
          .where((value) => value.length >= 4)
          .map((value) => jsonEncode(value).length - 2)
          .fold(0, max);
      if (scrubbed.contains(_r)) redacted++;
      if (scrubbed.endsWith(_r)) tail++;
      if (longest > 0 && text.length > keep + longest) cut++;
    }
    expect(redacted, greaterThan(5000));
    expect(tail, greaterThan(2000));
    expect(cut, greaterThan(1000));
  });

  // The 4 Ki cap on what is read past what is kept, made small enough for
  // these secrets to cross it (Ruling 2E-65 (2)); each scrub's search is the
  // one its secrets built for the first, a longer keep's.
  test('the scrub matches a plain reading of its rule with the cap on what '
      'it reads made small, over 20,000 seeded texts', () {
    final random = Random(2065);
    const letters = ['a', 'b', '"', r'\', '\n'];
    String word(int length) => [
      for (var i = 0; i < length; i++) letters[random.nextInt(letters.length)],
    ].join();
    var capped = 0;
    var crossing = 0;
    for (var round = 0; round < 20000; round++) {
      final values = [
        for (var i = 1 + random.nextInt(3); i > 0; i--)
          word(1 + random.nextInt(12)),
      ];
      final text = StringBuffer();
      for (var piece = random.nextInt(8); piece > 0; piece--) {
        final value = values[random.nextInt(values.length)];
        final quoted = jsonEncode(value);
        text.write(switch (random.nextInt(4)) {
          0 => word(random.nextInt(6)),
          1 => value,
          2 => quoted.substring(1, quoted.length - 1),
          _ => value.substring(0, random.nextInt(value.length + 1)),
        });
      }
      final maxExtra = random.nextInt(11);
      final secrets = NuvioSecrets('', {'values': values}, maxExtra: maxExtra);
      final keep = random.nextInt(30);
      for (final at in [keep, keep ~/ 2]) {
        final scrubbed = secrets.scrub('$text', keep: at);
        expect(
          scrubbed,
          _plainScrub('$text', values, at, maxExtra: maxExtra),
          reason:
              'round $round: '
              '${jsonEncode([values, '$text', at, maxExtra])}',
        );
      }
      final longest = values
          .where((value) => value.length >= 4)
          .map((value) => jsonEncode(value).length - 2)
          .fold(0, max);
      if (longest > maxExtra) {
        capped++;
        if (text.length > keep + maxExtra &&
            _endsRedacted(secrets, text, keep)) {
          crossing++;
        }
      }
    }
    expect(capped, greaterThan(10000));
    expect(crossing, greaterThan(1000));
  });

  // Ruling 2E-69: the console keeps all it gives the scrub, its window, so
  // the scrub reads all of it, replaces in place and cuts nothing, and the
  // redaction that reads the window next finds a secret's quotes in place.
  group('a keep of the whole text, as the console passes', () {
    final long = 'L${'0123456789' * 1000}';
    // Longer than any window: only ever met by its start.
    final huge = 'U${'9876543210' * 10000}';
    final secrets = NuvioSecrets('', {
      'password': 'pa"ss',
      'big': long,
      'huge': huge,
    });

    test('replaces whole secrets in place and cuts nothing', () {
      final tail = 'z' * 70000;
      final text = '{"password":"pa\\"ss"} $tail';
      expect(
        secrets.scrub(text, keep: text.length),
        '{"password":"$_r"} $tail',
      );
    });

    test('takes out a start the text ends with', () {
      final text = '${'y' * 100} ${long.substring(0, 5000)}';
      expect(secrets.scrub(text, keep: text.length), '${'y' * 100} $_r');
    });

    // Each longer text needs a deeper search; secrets of these lengths stay
    // cut in it until the last.
    test('gives the same answers over texts of growing length, each read '
        'whole', () {
      for (final length in [10, 3000, 9000, 20000, 60000]) {
        final head = 'h' * length;
        final text = '$head$long${head}pa"ss';
        expect(
          secrets.scrub(text, keep: text.length),
          '$head$_r$head$_r',
          reason: '$length',
        );
        final cut = '$head${huge.substring(0, 4000)}';
        expect(
          secrets.scrub(cut, keep: cut.length),
          '$head$_r',
          reason: '$length, cut in the huge secret',
        );
      }
    });
  });

  // Ruling 2E-70: a run secret that holds an address's `://`, or a part of
  // it, takes the rest of the address with it: a URL-valued setting leaves no
  // scheme and host for the redaction's address pattern to cut the rest at.
  group('an address a secret holds or splits', () {
    test("a URL-valued secret takes the rest of its address", () {
      final secrets = NuvioSecrets('', {
        'proxyUrl': 'https://proxy.example.net',
      });
      const text =
          'fetching https://proxy.example.net/s/7f3a/index.m3u8?sig=Zq8x&e=1 '
          'then "q"';
      expect(secrets.scrub(text, keep: text.length), 'fetching $_r then "q"');
    });

    test("so does one that holds a part of its `://`, written plain or "
        'escaped', () {
      for (final (secret, text, scrubbed) in [
        (
          '//cdn.example.net',
          'GET https://cdn.example.net/u/k?sig=1 next',
          'GET https:$_r next',
        ),
        ('https:', 'GET https://cdn.example.net/u/k next', 'GET $_r next'),
        ('ps:/', 'GET https://cdn.example.net/u/k next', 'GET htt$_r next'),
        (
          r'https:\/\/proxy.example.net',
          r'{"u":"https:\/\/proxy.example.net\/s\/x"}',
          '{"u":"$_r"}',
        ),
        (
          r'\/\/cdn',
          r'{"u":"https:\/\/cdn.example.net\/k"}',
          '{"u":"https:$_r"}',
        ),
      ]) {
        final secrets = NuvioSecrets('', {'v': secret});
        expect(
          secrets.scrub(text, keep: text.length),
          scrubbed,
          reason: secret,
        );
      }
    });

    test("a URL-valued secret's hosts and userinfo are secrets of their "
        'own, for a text whose address was already cut to its host', () {
      final secrets = NuvioSecrets('', {
        'proxy': 'https://user:pw@abc123.premium-proxy.test:8443/path',
      });
      for (final (text, scrubbed) in [
        (
          'Error: cannot reach https://abc123.premium-proxy.test:8443/…',
          'Error: cannot reach https://$_r/…',
        ),
        ('at abc123.premium-proxy.test then', 'at $_r then'),
        ('as user:pw then', 'as $_r then'),
      ]) {
        expect(secrets.scrub(text, keep: text.length), scrubbed, reason: text);
      }
      // A host or a userinfo under 4 characters stays, as any text does.
      const text = 'x.y and a:b';
      expect(
        NuvioSecrets('', {
          'u': 'http://a:b@x.y/path',
        }).scrub(text, keep: text.length),
        text,
      );
    });

    test('one before its `://`, or after it, takes only itself', () {
      for (final (secret, scrubbed) in [
        ('https', 'GET $_r://cdn.example.net/u/k'),
        ('cdn.example.net', 'GET https://$_r/u/k'),
      ]) {
        const text = 'GET https://cdn.example.net/u/k';
        expect(
          NuvioSecrets('', {'v': secret}).scrub(text, keep: text.length),
          scrubbed,
          reason: secret,
        );
      }
    });

    test('the rest of an address is walked once, however many secrets end '
        'in it', () {
      final secrets = NuvioSecrets('', {'u': 'https://a.b'});
      final text = 'https://a.b' * 6000;
      expect(secrets.scrub(text, keep: text.length), _r);
      expect(
        _bestOfFive(() => secrets.scrub(text, keep: text.length)),
        lessThan(const Duration(milliseconds: 20)),
      );
    });
  });

  // The console's order (Ruling 2E-69): the scrub, then the redaction, whose
  // patterns read the placeholder as part of a match (Ruling 2E-70).
  group('through the redaction', () {
    String console(NuvioSecrets secrets, String line) => redactAndCut(
      line,
      max: 1 << 20,
      scrub: (text) => secrets.scrub(text, keep: text.length),
    );

    // Ruling 2E-75, re-check 6's table: a settings text that is, or sits
    // inside, a credential's name or a scheme word.
    test("a settings text that is a credential's name or a scheme word lets "
        'no value through', () {
      for (final (setting, line, value) in _namesAndWords) {
        final logged = console(NuvioSecrets('', {'v': setting}), line);
        expect(logged, isNot(contains(value)), reason: '$setting: $logged');
        expect(logged, isNot(contains(setting)), reason: '$setting: $logged');
      }
    });

    // Re-check 7's TMDB key row (Ruling 2E-85): the key is in every run.
    test('the TMDB key, then a name ending in = with a value after it, lets '
        'no value through', () {
      const key = 'k3y0123456789abcdef0123456789ab';
      final logged = console(
        NuvioSecrets(key, null),
        'key $key api_key={SECRETVALUE12345}',
      );
      expect(logged, 'key $_r api_key=$_r}');
    });

    // Re-check 8's TMDB key rows (Ruling 2E-88): the key, then a header's
    // name that ends in a scheme word, and a token the scrub cannot know.
    test('the TMDB key, then a header name ending in a scheme word, lets no '
        'token through', () {
      const key = 'k3y0123456789abcdef0123456789ab';
      final secrets = NuvioSecrets(key, null);
      expect(
        console(secrets, '$key X-Plex-Token 9a8b7c6d5e4f3a2b1c0d'),
        '$_r X-Plex-Token $_r',
      );
      expect(
        console(secrets, '$key xy.Basic =SECRETVALUE12345'),
        '$_r xy.Basic $_r',
      );
    });

    test('a credential value holding a secret goes whole, bare or quoted', () {
      final secrets = NuvioSecrets('', {'debridKey': 's3cr3tDebrid'});
      for (final (line, logged) in [
        ('token=abcs3cr3tDebriddef&next=1', 'token=$_r&next=1'),
        ('{"token":"abcs3cr3tDebriddef","x":1}', '{"token":"$_r","x":1}'),
        ('sent Bearer abcs3cr3tDebriddefghij now', 'sent Bearer $_r now'),
        ('jwt eyJhbs3cr3tDebridCi.eyJzdWIi.c2lnbm end', 'jwt $_r end'),
      ]) {
        expect(console(secrets, line), logged, reason: line);
      }
    });

    // Ruling 2E-70's property: random lines of addresses, credentials and
    // run secrets at random places. No run secret survives, nor anything the
    // redaction hides in the same line with no secrets in it: an address's
    // userinfo, path, query and fragment, a credential's value, a bearer
    // token, a JWT, a cookie's value. What is hidden is written in its own
    // letters, which no secret, scheme, host, name or placeholder holds, so
    // any four of them in a row left in a line are a leak.
    test('no run secret survives, nor what the redaction hides without them, '
        'over 20,000 seeded lines, and redacting twice leaks nothing more', () {
      final random = Random(2070);
      String pick(List<String> from) => from[random.nextInt(from.length)];
      String of(String characters, int length) => String.fromCharCodes([
        for (var i = 0; i < length; i++)
          characters.codeUnitAt(random.nextInt(characters.length)),
      ]);
      String hidden([int least = 4]) =>
          of('QWXZVKY', least + random.nextInt(6));
      // A secret written inside an address whose slashes are escaped holds
      // none of the characters that escaping or the address's end would
      // change: there it is in the line as it is.
      String secretText({bool plain = false}) => of(
        plain
            ? '0123456789fghjmnpsuw.:@?#=&,;-_'
            : r'''0123456789fghjmnpsuw.:/@?#=&,;"'\-_ ''',
        4 + random.nextInt(8),
      );
      String host() => '${of('abcdeilort', 3 + random.nextInt(5))}.net';
      final counts = <String, int>{};
      void count(String what) => counts[what] = (counts[what] ?? 0) + 1;
      var windows = 0;
      for (var round = 0; round < 20000; round++) {
        final secrets = <String>[];
        final hiddenParts = <String>[];
        String hide([int least = 4]) {
          final part = hidden(least);
          hiddenParts.add(part);
          return part;
        }

        // A hidden value, with a secret in it now and then: as plain text
        // in the line with secrets, as JSON writes it inside a string when
        // [json].
        (String, String) value({
          bool json = false,
          bool escaped = false,
          int least = 4,
        }) {
          final left = hide(least);
          final right = hide(least);
          if (random.nextInt(3) != 0) return ('$left$right', '$left$right');
          final secret = secretText(plain: escaped);
          secrets.add(secret);
          count('in a value');
          final written = json
              ? jsonEncode(secret).substring(1, jsonEncode(secret).length - 1)
              : secret;
          return ('$left$right', '$left$written$right');
        }

        final plain = <String>[];
        final withSecrets = <String>[];
        void piece(String a, [String? b]) {
          plain.add(a);
          withSecrets.add(b ?? a);
        }

        for (var n = 1 + random.nextInt(5); n > 0; n--) {
          switch (random.nextInt(7)) {
            case 0 || 1:
              // An address, its parts hidden past its host.
              final scheme = pick(['https', 'http', 'wss', 'stremio']);
              final name = host();
              var plainHead = '$scheme://$name';
              var secretHead = plainHead;
              // A secret that is the address's start, or crosses its `://`,
              // is in the line only while the address is written plain.
              var whole = false;
              switch (random.nextInt(6)) {
                case 0:
                  secrets.add(name);
                  count('as the host');
                case 1:
                  final url = '$scheme://${host()}';
                  secrets.add(url);
                  secretHead = url;
                  whole = true;
                  count('as the scheme and host');
                case 2:
                  secrets.add('//$name');
                  whole = true;
                  count('across the ://');
                case 3:
                  if (scheme.length >= 4) {
                    secrets.add(scheme);
                    count('as the scheme');
                  }
                default:
                  break;
              }
              final escaped = !whole && random.nextInt(6) == 0;
              var plainRest = '';
              var secretRest = '';
              if (!whole && random.nextInt(4) == 0) {
                final (p, w) = value(escaped: escaped);
                plainHead = plainHead.replaceFirst('://', '://user:$p@');
                secretHead = secretHead.replaceFirst('://', '://user:$w@');
                count('in the userinfo');
              }
              for (var k = random.nextInt(3); k >= 0; k--) {
                final (p, w) = value(escaped: escaped);
                plainRest += '/$p';
                secretRest += '/$w';
              }
              if (random.nextBool()) {
                final (p, w) = value(escaped: escaped);
                plainRest += '?k=$p';
                secretRest += '?k=$w';
              }
              if (random.nextInt(5) == 0) {
                final fragment = hide();
                plainRest += '#$fragment';
                secretRest += '#$fragment';
              }
              if (escaped) {
                // Written inside a JSON string, its slashes escaped.
                String escape(String text) => text.replaceAll('/', r'\/');
                piece(
                  '{"u":"${escape('$plainHead$plainRest')}"}',
                  '{"u":"${escape('$secretHead$secretRest')}"}',
                );
                count('escaped');
              } else {
                piece('$plainHead$plainRest', '$secretHead$secretRest');
              }
            case 2:
              final name = pick([
                'token',
                'api_key',
                'password',
                'secret',
                'access_token',
              ]);
              switch (random.nextInt(3)) {
                case 0:
                  final (p, w) = value();
                  piece('$name=$p&next=1', '$name=$w&next=1');
                case 1:
                  final (p, w) = value(json: true);
                  piece('{"$name":"$p","x":1}', '{"$name":"$w","x":1}');
                default:
                  // `: `, ` = `, `=>` or `'='`, by the round, which draws
                  // nothing, so the lines are otherwise the seed's as they
                  // were (Ruling 2E-85). A value after `'='` is quoted, as
                  // the redaction with no secrets reads one.
                  final (separator, close) = switch (round % 4) {
                    0 => (': ', ''),
                    1 => (' = ', ''),
                    2 => ('=>', ''),
                    _ => ("'='", "'"),
                  };
                  final (p, w) = value();
                  piece('$name$separator$p$close', '$name$separator$w$close');
                  count('after ${separator.trim()}');
              }
            case 3:
              final (p, w) = value(least: 8);
              piece('Bearer $p', 'Bearer $w');
            case 4:
              final (p1, w1) = value(least: 5);
              final (p2, w2) = value(least: 5);
              final last = hide();
              piece('eyJ$p1.$p2.$last', 'eyJ$w1.$w2.$last');
            case 5:
              final word = pick(['loaded', 'stream', 'ok', 'fetching']);
              if (random.nextInt(3) == 0) {
                final secret = secretText();
                secrets.add(secret);
                piece(word, '$word $secret');
                count('alone');
              } else {
                piece(word);
              }
            default:
              // A cookie's value runs to the line's end, so it comes last.
              n = 1;
              final (p, w) = value();
              piece('Cookie: a=$p; b=1', 'Cookie: a=$w; b=1');
          }
        }
        if (random.nextBool()) {
          // A TMDB key, where a scraper asks TMDB with it.
          final key = of('0123456789abcdef', 32);
          secrets.add(key);
          plain.insert(0, 'api_key=${hide()}');
          withSecrets.insert(0, 'api_key=$key');
        }
        final settings = NuvioSecrets('', {'values': secrets});
        String scrub(String text) => settings.scrub(text, keep: text.length);
        final withNone = redactAndCut(plain.join(' '), max: 1 << 20);
        final logged = redactAndCut(
          withSecrets.join(' '),
          max: 1 << 20,
          scrub: scrub,
        );
        final reason =
            'round $round: ${withSecrets.join(' ')}\n'
            'with none: $withNone\nlogged: $logged\nsecrets: $secrets';
        for (final part in hiddenParts) {
          for (var i = 0; i + 4 <= part.length; i++) {
            final window = part.substring(i, i + 4);
            windows++;
            // What the redaction hides with no secrets...
            expect(withNone.contains(window), isFalse, reason: reason);
            // ...it hides with them.
            expect(logged.contains(window), isFalse, reason: reason);
          }
        }
        for (final secret in secrets.where((secret) => secret.length >= 4)) {
          final quoted = jsonEncode(secret);
          expect(logged.contains(secret), isFalse, reason: reason);
          expect(
            logged.contains(quoted.substring(1, quoted.length - 1)),
            isFalse,
            reason: reason,
          );
        }
        // A second redaction can take out more, as a placeholder the first
        // wrote can stand for a name or a scheme word (Ruling 2E-75), but it
        // never puts anything back.
        for (final (once, twice, scrubbed) in [
          (logged, redactAndCut(logged, max: 1 << 20, scrub: scrub), true),
          (withNone, redactAndCut(withNone, max: 1 << 20), false),
        ]) {
          if (twice != once) count('changed by a second redaction');
          for (final part in hiddenParts) {
            for (var i = 0; i + 4 <= part.length; i++) {
              expect(twice.contains(part.substring(i, i + 4)), isFalse);
            }
          }
          if (!scrubbed) continue;
          for (final secret in secrets.where((s) => s.length >= 4)) {
            expect(twice.contains(secret), isFalse, reason: reason);
          }
        }
        count('lines');
        counts['secrets'] = (counts['secrets'] ?? 0) + secrets.length;
      }
      // ignore: avoid_print, the counts the report gives
      print('property fuzz: $counts, $windows hidden windows checked');
      expect(counts['lines'], 20000);
      for (final where in [
        'in a value',
        'as the host',
        'as the scheme and host',
        'across the ://',
        'as the scheme',
        'in the userinfo',
        'escaped',
        'alone',
      ]) {
        expect(counts[where], greaterThan(500), reason: where);
      }
    });
  });

  // Ruling 2E-65 (2): the part read reaches past what is kept by the longest
  // secret, but by no more than 4 Ki: a longer secret that crosses its end is
  // taken out by its start.
  group('a secret longer than 4 Ki', () {
    final long = 'L${'0123456789' * 1000}';
    final secrets = NuvioSecrets('', {'big': long, 'k': 'SECRET'});

    test('the part read reaches 4 Ki past what is kept, not the longest '
        'secret', () {
      expect(secrets.scrub('z' * 20000, keep: 1000), 'z' * (1000 + 4096));
      expect(secrets.scrub('z' * 20000, keep: 500), 'z' * (500 + 4096));
    });

    test('one that crosses the end of the part read is taken out by its '
        'start', () {
      expect(secrets.scrub('${'x' * 900}$long', keep: 1000), '${'x' * 900}$_r');
      expect(secrets.scrub(long, keep: 0), _r);
      // As JSON writes it, too: a quote early in it.
      final quoted = 'a"${'q' * 9000}';
      final json = jsonEncode(quoted);
      expect(
        NuvioSecrets('', {'v': quoted}).scrub('x$json', keep: 1000),
        'x"$_r',
      );
    });

    test('one whole in the part read is taken out whole', () {
      final mid = 'M${'abcdefghij' * 450}';
      expect(
        NuvioSecrets('', {
          'mid': mid,
          'big': long,
        }).scrub('${'y' * 10}$mid${'w' * 50}', keep: 1000),
        '${'y' * 10}$_r${'w' * 50}',
      );
    });
  });

  // The search holds at most kNuvioSecretsMaxKept characters of the
  // secrets, as far as a scrub reads into each: past it, nothing of a text
  // can be shown safely.
  group("the search's size", () {
    final values = [for (var i = 0; i < 10; i++) 'secret$i'];

    test('past its bound, a text comes back redacted whole', () {
      // Ten secrets of 7 characters: 70 held.
      final over = NuvioSecrets('', {'values': values}, maxKept: 69);
      expect(over.scrub('no secret here', keep: 1000), _r);
      expect(over.scrub('', keep: 1000), _r);
      final at = NuvioSecrets('', {'values': values}, maxKept: 70);
      expect(at.scrub('a secret3 here', keep: 1000), 'a $_r here');
    });

    test('it counts only as far as a scrub reads into each secret', () {
      final huge = 'H${'x' * kNuvioSecretsMaxKept}';
      final secrets = NuvioSecrets('', {'huge': huge, 'values': values});
      expect(secrets.scrub('a secret3 here', keep: 1000), 'a $_r here');
      expect(secrets.scrub(huge, keep: 1000), _r);
    });

    test('a full form, 200 texts of 1,024, is well within it', () {
      final random = Random(2066);
      final form = {
        for (var i = 0; i < 200; i++)
          'f$i': String.fromCharCodes([
            for (var j = 0; j < 1024; j++) 0x61 + random.nextInt(26),
          ]),
      };
      final secrets = NuvioSecrets('', form);
      expect(secrets.scrub('x ${form['f7']} y', keep: 1000), 'x $_r y');
    });
  });

  group('its work', () {
    // Each a near miss of the next: a's with one b, at a different place.
    final nearMisses = {
      for (var i = 0; i < 10; i++) 'v$i': '${'a' * (1999 - i)}b${'a' * i}',
    };
    // Each matches the text at half its places.
    final periodic = {
      for (var i = 0; i < 10; i++)
        'v$i': i.isEven ? 'ab' * (1000 - i) : 'ba' * (1000 - i),
    };

    for (final (name, settings, text) in [
      ('near misses', nearMisses, 'a' * (64 * 1024)),
      ('periodic', periodic, 'ab' * (32 * 1024)),
    ]) {
      test('ten repetitive values of 2,000 characters over 64 KiB ($name): '
          'built and scrubbed in under 20 ms, at the console\'s cut and a '
          "failure's", () {
        final secrets = NuvioSecrets('', settings);
        expect(
          _bestOfFive(() => secrets.scrub(text, keep: 1000)),
          lessThan(const Duration(milliseconds: 20)),
        );
        expect(
          _bestOfFive(() => NuvioSecrets('', settings).scrub(text, keep: 500)),
          lessThan(const Duration(milliseconds: 20)),
        );
      });
    }

    // Ruling 2E-65 (2): one pass over the part read for every secret at
    // once, so the work no longer multiplies by the settings. The re-check
    // measured these at 2.54 s and 508 ms a line, a pass per secret.
    final random = Random(2065);
    const alnum =
        'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789';
    String word(int length) => String.fromCharCodes([
      for (var i = 0; i < length; i++)
        alnum.codeUnitAt(random.nextInt(alnum.length)),
    ]);
    for (final (name, settings, text) in [
      (
        'a list of 4,000 texts of 6 and one of 256 Ki',
        <String, Object?>{
          'list': [for (var i = 0; i < 4000; i++) word(6)],
          'big': word(256 * 1024),
        },
        word(258 * 1024),
      ),
      (
        '199 texts of 8 and one of 1 Mi',
        <String, Object?>{
          for (var i = 0; i < 199; i++) 'f$i': word(8),
          'big': word(1024 * 1024),
        },
        word(1024 * 1024 + 2000),
      ),
    ]) {
      test('$name: built once, then a line at the console\'s cut in '
          'milliseconds', () {
        final secrets = NuvioSecrets('101112131415161718191a1b1c1d1e1f', {
          ...settings,
        });
        // The first scrub builds the search.
        expect(
          threadTime(() => secrets.scrub(text, keep: 1000)),
          lessThan(const Duration(seconds: 1)),
        );
        // About 0.2 ms idle: a pass per secret took 31 ms with the cap.
        expect(
          _bestOfFive(() => secrets.scrub(text, keep: 1000)),
          lessThan(const Duration(milliseconds: 10)),
        );
        // The console's own use (Ruling 2E-69): its 64 KiB window, all read.
        final window = text.substring(0, 64 * 1024);
        expect(
          _bestOfFive(() => secrets.scrub(window, keep: window.length)),
          lessThan(const Duration(milliseconds: 20)),
        );
      });
    }

    test('a text of 16 MiB costs what one of 64 KiB does: only what is kept '
        'and the longest secret are read', () {
      final secrets = NuvioSecrets('', nearMisses);
      final huge = 'a' * (16 * 1024 * 1024);
      expect(secrets.scrub(huge, keep: 1000), '${'a' * 1001}$_r');
      expect(
        _bestOfFive(() => secrets.scrub(huge, keep: 1000)),
        lessThan(const Duration(milliseconds: 20)),
      );
    });
  });

  group('the passwords', () {
    // Made up, and compared as truth values.
    String scrub(List<String> passwords, String text, {Object? settings}) =>
        NuvioSecrets(
          '',
          settings,
          passwords: passwords,
        ).scrub(text, keep: text.length);

    test('go however short they are, with the word they stand in', () {
      final text = scrub(['739', 'x1'], 'pin 739, a739b, (x1) and 7 39');
      expect(text.contains('739') || text.contains('x1'), isFalse);
      expect(text, startsWith('pin '));
      expect(text, endsWith(') and 7 39'));
    });

    test('are not looked for in the placeholders of the others', () {
      const secret = 'made-up-long-one';
      final placeholder = scrub([secret], secret);
      final inside = placeholder.replaceAll(RegExp('[^a-z]'), '');
      final text = scrub([secret, inside.substring(0, 3)], 'a $secret b');
      expect(text == 'a $placeholder b', isTrue);
    });

    test('go in an address and as Base64 too', () {
      const secret = 'made up/7c+1';
      final signIn = base64.encode(utf8.encode('me:$secret'));
      for (final (index, (text, written)) in [
        for (final form in [
          secret,
          Uri.encodeComponent(secret),
          Uri.encodeQueryComponent(secret),
        ])
          (form, form),
        // What is the secret's alone of it, behind the name.
        (signIn, signIn.substring(4, 16)),
      ].indexed) {
        expect(
          scrub([secret], 'said $text!').contains(written),
          isFalse,
          reason: 'form $index',
        );
      }
    });

    test('that are blank, or none, change nothing', () {
      expect(scrub(['', '  '], 'as it was'), 'as it was');
      expect(scrub(const [], 'as it was'), 'as it was');
    });

    test('long ones leave the search its room', () {
      final many = [for (var i = 0; i < 60; i++) 'made-up-$i-' * 100];
      final text = scrub(many, 'said ${many.last} here', settings: many);
      expect(text, startsWith('said '));
      expect(text, endsWith(' here'));
      expect(text.contains('made-up'), isFalse);
    });
  });
}

/// Re-check 6's table (Ruling 2E-75): a settings text, a line a scraper
/// logs that holds it in a credential's name or as a scheme word, and the
/// value that must not reach the log. The last rows: a cookie's camel name,
/// and a settings text as a value just before a credential's name, whatever
/// the name's separator.
const _namesAndWords = [
  (
    'token',
    '{"access_token":"ya29.SECRETVALUE12345","expires_in":3600}',
    'SECRETVALUE12345',
  ),
  ('token', 'token=SECRETVALUE12345', 'SECRETVALUE12345'),
  ('password', 'password=hunter2xyz', 'hunter2xyz'),
  ('secret', 'client_secret=SECRETVALUE12345', 'SECRETVALUE12345'),
  (
    'Bearer',
    'Authorization: Bearer SECRETVALUE12345abcdef',
    'SECRETVALUE12345',
  ),
  ('Basic', 'Authorization: Basic dXNlcjpzM2NyM3RwYXNzd29yZA==', 'dXNlcjpz'),
  ('alice123', '{"token_alice123":"SECRETVALUE12345"}', 'SECRETVALUE12345'),
  ('alice123', '{"alice123_token":"SECRETVALUE12345"}', 'SECRETVALUE12345'),
  ('mysite', 'mysite_cookie=SESSION123456789; other=1', 'SESSION123456789'),
  ('mysite', 'X-mysite-Cookie: SESSION123456789', 'SESSION123456789'),
  (
    'mysite',
    'mysiteCookies: a=SESSION123456789; b=SESSION987654321',
    'SESSION987654321',
  ),
  ('alice123', 'user=alice123 password = hunter2xyz', 'hunter2xyz'),
  (
    'alice123',
    'user=alice123 access_token: SECRETVALUE12345',
    'SECRETVALUE12345',
  ),
  ...kRecheck7Rows,
];

/// The best of five timed runs of [scrub], after one that compiles it.
Duration _bestOfFive(String Function() scrub) {
  scrub();
  var best = const Duration(days: 1);
  for (var i = 0; i < 5; i++) {
    final used = threadTime(scrub);
    if (used < best) best = used;
  }
  return best;
}

/// Whether [secrets]' scrub of [text] at [keep] ends in a placeholder.
bool _endsRedacted(NuvioSecrets secrets, StringBuffer text, int keep) =>
    secrets.scrub('$text', keep: keep).endsWith(_r);

/// The scrub's rule, read plainly: of [text]'s first [keep] characters and
/// as many as the longest secret has, but no more than [maxExtra], every
/// character inside a secret's occurrence is covered, and so is the longest
/// start of each secret, of 4 or more characters, that ends that part; each
/// run of covered characters becomes one placeholder. A secret is a value of
/// [values] of 4 or more characters, as it is and as JSON writes it inside a
/// string.
String _plainScrub(
  String text,
  List<String> values,
  int keep, {
  int maxExtra = kNuvioSecretsMaxExtra,
}) {
  final secrets = <String>{
    for (final value in values)
      if (value.length >= 4) ...[
        value,
        jsonEncode(value).substring(1, jsonEncode(value).length - 1),
      ],
  };
  if (secrets.isEmpty) return text;
  final longest = secrets.map((secret) => secret.length).reduce(max);
  final int end = min(text.length, max(keep, 0) + min(longest, maxExtra));
  final read = text.substring(0, end);
  final covered = List.filled(end, false);
  for (final secret in secrets) {
    for (var at = 0; at + secret.length <= end; at++) {
      if (read.startsWith(secret, at)) {
        covered.fillRange(at, at + secret.length, true);
      }
    }
    for (var length = min(secret.length - 1, end); length >= 4; length--) {
      if (read.endsWith(secret.substring(0, length))) {
        covered.fillRange(end - length, end, true);
        break;
      }
    }
  }
  final scrubbed = StringBuffer();
  for (var i = 0; i < end; i++) {
    if (!covered[i]) {
      scrubbed.write(read[i]);
    } else if (i == 0 || !covered[i - 1]) {
      scrubbed.write(_r);
    }
  }
  return scrubbed.toString();
}
