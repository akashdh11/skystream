import 'dart:async' show unawaited;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart'
    show RenderParagraph, RenderRepaintBoundary;
import 'package:flutter/semantics.dart' show SemanticsAction, SemanticsNode;
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart'
    show
        DeviceClass,
        FocusEngine,
        FocusGroup,
        FocusGroupKind,
        FocusStop,
        NfElevation,
        NfMotion,
        OverlayKind;
import 'package:nightfall/src/kit/cards/nf_section_header.dart';
import 'package:nightfall/src/kit/controls/nf_button.dart';
import 'package:nightfall/src/kit/controls/nf_icon_button.dart';
import 'package:nightfall/src/kit/controls/nf_text_field.dart';
import 'package:nightfall/src/overlays/nf_overlay_route.dart';
import 'package:nightfall/src/overlays/nf_presenters.dart';
import 'package:nightfall/src/overlays/nf_surfaces.dart';
import 'package:sky_test/sky_test.dart';

import '../support/kit_harness.dart';
import '../support/overlay_support.dart';
import '../support/probes.dart';

/// What each kind opens: the surface it is made of, and a preset it is made
/// for.
const _kinds = <(OverlayKind, Type, FormFactorPreset)>[
  (OverlayKind.bottomSheet, NfSheetSurface, FormFactorPreset.phonePortrait),
  (OverlayKind.dialog560, NfDialogSurface, FormFactorPreset.desktop),
  (OverlayKind.sideSheet400, NfSideSheetSurface, FormFactorPreset.desktop),
  (OverlayKind.tvPanel720, NfTvPanelSurface, FormFactorPreset.tv),
  (OverlayKind.popover, NfPopoverSurface, FormFactorPreset.desktop),
  (OverlayKind.fullScreen, NfFullScreenSurface, FormFactorPreset.tv),
];

/// Pushes an [NfOverlayRoute] of [kind] on the root navigator, as the
/// presenters do, so a test can take the kind as a parameter.
Future<void> openKind(
  BuildContext c,
  OverlayKind kind, {
  WidgetBuilder builder = body,
  String? title = 'Title',
  Offset? at,
}) => Navigator.of(c, rootNavigator: true).push(
  NfOverlayRoute<void>(kind: kind, builder: builder, title: title, anchor: at),
);

/// Pumps the page of [openWith], presses Enter on its opener and pumps the one
/// frame that builds the overlay, so the entrance has just begun.
Future<void> pushing(
  WidgetTester tester,
  OverlayKind kind,
  FormFactorPreset preset, {
  bool reduceMotion = false,
  TextDirection direction = TextDirection.ltr,
}) async {
  await pumpKit(
    tester,
    Builder(
      builder: (c) => NfButton(
        label: 'Open',
        stopId: 'opener',
        autofocus: true,
        onPressed: () =>
            unawaited(openKind(c, kind, at: const Offset(300, 200))),
      ),
    ),
    preset: preset,
    direction: direction,
    reduceMotion: reduceMotion,
  );
  await tester.sendKeyEvent(LogicalKeyboardKey.enter);
  await tester.pump();
}

/// The paint style of the text [text], as the render object has it.
TextStyle painted(WidgetTester tester, String text) =>
    tester.renderObject<RenderParagraph>(find.text(text)).text.style!;

/// The box of the surface [surface] draws.
BoxDecoration decorationOf(WidgetTester tester, Type surface) =>
    tester
            .widget<DecoratedBox>(
              find
                  .descendant(
                    of: find.byType(surface),
                    matching: find.byKey(const ValueKey('nf.surface')),
                  )
                  .first,
            )
            .decoration
        as BoxDecoration;

/// What the overlays that a finger can drag out are, with a preset and the
/// direction of text for each: the sheet, and the side sheet both ways.
const _draggables = <(OverlayKind, FormFactorPreset, TextDirection)>[
  (OverlayKind.bottomSheet, FormFactorPreset.phonePortrait, TextDirection.ltr),
  (OverlayKind.sideSheet400, FormFactorPreset.desktop, TextDirection.ltr),
  (OverlayKind.sideSheet400, FormFactorPreset.desktop, TextDirection.rtl),
];

/// The box that paints [surface]: it moves with the surface, as the widget
/// itself does not when a drag under Reduce Motion carries what is inside it.
Finder boxOf(Type surface) => find
    .descendant(
      of: find.byType(surface),
      matching: find.byKey(const ValueKey('nf.surface')),
    )
    .first;

/// Where a finger takes hold of the surface of [kind] to drag it: the grabber
/// of a sheet, and the middle of a side sheet, which is bare under its content.
Offset grip(WidgetTester tester, OverlayKind kind) =>
    kind == OverlayKind.bottomSheet
    ? tester.getCenter(find.byKey(const ValueKey('nf.grabber')))
    : tester.getCenter(find.byType(NfSideSheetSurface));

/// A move of [dp] along the way out of the surface of [kind]: down for a sheet,
/// toward the end edge for a side sheet.
Offset out(OverlayKind kind, TextDirection direction, double dp) =>
    kind == OverlayKind.bottomSheet
    ? Offset(0, dp)
    : Offset(direction == TextDirection.ltr ? dp : -dp, 0);

/// A distance that says how far [actual] is from [expected].
Matcher offsetNear(Offset expected) => predicate<Offset>(
  (actual) => (actual - expected).distance < 1e-6,
  'is within 1e-6 of $expected',
);

/// The sheet colour with the hairline over it: what a pixel of the hairline
/// looks like.
final int hairlined = Color.alphaBlend(
  const Color(0x14FFFFFF),
  const Color(0xFF101010),
).toARGB32();

/// The colour of a surface.
const int plain = 0xFF101010;

/// The scrim of the overlay on top, or null for none.
Color? scrimOrNull(WidgetTester t) =>
    t.widget<ModalBarrier>(find.byType(ModalBarrier).last).color;

/// The colour drawn at [at], in the window's coordinates, as the repaint
/// boundary of the overlay above [inside] has it. The boundary is not at the
/// window's origin when the navigator sits below a title bar, so its own
/// position is taken off. [at] is rounded to the pixel it falls in.
Future<Color> pixelAt(
  WidgetTester tester,
  Finder inside,
  Offset at, [
  double ratio = 1,
]) async {
  final boundary = tester.renderObject<RenderRepaintBoundary>(
    find.ancestor(of: inside, matching: find.byType(RepaintBoundary)).first,
  );
  final local = at - boundary.localToGlobal(Offset.zero);
  final image = (await tester.runAsync(
    () => boundary.toImage(pixelRatio: ratio),
  ))!;
  final data = (await tester.runAsync(image.toByteData))!;
  // At 1 the pixel nearest the point, as before; at more, the one it is in.
  final (px, py) = ratio == 1
      ? (local.dx.round(), local.dy.round())
      : ((local.dx * ratio).floor(), (local.dy * ratio).floor());
  final offset = (py * image.width + px) * 4;
  return Color.fromARGB(
    data.getUint8(offset + 3),
    data.getUint8(offset),
    data.getUint8(offset + 1),
    data.getUint8(offset + 2),
  );
}

void main() {
  testWidgets(
    'dialog 560: #101010, r28, scrim 45 %; first control focused; Esc closes; focus returns to the opener (IX-17, IX-18)',
    (tester) async {
      await openWith(
        tester,
        (c) => showNfDialog<void>(c, title: 'Add repository', builder: body),
        preset: FormFactorPreset.desktop,
      );
      final d = find.byType(NfDialogSurface);
      expect(
        [
          tester.getSize(d).width,
          surfaceColor(tester, d),
          scrim(tester),
          focusedStopId(),
        ],
        [
          560,
          const Color(0xFF101010),
          Colors.black.withValues(alpha: .45),
          'one',
        ],
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      expect(focusedStopId(), 'one'); // trapped
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(
        [find.byType(NfDialogSurface).evaluate().length, focusedStopId()],
        [0, 'opener'],
      );
    },
  );
  testWidgets(
    'phone sheet: full width, top r28, 36 × 4 grabber, scrim 50 %, rides the keyboard, drag down closes',
    (tester) async {
      await openWith(
        tester,
        (c) => showNfSheet<void>(c, title: 'Select provider', builder: body),
      );
      expect(
        [
          tester.getSize(find.byType(NfSheetSurface)).width,
          tester.getSize(find.byKey(const ValueKey('nf.grabber'))),
          scrim(tester),
        ],
        [390, const Size(36, 4), Colors.black.withValues(alpha: .50)],
      );
      tester.view.viewInsets = const FakeViewPadding(bottom: 300 * 3);
      addTearDown(tester.view.resetViewInsets);
      await tester.pumpAndSettle();
      expect(tester.getBottomLeft(find.byType(NfSheetSurface)).dy, 844 - 300);
      await tester.drag(
        find.byKey(const ValueKey('nf.grabber')),
        const Offset(0, 400),
      );
      await tester.pumpAndSettle();
      expect(find.byType(NfSheetSurface), findsNothing);
    },
  );
  testWidgets(
    'side sheet 400 at the end edge, scrim 25 %; it hugs the left edge in RTL',
    (tester) async {
      await openWith(
        tester,
        (c) => showNfSideSheet<void>(c, builder: body),
        preset: FormFactorPreset.desktop,
      );
      expect(
        [tester.getRect(find.byType(NfSideSheetSurface)), scrim(tester)],
        [
          const Rect.fromLTWH(1040, 0, 400, 900),
          Colors.black.withValues(alpha: .25),
        ],
      );
      await openWith(
        tester,
        (c) => showNfSideSheet<void>(c, builder: body),
        preset: FormFactorPreset.desktop,
        direction: TextDirection.rtl,
      );
      expect(tester.getRect(find.byType(NfSideSheetSurface)).left, 0);
    },
  );
  testWidgets(
    'a side sheet takes another width, from its end edge in either direction, '
    'and is never wider than the window (plan 4A)',
    (tester) async {
      final sheet = find.byType(NfSideSheetSurface);
      for (final (direction, rect) in [
        (TextDirection.ltr, const Rect.fromLTWH(1000, 0, 440, 900)),
        (TextDirection.rtl, const Rect.fromLTWH(0, 0, 440, 900)),
      ]) {
        await openWith(
          tester,
          (c) => showNfSideSheet<void>(c, width: 440, builder: body),
          preset: FormFactorPreset.desktop,
          direction: direction,
        );
        expect(tester.getRect(sheet), rect, reason: direction.name);
      }
      await openWith(
        tester,
        (c) => showNfSideSheet<void>(c, width: 440, builder: body),
        preset: FormFactorPreset.phonePortrait,
      );
      expect(tester.getSize(sheet).width, 390);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'TV panel: 360 dp, full height, padding 24·28·24·24, scrim 45 %; arrows at its edges keep it open; Back closes (TVN-41)',
    (tester) async {
      await openWith(
        tester,
        (c) => showNfTvPanel<void>(c, title: 'Search in', builder: body),
        preset: FormFactorPreset.tv,
      );
      final p = find.byType(NfTvPanelSurface);
      expect(
        [tester.getRect(p), scrim(tester), focusedStopId()],
        [
          const Rect.fromLTWH(600, 0, 360, 540),
          Colors.black.withValues(alpha: .45),
          'one',
        ],
      );
      expect(
        tester
            .widget<Padding>(
              // The body's buttons carry the same key: the panel's own
              // padding is the first one below it.
              find
                  .descendant(
                    of: p,
                    matching: find.byKey(const ValueKey('nf.padding')),
                  )
                  .first,
            )
            .padding,
        const EdgeInsetsDirectional.fromSTEB(24, 28, 24, 24),
      );
      await press(tester, 'U L R D D D');
      expect(
        [find.byType(NfTvPanelSurface).evaluate().length, focusedStopId()],
        [1, 'two'],
      );
      await press(tester, 'B');
      await tester.pumpAndSettle();
      expect(
        [find.byType(NfTvPanelSurface).evaluate().length, focusedStopId()],
        [0, 'opener'],
      );
    },
  );
  testWidgets(
    'an overlay that pops itself returns focus to its opener; a tap outside closes unless not dismissible',
    (tester) async {
      late BuildContext inner;
      await openWith(
        tester,
        (c) => showNfDialog<void>(
          c,
          builder: (ctx) {
            inner = ctx;
            return body(ctx);
          },
        ),
        preset: FormFactorPreset.desktop,
      );
      Navigator.of(inner).pop();
      await tester.pumpAndSettle();
      expect(focusedStopId(), 'opener');
      await openWith(
        tester,
        (c) => showNfDialog<void>(c, builder: body, dismissible: false),
        preset: FormFactorPreset.desktop,
      );
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();
      expect(find.byType(NfDialogSurface), findsOneWidget);
    },
  );
  testWidgets(
    'Reduce Motion: a sheet only fades in, held where it ends; semantics names the route and labels the barrier',
    (tester) async {
      final handle = tester.ensureSemantics();
      await pumpKit(
        tester,
        Builder(
          builder: (c) => NfButton(
            label: 'Open',
            stopId: 'opener',
            autofocus: true,
            onPressed: () => unawaited(
              showNfSheet<void>(c, title: 'Select provider', builder: body),
            ),
          ),
        ),
        reduceMotion: true,
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      // Part way in, the sheet is part faded and already where it ends: it
      // never slides (1C-17 review).
      for (final step in [0, 80, 80]) {
        await tester.pump(Duration(milliseconds: step));
        expect(carried(tester, NfSheetSurface), Offset.zero, reason: '$step');
      }
      expect(
        above<FadeTransition>(tester, NfSheetSurface).opacity.value,
        inExclusiveRange(0.0, 1.0),
      );
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('Select provider'), findsOneWidget);
      // The surface scopes the route, and its heading names it (1C Ruling
      // 158).
      expect(
        tester.getSemantics(find.byType(NfSheetSurface)),
        isSemantics(scopesRoute: true, namesRoute: false, label: ''),
      );
      expect(
        tester.getSemantics(find.text('Select provider')),
        isSemantics(isHeader: true, namesRoute: true, label: 'Select provider'),
      );
      handle.dispose();
    },
  );
  testWidgets(
    'a dialog in a 1000 × 450 desktop window fits it and scrolls inside (1D-1)',
    (tester) async {
      await openWith(
        tester,
        (c) => showNfDialog<void>(
          c,
          title: 'Add repository',
          builder: (_) => Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var i = 0; i < 12; i++)
                NfButton(label: 'Row $i', stopId: 'row$i', onPressed: () {}),
            ],
          ),
        ),
        preset: FormFactorPreset.desktop,
      );
      tester.view.physicalSize = const Size(1000, 450);
      await tester.pumpAndSettle();
      expect(
        [
          tester.getSize(find.byType(NfDialogSurface)).height,
          tester.takeException(),
        ],
        [lessThanOrEqualTo(450 - 2 * 24), null],
      );
    },
  );
  // ---- Beyond the brief: how the focus goes in and comes out --------------

  testWidgets(
    'first focus is initialFocus, else a control inside that autofocuses, else the first stop (IX-17)',
    (tester) async {
      final target = FocusNode(debugLabel: 'target');
      addTearDown(target.dispose);
      Widget three(BuildContext _) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          NfButton(label: 'One', stopId: 'one', onPressed: () {}),
          NfButton(
            label: 'Two',
            stopId: 'two',
            autofocus: true,
            onPressed: () {},
          ),
          NfButton(
            label: 'Three',
            stopId: 'three',
            focusNode: target,
            onPressed: () {},
          ),
        ],
      );
      Widget two(BuildContext _) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          NfButton(label: 'One', stopId: 'one', onPressed: () {}),
          NfButton(
            label: 'Two',
            stopId: 'two',
            autofocus: true,
            onPressed: () {},
          ),
        ],
      );
      Future<void> open(WidgetBuilder builder, {FocusNode? initialFocus}) =>
          openWith(
            tester,
            (c) => showNfDialog<void>(
              c,
              builder: builder,
              initialFocus: initialFocus,
            ),
            preset: FormFactorPreset.desktop,
          );
      await open(body);
      expect(focusedStopId(), 'one');
      await open(two);
      expect(focusedStopId(), 'two');
      await open(three, initialFocus: target);
      expect(focusedStopId(), 'three');
    },
  );
  testWidgets(
    'on touch nothing is focused, as in Flutter\'s dialogs, so a first field never opens the keyboard; initialFocus still is (IX-17)',
    (tester) async {
      final target = FocusNode(debugLabel: 'target');
      addTearDown(target.dispose);
      for (final initial in [null, target]) {
        await pumpKit(
          tester,
          Builder(
            builder: (c) => NfButton(
              label: 'Open',
              stopId: 'opener',
              onPressed: () => unawaited(
                showNfDialog<void>(
                  c,
                  initialFocus: initial,
                  builder: initial == null
                      ? body
                      : (_) => NfButton(
                          label: 'One',
                          stopId: 'one',
                          focusNode: target,
                          onPressed: () {},
                        ),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.widgetWithText(NfButton, 'Open'));
        await tester.pumpAndSettle();
        expect(find.byType(NfDialogSurface), findsOneWidget);
        expect(
          focusedStopId(),
          initial == null ? isNull : 'one',
          reason: 'initialFocus: $initial',
        );
      }
    },
  );
  testWidgets(
    'a request that waits for a stop is dropped when the overlay pops, so it never lands in the next overlay (1D Ruling 55)',
    (tester) async {
      late BuildContext inner;
      await openWith(
        tester,
        (c) => showNfDialog<void>(
          c,
          builder: (ctx) {
            inner = ctx;
            return const SizedBox(height: 40); // no stop yet: the request waits
          },
        ),
        preset: FormFactorPreset.desktop,
      );
      expect(focusedStopId(), isNull);
      Navigator.of(inner).pop();
      await tester.pumpAndSettle();
      // The next route has the group the waiting request asked for.
      unawaited(
        Navigator.of(tester.element(find.text('Open'))).push(
          PageRouteBuilder<void>(
            opaque: false,
            pageBuilder: (c, a, s) => FocusGroup(
              id: 'overlay',
              kind: FocusGroupKind.panel,
              child: NfButton(label: 'Late', stopId: 'late', onPressed: () {}),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(focusedStopId(), isNot('late'));
    },
  );
  testWidgets(
    'popping drops the overlay\'s own waiting request and no one else\'s',
    (tester) async {
      late BuildContext inner;
      await openWith(
        tester,
        (c) => showNfDialog<void>(
          c,
          builder: (ctx) {
            inner = ctx;
            return body(ctx);
          },
        ),
        preset: FormFactorPreset.desktop,
      );
      expect(focusedStopId(), 'one'); // its own request was met at once
      // Another request waits for a group that is not there yet.
      expect(FocusEngine.of(inner).requestEntry('late'), isFalse);
      Navigator.of(inner).pop();
      await tester.pumpAndSettle();
      unawaited(
        Navigator.of(tester.element(find.text('Open'))).push(
          PageRouteBuilder<void>(
            opaque: false,
            pageBuilder: (c, a, s) => FocusGroup(
              id: 'late',
              kind: FocusGroupKind.panel,
              child: NfButton(label: 'Late', stopId: 'late', onPressed: () {}),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(focusedStopId(), 'late');
    },
  );
  testWidgets(
    'focus goes back to an opener outside the navigator, where the page below remembers a control of its own; Tab stays inside the overlay meanwhile (TVN-41)',
    (tester) async {
      late BuildContext page;
      late BuildContext inner;
      final chrome = FocusNode(debugLabel: 'chrome');
      addTearDown(chrome.dispose);
      await pumpKit(
        tester,
        Builder(
          builder: (c) {
            page = c;
            return NfButton(
              label: 'Page',
              stopId: 'page',
              autofocus: true,
              onPressed: () {},
            );
          },
        ),
        preset: FormFactorPreset.desktop,
        around: (navigator) => Column(
          children: [
            NfButton(
              label: 'Chrome',
              stopId: 'chrome',
              focusNode: chrome,
              onPressed: () => unawaited(
                showNfDialog<void>(
                  page,
                  builder: (ctx) {
                    inner = ctx;
                    return body(ctx);
                  },
                ),
              ),
            ),
            Expanded(child: navigator),
          ],
        ),
      );
      expect(focusedStopId(), 'page');
      chrome.requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(focusedStopId(), 'one');
      // Tab goes round the overlay and never out to the chrome beside it.
      for (var i = 0; i < 3; i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        expect(focusedStopId(), isIn(['one', 'two']));
      }
      Navigator.of(inner).pop();
      await tester.pumpAndSettle();
      // Flutter's own hand-off goes to the control the page remembers.
      expect(focusedStopId(), 'chrome');
    },
  );
  testWidgets(
    'an opener that left while the overlay was up gets no focus, now or when it comes back, and none is left stranded',
    (tester) async {
      final node = FocusNode(debugLabel: 'opener');
      addTearDown(node.dispose);
      final show = ValueNotifier<bool>(true);
      addTearDown(show.dispose);
      late BuildContext inner;
      await pumpKit(
        tester,
        ValueListenableBuilder<bool>(
          valueListenable: show,
          builder: (c, shown, _) => Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (shown)
                NfButton(
                  label: 'Open',
                  stopId: 'opener',
                  focusNode: node,
                  onPressed: () => unawaited(
                    showNfDialog<void>(
                      c,
                      builder: (ctx) {
                        inner = ctx;
                        return body(ctx);
                      },
                    ),
                  ),
                ),
              NfButton(label: 'Other', stopId: 'other', onPressed: () {}),
            ],
          ),
        ),
        preset: FormFactorPreset.desktop,
      );
      node.requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      show.value = false;
      await tester.pump();
      Navigator.of(inner).pop();
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      // Nothing is left in the overlay: the page's own scope has focus.
      expect(FocusManager.instance.primaryFocus, isA<FocusScopeNode>());
      expect(focusedStopId(), isNull);
      // The control comes back with the same node. It was not left a request
      // to take focus when it did.
      show.value = true;
      await tester.pump();
      await tester.pump();
      expect(focusedStopId(), isNull);
    },
  );
  testWidgets(
    'a form: its text field has the first focus, Tab goes round field and button, and Esc closes it from the field (IX-17)',
    (tester) async {
      final controller = TextEditingController();
      addTearDown(controller.dispose);
      for (final preset in [
        FormFactorPreset.phonePortrait,
        FormFactorPreset.desktop,
      ]) {
        await openWith(
          tester,
          (c) => showNfDialog<void>(
            c,
            title: 'Add repository',
            builder: (_) => Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                NfTextField(
                  controller: controller,
                  label: 'Address',
                  stopId: 'field',
                ),
                NfButton(label: 'Add', stopId: 'add', onPressed: () {}),
              ],
            ),
          ),
          preset: preset,
        );
        expect(focusedStopId(), 'field', reason: preset.name);
        await tester.enterText(find.byType(EditableText), 'abc');
        for (final next in ['add', 'field', 'add']) {
          await tester.sendKeyEvent(LogicalKeyboardKey.tab);
          expect(focusedStopId(), next, reason: preset.name);
        }
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();
        expect(find.byType(NfDialogSurface), findsNothing, reason: preset.name);
        expect(focusedStopId(), 'opener', reason: preset.name);
      }
      expect(controller.text, 'abc');
    },
  );
  testWidgets(
    'the route keeps its opener only while it is open, so it never leaks one',
    (tester) async {
      late NfOverlayRoute<void> route;
      await openWith(
        tester,
        (c) => showNfDialog<void>(
          c,
          builder: (ctx) {
            route = ModalRoute.of(ctx)! as NfOverlayRoute<void>;
            return body(ctx);
          },
        ),
        preset: FormFactorPreset.desktop,
      );
      expect(route.debugOpener, isNotNull);
      expect(FocusStop.idOf(route.debugOpener), 'opener');
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(route.debugOpener, isNull);
    },
  );
  testWidgets(
    'arrows and Tab at the edges of a dialog move among its stops and never close it (TVN-41)',
    (tester) async {
      late NfOverlayRoute<void> route;
      await openWith(
        tester,
        (c) => showNfDialog<void>(
          c,
          title: 'Title',
          builder: (ctx) {
            route = ModalRoute.of(ctx)! as NfOverlayRoute<void>;
            return body(ctx);
          },
        ),
        preset: FormFactorPreset.desktop,
      );
      // Tab goes round the overlay: that is the scope's rule at its edges.
      expect(route.traversalEdgeBehavior, TraversalEdgeBehavior.closedLoop);
      await press(tester, 'U L R D D R D');
      expect(focusedStopId(), 'two');
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      expect(focusedStopId(), 'one');
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      expect(
        [find.byType(NfDialogSurface).evaluate().length, focusedStopId()],
        [1, 'one'],
      );
    },
  );

  // ---- Beyond the brief: closing ------------------------------------------

  testWidgets(
    'not dismissible: Esc and Back still close it, and neither a tap on the scrim nor a drag does',
    (tester) async {
      // A dialog: the scrim ignores a tap, and Esc closes it.
      await openWith(
        tester,
        (c) => showNfDialog<void>(c, builder: body, dismissible: false),
        preset: FormFactorPreset.desktop,
      );
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();
      expect(find.byType(NfDialogSurface), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.byType(NfDialogSurface), findsNothing);
      // A sheet: neither the scrim nor a drag closes it, and Back does.
      await openWith(
        tester,
        (c) => showNfSheet<void>(c, builder: body, dismissible: false),
      );
      await tester.tapAt(const Offset(200, 50));
      await tester.drag(
        find.byKey(const ValueKey('nf.grabber')),
        const Offset(0, 400),
      );
      await tester.pumpAndSettle();
      expect(find.byType(NfSheetSurface), findsOneWidget);
      expect(tester.getBottomLeft(find.byType(NfSheetSurface)).dy, 844);
      await press(tester, 'B');
      await tester.pumpAndSettle();
      expect(find.byType(NfSheetSurface), findsNothing);
      // A side sheet: a drag toward the end edge does not close it.
      await openWith(
        tester,
        (c) => showNfSideSheet<void>(c, builder: body, dismissible: false),
        preset: FormFactorPreset.desktop,
      );
      await tester.drag(find.byType(NfSideSheetSurface), const Offset(300, 0));
      await tester.pumpAndSettle();
      expect(tester.getRect(find.byType(NfSideSheetSurface)).left, 1040);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.byType(NfSideSheetSurface), findsNothing);
    },
  );
  testWidgets(
    'Esc closes an overlay that nothing in has focus, as on touch, dismissible or not',
    (tester) async {
      for (final dismissible in [true, false]) {
        await pumpKit(
          tester,
          Builder(
            builder: (c) => NfButton(
              label: 'Open',
              stopId: 'opener',
              onPressed: () => unawaited(
                showNfDialog<void>(c, builder: body, dismissible: dismissible),
              ),
            ),
          ),
        );
        await tester.tap(find.widgetWithText(NfButton, 'Open'));
        await tester.pumpAndSettle();
        expect(find.byType(NfDialogSurface), findsOneWidget);
        expect(focusedStopId(), isNull);
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();
        expect(
          find.byType(NfDialogSurface),
          findsNothing,
          reason: 'dismissible: $dismissible',
        );
      }
    },
  );
  testWidgets(
    'dismissible: a tap on the scrim closes it, a tap on the surface does not, and the future completes with what pops it, else null',
    (tester) async {
      late Future<int?> result;
      await openWith(
        tester,
        (c) => result = showNfDialog<int>(c, title: 'Title', builder: body),
        preset: FormFactorPreset.desktop,
      );
      final dialog = find.byType(NfDialogSurface);
      await tester.tapAt(tester.getTopLeft(dialog) + const Offset(40, 10));
      await tester.pumpAndSettle();
      expect(dialog, findsOneWidget);
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();
      expect(dialog, findsNothing);
      expect(await result, isNull);
      late BuildContext inner;
      await openWith(
        tester,
        (c) => result = showNfDialog<int>(
          c,
          builder: (ctx) {
            inner = ctx;
            return body(ctx);
          },
        ),
        preset: FormFactorPreset.desktop,
      );
      Navigator.of(inner).pop(7);
      await tester.pumpAndSettle();
      expect(await result, 7);
    },
  );
  testWidgets(
    'a presenter pushes on the root navigator, over the whole window, from a navigator in a corner',
    (tester) async {
      await pumpKit(
        tester,
        Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: 300,
            height: 300,
            child: Navigator(
              onGenerateRoute: (_) => MaterialPageRoute<void>(
                builder: (c) => Center(
                  child: NfButton(
                    label: 'Open',
                    stopId: 'opener',
                    autofocus: true,
                    onPressed: () =>
                        unawaited(showNfDialog<void>(c, builder: body)),
                  ),
                ),
              ),
            ),
          ),
        ),
        preset: FormFactorPreset.desktop,
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(
        tester.getCenter(find.byType(NfDialogSurface)),
        const Offset(720, 450),
      );
    },
  );
  testWidgets(
    'the scrim goes by kind and device; a popover and a full screen have none (FB-DIALOG, FB-ALERT, FB-SHEET, EXT-SIDESHEET, FB-SIDE-PANEL)',
    (tester) async {
      for (final (kind, preset, alpha)
          in <(OverlayKind, FormFactorPreset, double?)>[
            (OverlayKind.bottomSheet, FormFactorPreset.phonePortrait, .50),
            (OverlayKind.bottomSheet, FormFactorPreset.tabletPortrait, .45),
            (OverlayKind.dialog560, FormFactorPreset.phonePortrait, .50),
            (OverlayKind.dialog560, FormFactorPreset.tabletPortrait, .45),
            (OverlayKind.dialog560, FormFactorPreset.desktop, .45),
            (
              OverlayKind.dialog560,
              FormFactorPreset.tv,
              .60,
            ), // the alert of a TV
            (OverlayKind.sideSheet400, FormFactorPreset.tabletLandscape, .25),
            (OverlayKind.sideSheet400, FormFactorPreset.desktop, .25),
            (OverlayKind.tvPanel720, FormFactorPreset.tv, .45),
            (OverlayKind.popover, FormFactorPreset.desktop, null),
            (OverlayKind.fullScreen, FormFactorPreset.tv, null),
          ]) {
        await openWith(tester, (c) => openKind(c, kind), preset: preset);
        expect(
          scrimOrNull(tester),
          alpha == null ? isNull : Colors.black.withValues(alpha: alpha),
          reason: '${kind.name} on ${preset.name}',
        );
      }
    },
  );
  testWidgets('a tap anywhere outside a popover closes it', (tester) async {
    await openWith(
      tester,
      (c) => showNfPopover<void>(c, builder: body, at: const Offset(300, 200)),
      preset: FormFactorPreset.desktop,
    );
    expect(find.byType(NfPopoverSurface), findsOneWidget);
    await tester.tapAt(const Offset(900, 600));
    await tester.pumpAndSettle();
    expect(find.byType(NfPopoverSurface), findsNothing);
  });
  testWidgets(
    'a full screen is opaque: the page below stops painting and its tickers stop; a dialog leaves it up (IX-17)',
    (tester) async {
      Future<void> open(OverlayKind kind) => openWith(
        tester,
        (c) => openKind(c, kind),
        preset: FormFactorPreset.tv,
      );
      Finder page() => find.text('Open', skipOffstage: false);
      await open(OverlayKind.dialog560);
      expect(find.text('Open'), findsOneWidget);
      expect(TickerMode.valuesOf(tester.element(page())).enabled, isTrue);
      await open(OverlayKind.fullScreen);
      expect(find.text('Open'), findsNothing); // offstage: not painted
      expect(page(), findsOneWidget); // but kept, with its state and its node
      expect(TickerMode.valuesOf(tester.element(page())).enabled, isFalse);
      expect(
        tester.getSize(find.byType(NfFullScreenSurface)),
        const Size(960, 540),
      );
      expect(
        surfaceColor(tester, find.byType(NfFullScreenSurface)),
        const Color(0xFF000000),
      );
      await press(tester, 'B');
      await tester.pumpAndSettle();
      expect(find.text('Open'), findsOneWidget);
      expect(focusedStopId(), 'opener');
    },
  );

  // ---- Beyond the brief: motion -------------------------------------------

  testWidgets(
    'enter: a dialog and a popover fade and grow from 96 %, the others slide in from where they belong, over 240 ms on the standard curve',
    (tester) async {
      final eased = const NfMotion().standardCurve.transform(0.5);
      for (final (kind, surface, preset) in _kinds) {
        await pushing(tester, kind, preset);
        // The first frame is the start.
        final start = switch (kind) {
          OverlayKind.dialog560 || OverlayKind.popover => (
            above<FadeTransition>(tester, surface).opacity.value,
            grown(tester, surface).scale,
          ),
          OverlayKind.fullScreen => (
            above<FadeTransition>(tester, surface).opacity.value,
            1.0,
          ),
          _ => (carried(tester, surface).distance, 1.0),
        };
        expect(start, switch (kind) {
          OverlayKind.dialog560 || OverlayKind.popover => (0.0, 0.96),
          OverlayKind.fullScreen => (0.0, 1.0),
          _ => (1.0, 1.0),
        }, reason: kind.name);
        await tester.pump(const Duration(milliseconds: 120));
        // The scrim comes in with the route, as eased as the route is.
        final scrimAlpha = switch (kind) {
          OverlayKind.bottomSheet => .50,
          OverlayKind.dialog560 => .45,
          OverlayKind.sideSheet400 => .25,
          OverlayKind.tvPanel720 => .45,
          OverlayKind.popover || OverlayKind.fullScreen => null,
        };
        if (scrimAlpha == null) {
          expect(scrimOrNull(tester), isNull, reason: kind.name);
        } else {
          expect(
            scrimOrNull(tester)!.a,
            closeTo(scrimAlpha * eased, 1e-6),
            reason: kind.name,
          );
        }
        switch (kind) {
          case OverlayKind.dialog560 || OverlayKind.popover:
            expect(
              above<FadeTransition>(tester, surface).opacity.value,
              closeTo(eased, 1e-9),
              reason: kind.name,
            );
            expect(
              grown(tester, surface).scale,
              closeTo(0.96 + 0.04 * eased, 1e-9),
              reason: kind.name,
            );
            expect(
              find.ancestor(
                of: find.byType(surface),
                matching: find.byType(FractionalTranslation),
              ),
              findsNothing,
              reason: '${kind.name} does not slide',
            );
            // A dialog grows about its middle, a popover about its anchor:
            // (300, 200) of a 1440 × 900 window.
            expect(
              grown(tester, surface).about,
              kind == OverlayKind.popover
                  ? const Alignment(2 * 300 / 1440 - 1, 2 * 200 / 900 - 1)
                  : Alignment.center,
              reason: kind.name,
            );
          case OverlayKind.fullScreen:
            expect(
              above<FadeTransition>(tester, surface).opacity.value,
              closeTo(eased, 1e-9),
            );
          case OverlayKind.bottomSheet:
            expect(carried(tester, surface), Offset(0, 1 - eased));
          case OverlayKind.sideSheet400 || OverlayKind.tvPanel720:
            expect(carried(tester, surface), Offset(1 - eased, 0));
        }
        await tester.pump(const Duration(milliseconds: 120));
        expect(
          above<FadeTransition>(tester, surface).opacity.value,
          1.0,
          reason: kind.name,
        );
      }
    },
  );
  testWidgets(
    'a side sheet and a TV panel slide in from the left in right-to-left',
    (tester) async {
      for (final (kind, surface, preset) in _kinds.where(
        (k) =>
            k.$1 == OverlayKind.sideSheet400 || k.$1 == OverlayKind.tvPanel720,
      )) {
        await pushing(tester, kind, preset, direction: TextDirection.rtl);
        // A whole width toward the end edge, which in right-to-left text is the
        // left.
        expect(carried(tester, surface), const Offset(-1, 0));
        final start = tester.getRect(find.byType(surface));
        await tester.pump(const Duration(milliseconds: 240));
        final end = tester.getRect(find.byType(surface));
        expect(end.left, 0, reason: kind.name);
        expect(start.right, 0, reason: kind.name); // wholly off the left edge
      }
    },
  );
  testWidgets(
    'exit: every kind fades over 120 ms and is gone; a popped sheet slides down as it fades',
    (tester) async {
      final eased = 1 - const NfMotion().exitCurve.transform(0.5);
      for (final (kind, surface, preset) in _kinds) {
        await pushing(tester, kind, preset);
        await tester.pump(const Duration(milliseconds: 240));
        Navigator.of(tester.element(find.byType(surface))).pop();
        await tester.pump();
        expect(
          above<FadeTransition>(tester, surface).opacity.value,
          1.0,
          reason: kind.name,
        );
        await tester.pump(const Duration(milliseconds: 60));
        expect(
          above<FadeTransition>(tester, surface).opacity.value,
          closeTo(eased, 1e-9),
          reason: kind.name,
        );
        if (kind == OverlayKind.bottomSheet) {
          expect(carried(tester, surface).dy, closeTo(1 - eased, 1e-9));
        }
        await tester.pump(const Duration(milliseconds: 61));
        expect(find.byType(surface), findsNothing, reason: kind.name);
      }
    },
  );
  testWidgets(
    'Reduce Motion: every kind only fades, over the same times, and nothing slides or scales (IX-17)',
    (tester) async {
      final eased = const NfMotion().standardCurve.transform(0.5);
      final out = 1 - const NfMotion().exitCurve.transform(0.5);
      for (final (kind, surface, preset) in _kinds) {
        // What would slide or grow is there, held where it ends: the tree is
        // the same with Reduce Motion as without. Nothing in it moves, which
        // is what held() reads at each step (1C-17 review).
        void held() {
          switch (kind) {
            case OverlayKind.bottomSheet ||
                OverlayKind.sideSheet400 ||
                OverlayKind.tvPanel720:
              expect(carried(tester, surface), Offset.zero, reason: kind.name);
            case OverlayKind.dialog560 || OverlayKind.popover:
              expect(grown(tester, surface).scale, 1.0, reason: kind.name);
            case OverlayKind.fullScreen:
              break;
          }
        }

        await pushing(tester, kind, preset, reduceMotion: true);
        expect(above<FadeTransition>(tester, surface).opacity.value, 0.0);
        held();
        await tester.pump(const Duration(milliseconds: 120));
        // Half way through its 240 ms, not done in a frame: the push runs on a
        // simulation, which the platform's Remove animations never speed up.
        expect(
          above<FadeTransition>(tester, surface).opacity.value,
          closeTo(eased, 1e-9),
          reason: kind.name,
        );
        held();
        await tester.pump(const Duration(milliseconds: 120));
        Navigator.of(tester.element(find.byType(surface))).pop();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 60));
        expect(
          above<FadeTransition>(tester, surface).opacity.value,
          closeTo(out, 1e-9),
          reason: kind.name,
        );
        held();
        await tester.pump(const Duration(milliseconds: 61));
        expect(find.byType(surface), findsNothing, reason: kind.name);
      }
    },
  );
  testWidgets(
    'a dragged sheet follows the finger one for one, the scrim with it, and stays opaque until it leaves (FB-SHEET)',
    (tester) async {
      await openWith(
        tester,
        (c) => showNfSheet<void>(c, title: 'Title', builder: body),
      );
      final sheet = find.byType(NfSheetSurface);
      final rest = tester.getTopLeft(sheet).dy;
      final height = tester.getSize(sheet).height;
      final gesture = await tester.startGesture(
        tester.getCenter(find.byKey(const ValueKey('nf.grabber'))),
      );
      await gesture.moveBy(const Offset(0, 25));
      await gesture.moveBy(const Offset(0, 45));
      await tester.pump();
      // The standard curve would have moved it by a few dp.
      expect(tester.getTopLeft(sheet).dy - rest, closeTo(70, 1e-6));
      expect(above<FadeTransition>(tester, NfSheetSurface).opacity.value, 1.0);
      // The scrim goes with the sheet, as far as it has come in.
      expect(scrim(tester).a, closeTo(.50 * (1 - 70 / height), 1e-6));
      await gesture.up();
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(sheet).dy, rest);
    },
  );
  testWidgets(
    'a drag let go after another route has come up over the surface closes nothing of that route, and lets the surface back',
    (tester) async {
      late BuildContext inner;
      await openWith(
        tester,
        (c) => showNfSheet<void>(
          c,
          title: 'Title',
          builder: (ctx) {
            inner = ctx;
            return body(ctx);
          },
        ),
      );
      final sheet = find.byType(NfSheetSurface);
      final rest = tester.getTopLeft(sheet).dy;
      final height = tester.getSize(sheet).height;
      final gesture = await tester.startGesture(
        tester.getCenter(find.byKey(const ValueKey('nf.grabber'))),
      );
      await gesture.moveBy(Offset(0, 0.6 * height));
      await tester.pump();
      unawaited(showNfDialog<void>(inner, builder: body));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await gesture.up();
      await tester.pumpAndSettle();
      // The dialog is not what the drag closed, and the sheet is back.
      expect(find.byType(NfDialogSurface), findsOneWidget);
      expect(tester.getTopLeft(sheet).dy, rest);
    },
  );
  testWidgets(
    'a drag that stops short lets the surface back on the standard curve, over the share of 240 ms that is left (EXT-SIDESHEET, FB-SHEET)',
    (tester) async {
      for (final (kind, preset, direction) in _draggables) {
        await openWith(
          tester,
          (c) => openKind(c, kind),
          preset: preset,
          direction: direction,
        );
        final side = kind == OverlayKind.sideSheet400;
        final surface = find.byType(side ? NfSideSheetSurface : NfSheetSurface);
        final rest = tester.getTopLeft(surface);
        final size = tester.getSize(surface);
        final length = side ? size.width : size.height;
        final gesture = await tester.startGesture(grip(tester, kind));
        await gesture.moveBy(out(kind, direction, 0.3 * length));
        await tester.pump();
        await gesture.up();
        await tester.pump(); // the frame the controller starts on
        const motion = NfMotion();
        final whole = motion.standard * 0.3;
        await tester.pump(whole ~/ 2);
        final eased = 0.3 * length * (1 - motion.standardCurve.transform(0.5));
        final away = tester.getTopLeft(surface) - rest;
        expect(
          side ? away.dx * (direction == TextDirection.ltr ? 1 : -1) : away.dy,
          closeTo(eased, 0.01),
          reason: '${kind.name} ${direction.name}',
        );
        await tester.pump(whole);
        expect(tester.getTopLeft(surface), rest, reason: kind.name);
        expect(tester.hasRunningAnimations, isFalse, reason: kind.name);
      }
    },
  );
  testWidgets(
    'Reduce Motion: a dragged sheet and side sheet still follow the finger one for one, and nothing else moves; let go short, they snap back (1C Ruling 120)',
    (tester) async {
      for (final (kind, preset, direction) in _draggables) {
        late BuildContext inner;
        await openWith(
          tester,
          (c) => openKind(
            c,
            kind,
            builder: (ctx) {
              inner = ctx;
              return body(ctx);
            },
          ),
          preset: preset,
          direction: direction,
          reduceMotion: true,
        );
        final side = kind == OverlayKind.sideSheet400;
        final type = side ? NfSideSheetSurface : NfSheetSurface;
        final surface = boxOf(type);
        final route = ModalRoute.of(inner)!;
        final rest = tester.getTopLeft(surface);
        final restScrim = scrim(tester);
        final size = tester.getSize(surface);
        final length = side ? size.width : size.height;
        final gesture = await tester.startGesture(grip(tester, kind));
        await gesture.moveBy(out(kind, direction, 25));
        await gesture.moveBy(out(kind, direction, 0.2 * length - 25));
        await tester.pump();
        // The finger carries the surface, and the route carries nothing: it
        // does not fade it, move it or dim the scrim, and its animation is
        // where it was.
        expect(
          tester.getTopLeft(surface) - rest,
          offsetNear(out(kind, direction, 0.2 * length)),
          reason: '${kind.name} ${direction.name}',
        );
        expect(above<FadeTransition>(tester, type).opacity.value, 1.0);
        expect(carried(tester, type), Offset.zero);
        expect(scrim(tester), restScrim);
        expect(route.animation!.value, 1.0);
        // A finger that goes back past where it began leaves it at rest, and
        // does not pull it out the other way.
        await gesture.moveBy(out(kind, direction, -0.5 * length));
        await tester.pump();
        expect(tester.getTopLeft(surface), rest, reason: '${kind.name} past');
        await gesture.moveBy(out(kind, direction, 0.1 * length));
        await tester.pump();
        expect(
          tester.getTopLeft(surface) - rest,
          offsetNear(out(kind, direction, 0.1 * length)),
          reason: '${kind.name} again',
        );
        await gesture.up();
        await tester.pump();
        // It snaps back, and does not slide: the route's animation never
        // left its end.
        expect(tester.getTopLeft(surface), rest, reason: kind.name);
        expect(find.byType(type), findsOneWidget);
        expect(route.animation!.value, 1.0);
        expect(route.animation!.status, AnimationStatus.completed);
      }
    },
  );
  testWidgets(
    'Reduce Motion: let go far, a dragged surface fades out where it is and never slides; one that a PopScope refuses snaps back (1C Ruling 120)',
    (tester) async {
      final out120 = 1 - const NfMotion().exitCurve.transform(0.5);
      for (final (kind, preset, direction) in _draggables) {
        final side = kind == OverlayKind.sideSheet400;
        final type = side ? NfSideSheetSurface : NfSheetSurface;
        final surface = boxOf(type);
        for (final refused in [false, true]) {
          await openWith(
            tester,
            (c) => openKind(
              c,
              kind,
              builder: (ctx) => refused
                  ? PopScope(canPop: false, child: body(ctx))
                  : body(ctx),
            ),
            preset: preset,
            direction: direction,
            reduceMotion: true,
          );
          final rest = tester.getTopLeft(surface);
          final size = tester.getSize(surface);
          final length = side ? size.width : size.height;
          final gesture = await tester.startGesture(grip(tester, kind));
          await gesture.moveBy(out(kind, direction, 0.6 * length));
          await tester.pump();
          final away = tester.getTopLeft(surface);
          expect(
            away - rest,
            offsetNear(out(kind, direction, 0.6 * length)),
            reason: '${kind.name} ${direction.name}',
          );
          await gesture.up();
          await tester.pump();
          final reason = '${kind.name} ${direction.name} refused: $refused';
          if (refused) {
            // Refused, it snaps back whole.
            expect(tester.getTopLeft(surface), rest, reason: reason);
            expect(
              above<FadeTransition>(tester, type).opacity.value,
              1.0,
              reason: reason,
            );
            continue;
          }
          // Where it was let go, and fading as the route does.
          expect(tester.getTopLeft(surface), away, reason: reason);
          await tester.pump(const Duration(milliseconds: 60));
          expect(tester.getTopLeft(surface), away, reason: reason);
          expect(
            above<FadeTransition>(tester, type).opacity.value,
            closeTo(out120, 1e-9),
            reason: reason,
          );
          expect(carried(tester, type), Offset.zero, reason: reason);
          await tester.pump(const Duration(milliseconds: 61));
          expect(find.byType(type), findsNothing, reason: reason);
        }
      }
    },
  );
  testWidgets(
    'a surface leaves fading from where it is: popped in the middle of its entrance, or let go part of the way out (1C Minor 2)',
    (tester) async {
      const motion = NfMotion();
      final out120 = 1 - motion.exitCurve.transform(0.5);
      // A side sheet popped 40 ms in.
      await pushing(tester, OverlayKind.sideSheet400, FormFactorPreset.desktop);
      await tester.pump(const Duration(milliseconds: 40));
      final shown = 1 - carried(tester, NfSideSheetSurface).dx;
      expect(shown, inExclusiveRange(0.2, 0.8));
      Navigator.of(tester.element(find.byType(NfSideSheetSurface))).pop();
      await tester.pump();
      // It does not jump to the share it had come in by.
      expect(
        above<FadeTransition>(tester, NfSideSheetSurface).opacity.value,
        closeTo(1.0, 1e-9),
      );
      await tester.pump((motion.exit * shown) ~/ 2);
      expect(
        above<FadeTransition>(tester, NfSideSheetSurface).opacity.value,
        closeTo(out120, 1e-9),
      );
      await tester.pumpAndSettle();
      // A sheet let go 60 % of the way out.
      await openWith(
        tester,
        (c) => showNfSheet<void>(c, title: 'Title', builder: body),
      );
      final sheet = find.byType(NfSheetSurface);
      final height = tester.getSize(sheet).height;
      final gesture = await tester.startGesture(
        tester.getCenter(find.byKey(const ValueKey('nf.grabber'))),
      );
      await gesture.moveBy(Offset(0, 0.6 * height));
      await tester.pump();
      expect(above<FadeTransition>(tester, NfSheetSurface).opacity.value, 1.0);
      await gesture.up();
      await tester.pump();
      expect(
        above<FadeTransition>(tester, NfSheetSurface).opacity.value,
        closeTo(1.0, 1e-9),
      );
      await tester.pump((motion.exit * 0.4) ~/ 2);
      expect(
        above<FadeTransition>(tester, NfSheetSurface).opacity.value,
        closeTo(out120, 1e-9),
      );
      await tester.pumpAndSettle();
      expect(sheet, findsNothing);
    },
  );
  testWidgets(
    'at rest an overlay schedules no frame and runs no ticker, whatever the kind',
    (tester) async {
      for (final (kind, surface, preset) in _kinds) {
        // Not settled: the entrance has to end by itself and leave no frame
        // and no ticker behind it. A second is longer than the entrance and
        // than the press of the opener's button under it.
        await pushing(tester, kind, preset);
        await tester.pump(const Duration(milliseconds: 500));
        await tester.pump(const Duration(milliseconds: 500));
        expect(find.byType(surface), findsOneWidget, reason: kind.name);
        expect(tester.binding.hasScheduledFrame, isFalse, reason: kind.name);
        expect(tester.hasRunningAnimations, isFalse, reason: kind.name);
      }
    },
  );
  testWidgets(
    'turning Reduce Motion on or off with an overlay open leaves its content and the state of it where they are (1C Ruling 18)',
    (tester) async {
      for (final (kind, surface, preset) in _kinds) {
        await openWith(
          tester,
          (c) => openKind(c, kind, builder: (_) => const _Probe()),
          preset: preset,
        );
        final before = tester.state(find.byType(_Probe));
        for (final on in [true, false]) {
          setReduceMotion(tester, on);
          await tester.pumpAndSettle();
          expect(
            tester.state(find.byType(_Probe)),
            same(before),
            reason: '${kind.name} reduced: $on',
          );
          expect(find.byType(surface), findsOneWidget, reason: kind.name);
        }
      }
    },
  );

  // ---- Beyond the brief: the surfaces -------------------------------------

  testWidgets(
    'every presenter opens its surface, hands initialFocus on, and completes with what pops it',
    (tester) async {
      final target = FocusNode(debugLabel: 'target');
      addTearDown(target.dispose);
      Widget two(BuildContext _) => Column(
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
      );
      for (final (name, preset, surface, show)
          in <
            (
              String,
              FormFactorPreset,
              Type,
              Future<int?> Function(BuildContext, WidgetBuilder, FocusNode),
            )
          >[
            (
              'sheet',
              FormFactorPreset.phonePortrait,
              NfSheetSurface,
              (c, b, f) => showNfSheet<int>(c, builder: b, initialFocus: f),
            ),
            (
              'dialog',
              FormFactorPreset.desktop,
              NfDialogSurface,
              (c, b, f) => showNfDialog<int>(c, builder: b, initialFocus: f),
            ),
            (
              'side sheet',
              FormFactorPreset.desktop,
              NfSideSheetSurface,
              (c, b, f) => showNfSideSheet<int>(c, builder: b, initialFocus: f),
            ),
            (
              'TV panel',
              FormFactorPreset.tv,
              NfTvPanelSurface,
              (c, b, f) => showNfTvPanel<int>(c, builder: b, initialFocus: f),
            ),
            (
              'popover',
              FormFactorPreset.desktop,
              NfPopoverSurface,
              (c, b, f) => showNfPopover<int>(
                c,
                builder: b,
                at: const Offset(300, 200),
                initialFocus: f,
              ),
            ),
            (
              'full screen',
              FormFactorPreset.tv,
              NfFullScreenSurface,
              (c, b, f) =>
                  showNfFullScreen<int>(c, builder: b, initialFocus: f),
            ),
          ]) {
        late Future<int?> result;
        await openWith(
          tester,
          (c) => result = show(c, two, target),
          preset: preset,
        );
        expect(find.byType(surface), findsOneWidget, reason: name);
        expect(focusedStopId(), 'two', reason: name);
        Navigator.of(tester.element(find.byType(surface))).pop(5);
        await tester.pumpAndSettle();
        expect(await result, 5, reason: name);
        expect(focusedStopId(), 'opener', reason: name);
      }
    },
  );
  testWidgets(
    'sheet: top r28 and the sheet shadow, a medium title above the content, 20 dp at the sides, no taller than 90 % of the room above the keyboard (FB-SHEET)',
    (tester) async {
      late BuildContext inner;
      await openWith(
        tester,
        (c) => showNfSheet<void>(
          c,
          title: 'Select provider',
          builder: (ctx) {
            inner = ctx;
            return const SizedBox(key: ValueKey('c'), height: 2000);
          },
        ),
      );
      final sheet = find.byType(NfSheetSurface);
      final box = decorationOf(tester, NfSheetSurface);
      expect(
        box.borderRadius,
        const BorderRadius.vertical(top: Radius.circular(28)),
      );
      expect(box.boxShadow, NfElevation.forDevice(DeviceClass.phone).sheet);
      final title = tester.widget<Text>(find.text('Select provider')).style!;
      expect(
        [title.fontSize, title.fontWeight, title.color],
        [17, FontWeight.w600, const Color(0xFFF5F5F5)],
      );
      // The grabber is the outline colour, round.
      final grabber =
          tester
                  .widget<DecoratedBox>(
                    find
                        .descendant(
                          of: find.byKey(const ValueKey('nf.grabber')),
                          matching: find.byType(DecoratedBox),
                        )
                        .first,
                  )
                  .decoration
              as BoxDecoration;
      expect(grabber.color, const Color(0xFF3D3D3D));
      expect(grabber.borderRadius, BorderRadius.circular(2));
      // 12 above the grabber, the grabber, 12 below it: the title starts at 28.
      final top = tester.getTopLeft(sheet).dy;
      expect(
        tester.getTopLeft(find.text('Select provider')),
        Offset(20, top + 12 + 4 + 12),
      );
      // The title's line is 24 high and 12 of room follow it.
      expect(
        tester.getTopLeft(find.byKey(const ValueKey('c'))).dy,
        top + 12 + 4 + 12 + 24 + 12,
      );
      expect(tester.getSize(sheet).height, closeTo(844 * 0.9, 1e-6));
      expect(tester.getBottomLeft(sheet).dy, 844);
      // The content scrolls inside: the sheet did not grow to it.
      expect(tester.getSize(find.byKey(const ValueKey('c'))).width, 350);
      tester.view.viewInsets = const FakeViewPadding(bottom: 300 * 3);
      addTearDown(tester.view.resetViewInsets);
      await tester.pumpAndSettle();
      expect(tester.getSize(sheet).height, closeTo((844 - 300) * 0.9, 1e-6));
      expect(tester.getBottomLeft(sheet).dy, 844 - 300);
      // The keyboard is spent: the content does not pad for it again.
      expect(MediaQuery.viewInsetsOf(inner).bottom, 0);
    },
  );
  testWidgets(
    'the surfaces scroll their content in views of their own, and leave the route\'s primary controller to the content',
    (tester) async {
      late BuildContext inner;
      // The full screen has no scroll view of its own: it holds its content as
      // it is, so there is nothing for this to say of it.
      for (final (kind, _, preset) in _kinds.where(
        (k) => k.$1 != OverlayKind.fullScreen,
      )) {
        await openWith(
          tester,
          (c) => openKind(
            c,
            kind,
            builder: (ctx) {
              inner = ctx;
              return const SizedBox(height: 2000);
            },
          ),
          preset: preset,
        );
        expect(
          PrimaryScrollController.of(inner).hasClients,
          isFalse,
          reason: kind.name,
        );
      }
    },
  );
  testWidgets(
    'sheet: 640 wide and in the middle in a wide window; the home indicator is padded for and left out of the content\'s media',
    (tester) async {
      late BuildContext inner;
      await openWith(
        tester,
        (c) => showNfSheet<void>(
          c,
          builder: (ctx) {
            inner = ctx;
            return const SizedBox(key: ValueKey('c'), height: 50);
          },
        ),
        preset: FormFactorPreset.phoneLandscape,
      );
      final surface = find
          .descendant(
            of: find.byType(NfSheetSurface),
            matching: find.byKey(const ValueKey('nf.surface')),
          )
          .first;
      expect(
        [tester.getSize(surface).width, tester.getTopLeft(surface).dx],
        [640, (844 - 640) / 2],
      );
      tester.view.padding = const FakeViewPadding(bottom: 34 * 3);
      tester.view.viewPadding = const FakeViewPadding(bottom: 34 * 3);
      addTearDown(tester.view.resetPadding);
      addTearDown(tester.view.resetViewPadding);
      await tester.pumpAndSettle();
      expect(
        tester.getBottomLeft(surface).dy -
            tester.getBottomLeft(find.byKey(const ValueKey('c'))).dy,
        20 + 34,
      );
      expect(MediaQuery.paddingOf(inner).bottom, 0);
    },
  );
  testWidgets(
    'dialog: in the middle of a phone held sideways, on whichever side '
    'its camera is, and clear of it',
    (tester) async {
      addTearDown(tester.view.reset);
      for (final (left, right, width) in [
        (48.0, 0.0, 844.0),
        (0.0, 48.0, 844.0),
        // Too narrow for its whole width beside the camera.
        (48.0, 0.0, 560.0),
      ]) {
        await tester.pumpWidget(const SizedBox());
        await openWith(
          tester,
          (c) => showNfDialog<void>(c, title: 'Add repository', builder: body),
          preset: FormFactorPreset.phoneLandscape,
        );
        final camera = FakeViewPadding(left: left * 3, right: right * 3);
        tester.view
          ..physicalSize = Size(width, 390) * 3
          ..padding = camera
          ..viewPadding = camera;
        await tester.pumpAndSettle();
        final dialog = tester.getRect(find.byType(NfDialogSurface));
        expect(dialog.center.dx, width / 2);
        expect(dialog.left, greaterThanOrEqualTo(left + 24));
        expect(dialog.right, lessThanOrEqualTo(width - right - 24));
      }
    },
  );
  testWidgets(
    'dialog: r28, the dialog shadow, the large title 28 dp in, 16 above the content and 24 below it, and no close button (FB-DIALOG)',
    (tester) async {
      await openWith(
        tester,
        (c) => showNfDialog<void>(c, title: 'Add repository', builder: body),
        preset: FormFactorPreset.desktop,
      );
      final dialog = find.byType(NfDialogSurface);
      final box = decorationOf(tester, NfDialogSurface);
      expect(box.borderRadius, BorderRadius.circular(28));
      expect(box.boxShadow, NfElevation.forDevice(DeviceClass.desktop).dialog);
      final title = tester.widget<Text>(find.text('Add repository')).style!;
      expect(
        [title.fontSize, title.fontWeight, title.color],
        [28, FontWeight.w600, const Color(0xFFF5F5F5)],
      );
      final origin = tester.getTopLeft(dialog);
      expect(
        tester.getTopLeft(find.text('Add repository')) - origin,
        const Offset(28, 28),
      );
      // 28 + the title's line of 34 + 16, then two buttons of 40, then 24.
      expect(
        tester.getTopLeft(find.widgetWithText(NfButton, 'One')).dy - origin.dy,
        28 + 34 + 16,
      );
      expect(tester.getSize(dialog).height, 28 + 34 + 16 + 2 * 40 + 24);
      expect(
        find.descendant(of: dialog, matching: find.byType(NfIconButton)),
        findsNothing,
      );
      // Without a title there is no title row, and no gap in its place.
      await openWith(
        tester,
        (c) => showNfDialog<void>(c, builder: body),
        preset: FormFactorPreset.desktop,
      );
      expect(tester.getSize(dialog).height, 28 + 2 * 40 + 24);
    },
  );
  testWidgets(
    'dialog: r21 on a TV, 312 when a route gives it that width, as wide as the window leaves it in a narrow one, above the keyboard',
    (tester) async {
      await openWith(
        tester,
        (c) => showNfDialog<void>(c, builder: body),
        preset: FormFactorPreset.tv,
      );
      expect(
        decorationOf(tester, NfDialogSurface).borderRadius,
        BorderRadius.circular(21),
      );
      await openWith(
        tester,
        (c) => Navigator.of(c, rootNavigator: true).push(
          NfOverlayRoute<void>(
            kind: OverlayKind.dialog560,
            builder: body,
            width: 312,
          ),
        ),
      );
      expect(tester.getSize(find.byType(NfDialogSurface)).width, 312);
      await openWith(
        tester,
        (c) => showNfDialog<void>(c, builder: body),
        preset: FormFactorPreset.desktopNarrow,
      );
      expect(tester.getSize(find.byType(NfDialogSurface)).width, 500 - 2 * 24);
      late BuildContext inner;
      await openWith(
        tester,
        (c) => showNfDialog<void>(
          c,
          builder: (ctx) {
            inner = ctx;
            return body(ctx);
          },
        ),
        preset: FormFactorPreset.tabletPortrait,
      );
      tester.view.viewInsets = const FakeViewPadding(bottom: 500 * 2);
      addTearDown(tester.view.resetViewInsets);
      await tester.pumpAndSettle();
      // In the middle of the room there is above the keyboard, which is the
      // window less its 500.
      expect(
        tester.getCenter(find.byType(NfDialogSurface)).dy,
        (1194 - 500) / 2,
      );
      expect(
        tester.getBottomLeft(find.byType(NfDialogSurface)).dy,
        lessThanOrEqualTo(1194 - 500 - 24),
      );
      // The keyboard is spent: the content does not pad for it again.
      expect(MediaQuery.viewInsetsOf(inner).bottom, 0);
    },
  );
  testWidgets(
    'a focus ring at the edge of the content is whole: the scroll view does not cut it (IX-01)',
    (tester) async {
      // Wide, and too long to fit: a scroll view clips only when its content
      // overflows it.
      Widget stretched(BuildContext _) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          NfButton(label: 'One', stopId: 'one', onPressed: () {}),
          for (var i = 0; i < 30; i++)
            NfButton(label: 'Row $i', stopId: 'row$i', onPressed: () {}),
        ],
      );
      // A phone's control sits in a touch target larger than its face, which
      // hides how far the clip reaches above it: a narrow desktop window gets a
      // sheet too, with controls that are their own box.
      final cases = [
        ..._kinds,
        (
          OverlayKind.bottomSheet,
          NfSheetSurface,
          FormFactorPreset.desktopNarrow,
        ),
      ];
      for (final (kind, surface, preset) in cases) {
        // A TV draws no ring, and the full screen has no scroll view.
        if (preset == FormFactorPreset.tv) continue;
        await openWith(
          tester,
          (c) => openKind(c, kind, builder: stretched),
          preset: preset,
        );
        expect(focusedStopId(), 'one', reason: kind.name);
        // The ring follows the button's own face, which on a phone sits inside
        // a larger touch target.
        final face = tester.getRect(
          find
              .descendant(
                of: find.widgetWithText(NfButton, 'One'),
                matching: find.byKey(const ValueKey('nf.surface')),
              )
              .first,
        );
        // 2 dp of black gap, then 3 dp of ring: the ring's middle is 3.5 out.
        const white = 0xFFF5F5F5;
        expectColor(
          await pixelAt(
            tester,
            find.byType(surface),
            face.centerLeft - const Offset(3.5, 0),
          ),
          white,
        );
        expectColor(
          await pixelAt(
            tester,
            find.byType(surface),
            face.topCenter - const Offset(0, 3.5),
          ),
          white,
        );
        // Its outermost row, 5 dp out, too: that is the whole reach.
        expectColor(
          await pixelAt(
            tester,
            find.byType(surface),
            face.topCenter - const Offset(0, 4.6),
          ),
          white,
        );
      }
    },
  );
  testWidgets(
    'a focused TV control that grows past the edge of the content is whole too (IX-13)',
    (tester) async {
      await openWith(
        tester,
        (c) => showNfTvPanel<void>(
          c,
          title: 'Title',
          builder: (_) => Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              NfButton(
                label: 'A longer label',
                stopId: 'one',
                onPressed: () {},
              ),
              for (var i = 0; i < 40; i++)
                NfButton(
                  label: 'A longer label $i',
                  stopId: 'row$i',
                  onPressed: () {},
                ),
            ],
          ),
        ),
        preset: FormFactorPreset.tv,
      );
      expect(focusedStopId(), 'one');
      final button = find.widgetWithText(NfButton, 'A longer label');
      final box = tester.getRect(button);
      // The face is drawn ×1.1, from its middle, so it reaches past the box.
      final grown = tester.getRect(
        find
            .descendant(
              of: button,
              matching: find.byKey(const ValueKey('nf.surface')),
            )
            .first,
      );
      expect(grown.left, lessThan(box.left - 4));
      expect(grown.top, lessThan(box.top));
      const white = 0xFFF5F5F5;
      expectColor(
        await pixelAt(
          tester,
          find.byType(NfTvPanelSurface),
          Offset(grown.left + 1.5, grown.center.dy),
        ),
        white,
      );
      expectColor(
        await pixelAt(
          tester,
          find.byType(NfTvPanelSurface),
          Offset(grown.center.dx, grown.top + 1),
        ),
        white,
      );
    },
  );
  testWidgets(
    'a surface that stands on its own has the width of its own and takes the height it is given',
    (tester) async {
      await pumpKit(
        tester,
        const Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              NfDialogSurface(child: SizedBox(height: 20)),
              NfPopoverSurface(child: SizedBox(height: 20)),
              SizedBox(
                height: 100,
                child: NfSideSheetSurface(child: Builder(builder: body)),
              ),
              SizedBox(
                height: 100,
                child: NfTvPanelSurface(child: Builder(builder: body)),
              ),
            ],
          ),
        ),
        preset: FormFactorPreset.desktop,
      );
      expect(
        [
          tester.getSize(find.byType(NfDialogSurface)).width,
          tester.getSize(find.byType(NfPopoverSurface)).width,
          tester.getSize(find.byType(NfSideSheetSurface)),
          tester.getSize(find.byType(NfTvPanelSurface)),
        ],
        [560, 248, const Size(400, 100), const Size(360, 100)],
      );
    },
  );
  testWidgets(
    'a dialog that is taller than the room keeps 24 dp from the safe area, and the popover 12',
    (tester) async {
      await openWith(
        tester,
        (c) => showNfDialog<void>(
          c,
          title: 'Title',
          builder: (_) => const SizedBox(height: 2000),
        ),
        preset: FormFactorPreset.desktop,
      );
      tester.view.padding = const FakeViewPadding(top: 100, bottom: 60);
      tester.view.viewPadding = const FakeViewPadding(top: 100, bottom: 60);
      addTearDown(tester.view.resetPadding);
      addTearDown(tester.view.resetViewPadding);
      await tester.pumpAndSettle();
      final dialog = tester.getRect(find.byType(NfDialogSurface));
      expect([dialog.top, dialog.bottom], [100 + 24, 900 - 60 - 24]);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      await openWith(
        tester,
        (c) => showNfPopover<void>(
          c,
          builder: (_) => const SizedBox(height: 2000),
          at: const Offset(100, 0),
        ),
        preset: FormFactorPreset.desktop,
      );
      tester.view.padding = const FakeViewPadding(top: 100, bottom: 60);
      tester.view.viewPadding = const FakeViewPadding(top: 100, bottom: 60);
      await tester.pumpAndSettle();
      final popover = tester.getRect(find.byType(NfPopoverSurface));
      expect([popover.top, popover.bottom], [100 + 12, 900 - 60 - 12]);
    },
  );
  testWidgets(
    'side sheet: square and with no shadow, the title 20 in; it pads for the status bar, and for a notch at its end side beside its width (EXT-SIDESHEET)',
    (tester) async {
      await openWith(
        tester,
        (c) => showNfSideSheet<void>(c, title: 'Details', builder: body),
        preset: FormFactorPreset.desktop,
      );
      final box = decorationOf(tester, NfSideSheetSurface);
      expect([box.borderRadius, box.boxShadow, box.border], [null, null, null]);
      final sheet = find.byType(NfSideSheetSurface);
      expect(
        tester.getTopLeft(find.text('Details')) - tester.getTopLeft(sheet),
        const Offset(20, 24),
      );
      final button = find.widgetWithText(NfButton, 'One');
      final (width, atEnd) = (
        tester.getSize(sheet).width,
        tester.getTopRight(sheet).dx - tester.getTopRight(button).dx,
      );
      const notched = FakeViewPadding(left: 59, top: 40, right: 59);
      tester.view.padding = notched;
      tester.view.viewPadding = notched;
      addTearDown(tester.view.resetPadding);
      addTearDown(tester.view.resetViewPadding);
      await tester.pumpAndSettle();
      expect(
        tester.getTopLeft(find.text('Details')).dy -
            tester.getTopLeft(find.byType(NfSideSheetSurface)).dy,
        24 + 40,
      );
      expect(tester.getSize(sheet).width, width + 59);
      expect(
        tester.getTopRight(sheet).dx - tester.getTopRight(button).dx,
        atEnd + 59,
      );
      expect(
        MediaQuery.paddingOf(tester.element(button)),
        EdgeInsets.zero,
        reason: 'what the sheet has kept clear isn\'t kept clear again',
      );
    },
  );
  testWidgets(
    'side sheet: a drag toward the end edge closes it, a short one lets it back, and a drag the other way does nothing; mirrored in RTL',
    (tester) async {
      for (final direction in TextDirection.values) {
        final toEnd = direction == TextDirection.ltr ? 1.0 : -1.0;
        await openWith(
          tester,
          (c) => showNfSideSheet<void>(c, title: 'Details', builder: body),
          preset: FormFactorPreset.desktop,
          direction: direction,
        );
        final sheet = find.byType(NfSideSheetSurface);
        final rest = tester.getRect(sheet);
        await tester.drag(sheet, Offset(-toEnd * 200, 0));
        await tester.pumpAndSettle();
        expect(tester.getRect(sheet), rest, reason: '${direction.name} away');
        await tester.drag(sheet, Offset(toEnd * 40, 0));
        await tester.pumpAndSettle();
        expect(tester.getRect(sheet), rest, reason: '${direction.name} short');
        await tester.drag(sheet, Offset(toEnd * 300, 0));
        await tester.pumpAndSettle();
        expect(sheet, findsNothing, reason: '${direction.name} far');
        expect(focusedStopId(), 'opener');
        // A quick flick closes it however short it is.
        await openWith(
          tester,
          (c) => showNfSideSheet<void>(c, title: 'Details', builder: body),
          preset: FormFactorPreset.desktop,
          direction: direction,
        );
        await tester.fling(sheet, Offset(toEnd * 60, 0), 2000);
        await tester.pumpAndSettle();
        expect(sheet, findsNothing, reason: '${direction.name} flick');
      }
    },
  );
  testWidgets(
    'a PopScope that is told of the pop it refused can tell a pointer '
    'from Back and Esc',
    (tester) async {
      for (final preset in [
        FormFactorPreset.phonePortrait,
        FormFactorPreset.desktop,
      ]) {
        final byPointer = <bool>[];
        late NfOverlayRoute<Object?> route;
        final isPhone = preset == FormFactorPreset.phonePortrait;
        Widget keeps(BuildContext context) => Builder(
          builder: (inner) {
            route = ModalRoute.of(inner)! as NfOverlayRoute<Object?>;
            return PopScope(
              canPop: false,
              onPopInvokedWithResult: (didPop, _) =>
                  byPointer.add(route.isPointerClosing),
              child: body(context),
            );
          },
        );
        await openWith(
          tester,
          (c) => isPhone
              ? showNfSheet<void>(c, title: 'Title', builder: keeps)
              : showNfSideSheet<void>(c, title: 'Title', builder: keeps),
          preset: preset,
        );
        await tester.tapAt(const Offset(20, 20));
        await tester.pumpAndSettle();
        expect(byPointer, [true], reason: '${preset.name}: beside it');
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(byPointer, [true, false, false], reason: '${preset.name}: keys');
        if (isPhone) {
          await tester.fling(
            find.byKey(const ValueKey('nf.grabber')),
            const Offset(0, 300),
            1500,
          );
        } else {
          await tester.fling(
            find.byType(NfSideSheetSurface),
            const Offset(300, 0),
            1500,
          );
        }
        await tester.pumpAndSettle();
        expect(byPointer, [
          true,
          false,
          false,
          true,
        ], reason: '${preset.name}: drag');
        expect(route.isPointerClosing, isFalse);
        expect(route.isCurrent, isTrue);
      }
    },
  );
  testWidgets(
    'a drag that closes a sheet goes through the route\'s pop, so a PopScope that refuses it keeps the sheet',
    (tester) async {
      await openWith(
        tester,
        (c) => showNfSheet<void>(
          c,
          title: 'Title',
          builder: (_) => PopScope(canPop: false, child: body(c)),
        ),
      );
      final sheet = find.byType(NfSheetSurface);
      final rest = tester.getRect(sheet);
      await tester.drag(
        find.byKey(const ValueKey('nf.grabber')),
        const Offset(0, 400),
      );
      await tester.pumpAndSettle();
      expect(sheet, findsOneWidget);
      expect(tester.getRect(sheet), rest);
      await openWith(
        tester,
        (c) => showNfSideSheet<void>(
          c,
          builder: (_) => PopScope(canPop: false, child: body(c)),
        ),
        preset: FormFactorPreset.desktop,
      );
      final side = find.byType(NfSideSheetSurface);
      final sideRest = tester.getRect(side);
      await tester.drag(side, const Offset(300, 0));
      await tester.pumpAndSettle();
      expect(tester.getRect(side), sideRest);
    },
  );
  testWidgets(
    'TV panel: square and with no shadow, the title 20 dp, a subtitle under it, 16 dp above the content, padding 24·28·24·24; it hugs the left edge in RTL (FB-SIDE-PANEL)',
    (tester) async {
      await openWith(
        tester,
        (c) => showNfTvPanel<void>(
          c,
          title: 'Search in',
          subtitle: 'Pick a provider',
          builder: body,
        ),
        preset: FormFactorPreset.tv,
      );
      final box = decorationOf(tester, NfTvPanelSurface);
      expect(
        [box.borderRadius, box.color, box.boxShadow, box.border],
        [null, const Color(0xFF101010), null, null],
      );
      final title = tester.widget<Text>(find.text('Search in')).style!;
      final subtitle = tester.widget<Text>(find.text('Pick a provider')).style!;
      expect(
        [title.fontSize, title.fontWeight, subtitle.fontSize, subtitle.color],
        [20, FontWeight.w600, 12, const Color(0xFFABABAB)],
      );
      final origin = tester.getTopLeft(find.byType(NfTvPanelSurface));
      expect(
        tester.getTopLeft(find.text('Search in')) - origin,
        const Offset(24, 28),
      );
      expect(
        tester.getTopLeft(find.text('Pick a provider')).dy,
        tester.getBottomLeft(find.text('Search in')).dy,
      );
      // 16 dp between the title block and the content below it.
      expect(
        tester.getTopLeft(find.widgetWithText(NfButton, 'One')).dy -
            tester.getBottomLeft(find.text('Pick a provider')).dy,
        16,
      );
      await openWith(
        tester,
        (c) => showNfTvPanel<void>(c, title: 'Search in', builder: body),
        preset: FormFactorPreset.tv,
        direction: TextDirection.rtl,
      );
      expect(
        tester.getRect(find.byType(NfTvPanelSurface)),
        const Rect.fromLTWH(0, 0, 360, 540),
      );
      expect(tester.getTopRight(find.text('Search in')).dx, 360 - 24);
    },
  );
  testWidgets(
    'popover: 248 wide with its start corner at the anchor; it flips to the other side of the point at an edge and stays inside (KC-MENUS)',
    (tester) async {
      Future<Rect> placed(
        Offset at, {
        TextDirection? direction,
        double? width,
      }) async {
        await openWith(
          tester,
          (c) => showNfPopover<void>(
            c,
            builder: body,
            at: at,
            width: width ?? 248,
          ),
          preset: FormFactorPreset.desktop,
          direction: direction ?? TextDirection.ltr,
        );
        return tester.getRect(find.byType(NfPopoverSurface));
      }

      var r = await placed(const Offset(100, 100));
      expect([r.topLeft, r.width], [const Offset(100, 100), 248]);
      r = await placed(const Offset(100, 100), width: 300);
      expect(r.width, 300);
      // At the right edge it extends to the left of the point, at the bottom
      // edge above it.
      r = await placed(const Offset(1420, 100));
      expect([r.right, r.top], [1420, 100]);
      r = await placed(const Offset(100, 880));
      expect([r.left, r.bottom], [100, 880]);
      r = await placed(const Offset(1420, 880));
      expect([r.right, r.bottom], [1420, 880]);
      // In right-to-left the end corner is at the point: it extends to the left.
      r = await placed(const Offset(600, 100), direction: TextDirection.rtl);
      expect([r.right, r.top], [600, 100]);
      r = await placed(const Offset(100, 100), direction: TextDirection.rtl);
      expect([r.left, r.top], [100, 100]);
      // Never off the window, never closer than 12 to its edge.
      r = await placed(const Offset(1440, 0));
      expect([r.right, r.top], [1440 - 12, 12]);
    },
  );
  testWidgets(
    'popover: padded by 6 round its content, a hairline and the popover shadow; a content taller than the room scrolls inside it',
    (tester) async {
      await openWith(
        tester,
        (c) => showNfPopover<void>(
          c,
          builder: (_) => const SizedBox(key: ValueKey('c'), height: 3000),
          at: const Offset(300, 200),
        ),
        preset: FormFactorPreset.desktop,
      );
      final box = decorationOf(tester, NfPopoverSurface);
      expect(box.color, const Color(0xFF101010));
      expect(box.borderRadius, BorderRadius.circular(16));
      expect(box.border, Border.all(color: const Color(0x14FFFFFF)));
      expect(box.boxShadow, NfElevation.forDevice(DeviceClass.desktop).popover);
      final popover = tester.getRect(find.byType(NfPopoverSurface));
      expect([popover.top, popover.bottom], [12, 900 - 12]);
      expect(tester.getSize(find.byKey(const ValueKey('c'))).width, 248 - 12);
    },
  );
  testWidgets(
    'a popover that is given no anchor opens under the start corner of the control that opened it',
    (tester) async {
      for (final direction in TextDirection.values) {
        await pumpKit(
          tester,
          Center(
            child: Builder(
              builder: (c) => NfButton(
                label: 'Open',
                stopId: 'opener',
                autofocus: true,
                onPressed: () =>
                    unawaited(showNfPopover<void>(c, builder: body)),
              ),
            ),
          ),
          preset: FormFactorPreset.desktop,
          direction: direction,
        );
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pumpAndSettle();
        final opener = tester.getRect(find.widgetWithText(NfButton, 'Open'));
        final popover = tester.getRect(find.byType(NfPopoverSurface));
        expect(
          direction == TextDirection.ltr ? popover.topLeft : popover.topRight,
          direction == TextDirection.ltr
              ? opener.bottomLeft
              : opener.bottomRight,
          reason: direction.name,
        );
      }
    },
  );
  testWidgets(
    'text outside a control takes the body style and no underline in any overlay (1C Ruling 62)',
    (tester) async {
      for (final (kind, _, preset) in _kinds) {
        await openWith(
          tester,
          (c) => openKind(
            c,
            kind,
            builder: (_) => const Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                NfSectionHeader(title: 'Section'),
                Text('Plain'),
              ],
            ),
          ),
          preset: preset,
        );
        expect(
          painted(tester, 'Section').decoration,
          TextDecoration.none,
          reason: kind.name,
        );
        expect(
          painted(tester, 'Plain'),
          Theme.of(tester.element(find.text('Plain'))).textTheme.bodyMedium,
          reason: kind.name,
        );
      }
    },
  );
  testWidgets(
    'a title is in RTL at the start, the right: a dialog\'s and a sheet\'s',
    (tester) async {
      await openWith(
        tester,
        (c) => showNfDialog<void>(c, title: 'Add repository', builder: body),
        preset: FormFactorPreset.desktop,
        direction: TextDirection.rtl,
      );
      expect(
        tester.getTopRight(find.byType(NfDialogSurface)).dx -
            tester.getTopRight(find.text('Add repository')).dx,
        28,
      );
      await openWith(
        tester,
        (c) => showNfSheet<void>(c, title: 'Select provider', builder: body),
        direction: TextDirection.rtl,
      );
      expect(390 - tester.getTopRight(find.text('Select provider')).dx, 20);
    },
  );
  testWidgets(
    'no overflow at 200 % text in a sheet, a dialog, a side sheet or a popover, titles that wrap included',
    (tester) async {
      for (final (kind, _, preset) in _kinds) {
        if (preset == FormFactorPreset.tv) continue; // a TV ignores the scale
        await openWith(
          tester,
          (c) => openKind(
            c,
            kind,
            title: 'Add a repository to your extensions',
            at: const Offset(200, 200),
          ),
          preset: preset,
          textScale: 2.0,
        );
        expect(tester.takeException(), isNull, reason: kind.name);
      }
    },
  );

  // ---- Beyond the brief: what a screen reader meets -----------------------

  testWidgets(
    'semantics: the surface scopes the route and its title names it, once; the page below is out of reach, and the scrim comes last, labelled with Dismiss, only when it takes a tap (1C Ruling 158)',
    (tester) async {
      Future<void> check(
        OverlayKind kind,
        Type surface,
        FormFactorPreset preset,
      ) async {
        for (final dismissible in [true, false]) {
          await openWith(
            tester,
            (c) => Navigator.of(c, rootNavigator: true).push(
              NfOverlayRoute<void>(
                kind: kind,
                builder: body,
                title: kind == OverlayKind.fullScreen ? null : 'Title',
                dismissible: dismissible,
                anchor: const Offset(300, 200),
              ),
            ),
            preset: preset,
          );
          final titled = kind != OverlayKind.fullScreen;
          // Where the title is drawn, its heading names the route, and the
          // surface only scopes it; a popover draws none, and the surface
          // names it for a screen reader alone (1C Rulings 125 and 158).
          final drawn = titled && kind != OverlayKind.popover;
          expect(
            tester.getSemantics(find.byType(surface)),
            isSemantics(
              scopesRoute: true,
              namesRoute: titled && !drawn,
              label: titled && !drawn ? 'Title' : '',
            ),
            reason: '${kind.name} dismissible: $dismissible',
          );
          if (drawn) {
            final title = tester.getSemantics(find.text('Title'));
            expect(
              title,
              isSemantics(isHeader: true, namesRoute: true, label: 'Title'),
              reason: kind.name,
            );
            // The title of a route, as a page's is.
            expect(title.getSemanticsData().headingLevel, 1, reason: kind.name);
          } else {
            expect(find.text('Title'), findsNothing, reason: kind.name);
          }
          // One node in the whole tree says the title.
          expect(
            nodesWhere(tester, (label) => label == 'Title'),
            titled ? 1 : 0,
            reason: '${kind.name} dismissible: $dismissible',
          );
          expect(
            [
              for (final n
                  in tester.semantics.simulatedAccessibilityTraversal())
                n.label,
            ],
            [if (drawn) 'Title', 'One', 'Two', if (dismissible) 'Dismiss'],
            reason: '${kind.name} dismissible: $dismissible',
          );
        }
      }

      final handle = tester.ensureSemantics();
      try {
        for (final (kind, surface, preset) in _kinds) {
          await check(kind, surface, preset);
        }
      } finally {
        handle.dispose();
      }
    },
  );

  // ---- Fix round 1: what the review found --------------------------------

  testWidgets(
    'a drag that a PopScope refuses by putting a confirm over the surface still lets the surface back, whole and current once the confirm is gone (1C Ruling 117)',
    (tester) async {
      for (final (kind, preset, direction) in _draggables) {
        final side = kind == OverlayKind.sideSheet400;
        final type = side ? NfSideSheetSurface : NfSheetSurface;
        late BuildContext inner;
        await openWith(
          tester,
          (c) => openKind(
            c,
            kind,
            builder: (ctx) {
              inner = ctx;
              return PopScope(
                canPop: false,
                // "Discard changes?": the handler pushes a route of its own.
                onPopInvokedWithResult: (didPop, _) {
                  if (!didPop) {
                    unawaited(
                      showNfDialog<bool>(
                        ctx,
                        title: 'Discard changes?',
                        builder: body,
                      ),
                    );
                  }
                },
                child: body(ctx),
              );
            },
          ),
          preset: preset,
          direction: direction,
        );
        final route = ModalRoute.of(inner)!;
        final surface = find.byType(type);
        final rest = tester.getRect(surface);
        final reason = '${kind.name} ${direction.name}';
        await tester.dragFrom(grip(tester, kind), out(kind, direction, 1000));
        await tester.pumpAndSettle();
        // The confirm is up over the surface, which is back where it was.
        expect(find.byType(NfDialogSurface), findsOneWidget, reason: reason);
        expect(route.isActive, isTrue, reason: reason);
        expect(route.isCurrent, isFalse, reason: reason);
        expect(route.animation!.value, 1.0, reason: reason);
        expect(tester.getRect(surface), rest, reason: reason);
        // Keep editing: the confirm closes, and the surface is there to go on.
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();
        expect(find.byType(NfDialogSurface), findsNothing, reason: reason);
        expect(route.isCurrent, isTrue, reason: reason);
        expect(tester.getRect(surface), rest, reason: reason);
        expect(focusedStopId(), isNotNull, reason: reason);
      }
    },
  );

  group('a route pushed in the frame an overlay pops keeps the focus it asks for (1C Ruling 118)', () {
    /// Opens a sheet by a key, presses Enter on its one button, which pops the
    /// sheet, and has [then] run in the continuation of the sheet's future, in
    /// the frame of the pop.
    Future<void> sheetThen(
      WidgetTester tester,
      Future<void> Function(BuildContext page) then,
    ) async {
      await pumpKit(
        tester,
        Builder(
          builder: (c) => NfButton(
            label: 'Open',
            stopId: 'opener',
            autofocus: true,
            onPressed: () => unawaited(() async {
              final picked = await showNfSheet<String>(
                c,
                builder: (ctx) => NfButton(
                  label: 'Pick',
                  stopId: 'pick',
                  onPressed: () => Navigator.of(ctx).pop('picked'),
                ),
              );
              if (picked == 'picked' && c.mounted) await then(c);
            }()),
          ),
        ),
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(focusedStopId(), 'pick');
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
    }

    testWidgets('a dialog that autofocuses a control of its own keeps it', (
      tester,
    ) async {
      await sheetThen(
        tester,
        (page) => showNfDialog<void>(
          page,
          builder: (_) => Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              NfButton(label: 'One', stopId: 'one', onPressed: () {}),
              NfButton(
                label: 'Two',
                stopId: 'two',
                autofocus: true,
                onPressed: () {},
              ),
            ],
          ),
        ),
      );
      expect(find.byType(NfDialogSurface), findsOneWidget);
      expect(focusedStopId(), 'two');
    });

    testWidgets('a page that autofocuses a control of its own keeps it', (
      tester,
    ) async {
      await sheetThen(
        tester,
        (page) => Navigator.of(page).push(
          MaterialPageRoute<void>(
            builder: (_) => Center(
              child: NfButton(
                label: 'Page2',
                stopId: 'page2',
                autofocus: true,
                onPressed: () {},
              ),
            ),
          ),
        ),
      );
      expect(find.text('Page2'), findsOneWidget);
      expect(focusedStopId(), 'page2');
    });

    testWidgets(
      'a dialog opened by touch after a key is left with Esc to close it: focus does not land under it',
      (tester) async {
        await pumpKit(
          tester,
          Builder(
            builder: (c) => Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                NfButton(
                  label: 'Other',
                  stopId: 'other',
                  autofocus: true,
                  onPressed: () {},
                ),
                NfButton(
                  label: 'Open',
                  stopId: 'opener',
                  onPressed: () => unawaited(() async {
                    final picked = await showNfSheet<String>(
                      c,
                      builder: (ctx) => NfButton(
                        label: 'Remove',
                        stopId: 'remove',
                        onPressed: () => Navigator.of(ctx).pop('remove'),
                      ),
                    );
                    if (picked == 'remove' && c.mounted) {
                      await showNfDialog<void>(c, builder: body);
                    }
                  }()),
                ),
              ],
            ),
          ),
          preset: FormFactorPreset.tabletPortrait,
        );
        // A key first, as a hardware keyboard sends, then touch.
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
        await tester.pump();
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
        await tester.pump();
        await tester.tap(find.widgetWithText(NfButton, 'Open'));
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(NfButton, 'Remove'));
        await tester.pumpAndSettle();
        expect(find.byType(NfDialogSurface), findsOneWidget);
        // Nothing of the page under the dialog has focus, and Esc is for the
        // dialog.
        expect(focusedStopId(), isNot(anyOf('opener', 'other')));
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();
        expect(find.byType(NfDialogSurface), findsNothing);
      },
    );

    testWidgets(
      'an opener in the window\'s chrome is not given focus back over a route pushed in the pop frame',
      (tester) async {
        late BuildContext page;
        final chrome = FocusNode(debugLabel: 'chrome');
        addTearDown(chrome.dispose);
        await pumpKit(
          tester,
          Builder(
            builder: (c) {
              page = c;
              return NfButton(
                label: 'Page',
                stopId: 'page',
                autofocus: true,
                onPressed: () {},
              );
            },
          ),
          preset: FormFactorPreset.desktop,
          around: (navigator) => Column(
            children: [
              NfButton(
                label: 'Chrome',
                stopId: 'chrome',
                focusNode: chrome,
                onPressed: () => unawaited(() async {
                  final picked = await showNfSheet<String>(
                    page,
                    builder: (ctx) => NfButton(
                      label: 'Pick',
                      stopId: 'pick',
                      onPressed: () => Navigator.of(ctx).pop('picked'),
                    ),
                  );
                  if (picked == 'picked') {
                    await showNfDialog<void>(
                      page,
                      // The second button autofocuses: the dialog's own request
                      // to enter would land on the first, and so would cover for
                      // a focus that was given back to the chrome.
                      builder: (_) => Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          NfButton(
                            label: 'One',
                            stopId: 'one',
                            onPressed: () {},
                          ),
                          NfButton(
                            label: 'Two',
                            stopId: 'two',
                            autofocus: true,
                            onPressed: () {},
                          ),
                        ],
                      ),
                    );
                  }
                }()),
              ),
              Expanded(child: navigator),
            ],
          ),
        );
        chrome.requestFocus();
        await tester.pump();
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pumpAndSettle();
        expect(focusedStopId(), 'pick');
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pumpAndSettle();
        expect(find.byType(NfDialogSurface), findsOneWidget);
        expect(focusedStopId(), 'two');
      },
    );

    testWidgets(
      'a page pushed on the opener\'s own nested navigator covers the opener: the page keeps its focus',
      (tester) async {
        await pumpKit(
          tester,
          Navigator(
            onGenerateRoute: (_) => MaterialPageRoute<void>(
              builder: (c) => Center(
                child: NfButton(
                  label: 'Open',
                  stopId: 'opener',
                  autofocus: true,
                  onPressed: () => unawaited(() async {
                    final picked = await showNfSheet<String>(
                      c,
                      builder: (ctx) => NfButton(
                        label: 'Pick',
                        stopId: 'pick',
                        onPressed: () => Navigator.of(ctx).pop('picked'),
                      ),
                    );
                    if (picked == 'picked' && c.mounted) {
                      await Navigator.of(c).push(
                        MaterialPageRoute<void>(
                          builder: (_) => Center(
                            child: NfButton(
                              label: 'Page2',
                              stopId: 'page2',
                              autofocus: true,
                              onPressed: () {},
                            ),
                          ),
                        ),
                      );
                    }
                  }()),
                ),
              ),
            ),
          ),
          preset: FormFactorPreset.desktop,
        );
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pumpAndSettle();
        expect(focusedStopId(), 'pick');
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pumpAndSettle();
        expect(find.text('Page2'), findsOneWidget);
        expect(focusedStopId(), 'page2');
      },
    );
  });

  testWidgets(
    'a request that waited and then landed is not the route\'s to drop: another\'s made since survives the pop (1C Minor 1)',
    (tester) async {
      final ready = ValueNotifier<bool>(false);
      addTearDown(ready.dispose);
      late BuildContext inner;
      await openWith(
        tester,
        (c) => showNfDialog<void>(
          c,
          builder: (ctx) {
            inner = ctx;
            return ValueListenableBuilder<bool>(
              valueListenable: ready,
              builder: (_, loaded, _) =>
                  loaded ? body(ctx) : const SizedBox(height: 40),
            );
          },
        ),
        preset: FormFactorPreset.desktop,
      );
      expect(focusedStopId(), isNull); // no stop yet: the request waits
      ready.value = true; // the content loads, and the request lands
      await tester.pumpAndSettle();
      expect(focusedStopId(), 'one');
      // Someone else's request now waits for a group that is not there yet.
      expect(FocusEngine.of(inner).requestEntry('late'), isFalse);
      Navigator.of(inner).pop();
      await tester.pumpAndSettle();
      unawaited(
        Navigator.of(tester.element(find.text('Open'))).push(
          PageRouteBuilder<void>(
            opaque: false,
            pageBuilder: (c, a, s) => FocusGroup(
              id: 'late',
              kind: FocusGroupKind.panel,
              child: NfButton(label: 'Late', stopId: 'late', onPressed: () {}),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(focusedStopId(), 'late');
    },
  );

  testWidgets(
    'popover: a content taller than the room is clipped to the popover, so nothing is painted outside it, and its padding is whole inside (1C Ruling 119)',
    (tester) async {
      Widget tall(BuildContext _) =>
          Container(color: const Color(0xFFFF0000), height: 3000);
      await openWith(
        tester,
        (c) =>
            showNfPopover<void>(c, builder: tall, at: const Offset(300, 200)),
        preset: FormFactorPreset.desktop,
      );
      final pop = tester.getRect(find.byType(NfPopoverSurface));
      Future<bool> red(double dx, double dy) async {
        final c = await pixelAt(
          tester,
          find.byType(NfPopoverSurface),
          Offset(dx, dy),
        );
        return c.r > 0.8 && c.g < 0.2;
      }

      final x = pop.center.dx;
      Future<void> nothingOutside(String when) async {
        for (final dy in [-1.0, -2.0, -4.0, -6.0]) {
          expect(
            await red(x, pop.top + dy),
            isFalse,
            reason: '$when, above by $dy',
          );
        }
        for (final dy in [0.0, 1.0, 2.0, 4.0, 6.0]) {
          expect(
            await red(x, pop.bottom + dy),
            isFalse,
            reason: '$when, below by $dy',
          );
        }
      }

      await nothingOutside('at the top');
      // Inside, the content shows in the padding up to the hairline, which it
      // does not cover: the ring of a control there is whole. At the top there
      // is nothing above the content yet.
      expect(await red(x, pop.bottom - 4), isTrue);
      expect(await red(x, pop.bottom - 1), isFalse);
      expect(await red(x, pop.top + 3), isFalse);
      await tester.dragFrom(pop.center, const Offset(0, -100));
      await tester.pumpAndSettle();
      await nothingOutside('scrolled');
      expect(await red(x, pop.top + 3), isTrue);
      expect(await red(x, pop.top), isFalse);
    },
  );

  testWidgets(
    'a stretched TV control grows past the edge of the content even when nothing scrolls, and is whole: the clip reaches the panel\'s padding (1C Ruling 119)',
    (tester) async {
      await openWith(
        tester,
        (c) => showNfTvPanel<void>(
          c,
          title: 'Title',
          builder: (_) => Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              NfButton(label: 'One', stopId: 'one', onPressed: () {}),
              NfButton(label: 'Two', stopId: 'two', onPressed: () {}),
            ],
          ),
        ),
        preset: FormFactorPreset.tv,
      );
      expect(focusedStopId(), 'one');
      final button = find.widgetWithText(NfButton, 'One');
      final box = tester.getRect(button);
      final grown = tester.getRect(
        find
            .descendant(
              of: button,
              matching: find.byKey(const ValueKey('nf.surface')),
            )
            .first,
      );
      // A 312 dp button grows 8 dp a side, as far as any does: a tenth of it, 15.6 dp a
      // side, would be more than the 12 dp that two buttons keep between them.
      expect(box.width, 312);
      expect(box.left - grown.left, closeTo(8, 1e-6));
      const white = 0xFFF5F5F5;
      // In what stands past its box; the very tip of the pill is soft.
      for (final dx in [2.0, 5.0, 7.0]) {
        expectColor(
          await pixelAt(
            tester,
            find.byType(NfTvPanelSurface),
            Offset(grown.left + dx, grown.center.dy),
          ),
          white,
        );
        expectColor(
          await pixelAt(
            tester,
            find.byType(NfTvPanelSurface),
            Offset(grown.right - dx, grown.center.dy),
          ),
          white,
        );
      }
    },
  );

  testWidgets(
    'no overlay has a Material above its content, and a sheet is not a BottomSheet (1C Ruling 121)',
    (tester) async {
      for (final (kind, surface, preset) in _kinds) {
        await openWith(tester, (c) => openKind(c, kind), preset: preset);
        expect(find.byType(BottomSheet), findsNothing, reason: kind.name);
        // The buttons bring a transparent Material for their ink, above their
        // own labels only. None is above the surface or its box.
        for (final inside in [find.byType(surface), boxOf(surface)]) {
          expect(
            find.ancestor(of: inside, matching: find.byType(Material)),
            findsNothing,
            reason: kind.name,
          );
        }
      }
    },
  );

  group('the hairlines of the board (1C Ruling 122)', () {
    Future<Color> at(WidgetTester tester, Type surface, double dx, double dy) =>
        pixelAt(tester, find.byType(surface), Offset(dx, dy));

    testWidgets('dialog: 1 dp round the inside of its edge', (tester) async {
      await openWith(
        tester,
        (c) => showNfDialog<void>(c, title: 'Add repository', builder: body),
        preset: FormFactorPreset.desktop,
      );
      final r = tester.getRect(find.byType(NfDialogSurface));
      Future<Color> p(double dx, double dy) =>
          at(tester, NfDialogSurface, dx, dy);
      expectColor(await p(r.left, r.center.dy), hairlined);
      expectColor(await p(r.left + 1, r.center.dy), plain);
      expectColor(await p(r.right - 1, r.center.dy), hairlined);
      expectColor(await p(r.right - 2, r.center.dy), plain);
      expectColor(await p(r.center.dx, r.top), hairlined);
      expectColor(await p(r.center.dx, r.top + 1), plain);
      expectColor(await p(r.center.dx, r.bottom - 1), hairlined);
      expectColor(await p(r.center.dx, r.bottom - 2), plain);
    });

    testWidgets(
      'sheet: along its top, thinning out round the corners and not down its sides',
      (tester) async {
        await openWith(
          tester,
          (c) => showNfSheet<void>(c, title: 'Title', builder: body),
          preset: FormFactorPreset.tabletPortrait,
        );
        Future<Color> p(double dx, double dy) =>
            at(tester, NfSheetSurface, dx, dy);
        // The sheet is 640 wide in the middle of the window.
        final box = tester.getRect(boxOf(NfSheetSurface));
        expect(box.width, 640);
        expectColor(await p(box.center.dx, box.top), hairlined);
        expectColor(await p(box.center.dx, box.top + 1), plain);
        // At the end of the corner, 28 in, the hairline is whole too.
        expectColor(await p(box.left + 28, box.top), hairlined);
        // Down the side it is gone.
        expectColor(await p(box.left, box.top + 100), plain);
        expectColor(await p(box.right - 1, box.top + 100), plain);
      },
    );

    testWidgets('a panel at the side has none, in either direction', (
      tester,
    ) async {
      for (final (surface, preset, open) in [
        (
          NfSideSheetSurface,
          FormFactorPreset.desktop,
          (BuildContext c) =>
              showNfSideSheet<void>(c, title: 'Details', builder: body),
        ),
        (
          NfTvPanelSurface,
          FormFactorPreset.tv,
          (BuildContext c) =>
              showNfTvPanel<void>(c, title: 'Search in', builder: body),
        ),
      ]) {
        for (final direction in TextDirection.values) {
          await openWith(tester, open, preset: preset, direction: direction);
          final r = tester.getRect(find.byType(surface));
          final reason = '$surface, ${direction.name}';
          for (final spot in [
            Offset(r.left, r.center.dy),
            Offset(r.right - 1, r.center.dy),
            Offset(r.center.dx, r.top),
            Offset(r.center.dx, r.bottom - 1),
            // Its corners are square.
            r.topLeft,
            r.bottomRight - const Offset(1, 1),
          ]) {
            expectColor(
              await at(tester, surface, spot.dx, spot.dy),
              plain,
              reason: '$reason, $spot',
            );
          }
        }
      }
    });

    testWidgets(
      'a hairline stays inside its surface: nothing is drawn past the edge it is shifted toward',
      (tester) async {
        for (final direction in TextDirection.values) {
          await pumpKit(
            tester,
            const Center(
              child: NfSheetSurface(child: Builder(builder: body)),
            ),
            preset: FormFactorPreset.desktop,
            direction: direction,
          );
          Future<Color> p(double dx, double dy) =>
              pixelAt(tester, find.byType(NfSheetSurface), Offset(dx, dy));
          final sheet = tester.getRect(boxOf(NfSheetSurface));
          final page = await p(sheet.center.dx, sheet.bottom + 8);
          // Under the sheet, which its hairline is shifted toward.
          expect(
            await p(sheet.center.dx, sheet.bottom),
            page,
            reason: direction.name,
          );
        }
      },
    );
  });

  testWidgets(
    'a popover\'s title names the route for a screen reader and is never drawn (1C Ruling 125)',
    (tester) async {
      final handle = tester.ensureSemantics();
      await openWith(
        tester,
        (c) => showNfPopover<void>(
          c,
          title: 'Actions',
          builder: body,
          at: const Offset(300, 200),
        ),
        preset: FormFactorPreset.desktop,
      );
      expect(find.text('Actions'), findsNothing);
      expect(
        tester.getSemantics(find.byType(NfPopoverSurface)),
        isSemantics(scopesRoute: true, namesRoute: true, label: 'Actions'),
      );
      expect(
        tester.widget<NfPopoverSurface>(find.byType(NfPopoverSurface)).title,
        'Actions',
      );
      handle.dispose();
    },
  );

  testWidgets(
    'the drag of a sheet and a side sheet is for a finger: it leaves no scroll action to a screen reader, and one that is sent closes nothing (1C Minor 3)',
    (tester) async {
      final handle = tester.ensureSemantics();
      for (final (kind, preset, _) in _draggables.take(2)) {
        final type = kind == OverlayKind.sideSheet400
            ? NfSideSheetSurface
            : NfSheetSurface;
        await openWith(tester, (c) => openKind(c, kind), preset: preset);
        final root = tester.getSemantics(find.byType(type));
        final scrolls = <String>[];
        void visit(SemanticsNode node) {
          final data = node.getSemanticsData();
          for (final action in const [
            SemanticsAction.scrollLeft,
            SemanticsAction.scrollRight,
            SemanticsAction.scrollUp,
            SemanticsAction.scrollDown,
          ]) {
            if (data.hasAction(action)) {
              scrolls.add('${data.label}: ${action.name}');
            }
          }
          node.visitChildren((child) {
            visit(child);
            return true;
          });
        }

        visit(root);
        expect(scrolls, isEmpty, reason: kind.name);
        // What a screen reader sends for a swipe with two fingers.
        for (final action in [
          SemanticsAction.scrollRight,
          SemanticsAction.scrollLeft,
          SemanticsAction.scrollDown,
        ]) {
          root.owner!.performAction(root.id, action);
        }
        await tester.pumpAndSettle();
        expect(find.byType(type), findsOneWidget, reason: kind.name);
      }
      handle.dispose();
    },
  );

  group('where a popover opens (1C Minor 6)', () {
    Future<void> openAt(
      WidgetTester tester, {
      Offset? at,
      TextDirection direction = TextDirection.ltr,
      Alignment where = Alignment.topLeft,
      EdgeInsets room = const EdgeInsets.only(left: 100, top: 100),
      Widget Function(Widget navigator)? around,
    }) async {
      await pumpKit(
        tester,
        Align(
          alignment: where,
          child: Padding(
            padding: room,
            child: Builder(
              builder: (c) => NfButton(
                label: 'Open',
                stopId: 'opener',
                autofocus: true,
                onPressed: () =>
                    unawaited(showNfPopover<void>(c, builder: body, at: at)),
              ),
            ),
          ),
        ),
        preset: FormFactorPreset.desktop,
        direction: direction,
        around: around,
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
    }

    testWidgets(
      'it is at the window\'s point and under the control, in the window\'s coordinates, though the navigator sits below a title bar',
      (tester) async {
        for (final given in [true, false]) {
          await openAt(
            tester,
            at: given ? const Offset(300, 200) : null,
            around: (navigator) => Column(
              children: [
                const SizedBox(height: 48),
                Expanded(child: navigator),
              ],
            ),
          );
          final opener = tester.getRect(find.widgetWithText(NfButton, 'Open'));
          expect(
            tester.getTopLeft(find.byType(NfPopoverSurface)),
            given ? const Offset(300, 200) : opener.bottomLeft,
            reason: 'given: $given',
          );
        }
      },
    );

    testWidgets(
      'with no point it goes above its control, not over it, where there is no room under it, and ends where the control does',
      (tester) async {
        for (final direction in TextDirection.values) {
          final ltr = direction == TextDirection.ltr;
          await openAt(
            tester,
            direction: direction,
            where: ltr ? Alignment.bottomRight : Alignment.bottomLeft,
            room: const EdgeInsets.all(40),
          );
          final opener = tester.getRect(find.widgetWithText(NfButton, 'Open'));
          final popover = tester.getRect(find.byType(NfPopoverSurface));
          expect(popover.bottom, opener.top, reason: direction.name);
          expect(
            ltr ? popover.right : popover.left,
            ltr ? opener.right : opener.left,
            reason: direction.name,
          );
        }
      },
    );
  });

  testWidgets(
    'a request that waits while focus goes elsewhere is still the route\'s to drop: it does not land in the next overlay (1C Minor 1)',
    (tester) async {
      late BuildContext inner;
      final away = FocusNode(debugLabel: 'away');
      addTearDown(away.dispose);
      await pumpKit(
        tester,
        Builder(
          builder: (c) => NfButton(
            label: 'Open',
            stopId: 'opener',
            autofocus: true,
            onPressed: () => unawaited(
              showNfDialog<void>(
                c,
                builder: (ctx) {
                  inner = ctx;
                  return const SizedBox(height: 40); // no stop: it waits
                },
              ),
            ),
          ),
        ),
        preset: FormFactorPreset.desktop,
        around: (navigator) => Column(
          children: [
            NfButton(
              label: 'Away',
              stopId: 'away',
              focusNode: away,
              onPressed: () {},
            ),
            Expanded(child: navigator),
          ],
        ),
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(focusedStopId(), isNull);
      // Focus leaves the overlay while its request still waits. A request that
      // is waiting has not landed in the route, whatever else moved focus.
      away.requestFocus();
      await tester.pump();
      expect(focusedStopId(), 'away');
      Navigator.of(inner).pop();
      await tester.pumpAndSettle();
      unawaited(
        Navigator.of(tester.element(find.text('Open'))).push(
          PageRouteBuilder<void>(
            opaque: false,
            pageBuilder: (c, a, s) => FocusGroup(
              id: 'overlay',
              kind: FocusGroupKind.panel,
              child: NfButton(label: 'Late', stopId: 'late', onPressed: () {}),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(focusedStopId(), isNot('late'));
    },
  );

  testWidgets(
    'a popover with no point grows from the start corner under its control: the left one in left-to-right and the right one in right-to-left',
    (tester) async {
      for (final direction in TextDirection.values) {
        await pumpKit(
          tester,
          Center(
            child: Builder(
              builder: (c) => NfButton(
                label: 'Open',
                stopId: 'opener',
                autofocus: true,
                onPressed: () =>
                    unawaited(showNfPopover<void>(c, builder: body)),
              ),
            ),
          ),
          preset: FormFactorPreset.desktop,
          direction: direction,
        );
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pump(); // the entrance has just begun
        final opener = tester.getRect(find.widgetWithText(NfButton, 'Open'));
        final corner = direction == TextDirection.ltr
            ? opener.bottomLeft
            : opener.bottomRight;
        expect(
          grown(tester, NfPopoverSurface).about,
          Alignment(2 * corner.dx / 1440 - 1, 2 * corner.dy / 900 - 1),
          reason: direction.name,
        );
      }
    },
  );

  testWidgets(
    'a route given both a point and the box of a control opens the popover at the point',
    (tester) async {
      await openWith(
        tester,
        (c) => Navigator.of(c, rootNavigator: true).push(
          NfOverlayRoute<void>(
            kind: OverlayKind.popover,
            builder: body,
            anchor: const Offset(300, 200),
            anchorRect: const Rect.fromLTWH(10, 10, 50, 20),
          ),
        ),
        preset: FormFactorPreset.desktop,
      );
      expect(
        tester.getTopLeft(find.byType(NfPopoverSurface)),
        const Offset(300, 200),
      );
    },
  );

  testWidgets(
    'a dialog given padding of its own keeps what it paints inside it in right-to-left too, where the start and the end swap sides (1C Ruling 119)',
    (tester) async {
      Widget stretched(BuildContext _) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          NfButton(label: 'One', stopId: 'one', onPressed: () {}),
          for (var i = 0; i < 30; i++)
            NfButton(label: 'Row $i', stopId: 'row$i', onPressed: () {}),
        ],
      );
      await openWith(
        tester,
        (c) => Navigator.of(c, rootNavigator: true).push(
          NfOverlayRoute<void>(
            kind: OverlayKind.dialog560,
            builder: stretched,
            // The start is the right here: 40 there and 3 on the left.
            padding: const EdgeInsetsDirectional.only(
              start: 40,
              end: 3,
              top: 28,
              bottom: 24,
            ),
          ),
        ),
        preset: FormFactorPreset.desktop,
        direction: TextDirection.rtl,
      );
      expect(focusedStopId(), 'one');
      final dialog = tester.getRect(find.byType(NfDialogSurface));
      final face = tester.getRect(
        find
            .descendant(
              of: find.widgetWithText(NfButton, 'One'),
              matching: find.byKey(const ValueKey('nf.surface')),
            )
            .first,
      );
      expect(face.left - dialog.left, 3);
      Future<Color> at(double dx) => pixelAt(
        tester,
        find.byType(NfDialogSurface),
        Offset(dx, face.center.dy),
      );
      // The ring reaches 5 dp left of the face: 2 dp past the dialog, which
      // is cut at the dialog's edge, and 1 dp of it is inside.
      expectColor(await at(dialog.left), 0xFFF5F5F5);
      expect((await at(dialog.left - 1)).r, lessThan(0.5));
    },
  );

  testWidgets(
    'TV panel: with no title and no subtitle there is no gap over the content, only the padding',
    (tester) async {
      await openWith(
        tester,
        (c) => showNfTvPanel<void>(c, builder: body),
        preset: FormFactorPreset.tv,
      );
      expect(
        tester.getTopLeft(find.widgetWithText(NfButton, 'One')).dy -
            tester.getTopLeft(find.byType(NfTvPanelSurface)).dy,
        28,
      );
    },
  );

  testWidgets(
    'dialog: the hairline is over the content that reaches the edge, not under it (1C Ruling 122)',
    (tester) async {
      // A content that paints past its box at the sides, as far as the clip
      // lets it: the padding there, up to the dialog's edge (1C Ruling 132).
      await openWith(
        tester,
        (c) => showNfDialog<void>(
          c,
          builder: (_) => SizedBox(
            height: 100,
            child: OverflowBox(
              maxWidth: 2000,
              child: Container(color: const Color(0xFFFF0000), width: 2000),
            ),
          ),
        ),
        preset: FormFactorPreset.desktop,
      );
      final dialog = tester.getRect(find.byType(NfDialogSurface));
      final y = dialog.top + 28 + 50;
      Future<Color> at(double dx) =>
          pixelAt(tester, find.byType(NfDialogSurface), Offset(dx, y));
      // The content shows in the padding at the side, up to the edge.
      expectColor(await at(dialog.left + 2), 0xFFFF0000);
      // And the hairline is drawn over it: a red that is a little lighter.
      final line = await at(dialog.left);
      expect(line.toARGB32(), isNot(0xFFFF0000));
      expect(line.g, greaterThan(0.05));
      expect(line.r, greaterThan(0.95));
    },
  );

  testWidgets(
    'a surface popped in the middle of a drag goes on leaving: the end of the drag that the pop cuts off does not bring it back',
    (tester) async {
      for (final (kind, preset, direction) in _draggables) {
        late BuildContext inner;
        await openWith(
          tester,
          (c) => openKind(
            c,
            kind,
            builder: (ctx) {
              inner = ctx;
              return body(ctx);
            },
          ),
          preset: preset,
          direction: direction,
        );
        final side = kind == OverlayKind.sideSheet400;
        final type = side ? NfSideSheetSurface : NfSheetSurface;
        final length = side
            ? tester.getSize(find.byType(type)).width
            : tester.getSize(find.byType(type)).height;
        final gesture = await tester.startGesture(grip(tester, kind));
        await gesture.moveBy(out(kind, direction, 0.2 * length));
        await tester.pump();
        Navigator.of(inner).pop();
        await tester.pump();
        await gesture.up();
        await tester.pumpAndSettle();
        expect(find.byType(type), findsNothing, reason: kind.name);
      }
    },
  );
  testWidgets(
    'Reduce Motion: a surface popped in the middle of a drag fades out where the finger had it, and is not snapped back',
    (tester) async {
      for (final (kind, preset, direction) in _draggables) {
        late BuildContext inner;
        await openWith(
          tester,
          (c) => openKind(
            c,
            kind,
            builder: (ctx) {
              inner = ctx;
              return body(ctx);
            },
          ),
          preset: preset,
          direction: direction,
          reduceMotion: true,
        );
        final side = kind == OverlayKind.sideSheet400;
        final type = side ? NfSideSheetSurface : NfSheetSurface;
        final surface = boxOf(type);
        final length = side
            ? tester.getSize(surface).width
            : tester.getSize(surface).height;
        final gesture = await tester.startGesture(grip(tester, kind));
        await gesture.moveBy(out(kind, direction, 0.6 * length));
        await tester.pump();
        final away = tester.getTopLeft(surface);
        Navigator.of(inner).pop();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 60));
        expect(tester.getTopLeft(surface), away, reason: kind.name);
        await gesture.up();
        await tester.pumpAndSettle();
        expect(find.byType(type), findsNothing, reason: kind.name);
      }
    },
  );
  testWidgets(
    'a sheet given a controller and no way to close lets itself back whatever the drag',
    (tester) async {
      final controller = AnimationController(
        vsync: tester,
        duration: const NfMotion().standard,
        value: 1,
      );
      addTearDown(controller.dispose);
      await pumpKit(
        tester,
        Align(
          alignment: Alignment.bottomCenter,
          child: NfSheetSurface.routed(
            animationController: controller,
            onClosing: null,
            child: const Builder(builder: body),
          ),
        ),
      );
      await tester.dragFrom(
        tester.getCenter(find.byKey(const ValueKey('nf.grabber'))),
        const Offset(0, 300),
      );
      await tester.pumpAndSettle();
      expect(controller.value, 1.0);
    },
  );

  testWidgets(
    'the spring back of a drag keeps its time when the platform asks for no animations and the app has not turned them off (AnimationBehavior.preserve)',
    (tester) async {
      await pumpKit(
        tester,
        Builder(
          builder: (c) => NfButton(
            label: 'Open',
            stopId: 'opener',
            autofocus: true,
            onPressed: () =>
                unawaited(showNfSheet<void>(c, title: 'Title', builder: body)),
          ),
        ),
        // An app that keeps its own animations whatever the platform says.
        around: (navigator) => Builder(
          builder: (c) => MediaQuery(
            data: MediaQuery.of(c).copyWith(disableAnimations: false),
            child: navigator,
          ),
        ),
      );
      final now = tester.platformDispatcher.accessibilityFeatures;
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          FakeAccessibilityFeatures(
            supportsAnnounce: now.supportsAnnounce,
            disableAnimations: true,
          );
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      final sheet = find.byType(NfSheetSurface);
      final rest = tester.getTopLeft(sheet).dy;
      final height = tester.getSize(sheet).height;
      final gesture = await tester.startGesture(
        tester.getCenter(find.byKey(const ValueKey('nf.grabber'))),
      );
      await gesture.moveBy(Offset(0, 0.3 * height));
      await tester.pump();
      await gesture.up();
      await tester.pump(); // the frame the controller starts on
      await tester.pump(const Duration(milliseconds: 4));
      // Under the platform's 5 % it would be home by now.
      expect(tester.getTopLeft(sheet).dy - rest, greaterThan(0.2 * height));
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(sheet).dy, rest);
    },
  );

  kitGolden(
    'nf_overlays',
    () => const _SurfacesSpecimen(),
  ); // the six surfaces drawn statically with a title and two buttons
}

/// A content with state of its own, for a test to find again.
class _Probe extends StatefulWidget {
  const _Probe();

  @override
  State<_Probe> createState() => _ProbeState();
}

class _ProbeState extends State<_Probe> {
  @override
  Widget build(BuildContext context) => body(context);
}

/// The six surfaces drawn as they stand in an open overlay, each in a cell of
/// its own with room for its shadow: a sheet at the bottom, a dialog in the
/// middle, a side sheet and a TV panel at the end edge, a popover at its
/// anchor and the full screen. Each holds a title and two buttons.
///
/// It draws surfaces and not routes, so it is static: no transition runs and no
/// scrim is drawn. The whole is scaled down to fit the window, as the dialog and
/// the panels are wider than a phone.
class _SurfacesSpecimen extends StatelessWidget {
  const _SurfacesSpecimen();

  static const double _cellWidth = 320;
  static const double _cellHeight = 300;
  static const double _room = 40;

  Widget _cell(BuildContext context, Widget surface) => Padding(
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
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: SizedBox(
        width: 3 * (_cellWidth + _room),
        child: Wrap(
          children: [
            _cell(
              context,
              Align(
                alignment: Alignment.bottomCenter,
                child: NfSheetSurface(
                  title: 'Select provider',
                  child: body(context),
                ),
              ),
            ),
            _cell(
              context,
              Center(
                child: NfDialogSurface(
                  title: 'Add repository',
                  child: body(context),
                ),
              ),
            ),
            _cell(
              context,
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: NfSideSheetSurface(
                  title: 'Add repository',
                  child: body(context),
                ),
              ),
            ),
            _cell(
              context,
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: NfTvPanelSurface(
                  title: 'Search in',
                  subtitle: 'Pick a provider',
                  child: body(context),
                ),
              ),
            ),
            _cell(
              context,
              Align(
                alignment: AlignmentDirectional.topStart,
                child: NfPopoverSurface(child: body(context)),
              ),
            ),
            _cell(context, NfFullScreenSurface(child: body(context))),
          ],
        ),
      ),
    );
  }
}
