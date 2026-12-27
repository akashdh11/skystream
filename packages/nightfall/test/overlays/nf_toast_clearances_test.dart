import 'dart:async' show unawaited;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart' show debugOnProfilePaint;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart' show NfMotion;
import 'package:nightfall/src/kit/controls/nf_button.dart';
import 'package:nightfall/src/overlays/nf_toast.dart';
import 'package:nightfall/src/overlays/nf_toast_host.dart';
import 'package:sky_test/sky_test.dart';

import '../support/kit_harness.dart';
import '../support/toast_harness.dart';

/// Where the host puts a toast, as the host does it: what a TV toast does about
/// the focused control, the edges that clearances own, a clearance that changes
/// in the middle of a frame, and the move of the toast to a new place. The edges
/// that the kit's own pill, sheets and panels register are in
/// `nf_toast_owners_test.dart`, and the pure rules in
/// `nf_toast_placement_test.dart`.
void main() {
  setUp(() => suppressed.value = false);

  // ---- Beyond the brief: a TV and what has focus ---------------------------

  group('a TV toast and the focused control', () {
    // The toast of a message alone is 56 dp high, so its bottom slot is
    // 672..912 by 456..512 in the 960 × 540 window.
    Widget page(List<Widget> children) => Stack(children: children);

    testWidgets(
      'it goes back to the bottom once focus leaves its slot, and up again when focus returns',
      (tester) async {
        final under = FocusNode(debugLabel: 'under');
        final elsewhere = FocusNode(debugLabel: 'elsewhere');
        addTearDown(under.dispose);
        addTearDown(elsewhere.dispose);
        await host(
          tester,
          preset: FormFactorPreset.tv,
          child: page([
            PositionedDirectional(
              end: 0,
              bottom: 0,
              child: NfButton(
                label: 'Retry',
                focusNode: under,
                autofocus: true,
                onPressed: () {},
              ),
            ),
            PositionedDirectional(
              start: 40,
              top: 40,
              child: NfButton(
                label: 'Menu',
                focusNode: elsewhere,
                onPressed: () {},
              ),
            ),
          ]),
        );
        toasts.show(const NfToast('Saved'));
        await tester.pumpAndSettle();
        expect([card(tester).top, card(tester).right], [28, 960 - 48]);
        elsewhere.requestFocus();
        await tester.pumpAndSettle();
        expect([card(tester).bottom, card(tester).right], [540 - 28, 960 - 48]);
        under.requestFocus();
        await tester.pumpAndSettle();
        expect(card(tester).top, 28);
      },
    );
    testWidgets(
      'it moves in right-to-left text to the top-start, and below a top clearance',
      (tester) async {
        await host(
          tester,
          preset: FormFactorPreset.tv,
          direction: TextDirection.rtl,
          child: NfToastClearance(
            top: 80,
            child: Align(
              alignment: AlignmentDirectional.bottomEnd,
              child: NfButton(
                label: 'Retry',
                autofocus: true,
                onPressed: () {},
              ),
            ),
          ),
        );
        toasts.show(const NfToast('Saved'));
        await tester.pumpAndSettle();
        expect([card(tester).left, card(tester).top], [48, 80 + 8]);
      },
    );
    testWidgets(
      'a scope that has focus is no control: the toast stays at the bottom',
      (tester) async {
        await host(
          tester,
          preset: FormFactorPreset.tv,
          child: const FocusScope(autofocus: true, child: SizedBox.expand()),
        );
        expect(FocusManager.instance.primaryFocus, isA<FocusScopeNode>());
        toasts.show(const NfToast('Saved'));
        await tester.pumpAndSettle();
        expect(card(tester).bottom, 540 - 28);
      },
    );
    testWidgets(
      'a control that only touches the toast does not move it, and one that goes into it does',
      (tester) async {
        Future<Rect> shownWith(double top) async {
          await host(
            tester,
            preset: FormFactorPreset.tv,
            child: page([
              PositionedDirectional(
                end: 60,
                top: top,
                child: NfButton(
                  label: 'Menu',
                  autofocus: true,
                  onPressed: () {},
                ),
              ),
            ]),
          );
          toasts.show(const NfToast('Saved'));
          await tester.pumpAndSettle();
          return card(tester);
        }

        // The button is 30 dp high, so a top of 426 puts its bottom edge on the
        // top edge of the slot, 456.
        expect((await shownWith(426)).bottom, 540 - 28);
        expect((await shownWith(427)).top, 28);
      },
    );
    testWidgets(
      'it reads the focused control again once the page has scrolled it into place',
      (tester) async {
        final far = FocusNode(debugLabel: 'far');
        final scroll = ScrollController();
        addTearDown(far.dispose);
        addTearDown(scroll.dispose);
        await host(
          tester,
          preset: FormFactorPreset.tv,
          child: SingleChildScrollView(
            controller: scroll,
            child: SizedBox(
              height: 1000,
              child: page([
                PositionedDirectional(
                  end: 60,
                  top: 700,
                  child: NfButton(
                    label: 'Far',
                    focusNode: far,
                    onPressed: () {},
                  ),
                ),
              ]),
            ),
          ),
        );
        toasts.show(const NfToast('Saved'));
        await tester.pumpAndSettle();
        expect(card(tester).bottom, 540 - 28);
        // Focus goes to a control below the window, and the page glides to it:
        // it ends at 460, under the toast, 240 ms later.
        far.requestFocus();
        unawaited(
          scroll.animateTo(
            240,
            duration: const Duration(milliseconds: 240),
            curve: Curves.linear,
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 240));
        expect(tester.getTopLeft(find.byType(NfButton)).dy, 460);
        await tester.pump(const Duration(milliseconds: 400));
        await tester.pumpAndSettle();
        expect(card(tester).top, 28);
      },
    );
    testWidgets(
      'a toast of two lines reads its own height: a control just above it does not move it',
      (tester) async {
        // A title and a message of two lines are 86 dp high on a TV, 12 + 62 +
        // 12 (20 + 2 + 40 of text), so the slot is 426..512 and a button 30 dp
        // high ending at 426 only touches it.
        Future<Rect> shownWith(double top) async {
          await host(
            tester,
            preset: FormFactorPreset.tv,
            child: page([
              PositionedDirectional(
                end: 60,
                top: top,
                child: NfButton(
                  label: 'Menu',
                  autofocus: true,
                  onPressed: () {},
                ),
              ),
            ]),
          );
          toasts.show(
            const NfToast(
              'A message that is long enough to take two lines of a TV toast, and a little more besides',
              title: 'Storage',
            ),
          );
          await tester.pumpAndSettle();
          return card(tester);
        }

        final touching = await shownWith(396);
        expect([touching.height, touching.bottom], [86, 540 - 28]);
        expect((await shownWith(397)).top, 28);
      },
    );
    testWidgets(
      'the focused control is read in the layer\'s own coordinates, wherever the host sits in the window',
      (tester) async {
        // A bar of 100 dp lies above the host, so the layer is 440 dp high and
        // its top is at 100 in the window: its bottom slot is 356..412 in the
        // layer, and 456..512 in the window.
        Future<Rect> shownWith(double top) async {
          toasts = NfToastController();
          addTearDown(toasts.dispose);
          await pumpKit(
            tester,
            Column(
              children: [
                const SizedBox(height: 100),
                Expanded(
                  child: NfToastHost(
                    suppressed: suppressed,
                    controller: toasts,
                    child: Stack(
                      children: [
                        PositionedDirectional(
                          end: 60,
                          top: top,
                          child: NfButton(
                            label: 'Menu',
                            autofocus: true,
                            onPressed: () {},
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            preset: FormFactorPreset.tv,
          );
          toasts.show(const NfToast('Saved'));
          await tester.pumpAndSettle();
          return card(tester);
        }

        // 320..350 in the layer is above the slot, and 420..450 in the window
        // would be on it.
        expect((await shownWith(320)).bottom, 540 - 28);
        // 380..410 in the layer is on the slot.
        expect((await shownWith(380)).top, 100 + 28);
      },
    );
    testWidgets('a toast on a phone or a desktop never looks at focus', (
      tester,
    ) async {
      await host(
        tester,
        preset: FormFactorPreset.desktop,
        child: Align(
          alignment: AlignmentDirectional.bottomCenter,
          child: NfButton(label: 'Retry', autofocus: true, onPressed: () {}),
        ),
      );
      toasts.show(const NfToast('Saved'));
      await tester.pumpAndSettle();
      expect(card(tester).bottom, 900 - 32);
    });
    testWidgets(
      'a move of focus with no toast up builds nothing, on a TV or off it',
      (tester) async {
        for (final preset in [
          FormFactorPreset.tv,
          FormFactorPreset.desktop,
          FormFactorPreset.phonePortrait,
        ]) {
          final first = FocusNode(debugLabel: 'first');
          final second = FocusNode(debugLabel: 'second');
          addTearDown(first.dispose);
          addTearDown(second.dispose);
          await host(
            tester,
            preset: preset,
            child: Column(
              children: [
                NfButton(
                  label: 'A',
                  focusNode: first,
                  autofocus: true,
                  onPressed: () {},
                ),
                NfButton(label: 'B', focusNode: second, onPressed: () {}),
              ],
            ),
          );
          await tester.pumpAndSettle();
          final built = await hostBuilds(() async {
            second.requestFocus();
            await tester.pump();
            first.requestFocus();
            await tester.pump();
            await tester.pump(const Duration(seconds: 1));
          });
          expect(built, isEmpty, reason: preset.name);
        }
      },
    );
    testWidgets(
      'with a toast up a move of focus builds nothing: on a TV it places the card again, and elsewhere focus is not watched',
      (tester) async {
        for (final (preset, moves) in <(FormFactorPreset, bool)>[
          (FormFactorPreset.tv, true),
          (FormFactorPreset.desktop, false),
        ]) {
          final under = FocusNode(debugLabel: 'under');
          final away = FocusNode(debugLabel: 'away');
          addTearDown(under.dispose);
          addTearDown(away.dispose);
          await host(
            tester,
            preset: preset,
            child: page([
              PositionedDirectional(
                end: 0,
                bottom: 0,
                child: NfButton(
                  label: 'Retry',
                  focusNode: under,
                  onPressed: () {},
                ),
              ),
              PositionedDirectional(
                start: 40,
                top: 40,
                child: NfButton(
                  label: 'Menu',
                  focusNode: away,
                  autofocus: true,
                  onPressed: () {},
                ),
              ),
            ]),
          );
          toasts.show(const NfToast('Saved', duration: Duration(minutes: 1)));
          await tester.pumpAndSettle();
          final rest = card(tester).top;
          final built = await hostBuilds(() async {
            under.requestFocus();
            await tester.pumpAndSettle();
          });
          expect(built, isEmpty, reason: preset.name);
          expect(
            card(tester).top,
            moves ? 28 : rest,
            reason: '${preset.name}: the control under the card is focused',
          );
        }
      },
    );
    testWidgets(
      'the listener goes with the toast: a move of focus after it has gone starts no timer',
      (tester) async {
        final first = FocusNode(debugLabel: 'first');
        final second = FocusNode(debugLabel: 'second');
        addTearDown(first.dispose);
        addTearDown(second.dispose);
        await host(
          tester,
          preset: FormFactorPreset.tv,
          child: page([
            PositionedDirectional(
              start: 40,
              top: 40,
              child: NfButton(
                label: 'A',
                focusNode: first,
                autofocus: true,
                onPressed: () {},
              ),
            ),
            PositionedDirectional(
              start: 40,
              top: 100,
              child: NfButton(label: 'B', focusNode: second, onPressed: () {}),
            ),
          ]),
        );
        toasts.show(const NfToast('Saved'));
        await tester.pumpAndSettle();
        toasts.dismissCurrent();
        await tester.pumpAndSettle();
        expect(find.byType(NfToastCard), findsNothing);
        second.requestFocus();
        await tester.pump();
        // The test ends here, with no time passed. A listener that was left on
        // the focus manager would have started the timer that reads the focused
        // control once the page has scrolled, and the test would end with a
        // timer pending.
      },
    );
  });

  // ---- Beyond the brief: clearances and the room round the toast -----------

  group('clearances and room', () {
    testWidgets(
      'where several own an edge the largest wins, and the one that goes gives it back',
      (tester) async {
        final big = ValueNotifier(true);
        addTearDown(big.dispose);
        await host(
          tester,
          child: Stack(
            fit: StackFit.expand,
            children: [
              const NfToastClearance(bottom: 60, child: SizedBox.shrink()),
              ValueListenableBuilder<bool>(
                valueListenable: big,
                builder: (context, on, _) => on
                    ? const NfToastClearance(
                        bottom: 96,
                        child: SizedBox.shrink(),
                      )
                    : const SizedBox.shrink(),
              ),
            ],
          ),
        );
        toasts.show(const NfToast('Saved'));
        await tester.pumpAndSettle();
        expect(card(tester).bottom, 844 - 96 - 12);
        big.value = false;
        await tester.pumpAndSettle();
        expect(card(tester).bottom, 844 - 60 - 12);
      },
    );
    testWidgets(
      'whichever of the owners of an edge came first, the largest wins: at the bottom, above the keyboard, at the end and at the top',
      (tester) async {
        // The larger first and the smaller after it, so that an edge that the
        // last owner replaces gives the smaller.
        Future<Rect> shown(FormFactorPreset preset, List<Widget> owners) async {
          await host(
            tester,
            preset: preset,
            child: Stack(fit: StackFit.expand, children: owners),
          );
          toasts.show(const NfToast('Saved', duration: Duration(minutes: 1)));
          await tester.pumpAndSettle();
          return card(tester);
        }

        Widget sheet(double height) => Align(
          alignment: AlignmentDirectional.bottomCenter,
          child: NfToastClearance.drawnBottom(
            aboveKeyboard: true,
            child: SizedBox(width: 120, height: height),
          ),
        );

        expect(
          (await shown(FormFactorPreset.phonePortrait, [
            const NfToastClearance(bottom: 96, child: SizedBox.shrink()),
            const NfToastClearance(bottom: 60, child: SizedBox.shrink()),
          ])).bottom,
          844 - 96 - 12,
          reason: 'bottom',
        );
        expect(
          (await shown(FormFactorPreset.phonePortrait, [
            sheet(200),
            sheet(100),
          ])).bottom,
          844 - 200 - 12,
          reason: 'above the keyboard',
        );
        expect(
          (await shown(FormFactorPreset.desktop, [
            const NfToastClearance(end: 300, child: SizedBox.shrink()),
            const NfToastClearance(end: 100, child: SizedBox.shrink()),
          ])).center.dx,
          (1440 - 300) / 2,
          reason: 'end',
        );
        // The button has focus and lies where the toast would, so that the
        // toast goes to the top, below the clearance there.
        expect(
          (await shown(FormFactorPreset.tv, [
            const NfToastClearance(top: 200, child: SizedBox.shrink()),
            const NfToastClearance(top: 80, child: SizedBox.shrink()),
            PositionedDirectional(
              end: 0,
              bottom: 0,
              child: NfButton(
                label: 'Retry',
                autofocus: true,
                onPressed: () {},
              ),
            ),
          ])).top,
          200 + 8,
          reason: 'top',
        );
      },
    );
    testWidgets(
      'a clearance that changes moves a toast that is showing, as it comes, and one that is nested counts too',
      (tester) async {
        final bottom = ValueNotifier<double>(96);
        addTearDown(bottom.dispose);
        await host(
          tester,
          child: ValueListenableBuilder<double>(
            valueListenable: bottom,
            builder: (context, v, _) => NfToastClearance(
              bottom: v,
              child: NfToastClearance(
                bottom: 20,
                child: Stack(
                  fit: StackFit.expand,
                  children: [NfToastClearance(top: 50, child: Container())],
                ),
              ),
            ),
          ),
        );
        toasts.show(const NfToast('Saved'));
        await tester.pumpAndSettle();
        expect(card(tester).bottom, 844 - 96 - 12);
        bottom.value = 200;
        await tester.pumpAndSettle();
        expect(card(tester).bottom, 844 - 200 - 12);
        bottom.value = 0;
        await tester.pumpAndSettle();
        expect(card(tester).bottom, 844 - 20 - 12);
      },
    );
    testWidgets(
      'a clearance that comes or changes with no toast showing schedules nothing',
      (tester) async {
        final bottom = ValueNotifier<double>(96);
        addTearDown(bottom.dispose);
        await host(
          tester,
          child: ValueListenableBuilder<double>(
            valueListenable: bottom,
            builder: (context, v, _) =>
                NfToastClearance(bottom: v, child: const SizedBox.expand()),
          ),
        );
        bottom.value = 120;
        await tester.pump();
        await tester.binding.delayed(const Duration(seconds: 5));
        expect(tester.binding.hasScheduledFrame, isFalse);
        // It still counts when a toast comes.
        toasts.show(const NfToast('Saved'));
        await tester.pumpAndSettle();
        expect(card(tester).bottom, 844 - 120 - 12);
      },
    );
    testWidgets('the end clearance of a TV is the left in right-to-left text', (
      tester,
    ) async {
      await host(
        tester,
        preset: FormFactorPreset.tv,
        direction: TextDirection.rtl,
        child: const NfToastClearance(end: 360, child: SizedBox.expand()),
      );
      toasts.show(const NfToast('Saved'));
      await tester.pumpAndSettle();
      expect(card(tester).left, 360 + 24);
    });
    testWidgets('a clearance with no host above it is just its child', (
      tester,
    ) async {
      await pumpKit(
        tester,
        const NfToastClearance(bottom: 96, child: Text('Page')),
      );
      expect(find.text('Page'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
    testWidgets(
      'the keyboard lifts a toast, and the safe inset lowers its rest',
      (tester) async {
        addTearDown(tester.view.resetViewInsets);
        addTearDown(tester.view.resetPadding);
        await host(tester);
        tester.view.padding = const FakeViewPadding(bottom: 3 * 34);
        toasts.show(const NfToast('Saved'));
        await tester.pumpAndSettle();
        expect(card(tester).bottom, 844 - 34 - 16);
        tester.view.viewInsets = const FakeViewPadding(bottom: 3 * 300);
        await tester.pumpAndSettle();
        expect(card(tester).bottom, 844 - 300 - 12);
        tester.view.resetViewInsets();
        await tester.pumpAndSettle();
        expect(card(tester).bottom, 844 - 34 - 16);
        await host(tester, preset: FormFactorPreset.tabletPortrait);
        tester.view.viewInsets = const FakeViewPadding(bottom: 2 * 400);
        toasts.show(const NfToast('Saved'));
        await tester.pumpAndSettle();
        expect(card(tester).bottom, 1194 - 400 - 12);
      },
    );
    testWidgets(
      'a window narrower than the card leaves it 20 dp clear on a phone, 24 on a desktop and 48 on a TV',
      (tester) async {
        const long =
            'A message that is long enough to take every dp the card may have, '
            'and then to wrap onto a second line, and a third';
        for (final (preset, width, clear)
            in <(FormFactorPreset, double, double)>[
              (FormFactorPreset.phonePortrait, 300, 20),
              (FormFactorPreset.desktop, 400, 24),
              (FormFactorPreset.tv, 300, 48),
            ]) {
          await host(tester, preset: preset);
          tester.view.physicalSize = Size(
            width * preset.devicePixelRatio,
            500 * preset.devicePixelRatio,
          );
          toasts.show(const NfToast(long));
          await tester.pumpAndSettle();
          expect(card(tester).width, width - 2 * clear, reason: preset.name);
          expect(tester.takeException(), isNull, reason: preset.name);
        }
      },
    );
  });

  group('a clearance in the middle of a frame (1C Ruling 141)', () {
    testWidgets(
      'a clearance that changes in the middle of layout moves the toast after the frame, and nothing throws',
      (tester) async {
        await host(
          tester,
          child: LayoutBuilder(
            builder: (context, constraints) => NfToastClearance(
              bottom: constraints.maxHeight / 2,
              child: const SizedBox.expand(),
            ),
          ),
        );
        toasts.show(const NfToast('Saved', duration: Duration(minutes: 1)));
        await tester.pumpAndSettle();
        expect(card(tester).bottom, 844 - 422 - 12);
        tester.view.physicalSize = const Size(390, 600) * 3;
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(card(tester).bottom, 600 - 300 - 12);
      },
    );
    testWidgets(
      'a clearance that a scroll takes out of a lazy list gives its edge back after the frame, and nothing throws',
      (tester) async {
        final scroll = ScrollController();
        addTearDown(scroll.dispose);
        await host(
          tester,
          child: ListView.builder(
            controller: scroll,
            itemCount: 100,
            itemBuilder: (context, i) => i == 0
                ? const NfToastClearance(
                    bottom: 84,
                    child: SizedBox(height: 100),
                  )
                : const SizedBox(height: 100),
          ),
        );
        toasts.show(const NfToast('Saved', duration: Duration(minutes: 1)));
        await tester.pumpAndSettle();
        expect(card(tester).bottom, 844 - 84 - 12);
        scroll.jumpTo(3000);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(card(tester).bottom, 844 - 16);
        scroll.jumpTo(0);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(card(tester).bottom, 844 - 84 - 12);
      },
    );
    testWidgets(
      'a clearance that goes with its host in the frame the host goes in tells nobody afterwards',
      (tester) async {
        final up = ValueNotifier(true);
        addTearDown(up.dispose);
        toasts = NfToastController();
        addTearDown(toasts.dispose);
        await pumpKit(
          tester,
          ValueListenableBuilder<bool>(
            valueListenable: up,
            builder: (context, on, _) => on
                ? NfToastHost(
                    suppressed: suppressed,
                    controller: toasts,
                    child: const NfToastClearance(
                      bottom: 96,
                      child: SizedBox.expand(),
                    ),
                  )
                : const SizedBox.shrink(),
          ),
        );
        up.value = false;
        await tester.pump();
        await tester.pump();
        expect(tester.takeException(), isNull);
      },
    );
  });

  group('where a toast sits, as the host places it (1C Ruling 140)', () {
    testWidgets(
      'a phone toast goes to the top, 8 dp under the status bar, while a clearance takes more than 60 % of the height',
      (tester) async {
        addTearDown(tester.view.resetPadding);
        final bottom = ValueNotifier<double>(500);
        addTearDown(bottom.dispose);
        await host(
          tester,
          child: ValueListenableBuilder<double>(
            valueListenable: bottom,
            builder: (context, v, _) =>
                NfToastClearance(bottom: v, child: const SizedBox.expand()),
          ),
        );
        tester.view.padding = const FakeViewPadding(
          top: 3 * 47,
          bottom: 3 * 34,
        );
        toasts.show(const NfToast('Saved', duration: Duration(minutes: 1)));
        await tester.pumpAndSettle();
        // 60 % of 844 is 506.4.
        expect(card(tester).bottom, 844 - 500 - 12);
        bottom.value = 507;
        await tester.pumpAndSettle();
        expect(card(tester).top, 47 + 8);
        bottom.value = 700;
        await tester.pumpAndSettle();
        expect(card(tester).top, 47 + 8);
        bottom.value = 506;
        await tester.pumpAndSettle();
        expect(card(tester).bottom, 844 - 506 - 12);
      },
    );
    testWidgets(
      'a tablet and a desktop toast is centred in the room left of an end clearance, and right of it in right-to-left text',
      (tester) async {
        for (final (preset, width, end) in <(FormFactorPreset, double, double)>[
          (FormFactorPreset.tabletPortrait, 834, 300),
          (FormFactorPreset.desktop, 1440, 400),
        ]) {
          for (final direction in TextDirection.values) {
            await host(
              tester,
              preset: preset,
              direction: direction,
              child: NfToastClearance(end: end, child: const SizedBox.expand()),
            );
            toasts.show(const NfToast('Saved'));
            await tester.pumpAndSettle();
            final room = (width - end) / 2;
            expect(
              card(tester).center.dx,
              direction == TextDirection.ltr ? room : end + room,
              reason: '${preset.name} ${direction.name}',
            );
          }
        }
      },
    );
    testWidgets(
      'a TV toast keeps 12 dp above a bottom clearance and above the keyboard',
      (tester) async {
        addTearDown(tester.view.resetViewInsets);
        await host(
          tester,
          preset: FormFactorPreset.tv,
          child: const NfToastClearance(bottom: 100, child: SizedBox.expand()),
        );
        toasts.show(const NfToast('Saved', duration: Duration(minutes: 1)));
        await tester.pumpAndSettle();
        expect(card(tester).bottom, 540 - 100 - 12);
        tester.view.viewInsets = const FakeViewPadding(bottom: 2 * 200);
        await tester.pumpAndSettle();
        expect(card(tester).bottom, 540 - 200 - 12);
      },
    );
    testWidgets('the card is always inside the window', (tester) async {
      addTearDown(tester.view.resetViewInsets);
      await host(
        tester,
        child: const NfToastClearance(
          bottom: 5000,
          end: 5000,
          top: 5000,
          child: SizedBox.expand(),
        ),
      );
      tester.view.viewInsets = const FakeViewPadding(bottom: 3 * 800);
      toasts.show(const NfToast('Saved', duration: Duration(minutes: 1)));
      await tester.pumpAndSettle();
      final box = card(tester);
      expect(
        [box.left >= 0, box.top >= 0, box.right <= 390, box.bottom <= 844],
        [true, true, true, true],
        reason: '$box',
      );
    });
  });

  group('a toast that has to move (1C Ruling 140)', () {
    const motion = NfMotion();

    // A phone with a clearance that the test moves, and a toast that stays.
    Future<ValueNotifier<double>> shownAbove(
      WidgetTester tester, {
      bool reduceMotion = false,
    }) async {
      final edge = ValueNotifier<double>(96);
      addTearDown(edge.dispose);
      await host(
        tester,
        reduceMotion: reduceMotion,
        child: ValueListenableBuilder<double>(
          valueListenable: edge,
          builder: (context, v, _) =>
              NfToastClearance(bottom: v, child: const SizedBox.expand()),
        ),
      );
      toasts.show(const NfToast('Saved', duration: Duration(minutes: 1)));
      await tester.pumpAndSettle();
      return edge;
    }

    testWidgets(
      'a clearance that moves takes the toast with it over 240 ms on the standard curve',
      (tester) async {
        final edge = await shownAbove(tester);
        const from = 844.0 - 96 - 12 - 52, to = 844.0 - 200 - 12 - 52;
        expect(placed(tester).dy, from);
        edge.value = 200;
        await pumpMoveStart(tester);
        expect(placed(tester).dy, from);
        var at = 0;
        for (final step in [30, 60, 90, 60]) {
          await tester.pump(Duration(milliseconds: step));
          at += step;
          expect(
            placed(tester).dy,
            closeTo(
              from + (to - from) * motion.standardCurve.transform(at / 240),
              1e-6,
            ),
            reason: '$at ms',
          );
        }
        expect(placed(tester).dy, to);
        // Beside the move, the card did not change in any other way.
        expect(card(tester).height, 52);
        expect(placed(tester).dx, (390 - card(tester).width) / 2);
        await tester.pumpAndSettle();
        expect(placed(tester).dy, to);
        await tester.binding.delayed(const Duration(seconds: 5));
        expect(tester.binding.hasScheduledFrame, isFalse);
      },
    );
    testWidgets(
      'a move that is asked for in the middle of one goes on from where the card is',
      (tester) async {
        final edge = await shownAbove(tester);
        edge.value = 200;
        await pumpMoveStart(tester);
        await tester.pump(const Duration(milliseconds: 100));
        final mid = placed(tester).dy;
        expect(
          mid,
          inExclusiveRange(844.0 - 200 - 12 - 52, 844.0 - 96 - 12 - 52),
        );
        edge.value = 0;
        // The frames before the new move begins leave the card where it is.
        for (var i = 0; i < 3; i++) {
          await tester.pump();
          expect(placed(tester).dy, mid, reason: 'frame ${i + 1}');
        }
        final tops = <double>[];
        for (var i = 0; i < 20; i++) {
          await tester.pump(const Duration(milliseconds: 16));
          tops.add(placed(tester).dy);
        }
        // Down to the new place without a step back, and not by a jump.
        expect(tops.first, greaterThan(mid));
        expect(tops, orderedEquals([...tops]..sort()));
        await tester.pumpAndSettle();
        expect(placed(tester).dy, 844.0 - 16 - 52);
      },
    );
    testWidgets('under Reduce Motion it jumps and runs nothing', (
      tester,
    ) async {
      final edge = await shownAbove(tester, reduceMotion: true);
      edge.value = 200;
      await tester.pump();
      await tester.pump();
      expect(placed(tester).dy, 844.0 - 200 - 12 - 52);
      // Nothing runs that would draw another frame: a move would.
      await tester.binding.delayed(const Duration(seconds: 5));
      expect(tester.binding.hasScheduledFrame, isFalse);
    });
    testWidgets(
      'a TV toast is placed clear of focus from its first frames and gets out of the way of focus later over 240 ms',
      (tester) async {
        final under = FocusNode(debugLabel: 'under');
        final away = FocusNode(debugLabel: 'away');
        addTearDown(under.dispose);
        addTearDown(away.dispose);
        await host(
          tester,
          preset: FormFactorPreset.tv,
          child: Stack(
            children: [
              PositionedDirectional(
                end: 0,
                bottom: 0,
                child: NfButton(
                  label: 'Retry',
                  focusNode: under,
                  autofocus: true,
                  onPressed: () {},
                ),
              ),
              PositionedDirectional(
                start: 40,
                top: 40,
                child: NfButton(
                  label: 'Menu',
                  focusNode: away,
                  onPressed: () {},
                ),
              ),
            ],
          ),
        );
        toasts.show(const NfToast('Saved', duration: Duration(minutes: 1)));
        // The frame that builds it, and the one that reads where focus is: it is
        // placed, and does not slide from the bottom to the top.
        await tester.pump();
        await tester.pump();
        expect(placed(tester).dy, 28);
        await tester.pumpAndSettle();
        away.requestFocus();
        await pumpMoveStart(tester);
        const from = 28.0, to = 540.0 - 28 - 56;
        expect(placed(tester).dy, from);
        await tester.pump(const Duration(milliseconds: 120));
        expect(
          placed(tester).dy,
          closeTo(
            from + (to - from) * motion.standardCurve.transform(.5),
            1e-6,
          ),
        );
        await tester.pumpAndSettle();
        expect(placed(tester).dy, to);
      },
    );
    testWidgets('a TV toast jumps out of the way under Reduce Motion', (
      tester,
    ) async {
      final under = FocusNode(debugLabel: 'under');
      final away = FocusNode(debugLabel: 'away');
      addTearDown(under.dispose);
      addTearDown(away.dispose);
      await host(
        tester,
        preset: FormFactorPreset.tv,
        reduceMotion: true,
        child: Stack(
          children: [
            PositionedDirectional(
              end: 0,
              bottom: 0,
              child: NfButton(
                label: 'Retry',
                focusNode: under,
                onPressed: () {},
              ),
            ),
            PositionedDirectional(
              start: 40,
              top: 40,
              child: NfButton(
                label: 'Menu',
                focusNode: away,
                autofocus: true,
                onPressed: () {},
              ),
            ),
          ],
        ),
      );
      toasts.show(const NfToast('Saved', duration: Duration(minutes: 1)));
      await tester.pumpAndSettle();
      expect(placed(tester).dy, 540.0 - 28 - 56);
      under.requestFocus();
      await tester.pump();
      await tester.pump();
      expect(placed(tester).dy, 28);
      await tester.binding.delayed(const Duration(seconds: 5));
      expect(tester.binding.hasScheduledFrame, isFalse);
    });
    testWidgets(
      'a toast that comes after another is placed where it belongs from its first frame, and does not slide from where the last one was',
      (tester) async {
        await host(tester);
        toasts.show(const NfToast('One', duration: Duration(minutes: 1)));
        await tester.pumpAndSettle();
        toasts.dismissCurrent();
        toasts.show(
          const NfToast(
            'A message that is long enough to take two lines of a toast, and a good deal more besides',
            title: 'Storage',
          ),
        );
        await tester.pump(const Duration(milliseconds: 120));
        await tester.pump();
        expect(find.text('Storage'), findsOneWidget);
        expect(card(tester).height, 76);
        expect(placed(tester).dy, 844.0 - 16 - 76);
        await tester.pump(const Duration(milliseconds: 50));
        expect(placed(tester).dy, 844.0 - 16 - 76);
      },
    );
    testWidgets(
      'a move of the toast repaints the layer and nothing under it: not the app, and not the card\'s own picture',
      (tester) async {
        final painter = _CountingPainter();
        final edge = ValueNotifier<double>(96);
        addTearDown(edge.dispose);
        await host(
          tester,
          child: Stack(
            fit: StackFit.expand,
            children: [
              CustomPaint(painter: painter, size: Size.infinite),
              ValueListenableBuilder<double>(
                valueListenable: edge,
                builder: (context, v, _) =>
                    NfToastClearance(bottom: v, child: const SizedBox.shrink()),
              ),
            ],
          ),
        );
        toasts.show(
          NfToast(
            'Saved',
            title: 'Storage',
            duration: const Duration(minutes: 1),
            action: NfToastAction(label: 'Undo', onPressed: () {}),
          ),
        );
        await tester.pumpAndSettle();
        final settled = painter.paints;
        final from = placed(tester).dy;
        final box = tester.renderObject(toastCard);
        final text = tester.renderObject(find.text('Saved'));
        var boxes = 0, texts = 0;
        debugOnProfilePaint = (object) {
          if (identical(object, box)) boxes++;
          if (identical(object, text)) texts++;
        };
        try {
          edge.value = 200;
          await pumpMoveStart(tester);
          // The move, and some frames after it.
          for (var i = 0; i < 24; i++) {
            await tester.pump(const Duration(milliseconds: 16));
          }
        } finally {
          debugOnProfilePaint = null;
        }
        // The clearance went up by 104, and the toast with it.
        expect(placed(tester).dy, from - 104);
        expect(painter.paints, settled, reason: 'the app under the toast');
        expect([boxes, texts], [0, 0], reason: 'the card keeps its picture');
      },
    );
    testWidgets(
      'the keyboard and a change of the window put the toast in its place at once',
      (tester) async {
        addTearDown(tester.view.resetViewInsets);
        await host(tester);
        toasts.show(const NfToast('Saved', duration: Duration(minutes: 1)));
        await tester.pumpAndSettle();
        tester.view.viewInsets = const FakeViewPadding(bottom: 3 * 300);
        await tester.pump();
        expect(card(tester).bottom, 844 - 300 - 12);
        tester.view.physicalSize = const Size(390, 700) * 3;
        await tester.pump();
        expect(card(tester).bottom, 700 - 300 - 12);
      },
    );
  });
}

/// The names of the toast host's widgets that are built while [during] runs.
Future<List<String>> hostBuilds(Future<void> Function() during) async {
  final built = <String>[];
  debugOnRebuildDirtyWidget = (element, _) {
    final name = element.widget.runtimeType.toString();
    if (name.contains('Toast')) built.add(name);
  };
  try {
    await during();
  } finally {
    debugOnRebuildDirtyWidget = null;
  }
  return built;
}

/// Pumps the frames until a move of the toast has begun, and then the one where
/// it takes its first step, at time zero.
Future<void> pumpMoveStart(WidgetTester tester) async {
  for (var i = 0; i < 6 && !tester.hasRunningAnimations; i++) {
    await tester.pump();
  }
  expect(tester.hasRunningAnimations, isTrue, reason: 'the move began');
  await tester.pump();
}

/// Counts how often it is painted.
class _CountingPainter extends CustomPainter {
  int paints = 0;

  @override
  void paint(Canvas canvas, Size size) => paints++;

  @override
  bool shouldRepaint(_CountingPainter oldDelegate) => false;
}
