// What a download says stands whole in every language (the program lead's order
// of 27 December): each row has the lines its words need, and no more.

// Library's tab and its ticks can lie in a scope of their own, over a title. These
// tests read the app's own.
// ignore_for_file: riverpod_lint/provider_dependencies

import 'dart:math' as math;

import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart'
    show
        FormFactor,
        NfContext,
        NfMediaRow,
        NfMediaRowAction,
        NfMediaRowProgress,
        NfToolbar;
import 'package:sky_core/sky_core.dart'
    show DownloadPhase, DownloadProblem, LibraryTab;
import 'package:sky_data/sky_data.dart' show DownloadRow;
import 'package:sky_test/sky_test.dart';
import 'package:skystream/common/l10n/one_kind_of_figures.dart'
    show useOneKindOfFigures;
import 'package:skystream/features/library/application/downloads_list.dart';
import 'package:skystream/features/library/application/downloads_selection.dart';
import 'package:skystream/features/library/presentation/download_lines.dart';
import 'package:skystream/features/library/presentation/download_row.dart'
    show DownloadLine;
import 'package:skystream/features/library/presentation/download_words.dart'
    show DownloadWords;
import 'package:skystream/features/library/presentation/library_frame.dart'
    show libraryTabStop;
import 'package:skystream/l10n/generated/app_localizations.dart';

import '../../support/app_golden.dart' show loadAppTestFonts;
import '../../support/readable.dart';
import 'support/downloads.dart';
import 'support/downloads_page.dart';

const _phone = FormFactorPreset.phonePortrait;

/// Opens [rows] on the smallest phone, all of them in view.
Future<DownloadsPage> _open(
  WidgetTester tester,
  List<DownloadRow> rows, {
  ValueNotifier<Locale>? language,
}) async {
  await tester.runAsync(loadAppTestFonts);
  final page = await openDownloads(
    tester,
    rows,
    disk: diskOfEveryState(),
    language: language,
  );
  await _wide(tester, 360);
  if (tester.any(page.line(showCard))) {
    await tester.tap(
      find.descendant(of: page.line(showCard), matching: find.text('Show')),
    );
    await tester.pumpAndSettle();
  }
  return page;
}

Future<void> _wide(WidgetTester tester, double width) async {
  tester.view.physicalSize = Size(width, 12000) * tester.view.devicePixelRatio;
  await tester.pumpAndSettle();
}

/// What the rows and the heads say that is cut, beside the names of titles, and
/// each row that isn't as high as what it holds.
List<String> _wrong(WidgetTester tester) {
  final wrong = <String>[
    if (tester.takeException() case final it?) 'thrown: $it',
    for (final it in cutTexts(
      tester,
      // The figures under the bar give way to the percent, and the name of the
      // list to the buttons beside it.
      mayCut: (above, _) => above is NfMediaRowProgress || above is NfToolbar,
    ))
      'cut: $it',
  ];
  for (final element in find.byType(DownloadLine).evaluate()) {
    final line = element.widget as DownloadLine;
    final found = find.descendant(
      of: find.byKey(line.key!),
      matching: find.byType(NfMediaRow),
    );
    if (!tester.any(found)) continue;
    final row = tester.widget<NfMediaRow>(found);
    final needs = NfMediaRow.extentOf(
      tokens: element.nf,
      scaler: MediaQuery.textScalerOf(element),
      window: FormFactor.of(element).window,
      compact: row.art == null,
      subtitle: row.subtitle != null,
      statusLines: row.status!.lines,
      note: row.note != null,
      progress: row.progress != null,
      actions: true,
    );
    final has = tester.getSize(find.byKey(line.key!)).height;
    if (has != needs && has != needs + element.nf.spacing.s8) {
      wrong.add('${line.entryKey} is $has high and needs $needs');
    }
  }
  return wrong;
}

/// How many lines the status of [key] is drawn on, and how many it has.
(int, int) _linesOf(DownloadsPage page, String key) {
  final row = page.tester.widget<NfMediaRow>(
    find.descendant(of: page.line(key), matching: find.byType(NfMediaRow)),
  );
  final drawn = page.tester.renderObject<RenderParagraph>(
    find
        .descendant(
          of: page.line(key),
          matching: find.textContaining(row.status!.text, findRichText: true),
        )
        .last,
  );
  final one = drawn.getFullHeightForCaret(const TextPosition(offset: 0));
  return ((drawn.size.height / one).round(), row.status!.lines);
}

void main() {
  for (final episodes in [false, true]) {
    final what = episodes ? "a show's episodes" : 'films';
    testWidgets(
      'on the smallest phone everything that $what say stands whole, in every '
      'language',
      (tester) async {
        final language = ValueNotifier(const Locale('en'));
        final page = await _open(
          tester,
          everyState(episodes: episodes),
          language: language,
        );
        final selection = page.container.read(
          downloadsSelectionProvider.notifier,
        );
        final wrong = <String>[];
        for (final locale in AppLocalizations.supportedLocales) {
          language.value = locale;
          await tester.pumpAndSettle();
          wrong.addAll(_wrong(tester).map((it) => '$locale: $it'));
          final heights = {
            for (var i = 0; i < onTheirWay.length; i++)
              tester.getSize(page.line('task:way$i')).height,
          };
          expect(heights, hasLength(1), reason: '$locale: a row grows');
          // And no more than they need, for words without a number: with the
          // buttons in the row or with the check that takes their place.
          Map<String, (int, int)> linesNow() => {
            for (final problem in DownloadProblem.values)
              problem.name: _linesOf(page, 'task:${problem.name}'),
          };
          final before = linesNow();
          selection.begin();
          await tester.pumpAndSettle();
          wrong.addAll(_wrong(tester).map((it) => '$locale, picking: $it'));
          for (final MapEntry(key: name, value: (drawn, given))
              in linesNow().entries) {
            expect(before[name]!.$2, given, reason: '$locale: $name moves');
            final needs = math.max(drawn, before[name]!.$1);
            expect(
              given,
              // Its button is there only where its title's page opens, as none of
              // these does, and the count is the same with it and without.
              name == DownloadProblem.unsupported.name
                  ? anyOf(needs, needs + 1)
                  : needs,
              reason: '$locale: $name',
            );
          }
          selection.end();
        }
        expect(wrong, isEmpty);
      },
    );

    testWidgets('$what say all at every width and text size, in short and in '
        'long words', (tester) async {
      final language = ValueNotifier(const Locale('en'));
      await _open(tester, everyState(episodes: episodes), language: language);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(boldText: true);
      await _wide(tester, 360);
      expect(_wrong(tester), isEmpty, reason: 'in bold');
      tester.platformDispatcher.clearAccessibilityFeaturesTestValue();
      final wrong = <String>[];
      // The last four have the longest reasons there are.
      for (final tag in ['en', 'de', 'nl', 'ar', 'el', 'kn', 'ml', 'ru']) {
        language.value = Locale(tag);
        final isLong = const {'el', 'kn', 'ml', 'ru'}.contains(tag);
        for (final scale in [1.0, 1.3, 1.5, 2.0]) {
          tester.platformDispatcher.textScaleFactorTestValue = scale;
          for (final width in [
            320.0,
            360.0,
            if (!isLong) ...[411.0, 599.0, 600.0, 840.0],
          ]) {
            await _wide(tester, width);
            wrong.addAll(
              _wrong(tester).map((it) => '$tag at $scale, $width wide: $it'),
            );
          }
        }
      }
      expect(wrong, isEmpty);
    });
  }

  testWidgets('short words get one line, as they had: a phone in English shows '
      'as many rows as before', (tester) async {
    final page = await _open(tester, everyState());
    double heightOf(String key) => tester.getSize(page.line(key)).height;
    expect(_linesOf(page, 'task:way2'), (1, 1));
    expect(heightOf('task:way2'), 126);
    expect(_linesOf(page, 'task:debrid'), (2, 2));
    expect(_linesOf(page, 'task:noSpace'), (2, 2));
    expect(_linesOf(page, 'task:debridAccount'), (3, 3));
    for (final key in ['noSpace', 'debridAccount', 'done', 'gone', 'away']) {
      expect(heightOf('task:$key'), 124, reason: key);
    }
  });

  testWidgets('the words are laid out once: a second look at the page, and one '
      'more row that says the same, count nothing', (tester) async {
    final page = await _open(tester, everyState());
    final lines = page.container.read(downloadLinesProvider);
    final counted = lines.asked;
    expect(counted, greaterThan(0));
    for (final tab in [LibraryTab.bookmarks, LibraryTab.downloads]) {
      await tester.tap(findStop(libraryTabStop(tab)));
      await tester.pumpAndSettle();
      expect(
        find.byType(DownloadLine),
        tab == LibraryTab.downloads ? findsWidgets : findsNothing,
      );
    }
    await page.put([
      ...everyState(),
      rowOf('more', title: 'More', phase: DownloadPhase.queued, created: 99),
    ]);
    expect(lines.asked, counted);
  });

  testWidgets('no count and no size needs more lines than were counted for all '
      'like it', (tester) async {
    final language = ValueNotifier(const Locale('en'));
    final page = await _open(tester, everyState(), language: language);
    final lines = page.container.read(downloadLinesProvider);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final entries = <DownloadsEntry>[
      for (final (episodes, done, failed) in const [
        (1, 0, 1),
        (2, 1, 1),
        (4, 2, 0),
        (5, 4, 1),
        (9, 4, 2),
        (10, 9, 0),
        (20, 10, 6),
        (40, 20, 9),
        (60, 60, 0),
        (104, 60, 40),
      ])
        ShowEntry(
          show: 's',
          title: 'Show',
          posterUrl: '',
          episodes: episodes,
          done: done,
          failed: failed,
          isOpen: false,
        ),
      for (final show in [null, 's'])
        for (final tenths in [1, 40, 200, 600, 900])
          DownloadEntry(
            taskId: 't',
            title: 'Film',
            posterUrl: '',
            show: show,
            stand: DownloadStand.completed,
            bytes: tenths * 100000000,
          ),
    ];
    for (final tag in ['en', 'de', 'cs', 'it', 'ru', 'fr', 'id', 'ar']) {
      language.value = Locale(tag);
      for (final scale in [1.0, 1.15, 1.3, 2.0]) {
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        for (final width in [360.0, 375.0, 390.0, 411.0]) {
          await _wide(tester, width);
          final context = tester.element(page.line('task:way0'));
          final l10n = AppLocalizations.of(context)!;
          for (final entry in entries) {
            final (status, compact) = switch (entry) {
              ShowEntry() => (downloadShowStatusOf(l10n, entry), false),
              DownloadEntry(:final show) => (
                downloadStatusOf(l10n, entry),
                show != null,
              ),
              DownloadsHead() => throw StateError('no row'),
            };
            final needs = NfMediaRow.statusLinesOf(
              context,
              status,
              width: downloadRowWidthIn(context),
              compact: compact,
              actions: [
                if (entry is DownloadEntry)
                  downloadGoAction(l10n, RowAction.play, onPressed: () {}),
                const NfMediaRowAction.more(order: 2, label: ''),
              ],
              expands: entry is ShowEntry,
            );
            expect(
              needs,
              lessThanOrEqualTo(lines.of(context, downloadModelOf(entry))),
              reason: '$tag at $scale, $width wide: ${status.text}',
            );
          }
        }
      }
    }
  });

  testWidgets('the head over what isn\'t finished is whole in large text too, '
      'whichever counts it says', (tester) async {
    final language = ValueNotifier(const Locale('de'));
    const phases = [
      DownloadPhase.running,
      DownloadPhase.queued,
      DownloadPhase.waiting,
      DownloadPhase.paused,
      DownloadPhase.failed,
    ];
    List<DownloadRow> without(Set<int> places) => [
      for (final (i, phase) in phases.indexed)
        if (!places.contains(i))
          rowOf(
            'row$i',
            title: 'Film',
            phase: phase,
            problem: phase == DownloadPhase.failed
                ? DownloadProblem.noSpace
                : null,
            created: i + 1,
          ),
    ];
    final page = await _open(tester, without(const {}), language: language);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    final wrong = <String>[];
    for (var one = 0; one < phases.length; one++) {
      for (var other = one; other < phases.length; other++) {
        await page.put(without({one, other}));
        for (final tag in ['de', 'fr', 'ru', 'ta']) {
          language.value = Locale(tag);
          for (final width in [320.0, 339.0, 360.0, 384.0, 411.0, 440.0]) {
            await _wide(tester, width);
            wrong.addAll(
              _wrong(
                tester,
              ).map((it) => '$tag, $width wide, without $one and $other: $it'),
            );
          }
        }
      }
    }
    expect(wrong, isEmpty);
  });

  test('the number a show is counted with is as long as its own, and has the '
      'same form of the word in every language', () {
    // As the app does at its start.
    useOneKindOfFigures();
    ShowEntry show(int episodes, int done, int failed) => ShowEntry(
      show: 's',
      title: 'Show',
      posterUrl: '',
      episodes: episodes,
      done: done,
      failed: failed,
      isOpen: false,
    );
    final figure = RegExp(r'\d');
    for (final locale in AppLocalizations.supportedLocales) {
      final l10n = lookupAppLocalizations(locale);
      String shapeOf(ShowEntry entry) =>
          l10n.downloadedEpisodes(entry).replaceAll(figure, '0');
      for (var episodes = 1; episodes <= 1220; episodes++) {
        for (final done in {0, 1, episodes ~/ 2, episodes - 1, episodes}) {
          final entry = show(episodes, done, episodes ~/ 3);
          expect(
            shapeOf(downloadModelOf(entry) as ShowEntry),
            shapeOf(entry),
            reason: '$locale: $episodes, $done of them done',
          );
        }
      }
    }
  });

  test('the head over what isn\'t finished keeps its lines while a download '
      'goes from one state to the next', () {
    DownloadsEntry head({
      int downloading = 0,
      int waiting = 0,
      int failed = 0,
    }) => downloadModelOf(
      InProgressHead((
        downloading: downloading,
        queued: 0,
        waiting: waiting,
        paused: 0,
        failed: failed,
      )),
    );
    expect(head(downloading: 1, failed: 2), head(waiting: 1, failed: 2));
    expect(head(downloading: 7), head(failed: 9));
    expect(head(downloading: 1), isNot(head(downloading: 1, failed: 1)));
  });

  testWidgets('the width that the words are counted for is the row\'s own, on '
      'every device and in every column', (tester) async {
    for (final (preset, width) in [
      (_phone, 360.0),
      (_phone, 700.0),
      (FormFactorPreset.tabletPortrait, 800.0),
      (FormFactorPreset.desktop, 1000.0),
      (FormFactorPreset.desktop, 1920.0),
      (FormFactorPreset.desktop, 3440.0),
      (FormFactorPreset.tv, null),
    ]) {
      final page = await openDownloads(tester, everyState(), preset: preset);
      if (width != null) {
        tester.view.physicalSize =
            Size(width, 900) * tester.view.devicePixelRatio;
        await tester.pumpAndSettle();
      }
      final line = page.line('task:way0');
      expect(
        downloadRowWidthIn(tester.element(line)),
        moreOrLessEquals(tester.getSize(line).width, epsilon: .01),
        reason: '${preset.name} $width',
      );
    }
  });
}
