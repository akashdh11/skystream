import 'package:flutter/services.dart'
    show LogicalKeyboardKey, TextInputAction, TextInputType;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart';
import 'package:sky_test/sky_test.dart';

import '../../support/kit_harness.dart';
import '../../support/overlay_support.dart' show withSemantics;
import '../../support/three_fields.dart';

const String _show = 'Show password';

/// The text of every field here: a word that is none.
const String _typed = 'example';

/// What a TV asks for a text with, and what it was told.
class _Entry implements TvTextEntry {
  final List<bool> asked = [];

  @override
  Future<String?> edit(
    BuildContext context, {
    required String initial,
    String? hint,
    String? title,
    String? submitLabel,
    bool obscure = false,
    TextInputType? keyboardType,
    TextInputAction? textInputAction,
  }) async {
    asked.add(obscure);
    return null;
  }
}

/// The field with the eye between two plain ones: the stops `a`, `b` and `c`.
Widget _page({TvTextEntry? entry, bool enabled = true}) => Center(
  child: SizedBox(
    width: 320,
    child: threeFields(
      NfTextField(
        controller: TextEditingController(text: _typed),
        obscure: true,
        revealLabel: _show,
        stopId: 'b',
        enabled: enabled,
        tvTextEntry: entry,
      ),
    ),
  ),
);

final Finder _eye = find.byMaterialTooltip(_show);

bool _hidden(WidgetTester tester) => tester
    .widgetList<EditableText>(find.byType(EditableText))
    .elementAt(1)
    .obscureText;

/// The eye that shows what a hidden field holds (plan 6E §3 and §5; Overview
/// R17; WCAG 2.1.1).
void main() {
  testWidgets('a finger shows the text and hides it again', (tester) async {
    await withSemantics(tester, () async {
      await pumpKit(tester, _page());
      expect(_hidden(tester), isTrue);
      expect(find.byIcon(NfIcons.eye), findsOneWidget);
      expect(
        tester.getSemantics(_eye),
        isSemantics(label: _show, hasToggledState: true, isToggled: false),
      );
      await tester.tap(_eye);
      await tester.pump();
      expect(_hidden(tester), isFalse);
      expect(find.byIcon(NfIcons.eyeOff), findsOneWidget);
      // Its name stays: what changes is that it is on.
      expect(
        tester.getSemantics(_eye),
        isSemantics(label: _show, hasToggledState: true, isToggled: true),
      );
      await tester.tap(_eye);
      await tester.pump();
      expect(_hidden(tester), isTrue);
    });
  });

  testWidgets(
    'a finger on it leaves the keyboard up, and the text is hidden once another field is touched',
    (tester) async {
      await pumpKit(tester, _page());
      final fields = find.byType(EditableText);
      await tester.tap(fields.at(1));
      await tester.pump();
      expect(tester.testTextInput.isVisible, isTrue);
      await tester.tap(_eye);
      await tester.pump();
      expect(_hidden(tester), isFalse);
      expect(tester.testTextInput.isVisible, isTrue);
      await tester.tap(fields.at(2));
      await tester.pumpAndSettle();
      expect(_hidden(tester), isTrue);
    },
  );

  for (final preset in [
    FormFactorPreset.phonePortrait,
    FormFactorPreset.desktop,
  ]) {
    testWidgets(
      'one shown while another field had the focus is hidden too, once the '
      'focus moves on: ${preset.name}',
      (tester) async {
        await pumpKit(tester, _page(), preset: preset);
        final fields = find.byType(EditableText);
        await tester.tap(fields.at(0));
        await tester.pump();
        await tester.tap(_eye);
        await tester.pump();
        expect(_hidden(tester), isFalse);
        await tester.tap(fields.at(2));
        await tester.pumpAndSettle();
        expect(_hidden(tester), isTrue);
      },
    );
  }

  testWidgets(
    'Tab goes from the field to its eye and on; what it showed is hidden when both are left',
    (tester) async {
      await pumpKit(tester, _page(), preset: FormFactorPreset.desktop);
      await tester.tap(find.byType(EditableText).at(1));
      await tester.pump();
      Future<void> tab() async {
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pumpAndSettle();
      }

      await tab();
      expect(focusedStopId(), 'b.reveal');
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pumpAndSettle();
      expect(_hidden(tester), isFalse);
      // Back in the field it is still shown: that is what one looks at.
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tab();
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      expect(focusedStopId(), 'b');
      expect(_hidden(tester), isFalse);
      await tab();
      await tab();
      expect(focusedStopId(), 'c');
      expect(_hidden(tester), isTrue);
    },
  );

  testWidgets(
    'a remote gets to it, and the panel that a TV types in shows what the field shows',
    (tester) async {
      final entry = _Entry();
      await pumpKit(tester, _page(entry: entry), preset: FormFactorPreset.tv);
      await press(tester, 'DD');
      expect(focusedStopId(), 'b');
      await press(tester, 'O');
      await tester.pumpAndSettle();
      expect(entry.asked, [true]);
      await press(tester, 'R');
      expect(focusedStopId(), 'b.reveal');
      await press(tester, 'O');
      await tester.pumpAndSettle();
      expect(_hidden(tester), isFalse);
      await press(tester, 'L');
      expect(focusedStopId(), 'b');
      await press(tester, 'O');
      await tester.pumpAndSettle();
      expect(entry.asked, [true, false]);
      await press(tester, 'D');
      await tester.pumpAndSettle();
      expect(focusedStopId(), 'c');
      expect(_hidden(tester), isTrue);
    },
  );

  // A form is a list, which goes up and down only.
  for (final direction in TextDirection.values) {
    testWidgets(
      'in a form too, the arrows go to it and back: ${direction.name}',
      (tester) async {
        final (toEnd, toStart) = direction == TextDirection.ltr
            ? ('R', 'L')
            : ('L', 'R');
        await pumpKit(
          tester,
          FocusGroup(
            id: 'form',
            kind: FocusGroupKind.list,
            child: _page(entry: _Entry()),
          ),
          preset: FormFactorPreset.tv,
          direction: direction,
        );
        await press(tester, 'DD');
        expect(focusedStopId(), 'b');
        await press(tester, toStart);
        expect(focusedStopId(), 'b', reason: 'nothing stands before the text');
        await press(tester, toEnd);
        expect(focusedStopId(), 'b.reveal');
        await press(tester, 'O');
        await tester.pumpAndSettle();
        await press(tester, toEnd);
        expect(focusedStopId(), 'b.reveal', reason: 'nor after the eye');
        await press(tester, toStart);
        await tester.pumpAndSettle();
        expect(focusedStopId(), 'b');
        expect(_hidden(tester), isFalse, reason: 'the field was not left');
        await press(tester, '${toEnd}D');
        await tester.pumpAndSettle();
        expect(focusedStopId(), 'c');
        expect(_hidden(tester), isTrue);
      },
    );
  }

  testWidgets(
    "a remote's arrow back goes from the eye to its field in a form too, whose rows are a list, in both directions",
    (tester) async {
      for (final (direction, back) in const [
        (TextDirection.ltr, 'L'),
        (TextDirection.rtl, 'R'),
      ]) {
        await pumpKit(
          tester,
          FocusGroup(
            id: 'form',
            kind: FocusGroupKind.list,
            child: _page(entry: _Entry()),
          ),
          preset: FormFactorPreset.tv,
          direction: direction,
        );
        final page = tester.element(find.byType(NfTextField).first);
        FocusEngine.of(page)
            .focusStop(FocusMemory.routeKeyOf(page), 'b.reveal');
        await tester.pump();
        expect(focusedStopId(), 'b.reveal', reason: direction.name);
        await press(tester, back);
        expect(focusedStopId(), 'b', reason: direction.name);
      }
    },
  );

  testWidgets(
    'no eye without a name for it, nor in a field that hides nothing',
    (tester) async {
      await pumpKit(
        tester,
        Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            NfTextField(controller: TextEditingController(), obscure: true),
            NfTextField(
              controller: TextEditingController(),
              revealLabel: _show,
            ),
          ],
        ),
      );
      expect(find.byIcon(NfIcons.eye), findsNothing);
    },
  );

  // What a keyboard learns it offers in other apps, and may send away.
  testWidgets('a keyboard learns nothing from a password, shown or not, or '
      'from a web address, and goes on learning from a search', (tester) async {
    /// What the keyboard is told as the first field is typed in.
    Future<Object?> learns(NfTextField field) async {
      await pumpKit(tester, field);
      await tester.showKeyboard(find.byType(EditableText));
      return tester
          .testTextInput
          .setClientArgs!['enableIMEPersonalizedLearning'];
    }

    final password = NfTextField(
      controller: TextEditingController(),
      obscure: true,
      revealLabel: _show,
    );
    expect(await learns(password), isFalse);
    await tester.tap(_eye);
    await tester.pump();
    final shown = tester.widget<EditableText>(find.byType(EditableText));
    expect(shown.obscureText, isFalse);
    expect(shown.enableIMEPersonalizedLearning, isFalse);

    expect(
      await learns(
        NfTextField(
          controller: TextEditingController(),
          keyboardType: TextInputType.url,
        ),
      ),
      isFalse,
    );
    expect(
      await learns(
        NfTextField(controller: TextEditingController(), search: true),
      ),
      isTrue,
    );
  });

  testWidgets('a field that is off has an eye that is off', (tester) async {
    await withSemantics(tester, () async {
      await pumpKit(tester, _page(enabled: false));
      expect(tester.getSemantics(_eye), isSemantics(isEnabled: false));
      await tester.tap(_eye, warnIfMissed: false);
      await tester.pump();
      expect(_hidden(tester), isTrue);
    });
  });

  testWidgets(
    'its target is 48 for a finger, and nothing overflows at 200 % text, in either direction',
    (tester) async {
      for (final direction in TextDirection.values) {
        for (final preset in const [
          FormFactorPreset.phonePortrait,
          FormFactorPreset.desktop,
          FormFactorPreset.tv,
        ]) {
          await pumpKit(
            tester,
            _page(),
            preset: preset,
            direction: direction,
            textScale: 2,
          );
          expect(tester.takeException(), isNull);
          final field = tester.getRect(find.byType(EditableText).at(1));
          final eye = tester.getCenter(find.byIcon(NfIcons.eye));
          expect(
            direction == TextDirection.ltr
                ? eye.dx > field.right
                : eye.dx < field.left,
            isTrue,
            reason: '${preset.name} ${direction.name}: after the text',
          );
        }
      }
      await pumpKit(tester, _page());
      final button = tester.getSize(
        find.ancestor(
          of: find.byIcon(NfIcons.eye),
          matching: find.byType(NfIconButton),
        ),
      );
      expect(button.height, greaterThanOrEqualTo(48));
      expect(button.width, greaterThanOrEqualTo(48));
    },
  );
}
