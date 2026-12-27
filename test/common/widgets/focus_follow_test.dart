// Plan 2J's final review, M4: what a list that moves focus after the kit's
// recovery reads (Ruling 2J-49), Search's sections and the sources panel's
// groups.
// - stopIdOf gives the nearest stop at or above a node, and null for a node
//   in none.
// - focusShowsIn says whether focus shows and the node that has it is inside
//   a state's widget, that state being the nearest of its type round it: a
//   second state of the same type is another place. A touch hides focus, and
//   then it says no.
// The stops are hosted as the shell hosts a screen (pumpAppScreen).
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nightfall/nightfall.dart'
    show FocusGroup, FocusGroupKind, InitialFocus;
import 'package:sky_test/sky_test.dart'
    show FormFactorPreset, TestStop, expectFocus, press;
import 'package:skystream/common/widgets/focus_follow.dart';

import '../../support/app_golden.dart';

/// A place in the tree that focus can be inside, as a screen or a panel is.
class _Area extends StatefulWidget {
  const _Area({super.key, required this.child});

  final Widget child;

  @override
  State<_Area> createState() => _AreaState();
}

class _AreaState extends State<_Area> {
  @override
  Widget build(BuildContext context) => widget.child;
}

const _first = ValueKey<String>('first area');
const _second = ValueKey<String>('second area');

/// Two areas and a stop outside them, in a list, focus starting on `a1`:
/// the first area holds `a1` and `a2`, whose box holds [inner], a node below
/// the stop's own; the second holds `b1`.
Widget _tree(FocusNode inner) => InitialFocus(
  stopId: 'a1',
  child: FocusGroup(
    id: 'areas',
    kind: FocusGroupKind.list,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _Area(
          key: _first,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const TestStop('a1', size: Size(100, 60)),
              TestStop(
                'a2',
                size: const Size(100, 60),
                child: Focus(
                  focusNode: inner,
                  canRequestFocus: false,
                  skipTraversal: true,
                  child: const SizedBox.expand(),
                ),
              ),
            ],
          ),
        ),
        const _Area(
          key: _second,
          child: TestStop('b1', size: Size(100, 60)),
        ),
        const TestStop('outside', size: Size(100, 60)),
      ],
    ),
  ),
);

void main() {
  setUpAll(loadAppTestFonts);

  testWidgets('stopIdOf: the nearest stop at or above a node, null for a node '
      'in none', (tester) async {
    final inner = FocusNode(debugLabel: 'inside a2');
    addTearDown(inner.dispose);
    await pumpAppScreen(tester, _tree(inner), preset: FormFactorPreset.tv);
    await tester.pump();
    expectFocus('a1');
    expect(stopIdOf(FocusManager.instance.primaryFocus), 'a1');
    expect(stopIdOf(inner), 'a2', reason: 'a node inside a stop is in it');
    expect(stopIdOf(FocusManager.instance.rootScope), isNull);
    expect(stopIdOf(null), isNull);
  });

  testWidgets('focusedContext: that of the node with focus, and none in the '
      'frame that takes it out', (tester) async {
    var isThere = true;
    late StateSetter change;
    final asked = <BuildContext?>[];
    await pumpAppScreen(
      tester,
      StatefulBuilder(
        builder: (context, setState) {
          change = setState;
          return Column(
            children: [
              // Another widget in one place: what goes is on its way out as
              // what comes is built.
              if (isThere)
                const TestStop('goes', autofocus: true, size: Size(100, 60))
              else
                Builder(
                  builder: (context) {
                    asked.add(focusedContext);
                    return const SizedBox();
                  },
                ),
              const TestStop('stays', size: Size(100, 60)),
            ],
          );
        },
      ),
      preset: FormFactorPreset.tv,
    );
    await tester.pump();
    expectFocus('goes');
    expect(focusedContext, same(FocusManager.instance.primaryFocus!.context));

    change(() => isThere = false);
    await tester.pump();
    expect(asked, [null]);
    await tester.pump();
    expect(focusedContext, same(FocusManager.instance.primaryFocus!.context));
  });

  testWidgets("focusShowsIn: while focus shows, whether it is inside the "
      "state's widget, and no once a touch hides it", (tester) async {
    final inner = FocusNode(debugLabel: 'inside a2');
    addTearDown(inner.dispose);
    await pumpAppScreen(tester, _tree(inner));
    await tester.pump();
    final first = tester.state<_AreaState>(find.byKey(_first));
    final second = tester.state<_AreaState>(find.byKey(_second));
    (bool, bool) inAreas() =>
        (focusShowsIn<_AreaState>(first), focusShowsIn<_AreaState>(second));

    // A key shows focus.
    await press(tester, 'D');
    expect(FocusManager.instance.highlightMode, FocusHighlightMode.traditional);
    final at = stopIdOf(FocusManager.instance.primaryFocus);
    expect(at, anyOf('a1', 'a2'));
    expect(inAreas(), (true, false));
    expect(focusShowsIn<_AreaState>(null), isFalse);
    // On a phone the first key shows focus where it is, or moves it on.
    for (var presses = 0; presses < 2; presses++) {
      if (stopIdOf(FocusManager.instance.primaryFocus) == 'b1') break;
      await press(tester, 'D');
    }
    expectFocus('b1');
    expect(inAreas(), (false, true), reason: 'another of the same type');
    await press(tester, 'D');
    expectFocus('outside');
    expect(inAreas(), (false, false));

    // Back in the first area, a touch: focus is there, but hidden.
    await press(tester, 'UU');
    expectFocus('a2');
    expect(inAreas(), (true, false));
    final window = tester.view.physicalSize / tester.view.devicePixelRatio;
    await tester.tapAt(Offset(window.width - 8, window.height - 8));
    await tester.pump();
    expect(FocusManager.instance.highlightMode, FocusHighlightMode.touch);
    expect(stopIdOf(FocusManager.instance.primaryFocus), 'a2');
    expect(inAreas(), (false, false));
  });
}
