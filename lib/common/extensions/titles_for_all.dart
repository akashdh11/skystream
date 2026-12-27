/// Which titles are for everybody, as far as they and their extensions say. TMDB is
/// asked about no others in the background (plan 4G, 4G-R1), and none of the others
/// plays by itself because another device named it.
library;

import 'package:sky_core/sky_core.dart' show TmdbTitle;
import 'package:sky_extensions/sky_extensions.dart'
    show StremioAddon, StremioManifest;
import 'package:skystream/common/extensions/adult_plugins.dart' show AdultCheck;
import 'package:skystream/common/extensions/adult_types.dart' show isAdultType;
import 'package:skystream/common/extensions/title_service.dart';

/// Whether nothing that came with [title] says that it is for adults: neither the
/// title itself nor the add-on that described it, nor the one that listed it.
bool seemsForAll(LoadedTitle title) =>
    !title.item.isAdult &&
    switch (title.origin) {
      StremioOrigin(:final addon, :final listedBy) =>
        !addonBringsAdultTitles(addon) && !addonBringsAdultTitles(listedBy),
      _ => true,
    };

/// Whether the manifest of [addon] says that it brings titles for adults: by its
/// mark, or by the types of its titles or of one of its lists.
bool addonBringsAdultTitles(StremioAddon? addon) => switch (addon?.manifest) {
  null => false,
  StremioManifest(:final behaviorHints, :final types, :final catalogs) =>
    behaviorHints.adult ||
        isAdultType(types) ||
        catalogs.any((catalog) => isAdultType(catalog.type)),
};

/// Whether nothing in the manifest of [addon] says that it brings titles for adults.
bool isAddonForAll(StremioAddon addon) => !addonBringsAdultTitles(addon);

/// Whether [title] is for everybody: [seemsForAll], and its provider, if it has one,
/// has said that it brings no titles for adults ([check]). It fails when what the
/// provider says can't be read, which counts as a no. Of a title that stands in as it
/// was saved nobody can be asked: only TMDB's are.
Future<bool> isForAll(LoadedTitle title, AdultCheck check) async =>
    seemsForAll(title) &&
    switch (title.origin) {
      ProviderOrigin(:final plugin) => await check(plugin) == false,
      SavedOrigin(:final target) => target is TmdbTitle,
      _ => true,
    };
