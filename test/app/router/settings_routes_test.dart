// Settings' list and its pages over the real router (plan 6A, Task 6A-4): how a
// page is reached and what Back returns to, after the app was closed in the
// background too; that each place is a page of its own; where an address that
// leads nowhere ends (R2); that nothing makes the tree before Settings opens;
// where a TV's focus goes when what lay over Settings closes; and that a new
// language finds the page, its scroll and its focus where they were. What the
// pages show is test/features/settings/'s, and so is what two panes do.
import 'dart:async' show unawaited;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart' show FocusGroup, FocusStop, NfRow;
import 'package:sky_core/sky_core.dart'
    show
        AppDestination,
        DeviceFacts,
        MultimediaItem,
        PlayerLaunch,
        SettingsPage,
        StremioTitle;
import 'package:sky_test/sky_test.dart'
    show FormFactorPreset, expectFocus, focusedStopId, press;
import 'package:skystream/app/router/settings_location.dart'
    show settingsPlaceIn;
import 'package:skystream/app/settings/settings_tree_provider.dart';
import 'package:skystream/app/shell/app_shell.dart';
import 'package:skystream/app/shell/tab_memory.dart' show TabPage;
import 'package:skystream/common/data/data_providers.dart'
    show preferencesProvider;
import 'package:skystream/common/l10n/app_locale.dart' show appLocaleProvider;
import 'package:skystream/common/navigation/app_navigator_provider.dart';
import 'package:skystream/common/settings/settings.dart';
import 'package:skystream/features/settings/presentation/settings_page_view.dart';
import 'package:skystream/features/settings/settings.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';
import 'package:skystream/l10n/generated/app_localizations_en.dart';

import '../../features/extensions/support/stremio_stage.dart';
import '../../support/builds.dart';
import '../../support/pump_router_app.dart';
import '../../support/settings_fakes.dart';
import '../support/test_preferences.dart';

final _l10n = AppLocalizationsEn();

/// Debrid's row on Accounts.
const String _debridStop = 'settings-accounts.debrid';

/// Fourteen sections, more than any screen here holds. The eighth, `h`, has
/// forty rows and a page `deep` between them, which has forty of its own and a
/// page `deeper`. The page `off-tv` of the ninth is on no TV.
final _tree = SettingsTree([
  [
    for (final id in ['a', 'b', 'c', 'd', 'e', 'f', 'g'])
      fakeSection(id, fakeRows(id, 40)),
  ],
  [
    fakeSection('h', [
      ...fakeRows('h', 20),
      fakePageRow(
        'h',
        fakePage('deep', [
          ...fakeRows('h', 20, from: 100),
          fakePageRow('h', fakePage('deeper', fakeRows('h', 3, from: 200))),
          ...fakeRows('h', 20, from: 120),
        ]),
      ),
      ...fakeRows('h', 20, from: 20),
    ]),
    fakeSection('i', [
      ...fakeRows('i', 40),
      fakePageRow(
        'i',
        fakePage('off-tv', fakeRows('i', 3, from: 100)),
        shownWhen: offTv,
      ),
    ]),
    for (final id in ['j', 'k', 'l', 'm', 'n'])
      fakeSection(id, fakeRows(id, 40)),
  ],
]);

final _overTree = settingsTreeProvider.overrideWithValue(_tree);

/// The scroll view of the page whose focus group is [group].
Finder _scrollOf(String group) => find.descendant(
  of: find.byWidgetPredicate(
    (widget) => widget is FocusGroup && widget.id == group,
    description: 'the focus group $group',
  ),
  matching: find.byType(Scrollable),
);

double _offsetOf(WidgetTester tester, String group) =>
    tester.state<ScrollableState>(_scrollOf(group)).position.pixels;

/// Drags the page [group] up by [by].
Future<void> _scroll(WidgetTester tester, String group, double by) async {
  await tester.drag(_scrollOf(group), Offset(0, -by));
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, String title) async {
  await tester.tap(find.widgetWithText(NfRow, title));
  await tester.pumpAndSettle();
}

Future<void> _press(WidgetTester tester, String keys) async {
  await press(tester, keys);
  await tester.pumpAndSettle();
}

/// The place in Settings that [app] is at, in whichever way its location spells
/// it.
String _placeOf(RouterHarness app) =>
    '${settingsPlaceIn(app.router.state.uri)}';

/// Whether the row [stop] is on the screen, all of it.
void _expectInSight(WidgetTester tester, String stop) {
  final box = tester.getRect(
    find.byWidgetPredicate(
      (widget) => widget is FocusStop && widget.id == stop,
    ),
  );
  final view =
      Offset.zero & tester.view.physicalSize / tester.view.devicePixelRatio;
  expect(box.top, greaterThanOrEqualTo(view.top), reason: '$stop at $box');
  expect(box.bottom, lessThanOrEqualTo(view.bottom), reason: '$stop at $box');
}

void main() {
  // "Go to Extensions" on Home and in Search (contract 3). It is over the app's
  // own sections, since other ones stand above the extensions'.
  for (final (preset, scale) in [
    (FormFactorPreset.phonePortrait, 1.0),
    (FormFactorPreset.phonePortrait, 2.0),
    (FormFactorPreset.phoneLandscape, 1.0),
  ]) {
    testWidgets(
      'one pane opened for the extensions has them in sight, wherever '
      'its list was, and leaves the list alone from then on: $preset, text x '
      '$scale',
      (tester) async {
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        final app = await pumpRouterApp(tester, preset: preset);
        final navigator = app.container.read(appNavigatorProvider);
        Future<void> open(SettingsPage page) async {
          navigator.openSettings(page);
          await tester.pumpAndSettle();
        }

        void expectInSight(String reason) {
          expect(
            find.widgetWithText(NfRow, _l10n.settingsSkystream).hitTestable(),
            findsOneWidget,
            reason: reason,
          );
          final caption = tester.getRect(find.text('Extensions'));
          expect(caption.top, greaterThan(0), reason: reason);
        }

        double offset() => _offsetOf(tester, 'settings-list');

        await open(SettingsPage.extensions);
        expectInSight('at first');
        final there = offset();

        // A list that somebody left at its top, and one left at its end.
        for (final by in [const Offset(0, 5000), const Offset(0, -5000)]) {
          await tester.drag(_scrollOf('settings-list'), by);
          await tester.pumpAndSettle();
          navigator.goTab(AppDestination.home);
          await tester.pumpAndSettle();
          await open(SettingsPage.extensions);
          expectInSight('after $by');
          expect(offset(), there);
        }

        // From a page that lies over the list.
        await open(SettingsPage.stremio);
        await open(SettingsPage.extensions);
        expect(app.location, '/settings');
        expectInSight('from a page');

        // The tab alone, and "Settings" alone, find the list where it was left.
        await tester.drag(_scrollOf('settings-list'), const Offset(0, 5000));
        await tester.pumpAndSettle();
        final left = offset();
        navigator.goTab(AppDestination.home);
        await tester.pumpAndSettle();
        navigator.goTab(AppDestination.settings);
        await tester.pumpAndSettle();
        expect(offset(), left);
        navigator.goTab(AppDestination.home);
        await tester.pumpAndSettle();
        await open(SettingsPage.root);
        expect(offset(), left);
      },
    );
  }

  // The title page sends somebody there whose debrid code is refused (plan 6G,
  // R16).
  for (final preset in FormFactorPreset.values) {
    testWidgets("Accounts opens with debrid's row in sight, the last of the "
        'page: $preset', (tester) async {
      final stage = StremioStage();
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
      app.container
          .read(appNavigatorProvider)
          .openSettings(SettingsPage.accountsDebrid);
      // The day's check runs on, so the page never settles.
      for (var i = 0; i < 12; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(_placeOf(app), 'accounts');
      _expectInSight(tester, _debridStop);
      if (preset.isTv) expectFocus(_debridStop);
    });
  }

  testWidgets('one pane opened for the extensions by a key puts the focus on '
      'the first of them, and the next key goes on from there', (tester) async {
    final app = await pumpRouterApp(tester);
    await press(tester, 'D');
    app.container
        .read(appNavigatorProvider)
        .openSettings(SettingsPage.extensions);
    await tester.pumpAndSettle();
    expectFocus('settings-list.skystream');
    final there = _offsetOf(tester, 'settings-list');
    await press(tester, 'D');
    await tester.pumpAndSettle();
    expectFocus('settings-list.cloudstream');
    expect(_offsetOf(tester, 'settings-list'), greaterThanOrEqualTo(there));
  });

  for (final closed in [false, true]) {
    final after = closed ? ', after the app was closed in the background' : '';

    testWidgets('Back returns to where a page was opened from, one page at a '
        'time$after', (tester) async {
      final app = await pumpRouterApp(
        tester,
        location: '/settings',
        overrides: [_overTree],
      );
      await _scroll(tester, 'settings-list', 300);
      final list = _offsetOf(tester, 'settings-list');
      await _tap(tester, 'h');
      expect(app.location, '/settings/h');
      await _scroll(tester, 'settings-h', 1000);
      final page = _offsetOf(tester, 'settings-h');
      await _tap(tester, 'deep');
      expect(app.location, '/settings/h/deep');
      await _scroll(tester, 'settings-h-deep', 1000);
      final deep = _offsetOf(tester, 'settings-h-deep');
      await _tap(tester, 'deeper');
      expect(app.location, '/settings/h/deep/deeper');
      expect([list, page, deep], everyElement(greaterThan(100)));

      if (closed) await tester.restartAndRestore();
      await tester.pumpAndSettle();
      expect(app.location, '/settings/h/deep/deeper');

      await _press(tester, 'B');
      expect(app.location, '/settings/h/deep');
      expect(_offsetOf(tester, 'settings-h-deep'), deep);
      await _press(tester, 'B');
      expect(app.location, '/settings/h');
      expect(_offsetOf(tester, 'settings-h'), page);
      await _press(tester, 'B');
      expect(app.location, '/settings');
      expect(_offsetOf(tester, 'settings-list'), list);
    });

    testWidgets('on a TV Back returns to the row a page was opened from, and '
        'from there to its section$after', (tester) async {
      final app = await pumpRouterApp(
        tester,
        preset: FormFactorPreset.tv,
        location: '/settings',
        overrides: [_overTree],
      );
      expectFocus('settings-list.a');
      await press(tester, 'D' * 7);
      expectFocus('settings-list.h');
      await _press(tester, 'O');
      expect(_placeOf(app), 'h');
      expectFocus('settings-h.row-0');
      await press(tester, 'D' * 20);
      expectFocus('settings-h.deep');
      await _press(tester, 'O');
      expect(_placeOf(app), 'h/deep');
      expectFocus('settings-h-deep.row-100');

      if (closed) {
        await tester.restartAndRestore();
        await tester.pumpAndSettle();
        expect(_placeOf(app), 'h/deep');
        // The app starts anew: on the section, from where → leads into its page.
        expectFocus('settings-list.h');
        await _press(tester, 'R');
        expectFocus('settings-h-deep.row-100');
      }

      await _press(tester, 'B');
      expect(_placeOf(app), 'h');
      // After a restart the page is at its top, and the row that opened the other
      // one isn't on the screen.
      final row = closed ? 'settings-h.row-0' : 'settings-h.deep';
      expectFocus(row);
      _expectInSight(tester, row);
      await _press(tester, 'B');
      expect(_placeOf(app), 'h');
      expectFocus('settings-list.h');
      _expectInSight(tester, 'settings-list.h');
    });
  }

  // In one pane a page lies over the one before, and on a TV it takes its place
  // beside the list, so there the page that Back leads to is built again.
  for (final preset in const [
    FormFactorPreset.phonePortrait,
    FormFactorPreset.tv,
  ]) {
    testWidgets('a page that opens or closes builds no row of the others '
        '(${preset.name})', (tester) async {
      final app = await pumpRouterApp(
        tester,
        preset: preset,
        location: '/settings/h',
        overrides: [_overTree],
      );

      Future<List<String>> rowsBuiltBy(Future<void> Function() change) async =>
          [
            for (final widget in await builtBy(tester, change))
              if (widget is NfRow) widget.title,
          ];
      // The rows of `h` are numbered from 0 on, and those of `deep` from 100 on.
      final onDeep = RegExp(r'^(h row 1\d\d|deeper)$');
      final opening = await rowsBuiltBy(
        () async => app.router.go('/settings/h/deep'),
      );
      expect(app.location, startsWith('/settings'));
      expect(opening, isNotEmpty);
      expect(opening.where((title) => !onDeep.hasMatch(title)), isEmpty);

      // On a TV the focus is in the list, and Back closes a page from inside it.
      final tv = preset == FormFactorPreset.tv;
      if (tv) await press(tester, 'R');
      final closing = await rowsBuiltBy(() => press(tester, 'B'));
      expect('${app.router.state.uri}', tv ? '/settings?at=h' : '/settings/h');
      expect(closing.where(onDeep.hasMatch), isEmpty);
      expect(closing, tv ? isNotEmpty : isEmpty);
    });
  }

  testWidgets('each place is a page of its own: another section starts at its '
      'top, and on a TV on its first row', (tester) async {
    LocalKey pageKey() => tester.widget<TabPage>(find.byType(TabPage)).pageKey;

    final app = await pumpRouterApp(
      tester,
      location: '/settings/b',
      overrides: [_overTree],
    );
    await _scroll(tester, 'settings-b', 500);
    expect(_offsetOf(tester, 'settings-b'), greaterThan(100));
    final first = pageKey();
    // As a link does it, from one page straight to another.
    app.router.go('/settings/c');
    await tester.pumpAndSettle();
    expect(_offsetOf(tester, 'settings-c'), 0);
    expect(pageKey(), isNot(first));

    final tv = await pumpRouterApp(
      tester,
      preset: FormFactorPreset.tv,
      location: '/settings/b',
      overrides: [_overTree],
    );
    await press(tester, 'RDDD');
    expectFocus('settings-b.row-3');
    tv.router.go('/settings/c');
    await tester.pumpAndSettle();
    expectFocus('settings-c.row-0');
  });

  testWidgets('a page keeps its scroll, and on a TV its row, while another tab '
      'shows', (tester) async {
    final app = await pumpRouterApp(
      tester,
      location: '/settings/b',
      overrides: [_overTree],
    );
    await _scroll(tester, 'settings-b', 500);
    final offset = _offsetOf(tester, 'settings-b');
    app.container.read(appNavigatorProvider).goTab(AppDestination.library);
    await tester.pumpAndSettle();
    app.container.read(appNavigatorProvider).goTab(AppDestination.settings);
    await tester.pumpAndSettle();
    expect(app.location, '/settings/b');
    expect(_offsetOf(tester, 'settings-b'), offset);

    final tv = await pumpRouterApp(
      tester,
      preset: FormFactorPreset.tv,
      location: '/settings/b',
      overrides: [_overTree],
    );
    await press(tester, 'R${'D' * 15}');
    tv.container.read(appNavigatorProvider).goTab(AppDestination.library);
    await tester.pumpAndSettle();
    tv.container.read(appNavigatorProvider).goTab(AppDestination.settings);
    await tester.pumpAndSettle();
    expect(_placeOf(tv), 'b');
    expectFocus('settings-b.row-15');
    _expectInSight(tester, 'settings-b.row-15');
  });

  testWidgets('Settings pressed again in the navigation, while it is showing, '
      'goes to the list', (tester) async {
    final app = await pumpRouterApp(
      tester,
      location: '/settings/h/deep',
      overrides: [_overTree],
    );
    app.container.read(appNavigatorProvider).goTab(AppDestination.settings);
    await tester.pumpAndSettle();
    expect(app.location, '/settings');
    expect(find.byType(SettingsScreen), findsOneWidget);
    expect(find.byType(SettingsPlacePage, skipOffstage: false), findsNothing);
  });

  group(
    'an address that leads nowhere opens the nearest page that is there',
    () {
      const leads = {
        '/settings/nothing': '/settings',
        '/settings/H': '/settings',
        '/settings/%FF': '/settings',
        '/settings/h/nothing': '/settings/h',
        '/settings/h/deep/%FF': '/settings/h/deep',
        '/settings/h/deep/deeper/more': '/settings/h/deep/deeper',
      };

      testWidgets('while the app runs', (tester) async {
        final app = await pumpRouterApp(tester, overrides: [_overTree]);
        for (final MapEntry(key: address, value: to) in leads.entries) {
          app.router.go(address);
          await tester.pumpAndSettle();
          expect(app.location, to, reason: address);
          app.router.go('/library');
          await tester.pumpAndSettle();
        }
      });

      testWidgets('and as the app starts, with the pages above it under it', (
        tester,
      ) async {
        for (final MapEntry(key: address, value: to) in leads.entries) {
          final app = await pumpRouterApp(
            tester,
            location: 'skystreamapp://open$address',
            overrides: [_overTree],
          );
          expect(app.location, to, reason: address);
          for (
            var above = to;
            above != '/settings';
            above = above.substring(0, above.lastIndexOf('/'))
          ) {
            expect(app.location, above, reason: address);
            await _press(tester, 'B');
          }
          expect(app.location, '/settings', reason: address);
          await tester.pumpWidget(const SizedBox());
        }
      });

      testWidgets(
        'on this device: a page that a TV has no row for opens the one '
        'above it there',
        (tester) async {
          for (final (preset, to) in [
            (FormFactorPreset.phonePortrait, 'i/off-tv'),
            (FormFactorPreset.desktop, 'i/off-tv'),
            (FormFactorPreset.tv, 'i'),
          ]) {
            final app = await pumpRouterApp(
              tester,
              preset: preset,
              location: '/settings/i/off-tv',
              overrides: [_overTree],
            );
            expect(
              '${settingsPlaceIn(app.router.state.uri)}',
              to,
              reason: preset.name,
            );
            await tester.pumpWidget(const SizedBox());
          }
        },
      );
    },
  );

  testWidgets('nothing asks for the tree before Settings opens', (
    tester,
  ) async {
    var made = 0;
    final app = await pumpRouterApp(
      tester,
      overrides: [
        settingsTreeProvider.overrideWith((ref) {
          made++;
          return _tree;
        }),
      ],
    );
    for (final elsewhere in ['/explore', '/search', '/library', '/home']) {
      app.router.go(elsewhere);
      await tester.pumpAndSettle();
      expect(app.location, elsewhere);
    }
    expect(made, 0);
    app.container.read(appNavigatorProvider).goTab(AppDestination.settings);
    await tester.pumpAndSettle();
    expect(made, 1);
  });

  // The shell gives the focus back (`TvShellFocus`), whatever it was on.
  group('on a TV the focus stays in the page', () {
    /// Settings with the focus on the first row of `b`.
    Future<RouterHarness> page(WidgetTester tester) async {
      final app = await pumpRouterApp(
        tester,
        preset: FormFactorPreset.tv,
        location: '/settings/b',
        overrides: [_overTree],
      );
      await press(tester, 'R');
      expectFocus('settings-b.row-0');
      return app;
    }

    final launch = PlayerLaunch(
      item: MultimediaItem(title: 'Clip', url: 'u', posterUrl: ''),
      videoUrl: 'v',
    );

    testWidgets('when the player closes, on the row it was on', (tester) async {
      final app = await page(tester);
      await press(tester, 'DD');
      unawaited(app.container.read(appNavigatorProvider).openPlayer(launch));
      await tester.pumpAndSettle();
      expectFocus('player-probe');
      await _press(tester, 'B');
      expectFocus('settings-b.row-2');
    });

    testWidgets('when a dialog closes, on the row it was on', (tester) async {
      await page(tester);
      await press(tester, 'DD');
      final navigator = Navigator.of(
        tester.element(find.byType(AppShell)),
        rootNavigator: true,
      );
      unawaited(
        navigator.push(
          RawDialogRoute<void>(
            pageBuilder: (context, _, _) => const SizedBox.expand(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(focusedStopId(), isNull);
      navigator.pop();
      await tester.pumpAndSettle();
      expectFocus('settings-b.row-2');
    });

    testWidgets(
      'when a title page over the tabs closes, on the row it was on',
      (tester) async {
        final app = await page(tester);
        await press(tester, 'DD');
        unawaited(
          app.container
              .read(appNavigatorProvider)
              .openTitle(const StremioTitle('movie', 'tt1')),
        );
        await tester.pumpAndSettle();
        expect(app.location, '/title');
        await _press(tester, 'B');
        expectFocus('settings-b.row-2');
      },
    );

    testWidgets('unless the app comes back with the player that was over it, '
        'which closes by itself: then it is on its section', (tester) async {
      final app = await page(tester);
      unawaited(app.container.read(appNavigatorProvider).openPlayer(launch));
      await tester.pumpAndSettle();
      await tester.restartAndRestore();
      await tester.pumpAndSettle();
      expect(_placeOf(app), 'b');
      expectFocus('settings-list.b');
    });
  });

  // The whole app is built again under the open page: as on a device, where
  // `MaterialApp` takes its locale from `appLocaleProvider`.
  group('a language picked in Settings', () {
    /// The language's row with rows round it, on a page that scrolls.
    final tree = SettingsTree([
      [
        fakeSection('long', [
          ...fakeRows('long', 20),
          languageRow,
          ...fakeRows('long', 20, from: 20),
        ]),
      ],
    ]);
    int optionOf(String tag) =>
        1 +
        AppLocalizations.supportedLocales.indexWhere(
          (locale) => locale.toLanguageTag() == tag,
        );

    Future<RouterHarness> open(
      WidgetTester tester,
      FormFactorPreset preset,
    ) async {
      final locale = ValueNotifier(const Locale('en'));
      addTearDown(locale.dispose);
      final prefs = await testPreferences({'language': 'en'});
      final app = await pumpRouterApp(
        tester,
        preset: preset,
        location: '/settings/long',
        locale: locale,
        overrides: [
          settingsTreeProvider.overrideWithValue(tree),
          preferencesProvider.overrideWithValue(prefs),
        ],
      );
      app.container.listen(appLocaleProvider, (_, now) => locale.value = now);
      return app;
    }

    TextDirection direction(WidgetTester tester) =>
        Directionality.of(tester.element(find.byType(SettingsPageView)));

    testWidgets('finds the page, its scroll and the focus where they were, on '
        'a TV', (tester) async {
      await open(tester, FormFactorPreset.tv);
      await press(tester, 'R${'D' * 20}');
      expectFocus('settings-long.language');
      final page = tester.element(find.byType(SettingsPageView));
      final offset = _offsetOf(tester, 'settings-long');
      expect(offset, greaterThan(100));

      for (final (tag, of) in [
        ('ar', TextDirection.rtl),
        ('ur', TextDirection.rtl),
        ('en', TextDirection.ltr),
      ]) {
        await _press(tester, 'O');
        final at = int.parse(focusedStopId()!.split('.').last);
        final to = optionOf(tag);
        await _press(tester, (to > at ? 'D' : 'U') * (to - at).abs());
        expectFocus('picker.$to');
        await _press(tester, 'O');

        expect(direction(tester), of, reason: tag);
        expect(
          find.text(lookupAppLocalizations(Locale(tag)).language),
          findsOneWidget,
          reason: tag,
        );
        expect(tester.element(find.byType(SettingsPageView)), same(page));
        expect(_offsetOf(tester, 'settings-long'), offset, reason: tag);
        expectFocus('settings-long.language');
        // The arrows go on from there.
        await press(tester, 'D');
        expectFocus('settings-long.row-20');
        await press(tester, 'U');
        expectFocus('settings-long.language');
      }
    });

    testWidgets(
      'holds once the picker has left the screen: nothing turns round '
      'while it closes',
      (tester) async {
        final picker = find.byWidgetPredicate(
          (widget) => widget is FocusGroup && widget.id == 'picker',
          description: 'the picker',
        );
        await open(tester, FormFactorPreset.tv);
        await press(tester, 'R${'D' * 20}');
        await _press(tester, 'O');
        final at = int.parse(focusedStopId()!.split('.').last);
        final to = optionOf('ar');
        await _press(tester, (to > at ? 'D' : 'U') * (to - at).abs());
        await press(tester, 'O');

        var frames = 0;
        while (picker.evaluate().isNotEmpty) {
          expect(direction(tester), TextDirection.ltr, reason: 'frame $frames');
          frames++;
          await tester.pump(const Duration(milliseconds: 16));
        }
        // The panel does take its time to go.
        expect(frames, greaterThan(3));
        await tester.pumpAndSettle();
        expect(direction(tester), TextDirection.rtl);
      },
    );

    testWidgets('finds the page and its scroll where they were, on a phone', (
      tester,
    ) async {
      await open(tester, FormFactorPreset.phonePortrait);
      await _scroll(tester, 'settings-long', 900);
      final page = tester.element(find.byType(SettingsPlacePage));
      final offset = _offsetOf(tester, 'settings-long');
      await _tap(tester, 'Language');
      final arabic = lookupAppLocalizations(const Locale('ar'));
      await tester.scrollUntilVisible(
        find.text(arabic.languageName),
        -200,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.tap(find.text(arabic.languageName));
      await tester.pumpAndSettle();

      expect(direction(tester), TextDirection.rtl);
      expect(find.text(arabic.language), findsOneWidget);
      expect(tester.element(find.byType(SettingsPlacePage)), same(page));
      expect(_offsetOf(tester, 'settings-long'), offset);
    });
  });
}
