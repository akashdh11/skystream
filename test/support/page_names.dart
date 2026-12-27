import 'package:flutter/widgets.dart' show Text;
import 'package:flutter_test/flutter_test.dart';

/// The names that the routes on the screen give a screen reader in the tree,
/// which it hears as a page opens. The tree has to be there
/// (`tester.ensureSemantics`).
List<String> routeNames() => [
  for (final node
      in find.semantics
          .byPredicate(
            (node) => node.getSemanticsData().flagsCollection.namesRoute,
          )
          .evaluate())
    node.label,
];

/// What was announced to a screen reader since the last call.
List<String> announced(WidgetTester tester) => [
  for (final one in tester.takeAnnouncements()) one.message,
];

/// [text] stands on a live node that has its words, which is what a screen reader
/// says as it comes. A live node round one with the words says nothing.
void expectLive(WidgetTester tester, Finder text) => expect(
  tester.getSemantics(text),
  isSemantics(label: tester.widget<Text>(text).data, isLiveRegion: true),
);
