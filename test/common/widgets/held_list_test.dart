// Plan 4A (Task 4A-3a, 4A-R2): a list of rows as high as they want to be, which
// opens on one of them and keeps still what a person looks at. The rows here are
// plain boxes; the links' own are tested in `test/common/sources/`.
import 'dart:math' as math;

import 'package:flutter/gestures.dart' show PointerScrollEvent;
import 'package:flutter/rendering.dart'
    show RenderAbstractViewport, SliverMultiBoxAdaptorParentData;
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart'
    show FocusEngine, FocusMemory, NfInteractionKind, NfInteractive;
import 'package:sky_test/sky_test.dart'
    show FormFactorPreset, TestStop, expectFocus, focusedStopId, hold, press;
import 'package:skystream/common/widgets/held_list.dart';

import '../../support/app_golden.dart';

/// A row: a box as high as it says.
typedef _Box = ({int id, double height});

/// The boxes from [from] up to [to], which is left out, of uneven heights.
List<_Box> _boxes(int from, int to) => [
  for (var id = from; id < to; id++) (id: id, height: 48.0 + id * 17 % 50),
];

/// [rows], some of them higher [by] so much.
List<_Box> _grown(List<_Box> rows, Map<int, double> by) => [
  for (final (:id, :height) in rows) (id: id, height: height + (by[id] ?? 0)),
];

const double _gap = 6;
const double _edge = 12;
const EdgeInsets _padding = EdgeInsets.fromLTRB(4, 8, 4, 10);

/// A stop over a [HeldList], whose inputs a test changes with [_PageState.show].
class _Page extends StatefulWidget {
  const _Page({
    super.key,
    required this.rows,
    this.opensOn,
    this.leading = const [],
    this.height = 500,
    this.autofocus = true,
  });

  final List<_Box> rows;
  final int? opensOn;
  final List<Widget> leading;
  final double height;
  final bool autofocus;

  @override
  State<_Page> createState() => _PageState();
}

class _PageState extends State<_Page> {
  late List<_Box> rows = widget.rows;
  late List<Widget> leading = widget.leading;
  late double height = widget.height;

  /// Another number is another list, in the place and under the id of the last.
  int list = 0;

  final List<int> picks = [];

  /// The rows that were drawn, once for each time.
  final List<int> drawn = [];

  void show(VoidCallback change) => setState(change);

  /// Puts the focus on [stop], the one over the list where none is named.
  void leave([String stop = 'header']) =>
      FocusEngine.of(context).focusStop(FocusMemory.routeKeyOf(context), stop);

  Widget _draw(_Box row, HeldHandles handles) {
    drawn.add(row.id);
    return NfInteractive(
      kind: NfInteractionKind.row,
      shape: const RoundedRectangleBorder(),
      stopId: handles.stopId,
      focusNode: handles.node,
      autofocus: handles.autofocus,
      onTap: handles.onPress,
      builder: (context, state) => SizedBox(
        key: ValueKey('box ${row.id}'),
        height: row.height,
        child: Text('${row.id}'),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const TestStop('header', size: Size(100, 30)),
      SizedBox(
        width: 300,
        height: height,
        child: HeldList<_Box>(
          key: ValueKey(list),
          id: 'list',
          rows: rows,
          keyOf: (row) => row.id,
          draw: _draw,
          onPick: (row) => picks.add(row.id),
          leading: leading,
          opensOn: widget.opensOn,
          autofocus: widget.autofocus,
          gap: _gap,
          edge: _edge,
          padding: _padding,
        ),
      ),
    ],
  );
}

/// Pumps [page] on [preset], one frame.
Future<_PageState> _pump(
  WidgetTester tester,
  _Page page, {
  FormFactorPreset preset = FormFactorPreset.tv,
  bool reduceMotion = false,
}) async {
  final key = GlobalKey<_PageState>();
  await pumpAppScreen(
    tester,
    _Page(
      key: key,
      rows: page.rows,
      opensOn: page.opensOn,
      leading: page.leading,
      height: page.height,
      autofocus: page.autofocus,
    ),
    preset: preset,
    reduceMotion: reduceMotion,
  );
  return key.currentState!;
}

/// Changes [page] and draws the one frame that shows it.
Future<void> _change(
  WidgetTester tester,
  _PageState page,
  VoidCallback change,
) async {
  page.show(change);
  await tester.pump();
}

final Finder _list = find.byType(HeldList<_Box>);

Finder _box(int id) => find.byKey(ValueKey('box $id'));

/// Where the row [id] starts and ends in the list's view: on the screen, but
/// for the stretch that Android draws while a finger pulls at a list's end.
({double top, double bottom}) _placeOf(WidgetTester tester, int id) {
  final row = tester.renderObject<RenderBox>(_box(id));
  final view = RenderAbstractViewport.of(row);
  final top = row.localToGlobal(Offset.zero, ancestor: view).dy;
  return (top: top, bottom: top + row.size.height);
}

double _topOf(WidgetTester tester, int id) => _placeOf(tester, id).top;

/// Whether [row] is only kept, because it has the focus: it has no place then.
bool _isKept(Element row) {
  var at = row.renderObject;
  while (at != null && at.parentData is! SliverMultiBoxAdaptorParentData) {
    at = at.parent;
  }
  return (at?.parentData as SliverMultiBoxAdaptorParentData?)?.keptAlive ??
      false;
}

/// The rows that are laid out, from top to bottom, with their places.
List<({int id, double top, double bottom})> _laidOut(WidgetTester tester) => [
  for (final element in find.byType(SizedBox).evaluate())
    if (element.widget.key case ValueKey<String>(:final value)
        when value.startsWith('box ') && !_isKept(element))
      () {
        final id = int.parse(value.substring(4));
        final (:top, :bottom) = _placeOf(tester, id);
        return (id: id, top: top, bottom: bottom);
      }(),
];

ScrollPosition _scroll(WidgetTester tester) => tester
    .state<ScrollableState>(
      find.descendant(of: _list, matching: find.byType(Scrollable)),
    )
    .position;

/// The same place on the screen.
Matcher _at(double place) => moreOrLessEquals(place, epsilon: 0.01);

/// Fails unless the rows that are laid out are the list's own, one under the
/// other as they come there, and the first and last of all are where the list
/// begins and ends.
void _expectSound(
  WidgetTester tester,
  _PageState page, {
  double over = 0,
  String? reason,
}) {
  final laid = _laidOut(tester);
  final ids = [for (final row in page.rows) row.id];
  final from = ids.indexOf(laid.first.id);
  expect(
    [for (final row in laid) row.id],
    [for (var i = from; i < from + laid.length; i++) ids[i]],
    reason: reason,
  );
  for (var i = 1; i < laid.length; i++) {
    expect(laid[i].top, _at(laid[i - 1].bottom + _gap), reason: reason);
  }
  final position = _scroll(tester);
  if (from == 0) {
    expect(
      laid.first.top,
      _at(_padding.top + over - position.pixels),
      reason: reason,
    );
  }
  if (laid.last.id == ids.last) {
    final end = laid.last.bottom + _gap + _padding.bottom;
    expect(
      end,
      // A list that fits ends where its rows do.
      position.maxScrollExtent > 0
          ? _at(position.viewportDimension + position.extentAfter)
          : lessThan(position.viewportDimension + 0.01),
      reason: reason,
    );
  }
}

/// Fails unless nothing is under way: one more frame comes at the most, which
/// Flutter asks for itself once a list's extents have changed, for a screen
/// reader, and it moves nothing.
Future<void> _expectRest(WidgetTester tester, {String? reason}) async {
  final before = _laidOut(tester);
  await tester.pump();
  expect(tester.binding.hasScheduledFrame, isFalse, reason: reason);
  expect(_laidOut(tester), before, reason: reason);
}

/// Fails unless the row [id] has the focus and shows whole.
void _expectWhole(WidgetTester tester, int id) {
  expectFocus('list.$id');
  final (:top, :bottom) = _placeOf(tester, id);
  expect(top, greaterThan(-0.01));
  expect(bottom, lessThan(tester.getSize(_list).height + 0.01));
}

void main() {
  setUpAll(loadAppTestFonts);

  group('it opens', () {
    testWidgets('on the row it is given, in the middle and with the focus, and '
        'builds none on the way there', (tester) async {
      final page = await _pump(
        tester,
        _Page(rows: _boxes(0, 300), opensOn: 120),
      );
      final (:top, :bottom) = _placeOf(tester, 120);
      expect((top + bottom + _gap) / 2, _at(250));
      expect(page.drawn, everyElement(inInclusiveRange(108, 132)));
      expect(page.drawn.toSet(), hasLength(page.drawn.length));
      _expectSound(tester, page);

      final drawn = page.drawn.length;
      await tester.pumpAndSettle();
      _expectWhole(tester, 120);
      expect(_topOf(tester, 120), top);
      expect(page.drawn, hasLength(drawn));
    });

    testWidgets('as near to the middle as its ends let it', (tester) async {
      var page = await _pump(tester, _Page(rows: _boxes(0, 100), opensOn: 1));
      expect(_scroll(tester).pixels, 0);
      _expectSound(tester, page);
      page = await _pump(tester, _Page(rows: _boxes(0, 100), opensOn: 98));
      expect(_scroll(tester).extentAfter, _at(0));
      _expectSound(tester, page);
      await tester.pumpAndSettle();
      expect(_scroll(tester).extentAfter, _at(0), reason: 'nothing springs');

      for (final at in [0, 2, 4]) {
        page = await _pump(
          tester,
          _Page(
            rows: _boxes(0, 5),
            opensOn: at,
            leading: const [SizedBox(height: 40)],
          ),
        );
        expect(_scroll(tester).pixels, 0, reason: 'all of it shows');
        _expectSound(tester, page, over: 40);
        await tester.pump();
        expectFocus('list.$at');
      }
    });

    testWidgets('on the first row where it is given none, or one it doesn\'t '
        'have, with as much of what is over it as there is room for', (
      tester,
    ) async {
      for (final (at, over) in [(null, 0.0), (999, 300.0), (null, 900.0)]) {
        final page = await _pump(
          tester,
          _Page(
            rows: _boxes(0, 50),
            opensOn: at,
            leading: [SizedBox(height: over)],
          ),
        );
        final bottom = _placeOf(tester, 0).bottom;
        if (over < 400) {
          expect(_scroll(tester).pixels, 0);
        } else {
          expect(bottom, _at(500 - _gap - _gap - _edge));
        }
        await tester.pumpAndSettle();
        _expectWhole(tester, 0);
        expect(_placeOf(tester, 0).bottom, bottom, reason: '$over over it');
        _expectSound(tester, page, over: over);
      }
    });

    testWidgets('once its view has a height', (tester) async {
      final page = await _pump(
        tester,
        _Page(rows: _boxes(0, 100), opensOn: 40, height: 0),
      );
      await _change(tester, page, () => page.height = 500);
      final (:top, :bottom) = _placeOf(tester, 40);
      expect((top + bottom + _gap) / 2, _at(250));
      await tester.pump();
      _expectWhole(tester, 40);
    });

    testWidgets('again when it was empty meanwhile, and leaves the focus where '
        'that went', (tester) async {
      final page = await _pump(
        tester,
        _Page(rows: _boxes(0, 100), opensOn: 40),
      );
      await tester.pump();
      await press(tester, 'D D');
      expectFocus('list.42');
      await _change(tester, page, () => page.rows = const []);
      await tester.pumpAndSettle();
      expectFocus('header');
      await _change(tester, page, () => page.rows = _boxes(0, 90));
      final (:top, :bottom) = _placeOf(tester, 40);
      expect((top + bottom + _gap) / 2, _at(250));
      _expectSound(tester, page);
      await tester.pumpAndSettle();
      expectFocus('header');
      await press(tester, 'D');
      _expectWhole(tester, 40);
      expect(_topOf(tester, 40), top);
    });

    testWidgets('but not while the focus is on something over the rows, which '
        'stays in sight', (tester) async {
      const over = [TestStop('over', size: Size(80, 30)), SizedBox(height: 40)];
      final page = await _pump(
        tester,
        const _Page(rows: [], opensOn: 30, leading: over),
      );
      page.leave('over');
      await tester.pump();
      for (final rows in [_boxes(0, 60), const <_Box>[], _boxes(0, 50)]) {
        await _change(tester, page, () => page.rows = rows);
        await tester.pumpAndSettle();
        expectFocus('over');
        expect(_scroll(tester).pixels, 0);
      }
      // From there it goes on as anywhere, and comes to that row from outside.
      page.leave();
      await tester.pump();
      await press(tester, 'D');
      await tester.pumpAndSettle();
      _expectWhole(tester, 30);
    });
  });

  group('it keeps still', () {
    testWidgets('the row with the focus, whatever changes round it', (
      tester,
    ) async {
      final page = await _pump(
        tester,
        _Page(rows: _boxes(0, 100), opensOn: 40),
      );
      await tester.pump();
      final top = _topOf(tester, 40);
      var over = 0.0;
      for (final (what, change) in <(String, VoidCallback)>[
        (
          'the one over it grows',
          () => page.rows = _grown(page.rows, {39: 70}),
        ),
        ('it shrinks', () => page.rows = _grown(page.rows, {39: -90, 38: -40})),
        ('one out of sight', () => page.rows = _grown(page.rows, {33: 300})),
        ('one that isn\'t built', () => page.rows = _grown(page.rows, {3: 80})),
        ('those under it', () => page.rows = _grown(page.rows, {41: 40})),
        (
          'some come over it',
          () => page.rows = [
            ...page.rows.take(39),
            ..._boxes(200, 204),
            ...page.rows.skip(39),
          ],
        ),
        (
          'some come at the start',
          () => page.rows = [..._boxes(300, 340), ...page.rows],
        ),
        (
          'some go',
          () => page.rows = [
            for (final row in page.rows)
              if (row.id == 40 || row.id.isEven) row,
          ],
        ),
        (
          'what is over them all grows',
          () => page.leading = [SizedBox(height: over = 260)],
        ),
        ('it goes', () => page.leading = [SizedBox(height: over = 0)]),
      ]) {
        await _change(tester, page, change);
        expectFocus('list.40');
        expect(_topOf(tester, 40), _at(top), reason: what);
        _expectSound(tester, page, over: over, reason: what);
        await _expectRest(tester, reason: what);
      }

      // The first rows are not where they were guessed to be: the list finds
      // its start all the same.
      while (focusedStopId() != 'list.300') {
        await press(tester, 'U', between: const Duration(milliseconds: 300));
        _expectSound(tester, page, over: over);
      }
      await tester.pumpAndSettle();
      expect(_scroll(tester).pixels, 0);
      _expectWhole(tester, 300);
    });

    testWidgets('that row whole, also as it grows or the view gets lower, and '
        'where it is too high for the view, its start', (tester) async {
      final page = await _pump(
        tester,
        _Page(rows: _boxes(0, 100), opensOn: 99),
      );
      await tester.pump();
      await _change(
        tester,
        page,
        () => page.rows = _grown(page.rows, {99: 200}),
      );
      _expectWhole(tester, 99);
      await _change(tester, page, () => page.height = 300);
      _expectWhole(tester, 99);
      _expectSound(tester, page);
      await _change(
        tester,
        page,
        () => page.rows = _grown(page.rows, {99: 200}),
      );
      expect(_topOf(tester, 99), _at(0));
      await tester.pumpAndSettle();
      expect(_topOf(tester, 99), _at(0));
    });

    testWidgets('with no room left under it, the end of the list', (
      tester,
    ) async {
      final page = await _pump(
        tester,
        _Page(rows: _boxes(0, 100), opensOn: 40),
      );
      await tester.pump();
      await _change(tester, page, () => page.rows = _boxes(0, 42));
      _expectWhole(tester, 40);
      expect(_scroll(tester).extentAfter, _at(0));
      _expectSound(tester, page);
      await _expectRest(tester);

      // Nor is there any where so many come in over it that a list that had
      // nothing to scroll ends higher than its view.
      final few = await _pump(tester, _Page(rows: _boxes(0, 4), opensOn: 1));
      await tester.pump();
      expect(_scroll(tester).maxScrollExtent, 0);
      await _change(
        tester,
        few,
        () => few.rows = [..._boxes(100, 109), ...few.rows],
      );
      _expectWhole(tester, 1);
      expect(_scroll(tester).pixels, _at(_scroll(tester).maxScrollExtent));
      _expectSound(tester, few);
      await _expectRest(tester);
    });

    testWidgets('nor while it glides to the row with the focus', (
      tester,
    ) async {
      for (final wait in const [0, 48, 96, 144, 192]) {
        final page = await _pump(
          tester,
          _Page(rows: _boxes(0, 40), opensOn: 20),
        );
        await tester.pump();
        final scrolling = _scroll(tester).isScrollingNotifier;
        for (var i = 0; i < 9 && !scrolling.value; i++) {
          await tester.pump(const Duration(milliseconds: 300));
          await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
          await tester.pump();
        }
        expect(scrolling.value, isTrue, reason: 'it glides');
        await tester.pump(Duration(milliseconds: wait));
        final lit = int.parse(focusedStopId()!.split('.').last);
        await _change(tester, page, () => page.rows = _boxes(0, lit + 1));
        for (var frame = 0; frame < 20; frame++) {
          _expectSound(tester, page, reason: '$wait ms, frame $frame');
          await tester.pump(const Duration(milliseconds: 16));
        }
        expect(_scroll(tester).isScrollingNotifier.value, isFalse);
        expect(_scroll(tester).outOfRange, isFalse, reason: '$wait ms');
        _expectWhole(tester, lit);
      }
    });

    testWidgets('the first row that starts in the view, once a finger has '
        'scrolled the list', (tester) async {
      final page = await _pump(
        tester,
        _Page(rows: _boxes(0, 100), opensOn: 40),
        preset: FormFactorPreset.phonePortrait,
      );
      await tester.drag(_list, const Offset(0, -333));
      await tester.pumpAndSettle();
      final first = _laidOut(tester).firstWhere((row) => row.top >= 0);
      expect(first.id, greaterThan(40));
      for (final change in <VoidCallback>[
        () => page.rows = _grown(page.rows, {
          first.id - 1: 90,
          first.id - 2: -30,
        }),
        () => page.rows = [
          for (final row in page.rows)
            if (row.id != first.id - 1) row,
        ],
        () => page.rows = [..._boxes(200, 230), ...page.rows],
        () => page.leading = const [SizedBox(height: 90)],
        () => page.rows = _grown(page.rows, {first.id + 1: 90}),
      ]) {
        await _change(tester, page, change);
        expect(_topOf(tester, first.id), _at(first.top));
        await _expectRest(tester);
      }
    });

    testWidgets('what is over the rows, while some of that shows', (
      tester,
    ) async {
      final page = await _pump(
        tester,
        _Page(rows: _boxes(0, 50), leading: const [SizedBox(height: 100)]),
        preset: FormFactorPreset.phonePortrait,
      );
      Future<void> over(double height) => _change(
        tester,
        page,
        () => page.leading = [SizedBox(height: height)],
      );
      await over(160);
      expect(_scroll(tester).pixels, 0);
      await _change(
        tester,
        page,
        () => page.rows = [..._boxes(200, 202), ...page.rows],
      );
      expect(_scroll(tester).pixels, 0, reason: 'what comes in is seen');
      _expectSound(tester, page, over: 160);

      _scroll(tester).jumpTo(50);
      await tester.pump();
      await over(220);
      expect(_scroll(tester).pixels, 50);
      _expectSound(tester, page, over: 220);
      final top = _topOf(tester, 200);
      await over(190);
      expect(_topOf(tester, 200), _at(top - 30));
      // Nothing of it would show any more: the rows stay, as far as the list's
      // start lets them.
      await over(20);
      expect(_scroll(tester).pixels, 0);
      _expectSound(tester, page, over: 20);
    });
  });

  group('the focus', () {
    testWidgets('comes from outside to the row the list opened on, which is '
        'where a person looks, and nothing scrolls', (tester) async {
      for (final preset in const [
        FormFactorPreset.tv,
        FormFactorPreset.desktop,
      ]) {
        for (final late in const [false, true]) {
          final page = await _pump(
            tester,
            _Page(
              rows: late ? const [] : _boxes(0, 60),
              opensOn: 30,
              autofocus: false,
            ),
            preset: preset,
          );
          if (late) {
            await _change(tester, page, () => page.rows = _boxes(0, 60));
          }
          final laid = _laidOut(tester);
          page.leave();
          await tester.pump();
          await press(tester, 'D');
          await tester.pumpAndSettle();
          _expectWhole(tester, 30);
          expect(_laidOut(tester), laid);

          // So it does where the one before it, under the same id, was left on
          // another row.
          await press(tester, 'U U');
          expectFocus('list.28');
          page.leave();
          await _change(tester, page, () => page.list++);
          expect(_laidOut(tester), laid);
          await press(tester, 'D');
          await tester.pumpAndSettle();
          _expectWhole(tester, 30);
          expect(_laidOut(tester), laid);
        }
      }
    });

    testWidgets('comes back from outside to the row that had it, wherever a '
        'wheel has scrolled the list to, else to the next one', (tester) async {
      final page = await _pump(
        tester,
        _Page(rows: _boxes(0, 200), opensOn: 100),
        preset: FormFactorPreset.desktop,
      );
      await press(tester, 'D U D');
      await tester.pumpAndSettle();
      _expectWhole(tester, 101);
      for (final (by, rows, to) in [
        (3000.0, page.rows, 101),
        (-3000.0, [..._boxes(300, 340), ...page.rows], 101),
        (3000.0, page.rows.skip(50).toList(), 101),
        (3000.0, _boxes(0, 200)..removeRange(90, 105), 105),
        (-3000.0, _boxes(0, 60), 59),
        (0.0, _boxes(400, 440), 400),
      ]) {
        page.leave();
        await tester.pump();
        await tester.sendEventToBinding(
          PointerScrollEvent(
            position: tester.getCenter(_list),
            scrollDelta: Offset(0, by),
          ),
        );
        await tester.pump();
        await _change(tester, page, () => page.rows = rows);
        await press(tester, 'D');
        await tester.pumpAndSettle();
        _expectWhole(tester, to);
        _expectSound(tester, page);
      }
    });

    testWidgets('comes to what is over the rows first, in a list that opened '
        'at its top', (tester) async {
      final page = await _pump(
        tester,
        _Page(
          rows: _boxes(0, 60),
          leading: const [TestStop('a', size: Size(80, 30))],
          autofocus: false,
        ),
      );
      page.leave();
      await tester.pump();
      await press(tester, 'D');
      expectFocus('a');
      await press(tester, 'D');
      expectFocus('list.0');
    });

    testWidgets('goes on to the next row as its own goes, in that frame and at '
        'that place, from the last one to the one before, and a press is for '
        'the one that is lit', (tester) async {
      final page = await _pump(
        tester,
        _Page(rows: _boxes(0, 100), opensOn: 40),
      );
      await tester.pump();
      final top = _topOf(tester, 40);
      List<_Box> without(int id) => [
        for (final row in page.rows)
          if (row.id != id) row,
      ];
      for (final id in [40, 41, 42]) {
        await _change(tester, page, () => page.rows = without(id));
        expectFocus('list.${id + 1}');
        expect(_topOf(tester, id + 1), _at(top));
        _expectSound(tester, page);
      }
      await press(tester, 'O');
      expect(page.picks, [43]);
      // What has been here before may come back.
      await _change(tester, page, () => page.rows = _boxes(0, 100));
      expectFocus('list.43');
      expect(_topOf(tester, 43), _at(top));
      await press(tester, 'U O');
      expect(page.picks, [43, 42]);

      await _change(tester, page, () => page.rows = _boxes(0, 42));
      await tester.pumpAndSettle();
      _expectWhole(tester, 41);
      await _change(tester, page, () => page.rows = _boxes(200, 220));
      await tester.pumpAndSettle();
      _expectWhole(tester, 200);
      _expectSound(tester, page);
      await press(tester, 'O');
      expect(page.picks, [43, 42, 200]);
    });

    testWidgets('moves a row at a press, also held or faster than frames come, '
        'and its row shows whole with an edge of the next one', (tester) async {
      final page = await _pump(
        tester,
        _Page(rows: _boxes(0, 60), leading: const [SizedBox(height: 90)]),
      );
      await tester.pumpAndSettle();
      for (var id = 1; id < 60; id++) {
        await press(tester, 'D', between: const Duration(milliseconds: 300));
        _expectWhole(tester, id);
        if (id < 59) {
          expect(_topOf(tester, id + 1), lessThan(500 - _edge + 0.01));
        }
      }
      expect(_scroll(tester).extentAfter, _at(0));
      await hold(tester, 'U', repeats: 25);
      await tester.pumpAndSettle();
      final id = int.parse(focusedStopId()!.split('.').last);
      expect(id, inInclusiveRange(20, 58));
      _expectWhole(tester, id);
      for (var i = 0; i < id; i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
        if (i % 4 == 0) await tester.pump(const Duration(milliseconds: 16));
      }
      await tester.pumpAndSettle();
      _expectWhole(tester, 0);
      expect(_scroll(tester).pixels, 0);
      _expectSound(tester, page, over: 90);
    });

    testWidgets('goes from its row, wherever a wheel has scrolled the list to '
        'and whatever has changed there', (tester) async {
      final page = await _pump(
        tester,
        _Page(rows: _boxes(0, 200), opensOn: 100),
        preset: FormFactorPreset.desktop,
      );
      Future<void> wheel(double by) async {
        await tester.sendEventToBinding(
          PointerScrollEvent(
            position: tester.getCenter(_list),
            scrollDelta: Offset(0, by),
          ),
        );
        await tester.pump();
      }

      // The first key shows the focus.
      await press(tester, 'D U');
      await tester.pumpAndSettle();
      _expectWhole(tester, 100);
      for (final (by, key, to) in [
        (3000.0, 'D', 101),
        (-3000.0, 'D', 102),
        (3000.0, 'U', 101),
        (-3000.0, 'U', 100),
      ]) {
        await wheel(by);
        expect(_box(to), findsNothing, reason: 'out of sight');
        await press(tester, key);
        _expectWhole(tester, to);
        _expectSound(tester, page);
        await tester.pumpAndSettle();
        _expectWhole(tester, to);
      }
      await wheel(3000);
      await _change(
        tester,
        page,
        () => page.rows = _grown(page.rows.skip(7).toList(), {99: 50, 120: 9}),
      );
      await press(tester, 'D');
      _expectWhole(tester, 101);
      await wheel(-3000);
      await _change(
        tester,
        page,
        () => page.rows = page.rows.skip(20).toList(),
      );
      await press(tester, 'O');
      expect(page.picks, [101]);
      await press(tester, 'U');
      _expectWhole(tester, 100);
      _expectSound(tester, page);
      // The rows change before the step is drawn.
      await wheel(3000);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await _change(tester, page, () => page.rows = page.rows.skip(5).toList());
      await tester.pump();
      _expectWhole(tester, 101);
      _expectSound(tester, page);
    });

    testWidgets('comes back with its row, at a press that leads nowhere from '
        'there', (tester) async {
      for (final (id, keys, away) in const [
        (59, ['D', 'L', 'R'], -2000.0),
        (0, ['U'], 2000.0),
      ]) {
        final page = await _pump(
          tester,
          _Page(
            rows: _boxes(0, 60),
            opensOn: id,
            leading: const [TestStop('a', size: Size(80, 30))],
          ),
          preset: FormFactorPreset.desktop,
        );
        // The first key shows the focus.
        await press(tester, id == 0 ? 'D U' : 'U D');
        await tester.pumpAndSettle();
        for (final (i, key) in keys.indexed) {
          await tester.sendEventToBinding(
            PointerScrollEvent(
              position: tester.getCenter(_list),
              scrollDelta: Offset(0, away),
            ),
          );
          await tester.pump();
          await _change(
            tester,
            page,
            () => page.rows = [
              ...page.rows.take(30),
              ..._boxes(100 + 10 * i, 103 + 10 * i),
              ...page.rows.skip(30),
            ],
          );
          expect(_box(id), findsNothing, reason: 'out of sight');
          await press(tester, key);
          _expectWhole(tester, id);
          _expectSound(tester, page, over: 30);
        }
      }
      await press(tester, 'U');
      expectFocus('a');
    });

    testWidgets('goes up from the first row to what is over the rows, and '
        'comes back', (tester) async {
      await _pump(
        tester,
        _Page(
          rows: _boxes(0, 30),
          opensOn: 3,
          leading: const [
            TestStop('a', size: Size(80, 30)),
            SizedBox(height: 200),
            TestStop('b', size: Size(80, 30)),
          ],
        ),
      );
      await tester.pumpAndSettle();
      for (final (key, to) in [
        ('U', 'list.2'),
        ('U', 'list.1'),
        ('U', 'list.0'),
        ('U', 'b'),
        ('U', 'a'),
        ('U', 'header'),
        ('D', 'a'),
        ('D', 'b'),
        ('D', 'list.0'),
        ('D', 'list.1'),
      ]) {
        await press(tester, key, between: const Duration(milliseconds: 300));
        expectFocus(to);
      }
    });

    testWidgets('has one glide to its row, which what changes on the way '
        'neither jerks nor sends elsewhere; with Reduce Motion it is a jump', (
      tester,
    ) async {
      /// The places of the row after [from] in each frame of the way to it.
      Future<List<double>> way({
        int from = 60,
        double height = 160,
        bool reduceMotion = false,
        void Function(_PageState page, int frame)? onFrame,
      }) async {
        final page = await _pump(
          tester,
          // So low that the next row doesn't fit under the one in the middle.
          _Page(rows: _boxes(0, 100), opensOn: from, height: height),
          reduceMotion: reduceMotion,
        );
        await tester.pump(const Duration(milliseconds: 300));
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
        final places = <double>[];
        for (var frame = 0; frame < 20; frame++) {
          if (onFrame != null) page.show(() => onFrame(page, frame));
          await tester.pump(const Duration(milliseconds: 16));
          places.add(_topOf(tester, from + 1));
        }
        expect(tester.binding.transientCallbackCount, 0);
        _expectWhole(tester, from + 1);
        _expectSound(tester, page);
        return places;
      }

      // The row after 49 is still out of sight as the glide to it begins, and
      // the one that changes right over it is in sight.
      for (final (from, height, over) in const [
        (60, 160.0, 59),
        (49, 90.0, 49),
      ]) {
        final plain = await way(from: from, height: height);
        expect(plain.toSet().length, greaterThan(8), reason: 'it glides');
        expect(plain, [...plain]..sort((a, b) => b.compareTo(a)));
        final changing = await way(
          from: from,
          height: height,
          onFrame: (page, frame) {
            if (frame.isEven && frame < 14) {
              page.rows = _grown(
                [..._boxes(200 + frame, 201 + frame), ...page.rows],
                {over: frame.toDouble(), 47: -2},
              );
            }
          },
        );
        expect(changing, [for (final place in plain) _at(place)]);
      }
      expect((await way(reduceMotion: true)).toSet(), hasLength(1));
      // It may grow on the way, and still rests whole.
      await way(
        onFrame: (page, frame) {
          if (frame == 3) page.rows = _grown(page.rows, const {61: 30});
        },
      );
    });

    testWidgets('has no way past an end that comes nearer: the row goes to its '
        'place there, and is never out of sight', (tester) async {
      for (final (preset, rows) in [
        (FormFactorPreset.tv, _boxes(0, 62)),
        // They all fit, so the end is where the list starts.
        (FormFactorPreset.tv, _boxes(61, 62)),
        // Here the view can be pulled past an end.
        (FormFactorPreset.phonePortrait, _boxes(0, 62)),
        (FormFactorPreset.phonePortrait, _boxes(61, 62)),
      ]) {
        final page = await _pump(
          tester,
          _Page(rows: _boxes(0, 100), opensOn: 60, height: 160),
          preset: preset,
        );
        await tester.pump(const Duration(milliseconds: 300));
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
        final position = _scroll(tester);
        final tops = <double>[];
        for (var frame = 0; frame < 20; frame++) {
          if (frame == 2) page.show(() => page.rows = rows);
          await tester.pump(const Duration(milliseconds: 16));
          tops.add(_topOf(tester, 61));
          expect(position.pixels, greaterThan(-0.01));
        }
        _expectWhole(tester, 61);
        _expectSound(tester, page);
        expect(position.extentAfter, _at(0));
        // Up all the way, and no further than where it rests.
        expect(tops, [...tops]..sort((a, b) => b.compareTo(a)));
        expect(tester.binding.transientCallbackCount, 0);
      }
    });
  });

  group('a change draws', () {
    testWidgets('the row that changed and no other, and none that only moves', (
      tester,
    ) async {
      final page = await _pump(
        tester,
        _Page(rows: _boxes(0, 100), opensOn: 40),
      );
      await tester.pumpAndSettle();
      Future<List<int>> drawnBy(VoidCallback change) async {
        page.drawn.clear();
        await _change(tester, page, change);
        return [...page.drawn];
      }

      expect(await drawnBy(() => page.rows = _grown(page.rows, {41: 4})), [41]);
      expect(await drawnBy(() => page.rows = [...page.rows]), isEmpty);
      expect(
        await drawnBy(() => page.leading = const [SizedBox(height: 9)]),
        isEmpty,
      );
      expect(
        await drawnBy(
          () => page.rows = [
            ...page.rows.take(41),
            ..._boxes(200, 201),
            ...page.rows.skip(41),
          ],
        ),
        [200],
      );
      // Flutter's element builds as many at the end as have gone, and none that
      // was there.
      final there = {for (final row in _laidOut(tester)) row.id};
      expect(
        await drawnBy(() => page.rows = page.rows.skip(9).toList()),
        everyElement(isNot(isIn(there))),
      );
    });
  });

  // Everything in any order, by chance but the same on every run. A failure
  // names its run and all that was done in it.
  for (final preset in const [
    FormFactorPreset.tv,
    FormFactorPreset.desktop,
    FormFactorPreset.phonePortrait,
  ]) {
    testWidgets('whatever happens on $preset, the rows are where they belong, '
        'and the one with the focus rests whole on the screen', (tester) async {
      for (var run = 1; run <= 8; run++) {
        await _Run(tester, preset, run).go();
      }
    });
  }
}

class _Run {
  _Run(this.tester, this.preset, this.number) : _chance = math.Random(number);

  final WidgetTester tester;
  final FormFactorPreset preset;
  final int number;
  final math.Random _chance;
  final List<String> _done = [];
  late _PageState page;
  int _next = 1000;
  double _over = 0;

  /// Whether the row with the focus may be out of sight: until a key shows it,
  /// and after a wheel or a finger.
  late bool _away = preset != FormFactorPreset.tv;

  String get _story => 'run $number on ${preset.name}: ${_done.join('; ')}';

  T _any<T>(List<T> of) => of[_chance.nextInt(of.length)];

  Future<void> go() async {
    final count = _any(const [4, 12, 60]);
    final opensOn = _chance.nextInt(count);
    _done.add('$count rows, opens on $opensOn');
    page = await _pump(
      tester,
      _Page(rows: _boxes(0, count), opensOn: opensOn),
      preset: preset,
    );
    await tester.pump();
    final keys = preset != FormFactorPreset.phonePortrait;
    for (var step = 0; step < 45; step++) {
      await _any([
        ...[_rows, _rows, _rows, _leading, _height, _wait, _rest],
        if (keys) ...[_key, _key, _hold, _leave],
        if (preset == FormFactorPreset.desktop) _wheel,
        if (!keys) ...[_drag, _dragOverChanges],
      ])();
      _expectNoFault();
      if (preset == FormFactorPreset.tv) {
        expect(focusedStopId(), isNotNull, reason: _story);
      }
    }
    await _rest();
  }

  void _expectNoFault() {
    expect(tester.takeException(), isNull, reason: _story);
    if (page.rows.isEmpty) return;
    _expectSound(tester, page, over: _over, reason: _story);
  }

  int? get _lit {
    final stop = focusedStopId();
    return stop != null && stop.startsWith('list.')
        ? int.parse(stop.split('.').last)
        : null;
  }

  /// The rows after one change or a few.
  List<_Box> _changed() {
    final rows = [...page.rows];
    for (var i = _any(const [1, 1, 1, 2, 5]); i > 0; i--) {
      final at = rows.isEmpty ? 0 : _chance.nextInt(rows.length);
      final what = _any([
        'nine come',
        if (rows.isNotEmpty) ...['one grows', 'one shrinks', 'one comes'],
        if (rows.length > 3) ...['one goes', 'three go', 'the rest goes'],
        if (rows.isNotEmpty && _chance.nextInt(8) == 0) 'all go',
      ]);
      switch (what) {
        case 'one grows':
          rows[at] = (id: rows[at].id, height: rows[at].height + 60);
        case 'one shrinks':
          rows[at] = (id: rows[at].id, height: 48);
        case 'one comes':
          rows.insert(at, (id: _next++, height: 70));
        case 'nine come':
          rows.insertAll(at, _boxes(_next, _next += 9));
        case 'one goes':
          rows.removeAt(at);
        case 'three go':
          rows.removeRange(at, math.min(at + 3, rows.length));
        case 'the rest goes':
          rows.removeRange(at + 1, rows.length);
        case 'all go':
          rows.clear();
      }
      _done.add('$what at $at');
    }
    return rows;
  }

  Future<void> _rows() async {
    final rows = _changed();
    await _held(() => page.rows = rows);
  }

  Future<void> _leading() async {
    _over = _any(const [0.0, 40.0, 200.0]);
    _done.add('$_over over them');
    await _held(() => page.leading = [SizedBox(height: _over)]);
  }

  Future<void> _height() async {
    final height = _any(const [260.0, 380.0, 500.0]);
    _done.add('$height high');
    await _change(tester, page, () => page.height = height);
  }

  /// The row that a change has to leave where it is, if any, and where it is:
  /// the one that has the focus while that shows whole, else the first one that
  /// starts in the view, unless something of what is over them all does show.
  ({int id, double top, double bottom})? _still() {
    final view = tester.getSize(_list).height;
    final laid = _laidOut(tester);
    final shows =
        FocusManager.instance.highlightMode == FocusHighlightMode.traditional;
    for (final row in laid) {
      if (!shows || row.id != _lit) continue;
      if (row.top >= view || row.bottom <= 0) continue;
      return row.top < 0 || row.bottom > view ? null : row;
    }
    if (_scroll(tester).pixels <= _over + _padding.top) return null;
    return laid.where((row) => row.top >= 0 && row.top < view).firstOrNull;
  }

  /// Makes a [change] and looks whether what has to stay does. Where the list
  /// begins or ends it can't always.
  Future<void> _held(VoidCallback change) async {
    final was = _still();
    final moving = _scroll(tester).isScrollingNotifier.value;
    await _change(tester, page, change);
    if (was == null || moving) return;
    if (page.rows.every((row) => row.id != was.id)) return;
    final position = _scroll(tester);
    if (position.pixels <= 0 || position.extentAfter < 1) return;
    final now = _placeOf(tester, was.id);
    final grown = now.bottom - now.top - (was.bottom - was.top);
    if (grown.abs() > 0.01) return;
    expect(now.top, _at(was.top), reason: 'row ${was.id}; $_story');
  }

  Future<void> _wait() =>
      tester.pump(Duration(milliseconds: _any(const [16, 90, 250])));

  Future<void> _key() async {
    final key = _any(const ['D', 'D', 'U']);
    _done.add(key);
    await press(
      tester,
      key,
      between: Duration(milliseconds: _any(const [0, 16, 120])),
    );
    _away = false;
  }

  Future<void> _hold() async {
    final key = _any(const ['D', 'U']);
    _done.add('$key held');
    await hold(tester, key, repeats: 1 + _chance.nextInt(9));
    _away = false;
  }

  Future<void> _wheel() async {
    final by = _any(const [-900.0, -90.0, 120.0, 900.0]);
    _done.add('the wheel by $by');
    _away = true;
    await tester.sendEventToBinding(
      PointerScrollEvent(
        position: tester.getCenter(_list),
        scrollDelta: Offset(0, by),
      ),
    );
    await tester.pump();
  }

  /// The focus goes out of the list, which a press of Down brings back.
  Future<void> _leave() async {
    _done.add('out');
    page.leave();
    await tester.pump();
  }

  /// A finger that moves while rows change, in the same frames.
  Future<void> _dragOverChanges() async {
    final by = _any(const [-60.0, 25.0, 60.0]);
    final finger = await tester.startGesture(tester.getCenter(_list));
    for (var i = 0; i < 6; i++) {
      _done.add('a finger moves by $by');
      await finger.moveBy(Offset(0, by));
      if (i.isOdd) {
        final rows = _changed();
        page.show(() => page.rows = rows);
      }
      await tester.pump(const Duration(milliseconds: 16));
      _expectNoFault();
    }
    await finger.up();
    await tester.pump();
  }

  Future<void> _drag() async {
    final by = _any(const [-400.0, 90.0, 400.0]);
    _done.add('a finger by $by');
    await tester.drag(_list, Offset(0, by));
    await tester.pump();
  }

  /// Lets everything come to rest, and looks at the row with the focus.
  Future<void> _rest() async {
    _done.add('rest');
    var pumps = 0;
    do {
      expect(pumps++, lessThan(20), reason: 'it scrolls for ever; $_story');
      await tester.pump(const Duration(milliseconds: 500));
    } while (_scroll(tester).isScrollingNotifier.value);
    final position = _scroll(tester);
    expect(position.outOfRange, isFalse, reason: _story);
    final lit = _lit;
    if (_away || lit == null) return;
    expect(_box(lit), findsOneWidget, reason: '$lit is out of sight; $_story');
    final (:top, :bottom) = _placeOf(tester, lit);
    expect(top, greaterThan(-0.1), reason: _story);
    if (bottom - top < position.viewportDimension) {
      expect(
        bottom,
        lessThan(position.viewportDimension + 0.1),
        reason: _story,
      );
    }
  }
}
