import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart' show NfInteractive, NfTopPill;

/// The texts on the screen that are cut off: for want of lines, or of width
/// where they may not wrap. One that is only scrolled out of view isn't.
///
/// Those that [mayCut] lets off don't count: a card's title, say, whose whole
/// text is one step further (plan 7C, R5). It is asked for each widget above the
/// text, with the text. Nor does one that stands whole on the same page, as a
/// title's name under its header.
List<String> cutTexts(
  WidgetTester tester, {
  bool Function(Widget above, String text)? mayCut,
}) {
  final (:cut, :whole) = textsOn(tester, mayCut: mayCut);
  return [...cut.where((text) => !whole.contains(text))];
}

/// [text] without what shows nothing: the marks of direction that stand round a name
/// in one place and not in another, and where the name of a file may be parted.
String withoutMarks(String text) =>
    text.replaceAll(RegExp(r'[\u200B\u200E\u200F\u2066-\u2069]'), '');

/// Whether [element] is on a page that a sheet or a dialog lies over: that is
/// dimmed, and nobody reads it meanwhile.
bool isCovered(Element element) => !(ModalRoute.isCurrentOf(element) ?? true);

/// The texts on the screen that are cut off and that [mayCut] doesn't let off, and
/// those that stand whole.
({List<String> cut, Set<String> whole}) textsOn(
  WidgetTester tester, {
  bool Function(Widget above, String text)? mayCut,
}) {
  final cut = <String>[], whole = <String>{};
  for (final element in find.byType(RichText).evaluate()) {
    final drawn = element.renderObject;
    if (drawn is! RenderParagraph || !drawn.hasSize || isCovered(element)) {
      continue;
    }
    if (drawn.size.isEmpty) {
      // It has no room at all.
      final words = withoutMarks(drawn.text.toPlainText()).trim();
      if (words.isNotEmpty && drawn.size.width == 0) cut.add(words);
      continue;
    }
    final tooWide =
        !drawn.softWrap &&
        drawn.getMaxIntrinsicWidth(double.infinity) > drawn.size.width + .5;
    // In a box too low for it a text without a limit loses its last lines, and
    // nothing says so.
    final tooHigh = drawn.textSize.height > drawn.size.height + .5;
    final words = withoutMarks(drawn.text.toPlainText());
    if (!drawn.didExceedMaxLines && !tooWide && !tooHigh) {
      whole.add(words);
      continue;
    }
    var isAllowed = false;
    element.visitAncestorElements((above) {
      isAllowed = mayCut?.call(above.widget, words) ?? false;
      return !isAllowed;
    });
    if (!isAllowed) cut.add(words);
  }
  return (cut: cut, whole: whole);
}

Rect _rectOf(Element element) {
  final box = element.renderObject! as RenderBox;
  return box.localToGlobal(Offset.zero) & box.size;
}

/// The controls that nobody can get to: they reach out of the window, and no
/// list brings them into it.
Iterable<String> outOfReach(WidgetTester tester) sync* {
  final window =
      Offset.zero & tester.view.physicalSize / tester.view.devicePixelRatio;
  for (final element in find.byType(NfInteractive).evaluate()) {
    // A phone's pill leaves the window as its page is scrolled down.
    if (element.findAncestorWidgetOfExactType<NfTopPill>()?.hidden ?? false) {
      continue;
    }
    final list = element.findAncestorStateOfType<ScrollableState>();
    final at = _rectOf(element);
    final room = list == null ? window : _rectOf(list.context as Element);
    final fits = switch (list?.widget.axis) {
      null =>
        room.inflate(.5).contains(at.topLeft) &&
            room.inflate(.5).contains(at.bottomRight),
      Axis.vertical => at.left >= room.left - .5 && at.right <= room.right + .5,
      Axis.horizontal =>
        at.top >= room.top - .5 && at.bottom <= room.bottom + .5,
    };
    if (!fits) {
      final NfInteractive(:semanticLabel, :stopId) =
          element.widget as NfInteractive;
      yield 'out of reach: ${semanticLabel ?? stopId}';
    }
  }
}

/// What a screen reader finds on the screen, in the order it goes in: the names
/// the routes say as they open, and each heading with its level.
({List<String> names, List<(int, String)> headings}) heardOf(
  WidgetTester tester,
) {
  final names = <String>[];
  final headings = <(int, String)>[];
  void look(SemanticsNode node) {
    final said = node.getSemanticsData();
    if (said.flagsCollection.isHidden) return;
    if (said.flagsCollection.namesRoute && said.label.isNotEmpty) {
      names.add(said.label);
    }
    if (said.headingLevel > 0) headings.add((said.headingLevel, said.label));
    node
        .debugListChildrenInOrder(DebugSemanticsDumpOrder.traversalOrder)
        .forEach(look);
  }

  look(
    tester.binding.renderViews.single.owner!.semanticsOwner!.rootSemanticsNode!,
  );
  return (names: names, headings: headings);
}

/// The page is called [name] as it opens, and has one first heading. One that is
/// not [titled] has none of its own, and the app's name may be it.
void expectNamedPage(
  WidgetTester tester,
  String name, {
  required String reason,
  bool titled = true,
}) {
  final heard = heardOf(tester);
  expect(heard.names, contains(name), reason: '$reason: its name');
  expect(
    [
      for (final (level, label) in heard.headings)
        if (level == 1) label,
    ],
    hasLength(titled ? 1 : lessThanOrEqualTo(1)),
    reason: '$reason: first headings in ${heard.headings}',
  );
}
