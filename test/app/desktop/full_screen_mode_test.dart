// Full screen mode while the app runs (plan 6A, ruling 6A-R12): what a change of
// the setting does to the player's flag and to the window, what the launch and
// an import leave to start-up, and a window that is slow or refuses.
//
// The window manager is answered at its channel and nothing touches a real
// window. It speaks through the same channel (`onEvent`): macOS says when a
// change of full screen is through, which the follower waits for. It is asked
// where it stands first, since it says nothing when it stands there already.
import 'dart:async' show Completer;

import 'package:flutter/foundation.dart'
    show TargetPlatform, debugDefaultTargetPlatformOverride;
import 'package:flutter/services.dart'
    show MethodCall, MethodChannel, PlatformException;
import 'package:flutter/widgets.dart' show Navigator;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show DeviceFacts;
import 'package:sky_data/sky_data.dart' show PrefKeys, Preferences;
import 'package:skystream/app/bootstrap/app_startup.dart';
import 'package:skystream/app/bootstrap/startup_phase.dart';
import 'package:skystream/app/desktop/full_screen_mode.dart';
import 'package:skystream/common/data/data_providers.dart';
import 'package:skystream/features/player/data/player_platform_service.dart'
    show fullScreenModeActive;
import 'package:talker/talker.dart' as talker_api show LogLevel;
import 'package:window_manager/window_manager.dart'
    show kWindowEventEnterFullScreen, kWindowEventLeaveFullScreen;

import '../../support/test_logging.dart';
import '../support/app_test_overrides.dart';
import '../support/test_preferences.dart';

const _window = MethodChannel('window_manager');

const _desktops = TargetPlatformVariant({
  TargetPlatform.windows,
  TargetPlatform.linux,
  TargetPlatform.macOS,
});

final _macOS = TargetPlatformVariant.only(TargetPlatform.macOS);

/// A start-up that stands where a test puts it.
class _Startup extends AppStartup {
  _Startup(this._first);

  final StartupPhase _first;

  @override
  StartupPhase build() => _first;

  void turn(StartupPhase phase) => state = phase;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  /// What the window was asked, in order: true for full screen.
  final asked = <bool>[];

  /// What the player's flag held when the window was asked.
  final flagThen = <bool>[];

  /// What the window does with a call before it answers.
  Future<void> Function(bool fullScreen)? onAsk;

  /// What the window waits for before it says where it stands.
  Future<void>? beforeStands;

  /// Whether the window is in full screen. AppKit says so from the start of the
  /// animation.
  var stands = false;

  setUp(() {
    asked.clear();
    flagThen.clear();
    onAsk = beforeStands = null;
    stands = false;
    messenger.setMockMethodCallHandler(_window, (call) async {
      if (call.method == 'isFullScreen') {
        await beforeStands;
        return stands;
      }
      if (call.method != 'setFullScreen') return null;
      final fullScreen =
          (call.arguments as Map<Object?, Object?>)['isFullScreen']! as bool;
      asked.add(fullScreen);
      flagThen.add(fullScreenModeActive.value);
      await onAsk?.call(fullScreen);
      stands = fullScreen;
      return null;
    });
  });

  tearDown(() {
    fullScreenModeActive.value = false;
    messenger.setMockMethodCallHandler(_window, null);
  });

  /// The window says that a change of full screen is through.
  Future<void> windowIs({required bool fullScreen}) {
    stands = fullScreen;
    return messenger.handlePlatformMessage(
      _window.name,
      _window.codec.encodeMethodCall(
        MethodCall('onEvent', {
          'eventName': fullScreen
              ? kWindowEventEnterFullScreen
              : kWindowEventLeaveFullScreen,
        }),
      ),
      (_) {},
    );
  }

  /// The follower over preferences that hold the setting as [stored], where
  /// start-up has set the player's flag to [flag] and stands at [phase].
  Future<({Preferences prefs, _Startup startup, ProviderContainer container})>
  follow(
    WidgetTester tester, {
    bool? stored,
    bool? flag,
    StartupPhase phase = const StartupReady(),
  }) async {
    final prefs = await testPreferences({'full_screen_mode': ?stored});
    fullScreenModeActive.value = stands = flag ?? stored ?? false;
    final startup = _Startup(phase);
    final container = ProviderContainer.test(
      overrides: [
        preferencesProvider.overrideWithValue(prefs),
        appStartupProvider.overrideWith(() => startup),
      ],
    )..listen(fullScreenModeFollowerProvider, (_, _) {});
    await tester.pump();
    return (prefs: prefs, startup: startup, container: container);
  }

  /// Start-up goes on to [phase], and the follower has heard of it: without a
  /// widget over it, a container runs a provider again on a timer, which a pump
  /// without a duration leaves waiting.
  Future<void> startUpIs(
    WidgetTester tester,
    _Startup startup,
    StartupPhase phase,
  ) {
    startup.turn(phase);
    return tester.pump(Duration.zero);
  }

  testWidgets(
    'a change reaches the player first and the window second, on and off',
    (tester) async {
      final run = await follow(tester);
      expect(asked, isEmpty);

      await run.prefs.set(PrefKeys.fullScreenMode, true);
      await tester.pump();
      expect(
        [asked, flagThen],
        [
          [true],
          [true],
        ],
      );
      await windowIs(fullScreen: true);
      await tester.pump();

      await run.prefs.set(PrefKeys.fullScreenMode, false);
      await tester.pump();
      expect(
        [asked, flagThen],
        [
          [true, false],
          [true, false],
        ],
      );
      await windowIs(fullScreen: false);
      await tester.pump();
    },
    variant: _desktops,
  );

  testWidgets('a setting that goes back to never set is off', (tester) async {
    final run = await follow(tester, stored: true);
    await run.prefs.set(PrefKeys.fullScreenMode, null);
    await tester.pump();
    expect(
      [asked, fullScreenModeActive.value],
      [
        [false],
        false,
      ],
    );
    await windowIs(fullScreen: false);
    await tester.pump();
  }, variant: _desktops);

  // After a restart of the app's root a second follower stands over the same
  // preferences.
  testWidgets('a follower that is gone follows nothing', (tester) async {
    final run = await follow(tester);
    run.container.dispose();
    await run.prefs.set(PrefKeys.fullScreenMode, true);
    await tester.pump();
    expect([asked, fullScreenModeActive.value], [isEmpty, false]);
  }, variant: _desktops);

  testWidgets('a launch with it on is left to start-up', (tester) async {
    await follow(tester, stored: true);
    expect([asked, fullScreenModeActive.value], [isEmpty, true]);
  }, variant: _desktops);

  testWidgets('a launch whose window could not be set up is caught up with', (
    tester,
  ) async {
    await follow(tester, stored: true, flag: false);
    expect(
      [asked, flagThen],
      [
        [true],
        [true],
      ],
    );
    await windowIs(fullScreen: true);
    await tester.pump();
  }, variant: _desktops);

  testWidgets(
    'a phone, a tablet and a TV follow nothing',
    (tester) async {
      final run = await follow(tester);
      await run.prefs.set(PrefKeys.fullScreenMode, true);
      await tester.pump();
      expect([asked, fullScreenModeActive.value], [isEmpty, false]);
    },
    variant: const TargetPlatformVariant({
      TargetPlatform.android,
      TargetPlatform.iOS,
    }),
  );

  testWidgets(
    'what an import brings is left to start-up, and a later change is '
    'followed',
    (tester) async {
      final run = await follow(tester, phase: const StartupMigrating(null));
      await run.prefs.set(PrefKeys.fullScreenMode, true);
      await tester.pump();
      expect([asked, fullScreenModeActive.value], [isEmpty, false]);

      // What start-up does once the import is done, the window included.
      fullScreenModeActive.value = stands = true;
      await startUpIs(tester, run.startup, const StartupReady());
      expect(asked, isEmpty);

      await run.prefs.set(PrefKeys.fullScreenMode, false);
      await tester.pump();
      expect(
        [asked, fullScreenModeActive.value],
        [
          [false],
          false,
        ],
      );
      await windowIs(fullScreen: false);
      await tester.pump();
    },
    variant: _desktops,
  );

  testWidgets('a change made while the storage could not be opened is caught '
      'up with', (tester) async {
    final run = await follow(
      tester,
      phase: StartupStorageFailed(StateError('a full disk')),
    );
    await run.prefs.set(PrefKeys.fullScreenMode, true);
    await tester.pump();
    expect(asked, isEmpty);

    await startUpIs(tester, run.startup, const StartupReady());
    expect(
      [asked, flagThen],
      [
        [true],
        [true],
      ],
    );
    await windowIs(fullScreen: true);
    await tester.pump();
  }, variant: _desktops);

  testWidgets(
    'a window that the person takes out of full screen stays out, and '
    'the setting stays on',
    (tester) async {
      final run = await follow(tester, stored: true);
      await windowIs(fullScreen: false);
      await tester.pump();
      expect(asked, isEmpty);
      expect(
        [fullScreenModeActive.value, run.prefs.peek(PrefKeys.fullScreenMode)],
        [true, true],
      );
    },
    variant: _desktops,
  );

  testWidgets('quick changes end on the last one, while the first is still '
      'being answered', (tester) async {
    final answer = Completer<void>();
    onAsk = (fullScreen) async {
      if (fullScreen) await answer.future;
    };
    final run = await follow(tester);
    await run.prefs.set(PrefKeys.fullScreenMode, true);
    await tester.pump();
    await run.prefs.set(PrefKeys.fullScreenMode, false);
    await tester.pump();
    expect(asked, [true]);

    answer.complete();
    await tester.pump();
    await windowIs(fullScreen: true);
    await tester.pump();
    expect(asked, [true, false]);
    await windowIs(fullScreen: false);
    await tester.pump();
  }, variant: _desktops);

  testWidgets('a change taken back before the window is done asks for nothing '
      'more', (tester) async {
    final answer = Completer<void>();
    onAsk = (_) => answer.future;
    final run = await follow(tester);
    for (final on in [true, false, true]) {
      await run.prefs.set(PrefKeys.fullScreenMode, on);
      await tester.pump();
    }
    answer.complete();
    await tester.pump();
    await windowIs(fullScreen: true);
    await tester.pump();
    expect(
      [asked, fullScreenModeActive.value],
      [
        [true],
        true,
      ],
    );
  }, variant: _desktops);

  testWidgets('macOS gets the next change once it says that the window is '
      'through with the last', (tester) async {
    final run = await follow(tester);
    await run.prefs.set(PrefKeys.fullScreenMode, true);
    await tester.pump();
    await run.prefs.set(PrefKeys.fullScreenMode, false);
    await tester.pump(const Duration(milliseconds: 700));
    // AppKit cannot take a second change while it animates the first.
    expect(
      [asked, fullScreenModeActive.value],
      [
        [true],
        false,
      ],
    );

    await windowIs(fullScreen: true);
    await tester.pump();
    expect(asked, [true, false]);
    await windowIs(fullScreen: false);
    await tester.pump();
  }, variant: _macOS);

  testWidgets('macOS is asked for nothing where the window stands already, and '
      'the next change waits for nothing', (tester) async {
    final run = await follow(tester);
    // The person's own doing, by the window's button.
    await windowIs(fullScreen: true);
    await run.prefs.set(PrefKeys.fullScreenMode, true);
    await tester.pump();
    expect([asked, fullScreenModeActive.value], [isEmpty, true]);

    await run.prefs.set(PrefKeys.fullScreenMode, false);
    await tester.pump();
    expect(asked, [false]);
    await windowIs(fullScreen: false);
    await tester.pump();
  }, variant: _macOS);

  testWidgets(
    "a window that goes on moving past the limit: its late word isn't the next "
    "change's, which is asked for again, as it was lost on the moving window",
    (tester) async {
      final run = await follow(tester);
      await run.prefs.set(PrefKeys.fullScreenMode, true);
      await tester.pump();
      await run.prefs.set(PrefKeys.fullScreenMode, false);
      await tester.pump(const Duration(seconds: 2));
      expect(asked, [true, false]);

      await windowIs(fullScreen: true);
      await run.prefs.set(PrefKeys.fullScreenMode, true);
      await tester.pump();
      expect(asked, [true, false, false]);
      await windowIs(fullScreen: false);
      await tester.pump();
      expect(asked, [true, false, false, true]);

      // The person's own doing says that word too, and nothing is undone.
      await windowIs(fullScreen: false);
      await tester.pump();
      expect(asked, [true, false, false, true]);
      await windowIs(fullScreen: true);
      await tester.pump();
    },
    variant: _macOS,
  );

  testWidgets(
    'a change that was taken back while the window still went on from the one '
    'before is not asked for again',
    (tester) async {
      final run = await follow(tester);
      await run.prefs.set(PrefKeys.fullScreenMode, true);
      await tester.pump(const Duration(seconds: 2));
      await run.prefs.set(PrefKeys.fullScreenMode, false);
      await tester.pump();
      await run.prefs.set(PrefKeys.fullScreenMode, true);
      await tester.pump();
      expect(asked, [true, false]);

      await windowIs(fullScreen: true);
      await tester.pump();
      expect(
        [asked, fullScreenModeActive.value],
        [
          [true, false],
          true,
        ],
      );
    },
    variant: _macOS,
  );

  testWidgets(
    'a window that says only after the limit where it stands is asked '
    'for no change that has been taken back',
    (tester) async {
      final answer = Completer<void>();
      beforeStands = answer.future;
      final run = await follow(tester);
      await run.prefs.set(PrefKeys.fullScreenMode, true);
      await tester.pump(const Duration(seconds: 2));
      beforeStands = null;
      await run.prefs.set(PrefKeys.fullScreenMode, false);
      await tester.pump();
      answer.complete();
      await tester.pump();
      expect([asked, fullScreenModeActive.value], [isEmpty, false]);
    },
    variant: _macOS,
  );

  testWidgets(
    'Windows and Linux are done when they answer',
    (tester) async {
      final run = await follow(tester);
      await run.prefs.set(PrefKeys.fullScreenMode, true);
      await tester.pump();
      await run.prefs.set(PrefKeys.fullScreenMode, false);
      await tester.pump();
      expect(asked, [true, false]);
    },
    variant: const TargetPlatformVariant({
      TargetPlatform.windows,
      TargetPlatform.linux,
    }),
  );

  for (final (name, platform, silent) in [
    ('Windows never answers', TargetPlatform.windows, true),
    ('Linux never answers', TargetPlatform.linux, true),
    ('macOS never answers', TargetPlatform.macOS, true),
    ('macOS never says that it is through', TargetPlatform.macOS, false),
  ]) {
    testLogging('$name: the next change waits two seconds at the most, and the '
        'log has a line', (tester) async {
      if (silent) onAsk = (_) => Completer<void>().future;
      debugDefaultTargetPlatformOverride = platform;
      try {
        final run = await follow(tester);
        await run.prefs.set(PrefKeys.fullScreenMode, true);
        await tester.pump();
        stands = true;
        onAsk = null;
        await run.prefs.set(PrefKeys.fullScreenMode, false);
        await tester.pump(const Duration(milliseconds: 1999));
        expect(asked, [true]);
        await tester.pump(const Duration(milliseconds: 1));
        expect(asked, [true, false]);
        expect(loggedMessages(talker_api.LogLevel.warning), [
          'Full screen: the window did not follow (TimeoutException)',
        ]);
        await windowIs(fullScreen: false);
        await tester.pump();
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });
  }

  testLogging('a window that refuses is logged by the type of its error, and '
      'the next change is asked for all the same', (tester) async {
    onAsk = (_) async =>
        throw PlatformException(code: 'refused', message: 'window 4711');
    // Set and put back in the body: the binding checks it before the tear-downs
    // run.
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      final run = await follow(tester);
      await run.prefs.set(PrefKeys.fullScreenMode, true);
      await tester.pump();
      expect(loggedMessages(talker_api.LogLevel.warning), [
        'Full screen: the window did not follow (PlatformException)',
      ]);
      expect(fullScreenModeActive.value, isTrue);

      onAsk = null;
      await run.prefs.set(PrefKeys.fullScreenMode, false);
      await tester.pump();
      expect(
        [asked, fullScreenModeActive.value],
        [
          [true, false],
          false,
        ],
      );
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('the app follows it from its first frame on', (tester) async {
    await pumpApp(
      tester,
      facts: const DeviceFacts(
        isTv: false,
        isDesktopOs: true,
        osLowRamFlag: false,
        is32BitUserland: false,
        totalRamMb: 8192,
      ),
    );
    expect(asked, isEmpty);

    final container = ProviderScope.containerOf(
      tester.element(find.byType(Navigator)),
    );
    await container
        .read(preferencesProvider)
        .set(PrefKeys.fullScreenMode, true);
    await tester.pump();
    expect(
      [asked, flagThen],
      [
        [true],
        [true],
      ],
    );
    await windowIs(fullScreen: true);
    await tester.pump();
  }, variant: _macOS);
}
