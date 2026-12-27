/// A tab of the Library tab, which a feature can send the person to through
/// `AppNavigator.openLibrary` (plan 5A, 5A-R20).
///
/// They stand in this order on the screen, and the first opening of Library
/// shows the first that has something in it. A link names one by its name:
/// `/library?tab=bookmarks`.
enum LibraryTab {
  /// What was downloaded, and what is being downloaded.
  downloads,

  /// The titles the person bookmarked.
  bookmarks,

  /// What was watched.
  history,
}
