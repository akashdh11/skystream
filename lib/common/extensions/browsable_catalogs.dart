/// The catalogs of the person's Stremio add-ons that can be browsed (plan 3S,
/// Task 3S-8; decisions 19 and 23): the rows of Explore's Stremio page, in
/// their order, with what the page around them says.
library;

import 'dart:convert' show utf8;

import 'package:crypto/crypto.dart' show sha256;
import 'package:flutter/foundation.dart' show immutable, listEquals;
import 'package:flutter_riverpod/flutter_riverpod.dart'
    show ProviderListenableSelect;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_core/sky_core.dart' show redactAddresses;
import 'package:sky_extensions/sky_extensions.dart'
    show StremioAddon, StremioCatalog;
import 'package:skystream/common/extensions/searchable_providers.dart';
import 'package:skystream/common/extensions/stremio_addon_place.dart';
import 'package:skystream/common/extensions/stremio_addon_ref.dart';
import 'package:skystream/l10n/generated/app_localizations.dart'
    show AppLocalizations;

part 'browsable_catalogs.g.dart';

/// One catalog a person can browse, and the add-on it is of.
///
/// Equal by all it says, so an add-on that is handed over again as it was is
/// no change. Its [toString] holds its ids alone, the catalog's with every
/// address cut to its host: an add-on's icon, and its name, can hold its
/// address, and that the person's key.
@immutable
final class BrowsableCatalog {
  BrowsableCatalog._(
    this.addonRef,
    this.addonName,
    this.addonIcon,
    this.catalog, {
    required this.shared,
  }) : id = _idOf(addonRef, catalog);

  /// What a stop, a key and a row are called: the first 16 hex characters of
  /// a hash of the ref, the type and the id. It lasts while the add-on lists
  /// the catalog, whatever else changes, and tells nothing of either.
  final String id;

  /// The add-on's ref (`stremioAddonRef`), in place of its address.
  final String addonRef;

  final String addonName;

  /// The address of the add-on's icon, or null for none.
  final String? addonIcon;

  /// The catalog as the add-on lists it.
  final StremioCatalog catalog;

  /// Whether another catalog of the list reads the same but for its add-on:
  /// [browsableCatalogTitleOf] then names the add-on too.
  final bool shared;

  static String _idOf(String addonRef, StremioCatalog catalog) {
    final StremioCatalog(:type, :id) = catalog;
    // A type may hold a slash: its length tells where it ends.
    final named = '$addonRef/${type.length}/$type/$id';
    return sha256.convert(utf8.encode(named)).toString().substring(0, 16);
  }

  @override
  bool operator ==(Object other) =>
      identical(other, this) ||
      other is BrowsableCatalog &&
          other.id == id &&
          other.addonName == addonName &&
          other.addonIcon == addonIcon &&
          other.shared == shared &&
          sameStremioCatalog(other.catalog, catalog);

  @override
  int get hashCode =>
      Object.hash(id, addonName, addonIcon, shared, catalog.name);

  @override
  String toString() =>
      'BrowsableCatalog($id, $addonRef ${redactAddresses(catalog.key)})';
}

/// The catalogs that can be browsed, as [browsableCatalogsProvider] gives
/// them.
@immutable
sealed class BrowsableCatalogs {
  const BrowsableCatalogs();
}

/// An add-on is still registering, and none is there yet that has a catalog.
/// That isn't "no add-ons".
final class BrowsableCatalogsWaiting extends BrowsableCatalogs {
  const BrowsableCatalogsWaiting();

  @override
  String toString() => 'BrowsableCatalogsWaiting()';
}

/// This launch leaves extensions out (safe start), or Stremio's runtime can't
/// be built.
final class BrowsableCatalogsOff extends BrowsableCatalogs {
  const BrowsableCatalogsOff();

  @override
  String toString() => 'BrowsableCatalogsOff()';
}

/// The [catalogs], and what is known of the add-ons that are switched on.
final class BrowsableCatalogsListed extends BrowsableCatalogs {
  const BrowsableCatalogsListed({
    required this.catalogs,
    required this.addonCount,
    required this.hasAddons,
    required this.servesStreams,
    required this.searches,
  });

  /// In the add-ons' order, then each one's own.
  final List<BrowsableCatalog> catalogs;

  /// How many add-ons [catalogs] are of.
  final int addonCount;

  /// Whether any add-on is switched on, one with nothing to browse too.
  final bool hasAddons;

  /// Whether any add-on that is switched on serves streams.
  final bool servesStreams;

  /// Whether a search has any add-on to ask, by the runtime's own rule
  /// (`StremioRuntime.searchCatalogs`).
  final bool searches;

  @override
  bool operator ==(Object other) =>
      identical(other, this) ||
      other is BrowsableCatalogsListed &&
          other.addonCount == addonCount &&
          other.hasAddons == hasAddons &&
          other.servesStreams == servesStreams &&
          other.searches == searches &&
          listEquals(other.catalogs, catalogs);

  @override
  int get hashCode => Object.hash(
    addonCount,
    hasAddons,
    servesStreams,
    searches,
    Object.hashAll(catalogs),
  );

  @override
  String toString() =>
      'BrowsableCatalogsListed(${catalogs.length} of $addonCount add-ons'
      '${hasAddons ? '' : ', none on'}'
      '${servesStreams ? ', streams' : ''}'
      '${searches ? ', search' : ''})';
}

/// The catalogs of [addon] a person can browse, in its order: those that need
/// neither a search nor another extra, of an add-on with the `catalog`
/// resource. One it lists twice is there twice.
Iterable<StremioCatalog> _browsableOf(StremioAddon addon) {
  final manifest = addon.manifest;
  if (manifest == null || !manifest.hasResource('catalog')) return const [];
  return manifest.catalogs.where((catalog) => catalog.isBrowsable);
}

/// The catalog a person browses as [type] and [id] of [addon], the first of
/// that name as its row is, or null when it has none.
StremioCatalog? browsableCatalogOf(StremioAddon addon, String type, String id) {
  for (final catalog in _browsableOf(addon)) {
    if (catalog.type == type && catalog.id == id) return catalog;
  }
  return null;
}

/// The catalogs of [addons], the add-ons that are switched on, that can be
/// browsed ([_browsableOf]); [searches] is told by who knows the runtime. One
/// its add-on lists twice counts once, as it stands first.
BrowsableCatalogsListed browsableCatalogsOf(
  List<StremioAddon> addons, {
  bool searches = false,
}) {
  final found = <(StremioAddon, String, StremioCatalog)>[];
  final titles = <(String, String?), int>{};
  final refs = <String>{};
  for (final addon in addons) {
    final ref = stremioAddonRef(addon.id);
    final seen = <(String, String)>{};
    for (final catalog in _browsableOf(addon)) {
      if (!seen.add((catalog.type, catalog.id))) continue;
      found.add((addon, ref, catalog));
      refs.add(ref);
      titles.update(_wordsOf(catalog), (of) => of + 1, ifAbsent: () => 1);
    }
  }
  return BrowsableCatalogsListed(
    catalogs: List.unmodifiable([
      for (final (addon, ref, catalog) in found)
        BrowsableCatalog._(
          ref,
          addon.name.trim(),
          stremioAddonIconOf(addon),
          catalog,
          shared: titles[_wordsOf(catalog)]! > 1,
        ),
    ]),
    addonCount: refs.length,
    hasAddons: addons.isNotEmpty,
    servesStreams: addons.any(
      (addon) => addon.manifest?.hasResource('stream') ?? false,
    ),
    searches: searches,
  );
}

/// The address of [addon]'s icon, or null when it is missing or blank.
String? stremioAddonIconOf(StremioAddon addon) {
  final logo = addon.manifest?.logo?.trim();
  return logo == null || logo.isEmpty ? null : logo;
}

/// What [catalog]'s title is made of: its name, or its id when it has none,
/// and its type when a word stands for that.
(String, String?) _wordsOf(StremioCatalog catalog) {
  final name = catalog.name.trim();
  final type = catalog.type;
  return (
    name.isEmpty ? catalog.id : name,
    type == 'movie' || type == 'series' ? type : null,
  );
}

/// [catalog]'s title: "Popular · Movies", "Popular · Series", else its bare
/// name.
String stremioCatalogTitleOf(StremioCatalog catalog, AppLocalizations l10n) =>
    switch (_wordsOf(catalog)) {
      (final name, 'movie') => '$name · ${l10n.movies}',
      (final name, 'series') => '$name · ${l10n.series}',
      (final name, _) => name,
    };

/// [entry]'s title as a row's: [stremioCatalogTitleOf], with its add-on's
/// name after it when another row's would read the same.
String browsableCatalogTitleOf(BrowsableCatalog entry, AppLocalizations l10n) {
  final title = stremioCatalogTitleOf(entry.catalog, l10n);
  return entry.shared ? '$title · ${entry.addonName}' : title;
}

/// The catalogs a person can browse now, as add-ons come, go, move and are
/// switched on and off. It gives a new value only when what it says has
/// changed.
///
/// It waits only while there is nothing to show: an add-on that registers
/// beside others adds its catalogs once it is there.
@Riverpod(keepAlive: true)
BrowsableCatalogs browsableCatalogs(Ref ref) {
  final runtime = watchStremioRegistry(ref);
  if (runtime == null) return const BrowsableCatalogsOff();
  final registering = ref.watch(
    searchableProvidersProvider.select(
      (view) => view.isLoading || (view.value?.stremioPending ?? false),
    ),
  );
  final listed = browsableCatalogsOf(
    runtime.enabledAddons,
    searches: runtime.searchCatalogs.isNotEmpty,
  );
  return listed.catalogs.isEmpty && registering
      ? const BrowsableCatalogsWaiting()
      : listed;
}
