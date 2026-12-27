import 'dart:async' show unawaited;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nightfall/nightfall.dart';
import 'package:sky_test/sky_test.dart';

import '../support/kit_harness.dart';
import '../support/overlay_support.dart';

/// A form with one field that calls itself wrong, by [error].
class _Form extends StatefulWidget {
  const _Form({this.error, this.busy = false, this.three = false});

  final String? error;
  final bool busy;

  /// Whether there is a way on besides the main button.
  final bool three;

  @override
  State<_Form> createState() => _FormState();
}

class _FormState extends State<_Form> {
  final TextEditingController _text = TextEditingController();

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => NfForm(
    help: 'The address of your own service.',
    fields: [
      NfTextField(
        controller: _text,
        label: 'Address',
        error: widget.error,
        autofocus: true,
        stopId: 'address',
      ),
    ],
    actions: [
      NfAlertAction(
        id: 'cancel',
        label: 'Cancel',
        onPressed: () => NfForm.close(context),
      ),
      if (widget.three)
        const NfAlertAction(
          id: 'anyway',
          label: 'Save anyway',
          onPressed: _noop,
        ),
      NfAlertAction(
        id: 'save',
        label: 'Save',
        role: NfAlertRole.main,
        busy: widget.busy,
        onPressed: () => NfForm.close(context, _text.text),
      ),
    ],
  );
}

void _noop() {}

/// Opens [form] by Enter on a control, and returns what it closes with.
Future<List<Object?>> _open(
  WidgetTester tester, {
  Widget form = const _Form(),
  FormFactorPreset preset = FormFactorPreset.desktop,
  TextDirection direction = TextDirection.ltr,
  double textScale = 1,
}) async {
  final closed = <Object?>[];
  await openWith(
    tester,
    (context) => unawaited(
      showNfForm<String>(
        context,
        title: 'Custom address',
        builder: (_) => form,
      ).then(closed.add),
    ),
    preset: preset,
    direction: direction,
    textScale: textScale,
  );
  return closed;
}

void main() {
  for (final (preset, surface) in [
    (FormFactorPreset.phonePortrait, NfSheetSurface),
    (FormFactorPreset.phoneLandscape, NfSheetSurface),
    (FormFactorPreset.tabletPortrait, NfDialogSurface),
    (FormFactorPreset.desktop, NfDialogSurface),
    (FormFactorPreset.tv, NfTvPanelSurface),
  ]) {
    testWidgets('a form opens as a $surface on ${preset.name}, in its field, '
        'and gives the focus back', (tester) async {
      final closed = await _open(tester, preset: preset);

      expect(find.byType(surface), findsOneWidget);
      expect(find.text('Custom address'), findsOneWidget);
      expect(focusedStopId(), 'address');

      await press(tester, 'B');
      await tester.pumpAndSettle();
      // Off a TV the first Back may only have put the keyboard away.
      if (closed.isEmpty) {
        await press(tester, 'B');
        await tester.pumpAndSettle();
      }
      expect(closed, [null]);
      expect(focusedStopId(), 'opener');
    });
  }

  testWidgets('it closes with what its button hands over', (tester) async {
    final closed = await _open(tester);
    await tester.enterText(find.byType(EditableText), 'dns.example');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(closed, ['dns.example']);
    expect(find.byType(NfForm), findsNothing);
  });

  testWidgets('done while something lies over it, it goes from under that and '
      'hands its value over', (tester) async {
    late BuildContext inside;
    final closed = await _open(
      tester,
      form: Builder(
        builder: (context) {
          inside = context;
          return const _Form();
        },
      ),
    );
    unawaited(confirmNf(inside, title: 'Over it', confirmLabel: 'Yes'));
    await tester.pumpAndSettle();

    NfForm.close(inside, 'dns.example');
    NfForm.close(inside, 'once more');
    await tester.pumpAndSettle();
    expect(closed, ['dns.example']);
    expect(find.byType(NfForm), findsNothing);
    expect(find.text('Over it'), findsOneWidget);

    await press(tester, 'B');
    await tester.pumpAndSettle();
    expect(find.text('Over it'), findsNothing);
    expect(focusedStopId(), 'opener');
  });

  for (final direction in TextDirection.values) {
    testWidgets('on a TV the arrows walk field and buttons, and none leaves '
        'the form · ${direction.name}', (tester) async {
      await _open(
        tester,
        form: const _Form(three: true),
        preset: FormFactorPreset.tv,
        direction: direction,
      );
      final (on, back) = direction == TextDirection.ltr
          ? ('R', 'L')
          : ('L', 'R');
      expect(focusedStopId(), 'address');
      // The button under the middle of the field, as anywhere.
      await press(tester, 'D');
      expect(focusedStopId(), 'form.anyway');
      await press(tester, back);
      expect(focusedStopId(), 'form.cancel');
      await press(tester, back);
      expect(focusedStopId(), 'form.cancel');
      await press(tester, '$on$on');
      expect(focusedStopId(), 'form.save');
      await press(tester, on);
      expect(focusedStopId(), 'form.save');
      await press(tester, 'D');
      expect(focusedStopId(), 'form.save');
      await press(tester, back);
      expect(focusedStopId(), 'form.anyway');
      await press(tester, 'U');
      expect(focusedStopId(), 'address');
      await press(tester, 'U');
      expect(focusedStopId(), 'address');
    });
  }

  testWidgets('its buttons are at the end, and at the start on a TV; the main '
      'one is filled off a TV', (tester) async {
    await _open(tester);
    NfButton button(String label) =>
        tester.widget(find.widgetWithText(NfButton, label));
    expect(button('Cancel').style, NfButtonStyle.text);
    expect(button('Save').style, NfButtonStyle.filled);
    final field = tester.getRect(find.byType(NfTextField));
    expect(
      tester.getRect(find.widgetWithText(NfButton, 'Save')).right,
      field.right,
    );

    await _open(tester, preset: FormFactorPreset.tv);
    expect(button('Cancel').style, NfButtonStyle.tonal);
    expect(button('Save').style, NfButtonStyle.tonal);
    expect(
      tester.getRect(find.widgetWithText(NfButton, 'Cancel')).left,
      tester.getRect(find.byType(NfTextField)).left,
    );
  });

  // The keyboard of a phone held sideways leaves about a line: what is typed in
  // is what has to be seen.
  for (final (preset, keyboard) in [
    (FormFactorPreset.phonePortrait, 300.0),
    (FormFactorPreset.phoneLandscape, 210.0),
  ]) {
    for (final scale in [1.0, 2.0]) {
      testWidgets(
        'the field, and what is wrong with it, stay in sight over the '
        'keyboard · ${preset.name} · text x $scale',
        (tester) async {
          await _open(
            tester,
            form: const _Form(
              error: 'dns.example doesn’t answer.',
              three: true,
            ),
            preset: preset,
            textScale: scale,
          );
          tester.view.viewInsets = FakeViewPadding(
            bottom: keyboard * tester.view.devicePixelRatio,
          );
          addTearDown(tester.view.resetViewInsets);
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);

          final height =
              tester.view.physicalSize.height / tester.view.devicePixelRatio;
          final field = tester.getRect(find.byType(EditableText));
          expect(field.bottom, lessThanOrEqualTo(height - keyboard));
          expect(find.byType(EditableText).hitTestable(), findsOneWidget);
          final fault = find.text('dns.example doesn’t answer.');
          // Lying down, a phone with text of twice the size has room for the
          // field alone.
          if (preset == FormFactorPreset.phoneLandscape && scale == 2) {
            await tester.ensureVisible(fault);
            await tester.pumpAndSettle();
          }
          expect(
            tester.getRect(fault).top,
            lessThan(height - keyboard),
            reason: 'its first line, at the least',
          );

          // The buttons are a scroll away at most.
          final save = find.widgetWithText(NfButton, 'Save');
          await tester.ensureVisible(save);
          await tester.pumpAndSettle();
          expect(save.hitTestable(), findsOneWidget);
        },
      );
    }
  }

  testWidgets('a busy button takes no press, and keeps the focus', (
    tester,
  ) async {
    // Busy once the form has settled: a spinner never does.
    final busy = ValueNotifier(false);
    addTearDown(busy.dispose);
    final closed = await _open(
      tester,
      form: ValueListenableBuilder(
        valueListenable: busy,
        builder: (_, value, _) => _Form(busy: value),
      ),
      preset: FormFactorPreset.tv,
    );
    busy.value = true;
    await tester.pump();
    await press(tester, 'DR');
    expect(focusedStopId(), 'form.save');
    await press(tester, 'O');
    await tester.pump(const Duration(milliseconds: 300));
    expect(closed, isEmpty);
    expect(focusedStopId(), 'form.save');
  });

  kitGolden(
    'nf_form',
    () => const _FormSpecimen(),
  ); // A form at rest, one with an error and three buttons, one that is busy
}

/// Three forms as an open route holds them, without its scrim.
class _FormSpecimen extends StatelessWidget {
  const _FormSpecimen();

  @override
  Widget build(BuildContext context) {
    final tokens = context.nf;
    Widget form(Widget content) => Padding(
      padding: EdgeInsets.all(tokens.spacing.s16),
      child: ExcludeFocus(
        child: tokens.device == DeviceClass.tv
            ? SizedBox(
                height: 320,
                child: NfTvPanelSurface(
                  title: 'Custom address',
                  child: content,
                ),
              )
            : NfDialogSurface(title: 'Custom address', child: content),
      ),
    );
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: SizedBox(
        width: 600,
        child: Column(
          children: [
            form(const _Form()),
            form(
              const _Form(error: 'dns.example doesn’t answer.', three: true),
            ),
            form(const _Form(busy: true)),
          ],
        ),
      ),
    );
  }
}
