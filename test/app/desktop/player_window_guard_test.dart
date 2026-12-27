/// The app's window beside the player's: the guard, over a window manager that
/// answers at its channel and an engine whose window is a fake.
library;

import 'dart:async';

import 'package:flutter/scheduler.dart' show SchedulerBinding;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';
import 'package:sky_player_platform_interface/testing.dart';
import 'package:skystream/app/desktop/app_binding.dart';
import 'package:skystream/app/desktop/desktop_window.dart'
    show focusRunningWindow, windowInFrontOfApp;
import 'package:skystream/app/desktop/player_window_guard.dart';
import 'package:skystream/app/desktop/window_state.dart';
import 'package:skystream/app/shell/desktop_platform.dart'
    show debugWaylandSession;
import 'package:skystream/common/data/data_providers.dart';
import 'package:skystream/features/player/application/film_window.dart';

import '../support/fake_window_manager.dart';
import '../support/test_preferences.dart';

class _Binding extends AutomatedTestWidgetsFlutterBinding
    with AppBehindFilmBinding {}

const _both = TargetPlatformVariant({
  TargetPlatform.windows,
  TargetPlatform.linux,
});
final _windows = TargetPlatformVariant.only(TargetPlatform.windows);
final _linux = TargetPlatformVariant.only(TargetPlatform.linux);

void main() {
  final binding = _Binding();
  late FakeWindowManager app;
  late FakePlayerEngine engine;
  late ProviderContainer container;
  late FilmWindow film;

  FakeEngineWindow player() => engine.window!;

  /// The guard, in an app whose window is [window].
  Future<void> start(WidgetTester tester, FakeWindowManager window) async {
    debugWaylandSession = false;
    app = window..install();
    container = ProviderContainer(
      overrides: [
        preferencesProvider.overrideWithValue(await testPreferences()),
      ],
    )..listen(playerWindowGuardProvider, (_, _) {});
    engine = FakePlayerEngine(
      capabilities: FakePlayerEngine.everything.copyWith(
        ownsWindow: true,
        controlsDrawnByEngine: true,
      ),
    );
    addTearDown(() async {
      container.dispose();
      FakeWindowManager.remove();
      debugWaylandSession = null;
      expect(windowInFrontOfApp, isNull);
      expect(binding.isBehindFilm, isFalse);
      await FakeWindowManager.say(AppLifecycleState.resumed);
    });
  }

  /// Lets what was asked for happen, in less time than the watch takes.
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  /// The player opens.
  Future<void> begin(WidgetTester tester) async {
    film = FilmWindow(engine);
    container.read(filmWindowProvider)!.value = film;
    unawaited(film.begin(title: 'A film'));
    await settle(tester);
  }

  /// The player opens and shows its first picture.
  Future<void> play(WidgetTester tester) async {
    await begin(tester);
    engine.becomeReady(duration: const Duration(minutes: 1));
    await settle(tester);
  }

  /// The viewer leaves the player.
  Future<void> leave(WidgetTester tester) async {
    container.read(filmWindowProvider)!.value = null;
    unawaited(film.leave());
    await settle(tester);
  }

  testWidgets('without such a player it asks for nothing', variant: _both, (
    tester,
  ) async {
    await start(tester, FakeWindowManager());
    expect(container.read(playerWindowGuardProvider), isNotNull);
    await tester.pump(const Duration(minutes: 1));
    expect(app.asked, 0);
  });

  testWidgets(
    'macOS has none',
    variant: TargetPlatformVariant.only(TargetPlatform.macOS),
    (tester) async {
      await start(tester, FakeWindowManager());
      expect(container.read(playerWindowGuardProvider), isNull);
    },
  );

  testWidgets(
    'the player comes up where the app is, to the pixel, and the app '
    'comes back where that was',
    variant: _windows,
    (tester) async {
      const from = WindowFrame(x: 101, y: 51, width: 801, height: 603);
      const to = WindowFrame(x: -1203, y: 81, width: 963, height: 541);
      await start(tester, FakeWindowManager()..frame = from);
      await play(tester);
      expect(
        player().calls,
        contains(startsWith('place:frame=101,51,801x603:fullscreen=false')),
      );
      expect(app.calls, ['hide']);
      unawaited(player().place(frame: to));
      await leave(tester);
      expect(app.visible, isTrue);
      expect(app.frame, to);
      expect(player().isVisible, isFalse);
    },
  );

  testWidgets(
    'the app counts as in front as long as it is hidden for the '
    'player',
    variant: _linux,
    (tester) async {
      await start(tester, FakeWindowManager(linux: true));
      await FakeWindowManager.say(AppLifecycleState.resumed);
      final heard = <AppLifecycleState>[];
      final listener = AppLifecycleListener(onStateChange: heard.add);
      addTearDown(listener.dispose);
      await play(tester);
      expect(app.visible, isFalse);
      expect(binding.lifecycleState, AppLifecycleState.inactive);
      expect(binding.framesEnabled, isTrue);
      await leave(tester);
      expect(binding.lifecycleState, AppLifecycleState.resumed);
      expect(heard, isNot(contains(AppLifecycleState.hidden)));
      // From here on a hidden window is a hidden app again.
      await FakeWindowManager.say(AppLifecycleState.hidden);
      expect(heard.last, AppLifecycleState.hidden);
    },
  );

  testWidgets(
    'on Linux what changes in the app is drawn behind the player, and not in '
    'an app that is hidden for itself',
    variant: _linux,
    (tester) async {
      late StateSetter change;
      var drawn = 'nothing';
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: StatefulBuilder(
            builder: (_, setState) {
              change = setState;
              return Text(drawn);
            },
          ),
        ),
      );
      await start(tester, FakeWindowManager(linux: true));
      await FakeWindowManager.say(AppLifecycleState.resumed);
      await play(tester);
      await FakeWindowManager.say(AppLifecycleState.hidden);
      expect(app.visible, isFalse);
      expect(SchedulerBinding.instance.framesEnabled, isTrue);
      change(() => drawn = 'behind the player');
      await tester.pump();
      expect(find.text('behind the player'), findsOneWidget);

      await leave(tester);
      await FakeWindowManager.say(AppLifecycleState.hidden);
      expect(SchedulerBinding.instance.framesEnabled, isFalse);
      change(() => drawn = 'hidden');
      await tester.pump();
      expect(find.text('hidden'), findsNothing);
    },
  );

  testWidgets(
    'the player of an app that was maximized before its first film goes back '
    'to the size that this had',
    variant: _both,
    (tester) async {
      await start(tester, FakeWindowManager());
      unawaited(
        app.moveTo(const WindowFrame(x: 40, y: 40, width: 640, height: 360)),
      );
      await settle(tester);
      app.maximized = true;
      await play(tester);
      expect(
        player().calls,
        contains(startsWith('place:frame=40,40,640x360:fullscreen=false')),
      );
      expect(player().isMaximized, isTrue);
      await leave(tester);
    },
  );

  // Full screen mode fills the screen as the app starts, before anybody could see
  // how large the window was.
  // At the test's scale of 3 a new window of the app's is 3840 by 2160.
  for (final (screen, frame) in const [
    (WindowFrame(x: 0, y: 0, width: 5760, height: 3240), '960,540,3840x2160'),
    // It doesn't fit there.
    (WindowFrame(x: 0, y: 0, width: 1920, height: 1080), '320,180,1280x720'),
  ]) {
    testWidgets(
      'the player of an app that has only ever filled the screen goes back to '
      'a window in the middle of it: ${screen.width} pixels',
      variant: _both,
      (tester) async {
        final window = FakeWindowManager()
          ..screen = screen
          ..fullscreen = true;
        await start(tester, window);
        await play(tester);
        expect(
          player().calls,
          contains(startsWith('place:frame=$frame:fullscreen=true')),
        );
        await leave(tester);
      },
    );
  }

  testWidgets(
    'as does that of an app that fills another screen than its window was on',
    variant: _both,
    (tester) async {
      await start(tester, FakeWindowManager());
      unawaited(
        app.moveTo(const WindowFrame(x: -900, y: 40, width: 640, height: 360)),
      );
      await settle(tester);
      app.fullscreen = true;
      await play(tester);
      expect(
        player().calls,
        contains(startsWith('place:frame=640,360,640x360:fullscreen=true')),
      );
      await leave(tester);
    },
  );

  testWidgets('maximized goes over, and ends in both', variant: _both, (
    tester,
  ) async {
    await start(tester, FakeWindowManager()..maximized = true);
    await play(tester);
    expect(player().isMaximized, isTrue);
    player().change(maximized: false);
    unawaited(
      player().place(
        frame: const WindowFrame(x: 40, y: 40, width: 640, height: 360),
      ),
    );
    await leave(tester);
    expect(app.maximized, isFalse);
    expect(app.frame, const WindowFrame(x: 40, y: 40, width: 640, height: 360));
  });

  testWidgets(
    'maximized in the player, the app comes back maximized',
    variant: _both,
    (tester) async {
      await start(tester, FakeWindowManager());
      await play(tester);
      player().change(maximized: true);
      await leave(tester);
      expect(app.maximized, isTrue);
    },
  );

  testWidgets(
    'an app that was minimized meanwhile comes back up',
    variant: _both,
    (tester) async {
      await start(tester, FakeWindowManager()..minimized = true);
      await play(tester);
      expect(app.visible, isFalse);
      await leave(tester);
      expect((app.visible, app.minimized), (true, false));
    },
  );

  group('a second start', () {
    testWidgets(
      'brings the film forward, and the app stays hidden',
      variant: _both,
      (tester) async {
        await start(tester, FakeWindowManager());
        await play(tester);
        app.calls.clear();
        unawaited(focusRunningWindow());
        await settle(tester);
        expect(player().calls.last, 'focus');
        expect(app.calls, isEmpty);
        await leave(tester);
      },
    );

    testWidgets(
      'brings the app forward before the film has a picture, and '
      'after it',
      variant: _both,
      (tester) async {
        await start(tester, FakeWindowManager());
        await begin(tester);
        unawaited(focusRunningWindow());
        await settle(tester);
        expect(app.calls, ['show', 'focus']);
        engine.becomeReady(duration: const Duration(minutes: 1));
        await settle(tester);
        expect(app.visible, isFalse);
        await leave(tester);
        app.calls.clear();
        unawaited(focusRunningWindow());
        await settle(tester);
        expect(app.calls, ['show', 'focus']);
        expect(player().calls, isNot(contains('focus')));
      },
    );
  });

  group('Stay on Top', () {
    testWidgets(
      'goes over, follows a change, and comes back with it',
      variant: _both,
      (tester) async {
        await start(tester, FakeWindowManager());
        final pin = container.read(alwaysOnTopProvider.notifier);
        unawaited(pin.toggle());
        await settle(tester);
        List<String> told() => [
          for (final call in player().calls)
            if (call.startsWith('stay-on-top:')) call,
        ];
        await play(tester);
        expect(told(), hasLength(1));
        expect(told().last, endsWith('true'));

        unawaited(pin.toggle());
        await settle(tester);
        expect(told().last, endsWith('false'));
        // As if the system hadn't told a hidden window.
        app.onTop = true;
        await leave(tester);
        expect(app.onTop, isFalse);
      },
    );

    testWidgets(
      "is changed and told in the film's window too",
      variant: _both,
      (tester) async {
        await start(tester, FakeWindowManager());
        await play(tester);
        final keeper = film.keeper!;
        expect(keeper.staysOnTop!.value, isFalse);
        unawaited(keeper.toggleStayOnTop());
        await settle(tester);
        expect(keeper.staysOnTop!.value, isTrue);
        expect(container.read(alwaysOnTopProvider), isTrue);
        expect(player().calls, contains('stay-on-top:true'));
        await leave(tester);
        expect(app.onTop, isTrue);
      },
    );

    testWidgets('is left alone on Wayland, which has none', variant: _linux, (
      tester,
    ) async {
      await start(tester, FakeWindowManager(linux: true));
      debugWaylandSession = true;
      container.invalidate(playerWindowGuardProvider);
      container.read(playerWindowGuardProvider);
      unawaited(container.read(alwaysOnTopProvider.notifier).toggle());
      await settle(tester);
      app.calls.clear();
      await play(tester);
      expect(film.keeper!.staysOnTop, isNull);
      await leave(tester);
      expect(player().calls, isNot(contains('stay-on-top:true')));
      expect(app.calls, isNot(contains(startsWith('onTop'))));
    });
  });

  group('a window manager that refuses', () {
    testWidgets('to hide the app leaves it beside the film', variant: _both, (
      tester,
    ) async {
      await start(tester, FakeWindowManager()..refuses.add('hide'));
      await play(tester);
      expect(app.visible, isTrue);
      await leave(tester);
      expect(app.visible, isTrue);
      expect(player().isVisible, isFalse);
    });

    testWidgets(
      'to show it is asked until it does, also after the player has '
      'gone',
      variant: _both,
      (tester) async {
        await start(tester, FakeWindowManager());
        await play(tester);
        app.refuses.add('show');
        await leave(tester);
        expect(app.visible, isFalse);
        unawaited(engine.dispose());
        app.refuses.clear();
        await tester.pump(const Duration(seconds: 2));
        await settle(tester);
        expect(app.visible, isTrue);
        // And then it rests.
        final asked = app.asked;
        await tester.pump(const Duration(minutes: 1));
        expect(app.asked, asked);
      },
    );

    testWidgets('to move it shows it where it is', variant: _both, (
      tester,
    ) async {
      await start(tester, FakeWindowManager());
      await play(tester);
      unawaited(
        player().place(
          frame: const WindowFrame(x: 9, y: 9, width: 640, height: 360),
        ),
      );
      app.refuses.add('setBounds');
      await leave(tester);
      expect(app.visible, isTrue);
    });
  });
}
