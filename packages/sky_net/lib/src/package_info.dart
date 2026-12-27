/// Marks `package:sky_net` as resolvable from the workspace.
///
/// The package's smoke test reads [name] through the barrel, so this stays.
abstract final class SkyNetPackage {
  static const String name = 'sky_net';
}
