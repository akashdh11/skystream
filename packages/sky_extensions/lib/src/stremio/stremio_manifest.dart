/// A Stremio add-on's manifest, read tolerantly, and the add-on directory.
///
/// `resources` may be plain strings or objects, and an object resource
/// inherits the manifest-level `types` and `idPrefixes` when it leaves them
/// out. A wrongly typed field reads as absent and a number where text is
/// expected is its text (Ruling 2G-4), so `"version": 1` still installs.
library;

import 'stremio_json.dart';

/// Reads a decoded answer into [T], or answers null for an answer it does not
/// take (that is "absent"). It never throws.
///
/// The fetcher runs a parser in `Isolate.run` for a large answer, so a parser
/// is a top-level function, or a closure that captures only plain values.
typedef StremioParser<T> = T? Function(Object? json);

/// The most a manifest's body may hold, in bytes. The fetcher sends it as the
/// call's `maxBytes`; nothing here reads it.
const int kStremioManifestMaxBytes = 1024 * 1024;

/// The most entries the add-on directory's parse keeps. The rest are dropped,
/// silently: a parser runs where no log reaches.
const int kStremioMaxDirectoryEntries = 2000;

/// One extra argument a catalog takes (`search`, `skip`, `genre`).
final class StremioCatalogExtra {
  const StremioCatalogExtra({
    required this.name,
    this.isRequired = false,
    this.options = const [],
    this.optionsLimit,
  });

  final String name;
  final bool isRequired;
  final List<String> options;
  final int? optionsLimit;

  static StremioCatalogExtra fromJson(Map<String, Object?> json) =>
      StremioCatalogExtra(
        name: asString(json['name']) ?? '',
        isRequired: asBool(json['isRequired']) ?? false,
        options: asStringList(json['options']),
        optionsLimit: asInt(json['optionsLimit']),
      );
}

/// One catalog an add-on lists.
final class StremioCatalog {
  const StremioCatalog({
    required this.type,
    required this.id,
    required this.name,
    this.extras = const [],
  });

  final String type;
  final String id;
  final String name;
  final List<StremioCatalogExtra> extras;

  /// Reads a catalog. Its extras come from `extra`, and from the legacy
  /// `extraSupported` and `extraRequired` name lists for those not already
  /// there. A blank name becomes the id.
  static StremioCatalog fromJson(Map<String, Object?> json) {
    final extras = <StremioCatalogExtra>[];
    final raw = asList(json['extra']);
    if (raw != null) {
      for (final entry in raw) {
        final map = asMap(entry);
        if (map == null) continue;
        final parsed = StremioCatalogExtra.fromJson(map);
        if (parsed.name.isNotEmpty) extras.add(parsed);
      }
    }
    final supported = asStringList(json['extraSupported']);
    final required = asStringList(json['extraRequired']).toSet();
    // A set: a stranger's list can have tens of thousands of names.
    final there = {for (final extra in extras) extra.name};
    for (final name in {...supported, ...required}) {
      if (!there.add(name)) continue;
      extras.add(
        StremioCatalogExtra(name: name, isRequired: required.contains(name)),
      );
    }

    final id = asString(json['id']) ?? '';
    final name = asString(json['name']) ?? '';
    return StremioCatalog(
      type: asString(json['type']) ?? '',
      id: id,
      name: name.isEmpty ? id : name,
      extras: extras,
    );
  }

  bool get supportsSearch => extras.any((e) => e.name == 'search');

  /// A catalog that only answers with `search=` is not a browsable row.
  bool get requiresSearch =>
      extras.any((e) => e.name == 'search' && e.isRequired);

  bool get requiresOtherExtra =>
      extras.any((e) => e.isRequired && e.name != 'search' && e.name != 'skip');

  /// Whether a person can go through it: it needs neither a search nor another
  /// extra.
  bool get isBrowsable => !requiresSearch && !requiresOtherExtra;

  bool get supportsSkip => extras.any((e) => e.name == 'skip');

  /// The options of the `genre` extra, for the filter chips.
  List<String> get genres {
    for (final extra in extras) {
      if (extra.name == 'genre') return extra.options;
    }
    return const [];
  }

  /// `type/id`.
  String get key => '$type/$id';
}

/// One resource an add-on serves, with the types and id prefixes it takes.
final class StremioResource {
  const StremioResource({
    required this.name,
    this.types = const [],
    this.idPrefixes = const [],
  });

  final String name;
  final List<String> types;
  final List<String> idPrefixes;

  /// A resource from a string or an object, taking the defaults for any list
  /// it leaves empty. Anything else is nameless.
  static StremioResource fromJson(
    Object? raw, {
    required List<String> defaultTypes,
    required List<String> defaultPrefixes,
  }) {
    if (raw is String) {
      return StremioResource(
        name: raw,
        types: defaultTypes,
        idPrefixes: defaultPrefixes,
      );
    }
    final map = asMap(raw);
    if (map == null) return const StremioResource(name: '');
    final types = asStringList(map['types']);
    final prefixes = asStringList(map['idPrefixes']);
    return StremioResource(
      name: asString(map['name']) ?? '',
      types: types.isEmpty ? defaultTypes : types,
      idPrefixes: prefixes.isEmpty ? defaultPrefixes : prefixes,
    );
  }
}

/// The manifest's `behaviorHints` that matter here.
final class StremioBehaviorHints {
  const StremioBehaviorHints({
    this.configurable = false,
    this.configurationRequired = false,
    this.adult = false,
    this.p2p = false,
  });

  final bool configurable;
  final bool configurationRequired;
  final bool adult;
  final bool p2p;

  static StremioBehaviorHints fromJson(Map<String, Object?> json) =>
      StremioBehaviorHints(
        configurable: asBool(json['configurable']) ?? false,
        configurationRequired: asBool(json['configurationRequired']) ?? false,
        adult: asBool(json['adult']) ?? false,
        p2p: asBool(json['p2p']) ?? false,
      );
}

/// What an add-on gives to a person who has it.
enum StremioOffer { catalogs, details, links, subtitles }

/// An add-on's manifest.
final class StremioManifest {
  const StremioManifest({
    this.id = '',
    this.name = 'Add-on',
    this.version = '0.0.0',
    this.description = '',
    this.logo,
    this.types = const [],
    this.idPrefixes = const [],
    this.resources = const [],
    this.catalogs = const [],
    this.behaviorHints = const StremioBehaviorHints(),
  });

  final String id;
  final String name;
  final String version;
  final String description;
  final String? logo;
  final List<String> types;
  final List<String> idPrefixes;
  final List<StremioResource> resources;
  final List<StremioCatalog> catalogs;
  final StremioBehaviorHints behaviorHints;

  /// Reads a manifest, the one the add-on served and v2's re-encoding of it
  /// alike. Null for [json] that is not a map, or that has neither an id nor
  /// a resource.
  static StremioManifest? parse(Object? json) {
    final map = asMap(json);
    if (map == null) return null;

    final types = asStringList(map['types']);
    final prefixes = asStringList(map['idPrefixes']);

    final resources = <StremioResource>[];
    for (final entry in asList(map['resources']) ?? const <Object?>[]) {
      final parsed = StremioResource.fromJson(
        entry,
        defaultTypes: types,
        defaultPrefixes: prefixes,
      );
      if (parsed.name.isNotEmpty) resources.add(parsed);
    }

    final catalogs = <StremioCatalog>[];
    for (final entry in asList(map['catalogs']) ?? const <Object?>[]) {
      final raw = asMap(entry);
      if (raw == null) continue;
      final catalog = StremioCatalog.fromJson(raw);
      if (catalog.type.isNotEmpty && catalog.id.isNotEmpty) {
        catalogs.add(catalog);
      }
    }

    final hints = asMap(map['behaviorHints']);
    final manifest = StremioManifest(
      id: asString(map['id']) ?? '',
      name: asString(map['name']) ?? 'Add-on',
      version: asString(map['version']) ?? '0.0.0',
      description: asString(map['description']) ?? '',
      logo: asString(map['logo']),
      types: types,
      idPrefixes: prefixes,
      resources: resources,
      catalogs: catalogs,
      behaviorHints: hints == null
          ? const StremioBehaviorHints()
          : StremioBehaviorHints.fromJson(hints),
    );
    if (manifest.id.isEmpty && manifest.resources.isEmpty) return null;
    return manifest;
  }

  bool hasResource(String name) => resources.any((r) => r.name == name);

  /// What it gives, as a page tells it, in the order of [StremioOffer].
  Set<StremioOffer> get offers => {
    if (catalogs.isNotEmpty && hasResource('catalog')) StremioOffer.catalogs,
    if (hasResource('meta')) StremioOffer.details,
    if (hasResource('stream')) StremioOffer.links,
    if (hasResource('subtitles')) StremioOffer.subtitles,
  };

  /// Whether it gives catalogs to go through, and neither links nor subtitles,
  /// which are met where a title is played.
  bool get onlyBrowses =>
      hasResource('catalog') &&
      catalogs.any((catalog) => catalog.isBrowsable) &&
      !hasResource('stream') &&
      !hasResource('subtitles');

  StremioResource? resource(String name) {
    for (final r in resources) {
      if (r.name == name) return r;
    }
    return null;
  }

  /// The types an add-on may call a show, a film or a catch-all, [type] first.
  ///
  /// Add-ons are inconsistent about whether a show is `series`, `tv` or
  /// `show`. `other` is a Stremio-legal catch-all that multi-provider scrapers
  /// use: it stays first so the add-on's own type is asked before any
  /// movie/series fallback.
  static List<String> typeAliases(String type) {
    final normalized = type.toLowerCase();
    if (normalized == 'series' || normalized == 'tv' || normalized == 'show') {
      return const ['series', 'tv', 'show'];
    }
    if (normalized == 'movie' || normalized == 'film') {
      return const ['movie', 'film'];
    }
    if (normalized == 'other') return const ['other', 'movie', 'series'];
    return [normalized];
  }

  /// The types this add-on will be asked for, given a requested type.
  ///
  /// The resource's own `types` narrow first, the manifest's `types` are the
  /// fallback, and an add-on that declares nothing at all is asked with the
  /// requested type anyway: under-declared manifests are common, and one
  /// wasted request beats an empty screen.
  List<String> requestTypesFor(String resource, String type) {
    final aliases = typeAliases(type);

    List<String> matching(Iterable<String> declared) {
      final set = declared.map((t) => t.toLowerCase()).toSet()
        ..removeWhere((t) => t.isEmpty);
      if (set.isEmpty) return const [];
      return aliases.where(set.contains).toList();
    }

    final resourceTypes = this.resource(resource)?.types ?? const <String>[];
    final fromResource = matching(resourceTypes);
    if (fromResource.isNotEmpty) return fromResource;

    final fromManifest = matching(types);
    if (fromManifest.isNotEmpty) return fromManifest;

    if (resourceTypes.isEmpty && types.isEmpty) return [aliases.first];
    return const [];
  }

  /// The `idPrefixes` gate: an id passes when it starts with a prefix, or with
  /// a prefix and a colon. No prefixes at all passes every id.
  bool supportsId(String resource, String id) {
    final prefixes = <String>{
      ...idPrefixes,
      ...?this.resource(resource)?.idPrefixes,
    }..removeWhere((p) => p.trim().isEmpty);
    if (prefixes.isEmpty) return true;

    final lower = id.toLowerCase();
    return prefixes.any((prefix) {
      final p = prefix.toLowerCase();
      return lower.startsWith(p) ||
          (!p.endsWith(':') && lower.startsWith('$p:'));
    });
  }
}

/// [StremioManifest.parse], as a parser for the fetcher.
StremioManifest? parseStremioManifest(Object? json) =>
    StremioManifest.parse(json);
