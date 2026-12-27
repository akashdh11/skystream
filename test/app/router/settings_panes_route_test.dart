// Settings with two panes in the app (plan 6A, Task 6A-7): what its location is
// after a click, what a second tap on Settings in the pill does, where the focus
// is when the tab comes back or another part of the app opens a page, what Esc
// and the system's Back do step by step, and where the panes stand under the
// shell's own chrome (§4). What the panes show and do by themselves is
// test/features/settings/settings_panes_test.dart's, and what a turn of the
// window does settings_spelling_test.dart's.
import 'dart:async' show Completer, unawaited;

import 'package:flutter/gestures.dart' show PointerDeviceKind, kBackMouseButton;
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart'
    show
        NfDialogSurface,
        NfIcons,
        NfInteractive,
        NfRow,
        NfRowCaption,
        NfRowEnd,
        NfTextField,
        NfTopPill,
        showNfAlert,
        showNfDialog;
import 'package:sky_core/sky_core.dart'
    show
        AppDestination,
        ExtensionSystem,
        MultimediaItem,
        PlayerLaunch,
        SettingsPage;
import 'package:sky_test/sky_test.dart'
    show FormFactorPreset, expectFocus, findStop, focusedStopId, press;
import 'package:skystream/app/settings/settings_tree_provider.dart';
import 'package:skystream/common/navigation/app_navigator_provider.dart';
import 'package:skystream/common/navigation/shell_insets.dart';
import 'package:skystream/common/settings/settings.dart';
import 'package:skystream/features/settings/presentation/settings_page_view.dart';
import 'package:skystream/features/settings/presentation/settings_panes.dart'
    show settingsRest;
import 'package:skystream/features/settings/presentation/settings_search_field.dart'
    show SettingsSearchButton;
import 'package:skystream/features/settings/presentation/settings_section_list.dart';
import 'package:skystream/features/settings/settings.dart' show SettingsScreen;

import '../../features/extensions/support/extension_page_fakes.dart';
import '../../features/extensions/support/hub_pump.dart' show focusOn;
import '../../support/player_probe.dart';
import '../../support/pump_router_app.dart';
import '../../support/settings_fakes.dart';
import '../../support/system_back.dart';

const _tablet = FormFactorPreset.tabletLandscape;
const _desktop = FormFactorPreset.desktop;

final _launch = PlayerLaunch(
  item: MultimediaItem(title: 'Clip', url: 'u', posterUrl: ''),
  videoUrl: 'v',
);

/// `b` has a page `deep`.
final _overTree = settingsTreeProvider.overrideWithValue(
  SettingsTree([
    [
      fakeSection('a', fakeRows('a', 40)),
      fakeSection('b', [
        ...fakeRows('b', 2),
        fakePageRow('b', fakePage('deep', fakeRows('b', 40, from: 100))),
      ]),
      fakeSection('c', fakeRows('c', 3)),
    ],
  ]),
);

String _location(RouterHarness app) => '${app.router.state.uri}';

String _shown(WidgetTester tester) =>
    '${tester.widget<SettingsPageView>(find.byType(SettingsPageView)).place}';

Finder _section(String title) => find.ancestor(
  of: find.descendant(
    of: find.byType(SettingsSectionList),
    matching: find.text(title),
  ),
  matching: find.byType(NfInteractive),
);

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> _tapTab(WidgetTester tester, String label) => _tap(
  tester,
  find.descendant(
    of: find.byType(NfTopPill),
    matching: find.bySemanticsLabel(label),
  ),
);

Future<void> _esc(WidgetTester tester) async {
  await tester.sendKeyEvent(LogicalKeyboardKey.escape);
  await tester.pumpAndSettle();
}

/// Presses [keys] and lets the focus rest where they lead.
Future<void> _keys(WidgetTester tester, String keys) async {
  await press(tester, keys);
  await tester.pump(settingsRest);
  await tester.pumpAndSettle();
}

/// The app at [location] with the real sections.
Future<RouterHarness> _pumpReal(WidgetTester tester, String location) =>
    pumpRouterApp(
      tester,
      preset: _desktop,
      location: location,
      overrides: pageOverrides(),
    );

void main() {
  testWidgets('a click is one location, and walking the list is none', (
    tester,
  ) async {
    final app = await pumpRouterApp(
      tester,
      preset: _desktop,
      location: '/settings',
      overrides: [_overTree],
    );
    final went = <String>[];
    final information = app.router.routeInformationProvider;
    void note() => went.add('${information.value.uri}');
    information.addListener(note);
    addTearDown(() => information.removeListener(note));

    await _keys(tester, 'DDD');
    expect(_shown(tester), 'c');
    expect(went, isEmpty);
    await _tap(tester, _section('b'));
    expect(_shown(tester), 'b');
    expect(went, ['/settings?at=b']);
    await _tap(tester, find.widgetWithText(NfRow, 'deep'));
    expect(_shown(tester), 'b/deep');
    expect(went, ['/settings?at=b', '/settings?at=b/deep']);
    // It is one page all the time, so the navigation stays.
    expect(find.byType(NfTopPill), findsOneWidget);
  });

  testWidgets('a second tap on Settings in the pill closes the open page and '
      'keeps the section', (tester) async {
    final app = await pumpRouterApp(
      tester,
      preset: _tablet,
      location: '/settings/b/deep',
      overrides: [_overTree],
    );
    await _tapTab(tester, 'Settings');
    expect((_location(app), _shown(tester)), ('/settings', 'b'));
    await _tapTab(tester, 'Settings');
    expect((_location(app), _shown(tester)), ('/settings', 'b'));
  });

  testWidgets('a tap on Settings in the pill with no page open in the pane '
      "takes the section's to its top, and the place stays", (tester) async {
    final app = await pumpRouterApp(
      tester,
      preset: _tablet,
      location: '/settings?at=b/deep',
      overrides: [_overTree],
    );
    ScrollPosition page() => tester
        .state<ScrollableState>(
          find.descendant(
            of: find.byType(SettingsPageView),
            matching: find.byType(Scrollable),
          ),
        )
        .position;
    page().jumpTo(300);
    await tester.pumpAndSettle();
    // The page that is open closes, as ever, and no more.
    await _tapTab(tester, 'Settings');
    expect((_location(app), _shown(tester)), ('/settings', 'b'));

    await _tap(tester, _section('a'));
    expect(_location(app), '/settings?at=a');
    page().jumpTo(900);
    await tester.pumpAndSettle();
    await _tapTab(tester, 'Settings');
    expect((_location(app), _shown(tester)), ('/settings?at=a', 'a'));
    expect(page().pixels, 0);
  });

  testWidgets('a tab that comes back shows the page it showed, and the keys '
      'find the row they were on', (tester) async {
    final app = await pumpRouterApp(
      tester,
      preset: _desktop,
      location: '/settings/b/deep',
      overrides: [_overTree],
    );
    final navigator = app.container.read(appNavigatorProvider);
    Future<void> away() async {
      for (final tab in [AppDestination.library, AppDestination.settings]) {
        navigator.goTab(tab);
        await tester.pumpAndSettle();
      }
    }

    // On the page. A tab that keys bring on show has the focus where it was.
    await _keys(tester, 'DR');
    await _keys(tester, 'DD');
    expectFocus('settings-b-deep.row-102');
    await away();
    expect((_location(app), _shown(tester)), ('/settings?at=b/deep', 'b/deep'));
    expectFocus('settings-b-deep.row-102');

    // One that a finger or a mouse brings has it on nothing: the keys begin on the
    // section again.
    await _tapTab(tester, 'Library');
    await _tapTab(tester, 'Settings');
    expect((_location(app), _shown(tester)), ('/settings?at=b/deep', 'b/deep'));
    expect(focusedStopId(), isNull);
    await _keys(tester, 'D');
    expectFocus('settings-list.b');
    await _keys(tester, 'R');
    expectFocus('settings-b-deep.row-102');

    // On a section that is only looked at.
    await _keys(tester, 'LD');
    expectFocus('settings-list.c');
    await away();
    expect((_location(app), _shown(tester)), ('/settings?at=b/deep', 'c'));
    expectFocus('settings-list.c');
  });

  testWidgets('a page that another part of the app opens has the focus with '
      'keys, wherever it was in Settings', (tester) async {
    final app = await _pumpReal(tester, '/settings');
    final navigator = app.container.read(appNavigatorProvider);
    await _keys(tester, 'D');
    expectFocus('settings-list.general');
    navigator.goTab(AppDestination.library);
    await tester.pumpAndSettle();

    navigator.openSettings(SettingsPage.nuvio);
    await tester.pumpAndSettle();
    expect((_location(app), _shown(tester)), ('/settings?at=nuvio', 'nuvio'));
    // Not on the switch, which stands in the page's header: two presses too many
    // would switch the whole system off.
    expectFocus('settings-nuvio.add');

    // With a mouse nothing has it.
    navigator.goTab(AppDestination.library);
    await tester.pumpAndSettle();
    await _tapTab(tester, 'Library');
    navigator.openSettings(SettingsPage.skystream);
    await tester.pumpAndSettle();
    expect(_shown(tester), 'skystream');
    expect(focusedStopId(), isNot(startsWith('settings-skystream')));
  });

  testWidgets('"Go to Extensions" opens the first of the four systems, beside '
      'the list with all of them', (tester) async {
    final app = await _pumpReal(tester, '/library');
    app.container
        .read(appNavigatorProvider)
        .openSettings(SettingsPage.extensions);
    await tester.pumpAndSettle();
    expect(
      (_location(app), _shown(tester)),
      ('/settings?at=skystream', 'skystream'),
    );
    for (final system in ExtensionSystem.values) {
      final section = find.byWidgetPredicate(
        (widget) =>
            widget is NfInteractive &&
            widget.stopId == 'settings-list.${system.name}',
      );
      // The first is in sight. The list is longer than this window, so the last
      // may need a scroll.
      if (system != ExtensionSystem.skystream) {
        await tester.ensureVisible(section);
        await tester.pump();
      }
      expect(section.hitTestable(), findsOneWidget, reason: system.name);
    }
  });

  for (final preset in [_desktop, FormFactorPreset.phonePortrait]) {
    testWidgets('a row whose action asks first shows that it works before and '
        'after the dialog, and nothing turns behind it (${preset.name})', (
      tester,
    ) async {
      final before = Completer<void>(), after = Completer<void>();
      await pumpRouterApp(
        tester,
        preset: preset,
        location: '/settings/a',
        overrides: [
          settingsTreeProvider.overrideWithValue(
            SettingsTree([
              [
                fakeSection('a', [
                  ActionRow(
                    id: 'a.ask',
                    icon: NfIcons.settings,
                    title: (_) => 'ask first',
                    onPressed: (context, _) async {
                      await before.future;
                      if (!context.mounted) return;
                      await showNfAlert<void>(
                        context,
                        builder: (_) => const Text('the question'),
                      );
                      await after.future;
                    },
                  ),
                ]),
              ],
            ]),
          ),
        ],
      );
      NfRowEnd end() =>
          tester.widget<NfRow>(find.widgetWithText(NfRow, 'ask first')).end;
      await tester.tap(find.widgetWithText(NfRow, 'ask first'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(end(), NfRowEnd.none, reason: 'no flash');
      await tester.pump(const Duration(milliseconds: 200));
      expect(end(), NfRowEnd.busy);

      before.complete();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('the question'), findsOneWidget);
      // It settles only when nothing turns.
      await tester.pumpAndSettle();
      expect(end(), NfRowEnd.none);

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('the question'), findsNothing);
      expect(end(), NfRowEnd.busy);
      after.complete();
      await tester.pumpAndSettle();
      expect(end(), NfRowEnd.none);
    });
  }

  testWidgets('a row that is still at it shows so again once the page over its '
      'own is swiped away', (tester) async {
    final work = Completer<void>();
    final app = await pumpRouterApp(
      tester,
      preset: FormFactorPreset.phonePortrait,
      location: '/settings/a',
      overrides: [
        settingsTreeProvider.overrideWithValue(
          SettingsTree([
            [
              fakeSection('a', [
                ActionRow(
                  id: 'a.slow',
                  icon: NfIcons.settings,
                  title: (_) => 'a slow one',
                  onPressed: (_, _) => work.future,
                ),
                fakePageRow('a', fakePage('deep', fakeRows('a', 2, from: 9))),
              ]),
            ],
          ]),
        ),
      ],
    );
    final slow = find.widgetWithText(NfRow, 'a slow one', skipOffstage: false);
    NfRowEnd end() => tester.widget<NfRow>(slow).end;
    Future<void> settle() async {
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    await tester.tap(slow);
    await settle();
    expect(end(), NfRowEnd.busy);
    app.router.go('/settings/a/deep');
    await settle();
    expect(slow.hitTestable(), findsNothing);
    expect(end(), isNot(NfRowEnd.busy), reason: 'nobody sees it');

    // Frame by frame, as a finger does it: a swipe that is sent whole is over
    // before the page below has been drawn once.
    final finger = await tester.startGesture(const Offset(4, 300));
    for (var step = 0; step < 10; step++) {
      await finger.moveBy(const Offset(30, 0));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await finger.up();
    await settle();
    expect(slow.hitTestable(), findsOneWidget);
    expect(end(), NfRowEnd.busy);
    work.complete();
    await tester.pumpAndSettle();
    expect(end(), NfRowEnd.none);
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

  group('one step at a time', () {
    testWidgets('Esc closes a dialog on the page, the page, and goes to its '
        'section, where it stays', (tester) async {
      final app = await _pumpReal(tester, '/settings/app/developer');
      // The section of the open page first, and then into it.
      await _keys(tester, 'D');
      expectFocus('settings-list.app');
      await _keys(tester, 'R');
      expectFocus('settings-app-developer.play-file');
      await _keys(tester, 'D');
      expectFocus('settings-app-developer.play-address');
      await press(tester, 'O');
      await tester.pumpAndSettle();
      expect(find.byType(EditableText), findsOneWidget);

      await _esc(tester);
      expect(find.byType(EditableText), findsNothing);
      expectFocus('settings-app-developer.play-address');
      expect(_shown(tester), 'app/developer');
      await _esc(tester);
      expect((_location(app), _shown(tester)), ('/settings?at=app', 'app'));
      expectFocus('settings-app.developer');
      await _esc(tester);
      expectFocus('settings-list.app');
      // A keyboard's Back never leaves the tab.
      await _esc(tester);
      expect((_location(app), _shown(tester)), ('/settings?at=app', 'app'));
      expect(app.exits, 0);
    });

    testWidgets(
      "the mouse's Back closes the open page at once, with the keys on "
      'the list too',
      (tester) async {
        final app = await pumpRouterApp(
          tester,
          preset: _desktop,
          location: '/settings/b/deep',
          overrides: [_overTree],
        );
        await _keys(tester, 'D');
        expectFocus('settings-list.b');
        final back = await tester.startGesture(
          tester.getCenter(find.byType(SettingsPageView)),
          kind: PointerDeviceKind.mouse,
          buttons: kBackMouseButton,
        );
        await back.up();
        await tester.pumpAndSettle();
        expect((_location(app), _shown(tester)), ('/settings?at=b', 'b'));

        // Alt+← does the same after a click.
        await _tap(tester, find.widgetWithText(NfRow, 'deep'));
        expect(_shown(tester), 'b/deep');
        await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
        await tester.pumpAndSettle();
        expect((_location(app), _shown(tester)), ('/settings?at=b', 'b'));
      },
      variant: TargetPlatformVariant.only(TargetPlatform.macOS),
    );

    for (final back in SystemBack.values) {
      testWidgets("the system's Back closes the page, and then it is the "
          "shell's, by ${back.name}", (tester) async {
        final app = await pumpRouterApp(
          tester,
          preset: _tablet,
          location: '/settings/b/deep',
          overrides: [_overTree],
        );
        expect(app.frameworkHandlesBack, isTrue);
        await back.go(tester);
        expect((_location(app), _shown(tester)), ('/settings?at=b', 'b'));
        // From here on it goes as from every tab's first page: to the start
        // tab.
        await back.go(tester);
        expect(app.location, '/home');
      });

      testWidgets(
        'in the start tab a dialog that came and went leaves the page '
        'its Back, by ${back.name}',
        (tester) async {
          final app = await pumpRouterApp(
            tester,
            preset: _tablet,
            location: '/settings/b/deep',
            defaultHome: AppDestination.settings,
            overrides: [_overTree],
          );
          unawaited(
            showNfDialog<void>(
              tester.element(find.byType(SettingsPageView)),
              builder: (_) => const Text('Over it'),
            ),
          );
          await tester.pumpAndSettle();
          await back.go(tester);
          expect(find.text('Over it'), findsNothing);
          // Told otherwise, Android would leave the app with the next Back.
          expect(app.frameworkHandlesBack, isTrue);
          await back.go(tester);
          expect((_location(app), _shown(tester)), ('/settings?at=b', 'b'));
          expect((app.exits, app.frameworkHandlesBack), (0, false));
          await back.go(tester);
          expect(app.exits, 1);
        },
      );
    }
  });

  testWidgets('a window that is minimised, and has no size on Windows, comes '
      'back with the page it had', (tester) async {
    final app = await pumpRouterApp(
      tester,
      preset: _desktop,
      location: '/settings/b/deep',
      overrides: [_overTree],
    );
    final size = tester.view.physicalSize;
    tester.view.physicalSize = Size.zero;
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    tester.view.physicalSize = size;
    await tester.pumpAndSettle();
    expect((_location(app), _shown(tester)), ('/settings?at=b/deep', 'b/deep'));
  });

  testWidgets('one Esc closes a page that a click has opened', (tester) async {
    final app = await pumpRouterApp(
      tester,
      preset: _desktop,
      location: '/settings/b',
      overrides: [_overTree],
    );
    await _tap(tester, find.widgetWithText(NfRow, 'deep'));
    expect((_location(app), _shown(tester)), ('/settings?at=b/deep', 'b/deep'));
    await _esc(tester);
    expect((_location(app), _shown(tester)), ('/settings?at=b', 'b'));
  });

  group('a window made narrow and wide again with the keys in an open page:', () {
    Future<RouterHarness> openDeep(WidgetTester tester) async {
      final app = await pumpRouterApp(
        tester,
        preset: _desktop,
        location: '/settings/b/deep',
        overrides: [_overTree],
      );
      await press(tester, 'D');
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
      expectFocus('settings-b-deep.back');
      return app;
    }

    Future<void> thereAndBack(WidgetTester tester, RouterHarness app) async {
      final size = tester.view.physicalSize;
      tester.view.physicalSize = Size(size.width / 2, size.height);
      await tester.pumpAndSettle();
      expect(find.byType(SettingsSectionList), findsNothing);
      tester.view.physicalSize = size;
      await tester.pumpAndSettle();
      expect(
        (_location(app), _shown(tester)),
        ('/settings?at=b/deep', 'b/deep'),
      );
    }

    testWidgets('Esc closes the page', (tester) async {
      final app = await openDeep(tester);
      await press(tester, 'D');
      expectFocus('settings-b-deep.row-100');
      await thereAndBack(tester, app);
      expectFocus('settings-b-deep.row-100');

      await _esc(tester);
      expect((_location(app), _shown(tester)), ('/settings?at=b', 'b'));
    });

    // A Back that the keys are on shows its name, and Esc hides that and goes back
    // in one press, as on every page (back_shortcuts_test.dart).
    for (final changes in [false, true]) {
      testWidgets(
        'on its Back, whose name shows, one Esc closes the page${changes ? '' : ', as in a window that stays'}',
        (tester) async {
          final app = await openDeep(tester);
          if (changes) await thereAndBack(tester, app);
          expectFocus('settings-b-deep.back');
          expect(find.text('Back'), findsOneWidget);

          await _esc(tester);
          expect(find.text('Back'), findsNothing);
          expect((_location(app), _shown(tester)), ('/settings?at=b', 'b'));
        },
      );
    }
  });

  group('a window that goes from one pane to two and back', () {
    const one = Size(700, 900), two = Size(1440, 900);
    void shape(WidgetTester tester, Size size) =>
        tester.view.physicalSize = size * tester.view.devicePixelRatio;
    Future<void> resize(WidgetTester tester, Size size) async {
      shape(tester, size);
      await tester.pumpAndSettle();
    }

    double offset(WidgetTester tester) => tester
        .stateList<ScrollableState>(
          find.descendant(
            of: find.byType(SettingsPageView),
            matching: find.byType(Scrollable),
          ),
        )
        .first
        .position
        .pixels;

    /// The app with the page at [at] in a window of [size], and the keys on a
    /// row far down in it, whose name it gives.
    Future<(RouterHarness, String)> walk(
      WidgetTester tester, {
      required String at,
      required Size size,
    }) async {
      final app = await pumpRouterApp(
        tester,
        preset: _desktop,
        location: '/settings/$at',
        overrides: [_overTree],
      );
      await resize(tester, size);
      await press(tester, 'D');
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await press(tester, 'D' * 30);
      await tester.pumpAndSettle();
      final row = focusedStopId()!;
      expect(row, startsWith('settings-${at.replaceAll('/', '-')}.row-'));
      expect(offset(tester), greaterThan(900));
      return (app, row);
    }

    for (final at in ['b/deep', 'a']) {
      testWidgets('leaves the keys on their row: $at', (tester) async {
        final (app, row) = await walk(tester, at: at, size: one);
        expect(_location(app), '/settings/$at');
        for (final size in [two, one, two]) {
          await resize(tester, size);
          expect(focusedStopId(), row, reason: '$size');
          final shown = tester.getRect(findStop(row));
          expect(shown.top, greaterThan(0), reason: '$size');
          expect(shown.bottom, lessThan(900), reason: '$size');
        }
        // They go on from there.
        await press(tester, 'U');
        expect(focusedStopId(), startsWith(row.split('row-').first));
        expect(focusedStopId(), isNot(row));
      });
    }

    for (final (from, sizes) in const [
      (one, [two, one]),
      (one, [two, one, two]),
      (two, [one, two]),
      (two, [one, two, one]),
    ]) {
      testWidgets(
        'leaves them there when it changes again at once: from '
        '${[from, ...sizes].map((size) => size == one ? 'one' : 'two').join(' to ')}',
        (tester) async {
          final (app, row) = await walk(tester, at: 'b/deep', size: from);
          for (final size in sizes) {
            shape(tester, size);
            await tester.pump();
          }
          await tester.pumpAndSettle();
          expect(
            (_location(app), focusedStopId()),
            (
              sizes.last == one ? '/settings/b/deep' : '/settings?at=b/deep',
              row,
            ),
          );
        },
      );
    }

    testWidgets('leaves them there when it is minimised, and has no size on '
        'Windows', (tester) async {
      final (app, row) = await walk(tester, at: 'b/deep', size: two);
      await resize(tester, Size.zero);
      expect(tester.takeException(), isNull);
      await resize(tester, two);
      expect((_location(app), focusedStopId()), ('/settings?at=b/deep', row));
    });

    testWidgets('leaves them on their section in the list, which has one '
        'location in both', (tester) async {
      final app = await pumpRouterApp(
        tester,
        preset: _desktop,
        location: '/settings',
        overrides: [_overTree],
      );
      await resize(tester, one);
      await focusOn(tester, 'settings-list.c', page: SettingsScreen);
      for (final size in [two, one, two, one]) {
        await resize(tester, size);
        expect(
          (_location(app), focusedStopId()),
          ('/settings', 'settings-list.c'),
          reason: '$size',
        );
      }
      await press(tester, 'U');
      expectFocus('settings-list.b');
    });

    testWidgets('has them in the page where what they were on is gone: its '
        'Back, or the list', (tester) async {
      await pumpRouterApp(
        tester,
        preset: _desktop,
        location: '/settings/a',
        overrides: [_overTree],
      );
      // On the section, in the list.
      await press(tester, 'D');
      await resize(tester, two);
      expect(focusedStopId(), startsWith('settings-list.'));
      await resize(tester, one);
      expect(focusedStopId(), startsWith('settings-a.'));
      await focusOn(tester, 'settings-a.back', page: SettingsPageView);
      await resize(tester, two);
      expect(focusedStopId(), startsWith('settings-a.row-'));
    });

    for (final (from, sizes) in const [
      (one, [two]),
      (two, [one]),
      (one, [two, one]),
      (two, [one, two]),
    ]) {
      final way = [
        from,
        ...sizes,
      ].map((size) => size == one ? 'one' : 'two').join(' to ');
      testWidgets('under a picker has them on its row once that is closed: '
          '$way', (tester) async {
        final app = await _pumpReal(tester, '/settings/general');
        await resize(tester, from);
        final before = _location(app);
        await focusOn(
          tester,
          'settings-general.language',
          page: SettingsPageView,
        );
        await press(tester, 'O');
        await tester.pumpAndSettle();
        final picker = find.byType(NfDialogSurface);
        for (final size in sizes) {
          await resize(tester, size);
          expect((_location(app), picker.evaluate().length), (before, 1));
        }
        // They walk the picker, and not the page.
        await press(tester, 'DD');
        await press(tester, 'B');
        await tester.pumpAndSettle();
        expect(picker, findsNothing);
        expect(
          (_location(app), focusedStopId()),
          (
            sizes.last == one ? '/settings/general' : '/settings?at=general',
            'settings-general.language',
          ),
        );
      });
    }

    /// The app with the keys on [stop] at [location] in a window of [from], and
    /// the search over it, which the window goes to [to] under.
    Future<RouterHarness> searchAs(
      WidgetTester tester, {
      required String location,
      required String stop,
      required Size from,
      required Size to,
    }) async {
      final app = await pumpRouterApp(
        tester,
        preset: _desktop,
        location: location,
        overrides: [_overTree],
      );
      await resize(tester, from);
      await focusOn(tester, stop, page: SettingsScreen);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.control);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyF);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.control);
      await tester.pumpAndSettle();
      expect(find.byType(NfTextField), findsOneWidget);
      await resize(tester, to);
      expect(find.byType(NfTextField), findsOneWidget);
      return app;
    }

    testWidgets('under the search has the keys on their section once that is '
        'closed', (tester) async {
      final app = await searchAs(
        tester,
        location: '/settings',
        stop: 'settings-list.c',
        from: one,
        to: two,
      );
      await _esc(tester);
      expect(find.byType(NfTextField), findsNothing);
      expect(
        (_location(app), focusedStopId()),
        ('/settings', 'settings-list.c'),
      );
    });

    for (final (what, location, stop, from, to, after, found) in const [
      (
        'on another page',
        '/settings',
        'settings-list.c',
        one,
        two,
        '/settings?at=a',
        20,
      ),
      (
        'on the page that is open',
        '/settings?at=a',
        'settings-a.row-3',
        two,
        one,
        '/settings/a',
        // So near that both rows are there.
        5,
      ),
    ]) {
      testWidgets('under the search has the keys on what that finds: $what', (
        tester,
      ) async {
        final app = await searchAs(
          tester,
          location: location,
          stop: stop,
          from: from,
          to: to,
        );
        await tester.enterText(find.byType(NfTextField), 'a row $found');
        await tester.pumpAndSettle();
        await press(tester, 'DO');
        await tester.pumpAndSettle();
        expect(
          (_location(app), focusedStopId()),
          (after, 'settings-a.row-$found'),
        );
      });
    }

    testWidgets('under the player doesn\'t take the keys back to their '
        'section when a link leads to another page', (tester) async {
      final app = await pumpRouterApp(
        tester,
        preset: _desktop,
        location: '/settings',
        overrides: [_overTree],
      );
      await resize(tester, one);
      await focusOn(tester, 'settings-list.c', page: SettingsScreen);
      unawaited(app.container.read(appNavigatorProvider).openPlayer(_launch));
      await tester.pumpAndSettle();
      await resize(tester, two);
      app.router.go('/settings/b');
      await tester.pumpAndSettle();
      expect(find.byType(PlayerProbe), findsNothing);
      expect((_location(app), _shown(tester)), ('/settings?at=b', 'b'));
      expect(focusedStopId(), isNot('settings-list.c'));
    });

    for (final (kind, from, to) in const [
      (PointerDeviceKind.touch, one, two),
      (PointerDeviceKind.touch, two, one),
      (PointerDeviceKind.mouse, one, two),
      (PointerDeviceKind.mouse, two, one),
    ]) {
      testWidgets('gives the focus to nothing for who goes on by ${kind.name}: '
          'from ${from == one ? 'one' : 'two'}', (tester) async {
        final (_, row) = await walk(tester, at: 'b/deep', size: from);
        await tester.tap(findStop(row), kind: kind);
        await tester.pumpAndSettle();
        final hidden = FocusManager.instance.highlightMode;
        expect(hidden, FocusHighlightMode.touch);
        await resize(tester, to);
        expect(
          (focusedStopId(), FocusManager.instance.highlightMode),
          (null, hidden),
        );
      });
    }

    testWidgets('stays where a wheel has scrolled the page, and not at the row '
        'with the focus', (tester) async {
      await pumpRouterApp(
        tester,
        preset: _desktop,
        location: '/settings/a',
        overrides: [_overTree],
      );
      await resize(tester, one);
      await press(tester, 'D');
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
      expect(focusedStopId(), startsWith('settings-a.row-'));
      final wheel = TestPointer(7, PointerDeviceKind.mouse)
        ..hover(tester.getCenter(find.byType(SettingsPageView)));
      for (var i = 0; i < 3; i++) {
        await tester.sendEventToBinding(wheel.scroll(const Offset(0, 150)));
        await tester.pumpAndSettle();
      }
      final before = offset(tester);
      expect(before, greaterThan(300));
      await resize(tester, two);
      expect(offset(tester), moreOrLessEquals(before, epsilon: 1));
    });
  });

  testWidgets('the panes stand where the plan has them, clear of the pill', (
    tester,
  ) async {
    // The top of the search and of the page's name, in dp (plan 6A, §4): 40
    // high for the name. The first caption stands under the search.
    for (final (preset, top) in [(_tablet, 100.0), (_desktop, 112.0)]) {
      for (final direction in TextDirection.values) {
        await pumpRouterApp(
          tester,
          preset: preset,
          textDirection: direction,
          location: '/settings/a',
          overrides: [_overTree],
        );
        final reason = '${preset.name}, ${direction.name}';
        final list = tester.getRect(find.byType(SettingsSectionList));
        final caption = tester.getRect(
          find.descendant(
            of: find.byType(SettingsSectionList),
            matching: find.byType(NfRowCaption),
          ),
        );
        final pill = tester.getRect(find.byType(NfTopPill));
        final insets = ShellInsets.of(
          tester.element(find.byType(SettingsSectionList)),
        );
        final search = tester.getRect(find.byType(SettingsSearchButton));
        expect(
          search.top,
          closeTo(top, 4.5),
          reason: '$reason: the search $search, the pill $pill, $insets',
        );
        expect(search.top, greaterThan(pill.bottom), reason: reason);
        expect(caption.top, greaterThan(search.bottom), reason: reason);
        final section = tester.getRect(_section('a'));
        final row = tester.getRect(find.byType(NfRow).first);
        expect(section.overlaps(row), isFalse, reason: reason);
        expect(list.overlaps(row), isFalse, reason: reason);
      }
    }
  });
}
