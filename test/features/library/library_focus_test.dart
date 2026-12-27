// Plan 5A, task 5A-5 (the plan's §4, the brief's 3, 4 and 7): where a TV's
// focus goes in Library, over the app's own router and shell and made-up tabs.
// A made-up tab has forty rows of one stop each, library-<tab>.<index>, and,
// where a case says so, a toolbar with two buttons.
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart' show NfTabs;
import 'package:sky_core/sky_core.dart' show AppDestination, LibraryTab;
import 'package:sky_test/sky_test.dart'
    show FormFactorPreset, expectFocus, focusedStopId, press;
import 'package:skystream/common/navigation/app_navigator_provider.dart';
import 'package:skystream/features/library/application/downloads_list.dart';
import 'package:skystream/features/library/presentation/downloads_host.dart'
    show downloadStopOf;
import 'package:skystream/features/library/presentation/library_frame.dart';

import '../../support/library_page.dart' show tapLibraryTab;
import 'support/library_harness.dart';

const _downloads = LibraryTab.downloads;
const _bookmarks = LibraryTab.bookmarks;
const _history = LibraryTab.history;

/// Longer than the 150 ms after which a tab that focus rests on is selected.
const _rest = Duration(milliseconds: 160);

const LibraryFrame _loading = LibraryFrame(
  tab: _downloads,
  state: LibraryLoading(),
);

Future<LibraryHarness> _pump(
  WidgetTester tester, {
  TextDirection textDirection = TextDirection.ltr,
  bool known = true,
  List<LibraryFrame> frames = const [],
  bool real = false,
  String location = '/library',
}) => pumpLibrary(
  tester,
  preset: FormFactorPreset.tv,
  textDirection: textDirection,
  counts: known ? null : countsOf(),
  frames: frames,
  real: real,
  location: location,
);

void main() {
  group('first focus', () {
    testWidgets('is on the first row, past the toolbar', (tester) async {
      await _pump(tester, frames: [rowsOf(_downloads, toolbar: true)]);
      expectFocus(rowStop(_downloads, 0));
    });

    testWidgets('is on the selected tab while there is no row, never on a '
        "state's button", (tester) async {
      for (final state in [
        const LibraryEmpty(),
        LibraryFailed(onRetry: () {}),
      ]) {
        final library = await _pump(
          tester,
          known: false,
          frames: [LibraryFrame(tab: _bookmarks, state: state)],
        );
        library.count(countsOf(downloads: 0, bookmarks: 1));
        await tester.pumpAndSettle();
        expect(library.shown, _bookmarks);
        expectFocus(tabStop(_bookmarks));
      }
    });

    testWidgets('goes to rows that come late, unless a key has gone down', (
      tester,
    ) async {
      for (final key in ['', 'U']) {
        final library = await _pump(tester, frames: [_loading]);
        expectFocus(tabStop(_downloads));
        await press(tester, key);
        library.show(rowsOf(_downloads));
        await tester.pumpAndSettle();
        expectFocus(key.isEmpty ? rowStop(_downloads, 0) : tabStop(_downloads));
      }
    });

    testWidgets('waits on the tabs, choosing none by itself, until it is known '
        'which tab opens', (tester) async {
      final library = await _pump(tester, known: false);
      expectFocus(tabStop(_downloads));
      await tester.pump(const Duration(seconds: 1));
      expect((library.chosen, library.shown), (null, null));
      library.count(countsOf(downloads: 0, bookmarks: 0, history: true));
      await tester.pumpAndSettle();
      expect(library.shown, _history);
      expectFocus(rowStop(_history, 0));
    });

    testWidgets('a person who moves on the tabs before that chooses by it', (
      tester,
    ) async {
      final library = await _pump(tester, known: false);
      await press(tester, 'R');
      expectFocus(tabStop(_bookmarks));
      await tester.pump(_rest);
      expect(library.shown, _bookmarks);
      library.count(countsOf(downloads: 5));
      await tester.pumpAndSettle();
      expect(library.shown, _bookmarks);
      expectFocus(tabStop(_bookmarks));
    });
  });

  group('coming back', () {
    testWidgets('from another tab of the app and from a title page focus is on '
        'the row it left, where it was', (tester) async {
      final library = await _pump(
        tester,
        frames: [rowsOf(_downloads, toolbar: true)],
      );
      await press(tester, 'DDDDDDDDDDDD');
      expectFocus(rowStop(_downloads, 12));
      final place = library.scroll.pixels;
      expect(place, greaterThan(500));

      await library.goTab(AppDestination.settings);
      await library.goTab(AppDestination.library);
      expectFocus(rowStop(_downloads, 12));
      expect(library.scroll.pixels, place);

      await library.openTitle();
      expect(focusedStopId(), isNot(rowStop(_downloads, 12)));
      await library.back();
      expectFocus(rowStop(_downloads, 12));
      expect(library.scroll.pixels, place);
    });

    testWidgets('to rows that come late focus is on the row it left too, '
        'unless a key has gone down', (tester) async {
      for (final key in ['', 'U']) {
        final library = await _pump(tester);
        await press(tester, 'DDDDDDDDDDDD');
        final place = library.scroll.pixels;
        await library.goTab(AppDestination.settings);
        library.show(_loading);
        await library.goTab(AppDestination.library);
        expectFocus(tabStop(_downloads));
        await press(tester, key);
        library.show(rowsOf(_downloads));
        await tester.pumpAndSettle();
        expect(library.scroll.pixels, key.isEmpty ? place : 0);
        expectFocus(
          key.isEmpty ? rowStop(_downloads, 12) : tabStop(_downloads),
        );
      }
    });
  });

  group('on the tabs', () {
    for (final dir in TextDirection.values) {
      testWidgets('the arrows go along them, turned round with the text, and '
          'the first one leads to the rail: ${dir.name}', (tester) async {
        final (start, end) = dir == TextDirection.ltr ? ('L', 'R') : ('R', 'L');
        await _pump(tester, textDirection: dir);
        await press(tester, 'U');
        expectFocus(tabStop(_downloads));
        await press(tester, 'U');
        expectFocus(tabStop(_downloads));
        await press(tester, end);
        expectFocus(tabStop(_bookmarks));
        await press(tester, end);
        expectFocus(tabStop(_history));
        await press(tester, end);
        expectFocus(tabStop(_history));
        await press(tester, '$start$start');
        expectFocus(tabStop(_downloads));
        await press(tester, start);
        expectFocus('rail.library');
        await press(tester, end);
        expectFocus(tabStop(_downloads));
      });
    }

    testWidgets('focus that rests selects the tab and stays on it, the header '
        'being the same one', (tester) async {
      final library = await _pump(
        tester,
        frames: [rowsOf(_downloads, toolbar: true)],
      );
      await press(tester, 'UU');
      final header = tester.element(find.byType(NfTabs));
      for (final (key, tab) in [
        ('R', _bookmarks),
        ('R', _history),
        ('L', _bookmarks),
        ('L', _downloads),
      ]) {
        final before = library.shown;
        await press(tester, key);
        expect(library.shown, before, reason: 'not before 150 ms');
        await tester.pump(_rest);
        expect(library.shown, tab);
        expectFocus(tabStop(tab));
        expect(tester.element(find.byType(NfTabs)), same(header));
      }
    });

    for (final (key, name, tab) in [
      (LogicalKeyboardKey.arrowRight, 'on', _history),
      (LogicalKeyboardKey.arrowLeft, 'back', _downloads),
    ]) {
      testWidgets('a person who goes $name just as the tab they rested on is '
          'chosen, and before it shows, stays on the tabs', (tester) async {
        final library = await _pump(tester);
        await press(tester, 'U');
        await press(tester, 'R');
        // Time passes and no frame is drawn, as on a TV that is busy.
        await tester.binding.delayed(const Duration(milliseconds: 152));
        expect(library.chosen, _bookmarks);
        expect(library.shown, _downloads);
        await tester.sendKeyEvent(key, platform: 'android');
        await tester.pump();
        expect(library.shown, _bookmarks);
        expectFocus(tabStop(tab));
        await tester.pump(_rest);
        await tester.pumpAndSettle();
        expect(library.shown, tab);
        expectFocus(tabStop(tab));
      });
    }

    testWidgets('a tab left further down shows its top while focus is on the '
        'tabs', (tester) async {
      final library = await _pump(tester);
      await library.choose(_bookmarks);
      await press(tester, 'DDDDDDDDDDDD');
      expectFocus(rowStop(_bookmarks, 12));
      await library.choose(_history);
      await press(tester, 'U');
      expectFocus(tabStop(_history));
      await press(tester, 'L');
      await tester.pump(_rest);
      await tester.pumpAndSettle();
      expect((library.shown, library.scroll.pixels), (_bookmarks, 0));
      expectFocus(tabStop(_bookmarks));
      expect(tester.getRect(find.byType(NfTabs)).top, 63);
    });

    for (final key in ['D', 'O']) {
      testWidgets(
        '$key goes in: to the toolbar, else to the first row, else to '
        "a state's button, else nowhere",
        (tester) async {
          final library = await _pump(
            tester,
            frames: [
              rowsOf(_downloads, toolbar: true),
              LibraryFrame(
                tab: _history,
                state: LibraryFailed(onRetry: () {}),
              ),
            ],
          );
          await press(tester, 'UU');
          await press(tester, key);
          expectFocus('library-toolbar.one');

          // Within the 150 ms too: the tab gone into is the one focus is on.
          await press(tester, 'U');
          await press(tester, 'R$key');
          await tester.pumpAndSettle();
          expect(library.shown, _bookmarks);
          expectFocus(rowStop(_bookmarks, 0));

          await press(tester, 'U');
          await press(tester, 'R$key');
          await tester.pumpAndSettle();
          expect(library.shown, _history);
          expectFocus('library-state.retry');

          library.show(
            const LibraryFrame(tab: _history, state: LibraryEmpty()),
          );
          await tester.pumpAndSettle();
          expectFocus(tabStop(_history));
          await press(tester, key);
          await tester.pumpAndSettle();
          expectFocus(tabStop(_history));
        },
      );
    }

    testWidgets('going into a tab that loads waits for its rows, until another '
        'key goes down', (tester) async {
      for (final key in ['', 'U']) {
        final library = await _pump(
          tester,
          frames: [
            const LibraryFrame(tab: _bookmarks, state: LibraryLoading()),
          ],
        );
        await press(tester, 'URD');
        expect(library.shown, _bookmarks);
        expectFocus(tabStop(_bookmarks));
        await press(tester, key);
        library.show(rowsOf(_bookmarks, toolbar: true));
        await tester.pumpAndSettle();
        expectFocus(key.isEmpty ? 'library-toolbar.one' : tabStop(_bookmarks));
      }
    });
  });

  testWidgets('from the toolbar Up is the tab and Down the first row, and from '
      'the first row Up is the toolbar', (tester) async {
    await _pump(tester, frames: [rowsOf(_downloads, toolbar: true)]);
    await press(tester, 'U');
    expectFocus('library-toolbar.one');
    await press(tester, 'R');
    expectFocus('library-toolbar.two');
    await press(tester, 'U');
    expectFocus(tabStop(_downloads));
    await press(tester, 'D');
    expectFocus('library-toolbar.two');
    await press(tester, 'D');
    expectFocus(rowStop(_downloads, 0));
    await press(tester, 'DDU');
    expectFocus(rowStop(_downloads, 1));
  });

  testWidgets('Up from the first row of a page that scrolls whole brings the '
      'header back', (tester) async {
    final library = await _pump(tester);
    await library.choose(_bookmarks);
    await press(tester, 'DDDDDDDDDD');
    expect(library.scroll.pixels, greaterThan(400));
    await press(tester, 'UUUUUUUUUU');
    expectFocus(rowStop(_bookmarks, 0));
    await press(tester, 'U');
    await tester.pumpAndSettle();
    expectFocus(tabStop(_bookmarks));
    expect(library.scroll.pixels, 0);
  });

  group("a state's button", () {
    testWidgets('is under the tab, both ways, and does what it says', (
      tester,
    ) async {
      final library = await _pump(tester, real: true, known: false);
      library.count(countsOf(downloads: 0, bookmarks: 0, history: false));
      await tester.pumpAndSettle();
      expectFocus(tabStop(_downloads));
      // Downloads has none to go to.
      await press(tester, 'D');
      expectFocus(tabStop(_downloads));
      await press(tester, 'R');
      await tester.pump(_rest);
      await press(tester, 'D');
      expectFocus('library-state.explore');
      await press(tester, 'U');
      expectFocus(tabStop(_bookmarks));
      await press(tester, 'DO');
      await tester.pumpAndSettle();
      expect(library.app.location, '/explore');
      // Back in Library focus is where it was.
      await library.goTab(AppDestination.library);
      expectFocus('library-state.explore');
    });

    testWidgets('Retry keeps focus until the rows are there, and then the '
        'first row has it', (tester) async {
      var asked = 0;
      final failed = LibraryFrame(
        tab: _downloads,
        state: LibraryFailed(onRetry: () => asked++),
      );
      final library = await _pump(tester, frames: [failed]);
      await press(tester, 'DO');
      expect(asked, 1);
      expectFocus('library-state.retry');
      library.show(rowsOf(_downloads, toolbar: true));
      await tester.pumpAndSettle();
      expectFocus(rowStop(_downloads, 0));
    });
  });

  testWidgets("when the last row goes focus is on the tab, not on the state's "
      'button', (tester) async {
    final library = await _pump(tester, frames: [rowsOf(_bookmarks, count: 1)]);
    await library.choose(_bookmarks);
    expectFocus(rowStop(_bookmarks, 0));
    library.show(
      LibraryFrame(
        tab: _bookmarks,
        state: LibraryFailed(onRetry: () {}),
      ),
    );
    await tester.pumpAndSettle();
    expectFocus(tabStop(_bookmarks));
  });

  testWidgets('openLibrary puts focus in the tab it chooses: from Library '
      'itself, and from another tab', (tester) async {
    final library = await _pump(tester);
    await press(tester, 'DDD');
    final navigator = library.container.read(appNavigatorProvider)
      ..openLibrary(_bookmarks);
    await tester.pumpAndSettle();
    expect(library.shown, _bookmarks);
    expectFocus(rowStop(_bookmarks, 0));

    await library.goTab(AppDestination.settings);
    navigator.openLibrary(_history);
    await tester.pumpAndSettle();
    expect(library.shown, _history);
    expectFocus(rowStop(_history, 0));

    // By way of the tabs, whose tab is where Flutter would put focus back once
    // the row is gone; focus that rests there would choose it again.
    await press(tester, 'UD');
    await library.goTab(AppDestination.settings);
    navigator.openLibrary(_downloads);
    await tester.pumpAndSettle();
    await tester.pump(_rest);
    expect(library.app.location, '/library');
    expect(library.shown, _downloads);
    expectFocus(rowStop(_downloads, 0));
  });

  testWidgets('openLibrary shows its tab, and stays on it, when the person had '
      "left on another tab's name and the rows come late", (tester) async {
    final library = await _pump(tester);
    await press(tester, 'UR');
    await tester.pump(_rest);
    expectFocus(tabStop(_bookmarks));
    await library.goTab(AppDestination.home);
    library.show(_loading);
    library.container.read(appNavigatorProvider).openLibrary(_downloads);
    await tester.pumpAndSettle();
    expectFocus(tabStop(_downloads));
    library.show(rowsOf(_downloads));
    await tester.pumpAndSettle();
    await tester.pump(_rest);
    await tester.pumpAndSettle();
    expect(library.shown, _downloads);
    expectFocus(tabStop(_downloads));
  });

  testWidgets("openLibrary goes from the app's own rows of one tab to those of "
      'another, any two of them', (tester) async {
    final library = await _pump(tester, real: true);
    final navigator = library.container.read(appNavigatorProvider);
    final rows = {
      _downloads: downloadStopOf(DownloadsEntry.keyOfTask('0')),
      _bookmarks: 'library-bookmarks.0',
      _history: 'library-history.0',
    };
    // Each change of two, the row that had focus goes with its tab in the frame
    // that draws the next one.
    for (final tab in [
      _history,
      _downloads,
      _bookmarks,
      _downloads,
      _history,
      _bookmarks,
      _history,
    ]) {
      navigator.openLibrary(tab);
      await tester.pumpAndSettle();
      expect(library.shown, tab);
      expectFocus(rows[tab]!);
    }
  });

  // Downloads' rows are there from the first frame, once they have been shown,
  // and that frame takes out what had focus.
  for (final (way, leave) in <(String, Future<void> Function(LibraryHarness))>[
    ('History', (library) => library.choose(_history)),
    (
      'another tab of the app',
      (library) async {
        await library.goTab(AppDestination.settings);
        await press(library.tester, 'R');
      },
    ),
    ('a page over Library', (library) => library.openTitle()),
  ]) {
    testWidgets("a link to Downloads shows its rows and gives the first one "
        'focus, from $way', (tester) async {
      final library = await _pump(tester, real: true);
      final row = downloadStopOf(DownloadsEntry.keyOfTask('0'));
      expectFocus(row);
      await leave(library);
      expect(focusedStopId(), isNot(row));
      library.app.router.go('/library?tab=downloads');
      await tester.pumpAndSettle();
      expect(library.app.location, '/library');
      expect(library.shown, _downloads);
      expectFocus(row);
    });
  }

  testWidgets('a tab that changes while focus is on the rail leaves it '
      'there', (tester) async {
    final library = await _pump(tester);
    await press(tester, 'L');
    expectFocus('rail.library');
    await library.choose(_bookmarks);
    expectFocus('rail.library');
    library.show(const LibraryFrame(tab: _bookmarks, state: LibraryEmpty()));
    await tester.pumpAndSettle();
    expectFocus('rail.library');
    await press(tester, 'R');
    expectFocus(tabStop(_bookmarks));
  });

  testWidgets('Back goes to the rail from anywhere in Library, and moves '
      'nothing in it', (tester) async {
    final library = await _pump(
      tester,
      frames: [rowsOf(_downloads, toolbar: true)],
    );
    await press(tester, 'DDDDDDDDDDDD');
    final place = library.scroll.pixels;
    await press(tester, 'B');
    expectFocus('rail.library');
    expect((library.scroll.pixels, library.app.exits), (place, 0));
    await press(tester, 'R');
    expectFocus(rowStop(_downloads, 12));
    for (final keys in ['UUUUUUUUUUUUU', 'U']) {
      await press(tester, keys);
      final from = focusedStopId();
      await press(tester, 'B');
      expectFocus('rail.library');
      await press(tester, 'R');
      expectFocus(from!);
    }
    await press(tester, 'BB');
    await tester.pumpAndSettle();
    expect(library.app.location, '/home');
  });

  testWidgets(
    'a keyboard on a desktop goes from the tabs to the rows and back, '
    'and a tab that has focus is not chosen by that',
    (tester) async {
      final library = await pumpLibrary(
        tester,
        preset: FormFactorPreset.desktop,
        frames: [rowsOf(_downloads, toolbar: true)],
      );
      await tapLibraryTab(tester, _bookmarks);
      expect(library.shown, _bookmarks);
      // The first key after the mouse only shows where focus is.
      await press(tester, 'D');
      expectFocus(tabStop(_bookmarks));
      await press(tester, 'D');
      expectFocus(rowStop(_bookmarks, 0));
      await press(tester, 'U');
      expectFocus(tabStop(_bookmarks));
      await press(tester, 'L');
      await tester.pump(const Duration(seconds: 1));
      expectFocus(tabStop(_downloads));
      expect(library.shown, _bookmarks);
      await press(tester, 'O');
      await tester.pumpAndSettle();
      expect(library.shown, _downloads);
      expectFocus(tabStop(_downloads));
    },
  );

  testWidgets('a page over Library gets no focus taken from it when rows come '
      'under it', (tester) async {
    final library = await _pump(tester, frames: [_loading]);
    await library.openTitle();
    final held = FocusManager.instance.primaryFocus;
    library.show(rowsOf(_downloads));
    await tester.pumpAndSettle();
    expect(FocusManager.instance.primaryFocus, same(held));
    await library.back();
    expectFocus(tabStop(_downloads));
  });
}
