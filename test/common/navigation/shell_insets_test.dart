// Task 1E-2: ShellInsets tells the widgets that ask for it when the chrome's
// footprint changes, as it does when a window is dragged across a breakpoint
// and the shell swaps one chrome for another.
//
// Task 3F-13c (Ruling 3F-79): ShellInsets.sidesOf, a page's room at each of
// its sides, the larger of the chrome and the view's padding there.
//
// Ruling 3F-81 (Task 3F-13c's review, M1): a reader of the sides alone is
// told of a change at the start or the end, and not at the top or the bottom,
// which a rising keyboard moves at each frame on a phone.
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/common/navigation/shell_insets.dart';

void main() {
  testWidgets(
    'a widget that asks is rebuilt when the footprint changes, and only then',
    (tester) async {
      var builds = 0;
      late EdgeInsetsDirectional seen;
      // One instance for every pump, so that only the scope's notification can
      // rebuild it: a parent that hands down a new widget rebuilds its child.
      final probe = Builder(
        builder: (context) {
          builds++;
          seen = ShellInsets.of(context);
          return const SizedBox();
        },
      );
      Widget page(EdgeInsetsDirectional insets) =>
          ShellInsets(insets: insets, child: probe);

      await tester.pumpWidget(
        page(const EdgeInsetsDirectional.only(bottom: 84)),
      );
      expect((builds, seen.bottom), (1, 84));

      // The same footprint again tells nobody.
      await tester.pumpWidget(
        page(const EdgeInsetsDirectional.only(bottom: 84)),
      );
      expect(builds, 1);

      // The bottom pill gives way to a top pill.
      await tester.pumpWidget(page(const EdgeInsetsDirectional.only(top: 76)));
      expect((builds, seen.top, seen.bottom), (2, 76, 0));
    },
  );

  testWidgets("a page's sides are the larger of the chrome and the view's "
      'padding at each side, in both directions', (tester) async {
    late EdgeInsetsDirectional seen;
    final probe = Builder(
      builder: (context) {
        seen = ShellInsets.sidesOf(context);
        return const SizedBox();
      },
    );
    // The view's padding: a made-up cutout of 30 dp at the left and 12 at
    // the right, and bars above and below. The media's padding is zero at
    // every side, as under a widget that took it up, and a page's room at a
    // side is never read from it: it is the view's padding (1E Ruling 31).
    Widget page(TextDirection direction, EdgeInsetsDirectional? chrome) {
      Widget child = probe;
      if (chrome != null) child = ShellInsets(insets: chrome, child: child);
      return MediaQuery(
        data: const MediaQueryData(
          viewPadding: EdgeInsets.fromLTRB(30, 24, 12, 34),
        ),
        child: Directionality(textDirection: direction, child: child),
      );
    }

    for (final (direction, chrome, start, end) in [
      // The TV rail's 40 dp at the start reaches past the cutout's 30.
      (
        TextDirection.ltr,
        const EdgeInsetsDirectional.only(start: 40),
        40.0,
        12.0,
      ),
      // A chrome of 20 dp there falls short of it.
      (
        TextDirection.ltr,
        const EdgeInsetsDirectional.only(start: 20),
        30.0,
        12.0,
      ),
      // Right to left the start is the right: the chrome's 40 dp there,
      // past the cutout's 12, and at the end the left's 30.
      (
        TextDirection.rtl,
        const EdgeInsetsDirectional.only(start: 40),
        40.0,
        30.0,
      ),
      // The bottom pill takes no side, so each is the view's padding; the
      // sides have no top or bottom.
      (
        TextDirection.ltr,
        const EdgeInsetsDirectional.only(bottom: 84),
        30.0,
        12.0,
      ),
      (
        TextDirection.rtl,
        const EdgeInsetsDirectional.only(top: 76),
        12.0,
        30.0,
      ),
      // A page with no shell above it, a pushed page, has no chrome.
      (TextDirection.ltr, null, 30.0, 12.0),
    ]) {
      await tester.pumpWidget(page(direction, chrome));
      expect(
        seen,
        EdgeInsetsDirectional.only(start: start, end: end),
        reason: '${direction.name}, $chrome',
      );
    }
  });

  testWidgets('a reader of the sides is rebuilt when the start or the end '
      'changes, and not the top or the bottom, while a reader of the '
      'footprint is rebuilt when any edge does', (tester) async {
    // Ruling 3F-81 (Task 3F-13c's review, M1): on a phone the bottom pill's
    // footprint shrinks at each frame of a rising keyboard, and a page's
    // sides don't move with it. So a widget that reads the sides alone, as
    // Home's Continue watching and synced row do for their rails' inset, is
    // not rebuilt for it; one that reads the whole footprint still is.
    var sidesBuilds = 0;
    var footprintBuilds = 0;
    late EdgeInsetsDirectional sides;
    late EdgeInsetsDirectional footprint;
    // One instance of each for every pump, so that only the scope's
    // notification can rebuild them.
    final readers = Column(
      children: [
        Builder(
          builder: (context) {
            sidesBuilds++;
            sides = ShellInsets.sidesOf(context);
            return const SizedBox();
          },
        ),
        Builder(
          builder: (context) {
            footprintBuilds++;
            footprint = ShellInsets.of(context);
            return const SizedBox();
          },
        ),
      ],
    );
    Widget page(EdgeInsetsDirectional chrome) => MediaQuery(
      data: const MediaQueryData(),
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: ShellInsets(insets: chrome, child: readers),
      ),
    );

    // A phone's bottom pill, and then a keyboard rising under it: the
    // footprint's bottom shrinks frame by frame, and the sides stay none.
    await tester.pumpWidget(page(const EdgeInsetsDirectional.only(bottom: 84)));
    expect((sidesBuilds, footprintBuilds), (1, 1));
    for (final bottom in [72.0, 48.0, 24.0, 0.0]) {
      await tester.pumpWidget(page(EdgeInsetsDirectional.only(bottom: bottom)));
      expect(footprint.bottom, bottom);
    }
    expect((sidesBuilds, footprintBuilds), (1, 5), reason: 'the bottom');
    // A top pill in its place: the top changes, and the sides don't.
    await tester.pumpWidget(page(const EdgeInsetsDirectional.only(top: 76)));
    expect((sidesBuilds, footprintBuilds), (1, 6), reason: 'the top');
    // The TV rail's room at the start: the sides change.
    await tester.pumpWidget(
      page(const EdgeInsetsDirectional.only(start: 40, top: 76)),
    );
    expect(
      (sidesBuilds, footprintBuilds, sides),
      (2, 7, const EdgeInsetsDirectional.only(start: 40)),
      reason: 'the start',
    );
    // And a room at the end.
    await tester.pumpWidget(
      page(const EdgeInsetsDirectional.only(start: 40, top: 76, end: 16)),
    );
    expect(
      (sidesBuilds, footprintBuilds, sides),
      (3, 8, const EdgeInsetsDirectional.only(start: 40, end: 16)),
      reason: 'the end',
    );
  });
}
