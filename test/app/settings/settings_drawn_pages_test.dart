/// The pages of Settings that draw themselves, the extension systems', the
/// developer's and the licences', on a TV in the app (plan 6A, Tasks 6A-5 and
/// 6A-8; plan 6F, Task 6F-5): none of them
/// names the stop it starts on, so this is where it shows that each gets the
/// focus from the list beside it, and gets it back.
library;

import 'dart:async' show unawaited;

import 'package:flutter/foundation.dart' show LicenseEntryWithLineBreaks;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart'
    show AppDestination, MultimediaItem, PlayerLaunch, SafeStartDecision;
import 'package:sky_extensions/sky_extensions.dart' show ShelfView;
import 'package:sky_test/sky_test.dart'
    show FormFactorPreset, expectFocus, focusedStopId, press;
import 'package:skystream/common/device/device_facts_provider.dart'
    show deviceFactsProvider;
import 'package:skystream/common/navigation/app_navigator_provider.dart';
import 'package:skystream/features/settings/application/licences.dart';

import '../../features/extensions/domain/support/hub_shelf.dart';
import '../../features/extensions/support/extension_page_fakes.dart';
import '../../features/extensions/support/hub_remote.dart' show tvFacts;
import '../../features/extensions/support/stremio_stage.dart';
import '../../support/app_golden.dart';
import '../../support/pump_router_app.dart';
import '../../support/settings_stops.dart';

/// The person's one add-on, and the one that Discover has.
const _mine = StagedAddon('Mine'), _found = StagedAddon('Found');

void main() {
  // The hub's buttons stand beside its search where their words leave room.
  setUpAll(loadAppTestFonts);

  /// The app on a TV at [location], where each system has one repository, and
  /// Stremio one add-on.
  Future<RouterHarness> open(
    WidgetTester tester,
    String location, {
    SafeStartDecision decision = SafeStartDecision.normal,
  }) {
    final stremio = StremioStage(addons: [_mine])..lists([_found]);
    return pumpRouterApp(
      tester,
      preset: FormFactorPreset.tv,
      location: location,
      overrides: [
        // The real ones are gathered with a pause every few milliseconds of the
        // real clock, which a test's own clock does not see.
        licencedPackagesProvider.overrideWith(
          (_) => [
            for (final name in ['one', 'two'])
              LicencedPackage(name, [
                LicenseEntryWithLineBreaks([name], 'Text.'),
              ]),
          ],
        ),
        deviceFactsProvider.overrideWithValue(tvFacts()),
        ...pageOverrides(
          decision: decision,
          shelf: location == '/settings/stremio'
              ? ShelfView(installed: const [], repositories: [_mine.shelved(0)])
              : shelfOf(
                  installed: [installedOf('alpha', from: 'one')],
                  repositories: [
                    repositoryOf('one', items: [itemOf('alpha')]),
                  ],
                ),
        ),
        ...stremio.more,
      ],
    );
  }

  // The stop → from the list goes to, and the key that leads from it to one that
  // is there as soon as the page is.
  final firstStops = {
    '/settings/skystream': ('settings-skystream.installed.open', 'D'),
    '/settings/cloudstream': ('settings-cloudstream.installed.open', 'D'),
    '/settings/nuvio': ('settings-nuvio.installed.open', 'D'),
    '/settings/stremio': (_mine.stop, 'U'),
    developerPage: ('settings-app-developer.play-file', 'D'),
    '/settings/about/licences': ('settings-about-licences.list.0', 'D'),
  };

  for (final MapEntry(key: page, value: (first, on)) in firstStops.entries) {
    testWidgets(
      '$page is entered at $first, and after another tab the focus is '
      'on what was left',
      (tester) async {
        final app = await open(tester, page);
        expectFocus('settings-list.${page.split('/')[2]}');
        await press(tester, 'R');
        expectFocus(first);

        await press(tester, on);
        await tester.pumpAndSettle();
        final left = focusedStopId();
        expect(left, isNot(first));
        final navigator = app.container.read(appNavigatorProvider);
        for (final tab in [AppDestination.search, AppDestination.settings]) {
          navigator.goTab(tab);
          await tester.pumpAndSettle();
        }
        expect('${app.router.state.uri}', besideTheList(page));
        expectFocus(left!);
      },
    );
  }

  testWidgets("a safe start takes Add and Discover away: Stremio's page is "
      'entered at its first add-on, which is its last here', (tester) async {
    await open(
      tester,
      '/settings/stremio',
      decision: const SafeStartDecision(skipExtensions: true, failedStarts: 2),
    );
    await press(tester, 'R');
    expectFocus(_mine.stop);
    for (var i = 0; i < 2; i++) {
      await press(tester, 'D');
      expectFocus(_mine.stop);
    }
  });

  testWidgets(
    "what Stremio's page opens gives the focus back to what opened it",
    (tester) async {
      await open(tester, '/settings/stremio');
      await press(tester, 'R');
      for (final (opener, on) in [
        // Over the rows are the tabs, and over these the band: the search,
        // "Check for updates" and Add.
        (_mine.stop, 'UURR'),
        ('$stremioGroup.add', 'DD'),
      ]) {
        expectFocus(opener);
        await press(tester, 'O');
        await tester.pumpAndSettle();
        expect(focusedStopId(), isNot(opener));
        await press(tester, 'B');
        await tester.pumpAndSettle();
        expectFocus(opener);
        await press(tester, on);
        await tester.pumpAndSettle();
      }
      expectFocus(_mine.stop);
    },
  );

  testWidgets("a hub's rows and its Add give each other the focus, and get it "
      'back from what they open', (tester) async {
    await open(tester, '/settings/skystream');
    await press(tester, 'R');
    for (final (opener, on) in [
      ('settings-skystream.installed.open', 'D'),
      // Over the rows is the band: the search, "Check for updates" and Add.
      ('settings-skystream.${tokenOf('one')}.open', 'UURR'),
      ('settings-skystream.add', 'D'),
    ]) {
      expectFocus(opener);
      await press(tester, 'O');
      await tester.pumpAndSettle();
      expect(focusedStopId(), isNot(opener));
      await press(tester, 'B');
      await tester.pumpAndSettle();
      expectFocus(opener);
      await press(tester, on);
      await tester.pumpAndSettle();
    }
    expectFocus('settings-skystream.installed.open');
  });

  testWidgets('the player gives the focus back to the row of the developer '
      'page that was left', (tester) async {
    final app = await open(tester, developerPage);
    await press(tester, 'RDD');
    expectFocus('settings-app-developer.play-torrent');
    unawaited(
      app.container
          .read(appNavigatorProvider)
          .openPlayer(
            PlayerLaunch(
              item: MultimediaItem(title: 'Clip', url: 'u', posterUrl: ''),
              videoUrl: 'v',
            ),
          ),
    );
    await tester.pumpAndSettle();
    expectFocus('player-probe');
    await press(tester, 'B');
    await tester.pumpAndSettle();
    expect('${app.router.state.uri}', besideTheList(developerPage));
    expectFocus('settings-app-developer.play-torrent');
  });
}
