/// Marks `package:sky_downloads` as resolvable from the workspace.
///
/// The package's smoke test reads [name] through the barrel, so this stays.
abstract final class SkyDownloadsPackage {
  static const String name = 'sky_downloads';
}
