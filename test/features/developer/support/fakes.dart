// The stand-ins the developer page's tests share: the navigator that opens the
// player and the picker that asks the person for a file.
import 'dart:async';

import 'package:sky_core/sky_core.dart'
    show
        AppDestination,
        AppNavigator,
        GridTarget,
        LibraryTab,
        PlayerLaunch,
        SettingsPage,
        TitleTarget;
import 'package:skystream/features/developer/developer.dart'
    show DevFilePicker, PickedDevFile;

/// A navigator that records what it is asked to open: the player's launches,
/// the titles' targets with their auto-play, the grids' targets, the Settings
/// pages, the tabs and Library's own.
///
/// Its player stays open until [gate] completes, when there is one, as a real
/// player stays open until it is closed (`openPlayer`'s future completes when
/// it closes). A title page and a grid page close at once.
class FakeNavigator implements AppNavigator {
  final launches = <PlayerLaunch>[];

  /// The targets of the title pages it was asked to open, in order.
  final targets = <TitleTarget>[];

  /// Whether each title in [targets] was asked to play as it opens, in the
  /// same order.
  final autoPlays = <bool>[];

  /// The targets of the grid pages it was asked to open, in order.
  final grids = <GridTarget>[];

  /// How often it was asked to open Explore's search.
  int exploreSearches = 0;

  /// The Settings pages it was asked to go to, in order.
  final pages = <SettingsPage>[];

  /// The tabs it was asked to go to, in order.
  final tabs = <AppDestination>[];

  /// The tabs of Library it was asked to go to, in order.
  final libraryTabs = <LibraryTab>[];

  /// What the player is held open by, or null for a player that closes at
  /// once.
  Completer<void>? gate;

  @override
  void goTab(AppDestination d) => tabs.add(d);

  @override
  void openTab(AppDestination d) => tabs.add(d);

  @override
  Future<void> openPlayer(PlayerLaunch launch) async {
    launches.add(launch);
    await gate?.future;
  }

  @override
  Future<void> openTitle(TitleTarget target, {bool autoPlay = false}) async {
    targets.add(target);
    autoPlays.add(autoPlay);
  }

  @override
  Future<void> openGrid(GridTarget target) async => grids.add(target);

  @override
  Future<void> openExploreSearch() async => exploreSearches++;

  @override
  Future<void> openCollection(String id) async {}

  @override
  void openSettings(SettingsPage page) => pages.add(page);

  @override
  void openLibrary(LibraryTab tab) => libraryTabs.add(tab);
}

/// A picker that answers [file] and records what it was asked: `true` for a
/// video, `false` for any file.
///
/// It can be held until [gate] completes, and made to fail with [error].
class FakePicker implements DevFilePicker {
  FakePicker([this.file]);

  final PickedDevFile? file;

  final asked = <bool>[];

  /// What each window was called.
  final titles = <String>[];

  /// What the person's answer waits for, or null for an answer at once.
  Completer<PickedDevFile?>? gate;

  /// What the picker throws instead of answering, or null for none.
  Object? error;

  @override
  Future<PickedDevFile?> pick({
    required bool videoOnly,
    required String title,
  }) {
    asked.add(videoOnly);
    titles.add(title);
    final error = this.error;
    if (error != null) return Future<PickedDevFile?>.error(error);
    return gate?.future ?? Future<PickedDevFile?>.value(file);
  }
}
