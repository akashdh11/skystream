/// Marks `package:sky_core` as resolvable from the workspace.
///
/// The package's smoke test reads [name] through the barrel, so this stays.
abstract final class SkyCorePackage {
  static const String name = 'sky_core';
}
