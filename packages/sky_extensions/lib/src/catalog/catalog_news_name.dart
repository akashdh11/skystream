/// The name a catalog's pass tells a source's news under (plan 2J, Rulings
/// 2J-32 (7) and 2J-37 (1)): one rule, SkyStream's catalog's and
/// CloudStream's. The package keeps it to itself; the barrel exports none of
/// it.
library;

/// The name a pass's report tells the news of the repository at [url] under:
/// its [name], else, when that is blank, the address's host alone, so a
/// summary never tells news "in" a blank.
///
/// Only the host: never the address's user, password, port, path or query,
/// any of which can hold the person's key (`Uri.host`, not
/// `Uri.authority`). An address that does not parse gives an empty name.
String catalogNewsName(String name, String url) =>
    name.trim().isNotEmpty ? name : (Uri.tryParse(url)?.host ?? '');
