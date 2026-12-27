/// What Stremio's directory of community add-ons comes to (6G-R13).
library;

import '../catalog/catalog_fault.dart';
import '../shelf/extension_shelf.dart' show ShelfItem;
import '../shelf/stremio_shelf_list.dart' show stremioShelfItemOf;
import 'stremio_addon.dart';
import 'stremio_address.dart';
import 'stremio_json.dart';
import 'stremio_manifest.dart';

/// One of four ends of `StremioRuntime.communityAddons`.
sealed class StremioDirectory {
  const StremioDirectory();
}

/// It lists [addons], one or more, in its own order.
final class StremioDirectoryList extends StremioDirectory {
  const StremioDirectoryList(this.addons);

  final List<StremioCommunityAddon> addons;

  /// Those that are none of [installed] ([among]).
  List<StremioCommunityAddon> without(Iterable<StremioAddon> installed) {
    final there = among(installed);
    return [
      for (final addon in addons)
        if (!there.containsKey(addon)) addon,
    ];
  }

  /// Which of [installed] each of them is, for those that are there: by the
  /// manifest's id, since a person's setup of an add-on has another address than
  /// the directory's; and by the address, since the manifest of an installed one
  /// may not be known, or say another id by now.
  Map<StremioCommunityAddon, StremioAddon> among(
    Iterable<StremioAddon> installed,
  ) {
    final byId = <String, StremioAddon>{};
    final byAddress = <String, StremioAddon>{};
    for (final one in installed) {
      byAddress[one.manifestUrl] ??= one;
      final id = one.manifest?.id ?? '';
      if (id.isNotEmpty) byId[id] ??= one;
    }
    return {
      for (final addon in addons)
        // An entry's id is its address, normalised as it was parsed.
        addon: ?(byId[addon.manifest.id] ?? byAddress[addon.item.id.id]),
    };
  }
}

/// It answered, and lists nothing the app shows.
final class StremioDirectoryEmpty extends StremioDirectory {
  const StremioDirectoryEmpty();
}

/// It couldn't be reached, for the device has no connection.
final class StremioDirectoryOffline extends StremioDirectory {
  const StremioDirectoryOffline();
}

/// It didn't load, for [fault].
final class StremioDirectoryFailed extends StremioDirectory {
  const StremioDirectoryFailed(this.fault);

  final CatalogFault fault;
}

/// One add-on of Stremio's public directory.
final class StremioCommunityAddon {
  const StremioCommunityAddon({
    required this.transportUrl,
    required this.manifest,
    required this.item,
  });

  /// [addon], which has a manifest, as the directory would list it: one of
  /// [StremioBuiltIns] while the directory isn't there.
  factory StremioCommunityAddon.of(StremioAddon addon) => StremioCommunityAddon(
    transportUrl: addon.manifestUrl,
    manifest: addon.manifest!,
    item: stremioShelfItemOf(addon.manifest!, url: addon.manifestUrl),
  );

  final String transportUrl;
  final StremioManifest manifest;

  /// It as a row shows it and a search looks through it, as the shelf has the
  /// add-ons that are there (`readStremioShelfList`). It is made where the
  /// directory is parsed: 2,000 of them are no work for the UI isolate.
  final ShelfItem item;
}

/// Signatures of add-ons that trade in pirate streams. The directory is mostly
/// subtitle, metadata and catalog add-ons, but torrent and p2p ones appear in
/// it, and the app does not list those. They are hidden from the directory
/// only: nothing is blocked, and an add-on already installed keeps working.
final RegExp _copyrightRiskPattern = RegExp(
  r'(?:torrent|magnet|p2p|pirate(?:bay)?|yify|rarbg|1337x|1377x|kickass|eztv|limetorrent|h33t|iptv)',
  caseSensitive: false,
);

bool _looksCopyrightRisky(StremioManifest manifest) {
  if (manifest.behaviorHints.p2p) return true;
  final haystack = '${manifest.id} ${manifest.name} ${manifest.description}';
  return _copyrightRiskPattern.hasMatch(haystack);
}

/// Reads the add-on directory: a top-level list, else null.
///
/// An entry needs a `transportUrl` and a `manifest` that parses with a
/// non-empty id and name. A repeated manifest id is dropped (the first wins),
/// a risky entry is hidden, and an entry that fails is skipped alone. The
/// first [kStremioMaxDirectoryEntries] kept entries are the answer.
List<StremioCommunityAddon>? parseStremioDirectory(Object? json) {
  if (json is! List) return null;
  final out = <StremioCommunityAddon>[];
  final seenIds = <String>{};
  for (final entry in json) {
    if (out.length >= kStremioMaxDirectoryEntries) break;
    try {
      final map = asMap(entry);
      if (map == null) continue;
      final transportUrl = asTextOnly(map['transportUrl']);
      if (transportUrl == null || transportUrl.isEmpty) continue;
      final rawManifest = asMap(map['manifest']);
      if (rawManifest == null) continue;
      final parsed = StremioManifest.parse(rawManifest);
      if (parsed == null || parsed.id.isEmpty || parsed.name.isEmpty) continue;
      if (!seenIds.add(parsed.id)) continue;
      if (_looksCopyrightRisky(parsed)) continue;
      out.add(
        StremioCommunityAddon(
          transportUrl: transportUrl,
          manifest: parsed,
          item: stremioShelfItemOf(
            parsed,
            url: StremioAddress.normalize(transportUrl),
          ),
        ),
      );
    } on Object {
      // One junk entry must not sink the directory.
    }
  }
  return out;
}
