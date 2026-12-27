// Plan 5A, task 5A-10 (5A-R10 and 5A-R11): the menu of a row under Library's
// Downloads, and picking several of them, over the app's own router.

// Library's tab and its ticks can lie in a scope of their own, over a title. These
// tests read the app's own.
// ignore_for_file: riverpod_lint/provider_dependencies

import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart'
    show NfCheckValue, NfMediaRow, NfMenuRow, NfSheetSurface, NfToolbar;
import 'package:sky_core/sky_core.dart'
    show AppDestination, DownloadPhase, LibraryTab;
import 'package:sky_test/sky_test.dart';
import 'package:skystream/common/downloads/saved_files.dart';
import 'package:skystream/common/navigation/app_navigator_provider.dart';
import 'package:skystream/features/library/application/downloads_selection.dart';
import 'package:skystream/features/library/application/library_downloads.dart';
import 'package:skystream/features/library/application/library_tab.dart';
import 'package:skystream/features/library/presentation/download_row.dart';
import 'package:skystream/features/library/presentation/downloads_bar.dart';
import 'package:skystream/features/library/presentation/library_screen.dart';
import 'package:skystream/l10n/generated/app_localizations_en.dart';

import '../../support/player_probe.dart' show PlayerProbe;
import '../../support/system_back.dart';
import 'support/downloads.dart';
import 'support/downloads_page.dart';
import 'support/library_harness.dart' show tabStop;

final _l10n = AppLocalizationsEn();

const _phone = FormFactorPreset.phonePortrait;
const _tv = FormFactorPreset.tv;
const _desktop = FormFactorPreset.desktop;

const _limit = Timeout(Duration(seconds: 60));

const _showKey = 'https://made.test/Show';

extension on DownloadsPage {
  Set<String>? get ticked => container.read(downloadsSelectionProvider)?.ids;

  NfMediaRow rowAt(String key) => tester.widget(
    find.descendant(of: line(key), matching: find.byType(NfMediaRow)),
  );

  NfCheckValue? checkOf(String key) => rowAt(key).check;

  /// Opens the menu of the row [key] by its ⋯.
  Future<void> openMenu(String key) async {
    await tester.tap(findStop(rowStopOf(key, 'more')));
    await tester.pumpAndSettle();
  }

  Future<void> tapText(String text) async {
    await tester.tap(find.text(text));
    await tester.pumpAndSettle();
  }

  Future<void> tapRow(String key) async {
    await tester.tap(findStop(rowStopOf(key)));
    await tester.pumpAndSettle();
  }

  Future<void> tapBar(String action) async {
    await tester.tap(findStop('${DownloadsBar.id}.$action'));
    await tester.pumpAndSettle();
  }

  Future<void> keys(String moves) async {
    await press(tester, moves);
    await tester.pumpAndSettle();
  }

  Future<void> key(LogicalKeyboardKey key) async {
    await tester.sendKeyEvent(key);
    await tester.pumpAndSettle();
  }
}

/// The labels of the menu that is open, from the top.
List<String> _menu(WidgetTester tester) =>
    [
      for (final label in const [
        'Play',
        'Resume',
        'Show episodes',
        'Hide episodes',
        'View details',
        'Select',
        'Delete',
        'Cancel download',
        'Delete all',
        'Select all',
        'Deselect all',
        'Delete 1',
        'Delete 2',
        'Done',
      ])
        if (tester.any(find.text(label))) label,
    ]..sort((a, b) {
      double top(String label) => tester.getTopLeft(find.text(label).last).dy;
      return top(a).compareTo(top(b));
    });

void main() {
  group('the menu', () {
    testWidgets('offers what a row can do, Delete last', timeout: _limit, (
      tester,
    ) async {
      final page = await openDownloads(tester, [
        rowOf('p', title: 'Paused', phase: DownloadPhase.paused),
        ...episodes(2),
        ...films(1),
      ], disk: MadeUpDisk()..looks = {'f0': there});
      await page.openMenu('task:f0');
      expect(_menu(tester).where((label) => label != 'Select'), [
        'Play',
        'View details',
        'Delete',
      ]);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      // One that isn't finished has nothing to play or to delete.
      await page.openMenu('task:p');
      expect(_menu(tester).where((label) => label != 'Select'), [
        'Resume',
        'Cancel download',
      ]);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      await page.openMenu(showCard);
      expect(_menu(tester).first, 'Show episodes');
      expect(_menu(tester).last, _l10n.deleteAll);
      await page.tapText('Show episodes');
      expect(page.rows, contains('task:e1'));
      expect(tester.takeException(), isNull);
    });

    testWidgets(
      'names the title and its episode each in its own direction '
      'on a page from right to left',
      timeout: _limit,
      (tester) async {
        final page = await openDownloads(
          tester,
          [
            rowOf(
              'n',
              title: 'Rig+',
              episode: episodeOf(1, 2, name: 'Why?'),
            ),
          ],
          disk: MadeUpDisk()..looks = {'n': there},
          locale: const Locale('ar'),
        );
        await page.openMenu('task:n');
        Finder inMenu(Pattern words) => find.descendant(
          of: find.byType(NfSheetSurface),
          matching: find.textContaining(words),
        );
        expect(inMenu('\u2068Rig+\u2069'), findsOneWidget);
        expect(inMenu('\u2068Why?\u2069'), findsOneWidget);
      },
    );

    testWidgets(
      'has no View details where nothing can open the title, and '
      'plays',
      timeout: _limit,
      (tester) async {
        final page = await openDownloads(tester, [
          rowOf('x', title: 'Known by name', url: 'Known by name'),
        ], disk: MadeUpDisk()..looks = {'x': there});
        await page.openMenu('task:x');
        expect(find.text('View details'), findsNothing);
        await page.tapText('Play');
        expect(find.byType(PlayerProbe), findsOneWidget);
      },
    );

    testWidgets(
      'opens on a TV by the Menu key, on a row and on its Delete, and '
      'by a right click at the pointer',
      timeout: _limit,
      (tester) async {
        final page = await openDownloads(tester, films(2), preset: _tv);
        expectFocus(rowStopOf('task:f0'));
        await page.key(LogicalKeyboardKey.contextMenu);
        expect(find.text('View details'), findsOneWidget);
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expectFocus(rowStopOf('task:f0'));
        await page.keys('R R');
        expectFocus(rowStopOf('task:f0', 'delete'));
        await page.key(LogicalKeyboardKey.contextMenu);
        expect(find.text('View details'), findsOneWidget);
      },
    );

    testWidgets(
      'of a row that finishes while it is open is the one of that '
      'row',
      timeout: _limit,
      (tester) async {
        final page = await openDownloads(tester, [
          rowOf('r', title: 'Runs', phase: DownloadPhase.running),
          ...films(2),
        ]);
        await page.openMenu('task:r');
        await page.put([
          rowOf('r', title: 'Runs', finished: 5000),
          ...films(2),
        ]);
        await page.tapText('Select');
        expect(page.ticked, {'r'});
        expect(page.checkOf('task:r'), NfCheckValue.on);
      },
    );

    for (final (preset, kind) in const [
      (FormFactorPreset.tabletPortrait, PointerDeviceKind.touch),
      (_desktop, PointerDeviceKind.mouse),
    ]) {
      testWidgets(
        'opens at the ⋯ that was pressed, on ${preset.name}',
        timeout: _limit,
        (tester) async {
          await openDownloads(tester, films(3), preset: preset);
          final more = findStop(rowStopOf('task:f1', 'more'));
          final button = tester.getRect(more);
          await tester.tap(more, kind: kind);
          await tester.pumpAndSettle();
          final menu = tester.getRect(find.byType(NfMenuRow).first);
          expect(menu.left, lessThan(button.right));
          expect(menu.right, greaterThan(button.left));
          expect(tester.takeException(), isNull);
        },
      );

      testWidgets(
        'leaves a key somewhere to go on from after Select, on ${preset.name}',
        timeout: _limit,
        (tester) async {
          final page = await openDownloads(tester, films(30), preset: preset);
          await page.scrollTo(100);
          // The lowest one whose button can be pressed.
          final height = tester.view.physicalSize.height;
          final row = page.rows.lastWhere((row) {
            final more = findStop(rowStopOf(row, 'more'));
            return tester.any(more) &&
                tester.getCenter(more).dy * tester.view.devicePixelRatio <
                    height - 200;
          });
          final at = int.parse(row.substring('task:f'.length));
          await tester.tap(findStop(rowStopOf(row, 'more')), kind: kind);
          await tester.pumpAndSettle();
          await tester.tap(find.text('Select').last, kind: kind);
          await tester.pumpAndSettle();
          expect(page.ticked, {'f$at'});
          expect(page.scroll.pixels, 100, reason: 'nothing moves by itself');
          await page.key(LogicalKeyboardKey.arrowDown);
          expectFocus(rowStopOf('task:f${at + 1}'));
        },
      );
    }

    testWidgets('while picking is about what is ticked', timeout: _limit, (
      tester,
    ) async {
      final page = await openDownloads(tester, [
        ...films(2),
        ...episodes(2),
      ], preset: _tv);
      page.container.read(downloadsSelectionProvider.notifier).begin();
      await tester.pumpAndSettle();
      await page.key(LogicalKeyboardKey.contextMenu);
      expect(find.text('Select all'), findsWidgets);
      expect(find.textContaining('Delete '), findsOneWidget); // the bar's
      await page.tapText('Done');
      expect(page.ticked, isNull);

      page.container.read(downloadsSelectionProvider.notifier).begin([
        'f0',
        'e1',
      ]);
      await tester.pumpAndSettle();
      await page.key(LogicalKeyboardKey.contextMenu);
      expect(find.text('Delete 2'), findsOneWidget);
      expect(find.text('View details'), findsNothing);
      expect(find.text('Play'), findsNothing);
      // The first row of the menu has focus, and is harmless.
      await page.keys('O');
      expect(page.ticked, {'f0', 'f1', 'e1', 'e2'});
    });
  });

  group('picking', () {
    testWidgets(
      'begins with Select in the bar and stays without a tick; a '
      'press on a row ticks it, and × ends it',
      timeout: _limit,
      (tester) async {
        final page = await openDownloads(tester, films(3));
        final places = [for (final key in page.rows) page.topOf(key)];
        await page.tapBar('select');
        expect(find.text('0 selected'), findsOneWidget);
        expect(page.checkOf('task:f0'), NfCheckValue.off);
        expect(findStop(rowStopOf('task:f0', 'more')), findsNothing);
        expect([for (final key in page.rows) page.topOf(key)], places);

        await page.tapRow('task:f1');
        expect(find.text('1 selected'), findsOneWidget);
        expect(page.checkOf('task:f1'), NfCheckValue.on);
        await page.tapRow('task:f1');
        expect(find.text('0 selected'), findsOneWidget);

        await page.tapBar('all');
        expect(find.text('3 selected'), findsOneWidget);
        await page.tapBar('all');
        expect(find.text('0 selected'), findsOneWidget);
        await page.tapBar('close');
        expect(page.ticked, isNull);
        expect(find.text('All downloads'), findsOneWidget);
      },
    );

    testWidgets(
      'begins with a row from its menu, and ends with its last tick',
      (tester) async {
        final page = await openDownloads(tester, films(3));
        await page.openMenu('task:f1');
        await tester.tap(find.text('Select').last);
        await tester.pumpAndSettle();
        expect(page.ticked, {'f1'});
        await page.tapRow('task:f1');
        expect(page.ticked, isNull);
      },
      timeout: _limit,
    );

    testWidgets(
      'a show ticks its episodes, says how many are, and still opens',
      (tester) async {
        final page = await openDownloads(tester, [...films(1), ...episodes(3)]);
        await page.tapBar('select');
        await page.tapRow(showCard);
        expect(page.ticked, {'e1', 'e2', 'e3'});
        expect(page.checkOf(showCard), NfCheckValue.on);
        expect(page.rowAt(showCard).checkLabel, isNull);
        expect(page.rows, isNot(contains('task:e1')));

        await tester.tap(findStop(rowStopOf(showCard, 'expand')));
        await tester.pumpAndSettle();
        expect(page.checkOf('task:e2'), NfCheckValue.on);
        await page.tapRow('task:e2');
        expect(page.checkOf(showCard), NfCheckValue.mixed);
        expect(page.rowAt(showCard).checkLabel, '2 of 3 selected');
        await page.tapRow(showCard);
        expect(page.ticked, hasLength(3));
        await page.tapRow(showCard);
        expect(page.ticked, isEmpty);
      },
      timeout: _limit,
    );

    testWidgets(
      "Back and Android's gesture end it before anything else, and "
      'so does Esc',
      timeout: _limit,
      (tester) async {
        for (final (preset, way) in [
          (_phone, SystemBack.button),
          (_phone, SystemBack.gesture),
          (_tv, SystemBack.button),
          (_desktop, null),
        ]) {
          final page = await openDownloads(tester, films(3), preset: preset);
          await page.tapBar('select');
          if (preset == _phone) expect(page.app.frameworkHandlesBack, isTrue);
          await (way?.go(tester) ??
              tester.sendKeyEvent(LogicalKeyboardKey.escape));
          await tester.pumpAndSettle();
          expect(page.ticked, isNull, reason: preset.name);
          expect(find.byType(LibraryScreen), findsOneWidget);
          expect(page.app.location, '/library');
          expect(page.app.exits, 0);
        }
      },
    );

    testWidgets(
      'ends when Downloads are left, for another tab of Library and '
      'of the app',
      timeout: _limit,
      (tester) async {
        final page = await openDownloads(tester, films(3));
        final tabs = page.container.read(libraryTabProvider.notifier);
        await page.tapBar('select');
        tabs.choose(LibraryTab.bookmarks);
        await tester.pumpAndSettle();
        tabs.choose(LibraryTab.downloads);
        await tester.pumpAndSettle();
        expect(page.ticked, isNull);
        expect(find.text('All downloads'), findsOneWidget);

        await page.tapBar('select');
        final app = page.container.read(appNavigatorProvider)
          ..goTab(AppDestination.settings);
        await tester.pumpAndSettle();
        app.goTab(AppDestination.library);
        await tester.pumpAndSettle();
        expect(page.ticked, isNull);
        expect(find.text('All downloads'), findsOneWidget);
      },
    );

    testWidgets(
      'Ctrl + A ticks all, and only while it lasts',
      timeout: _limit,
      (tester) async {
        final page = await openDownloads(tester, films(3), preset: _desktop);
        Future<void> all() async {
          await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
          await tester.sendKeyEvent(LogicalKeyboardKey.keyA);
          await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
          await tester.pumpAndSettle();
        }

        await all();
        expect(page.ticked, isNull);
        await page.tapBar('select');
        await all();
        expect(page.ticked, hasLength(3));
      },
    );

    testWidgets(
      'a tick builds its row, the card of its show and the bar, with '
      '500 episodes',
      timeout: _limit,
      (tester) async {
        final page = await openDownloads(tester, [
          ...episodes(500),
          ...films(1),
        ]);
        page.container.read(openShowsProvider.notifier).toggle(_showKey);
        await tester.pumpAndSettle();
        await page.tapBar('select');
        final built = <String>[];
        // All that is built, but for what lies inside a row or the bar.
        debugOnRebuildDirtyWidget = (element, _) {
          String? partOf(Widget widget) => switch (widget) {
            DownloadLine(:final entryKey) => entryKey,
            DownloadsBar() => 'bar',
            _ => null,
          };
          var part = partOf(element.widget);
          if (part == null) {
            // Riverpod's own, whose child stays the same: it has a flush of its
            // providers at the next frame.
            if ('${element.widget.runtimeType}'.endsWith(
              'UncontrolledProviderScope',
            )) {
              return;
            }
            var isInside = false;
            element.visitAncestorElements((above) {
              isInside = partOf(above.widget) != null;
              return !isInside;
            });
            if (isInside) return;
            part = '${element.widget.runtimeType}';
          }
          built.add(part);
        };
        addTearDown(() => debugOnRebuildDirtyWidget = null);
        // Not by a pointer, which paints a ripple.
        page.container.read(downloadsSelectionProvider.notifier).toggle(['e2']);
        await tester.pumpAndSettle();
        debugOnRebuildDirtyWidget = null;
        expect(built..sort(), ['bar', showCard, 'task:e2']);
      },
    );

    testWidgets(
      'the bar stays at the top while the list scrolls, over '
      'everything, and takes the presses there',
      timeout: _limit,
      (tester) async {
        for (final preset in [
          _phone,
          FormFactorPreset.phoneLandscape,
          FormFactorPreset.tabletLandscape,
          _desktop,
          _tv,
        ]) {
          final page = await openDownloads(tester, films(60), preset: preset);
          await page.scrollTo(900);
          final row = page.rows[page.rows.length ~/ 2];
          final top = page.topOf(row);
          page.container.read(downloadsSelectionProvider.notifier).begin([
            row.substring('task:'.length),
          ]);
          await tester.pumpAndSettle();
          expect(page.topOf(row), top, reason: '${preset.name}: nothing moves');
          final bar = tester.getRect(find.byType(NfToolbar));
          expect(bar.top, greaterThanOrEqualTo(0), reason: preset.name);
          expect(bar.bottom, lessThan(top), reason: preset.name);
          await page.scrollTo(1500);
          expect(tester.getRect(find.byType(NfToolbar)), bar);
          // Where a row lies under it.
          final count = tester.getCenter(find.text('1 selected'));
          await tester.tapAt(count);
          await tester.tapAt(Offset(count.dx, bar.top - 2));
          await tester.pumpAndSettle();
          expect(page.ticked, hasLength(1), reason: preset.name);
          await page.tapBar('close');
          expect(page.ticked, isNull, reason: preset.name);
          await tester.pumpWidget(const SizedBox());
        }
      },
    );

    testWidgets(
      'a row that focus goes up to lies under the bar and not behind '
      'it',
      timeout: _limit,
      (tester) async {
        final page = await openDownloads(tester, films(60), preset: _desktop);
        await page.scrollTo(2000);
        page.container.read(downloadsSelectionProvider.notifier).begin();
        await tester.pumpAndSettle();
        final row = page.rows[page.rows.length ~/ 2];
        await focusRow(page, row);
        for (var i = 0; i < 12; i++) {
          await page.keys('U');
          final focused = tester.getRect(findStop(rowStopOf(page.focusedRow)));
          expect(
            focused.top,
            greaterThanOrEqualTo(
              tester.getRect(find.byType(NfToolbar)).bottom - 0.5,
            ),
          );
        }
      },
    );
  });

  group("a TV's focus", () {
    testWidgets(
      'goes from Select to Select all, and from × back to it; on a '
      'row it stays',
      timeout: _limit,
      (tester) async {
        final page = await openDownloads(tester, films(3), preset: _tv);
        await page.keys('U');
        expectFocus(DownloadsBar.selectStop);
        await page.keys('O');
        expectFocus(DownloadsBar.allStop);
        await page.keys('L');
        expectFocus('${DownloadsBar.id}.close');
        await page.keys('O');
        expectFocus(DownloadsBar.selectStop);

        await page.keys('O');
        await page.keys('D O');
        expect(page.ticked, {'f0'});
        expectFocus(rowStopOf('task:f0'));
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(page.ticked, isNull);
        expectFocus(rowStopOf('task:f0'));
        expect(find.byType(LibraryScreen), findsOneWidget);
        await page.keys('U');
        expectFocus(DownloadsBar.selectStop);
        await page.keys('U');
        expectFocus(tabStop(LibraryTab.downloads));
      },
    );

    testWidgets(
      'is on the row that was selected from its menu, also when that '
      'was opened on its Delete',
      timeout: _limit,
      (tester) async {
        final page = await openDownloads(tester, films(3), preset: _tv);
        await page.keys('D R R');
        expectFocus(rowStopOf('task:f1', 'delete'));
        await page.key(LogicalKeyboardKey.contextMenu);
        await tester.tap(find.text('Select').last);
        await tester.pumpAndSettle();
        expect(page.ticked, {'f1'});
        expectFocus(rowStopOf('task:f1'));
      },
    );
  });

  testWidgets('a film whose folder is out has no Play in its menu', (
    tester,
  ) async {
    final page = await openDownloads(
      tester,
      films(1),
      disk: MadeUpDisk()..looks = {'f0': const FileOutOfReach()},
    );
    await page.openMenu('task:f0');
    expect(find.text('Play'), findsNothing);
    expect(find.text('Delete'), findsOneWidget);
  }, timeout: _limit);
}
