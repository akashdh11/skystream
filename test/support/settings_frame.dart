// A page that a feature draws by itself, as the app shows it: in Settings' frame,
// which gives it its name, Back off a TV, its focus group and a TV's first focus
// (plan 6A, Task 6A-5). It comes from the app's own tree, so a test of such a
// page also shows that the app has the page at that place.
import 'package:flutter/widgets.dart' show Builder, Widget;
import 'package:flutter_test/flutter_test.dart' show Finder, find;
import 'package:nightfall/nightfall.dart' show FormFactor;
import 'package:sky_test/sky_test.dart' show FormFactorPreset;
import 'package:skystream/app/settings/app_settings.dart' show appSettings;
import 'package:skystream/common/settings/settings.dart'
    show SettingsPlace, SettingsTree;
import 'package:skystream/features/settings/settings.dart'
    show SettingsNote, SettingsPlacePage, SettingsScreen;

/// Settings' page at [place], `cloudstream` or `app/developer`. On a TV it stands
/// beside the list and has the focus, as when another part of the app opens it;
/// everywhere else it is a page of its own. A row on it that opens another page
/// does nothing. A [tree] of the test's own stands in for the app's.
Widget settingsPageAt(String place, {SettingsTree? tree}) {
  final settings = tree ?? appSettings;
  final at = SettingsPlace.tryParse(place)!;
  final note = SettingsNote()..leave(at);
  return Builder(
    builder: (context) => FormFactor.of(context).isTv
        ? SettingsScreen(
            tree: settings,
            open: at,
            twoPanes: true,
            onGo: (_) {},
            note: note,
          )
        : SettingsPlacePage(tree: settings, place: at, onGo: (_) {}),
  );
}

/// What [settingsPageAt] puts on the screen as [preset]: both panes on a TV,
/// the page alone everywhere else.
Finder findSettingsPage(FormFactorPreset preset) =>
    find.byType(preset.isTv ? SettingsScreen : SettingsPlacePage);
