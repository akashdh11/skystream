// Settings on a TV (plan 6A, Task 6A-8), in the app, with its rail and a remote:
// every key of §5 and Back step by step, in both directions; where the focus is
// when Settings opens, comes back, or is opened from Home; what is built while
// the list is walked; and the places and sizes of §4. What the panes do on every
// device is settings_panes_test.dart's.
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/services.dart'
    show LogicalKeyboardKey, PhysicalKeyboardKey;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart'
    show NfPageHeader, NfRow, NfRowCaption;
import 'package:sky_core/sky_core.dart' show AppDestination, SettingsPage;
import 'package:sky_test/sky_test.dart'
    show FormFactorPreset, expectFocus, findStop, focusedStopId, hold, press;
import 'package:skystream/app/settings/app_settings.dart' show appSettings;
import 'package:skystream/app/settings/settings_tree_provider.dart';
import 'package:skystream/common/navigation/app_navigator_provider.dart';
import 'package:skystream/common/settings/settings.dart';
import 'package:skystream/features/settings/presentation/settings_page_view.dart';
import 'package:skystream/features/settings/presentation/settings_row_view.dart';
import 'package:skystream/features/settings/presentation/settings_section_list.dart';

import '../../support/app_golden.dart' show loadAppTestFonts;
import '../../support/builds.dart';
import '../../support/pump_router_app.dart';
import '../../support/settings_fakes.dart';
import '../extensions/support/extension_page_fakes.dart';
import '../extensions/support/hub_remote.dart' show tvSafeArea;
import 'support/panes_host.dart';

/// Whether the page `late` has its rows.
final _filled = ValueNotifier<bool>(false);

/// A page that draws itself, and has nothing on it at first.
final _late = SettingsPageSpec.body(
  id: 'late',
  title: (_) => 'late',
  body: (_) => ValueListenableBuilder<bool>(
    valueListenable: _filled,
    builder: (_, filled, _) => filled
        ? Column(
            children: [
              for (final id in ['late.first', 'late.second'])
                NfRow(title: id, stopId: id, onTap: () {}),
            ],
          )
        : const SizedBox.shrink(),
  ),
);

/// `general` is long. `app` has a page `deep` between its rows, and one that
/// draws itself. `late` is such a page as a section.
final _tree = SettingsTree([
  [
    fakeSection('general', fakeRows('general', 40)),
    fakeSection('player', fakeRows('player', 3)),
  ],
  [
    SettingsSection(
      id: 'late',
      title: (_) => 'late',
      line: (_, _) => 'about late',
      icon: fakeRows('late', 1).single.icon,
      page: _late,
    ),
    fakeSection('stremio', fakeRows('stremio', 3)),
  ],
  [
    fakeSection('app', [
      ...fakeRows('app', 2),
      fakePageRow('app', fakePage('deep', fakeRows('app', 40, from: 100))),
      fakePageRow('app', _late),
    ]),
  ],
]);

final _overTree = settingsTreeProvider.overrideWithValue(_tree);

Future<RouterHarness> _pump(
  WidgetTester tester, {
  String location = '/settings',
  TextDirection textDirection = TextDirection.ltr,
  List<Override>? overrides,
}) {
  _filled.value = false;
  return pumpRouterApp(
    tester,
    preset: FormFactorPreset.tv,
    location: location,
    textDirection: textDirection,
    overrides: overrides ?? [_overTree],
  );
}

/// Presses [keys] and lets the focus rest where they lead.
Future<void> _keys(WidgetTester tester, String keys) async {
  await press(tester, keys);
  await restKeys(tester);
}

String _location(RouterHarness app) => '${app.router.state.uri}';

void main() {
  setUpAll(loadAppTestFonts);

  for (final (direction, to, from) in [
    (TextDirection.ltr, 'R', 'L'),
    (TextDirection.rtl, 'L', 'R'),
  ]) {
    group('With the remote, ${direction.name}:', () {
      testWidgets(
        'the list is walked to its ends, leads into the page on show, '
        'and out to the rail',
        (tester) async {
          final app = await _pump(tester, textDirection: direction);
          expectFocus('settings-list.general');
          await _keys(tester, 'U');
          expectFocus('settings-list.general');
          await _keys(tester, 'DDDDDD');
          expectFocus('settings-list.app');
          expect((shownPage(tester), _location(app)), ('app', '/settings'));

          await _keys(tester, to);
          expectFocus('settings-app.row-0');
          expect(_location(app), '/settings?at=app');
          // There is nothing beside a row but the list.
          await _keys(tester, to);
          expectFocus('settings-app.row-0');
          await _keys(tester, from);
          expectFocus('settings-list.app');
          await _keys(tester, from);
          expectFocus('rail.settings');
          await _keys(tester, to);
          expectFocus('settings-list.app');
          expect(
            (shownPage(tester), _location(app)),
            ('app', '/settings?at=app'),
          );
        },
      );

      testWidgets('to the rail and back before the focus has rested, the page '
          'is that of the section it comes to', (tester) async {
        await _pump(tester, textDirection: direction);
        await press(tester, 'D$from$to', between: Duration.zero);
        await restKeys(tester);
        expect(focusedStopId(), 'settings-list.${shownPage(tester)}');
      });

      testWidgets('it goes into a page that does not show yet, to the row that '
          'was left there', (tester) async {
        await _pump(tester, textDirection: direction);
        await press(tester, 'D$to', between: Duration.zero);
        await tester.pumpAndSettle();
        expectFocus('settings-player.row-0');
        await press(tester, 'DD');
        await _keys(tester, '${from}U');
        expect(shownPage(tester), 'general');
        // The page of another section shows as OK is pressed.
        await press(tester, 'DO', between: Duration.zero);
        await tester.pumpAndSettle();
        expectFocus('settings-player.row-2');
      });

      testWidgets(
        'a row leads to its own section from anywhere on a long page, '
        'and the first one shows the name of the page again',
        (tester) async {
          await _pump(tester, textDirection: direction);
          await _keys(tester, to);
          await press(tester, 'D' * 20);
          await tester.pumpAndSettle();
          expectFocus('settings-general.row-20');
          await _keys(tester, from);
          expectFocus('settings-list.general');
          await _keys(tester, to);
          expectFocus('settings-general.row-20');
          await press(tester, 'U' * 25);
          await tester.pumpAndSettle();
          expectFocus('settings-general.row-0');
          final name = find.descendant(
            of: find.byType(SettingsPageView),
            matching: find.byType(NfRowCaption),
          );
          expect(tester.getTopLeft(name).dy, 68);
        },
      );
    });
  }

  testWidgets('↓, → and ↓ with no frame between, as they queue while a page is '
      'built, end on a section with its page beside it', (tester) async {
    await _pump(tester);
    for (final (logical, physical) in const [
      (LogicalKeyboardKey.arrowDown, PhysicalKeyboardKey.arrowDown),
      (LogicalKeyboardKey.arrowRight, PhysicalKeyboardKey.arrowRight),
      (LogicalKeyboardKey.arrowDown, PhysicalKeyboardKey.arrowDown),
    ]) {
      await tester.sendKeyEvent(
        logical,
        platform: 'android',
        physicalKey: physical,
      );
    }
    // The rest is over before the next frame, as while a slow TV builds a page.
    await restKeys(tester);
    expectFocus('settings-list.late');
    expect(shownPage(tester), 'late');
  });

  testWidgets('↓, → and ↑ with no frame between end on the section they left, '
      'with its page beside it', (tester) async {
    await _pump(tester);
    for (final (logical, physical) in const [
      (LogicalKeyboardKey.arrowDown, PhysicalKeyboardKey.arrowDown),
      (LogicalKeyboardKey.arrowRight, PhysicalKeyboardKey.arrowRight),
      (LogicalKeyboardKey.arrowUp, PhysicalKeyboardKey.arrowUp),
    ]) {
      await tester.sendKeyEvent(
        logical,
        platform: 'android',
        physicalKey: physical,
      );
    }
    await restKeys(tester);
    expectFocus('settings-list.general');
    expect(shownPage(tester), 'general');
  });

  group('Back', () {
    testWidgets('takes one step for each press, from an opened page to the way '
        'out', (tester) async {
      final app = await _pump(tester, location: '/settings/app');
      expectFocus('settings-list.app');
      await _keys(tester, 'RDDO');
      expectFocus('settings-app-deep.row-100');
      await _keys(tester, 'DDD');
      for (final (stop, shown, location) in [
        ('settings-app.deep', 'app', '/settings?at=app'),
        ('settings-list.app', 'app', '/settings?at=app'),
        ('rail.settings', 'app', '/settings?at=app'),
      ]) {
        // The key and then the system's message, as Android 16 sends them.
        await _keys(tester, 'B');
        expectFocus(stop);
        expect((shownPage(tester), _location(app)), (shown, location));
      }
      await _keys(tester, 'B');
      expectFocus('rail.home');
      expect((app.location, app.exits), ('/home', 0));
      await press(tester, 'B');
      expect(app.exits, 1);
    });

    testWidgets('is one step when the message comes before the key, or alone', (
      tester,
    ) async {
      await _pump(tester, location: '/settings/app/deep');
      await _keys(tester, 'R');
      expectFocus('settings-app-deep.row-100');
      await tester.binding.handlePopRoute();
      await tester.sendKeyEvent(
        LogicalKeyboardKey.goBack,
        platform: 'android',
        physicalKey: PhysicalKeyboardKey.escape,
      );
      await restKeys(tester);
      expectFocus('settings-app.deep');
      await tester.binding.handlePopRoute();
      await restKeys(tester);
      expectFocus('settings-list.app');
    });

    testWidgets('from the list, another section or the rail leaves an opened '
        'page open', (tester) async {
      final app = await _pump(tester, location: '/settings/app/deep');
      expectFocus('settings-list.app');
      await _keys(tester, 'U');
      expect(shownPage(tester), 'stremio');
      await _keys(tester, 'B');
      expectFocus('rail.settings');
      await _keys(tester, 'R');
      expectFocus('settings-list.stremio');
      await _keys(tester, 'D');
      expect(shownPage(tester), 'app/deep');
      await _keys(tester, 'BB');
      expectFocus('rail.home');
      // The tab comes back with it.
      await _keys(tester, 'DDDO');
      expect((app.location, shownPage(tester)), ('/settings', 'app/deep'));
      expect(_location(app), '/settings?at=app/deep');
      expectFocus('settings-list.app');
    });
  });

  group('Settings that comes back', () {
    testWidgets('has the focus where it was left, on a row or in the list', (
      tester,
    ) async {
      final app = await _pump(tester);
      final navigator = app.container.read(appNavigatorProvider);
      Future<void> away() async {
        for (final tab in [AppDestination.library, AppDestination.settings]) {
          navigator.goTab(tab);
          await tester.pumpAndSettle();
        }
      }

      await _keys(tester, 'DR');
      await _keys(tester, 'D');
      expectFocus('settings-player.row-1');
      await away();
      expectFocus('settings-player.row-1');
      await _keys(tester, 'LU');
      expectFocus('settings-list.general');
      await away();
      expectFocus('settings-list.general');
      expect(shownPage(tester), 'general');
    });
  });

  // Many TVs cut the edge of the picture off, and none of them says so.
  void expectSafe(WidgetTester tester, String stop) {
    final box = tester.getRect(findStop(stop));
    expect(
      tvSafeArea.contains(box.topLeft) && tvSafeArea.contains(box.bottomRight),
      isTrue,
      reason: '$stop is at $box',
    );
  }

  group('Every section is wholly inside the safe area', () {
    final long = SettingsTree([
      for (var group = 0; group < 4; group++)
        [
          for (var i = 0; i < 6; i++)
            fakeSection('at-$group-$i', fakeRows('at-$group-$i', 3)),
        ],
    ]);
    for (final (name, tree, overrides) in [
      ('as the app has them', appSettings, pageOverrides()),
      (
        'and of a longer list too',
        long,
        [settingsTreeProvider.overrideWithValue(long)],
      ),
    ]) {
      final stops = [
        for (final group in tree.groups)
          for (final section in group) 'settings-list.${section.id}',
      ];

      testWidgets('with the focus on it, $name', (tester) async {
        await _pump(tester, overrides: overrides);
        final name = tester.getRect(find.text('Settings').first);
        final first = tester.getRect(findStop(stops.first));
        for (final stop in stops) {
          if (stop != stops.first) await _keys(tester, 'D');
          expectFocus(stop);
          expectSafe(tester, stop);
          expect(tester.getRect(find.text('Settings').first), name);
        }
        for (final stop in stops.reversed.skip(1)) {
          await _keys(tester, 'U');
          expectFocus(stop);
          expectSafe(tester, stop);
        }
        expect(tester.getRect(findStop(stops.first)), first);
      });

      testWidgets('with its page opened from elsewhere, $name', (tester) async {
        for (final stop in stops) {
          await _pump(
            tester,
            location: '/settings/${stop.split('.').last}',
            overrides: overrides,
          );
          expectSafe(tester, stop);
          await tester.pumpWidget(const SizedBox.shrink());
        }
      });
    }
  });

  testWidgets('and so is every row of a long page', (tester) async {
    await _pump(tester);
    await _keys(tester, 'R');
    for (var row = 0; row < 40; row++) {
      if (row > 0) await _keys(tester, 'D');
      expectFocus('settings-general.row-$row');
      expectSafe(tester, 'settings-general.row-$row');
    }
  });

  group("Home's Manage extensions", () {
    /// The app with the real sections, on Home.
    Future<RouterHarness> atHome(WidgetTester tester) {
      return _pump(tester, location: '/home', overrides: pageOverrides());
    }

    Future<void> manage(WidgetTester tester, RouterHarness app) async {
      app.container
          .read(appNavigatorProvider)
          .openSettings(SettingsPage.extensions);
      await tester.pumpAndSettle();
      expectFocus('settings-skystream.add');
      expect(shownPage(tester), 'skystream');
    }

    /// Back from the page: its section, the rail, Home.
    Future<void> out(WidgetTester tester, RouterHarness app) async {
      for (final stop in [
        'settings-list.skystream',
        'rail.settings',
        'rail.home',
      ]) {
        await _keys(tester, 'B');
        expectFocus(stop);
      }
      expect(app.location, '/home');
    }

    testWidgets('leads into the page the first time, and Back out of it', (
      tester,
    ) async {
      final app = await atHome(tester);
      await manage(tester, app);
      await out(tester, app);
    });

    testWidgets('does so again after Settings was left from the list, and from '
        'another section', (tester) async {
      final app = await atHome(tester);
      await manage(tester, app);
      // Left from the list, on the page's own section.
      await out(tester, app);
      await manage(tester, app);
      // Left from another section, whose page showed.
      await _keys(tester, 'LU');
      expectFocus('settings-list.network');
      expect(shownPage(tester), 'network');
      app.container.read(appNavigatorProvider).goTab(AppDestination.home);
      await tester.pumpAndSettle();
      await manage(tester, app);
      await out(tester, app);
    });
  });

  group('A page that fills late', () {
    testWidgets('has the focus once it can, when the remote went into it', (
      tester,
    ) async {
      await _pump(tester);
      await _keys(tester, 'DDR');
      expect(shownPage(tester), 'late');
      expectFocus('settings-list.late');
      _filled.value = true;
      await tester.pumpAndSettle();
      expectFocus('late.first');
      await _keys(tester, 'L');
      expectFocus('settings-list.late');
    });

    testWidgets('does not take it from whoever went on', (tester) async {
      await _pump(tester);
      await _keys(tester, 'DDR');
      await _keys(tester, 'U');
      expectFocus('settings-list.player');
      _filled.value = true;
      await tester.pumpAndSettle();
      expectFocus('settings-list.player');
    });

    testWidgets(
      'never leaves the focus nowhere, as it opens, fills and closes',
      (tester) async {
        await _pump(tester, location: '/settings/app');
        await _keys(tester, 'RDDDO');
        expect(shownPage(tester), 'app/late');
        expect(focusedStopId(), isNotNull);
        _filled.value = true;
        await tester.pumpAndSettle();
        expectFocus('late.first');
        await _keys(tester, 'D');
        expectFocus('late.second');
        await _keys(tester, 'B');
        expectFocus('settings-app.late');
      },
    );

    testWidgets('is closed by Back while it is empty, and by an arrow and Back '
        'no more', (tester) async {
      final app = await _pump(tester, location: '/settings/app');
      await _keys(tester, 'RDDDO');
      expectFocus('settings-list.app');
      await _keys(tester, 'B');
      expect(shownPage(tester), 'app');
      expectFocus('settings-app.late');

      // Whoever goes on along the list is on the way out.
      await _keys(tester, 'OUB');
      expectFocus('rail.settings');
      expect(_location(app), '/settings?at=app/late');
    });
  });

  testWidgets('a page that a pointer opens is walked by the next arrow, and '
      'stays', (tester) async {
    final app = await _pump(tester, location: '/settings?at=app');
    await tester.tap(
      find.widgetWithText(NfRow, 'deep'),
      kind: PointerDeviceKind.mouse,
    );
    await tester.pumpAndSettle();
    expect(shownPage(tester), 'app/deep');
    await press(tester, 'D');
    await restKeys(tester);
    expect(focusedStopId(), startsWith('settings-app-deep.'));
    expect(
      (shownPage(tester), _location(app)),
      ('app/deep', '/settings?at=app/deep'),
    );
  });

  group('What is built', () {
    testWidgets('as ↓ is held through the list is no page, and then the one it '
        'rests on', (tester) async {
      await _pump(tester);
      final held = await builtBy(tester, () => hold(tester, 'D', repeats: 8));
      expectFocus('settings-list.app');
      expect(
        held.whereType<SettingsPageView>().map((page) => '${page.place}'),
        ['app'],
      );
    });

    testWidgets(
      'with the wait before the first repeat that Android has, is the '
      'page of the section it waits on, and none of those it then passes',
      (tester) async {
        await _pump(tester);
        final held = await builtBy(
          tester,
          () => hold(
            tester,
            'D',
            repeats: 8,
            initialDelay: const Duration(milliseconds: 400),
          ),
        );
        expectFocus('settings-list.app');
        expect(
          held.whereType<SettingsPageView>().map((page) => '${page.place}'),
          ['player', 'app'],
        );
      },
    );

    testWidgets(
      'as → goes into the page that shows is nothing on it, though it '
      'becomes the place',
      (tester) async {
        final app = await _pump(tester);
        await _keys(tester, 'D');
        final built = await builtBy(tester, () => press(tester, 'R'));
        expectFocus('settings-player.row-0');
        expect(_location(app), '/settings?at=player');
        expect(built.whereType<SettingsPageView>(), isEmpty);
        expect(built.whereType<SettingsRowView>(), isEmpty);
      },
    );

    testWidgets('as the page changes is no row of the list but the two whose '
        'tint does', (tester) async {
      await _pump(tester);
      await press(tester, 'D');
      final built = await builtBy(tester, () => restKeys(tester));
      expect(shownPage(tester), 'player');
      final names = [
        for (final text in built.whereType<Text>())
          if (_tree.shownNames.contains(text.data)) text.data,
      ];
      expect(names, unorderedEquals(['general', 'player']));
      expect(built.whereType<SettingsSectionList>(), hasLength(1));
    });

    testWidgets('as the focus goes from row to row is no other row', (
      tester,
    ) async {
      await _pump(tester);
      await _keys(tester, 'RD');
      final built = await builtBy(tester, () => press(tester, 'D'));
      expect(built.whereType<SettingsRowView>(), isEmpty);
      expect(built.whereType<SettingsPageView>(), isEmpty);
      expect(built.whereType<SettingsSectionList>(), isEmpty);
    });
  });

  group('It stands where the plan has it (§4)', () {
    /// Three sections, three, four and two, as when all of Phase 6 is built.
    final whole = SettingsTree([
      for (final (group, count) in [3, 3, 4, 2].indexed)
        [
          for (var index = 0; index < count; index++)
            fakeSection('s$group$index', fakeRows('s$group$index', 12)),
        ],
    ]);

    for (final direction in TextDirection.values) {
      testWidgets(direction.name, (tester) async {
        await _pump(
          tester,
          textDirection: direction,
          overrides: [settingsTreeProvider.overrideWithValue(whole)],
        );
        Rect of(Finder finder) {
          final rect = tester.getRect(finder);
          return direction == TextDirection.ltr
              ? rect
              : Rect.fromLTRB(
                  960 - rect.right,
                  rect.top,
                  960 - rect.left,
                  rect.bottom,
                );
        }

        final title = find.descendant(
          of: find.byType(NfPageHeader),
          matching: find.byType(Text),
        );
        expect((of(title).left, of(title).top), (88, 28));
        expect(of(sectionNamed('s00')), const Rect.fromLTWH(88, 68, 200, 30));
        expect(of(sectionNamed('s01')).top, 102);
        // More room between two groups, and no caption.
        expect(
          of(sectionNamed('s10')).top - of(sectionNamed('s02')).bottom,
          12,
        );
        expect(
          find.descendant(
            of: find.byType(SettingsSectionList),
            matching: find.byType(NfRowCaption),
          ),
          findsNothing,
        );
        // All twelve are on the screen, clear of what a TV may cut off.
        expect(of(sectionNamed('s31')).bottom, 496);

        final name = of(find.byType(NfRowCaption));
        expect((name.left, name.top), (312, 68));
        final first = of(find.byType(NfRow).first);
        expect((first.left, first.width), (312, 588));
        expect(first.top, name.bottom);
        expect(first.height, greaterThanOrEqualTo(48));
        expect(of(find.byType(NfRow).at(1)).top - first.bottom, 6);
        final rail = find.byKey(const ValueKey<String>('nf.railBody'));
        expect(of(rail).right, lessThan(88));
      });
    }

    testWidgets('a page says its name, and an opened one the way to it, over '
        'rows and over a page that draws itself', (tester) async {
      _filled.value = true;
      for (final (location, name) in [
        ('/settings/player', 'player'),
        ('/settings/late', 'late'),
        ('/settings/app/deep', 'app › deep'),
        ('/settings/app/late', 'app › late'),
      ]) {
        await _pump(tester, location: location);
        _filled.value = true;
        await tester.pumpAndSettle();
        final caption = find.descendant(
          of: find.byType(SettingsPageView),
          matching: find.byType(NfRowCaption),
        );
        expect(
          find.descendant(
            of: caption,
            matching: find.text(name, findRichText: true),
          ),
          findsOneWidget,
          reason: location,
        );
        expect(tester.getTopLeft(caption).dy, 68, reason: location);
        // There is no Back to press: the remote has one.
        expect(find.byType(NfPageHeader), findsOneWidget, reason: location);
      }
    });
  });
}

extension on SettingsTree {
  /// What the sections are called, which is their ids here.
  Set<String> get shownNames => {
    for (final group in groups)
      for (final section in group) section.id,
  };
}
