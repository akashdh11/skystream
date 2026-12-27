/// How the catalogs compare two spellings of one path (Ruling 2H-84):
/// CloudStream's rule, SkyStream's too. The package keeps it to itself; the
/// barrel exports none of it.
library;

import 'package:path/path.dart' as p;

/// [path] with `/` for each separator, normalised: the key two spellings of
/// one file or folder share. `Directory.list` joins a Windows path with `\`
/// where a catalog builds one with `/`, and lists a root given ending in a
/// separator with one where `'$root/…'` holds two; each pair has one key.
String catalogPathKey(String path) =>
    p.posix.normalize(path.replaceAll(r'\', '/'));
