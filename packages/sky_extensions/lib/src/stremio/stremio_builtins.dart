/// The two add-ons the app asks without anyone installing them (plan 2G-5,
/// Ruling 2G-8): Cinemeta, for meta and the search fallback, and OpenSubtitles
/// v3, for subtitles. They are the one exception to the no-third-party rule
/// (spec §3), and are called live (spec §11).
///
/// Their manifests are v2's hard-coded ones (`builtin_addons.dart:14-54`,
/// `addon_subtitle_service.dart:31-42`; facts-v2 §4): code, never fetched,
/// never a row, never registered. Each is parsed once, on first use.
library;

import 'package:sky_data/sky_data.dart' show ExtensionIds;

import 'stremio_addon.dart';
import 'stremio_manifest.dart';

/// The built-in add-ons, switched on and never stored.
abstract final class StremioBuiltIns {
  /// Cinemeta's manifest address.
  static const String cinemetaUrl =
      'https://v3-cinemeta.strem.io/manifest.json';

  /// OpenSubtitles v3's manifest address.
  static const String openSubtitlesUrl =
      'https://opensubtitles-v3.strem.io/manifest.json';

  /// Cinemeta: meta for films and shows by `tt` id, and two searchable
  /// catalogs, `movie/top` and `series/top`. It serves no streams.
  static final StremioAddon cinemeta = _builtIn(cinemetaUrl, const {
    'id': 'com.linvo.cinemeta',
    'name': 'Cinemeta',
    'version': '3.0.14',
    'description': 'Official movie & series metadata',
    'types': ['movie', 'series'],
    'idPrefixes': ['tt'],
    'resources': [
      {
        'name': 'catalog',
        'types': ['movie', 'series'],
      },
      {
        'name': 'meta',
        'types': ['movie', 'series'],
      },
    ],
    'catalogs': [
      {
        'type': 'movie',
        'id': 'top',
        'name': 'Popular movies',
        'extra': [
          {'name': 'genre'},
          {'name': 'search'},
          {'name': 'skip'},
        ],
      },
      {
        'type': 'series',
        'id': 'top',
        'name': 'Popular series',
        'extra': [
          {'name': 'genre'},
          {'name': 'search'},
          {'name': 'skip'},
        ],
      },
    ],
  });

  /// OpenSubtitles' own keyless add-on, named as it names itself: subtitles
  /// for films and shows by `tt` id.
  static final StremioAddon openSubtitles = _builtIn(openSubtitlesUrl, const {
    'id': 'org.stremio.opensubtitlesv3',
    'name': 'OpenSubtitles v3',
    'version': '1.0.0',
    'types': ['movie', 'series'],
    'idPrefixes': ['tt'],
    'resources': ['subtitles'],
  });

  /// The built-in [addon] is, or null when it is neither: by its address, or
  /// by its manifest's id, since a copy served from another address is the
  /// same add-on (6G-R7).
  static StremioAddon? of(StremioAddon addon) {
    for (final builtIn in [cinemeta, openSubtitles]) {
      if (addon.manifestUrl == builtIn.manifestUrl ||
          addon.manifest?.id == builtIn.manifest!.id) {
        return builtIn;
      }
    }
    return null;
  }

  /// The built-in at [manifestUrl], serving [manifest].
  static StremioAddon _builtIn(
    String manifestUrl,
    Map<String, Object?> manifest,
  ) => StremioAddon(
    id: ExtensionIds.stremio(manifestUrl),
    manifestUrl: manifestUrl,
    manifest: StremioManifest.parse(manifest),
    builtIn: true,
  );
}
