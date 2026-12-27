/// Marks `package:nightfall` as resolvable from the workspace.
///
/// The package's smoke test reads [name] through the barrel, so this stays.
abstract final class NightfallPackage {
  static const String name = 'nightfall';
}
