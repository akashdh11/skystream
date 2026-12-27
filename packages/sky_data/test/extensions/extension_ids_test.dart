import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_data/sky_data.dart';

void main() {
  group('slugs', () {
    test('are the first 10 and 12 hex characters of sha1', () {
      // sha1('abc') = a9993e364706816aba3e25717850c26c9cd0d89d
      expect(ExtensionIds.cloudStreamSlug('abc'), 'a9993e3647');
      expect(ExtensionIds.nuvioSlug('abc'), 'a9993e364706');
    });

    test('hash the UTF-8 bytes', () {
      expect(ExtensionIds.cloudStreamSlug('é').length, 10);
      expect(
        ExtensionIds.cloudStreamSlug('é'),
        isNot(ExtensionIds.cloudStreamSlug('e')),
      );
    });
  });

  group('ids', () {
    test('skyStream is the package name', () {
      expect(
        ExtensionIds.skyStream('com.example.p'),
        const ExtensionId(ExtensionSystem.skystream, 'com.example.p'),
      );
    });

    test('cloudStream is slug/internalName', () {
      final id = ExtensionIds.cloudStream('https://r.invalid/a.json', 'Foo');
      expect(id.system, ExtensionSystem.cloudstream);
      expect(
        id.id,
        '${ExtensionIds.cloudStreamSlug('https://r.invalid/a.json')}/Foo',
      );
    });

    test('two repositories, one internal name, two ids', () {
      expect(
        ExtensionIds.cloudStream('https://a.invalid/r.json', 'Foo'),
        isNot(ExtensionIds.cloudStream('https://b.invalid/r.json', 'Foo')),
      );
    });

    test('nuvio is slug/scraperId', () {
      final id = ExtensionIds.nuvio('https://m.invalid/manifest.json', 's1');
      expect(id.system, ExtensionSystem.nuvio);
      expect(
        id.id,
        '${ExtensionIds.nuvioSlug('https://m.invalid/manifest.json')}/s1',
      );
    });

    test('nuvioParts splits a scraper id back into its slug and scraper id, '
        'at the first slash', () {
      const manifest = 'https://m.invalid/manifest.json';
      final slug = ExtensionIds.nuvioSlug(manifest);
      for (final scraperId in ['s1', 'a/b', 'x/', '/lead', '']) {
        expect(
          ExtensionIds.nuvioParts(ExtensionIds.nuvio(manifest, scraperId)),
          (slug: slug, scraperId: scraperId),
          reason: scraperId,
        );
      }
      // No id `nuvio` makes has no slash: such an id is both parts.
      expect(
        ExtensionIds.nuvioParts(
          const ExtensionId(ExtensionSystem.nuvio, 'noslash'),
        ),
        (slug: 'noslash', scraperId: 'noslash'),
      );
    });

    test('stremio is the normalised manifest address', () {
      final id = ExtensionIds.stremio(' stremio://h.invalid/KEY ');
      expect(id.system, ExtensionSystem.stremio);
      expect(id.id, 'https://h.invalid/KEY/manifest.json');
    });
  });

  group('normalizeStremioAddress', () {
    const n = ExtensionIds.normalizeStremioAddress;
    test('turns stremio:// into https:// and appends the manifest', () {
      expect(
        n('stremio://h.invalid/KEY'),
        'https://h.invalid/KEY/manifest.json',
      );
    });
    test('trims', () {
      expect(
        n('  https://h.invalid/KEY \n'),
        'https://h.invalid/KEY/manifest.json',
      );
    });
    test('keeps an address already ending in /manifest.json', () {
      expect(
        n('https://h.invalid/KEY/manifest.json'),
        'https://h.invalid/KEY/manifest.json',
      );
    });
    test('keeps the query', () {
      expect(
        n('stremio://h.invalid/KEY?a=1&b=2'),
        'https://h.invalid/KEY/manifest.json?a=1&b=2',
      );
      expect(
        n('https://h.invalid/manifest.json?a=1'),
        'https://h.invalid/manifest.json?a=1',
      );
    });
    test('bare host, trailing slashes, fragment, empty', () {
      expect(n('h.invalid'), 'https://h.invalid/manifest.json');
      expect(n('http://h.invalid///'), 'http://h.invalid/manifest.json');
      expect(
        n('https://h.invalid/x#frag'),
        'https://h.invalid/x/manifest.json',
      );
      expect(n('   '), '');
    });
  });

  group('normalizeNuvioAddress', () {
    const n = ExtensionIds.normalizeNuvioAddress;
    test('turns nuvio:// into https:// and appends the manifest', () {
      expect(n('nuvio://h.invalid/KEY'), 'https://h.invalid/KEY/manifest.json');
    });
    test('trims, and keeps one trailing slash trimmed', () {
      expect(
        n(' https://h.invalid/KEY/ '),
        'https://h.invalid/KEY/manifest.json',
      );
    });
    test('keeps any .json address, case-insensitively', () {
      expect(
        n('https://h.invalid/manifest.json'),
        'https://h.invalid/manifest.json',
      );
      expect(n('https://h.invalid/Other.JSON'), 'https://h.invalid/Other.JSON');
    });
    test('keeps the query, with the question mark', () {
      expect(
        n('nuvio://h.invalid/KEY?a=1'),
        'https://h.invalid/KEY/manifest.json?a=1',
      );
    });
    test('bare host, fragment, empty', () {
      expect(n('h.invalid'), 'https://h.invalid/manifest.json');
      expect(
        n('https://h.invalid/x#frag'),
        'https://h.invalid/x/manifest.json',
      );
      expect(n(''), '');
    });
  });
}
