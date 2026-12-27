/// A Stremio add-on's stored manifest as a small row (plan 6G-3b). Everything
/// here runs on a worker, and never throws there: what a stranger wrote wrongly
/// is left out alone.
library;

import 'dart:convert' show jsonDecode;

import 'package:sky_core/sky_core.dart' show publicHostOf;
import 'package:sky_data/sky_data.dart' show ExtensionIds;

import '../runtime/extension_worker.dart';
import '../stremio/stremio_addon.dart';
import '../stremio/stremio_builtins.dart';
import '../stremio/stremio_manifest.dart';
import 'extension_shelf.dart';
import 'shelf_list.dart';
import 'shelf_text.dart';

const int _nameLength = 80;
const int _descriptionLength = 400;

/// [listing], the stored manifest of the add-on at [url], read on a worker; null
/// when it won't read.
Future<ShelfList?> readStremioShelfList(
  String listing, {
  required String url,
}) => runExtensionWorker(
  () => stremioShelfListOf(listing, url: url),
  debugName: 'stremio shelf',
);

/// [readStremioShelfList]'s work, in place: a list of one, the add-on itself. It
/// reads the manifest as the runtime does.
///
/// [url] is the add-on's id, and can hold a person's key: the one text made of it
/// is its host's ([publicHostOf]), the name of an add-on without one.
ShelfList? stremioShelfListOf(String listing, {required String url}) {
  final StremioManifest? manifest;
  try {
    manifest = StremioManifest.parse(jsonDecode(listing));
  } on Object {
    // No JSON, or nested too deep.
    return null;
  }
  if (manifest == null) return null;
  return ShelfList.ofItems(
    [stremioShelfItemOf(manifest, url: url)],
    name: shelfText(manifest.name, max: _nameLength),
    description: shelfText(manifest.description, max: _descriptionLength),
  );
}

/// The add-on at [url], its normalised address, as a row shows it, from its
/// [manifest].
ShelfItem stremioShelfItemOf(StremioManifest manifest, {required String url}) {
  final id = ExtensionIds.stremio(url);
  final name = shelfText(manifest.name, max: _nameLength) ?? _hostOf(url);
  final description = shelfText(manifest.description, max: _descriptionLength);
  return ShelfItem(
    id: id,
    token: shelfTokenOf(id.key),
    name: name,
    version: shelfText(manifest.version, max: 40),
    description: description,
    icon: shelfIcon(manifest.logo),
    types: shelfTexts(manifest.types, most: 12, max: 30),
    offers: Set.unmodifiable(manifest.offers),
    needsSetup: manifest.behaviorHints.configurationRequired,
    configurable: manifest.behaviorHints.configurable,
    builtIn: StremioBuiltIns.of(
      StremioAddon(id: id, manifestUrl: url, manifest: manifest),
    )?.id,
    searchText: shelfSearchText(
      name: name,
      packageName: shelfText(manifest.id, max: _nameLength) ?? '',
      description: description,
    ),
  );
}

/// What an add-on without a name is called: its host, as the runtime has it, but
/// without what looks like a key in it.
String _hostOf(String url) {
  final host = Uri.tryParse(url)?.host ?? '';
  return host.isEmpty ? 'Add-on' : publicHostOf(host);
}
