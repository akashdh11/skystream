import 'dart:async' show Completer;

import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_core/sky_core.dart'
    show
        AniListSectionGrid,
        ExploreSearchGrid,
        ForYouGrid,
        GridTarget,
        ProviderSectionGrid,
        SearchSectionGrid,
        StremioCatalogGrid,
        TmdbListGrid,
        redactAddresses;
import 'package:skystream/common/browse/grid_source.dart';
import 'package:skystream/common/browse/provider_section_seeds.dart';
import 'package:skystream/common/browse/provider_section_source.dart';
import 'package:skystream/common/extensions/host_checks.dart'
    show hostChecksProvider;
import 'package:skystream/common/extensions/stremio_catalog_grid_source.dart'
    show stremioCatalogGridSourceOf;
import 'package:skystream/common/for_you/for_you_grid_source.dart'
    show forYouGridSourceOf;
import 'package:skystream/common/home/home_providers.dart';
import 'package:skystream/common/home/home_sources.dart';
import 'package:skystream/common/metadata/anilist_section_grid_source.dart'
    show aniListSectionGridSourceOf;
import 'package:skystream/common/metadata/explore_search_grid_source.dart'
    show exploreSearchGridSourceOf;
import 'package:skystream/common/metadata/tmdb_list_grid_source.dart'
    show tmdbListGridSourceOf;
import 'package:skystream/common/search/search_section_grid_source.dart'
    show searchSectionGridSourceOf;

part 'grid_sources.g.dart';

/// The source of [target]'s grid (plan 3B, Ruling 3B-9): a switch over the
/// target's kinds, each with a source of its own. A test replaces it.
///
/// - [ProviderSectionGrid] (plan 3E, Ruling 3E-16): where `target.provider`
///   stands in the Home-providers view, listened to. Its ready entry
///   ([HomeReady]) gives a [ProviderSectionGridSource] over it, which takes
///   the seed Home handed over for the target, once. While the view has no
///   value yet, or the provider's plugin is still registering
///   ([HomeWaiting]), the grid's fetch waits, its page showing its loading
///   state. A provider that can't be shown ([HomeUnavailable]), or safe start
///   ([HomeOff]), gives [UnavailableGridSource].
/// - [SearchSectionGrid] (plan 3G, Rulings 3G-11 and 3G-69): a Search
///   section's source, `searchSectionGridSourceOf`, by the section's place
///   in the searchable-providers view, listened to, as a provider section's
///   is placed: over its entry, page 0 the search's kept hits when they are
///   the target's, else the section searched alone; a wait while the view
///   has no value or its plugin registers; else [UnavailableGridSource].
/// - [TmdbListGrid] and [AniListSectionGrid] (plan 3F, Ruling 3F-4): a TMDB
///   list's source, `tmdbListGridSourceOf`, and an AniList section's,
///   `aniListSectionGridSourceOf`, each equal by its target; or
///   [UnavailableGridSource] for a list, a section or a TMDB genre that names
///   none. Neither listens to anything: each source reads its client and the
///   app's language through the container at each call, so neither case is
///   built again when the TMDB key, a client or the locale changes.
/// - [StremioCatalogGrid] (plan 3S, Task 3S-9): an add-on's catalog's source,
///   `stremioCatalogGridSourceOf`, by where its add-on stands, watched: over
///   the add-on, equal by its target and its catalog; a wait while the
///   add-on registers; [AddonGoneGridSource] once it is off or gone; else
///   [UnavailableGridSource].
/// - [ExploreSearchGrid] (plan 3S, Task 3S-11): Explore's search in one of its
///   sources, `exploreSearchGridSourceOf`: TMDB's or AniList's search, equal
///   by its target, the add-ons', or [UnavailableGridSource] for a source that
///   names none.
/// - [ForYouGrid]: the open profile's list, `forYouGridSourceOf`, which listens
///   to nothing either.
///
/// **A kind's source rebuilds only when that grid's own source goes or
/// changes** (Ruling 3B-33, M15). The grid page's controller watches this
/// provider, and a new source restarts its grid from page 0, losing the pages
/// and the place the person scrolled to (Phase 2 §4.12, rule 4). So each
/// kind's case watches only what names its own grid's source, such as the one
/// provider a section is of, and never a whole registry, whose unrelated
/// changes would restart every grid open. Riverpod tells the controller only
/// of a source that differs from the last (`==`).
///
/// A provider section's case listens to the whole view, which changes with
/// any plugin, and builds its source again, by `ref.invalidateSelf`, only
/// when its own provider's resolution changes: another entry, or the same
/// entry's registration or state. Another plugin's change builds nothing. A
/// Search section's case does the same over the searchable-providers view,
/// for the section's own place.
///
/// An auto-dispose family: a grid's source lives while its page does.
@riverpod
GridSource gridSource(Ref ref, GridTarget target) => switch (target) {
  ProviderSectionGrid() => _providerSectionSource(ref, target),
  SearchSectionGrid() => searchSectionGridSourceOf(ref, target),
  TmdbListGrid() => tmdbListGridSourceOf(ref, target),
  AniListSectionGrid() => aniListSectionGridSourceOf(ref, target),
  StremioCatalogGrid() => stremioCatalogGridSourceOf(ref, target),
  ExploreSearchGrid() => exploreSearchGridSourceOf(ref, target),
  ForYouGrid() => forYouGridSourceOf(ref),
};

/// [target]'s source, by where its provider stands in the Home-providers
/// view; built again when that changes, and only then (Ruling 3E-16).
///
/// The seed is taken as a source is built over the ready entry, so it goes
/// to the one source that can show it: a grid opened while its provider
/// registers waits, and its seed is there once the entry is ready.
///
/// Its shape is read beside it and never waited for here (plan 3I, decision
/// 24): a source that changed as the shape came would start its page again, and
/// lose the place of one that came back from the kept lists.
GridSource _providerSectionSource(Ref ref, ProviderSectionGrid target) {
  final seeds = ref.read(providerSectionSeedsProvider);
  late final HomeResolution? resolved;
  final view = ref.listen(homeProvidersProvider, (_, next) {
    if (_resolutionOf(next, target) != resolved) ref.invalidateSelf();
  });
  resolved = _resolutionOf(view.read(), target);
  return switch (resolved) {
    HomeReady(:final provider) => ProviderSectionGridSource(
      provider: provider,
      section: target.section,
      name: target.name,
      seed: seeds.take(target),
      paging: seeds.pagingOf(target),
      shape: ref.watch(providerSectionShapeProvider(target).future),
      sources: ref.read(homeSourcesProvider),
      checks: ref.read(hostChecksProvider),
    ),
    null || HomeWaiting() => _WaitingGridSource(target),
    HomeUnavailable() || HomeOff() => const UnavailableGridSource(),
  };
}

/// Where [target]'s provider stands in [view], or null while the view has no
/// value: not known yet, as before the data layer is ready.
HomeResolution? _resolutionOf(
  AsyncValue<HomeProviders> view,
  ProviderSectionGrid target,
) => view.value?.resolve(target.provider);

/// The source of a provider section's grid while its provider isn't known
/// yet (Ruling 3E-16): the view has no value, or the provider's plugin is
/// still registering. Its layout is the real source's but for the provider's
/// name, which isn't known: the target's name, else its section, as the
/// title, no subtitle, no filter and one caption line.
///
/// Its fetch never answers: the page shows its loading state until the
/// provider resolves and the grid's source is built again, which cancels the
/// page's scope and asks the new source.
///
/// It is equal by its target, so a wait built again, as when the view's
/// first value finds the plugin registering, is the same wait to the page.
final class _WaitingGridSource implements GridSource {
  const _WaitingGridSource(this.target);

  final ProviderSectionGrid target;

  @override
  String? get title => target.name ?? target.section;

  @override
  String? get subtitle => null;

  @override
  List<GridFilter> get filters => const [];

  @override
  String? get initialFilter => null;

  @override
  int get captionLines => 1;

  @override
  Future<GridBatch> fetch(GridRequest request) => Completer<GridBatch>().future;

  @override
  bool operator ==(Object other) =>
      other is _WaitingGridSource && other.target == target;

  @override
  int get hashCode => Object.hash(_WaitingGridSource, target);

  @override
  String toString() => redactAddresses('_WaitingGridSource($target)');
}
