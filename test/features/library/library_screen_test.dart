// Plan 5A, task 5A-5: Library's screen on the app's own router and shell, over
// made-up tabs: the tab it opens on, where its parts lie on each device, what
// scrolls, the places the tabs keep, a finger's fling, the states, the numbers
// and what a screen reader hears. Where a TV's focus goes is
// library_focus_test.dart's.

// Library's tab and its ticks can lie in a scope of their own, over a title. These
// tests read the app's own.
// ignore_for_file: riverpod_lint/provider_dependencies

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart'
    show
        NfBottomPill,
        NfCountBadge,
        NfEmptyState,
        NfMediaRow,
        NfPosterCard,
        NfTabs,
        NfToolbar,
        NfTopPill;
import 'package:sky_core/sky_core.dart' show AppDestination, LibraryTab;
import 'package:sky_data/sky_data.dart'
    show BookmarkStore, DownloadRow, ListedBookmark;
import 'package:sky_test/sky_test.dart'
    show FormFactorPreset, TestStop, findStop, focusedStopId, press;
import 'package:skystream/app/shell/shell_wordmark.dart' show ShellWordmark;
import 'package:skystream/common/data/data_providers.dart';
import 'package:skystream/common/navigation/shell_insets.dart';
import 'package:skystream/features/library/application/library_bookmarks.dart';
import 'package:skystream/features/library/application/library_downloads.dart';
import 'package:skystream/features/library/application/library_tab.dart';
import 'package:skystream/features/library/presentation/library_frame.dart';
import 'package:skystream/features/library/presentation/library_screen.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

import '../../support/library_page.dart' show tapLibraryTab;
import '../../support/page_names.dart' show routeNames;
import '../../support/pump_router_app.dart';
import 'support/downloads.dart';
import 'support/library_harness.dart';
import 'support/shelf.dart';
import 'support/window_shapes.dart';

const _downloads = LibraryTab.downloads;
const _bookmarks = LibraryTab.bookmarks;
const _history = LibraryTab.history;

/// Library's title: the pill under it says the same word.
final Finder _title = find.descendant(
  of: find.byType(LibraryScreen),
  matching: find.text('Library'),
);
final Finder _tabs = find.byType(NfTabs);
final Finder _toolbar = find.byType(NfToolbar);

/// The box of [tab]'s made-up row [index].
Finder _row(LibraryTab tab, int index) =>
    find.byKey(TestStop.boxKey(rowStop(tab, index)));

/// Every device but a TV.
final _touchPresets = FormFactorPreset.values.where((preset) => !preset.isTv);

void main() {
  group('the first opening', () {
    for (final (name, counts, tab) in [
      (
        'only bookmarks',
        countsOf(downloads: 0, bookmarks: 3, history: false),
        _bookmarks,
      ),
      (
        'only history',
        countsOf(downloads: 0, bookmarks: 0, history: true),
        _history,
      ),
      (
        'nothing',
        countsOf(downloads: 0, bookmarks: 0, history: false),
        _downloads,
      ),
    ]) {
      testWidgets('with $name shows ${tab.name} as soon as that is known, and '
          'nothing that comes later moves it', (tester) async {
        final library = await pumpLibrary(tester, counts: countsOf());
        expect(library.shown, isNull);
        expect(library.chosen, isNull);

        library.count(counts);
        await tester.pump();
        expect(library.shown, tab);

        library.count(countsOf(downloads: 9, bookmarks: 9, history: true));
        await tester.pumpAndSettle();
        expect(library.shown, tab);
        await library.goTab(AppDestination.home);
        await library.goTab(AppDestination.library);
        expect(library.shown, tab);
      });
    }

    testWidgets('a tab chosen before the numbers are known is the one that '
        'opens', (tester) async {
      final library = await pumpLibrary(tester, counts: countsOf());
      await tapLibraryTab(tester, _history);
      expect(library.shown, _history);
      library.count(countsOf(downloads: 9, bookmarks: 9, history: false));
      await tester.pumpAndSettle();
      expect(library.shown, _history);
    });
  });

  group('the places of the boards', () {
    // From the top of the window, in dp: the middle of the title, the tabs, the
    // toolbar, and the first row with and without one. The kit draws its tabs
    // 40 high on a desktop and 30 on a TV, in the middle of the boards' 44 and
    // 36.
    for (final (preset, title, tabs, toolbar, rows, bareRows) in [
      (
        FormFactorPreset.phonePortrait,
        44 + 28.0,
        (44 + 56.0, 44 + 104.0),
        (44 + 116.0, 44 + 164.0),
        44 + 172.0,
        44 + 120.0,
      ),
      (
        FormFactorPreset.phoneLandscape,
        109.0,
        (128.0, 176.0),
        (188.0, 236.0),
        244.0,
        192.0,
      ),
      for (final tablet in [
        FormFactorPreset.tabletPortrait,
        FormFactorPreset.tabletLandscape,
      ])
        (tablet, 119.0, (148.0, 196.0), (212.0, 260.0), 276.0, 220.0),
      (
        FormFactorPreset.desktop,
        121.0,
        (152.0, 192.0),
        (210.0, 258.0),
        274.0,
        222.0,
      ),
      (FormFactorPreset.tv, 40.0, (63.0, 93.0), (112.0, 142.0), 154.0, 112.0),
    ]) {
      testWidgets(preset.name, (tester) async {
        if (preset == FormFactorPreset.phonePortrait) {
          // The board's phone has a status bar of 44 dp.
          tester.view.viewPadding = const FakeViewPadding(top: 44 * 3);
          addTearDown(tester.view.resetViewPadding);
        }
        final library = await pumpLibrary(
          tester,
          preset: preset,
          frames: [rowsOf(_downloads, toolbar: true)],
        );
        expect(tester.getCenter(_title).dy, title);
        final box = tester.getRect(_tabs);
        expect((box.top, box.bottom), tabs);
        final bar = tester.getRect(_toolbar);
        expect((bar.top, bar.bottom), toolbar);
        expect(tester.getRect(_row(_downloads, 0)).top, rows);
        await library.choose(_bookmarks);
        expect(tester.getRect(_row(_bookmarks, 0)).top, bareRows);
      });
    }

    // The room at the start and at the end. A toolbar and Downloads' rows draw
    // so much in by themselves that they are given it back, and the grids of the
    // other two all of the gutter, which is the room at the end.
    for (final (preset, start, end, less) in [
      (FormFactorPreset.phonePortrait, 20.0, 20.0, 10.0),
      (FormFactorPreset.phoneLandscape, 20.0, 20.0, 10.0),
      (FormFactorPreset.tabletPortrait, 32.0, 32.0, 10.0),
      (FormFactorPreset.desktop, 48.0, 48.0, 10.0),
      (FormFactorPreset.tv, 88.0, 48.0, 7.5),
    ]) {
      for (final dir in TextDirection.values) {
        testWidgets('${preset.name}, ${dir.name}: the sides', (tester) async {
          final library = await pumpLibrary(
            tester,
            preset: preset,
            textDirection: dir,
            frames: [rowsOf(_downloads, toolbar: true)],
          );
          final width = preset.logicalSize.width;
          final ltr = dir == TextDirection.ltr;
          (double, double) sides(Finder finder) {
            final box = tester.getRect(finder);
            return ltr
                ? (box.left, width - box.right)
                : (width - box.right, box.left);
          }

          expect(sides(_tabs).$1, start);
          expect(sides(_toolbar), (start - less, end - less));
          expect(sides(_row(_downloads, 0)), (start - less, end - less));
          await library.choose(_bookmarks);
          expect(sides(_row(_bookmarks, 0)), (start - end, 0.0));
        });
      }
    }

    testWidgets('a cutout at the side of a phone on its side is kept clear '
        'of', (tester) async {
      tester.view.viewPadding = const FakeViewPadding(left: 44 * 3);
      addTearDown(tester.view.resetViewPadding);
      final library = await pumpLibrary(
        tester,
        preset: FormFactorPreset.phoneLandscape,
      );
      await library.choose(_bookmarks);
      expect(tester.getRect(_tabs).left, 64);
      // The gutters of 20 are the grid's own.
      expect(tester.getRect(_row(_bookmarks, 0)).left, 44);
      expect(tester.getRect(_row(_bookmarks, 0)).right, 844);
    });

    // As Home, Explore and Search do it: a wide window has no column in its
    // middle.
    for (final shape in kWindowShapes) {
      for (final (scale, dir) in [
        (1.0, TextDirection.ltr),
        (2.0, TextDirection.ltr),
        (1.0, TextDirection.rtl),
      ]) {
        testWidgets(
          'a window of $shape, text at $scale, ${dir.name}: all of the '
          'page begins on the line of the wordmark and ends at the gutter',
          (tester) async {
            tester.platformDispatcher.textScaleFactorTestValue = scale;
            addTearDown(
              tester.platformDispatcher.clearTextScaleFactorTestValue,
            );
            final library = await pumpLibrary(
              tester,
              preset: FormFactorPreset.desktop,
              textDirection: dir,
              frames: [
                rowsOf(_downloads, toolbar: true),
                LibraryFrame(
                  tab: _history,
                  state: LibraryFailed(onRetry: () {}),
                ),
              ],
            );
            tester.view.physicalSize = shape;
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull);
            final width = shape.width;
            (double, double) sides(Finder finder) {
              final box = tester.getRect(finder);
              return dir == TextDirection.ltr
                  ? (box.left, width - box.right)
                  : (width - box.right, box.left);
            }

            const line = 48.0;
            // A small window has the pill in place of the bar with the wordmark.
            expect(
              find.byType(ShellWordmark),
              width < 600 ? findsNothing : findsOne,
            );
            if (width >= 600) {
              expect(sides(find.byType(ShellWordmark)).$1, line);
            }
            final l10n = AppLocalizations.of(tester.element(_tabs))!;
            expect(
              sides(
                find.descendant(
                  of: find.byType(LibraryScreen),
                  matching: find.text(l10n.library),
                ),
              ).$1,
              line,
            );
            // Where the tabs have no room beside each other they scroll to the open
            // one.
            if (tester.getSize(_tabs).width <= width - 2 * line) {
              expect(sides(_tabs).$1, line);
            } else {
              expect(width, 360);
            }
            // What the kit draws in of the gutter by itself.
            expect(sides(_toolbar), (line - 10, line - 10));
            expect(sides(_row(_downloads, 0)), (line - 10, line - 10));
            await library.choose(_bookmarks);
            expect(sides(_row(_bookmarks, 0)), (0.0, 0.0));
            // A tab without rows says so in the middle, as Home does.
            await library.choose(_history);
            expect(tester.getCenter(find.byType(NfEmptyState)).dx, width / 2);
          },
        );
      }
    }

    for (final tab in LibraryTab.values) {
      testWidgets('a window dragged to another shape loses no place in '
          '${tab.name}', (tester) async {
        final shelf = Shelf();
        await shelf.fill(300);
        await shelf.watch(300);
        final library = await pumpLibrary(
          tester,
          preset: FormFactorPreset.desktop,
          counts: countsOf(downloads: 300),
          shelf: shelf,
        );
        tester.view.physicalSize = kWindowShapes.first;
        await settleShelf(tester);
        await library.choose(tab);
        await settleShelf(tester);
        await library.scrollTo(2500);
        await settleShelf(tester);
        Finder titled(String title) => find.descendant(
          of: library.page,
          matching: find.byWidgetPredicate(
            (it) => switch (it) {
              NfPosterCard(title: final its) => its == title,
              NfMediaRow(title: final its) => its == title,
              _ => false,
            },
          ),
        );
        final (title, top) = [
          for (final element
              in find
                  .descendant(
                    of: library.page,
                    matching: find.byWidgetPredicate(
                      (it) => it is NfPosterCard || it is NfMediaRow,
                    ),
                  )
                  .evaluate())
            if (tester.getRect(find.byWidget(element.widget)).topLeft
                case Offset(:final dx, :final dy) when dy >= 0 && dx < 60)
              (
                switch (element.widget) {
                  NfPosterCard(:final title) => title,
                  NfMediaRow(:final title) => title,
                  _ => '',
                },
                dy,
              ),
        ].first;
        for (final shape in [...kWindowShapes, kWindowShapes.first]) {
          tester.view.physicalSize = shape;
          await settleShelf(tester);
          expect(tester.takeException(), isNull, reason: '$shape');
          expect(titled(title), findsOne, reason: '$title in $shape');
          final box = tester.getRect(titled(title));
          expect(
            box.top,
            inInclusiveRange(-1, shape.height - 1),
            reason: '$title in $shape',
          );
        }
        expect(tester.getRect(titled(title)).top, moreOrLessEquals(top));
        expect(library.scroll.pixels, moreOrLessEquals(2500));
      });
    }

    testWidgets('the last row can be scrolled clear of the chrome', (
      tester,
    ) async {
      for (final preset in FormFactorPreset.values) {
        final library = await pumpLibrary(tester, preset: preset);
        if (preset.isTv) {
          await press(tester, 'D' * 39);
        } else {
          await library.scrollTo(library.scroll.maxScrollExtent);
        }
        final insets = ShellInsets.of(
          tester.element(find.byType(LibraryScreen)),
        );
        expect(
          tester.getRect(_row(_downloads, 39)).bottom,
          lessThanOrEqualTo(preset.logicalSize.height - insets.bottom - 12),
          reason: preset.name,
        );
      }
    });
  });

  group('what scrolls', () {
    testWidgets('on an upright phone the header stays, and the toolbar goes '
        'with the rows', (tester) async {
      final library = await pumpLibrary(
        tester,
        frames: [rowsOf(_downloads, toolbar: true)],
      );
      final tabs = tester.getRect(_tabs), bar = tester.getRect(_toolbar);
      await library.scrollTo(40);
      expect(tester.getRect(_tabs), tabs);
      expect(tester.getRect(_toolbar), bar.shift(const Offset(0, -40)));
    });

    for (final preset in [
      FormFactorPreset.phoneLandscape,
      FormFactorPreset.tabletPortrait,
      FormFactorPreset.desktop,
    ]) {
      testWidgets('${preset.name}: the whole page scrolls', (tester) async {
        final library = await pumpLibrary(
          tester,
          preset: preset,
          frames: [rowsOf(_downloads, toolbar: true)],
        );
        final tabs = tester.getRect(_tabs), bar = tester.getRect(_toolbar);
        await library.scrollTo(80);
        const up = Offset(0, -80);
        expect(tester.getRect(_tabs), tabs.shift(up));
        expect(tester.getRect(_toolbar), bar.shift(up));
        // A tab that comes back scrolled has its name, though not its heading.
        await library.scrollTo(1500);
        expect(_title, findsNothing);
        expect(routeNames(), ['Library']);
      });
    }

    testWidgets('on a TV the header and the toolbar stay over Downloads, and '
        'the header goes with the rows of the other two', (tester) async {
      final library = await pumpLibrary(
        tester,
        preset: FormFactorPreset.tv,
        frames: [rowsOf(_downloads, toolbar: true)],
      );
      final tabs = tester.getRect(_tabs), bar = tester.getRect(_toolbar);
      await library.scrollTo(80);
      expect((tester.getRect(_tabs), tester.getRect(_toolbar)), (tabs, bar));
      for (final tab in [_bookmarks, _history]) {
        await library.choose(tab);
        await library.scrollTo(80);
        expect(tester.getRect(_tabs), tabs.shift(const Offset(0, -80)));
      }
    });
  });

  for (final preset in FormFactorPreset.values) {
    testWidgets('${preset.name}: the header is one element through every '
        'change of tab, and one tab is there at a time', (tester) async {
      final library = await pumpLibrary(
        tester,
        preset: preset,
        frames: [
          rowsOf(_downloads, toolbar: true),
          const LibraryFrame(tab: _history, state: LibraryEmpty()),
        ],
      );
      final header = tester.element(_tabs);
      for (final tab in [_bookmarks, _history, _downloads, _bookmarks]) {
        await library.choose(tab);
        expect(library.shown, tab);
        expect(tester.element(_tabs), same(header), reason: tab.name);
      }
    });
  }

  for (final preset in _touchPresets) {
    testWidgets('${preset.name}: each tab keeps its place through the tabs, '
        "the app's tabs, a page over Library and a state in between", (
      tester,
    ) async {
      final library = await pumpLibrary(tester, preset: preset);
      await library.scrollTo(1500);
      await library.choose(_bookmarks);
      expect(library.scroll.pixels, 0);
      await library.scrollTo(700);
      await library.choose(_downloads);
      expect(library.scroll.pixels, 1500);
      await library.goTab(AppDestination.settings);
      await library.goTab(AppDestination.library);
      expect((library.shown, library.scroll.pixels), (_downloads, 1500));
      await library.choose(_bookmarks);
      expect(library.scroll.pixels, 700);
      await library.openTitle();
      await library.back();
      expect(library.scroll.pixels, 700);

      library.show(
        const LibraryFrame(tab: _bookmarks, state: LibraryLoading()),
      );
      await tester.pumpAndSettle();
      expect(find.byType(TestStop), findsNothing);
      library.show(rowsOf(_bookmarks));
      await tester.pumpAndSettle();
      expect(library.scroll.pixels, 700);
    });
  }

  testWidgets('coming back to row 400 builds one screen of rows', (
    tester,
  ) async {
    final built = <int>[];
    final library = await pumpLibrary(
      tester,
      frames: [rowsOf(_downloads, count: 1000, built: built)],
    );
    await library.scrollTo(400 * kRowHeight);
    for (final (leave, comeBack) in [
      (
        () => library.goTab(AppDestination.settings),
        () => library.goTab(AppDestination.library),
      ),
      (() => library.choose(_bookmarks), () => library.choose(_downloads)),
    ]) {
      await leave();
      built.clear();
      await comeBack();
      expect(built, isNotEmpty);
      expect(built.reduce(math.min), greaterThan(390));
      expect(built.toSet().length, lessThan(20));
    }
  });

  group('a fling', () {
    for (final dir in TextDirection.values) {
      testWidgets('over the rows goes to the tab on the side it comes from, '
          'and at the last tab stays: ${dir.name}', (tester) async {
        final library = await pumpLibrary(tester, textDirection: dir);
        final next = Offset(dir == TextDirection.ltr ? -200 : 200, 0);
        for (final (way, tab) in [
          (next, _bookmarks),
          (next, _history),
          (next, _history),
          (-next, _bookmarks),
          (-next, _downloads),
          (-next, _downloads),
        ]) {
          await tester.fling(library.page, way, 1000);
          await tester.pumpAndSettle();
          expect(library.shown, tab);
        }
      });
    }

    testWidgets('works over an empty tab, and on a page that scrolls whole', (
      tester,
    ) async {
      final library = await pumpLibrary(
        tester,
        preset: FormFactorPreset.tabletPortrait,
        frames: [const LibraryFrame(tab: _downloads, state: LibraryEmpty())],
      );
      await tester.fling(library.page, const Offset(-200, 0), 1000);
      await tester.pumpAndSettle();
      expect(library.shown, _bookmarks);
    });

    testWidgets('moves nothing while the finger is down, and the tab changes '
        'at once', (tester) async {
      final library = await pumpLibrary(tester);
      final row = tester.getRect(_row(_downloads, 0));
      final finger = await tester.startGesture(tester.getCenter(library.page));
      for (var i = 1; i <= 10; i++) {
        await finger.moveBy(
          const Offset(-20, 0),
          timeStamp: Duration(milliseconds: 10 * i),
        );
        await tester.pump(const Duration(milliseconds: 10));
      }
      expect(tester.getRect(_row(_downloads, 0)), row);
      expect(library.shown, _downloads);
      await finger.up(timeStamp: const Duration(milliseconds: 100));
      await tester.pump();
      expect(library.shown, _bookmarks);
      // Its rows stand where they stay: only the tabs above glide on.
      final there = tester.getRect(_row(_bookmarks, 0));
      await tester.pumpAndSettle();
      expect(tester.getRect(_row(_bookmarks, 0)), there);
    });

    for (final (which, move)
        in <(String, Future<void> Function(WidgetTester tester, Finder page))>[
          (
            'a slow drag',
            (tester, page) => tester.timedDrag(
              page,
              const Offset(-200, 0),
              const Duration(seconds: 1),
            ),
          ),
          (
            // So the scroll view never has it.
            'one that begins sideways and ends further down',
            (tester, page) async {
              final finger = await tester.startGesture(tester.getCenter(page));
              for (var i = 1; i <= 10; i++) {
                await finger.moveBy(
                  i <= 3 ? const Offset(-20, 0) : const Offset(-10, 40),
                  timeStamp: Duration(milliseconds: 10 * i),
                );
              }
              await finger.up(timeStamp: const Duration(milliseconds: 100));
            },
          ),
          (
            'one from the header',
            (tester, page) => tester.flingFrom(
              tester.getCenter(_title) + const Offset(200, 0),
              const Offset(-200, 0),
              1000,
            ),
          ),
          (
            'one from the tabs',
            (tester, page) => tester.fling(_tabs, const Offset(-200, 0), 1000),
          ),
          (
            "a mouse's",
            (tester, page) => tester.fling(
              page,
              const Offset(-200, 0),
              1000,
              deviceKind: PointerDeviceKind.mouse,
            ),
          ),
        ]) {
      testWidgets('turns no tab: $which', (tester) async {
        final library = await pumpLibrary(tester);
        await move(tester, library.page);
        await tester.pumpAndSettle();
        expect(library.shown, _downloads);
      });
    }

    testWidgets('turns no tab: a scroll that leans sideways', (tester) async {
      final library = await pumpLibrary(tester);
      await tester.fling(library.page, const Offset(-150, -300), 1500);
      await tester.pumpAndSettle();
      expect(library.shown, _downloads);
      expect(library.scroll.pixels, greaterThan(200));
    });
  });

  testWidgets("the shell's pill, shrunk or hidden by one tab's scroll, is back "
      'with a tab that stands at its top', (tester) async {
    final short = [
      for (final tab in [_bookmarks, _history]) rowsOf(tab, count: 1),
    ];
    var library = await pumpLibrary(tester, frames: short);
    bool compact() =>
        tester.widget<NfBottomPill>(find.byType(NfBottomPill)).compact;
    await library.scrollTo(500);
    expect(compact(), isTrue);
    await library.choose(_bookmarks);
    expect(compact(), isFalse);

    library = await pumpLibrary(
      tester,
      preset: FormFactorPreset.phoneLandscape,
      frames: short,
    );
    bool hidden() => tester.widget<NfTopPill>(find.byType(NfTopPill)).hidden;
    await library.scrollTo(500);
    expect(hidden(), isTrue);
    await library.choose(_bookmarks);
    expect(hidden(), isFalse);
  });

  testWidgets("a short drag whose finger goes back a little leaves the shell's "
      'pill small', (tester) async {
    final library = await pumpLibrary(tester);
    final finger = await tester.startGesture(tester.getCenter(library.page));
    for (final by in [for (var i = 0; i < 12; i++) -6.0, 1.0, 1.0, 1.0]) {
      await finger.moveBy(Offset(0, by));
      await tester.pump(const Duration(milliseconds: 40));
    }
    final stands = library.scroll.pixels;
    expect(stands, inExclusiveRange(24, 72));
    await tester.pump(const Duration(milliseconds: 200));
    await finger.up();
    await tester.pumpAndSettle();
    expect(library.scroll.pixels, stands);
    expect(
      tester.widget<NfBottomPill>(find.byType(NfBottomPill)).compact,
      isTrue,
    );
  });

  group('the states', () {
    testWidgets('an empty tab says so, and Bookmarks offers Explore', (
      tester,
    ) async {
      final library = await pumpLibrary(
        tester,
        real: true,
        counts: countsOf(downloads: 0, bookmarks: 0, history: false),
      );
      for (final (tab, title, hint) in [
        (
          _downloads,
          'No downloads yet',
          'Movies and episodes you download play here, even offline.',
        ),
        (_history, 'Nothing here yet', 'What you watch shows up here.'),
        (
          _bookmarks,
          'No bookmarks yet',
          'Bookmark a title from its details page and it shows up here.',
        ),
      ]) {
        await tapLibraryTab(tester, tab);
        expect(find.text(title), findsOneWidget);
        expect(find.text(hint), findsOneWidget);
        expect(
          find.text('Explore titles'),
          tab == _bookmarks ? findsOneWidget : findsNothing,
        );
      }
      await tester.tap(find.text('Explore titles'));
      await tester.pumpAndSettle();
      expect(library.app.location, '/explore');
    });

    testWidgets(
      "a tab that can't be read says so, with Retry, and one that has "
      'something shows no state',
      (tester) async {
        const gone = StackTrace.empty;
        final library = await pumpLibrary(
          tester,
          real: true,
          counts: const LibraryCounts(
            downloads: AsyncError('gone', gone),
            bookmarks: AsyncError('gone', gone),
            history: AsyncError('gone', gone),
          ),
        );
        for (final (tab, title) in [
          (_downloads, "Couldn't load your downloads"),
          (_bookmarks, "Couldn't load your bookmarks"),
          (_history, "Couldn't load your history"),
        ]) {
          await tapLibraryTab(tester, tab);
          expect(find.text(title), findsOneWidget);
          expect(find.text('Retry'), findsOneWidget);
        }
        library.count(countsOf(downloads: 1, bookmarks: 1, history: true));
        await tester.pumpAndSettle();
        expect(find.byType(NfEmptyState), findsNothing);
      },
    );

    for (final preset in FormFactorPreset.values) {
      testWidgets('${preset.name}: a state is in the middle of what is left '
          'under the header', (tester) async {
        await pumpLibrary(
          tester,
          preset: preset,
          frames: [
            LibraryFrame(
              tab: _downloads,
              state: LibraryFailed(onRetry: () {}),
            ),
          ],
        );
        final state = tester.getRect(find.byType(NfEmptyState));
        final under = tester.getRect(_tabs).bottom;
        expect(state.top, greaterThanOrEqualTo(under));
        // On a phone on its side it is higher than the room there is.
        if (preset == FormFactorPreset.phoneLandscape) return;
        final insets = ShellInsets.of(
          tester.element(find.byType(LibraryScreen)),
        );
        final bottom = preset.logicalSize.height - insets.bottom - 24;
        expect(state.center.dy, closeTo((under + bottom) / 2, 2));
        expect(
          state.center.dx,
          closeTo(
            (preset.logicalSize.width + insets.start - insets.end) / 2,
            1,
          ),
        );
      });
    }

    testWidgets('a tab that loads shows nothing for 300 ms, and then, still, '
        "its rows' shapes in the rows' place", (tester) async {
      const shape = ValueKey('shape');
      final library = await pumpLibrary(
        tester,
        frames: [
          const LibraryFrame(
            tab: _bookmarks,
            state: LibraryLoading(
              shapes: [
                SliverToBoxAdapter(child: SizedBox(key: shape, height: 90)),
              ],
            ),
          ),
        ],
      );
      await library.choose(_downloads);
      library.container.read(libraryTabProvider.notifier).choose(_bookmarks);
      await tester.pump();
      // The first frame of the tabs' glide, which is over before the shapes come.
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 299));
      expect(find.byKey(shape), findsNothing);
      await tester.pump(const Duration(milliseconds: 1));
      expect(tester.getRect(find.byKey(shape)).topLeft, const Offset(0, 120));
      expect(tester.binding.hasScheduledFrame, isFalse);

      library.show(rowsOf(_bookmarks));
      await tester.pump();
      expect(find.byKey(shape), findsNothing);
      expect(_row(_bookmarks, 0), findsOneWidget);

      // Rows that are there in time bring no shapes.
      library.show(
        const LibraryFrame(
          tab: _bookmarks,
          state: LibraryLoading(
            shapes: [SliverToBoxAdapter(child: SizedBox(key: shape))],
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      library.show(rowsOf(_bookmarks));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.byKey(shape), findsNothing);
    });
  });

  testWidgets('the numbers follow the stores, and Retry asks one that failed '
      'again', (tester) async {
    final downloads = StreamController<List<DownloadRow>>();
    final bookmarks = _Bookmarks();
    addTearDown(downloads.close);
    await pumpRouterApp(
      tester,
      location: '/library',
      overrides: [
        libraryCountsProvider.overrideWith(libraryCounts),
        libraryDownloadsProvider.overrideWith((ref) => downloads.stream),
        libraryHasHistoryProvider.overrideWith((ref) => Stream.value(true)),
        dataReadyProvider.overrideWith((ref) => Future<void>.value()),
        bookmarkStoreProvider.overrideWithValue(bookmarks),
        libraryBookmarksProvider.overrideWith(libraryBookmarks),
      ],
    );
    List<int?> badges() => [
      for (final badge in tester.widgetList<NfCountBadge>(
        find.byType(NfCountBadge),
      ))
        badge.count,
    ];
    expect(badges(), isEmpty);

    downloads.add([rowOf('a'), rowOf('b'), rowOf('c')]);
    bookmarks.counts.last.add(2);
    await tester.pumpAndSettle();
    expect(badges(), [3, 2]);
    downloads.add([rowOf('a')]);
    bookmarks.counts.last.add(0);
    await tester.pumpAndSettle();
    expect(badges(), [1]);

    bookmarks.counts.last.addError(Exception('gone'));
    await tester.pumpAndSettle();
    await tapLibraryTab(tester, _bookmarks);
    bookmarks.lists.last.addError(Exception('gone'));
    await tester.pumpAndSettle();
    expect(find.text("Couldn't load your bookmarks"), findsOneWidget);
    expect((bookmarks.counts.length, bookmarks.lists.length), (1, 1));
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect((bookmarks.counts.length, bookmarks.lists.length), (2, 2));
    expect(find.text("Couldn't load your bookmarks"), findsOneWidget);
    bookmarks.counts.last.add(1);
    bookmarks.lists.last.add([(bookmark: filmAt(0), progress: null)]);
    await tester.pumpAndSettle();
    expect(find.byType(NfEmptyState), findsNothing);
    expect(badges(), [1, 1]);
  });

  testWidgets('a first opening builds its rows once', (tester) async {
    final built = <int>[];
    final library = await pumpLibrary(
      tester,
      counts: countsOf(),
      frames: [rowsOf(_downloads, built: built)],
    );
    expect(built, isEmpty);
    library.count(countsOf(downloads: 7));
    await tester.pumpAndSettle();
    expect(library.chosen, _downloads);
    expect(library.asked, [_downloads]);
    expect(built, isNotEmpty);
    expect(built.toSet(), hasLength(built.length));
  });

  testWidgets('a number that changes builds no row', (tester) async {
    final built = <int>[];
    final library = await pumpLibrary(
      tester,
      frames: [rowsOf(_downloads, built: built)],
    );
    built.clear();
    library.asked.clear();
    library.count(countsOf(downloads: 7, bookmarks: 1, history: true));
    await tester.pumpAndSettle();
    expect(find.text('7'), findsOneWidget);
    expect(library.asked, isEmpty);
    expect(built, isEmpty);
  });

  for (final preset in FormFactorPreset.values) {
    testWidgets('${preset.name}: nothing is drawn while nothing happens', (
      tester,
    ) async {
      final library = await pumpLibrary(tester, preset: preset);
      for (final frame in [
        rowsOf(_downloads, toolbar: true),
        const LibraryFrame(tab: _downloads, state: LibraryEmpty()),
        LibraryFrame(
          tab: _downloads,
          state: LibraryFailed(onRetry: () {}),
        ),
        const LibraryFrame(tab: _downloads, state: LibraryLoading()),
      ]) {
        library.show(frame);
        await tester.pumpAndSettle();
        await tester.pump(const Duration(seconds: 2));
        expect(
          tester.binding.hasScheduledFrame,
          isFalse,
          reason: '${frame.state}',
        );
      }
    });
  }

  group('tabs that need more room than there is scroll sideways:', () {
    // The test font's letters are as wide as they are high, so on a phone the
    // three need more than its width at 100 % too.
    bool inView(LibraryHarness library, LibraryTab tab) {
      final box = library.tabBox(tab);
      return box.left >= 0 && box.right <= 390;
    }

    for (final dir in TextDirection.values) {
      testWidgets('the one that opens comes into view, and stays there when '
          'the numbers beside it get longer, ${dir.name}', (tester) async {
        final library = await pumpLibrary(tester, textDirection: dir);
        expect(inView(library, _downloads), isTrue);
        expect(inView(library, _history), isFalse);
        await library.choose(_history);
        expect(inView(library, _history), isTrue);
        library.count(countsOf(downloads: 900, bookmarks: 900, history: true));
        await tester.pumpAndSettle();
        expect(inView(library, _history), isTrue);
        await library.choose(_downloads);
        expect(inView(library, _downloads), isTrue);
      });
    }

    testWidgets('the last one keeps the gutter beside it, also where it was in '
        'view up to the edge of the screen', (tester) async {
      final library = await pumpLibrary(tester);
      final gutter = library.tabBox(_downloads).left;
      final width = library.tabBox(_history).right + 1;
      tester.view.physicalSize =
          Size(width, 800) * tester.view.devicePixelRatio;
      await tester.pumpAndSettle();
      await library.choose(_history);
      expect(
        library.tabBox(_history).right,
        moreOrLessEquals(width - gutter, epsilon: .5),
      );
      await library.choose(_downloads);
      expect(library.tabBox(_downloads).left, gutter);
    });

    testWidgets('they glide there, and jump under Reduce Motion', (
      tester,
    ) async {
      for (final still in [false, true]) {
        final library = await pumpLibrary(tester, reduceMotion: still);
        library.container.read(libraryTabProvider.notifier).choose(_history);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));
        final onTheWay = library.tabBox(_history);
        await tester.pumpAndSettle();
        expect(library.tabBox(_history) == onTheWay, still);
        expect(inView(library, _history), isTrue);
      }
    });
  });

  for (final (name, preset, window) in [
    for (final preset in FormFactorPreset.values) (preset.name, preset, null),
    ('a phone 360 wide', FormFactorPreset.phonePortrait, const Size(360, 640)),
  ]) {
    testWidgets('$name, at 100 % and 200 % text: every part is under the one '
        'before it, no tab is cut, and nothing overflows', (tester) async {
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      for (final scale in [1.0, 2.0]) {
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        final library = await pumpLibrary(
          tester,
          preset: preset,
          counts: countsOf(downloads: 128, bookmarks: 1024, history: true),
          frames: [rowsOf(_downloads, toolbar: true)],
        );
        if (window != null) {
          tester.view.physicalSize = window * preset.devicePixelRatio;
          await tester.pumpAndSettle();
        }
        final why = '$name, $scale';
        void under(Finder above, Finder below) => expect(
          tester.getRect(below).top,
          greaterThanOrEqualTo(tester.getRect(above).bottom),
          reason: '$why: $below under $above',
        );
        under(_title, _tabs);
        under(_tabs, _toolbar);
        under(_toolbar, _row(_downloads, 0));
        for (final label in tester.renderObjectList<RenderParagraph>(
          find.descendant(of: _tabs, matching: find.byType(RichText)),
        )) {
          expect(
            label.size.width,
            greaterThanOrEqualTo(label.getMaxIntrinsicWidth(double.infinity)),
            reason: '$why: ${label.text.toPlainText()} is cut',
          );
        }
        for (final state in [
          const LibraryEmpty(),
          LibraryFailed(onRetry: () {}),
        ]) {
          for (final tab in LibraryTab.values) {
            library.show(LibraryFrame(tab: tab, state: state));
            await library.choose(tab);
            under(_tabs, find.byType(NfEmptyState));
          }
        }
        expect(tester.takeException(), isNull, reason: why);
      }
    });
  }

  testWidgets('a screen reader hears the title as a heading and each tab with '
      'its number and whether it is selected', (tester) async {
    final semantics = tester.ensureSemantics();
    try {
      await pumpLibrary(
        tester,
        counts: countsOf(downloads: 12, bookmarks: 0, history: true),
      );
      expect(
        tester.getSemantics(_title),
        isSemantics(label: 'Library', isHeader: true),
      );
      for (final (tab, label) in [
        (_downloads, 'Downloads\n12'),
        (_bookmarks, 'Bookmarks'),
        (_history, 'History'),
      ]) {
        expect(
          tester.getSemantics(findStop(tabStop(tab))),
          isSemantics(
            label: label,
            isButton: true,
            hasTapAction: true,
            isSelected: tab == _downloads,
          ),
        );
      }
    } finally {
      semantics.dispose();
    }
  });

  testWidgets('off a TV nothing takes focus by itself', (tester) async {
    for (final preset in _touchPresets) {
      final library = await pumpLibrary(
        tester,
        preset: preset,
        counts: countsOf(),
        frames: [const LibraryFrame(tab: _downloads, state: LibraryLoading())],
      );
      expect(focusedStopId(), isNull);
      library.count(countsOf(downloads: 1));
      await tester.pumpAndSettle();
      library.show(rowsOf(_downloads));
      await tester.pumpAndSettle();
      await library.choose(_bookmarks);
      expect(focusedStopId(), isNull, reason: preset.name);
    }
  });
}

/// Bookmarks that a case gives, and their number: one stream for each time the
/// store is asked.
final class _Bookmarks extends Fake implements BookmarkStore {
  final counts = <StreamController<int>>[];
  final lists = <StreamController<List<ListedBookmark>>>[];

  @override
  Stream<int> watchCount() {
    counts.add(StreamController<int>());
    return counts.last.stream;
  }

  @override
  Stream<List<ListedBookmark>> watchNewest({required int limit}) {
    lists.add(StreamController<List<ListedBookmark>>());
    return lists.last.stream;
  }
}
