import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nightfall/nightfall.dart';
import 'package:sky_test/sky_test.dart';

import '../../support/kit_harness.dart';
import '../../support/probes.dart';

// Plan 3C, Task 3C-4 (Ruling 3C-19): the picker pill, the input and status
// chips and the count badge.

const Color _surface2 = Color(0xFF141414);
const Color _surface4 = Color(0xFF232323);
const Color _hairline = Color(0x14FFFFFF);
const Color _outline = Color(0xFF3D3D3D);
const Color _text1 = Color(0xFFF5F5F5);
const Color _text3 = Color(0xFF808080);
const Color _accent = Color(0xFFE6E6E6);
const Color _dangerText = Color(0xFFFF8A8A);
const Color _dangerOnWhite = Color(0xFFB3261E);
const Color _black = Color(0xFF000000);

final Finder _pill = find.byType(NfPickerPill);
final Finder _input = find.byType(NfInputChip);
final Finder _status = find.byType(NfStatusChip);
final Finder _badge = find.byType(NfCountBadge);

void _none() {}

/// The box that paints [of]'s fill and outline.
Finder _surfaceOf(Finder of) =>
    find.descendant(of: of, matching: find.byKey(const ValueKey('nf.surface')));

/// The style of the one `Text` that says [text].
TextStyle _style(WidgetTester tester, String text) =>
    tester.widget<Text>(find.text(text)).style!;

/// The colour of the one `Icon` that draws [icon].
Color? _iconColor(WidgetTester tester, IconData icon) =>
    tester.widget<Icon>(find.byIcon(icon)).color;

/// The paragraph that lays out the one `Text` that says [text].
RenderParagraph _paragraph(WidgetTester tester, String text) =>
    tester.renderObject<RenderParagraph>(find.text(text));

/// The focus stops at or below [of].
Finder _stopsIn(Finder of) =>
    find.descendant(of: of, matching: find.byType(FocusStop));

/// Gives focus to the one stop at or below [of], as a key that reached it
/// would, and draws the frame.
Future<void> _focus(WidgetTester tester, Finder of) async {
  tester.widget<FocusStop>(_stopsIn(of)).focusNode.requestFocus();
  await tester.pump();
}

/// The outline that the ink and the ring of [control] follow, in the
/// coordinates of the control's box.
Rect _inkOutline(WidgetTester tester, Finder control) {
  final box = tester.getSize(control);
  final ink = tester.widget<NfInteractive>(
    find.descendant(of: control, matching: find.byType(NfInteractive)),
  );
  return ink.shape
      .getOuterPath(Rect.fromLTWH(0, 0, box.width, box.height))
      .getBounds();
}

void main() {
  testWidgets(
    'the picker pill is surface2 with a hairline, fully round, its label then a chevron down, ellipsized past 280 dp',
    (tester) async {
      const long = 'A provider whose name is far longer than any pill shows';
      for (final (preset, height, hairline, reach, gap, glyph, size, most) in [
        (
          FormFactorPreset.phonePortrait,
          40.0,
          1.0,
          16.0,
          8.0,
          18.0,
          14.0,
          280.0,
        ),
        (FormFactorPreset.desktop, 40.0, 1.0, 16.0, 8.0, 18.0, 14.0, 280.0),
        // The board's px halved: buttonM 60, the hairline 1.5, the padding 24,
        // the gap 12, the glyph 26, the label 22 and the cut 400.
        (FormFactorPreset.tv, 30.0, 0.75, 12.0, 6.0, 13.0, 11.0, 200.0),
      ]) {
        final why = preset.name;
        await pumpKit(
          tester,
          const Center(
            child: NfPickerPill(label: 'Nimbus', onPressed: _none),
          ),
          preset: preset,
        );
        final surface = _surfaceOf(_pill);
        final decoration =
            tester.widget<DecoratedBox>(surface).decoration as BoxDecoration;
        expect(
          [
            decoration.color,
            decoration.border,
            decoration.borderRadius,
            tester.getSize(surface).height,
          ],
          [
            _surface2,
            Border.all(color: _hairline, width: hairline),
            BorderRadius.circular(height / 2),
            height,
          ],
          reason: why,
        );
        final style = _style(tester, 'Nimbus');
        final chevron = tester.widget<Icon>(find.byIcon(NfIcons.chevronDown));
        expect(
          [
            style.fontSize,
            style.fontWeight,
            style.color,
            chevron.size,
            chevron.color,
          ],
          [size, FontWeight.w600, _text1, glyph, _text1],
          reason: why,
        );
        // The label, then the chevron, each end padded alike.
        final box = tester.getRect(surface);
        final label = tester.getRect(find.text('Nimbus'));
        final icon = tester.getRect(find.byIcon(NfIcons.chevronDown));
        expect(
          [
            label.left - box.left,
            icon.left - label.right,
            box.right - icon.right,
          ],
          [reach, gap, reach],
          reason: why,
        );
        expect(_paragraph(tester, 'Nimbus').didExceedMaxLines, isFalse);
        // A label wider than the cut is laid out at the cut, with an ellipsis.
        await pumpKit(
          tester,
          const Center(
            child: NfPickerPill(label: long, onPressed: _none),
          ),
          preset: preset,
        );
        final cut = _paragraph(tester, long);
        expect(
          [cut.constraints.maxWidth, cut.size.width, cut.didExceedMaxLines],
          [most, most, isTrue],
          reason: why,
        );
        expect(
          tester.getSize(_surfaceOf(_pill)).width,
          reach + most + gap + glyph + reach,
          reason: why,
        );
      }
    },
  );

  testWidgets(
    'the pill on a TV turns white with black content at ×1.1 when focused',
    (tester) async {
      await pumpKit(
        tester,
        const Center(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 24,
            children: [
              NfPickerPill(label: 'Nimbus', onPressed: _none, autofocus: true),
              NfButton(label: 'Other', onPressed: _none),
            ],
          ),
        ),
        preset: FormFactorPreset.tv,
      );
      await tester.pumpAndSettle();
      expect(
        [
          surfaceColor(tester, _pill),
          surfaceBorder(tester, _pill),
          _style(tester, 'Nimbus').color,
          _iconColor(tester, NfIcons.chevronDown),
          visualScale(tester, _pill),
          ringVisible(tester, _pill),
        ],
        [_text1, null, _black, _black, 1.1, false],
      );
      // Focus moves on: the pill rests again, surface2 with its hairline.
      await press(tester, 'R');
      await tester.pumpAndSettle();
      expect(
        [
          surfaceColor(tester, _pill),
          surfaceBorder(tester, _pill),
          _style(tester, 'Nimbus').color,
          _iconColor(tester, NfIcons.chevronDown),
          visualScale(tester, _pill),
        ],
        [
          _surface2,
          Border.all(color: _hairline, width: 0.75),
          _text1,
          _text1,
          1.0,
        ],
      );
    },
  );

  testWidgets(
    "an input chip with onRemove is one stop named '<label>, <removeLabel>', whose tap and OK call onRemove",
    (tester) async {
      final handle = tester.ensureSemantics();
      for (final (preset, check) in [
        (FormFactorPreset.desktop, 18.0),
        (FormFactorPreset.tv, 12.5), // tvPx(25)
      ]) {
        final why = preset.name;
        var removed = 0;
        await pumpKit(
          tester,
          Center(
            child: NfInputChip(
              label: 'Action',
              onRemove: () => removed++,
              removeLabel: 'Remove',
              stopId: 'filters.action',
            ),
          ),
          preset: preset,
        );
        expect(_stopsIn(_input), findsOneWidget, reason: why);
        expect(
          tester.widget<FocusStop>(_stopsIn(_input)).id,
          'filters.action',
          reason: why,
        );
        expect(surfaceColor(tester, _input), _surface2, reason: why);
        expect(
          find.descendant(of: _input, matching: find.byType(NfInteractive)),
          findsOneWidget,
          reason: why,
        );
        expect(
          tester.getSemantics(_input),
          isSemantics(
            isButton: true,
            label: 'Action, Remove',
            hasTapAction: true,
          ),
          reason: why,
        );
        // The × after the label, at the check's size.
        final close = find.descendant(
          of: _input,
          matching: find.byIcon(NfIcons.close),
        );
        expect(close, findsOneWidget, reason: why);
        expect(
          [
            tester.widget<Icon>(close).size,
            tester.getRect(close).left >
                tester.getRect(find.text('Action')).right,
          ],
          [check, true],
          reason: why,
        );
        await tester.tap(_input);
        expect(removed, 1, reason: '$why: a tap');
        await _focus(tester, _input);
        expect(focusedStopId(), 'filters.action', reason: why);
        await press(tester, 'O');
        expect(removed, 2, reason: '$why: OK');
      }
      handle.dispose();
    },
  );

  testWidgets("an input chip's icon fills a square of s16 before its label, a "
      "chip's gap from it", (tester) async {
    const icon = ValueKey<String>('icon');
    for (final direction in TextDirection.values) {
      for (final preset in const [
        FormFactorPreset.phonePortrait,
        FormFactorPreset.desktop,
        FormFactorPreset.tv,
      ]) {
        final why = '${preset.name}, ${direction.name}';
        await pumpKit(
          tester,
          const Center(
            child: NfInputChip(
              label: 'Made-up Films',
              icon: SizedBox.expand(key: icon),
            ),
          ),
          preset: preset,
          direction: direction,
        );
        final box = tester.getRect(find.byKey(icon));
        final label = tester.getRect(find.text('Made-up Films'));
        final tokens = tester.element(find.byKey(icon)).nf;
        expect(box.size, Size.square(tokens.spacing.s16), reason: why);
        expect(box.center.dy, moreOrLessEquals(label.center.dy, epsilon: .6));
        expect(
          direction == TextDirection.ltr
              ? label.left - box.right
              : box.left - label.right,
          moreOrLessEquals(tokens.sizes.chipGap),
          reason: why,
        );
      }
    }
  });

  testWidgets(
    'an input chip without onRemove draws no ×, is no stop, and is read as its label',
    (tester) async {
      final handle = tester.ensureSemantics();
      await pumpKit(
        tester,
        const Center(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 24,
            children: [
              NfButton(label: 'Before', onPressed: _none, autofocus: true),
              // A stop id is no stop: the chip is text.
              NfInputChip(label: 'Title Lang: Romaji', stopId: 'filters.lang'),
            ],
          ),
        ),
        preset: FormFactorPreset.desktop,
      );
      expect(
        [
          find.descendant(of: _input, matching: find.byIcon(NfIcons.close)),
          _stopsIn(_input),
          find.descendant(of: _input, matching: find.byType(NfInteractive)),
        ].map((f) => f.evaluate().length),
        [0, 0, 0],
      );
      expect(
        tester.getSemantics(_input),
        isSemantics(
          label: 'Title Lang: Romaji',
          isButton: false,
          hasTapAction: false,
          isFocusable: false,
        ),
      );
      // Filled, so its words read where it lies over artwork (plan 3S, decision
      // 12), in a filter chip's outline.
      expect(
        [
          surfaceColor(tester, _input),
          surfaceBorder(tester, _input),
          _style(tester, 'Title Lang: Romaji').color,
          _style(tester, 'Title Lang: Romaji').fontWeight,
        ],
        [
          _surface2,
          Border.all(color: _outline, width: 1),
          _text1,
          FontWeight.w500,
        ],
      );
      // Neither Tab nor an arrow ever lands in it.
      for (final key in [
        LogicalKeyboardKey.tab,
        LogicalKeyboardKey.arrowRight,
        LogicalKeyboardKey.tab,
      ]) {
        await tester.sendKeyEvent(key);
        await tester.pump();
        expect(
          FocusManager.instance.primaryFocus?.context
              ?.findAncestorWidgetOfExactType<NfInputChip>(),
          isNull,
          reason: '$key',
        );
      }
      handle.dispose();
    },
  );

  testWidgets(
    'a status chip is filled, with no outline; its count is in a quiet badge when answered, and its value in text-3 when pending or empty, and in danger text when failed',
    (tester) async {
      for (final (preset, gap) in [
        (FormFactorPreset.phonePortrait, 8.0),
        (FormFactorPreset.tv, 6.0),
      ]) {
        for (final (kind, value, color) in [
          (NfStatusChipKind.answered, '128', _text1),
          (NfStatusChipKind.pending, '…', _text3),
          (NfStatusChipKind.empty, '· none', _text3),
          (NfStatusChipKind.failed, 'failed · Retry', _dangerText),
        ]) {
          final why = '${preset.name} ${kind.name}';
          await pumpKit(
            tester,
            Center(
              child: NfStatusChip(label: 'Nimbus', kind: kind, value: value),
            ),
            preset: preset,
          );
          final fill =
              tester.widget<DecoratedBox>(_surfaceOf(_status).first).decoration
                  as BoxDecoration;
          expect([fill.color, fill.border], [_surface2, null], reason: why);
          final label = _style(tester, 'Nimbus');
          final shown = _style(tester, value);
          expect(
            [label.color, label.fontWeight, shown.color],
            [_text1, FontWeight.w600, color],
            reason: why,
          );
          // The count as it is written, never cut to 99+, in a badge of its
          // own; every other value in the label's line.
          final badge = find.descendant(of: _status, matching: _badge);
          final counts = kind == NfStatusChipKind.answered;
          expect(badge, counts ? findsOneWidget : findsNothing, reason: why);
          if (counts) {
            expect(surfaceColor(tester, badge), _surface4, reason: why);
          } else {
            expect(
              [shown.fontSize, shown.fontWeight],
              [label.fontSize, FontWeight.w500],
              reason: why,
            );
          }
          // The value its gap after the label.
          expect(
            tester.getRect(counts ? badge : find.text(value)).left -
                tester.getRect(find.text('Nimbus')).right,
            gap,
            reason: why,
          );
        }
      }
    },
  );

  testWidgets(
    'a status chip with onPressed is a stop, whatever its kind; its OK and tap call it, and one without is text',
    (tester) async {
      final handle = tester.ensureSemantics();
      var presses = 0;
      for (final kind in NfStatusChipKind.values) {
        for (final stop in [true, false]) {
          final why = '${kind.name}, onPressed ${stop ? 'given' : 'null'}';
          await pumpKit(
            tester,
            Center(
              child: NfStatusChip(
                label: 'Nimbus',
                kind: kind,
                value: 'failed · Retry',
                onPressed: stop ? () => presses++ : null,
                stopId: 'status.nimbus',
              ),
            ),
            preset: FormFactorPreset.desktop,
          );
          expect(
            _stopsIn(_status),
            stop ? findsOneWidget : findsNothing,
            reason: why,
          );
          expect(
            find.descendant(of: _status, matching: find.byType(NfInteractive)),
            stop ? findsOneWidget : findsNothing,
            reason: why,
          );
          expect(
            tester.getSemantics(_status),
            isSemantics(isButton: stop, hasTapAction: stop),
            reason: why,
          );
          final before = presses;
          await tester.tap(_status, warnIfMissed: false);
          expect(presses, stop ? before + 1 : before, reason: '$why: a tap');
        }
      }
      // OK on a remote, and the same key on a keyboard.
      for (final preset in [FormFactorPreset.tv, FormFactorPreset.desktop]) {
        presses = 0;
        await pumpKit(
          tester,
          Center(
            child: NfStatusChip(
              label: 'Nimbus',
              kind: NfStatusChipKind.failed,
              value: 'failed · Retry',
              onPressed: () => presses++,
              stopId: 'status.nimbus',
            ),
          ),
          preset: preset,
        );
        await _focus(tester, _status);
        expect(focusedStopId(), 'status.nimbus', reason: preset.name);
        await press(tester, 'O');
        expect(presses, 1, reason: '${preset.name}: OK');
      }
      handle.dispose();
    },
  );

  testWidgets(
    'a chip that can be pressed looks as one that is text beside it, on every preset, and keeps its row in its place',
    (tester) async {
      for (final preset in FormFactorPreset.values) {
        await pumpKit(
          tester,
          const Center(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              spacing: 8,
              children: [
                NfStatusChip(
                  label: 'Nimbus',
                  kind: NfStatusChipKind.answered,
                  value: '8',
                  onPressed: _none,
                ),
                NfStatusChip(
                  label: 'Nimbus',
                  kind: NfStatusChipKind.answered,
                  value: '8',
                ),
              ],
            ),
          ),
          preset: preset,
        );
        final (pressed, text) = (_status.at(0), _status.at(1));
        expect(
          [
            tester.getSize(pressed),
            tester.getSize(_surfaceOf(pressed).first),
            surfaceColor(tester, pressed),
            tester.getTopLeft(pressed).dy,
          ],
          [
            tester.getSize(text),
            tester.getSize(_surfaceOf(text).first),
            surfaceColor(tester, text),
            tester.getTopLeft(text).dy,
          ],
          reason: preset.name,
        );
      }
    },
  );

  testWidgets(
    'a count badge shows its count, 99+ above 99, black on the accent',
    (tester) async {
      for (final (preset, size, radius) in [
        (FormFactorPreset.phonePortrait, 12.0, 8.0),
        (FormFactorPreset.desktop, 13.0, 8.0),
        (FormFactorPreset.tv, 10.0, 6.0), // caption 20 px, the badge's 12 px
      ]) {
        for (final (count, text) in [
          (0, '0'),
          (3, '3'),
          (99, '99'),
          (100, '99+'),
          (120, '99+'),
        ]) {
          final why = '${preset.name} $count';
          await pumpKit(
            tester,
            Center(child: NfCountBadge(count: count)),
            preset: preset,
          );
          expect(
            find.descendant(of: _badge, matching: find.text(text)),
            findsOneWidget,
            reason: why,
          );
          final style = _style(tester, text);
          final decoration =
              tester.widget<DecoratedBox>(_surfaceOf(_badge)).decoration
                  as BoxDecoration;
          expect(
            [
              style.fontSize,
              style.fontWeight,
              style.color,
              decoration.color,
              decoration.borderRadius,
            ],
            [
              size,
              FontWeight.w600,
              _black,
              _accent,
              BorderRadius.all(Radius.circular(radius)),
            ],
            reason: why,
          );
        }
      }
    },
  );

  testWidgets(
    "the chevron, the × and a status chip's value sit at the end in RTL",
    (tester) async {
      for (final direction in TextDirection.values) {
        await pumpKit(
          tester,
          const Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              spacing: 12,
              children: [
                NfPickerPill(label: 'Nimbus', onPressed: _none),
                NfInputChip(
                  label: 'Action',
                  onRemove: _none,
                  removeLabel: 'Remove',
                ),
                NfStatusChip(
                  label: 'Lumen',
                  kind: NfStatusChipKind.answered,
                  value: '8',
                ),
              ],
            ),
          ),
          direction: direction,
        );
        final rtl = direction == TextDirection.rtl;
        for (final (control, label, end, reach) in [
          (_pill, 'Nimbus', find.byIcon(NfIcons.chevronDown), 16.0),
          (_input, 'Action', find.byIcon(NfIcons.close), 14.0),
          (_status, 'Lumen', _badge, 10.0),
        ]) {
          final why = '$label ${direction.name}';
          final box = tester.getRect(_surfaceOf(control).first);
          final start = tester.getRect(find.text(label));
          final after = tester.getRect(end);
          expect(
            rtl
                ? [
                    after.right <= start.left,
                    after.left - box.left,
                    box.right - start.right,
                  ]
                : [
                    after.left >= start.right,
                    box.right - after.right,
                    start.left - box.left,
                  ],
            [true, reach, control == _status ? 14.0 : reach],
            reason: why,
          );
        }
      }
    },
  );

  testWidgets(
    'on a TV under Reduce Motion a focused pill and chip turn white with no scale animation',
    (tester) async {
      controllersAtFullLength();
      await pumpKit(
        tester,
        const Center(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 24,
            children: [
              NfPickerPill(
                label: 'Nimbus',
                onPressed: _none,
                stopId: 'pill',
                autofocus: true,
              ),
              NfInputChip(
                label: 'Action',
                onRemove: _none,
                removeLabel: 'Remove',
                stopId: 'chip',
              ),
            ],
          ),
        ),
        preset: FormFactorPreset.tv,
        reduceMotion: true,
      );
      await tester.pump();
      expect(focusedStopId(), 'pill');
      final pillSurface = _surfaceOf(_pill);
      final chipSurface = _surfaceOf(_input);
      expect(
        [
          surfaceColor(tester, _pill),
          _style(tester, 'Nimbus').color,
          _iconColor(tester, NfIcons.chevronDown),
          visualScale(tester, _pill),
        ],
        [_text1, _black, _black, 1.1],
      );
      expect(await movingBoxes(tester), isEmpty);
      final pillGrown = tester.getRect(pillSurface);
      final chipRest = tester.getRect(chipSurface);
      // The press draws a frame and 50 ms more: a scale of the TV's 150 ms,
      // run at its full length, would be a third of the way.
      await press(tester, 'R');
      expect(focusedStopId(), 'chip');
      expect(
        [
          surfaceColor(tester, _input),
          surfaceBorder(tester, _input),
          _style(tester, 'Action').color,
          _iconColor(tester, NfIcons.close),
          surfaceColor(tester, _pill),
        ],
        [_text1, null, _black, _black, _surface2],
      );
      final chipGrown = tester.getRect(chipSurface);
      final pillRest = tester.getRect(pillSurface);
      expect(
        [
          chipGrown.width / chipRest.width,
          chipGrown.height / chipRest.height,
          pillGrown.width / pillRest.width,
        ].map((r) => r.toStringAsFixed(3)),
        ['1.100', '1.100', '1.100'],
      );
      expect(chipGrown.center, chipRest.center);
      expect(await movingBoxes(tester), isEmpty);
      for (final scale in tester.widgetList<AnimatedScale>(
        find.bySubtype<AnimatedScale>(),
      )) {
        expect(scale.duration, Duration.zero);
      }
    },
  );

  kitGolden('nf_pill_chips', () => const _Specimen()); // the pill; input chips with and without ×; the four status chips; badges of 3 and 120

  // Beyond the brief: the values Ruling 3C-19 leaves to the kit, and what the
  // four owe a screen reader, a thumb and a narrow row.

  testWidgets(
    'the pill is one button named by its label, or by semanticLabel alone; with no onPressed it is disabled, white at 12 % with its content at 38 %, and Tab passes it',
    (tester) async {
      final handle = tester.ensureSemantics();
      await pumpKit(
        tester,
        const Center(
          child: NfPickerPill(label: 'Nimbus', onPressed: _none),
        ),
        preset: FormFactorPreset.desktop,
      );
      expect(
        tester.getSemantics(_pill),
        isSemantics(
          isButton: true,
          label: 'Nimbus',
          hasTapAction: true,
          isEnabled: true,
        ),
      );
      await pumpKit(
        tester,
        const Center(
          child: NfPickerPill(
            label: 'Nimbus',
            semanticLabel: 'Provider, Nimbus',
            onPressed: _none,
          ),
        ),
        preset: FormFactorPreset.desktop,
      );
      expect(
        tester.getSemantics(_pill),
        isSemantics(isButton: true, label: 'Provider, Nimbus'),
      );
      await pumpKit(
        tester,
        const Center(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 24,
            children: [
              NfButton(label: 'Before', onPressed: _none, autofocus: true),
              NfPickerPill(label: 'Nimbus', onPressed: null),
              NfButton(label: 'After', onPressed: _none),
            ],
          ),
        ),
        preset: FormFactorPreset.desktop,
      );
      expectColor(surfaceColor(tester, _pill)!, 0x1FF5F5F5);
      expect(
        surfaceBorder(tester, _pill),
        Border.all(color: _hairline, width: 1),
      );
      expectColor(_style(tester, 'Nimbus').color!, 0x61F5F5F5);
      expectColor(_iconColor(tester, NfIcons.chevronDown)!, 0x61F5F5F5);
      expect(
        tester.getSemantics(_pill),
        isSemantics(isButton: true, hasEnabledState: true, isEnabled: false),
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      expect(
        FocusManager.instance.primaryFocus?.context
            ?.findAncestorWidgetOfExactType<NfButton>()
            ?.label,
        'After',
      );
      handle.dispose();
    },
  );

  testWidgets(
    'the pill and every chip lie in a 48 dp tap target on a phone, their pills in the middle with the ink on them; a desktop and a TV have none',
    (tester) async {
      Widget page() => const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            NfPickerPill(label: 'Nimbus', onPressed: _none),
            NfInputChip(
              label: 'Action',
              onRemove: _none,
              removeLabel: 'Remove',
            ),
            NfInputChip(label: 'Title Lang: Romaji'),
            NfStatusChip(
              label: 'Nimbus',
              kind: NfStatusChipKind.failed,
              value: 'failed · Retry',
              onPressed: _none,
            ),
            NfStatusChip(
              label: 'Lumen',
              kind: NfStatusChipKind.answered,
              value: '8',
            ),
          ],
        ),
      );
      for (final (preset, pill, chip, target) in [
        (FormFactorPreset.phonePortrait, 40.0, 32.0, 48.0),
        (FormFactorPreset.desktop, 40.0, 32.0, null),
        (FormFactorPreset.tv, 30.0, 28.0, null),
      ]) {
        final why = preset.name;
        await pumpKit(tester, page(), preset: preset);
        final controls = [
          _pill,
          _input.at(0),
          _input.at(1),
          _status.at(0),
          _status.at(1),
        ];
        // A chip is as high whatever it holds, so a row of them keeps its
        // height when a provider fails or a filter turns removable.
        expect(
          [for (final c in controls) tester.getSize(c).height],
          [target ?? pill, for (var i = 0; i < 4; i++) target ?? chip],
          reason: why,
        );
        expect(
          [
            for (final c in controls)
              tester.getSize(_surfaceOf(c).first).height,
          ],
          [pill, chip, chip, chip, chip],
          reason: why,
        );
        // The ink and the ring follow the pill inside the target.
        for (final control in [_pill, _input.at(0), _status.at(0)]) {
          expect(
            _inkOutline(tester, control),
            tester
                .getRect(_surfaceOf(control))
                .shift(-tester.getTopLeft(control)),
            reason: '$why $control',
          );
        }
      }
    },
  );

  testWidgets(
    "the chips are NfChip's height and padding, the × chipGap after the label at the check's size, and grow with the label's line at 200 % text",
    (tester) async {
      Widget page() => const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            NfInputChip(
              label: 'Action',
              onRemove: _none,
              removeLabel: 'Remove',
            ),
            NfStatusChip(
              label: 'Lumen',
              kind: NfStatusChipKind.answered,
              value: '8',
            ),
            NfStatusChip(
              label: 'Orbit',
              kind: NfStatusChipKind.empty,
              value: '· none',
            ),
          ],
        ),
      );
      for (final (preset, height, reach, gap, check, size, badgeEnd) in [
        (FormFactorPreset.phonePortrait, 32.0, 14.0, 8.0, 18.0, 13.0, 10.0),
        (FormFactorPreset.desktop, 32.0, 14.0, 8.0, 18.0, 14.0, 10.0),
        // tvPx(56), tvPx(24), tvPx(12), tvPx(25), tvPx(22), tvPx(15)
        (FormFactorPreset.tv, 28.0, 12.0, 6.0, 12.5, 11.0, 7.5),
      ]) {
        final why = preset.name;
        await pumpKit(tester, page(), preset: preset);
        final chip = tester.getRect(_surfaceOf(_input));
        final label = tester.getRect(find.text('Action'));
        final close = tester.getRect(find.byIcon(NfIcons.close));
        expect(
          [
            chip.height,
            label.left - chip.left,
            close.left - label.right,
            chip.right - close.right,
            close.size,
            _style(tester, 'Action').fontSize,
          ],
          [height, reach, gap, reach, Size(check, check), size],
          reason: why,
        );
        // A badge, round itself, lies nearer the end than words do.
        for (final (chip, label, value, end) in [
          (_status.at(0), 'Lumen', _badge, badgeEnd),
          (_status.at(1), 'Orbit', find.text('· none'), reach),
        ]) {
          final status = tester.getRect(_surfaceOf(chip).first);
          expect(
            [
              status.height,
              tester.getRect(find.text(label)).left - status.left,
              status.right - tester.getRect(value).right,
              tester.getRect(value).center.dy,
            ],
            [height, reach, end, moreOrLessEquals(status.center.dy)],
            reason: '$why $label',
          );
        }
        for (final control in [_input, _status.at(0)]) {
          final decoration =
              tester.widget<DecoratedBox>(_surfaceOf(control).first).decoration
                  as BoxDecoration;
          expect(
            decoration.borderRadius,
            BorderRadius.circular(height / 2),
            reason: '$why $control',
          );
        }
      }
      // At 200 % the label's line is 36 dp, and the chips grow to it.
      await pumpKit(tester, page(), textScale: 2.0);
      expect(tester.takeException(), isNull);
      expect(
        [
          tester.getSize(_surfaceOf(_input)).height,
          tester.getSize(_surfaceOf(_status.at(0)).first).height,
          tester.getSize(_input).height,
        ],
        [36, 36, 48],
      );
    },
  );

  testWidgets(
    'a status chip is one node to a screen reader: its label and value, or its semanticLabel alone; one that can be pressed is a button',
    (tester) async {
      final handle = tester.ensureSemantics();
      for (final (chip, node) in [
        (
          const NfStatusChip(
            label: 'Nimbus',
            kind: NfStatusChipKind.answered,
            value: '8',
          ),
          isSemantics(label: 'Nimbus\n8', isButton: false),
        ),
        (
          const NfStatusChip(
            label: 'Nimbus',
            kind: NfStatusChipKind.answered,
            value: '8',
            semanticLabel: 'Nimbus, 8 results',
          ),
          isSemantics(label: 'Nimbus, 8 results', isButton: false),
        ),
        (
          const NfStatusChip(label: 'Nimbus', kind: NfStatusChipKind.pending),
          isSemantics(label: 'Nimbus', isButton: false),
        ),
        (
          const NfStatusChip(
            label: 'Nimbus',
            kind: NfStatusChipKind.failed,
            value: 'failed · Retry',
            onPressed: _none,
            semanticLabel: 'Nimbus failed, Retry',
          ),
          isSemantics(
            label: 'Nimbus failed, Retry',
            isButton: true,
            hasTapAction: true,
          ),
        ),
      ]) {
        await pumpKit(tester, Center(child: chip));
        expect(tester.getSemantics(_status), node, reason: chip.toString());
      }
      handle.dispose();
    },
  );

  testWidgets(
    'a quiet count badge says its label as it is written, text-1 on surface4 or on black on a white face, at the size of the other',
    (tester) async {
      for (final preset in [
        FormFactorPreset.phonePortrait,
        FormFactorPreset.desktop,
        FormFactorPreset.tv,
      ]) {
        for (final (onWhite, fill) in [(false, _surface4), (true, _black)]) {
          await pumpKit(
            tester,
            Center(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                spacing: 8,
                children: [
                  NfCountBadge.quiet(label: '8', onWhite: onWhite),
                  NfCountBadge.quiet(label: '1280', onWhite: onWhite),
                  NfCountBadge(count: 8, onWhite: onWhite),
                ],
              ),
            ),
            preset: preset,
          );
          final why = '${preset.name}, onWhite $onWhite';
          expect(find.text('1280'), findsOneWidget, reason: why);
          expect(
            [
              surfaceColor(tester, _badge.at(0)),
              surfaceColor(tester, _badge.at(1)),
              _style(tester, '1280').color,
              _style(tester, '1280').fontWeight,
              tester.getSize(_badge.at(0)),
            ],
            [fill, fill, _text1, FontWeight.w600, tester.getSize(_badge.at(2))],
            reason: why,
          );
        }
      }
    },
  );

  testWidgets(
    'a count badge in words says its label in the colours and at the height of the first one, and is heard as its caller says',
    (tester) async {
      final handle = tester.ensureSemantics();
      for (final preset in [
        FormFactorPreset.phonePortrait,
        FormFactorPreset.desktop,
        FormFactorPreset.tv,
      ]) {
        for (final onWhite in [false, true]) {
          await pumpKit(
            tester,
            Center(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                spacing: 8,
                children: [
                  NfCountBadge.said(label: '2 new', onWhite: onWhite),
                  NfCountBadge.said(
                    label: '2',
                    semanticsLabel: '2 updates',
                    onWhite: onWhite,
                  ),
                  NfCountBadge(count: 2, onWhite: onWhite),
                ],
              ),
            ),
            preset: preset,
          );
          final why = '${preset.name}, onWhite $onWhite';
          expect(
            [
              surfaceColor(tester, _badge.at(0)),
              _style(tester, '2 new').color,
              tester.getSize(_badge.at(0)).height,
              tester.getSize(_badge.at(1)),
            ],
            [
              surfaceColor(tester, _badge.at(2)),
              onWhite ? _text1 : _black,
              tester.getSize(_badge.at(2)).height,
              tester.getSize(_badge.at(2)),
            ],
            reason: why,
          );
          expect(find.bySemanticsLabel('2 new'), findsOneWidget, reason: why);
          expect(
            find.bySemanticsLabel('2 updates'),
            findsOneWidget,
            reason: why,
          );
        }
      }
      handle.dispose();
    },
  );

  test('a removable input chip needs its removeLabel, and a count is never negative', () {
    NfInputChip chip({VoidCallback? onRemove, String? removeLabel}) =>
        NfInputChip(
          label: 'Action',
          onRemove: onRemove,
          removeLabel: removeLabel,
        );
    NfCountBadge badge(int count) => NfCountBadge(count: count);
    expect(() => chip(onRemove: _none), throwsAssertionError);
    expect(() => chip(onRemove: _none, removeLabel: 'Remove'), returnsNormally);
    expect(chip, returnsNormally);
    expect(() => badge(-1), throwsAssertionError);
    expect(() => badge(0), returnsNormally);
  });

  testWidgets(
    'a count badge is at least 18 dp, 13 on a TV, and never shorter than its line; one digit makes it as wide as it is high, and more keep 4 dp from its ends, 3 on a TV',
    (tester) async {
      Widget badges() => const Center(
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 8,
          children: [NfCountBadge(count: 3), NfCountBadge(count: 120)],
        ),
      );
      for (final (preset, side, across) in [
        (FormFactorPreset.phonePortrait, 18.0, 4.0), // the caption's line 16
        (FormFactorPreset.desktop, 18.0, 4.0), // the caption's line 18
        // tvPx(26) is 13, under the caption's line of 14; tvPx(6).
        (FormFactorPreset.tv, 14.0, 3.0),
      ]) {
        final why = preset.name;
        await pumpKit(tester, badges(), preset: preset);
        final one = tester.getRect(_badge.at(0));
        final many = tester.getRect(_badge.at(1));
        final digits = tester.getRect(find.text('99+'));
        expect(
          [
            one.size,
            tester.getCenter(find.text('3')),
            many.height,
            many.width > side,
            digits.left - many.left,
            many.right - digits.right,
          ],
          [Size(side, side), one.center, side, true, across, across],
          reason: why,
        );
      }
      // At 200 % the caption's line is 32 dp, and the badge grows to it.
      await pumpKit(tester, badges(), textScale: 2.0);
      expect(tester.takeException(), isNull);
      expect(tester.getSize(_badge.at(0)), const Size(32, 32));
    },
  );

  testWidgets(
    "on a TV a focused input chip is white with a black label and ×, a focused retry chip's value turns #B3261E on the white, and an answered chip's badge black, each at ×1.1",
    (tester) async {
      await pumpKit(
        tester,
        const Center(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 24,
            children: [
              NfInputChip(
                label: 'Action',
                onRemove: _none,
                removeLabel: 'Remove',
                stopId: 'chip',
              ),
              NfStatusChip(
                label: 'Nimbus',
                kind: NfStatusChipKind.failed,
                value: 'failed · Retry',
                onPressed: _none,
                stopId: 'retry',
              ),
              NfStatusChip(
                label: 'Lumen',
                kind: NfStatusChipKind.answered,
                value: '8',
                onPressed: _none,
                stopId: 'jump',
              ),
            ],
          ),
        ),
        preset: FormFactorPreset.tv,
      );
      final (retry, jump) = (_status.at(0), _status.at(1));
      await _focus(tester, _input);
      await tester.pumpAndSettle();
      expect(
        [
          surfaceColor(tester, _input),
          surfaceBorder(tester, _input),
          _style(tester, 'Action').color,
          _iconColor(tester, NfIcons.close),
          visualScale(tester, _input),
          // The retry chip at rest: its fill, the label in text-1 and the
          // value in danger text.
          surfaceColor(tester, retry),
          _style(tester, 'Nimbus').color,
          _style(tester, 'failed · Retry').color,
        ],
        [_text1, null, _black, _black, 1.1, _surface2, _text1, _dangerText],
      );
      await _focus(tester, retry);
      await tester.pumpAndSettle();
      expect(
        [
          surfaceColor(tester, retry),
          _style(tester, 'Nimbus').color,
          _style(tester, 'failed · Retry').color,
          visualScale(tester, retry),
          surfaceBorder(tester, _input),
          _style(tester, 'Action').color,
          // The answered chip at rest: its badge quiet.
          surfaceColor(tester, jump),
          surfaceColor(tester, _badge),
          _style(tester, '8').color,
        ],
        [
          _text1,
          _black,
          _dangerOnWhite,
          1.1,
          Border.all(color: _outline, width: 0.75),
          _text1,
          _surface2,
          _surface4,
          _text1,
        ],
      );
      await _focus(tester, jump);
      await tester.pumpAndSettle();
      expect(
        [
          surfaceColor(tester, jump),
          _style(tester, 'Lumen').color,
          surfaceColor(tester, _badge),
          _style(tester, '8').color,
          visualScale(tester, jump),
        ],
        [_text1, _black, _black, _text1, 1.1],
      );
    },
  );

  // Ruling 3C-67 (the parked 3C-47 m1): the pill's doc and R3-23, a pointer
  // over the pill or a chip never grows it, as it grows a card's art.
  testWidgets(
    'a pointer over the pill, an input chip or a retry chip never grows it',
    (tester) async {
      await pumpKit(
        tester,
        const Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            spacing: 24,
            children: [
              NfPickerPill(label: 'Nimbus', onPressed: _none),
              NfInputChip(
                label: 'Action',
                onRemove: _none,
                removeLabel: 'Remove',
              ),
              NfStatusChip(
                label: 'Nimbus',
                kind: NfStatusChipKind.failed,
                value: 'failed · Retry',
                onPressed: _none,
              ),
            ],
          ),
        ),
        preset: FormFactorPreset.desktop,
      );
      for (final (name, part) in [
        ('the pill', _pill),
        ('the input chip', _input),
        ('the retry chip', _status),
      ]) {
        await hover(tester, part);
        await tester.pumpAndSettle();
        expect(visualScale(tester, part), 1.0, reason: name);
      }
    },
  );

  // Ruling 3C-67 (the parked 3C-47 m2): focus that lands on a chip, as the
  // D-pad passes over it, removes nothing and retries nothing; OK does.
  testWidgets(
    'focus landing on an input chip or a retry chip calls neither onRemove nor onPressed; OK then does',
    (tester) async {
      for (final preset in [FormFactorPreset.desktop, FormFactorPreset.tv]) {
        final why = preset.name;
        var removed = 0, retried = 0;
        await pumpKit(
          tester,
          Center(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              spacing: 24,
              children: [
                const NfButton(
                  label: 'Before',
                  onPressed: _none,
                  autofocus: true,
                  stopId: 'before',
                ),
                NfInputChip(
                  label: 'Action',
                  onRemove: () => removed++,
                  removeLabel: 'Remove',
                  stopId: 'chip',
                ),
                NfStatusChip(
                  label: 'Nimbus',
                  kind: NfStatusChipKind.failed,
                  value: 'failed · Retry',
                  onPressed: () => retried++,
                  stopId: 'retry',
                ),
                const NfButton(
                  label: 'After',
                  onPressed: _none,
                  stopId: 'after',
                ),
              ],
            ),
          ),
          preset: preset,
        );
        expect(focusedStopId(), 'before', reason: why);
        // Each arrow moves focus on, over both chips, and back.
        for (final (key, stop) in [
          ('R', 'chip'),
          ('R', 'retry'),
          ('R', 'after'),
          ('L', 'retry'),
          ('L', 'chip'),
        ]) {
          await press(tester, key);
          await tester.pumpAndSettle();
          expect(focusedStopId(), stop, reason: '$why: $key');
          expect([removed, retried], [0, 0], reason: '$why: on $stop');
        }
        await press(tester, 'O');
        expect([removed, retried], [1, 0], reason: '$why: OK on the chip');
        await press(tester, 'R');
        await tester.pumpAndSettle();
        expect(focusedStopId(), 'retry', reason: why);
        expect([removed, retried], [1, 0], reason: '$why: on retry');
        await press(tester, 'O');
        expect([removed, retried], [1, 1], reason: '$why: OK on retry');
      }
    },
  );

  testWidgets(
    'in a narrow box a long label is cut, never the chevron, the ×, a value or Retry, and nothing overflows',
    (tester) async {
      const long = 'A provider whose name is far longer than any chip shows';
      await pumpKit(
        tester,
        const Center(
          child: SizedBox(
            key: ValueKey('narrow'),
            width: 160,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                NfPickerPill(label: long, onPressed: _none),
                NfInputChip(
                  label: long,
                  onRemove: _none,
                  removeLabel: 'Remove',
                ),
                NfStatusChip(
                  label: long,
                  kind: NfStatusChipKind.failed,
                  value: 'failed · Retry',
                  onPressed: _none,
                ),
              ],
            ),
          ),
        ),
      );
      expect(tester.takeException(), isNull);
      for (final paragraph in tester.renderObjectList<RenderParagraph>(
        find.text(long),
      )) {
        expect(paragraph.didExceedMaxLines, isTrue);
      }
      expect(find.text(long), findsNWidgets(3));
      expect(_paragraph(tester, 'failed · Retry').didExceedMaxLines, isFalse);
      // The chevron, the × and the value are drawn whole, inside the box.
      final narrow = tester.getRect(find.byKey(const ValueKey('narrow')));
      expect(narrow.width, 160);
      for (final (what, end) in [
        ('the chevron', find.byIcon(NfIcons.chevronDown)),
        ('the ×', find.byIcon(NfIcons.close)),
        ('the value', find.text('failed · Retry')),
      ]) {
        final drawn = tester.getRect(end);
        expect(
          [
            drawn.width > 0,
            drawn.left >= narrow.left,
            drawn.right <= narrow.right,
          ],
          [true, true, true],
          reason: what,
        );
      }
    },
  );

  testWidgets(
    'the golden specimen is drawn on every preset, in both directions, with no overflow, holds what the golden shows, and rests',
    (tester) async {
      for (final preset in [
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
          expect(
            [
              _pill,
              _input,
              find.byIcon(NfIcons.close),
              _status,
              // The failed chip, with Retry, is the one status chip that is a
              // control.
              find.descendant(
                of: _status,
                matching: find.byType(NfInteractive),
              ),
              _badge,
              find.text('3'),
              find.text('99+'),
            ].map((f) => f.evaluate().length),
            [1, 2, 1, 4, 1, 4, 1, 1],
            reason: why,
          );
          expect(
            {
              for (final chip in tester.widgetList<NfStatusChip>(_status))
                chip.kind,
            },
            NfStatusChipKind.values.toSet(),
            reason: why,
          );
          // Inside the window.
          final window =
              tester.view.physicalSize / tester.view.devicePixelRatio;
          expect(
            (Offset.zero & window).intersect(tester.getRect(shot)),
            tester.getRect(shot),
            reason: why,
          );
          await tester.binding.delayed(const Duration(seconds: 2));
          expect(tester.binding.hasScheduledFrame, isFalse, reason: why);
        }
      }
    },
  );

  // Plan 3G, Ruling 3G-123: the picker pill's width before it is laid out,
  // for a screen that places it by a label it doesn't show (Search's bar,
  // which keeps room for its scope pill at the wider of its two labels).
  group('NfPickerPill.widthOf', () {
    const long = 'A provider whose name is far longer than any pill shows';

    /// Pumps a pill of each label in [preset] at [textScale] in [direction],
    /// and checks that widthOf, read where the pill is, is the width it lays
    /// out to. Gives the widths, by label.
    Future<Map<String, double>> expectWidths(
      WidgetTester tester, {
      required FormFactorPreset preset,
      double textScale = 1.0,
      TextDirection direction = TextDirection.ltr,
    }) async {
      final widths = <String, double>{};
      for (final label in const ['Nimbus', 'All providers', long]) {
        await pumpKit(
          tester,
          Center(
            child: NfPickerPill(label: label, onPressed: _none),
          ),
          preset: preset,
          textScale: textScale,
          direction: direction,
        );
        final why = '${preset.name} ×$textScale ${direction.name}: $label';
        final width = NfPickerPill.widthOf(tester.element(_pill), label);
        expect(tester.takeException(), isNull, reason: why);
        expect(width, tester.getSize(_pill).width, reason: why);
        widths[label] = width;
      }
      return widths;
    }

    testWidgets(
      'widthOf is the width the pill lays out to: at 1×, 1.5× and 2× text on a phone, a tablet and a desktop, on a TV, in both directions, and cut at its most past 280 dp',
      (tester) async {
        for (final preset in const [
          FormFactorPreset.phonePortrait,
          FormFactorPreset.tabletLandscape,
          FormFactorPreset.desktop,
        ]) {
          for (final textScale in const [1.0, 1.5, 2.0]) {
            for (final direction in TextDirection.values) {
              final widths = await expectWidths(
                tester,
                preset: preset,
                textScale: textScale,
                direction: direction,
              );
              // The long label is cut at 280 dp at any scale: the padding,
              // the cut, the gap and the chevron.
              expect(
                widths[long],
                16 + 280 + 8 + 18 + 16,
                reason: '${preset.name} ×$textScale: cut at its most',
              );
            }
          }
        }
        for (final direction in TextDirection.values) {
          final widths = await expectWidths(
            tester,
            preset: FormFactorPreset.tv,
            direction: direction,
          );
          // The board's px halved: padding 12, the cut 200, the gap 6, the
          // chevron 13.
          expect(widths[long], 12 + 200 + 6 + 13 + 12, reason: 'tv cut');
        }
      },
    );

    testWidgets(
      'with bold text on, widthOf follows the pill as its label grows bold, and a label past the cut stays at it',
      (tester) async {
        final plain = await expectWidths(
          tester,
          preset: FormFactorPreset.phonePortrait,
        );
        final now = tester.platformDispatcher.accessibilityFeatures;
        tester.platformDispatcher.accessibilityFeaturesTestValue =
            FakeAccessibilityFeatures(
              boldText: true,
              disableAnimations: now.disableAnimations,
              reduceMotion: now.reduceMotion,
            );
        addTearDown(
          tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
        );
        final bold = await expectWidths(
          tester,
          preset: FormFactorPreset.phonePortrait,
        );
        expect(bold['Nimbus'], greaterThan(plain['Nimbus']!));
        expect(bold[long], plain[long], reason: 'at the cut either way');
      },
    );

    testWidgets('the least of it is how narrow the pill may be for the whole '
        'label: drawn smaller in large text, and cut in less', (tester) async {
      const label = 'All providers';
      for (final preset in const [
        FormFactorPreset.phonePortrait,
        FormFactorPreset.desktop,
      ]) {
        for (final textScale in const [1.0, 1.3, 2.0]) {
          final why = '${preset.name} ×$textScale';
          Future<bool> isCut(double? width) async {
            await pumpKit(
              tester,
              Center(
                child: SizedBox(
                  width: width,
                  child: const NfPickerPill(label: label, onPressed: _none),
                ),
              ),
              preset: preset,
              textScale: textScale,
            );
            expect(tester.takeException(), isNull, reason: why);
            return tester
                .renderObject<RenderParagraph>(
                  find.descendant(
                    of: find.text(label),
                    matching: find.byType(RichText),
                  ),
                )
                .didExceedMaxLines;
          }

          expect(await isCut(null), isFalse, reason: why);
          final context = tester.element(_pill);
          final whole = NfPickerPill.widthOf(context, label);
          final least = NfPickerPill.widthOf(context, label, least: true);
          expect(least, textScale == 1 ? whole : lessThan(whole), reason: why);
          expect(await isCut(least), isFalse, reason: why);
          expect(await isCut(least - 2), isTrue, reason: why);
        }
      }
    });
  });

  // Plan 3T, Task 3T-1 (Ruling 3T-6): the tall picker pill, the scope and
  // provider pills of U3's band on a TV.

  testWidgets(
    "a tall picker pill is 44 dp high on a TV, its label, chevron and padding the regular pill's, and widthOf unchanged",
    (tester) async {
      const long = 'A provider whose name is far longer than any pill shows';
      for (final direction in TextDirection.values) {
        for (final label in const ['Nimbus', long]) {
          final why = '${direction.name}: $label';
          await pumpKit(
            tester,
            Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                spacing: 24,
                children: [
                  NfPickerPill(label: label, onPressed: _none),
                  NfPickerPill(label: label, onPressed: _none, tall: true),
                ],
              ),
            ),
            preset: FormFactorPreset.tv,
            direction: direction,
          );
          final regular = _pill.at(0);
          final tall = _pill.at(1);
          // The band's 88 px (AA:172) halved, and fully round.
          expect(
            [
              tester.getSize(tall).height,
              tester.getSize(_surfaceOf(tall)).height,
              tester.getSize(_surfaceOf(regular)).height,
            ],
            [44, 44, 30],
            reason: why,
          );
          final decoration =
              tester.widget<DecoratedBox>(_surfaceOf(tall)).decoration
                  as BoxDecoration;
          expect(
            [decoration.color, decoration.border, decoration.borderRadius],
            [
              _surface2,
              Border.all(color: _hairline, width: 0.75),
              BorderRadius.circular(22),
            ],
            reason: why,
          );
          // The label and the chevron at the regular pill's sizes and in its
          // places across the pill, so its padding at each end, and each in
          // the middle of the pill's height.
          List<double> parts(Finder pill) {
            final box = tester.getRect(_surfaceOf(pill));
            final text = find.descendant(of: pill, matching: find.text(label));
            final chevron = find.descendant(
              of: pill,
              matching: find.byIcon(NfIcons.chevronDown),
            );
            final t = tester.getRect(text);
            final c = tester.getRect(chevron);
            return [
              t.left - box.left,
              box.right - t.right,
              t.center.dy - box.center.dy,
              c.left - box.left,
              box.right - c.right,
              c.center.dy - box.center.dy,
              tester.widget<Text>(text).style!.fontSize!,
              tester.widget<Icon>(chevron).size!,
            ];
          }

          expect(parts(tall), [
            for (final v in parts(regular)) closeTo(v, 1e-9),
          ], reason: why);
          // As wide as the regular pill, which widthOf, given no height,
          // reads before either is laid out.
          expect(
            [
              tester.getSize(tall).width,
              NfPickerPill.widthOf(tester.element(tall), label),
            ],
            [tester.getSize(regular).width, tester.getSize(tall).width],
            reason: why,
          );
        }
      }
    },
  );

  testWidgets('off a TV a tall picker pill is the regular pill', (
    tester,
  ) async {
    for (final preset in const [
      FormFactorPreset.phonePortrait,
      FormFactorPreset.tabletLandscape,
      FormFactorPreset.desktop,
    ]) {
      for (final direction in TextDirection.values) {
        final why = '${preset.name} ${direction.name}';
        await pumpKit(
          tester,
          const Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                NfPickerPill(label: 'Nimbus', onPressed: _none),
                NfPickerPill(label: 'Nimbus', onPressed: _none, tall: true),
              ],
            ),
          ),
          preset: preset,
          direction: direction,
        );
        final regular = _pill.at(0);
        final tall = _pill.at(1);
        // A 40 dp pill, in the same box: a 48 dp target on a phone and a
        // tablet, none on a desktop.
        expect(
          [tester.getSize(_surfaceOf(tall)).height, tester.getSize(tall)],
          [40, tester.getSize(regular)],
          reason: why,
        );
        expect(
          tester.widget<DecoratedBox>(_surfaceOf(tall)).decoration,
          tester.widget<DecoratedBox>(_surfaceOf(regular)).decoration,
          reason: why,
        );
        // Its ink and ring follow the same outline, and its label and
        // chevron lie where the regular pill's do.
        Offset at(Finder pill, Finder part) =>
            tester.getTopLeft(find.descendant(of: pill, matching: part)) -
            tester.getTopLeft(pill);
        expect(
          [
            _inkOutline(tester, tall),
            at(tall, find.text('Nimbus')),
            at(tall, find.byIcon(NfIcons.chevronDown)),
            NfPickerPill.widthOf(tester.element(tall), 'Nimbus'),
          ],
          [
            _inkOutline(tester, regular),
            at(regular, find.text('Nimbus')),
            at(regular, find.byIcon(NfIcons.chevronDown)),
            tester.getSize(regular).width,
          ],
          reason: why,
        );
      }
    }
  });

  testWidgets('a disabled tall pill is dimmed and no stop', (tester) async {
    for (final direction in TextDirection.values) {
      final why = direction.name;
      await pumpKit(
        tester,
        const Center(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 12,
            children: [
              NfButton(
                label: 'Before',
                onPressed: _none,
                stopId: 'before',
                autofocus: true,
              ),
              NfPickerPill(
                label: 'Nimbus',
                onPressed: null,
                stopId: 'pill',
                tall: true,
              ),
              NfButton(label: 'After', onPressed: _none, stopId: 'after'),
            ],
          ),
        ),
        preset: FormFactorPreset.tv,
        direction: direction,
      );
      await tester.pump();
      expect(focusedStopId(), 'before', reason: why);
      // Tall, and dimmed as a disabled pill is: white at 12 % under content
      // at 38 %, its hairline kept.
      expect(tester.getSize(_surfaceOf(_pill)).height, 44, reason: why);
      expectColor(surfaceColor(tester, _pill)!, 0x1FF5F5F5, reason: why);
      expect(
        surfaceBorder(tester, _pill),
        Border.all(color: _hairline, width: 0.75),
        reason: why,
      );
      expectColor(_style(tester, 'Nimbus').color!, 0x61F5F5F5, reason: why);
      expectColor(
        _iconColor(tester, NfIcons.chevronDown)!,
        0x61F5F5F5,
        reason: why,
      );
      // No stop: it takes no focus, and the end side passes over it.
      expect(stopNode('pill')!.canRequestFocus, isFalse, reason: why);
      await press(tester, direction == TextDirection.ltr ? 'R' : 'L');
      expect(focusedStopId(), 'after', reason: why);
    }
  });

  kitGolden(
    'nf_picker_pill_tall',
    () => const _TallSpecimen(),
    presets: const [FormFactorPreset.tv],
  ); // a tall pill, then one disabled

  // Beyond the brief: the tall pill under Reduce Motion, and its golden's
  // specimen, which a Mac cannot compare.

  testWidgets(
    'on a TV under Reduce Motion a focused tall pill turns white with black content at ×1.1 at once, still 44 dp high',
    (tester) async {
      controllersAtFullLength();
      for (final direction in TextDirection.values) {
        final why = direction.name;
        await pumpKit(
          tester,
          const Center(
            child: NfPickerPill(
              label: 'Nimbus',
              onPressed: _none,
              stopId: 'pill',
              autofocus: true,
              tall: true,
            ),
          ),
          preset: FormFactorPreset.tv,
          direction: direction,
          reduceMotion: true,
        );
        await tester.pump();
        expect(focusedStopId(), 'pill', reason: why);
        expect(
          [
            surfaceColor(tester, _pill),
            surfaceBorder(tester, _pill),
            _style(tester, 'Nimbus').color,
            _iconColor(tester, NfIcons.chevronDown),
            visualScale(tester, _pill),
            tester.getSize(_surfaceOf(_pill)).height,
          ],
          [_text1, null, _black, _black, 1.1, 44],
          reason: why,
        );
        expect(await movingBoxes(tester), isEmpty, reason: why);
      }
    },
  );

  testWidgets(
    "the tall pill's golden specimen is drawn on a TV in both directions with no overflow, inside the window, and rests",
    (tester) async {
      for (final direction in TextDirection.values) {
        final why = direction.name;
        final shot = await pumpSpecimen(
          tester,
          const _TallSpecimen(),
          preset: FormFactorPreset.tv,
          direction: direction,
        );
        expect(tester.takeException(), isNull, reason: why);
        // Both tall, the second dimmed.
        expect(
          [
            for (final i in [0, 1])
              tester.getSize(_surfaceOf(_pill.at(i))).height,
          ],
          [44, 44],
          reason: why,
        );
        expectColor(
          surfaceColor(tester, _pill.at(1))!,
          0x1FF5F5F5,
          reason: why,
        );
        final window = tester.view.physicalSize / tester.view.devicePixelRatio;
        expect(
          (Offset.zero & window).intersect(tester.getRect(shot)),
          tester.getRect(shot),
          reason: why,
        );
        await tester.binding.delayed(const Duration(seconds: 2));
        expect(tester.binding.hasScheduledFrame, isFalse, reason: why);
      }
    },
  );

  // Plan 3S, Task 3S-2 (decision 10): a glyph before the pill's label, as
  // Explore's source picker has.
  group("the picker pill's glyph", () {
    const glyph = NfIcons.film;

    /// How far apart the ends of the pill, its glyph, its label and its
    /// chevron lie, from the pill's start to its end.
    List<double> gaps(WidgetTester tester, String label, TextDirection way) {
      final parts = [
        for (final part in [
          find.byIcon(glyph),
          find.text(label),
          find.byIcon(NfIcons.chevronDown),
        ])
          tester.getRect(part),
      ];
      final box = tester.getRect(_surfaceOf(_pill));
      if (way == TextDirection.rtl) {
        return [
          box.right - parts[0].right,
          parts[0].left - parts[1].right,
          parts[1].left - parts[2].right,
          parts[2].left - box.left,
        ];
      }
      return [
        parts[0].left - box.left,
        parts[1].left - parts[0].right,
        parts[2].left - parts[1].right,
        box.right - parts[2].right,
      ];
    }

    testWidgets(
      "lies before the label as the chevron lies after it: at its size, its gap away and in the label's colour, however large the text",
      (tester) async {
        for (final (preset, tall, reach, gap, size) in [
          (FormFactorPreset.phonePortrait, false, 16.0, 8.0, 18.0),
          (FormFactorPreset.desktop, false, 16.0, 8.0, 18.0),
          (FormFactorPreset.tv, false, 12.0, 6.0, 13.0),
          (FormFactorPreset.tv, true, 12.0, 6.0, 13.0),
        ]) {
          for (final direction in TextDirection.values) {
            for (final textScale in [1.0, 2.0]) {
              final why = '${preset.name} ${direction.name} ×$textScale $tall';
              await pumpKit(
                tester,
                Center(
                  child: NfPickerPill(
                    label: 'Nimbus',
                    icon: glyph,
                    onPressed: _none,
                    tall: tall,
                  ),
                ),
                preset: preset,
                direction: direction,
                textScale: textScale,
              );
              expect(tester.takeException(), isNull, reason: why);
              expect(gaps(tester, 'Nimbus', direction), [
                for (final wide in [reach, gap, gap, reach])
                  moreOrLessEquals(wide, epsilon: .001),
              ], reason: why);
              expect(
                [
                  tester.getSize(find.byIcon(glyph)),
                  tester.getCenter(find.byIcon(glyph)).dy,
                  _iconColor(tester, glyph),
                ],
                [Size.square(size), tester.getCenter(_pill).dy, _text1],
                reason: why,
              );
            }
          }
        }
      },
    );

    testWidgets(
      'a long label is cut between the glyph and the chevron, at its most and in a narrow row',
      (tester) async {
        const long = 'A provider whose name is far longer than any pill shows';
        for (final width in [600.0, 200.0]) {
          await pumpKit(
            tester,
            Center(
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: width),
                child: const NfPickerPill(
                  label: long,
                  icon: glyph,
                  onPressed: _none,
                ),
              ),
            ),
            preset: FormFactorPreset.desktop,
          );
          expect(tester.takeException(), isNull);
          expect(_paragraph(tester, long).didExceedMaxLines, isTrue);
          expect(gaps(tester, long, TextDirection.ltr), [16, 8, 8, 16]);
          // The padding, both glyphs with their gaps, and the label's most.
          expect(
            tester.getSize(_pill).width,
            width == 200 ? 200 : 16 + 18 + 8 + 280 + 8 + 18 + 16,
          );
        }
      },
    );

    testWidgets('widthOf counts it', (tester) async {
      for (final preset in [
        FormFactorPreset.phonePortrait,
        FormFactorPreset.tabletLandscape,
        FormFactorPreset.desktop,
        FormFactorPreset.tv,
      ]) {
        for (final textScale in [1.0, 1.5, 2.0]) {
          for (final label in ['Nimbus', 'All providers']) {
            await pumpKit(
              tester,
              Center(
                child: NfPickerPill(
                  label: label,
                  icon: glyph,
                  onPressed: _none,
                ),
              ),
              preset: preset,
              textScale: textScale,
            );
            expect(
              NfPickerPill.widthOf(tester.element(_pill), label, icon: glyph),
              tester.getSize(_pill).width,
              reason: '${preset.name} ×$textScale: $label',
            );
          }
        }
      }
    });

    testWidgets(
      "is black on a TV's white and dimmed with a disabled pill, and a screen reader hears the label alone",
      (tester) async {
        final handle = tester.ensureSemantics();
        await pumpKit(
          tester,
          const Center(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              spacing: 24,
              children: [
                NfPickerPill(
                  label: 'Nimbus',
                  icon: glyph,
                  onPressed: _none,
                  autofocus: true,
                ),
                NfButton(label: 'Other', onPressed: _none),
              ],
            ),
          ),
          preset: FormFactorPreset.tv,
        );
        await tester.pumpAndSettle();
        expect(
          [surfaceColor(tester, _pill), _iconColor(tester, glyph)],
          [_text1, _black],
        );
        expect(
          tester.getSemantics(_pill),
          isSemantics(isButton: true, label: 'Nimbus'),
        );
        await press(tester, 'R');
        await tester.pumpAndSettle();
        expect(_iconColor(tester, glyph), _text1);
        await pumpKit(
          tester,
          const Center(
            child: NfPickerPill(label: 'Nimbus', icon: glyph, onPressed: null),
          ),
        );
        expectColor(_iconColor(tester, glyph)!, 0x61F5F5F5);
        handle.dispose();
      },
    );

    kitGolden(
      'nf_picker_pill_glyph',
      () => const _GlyphSpecimen(),
    ); // a glyph on a pill, a disabled one and one that cuts its label

    testWidgets(
      'its golden specimen is drawn on every preset, in both directions, with no overflow, inside the window, and rests',
      (tester) async {
        for (final preset in [
          FormFactorPreset.phonePortrait,
          FormFactorPreset.desktop,
          FormFactorPreset.tv,
        ]) {
          for (final direction in TextDirection.values) {
            final why = '${preset.name} ${direction.name}';
            final shot = await pumpSpecimen(
              tester,
              const _GlyphSpecimen(),
              preset: preset,
              direction: direction,
            );
            expect(tester.takeException(), isNull, reason: why);
            expect(find.byIcon(glyph), findsNWidgets(3), reason: why);
            final window =
                tester.view.physicalSize / tester.view.devicePixelRatio;
            expect(
              (Offset.zero & window).intersect(tester.getRect(shot)),
              tester.getRect(shot),
              reason: why,
            );
            await tester.binding.delayed(const Duration(seconds: 2));
            expect(tester.binding.hasScheduledFrame, isFalse, reason: why);
          }
        }
      },
    );
  });
}

/// The golden's specimen (Ruling 3C-19): the picker pill; an input chip with
/// its × and one that is text; the four status chips, the failed one with
/// Retry; and count badges of 3 and of 120, which reads 99+. All at rest:
/// nothing has focus and no pointer is over it.
class _Specimen extends StatelessWidget {
  const _Specimen();

  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsets.all(16),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 12,
      children: [
        NfPickerPill(label: 'Nimbus', onPressed: _none),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            NfInputChip(
              label: 'Action',
              onRemove: _none,
              removeLabel: 'Remove',
            ),
            NfInputChip(label: 'Title Lang: Romaji'),
          ],
        ),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            NfStatusChip(
              label: 'Nimbus',
              kind: NfStatusChipKind.answered,
              value: '8',
            ),
            NfStatusChip(
              label: 'Lumen',
              kind: NfStatusChipKind.pending,
              value: '…',
            ),
            NfStatusChip(
              label: 'Orbit',
              kind: NfStatusChipKind.empty,
              value: '· none',
            ),
            NfStatusChip(
              label: 'Kestrel',
              kind: NfStatusChipKind.failed,
              value: 'failed · Retry',
              onPressed: _none,
            ),
          ],
        ),
        Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 8,
          children: [
            NfCountBadge(count: 3),
            NfCountBadge(count: 120),
            NfCountBadge.quiet(label: '128'),
          ],
        ),
      ],
    ),
  );
}

/// The tall pill's golden specimen (plan 3T, Rulings 3T-6 and 3T-20): a tall
/// picker pill, then a disabled one, side by side as U3's band sets its
/// pills, 12 dp apart. Both at rest.
class _TallSpecimen extends StatelessWidget {
  const _TallSpecimen();

  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsets.all(16),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 12,
      children: [
        NfPickerPill(label: 'Nimbus', onPressed: _none, tall: true),
        NfPickerPill(label: 'All providers', onPressed: null, tall: true),
      ],
    ),
  );
}

/// The glyph golden's specimen (Task 3S-2): a picker pill with a glyph before
/// its label, one disabled, and one in a box that cuts its label. All at rest.
class _GlyphSpecimen extends StatelessWidget {
  const _GlyphSpecimen();

  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsets.all(16),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 12,
      children: [
        NfPickerPill(label: 'Nimbus', icon: NfIcons.film, onPressed: _none),
        NfPickerPill(label: 'Nimbus', icon: NfIcons.film, onPressed: null),
        SizedBox(
          width: 130,
          child: NfPickerPill(
            label: 'All providers',
            icon: NfIcons.film,
            onPressed: _none,
          ),
        ),
      ],
    ),
  );
}
