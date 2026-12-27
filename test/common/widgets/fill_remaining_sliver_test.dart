// Plan 3G's final fix wave (Ruling 3G-92): the sliver that fills what is left
// of its view, Home's body and Search's state. It lays its child out once,
// with the room the slivers before it leave as its least extent, and takes
// the extent the child takes, growing past the room, the view then
// scrolling. It asks its child no intrinsic extent, so a child that can't
// answer one lays out. Given the extent its screen counts above it, a debug
// build reports one drawn that differs (Ruling 3G-84), and lays the child
// out all the same.
import 'package:flutter/rendering.dart' show RenderSliver, SliverGeometry;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/common/widgets/fill_remaining_sliver.dart';

/// The view's extent, and the box drawn above the sliver.
const double _view = 600;
const double _above = 200;

/// Pumps a view [_view] long on [axis], a box [_above] long, then the sliver
/// with [leading] over [child]. Gives the constraints the child was laid out
/// with, each time it was.
Future<List<BoxConstraints>> _pump(
  WidgetTester tester, {
  required Widget child,
  double? leading,
  bool fills = true,
  Axis axis = Axis.vertical,
}) async {
  final laid = <BoxConstraints>[];
  await tester.pumpWidget(
    Directionality(
      textDirection: TextDirection.ltr,
      child: Align(
        alignment: Alignment.topLeft,
        child: SizedBox(
          width: axis == Axis.vertical ? 400 : _view,
          height: axis == Axis.vertical ? _view : 400,
          child: CustomScrollView(
            scrollDirection: axis,
            slivers: [
              const SliverToBoxAdapter(
                child: SizedBox(width: _above, height: _above),
              ),
              FillRemainingSliver(
                leading: leading,
                fills: fills,
                child: LayoutBuilder(
                  builder: (_, constraints) {
                    laid.add(constraints);
                    return child;
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
  return laid;
}

/// The sliver's geometry, as laid out last.
SliverGeometry _geometry(WidgetTester tester) => tester
    .renderObject<RenderSliver>(find.byType(FillRemainingSliver))
    .geometry!;

ScrollPosition _position(WidgetTester tester) =>
    tester.state<ScrollableState>(find.byType(Scrollable)).position;

void main() {
  testWidgets('fills the room the slivers before it leave, its child laid out '
      'once with that room as its least extent, and asked no intrinsic '
      'extent', (tester) async {
    // A LayoutBuilder answers no intrinsic extent: asked, it throws.
    final laid = await _pump(tester, child: const SizedBox(height: 10));
    expect(tester.takeException(), isNull);
    expect(laid, [
      const BoxConstraints(
        minWidth: 400,
        maxWidth: 400,
        minHeight: _view - _above,
      ),
    ]);
    expect(_geometry(tester).scrollExtent, _view - _above);
    expect(_position(tester).maxScrollExtent, 0, reason: 'nothing to scroll');
  });

  testWidgets('grows past the room with what it holds, the view then '
      'scrolling', (tester) async {
    await _pump(tester, child: const SizedBox(height: 900));
    expect(_geometry(tester).scrollExtent, 900);
    expect(_position(tester).maxScrollExtent, _above + 900 - _view);
  });

  testWidgets('fills along a horizontal view as well', (tester) async {
    final laid = await _pump(
      tester,
      axis: Axis.horizontal,
      child: const SizedBox(width: 10),
    );
    expect(laid.single.minWidth, _view - _above);
    expect(laid.single.minHeight, 400);
    expect(_geometry(tester).scrollExtent, _view - _above);
  });

  testWidgets('given what its screen counts above it, a debug build reports '
      'an extent drawn above it that differs, and lays its child out all the '
      'same', (tester) async {
    final laid = await _pump(
      tester,
      leading: 150,
      child: const SizedBox(height: 10),
    );
    final error = tester.takeException();
    expect(error, isA<FlutterError>());
    expect('$error', contains('$_above'));
    expect('$error', contains('150'));
    expect(laid.single.minHeight, _view - _above, reason: 'laid out anyway');

    // Counted as drawn: nothing reported.
    await _pump(tester, leading: _above, child: const SizedBox(height: 10));
    expect(tester.takeException(), isNull);
  });

  // Plan 4B, Task 4B-6: the title page's, over grey episodes and then alone.
  testWidgets('one that does not fill takes what its child takes, and fills '
      'once it is told to, its child the same', (tester) async {
    const child = SizedBox(height: 10);
    await _pump(tester, fills: false, child: child);
    expect(_geometry(tester).scrollExtent, 10);
    final element = tester.element(find.byWidget(child));
    await _pump(tester, child: child);
    expect(_geometry(tester).scrollExtent, _view - _above);
    expect(tester.element(find.byWidget(child)), same(element));
  });
}
