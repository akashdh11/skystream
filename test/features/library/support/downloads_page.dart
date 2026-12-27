// Library's Downloads on the screen, for the cases of tasks 5A-9 and 5A-10 of
// plan 5A: made-up rows on a made-up disk, over the app's own router.

// Library's tab and its ticks can lie in a scope of their own, over a title. These
// tests read the app's own.
// ignore_for_file: riverpod_lint/provider_dependencies

import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart' show FocusEngine, FocusMemory;
import 'package:sky_core/sky_core.dart' show DownloadPhase, MultimediaItem;
import 'package:sky_data/sky_data.dart'
    show DownloadFile, DownloadRecord, DownloadRow, DownloadTitle;
import 'package:sky_test/sky_test.dart';
import 'package:skystream/common/downloads/removal.dart';
import 'package:skystream/common/downloads/saved_copies.dart';
import 'package:skystream/common/downloads/saved_files.dart';
import 'package:skystream/common/downloads/saved_rows.dart';
import 'package:skystream/common/downloads/title_downloads.dart'
    show DownloadedCopy;
import 'package:skystream/features/library/application/library_downloads.dart';
import 'package:skystream/features/library/application/library_tab.dart';
import 'package:skystream/features/library/presentation/download_row.dart';
import 'package:skystream/features/library/presentation/downloads_host.dart'
    show downloadStopOf;
import 'package:skystream/features/library/presentation/library_screen.dart';

import '../../../support/pump_router_app.dart';
import 'downloads.dart';
import 'library_harness.dart' show countsOf;

/// The disk, as the case says it is.
final class MadeUpDisk extends Fake implements SavedRows, SavedCopies {
  /// What it says of each download, once it answers.
  Map<String, FileLook> looks = {};

  /// Holds the answers back until it is completed, unless it is null.
  Completer<void>? held;
  int looked = 0;

  /// The downloads from before schema 4, which no look has found so far.
  final Set<String> old = {};
  final List<String> asked = [];

  @override
  Future<Map<String, FileLook>> look(Iterable<DownloadRow> rows) async {
    looked++;
    await held?.future;
    old.removeWhere((id) => looks[id] is FileThere);
    return {for (final row in rows) row.taskId: ?looks[row.taskId]};
  }

  @override
  Future<SavedDownload?> download(String taskId) async {
    asked.add(taskId);
    await held?.future;
    final look = looks[taskId];
    if (look == null || old.contains(taskId)) return null;
    return (
      record: _recordOf(taskId),
      look: look,
      copy: look is FileThere ? DownloadedCopy(path: look.path) : null,
    );
  }
}

DownloadRecord _recordOf(String task) => DownloadRecord(
  taskId: task,
  title: DownloadTitle.fromItem(
    MultimediaItem(
      title: 'Sample Film',
      url: 'https://made.test/$task',
      posterUrl: '',
    ),
  ),
  createdAtMs: 0,
  key: (title: 'https://made.test/$task', episode: null),
  phase: DownloadPhase.done,
  file: DownloadFile('/saved/$task.mp4'),
  finishedAtMs: 0,
);

/// The disk of [everyState]: one file is there, one is gone and one out of reach.
MadeUpDisk diskOfEveryState() => MadeUpDisk()
  ..looks = {
    'done': const FileThere(path: '/x', bytes: 88800000000, changedAtMs: 0),
    'gone': const FileGone(),
    'away': const FileOutOfReach(),
  };

/// A file that is there.
const there = FileThere(path: '/saved/x.mp4', bytes: 5, changedAtMs: 0);

/// Downloads on the screen, as a case drives them.
final class DownloadsPage {
  DownloadsPage(
    this.tester,
    this.app,
    this.disk,
    this._rows, {
    required this.preset,
  });

  final WidgetTester tester;
  final RouterHarness app;
  final FormFactorPreset preset;
  final MadeUpDisk disk;
  final StreamController<List<DownloadRow>> _rows;

  ProviderContainer get container => app.container;

  /// The store lists [rows] now.
  Future<void> put(List<DownloadRow> rows) async {
    _rows.add(rows);
    await tester.pump();
    await tester.pumpAndSettle();
  }

  /// Where the top of the row [key] is on the screen.
  double topOf(String key) => tester.getTopLeft(line(key)).dy;

  Finder line(String key) => find.byKey(ValueKey<String>(key));

  /// What scrolls the page: not the tabs, which scroll sideways.
  Finder get scroller => find.descendant(
    of: find.byType(LibraryScreen),
    matching: find.byWidgetPredicate(
      (widget) =>
          widget is Scrollable && widget.axisDirection == AxisDirection.down,
    ),
  );

  ScrollPosition get scroll => tester.state<ScrollableState>(scroller).position;

  Future<void> scrollTo(double offset) async {
    scroll.jumpTo(offset);
    await tester.pumpAndSettle();
  }

  /// The row that has focus.
  String get focusedRow => FocusManager.instance.primaryFocus!.context!
      .findAncestorWidgetOfExactType<DownloadLine>()!
      .entryKey;

  /// The keys of the rows and cards that are built, from the top.
  List<String> get rows => [
    for (final key in lines)
      if (!key.startsWith('head:')) key,
  ];

  List<String> get lines => [
    for (final line in tester.widgetList<DownloadLine>(
      find.byType(DownloadLine),
    ))
      line.entryKey,
  ];
}

/// Library over the app's own router, with its Downloads listing [rows] on the
/// made-up [disk].
Future<DownloadsPage> openDownloads(
  WidgetTester tester,
  List<DownloadRow> rows, {
  FormFactorPreset preset = FormFactorPreset.phonePortrait,
  TextDirection textDirection = TextDirection.ltr,
  MadeUpDisk? disk,
  Locale? locale,
  ValueNotifier<Locale>? language,
  List<Override> overrides = const [],
}) async {
  final store = StreamController<List<DownloadRow>>();
  addTearDown(store.close);
  final files = disk ?? MadeUpDisk();
  final app = await pumpRouterApp(
    tester,
    preset: preset,
    textDirection: textDirection,
    location: '/library',
    locale: language ?? (locale == null ? null : ValueNotifier(locale)),
    overrides: [
      libraryCountsProvider.overrideWithValue(
        countsOf(downloads: 1, bookmarks: 0, history: false),
      ),
      libraryDownloadsProvider.overrideWith((ref) => store.stream),
      savedRowsProvider.overrideWithValue(files),
      savedCopiesProvider.overrideWithValue(files),
      ...overrides,
    ],
  );
  final page = DownloadsPage(tester, app, files, store, preset: preset);
  await page.put(rows);
  return page;
}

/// What opens the titles of [films] and [episodes].
const _provider = 'dev.example.made';

/// [count] films, `f0` the newest, so the first.
List<DownloadRow> films(int count, {int total = 0}) => [
  for (var i = 0; i < count; i++)
    rowOf(
      'f$i',
      title: 'Film $i',
      finished: 1000 - i,
      total: total,
      provider: _provider,
    ),
];

/// [count] episodes of the show "Show", `e1` the first.
List<DownloadRow> episodes(int count, {int from = 1}) => [
  for (var i = from; i < from + count; i++)
    rowOf(
      'e$i',
      title: 'Show',
      provider: _provider,
      episode: episodeOf(1, i, name: 'Part $i'),
    ),
];

/// The key of the card of [episodes].
const showCard = 'show:https://made.test/Show';

/// The focus stop of the row [key], or of its [action].
String rowStopOf(String key, [String? action]) =>
    '${downloadStopOf(key)}${action == null ? '' : '.$action'}';

/// Gives focus to the row [key], or to its [action], and scrolls to the end
/// for one that isn't built.
Future<void> focusRow(DownloadsPage page, String key, [String? action]) async {
  if (!page.tester.any(page.line(key))) {
    await page.scrollTo(page.scroll.maxScrollExtent);
  }
  final context = page.tester.element(page.line(key));
  FocusEngine.of(context)
      .focusStop(FocusMemory.routeKeyOf(context), rowStopOf(key, action));
  await page.tester.pumpAndSettle();
}

/// The files of a [MadeUpDisk], as the look before a question asks for them. One
/// it says nothing of is there.
final class MadeUpFiles extends Fake implements SavedFiles {
  MadeUpFiles(this.disk);

  final MadeUpDisk disk;

  /// Thrown in place of an answer.
  Object? fails;

  /// Holds the answers back until it is completed, unless it is null.
  Completer<void>? held;

  @override
  Future<Map<DownloadFile, FileLook>> look(
    Iterable<DownloadFile> files, {
    Duration? within,
    bool saysGone = true,
  }) async {
    final asked = files.toList();
    await held?.future;
    if (fails case final error?) throw error;
    return {
      for (final file in asked)
        file: disk.looks[file.path.split('/').last.split('.').first] ?? there,
    };
  }
}

/// A removal that keeps what it is asked for, and refuses to delete what it is
/// told to: with its file ([refuses]), or its row alone ([keeps]).
final class MadeUpRemoval extends Fake implements SavedRemoval {
  final List<Set<String>> removed = [];
  final List<Set<String>> removedRowsOnly = [];
  Set<String> refuses = {}, keeps = {};

  /// Thrown in place of an answer.
  Object? fails;

  /// Holds the answers back until it is completed, unless it is null.
  Completer<void>? held;

  @override
  Future<Removal> remove(Iterable<String> taskIds, {bool isLate = false}) =>
      _answer(removed, taskIds.toSet(), refuses);

  @override
  Future<Removal> removeRowsOnly(Iterable<String> taskIds) =>
      _answer(removedRowsOnly, taskIds.toSet(), keeps);

  Future<Removal> _answer(
    List<Set<String>> asked,
    Set<String> ids,
    Set<String> refuses,
  ) async {
    asked.add(ids);
    await held?.future;
    if (fails case final error?) throw error;
    final refused = ids.intersection(refuses);
    return (gone: ids.difference(refused), refused: refused);
  }
}
