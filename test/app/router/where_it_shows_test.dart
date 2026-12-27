// The way from a note of Stremio's page to Explore, on the app's real router: an
// add-on that has catalogs alone shows there and nowhere else, and the button
// says so ("Explore"). It leads to the catalogs, whatever the person had open on
// that tab, and nothing of Settings stays over it.
import 'dart:async' show unawaited;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderScope;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart'
    show AppDestination, DeviceFacts, SettingsPage;
import 'package:sky_test/sky_test.dart' show FormFactorPreset;
import 'package:skystream/app/router/settings_location.dart'
    show settingsPlaceIn;
import 'package:skystream/app/shell/app_shell.dart' show AppShell;
import 'package:skystream/common/metadata/explore_feed.dart';
import 'package:skystream/common/metadata/explore_words.dart' show ExploreMode;
import 'package:skystream/common/navigation/app_navigator_provider.dart';

import '../../features/extensions/support/hub_pump.dart' show hubStop;
import '../../features/extensions/support/stremio_stage.dart';
import '../../support/pump_router_app.dart';
import '../support/test_preferences.dart';

const _only = StagedAddon('Lagoon', catalogs: ['movie']);
const _detail = 'settings-stremio-detail';

/// Not `pumpAndSettle`: the day's check runs on.
Future<void> _wait(WidgetTester tester) async {
  for (var i = 0; i < 16; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

void main() {
  for (final preset in [
    FormFactorPreset.phonePortrait,
    FormFactorPreset.desktop,
  ]) {
    for (final fromDetail in [false, true]) {
      testWidgets(
        '"Explore" leads to the catalogs and not to the search that was '
        'open there${fromDetail ? ', and closes the detail' : ''}: '
        '${preset.name}',
        (tester) async {
          final stage = StremioStage(addons: const [StagedAddon('Nimbus')])
            ..lists([_only]);
          final app = await pumpRouterApp(
            tester,
            preset: preset,
            overrides: [
              ...stage.hub.overrides(
                await testPreferences(),
                facts: DeviceFacts(
                  isTv: preset.isTv,
                  isDesktopOs: preset.isDesktopOs,
                  osLowRamFlag: false,
                  is32BitUserland: false,
                  totalRamMb: 4000,
                ),
              ),
              ...stage.more,
            ],
          );
          final navigator = app.container.read(appNavigatorProvider)
            ..goTab(AppDestination.explore);
          await _wait(tester);
          unawaited(navigator.openExploreSearch());
          await _wait(tester);
          expect(app.location, '/explore/search');
          navigator.openSettings(SettingsPage.stremio);
          await _wait(tester);

          await tester.tap(hubStop('$stremioTabs.discover'));
          await _wait(tester);
          await tester.ensureVisible(entryRow(_only));
          await _wait(tester);
          if (fromDetail) {
            await tester.tap(entryRow(_only));
            await _wait(tester);
            await tester.tap(hubStop('$_detail.install'));
          } else {
            await tester.tap(entryControl(_only));
          }
          await _wait(tester);
          expect(find.text('Its catalogs are in Explore'), findsOneWidget);
          if (fromDetail) expect(hubStop('$_detail.close'), findsOneWidget);
          // The tab is called the same.
          await tester.tap(
            find.descendant(
              of: find.ancestor(
                of: find.text('Its catalogs are in Explore'),
                matching: find.byType(Row),
              ),
              matching: find.text('Explore'),
            ),
          );
          await _wait(tester);
          expect(app.location, '/explore');
          expect(hubStop('$_detail.close'), findsNothing);
          final feed = ProviderScope.containerOf(
            tester.element(find.byType(AppShell)),
          ).read(exploreFeedProvider);
          expect((feed as ExploreFeedLive).mode, ExploreMode.stremio);

          // Settings is as it was left, without the detail.
          navigator.goTab(AppDestination.settings);
          await _wait(tester);
          expect('${settingsPlaceIn(app.router.state.uri)}', 'stremio');
          expect(hubStop('$_detail.close'), findsNothing);
        },
      );
    }
  }
}
