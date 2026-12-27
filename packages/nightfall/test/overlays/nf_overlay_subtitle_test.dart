import 'dart:async' show unawaited;

import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter/gestures.dart' show kPressTimeout;
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart'
    show
        DeviceClass,
        FormFactor,
        NfContext,
        NfTokens,
        OverlayIntent,
        OverlayKind;
import 'package:nightfall/src/kit/controls/nf_button.dart';
import 'package:nightfall/src/kit/icons/nf_icons.dart';
import 'package:nightfall/src/overlays/nf_adaptive.dart';
import 'package:nightfall/src/overlays/nf_menu.dart';
import 'package:nightfall/src/overlays/nf_overlay_route.dart';
import 'package:nightfall/src/overlays/nf_presenters.dart';
import 'package:nightfall/src/overlays/nf_surfaces.dart';
import 'package:sky_test/sky_test.dart';

import '../support/contrast.dart';
import '../support/kit_harness.dart';
import '../support/overlay_support.dart';
import '../support/probes.dart';

// Plan 3C, Task 3C-7 (Ruling 3C-23): the subtitle of the sheet, the dialog and
// the side sheet, the menu's header in a popover, and its rows' hints and
// shortcuts (R3-21, R3-37, R3-38, LIB-24).

/// A surface's title and subtitle (R3-21's picker).
const _surfaceTitle = 'Choose provider';
const _surfaceSubtitle = 'Home shows one provider at a time';

/// A menu's title and subtitle (R3-37's header).
const _title = 'Glass Harbor';
const _subtitle = 'S1 E4 · The Lighthouse';

/// The card menu of LIB-24: Enter is View details, a hint alone, and Delete
/// removes from the history.
const _hinted = [
  NfMenuAction(
    label: 'View details',
    value: 1,
    icon: NfIcons.info,
    hint: 'Enter',
  ),
  NfMenuAction(
    label: 'Remove from history',
    value: 2,
    icon: NfIcons.trash,
    danger: true,
    hint: 'Del',
    shortcut: SingleActivator(LogicalKeyboardKey.delete),
  ),
];

/// Probe H2's menu (Ruling 3C-53): a long hint on a current row with a glyph,
/// wider at 200 % than the popover leaves it.
const _longHint = [
  NfMenuAction(
    label: 'Remove this title from the history of this device',
    value: 1,
    icon: NfIcons.trash,
    current: true,
    hint: 'Ctrl+Shift+Delete',
  ),
  NfMenuAction(label: 'Play', value: 2),
];

/// A content of one box, `content`, for a test to measure the room above.
Widget content(BuildContext _) =>
    const SizedBox(key: ValueKey('content'), height: 40);

/// The box of [content].
Rect contentRect(WidgetTester tester) =>
    tester.getRect(find.byKey(const ValueKey('content')));

/// The glyph [icon] of the row that says [label].
Finder glyph(String label, IconData icon) =>
    find.descendant(of: row(label), matching: find.byIcon(icon));

/// The text [text] inside the popover.
Finder inPopover(String text) => find.descendant(
  of: find.byType(NfPopoverSurface),
  matching: find.text(text),
);

/// The style of the text [text], as its widget has it.
TextStyle styleOf(WidgetTester tester, String text) =>
    tester.widget<Text>(find.text(text)).style!;

/// The tokens the text [text] is drawn with.
NfTokens tokensAt(WidgetTester tester, String text) =>
    tester.element(find.text(text)).nf;

/// The subtitle the surface of [kind] was handed; null for a popover and a full
/// screen, which take none.
String? subtitleOf(WidgetTester tester, OverlayKind kind) => switch (kind) {
  OverlayKind.bottomSheet =>
    tester.widget<NfSheetSurface>(find.byType(NfSheetSurface)).subtitle,
  OverlayKind.dialog560 =>
    tester.widget<NfDialogSurface>(find.byType(NfDialogSurface)).subtitle,
  OverlayKind.sideSheet400 =>
    tester.widget<NfSideSheetSurface>(find.byType(NfSideSheetSurface)).subtitle,
  OverlayKind.tvPanel720 =>
    tester.widget<NfTvPanelSurface>(find.byType(NfTvPanelSurface)).subtitle,
  OverlayKind.popover || OverlayKind.fullScreen => null,
};

/// The pick of a menu, read without waiting for it: [done] once the menu's
/// future has completed, with [value]. A test that awaited the future would
/// hang on a menu that never closes, where it should fail.
class Picked {
  Picked(Future<int?> future) {
    unawaited(
      future.then((picked) {
        value = picked;
        done = true;
      }),
    );
  }

  int? value;

  bool done = false;
}

/// Opens the menu [actions] on a desktop with a key, as `openWith` does, and
/// gives its pick.
Future<Picked> openMenu(
  WidgetTester tester,
  List<NfMenuAction<int>> actions, {
  FormFactorPreset preset = FormFactorPreset.desktop,
  TextDirection direction = TextDirection.ltr,
  String? title,
  String? subtitle,
}) async {
  late Picked picked;
  await openWith(
    tester,
    (c) => picked = Picked(
      showNfMenu<int>(c, actions: actions, title: title, subtitle: subtitle),
    ),
    preset: preset,
    direction: direction,
  );
  return picked;
}

void main() {
  testWidgets(
    'a sheet, a dialog and a side sheet draw the subtitle under the title in body text-2, as the TV panel does',
    (tester) async {
      for (final (preset, surface, open, size)
          in <(FormFactorPreset, Type, void Function(BuildContext), double)>[
            (
              FormFactorPreset.phonePortrait,
              NfSheetSurface,
              (c) => showNfSheet<void>(
                c,
                title: _surfaceTitle,
                subtitle: _surfaceSubtitle,
                builder: content,
              ),
              15,
            ),
            (
              FormFactorPreset.desktop,
              NfDialogSurface,
              (c) => showNfDialog<void>(
                c,
                title: _surfaceTitle,
                subtitle: _surfaceSubtitle,
                builder: content,
              ),
              16,
            ),
            (
              FormFactorPreset.desktop,
              NfSideSheetSurface,
              (c) => showNfSideSheet<void>(
                c,
                title: _surfaceTitle,
                subtitle: _surfaceSubtitle,
                builder: content,
              ),
              16,
            ),
            // A TV's dialog keeps 12 dp under a title alone, and has 16 under
            // a subtitle too.
            (
              FormFactorPreset.tv,
              NfDialogSurface,
              (c) => showNfDialog<void>(
                c,
                title: _surfaceTitle,
                subtitle: _surfaceSubtitle,
                builder: content,
              ),
              12,
            ),
            (
              FormFactorPreset.tv,
              NfTvPanelSurface,
              (c) => showNfTvPanel<void>(
                c,
                title: _surfaceTitle,
                subtitle: _surfaceSubtitle,
                builder: content,
              ),
              12,
            ),
          ]) {
        await openWith(tester, open, preset: preset);
        final reason = '$surface';
        expect(
          find.descendant(
            of: find.byType(surface),
            matching: find.text(_surfaceSubtitle),
          ),
          findsOneWidget,
          reason: reason,
        );
        // The body style of the device, in text-2.
        final tokens = tokensAt(tester, _surfaceSubtitle);
        final style = styleOf(tester, _surfaceSubtitle);
        expect(
          style,
          tokens.typography.body.copyWith(color: tokens.colors.text2),
          reason: reason,
        );
        expect(
          [style.fontSize, style.fontWeight],
          [size, FontWeight.w400],
          reason: reason,
        );
        expectColor(style.color!, 0xFFABABAB, reason: reason);
        // Right under the title, at its start, and 16 dp above the content.
        final title = tester.getRect(find.text(_surfaceTitle));
        final subtitle = tester.getRect(find.text(_surfaceSubtitle));
        expect(subtitle.top, title.bottom, reason: reason);
        expect(subtitle.left, title.left, reason: reason);
        expect(contentRect(tester).top - subtitle.bottom, 16, reason: reason);
      }
    },
  );

  testWidgets(
    'showNfAdaptive hands its subtitle to the surface it picks on phonePortrait, tabletLandscape, desktop and tv',
    (tester) async {
      for (final preset in [
        FormFactorPreset.phonePortrait,
        FormFactorPreset.tabletLandscape,
        FormFactorPreset.desktop,
        FormFactorPreset.tv,
      ]) {
        for (final intent in OverlayIntent.values) {
          late OverlayKind kind;
          await openWith(tester, (c) {
            kind = FormFactor.of(c).overlayFor(intent);
            unawaited(
              showNfAdaptive<void>(
                c,
                intent: intent,
                title: _surfaceTitle,
                subtitle: _surfaceSubtitle,
                builder: content,
              ),
            );
          }, preset: preset);
          final reason = '${preset.name} ${intent.name}: ${kind.name}';
          // A popover and a full screen draw none.
          final draws =
              kind != OverlayKind.popover && kind != OverlayKind.fullScreen;
          expect(
            subtitleOf(tester, kind),
            draws ? _surfaceSubtitle : isNull,
            reason: reason,
          );
          expect(
            find.text(_surfaceSubtitle),
            draws ? findsOneWidget : findsNothing,
            reason: reason,
          );
          if (draws) {
            expect(
              tester.getTopLeft(find.text(_surfaceSubtitle)).dy,
              tester.getBottomLeft(find.text(_surfaceTitle)).dy,
              reason: reason,
            );
          }
        }
      }
    },
  );

  testWidgets(
    'a menu sheet and a TV menu panel draw the subtitle under the title',
    (tester) async {
      for (final (preset, surface, titleStart) in [
        (FormFactorPreset.phonePortrait, NfSheetSurface, 20.0),
        (FormFactorPreset.tv, NfTvPanelSurface, 24.0),
      ]) {
        await openMenu(
          tester,
          _hinted,
          preset: preset,
          title: _title,
          subtitle: _subtitle,
        );
        final reason = '$surface';
        expect(find.byType(surface), findsOneWidget, reason: reason);
        expect(
          subtitleOf(tester, switch (surface) {
            NfSheetSurface => OverlayKind.bottomSheet,
            _ => OverlayKind.tvPanel720,
          }),
          _subtitle,
          reason: reason,
        );
        final tokens = tokensAt(tester, _subtitle);
        expect(
          styleOf(tester, _subtitle),
          tokens.typography.body.copyWith(color: tokens.colors.text2),
          reason: reason,
        );
        final edge = tester.getRect(find.byType(surface)).left;
        final title = tester.getRect(find.text(_title));
        final subtitle = tester.getRect(find.text(_subtitle));
        expect(subtitle.top, title.bottom, reason: reason);
        // Both keep to the padding while the rows bleed into it (1C Ruling
        // 128).
        expect(
          [title.left - edge, subtitle.left - edge],
          [titleStart, titleStart],
          reason: reason,
        );
        expect(
          tester.getRect(row('View details')).left - edge,
          lessThan(titleStart),
          reason: reason,
        );
        expect(
          tester.getTopLeft(row('View details')).dy - subtitle.bottom,
          16,
          reason: reason,
        );
      }
    },
  );

  testWidgets(
    'a menu popover with a subtitle draws the title and the subtitle as a header above its rows; with a title alone it draws nothing, and the title still names it',
    (tester) async {
      await withSemantics(tester, () async {
        await openMenu(tester, _hinted, title: _title, subtitle: _subtitle);
        expect(inPopover(_title), findsOneWidget);
        expect(inPopover(_subtitle), findsOneWidget);
        final popover = tester.getRect(find.byType(NfPopoverSurface));
        final title = tester.getRect(find.text(_title));
        final subtitle = tester.getRect(find.text(_subtitle));
        final first = tester.getRect(row('View details'));
        // The title, the subtitle under it, then the rows; padded as a row is,
        // 8 dp above and below, at the rows' inset, so the header starts where
        // the rows' glyphs do.
        expect(title.top, popover.top + 6 + 8);
        expect(subtitle.top, title.bottom);
        expect(first.top, subtitle.bottom + 8);
        expect(title.left, popover.left + 6 + 12);
        expect(subtitle.left, title.left);
        expect(
          tester.getRect(glyph('View details', NfIcons.info)).left,
          title.left,
        );
        // The menu sheet's header: the title in the medium title style and the
        // subtitle in the body style, in text-2 (R3-38: R3-37's header).
        final tokens = tokensAt(tester, _subtitle);
        expect(
          styleOf(tester, _title),
          tokens.typography.titleM.copyWith(color: tokens.colors.text1),
        );
        expect(
          styleOf(tester, _subtitle),
          tokens.typography.body.copyWith(color: tokens.colors.text2),
        );
        // The title names the popover, and is said once (1C Rulings 125 and
        // 158): no other node says it, alone or with the subtitle.
        expect(
          tester.getSemantics(find.byType(NfPopoverSurface)),
          isSemantics(scopesRoute: true, namesRoute: true, label: _title),
        );
        expect(nodesWhere(tester, (label) => label.contains(_title)), 1);

        // A title alone: nothing above the rows, and it still names it.
        await openMenu(tester, _hinted, title: _title);
        expect(find.text(_title), findsNothing);
        expect(
          tester.getTopLeft(row('View details')).dy,
          tester.getTopLeft(find.byType(NfPopoverSurface)).dy + 6,
        );
        expect(
          tester.getSemantics(find.byType(NfPopoverSurface)),
          isSemantics(scopesRoute: true, namesRoute: true, label: _title),
        );
      });
    },
  );

  testWidgets(
    'a hint shows at the end of its row in a popover, and in neither a sheet nor a panel',
    (tester) async {
      await openMenu(tester, _hinted);
      // Remove from history, its glyph and its hint do not fit 248 at a
      // desktop's body size: the card menu is the wide popover.
      expect(tester.getSize(find.byType(NfPopoverSurface)).width, 300);
      // The menu opened by a key: focus shows on the first row, under its
      // focus layer.
      expect(focusedStopId(), 'menu.0');
      for (final (label, hint, focused) in [
        ('View details', 'Enter', true),
        ('Remove from history', 'Del', false),
      ]) {
        final found = find.descendant(
          of: row(label),
          matching: find.text(hint),
        );
        expect(found, findsOneWidget, reason: hint);
        final box = tester.getRect(row(label));
        final at = tester.getRect(found);
        // At the end, the row's inset in from it, and the row's gap after the
        // label.
        expect(box.right - at.right, 12, reason: hint);
        expect(
          at.left - tester.getRect(find.text(label)).right,
          12,
          reason: hint,
        );
        // In caption, whatever the row's own colour: text-3 at rest, and
        // text-2 under the focused row's layer (Ruling 3C-67).
        final tokens = tokensAt(tester, hint);
        final style = styleOf(tester, hint);
        expect(
          style,
          tokens.typography.caption.copyWith(
            color: focused ? tokens.colors.text2 : tokens.colors.text3,
          ),
          reason: hint,
        );
        expect(style.fontSize, 13, reason: hint);
        expectColor(
          style.color!,
          focused ? 0xFFABABAB : 0xFF808080,
          reason: hint,
        );
      }
      for (final preset in [
        FormFactorPreset.phonePortrait,
        FormFactorPreset.tv,
      ]) {
        await openMenu(tester, _hinted, preset: preset);
        expect(find.text('View details'), findsOneWidget, reason: preset.name);
        expect(find.text('Enter'), findsNothing, reason: preset.name);
        expect(find.text('Del'), findsNothing, reason: preset.name);
      }
    },
  );

  testWidgets(
    'a popover whose label fits 248 dp alone, but not with its hint, is 300 dp wide',
    (tester) async {
      // What a label has at 248: the popover's 6 dp of padding on each side
      // and the row's 12 are not its.
      const room = 248.0 - 12 - 24;
      const sentence = 'Remove this title from the history of this device';
      final tokens = NfTokens.forDevice(DeviceClass.desktop);
      final label = tokens.typography.body.copyWith(
        fontWeight: FontWeight.w500,
      );
      final hint = textWidth('Del', tokens.typography.caption);
      // The longest label that fits alone, and the longest that would fit
      // beside the hint if the gap before the hint were not there.
      final alone = longestFit(sentence, (t) => textWidth(t, label) <= room);
      final gapless = longestFit(
        sentence,
        (t) => textWidth(t, label) + hint <= room,
      );
      expect(textWidth(alone, label) + 12 + hint, greaterThan(room));
      expect(textWidth(gapless, label) + 12 + hint, greaterThan(room));

      Future<double> width(
        NfMenuAction<int> action,
        FormFactorPreset preset,
      ) async {
        await openMenu(tester, [
          action,
          const NfMenuAction(label: 'Play', value: 2),
        ], preset: preset);
        return tester.getSize(find.byType(NfPopoverSurface)).width;
      }

      for (final preset in [
        FormFactorPreset.desktop,
        FormFactorPreset.tabletPortrait,
      ]) {
        final reason = preset.name;
        expect(
          await width(NfMenuAction(label: alone, value: 1), preset),
          248,
          reason: reason,
        );
        expect(
          await width(
            NfMenuAction(label: alone, value: 1, hint: 'Del'),
            preset,
          ),
          300,
          reason: '$reason: the hint',
        );
        expect(
          await width(
            NfMenuAction(label: gapless, value: 1, hint: 'Del'),
            preset,
          ),
          300,
          reason: '$reason: the gap before the hint',
        );
        expect(
          await width(
            const NfMenuAction(label: 'Play', value: 1, hint: 'Del'),
            preset,
          ),
          248,
          reason: '$reason: a short label and its hint',
        );
      }
    },
  );

  testWidgets(
    'Delete picks the action whose shortcut it is, once, however long it is held',
    (tester) async {
      late Picked picked;
      await pumpKit(
        tester,
        Builder(
          builder: (c) => NfButton(
            label: 'Open',
            stopId: 'opener',
            autofocus: true,
            onPressed: () =>
                picked = Picked(showNfMenu<int>(c, actions: _hinted)),
          ),
        ),
        preset: FormFactorPreset.desktop,
      );
      // Delete held from before the menu opened: its repeats pick nothing.
      await tester.sendKeyDownEvent(LogicalKeyboardKey.delete);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(find.byType(NfPopoverSurface), findsOneWidget);
      expect(focusedStopId(), 'menu.0');
      for (var i = 0; i < 3; i++) {
        await tester.sendKeyRepeatEvent(LogicalKeyboardKey.delete);
        await tester.pump(const Duration(milliseconds: 50));
      }
      await tester.sendKeyUpEvent(LogicalKeyboardKey.delete);
      await tester.pumpAndSettle();
      expect(
        [picked.done, find.byType(NfPopoverSurface).evaluate().length],
        [false, 1],
      );
      // Delete goes down: it picks Remove from history, though View details
      // has focus. Focus is back on the opener within the frame of the pick,
      // so the repeats after it go to the page and never reach the menu: the
      // key held as the menu opened, above, is what pins that a repeat picks
      // nothing.
      await tester.sendKeyDownEvent(LogicalKeyboardKey.delete);
      await tester.sendKeyRepeatEvent(LogicalKeyboardKey.delete);
      await tester.sendKeyRepeatEvent(LogicalKeyboardKey.delete);
      await tester.pump();
      for (var i = 0; i < 3; i++) {
        await tester.sendKeyRepeatEvent(LogicalKeyboardKey.delete);
        await tester.pump(const Duration(milliseconds: 50));
      }
      await tester.sendKeyUpEvent(LogicalKeyboardKey.delete);
      await tester.pumpAndSettle();
      expect([picked.done, picked.value], [true, 2]);
      expect(tester.takeException(), isNull);
      expect(find.byType(NfPopoverSurface), findsNothing);
      expect(find.widgetWithText(NfButton, 'Open'), findsOneWidget);
      expect(focusedStopId(), 'opener');
    },
  );

  testWidgets(
    "Backspace is Delete where Apple's keyboards name it so, and nowhere else",
    (tester) async {
      late Picked picked;
      await pumpKit(
        tester,
        Builder(
          builder: (c) => NfButton(
            label: 'Open',
            autofocus: true,
            onPressed: () =>
                picked = Picked(showNfMenu<int>(c, actions: _hinted)),
          ),
        ),
        preset: FormFactorPreset.desktop,
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      // With a modifier it is another shortcut, which this menu hasn't.
      await tester.sendKeyDownEvent(LogicalKeyboardKey.metaLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.backspace);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.metaLeft);
      await tester.pumpAndSettle();
      expect(picked.done, isFalse);
      await tester.sendKeyEvent(LogicalKeyboardKey.backspace);
      await tester.pumpAndSettle();
      final isApples = switch (defaultTargetPlatform) {
        TargetPlatform.macOS || TargetPlatform.iOS => true,
        _ => false,
      };
      expect(
        [picked.done, isApples ? picked.value : null],
        [isApples, isApples ? 2 : null],
      );
    },
    variant: TargetPlatformVariant.all(),
  );

  testWidgets('a shortcut that is an activation key asserts', (tester) async {
    late BuildContext context;
    await pumpKit(
      tester,
      Builder(
        builder: (c) {
          context = c;
          return const SizedBox.shrink();
        },
      ),
      preset: FormFactorPreset.desktop,
    );
    for (final shortcut in const [
      SingleActivator(LogicalKeyboardKey.select),
      SingleActivator(LogicalKeyboardKey.enter),
      SingleActivator(LogicalKeyboardKey.numpadEnter),
      SingleActivator(LogicalKeyboardKey.space),
      SingleActivator(LogicalKeyboardKey.gameButtonA),
      // Its trigger is what counts, whatever is held with it.
      SingleActivator(LogicalKeyboardKey.enter, control: true),
      SingleActivator(LogicalKeyboardKey.space, includeRepeats: false),
    ]) {
      // Not `throwsA`: it waits for a future that a menu that opened would
      // complete only when it closes.
      Object? mistake;
      try {
        unawaited(
          showNfMenu<int>(
            context,
            actions: [
              const NfMenuAction(label: 'Play', value: 1),
              NfMenuAction(label: 'View details', value: 2, shortcut: shortcut),
            ],
          ),
        );
      } catch (error) {
        mistake = error;
      }
      expect(
        mistake,
        isA<AssertionError>(),
        reason: shortcut.debugDescribeKeys(),
      );
    }
    // None of them opened a menu; Delete is no activation key, and its menu
    // opens.
    await tester.pumpAndSettle();
    expect(find.byType(NfPopoverSurface), findsNothing);
    unawaited(showNfMenu<int>(context, actions: _hinted));
    await tester.pumpAndSettle();
    expect(find.byType(NfPopoverSurface), findsOneWidget);
    // The rows bind them, and a list drawn without showNfMenu asserts too.
    await pumpKit(
      tester,
      const NfMenuList<int>(
        actions: [
          NfMenuAction(
            label: 'View details',
            value: 1,
            shortcut: SingleActivator(LogicalKeyboardKey.enter),
          ),
        ],
      ),
      preset: FormFactorPreset.desktop,
    );
    expect(tester.takeException(), isA<AssertionError>());
  });

  testWidgets(
    'a shortcut on Escape, an arrow or Tab asserts, as one on an activation key does: the menu already uses them (Ruling 3C-53)',
    (tester) async {
      late BuildContext context;
      await pumpKit(
        tester,
        Builder(
          builder: (c) {
            context = c;
            return const SizedBox.shrink();
          },
        ),
        preset: FormFactorPreset.desktop,
      );
      for (final shortcut in const [
        SingleActivator(LogicalKeyboardKey.escape),
        SingleActivator(LogicalKeyboardKey.arrowUp),
        SingleActivator(LogicalKeyboardKey.arrowDown),
        SingleActivator(LogicalKeyboardKey.arrowLeft),
        SingleActivator(LogicalKeyboardKey.arrowRight),
        SingleActivator(LogicalKeyboardKey.tab),
        // Shift+Tab moves focus back: its trigger is Tab all the same.
        SingleActivator(LogicalKeyboardKey.tab, shift: true),
      ]) {
        Object? mistake;
        try {
          unawaited(
            showNfMenu<int>(
              context,
              actions: [
                const NfMenuAction(label: 'Play', value: 1),
                NfMenuAction(label: 'Delete', value: 2, shortcut: shortcut),
              ],
            ),
          );
        } catch (error) {
          mistake = error;
        }
        expect(
          mistake,
          isA<AssertionError>(),
          reason: shortcut.debugDescribeKeys(),
        );
      }
      await tester.pumpAndSettle();
      expect(find.byType(NfPopoverSurface), findsNothing);
      // A list drawn without showNfMenu asserts too.
      await pumpKit(
        tester,
        const NfMenuList<int>(
          actions: [
            NfMenuAction(
              label: 'Delete',
              value: 1,
              shortcut: SingleActivator(LogicalKeyboardKey.escape),
            ),
          ],
        ),
        preset: FormFactorPreset.desktop,
      );
      expect(tester.takeException(), isA<AssertionError>());
    },
  );

  testWidgets(
    'two enabled actions on one shortcut assert, whatever their repeats say; a disabled one beside it, or the key with another modifier, does not (Ruling 3C-53)',
    (tester) async {
      late BuildContext context;
      await pumpKit(
        tester,
        Builder(
          builder: (c) {
            context = c;
            return const SizedBox.shrink();
          },
        ),
        preset: FormFactorPreset.desktop,
      );
      Object? mistakeOf(List<NfMenuAction<int>> actions) {
        Object? mistake;
        try {
          unawaited(showNfMenu<int>(context, actions: actions));
        } catch (error) {
          mistake = error;
        }
        return mistake;
      }

      // Two objects that are one shortcut: the same key and modifiers.
      expect(
        mistakeOf(const [
          NfMenuAction(
            label: 'Remove from history',
            value: 1,
            shortcut: SingleActivator(LogicalKeyboardKey.delete),
          ),
          NfMenuAction(
            label: 'Remove download',
            value: 2,
            shortcut: SingleActivator(
              LogicalKeyboardKey.delete,
              includeRepeats: false,
            ),
          ),
        ]),
        isA<AssertionError>(),
      );
      await tester.pumpAndSettle();
      expect(find.byType(NfPopoverSurface), findsNothing);
      expect(
        mistakeOf(const [
          NfMenuAction(
            label: 'Remove from history',
            value: 1,
            shortcut: SingleActivator(LogicalKeyboardKey.delete),
          ),
          NfMenuAction(
            label: 'Remove download',
            value: 2,
            enabled: false,
            shortcut: SingleActivator(LogicalKeyboardKey.delete),
          ),
          NfMenuAction(
            label: 'Remove everywhere',
            value: 3,
            shortcut: SingleActivator(LogicalKeyboardKey.delete, shift: true),
          ),
          // Alt and Meta tell shortcuts apart too (Ruling 3C-67, the parked
          // 3C-57 (b)).
          NfMenuAction(
            label: 'Remove from this device',
            value: 4,
            shortcut: SingleActivator(LogicalKeyboardKey.delete, alt: true),
          ),
          NfMenuAction(
            label: 'Remove from every device',
            value: 5,
            shortcut: SingleActivator(LogicalKeyboardKey.delete, meta: true),
          ),
        ]),
        isNull,
      );
      await tester.pumpAndSettle();
      expect(find.byType(NfPopoverSurface), findsOneWidget);
    },
  );

  testWidgets(
    'one key press that two enabled actions are bound to picks once, and leaves the page under the menu alone (Ruling 3C-53)',
    (tester) async {
      late BuildContext home;
      await pumpKit(
        tester,
        Builder(
          builder: (c) {
            home = c;
            return const Center(child: Text('Home'));
          },
        ),
        preset: FormFactorPreset.desktop,
      );
      // `showNfMenu` asserts against a menu like this in a debug build, and a
      // release build lets it be: so it is pushed here as `showNfMenu` pushes
      // a popover, past that assert.
      late Picked picked;
      var pageClosed = false;
      unawaited(
        Navigator.of(home)
            .push<Object?>(
              PageRouteBuilder<Object?>(
                pageBuilder: (page, _, _) => ColoredBox(
                  color: const Color(0xFF000000),
                  child: Center(
                    child: NfButton(
                      label: 'Open',
                      stopId: 'opener',
                      autofocus: true,
                      onPressed: () => picked = Picked(
                        Navigator.of(page, rootNavigator: true).push<int>(
                          NfOverlayRoute<int>(
                            kind: OverlayKind.popover,
                            builder: (_) => const NfMenuList<int>(
                              popover: true,
                              actions: [
                                NfMenuAction(label: 'Play', value: 1),
                                NfMenuAction(
                                  label: 'Remove from history',
                                  value: 2,
                                  shortcut: SingleActivator(
                                    LogicalKeyboardKey.delete,
                                  ),
                                ),
                                NfMenuAction(
                                  label: 'Remove download',
                                  value: 3,
                                  shortcut: SingleActivator(
                                    LogicalKeyboardKey.delete,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            )
            .then((_) => pageClosed = true),
      );
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(find.byType(NfPopoverSurface), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.delete);
      await tester.pumpAndSettle();
      // The first action's pick closed the menu, and the second's closed
      // nothing: the page it was opened from is still there.
      expect([picked.done, picked.value], [true, 2]);
      expect(tester.takeException(), isNull);
      expect(pageClosed, isFalse);
      expect(find.byType(NfPopoverSurface), findsNothing);
      expect(find.widgetWithText(NfButton, 'Open'), findsOneWidget);
      expect(focusedStopId(), 'opener');
    },
  );

  testWidgets(
    'a menu\'s rows sit right under its scroll view\'s node, with no node between, with shortcuts or without (Ruling 3C-53)',
    (tester) async {
      await withSemantics(tester, () async {
        for (final preset in [
          FormFactorPreset.desktop,
          FormFactorPreset.phonePortrait,
          FormFactorPreset.tv,
        ]) {
          for (final actions in const [
            _hinted,
            [
              NfMenuAction(label: 'Play', value: 1),
              NfMenuAction(label: 'Share', value: 2),
            ],
          ]) {
            await openMenu(tester, actions, preset: preset);
            for (final action in actions) {
              // The scroll view's node is the one with a scroll position.
              final parent = tester.getSemantics(row(action.label)).parent!;
              expect(
                parent.getSemanticsData().scrollPosition,
                isNotNull,
                reason: '${preset.name} ${action.label}',
              );
            }
          }
        }
      });
    },
  );

  testWidgets(
    'the hint sits at the left end of its row in RTL, and the header is start-aligned',
    (tester) async {
      await openMenu(
        tester,
        _hinted,
        direction: TextDirection.rtl,
        title: _title,
        subtitle: _subtitle,
      );
      final popover = tester.getRect(find.byType(NfPopoverSurface));
      final box = tester.getRect(row('Remove from history'));
      final hint = tester.getRect(find.text('Del'));
      // The end is the left: the hint is there, and the label to its right.
      expect(hint.left - box.left, 12);
      expect(
        tester.getRect(find.text('Remove from history')).left - hint.right,
        12,
      );
      // The start is the right: the header ends where the rows' glyphs do.
      final start = popover.right - 6 - 12;
      expect(tester.getRect(find.text(_title)).right, start);
      expect(tester.getRect(find.text(_subtitle)).right, start);
      expect(tester.getRect(glyph('View details', NfIcons.info)).right, start);
      // It hugs the start: the short title stops well short of the left.
      expect(
        tester.getRect(find.text(_title)).left,
        greaterThan(popover.left + 6 + 12),
      );
    },
  );

  testWidgets(
    'under Reduce Motion a sheet with a subtitle opens with a fade and no slide',
    (tester) async {
      await pumpKit(
        tester,
        Builder(
          builder: (c) => NfButton(
            label: 'Open',
            stopId: 'opener',
            autofocus: true,
            onPressed: () => unawaited(
              showNfSheet<void>(
                c,
                title: _surfaceTitle,
                subtitle: _surfaceSubtitle,
                builder: content,
              ),
            ),
          ),
        ),
        reduceMotion: true,
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      // Part way in, it is part faded and already where it ends, its subtitle
      // under its title.
      for (final step in [0, 80, 80]) {
        await tester.pump(Duration(milliseconds: step));
        final reason = '$step ms';
        expect(carried(tester, NfSheetSurface), Offset.zero, reason: reason);
        expect(find.text(_surfaceSubtitle), findsOneWidget, reason: reason);
        expect(
          tester.getTopLeft(find.text(_surfaceSubtitle)).dy,
          tester.getBottomLeft(find.text(_surfaceTitle)).dy,
          reason: reason,
        );
      }
      expect(
        above<FadeTransition>(tester, NfSheetSurface).opacity.value,
        inExclusiveRange(0.0, 1.0),
      );
      await tester.pumpAndSettle();
      expect(above<FadeTransition>(tester, NfSheetSurface).opacity.value, 1.0);
      expect(carried(tester, NfSheetSurface), Offset.zero);
    },
  );

  // The four surfaces with a title and a subtitle, and a popover menu with a
  // header and two hinted rows.
  kitGolden('nf_overlay_subtitle', () => const _SubtitleSpecimen());

  // Beyond the brief: what its prose states and its tests leave open.

  testWidgets(
    'the golden\'s specimen draws without an error on each of its presets, both ways',
    (tester) async {
      for (final preset in [
        FormFactorPreset.phonePortrait,
        FormFactorPreset.desktop,
        FormFactorPreset.tv,
      ]) {
        for (final direction in TextDirection.values) {
          await pumpSpecimen(
            tester,
            const _SubtitleSpecimen(),
            preset: preset,
            direction: direction,
          );
          final reason = '${preset.name} ${direction.name}';
          expect(tester.takeException(), isNull, reason: reason);
          expect(find.text(_subtitle), findsOneWidget, reason: reason);
          expect(find.text('Del'), findsOneWidget, reason: reason);
        }
      }
    },
  );

  testWidgets(
    'a subtitle with no title is drawn alone, 16 dp above the content',
    (tester) async {
      for (final (preset, open)
          in <(FormFactorPreset, void Function(BuildContext))>[
            (
              FormFactorPreset.phonePortrait,
              (c) => showNfSheet<void>(
                c,
                subtitle: _surfaceSubtitle,
                builder: content,
              ),
            ),
            (
              FormFactorPreset.desktop,
              (c) => showNfDialog<void>(
                c,
                subtitle: _surfaceSubtitle,
                builder: content,
              ),
            ),
            (
              FormFactorPreset.desktop,
              (c) => showNfSideSheet<void>(
                c,
                subtitle: _surfaceSubtitle,
                builder: content,
              ),
            ),
          ]) {
        await openWith(tester, open, preset: preset);
        expect(find.text(_surfaceSubtitle), findsOneWidget);
        expect(
          contentRect(tester).top -
              tester.getBottomLeft(find.text(_surfaceSubtitle)).dy,
          16,
          reason: preset.name,
        );
      }
    },
  );

  testWidgets(
    'a title alone keeps today\'s room under it: 12 dp in a sheet, 16 in a dialog and a side sheet, and 12 in a TV dialog',
    (tester) async {
      for (final (preset, gap, open)
          in <(FormFactorPreset, double, void Function(BuildContext))>[
            (
              FormFactorPreset.phonePortrait,
              12,
              (c) =>
                  showNfSheet<void>(c, title: _surfaceTitle, builder: content),
            ),
            (
              FormFactorPreset.desktop,
              16,
              (c) =>
                  showNfDialog<void>(c, title: _surfaceTitle, builder: content),
            ),
            (
              FormFactorPreset.tv,
              12,
              (c) =>
                  showNfDialog<void>(c, title: _surfaceTitle, builder: content),
            ),
            (
              FormFactorPreset.desktop,
              16,
              (c) => showNfSideSheet<void>(
                c,
                title: _surfaceTitle,
                builder: content,
              ),
            ),
          ]) {
        await openWith(tester, open, preset: preset);
        expect(
          contentRect(tester).top -
              tester.getBottomLeft(find.text(_surfaceTitle)).dy,
          gap,
          reason: preset.name,
        );
      }
    },
  );

  testWidgets(
    'a dialog\'s title and subtitle scroll with the content together when they would take more than half the room, and stay put while it holds them (1C Ruling 156)',
    (tester) async {
      Finder inScroll(String text) => find.descendant(
        of: find.descendant(
          of: find.byType(NfDialogSurface),
          matching: find.byType(SingleChildScrollView),
        ),
        matching: find.text(text),
      );
      const long =
          'Paste the address of the index of a repository, which ends in '
          'repo.json, and its extensions will show up here';
      // The title alone fits the room on a phone held sideways at 200 %; with
      // the long subtitle under it, the two would take more than half.
      await openWith(
        tester,
        (c) => showNfDialog<void>(c, title: 'Add repository', builder: content),
        preset: FormFactorPreset.phoneLandscape,
        textScale: 2.0,
      );
      expect(inScroll('Add repository'), findsNothing);
      await openWith(
        tester,
        (c) => showNfDialog<void>(
          c,
          title: 'Add repository',
          subtitle: long,
          builder: content,
        ),
        preset: FormFactorPreset.phoneLandscape,
        textScale: 2.0,
      );
      expect(tester.takeException(), isNull);
      expect(inScroll('Add repository'), findsOneWidget);
      expect(inScroll(long), findsOneWidget);
      // Where the room holds them, both stay put.
      await openWith(
        tester,
        (c) => showNfDialog<void>(
          c,
          title: 'Add repository',
          subtitle: long,
          builder: content,
        ),
        preset: FormFactorPreset.desktop,
      );
      expect(inScroll('Add repository'), findsNothing);
      expect(inScroll(long), findsNothing);
      expect(find.text(long), findsOneWidget);
    },
  );

  testWidgets(
    'a shortcut picks in a sheet and a TV panel too, and only with the modifiers it names; it comes before a typed letter, and a disabled action\'s picks nothing',
    (tester) async {
      for (final preset in [
        FormFactorPreset.phonePortrait,
        FormFactorPreset.tv,
      ]) {
        final picked = await openMenu(tester, _hinted, preset: preset);
        await tester.sendKeyEvent(LogicalKeyboardKey.delete);
        await tester.pumpAndSettle();
        expect([picked.done, picked.value], [true, 2], reason: preset.name);
      }
      const menu = [
        NfMenuAction(label: 'Play', value: 1),
        NfMenuAction(
          label: 'Rename',
          value: 2,
          shortcut: SingleActivator(LogicalKeyboardKey.keyR, control: true),
        ),
        NfMenuAction(label: 'Report', value: 3),
        NfMenuAction(
          label: 'Download',
          value: 4,
          enabled: false,
          shortcut: SingleActivator(LogicalKeyboardKey.keyD),
        ),
        NfMenuAction(
          label: 'Share',
          value: 5,
          shortcut: SingleActivator(LogicalKeyboardKey.keyP, shift: true),
        ),
      ];
      var picked = await openMenu(tester, menu);
      // R alone is a typed letter: it moves to Rename, and picks nothing.
      await tester.sendKeyEvent(LogicalKeyboardKey.keyR);
      await tester.pump();
      expect([focusedStopId(), picked.done], ['menu.1', false]);
      // D is the disabled action's: nothing.
      await tester.sendKeyEvent(LogicalKeyboardKey.keyD);
      await tester.pump();
      expect(
        [find.byType(NfPopoverSurface).evaluate().length, picked.done],
        [1, false],
      );
      // Shift+P is Share's, before the letter P that would move to Play.
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyP);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await tester.pumpAndSettle();
      expect([picked.done, picked.value], [true, 5]);
      // Ctrl+R is Rename's.
      picked = await openMenu(tester, menu);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyR);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pumpAndSettle();
      expect([picked.done, picked.value], [true, 2]);
      // Alt+X is Copy's and Meta+X is Cut's, each with its own modifier
      // alone: X alone, Ctrl+X, and Alt and Meta together pick nothing.
      const keyed = [
        NfMenuAction(label: 'Play', value: 1),
        NfMenuAction(
          label: 'Copy',
          value: 2,
          shortcut: SingleActivator(LogicalKeyboardKey.keyX, alt: true),
        ),
        NfMenuAction(
          label: 'Cut',
          value: 3,
          shortcut: SingleActivator(LogicalKeyboardKey.keyX, meta: true),
        ),
      ];
      Future<void> x({List<LogicalKeyboardKey> held = const []}) async {
        for (final key in held) {
          await tester.sendKeyDownEvent(key);
        }
        await tester.sendKeyEvent(LogicalKeyboardKey.keyX);
        for (final key in held.reversed) {
          await tester.sendKeyUpEvent(key);
        }
        await tester.pumpAndSettle();
      }

      picked = await openMenu(tester, keyed);
      for (final held in const [
        <LogicalKeyboardKey>[],
        [LogicalKeyboardKey.controlLeft],
        [LogicalKeyboardKey.altLeft, LogicalKeyboardKey.metaLeft],
      ]) {
        await x(held: held);
        expect(picked.done, isFalse, reason: '$held');
      }
      await x(held: const [LogicalKeyboardKey.altLeft]);
      expect([picked.done, picked.value], [true, 2]);
      picked = await openMenu(tester, keyed);
      await x(held: const [LogicalKeyboardKey.metaLeft]);
      expect([picked.done, picked.value], [true, 3]);
    },
  );

  testWidgets(
    'a hint is not read: a row is named by its label alone, and the header\'s subtitle is read once',
    (tester) async {
      await withSemantics(tester, () async {
        await openMenu(tester, _hinted, title: _title, subtitle: _subtitle);
        for (final label in ['View details', 'Remove from history']) {
          expect(
            tester.getSemantics(row(label)),
            isSemantics(label: label, isButton: true),
            reason: label,
          );
        }
        expect(nodesWhere(tester, (label) => label.contains('Del')), 0);
        expect(nodesWhere(tester, (label) => label.contains('Enter')), 0);
        // The subtitle is a node of its own, which says it and nothing else.
        expect(nodesWhere(tester, (label) => label == _subtitle), 1);
      });
    },
  );

  testWidgets(
    'a hint ends its row, after the current row\'s check, so the hints of a menu line up at its end; on the current row\'s tint it is text-2 (Ruling 3C-53)',
    (tester) async {
      await openMenu(tester, const [
        NfMenuAction(label: 'Small', value: 1, current: true, hint: '1'),
        NfMenuAction(label: 'Large', value: 2, hint: '2'),
      ]);
      final small = tester.getRect(row('Small'));
      final one = tester.getRect(find.text('1'));
      final two = tester.getRect(find.text('2'));
      expect(
        one.left - tester.getRect(glyph('Small', NfIcons.check)).right,
        12,
      );
      expect(small.right - one.right, 12);
      expect(two.right, one.right);
      // Text-3 on the tint would fall short of 4.5:1 (1C Ruling 29); every
      // other hint keeps text-3.
      expectColor(styleOf(tester, '1').color!, 0xFFABABAB);
      expectColor(styleOf(tester, '2').color!, 0xFF808080);
    },
  );

  // Ruling 3C-67 (the parked 3C-57 (c)): text-3 holds 4.5:1 on the popover's
  // plain surface alone (4.82:1). As `contrastRatio` computes them, it
  // measures 4.01:1 under the hover layer and 3.79:1 under the focus and
  // press layers (4.03 and 3.78 with the layers rounded to 8-bit colours),
  // short of WCAG 1.4.3's 4.5. So a hint is text-2 under each of them (6.90
  // and 6.51:1), as on the current row's tint.
  testWidgets(
    'a hint is text-2 under the hover, focus and press layers, where it holds 4.5:1 and text-3 would not, and text-3 at rest',
    (tester) async {
      await openMenu(tester, const [
        NfMenuAction(label: 'Small', value: 1, hint: '1'),
        NfMenuAction(label: 'Large', value: 2, hint: '2'),
      ]);
      final tokens = tokensAt(tester, '1');
      final colors = tokens.colors;
      final layers = tokens.states;
      final surface = surfaceColor(tester, find.byType(NfPopoverSurface))!;
      expect(surface, colors.sheet);
      // The surface under a layer of the row's content colour, text-1.
      Color under(double alpha) =>
          Color.alphaBlend(colors.text1.withValues(alpha: alpha), surface);
      void expectHint(String hint, {required double? layer, String? why}) {
        final color = styleOf(tester, hint).color!;
        final behind = layer == null ? surface : under(layer);
        expect(color, layer == null ? colors.text3 : colors.text2, reason: why);
        expect(
          contrastRatio(color, behind),
          greaterThanOrEqualTo(4.5),
          reason: why,
        );
        if (layer != null) {
          expect(
            contrastRatio(colors.text3, behind),
            lessThan(4.5),
            reason: '$why: text-3 there',
          );
        }
      }

      // Opened by a key: the first row shows focus, under its focus layer,
      // and the second rests on the plain surface.
      expect(focusedStopId(), 'menu.0');
      expectHint('1', layer: layers.focus, why: 'focus');
      expectHint('2', layer: null, why: 'at rest');
      // A finger held on the second row: its press layer. A pointer hides
      // focus, so the first row rests again.
      final finger = await tester.startGesture(tester.getCenter(row('Large')));
      await tester.pump(kPressTimeout);
      await tester.pumpAndSettle();
      expectHint('2', layer: layers.pressed, why: 'pressed');
      expectHint('1', layer: null, why: 'focus hidden');
      await finger.cancel();
      await tester.pumpAndSettle();
      expectHint('2', layer: null, why: 'let go');
      // The mouse over the second row: its hover layer.
      await hover(tester, row('Large'));
      await tester.pumpAndSettle();
      expectHint('2', layer: layers.hover, why: 'hovered');
    },
  );

  testWidgets(
    'a hint takes its row\'s state: white at 38 % on a disabled row, and on-white 3 on the white of a focused TV row',
    (tester) async {
      await openMenu(tester, const [
        NfMenuAction(label: 'Play', value: 1),
        NfMenuAction(label: 'Download', value: 2, enabled: false, hint: 'D'),
      ]);
      expectColor(styleOf(tester, 'D').color!, 0x61F5F5F5);
      // A row drawn on a TV with a hint, focused: TV focus shows from launch.
      await pumpKit(
        tester,
        Center(
          child: SizedBox(
            width: 300,
            child: NfMenuRow(
              label: 'Remove from history',
              hint: 'Del',
              popover: true,
              autofocus: true,
              stopId: 'row',
              onPressed: () {},
            ),
          ),
        ),
        preset: FormFactorPreset.tv,
      );
      await tester.pump();
      expect(focusedStopId(), 'row');
      expectColor(styleOf(tester, 'Del').color!, 0xFF5C5C5C);
    },
  );

  testWidgets(
    'no overflow at 200 % with a subtitle in a sheet, a dialog and a side sheet, in a hinted popover menu with a header, or with a long hint on a current row',
    (tester) async {
      const long =
          'Home shows one provider at a time, and you can change it here';
      for (final (preset, open, shown)
          in <(FormFactorPreset, void Function(BuildContext), String)>[
            (
              FormFactorPreset.phonePortrait,
              (c) => showNfSheet<void>(
                c,
                title: _surfaceTitle,
                subtitle: long,
                builder: content,
              ),
              long,
            ),
            (
              FormFactorPreset.phoneLandscape,
              (c) => showNfSheet<void>(
                c,
                title: _surfaceTitle,
                subtitle: long,
                builder: content,
              ),
              long,
            ),
            (
              FormFactorPreset.desktop,
              (c) => showNfDialog<void>(
                c,
                title: _surfaceTitle,
                subtitle: long,
                builder: content,
              ),
              long,
            ),
            (
              FormFactorPreset.desktop,
              (c) => showNfSideSheet<void>(
                c,
                title: _surfaceTitle,
                subtitle: long,
                builder: content,
              ),
              long,
            ),
            (
              FormFactorPreset.desktop,
              (c) => showNfMenu<int>(
                c,
                actions: _hinted,
                title: _title,
                subtitle: long,
              ),
              long,
            ),
            (
              FormFactorPreset.tabletPortrait,
              (c) => showNfMenu<int>(
                c,
                actions: _hinted,
                title: _title,
                subtitle: long,
              ),
              long,
            ),
            // Probe H2 (Ruling 3C-53): a long hint on a current row with a
            // glyph, in the wide popover.
            (
              FormFactorPreset.desktop,
              (c) => showNfMenu<int>(c, actions: _longHint),
              'Ctrl+Shift+Delete',
            ),
          ]) {
        await openWith(tester, open, preset: preset, textScale: 2.0);
        final reason = '${preset.name}: $shown';
        expect(tester.takeException(), isNull, reason: reason);
        expect(find.text(shown), findsOneWidget, reason: reason);
      }
    },
  );

  testWidgets(
    'a hint never takes the room of its label\'s longest word: a long one is cut short with an ellipsis, and a short one stays whole (Ruling 3C-53)',
    (tester) async {
      const label = 'Remove this title from the history of this device';
      const hint = 'Ctrl+Shift+Delete';
      await openWith(
        tester,
        (c) => showNfMenu<int>(c, actions: _longHint),
        preset: FormFactorPreset.desktop,
        textScale: 2.0,
      );
      expect(tester.takeException(), isNull);
      final tokens = tokensAt(tester, label);
      final scaler = MediaQuery.textScalerOf(tester.element(find.text(label)));
      // How wide [text] is set whole in [style], or its longest word.
      double width(String text, TextStyle style, {bool word = false}) {
        final painter = TextPainter(
          text: TextSpan(text: text, style: style),
          textDirection: TextDirection.ltr,
          textScaler: scaler,
        )..layout();
        final width = word ? painter.minIntrinsicWidth : painter.width;
        painter.dispose();
        return width;
      }

      final text = tester.widget<Text>(find.text(hint));
      expect(
        [text.maxLines, text.softWrap, text.overflow],
        [1, false, TextOverflow.ellipsis],
      );
      // Still at the end of its row, and narrower than it is whole.
      final cut = tester.getRect(find.text(hint));
      expect(tester.getRect(row(label)).right - cut.right, 12);
      expect(cut.width, lessThan(width(hint, tokens.typography.caption)));
      // The label kept the room of its longest word, at the current row's 600.
      expect(
        tester.getSize(find.text(label)).width,
        greaterThanOrEqualTo(
          width(
            label,
            tokens.typography.body.copyWith(fontWeight: FontWeight.w600),
            word: true,
          ),
        ),
      );
      // LIB-24's short hint is whole at 200 % too.
      await openWith(
        tester,
        (c) => showNfMenu<int>(c, actions: _hinted),
        preset: FormFactorPreset.desktop,
        textScale: 2.0,
      );
      expect(
        tester.getSize(find.text('Del')).width,
        closeTo(width('Del', tokens.typography.caption), 0.01),
      );
    },
  );
}

/// The surfaces that draw a subtitle, with a title, a subtitle and two
/// buttons, each in a cell of its own with room for its shadow: a sheet at the
/// bottom, a dialog in the middle, a side sheet and a TV panel at the end
/// edge. Then a popover holding a menu's rows as `showNfMenu` sets them with a
/// header and the hints of LIB-24.
///
/// It draws surfaces and not routes, so it is static: no transition runs and
/// no scrim is drawn. The whole is scaled down to fit the window.
class _SubtitleSpecimen extends StatelessWidget {
  const _SubtitleSpecimen();

  static const double _cellWidth = 420;
  static const double _cellHeight = 340;
  static const double _room = 40;

  Widget _cell(Widget surface) => Padding(
    padding: const EdgeInsets.all(_room / 2),
    child: SizedBox(
      width: _cellWidth,
      height: _cellHeight,
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: Border.all(color: const Color(0x14FFFFFF)),
        ),
        child: surface,
      ),
    ),
  );

  /// Two buttons, stops of their own for each surface.
  Widget _buttons(String name) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      NfButton(label: 'One', stopId: '$name.one', onPressed: () {}),
      NfButton(label: 'Two', stopId: '$name.two', onPressed: () {}),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final sizes = context.nf.sizes;
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: SizedBox(
        width: 3 * (_cellWidth + _room),
        child: Wrap(
          children: [
            _cell(
              Align(
                alignment: Alignment.bottomCenter,
                child: NfSheetSurface(
                  title: _surfaceTitle,
                  subtitle: _surfaceSubtitle,
                  child: _buttons('sheet'),
                ),
              ),
            ),
            _cell(
              Center(
                child: NfDialogSurface(
                  title: 'Add repository',
                  subtitle: 'Paste the address of its index',
                  width: 380,
                  child: _buttons('dialog'),
                ),
              ),
            ),
            _cell(
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: NfSideSheetSurface(
                  title: 'Nimbus',
                  subtitle: 'Community Picks · 2.4.1',
                  child: _buttons('sideSheet'),
                ),
              ),
            ),
            _cell(
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: NfTvPanelSurface(
                  title: 'Search in',
                  subtitle: 'Pick a provider',
                  child: _buttons('tvPanel'),
                ),
              ),
            ),
            // The wide popover, as `showNfMenu` sizes this menu on a desktop:
            // Remove from history and its hint do not fit 248.
            _cell(
              Align(
                alignment: AlignmentDirectional.topStart,
                child: NfPopoverSurface(
                  title: _title,
                  width: sizes.menuWidthWide,
                  child: const NfMenuList<int>(
                    actions: _hinted,
                    popover: true,
                    title: _title,
                    subtitle: _subtitle,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
