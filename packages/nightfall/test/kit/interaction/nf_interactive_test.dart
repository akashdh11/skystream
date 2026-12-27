import 'dart:ui' as ui;

import 'package:flutter/gestures.dart'
    show GestureBinding, PointerDeviceKind, kSecondaryMouseButton;
import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart'
    show RenderParagraph, RenderRepaintBoundary, RenderSemanticsAnnotations;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart';
import 'package:sky_test/sky_test.dart';

import '../../support/kit_harness.dart';
import '../../support/probes.dart';

/// The frame of the tests that read pixels: a black box of 200 × 100 with the
/// control in its middle, so a control of 120 × 40 spans x 40 to 160 and y 30
/// to 70, and at ×1.1 x 34 to 166.
final GlobalKey _frame = GlobalKey();

Widget _framed(Widget control) => Center(
  child: RepaintBoundary(
    key: _frame,
    child: ColoredBox(
      color: const Color(0xFF000000),
      child: SizedBox(width: 200, height: 100, child: Center(child: control)),
    ),
  ),
);

/// The colour of the frame's pixel at [x], [y], as it is drawn now.
Future<Color> _pixel(WidgetTester tester, double x, double y) async {
  final boundary =
      _frame.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  late Color colour;
  await tester.runAsync(() async {
    final image = await boundary.toImage();
    final data = (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
    final at = (y.round() * image.width + x.round()) * 4;
    colour = Color.fromARGB(
      data.getUint8(at + 3),
      data.getUint8(at),
      data.getUint8(at + 1),
      data.getUint8(at + 2),
    );
    image.dispose();
  });
  return colour;
}

/// Presses the frame's control 30 dp left of its middle for 200 ms, and reads
/// a pixel by the press and one far from it, near its top end.
Future<(Color, Color)> _pressAndRead(WidgetTester tester) async {
  final origin = tester.getTopLeft(find.byKey(_frame));
  final finger = await tester.startGesture(origin + const Offset(70, 50));
  for (var i = 0; i < 4; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
  final near = await _pixel(tester, 70, 50),
      far = await _pixel(tester, 155, 35);
  await finger.up();
  await tester.pumpAndSettle();
  return (near, far);
}

/// A control in a square box, whose builder draws [fill] over its whole box.
Widget _filled(
  Color Function(BuildContext context, NfInteractionState state) fill, {
  bool autofocus = false,
  Color? layerColor,
  String? semanticLabel,
}) => NfInteractive(
  kind: NfInteractionKind.control,
  autofocus: autofocus,
  onTap: () {},
  shape: const RoundedRectangleBorder(),
  layerColor: layerColor,
  semanticLabel: semanticLabel,
  builder: (c, s) => DecoratedBox(
    key: const ValueKey('nf.surface'),
    decoration: BoxDecoration(color: fill(c, s)),
    child: const SizedBox(width: 120, height: 40),
  ),
);

late NfInteractionState lastState;
Widget probe({
  VoidCallback? onTap,
  void Function(Offset?)? onOptions,
  bool enabled = true,
  String? stopId,
  NfInteractionKind kind = NfInteractionKind.control,
  bool danger = false,
  bool transport = false,
  String? tooltip,
}) => Center(
  child: NfInteractive(
    kind: kind,
    autofocus: true,
    onTap: onTap,
    onOptions: onOptions,
    enabled: enabled,
    stopId: stopId,
    danger: danger,
    transport: transport,
    tooltip: tooltip,
    semanticLabel: 'Probe',
    builder: (c, s) {
      lastState = s;
      return const SizedBox(key: ValueKey('probe'), width: 120, height: 40);
    },
  ),
);
void main() {
  testWidgets('a pointer press never shows the ring; a steering key does', (
    tester,
  ) async {
    await pumpKit(
      tester,
      probe(onTap: () {}),
      preset: FormFactorPreset.desktop,
    );
    await tester.tap(find.byType(NfInteractive));
    await tester.pump();
    expect(ringVisible(tester, find.byType(NfInteractive)), isFalse);
    await press(tester, 'R');
    expect(
      [
        lastState.keyboardFocus,
        ringVisible(tester, find.byType(NfInteractive)),
      ],
      [true, true],
    );
  });
  testWidgets('without options, Enter and Select activate once each', (
    tester,
  ) async {
    var taps = 0;
    await pumpKit(
      tester,
      probe(onTap: () => taps++),
      preset: FormFactorPreset.desktop,
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    expect(taps, 2);
  });
  testWidgets(
    'OK down then up taps once; OK held to the first repeat opens options only',
    (tester) async {
      var taps = 0, options = 0;
      await pumpKit(
        tester,
        probe(onTap: () => taps++, onOptions: (_) => options++),
        preset: FormFactorPreset.tv,
      );
      await tester.sendKeyDownEvent(LogicalKeyboardKey.select);
      await tester.pump(const Duration(milliseconds: 100));
      expect(
        [
          lastState.okHeld,
          lastState.tvFill(const NfColors()),
          visualScale(tester, find.byType(NfInteractive)),
          taps,
        ],
        [true, const Color(0xFFDDDDDD), 1.0, 0],
      ); // nothing activates on key-down
      await tester.sendKeyUpEvent(LogicalKeyboardKey.select);
      expect([taps, options], [1, 0]);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.select);
      await tester.sendKeyRepeatEvent(LogicalKeyboardKey.select);
      await tester.sendKeyRepeatEvent(LogicalKeyboardKey.select);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.select);
      expect([taps, options], [1, 1]);
    },
  );
  testWidgets(
    'right click opens options at the pointer; Shift+F10 and the Menu key with no position (IX-20)',
    (tester) async {
      final at = <Offset?>[];
      await pumpKit(
        tester,
        probe(onOptions: at.add),
        preset: FormFactorPreset.desktop,
      );
      await tester.tap(
        find.byType(NfInteractive),
        buttons: kSecondaryMouseButton,
        kind: PointerDeviceKind.mouse,
      );
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.f10);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.contextMenu);
      expect(at, [tester.getCenter(find.byType(NfInteractive)), null, null]);
    },
  );
  // 1C Ruling 161: a key or a screen reader's long-press asks with no point,
  // and the menu then opens under the control that has focus, so the control
  // takes input focus first, settled before the call. TalkBack moves no input
  // focus of its own. A pointer asks with its point and moves nothing.
  testWidgets(
    'a screen reader\'s long-press gives the control input focus, settled, before it asks for options; a pointer\'s does not (1C Ruling 161)',
    (tester) async {
      final handle = tester.ensureSemantics();
      final asked = <(Offset?, String?)>[];
      Widget control(String id, {bool autofocus = false}) => NfInteractive(
        kind: NfInteractionKind.control,
        stopId: id,
        autofocus: autofocus,
        semanticLabel: id,
        onTap: () {},
        onOptions: (at) => asked.add((at, focusedStopId())),
        builder: (_, _) => const SizedBox(width: 120, height: 40),
      );
      await pumpKit(
        tester,
        Center(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 24,
            children: [control('a', autofocus: true), control('b')],
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(focusedStopId(), 'a');
      // As TalkBack sends it: the long-press alone, with no focus action.
      tester.semantics.longPress(find.semantics.byLabel('b'));
      expect(asked, [(null, 'b')]);
      await tester.pumpAndSettle();
      expect(focusedStopId(), 'b');
      // A finger held on a asks with its point, and leaves focus on b.
      final a = find.byWidgetPredicate(
        (w) => w is NfInteractive && w.stopId == 'a',
      );
      await tester.longPress(a);
      await tester.pumpAndSettle();
      expect(asked.last, (tester.getCenter(a), 'b'));
      handle.dispose();
    },
  );
  testWidgets(
    'long press waits for the system timeout and plays the long-press haptic (IX-19)',
    (tester) async {
      final calls = <MethodCall>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (c) async {
          calls.add(c);
          return null;
        },
      );
      var options = 0;
      await pumpKit(tester, probe(onOptions: (_) => options++));
      await tester.longPress(find.byType(NfInteractive));
      expect(
        [
          options,
          calls.where((c) => c.method == 'HapticFeedback.vibrate').length,
        ],
        [1, 1],
      );
    },
  );
  testWidgets(
    'TV: white fill and ×1.1 from the first frame, no ring; the focus rect stays unscaled (IX-09)',
    (tester) async {
      await pumpKit(tester, probe(onTap: () {}), preset: FormFactorPreset.tv);
      await tester.pumpAndSettle();
      expect(
        [
          lastState.tvFocus,
          ringVisible(tester, find.byType(NfInteractive)),
          visualScale(tester, find.byType(NfInteractive)),
        ],
        [true, false, 1.1],
      );
      expect(
        FocusManager.instance.primaryFocus!.rect.size,
        const Size(120, 40),
      );
      expect(
        lastState.tvContent(const NfColors(), danger: true),
        const Color(0xFFB3261E),
      ); // IX-12
    },
  );
  testWidgets(
    'TV: rows and fields fill white at ×1.0; transport ×1.05; artwork takes the ring, never a scale (IX-10, IX-11)',
    (tester) async {
      await pumpKit(
        tester,
        probe(onTap: () {}, kind: NfInteractionKind.row),
        preset: FormFactorPreset.tv,
      );
      await tester.pumpAndSettle();
      expect(visualScale(tester, find.byType(NfInteractive)), 1.0);
      await pumpKit(
        tester,
        probe(onTap: () {}, transport: true),
        preset: FormFactorPreset.tv,
      );
      await tester.pumpAndSettle();
      expect(visualScale(tester, find.byType(NfInteractive)), 1.05);
      await pumpKit(
        tester,
        probe(onTap: () {}, kind: NfInteractionKind.artwork),
        preset: FormFactorPreset.tv,
      );
      await tester.pumpAndSettle();
      expect(
        [
          lastState.artworkRing,
          visualScale(tester, find.byType(NfInteractive)),
        ],
        [true, 1.0],
      );
    },
  );
  testWidgets(
    'hover is pointer-only; hoverScale never applies on focus (IX-23); an air mouse shows the TV look (IX-14)',
    (tester) async {
      await pumpKit(
        tester,
        Center(
          child: NfInteractive(
            kind: NfInteractionKind.artwork,
            hoverScale: 1.05,
            onTap: () {},
            builder: (c, s) {
              lastState = s;
              return const SizedBox(width: 100, height: 150);
            },
          ),
        ),
        preset: FormFactorPreset.desktop,
      );
      await press(tester, 'R');
      expect(visualScale(tester, find.byType(NfInteractive)), 1.0);
      await hover(tester, find.byType(NfInteractive));
      await tester.pumpAndSettle();
      expect(
        [lastState.hovered, visualScale(tester, find.byType(NfInteractive))],
        [true, 1.05],
      );
      await pumpKit(
        tester,
        Center(
          child: NfInteractive(
            kind: NfInteractionKind.control,
            onTap: () {},
            builder: (c, s) {
              lastState = s;
              return const SizedBox(width: 120, height: 40);
            },
          ),
        ),
        preset: FormFactorPreset.tv,
      );
      expect(lastState.tvFocus, isFalse); // nothing has focus
      await hover(tester, find.byType(NfInteractive));
      expect(
        lastState.tvFocus,
        isTrue,
      ); // the air mouse alone gives the TV look (IX-14)
    },
  );
  testWidgets(
    'tooltips: after 500 ms of hover, at once on keyboard focus, Esc hides them, none on TV (IX-22)',
    (tester) async {
      await pumpKit(
        tester,
        probe(onTap: () {}, tooltip: 'Close'),
        preset: FormFactorPreset.desktop,
      );
      await press(tester, 'R');
      await tester.pump();
      expect(find.text('Close'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.text('Close'), findsNothing);
      await pumpKit(
        tester,
        probe(onTap: () {}, tooltip: 'Close'),
        preset: FormFactorPreset.tv,
      );
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Close'), findsNothing);
    },
  );
  testWidgets('disabled: no tap, skipped by the D-pad, announced as disabled', (
    tester,
  ) async {
    var taps = 0;
    final handle = tester.ensureSemantics();
    await pumpKit(
      tester,
      Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          NfInteractive(
            kind: NfInteractionKind.control,
            stopId: 'a',
            autofocus: true,
            onTap: () {},
            builder: (c, s) => const SizedBox(width: 40, height: 40),
          ),
          NfInteractive(
            kind: NfInteractionKind.control,
            stopId: 'b',
            enabled: false,
            onTap: () => taps++,
            semanticLabel: 'Off',
            builder: (c, s) => const SizedBox(width: 40, height: 40),
          ),
          NfInteractive(
            kind: NfInteractionKind.control,
            stopId: 'c',
            onTap: () {},
            builder: (c, s) => const SizedBox(width: 40, height: 40),
          ),
        ],
      ),
      preset: FormFactorPreset.tv,
    );
    await press(tester, 'R');
    expect(focusedStopId(), 'c');
    await tester.tap(find.bySemanticsLabel('Off'));
    expect(taps, 0);
    expect(
      tester.getSemantics(find.bySemanticsLabel('Off')),
      isSemantics(
        isButton: true,
        hasEnabledState: true,
        isEnabled: false,
        label: 'Off',
      ),
    );
    handle.dispose();
  });
  testWidgets(
    'off: it takes the focus and shows it, and a pointer over it changes '
    'nothing: no layer and no TV look',
    (tester) async {
      for (final preset in [FormFactorPreset.desktop, FormFactorPreset.tv]) {
        for (final off in [true, false]) {
          late NfInteractionState state;
          await pumpKit(
            tester,
            Center(
              child: NfInteractive(
                kind: NfInteractionKind.row,
                off: off,
                onTap: off ? null : () {},
                stopId: 'row',
                autofocus: true,
                builder: (c, s) {
                  state = s;
                  return const SizedBox(width: 120, height: 40);
                },
              ),
            ),
            preset: preset,
          );
          await tester.pump();
          expect(focusedStopId(), 'row');
          await hover(tester, find.byType(NfInteractive));
          expect(state.hovered, !off, reason: '$preset, off: $off');
          expect(state.focused, isTrue);
          final layer = tester
              .widget<InkWell>(find.byType(InkWell))
              .overlayColor!
              .resolve({WidgetState.hovered})!;
          expect(
            layer.a == 0,
            off || preset == FormFactorPreset.tv,
            reason: '$preset, off: $off',
          );
        }
      }
    },
  );

  testWidgets('a stopId registers exactly one FocusStop', (tester) async {
    await pumpKit(tester, probe(onTap: () {}, stopId: 'nf.probe'));
    expect(
      find.byWidgetPredicate((w) => w is FocusStop && w.id == 'nf.probe'),
      findsOneWidget,
    );
  });
  testWidgets(
    'a screen reader long press asks for options with no position (1D-4 review)',
    (tester) async {
      final at = <Offset?>[];
      await pumpKit(tester, probe(onOptions: at.add));
      tester.semantics.longPress(find.semantics.byLabel('Probe'));
      expect(at, [null]);
    },
  );
  testWidgets('Reduce Motion: no ripple and an instant ×1.1 on TV', (
    tester,
  ) async {
    await pumpKit(
      tester,
      probe(onTap: () {}),
      preset: FormFactorPreset.tv,
      reduceMotion: true,
    );
    expect(
      tester
          .widget<AnimatedScale>(
            find.descendant(
              of: find.byType(NfInteractive),
              matching: find.byType(AnimatedScale),
            ),
          )
          .duration,
      Duration.zero,
    );
    await pumpKit(tester, probe(onTap: () {}), reduceMotion: true);
    expect(
      tester.widget<InkWell>(find.byType(InkWell)).splashFactory,
      NoSplash.splashFactory,
    );
  });
  kitGolden('nf_interactive', () => const _StateSpecimen()); // control and row: rest, hover, pressed, keyboard focus, TV focus, OK held, disabled

  // Beyond the brief: what its tests leave open, and the choices it does not
  // pin.

  group('NfInteractionState', () {
    test('keyboard focus, the TV look and the artwork ring', () {
      expect(
        [
          const NfInteractionState(focused: true, focusVisible: true),
          const NfInteractionState(focused: true),
          const NfInteractionState(focusVisible: true),
          const NfInteractionState(
            focused: true,
            focusVisible: true,
            television: true,
          ),
        ].map((s) => s.keyboardFocus),
        [true, false, false, false],
      );
      expect(
        [
          const NfInteractionState(
            focused: true,
            focusVisible: true,
            television: true,
          ),
          // Focus hidden by an air mouse's press.
          const NfInteractionState(focused: true, television: true),
          const NfInteractionState(focusVisible: true, television: true),
          const NfInteractionState(hovered: true, television: true),
          const NfInteractionState(
            hovered: true,
            focused: true,
            focusVisible: true,
          ),
        ].map((s) => s.tvFocus),
        [true, false, false, true, false],
      );
      expect(
        [
          const NfInteractionState(focused: true, focusVisible: true),
          const NfInteractionState(hovered: true, television: true),
          const NfInteractionState(focused: true),
          const NfInteractionState(hovered: true),
        ].map((s) => s.artworkRing),
        [true, true, false, false],
      );
    });

    test('the TV white: pressed over hovered over focused; its content', () {
      const c = NfColors();
      expect(
        [
          const NfInteractionState(
            focused: true,
            focusVisible: true,
            television: true,
          ),
          const NfInteractionState(hovered: true, television: true),
          const NfInteractionState(okHeld: true, television: true),
          const NfInteractionState(
            hovered: true,
            pressed: true,
            television: true,
          ),
        ].map((s) => s.tvFill(c)),
        const [
          Color(0xFFF5F5F5),
          Color(0xFFE1E1E1),
          Color(0xFFDDDDDD),
          Color(0xFFDDDDDD),
        ],
      );
      expect(
        [
          const NfInteractionState().tvContent(c),
          const NfInteractionState().tvContent(c, danger: true),
        ],
        const [Color(0xFF000000), Color(0xFFB3261E)],
      );
    });

    test('states are equal by all eight flags', () {
      // Every flag on, and then each one off in turn.
      NfInteractionState state({String? off}) => NfInteractionState(
        hovered: off != 'hovered',
        focused: off != 'focused',
        focusVisible: off != 'focusVisible',
        pressed: off != 'pressed',
        okHeld: off != 'okHeld',
        disabled: off != 'disabled',
        selected: off != 'selected',
        television: off != 'television',
      );
      expect(state(), state());
      expect(state().hashCode, state().hashCode);
      for (final flag in const [
        'hovered',
        'focused',
        'focusVisible',
        'pressed',
        'okHeld',
        'disabled',
        'selected',
        'television',
      ]) {
        expect(state(off: flag), isNot(state()), reason: flag);
        expect(
          state(off: flag),
          state(off: flag),
          reason: flag,
        );
      }
    });
  });

  group('NfInteractive', () {
    testWidgets(
      'a row builds no scale, a control and artwork do, and a row asserts a hover scale (1C-8 review)',
      (tester) async {
        Finder scale() => find.descendant(
          of: find.byType(NfInteractive),
          matching: find.byType(AnimatedScale),
        );
        for (final (kind, scales) in [
          (NfInteractionKind.control, true),
          (NfInteractionKind.artwork, true),
          (NfInteractionKind.row, false),
        ]) {
          await pumpKit(tester, probe(onTap: () {}, kind: kind));
          expect(
            scale(),
            scales ? findsOneWidget : findsNothing,
            reason: kind.name,
          );
        }
        // On a TV too, where a row fills white at ×1.0: the probes read its
        // scale as 1.0.
        await pumpKit(
          tester,
          probe(onTap: () {}, kind: NfInteractionKind.row),
          preset: FormFactorPreset.tv,
        );
        expect(scale(), findsNothing);
        expect(visualScale(tester, find.byKey(const ValueKey('probe'))), 1.0);
        expect(
          () => NfInteractive(
            kind: NfInteractionKind.row,
            hoverScale: 1.05,
            builder: (_, _) => const SizedBox(),
          ),
          throwsAssertionError,
        );
      },
    );

    // 1C Ruling 58: the ink is above the content.

    testWidgets(
      'over an opaque surface the hover layer and a ripple show, and the surface still reads its rest fill (IX-06 to IX-08)',
      (tester) async {
        Widget surface() => _framed(_filled((c, s) => const Color(0xFF232323)));
        await pumpKit(tester, surface(), preset: FormFactorPreset.desktop);
        await hover(tester, find.byType(NfInteractive));
        await tester.pump(const Duration(milliseconds: 100));
        expectColor(await _pixel(tester, 100, 50), 0xFF333333);
        expect(
          surfaceColor(tester, find.byType(NfInteractive)),
          const Color(0xFF232323),
        );
        await pumpKit(tester, surface());
        final (near, far) = await _pressAndRead(tester);
        expect(near, isNot(far), reason: 'a ripple spreads from the press');
      },
    );

    testWidgets(
      'and over artwork the press layer and the ripple, but no hover or focus layer: its ring and its scale show those (1C Rulings 83, 85)',
      (tester) async {
        const art = Color(0xFF335577);
        Widget artwork() => _framed(
          NfInteractive(
            kind: NfInteractionKind.artwork,
            onTap: () {},
            autofocus: true,
            shape: const RoundedRectangleBorder(),
            builder: (c, s) {
              lastState = s;
              return const ColoredBox(
                color: art,
                child: SizedBox(width: 120, height: 40),
              );
            },
          ),
        );
        await pumpKit(tester, artwork(), preset: FormFactorPreset.desktop);
        await press(tester, 'R');
        await tester.pump(const Duration(milliseconds: 100));
        expect(lastState.keyboardFocus, isTrue);
        expectColor(await _pixel(tester, 100, 50), art.toARGB32());
        await hover(tester, find.byType(NfInteractive));
        await tester.pump(const Duration(milliseconds: 100));
        expectColor(await _pixel(tester, 100, 50), art.toARGB32());
        await pumpKit(tester, artwork());
        final (near, far) = await _pressAndRead(tester);
        expect(near, isNot(far), reason: 'a ripple spreads from the press');
        expect(far, isNot(art), reason: 'the press layer covers the art');
      },
    );

    testWidgets(
      'the artwork kind resolves its hover and focus layers to transparent, never null, which would fall back to the theme\'s; a press keeps its 10 % (1C Rulings 83, 85)',
      (tester) async {
        for (final kind in NfInteractionKind.values) {
          for (final tappable in [true, false]) {
            await pumpKit(
              tester,
              Center(
                child: NfInteractive(
                  kind: kind,
                  onTap: tappable ? () {} : null,
                  builder: (c, s) => const SizedBox(width: 120, height: 40),
                ),
              ),
              preset: FormFactorPreset.desktop,
            );
            final layer = tester
                .widget<InkWell>(find.byType(InkWell))
                .overlayColor!;
            Color? resolve(Set<WidgetState> states) => layer.resolve(states);
            const text1 = Color(0xFFF5F5F5);
            final why = '$kind, tappable: $tappable';
            if (kind == NfInteractionKind.artwork) {
              expect(
                [
                  resolve({WidgetState.hovered}),
                  resolve({WidgetState.focused}),
                  resolve({WidgetState.hovered, WidgetState.focused}),
                ],
                [Colors.transparent, Colors.transparent, Colors.transparent],
                reason: why,
              );
            } else {
              expect(
                [
                  resolve({WidgetState.hovered}),
                  resolve({WidgetState.focused}),
                ],
                [text1.withValues(alpha: 0.08), text1.withValues(alpha: 0.10)],
                reason: why,
              );
            }
            expect(
              resolve({WidgetState.pressed, WidgetState.hovered}),
              tappable ? text1.withValues(alpha: 0.10) : Colors.transparent,
              reason: why,
            );
          }
        }
      },
    );

    testWidgets(
      'inkOutset grows the ink past the box at its start, top, end and bottom, and the node the focus engine measures with it; hits outside the box still miss, and the semantics keep the box (1C Ruling 84)',
      (tester) async {
        for (final direction in TextDirection.values) {
          var taps = 0;
          final handle = tester.ensureSemantics();
          await pumpKit(
            tester,
            Center(
              child: NfInteractive(
                kind: NfInteractionKind.artwork,
                onTap: () => taps++,
                semanticLabel: 'Art',
                inkOutset: const EdgeInsetsDirectional.only(
                  start: 4,
                  top: 6,
                  end: 2,
                  bottom: 1,
                ),
                builder: (c, s) => const SizedBox(width: 120, height: 40),
              ),
            ),
            preset: FormFactorPreset.desktop,
            direction: direction,
          );
          final box = tester.getRect(find.byType(NfInteractive));
          final ltr = direction == TextDirection.ltr;
          final grown = Rect.fromLTRB(
            box.left - (ltr ? 4 : 2),
            box.top - 6,
            box.right + (ltr ? 2 : 4),
            box.bottom + 1,
          );
          final focus = tester
              .widget<Focus>(
                find
                    .descendant(
                      of: find.byType(InkWell),
                      matching: find.byType(Focus),
                    )
                    .first,
              )
              .focusNode!;
          expect(
            [
              tester.getRect(find.byType(Material)),
              tester.getRect(find.byType(InkWell)),
              focus.rect,
              tester.getSemantics(find.byType(NfInteractive)).rect.size,
            ],
            [grown, grown, grown, box.size],
            reason: '$direction',
          );
          await tester.tapAt(
            Offset(ltr ? box.left - 2 : box.right + 2, box.center.dy),
          );
          await tester.tapAt(Offset(box.center.dx, box.top - 3));
          await tester.pumpAndSettle();
          expect(taps, 0, reason: '$direction: outside the box');
          await tester.tapAt(box.center);
          await tester.pumpAndSettle();
          expect(taps, 1, reason: '$direction: inside it');
          handle.dispose();
        }
        // With none, the ink fills the box.
        await pumpKit(
          tester,
          Center(
            child: NfInteractive(
              kind: NfInteractionKind.artwork,
              onTap: () {},
              builder: (c, s) => const SizedBox(width: 120, height: 40),
            ),
          ),
          preset: FormFactorPreset.desktop,
        );
        expect(
          tester.getRect(find.byType(Material)),
          tester.getRect(find.byType(NfInteractive)),
        );
      },
    );

    testWidgets(
      'its Semantics is the outermost wrapper, so a finder on the control finds its own node, with options and a stop too (1C Ruling 87)',
      (tester) async {
        final handle = tester.ensureSemantics();
        await pumpKit(
          tester,
          Center(
            child: NfInteractive(
              kind: NfInteractionKind.control,
              semanticLabel: 'Play',
              onTap: () {},
              onOptions: (_) {},
              stopId: 'play',
              builder: (c, s) => const SizedBox(width: 120, height: 40),
            ),
          ),
          preset: FormFactorPreset.desktop,
        );
        expect(
          tester.element(find.byType(NfInteractive)).findRenderObject(),
          isA<RenderSemanticsAnnotations>(),
        );
        expect(
          tester.getSemantics(find.byType(NfInteractive)),
          isSemantics(
            isButton: true,
            label: 'Play',
            hasTapAction: true,
            hasLongPressAction: true,
          ),
        );
        handle.dispose();
      },
    );

    testWidgets(
      'a control that can be ticked is a check box and no button, or macOS and Windows never say its tick',
      (tester) async {
        final handle = tester.ensureSemantics();
        for (final value in ui.CheckedState.values) {
          await pumpKit(
            tester,
            Center(
              child: NfInteractive(
                kind: NfInteractionKind.row,
                semanticLabel: 'Episode 4',
                checked: value,
                onTap: () {},
                builder: (c, s) => const SizedBox(width: 120, height: 40),
              ),
            ),
          );
          expect(
            tester.getSemantics(find.byType(NfInteractive)),
            isSemantics(
              label: 'Episode 4',
              isButton: value == ui.CheckedState.none,
              hasCheckedState: value != ui.CheckedState.none,
              isChecked: value == ui.CheckedState.isTrue,
              isCheckStateMixed: value == ui.CheckedState.mixed,
              hasTapAction: true,
            ),
            reason: value.name,
          );
        }
        handle.dispose();
      },
    );

    testWidgets(
      'layerColor draws the layer in the content\'s colour: black over white, where the default text-1 would not show',
      (tester) async {
        const white = Color(0xFFF5F5F5);
        await pumpKit(
          tester,
          _framed(
            _filled((c, s) => white, layerColor: const Color(0xFF000000)),
          ),
          preset: FormFactorPreset.desktop,
        );
        await hover(tester, find.byType(NfInteractive));
        await tester.pump(const Duration(milliseconds: 100));
        expectColor(await _pixel(tester, 100, 50), 0xFFE1E1E1);
        await pumpKit(
          tester,
          _framed(_filled((c, s) => white)),
          preset: FormFactorPreset.desktop,
        );
        await hover(tester, find.byType(NfInteractive));
        await tester.pump(const Duration(milliseconds: 100));
        expectColor(await _pixel(tester, 100, 50), 0xFFF5F5F5);
      },
    );

    testWidgets(
      'TV: the ×1.1 grows the content past the ink well, which is outside the scale and keeps the unscaled box',
      (tester) async {
        await pumpKit(
          tester,
          _framed(
            _filled(
              (c, s) =>
                  s.tvFocus ? s.tvFill(c.nf.colors) : c.nf.colors.surface4,
              autofocus: true,
            ),
          ),
          preset: FormFactorPreset.tv,
        );
        await tester.pumpAndSettle();
        expect(visualScale(tester, find.byType(NfInteractive)), 1.1);
        expectColor(await _pixel(tester, 37, 50), 0xFFF5F5F5);
        expect(
          find.descendant(
            of: find.byType(InkWell),
            matching: find.byKey(const ValueKey('nf.scale')),
          ),
          findsNothing,
        );
        expect(tester.getSize(find.byType(InkWell)), const Size(120, 40));
        expect(
          FocusManager.instance.primaryFocus!.rect.size,
          const Size(120, 40),
        );
      },
    );

    testWidgets(
      'nothing in the content takes a pointer: a tap on it reaches the ink well, and the control stays one button for a screen reader',
      (tester) async {
        var taps = 0, inner = 0;
        await pumpKit(
          tester,
          Center(
            child: NfInteractive(
              kind: NfInteractionKind.control,
              semanticLabel: 'Play',
              onTap: () => taps++,
              builder: (c, s) => GestureDetector(
                onTap: () => inner++,
                excludeFromSemantics: true,
                child: const SizedBox(
                  width: 120,
                  height: 40,
                  child: Center(child: Text('Inner')),
                ),
              ),
            ),
          ),
          preset: FormFactorPreset.desktop,
        );
        await tester.tapAt(tester.getCenter(find.text('Inner')));
        await tester.pump();
        expect([taps, inner], [1, 0]);
        expect(
          tester.getSemantics(find.byType(NfInteractive)),
          isSemantics(isButton: true, label: 'Play\nInner', hasTapAction: true),
        );
        expect(find.semantics.byLabel('Inner'), findsNothing);
      },
    );

    testWidgets(
      'text in the content takes the theme\'s body style, as text in a Material does: no underline where no Material sits above (1C Ruling 62)',
      (tester) async {
        // pumpKit's page has no Material, as an overlay has none.
        await pumpKit(
          tester,
          Center(
            child: NfInteractive(
              kind: NfInteractionKind.control,
              onTap: () {},
              builder: (c, s) => Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Play',
                    style: c.nf.typography.label.copyWith(
                      color: c.nf.colors.text1,
                    ),
                  ),
                  const Text('Plain'),
                ],
              ),
            ),
          ),
        );
        TextStyle painted(String text) =>
            tester.renderObject<RenderParagraph>(find.text(text)).text.style!;
        expect(painted('Play').decoration, TextDecoration.none);
        expect(
          painted('Plain'),
          Theme.of(tester.element(find.text('Plain'))).textTheme.bodyMedium,
        );
        // Nothing from above reaches the content, as nothing passes a
        // Material: an outer one-line, ellipsed default is reset.
        await pumpKit(
          tester,
          Center(
            child: DefaultTextStyle(
              style: const TextStyle(),
              maxLines: 1,
              softWrap: false,
              overflow: TextOverflow.ellipsis,
              child: NfInteractive(
                kind: NfInteractionKind.control,
                onTap: () {},
                builder: (c, s) => const Text('Plain'),
              ),
            ),
          ),
        );
        final plain = tester.renderObject<RenderParagraph>(find.text('Plain'));
        expect(
          [plain.maxLines, plain.softWrap, plain.overflow],
          [null, true, TextOverflow.clip],
        );
      },
    );

    testWidgets(
      'the content takes the constraints the control is given, as it would alone, and the ink well its box',
      (tester) async {
        // pumpKit's page gives a bare control the whole window.
        await pumpKit(
          tester,
          NfInteractive(
            kind: NfInteractionKind.control,
            onTap: () {},
            builder: (c, s) => const SizedBox(
              key: ValueKey('content'),
              width: 120,
              height: 40,
            ),
          ),
        );
        final window = FormFactorPreset.phonePortrait.logicalSize;
        expect(
          [
            tester.getSize(find.byKey(const ValueKey('content'))),
            tester.getSize(find.byType(InkWell)),
          ],
          [window, window],
        );
      },
    );

    testWidgets(
      'the ring is drawn over the ink: an inset ring\'s black band stays black under the focus layer',
      (tester) async {
        await pumpKit(
          tester,
          _framed(
            NfInteractive(
              kind: NfInteractionKind.row,
              autofocus: true,
              onTap: () {},
              shape: const RoundedRectangleBorder(),
              builder: (c, s) => const SizedBox(width: 120, height: 40),
            ),
          ),
          preset: FormFactorPreset.desktop,
        );
        await press(tester, 'R');
        await tester.pumpAndSettle();
        expect(ringVisible(tester, find.byType(NfInteractive)), isTrue);
        // The white edge runs 0 to 2 dp inside the box, the black band 2 to 4,
        // and the focus layer lies over the middle.
        expectColor(await _pixel(tester, 100, 33), 0xFF000000);
        expectColor(await _pixel(tester, 100, 50), 0xFF1A1A1A);
      },
    );

    // 1C Ruling 59.
    testWidgets(
      'selected: null is a control that cannot be selected and reports no selected state; true and false report one',
      (tester) async {
        for (final (selected, semantics) in [
          (null, isSemantics(hasSelectedState: false)),
          (false, isSemantics(hasSelectedState: true, isSelected: false)),
          (true, isSemantics(hasSelectedState: true, isSelected: true)),
        ]) {
          await pumpKit(
            tester,
            Center(
              child: NfInteractive(
                kind: NfInteractionKind.control,
                selected: selected,
                semanticLabel: 'Play',
                onTap: () {},
                builder: (c, s) {
                  lastState = s;
                  return const SizedBox(width: 120, height: 40);
                },
              ),
            ),
          );
          expect(
            tester.getSemantics(find.byType(NfInteractive)),
            semantics,
            reason: '$selected',
          );
          expect(lastState.selected, selected ?? false);
        }
      },
    );

    // The review of 6A-1: macOS and Windows read a control that is both as a
    // button alone, and leave out whether it is on.
    testWidgets(
      'toggled: null is a button that reports no toggled state; true and false are a switch, on or off, and no button',
      (tester) async {
        for (final (toggled, semantics) in [
          (null, isSemantics(isButton: true, hasToggledState: false)),
          (
            false,
            isSemantics(
              isButton: false,
              hasToggledState: true,
              isToggled: false,
            ),
          ),
          (
            true,
            isSemantics(
              isButton: false,
              hasToggledState: true,
              isToggled: true,
            ),
          ),
        ]) {
          await pumpKit(
            tester,
            Center(
              child: NfInteractive(
                kind: NfInteractionKind.row,
                toggled: toggled,
                semanticLabel: 'Updates',
                onTap: () {},
                builder: (c, s) => const Text('When the app starts'),
              ),
            ),
          );
          final control = tester.getSemantics(find.byType(NfInteractive));
          expect(control, semantics, reason: '$toggled');
          // One control in every other way.
          expect(
            control,
            isSemantics(
              label: 'Updates\nWhen the app starts',
              hasTapAction: true,
              isFocusable: true,
              hasEnabledState: true,
              isEnabled: true,
              hasSelectedState: false,
            ),
            reason: '$toggled',
          );
        }
      },
    );

    // 1C Ruling 60.
    testWidgets(
      'a disabled control with options neither buzzes nor takes the long press of the widgets around it',
      (tester) async {
        final calls = <MethodCall>[];
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          (call) async {
            calls.add(call);
            return null;
          },
        );
        addTearDown(
          () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
            SystemChannels.platform,
            null,
          ),
        );
        var options = 0, around = 0;
        await pumpKit(
          tester,
          Center(
            child: GestureDetector(
              onLongPress: () => around++,
              child: NfInteractive(
                kind: NfInteractionKind.control,
                enabled: false,
                onTap: () {},
                onOptions: (_) => options++,
                builder: (c, s) => const SizedBox(width: 120, height: 40),
              ),
            ),
          ),
        );
        await tester.longPress(find.byType(NfInteractive));
        expect(
          [
            options,
            around,
            calls.where((c) => c.method == 'HapticFeedback.vibrate').length,
          ],
          [0, 1, 0],
        );
      },
    );

    testWidgets(
      'a TV shows no ink, so a D-pad move between two rows leaves no frame to draw; off a TV the layer fades over 50 ms',
      (tester) async {
        await pumpKit(
          tester,
          Center(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final id in ['a', 'b'])
                  NfInteractive(
                    kind: NfInteractionKind.row,
                    stopId: id,
                    autofocus: id == 'a',
                    onTap: () {},
                    builder: (c, s) => const SizedBox(width: 120, height: 40),
                  ),
              ],
            ),
          ),
          preset: FormFactorPreset.tv,
        );
        await tester.pumpAndSettle();
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
        await tester.pump();
        expect(focusedStopId(), 'b');
        expect(tester.binding.hasScheduledFrame, isFalse);
        await pumpKit(
          tester,
          probe(onTap: () {}),
          preset: FormFactorPreset.desktop,
        );
        expect(
          tester.widget<InkWell>(find.byType(InkWell)).hoverDuration,
          const Duration(milliseconds: 50),
        );
      },
    );

    testWidgets(
      'a control with no onTap gives no tap feedback, no sound, no ink and no press, and still takes focus and opens options',
      (tester) async {
        final calls = <MethodCall>[];
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          (call) async {
            calls.add(call);
            return null;
          },
        );
        addTearDown(
          () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
            SystemChannels.platform,
            null,
          ),
        );
        var options = 0;
        await pumpKit(
          tester,
          _framed(
            NfInteractive(
              kind: NfInteractionKind.control,
              autofocus: true,
              onOptions: (_) => options++,
              shape: const RoundedRectangleBorder(),
              builder: (c, s) {
                lastState = s;
                return const SizedBox(width: 120, height: 40);
              },
            ),
          ),
        );
        expect(lastState.focused, isTrue);
        final finger = await tester.startGesture(
          tester.getCenter(find.byType(NfInteractive)),
        );
        await tester.pump(const Duration(milliseconds: 150));
        // A press layer would have faded in by now, over its 200 ms, and the
        // long press for the options is still 50 ms away.
        await tester.pump(const Duration(milliseconds: 200));
        expect(lastState.pressed, isFalse);
        expectColor(await _pixel(tester, 100, 50), 0xFF000000);
        // Not a ripple in a clear colour either: none at all.
        expect(
          tester.widget<InkWell>(find.byType(InkWell)).splashFactory,
          NoSplash.splashFactory,
        );
        await finger.up();
        await tester.pumpAndSettle();
        expect(calls.where((c) => c.method == 'SystemSound.play'), isEmpty);
        await tester.longPress(find.byType(NfInteractive));
        expect(options, 1);
      },
    );

    testWidgets(
      'the ring is mounted by device class: outside a control and inset in a row off a TV, at rest too; none for artwork, and none and no tooltip on a TV (1C Ruling 51)',
      (tester) async {
        Finder ring() => find.descendant(
          of: find.byType(NfInteractive),
          matching: find.byType(NfFocusRing),
        );
        for (final (kind, placement) in [
          (NfInteractionKind.control, NfRingPlacement.outside),
          (NfInteractionKind.row, NfRingPlacement.inset),
          (NfInteractionKind.artwork, null),
        ]) {
          await pumpKit(
            tester,
            probe(onTap: () {}, kind: kind, tooltip: 'Tip'),
            preset: FormFactorPreset.desktop,
          );
          if (placement == null) {
            expect(ring(), findsNothing, reason: '$kind');
          } else {
            final mounted = tester.widget<NfFocusRing>(ring());
            expect([mounted.placement, mounted.visible], [placement, false]);
          }
          await pumpKit(
            tester,
            probe(onTap: () {}, kind: kind, tooltip: 'Tip'),
            preset: FormFactorPreset.tv,
          );
          expect(ring(), findsNothing, reason: '$kind on a TV');
          expect(find.byType(Tooltip), findsNothing, reason: '$kind on a TV');
        }
      },
    );

    testWidgets(
      'focus coming and going never builds the content anew (1C Ruling 51)',
      (tester) async {
        var built = 0;
        Widget item(String id, NfInteractionKind kind, {bool first = false}) =>
            NfInteractive(
              kind: kind,
              stopId: id,
              autofocus: first,
              onTap: () {},
              builder: (c, s) => _Content(onInit: () => built++),
            );
        for (final preset in [FormFactorPreset.desktop, FormFactorPreset.tv]) {
          built = 0;
          await pumpKit(
            tester,
            Center(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  item('a', NfInteractionKind.control, first: true),
                  const SizedBox(width: 16),
                  item('b', NfInteractionKind.row),
                ],
              ),
            ),
            preset: preset,
          );
          await press(tester, 'R L R');
          expect(focusedStopId(), 'b');
          await tester.tapAt(Offset.zero);
          await tester.pumpAndSettle();
          expect(built, 2, reason: preset.name);
        }
      },
    );

    testWidgets(
      'the state layer is the content colour at 8, 10 and 10 %, the danger text for a destructive control, and none on a TV (IX-03, IX-06)',
      (tester) async {
        Color layer(WidgetState state) => tester
            .widget<InkWell>(find.byType(InkWell))
            .overlayColor!
            .resolve({state})!;
        await pumpKit(
          tester,
          probe(onTap: () {}),
          preset: FormFactorPreset.desktop,
        );
        expectColor(layer(WidgetState.hovered), 0x14F5F5F5);
        expectColor(layer(WidgetState.focused), 0x1AF5F5F5);
        expectColor(layer(WidgetState.pressed), 0x1AF5F5F5);
        await pumpKit(
          tester,
          probe(onTap: () {}, danger: true),
          preset: FormFactorPreset.desktop,
        );
        expectColor(layer(WidgetState.hovered), 0x14FF8A8A);
        await pumpKit(tester, probe(onTap: () {}), preset: FormFactorPreset.tv);
        for (final state in [
          WidgetState.hovered,
          WidgetState.focused,
          WidgetState.pressed,
        ]) {
          expect(layer(state).a, 0, reason: '$state');
        }
      },
    );

    testWidgets('a ripple off a TV, none on a TV (IX-08)', (tester) async {
      await pumpKit(tester, probe(onTap: () {}));
      expect(
        tester.widget<InkWell>(find.byType(InkWell)).splashFactory,
        InkRipple.splashFactory,
      );
      await pumpKit(tester, probe(onTap: () {}), preset: FormFactorPreset.tv);
      expect(
        tester.widget<InkWell>(find.byType(InkWell)).splashFactory,
        NoSplash.splashFactory,
      );
    });

    testWidgets(
      'a TV control grows over 150 ms on the standard curve and settles over 100 ms while OK is held; a hover grows over 200 ms, easing in and out',
      (tester) async {
        AnimatedScale scale() => tester.widget<AnimatedScale>(
          find.byKey(const ValueKey('nf.scale')),
        );
        await pumpKit(tester, probe(onTap: () {}), preset: FormFactorPreset.tv);
        await tester.pumpAndSettle();
        expect(
          [scale().scale, scale().duration, scale().curve],
          [1.1, const Duration(milliseconds: 150), kFocusRevealCurve],
        );
        await tester.sendKeyDownEvent(LogicalKeyboardKey.select);
        await tester.pump();
        expect(
          [scale().scale, scale().duration],
          [1.0, const Duration(milliseconds: 100)],
        );
        await tester.sendKeyUpEvent(LogicalKeyboardKey.select);
        await tester.pump();
        // The key activated the control as it went down, and an activation
        // shows the press for 100 ms.
        expect(lastState.pressed, isTrue);
        await tester.pump(const Duration(milliseconds: 100));
        expect(
          [lastState.pressed, scale().scale, scale().duration],
          [false, 1.1, const Duration(milliseconds: 150)],
        );
        await pumpKit(
          tester,
          Center(
            child: NfInteractive(
              kind: NfInteractionKind.artwork,
              hoverScale: 1.05,
              onTap: () {},
              builder: (c, s) => const SizedBox(width: 100, height: 150),
            ),
          ),
          preset: FormFactorPreset.desktop,
        );
        await hover(tester, find.byType(NfInteractive));
        expect(
          [scale().scale, scale().duration, scale().curve],
          [1.05, const Duration(milliseconds: 200), Curves.easeInOut],
        );
      },
    );

    testWidgets(
      'no hover scale on a TV, nor under Reduce Motion (IX-14, IX-23)',
      (tester) async {
        Widget art() => Center(
          child: NfInteractive(
            kind: NfInteractionKind.artwork,
            hoverScale: 1.05,
            onTap: () {},
            builder: (c, s) {
              lastState = s;
              return const SizedBox(width: 100, height: 150);
            },
          ),
        );
        await pumpKit(tester, art(), preset: FormFactorPreset.tv);
        await hover(tester, find.byType(NfInteractive));
        expect(
          [lastState.hovered, visualScale(tester, find.byType(NfInteractive))],
          [true, 1.0],
        );
        await pumpKit(
          tester,
          art(),
          preset: FormFactorPreset.desktop,
          reduceMotion: true,
        );
        await hover(tester, find.byType(NfInteractive));
        expect(
          [lastState.hovered, visualScale(tester, find.byType(NfInteractive))],
          [true, 1.0],
        );
      },
    );

    testWidgets(
      'an air mouse keeps the TV look through its press, which hides focus: #DDDDDD at ×1.0, then #E1E1E1 at ×1.1 (IX-09, IX-14)',
      (tester) async {
        await pumpKit(
          tester,
          Center(
            child: NfInteractive(
              kind: NfInteractionKind.control,
              onTap: () {},
              builder: (c, s) {
                lastState = s;
                return const SizedBox(width: 120, height: 40);
              },
            ),
          ),
          preset: FormFactorPreset.tv,
        );
        final at = tester.getCenter(find.byType(NfInteractive));
        final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
        addTearDown(mouse.removePointer);
        await mouse.addPointer(location: at);
        await tester.pump();
        await mouse.down(at);
        await tester.pump(const Duration(milliseconds: 150));
        expect(
          [
            lastState.focusVisible,
            lastState.tvFocus,
            lastState.tvFill(const NfColors()),
            visualScale(tester, find.byType(NfInteractive)),
          ],
          [false, true, const Color(0xFFDDDDDD), 1.0],
        );
        await mouse.up();
        await tester.pump();
        expect(
          [
            lastState.tvFocus,
            lastState.tvFill(const NfColors()),
            visualScale(tester, find.byType(NfInteractive)),
          ],
          [true, const Color(0xFFE1E1E1), 1.1],
        );
      },
    );

    testWidgets(
      'a disabled control is in no other state: no hover, no TV look, no options, and no long press for a screen reader',
      (tester) async {
        final at = <Offset?>[];
        await pumpKit(
          tester,
          Center(
            child: NfInteractive(
              kind: NfInteractionKind.control,
              enabled: false,
              selected: true,
              onTap: () {},
              onOptions: at.add,
              semanticLabel: 'Off',
              builder: (c, s) {
                lastState = s;
                return const SizedBox(width: 120, height: 40);
              },
            ),
          ),
          preset: FormFactorPreset.tv,
        );
        await hover(tester, find.byType(NfInteractive));
        expect(
          [
            lastState.disabled,
            lastState.selected,
            lastState.hovered,
            lastState.tvFocus,
            visualScale(tester, find.byType(NfInteractive)),
          ],
          [true, true, false, false, 1.0],
        );
        await tester.tap(
          find.byType(NfInteractive),
          buttons: kSecondaryMouseButton,
          kind: PointerDeviceKind.mouse,
        );
        await tester.longPress(find.byType(NfInteractive));
        expect(at, isEmpty);
        expect(
          tester.getSemantics(find.bySemanticsLabel('Off')),
          isSemantics(
            isEnabled: false,
            isFocusable: false,
            hasTapAction: false,
            hasLongPressAction: false,
          ),
        );
      },
    );

    testWidgets(
      'turning disabled takes the focus away and leaves the node skipped by traversal; turning back restores it, and the content is never built anew',
      (tester) async {
        final enabled = ValueNotifier(true);
        addTearDown(enabled.dispose);
        var built = 0;
        await pumpKit(
          tester,
          Center(
            child: ValueListenableBuilder<bool>(
              valueListenable: enabled,
              builder: (context, on, _) => NfInteractive(
                kind: NfInteractionKind.control,
                stopId: 'a',
                autofocus: true,
                enabled: on,
                onTap: () {},
                onOptions: (_) {},
                tooltip: 'Tip',
                builder: (c, s) {
                  lastState = s;
                  return _Content(onInit: () => built++);
                },
              ),
            ),
          ),
          preset: FormFactorPreset.desktop,
        );
        FocusNode node() =>
            tester.widget<InkWell>(find.byType(InkWell)).focusNode!;
        // Focus shows, and stays: nothing lies to the right.
        await press(tester, 'R');
        expect(
          [
            node().hasFocus,
            node().canRequestFocus,
            node().skipTraversal,
            lastState.keyboardFocus,
          ],
          [true, true, false, true],
        );
        enabled.value = false;
        await tester.pump();
        // Focus leaves after the frame that disables the control, which
        // already shows none.
        expect(
          [lastState.focused, lastState.keyboardFocus, lastState.disabled],
          [false, false, true],
        );
        await tester.pump();
        expect(
          [node().hasFocus, node().canRequestFocus, node().skipTraversal],
          [false, false, true],
        );
        enabled.value = true;
        await tester.pump();
        expect(
          [node().canRequestFocus, node().skipTraversal, built],
          [true, false, 1],
        );
      },
    );

    testWidgets(
      'a press under way when the control turns disabled is over, and ending it rebuilds nothing during the build',
      (tester) async {
        final enabled = ValueNotifier(true);
        addTearDown(enabled.dispose);
        await pumpKit(
          tester,
          Center(
            child: ValueListenableBuilder<bool>(
              valueListenable: enabled,
              builder: (context, on, _) => NfInteractive(
                kind: NfInteractionKind.control,
                enabled: on,
                onTap: () {},
                builder: (c, s) {
                  lastState = s;
                  return const SizedBox(width: 120, height: 40);
                },
              ),
            ),
          ),
          preset: FormFactorPreset.tv,
        );
        final finger = await tester.startGesture(
          tester.getCenter(find.byType(NfInteractive)),
        );
        await tester.pump(const Duration(milliseconds: 150));
        expect(lastState.pressed, isTrue);
        enabled.value = false;
        await tester.pump();
        expect(tester.takeException(), isNull);
        enabled.value = true;
        await tester.pump();
        expect(lastState.pressed, isFalse);
        await finger.up();
      },
    );

    testWidgets(
      'OK held ends when focus leaves with the key down; a repeat that went down elsewhere holds nothing; Ctrl makes Enter a shortcut',
      (tester) async {
        final states = <String, NfInteractionState>{};
        Widget item(String id, {bool first = false}) => NfInteractive(
          kind: NfInteractionKind.control,
          stopId: id,
          autofocus: first,
          onTap: () {},
          builder: (c, s) {
            states[id] = s;
            return const SizedBox(width: 40, height: 40);
          },
        );
        await pumpKit(
          tester,
          Center(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                item('a', first: true),
                const SizedBox(width: 16),
                item('b'),
              ],
            ),
          ),
          preset: FormFactorPreset.tv,
        );
        await tester.sendKeyDownEvent(LogicalKeyboardKey.select);
        await tester.pump();
        expect(states['a']!.okHeld, isTrue);
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
        await tester.pump();
        expect(
          [focusedStopId(), states['a']!.okHeld, states['b']!.okHeld],
          ['b', false, false],
        );
        await tester.sendKeyRepeatEvent(LogicalKeyboardKey.select);
        await tester.pump();
        expect(states['b']!.okHeld, isFalse);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.select);
        await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
        await tester.sendKeyDownEvent(LogicalKeyboardKey.enter);
        await tester.pump();
        expect(states['b']!.okHeld, isFalse);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.enter);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      },
    );

    // Ruling 3C-41 (m-3): the look belongs to the key that set it, as the
    // options key handler's press belongs to its key (plan 3C, Ruling 3C-15).
    testWidgets(
      "OK held lasts through a two-key chord while the press is on: another activation key's release leaves it, and the press's own ends it",
      (tester) async {
        var taps = 0, options = 0;
        await pumpKit(
          tester,
          probe(onTap: () => taps++, onOptions: (_) => options++),
          preset: FormFactorPreset.tv,
        );
        // Space goes down, then Enter, which takes the press.
        await tester.sendKeyDownEvent(LogicalKeyboardKey.space);
        await tester.pump();
        expect(lastState.okHeld, isTrue, reason: 'Space down');
        await tester.sendKeyDownEvent(LogicalKeyboardKey.enter);
        await tester.pump();
        expect(lastState.okHeld, isTrue, reason: 'Enter down');
        await tester.sendKeyUpEvent(LogicalKeyboardKey.space);
        await tester.pump();
        expect(
          [lastState.okHeld, taps],
          [true, 0],
          reason: "Space up, with Enter's press on",
        );
        await tester.sendKeyUpEvent(LogicalKeyboardKey.enter);
        await tester.pump();
        expect([lastState.okHeld, taps, options], [false, 1, 0]);
        // Enter goes down, then Ctrl+Space, a shortcut, goes down and up.
        await tester.sendKeyDownEvent(LogicalKeyboardKey.enter);
        await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
        await tester.sendKeyDownEvent(LogicalKeyboardKey.space);
        await tester.pump();
        expect(lastState.okHeld, isTrue, reason: 'Ctrl+Space down');
        await tester.sendKeyUpEvent(LogicalKeyboardKey.space);
        await tester.pump();
        expect(
          [lastState.okHeld, taps],
          [true, 1],
          reason: "Space up, with Enter's press on",
        );
        await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.enter);
        await tester.pump();
        expect([lastState.okHeld, taps, options], [false, 2, 0]);
      },
    );

    // Ruling 3C-67 (the parked 3C-44): the look's release ignores the
    // modifiers, as the options key handler's does, which its own test pins
    // ("a modifier pressed mid-hold does not cancel the press").
    testWidgets(
      'OK held ends at its key\'s release with Ctrl, Alt or Meta held since it went down',
      (tester) async {
        var taps = 0;
        await pumpKit(
          tester,
          probe(onTap: () => taps++),
          preset: FormFactorPreset.tv,
        );
        for (final (name, modifier) in const [
          ('Ctrl', LogicalKeyboardKey.controlLeft),
          ('Alt', LogicalKeyboardKey.altLeft),
          ('Meta', LogicalKeyboardKey.metaLeft),
        ]) {
          await tester.sendKeyDownEvent(LogicalKeyboardKey.enter);
          await tester.pump();
          expect(lastState.okHeld, isTrue, reason: 'Enter down, $name');
          await tester.sendKeyDownEvent(modifier);
          await tester.pump();
          expect(lastState.okHeld, isTrue, reason: '$name down mid-hold');
          await tester.sendKeyUpEvent(LogicalKeyboardKey.enter);
          await tester.pump();
          expect(lastState.okHeld, isFalse, reason: 'Enter up, $name held');
          await tester.sendKeyUpEvent(modifier);
          await tester.pump();
        }
        // Each release finished its press as an activation.
        expect(taps, 3);
      },
    );

    testWidgets('a tooltip shows 500 ms into a hover, not before (IX-22)', (
      tester,
    ) async {
      await pumpKit(
        tester,
        Center(
          child: NfInteractive(
            kind: NfInteractionKind.control,
            tooltip: 'Close',
            onTap: () {},
            builder: (c, s) => const SizedBox(width: 120, height: 40),
          ),
        ),
        preset: FormFactorPreset.desktop,
      );
      await hover(tester, find.byType(NfInteractive));
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Close'), findsNothing);
      await tester.pump(const Duration(milliseconds: 150));
      expect(find.text('Close'), findsOneWidget);
    });

    testWidgets('keyboard focus that moves on takes its tooltip with it', (
      tester,
    ) async {
      Widget item(String id, {bool first = false}) => NfInteractive(
        kind: NfInteractionKind.control,
        stopId: id,
        autofocus: first,
        tooltip: id,
        onTap: () {},
        builder: (c, s) => const SizedBox(width: 40, height: 40),
      );
      await pumpKit(
        tester,
        Center(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              item('one', first: true),
              const SizedBox(width: 16),
              // Deeper in the tree, so the first builds before it when both
              // rebuild: going back to the first, the control that gains
              // keyboard focus builds before the one that loses it.
              Padding(
                padding: EdgeInsets.zero,
                child: Padding(padding: EdgeInsets.zero, child: item('two')),
              ),
            ],
          ),
        ),
        preset: FormFactorPreset.desktop,
      );
      await press(tester, 'R');
      await tester.pumpAndSettle();
      expect(
        [find.text('one'), find.text('two')].map((f) => f.evaluate().length),
        [0, 1],
      );
      await press(tester, 'L');
      await tester.pumpAndSettle();
      expect(
        [find.text('one'), find.text('two')].map((f) => f.evaluate().length),
        [1, 0],
      );
    });

    testWidgets(
      'keyboard focus that leaves while a hovered tooltip is just starting hides it after the frame, not during a build',
      (tester) async {
        Widget item(String id, {bool first = false}) => NfInteractive(
          key: ValueKey(id),
          kind: NfInteractionKind.control,
          stopId: id,
          autofocus: first,
          tooltip: id,
          onTap: () {},
          builder: (c, s) => const SizedBox(width: 40, height: 40),
        );
        await pumpKit(
          tester,
          Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                item('up', first: true),
                const SizedBox(height: 16),
                item('down'),
              ],
            ),
          ),
          preset: FormFactorPreset.desktop,
        );
        // Focus shows and stays on the first: nothing lies to its right.
        await press(tester, 'R');
        await tester.pumpAndSettle();
        expect(find.text('up'), findsOneWidget);
        // The mouse takes the tooltip to the second at once, so its fade has
        // not moved when the next frame builds.
        await hover(tester, find.byKey(const ValueKey('down')));
        await press(tester, 'D');
        expect(tester.takeException(), isNull);
        await tester.pumpAndSettle();
        expect(
          [find.text('up'), find.text('down')].map((f) => f.evaluate().length),
          [0, 1],
        );
      },
    );

    testWidgets(
      'with a tooltip and options, a long press opens the options, also where the system long press is 500 ms',
      (tester) async {
        var options = 0;
        await pumpKit(
          tester,
          probe(onOptions: (_) => options++, tooltip: 'More'),
        );
        await tester.longPress(find.byType(NfInteractive));
        await tester.pumpAndSettle();
        expect([options, find.text('More').evaluate().length], [1, 0]);
      },
      variant: TargetPlatformVariant.only(TargetPlatform.iOS),
    );

    testWidgets(
      'a control with options alone still takes focus, and offers a screen reader a long press and no tap',
      (tester) async {
        await pumpKit(
          tester,
          probe(onOptions: (_) {}),
          preset: FormFactorPreset.desktop,
        );
        expect(lastState.focused, isTrue);
        expect(
          tester.getSemantics(find.bySemanticsLabel('Probe')),
          isSemantics(
            isButton: true,
            isFocusable: true,
            hasTapAction: false,
            hasLongPressAction: true,
          ),
        );
        await pumpKit(
          tester,
          probe(onTap: () {}),
          preset: FormFactorPreset.desktop,
        );
        expect(
          tester.getSemantics(find.bySemanticsLabel('Probe')),
          isSemantics(hasTapAction: true, hasLongPressAction: false),
        );
      },
    );

    testWidgets(
      'one button for a screen reader: its label and its content, selected; the tooltip is kept out of semantics (1C Ruling 64)',
      (tester) async {
        await pumpKit(
          tester,
          Center(
            child: NfInteractive(
              kind: NfInteractionKind.row,
              selected: true,
              tooltip: 'Tip',
              semanticLabel: 'Item',
              onTap: () {},
              builder: (c, s) => const Text('Inner'),
            ),
          ),
          preset: FormFactorPreset.desktop,
        );
        expect(
          tester.getSemantics(find.byType(NfInteractive)),
          isSemantics(
            isButton: true,
            hasSelectedState: true,
            isSelected: true,
            label: 'Item\nInner',
            // The tooltip is kept out of semantics: the name is the label
            // (1C Ruling 64).
            tooltip: '',
          ),
        );
        expect(find.byMaterialTooltip('Tip'), findsOneWidget);
        // Its own button inside a labelled container, too: never merged into
        // the container's node.
        await pumpKit(
          tester,
          Center(
            child: Semantics(
              container: true,
              label: 'Row',
              child: NfInteractive(
                kind: NfInteractionKind.control,
                semanticLabel: 'Play',
                onTap: () {},
                builder: (c, s) => const SizedBox(width: 40, height: 40),
              ),
            ),
          ),
          preset: FormFactorPreset.desktop,
        );
        expect(
          tester.getSemantics(find.byType(NfInteractive)),
          isSemantics(isButton: true, label: 'Play'),
        );
      },
    );

    testWidgets(
      'a control built anew on a node that has focus starts focused',
      (tester) async {
        final node = FocusNode();
        addTearDown(node.dispose);
        final generation = ValueNotifier(0);
        addTearDown(generation.dispose);
        await pumpKit(
          tester,
          Center(
            child: ValueListenableBuilder<int>(
              valueListenable: generation,
              builder: (context, g, _) => NfInteractive(
                key: ValueKey(g),
                kind: NfInteractionKind.control,
                focusNode: node,
                autofocus: true,
                onTap: () {},
                builder: (c, s) {
                  lastState = s;
                  return const SizedBox(width: 40, height: 40);
                },
              ),
            ),
          ),
          preset: FormFactorPreset.tv,
        );
        expect([node.hasPrimaryFocus, lastState.tvFocus], [true, true]);
        generation.value = 1;
        await tester.pump();
        expect([node.hasPrimaryFocus, lastState.tvFocus], [true, true]);
      },
    );

    testWidgets(
      'the stop is the ink well\'s own node; a focus node from the caller takes focus and is the stop, at its order, and is left to the caller',
      (tester) async {
        await pumpKit(
          tester,
          probe(onTap: () {}, stopId: 'own'),
          preset: FormFactorPreset.tv,
        );
        final own = tester.widget<InkWell>(find.byType(InkWell)).focusNode;
        expect([own!.hasPrimaryFocus, FocusStop.idOf(own)], [true, 'own']);
        final node = FocusNode();
        addTearDown(node.dispose);
        await pumpKit(
          tester,
          Center(
            child: NfInteractive(
              kind: NfInteractionKind.control,
              focusNode: node,
              stopId: 'x',
              order: 3,
              autofocus: true,
              onTap: () {},
              builder: (c, s) => const SizedBox(width: 40, height: 40),
            ),
          ),
          preset: FormFactorPreset.tv,
        );
        expect(
          [
            node.hasPrimaryFocus,
            FocusStop.idOf(node),
            tester.widget<FocusStop>(find.byType(FocusStop)).order,
          ],
          [true, 'x', 3],
        );
        await pumpKit(tester, const SizedBox.shrink());
        expect(() => node.addListener(() {}), returnsNormally);
      },
    );

    testWidgets('the ink fills inkShape when given, and the ring the shape', (
      tester,
    ) async {
      const shape = RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(12)),
      );
      Widget card({ShapeBorder? inkShape}) => Center(
        child: NfInteractive(
          kind: NfInteractionKind.control,
          shape: shape,
          inkShape: inkShape,
          onTap: () {},
          builder: (c, s) => const SizedBox(width: 40, height: 40),
        ),
      );
      await pumpKit(tester, card(), preset: FormFactorPreset.desktop);
      expect(tester.widget<InkWell>(find.byType(InkWell)).customBorder, shape);
      await pumpKit(
        tester,
        card(inkShape: const CircleBorder()),
        preset: FormFactorPreset.desktop,
      );
      expect(
        [
          tester.widget<InkWell>(find.byType(InkWell)).customBorder,
          tester.widget<NfFocusRing>(find.byType(NfFocusRing)).shape,
        ],
        const [CircleBorder(), shape],
      );
    });

    testWidgets('Esc and OK are only watched: the widgets above get them too', (
      tester,
    ) async {
      final seen = <LogicalKeyboardKey>[];
      await pumpKit(
        tester,
        Focus(
          onKeyEvent: (node, event) {
            if (event is KeyDownEvent) seen.add(event.logicalKey);
            return KeyEventResult.ignored;
          },
          child: probe(onTap: () {}),
        ),
        preset: FormFactorPreset.desktop,
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.sendKeyEvent(LogicalKeyboardKey.select);
      expect(seen, [LogicalKeyboardKey.escape, LogicalKeyboardKey.select]);
    });

    testWidgets(
      'Esc hides the tooltip even where a widget above takes the key before the app does',
      (tester) async {
        var escapes = 0;
        await pumpKit(
          tester,
          CallbackShortcuts(
            bindings: {
              const SingleActivator(LogicalKeyboardKey.escape): () => escapes++,
            },
            child: probe(onTap: () {}, tooltip: 'Close'),
          ),
          preset: FormFactorPreset.desktop,
        );
        await press(tester, 'R');
        await tester.pump();
        expect(find.text('Close'), findsOneWidget);
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();
        expect([escapes, find.text('Close').evaluate().length], [1, 0]);
      },
    );

    // Flutter 3.50 hides a tooltip on Esc before the focus tree hears the key,
    // and keeps it (#193192). The kit hands the key on along Flutter's own
    // walk: up from the focus to the first widget that takes it or stops it.
    testWidgets(
      'Esc with a tooltip showing stops at the first widget above that takes it',
      (tester) async {
        final heard = <String>[];
        await pumpKit(
          tester,
          CallbackShortcuts(
            bindings: {
              const SingleActivator(LogicalKeyboardKey.escape): () =>
                  heard.add('outer'),
            },
            child: CallbackShortcuts(
              bindings: {
                const SingleActivator(LogicalKeyboardKey.escape): () =>
                    heard.add('inner'),
              },
              child: probe(onTap: () {}, tooltip: 'Close'),
            ),
          ),
          preset: FormFactorPreset.desktop,
        );
        await press(tester, 'R');
        await tester.pump();
        expect(find.text('Close'), findsOneWidget);
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();
        expect(
          [heard, find.text('Close').evaluate().length],
          [
            ['inner'],
            0,
          ],
        );
      },
    );

    testWidgets(
      'Esc with a tooltip showing goes no further than a widget that stops it, as a key does',
      (tester) async {
        var escapes = 0;
        await pumpKit(
          tester,
          CallbackShortcuts(
            bindings: {
              const SingleActivator(LogicalKeyboardKey.escape): () => escapes++,
            },
            // Stops Esc without handling it: Flutter's walk ends there too.
            child: Focus(
              onKeyEvent: (node, event) =>
                  event.logicalKey == LogicalKeyboardKey.escape
                  ? KeyEventResult.skipRemainingHandlers
                  : KeyEventResult.ignored,
              child: probe(onTap: () {}, tooltip: 'Close'),
            ),
          ),
          preset: FormFactorPreset.desktop,
        );
        await press(tester, 'R');
        await tester.pump();
        expect(find.text('Close'), findsOneWidget);
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();
        expect([escapes, find.text('Close').evaluate().length], [0, 0]);
      },
    );

    testWidgets('a held Esc: a repeat while a tooltip shows goes on as well', (
      tester,
    ) async {
      // Whether each Esc that the widget above heard was a repeat.
      final repeats = <bool>[];
      await pumpKit(
        tester,
        Focus(
          onKeyEvent: (node, event) {
            if (event.logicalKey == LogicalKeyboardKey.escape &&
                event is! KeyUpEvent) {
              repeats.add(event is KeyRepeatEvent);
            }
            return KeyEventResult.ignored;
          },
          child: probe(onTap: () {}, tooltip: 'Close'),
        ),
        preset: FormFactorPreset.desktop,
      );
      await press(tester, 'R');
      await tester.pump();
      await tester.sendKeyDownEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.text('Close'), findsNothing);
      tester.state<TooltipState>(find.byType(Tooltip)).ensureTooltipVisible();
      await tester.pump();
      expect(find.text('Close'), findsOneWidget);
      await tester.sendKeyRepeatEvent(LogicalKeyboardKey.escape);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(
        [repeats, find.text('Close').evaluate().length],
        [
          [false, true],
          0,
        ],
      );
    });

    testWidgets(
      'the kit\'s Esc goes with its last control: a plain tooltip then keeps the key, as Flutter 3.50 has it',
      (tester) async {
        await pumpKit(
          tester,
          probe(onTap: () {}, tooltip: 'Close'),
          preset: FormFactorPreset.desktop,
        );
        var escapes = 0;
        final tooltip = GlobalKey<TooltipState>();
        // A new tree: the control is gone.
        await pumpNf(
          tester,
          CallbackShortcuts(
            bindings: {
              const SingleActivator(LogicalKeyboardKey.escape): () => escapes++,
            },
            child: Center(
              child: Tooltip(
                key: tooltip,
                message: 'Plain',
                child: const Focus(
                  autofocus: true,
                  child: SizedBox(width: 40, height: 40),
                ),
              ),
            ),
          ),
          preset: FormFactorPreset.desktop,
        );
        tooltip.currentState!.ensureTooltipVisible();
        await tester.pump();
        expect(find.text('Plain'), findsOneWidget);
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();
        expect([escapes, find.text('Plain').evaluate().length], [0, 0]);
      },
    );

    testWidgets('at rest nothing is scheduled, off a TV and on one', (
      tester,
    ) async {
      for (final preset in [FormFactorPreset.desktop, FormFactorPreset.tv]) {
        await pumpKit(
          tester,
          probe(onTap: () {}, tooltip: 'Close'),
          preset: preset,
        );
        await press(tester, 'R');
        await tester.pump(const Duration(seconds: 1));
        await tester.pump();
        expect(tester.binding.hasScheduledFrame, isFalse, reason: preset.name);
      }
    });

    for (final preset in [
      FormFactorPreset.phonePortrait,
      FormFactorPreset.desktop,
      FormFactorPreset.tv,
    ]) {
      testWidgets(
        'the golden\'s specimen has a real control in each of its states, with its own ring and scale: ${preset.name}',
        (tester) async {
          _drawn.clear();
          await pumpSpecimen(tester, const _StateSpecimen(), preset: preset);
          expect(find.byType(NfInteractive), findsNWidgets(14));
          final specimen = tester.state<_StateSpecimenState>(
            find.byType(_StateSpecimen),
          );
          for (final kind in _StateSpecimenState._kinds) {
            NfInteractionState drawn(_Look look) => _drawn[(look, kind)]!;
            Finder at(_Look look) => find.byKey(specimen._keys[(look, kind)]!);
            final focus = drawn(_Look.keyboardFocus), tv = drawn(_Look.tvFocus);
            final held = drawn(_Look.okHeld);
            expect(
              [
                drawn(_Look.rest) ==
                    const NfInteractionState(focusVisible: true),
                drawn(_Look.hover).hovered,
                drawn(_Look.pressed).pressed,
                focus.keyboardFocus,
                ringVisible(tester, at(_Look.keyboardFocus)),
                [tv.tvFocus, tv.okHeld],
                [held.tvFocus, held.okHeld],
                drawn(_Look.disabled).disabled,
              ],
              [
                true,
                true,
                true,
                true,
                true,
                [true, false],
                [true, true],
                true,
              ],
              reason: '$kind',
            );
            final grown = kind == NfInteractionKind.control ? 1.1 : 1.0;
            expect(
              [
                visualScale(tester, at(_Look.tvFocus)),
                visualScale(tester, at(_Look.okHeld)),
              ],
              [grown, 1.0],
              reason: '$kind',
            );
          }
        },
      );
    }
  });
}

/// Counts each time it is built anew.
class _Content extends StatefulWidget {
  const _Content({required this.onInit});

  final VoidCallback onInit;

  @override
  State<_Content> createState() => _ContentState();
}

class _ContentState extends State<_Content> {
  @override
  void initState() {
    super.initState();
    widget.onInit();
  }

  @override
  Widget build(BuildContext context) => const SizedBox(width: 40, height: 40);
}

/// The states the golden shows, in the order it shows them.
enum _Look { rest, hover, pressed, keyboardFocus, tvFocus, okHeld, disabled }

/// What each of the specimen's controls drew last, by look and kind, for the
/// test that checks it is in its state.
final Map<(_Look, NfInteractionKind), NfInteractionState> _drawn = {};

/// A focus node that says it has focus, though it is not the one node that
/// does, so that the specimen shows several focused controls at once. It is
/// the state-forcing part of the specimen, and for tests only.
class _HeldFocus extends FocusNode {
  @override
  bool get hasFocus => true;

  /// Tells the ink well, which hears of its focus only when that changes.
  void announce() => notifyListeners();
}

/// Real controls and rows, each one in one state: rest, hover, pressed,
/// keyboard focus, TV focus, OK held and disabled. Each is an [NfInteractive]
/// whose builder draws a surface as a kit component does, so the picture is of
/// its own ink, ring and scale.
///
/// A golden is one still frame, and only one node can have focus or one mouse
/// be in one place, so after its first frame the specimen puts its controls in
/// their states itself. A finger stays down on each pressed one and a mouse of
/// its own stays over each hovered one, both until the test ends. A key that
/// steers shows focus, and the focused ones have nodes that say they have it.
/// OK held goes to the key observer of the two that hold it. The off-TV states
/// sit in a scope that is not a TV, and the TV ones in one that is, on every
/// preset. Its pointers are let go when the test ends, so a test builds one
/// specimen.
class _StateSpecimen extends StatefulWidget {
  const _StateSpecimen();

  @override
  State<_StateSpecimen> createState() => _StateSpecimenState();
}

class _StateSpecimenState extends State<_StateSpecimen> {
  static const _kinds = [NfInteractionKind.control, NfInteractionKind.row];

  /// Each control, by look and kind.
  final Map<(_Look, NfInteractionKind), GlobalKey> _keys = {
    for (final look in _Look.values)
      for (final kind in _kinds) (look, kind): GlobalKey(),
  };

  /// The nodes of the focused controls.
  final Map<(_Look, NfInteractionKind), _HeldFocus> _focus = {
    for (final look in [_Look.keyboardFocus, _Look.tvFocus, _Look.okHeld])
      for (final kind in _kinds) (look, kind): _HeldFocus(),
  };

  bool _driven = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _drive());
  }

  @override
  void dispose() {
    for (final node in _focus.values) {
      node.dispose();
    }
    super.dispose();
  }

  Offset _centre(_Look look, NfInteractionKind kind) {
    final box =
        _keys[(look, kind)]!.currentContext!.findRenderObject()! as RenderBox;
    return box.localToGlobal(box.size.center(Offset.zero));
  }

  void _drive() {
    if (!mounted || _driven) return;
    _driven = true;
    final pointers = GestureBinding.instance;
    // Fingers first: a pointer going down hides focus everywhere, and the key
    // below shows it again.
    final fingers = <TestPointer>[];
    final mice = <TestPointer>[];
    for (final kind in _kinds) {
      final finger = TestPointer(901 + fingers.length);
      fingers.add(finger);
      pointers.handlePointerEvent(finger.down(_centre(_Look.pressed, kind)));
      final mouse = TestPointer(
        903 + mice.length,
        PointerDeviceKind.mouse,
        903 + mice.length,
      );
      mice.add(mouse);
      final over = _centre(_Look.hover, kind);
      pointers
        ..handlePointerEvent(mouse.addPointer(location: over))
        ..handlePointerEvent(mouse.hover(over));
    }
    addTearDown(() {
      for (final finger in fingers) {
        pointers.handlePointerEvent(finger.cancel());
      }
      for (final mouse in mice) {
        pointers.handlePointerEvent(mouse.removePointer());
      }
    });
    // A game controller's Y steers, so it shows focus, and it moves nothing.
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
    for (final node in _focus.values) {
      node.announce();
    }
    // The key observer is the node just above the ink well's.
    for (final kind in _kinds) {
      final observer = _focus[(_Look.okHeld, kind)]!.parent!;
      observer.onKeyEvent!(
        observer,
        const KeyDownEvent(
          physicalKey: PhysicalKeyboardKey.enter,
          logicalKey: LogicalKeyboardKey.select,
          timeStamp: Duration.zero,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    Widget looks(List<_Look> looks, {required bool television}) =>
        InputModalityScope(
          television: television,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final look in looks)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [for (final kind in _kinds) _cell(look, kind)],
                ),
            ],
          ),
        );
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        looks([
          _Look.rest,
          _Look.hover,
          _Look.pressed,
          _Look.keyboardFocus,
        ], television: false),
        looks([_Look.tvFocus, _Look.okHeld], television: true),
        looks([_Look.disabled], television: false),
      ],
    );
  }

  Widget _cell(_Look look, NfInteractionKind kind) {
    final tokens = context.nf;
    final row = kind == NfInteractionKind.row;
    final ShapeBorder shape = row
        ? RoundedRectangleBorder(
            borderRadius: BorderRadius.all(Radius.circular(tokens.radii.card)),
          )
        : const StadiumBorder();
    return Padding(
      padding: const EdgeInsets.all(10),
      child: NfInteractive(
        key: _keys[(look, kind)],
        kind: kind,
        shape: shape,
        focusNode: _focus[(look, kind)],
        enabled: look != _Look.disabled,
        onTap: () {},
        builder: (c, s) {
          _drawn[(look, kind)] = s;
          return _surface(c, kind, shape, s);
        },
      ),
    );
  }

  /// What a kit component draws for [state]: its surface at rest, the TV
  /// white with its content, or the 12 % and 38 % of a disabled control. The
  /// state layers, the ring and the scale are NfInteractive's own.
  static Widget _surface(
    BuildContext context,
    NfInteractionKind kind,
    ShapeBorder shape,
    NfInteractionState state,
  ) {
    final tokens = context.nf;
    final c = tokens.colors;
    final row = kind == NfInteractionKind.row;
    final Color fill;
    final Color content;
    if (state.tvFocus) {
      fill = state.tvFill(c);
      content = state.tvContent(c);
    } else if (state.disabled) {
      fill = c.text1.withValues(alpha: tokens.states.disabledContainer);
      content = c.text1.withValues(alpha: tokens.states.disabledContent);
    } else {
      // A control rests tonal and a row on surface 1.
      fill = row ? c.surface1 : c.surface4;
      content = c.text1;
    }
    return DecoratedBox(
      decoration: ShapeDecoration(shape: shape, color: fill),
      child: SizedBox(
        width: row ? 160 : 96,
        height: row ? tokens.sizes.listRow1 : tokens.sizes.buttonM,
        child: Align(
          alignment: row ? AlignmentDirectional.centerStart : Alignment.center,
          child: Padding(
            padding: EdgeInsetsDirectional.only(start: row ? 16 : 0),
            // The content: a bar where a label would be.
            child: SizedBox(
              width: row ? 72 : 40,
              height: 4,
              child: ColoredBox(color: content),
            ),
          ),
        ),
      ),
    );
  }
}
