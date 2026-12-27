/// What the player writes as a title's provider when no extension supplied
/// it: `Local`, `Remote` and `Torrent` for what a person opened directly, a
/// file, a typed link and a torrent; `Unknown` for a title without a
/// provider, a TMDB title among them; and `Add-on` for a Stremio add-on that
/// gave no name.
///
/// History rows keep them, so they never change.
const Set<String> kPlayerProviderNames = {
  'Unknown',
  'Local',
  'Torrent',
  'Remote',
  'Add-on',
};

/// Whether [name] is one of [kPlayerProviderNames], in any case and with
/// spaces around it.
///
/// No extension may stand under such a name where a title carries it as its
/// provider: a SkyStream plugin's package name, or a Stremio add-on's name.
/// A plugin called `Remote` would have its titles in Continue watching played
/// as links the person typed.
///
/// The player itself goes by the exact name. So this is for what is new, or
/// can be renamed: a plugin that is installed already is refused only for a name
/// in [kPlayerProviderNames] as it stands there.
bool isReservedProviderName(String name) =>
    _folded.contains(name.trim().toLowerCase());

final Set<String> _folded = {
  for (final name in kPlayerProviderNames) name.toLowerCase(),
};
