// The owner's feedback of 26 December, point 6: Library's Downloads in columns
// on a computer's wide window, over the app's own router.

// Library's tab and its ticks can lie in a scope of their own, over a title. These
// tests read the app's own.
// ignore_for_file: riverpod_lint/provider_dependencies

import 'dart:async';

import 'package:flutter/rendering.dart'
    show DebugSemanticsDumpOrder, RenderBox, SemanticsNode;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart'
    show NfMediaRow, NfMediaRowProgress, NfSkeleton;
import 'package:sky_core/sky_core.dart' show DownloadPhase;
import 'package:sky_data/sky_data.dart' show DownloadRow;
import 'package:sky_test/sky_test.dart';
import 'package:skystream/features/library/application/library_downloads.dart';
import 'package:skystream/features/library/application/library_tab.dart';
import 'package:skystream/features/library/presentation/download_row.dart'
    show DownloadLine;
import 'package:skystream/features/library/presentation/library_screen.dart'
    show LibraryScreen;

import '../../support/pump_router_app.dart';
import 'support/downloads.dart';
import 'support/downloads_page.dart';
import 'support/library_harness.dart' show countsOf;
import 'support/window_shapes.dart';

const _desktop = FormFactorPreset.desktop;

/// Downloads with [rows] in a window of [size].
Future<DownloadsPage> _open(
  WidgetTester tester,
  List<DownloadRow> rows, {
  Size size = const Size(2560, 1440),
  double text = 1,
  FormFactorPreset preset = _desktop,
  Locale? locale,
}) async {
  tester.platformDispatcher.textScaleFactorTestValue = text;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  final page = await openDownloads(
    tester,
    rows,
    preset: preset,
    locale: locale,
  );
  await _resize(tester, size);
  return page;
}

Future<void> _resize(WidgetTester tester, Size size) async {
  tester.view.physicalSize = size * tester.view.devicePixelRatio;
  await tester.pumpAndSettle();
  expect(tester.takeException(), isNull, reason: '$size');
}

/// Where the rows [keys] lie: the place of the column from the start, and how
/// far down.
List<(double, double)> _placesOf(DownloadsPage page, Iterable<String> keys) => [
  for (final key in keys)
    if (page.tester.getRect(page.line(key)) case Rect(:final left, :final top))
      (left, top),
];

List<String> _films(int from, int to) => [
  for (var i = from; i < to; i++) 'task:f$i',
];

void main() {
  for (final (shape, text, columns) in [
    (const Size(1280, 720), 1.0, 1),
    (const Size(1590, 900), 1.0, 1),
    (const Size(1600, 900), 1.0, 2),
    (const Size(1920, 1080), 1.0, 2),
    (const Size(2560, 1440), 1.0, 3),
    (const Size(3008, 1692), 1.0, 4),
    (const Size(3840, 2160), 1.0, 5),
    (const Size(2560, 1080), 1.0, 3),
    (const Size(3440, 1440), 1.0, 4),
    (const Size(3840, 1080), 1.0, 5),
    (const Size(5120, 1440), 1.0, 7),
    (const Size(1080, 1920), 1.0, 1),
    (const Size(360, 640), 1.0, 1),
    (const Size(1590, 900), .9, 1),
    (const Size(1920, 1080), 2.0, 1),
    (const Size(2560, 1440), 2.0, 1),
    (const Size(3840, 2160), 2.0, 2),
    (const Size(5120, 1440), 2.0, 3),
  ]) {
    testWidgets(
      'a window of $shape, text at $text: $columns columns from gutter '
      'to gutter, filled across and then down',
      (tester) async {
        final page = await _open(tester, films(60), size: shape, text: text);
        const edge = 38.0;
        final first = [
          for (final key in _films(0, columns)) tester.getRect(page.line(key)),
        ];
        expect(first.first.left, edge);
        expect(first.last.right, moreOrLessEquals(shape.width - edge));
        for (final (index, box) in first.indexed) {
          expect(box.top, first.first.top);
          expect(box.width, moreOrLessEquals(first.first.width));
          if (index > 0) {
            expect(box.left - first[index - 1].right, moreOrLessEquals(16));
          }
        }
        final under = tester.getRect(page.line('task:f$columns'));
        expect(under.left, first.first.left);
        expect(under.top, first.first.bottom);
      },
    );
  }

  testWidgets('in Arabic the first column is on the right', (tester) async {
    final page = await _open(tester, films(9), locale: const Locale('ar'));
    final first = [
      for (final key in _films(0, 3)) tester.getRect(page.line(key)),
    ];
    expect(first.first.right, 2560 - 38);
    expect(first.last.left, moreOrLessEquals(38));
    expect(first[0].left - first[1].right, moreOrLessEquals(16));
    final under = tester.getRect(page.line('task:f3'));
    expect((under.right, under.top), (2560 - 38, first.first.bottom));
  });

  testWidgets('what has arrived of a download builds its bar alone', (
    tester,
  ) async {
    DownloadRow running(int received) => rowOf(
      'r',
      title: 'Running',
      phase: DownloadPhase.waiting,
      total: 1000000000,
      received: received,
    );
    final page = await _open(tester, [running(1), ...films(30)]);
    final built = <String>{};
    debugOnRebuildDirtyWidget = (element, _) =>
        built.add(switch (element.widget) {
          NfMediaRowProgress() => 'bar',
          DownloadLine() || LibraryScreen() || NfMediaRow() => 'more',
          _ => 'else',
        });
    addTearDown(() => debugOnRebuildDirtyWidget = null);
    await page.put([running(500000000), ...films(30)]);
    debugOnRebuildDirtyWidget = null;
    expect(find.text('50%'), findsOneWidget);
    expect(built, contains('bar'));
    expect(built, isNot(contains('more')));
  });

  testWidgets('downloads that go above leave the ones being looked at where '
      'they are, however many they are', (tester) async {
    final all = films(200);
    final page = await _open(tester, all);
    await page.scrollTo(3000);
    final was = {
      for (final key in page.rows)
        if (page.topOf(key) >= 300 && page.topOf(key) < 1100)
          key: page.topOf(key),
    };
    expect(was.length, greaterThan(12));
    final line = tester.getSize(page.line(was.keys.first)).height;
    for (var gone = 1; gone <= 9; gone++) {
      await page.put(all.sublist(gone));
      for (final MapEntry(:key, value: top) in was.entries) {
        expect(
          page.topOf(key),
          gone % 3 == 0
              ? moreOrLessEquals(top)
              : inInclusiveRange(top - line - .01, top + line + .01),
          reason: '$key, $gone gone',
        );
      }
    }
  });

  testWidgets('a tablet has one column however wide it is', (tester) async {
    final page = await _open(
      tester,
      films(12),
      size: const Size(2000, 1200),
      preset: FormFactorPreset.tabletLandscape,
    );
    expect({
      for (final (left, _) in _placesOf(page, _films(0, 4))) left,
    }, hasLength(1));
  });

  testWidgets('a show that opens moves nothing but what is under it', (
    tester,
  ) async {
    final page = await _open(tester, [...films(7), ...episodes(5)]);
    // The show was finished last of all, so it is the last one.
    final all = [..._films(0, 7), showCard];
    final before = _placesOf(page, all);
    expect(before[6].$1, before[0].$1);
    await tester.tap(page.line(showCard));
    await tester.pumpAndSettle();
    expect(_placesOf(page, all), before);
    final card = tester.getRect(page.line(showCard));
    var end = card.bottom;
    for (var part = 1; part <= 5; part++) {
      final row = tester.getRect(page.line('task:e$part'));
      expect(row.left, card.left);
      expect(row.top, moreOrLessEquals(end));
      end = row.bottom;
    }
  });

  testWidgets('of a show in the first line, the others stay beside it', (
    tester,
  ) async {
    final page = await _open(tester, [
      for (var i = 1; i <= 5; i++)
        rowOf(
          'e$i',
          title: 'Show',
          episode: episodeOf(1, i, name: 'Part $i'),
          finished: 5000,
        ),
      ...films(8),
    ]);
    final beside = [..._films(0, 2), ..._films(3, 5), ..._films(6, 8)];
    final under = _films(2, 3);
    final before = _placesOf(page, beside), was = _placesOf(page, under).single;
    await tester.tap(page.line(showCard));
    await tester.pumpAndSettle();
    expect(_placesOf(page, beside), before);
    final (left, top) = _placesOf(page, under).single;
    expect(left, was.$1);
    expect(top, greaterThan(was.$2 + 300));
    await tester.tap(page.line(showCard));
    await tester.pumpAndSettle();
    expect(_placesOf(page, [...beside, ...under]), [...before, was]);
  });

  testWidgets('a download that goes moves only those after it', (tester) async {
    final page = await _open(tester, films(12));
    final before = _placesOf(page, _films(0, 12));
    await page.put([
      for (final film in films(12))
        if (film.taskId != 'f4') film,
    ]);
    expect(_placesOf(page, _films(0, 4)), before.sublist(0, 4));
    expect(_placesOf(page, _films(5, 12)), before.sublist(4, 11));
  });

  testWidgets('the arrows go through a row and on to the one beside it, and up '
      'and down in its column', (tester) async {
    final page = await _open(tester, films(9));
    await focusRow(page, 'task:f0');
    Future<String> go(String key) async {
      await press(tester, key);
      await tester.pumpAndSettle();
      return page.focusedRow;
    }

    var row = 'task:f0', presses = 0;
    while (row == 'task:f0' && presses < 6) {
      row = await go('R');
      presses++;
    }
    expect(row, 'task:f1');
    expect(focusedStopId(), rowStopOf('task:f1'));
    expect(await go('D'), 'task:f4');
    expect(await go('D'), 'task:f7');
    expect(await go('U'), 'task:f4');
    expect(await go('L'), 'task:f3');
  });

  testWidgets('a screen reader goes across and then down, also beside an open '
      'show', (tester) async {
    final semantics = tester.ensureSemantics();
    final page = await _open(tester, [
      for (var i = 1; i <= 3; i++)
        rowOf(
          'e$i',
          title: 'Show',
          episode: episodeOf(1, i, name: 'Part $i'),
          finished: 5000,
        ),
      ...films(8),
    ]);
    await tester.tap(page.line(showCard));
    await tester.pumpAndSettle();
    final said = <String>[];
    void hear(SemanticsNode node) {
      final words = RegExp(r'^(Film \d|Show|.*Part \d)')
          .stringMatch(node.label);
      if (words != null && said.lastOrNull != words) said.add(words);
      node
          .debugListChildrenInOrder(DebugSemanticsDumpOrder.traversalOrder)
          .forEach(hear);
    }

    hear(
      tester
          .binding
          .renderViews
          .single
          .owner!
          .semanticsOwner!
          .rootSemanticsNode!,
    );
    final order = [
      for (final words in said)
        ?RegExp(r'Film \d|Part \d|Show').stringMatch(words),
    ];
    expect(order, [
      'Show',
      for (var i = 1; i <= 3; i++) 'Part $i',
      for (var i = 0; i < 8; i++) 'Film $i',
    ]);
    semantics.dispose();
  });

  testWidgets(
    'a window dragged to another shape keeps its place, and ends where '
    'it began',
    (tester) async {
      final page = await _open(
        tester,
        films(400),
        size: const Size(2560, 1440),
      );
      await page.scrollTo(4000);
      final first = page.rows.firstWhere((key) => page.topOf(key) >= 0);
      final top = page.topOf(first);
      for (final shape in kWindowShapes) {
        await _resize(tester, shape);
        expect(page.topOf(first), inInclusiveRange(-1, shape.height));
      }
      await _resize(tester, const Size(2560, 1440));
      expect(page.topOf(first), moreOrLessEquals(top));
      expect(page.scroll.pixels, moreOrLessEquals(4000));
    },
  );

  testWidgets('the row with focus keeps its focus and its place', (
    tester,
  ) async {
    final page = await _open(tester, films(80), size: const Size(2560, 1440));
    await page.scrollTo(1200);
    await focusRow(page, 'task:f30');
    // Focus shows from the first key on.
    await press(tester, 'D');
    await tester.pumpAndSettle();
    expect(page.focusedRow, 'task:f33');
    final top = page.topOf('task:f33');
    for (final shape in [
      const Size(1280, 1440),
      const Size(3840, 1440),
      const Size(1920, 1440),
      const Size(2560, 1440),
    ]) {
      await _resize(tester, shape);
      expect(page.focusedRow, 'task:f33', reason: '$shape');
      expect(page.topOf('task:f33'), moreOrLessEquals(top), reason: '$shape');
    }
  });

  testWidgets('a maximised window that is restored keeps the row that the '
      'arrows have gone to', (tester) async {
    final page = await _open(tester, films(200), size: const Size(1280, 720));
    await page.scrollTo(4000);
    await _resize(tester, const Size(2560, 1440));
    final low = page.rows.lastWhere(
      (key) => tester.getRect(page.line(key)).bottom < 1300,
    );
    await focusRow(page, low);
    await press(tester, 'UD');
    await tester.pumpAndSettle();
    expect(page.focusedRow, low);
    expect(page.topOf(low), greaterThan(720));
    await _resize(tester, const Size(1280, 720));
    expect(page.focusedRow, low);
    expect(page.topOf(low), inInclusiveRange(0, 720));
    await _resize(tester, const Size(2560, 1440));
    expect(page.focusedRow, low);
  });

  testWidgets('while the store is slow the still shapes lie in the columns', (
    tester,
  ) async {
    final store = StreamController<List<DownloadRow>>();
    addTearDown(store.close);
    await pumpRouterApp(
      tester,
      preset: _desktop,
      location: '/library',
      overrides: [
        libraryCountsProvider.overrideWithValue(countsOf(downloads: 1)),
        libraryDownloadsProvider.overrideWith((ref) => store.stream),
      ],
    );
    tester.view.physicalSize = const Size(2560, 1440);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(tester.takeException(), isNull);
    final lefts = {
      for (final shape
          in find.byType(NfSkeleton).evaluate().map((it) => it.renderObject!))
        (shape as RenderBox).localToGlobal(Offset.zero).dx,
    };
    // A poster and its words in each of the three.
    expect(lefts, hasLength(6));
    expect(lefts, contains(48));
  });
}
