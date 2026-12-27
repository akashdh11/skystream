import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nightfall/nightfall.dart';
import 'package:sky_test/sky_test.dart';

import '../../support/kit_harness.dart';
import '../../support/probes.dart';

// Plan 3S, Task 3S-2 (E3): the button shaped like the search field.

const String _hint = 'Search movies and shows';

final Finder _button = find.byType(NfFieldButton);
final Finder _field = find.byType(NfTextField);

void _none() {}

/// The box that paints [of]'s fill and outline.
Finder _surfaceOf(Finder of) => find
    .descendant(of: of, matching: find.byKey(const ValueKey('nf.surface')))
    .first;

/// The words of the hint in [of].
Finder _hintIn(Finder of) =>
    find.descendant(of: of, matching: find.text(_hint));

/// The magnifier in [of].
Finder _glyphIn(Finder of) =>
    find.descendant(of: of, matching: find.byIcon(NfIcons.search));

/// The paragraph that lays out the hint in [of], in the colour it is drawn in.
RenderParagraph _paragraph(WidgetTester tester, Finder of) =>
    tester.renderObject<RenderParagraph>(
      find.descendant(of: _hintIn(of), matching: find.byType(RichText)),
    );

/// How [of] draws its box and what is in it: the fill, the outline and the
/// corners, the box's size, where the glyph and the hint lie in it from its
/// start edge, and their colours.
List<Object?> _drawn(WidgetTester tester, Finder of, TextDirection direction) {
  final surface = _surfaceOf(of);
  final decoration =
      tester.widget<DecoratedBox>(surface).decoration as BoxDecoration;
  final box = tester.getRect(surface);
  double fromStart(Rect part) => direction == TextDirection.ltr
      ? part.left - box.left
      : box.right - part.right;
  final glyph = tester.getRect(_glyphIn(of));
  final hint = tester.getRect(_hintIn(of));
  return [
    decoration.color,
    decoration.border,
    decoration.borderRadius,
    box.size,
    fromStart(glyph),
    glyph.center.dy - box.center.dy,
    glyph.size,
    fromStart(hint),
    hint.center.dy - box.center.dy,
    tester.widget<Icon>(_glyphIn(of)).color,
    _paragraph(tester, of).text.style!.color,
    _paragraph(tester, of).text.style!.fontSize,
  ];
}

void main() {
  testWidgets(
    'it is drawn as an empty search field with a magnifier is, a pill: the box, its height, the glyph, the hint and their places',
    (tester) async {
      final controller = TextEditingController();
      addTearDown(controller.dispose);
      for (final preset in FormFactorPreset.values) {
        for (final direction in TextDirection.values) {
          await pumpKit(
            tester,
            Center(
              child: SizedBox(
                width: 320,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  spacing: 24,
                  children: [
                    NfTextField(
                      controller: controller,
                      hint: _hint,
                      leading: NfIcons.search,
                      search: true,
                    ),
                    const NfFieldButton(hint: _hint, onPressed: _none),
                  ],
                ),
              ),
            ),
            preset: preset,
            direction: direction,
          );
          final why = '${preset.name} ${direction.name}';
          expect(
            _drawn(tester, _button, direction),
            _drawn(tester, _field, direction),
            reason: why,
          );
          // The pill that is drawn is the one the ink and the ring follow.
          final height = tester.getSize(_surfaceOf(_button)).height;
          expect(
            (tester.widget<DecoratedBox>(_surfaceOf(_button)).decoration
                    as BoxDecoration)
                .borderRadius,
            BorderRadius.circular(height / 2),
            reason: why,
          );
          final ink = tester.widget<NfInteractive>(
            find.descendant(of: _button, matching: find.byType(NfInteractive)),
          );
          final box = Offset.zero & tester.getSize(_button);
          expect(
            ink.shape
                .getOuterPath(box)
                .contains(box.topLeft + const Offset(3, 3)),
            isFalse,
            reason: why,
          );
        }
      }
    },
  );

  testWidgets(
    'on a TV it takes the focused field\'s white, with its hint and glyph, and never grows; OK opens the search',
    (tester) async {
      var pressed = 0;
      final controller = TextEditingController();
      addTearDown(controller.dispose);
      await pumpKit(
        tester,
        Center(
          child: SizedBox(
            width: 320,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              spacing: 24,
              children: [
                NfTextField(
                  controller: controller,
                  hint: _hint,
                  leading: NfIcons.search,
                  search: true,
                  stopId: 'field',
                  autofocus: true,
                ),
                NfFieldButton(
                  hint: _hint,
                  onPressed: () => pressed++,
                  stopId: 'button',
                ),
              ],
            ),
          ),
        ),
        preset: FormFactorPreset.tv,
      );
      expectFocus('field');
      final focused = _drawn(tester, _field, TextDirection.ltr);
      await press(tester, 'D');
      expectFocus('button');
      expect(_drawn(tester, _button, TextDirection.ltr), focused);
      expect(surfaceColor(tester, _button), const Color(0xFFF5F5F5));
      expect(
        [visualScale(tester, _button), ringVisible(tester, _button)],
        [1.0, isFalse],
      );
      await press(tester, 'O');
      expect(pressed, 1);
    },
  );

  testWidgets('it takes focus as it first builds, where it is told to', (
    tester,
  ) async {
    for (final autofocus in [true, false]) {
      await pumpKit(
        tester,
        Center(
          child: SizedBox(
            width: 320,
            child: NfFieldButton(
              hint: _hint,
              onPressed: _none,
              stopId: 'button',
              autofocus: autofocus,
            ),
          ),
        ),
        preset: FormFactorPreset.tv,
      );
      expect(focusedStopId(), autofocus ? 'button' : null);
    }
  });

  testWidgets(
    'off a TV a tap and Enter press it, a pointer and the keyboard show on it as on a button, and its ring lies inside its edge',
    (tester) async {
      var pressed = 0;
      await pumpKit(
        tester,
        Center(
          child: SizedBox(
            width: 320,
            child: NfFieldButton(hint: _hint, onPressed: () => pressed++),
          ),
        ),
        preset: FormFactorPreset.desktop,
      );
      await tester.tap(_button);
      expect(pressed, 1);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump(const Duration(milliseconds: 200));
      expect(ringVisible(tester, _button), isTrue);
      expect(
        tester
            .widget<NfFocusRing>(
              find.descendant(of: _button, matching: find.byType(NfFocusRing)),
            )
            .placement,
        NfRingPlacement.inset,
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      expect(pressed, 2);
      await hover(tester, _button);
      expect(visualScale(tester, _button), 1.0);
      expect(
        surfaceBorder(tester, _button),
        Border.all(color: const Color(0xFF666666), width: 1),
        reason: 'the edge at rest, and no outline of a field that could be typed in',
      );
    },
  );

  testWidgets(
    'a screen reader hears one button, named by the hint or by its own name alone, and never a text field',
    (tester) async {
      final handle = tester.ensureSemantics();
      for (final (own, said) in [(null, _hint), ('Search', 'Search')]) {
        await pumpKit(
          tester,
          Center(
            child: SizedBox(
              width: 320,
              child: NfFieldButton(
                hint: _hint,
                semanticLabel: own,
                onPressed: _none,
              ),
            ),
          ),
        );
        expect(
          tester.getSemantics(_button),
          isSemantics(
            label: said,
            isButton: true,
            hasTapAction: true,
            hasEnabledState: true,
            isEnabled: true,
            isFocusable: true,
          ),
        );
        expect(
          find.semantics.byPredicate(
            (node) => node.flagsCollection.isTextField,
            describeMatch: (_) => 'text fields',
          ),
          findsNothing,
        );
      }
      handle.dispose();
    },
  );

  testWidgets(
    'with no onPressed it is dimmed as a disabled field, and no key reaches it',
    (tester) async {
      final controller = TextEditingController();
      addTearDown(controller.dispose);
      await pumpKit(
        tester,
        Center(
          child: SizedBox(
            width: 320,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              spacing: 24,
              children: [
                const NfButton(
                  label: 'Before',
                  onPressed: _none,
                  autofocus: true,
                ),
                NfTextField(
                  controller: controller,
                  hint: _hint,
                  leading: NfIcons.search,
                  search: true,
                  enabled: false,
                ),
                const NfFieldButton(hint: _hint, onPressed: null),
                const NfButton(label: 'After', onPressed: _none),
              ],
            ),
          ),
        ),
        preset: FormFactorPreset.desktop,
      );
      expect(
        _drawn(tester, _button, TextDirection.ltr),
        _drawn(tester, _field, TextDirection.ltr),
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      expect(
        FocusManager.instance.primaryFocus?.context
            ?.findAncestorWidgetOfExactType<NfButton>()
            ?.label,
        'After',
      );
    },
  );

  testWidgets(
    'at a height of its own it keeps a 48 dp tap target by touch, and grows with its line, never past its room',
    (tester) async {
      final handle = tester.ensureSemantics();
      // The box as it is asked for, and at 200 % text, as high as its line.
      for (final (preset, height, large, target) in [
        (FormFactorPreset.phonePortrait, 40.0, 44.0, 48.0),
        (FormFactorPreset.tabletPortrait, 40.0, 48.0, 48.0),
        (FormFactorPreset.desktop, 40.0, 48.0, 40.0),
        // A TV's text keeps its size.
        (FormFactorPreset.tv, 30.0, 30.0, 30.0),
      ]) {
        for (final direction in TextDirection.values) {
          for (final (textScale, box) in [(1.0, height), (2.0, large)]) {
            final why = '${preset.name} ${direction.name} at $textScale';
            await pumpKit(
              tester,
              Center(
                child: SizedBox(
                  width: 160,
                  child: NfFieldButton(
                    hint: _hint,
                    height: height,
                    onPressed: _none,
                  ),
                ),
              ),
              preset: preset,
              direction: direction,
              textScale: textScale,
            );
            expect(tester.takeException(), isNull, reason: why);
            expect(
              tester.getSize(_surfaceOf(_button)),
              Size(160, box),
              reason: why,
            );
            expect(
              tester.getSize(_button),
              Size(160, box > target ? box : target),
              reason: why,
            );
            // The ink and the ring follow the box inside the target.
            final ink = tester.widget<NfInteractive>(
              find.descendant(
                of: _button,
                matching: find.byType(NfInteractive),
              ),
            );
            expect(
              ink.shape
                  .getOuterPath(Offset.zero & tester.getSize(_button))
                  .getBounds(),
              tester
                  .getRect(_surfaceOf(_button))
                  .shift(-tester.getTopLeft(_button)),
              reason: why,
            );
            // Too long for 160 dp: the hint is cut, inside the box.
            expect(_paragraph(tester, _button).didExceedMaxLines, isTrue);
            final hint = tester.getRect(_hintIn(_button));
            final surface = tester.getRect(_surfaceOf(_button));
            expect(
              [
                hint.left >= surface.left + 16,
                hint.right <= surface.right - 16,
              ],
              [isTrue, isTrue],
              reason: why,
            );
          }
        }
        if (!preset.isTv) {
          await expectLater(tester, meetsGuideline(textContrastGuideline));
        }
        if (target == 48) {
          await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        }
      }
      handle.dispose();
    },
  );

  kitGolden('nf_field_button', () => const _Specimen());

  testWidgets(
    'the golden specimen is drawn on every preset, in both directions, inside the window, and rests',
    (tester) async {
      for (final preset in const [
        FormFactorPreset.phonePortrait,
        FormFactorPreset.desktop,
        FormFactorPreset.tv,
      ]) {
        for (final direction in TextDirection.values) {
          final why = '${preset.name} ${direction.name}';
          final shot = await pumpSpecimen(
            tester,
            const _Specimen(),
            preset: preset,
            direction: direction,
          );
          expect(tester.takeException(), isNull, reason: why);
          expect(_button, findsNWidgets(3), reason: why);
          final window =
              tester.view.physicalSize / tester.view.devicePixelRatio;
          expect(
            (Offset.zero & window).intersect(tester.getRect(shot)),
            tester.getRect(shot),
            reason: why,
          );
          expect(tester.binding.hasScheduledFrame, isFalse, reason: why);
        }
      }
    },
  );
}

/// The golden's specimen: a header's row, the button at the height of the pill
/// beside it; the button at a field's height, over the field it stands for;
/// and a disabled one.
class _Specimen extends StatefulWidget {
  const _Specimen();

  @override
  State<_Specimen> createState() => _SpecimenState();
}

class _SpecimenState extends State<_Specimen> {
  final TextEditingController _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(16),
    child: SizedBox(
      width: 340,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        spacing: 12,
        children: [
          Row(
            spacing: 8,
            children: [
              Expanded(
                child: NfFieldButton(
                  hint: _hint,
                  height: context.nf.sizes.buttonM,
                  onPressed: _none,
                ),
              ),
              const NfButton(
                label: 'Filters',
                icon: NfIcons.filter,
                onPressed: _none,
              ),
            ],
          ),
          const NfFieldButton(hint: _hint, onPressed: _none),
          NfTextField(
            controller: _controller,
            hint: _hint,
            leading: NfIcons.search,
            search: true,
          ),
          const NfFieldButton(hint: _hint, onPressed: null),
        ],
      ),
    ),
  );
}
