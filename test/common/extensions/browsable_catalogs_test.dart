// Plan 3S (Task 3S-8; decisions 19 and 23): the catalogs of the enabled
// Stremio add-ons that a person can browse, in the order Explore shows them;
// what the page around them needs to know; their titles; and when the list
// waits, is off, or changes. The list is a value: what else changes in an
// add-on gives none anew.
//
// The add-ons, their addresses and the key in each are made up
// (stremio_catalog_fakes.dart).
import 'dart:ui' show Locale;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show SafeStartDecision;
import 'package:sky_extensions/sky_extensions.dart' show StremioAddon;
import 'package:skystream/common/diagnostics/diagnostics_providers.dart'
    show safeStartDecisionProvider;
import 'package:skystream/common/extensions/browsable_catalogs.dart';
import 'package:skystream/common/extensions/searchable_providers.dart'
    show searchableProvidersProvider;
import 'package:skystream/common/extensions/stremio_providers.dart'
    show stremioRuntimeProvider;
import 'package:skystream/l10n/generated/app_localizations.dart'
    show lookupAppLocalizations;

import '../../support/stremio_catalog_fakes.dart';

/// [listed]'s catalogs in order, each as its add-on's name and its
/// `type/id`.
List<String> _names(BrowsableCatalogs listed) => [
  for (final entry in (listed as BrowsableCatalogsListed).catalogs)
    '${entry.addonName}: ${entry.catalog.key}',
];

/// The titles of [addons]' catalogs in order, in the language [locale].
List<String> _titles(List<StremioAddon> addons, {String locale = 'en'}) {
  final l10n = lookupAppLocalizations(Locale(locale));
  return [
    for (final entry in browsableCatalogsOf(addons).catalogs)
      browsableCatalogTitleOf(entry, l10n),
  ];
}

final _films = addonAt(
  'films.test',
  name: 'Films',
  logo: 'https://films.test/$kMadeUpAddonKey/logo.png',
  catalogs: [
    catalogOf('movie', 'top', name: 'Popular'),
    catalogOf('series', 'top', name: 'Popular'),
  ],
);

final _anime = addonAt(
  'anime.test',
  name: 'Anime',
  catalogs: [catalogOf('anime', 'season')],
);

final _streams = addonAt('streams.test', resources: ['stream']);

/// Every value the list gives in [rig], from now on, the first at once.
List<BrowsableCatalogs> _follow(CatalogRig rig) {
  final values = <BrowsableCatalogs>[];
  rig.container.listen(
    browsableCatalogsProvider,
    (_, next) => values.add(next),
    fireImmediately: true,
  );
  return values;
}

/// Waits until [done] holds, for at most 10 s.
Future<void> _until(bool Function() done) async {
  final deadline = DateTime.now().add(const Duration(seconds: 10));
  while (!done()) {
    if (DateTime.now().isAfter(deadline)) fail('timed out waiting');
    await Future<void>.delayed(Duration.zero);
  }
}

void main() {
  group('the catalogs a person can browse', () {
    test('are those that need neither a search nor another extra, of the '
        "add-ons that serve catalogs, in the add-ons' order and then each "
        "one's own", () {
      const search = {'name': 'search'};
      const searchOnly = {'name': 'search', 'isRequired': true};
      final listed = browsableCatalogsOf([
        addonAt(
          'b.test',
          catalogs: [
            catalogOf('movie', 'find', extra: [searchOnly]),
            catalogOf(
              'movie',
              'top',
              genres: ['Drama'],
              extra: [
                search,
                {'name': 'skip'},
              ],
            ),
            catalogOf(
              'series',
              'by-genre',
              extra: [
                {'name': 'genre', 'isRequired': true},
              ],
            ),
            catalogOf('other', 'mixed'),
          ],
        ),
        addonAt(
          'nothing-served.test',
          resources: ['stream'],
          catalogs: [catalogOf('movie', 'top')],
        ),
        _anime,
      ]);
      expect(_names(listed), [
        'b.test: movie/top',
        'b.test: other/mixed',
        'Anime: anime/season',
      ]);
    });

    test('count one that is listed twice once', () {
      final listed = browsableCatalogsOf([
        addonAt(
          'a.test',
          catalogs: [
            catalogOf('movie', 'top', name: 'First'),
            catalogOf('movie', 'top', name: 'Again'),
            catalogOf('series', 'top'),
          ],
        ),
      ]);
      expect(_names(listed), ['a.test: movie/top', 'a.test: series/top']);
      expect(listed.catalogs.first.catalog.name, 'First');
    });

    test('each names its add-on by ref, with its name and its icon, and has '
        'an id of its own that lasts', () {
      final listed = browsableCatalogsOf([
        _films,
        addonAt('other.test', catalogs: [catalogOf('movie', 'top')]),
      ]).catalogs;
      final first = listed.first;
      expect(first.addonRef, addonRefAt('films.test'));
      expect(first.addonName, 'Films');
      expect(
        first.addonIcon == 'https://films.test/$kMadeUpAddonKey/logo.png',
        isTrue,
      );
      expect(listed.last.addonIcon, isNull);

      expect(listed.map((entry) => entry.id).toSet(), hasLength(3));
      expect(listed.map((entry) => entry.id), everyElement(hasLength(16)));

      // The same add-ons in another order, with another version and name.
      final later = browsableCatalogsOf([
        addonAt('other.test', catalogs: [catalogOf('movie', 'top')]),
        addonAt(
          'films.test',
          name: 'Renamed',
          version: '2.0.0',
          catalogs: [catalogOf('movie', 'top')],
        ),
      ]).catalogs;
      expect(later.first.id, listed.last.id);
      expect(later.last.id, first.id);

      // A type may hold a slash.
      final odd = browsableCatalogsOf([
        addonAt(
          'odd.test',
          catalogs: [catalogOf('a/b', 'c'), catalogOf('a', 'b/c')],
        ),
      ]).catalogs;
      expect(odd.first.id, isNot(odd.last.id));
    });

    test("an icon that is blank is none, and a name that is blank is the "
        "catalog's id", () {
      final entry = browsableCatalogsOf([
        addonAt(
          'a.test',
          logo: ' ',
          catalogs: [catalogOf('other', 'mixed', name: ' ')],
        ),
      ]).catalogs.single;
      expect(entry.addonIcon, isNull);
      expect(
        browsableCatalogTitleOf(
          entry,
          lookupAppLocalizations(const Locale('en')),
        ),
        'mixed',
      );
    });

    test('are equal while nothing they say has changed', () {
      StremioAddon films({
        String name = 'Films',
        String version = '1.0.0',
        String description = '',
        String? logo,
        String catalogName = 'Popular',
        List<String> genres = const ['Drama'],
      }) => addonAt(
        'films.test',
        name: name,
        version: version,
        description: description,
        logo: logo,
        catalogs: [
          catalogOf('movie', 'top', name: catalogName, genres: genres),
          catalogOf('movie', 'new'),
        ],
      );
      final listed = browsableCatalogsOf([films()]);

      final same = browsableCatalogsOf([
        films(version: '2.0.0', description: 'Better than ever'),
        addonAt('subtitles.test', resources: ['subtitles']),
      ]);
      expect(same, listed);
      expect(same.hashCode, listed.hashCode);

      final others = <String, BrowsableCatalogsListed>{
        "the add-on's name": browsableCatalogsOf([films(name: 'Pictures')]),
        "the add-on's icon": browsableCatalogsOf([
          films(logo: 'https://films.test/logo.png'),
        ]),
        "a catalog's name": browsableCatalogsOf([films(catalogName: 'Best')]),
        "a catalog's genres": browsableCatalogsOf([
          films(genres: ['Drama', 'Comedy']),
        ]),
        'an add-on that serves streams': browsableCatalogsOf([
          films(),
          _streams,
        ]),
        'what a search can ask': browsableCatalogsOf([films()], searches: true),
        'nothing': browsableCatalogsOf(const []),
      };
      for (final MapEntry(key: what, value: other) in others.entries) {
        expect(other == listed, isFalse, reason: what);
      }
    });

    test('say how many add-ons they are of, whether any is on, and whether '
        'one serves streams', () {
      final none = browsableCatalogsOf(const []);
      expect(none.catalogs, isEmpty);
      expect(none.hasAddons, isFalse);
      expect(none.servesStreams, isFalse);

      final streamsOnly = browsableCatalogsOf([_streams]);
      expect(streamsOnly.catalogs, isEmpty);
      expect(streamsOnly.hasAddons, isTrue);
      expect(streamsOnly.servesStreams, isTrue);
      expect(streamsOnly.addonCount, 0);

      final films = browsableCatalogsOf([_films, _anime, _streams]);
      expect(films.servesStreams, isTrue);
      expect(films.addonCount, 2);
      expect(browsableCatalogsOf([_films]).servesStreams, isFalse);
    });

    test('nothing they print holds an address', () {
      final listed = browsableCatalogsOf([
        addonAt(
          'odd.test',
          name: 'Films at ${addonAddress('films.test')}',
          catalogs: [catalogOf('movie', addonAddress('films.test'))],
        ),
        _films,
      ]);
      expect(listed.catalogs, hasLength(3));
      final printed = '$listed ${listed.catalogs.join(' ')}';
      expect(printed.contains(kMadeUpAddonKey), isFalse);
    });
  });

  group("a catalog's title", () {
    test('is its name, and Movies or Series after it', () {
      final addon = addonAt(
        'a.test',
        catalogs: [
          catalogOf('movie', 'top', name: ' Popular '),
          catalogOf('series', 'top', name: 'Popular'),
          catalogOf('anime', 'top', name: 'Popular'),
          catalogOf('tv', 'live', name: 'Channels'),
        ],
      );
      expect(_titles([addon]), [
        'Popular · Movies',
        'Popular · Series',
        'Popular',
        'Channels',
      ]);
      final hindi = lookupAppLocalizations(const Locale('hi'));
      expect(_titles([addon], locale: 'hi').take(2), [
        'Popular · ${hindi.movies}',
        'Popular · ${hindi.series}',
      ]);
    });

    test("has its add-on's name after it where two would read the same", () {
      expect(
        _titles([
          _films,
          addonAt(
            'more.test',
            name: 'More',
            catalogs: [
              catalogOf('movie', 'best', name: 'Popular'),
              catalogOf('tv', 'live', name: 'Channels'),
            ],
          ),
          addonAt(
            'live.test',
            name: 'Live',
            catalogs: [catalogOf('channel', 'all', name: 'Channels')],
          ),
        ]),
        [
          'Popular · Movies · Films',
          'Popular · Series',
          'Popular · Movies · More',
          'Channels · More',
          'Channels · Live',
        ],
      );
    });
  });

  group('the list the app follows', () {
    test('waits while an add-on registers and nothing can be browsed, and '
        'has it as soon as it is handed over', () async {
      final rig = CatalogRig()..view(pending: ['films.test']);
      final values = _follow(rig);
      await pumpEventQueue();
      expect(values, [const BrowsableCatalogsWaiting()]);

      // The view still says it is pending: that is a turn old by now.
      rig.register([_films]);
      await _until(() => values.last is BrowsableCatalogsListed);
      expect(_names(values.last), ['Films: movie/top', 'Films: series/top']);
      expect(values, hasLength(2));
    });

    test('is empty, not waiting, once nothing registers', () async {
      final rig = CatalogRig();
      final values = _follow(rig);
      expect(values.single, const BrowsableCatalogsWaiting());
      await _until(() => values.last is BrowsableCatalogsListed);
      final listed = values.last as BrowsableCatalogsListed;
      expect(listed.catalogs, isEmpty);
      expect(listed.hasAddons, isFalse);
    });

    test('waits for an add-on that registers beside one with nothing to '
        'browse, and keeps what shows beside one with something', () async {
      final streamsOnly = CatalogRig(addons: [_streams])
        ..view(pending: ['films.test']);
      final waiting = _follow(streamsOnly);
      await pumpEventQueue();
      expect(waiting, [const BrowsableCatalogsWaiting()]);

      final rig = CatalogRig(addons: [_films]);
      final values = _follow(rig);
      rig.view(pending: ['anime.test']);
      await pumpEventQueue();
      expect(values, hasLength(1));
      rig.register([_films, _anime]);
      await _until(() => values.length == 2);
      expect(_names(values.last), [
        'Films: movie/top',
        'Films: series/top',
        'Anime: anime/season',
      ]);
    });

    test('changes as an add-on is switched off, moved, added or removed, and '
        'not for anything else', () async {
      final rig = CatalogRig(addons: [_films, _anime]);
      final values = _follow(rig);
      Future<List<String>> after(List<StremioAddon> addons) async {
        final before = values.length;
        rig.register(addons);
        await _until(() => values.length > before);
        return _names(values.last);
      }

      expect(_names(values.last), [
        'Films: movie/top',
        'Films: series/top',
        'Anime: anime/season',
      ]);
      expect(await after([_anime, _films]), [
        'Anime: anime/season',
        'Films: movie/top',
        'Films: series/top',
      ]);
      expect(
        await after([
          _anime,
          StremioAddon(
            id: _films.id,
            manifestUrl: _films.manifestUrl,
            manifest: _films.manifest,
            enabled: false,
          ),
        ]),
        ['Anime: anime/season'],
      );

      // The same add-ons, handed over again with another version.
      final given = values.length;
      rig.register([
        addonAt(
          'anime.test',
          name: 'Anime',
          version: '1.0.1',
          catalogs: [catalogOf('anime', 'season')],
        ),
      ]);
      await pumpEventQueue();
      expect(values, hasLength(given));

      expect(await after(const []), isEmpty);
    });

    test('says whether a search has anything to ask, by the rule Search '
        'asks by', () async {
      final rig = CatalogRig(addons: [_anime]);
      final values = _follow(rig);
      bool searches() => (values.last as BrowsableCatalogsListed).searches;
      expect(searches(), isFalse);
      // Links to play are worth finding titles for.
      rig.register([_anime, _streams]);
      await pumpEventQueue();
      expect(searches(), isTrue);
      rig.register([_anime]);
      await pumpEventQueue();
      expect(searches(), isFalse);
      rig.register([
        addonAt(
          'a.test',
          catalogs: [
            catalogOf(
              'movie',
              'top',
              extra: [
                {'name': 'search'},
              ],
            ),
          ],
        ),
      ]);
      await pumpEventQueue();
      expect(searches(), isTrue);
    });

    test('waits again over a runtime that is built again, until its add-ons '
        'are back', () async {
      final rig = CatalogRig(addons: [_films]);
      final values = _follow(rig);
      await pumpEventQueue();
      expect(values, hasLength(1));

      rig.container.invalidate(stremioRuntimeProvider);
      rig.view(pending: ['films.test']);
      await _until(() => values.last == const BrowsableCatalogsWaiting());
      rig.register([_films]);
      await _until(() => values.last is BrowsableCatalogsListed);
      expect(values.last, values.first);
    });

    test("waits no longer when the add-ons' rows can't be read", () async {
      final rig = CatalogRig(viewKnown: false);
      final values = _follow(rig);
      await pumpEventQueue();
      expect(values, [const BrowsableCatalogsWaiting()]);
      rig.failView();
      await _until(() => values.last is BrowsableCatalogsListed);
      expect(_names(values.last), isEmpty);
    });

    test('is off on a launch that leaves extensions out, and builds no '
        'runtime for it', () {
      var built = false;
      final container = ProviderContainer(
        overrides: [
          safeStartDecisionProvider.overrideWithValue(
            const SafeStartDecision(skipExtensions: true, failedStarts: 2),
          ),
          // One that can't be built reads as off too.
          stremioRuntimeProvider.overrideWith((ref) {
            built = true;
            throw StateError('no runtime');
          }),
        ],
      );
      addTearDown(container.dispose);
      expect(
        container.read(browsableCatalogsProvider),
        const BrowsableCatalogsOff(),
      );
      expect(built, isFalse);
    });

    test("is off when Stremio's runtime can't be built", () {
      final container = ProviderContainer(
        retry: (_, _) => null,
        overrides: [
          safeStartDecisionProvider.overrideWithValue(SafeStartDecision.normal),
          stremioRuntimeProvider.overrideWith(
            (ref) => throw StateError('no runtime'),
          ),
          searchableProvidersProvider.overrideWith(
            (ref) => const Stream.empty(),
          ),
        ],
      );
      addTearDown(container.dispose);
      expect(
        container.read(browsableCatalogsProvider),
        const BrowsableCatalogsOff(),
      );
    });
  });
}
