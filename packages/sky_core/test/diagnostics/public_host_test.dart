import 'package:sky_core/sky_core.dart' show publicHostOf;
import 'package:test/test.dart';

/// Made-up keys, each a whole label of an address's host.
const _keys = [
  // 32 hex digits, a UUID, 20 and 52 letters and digits, 16 of them, 8 of them.
  '9f8e7d6c5b4a39281706f5e4d3c2b1a0',
  '3f0c9a1e-5b7d-4e2f-8a6c-1d2e3f4a5b6c',
  '3f0c9a1e-5b7d-4821-8a6c-1d2e3f4a5b6c',
  'q7w3e9r2t5y8u1i4o6p0',
  'k3yk3yk3yk3yk3yk3yk3yk3yk3yk3yk3yk3yk3yk3yk3yk3yk3yk',
  'a1s2d3f4g5h6j7k8',
  'k3y7q2m9',
  // Letters alone, and digits alone.
  'qwmznxbcvlaksjdhfgqpwoeiruty',
  '123456789012',
  // In groups.
  'ab12-cd34-ef56-gh78',
  'k3yab-q7xwz-m2npr-t9vsd',
  'ab12-cdef-gh34-ijkl',
  'abcd-efgh-ij5k',
];

/// Hosts nobody's key stands in, and those whose name only looks like one.
const _plain = [
  'addon.test',
  'www.addon.test',
  'v3-films.addon.test',
  'films-v3.addon.test',
  'raw.githubusercontent.com',
  'node12-eu-west3.cdn.test',
  'node12.eu-central-1.addon.test',
  'cdn2.s3.addon.test',
  'b2b4u.addon.test',
  'ip-10-0-0-12.addon.test',
  'my-films-and-series.addon.test',
  'film-blog-2024.addon.test',
  'eu-de-s3.addon.test',
  'xn--80ak6aa92e.addon.test',
  'addon.test.',
  'localhost',
  'localhost.',
  'nas',
  'raspberrypi4',
  '192.168.100.200',
  '10.0.0.1',
  '::1',
  'fe80::1ff:fe23:4567:890a',
  'fe80::1%25en0',
  '::ffff:192.0.2.7',
  // Other scripts, as they are and as a Uri writes them.
  'bücher.test',
  'b%c3%bccher.test',
  'películas.рф',
  '',
  // The name somebody registered, under a country's own and at a hosting
  // service too.
  '9f8e7d6c5b4a39281706f5e4d3c2b1a0.test',
  'm4ufree.co.uk',
  'www.m4ufree.co.uk',
  'm4ufree.com.br',
  'k3y7q2m9.vercel.app',
  'k3y7q2m9.up.railway.app',
];

/// Hosts with a key beside words, and how a text names them.
const _beside = {
  'films-9k2f8x1q.vercel.app': 'films-….vercel.app',
  'films-9k2f8x1q.up.railway.app': 'films-….up.railway.app',
  '9k2f8x1q-films.addon.test': '…-films.addon.test',
  'films_9k2f8x1q.addon.test': 'films_….addon.test',
  'user-9k2f8x1q-films.addon.test': 'user-…-films.addon.test',
  'films-ab12-cd34-ef56.addon.test': 'films-….addon.test',
  'films-ab12-cdef-ghij.addon.test': 'films-….addon.test',
  '9k2f8x1q.m4ufree.co.uk': '….m4ufree.co.uk',
  '9k2f8x1q.films.github.io': '….films.github.io',
  'ip-192-168-100-200.addon.test': 'ip-….addon.test',
};

void main() {
  // No key is printed when one is left: which one it was says enough.
  test('a label that looks like a key goes, and … stands in its place', () {
    for (final (i, key) in _keys.indexed) {
      for (final (host, left) in [
        ('$key.addon.test', '….addon.test'),
        ('$key.eu.addon.test', '….eu.addon.test'),
        ('www.$key.addon.test', 'www.….addon.test'),
        ('$key.$key.addon.test', '….….addon.test'),
        ('${key.toUpperCase()}.addon.test', '….addon.test'),
        // Typed alone, where an address belongs, or as a token of three parts.
        (key, '…'),
        ('$key.', '….'),
        ('$key..', '…..'),
        ('.$key', '.…'),
        ('$key.$key.$key', '….….…'),
        // No hosts at all.
        ('films:$key', '…'),
        ('$key:$key', '…'),
        ('my%20key%20$key.addon.test', '…'),
        ('$key,a.test', '…'),
        ('{$key}.a.test', '…'),
      ]) {
        expect(publicHostOf(host) == left, isTrue, reason: 'key $i');
      }
    }
  });

  test('beside words only the piece that looks like one goes', () {
    for (final MapEntry(key: host, value: left) in _beside.entries) {
      expect(publicHostOf(host) == left, isTrue, reason: left);
    }
  });

  test('words are no host, and a full stop at the end makes no name', () {
    expect(publicHostOf('two%20words'), '…');
    expect(publicHostOf('two%20words.more%20words'), '…');
    expect(publicHostOf('a:b'), '…');
    expect(publicHostOf('.'), '.');
    expect(publicHostOf('...'), '...');
  });

  test('a host without one stays as it is, and so does the name somebody '
      'registered', () {
    for (final host in _plain) {
      expect(publicHostOf(host), host);
    }
  });

  test('its own answer stays as it is', () {
    for (final host in [
      ..._plain,
      ..._beside.keys,
      for (final key in _keys) '$key.a.b.test',
    ]) {
      final once = publicHostOf(host);
      expect(publicHostOf(once) == once, isTrue);
    }
  });
}
