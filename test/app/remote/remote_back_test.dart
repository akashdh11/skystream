// The Back of a phone that steers a computer, pressed while the cursor is in a
// field: it goes back there as everywhere else.
import 'package:flutter/foundation.dart'
    show debugDefaultTargetPlatformOverride;
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_test/sky_test.dart' show FormFactorPreset;
import 'package:skystream/features/remote/data/key_presser.dart';

import '../../features/explore/support/explore_search_rig.dart';

void main() {
  for (final platform in [
    TargetPlatform.macOS,
    TargetPlatform.windows,
    TargetPlatform.linux,
  ]) {
    testWidgets('it closes the page from its field (${platform.name})', (
      tester,
    ) async {
      // Set before the app is pumped: Flutter builds a field's own keys for the
      // platform. The binding checks it before the tear-downs run.
      debugDefaultTargetPlatformOverride = platform;
      try {
        final search = await openSearch(
          tester,
          preset: FormFactorPreset.desktop,
        );
        expect(search.app.location, '/explore/search');
        expect(fieldHasFocus(tester), isTrue);
        KeyPresser(isTv: false).escape();
        await tester.pumpAndSettle();
        expect(search.app.location, '/explore');
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });
  }

  testWidgets('a page that takes the key itself hears nothing more of it '
      '(macOS)', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
    try {
      final controller = TextEditingController(text: 'harbor');
      final field = FocusNode();
      addTearDown(controller.dispose);
      addTearDown(field.dispose);
      var closed = 0;
      // As a page does whose search Esc empties first.
      KeyEventResult empty(FocusNode _, KeyEvent event) {
        if (event.logicalKey != LogicalKeyboardKey.escape ||
            controller.text.isEmpty) {
          return KeyEventResult.ignored;
        }
        controller.clear();
        return KeyEventResult.handled;
      }

      await tester.pumpWidget(
        WidgetsApp(
          color: const Color(0xFF000000),
          builder: (_, _) => Actions(
            actions: {
              DismissIntent: CallbackAction<DismissIntent>(
                onInvoke: (_) => closed++,
              ),
            },
            child: Focus(
              onKeyEvent: empty,
              child: EditableText(
                controller: controller,
                focusNode: field,
                style: const TextStyle(),
                cursorColor: const Color(0xFF000000),
                backgroundCursorColor: const Color(0xFF000000),
              ),
            ),
          ),
        ),
      );
      field.requestFocus();
      await tester.pump();
      final keys = KeyPresser(isTv: false)..escape();
      expect((controller.text, closed), ('', 0));
      keys.escape();
      expect(closed, 1);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });
}
