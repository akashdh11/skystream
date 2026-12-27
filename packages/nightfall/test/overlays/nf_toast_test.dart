import 'dart:async' show unawaited;

import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart'
    show RenderParagraph, debugOnProfilePaint;
import 'package:flutter/semantics.dart' show SemanticsAction;
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart'
    show DeviceClass, NfElevation, NfFlatOverlays, NfMotion, NfTokens, NfType;
import 'package:nightfall/src/kit/controls/nf_button.dart';
import 'package:nightfall/src/kit/icons/nf_icons.dart';
import 'package:nightfall/src/overlays/nf_presenters.dart' show showNfDialog;
import 'package:nightfall/src/overlays/nf_toast.dart';
import 'package:nightfall/src/overlays/nf_toast_host.dart';
import 'package:sky_test/sky_test.dart';

import '../support/kit_harness.dart';
import '../support/probes.dart';
import '../support/toast_harness.dart'
    hide card, host, mountApp, suppressed, toasts;

late NfToastController toasts;
final suppressed = ValueNotifier(false);
Future<void> host(
  WidgetTester t, {
  FormFactorPreset preset = FormFactorPreset.phonePortrait,
  TextDirection direction = TextDirection.ltr,
  Widget child = const SizedBox.expand(),
  bool reduceMotion = false,
  double textScale = 1.0,
}) async {
  // pumpKit owns the text scale (1C Ruling 107)
  toasts = NfToastController();
  addTearDown(
    toasts.dispose,
  ); // the host never disposes a controller it was given
  await pumpKit(
    t,
    NfToastHost(suppressed: suppressed, controller: toasts, child: child),
    preset: preset,
    direction: direction,
    reduceMotion: reduceMotion,
    textScale: textScale,
  );
}

Rect card(WidgetTester t) => t.getRect(find.byKey(const ValueKey('nf.toast')));
void main() {
  setUp(() => suppressed.value = false);
  testWidgets(
    'one toast at a time, the rest queue; 3 s info, 4 s error, 6 s with an action',
    (tester) async {
      await host(tester);
      toasts
        ..show(
          const NfToast(
            'Cache cleared',
            title: 'Storage',
            kind: NfToastKind.success,
          ),
        )
        ..show(const NfToast('Connection failed', kind: NfToastKind.error));
      await tester.pump();
      expect(
        [
          find.text('Cache cleared').evaluate().length,
          find.text('Connection failed').evaluate().length,
          toasts.queued,
        ],
        [1, 0, 1],
      );
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
      expect(find.text('Connection failed'), findsOneWidget);
      expect(
        [
          const NfToast('a', kind: NfToastKind.error).effectiveDuration,
          NfToast(
            'b',
            action: NfToastAction(label: 'Undo', onPressed: () {}),
          ).effectiveDuration,
        ],
        const [Duration(seconds: 4), Duration(seconds: 6)],
      );
    },
  );
  testWidgets(
    'suppressed while the player is on top: nothing is drawn and timers keep running',
    (tester) async {
      await host(tester);
      suppressed.value = true;
      toasts.show(const NfToast('Download finished'));
      await tester.pump(const Duration(seconds: 3));
      expect(find.text('Download finished'), findsNothing);
      suppressed.value = false;
      await tester.pumpAndSettle();
      expect(find.text('Download finished'), findsNothing);
    },
  );
  testWidgets('a relay hands what is below it the toasts of another host, and '
      'leaves the edges to the host above', (tester) async {
    final beside = NfToastController();
    addTearDown(beside.dispose);
    late BuildContext below;
    await host(
      tester,
      child: NfToastRelay(
        toasts: beside,
        child: NfToastClearance(
          bottom: 200,
          child: Builder(
            builder: (context) {
              below = context;
              return const SizedBox.expand();
            },
          ),
        ),
      ),
    );
    expect(NfToasts.of(below), same(beside));
    toasts.show(const NfToast('Saved'));
    await tester.pumpAndSettle();
    expect(card(tester).bottom, lessThanOrEqualTo(844 - 200));
  });

  testWidgets('with no host above there are no toasts, but for a relay’s', (
    tester,
  ) async {
    final beside = NfToastController();
    addTearDown(beside.dispose);
    late BuildContext above, below;
    await pumpKit(
      tester,
      Builder(
        builder: (context) {
          above = context;
          return NfToastRelay(
            toasts: beside,
            child: NfToastClearance(
              bottom: 200,
              child: Builder(
                builder: (context) {
                  below = context;
                  return const SizedBox.expand();
                },
              ),
            ),
          );
        },
      ),
    );
    expect(NfToasts.maybeOf(above), isNull);
    expect(() => NfToasts.of(above), throwsFlutterError);
    expect(NfToasts.maybeOf(below), same(beside));
  });

  testWidgets(
    'card: surface-3, r16, popover shadow, padding 10·14·10·10, success disc 14 %, 200–350 wide; a status, never a stop',
    (tester) async {
      final handle = tester.ensureSemantics();
      await host(tester);
      toasts.show(
        const NfToast(
          'Cache cleared',
          title: 'Storage',
          kind: NfToastKind.success,
        ),
      );
      await tester.pumpAndSettle();
      final t = find.byKey(const ValueKey('nf.toast'));
      expect(
        [
          surfaceColor(tester, t),
          card(tester).width >= 200 && card(tester).width <= 350,
        ],
        [const Color(0xFF1A1A1A), true],
      );
      expectColor(
        surfaceColor(tester, find.byKey(const ValueKey('nf.toastDisc')))!,
        0x243DD68C,
      );
      expect(
        tester.getSemantics(t),
        isSemantics(isLiveRegion: true, label: 'Storage, Cache cleared'),
      );
      // Never a stop: a Focus widget's own argument cannot see ExcludeFocus above it, so read the nodes, whose canRequestFocus does,
      // for a toast whose action has a node of its own (1C Ruling 139).
      toasts.dismissCurrent();
      await tester.pumpAndSettle();
      toasts.show(
        NfToast(
          'Download removed',
          action: NfToastAction(label: 'Undo', onPressed: () {}),
        ),
      );
      await tester.pumpAndSettle();
      final nodes = [
        for (final n in FocusManager.instance.rootScope.descendants)
          if (n.context != null &&
              find
                  .descendant(
                    of: find.byKey(const ValueKey('nf.toast')),
                    matching: find.byElementPredicate(
                      (e) => identical(e, n.context),
                    ),
                  )
                  .evaluate()
                  .isNotEmpty)
            n,
      ];
      expect(
        [nodes.isNotEmpty, nodes.any((n) => n.canRequestFocus)],
        [true, false],
      );
      handle.dispose();
    },
  );
  testWidgets(
    'placement: phone 12 above the pill, 16 above the inset without it; desktop bottom-centre 32',
    (tester) async {
      await host(
        tester,
        child: const NfToastClearance(bottom: 96, child: SizedBox.expand()),
      );
      toasts.show(const NfToast('Saved'));
      await tester.pumpAndSettle();
      expect(
        [card(tester).bottom, card(tester).center.dx],
        [844 - 96 - 12, 195],
      );
      await host(tester);
      toasts.show(const NfToast('Saved'));
      await tester.pumpAndSettle();
      expect(card(tester).bottom, 844 - 16);
      await host(tester, preset: FormFactorPreset.desktop);
      toasts.show(const NfToast('Saved'));
      await tester.pumpAndSettle();
      expect([card(tester).bottom, card(tester).center.dx], [900 - 32, 720]);
    },
  );
  testWidgets(
    'TV: bottom-end 48 · 28; bottom-left in RTL; 24 left of an open panel; the action is hidden',
    (tester) async {
      await host(tester, preset: FormFactorPreset.tv);
      toasts.show(
        NfToast(
          'Download started',
          action: NfToastAction(label: 'Undo', onPressed: () {}),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        [
          card(tester).right,
          card(tester).bottom,
          find.text('Undo').evaluate().length,
        ],
        [960 - 48, 540 - 28, 0],
      );
      await host(
        tester,
        preset: FormFactorPreset.tv,
        direction: TextDirection.rtl,
      );
      toasts.show(const NfToast('Saved'));
      await tester.pumpAndSettle();
      expect(card(tester).left, 48);
      await host(
        tester,
        preset: FormFactorPreset.tv,
        child: const NfToastClearance(end: 360, child: SizedBox.expand()),
      );
      toasts.show(const NfToast('Saved'));
      await tester.pumpAndSettle();
      expect(card(tester).right, 960 - 360 - 24);
    },
  );
  testWidgets('TV toast moves to the top while focus sits under its slot', (
    tester,
  ) async {
    await host(
      tester,
      preset: FormFactorPreset.tv,
      child: Align(
        alignment: AlignmentDirectional.bottomEnd,
        child: NfButton(label: 'Retry', onPressed: () {}, autofocus: true),
      ),
    );
    toasts.show(
      const NfToast('Could not check Orbit Anime', kind: NfToastKind.error),
    );
    await tester.pumpAndSettle();
    expect([card(tester).top, card(tester).right], [28, 960 - 48]);
  });
  testWidgets(
    'hover pauses it and it leaves 1.5 s after the pointer; a tap dismisses; enter fades and rises 12 dp, Reduce Motion only fades',
    (tester) async {
      await host(tester, preset: FormFactorPreset.desktop);
      toasts.show(const NfToast('Saved'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      expect(
        tester.getTopLeft(find.byKey(const ValueKey('nf.toast'))).dy,
        greaterThan(900 - 32 - 56),
      );
      await tester.pumpAndSettle();
      await hover(tester, find.byKey(const ValueKey('nf.toast')));
      await tester.pump(const Duration(seconds: 5));
      expect(find.text('Saved'), findsOneWidget);
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.moveTo(const Offset(5, 5));
      await tester.pump(const Duration(milliseconds: 1500));
      await tester.pumpAndSettle();
      expect(find.text('Saved'), findsNothing);
      await host(tester, reduceMotion: true);
      toasts.show(const NfToast('Saved'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      expect(card(tester).bottom, 844 - 16);
      await tester.tap(
        find.byKey(const ValueKey('nf.toast')),
      ); // tap the card, never its label (1C Rulings 58 and 109)
      await tester.pumpAndSettle();
      expect(find.text('Saved'), findsNothing);
    },
  );
  testWidgets(
    'title 1 line + message 2 lines, ellipsised, up to 130 %; whole at 200 %, with no overflow',
    (tester) async {
      await host(tester, textScale: 2.0);
      toasts.show(
        const NfToast(
          'Failed to save settings: FormatException: Invalid radix-10 number at position 4',
          title: 'Nimbus',
          kind: NfToastKind.error,
        ),
      );
      await tester.pumpAndSettle();
      expect(
        MediaQuery.textScalerOf(
          tester.element(find.textContaining('Failed to save')),
        ).scale(10),
        closeTo(20, .01),
      ); // the card is at 200 % (1C Ruling 109)
      expect(tester.takeException(), isNull);
      expect(isCut(tester, find.textContaining('Failed to save')), isFalse);
      await host(tester, textScale: 1.3);
      toasts.show(
        const NfToast(
          'Failed to save settings: FormatException: Invalid radix-10 number at position 4',
          title: 'Nimbus',
          kind: NfToastKind.error,
        ),
      );
      await tester.pumpAndSettle();
      expect(
        [
          tester.takeException(),
          tester.widget<Text>(find.text('Nimbus')).maxLines,
          tester.widget<Text>(find.textContaining('Failed to save')).maxLines,
        ],
        [null, 1, 2],
      );
    },
  );
  kitGolden('nf_toast', () => const _ToastSpecimen());
  // info, success, error, extension icon, message only, two lines, with action
  // ---- Beyond the brief: what a toast is and where it goes ----------------

  group('NfToast', () {
    test('it stays 3 s, 4 s as an error and 6 s with an action, unless it says how long', () {
      final undo = NfToastAction(label: 'Undo', onPressed: () {});
      expect(
        [
          const NfToast('m').effectiveDuration,
          const NfToast('m', kind: NfToastKind.success).effectiveDuration,
          const NfToast('m', kind: NfToastKind.error).effectiveDuration,
          NfToast('m', action: undo).effectiveDuration,
          NfToast('m', kind: NfToastKind.error, action: undo).effectiveDuration,
          NfToast(
            'm',
            kind: NfToastKind.error,
            action: undo,
            duration: const Duration(seconds: 1),
          ).effectiveDuration,
          const NfToast('m', duration: Duration(seconds: 9)).effectiveDuration,
        ],
        const [
          Duration(seconds: 3),
          Duration(seconds: 3),
          Duration(seconds: 4),
          Duration(seconds: 6),
          Duration(seconds: 6),
          Duration(seconds: 1),
          Duration(seconds: 9),
        ],
      );
    });
    test(
      'it is info, with no title, action, duration or glyph, until given',
      () {
        const toast = NfToast('m');
        expect(
          [toast.kind, toast.title, toast.action, toast.duration, toast.icon],
          [NfToastKind.info, null, null, null, null],
        );
      },
    );
  });

  // ---- Beyond the brief: the card ------------------------------------------

  group('the card', () {
    testWidgets(
      'its widths, corner, shadow, padding, disc and gap on every device',
      (tester) async {
        const long =
            'A message that is long enough to take every dp the card may have, '
            'and then to wrap onto a second line, and a third';
        for (final (preset, device, min, max, padding)
            in const <
              (
                FormFactorPreset,
                DeviceClass,
                double,
                double,
                EdgeInsetsDirectional,
              )
            >[
              (
                FormFactorPreset.phonePortrait,
                DeviceClass.phone,
                200,
                350,
                EdgeInsetsDirectional.fromSTEB(10, 10, 14, 10),
              ),
              (
                FormFactorPreset.tabletPortrait,
                DeviceClass.tablet,
                240,
                400,
                EdgeInsetsDirectional.fromSTEB(12, 12, 16, 12),
              ),
              (
                FormFactorPreset.desktop,
                DeviceClass.desktop,
                280,
                440,
                EdgeInsetsDirectional.fromSTEB(12, 12, 16, 12),
              ),
              (
                FormFactorPreset.tv,
                DeviceClass.tv,
                240,
                360,
                EdgeInsetsDirectional.fromSTEB(12, 12, 16, 12),
              ),
            ]) {
          final reason = device.name;
          await host(tester, preset: preset);
          toasts.show(const NfToast('Saved'));
          await tester.pumpAndSettle();
          expect(card(tester).width, min, reason: reason);
          final decoration =
              tester.widget<DecoratedBox>(toastCard).decoration
                  as BoxDecoration;
          expect(decoration.color, const Color(0xFF1A1A1A), reason: reason);
          expect(
            decoration.borderRadius,
            BorderRadius.circular(16),
            reason: reason,
          );
          expect(
            decoration.boxShadow,
            NfElevation.forDevice(device).toast,
            reason: reason,
          );
          // The sides only: the rows carry the padding above and below, so that
          // the action's 48 dp target can lie in it (1C Ruling 138).
          expect(
            tester
                .widget<Padding>(find.byKey(const ValueKey('nf.toastPadding')))
                .padding,
            EdgeInsetsDirectional.fromSTEB(padding.start, 0, padding.end, 0),
            reason: reason,
          );
          // A hairline of 1 dp, drawn inside the box: the card is no larger for
          // it (1C Ruling 140).
          expect(
            decoration.border,
            Border.all(color: NfTokens.forDevice(device).colors.hairline),
            reason: reason,
          );
          final disc = find.byKey(const ValueKey('nf.toastDisc'));
          expect(tester.getSize(disc), const Size(32, 32), reason: reason);
          expect(
            (tester.widget<DecoratedBox>(disc).decoration as BoxDecoration)
                .shape,
            BoxShape.circle,
            reason: reason,
          );
          expect(tester.getSize(find.byType(Icon)), const Size(18, 18));
          // The disc is at the start, in the padding, and the text 12 on.
          expect(
            tester.getTopLeft(disc).dx,
            card(tester).left + padding.start,
            reason: reason,
          );
          expect(
            tester.getTopLeft(find.text('Saved')).dx,
            tester.getTopRight(disc).dx + 12,
            reason: reason,
          );
          expect(
            tester.getCenter(disc).dy,
            card(tester).center.dy,
            reason: reason,
          );
          expect(
            card(tester).height,
            32 + padding.top + padding.bottom,
            reason: reason,
          );
          await host(tester, preset: preset);
          toasts.show(const NfToast(long));
          await tester.pumpAndSettle();
          expect(card(tester).width, max, reason: reason);
        }
      },
    );
    testWidgets('right to left mirrors the card: the disc at the right', (
      tester,
    ) async {
      await host(tester, direction: TextDirection.rtl);
      toasts.show(const NfToast('Saved'));
      await tester.pumpAndSettle();
      final disc = find.byKey(const ValueKey('nf.toastDisc'));
      expect(tester.getTopRight(disc).dx, card(tester).right - 10);
      expect(
        tester.getTopRight(find.text('Saved')).dx,
        tester.getTopLeft(disc).dx - 12,
      );
    });
    testWidgets(
      'each kind has its disc and glyph, and a toast may bring its own glyph',
      (tester) async {
        final c = NfTokens.forDevice(DeviceClass.phone).colors;
        Future<(Color?, Icon)> shown(NfToast toast) async {
          await host(tester);
          toasts.show(toast);
          await tester.pumpAndSettle();
          final disc = find.byKey(const ValueKey('nf.toastDisc'));
          return (
            surfaceColor(tester, disc),
            tester.widget<Icon>(
              find.descendant(of: disc, matching: find.byType(Icon)),
            ),
          );
        }

        for (final (kind, fill, glyph, icon)
            in <(NfToastKind, Color, Color, IconData)>[
              (NfToastKind.info, c.surface4, c.text1, NfIcons.info),
              (NfToastKind.success, c.successTint, c.success, NfIcons.check),
              (NfToastKind.error, c.dangerTonal, c.dangerText, NfIcons.alert),
            ]) {
          final (disc, mark) = await shown(NfToast('m', kind: kind));
          expect(disc, fill, reason: kind.name);
          expect([mark.icon, mark.color, mark.size], [icon, glyph, 18.0]);
        }
        final (disc, mark) = await shown(
          const NfToast('m', kind: NfToastKind.error, icon: NfIcons.puzzle),
        );
        expect(disc, c.dangerTonal);
        expect([mark.icon, mark.color], [NfIcons.puzzle, c.dangerText]);
      },
    );
    testWidgets(
      'the title is one line of the label at 600, the message two lines at 400 in text-2; alone, the message is 500 in text-1; a TV uses titleM',
      (tester) async {
        for (final (preset, device) in <(FormFactorPreset, DeviceClass)>[
          (FormFactorPreset.phonePortrait, DeviceClass.phone),
          (FormFactorPreset.desktop, DeviceClass.desktop),
          (FormFactorPreset.tv, DeviceClass.tv),
        ]) {
          final tokens = NfTokens.forDevice(device);
          final c = tokens.colors;
          final TextStyle base = device == DeviceClass.tv
              ? NfType.forDevice(device).titleM
              : NfType.forDevice(device).label;
          await host(tester, preset: preset);
          toasts.show(const NfToast('Cache cleared', title: 'Storage'));
          await tester.pumpAndSettle();
          final title = tester.widget<Text>(find.text('Storage'));
          final message = tester.widget<Text>(find.text('Cache cleared'));
          final reason = device.name;
          expect(
            title.style,
            base.copyWith(color: c.text1, fontWeight: FontWeight.w600),
            reason: reason,
          );
          expect(
            [title.maxLines, title.overflow],
            [1, TextOverflow.ellipsis],
            reason: reason,
          );
          expect(
            message.style,
            base.copyWith(color: c.text2, fontWeight: FontWeight.w400),
            reason: reason,
          );
          expect(
            [message.maxLines, message.overflow],
            [2, TextOverflow.ellipsis],
            reason: reason,
          );
          // 2 dp between the title and the message (1C Ruling 140).
          expect(
            tester.getTopLeft(find.text('Cache cleared')).dy -
                tester.getBottomLeft(find.text('Storage')).dy,
            2.0,
            reason: reason,
          );
          // The ramp's sizes, so a TV's is 15 and not the label's 11.
          expect(
            [title.style!.fontSize, title.style!.height],
            device == DeviceClass.tv
                ? [15.0, 20 / 15]
                : device == DeviceClass.phone
                ? [13.0, 18 / 13]
                : [14.0, 20 / 14],
            reason: reason,
          );
          for (final toast in const [
            NfToast('Saved'),
            NfToast('Saved', title: ''),
          ]) {
            await host(tester, preset: preset);
            toasts.show(toast);
            await tester.pumpAndSettle();
            expect(find.byType(Text), findsOneWidget, reason: reason);
            expect(
              tester.widget<Text>(find.text('Saved')).style,
              base.copyWith(color: c.text1, fontWeight: FontWeight.w500),
              reason: '$reason, title: ${toast.title}',
            );
          }
        }
      },
    );
    testWidgets(
      'the action is a text button of size S that runs once and dismisses the toast; a tap on the card beside it runs nothing',
      (tester) async {
        for (final preset in [
          FormFactorPreset.phonePortrait,
          FormFactorPreset.tabletPortrait,
          FormFactorPreset.desktop,
        ]) {
          var pressed = 0;
          final undo = NfToastAction(label: 'Undo', onPressed: () => pressed++);
          await host(tester, preset: preset);
          toasts.show(NfToast('Download removed', action: undo));
          await tester.pumpAndSettle();
          final button = tester.widget<NfButton>(find.byType(NfButton));
          expect(
            [button.label, button.style, button.size],
            ['Undo', NfButtonStyle.text, NfButtonSize.s],
            reason: preset.name,
          );
          // Beside the action, on the card's own padding.
          await tester.tapAt(card(tester).centerLeft + const Offset(4, 0));
          expect([pressed, toasts.current], [0, null], reason: preset.name);
          await tester.pumpAndSettle();
          await host(tester, preset: preset);
          toasts.show(NfToast('Download removed', action: undo));
          await tester.pumpAndSettle();
          await tester.tap(find.byType(NfButton));
          expect([pressed, toasts.current], [1, null], reason: preset.name);
          await tester.pumpAndSettle();
          expect(find.byType(NfToastCard), findsNothing, reason: preset.name);
          expect(pressed, 1, reason: preset.name);
        }
      },
    );
    testWidgets(
      'at 200 % a title, a long message and an action fit every device, and a TV keeps its own size',
      (tester) async {
        for (final preset in [
          FormFactorPreset.phonePortrait,
          FormFactorPreset.tabletPortrait,
          FormFactorPreset.desktop,
          FormFactorPreset.tv,
        ]) {
          await host(tester, preset: preset, textScale: 2.0);
          toasts.show(
            NfToast(
              'Failed to save settings: FormatException: Invalid radix-10 number at position 4',
              title: 'Nimbus, a title that is long enough to need an ellipsis at any size',
              kind: NfToastKind.error,
              action: NfToastAction(label: 'Retry', onPressed: () {}),
            ),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull, reason: preset.name);
          expect(
            MediaQuery.textScalerOf(
              tester.element(find.textContaining('Failed to save')),
            ).scale(10),
            closeTo(preset == FormFactorPreset.tv ? 10 : 20, .01),
            reason: preset.name,
          );
          final title = tester.widget<Text>(find.textContaining('Nimbus'));
          final lines = preset == FormFactorPreset.tv ? 1 : 2;
          expect(title.maxLines, lines, reason: preset.name);
          expect(
            tester.getSize(find.textContaining('Nimbus')).height,
            lessThanOrEqualTo(
              title.style!.fontSize! * 2 * title.style!.height! * lines,
            ),
            reason: '${preset.name}: the title is no more than its lines',
          );
        }
      },
    );
    testWidgets(
      'a long action label is cut and never pushes the text out of the card',
      (tester) async {
        await host(tester, textScale: 1.3);
        toasts.show(
          NfToast(
            'Download removed',
            title: 'Storage',
            action: NfToastAction(
              label: 'Open the downloads and then go through every file one by one',
              onPressed: () {},
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(card(tester).width, 350);
        expect(
          tester.getSize(find.byType(NfButton)).width,
          lessThanOrEqualTo(175),
        );
      },
    );
  });

  group('in large text, from 150 % on', () {
    const words = 'The app closed unexpectedly the last time it ran';
    final share = NfToastAction(label: 'Share report', onPressed: () {});

    /// The action as it is drawn.
    Rect drawn(WidgetTester tester) => tester.getRect(
      find.descendant(
        of: find.byType(NfButton),
        matching: find.byKey(const ValueKey('nf.surface')),
      ),
    );

    testWidgets(
      'the message is whole, and the action lies below it where both do not fit side by side',
      (tester) async {
        for (final (preset, end) in <(FormFactorPreset, double)>[
          (FormFactorPreset.phonePortrait, 14),
          (FormFactorPreset.phoneLandscape, 14),
          (FormFactorPreset.tabletPortrait, 16),
          (FormFactorPreset.desktop, 16),
        ]) {
          for (final direction in TextDirection.values) {
            for (final (scale, message) in [
              for (final scale in const [1.5, 2.0])
                for (final message in const [words, 'Download was removed'])
                  (scale, message),
            ]) {
              final reason =
                  '${preset.name} ${direction.name} at $scale: "$message"';
              await host(
                tester,
                preset: preset,
                direction: direction,
                textScale: scale,
              );
              toasts.show(NfToast(message, title: 'Nimbus', action: share));
              await tester.pumpAndSettle();
              expect(tester.takeException(), isNull, reason: reason);
              final surface = drawn(tester), box = card(tester);
              expect(
                [
                  isCut(tester, find.text(message)),
                  isCut(tester, find.text('Nimbus')),
                  isCut(tester, find.text('Share report')),
                ],
                [false, false, false],
                reason: reason,
              );
              expect(
                surface.top,
                greaterThanOrEqualTo(
                  tester.getRect(find.text(message)).bottom + 8,
                ),
                reason: reason,
              );
              // The disc stays at the card's start, and the text beside it.
              final disc = tester.getRect(
                find.byKey(const ValueKey('nf.toastDisc')),
              );
              final text = tester.getRect(find.text(message));
              expect(
                direction == TextDirection.ltr
                    ? [disc.left - box.left, text.left - disc.right]
                    : [box.right - disc.right, disc.left - text.right],
                [end - 4, 12],
                reason: reason,
              );
              // At the end of the card, 8 dp into its padding, as beside the
              // text, and as far from the card's lower edge.
              expect(
                [
                  direction == TextDirection.ltr
                      ? box.right - surface.right
                      : surface.left - box.left,
                  box.bottom - surface.bottom,
                ],
                [end - 8, greaterThanOrEqualTo(6)],
                reason: reason,
              );
              expect(
                Offset.zero &
                    tester.view.physicalSize / tester.view.devicePixelRatio,
                predicate<Rect>(
                  (window) => window.expandToInclude(box) == window,
                  'holds the card, $box',
                ),
                reason: reason,
              );
            }
          }
        }
      },
    );
    testWidgets(
      'both stay side by side where they fit, the action at the end of the card',
      (tester) async {
        for (final (preset, end) in <(FormFactorPreset, double)>[
          (FormFactorPreset.phonePortrait, 14),
          (FormFactorPreset.tabletPortrait, 16),
          (FormFactorPreset.desktop, 16),
        ]) {
          for (final direction in TextDirection.values) {
            for (final scale in const [1.5, 2.0]) {
              final reason = '${preset.name} ${direction.name} at $scale';
              await host(
                tester,
                preset: preset,
                direction: direction,
                textScale: scale,
              );
              toasts.show(
                NfToast(
                  'Saved',
                  action: NfToastAction(label: 'Undo', onPressed: () {}),
                ),
              );
              await tester.pumpAndSettle();
              final surface = drawn(tester), box = card(tester);
              expect(
                [
                  surface.center.dy,
                  direction == TextDirection.ltr
                      ? box.right - surface.right
                      : surface.left - box.left,
                ],
                [
                  moreOrLessEquals(
                    tester.getRect(find.text('Saved')).center.dy,
                    epsilon: 1,
                  ),
                  end - 8,
                ],
                reason: reason,
              );
              expect(box.width, lessThan(330), reason: '$reason: it hugs');
            }
          }
        }
      },
    );
    testWidgets(
      'nothing moves up to 130 %: two lines, and the action beside them',
      (tester) async {
        for (final scale in const [1.0, 1.15, 1.3]) {
          await host(tester, textScale: scale);
          toasts.show(NfToast('$words, and so did it before', action: share));
          await tester.pumpAndSettle();
          final text = tester.getRect(find.textContaining(words));
          expect(
            [
              tester.widget<Text>(find.textContaining(words)).maxLines,
              drawn(tester).center.dy,
              drawn(tester).left - text.right,
            ],
            [2, moreOrLessEquals(text.center.dy, epsilon: 1), 16],
            reason: '$scale',
          );
        }
      },
    );
    testWidgets(
      'it has as many lines as fit over what owns the lower edge, two at the least',
      (tester) async {
        const report =
            'The app closed unexpectedly the last time it ran, and what it '
            'wrote down until then can help to find out why. Nothing leaves '
            'this device by itself.';
        for (final (preset, part, whole) in const [
          (FormFactorPreset.phonePortrait, 0.5, true),
          (FormFactorPreset.phoneLandscape, 0.5, false),
          (FormFactorPreset.tabletPortrait, 0.5, true),
          (FormFactorPreset.desktopNarrow, 0.6, false),
        ]) {
          final height = preset.logicalSize.height, taken = height * part;
          final reason = '${preset.name}, $part of it taken';
          await host(
            tester,
            preset: preset,
            textScale: 2,
            child: NfToastClearance(
              bottom: taken,
              child: const SizedBox.expand(),
            ),
          );
          toasts.show(NfToast(report, action: share));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull, reason: reason);
          final box = card(tester);
          expect(box.bottom, lessThanOrEqualTo(height - taken), reason: reason);
          expect(box.top, greaterThanOrEqualTo(0), reason: reason);
          expect(drawn(tester).bottom, lessThan(box.bottom), reason: reason);
          final text = find.text(report);
          expect(isCut(tester, text), !whole, reason: reason);
          expect(
            tester.widget<Text>(text).maxLines,
            greaterThanOrEqualTo(2),
            reason: reason,
          );
        }
      },
    );
    testWidgets('with a title too it keeps clear of a sheet and of a keyboard '
        'that come while it is up, and is as high as before once they went', (
      tester,
    ) async {
      final taken = ValueNotifier(0.0);
      addTearDown(taken.dispose);
      addTearDown(tester.view.resetViewInsets);
      await host(
        tester,
        preset: FormFactorPreset.phoneLandscape,
        textScale: 2,
        child: ValueListenableBuilder(
          valueListenable: taken,
          builder: (_, bottom, child) =>
              NfToastClearance(bottom: bottom, child: child!),
          child: const SizedBox.expand(),
        ),
      );
      const report =
          'The app closed unexpectedly the last time it ran, and what it wrote '
          'down until then can help to find out why.';
      toasts.show(NfToast(report, title: 'Storage', action: share));
      await tester.pumpAndSettle();
      final before = card(tester).height;
      taken.value = 195;
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(card(tester).bottom, lessThanOrEqualTo(390 - 195));
      taken.value = 0;
      await tester.pumpAndSettle();
      expect(card(tester).height, before);
      tester.view.viewInsets = FakeViewPadding(
        bottom: 175 * tester.view.devicePixelRatio,
      );
      await tester.pumpAndSettle();
      expect(card(tester).bottom, lessThanOrEqualTo(390 - 175));
    });
    testWidgets(
      'where there is no room it has a line of its title, two of its message '
      'and the action, whole',
      (tester) async {
        final message = '$words, ' * 4, title = 'Nimbus closed, ' * 4;
        await host(
          tester,
          preset: FormFactorPreset.phoneLandscape,
          textScale: 2,
          child: const NfToastClearance(bottom: 273, child: SizedBox.expand()),
        );
        toasts.show(NfToast(message, title: title, action: share));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(
          [
            for (final words in [title, message])
              tester.widget<Text>(find.text(words)).maxLines,
          ],
          [1, 2],
        );
        expect(drawn(tester).bottom, lessThan(card(tester).bottom));
      },
    );
    testWidgets('a message with line breaks is whole', (tester) async {
      await host(tester, textScale: 2);
      toasts.show(const NfToast('One\nTwo\nThree'));
      await tester.pumpAndSettle();
      expect(isCut(tester, find.text('One\nTwo\nThree')), isFalse);
    });
    testWidgets(
      'whoever has two places for a card knows how high it gets, over '
      'a film too',
      (tester) async {
        for (final preset in const [
          FormFactorPreset.phonePortrait,
          FormFactorPreset.phoneLandscape,
          FormFactorPreset.tabletPortrait,
          FormFactorPreset.desktopNarrow,
        ]) {
          for (final (scale, said) in [
            (1.0, 'Saved'),
            (1.0, words),
            (2.0, 'Saved'),
            (2.0, '$words, and so did it before'),
          ]) {
            toasts = NfToastController();
            addTearDown(toasts.dispose);
            await pumpKit(
              tester,
              NfFlatOverlays(
                child: NfToastHost(
                  suppressed: suppressed,
                  controller: toasts,
                  child: const SizedBox.expand(),
                ),
              ),
              preset: preset,
              textScale: scale,
            );
            final toast = NfToast(said);
            toasts.show(toast);
            await tester.pumpAndSettle();
            final reason = '${preset.name} at $scale: $said';
            expect(isCut(tester, find.text(said)), isFalse, reason: reason);
            expect(
              NfToastPlacement.heightOf(
                tester.element(find.text(said)),
                toast,
                width: preset.logicalSize.width,
              ),
              closeTo(card(tester).height, 0.5),
              reason: reason,
            );
          }
        }
      },
    );
    testWidgets(
      'a message with no end takes a part of the window, and then an ellipsis',
      (tester) async {
        final endless = 'A server said this about it. ' * 60;
        for (final preset in const [
          FormFactorPreset.phonePortrait,
          FormFactorPreset.phoneLandscape,
          FormFactorPreset.tabletPortrait,
          FormFactorPreset.desktopNarrow,
        ]) {
          for (final scale in const [1.5, 2.0]) {
            final reason = '${preset.name} at $scale';
            await host(tester, preset: preset, textScale: scale);
            toasts.show(NfToast(endless, title: endless, action: share));
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull, reason: reason);
            final box = card(tester);
            expect(
              [box.top, box.bottom],
              [
                greaterThanOrEqualTo(0),
                lessThanOrEqualTo(preset.logicalSize.height),
              ],
              reason: reason,
            );
            expect(drawn(tester).bottom, lessThan(box.bottom), reason: reason);
            for (final text in tester.widgetList<Text>(find.text(endless))) {
              expect(
                [text.maxLines, text.overflow],
                [greaterThanOrEqualTo(2), TextOverflow.ellipsis],
                reason: reason,
              );
            }
          }
        }
      },
    );
  });

  group('the card, to the dp (1C Rulings 138 and 140)', () {
    const long =
        'A message that is long enough to take two lines of any toast, and a '
        'little more besides';

    testWidgets(
      'a toast is as high as the board draws it, with a message alone or with an action, and each line adds its own',
      (tester) async {
        for (final (preset, alone, titled, twoLines)
            in <(FormFactorPreset, double, double, double)>[
              (FormFactorPreset.phonePortrait, 52, 58, 76),
              (FormFactorPreset.tabletPortrait, 56, 66, 86),
              (FormFactorPreset.desktop, 56, 66, 86),
              (FormFactorPreset.tv, 56, 66, 86),
            ]) {
          Future<double> heightOf(NfToast toast) async {
            await host(tester, preset: preset);
            toasts.show(toast);
            await tester.pumpAndSettle();
            return card(tester).height;
          }

          final reason = preset.name;
          expect(await heightOf(const NfToast('Saved')), alone, reason: reason);
          expect(
            await heightOf(
              NfToast(
                'Saved',
                action: NfToastAction(label: 'Undo', onPressed: () {}),
              ),
            ),
            alone,
            reason: '$reason: with an action, which a TV drops',
          );
          expect(
            await heightOf(const NfToast('Saved', title: 'Storage')),
            titled,
            reason: reason,
          );
          expect(
            await heightOf(const NfToast(long, title: 'Storage')),
            twoLines,
            reason: reason,
          );
        }
      },
    );
    testWidgets(
      'the action is drawn as the board draws it: 32 high, 12 dp at each side of its label, 16 dp after the text and 8 dp into the padding at the end',
      (tester) async {
        for (final (preset, target, end)
            in <(FormFactorPreset, double, double)>[
              (FormFactorPreset.phonePortrait, 48, 14),
              (FormFactorPreset.tabletPortrait, 48, 16),
              (FormFactorPreset.desktop, 32, 16),
            ]) {
          for (final (direction, message) in <(TextDirection, String)>[
            for (final d in TextDirection.values) ...[(d, 'Saved'), (d, long)],
          ]) {
            await host(tester, preset: preset, direction: direction);
            toasts.show(
              NfToast(
                message,
                action: NfToastAction(label: 'Undo', onPressed: () {}),
              ),
            );
            await tester.pumpAndSettle();
            final ltr = direction == TextDirection.ltr;
            final reason = '${preset.name} ${direction.name}: "$message"';
            final button = tester.getRect(find.byType(NfButton));
            final surface = tester.getRect(
              find.descendant(
                of: find.byType(NfButton),
                matching: find.byKey(const ValueKey('nf.surface')),
              ),
            );
            expect(surface.height, 32, reason: reason);
            expect(
              tester
                  .widget<Padding>(
                    find.descendant(
                      of: find.byType(NfButton),
                      matching: find.byKey(const ValueKey('nf.padding')),
                    ),
                  )
                  .padding,
              const EdgeInsetsDirectional.symmetric(horizontal: 12),
              reason: reason,
            );
            expect(button.height, target, reason: reason);
            // The action is at the end of the card, 8 dp into its padding,
            // however short the text.
            expect(
              ltr
                  ? card(tester).right - surface.right
                  : surface.left - card(tester).left,
              end - 8,
              reason: reason,
            );
            if (message == long) {
              // 12 dp of gap and 4 more.
              final text = tester.getRect(find.text(long));
              expect(
                ltr ? surface.left - text.right : text.left - surface.right,
                16,
                reason: reason,
              );
            }
          }
        }
      },
    );
    testWidgets(
      'the 48 dp target of the action lies in the padding of the card: a tap in it presses the action, and one just outside it is the card\'s',
      (tester) async {
        for (final preset in [
          FormFactorPreset.phonePortrait,
          FormFactorPreset.tabletPortrait,
        ]) {
          for (final (offset, pressedAfter) in const <(double, int)>[
            (-1, 0),
            (1, 1),
          ]) {
            var pressed = 0;
            await host(tester, preset: preset);
            toasts.show(
              NfToast(
                'Download removed',
                duration: const Duration(minutes: 1),
                action: NfToastAction(
                  label: 'Undo',
                  onPressed: () => pressed++,
                ),
              ),
            );
            await tester.pumpAndSettle();
            final target = tester.getRect(find.byType(NfButton));
            final box = card(tester);
            final reason = '${preset.name} at $offset';
            // 52 and 56 are the heights of a toast with none: the target fits.
            expect(target.height, 48, reason: reason);
            expect(
              box.height,
              preset == FormFactorPreset.phonePortrait ? 52 : 56,
              reason: reason,
            );
            expect(
              [target.top - box.top, box.bottom - target.bottom],
              [(box.height - 48) / 2, (box.height - 48) / 2],
              reason: reason,
            );
            await tester.tapAt(Offset(target.center.dx, target.top + offset));
            expect(pressed, pressedAfter, reason: reason);
            // Either way the toast is over: the action dismisses it, and so
            // does a tap on the card.
            expect(toasts.current, isNull, reason: reason);
          }
        }
      },
    );
  });

  // ---- Beyond the brief: semantics, focus and pointers ---------------------

  group('semantics, focus and pointers', () {
    testWidgets(
      'a screen reader gets one live region from the first frame, and the action as a button after it',
      (tester) async {
        final handle = tester.ensureSemantics();
        await host(tester);
        toasts.show(
          NfToast(
            'Download removed',
            title: 'Storage',
            action: NfToastAction(label: 'Undo', onPressed: () {}),
          ),
        );
        await tester.pump();
        // The announcement does not wait for the fade, and neither does the
        // action that goes with it (1C Ruling 141).
        expect(labels(tester), ['Storage, Download removed', 'Undo']);
        await tester.pumpAndSettle();
        expect(labels(tester), ['Storage, Download removed', 'Undo']);
        final nodes = tester.semantics
            .simulatedAccessibilityTraversal()
            .toList();
        final status = nodes[0].getSemanticsData();
        final undo = nodes[1].getSemanticsData();
        expect(
          [
            status.flagsCollection.isLiveRegion,
            status.flagsCollection.isButton,
            status.hasAction(SemanticsAction.tap),
          ],
          [true, false, false],
        );
        expect(
          [undo.flagsCollection.isButton, undo.hasAction(SemanticsAction.tap)],
          [true, true],
        );
        handle.dispose();
      },
    );
    testWidgets(
      'with no title the live region is the message alone, and a TV has no action to read',
      (tester) async {
        final handle = tester.ensureSemantics();
        await host(tester, preset: FormFactorPreset.desktop);
        toasts.show(const NfToast('Saved'));
        await tester.pumpAndSettle();
        expect(labels(tester), ['Saved']);
        await host(tester, preset: FormFactorPreset.tv);
        toasts.show(
          NfToast(
            'Download started',
            title: 'Storage',
            action: NfToastAction(label: 'Undo', onPressed: () {}),
          ),
        );
        await tester.pumpAndSettle();
        expect(labels(tester), ['Storage, Download started']);
        handle.dispose();
      },
    );
    testWidgets(
      'the card takes no focus: nothing under it can be focused, and the keys leave focus where it is',
      (tester) async {
        await host(
          tester,
          preset: FormFactorPreset.desktop,
          child: Align(
            alignment: AlignmentDirectional.topStart,
            child: NfButton(
              label: 'Open',
              stopId: 'open',
              autofocus: true,
              onPressed: () {},
            ),
          ),
        );
        toasts.show(
          NfToast(
            'Download removed',
            action: NfToastAction(label: 'Undo', onPressed: () {}),
          ),
        );
        await tester.pumpAndSettle();
        final opener = FocusManager.instance.primaryFocus;
        expect(opener, isNotNull);
        expect(
          find.ancestor(of: toastCard, matching: find.byType(ExcludeFocus)),
          findsOneWidget,
        );
        final under = [
          for (final node in FocusManager.instance.rootScope.descendants)
            if (node.context?.findAncestorWidgetOfExactType<NfToastCard>() !=
                null)
              node,
        ];
        // The action's ink well has a node, and it cannot take focus.
        expect(under, isNotEmpty);
        expect([
          for (final n in under) n.canRequestFocus,
        ], everyElement(isFalse));
        for (final key in [
          LogicalKeyboardKey.tab,
          LogicalKeyboardKey.arrowRight,
          LogicalKeyboardKey.arrowDown,
          LogicalKeyboardKey.arrowLeft,
          LogicalKeyboardKey.arrowUp,
          LogicalKeyboardKey.tab,
        ]) {
          await tester.sendKeyEvent(key);
          await tester.pump();
          expect(
            FocusManager.instance.primaryFocus?.context
                ?.findAncestorWidgetOfExactType<NfToastCard>(),
            isNull,
            reason: key.keyLabel,
          );
        }
        expect(FocusManager.instance.primaryFocus, same(opener));
      },
    );
    testWidgets(
      'the layer takes no pointer but on the card: everything round it stays live',
      (tester) async {
        var taps = 0;
        await host(
          tester,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => taps++,
            child: const SizedBox.expand(),
          ),
        );
        toasts.show(const NfToast('Saved'));
        await tester.pumpAndSettle();
        await tester.tapAt(const Offset(20, 20));
        expect(taps, 1);
        // Just outside the card's corner, where its shadow is.
        await tester.tapAt(card(tester).topLeft - const Offset(5, 5));
        expect(taps, 2);
        expect(toasts.current, isNotNull);
        await tester.tap(toastCard);
        expect([taps, toasts.current], [2, null]);
      },
    );
    testWidgets('the card shows the hand over it', (tester) async {
      await host(tester, preset: FormFactorPreset.desktop);
      toasts.show(const NfToast('Saved'));
      await tester.pumpAndSettle();
      await hover(tester, toastCard);
      expect(
        tester.binding.mouseTracker.debugDeviceActiveCursor(1),
        SystemMouseCursors.click,
      );
    });
    testWidgets(
      'a card reports the pointer, and lets go of it when it is taken away',
      (tester) async {
        final pointers = <bool>[];
        final shown = ValueNotifier(true);
        addTearDown(shown.dispose);
        await pumpKit(
          tester,
          Center(
            child: ValueListenableBuilder<bool>(
              valueListenable: shown,
              builder: (context, on, _) => on
                  ? NfToastCard(
                      toast: const NfToast('Saved'),
                      onPointer: pointers.add,
                    )
                  : const SizedBox.shrink(),
            ),
          ),
          preset: FormFactorPreset.desktop,
        );
        await tester.pumpAndSettle();
        await hover(tester, toastCard);
        expect(pointers, [true]);
        final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
        await mouse.moveTo(const Offset(5, 5));
        await tester.pump();
        expect(pointers, [true, false]);
        await hover(tester, toastCard);
        expect(pointers, [true, false, true]);
        // Taken away with the pointer over it: no exit comes, so the card says so.
        shown.value = false;
        await tester.pump();
        expect(pointers, [true, false, true, false]);
      },
    );
    testWidgets(
      'a card that is leaving takes no tap and no pointer, and says when it has gone',
      (tester) async {
        var taps = 0, gone = 0;
        final pointers = <bool>[];
        final leaving = ValueNotifier(false);
        addTearDown(leaving.dispose);
        await pumpKit(
          tester,
          Center(
            child: ValueListenableBuilder<bool>(
              valueListenable: leaving,
              builder: (context, out, _) => NfToastCard(
                toast: const NfToast('Saved'),
                leaving: out,
                onDismiss: () => taps++,
                onPointer: pointers.add,
                onGone: () => gone++,
              ),
            ),
          ),
          preset: FormFactorPreset.desktop,
        );
        await tester.pumpAndSettle();
        await hover(tester, toastCard);
        await tester.tap(toastCard);
        expect(
          [taps, pointers, gone],
          [
            1,
            [true],
            0,
          ],
        );
        leaving.value = true;
        await tester.pump();
        // The pointer is over a card that no longer takes it, so it has left it.
        expect(pointers, [true, false]);
        await tester.tap(toastCard, warnIfMissed: false);
        expect(taps, 1);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 119));
        expect(gone, 0);
        // A controller is done strictly after its time.
        await tester.pump(const Duration(milliseconds: 2));
        expect(gone, 1);
        await tester.pumpAndSettle();
        expect(gone, 1);
      },
    );
  });

  // ---- Beyond the brief: motion --------------------------------------------

  group('motion', () {
    const motion = NfMotion();
    testWidgets(
      'it enters over 400 ms: a fade on the enter curve and a rise of 12 dp that ends with it',
      (tester) async {
        await host(tester, preset: FormFactorPreset.desktop);
        toasts.show(const NfToast('Saved'));
        await pumpEntry(tester);
        expect(fade(tester), 0.0);
        final fades = <int, double>{};
        final tops = <int, double>{};
        var at = 0;
        for (final step in [50, 100, 100, 150]) {
          await tester.pump(Duration(milliseconds: step));
          at += step;
          fades[at] = fade(tester);
          tops[at] = card(tester).top;
        }
        await tester.pumpAndSettle();
        final rest = card(tester).top;
        expect(rest, 900 - 32 - 56);
        for (final ms in [50, 150, 250]) {
          final eased = motion.enterCurve.transform(ms / 400);
          expect(fades[ms], closeTo(eased, 1e-9), reason: '$ms ms');
          expect(
            tops[ms]! - rest,
            closeTo(12 * (1 - eased), 1e-9),
            reason: '$ms ms',
          );
        }
        expect([fades[400], tops[400]! - rest], [1.0, 0.0]);
      },
    );
    testWidgets(
      'it leaves over 120 ms with a fade on the exit curve, and stays where it is',
      (tester) async {
        await host(tester, preset: FormFactorPreset.desktop);
        toasts.show(const NfToast('Saved'));
        await tester.pumpAndSettle();
        final rest = card(tester).top;
        toasts.dismissCurrent();
        await pumpEntry(tester);
        expect(fade(tester), 1.0);
        await tester.pump(const Duration(milliseconds: 60));
        expect(
          fade(tester),
          closeTo(1 - motion.exitCurve.transform(0.5), 1e-9),
        );
        expect(card(tester).top, rest);
        await tester.pump(const Duration(milliseconds: 59));
        expect(find.byType(NfToastCard), findsOneWidget);
        expect(card(tester).top, rest);
        // A controller is done strictly after its time.
        await tester.pump(const Duration(milliseconds: 2));
        expect(find.byType(NfToastCard), findsNothing);
      },
    );
    testWidgets(
      'a toast dismissed in the middle of its entrance leaves from where it is: it does not jump or sink',
      (tester) async {
        await host(tester, preset: FormFactorPreset.desktop);
        toasts.show(const NfToast('Saved'));
        await pumpEntry(tester);
        await tester.pump(const Duration(milliseconds: 100));
        final from = fade(tester);
        final top = card(tester).top;
        expect(from, inExclusiveRange(0.5, 0.95));
        expect(top, greaterThan(812));
        toasts.dismissCurrent();
        await tester.pump();
        expect(fade(tester), closeTo(from, 1e-9));
        expect(card(tester).top, top);
        await tester.pump();
        expect(fade(tester), closeTo(from, 1e-9));
        // A quarter of the way in, so a quarter of the 120 ms: 30 ms. Half of
        // that is 15 ms, and it is half way out along the exit curve.
        await tester.pump(const Duration(milliseconds: 15));
        expect(
          fade(tester),
          closeTo(from * (1 - motion.exitCurve.transform(0.5)), 1e-9),
        );
        expect(card(tester).top, top);
        await tester.pump(const Duration(milliseconds: 16));
        expect(find.byType(NfToastCard), findsNothing);
      },
    );
    testWidgets(
      'Reduce Motion: the card only fades, over the same times, and never moves',
      (tester) async {
        await host(
          tester,
          preset: FormFactorPreset.desktop,
          reduceMotion: true,
        );
        toasts.show(const NfToast('Saved'));
        await pumpEntry(tester);
        var at = 0;
        for (final step in [50, 100, 100]) {
          await tester.pump(Duration(milliseconds: step));
          at += step;
          // Not squeezed into a frame, as a controller of the default
          // behavior would be: 50 ms in, the fade is half way.
          expect(
            fade(tester),
            closeTo(motion.enterCurve.transform(at / 400), 1e-9),
            reason: '$at ms',
          );
          expect(card(tester).top, 900 - 32 - 56, reason: '$at ms');
        }
        expect(
          find.descendant(
            of: find.byType(NfToastHost),
            matching: find.byType(SlideTransition),
          ),
          findsNothing,
        );
        expect(
          find.descendant(
            of: find.byType(NfToastHost),
            matching: find.byType(ScaleTransition),
          ),
          findsNothing,
        );
        await tester.pump(const Duration(milliseconds: 150));
        expect(fade(tester), 1.0);
        toasts.dismissCurrent();
        await pumpEntry(tester);
        await tester.pump(const Duration(milliseconds: 60));
        expect(
          fade(tester),
          closeTo(1 - motion.exitCurve.transform(0.5), 1e-9),
        );
        expect(card(tester).top, 900 - 32 - 56);
      },
    );
    testWidgets(
      'Reduce Motion leaves the tree the same, so turning it on or off with a toast showing loses no state',
      (tester) async {
        Future<List<Type>> shape({required bool reduced}) async {
          await host(
            tester,
            preset: FormFactorPreset.desktop,
            reduceMotion: reduced,
            child: const SizedBox.expand(),
          );
          toasts.show(
            NfToast(
              'Saved',
              title: 'Storage',
              action: NfToastAction(label: 'Undo', onPressed: () {}),
            ),
          );
          await tester.pumpAndSettle();
          final types = <Type>[];
          void visit(Element element) {
            types.add(element.widget.runtimeType);
            element.visitChildren(visit);
          }

          visit(tester.element(find.byType(NfToastHost)));
          return types;
        }

        final still = await shape(reduced: true);
        final moving = await shape(reduced: false);
        expect(still, moving);
        expect(still.length, greaterThan(30));

        await host(tester, preset: FormFactorPreset.desktop);
        toasts.show(const NfToast('Saved'));
        await pumpEntry(tester);
        await tester.pump(const Duration(milliseconds: 100));
        final state = tester.state(find.byType(NfToastCard));
        final before = fade(tester);
        final raised = card(tester).top;
        expect(raised, greaterThan(812));
        setReduceMotion(tester, true);
        await tester.pump();
        // The fade carries on where it was, and the rise is not there.
        expect(tester.state(find.byType(NfToastCard)), same(state));
        expect(fade(tester), closeTo(before, 1e-9));
        expect(card(tester).top, 812);
        await tester.pump(const Duration(milliseconds: 100));
        expect(fade(tester), closeTo(motion.enterCurve.transform(0.5), 1e-9));
        setReduceMotion(tester, false);
        await tester.pump();
        expect(tester.state(find.byType(NfToastCard)), same(state));
        expect(fade(tester), closeTo(motion.enterCurve.transform(0.5), 1e-9));
      },
    );
  });

  group('a toast rises from where it is anchored (1C Ruling 140)', () {
    const motion = NfMotion();
    final eased = motion.enterCurve.transform(100 / 400);

    testWidgets('at the bottom it rises from below its place', (tester) async {
      await host(tester, preset: FormFactorPreset.desktop);
      toasts.show(const NfToast('Saved'));
      await pumpEntry(tester);
      await tester.pump(const Duration(milliseconds: 100));
      expect(
        card(tester).top - (900 - 32 - 56),
        closeTo(12 * (1 - eased), 1e-9),
      );
    });
    testWidgets('flipped to the top of a TV it descends from above its place', (
      tester,
    ) async {
      await host(
        tester,
        preset: FormFactorPreset.tv,
        child: Align(
          alignment: AlignmentDirectional.bottomEnd,
          child: NfButton(label: 'Retry', onPressed: () {}, autofocus: true),
        ),
      );
      toasts.show(const NfToast('Saved'));
      await pumpEntry(tester);
      await tester.pump(const Duration(milliseconds: 100));
      expect(card(tester).top - 28, closeTo(-12 * (1 - eased), 1e-9));
      await tester.pumpAndSettle();
      expect(card(tester).top, 28);
    });
    testWidgets(
      'a phone toast that goes to the top for a tall clearance descends too',
      (tester) async {
        await host(
          tester,
          child: const NfToastClearance(bottom: 600, child: SizedBox.expand()),
        );
        toasts.show(const NfToast('Saved'));
        await pumpEntry(tester);
        await tester.pump(const Duration(milliseconds: 100));
        expect(card(tester).top - 8, closeTo(-12 * (1 - eased), 1e-9));
      },
    );
  });

  // ---- Beyond the brief: mounted as the app mounts it ----------------------

  group('above the navigator', () {
    testWidgets(
      'the host sits above the navigator, outside any Overlay and Material, and nothing asserts',
      (tester) async {
        await mountApp(tester, preset: FormFactorPreset.desktop);
        toasts.show(
          NfToast(
            'Cache cleared',
            title: 'Storage',
            kind: NfToastKind.success,
            action: NfToastAction(label: 'Undo', onPressed: () {}),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(
          find.descendant(
            of: find.byType(NfToastHost),
            matching: find.byType(Navigator),
          ),
          findsOneWidget,
        );
        expect(
          find.ancestor(of: toastCard, matching: find.byType(Overlay)),
          findsNothing,
        );
        expect(
          find.ancestor(of: toastCard, matching: find.byType(Material)),
          findsNothing,
        );
        // The action brings the Material its ink needs, and no tooltip.
        await hover(tester, find.byType(NfButton));
        await tester.pump(const Duration(seconds: 1));
        expect(find.byType(Tooltip), findsNothing);
        await tester.tap(find.byType(NfButton));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.byType(NfToastCard), findsNothing);
      },
    );
    testWidgets(
      'no text of a toast is underlined, whatever Material is or is not above it (1C Ruling 108)',
      (tester) async {
        for (final above in [true, false]) {
          if (above) {
            await host(tester, preset: FormFactorPreset.desktop);
          } else {
            await mountApp(tester, preset: FormFactorPreset.desktop);
          }
          toasts.show(
            NfToast(
              'Cache cleared',
              title: 'Storage',
              action: NfToastAction(label: 'Undo', onPressed: () {}),
            ),
          );
          await tester.pumpAndSettle();
          final texts = find.descendant(
            of: find.byType(NfToastCard),
            matching: find.byType(RichText),
          );
          final plain = tester
              .renderObjectList<RenderParagraph>(texts)
              .map((p) => p.text.toPlainText())
              .toList();
          expect(plain, containsAll(['Storage', 'Cache cleared', 'Undo']));
          for (final paragraph in tester.renderObjectList<RenderParagraph>(
            texts,
          )) {
            final decoration = paragraph.text.style?.decoration;
            expect(
              decoration == null || decoration == TextDecoration.none,
              isTrue,
              reason:
                  '"${paragraph.text.toPlainText()}", '
                  '${above ? 'below' : 'above'} the navigator',
            );
          }
        }
      },
    );
    testWidgets(
      'there is no Material to give text its style here: a bare Text in the same tree is underlined',
      (tester) async {
        await mountApp(
          tester,
          preset: FormFactorPreset.desktop,
          page: const Text('Bare'),
        );
        expect(
          tester
              .renderObject<RenderParagraph>(find.text('Bare'))
              .text
              .style
              ?.decoration,
          TextDecoration.underline,
        );
      },
    );
    testWidgets(
      'a toast draws over an open dialog and its scrim, and a tap on it ends the toast and leaves the dialog',
      (tester) async {
        await mountApp(
          tester,
          preset: FormFactorPreset.desktop,
          page: const SizedBox.expand(key: appKey),
        );
        unawaited(
          showNfDialog<void>(
            tester.element(find.byKey(appKey)),
            title: 'Title',
            builder: (context) => const Text('Dialog body'),
          ),
        );
        await tester.pumpAndSettle();
        toasts.show(const NfToast('Saved'));
        await tester.pumpAndSettle();
        expect(find.text('Dialog body'), findsOneWidget);
        await tester.tap(toastCard);
        await tester.pumpAndSettle();
        expect(toasts.current, isNull);
        expect(find.text('Saved'), findsNothing);
        expect(find.text('Dialog body'), findsOneWidget);
      },
    );
  });

  // ---- Beyond the brief: at rest, and what it costs ------------------------

  group('at rest', () {
    testWidgets(
      'with no toast the host asks for no frame, not even from a timer, and is three elements and one render object',
      (tester) async {
        await host(tester, child: const SizedBox.expand(key: appKey));
        await tester.pumpAndSettle();
        // `delayed` passes fake time without drawing, so a frame that a timer
        // asks for in it stays scheduled to be read; a pump would draw it and
        // hide it.
        await tester.binding.delayed(const Duration(seconds: 5));
        expect(tester.binding.hasScheduledFrame, isFalse);
        expect(hostCost(tester), (3, 1));
        expect(find.byType(NfToastCard), findsNothing);
      },
    );
    testWidgets(
      'a toast at rest asks for no frame, not even from a timer, and the host is back to its cost when it has gone',
      (tester) async {
        for (final preset in [
          FormFactorPreset.phonePortrait,
          FormFactorPreset.desktop,
          FormFactorPreset.tv,
        ]) {
          await host(
            tester,
            preset: preset,
            child: const SizedBox.expand(key: appKey),
          );
          // A minute, so that none of the toast's own timers falls in the 5 s
          // that are read below.
          toasts.show(
            NfToast(
              'Saved',
              title: 'Storage',
              duration: const Duration(minutes: 1),
              action: NfToastAction(label: 'Undo', onPressed: () {}),
            ),
          );
          await tester.pumpAndSettle();
          await tester.binding.delayed(const Duration(seconds: 5));
          expect(find.byType(NfToastCard), findsOneWidget, reason: preset.name);
          expect(
            tester.binding.hasScheduledFrame,
            isFalse,
            reason: '${preset.name}: with the toast up',
          );
          toasts.dismissCurrent();
          await tester.pumpAndSettle();
          await tester.binding.delayed(const Duration(seconds: 5));
          expect(find.byType(NfToastCard), findsNothing, reason: preset.name);
          expect(
            tester.binding.hasScheduledFrame,
            isFalse,
            reason: '${preset.name}: with the toast gone',
          );
          expect(hostCost(tester), (3, 1), reason: preset.name);
        }
      },
    );
    testWidgets('a showing toast repaints itself, and not the app under it', (
      tester,
    ) async {
      final painter = _CountingPainter();
      await host(
        tester,
        preset: FormFactorPreset.desktop,
        child: CustomPaint(painter: painter, size: Size.infinite),
      );
      toasts.show(
        NfToast(
          'Download removed',
          action: NfToastAction(label: 'Undo', onPressed: () {}),
        ),
      );
      // The frame that builds the card, and the two where its fade starts.
      await pumpEntry(tester);
      await tester.pump(const Duration(milliseconds: 16));
      final settled = painter.paints;
      for (var i = 0; i < 30; i++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(painter.paints, settled, reason: 'the rest of the entrance');
      // A pointer over the action, and a press on it: the ink lies in the card.
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: const Offset(5, 5));
      addTearDown(mouse.removePointer);
      await tester.pump();
      await mouse.moveTo(tester.getCenter(find.byType(NfButton)));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      await mouse.down(tester.getCenter(find.byType(NfButton)));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump(const Duration(milliseconds: 100));
      expect(painter.paints, settled, reason: 'hover and press on the action');
      await mouse.cancel();
    });
    testWidgets(
      'the rise composes the card as a picture it keeps: over an entrance it is painted once, not on every frame',
      (tester) async {
        await host(tester, preset: FormFactorPreset.desktop);
        toasts.show(
          NfToast(
            'Download removed',
            title: 'Storage',
            action: NfToastAction(label: 'Undo', onPressed: () {}),
          ),
        );
        await tester.pump();
        final box = tester.renderObject(toastCard);
        final text = tester.renderObject(find.text('Download removed'));
        var boxes = 0, texts = 0;
        debugOnProfilePaint = (object) {
          if (identical(object, box)) boxes++;
          if (identical(object, text)) texts++;
        };
        try {
          for (var i = 0; i < 30; i++) {
            await tester.pump(const Duration(milliseconds: 16));
          }
        } finally {
          debugOnProfilePaint = null;
        }
        // 30 frames of 16 ms are an entrance and then some. The card moves on
        // most of them, and is painted on the first.
        expect([boxes, texts], [1, 1]);
        expect(
          tester.getTopLeft(toastCard).dy,
          900 - 32 - tester.getSize(toastCard).height,
        );
      },
    );
    testWidgets(
      'the specimen is settled 500 ms after its first frame (1C Ruling 57)',
      (tester) async {
        for (final preset in [
          FormFactorPreset.phonePortrait,
          FormFactorPreset.desktop,
          FormFactorPreset.tv,
        ]) {
          await pumpSpecimen(tester, const _ToastSpecimen(), preset: preset);
          expect(
            find.byType(NfToastCard),
            findsNWidgets(7),
            reason: preset.name,
          );
          final fades = tester.widgetList<FadeTransition>(
            find.descendant(
              of: find.byType(NfToastCard),
              matching: find.byType(FadeTransition),
            ),
          );
          expect(fades, hasLength(7), reason: preset.name);
          expect([for (final f in fades) f.opacity.value], everyElement(1.0));
          expect(tester.takeException(), isNull, reason: preset.name);
          // The one with an action, but on a TV.
          expect(
            find.byType(NfButton),
            preset == FormFactorPreset.tv ? findsNothing : findsOneWidget,
            reason: preset.name,
          );
        }
      },
    );
  });
}

/// The toasts of FB-TOAST side by side, each as the host draws it, each with its
/// entrance under way from the first frame (1C Ruling 57): info, success, error,
/// an extension's own icon, a message alone, a message of two lines, and a toast
/// with an action.
class _ToastSpecimen extends StatelessWidget {
  const _ToastSpecimen();

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    spacing: 12,
    children: [
      const NfToastCard(toast: NfToast('Cache cleared', title: 'Storage')),
      const NfToastCard(
        toast: NfToast(
          'Cache cleared',
          title: 'Storage',
          kind: NfToastKind.success,
        ),
      ),
      const NfToastCard(
        toast: NfToast(
          'Could not check Orbit Anime',
          title: 'Nimbus',
          kind: NfToastKind.error,
        ),
      ),
      const NfToastCard(
        toast: NfToast(
          'Orbit Anime was updated',
          title: 'Extensions',
          icon: NfIcons.puzzle,
        ),
      ),
      const NfToastCard(toast: NfToast('Link copied')),
      const NfToastCard(
        toast: NfToast(
          'Failed to save settings: FormatException: Invalid radix-10 number at position 4',
          title: 'Nimbus',
          kind: NfToastKind.error,
        ),
      ),
      NfToastCard(
        toast: NfToast(
          'Download removed',
          kind: NfToastKind.success,
          action: NfToastAction(label: 'Undo', onPressed: () {}),
        ),
      ),
    ],
  );
}

/// Pumps the frame that builds what has changed, and the one where an
/// animation that began in it takes its first step, so that the animation is at
/// its start, and time zero, when this returns.
Future<void> pumpEntry(WidgetTester tester) async {
  await tester.pump();
  await tester.pump();
}

/// Whether [text] has more words than its lines hold.
bool isCut(WidgetTester tester, Finder text) => tester
    .renderObject<RenderParagraph>(
      find.descendant(of: text, matching: find.byType(RichText)),
    )
    .didExceedMaxLines;

/// The labels of what a screen reader reads, in the order it reads them.
List<String> labels(WidgetTester tester) => [
  for (final node in tester.semantics.simulatedAccessibilityTraversal())
    node.label,
];

/// Turns the platform's Reduce Motion on or off in the middle of a test.
void setReduceMotion(WidgetTester tester, bool on) {
  final now = tester.platformDispatcher.accessibilityFeatures;
  tester.platformDispatcher.accessibilityFeaturesTestValue =
      FakeAccessibilityFeatures(
        accessibleNavigation: now.accessibleNavigation,
        invertColors: now.invertColors,
        boldText: now.boldText,
        highContrast: now.highContrast,
        onOffSwitchLabels: now.onOffSwitchLabels,
        supportsAnnounce: now.supportsAnnounce,
        autoPlayAnimatedImages: now.autoPlayAnimatedImages,
        autoPlayVideos: now.autoPlayVideos,
        deterministicCursor: now.deterministicCursor,
        disableAnimations: on,
        reduceMotion: on,
      );
  addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
}

/// Mounts the host as the app does: above the navigator, in the `around` of
/// `pumpKit`, so there is no `Overlay` and no `Material` above the toast layer.
/// [page] is the home of the navigator.
Future<void> mountApp(
  WidgetTester tester, {
  FormFactorPreset preset = FormFactorPreset.phonePortrait,
  TextDirection direction = TextDirection.ltr,
  Widget page = const SizedBox.expand(),
}) async {
  toasts = NfToastController();
  addTearDown(toasts.dispose);
  await pumpKit(
    tester,
    page,
    preset: preset,
    direction: direction,
    around: (navigator) => NfToastHost(
      suppressed: suppressed,
      controller: toasts,
      child: navigator,
    ),
  );
}

/// Counts how often it is painted.
class _CountingPainter extends CustomPainter {
  int paints = 0;

  @override
  void paint(Canvas canvas, Size size) => paints++;

  @override
  bool shouldRepaint(_CountingPainter oldDelegate) => false;
}
