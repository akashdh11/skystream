import 'package:flutter_test/flutter_test.dart';
import 'package:sky_data/sky_data.dart' show ExtensionIds;
import 'package:sky_extensions/sky_extensions.dart';

void main() {
  group('StremioAddress', () {
    test('normalises the shapes people actually paste', () {
      expect(
        StremioAddress.normalize('addon.test'),
        'https://addon.test/manifest.json',
      );
      expect(
        StremioAddress.normalize('stremio://addon.test/manifest.json'),
        'https://addon.test/manifest.json',
      );
      expect(
        StremioAddress.normalize('https://example.com/config/manifest.json/'),
        'https://example.com/config/manifest.json',
      );
      expect(
        StremioAddress.normalize('https://example.com/x#frag'),
        'https://example.com/x/manifest.json',
      );
    });

    test('is the one rule ExtensionIds applies', () {
      for (final address in [
        'addon.test',
        'stremio://addon.test/a/manifest.json?x=1#f',
        '  https://example.com/x/  ',
        '',
      ]) {
        expect(
          StremioAddress.normalize(address),
          ExtensionIds.normalizeStremioAddress(address),
        );
      }
    });

    test('knows the file an address leads to, where it asks below it', () {
      for (final (typed, file) in [
        ('https://a.test/repo.json', 'https://a.test/repo.json'),
        (' a.test/x/Repo.JSON?k=1#f ', 'https://a.test/x/Repo.JSON?k=1'),
        ('http://a.test/xmanifest.json', 'http://a.test/xmanifest.json'),
        ('stremio://a.test/repo.json', 'https://a.test/repo.json'),
        // The rule knows its own file in lower case alone.
        ('https://a.test/Manifest.JSON', 'https://a.test/Manifest.JSON'),
        ('https://a.test/manifest.json', null),
        ('https://a.test/manifest.json?k=x.json', null),
        ('https://a.test/repo.json/manifest.json', null),
        ('https://a.test/repo.json/', null),
        ('https://a.test/x?file=repo.json', null),
        ('https://a.test/x#repo.json', null),
        ('https://a.test', null),
        ('repo.json', null),
        ('localhost/repo.json', null),
        ('', null),
      ]) {
        expect(StremioAddress.typedFileOf(typed), file, reason: typed);
        if (file != null) {
          final (at, query) = switch (file.split('?')) {
            [final at, final query] => (at, '?$query'),
            _ => (file, ''),
          };
          expect(StremioAddress.normalize(typed), '$at/manifest.json$query');
        }
      }
    });

    test('keeps the configuration query string', () {
      const url = 'https://addon.test/manifest.json?providers=zts';
      expect(StremioAddress.normalize(url), url);
      expect(StremioAddress.baseOf(url), 'https://addon.test');

      final resource = StremioAddress.resourceUrl(
        url,
        resource: 'stream',
        type: 'series',
        id: 'tt0944947:1:5',
      );
      expect(
        resource.toString(),
        'https://addon.test/stream/series/tt0944947%3A1%3A5.json'
        '?providers=zts',
      );
    });

    test('appends extra props as a path segment before .json', () {
      final url = StremioAddress.resourceUrl(
        'https://addon.test/manifest.json',
        resource: 'catalog',
        type: 'movie',
        id: 'top',
        extra: {'skip': '100', 'genre': 'Action'},
      );
      expect(
        url.toString(),
        'https://addon.test/catalog/movie/top/skip=100&genre=Action.json',
      );
    });

    test('skips blank extras and encodes the values', () {
      final url = StremioAddress.resourceUrl(
        'https://addon.test/manifest.json',
        resource: 'catalog',
        type: 'movie',
        id: 'top',
        extra: {'search': 'a b&c', 'genre': '', 'skip': '20'},
      );
      expect(
        url.toString(),
        'https://addon.test/catalog/movie/top/search=a%20b%26c&skip=20.json',
      );
    });

    test('configuration in a path segment survives into resource URLs', () {
      const configured =
          'https://host.example/bmZ4LGRucDo6dXM6MTcwMA==/manifest.json';
      expect(StremioAddress.normalize(configured), configured);
      expect(
        StremioAddress.resourceUrl(
          configured,
          resource: 'catalog',
          type: 'movie',
          id: 'nfx',
        ).toString(),
        'https://host.example/bmZ4LGRucDo6dXM6MTcwMA==/catalog/movie/nfx.json',
      );
    });

    test('bare host and stremio:// links normalise to the same manifest', () {
      expect(
        StremioAddress.normalize('host.example'),
        'https://host.example/manifest.json',
      );
      expect(
        StremioAddress.normalize('stremio://host.example/manifest.json'),
        'https://host.example/manifest.json',
      );
    });

    test(
      'a key in the path and a query both survive; the label has the host',
      () {
        const manifest = 'https://addon.invalid/c2VjcmV0/manifest.json?x=1';
        final url = StremioAddress.resourceUrl(
          manifest,
          resource: 'meta',
          type: 'movie',
          id: 'tt1234567',
        );
        expect(
          url.toString(),
          'https://addon.invalid/c2VjcmV0/meta/movie/tt1234567.json?x=1',
        );
        expect(ExtensionIds.stremio(manifest).label, 'stremio:addon.invalid');
      },
    );

    test('configureOf is the page of its website, with the setup it has', () {
      // By its number: the address itself is never shown.
      for (final (index, (address, page)) in [
        ('https://addon.invalid/manifest.json', '/configure'),
        ('stremio://addon.invalid/one/manifest.json', '/one/configure'),
        ('addon.invalid/one/manifest.json?a=1&b=2', '/one/configure?a=1&b=2'),
        ('http://addon.invalid:7000/manifest.json', '/configure'),
      ].indexed) {
        final uri = StremioAddress.configureOf(address)!;
        expect(uri.host, 'addon.invalid');
        expect(
          '${uri.path}${uri.hasQuery ? '?${uri.query}' : ''}' == page,
          isTrue,
          reason: 'number $index',
        );
      }
      final plain = StremioAddress.configureOf(
        'http://addon.invalid:7000/manifest.json',
      )!;
      expect((plain.scheme, plain.port), ('http', 7000));
      expect(StremioAddress.configureOf('') == null, isTrue);
      expect(StremioAddress.configureOf('two words') == null, isTrue);
    });

    test('looksValid wants an authority and a dotted host', () {
      expect(StremioAddress.looksValid('addon.test'), isTrue);
      expect(StremioAddress.looksValid('127.0.0.1:7000'), isTrue);
      expect(StremioAddress.looksValid('localhost:11470'), isFalse);
      expect(StremioAddress.looksValid(''), isFalse);
    });
  });
}
