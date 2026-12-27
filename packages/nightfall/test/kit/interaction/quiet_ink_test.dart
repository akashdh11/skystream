// Plan 7C, Task 1 (F8, 7C-R8): quiet text stays readable under the pointer and
// the focus, and an empty field can be found.
//
// Text-3 holds 4.5:1 at rest on the surfaces it is used on, and falls under it
// on most of them once the hover (8 %), focus or press (10 %) layer lies over
// them. What is judged here is what the kit draws: the ink is read off each
// control in each state, and the surface it lies on is the control's with the
// layer of that state. A TV paints no layer and fills with white instead, whose
// inks `nf_foundations_test.dart` judges.
import 'dart:math' as math;

import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nightfall/nightfall.dart';
import 'package:sky_test/sky_test.dart';

import '../../support/contrast.dart';
import '../../support/kit_harness.dart';
import '../../support/probes.dart';

const NfColors _c = NfColors();

/// The states a control paints a layer in, and none.
const List<WidgetState?> _states = [
  null,
  WidgetState.hovered,
  WidgetState.focused,
  WidgetState.pressed,
];

/// [surface] with what [state] lays over it.
Color _under(WidgetState? state, Color surface) {
  final layer = state == null
      ? null
      : NfStateLayer.colorFor(
          {state},
          content: _c.text1,
          alphas: const NfStates(),
        );
  return layer == null ? surface : Color.alphaBlend(layer, surface);
}

/// The colour that [words] are drawn in, a part of a line too.
Color _inkOf(WidgetTester tester, String words) {
  for (final paragraph in tester.renderObjectList<RenderParagraph>(
    find.byType(RichText),
  )) {
    Color? ink;
    void read(InlineSpan span, TextStyle? above) {
      if (span is! TextSpan) return;
      final style = above?.merge(span.style) ?? span.style;
      if (span.text?.contains(words) ?? false) ink = style?.color;
      for (final child in span.children ?? const <InlineSpan>[]) {
        read(child, style);
      }
    }

    read(paragraph.text, null);
    if (ink case final ink?) return ink;
  }
  throw TestFailure('nothing says "$words"');
}

/// Puts the one control on the page, whose words [on] are, in [state].
Future<void> _put(WidgetTester tester, WidgetState? state, Finder on) async {
  switch (state) {
    case WidgetState.hovered:
      await hover(tester, on);
    case WidgetState.focused:
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    case WidgetState.pressed:
      final finger = await tester.startGesture(tester.getCenter(on));
      addTearDown(finger.cancel);
      // A press shows once it can't be the start of a scroll.
      await tester.pump(const Duration(milliseconds: 200));
    default:
  }
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
}

/// The kit's quiet text that lies in a control: the control, the words, and the
/// surfaces it is used on.
final List<({String name, Widget control, List<String> quiet, List<Color> on})>
_pairs = [
  (
    name: "a field button's hint",
    control: NfFieldButton(hint: 'Search', onPressed: () {}),
    quiet: ['Search'],
    on: [_c.surface2],
  ),
  (
    name: "a status chip's word",
    control: NfStatusChip(
      label: 'Cinemeta',
      kind: NfStatusChipKind.empty,
      value: 'Nothing',
      onPressed: () {},
    ),
    quiet: ['Nothing'],
    on: [_c.surface2],
  ),
  (
    name: "a media row's captions",
    control: NfMediaRow(
      title: 'Glass Harbor',
      art: const ColoredBox(color: Color(0xFF335577)),
      status: const NfMediaRowStatus(
        icon: NfIcons.download,
        text: 'Downloading',
        detail: '1.9 GB',
      ),
      note: 'Two episodes',
      progress: const NfMediaRowProgress(
        value: .4,
        caption: '0.8 GB so far',
        percent: '42%',
      ),
      onTap: () {},
      stopId: 'row',
    ),
    // The figure at the bar's end is text-2 in every state.
    quiet: ['1.9 GB', 'Two episodes', '0.8 GB so far'],
    on: [_c.base],
  ),
  (
    name: "an extension's that is off",
    control: NfExtensionRow(
      name: 'Orbit',
      version: '3.2.0',
      line: const NfExtensionLine('Films and series'),
      note: const NfExtensionLine('Off'),
      dimmed: true,
      onTap: () {},
      stopId: 'row',
    ),
    quiet: ['3.2.0', 'Films and series', 'Off'],
    on: [_c.surface1],
  ),
];

void main() {
  for (final (:name, :control, :quiet, :on) in _pairs) {
    for (final state in _states) {
      testWidgets(
        '$name has 4.5:1 ${state == null ? 'at rest' : 'while ${state.name}'}, on a phone and on a desktop',
        (tester) async {
          for (final preset in [
            FormFactorPreset.phonePortrait,
            FormFactorPreset.desktop,
          ]) {
            await pumpKit(
              tester,
              Center(child: SizedBox(width: 360, child: control)),
              preset: preset,
            );
            await _put(tester, state, find.byWidget(control));
            for (final words in quiet) {
              final ink = _inkOf(tester, words);
              expect(
                ink,
                state == null ? _c.text3 : _c.text2,
                reason: '"$words" on ${preset.name}',
              );
              for (final surface in on) {
                expect(
                  contrastRatio(ink, _under(state, surface)),
                  greaterThanOrEqualTo(4.5),
                  reason: '"$words" on $surface, ${preset.name}',
                );
              }
            }
          }
        },
      );
    }
  }

  for (final preset in [
    FormFactorPreset.phonePortrait,
    FormFactorPreset.desktop,
    FormFactorPreset.tv,
  ]) {
    for (final search in [false, true]) {
      testWidgets(
        "the edge of a ${search ? 'search' : 'form'}'s field has 3:1 against its page and its own fill, at rest, hovered and focused: ${preset.name}",
        (tester) async {
          final typed = TextEditingController();
          addTearDown(typed.dispose);
          final field = NfTextField(
            controller: typed,
            hint: 'Address',
            search: search,
          );
          await pumpKit(
            tester,
            Center(child: SizedBox(width: 320, child: field)),
            preset: preset,
          );
          Color edge() => switch (surfaceBorder(tester, find.byWidget(field))) {
            Border(:final top) => top.color,
            final other => throw TestFailure('no edge: $other'),
          };
          void stands(String when) {
            for (final beside in [
              // A page, a page's card, a sheet or a dialog, and the fill.
              _c.base,
              _c.surface1,
              _c.sheet,
              surfaceColor(tester, find.byWidget(field))!,
            ]) {
              expect(
                contrastRatio(edge(), beside),
                greaterThanOrEqualTo(3),
                reason: '$when on $beside',
              );
            }
          }

          stands('at rest');
          final resting = edge();
          // A TV fills the field with white instead.
          if (preset.isTv) return;
          await hover(tester, find.byWidget(field));
          stands('hovered');
          expect(edge(), isNot(resting), reason: 'the hover still shows');
          await tester.tap(find.byWidget(field));
          await tester.pump();
          stands('focused');
        },
      );
    }
  }

  test('the layers judged here are the heaviest there are but for a drag', () {
    const states = NfStates();
    expect(
      math.max(states.hover, math.max(states.focus, states.pressed)),
      lessThanOrEqualTo(.1),
    );
  });
}
