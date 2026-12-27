// One place in Settings and its two spellings, over the real router (plan 6A,
// Task 6A-6, R1 and R3): a window that is turned or resized keeps the place that
// was open, whatever lies over Settings meanwhile, and a link, a tab switch and
// an app that comes back land in the layout they find. The addresses alone are
// settings_location_test.dart's, and what the panes show and do is
// settings_panes_route_test.dart's.
import 'dart:async' show unawaited;

import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart'
    show
        NfDialogSurface,
        NfMenuRow,
        NfPopoverSurface,
        NfRow,
        NfTextField,
        NfTopPill;
import 'package:sky_core/sky_core.dart'
    show
        AppDestination,
        MultimediaItem,
        PlayerLaunch,
        SettingsPage,
        StremioTitle;
import 'package:sky_data/sky_data.dart' show PrefKeys;
import 'package:sky_test/sky_test.dart'
    show FormFactorPreset, expectFocus, press;
import 'package:skystream/app/settings/settings_tree_provider.dart';
import 'package:skystream/app/shell/app_shell.dart';
import 'package:skystream/common/data/data_providers.dart'
    show preferencesProvider;
import 'package:skystream/common/navigation/app_navigator_provider.dart';
import 'package:skystream/common/settings/settings.dart';
import 'package:skystream/features/settings/presentation/settings_page_view.dart';
import 'package:skystream/features/settings/presentation/settings_panes.dart'
    show settingsRest;
import 'package:skystream/features/settings/presentation/settings_search_field.dart'
    show SettingsSearchButton;
import 'package:skystream/features/settings/settings.dart';
import 'package:skystream/features/title/title.dart' show TitleScreen;
import 'package:skystream/l10n/generated/app_localizations_en.dart';

import '../../support/link_reports.dart';
import '../../support/player_probe.dart';
import '../../support/pump_router_app.dart';
import '../../support/settings_fakes.dart';

final _l10n = AppLocalizationsEn();

const _portrait = FormFactorPreset.tabletPortrait;
const _landscape = FormFactorPreset.tabletLandscape;

/// General has two of its own rows, a short list and a long one. `a` has a page
/// `deep`, and that has a page `deeper`.
final _tree = SettingsTree([
  [
    fakeSection('general', [defaultHomeScreenRow, languageRow]),
    fakeSection('a', [
      ...fakeRows('a', 3),
      fakePageRow(
        'a',
        fakePage('deep', [
          ...fakeRows('a', 3, from: 100),
          fakePageRow('a', fakePage('deeper', fakeRows('a', 3, from: 200))),
        ]),
      ),
    ]),
  ],
]);

final _overTree = settingsTreeProvider.overrideWithValue(_tree);

final _launch = PlayerLaunch(
  item: MultimediaItem(title: 'Clip', url: 'u', posterUrl: ''),
  videoUrl: 'v',
);

Future<RouterHarness> _pump(
  WidgetTester tester,
  FormFactorPreset preset,
  String location,
) => pumpRouterApp(
  tester,
  preset: preset,
  location: location,
  overrides: [_overTree],
);

/// The location in force, under whatever was pushed over it.
String _under(RouterHarness app) =>
    '${app.router.routerDelegate.currentConfiguration.uri}';

/// Gives the window [to]'s size, as a turn does or a mouse at its corner.
Future<void> _turn(WidgetTester tester, FormFactorPreset to) async {
  tester.view.physicalSize = to.physicalSize;
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, String title) async {
  await tester.tap(find.widgetWithText(NfRow, title));
  await tester.pumpAndSettle();
}

/// The place whose page is on top in one pane.
String _shownPage(WidgetTester tester) => tester
    .widget<SettingsPlacePage>(find.byType(SettingsPlacePage))
    .place
    .toString();

void main() {
  testWidgets('a tablet turned two pages deep keeps the page, and Back leads '
      'from it page by page', (tester) async {
    final app = await _pump(tester, _portrait, '/settings/a/deep/deeper');
    expect(_shownPage(tester), 'a/deep/deeper');
    expect(find.byType(NfTopPill), findsNothing);

    await _turn(tester, _landscape);
    expect(_under(app), '/settings?at=a/deep/deeper');
    // One page, at the tab's own path, so the navigation is there.
    expect(find.byType(NfTopPill), findsOneWidget);

    await _turn(tester, _portrait);
    expect(_under(app), '/settings/a/deep/deeper');
    expect(_shownPage(tester), 'a/deep/deeper');
    for (final above in ['/settings/a/deep', '/settings/a', '/settings']) {
      await press(tester, 'B');
      await tester.pumpAndSettle();
      expect(_under(app), above);
    }
  });

  testWidgets('a window dragged across the width for two panes and back goes '
      'to the other spelling once each time, and never in between', (
    tester,
  ) async {
    final app = await _pump(
      tester,
      FormFactorPreset.desktop,
      '/settings?at=a/deep',
    );
    final went = <String>[];
    final information = app.router.routeInformationProvider;
    void note() => went.add('${information.value.uri}');
    information.addListener(note);
    addTearDown(() => information.removeListener(note));
    for (final width in [1200.0, 840.0, 839.0, 700.0, 600.0]) {
      tester.view.physicalSize = Size(width, 900);
      await tester.pumpAndSettle();
    }
    expect(went, ['/settings/a/deep']);
    for (final width in [700.0, 839.0, 840.0, 1440.0]) {
      tester.view.physicalSize = Size(width, 900);
      await tester.pumpAndSettle();
    }
    expect(went, ['/settings/a/deep', '/settings?at=a/deep']);
  });

  testWidgets('one pane forgets where the keys rested in two: the page opened '
      'last shows as the window grows again', (tester) async {
    final app = await _pump(tester, _landscape, '/settings?at=a/deep');
    String beside() => tester
        .widget<SettingsPageView>(find.byType(SettingsPageView))
        .place
        .toString();
    await press(tester, 'DU');
    await tester.pump(settingsRest);
    await tester.pumpAndSettle();
    expect(beside(), 'general');

    await _turn(tester, _portrait);
    expect(_shownPage(tester), 'a/deep');
    await _turn(tester, _landscape);
    expect((_under(app), beside()), ('/settings?at=a/deep', 'a/deep'));
  });

  group('where a page is scrolled to', () {
    // `long` is higher than any window, and so is the page that its row opens.
    final tree = SettingsTree([
      [
        fakeSection('other', fakeRows('other', 40)),
        fakeSection('long', [
          fakePageRow(
            'long',
            fakePage('deep', fakeRows('long', 40, from: 100)),
          ),
          ...fakeRows('long', 40),
        ]),
      ],
    ]);

    Future<RouterHarness> pump(
      WidgetTester tester,
      FormFactorPreset preset,
      String location,
    ) => pumpRouterApp(
      tester,
      preset: preset,
      location: location,
      overrides: [settingsTreeProvider.overrideWithValue(tree)],
    );

    ScrollPosition positionOf(WidgetTester tester, String page) => tester
        .state<ScrollableState>(
          find.descendant(
            of: find.byWidgetPredicate(
              (widget) =>
                  widget is SettingsPageView && '${widget.place}' == page,
            ),
            matching: find.byType(Scrollable),
          ),
        )
        .position;

    Future<void> scroll(WidgetTester tester, String page, double by) async {
      await tester.drag(
        find.descendant(
          of: find.byWidgetPredicate(
            (widget) => widget is SettingsPageView && '${widget.place}' == page,
          ),
          matching: find.byType(Scrollable),
        ),
        Offset(0, -by),
      );
      await tester.pumpAndSettle();
      expect(positionOf(tester, page).pixels, greaterThan(by / 2));
    }

    testWidgets('stays through a turn, there and back, and so does that of the '
        'page it was opened from', (tester) async {
      final app = await pump(tester, _portrait, '/settings/long');
      await scroll(tester, 'long', 100);
      final long = positionOf(tester, 'long').pixels;
      app.router.go('/settings/long/deep');
      await tester.pumpAndSettle();
      await scroll(tester, 'long/deep', 400);
      final deep = positionOf(tester, 'long/deep').pixels;

      await _turn(tester, _landscape);
      expect(_under(app), '/settings?at=long/deep');
      expect(positionOf(tester, 'long/deep').pixels, deep);
      await _turn(tester, _portrait);
      expect(_under(app), '/settings/long/deep');
      expect(positionOf(tester, 'long/deep').pixels, deep);

      await _turn(tester, _landscape);
      await press(tester, 'B');
      await tester.pumpAndSettle();
      expect(_under(app), '/settings?at=long');
      expect(positionOf(tester, 'long').pixels, long);
    });

    testWidgets('stays when the tablet is turned while another tab shows', (
      tester,
    ) async {
      final app = await pump(tester, _portrait, '/settings/long');
      await scroll(tester, 'long', 300);
      final kept = positionOf(tester, 'long').pixels;
      final navigator = app.container.read(appNavigatorProvider);
      for (final to in [_landscape, _portrait]) {
        navigator.goTab(AppDestination.library);
        await tester.pumpAndSettle();
        await _turn(tester, to);
        navigator.goTab(AppDestination.settings);
        await tester.pumpAndSettle();
        expect(positionOf(tester, 'long').pixels, kept, reason: to.name);
      }
    });

    for (final (layout, spelt) in [
      (_portrait, (String place) => '/settings/$place'),
      (_landscape, (String place) => '/settings?at=$place'),
    ]) {
      testWidgets('goes with the page that Back closes: opened again it starts '
          'at its top, in either layout (closed in ${layout.name})', (
        tester,
      ) async {
        final app = await pump(tester, layout, spelt('long/deep'));
        await scroll(tester, 'long/deep', 300);
        final other = layout == _portrait ? _landscape : _portrait;
        await _turn(tester, other);
        await _turn(tester, layout);
        expect(positionOf(tester, 'long/deep').pixels, greaterThan(150));
        await press(tester, 'B');
        await tester.pumpAndSettle();
        expect(_under(app), spelt('long'));

        app.router.go(spelt('long/deep'));
        await tester.pumpAndSettle();
        expect(positionOf(tester, 'long/deep').pixels, 0);
        await _turn(tester, other);
        expect(positionOf(tester, 'long/deep').pixels, 0);
      });
    }

    testWidgets('goes with a section that one pane closes, for two panes too', (
      tester,
    ) async {
      final app = await pump(tester, _portrait, '/settings/long');
      await scroll(tester, 'long', 300);
      await press(tester, 'B');
      await tester.pumpAndSettle();
      expect(_under(app), '/settings');
      await _turn(tester, _landscape);
      app.router.go('/settings?at=long');
      await tester.pumpAndSettle();
      expect(positionOf(tester, 'long').pixels, 0);
    });

    // A page shows beside the list before it is the place, and the window may
    // change its size meanwhile.
    for (final (what, location, keys, page) in [
      ('the first section, which no location names', '/settings', '', 'other'),
      ('a section the keys rest on', '/settings?at=other', 'DD', 'long'),
    ]) {
      testWidgets('is that of $what, once somebody works on its page', (
        tester,
      ) async {
        final app = await pump(tester, _landscape, location);
        if (keys.isNotEmpty) {
          await press(tester, keys);
          await tester.pump(settingsRest);
          await tester.pumpAndSettle();
        }
        expect(_under(app), location);
        final size = tester.view.physicalSize;
        tester.view.physicalSize = Size(size.width - 40, size.height);
        await tester.pumpAndSettle();

        await scroll(tester, page, 300);
        final kept = positionOf(tester, page).pixels;
        expect(_under(app), '/settings?at=$page');
        await _turn(tester, _portrait);
        expect(_under(app), '/settings/$page');
        expect(positionOf(tester, page).pixels, kept);
      });
    }

    for (final (from, to, before) in [
      (_portrait, _landscape, '/settings/long/deep'),
      (_landscape, _portrait, '/settings?at=long/deep'),
    ]) {
      testWidgets('stays when the tablet is turned under the player '
          '(${from.name} to ${to.name})', (tester) async {
        final app = await pump(tester, from, before);
        await scroll(tester, 'long/deep', 300);
        final kept = positionOf(tester, 'long/deep').pixels;
        unawaited(app.container.read(appNavigatorProvider).openPlayer(_launch));
        await tester.pumpAndSettle();
        await _turn(tester, to);
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.byType(PlayerProbe), findsNothing);
        expect(positionOf(tester, 'long/deep').pixels, kept);
      });
    }

    testWidgets('is each page\'s own beside the list, and one pane opens '
        'another section at its top', (tester) async {
      final app = await pump(tester, _landscape, '/settings?at=long');
      await scroll(tester, 'long', 300);
      final kept = positionOf(tester, 'long').pixels;
      app.router.go('/settings?at=other');
      await tester.pumpAndSettle();
      expect(positionOf(tester, 'other').pixels, 0);
      app.router.go('/settings?at=long');
      await tester.pumpAndSettle();
      expect(positionOf(tester, 'long').pixels, kept);

      app.router.go('/settings?at=other');
      await tester.pumpAndSettle();
      await _turn(tester, _portrait);
      app.router.go('/settings/long');
      await tester.pumpAndSettle();
      expect(positionOf(tester, 'long').pixels, 0);
    });
  });

  testWidgets('the list has nothing to turn', (tester) async {
    final app = await _pump(tester, _portrait, '/settings');
    for (final to in [_landscape, _portrait]) {
      await _turn(tester, to);
      expect(_under(app), '/settings');
    }
  });

  group('what lies over Settings stays there while a tablet is turned, and the '
      'page is the same one after it:', () {
    for (final (from, to, before, after) in [
      (_portrait, _landscape, '/settings/a/deep', '/settings?at=a/deep'),
      (_landscape, _portrait, '/settings?at=a/deep', '/settings/a/deep'),
    ]) {
      final way = '${from.name} to ${to.name}';

      // The player's own way out is the router's, which reads its redirect.
      // The system's Back pops the page and reads nothing.
      final closes =
          <String, Future<void> Function(WidgetTester, RouterHarness)>{
            'its own button': (_, app) async => app.router.pop(),
            "the system's Back": (tester, _) => tester.binding.handlePopRoute(),
          };
      for (final MapEntry(key: how, value: close) in closes.entries) {
        testWidgets('the player, closed with $how ($way)', (tester) async {
          final app = await _pump(tester, from, before);
          unawaited(
            app.container.read(appNavigatorProvider).openPlayer(_launch),
          );
          await tester.pumpAndSettle();
          final player = tester.element(find.byType(PlayerProbe));

          await _turn(tester, to);
          expect(tester.element(find.byType(PlayerProbe)), same(player));
          expect(_under(app), before);

          await close(tester, app);
          await tester.pumpAndSettle();
          expect(find.byType(PlayerProbe), findsNothing);
          expect(_under(app), after);
        });
      }

      testWidgets('a title page, with the player over it ($way)', (
        tester,
      ) async {
        final app = await _pump(tester, from, before);
        final navigator = app.container.read(appNavigatorProvider);
        unawaited(navigator.openTitle(const StremioTitle('movie', 'tt1')));
        await tester.pumpAndSettle();
        final title = tester.element(find.byType(TitleScreen));
        unawaited(navigator.openPlayer(_launch));
        await tester.pumpAndSettle();
        await _turn(tester, to);

        // The router reads Settings' location again here, with the title page
        // still over it.
        app.router.pop();
        await tester.pumpAndSettle();
        expect(find.byType(PlayerProbe), findsNothing);
        expect(tester.element(find.byType(TitleScreen)), same(title));
        expect(_under(app), before);

        await press(tester, 'B');
        await tester.pumpAndSettle();
        expect(find.byType(TitleScreen), findsNothing);
        expect(_under(app), after);
      });

      testWidgets('the player that opens as the tablet turns ($way)', (
        tester,
      ) async {
        final app = await _pump(tester, from, before);
        tester.view.physicalSize = to.physicalSize;
        unawaited(app.container.read(appNavigatorProvider).openPlayer(_launch));
        await tester.pumpAndSettle();
        expect(find.byType(PlayerProbe), findsOneWidget);

        await press(tester, 'B');
        await tester.pumpAndSettle();
        expect(_under(app), after);
      });
    }
  });

  testWidgets('a link that comes while the player is open goes straight to its '
      'page, and the player goes', (tester) async {
    final app = await _pump(tester, _portrait, '/settings/a/deep');
    unawaited(app.container.read(appNavigatorProvider).openPlayer(_launch));
    await tester.pumpAndSettle();
    await _turn(tester, _landscape);
    final delegate = app.router.routerDelegate;
    final seen = <String>[];
    void note() => seen.add(_under(app));
    delegate.addListener(note);
    addTearDown(() => delegate.removeListener(note));
    app.router.go('/settings/a');
    await tester.pumpAndSettle();
    expect(seen.toSet(), {'/settings?at=a'});
    expect(find.byType(PlayerProbe), findsNothing);
  });

  // The way names the page that already lies under the player, so the router
  // can't tell this from its second look at one location (6A-6). From the title
  // itself the page opens over it (Ruling 2J-3).
  testWidgets('a title and the player over a page of Settings, the tablet '
      'turned, and a way there from the player: the page beside the list from '
      'the first frame', (tester) async {
    final app = await pumpRouterApp(
      tester,
      preset: _portrait,
      location: '/settings/skystream',
    );
    final navigator = app.container.read(appNavigatorProvider);
    unawaited(navigator.openTitle(const StremioTitle('movie', 'tt1')));
    await tester.pumpAndSettle();
    unawaited(navigator.openPlayer(_launch));
    await tester.pumpAndSettle();
    await _turn(tester, _landscape);
    expect(_under(app), '/settings/skystream');
    final delegate = app.router.routerDelegate;
    final seen = <String>[];
    void note() => seen.add(_under(app));
    delegate.addListener(note);
    addTearDown(() => delegate.removeListener(note));

    navigator.openSettings(SettingsPage.skystream);
    await tester.pumpAndSettle();
    expect(seen.toSet(), {'/settings?at=skystream'});
    expect(find.byType(SettingsPlacePage, skipOffstage: false), findsNothing);
    expect(find.byType(TitleScreen, skipOffstage: false), findsNothing);
    expect(find.byType(PlayerProbe, skipOffstage: false), findsNothing);
    await tester.pump(const Duration(seconds: 2));
  });

  for (final (from, to, after) in [
    (_portrait, _landscape, '/settings?at=a/deep/deeper'),
    (_landscape, _portrait, '/settings/a/deep/deeper'),
  ]) {
    testWidgets('what the search finds opens in the layout there is when it is '
        'picked (${from.name} to ${to.name})', (tester) async {
      final app = await _pump(tester, from, '/settings');
      await tester.tap(find.byType(SettingsSearchButton));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(NfTextField), 'row 201');
      await tester.pumpAndSettle();
      await _turn(tester, to);
      await tester.tap(find.widgetWithText(NfMenuRow, 'a row 201'));
      await tester.pumpAndSettle();
      expect(find.byType(NfTextField), findsNothing);
      expect(_under(app), after);
      expect(
        find.widgetWithText(NfRow, 'a row 201').hitTestable(),
        findsOneWidget,
      );
    });
  }

  testWidgets('with keys alone a narrow window goes from the search to the row '
      'that was found', (tester) async {
    final app = await _pump(
      tester,
      FormFactorPreset.desktopNarrow,
      '/settings',
    );
    await tester.sendKeyDownEvent(LogicalKeyboardKey.control);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyF);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.control);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(NfTextField), 'row 201');
    await tester.pumpAndSettle();
    await press(tester, 'DO');
    await tester.pumpAndSettle();
    expect(_under(app), '/settings/a/deep/deeper');
    expectFocus('settings-a-deep-deeper.row-201');
  });

  group('a picker that is open while a tablet is turned saves what is picked '
      'then, and the page is the same one after it:', () {
    // A few options open in the menu's popover at the row, and many in the
    // picker's dialog, which scrolls.
    for (final (title, option, saved, surface) in [
      (
        _l10n.defaultHomeScreen,
        'Explore',
        () => PrefKeys.defaultHomeScreen,
        NfPopoverSurface,
      ),
      ('Language', 'Deutsch', () => PrefKeys.language, NfDialogSurface),
    ]) {
      testWidgets(title, (tester) async {
        final app = await _pump(tester, _portrait, '/settings/general');
        final preferences = app.container.read(preferencesProvider);
        final before = preferences.peek(saved());
        await _tap(tester, title);
        await _turn(tester, _landscape);
        expect(_under(app), '/settings/general');

        final picker = find.byType(surface);
        final row = find.descendant(of: picker, matching: find.text(option));
        if (surface == NfDialogSurface) {
          await tester.scrollUntilVisible(
            row,
            60,
            scrollable: find.descendant(
              of: picker,
              matching: find.byType(Scrollable),
            ),
          );
          await tester.pumpAndSettle();
        }
        await tester.tap(row);
        await tester.pumpAndSettle();
        expect(preferences.peek(saved()), isNot(before));
        expect(picker, findsNothing);
        expect(_under(app), '/settings?at=general');
      });
    }
  });

  testWidgets('a tablet turned while another tab shows: Settings comes back '
      'on its page, in the layout there is', (tester) async {
    final app = await _pump(tester, _portrait, '/settings/a/deep');
    final navigator = app.container.read(appNavigatorProvider);
    navigator.goTab(AppDestination.library);
    await tester.pumpAndSettle();
    await _turn(tester, _landscape);
    expect(_under(app), '/library');
    navigator.goTab(AppDestination.settings);
    await tester.pumpAndSettle();
    expect(_under(app), '/settings?at=a/deep');

    navigator.goTab(AppDestination.library);
    await tester.pumpAndSettle();
    await _turn(tester, _portrait);
    navigator.goTab(AppDestination.settings);
    await tester.pumpAndSettle();
    expect(_under(app), '/settings/a/deep');
    expect(_shownPage(tester), 'a/deep');
  });

  group('an app that was closed in the background comes back on the page', () {
    for (final (closed, opened, before, after) in [
      (_portrait, _portrait, '/settings/a/deep', '/settings/a/deep'),
      (_portrait, _landscape, '/settings/a/deep', '/settings?at=a/deep'),
      (_landscape, _landscape, '/settings?at=a/deep', '/settings?at=a/deep'),
      (_landscape, _portrait, '/settings?at=a/deep', '/settings/a/deep'),
    ]) {
      for (final withPlayer in [false, true]) {
        testWidgets('closed in ${closed.name}, opened in ${opened.name}'
            '${withPlayer ? ', with the player over it, which is gone' : ''}', (
          tester,
        ) async {
          final app = await _pump(tester, closed, before);
          if (withPlayer) {
            unawaited(
              app.container.read(appNavigatorProvider).openPlayer(_launch),
            );
            await tester.pumpAndSettle();
          }
          tester.view.physicalSize = opened.physicalSize;
          await tester.restartAndRestore();
          await tester.pumpAndSettle();
          expect(_under(app), after);
          expect(find.byType(PlayerProbe), findsNothing);
          expect(find.byType(AppShell), findsOneWidget);
        });
      }
    }
  });

  testWidgets('a link opens its page in the layout there is, as the app starts '
      'and while it runs', (tester) async {
    for (final (preset, onDevice) in [
      (_portrait, '/settings/a/deep'),
      (_landscape, '/settings?at=a/deep'),
      (FormFactorPreset.phoneLandscape, '/settings/a/deep'),
    ]) {
      for (final link in ['/settings/a/deep', '/settings?at=a/deep']) {
        final reason = '$link on ${preset.name}';
        final app = await _pump(tester, preset, 'skystreamapp://open$link');
        expect(_under(app), endsWith(onDevice), reason: reason);
        app.router.go('/library');
        await tester.pumpAndSettle();
        app.router.go(link);
        await tester.pumpAndSettle();
        expect(_under(app), onDevice, reason: reason);
        await tester.pumpWidget(const SizedBox());
      }
      // It names no page, and the app throws nothing. go_router says that it
      // can't read the query, as it does for every link of this kind.
      late final RouterHarness app;
      final reports = await reportsDuring(() async {
        app = await _pump(tester, preset, '/settings?at=%FF');
      });
      expect(reports.where((report) => !outsideTheApp(report)), isEmpty);
      expect(find.byType(SettingsScreen), findsOneWidget);
      expect(_under(app), '/settings?at=%FF');
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('a TV, a wide tablet and a computer have two panes, and a phone '
      'never has', (tester) async {
    const twoPanes = {
      FormFactorPreset.phonePortrait: false,
      FormFactorPreset.phoneLandscape: false,
      FormFactorPreset.tabletPortrait: false,
      FormFactorPreset.tabletLandscape: true,
      FormFactorPreset.desktop: true,
      FormFactorPreset.desktopNarrow: false,
      FormFactorPreset.tv: true,
    };
    expect(twoPanes.keys, unorderedEquals(FormFactorPreset.values));
    for (final MapEntry(key: preset, value: two) in twoPanes.entries) {
      final app = await _pump(tester, preset, '/settings?at=a/deep');
      expect(
        _under(app),
        two ? '/settings?at=a/deep' : '/settings/a/deep',
        reason: preset.name,
      );
      expect(
        find.byType(SettingsPlacePage),
        two ? findsNothing : findsOneWidget,
        reason: preset.name,
      );
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('a phone that is turned goes nowhere', (tester) async {
    const upright = FormFactorPreset.phonePortrait;
    final app = await _pump(tester, upright, '/settings/a/deep');
    final information = app.router.routeInformationProvider;
    void fails() => fail('went to ${information.value.uri}');
    information.addListener(fails);
    await _turn(tester, FormFactorPreset.phoneLandscape);
    await _turn(tester, upright);
    information.removeListener(fails);
    expect(_under(app), '/settings/a/deep');
  });
}
