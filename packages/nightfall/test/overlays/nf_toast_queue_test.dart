import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:material_ui/material_ui.dart';
import 'package:flutter/semantics.dart' show SemanticsAction;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/src/kit/controls/nf_button.dart' show NfButton;
import 'package:nightfall/src/overlays/nf_toast.dart';
import 'package:nightfall/src/overlays/nf_toast_host.dart';
import 'package:sky_test/sky_test.dart';

import '../support/kit_harness.dart';
import '../support/probes.dart';
import '../support/toast_harness.dart';

/// The controller of the toasts: the queue, the clock that a toast stays by, the
/// four that it holds, and what it does in the middle of a frame. The card and
/// the host's drawing are in `nf_toast_test.dart`.
void main() {
  setUp(() => suppressed.value = false);

  // ---- Beyond the brief: the queue and the clock ---------------------------

  group('the queue and the clock', () {
    testWidgets(
      'toasts come in the order they were shown, one at a time, and the count follows',
      (tester) async {
        await host(tester);
        toasts
          ..show(const NfToast('one'))
          ..show(const NfToast('two'))
          ..show(const NfToast('three'));
        expect([toasts.current?.message, toasts.queued], ['one', 2]);
        await tester.pump();
        expect(
          [
            find.text('one').evaluate().length,
            find.text('two').evaluate().length,
          ],
          [1, 0],
        );
        // One ends at 3 s, and nothing is up while its card fades.
        await tester.pump(const Duration(seconds: 3));
        expect([toasts.current, toasts.queued], [null, 2]);
        expect(find.text('one'), findsOneWidget);
        await tester.pump(const Duration(milliseconds: 119));
        expect(toasts.current, isNull);
        await tester.pump(const Duration(milliseconds: 1));
        expect([toasts.current?.message, toasts.queued], ['two', 1]);
        await tester.pump();
        expect(
          [
            find.text('one').evaluate().length,
            find.text('two').evaluate().length,
          ],
          [0, 1],
        );
        await tester.pump(const Duration(seconds: 3, milliseconds: 120));
        expect([toasts.current?.message, toasts.queued], ['three', 0]);
        await tester.pump(const Duration(seconds: 3));
        expect([toasts.current, toasts.queued], [null, 0]);
        await tester.pumpAndSettle();
        expect(find.byType(NfToastCard), findsNothing);
      },
    );
    testWidgets('the controller knows what it says and is about to say', (
      tester,
    ) async {
      await host(tester);
      toasts
        ..show(const NfToast('one'))
        ..show(const NfToast('two'));
      bool says(String message) => toasts.says(message);
      expect([says('one'), says('two'), says('three')], [true, true, false]);
      await tester.pump(const Duration(seconds: 3));
      expect([says('one'), says('two')], [false, true]);
      await tester.pump(const Duration(seconds: 4));
      await tester.pumpAndSettle();
    });
    testWidgets(
      'one takes the place of another, that is up, waits, or is gone',
      (tester) async {
        await host(tester);
        const one = NfToast('one', kind: NfToastKind.error);
        const two = NfToast('two', kind: NfToastKind.error);
        toasts
          ..show(one)
          ..show(two)
          ..show(const NfToast('three'))
          ..show(const NfToast('instead of two'), instead: two);
        expect([toasts.current?.message, toasts.queued], ['one', 2]);
        await tester.pump(const Duration(seconds: 1));

        // The one that is up fades, as when it is dismissed, and the new one is
        // next, ahead of those that wait.
        toasts.show(const NfToast('instead of one'), instead: one);
        expect([toasts.current, toasts.queued], [null, 3]);
        await tester.pump(const Duration(milliseconds: 120));
        expect(toasts.current?.message, 'instead of one');
        for (final next in ['instead of two', 'three']) {
          await tester.pump(const Duration(seconds: 3));
          await tester.pump(const Duration(milliseconds: 120));
          expect(toasts.current?.message, next);
        }
        toasts.show(const NfToast('last'), instead: one);
        expect([toasts.current?.message, toasts.queued], ['three', 1]);
        await tester.pump(const Duration(seconds: 7));
        await tester.pumpAndSettle();
      },
    );
    testWidgets('one that takes the place of another in the middle of a frame '
        'tells nobody before its end', (tester) async {
      await host(tester);
      const up = NfToast('up');
      toasts.show(up);
      await tester.pump();
      await tester.pumpWidget(
        Builder(
          builder: (context) {
            toasts.show(const NfToast('instead'), instead: up);
            expect(toasts.current, up);
            return const SizedBox();
          },
        ),
      );
      expect(tester.takeException(), isNull);
      expect([toasts.current, toasts.queued], [null, 1]);
    });
    testWidgets(
      'a toast\'s time counts from when it starts to enter, not from when it was shown',
      (tester) async {
        await host(tester);
        toasts
          ..show(const NfToast('a'))
          ..show(const NfToast('b', kind: NfToastKind.error));
        // a ends at 3 s, and b starts 120 ms later, when a has faded.
        await tester.pump(const Duration(milliseconds: 3120));
        expect(toasts.current?.message, 'b');
        await tester.pump(const Duration(milliseconds: 3999));
        expect(toasts.current?.message, 'b');
        await tester.pump(const Duration(milliseconds: 1));
        expect(toasts.current, isNull);
      },
    );
    testWidgets(
      'a tap ends the toast at once, and the next starts when it has faded',
      (tester) async {
        await host(tester);
        toasts
          ..show(const NfToast('a'))
          ..show(const NfToast('b'));
        await tester.pump(const Duration(seconds: 1));
        await tester.tap(toastCard);
        expect([toasts.current, toasts.queued], [null, 1]);
        await tester.pump(const Duration(milliseconds: 119));
        expect(toasts.current, isNull);
        await tester.pump(const Duration(milliseconds: 1));
        expect([toasts.current?.message, toasts.queued], ['b', 0]);
      },
    );
    testWidgets(
      'dismissCurrent ends the toast that is up and tells its listeners, and does nothing when none is',
      (tester) async {
        await host(tester);
        var told = 0;
        toasts.addListener(() => told++);
        toasts.dismissCurrent();
        expect(told, 0);
        toasts.show(const NfToast('a'));
        expect(told, 1);
        toasts.dismissCurrent();
        expect([toasts.current, told], [null, 2]);
        // It has gone, and its card is only fading.
        toasts.dismissCurrent();
        expect(told, 2);
        await tester.pumpAndSettle();
      },
    );
    testWidgets('a toast shown while another fades waits for it', (
      tester,
    ) async {
      await host(tester);
      toasts.show(const NfToast('a'));
      await tester.pump();
      toasts.dismissCurrent();
      toasts.show(const NfToast('b'));
      expect([toasts.current, toasts.queued], [null, 1]);
      await tester.pump(const Duration(milliseconds: 119));
      expect(toasts.current, isNull);
      await tester.pump(const Duration(milliseconds: 1));
      expect([toasts.current?.message, toasts.queued], ['b', 0]);
    });
    testWidgets(
      'a toast shown twice is shown twice, each with a card of its own',
      (tester) async {
        const toast = NfToast('twice');
        await host(tester);
        toasts
          ..show(toast)
          ..show(toast);
        await tester.pump();
        await tester.pump(const Duration(seconds: 3));
        await tester.pump(const Duration(milliseconds: 60));
        await tester.pump(const Duration(milliseconds: 60));
        expect([toasts.current, toasts.queued], [toast, 0]);
        await tester.pump();
        await tester.pump();
        expect(fade(tester), 0.0);
        await tester.pump(const Duration(milliseconds: 100));
        expect(fade(tester), greaterThan(0.5));
        expect(find.text('twice'), findsOneWidget);
      },
    );
    testWidgets(
      'a pointer over the card holds the clock, and when it leaves the toast stays 1.5 s more, however long it was held',
      (tester) async {
        await host(tester, preset: FormFactorPreset.desktop);
        toasts.show(const NfToast('Saved'));
        await tester.pump(const Duration(seconds: 1));
        await hover(tester, toastCard);
        await tester.pump(const Duration(seconds: 20));
        expect(toasts.current?.message, 'Saved');
        final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
        await mouse.moveTo(const Offset(5, 5));
        await tester.pump(const Duration(milliseconds: 1499));
        expect(toasts.current?.message, 'Saved');
        await tester.pump(const Duration(milliseconds: 1));
        expect(toasts.current, isNull);
      },
    );
    testWidgets('a pointer that comes back during the 1.5 s holds it again', (
      tester,
    ) async {
      await host(tester, preset: FormFactorPreset.desktop);
      toasts.show(const NfToast('Saved'));
      await tester.pump(const Duration(seconds: 1));
      await hover(tester, toastCard);
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.moveTo(const Offset(5, 5));
      await tester.pump(const Duration(milliseconds: 1000));
      await hover(tester, toastCard);
      await tester.pump(const Duration(seconds: 20));
      expect(toasts.current?.message, 'Saved');
      await mouse.moveTo(const Offset(5, 5));
      await tester.pump(const Duration(milliseconds: 1499));
      expect(toasts.current?.message, 'Saved');
      await tester.pump(const Duration(milliseconds: 1));
      expect(toasts.current, isNull);
    });
    testWidgets(
      'a toast that arrives under a pointer that keeps still is held by it',
      (tester) async {
        await host(tester, preset: FormFactorPreset.desktop);
        toasts
          ..show(const NfToast('a'))
          ..show(const NfToast('b'));
        await tester.pump(const Duration(seconds: 1));
        await hover(tester, toastCard);
        await tester.tap(toastCard);
        await tester.pump(const Duration(milliseconds: 120));
        expect(toasts.current?.message, 'b');
        await tester.pump();
        await tester.pump(const Duration(seconds: 20));
        expect(toasts.current?.message, 'b');
        final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
        await mouse.moveTo(const Offset(5, 5));
        await tester.pump(const Duration(milliseconds: 1500));
        expect(toasts.current, isNull);
      },
    );
    testWidgets(
      'the clock runs on while the host is suppressed, whatever holds the card',
      (tester) async {
        await host(tester, preset: FormFactorPreset.desktop);
        toasts.show(const NfToast('Saved'));
        await tester.pump(const Duration(seconds: 1));
        await hover(tester, toastCard);
        // The card goes with the pointer over it, and that sends no exit.
        suppressed.value = true;
        await tester.pump();
        expect(find.text('Saved'), findsNothing);
        await tester.pump(const Duration(milliseconds: 1499));
        expect(toasts.current?.message, 'Saved');
        await tester.pump(const Duration(milliseconds: 1));
        expect(toasts.current, isNull);
      },
    );
    testWidgets(
      'a toast that is still up when the host stops being suppressed is drawn again',
      (tester) async {
        await host(tester);
        toasts.show(const NfToast('Saved'));
        await tester.pump(const Duration(seconds: 1));
        suppressed.value = true;
        await tester.pump();
        expect(find.text('Saved'), findsNothing);
        await tester.pump(const Duration(seconds: 1));
        suppressed.value = false;
        await tester.pump();
        expect(find.text('Saved'), findsOneWidget);
        // It had been up for 2 s, and it keeps its time: 1 s is left.
        await tester.pump(const Duration(milliseconds: 999));
        expect(toasts.current?.message, 'Saved');
        await tester.pump(const Duration(milliseconds: 1));
        expect(toasts.current, isNull);
        await tester.pumpAndSettle();
        expect(find.text('Saved'), findsNothing);
      },
    );
    group('one that waits to be seen', () {
      const news = NfToast('News', waits: true);
      List<Object?> held() => [toasts.current?.message, toasts.queued];

      testWidgets('stands in line while the host is suppressed, and gets all '
          'of its time after that', (tester) async {
        await host(tester);
        suppressed.value = true;
        toasts.show(news);
        await tester.pump(const Duration(hours: 2));
        expect(held(), [null, 1]);
        suppressed.value = false;
        await tester.pump();
        expect(find.text('News'), findsOneWidget);
        await tester.pump(const Duration(milliseconds: 2999));
        expect(held(), ['News', 0]);
        await tester.pump(const Duration(milliseconds: 1));
        expect(held(), [null, 0]);
        await tester.pumpAndSettle();
      });

      testWidgets('is passed by the others meanwhile, which run out as ever', (
        tester,
      ) async {
        await host(tester);
        suppressed.value = true;
        toasts
          ..show(news)
          ..show(const NfToast('one'));
        expect(held(), ['one', 1]);
        await tester.pump(const Duration(seconds: 3));
        await tester.pump(const Duration(milliseconds: 120));
        expect(held(), [null, 1]);
        suppressed.value = false;
        await tester.pump();
        expect(held(), ['News', 0]);
        expect(find.text('one'), findsNothing);
        await tester.pump(const Duration(seconds: 3));
        await tester.pumpAndSettle();
      });

      testWidgets('that is up as the host is suppressed goes back in line, and '
          'its action still works', (tester) async {
        var pressed = 0;
        await host(tester);
        toasts.show(
          NfToast(
            'News',
            waits: true,
            action: NfToastAction(label: 'Read', onPressed: () => pressed++),
          ),
        );
        await tester.pump(const Duration(seconds: 5));
        suppressed.value = true;
        await tester.pump();
        expect(held(), [null, 1]);
        expect(find.text('News'), findsNothing);
        await tester.pump(const Duration(hours: 1));
        suppressed.value = false;
        await tester.pumpAndSettle();
        await tester.tap(find.text('Read'));
        expect(pressed, 1);
        expect(held(), [null, 0]);
        await tester.pumpAndSettle();
      });

      testWidgets('is not pushed out by four others that nobody sees', (
        tester,
      ) async {
        await host(tester);
        suppressed.value = true;
        toasts.show(news);
        for (var i = 0; i < 6; i++) {
          toasts.show(NfToast('$i'));
        }
        expect(held(), ['0', 3]);
        suppressed.value = false;
        await tester.pump(const Duration(seconds: 3));
        await tester.pump(const Duration(milliseconds: 120));
        expect(held(), ['News', 2]);
        await tester.pump(const Duration(minutes: 1));
        await tester.pumpAndSettle();
      });

      testWidgets('is not pushed out by the others that are seen, and by '
          'another one that waits only when no other is in line', (
        tester,
      ) async {
        await host(tester);
        toasts
          ..show(const NfToast('one'))
          ..show(news)
          ..show(const NfToast('two'))
          ..show(const NfToast('three'))
          ..show(const NfToast('four'));
        expect(held(), ['one', 3]);
        await tester.pump(const Duration(seconds: 3));
        await tester.pump(const Duration(milliseconds: 120));
        expect(held(), ['News', 2]);
        for (final message in ['a', 'b', 'c', 'd']) {
          toasts.show(NfToast(message, waits: true));
        }
        final seen = <String>[];
        while (toasts.current != null) {
          seen.add(toasts.current!.message);
          await tester.pump(const Duration(seconds: 3));
          await tester.pump(const Duration(milliseconds: 120));
        }
        expect(seen, ['News', 'b', 'c', 'd']);
        await tester.pumpAndSettle();
      });

      testWidgets('waits for a host too, one that is suppressed at first', (
        tester,
      ) async {
        final controller = NfToastController();
        addTearDown(controller.dispose);
        final hidden = _CountedFlag()..value = true;
        addTearDown(hidden.dispose);
        controller.show(news);
        await pumpKit(
          tester,
          NfToastHost(
            suppressed: hidden,
            controller: controller,
            child: const SizedBox.expand(),
          ),
        );
        await tester.pump(const Duration(minutes: 1));
        expect([controller.current, controller.queued], [null, 1]);
        expect(hidden.listened, isTrue);
        hidden.value = false;
        await tester.pump();
        expect(controller.current?.message, 'News');
        await tester.pump(const Duration(seconds: 3));
        await tester.pumpAndSettle();
        // Nothing is up and nothing waits, so nobody listens any more.
        expect(hidden.listened, isFalse);
      });
    });

    testWidgets(
      'a toast is timed only while a host shows it: the clock stops with the host and starts again with the next',
      (tester) async {
        final controller = NfToastController();
        addTearDown(controller.dispose);
        Future<void> mount() => pumpKit(
          tester,
          NfToastHost(
            suppressed: suppressed,
            controller: controller,
            child: const SizedBox.expand(),
          ),
        );
        await mount();
        controller.show(const NfToast('Saved'));
        await tester.pump(const Duration(seconds: 1));
        await pumpKit(tester, const SizedBox.expand());
        await tester.pump(const Duration(hours: 1));
        // Nobody saw it, so it did not run out.
        expect(controller.current?.message, 'Saved');
        await mount();
        expect(find.text('Saved'), findsOneWidget);
        await tester.pump(const Duration(milliseconds: 2999));
        expect(controller.current?.message, 'Saved');
        await tester.pump(const Duration(milliseconds: 1));
        expect(controller.current, isNull);
      },
    );
    testWidgets(
      'a toast shown before any host exists waits for one, and then gets all its time',
      (tester) async {
        final controller = NfToastController();
        addTearDown(controller.dispose);
        controller.show(const NfToast('Early'));
        expect([controller.current, controller.queued], [null, 1]);
        await pumpKit(
          tester,
          NfToastHost(
            suppressed: suppressed,
            controller: controller,
            child: const SizedBox.expand(),
          ),
        );
        expect([controller.current?.message, controller.queued], ['Early', 0]);
        expect(find.text('Early'), findsOneWidget);
        await tester.pump(const Duration(milliseconds: 2999));
        expect(controller.current?.message, 'Early');
        await tester.pump(const Duration(milliseconds: 1));
        expect(controller.current, isNull);
      },
    );
    testWidgets(
      'a toast shown in the middle of a build is drawn once the build has ended',
      (tester) async {
        await host(tester, child: const _ShowsWhenBuilt());
        expect(tester.takeException(), isNull);
        expect(find.text('Built'), findsOneWidget);
      },
    );
    testWidgets(
      'a toast that comes and goes between two frames leaves no card behind',
      (tester) async {
        await host(tester, child: const SizedBox.expand(key: appKey));
        toasts.show(const NfToast('Gone', duration: Duration(seconds: 1)));
        // Not one frame in the whole of its life, as when the app is in the
        // background: its card is first built when the toast is over.
        await tester.pump(const Duration(seconds: 10));
        await tester.pumpAndSettle();
        expect(find.byType(NfToastCard), findsNothing);
        expect(hostCost(tester), (3, 1));
        expect(tester.takeException(), isNull);
      },
    );
    testWidgets('NfToasts.of finds the controller of the nearest host', (
      tester,
    ) async {
      await host(tester, child: const SizedBox.expand(key: appKey));
      expect(NfToasts.of(tester.element(find.byKey(appKey))), same(toasts));
    });
    testWidgets('NfToasts.of throws where no host is above', (tester) async {
      await pumpKit(tester, const SizedBox.expand(key: appKey));
      expect(
        () => NfToasts.of(tester.element(find.byKey(appKey))),
        throwsFlutterError,
      );
    });
    testWidgets(
      'a host that is given no controller makes one, shows its toasts, and disposes it with itself',
      (tester) async {
        await pumpKit(
          tester,
          NfToastHost(
            suppressed: suppressed,
            child: const SizedBox.expand(key: appKey),
          ),
        );
        final own = NfToasts.of(
          tester.element(find.byKey(appKey)),
        ) as NfToastController;
        own.show(const NfToast('Mine'));
        await tester.pump();
        expect(find.text('Mine'), findsOneWidget);
        await pumpKit(tester, const SizedBox.shrink());
        expect(() => own.addListener(() {}), throwsFlutterError);
        expect(() => own.show(const NfToast('Late')), returnsNormally);
      },
    );
    testWidgets(
      'a host that is given another controller shows that one, and never disposes one it was given',
      (tester) async {
        final first = NfToastController();
        final second = NfToastController();
        final which = ValueNotifier<NfToastController?>(first);
        addTearDown(first.dispose);
        addTearDown(second.dispose);
        addTearDown(which.dispose);
        await pumpKit(
          tester,
          ValueListenableBuilder<NfToastController?>(
            valueListenable: which,
            builder: (context, controller, _) => NfToastHost(
              suppressed: suppressed,
              controller: controller,
              child: const SizedBox.expand(key: appKey),
            ),
          ),
        );
        first.show(const NfToast('First'));
        await tester.pump();
        expect(find.text('First'), findsOneWidget);
        which.value = second;
        await tester.pump();
        expect(find.text('First'), findsNothing);
        second.show(const NfToast('Second'));
        await tester.pump();
        expect(find.text('Second'), findsOneWidget);
        first.show(const NfToast('Unseen'));
        await tester.pump();
        expect(find.text('Unseen'), findsNothing);
        // To a controller of its own, which it makes, and back to a given one.
        which.value = null;
        await tester.pump();
        expect(find.text('Second'), findsNothing);
        final own = NfToasts.of(
          tester.element(find.byKey(appKey)),
        ) as NfToastController;
        expect(own, isNot(anyOf(same(first), same(second))));
        own.show(const NfToast('Own'));
        await tester.pump();
        expect(find.text('Own'), findsOneWidget);
        which.value = first;
        await tester.pump();
        expect(() => own.addListener(() {}), throwsFlutterError);
        expect(() => own.show(const NfToast('Late')), returnsNormally);
        // The controller it was given is still there to use.
        expect(() => second.show(const NfToast('Still mine')), returnsNormally);
      },
    );
    testWidgets(
      'a controller that is disposed under a live host stops its clock and lets the host go',
      (tester) async {
        final controller = NfToastController();
        await pumpKit(
          tester,
          NfToastHost(
            suppressed: suppressed,
            controller: controller,
            child: const SizedBox.expand(),
          ),
        );
        controller.show(const NfToast('Saved'));
        await tester.pump();
        controller.dispose();
        await tester.pump(const Duration(seconds: 10));
        expect(tester.takeException(), isNull);
        await pumpKit(tester, const SizedBox.shrink());
        expect(tester.takeException(), isNull);
      },
    );
    testWidgets(
      'a toast waiting for the first host is told to a listener of the controller outside any build',
      (tester) async {
        final controller = NfToastController();
        addTearDown(controller.dispose);
        final withHost = ValueNotifier(false);
        addTearDown(withHost.dispose);
        controller.show(const NfToast('Early'));
        await pumpKit(
          tester,
          Column(
            children: [
              // Something else that listens to the controller, and marks
              // itself dirty when it changes.
              ListenableBuilder(
                listenable: controller,
                builder: (context, _) =>
                    Text('${controller.current?.message}/${controller.queued}'),
              ),
              Expanded(
                child: ValueListenableBuilder<bool>(
                  valueListenable: withHost,
                  builder: (context, on, _) => on
                      ? NfToastHost(
                          suppressed: suppressed,
                          controller: controller,
                          child: const SizedBox.expand(),
                        )
                      : const SizedBox.shrink(),
                ),
              ),
            ],
          ),
        );
        expect(find.text('null/1'), findsOneWidget);
        withHost.value = true;
        await tester.pump();
        await tester.pump();
        expect(tester.takeException(), isNull);
        expect(find.text('Early/0'), findsOneWidget);
        expect(find.text('Early'), findsOneWidget);
      },
    );
    testWidgets(
      'a second host does not restart the time of a toast, and the first going leaves it to the second',
      (tester) async {
        final controller = NfToastController();
        addTearDown(controller.dispose);
        final first = ValueNotifier(true);
        final second = ValueNotifier(false);
        addTearDown(first.dispose);
        addTearDown(second.dispose);
        Widget hostOn(ValueNotifier<bool> on) => ValueListenableBuilder<bool>(
          valueListenable: on,
          builder: (context, up, _) => up
              ? NfToastHost(
                  suppressed: suppressed,
                  controller: controller,
                  child: const SizedBox.expand(),
                )
              : const SizedBox.shrink(),
        );
        await pumpKit(
          tester,
          Stack(
            fit: StackFit.expand,
            children: [hostOn(first), hostOn(second)],
          ),
        );
        controller.show(const NfToast('Saved'));
        await tester.pump(const Duration(seconds: 2));
        second.value = true;
        await tester.pump();
        expect(find.text('Saved'), findsNWidgets(2));
        await tester.pump(const Duration(milliseconds: 500));
        first.value = false;
        await tester.pump();
        expect(find.text('Saved'), findsOneWidget);
        // It was up 2.5 s, and a toast is 3 s: the clock did not start again
        // with the second host, and did not stop with the first.
        await tester.pump(const Duration(milliseconds: 499));
        expect(controller.current?.message, 'Saved');
        await tester.pump(const Duration(milliseconds: 1));
        expect(controller.current, isNull);
        await tester.pumpAndSettle();
        expect(find.text('Saved'), findsNothing);
      },
    );
    testWidgets(
      'a card that has been replaced cannot act on the toast that replaced it, and a card that is not leaving cannot take itself away',
      (tester) async {
        await host(tester, preset: FormFactorPreset.desktop);
        toasts
          ..show(const NfToast('a'))
          ..show(const NfToast('b'))
          ..show(const NfToast('c'));
        await tester.pump();
        final first = tester.widget<NfToastCard>(find.byType(NfToastCard));
        await tester.pump(const Duration(seconds: 3, milliseconds: 120));
        await tester.pump();
        expect(toasts.current?.message, 'b');
        // Late words from the card of a: it is gone, and b is up.
        first.onDismiss!();
        first.onPointer!(true);
        first.onGone!();
        await tester.pump();
        expect(toasts.current?.message, 'b');
        expect(find.text('b'), findsOneWidget);
        // The card of b, which is not leaving, says it has gone.
        tester.widget<NfToastCard>(find.byType(NfToastCard)).onGone!();
        await tester.pump();
        expect(find.text('b'), findsOneWidget);
        // The stale pointer did not hold b, so it ends in its own time.
        await tester.pump(const Duration(milliseconds: 2999));
        expect(toasts.current?.message, 'b');
        await tester.pump(const Duration(milliseconds: 1));
        expect(toasts.current, isNull);
        await tester.pump(const Duration(milliseconds: 120));
        await tester.pump();
        expect(toasts.current?.message, 'c');
        // c is held by a pointer that is over it, and the card of a does not
        // let it go.
        await hover(tester, toastCard);
        first.onPointer!(false);
        await tester.pump(const Duration(seconds: 20));
        expect(toasts.current?.message, 'c');
      },
    );
    testWidgets(
      'the host stops listening to suppressed when the toast ends under it, and does not wait for the flag to go',
      (tester) async {
        final flag = _CountedFlag();
        addTearDown(flag.dispose);
        toasts = NfToastController();
        addTearDown(toasts.dispose);
        await pumpKit(
          tester,
          NfToastHost(
            suppressed: flag,
            controller: toasts,
            child: const SizedBox.expand(),
          ),
        );
        toasts.show(const NfToast('Saved'));
        await tester.pump();
        flag.value = true;
        await tester.pump();
        expect(
          [flag.listened, find.byType(NfToastCard).evaluate().length],
          [true, 0],
        );
        await tester.pump(const Duration(seconds: 3));
        // Nothing is left to hide, whatever the flag says.
        expect(flag.listened, isFalse);
        flag.value = false;
        await tester.pumpAndSettle();
        expect(find.byType(NfToastCard), findsNothing);
      },
    );
    testWidgets(
      'a host that is given another suppressed flag listens to that one',
      (tester) async {
        final first = _CountedFlag();
        final second = _CountedFlag();
        final which = ValueNotifier<_CountedFlag>(first);
        addTearDown(first.dispose);
        addTearDown(second.dispose);
        addTearDown(which.dispose);
        toasts = NfToastController();
        addTearDown(toasts.dispose);
        await pumpKit(
          tester,
          ValueListenableBuilder<_CountedFlag>(
            valueListenable: which,
            builder: (context, flag, _) => NfToastHost(
              suppressed: flag,
              controller: toasts,
              child: const SizedBox.expand(),
            ),
          ),
        );
        toasts.show(const NfToast('Saved'));
        await tester.pump();
        expect([first.listened, second.listened], [true, false]);
        which.value = second;
        await tester.pump();
        expect([first.listened, second.listened], [false, true]);
        first.value = true;
        await tester.pump();
        expect(find.text('Saved'), findsOneWidget);
        second.value = true;
        await tester.pump();
        expect(find.text('Saved'), findsNothing);
        second.value = false;
        await tester.pumpAndSettle();
        expect(find.text('Saved'), findsOneWidget);
        // The toast goes, and so does the listening, at the flag it moved to.
        await tester.pump(const Duration(seconds: 3));
        await tester.pumpAndSettle();
        expect([first.listened, second.listened], [false, false]);
      },
    );
    testWidgets(
      'a flag turned on in the middle of a build hides the toast once the build has ended',
      (tester) async {
        final flag = ValueNotifier(false);
        addTearDown(flag.dispose);
        toasts = NfToastController();
        addTearDown(toasts.dispose);
        final later = ValueNotifier(false);
        addTearDown(later.dispose);
        await pumpKit(
          tester,
          NfToastHost(
            suppressed: flag,
            controller: toasts,
            child: ValueListenableBuilder<bool>(
              valueListenable: later,
              builder: (context, on, _) {
                // The flag changes as this is built.
                if (on) flag.value = true;
                return const SizedBox.expand();
              },
            ),
          ),
        );
        toasts.show(const NfToast('Saved'));
        await tester.pump();
        expect(find.text('Saved'), findsOneWidget);
        later.value = true;
        await tester.pump();
        await tester.pump();
        expect(tester.takeException(), isNull);
        expect(find.text('Saved'), findsNothing);
      },
    );
    testWidgets(
      'the host listens to suppressed only while a toast is up, and never rebuilds its child',
      (tester) async {
        final flag = _CountedFlag();
        addTearDown(flag.dispose);
        var builds = 0;
        toasts = NfToastController();
        addTearDown(toasts.dispose);
        await pumpKit(
          tester,
          NfToastHost(
            suppressed: flag,
            controller: toasts,
            child: Builder(
              builder: (context) {
                builds++;
                return const SizedBox.expand();
              },
            ),
          ),
        );
        expect(flag.listened, isFalse);
        toasts.show(const NfToast('Saved'));
        await tester.pump();
        expect(flag.listened, isTrue);
        await tester.pump(const Duration(seconds: 3));
        expect(flag.listened, isTrue);
        await tester.pumpAndSettle();
        expect(flag.listened, isFalse);
        toasts
          ..show(const NfToast('a'))
          ..show(const NfToast('b'));
        await tester.pump(const Duration(seconds: 7));
        await tester.pumpAndSettle();
        expect(flag.listened, isFalse);
        expect(builds, 1);
      },
    );
  });

  // ---- Fix round 1: what the review found (1C Rulings 138 to 143) ----------

  // 1C Ruling 154: with a screen reader on, an action toast holds its clock
  // until it is used or dismissed, as Flutter's snack bar keeps an action up
  // (the final review's P3; WCAG 2.2.1).
  group('a screen reader (1C Ruling 154)', () {
    testWidgets(
      'an Undo toast stays up until it is used, however long that takes (P3)',
      (tester) async {
        _screenReader(tester, on: true);
        await mountApp(tester);
        var undone = 0;
        toasts.show(
          NfToast(
            'Removed from history',
            action: NfToastAction(label: 'Undo', onPressed: () => undone++),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(minutes: 5));
        await tester.pumpAndSettle();
        expect(toastCard, findsOneWidget);
        expect(toasts.current?.message, 'Removed from history');
        await tester.tap(
          find.descendant(of: toastCard, matching: find.byType(NfButton)),
        );
        await tester.pumpAndSettle();
        expect([undone, toasts.current], [1, null]);
        expect(toastCard, findsNothing);
      },
    );

    testWidgets('it stays until it is dismissed, too', (tester) async {
      _screenReader(tester, on: true);
      await mountApp(tester);
      toasts.show(
        NfToast(
          'Removed from history',
          action: NfToastAction(label: 'Undo', onPressed: () {}),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(seconds: 30));
      expect(toasts.current, isNotNull);
      toasts.dismissCurrent();
      await tester.pumpAndSettle();
      expect(toastCard, findsNothing);
    });

    testWidgets(
      'a toast with no action keeps its time, and the next one starts after it',
      (tester) async {
        _screenReader(tester, on: true);
        await mountApp(tester);
        toasts
          ..show(const NfToast('Cache cleared'))
          ..show(const NfToast('Download finished'));
        await tester.pump();
        await tester.pump(const Duration(seconds: 3));
        expect(toasts.current, isNull);
        await tester.pump(const Duration(milliseconds: 120));
        expect(toasts.current?.message, 'Download finished');
      },
    );

    testWidgets(
      'a screen reader that comes on holds the action toast that is up, and one that goes off gives it its whole time again',
      (tester) async {
        await mountApp(tester);
        toasts.show(
          NfToast(
            'Removed from history',
            action: NfToastAction(label: 'Undo', onPressed: () {}),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(seconds: 5));
        _screenReader(tester, on: true);
        await tester.pump();
        // Past its 6 s, and still up.
        await tester.pump(const Duration(seconds: 20));
        expect(toasts.current, isNotNull);
        _screenReader(tester, on: false);
        await tester.pump();
        // Its whole 6 s again, from now.
        await tester.pump(const Duration(milliseconds: 5900));
        expect(toasts.current, isNotNull);
        await tester.pump(const Duration(milliseconds: 100));
        expect(toasts.current, isNull);
      },
    );

    // The wave's re-review, P3d (1C Ruling 159): a held toast can always be
    // cleared, and a TV, which draws no action, never holds one.
    testWidgets(
      'phone: a screen reader dismisses a held Undo toast by its dismiss action, and the queue goes on (P3d)',
      (tester) async {
        _screenReader(tester, on: true);
        final handle = tester.ensureSemantics();
        await mountApp(tester);
        var undone = 0;
        toasts
          ..show(
            NfToast(
              'Removed from history',
              action: NfToastAction(label: 'Undo', onPressed: () => undone++),
            ),
          )
          ..show(const NfToast('Second'));
        await tester.pump();
        await tester.pump(const Duration(minutes: 2));
        expect(toasts.current?.message, 'Removed from history');
        final card = find.semantics.byLabel('Removed from history');
        expect(
          tester.getSemantics(toastCard),
          isSemantics(
            label: 'Removed from history',
            isLiveRegion: true,
            hasDismissAction: true,
            hasTapAction: false,
          ),
        );
        tester.semantics.performAction(card, SemanticsAction.dismiss);
        await tester.pump();
        expect(toasts.current, isNull);
        await tester.pump(const Duration(milliseconds: 120));
        expect(toasts.current?.message, 'Second');
        expect(undone, 0);
        handle.dispose();
      },
    );

    testWidgets(
      'TV: an Undo toast, whose action a TV does not draw, is not held: it goes at its time, offers its dismiss action, and the queue goes on (P3d)',
      (tester) async {
        _screenReader(tester, on: true);
        final handle = tester.ensureSemantics();
        await mountApp(tester, preset: FormFactorPreset.tv);
        toasts
          ..show(
            NfToast(
              'Removed from history',
              action: NfToastAction(label: 'Undo', onPressed: () {}),
            ),
          )
          ..show(const NfToast('Second'));
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
        expect(
          find.descendant(of: toastCard, matching: find.byType(NfButton)),
          findsNothing,
        );
        expect(
          tester.getSemantics(toastCard),
          isSemantics(label: 'Removed from history', hasDismissAction: true),
        );
        // Its whole time, as with no screen reader, and no more.
        await tester.pump(const Duration(seconds: 5));
        expect(toasts.current, isNull);
        await tester.pump(const Duration(milliseconds: 120));
        expect(toasts.current?.message, 'Second');
        handle.dispose();
      },
    );

    testWidgets(
      'every toast offers a screen reader its dismiss action, with an action or without, until it leaves (1C Ruling 159)',
      (tester) async {
        final handle = tester.ensureSemantics();
        for (final preset in [
          FormFactorPreset.phonePortrait,
          FormFactorPreset.desktop,
          FormFactorPreset.tv,
        ]) {
          await mountApp(tester, preset: preset);
          toasts.show(const NfToast('Cache cleared'));
          await tester.pump();
          expect(
            tester.getSemantics(toastCard),
            isSemantics(label: 'Cache cleared', hasDismissAction: true),
            reason: preset.name,
          );
          tester.semantics.performAction(
            find.semantics.byLabel('Cache cleared'),
            SemanticsAction.dismiss,
          );
          await tester.pump();
          expect(toasts.current, isNull, reason: preset.name);
          // A card on its way out offers nothing.
          expect(
            tester.getSemantics(toastCard),
            isSemantics(label: 'Cache cleared', hasDismissAction: false),
            reason: preset.name,
          );
          await tester.pumpAndSettle();
        }
        handle.dispose();
      },
    );

    testWidgets(
      'a pointer that leaves a held toast leaves it held while the screen reader is on',
      (tester) async {
        _screenReader(tester, on: true);
        await mountApp(tester, preset: FormFactorPreset.desktop);
        toasts.show(
          NfToast(
            'Removed from history',
            action: NfToastAction(label: 'Undo', onPressed: () {}),
          ),
        );
        await tester.pumpAndSettle();
        await hover(tester, toastCard);
        await hover(tester, find.byType(Navigator));
        await tester.pump(const Duration(seconds: 10));
        expect(toasts.current, isNotNull);
      },
    );
  });

  group('the queue holds four (1C Ruling 143)', () {
    testWidgets(
      'at most four toasts are held, the one that is up included: a fifth pushes the oldest waiting one out, and never the one that is up',
      (tester) async {
        await host(tester);
        for (var i = 1; i <= 6; i++) {
          toasts.show(NfToast('t$i'));
        }
        expect([toasts.current?.message, toasts.queued], ['t1', 3]);
        final seen = <String?>[];
        for (var i = 0; i < 4; i++) {
          seen.add(toasts.current?.message);
          await tester.pump(const Duration(seconds: 3));
          await tester.pump(const Duration(milliseconds: 120));
        }
        // t5 pushed t2 out, and t6 pushed t3.
        expect(seen, ['t1', 't4', 't5', 't6']);
        expect([toasts.current, toasts.queued], [null, 0]);
      },
    );
    testWidgets(
      'with no host to show them, four wait and the fifth pushes the oldest out',
      (tester) async {
        final controller = NfToastController();
        addTearDown(controller.dispose);
        for (var i = 1; i <= 6; i++) {
          controller.show(NfToast('t$i'));
        }
        expect([controller.current, controller.queued], [null, 4]);
        await pumpKit(
          tester,
          NfToastHost(
            suppressed: suppressed,
            controller: controller,
            child: const SizedBox.expand(),
          ),
        );
        // t1 and t2 were pushed out.
        expect([controller.current?.message, controller.queued], ['t3', 3]);
      },
    );
    testWidgets('while a toast fades nothing is up, so four wait behind it', (
      tester,
    ) async {
      await host(tester);
      for (var i = 1; i <= 4; i++) {
        toasts.show(NfToast('t$i'));
      }
      toasts.dismissCurrent();
      expect([toasts.current, toasts.queued], [null, 3]);
      toasts
        ..show(const NfToast('t5'))
        ..show(const NfToast('t6'));
      expect(toasts.queued, 4);
      await tester.pump(const Duration(milliseconds: 120));
      // t2 was the oldest of those that waited.
      expect([toasts.current?.message, toasts.queued], ['t3', 3]);
    });
  });

  group('a controller in the middle of a frame (1C Ruling 141)', () {
    testWidgets(
      'a toast shown in the middle of a build reaches the other listeners of the controller once the build has ended',
      (tester) async {
        await host(
          tester,
          child: Column(
            children: [
              // Built before the widget that shows the toast, and marks itself
              // dirty when the controller changes.
              Builder(
                builder: (context) => ListenableBuilder(
                  listenable: toasts,
                  builder: (context, _) =>
                      Text('${toasts.current?.message}/${toasts.queued}'),
                ),
              ),
              const Expanded(child: _ShowsWhenBuilt()),
            ],
          ),
        );
        expect(tester.takeException(), isNull);
        await tester.pump();
        expect(tester.takeException(), isNull);
        expect(find.text('Built/0'), findsOneWidget);
        expect(find.text('Built'), findsOneWidget);
      },
    );
    testWidgets(
      'a toast dismissed in the middle of a build leaves once the build has ended',
      (tester) async {
        final later = ValueNotifier(false);
        addTearDown(later.dispose);
        await host(
          tester,
          child: ValueListenableBuilder<bool>(
            valueListenable: later,
            builder: (context, on, _) =>
                on ? const _DismissesWhenBuilt() : const SizedBox.expand(),
          ),
        );
        toasts.show(const NfToast('Saved', duration: Duration(minutes: 1)));
        await tester.pumpAndSettle();
        expect(find.text('Saved'), findsOneWidget);
        later.value = true;
        await tester.pump();
        expect(tester.takeException(), isNull);
        expect(toasts.current, isNull);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.byType(NfToastCard), findsNothing);
      },
    );
    testWidgets(
      'a toast of another controller is a card of its own, though it has the number of the one that is leaving',
      (tester) async {
        final first = NfToastController();
        final second = NfToastController();
        final which = ValueNotifier<NfToastController>(first);
        final hidden = ValueNotifier<bool>(true);
        addTearDown(first.dispose);
        addTearDown(second.dispose);
        addTearDown(which.dispose);
        addTearDown(hidden.dispose);
        await pumpKit(
          tester,
          Stack(
            fit: StackFit.expand,
            children: [
              ValueListenableBuilder<NfToastController>(
                valueListenable: which,
                builder: (context, controller, _) => NfToastHost(
                  suppressed: suppressed,
                  controller: controller,
                  child: const SizedBox.expand(),
                ),
              ),
              // A host that draws nothing, so that `second` has one and its toast
              // is up as soon as it is shown.
              NfToastHost(
                suppressed: hidden,
                controller: second,
                child: const SizedBox.expand(),
              ),
            ],
          ),
        );
        first.show(const NfToast('First'));
        await tester.pumpAndSettle();
        first.dismissCurrent();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 30));
        final leaving = tester.state(find.byType(NfToastCard));
        // It is toast number 1 of its controller, as First was of its own.
        second.show(const NfToast('Second'));
        expect(second.current?.message, 'Second');
        which.value = second;
        await tester.pump();
        expect(find.text('First'), findsNothing);
        expect(find.text('Second'), findsOneWidget);
        expect(tester.state(find.byType(NfToastCard)), isNot(same(leaving)));
        await tester.pump(const Duration(milliseconds: 500));
        expect(fade(tester), 1.0);
      },
    );
  });
}

/// Dismisses the toast that is up from its `initState`, which is the middle of a
/// build.
class _DismissesWhenBuilt extends StatefulWidget {
  const _DismissesWhenBuilt();

  @override
  State<_DismissesWhenBuilt> createState() => _DismissesWhenBuiltState();
}

class _DismissesWhenBuiltState extends State<_DismissesWhenBuilt> {
  @override
  void initState() {
    super.initState();
    (NfToasts.of(context) as NfToastController).dismissCurrent();
  }

  @override
  Widget build(BuildContext context) => const SizedBox.expand();
}

/// Shows a toast from its `initState`, which is the middle of a build.
class _ShowsWhenBuilt extends StatefulWidget {
  const _ShowsWhenBuilt();

  @override
  State<_ShowsWhenBuilt> createState() => _ShowsWhenBuiltState();
}

class _ShowsWhenBuiltState extends State<_ShowsWhenBuilt> {
  @override
  void initState() {
    super.initState();
    NfToasts.of(context).show(const NfToast('Built'));
  }

  @override
  Widget build(BuildContext context) => const SizedBox.expand();
}

/// A flag that says whether anything listens to it.
class _CountedFlag extends ValueNotifier<bool> {
  _CountedFlag() : super(false);

  bool get listened => hasListeners;
}

/// Turns a screen reader on or off for the rest of the test, as the platform
/// reports one (`MediaQuery.accessibleNavigation`), keeping every other
/// feature as it is.
void _screenReader(WidgetTester tester, {required bool on}) {
  final now = tester.platformDispatcher.accessibilityFeatures;
  tester.platformDispatcher.accessibilityFeaturesTestValue =
      FakeAccessibilityFeatures(
        accessibleNavigation: on,
        invertColors: now.invertColors,
        boldText: now.boldText,
        highContrast: now.highContrast,
        onOffSwitchLabels: now.onOffSwitchLabels,
        supportsAnnounce: now.supportsAnnounce,
        autoPlayAnimatedImages: now.autoPlayAnimatedImages,
        autoPlayVideos: now.autoPlayVideos,
        deterministicCursor: now.deterministicCursor,
        disableAnimations: now.disableAnimations,
        reduceMotion: now.reduceMotion,
      );
  addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
}
