import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// Every widget the app builds from the start of [change] until it has settled,
/// each time it is built, in order.
///
/// A widget that is given again unchanged is not built, and is not in it, and
/// nor is one that only lays out, paints or animates.
Future<List<Widget>> builtBy(
  WidgetTester tester,
  Future<void> Function() change,
) async {
  final built = <Widget>[];
  debugOnRebuildDirtyWidget = (element, _) => built.add(element.widget);
  try {
    await change();
    await tester.pumpAndSettle();
  } finally {
    debugOnRebuildDirtyWidget = null;
  }
  return built;
}
