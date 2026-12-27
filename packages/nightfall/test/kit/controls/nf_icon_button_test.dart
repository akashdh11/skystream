import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:flutter/semantics.dart' show SemanticsNode;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/src/kit/controls/nf_button.dart';
import 'package:nightfall/src/kit/controls/nf_count_badge.dart';
import 'package:nightfall/src/kit/controls/nf_icon_button.dart';
import 'package:nightfall/src/kit/feedback/nf_spinner.dart';
import 'package:nightfall/src/kit/icons/nf_icons.dart';
import 'package:nightfall/src/kit/interaction/nf_interactive.dart';
import 'package:nightfall/src/tokens/nf_colors.dart';
import 'package:sky_test/sky_test.dart';

import '../../support/kit_harness.dart';
import '../../support/probes.dart';

// NfIconButton's tests, split from nf_button_test.dart (1C-9 review). Its
// golden specimen is drawn with the buttons', in nf_button_test.dart.
void main() {
  group('NfIconButton', () {
    Finder icon(NfIconButtonStyle style) => find.byKey(ValueKey(style));
    Color? glyph(WidgetTester tester, Finder button) => tester
        .widget<Icon>(find.descendant(of: button, matching: find.byType(Icon)))
        .color;

    testWidgets(
      'sizes: the disc and the glyph per size and device, and the 48 dp box off a TV only',
      (tester) async {
        for (final (preset, discs, glyphs, boxes) in [
          (
            FormFactorPreset.phonePortrait,
            [48.0, 40.0, 32.0],
            [22.0, 20.0, 16.0],
            [48.0, 48.0, 48.0],
          ),
          (
            FormFactorPreset.desktop,
            [52.0, 40.0, 32.0],
            [22.0, 20.0, 16.0],
            [52.0, 48.0, 48.0],
          ),
          (
            FormFactorPreset.tv,
            [36.0, 30.0, 24.0],
            [16.0, 14.0, 12.0],
            [36.0, 30.0, 24.0],
          ),
        ]) {
          await pumpKit(
            tester,
            Center(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final size in NfButtonSize.values.reversed)
                    NfIconButton(
                      key: ValueKey(size),
                      icon: NfIcons.close,
                      tooltip: size.name,
                      onPressed: () {},
                      size: size,
                    ),
                ],
              ),
            ),
            preset: preset,
          );
          final sizes = NfButtonSize.values.reversed.toList();
          expect(
            [
              for (final s in sizes) tester.getSize(find.byKey(ValueKey(s))),
              for (final s in sizes)
                tester.getSize(
                  find.descendant(
                    of: find.byKey(ValueKey(s)),
                    matching: find.byKey(const ValueKey('nf.surface')),
                  ),
                ),
              for (final s in sizes)
                tester
                    .widget<Icon>(
                      find.descendant(
                        of: find.byKey(ValueKey(s)),
                        matching: find.byType(Icon),
                      ),
                    )
                    .size,
            ],
            [
              for (final box in boxes) Size(box, box),
              for (final disc in discs) Size(disc, disc),
              ...glyphs,
            ],
            reason: preset.name,
          );
          // The ink and the ring take the disc, in the middle of the box.
          for (final (i, size) in sizes.indexed) {
            final shape = tester
                .widget<NfInteractive>(
                  find.descendant(
                    of: find.byKey(ValueKey(size)),
                    matching: find.byType(NfInteractive),
                  ),
                )
                .shape;
            expect(
              shape
                  .getOuterPath(Rect.fromLTWH(0, 0, boxes[i], boxes[i]))
                  .getBounds(),
              Rect.fromCenter(
                center: Offset(boxes[i] / 2, boxes[i] / 2),
                width: discs[i],
                height: discs[i],
              ),
              reason: '${preset.name} ${size.name}',
            );
          }
        }
      },
    );

    testWidgets(
      'styles: filled #F5F5F5 with a black glyph, tonal #232323, ghost and quiet no fill with a #ABABAB glyph for quiet, floating #141414 with a hairline, veil white 8 %, arrow #141414 at 90 % with a hairline',
      (tester) async {
        await pumpKit(
          tester,
          Center(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final s in NfIconButtonStyle.values)
                  NfIconButton(
                    key: ValueKey(s),
                    icon: NfIcons.close,
                    tooltip: s.name,
                    onPressed: () {},
                    style: s,
                  ),
              ],
            ),
          ),
        );
        expect(
          [
            for (final s in NfIconButtonStyle.values)
              (
                surfaceColor(tester, icon(s)),
                glyph(tester, icon(s)),
                surfaceBorder(tester, icon(s)),
              ),
          ],
          [
            (const Color(0xFFF5F5F5), const NfColors().onWhite1, null),
            (const Color(0xFF232323), const Color(0xFFF5F5F5), null),
            (null, const Color(0xFFF5F5F5), null),
            (null, const Color(0xFFABABAB), null),
            (
              const Color(0xFF141414),
              const Color(0xFFF5F5F5),
              Border.all(color: const Color(0x14FFFFFF)),
            ),
            (const Color(0x14FFFFFF), const Color(0xFFF5F5F5), null),
            (
              const Color(0xE6141414),
              const Color(0xFFF5F5F5),
              Border.all(color: const Color(0x14FFFFFF)),
            ),
          ],
        );
        // The default is a ghost button, and the disc is a circle.
        await pumpKit(
          tester,
          Center(
            child: NfIconButton(
              icon: NfIcons.close,
              tooltip: 'Close',
              onPressed: () {},
            ),
          ),
        );
        expect(surfaceColor(tester, find.byType(NfIconButton)), isNull);
        expect(
          tester
              .widget<DecoratedBox>(find.byKey(const ValueKey('nf.surface')))
              .decoration,
          const BoxDecoration(shape: BoxShape.circle),
        );
      },
    );

    testWidgets(
      'a filled one is tonal at rest on a TV, where white is the focus',
      (tester) async {
        await pumpKit(
          tester,
          Center(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final id in ['has it', 'rests'])
                  NfIconButton(
                    key: ValueKey(id),
                    icon: NfIcons.add,
                    tooltip: id,
                    onPressed: () {},
                    style: NfIconButtonStyle.filled,
                    stopId: id,
                    autofocus: id == 'has it',
                  ),
              ],
            ),
          ),
          preset: FormFactorPreset.tv,
        );
        const colors = NfColors();
        expectFocus('has it');
        for (final (id, fill, on) in [
          ('has it', colors.text1, colors.onWhite1),
          ('rests', colors.surface4, colors.text1),
        ]) {
          final button = find.byKey(ValueKey(id));
          expect(surfaceColor(tester, button), fill, reason: id);
          expect(glyph(tester, button), on, reason: id);
        }
      },
    );

    testWidgets(
      'a disabled one on the white of a focused row is black on it, not white',
      (tester) async {
        await pumpKit(
          tester,
          const Center(
            child: NfIconButton(
              key: ValueKey('off'),
              icon: NfIcons.download,
              tooltip: 'Install',
              onPressed: null,
              onWhite: true,
            ),
          ),
          preset: FormFactorPreset.tv,
        );
        const colors = NfColors();
        final button = find.byKey(const ValueKey('off'));
        expect(surfaceColor(tester, button), colors.veilOnWhite);
        expect(glyph(tester, button), colors.onWhite3);
      },
    );

    testWidgets(
      'danger turns the glyph #FF8A8A; disabled is 12 % and 38 %, and a bare glyph has no container to dim',
      (tester) async {
        await pumpKit(
          tester,
          Center(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                NfIconButton(
                  key: const ValueKey('danger'),
                  icon: NfIcons.trash,
                  tooltip: 'Remove',
                  onPressed: () {},
                  danger: true,
                ),
                NfIconButton(
                  key: const ValueKey('quiet danger'),
                  icon: NfIcons.trash,
                  tooltip: 'Remove',
                  onPressed: () {},
                  style: NfIconButtonStyle.quiet,
                  danger: true,
                ),
                const NfIconButton(
                  key: ValueKey('tonal off'),
                  icon: NfIcons.trash,
                  tooltip: 'Remove',
                  onPressed: null,
                  style: NfIconButtonStyle.tonal,
                ),
                const NfIconButton(
                  key: ValueKey('ghost off'),
                  icon: NfIcons.trash,
                  tooltip: 'Remove',
                  onPressed: null,
                ),
              ],
            ),
          ),
        );
        Finder key(String k) => find.byKey(ValueKey(k));
        expect(glyph(tester, key('danger')), const Color(0xFFFF8A8A));
        expect(glyph(tester, key('quiet danger')), const Color(0xFFFF8A8A));
        expect(
          [
            surfaceColor(tester, key('tonal off'))!.a,
            glyph(tester, key('tonal off'))!.a,
          ],
          [closeTo(.12, .01), closeTo(.38, .01)],
        );
        expect(
          [
            surfaceColor(tester, key('ghost off')),
            glyph(tester, key('ghost off'))!.a,
          ],
          [null, closeTo(.38, .01)],
        );
      },
    );

    testWidgets(
      'dangerFill turns the disc of a tonal danger button red at 14 %, as a danger-tonal button\'s; off and with a TV\'s focus it looks as any other',
      (tester) async {
        Finder key(String k) => find.byKey(ValueKey(k));
        for (final preset in [
          FormFactorPreset.phonePortrait,
          FormFactorPreset.desktop,
          FormFactorPreset.tv,
        ]) {
          await pumpKit(
            tester,
            Center(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  NfButton(
                    key: const ValueKey('pill'),
                    label: 'Delete',
                    danger: true,
                    onPressed: () {},
                  ),
                  for (final (name, onPressed) in [
                    ('on', () {}),
                    ('off', null),
                  ])
                    NfIconButton(
                      key: ValueKey(name),
                      icon: NfIcons.trash,
                      tooltip: 'Delete',
                      onPressed: onPressed,
                      style: NfIconButtonStyle.tonal,
                      danger: true,
                      dangerFill: true,
                      stopId: name,
                    ),
                ],
              ),
            ),
            preset: preset,
          );
          final reason = preset.name;
          expectColor(surfaceColor(tester, key('on'))!, 0x24FF5D5D);
          expect(
            surfaceColor(tester, key('on')),
            surfaceColor(tester, key('pill')),
            reason: reason,
          );
          expect(glyph(tester, key('on')), const Color(0xFFFF8A8A));
          expect(
            surfaceColor(tester, key('off')),
            const Color(0xFFF5F5F5).withValues(alpha: .12),
            reason: reason,
          );
        }
        await press(tester, 'R R');
        await tester.pumpAndSettle();
        expectFocus('on');
        expect(surfaceColor(tester, key('on')), const Color(0xFFF5F5F5));
        expect(glyph(tester, key('on')), const Color(0xFFB3261E));
        for (final (style, danger) in [
          (NfIconButtonStyle.tonal, false),
          (NfIconButtonStyle.ghost, true),
        ]) {
          expect(
            () => NfIconButton(
              icon: NfIcons.trash,
              tooltip: 'Delete',
              onPressed: () {},
              style: style,
              danger: danger,
              dangerFill: true,
            ),
            throwsAssertionError,
          );
        }
      },
    );

    testWidgets(
      'TV: ghost and quiet rest tonal; focus is a white disc with a black glyph, #B3261E for danger, ×1.1, no ring',
      (tester) async {
        await pumpKit(
          tester,
          Center(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                NfIconButton(
                  key: const ValueKey(NfIconButtonStyle.ghost),
                  icon: NfIcons.close,
                  tooltip: 'Close',
                  onPressed: () {},
                  stopId: 'ghost',
                  autofocus: true,
                ),
                const SizedBox(width: 12),
                NfIconButton(
                  key: const ValueKey(NfIconButtonStyle.quiet),
                  icon: NfIcons.more,
                  tooltip: 'More',
                  onPressed: () {},
                  style: NfIconButtonStyle.quiet,
                  stopId: 'quiet',
                ),
                const SizedBox(width: 12),
                NfIconButton(
                  key: const ValueKey(NfIconButtonStyle.floating),
                  icon: NfIcons.back,
                  tooltip: 'Back',
                  onPressed: () {},
                  style: NfIconButtonStyle.floating,
                  stopId: 'floating',
                ),
                const SizedBox(width: 12),
                NfIconButton(
                  key: const ValueKey(NfIconButtonStyle.tonal),
                  icon: NfIcons.trash,
                  tooltip: 'Remove',
                  onPressed: () {},
                  style: NfIconButtonStyle.tonal,
                  danger: true,
                  stopId: 'tonal',
                ),
              ],
            ),
          ),
          preset: FormFactorPreset.tv,
        );
        await tester.pumpAndSettle();
        expectFocus('ghost');
        // [fill, glyph, scale, ring], in the order of the row.
        const row = [
          NfIconButtonStyle.ghost,
          NfIconButtonStyle.quiet,
          NfIconButtonStyle.floating,
          NfIconButtonStyle.tonal,
        ];
        List<(Color?, Color?, double, bool)> looks() => [
          for (final s in row)
            (
              surfaceColor(tester, icon(s)),
              glyph(tester, icon(s)),
              visualScale(tester, icon(s)),
              ringVisible(tester, icon(s)),
            ),
        ];
        const white = Color(0xFFF5F5F5);
        const tonal = Color(0xFF232323);
        expect(looks(), const [
          // Ghost, focused: white, with a black glyph, at ×1.1.
          (white, Color(0xFF000000), 1.1, false),
          // Quiet rests tonal on a TV, with its own glyph.
          (tonal, Color(0xFFABABAB), 1.0, false),
          // Floating keeps its look.
          (Color(0xFF141414), white, 1.0, false),
          // Danger: only the glyph is red.
          (tonal, Color(0xFFFF8A8A), 1.0, false),
        ]);
        expect(
          surfaceBorder(tester, icon(NfIconButtonStyle.floating)),
          Border.all(color: const Color(0x14FFFFFF), width: .75),
        );
        // Floating, focused: a white disc and no hairline, which the white
        // would hide.
        await press(tester, 'R R');
        await tester.pumpAndSettle();
        expectFocus('floating');
        expect(
          [
            surfaceColor(tester, icon(NfIconButtonStyle.floating)),
            surfaceBorder(tester, icon(NfIconButtonStyle.floating)),
            visualScale(tester, icon(NfIconButtonStyle.floating)),
          ],
          [white, null, 1.1],
        );
        await press(tester, 'R');
        await tester.pumpAndSettle();
        expectFocus('tonal');
        expect(looks(), const [
          (tonal, white, 1.0, false),
          (tonal, Color(0xFFABABAB), 1.0, false),
          (Color(0xFF141414), white, 1.0, false),
          // Danger, focused: white, with a #B3261E glyph.
          (white, Color(0xFFB3261E), 1.1, false),
        ]);
        // OK held: #DDDDDD at ×1.0.
        await tester.sendKeyDownEvent(LogicalKeyboardKey.select);
        await tester.pump(const Duration(milliseconds: 100));
        expect(
          [
            surfaceColor(tester, icon(NfIconButtonStyle.tonal)),
            visualScale(tester, icon(NfIconButtonStyle.tonal)),
          ],
          [const Color(0xFFDDDDDD), 1.0],
        );
        await tester.sendKeyUpEvent(LogicalKeyboardKey.select);
      },
    );

    testWidgets(
      'a toggle swaps to its selectedIcon and is a switch that is on or off; any other is a button that reports no toggled state (1C Ruling 61)',
      (tester) async {
        final handle = tester.ensureSemantics();
        Future<void> pump({
          IconData? selectedIcon,
          bool selected = false,
          FormFactorPreset preset = FormFactorPreset.phonePortrait,
        }) => pumpKit(
          tester,
          Center(
            child: NfIconButton(
              icon: NfIcons.bookmark,
              selectedIcon: selectedIcon,
              selected: selected,
              tooltip: 'Bookmark',
              onPressed: () {},
              style: NfIconButtonStyle.tonal,
            ),
          ),
          preset: preset,
        );
        SemanticsNode node() => tester.getSemantics(find.byType(NfIconButton));
        // The name is the label, which is the tooltip, and the tooltip is not read
        // (1C Ruling 64). It is no button: macOS and Windows read a node that is
        // both as a button alone, and never say whether it is on.
        Matcher toggled({required bool on}) => isSemantics(
          isButton: false,
          label: 'Bookmark',
          tooltip: '',
          hasTapAction: true,
          hasToggledState: true,
          isToggled: on,
          hasSelectedState: false,
        );
        await pump(selectedIcon: NfIcons.bookmarked);
        expect(
          [
            find.byIcon(NfIcons.bookmark).evaluate().length,
            find.byIcon(NfIcons.bookmarked).evaluate().length,
          ],
          [1, 0],
        );
        expect(node(), toggled(on: false));
        await pump(selectedIcon: NfIcons.bookmarked, selected: true);
        expect(
          [
            find.byIcon(NfIcons.bookmark).evaluate().length,
            find.byIcon(NfIcons.bookmarked).evaluate().length,
          ],
          [0, 1],
        );
        expect(node(), toggled(on: true));
        // The fill stays: only the glyph changes.
        expect(
          surfaceColor(tester, find.byType(NfIconButton)),
          const Color(0xFF232323),
        );
        // Not a toggle: `selected` does nothing and nothing is reported.
        for (final selected in [false, true]) {
          await pump(selected: selected);
          expect(find.byIcon(NfIcons.bookmark), findsOneWidget);
          expect(
            node(),
            isSemantics(
              isButton: true,
              label: 'Bookmark',
              tooltip: '',
              hasToggledState: false,
              hasSelectedState: false,
            ),
          );
        }
        // The same on a TV, where there is no tooltip at all.
        await pump(
          selectedIcon: NfIcons.bookmarked,
          selected: true,
          preset: FormFactorPreset.tv,
        );
        expect(node(), toggled(on: true));
        await pump(preset: FormFactorPreset.tv);
        expect(
          node(),
          isSemantics(
            isButton: true,
            label: 'Bookmark',
            tooltip: '',
            hasToggledState: false,
          ),
        );
        handle.dispose();
      },
    );

    testWidgets(
      'a toggle whose tooltip changes with it keeps the name it is given for a screen reader',
      (tester) async {
        final handle = tester.ensureSemantics();
        for (final (on, tooltip) in [
          (false, 'Add to bookmarks'),
          (true, 'Remove from bookmarks'),
        ]) {
          await pumpKit(
            tester,
            Center(
              child: NfIconButton(
                icon: NfIcons.bookmark,
                selectedIcon: NfIcons.bookmarked,
                selected: on,
                tooltip: tooltip,
                name: 'Bookmark',
                onPressed: () {},
              ),
            ),
            preset: FormFactorPreset.desktop,
          );
          expect(
            tester.getSemantics(find.byType(NfIconButton)),
            isSemantics(
              label: 'Bookmark',
              tooltip: '',
              hasToggledState: true,
              isToggled: on,
            ),
          );
          expect(find.byMaterialTooltip(tooltip), findsOneWidget);
        }
        handle.dispose();
      },
    );

    testWidgets(
      'the name is the label, which is the tooltip, on a phone, a desktop and a TV, and the tooltip is kept out of semantics (1C Ruling 64, IX-22)',
      (tester) async {
        final handle = tester.ensureSemantics();
        for (final preset in [
          FormFactorPreset.phonePortrait,
          FormFactorPreset.desktop,
          FormFactorPreset.tv,
        ]) {
          await pumpKit(
            tester,
            Center(
              child: NfIconButton(
                icon: NfIcons.close,
                tooltip: 'Close',
                onPressed: () {},
              ),
            ),
            preset: preset,
          );
          expect(
            tester.getSemantics(find.byType(NfIconButton)),
            isSemantics(
              isButton: true,
              label: 'Close',
              tooltip: '',
              hasTapAction: true,
              isFocusable: true,
            ),
            reason: preset.name,
          );
          // The tooltip is still there to show, off a TV; a TV has none.
          expect(
            find.byMaterialTooltip('Close'),
            preset.isTv ? findsNothing : findsOneWidget,
            reason: preset.name,
          );
          await expectLater(
            tester,
            meetsGuideline(labeledTapTargetGuideline),
            reason: preset.name,
          );
        }
        // It shows on a hover after 500 ms.
        await pumpKit(
          tester,
          Center(
            child: NfIconButton(
              icon: NfIcons.close,
              tooltip: 'Close',
              onPressed: () {},
            ),
          ),
          preset: FormFactorPreset.desktop,
        );
        expect(find.text('Close'), findsNothing);
        await hover(tester, find.byType(NfIconButton));
        await tester.pump(const Duration(milliseconds: 600));
        expect(find.text('Close'), findsOneWidget);
        // Disabled: reported so, with no tap, and still named.
        await pumpKit(
          tester,
          const Center(
            child: NfIconButton(
              icon: NfIcons.close,
              tooltip: 'Close',
              onPressed: null,
            ),
          ),
        );
        expect(
          tester.getSemantics(find.byType(NfIconButton)),
          isSemantics(
            isButton: true,
            label: 'Close',
            tooltip: '',
            hasEnabledState: true,
            isEnabled: false,
            hasTapAction: false,
          ),
        );
        handle.dispose();
      },
    );

    testWidgets(
      'the dot: 8 dp (6 on a TV) in the accent, 6 dp (5) in from the top and the end of the disc, from inside the hairline of a floating one, cut out of it in its colour',
      (tester) async {
        Finder dot() => find.byWidgetPredicate(
          (w) =>
              w is DecoratedBox &&
              w.decoration is BoxDecoration &&
              (w.decoration as BoxDecoration).color == const Color(0xFFE6E6E6),
        );
        BoxDecoration decoration() =>
            tester.widget<DecoratedBox>(dot()).decoration as BoxDecoration;
        Future<void> pump(
          NfIconButtonStyle style, {
          bool withDot = true,
          NfButtonSize size = NfButtonSize.m,
          TextDirection direction = TextDirection.ltr,
          FormFactorPreset preset = FormFactorPreset.phonePortrait,
        }) => pumpKit(
          tester,
          Center(
            child: NfIconButton(
              icon: NfIcons.settings,
              tooltip: 'Settings, needs attention',
              onPressed: () {},
              style: style,
              size: size,
              dot: withDot,
            ),
          ),
          direction: direction,
          preset: preset,
        );
        final disc = find.byKey(const ValueKey('nf.surface'));
        // How far the dot is from the top and the end of the disc's outer edge.
        List<double> from() => [
          tester.getTopRight(disc).dx - tester.getTopRight(dot()).dx,
          tester.getTopRight(dot()).dy - tester.getTopRight(disc).dy,
        ];
        // Phone: a floating button has a 1 dp hairline, and the dot is measured from
        // inside it, so it is 7 dp from the outer edge.
        await pump(NfIconButtonStyle.floating);
        expect(tester.getSize(dot()), const Size(8, 8));
        expect(from(), [7, 7]);
        expect(decoration().shape, BoxShape.circle);
        expect(decoration().boxShadow, const [
          BoxShadow(color: Color(0xFF141414), spreadRadius: 2),
        ]);
        // It takes no room: the button is as big as one without it.
        final withDot = tester.getSize(find.byType(NfIconButton));
        await pump(NfIconButtonStyle.floating, withDot: false);
        expect(dot(), findsNothing);
        expect(tester.getSize(find.byType(NfIconButton)), withDot);
        // A tonal disc has no hairline: 6 dp. It cuts the dot out in #232323, and a
        // bare glyph has nothing to cut it out of.
        await pump(NfIconButtonStyle.tonal);
        expect(from(), [6, 6]);
        expect(decoration().boxShadow, const [
          BoxShadow(color: Color(0xFF232323), spreadRadius: 2),
        ]);
        await pump(NfIconButtonStyle.ghost);
        expect(from(), [6, 6]);
        expect(decoration().boxShadow, isNull);
        // Right to left: the end is the left.
        await pump(NfIconButtonStyle.floating, direction: TextDirection.rtl);
        expect(
          [
            tester.getTopLeft(dot()).dx - tester.getTopLeft(disc).dx,
            tester.getTopLeft(dot()).dy - tester.getTopLeft(disc).dy,
          ],
          [7, 7],
        );
        // TV: 6 dp, 5 dp in, and 5.75 dp from inside the 0.75 dp hairline. Quiet and
        // ghost rest tonal there, with no hairline, and cut the dot out in #232323.
        await pump(NfIconButtonStyle.floating, preset: FormFactorPreset.tv);
        expect(tester.getSize(dot()), const Size(6, 6));
        expect(from(), [5.75, 5.75]);
        await pump(NfIconButtonStyle.quiet, preset: FormFactorPreset.tv);
        expect(from(), [5, 5]);
        expect(decoration().boxShadow, const [
          BoxShadow(color: Color(0xFF232323), spreadRadius: 2),
        ]);
        // The cut-out never bites the outline: the dot and its ring lie inside the
        // hairline, on an M and an S, on a phone and on a TV. (The board draws a
        // dot on an M only. On an L the corner is further from the middle, and
        // the same inset leaves the ring 0.4 dp past the outline.)
        for (final preset in [
          FormFactorPreset.phonePortrait,
          FormFactorPreset.tv,
        ]) {
          for (final size in [NfButtonSize.m, NfButtonSize.s]) {
            await pump(NfIconButtonStyle.floating, size: size, preset: preset);
            final hairline = preset.isTv ? .75 : 1.0;
            final inside = tester.getRect(disc).width / 2 - hairline;
            final reach =
                (tester.getCenter(dot()) - tester.getCenter(disc)).distance +
                tester.getSize(dot()).width / 2 +
                2;
            expect(
              reach,
              lessThanOrEqualTo(inside),
              reason: '${preset.name} ${size.name}',
            );
          }
        }
      },
    );

    testWidgets(
      'a dot is for an S or an M icon button: the board draws it on an M, and on an L disc it spills past the outline, so an L one asserts (1C Ruling 74)',
      (tester) async {
        for (final size in [NfButtonSize.s, NfButtonSize.m]) {
          await pumpKit(
            tester,
            Center(
              child: NfIconButton(
                icon: NfIcons.settings,
                tooltip: 'Settings',
                onPressed: () {},
                size: size,
                dot: true,
              ),
            ),
          );
          expect(tester.takeException(), isNull, reason: size.name);
        }
        // An L icon button is fine without one.
        await pumpKit(
          tester,
          Center(
            child: NfIconButton(
              icon: NfIcons.settings,
              tooltip: 'Settings',
              onPressed: () {},
              size: NfButtonSize.l,
            ),
          ),
        );
        expect(tester.takeException(), isNull);
        expect(
          () => NfIconButton(
            icon: NfIcons.settings,
            tooltip: 'Settings',
            onPressed: () {},
            size: NfButtonSize.l,
            dot: true,
          ),
          throwsAssertionError,
        );
      },
    );

    testWidgets(
      'a host under 48 dp never squashes the disc: an S in a host of 32 has its 32 dp disc in a box 48 wide and 32 high, a host of 40 gives a box of 40, and the disc lies in the middle of it, on a phone and a desktop (1C Ruling 79)',
      (tester) async {
        Widget close({NfButtonSize size = NfButtonSize.s}) => NfIconButton(
          icon: NfIcons.close,
          tooltip: 'Close',
          onPressed: () {},
          size: size,
          style: NfIconButtonStyle.tonal,
        );
        Widget loose(double maxHeight, Widget child) => ConstrainedBox(
          constraints: BoxConstraints(maxHeight: maxHeight),
          child: child,
        );
        for (final preset in [
          FormFactorPreset.phonePortrait,
          FormFactorPreset.desktop,
        ]) {
          // [the host, the box's height, the disc's side].
          for (final (name, host, box, side)
              in <(String, Widget, double, double)>[
                ('S in a loose host of 32', loose(32, close()), 32.0, 32.0),
                (
                  'S in a tight host of 32',
                  SizedBox(height: 32, child: close()),
                  32.0,
                  32.0,
                ),
                (
                  'S in a 32 dp horizontal list',
                  SizedBox(
                    height: 32,
                    width: 300,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      children: [close()],
                    ),
                  ),
                  32.0,
                  32.0,
                ),
                ('S in a loose host of 40', loose(40, close()), 40.0, 32.0),
                ('S in a loose host of 48', loose(48, close()), 48.0, 32.0),
                ('S in a loose host of 100', loose(100, close()), 48.0, 32.0),
                (
                  'S in a tight host of 64',
                  SizedBox(height: 64, child: close()),
                  64.0,
                  32.0,
                ),
                (
                  'M in a loose host of 40',
                  loose(40, close(size: NfButtonSize.m)),
                  40.0,
                  40.0,
                ),
                (
                  'M in a loose host of 44',
                  loose(44, close(size: NfButtonSize.m)),
                  44.0,
                  40.0,
                ),
              ]) {
            await pumpKit(tester, Center(child: host), preset: preset);
            final button = find.byType(NfIconButton);
            final disc = find.descendant(
              of: button,
              matching: find.byKey(const ValueKey('nf.surface')),
            );
            final reason = '${preset.name} $name';
            expect(
              [tester.getSize(button), tester.getSize(disc)],
              [Size(48, box), Size(side, side)],
              reason: reason,
            );
            expect(
              tester.getCenter(disc),
              tester.getCenter(button),
              reason: reason,
            );
            expect(tester.takeException(), isNull, reason: reason);
          }
        }
      },
    );

    testWidgets(
      'in a host under 48 dp the layer and the ring still follow the disc: over all of an S in a host of 32, to its very edge all round, over its 32 dp and not the margin of the box in a host of 40, and over all of it in a host that is narrower than it (1C Ruling 79)',
      (tester) async {
        Widget framed(
          Widget Function(Widget button) host, {
          bool focus = false,
        }) => _framed(
          host(
            NfIconButton(
              icon: NfIcons.close,
              tooltip: 'Close',
              onPressed: () {},
              size: NfButtonSize.s,
              style: NfIconButtonStyle.tonal,
              stopId: 'close',
              autofocus: focus,
            ),
          ),
          width: 160,
          height: 120,
        );
        Finder disc() => find.descendant(
          of: find.byType(NfIconButton),
          matching: find.byKey(const ValueKey('nf.surface')),
        );
        // Points of the disc's edge, as far from its middle as [r], at the top,
        // the bottom, the left, the right and on a diagonal.
        List<(String, Offset)> round(double r) => [
          ('top', Offset(0, -r)),
          ('bottom', Offset(0, r)),
          ('left', Offset(-r, 0)),
          ('right', Offset(r, 0)),
          ('diagonal', Offset(r * 0.7071, r * 0.7071)),
        ];
        for (final (reason, host, sides)
            in <(String, Widget Function(Widget), bool)>[
              (
                'a host of 32',
                (button) => ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 32),
                  child: button,
                ),
                true,
              ),
              (
                'a host of 40',
                (button) => ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 40),
                  child: button,
                ),
                true,
              ),
              // Narrower than the disc: the box is as wide as the host, and the disc
              // overflows it evenly. An ink well paints in its box, so the layer
              // cannot reach the sides of the disc that lie beyond it; the ring, which
              // is not clipped, still lies all round.
              (
                'a host 24 wide',
                (button) => SizedBox(width: 24, child: button),
                false,
              ),
            ]) {
          // Hover: 8 % white over the disc, 1.5 dp in from its edge all round, and
          // nothing 1.5 dp beyond it.
          await pumpKit(
            tester,
            framed(host),
            preset: FormFactorPreset.tabletPortrait,
          );
          await hover(tester, find.byType(NfIconButton));
          await tester.pump(const Duration(milliseconds: 100));
          var middle = tester.getCenter(disc());
          for (final (where, at) in round(14.5)) {
            if (!sides && (where == 'left' || where == 'right')) continue;
            _expectPixel(
              await _pixel(tester, middle + at),
              0xFF343434,
              '$reason, hover 1.5 dp inside the $where',
            );
          }
          for (final (where, at) in round(17.5)) {
            _expectPixel(
              await _pixel(tester, middle + at),
              0xFF000000,
              '$reason, hover 1.5 dp beyond the $where',
            );
          }
          // Keyboard focus: a white band 2 to 5 dp beyond the disc, 19.5 dp from
          // its middle, and none beyond that. A ring round the box would lie further out.
          await pumpKit(
            tester,
            framed(host, focus: true),
            preset: FormFactorPreset.tabletPortrait,
          );
          await press(tester, 'R');
          await tester.pumpAndSettle();
          expect(
            ringVisible(tester, find.byType(NfIconButton)),
            isTrue,
            reason: reason,
          );
          middle = tester.getCenter(disc());
          for (final (where, at) in round(19.5)) {
            _expectPixel(
              await _pixel(tester, middle + at),
              0xFFF5F5F5,
              '$reason, the ring at the $where',
            );
          }
          for (final (where, at) in round(23.5)) {
            _expectPixel(
              await _pixel(tester, middle + at),
              0xFF000000,
              '$reason, beyond the ring at the $where',
            );
          }
        }
      },
    );

    testWidgets(
      'the 48 dp box takes taps, and the layer and the ring follow the disc inside it',
      (tester) async {
        var taps = 0;
        Widget framed({bool focus = true}) => _framed(
          NfIconButton(
            icon: NfIcons.close,
            tooltip: 'Close',
            onPressed: () => taps++,
            size: NfButtonSize.s,
            style: NfIconButtonStyle.tonal,
            stopId: 'close',
            autofocus: focus,
          ),
          width: 120,
          height: 100,
        );
        await pumpKit(tester, framed(), preset: FormFactorPreset.desktop);
        // The shape the ink well and the ring take their outline from: a circle
        // 8 dp in from the box, at every size the ring grows to.
        final shape = tester
            .widget<NfInteractive>(
              find.descendant(
                of: find.byType(NfIconButton),
                matching: find.byType(NfInteractive),
              ),
            )
            .shape;
        expect(
          [
            for (final r in [
              const Rect.fromLTWH(0, 0, 48, 48),
              const Rect.fromLTWH(-5, -5, 58, 58),
            ])
              shape.getOuterPath(r).getBounds(),
          ],
          [
            const Rect.fromLTWH(8, 8, 32, 32),
            const Rect.fromLTWH(3, 3, 42, 42),
          ],
        );
        // A tap in the corner of the box, outside the disc, presses the button.
        await tester.tapAt(
          tester.getTopLeft(find.byKey(const ValueKey('nf.surface'))) -
              const Offset(4, 4),
        );
        expect(taps, 1);
        // Keyboard focus: the white band lies 2 to 5 dp beyond the disc, which is
        // r 18 to 21 from its middle. A ring round the box would lie at 26 to 29.
        await press(tester, 'R');
        await tester.pumpAndSettle();
        expect(ringVisible(tester, find.byType(NfIconButton)), isTrue);
        final middle = tester.getCenter(find.byType(NfIconButton));
        Future<Color> at(double r) => _pixel(tester, middle + Offset(r, 0));
        expect(
          [await at(19.5), await at(27.5)],
          [const Color(0xFFF5F5F5), const Color(0xFF000000)],
        );
        // Hover: the layer is 8 % white over the disc, and nothing over the rest of the box.
        await pumpKit(
          tester,
          framed(focus: false),
          preset: FormFactorPreset.desktop,
        );
        await hover(tester, find.byType(NfIconButton));
        await tester.pump(const Duration(milliseconds: 100));
        expectColor(
          await _pixel(
            tester,
            tester.getCenter(find.byType(NfIconButton)) + const Offset(0, 11),
          ),
          0xFF343434,
        );
        expectColor(
          await _pixel(
            tester,
            tester.getCenter(find.byType(NfIconButton)) + const Offset(0, 20),
          ),
          0xFF000000,
        );
        // On a TV the box is the disc.
        await pumpKit(
          tester,
          Center(
            child: NfIconButton(
              icon: NfIcons.close,
              tooltip: 'Close',
              onPressed: () {},
              size: NfButtonSize.s,
            ),
          ),
          preset: FormFactorPreset.tv,
        );
        expect(
          tester
              .widget<NfInteractive>(
                find.descendant(
                  of: find.byType(NfIconButton),
                  matching: find.byType(NfInteractive),
                ),
              )
              .shape,
          const CircleBorder(),
        );
      },
    );

    testWidgets(
      'OK on a remote and Enter on a keyboard activate a focused icon button once; it uses the focus node it is given',
      (tester) async {
        for (final preset in [FormFactorPreset.tv, FormFactorPreset.desktop]) {
          var presses = 0;
          final node = FocusNode();
          addTearDown(node.dispose);
          await pumpKit(
            tester,
            Center(
              child: NfIconButton(
                icon: NfIcons.close,
                tooltip: 'Close',
                onPressed: () => presses++,
                focusNode: node,
                autofocus: true,
              ),
            ),
            preset: preset,
          );
          await tester.pump();
          expect(node.hasFocus, isTrue, reason: preset.name);
          await press(tester, 'O');
          expect(presses, 1, reason: preset.name);
        }
      },
    );

    testWidgets(
      'the hover layer of a danger icon button is red, and of any other white',
      (tester) async {
        await pumpKit(
          tester,
          _framed(
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                NfIconButton(
                  key: const ValueKey('danger'),
                  icon: NfIcons.trash,
                  tooltip: 'Remove',
                  onPressed: () {},
                  size: NfButtonSize.s,
                  danger: true,
                ),
                NfIconButton(
                  key: const ValueKey('plain'),
                  icon: NfIcons.close,
                  tooltip: 'Close',
                  onPressed: () {},
                  size: NfButtonSize.s,
                ),
              ],
            ),
            width: 160,
          ),
          preset: FormFactorPreset.desktop,
        );
        // Inside the disc, below its glyph.
        Future<Color> disc(String key) => _pixel(
          tester,
          tester.getCenter(find.byKey(ValueKey(key))) + const Offset(0, 11),
        );
        await hover(tester, find.byKey(const ValueKey('danger')));
        await tester.pump(const Duration(milliseconds: 100));
        expectColor(await disc('danger'), 0xFF140B0B);
        expectColor(await disc('plain'), 0xFF000000);
        await hover(tester, find.byKey(const ValueKey('plain')));
        await tester.pump(const Duration(milliseconds: 100));
        expectColor(await disc('danger'), 0xFF000000);
        expectColor(await disc('plain'), 0xFF141414);
      },
    );

    testWidgets(
      'every size is a tap target of 48 dp for a screen reader, and has a name',
      (tester) async {
        final handle = tester.ensureSemantics();
        await pumpKit(
          tester,
          Center(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final size in NfButtonSize.values)
                  NfIconButton(
                    icon: NfIcons.close,
                    tooltip: size.name,
                    onPressed: () {},
                    size: size,
                    style: NfIconButtonStyle.tonal,
                  ),
              ],
            ),
          ),
        );
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
        handle.dispose();
      },
    );

    // Plan 3I, Task 3I-6: the chevron of the site checks' box.
    testWidgets(
      'a button that opens a part of the page says whether that is open; any other says neither',
      (tester) async {
        final handle = tester.ensureSemantics();
        for (final preset in [
          FormFactorPreset.phonePortrait,
          FormFactorPreset.desktop,
          FormFactorPreset.tv,
        ]) {
          for (final expanded in [null, false, true]) {
            await pumpKit(
              tester,
              Center(
                child: NfIconButton(
                  icon: NfIcons.chevronDown,
                  tooltip: 'Show the sites',
                  onPressed: () {},
                  expanded: expanded,
                ),
              ),
              preset: preset,
            );
            expect(
              tester.getSemantics(find.byType(NfIconButton)),
              isSemantics(
                isButton: true,
                label: 'Show the sites',
                hasTapAction: true,
                hasExpandedState: expanded != null,
                isExpanded: expanded ?? false,
                hasToggledState: false,
              ),
              reason: '${preset.name}, $expanded',
            );
          }
        }
        handle.dispose();
      },
    );

    testWidgets(
      'one that is off keeps the focus, looks disabled and does nothing; on a TV its white disc has a dimmed glyph',
      (tester) async {
        for (final preset in [FormFactorPreset.desktop, FormFactorPreset.tv]) {
          final node = FocusNode();
          addTearDown(node.dispose);
          var pressed = 0;
          Future<void> pump({required bool off}) => pumpKit(
            tester,
            Center(
              child: NfIconButton(
                icon: NfIcons.add,
                tooltip: 'Increase',
                style: NfIconButtonStyle.tonal,
                focusNode: node,
                autofocus: true,
                off: off,
                onPressed: () => pressed++,
              ),
            ),
            preset: preset,
          );
          await pump(off: false);
          await tester.pumpAndSettle();
          expect(node.hasPrimaryFocus, isTrue, reason: '$preset');
          await pump(off: true);
          await tester.pumpAndSettle();
          expect(node.hasPrimaryFocus, isTrue, reason: '$preset');
          await tester.sendKeyEvent(LogicalKeyboardKey.enter);
          await tester.tap(find.byType(NfIconButton));
          expect(pressed, 0, reason: '$preset');
          expect(
            tester.getSemantics(find.byType(NfIconButton)),
            isSemantics(
              label: 'Increase',
              hasEnabledState: true,
              isEnabled: false,
              hasTapAction: false,
            ),
            reason: '$preset',
          );
          final alpha = glyph(tester, find.byType(NfIconButton))!.a;
          expect(alpha, closeTo(0.38, 0.01), reason: '$preset');
        }
      },
    );

    testWidgets('nothing animates at rest', (tester) async {
      await pumpKit(
        tester,
        Center(
          child: NfIconButton(
            icon: NfIcons.close,
            tooltip: 'Close',
            onPressed: () {},
            dot: true,
            style: NfIconButtonStyle.floating,
          ),
        ),
        preset: FormFactorPreset.desktop,
      );
      await tester.pumpAndSettle();
      // A frame that a timer asks for in this time stays scheduled; a read
      // straight after pumpAndSettle could see none (1C Ruling 158).
      await tester.binding.delayed(const Duration(seconds: 2));
      expect(tester.binding.hasScheduledFrame, isFalse);
      // Under Reduce Motion a TV focus is instant.
      await pumpKit(
        tester,
        Center(
          child: NfIconButton(
            icon: NfIcons.close,
            tooltip: 'Close',
            onPressed: () {},
            autofocus: true,
          ),
        ),
        preset: FormFactorPreset.tv,
        reduceMotion: true,
      );
      await tester.pump();
      final scale = tester.widget<AnimatedScale>(
        find.descendant(
          of: find.byType(NfIconButton),
          matching: find.byKey(const ValueKey('nf.scale')),
        ),
      );
      expect([scale.scale, scale.duration], [1.1, Duration.zero]);
    });
  });

  // Plan 3S, Task 3S-2 (decision 10): how many filters are set, on a phone's
  // Filters button.
  testWidgets(
    'busy: a spinner stands in the glyph\'s place, focus stays and a press does nothing, but options are still asked for; held still it draws no frame',
    (tester) async {
      final calls = <String>[];
      Widget button({bool busy = false, bool spins = true}) => Center(
        child: NfIconButton(
          icon: NfIcons.refresh,
          tooltip: 'Refresh',
          onPressed: () => calls.add('refresh'),
          busy: busy,
          spins: spins,
          onOptions: (_) => calls.add('options'),
          autofocus: true,
          stopId: 'refresh',
        ),
      );
      final now = ValueNotifier<Widget>(button());
      addTearDown(now.dispose);
      await pumpKit(
        tester,
        ValueListenableBuilder(
          valueListenable: now,
          builder: (_, now, _) => now,
        ),
        preset: FormFactorPreset.tv,
      );
      final size = tester.getSize(find.byType(NfIconButton));
      await press(tester, 'O');
      expect(calls, ['refresh']);
      now.value = button(busy: true);
      await tester.pump();
      expect(find.byType(Icon), findsNothing);
      expect(
        tester.widget<NfSpinner>(find.byType(NfSpinner)).onWhite,
        isTrue,
        reason: 'on the white of a TV focus',
      );
      expect(tester.getSize(find.byType(NfIconButton)), size);
      expect(find.bySemanticsLabel('Refresh'), findsOneWidget);
      await press(tester, 'OM');
      expect(calls, ['refresh', 'options']);
      expectFocus('refresh');
      now.value = button(busy: true, spins: false);
      await tester.pumpAndSettle();
      expect(find.byType(NfSpinner), findsOneWidget);
      expect(tester.binding.hasScheduledFrame, isFalse);
    },
  );

  group('a count', () {
    final button = find.byType(NfIconButton);
    final badge = find.byType(NfCountBadge);
    final disc = find.byKey(const ValueKey('nf.surface')).first;

    Future<void> pump(
      WidgetTester tester, {
      required int? count,
      String? name,
      VoidCallback? onPressed,
      NfIconButtonStyle style = NfIconButtonStyle.floating,
      NfButtonSize size = NfButtonSize.m,
      bool enabled = true,
      bool autofocus = false,
      FormFactorPreset preset = FormFactorPreset.phonePortrait,
      TextDirection direction = TextDirection.ltr,
      double textScale = 1,
    }) => pumpKit(
      tester,
      Center(
        child: NfIconButton(
          icon: NfIcons.filter,
          tooltip: 'Filters',
          name: name,
          count: count,
          onPressed: enabled ? onPressed ?? () {} : null,
          style: style,
          size: size,
          autofocus: autofocus,
          stopId: 'filters',
        ),
      ),
      preset: preset,
      direction: direction,
      textScale: textScale,
    );

    testWidgets(
      "lies with its middle on the disc's edge, halfway between the top and the end, whatever it says and however large the text, and takes no room",
      (tester) async {
        for (final (preset, size, across) in [
          (FormFactorPreset.phonePortrait, NfButtonSize.s, 32.0),
          (FormFactorPreset.phonePortrait, NfButtonSize.m, 40.0),
          (FormFactorPreset.phonePortrait, NfButtonSize.l, 48.0),
          (FormFactorPreset.desktop, NfButtonSize.l, 52.0),
          (FormFactorPreset.tv, NfButtonSize.s, 24.0),
          (FormFactorPreset.tv, NfButtonSize.m, 30.0),
        ]) {
          await pump(tester, count: null, preset: preset, size: size);
          expect(badge, findsNothing);
          final alone = tester.getSize(button);
          for (final direction in TextDirection.values) {
            for (final textScale in [1.0, 2.0]) {
              for (final count in [0, 3, 120]) {
                final why =
                    '${preset.name} ${size.name} ${direction.name} '
                    '×$textScale: $count';
                await pump(
                  tester,
                  count: count,
                  preset: preset,
                  size: size,
                  direction: direction,
                  textScale: textScale,
                );
                expect(tester.takeException(), isNull, reason: why);
                expect(tester.getSize(button), alone, reason: why);
                expect(tester.getSize(disc), Size.square(across), reason: why);
                expect(find.text(count == 120 ? '99+' : '$count'), findsOne);
                final from = tester.getCenter(badge) - tester.getCenter(disc);
                final reach = across / 2 * math.sqrt1_2;
                expect(
                  [from.dx, from.dy],
                  [
                    moreOrLessEquals(
                      direction == TextDirection.ltr ? reach : -reach,
                      epsilon: .001,
                    ),
                    moreOrLessEquals(-reach, epsilon: .001),
                  ],
                  reason: why,
                );
              }
            }
          }
        }
      },
    );

    testWidgets('grows with the text up to 130 %, and no further', (
      tester,
    ) async {
      for (final preset in [
        FormFactorPreset.phonePortrait,
        FormFactorPreset.desktop,
      ]) {
        for (final count in [3, 12]) {
          final why = '${preset.name}: $count';
          // A badge that is on no button grows with the text, as text does.
          Future<Size> alone(double textScale) async {
            await pumpKit(
              tester,
              Center(child: NfCountBadge(count: count)),
              preset: preset,
              textScale: textScale,
            );
            return tester.getSize(badge);
          }

          final [normal, large, larger] = [
            for (final textScale in [1.0, 1.3, 2.0]) await alone(textScale),
          ];
          expect([large > normal, larger > large], [isTrue, isTrue]);
          for (final (textScale, size) in [
            (1.0, normal),
            (1.3, large),
            (2.0, large),
          ]) {
            await pump(
              tester,
              count: count,
              preset: preset,
              textScale: textScale,
            );
            expect(tester.getSize(badge), size, reason: '$why ×$textScale');
          }
        }
      }
    });

    testWidgets(
      'is at the end of its disc when the reading direction changes on screen',
      (tester) async {
        final direction = ValueNotifier(TextDirection.ltr);
        addTearDown(direction.dispose);
        await pumpKit(
          tester,
          Center(
            child: ValueListenableBuilder<TextDirection>(
              valueListenable: direction,
              builder: (_, value, _) => Directionality(
                textDirection: value,
                child: NfIconButton(
                  icon: NfIcons.filter,
                  tooltip: 'Filters',
                  count: 3,
                  onPressed: () {},
                ),
              ),
            ),
          ),
        );
        double fromMiddle() =>
            tester.getCenter(badge).dx - tester.getCenter(disc).dx;
        final reach = fromMiddle();
        expect(reach, greaterThan(0));
        direction.value = TextDirection.rtl;
        await tester.pump();
        expect(fromMiddle(), moreOrLessEquals(-reach, epsilon: .001));
      },
    );

    testWidgets(
      "is an NfCountBadge in the accent, and black on the white of a TV's focus",
      (tester) async {
        for (final style in NfIconButtonStyle.values) {
          await pump(tester, count: 3, style: style);
          expect(tester.widget<NfCountBadge>(badge).onWhite, isFalse);
          await pump(
            tester,
            count: 3,
            style: style,
            preset: FormFactorPreset.tv,
            autofocus: true,
          );
          await tester.pumpAndSettle();
          expectFocus('filters');
          expect(tester.widget<NfCountBadge>(badge).count, 3);
          expect(
            [surfaceColor(tester, button), surfaceColor(tester, badge)],
            [const Color(0xFFF5F5F5), const Color(0xFF000000)],
            reason: style.name,
          );
        }
      },
    );

    testWidgets(
      "is cut out of its disc as a dot is, 2 dp all round in the disc's colour, so it never runs into the glyph; a disc that shows the page through it has no colour for that",
      (tester) async {
        for (final (preset, style, enabled, focused, colour) in [
          (
            FormFactorPreset.phonePortrait,
            NfIconButtonStyle.floating,
            true,
            false,
            const Color(0xFF141414),
          ),
          (
            FormFactorPreset.phonePortrait,
            NfIconButtonStyle.tonal,
            true,
            false,
            const Color(0xFF232323),
          ),
          (
            FormFactorPreset.phonePortrait,
            NfIconButtonStyle.ghost,
            true,
            false,
            null,
          ),
          (
            FormFactorPreset.phonePortrait,
            NfIconButtonStyle.floating,
            false,
            false,
            null,
          ),
          (
            FormFactorPreset.tv,
            NfIconButtonStyle.floating,
            true,
            true,
            const Color(0xFFF5F5F5),
          ),
        ]) {
          final why = '${preset.name} ${style.name} $enabled';
          await pump(
            tester,
            count: 3,
            preset: preset,
            style: style,
            enabled: enabled,
            autofocus: focused,
          );
          await tester.pumpAndSettle();
          final ring = find
              .ancestor(of: badge, matching: find.byType(DecoratedBox))
              .first;
          expect(
            tester.getSize(ring),
            tester.getSize(badge) + const Offset(4, 4),
            reason: why,
          );
          expect(
            tester.getCenter(ring),
            offsetMoreOrLessEquals(tester.getCenter(badge), epsilon: .001),
            reason: why,
          );
          final decoration =
              tester.widget<DecoratedBox>(ring).decoration as BoxDecoration;
          expect(decoration.color, colour, reason: why);
          // Round the badge's own corners, 8 dp and 6 on a TV.
          expect(
            decoration.borderRadius,
            BorderRadius.circular(preset.isTv ? 8 : 10),
            reason: why,
          );
        }
      },
    );

    testWidgets(
      "is read out after the button's name, or in the words the button is given, once",
      (tester) async {
        final handle = tester.ensureSemantics();
        List<String> heard() => [
          for (final node in tester.semantics.simulatedAccessibilityTraversal())
            node.label,
        ];
        for (final preset in [
          FormFactorPreset.phonePortrait,
          FormFactorPreset.desktop,
          FormFactorPreset.tv,
        ]) {
          for (final (count, words, said) in [
            (3, null, 'Filters\n3'),
            (3, 'Filters, 3 active', 'Filters, 3 active'),
            (null, null, 'Filters'),
            (null, 'All filters', 'All filters'),
          ]) {
            await pump(tester, count: count, name: words, preset: preset);
            expect(
              tester.getSemantics(button),
              isSemantics(isButton: true, label: said, tooltip: ''),
              reason: preset.name,
            );
            expect(heard(), [said], reason: preset.name);
            // The tooltip is the name, and never the count.
            expect(
              find.byMaterialTooltip('Filters'),
              preset.isTv ? findsNothing : findsOneWidget,
              reason: preset.name,
            );
          }
        }
        handle.dispose();
      },
    );

    testWidgets('a tap on it presses the button', (tester) async {
      var presses = 0;
      await pump(tester, count: 3, onPressed: () => presses++);
      await tester.tapAt(tester.getCenter(badge));
      expect(presses, 1);
    });

    test('it is never negative, and never beside a dot', () {
      NfIconButton filters({required int count, bool dot = false}) =>
          NfIconButton(
            icon: NfIcons.filter,
            tooltip: 'Filters',
            onPressed: null,
            count: count,
            dot: dot,
          );
      expect(() => filters(count: 0), returnsNormally);
      expect(() => filters(count: -1), throwsAssertionError);
      expect(() => filters(count: 3, dot: true), throwsAssertionError);
    });

    kitGolden('nf_icon_button_count', () => const _CountSpecimen()); // counts of 3, 12 and 120 on each kind of disc, one disabled; on a TV the first has focus

    testWidgets(
      'its golden specimen is drawn on every preset, in both directions, inside the window, and rests',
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
              const _CountSpecimen(),
              preset: preset,
              direction: direction,
            );
            expect(tester.takeException(), isNull, reason: why);
            expect(badge, findsNWidgets(6), reason: why);
            final frame = tester.getRect(shot);
            // The badges hang over their discs, and not out of the picture.
            for (final i in Iterable<int>.generate(6)) {
              expect(
                frame.intersect(tester.getRect(badge.at(i))),
                tester.getRect(badge.at(i)),
                reason: why,
              );
            }
            final window =
                tester.view.physicalSize / tester.view.devicePixelRatio;
            expect((Offset.zero & window).intersect(frame), frame, reason: why);
            await tester.binding.delayed(const Duration(seconds: 2));
            expect(tester.binding.hasScheduledFrame, isFalse, reason: why);
          }
        }
      },
    );
  });
}

/// The count golden's specimen (Task 3S-2): Filters with counts of one digit,
/// of two and past 99, on each kind of disc and at each size, one disabled. On
/// a TV the first has focus, white with its count on it.
class _CountSpecimen extends StatelessWidget {
  const _CountSpecimen();

  @override
  Widget build(BuildContext context) {
    NfIconButton filters(
      int count,
      NfIconButtonStyle style, {
      NfButtonSize size = NfButtonSize.m,
      bool first = false,
      bool enabled = true,
    }) => NfIconButton(
      icon: NfIcons.filter,
      tooltip: 'Filters',
      onPressed: enabled ? () {} : null,
      count: count,
      style: style,
      size: size,
      autofocus: first,
    );
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        spacing: 16,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 16,
            children: [
              filters(3, NfIconButtonStyle.floating, first: true),
              filters(12, NfIconButtonStyle.floating),
              filters(120, NfIconButtonStyle.floating),
            ],
          ),
          Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 16,
            children: [
              filters(3, NfIconButtonStyle.ghost, size: NfButtonSize.s),
              filters(3, NfIconButtonStyle.tonal, size: NfButtonSize.l),
              filters(3, NfIconButtonStyle.floating, enabled: false),
            ],
          ),
        ],
      ),
    );
  }
}

/// The frame of the tests that read pixels: a black box with the control in
/// its middle.
final GlobalKey _frame = GlobalKey();

Widget _framed(Widget control, {double width = 200, double height = 100}) =>
    Center(
      child: RepaintBoundary(
        key: _frame,
        child: ColoredBox(
          color: const Color(0xFF000000),
          child: SizedBox(
            width: width,
            height: height,
            child: Center(child: control),
          ),
        ),
      ),
    );

/// [expectColor] for a pixel, with a [reason] that says which pixel it is.
void _expectPixel(Color actual, int argb, String reason) {
  final got = actual.toARGB32();
  for (final shift in const [24, 16, 8, 0]) {
    expect(
      (got >> shift) & 0xFF,
      closeTo((argb >> shift) & 0xFF, 1),
      reason:
          '$reason: 0x${got.toRadixString(16)}, expected '
          '0x${argb.toRadixString(16)}',
    );
  }
}

/// The colour of the pixel of the frame that [at], a point of the screen, is
/// in, as it is drawn now.
Future<Color> _pixel(WidgetTester tester, Offset at) async {
  final boundary =
      _frame.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  final local = at - tester.getTopLeft(find.byKey(_frame));
  late Color colour;
  await tester.runAsync(() async {
    final image = await boundary.toImage();
    final data = (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
    final index = (local.dy.floor() * image.width + local.dx.floor()) * 4;
    colour = Color.fromARGB(
      data.getUint8(index + 3),
      data.getUint8(index),
      data.getUint8(index + 1),
      data.getUint8(index + 2),
    );
    image.dispose();
  });
  return colour;
}
