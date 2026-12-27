// Plan 3S (Task 3S-9): an add-on's catalog as a grid page's target,
// `kind=catalog`. It writes the add-on's ref, the catalog's type and id, then
// its genre and its name where given, and reads them back equal. A query with
// no ref, type or id names no grid. No address reaches a location: only a ref
// is written or read as the add-on, and `toString` cuts any address to its
// host.
import 'package:sky_core/sky_core.dart';
import 'package:test/test.dart';

/// An add-on's ref: 16 lowercase hex characters.
const _ref = '0123456789abcdef';

/// A valid query, which a test spoils one key at a time.
const _catalog = <String, String>{
  'kind': 'catalog',
  'addon': _ref,
  'type': 'movie',
  'id': 'top',
};

/// [query] as the router carries it: written into a grid page's location and
/// read back.
Map<String, String> _throughALocation(Map<String, String> query) =>
    Uri.parse(Uri(path: '/explore/grid', queryParameters: query).toString())
        .queryParameters;

/// [value], known only at run time: an object built from it is a new one, and
/// never the canonical constant.
T _atRunTime<T>(T value) => value;

void main() {
  test("a catalog's query is kind=catalog, addon, type, id, then genre and "
      'name, and reads back equal', () {
    final cases = <GridTarget, Map<String, String>>{
      const StremioCatalogGrid(_ref, 'movie', 'top'): _catalog,
      const StremioCatalogGrid(
        _ref,
        'series',
        'top',
        genre: 'Drama',
        name: 'Popular · Series',
      ): {
        'kind': 'catalog',
        'addon': _ref,
        'type': 'series',
        'id': 'top',
        'genre': 'Drama',
        'name': 'Popular · Series',
      },
      // Each optional alone.
      const StremioCatalogGrid(_ref, 'movie', 'top', genre: 'Drama'): {
        ..._catalog,
        'genre': 'Drama',
      },
      const StremioCatalogGrid(_ref, 'movie', 'top', name: 'Popular'): {
        ..._catalog,
        'name': 'Popular',
      },
      // What the add-on chooses is kept as it is: a slash, spaces about it,
      // the characters a query escapes, and Unicode.
      const StremioCatalogGrid(
        _ref,
        'tv/live',
        ' list?a=1&b=2#c ',
        genre: 'Sci-Fi & Fantasy',
        name: 'शीर्ष १० · 100% +',
      ): {
        'kind': 'catalog',
        'addon': _ref,
        'type': 'tv/live',
        'id': ' list?a=1&b=2#c ',
        'genre': 'Sci-Fi & Fantasy',
        'name': 'शीर्ष १० · 100% +',
      },
    };
    for (final MapEntry(key: target, value: query) in cases.entries) {
      final written = target.toQuery();
      expect(written, query, reason: '$target');
      expect([...written.keys], [...query.keys], reason: '$target: the order');
      expect(GridTarget.fromQuery(written), target, reason: '$target');
      expect(
        GridTarget.fromQuery(_throughALocation(written)),
        target,
        reason: '$target, through a location',
      );
    }
    final read =
        GridTarget.fromQuery({
              ..._catalog,
              'genre': 'Drama',
              'name': 'Popular',
            })!
            as StremioCatalogGrid;
    expect(
      [read.addonRef, read.type, read.id, read.genre, read.name],
      [_ref, 'movie', 'top', 'Drama', 'Popular'],
    );
  });

  test('a missing or blank addon, type or id names no grid; a blank genre or '
      'name is left out; other keys are ignored', () {
    for (final key in ['addon', 'type', 'id']) {
      expect(
        GridTarget.fromQuery({..._catalog}..remove(key)),
        isNull,
        reason: 'no $key',
      );
      for (final blank in ['', ' \t ']) {
        expect(
          GridTarget.fromQuery({..._catalog, key: blank}),
          isNull,
          reason: '$key is "$blank"',
        );
      }
    }
    const bare = StremioCatalogGrid(_ref, 'movie', 'top');
    for (final blank in ['', '   ']) {
      expect(
        StremioCatalogGrid(
          _ref,
          'movie',
          'top',
          genre: blank,
          name: blank,
        ).toQuery(),
        _catalog,
        reason: '"$blank", written',
      );
      expect(
        GridTarget.fromQuery({..._catalog, 'genre': blank, 'name': blank}),
        bare,
        reason: '"$blank", read',
      );
    }
    // Another kind's keys, and none's.
    expect(
      GridTarget.fromQuery({..._catalog, 'section': 's', 'skip': '100'}),
      bare,
    );
  });

  test('only a ref stands for the add-on in a location: an address is neither '
      'written nor read', () {
    // Made up: an add-on's address with the person's key in it.
    const address = 'https://addon.test/made-up-k3y/manifest.json';
    for (final wrong in [
      address,
      'stremio:$address',
      '0123456789ABCDEF',
      '0123456789abcde',
      '0123456789abcdef0',
      'g123456789abcdef',
    ]) {
      final written = StremioCatalogGrid(wrong, 'movie', 'top').toQuery();
      expect(written.containsKey('addon'), isFalse, reason: 'written');
      expect(GridTarget.fromQuery(written), isNull, reason: 'read back');
      expect(
        GridTarget.fromQuery({..._catalog, 'addon': wrong}),
        isNull,
        reason: 'read',
      );
    }
  });

  test('equality and hashCode cover the kind and every field', () {
    const target = StremioCatalogGrid(
      _ref,
      'movie',
      'top',
      genre: 'g',
      name: 'n',
    );
    // Built at run time, so equal and not identical.
    final same = StremioCatalogGrid(
      _atRunTime(_ref),
      'movie',
      'top',
      genre: 'g',
      name: 'n',
    );
    expect(identical(same, target), isFalse);
    expect(same, target);
    expect(same.hashCode, target.hashCode);
    for (final other in const <GridTarget>[
      StremioCatalogGrid(
        'fedcba9876543210',
        'movie',
        'top',
        genre: 'g',
        name: 'n',
      ),
      StremioCatalogGrid(_ref, 'series', 'top', genre: 'g', name: 'n'),
      StremioCatalogGrid(_ref, 'movie', 'new', genre: 'g', name: 'n'),
      StremioCatalogGrid(_ref, 'movie', 'top', genre: 'h', name: 'n'),
      StremioCatalogGrid(_ref, 'movie', 'top', name: 'n'),
      StremioCatalogGrid(_ref, 'movie', 'top', genre: 'g', name: 'm'),
      StremioCatalogGrid(_ref, 'movie', 'top', genre: 'g'),
      // Another kind, of the same words.
      ProviderSectionGrid('movie', 'top', name: 'n'),
      AniListSectionGrid('top', genre: 'g', name: 'n'),
    ]) {
      expect(other, isNot(target), reason: '$other');
      expect(target, isNot(other), reason: '$other');
      // A field left out of the hash would let these collide.
      expect(other.hashCode, isNot(target.hashCode), reason: '$other');
    }
  });

  test('toString cuts every address to its host', () {
    const address = 'https://addon.test/made-up-k3y/manifest.json';
    const target = StremioCatalogGrid(
      address,
      address,
      address,
      genre: address,
      name: address,
    );
    final text = '$target';
    expect(text.contains('made-up-k3y'), isFalse);
    expect(text, contains('addon.test'));
    expect(
      '${const StremioCatalogGrid(_ref, 'movie', 'top', genre: 'Drama', name: 'Popular')}',
      'StremioCatalogGrid($_ref, movie, top, genre: Drama, name: Popular)',
    );
    expect(
      '${const StremioCatalogGrid(_ref, 'movie', 'top')}',
      'StremioCatalogGrid($_ref, movie, top)',
    );
  });
}
