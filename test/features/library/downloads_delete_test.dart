// Plan 5A, task 5A-10 (5A-R12 and 5A-R13): deleting under Library's Downloads
// on the screen: the question, what a yes and a no do, what stays, and where
// focus goes. The rules are in downloads_removal_test.dart.

// Library's tab and its ticks can lie in a scope of their own, over a title. These
// tests read the app's own.
// ignore_for_file: riverpod_lint/provider_dependencies

import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart' show SynchronousFuture;
import 'package:flutter/services.dart'
    show LogicalKeyboardKey, PhysicalKeyboardKey;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart' show NfMediaRow, NfMediaRowAction;
import 'package:sky_core/sky_core.dart'
    show AppDestination, DownloadPhase, DubStatus, MultimediaItem;
import 'package:sky_data/sky_data.dart'
    show DownloadFile, DownloadRecord, DownloadRow, DownloadTitle;
import 'package:sky_test/sky_test.dart';
import 'package:skystream/common/downloads/left_overs.dart';
import 'package:skystream/common/downloads/removal.dart';
import 'package:skystream/common/downloads/saved_files.dart';
import 'package:skystream/common/downloads/v2_tasks.dart';
import 'package:skystream/common/navigation/app_navigator_provider.dart';
import 'package:skystream/features/library/application/downloads_removal.dart';
import 'package:skystream/features/library/application/downloads_selection.dart';
import 'package:skystream/features/library/application/library_downloads.dart';
import 'package:skystream/features/library/presentation/downloads_bar.dart';
import 'package:skystream/features/library/presentation/downloads_host.dart';
import 'package:skystream/l10n/generated/app_localizations_en.dart';

import '../../common/downloads/support/saved_device.dart';
import '../../support/page_names.dart' show announced;
import 'support/downloads.dart';
import 'support/downloads_page.dart';

final _l10n = AppLocalizationsEn();

const _phone = FormFactorPreset.phonePortrait;
const _tv = FormFactorPreset.tv;
const _limit = Timeout(Duration(seconds: 60));

const _one = 'Delete this download?';
const _twoStay = "2 downloads couldn't be deleted and stay in the list.";

/// Removals that a kill cut off, finished as the test says.
class _LeftOver extends RemovalsLeftOver {
  _LeftOver(this._finish);

  final Future<int> Function() _finish;

  @override
  Future<int> build() => _finish();
}

/// Downloads with what deletes them, made up.
typedef _Bench = ({
  DownloadsPage page,
  MadeUpFiles files,
  MadeUpRemoval removal,
});

Future<_Bench> _open(
  WidgetTester tester,
  List<DownloadRow> rows, {
  FormFactorPreset preset = _phone,
  Map<String, FileLook> looks = const {},
  Locale? locale,
  List<Override> overrides = const [],
}) async {
  final disk = MadeUpDisk()..looks = {...looks};
  final files = MadeUpFiles(disk);
  final removal = MadeUpRemoval();
  final page = await openDownloads(
    tester,
    rows,
    preset: preset,
    disk: disk,
    locale: locale,
    overrides: [
      savedFilesProvider.overrideWithValue(files),
      savedRemovalProvider.overrideWithValue(removal),
      ...overrides,
    ],
  );
  return (page: page, files: files, removal: removal);
}

extension on DownloadsPage {
  Set<String>? get ticked => container.read(downloadsSelectionProvider)?.ids;

  DownloadsHostState get host => tester.state(find.byType(DownloadsHost));

  Future<void> pick(List<String> ids) async {
    container.read(downloadsSelectionProvider.notifier)
      ..begin()
      ..toggle(ids);
    await tester.pumpAndSettle();
  }

  /// Presses Delete of the row [key]: in its menu, or on a TV beside it.
  Future<void> askFor(String key, {String label = 'Delete'}) async {
    if (preset == _tv) {
      await focusRow(this, key, 'delete');
      await press(tester, 'O');
    } else {
      await tester.tap(findStop(rowStopOf(key, 'more')));
      await tester.pumpAndSettle();
      await tester.tap(find.text(label));
    }
    await tester.pumpAndSettle();
  }

  /// Goes to Settings and back to Library, with [meanwhile] in between.
  Future<void> leaveAndComeBack({Future<void> Function()? meanwhile}) async {
    final tabs = container.read(appNavigatorProvider)
      ..goTab(AppDestination.settings);
    await tester.pumpAndSettle();
    await meanwhile?.call();
    tabs.goTab(AppDestination.library);
    await tester.pumpAndSettle();
  }

  /// Answers the question that is open, once it takes an answer.
  Future<void> answer({required bool yes}) async {
    await tester.pump(const Duration(milliseconds: 600));
    final stop = yes ? 'confirm.ok' : 'confirm.cancel';
    if (preset == _tv) {
      stopNode(stop)!.requestFocus();
      await tester.pump();
      await press(tester, 'O');
    } else {
      // Below the fold when the name is long and the text is large.
      await tester.ensureVisible(findStop(stop));
      await tester.pump();
      await tester.tap(findStop(stop));
    }
    await tester.pumpAndSettle();
  }
}

/// The stops that have focus from now on, one after the other.
List<String> _visits() {
  final visits = <String>[];
  void note() {
    final stop = focusedStopId();
    if (stop != null && visits.lastOrNull != stop) visits.add(stop);
  }

  FocusManager.instance.addListener(note);
  addTearDown(() => FocusManager.instance.removeListener(note));
  return visits;
}

void main() {
  group('the question', () {
    testWidgets(
      'comes before anything goes, and Cancel, Back and a press '
      'beside it delete nothing',
      timeout: _limit,
      (tester) async {
        final (:page, files: _, :removal) = await _open(
          tester,
          films(3),
          looks: {
            'f0': const FileThere(path: '/x', bytes: 7 << 20, changedAtMs: 0),
          },
        );
        for (final leave in <Future<void> Function()>[
          () => page.answer(yes: false),
          tester.binding.handlePopRoute,
          () => tester.tapAt(const Offset(4, 4)),
        ]) {
          await page.askFor('task:f0');
          expect(find.text(_one), findsOneWidget);
          expect(find.textContaining('Film 0'), findsWidgets);
          expect(find.textContaining('That frees 7'), findsOneWidget);
          await leave();
          await tester.pumpAndSettle();
          expect(find.text(_one), findsNothing);
          expect(page.rows, ['task:f0', 'task:f1', 'task:f2']);
        }
        expect(removal.removed, isEmpty);
        expect(removal.removedRowsOnly, isEmpty);
        expect(announced(tester), isEmpty);
        await page.askFor('task:f0');
        await page.answer(yes: true);
        expect(removal.removed, [
          {'f0'},
        ]);
        // A row that goes leaves nothing to read: a screen reader is told.
        expect(announced(tester), ['Deleted']);
        expect(page.rows, ['task:f1', 'task:f2']);
      },
    );

    testWidgets(
      'waits for the look with the button busy, comes once, and not '
      'at all for somebody who has left',
      timeout: _limit,
      (tester) async {
        final (:page, :files, :removal) = await _open(
          tester,
          films(2),
          preset: _tv,
        );
        NfMediaRowAction delete() => tester
            .widget<NfMediaRow>(
              find.descendant(
                of: page.line('task:f0'),
                matching: find.byType(NfMediaRow),
              ),
            )
            .actions
            .firstWhere((action) => action.id == 'delete');
        await focusRow(page, 'task:f0', 'delete');
        for (final leaves in [false, true]) {
          final held = files.held = Completer<void>();
          await press(tester, 'O');
          expect(delete().busy, isTrue);
          expect(find.text(_one), findsNothing);
          expectFocus(rowStopOf('task:f0', 'delete'));
          await press(tester, 'O O');
          if (leaves) {
            page.container
                .read(appNavigatorProvider)
                .goTab(AppDestination.settings);
            await tester.pump(const Duration(seconds: 1));
          }
          held.complete();
          await tester.pump(const Duration(milliseconds: 100));
          await tester.pump(const Duration(seconds: 1));
          expect(find.text(_one), leaves ? findsNothing : findsOneWidget);
          if (!leaves) {
            expectFocus('confirm.cancel');
            await page.answer(yes: false);
            expect(delete().busy, isFalse);
            expectFocus(rowStopOf('task:f0', 'delete'));
          }
        }
        expect(removal.removed, isEmpty);
      },
    );

    testWidgets(
      'waits for the menu that was opened meanwhile, and is not asked '
      'when that led to another page',
      timeout: _limit,
      (tester) async {
        for (final leaves in [false, true]) {
          final (:page, :files, :removal) = await _open(tester, films(3));
          final held = files.held = Completer<void>();
          await tester.tap(findStop(rowStopOf('task:f0', 'more')));
          await tester.pumpAndSettle();
          await tester.tap(find.text('Delete'));
          await tester.pump(const Duration(seconds: 1));
          await tester.tap(findStop(rowStopOf('task:f1', 'more')));
          await tester.pump();
          await tester.pump(const Duration(seconds: 1));
          expect(find.text('View details'), findsOneWidget);
          held.complete();
          await tester.pump(const Duration(milliseconds: 100));
          await tester.pump(const Duration(seconds: 1));
          expect(find.text(_one), findsNothing);
          // It draws nothing while it waits.
          expect(find.text('View details'), findsOneWidget);
          if (leaves) {
            await tester.tap(find.text('View details'));
            await tester.pumpAndSettle();
            expect(page.app.location, '/title');
            expect(find.text(_one), findsNothing);
            await tester.binding.handlePopRoute();
            await tester.pumpAndSettle();
            expect(page.rows, hasLength(3));
            expect(find.text(_one), findsNothing);
          } else {
            await tester.binding.handlePopRoute();
            await tester.pumpAndSettle();
            expect(find.text(_one), findsOneWidget);
            expect(
              find.textContaining('Film 0\u2069 will be deleted'),
              findsOneWidget,
            );
            await page.answer(yes: true);
            expect(removal.removed, [
              {'f0'},
            ]);
          }
          expect(page.container.read(removalLookProvider), isNull);
        }
      },
    );

    testWidgets('is about the last press when two wait for their files', (
      tester,
    ) async {
      final (:page, :files, :removal) = await _open(tester, films(3));
      final held = files.held = Completer<void>();
      for (final key in ['task:f0', 'task:f1']) {
        await tester.tap(findStop(rowStopOf(key, 'more')));
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
        await tester.tap(find.text('Delete'));
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
        expect(page.container.read(removalLookProvider), key);
      }
      held.complete();
      await tester.pumpAndSettle();
      expect(find.text(_one), findsOneWidget);
      expect(
        find.textContaining('Film 1\u2069 will be deleted'),
        findsOneWidget,
      );
      await page.answer(yes: true);
      expect(find.text(_one), findsNothing);
      expect(removal.removed, [
        {'f1'},
      ]);
      expect(page.container.read(removalLookProvider), isNull);
    }, timeout: _limit);

    testWidgets(
      'says which it is about where a dub and a sub are one episode',
      (tester) async {
        DownloadRow of(String task, DubStatus voice) => rowOf(
          task,
          title: 'Glass Harbor',
          episode: episodeOf(1, 5, name: 'Low Tide', dub: voice),
        );
        final (:page, files: _, :removal) = await _open(tester, [
          of('dub', DubStatus.dubbed),
          of('sub', DubStatus.subbed),
        ]);
        await tester.tap(find.text('Glass Harbor'));
        await tester.pumpAndSettle();
        for (final (task, name) in [
          ('dub', 'S1 E5 (Dub): Low Tide'),
          ('sub', 'S1 E5 (Sub): Low Tide'),
        ]) {
          expect(
            find.descendant(
              of: page.line('task:$task'),
              matching: find.text(name),
            ),
            findsOneWidget,
          );
          await tester.tap(findStop(rowStopOf('task:$task', 'more')));
          await tester.pumpAndSettle();
          // The menu says it under the title of the show.
          expect(find.text(name), findsNWidgets(2));
          await tester.tap(find.text('Delete'));
          await tester.pumpAndSettle();
          expect(find.textContaining('Glass Harbor · $name'), findsOneWidget);
          await page.answer(yes: false);
        }
        expect(removal.removed, isEmpty);
      },
      timeout: _limit,
    );

    testWidgets(
      'takes no yes from a key that is held, nor from a second press '
      'right after the first',
      timeout: _limit,
      (tester) async {
        final (:page, files: _, :removal) = await _open(
          tester,
          films(3),
          preset: _tv,
        );
        await focusRow(page, 'task:f0', 'delete');
        await hold(tester, 'O', repeats: 60);
        await tester.pumpAndSettle();
        expect(removal.removed, isEmpty);
        if (tester.any(find.text(_one))) await page.answer(yes: false);

        await focusRow(page, 'task:f0', 'delete');
        await press(tester, 'O', between: Duration.zero);
        await tester.pump(const Duration(milliseconds: 100));
        stopNode('confirm.ok')!.requestFocus();
        await tester.pump();
        await press(tester, 'O O');
        expect(removal.removed, isEmpty);
        expect(find.text(_one), findsOneWidget);
        await page.answer(yes: true);
        expect(removal.removed, hasLength(1));
      },
    );

    testWidgets('is about what it counted: what comes or is ticked while it is '
        'open stays, and what nobody can reach stays and is said to', (
      tester,
    ) async {
      final (:page, files: _, :removal) = await _open(
        tester,
        [...films(4), ...episodes(2)],
        looks: {'f1': const FileOutOfReach(), 'f2': const FileGone()},
      );
      await page.pick(['f0', 'f1', 'f2', 'e1']);
      await tester.tap(findStop('${DownloadsBar.id}.delete'));
      await tester.pumpAndSettle();
      expect(find.text('Delete 3 downloads?'), findsOneWidget);
      page.container.read(downloadsSelectionProvider.notifier).toggle(['f3']);
      await page.put([
        rowOf('new', title: 'New', finished: 5000),
        ...films(4),
        ...episodes(2),
      ]);
      await page.answer(yes: true);
      expect(removal.removed, [
        {'f0', 'f2', 'e1'},
      ]);
      expect(removal.removedRowsOnly, isEmpty);
      expect(
        find.textContaining('1 download stays in the list'),
        findsOneWidget,
      );
      expect(page.rows, containsAll(['task:new', 'task:f1', 'task:f3']));
      expect(page.rows, isNot(contains('task:f0')));
      expect(page.ticked, isNull);
    }, timeout: _limit);

    testWidgets('leaves out what was unticked while the files were looked at', (
      tester,
    ) async {
      final (:page, :files, :removal) = await _open(tester, films(4));
      await page.pick(['f0', 'f1', 'f2']);
      final held = files.held = Completer<void>();
      await tester.tap(findStop('${DownloadsBar.id}.delete'));
      await tester.pump(const Duration(seconds: 1));
      await tester.tap(findStop(rowStopOf('task:f0')));
      await tester.pump(const Duration(milliseconds: 100));
      expect(page.ticked, {'f1', 'f2'});
      held.complete();
      await tester.pumpAndSettle();
      expect(find.text('Delete 2 downloads?'), findsOneWidget);
      await page.answer(yes: true);
      expect(removal.removed, [
        {'f1', 'f2'},
      ]);
    }, timeout: _limit);

    testWidgets('is not asked once the picking has ended, even when it began '
        'again meanwhile', (tester) async {
      for (final again in [false, true]) {
        final (:page, :files, :removal) = await _open(tester, films(4));
        await page.pick(['f0', 'f1', 'f2']);
        final held = files.held = Completer<void>();
        await tester.tap(findStop('${DownloadsBar.id}.delete'));
        await tester.pump(const Duration(seconds: 1));
        await tester.binding.handlePopRoute();
        await tester.pump(const Duration(seconds: 1));
        expect(page.ticked, isNull);
        if (again) {
          page.container.read(downloadsSelectionProvider.notifier)
            ..begin()
            ..toggle(['f3']);
          await tester.pump();
        }
        held.complete();
        await tester.pumpAndSettle();
        expect(findStop('confirm.ok'), findsNothing);
        expect(removal.removed, isEmpty);
        expect(page.ticked, again ? {'f3'} : null);
        await tester.pumpWidget(const SizedBox());
      }
    }, timeout: _limit);

    testWidgets('about a show counts its episodes, opened or not', (
      tester,
    ) async {
      final (:page, files: _, :removal) = await _open(
        tester,
        [...films(1), ...episodes(3)],
        looks: {
          for (final id in ['e1', 'e2', 'e3']) id: there,
        },
      );
      await page.askFor(showCard, label: _l10n.deleteAll);
      expect(find.text('Delete 3 episodes?'), findsOneWidget);
      await page.answer(yes: true);
      expect(removal.removed, [
        {'e1', 'e2', 'e3'},
      ]);
      expect(page.rows, ['task:f0']);
    }, timeout: _limit);

    testWidgets('only offers to take the row away where no file can go', (
      tester,
    ) async {
      final (:page, files: _, :removal) = await _open(
        tester,
        films(2),
        looks: {'f0': const FileGone(), 'f1': const FileOutOfReach()},
      );
      for (final (key, body) in [
        ('f0', "isn't there any more"),
        ('f1', "can't be reached now"),
      ]) {
        await page.askFor('task:$key');
        expect(find.text('Remove from the list?'), findsOneWidget);
        expect(find.textContaining(body), findsWidgets);
        await page.answer(yes: true);
      }
      expect(removal.removed, isEmpty);
      expect(removal.removedRowsOnly, [
        {'f0'},
        {'f1'},
      ]);
    }, timeout: _limit);

    testWidgets(
      'fits with any name, twice as large, in our languages and from '
      'right to left',
      timeout: _limit,
      (tester) async {
        tester.platformDispatcher.textScaleFactorTestValue = 2;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        final names = {
          'none': '',
          'long': 'x' * 300,
          'words': 'A very long name ' * 20,
          'arabic': 'ميناء الزجاج',
          'and': 'Tom &amp; Jerry',
          'emoji': '👨‍👩‍👧‍👦 Family',
        };
        for (final language in ['en', 'hi', 'kn', 'ar']) {
          final (:page, files: _, :removal) = await _open(
            tester,
            [
              for (final MapEntry(:key, :value) in names.entries)
                rowOf(key, title: value, url: 'https://made.test/$key'),
            ],
            looks: {for (final name in names.keys) name: there},
            locale: Locale(language),
          );
          for (final name in names.keys) {
            unawaited(page.host.delete({name}, button: 'task:$name'));
            await tester.pumpAndSettle();
            expect(findStop('confirm.ok'), findsOneWidget);
            expect(tester.takeException(), isNull, reason: '$language $name');
            await page.answer(yes: false);
            expect(findStop('confirm.ok'), findsNothing);
          }
          expect(removal.removed, isEmpty);
          await tester.pumpWidget(const SizedBox());
        }
      },
    );
  });

  group('focus goes', () {
    final many = [...films(2), ...episodes(3)];
    const none = 'library-tabs.downloads';
    for (final (what, rows, key, going, to) in [
      ('from the first row to the next', many, 'task:f0', {'f0'}, 'task:f1'),
      ('from one between to the next', films(3), 'task:f1', {'f1'}, 'task:f2'),
      (
        'from the last to the one before',
        films(3),
        'task:f2',
        {'f2'},
        'task:f1',
      ),
      ('from an episode to the next', many, 'task:e1', {'e1'}, 'task:e2'),
      (
        'from the last episode to the one before',
        many,
        'task:e3',
        {'e3'},
        'task:e2',
      ),
      (
        "from the last of a show's two to the row its card becomes",
        [...films(2), ...episodes(2)],
        'task:e2',
        {'e2'},
        'task:e1',
      ),
      (
        'from the card to the row before',
        many,
        showCard,
        {'e1', 'e2', 'e3'},
        'task:f1',
      ),
      ('from the only row to the tab', films(1), 'task:f0', {'f0'}, null),
    ]) {
      testWidgets('$what, and never to one that is leaving', timeout: _limit, (
        tester,
      ) async {
        final (:page, files: _, :removal) = await _open(
          tester,
          rows,
          preset: _tv,
        );
        if (rows.last.title == 'Show') {
          page.container
              .read(openShowsProvider.notifier)
              .toggle('https://made.test/Show');
          await tester.pumpAndSettle();
        }
        await page.askFor(key);
        await tester.pump(const Duration(milliseconds: 600));
        stopNode('confirm.ok')!.requestFocus();
        await tester.pump();
        final visits = _visits();
        await press(tester, 'O');
        await tester.pumpAndSettle();
        expect(removal.removed, [going]);
        final stop = to == null ? none : rowStopOf(to);
        expectFocus(stop);
        expect(visits, everyElement(anyOf(stop, 'confirm.ok')));
        // The store says so too, and nothing moves again.
        await page.put([
          for (final row in rows)
            if (!going.contains(row.taskId)) row,
        ]);
        expectFocus(stop);
      });
    }

    testWidgets('to the next row, which takes the place of the one that went', (
      tester,
    ) async {
      final (:page, files: _, :removal) = await _open(
        tester,
        films(30),
        preset: _tv,
      );
      for (var i = 0; i < 20; i++) {
        await press(tester, 'D');
      }
      await tester.pumpAndSettle();
      expectFocus(rowStopOf('task:f20'));
      expect(page.scroll.pixels, greaterThan(0));
      final place = page.topOf('task:f20');
      await page.askFor('task:f20');
      await page.answer(yes: true);
      expect(removal.removed, [
        {'f20'},
      ]);
      expectFocus(rowStopOf('task:f21'));
      expect(page.topOf('task:f21'), moreOrLessEquals(place, epsilon: .5));
    }, timeout: _limit);

    testWidgets('to the episode before, from the last one of a show far longer '
        'than the screen', (tester) async {
      final (:page, files: _, :removal) = await _open(tester, [
        ...episodes(60),
        ...films(1),
      ], preset: _tv);
      page.container
          .read(openShowsProvider.notifier)
          .toggle('https://made.test/Show');
      await tester.pumpAndSettle();
      final all = page.container.read(downloadsListProvider).requireValue;
      final last = all.entries.map((entry) => entry.key).toList()
        ..removeWhere((key) => !key.startsWith('task:e'));
      expect(last.last, 'task:e60');
      while (!tester.any(page.line('task:e60'))) {
        await page.scrollTo(page.scroll.pixels + 200);
      }
      await page.askFor('task:e60');
      final place = page.topOf('task:e60');
      await page.answer(yes: true);
      expect(removal.removed, [
        {'e60'},
      ]);
      expectFocus(rowStopOf('task:e59'));
      expect(page.topOf('task:e59'), moreOrLessEquals(place, epsilon: 200));
    }, timeout: _limit);

    testWidgets('and an arrow before the next frame does not lead it astray', (
      tester,
    ) async {
      final (:page, files: _, :removal) = await _open(
        tester,
        films(6),
        preset: _tv,
      );
      await page.askFor('task:f1');
      await tester.pump(const Duration(milliseconds: 600));
      stopNode('confirm.ok')!.requestFocus();
      await tester.pump();
      // OK, and Down at once: there is no row yet for the key to start from.
      for (final (key, physical) in [
        (LogicalKeyboardKey.select, PhysicalKeyboardKey.select),
        (LogicalKeyboardKey.arrowDown, PhysicalKeyboardKey.arrowDown),
      ]) {
        await tester.sendKeyDownEvent(
          key,
          platform: 'android',
          physicalKey: physical,
        );
      }
      await tester.pumpAndSettle();
      expect(removal.removed, [
        {'f1'},
      ]);
      expectFocus(rowStopOf('task:f2'));
      for (final (key, physical) in [
        (LogicalKeyboardKey.arrowDown, PhysicalKeyboardKey.arrowDown),
        (LogicalKeyboardKey.select, PhysicalKeyboardKey.select),
      ]) {
        await tester.sendKeyUpEvent(
          key,
          platform: 'android',
          physicalKey: physical,
        );
      }
      await tester.pumpAndSettle();
      expectFocus(rowStopOf('task:f2'));
    }, timeout: _limit);

    testWidgets(
      'from a row to the next also by the keyboard, whose Delete is in '
      'the menu',
      timeout: _limit,
      (tester) async {
        final (:page, files: _, :removal) = await _open(
          tester,
          films(3),
          preset: FormFactorPreset.desktop,
        );
        Future<void> key(LogicalKeyboardKey key) async {
          await tester.sendKeyEvent(key);
          await tester.pumpAndSettle();
        }

        await focusRow(page, 'task:f1');
        await key(LogicalKeyboardKey.contextMenu);
        await key(LogicalKeyboardKey.delete);
        expect(find.text(_one), findsOneWidget);
        await tester.pump(const Duration(milliseconds: 600));
        stopNode('confirm.ok')!.requestFocus();
        await tester.pump();
        final visits = _visits();
        await key(LogicalKeyboardKey.enter);
        expect(removal.removed, [
          {'f1'},
        ]);
        expectFocus(rowStopOf('task:f2'));
        expect(visits, everyElement(anyOf(rowStopOf('task:f2'), 'confirm.ok')));
      },
    );

    testWidgets(
      "from the bar's Delete to the row after those ticked, and with "
      'all of them gone to the tab',
      timeout: _limit,
      (tester) async {
        for (final (ids, to) in [
          (['f1', 'f2'], rowStopOf('task:f3')),
          (['f0', 'f1', 'f2', 'f3'], none),
        ]) {
          final (:page, files: _, :removal) = await _open(
            tester,
            films(4),
            preset: _tv,
          );
          await page.pick(ids);
          stopNode('${DownloadsBar.id}.delete')!.requestFocus();
          await tester.pumpAndSettle();
          await press(tester, 'O');
          await tester.pumpAndSettle();
          await page.answer(yes: true);
          expect(removal.removed, [ids.toSet()]);
          expectFocus(to);
          await tester.pumpWidget(const SizedBox());
        }
      },
    );
  });

  testWidgets('many that go at the end of the list leave no empty page', (
    tester,
  ) async {
    final (:page, files: _, :removal) = await _open(tester, films(40));
    await page.pick([for (var i = 5; i < 40; i++) 'f$i']);
    await page.scrollTo(page.scroll.maxScrollExtent);
    await tester.tap(findStop('${DownloadsBar.id}.delete'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(milliseconds: 600));
    await tester.tap(findStop('confirm.ok'));
    // Frame by frame, until nothing moves any more.
    var frames = 0;
    do {
      await tester.pump(const Duration(milliseconds: 16));
      expect(
        page.scroll.pixels,
        lessThanOrEqualTo(page.scroll.maxScrollExtent),
      );
      expect(++frames, lessThan(600));
    } while (tester.binding.hasScheduledFrame);
    expect(removal.removed.single, hasLength(35));
    expect(page.rows, contains('task:f4'));
  }, timeout: _limit);

  group('what stays', () {
    testWidgets(
      'is back, and is asked about once more: Keep leaves it, Remove '
      'takes its row only',
      timeout: _limit,
      (tester) async {
        for (final preset in [_phone, _tv]) {
          final (:page, files: _, :removal) = await _open(
            tester,
            films(3),
            preset: preset,
            looks: {
              for (final id in ['f0', 'f1', 'f2']) id: there,
            },
          );
          removal.refuses = {'f1'};
          for (final remove in [false, true]) {
            await page.pick(['f0', 'f1']);
            unawaited(page.host.delete({'f0', 'f1'}, button: RemovalLook.bar));
            await tester.pumpAndSettle();
            await page.answer(yes: true);
            expect(find.textContaining("Couldn't delete"), findsOneWidget);
            expect(find.textContaining('Film 1'), findsWidgets);
            expect(find.text('Keep'), findsOneWidget);
            expect(page.rows, ['task:f1', 'task:f2']);
            expect(removal.removedRowsOnly, isEmpty);
            await page.answer(yes: remove);
            expect(find.textContaining("Couldn't delete"), findsNothing);
            // Where it was as the question came: on the row that had taken the
            // place of the two.
            if (preset == _tv) expectFocus(rowStopOf('task:f2'));
          }
          expect(removal.removedRowsOnly, [
            {'f1'},
          ]);
          expect(page.rows, ['task:f2']);
          await tester.pumpWidget(const SizedBox());
        }
      },
    );

    testWidgets(
      'is said in a toast to somebody who has left',
      timeout: _limit,
      (tester) async {
        final (:page, files: _, :removal) = await _open(tester, films(2));
        removal.refuses = {'f0'};
        final held = removal.held = Completer<void>();
        await page.askFor('task:f0');
        await page.answer(yes: true);
        page.container
            .read(appNavigatorProvider)
            .goTab(AppDestination.settings);
        await tester.pumpAndSettle();
        held.complete();
        // The answer, the frame that says where the person is, and the toast's.
        for (var i = 0; i < 4; i++) {
          await tester.pump(const Duration(milliseconds: 100));
        }
        expect(
          find.text("1 download couldn't be deleted and stays in the list."),
          findsOneWidget,
        );
        expect(find.text('Keep'), findsNothing);
      },
    );

    testWidgets(
      "is everything when the app's own list can't be written, and "
      'when nobody could look',
      timeout: _limit,
      (tester) async {
        final (:page, :files, :removal) = await _open(tester, films(2));
        removal.fails = StateError('the disk is full');
        await page.askFor('task:f0');
        await page.answer(yes: true);
        expect(find.text("Couldn't remove it. Try again."), findsOneWidget);
        expect(page.rows, ['task:f0', 'task:f1']);
        await tester.pump(const Duration(seconds: 10));
        await tester.pumpAndSettle();

        files.fails = StateError('no disk');
        await page.askFor('task:f0');
        expect(find.text(_one), findsNothing);
        expect(find.text("Couldn't remove it. Try again."), findsOneWidget);
        expect(removal.removed, hasLength(1));
      },
    );

    testWidgets('and what is ticked meanwhile, when an earlier removal ends', (
      tester,
    ) async {
      final (:page, files: _, :removal) = await _open(tester, films(4));
      final held = removal.held = Completer<void>();
      await page.pick(['f0']);
      await tester.tap(findStop('${DownloadsBar.id}.delete'));
      await tester.pumpAndSettle();
      await page.answer(yes: true);
      expect(page.ticked, isNull);
      await page.pick(['f2']);
      held.complete();
      await tester.pumpAndSettle();
      expect(page.ticked, {'f2'});
      expect(page.rows, ['task:f1', 'task:f2', 'task:f3']);
    }, timeout: _limit);

    testWidgets('of removals that a kill has cut off is said once', (
      tester,
    ) async {
      var finished = 0;
      final (:page, files: _, removal: _) = await _open(
        tester,
        films(2),
        overrides: [
          removalsLeftOverProvider.overrideWith(
            () => _LeftOver(() async {
              finished++;
              return 2;
            }),
          ),
        ],
      );
      expect(find.text(_twoStay), findsOneWidget);
      await tester.pump(const Duration(seconds: 10));
      await tester.pumpAndSettle();
      await page.put(films(3));
      await page.leaveAndComeBack();
      expect(find.text(_twoStay), findsNothing);
      expect(finished, 1);
    }, timeout: _limit);

    testWidgets(
      'of them is said to somebody who had left meanwhile, as they '
      'come back',
      timeout: _limit,
      (tester) async {
        final known = Completer<int>();
        final (:page, files: _, removal: _) = await _open(
          tester,
          films(2),
          overrides: [
            removalsLeftOverProvider.overrideWith(
              () => _LeftOver(() => known.future),
            ),
          ],
        );
        await page.leaveAndComeBack(
          meanwhile: () async {
            known.complete(2);
            await tester.pumpAndSettle();
            expect(find.text(_twoStay), findsNothing);
          },
        );
        expect(find.text(_twoStay), findsOneWidget);
      },
    );

    testWidgets('of removals that start-up has finished before anybody looked', (
      tester,
    ) async {
      // Known in the page's very first frame, as after a start-up that did it.
      final (:page, files: _, removal: _) = await _open(
        tester,
        films(2),
        overrides: [
          removalsLeftOverProvider.overrideWith(
            () => _LeftOver(() => SynchronousFuture(1)),
          ),
        ],
      );
      expect(tester.takeException(), isNull);
      expect(find.textContaining("couldn't be deleted"), findsOneWidget);
      expect(page.container.read(removalsLeftOverProvider).value, 0);
    }, timeout: _limit);

    testWidgets('of rows that can not go from the list yet is said too', (
      tester,
    ) async {
      final (:page, files: _, :removal) = await _open(
        tester,
        films(2),
        looks: {'f0': const FileGone()},
      );
      removal.keeps = {'f0'};
      await page.askFor('task:f0');
      await page.answer(yes: true);
      expect(removal.removedRowsOnly, hasLength(1));
      expect(
        find.text("That can't be removed yet. Try again in a moment."),
        findsOneWidget,
      );
      expect(page.rows, ['task:f0', 'task:f1']);
    }, timeout: _limit);
  });

  testWidgets(
    'on a real disk: the look, the question and Cancel change no byte '
    'and no time, and a yes deletes that file and no other',
    (tester) async {
      final device = SavedDevice();
      Map<String, Object> disk() => {
        for (final file
            in device.root.listSync(recursive: true).whereType<File>())
          file.path: (
            file.readAsBytesSync().join(','),
            file.lastModifiedSync(),
          ),
      };
      final saved = <String, DownloadFile>{};
      late final List<DownloadRow> rows;
      await tester.runAsync(() async {
        for (final id in ['a', 'b']) {
          saved[id] = device.put('Skystream/Movies/$id/$id.mp4', bytes: 40);
          await device.store.save(
            DownloadRecord(
              taskId: id,
              title: DownloadTitle.fromItem(
                MultimediaItem(
                  title: 'Film $id',
                  url: 'https://made.test/$id',
                  posterUrl: '',
                ),
              ),
              createdAtMs: 0,
              key: (title: 'https://made.test/$id', episode: null),
              phase: DownloadPhase.done,
              file: saved[id],
              finishedAtMs: 0,
            ),
          );
        }
        rows = await device.store.watchList().first;
      });
      final page = await openDownloads(
        tester,
        rows,
        overrides: [
          savedFilesProvider.overrideWithValue(device.files),
          savedRemovalProvider.overrideWithValue(
            SavedRemoval(
              store: device.store,
              folders: device.files.folders,
              v2Tasks: V2Tasks(
                importIsDone: () => true,
                support: () => device.root,
                end: (_) async => true,
              ),
            ),
          ),
        ],
      );

      /// Lets the real disk and database work until [done].
      Future<void> until(bool Function() done) async {
        for (var i = 0; i < 2000 && !done(); i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 10)),
          );
          await tester.pump(const Duration(milliseconds: 10));
        }
        expect(done(), isTrue);
      }

      final before = disk();
      for (final yes in [false, true]) {
        await tester.tap(findStop(rowStopOf('task:a', 'more')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Delete'));
        await tester.pump();
        await until(() => tester.any(find.text(_one)));
        await tester.pumpAndSettle();
        expect(disk(), before);
        await page.answer(yes: yes);
        if (!yes) expect(disk(), before);
      }
      final path = before.keys.singleWhere((path) => path.endsWith('a.mp4'));
      await until(() => !File(path).existsSync());
      expect(disk(), {...before}..remove(path));
      expect(page.rows, ['task:b']);
      await tester.runAsync(() async {
        for (var i = 0; i < 2000; i++) {
          if ((await device.store.watchList().first).length == 1) return;
          await Future<void>.delayed(const Duration(milliseconds: 10));
        }
      });
      final left = await tester.runAsync(() => device.store.watchList().first);
      expect([for (final row in left!) row.taskId], ['b']);
    },
    timeout: _limit,
  );
}
