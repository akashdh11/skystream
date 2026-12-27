/// The person's Stremio add-ons for Explore's suites (plan 3S, Task 3S-13): two
/// made-up ones, served from the suite's own process on the loopback, their
/// pictures the poster server's; how they are added to the app and taken off it
/// again; and what their rows are called.
///
/// Neither is anybody's. Each address holds a made-up key, as a configured
/// add-on's does, and nothing here prints it or lets it into a failure.
// What could not be taken off or stopped is printed, by its type alone.
// ignore_for_file: avoid_print
library;

import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderContainer;
import 'package:flutter_test/flutter_test.dart' show TestFailure;
import 'package:sky_data/sky_data.dart' show ExtensionIds;
import 'package:sky_extensions/sky_extensions.dart' show CallScope;
import 'package:sky_test/sky_test.dart'
    show StremioStandIn, StremioStandInCatalog;
import 'package:skystream/common/extensions/catalog_providers.dart'
    show stremioAddonCatalogProvider;
import 'package:skystream/common/extensions/stremio_providers.dart'
    show stremioRuntimeProvider;

import '../../support/test_undo.dart' show takeBack;

/// The genres of [ExploreAddons.films]' first catalog, each title in one, by
/// turns.
const exploreAddonGenres = [
  'Stand-in Drama',
  'Stand-in Comedy',
  'Stand-in Crime',
];

/// The first add-on's catalogs: films with genres, more than a page of them;
/// series; wide pictures; and one that only a search asks.
const _films = [
  StremioStandInCatalog(
    'movie',
    'popular',
    name: 'Stand-in Popular',
    titles: 250,
    genres: exploreAddonGenres,
  ),
  StremioStandInCatalog(
    'series',
    'running',
    name: 'Stand-in Running',
    titles: 40,
  ),
  StremioStandInCatalog(
    'movie',
    'wide',
    name: 'Stand-in Wide',
    shape: 'landscape',
  ),
  StremioStandInCatalog(
    'movie',
    'search',
    name: 'Stand-in Search',
    titles: 40,
    needs: 'search',
  ),
];

/// The second add-on's, in the suite that drives a row's states: none of its
/// titles, an answer that waits, and a failure.
const _states = [
  StremioStandInCatalog('movie', 'empty', name: 'Stand-in Empty', titles: 0),
  StremioStandInCatalog('movie', 'slow', name: 'Stand-in Slow', slow: true),
  StremioStandInCatalog(
    'movie',
    'failing',
    name: 'Stand-in Failing',
    failing: true,
  ),
];

/// The second add-on's, in the memory check: five that answer, so that the page
/// has eight rows, as Movies & Shows has.
const _more = [
  StremioStandInCatalog('movie', 'new', name: 'Stand-in New', titles: 60),
  StremioStandInCatalog('series', 'new', name: 'Stand-in Started', titles: 60),
  StremioStandInCatalog(
    'series',
    'wide',
    name: 'Stand-in Scenes',
    shape: 'landscape',
  ),
  StremioStandInCatalog('movie', 'older', name: 'Stand-in Older', titles: 90),
  StremioStandInCatalog('series', 'older', name: 'Stand-in Ended', titles: 90),
];

/// Two add-ons over their stand-ins, for the suites that show Explore's Stremio
/// page: [serve] them, [install] them into the running app, wait until they are
/// [installed], and in the suite's `finally` [remove] them and [close] them.
final class ExploreAddons {
  ExploreAddons._(this.films, this.others);

  /// How many rows Explore's Stremio page has with either pair: the memory
  /// check's walk goes over the eight of [serveFull].
  static const int fullRows = 8;

  /// The two add-ons with a row in each state: [films], and one whose three
  /// catalogs are empty, slow and failing.
  ///
  /// [art] is where the titles' pictures are, the poster server's
  /// `stremioArt`.
  static Future<ExploreAddons> serveStates({required Uri art}) =>
      _serve(art, _states);

  /// The two add-ons with [fullRows] rows of titles.
  static Future<ExploreAddons> serveFull({required Uri art}) =>
      _serve(art, _more);

  static Future<ExploreAddons> _serve(
    Uri art,
    List<StremioStandInCatalog> second,
  ) async {
    final films = await StremioStandIn.start(
      name: 'Stand-in Films',
      catalogs: _films,
      art: art,
      titlePages: true,
    );
    try {
      final others = await StremioStandIn.start(
        name: 'Stand-in Others',
        catalogs: second,
        art: art,
        titlePages: true,
      );
      return ExploreAddons._(films, others);
    } on Object {
      await films.close();
      rethrow;
    }
  }

  /// The add-on of the first rows, and the one a search asks.
  final StremioStandIn films;

  /// The add-on of the rows after them.
  final StremioStandIn others;

  final List<String> _added = [];

  /// How many requests the two have answered so far.
  int get requests => films.requests.length + others.requests.length;

  /// Adds both through the app's own store of add-ons, as a person's address
  /// does, [films] first.
  ///
  /// A failure says which of the two it was and the error's type, and no
  /// address.
  Future<void> install(ProviderContainer container) async {
    final scope = CallScope();
    for (final addon in [films, others]) {
      try {
        final view = await container
            .read(stremioAddonCatalogProvider)
            .addRepository(addon.manifestUrl, scope: scope);
        _added.add(view.url);
      } on Object catch (error) {
        throw TestFailure(
          'The add-on ${addon.name} was not added (${error.runtimeType}).',
        );
      }
    }
  }

  /// Whether the app's runtime serves both.
  bool installed(ProviderContainer container) {
    final serving = {
      for (final addon in container.read(stremioRuntimeProvider).enabledAddons)
        addon.id,
    };
    return _added.length == 2 &&
        _added.every((url) => serving.contains(ExtensionIds.stremio(url)));
  }

  /// Takes both off the app again, with no row of them left. It never throws,
  /// since a suite calls it in a `finally`.
  Future<void> remove(ProviderContainer container) async {
    if (_added.isEmpty) return;
    try {
      await takeBack(
        container,
        container.read(stremioAddonCatalogProvider),
        repositories: _added,
      );
      _added.clear();
    } on Object catch (error) {
      print('PERF_EXPLORE could not take an add-on off (${error.runtimeType})');
    }
  }

  /// Stops both, those requests that still wait dropped. It never throws.
  Future<void> close() async {
    for (final addon in [films, others]) {
      try {
        await addon.close();
      } on Object catch (error) {
        print(
          'PERF_EXPLORE could not stop ${addon.name} (${error.runtimeType})',
        );
      }
    }
  }
}
