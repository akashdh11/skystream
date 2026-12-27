/// The one rule for which addresses an extension's request, or a check, may
/// go to (Rulings 2E-47 and 2E-48).
library;

/// Whether [url] is a web address: an `http` or `https` one with a host. It
/// is an allow-list, so every other scheme fails, a scheme no block-list
/// names included (`ws`, `gopher`, `ftp`, `file`, `data`, `javascript`…),
/// and so does an address with no host. The scheme's case is not read, as
/// `Uri.isScheme` reads none.
///
/// An extension's requests go only to such an address (a SkyStream plugin's
/// non-web address used to reach the DoH clients as HTTP, Ruling 2E-47), and
/// a check is solved only at one: the check page loads the address, and the
/// challenge browser's native loaders open any scheme they are given.
bool isWebAddress(Uri url) =>
    (url.isScheme('http') || url.isScheme('https')) && url.host.isNotEmpty;
