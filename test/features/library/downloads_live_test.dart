// Plan 5B, task 5B-13 (5B-R17 and 5B-R18, and §4's focus): downloads that run,
// wait, stop and finish while Library shows them.

// Library's tab and its ticks can lie in a scope of their own, over a title. These
// tests read the app's own.
// ignore_for_file: riverpod_lint/provider_dependencies

import 'dart:async' show unawaited;

import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart'
    show NfAlert, NfMediaRow, NfMediaRowProgress;
import 'package:sky_core/sky_core.dart' show DownloadPhase, DownloadProblem;
import 'package:sky_data/sky_data.dart' show DownloadRow;
import 'package:sky_test/sky_test.dart';
import 'package:skystream/common/browse/saved_title_target.dart';
import 'package:skystream/common/browse/title_seeds.dart';
import 'package:skystream/common/downloads/download_manager.dart';
import 'package:skystream/common/downloads/download_ticks.dart';
import 'package:skystream/common/downloads/removal.dart';
import 'package:skystream/common/downloads/saved_files.dart';
import 'package:skystream/common/lifecycle/app_lifecycle_controller.dart';
import 'package:skystream/features/library/presentation/download_row.dart';
import 'package:skystream/features/library/presentation/downloads_bar.dart';
import 'package:skystream/features/library/presentation/library_screen.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

import '../../support/drawn_order.dart';
import '../../support/fake_download_manager.dart';
import 'support/downloads.dart';
import 'support/downloads_page.dart';

const _phone = FormFactorPreset.phonePortrait;
const _tv = FormFactorPreset.tv;
const _desktop = FormFactorPreset.desktop;
const _limit = Timeout(Duration(seconds: 60));

/// What opens the title of a row that is given it.
const _provider = 'dev.example.made';

/// Longer than a button that means something else takes no press.
const _settled = Duration(milliseconds: 600);

DownloadRow _row(
  String task,
  DownloadPhase phase, {
  DownloadProblem? problem,
  int? received = 300000000,
  int? total = 1000000000,
  int created = 0,
  String? provider,
}) => rowOf(
  task,
  title: 'Film $task',
  phase: phase,
  problem: problem,
  received: received,
  total: total,
  created: created,
  provider: provider,
);

/// A page over a manager that notes its orders.
typedef _Bench = ({
  DownloadsPage page,
  FakeDownloadManager manager,
  MadeUpRemoval removal,
});

Future<_Bench> _open(
  WidgetTester tester,
  List<DownloadRow> rows, {
  FormFactorPreset preset = _phone,
  MadeUpDisk? disk,
  Locale? locale,
  List<Override> overrides = const [],
}) async {
  final removal = MadeUpRemoval();
  final manager = FakeDownloadManager(removal: () => removal);
  final files = disk ?? MadeUpDisk();
  final page = await openDownloads(
    tester,
    rows,
    preset: preset,
    disk: files,
    locale: locale,
    overrides: [
      savedFilesProvider.overrideWithValue(MadeUpFiles(files)),
      savedRemovalProvider.overrideWithValue(removal),
      downloadManagerProvider.overrideWithValue(manager),
      ...overrides,
    ],
  );
  return (page: page, manager: manager, removal: removal);
}

extension on DownloadsPage {
  DownloadTicks get ticks => container.read(downloadTicksProvider);

  Future<void> tick(String task, DownloadTick tick) async {
    ticks.put(task, tick);
    await tester.pump();
  }

  NfMediaRow rowAt(String key) => tester.widget(
    find.descendant(of: line(key), matching: find.byType(NfMediaRow)),
  );

  /// What the first button of the row [key] is called, or null without one.
  String? buttonOf(String key) =>
      rowAt(key).actions
          .where((action) => action.id == 'go')
          .map((action) => action.label)
          .firstOrNull;

  String captionOf(String key) => tester
      .widget<NfMediaRowProgress>(
        find.descendant(
          of: line(key),
          matching: find.byType(NfMediaRowProgress),
        ),
      )
      .caption;

  Future<void> tapStop(String stop) async {
    await tester.tap(findStop(stop));
    await tester.pumpAndSettle();
  }

  Future<void> tapText(String text) async {
    await tester.tap(find.text(text).last);
    await tester.pumpAndSettle();
  }

  /// What the page of [title] is about to show, taken before it is built and
  /// takes it itself.
  Future<TitleSeed?> seedOf(String title) async {
    final target = savedTitleTarget(
      SavedTitle.ofDownload(rowOf('a', title: title, provider: _provider)),
    )!;
    for (var i = 0; i < 20; i++) {
      await tester.idle();
      final seed = container.read(titleSeedsProvider).take(target);
      if (seed != null) return seed;
      await tester.pump(const Duration(milliseconds: 16));
    }
    return null;
  }

  Future<void> settled() async {
    await tester.pump(_settled);
    await tester.pumpAndSettle();
  }
}

void main() {
  group('a tick', () {
    testWidgets(
      'says in Arabic, from the right, what has arrived, all of it, and how '
      'fast it comes',
      timeout: _limit,
      (tester) async {
        final (:page, manager: _, removal: _) = await _open(
          tester,
          [_row('a', DownloadPhase.running)],
          preset: _desktop,
          locale: const Locale('ar'),
        );
        await page.tick(
          'a',
          const DownloadTick(
            bytes: 800000000,
            total: 6400000000,
            speed: 3200000,
            timeLeft: Duration(minutes: 4),
          ),
        );
        final l10n = lookupAppLocalizations(const Locale('ar'));
        final parts = [
          l10n.librarySizeMb('800'),
          l10n.librarySizeGb('6.4'),
          l10n.librarySpeedMb('3.2'),
        ];
        final caption = find.text(page.captionOf('task:a'));
        expect(
          fromTheRight(
            tester.renderObject<RenderParagraph>(
              find.descendant(of: caption, matching: find.byType(RichText)),
            ),
            parts,
          ),
          parts,
        );
      },
    );

    testWidgets(
      'builds the bar of its own download alone, and none when no '
      'number changed',
      timeout: _limit,
      (tester) async {
        final (:page, manager: _, removal: _) = await _open(tester, [
          for (final (index, task) in ['a', 'b', 'c'].indexed)
            _row(task, DownloadPhase.running, created: index),
          ...films(3),
        ]);
        final built = <String>[];
        debugOnRebuildDirtyWidget = (element, _) {
          final widget = element.widget;
          if (widget is NfMediaRowProgress) {
            built.add(
              element.findAncestorWidgetOfExactType<DownloadLine>()!.entryKey,
            );
          }
          if (widget is DownloadLine) built.add('line ${widget.entryKey}');
          if (widget is LibraryScreen) built.add('page');
          if (widget is DownloadsBar) built.add('toolbar');
        };
        addTearDown(() => debugOnRebuildDirtyWidget = null);

        const tick = DownloadTick(
          bytes: 500000000,
          total: 1000000000,
          speed: 2400000,
          timeLeft: Duration(minutes: 3, seconds: 20),
        );
        await page.tick('b', tick);
        expect(built, ['task:b']);
        expect(page.captionOf('task:b'), '500 MB / 1.0 GB · 2.4 MB/s');
        expect(find.text('50%'), findsOneWidget);

        built.clear();
        await page.tick(
          'b',
          const DownloadTick(
            bytes: 500000000,
            total: 1000000000,
            speed: 2400000,
            timeLeft: Duration(minutes: 3, seconds: 20),
          ),
        );
        expect(built, isEmpty);
        await page.tick('gone', tick);
        expect(built, isEmpty);
        debugOnRebuildDirtyWidget = null;

        await page.tick(
          'b',
          const DownloadTick(
            bytes: 500000000,
            total: 1000000000,
            isTotalGuess: true,
            speed: 2400000,
          ),
        );
        expect(page.captionOf('task:b'), '500 MB / about 1.0 GB · 2.4 MB/s');
        expect(find.text('50%'), findsOneWidget);
      },
    );

    testWidgets('is asked for while Downloads show, and no longer', (
      tester,
    ) async {
      final (:page, manager: _, removal: _) = await _open(tester, [
        _row('a', DownloadPhase.running),
      ], preset: _desktop);
      expect(page.ticks.isWanted, isTrue);
      await page.tick(
        'a',
        const DownloadTick(
          bytes: 1,
          total: 1000000000,
          speed: 10,
          timeLeft: Duration(hours: 1, minutes: 12),
        ),
      );
      expect(page.captionOf('task:a'), endsWith(' · 1 h 12 min left'));
      await page.put([rowOf('a', title: 'Film a')]);
      expect(page.ticks.isWanted, isFalse);
    });

    testWidgets('is not asked for while a page lies over Downloads, and is '
        'right when they show again', (tester) async {
      final (:page, manager: _, removal: _) = await _open(tester, [
        _row('a', DownloadPhase.running),
      ]);
      expect(page.ticks.isWanted, isTrue);
      final navigator = Navigator.of(
        tester.element(find.byType(LibraryScreen)),
        rootNavigator: true,
      );
      unawaited(
        navigator.push(
          PageRouteBuilder<void>(pageBuilder: (_, _, _) => const SizedBox()),
        ),
      );
      await tester.pumpAndSettle();
      expect(page.ticks.isWanted, isFalse);
      page.ticks.put(
        'a',
        const DownloadTick(bytes: 700000000, total: 1000000000),
      );
      navigator.pop();
      await tester.pumpAndSettle();
      expect(page.ticks.isWanted, isTrue);
      expect(page.captionOf('task:a'), startsWith('700 MB'));
    });

    testWidgets('without a size says what has arrived, and one that nobody '
        'counts says nothing', (tester) async {
      final (:page, manager: _, removal: _) = await _open(tester, [
        _row('a', DownloadPhase.running, received: null, total: null),
      ]);
      expect(page.captionOf('task:a'), '');
      expect(find.textContaining('%'), findsNothing);
      await page.tick('a', const DownloadTick(bytes: 7000000, speed: 900000));
      expect(page.captionOf('task:a'), '7 MB · 900 KB/s');
      expect(find.textContaining('%'), findsNothing);
      expect(find.text('Downloading'), findsOneWidget);
    });
  });

  group('a row', () {
    for (final preset in [
      _phone,
      FormFactorPreset.tabletPortrait,
      _desktop,
      _tv,
    ]) {
      testWidgets('of every phase fits, and has its button: ${preset.name}', (
        tester,
      ) async {
        const shown = [
          (DownloadPhase.queued, null, 'Queued', 'Pause'),
          (DownloadPhase.starting, null, 'Starting', 'Pause'),
          (DownloadPhase.running, null, 'Downloading', 'Pause'),
          (
            DownloadPhase.waiting,
            DownloadProblem.noNetwork,
            'No connection',
            'Pause',
          ),
          (
            DownloadPhase.waiting,
            DownloadProblem.siteBusy,
            'The site is busy',
            'Pause',
          ),
          (
            DownloadPhase.waiting,
            DownloadProblem.linkExpired,
            'Finding a new link',
            'Pause',
          ),
          (DownloadPhase.waiting, null, 'Waiting', 'Pause'),
          (DownloadPhase.paused, null, 'Paused', 'Resume'),
          (DownloadPhase.failed, DownloadProblem.noSpace, 'Failed', 'Retry'),
          (
            DownloadPhase.failed,
            DownloadProblem.linkExpired,
            'Failed',
            'Retry',
          ),
          (DownloadPhase.failed, DownloadProblem.noLink, 'Failed', 'Retry'),
          (
            DownloadPhase.failed,
            DownloadProblem.unsupported,
            'Failed',
            'Download again',
          ),
        ];
        final (:page, manager: _, removal: _) = await _open(tester, [
          for (final (index, (phase, problem, _, _)) in shown.indexed)
            _row(
              '$index',
              phase,
              problem: problem,
              created: index,
              provider: _provider,
            ),
        ], preset: preset);
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        for (final scale in [1.0, 2.0]) {
          tester.platformDispatcher.textScaleFactorTestValue = scale;
          tester.view.physicalSize = Size(
            tester.view.physicalSize.width,
            14000,
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          for (final (index, (_, _, status, button)) in shown.indexed) {
            final key = 'task:$index';
            expect(page.rowAt(key).status!.text, status);
            expect(page.buttonOf(key), button, reason: '$status at $scale');
          }
        }
      });
    }

    testWidgets('is as high while it waits as while it runs', (tester) async {
      final (:page, manager: _, removal: _) = await _open(tester, [
        _row('a', DownloadPhase.running),
        _row('b', DownloadPhase.running, created: 1),
      ]);
      double heightOfA() => page.topOf('task:b') - page.topOf('task:a');
      final running = heightOfA();
      await page.put([
        _row('a', DownloadPhase.waiting, problem: DownloadProblem.noNetwork),
        _row('b', DownloadPhase.running, created: 1),
      ]);
      expect(heightOfA(), running);
    });

    testWidgets('gives its order once for a double press, and the other one '
        'after a moment', (tester) async {
      final (:page, :manager, removal: _) = await _open(tester, [
        _row('a', DownloadPhase.running),
        _row('b', DownloadPhase.failed, problem: DownloadProblem.noNetwork),
      ]);
      final go = findStop(rowStopOf('task:a', 'go'));
      await tester.tap(go);
      await page.put([
        _row('a', DownloadPhase.paused),
        _row('b', DownloadPhase.failed, problem: DownloadProblem.noNetwork),
      ]);
      expect(page.buttonOf('task:a'), 'Resume');
      await tester.tap(go);
      expect(manager.asked, ['pause a']);
      // Another row waits for nobody.
      await tester.tap(findStop(rowStopOf('task:b', 'go')));
      expect(manager.asked, ['pause a', 'retry b']);
      // And its press doesn't open the first one's button again.
      await tester.tap(go);
      expect(manager.asked, ['pause a', 'retry b']);
      await page.settled();
      await tester.tap(go);
      expect(manager.asked.last, 'resume a');
      await page.settled();
    });

    testWidgets(
      'that has changed by itself takes no press for a moment: it was '
      'meant for what the button said before',
      (tester) async {
        final (:page, :manager, removal: _) = await _open(tester, [
          _row('a', DownloadPhase.running),
          _row('b', DownloadPhase.running),
        ]);
        final (a, b) = (
          findStop(rowStopOf('task:a', 'go')),
          findStop(rowStopOf('task:b', 'go')),
        );
        await page.put([
          _row('a', DownloadPhase.failed, problem: DownloadProblem.siteBusy),
          // Its button still says Pause.
          _row('b', DownloadPhase.waiting, problem: DownloadProblem.noNetwork),
        ]);
        await tester.tap(a);
        await tester.tap(b);
        expect(manager.asked, ['pause b']);
        await page.settled();
        await tester.tap(a);
        expect(manager.asked.last, 'retry a');
        await page.settled();
      },
    );
  });

  testWidgets('one that does not go on is said, on the row and for all', (
    tester,
  ) async {
    final (:page, :manager, removal: _) = await _open(tester, [
      _row('a', DownloadPhase.paused),
      _row('b', DownloadPhase.paused, created: 1),
    ]);
    manager.goesOn = false;
    await page.tapStop(rowStopOf('task:a', 'go'));
    expect(
      find.text("Couldn't start the download. Try again."),
      findsOneWidget,
    );
    await tester.pump(const Duration(seconds: 10));
    await tester.pumpAndSettle();
    await page.tapStop(DownloadsBar.queueStop);
    expect(find.text("Couldn't start 2 downloads. Try again."), findsOneWidget);
  }, timeout: _limit);

  group('the button over the list', () {
    testWidgets(
      'pauses all that goes on, then goes on with what can, and has '
      'focus all the while',
      timeout: _limit,
      (tester) async {
        List<DownloadRow> rows(DownloadPhase phase) => [
          _row('a', phase),
          _row('b', DownloadPhase.paused, created: 1),
          _row(
            'c',
            DownloadPhase.failed,
            problem: DownloadProblem.linkExpired,
            created: 2,
          ),
          ...films(1),
        ];
        final (:page, :manager, removal: _) = await _open(
          tester,
          rows(DownloadPhase.waiting),
          preset: _tv,
        );
        await press(tester, 'U');
        expectFocus(DownloadsBar.queueStop);
        expect(find.text('Pause all'), findsOneWidget);
        await page.settled();
        await press(tester, 'O O');
        expect(manager.asked.toSet(), {'pause all'});

        await page.put(rows(DownloadPhase.paused));
        expectFocus(DownloadsBar.queueStop);
        expect(find.text('Resume all'), findsOneWidget);
        // The third quick press was for the button as it was.
        await press(tester, 'O');
        expect(manager.asked.toSet(), {'pause all'});
        await page.settled();
        await press(tester, 'O');
        expect(manager.asked.last, 'resume all');
      },
    );

    testWidgets('goes when nothing is left for it, and focus goes to Select', (
      tester,
    ) async {
      final (:page, manager: _, removal: _) = await _open(tester, [
        _row('a', DownloadPhase.running),
      ], preset: _tv);
      await press(tester, 'U');
      expectFocus(DownloadsBar.queueStop);
      await page.put([rowOf('a', title: 'Film a')]);
      expect(findStop(DownloadsBar.queueStop), findsNothing);
      expectFocus(DownloadsBar.selectStop);
      await page.put([
        _row('b', DownloadPhase.failed, problem: DownloadProblem.linkExpired),
        rowOf('a', title: 'Film a'),
      ]);
      expect(findStop(DownloadsBar.queueStop), findsNothing);
    });
  });

  group('a download that is done', () {
    List<DownloadRow> three({String? done}) => [
      for (final (index, task) in ['a', 'b', 'c'].indexed)
        if (task == done)
          rowOf(task, title: 'Film $task', finished: 5000)
        else
          _row(task, DownloadPhase.running, created: index),
      ...films(12),
    ];

    for (final action in [null, 'go', 'delete']) {
      testWidgets('leaves focus on the row that takes its place: '
          '${action ?? 'the row'}', (tester) async {
        final (:page, manager: _, removal: _) = await _open(
          tester,
          three(),
          preset: _tv,
        );
        await focusRow(page, 'task:b', action);
        final top = page.topOf('task:b');
        await page.put(three(done: 'b'));
        expectFocus(rowStopOf('task:c'));
        expect(page.topOf('task:c'), moreOrLessEquals(top, epsilon: 1));
      });
    }

    testWidgets('has focus still when it was the last one', (tester) async {
      final (:page, manager: _, removal: _) = await _open(
        tester,
        three(),
        preset: _tv,
      );
      await focusRow(page, 'task:c', 'go');
      await page.put(three(done: 'c'));
      expectFocus(rowStopOf('task:c', 'go'));
      expect(page.buttonOf('task:c'), 'Play');
    });

    testWidgets('takes no focus from another row', (tester) async {
      final (:page, manager: _, removal: _) = await _open(
        tester,
        three(),
        preset: _tv,
      );
      await focusRow(page, 'task:c', 'go');
      final top = page.topOf('task:c');
      await page.put(three(done: 'a'));
      expectFocus(rowStopOf('task:c', 'go'));
      // Only what the top of the page can't give moves.
      expect(page.topOf('task:c'), lessThanOrEqualTo(top + 1));
    });

    testWidgets('in an open card stays, with focus on its Play', (
      tester,
    ) async {
      List<DownloadRow> show({required bool isDone}) => [
        for (var i = 1; i <= 3; i++)
          rowOf(
            'e$i',
            title: 'Show',
            episode: episodeOf(1, i, name: 'Part $i'),
            phase: i == 2 && isDone
                ? DownloadPhase.done
                : DownloadPhase.running,
            created: i,
          ),
      ];
      final (:page, manager: _, removal: _) = await _open(
        tester,
        show(isDone: false),
        preset: _tv,
      );
      await press(tester, 'O');
      await tester.pumpAndSettle();
      await focusRow(page, 'task:e2', 'go');
      expect(page.buttonOf('task:e2'), 'Pause');
      final rows = page.rows;
      await page.put(show(isDone: true));
      expect(page.rows, rows);
      expect(page.buttonOf('task:e2'), 'Play');
      expectFocus(rowStopOf('task:e2', 'go'));
    });
  });

  group('Download again', () {
    testWidgets('opens the title of a film, and at the episode of a show', (
      tester,
    ) async {
      final disk = MadeUpDisk()
        ..looks = const {'f': FileGone(), 'e': FileGone(), 'x': FileGone()};
      final (:page, manager: _, removal: _) = await _open(tester, [
        rowOf('f', title: 'Film', provider: _provider, finished: 3),
        rowOf(
          'e',
          title: 'Show',
          provider: _provider,
          episode: episodeOf(2, 5, name: 'The Ash Road'),
          finished: 2,
        ),
        rowOf('x', title: 'Known by name', url: 'Known by name', finished: 1),
      ], disk: disk);
      expect(page.buttonOf('task:f'), 'Download again');
      // What opens nothing keeps its Play, which looks again.
      expect(page.buttonOf('task:x'), 'Play');

      for (final (task, title, episode) in [
        ('f', 'Film', null),
        ('e', 'Show', (season: 2, episode: 5)),
      ]) {
        await tester.tap(findStop(rowStopOf('task:$task', 'go')));
        final seed = await page.seedOf(title);
        expect(seed?.item.title, title);
        expect(seed?.episode, episode);
        await tester.pumpAndSettle();
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(findStop(rowStopOf('task:$task', 'go')), findsOneWidget);
      }
    });
  });

  group('the progress of a download', () {
    testWidgets(
      'opens by a press on its row, follows it, and gives its '
      'orders',
      timeout: _limit,
      (tester) async {
        final (:page, :manager, removal: _) = await _open(tester, [
          _row('a', DownloadPhase.running),
        ], preset: _tv);
        await press(tester, 'O');
        await page.settled();
        expect(find.byType(NfAlert), findsOneWidget);
        expect(find.text('Film a'), findsNWidgets(2));
        await page.tick(
          'a',
          const DownloadTick(
            bytes: 900000000,
            total: 1000000000,
            speed: 5000000,
          ),
        );
        expect(find.text('5.0 MB/s'), findsOneWidget);
        await page.tapText('Pause');
        expect(manager.asked, ['pause a']);
        await page.put([_row('a', DownloadPhase.paused)]);
        await page.settled();
        await page.tapText('Resume');
        expect(manager.asked.last, 'resume a');
        await page.put([
          _row('a', DownloadPhase.failed, problem: DownloadProblem.noNetwork),
        ]);
        await page.settled();
        await page.tapText('Retry');
        expect(manager.asked.last, 'retry a');

        await page.put([rowOf('a', title: 'Film a')]);
        await page.settled();
        expect(find.byType(NfAlert), findsNothing);
        expectFocus(rowStopOf('task:a'));
      },
    );

    testWidgets('cancels it, and focus goes to the next row', (tester) async {
      final (:page, manager: _, :removal) = await _open(tester, [
        _row('a', DownloadPhase.running),
        _row('b', DownloadPhase.running, created: 1),
      ], preset: _tv);
      await press(tester, 'O');
      await page.settled();
      expectFocus('alert.close');
      // With the tests' wide letters the buttons are below each other.
      await press(tester, 'U U');
      expectFocus('alert.drop');
      await press(tester, 'O');
      expect(find.text('300 MB of it will be deleted.'), findsOneWidget);
      await page.settled();
      expectFocus('alert.keep');
      await press(tester, 'R');
      expectFocus('alert.confirm');
      await press(tester, 'O');
      await page.settled();
      expect(removal.removed, [
        {'a'},
      ]);
      expect(page.rows, ['task:b']);
      expectFocus(rowStopOf('task:b'));
    });

    testWidgets("of one that can't be saved offers to download it again", (
      tester,
    ) async {
      final (:page, manager: _, removal: _) = await _open(tester, [
        _row(
          'a',
          DownloadPhase.failed,
          problem: DownloadProblem.unsupported,
          provider: _provider,
        ),
      ]);
      await page.tapStop(rowStopOf('task:a'));
      await page.settled();
      expect(find.text('Retry'), findsNothing);
      await tester.tap(find.text('Download again').last);
      final seed = await page.seedOf('Film a');
      expect(seed?.item.title, 'Film a');
      await tester.pumpAndSettle();
    });

    testWidgets('of one that cannot get at its folder leads to where another '
        'can be chosen', (tester) async {
      final (:page, manager: _, removal: _) = await _open(tester, [
        _row('a', DownloadPhase.failed, problem: DownloadProblem.noPermission),
      ]);
      await page.tapStop(rowStopOf('task:a'));
      await page.settled();
      expect(find.text('Retry'), findsOneWidget);
      await tester.tap(find.text('Open settings'));
      await tester.pumpAndSettle();
      expect(page.app.location, startsWith('/settings/network'));
    });

    testWidgets('of one that needs a sign-in at debrid leads there', (
      tester,
    ) async {
      final (:page, manager: _, removal: _) = await _open(tester, [
        _row('a', DownloadPhase.failed, problem: DownloadProblem.debridSignIn),
      ]);
      await page.tapStop(rowStopOf('task:a'));
      await page.settled();
      expect(find.text('Sign in to your debrid service'), findsWidgets);
      expect(find.text('Download again'), findsNothing);
      await tester.tap(find.text('Open settings'));
      await tester.pumpAndSettle();
      expect(page.app.location, startsWith('/settings'));
    });
  });

  group('Cancel download', () {
    Future<void> ask(DownloadsPage page) async {
      await page.tapStop(rowStopOf('task:a', 'more'));
      await page.tapText('Cancel download');
    }

    testWidgets('asks when something has arrived, and a no keeps it', (
      tester,
    ) async {
      final (:page, manager: _, :removal) = await _open(tester, [
        _row('a', DownloadPhase.paused),
      ]);
      await ask(page);
      expect(find.text('Cancel this download?'), findsOneWidget);
      await page.settled();
      await page.tapText('Keep');
      expect(removal.removed, isEmpty);
      expect(page.rows, ['task:a']);
      await ask(page);
      await page.settled();
      await page.tapText('Cancel download');
      expect(removal.removed, [
        {'a'},
      ]);
      expect(page.rows, isEmpty);
    });

    testWidgets('asks nothing when nothing has', (tester) async {
      final (:page, manager: _, :removal) = await _open(tester, [
        _row('a', DownloadPhase.queued, received: null),
        ...films(1),
      ]);
      await ask(page);
      expect(find.text('Cancel this download?'), findsNothing);
      expect(removal.removed, [
        {'a'},
      ]);
      expect(page.rows, ['task:f0']);
    });

    testWidgets('leaves one alone that is done by the time of the answer', (
      tester,
    ) async {
      final (:page, manager: _, :removal) = await _open(tester, [
        _row('a', DownloadPhase.running),
      ]);
      await ask(page);
      await page.put([rowOf('a', title: 'Film a')]);
      await page.settled();
      await page.tapText('Cancel download');
      expect(removal.removed, isEmpty);
      expect(page.rows, ['task:a']);
    });

    testWidgets('is what the button on a TV is called', (tester) async {
      final (:page, manager: _, removal: _) = await _open(tester, [
        _row('a', DownloadPhase.running),
        _row(
          'b',
          DownloadPhase.failed,
          problem: DownloadProblem.other,
          created: 1,
        ),
      ], preset: _tv);
      String labelOf(String key) => page.rowAt(key).actions.last.label;
      expect(labelOf('task:a'), 'Cancel download');
      expect(labelOf('task:b'), 'Delete');
      await focusRow(page, 'task:a');
      await tester.sendKeyEvent(LogicalKeyboardKey.contextMenu);
      await tester.pumpAndSettle();
      expect(find.text('Cancel download'), findsOneWidget);
    });
  });

  testWidgets('the downloads are looked after when Library shows them, and '
      'again when the app comes back', (tester) async {
    final (:page, :manager, removal: _) = await _open(tester, [
      _row('a', DownloadPhase.queued),
    ]);
    expect(manager.attended, 1);
    final lifecycle = page.container.read(appLifecycleControllerProvider);
    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
      await tester.pump();
    }
    expect(lifecycle.foreground.value, isTrue);
    expect(manager.attended, 2);
  });
}
