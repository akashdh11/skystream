/// One of Nuvio's stored manifests as small rows (plan 6G-1b). Everything here
/// runs on a worker, and never throws there: what a stranger wrote wrongly is
/// left out alone.
library;

import 'dart:convert' show jsonDecode;

import '../nuvio/nuvio_models.dart' show NuvioManifest, NuvioScraper;
import '../runtime/extension_worker.dart';
import 'extension_shelf.dart';
import 'shelf_list.dart';
import 'shelf_text.dart';

const int _nameLength = 80;

/// [listing], the stored manifest of the repository at [url], read on a worker
/// for a device of [platform]; null when it won't read.
Future<ShelfList?> readNuvioShelfList(
  String listing, {
  required String url,
  required String platform,
}) => runExtensionWorker(
  () => nuvioShelfListOf(listing, url: url, platform: platform),
  debugName: 'nuvio shelf',
);

/// [readNuvioShelfList]'s work, in place.
///
/// It reads the manifest as the catalog and the runtime do, so what it leaves
/// out they can't run either. A manifest may list one id several times, once
/// for each platform: that is one row, of the first entry that runs here and is
/// on by itself, else of the first that runs here, else of the first. The
/// runtime runs that one, unless the person switched on an id that has an entry
/// which is off by default before one that isn't.
ShelfList? nuvioShelfListOf(
  String listing, {
  required String url,
  required String platform,
}) {
  final NuvioManifest? manifest;
  try {
    manifest = NuvioManifest.parse(jsonDecode(listing), repositoryUrl: url);
  } on Object {
    // No JSON, or nested too deep.
    return null;
  }
  if (manifest == null) return null;
  int rankOf(NuvioScraper one) => !one.isSupportedOn(platform)
      ? 0
      : one.manifestEnabled
      ? 2
      : 1;
  final best = <String, ({int rank, NuvioScraper scraper})>{};
  var cut = false;
  for (final scraper in manifest.scrapers) {
    final rank = rankOf(scraper);
    final known = best[scraper.scraperId];
    if (known != null && known.rank >= rank) continue;
    if (known == null && best.length >= kShelfMaxItems) {
      cut = true;
      continue;
    }
    best[scraper.scraperId] = (rank: rank, scraper: scraper);
  }
  return ShelfList.ofItems(
    [
      for (final (:rank, :scraper) in best.values)
        _itemOf(scraper, runsHere: rank > 0),
    ],
    name: shelfText(manifest.name, max: _nameLength),
    description: shelfText(manifest.description, max: 400),
    cut: cut,
  );
}

ShelfItem _itemOf(NuvioScraper scraper, {required bool runsHere}) {
  final own = scraper.scraperId;
  final name =
      shelfText(scraper.name, max: _nameLength) ??
      shelfText(own, max: _nameLength) ??
      own;
  final description = shelfText(scraper.description, max: 400);
  final authors = shelfTexts(scraper.author, most: 1, max: 40);
  final languages = shelfTexts(scraper.contentLanguage, most: 24, max: 24);
  return ShelfItem(
    id: scraper.id,
    token: shelfTokenOf(scraper.id.key),
    name: name,
    version: shelfText(scraper.version, max: 40) ?? '0.0.0',
    description: description,
    icon: shelfIcon(scraper.logo),
    authors: authors,
    languages: languages,
    types: shelfTexts(scraper.supportedTypes, most: 12, max: 30),
    formats: shelfTexts(scraper.formats, most: 12, max: 30),
    marks: {
      if (!scraper.manifestEnabled) ShelfMark.offByDefault,
      if (scraper.limited) ShelfMark.limited,
      if (!runsHere) ShelfMark.notHere,
    },
    searchText: shelfSearchText(
      name: name,
      authors: authors,
      languages: languages,
      packageName: own,
      description: description,
    ),
  );
}
