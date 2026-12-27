/// Each system's version rule (Ruling 2H-4): v2's, with v2's bugs fixed, and
/// v2's rule for two spellings of one repository's address, which the stores
/// go by too.
library;

import '../nuvio/nuvio_models.dart' show compareNuvioVersions;

export 'package:sky_core/sky_core.dart' show addressKeyOf, sameAddress;

/// The update to a plugin installed at [installed]: the highest of [offered]
/// strictly above it, or null when none is. SkyStream's rule, and
/// CloudStream's too, where v2 took the first newer entry (Ruling 2H-4).
int? highestIntAbove(int installed, Iterable<int> offered) {
  int? highest;
  for (final version in offered) {
    if (version <= installed) continue;
    if (highest == null || version > highest) highest = version;
  }
  return highest;
}

/// Whether a Nuvio scraper stored at [stored] changed when its repository now
/// lists [fetched]: any difference by `compareNuvioVersions`, a downgrade
/// included, as v2's diff counted it. `1.0` and `1.0.0` are one version.
bool nuvioVersionChanged(String stored, String fetched) =>
    compareNuvioVersions(stored, fetched) != 0;

/// Whether a Stremio add-on whose stored manifest said [stored] counts as
/// updated by one that says [fetched]: only when a stored version existed and
/// the text changed, as v2 counted it. A first look counts as none.
bool stremioUpdated(String? stored, String fetched) =>
    stored != null && stored != fetched;
