/// What SkyStream's and CloudStream's catalogs, and the builds of their
/// listings, share about a stored listing (plan 6C-1): reading its text again
/// for the one row it belongs to, telling whether a check changed it, and the
/// bound on what a build writes.
library;

import 'package:sky_data/sky_data.dart'
    show ExtensionRepository, ExtensionRepositoryStore;

import 'catalog_error.dart';
import 'catalog_fault.dart' show CatalogFaultCode;
import 'catalog_fetcher.dart' show kCatalogListingFetchMaxBytes;
import 'catalog_json_text.dart' show JsonTooDeep;

/// A row is no longer the one an action read, so what is stored for it now is
/// not what the action knows of it.
final class CatalogRowChanged implements Exception {
  const CatalogRowChanged();
}

/// The text of the listing stored for [read], a row as an action read it,
/// read now from [repositories]; null when there is none. It is read with its
/// row: when that is no longer the row [read] is, by what a commit compares
/// (its state and its last check), the text is another than the one the
/// action knows of, and it throws. The commit drops such a repository's check
/// anyway. Every throw is a [CatalogUnexpected] named by [label], the
/// address's.
///
/// It takes no lock: a build asks for it inside the app's gate.
Future<String?> catalogStoredListing(
  ExtensionRepository read, {
  required ExtensionRepositoryStore Function() repositories,
  required String label,
}) async {
  try {
    final now = await repositories().withListing(read.system, read.url);
    if (now == null ||
        now.row.state != read.state ||
        now.row.lastCheckedAt != read.lastCheckedAt) {
      throw const CatalogRowChanged();
    }
    return now.listingJson;
  } on Object catch (error) {
    throw CatalogUnexpected(system: read.system, subject: label, cause: error);
  }
}

/// Whether [listing], what a check would store, is another than the one its
/// row holds, of length [storedLength] (0 for none); never when it is null,
/// the stored one kept as it is. The stored text is read, with [stored], only
/// when the two are of one length.
Future<bool> catalogListingChanged(
  String? listing, {
  required int storedLength,
  required Future<String?> Function() stored,
}) async {
  if (listing == null) return false;
  if (listing.length != storedLength) return true;
  return await stored() != listing;
}

/// What a build takes in or writes has grown past
/// [kCatalogListingFetchMaxBytes].
final class CatalogPastLimit implements Exception {
  const CatalogPastLimit();
}

/// Throws [CatalogPastLimit] once [length], what a build has taken in or
/// written, is more than a listing may hold.
void ensureWithinListingLimit(int length) {
  if (length > kCatalogListingFetchMaxBytes) throw const CatalogPastLimit();
}

/// What a build says of one plugin list: why it is no list of plugins, in words
/// and as a code; neither for one it took; and for one it took though none of
/// its entries reads, a code alone.
typedef CatalogListRead = ({String? refusal, CatalogFaultCode? code});

/// Why a check fails whose lists all came to nothing, for a list whose entries
/// were there and don't read, not one of them.
const String kCatalogNoneRead = 'none of its plugins can be read';

/// Why something that threw in a reading or a build is refused: that it is
/// nested too deep ([JsonTooDeep]), or the throw's type alone, as
/// [CatalogUnexpected] names one.
String catalogUnreadable(Object error) => error is JsonTooDeep
    ? 'it is nested too deep'
    : 'it could not be read (${error.runtimeType})';

/// [catalogUnreadable] as data: a file nested too deep is damaged, and its
/// owner's to mend; any other throw may be the app's own fault, or the
/// device's, and nobody is blamed for it.
CatalogFaultCode catalogCodeOfUnreadable(Object error) => error is JsonTooDeep
    ? CatalogFaultCode.broken
    : CatalogFaultCode.unexpected;
