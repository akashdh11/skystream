// Where the shell draws the app's wordmark on the page that is pumped, and how
// much of it shows.
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/app/shell/app_shell.dart';
import 'package:skystream/app/shell/shell_wordmark.dart';
import 'package:skystream/common/widgets/wordmark.dart';

/// The shell's wordmark: its box, how much of it the fades round it leave, 0
/// for nothing drawn, and whether it is its mark alone. Null where the shell
/// has none.
({Rect box, double opacity, bool markOnly})? shellWordmarkOf(
  WidgetTester tester,
) {
  final mark = find.descendant(
    of: find.byType(ShellWordmark, skipOffstage: false),
    matching: find.byType(Wordmark, skipOffstage: false),
    skipOffstage: false,
  );
  if (mark.evaluate().isEmpty) return null;
  var opacity = 1.0;
  tester.element(mark).visitAncestorElements((element) {
    final widget = element.widget;
    if (widget is FadeTransition) opacity *= widget.opacity.value;
    return widget is! AppShell;
  });
  return (
    box: tester.getRect(mark),
    opacity: opacity,
    markOnly: tester.widget<Wordmark>(mark).markOnly,
  );
}
