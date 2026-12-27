// Plan 5A, task 5A-9 (5A-R7 to 5A-R9, 5A-R13 to 5A-R15, and §4's rows):
// Library's Downloads on the screen, over the app's own router.

// Library's tab and its ticks can lie in a scope of their own, over a title. These
// tests read the app's own.
// ignore_for_file: riverpod_lint/provider_dependencies

import 'dart:async';

import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart'
    show
        FocusEngine,
        FocusMemory,
        NfMediaRow,
        NfMediaRowProgress,
        NfSkeleton,
        NfSpinner,
        NfToolbar,
        loadNfFonts;
import 'package:sky_core/sky_core.dart'
    show DownloadPhase, DownloadProblem, LibraryTab, MultimediaContentType;
import 'package:sky_data/sky_data.dart' show DataStoreException, DownloadRow;
import 'package:sky_test/sky_test.dart';
import 'package:skystream/common/downloads/saved_files.dart';
import 'package:skystream/features/library/application/downloads_list.dart';
import 'package:skystream/features/library/application/library_downloads.dart';
import 'package:skystream/features/library/application/library_tab.dart';
import 'package:skystream/features/library/application/saved_play.dart';
import 'package:skystream/features/library/presentation/download_row.dart';
import 'package:skystream/features/library/presentation/library_screen.dart';

import '../../support/player_probe.dart' show PlayerProbe;
import '../../support/pump_router_app.dart';
import 'support/downloads.dart';
import 'support/downloads_page.dart';
import 'support/library_harness.dart' show countsOf, tabStop;

const _phone = FormFactorPreset.phonePortrait;
const _tv = FormFactorPreset.tv;
const _desktop = FormFactorPreset.desktop;

const _gone = 'File not found. It was moved or deleted.';
const _outOfReach = "Can't reach its folder. Is the card or drive connected?";

void main() {
  group('what a row says', () {
    testWidgets('each state in its words, with its bar, its size and its Play, '
        'and nothing is cut or too high', (tester) async {
      final page = await openDownloads(tester, [
        for (final (index, (phase, problem)) in [
          (DownloadPhase.running, null),
          (DownloadPhase.queued, null),
          (DownloadPhase.starting, null),
          (DownloadPhase.waiting, DownloadProblem.noNetwork),
          (DownloadPhase.paused, null),
          (DownloadPhase.failed, DownloadProblem.noSpace),
          (DownloadPhase.failed, DownloadProblem.other),
        ].indexed)
          rowOf(
            'p$index',
            title: 'Title $index',
            type: MultimediaContentType.series,
            episode: episodeOf(2, 5, name: 'The Ash Road'),
            phase: phase,
            problem: problem,
            total: 6400000000,
            received: 800000000,
            created: index,
          ),
        rowOf('done', title: 'Done', total: 1900000000, finished: 3),
        rowOf('small', title: 'Small', total: 850400000, finished: 2),
      ], preset: _desktop);
      tester.view.physicalSize =
          const Size(1440, 2400) * tester.view.devicePixelRatio;
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      List<Object?> of(String key) {
        final row = tester.widget<NfMediaRow>(
          find.descendant(
            of: page.line(key),
            matching: find.byType(NfMediaRow),
          ),
        );
        return [
          row.status!.text,
          row.status!.detail,
          row.progress != null,
          row.actions.map((action) => action.id).join(','),
        ];
      }

      expect(of('task:p0'), ['Downloading', null, true, 'go,more']);
      expect(of('task:p1'), ['Queued', null, true, 'go,more']);
      expect(of('task:p2'), ['Starting', null, true, 'go,more']);
      expect(of('task:p3'), ['No connection', null, true, 'go,more']);
      expect(of('task:p4'), ['Paused', null, true, 'go,more']);
      expect(of('task:p5'), ['Failed', 'Not enough space', false, 'go,more']);
      expect(of('task:p6'), ['Failed', null, false, 'go,more']);
      expect(of('task:done'), ['Completed', '1.9 GB', false, 'go,more']);
      expect(of('task:small'), ['Completed', '850 MB', false, 'go,more']);
      expect(find.text('S2 E5: The Ash Road'), findsNWidgets(7));
      expect(find.text('800 MB / 6.4 GB'), findsNWidgets(5));
      expect(find.text('12%'), findsNWidgets(5));
      expect(find.text('In progress'), findsOneWidget);
      expect(
        find.text('2 downloading · 1 queued · 1 waiting · 1 paused · 2 failed'),
        findsOneWidget,
      );
      expect(find.text('Downloaded'), findsOneWidget);
      expect(find.text('2.8 GB'), findsOneWidget);
    });

    testWidgets('a file that is gone or out of reach says so in place of its '
        'size, and without a folder there is no Play', (tester) async {
      final disk = MadeUpDisk()
        ..looks = const {'a': FileGone(), 'b': FileOutOfReach()};
      final page = await openDownloads(tester, [
        rowOf('a', title: 'A', total: 5, finished: 2),
        rowOf('b', title: 'B', total: 5, finished: 1),
      ], disk: disk);
      expect(find.textContaining(_gone), findsOneWidget);
      expect(find.textContaining(_outOfReach), findsOneWidget);
      expect(find.textContaining('MB', findRichText: true), findsNothing);
      expect(findStop(rowStopOf('task:a', 'go')), findsOneWidget);
      expect(findStop(rowStopOf('task:b', 'go')), findsNothing);
      expect(page.disk.looked, 1);
    });
  });

  group('one change', () {
    testWidgets('of a download builds its row alone, and of what has arrived '
        'its bar alone', (tester) async {
      DownloadRow running(int received, {DownloadProblem? problem}) => rowOf(
        'r',
        title: 'Running',
        phase: DownloadPhase.waiting,
        problem: problem,
        total: 1000000000,
        received: received,
      );
      final page = await openDownloads(tester, [running(1), ...films(3)]);
      final built = <String>[];
      debugOnRebuildDirtyWidget = (element, _) {
        final widget = element.widget;
        if (widget is DownloadLine) built.add(widget.entryKey);
        if (widget is LibraryScreen) built.add('page');
        if (widget is NfMediaRowProgress) built.add('bar');
        if (widget is NfMediaRow) built.add('row');
      };
      addTearDown(() => debugOnRebuildDirtyWidget = null);

      await page.put([running(500000000), ...films(3)]);
      expect(find.text('50%'), findsOneWidget);
      expect(built.toSet(), {'bar'});

      built.clear();
      await page.put([
        running(500000000, problem: DownloadProblem.siteBusy),
        ...films(3),
      ]);
      expect(find.textContaining('The site is busy'), findsOneWidget);
      debugOnRebuildDirtyWidget = null;
      expect(
        built.toSet().intersection({'page', 'task:f0', 'task:f1'}),
        isEmpty,
      );
      expect(built, contains('task:r'));
    });

    testWidgets('above the first row in view moves nothing, and nor does the '
        "disk's answer that comes late", (tester) async {
      final disk = MadeUpDisk()..held = Completer();
      final page = await openDownloads(tester, films(40, total: 5), disk: disk);
      // Under 200 % text a second line of status makes a row higher.
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpAndSettle();
      await page.scrollTo(2000);
      final first = page.lines[2];
      final (top, offset) = (page.topOf(first), page.scroll.pixels);
      expect(offset, 2000);

      disk.looks = {for (var i = 0; i < 6; i++) 'f$i': const FileGone()};
      disk.held!.complete();
      await tester.pumpAndSettle();
      expect(page.topOf(first), moreOrLessEquals(top));
      expect(page.scroll.pixels, greaterThan(offset + 6));

      await page.put([
        rowOf('new', title: 'New', phase: DownloadPhase.queued),
        ...films(40, total: 5),
      ]);
      expect(page.topOf(first), moreOrLessEquals(top));
      await page.scrollTo(0);
      expect(page.lines.first, 'head:inProgress');
    });
  });

  testWidgets('the page knows how long it is before its last row is built', (
    tester,
  ) async {
    final page = await openDownloads(tester, [
      for (var i = 0; i < 30; i++)
        rowOf('p$i', title: 'On its way $i', phase: DownloadPhase.queued),
      ...films(30),
    ]);
    final length = page.scroll.maxScrollExtent;
    await page.scrollTo(length);
    expect(page.scroll.maxScrollExtent, moreOrLessEquals(length));
    expect(page.lines.last, 'task:f29');
  });

  group('a show', () {
    testWidgets('opens and closes by a press on its card and on its arrow, and '
        'nothing above its episodes moves', (tester) async {
      final page = await openDownloads(tester, [...films(2), ...episodes(3)]);
      final before = [for (final line in page.lines) page.topOf(line)];
      expect(page.lines, ['head:downloaded', 'task:f0', 'task:f1', showCard]);
      expect(find.text('3 Episodes'), findsOneWidget);
      await tester.tap(find.text('Show'), warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(page.lines.sublist(4), ['task:e1', 'task:e2', 'task:e3']);
      expect(find.text('S1 E1: Part 1'), findsOneWidget);
      expect([for (final line in page.lines.take(4)) page.topOf(line)], before);
      await tester.tap(findStop(rowStopOf(showCard, 'expand')));
      await tester.pumpAndSettle();
      expect(page.lines, hasLength(4));
    });

    testWidgets('of 500 open episodes builds a screen of them, and focus comes '
        'back to the 400th', (tester) async {
      final page = await openDownloads(tester, episodes(500), preset: _tv);
      page.container
          .read(openShowsProvider.notifier)
          .toggle('https://made.test/Show');
      await tester.pumpAndSettle();
      expect(page.lines.length, lessThan(30));

      final each = tester.getSize(page.line('task:e3')).height;
      await page.scrollTo(400 * each);
      final row = page.lines[page.lines.length ~/ 2];
      page.disk.looks[row.substring(5)] = there;
      final context = tester.element(page.line(row));
      FocusEngine.of(context)
          .focusStop(FocusMemory.routeKeyOf(context), rowStopOf(row));
      await tester.pumpAndSettle();
      expectFocus(rowStopOf(row));
      final top = page.topOf(row);

      await press(tester, 'O');
      await tester.pumpAndSettle();
      expect(find.byType(PlayerProbe), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expectFocus(rowStopOf(row));
      expect(page.topOf(row), moreOrLessEquals(top));
      expect(page.lines.length, lessThan(40));
    });

    testWidgets('that gets its second episode under focus becomes a card with '
        'focus on it, and the last episode left takes it back', (tester) async {
      final page = await openDownloads(tester, [
        ...films(1),
        ...episodes(1),
      ], preset: _tv);
      await press(tester, 'D');
      expectFocus(rowStopOf('task:e1'));
      await page.put([...films(1), ...episodes(2)]);
      expectFocus(rowStopOf(showCard));
      await page.put([...films(1), ...episodes(1, from: 2)]);
      expectFocus(rowStopOf('task:e2'));
    });
  });

  group('on a TV', () {
    testWidgets('focus starts on the first row; Up and Down go from row to '
        'row, from Play to Play, and to Delete on a row without one', (
      tester,
    ) async {
      final page = await openDownloads(tester, [
        // Its kind can't be saved, and nothing opens its title.
        rowOf(
          'p',
          title: 'P',
          phase: DownloadPhase.failed,
          problem: DownloadProblem.unsupported,
        ),
        ...films(30),
      ], preset: _tv);
      expectFocus(rowStopOf('task:p'));
      await press(tester, 'D');
      expectFocus(rowStopOf('task:f0'));
      await press(tester, 'R');
      expectFocus(rowStopOf('task:f0', 'go'));
      await press(tester, 'D');
      expectFocus(rowStopOf('task:f1', 'go'));
      await press(tester, 'U');
      // A row without Play has its Delete there.
      await press(tester, 'U');
      expectFocus(rowStopOf('task:p', 'delete'));
      await press(tester, 'U');
      expectFocus('library-downloads-bar.select');
      await press(tester, 'U');
      expectFocus(tabStop(LibraryTab.downloads));
      await press(tester, 'D');
      expectFocus('library-downloads-bar.select');
      await press(tester, 'D');
      expectFocus(rowStopOf('task:p', 'delete'));
      await press(tester, 'L');
      expectFocus(rowStopOf('task:p'));

      for (var i = 0; i < 25; i++) {
        await press(tester, 'D');
        final row = tester.getRect(findStop(rowStopOf('task:f$i')));
        expect(row.top, greaterThanOrEqualTo(0));
        expect(row.bottom, lessThanOrEqualTo(540));
      }
      expect(page.lines, isNot(contains('task:p')));
    });

    testWidgets('OK opens a card, keeps focus and the card in their places, '
        'and Down goes in', (tester) async {
      final page = await openDownloads(tester, [
        ...films(1),
        ...episodes(12),
        rowOf('last', title: 'Last', finished: -5),
      ], preset: _tv);
      await press(tester, 'D');
      expectFocus(rowStopOf(showCard));
      final top = page.topOf(showCard);
      await press(tester, 'O');
      await tester.pumpAndSettle();
      expectFocus(rowStopOf(showCard));
      expect(page.topOf(showCard), top);
      await press(tester, 'D');
      expectFocus(rowStopOf('task:e1'));
      await press(tester, 'L');
      expect(focusedStopId(), isNot(startsWith('library-')));
    });
  });

  group('focus on a TV', () {
    testWidgets(
      'on a row that goes is on the next one, and on a Play that goes '
      'on its row',
      (tester) async {
        final disk = MadeUpDisk()..looks = {'f1': const FileOutOfReach()};
        final page = await openDownloads(
          tester,
          films(3),
          preset: _tv,
          disk: disk,
        );
        page.container.read(downloadLooksProvider.notifier).note('f1', there);
        await tester.pumpAndSettle();
        await page.put(films(3).sublist(1));
        expectFocus(rowStopOf('task:f1'));
        await press(tester, 'R');
        expectFocus(rowStopOf('task:f1', 'go'));
        await press(tester, 'O');
        await tester.pump();
        await tester.pump(const Duration(seconds: 10));
        await tester.pumpAndSettle();
        expect(findStop(rowStopOf('task:f1', 'go')), findsNothing);
        expectFocus(rowStopOf('task:f1'));
      },
    );

    testWidgets('stays on a row that goes to another section, which is not '
        'built anew for that', (tester) async {
      // The last one in progress: from any other, focus goes to the next.
      List<DownloadRow> rows({required bool isDone}) => [
        for (var i = 0; i < 3; i++)
          rowOf(
            'p$i',
            title: 'On its way $i',
            created: i,
            phase: i == 2 && isDone ? DownloadPhase.done : DownloadPhase.queued,
            finished: 2000,
          ),
        ...films(20),
      ];
      final page = await openDownloads(
        tester,
        rows(isDone: false),
        preset: _tv,
      );
      for (final action in [null, 'delete']) {
        await focusRow(page, 'task:p2', action);
        final row = tester.element(page.line('task:p2'));
        final visits = <String?>[];
        void note() => visits.add(focusedStopId());
        FocusManager.instance.addListener(note);
        await page.put(rows(isDone: true));
        FocusManager.instance.removeListener(note);
        expect(
          page.container
              .read(downloadsListProvider)
              .value!
              .entries
              .where((entry) => entry.key == 'task:p2')
              .single,
          isA<DownloadEntry>().having(
            (entry) => entry.stand,
            'stand',
            DownloadStand.completed,
          ),
        );
        expect(tester.element(page.line('task:p2')), same(row));
        expect(visits, everyElement(rowStopOf('task:p2', action)));
        expectFocus(rowStopOf('task:p2', action));
        await page.put(rows(isDone: false));
      }
    });

    testWidgets('keeps its row in view while rows come in above it in the '
        'middle of a glide', (tester) async {
      final page = await openDownloads(tester, films(40), preset: _tv);
      // A press of its own glides, where one of a quick run jumps.
      for (var i = 0; !page.scroll.isScrollingNotifier.value; i++) {
        expect(i, lessThan(20), reason: 'no press moved the page');
        await tester.pump(const Duration(seconds: 1));
        await press(tester, 'D');
      }
      final held = page.focusedRow;
      expect(held, isNot('task:f0'));
      await page.put([
        for (var i = 0; i < 6; i++)
          rowOf('new$i', title: 'New $i', finished: 5000 + i),
        ...films(40),
      ]);
      expectFocus(rowStopOf(held));
      final row = tester.getRect(page.line(held));
      final list = tester.getRect(page.scroller);
      expect(row.top, greaterThanOrEqualTo(list.top));
      expect(row.bottom, lessThanOrEqualTo(list.bottom));
      await press(tester, 'U');
      final above = int.parse(held.substring('task:f'.length)) - 1;
      expectFocus(rowStopOf('task:f$above'));
    });
  });

  testWidgets('a scroll by a trackpad goes on while rows come and go above it, '
      'also after a key', (tester) async {
    final page = await openDownloads(tester, films(80), preset: _desktop);
    await focusRow(page, 'task:f3');
    await press(tester, 'D');
    await tester.pumpAndSettle();
    expectFocus(rowStopOf('task:f4'));
    final centre = tester.getCenter(page.scroller);
    final pad = await tester.createGesture(kind: PointerDeviceKind.trackpad);
    await pad.panZoomStart(centre);
    var pan = 0.0;
    Future<double> scrolled() async {
      final before = page.scroll.pixels;
      await pad.panZoomUpdate(centre, pan: Offset(0, pan -= 40));
      await tester.pump(const Duration(milliseconds: 16));
      return page.scroll.pixels - before;
    }

    for (var i = 0; i < 4; i++) {
      await scrolled();
    }
    expect(tester.any(page.line('task:f4')), isTrue);
    page.container.read(leavingDownloadsProvider.notifier).hide({'f0'});
    await tester.pump();
    await tester.pump();
    for (var i = 0; i < 6; i++) {
      expect(await scrolled(), moreOrLessEquals(40), reason: '$i');
    }
    await pad.panZoomEnd();
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  group('Play', () {
    testWidgets('opens the player on the file, once however often it is '
        'pressed', (tester) async {
      final disk = MadeUpDisk()..looks = const {'f0': there};
      final page = await openDownloads(tester, films(2), disk: disk);
      disk.held = Completer();
      final play = findStop(rowStopOf('task:f0', 'go'));
      await tester.tap(play);
      await tester.tap(play);
      await tester.tap(find.text('Film 0'), warnIfMissed: false);
      await tester.pump();
      disk.held!.complete();
      await tester.pumpAndSettle();
      expect(disk.asked, ['f0']);
      final probe = tester.widget<PlayerProbe>(find.byType(PlayerProbe));
      expect(probe.launch.preloadedStreams!.single.url, '/saved/x.mp4');
      expect(probe.launch.preloadedStreams!.single.source, 'Downloaded');
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(PlayerProbe, skipOffstage: false), findsNothing);
      await tester.tap(find.text('Film 0'), warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(disk.asked, ['f0', 'f0'], reason: 'it can be played again');
      expect(page.container.read(downloadLooksProvider)['f0']?.look, there);
    });

    testWidgets('shows that it still looks when the drive takes a moment', (
      tester,
    ) async {
      final disk = MadeUpDisk()..looks = const {'f0': there};
      await openDownloads(tester, films(2), disk: disk);
      disk.held = Completer();
      await tester.tap(findStop(rowStopOf('task:f0', 'go')));
      await tester.pump();
      await tester.pump(SavedPlay.moment - const Duration(milliseconds: 1));
      expect(find.byType(NfSpinner), findsNothing);
      await tester.pump(const Duration(milliseconds: 1));
      await tester.pump();
      expect(
        find.descendant(
          of: findStop(rowStopOf('task:f0', 'go')),
          matching: find.byType(NfSpinner),
        ),
        findsOneWidget,
      );
      expect(find.byType(NfSpinner), findsOneWidget);
      disk.held!.complete();
      await tester.pumpAndSettle();
      expect(find.byType(PlayerProbe), findsOneWidget);
      expect(find.byType(NfSpinner, skipOffstage: false), findsNothing);
    });

    testWidgets('opens nothing once the person has gone to another tab of '
        'Library', (tester) async {
      final disk = MadeUpDisk()
        ..looks = const {'f0': there}
        ..held = Completer();
      final page = await openDownloads(tester, films(2), disk: disk);
      await tester.tap(findStop(rowStopOf('task:f0', 'go')));
      await tester.pump();
      page.container
          .read(libraryTabProvider.notifier)
          .choose(LibraryTab.bookmarks);
      await tester.pumpAndSettle();
      disk.held!.complete();
      await tester.pumpAndSettle();
      expect(disk.asked, ['f0']);
      expect(find.byType(PlayerProbe), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('of a file that went says so, and its row does from then '
        'on', (tester) async {
      final disk = MadeUpDisk();
      await openDownloads(tester, films(2, total: 5), disk: disk);
      expect(find.textContaining(_gone), findsNothing);
      disk.looks = const {'f0': FileGone(), 'f1': FileOutOfReach()};
      await tester.tap(findStop(rowStopOf('task:f0', 'go')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.textContaining(_gone), findsNWidgets(2));
      await tester.pump(const Duration(seconds: 10));
      await tester.pumpAndSettle();
      expect(find.textContaining(_gone), findsOneWidget);

      // A press on a row out of reach looks again.
      await tester.tap(find.text('Film 1'), warnIfMissed: false);
      await tester.pump();
      await tester.pump(const Duration(seconds: 10));
      await tester.pumpAndSettle();
      expect(find.textContaining(_outOfReach), findsOneWidget);
      disk.looks = const {'f1': there};
      await tester.tap(find.text('Film 1'), warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(find.byType(PlayerProbe), findsOneWidget);
    });

    testWidgets('shows that it looks again on a row that is out of reach, '
        'which has no Play', (tester) async {
      for (final (preset, action) in [(_phone, 'more'), (_tv, 'delete')]) {
        final disk = MadeUpDisk()..looks = const {'f0': FileOutOfReach()};
        final page = await openDownloads(
          tester,
          films(2),
          preset: preset,
          disk: disk,
        );
        expect(findStop(rowStopOf('task:f0', 'play')), findsNothing);
        disk.held = Completer();
        if (preset == _tv) {
          await focusRow(page, 'task:f0');
          await press(tester, 'O');
        } else {
          await tester.tap(find.text('Film 0'), warnIfMissed: false);
        }
        await tester.pump();
        await tester.pump(SavedPlay.moment);
        await tester.pump();
        expect(
          find.descendant(
            of: findStop(rowStopOf('task:f0', action)),
            matching: find.byType(NfSpinner),
          ),
          findsOneWidget,
          reason: preset.name,
        );
        expect(find.byType(NfSpinner), findsOneWidget);
        disk.held!.complete();
        await tester.pump(const Duration(seconds: 10));
        await tester.pumpAndSettle();
        expect(find.byType(NfSpinner, skipOffstage: false), findsNothing);
      }
    });

    testWidgets('of one from before schema 4 looks for its file first', (
      tester,
    ) async {
      final disk = MadeUpDisk()..old.add('old');
      await openDownloads(tester, [
        rowOf('old', title: 'Old', phase: null),
      ], disk: disk);
      disk.looks = const {'old': FileOutOfReach()};
      await tester.tap(find.text('Old'), warnIfMissed: false);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.textContaining(_outOfReach), findsNWidgets(2));
      await tester.pump(const Duration(seconds: 10));
      await tester.pumpAndSettle();
      disk.looks = const {'old': there};
      await tester.tap(find.text('Old'), warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(find.byType(PlayerProbe), findsOneWidget);
    });

    testWidgets("says so when the app's own list can't be read", (
      tester,
    ) async {
      final disk = MadeUpDisk();
      await openDownloads(tester, films(1), disk: disk);
      disk.held = Completer();
      await tester.tap(findStop(rowStopOf('task:f0', 'go')));
      await tester.pump();
      disk.held!.completeError(
        const DataStoreException('select', 'SqliteException', 'broken'),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text("Couldn't load your downloads"), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpAndSettle(const Duration(seconds: 1));
      expect(find.byType(PlayerProbe), findsNothing);
    });

    testWidgets('of a row that goes meanwhile harms nothing', (tester) async {
      final disk = MadeUpDisk()..held = Completer();
      final page = await openDownloads(tester, films(2), disk: disk);
      await tester.tap(findStop(rowStopOf('task:f0', 'go')));
      await page.put([films(2).last]);
      disk.held!.complete();
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byType(PlayerProbe), findsNothing);

      disk
        ..held = Completer()
        ..looks = const {'f1': FileGone()};
      await tester.tap(findStop(rowStopOf('task:f1', 'go')));
      await page.put([]);
      disk.held!.complete();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(tester.takeException(), isNull);
      expect(find.textContaining(_gone), findsOneWidget);
      await tester.pumpAndSettle(const Duration(seconds: 1));
    });
  });

  group('the tab', () {
    testWidgets('is empty without a download, and has its bar and rows with '
        'the first one', (tester) async {
      final page = await openDownloads(tester, []);
      expect(find.text('No downloads yet'), findsOneWidget);
      expect(find.byType(NfToolbar), findsNothing);
      await page.put(films(1));
      expect(find.text('All downloads'), findsOneWidget);
      expect(find.text('Film 0'), findsOneWidget);
    });

    testWidgets('is called a queue only while something in it is not done', (
      tester,
    ) async {
      final page = await openDownloads(tester, films(2));
      void expectName(String name, {required String not}) {
        expect(find.text(name), findsOneWidget);
        expect(find.text(not), findsNothing);
      }

      expectName('All downloads', not: 'Download queue');
      for (final phase in DownloadPhase.values) {
        if (phase == DownloadPhase.done) continue;
        await page.put([...films(2), rowOf('new', phase: phase)]);
        expectName('Download queue', not: 'All downloads');
      }
      // An episode in a closed card counts too.
      await page.put([
        ...episodes(2),
        rowOf(
          'e3',
          title: 'Show',
          episode: episodeOf(1, 3),
          phase: DownloadPhase.failed,
        ),
      ]);
      expect(page.rows, [showCard]);
      expectName('Download queue', not: 'All downloads');
      await page.put(episodes(3));
      expectName('All downloads', not: 'Download queue');
    });

    testWidgets('shows still shapes while the store is slow', (tester) async {
      final store = StreamController<List<DownloadRow>>();
      addTearDown(store.close);
      await pumpRouterApp(
        tester,
        location: '/library',
        overrides: [
          libraryCountsProvider.overrideWithValue(countsOf(downloads: 1)),
          libraryDownloadsProvider.overrideWith((ref) => store.stream),
        ],
      );
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byType(NfSkeleton), findsWidgets);
      expect(tester.takeException(), isNull);
    });

    testWidgets('looks at the disk again when Library is opened again, and '
        'comes back where it was', (tester) async {
      final page = await openDownloads(tester, films(40));
      await page.scrollTo(1500);
      final first = page.lines[1], top = page.topOf(page.lines[1]);
      expect(page.disk.looked, 1);
      page.app.router.go('/');
      await tester.pumpAndSettle();
      page.app.router.go('/library');
      await tester.pumpAndSettle();
      expect(page.topOf(first), moreOrLessEquals(top));
      expect(page.lines.length, lessThan(20));
      expect(page.disk.looked, 2);
    });
  });

  group('the longest texts fit', () {
    for (final (language, scale) in [('en', 1.0), ('hi', 2.0), ('kn', 2.0)]) {
      testWidgets('$language at ${scale * 100} % on a phone 360 wide', (
        tester,
      ) async {
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        final name = 'Sample ' * 43;
        final disk = MadeUpDisk()..looks = const {'b': FileOutOfReach()};
        await openDownloads(
          tester,
          [
            rowOf(
              'a',
              title: name,
              type: MultimediaContentType.series,
              episode: episodeOf(2, 5, name: name),
              phase: DownloadPhase.failed,
              problem: DownloadProblem.linkExpired,
            ),
            rowOf('b', title: name, finished: 2),
            ...episodes(2),
          ],
          preset: _phone,
          disk: disk,
          locale: Locale(language),
        );
        tester.view.physicalSize =
            const Size(360, 2400) * tester.view.devicePixelRatio;
        await tester.pumpAndSettle();
        await tester.tap(find.text('Show'), warnIfMissed: false);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.byType(DownloadLine), findsNWidgets(7));
      });
    }

    for (final scale in const [1.0, 2.0]) {
      testWidgets(
        'at ${scale * 100} % a show still says how many have failed',
        (tester) async {
          // The tests' own letters are all as wide as they are high. The app's
          // stay loaded for whatever runs after this, so these are the file's last cases.
          await tester.runAsync(loadNfFonts);
          tester.platformDispatcher.textScaleFactorTestValue = scale;
          addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
          final page = await openDownloads(tester, [
            ...episodes(5),
            rowOf(
              'e6',
              title: 'Show',
              episode: episodeOf(1, 6),
              phase: DownloadPhase.failed,
            ),
          ]);
          tester.view.physicalSize =
              const Size(360, 1200) * tester.view.devicePixelRatio;
          await tester.pumpAndSettle();
          final line = tester.renderObject<RenderParagraph>(
            find.descendant(
              of: page.line(showCard),
              matching: find.textContaining('1 failed', findRichText: true),
            ),
          );
          expect(line.didExceedMaxLines, isFalse);
        },
      );
    }
  });
}
