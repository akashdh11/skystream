// Settings with two panes, for touch, a mouse and a keyboard (plan 6A, Task
// 6A-7): what a click, the arrow keys, a link and the way back to the tab show
// beside the list (R4), where the focus goes (R5, §5), what Back does, and the
// places and widths of §4. The two rules alone, which page shows and what Back
// means, are settings_pane_rules_test.dart's, the panes in the app, with its
// pill, its links and Esc, settings_panes_route_test.dart's, and a TV
// settings_tv_test.dart's.
import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/gestures.dart' show kBackMouseButton;
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart' show FocusGroup, NfPageHeader, NfRow;
import 'package:sky_test/sky_test.dart'
    show
        FormFactorPreset,
        MaterialUiFinders,
        expectFocus,
        focusedStopId,
        hold,
        press;
import 'package:skystream/common/settings/settings.dart';
import 'package:skystream/features/settings/presentation/settings_page_view.dart';
import 'package:skystream/features/settings/presentation/settings_panes.dart';
import 'package:skystream/features/settings/presentation/settings_section_list.dart';
import 'package:skystream/features/settings/settings.dart';

import '../../support/app_golden.dart';
import '../../support/builds.dart';
import '../../support/settings_fakes.dart';
import 'support/panes_host.dart';

/// Something that rows are shown by, on at first.
final class _Flag extends Notifier<bool> {
  @override
  bool build() => true;

  void turn({required bool on}) => state = on;
}

final _flag = NotifierProvider<_Flag, bool>(_Flag.new);

/// General is long. `coming` is there while the flag is on. The last section has
/// a page `deep` between its rows.
final _tree = SettingsTree([
  [
    fakeSection('general', fakeRows('general', 40)),
    fakeSection('player', fakeRows('player', 3)),
  ],
  [
    fakeSection('coming', [
      ActionRow(
        id: 'coming.row',
        icon: fakeRows('coming', 1).single.icon,
        title: (_) => 'coming row',
        onPressed: (_, _) async {},
        shownWhen: (scope) => scope.watch(_flag),
      ),
    ]),
  ],
  [fakeSection('stremio', fakeRows('stremio', 3))],
  [
    fakeSection('app', [
      ...fakeRows('app', 2),
      fakePageRow('app', fakePage('deep', fakeRows('app', 40, from: 100))),
      ...fakeRows('app', 2, from: 2),
    ]),
  ],
]);

/// How much waits in the section `waits`.
final class _Waiting extends Notifier<int> {
  @override
  int build() => 0;

  void put(int count) => state = count;
}

final _waiting = NotifierProvider<_Waiting, int>(_Waiting.new);

/// The dot at the end of a section that waits for the person.
final Finder _dot = find.byKey(const ValueKey<String>('settings.attention'));

/// Settings at [place] in a window like [preset].
Future<PanesHostState> _pump(
  WidgetTester tester, {
  String? place,
  SettingsTree? tree,
  FormFactorPreset preset = FormFactorPreset.desktop,
  Locale? locale,
}) => pumpPanes(
  tester,
  place: place,
  tree: tree ?? _tree,
  preset: preset,
  locale: locale,
);

/// Clicks the section [id] in the list.
Future<void> _click(
  WidgetTester tester,
  String id, {
  PointerDeviceKind kind = PointerDeviceKind.mouse,
}) async {
  await tester.tap(sectionNamed(id), kind: kind);
  await tester.pumpAndSettle();
}

/// How far the page [group] is scrolled.
double _offsetOf(WidgetTester tester, String group) => tester
    .state<ScrollableState>(
      find.descendant(
        of: find.byWidgetPredicate(
          (widget) => widget is FocusGroup && widget.id == group,
        ),
        matching: find.byType(Scrollable),
      ),
    )
    .position
    .pixels;

void main() {
  setUpAll(loadAppTestFonts);

  group('A click', () {
    testWidgets('shows the page of the section in the next frame, makes it the '
        'place, and takes no focus', (tester) async {
      final host = await _pump(tester);
      expect([shownPage(tester), host.went], ['general', isEmpty]);
      await tester.tap(sectionNamed('player'), kind: PointerDeviceKind.mouse);
      await tester.pump();
      expect(
        [shownPage(tester), host.went],
        [
          'player',
          ['player'],
        ],
      );
      await tester.pumpAndSettle();
      expect(focusedStopId(), isNull);

      // Again on the same one: there is nothing to do.
      await _click(tester, 'player', kind: PointerDeviceKind.touch);
      expect(
        [shownPage(tester), host.went],
        [
          'player',
          ['player'],
        ],
      );
    });

    testWidgets('on the section of an open page closes the page', (
      tester,
    ) async {
      final host = await _pump(tester, place: 'app/deep');
      expect(shownPage(tester), 'app/deep');
      await _click(tester, 'app');
      expect(
        [shownPage(tester), host.went],
        [
          'app',
          ['app'],
        ],
      );
    });

    testWidgets('after the keys rested elsewhere brings the open page of its '
        'section back, and the next one closes it', (tester) async {
      final host = await _pump(tester, place: 'app/deep');
      await press(tester, 'DU');
      await restKeys(tester);
      expect([shownPage(tester), host.went], ['stremio', isEmpty]);
      await _click(tester, 'app');
      expect([shownPage(tester), host.went], ['app/deep', isEmpty]);
      await _click(tester, 'app');
      expect(
        [shownPage(tester), host.went],
        [
          'app',
          ['app'],
        ],
      );
    });

    testWidgets('shows what is clicked while the keys rest on another, and the '
        'rest is over', (tester) async {
      final host = await _pump(tester);
      await press(tester, 'DD', between: Duration.zero);
      // Before the time is over that the keys have to rest.
      await _click(tester, 'stremio');
      await restKeys(tester);
      expect(
        [shownPage(tester), host.went],
        [
          'stremio',
          ['stremio'],
        ],
      );
    });

    testWidgets('takes a focus that no longer shows along, so the next key '
        'starts from the section clicked, and no other key brings the last one '
        'back', (tester) async {
      final host = await _pump(tester);
      await press(tester, 'D');
      expectFocus('settings-list.general');
      Future<void> pressCommand() async {
        await tester.sendKeyEvent(LogicalKeyboardKey.metaLeft);
        await restKeys(tester);
      }

      await _click(tester, 'stremio');
      await pressCommand();
      expect(
        [shownPage(tester), host.went],
        [
          'stremio',
          ['stremio'],
        ],
      );
      // The keys were in the page that the click takes away.
      await press(tester, 'R');
      expectFocus('settings-stremio.row-0');
      await _click(tester, 'general');
      await pressCommand();
      expect(shownPage(tester), 'general');
      await press(tester, 'D');
      expectFocus('settings-list.player');
      await _click(tester, 'stremio');
      // A link leads on without a click in the list.
      host.link('player');
      await tester.pumpAndSettle();
      await pressCommand();
      expect(shownPage(tester), 'player');
      await press(tester, 'D');
      expectFocus('settings-list.coming');
    });

    testWidgets(
      'of another button on a page that only shows is no work on it',
      (tester) async {
        final host = await _pump(tester, place: 'app/deep');
        await press(tester, 'DU');
        await restKeys(tester);
        expect(shownPage(tester), 'stremio');
        final back = await tester.startGesture(
          tester.getCenter(find.byType(SettingsPageView)),
          kind: PointerDeviceKind.mouse,
          buttons: kBackMouseButton,
        );
        await back.up();
        await tester.pumpAndSettle();
        expect(host.went, isEmpty);
      },
    );

    testWidgets('on a page that only shows makes it the place', (tester) async {
      final host = await _pump(tester, place: 'app/deep');
      await press(tester, 'DU');
      await restKeys(tester);
      expect([shownPage(tester), host.went], ['stremio', isEmpty]);
      await tester.tap(find.widgetWithText(NfRow, 'stremio row 1'));
      await tester.pumpAndSettle();
      expect(
        [shownPage(tester), host.went],
        [
          'stremio',
          ['stremio'],
        ],
      );
    });

    testWidgets('opens a page beside the list, and its Back closes it', (
      tester,
    ) async {
      final host = await _pump(tester, place: 'app');
      expect(find.byMaterialTooltip('Back'), findsNothing);
      await tester.tap(find.widgetWithText(NfRow, 'deep'));
      await tester.pumpAndSettle();
      expect(shownPage(tester), 'app/deep');
      await tester.tap(find.byMaterialTooltip('Back'));
      await tester.pumpAndSettle();
      expect(
        [shownPage(tester), host.went],
        [
          'app',
          ['app/deep', 'app'],
        ],
      );
    });

    for (final (before, keys) in [
      ('after no key at all', ''),
      ('though the keys were in the list', 'D'),
    ]) {
      testWidgets('that opens a page has the next arrow walk it, and leave it '
          'for no other section, $before', (tester) async {
        final host = await _pump(tester, place: 'app');
        if (keys.isNotEmpty) await press(tester, keys);
        await restKeys(tester);
        await tester.tap(
          find.widgetWithText(NfRow, 'deep'),
          kind: PointerDeviceKind.mouse,
        );
        await tester.pumpAndSettle();
        // Where Enter and Space do no harm while nobody sees the focus.
        expect(focusedStopId(), 'settings-app-deep.back');

        await press(tester, 'D');
        await restKeys(tester);
        expectFocus('settings-app-deep.row-100');
        await press(tester, 'D');
        await restKeys(tester);
        expectFocus('settings-app-deep.row-101');
        expect(
          [shownPage(tester), host.went],
          [
            'app/deep',
            ['app/deep'],
          ],
        );
      });
    }
  });

  testWidgets('a mouse over a section changes nothing', (tester) async {
    final host = await _pump(tester);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    await mouse.moveTo(tester.getCenter(sectionNamed('player')));
    await restKeys(tester);
    expect([shownPage(tester), host.went], ['general', isEmpty]);
  });

  group('The keys', () {
    testWidgets('begin on the section whose page shows when they come from '
        'nowhere, and pass the list in one step with Tab', (tester) async {
      final host = await _pump(tester, place: 'app/deep');
      await press(tester, 'D');
      await restKeys(tester);
      expectFocus('settings-list.app');
      expect([shownPage(tester), host.went], ['app/deep', isEmpty]);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
      expectFocus('settings-app-deep.back');
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await tester.pumpAndSettle();
      expectFocus('settings-list.app');
      expect([shownPage(tester), host.went], ['app/deep', isEmpty]);
    });

    testWidgets('show the page of a section they have rested on for 150 ms, '
        'and write no location', (tester) async {
      final host = await _pump(tester);
      await press(tester, 'DD', between: Duration.zero);
      expectFocus('settings-list.player');
      await tester.pump(const Duration(milliseconds: 149));
      expect(shownPage(tester), 'general');
      // The next one starts the time again.
      await press(tester, 'D', between: Duration.zero);
      await tester.pump(const Duration(milliseconds: 149));
      expect(shownPage(tester), 'general');
      await tester.pump(const Duration(milliseconds: 1));
      await tester.pump();
      expect([shownPage(tester), host.went], ['coming', isEmpty]);
      expectFocus('settings-list.coming');
    });

    testWidgets('held down build none of the pages they pass', (tester) async {
      await _pump(tester);
      final built = await builtBy(tester, () async {
        await hold(tester, 'D', repeats: 6);
        await tester.pump(settingsRest);
      });
      expectFocus('settings-list.app');
      expect(
        [
          for (final page in built.whereType<SettingsPageView>())
            '${page.place}',
        ],
        ['app'],
      );
    });

    testWidgets('go into the page before it shows, and come back to it on the '
        'row that was left', (tester) async {
      final host = await _pump(tester);
      await press(tester, 'DDR', between: Duration.zero);
      await tester.pumpAndSettle();
      expect(
        [shownPage(tester), host.went],
        [
          'player',
          ['player'],
        ],
      );
      expectFocus('settings-player.row-0');
      await press(tester, 'DL');
      expectFocus('settings-list.player');
      await press(tester, 'O');
      await tester.pumpAndSettle();
      expectFocus('settings-player.row-1');
      expect(host.went, ['player']);
    });

    for (final (direction, locale, to, from) in [
      ('left to right', const Locale('en'), 'R', 'L'),
      ('right to left', const Locale('ar'), 'L', 'R'),
    ]) {
      testWidgets('lead from any row to the section, and not to the one beside '
          'the row ($direction)', (tester) async {
        await _pump(tester, place: 'player', locale: locale);
        await press(tester, 'DU');
        await restKeys(tester);
        await press(tester, to);
        await tester.pumpAndSettle();
        expectFocus('settings-general.row-0');
        await press(tester, 'D' * 20);
        await tester.pumpAndSettle();
        expectFocus('settings-general.row-20');
        await press(tester, from);
        expectFocus('settings-list.general');
        // There is nothing on the other side: the press stays in Settings.
        await press(tester, from);
        expectFocus('settings-list.general');
      });
    }

    testWidgets('rest on the section of an open page: the page shows again, '
        'and they go into it', (tester) async {
      final host = await _pump(tester, place: 'app/deep');
      await press(tester, 'DU');
      await restKeys(tester);
      expect(shownPage(tester), 'stremio');
      await press(tester, 'D');
      await restKeys(tester);
      expectFocus('settings-list.app');
      expect(shownPage(tester), 'app/deep');
      await press(tester, 'R');
      await tester.pumpAndSettle();
      expectFocus('settings-app-deep.row-100');
      expect(host.went, isEmpty);
    });

    testWidgets('open a page and go into it, and the row that opened it has '
        'them again when it closes', (tester) async {
      final host = await _pump(tester, place: 'app');
      await press(tester, 'DRDDO');
      await tester.pumpAndSettle();
      expect(shownPage(tester), 'app/deep');
      expectFocus('settings-app-deep.row-100');
      // Its Back stands over the first row.
      await press(tester, 'U');
      expectFocus('settings-app-deep.back');
      await press(tester, 'O');
      await tester.pumpAndSettle();
      expect(host.went, ['app/deep', 'app']);
      expectFocus('settings-app.deep');
    });

    testWidgets(
      'that go by Tab into a page that only shows make it the place',
      (tester) async {
        final host = await _pump(tester);
        await press(tester, 'DDDDD');
        await restKeys(tester);
        expectFocus('settings-list.app');
        expect([shownPage(tester), host.went], ['app', isEmpty]);
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pumpAndSettle();
        expect(focusedStopId(), startsWith('settings-app.'));
        expect(
          [shownPage(tester), host.went],
          [
            'app',
            ['app'],
          ],
        );
      },
    );
  });

  testWidgets('Tab before the keys have rested goes into the page of the '
      'section they are on, and not into the one that still shows', (
    tester,
  ) async {
    final host = await _pump(tester, place: 'general');
    await press(tester, 'D');
    await restKeys(tester);
    await press(tester, 'D', between: Duration.zero);
    expectFocus('settings-list.player');
    expect(shownPage(tester), 'general');
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pumpAndSettle();
    expect(focusedStopId(), startsWith('settings-player.'));
    expect(
      [shownPage(tester), host.went],
      [
        'player',
        ['player'],
      ],
    );
  });

  group('Back', () {
    testWidgets("closes an open page with a finger or a mouse, and isn't "
        "Settings' after that", (tester) async {
      final host = await _pump(tester, place: 'app/deep');
      expect(await pressBack(tester), isTrue);
      expect(
        [shownPage(tester), host.went],
        [
          'app',
          ['app'],
        ],
      );
      expect(focusedStopId(), isNull);
      expect(await pressBack(tester), isFalse);
      expect(host.went, ['app']);
    });

    testWidgets('leads with keys from the page to the row that opened it, to '
        'the section, and out', (tester) async {
      final host = await _pump(tester, place: 'app/deep');
      await press(tester, 'DR');
      await tester.pumpAndSettle();
      expectFocus('settings-app-deep.row-100');
      expect(await pressBack(tester), isTrue);
      expectFocus('settings-app.deep');
      expect(
        [shownPage(tester), host.went],
        [
          'app',
          ['app'],
        ],
      );
      expect(await pressBack(tester), isTrue);
      expectFocus('settings-list.app');
      expect(await pressBack(tester), isFalse);
      expect(
        [shownPage(tester), host.went],
        [
          'app',
          ['app'],
        ],
      );
    });

    testWidgets('from the list closes no page, on show or not', (tester) async {
      final host = await _pump(tester, place: 'app/deep');
      await press(tester, 'DU');
      await restKeys(tester);
      expect(shownPage(tester), 'stremio');
      expect(await pressBack(tester), isFalse);
      await press(tester, 'D');
      await restKeys(tester);
      expect(shownPage(tester), 'app/deep');
      expect(await pressBack(tester), isFalse);
      expect([shownPage(tester), host.went], ['app/deep', isEmpty]);
    });
  });

  // Plan 6C, R7: an extension hub checks for updates by itself only where the
  // person is, and not where their keys pass by.
  group('A page that draws itself', () {
    /// `drawn` after `general`, and what it was told each time it was built:
    /// whether it is the place.
    (SettingsTree, List<bool>) drawn() {
      final told = <bool>[];
      final page = SettingsPageSpec.body(
        id: 'drawn',
        title: (_) => 'drawn',
        body: (_) => Builder(
          builder: (context) {
            final place = SettingsBodyPlace.of(context);
            told.add(place.chosen);
            return Column(
              children: [
                NfRow(title: 'one', stopId: 'drawn.one', onTap: () {}),
                NfRow(
                  title: 'on',
                  stopId: 'drawn.on',
                  onTap: () => place.open('deep'),
                ),
              ],
            );
          },
        ),
      );
      final section = SettingsSection(
        id: 'drawn',
        title: (_) => 'drawn',
        line: (_, _) => 'drawn line',
        icon: fakeRows('drawn', 1).single.icon,
        page: page,
      );
      return (
        SettingsTree([
          [fakeSection('general', fakeRows('general', 3)), section],
        ]),
        told,
      );
    }

    testWidgets('knows that it is only shown while the keys rest on its '
        'section, and that it is the place once they go in', (tester) async {
      final (tree, told) = drawn();
      final host = await _pump(tester, tree: tree);
      await press(tester, 'DD');
      await restKeys(tester);
      expect([shownPage(tester), host.went], ['drawn', isEmpty]);
      expect(told, [false]);
      await press(tester, 'R');
      await tester.pumpAndSettle();
      expect(host.went, ['drawn']);
      expect(told, [false, true]);
    });

    testWidgets('is the place at once when its section is clicked', (
      tester,
    ) async {
      final (tree, told) = drawn();
      await _pump(tester, tree: tree);
      await _click(tester, 'drawn');
      expect(told, [true]);
    });

    testWidgets('that only shows is chosen by a press inside it', (
      tester,
    ) async {
      final (tree, told) = drawn();
      final host = await _pump(tester, tree: tree);
      await press(tester, 'DD');
      await restKeys(tester);
      expect(told, [false]);
      await tester.tap(find.text('one'));
      await tester.pumpAndSettle();
      expect(host.went, ['drawn']);
      expect(told, [false, true]);
    });

    testWidgets('is always the place where it is a page of its own', (
      tester,
    ) async {
      final (tree, told) = drawn();
      final went = <String>[];
      await pumpAppScreen(
        tester,
        SettingsPlacePage(
          tree: tree,
          place: placeAt('drawn'),
          onGo: (place) => went.add('$place'),
        ),
      );
      expect(told, [true]);
      await tester.tap(find.text('on'));
      expect(went, ['drawn/deep']);
    });

    /// One that has a page of its own at `deep`, called "Deep", and says where
    /// it stands: `chosen page`.
    SettingsTree withPages() => SettingsTree([
      [
        fakeSection('general', fakeRows('general', 3)),
        SettingsSection(
          id: 'drawn',
          title: (_) => 'drawn',
          line: (_, _) => 'drawn line',
          icon: fakeRows('drawn', 1).single.icon,
          page: SettingsPageSpec.body(
            id: 'drawn',
            title: (_) => 'drawn',
            hasPage: (part) => part == 'deep',
            pageTitle: (_, _, part) => 'Deep',
            body: (context) {
              final SettingsBodyPlace(:page, :chosen, :open, :close) =
                  SettingsBodyPlace.of(context);
              return Column(
                children: [
                  Text('at $page $chosen'),
                  NfRow(
                    title: 'one',
                    stopId: 'settings-drawn.one',
                    onTap: () {},
                  ),
                  NfRow(
                    title: page == null ? 'on' : 'out',
                    stopId: page == null
                        ? 'settings-drawn.deep.open'
                        : 'settings-drawn-deep.out',
                    onTap: page == null ? () => open('deep') : close,
                  ),
                ],
              );
            },
          ),
        ),
      ],
    ]);

    testWidgets('opens a page of its own beside the list, with its name and a '
        'Back, and comes back to the row that opened it', (tester) async {
      final host = await _pump(tester, tree: withPages(), place: 'drawn');
      expect(find.text('at null true'), findsOneWidget);
      await tester.tap(find.text('on'));
      await tester.pumpAndSettle();
      expect(host.went, ['drawn/deep']);
      expect(find.text('at deep true'), findsOneWidget);
      expect(find.textContaining('Deep', findRichText: true), findsWidgets);

      // Back, with keys: the focus is on the row again.
      await press(tester, 'D');
      await tester.pumpAndSettle();
      await tester.tap(find.text('out'));
      await tester.pumpAndSettle();
      expect(host.went.last, 'drawn');
      expect(find.text('at null true'), findsOneWidget);
    });

    testWidgets('and as a page over it, which closes to where it was', (
      tester,
    ) async {
      final went = <String>[];
      await pumpAppScreen(
        tester,
        SettingsPlacePage(
          tree: withPages(),
          place: placeAt('drawn/deep'),
          onGo: (place) => went.add('$place'),
        ),
      );
      expect(find.text('at deep true'), findsOneWidget);
      expect(find.text('Deep'), findsOneWidget);
      await tester.tap(find.text('out'));
      expect(went, ['drawn']);
    });
  });

  group('A page opened from elsewhere in the app', () {
    testWidgets('has the focus with keys, and not with a finger or a mouse', (
      tester,
    ) async {
      final host = await _pump(tester);
      host
        ..note.leave(placeAt('player'))
        ..link('player');
      await tester.pumpAndSettle();
      expect(shownPage(tester), 'player');
      expect(focusedStopId(), isNull);

      await press(tester, 'D');
      expectFocus('settings-list.player');
      host
        ..note.leave(placeAt('stremio'))
        ..link('stremio');
      await tester.pumpAndSettle();
      expect(shownPage(tester), 'stremio');
      expectFocus('settings-stremio.row-0');
      expect(host.went, isEmpty);
    });

    testWidgets('has it too when Settings comes on show with it, and when the '
        'location was that already', (tester) async {
      final host = await _pump(tester, place: 'player');
      await press(tester, 'DU');
      await restKeys(tester);
      expect(shownPage(tester), 'general');
      host.show(on: false);
      await tester.pumpAndSettle();
      host.note.leave(placeAt('player'));
      await tester.pumpAndSettle();
      host.show(on: true);
      await tester.pumpAndSettle();
      expect(shownPage(tester), 'player');
      expectFocus('settings-player.row-0');
    });

    testWidgets('is the page that shows, whatever the keys rested on', (
      tester,
    ) async {
      final host = await _pump(tester, place: 'player');
      await press(tester, 'DD');
      await restKeys(tester);
      expect(shownPage(tester), 'coming');
      host.link('app/deep');
      await tester.pumpAndSettle();
      expect(shownPage(tester), 'app/deep');
    });
  });

  group('A tab that comes back', () {
    testWidgets('shows what the keys rested on, unless a link came meanwhile', (
      tester,
    ) async {
      final host = await _pump(tester, place: 'app/deep');
      await press(tester, 'DU');
      await restKeys(tester);
      expect(shownPage(tester), 'stremio');
      Future<void> away([void Function()? meanwhile]) async {
        host.show(on: false);
        await tester.pumpAndSettle();
        meanwhile?.call();
        await tester.pumpAndSettle();
        host.show(on: true);
        await tester.pumpAndSettle();
      }

      await away();
      expect([shownPage(tester), host.went], ['stremio', isEmpty]);
      await away(() => host.link('player'));
      expect([shownPage(tester), host.went], ['player', isEmpty]);
    });

    testWidgets('shows the section shown last where the location names none, '
        'as after a second tap on Settings', (tester) async {
      final host = await _pump(tester, place: 'app/deep')
        ..link(null);
      await tester.pumpAndSettle();
      expect(shownPage(tester), 'app');
      host.show(on: false);
      await tester.pumpAndSettle();
      host.show(on: true);
      await tester.pumpAndSettle();
      expect([shownPage(tester), host.went], ['app', isEmpty]);
    });

    testWidgets('has each page where it was scrolled to, as another section '
        'and back does', (tester) async {
      final host = await _pump(tester);
      await tester.drag(find.byType(SettingsPageView), const Offset(0, -500));
      await tester.pumpAndSettle();
      final left = _offsetOf(tester, 'settings-general');
      expect(left, greaterThan(400));
      await _click(tester, 'app');
      expect(_offsetOf(tester, 'settings-app'), 0);
      await _click(tester, 'general');
      expect(_offsetOf(tester, 'settings-general'), left);
      host.show(on: false);
      await tester.pumpAndSettle();
      host.show(on: true);
      await tester.pumpAndSettle();
      expect(_offsetOf(tester, 'settings-general'), left);
    });
  });

  testWidgets('a section that goes while its page shows gives way to the first '
      'one there is', (tester) async {
    final host = await _pump(tester, place: 'coming');
    expect(shownPage(tester), 'coming');
    ProviderScope.containerOf(
      tester.element(find.byType(SettingsScreen)),
      listen: false,
    ).read(_flag.notifier).turn(on: false);
    await tester.pumpAndSettle();
    expect(sectionNamed('coming'), findsNothing);
    expect([shownPage(tester), host.went], ['general', isEmpty]);
  });

  testWidgets('a section out of view that a link opens is scrolled into it, '
      'clear of the chrome', (tester) async {
    final host = await _pump(
      tester,
      tree: SettingsTree([
        [
          for (var index = 0; index < 30; index++)
            fakeSection('s$index', fakeRows('s$index', 1)),
        ],
      ]),
    );
    final window = tester.view.physicalSize / tester.view.devicePixelRatio;
    for (final id in ['s29', 's0', 's17']) {
      host.link(id);
      await tester.pumpAndSettle();
      final row = tester.getRect(sectionNamed(id));
      expect(row.top, greaterThanOrEqualTo(80), reason: id);
      expect(row.bottom, lessThanOrEqualTo(window.height), reason: id);
    }
  });

  testWidgets('the list, the gap and the page have the widths of the plan, and '
      'the page gives way in a narrow window and stands in the middle of a wide '
      'one', (tester) async {
    // The gutter, the list and the page, in dp (plan 6A, §4). In the middle: the
    // owner's word of 26 December 2026.
    for (final (preset, width, list, page) in [
      (
        FormFactorPreset.tabletLandscape,
        1194.0,
        (32.0, 300.0),
        (324.0, 1162.0),
      ),
      (FormFactorPreset.tabletLandscape, 840.0, (32.0, 300.0), (324.0, 808.0)),
      (FormFactorPreset.desktop, 1440.0, (48.0, 328.0), (368.0, 1392.0)),
      (FormFactorPreset.desktop, 1920.0, (48.0, 328.0), (608.0, 1632.0)),
      (FormFactorPreset.desktop, 3008.0, (48.0, 328.0), (1152.0, 2176.0)),
      (FormFactorPreset.desktop, 5120.0, (48.0, 328.0), (2208.0, 3232.0)),
      (FormFactorPreset.desktop, 840.0, (48.0, 328.0), (368.0, 792.0)),
    ]) {
      for (final locale in [const Locale('en'), const Locale('ar')]) {
        await _pump(tester, preset: preset, locale: locale);
        tester.view.physicalSize = Size(
          width * tester.view.devicePixelRatio,
          tester.view.physicalSize.height,
        );
        await tester.pumpAndSettle();
        final reason = '${preset.name}, $width wide, $locale';
        (double, double) across(Finder finder) {
          final Rect(:left, :right) = tester.getRect(finder);
          return locale.languageCode == 'ar'
              ? (width - right, width - left)
              : (left, right);
        }

        expect(across(sectionNamed('general')), list, reason: reason);
        expect(across(find.byType(NfRow).first), page, reason: reason);
        final name = find.descendant(
          of: find.byType(NfPageHeader),
          matching: find.text('general'),
        );
        expect(across(name).$1, page.$1, reason: reason);
      }
    }
  });

  testWidgets('a page keeps its place, its rows and the focus while the window '
      'is drawn to another shape', (tester) async {
    await _pump(
      tester,
      tree: SettingsTree([
        [fakeSection('general', fakeRows('general', 60))],
      ]),
    );
    await press(tester, 'RR${'D' * 30}');
    await tester.pumpAndSettle();
    final focused = focusedStopId();
    expect(focused, 'settings-general.row-30');
    final list = tester.state<ScrollableState>(
      find.descendant(
        of: find.byType(SettingsPageView),
        matching: find.byType(Scrollable),
      ),
    );
    final row = tester.element(find.text('general row 30'));
    final at = list.position.pixels;
    expect(at, greaterThan(0));
    for (final window in const [
      Size(1920, 900),
      Size(5120, 900),
      Size(1080, 1920),
      Size(3840, 900),
      Size(840, 900),
      Size(1440, 900),
    ]) {
      tester.view.physicalSize = window * tester.view.devicePixelRatio;
      await tester.pumpAndSettle();
      expect(focusedStopId(), focused, reason: '$window');
      expect(
        tester.element(find.text('general row 30')),
        same(row),
        reason: '$window',
      );
      expect(list.position.pixels, at, reason: '$window');
    }
  });

  testWidgets('names wrap at twice the text size and are never cut', (
    tester,
  ) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    // Each is called what its id says, and an address holds 100 characters.
    const long = 'accounts-and-networks-and-all-that-goes-with-it';
    await _pump(
      tester,
      place: '$long/$long',
      preset: FormFactorPreset.tabletLandscape,
      tree: SettingsTree([
        [
          fakeSection(long, [
            fakePageRow(long, fakePage(long, fakeRows(long, 2))),
          ]),
        ],
      ]),
    );
    tester.view.physicalSize = Size(
      840 * tester.view.devicePixelRatio,
      tester.view.physicalSize.height,
    );
    await tester.pumpAndSettle();
    final names = tester.renderObjectList<RenderParagraph>(
      find.descendant(
        of: find.byType(SettingsSectionList),
        matching: find.byType(RichText),
      ),
    );
    expect(names, isNotEmpty);
    for (final name in names) {
      expect(name.didExceedMaxLines, isFalse);
    }
  });

  // Plan 6C-12, R13.
  testWidgets('a section in which something waits for the person has a dot at '
      'its end, and a screen reader hears how much', (tester) async {
    final handle = tester.ensureSemantics();
    Finder dotIn(String id) =>
        find.descendant(of: sectionNamed(id), matching: _dot);
    await _pump(
      tester,
      tree: SettingsTree([
        [
          fakeSection('plain', fakeRows('plain', 1)),
          fakeSection(
            'waits',
            fakeRows('waits', 1),
            attention: (scope) => scope.watch(_waiting),
          ),
        ],
      ]),
    );
    final height = tester.getSize(sectionNamed('waits')).height;
    expect(_dot, findsNothing);

    final waiting = ProviderScope.containerOf(
      tester.element(find.byType(SettingsSectionList)),
    ).read(_waiting.notifier);
    waiting.put(2);
    await tester.pumpAndSettle();
    expect(dotIn('waits'), findsOneWidget);
    expect(dotIn('plain'), findsNothing);
    expect(
      tester.getRect(dotIn('waits')).right,
      tester.getRect(sectionNamed('waits')).right - 16,
    );
    expect(tester.getSize(sectionNamed('waits')).height, height);
    expect(
      tester.getSemantics(sectionName('waits')).label,
      allOf(contains('waits'), contains('2 need attention')),
    );

    waiting.put(0);
    await tester.pumpAndSettle();
    expect(_dot, findsNothing);
    handle.dispose();
  });

  testWidgets(
    'a screen reader hears which section is selected, the name of the '
    'page as a heading, and a page that was chosen as a new one',
    (tester) async {
      final handle = tester.ensureSemantics();
      final host = await _pump(tester);
      bool announced(String name) => find.semantics
          .byPredicate(
            (node) =>
                node.label == name &&
                node.getSemanticsData().flagsCollection.namesRoute,
          )
          .evaluate()
          .isNotEmpty;
      expect(announced('Settings'), isTrue);
      expect(
        tester.getSemantics(sectionName('general')),
        isSemantics(label: 'general', isSelected: true, isButton: true),
      );
      expect(
        tester.getSemantics(sectionName('player')),
        isSemantics(label: 'player', isSelected: false),
      );
      // The page is there as Settings opens: it is no news.
      expect(announced('general'), isFalse);
      // Nor is one that is only looked at from the list.
      await press(tester, 'DD');
      await restKeys(tester);
      expect(shownPage(tester), 'player');
      expect(announced('player'), isFalse);

      await press(tester, 'O');
      await tester.pumpAndSettle();
      expect(host.went, ['player']);
      expect(announced('player'), isTrue);

      // One that another part of the app opened is, as the tab comes on show.
      host.show(on: false);
      await tester.pumpAndSettle();
      host
        ..note.leave(placeAt('stremio'))
        ..link('stremio')
        ..show(on: true);
      await tester.pumpAndSettle();
      expect(announced('stremio'), isTrue);
      host.link('player');
      await tester.pumpAndSettle();
      expect(
        find.semantics
            .byPredicate(
              (node) =>
                  node.label == 'player' &&
                  node.getSemanticsData().headingLevel == 1,
            )
            .evaluate(),
        hasLength(1),
      );
      handle.dispose();
    },
  );
}
