/// Where a SkyStream plugin's folder may be (plan 2H-5, Ruling 2H-37): v2's
/// read/delete rule. The package keeps it to itself; the barrel exports none
/// of it.
library;

import 'package:path/path.dart' as p;

/// [segment], a plugin's folder name, resolved under [rootPath]: the
/// normalised path, only when it lies strictly inside [rootPath]; otherwise
/// null.
///
/// **The read/delete rule.** It is v2's `resolvePluginPathWithin`
/// (`plugin_storage_service.dart`), ported line for line, and the rule for
/// every path that reads or deletes an installed plugin's folder:
/// `SkyStreamPluginSource.readAll`, and the catalog's deletes. It never asks
/// what the name looks like, so a plugin already on disk keeps working,
/// whatever its name, while a name that would leave the root cannot. The
/// package-name rule (`isSkyStreamPackageName`) is install's alone, as v2
/// applied it at install only.
///
/// Its steps are v2's:
/// - an empty [segment] is null;
/// - `\` is read as `/`, so a Windows-authored separator cannot slip past;
/// - an absolute [segment] is null, since `p.join` would discard the root for
///   it. One step is added to v2's: a Windows absolute path (`C:\x`) is null
///   on every platform, where v2's `p.isAbsolute` refused it on Windows
///   alone, and elsewhere read it as `<root>/C:/x`;
/// - [rootPath] and the joined path are normalised;
/// - the root itself is null;
/// - a path not within the root (`p.isWithin`) is null.
String? resolvePluginPathWithin(String rootPath, String segment) {
  if (segment.isEmpty) return null;
  // ZIP entries use `/`; a backslash is either a Windows-authored separator or
  // an attempt to slip past a `/`-only check. Treat it as a separator so the
  // containment test below sees the real shape.
  final normalizedSegment = segment.replaceAll(r'\', '/');
  if (p.isAbsolute(normalizedSegment) ||
      p.windows.isAbsolute(normalizedSegment)) {
    return null;
  }
  final root = p.normalize(rootPath);
  final resolved = p.normalize(p.join(root, normalizedSegment));
  if (resolved == root) return null;
  if (!p.isWithin(root, resolved)) return null;
  return resolved;
}
