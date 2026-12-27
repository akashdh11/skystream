import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_data/sky_data.dart' show ExtensionIds;
import 'package:sky_extensions/sky_extensions.dart';

StremioManifest parsed(Map<String, Object?> json) =>
    StremioManifest.parse(json)!;

void main() {
  group('StremioManifest', () {
    final manifest = parsed(const {
      'id': 'com.example.addon',
      'name': 'Example',
      'version': '1.0.0',
      'types': ['movie', 'series'],
      'idPrefixes': ['tt'],
      'resources': [
        'catalog',
        {
          'name': 'stream',
          'types': ['movie'],
        },
      ],
      'catalogs': [
        {
          'type': 'movie',
          'id': 'top',
          'name': 'Popular',
          'extra': [
            {'name': 'search', 'isRequired': false},
            {'name': 'skip'},
          ],
        },
        {
          'type': 'series',
          'id': 'search-only',
          'extra': [
            {'name': 'search', 'isRequired': true},
          ],
        },
      ],
    });

    test('parses string and object resources, inheriting defaults', () {
      expect(manifest.hasResource('catalog'), isTrue);
      expect(manifest.hasResource('stream'), isTrue);
      // A string resource inherits the manifest-level types and prefixes.
      expect(manifest.resource('catalog')!.types, ['movie', 'series']);
      expect(manifest.resource('catalog')!.idPrefixes, ['tt']);
      // An object resource keeps its own narrowing.
      expect(manifest.resource('stream')!.types, ['movie']);
    });

    test('resource types narrow first, manifest types are the fallback', () {
      expect(manifest.requestTypesFor('catalog', 'series'), contains('series'));
      expect(manifest.requestTypesFor('stream', 'movie'), contains('movie'));
      // The stream resource is movie-only, but the manifest still claims
      // series, so it falls back to it rather than skipping the add-on.
      expect(manifest.requestTypesFor('stream', 'series'), contains('series'));
    });

    test('a resource that narrows against a silent manifest is respected', () {
      final narrow = parsed(const {
        'id': 'n',
        'name': 'N',
        'version': '1',
        'resources': [
          {
            'name': 'stream',
            'types': ['movie'],
          },
        ],
      });
      expect(narrow.requestTypesFor('stream', 'movie'), ['movie']);
      expect(narrow.requestTypesFor('stream', 'series'), isEmpty);
    });

    test('an add-on that declares no types is still asked', () {
      final loose = parsed(const {
        'id': 'x',
        'name': 'X',
        'version': '1',
        'resources': ['stream'],
      });
      expect(loose.requestTypesFor('stream', 'series'), ['series']);
      expect(loose.supportsId('stream', 'kitsu:42'), isTrue);
    });

    // Bridges type their catalogs `other`. Asking only movie and series
    // yields empty stream answers, so `other` must lead the alias list.
    test('other is asked first, then movie/series fallbacks', () {
      final bridge = parsed(const {
        'id': 'qrs',
        'name': 'QRSVerse',
        'version': '1',
        'types': ['movie', 'series', 'other', 'tv'],
        'resources': [
          {
            'name': 'stream',
            'types': ['movie', 'series', 'other', 'tv'],
          },
        ],
      });
      expect(bridge.requestTypesFor('stream', 'other').first, 'other');
      expect(bridge.requestTypesFor('stream', 'other'), contains('movie'));
      expect(StremioManifest.typeAliases('other').first, 'other');
    });

    test('idPrefixes gate matches prefix and prefix:', () {
      expect(manifest.supportsId('stream', 'tt0111161'), isTrue);
      expect(manifest.supportsId('stream', 'kitsu:42'), isFalse);

      final tmdbAddon = parsed(const {
        'id': 'y',
        'name': 'Y',
        'version': '1',
        'idPrefixes': ['tmdb'],
        'resources': ['stream'],
      });
      expect(tmdbAddon.supportsId('stream', 'tmdb:1234'), isTrue);
    });

    test(
      'supportsId unions the manifest prefixes with the resource\'s own',
      () {
        final union = parsed(const {
          'id': 'u',
          'idPrefixes': ['tt'],
          'resources': [
            {
              'name': 'stream',
              'idPrefixes': ['kitsu:'],
            },
            'meta',
          ],
        });
        expect(union.supportsId('stream', 'tt0111161'), isTrue);
        expect(union.supportsId('stream', 'kitsu:42'), isTrue);
        expect(union.supportsId('stream', 'tmdb:1'), isFalse);
        // A resource with no prefixes of its own takes the manifest's.
        expect(union.supportsId('meta', 'tt1'), isTrue);
        expect(union.supportsId('meta', 'kitsu:42'), isFalse);
      },
    );

    test('search-only catalogs are not browsable rows', () {
      expect(manifest.catalogs.first.requiresSearch, isFalse);
      expect(manifest.catalogs.first.supportsSearch, isTrue);
      expect(manifest.catalogs.last.requiresSearch, isTrue);
      expect(manifest.catalogs.first.isBrowsable, isTrue);
      expect(manifest.catalogs.last.isBrowsable, isFalse);
    });

    test('only an add-on with catalogs to go through, and nothing that is met '
        'where a title is played, is one for browsing', () {
      bool of(List<String> resources, [List<Map<String, Object?>>? extra]) =>
          parsed({
            'id': 'c',
            'resources': resources,
            'catalogs': [
              if (extra != null) {'type': 'movie', 'id': 'top', 'extra': extra},
            ],
          }).onlyBrowses;
      expect(of(['catalog'], const []), isTrue);
      expect(of(['catalog', 'meta'], const []), isTrue);
      expect(of(['catalog', 'meta']), isFalse, reason: 'it lists none');
      expect(of(['meta'], const []), isFalse, reason: 'it answers none');
      expect(of(['catalog', 'stream'], const []), isFalse);
      expect(of(['catalog', 'subtitles'], const []), isFalse);
      for (final name in ['search', 'year']) {
        expect(
          of(
            ['catalog'],
            [
              {'name': name, 'isRequired': true},
            ],
          ),
          isFalse,
          reason: name,
        );
      }
    });

    test('catalog getters: skip, other required extras, genres, key', () {
      final catalog = parsed(const {
        'id': 'c',
        'catalogs': [
          {
            'type': 'movie',
            'id': 'top',
            'extra': [
              {
                'name': 'genre',
                'options': ['Action', ' ', 'Drama'],
                'optionsLimit': 1,
              },
              {'name': 'skip'},
              {'name': 'year', 'isRequired': true},
            ],
          },
        ],
      }).catalogs.single;
      expect(catalog.supportsSkip, isTrue);
      expect(catalog.requiresOtherExtra, isTrue);
      expect(catalog.genres, ['Action', 'Drama']);
      expect(catalog.extras.first.optionsLimit, 1);
      expect(catalog.key, 'movie/top');
      // A blank name is the id.
      expect(catalog.name, 'top');
    });

    test('reads the legacy extraSupported and extraRequired lists', () {
      final catalog = parsed(const {
        'id': 'c',
        'catalogs': [
          {
            'type': 'movie',
            'id': 'old',
            'extraSupported': ['search', 'skip'],
            'extraRequired': ['search'],
          },
        ],
      }).catalogs.single;
      expect(catalog.extras.map((e) => e.name), ['search', 'skip']);
      expect(catalog.requiresSearch, isTrue);
      expect(catalog.supportsSkip, isTrue);
    });

    test('reads tens of thousands of legacy names in one go', () {
      final names = [for (var i = 0; i < 40000; i++) 'n$i'];
      final watch = Stopwatch()..start();
      final catalog = parsed({
        'id': 'c',
        'catalogs': [
          {
            'type': 'movie',
            'id': 'old',
            'extra': [
              {'name': 'n1'},
            ],
            'extraSupported': names,
            'extraRequired': names,
          },
        ],
      }).catalogs.single;
      expect(catalog.extras, hasLength(names.length));
      expect(catalog.extras.first.isRequired, isFalse, reason: 'its own entry');
      expect(catalog.extras.last.isRequired, isTrue);
      // Each compared with all before it, they took over ten seconds.
      expect(watch.elapsed, lessThan(const Duration(seconds: 3)));
    });

    test('is null for a non-map, and for neither an id nor a resource', () {
      expect(StremioManifest.parse(null), isNull);
      expect(StremioManifest.parse(const ['id']), isNull);
      expect(StremioManifest.parse(const {'name': 'x'}), isNull);
      expect(StremioManifest.parse(const {'id': 'only-an-id'}), isNotNull);
      expect(
        StremioManifest.parse(const {
          'resources': ['catalog'],
        })!.id,
        '',
      );
      expect(parseStremioManifest(const {'name': 'x'}), isNull);
    });
  });

  // A catalog-only add-on whose configuration lives in a path segment.
  group('a catalog-only manifest', () {
    const manifestJson = <String, Object?>{
      'id': 'pw.ers.netflix-catalog',
      'logo': 'https://example.com/logo.png',
      'version': '1.1.1',
      'name': 'Streaming Catalogs',
      'description': 'Trending movies and series on Netflix, HBO Max…',
      'catalogs': [
        {'id': 'nfx', 'type': 'movie', 'name': 'Netflix'},
        {'id': 'nfx', 'type': 'series', 'name': 'Netflix'},
        {'id': 'dnp', 'type': 'movie', 'name': 'Disney+'},
      ],
      'resources': ['catalog'],
      'types': ['movie', 'series'],
      'idPrefixes': ['tt'],
      'behaviorHints': {'configurable': true},
    };

    test('parses and its catalogs are browsable', () {
      final manifest = parsed(manifestJson);

      expect(manifest.hasResource('catalog'), isTrue);
      expect(manifest.hasResource('meta'), isFalse);
      expect(manifest.catalogs, hasLength(3));
      for (final catalog in manifest.catalogs) {
        expect(catalog.requiresSearch, isFalse);
        expect(catalog.requiresOtherExtra, isFalse);
      }
      expect(manifest.behaviorHints.configurable, isTrue);
      expect(manifest.logo, 'https://example.com/logo.png');
    });

    // v2's re-encoding (facts-v2 3.2): every resource an object with the
    // manifest-level lists filled in, each catalog's extras spelled out, the
    // four hints always present.
    test(
      "v2's re-encoding reads with the same effective types and prefixes",
      () {
        final wire = parsed(manifestJson);
        final stored = parsed(
          jsonDecode(
            jsonEncode({
              'id': 'pw.ers.netflix-catalog',
              'name': 'Streaming Catalogs',
              'version': '1.1.1',
              'description': 'Trending movies and series on Netflix, HBO Max…',
              'logo': 'https://example.com/logo.png',
              'resources': [
                {
                  'name': 'catalog',
                  'types': ['movie', 'series'],
                  'idPrefixes': ['tt'],
                },
              ],
              'types': ['movie', 'series'],
              'idPrefixes': ['tt'],
              'catalogs': [
                for (final c in wire.catalogs)
                  {
                    'type': c.type,
                    'id': c.id,
                    'name': c.name,
                    'extra': <Object?>[],
                  },
              ],
              'behaviorHints': {
                'configurable': true,
                'configurationRequired': false,
                'adult': false,
                'p2p': false,
              },
            }),
          ) as Map<String, Object?>,
        );

        expect(stored.catalogs, hasLength(3));
        expect(stored.hasResource('catalog'), isTrue);
        expect(stored.idPrefixes, ['tt']);
        // The resource must still carry the manifest-level types.
        expect(stored.resource('catalog')!.types, ['movie', 'series']);
        for (final resource in ['catalog', 'meta']) {
          for (final type in ['movie', 'series', 'other']) {
            expect(
              stored.requestTypesFor(resource, type),
              wire.requestTypesFor(resource, type),
              reason: '$resource/$type',
            );
          }
        }
        for (final id in ['tt0111161', 'kitsu:1', 'tmdb:5']) {
          expect(
            stored.supportsId('catalog', id),
            wire.supportsId('catalog', id),
          );
        }
        expect(stored.behaviorHints.configurable, isTrue);
      },
    );

    // The listing 2G writes is the wire manifest; v2's is its re-encoding
    // (facts-v2 3.2). Both must read the same way.
    test("v2's re-encoding of extras, legacy lists and a narrowing resource reads the same", () {
      final wire = parsed(const {
        'id': 'rt',
        'name': 'Round trip',
        'version': '2.0.0',
        'types': ['movie', 'series'],
        'idPrefixes': ['tt'],
        'resources': [
          'catalog',
          {
            'name': 'stream',
            'types': ['movie'],
            'idPrefixes': ['kitsu:'],
          },
        ],
        'catalogs': [
          {
            'type': 'movie',
            'id': 'top',
            'name': 'Popular',
            'extra': [
              {
                'name': 'genre',
                'isRequired': false,
                'options': ['Action', 'Drama'],
                'optionsLimit': 1,
              },
              {'name': 'search', 'isRequired': true},
              {'name': 'skip'},
              {'name': 'year', 'isRequired': true},
            ],
          },
          {
            'type': 'series',
            'id': 'old',
            'extraSupported': ['search', 'skip'],
            'extraRequired': ['search'],
          },
          {'type': 'series', 'id': 'bare'},
        ],
      });

      // v2's AddonManifest.toJson, spelled out: legacy lists become `extra`
      // entries, a blank name its id, every resource an object.
      final stored = parsed(
        jsonDecode(
          jsonEncode({
            'id': wire.id,
            'name': wire.name,
            'version': wire.version,
            'description': '',
            'logo': null,
            'resources': [
              for (final r in wire.resources)
                {'name': r.name, 'types': r.types, 'idPrefixes': r.idPrefixes},
            ],
            'types': wire.types,
            'idPrefixes': wire.idPrefixes,
            'catalogs': [
              for (final c in wire.catalogs)
                {
                  'type': c.type,
                  'id': c.id,
                  'name': c.name,
                  'extra': [
                    for (final e in c.extras)
                      {
                        'name': e.name,
                        'isRequired': e.isRequired,
                        'options': e.options,
                        if (e.optionsLimit != null)
                          'optionsLimit': e.optionsLimit,
                      },
                  ],
                },
            ],
            'behaviorHints': {
              'configurable': false,
              'configurationRequired': false,
              'adult': false,
              'p2p': false,
            },
          }),
        ) as Map<String, Object?>,
      );

      // The spelled-out legacy catalog really has its entries.
      expect(wire.catalogs[1].extras.map((e) => e.name), ['search', 'skip']);
      expect(wire.catalogs[0].extras.first.optionsLimit, 1);

      expect(
        stored.catalogs.map((c) => c.key),
        wire.catalogs.map((c) => c.key),
      );
      for (var i = 0; i < wire.catalogs.length; i++) {
        final a = stored.catalogs[i];
        final b = wire.catalogs[i];
        expect(a.name, b.name, reason: b.key);
        expect(a.supportsSearch, b.supportsSearch, reason: b.key);
        expect(a.requiresSearch, b.requiresSearch, reason: b.key);
        expect(a.requiresOtherExtra, b.requiresOtherExtra, reason: b.key);
        expect(a.supportsSkip, b.supportsSkip, reason: b.key);
        expect(a.genres, b.genres, reason: b.key);
      }
      expect(stored.catalogs[0].genres, ['Action', 'Drama']);
      expect(stored.catalogs[2].name, 'bare');

      for (final resource in ['catalog', 'stream', 'meta']) {
        for (final type in ['movie', 'series', 'other']) {
          expect(
            stored.requestTypesFor(resource, type),
            wire.requestTypesFor(resource, type),
            reason: '$resource/$type',
          );
        }
        for (final id in ['tt0111161', 'kitsu:1', 'tmdb:5']) {
          expect(
            stored.supportsId(resource, id),
            wire.supportsId(resource, id),
            reason: '$resource/$id',
          );
        }
      }
      expect(stored.resource('stream')!.types, ['movie']);
      expect(stored.resource('stream')!.idPrefixes, ['kitsu:']);
    });

    test('it declares no stream resource, so it can never return links', () {
      expect(parsed(manifestJson).hasResource('stream'), isFalse);
    });
  });

  group('tolerance (Ruling 2G-4)', () {
    test('a number where text is expected is its text, else the default', () {
      final manifest = parsed(const {
        'id': 'a',
        'version': 1,
        'name': 7,
        'description': 2.5,
        'catalogs': [
          {'type': 'movie', 'id': 3},
        ],
      });
      expect(manifest.version, '1');
      expect(manifest.name, '7');
      expect(manifest.description, '2.5');
      expect(manifest.catalogs.single.id, '3');
      expect(manifest.catalogs.single.name, '3');
    });

    test('a field of the wrong type is absent', () {
      final manifest = parsed(const {
        'id': 'a',
        'name': ['x'],
        'version': true,
        'logo': {'url': 'x'},
        'types': 'movie',
        'resources': 'stream',
        'catalogs': {'id': 'x'},
      });
      expect(manifest.name, 'Add-on');
      expect(manifest.version, '0.0.0');
      expect(manifest.logo, isNull);
      expect(manifest.types, isEmpty);
      expect(manifest.resources, isEmpty);
      expect(manifest.catalogs, isEmpty);
    });

    test('booleans come only from booleans', () {
      final manifest = parsed(const {
        'id': 'a',
        'behaviorHints': {'configurable': 'true', 'adult': 1, 'p2p': true},
        'catalogs': [
          {
            'type': 'movie',
            'id': 'c',
            'extra': [
              {'name': 'search', 'isRequired': 'yes'},
            ],
          },
        ],
      });
      expect(manifest.behaviorHints.configurable, isFalse);
      expect(manifest.behaviorHints.adult, isFalse);
      expect(manifest.behaviorHints.p2p, isTrue);
      expect(manifest.catalogs.single.requiresSearch, isFalse);
    });

    test('a behaviorHints that is a list is ignored', () {
      final manifest = parsed(const {
        'id': 'a',
        'behaviorHints': ['p2p'],
      });
      expect(manifest.behaviorHints.p2p, isFalse);
      expect(manifest.behaviorHints.configurable, isFalse);
    });

    test('lists drop the entries they cannot read', () {
      final manifest = parsed(const {
        'id': 'a',
        'types': [
          'movie',
          null,
          ' ',
          {'x': 1},
          'series',
        ],
        'resources': [
          'stream',
          null,
          7,
          {
            'types': ['movie'],
          },
          ['x'],
        ],
        'catalogs': [
          'junk',
          {'type': 'movie'},
          {'type': 'movie', 'id': 'ok'},
        ],
      });
      expect(manifest.types, ['movie', 'series']);
      // A number is not a resource, and a nameless object is dropped.
      expect(manifest.resources.map((r) => r.name), ['stream']);
      expect(manifest.catalogs.map((c) => c.id), ['ok']);
    });
  });

  group('parseStremioDirectory', () {
    Map<String, Object?> entry(
      String id, {
      String? name,
      Map<String, Object?> extra = const {},
    }) => {
      'transportUrl': 'https://$id.addon.test/manifest.json',
      'manifest': {
        'id': id,
        'name': name ?? id,
        'version': '1',
        'resources': ['subtitles'],
        ...extra,
      },
    };

    test('is null for anything but a list', () {
      expect(parseStremioDirectory(null), isNull);
      expect(parseStremioDirectory(const {'a': 1}), isNull);
      expect(parseStremioDirectory('x'), isNull);
    });

    test('skips junk, folds duplicates by manifest id, first wins', () {
      final out = parseStremioDirectory([
        'junk',
        42,
        {'transportUrl': 'https://x.addon.test/manifest.json'},
        {
          'transportUrl': '',
          'manifest': {'id': 'e', 'name': 'E'},
        },
        {'transportUrl': 'https://y.addon.test/m.json', 'manifest': 'nope'},
        {
          'transportUrl': 'https://z.addon.test/m.json',
          'manifest': {'name': 'no id or resource'},
        },
        entry('good'),
        entry('good', name: 'second'),
        entry('other'),
      ])!;
      expect(out.map((a) => a.manifest.id), ['good', 'other']);
      expect(out.first.manifest.name, 'good');
      expect(out.first.transportUrl, 'https://good.addon.test/manifest.json');
    });

    test('a transportUrl that is not text skips the entry', () {
      final out = parseStremioDirectory([
        {
          'transportUrl': 5,
          'manifest': {
            'id': 'num',
            'name': 'Num',
            'resources': ['catalog'],
          },
        },
        entry('fine'),
      ])!;
      expect(out.map((a) => a.manifest.id), ['fine']);
    });

    test('keeps a configurationRequired entry', () {
      final out = parseStremioDirectory([
        entry(
          'cfg',
          extra: {
            'behaviorHints': {'configurationRequired': true},
          },
        ),
      ])!;
      expect(out.single.manifest.behaviorHints.configurationRequired, isTrue);
    });

    test(
      'hides p2p add-ons and pirate names, in the id, name or description',
      () {
        final out = parseStremioDirectory([
          entry(
            'hinted',
            extra: {
              'behaviorHints': {'p2p': true},
            },
          ),
          entry('named', name: 'Pirate Bay Search'),
          entry(
            'described',
            extra: {'description': 'Streams from YIFY and more'},
          ),
          entry('com.example.torrentary'),
          entry('fine', name: 'Subtitle Helper'),
        ])!;
        expect(out.map((a) => a.manifest.id), ['fine']);
      },
    );

    test('an empty name is skipped; a missing one is "Add-on"', () {
      final out = parseStremioDirectory([
        entry('blank', name: ''),
        {
          'transportUrl': 'https://m.addon.test/manifest.json',
          'manifest': {
            'id': 'missing',
            'resources': ['catalog'],
          },
        },
      ])!;
      expect(out.map((a) => a.manifest.id), ['missing']);
      expect(out.single.manifest.name, 'Add-on');
    });

    test('has each entry as the shelf has an add-on that is there', () {
      final out = parseStremioDirectory([
        {
          'transportUrl': 'stremio://cfg.addon.test/manifest.json',
          'manifest': {
            'id': 'test.cfg',
            'name': 'Needs\nSetup',
            'version': '2.1',
            'description': 'Films\u202E from somewhere',
            'logo': 'file:///etc/passwd',
            'types': ['movie'],
            'resources': ['stream', 'subtitles'],
            'behaviorHints': {
              'configurable': true,
              'configurationRequired': true,
            },
          },
        },
        {
          // A copy of one of the app's own two.
          'transportUrl': 'https://copy.addon.test/manifest.json',
          'manifest': {
            'id': StremioBuiltIns.cinemeta.manifest!.id,
            'name': 'Copy',
            'resources': ['meta'],
          },
        },
      ])!;
      final item = out.first.item;
      // By the address it has once it is added.
      expect(
        item.id,
        ExtensionIds.stremio('https://cfg.addon.test/manifest.json'),
      );
      expect(item.token, shelfTokenOf(item.id.key));
      expect((item.name, item.version), ('Needs Setup', '2.1'));
      expect(item.description, 'Films from somewhere');
      expect(item.icon, isNull);
      expect(item.types, ['movie']);
      expect(item.offers, {StremioOffer.links, StremioOffer.subtitles});
      expect((item.needsSetup, item.configurable), (true, true));
      expect(item.searchText, startsWith('needs setup'));
      expect(item.builtIn, isNull);
      expect(out.last.item.builtIn, StremioBuiltIns.cinemeta.id);
    });

    test('keeps 2,000 of 2,500 entries', () {
      final out = parseStremioDirectory([
        for (var i = 0; i < 2500; i++) entry('addon$i'),
      ])!;
      expect(out, hasLength(kStremioMaxDirectoryEntries));
      expect(out.first.manifest.id, 'addon0');
      expect(out.last.manifest.id, 'addon1999');
    });
  });

  test('the caps and the manifest body limit', () {
    expect(kStremioManifestMaxBytes, 1024 * 1024);
    expect(kStremioMaxDirectoryEntries, 2000);
  });
}
