import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart'
    show RenderParagraph, RenderRepaintBoundary;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/src/input/input_modality.dart'
    show InputModalityScope;
import 'package:nightfall/src/kit/controls/nf_button.dart';
import 'package:nightfall/src/kit/controls/nf_count_badge.dart';
import 'package:nightfall/src/kit/controls/nf_icon_button.dart';
import 'package:nightfall/src/kit/feedback/nf_spinner.dart';
import 'package:nightfall/src/kit/icons/nf_icons.dart';
import 'package:nightfall/src/kit/interaction/nf_interactive.dart';
import 'package:nightfall/src/tokens/nf_colors.dart';
import 'package:nightfall/src/tokens/nf_type.dart' show scaledLineHeight;
import 'package:sky_test/sky_test.dart';

import '../../support/kit_harness.dart';
import '../../support/probes.dart';

Finder b(String t) => find.widgetWithText(NfButton, t);
void main() {
  testWidgets(
    'heights per device; fills per style; Kit-Controls-1 padding; a 48 touch target on phone and tablet',
    (tester) async {
      for (final (preset, sizes) in [
        (FormFactorPreset.phonePortrait, [48.0, 40.0, 32.0]),
        (FormFactorPreset.desktop, [52.0, 40.0, 32.0]),
        (FormFactorPreset.tv, [36.0, 30.0, 24.0]),
      ]) {
        await pumpKit(
          tester,
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              NfButton(
                label: 'Play',
                onPressed: () {},
                style: NfButtonStyle.filled,
                size: NfButtonSize.l,
              ),
              NfButton(label: 'Trailer', onPressed: () {}, icon: NfIcons.film),
              NfButton(label: 'Retry', onPressed: () {}, size: NfButtonSize.s),
            ],
          ),
          preset: preset,
        );
        expect(
          [
            for (final t in ['Play', 'Trailer', 'Retry'])
              tester
                  .getSize(
                    find.descendant(
                      of: b(t),
                      matching: find.byKey(const ValueKey('nf.surface')),
                    ),
                  )
                  .height,
          ],
          sizes,
          reason: preset.name,
        ); // the visual height
        if (preset == FormFactorPreset.phonePortrait) {
          expect(
            [
              tester.getSize(b('Trailer')).height,
              tester.getSize(b('Retry')).height,
            ],
            [48, 48],
          ); // 1C Ruling 66
        }
      }
      await pumpKit(
        tester,
        Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            NfButton(
              label: 'Play',
              onPressed: () {},
              style: NfButtonStyle.filled,
            ),
            NfButton(label: 'Trailer', onPressed: () {}, icon: NfIcons.film),
            NfButton(
              label: 'Cancel',
              onPressed: () {},
              style: NfButtonStyle.text,
            ),
            NfButton(
              label: 'Delete',
              onPressed: () {},
              style: NfButtonStyle.text,
              danger: true,
            ),
            NfButton(label: 'Clear all', onPressed: () {}, danger: true),
          ],
        ),
      );
      expect(
        [
          surfaceColor(tester, b('Play')),
          surfaceColor(tester, b('Trailer')),
          surfaceColor(tester, b('Cancel')),
        ],
        [const Color(0xFFF5F5F5), const Color(0xFF232323), null],
      );
      expect(surfaceColor(tester, b('Clear all'))!.a, closeTo(.14, .005));
      expect(
        [
          for (final t in ['Play', 'Trailer', 'Delete'])
            tester.widget<Text>(find.text(t)).style!.color,
        ],
        const [Color(0xFF000000), Color(0xFFF5F5F5), Color(0xFFFF8A8A)],
      );
      expect(
        tester
            .widget<Padding>(
              find.descendant(
                of: b('Trailer'),
                matching: find.byKey(const ValueKey('nf.padding')),
              ),
            )
            .padding,
        const EdgeInsetsDirectional.only(start: 14, end: 18),
      ); // M with an icon: 18, 4 less on the icon side (1C Ruling 65)
    },
  );
  testWidgets(
    'TV: everything rests tonal; focus is white ×1.1 with no ring; danger #B3261E; OK held #DDDDDD ×1.0; growth clears 12 dp',
    (tester) async {
      await pumpKit(
        tester,
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            NfButton(
              label: 'Play',
              onPressed: () {},
              style: NfButtonStyle.filled,
              autofocus: true,
            ),
            const SizedBox(width: 12),
            NfButton(
              label: 'Info',
              onPressed: () {},
              style: NfButtonStyle.filled,
            ),
            const SizedBox(width: 12),
            NfButton(
              label: 'Delete',
              onPressed: () {},
              style: NfButtonStyle.text,
              danger: true,
            ),
          ],
        ),
        preset: FormFactorPreset.tv,
      );
      await tester.pumpAndSettle();
      expect(
        [
          surfaceColor(tester, b('Play')),
          visualScale(tester, b('Play')),
          ringVisible(tester, b('Play')),
          surfaceColor(tester, b('Info')),
        ],
        [const Color(0xFFF5F5F5), 1.1, false, const Color(0xFF232323)],
      );
      expect(surfaceColor(tester, b('Delete'))!.a, closeTo(.14, .005));
      await press(tester, 'R R');
      await tester.pumpAndSettle();
      expect(
        [
          tester.widget<Text>(find.text('Delete')).style!.color,
          visualScale(tester, b('Play')),
        ],
        [const Color(0xFFB3261E), 1.0],
      );
      final grown = tester
          .getRect(b('Delete'))
          .inflate(tester.getSize(b('Delete')).width * .05);
      expect(grown.left, greaterThan(tester.getRect(b('Info')).right)); // IX-13
      await tester.sendKeyDownEvent(LogicalKeyboardKey.select);
      await tester.pump(const Duration(milliseconds: 100));
      expect(
        [surfaceColor(tester, b('Delete')), visualScale(tester, b('Delete'))],
        [const Color(0xFFDDDDDD), 1.0],
      );
      await tester.sendKeyUpEvent(LogicalKeyboardKey.select);
    },
  );
  testWidgets(
    'one sign of a TV for the whole button, the input\'s: its padding and its gap follow the look it draws (1C Ruling 158)',
    (tester) async {
      // A phone's tokens under an input that says TV: the look is the TV's,
      // tonal at rest, and so are the padding (14, and 3 less on the side of
      // the icon) and the gap after the icon (6).
      await pumpKit(
        tester,
        InputModalityScope(
          television: true,
          child: Center(
            child: NfButton(
              label: 'Trailer',
              icon: NfIcons.film,
              style: NfButtonStyle.filled,
              onPressed: () {},
            ),
          ),
        ),
      );
      expect(surfaceColor(tester, b('Trailer')), const Color(0xFF232323));
      expect(
        tester
            .widget<Padding>(
              find.descendant(
                of: b('Trailer'),
                matching: find.byKey(const ValueKey('nf.padding')),
              ),
            )
            .padding,
        const EdgeInsetsDirectional.only(start: 11, end: 14),
      );
      expect(
        tester.getTopLeft(find.text('Trailer')).dx -
            tester.getTopRight(find.byIcon(NfIcons.film)).dx,
        6,
      );
    },
  );
  testWidgets(
    'a semanticLabel names the button in place of its label, which says nothing then, busy too (1C Ruling 152)',
    (tester) async {
      final handle = tester.ensureSemantics();
      for (final busy in [false, true]) {
        await pumpKit(
          tester,
          Center(
            child: NfButton(
              label: 'Resume',
              icon: NfIcons.play,
              semanticLabel: 'Resume Glass Harbor, season 1, episode 3',
              busy: busy,
              onPressed: () {},
            ),
          ),
          preset: FormFactorPreset.desktop,
        );
        expect(
          tester.getSemantics(find.byType(NfButton)),
          isSemantics(
            isButton: true,
            label: 'Resume Glass Harbor, season 1, episode 3',
          ),
          reason: 'busy: $busy',
        );
        expect(
          [
            for (final node
                in tester.semantics.simulatedAccessibilityTraversal())
              node.label,
          ],
          ['Resume Glass Harbor, season 1, episode 3'],
          reason: 'busy: $busy',
        );
      }
      // Without one, the label is the name.
      await pumpKit(
        tester,
        Center(
          child: NfButton(label: 'Resume', onPressed: () {}),
        ),
        preset: FormFactorPreset.desktop,
      );
      expect(
        tester.getSemantics(find.byType(NfButton)),
        isSemantics(isButton: true, label: 'Resume'),
      );
      handle.dispose();
    },
  );
  testWidgets(
    'icon buttons: circles with a 48 touch target; the tooltip is the label; ghost is tonal on TV (IX-22)',
    (tester) async {
      final handle = tester.ensureSemantics();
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
      );
      expect(
        [
          tester.getSize(find.byType(NfIconButton)),
          tester.getSize(find.byKey(const ValueKey('nf.surface'))),
        ],
        const [Size(48, 48), Size(32, 32)],
      );
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      await pumpKit(
        tester,
        Center(
          child: NfIconButton(
            icon: NfIcons.close,
            tooltip: 'Close',
            onPressed: () {},
          ),
        ),
        preset: FormFactorPreset.tv,
      );
      expect(tester.getSize(find.byType(NfIconButton)), const Size(30, 30));
      handle.dispose();
    },
  );
  testWidgets(
    'busy keeps the width with an XS spinner; disabled is 12 % / 38 % and skipped',
    (tester) async {
      await pumpKit(
        tester,
        Center(
          child: NfButton(label: 'Install', onPressed: () {}),
        ),
      );
      final w = tester.getSize(b('Install')).width;
      await pumpKit(
        tester,
        Center(
          child: NfButton(label: 'Install', onPressed: () {}, busy: true),
        ),
      );
      expect(
        [
          tester.getSize(b('Install')).width,
          tester.widget<NfSpinner>(find.byType(NfSpinner)).size,
        ],
        [w, NfSpinnerSize.xs],
      );
      await pumpKit(tester, const NfButton(label: 'Install', onPressed: null));
      expect(
        [
          surfaceColor(tester, b('Install'))!.a,
          tester.widget<Text>(find.text('Install')).style!.color!.a,
        ],
        [closeTo(.12, .01), closeTo(.38, .01)],
      );
    },
  );
  testWidgets('RTL puts the leading icon on the right; no overflow at 200 %', (
    tester,
  ) async {
    await pumpKit(
      tester,
      NfButton(label: 'Trailer', onPressed: () {}, icon: NfIcons.film),
      direction: TextDirection.rtl,
    );
    expect(
      tester.getCenter(find.byIcon(NfIcons.film)).dx,
      greaterThan(tester.getCenter(find.text('Trailer')).dx),
    );
    await pumpKit(
      tester,
      NfButton(
        label: 'Go to Extensions',
        onPressed: () {},
        size: NfButtonSize.l,
      ),
      textScale: 2.0,
    );
    expect(tester.takeException(), isNull);
  });
  kitGolden('nf_button', () => const _ButtonSpecimen()); // 3 styles × danger × L/M/S × rest/disabled/busy; icon buttons 4 styles, selected, dot

  // Plan 3F, Task 3F-9 (Ruling 3F-15; SRCH-20): a count. Off a TV it is an
  // NfCountBadge NfSizes.chipGap after the label; on a TV the label reads on,
  // " · " and the count, in the label's style. The kit composes no words: the
  // app names the button through its semanticLabel.

  testWidgets(
    'a count draws a badge NfSizes.chipGap after the label off a TV',
    (tester) async {
      for (final preset in [
        FormFactorPreset.phonePortrait,
        FormFactorPreset.desktop,
      ]) {
        final why = preset.name;
        await pumpKit(
          tester,
          Center(
            child: NfButton(
              label: 'Filters',
              onPressed: () {},
              icon: NfIcons.filter,
              count: 3,
            ),
          ),
          preset: preset,
        );
        final badge = find.descendant(
          of: b('Filters'),
          matching: find.byType(NfCountBadge),
        );
        expect(badge, findsOneWidget, reason: why);
        expect(
          find.descendant(of: badge, matching: find.text('3')),
          findsOneWidget,
          reason: why,
        );
        final label = tester.getRect(find.text('Filters'));
        final drawn = tester.getRect(badge);
        final face = tester.getRect(
          find.descendant(
            of: b('Filters'),
            matching: find.byKey(const ValueKey<String>('nf.padding')),
          ),
        );
        // NfSizes.chipGap, 8 dp off a TV, after the label, and the M
        // button's end padding, 18 dp, after the badge.
        expect(
          [drawn.left - label.right, face.right - drawn.right],
          [8, 18],
          reason: why,
        );
        // On the label's line.
        expect(drawn.center.dy, closeTo(label.center.dy, .5), reason: why);
      }
    },
  );
  testWidgets(
    "on a TV the label reads 'Filters · 3', the count in the label's style",
    (tester) async {
      await pumpKit(
        tester,
        Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            spacing: 24,
            children: [
              NfButton(
                label: 'Filters',
                onPressed: () {},
                icon: NfIcons.filter,
                count: 3,
                autofocus: true,
              ),
              NfButton(
                label: 'Filters',
                onPressed: () {},
                icon: NfIcons.filter,
                count: 3,
              ),
              NfButton(
                label: 'Filters',
                onPressed: () {},
                icon: NfIcons.filter,
              ),
            ],
          ),
        ),
        preset: FormFactorPreset.tv,
      );
      await tester.pump(const Duration(milliseconds: 300));
      final counted = find.text('Filters · 3');
      expect(counted, findsNWidgets(2));
      expect(find.byType(NfCountBadge), findsNothing);
      final plain = tester.widget<Text>(find.text('Filters')).style!;
      final [focused, resting] = [
        for (final text in tester.widgetList<Text>(counted)) text.style!,
      ];
      // At rest, the plain label's own style. Focused, its type in the white
      // face's content, as the icon beside it is.
      expect(resting, plain);
      final icon = tester.widget<Icon>(
        find.descendant(
          of: find.byType(NfButton).first,
          matching: find.byType(Icon),
        ),
      );
      expect(
        [
          focused.fontSize,
          focused.fontWeight,
          focused.fontFamily,
          focused.color,
        ],
        [plain.fontSize, plain.fontWeight, plain.fontFamily, icon.color],
      );
      expect(focused.color, isNot(plain.color));
    },
  );
  testWidgets('a null count draws none', (tester) async {
    // [reach]: the M button's end padding, 18 dp, and tvPx(28) on a TV.
    for (final (preset, reach) in [
      (FormFactorPreset.phonePortrait, 18.0),
      (FormFactorPreset.desktop, 18.0),
      (FormFactorPreset.tv, 14.0),
    ]) {
      final why = preset.name;
      await pumpKit(
        tester,
        Center(
          child: NfButton(
            label: 'Filters',
            onPressed: () {},
            icon: NfIcons.filter,
          ),
        ),
        preset: preset,
      );
      expect(find.byType(NfCountBadge), findsNothing, reason: why);
      expect(find.text('Filters'), findsOneWidget, reason: why);
      expect(find.textContaining('·'), findsNothing, reason: why);
      // Nothing after the label: the end padding follows it.
      final face = tester.getRect(
        find.byKey(const ValueKey<String>('nf.padding')),
      );
      expect(
        face.right - tester.getRect(find.text('Filters')).right,
        reach,
        reason: why,
      );
    }
  });
  testWidgets(
    "a count of 0 is drawn: a 0 badge off a TV, and 'Filters · 0' on one",
    (tester) async {
      // The kit draws the count it is given: a screen that shows none at 0
      // passes null.
      for (final preset in [
        FormFactorPreset.phonePortrait,
        FormFactorPreset.desktop,
        FormFactorPreset.tv,
      ]) {
        final why = preset.name;
        await pumpKit(
          tester,
          Center(
            child: NfButton(
              label: 'Filters',
              onPressed: () {},
              icon: NfIcons.filter,
              count: 0,
            ),
          ),
          preset: preset,
        );
        if (preset.isTv) {
          expect(find.byType(NfCountBadge), findsNothing, reason: why);
          expect(find.text('Filters · 0'), findsOneWidget, reason: why);
        } else {
          final badge = find.descendant(
            of: b('Filters'),
            matching: find.byType(NfCountBadge),
          );
          expect(badge, findsOneWidget, reason: why);
          expect(
            find.descendant(of: badge, matching: find.text('0')),
            findsOneWidget,
            reason: why,
          );
          expect(find.text('Filters'), findsOneWidget, reason: why);
        }
      }
    },
  );
  testWidgets(
    'a button with a count is one button to a screen reader, named by its semanticLabel',
    (tester) async {
      final handle = tester.ensureSemantics();
      List<String> heard() => [
        for (final node in tester.semantics.simulatedAccessibilityTraversal())
          node.label,
      ];
      for (final preset in [
        FormFactorPreset.phonePortrait,
        FormFactorPreset.tv,
      ]) {
        final why = preset.name;
        await pumpKit(
          tester,
          Center(
            child: NfButton(
              label: 'Filters',
              onPressed: () {},
              icon: NfIcons.filter,
              count: 3,
              semanticLabel: 'Filters, 3 active',
            ),
          ),
          preset: preset,
        );
        expect(
          tester.getSemantics(find.byType(NfButton)),
          isSemantics(isButton: true, label: 'Filters, 3 active'),
          reason: why,
        );
        expect(heard(), ['Filters, 3 active'], reason: why);
      }
      // Without one, the label and the count name it, the count heard after
      // the label, as a tab's is; on a TV, the one line that shows both.
      for (final (preset, name) in [
        (FormFactorPreset.phonePortrait, 'Filters\n3'),
        (FormFactorPreset.tv, 'Filters · 3'),
      ]) {
        await pumpKit(
          tester,
          Center(
            child: NfButton(label: 'Filters', onPressed: () {}, count: 3),
          ),
          preset: preset,
        );
        expect(heard(), [name], reason: preset.name);
      }
      handle.dispose();
    },
  );
  testWidgets('right to left, the badge follows the label in reading order', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await pumpKit(
      tester,
      Center(
        child: NfButton(
          label: 'Filters',
          onPressed: () {},
          icon: NfIcons.filter,
          count: 3,
        ),
      ),
      direction: TextDirection.rtl,
    );
    final icon = tester.getRect(find.byIcon(NfIcons.filter));
    final label = tester.getRect(find.text('Filters'));
    final badge = tester.getRect(find.byType(NfCountBadge));
    final face = tester.getRect(
      find.byKey(const ValueKey<String>('nf.padding')),
    );
    // From the right: the icon, the label, then the badge, chipGap after it,
    // and the end padding after that.
    expect(icon.left, greaterThan(label.right));
    expect([label.left - badge.right, badge.left - face.left], [8, 18]);
    // Heard in the same order.
    expect(
      tester.getSemantics(find.byType(NfButton)),
      isSemantics(isButton: true, label: 'Filters\n3'),
    );
    handle.dispose();
  });
  kitGolden(
    'nf_button_count',
    () => const _CountSpecimen(),
    presets: const [FormFactorPreset.phonePortrait, FormFactorPreset.tv],
  ); // a count focused and at rest: tonal Filters with its icon, filled, and a text S at 99+; on a TV, " · " and the count

  // Beyond Task 3F-9's brief: the badge on white, a narrow button, and the
  // count's specimen, which the golden draws on Linux alone.

  testWidgets(
    "a filled button's badge is drawn for white, as on a TV's focused face; a tonal and a text button's in the accent",
    (tester) async {
      await pumpKit(
        tester,
        Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final style in NfButtonStyle.values)
                NfButton(
                  label: style.name,
                  onPressed: () {},
                  style: style,
                  count: 3,
                ),
            ],
          ),
        ),
      );
      expect(
        [
          for (final style in NfButtonStyle.values)
            tester
                .widget<NfCountBadge>(
                  find.descendant(
                    of: b(style.name),
                    matching: find.byType(NfCountBadge),
                  ),
                )
                .onWhite,
        ],
        [true, false, false],
      );
    },
  );
  testWidgets('a narrow button cuts its label and keeps its badge whole', (
    tester,
  ) async {
    await pumpKit(
      tester,
      Center(
        child: SizedBox(
          width: 110,
          child: NfButton(
            label: 'Filters by genre',
            onPressed: () {},
            icon: NfIcons.filter,
            count: 12,
          ),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
    expect(
      tester
          .renderObject<RenderParagraph>(find.text('Filters by genre'))
          .didExceedMaxLines,
      isTrue,
    );
    final digits = tester.renderObject<RenderParagraph>(find.text('12'));
    expect(digits.didExceedMaxLines, isFalse);
    final face = tester.getRect(
      find.byKey(const ValueKey<String>('nf.padding')),
    );
    final badge = tester.getRect(find.byType(NfCountBadge));
    expect(face.right - badge.right, 18);
    expect(badge.width, greaterThanOrEqualTo(18));
  });
  testWidgets(
    'the count specimen is drawn on a phone and a TV, both ways, inside the page with no overflow, its first button focused',
    (tester) async {
      for (final preset in [
        FormFactorPreset.phonePortrait,
        FormFactorPreset.tv,
      ]) {
        for (final direction in TextDirection.values) {
          final reason = '${preset.name} ${direction.name}';
          await pumpSpecimen(
            tester,
            const _CountSpecimen(),
            preset: preset,
            direction: direction,
          );
          expect(tester.takeException(), isNull, reason: reason);
          final buttons = find.byType(NfButton);
          if (preset.isTv) {
            // White and ×1.1, every label then " · " and its count.
            expect(
              [
                visualScale(tester, buttons.at(0)),
                visualScale(tester, buttons.at(1)),
              ],
              [1.1, 1.0],
              reason: reason,
            );
            expect(find.byType(NfCountBadge), findsNothing, reason: reason);
            expect(
              [
                for (final text in [
                  'Filters · 3',
                  'Filters · 12',
                  'Filters · 120',
                ])
                  tester.widgetList(find.text(text)).length,
              ],
              [2, 1, 1],
              reason: reason,
            );
          } else {
            // The ring, after the specimen's own key.
            expect(
              [
                ringVisible(tester, buttons.at(0)),
                ringVisible(tester, buttons.at(1)),
              ],
              [true, false],
              reason: reason,
            );
            expect(find.byType(NfCountBadge), findsNWidgets(4), reason: reason);
            expect(find.text('99+'), findsOneWidget, reason: reason);
          }
          final size = tester.getSize(find.byType(_CountSpecimen));
          expect(
            size.width,
            lessThanOrEqualTo(preset.logicalSize.width),
            reason: reason,
          );
          expect(
            size.height,
            lessThanOrEqualTo(preset.logicalSize.height),
            reason: reason,
          );
        }
      }
    },
  );

  // Beyond the brief: what its five tests leave open.

  group('NfButton', () {
    testWidgets(
      'a size sets the visual height, the radius, the label and the glyph, at every device',
      (tester) async {
        // [visual heights, label sizes, glyph sizes, gap] for L, M and S.
        for (final (preset, heights, labels, glyphs, gap) in [
          (
            FormFactorPreset.phonePortrait,
            [48.0, 40.0, 32.0],
            [15.0, 14.0, 13.0],
            [20.0, 18.0, 16.0],
            8.0,
          ),
          (
            FormFactorPreset.tabletPortrait,
            [52.0, 40.0, 32.0],
            [16.0, 14.0, 13.0],
            [20.0, 18.0, 16.0],
            8.0,
          ),
          (
            FormFactorPreset.desktop,
            [52.0, 40.0, 32.0],
            [16.0, 14.0, 13.0],
            [20.0, 18.0, 16.0],
            8.0,
          ),
          (
            FormFactorPreset.tv,
            [36.0, 30.0, 24.0],
            [12.0, 11.0, 10.0],
            [15.0, 13.0, 12.0],
            6.0,
          ),
        ]) {
          await pumpKit(
            tester,
            Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final size in NfButtonSize.values.reversed) ...[
                    NfButton(
                      label: 'Plain ${size.name}',
                      onPressed: () {},
                      size: size,
                    ),
                    NfButton(
                      label: 'Icon ${size.name}',
                      onPressed: () {},
                      size: size,
                      icon: NfIcons.film,
                    ),
                  ],
                ],
              ),
            ),
            preset: preset,
          );
          Finder surface(String label) => find.descendant(
            of: b(label),
            matching: find.byKey(const ValueKey('nf.surface')),
          );
          for (final (i, size) in NfButtonSize.values.reversed.indexed) {
            final height = heights[i];
            final reason = '${preset.name} ${size.name}';
            final plain = 'Plain ${size.name}', withIcon = 'Icon ${size.name}';
            // The visual height, and a radius of half of it: a pill.
            expect(
              tester.getSize(surface(plain)).height,
              height,
              reason: reason,
            );
            expect(
              tester.getSize(surface(withIcon)).height,
              height,
              reason: reason,
            );
            expect(
              (tester.widget<DecoratedBox>(surface(plain)).decoration
                      as BoxDecoration)
                  .borderRadius,
              BorderRadius.circular(height / 2),
              reason: reason,
            );
            // The label is the 600 weight of the size, and the glyph the size's.
            final style = tester.widget<Text>(find.text(plain)).style!;
            expect(
              [style.fontSize, style.fontWeight],
              [labels[i], FontWeight.w600],
              reason: reason,
            );
            final glyph = find.descendant(
              of: b(withIcon),
              matching: find.byType(Icon),
            );
            expect(tester.widget<Icon>(glyph).size, glyphs[i], reason: reason);
            // The gap between the glyph and the label.
            expect(
              tester.getRect(find.text(withIcon)).left -
                  tester.getRect(glyph).right,
              gap,
              reason: reason,
            );
          }
        }
      },
    );

    testWidgets(
      'the padding of Kit-Controls-1: L half its height, M 18, S 14, 4 less on the icon side, 12 for a text button off a TV (1C Ruling 65)',
      (tester) async {
        // [L, M, S, what the icon side gives up] by device. A TV draws a text button
        // tonal, so there it takes the padding of its size.
        for (final (preset, l, m, s, less) in [
          (FormFactorPreset.phonePortrait, 24.0, 18.0, 14.0, 4.0),
          (FormFactorPreset.tabletPortrait, 26.0, 18.0, 14.0, 4.0),
          (FormFactorPreset.desktop, 26.0, 18.0, 14.0, 4.0),
          (FormFactorPreset.tv, 18.0, 14.0, 11.0, 3.0),
        ]) {
          await pumpKit(
            tester,
            Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final size in NfButtonSize.values) ...[
                    NfButton(
                      label: 'Plain ${size.name}',
                      onPressed: () {},
                      size: size,
                    ),
                    NfButton(
                      label: 'Icon ${size.name}',
                      onPressed: () {},
                      size: size,
                      icon: NfIcons.film,
                    ),
                    NfButton(
                      label: 'Text ${size.name}',
                      onPressed: () {},
                      size: size,
                      style: NfButtonStyle.text,
                    ),
                    NfButton(
                      label: 'Text icon ${size.name}',
                      onPressed: () {},
                      size: size,
                      style: NfButtonStyle.text,
                      icon: NfIcons.film,
                    ),
                  ],
                ],
              ),
            ),
            preset: preset,
          );
          EdgeInsetsGeometry padding(String label) => tester
              .widget<Padding>(
                find.descendant(
                  of: b(label),
                  matching: find.byKey(const ValueKey('nf.padding')),
                ),
              )
              .padding;
          for (final (size, base) in [
            (NfButtonSize.l, l),
            (NfButtonSize.m, m),
            (NfButtonSize.s, s),
          ]) {
            final reason = '${preset.name} ${size.name}';
            final text = preset == FormFactorPreset.tv ? base : 12.0;
            expect(
              padding('Plain ${size.name}'),
              EdgeInsetsDirectional.symmetric(horizontal: base),
              reason: reason,
            );
            expect(
              padding('Icon ${size.name}'),
              EdgeInsetsDirectional.only(start: base - less, end: base),
              reason: reason,
            );
            expect(
              padding('Text ${size.name}'),
              EdgeInsetsDirectional.symmetric(horizontal: text),
              reason: reason,
            );
            expect(
              padding('Text icon ${size.name}'),
              EdgeInsetsDirectional.only(start: text - less, end: text),
              reason: reason,
            );
          }
        }
      },
    );

    testWidgets(
      'S and M keep a 48 dp tap target on a phone and a tablet, the visual surface centred in it; a desktop keeps 40 and 32, a TV has none (1C Ruling 66)',
      (tester) async {
        final handle = tester.ensureSemantics();
        // [box heights, visual heights] for L, M and S.
        for (final (preset, boxes, visuals) in [
          (
            FormFactorPreset.phonePortrait,
            [48.0, 48.0, 48.0],
            [48.0, 40.0, 32.0],
          ),
          (
            FormFactorPreset.tabletPortrait,
            [52.0, 48.0, 48.0],
            [52.0, 40.0, 32.0],
          ),
          (FormFactorPreset.desktop, [52.0, 40.0, 32.0], [52.0, 40.0, 32.0]),
          (FormFactorPreset.tv, [36.0, 30.0, 24.0], [36.0, 30.0, 24.0]),
        ]) {
          await pumpKit(
            tester,
            Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final size in NfButtonSize.values.reversed)
                    NfButton(
                      label: 'Button ${size.name}',
                      onPressed: () {},
                      size: size,
                    ),
                ],
              ),
            ),
            preset: preset,
          );
          for (final (i, size) in NfButtonSize.values.reversed.indexed) {
            final button = b('Button ${size.name}');
            final surface = find.descendant(
              of: button,
              matching: find.byKey(const ValueKey('nf.surface')),
            );
            final reason = '${preset.name} ${size.name}';
            expect(
              [tester.getSize(button).height, tester.getSize(surface).height],
              [boxes[i], visuals[i]],
              reason: reason,
            );
            // Centred: the same room above and below, and as wide as the box.
            final room = (boxes[i] - visuals[i]) / 2;
            expect(
              [
                tester.getTopLeft(surface).dy - tester.getTopLeft(button).dy,
                tester.getBottomLeft(button).dy -
                    tester.getBottomLeft(surface).dy,
              ],
              [room, room],
              reason: reason,
            );
            expect(
              tester.getSize(surface).width,
              tester.getSize(button).width,
              reason: reason,
            );
            // A screen reader's node is the box.
            expect(
              tester.getSemantics(button).rect.height,
              boxes[i],
              reason: reason,
            );
            // The ink and the ring take the outline of the surface, in the box.
            final shape = tester
                .widget<NfInteractive>(
                  find.descendant(
                    of: button,
                    matching: find.byType(NfInteractive),
                  ),
                )
                .shape;
            final width = tester.getSize(button).width;
            expect(
              shape
                  .getOuterPath(Rect.fromLTWH(0, 0, width, boxes[i]))
                  .getBounds(),
              Rect.fromLTWH(0, room, width, visuals[i]),
              reason: reason,
            );
            expect(
              shape
                  .getOuterPath(
                    Rect.fromLTWH(-5, -5, width + 10, boxes[i] + 10),
                  )
                  .getBounds(),
              Rect.fromLTWH(-5, room - 5, width + 10, visuals[i] + 10),
              reason: reason,
            );
          }
        }
        handle.dispose();
      },
    );

    testWidgets(
      'M and S pass the platform tap-target guidelines on a phone and a tablet (1C Ruling 66)',
      (tester) async {
        final handle = tester.ensureSemantics();
        for (final preset in [
          FormFactorPreset.phonePortrait,
          FormFactorPreset.tabletPortrait,
        ]) {
          await pumpKit(
            tester,
            Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  NfButton(
                    label: 'Trailer',
                    onPressed: () {},
                    icon: NfIcons.film,
                  ),
                  NfButton(
                    label: 'Retry',
                    onPressed: () {},
                    size: NfButtonSize.s,
                  ),
                  NfButton(
                    label: 'Delete',
                    onPressed: () {},
                    style: NfButtonStyle.text,
                    danger: true,
                  ),
                ],
              ),
            ),
            preset: preset,
          );
          await expectLater(
            tester,
            meetsGuideline(androidTapTargetGuideline),
            reason: preset.name,
          );
          await expectLater(
            tester,
            meetsGuideline(iOSTapTargetGuideline),
            reason: preset.name,
          );
          await expectLater(
            tester,
            meetsGuideline(labeledTapTargetGuideline),
            reason: preset.name,
          );
        }
        handle.dispose();
      },
    );

    testWidgets(
      'a label of two letters still gives a 48 dp target: "OK" and "No" in a text M, "Go" in a text S and "OK" in a tonal S pass the platform guidelines, and the surface is as wide as the box (1C Ruling 73)',
      (tester) async {
        final handle = tester.ensureSemantics();
        for (final preset in [
          FormFactorPreset.phonePortrait,
          FormFactorPreset.tabletPortrait,
        ]) {
          for (final (label, style, size, visual) in [
            ('OK', NfButtonStyle.text, NfButtonSize.m, 40.0),
            ('No', NfButtonStyle.text, NfButtonSize.m, 40.0),
            ('Go', NfButtonStyle.text, NfButtonSize.s, 32.0),
            ('OK', NfButtonStyle.tonal, NfButtonSize.s, 32.0),
          ]) {
            await pumpKit(
              tester,
              Center(
                child: NfButton(
                  label: label,
                  onPressed: () {},
                  style: style,
                  size: size,
                ),
              ),
              preset: preset,
            );
            final reason = '${preset.name} "$label" ${style.name} ${size.name}';
            final surface = find.descendant(
              of: find.byType(NfButton),
              matching: find.byKey(const ValueKey('nf.surface')),
            );
            // Under 48 dp wide by itself, so the box widens it to 48, and the
            // surface is as wide as the box: the ink and the ring follow the
            // surface, and need no room at its sides.
            expect(
              [tester.getSize(find.byType(NfButton)), tester.getSize(surface)],
              [const Size(48, 48), Size(48, visual)],
              reason: reason,
            );
            expect(
              tester.getSemantics(find.byType(NfButton)).rect.size,
              const Size(48, 48),
              reason: reason,
            );
            await expectLater(
              tester,
              meetsGuideline(androidTapTargetGuideline),
              reason: reason,
            );
            await expectLater(
              tester,
              meetsGuideline(iOSTapTargetGuideline),
              reason: reason,
            );
            await expectLater(
              tester,
              meetsGuideline(labeledTapTargetGuideline),
              reason: reason,
            );
          }
        }
        handle.dispose();
      },
    );

    testWidgets(
      'a tap in the margin of the 48 dp box presses an S button on a phone and a tablet, and misses it on a desktop and a TV (1C Ruling 66)',
      (tester) async {
        for (final (preset, presses) in [
          (FormFactorPreset.phonePortrait, 1),
          (FormFactorPreset.tabletPortrait, 1),
          (FormFactorPreset.desktop, 0),
          (FormFactorPreset.tv, 0),
        ]) {
          var pressed = 0;
          await pumpKit(
            tester,
            Center(
              child: NfButton(
                label: 'Retry',
                onPressed: () => pressed++,
                size: NfButtonSize.s,
              ),
            ),
            preset: preset,
          );
          final surface = find.descendant(
            of: find.byType(NfButton),
            matching: find.byKey(const ValueKey('nf.surface')),
          );
          // 2 dp above the surface, in the middle of it: in the box's margin, which
          // is 8 dp deep on an S.
          await tester.tapAt(_topCenter(tester, surface) - const Offset(0, 2));
          expect(pressed, presses, reason: preset.name);
        }
      },
    );

    testWidgets(
      'the layer and the ring follow the visual surface inside the 48 dp box (1C Ruling 66)',
      (tester) async {
        Widget framed({bool focus = true}) => _framed(
          NfButton(
            label: 'Retry',
            onPressed: () {},
            size: NfButtonSize.s,
            stopId: 'retry',
            autofocus: focus,
          ),
          width: 160,
          height: 120,
        );
        Finder surface() => find.descendant(
          of: find.byType(NfButton),
          matching: find.byKey(const ValueKey('nf.surface')),
        );
        await pumpKit(
          tester,
          framed(),
          preset: FormFactorPreset.tabletPortrait,
        );
        await press(tester, 'R');
        await tester.pumpAndSettle();
        expect(ringVisible(tester, find.byType(NfButton)), isTrue);
        // The white band lies 2 to 5 dp above the surface. A ring round the 48 dp
        // box would lie 10 to 13 dp above it and leave 3.5 black.
        final top = _topCenter(tester, surface());
        expect(
          [
            await _pixel(tester, top - const Offset(0, 3.5)),
            await _pixel(tester, top - const Offset(0, 11.5)),
          ],
          [const Color(0xFFF5F5F5), const Color(0xFF000000)],
        );
        // Hover: 8 % white over the surface, and nothing over the margin of the box.
        await pumpKit(
          tester,
          framed(focus: false),
          preset: FormFactorPreset.tabletPortrait,
        );
        await hover(tester, find.byType(NfButton));
        await tester.pump(const Duration(milliseconds: 100));
        expectColor(
          await _pixel(
            tester,
            _topCenter(tester, surface()) + const Offset(0, 3),
          ),
          0xFF343434,
        );
        expectColor(
          await _pixel(
            tester,
            _topCenter(tester, surface()) - const Offset(0, 3),
          ),
          0xFF000000,
        );
      },
    );

    testWidgets(
      'a host under 48 dp never squashes the surface: an S in a host of 32 keeps its 32 dp pill and gets a 32 dp box, a host of 40 gets a 40 dp one, and a tight host gives the box its height (1C Ruling 73)',
      (tester) async {
        Widget retry({NfButtonSize size = NfButtonSize.s}) =>
            NfButton(label: 'Retry', onPressed: () {}, size: size);
        Widget loose(double maxHeight, Widget child) => ConstrainedBox(
          constraints: BoxConstraints(maxHeight: maxHeight),
          child: child,
        );
        // [the host, the box's height, the surface's height].
        for (final (name, host, box, visual)
            in <(String, Widget, double, double)>[
              ('S in a loose host of 32', loose(32, retry()), 32.0, 32.0),
              (
                'S in a tight host of 32',
                SizedBox(height: 32, child: retry()),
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
                    children: [retry()],
                  ),
                ),
                32.0,
                32.0,
              ),
              (
                'S in a 32 dp row that scrolls',
                SizedBox(
                  height: 32,
                  width: 300,
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(children: [retry()]),
                  ),
                ),
                32.0,
                32.0,
              ),
              ('S in a loose host of 40', loose(40, retry()), 40.0, 32.0),
              ('S in a loose host of 44', loose(44, retry()), 44.0, 32.0),
              ('S in a loose host of 48', loose(48, retry()), 48.0, 32.0),
              ('S in a loose host of 100', loose(100, retry()), 48.0, 32.0),
              (
                'S in a tight host of 64',
                SizedBox(height: 64, child: retry()),
                64.0,
                32.0,
              ),
              (
                'M in a loose host of 40',
                loose(40, retry(size: NfButtonSize.m)),
                40.0,
                40.0,
              ),
              (
                'M in a loose host of 44',
                loose(44, retry(size: NfButtonSize.m)),
                44.0,
                40.0,
              ),
              (
                'M in a tight host of 56',
                SizedBox(height: 56, child: retry(size: NfButtonSize.m)),
                56.0,
                40.0,
              ),
            ]) {
          await pumpKit(tester, Center(child: host));
          final button = find.byType(NfButton);
          final surface = find.descendant(
            of: button,
            matching: find.byKey(const ValueKey('nf.surface')),
          );
          expect(
            [tester.getSize(button).height, tester.getSize(surface).height],
            [box, visual],
            reason: name,
          );
          // In the middle of its box, and as wide as it.
          expect(
            [
              tester.getTopLeft(surface).dy - tester.getTopLeft(button).dy,
              tester.getSize(surface).width,
            ],
            [(box - visual) / 2, tester.getSize(button).width],
            reason: name,
          );
          expect(tester.takeException(), isNull, reason: name);
        }
      },
    );

    testWidgets(
      'a button that a taller sibling stretches keeps its surface: the box is as tall as the sibling and the pill stays in the middle of it (1C Ruling 73)',
      (tester) async {
        await pumpKit(
          tester,
          Center(
            child: IntrinsicHeight(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  NfButton(
                    label: 'Retry',
                    onPressed: () {},
                    size: NfButtonSize.s,
                  ),
                  const SizedBox(width: 8, height: 64),
                ],
              ),
            ),
          ),
        );
        final button = find.byType(NfButton);
        final surface = find.descendant(
          of: button,
          matching: find.byKey(const ValueKey('nf.surface')),
        );
        expect(
          [
            tester.getSize(button).height,
            tester.getSize(surface).height,
            tester.getTopLeft(surface).dy - tester.getTopLeft(button).dy,
          ],
          [64, 32, 16],
        );
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'in a host under 48 dp the layer and the ring still follow the surface: over all of an S in a host of 32, and over its 32 dp and not the margin in a host of 40 (1C Ruling 73)',
      (tester) async {
        Widget framed(double maxHeight, {bool focus = false}) => _framed(
          ConstrainedBox(
            constraints: BoxConstraints(maxHeight: maxHeight),
            child: NfButton(
              label: 'Retry',
              onPressed: () {},
              size: NfButtonSize.s,
              stopId: 'retry',
              autofocus: focus,
            ),
          ),
          width: 160,
          height: 120,
        );
        Finder surface() => find.descendant(
          of: find.byType(NfButton),
          matching: find.byKey(const ValueKey('nf.surface')),
        );
        for (final maxHeight in [32.0, 40.0]) {
          final reason = 'a host of $maxHeight';
          // Hover: 8 % white over the surface to its very edge, and nothing over
          // the margin of the box.
          await pumpKit(
            tester,
            framed(maxHeight),
            preset: FormFactorPreset.tabletPortrait,
          );
          await hover(tester, find.byType(NfButton));
          await tester.pump(const Duration(milliseconds: 100));
          var top = _topCenter(tester, surface());
          _expectPixel(
            await _pixel(tester, top + const Offset(0, 1.5)),
            0xFF343434,
            '$reason, hover 1.5 dp below the top edge',
          );
          _expectPixel(
            await _pixel(tester, top + const Offset(0, 30.5)),
            0xFF343434,
            '$reason, hover 1.5 dp above the bottom edge',
          );
          _expectPixel(
            await _pixel(tester, top - const Offset(0, 1.5)),
            0xFF000000,
            '$reason, hover 1.5 dp above the top edge',
          );
          // Keyboard focus: a white band 2 to 5 dp beyond the surface. A ring
          // round the box would lie that far beyond the margin as well.
          await pumpKit(
            tester,
            framed(maxHeight, focus: true),
            preset: FormFactorPreset.tabletPortrait,
          );
          await press(tester, 'R');
          await tester.pumpAndSettle();
          expect(
            ringVisible(tester, find.byType(NfButton)),
            isTrue,
            reason: reason,
          );
          top = _topCenter(tester, surface());
          _expectPixel(
            await _pixel(tester, top - const Offset(0, 3.5)),
            0xFFF5F5F5,
            '$reason, the ring above the surface',
          );
          _expectPixel(
            await _pixel(tester, top + const Offset(0, 35.5)),
            0xFFF5F5F5,
            '$reason, the ring below the surface',
          );
          _expectPixel(
            await _pixel(tester, top - const Offset(0, 8.5)),
            0xFF000000,
            '$reason, beyond the ring',
          );
        }
      },
    );

    testWidgets(
      'every style and danger: its fill, its content and the colour of its layer (1C Ruling 58)',
      (tester) async {
        Widget button(
          String label,
          NfButtonStyle style, {
          bool danger = false,
        }) => NfButton(
          label: label,
          onPressed: () {},
          style: style,
          danger: danger,
        );
        await pumpKit(
          tester,
          Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                button('Filled', NfButtonStyle.filled),
                button('Filled danger', NfButtonStyle.filled, danger: true),
                button('Tonal', NfButtonStyle.tonal),
                button('Tonal danger', NfButtonStyle.tonal, danger: true),
                button('Text', NfButtonStyle.text),
                button('Text danger', NfButtonStyle.text, danger: true),
                const NfButton(
                  label: 'Text off',
                  onPressed: null,
                  style: NfButtonStyle.text,
                ),
                const NfButton(label: 'Tonal off', onPressed: null),
              ],
            ),
          ),
        );
        NfInteractive ink(String t) => tester.widget<NfInteractive>(
          find.descendant(of: b(t), matching: find.byType(NfInteractive)),
        );
        // [fill, content, the layer's colour, danger]. A filled button's layer is
        // black, danger or not, so that it shows on its white; the others take
        // NfInteractive's own, which is text-1 or, for danger, danger text.
        const white = Color(0xFFF5F5F5);
        const black = Color(0xFF000000);
        const onWhiteDanger = Color(0xFFB3261E);
        const dangerText = Color(0xFFFF8A8A);
        expect(
          [
            for (final t in [
              'Filled',
              'Filled danger',
              'Tonal',
              'Tonal danger',
              'Text',
              'Text danger',
            ])
              [
                surfaceColor(tester, b(t)),
                tester.widget<Text>(find.text(t)).style!.color,
                ink(t).layerColor,
                ink(t).danger,
              ],
          ],
          [
            [white, black, black, false],
            [white, onWhiteDanger, black, true],
            [const Color(0xFF232323), white, null, false],
            [const Color(0x24FF5D5D), dangerText, null, true],
            [null, white, null, false],
            [null, dangerText, null, true],
          ],
        );
        // Disabled: a container of white at 12 %, none for a text button, and the
        // content white at 38 %.
        double? percent(Color? c) =>
            c == null ? null : (c.a * 100).roundToDouble();
        expect(
          [
            for (final t in ['Tonal off', 'Text off'])
              (
                percent(surfaceColor(tester, b(t))),
                percent(tester.widget<Text>(find.text(t)).style!.color),
              ),
          ],
          [(12.0, 38.0), (null, 38.0)],
        );
        expect(ink('Tonal').kind, NfInteractionKind.control);
        // On a phone an M button lies in a 48 dp box, and its ink and ring take
        // the outline of the 40 dp surface (1C Ruling 66).
        final tonal = tester.getSize(b('Tonal')).width;
        expect(
          ink('Tonal').shape
              .getOuterPath(Rect.fromLTWH(0, 0, tonal, 48))
              .getBounds(),
          Rect.fromLTWH(0, 4, tonal, 40),
        );
      },
    );

    testWidgets(
      'a hover layer lies over the fill: a filled button goes #E1E1E1, a tonal one #343434 (1C Ruling 58)',
      (tester) async {
        await pumpKit(
          tester,
          _framed(
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                NfButton(
                  label: 'Filled',
                  onPressed: () {},
                  style: NfButtonStyle.filled,
                ),
                const SizedBox(width: 8),
                NfButton(label: 'Tonal', onPressed: () {}),
              ],
            ),
            width: 240,
          ),
          preset: FormFactorPreset.desktop,
        );
        // 10 dp in from the left end, in the middle: no text is there.
        Future<Color> inside(String t) =>
            _pixel(tester, tester.getTopLeft(b(t)) + const Offset(10, 20));
        expect(
          [await inside('Filled'), await inside('Tonal')],
          [const Color(0xFFF5F5F5), const Color(0xFF232323)],
        );
        await hover(tester, b('Filled'));
        await tester.pump(const Duration(milliseconds: 100));
        expectColor(await inside('Filled'), 0xFFE1E1E1);
        expectColor(await inside('Tonal'), 0xFF232323);
        await hover(tester, b('Tonal'));
        await tester.pump(const Duration(milliseconds: 100));
        expectColor(await inside('Filled'), 0xFFF5F5F5);
        expectColor(await inside('Tonal'), 0xFF343434);
      },
    );

    testWidgets(
      'busy: the spinner takes the icon slot, or the label place where there is no icon, and the width stays',
      (tester) async {
        for (final icon in [NfIcons.film, null]) {
          await pumpKit(
            tester,
            Center(
              child: NfButton(label: 'Install', onPressed: () {}, icon: icon),
            ),
          );
          final idle = tester.getSize(b('Install'));
          expect(find.byType(NfSpinner), findsNothing);
          await pumpKit(
            tester,
            Center(
              child: NfButton(
                label: 'Install',
                onPressed: () {},
                icon: icon,
                busy: true,
              ),
            ),
          );
          final reason = icon == null ? 'no icon' : 'an icon';
          expect(tester.getSize(b('Install')), idle, reason: reason);
          expect(find.byType(NfSpinner), findsOneWidget, reason: reason);
          expect(
            tester.getSize(find.byType(NfSpinner)),
            const Size(16, 16),
            reason: reason,
          );
          expect(find.byIcon(NfIcons.film), findsNothing, reason: reason);
          final hidden = find.descendant(
            of: b('Install'),
            matching: find.byType(Visibility),
          );
          if (icon == null) {
            // No slot to take: the spinner stands in the middle, the label is
            // kept under it so that the width and the name do not change.
            expect(tester.widget<Visibility>(hidden).visible, isFalse);
            expect(
              tester.getCenter(find.byType(NfSpinner)),
              tester.getCenter(b('Install')),
            );
          } else {
            expect(hidden, findsNothing);
            expect(find.text('Install'), findsOneWidget);
            expect(
              tester.getCenter(find.byType(NfSpinner)).dx,
              lessThan(tester.getCenter(find.text('Install')).dx),
            );
          }
        }
      },
    );

    testWidgets(
      'the spinner is in the colour of the label, with the ring of a white fill on white',
      (tester) async {
        Future<(Color?, bool)> spinner(
          Widget button, {
          FormFactorPreset preset = FormFactorPreset.phonePortrait,
        }) async {
          await pumpKit(tester, Center(child: button), preset: preset);
          // Not pumpAndSettle: a spinner turns for ever.
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 300));
          final s = tester.widget<NfSpinner>(find.byType(NfSpinner));
          return (s.color, s.onWhite);
        }

        expect(
          await spinner(
            NfButton(
              label: 'Go',
              onPressed: () {},
              style: NfButtonStyle.filled,
              busy: true,
            ),
          ),
          (const Color(0xFF000000), true),
        );
        expect(
          await spinner(NfButton(label: 'Go', onPressed: () {}, busy: true)),
          (const Color(0xFFF5F5F5), false),
        );
        expect(
          await spinner(
            NfButton(label: 'Go', onPressed: () {}, danger: true, busy: true),
          ),
          (const Color(0xFFFF8A8A), false),
        );
        expect(
          await spinner(
            NfButton(
              label: 'Go',
              onPressed: () {},
              danger: true,
              busy: true,
              autofocus: true,
            ),
            preset: FormFactorPreset.tv,
          ),
          (const Color(0xFFB3261E), true),
        );
      },
    );

    testWidgets(
      'a tap calls onPressed; a busy button takes none but keeps focus; a disabled one takes none and no focus',
      (tester) async {
        var taps = 0;
        Widget button({bool busy = false, bool disabled = false}) => Center(
          child: NfButton(
            label: 'Go',
            onPressed: disabled ? null : () => taps++,
            busy: busy,
            stopId: 'go',
            autofocus: true,
          ),
        );
        await pumpKit(tester, button(), preset: FormFactorPreset.desktop);
        await tester.tap(find.byType(NfButton));
        expect(taps, 1);
        await pumpKit(
          tester,
          button(busy: true),
          preset: FormFactorPreset.desktop,
        );
        expectFocus('go');
        await tester.tap(find.byType(NfButton));
        expect(taps, 1);
        await pumpKit(
          tester,
          button(disabled: true),
          preset: FormFactorPreset.desktop,
        );
        expect(focusedStopId(), isNull);
        await tester.tap(find.byType(NfButton), warnIfMissed: false);
        expect(taps, 1);
      },
    );

    testWidgets(
      'TV: a disabled button is 12 % / 38 % and the D-pad skips it; a busy one keeps focus',
      (tester) async {
        await pumpKit(
          tester,
          Center(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                NfButton(
                  label: 'One',
                  onPressed: () {},
                  style: NfButtonStyle.filled,
                  stopId: 'one',
                  autofocus: true,
                ),
                const SizedBox(width: 12),
                const NfButton(
                  label: 'Two',
                  onPressed: null,
                  style: NfButtonStyle.filled,
                  stopId: 'two',
                ),
                const SizedBox(width: 12),
                NfButton(
                  label: 'Three',
                  onPressed: () {},
                  busy: true,
                  stopId: 'three',
                ),
              ],
            ),
          ),
          preset: FormFactorPreset.tv,
        );
        // Not pumpAndSettle: a spinner turns for ever.
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        expect(
          [
            surfaceColor(tester, b('Two'))!.a,
            tester.widget<Text>(find.text('Two')).style!.color!.a,
          ],
          [closeTo(.12, .01), closeTo(.38, .01)],
        );
        expect(visualScale(tester, b('Two')), 1.0);
        await press(tester, 'R');
        await tester.pump(const Duration(milliseconds: 200));
        expectFocus('three');
        // The busy button is the focused one: white, with the spinner in black.
        expect(
          [surfaceColor(tester, b('Three')), visualScale(tester, b('Three'))],
          [const Color(0xFFF5F5F5), 1.1],
        );
        await press(tester, 'L');
        expectFocus('one');
      },
    );

    testWidgets(
      'a disabled one on the white of a focused row is black on it, not white',
      (tester) async {
        for (final preset in FormFactorPreset.values) {
          await pumpKit(
            tester,
            const Center(
              child: NfButton(label: 'Install', onPressed: null, onWhite: true),
            ),
            preset: preset,
          );
          const colors = NfColors();
          final text = tester.widget<Text>(find.text('Install')).style!.color!;
          expect(surfaceColor(tester, b('Install')), colors.veilOnWhite);
          expect(text, colors.onWhite3, reason: preset.name);
        }
      },
    );

    testWidgets(
      'a disabled text button rests tonal at 12 % on a TV, as every TV button does, and has no container off a TV',
      (tester) async {
        Future<(double?, double?)> disabled(FormFactorPreset preset) async {
          await pumpKit(
            tester,
            const Center(
              child: NfButton(
                label: 'Cancel',
                onPressed: null,
                style: NfButtonStyle.text,
              ),
            ),
            preset: preset,
          );
          final fill = surfaceColor(tester, b('Cancel'));
          return (
            fill == null ? null : (fill.a * 100).roundToDouble(),
            (tester.widget<Text>(find.text('Cancel')).style!.color!.a * 100)
                .roundToDouble(),
          );
        }

        expect(await disabled(FormFactorPreset.tv), (12.0, 38.0));
        expect(await disabled(FormFactorPreset.phonePortrait), (null, 38.0));
        expect(await disabled(FormFactorPreset.desktop), (null, 38.0));
      },
    );

    testWidgets(
      'an L with two lines breaks a label it has no room for, a line higher and as round; with one that fits it is the button it was (plan 7C, Task 3)',
      (tester) async {
        for (final (preset, height) in [
          (FormFactorPreset.phonePortrait, 48.0),
          (FormFactorPreset.desktop, 52.0),
          (FormFactorPreset.tv, 36.0),
        ]) {
          for (final scale in [1.0, 2.0]) {
            for (final (label, isLong, icon) in [
              ('Play', false, null),
              // On a phone an icon is higher than a line of the label.
              ('Play', false, NfIcons.play),
              ('Manage every extension and repository', true, null),
              ('Manage every extension and repository', true, NfIcons.play),
              (
                'ಎಲ್ಲ ವಿಸ್ತರಣೆಗಳು ಮತ್ತು ರೆಪೊಸಿಟರಿಗಳು ಎಲ್ಲ ವಿಸ್ತರಣೆಗಳು',
                true,
                null,
              ),
            ]) {
              final why =
                  '${preset.name} at $scale: $label${icon == null ? '' : ', with an icon'}';
              // A TV takes no text size of its own, so its label needs no more
              // room at 2.0.
              final grown = preset == FormFactorPreset.tv ? 1 : scale;
              Future<Rect> drawn(int lines) async {
                await pumpKit(
                  tester,
                  Center(
                    child: SizedBox(
                      width: isLong ? 200.0 * grown : 300,
                      child: Center(
                        child: NfButton(
                          label: label,
                          onPressed: () {},
                          size: NfButtonSize.l,
                          icon: icon,
                          labelLines: lines,
                        ),
                      ),
                    ),
                  ),
                  preset: preset,
                  textScale: scale,
                );
                expect(tester.takeException(), isNull, reason: why);
                return tester.getRect(find.byType(NfButton));
              }

              final one = await drawn(1), two = await drawn(2);
              expect(one.height, height, reason: why);
              final words = tester.renderObject<RenderParagraph>(
                find.descendant(
                  of: find.text(label),
                  matching: find.byType(RichText),
                ),
              );
              final style = tester.widget<Text>(find.text(label)).style!;
              final line = scaledLineHeight(
                MediaQuery.textScalerOf(tester.element(find.text(label))),
                style,
              );
              // The text engine rounds each line down, and a box is sized by the
              // line rounded up.
              final lines = isLong ? 2 : 1;
              expect(
                words.size.height,
                inInclusiveRange(lines * (line - 1), lines * line),
                reason: why,
              );
              if (isLong) {
                expect(
                  two.height,
                  closeTo(math.max(height, line) + line, 2),
                  reason: why,
                );
              } else {
                expect(
                  [two.width, two.height],
                  [one.width, math.max(height, line)],
                  reason: why,
                );
              }
              // The ink, the layers and the ring follow its corners.
              expect(
                tester.widget<NfInteractive>(find.byType(NfInteractive)).shape,
                RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(height / 2),
                ),
                reason: why,
              );
            }
          }
        }
      },
    );

    testWidgets(
      'the label is one line with an ellipsis: two buttons stacked at 280 dp never overflow at 200 % (1C Ruling 25), and there it is drawn smaller and stays whole (plan 7C, R5)',
      (tester) async {
        const label = 'Open the extensions page';
        await pumpKit(
          tester,
          Center(
            child: SizedBox(
              width: 280,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  NfButton(
                    label: label,
                    onPressed: () {},
                    style: NfButtonStyle.filled,
                    size: NfButtonSize.l,
                  ),
                  const SizedBox(height: 12),
                  NfButton(
                    label: label,
                    onPressed: () {},
                    size: NfButtonSize.l,
                    icon: NfIcons.puzzle,
                  ),
                ],
              ),
            ),
          ),
          textScale: 2.0,
        );
        expect(tester.takeException(), isNull);
        final buttons = find.byType(NfButton);
        expect(
          [
            for (final e in buttons.evaluate())
              tester.getSize(find.byWidget(e.widget)),
          ],
          const [Size(280, 48), Size(280, 48)],
        );
        final texts = find.text(label);
        final style = tester.widget<Text>(texts.first).style!;
        expect(
          [
            for (final t in tester.widgetList<Text>(texts))
              (t.maxLines, t.softWrap, t.overflow),
          ],
          const [
            (1, false, TextOverflow.ellipsis),
            (1, false, TextOverflow.ellipsis),
          ],
        );
        // The text has the room there is: 280 less 24 at each end, and less the
        // icon and its gap in the second. It is drawn as large as fits there.
        final natural = (TextPainter(
          text: TextSpan(text: label, style: style),
          textDirection: TextDirection.ltr,
          textScaler: const TextScaler.linear(2.0),
        )..layout()).width;
        expect(natural, greaterThan(280));
        expect(tester.getRect(texts.first).width, closeTo(232, .01));
        expect(
          tester.getRect(texts.last).width,
          closeTo(280 - 24 - 20 - 20 - 8, .01),
        );
        for (final text in texts.evaluate()) {
          expect(
            (text.renderObject! as RenderParagraph).didExceedMaxLines,
            isFalse,
          );
        }
      },
    );

    testWidgets(
      'in large text a label is drawn smaller before it is cut, down to its size at 100 %; at 100 % and below nothing changes (plan 7C, R5)',
      (tester) async {
        const label = 'Install all';
        for (final direction in TextDirection.values) {
          for (final (scale, room, drawn, cut) in [
            // Room for all of it.
            (2.0, 300.0, 2.0, false),
            // Room for some of its size, and for its own size alone.
            (2.0, 130.0, null, false),
            (1.5, 100.0, null, false),
            // Not even for that.
            (2.0, 80.0, 1.0, true),
            (1.0, 80.0, 1.0, true),
            (0.8, 60.0, .8, true),
          ]) {
            final why = '${direction.name}, x$scale in $room';
            await pumpKit(
              tester,
              Center(
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: room),
                  child: NfButton(label: label, onPressed: () {}),
                ),
              ),
              direction: direction,
              textScale: scale,
            );
            expect(tester.takeException(), isNull, reason: why);
            final text = tester.renderObject<RenderParagraph>(find.text(label));
            final own = tester.widget<Text>(find.text(label)).style!.fontSize!;
            final size =
                text.textScaler.scale(own) *
                text.getTransformTo(null).entry(0, 0) /
                own;
            expect(
              size,
              drawn == null ? inExclusiveRange(1, scale) : closeTo(drawn, .001),
              reason: why,
            );
            expect(text.didExceedMaxLines, cut, reason: why);
            // It stays inside the button, in its middle, and the button is as
            // high as ever.
            final button = tester.getRect(find.byType(NfButton));
            final shown = tester.getRect(find.text(label));
            expect(button.expandToInclude(shown), button, reason: why);
            expect(
              [shown.center.dx, shown.center.dy, button.height],
              [
                closeTo(button.center.dx, .01),
                closeTo(button.center.dy, .01),
                48,
              ],
              reason: why,
            );
          }
        }
      },
    );

    testWidgets(
      'a button given a tight width fills it and keeps its content in the middle, less the 4 dp the icon side gives up',
      (tester) async {
        Widget stretched(Widget button) => Center(
          child: SizedBox(
            width: 280,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [button],
            ),
          ),
        );
        for (final direction in TextDirection.values) {
          final sign = direction == TextDirection.ltr ? 1 : -1;
          await pumpKit(
            tester,
            stretched(NfButton(label: 'Go', onPressed: () {})),
            direction: direction,
          );
          var button = tester.getRect(b('Go'));
          expect(button.width, 280, reason: direction.name);
          // The surface fills the width too, and the box is 48 dp high round a
          // surface of 40 (1C Ruling 66).
          final surface = find.descendant(
            of: b('Go'),
            matching: find.byKey(const ValueKey('nf.surface')),
          );
          expect(
            [
              tester.getSize(surface).width,
              tester.getSize(surface).height,
              button.height,
            ],
            [280, 40, 48],
            reason: direction.name,
          );
          expect(
            tester.getCenter(find.text('Go')).dx,
            closeTo(button.center.dx, .01),
            reason: direction.name,
          );
          // With an icon the padding is 4 less at the start, so the group of the
          // icon and the label is 2 dp off the middle towards the start.
          await pumpKit(
            tester,
            stretched(
              NfButton(label: 'Go', onPressed: () {}, icon: NfIcons.film),
            ),
            direction: direction,
          );
          button = tester.getRect(b('Go'));
          final group = tester
              .getRect(find.byIcon(NfIcons.film))
              .expandToInclude(tester.getRect(find.text('Go')));
          expect(
            group.center.dx,
            closeTo(button.center.dx - 2 * sign, .01),
            reason: direction.name,
          );
        }
      },
    );

    testWidgets(
      'a screen reader hears one button named by its label; busy offers no tap and disabled is disabled',
      (tester) async {
        final handle = tester.ensureSemantics();
        Future<void> pump(Widget button) =>
            pumpKit(tester, Center(child: button));
        await pump(
          NfButton(label: 'Play', onPressed: () {}, icon: NfIcons.play),
        );
        expect(
          tester.getSemantics(b('Play')),
          isSemantics(
            isButton: true,
            label: 'Play',
            hasEnabledState: true,
            isEnabled: true,
            hasTapAction: true,
            isFocusable: true,
            hasToggledState: false,
            hasSelectedState: false,
          ),
        );
        for (final icon in [NfIcons.play, null]) {
          await pump(
            NfButton(label: 'Play', onPressed: () {}, icon: icon, busy: true),
          );
          expect(
            tester.getSemantics(b('Play')),
            isSemantics(
              isButton: true,
              label: 'Play',
              hasEnabledState: true,
              isEnabled: true,
              hasTapAction: false,
              isFocusable: true,
            ),
            reason: '$icon',
          );
        }
        await pump(const NfButton(label: 'Play', onPressed: null));
        expect(
          tester.getSemantics(b('Play')),
          isSemantics(
            isButton: true,
            label: 'Play',
            hasEnabledState: true,
            isEnabled: false,
            hasTapAction: false,
          ),
        );
        handle.dispose();
      },
    );

    testWidgets(
      'a stop id registers a FocusStop and a given focus node is the one the button uses',
      (tester) async {
        final node = FocusNode();
        addTearDown(node.dispose);
        await pumpKit(
          tester,
          Center(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                NfButton(
                  label: 'One',
                  onPressed: () {},
                  stopId: 'one',
                  autofocus: true,
                ),
                const SizedBox(width: 8),
                NfButton(
                  label: 'Two',
                  onPressed: () {},
                  stopId: 'two',
                  focusNode: node,
                ),
              ],
            ),
          ),
          preset: FormFactorPreset.desktop,
        );
        expectFocus('one');
        expect(node.hasFocus, isFalse);
        await press(tester, 'R');
        expectFocus('two');
        expect(node.hasFocus, isTrue);
      },
    );

    testWidgets(
      'right to left: the icon and the spinner are at the start, on the right, with the shorter padding',
      (tester) async {
        await pumpKit(
          tester,
          Center(
            child: NfButton(
              label: 'Trailer',
              onPressed: () {},
              icon: NfIcons.film,
            ),
          ),
          direction: TextDirection.rtl,
        );
        final button = tester.getRect(b('Trailer'));
        final icon = tester.getRect(find.byIcon(NfIcons.film));
        expect(
          [
            button.right - icon.right,
            tester.getRect(find.text('Trailer')).left - button.left,
          ],
          [14, 18],
        );
        await pumpKit(
          tester,
          Center(
            child: NfButton(
              label: 'Trailer',
              onPressed: () {},
              icon: NfIcons.film,
              busy: true,
            ),
          ),
          direction: TextDirection.rtl,
        );
        expect(tester.getCenter(find.byType(NfSpinner)), icon.center);
        expect(tester.getRect(b('Trailer')), button);
      },
    );

    testWidgets(
      'OK on a remote and Enter on a keyboard activate a focused button once, and a busy one not at all',
      (tester) async {
        for (final preset in [FormFactorPreset.tv, FormFactorPreset.desktop]) {
          var presses = 0;
          Widget button({bool busy = false}) => Center(
            child: NfButton(
              label: 'Go',
              onPressed: () => presses++,
              busy: busy,
              autofocus: true,
            ),
          );
          await pumpKit(tester, button(), preset: preset);
          await tester.pump();
          await press(tester, 'O');
          expect(presses, 1, reason: preset.name);
          await pumpKit(tester, button(busy: true), preset: preset);
          await tester.pump(const Duration(milliseconds: 300));
          await press(tester, 'O');
          expect(presses, 1, reason: '${preset.name} busy');
        }
      },
    );

    testWidgets(
      'nothing animates at rest, and under Reduce Motion a TV focus is instant',
      (tester) async {
        await pumpKit(
          tester,
          Center(
            child: NfButton(label: 'Go', onPressed: () {}),
          ),
          preset: FormFactorPreset.desktop,
        );
        await tester.pumpAndSettle();
        // A frame that a timer asks for in this time stays scheduled; a read
        // straight after pumpAndSettle could see none (1C Ruling 158).
        await tester.binding.delayed(const Duration(seconds: 2));
        expect(tester.binding.hasScheduledFrame, isFalse);
        await pumpKit(
          tester,
          Center(
            child: NfButton(label: 'Go', onPressed: () {}, autofocus: true),
          ),
          preset: FormFactorPreset.tv,
          reduceMotion: true,
        );
        await tester.pump();
        final scale = tester.widget<AnimatedScale>(
          find.descendant(
            of: find.byType(NfButton),
            matching: find.byKey(const ValueKey('nf.scale')),
          ),
        );
        expect([scale.scale, scale.duration], [1.1, Duration.zero]);
      },
    );
  });

  // Plan 3I, Task 3I-6: a page that draws no frame at rest has no spinner, so
  // its busy button holds still; and a page that counts how high its parts are
  // before it lays them out reads a button's width.
  testWidgets(
    'a busy button that does not spin keeps its label, dimmed, its width, its focus and its name, takes no press and asks for no frame',
    (tester) async {
      final handle = tester.ensureSemantics();
      for (final preset in [
        FormFactorPreset.phonePortrait,
        FormFactorPreset.desktop,
        FormFactorPreset.tv,
      ]) {
        for (final icon in [null, NfIcons.refresh]) {
          final why = '${preset.name}, ${icon == null ? 'no icon' : 'icon'}';
          var presses = 0;
          Widget button({required bool busy}) => Center(
            child: NfButton(
              label: 'Verify',
              onPressed: () => presses++,
              size: NfButtonSize.s,
              icon: icon,
              busy: busy,
              spins: false,
              stopId: 'verify',
              autofocus: true,
            ),
          );
          await pumpKit(tester, button(busy: false), preset: preset);
          await tester.pumpAndSettle();
          final idle = tester.getSize(b('Verify'));
          final rest = tester.widget<Text>(find.text('Verify')).style!.color!;
          expect(rest.a, 1.0, reason: why);

          await pumpKit(tester, button(busy: true), preset: preset);
          // Nothing turns, so it settles.
          await tester.pumpAndSettle();
          await tester.binding.delayed(const Duration(seconds: 2));
          expect(tester.binding.hasScheduledFrame, isFalse, reason: why);
          expect(find.byType(NfSpinner), findsNothing, reason: why);
          expect(tester.getSize(b('Verify')), idle, reason: why);
          expect(
            find.byIcon(NfIcons.refresh),
            icon == null ? findsNothing : findsOneWidget,
            reason: why,
          );
          final still = tester.widget<Text>(find.text('Verify')).style!.color!;
          expect(still.a, closeTo(.38, .005), reason: why);
          expect(
            still.withValues(alpha: 1),
            rest,
            reason: '$why: the colour it had, dimmed',
          );
          expectFocus('verify');
          await press(tester, 'O');
          await tester.tap(b('Verify'));
          await tester.pumpAndSettle();
          expect(presses, 0, reason: why);
          expect(
            tester.getSemantics(b('Verify')),
            isSemantics(
              isButton: true,
              label: 'Verify',
              hasEnabledState: true,
              isEnabled: true,
              hasTapAction: false,
              isFocusable: true,
            ),
            reason: why,
          );
        }
      }
      handle.dispose();
    },
  );

  testWidgets(
    "widthOf is the width a button lays out to: each size and style, 1x to 2x text, on each device, in both directions, and a tap target's at least",
    (tester) async {
      for (final (preset, scales) in [
        (FormFactorPreset.phonePortrait, [1.0, 1.5, 2.0]),
        (FormFactorPreset.desktop, [1.0, 2.0]),
        (FormFactorPreset.tv, [1.0]),
      ]) {
        for (final scale in scales) {
          for (final direction in TextDirection.values) {
            for (final size in NfButtonSize.values) {
              for (final style in [NfButtonStyle.tonal, NfButtonStyle.text]) {
                for (final label in ['OK', 'Ask again']) {
                  await pumpKit(
                    tester,
                    Center(
                      child: NfButton(
                        label: label,
                        onPressed: () {},
                        size: size,
                        style: style,
                      ),
                    ),
                    preset: preset,
                    textScale: scale,
                    direction: direction,
                  );
                  expect(
                    NfButton.widthOf(
                      tester.element(b(label)),
                      label,
                      size: size,
                      style: style,
                    ),
                    tester.getSize(b(label)).width,
                    reason:
                        '${preset.name} x$scale ${direction.name} '
                        '${size.name} ${style.name} $label',
                  );
                }
              }
            }
          }
        }
      }
    },
  );

  testWidgets('widthOf counts the count in, off a TV (plan 7C, Task 3)', (
    tester,
  ) async {
    for (final preset in [
      FormFactorPreset.phoneLandscape,
      FormFactorPreset.desktop,
    ]) {
      for (final scale in [1.0, 2.0]) {
        for (final count in [1, 42, 100]) {
          await pumpKit(
            tester,
            Center(
              child: NfButton(
                label: 'Filters',
                icon: NfIcons.filter,
                count: count,
                onPressed: () {},
              ),
            ),
            preset: preset,
            textScale: scale,
          );
          expect(
            NfButton.widthOf(
              tester.element(b('Filters')),
              'Filters',
              icon: true,
              count: count,
            ),
            moreOrLessEquals(tester.getSize(b('Filters')).width),
            reason: '${preset.name} x$scale, $count',
          );
        }
      }
    }
  });

  testWidgets(
    'the golden specimen is drawn on every preset, in both directions, inside the page and with no overflow',
    (tester) async {
      for (final preset in [
        FormFactorPreset.phonePortrait,
        FormFactorPreset.desktop,
        FormFactorPreset.tv,
      ]) {
        for (final direction in TextDirection.values) {
          final reason = '${preset.name} ${direction.name}';
          await pumpSpecimen(
            tester,
            const _ButtonSpecimen(),
            preset: preset,
            direction: direction,
          );
          expect(tester.takeException(), isNull, reason: reason);
          // Danger is drawn at every size.
          expect(
            {
              for (final button in tester.widgetList<NfButton>(
                find.byType(NfButton),
              ))
                if (button.danger) button.size,
            },
            NfButtonSize.values.toSet(),
            reason: reason,
          );
          final size = tester.getSize(find.byType(_ButtonSpecimen));
          expect(
            size.width,
            lessThanOrEqualTo(preset.logicalSize.width),
            reason: reason,
          );
          expect(
            size.height,
            lessThanOrEqualTo(preset.logicalSize.height),
            reason: reason,
          );
        }
      }
    },
  );

  testWidgets(
    'widthOf is the width a button lays out to, by label, icon, size and style, at 100 to 200 % and in bold, on each device',
    (tester) async {
      final combinations = [
        for (final label in ['OK', 'Delete selected'])
          for (final icon in [null, NfIcons.trash])
            for (final size in NfButtonSize.values)
              for (final style in NfButtonStyle.values)
                (label: label, icon: icon, size: size, style: style),
      ];
      Future<void> check(FormFactorPreset preset, double scale) async {
        await pumpKit(
          tester,
          SingleChildScrollView(
            child: Column(
              children: [
                for (final c in combinations)
                  NfButton(
                    label: c.label,
                    icon: c.icon,
                    size: c.size,
                    style: c.style,
                    onPressed: () {},
                  ),
              ],
            ),
          ),
          preset: preset,
          textScale: scale,
        );
        final buttons = find.byType(NfButton);
        for (final (i, c) in combinations.indexed) {
          final it = buttons.at(i);
          expect(
            NfButton.widthOf(
              tester.element(it),
              c.label,
              icon: c.icon != null,
              size: c.size,
              style: c.style,
            ),
            tester.getSize(it).width,
            reason: '${preset.name} $scale $c',
          );
        }
      }

      for (final preset in const [
        FormFactorPreset.phonePortrait,
        FormFactorPreset.tabletLandscape,
        FormFactorPreset.desktop,
        FormFactorPreset.tv,
      ]) {
        for (final scale in [1.0, 1.5, 2.0]) {
          await check(preset, scale);
        }
      }
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(boldText: true);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      await check(FormFactorPreset.phonePortrait, 1);
    },
  );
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

/// The middle of the top edge of [f].
Offset _topCenter(WidgetTester tester, Finder f) {
  final rect = tester.getRect(f);
  return Offset(rect.center.dx, rect.top);
}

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

/// The golden's specimen, in blocks that a wide window lays side by side:
///
/// - M: the three styles, plain and with danger, each at rest with an icon,
///   disabled, busy with an icon and busy without one;
/// - L and S: the three styles at rest, then with danger, then a disabled, a
///   busy tonal and a busy filled button; and at S a busy one that holds still;
/// - the icon buttons: the four styles, a toggle that is on, a dot, danger and
///   disabled.
///
/// The first button takes focus as it builds, which only a TV shows: white,
/// ×1.1, with no ring.
class _ButtonSpecimen extends StatelessWidget {
  const _ButtonSpecimen();

  static Widget _row(List<Widget> children) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      for (var i = 0; i < children.length; i++) ...[
        if (i > 0) const SizedBox(width: 8),
        children[i],
      ],
    ],
  );

  static Widget _block(List<Widget> rows) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.start,
    spacing: 8,
    children: rows,
  );

  @override
  Widget build(BuildContext context) {
    // At rest with an icon, disabled, busy with an icon, busy without one.
    Widget states(
      NfButtonStyle style, {
      bool danger = false,
      bool focus = false,
    }) => _row([
      NfButton(
        label: 'Save',
        onPressed: () {},
        style: style,
        danger: danger,
        icon: NfIcons.download,
        autofocus: focus,
      ),
      NfButton(label: 'Save', onPressed: null, style: style, danger: danger),
      NfButton(
        label: 'Save',
        onPressed: () {},
        style: style,
        danger: danger,
        icon: NfIcons.download,
        busy: true,
      ),
      NfButton(
        label: 'Save',
        onPressed: () {},
        style: style,
        danger: danger,
        busy: true,
      ),
    ]);
    // The three styles at a size: at rest, with danger, then disabled and busy.
    Widget styles(NfButtonSize size, {bool danger = false}) => _row([
      for (final style in NfButtonStyle.values)
        NfButton(
          label: 'Save',
          onPressed: () {},
          style: style,
          size: size,
          danger: danger,
          icon: style == NfButtonStyle.text ? null : NfIcons.download,
        ),
    ]);
    Widget more(NfButtonSize size) => _row([
      NfButton(label: 'Save', onPressed: null, size: size),
      NfButton(
        label: 'Save',
        onPressed: () {},
        size: size,
        icon: NfIcons.download,
        busy: true,
      ),
      NfButton(
        label: 'Save',
        onPressed: () {},
        style: NfButtonStyle.filled,
        size: size,
        busy: true,
      ),
    ]);
    // Busy with no spinner (plan 3I, Task 3I-6).
    Widget still(NfButtonSize size) => NfButton(
      label: 'Save',
      onPressed: () {},
      size: size,
      busy: true,
      spins: false,
    );
    NfIconButton iconButton(
      IconData icon, {
      NfIconButtonStyle style = NfIconButtonStyle.ghost,
      NfButtonSize size = NfButtonSize.m,
      bool? on,
      bool danger = false,
      bool dot = false,
      bool disabled = false,
    }) => NfIconButton(
      icon: icon,
      selectedIcon: on == null ? null : NfIcons.bookmarked,
      selected: on ?? false,
      tooltip: 'Icon',
      onPressed: disabled ? null : () {},
      style: style,
      size: size,
      danger: danger,
      dot: dot,
    );
    return Padding(
      padding: const EdgeInsets.all(12),
      child: Wrap(
        spacing: 16,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.start,
        children: [
          _block([
            states(NfButtonStyle.filled, focus: true),
            states(NfButtonStyle.tonal),
            states(NfButtonStyle.text),
          ]),
          _block([
            states(NfButtonStyle.filled, danger: true),
            states(NfButtonStyle.tonal, danger: true),
            states(NfButtonStyle.text, danger: true),
          ]),
          for (final size in [NfButtonSize.l, NfButtonSize.s])
            _block([
              styles(size),
              styles(size, danger: true),
              more(size),
              if (size == NfButtonSize.s) _row([still(size)]),
            ]),
          _block([
            _row([
              // The filled one stands in the next row, where a phone has room.
              for (final style in NfIconButtonStyle.values)
                if (style != NfIconButtonStyle.filled)
                  iconButton(NfIcons.search, style: style),
            ]),
            _row([
              iconButton(
                NfIcons.bookmark,
                style: NfIconButtonStyle.tonal,
                size: NfButtonSize.l,
                on: true,
              ),
              iconButton(NfIcons.trash, danger: true),
              iconButton(
                NfIcons.settings,
                style: NfIconButtonStyle.floating,
                dot: true,
              ),
              iconButton(
                NfIcons.download,
                style: NfIconButtonStyle.tonal,
                disabled: true,
              ),
              iconButton(
                NfIcons.more,
                style: NfIconButtonStyle.quiet,
                size: NfButtonSize.s,
              ),
              iconButton(NfIcons.add, style: NfIconButtonStyle.filled),
            ]),
          ]),
        ],
      ),
    );
  }
}

/// After the first frame of [state]'s widget, sends a game controller's Y,
/// which steers and moves nothing, so focus shows off a TV as it does on one.
void _steerAfterFirstFrame(State<StatefulWidget> state) {
  WidgetsBinding.instance.addPostFrameCallback((_) {
    if (!state.mounted) return;
    HardwareKeyboard.instance
      ..handleKeyEvent(
        const KeyDownEvent(
          physicalKey: PhysicalKeyboardKey.gameButtonY,
          logicalKey: LogicalKeyboardKey.gameButtonY,
          timeStamp: Duration.zero,
        ),
      )
      ..handleKeyEvent(
        const KeyUpEvent(
          physicalKey: PhysicalKeyboardKey.gameButtonY,
          logicalKey: LogicalKeyboardKey.gameButtonY,
          timeStamp: Duration.zero,
        ),
      );
  });
}

/// The count golden's specimen (Ruling 3F-29): a button with a count, focused
/// and at rest.
///
/// - Filters with three, tonal with its icon: focused, then at rest;
/// - a filled one with 12, whose badge is drawn for white;
/// - a small text one with 120, whose badge says 99+.
///
/// The first takes focus as it builds. A TV shows it at once, white and
/// ×1.1, and every label reads on, " · " and its count. Off a TV a game
/// controller's Y after the first frame shows it, as a key does: the ring.
class _CountSpecimen extends StatefulWidget {
  const _CountSpecimen();

  @override
  State<_CountSpecimen> createState() => _CountSpecimenState();
}

class _CountSpecimenState extends State<_CountSpecimen> {
  @override
  void initState() {
    super.initState();
    _steerAfterFirstFrame(this);
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(12),
    child: Wrap(
      spacing: 16,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        NfButton(
          label: 'Filters',
          onPressed: () {},
          icon: NfIcons.filter,
          count: 3,
          autofocus: true,
        ),
        NfButton(
          label: 'Filters',
          onPressed: () {},
          icon: NfIcons.filter,
          count: 3,
        ),
        NfButton(
          label: 'Filters',
          onPressed: () {},
          style: NfButtonStyle.filled,
          count: 12,
        ),
        NfButton(
          label: 'Filters',
          onPressed: () {},
          style: NfButtonStyle.text,
          size: NfButtonSize.s,
          count: 120,
        ),
      ],
    ),
  );
}
