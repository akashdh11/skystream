import 'dart:async' show unawaited;
import 'dart:math' as math;

import 'package:flutter/gestures.dart'
    show PointerDeviceKind, kSecondaryMouseButton;
import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart' show RenderClipRect, RenderParagraph;
import 'package:flutter/services.dart'
    show
        KeyDownEvent,
        KeyEvent,
        KeyRepeatEvent,
        KeyUpEvent,
        LogicalKeyboardKey,
        PhysicalKeyboardKey;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart'
    show
        DeviceClass,
        FocusEngine,
        FocusMemory,
        FormFactor,
        NfContext,
        NfFace,
        NfFaceLook,
        NfTheme,
        NfTokens,
        OverlayIntent,
        OverlayKind;
import 'package:nightfall/src/kit/controls/nf_button.dart';
import 'package:nightfall/src/kit/controls/nf_switch.dart';
import 'package:nightfall/src/kit/icons/nf_icons.dart';
import 'package:nightfall/src/kit/interaction/nf_interactive.dart';
import 'package:nightfall/src/overlays/nf_adaptive.dart';
import 'package:nightfall/src/overlays/nf_confirm.dart';
import 'package:nightfall/src/overlays/nf_menu.dart';
import 'package:nightfall/src/overlays/nf_overlay_route.dart';
import 'package:nightfall/src/overlays/nf_surfaces.dart';
import 'package:sky_test/sky_test.dart';

import '../support/kit_harness.dart';
import '../support/overlay_support.dart';
import '../support/probes.dart';

const actions = [
  NfMenuAction(label: 'View details', value: 1, icon: NfIcons.info),
  NfMenuAction(label: 'Mark watched', value: 2, current: true),
  NfMenuAction(
    label: 'Remove from history',
    value: 3,
    danger: true,
    icon: NfIcons.trash,
  ),
];

/// A menu of plain actions: none of them is the current one, so it is a list
/// of things to do and not a choice (1C Ruling 106).
const plainActions = [
  NfMenuAction(label: 'Play', value: 1),
  NfMenuAction(label: 'Rename', value: 2, enabled: false),
  NfMenuAction(label: 'Remove', value: 3),
  NfMenuAction(label: 'Report', value: 4),
  NfMenuAction(label: 'Share', value: 5),
];

/// The box a row paints.
BoxDecoration paintedBox(WidgetTester tester, String label) =>
    tester
            .widget<DecoratedBox>(
              find
                  .descendant(
                    of: row(label),
                    matching: find.byKey(const ValueKey('nf.surface')),
                  )
                  .first,
            )
            .decoration
        as BoxDecoration;

/// How the label [label] is painted.
TextStyle labelOf(WidgetTester tester, String label) =>
    tester.widget<Text>(find.text(label)).style!;

/// The glyphs of a row in the order they are drawn: its own, then its check.
List<Icon> glyphsOf(WidgetTester tester, String label) => tester
    .widgetList<Icon>(
      find.descendant(of: row(label), matching: find.byType(Icon)),
    )
    .toList();

/// Puts focus on the stop `menu.<index>`, the row that says [label], the way a
/// typed letter does: through the focus engine, and not through the node of the
/// ink well inside the row (1C Rulings 58 and 99). It says whether the stop took
/// focus.
///
/// Two frames pass: the first applies the change of focus, and the second
/// builds what the rows draw for it.
Future<bool> focusRow(WidgetTester tester, String label, int index) async {
  final context = tester.element(row(label));
  final focused = FocusEngine.of(context)
      .focusStop(FocusMemory.routeKeyOf(context), 'menu.$index');
  await tester.pump();
  await tester.pump();
  return focused;
}

/// How wide [text] is when a menu row sets its label on [device]: the body
/// style at [weight], [scale] times the size.
double labelWidth(
  String text, {
  DeviceClass device = DeviceClass.desktop,
  FontWeight weight = FontWeight.w500,
  double scale = 1.0,
}) => textWidth(
  text,
  NfTokens.forDevice(device).typography.body.copyWith(fontWeight: weight),
  textScaler: TextScaler.linear(scale),
);

/// Types [key] and lets the frames it asks for be drawn: the first applies the
/// move of focus, the second builds what the rows draw for it.
Future<void> type(WidgetTester tester, LogicalKeyboardKey key) async {
  await tester.sendKeyEvent(key);
  await tester.pump();
  await tester.pump();
}

/// Rows as the provider picker holds them, in a column [width] wide (plan 3E,
/// Ruling 3E-10): `Nimbus` with the caption `Orbit`, and `Lumen` with none. A
/// [captioned] label and [caption] replace `Nimbus` and `Orbit`. The captioned
/// row is enabled unless [enabled] is false, [selected] as given, and the stop
/// `nimbus`, focused as it builds when [autofocus].
Widget captionedRows({
  String captioned = 'Nimbus',
  String caption = 'Orbit',
  double width = 320,
  bool enabled = true,
  bool? selected,
  bool autofocus = false,
  bool focusableWhenOff = false,
}) => Center(
  child: SizedBox(
    width: width,
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        NfMenuRow(
          label: captioned,
          caption: caption,
          onPressed: enabled ? () {} : null,
          selected: selected,
          autofocus: autofocus,
          focusableWhenOff: focusableWhenOff,
          stopId: 'nimbus',
        ),
        NfMenuRow(label: 'Lumen', onPressed: () {}, stopId: 'lumen'),
      ],
    ),
  ),
);

/// What a screen reader reads, in the order it reads it.
List<String> reads(WidgetTester tester) => [
  for (final node in tester.semantics.simulatedAccessibilityTraversal())
    node.label,
];

/// Pumps a desktop page whose one control opens a menu of [list] at the
/// pointer, as a right click asks for it, and right-clicks the control. The menu
/// is open when this returns; it gives the menu's future and where the click
/// was.
Future<(Future<int?>, Offset)> openByRightClick(
  WidgetTester tester,
  List<NfMenuAction<int>> list,
) async {
  late Future<int?> picked;
  await pumpKit(
    tester,
    Builder(
      builder: (c) => Center(
        child: NfInteractive(
          kind: NfInteractionKind.control,
          stopId: 'opener',
          autofocus: true,
          onTap: () {},
          onOptions: (at) => picked = showNfMenu<int>(c, actions: list, at: at),
          builder: (_, _) => const SizedBox(width: 200, height: 100),
        ),
      ),
    ),
    preset: FormFactorPreset.desktop,
  );
  final centre = tester.getCenter(find.byType(NfInteractive));
  final mouse = await tester.createGesture(
    kind: PointerDeviceKind.mouse,
    buttons: kSecondaryMouseButton,
  );
  await mouse.down(centre);
  await mouse.up();
  await tester.pumpAndSettle();
  return (picked, centre);
}

void main() {
  testWidgets(
    'desktop menu: 248 popover at the pointer, rows 40, flips on screen; arrows and Enter pick; Esc returns focus (IX-20)',
    (tester) async {
      late Future<int?> picked;
      await openWith(
        tester,
        (c) => picked = showNfMenu<int>(
          c,
          actions: actions,
          at: const Offset(1430, 890),
        ),
        preset: FormFactorPreset.desktop,
      );
      final r = tester.getRect(find.byType(NfPopoverSurface));
      expect(
        [
          r.width,
          r.right <= 1440,
          r.bottom <= 900,
          tester
              .getSize(find.widgetWithText(NfInteractive, 'View details'))
              .height,
        ],
        [248, true, true, 40],
      );
      expect(
        [
          tester.widget<Text>(find.text('Remove from history')).style!.color,
          tester.widget<Text>(find.text('Mark watched')).style!.fontWeight,
        ],
        [const Color(0xFFFF8A8A), FontWeight.w600],
      );
      await press(tester, 'D D');
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      expect(await picked, 3);
      await openWith(
        tester,
        (c) => showNfMenu<int>(c, actions: actions),
        preset: FormFactorPreset.desktop,
      );
      expect(
        FocusManager.instance.primaryFocus!.context!
            .findAncestorWidgetOfExactType<NfMenuRow>()!
            .label,
        'View details',
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(focusedStopId(), 'opener');
    },
  );
  testWidgets(
    'phone menus are sheets with 56 rows; TV menus are panels with 42 rows',
    (tester) async {
      await openWith(
        tester,
        (c) => showNfMenu<int>(c, actions: actions, title: 'Glass Harbor'),
      );
      expect(
        [
          find.byType(NfSheetSurface).evaluate().length,
          tester
              .getSize(find.widgetWithText(NfInteractive, 'View details'))
              .height,
        ],
        [1, 56],
      );
      await openWith(
        tester,
        (c) => showNfMenu<int>(c, actions: actions),
        preset: FormFactorPreset.tv,
      );
      expect(
        [
          find.byType(NfTvPanelSurface).evaluate().length,
          tester
              .getSize(find.widgetWithText(NfInteractive, 'View details'))
              .height,
        ],
        [1, 42],
      );
    },
  );
  testWidgets(
    'confirm: widths and scrims per device; Cancel focused; Enter on it, Esc and Back all mean false (FB-ALERT)',
    (tester) async {
      for (final (preset, width, alpha) in [
        (FormFactorPreset.phonePortrait, 312.0, .50),
        (FormFactorPreset.tabletPortrait, 400.0, .45),
        (FormFactorPreset.desktop, 440.0, .45),
        (FormFactorPreset.tv, 420.0, .60),
      ]) {
        late Future<bool> result;
        await openWith(
          tester,
          (c) => result = confirmNf(
            c,
            title: 'Clear all history?',
            confirmLabel: 'Clear all',
            danger: true,
          ),
          preset: preset,
        );
        expect(
          [tester.getSize(find.byType(NfDialogSurface)).width, scrim(tester)],
          [width, Colors.black.withValues(alpha: alpha)],
          reason: preset.name,
        );
        expect(
          FocusManager.instance.primaryFocus!.context!
              .findAncestorWidgetOfExactType<NfButton>()!
              .label,
          'Cancel',
        );
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        expect(await result, isFalse);
      }
    },
  );
  testWidgets(
    'destructive TV confirm: start-aligned tonal M 30 buttons; the focused destructive one is white with #B3261E',
    (tester) async {
      late Future<bool> result;
      await openWith(
        tester,
        (c) => result = confirmNf(
          c,
          title: 'Remove Nimbus?',
          confirmLabel: 'Remove',
          danger: true,
        ),
        preset: FormFactorPreset.tv,
      );
      expect(
        [
          tester.getSize(find.widgetWithText(NfButton, 'Cancel')).height,
          surfaceColor(tester, find.widgetWithText(NfButton, 'Cancel')),
        ],
        [30, const Color(0xFFF5F5F5)],
      );
      await press(tester, 'R');
      expect(
        tester.widget<Text>(find.text('Remove')).style!.color,
        const Color(0xFFB3261E),
      );
      await press(tester, 'B');
      expect(await result, isFalse);
    },
  );
  testWidgets(
    'showNfAdaptive opens the surface FormFactor.overlayFor picks, for every intent on every preset',
    (tester) async {
      const surfaces = {
        OverlayKind.bottomSheet: NfSheetSurface,
        OverlayKind.popover: NfPopoverSurface,
        OverlayKind.dialog560: NfDialogSurface,
        OverlayKind.sideSheet400: NfSideSheetSurface,
        OverlayKind.tvPanel720: NfTvPanelSurface,
        OverlayKind.fullScreen: NfFullScreenSurface,
      };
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
            unawaited(showNfAdaptive<void>(c, intent: intent, builder: body));
          }, preset: preset);
          expect(
            find.byType(surfaces[kind]!),
            findsOneWidget,
            reason: '${preset.name} $intent',
          );
        }
      }
    },
  );
  testWidgets('no overflow at 200 % in a menu or an alert', (tester) async {
    await openWith(
      tester,
      (c) => showNfMenu<int>(c, actions: actions),
      preset: FormFactorPreset.desktop,
      textScale: 2.0,
    ); // pumpKit owns the scale (1C Ruling 107)
    expect(tester.takeException(), isNull);
    await openWith(
      tester,
      (c) => confirmNf(
        c,
        title: 'Delete download?',
        body: 'Glass Harbor S1 E4 will be removed from this device.',
        confirmLabel: 'Delete',
        danger: true,
      ),
      textScale: 2.0,
    );
    expect(tester.takeException(), isNull);
  });
  // Plan 3E (Task 3E-4; Ruling 3E-10): a row's caption, the second line of the
  // provider picker's rows, which keeps two providers of one name apart
  // (R3-21).
  testWidgets(
    'a menu row with a caption draws it under the label, is listRow2 high, and is heard as label, caption',
    (tester) async {
      for (final preset in [
        FormFactorPreset.phonePortrait,
        FormFactorPreset.desktop,
        FormFactorPreset.tv,
      ]) {
        await withSemantics(tester, () async {
          await pumpKit(tester, captionedRows(), preset: preset);
          final reason = preset.name;
          final tokens = NfTokens.forDevice(preset.device);
          // A row with a caption is listRow2 high, one without menuRow, as
          // before: 72 and 56 on a phone, 72 and 40 on a desktop, 54 and 42
          // dp on a TV.
          expect(
            tester.getSize(row('Nimbus')).height,
            tokens.sizes.listRow2,
            reason: reason,
          );
          expect(
            tester.getSize(row('Lumen')).height,
            tokens.sizes.menuRow,
            reason: reason,
          );
          // The caption is right under the label, from where the label
          // starts, and the two lines sit in the middle of the row.
          final box = tester.getRect(row('Nimbus'));
          final label = tester.getRect(find.text('Nimbus'));
          final caption = tester.getRect(find.text('Orbit'));
          expect(caption.top, label.bottom, reason: reason);
          expect(caption.left, label.left, reason: reason);
          expect(
            label.top - box.top,
            moreOrLessEquals(box.bottom - caption.bottom, epsilon: 1),
            reason: reason,
          );
          // In the caption style and text-2, on one line, cut with an
          // ellipsis.
          final text = tester.widget<Text>(find.text('Orbit'));
          expect(
            [text.style!.fontSize, text.style!.height],
            [
              tokens.typography.caption.fontSize,
              tokens.typography.caption.height,
            ],
            reason: reason,
          );
          expectColor(text.style!.color!, 0xFFABABAB, reason: reason);
          expect(
            [text.maxLines, text.softWrap, text.overflow],
            [1, false, TextOverflow.ellipsis],
            reason: reason,
          );
          // One button, heard as its label and then its caption, each once;
          // a row with no caption is heard by its label alone.
          expect(
            tester.getSemantics(row('Nimbus')),
            isSemantics(
              label: 'Nimbus, Orbit',
              isButton: true,
              hasEnabledState: true,
              isEnabled: true,
              hasTapAction: true,
            ),
            reason: reason,
          );
          expect(
            nodesWhere(tester, (label) => label.contains('Orbit')),
            1,
            reason: reason,
          );
          expect(
            tester.getSemantics(row('Lumen')),
            isSemantics(label: 'Lumen', isButton: true),
            reason: reason,
          );
        });
      }
    },
  );
  kitGolden('nf_menu_confirm', () => const _MenuConfirmSpecimen()); // popover, sheet and panel menus; decision alerts per device; rows with a caption

  // Beyond the brief: what its prose states and its tests leave open.

  group('menu: surfaces and rows', () {
    testWidgets(
      'each preset gets the surface FormFactor.overlayFor(menu) picks, and a row of the height its device has',
      (tester) async {
        // A desktop window under 600 dp wide is compact, so its menu is a sheet
        // with the desktop's own 40 dp rows.
        for (final (preset, surface, popover, height) in [
          (FormFactorPreset.phonePortrait, NfSheetSurface, false, 56.0),
          (FormFactorPreset.phoneLandscape, NfSheetSurface, false, 56.0),
          (FormFactorPreset.tabletPortrait, NfPopoverSurface, true, 48.0),
          (FormFactorPreset.tabletLandscape, NfPopoverSurface, true, 48.0),
          (FormFactorPreset.desktop, NfPopoverSurface, true, 40.0),
          (FormFactorPreset.desktopNarrow, NfSheetSurface, false, 40.0),
          (FormFactorPreset.tv, NfTvPanelSurface, false, 42.0),
        ]) {
          await openWith(
            tester,
            (c) => showNfMenu<int>(c, actions: actions),
            preset: preset,
          );
          expect(find.byType(surface), findsOneWidget, reason: preset.name);
          expect(
            tester.getSize(row('View details')).height,
            height,
            reason: preset.name,
          );
          if (popover) {
            expect(
              tester.getSize(find.byType(NfPopoverSurface)).width,
              248,
              reason: preset.name,
            );
          }
        }
      },
    );

    testWidgets(
      'a row rounds like its surface: 10 in a popover (concentric with its 6 dp padding), the row highlight\'s 12 in a sheet, 9 on a TV',
      (tester) async {
        for (final (preset, radius) in [
          (FormFactorPreset.desktop, 10.0),
          (FormFactorPreset.phonePortrait, 12.0),
          (FormFactorPreset.tv, 9.0),
        ]) {
          await openWith(
            tester,
            (c) => showNfMenu<int>(c, actions: actions),
            preset: preset,
          );
          expect(
            paintedBox(tester, 'Mark watched').borderRadius,
            BorderRadius.circular(radius),
            reason: preset.name,
          );
        }
      },
    );

    testWidgets('a row is an NfInteractive of kind row', (tester) async {
      await openWith(
        tester,
        (c) => showNfMenu<int>(c, actions: actions),
        preset: FormFactorPreset.desktop,
      );
      expect(
        tester.widget<NfInteractive>(row('View details')).kind,
        NfInteractionKind.row,
      );
    });

    testWidgets(
      'a row keeps what KC-MENUS draws: its inset, the size of its glyph and the gap after it, its check, and the rows a gap apart (1C Rulings 128 and 136)',
      (tester) async {
        // The popover's glyph sits 12 dp from its label, a sheet's 16, a TV's 10;
        // the glyph is 24 on a phone, 20 on a tablet and a desktop, 15 on a TV
        // (NfSizes.menuGlyph); the check is 20 but on a TV, 15 there
        // (NfSizes.buttonIconL).
        for (final (preset, gap, inset, glyph, check, between) in [
          (FormFactorPreset.desktop, 2.0, 12.0, 20.0, 20.0, 12.0),
          (FormFactorPreset.tabletPortrait, 2.0, 12.0, 20.0, 20.0, 12.0),
          (FormFactorPreset.phonePortrait, 2.0, 16.0, 24.0, 20.0, 16.0),
          (FormFactorPreset.desktopNarrow, 2.0, 12.0, 20.0, 20.0, 16.0),
          (FormFactorPreset.tv, 6.0, 12.0, 15.0, 15.0, 10.0),
        ]) {
          await openWith(
            tester,
            (c) => showNfMenu<int>(c, actions: actions),
            preset: preset,
          );
          final reason = preset.name;
          Finder glyphOf(String label, IconData icon) =>
              find.descendant(of: row(label), matching: find.byIcon(icon));
          // The rows are a gap apart.
          expect(
            tester.getTopLeft(row('Mark watched')).dy -
                tester.getBottomLeft(row('View details')).dy,
            gap,
            reason: reason,
          );
          // The glyph is [inset] in from the start edge, [glyph] big, and the
          // label [between] after it.
          final info = glyphOf('View details', NfIcons.info);
          expect(tester.getSize(info), Size(glyph, glyph), reason: reason);
          expect(
            tester.getTopLeft(info).dx -
                tester.getTopLeft(row('View details')).dx,
            inset,
            reason: reason,
          );
          expect(
            tester.getTopLeft(find.text('View details')).dx -
                tester.getTopRight(info).dx,
            between,
            reason: reason,
          );
          // A row with no glyph starts its label at the inset, and the check,
          // [check] big, is [inset] in from the end edge and [between] after the
          // label.
          final mark = glyphOf('Mark watched', NfIcons.check);
          expect(tester.getSize(mark), Size(check, check), reason: reason);
          expect(
            tester.getTopLeft(find.text('Mark watched')).dx -
                tester.getTopLeft(row('Mark watched')).dx,
            inset,
            reason: reason,
          );
          expect(
            tester.getTopRight(row('Mark watched')).dx -
                tester.getTopRight(mark).dx,
            inset,
            reason: reason,
          );
          expect(
            tester.getTopLeft(mark).dx -
                tester.getTopRight(find.text('Mark watched')).dx,
            between,
            reason: reason,
          );
        }
      },
    );

    testWidgets(
      'in a sheet and a TV panel the rows bleed into the surface\'s padding: a TV\'s and a desktop sheet\'s glyph lines up with the title, and a phone\'s rows start 12 dp from the sheet\'s edge; a tap in the bleed is the row\'s (1C Rulings 128 and 136)',
      (tester) async {
        for (final (preset, surface, titleStart, bleed, inset) in [
          (FormFactorPreset.phonePortrait, NfSheetSurface, 20.0, 8.0, 16.0),
          (FormFactorPreset.desktopNarrow, NfSheetSurface, 20.0, 12.0, 12.0),
          (FormFactorPreset.tv, NfTvPanelSurface, 24.0, 12.0, 12.0),
        ]) {
          for (final direction in [TextDirection.ltr, TextDirection.rtl]) {
            late Future<int?> picked;
            await openWith(
              tester,
              (c) => picked = showNfMenu<int>(
                c,
                actions: actions,
                title: 'Glass Harbor',
              ),
              preset: preset,
              direction: direction,
            );
            final reason = '${preset.name} ${direction.name}';
            final ltr = direction == TextDirection.ltr;
            final s = tester.getRect(find.byType(surface));
            // How far a box's start edge, and its end edge, are from the
            // surface's.
            double fromStart(Rect r) =>
                ltr ? r.left - s.left : s.right - r.right;
            double fromEnd(Rect r) => ltr ? s.right - r.right : r.left - s.left;
            final title = tester.getRect(find.text('Glass Harbor'));
            final glyph = tester.getRect(
              find.descendant(
                of: row('View details'),
                matching: find.byIcon(NfIcons.info),
              ),
            );
            final box = tester.getRect(row('View details'));
            expect(fromStart(title), titleStart, reason: reason);
            expect(fromStart(box), titleStart - bleed, reason: reason);
            expect(fromEnd(box), titleStart - bleed, reason: reason);
            expect(
              fromStart(glyph),
              titleStart - bleed + inset,
              reason: reason,
            );
            // The bleed is part of the row: a tap 2 dp inside its edge picks it.
            await tester.tapAt(
              Offset(ltr ? box.left + 2 : box.right - 2, box.center.dy),
            );
            await tester.pumpAndSettle();
            expect(await picked, 1, reason: reason);
          }
        }
      },
    );

    testWidgets('a popover\'s rows sit in its own padding, and do not bleed', (
      tester,
    ) async {
      await openWith(
        tester,
        (c) => showNfMenu<int>(c, actions: actions),
        preset: FormFactorPreset.desktop,
      );
      final popover = tester.getRect(find.byType(NfPopoverSurface));
      final box = tester.getRect(row('View details'));
      final glyph = tester.getRect(
        find.descendant(
          of: row('View details'),
          matching: find.byIcon(NfIcons.info),
        ),
      );
      // The popover's 6 dp of padding, and the row's 12.
      expect(box.left - popover.left, 6);
      expect(popover.right - box.right, 6);
      expect(glyph.left - popover.left, 18);
    });

    testWidgets(
      'the title names a sheet and a panel and is not drawn on a popover',
      (tester) async {
        await openWith(
          tester,
          (c) => showNfMenu<int>(c, actions: actions, title: 'Glass Harbor'),
        );
        expect(
          tester.widget<NfSheetSurface>(find.byType(NfSheetSurface)).title,
          'Glass Harbor',
        );
        expect(find.text('Glass Harbor'), findsOneWidget);
        await openWith(
          tester,
          (c) => showNfMenu<int>(c, actions: actions, title: 'Glass Harbor'),
          preset: FormFactorPreset.tv,
        );
        expect(
          tester.widget<NfTvPanelSurface>(find.byType(NfTvPanelSurface)).title,
          'Glass Harbor',
        );
        expect(find.text('Glass Harbor'), findsOneWidget);
        await openWith(
          tester,
          (c) => showNfMenu<int>(c, actions: actions, title: 'Glass Harbor'),
          preset: FormFactorPreset.desktop,
        );
        expect(find.byType(NfPopoverSurface), findsOneWidget);
        expect(find.text('Glass Harbor'), findsNothing);
      },
    );

    testWidgets(
      'a popover is named by the title for a screen reader, and never draws it (1C Ruling 125)',
      (tester) async {
        await withSemantics(tester, () async {
          await openWith(
            tester,
            (c) => showNfMenu<int>(c, actions: actions, title: 'Glass Harbor'),
            preset: FormFactorPreset.desktop,
          );
          expect(find.text('Glass Harbor'), findsNothing);
          expect(
            tester.getSemantics(find.byType(NfPopoverSurface)),
            isSemantics(
              scopesRoute: true,
              namesRoute: true,
              label: 'Glass Harbor',
            ),
          );
          await openWith(
            tester,
            (c) => showNfMenu<int>(c, actions: actions),
            preset: FormFactorPreset.desktop,
          );
          expect(
            tester.getSemantics(find.byType(NfPopoverSurface)),
            isSemantics(scopesRoute: true, namesRoute: false, label: ''),
          );
        });
      },
    );

    testWidgets(
      'a row says what it is: label 500 in text-1, glyph 20 in text-2; the current one 600 on the accent tint with a check; danger is red; a disabled one is 38 %',
      (tester) async {
        await openWith(
          tester,
          (c) => showNfMenu<int>(
            c,
            actions: const [
              NfMenuAction(label: 'View details', value: 1, icon: NfIcons.info),
              NfMenuAction(label: 'Mark watched', value: 2, current: true),
              NfMenuAction(
                label: 'Remove from history',
                value: 3,
                danger: true,
                icon: NfIcons.trash,
              ),
              NfMenuAction(
                label: 'Share',
                value: 4,
                enabled: false,
                icon: NfIcons.add,
              ),
            ],
          ),
          preset: FormFactorPreset.desktop,
        );
        // Rest: the label is the body style, 16 on a desktop, in 500.
        final plain = labelOf(tester, 'View details');
        expect([plain.fontSize, plain.fontWeight], [16, FontWeight.w500]);
        expectColor(plain.color!, 0xFFF5F5F5);
        final glyph = glyphsOf(tester, 'View details').single;
        expect([glyph.icon, glyph.size], [NfIcons.info, 20]);
        expectColor(glyph.color!, 0xFFABABAB);
        expect(paintedBox(tester, 'View details').color, isNull);
        // The current row: 8 % accent, 600, and a check in the accent.
        final current = labelOf(tester, 'Mark watched');
        expect([current.fontSize, current.fontWeight], [16, FontWeight.w600]);
        expectColor(current.color!, 0xFFF5F5F5);
        expectColor(paintedBox(tester, 'Mark watched').color!, 0x14E6E6E6);
        final check = glyphsOf(tester, 'Mark watched').single;
        expect([check.icon, check.size], [NfIcons.check, 20]);
        expectColor(check.color!, 0xFFE6E6E6);
        // Danger: label and glyph.
        expectColor(labelOf(tester, 'Remove from history').color!, 0xFFFF8A8A);
        expectColor(
          glyphsOf(tester, 'Remove from history').single.color!,
          0xFFFF8A8A,
        );
        // Disabled: the content at 38 %.
        expectColor(labelOf(tester, 'Share').color!, 0x61F5F5F5);
        expectColor(glyphsOf(tester, 'Share').single.color!, 0x61F5F5F5);
      },
    );

    testWidgets(
      'the label takes the body style of its device, not a fixed 16: 15 on a phone, 16 on a tablet and a desktop, 12 on a TV; 500, and 600 on a TV (1C Ruling 128)',
      (tester) async {
        for (final (preset, size, weight) in [
          (FormFactorPreset.phonePortrait, 15.0, FontWeight.w500),
          (FormFactorPreset.tabletPortrait, 16.0, FontWeight.w500),
          (FormFactorPreset.tv, 12.0, FontWeight.w600),
        ]) {
          await openWith(
            tester,
            (c) => showNfMenu<int>(c, actions: actions),
            preset: preset,
          );
          for (final label in ['View details', 'Remove from history']) {
            final style = labelOf(tester, label);
            expect(
              [style.fontSize, style.fontWeight],
              [size, weight],
              reason: '${preset.name} $label',
            );
          }
          // The current row is 600 whatever the device.
          expect(
            labelOf(tester, 'Mark watched').fontWeight,
            FontWeight.w600,
            reason: preset.name,
          );
        }
      },
    );

    testWidgets('the glyph and the check swap sides in right-to-left', (
      tester,
    ) async {
      await openWith(
        tester,
        (c) => showNfMenu<int>(c, actions: actions),
        preset: FormFactorPreset.desktop,
        direction: TextDirection.rtl,
      );
      Offset centre(String label, IconData glyph) => tester.getCenter(
        find.descendant(of: row(label), matching: find.byIcon(glyph)),
      );
      expect(
        centre('View details', NfIcons.info).dx,
        greaterThan(tester.getCenter(find.text('View details')).dx),
      );
      expect(
        centre('Mark watched', NfIcons.check).dx,
        lessThan(tester.getCenter(find.text('Mark watched')).dx),
      );
    });

    testWidgets(
      'a label past 300 wraps and never overflows, at 100 % and at 200 %, in a popover and a sheet',
      (tester) async {
        const long = 'Remove this title from the history of this device';
        const list = [
          NfMenuAction(
            label: long,
            value: 1,
            icon: NfIcons.trash,
            danger: true,
            current: true,
          ),
          NfMenuAction(label: 'View details', value: 2),
        ];
        for (final scale in [1.0, 2.0]) {
          for (final preset in [
            FormFactorPreset.desktop,
            FormFactorPreset.tabletPortrait,
            FormFactorPreset.phonePortrait,
          ]) {
            final reason = '${preset.name} at $scale';
            await openWith(
              tester,
              (c) => showNfMenu<int>(c, actions: list),
              preset: preset,
              textScale: scale,
            );
            expect(tester.takeException(), isNull, reason: reason);
            final tall = tester.getSize(row(long));
            final min = tester.getSize(row('View details')).height;
            // It grew to hold its lines, 8 dp of air above and below them.
            expect(tall.height, greaterThan(min), reason: reason);
            expect(
              tall.height,
              tester.getSize(find.text(long)).height + 16,
              reason: reason,
            );
            // A popover that cannot hold it is as wide as it gets.
            if (preset != FormFactorPreset.phonePortrait) {
              expect(
                tester.getSize(find.byType(NfPopoverSurface)).width,
                300,
                reason: reason,
              );
            }
          }
        }
      },
    );

    testWidgets(
      'a popover is 248 wide, and 300 when a label would not fit at 248: measured at the row\'s weight and the text scale, with its glyph and its check (1C Ruling 123)',
      (tester) async {
        // What a label has at 248: 6 dp of the popover's padding on each side
        // and the row's 12 are not its; a glyph or a check takes 20 dp and the
        // 12 dp after it.
        const room = 248.0 - 12 - 24;
        const beside = 20.0 + 12;
        const sentences = [
          'Remove this title from the history of this device',
          'Mark everything in this season as watched today',
          'Download every episode of this show for later',
          'Move this title to the top of your list now',
          'Share a link to this title with a friend',
          'Copy the address of this stream to the clipboard',
          'Report a problem with the picture of this title',
          'Add this title to one of your own collections',
        ];
        // The longest label that fits alone, and the longest that fits beside a
        // glyph or a check at the weight of a row that is not current.
        final alone = longestFit(sentences.first, (t) => labelWidth(t) <= room);
        final beside500 = [
          for (final sentence in sentences)
            longestFit(sentence, (t) => labelWidth(t) + beside <= room),
        ];
        // One that the weight of the current row, 600, tips over the room.
        final bolder = beside500.firstWhere(
          (t) => labelWidth(t, weight: FontWeight.w600) + beside > room,
          orElse: () => '',
        );
        expect(bolder, isNotEmpty, reason: 'no label that 600 tips over');
        expect(labelWidth(alone) + beside, greaterThan(room));
        // One that would fit beside a glyph, or a check, if the 12 dp between
        // them and the label were not there.
        final tight = longestFit(
          sentences.first,
          (t) => labelWidth(t) + 20 <= room,
        );
        expect(labelWidth(tight) + beside, greaterThan(room));

        Future<double> popoverWidth(
          NfMenuAction<int> action, {
          double scale = 1.0,
          FormFactorPreset preset = FormFactorPreset.desktop,
        }) async {
          await openWith(
            tester,
            (c) => showNfMenu<int>(
              c,
              actions: [
                action,
                const NfMenuAction(label: 'Play', value: 2),
              ],
            ),
            preset: preset,
            textScale: scale,
          );
          return tester.getSize(find.byType(NfPopoverSurface)).width;
        }

        for (final preset in [
          FormFactorPreset.desktop,
          FormFactorPreset.tabletPortrait,
        ]) {
          final reason = preset.name;
          // It fits alone, and the room is gone beside a glyph, or a check.
          expect(
            await popoverWidth(
              NfMenuAction(label: alone, value: 1),
              preset: preset,
            ),
            248,
            reason: reason,
          );
          expect(
            await popoverWidth(
              NfMenuAction(label: alone, value: 1, icon: NfIcons.info),
              preset: preset,
            ),
            300,
            reason: '$reason: glyph',
          );
          expect(
            await popoverWidth(
              NfMenuAction(label: alone, value: 1, current: true),
              preset: preset,
            ),
            300,
            reason: '$reason: check',
          );
          // The gap counts: after the glyph and before the check.
          expect(
            await popoverWidth(
              NfMenuAction(label: tight, value: 1, icon: NfIcons.info),
              preset: preset,
            ),
            300,
            reason: '$reason: gap after the glyph',
          );
          expect(
            await popoverWidth(
              NfMenuAction(label: tight, value: 1, current: true),
              preset: preset,
            ),
            300,
            reason: '$reason: gap before the check',
          );
          // It fits beside the check at 500 and not at 600, the weight of the
          // current row; as a row that is not current it has all the room.
          expect(
            await popoverWidth(
              NfMenuAction(label: bolder, value: 1, current: true),
              preset: preset,
            ),
            300,
            reason: '$reason: 600',
          );
          expect(
            await popoverWidth(
              NfMenuAction(label: bolder, value: 1),
              preset: preset,
            ),
            248,
            reason: '$reason: 500',
          );
        }
        // The text scale counts: a label that fits at 100 % is too wide at 200 %,
        // and a short one still fits.
        expect(
          await popoverWidth(NfMenuAction(label: alone, value: 1), scale: 2.0),
          300,
        );
        expect(
          await popoverWidth(
            const NfMenuAction(label: 'Play', value: 1),
            scale: 2.0,
          ),
          248,
        );
      },
    );

    testWidgets(
      'the 200 % of the brief\'s overflow test reaches the rows and the alert\'s text, which the scaler doubles (1C Ruling 107)',
      (tester) async {
        await openWith(
          tester,
          (c) => showNfMenu<int>(c, actions: actions),
          preset: FormFactorPreset.desktop,
          textScale: 2.0,
        );
        expect(
          MediaQuery.textScalerOf(tester.element(row('View details')))
              .scale(10),
          20,
        );
        await openWith(
          tester,
          (c) => confirmNf(
            c,
            title: 'Delete download?',
            body: 'Glass Harbor S1 E4 will be removed from this device.',
            confirmLabel: 'Delete',
            danger: true,
          ),
          textScale: 2.0,
        );
        expect(
          MediaQuery.textScalerOf(
            tester.element(
              find.text('Glass Harbor S1 E4 will be removed from this device.'),
            ),
          ).scale(10),
          20,
        );
      },
    );
  });

  group('menu: focus and keys', () {
    testWidgets(
      'the first enabled row is focused when the menu opens, and the rows are the stops menu.<index>',
      (tester) async {
        await openWith(
          tester,
          (c) => showNfMenu<int>(
            c,
            actions: const [
              NfMenuAction(label: 'Share', value: 1, enabled: false),
              NfMenuAction(label: 'Rename', value: 2),
              NfMenuAction(label: 'Delete', value: 3),
            ],
          ),
          preset: FormFactorPreset.desktop,
        );
        expect(focusedStopId(), 'menu.1');
        // The disabled row is a stop that cannot take focus; the others can.
        expect(await focusRow(tester, 'Share', 0), isFalse);
        expect(focusedStopId(), 'menu.1');
        expect(await focusRow(tester, 'Delete', 2), isTrue);
        expect(focusedStopId(), 'menu.2');
      },
    );

    testWidgets(
      'a menu with no enabled row opens with nothing focused in it, and Esc closes it',
      (tester) async {
        late Future<int?> picked;
        await openWith(
          tester,
          (c) => picked = showNfMenu<int>(
            c,
            actions: const [
              NfMenuAction(label: 'Share', value: 1, enabled: false),
              NfMenuAction(label: 'Rename', value: 2, enabled: false),
            ],
          ),
          preset: FormFactorPreset.desktop,
        );
        expect(find.byType(NfPopoverSurface), findsOneWidget);
        expect(focusedStopId(), isNot(startsWith('menu.')));
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();
        expect(await picked, isNull);
        expect(tester.takeException(), isNull);
        expect(focusedStopId(), 'opener');
      },
    );

    testWidgets(
      'the D-pad skips a disabled row, OK picks the focused one, and a click or Enter on a disabled one does nothing',
      (tester) async {
        late Future<int?> picked;
        await openWith(
          tester,
          (c) => picked = showNfMenu<int>(c, actions: plainActions),
          preset: FormFactorPreset.desktop,
        );
        expect(focusedStopId(), 'menu.0');
        await press(tester, 'D');
        expect(focusedStopId(), 'menu.2'); // Rename is disabled
        await press(tester, 'U');
        expect(focusedStopId(), 'menu.0');
        await tester.tap(row('Rename'));
        await tester.pumpAndSettle();
        expect(find.byType(NfPopoverSurface), findsOneWidget);
        await press(tester, 'D D');
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        expect(await picked, 4);
        await tester.pumpAndSettle();
        expect(focusedStopId(), 'opener');
      },
    );

    testWidgets(
      'a typed letter moves to the next enabled row after the focused one that starts with it, wrapping; a repeat, a shortcut and a letter that matches none move nothing (1C Ruling 127)',
      (tester) async {
        await openWith(
          tester,
          (c) => showNfMenu<int>(c, actions: plainActions),
          preset: FormFactorPreset.desktop,
        );
        expect(focusedStopId(), 'menu.0');
        // Rename is disabled: the rows that start with R are Remove and Report,
        // and R goes round them.
        for (final expected in ['menu.2', 'menu.3', 'menu.2']) {
          await tester.sendKeyEvent(LogicalKeyboardKey.keyR);
          expect(focusedStopId(), expected);
        }
        await tester.sendKeyEvent(LogicalKeyboardKey.keyS);
        expect(focusedStopId(), 'menu.4');
        // From the last row it wraps to the first.
        await tester.sendKeyEvent(LogicalKeyboardKey.keyP);
        expect(focusedStopId(), 'menu.0');
        await tester.sendKeyEvent(LogicalKeyboardKey.keyX);
        expect(focusedStopId(), 'menu.0');
        // E is inside Remove and Report, and starts no label.
        await tester.sendKeyEvent(LogicalKeyboardKey.keyE);
        expect(focusedStopId(), 'menu.0');
        // A shortcut is not a letter.
        await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
        await tester.sendKeyEvent(LogicalKeyboardKey.keyS);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
        expect(focusedStopId(), 'menu.0');
        // A held letter types once: it acts as it goes down, not on a repeat.
        await tester.sendKeyDownEvent(LogicalKeyboardKey.keyS);
        expect(focusedStopId(), 'menu.4');
        expect(await focusRow(tester, 'Play', 0), isTrue);
        await tester.sendKeyRepeatEvent(LogicalKeyboardKey.keyS);
        await tester.sendKeyRepeatEvent(LogicalKeyboardKey.keyS);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.keyS);
        expect(focusedStopId(), 'menu.0');
        // A capital is the same letter: Shift+R types an R.
        await tester.sendKeyDownEvent(LogicalKeyboardKey.keyR, character: 'R');
        await tester.sendKeyUpEvent(LogicalKeyboardKey.keyR);
        expect(focusedStopId(), 'menu.2');
        // A key event with no character is still the key its label names.
        await tester.sendKeyDownEvent(LogicalKeyboardKey.keyP, character: '');
        await tester.sendKeyUpEvent(LogicalKeyboardKey.keyP);
        expect(focusedStopId(), 'menu.0');
        // Esc is still the route's.
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();
        expect(find.byType(NfPopoverSurface), findsNothing);
      },
    );

    testWidgets(
      'a digit types as a letter does: it moves to the row whose label starts with it',
      (tester) async {
        await openWith(
          tester,
          (c) => showNfMenu<int>(
            c,
            actions: const [
              NfMenuAction(label: 'Audio', value: 1),
              NfMenuAction(label: '4K mode', value: 2),
              NfMenuAction(label: 'Zoom', value: 3),
            ],
          ),
          preset: FormFactorPreset.desktop,
        );
        await tester.sendKeyEvent(LogicalKeyboardKey.digit4);
        expect(focusedStopId(), 'menu.1');
        await tester.sendKeyEvent(LogicalKeyboardKey.digit5);
        expect(focusedStopId(), 'menu.1');
      },
    );

    testWidgets(
      'the menu says it used a key only when a letter moved focus: a letter that starts no label, a repeat, a release, a shortcut and a key that is no letter are left for the others (1C Ruling 127)',
      (tester) async {
        await openWith(
          tester,
          (c) => showNfMenu<int>(c, actions: plainActions),
          preset: FormFactorPreset.desktop,
        );
        final handler = tester
            .widget<Focus>(
              find
                  .descendant(
                    of: find.byType(NfMenuList<int>),
                    matching: find.byType(Focus),
                  )
                  .first,
            )
            .onKeyEvent!;
        final node = FocusManager.instance.primaryFocus!;
        KeyEvent down(LogicalKeyboardKey key, PhysicalKeyboardKey physical) =>
            KeyDownEvent(
              physicalKey: physical,
              logicalKey: key,
              character: key.keyLabel.length == 1
                  ? key.keyLabel.toLowerCase()
                  : null,
              timeStamp: Duration.zero,
            );
        final r = down(LogicalKeyboardKey.keyR, PhysicalKeyboardKey.keyR);
        final x = down(LogicalKeyboardKey.keyX, PhysicalKeyboardKey.keyX);
        expect(handler(node, x), KeyEventResult.ignored);
        expect(focusedStopId(), 'menu.0');
        expect(
          handler(
            node,
            down(LogicalKeyboardKey.arrowDown, PhysicalKeyboardKey.arrowDown),
          ),
          KeyEventResult.ignored,
        );
        expect(
          handler(
            node,
            const KeyRepeatEvent(
              physicalKey: PhysicalKeyboardKey.keyR,
              logicalKey: LogicalKeyboardKey.keyR,
              character: 'r',
              timeStamp: Duration.zero,
            ),
          ),
          KeyEventResult.ignored,
        );
        expect(
          handler(
            node,
            const KeyUpEvent(
              physicalKey: PhysicalKeyboardKey.keyR,
              logicalKey: LogicalKeyboardKey.keyR,
              timeStamp: Duration.zero,
            ),
          ),
          KeyEventResult.ignored,
        );
        await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
        expect(handler(node, r), KeyEventResult.ignored);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
        expect(focusedStopId(), 'menu.0');
        // The one that moves focus is used.
        expect(handler(node, r), KeyEventResult.handled);
        await tester.pump();
        expect(focusedStopId(), 'menu.2');
        // With focus on no row the search starts at the top, and does not
        // go on from the row that had it: Remove again, and not Report.
        FocusManager.instance.primaryFocus!.unfocus();
        await tester.pump();
        expect(focusedStopId(), isNot(startsWith('menu.')));
        expect(handler(node, r), KeyEventResult.handled);
        await tester.pump();
        expect(focusedStopId(), 'menu.2');
      },
    );

    testWidgets(
      'a letter that starts several rows goes round them one press at a time, and one that starts a single row stays on it (1C Ruling 127)',
      (tester) async {
        await openWith(
          tester,
          (c) => showNfMenu<int>(
            c,
            actions: const [
              NfMenuAction(label: 'Play', value: 1),
              NfMenuAction(label: 'Rename', value: 2),
              NfMenuAction(label: 'Remove', value: 3),
              NfMenuAction(label: 'Report', value: 4),
            ],
          ),
          preset: FormFactorPreset.desktop,
        );
        final seen = <String?>[];
        for (var i = 0; i < 5; i++) {
          await tester.sendKeyEvent(LogicalKeyboardKey.keyR);
          seen.add(focusedStopId());
        }
        expect(seen, ['menu.1', 'menu.2', 'menu.3', 'menu.1', 'menu.2']);
        // Play is the only P, wherever focus is, and on it.
        await tester.sendKeyEvent(LogicalKeyboardKey.keyP);
        expect(focusedStopId(), 'menu.0');
        await tester.sendKeyEvent(LogicalKeyboardKey.keyP);
        expect(focusedStopId(), 'menu.0');
      },
    );

    testWidgets(
      'a right click opens the menu at the pointer with focus hidden: no ring, and the arrows still answer and show it',
      (tester) async {
        final (picked, centre) = await openByRightClick(tester, actions);
        expect(tester.getTopLeft(find.byType(NfPopoverSurface)), centre);
        expect(
          [focusedStopId(), ringVisible(tester, row('View details'))],
          ['menu.0', false],
        );
        await press(tester, 'D');
        expect(
          [focusedStopId(), ringVisible(tester, row('Mark watched'))],
          ['menu.1', true],
        );
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();
        expect(await picked, isNull);
        expect(focusedStopId(), 'opener');
      },
    );

    testWidgets(
      'at a pointer the first enabled row is the one focused, though nothing shows it: a disabled first row is passed over',
      (tester) async {
        await openByRightClick(tester, const [
          NfMenuAction(label: 'Share', value: 1, enabled: false),
          NfMenuAction(label: 'Rename', value: 2),
          NfMenuAction(label: 'Delete', value: 3),
        ]);
        expect(
          [focusedStopId(), ringVisible(tester, row('Rename'))],
          ['menu.1', false],
        );
        await press(tester, 'D');
        expect(focusedStopId(), 'menu.2');
      },
    );

    testWidgets(
      'a typed letter moves focus and shows it, so the ring is on the row that Enter then picks; a letter that matches nothing shows nothing (1C Ruling 126)',
      (tester) async {
        final (picked, _) = await openByRightClick(tester, actions);
        expect(ringVisible(tester, row('View details')), isFalse);
        await type(tester, LogicalKeyboardKey.keyX);
        expect(
          [focusedStopId(), ringVisible(tester, row('View details'))],
          ['menu.0', false],
        );
        await type(tester, LogicalKeyboardKey.keyR);
        expect(
          [focusedStopId(), ringVisible(tester, row('Remove from history'))],
          ['menu.2', true],
        );
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        expect(await picked, 3);
      },
    );

    testWidgets(
      'a letter that matches the row that has focus shows its ring too: the keyboard is in use (1C Ruling 126)',
      (tester) async {
        await openByRightClick(tester, actions);
        expect(ringVisible(tester, row('View details')), isFalse);
        await type(tester, LogicalKeyboardKey.keyV);
        expect(
          [focusedStopId(), ringVisible(tester, row('View details'))],
          ['menu.0', true],
        );
      },
    );
  });

  group('menu: picking', () {
    testWidgets(
      'a click picks the row it lands on; a click outside, Esc and Back dismiss with null',
      (tester) async {
        late Future<int?> picked;
        await openWith(
          tester,
          (c) => picked = showNfMenu<int>(c, actions: actions),
          preset: FormFactorPreset.desktop,
        );
        // A popover has no scrim, and its barrier still takes the tap.
        expect(
          tester.widget<ModalBarrier>(find.byType(ModalBarrier).last).color,
          isNull,
        );
        await tester.tap(row('Mark watched'));
        await tester.pumpAndSettle();
        expect(await picked, 2);
        expect(focusedStopId(), 'opener');

        await openWith(
          tester,
          (c) => picked = showNfMenu<int>(c, actions: actions),
          preset: FormFactorPreset.desktop,
        );
        await tester.tapAt(const Offset(10, 10));
        await tester.pumpAndSettle();
        expect(await picked, isNull);
        expect(find.byType(NfPopoverSurface), findsNothing);

        await openWith(
          tester,
          (c) => picked = showNfMenu<int>(c, actions: actions),
        );
        await tester.tapAt(const Offset(10, 10)); // the scrim of a sheet
        await tester.pumpAndSettle();
        expect(await picked, isNull);

        await openWith(
          tester,
          (c) => picked = showNfMenu<int>(c, actions: actions),
          preset: FormFactorPreset.tv,
        );
        await press(tester, 'B');
        await tester.pumpAndSettle();
        expect(await picked, isNull);
        expect(focusedStopId(), 'opener');
      },
    );

    testWidgets(
      'Enter straight after a right click picks the first row, as the web menu-button pattern does, which is why a menu puts its destructive rows last (1C Ruling 131)',
      (tester) async {
        final (picked, _) = await openByRightClick(tester, actions);
        expect(ringVisible(tester, row('View details')), isFalse);
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        expect(await picked, 1);
      },
    );

    testWidgets(
      'Select on a TV picks the focused row, and the sheet\'s rows are tapped on a phone',
      (tester) async {
        late Future<int?> picked;
        await openWith(
          tester,
          (c) => picked = showNfMenu<int>(c, actions: actions),
          preset: FormFactorPreset.tv,
        );
        await press(tester, 'D D O');
        expect(await picked, 3);
        await openWith(
          tester,
          (c) => picked = showNfMenu<int>(c, actions: actions, title: 'Menu'),
        );
        await tester.tap(row('View details'));
        await tester.pumpAndSettle();
        expect(await picked, 1);
      },
    );

    testWidgets(
      'a held Enter opens a menu once and picks nothing; the one that picks acts as it goes down and its repeats open nothing (1D Ruling 13)',
      (tester) async {
        var opened = 0;
        Future<int?>? picked;
        await pumpKit(
          tester,
          Builder(
            builder: (c) => NfButton(
              label: 'Open',
              stopId: 'opener',
              autofocus: true,
              onPressed: () {
                opened++;
                picked = showNfMenu<int>(c, actions: actions);
              },
            ),
          ),
          preset: FormFactorPreset.desktop,
        );
        Future<void> repeat(int times) async {
          for (var i = 0; i < times; i++) {
            await tester.sendKeyRepeatEvent(LogicalKeyboardKey.enter);
            await tester.pump(const Duration(milliseconds: 50));
          }
        }

        // The first press opens the menu as it goes down; the repeats find the
        // first row focused and pick nothing.
        await tester.sendKeyDownEvent(LogicalKeyboardKey.enter);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        await repeat(3);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.enter);
        await tester.pumpAndSettle();
        var done = false;
        unawaited(picked!.then((_) => done = true));
        await tester.pump();
        expect(
          [
            opened,
            done,
            find.byType(NfPopoverSurface).evaluate().length,
            focusedStopId(),
          ],
          [1, false, 1, 'menu.0'],
        );

        // The second press picks as it goes down. Focus is back on the opener
        // by the time its repeats come, and they open nothing.
        await tester.sendKeyDownEvent(LogicalKeyboardKey.enter);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        expect(await picked, 1);
        await repeat(3);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.enter);
        await tester.pumpAndSettle();
        expect(
          [
            opened,
            find.byType(NfPopoverSurface).evaluate().length,
            focusedStopId(),
          ],
          [1, 0, 'opener'],
        );
      },
    );
  });

  group('menu: semantics (1C Rulings 59, 64, 87 and 106)', () {
    testWidgets(
      'a menu with a current action is a choice: every row says whether it is selected',
      (tester) async {
        await withSemantics(tester, () async {
          await openWith(
            tester,
            (c) => showNfMenu<int>(c, actions: actions),
            preset: FormFactorPreset.desktop,
          );
          for (final (label, selected) in [
            ('View details', false),
            ('Mark watched', true),
            ('Remove from history', false),
          ]) {
            expect(
              tester.getSemantics(row(label)),
              isSemantics(
                label: label,
                isButton: true,
                hasSelectedState: true,
                isSelected: selected,
                hasEnabledState: true,
                isEnabled: true,
                hasTapAction: true,
                isFocusable: true,
              ),
              reason: label,
            );
          }
        });
      },
    );

    testWidgets(
      'a menu of actions is not a choice: no row reads as not selected, and a disabled one reads as disabled',
      (tester) async {
        await withSemantics(tester, () async {
          await openWith(
            tester,
            (c) => showNfMenu<int>(c, actions: plainActions),
            preset: FormFactorPreset.desktop,
          );
          for (final label in ['Play', 'Remove', 'Report', 'Share']) {
            expect(
              tester.getSemantics(row(label)),
              isSemantics(
                label: label,
                isButton: true,
                hasSelectedState: false,
                hasEnabledState: true,
                isEnabled: true,
                hasTapAction: true,
              ),
              reason: label,
            );
          }
          expect(
            tester.getSemantics(row('Rename')),
            isSemantics(
              label: 'Rename',
              isButton: true,
              hasSelectedState: false,
              hasEnabledState: true,
              isEnabled: false,
              isFocusable: false,
            ),
          );
        });
      },
    );

    testWidgets(
      'a screen reader reads the title, then the rows in order, then the dismiss action of a sheet\'s scrim',
      (tester) async {
        await withSemantics(tester, () async {
          await openWith(
            tester,
            (c) => showNfMenu<int>(c, actions: actions, title: 'Glass Harbor'),
          );
          expect(reads(tester), [
            'Glass Harbor',
            'View details',
            'Mark watched',
            'Remove from history',
            'Dismiss',
          ]);
        });
      },
    );
  });

  group('menu: on a TV', () {
    testWidgets(
      'the focused row is white with black content, a destructive one with #B3261E, and a row never scales',
      (tester) async {
        await openWith(
          tester,
          (c) => showNfMenu<int>(c, actions: actions),
          preset: FormFactorPreset.tv,
        );
        // The first row has focus when the panel opens: white and black.
        expectColor(paintedBox(tester, 'View details').color!, 0xFFF5F5F5);
        expectColor(labelOf(tester, 'View details').color!, 0xFF000000);
        expectColor(glyphsOf(tester, 'View details').single.color!, 0xFF000000);
        // At rest the current row is the tint, the destructive one is red.
        expectColor(paintedBox(tester, 'Mark watched').color!, 0x14E6E6E6);
        expectColor(labelOf(tester, 'Remove from history').color!, 0xFFFF8A8A);
        // The current row, focused: white, and the check turns black.
        expect(await focusRow(tester, 'Mark watched', 1), isTrue);
        expectColor(paintedBox(tester, 'Mark watched').color!, 0xFFF5F5F5);
        expectColor(labelOf(tester, 'Mark watched').color!, 0xFF000000);
        expectColor(glyphsOf(tester, 'Mark watched').single.color!, 0xFF000000);
        // The destructive row, focused: #B3261E on the white, glyph too.
        expect(await focusRow(tester, 'Remove from history', 2), isTrue);
        expectColor(
          paintedBox(tester, 'Remove from history').color!,
          0xFFF5F5F5,
        );
        expectColor(labelOf(tester, 'Remove from history').color!, 0xFFB3261E);
        expectColor(
          glyphsOf(tester, 'Remove from history').single.color!,
          0xFFB3261E,
        );
        for (final label in actions.map((a) => a.label)) {
          expect(visualScale(tester, row(label)), 1.0, reason: label);
        }
      },
    );
  });

  group('menu: a row that is on or off (batch 2, part D)', () {
    for (final preset in [
      FormFactorPreset.phonePortrait,
      FormFactorPreset.desktop,
      FormFactorPreset.tv,
    ]) {
      testWidgets('a press flips its switch there and tells it, and the menu '
          'stays open, ${preset.name}', (tester) async {
        final told = <bool>[];
        var isClosed = false;
        await withSemantics(tester, () async {
          await openWith(
            tester,
            (c) => unawaited(
              showNfMenu<int>(
                c,
                actions: [
                  const NfMenuAction(label: 'Select', value: 1),
                  NfMenuAction.toggle(
                    label: 'Skip some',
                    caption: 'These and those',
                    icon: NfIcons.skipNext,
                    value: 2,
                    isOn: false,
                    onToggled: told.add,
                  ),
                ],
              ).whenComplete(() => isClosed = true),
            ),
            preset: preset,
          );
          void expectIs({required bool isOn}) {
            expect(tester.widget<NfSwitch>(find.byType(NfSwitch)).value, isOn);
            expect(
              tester.getSemantics(row('Skip some')),
              isSemantics(
                label: 'Skip some, These and those',
                hasToggledState: true,
                isToggled: isOn,
                hasEnabledState: true,
                isEnabled: true,
                hasTapAction: true,
              ),
            );
          }

          expect(find.byType(NfSwitch), findsOneWidget);
          expectIs(isOn: false);
          final before = tester.getRect(row('Skip some'));
          final end = tester.getRect(find.byType(NfSwitch));
          expect(before.right, greaterThan(end.right));
          expect(
            tester.getRect(find.text('These and those')).right,
            lessThanOrEqualTo(end.left),
          );

          expect(await focusRow(tester, 'Skip some', 1), isTrue);
          await type(tester, LogicalKeyboardKey.enter);
          await tester.pumpAndSettle();
          expectIs(isOn: true);
          await tester.tap(row('Skip some'));
          await tester.pumpAndSettle();
          expectIs(isOn: false);
          expect(told, [true, false]);
          expect(isClosed, isFalse);
          expect(tester.getRect(row('Skip some')), before);
        });
      });
    }
  });

  group('menu: a row with a caption (plan 3E, Ruling 3E-10)', () {
    testWidgets(
      'the caption takes the row\'s state as the label does: text-2 at rest and on the current row\'s tint, on-white 2 on a focused TV row, white at 38 % on a disabled row',
      (tester) async {
        // At rest, and current: the tint, the label at 600 and the check,
        // with the caption still text-2.
        await pumpKit(
          tester,
          captionedRows(selected: true),
          preset: FormFactorPreset.desktop,
        );
        expectColor(paintedBox(tester, 'Nimbus').color!, 0x14E6E6E6);
        expect(labelOf(tester, 'Nimbus').fontWeight, FontWeight.w600);
        expect(glyphsOf(tester, 'Nimbus').single.icon, NfIcons.check);
        expectColor(labelOf(tester, 'Orbit').color!, 0xFFABABAB);
        // Focused on a TV: the white, the label black and the caption
        // on-white 2, as a field's secondary text is on it.
        await pumpKit(
          tester,
          captionedRows(autofocus: true),
          preset: FormFactorPreset.tv,
        );
        await tester.pump();
        expectColor(paintedBox(tester, 'Nimbus').color!, 0xFFF5F5F5);
        expectColor(labelOf(tester, 'Nimbus').color!, 0xFF000000);
        expectColor(labelOf(tester, 'Orbit').color!, 0xFF3D3D3D);
        // Disabled: the label and the caption alike are white at 38 %.
        await pumpKit(
          tester,
          captionedRows(enabled: false),
          preset: FormFactorPreset.phonePortrait,
        );
        expectColor(labelOf(tester, 'Nimbus').color!, 0x61F5F5F5);
        expectColor(labelOf(tester, 'Orbit').color!, 0x61F5F5F5);
      },
    );

    testWidgets(
      'a disabled row that is focusable when off is a stop, does nothing, is heard as off, and says why in on-white 2 on a focused TV row',
      (tester) async {
        await withSemantics(tester, () async {
          for (final preset in [
            FormFactorPreset.tv,
            FormFactorPreset.desktop,
          ]) {
            await pumpKit(
              tester,
              captionedRows(
                enabled: false,
                focusableWhenOff: true,
                autofocus: true,
              ),
              preset: preset,
            );
            await tester.pump();
            expect(focusedStopId(), 'nimbus');
            expect(
              tester.getSemantics(row('Nimbus')),
              isSemantics(
                label: 'Nimbus, Orbit',
                isButton: true,
                hasEnabledState: true,
                isEnabled: false,
                hasTapAction: false,
              ),
            );
            final tv = preset == FormFactorPreset.tv;
            expectColor(
              labelOf(tester, 'Nimbus').color!,
              tv ? 0xFF5C5C5C : 0x61F5F5F5,
            );
            expectColor(
              labelOf(tester, 'Orbit').color!,
              tv ? 0xFF3D3D3D : 0x61F5F5F5,
            );
            await press(tester, 'O');
            expect(focusedStopId(), 'nimbus');
            await press(tester, 'D');
            expect(focusedStopId(), 'lumen');
            await press(tester, 'U');
            expect(focusedStopId(), 'nimbus');
            // Without it, as before: no stop to land on.
            await pumpKit(
              tester,
              captionedRows(enabled: false),
              preset: preset,
            );
            expect(focusedStopId(), isNot('nimbus'));
          }
        });
      },
    );

    testWidgets(
      'in right-to-left the label and the caption start at the right edge, the caption under the label, and the check is at the left',
      (tester) async {
        await pumpKit(
          tester,
          captionedRows(selected: true),
          preset: FormFactorPreset.phonePortrait,
          direction: TextDirection.rtl,
        );
        final box = tester.getRect(row('Nimbus'));
        final label = tester.getRect(find.text('Nimbus'));
        final caption = tester.getRect(find.text('Orbit'));
        final check = tester.getRect(
          find.descendant(of: row('Nimbus'), matching: find.byType(Icon)),
        );
        // A phone's row keeps its content 16 dp in from each edge.
        expect(box.right - label.right, 16);
        expect(caption.right, label.right);
        expect(caption.top, label.bottom);
        expect(check.left - box.left, 16);
      },
    );

    testWidgets(
      'with a caption the label keeps to one line too, cut with an ellipsis, both heard whole; at 200 % the row grows with its lines and nothing overflows',
      (tester) async {
        const long = 'A Provider Whose Name Runs Far Past Its Row';
        const plugin = 'A Plugin Whose Name Runs Far Past Its Row Too';
        await withSemantics(tester, () async {
          await pumpKit(
            tester,
            captionedRows(captioned: long, caption: plugin, width: 240),
            preset: FormFactorPreset.phonePortrait,
          );
          final text = tester.widget<Text>(find.text(long));
          expect(
            [text.maxLines, text.softWrap, text.overflow],
            [1, false, TextOverflow.ellipsis],
          );
          expect(tester.getSize(row(long)).height, 72);
          expect(
            tester.getSemantics(row(long)),
            isSemantics(label: '$long, $plugin'),
          );
          // At 200 % a phone's two lines are 44 and 32 dp: with the row's 8 dp
          // above and below, 92, past listRow2.
          await pumpKit(
            tester,
            captionedRows(captioned: long, caption: plugin, width: 240),
            preset: FormFactorPreset.phonePortrait,
            textScale: 2.0,
          );
          expect(tester.takeException(), isNull);
          expect(tester.getSize(row(long)).height, 92);
          expect(tester.getSize(row('Lumen')).height, 60);
        });
      },
    );
  });

  // Plan 3E (Task 3E-5; Ruling 3E-39(a)): a one-line label, for a list whose
  // rows sit in slots of one extent, as the provider picker's do.
  group('menu: a one-line row (plan 3E, Ruling 3E-39)', () {
    const long = 'A Provider Whose Name Runs Far Past Its Row';

    /// A row of [long] with no caption, [oneLine] as given, and a row of it
    /// with a caption, in a column 240 wide.
    Widget oneLineRows({required bool oneLine}) => Center(
      child: SizedBox(
        width: 240,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            NfMenuRow(
              label: long,
              onPressed: () {},
              oneLine: oneLine,
              stopId: 'long',
            ),
            NfMenuRow(
              label: 'Nimbus',
              caption: 'Orbit',
              onPressed: () {},
              oneLine: oneLine,
              stopId: 'nimbus',
            ),
          ],
        ),
      ),
    );

    testWidgets(
      'with oneLine a long label keeps to one line, cut with an ellipsis and heard whole, at 1x and 200 %; without it the label wraps and is never cut; a captioned row is the same either way',
      (tester) async {
        final tokens = NfTokens.forDevice(DeviceClass.phone);
        final body = tokens.typography.body;
        // A phone's body line at [scale], as the row lays it out.
        double line(double scale) =>
            (scale * body.fontSize! * body.height! - 1e-9).ceilToDouble();
        for (final scale in [1.0, 2.0]) {
          final reason = '${scale}x';
          await withSemantics(tester, () async {
            await pumpKit(
              tester,
              oneLineRows(oneLine: true),
              preset: FormFactorPreset.phonePortrait,
              textScale: scale,
            );
            expect(tester.takeException(), isNull, reason: reason);
            final text = tester.widget<Text>(find.text(long));
            expect(
              [text.maxLines, text.softWrap, text.overflow],
              [1, false, TextOverflow.ellipsis],
              reason: reason,
            );
            // Cut, and drawn whole on its one line: nothing clipped below.
            final paragraph = tester.renderObject<RenderParagraph>(
              find.text(long),
            );
            expect(paragraph.didExceedMaxLines, isTrue, reason: reason);
            expect(paragraph.size.height, line(scale), reason: reason);
            expect(
              paragraph.size.height,
              paragraph.getMaxIntrinsicHeight(paragraph.size.width),
              reason: reason,
            );
            // menuRow high, or one line and the 8 dp above and below it:
            // 56 at 1x, 60 at 200 %.
            expect(
              tester.getSize(row(long)).height,
              math.max(tokens.sizes.menuRow, 16 + line(scale)),
              reason: reason,
            );
            expect(
              tester.getSemantics(row(long)),
              isSemantics(label: long, isButton: true),
              reason: reason,
            );
            expect(
              tester.getSize(row('Nimbus')).height,
              scale == 1.0 ? tokens.sizes.listRow2 : 92,
              reason: reason,
            );
          });

          // Without it the label wraps onto more lines, and is never cut.
          await pumpKit(
            tester,
            oneLineRows(oneLine: false),
            preset: FormFactorPreset.phonePortrait,
            textScale: scale,
          );
          final wrapped = tester.renderObject<RenderParagraph>(find.text(long));
          expect(
            tester.widget<Text>(find.text(long)).maxLines,
            isNull,
            reason: reason,
          );
          expect(wrapped.didExceedMaxLines, isFalse, reason: reason);
          expect(wrapped.size.height, greaterThan(line(scale)), reason: reason);
          expect(
            tester.getSize(row('Nimbus')).height,
            scale == 1.0 ? tokens.sizes.listRow2 : 92,
            reason: reason,
          );
        }
      },
    );
  });

  // Plan 3E (Task 3E-5; Ruling 3E-40): a row's height, read before it is
  // laid out, for a list whose rows sit in slots of one extent.
  group('menu: a row\'s height (plan 3E, Ruling 3E-40)', () {
    testWidgets(
      'NfMenuRow.heightOf is a row\'s laid-out height at 1x, 1.5x and 2x text, with a caption and without, a glyph and a check making it no higher',
      (tester) async {
        for (final preset in [
          FormFactorPreset.phonePortrait,
          FormFactorPreset.desktop,
          FormFactorPreset.tv,
        ]) {
          for (final scale in [1.0, 1.5, 2.0]) {
            await pumpKit(
              tester,
              Center(
                child: SizedBox(
                  width: 320,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      NfMenuRow(
                        label: 'Nimbus',
                        caption: 'Orbit',
                        oneLine: true,
                        onPressed: () {},
                      ),
                      NfMenuRow(
                        label: 'Lumen',
                        oneLine: true,
                        onPressed: () {},
                      ),
                      NfMenuRow(
                        label: 'Vega',
                        icon: NfIcons.info,
                        selected: true,
                        oneLine: true,
                        onPressed: () {},
                      ),
                      NfMenuRow(
                        label: 'Lyra',
                        caption: 'Orbit',
                        icon: NfIcons.info,
                        selected: true,
                        onPressed: () {},
                      ),
                    ],
                  ),
                ),
              ),
              preset: preset,
              textScale: scale,
            );
            final reason = '${preset.name} ${scale}x';
            final context = tester.element(row('Lumen'));
            final captioned = NfMenuRow.heightOf(context, caption: true);
            final plain = NfMenuRow.heightOf(context);
            expect(tester.takeException(), isNull, reason: reason);
            expect(
              tester.getSize(row('Nimbus')).height,
              captioned,
              reason: reason,
            );
            expect(
              tester.getSize(row('Lyra')).height,
              captioned,
              reason: reason,
            );
            expect(tester.getSize(row('Lumen')).height, plain, reason: reason);
            expect(tester.getSize(row('Vega')).height, plain, reason: reason);
            // A phone at 200 %: two lines of 44 and 32 dp and one of 44, each
            // with 8 dp above and below, past listRow2 and menuRow.
            if (preset == FormFactorPreset.phonePortrait && scale == 2.0) {
              expect([captioned, plain], [92, 60], reason: reason);
            }
          }
        }
      },
    );
  });

  // Plan 3I (Task 3I-4): a row that opens a page, as a picker's Manage
  // extensions does.
  group('menu: a row\'s chevron (plan 3I, Task 3I-4)', () {
    testWidgets(
      'a chevron ends the row, after a check and a hint, points the other way right to left, makes it no higher and is not heard; a row has none unless told',
      (tester) async {
        final semantics = tester.ensureSemantics();
        for (final preset in [
          FormFactorPreset.phonePortrait,
          FormFactorPreset.desktop,
          FormFactorPreset.tv,
        ]) {
          for (final direction in TextDirection.values) {
            await pumpKit(
              tester,
              Center(
                child: SizedBox(
                  width: 320,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      NfMenuRow(
                        label: 'Lumen',
                        icon: NfIcons.puzzle,
                        chevron: true,
                        onPressed: () {},
                      ),
                      NfMenuRow(
                        label: 'Vega',
                        selected: true,
                        hint: 'Del',
                        chevron: true,
                        onPressed: () {},
                      ),
                      NfMenuRow(label: 'Lyra', onPressed: () {}),
                    ],
                  ),
                ),
              ),
              preset: preset,
              direction: direction,
            );
            final reason = '${preset.name} ${direction.name}';
            Finder glyph(String label) => find.descendant(
              of: row(label),
              matching: find.byIcon(NfIcons.chevronForward),
            );
            final context = tester.element(row('Lumen'));
            for (final label in ['Lumen', 'Vega']) {
              final box = tester.getRect(row(label));
              final at = tester.getRect(glyph(label));
              expect(
                direction == TextDirection.ltr
                    ? box.right - at.right
                    : at.left - box.left,
                NfMenuRow.insetOf(context),
                reason: '$reason $label',
              );
              expect(box.height, NfMenuRow.heightOf(context), reason: reason);
            }
            final hint = tester.getRect(find.text('Del'));
            final after = tester.getRect(glyph('Vega'));
            expect(
              direction == TextDirection.ltr
                  ? hint.right < after.left
                  : after.right < hint.left,
              isTrue,
              reason: reason,
            );
            expect(NfIcons.chevronForward.matchTextDirection, isTrue);
            expect(glyph('Lyra'), findsNothing, reason: reason);
            expect(
              tester.getSemantics(row('Lumen')),
              isSemantics(label: 'Lumen', isButton: true),
              reason: reason,
            );
          }
        }
        semantics.dispose();
      },
    );
  });

  // Batch 1 (drawing h1): a row that names a profile.
  testWidgets(
    'a profile\'s row begins with its picture, a sign stands after the name, '
    'and both are heard by what the row says instead',
    (tester) async {
      final semantics = tester.ensureSemantics();
      for (final preset in [
        FormFactorPreset.phonePortrait,
        FormFactorPreset.desktop,
        FormFactorPreset.tv,
      ]) {
        for (final direction in TextDirection.values) {
          await pumpKit(
            tester,
            Center(
              child: SizedBox(
                width: 280,
                child: NfMenuRow(
                  label: 'Maya',
                  face: NfFaceLook.laugh,
                  sign: NfIcons.lock,
                  semanticLabel: 'Maya, asks for a PIN',
                  selected: true,
                  onPressed: () {},
                ),
              ),
            ),
            preset: preset,
            direction: direction,
          );
          final reason = '${preset.name} ${direction.name}';
          final from = [
            tester.getCenter(find.byType(NfFace)).dx,
            tester.getCenter(find.text('Maya')).dx,
            tester.getCenter(find.byIcon(NfIcons.lock)).dx,
            tester.getCenter(find.byIcon(NfIcons.check)).dx,
          ];
          final sorted = [...from]..sort();
          expect(
            from,
            direction == TextDirection.ltr ? sorted : sorted.reversed,
            reason: reason,
          );
          expect(
            tester.getSemantics(find.byType(NfMenuRow)),
            isSemantics(label: 'Maya, asks for a PIN', isButton: true),
            reason: reason,
          );
        }
      }
      semantics.dispose();
    },
  );

  // Plan 3F (Task 3F-10; Ruling 3F-67): a row's inset, read by a list that
  // lays something other than a row in a row's slot, as a skeleton's bar or a
  // line, so that it starts where the rows' labels start.
  group('menu: a row\'s inset (plan 3F, Ruling 3F-67)', () {
    testWidgets(
      'NfMenuRow.insetOf is where a row\'s label starts from its start edge, in a list and in a popover: 16 dp on a phone, 12 on a tablet, a desktop and a TV, both ways',
      (tester) async {
        for (final (preset, inset) in [
          (FormFactorPreset.phonePortrait, 16.0),
          (FormFactorPreset.tabletPortrait, 12.0),
          (FormFactorPreset.desktop, 12.0),
          (FormFactorPreset.tv, 12.0),
        ]) {
          for (final direction in TextDirection.values) {
            for (final popover in [false, true]) {
              await pumpKit(
                tester,
                Center(
                  child: SizedBox(
                    width: 320,
                    child: NfMenuRow(
                      label: 'Lumen',
                      oneLine: true,
                      popover: popover,
                      onPressed: () {},
                    ),
                  ),
                ),
                preset: preset,
                direction: direction,
              );
              final reason =
                  '${preset.name} ${direction.name}, popover: $popover';
              final box = tester.getRect(row('Lumen'));
              final label = tester.getRect(find.text('Lumen'));
              expect(
                NfMenuRow.insetOf(tester.element(row('Lumen'))),
                inset,
                reason: reason,
              );
              expect(
                direction == TextDirection.ltr
                    ? label.left - box.left
                    : box.right - label.right,
                inset,
                reason: reason,
              );
            }
          }
        }
      },
    );
  });

  // Plan 6A (Task 6A-2; Rulings 6A-R6 and 6A-R7): an option of the kit's
  // picker, whose label and line wrap and are never cut, and its height, which
  // the picker's lazy list reads before a row is laid out.
  group('menu: a row whose caption wraps (plan 6A, Ruling 6A-R7)', () {
    const label = 'Hide the sources that fall below the preference';
    const line =
        'Only sources at or above your preferred quality are shown. Falls back '
        'to all sources if nothing qualifies.';

    /// Pumps a row of [label] over [line], [width] wide on a phone, and gives
    /// the two paragraphs it draws and the row's box.
    Future<({RenderParagraph label, RenderParagraph caption, Rect box})> drawn(
      WidgetTester tester, {
      required int? captionLines,
      int? labelLines,
      bool oneLine = false,
      double width = 300,
      double textScale = 1.0,
    }) async {
      await pumpKit(
        tester,
        Center(
          child: SizedBox(
            width: width,
            child: NfMenuRow(
              label: label,
              caption: line,
              captionLines: captionLines,
              labelLines: labelLines,
              oneLine: oneLine,
              onPressed: () {},
            ),
          ),
        ),
        preset: FormFactorPreset.phonePortrait,
        textScale: textScale,
      );
      expect(tester.takeException(), isNull, reason: '${textScale}x');
      return (
        label: tester.renderObject<RenderParagraph>(find.text(label)),
        caption: tester.renderObject<RenderParagraph>(find.text(line)),
        box: tester.getRect(row(label)),
      );
    }

    testWidgets(
      'with captionLines null the label and the caption take all the lines they need, one under the other, at 1x and 200 %, and are heard once and whole',
      (tester) async {
        await withSemantics(tester, () async {
          for (final (scale, labelLine, captionLine) in [
            (1.0, 22, 16),
            (2.0, 44, 32),
          ]) {
            final reason = '${scale}x';
            final (:label, :caption, :box) = await drawn(
              tester,
              captionLines: null,
              textScale: scale,
            );
            // More than a line each, and nothing cut.
            expect(
              [label.didExceedMaxLines, caption.didExceedMaxLines],
              [false, false],
              reason: reason,
            );
            expect(
              label.size.height,
              greaterThanOrEqualTo(2 * labelLine),
              reason: reason,
            );
            expect(
              caption.size.height,
              greaterThanOrEqualTo(2 * captionLine),
              reason: reason,
            );
            // The row is as high as they are, with its 8 dp above and below.
            final (over, under) = (
              label.localToGlobal(Offset.zero) & label.size,
              caption.localToGlobal(Offset.zero) & caption.size,
            );
            expect(
              [over.top - box.top, under.top - over.bottom],
              [8, 0],
              reason: reason,
            );
            expect(box.bottom - under.bottom, 8, reason: reason);
            expect(
              tester.getSemantics(find.byType(NfMenuRow)),
              isSemantics(
                label: 'Hide the sources that fall below the preference, $line',
                isButton: true,
              ),
              reason: reason,
            );
          }
        });
      },
    );

    testWidgets(
      'captionLines 2 ends the caption after its second line, and oneLine still keeps the label to one',
      (tester) async {
        final two = await drawn(tester, captionLines: 2, width: 240);
        expect(two.caption.size.height, 32);
        expect(two.caption.didExceedMaxLines, isTrue);
        expect(two.label.didExceedMaxLines, isFalse);
        expect(two.label.size.height, greaterThan(22));

        final one = await drawn(tester, captionLines: null, oneLine: true);
        expect(one.label.size.height, 22);
        expect(one.label.didExceedMaxLines, isTrue);
        expect(one.caption.didExceedMaxLines, isFalse);
        expect(one.caption.size.height, greaterThan(16));
      },
    );

    testWidgets(
      'labelLines lets the label wrap over a caption of one line, and ends it after those',
      (tester) async {
        final all = await drawn(tester, captionLines: 1, labelLines: 3);
        expect(all.label.size.height, 44);
        expect(all.label.didExceedMaxLines, isFalse);
        expect(all.caption.size.height, 16);
        expect(all.caption.didExceedMaxLines, isTrue);

        final cut = await drawn(
          tester,
          captionLines: 1,
          labelLines: 2,
          width: 160,
        );
        expect(cut.label.size.height, 44);
        expect(cut.label.didExceedMaxLines, isTrue);
        final row = tester.widget<NfMenuRow>(find.byType(NfMenuRow));
        expect(
          row.heightIn(tester.element(find.byType(NfMenuRow)), 160),
          cut.box.height,
        );
      },
    );

    // The widths of the picker's rows: a phone's sheet, a tablet's popover, a
    // desktop's dialog and a TV's panel.
    for (final (preset, width) in [
      (FormFactorPreset.phonePortrait, 366.0),
      (FormFactorPreset.tabletPortrait, 288.0),
      (FormFactorPreset.desktop, 528.0),
      (FormFactorPreset.tv, 336.0),
    ]) {
      testWidgets(
        'NfMenuRow.heightIn is the height a row is laid out at: one line, two, wrapped ones and a word longer than the row, with a glyph and a check, at 1x and 200 %, bold text on and off · ${preset.name}',
        (tester) async {
          const word =
              'Rindfleischetikettierungsüberwachungsaufgabenübertragungsgesetz'
              'Rindfleischetikettierungsüberwachungsaufgabenübertragungsgesetz';
          final rows = [
            for (final popover in [false, true])
              for (final (label, caption) in [
                ('English', null),
                ('English', 'Inglés'),
                (label, null),
                ('English', line),
                (label, line),
                (word, null),
                (word, word),
              ])
                for (final marked in [false, true])
                  for (final captionLines
                      in caption == null ? [1] : [null, 2, 1])
                    NfMenuRow(
                      label: label,
                      caption: caption,
                      captionLines: captionLines,
                      icon: marked ? NfIcons.info : null,
                      selected: marked,
                      popover: popover,
                      onPressed: () {},
                    ),
            NfMenuRow(label: label, oneLine: true, onPressed: () {}),
            const NfMenuRow(label: label, onPressed: null),
          ];
          for (final bold in [false, true]) {
            for (final scale in [1.0, 2.0]) {
              tester.platformDispatcher.accessibilityFeaturesTestValue =
                  FakeAccessibilityFeatures(boldText: bold);
              addTearDown(
                tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
              );
              // Room to be as high as they like: nothing holds a row to a
              // height it was told.
              await pumpKit(
                tester,
                SingleChildScrollView(
                  child: Align(
                    child: SizedBox(
                      width: width,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: rows,
                      ),
                    ),
                  ),
                ),
                preset: preset,
                textScale: scale,
              );
              expect(tester.takeException(), isNull);
              final context = tester.element(find.byType(Column).first);
              expect(MediaQuery.boldTextOf(context), bold);
              for (final (index, row) in rows.indexed) {
                expect(
                  row.heightIn(context, width),
                  tester.getSize(find.byWidget(row)).height,
                  reason:
                      'row $index at ${scale}x, bold $bold: ${row.label}, '
                      '${row.caption}, ${row.captionLines} lines, '
                      '${row.selected == true ? 'marked' : 'plain'}',
                );
              }
              // The rows do wrap, so the measure had lines to count.
              final wrapped = rows.where(
                (row) => row.caption == word && row.captionLines == null,
              );
              expect(wrapped, hasLength(4));
              for (final row in wrapped) {
                expect(
                  row.heightIn(context, width),
                  greaterThan(NfMenuRow.heightOf(context, caption: true)),
                );
              }
            }
          }
        },
      );
    }
  });

  group('menu: cost and motion', () {
    testWidgets(
      'a pointer over the rows rebuilds the rows it touches and what is inside them, and nothing above',
      (tester) async {
        final rebuilt = <Element>[];
        debugOnRebuildDirtyWidget = (element, builtOnce) =>
            rebuilt.add(element);
        addTearDown(() => debugOnRebuildDirtyWidget = null);
        await openWith(
          tester,
          (c) => showNfMenu<int>(c, actions: actions),
          preset: FormFactorPreset.desktop,
        );
        // The first pointer to come connects a mouse, which the form factor
        // scope far above hears; the hovers that follow are what is measured.
        await hover(tester, row('View details'));
        rebuilt.clear();
        await hover(tester, row('Mark watched'));
        await hover(tester, row('Remove from history'));
        expect(
          rebuilt.map((e) => e.widget).whereType<NfInteractive>(),
          isNotEmpty,
        );
        // Everything that rebuilt is a row's control or sits below one.
        for (final element in rebuilt) {
          expect(
            element.widget is NfInteractive ||
                element.findAncestorWidgetOfExactType<NfInteractive>() != null,
            isTrue,
            reason: '${element.widget.runtimeType} rebuilt above a row',
          );
        }
      },
    );

    testWidgets(
      'no text of a menu or an alert is underlined, whatever Material a surface does or does not bring (1C Ruling 62)',
      (tester) async {
        for (final (preset, surface, open)
            in <(FormFactorPreset, Type, void Function(BuildContext))>[
              (
                FormFactorPreset.desktop,
                NfPopoverSurface,
                (c) => showNfMenu<int>(c, actions: actions),
              ),
              (
                FormFactorPreset.phonePortrait,
                NfSheetSurface,
                (c) =>
                    showNfMenu<int>(c, actions: actions, title: 'Glass Harbor'),
              ),
              (
                FormFactorPreset.tv,
                NfTvPanelSurface,
                (c) =>
                    showNfMenu<int>(c, actions: actions, title: 'Glass Harbor'),
              ),
              (
                FormFactorPreset.desktop,
                NfDialogSurface,
                (c) => confirmNf(
                  c,
                  title: 'Clear all history?',
                  body: 'This cannot be undone.',
                  confirmLabel: 'Clear all',
                  danger: true,
                ),
              ),
            ]) {
          await openWith(tester, open, preset: preset);
          final texts = find.descendant(
            of: find.byType(surface),
            matching: find.byType(RichText),
          );
          expect(texts, findsWidgets, reason: '$surface');
          for (final paragraph in tester.renderObjectList<RenderParagraph>(
            texts,
          )) {
            final decoration = paragraph.text.style?.decoration;
            expect(
              decoration == null || decoration == TextDecoration.none,
              isTrue,
              reason: '$surface: "${paragraph.text.toPlainText()}"',
            );
          }
        }
      },
    );

    testWidgets(
      'at rest a menu and an alert schedule no frame and run no ticker',
      (tester) async {
        final opens = <(String, FormFactorPreset, void Function(BuildContext))>[
          (
            'menu',
            FormFactorPreset.desktop,
            (c) => showNfMenu<int>(c, actions: actions),
          ),
          (
            'sheet menu',
            FormFactorPreset.phonePortrait,
            (c) => showNfMenu<int>(c, actions: actions, title: 'Glass Harbor'),
          ),
          (
            'tv menu',
            FormFactorPreset.tv,
            (c) => showNfMenu<int>(c, actions: actions),
          ),
          (
            'alert',
            FormFactorPreset.phonePortrait,
            (c) => confirmNf(c, title: 'Sure?', confirmLabel: 'Yes'),
          ),
        ];
        for (final (name, preset, open) in opens) {
          await openWith(tester, open, preset: preset);
          // pumpAndSettle returns only when no frame is scheduled, so it proves
          // nothing; a bounded pump does.
          await tester.pump(const Duration(seconds: 5));
          expect(
            [
              tester.binding.hasScheduledFrame,
              tester.binding.transientCallbackCount,
            ],
            [false, 0],
            reason: name,
          );
        }
      },
    );

    testWidgets(
      'with Reduce Motion on, a menu and an alert only fade: nothing slides or scales',
      (tester) async {
        for (final (preset, surface, open)
            in <(FormFactorPreset, Type, void Function(BuildContext))>[
              (
                FormFactorPreset.desktop,
                NfPopoverSurface,
                (c) => showNfMenu<int>(c, actions: actions),
              ),
              (
                FormFactorPreset.phonePortrait,
                NfSheetSurface,
                (c) => showNfMenu<int>(c, actions: actions),
              ),
              (
                FormFactorPreset.tv,
                NfTvPanelSurface,
                (c) => showNfMenu<int>(c, actions: actions),
              ),
              (
                FormFactorPreset.desktop,
                NfDialogSurface,
                (c) => confirmNf(c, title: 'Sure?', confirmLabel: 'Yes'),
              ),
            ]) {
          await pumpKit(
            tester,
            Builder(
              builder: (c) => NfButton(
                label: 'Open',
                stopId: 'opener',
                autofocus: true,
                onPressed: () => open(c),
              ),
            ),
            preset: preset,
            reduceMotion: true,
          );
          await tester.sendKeyEvent(LogicalKeyboardKey.enter);
          await tester.pump();
          // Part way in, each is part faded and already where it ends: a sheet
          // and a panel are carried nowhere, and a popover and an alert are
          // at their full size (1C-18 review).
          for (final step in [0, 80, 80]) {
            await tester.pump(Duration(milliseconds: step));
            final reason = '$surface at $step ms';
            if (surface == NfSheetSurface || surface == NfTvPanelSurface) {
              expect(carried(tester, surface), Offset.zero, reason: reason);
            } else {
              expect(grown(tester, surface).scale, 1.0, reason: reason);
            }
          }
          expect(
            above<FadeTransition>(tester, surface).opacity.value,
            inExclusiveRange(0.0, 1.0),
            reason: '$surface',
          );
          await tester.pumpAndSettle();
          Navigator.of(tester.element(find.byType(surface))).pop();
          await tester.pumpAndSettle();
        }
      },
    );
  });

  group('confirm', () {
    testWidgets(
      'its padding is the alert\'s, not the dialog\'s: the title and the buttons keep 24·24·24·20 from the edge on a phone, 28·28·28·24 on a tablet and a desktop, 28 all round on a TV, and the buttons reach 4 dp into the end padding off a TV (1C Ruling 128)',
      (tester) async {
        for (final (preset, start, top, end, bottom, pull) in [
          (FormFactorPreset.phonePortrait, 24.0, 24.0, 24.0, 20.0, 4.0),
          (FormFactorPreset.tabletPortrait, 28.0, 28.0, 28.0, 24.0, 4.0),
          (FormFactorPreset.desktop, 28.0, 28.0, 28.0, 24.0, 4.0),
          (FormFactorPreset.tv, 28.0, 28.0, 28.0, 28.0, 0.0),
        ]) {
          await openWith(
            tester,
            (c) => confirmNf(c, title: 'Sure?', confirmLabel: 'Yes'),
            preset: preset,
          );
          final reason = preset.name;
          final dialog = tester.getRect(find.byType(NfDialogSurface));
          final title = tester.getRect(find.text('Sure?'));
          final cancel = tester.getRect(
            find.widgetWithText(NfButton, 'Cancel'),
          );
          final confirm = tester.getRect(find.widgetWithText(NfButton, 'Yes'));
          expect(title.left - dialog.left, start, reason: reason);
          expect(title.top - dialog.top, top, reason: reason);
          expect(dialog.bottom - confirm.bottom, bottom, reason: reason);
          if (preset == FormFactorPreset.tv) {
            // A TV's buttons start at the start edge.
            expect(cancel.left - dialog.left, start, reason: reason);
          } else {
            // Off a TV they end `pull` into the end padding.
            expect(dialog.right - confirm.right, end - pull, reason: reason);
          }
        }
      },
    );

    testWidgets(
      'the title is the large title, the body is text-2 in the body style, and there is no disc',
      (tester) async {
        for (final preset in [
          FormFactorPreset.phonePortrait,
          FormFactorPreset.desktop,
          FormFactorPreset.tv,
        ]) {
          await openWith(
            tester,
            (c) => confirmNf(
              c,
              title: 'Delete download?',
              body: 'It will be removed from this device.',
              confirmLabel: 'Delete',
              danger: true,
            ),
            preset: preset,
          );
          final tokens = tester.element(find.byType(NfDialogSurface)).nf;
          final title = tester.widget<Text>(find.text('Delete download?'));
          expect(title.style!.fontSize, tokens.typography.titleL.fontSize);
          expectColor(title.style!.color!, 0xFFF5F5F5);
          final body = tester.widget<Text>(
            find.text('It will be removed from this device.'),
          );
          expect(body.style!.fontSize, tokens.typography.body.fontSize);
          expect(body.style!.fontWeight, FontWeight.w400);
          expectColor(body.style!.color!, 0xFFABABAB);
          expect(
            find.descendant(
              of: find.byType(NfDialogSurface),
              matching: find.byType(Icon),
            ),
            findsNothing,
            reason: preset.name,
          );
        }
        // No body, no body text, and the buttons still sit under the title.
        await openWith(
          tester,
          (c) => confirmNf(c, title: 'Sure?', confirmLabel: 'Yes'),
          preset: FormFactorPreset.desktop,
        );
        expect(
          tester.getTopLeft(find.widgetWithText(NfButton, 'Cancel')).dy,
          greaterThan(tester.getBottomLeft(find.text('Sure?')).dy),
        );
      },
    );

    testWidgets(
      'the alert\'s parts lie as FB-ALERT draws them: the body 16 dp under the title (12 on a TV), the buttons 24 under the body (20 on a TV), and under the title when there is no body (1C Ruling 128)',
      (tester) async {
        for (final (preset, titleGap, buttonsGap) in [
          (FormFactorPreset.desktop, 16.0, 24.0),
          (FormFactorPreset.phonePortrait, 16.0, 24.0),
          (FormFactorPreset.tv, 12.0, 20.0),
        ]) {
          await openWith(
            tester,
            (c) => confirmNf(
              c,
              title: 'Delete download?',
              body: 'It will be removed from this device.',
              confirmLabel: 'Delete',
            ),
            preset: preset,
          );
          final title = tester.getRect(find.text('Delete download?'));
          final body = tester.getRect(
            find.text('It will be removed from this device.'),
          );
          final cancel = tester.getRect(
            find.widgetWithText(NfButton, 'Cancel'),
          );
          expect(body.top - title.bottom, titleGap, reason: preset.name);
          expect(cancel.top - body.bottom, buttonsGap, reason: preset.name);
          // The body keeps to the padding, as the title does: only the buttons
          // reach into it.
          expect(
            [body.left, body.right],
            [title.left, title.right],
            reason: preset.name,
          );
          await openWith(
            tester,
            (c) => confirmNf(c, title: 'Delete?', confirmLabel: 'Delete'),
            preset: preset,
          );
          expect(
            tester.getTopLeft(find.widgetWithText(NfButton, 'Cancel')).dy -
                tester.getBottomLeft(find.text('Delete?')).dy,
            buttonsGap,
            reason: '${preset.name}: no body',
          );
        }
      },
    );

    testWidgets(
      'off a TV Cancel is a text button and the action is filled when it is harmless and danger text when it is destructive, both at the end 8 dp apart (1C Ruling 129)',
      (tester) async {
        for (final (preset, end) in [
          (FormFactorPreset.desktop, 28.0),
          (FormFactorPreset.phonePortrait, 24.0),
        ]) {
          for (final danger in [true, false]) {
            await openWith(
              tester,
              (c) => confirmNf(
                c,
                title: 'Clear all history?',
                confirmLabel: 'Clear all',
                danger: danger,
              ),
              preset: preset,
            );
            final reason = '${preset.name} danger: $danger';
            final dialog = tester.getRect(find.byType(NfDialogSurface));
            final cancelBox = find.widgetWithText(NfButton, 'Cancel');
            final confirmBox = find.widgetWithText(NfButton, 'Clear all');
            final cancel = tester.getRect(cancelBox);
            final confirm = tester.getRect(confirmBox);
            // At the end of the alert, in reading order, 8 dp apart, the last
            // reaching 4 dp into the end padding.
            expect(dialog.right - confirm.right, end - 4, reason: reason);
            expect(confirm.left - cancel.right, 8, reason: reason);
            // Cancel is a text button.
            expect(surfaceColor(tester, cancelBox), isNull, reason: reason);
            expectColor(
              tester.widget<Text>(find.text('Cancel')).style!.color!,
              0xFFF5F5F5,
            );
            final label = tester.widget<Text>(find.text('Clear all')).style!;
            if (danger) {
              expect(surfaceColor(tester, confirmBox), isNull, reason: reason);
              expectColor(label.color!, 0xFFFF8A8A);
            } else {
              // Filled #F5F5F5 with black, as Install and Update Now are.
              expectColor(surfaceColor(tester, confirmBox)!, 0xFFF5F5F5);
              expectColor(label.color!, 0xFF000000);
            }
          }
        }
      },
    );

    testWidgets('in right-to-left the buttons end at the left, Cancel first', (
      tester,
    ) async {
      await openWith(
        tester,
        (c) => confirmNf(
          c,
          title: 'Clear all history?',
          confirmLabel: 'Clear all',
          danger: true,
        ),
        preset: FormFactorPreset.desktop,
        direction: TextDirection.rtl,
      );
      final dialog = tester.getRect(find.byType(NfDialogSurface));
      final cancel = tester.getRect(find.widgetWithText(NfButton, 'Cancel'));
      final confirm = tester.getRect(
        find.widgetWithText(NfButton, 'Clear all'),
      );
      // The end is the left, and the buttons reach 4 dp into its padding.
      expect(confirm.left - dialog.left, 28 - 4);
      expect(cancel.left - confirm.right, 8);
    });

    testWidgets(
      'on a TV the buttons start at the start edge, M, tonal at rest: the action danger-tonal when destructive, 12 dp apart, and the one with focus is white',
      (tester) async {
        for (final danger in [true, false]) {
          await openWith(
            tester,
            (c) => confirmNf(
              c,
              title: 'Remove Nimbus?',
              confirmLabel: 'Remove',
              danger: danger,
            ),
            preset: FormFactorPreset.tv,
          );
          final reason = 'danger: $danger';
          final dialog = tester.getRect(find.byType(NfDialogSurface));
          final cancel = tester.getRect(
            find.widgetWithText(NfButton, 'Cancel'),
          );
          final confirm = tester.getRect(
            find.widgetWithText(NfButton, 'Remove'),
          );
          expect(cancel.left, dialog.left + 28, reason: reason);
          expect(confirm.left - cancel.right, 12, reason: reason);
          expect([cancel.height, confirm.height], [30, 30]);
          // A destructive alert starts on Cancel, and a harmless one on its
          // action: that one is white, and the other is at rest.
          final focused = danger ? 'Cancel' : 'Remove';
          final resting = danger ? 'Remove' : 'Cancel';
          expectColor(
            surfaceColor(tester, find.widgetWithText(NfButton, focused))!,
            0xFFF5F5F5,
          );
          final fill = surfaceColor(
            tester,
            find.widgetWithText(NfButton, resting),
          )!;
          final label = tester.widget<Text>(find.text(resting)).style!.color!;
          if (danger) {
            expectColor(fill, 0x24FF5D5D);
            expectColor(label, 0xFFFF8A8A);
          } else {
            expectColor(fill, 0xFF232323);
            expectColor(label, 0xFFF5F5F5);
          }
        }
      },
    );

    testWidgets(
      'Cancel has focus when the alert opens, off a TV, and on a TV when it is destructive; a harmless alert on a TV starts on its action (TVN-43; 1C Ruling 130)',
      (tester) async {
        for (final (preset, danger, stop) in [
          (FormFactorPreset.desktop, false, 'confirm.cancel'),
          (FormFactorPreset.desktop, true, 'confirm.cancel'),
          (FormFactorPreset.phonePortrait, false, 'confirm.cancel'),
          (FormFactorPreset.tv, true, 'confirm.cancel'),
          (FormFactorPreset.tv, false, 'confirm.ok'),
        ]) {
          late Future<bool> result;
          await openWith(
            tester,
            (c) => result = confirmNf(
              c,
              title: 'Download now?',
              confirmLabel: 'Download now',
              danger: danger,
            ),
            preset: preset,
          );
          final reason = '${preset.name} danger: $danger';
          expect(focusedStopId(), stop, reason: reason);
          // Enter does what the focused button says.
          await tester.sendKeyEvent(LogicalKeyboardKey.enter);
          expect(await result, stop == 'confirm.ok', reason: reason);
        }
      },
    );

    testWidgets(
      'startOnCancel puts the focus on Cancel however harmless the action, on a TV too, whose action is one press away and looks as it did',
      (tester) async {
        for (final preset in [
          FormFactorPreset.phonePortrait,
          FormFactorPreset.desktop,
          FormFactorPreset.tv,
        ]) {
          for (final danger in [false, true]) {
            for (final (keys, confirmed) in [('O', false), ('R O', true)]) {
              late Future<bool> result;
              await openWith(
                tester,
                (c) => result = confirmNf(
                  c,
                  title: 'Leave without a backup?',
                  confirmLabel: 'Leave',
                  danger: danger,
                  startOnCancel: true,
                ),
                preset: preset,
              );
              final reason = '${preset.name} danger: $danger, $keys';
              expect(focusedStopId(), 'confirm.cancel', reason: reason);
              if (preset.isTv && !danger) {
                final action = find.widgetWithText(NfButton, 'Leave');
                expectColor(surfaceColor(tester, action)!, 0xFF232323);
              }
              await press(tester, keys);
              expect(await result, confirmed, reason: reason);
            }
          }
        }
      },
    );

    testWidgets(
      'bodyNow: the body follows it while the alert is open, is a live region, and the focus stays',
      (tester) async {
        final says = ValueNotifier('Removes the repository.');
        addTearDown(says.dispose);
        for (final preset in [
          FormFactorPreset.phonePortrait,
          FormFactorPreset.tv,
        ]) {
          says.value = 'Removes the repository.';
          late Future<bool> result;
          await openWith(
            tester,
            (c) => result = confirmNf(
              c,
              title: 'Remove it?',
              bodyNow: says,
              confirmLabel: 'Remove',
              danger: true,
            ),
            preset: preset,
          );
          expect(find.text('Removes the repository.'), findsOneWidget);
          await press(tester, 'R');
          expectFocus('confirm.ok');
          says.value = 'Removes the repository and 3 providers.';
          await tester.pumpAndSettle();
          expect(find.text('Removes the repository.'), findsNothing);
          final body = find.text('Removes the repository and 3 providers.');
          expect(
            tester.getSemantics(body),
            isSemantics(isLiveRegion: true),
            reason: preset.name,
          );
          expectFocus('confirm.ok');
          await press(tester, 'O');
          expect(await result, isTrue, reason: preset.name);
        }
      },
    );

    testWidgets(
      'settle: for so long neither button takes a key or a tap, and then each does; Esc closes it at once',
      (tester) async {
        // The alert stands long before that.
        const settle = Duration(seconds: 5);
        for (final preset in [
          FormFactorPreset.phonePortrait,
          FormFactorPreset.desktop,
          FormFactorPreset.tv,
        ]) {
          bool? answer;
          Future<void> open() => openWith(
            tester,
            (c) => unawaited(
              confirmNf(
                c,
                title: 'Delete it?',
                confirmLabel: 'Delete',
                danger: true,
                settle: settle,
              ).then((value) => answer = value),
            ),
            preset: preset,
          );

          await open();
          expectFocus('confirm.cancel');
          await press(tester, 'O');
          await tester.tap(find.text('Delete'));
          await tester.pumpAndSettle();
          expect(answer, isNull, reason: preset.name);
          expect(find.text('Delete it?'), findsOneWidget);
          await tester.pump(settle);
          await tester.tap(find.text('Delete'));
          await tester.pumpAndSettle();
          expect(answer, isTrue, reason: preset.name);

          answer = null;
          await open();
          await tester.sendKeyEvent(LogicalKeyboardKey.escape);
          await tester.pumpAndSettle();
          expect(answer, isFalse, reason: preset.name);
        }
      },
    );

    testWidgets(
      'Cancel is the stop confirm.cancel and the action confirm.ok; Tab and the arrows go between them and stay inside',
      (tester) async {
        await openWith(
          tester,
          (c) => confirmNf(c, title: 'Sure?', confirmLabel: 'Yes'),
          preset: FormFactorPreset.desktop,
        );
        expect(focusedStopId(), 'confirm.cancel');
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        expect(focusedStopId(), 'confirm.ok');
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        expect(focusedStopId(), 'confirm.cancel');
        await press(tester, 'R');
        expect(focusedStopId(), 'confirm.ok');
        await press(tester, 'R R U D');
        expect(focusedStopId(), 'confirm.ok');
      },
    );

    testWidgets(
      'the action returns true by Enter and by a tap; Cancel, Esc, Back and the scrim return false',
      (tester) async {
        late Future<bool> result;
        Future<void> open({
          FormFactorPreset preset = FormFactorPreset.desktop,
        }) => openWith(
          tester,
          (c) => result = confirmNf(
            c,
            title: 'Clear all history?',
            confirmLabel: 'Clear all',
            danger: true,
          ),
          preset: preset,
        );

        await open();
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        expect(await result, isTrue);
        await tester.pumpAndSettle();
        expect(focusedStopId(), 'opener');

        await open();
        await tester.tap(find.widgetWithText(NfButton, 'Clear all'));
        await tester.pumpAndSettle();
        expect(await result, isTrue);

        await open();
        await tester.tap(find.widgetWithText(NfButton, 'Cancel'));
        await tester.pumpAndSettle();
        expect(await result, isFalse);

        await open();
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();
        expect(await result, isFalse);
        expect(focusedStopId(), 'opener');

        await open();
        await tester.tapAt(const Offset(10, 10));
        await tester.pumpAndSettle();
        expect(await result, isFalse);

        await open(preset: FormFactorPreset.phonePortrait);
        await press(tester, 'B');
        await tester.pumpAndSettle();
        expect(await result, isFalse);

        await open(preset: FormFactorPreset.tv);
        await press(tester, 'R O');
        expect(await result, isTrue);
      },
    );

    testWidgets(
      'opened by a tap, the alert has the same button focused all the same, with nothing to show it: a key then does what that button says (1C Ruling 130)',
      (tester) async {
        for (final (preset, danger, stop) in [
          (FormFactorPreset.phonePortrait, true, 'confirm.cancel'),
          (FormFactorPreset.phonePortrait, false, 'confirm.cancel'),
          (FormFactorPreset.tv, true, 'confirm.cancel'),
          (FormFactorPreset.tv, false, 'confirm.ok'),
        ]) {
          late Future<bool> result;
          await pumpKit(
            tester,
            Builder(
              builder: (c) => NfButton(
                label: 'Open',
                stopId: 'opener',
                onPressed: () => result = confirmNf(
                  c,
                  title: 'Clear all history?',
                  confirmLabel: 'Clear all',
                  danger: danger,
                ),
              ),
            ),
            preset: preset,
          );
          await tester.tap(find.widgetWithText(NfButton, 'Open'));
          await tester.pumpAndSettle();
          final reason = '${preset.name} danger: $danger';
          final focused = find.widgetWithText(
            NfButton,
            stop == 'confirm.ok' ? 'Clear all' : 'Cancel',
          );
          // A ring off a TV, the white fill on one: neither is drawn.
          expect(
            [
              focusedStopId(),
              preset == FormFactorPreset.tv
                  ? surfaceColor(tester, focused) == const Color(0xFFF5F5F5)
                  : ringVisible(tester, focused),
            ],
            [stop, false],
            reason: reason,
          );
          await tester.sendKeyEvent(LogicalKeyboardKey.enter);
          expect(await result, stop == 'confirm.ok', reason: reason);
        }
      },
    );

    testWidgets(
      'a held Enter that opened the alert confirms nothing: Cancel stays focused and the alert open (1D Ruling 13)',
      (tester) async {
        Future<bool>? result;
        await pumpKit(
          tester,
          Builder(
            builder: (c) => NfButton(
              label: 'Open',
              stopId: 'opener',
              autofocus: true,
              onPressed: () =>
                  result = confirmNf(c, title: 'Sure?', confirmLabel: 'Yes'),
            ),
          ),
          preset: FormFactorPreset.desktop,
        );
        await tester.sendKeyDownEvent(LogicalKeyboardKey.enter);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        for (var i = 0; i < 3; i++) {
          await tester.sendKeyRepeatEvent(LogicalKeyboardKey.enter);
          await tester.pump(const Duration(milliseconds: 50));
        }
        await tester.sendKeyUpEvent(LogicalKeyboardKey.enter);
        await tester.pumpAndSettle();
        var done = false;
        unawaited(result!.then((_) => done = true));
        await tester.pump();
        expect(
          [
            done,
            find.byType(NfDialogSurface).evaluate().length,
            focusedStopId(),
          ],
          [false, 1, 'confirm.cancel'],
        );
      },
    );

    testWidgets(
      'Cancel says what the app\'s localisation says, unless the caller gives a label',
      (tester) async {
        await openWith(
          tester,
          (c) => confirmNf(c, title: 'Sure?', confirmLabel: 'Yes'),
          preset: FormFactorPreset.desktop,
        );
        expect(find.widgetWithText(NfButton, 'Cancel'), findsOneWidget);
        await openWith(
          tester,
          (c) => confirmNf(
            c,
            title: 'Sure?',
            confirmLabel: 'Yes',
            cancelLabel: 'Keep it',
          ),
          preset: FormFactorPreset.desktop,
        );
        expect(find.widgetWithText(NfButton, 'Keep it'), findsOneWidget);
        expect(find.text('Cancel'), findsNothing);
      },
    );

    testWidgets(
      'Cancel says what the app\'s localisation says in a language that is not English too',
      (tester) async {
        late String german;
        await pumpNf(
          tester,
          Builder(
            builder: (c) {
              german = MaterialLocalizations.of(c).cancelButtonLabel;
              return NfButton(
                label: 'Open',
                stopId: 'opener',
                autofocus: true,
                onPressed: () => unawaited(
                  confirmNf(c, title: 'Sure?', confirmLabel: 'Yes'),
                ),
              );
            },
          ),
          preset: FormFactorPreset.desktop,
          locale: const Locale('de'),
          theme: NfTheme.build(device: DeviceClass.desktop),
        );
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pumpAndSettle();
        // The pumped locale is German, so the label is not the English one.
        expect(german, isNot('Cancel'));
        expect(find.widgetWithText(NfButton, german), findsOneWidget);
        expect(find.text('Cancel'), findsNothing);
      },
    );

    testWidgets(
      'a screen reader reads the title, the body, Cancel, the action and the dismiss action of the scrim; the dialog is named by its title',
      (tester) async {
        await withSemantics(tester, () async {
          await openWith(
            tester,
            (c) => confirmNf(
              c,
              title: 'Clear all history?',
              body: 'This cannot be undone.',
              confirmLabel: 'Clear all',
              danger: true,
            ),
            preset: FormFactorPreset.desktop,
          );
          expect(reads(tester), [
            'Clear all history?',
            'This cannot be undone.',
            'Cancel',
            'Clear all',
            'Dismiss',
          ]);
          // The surface scopes the route, and its heading names it: the title
          // is one node, said once (1C Ruling 158).
          expect(
            tester.getSemantics(find.byType(NfDialogSurface)),
            isSemantics(scopesRoute: true, namesRoute: false),
          );
          expect(
            tester.getSemantics(find.text('Clear all history?')),
            isSemantics(
              isHeader: true,
              namesRoute: true,
              label: 'Clear all history?',
            ),
          );
        });
      },
    );

    testWidgets(
      'long labels put the buttons under each other rather than overflow, at 100 % and at 200 %',
      (tester) async {
        for (final scale in [1.0, 2.0]) {
          await openWith(
            tester,
            (c) => confirmNf(
              c,
              title: 'Remove this download?',
              confirmLabel: 'Remove it and everything saved with it',
              cancelLabel: 'No, keep the download on this device',
              danger: true,
            ),
            textScale: scale,
          );
          expect(tester.takeException(), isNull, reason: 'scale $scale');
          final dialog = tester.getRect(find.byType(NfDialogSurface));
          final cancel = tester.getRect(
            find.widgetWithText(
              NfButton,
              'No, keep the download on this device',
            ),
          );
          final confirm = tester.getRect(
            find.widgetWithText(
              NfButton,
              'Remove it and everything saved with it',
            ),
          );
          for (final button in [cancel, confirm]) {
            expect(button.left, greaterThanOrEqualTo(dialog.left));
            expect(button.right, lessThanOrEqualTo(dialog.right));
          }
          // The second button is on a line of its own, 8 dp under the first.
          expect(confirm.top - cancel.bottom, 8, reason: 'scale $scale');
        }
      },
    );
  });

  group('a menu whose pick opens an alert', () {
    // The alert opens from the continuation of the menu's future, in the frame
    // the menu is popping: Cancel has focus, Esc closes it, and focus ends on
    // what opened the menu (1C-17 Ruling 118).
    for (final preset in [
      FormFactorPreset.desktop,
      FormFactorPreset.tv,
      FormFactorPreset.phonePortrait,
    ]) {
      testWidgets(
        '${preset.name}: Cancel has focus, Esc closes the alert, and focus goes back to the opener',
        (tester) async {
          late Future<bool> result;
          await openWith(tester, (c) {
            unawaited(() async {
              final picked = await showNfMenu<int>(c, actions: actions);
              if (picked == 3) {
                result = confirmNf(
                  c,
                  title: 'Remove from history?',
                  confirmLabel: 'Remove',
                  danger: true,
                );
              }
            }());
          }, preset: preset);
          if (preset == FormFactorPreset.phonePortrait) {
            await tester.tap(row('Remove from history'));
          } else if (preset == FormFactorPreset.tv) {
            await press(tester, 'D D O');
          } else {
            await press(tester, 'D D');
            await tester.sendKeyEvent(LogicalKeyboardKey.enter);
          }
          await tester.pumpAndSettle();
          expect(
            [find.byType(NfDialogSurface).evaluate().length, focusedStopId()],
            [1, 'confirm.cancel'],
          );
          await tester.sendKeyEvent(LogicalKeyboardKey.escape);
          await tester.pumpAndSettle();
          expect(find.byType(NfDialogSurface), findsNothing);
          expect(await result, isFalse);
          expect(focusedStopId(), 'opener');
        },
      );
    }
  });

  group('showNfAdaptive', () {
    testWidgets(
      'a popover is as wide as it is asked to be, else as a menu, and no other surface reads that width',
      (tester) async {
        for (final (preset, surface, width, wide) in [
          (FormFactorPreset.desktop, NfPopoverSurface, null, 248.0),
          (FormFactorPreset.desktop, NfPopoverSurface, 300.0, 300.0),
          (FormFactorPreset.phonePortrait, NfSheetSurface, 300.0, 390.0),
        ]) {
          await openWith(
            tester,
            (c) => unawaited(
              showNfAdaptive<void>(
                c,
                intent: OverlayIntent.menu,
                popoverWidth: width,
                builder: (_) => const NfMenuRow(label: 'One', onPressed: null),
              ),
            ),
            preset: preset,
          );
          expect(
            tester.getSize(find.byType(surface)).width,
            wide,
            reason: '${preset.name} $width',
          );
        }
      },
    );

    testWidgets(
      'the title and the initial focus reach the surface, and the popover and the full screen have no title',
      (tester) async {
        for (final (preset, intent, titled) in [
          (FormFactorPreset.phonePortrait, OverlayIntent.form, true),
          (FormFactorPreset.desktop, OverlayIntent.form, true),
          (FormFactorPreset.desktop, OverlayIntent.detail, true),
          (FormFactorPreset.desktop, OverlayIntent.menu, false),
          (FormFactorPreset.tv, OverlayIntent.picker, true),
          (FormFactorPreset.tv, OverlayIntent.browseSurface, false),
        ]) {
          final target = FocusNode(debugLabel: 'target');
          addTearDown(target.dispose);
          await openWith(
            tester,
            (c) => unawaited(
              showNfAdaptive<void>(
                c,
                intent: intent,
                title: 'Pick one',
                initialFocus: target,
                builder: (_) => Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    NfButton(label: 'One', stopId: 'one', onPressed: () {}),
                    NfButton(
                      label: 'Two',
                      stopId: 'two',
                      focusNode: target,
                      onPressed: () {},
                    ),
                  ],
                ),
              ),
            ),
            preset: preset,
          );
          final reason = '${preset.name} $intent';
          expect(focusedStopId(), 'two', reason: reason);
          expect(
            find.text('Pick one'),
            titled ? findsOneWidget : findsNothing,
            reason: reason,
          );
        }
      },
    );

    testWidgets(
      'a popover that showNfAdaptive opens is named by the title for a screen reader, and never draws it (1C Ruling 125)',
      (tester) async {
        await withSemantics(tester, () async {
          await openWith(
            tester,
            (c) => unawaited(
              showNfAdaptive<void>(
                c,
                intent: OverlayIntent.menu,
                title: 'Pick one',
                builder: body,
              ),
            ),
            preset: FormFactorPreset.desktop,
          );
          expect(find.byType(NfPopoverSurface), findsOneWidget);
          expect(find.text('Pick one'), findsNothing);
          expect(
            tester.getSemantics(find.byType(NfPopoverSurface)),
            isSemantics(scopesRoute: true, namesRoute: true, label: 'Pick one'),
          );
        });
      },
    );

    testWidgets(
      'a value that pops the surface is what the future completes with',
      (tester) async {
        late Future<String?> result;
        await openWith(
          tester,
          (c) => result = showNfAdaptive<String>(
            c,
            intent: OverlayIntent.picker,
            title: 'Pick one',
            builder: (c) => NfButton(
              label: 'Green',
              stopId: 'green',
              onPressed: () => Navigator.of(c).pop('green'),
            ),
          ),
          preset: FormFactorPreset.desktop,
        );
        await tester.tap(find.widgetWithText(NfButton, 'Green'));
        await tester.pumpAndSettle();
        expect(await result, 'green');
      },
    );
  });

  group('NfOverlayRoute.padding (1C Ruling 112)', () {
    /// Opens a route of [kind] around a 100 × 50 box and returns where the box
    /// is, against the surface that holds it.
    Future<({Rect surface, Rect content})> open(
      WidgetTester tester,
      OverlayKind kind,
      FormFactorPreset preset, {
      EdgeInsetsGeometry? padding,
      TextDirection direction = TextDirection.ltr,
    }) async {
      await openWith(
        tester,
        (c) => unawaited(
          Navigator.of(c, rootNavigator: true).push(
            NfOverlayRoute<void>(
              kind: kind,
              padding: padding,
              anchor: const Offset(200, 100),
              builder: (_) => const SizedBox(
                key: ValueKey('content'),
                width: 100,
                height: 50,
              ),
            ),
          ),
        ),
        preset: preset,
        direction: direction,
      );
      final surface = switch (kind) {
        OverlayKind.bottomSheet => NfSheetSurface,
        OverlayKind.popover => NfPopoverSurface,
        OverlayKind.dialog560 => NfDialogSurface,
        OverlayKind.sideSheet400 => NfSideSheetSurface,
        OverlayKind.tvPanel720 => NfTvPanelSurface,
        OverlayKind.fullScreen => NfFullScreenSurface,
      };
      return (
        surface: tester.getRect(find.byType(surface)),
        content: tester.getRect(find.byKey(const ValueKey('content'))),
      );
    }

    testWidgets(
      'a dialog keeps its own 28·28·28·24 without it, and takes it in place of its own with it, directional or not',
      (tester) async {
        final plain = await open(
          tester,
          OverlayKind.dialog560,
          FormFactorPreset.desktop,
        );
        expect(
          plain.content.topLeft - plain.surface.topLeft,
          const Offset(28, 28),
        );
        expect(plain.surface.bottom - plain.content.bottom, 24);

        final given = await open(
          tester,
          OverlayKind.dialog560,
          FormFactorPreset.desktop,
          padding: const EdgeInsetsDirectional.fromSTEB(10, 20, 30, 40),
        );
        expect(
          given.content.topLeft - given.surface.topLeft,
          const Offset(10, 20),
        );
        expect(given.surface.height, 20 + 50 + 40);

        final mirrored = await open(
          tester,
          OverlayKind.dialog560,
          FormFactorPreset.desktop,
          padding: const EdgeInsetsDirectional.fromSTEB(10, 20, 30, 40),
          direction: TextDirection.rtl,
        );
        // The start is the right in right-to-left text.
        expect(mirrored.surface.right - mirrored.content.right, 10);

        final plainGeometry = await open(
          tester,
          OverlayKind.dialog560,
          FormFactorPreset.desktop,
          padding: const EdgeInsets.fromLTRB(7, 8, 9, 11),
        );
        expect(
          plainGeometry.content.topLeft - plainGeometry.surface.topLeft,
          const Offset(7, 8),
        );
        expect(plainGeometry.surface.height, 8 + 50 + 11);
      },
    );

    testWidgets('the other kinds ignore it', (tester) async {
      for (final (kind, preset) in [
        (OverlayKind.bottomSheet, FormFactorPreset.phonePortrait),
        (OverlayKind.sideSheet400, FormFactorPreset.desktop),
        (OverlayKind.tvPanel720, FormFactorPreset.tv),
        (OverlayKind.popover, FormFactorPreset.desktop),
        (OverlayKind.fullScreen, FormFactorPreset.tv),
      ]) {
        final plain = await open(tester, kind, preset);
        final padded = await open(
          tester,
          kind,
          preset,
          padding: const EdgeInsets.all(50),
        );
        expect(padded.surface, plain.surface, reason: kind.name);
        expect(padded.content, plain.content, reason: kind.name);
      }
    });
  });

  group('NfOverlayRoute.bleed (1C Ruling 128)', () {
    /// Opens a route of [kind], with a title and a subtitle, around a box as
    /// wide as the room it is given and 50 high, and returns where the title,
    /// the subtitle and the box are, against the surface that holds them. A
    /// part that is not drawn is [Rect.zero].
    Future<({Rect surface, Rect title, Rect subtitle, Rect content})> open(
      WidgetTester tester,
      OverlayKind kind,
      FormFactorPreset preset, {
      EdgeInsetsDirectional? bleed,
      TextDirection direction = TextDirection.ltr,
    }) async {
      await openWith(
        tester,
        (c) => unawaited(
          Navigator.of(c, rootNavigator: true).push(
            NfOverlayRoute<void>(
              kind: kind,
              title: 'Heading',
              subtitle: 'Season 1',
              bleed: bleed,
              anchor: const Offset(200, 100),
              builder: (_) =>
                  const SizedBox(key: ValueKey('content'), height: 50),
            ),
          ),
        ),
        preset: preset,
        direction: direction,
      );
      final surface = switch (kind) {
        OverlayKind.bottomSheet => NfSheetSurface,
        OverlayKind.popover => NfPopoverSurface,
        OverlayKind.dialog560 => NfDialogSurface,
        OverlayKind.sideSheet400 => NfSideSheetSurface,
        OverlayKind.tvPanel720 => NfTvPanelSurface,
        OverlayKind.fullScreen => NfFullScreenSurface,
      };
      return (
        surface: tester.getRect(find.byType(surface)),
        title: find.text('Heading').evaluate().isEmpty
            ? Rect.zero
            : tester.getRect(find.text('Heading')),
        subtitle: find.text('Season 1').evaluate().isEmpty
            ? Rect.zero
            : tester.getRect(find.text('Season 1')),
        content: tester.getRect(find.byKey(const ValueKey('content'))),
      );
    }

    // Different at each side, so that a start taken for an end is seen. A
    // popover has 5 dp there, between its content and its hairline.
    const bleed = EdgeInsetsDirectional.only(start: 6, end: 10);
    const inPopover = EdgeInsetsDirectional.only(start: 2, end: 5);

    testWidgets(
      'a sheet, a side sheet, a dialog, a TV panel and a popover let the content reach into the padding at its start and its end, which are the right and the left in right-to-left text; the title, the height and the surface stay',
      (tester) async {
        for (final (kind, preset, bleed) in [
          (OverlayKind.bottomSheet, FormFactorPreset.phonePortrait, bleed),
          (OverlayKind.sideSheet400, FormFactorPreset.desktop, bleed),
          (OverlayKind.dialog560, FormFactorPreset.desktop, bleed),
          (OverlayKind.tvPanel720, FormFactorPreset.tv, bleed),
          (OverlayKind.popover, FormFactorPreset.desktop, inPopover),
        ]) {
          for (final direction in [TextDirection.ltr, TextDirection.rtl]) {
            final reason = '${kind.name} ${direction.name}';
            final plain = await open(
              tester,
              kind,
              preset,
              direction: direction,
            );
            final bled = await open(
              tester,
              kind,
              preset,
              bleed: bleed,
              direction: direction,
            );
            expect(bled.surface, plain.surface, reason: reason);
            expect(bled.title, plain.title, reason: reason);
            expect(bled.subtitle, plain.subtitle, reason: reason);
            expect(bled.content.top, plain.content.top, reason: reason);
            expect(bled.content.height, plain.content.height, reason: reason);
            // How far the content's start edge, and its end edge, moved out.
            final ltr = direction == TextDirection.ltr;
            expect(
              ltr
                  ? plain.content.left - bled.content.left
                  : bled.content.right - plain.content.right,
              bleed.start,
              reason: '$reason: start',
            );
            expect(
              ltr
                  ? bled.content.right - plain.content.right
                  : plain.content.left - bled.content.left,
              bleed.end,
              reason: '$reason: end',
            );
          }
        }
      },
    );

    testWidgets(
      'a popover still shows nothing past the inside of its hairline',
      (tester) async {
        for (final direction in TextDirection.values) {
          for (final bleed in [null, inPopover]) {
            await open(
              tester,
              OverlayKind.popover,
              FormFactorPreset.desktop,
              bleed: bleed,
              direction: direction,
            );
            final surface = find.byType(NfPopoverSurface);
            final clip = tester.renderObject<RenderClipRect>(
              find
                  .descendant(of: surface, matching: find.byType(ClipRect))
                  .first,
            );
            expect(
              MatrixUtils.transformRect(
                clip.getTransformTo(null),
                clip.clipper!.getClip(clip.size),
              ),
              tester.getRect(surface).deflate(1),
              reason: '${direction.name}, $bleed',
            );
          }
        }
      },
    );

    testWidgets('a full screen, which has no padding, ignores it', (
      tester,
    ) async {
      const kind = OverlayKind.fullScreen;
      final plain = await open(tester, kind, FormFactorPreset.tv);
      final bled = await open(tester, kind, FormFactorPreset.tv, bleed: bleed);
      expect(bled.surface, plain.surface);
      expect(bled.title, plain.title);
      expect(bled.subtitle, plain.subtitle);
      expect(bled.content, plain.content);
    });

    testWidgets(
      'a bleed past the padding is a mistake, caught in debug builds',
      (tester) async {
        for (final (kind, preset, by) in [
          (OverlayKind.bottomSheet, FormFactorPreset.phonePortrait, 100.0),
          (OverlayKind.sideSheet400, FormFactorPreset.desktop, 100.0),
          (OverlayKind.dialog560, FormFactorPreset.desktop, 100.0),
          (OverlayKind.tvPanel720, FormFactorPreset.tv, 100.0),
          // Over its hairline.
          (OverlayKind.popover, FormFactorPreset.desktop, 6.0),
        ]) {
          for (final bleed in [
            EdgeInsetsDirectional.only(start: by),
            EdgeInsetsDirectional.only(end: by),
          ]) {
            await openWith(
              tester,
              (c) => unawaited(
                Navigator.of(c, rootNavigator: true).push(
                  NfOverlayRoute<void>(
                    kind: kind,
                    title: 'Heading',
                    bleed: bleed,
                    builder: body,
                  ),
                ),
              ),
              preset: preset,
            );
            expect(
              tester.takeException(),
              isA<AssertionError>(),
              reason: '$kind, $bleed',
            );
          }
        }
      },
    );
  });

  group('the building blocks', () {
    testWidgets('a menu with no action is a mistake, caught in debug builds', (
      tester,
    ) async {
      late BuildContext context;
      await pumpKit(
        tester,
        Builder(
          builder: (c) {
            context = c;
            return const SizedBox.shrink();
          },
        ),
      );
      // Not `throwsA`: it waits for a future that a menu with nothing to pick
      // would never complete.
      Object? mistake;
      try {
        unawaited(
          showNfMenu<int>(context, actions: const <NfMenuAction<int>>[]),
        );
      } catch (error) {
        mistake = error;
      }
      expect(mistake, isA<AssertionError>());
    });

    testWidgets(
      'a row with no handler is disabled: it takes no focus and says so',
      (tester) async {
        await withSemantics(tester, () async {
          await pumpKit(
            tester,
            const Center(
              child: SizedBox(
                width: 248,
                child: NfMenuRow(label: 'Share', onPressed: null),
              ),
            ),
            preset: FormFactorPreset.desktop,
          );
          expect(
            tester.getSemantics(row('Share')),
            isSemantics(
              label: 'Share',
              hasEnabledState: true,
              isEnabled: false,
              hasSelectedState: false,
            ),
          );
        });
      },
    );

    test('the rows of a sheet and a panel bleed by their own inset, 12, and 8 '
        'on a phone, so a phone sheet\'s rows start 12 dp from its edge (1C '
        'Ruling 136)', () {
      for (final (device, inset) in [
        (DeviceClass.phone, 8.0),
        (DeviceClass.tablet, 12.0),
        (DeviceClass.desktop, 12.0),
        (DeviceClass.tv, 12.0),
      ]) {
        expect(
          NfMenuList.bleedOf(NfTokens.forDevice(device)),
          EdgeInsetsDirectional.symmetric(horizontal: inset),
          reason: device.name,
        );
      }
    });

    test('the buttons of an alert bleed 4 dp into the end padding, and not on '
        'a TV', () {
      for (final device in [
        DeviceClass.phone,
        DeviceClass.tablet,
        DeviceClass.desktop,
      ]) {
        expect(
          NfConfirmContent.bleedOf(NfTokens.forDevice(device)),
          const EdgeInsetsDirectional.only(end: 4),
          reason: device.name,
        );
      }
      expect(
        NfConfirmContent.bleedOf(NfTokens.forDevice(DeviceClass.tv)),
        isNull,
      );
    });
  });

  group('nextMenuMatch (1C Ruling 127)', () {
    List<NfMenuAction<int>> menu(
      List<String> labels, {
      Set<int> disabled = const {},
    }) => [
      for (var i = 0; i < labels.length; i++)
        NfMenuAction(
          label: labels[i],
          value: i,
          enabled: !disabled.contains(i),
        ),
    ];
    final rows = menu(['Play', 'Rename', 'Remove', 'Report']);

    test('starts after the focused row, and goes round at the end', () {
      expect(nextMenuMatch(rows, 'r', 0), 1);
      expect(nextMenuMatch(rows, 'r', 1), 2);
      expect(nextMenuMatch(rows, 'r', 2), 3);
      expect(nextMenuMatch(rows, 'r', 3), 1);
    });

    test('with no row focused it starts at the top', () {
      expect(nextMenuMatch(rows, 'r', -1), 1);
      expect(nextMenuMatch(rows, 'p', -1), 0);
    });

    test('a letter that starts a single row finds it again from itself', () {
      expect(nextMenuMatch(rows, 'p', 0), 0);
      expect(nextMenuMatch(rows, 'p', 2), 0);
    });

    test('a disabled row is passed over, and one that is the only match is '
        'not found', () {
      final some = menu(['Play', 'Rename', 'Remove'], disabled: {1});
      expect(nextMenuMatch(some, 'r', 0), 2);
      expect(nextMenuMatch(some, 'r', 2), 2);
      final none = menu(['Play', 'Rename'], disabled: {1});
      expect(nextMenuMatch(none, 'r', 0), isNull);
    });

    test('a letter that starts no label, or only starts one inside it, finds '
        'nothing', () {
      expect(nextMenuMatch(rows, 'x', 0), isNull);
      expect(nextMenuMatch(rows, 'e', 0), isNull);
      expect(nextMenuMatch(const <NfMenuAction<int>>[], 'r', -1), isNull);
    });

    test('a label is compared in lower case, and a digit is a letter', () {
      final mixed = menu(['PLAY', '4K mode', 'Zoom']);
      expect(nextMenuMatch(mixed, 'p', -1), 0);
      expect(nextMenuMatch(mixed, '4', -1), 1);
      expect(nextMenuMatch(mixed, 'z', 1), 2);
    });
  });
}

/// The menus and the alerts as they stand in an open overlay, each in a cell of
/// its own with room for its shadow: a popover at its anchor, a phone sheet at
/// the bottom, a TV panel at the end edge and two decision alerts, one
/// destructive and one not. The alerts take the width and the padding of the
/// device the page is laid out for. The sixth cell holds rows with a caption,
/// as the provider picker's are, in a surface of its own (plan 3E, Ruling
/// 3E-10): the current one, another, a disabled one and a row with none.
///
/// It draws surfaces and not routes, so it is static: no transition runs and no
/// scrim is drawn. The whole is scaled down to fit the window.
class _MenuConfirmSpecimen extends StatelessWidget {
  const _MenuConfirmSpecimen();

  static const double _cellWidth = 460;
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

  @override
  Widget build(BuildContext context) {
    final tokens = context.nf;
    final sizes = tokens.sizes;
    // What showNfMenu and confirmNf ask of their surfaces: the rows of a sheet
    // and of a panel, and the buttons of an alert, bleed into the padding.
    final rows = NfMenuList.bleedOf(tokens);
    final buttons = NfConfirmContent.bleedOf(tokens);
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: SizedBox(
        width: 2 * (_cellWidth + _room),
        child: Wrap(
          children: [
            _cell(
              const Align(
                alignment: AlignmentDirectional.topStart,
                child: NfPopoverSurface(
                  child: NfMenuList<int>(actions: actions, popover: true),
                ),
              ),
            ),
            _cell(
              Align(
                alignment: Alignment.bottomCenter,
                child: NfSheetSurface(
                  title: 'Glass Harbor',
                  bleed: rows,
                  child: const NfMenuList<int>(actions: actions),
                ),
              ),
            ),
            _cell(
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: NfTvPanelSurface(
                  title: 'Glass Harbor',
                  bleed: rows,
                  child: const NfMenuList<int>(actions: actions),
                ),
              ),
            ),
            _cell(
              Center(
                child: NfDialogSurface(
                  title: 'Clear all history?',
                  width: sizes.alertWidth,
                  padding: sizes.alertPadding,
                  bleed: buttons,
                  child: const NfConfirmContent(
                    body: 'This removes every title from your history.',
                    cancelLabel: 'Cancel',
                    confirmLabel: 'Clear all',
                    danger: true,
                  ),
                ),
              ),
            ),
            _cell(
              Center(
                child: NfDialogSurface(
                  title: 'Sign out?',
                  width: sizes.alertWidth,
                  padding: sizes.alertPadding,
                  bleed: buttons,
                  child: const NfConfirmContent(
                    cancelLabel: 'Cancel',
                    confirmLabel: 'Sign out',
                    danger: false,
                  ),
                ),
              ),
            ),
            _cell(
              Center(
                child: NfDialogSurface(
                  width: _cellWidth - _room,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      NfMenuRow(
                        label: 'Nimbus',
                        caption: 'Orbit',
                        selected: true,
                        onPressed: () {},
                      ),
                      NfMenuRow(
                        label: 'Nimbus',
                        caption: 'Lumen',
                        selected: false,
                        onPressed: () {},
                      ),
                      const NfMenuRow(
                        label: 'Glass Harbor',
                        caption: 'Loading',
                        selected: false,
                        onPressed: null,
                      ),
                      NfMenuRow(label: 'Lumen', onPressed: () {}),
                    ],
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
