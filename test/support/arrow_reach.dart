// What the arrows reach on a computer, and what Tab reaches (the owner's word of
// 28 December 2026: whoever steers with the phone has arrows, OK and Back alone).
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_test/sky_test.dart' show focusedStopId, press, stopNode;

/// More than any screen here has.
const int _most = 600;

/// Each stop that Tab comes to from the screen as it opened, in turn. What has the
/// focus and is no stop goes by its label ([_focused]).
Future<Set<String>> stopsByTab(WidgetTester tester) async {
  final reached = <String>{};
  for (var i = 0; i < _most; i++) {
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await _settle(tester);
    // Between the last and the first, Tab may rest on the route itself.
    final at = _focused();
    if (at != null && !reached.add(at)) return reached;
  }
  fail('Tab came round to nothing it had been at');
}

/// What the arrows don't reach of [wanted] on the screen as it opened: they go from
/// the stop that the first press lands on, and from each they come to, until they
/// have come to all of them or there is none left to go from. To the first of them
/// too, from another: whoever has left it wants it again.
///
/// [lost] are the stops that couldn't be gone back to, so that not every arrow was
/// tried from them.
Future<({Set<String> missing, Set<String> lost})> beyondArrows(
  WidgetTester tester,
  Set<String> wanted,
) async {
  final places = <String, _Place>{};
  final missing = {...wanted};
  final lost = <String>{};
  final left = <String>[];
  void arrive({String? from}) {
    final at = _focused();
    if (at == null) return;
    if (at != from) missing.remove(at);
    if (places.containsKey(at)) return;
    places[at] = _Place.now(tester);
    left.add(at);
  }

  await press(tester, 'D');
  await _settle(tester);
  arrive(from: _focused());
  // One has nowhere to go.
  if (wanted.length < 2) missing.removeAll(places.keys);
  while (left.isNotEmpty && missing.isNotEmpty) {
    final from = left.removeLast();
    for (final arrow in const ['U', 'D', 'L', 'R']) {
      if (!await places[from]!.goBack(tester)) {
        lost.add(from);
        break;
      }
      await press(tester, arrow);
      await _settle(tester);
      arrive(from: from);
    }
    if (places.length > _most) fail('The arrows come to no end');
  }
  return (missing: missing, lost: lost);
}

/// What has the focus: its stop, or its label if it is in none. Null for a route.
String? _focused() {
  final node = FocusManager.instance.primaryFocus;
  if (node == null || node is FocusScopeNode) return null;
  return focusedStopId() ??
      'no stop: ${node.debugLabel ?? node.context?.widget}';
}

Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
}

/// Where the focus was, and how far each list was down.
class _Place {
  _Place.now(WidgetTester tester)
    : _at = _focused()!,
      _node = FocusManager.instance.primaryFocus!,
      _lists = {
        for (final list in tester.stateList<ScrollableState>(
          find.byType(Scrollable),
        ))
          list: list.position.pixels,
      };

  final String _at;
  final FocusNode _node;
  final Map<ScrollableState, double> _lists;

  /// Whether the focus is there again.
  Future<bool> goBack(WidgetTester tester) async {
    for (final MapEntry(key: list, value: pixels) in _lists.entries) {
      if (list.mounted && list.position.pixels != pixels) {
        list.position.jumpTo(pixels);
      }
    }
    await tester.pump();
    final node = _node.context?.mounted ?? false ? _node : stopNode(_at);
    if (node == null) return false;
    node.requestFocus();
    await _settle(tester);
    return _focused() == _at;
  }
}
