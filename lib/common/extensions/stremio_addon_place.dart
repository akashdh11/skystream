/// The way back from a ref to the Stremio add-on it names (plan 3S, Task
/// 3S-8), for a page that holds the ref alone; and how a provider follows the
/// add-ons the runtime has.
library;

import 'package:flutter/foundation.dart' show immutable, listEquals;
import 'package:flutter_riverpod/flutter_riverpod.dart'
    show ProviderListenableSelect;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_extensions/sky_extensions.dart'
    show
        StremioAddon,
        StremioBehaviorHints,
        StremioCatalog,
        StremioCatalogExtra,
        StremioManifest,
        StremioResource,
        StremioRuntime;
import 'package:skystream/common/diagnostics/diagnostics_providers.dart'
    show safeStartDecisionProvider;
import 'package:skystream/common/extensions/searchable_providers.dart';
import 'package:skystream/common/extensions/stremio_addon_ref.dart';
import 'package:skystream/common/extensions/stremio_providers.dart'
    show stremioRuntimeProvider;

part 'stremio_addon_place.g.dart';

/// Where the add-on a ref names stands.
@immutable
sealed class StremioAddonPlace {
  const StremioAddonPlace();
}

/// Its row is there and switched on, and start-up has yet to hand it over; or
/// the rows aren't read yet.
final class StremioAddonRegistering extends StremioAddonPlace {
  const StremioAddonRegistering();

  @override
  String toString() => 'StremioAddonRegistering()';
}

/// It is registered and on: [addon] can be asked.
///
/// Equal by the add-on's address and all its manifest says, so an add-on that
/// is handed over again as it was is no change.
final class StremioAddonListed extends StremioAddonPlace {
  const StremioAddonListed(this.addon);

  final StremioAddon addon;

  @override
  bool operator ==(Object other) =>
      identical(other, this) ||
      other is StremioAddonListed &&
          other.addon.id == addon.id &&
          _sameManifest(other.addon.manifest, addon.manifest);

  @override
  int get hashCode =>
      Object.hash(addon.id, addon.manifest?.name, addon.manifest?.version);

  @override
  String toString() => 'StremioAddonListed(${addon.id.label})';
}

/// It is removed or switched off, or this launch has no Stremio at all.
final class StremioAddonGone extends StremioAddonPlace {
  const StremioAddonGone();

  @override
  String toString() => 'StremioAddonGone()';
}

/// Where the add-on [addonRef] names ([stremioAddonRef]) stands, as it
/// changes.
@riverpod
StremioAddonPlace stremioAddonPlace(Ref ref, String addonRef) {
  final runtime = watchStremioRegistry(ref);
  if (runtime == null) return const StremioAddonGone();
  final registering = ref.watch(
    searchableProvidersProvider.select(
      (view) =>
          view.isLoading ||
          (view.value?.providers ?? const []).any(
            (entry) =>
                entry.state == SearchableState.pending &&
                entry.id == 'stremio:$addonRef',
          ),
    ),
  );
  final addon = stremioAddonByRef(runtime.enabledAddons, addonRef);
  if (addon != null) return StremioAddonListed(addon);
  return registering
      ? const StremioAddonRegistering()
      : const StremioAddonGone();
}

/// The add-on of [addons] that [addonRef] names, or null.
StremioAddon? stremioAddonByRef(List<StremioAddon> addons, String addonRef) {
  for (final addon in addons) {
    if (stremioAddonRef(addon.id) == addonRef) return addon;
  }
  return null;
}

/// Stremio's runtime, watched by the provider of [ref], which is made again
/// each time start-up hands the runtime its add-ons; or null when there is
/// none to ask: on a launch that leaves extensions out, which builds none for
/// this, and when it can't be built.
StremioRuntime? watchStremioRegistry(Ref ref) {
  if (ref.read(safeStartDecisionProvider).skipExtensions) return null;
  final StremioRuntime runtime;
  try {
    runtime = ref.watch(stremioRuntimeProvider);
  } on Object {
    // Watched all the same: a runtime that is built later is found then.
    return null;
  }
  final changes = runtime.registryChanged.listen((_) => ref.invalidateSelf());
  ref.onDispose(changes.cancel);
  return runtime;
}

/// Whether [a] and [b] say the same.
bool _sameManifest(StremioManifest? a, StremioManifest? b) {
  if (identical(a, b)) return true;
  if (a == null || b == null) return false;
  return a.id == b.id &&
      a.name == b.name &&
      a.version == b.version &&
      a.description == b.description &&
      a.logo == b.logo &&
      listEquals(a.types, b.types) &&
      listEquals(a.idPrefixes, b.idPrefixes) &&
      _sameEach(a.resources, b.resources, _sameResource) &&
      _sameEach(a.catalogs, b.catalogs, sameStremioCatalog) &&
      _sameHints(a.behaviorHints, b.behaviorHints);
}

bool _sameResource(StremioResource a, StremioResource b) =>
    a.name == b.name &&
    listEquals(a.types, b.types) &&
    listEquals(a.idPrefixes, b.idPrefixes);

/// Whether [a] and [b] are one catalog that says the same.
bool sameStremioCatalog(StremioCatalog a, StremioCatalog b) =>
    identical(a, b) ||
    a.type == b.type &&
        a.id == b.id &&
        a.name == b.name &&
        _sameEach(a.extras, b.extras, _sameExtra);

bool _sameExtra(StremioCatalogExtra a, StremioCatalogExtra b) =>
    a.name == b.name &&
    a.isRequired == b.isRequired &&
    a.optionsLimit == b.optionsLimit &&
    listEquals(a.options, b.options);

bool _sameHints(StremioBehaviorHints a, StremioBehaviorHints b) =>
    a.configurable == b.configurable &&
    a.configurationRequired == b.configurationRequired &&
    a.adult == b.adult &&
    a.p2p == b.p2p;

bool _sameEach<T>(List<T> a, List<T> b, bool Function(T a, T b) same) {
  if (a.length != b.length) return false;
  for (var at = 0; at < a.length; at++) {
    if (!same(a[at], b[at])) return false;
  }
  return true;
}
