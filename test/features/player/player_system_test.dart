/// What the player asks of the device around it.
library;

import 'dart:async' show unawaited;

import 'package:flutter/widgets.dart'
    show AppLifecycleState, Navigator, PageRouteBuilder, SizedBox;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_platform_interface/testing.dart';
import 'package:skystream/features/player/data/classic_player_system.dart';
import 'package:skystream/features/player/presentation/screen/player_screen.dart';

import 'support/neutral_player_harness.dart';
import 'support/recording_player_system.dart';
import 'vlc_screen_harness.dart';

void main() {
  setUp(installEngineMocks);
  tearDown(removeEngineMocks);

  testWidgets(
    'leaving hands the orientation and the system bars back once, and lets the '
    'display sleep',
    variant: texturePlatform,
    (tester) async {
      final system = RecordingPlayerSystem();
      final engine = FakePlayerEngine();
      await pumpPlayerOn(
        tester,
        engine,
        pushed: true,
        overrides: [
          playerSystemFactoryProvider.overrideWithValue(() => system),
        ],
      );
      await firstFrame(tester, engine);

      int asked(String what) => system.log.where((call) => call == what).length;
      expect(
        system.log,
        containsAllInOrder(['keepScreenOn(true)', 'hideSystemUi', 'attachPip']),
      );
      expect(asked('restoreOrientation') + asked('restoreSystemUi'), 0);

      // Before the pop, so the page below turns with the route's exit.
      final navigator = Navigator.of(tester.element(find.byType(PlayerScreen)));
      await sendBack(tester);
      // Past the window in which a second delivery is taken for an echo.
      await tester.pump(const Duration(milliseconds: 400));
      await sendBack(tester);
      expect(asked('restoreOrientation'), 1);
      expect(asked('restoreSystemUi'), 1);
      expect(
        asked('detachPip'),
        0,
        reason: 'the route is still on its way out',
      );
      await settle(tester);
      expect(navigator.canPop(), isFalse);
      expect(find.byType(PlayerScreen), findsNothing);

      expect(asked('restoreOrientation'), 1);
      expect(asked('restoreSystemUi'), 1);
      expect(asked('restoreFullscreen'), 1);
      expect(asked('detachPip'), 1);
      expect(system.log.last, 'keepScreenOn(false)');
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'what stands over the player before its first picture is held as the viewer '
    'likes, until it has gone',
    variant: texturePlatform,
    (tester) async {
      final system = RecordingPlayerSystem();
      final engine = FakePlayerEngine();
      await pumpPlayerOn(
        tester,
        engine,
        pushed: true,
        overrides: [
          playerSystemFactoryProvider.overrideWithValue(() => system),
        ],
      );
      final navigator = Navigator.of(tester.element(find.byType(PlayerScreen)));
      system.log.clear();
      unawaited(
        navigator.push(
          PageRouteBuilder<void>(pageBuilder: (_, _, _) => const SizedBox()),
        ),
      );
      await settle(tester);
      expect(system.log, contains('restoreOrientation for now'));
      expect(system.log, isNot(contains('restoreOrientation')));
      navigator.pop();
      await settle(tester);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'the system bars that a dialog of the system brought back go with it',
    variant: texturePlatform,
    (tester) async {
      final system = RecordingPlayerSystem();
      final engine = FakePlayerEngine();
      await pumpPlayerOn(
        tester,
        engine,
        pushed: true,
        overrides: [
          playerSystemFactoryProvider.overrideWithValue(() => system),
        ],
      );
      await firstFrame(tester, engine);
      int hidden() => system.log.where((call) => call == 'hideSystemUi').length;
      expect(hidden(), 1);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      await tester.pump();
      expect(hidden(), 1);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect(hidden(), 2);

      // On the way out they are the page's below. The first Back hides the
      // player's own bars.
      await sendBack(tester);
      await tester.pump(const Duration(milliseconds: 400));
      await sendBack(tester);
      expect(system.log, contains('restoreSystemUi'));
      tester.binding
        ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
        ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await settle(tester);
      expect(hidden(), 2);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
