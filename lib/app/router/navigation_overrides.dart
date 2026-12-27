import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:skystream/app/router/app_router.dart';
import 'package:skystream/app/router/go_router_app_navigator.dart';
import 'package:skystream/app/router/player_presence.dart';
import 'package:skystream/app/router/settings_spelling.dart'
    show settingsTwoPanesProvider;
import 'package:skystream/app/settings/settings_tree_provider.dart'
    show settingsNoteProvider;
import 'package:skystream/app/shell/shell_branch_switcher.dart';
import 'package:skystream/common/navigation/app_navigator_provider.dart';
import 'package:skystream/common/navigation/player_up_provider.dart';
import 'package:skystream/features/library/library.dart'
    show libraryTabProvider;

/// The overrides that give the app its navigation:
/// - `appNavigatorProvider` answers with a [GoRouterAppNavigator] on the app's
///   router and its tab switcher, with what it leaves for Settings, which
///   windows show Settings in two panes, and the tab Library shows;
/// - `playerUpProvider`, what a play asks so as to open no second player,
///   answers with `playerPresenceProvider`: from a player's push until its page
///   has gone from the tree (1E Ruling 61; 4A-4's review).
///
/// The root `ProviderScope` takes them before the first frame (plan 1G), and so
/// does the test harness (`pumpRouterApp`). A scope accepts one override of a
/// provider, so nothing else in that scope overrides `appNavigatorProvider` or
/// `playerUpProvider`.
List<Override> navigationOverrides() => [
  appNavigatorProvider.overrideWith(
    (ref) => GoRouterAppNavigator(
      ref.watch(appRouterProvider),
      ref.watch(shellBranchSwitcherProvider),
      ref.watch(settingsNoteProvider),
      ref.watch(settingsTwoPanesProvider),
      (tab) => ref.read(libraryTabProvider.notifier).choose(tab),
    ),
  ),
  playerUpProvider.overrideWith((ref) => ref.watch(playerPresenceProvider)),
];
