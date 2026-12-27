/// The app's top-level tabs: the one list of them, in the order of the shell's
/// branches.
///
/// That is the shell's order, not what the navigation chrome shows: each form
/// factor arranges the tabs its own way.
enum AppDestination {
  home('/home', 0),
  search('/search', 1),
  explore('/explore', 2),
  library('/library', 3),
  settings('/settings', 4);

  const AppDestination(this.path, this.branchIndex);

  /// The tab's own location, such as `/library`. The pages inside the tab,
  /// such as `/settings/general`, are under it.
  final String path;

  /// The tab's place among the shell's branches, counting from 0.
  final int branchIndex;

  /// The tab that the location [path] belongs to: a tab's own path, or any
  /// page under it. So `/settings/general` is [settings], and a query or
  /// fragment does not count: `/search?q=dune` is [search]. A full URI maps by
  /// its path, so `skystreamapp://open/library` is [library].
  ///
  /// Anything else is [home]:
  /// - a path that no tab owns, such as `/player`;
  /// - one that only begins like a tab's, such as `/searching`;
  /// - one without the leading slash, such as `library`;
  /// - an empty one;
  /// - text that is not a location at all, such as `:`.
  static AppDestination fromPath(String path) {
    final pagePath = Uri.tryParse(path)?.path;
    if (pagePath == null) return home;
    return values.firstWhere(
      (d) => pagePath == d.path || pagePath.startsWith('${d.path}/'),
      orElse: () => home,
    );
  }

  /// The tab at [index] among the shell's branches; an index that no tab has
  /// is [home].
  static AppDestination fromBranchIndex(int index) =>
      values.firstWhere((d) => d.branchIndex == index, orElse: () => home);
}
