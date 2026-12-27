/// A history row's stamp read back to the provider that wrote it, and the one
/// label resolver of a provider's name (plan 3D, Rulings 3D-18 and 3D-39(b);
/// HOME-13, HOME-14 and HOME-22): what Continue watching's cards are
/// labelled with, and what `historyTargetOf` reopens a provider's title by.
library;

import 'package:sky_core/sky_core.dart'
    show ExtensionId, ExtensionSystem, kPlayerProviderNames;
import 'package:sky_extensions/sky_extensions.dart'
    show CloudStreamProviderId, kStremioItemSource;
import 'package:skystream/common/extensions/searchable_providers.dart'
    show SearchableProvider, SearchableProviders;
import 'package:skystream/common/extensions/title_service.dart'
    show ProviderOrigin;

/// What the player writes for an add-on that gave no name: one of
/// [kPlayerProviderNames].
const String _namelessAddon = 'Add-on';

/// Whether [stamp], a history row's `provider`, names no provider (Ruling
/// 3D-18): null, blank (empty or only spaces), or one of the player's own
/// ([kPlayerProviderNames]), exactly as the player writes them. Such a row has
/// no provider's label, and opens no provider's title.
bool isPlaceholderStamp(String? stamp) =>
    stamp == null ||
    stamp.trim().isEmpty ||
    kPlayerProviderNames.contains(stamp);

/// Whether [stamp] is a Stremio add-on's: the name of one in [view], or what
/// the player writes for one without a name.
bool isAddonStamp(String stamp, {SearchableProviders? view}) =>
    stamp == _namelessAddon ||
    view != null &&
        view.providers.any(
          (entry) =>
              entry.system == ExtensionSystem.stremio && entry.name == stamp,
        );

/// Whether [stamp] is a provider's own id and not a name: a CloudStream
/// provider's, or a SkyStream package, which has a dot and no space.
bool isProviderId(String stamp) {
  if (stamp.startsWith(CloudStreamProviderId.prefix)) return true;
  final package = stamp.split('::').first;
  return package.contains('.') && !package.contains(RegExp(r'\s'));
}

/// The origin [stamp] names, or null: a CloudStream provider id through
/// [CloudStreamProviderId.parse], or a SkyStream `<pkg>` or `<pkg>::<subId>`
/// split at its first `::`, since a package name holds no `:`.
///
/// The player's `providerOriginOf` (Ruling 3D-18), written again for
/// `lib/common/`, which may not import the player; a test holds the two
/// equal over a table of stamps. Like the player's, it reads a placeholder
/// as a package name and keeps a blank sub-provider (`pkg::`): its callers
/// refuse those ([isPlaceholderStamp]; `historyTargetOf`).
ProviderOrigin? providerOriginOfStamp(String stamp) {
  if (stamp.startsWith(CloudStreamProviderId.prefix)) {
    if (CloudStreamProviderId.parse(stamp) case (final plugin, final name)) {
      return ProviderOrigin(plugin: plugin, provider: name);
    }
    return null;
  }
  final split = stamp.indexOf('::');
  final packageName = split < 0 ? stamp : stamp.substring(0, split);
  if (packageName.isEmpty) return null;
  return ProviderOrigin(
    plugin: ExtensionId(ExtensionSystem.skystream, packageName),
    provider: split < 0 ? null : stamp.substring(split + 2),
  );
}

/// The stamp that a title of [origin] gets once it has loaded, which
/// [providerOriginOfStamp] reads back.
String stampOfProvider(ProviderOrigin origin) => switch (origin) {
  ProviderOrigin(
    plugin: ExtensionId(system: ExtensionSystem.cloudstream),
    :final provider?,
  ) =>
    CloudStreamProviderId.format(origin.plugin, provider),
  ProviderOrigin(:final provider?) => '${origin.plugin.id}::$provider',
  _ => origin.plugin.id,
};

/// The label of the provider that [stamp] names, a history row's `provider`
/// with its `source` [source], in the searchable-providers view [view]
/// (Rulings 3D-18 and 3D-39(b)), in this order:
/// - none for a stamp that names no provider ([isPlaceholderStamp]), so a
///   TMDB row's `Unknown` has none;
/// - an add-on row's (`source` [kStremioItemSource]): [stamp] as it is, the
///   add-on's name (HOME-13);
/// - else the name of the entry [providerEntryOfStamp] finds: the provider's
///   by its id, else the one SkyStream or CloudStream entry whose name is
///   [stamp] ("package name first, then the name", HOME-13), none when two
///   or more share it;
/// - else none: a removed or switched-off provider.
///
/// So a label shows only for an installed provider, by the name the view
/// gives it now, or for an add-on's own name.
String? providerLabelOf(
  String? stamp, {
  String? source,
  required SearchableProviders view,
}) {
  if (stamp == null || isPlaceholderStamp(stamp)) return null;
  if (source == kStremioItemSource) return stamp;
  return providerEntryOfStamp(stamp, view)?.name;
}

/// The entry of [view] that [stamp], the `provider` of a history row that no
/// add-on wrote, names (Ruling 3D-39(b)), in this order:
/// 1. none for a stamp that names no provider ([isPlaceholderStamp]);
/// 2. the entry of the provider [providerOriginOfStamp] reads, by its id:
///    `skystream:<stamp>`, or the CloudStream id itself;
/// 3. else the one SkyStream or CloudStream entry whose name is [stamp]: a
///    row stamped with its provider's display name, as released v2 stamped a
///    title opened from a details page's provider search, and as v2's own
///    Continue watching read a stamp back, by package name or by name. When
///    two or more such entries share the name, none: it never guesses
///    between them. An add-on's entry is never one;
/// 4. else none: a removed or switched-off provider.
///
/// The one resolver of both a row's label ([providerLabelOf]) and the
/// provider its card opens (`historyTargetOf` with a view), so the two never
/// name different providers.
SearchableProvider? providerEntryOfStamp(
  String? stamp,
  SearchableProviders view,
) {
  if (stamp == null || isPlaceholderStamp(stamp)) return null;
  if (providerOriginOfStamp(stamp) case final origin?) {
    final id = _viewIdOf(origin);
    for (final entry in view.providers) {
      if (entry.id == id) return entry;
    }
  }
  SearchableProvider? named;
  for (final entry in view.providers) {
    if (entry.name != stamp || !_namedSystems.contains(entry.system)) {
      continue;
    }
    // A second entry of the name: neither is guessed.
    if (named != null) return null;
    named = entry;
  }
  return named;
}

/// The systems whose providers a stamp can name by their display name: those
/// a history row's provider stamp names, SkyStream's and CloudStream's.
const Set<ExtensionSystem> _namedSystems = {
  ExtensionSystem.skystream,
  ExtensionSystem.cloudstream,
};

/// The searchable view's id of the provider [origin] names: a SkyStream
/// plugin's key, with `::<subId>` for a sub-provider, or a CloudStream
/// provider's id (`searchable_providers.dart`'s own form).
String _viewIdOf(ProviderOrigin origin) => switch (origin) {
  ProviderOrigin(system: ExtensionSystem.cloudstream, :final provider?) =>
    CloudStreamProviderId.format(origin.plugin, provider),
  ProviderOrigin(:final provider?) => '${origin.plugin.key}::$provider',
  _ => origin.plugin.key,
};
