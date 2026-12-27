/// One of CloudStream's stored lists as small rows (plan 6D-5). Everything here
/// that decodes runs on a worker, and never throws there: what a stranger
/// wrote wrongly is left out alone.
library;

import 'dart:convert' show jsonDecode;

import 'package:sky_core/sky_core.dart' show ExtensionId;
import 'package:sky_data/sky_data.dart' show ExtensionIds;

import '../catalog/catalog_json_text.dart';
import '../catalog/cloudstream_listing.dart'
    show cloudStreamInfosIn, cloudStreamPluginId;
import '../runtime/extension_worker.dart';
import 'extension_shelf.dart';
import 'shelf_list.dart';
import 'shelf_text.dart';

/// The longest internal name whose file any system takes, with `.cs3` after it:
/// one that is longer was never installed, by v2 either.
const int _longestName = 251;

const int _nameLength = 80;

/// [listing], the stored list of the repository at [url], read on a worker;
/// null when it won't read.
Future<ShelfList?> readCloudStreamShelfList(
  String listing, {
  required String url,
}) => runExtensionWorker(
  () => cloudStreamShelfListOf(listing, url: url),
  debugName: 'cloudstream shelf',
);

/// What the installs of [details], the ids of plugins with the details their
/// rows hold, left of them, read on one worker. One whose details can't be read
/// is missing in the answer.
Future<Map<String, ShelfItem>> readCloudStreamShelfDetails(
  List<(ExtensionId id, String details)> details,
) => runExtensionWorker(
  () => cloudStreamShelfDetailsOf(details),
  debugName: 'cloudstream shelf',
);

/// [readCloudStreamShelfList]'s work, in place.
ShelfList? cloudStreamShelfListOf(String listing, {required String url}) {
  try {
    final root = jsonValueIn(listing);
    if (!isJsonObject(listing, root)) return null;
    final members = jsonMembersIn(listing, root);
    String? text(String name, {required int max}) => switch (members[name]) {
      final span? => shelfText(jsonDecodeAt(listing, span), max: max),
      null => null,
    };
    // A plugin's id holds its repository's address, so no two lists have one
    // plugin, and the slug is worked out once.
    final slug = ExtensionIds.cloudStreamSlug(url);
    final best = <String, ({int version, ShelfItem item})>{};
    var cut = false;
    for (final info in cloudStreamInfosIn(listing, members)) {
      final name = info['internalName']! as String;
      if (name.isEmpty || name.length > _longestName) continue;
      final version = info['version']! as int;
      final known = best[name];
      if (known != null && known.version >= version) continue;
      if (known == null && best.length >= kShelfMaxItems) {
        cut = true;
        continue;
      }
      best[name] = (
        version: version,
        item: _itemOf(
          info,
          cloudStreamPluginId(slug, name),
          version: '$version',
        ),
      );
    }
    return ShelfList.ofItems(
      [for (final one in best.values) one.item],
      name: text('name', max: _nameLength),
      description: text('description', max: 400),
      cut: cut,
    );
  } on Object {
    // No JSON, or nested too deep.
    return null;
  }
}

/// [readCloudStreamShelfDetails]' work, in place.
Map<String, ShelfItem> cloudStreamShelfDetailsOf(
  List<(ExtensionId id, String details)> details,
) {
  final items = <String, ShelfItem>{};
  for (final (id, text) in details) {
    try {
      if (jsonDecode(text) case {'info': final Map<Object?, Object?> info}) {
        items[id.id] = _itemOf(info, id, version: null);
      }
    } on Object {
      // Its row says what there is to say.
    }
  }
  return items;
}

/// The internal name in [id], which begins with the slug of its repository:
/// that tells nobody anything.
String cloudStreamNameIn(ExtensionId id) =>
    id.id.substring(id.id.indexOf('/') + 1);

ShelfItem _itemOf(
  Map<Object?, Object?> info,
  ExtensionId id, {
  required String? version,
}) {
  final internalName = cloudStreamNameIn(id);
  final name =
      shelfText(info['name'], max: _nameLength) ??
      shelfText(internalName, max: _nameLength) ??
      id.id;
  final description = shelfText(info['description'], max: 400);
  final authors = shelfTexts(info['authors'], most: 8, max: 40);
  final languages = shelfTexts(info['language'], most: 1, max: 24);
  final bytes = info['fileSize'];
  return ShelfItem(
    id: id,
    token: shelfTokenOf(id.key),
    name: name,
    version: version,
    description: description,
    icon: shelfIcon(info['iconUrl']),
    authors: authors,
    languages: languages,
    types: shelfTexts(info['tvTypes'], most: 12, max: 30),
    bytes: bytes is int && bytes > 0 ? bytes : null,
    status: switch (info['status']) {
      0 => ShelfStatus.down,
      2 => ShelfStatus.slow,
      3 => ShelfStatus.beta,
      _ => ShelfStatus.ok,
    },
    searchText: shelfSearchText(
      name: name,
      authors: authors,
      languages: languages,
      packageName: internalName,
      description: description,
    ),
  );
}
