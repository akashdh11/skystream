/// Marks `package:sky_test` as resolvable from the workspace.
///
/// The package's smoke test reads [name] through the barrel, so this stays.
abstract final class SkyTestPackage {
  static const String name = 'sky_test';
}
