import 'app_destination.dart';
import 'grid_target.dart';
import 'library_tab.dart';
import 'player_launch.dart';
import 'settings_page.dart';
import 'title_target.dart';

/// How a feature moves around the app. It calls this port and never a route
/// class, so it does not know which router is under it.
abstract interface class AppNavigator {
  /// Goes to the tab [d]: another tab comes back with the pages it had open,
  /// and the tab already showing returns to its first page.
  void goTab(AppDestination d);

  /// Goes to the first page of the tab [d], which then shows: what was open on
  /// that tab is dropped, and so is a page over the tabs, a title page say. For
  /// whoever promises what that first page shows.
  void openTab(AppDestination d);

  /// Opens the player on [launch]. The future completes when the player is
  /// popped: closed by Back, or by the player itself. It stays pending if the
  /// player is removed some other way, a tab chosen or a link that replaces the
  /// stack say, so a caller must not leave work to its completion that has to
  /// happen.
  Future<void> openPlayer(PlayerLaunch launch);

  /// Opens the title page of [target], over the page showing, which stays as
  /// it is under it. Each call opens a page of its own, so the same title
  /// opened twice is two pages.
  ///
  /// With [autoPlay], the page is asked to play the title as it opens, as a
  /// hero's Play does (R3-6); plan 2J's plain page shows the title and
  /// ignores it. The flag goes with this opening alone: a title page brought
  /// back with the app, after the system stopped it, never plays.
  ///
  /// The future completes when the page is popped, by Back or by the page
  /// itself, as [openPlayer]'s does, and stays pending if the page is removed
  /// some other way, a tab chosen or a link that replaces the stack say.
  Future<void> openTitle(TitleTarget target, {bool autoPlay = false});

  /// Opens the grid page of [target], a whole list as a View all or a catalog
  /// shows it, over the page showing, in the same tab: the tab keeps it, as
  /// it keeps any page opened in it. Each call opens a page of its own, so the
  /// same list opened twice is two pages, and a grid can be opened from a
  /// grid.
  ///
  /// Only Home, Search and Explore have grid pages. Anywhere else, on Library
  /// or Settings, or with a title page or the player over the tabs, nothing
  /// opens: the refusal is logged, and the future is complete at once.
  ///
  /// The future completes when the page is popped, by Back or by the page
  /// itself, as [openTitle]'s does, and stays pending if the page is removed
  /// some other way, a Settings page opened or a link that replaces the stack
  /// say.
  Future<void> openGrid(GridTarget target);

  /// Opens Explore's own search over Explore: a page pushed on Explore's tab,
  /// which searches the source Explore shows (plan 3S, Task 3S-11). Back
  /// returns to Explore as it was.
  ///
  /// It opens over Explore's first page alone. Anywhere else, or while the
  /// search is open already, as at a second press before it shows, nothing
  /// opens, and the future is complete at once. Else it completes as
  /// [openGrid]'s does.
  Future<void> openExploreSearch();

  /// Opens the page of the person's collection [id] over Library. Back returns to
  /// Library as it was.
  ///
  /// It opens over Library's first page alone, in its tab or over a title, as
  /// [openExploreSearch] does over Explore's, and completes as that does.
  Future<void> openCollection(String id);

  /// Opens [page] of Settings.
  ///
  /// With a title page over the tabs, and no player over that, [page] opens over
  /// the title, which stays as it is below, and Back closes it. The Settings tab
  /// stays where it was.
  ///
  /// Else the Settings tab shows it, over the pages that lead to it, so Back
  /// climbs from there to Settings. A page over the tabs, the player say, is
  /// dropped.
  void openSettings(SettingsPage page);

  /// Opens Library with [tab] chosen in it.
  ///
  /// With a title page over the tabs, and no player over that, Library opens over
  /// the title, which stays as it is below, and Back closes it. The Library tab
  /// stays as it was.
  ///
  /// Else the Library tab shows. A page over the tabs, the player say, is dropped.
  ///
  /// It chooses once: what the person chooses in Library afterwards stays.
  void openLibrary(LibraryTab tab);
}
