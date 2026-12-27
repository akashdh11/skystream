/// The stops of Settings' list (`SettingsScreen`) in the app, and a few of its
/// pages, for the tests of what is round them: the shell, its Back and its rail,
/// and the router. Those need a page with stops and not the sections of Settings,
/// so they name them from here and nothing else changes in them when a section
/// comes.
///
/// `pump_router_app_test.dart` holds [settingsListStops] against the app.
library;

import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_test/sky_test.dart' show press;
import 'package:skystream/app/router/settings_spelling.dart'
    show settingsTwoPanesProvider;

/// Settings in one pane in every window, so that its pages lie over its list on a
/// computer and a wide tablet too, where the app has them side by side. For a
/// test of the shell or the router that needs a page over a tab's own in such a
/// window: Settings' are the ones that a location opens by itself.
///
/// The two panes in the app are settings_panes_route_test.dart's.
final Override settingsInOnePane = settingsTwoPanesProvider.overrideWithValue(
  (_) => false,
);

/// The first of [settingsListStops], where a TV starts in Settings.
const String settingsFirstStop = 'settings-list.general';

/// The second, one Down from it.
const String settingsSecondStop = 'settings-list.player';

/// All of them, top to bottom.
const List<String> settingsListStops = [
  settingsFirstStop,
  settingsSecondStop,
  'settings-list.subtitles',
  'settings-list.profiles',
  'settings-list.accounts',
  'settings-list.backup',
  'settings-list.remote',
  'settings-list.integrations',
  'settings-list.network',
  'settings-list.skystream',
  'settings-list.cloudstream',
  'settings-list.nuvio',
  'settings-list.stremio',
  _appStop,
  'settings-list.about',
];

const String _appStop = 'settings-list.app';

/// The search over them, on every device but a TV. In one pane it is the first
/// stop of the page, and beside a page the first is the section on show.
const String settingsSearchStop = 'settings-search';

/// The rows of the page beside the list as a TV starts in Settings, General's:
/// → from [settingsFirstStop] goes to the first.
const List<String> settingsFirstPageStops = [
  'settings-general.language',
  'settings-general.default-home-screen',
  'settings-general.for-you',
  'settings-general.watch-history',
];

/// Some page one level below the list, General's: Back from it is Settings.
const String settingsPage = '/settings/general';

/// The page that [settingsSecondStop] opens.
const String settingsSecondPage = '/settings/player';

/// The developer page, two levels below the list: it has a row that opens a
/// text field, `settings-app-developer.play-address`, and one that opens the player.
const String developerPage = '/settings/app/developer';

/// The page over which the developer page lies, and its row, which opens it.
const String developerPageParent = '/settings/app';
const String developerPageRow = 'settings-app.developer';

/// How a window with two panes, a TV's always, spells the location [page], one of
/// those above: `/settings?at=app/developer` for [developerPage].
String besideTheList(String page) =>
    '/settings?at=${page.substring('/settings/'.length)}';

/// Opens [developerPage] on a TV by the remote, from the first stop of the list:
/// into the section's page, and from its row to the other.
Future<void> openDeveloperPage(WidgetTester tester) async {
  await press(tester, 'D' * settingsListStops.indexOf(_appStop));
  await press(tester, 'O');
  await tester.pumpAndSettle();
  // Its row is the page's last.
  await press(tester, 'DDDD');
  await press(tester, 'O');
  await tester.pumpAndSettle();
}
