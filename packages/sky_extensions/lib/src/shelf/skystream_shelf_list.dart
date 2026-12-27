/// One of SkyStream's stored lists as small rows (plan 6C-4). Everything here
/// that decodes runs on a worker, and never throws there: what a stranger
/// wrote wrongly is left out alone.
library;

import 'dart:convert' show jsonDecode;

import 'package:sky_core/sky_core.dart' show ExtensionId, ExtensionSystem;

import '../catalog/catalog_error.dart' show CatalogNotARepository;
import '../catalog/catalog_json_text.dart';
import '../catalog/catalog_versions.dart' show addressKeyOf;
import '../catalog/skystream_listing.dart'
    show parseSkyStreamRepository, readSkyStreamEntries;
import '../runtime/extension_worker.dart';
import 'extension_shelf.dart';
import 'shelf_list.dart';
import 'shelf_text.dart';

/// The longest package name a folder can have on every system: one that is
/// longer can't be installed.
const int _longestPackageName = 255;

const int _nameLength = 80;

/// [listing], the stored list of the repository or collection at [url], read
/// on a worker; null when it won't read.
Future<ShelfList?> readSkyStreamShelfList(
  String listing, {
  required String url,
}) => runExtensionWorker(
  () => skyStreamShelfListOf(listing, url: url),
  debugName: 'skystream shelf',
);

/// What the installs of [details], package names with the details their rows
/// hold, left of their extensions, read on one worker. One whose details
/// can't be read is missing in the answer.
Future<Map<String, ShelfItem>> readSkyStreamShelfDetails(
  List<(String packageName, String details)> details,
) => runExtensionWorker(
  () => skyStreamShelfDetailsOf(details),
  debugName: 'skystream shelf',
);

/// [readSkyStreamShelfList]'s work, in place.
ShelfList? skyStreamShelfListOf(String listing, {required String url}) {
  try {
    final root = jsonValueIn(listing);
    if (isJsonList(listing, root)) {
      // An imported collection: its addresses alone.
      return ShelfList(
        follows: {
          for (final span in jsonElementsIn(listing, root))
            if (jsonDecodeAt(listing, span) case final String address)
              addressKeyOf(address),
        },
      );
    }
    final members = jsonMembersIn(listing, root);
    final manifestAt = members['manifest'];
    if (manifestAt == null) return null;
    final manifest = jsonDecodeAt(listing, manifestAt);
    final parsed = parseSkyStreamRepository(manifest, storedAddress: url);
    final said = manifest! as Map<String, Object?>;
    final name = shelfText(said['name'], max: _nameLength);
    final description = shelfText(said['description'], max: 400);
    if (parsed.repos.isNotEmpty) {
      return ShelfList(
        name: name,
        description: description,
        follows: {for (final repo in parsed.repos) addressKeyOf(repo)},
      );
    }
    final best = <String, ({int version, ShelfItem item})>{};
    var cut = false;
    if (members['lists'] case final lists?) {
      for (final list in jsonElementsIn(listing, lists)) {
        // As the catalog reads a list: one without an address is none.
        final list_ = jsonMembersIn(listing, list);
        final plugins = list_['plugins'];
        final address = list_['url'];
        if (plugins == null ||
            address == null ||
            jsonDecodeAt(listing, address) is! String) {
          continue;
        }
        for (final span in jsonElementsIn(listing, plugins)) {
          final raw = jsonDecodeAt(listing, span);
          // The catalog's own rule, so nothing is shown that it can't install.
          final entry = readSkyStreamEntries([raw]).firstOrNull;
          if (entry == null || entry.packageName.length > _longestPackageName) {
            continue;
          }
          final id = entry.packageName;
          final known = best[id];
          if (known != null && known.version >= entry.version) continue;
          if (known == null && best.length >= kShelfMaxItems) {
            cut = true;
            continue;
          }
          best[id] = (
            version: entry.version,
            item: _itemOf(raw! as Map, id, version: '${entry.version}'),
          );
        }
      }
    }
    return ShelfList.ofItems(
      [for (final one in best.values) one.item],
      name: name,
      description: description,
      cut: cut,
    );
  } on CatalogNotARepository {
    return null;
  } on Object {
    // No JSON, or nested too deep.
    return null;
  }
}

/// [readSkyStreamShelfDetails]' work, in place.
Map<String, ShelfItem> skyStreamShelfDetailsOf(
  List<(String packageName, String details)> details,
) {
  final items = <String, ShelfItem>{};
  for (final (id, text) in details) {
    try {
      if (jsonDecode(text) case final Map<Object?, Object?> said) {
        items[id] = _itemOf(said, id, version: null);
      }
    } on Object {
      // Its row says what there is to say.
    }
  }
  return items;
}

ShelfItem _itemOf(
  Map<Object?, Object?> said,
  String packageName, {
  required String? version,
}) {
  final id = ExtensionId(ExtensionSystem.skystream, packageName);
  final name = shelfText(said['name'], max: _nameLength) ?? packageName;
  final description = shelfText(said['description'], max: 400);
  final authors = shelfTexts(said['authors'], most: 8, max: 40);
  final languages = shelfTexts(
    _firstOf(said, const ['languages', 'language', 'lang']),
    most: 24,
    max: 24,
  );
  final bytes = said['fileSize'];
  return ShelfItem(
    id: id,
    token: shelfTokenOf(id.key),
    name: name,
    version: version,
    description: description,
    icon: shelfIcon(said['iconUrl']),
    authors: authors,
    languages: languages,
    types: shelfTexts(
      _firstOf(said, const ['categories', 'types', 'tvTypes']),
      most: 12,
      max: 30,
    ),
    bytes: bytes is int && bytes > 0 ? bytes : null,
    status: switch (said['status']) {
      0 => ShelfStatus.down,
      2 => ShelfStatus.slow,
      3 => ShelfStatus.beta,
      _ => ShelfStatus.ok,
    },
    searchText: shelfSearchText(
      name: name,
      authors: authors,
      languages: languages,
      packageName: packageName,
      description: description,
    ),
  );
}

/// The first of [names] that [said] has a list or a text of, as v2 looked.
Object? _firstOf(Map<Object?, Object?> said, List<String> names) {
  for (final name in names) {
    final value = said[name];
    if (value is List || (value is String && value.trim().isNotEmpty)) {
      return value;
    }
  }
  return null;
}
