// Explore's Stremio page for its tests (plan 3S, Task 3S-10): made-up states of
// its catalogs, which `exploreScreenOverrides(catalogs:)` shows. Every add-on,
// title, id and address is made up.
import 'package:sky_core/sky_core.dart'
    show MultimediaContentType, StremioTitle;
import 'package:sky_extensions/sky_extensions.dart' show StremioAddon;
import 'package:skystream/common/browse/browse_item.dart';
import 'package:skystream/common/extensions/browsable_catalogs.dart';
import 'package:skystream/common/metadata/explore_words.dart';
import 'package:skystream/features/explore/application/explore_catalogs.dart';

import '../../../support/stremio_catalog_fakes.dart';
import 'explore_fakes.dart';

/// The feed in Stremio mode, which holds the choice alone.
final exploreStremioFeed = exploreLive(mode: ExploreMode.stremio);

/// The add-on at [host], named [name], with [catalogs] of films, named
/// "Catalog 1" on, that serves streams too while [streams].
StremioAddon addonWith(
  String host,
  int catalogs, {
  String name = 'Made-up Films',
  String? logo,
  bool streams = true,
}) => addonAt(
  host,
  name: name,
  logo: logo,
  resources: ['catalog', if (streams) 'stream'],
  catalogs: [
    for (var at = 1; at <= catalogs; at++)
      catalogOf('movie', 'c$at', name: 'Catalog $at'),
  ],
);

/// [count] made-up titles of an add-on, from number [from] on, with landscape
/// pictures while [landscape].
List<BrowseItem> catalogItems(
  int count, {
  int from = 1,
  bool landscape = false,
}) => List.unmodifiable([
  for (var at = from; at < from + count; at++)
    BrowseItem(
      title: 'Made-up title $at',
      target: StremioTitle(
        'movie',
        'tt$at',
        addonRef: addonRefAt('films.test'),
        name: 'Made-up title $at',
      ),
      posterUrl: 'https://img.test/$at.jpg',
      backdropUrl: 'https://img.test/$at-wide.jpg',
      type: MultimediaContentType.movie,
      year: 2020,
      landscape: landscape,
    ),
]);

/// A row that shows [count] titles.
CatalogRowLoad catalogRow(int count, {int from = 1, bool landscape = false}) =>
    CatalogRowShown(catalogItems(count, from: from, landscape: landscape));

/// Stremio's page of [addons], one with four catalogs unless given, whose rows
/// are [every] but those [rows] gives by their place, each a landscape one when
/// its titles are or [wide] has its place; and its hero [hero], or of the first
/// row that shows titles, or that waits while none does.
ExploreCatalogsState catalogsState({
  List<StremioAddon>? addons,
  CatalogRowLoad every = const CatalogRowLoading(),
  Map<int, CatalogRowLoad> rows = const {},
  Set<int> wide = const {},
  CatalogHero? hero,
  bool searches = true,
}) {
  final listed = browsableCatalogsOf(
    addons ?? [addonWith('films.test', 4)],
    searches: searches,
  );
  final all = [
    for (final (at, catalog) in listed.catalogs.indexed)
      CatalogRow(
        catalog,
        load: rows[at] ?? every,
        landscape: switch (rows[at] ?? every) {
          CatalogRowShown(:final items) => items.first.landscape,
          _ => wide.contains(at),
        },
      ),
  ];
  return ExploreCatalogsState(
    catalogs: listed,
    rows: List.unmodifiable(all),
    hero: hero ?? _heroOf(all),
  );
}

CatalogHero _heroOf(List<CatalogRow> rows) {
  for (final row in rows) {
    if (row.load case CatalogRowShown(:final items)) {
      return heroOfCatalog(row.catalog, items);
    }
  }
  return const CatalogHeroWaiting();
}

/// The hero on [catalog]'s first three [items], each of two genres.
CatalogHeroShown heroOfCatalog(
  BrowsableCatalog catalog,
  List<BrowseItem> items,
) {
  final slides = [...items.take(3)];
  return CatalogHeroShown(
    catalog,
    slides,
    genres: [
      for (final _ in slides) const ['Drama', 'Mystery'],
    ],
  );
}
