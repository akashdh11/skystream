/// Marks `package:sky_data` as resolvable from the workspace.
///
/// The package's smoke test reads [name] through the barrel, so this stays.
abstract final class SkyDataPackage {
  static const String name = 'sky_data';
}
