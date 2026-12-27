// Plan 3I (Task 3I-1b, decision 24): Home's rows of wide pictures.
//
// - A row whose section's posters are wide is a rail of wide cards; one that
//   nobody has judged yet is of posters.
// - A row that changes its shape while Home shows moves nothing a person looks
//   at: a TV's row with focus, else the first row whose title is in view, stays
//   where it is in every frame, whether a row above it changes, that row
//   itself, one below it, or two at once; under a finger, in a fling, in a
//   pull, with a key held down, with a menu open, and as the synced row goes. A
//   desktop's row with focus counts as a TV's does while keys are in use and it
//   is in view.
// - The row with focus keeps its card, and on a TV takes the place its rule
//   gives it: row 1 by the least that shows it whole, a later one on the
//   keyline.
// - TV-low builds nothing past the view, whatever the rows' shapes, and holds
//   no more of ten wide rows than of ten rows of posters.
//
// Home is pumped as the shell hosts it, in the state homeScreenOverrides makes,
// its feed held at what a case gives. Its pictures never come
// (SilentCacheManager) but where a case says they do; those are decoded in real
// time (`runAsync`).
//
// Every package, provider, title and address is made up.
import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/rendering.dart' show RenderSliver;
import 'package:flutter/widgets.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart'
    show
        ArtworkDecodeAudit,
        ArtworkKind,
        NfArtworkScope,
        NfPosterCard,
        NfRail,
        NfToastHost,
        PassThroughArtworkUrlResolver,
        tvPx;
import 'package:sky_core/sky_core.dart' show DeviceFacts;
import 'package:sky_data/sky_data.dart' show Bookmark, BookmarkStore;
import 'package:sky_test/sky_test.dart'
    show
        FormFactorPreset,
        expectFocus,
        focusedStopId,
        hold,
        press,
        skipGoldens,
        stopNode;
import 'package:skystream/common/browse/browse_item.dart';
import 'package:skystream/common/browse/row_shape.dart';
import 'package:skystream/common/extensions/host_checks.dart'
    show hostChecksProvider;
import 'package:skystream/common/home/continue_watching.dart';
import 'package:skystream/common/home/home_choice.dart';
import 'package:skystream/common/home/home_feed.dart';
import 'package:skystream/common/home/home_providers.dart';
import 'package:skystream/common/tracking/synced_progress_feed.dart'
    show
        SyncedProgressState,
        SyncedShown,
        SyncedSignedOut,
        syncedProgressFeedProvider;
import 'package:skystream/common/widgets/band_sliver.dart';
import 'package:skystream/common/widgets/row_list.dart';
import 'package:skystream/features/home/application/home_view_state.dart'
    show ProviderPick;
import 'package:skystream/features/home/home.dart';

import '../../common/home/support/home_fakes.dart'
    show FakeHostChecks, alphaBase;
import '../../support/app_golden.dart';
import '../../support/silent_cache_manager.dart';
import 'support/home_screen_fakes.dart';

const _posters = RowShape.posters;
const _wide = RowShape.wide;

/// Home of one row of [items] titles for each of [shapes], `Section 1` first; a
/// null shape is a row not judged yet.
HomeFeedShown _feed(List<RowShape?> shapes, {int items = 20}) {
  final rows = rowsFeed(sections: shapes.length, items: items);
  return _with(rows, [
    for (final (row, section) in rows.sections.indexed)
      HomeSection(
        section.key,
        section.items,
        live: section.live,
        shape: shapes[row],
      ),
  ]);
}

HomeFeedShown _with(HomeFeedShown feed, List<HomeSection> sections) =>
    HomeFeedShown(
      providerId: feed.providerId,
      name: feed.name,
      provider: feed.provider,
      sections: sections,
      phase: feed.phase,
    );

/// [rows] rows of [shape], those at [changed] of the other one.
List<RowShape> _rows(
  int rows,
  RowShape shape, [
  List<int> changed = const [],
]) => [
  for (var row = 0; row < rows; row++)
    changed.contains(row) ? _other(shape) : shape,
];

RowShape _other(RowShape shape) => shape == _wide ? _posters : _wide;

final _synced = SyncedShown(
  items: [
    syncedItem(id: 101, title: 'Harbor Lights', progress: 0.62),
    syncedItem(id: 303, title: 'Night Ferry', progress: 0.25),
  ],
  fetchedAt: DateTime.utc(2026, 11, 26, 10),
);

/// The feed as it judges its rows: a row asks [toJudge] for its title, and
/// [judged] puts the shape on the section, as the real feed's do.
final class _JudgedFeed extends FixedHomeFeed {
  _JudgedFeed(super.initial);

  final told = <(String, RowShape)>[];

  @override
  BrowseItem? toJudge(String key) => switch (state) {
    HomeFeedShown(:final sections) =>
      sections.where((section) => section.key == key).firstOrNull?.toJudge,
    _ => null,
  };

  @override
  void judged(String key, {required String picture, required RowShape shape}) {
    told.add((key, shape));
    final shown = state as HomeFeedShown;
    emit(
      _with(shown, [
        for (final section in shown.sections)
          section.key == key
              ? HomeSection(
                  section.key,
                  section.items,
                  live: section.live,
                  shape: shape,
                  judgedBy: picture,
                )
              : section,
      ]),
    );
  }
}

/// Pictures that come: wide ones for the rows at [wide], upright for the
/// others, once [open] is done.
final class _Pictures extends Fake implements BaseCacheManager {
  _Pictures(this._tallFile, this._wideFile, this.wide);

  final FileInfo _tallFile;
  final FileInfo _wideFile;

  /// The rows whose pictures are wide.
  final Set<int> wide;

  final open = Completer<void>();

  @override
  Stream<FileResponse> getFileStream(
    String url, {
    String? key,
    Map<String, String>? headers,
    bool withProgress = false,
  }) async* {
    await open.future;
    final row = RegExp(r'Section(?: |%20)(\d+)').firstMatch(url)?[1];
    final file = row != null && wide.contains(int.parse(row) - 1)
        ? _wideFile
        : _tallFile;
    yield FileInfo(file.file, FileSource.Cache, DateTime.utc(2100), url);
  }
}

Future<_Pictures> _pictures(
  WidgetTester tester, {
  required Set<int> wide,
}) async {
  // The pictures of a case before it would be shown out of the cache.
  PaintingBinding.instance.imageCache
    ..clear()
    ..clearLiveImages();
  final files = <FileInfo>[];
  await tester.runAsync(() async {
    final folder = MemoryCacheSystem();
    for (final (width, height) in const [(500, 750), (780, 439)]) {
      final recorder = ui.PictureRecorder();
      ui.Canvas(recorder)
          .drawPaint(ui.Paint()..color = const Color(0xFF3355AA));
      final image = await recorder.endRecording().toImage(width, height);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      final file = await folder.createFile('${width}x$height.png');
      await file.writeAsBytes(bytes!.buffer.asUint8List());
      files.add(FileInfo(file, FileSource.Cache, DateTime.utc(2100), ''));
    }
  });
  return _Pictures(files[0], files[1], wide);
}

/// Lets pictures come and be decoded, in real time, until [done], or for a
/// second.
Future<void> _decode(WidgetTester tester, bool Function() done) async {
  for (var turn = 0; turn < 100 && !done(); turn++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
    await tester.pump(const Duration(milliseconds: 16));
  }
}

final class _Bookmarks extends Fake implements BookmarkStore {
  @override
  Stream<Bookmark?> watchMadeFrom(String address) {
    late final StreamController<Bookmark?> out;
    out = StreamController<Bookmark?>(onListen: () => out.add(null));
    return out.stream;
  }
}

/// Home as a case pumped it.
final class _Home {
  _Home(this.tester);

  final WidgetTester tester;

  ProviderContainer get _container => ProviderScope.containerOf(
    tester.element(find.byType(NfToastHost)),
    listen: false,
  );

  FixedHomeFeed get feed =>
      _container.read(homeFeedProvider.notifier) as FixedHomeFeed;

  FixedSyncedProgress get synced =>
      _container.read(syncedProgressFeedProvider.notifier)
          as FixedSyncedProgress;

  RenderSliverRowList get list => tester.renderObject<RenderSliverRowList>(
    find.byType(SliverRowList, skipOffstage: false),
  );

  ScrollPosition get page => Scrollable.of(
    tester.element(find.byType(SliverRowList, skipOffstage: false)),
  ).position;

  /// Where the page puts the row at [row], its gap included, from the view's
  /// top.
  double slotOf(int row) =>
      list.constraints.precedingScrollExtent + list.topOf(row) - page.pixels;

  /// Where the title of the row at [row] is drawn.
  double titleOf(int row) => tester
      .getTopLeft(
        find
            .descendant(
              of: _rail(row),
              matching: find.text('Section ${row + 1}', skipOffstage: false),
              skipOffstage: false,
            )
            .first,
      )
      .dy;

  /// The rows that are built.
  List<int> get built => [
    for (var row = 0; row < list.heights.length; row++)
      if (_rail(row).evaluate().isNotEmpty) row,
  ];

  /// Scrolls the page so that the row at [row] begins [below] the view's top.
  Future<void> show(int row, {double below = 40}) async {
    page.jumpTo(page.pixels + slotOf(row) - below);
    await tester.pumpAndSettle();
  }

  /// Puts focus on the card [id], its row in view, with keys: on the row's
  /// first card, and from there along the row.
  Future<void> focus(String id) async {
    final [_, row, card] = id.split('.');
    await press(tester, 'D');
    await tester.pumpAndSettle();
    await show(int.parse(row));
    stopNode('home-row.$row.0')!.requestFocus();
    await tester.pumpAndSettle();
    await walk('R' * int.parse(card));
    expectFocus(id);
  }

  /// Turns a mouse's wheel over the page, which moves it down by [by].
  Future<void> wheel(double by) async {
    final mouse = TestPointer(7, PointerDeviceKind.mouse);
    final middle = tester.getCenter(find.byType(HomeScreen));
    await tester.sendEventToBinding(mouse.hover(middle));
    await tester.sendEventToBinding(mouse.scroll(Offset(0, by)));
    await tester.pumpAndSettle();
    await tester.sendEventToBinding(mouse.removePointer());
    await tester.pumpAndSettle();
  }

  /// Presses each of [keys], settled before the next.
  Future<void> walk(String keys) async {
    for (var at = 0; at < keys.length; at++) {
      await press(tester, keys[at]);
      await tester.pumpAndSettle();
    }
  }

  /// What [read] says after each of the next frames.
  Future<List<T>> frames<T>(T Function() read, {int count = 6}) async {
    final seen = <T>[];
    for (var frame = 0; frame < count; frame++) {
      await tester.pump(const Duration(milliseconds: 16));
      seen.add(read());
    }
    return seen;
  }
}

Future<_Home> _pump(
  WidgetTester tester,
  HomeFeedShown feed, {
  FormFactorPreset preset = FormFactorPreset.phonePortrait,
  DeviceFacts facts = homePhoneFacts,
  List<ContinueWatchingItem> continueWatching = const [],
  SyncedProgressState synced = const SyncedSignedOut(),
  Locale? locale,
  BaseCacheManager? pictures,
  ValueListenable<bool>? shown,
}) async {
  // A page of its own, whatever a case showed before.
  await tester.pumpWidget(const SizedBox.shrink());
  Widget screen = const HomeScreen(openPicker: _dismissed);
  if (shown != null) {
    screen = ValueListenableBuilder<bool>(
      valueListenable: shown,
      builder: (context, on, home) => on ? home! : const SizedBox.shrink(),
      child: screen,
    );
  }
  await pumpAppScreen(
    tester,
    NfArtworkScope(
      resolver: const PassThroughArtworkUrlResolver(),
      cacheManager: pictures ?? SilentCacheManager(),
      child: NfToastHost(
        suppressed: const AlwaysStoppedAnimation<bool>(false),
        child: screen,
      ),
    ),
    preset: preset,
    locale: locale,
    overrides: [
      for (final override in homeScreenOverrides(
        choice: HomeChosen(alphaBase.id),
        view: const AsyncData(HomeProviders([alphaBase])),
        feed: feed,
        continueWatching: continueWatching,
        bookmarks: _Bookmarks(),
        facts: facts,
        synced: synced,
      ))
        if (pictures == null || override.origin != homeFeedProvider) override,
      if (pictures != null)
        homeFeedProvider.overrideWith(() => _JudgedFeed(feed)),
      hostChecksProvider.overrideWithValue(FakeHostChecks()),
    ],
  );
  await tester.pump();
  await tester.pump();
  if (pictures == null) await tester.pumpAndSettle();
  return _Home(tester);
}

Future<ProviderPick?> _dismissed(
  BuildContext context, {
  required HomeChoiceState choice,
}) async => null;

Finder _rail(int row) => find.byWidgetPredicate(
  (widget) => widget is NfRail && widget.id == 'home-row.$row',
  description: 'rail home-row.$row',
  skipOffstage: false,
);

/// The shape of the card at [stop], or null when it isn't built.
RowShape? _cardShape(String stop) =>
    switch (_card(stop).evaluate().firstOrNull?.widget) {
      NfPosterCard(:final wide) => wide ? _wide : _posters,
      _ => null,
    };

Finder _card(String stop) => find.byWidgetPredicate(
  (widget) => widget is NfPosterCard && widget.stopId == stop,
  description: 'card $stop',
  skipOffstage: false,
);

/// The scroll position of the rail at [row].
ScrollPosition _along(WidgetTester tester, int row) => tester
    .state<ScrollableState>(
      find
          .descendant(
            of: _rail(row),
            matching: find.byType(Scrollable, skipOffstage: false),
            skipOffstage: false,
          )
          .first,
    )
    .position;

Matcher _all(double value) => everyElement(moreOrLessEquals(value));

void main() {
  testWidgets('a wide section is a rail of wide cards; posters, and a row not '
      'judged yet, one of poster cards; each as high as its rail', (
    tester,
  ) async {
    for (final preset in [
      FormFactorPreset.phonePortrait,
      FormFactorPreset.tabletPortrait,
      FormFactorPreset.desktop,
      FormFactorPreset.tv,
    ]) {
      final home = await _pump(
        tester,
        _feed([_wide, null, _posters]),
        preset: preset,
        facts: preset.isTv ? tvMidFacts : homePhoneFacts,
      );
      final heights = home.list.heights;
      for (final (row, shape) in [_wide, _posters, _posters].indexed) {
        await home.show(row);
        final why = '${preset.name}, row $row';
        expect(_cardShape('home-row.$row.0'), shape, reason: why);
        expect(
          tester.getSize(_rail(row)).height,
          moreOrLessEquals(heights[row]),
          reason: why,
        );
      }
      expect(heights[0], lessThan(heights[1]), reason: preset.name);
      expect(heights[1], heights[2], reason: preset.name);
    }
  });

  testWidgets('off a TV the first row whose title is in view stays, in every '
      'frame, as a row above it, cut by the view\'s top or not, it itself, one '
      'below it, or two at once change their shape', (tester) async {
    for (final preset in [
      FormFactorPreset.phonePortrait,
      FormFactorPreset.tabletPortrait,
      FormFactorPreset.desktop,
    ]) {
      for (final from in RowShape.values) {
        final home = await _pump(
          tester,
          _feed(_rows(10, from)),
          preset: preset,
        );
        for (final changed in const [
          [1],
          [2],
          [3],
          [5],
          [0, 2],
          [1, 4],
        ]) {
          final why = '${preset.name}, from ${from.name}, rows $changed';
          home.feed.emit(_feed(_rows(10, from)));
          await tester.pumpAndSettle();
          await home.show(3);
          expect(home.slotOf(2), lessThan(0), reason: '$why: cut by the top');
          final title = home.titleOf(3);
          final offset = home.page.pixels;
          final heights = home.list.heights;

          home.feed.emit(_feed(_rows(10, from, changed)));
          final titles = await home.frames(() => home.titleOf(3));

          expect(titles, _all(title), reason: why);
          var above = 0.0;
          for (final row in changed) {
            final grown = home.list.heights[row] - heights[row];
            expect(grown, isNot(0), reason: '$why: row $row changed');
            if (row < 3) above += grown;
          }
          expect(
            home.page.pixels,
            moreOrLessEquals(offset + above),
            reason: why,
          );
          for (final row in changed.where(home.built.contains)) {
            expect(_cardShape('home-row.$row.0'), _other(from), reason: why);
          }
          await tester.pumpAndSettle();
          expect(home.titleOf(3), moreOrLessEquals(title), reason: why);
        }
      }
    }
  });

  testWidgets("a row whose title lies under a phone's header, which stays at "
      'the top, is out of view: the next one stays as it changes', (
    tester,
  ) async {
    for (final from in RowShape.values) {
      final home = await _pump(tester, _feed(_rows(10, from)));
      final foot = tester
          .renderObject<RenderSliver>(find.byType(PinnedBandSliver))
          .geometry!
          .paintExtent;
      await home.show(3, below: 0);
      expect(home.titleOf(3), inExclusiveRange(0, foot), reason: from.name);
      final title = home.titleOf(4);
      final height = home.list.heights[3];

      home.feed.emit(_feed(_rows(10, from, [3])));

      final titles = await home.frames(() => home.titleOf(4));
      expect(titles, _all(title), reason: from.name);
      expect(home.list.heights[3], isNot(height), reason: from.name);
    }
  });

  testWidgets(
    'with the page at its top a row below the hero that changes moves '
    'nothing',
    (tester) async {
      for (final from in RowShape.values) {
        final home = await _pump(tester, _feed(_rows(6, from)));
        final title = home.titleOf(0);
        home.feed.emit(_feed(_rows(6, from, [0, 1])));
        expect(await home.frames(() => home.titleOf(0)), _all(title));
        expect(home.page.pixels, 0);
        expect(_cardShape('home-row.0.0'), _other(from));
      }
    },
  );

  testWidgets(
    'on a TV the row with focus stays on the keyline, in every frame, '
    'on the same card, as a row above it, it itself, one below it, or two at '
    'once change their shape',
    (tester) async {
      for (final (name, facts) in [('low', tvLowFacts), ('4 GB', tvMidFacts)]) {
        for (final from in RowShape.values) {
          for (final changed in const [
            [1],
            [2],
            [3],
            [0, 2],
            [1, 3],
          ]) {
            final why = 'TV $name, from ${from.name}, rows $changed';
            final home = await _pump(
              tester,
              _feed(_rows(7, from)),
              preset: FormFactorPreset.tv,
              facts: facts,
            );
            await home.walk('DDDRR');
            expectFocus('home-row.2.2');
            expect(home.slotOf(2), moreOrLessEquals(tvPx(96)), reason: why);
            final title = home.titleOf(2);

            home.feed.emit(_feed(_rows(7, from, changed)));
            final seen = await home.frames(
              () => (home.titleOf(2), focusedStopId()),
            );

            expect([for (final (y, _) in seen) y], _all(title), reason: why);
            expect(
              {for (final (_, stop) in seen) stop},
              {'home-row.2.2'},
              reason: why,
            );
            await tester.pumpAndSettle();
            expect(home.slotOf(2), moreOrLessEquals(tvPx(96)), reason: why);
            expect(
              _cardShape('home-row.2.2'),
              changed.contains(2) ? _other(from) : from,
              reason: why,
            );
            // The keys go on from there.
            await home.walk('R');
            expectFocus('home-row.2.3');
            await home.walk('D');
            expect(focusedStopId(), startsWith('home-row.3.'), reason: why);
            expect(home.slotOf(3), moreOrLessEquals(tvPx(96)), reason: why);
          }
        }
      }
    },
  );

  testWidgets('on a TV row 1 with focus is whole in view in either shape as it '
      'changes: by the hero it stays where it is while it has the room, and else '
      'takes the place it has when it was of that shape from the start; below '
      'Continue watching it stays on the keyline', (tester) async {
    for (final (why, watching, down) in [
      ('no Continue watching', const <ContinueWatchingItem>[], 'D'),
      (
        'below Continue watching',
        [continueItem(at: 2), continueItem(at: 1)],
        'DD',
      ),
    ]) {
      for (final facts in [tvLowFacts, tvMidFacts]) {
        for (final from in RowShape.values) {
          Future<_Home> page(List<RowShape> shapes) => _pump(
            tester,
            _feed(shapes),
            preset: FormFactorPreset.tv,
            facts: facts,
            continueWatching: watching,
          );
          final start = await page(_rows(5, _other(from)));
          await start.walk(down);
          expectFocus('home-row.0.0');
          final fresh = start.page.pixels;

          final home = await page(_rows(5, from));
          await home.walk(down);
          expectFocus('home-row.0.0');
          final before = home.page.pixels;
          home.feed.emit(_feed(_rows(5, _other(from))));
          final seen = await home.frames(() => home.page.pixels);

          final what = '$why, ${facts.totalRamMb} MB, from ${from.name}';
          // A row that turns wide is lower than it was, so it has the room.
          final place = from == _posters ? before : fresh;
          expect(home.page.pixels, moreOrLessEquals(place), reason: what);
          // Its place in one frame, or what it had till then: no glide.
          expect(
            seen,
            everyElement(
              anyOf(moreOrLessEquals(before), moreOrLessEquals(place)),
            ),
            reason: what,
          );
          final slot = home.slotOf(0);
          expect(slot, greaterThanOrEqualTo(tvPx(54) - 0.01), reason: what);
          expect(
            slot + home.list.heights[0],
            lessThanOrEqualTo(540 - tvPx(54) + 0.01),
            reason: what,
          );
          expectFocus('home-row.0.0');
          expect(_cardShape('home-row.0.0'), _other(from), reason: what);
          expect(
            (fresh - before).abs() < 0.01,
            watching.isNotEmpty,
            reason:
                '$what: the two shapes have places of their own by the hero',
          );
          // Entered again, it has the place of its shape.
          await home.walk('DU');
          expectFocus('home-row.0.0');
          expect(home.page.pixels, moreOrLessEquals(fresh), reason: what);
        }
      }
    }
  });

  testWidgets('on a TV Down and Up go through rows of both shapes, each on its '
      'place and its remembered card, on TV-low as on 4 GB', (tester) async {
    // Rows enough below the fourth for it to reach the keyline.
    final shapes = [
      _posters,
      _wide,
      _wide,
      _posters,
      _wide,
      _posters,
      _posters,
    ];
    final walks = <List<(String?, double)>>[];
    for (final facts in [tvLowFacts, tvMidFacts]) {
      final home = await _pump(
        tester,
        _feed(shapes),
        preset: FormFactorPreset.tv,
        facts: facts,
      );
      final seen = <(String?, double)>[];
      for (final keys in ['D', 'D', 'RR', 'D', 'R', 'D', 'U', 'U', 'U', 'U']) {
        await home.walk(keys);
        seen.add((focusedStopId(), home.page.pixels));
      }
      expect(
        [for (final (stop, _) in seen) stop],
        [
          'home-row.0.0',
          'home-row.1.0',
          'home-row.1.2',
          'home-row.2.0',
          'home-row.2.1',
          'home-row.3.0',
          'home-row.2.1',
          'home-row.1.2',
          'home-row.0.0',
          'home-hero.art',
        ],
      );
      // From the second row on, the keyline.
      expect(
        [for (final (_, offset) in seen.skip(1).take(7)) offset],
        [
          for (final row in [1, 1, 2, 2, 3, 2, 1])
            moreOrLessEquals(home.slotOf(row) + home.page.pixels - tvPx(96)),
        ],
      );
      expect(seen.last.$2, 0);
      walks.add(seen);
    }
    expect(walks.first, walks.last);
  });

  testWidgets('a Down held on a TV goes on as rows change under it, and ends '
      'where it ends on a Home that had the shapes from the start', (
    tester,
  ) async {
    for (final facts in [tvLowFacts, tvMidFacts]) {
      for (final from in RowShape.values) {
        final to = _rows(9, from, [0, 2, 4]);
        final ends = <(String?, double)>[];
        for (final late in [false, true]) {
          final home = await _pump(
            tester,
            _feed(late ? _rows(9, from) : to),
            preset: FormFactorPreset.tv,
            facts: facts,
          );
          var events = 0;
          await hold(
            tester,
            'D',
            repeats: 5,
            wait: (time) async {
              if (++events == 4) home.feed.emit(_feed(to));
              await tester.pump();
              await tester.pump(time);
            },
          );
          await tester.pumpAndSettle();
          ends.add((focusedStopId(), home.page.pixels));
          expect(home.slotOf(5), moreOrLessEquals(tvPx(96)));
        }
        expect(ends.first.$1, 'home-row.5.0');
        expect(ends.last.$1, ends.first.$1);
        expect(ends.last.$2, moreOrLessEquals(ends.first.$2));
      }
    }
  });

  testWidgets('a card far along the row, and its View all tile, keep focus and '
      'stay whole in view as the row changes', (tester) async {
    for (final from in RowShape.values) {
      for (final (keys, stop, beside) in [
        ('R' * 11, 'home-row.1.11', 'home-row.1.10'),
        ('R' * 20, 'home-row.1.end', 'home-row.1.19'),
      ]) {
        final why = 'from ${from.name}, $stop';
        final home = await _pump(
          tester,
          _feed(_rows(4, from)),
          preset: FormFactorPreset.tv,
          facts: tvLowFacts,
        );
        await home.walk('DD$keys');
        expectFocus(stop);

        home.feed.emit(_feed(_rows(4, from, [1])));
        final seen = await home.frames(focusedStopId);
        await tester.pumpAndSettle();

        expect(seen.toSet(), {stop}, reason: why);
        final rect = FocusManager.instance.primaryFocus!.rect;
        expect(rect.left, greaterThanOrEqualTo(0), reason: why);
        expect(rect.right, lessThanOrEqualTo(960), reason: why);
        expect(_cardShape(beside), _other(from), reason: why);
        await home.walk('L');
        expectFocus(beside);
      }
    }
  });

  testWidgets('with keys on a desktop the row with focus stays, a row in view '
      'above it changing; scrolled out of view by a wheel, it counts no more', (
    tester,
  ) async {
    for (final from in RowShape.values) {
      final why = from.name;
      final home = await _pump(
        tester,
        _feed(_rows(10, from)),
        preset: FormFactorPreset.desktop,
      );
      await home.focus('home-row.3.0');
      await home.show(2);
      final title = home.titleOf(3);
      expect(home.titleOf(2), inInclusiveRange(0, title), reason: why);

      home.feed.emit(_feed(_rows(10, from, [2])));
      expect(
        await home.frames(() => home.titleOf(3)),
        _all(title),
        reason: why,
      );
      await tester.pumpAndSettle();
      expect(home.titleOf(3), moreOrLessEquals(title), reason: why);
      expectFocus('home-row.3.0');

      // The wheel takes the row with focus just out of view, its card still
      // built, and with focus.
      await home.wheel(home.slotOf(4) + 8);
      expect(home.slotOf(4), moreOrLessEquals(-8), reason: why);
      expectFocus('home-row.3.0');
      final looked = home.titleOf(4);
      final offset = home.page.pixels;
      home.feed.emit(_feed(_rows(10, from, [1, 2, 3])));
      expect(
        await home.frames(() => home.titleOf(4)),
        _all(looked),
        reason: why,
      );
      await tester.pumpAndSettle();
      expect(home.titleOf(4), moreOrLessEquals(looked), reason: why);
      expect(home.page.pixels, isNot(moreOrLessEquals(offset)), reason: why);
      expectFocus('home-row.3.0');
    }
  });

  testWidgets("a row that changes during the glide of a key's press leaves the "
      'stop it goes to whole in view, on a desktop as on a TV', (tester) async {
    for (final (preset, facts) in [
      (FormFactorPreset.desktop, homePhoneFacts),
      (FormFactorPreset.tv, tvMidFacts),
    ]) {
      for (final from in RowShape.values) {
        for (final (key, start, stop, changed) in [
          ('R', 'home-row.1.13', 'home-row.1.14', 1),
          // Off a TV a row's heading, a stop of its own, stands over its cards.
          (
            'D',
            'home-row.3.0',
            preset.isTv ? 'home-row.4.0' : 'home-row.4.viewAll',
            2,
          ),
        ]) {
          final why = '${preset.name}, from ${from.name}, to $stop';
          final home = await _pump(
            tester,
            _feed(_rows(8, from)),
            preset: preset,
            facts: facts,
          );
          await home.focus(start);
          await press(tester, key);
          await tester.pump(const Duration(milliseconds: 60));
          expectFocus(stop);
          home.feed.emit(_feed(_rows(8, from, [changed])));
          await tester.pumpAndSettle();
          expectFocus(stop);
          final card = FocusManager.instance.primaryFocus!.rect;
          final size = preset.logicalSize;
          expect(card.left, greaterThanOrEqualTo(0), reason: why);
          expect(card.right, lessThanOrEqualTo(size.width), reason: why);
          expect(card.top, greaterThanOrEqualTo(0), reason: why);
          expect(card.bottom, lessThanOrEqualTo(size.height), reason: why);
        }
      }
    }
  });

  testWidgets('off a TV the first card in view of a row scrolled along stays '
      'the first as the row changes', (tester) async {
    for (final from in RowShape.values) {
      final home = await _pump(tester, _feed(_rows(6, from)));
      await home.show(1);
      Future<double> step() async =>
          tester.getTopLeft(_card('home-row.1.4')).dx -
          tester.getTopLeft(_card('home-row.1.3')).dx;
      _along(tester, 1).jumpTo(400);
      await tester.pumpAndSettle();
      // The card at the row's start, by its place and by how much of it shows.
      final pitch = await step();
      final at = _along(tester, 1).pixels / pitch;

      home.feed.emit(_feed(_rows(6, from, [1])));
      await tester.pump(const Duration(milliseconds: 16));
      final first = _along(tester, 1).pixels / await step();
      await tester.pumpAndSettle();

      expect(_cardShape('home-row.1.3'), _other(from));
      expect(await step(), isNot(moreOrLessEquals(pitch)));
      expect(first, moreOrLessEquals(at, epsilon: 0.01));
      expect(
        _along(tester, 1).pixels / await step(),
        moreOrLessEquals(at, epsilon: 0.01),
      );
    }
  });

  testWidgets('a fling goes on through a row above that changes, and through '
      'the synced row going, with no step longer than the ones before', (
    tester,
  ) async {
    for (final (why, change) in [
      (
        'a row above',
        (_Home home) => home.feed.emit(_feed(_rows(14, _posters, [0]))),
      ),
      (
        'two above',
        (_Home home) => home.feed.emit(_feed(_rows(14, _posters, [0, 1]))),
      ),
      (
        'the synced row goes',
        (_Home home) => home.synced.give(const SyncedSignedOut()),
      ),
      (
        'the synced row goes with a row above',
        (_Home home) => home
          ..synced.give(const SyncedSignedOut())
          ..feed.emit(_feed(_rows(14, _posters, [0]))),
      ),
    ]) {
      final home = await _pump(
        tester,
        _feed(_rows(14, _posters)),
        synced: _synced,
      );
      await home.show(2);
      await tester.fling(find.byType(HomeScreen), const Offset(0, -200), 2500);
      // Where the seventh row lies on screen, a frame at a time.
      final before = await home.frames(() => home.slotOf(6));
      final offset = home.page.pixels;
      change(home);
      final after = await home.frames(() => home.slotOf(6), count: 8);
      final places = [...before, ...after];
      final steps = [
        for (var i = 1; i < places.length; i++) places[i - 1] - places[i],
      ];
      expect(steps, everyElement(greaterThan(0)), reason: why);
      for (var i = 1; i < steps.length; i++) {
        expect(
          steps[i],
          lessThanOrEqualTo(steps[i - 1] + 1),
          reason: '$why: step $i of $steps',
        );
      }
      expect(home.page.pixels, isNot(moreOrLessEquals(offset)), reason: why);
      await tester.pumpAndSettle();
      expect(home.slotOf(6), lessThan(places.last), reason: '$why: it goes on');
    }
  });

  testWidgets('a page held under a finger stays under it as a row above '
      'changes, and goes on with the finger', (tester) async {
    for (final from in RowShape.values) {
      final home = await _pump(tester, _feed(_rows(10, from)));
      await home.show(3);
      final finger = await tester.startGesture(const Offset(200, 500));
      await finger.moveBy(const Offset(0, -30));
      await finger.moveBy(const Offset(0, -20));
      await tester.pump();
      final title = home.titleOf(3);
      expect(title, greaterThan(0), reason: 'the first in view still');

      home.feed.emit(_feed(_rows(10, from, [1])));
      expect(await home.frames(() => home.titleOf(3)), _all(title));
      await finger.moveBy(const Offset(0, -25));
      await tester.pump();
      expect(home.titleOf(3), moreOrLessEquals(title - 25));
      await finger.up();
      await tester.pumpAndSettle();
    }
  });

  testWidgets('a pull at the page\'s top stays as it is as a row changes, and '
      'asks the provider again', (tester) async {
    final home = await _pump(tester, _feed(_rows(6, _posters)));
    final asked = home.feed.holdRefresh();
    final finger = await tester.startGesture(const Offset(200, 300));
    // Past a quarter of the view, from where letting go refreshes.
    for (var step = 0; step < 8; step++) {
      await finger.moveBy(const Offset(0, 40));
      await tester.pump(const Duration(milliseconds: 16));
    }
    final title = home.titleOf(0);

    home.feed.emit(_feed(_rows(6, _posters, [0, 1])));
    expect(await home.frames(() => home.titleOf(0)), _all(title));
    await finger.up();
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(home.feed.calls, contains('refresh'));
    asked.complete();
    await tester.pumpAndSettle();
    expect(home.page.pixels, 0);
    expect(_cardShape('home-row.0.0'), _wide);
  });

  testWidgets('the synced row that goes in the frame a row changes in leaves '
      'what a person looks at', (tester) async {
    for (final (preset, facts) in [
      (FormFactorPreset.phonePortrait, homePhoneFacts),
      (FormFactorPreset.tv, tvLowFacts),
      (FormFactorPreset.tv, tvMidFacts),
    ]) {
      for (final from in RowShape.values) {
        final why = '${preset.name}, ${facts.totalRamMb} MB, ${from.name}';
        final home = await _pump(
          tester,
          _feed(_rows(9, from)),
          preset: preset,
          facts: facts,
          synced: _synced,
        );
        if (preset.isTv) {
          await home.walk('DDDDR');
          expectFocus('home-row.2.1');
        } else {
          await home.show(2);
        }
        final title = home.titleOf(2);

        home
          ..synced.give(const SyncedSignedOut())
          ..feed.emit(_feed(_rows(9, from, [1, 3])));
        expect(
          await home.frames(() => home.titleOf(2)),
          _all(title),
          reason: why,
        );
        await tester.pumpAndSettle();
        expect(home.titleOf(2), moreOrLessEquals(title), reason: why);
        if (preset.isTv) expectFocus('home-row.2.1');
      }
    }
  });

  testWidgets('a row that changes behind its card\'s menu gives focus back to '
      'the card as the menu closes', (tester) async {
    final home = await _pump(
      tester,
      _feed(_rows(6, _posters)),
      preset: FormFactorPreset.tv,
      facts: tvLowFacts,
    );
    await home.walk('DDDRR');
    await hold(tester, 'O', repeats: 14);
    await tester.pumpAndSettle();
    expect(find.text('View details'), findsOneWidget);

    home.feed.emit(_feed(_rows(6, _posters, [1, 2])));
    await tester.pumpAndSettle();
    expect(find.text('View details'), findsOneWidget);
    await press(tester, 'B');
    await tester.pumpAndSettle();
    expectFocus('home-row.2.2');
    expect(_cardShape('home-row.2.2'), _wide);
    expect(home.slotOf(2), moreOrLessEquals(tvPx(96)));
  });

  testWidgets(
    'rows that change while a page covers Home give focus back, as it '
    'closes, to the card or the View all tile it was opened from',
    (tester) async {
      for (final facts in [tvLowFacts, tvMidFacts]) {
        for (final from in RowShape.values) {
          for (final (along, stop) in [
            ('RR', 'home-row.2.2'),
            ('R' * 20, 'home-row.2.end'),
          ]) {
            final why = '${facts.totalRamMb} MB, from ${from.name}, $stop';
            final home = await _pump(
              tester,
              _feed(_rows(6, from)),
              preset: FormFactorPreset.tv,
              facts: facts,
            );
            await home.walk('DDD$along');
            expectFocus(stop);
            final feed = home.feed;
            final navigator = Navigator.of(
              tester.element(find.byType(HomeScreen)),
            );
            unawaited(
              navigator.push(
                PageRouteBuilder<void>(
                  pageBuilder: (_, _, _) =>
                      const Focus(autofocus: true, child: SizedBox.expand()),
                ),
              ),
            );
            await tester.pumpAndSettle();
            expect(find.byType(HomeScreen), findsNothing, reason: why);
            expect(focusedStopId(), isNull, reason: why);

            feed.emit(_feed(_rows(6, from, [1, 2])));
            await tester.pumpAndSettle();
            navigator.pop();
            await tester.pumpAndSettle();

            expect(focusedStopId(), stop, reason: why);
            expect(
              home.list.heights[2],
              isNot(home.list.heights[3]),
              reason: '$why: the row changed',
            );
            expect(home.slotOf(2), moreOrLessEquals(tvPx(96)), reason: why);
            final card = FocusManager.instance.primaryFocus!.rect;
            expect(card.left, greaterThanOrEqualTo(0), reason: why);
            expect(card.right, lessThanOrEqualTo(960), reason: why);
          }
        }
      }
    },
  );

  testWidgets('TV-low builds no row past the view, whatever the shapes and as '
      'they change', (tester) async {
    for (final from in RowShape.values) {
      final home = await _pump(
        tester,
        _feed(_rows(9, from)),
        preset: FormFactorPreset.tv,
        facts: tvLowFacts,
      );
      void check(String why) {
        for (final row in home.built) {
          expect(home.slotOf(row), lessThan(540), reason: '$why: row $row');
          expect(
            home.slotOf(row) + home.list.heights[row],
            greaterThan(0),
            reason: '$why: row $row',
          );
        }
      }

      check('the page as it lands');
      await home.walk('DDD');
      check('on the third row');
      home.feed.emit(_feed(_rows(9, from, [0, 2, 3, 4])));
      await tester.pumpAndSettle();
      check('as rows changed');
      await home.walk('DU');
      check('and after a step on and back');
    }
  });

  testWidgets('right to left a wide row begins at the right, keeps its card as '
      'it changes, and Left goes on along it', (tester) async {
    final home = await _pump(
      tester,
      _feed(_rows(5, _posters)),
      preset: FormFactorPreset.tv,
      facts: tvMidFacts,
      locale: const Locale('ar'),
    );
    await home.walk('DD${'L' * 6}');
    expectFocus('home-row.1.6');
    final title = home.titleOf(1);
    home.feed.emit(_feed(_rows(5, _posters, [0, 1])));
    expect(await home.frames(() => home.titleOf(1)), _all(title));
    await tester.pumpAndSettle();
    expectFocus('home-row.1.6');
    final rect = FocusManager.instance.primaryFocus!.rect;
    expect(rect.left, greaterThanOrEqualTo(0));
    expect(rect.right, lessThanOrEqualTo(960));
    expect(
      tester.getRect(_card('home-row.1.7')).right,
      lessThan(tester.getRect(_card('home-row.1.6')).left),
    );
    await home.walk('L');
    expectFocus('home-row.1.7');
  });

  testWidgets('at 200 % text a wide row holds its title and its cards\' titles '
      'in its own slot', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    for (final (preset, facts) in [
      (FormFactorPreset.phonePortrait, homePhoneFacts),
      (FormFactorPreset.tv, tvLowFacts),
    ]) {
      final home = await _pump(
        tester,
        _feed(_rows(5, _posters)),
        preset: preset,
        facts: facts,
      );
      if (preset.isTv) {
        await home.walk('DD');
      } else {
        await home.show(1);
      }
      home.feed.emit(_feed(_rows(5, _posters, [0, 1])));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: preset.name);
      final slot = tester.getRect(_rail(1));
      expect(slot.height, moreOrLessEquals(home.list.heights[1]));
      final texts = find.descendant(of: _rail(1), matching: find.byType(Text));
      expect(texts, findsWidgets);
      for (final text in texts.evaluate()) {
        final rect = tester.getRect(find.byWidget(text.widget));
        expect(rect.top, greaterThanOrEqualTo(slot.top - 0.01));
        expect(rect.bottom, lessThanOrEqualTo(slot.bottom + 0.01));
      }
      final caption = find.descendant(
        of: _card('home-row.1.0'),
        matching: find.byType(Text),
      );
      expect(caption, findsWidgets, reason: preset.name);
      expect(
        tester.getSize(caption.first).height,
        greaterThan(20),
        reason: '${preset.name}: twice as high',
      );
    }
  });

  testWidgets('a row not judged yet shows posters, asks for its first picture, '
      'and is wide once that says so, with the row looked at where it was', (
    tester,
  ) async {
    for (final (preset, facts) in [
      (FormFactorPreset.phonePortrait, homePhoneFacts),
      (FormFactorPreset.tv, tvLowFacts),
    ]) {
      final pictures = await _pictures(tester, wide: {1, 2});
      final home = await _pump(
        tester,
        _feed(const [null, null, null, null, null, null], items: 6),
        preset: preset,
        facts: facts,
        pictures: pictures,
      );
      final feed = home.feed as _JudgedFeed;
      if (preset.isTv) {
        await press(tester, 'D');
        await tester.pump(const Duration(seconds: 1));
        await press(tester, 'D');
        await tester.pump(const Duration(seconds: 1));
        expectFocus('home-row.1.0');
      } else {
        home.page.jumpTo(home.slotOf(1) - 40);
        await tester.pump();
      }
      expect(_cardShape('home-row.1.0'), _posters, reason: preset.name);
      final title = home.titleOf(1);

      pictures.open.complete();
      await _decode(tester, () => feed.told.length >= 2);
      await _decode(tester, () => _cardShape('home-row.1.0') == _wide);

      expect(feed.told, contains(('Section 2', _wide)), reason: preset.name);
      expect(_cardShape('home-row.1.0'), _wide, reason: preset.name);
      expect(home.titleOf(1), moreOrLessEquals(title), reason: preset.name);
      if (preset.isTv) expectFocus('home-row.1.0');
      // Each row tells once.
      await _decode(tester, () => false);
      expect(
        feed.told.map((told) => told.$1).toSet(),
        hasLength(feed.told.length),
      );
      expect(
        feed.told,
        everyElement(
          predicate<(String, RowShape)>(
            (told) =>
                told.$2 ==
                (const {'Section 2', 'Section 3'}.contains(told.$1)
                    ? _wide
                    : _posters),
          ),
        ),
      );
      await tester.pumpWidget(const SizedBox.shrink());
    }
  });

  testWidgets('a picture that comes while another tab shows changes no row; '
      'the row asks again when Home is back, and the page stays', (
    tester,
  ) async {
    final shown = ValueNotifier(true);
    addTearDown(shown.dispose);
    final pictures = await _pictures(tester, wide: {1});
    final home = await _pump(
      tester,
      _feed(const [null, null, null, null, null, null], items: 6),
      pictures: pictures,
      shown: shown,
    );
    home.page.jumpTo(home.slotOf(2) - 40);
    await tester.pump(const Duration(seconds: 1));
    final title = home.titleOf(2);
    final feed = home.feed as _JudgedFeed;

    shown.value = false;
    await tester.pump();
    pictures.open.complete();
    await _decode(tester, () => false);
    expect(feed.told, isEmpty, reason: 'no row is there to tell');

    shown.value = true;
    await tester.pump();
    expect(home.titleOf(2), moreOrLessEquals(title));
    final titles = <double>[];
    await _decode(tester, () {
      if (_rail(2).evaluate().isNotEmpty) titles.add(home.titleOf(2));
      return feed.told.any((told) => told.$1 == 'Section 2');
    });
    titles.addAll(await home.frames(() => home.titleOf(2)));
    expect(feed.told, contains(('Section 2', _wide)));
    expect(home.list.heights[1], lessThan(home.list.heights[2]));
    expect(titles, _all(title));
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('TV-low decodes and holds no more of ten wide rows than of ten '
      'rows of posters', (tester) async {
    addTearDown(() {
      ArtworkDecodeAudit.recording = false;
      ArtworkDecodeAudit.clear();
    });
    final decoded = <RowShape, int>{};
    final held = <RowShape, int>{};
    for (final shape in RowShape.values) {
      final pictures = await _pictures(
        tester,
        wide: shape == _wide ? {for (var row = 0; row < 10; row++) row} : {},
      );
      pictures.open.complete();
      ArtworkDecodeAudit.clear();
      ArtworkDecodeAudit.recording = true;
      final home = await _pump(
        tester,
        _feed(_rows(10, shape)),
        preset: FormFactorPreset.tv,
        facts: tvLowFacts,
        pictures: pictures,
      );
      // The rows' own pictures, and not the hero's.
      final kind = shape == _wide ? ArtworkKind.card : ArtworkKind.poster;
      Set<String> drawn() => {
        for (final record in ArtworkDecodeAudit.records)
          if (record.kind == kind) record.url,
      };
      for (var row = 0; row < 10; row++) {
        await press(tester, 'D');
        await tester.pump(const Duration(seconds: 1));
        expectFocus('home-row.$row.0');
        // Until a while went by with no picture more.
        var last = -1;
        while (drawn().length != last) {
          last = drawn().length;
          var turns = 0;
          await _decode(tester, () => ++turns > 8);
        }
        expect(home.titleOf(row), greaterThan(0));
      }
      ArtworkDecodeAudit.recording = false;
      var bytes = 0;
      for (final record in ArtworkDecodeAudit.records) {
        if (record.kind != kind) continue;
        bytes += (record.decoded.width * record.decoded.height * 4).round();
      }
      decoded[shape] = bytes;
      held[shape] = PaintingBinding.instance.imageCache.currentSizeBytes;
      debugPrint(
        'ten rows of ${shape.name} walked on TV-low: ${drawn().length} '
        'pictures, ${(bytes / 1024 / 1024).toStringAsFixed(1)} MB decoded, '
        '${(held[shape]! / 1024 / 1024).toStringAsFixed(1)} MB held',
      );
      expect(drawn(), hasLength(greaterThan(40)), reason: shape.name);
      await tester.pumpWidget(const SizedBox.shrink());
    }
    expect(decoded[_wide], lessThanOrEqualTo(decoded[_posters]!));
    expect(held[_wide], lessThanOrEqualTo(held[_posters]!));
  });

  // Home with a wide row second, beside the boards `Home-scrolled`,
  // `Tablet-home`, `Desktop-home-floating-pill` and `TV-home`.
  group('goldens', () {
    // Last in the file: once loaded, the app's fonts stay for its other cases.
    setUpAll(loadAppTestFonts);

    for (final preset in [
      FormFactorPreset.phonePortrait,
      FormFactorPreset.phoneLandscape,
      FormFactorPreset.tabletPortrait,
      FormFactorPreset.desktop,
      FormFactorPreset.tv,
    ]) {
      testWidgets('golden: home wide row, ${preset.name}', (tester) async {
        final home = await _pump(
          tester,
          _feed(const [_posters, _wide, _posters]),
          preset: preset,
          facts: preset.isTv ? tvMidFacts : homePhoneFacts,
        );
        if (preset.isTv) {
          await home.walk('DD');
        } else {
          await home.show(0);
        }
        expect(tester.takeException(), isNull);
        await expectLater(
          find.byType(HomeScreen),
          matchesGoldenFile('goldens/home_wide_row_${preset.name}.png'),
        );
      }, skip: skipGoldens);
    }
  });
}
