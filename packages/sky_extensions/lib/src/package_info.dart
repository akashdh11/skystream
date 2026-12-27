/// Marks `package:sky_extensions` as resolvable from the workspace.
///
/// The package's smoke test reads [name] through the barrel, so this stays.
abstract final class SkyExtensionsPackage {
  static const String name = 'sky_extensions';
}
