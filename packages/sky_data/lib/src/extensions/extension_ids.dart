import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:sky_core/sky_core.dart' show ExtensionId, ExtensionSystem;

/// Maps each extension system's v2 identity onto an [ExtensionId], so the
/// import and the runtime name an extension as v2 did (Ruling 2C-4).
///
/// The slugs and normalisers repeat v2's byte for byte, fixed: change them
/// only on purpose, since an extension's id must not change. Nothing compares
/// them with v2's any more.
///
/// **The slugs hash the address as given.** v2 hashed the repository or
/// manifest address it had stored, untrimmed and not normalised, so a caller
/// passes that stored string: [cloudStream], [nuvio], [cloudStreamSlug] and
/// [nuvioSlug] normalise nothing, and an address normalised first gives
/// another slug, and so another id. Only [stremio] normalises, as v2's add-on
/// id did.
abstract final class ExtensionIds {
  /// A SkyStream extension: its package name.
  static ExtensionId skyStream(String packageName) =>
      ExtensionId(ExtensionSystem.skystream, packageName);

  /// A CloudStream plugin: `<repository slug>/<internalName>`, since internal
  /// names are unique only within one repository.
  static ExtensionId cloudStream(String repositoryUrl, String internalName) =>
      ExtensionId(
        ExtensionSystem.cloudstream,
        '${cloudStreamSlug(repositoryUrl)}/$internalName',
      );

  /// The longest id a Nuvio scraper can have: a file's name takes no more, and
  /// its code's holds the id.
  static const int longestNuvioScraperId = 255;

  /// A Nuvio scraper: `<manifest slug>/<scraperId>`, since scraper ids are
  /// unique only within a manifest.
  static ExtensionId nuvio(String manifestUrl, String scraperId) => ExtensionId(
    ExtensionSystem.nuvio,
    '${nuvioSlug(manifestUrl)}/$scraperId',
  );

  /// The two parts of a Nuvio scraper's id, as [nuvio] joins them: its
  /// manifest's slug, before the first `/`, and its scraper id, after it,
  /// which may hold a `/` of its own. An id with no `/`, which [nuvio] never
  /// makes, is its own slug and its own scraper id.
  static ({String slug, String scraperId}) nuvioParts(ExtensionId scraper) {
    final id = scraper.id;
    final slash = id.indexOf('/');
    if (slash < 0) return (slug: id, scraperId: id);
    return (slug: id.substring(0, slash), scraperId: id.substring(slash + 1));
  }

  /// A Stremio add-on: its normalised manifest address.
  static ExtensionId stremio(String manifestUrl) => ExtensionId(
    ExtensionSystem.stremio,
    normalizeStremioAddress(manifestUrl),
  );

  /// The first 10 hex characters of sha1 of [repositoryUrl]'s UTF-8 bytes.
  static String cloudStreamSlug(String repositoryUrl) =>
      _slug(repositoryUrl, 10);

  /// The first 12 hex characters of sha1 of [manifestUrl]'s UTF-8 bytes.
  static String nuvioSlug(String manifestUrl) => _slug(manifestUrl, 12);

  static String _slug(String url, int length) =>
      sha1.convert(utf8.encode(url)).toString().substring(0, length);

  /// v2's Stremio normaliser: trims; `stremio://` and bare hosts become
  /// `https://`; drops a fragment and trailing slashes; appends
  /// `/manifest.json` when the path does not end with it; keeps the query.
  static String normalizeStremioAddress(String address) {
    var trimmed = address.trim();
    if (trimmed.isEmpty) return trimmed;

    if (trimmed.startsWith('stremio://')) {
      trimmed = 'https://${trimmed.substring('stremio://'.length)}';
    } else if (!trimmed.startsWith('http://') &&
        !trimmed.startsWith('https://')) {
      trimmed = 'https://$trimmed';
    }

    final withoutFragment = trimmed.split('#').first;
    final queryIndex = withoutFragment.indexOf('?');
    var path = queryIndex >= 0
        ? withoutFragment.substring(0, queryIndex)
        : withoutFragment;
    final query = queryIndex >= 0
        ? withoutFragment.substring(queryIndex + 1)
        : '';

    while (path.endsWith('/')) {
      path = path.substring(0, path.length - 1);
    }
    if (!path.endsWith('/manifest.json')) {
      path = '$path/manifest.json';
    }
    return query.isEmpty ? path : '$path?$query';
  }

  /// v2's Nuvio normaliser: trims; `nuvio://` and bare hosts become
  /// `https://`; drops a fragment; leaves an address whose path ends in
  /// `.json` (any case) alone, else appends `/manifest.json` after one
  /// trailing slash is removed; keeps the query.
  static String normalizeNuvioAddress(String address) {
    var url = address.trim();
    if (url.isEmpty) return url;
    if (url.startsWith('nuvio://')) {
      url = 'https://${url.substring('nuvio://'.length)}';
    } else if (!url.startsWith('http://') && !url.startsWith('https://')) {
      url = 'https://$url';
    }
    url = url.split('#').first;
    if (!url.split('?').first.toLowerCase().endsWith('.json')) {
      final base = url.split('?').first;
      final query = url.contains('?') ? url.substring(url.indexOf('?')) : '';
      final trimmed = base.endsWith('/')
          ? base.substring(0, base.length - 1)
          : base;
      url = '$trimmed/manifest.json$query';
    }
    return url;
  }
}
