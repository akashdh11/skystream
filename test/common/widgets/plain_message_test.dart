// Plan 2J's final review, M4: the plain screens' message, Search's messages
// and the title page's states. It is an empty state with what it is given,
// centred in the room inside its padding, the padding's start at the start
// edge in either direction, and it scrolls where that room is shorter than it,
// with nothing overflowing. Hosted as the shell hosts a screen
// (pumpAppScreen); right to left is Arabic (1E Ruling 30).
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nightfall/nightfall.dart'
    show NfAction, NfButton, NfEmptyState, NfIcons;
import 'package:sky_test/sky_test.dart' show FormFactorPreset;
import 'package:skystream/common/widgets/plain_message.dart';

import '../../support/app_golden.dart';

/// Its padding: more at the end than at the start, so the start is told.
const _padding = EdgeInsetsDirectional.fromSTEB(16, 8, 48, 24);

/// The message of the tests, with [onRetry] behind its one action.
PlainMessage _message(VoidCallback onRetry) => PlainMessage(
  icon: NfIcons.alert,
  title: 'It stopped before answering',
  body: 'Try it again in a moment',
  primary: NfAction(label: 'Retry', onPressed: onRetry),
  secondary: NfAction(label: 'Go to Downloads', onPressed: () {}),
  error: true,
  padding: _padding,
);

/// The window in dp.
Size _window(WidgetTester tester) =>
    tester.view.physicalSize / tester.view.devicePixelRatio;

void main() {
  setUpAll(loadAppTestFonts);

  for (final (name, locale) in [
    ('left to right', null),
    ('right to left', const Locale('ar')),
  ]) {
    testWidgets('$name: an empty state with what it is given, centred in the '
        'room inside its padding', (tester) async {
      var retries = 0;
      await pumpAppScreen(tester, _message(() => retries++), locale: locale);
      final state = tester.widget<NfEmptyState>(find.byType(NfEmptyState));
      expect(state.icon, NfIcons.alert);
      expect(state.title, 'It stopped before answering');
      expect(state.body, 'Try it again in a moment');
      expect(state.error, isTrue);
      expect(state.primary?.label, 'Retry');
      expect(state.secondary?.label, 'Go to Downloads');
      final window = _window(tester);
      final rtl = locale != null;
      final room = Rect.fromLTRB(
        rtl ? _padding.end : _padding.start,
        _padding.top,
        window.width - (rtl ? _padding.start : _padding.end),
        window.height - _padding.bottom,
      );
      final drawn = tester.getRect(find.byType(NfEmptyState));
      expect(drawn.center.dx, closeTo(room.center.dx, 0.5));
      expect(drawn.center.dy, closeTo(room.center.dy, 0.5));
      await tester.tap(
        find.ancestor(of: find.text('Retry'), matching: find.byType(NfButton)),
      );
      await tester.pump();
      expect(retries, 1);
    });
  }

  testWidgets('it scrolls where the room is shorter than it, and nothing '
      'overflows', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2.0;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await pumpAppScreen(
      tester,
      _message(() {}),
      preset: FormFactorPreset.phoneLandscape,
    );
    // A window shorter than the message at this size.
    tester.view.physicalSize = Size(
      tester.view.physicalSize.width,
      200 * tester.view.devicePixelRatio,
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
    final scroll = tester.state<ScrollableState>(find.byType(Scrollable));
    expect(scroll.position.maxScrollExtent, greaterThan(0));
    scroll.position.jumpTo(scroll.position.maxScrollExtent);
    await tester.pump();
    expect(
      tester.getRect(find.text('Go to Downloads')).bottom,
      lessThanOrEqualTo(_window(tester).height - _padding.bottom),
      reason: 'its actions are reached, clear of the padding',
    );
  });
}
