// The page of one repository in the app's own router, in one pane and in two
// (plan 6C-8), and that of all that is installed: what a turn, a restore and a
// removal leave the person with.
import 'package:flutter/foundation.dart' show ValueListenable, ValueNotifier;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nightfall/nightfall.dart' show NfButton;
import 'package:sky_core/sky_core.dart' show ExtensionSystem;
import 'package:sky_data/sky_data.dart' show PrefKeys;
import 'package:sky_extensions/sky_extensions.dart' show ShelfInstalled;
import 'package:sky_test/sky_test.dart' show FormFactorPreset;
import 'package:skystream/features/extensions/extensions.dart';
import 'package:skystream/l10n/generated/app_localizations_en.dart';
import 'package:skystream/l10n/generated/app_localizations_hi.dart';

import '../../features/extensions/domain/support/hub_shelf.dart';
import '../../features/extensions/support/cloudstream_hub.dart';
import '../../features/extensions/support/extension_page_fakes.dart';
import '../../features/extensions/support/hub_fakes.dart' show HubStage;
import '../../features/extensions/support/hub_pump.dart'
    show hubGroup, hubStop, rowStop;
import '../../features/extensions/support/stremio_stage.dart';
import '../../support/pump_router_app.dart';
import '../support/test_preferences.dart' show testPreferences;

final String _token = tokenOf('one');
final String _place = '/settings/skystream/$_token';

void main() {
  Future<RouterHarness> open(
    WidgetTester tester,
    FormFactorPreset preset, {
    ValueListenable<Locale>? locale,
    String? location,
    List<ShelfInstalled> installed = const [],
  }) {
    return pumpRouterApp(
      tester,
      preset: preset,
      location: location ?? _place,
      locale: locale,
      overrides: pageOverrides(
        shelf: shelfOf(
          installed: installed,
          repositories: [
            repositoryOf(
              'one',
              title: 'Nimbus Official',
              checkedAt: DateTime.now(),
              items: [
                for (var i = 0; i < 40; i++) itemOf('a${'$i'.padLeft(3, '0')}'),
              ],
            ),
            repositoryOf('two', title: 'Harbour', items: [itemOf('bay')]),
          ],
        ),
      ),
    );
  }

  ScrollPosition scroll(WidgetTester tester) => tester
      .state<ScrollableState>(
        find
            .descendant(
              of: find.byType(RepositoryPage),
              matching: find.byType(Scrollable),
            )
            .first,
      )
      .position;

  String under(RouterHarness app) =>
      '${app.router.routerDelegate.currentConfiguration.uri}';

  Future<void> turn(WidgetTester tester, FormFactorPreset to) async {
    tester.view.physicalSize = to.physicalSize;
    await tester.pumpAndSettle();
  }

  testWidgets('a tablet that turns keeps the page of the repository', (
    tester,
  ) async {
    final app = await open(tester, FormFactorPreset.tabletPortrait);
    await tester.pumpAndSettle();
    expect(find.byType(RepositoryPage), findsOneWidget);
    await turn(tester, FormFactorPreset.tabletLandscape);
    expect(under(app), '/settings?at=skystream/$_token');
    expect(find.byType(RepositoryPage), findsOneWidget);
    await turn(tester, FormFactorPreset.tabletPortrait);
    expect(under(app), _place);
    expect(find.byType(RepositoryPage), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets("a tablet that turns keeps what was typed on a repository's "
      'page', (tester) async {
    await open(tester, FormFactorPreset.tabletPortrait);
    await tester.pumpAndSettle();
    final field = find.descendant(
      of: find.byType(RepositoryPage),
      matching: find.byType(EditableText),
    );
    await tester.tap(hubStop('$hubGroup-$_token.find'));
    await tester.pumpAndSettle();
    await tester.enterText(field, 'a01');
    await tester.pumpAndSettle();
    for (final to in const [
      FormFactorPreset.tabletLandscape,
      FormFactorPreset.tabletPortrait,
    ]) {
      await turn(tester, to);
      expect(
        tester.widget<EditableText>(field).controller.text,
        'a01',
        reason: to.name,
      );
    }
    expect(tester.takeException(), isNull);
  });

  // The page is made anew where a turn adds or takes a pane.
  testWidgets('a tablet that turns keeps a window that is on its way', (
    tester,
  ) async {
    final stage = HubStage(system: ExtensionSystem.cloudstream)
      ..shelve(
        cloudStreamed(
          shelfOf(
            installed: [installedOf('gear', name: 'Harbour', from: 'one')],
            repositories: [
              repositoryOf(
                'one',
                checkedAt: DateTime.now(),
                items: [itemOf('gear', name: 'Harbour')],
              ),
            ],
          ),
        ),
      );
    final gear = cloudIdOf('gear');
    stage.cloudStream.hasWindow.value = {gear: true};
    await pumpRouterApp(
      tester,
      preset: FormFactorPreset.tabletPortrait,
      location: '/settings/cloudstream/${RepositoryPage.installed}',
      overrides: stage.overrides(
        await testPreferences({PrefKeys.cloudStreamEnabled.name: true}),
      ),
    );
    await tester.pumpAndSettle();
    final page = find.byType(RepositoryPage);
    final before = tester.state(page);
    final row = rowStop(
      cloudTokenOf('gear'),
      group: 'settings-cloudstream-${RepositoryPage.installed}',
    );
    await tester.tap(hubStop('$row.control'));
    await tester.pump();
    final windows = stage.cloudStream.windows;
    expect(windows.asked.single.id, gear);
    // The hub's page lies covered under this one, or stands beside it.
    final under = find.byType(ExtensionHubPage, skipOffstage: false);
    expect(under, findsOneWidget);
    for (final to in const [
      FormFactorPreset.tabletLandscape,
      FormFactorPreset.tabletPortrait,
    ]) {
      tester.view.physicalSize = to.physicalSize;
      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(page, findsOneWidget);
      expect(under, findsOneWidget, reason: to.name);
      expect(windows.cancelled, isEmpty, reason: to.name);
    }
    expect(tester.state(page), isNot(same(before)));
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    "a tablet that turns goes on with the visit to Stremio's add-ons",
    (tester) async {
      const nimbus = StagedAddon('Nimbus');
      const orbit = StagedAddon('Orbit');
      const reef = StagedAddon('Reef');
      final stage = StremioStage(addons: [nimbus, orbit])..lists([reef]);
      await pumpRouterApp(
        tester,
        preset: FormFactorPreset.tabletPortrait,
        location: '/settings/stremio',
        overrides: [
          ...stage.hub.overrides(await testPreferences()),
          ...stage.more,
        ],
      );
      await tester.pumpAndSettle();
      // Its search is there for a few add-ons too.
      await tester.tap(hubStop('$stremioTabs.discover'));
      await tester.pumpAndSettle();
      final page = find.byType(StremioPage);
      await stremioPageOf(tester).remove(nimbus.token);
      await stremioPageOf(tester).install(
        stremioRowsOf(tester).entries
            .singleWhere((one) => one.item.name == 'Reef'),
      );
      await tester.pumpAndSettle();
      Future<void> look(String turned, {required String typed}) async {
        final rows = stremioRowsOf(tester);
        expect(page, findsOneWidget, reason: turned);
        expect(rows.addon(nimbus.token)?.isGone, isTrue, reason: turned);
        expect(rows.added, isNotEmpty, reason: turned);
        expect(stremioStateOf(tester).query, typed, reason: turned);
        expect(
          tester
              .widget<EditableText>(
                find.descendant(of: page, matching: find.byType(EditableText)),
              )
              .controller
              .text,
          typed,
          reason: turned,
        );
      }

      await look('at first', typed: '');
      for (final typed in ['', 'nim']) {
        if (typed.isNotEmpty) {
          await tester.enterText(
            find.descendant(of: page, matching: find.byType(EditableText)),
            typed,
          );
          await tester.pumpAndSettle();
        }
        for (final to in const [
          FormFactorPreset.tabletLandscape,
          FormFactorPreset.tabletPortrait,
        ]) {
          final before = tester.state(page);
          await turn(tester, to);
          await look('${to.name}, "$typed"', typed: typed);
          expect(tester.state(page), isNot(same(before)));
        }
      }
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('another language keeps the page, and what it was scrolled to', (
    tester,
  ) async {
    final locale = ValueNotifier(const Locale('en'));
    addTearDown(locale.dispose);
    final app = await open(
      tester,
      FormFactorPreset.phonePortrait,
      locale: locale,
    );
    await tester.pumpAndSettle();
    final english = AppLocalizationsEn(), hindi = AppLocalizationsHi();
    expect(find.text(english.extInstallAll(40)), findsOneWidget);
    scroll(tester).jumpTo(600);
    await tester.pumpAndSettle();
    locale.value = const Locale('hi');
    await tester.pumpAndSettle();
    expect(under(app), _place);
    expect(find.byType(RepositoryPage), findsOneWidget);
    expect(scroll(tester).pixels, greaterThan(300));
    scroll(tester).jumpTo(0);
    await tester.pumpAndSettle();
    expect(find.text(hindi.extInstallAll(40)), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  // 6C-8's review, 5: the app was put away, and its process ended.
  for (final preset in const [
    FormFactorPreset.phonePortrait,
    FormFactorPreset.desktop,
  ]) {
    testWidgets('a restore brings the page back with its scroll '
        '(${preset.name})', (tester) async {
      final app = await open(tester, preset);
      await tester.pumpAndSettle();
      final place = under(app);
      scroll(tester).jumpTo(600);
      await tester.pumpAndSettle();
      await tester.restartAndRestore();
      await tester.pumpAndSettle();
      expect(under(app), place);
      expect(find.byType(RepositoryPage), findsOneWidget);
      expect(scroll(tester).pixels, 600);
      expect(tester.takeException(), isNull);
    });
  }

  // Where the page stands alone. Beside the repositories it has the search of
  // the whole hub over it.
  for (final preset in const [
    FormFactorPreset.phonePortrait,
    FormFactorPreset.tabletPortrait,
  ]) {
    testWidgets('a restore brings back what was typed in its search, and what '
        'that found (${preset.name})', (tester) async {
      await open(tester, preset);
      await tester.pumpAndSettle();
      final field = find.descendant(
        of: find.byType(RepositoryPage),
        matching: find.byType(EditableText),
      );
      Finder row(String id) =>
          hubStop(rowStop(listedKey('one', id), group: '$hubGroup-$_token'));
      if (field.evaluate().isEmpty) {
        await tester.tap(hubStop('$hubGroup-$_token.find'));
        await tester.pumpAndSettle();
      }
      await tester.enterText(field, 'a031');
      await tester.pumpAndSettle();
      expect(row('a031'), findsOneWidget);
      expect(row('a000'), findsNothing);
      await tester.restartAndRestore();
      await tester.pumpAndSettle();
      expect(tester.widget<EditableText>(field).controller.text, 'a031');
      expect(row('a031'), findsOneWidget);
      expect(row('a000'), findsNothing);
      // One that was emptied stays empty.
      await tester.enterText(field, '');
      await tester.pumpAndSettle();
      expect(row('a000'), findsOneWidget);
      await tester.restartAndRestore();
      await tester.pumpAndSettle();
      expect(row('a000'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  group('the place of all that is installed', () {
    const installed = RepositoryPage.installed;
    final own = rowStop(extensionToken('bay'), group: '$hubGroup-$installed');

    for (final (preset, place) in const [
      (FormFactorPreset.phonePortrait, '/settings/skystream/$installed'),
      (FormFactorPreset.desktop, '/settings?at=skystream/$installed'),
      (FormFactorPreset.tv, '/settings?at=skystream/$installed'),
    ]) {
      testWidgets('opens it directly, and again after a restart '
          '(${preset.name})', (tester) async {
        final app = await open(
          tester,
          preset,
          location: place,
          installed: [installedOf('bay', from: 'two')],
        );
        await tester.pumpAndSettle();
        void look(String when) {
          expect(under(app), place, reason: when);
          expect(find.byType(RepositoryPage), findsOneWidget, reason: when);
          expect(
            tester.widget<RepositoryPage>(find.byType(RepositoryPage)).token,
            installed,
            reason: when,
          );
          // Beside the repositories its row in their list says it too.
          expect(
            find.textContaining('All installed'),
            preset == FormFactorPreset.desktop
                ? findsNWidgets(2)
                : findsOneWidget,
            reason: when,
          );
          expect(hubStop(own), findsOneWidget, reason: when);
          expect(tester.takeException(), isNull);
        }

        look('at first');
        await tester.restartAndRestore();
        await tester.pumpAndSettle();
        look('after a restart');
      });
    }

    for (final (preset, place, hub) in const [
      (
        FormFactorPreset.phonePortrait,
        '/settings/skystream/$installed',
        '/settings/skystream',
      ),
      (
        FormFactorPreset.desktop,
        '/settings?at=skystream/$installed',
        '/settings?at=skystream',
      ),
    ]) {
      testWidgets('is the hub when nothing is installed (${preset.name})', (
        tester,
      ) async {
        final app = await open(tester, preset, location: place);
        await tester.pumpAndSettle();
        // Beside the hub's list stands the first repository then.
        final page = find.byType(RepositoryPage);
        if (preset == FormFactorPreset.desktop) {
          expect(tester.widget<RepositoryPage>(page).token, isNot(installed));
        } else {
          expect(page, findsNothing);
        }
        expect(find.byType(ExtensionHubPage), findsOneWidget);
        expect(under(app), hub);
        expect(tester.takeException(), isNull);
      });
    }
  });

  // The hub lies under the page there.
  testWidgets('on a phone Remove closes the page to the hub under it', (
    tester,
  ) async {
    final app = await open(tester, FormFactorPreset.phonePortrait);
    await tester.pumpAndSettle();
    expect(find.byType(RepositoryPage), findsOneWidget);
    await tester.tap(hubStop('settings-skystream-$_token.options'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Remove'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(NfButton, 'Remove').last);
    await tester.pumpAndSettle();
    expect(find.byType(RepositoryPage), findsNothing);
    expect(find.byType(ExtensionHubPage), findsOneWidget);
    expect(under(app), '/settings/skystream');
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'on a phone Back from it opens no keyboard, though the search had '
    'the focus before',
    (tester) async {
      final app = await open(
        tester,
        FormFactorPreset.phonePortrait,
        location: '/settings/skystream',
      );
      await tester.pumpAndSettle();
      await tester.tap(hubStop('$hubGroup.find'));
      await tester.pumpAndSettle();
      expect(tester.testTextInput.isVisible, isTrue);
      // Android closes the keyboard, and the field keeps its focus.
      tester.testTextInput.hide();
      await tester.pumpAndSettle();
      await tester.ensureVisible(hubStop(rowStop(_token)));
      await tester.pumpAndSettle();
      await tester.tap(hubStop(rowStop(_token)));
      await tester.pumpAndSettle();
      expect(find.byType(RepositoryPage), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(RepositoryPage), findsNothing);
      expect(under(app), '/settings/skystream');
      expect(tester.testTextInput.isVisible, isFalse);
      expect(tester.takeException(), isNull);
    },
  );
}
