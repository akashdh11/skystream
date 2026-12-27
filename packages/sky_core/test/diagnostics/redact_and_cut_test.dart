import 'package:sky_core/sky_core.dart';
import 'package:test/test.dart';

import 'best_of_five.dart';

void main() {
  test('a cut that would split a surrogate pair stops one unit short', () {
    final out = redactAndCut('a' * 499 + '😀');
    expect(out.length, 499);
    expect(out.codeUnits.every((u) => (u & 0xF800) != 0xD800), isTrue);
  });

  test('a whole pair that fits is kept', () {
    expect(redactAndCut('a' * 498 + '😀').length, 500);
  });

  test('a key in an address and a token= are both gone', () {
    final out = redactAndCut(
      'GET https://x.invalid/a/SECRETKEY/m.json failed; token=abc123',
    );
    expect(out, isNot(contains('SECRETKEY')));
    expect(out, isNot(contains('abc123')));
  });

  test('a short text is unchanged', () {
    expect(redactAndCut('plain words'), 'plain words');
  });

  test('max is honoured', () {
    expect(redactAndCut('abcdef', max: 3), 'abc');
  });

  // Ruling 2E-69: a caller's own scrub runs first, on the text as given, so
  // what it takes out goes whole; the patterns then read what it gives, and
  // the cut comes last.
  group('a scrub step', () {
    const text =
        'GET https://x.invalid/a/SECRETKEY/m.json failed; token=abc123 '
        'and more after it';

    test('reads the text as given, before the patterns', () {
      String? read;
      redactAndCut(text, max: 10, scrub: (given) => read = given);
      expect(read, text);
    });

    test('gives what the patterns redact, then what is cut, never half of a '
        'surrogate pair', () {
      expect(
        redactAndCut('a', scrub: (given) => '$given token=abc123'),
        'a token=<redacted>',
      );
      expect(
        redactAndCut('abcdef', max: 4, scrub: (given) => given.toUpperCase()),
        'ABCD',
      );
      expect(redactAndCut('ab', max: 4, scrub: (given) => 'xxx😀'), 'xxx');
    });
  });

  // Ruling 2E-70: what a redaction gives, redacted again, is the same text,
  // for these shapes. Not for every text: where a placeholder is glued to a
  // word, a second pass can take out more (re-check 6, Minor 1, accepted).
  test('redacting and cutting twice gives what doing it once does, on these '
      'shapes', () {
    for (final text in [
      'GET https://cdn.invalid/u/<redacted>/s/7f3a/master.m3u8?sig=Zq8x',
      'GET https://alice:<redacted>@media.invalid/library?X-Id=abc123',
      'GET https://<redacted>/eyJjb25maWciOjF9/stream/x and token=abc123',
      'Authorization: Bearer abc<redacted>defghij0123 and more',
      'jwt eyJhb<redacted>Ci.eyJzdWIiOiIxMjM0NSJ9.c2lnbm<redacted>F0dXJl',
      '{"token":"abc<redacted>def","u":"https:\\/\\/h.invalid\\/k"}',
      'x' * 600,
    ]) {
      for (final max in [500, 40, 1 << 20]) {
        final once = redactAndCut(text, max: max);
        expect(redactAndCut(once, max: max), once, reason: '$max: $text');
      }
    }
  });

  // Ruling 2E-75: a scraper's 64 KiB error text, as the runtime windows it,
  // is redacted in time, whatever its shape: `eyJ-` over and over held the
  // UI isolate for 20 s.
  test('a 64 KiB failure text is redacted in time, whatever its shape', () {
    for (final unit in ['eyJ-', 'eyJ<redacted>', 'token', 'key a']) {
      final text = (unit * (65536 ~/ unit.length + 1)).substring(0, 65536);
      // The best of five warm runs (Ruling 2E-85).
      expect(
        bestOfFive(() => redactAndCut(text)),
        lessThan(const Duration(milliseconds: 200)),
        reason: unit,
      );
    }
  });
}
