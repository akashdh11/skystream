import 'package:material_ui/material_ui.dart';
import 'package:flutter/semantics.dart' show SemanticsNode;
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/src/kit/controls/nf_button.dart';
import 'package:nightfall/src/kit/interaction/nf_interactive.dart'
    show NfInteractive;
import 'package:sky_test/sky_test.dart';

import 'kit_harness.dart';

/// Pumps a page whose one control, `Open`, is the stop `opener` and has focus,
/// presses Enter on it, and settles, so [open] has run and the overlay it opens
/// is up.
///
/// [open] gets the context of the `Open` button, as a screen's own handler
/// would. The page is laid out like [preset] in [direction], with Reduce Motion
/// as [reduceMotion] says and the system text at [textScale]: `pumpKit` sets the
/// platform's scale itself, so a test that sets it before calling this finds it
/// back at 1.0 (1C Ruling 107).
///
/// Enter is a steering key, so focus shows on every preset, as it does for a
/// keyboard or a remote.
Future<void> openWith(
  WidgetTester t,
  void Function(BuildContext) open, {
  FormFactorPreset preset = FormFactorPreset.phonePortrait,
  TextDirection direction = TextDirection.ltr,
  bool reduceMotion = false,
  double textScale = 1.0,
}) async {
  await pumpKit(
    t,
    Builder(
      builder: (c) => NfButton(
        label: 'Open',
        stopId: 'opener',
        autofocus: true,
        onPressed: () => open(c),
      ),
    ),
    preset: preset,
    direction: direction,
    reduceMotion: reduceMotion,
    textScale: textScale,
  );
  await t.sendKeyEvent(LogicalKeyboardKey.enter);
  await t.pumpAndSettle();
}

/// The colour of the scrim of the overlay on top: the barrier of the last
/// route.
Color scrim(WidgetTester t) =>
    t.widget<ModalBarrier>(find.byType(ModalBarrier).last).color!;

/// A body of two buttons, the stops `one` and `two`, for an overlay to hold.
Widget body(BuildContext _) => Column(
  mainAxisSize: MainAxisSize.min,
  children: [
    NfButton(label: 'One', stopId: 'one', onPressed: () {}),
    NfButton(label: 'Two', stopId: 'two', onPressed: () {}),
  ],
);

/// The nearest [T] above the surface of type [surface].
T above<T extends Widget>(WidgetTester tester, Type surface) =>
    tester.widget<T>(
      find.ancestor(of: find.byType(surface), matching: find.byType(T)).first,
    );

/// How far the route carries the surface [surface] from its place, as a share
/// of its own size: the slide of a sheet, a side sheet and a TV panel. The x is
/// in the window's coordinates, so toward the end edge it is negative in
/// right-to-left text.
Offset carried(WidgetTester tester, Type surface) =>
    above<FractionalTranslation>(tester, surface).translation;

/// The scale of the surface [surface], and the point of it that the scale is
/// about: the growth of a dialog and a popover.
({double scale, Alignment about}) grown(WidgetTester tester, Type surface) {
  final grow = above<Transform>(tester, surface);
  return (
    scale: grow.transform.entry(0, 0),
    about: grow.alignment! as Alignment,
  );
}

// What the menu and subtitle tests share (plan 3C, Ruling 3C-67).

/// The row of a menu that says [label]: the control, not its text (1C Ruling
/// 58).
Finder row(String label) => find.widgetWithText(NfInteractive, label);

/// How wide [text] is, set on one line in [style] at [textScaler].
double textWidth(
  String text,
  TextStyle style, {
  TextScaler textScaler = TextScaler.noScaling,
}) {
  final painter = TextPainter(
    text: TextSpan(text: text, style: style),
    textDirection: TextDirection.ltr,
    textScaler: textScaler,
  )..layout();
  final width = painter.width;
  painter.dispose();
  return width;
}

/// The longest start of [sentence] that [fits].
String longestFit(String sentence, bool Function(String) fits) {
  var best = '';
  for (var n = 1; n <= sentence.length; n++) {
    final candidate = sentence.substring(0, n).trimRight();
    if (!fits(candidate)) break;
    best = candidate;
  }
  return best;
}

/// Runs [body] with semantics on; they are off again when it ends or throws.
/// flutter_test checks that no handle is left before its tear-downs run, so the
/// handle cannot be disposed by `addTearDown`.
Future<void> withSemantics(
  WidgetTester tester,
  Future<void> Function() body,
) async {
  final handle = tester.ensureSemantics();
  try {
    await body();
  } finally {
    handle.dispose();
  }
}

/// How many nodes of the whole semantics tree have a label that [says], the
/// ones a traversal skips included: a text that is read alone, or one merged
/// into a node with other text.
int nodesWhere(WidgetTester tester, bool Function(String label) says) {
  var count = 0;
  void visit(SemanticsNode node) {
    if (says(node.getSemanticsData().label)) count++;
    node.visitChildren((child) {
      visit(child);
      return true;
    });
  }

  visit(
    tester.binding.renderViews.first.owner!.semanticsOwner!.rootSemanticsNode!,
  );
  return count;
}
