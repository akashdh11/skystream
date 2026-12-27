// Plan 3S, Task 3S-1b: Up and Down on a TV through a page whose rows are built
// as they come near the view, which Home and Explore share (`RowWalk`).
// - A row the page hasn't built is brought to where its reveal puts it, in one
//   jump, and entered on its first stop: row 1 with the page scrolled no
//   further than shows it whole, 27 dp in from the view's foot (plan 3S,
//   decision 13), a later row on the browse keyline, 48 dp down.
// - A row that is built is the engine's, and glides.
// - A held key, and presses faster than the frames, count one row each, both
//   ways, past rows that hold no stop, and stop at the last.
// - Any other key drops what waits, and so do rows that go: each press then
//   counts from where focus is, whether the entry waited still or had landed.
// - A list that has only just grown takes a held key to its new rows, and a row
//   that the list never gets asks for no frame after the next one.
// - Rows of other heights, some of them gone, each come to their own place, and
//   row 1 is the first that is there (Task 3S-7).
// - The page can enter a band itself (`enterBand`), and says which row it is on
//   its way to (`enteringBand`).
// Off a TV the engine moves alone, through a row's heading and its cards
// (`rowGroupOf`).
// The pages' own suites have the rule over their rows (`home_return_test`,
// `explore_tv_test`; off a TV `home_keys_test`, `explore_screen_test`).
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nightfall/nightfall.dart'
    show
        DeviceClass,
        FocusEntry,
        FocusGroup,
        FocusGroupKind,
        NfTheme,
        RevealPolicy;
import 'package:sky_test/sky_test.dart';
import 'package:skystream/common/widgets/lazy_fixed_extent_list.dart';
import 'package:skystream/common/widgets/row_list.dart';
import 'package:skystream/common/widgets/row_walk.dart';

import '../../support/app_golden.dart';

/// The page's top band, and its rows, each this high.
const double _topExtent = 300;
const double _rowExtent = 250;

/// The top band's number: the rows follow it from 0.
const int _top = -1;

/// A TV's page: a band with one stop, then [rows] rows of two stops, those of
/// [bare] with none. [lazy] is TV-low's page, which builds nothing past its
/// view; without it the page builds a row's length past it. With [heights] each
/// row is as high as it says, in a [SliverRowList], and those 0 high are gone.
/// [known] is how many rows the page's state has while its list has [rows]: a
/// change is in the state a frame before it is in the list.
class _Page extends StatefulWidget {
  const _Page({
    required this.lazy,
    this.rows = 12,
    this.known,
    this.bare = const {},
    this.heights,
  });

  final bool lazy;
  final int rows;
  final int? known;
  final Set<int> bare;
  final List<double>? heights;

  @override
  State<_Page> createState() => _PageState();
}

class _PageState extends State<_Page> with RowWalk {
  final GlobalKey _list = GlobalKey();

  @override
  int? bandAfter(int from, int step) {
    for (
      var band = from + step;
      band >= _top && band < (widget.known ?? widget.rows);
      band += step
    ) {
      if (!widget.bare.contains(band)) return band;
    }
    return null;
  }

  /// The page's row 1: the first that is there.
  int get _rowOne => widget.heights?.indexWhere((height) => height > 0) ?? 0;

  @override
  WalkedRow? rowAt(int band) => band == _top
      ? null
      : (id: 'row.$band', list: _list, index: band, rowOne: band == _rowOne);

  @override
  String groupAt(int band) => 'top';

  Widget _band(int band, {required String id, required List<String> stops}) =>
      Focus(
        canRequestFocus: false,
        skipTraversal: true,
        includeSemantics: false,
        onKeyEvent: (_, event) => walk(event, from: band),
        child: FocusGroup(
          id: id,
          kind: FocusGroupKind.band,
          entry: FocusEntry.first,
          bandReveal: band == _top
              ? const RevealPolicy.pageStart()
              : rowRevealOf(rowOne: band == _rowOne),
          child: Row(children: [for (final stop in stops) TestStop(stop)]),
        ),
      );

  Widget _row(BuildContext context, int index) => _band(
    index,
    id: 'row.$index.band',
    stops: widget.bare.contains(index)
        ? const []
        : ['row.$index.0', 'row.$index.1'],
  );

  @override
  Widget build(BuildContext context) {
    final rows = SliverChildBuilderDelegate(
      _row,
      childCount: widget.rows,
      addAutomaticKeepAlives: false,
    );
    return CustomScrollView(
      scrollCacheExtent: ScrollCacheExtent.pixels(widget.lazy ? 0 : _rowExtent),
      slivers: [
        SliverToBoxAdapter(
          child: SizedBox(
            height: _topExtent,
            child: _band(_top, id: 'top', stops: const ['top.0']),
          ),
        ),
        if (widget.heights case final heights?)
          SliverRowList(key: _list, heights: heights, itemBuilder: _row)
        else
          widget.lazy
              ? LazyFixedExtentList(
                  key: _list,
                  delegate: rows,
                  itemExtent: _rowExtent,
                )
              : SliverFixedExtentList(
                  key: _list,
                  delegate: rows,
                  itemExtent: _rowExtent,
                ),
      ],
    );
  }
}

/// Pumps [page] on a TV, 960 by 540, with focus on [stop].
Future<ScrollPosition> _pump(
  WidgetTester tester,
  _Page page, {
  String stop = 'row.0.0',
}) async {
  await pumpAppScreen(
    tester,
    KeyedSubtree(key: UniqueKey(), child: page),
    preset: FormFactorPreset.tv,
  );
  stopNode(stop)!.requestFocus();
  await tester.pumpAndSettle();
  expectFocus(stop);
  return tester.state<ScrollableState>(find.byType(Scrollable)).position;
}

/// Pumps the page [page] gives, on a TV with focus on [stop], so that a case can
/// change its rows under the focus.
Future<ScrollPosition> _pumpChanging(
  WidgetTester tester,
  ValueNotifier<_Page> page, {
  String stop = 'row.0.0',
}) async {
  addTearDown(page.dispose);
  await pumpAppScreen(
    tester,
    ValueListenableBuilder<_Page>(
      valueListenable: page,
      builder: (context, page, _) => page,
    ),
    preset: FormFactorPreset.tv,
  );
  stopNode(stop)!.requestFocus();
  await tester.pumpAndSettle();
  expectFocus(stop);
  return tester.state<ScrollableState>(find.byType(Scrollable)).position;
}

/// Presses Up and Down, and expects each to move focus one band along [bands],
/// the first stop of each, from wherever it is.
Future<void> _expectEachPressMoves(
  WidgetTester tester,
  List<String> bands,
) async {
  var at = bands.indexOf(focusedStopId() ?? '');
  expect(at, isNonNegative, reason: 'focus is on ${focusedStopId()}');
  for (final (index, key) in 'UUUDDDUDUU'.split('').indexed) {
    await press(tester, key);
    await tester.pumpAndSettle();
    at = (at + (key == 'U' ? -1 : 1)).clamp(0, bands.length - 1);
    expect(focusedStopId(), bands[at], reason: 'press ${index + 1}, $key');
  }
}

/// Where the page stands with row [row] on the browse keyline.
double _onKeyline(int row) => _topExtent + row * _rowExtent - 48;

/// Where the page stands with its row 1, as high as the others, 27 dp in from
/// the foot of a TV's view, 540 dp high.
const double _onRowOne = _topExtent + _rowExtent + 27 - 540;

/// Presses [keys] with no frame between them, as on a device that draws none
/// in time, and then draws what is due.
Future<void> _rush(WidgetTester tester, String keys) async {
  for (final key in keys.split('')) {
    await hold(tester, key, repeats: 0, wait: (_) async {});
  }
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(loadAppTestFonts);

  testWidgets(
    'a row that is not built comes to its place in one jump and takes focus, and a row that is built is the engine\'s, which glides',
    (tester) async {
      final page = await _pump(tester, const _Page(lazy: true));
      expect(find.byKey(TestStop.boxKey('row.1.0')), findsNothing);
      final offsets = recordOffsets(page);
      await press(tester, 'D');
      expectFocus('row.1.0');
      expect(offsets, [_onKeyline(1)]);

      // Row 2 is in the view now, so the way there is a glide.
      offsets.clear();
      await press(tester, 'D');
      await tester.pumpAndSettle();
      expectFocus('row.2.0');
      expect(offsets.length, greaterThan(1));
      expect(offsets.last, _onKeyline(2));
    },
  );

  testWidgets('up into row 1 when it is not built shows it whole, and no more '
      'of the page than that', (tester) async {
    final page = await _pump(tester, const _Page(lazy: true, bare: {1}));
    await press(tester, 'D');
    expectFocus('row.2.0');
    expect(find.byKey(TestStop.boxKey('row.0.0')), findsNothing);
    final offsets = recordOffsets(page);
    await press(tester, 'U');
    expectFocus('row.0.0');
    expect(offsets, [_onRowOne]);
    await tester.pumpAndSettle();
    expect(offsets, [_onRowOne], reason: 'the entry moves nothing more');
  });

  testWidgets('rows of other heights, some of them gone, each come to their '
      'own place', (tester) async {
    const heights = <double>[0, 236, 0, 250, 266, 0, 236, 250, 250, 250];
    double onKeyline(int row) =>
        heights.take(row).fold(_topExtent, (top, height) => top + height) - 48;
    final page = await _pump(
      tester,
      const _Page(lazy: true, bare: {0, 2, 5}, heights: heights),
      stop: 'top.0',
    );
    await press(tester, 'D');
    await tester.pumpAndSettle();
    expectFocus('row.1.0');
    const onRowOne = _topExtent + 236 + 27 - 540;
    expect(page.pixels, onRowOne, reason: 'row 1 is the first that is there');
    // Rows 3, 4, 6 and 7, in one frame.
    await _rush(tester, 'DDDD');
    expectFocus('row.7.0');
    expect(page.pixels, onKeyline(7));
    await _rush(tester, 'UU');
    expectFocus('row.4.0');
    expect(page.pixels, onKeyline(4));
    await _rush(tester, 'UU');
    expectFocus('row.1.0');
    expect(page.pixels, onRowOne);
  });

  testWidgets('the page can enter a band itself, built or not, and says which '
      'row it is on its way to', (tester) async {
    final page = await _pump(tester, const _Page(lazy: true));
    final state = tester.state<_PageState>(find.byType(_Page));
    expect(state.enteringBand, isNull);
    state.enterBand(6);
    expect(state.enteringBand, 6);
    expect(page.pixels, _onKeyline(6), reason: 'at once');
    // The stop with focus goes with its row, and the recovery takes the next one
    // up, and its reveal, before the entry lands: all within one frame, so that
    // no frame draws the page anywhere else.
    await tester.pump();
    expectFocus('row.6.0');
    expect(page.pixels, _onKeyline(6), reason: 'in one jump');
    expect(state.enteringBand, isNull, reason: 'it is there');
    final offsets = recordOffsets(page);
    await tester.pumpAndSettle();
    expect(offsets, isEmpty, reason: 'and nothing moves after it');
    // Row 8 is built, in part.
    expect(find.byKey(TestStop.boxKey('row.7.0')), findsOneWidget);
    state.enterBand(7);
    await tester.pumpAndSettle();
    expectFocus('row.7.0');
    expect(page.pixels, _onKeyline(7));
    // And the band that is no row.
    state.enterBand(_top);
    expect(state.enteringBand, isNull);
    await tester.pumpAndSettle();
    expectFocus('top.0');
    expect(page.pixels, 0);
  });

  for (final lazy in [true, false]) {
    final device = lazy ? 'TV-low' : 'a 4 GB TV';

    testWidgets('$device: presses with no frame between them count one each', (
      tester,
    ) async {
      final page = await _pump(tester, _Page(lazy: lazy), stop: 'top.0');
      await _rush(tester, 'DDDDD');
      expectFocus('row.4.0');
      expect(page.pixels, _onKeyline(4));
      await _rush(tester, 'UUU');
      expectFocus('row.1.0');
      expect(page.pixels, _onKeyline(1));
      // There and back within one frame.
      await _rush(tester, 'DDDUDDU');
      expectFocus('row.4.0');
      expect(page.pixels, _onKeyline(4));
    });

    testWidgets(
      '$device: a key held down with no frame between its repeats counts each, past rows with no stop, and stops at the last',
      (tester) async {
        final page = await _pump(
          tester,
          _Page(lazy: lazy, rows: 9, bare: const {2, 3, 6}),
        );
        await hold(tester, 'D', repeats: 3, wait: (_) async {});
        await tester.pumpAndSettle();
        // Rows 2, 5, 6 and 8.
        expectFocus('row.7.0');
        expect(page.pixels, _onKeyline(7));
        await hold(tester, 'D', repeats: 5, wait: (_) async {});
        await tester.pumpAndSettle();
        expectFocus('row.8.0');
        expect(page.pixels, page.maxScrollExtent);
      },
    );
  }

  testWidgets('a row that the list has yet to get is entered once it has it, '
      'and one that never comes asks for no more frames', (tester) async {
    for (final comes in [true, false]) {
      final page = ValueNotifier(const _Page(lazy: true, rows: 3, known: 12));
      final position = await _pumpChanging(tester, page);
      tester.state<_PageState>(find.byType(_Page)).enterBand(7);
      if (comes) page.value = const _Page(lazy: true);
      await tester.pumpAndSettle();
      if (comes) {
        expectFocus('row.7.0');
        expect(position.pixels, _onKeyline(7));
      } else {
        expect(position.pixels, position.maxScrollExtent, reason: 'the end');
        expect(focusedStopId(), startsWith('row.'), reason: 'on a row there');
      }
    }
  });

  for (final landed in [false, true]) {
    final when = landed ? 'after it was entered' : 'while its entry waits';

    testWidgets('a row that goes $when leaves no press dead', (tester) async {
      final page = ValueNotifier(const _Page(lazy: true));
      await _pumpChanging(tester, page);
      // To row 8, which the first jump of the run would have built.
      for (var i = 0; i < 7; i++) {
        await hold(tester, 'D', repeats: 0, wait: (_) async {});
      }
      if (landed) {
        await tester.pumpAndSettle();
        expectFocus('row.7.0');
      }
      page.value = const _Page(lazy: true, rows: 3);
      await tester.pumpAndSettle();
      await _expectEachPressMoves(tester, [
        'top.0',
        'row.0.0',
        'row.1.0',
        'row.2.0',
      ]);
    });
  }

  testWidgets('a row that keeps no stop once it was entered leaves no press '
      'dead', (tester) async {
    final page = ValueNotifier(const _Page(lazy: true, rows: 5));
    await _pumpChanging(tester, page);
    await press(tester, 'D');
    expectFocus('row.1.0');
    page.value = const _Page(lazy: true, rows: 5, bare: {1});
    await tester.pumpAndSettle();
    expectFocus('row.2.0');
    await press(tester, 'D');
    await tester.pumpAndSettle();
    expectFocus('row.3.0');
  });

  testWidgets('a key held as the rows replace a shorter list reaches the row '
      'it counts to', (tester) async {
    // The list only grows past the view, so nothing lays it out again, and the
    // page's end is still the short list's.
    final page = ValueNotifier(const _Page(lazy: true, rows: 3));
    final position = await _pumpChanging(tester, page, stop: 'top.0');
    page.value = const _Page(lazy: true);
    await tester.pump();
    await _rush(tester, 'DDDDDDDD');
    expectFocus('row.7.0');
    expect(position.pixels, _onKeyline(7));
  });

  testWidgets('an OK drops the row that waits, and an arrow with a modifier '
      'steers nothing', (tester) async {
    final page = await _pump(tester, const _Page(lazy: true));
    // Down from row 1 again, not from the row 2 that waited.
    await _rush(tester, 'DOD');
    expectFocus('row.1.0');

    final place = page.pixels;
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await _rush(tester, 'DD');
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    expectFocus('row.1.0');
    expect(page.pixels, place);
  });

  testWidgets(
    "a row's band is a list entered at what lies nearest, and on a TV "
    'a band entered on its first stop',
    (tester) async {
      final groups = <DeviceClass, ({FocusGroupKind kind, FocusEntry entry})>{};
      for (final device in DeviceClass.values) {
        await tester.pumpWidget(
          Theme(
            data: NfTheme.build(device: device),
            child: Builder(
              builder: (context) {
                groups[device] = rowGroupOf(context);
                return const SizedBox();
              },
            ),
          ),
        );
      }
      const asItLooks = (kind: FocusGroupKind.list, entry: FocusEntry.nearest);
      expect(groups, {
        DeviceClass.phone: asItLooks,
        DeviceClass.tablet: asItLooks,
        DeviceClass.desktop: asItLooks,
        DeviceClass.tv: (kind: FocusGroupKind.band, entry: FocusEntry.first),
      });
    },
  );
}
