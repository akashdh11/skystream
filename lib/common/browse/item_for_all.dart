import 'package:flutter_riverpod/misc.dart' show ProviderListenable;
import 'package:sky_core/sky_core.dart'
    show AniListTitle, MultimediaItem, ProviderTitle, StremioTitle, TmdbTitle;
import 'package:sky_extensions/sky_extensions.dart'
    show StremioAddon, StremioBuiltIns;
import 'package:skystream/common/browse/saved_title_target.dart';
import 'package:skystream/common/extensions/adult_plugins.dart'
    show AdultCheck, adultCheckProvider;
import 'package:skystream/common/extensions/searchable_providers.dart'
    show SearchableProviders, searchableProvidersProvider;
import 'package:skystream/common/extensions/stremio_addon_place.dart'
    show stremioAddonByRef;
import 'package:skystream/common/extensions/stremio_providers.dart'
    show stremioRuntimeProvider;
import 'package:skystream/common/extensions/titles_for_all.dart'
    show addonBringsAdultTitles;

/// Whether [item], which has been played, is for everybody, by what opens it
/// ([savedTitleTarget]) and what its extension says of itself: `isForAll` for a title
/// whose page isn't there any more.
///
/// A provider has to have said that it brings no titles for adults ([check]), and an
/// add-on has to be one of [addons]. [item] names the one that described it and not the
/// one that listed it, so none of [addons] may say that it brings such titles. Whatever
/// nobody can tell is a no. It fails when what the provider says can't be read, which counts as a
/// no too.
Future<bool> isItemForAll(
  MultimediaItem item, {
  required SearchableProviders? view,
  required AdultCheck check,
  required List<StremioAddon> Function() addons,
}) async {
  if (item.isAdult) return false;
  return switch (savedTitleTarget(SavedTitle.ofItem(item), view: view)) {
    null => false,
    TmdbTitle() || AniListTitle() => true,
    ProviderTitle(:final plugin) => await check(plugin) == false,
    StremioTitle(:final addonRef?) => _isOfCleanAddons(addons(), addonRef),
    // Any add-on may have had it.
    StremioTitle() => false,
  };
}

/// [isItemForAll] by what is installed now. It reads all it needs before it waits, so
/// whoever's [read] it is may be gone by the answer.
Future<bool> isPlayedForAll(
  T Function<T>(ProviderListenable<T> provider) read,
  MultimediaItem item,
) => isItemForAll(
  item,
  view: read(searchableProvidersProvider).value,
  check: read(adultCheckProvider),
  addons: () => [
    ...read(stremioRuntimeProvider).addons,
    StremioBuiltIns.cinemeta,
  ],
);

/// Whether one of [addons] is [ref]'s, and none of them brings titles for adults.
bool _isOfCleanAddons(List<StremioAddon> addons, String ref) =>
    stremioAddonByRef(addons, ref) != null &&
    !addons.any(addonBringsAdultTitles);
