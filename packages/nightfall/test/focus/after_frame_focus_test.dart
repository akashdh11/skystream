// The hand-off after a frame that the kit's focus code waits on, which the
// package exports for an app that moves focus after a frame of its own (1E
// backlog e15): what [afterFrameFocus] waits for, and when it asks for a frame.
import 'package:flutter/scheduler.dart' show SchedulerBinding;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart' show afterFrameFocus;
import 'package:sky_test/sky_test.dart';

void main() {
  testWidgets(
    'it runs once the frame is done, after the autofocus of that frame is '
    'applied',
    (tester) async {
      final node = FocusNode(debugLabel: 'autofocused');
      addTearDown(node.dispose);
      FocusNode? seen;
      var ran = 0;
      await pumpNf(
        tester,
        Builder(
          builder: (context) {
            // Asked for while the frame builds: it runs after the frame.
            afterFrameFocus(() {
              ran++;
              seen = FocusManager.instance.primaryFocus;
            });
            return Focus(
              focusNode: node,
              autofocus: true,
              child: const SizedBox(width: 10, height: 10),
            );
          },
        ),
      );
      await tester.pump();
      expect(ran, 1);
      expect(seen, same(node), reason: 'the action has the last word');
    },
  );

  testWidgets(
    'it applies the focus changes that another post-frame callback asked for '
    'before it runs, so the action has the last word',
    (tester) async {
      final probe = FocusNode(debugLabel: 'probe');
      addTearDown(probe.dispose);
      await pumpNf(
        tester,
        Focus(focusNode: probe, child: const SizedBox(width: 10, height: 10)),
      );
      await tester.pumpAndSettle();
      expect(probe.hasPrimaryFocus, isFalse);
      FocusNode? seen;
      afterFrameFocus(
        () => seen = FocusManager.instance.primaryFocus,
        requestFrame: true,
      );
      // Asked for after the hand-off was, in the same frame, with no other
      // change of focus on its way: Flutter applies it in a microtask of its
      // own, which would come after the action's.
      WidgetsBinding.instance.addPostFrameCallback((_) => probe.requestFocus());
      await tester.pump();
      expect(seen, same(probe));
    },
  );

  testWidgets(
    'it asks for no frame unless it is told to: on an app at rest it waits for '
    'a frame that something else asks for',
    (tester) async {
      await pumpNf(tester, const SizedBox());
      await tester.pumpAndSettle();
      expect(SchedulerBinding.instance.hasScheduledFrame, isFalse);
      var ran = false;
      afterFrameFocus(() => ran = true);
      expect(
        SchedulerBinding.instance.hasScheduledFrame,
        isFalse,
        reason: 'a post-frame callback asks for nothing',
      );
      await tester.pump();
      await tester.pump();
      expect(ran, isFalse, reason: 'no frame was asked for, so none is drawn');
      SchedulerBinding.instance.scheduleFrame();
      await tester.pump();
      await tester.pump();
      expect(ran, isTrue, reason: 'it runs after the frame that came');
    },
  );

  testWidgets(
    'requestFrame asks for the frame it waits on, so an app at rest hands '
    'focus over without another request',
    (tester) async {
      await pumpNf(tester, const SizedBox());
      await tester.pumpAndSettle();
      var ran = false;
      afterFrameFocus(() => ran = true, requestFrame: true);
      expect(SchedulerBinding.instance.hasScheduledFrame, isTrue);
      expect(ran, isFalse, reason: 'not before the frame');
      await tester.pump();
      await tester.pump();
      expect(ran, isTrue);
      expect(SchedulerBinding.instance.hasScheduledFrame, isFalse);
    },
  );
}
