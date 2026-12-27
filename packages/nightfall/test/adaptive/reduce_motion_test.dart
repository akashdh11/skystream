import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart';

void main() {
  testWidgets('either platform flag turns Reduce Motion on', (tester) async {
    late BuildContext ctx;
    await tester.pumpWidget(
      Builder(
        builder: (c) {
          ctx = c;
          return const SizedBox();
        },
      ),
    );
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    expect(reduceMotionOf(ctx), isFalse);
    for (final (name, flags) in const [
      (
        'Android: Remove animations',
        FakeAccessibilityFeatures(disableAnimations: true),
      ),
      ('iOS: Reduce Motion', FakeAccessibilityFeatures(reduceMotion: true)),
    ]) {
      tester.platformDispatcher.accessibilityFeaturesTestValue = flags;
      await tester.pump();
      expect(reduceMotionOf(ctx), isTrue, reason: name);
    }
  });

  // Plan 3C, Ruling 3C-14: iOS's Reduce Motion reaches the media query, which
  // tells the widgets that read it.
  testWidgets(
    'a widget that reads reduceMotionOf rebuilds when MediaQueryData.reduceMotion changes',
    (tester) async {
      var builds = 0;
      late bool reduced;
      final on = ValueNotifier(false);
      addTearDown(on.dispose);
      await tester.pumpWidget(
        ValueListenableBuilder<bool>(
          valueListenable: on,
          builder: (_, value, probe) => MediaQuery(
            data: MediaQueryData(reduceMotion: value),
            child: probe!,
          ),
          // The same probe every time, so only what it depends on rebuilds it.
          child: Builder(
            builder: (context) {
              builds++;
              reduced = reduceMotionOf(context);
              return const SizedBox();
            },
          ),
        ),
      );
      expect((builds, reduced), (1, false));
      on.value = true;
      await tester.pump();
      expect((builds, reduced), (2, true), reason: 'Reduce Motion turned on');
      on.value = false;
      await tester.pump();
      expect((builds, reduced), (3, false), reason: 'and off again');
    },
  );

  testWidgets(
    "reduceMotionOf is still true for disableAnimations alone and for the view's reduceMotion alone",
    (tester) async {
      late BuildContext ctx;
      Widget under(MediaQueryData data) => MediaQuery(
        data: data,
        child: Builder(
          builder: (c) {
            ctx = c;
            return const SizedBox();
          },
        ),
      );
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      // The view says nothing, and a media query in between says neither.
      await tester.pumpWidget(under(const MediaQueryData()));
      expect(reduceMotionOf(ctx), isFalse, reason: 'neither');
      await tester.pumpWidget(
        under(const MediaQueryData(disableAnimations: true)),
      );
      expect(reduceMotionOf(ctx), isTrue, reason: 'disableAnimations alone');
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(reduceMotion: true);
      await tester.pumpWidget(under(const MediaQueryData()));
      expect(
        reduceMotionOf(ctx),
        isTrue,
        reason: "the view's reduceMotion alone",
      );
    },
  );
}
