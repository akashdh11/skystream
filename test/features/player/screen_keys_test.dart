import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:skystream/core/providers/device_info_provider.dart';
import 'package:skystream/features/player/application/player_capabilities.dart';
import 'package:skystream/features/player/application/player_session.dart';
import 'package:skystream/features/player/application/player_ui_controller.dart'
    show ChromeMode;
import 'package:skystream/features/player/data/player_platform_service.dart'
    show fullScreenModeActive;
import 'package:skystream/features/player/presentation/input/film_focus.dart'
    show FocusOnBars;
import 'package:skystream/features/player/presentation/player_keys.dart';
import 'package:skystream/features/player/presentation/view_models/player_stops.dart';
import 'package:skystream/features/player/presentation/view_models/startup_model.dart';
import 'package:skystream/features/settings/presentation/player_settings_provider.dart'
    show PlayerSettings;

import 'support/played_film.dart';
import 'support/engine_driver.dart';
import 'support/player_finders.dart';
import 'vlc_screen_harness.dart';

const DeviceProfile _tv = DeviceProfile(isTv: true);
const DeviceProfile _desktop = DeviceProfile(isDesktopOS: true);
const DeviceProfile _phone = DeviceProfile();

/// Asked for full screen, and whether the window is in it.
const MethodChannel _windowChannel = MethodChannel('window_manager');

/// What each key of a remote, a keyboard and a game controller does while the
/// player is up: what the engine and the window are told, whether the bars
/// come up, where the focus goes.
///
/// It names no widget of the controls, so it holds for whatever replaces them.
/// The rules themselves, for every key and every place of the focus, are in
/// player_shortcuts_test.dart: here they reach the engine and the window.
///
/// What the tables call the effects: [playbackEffects].
///
/// Not here:
///  * Back: screen_back_test.dart.
///  * The keys of the cards over the picture: tv_overlay_focus_test.dart.
///  * F on a television or a phone. Whether there is a window is the
///    platform's to say, and this harness always runs as a desktop's.
void main() => onEveryEngine(_cases);

void _cases() {
  late PlayedFilm film;

  /// The window: what it was asked for, and whether it is full screen.
  late List<MethodCall> window;
  late bool fullScreen;

  setUp(() {
    film = PlayedFilm();
    installEngineMocks(film: film);
    window = <MethodCall>[];
    fullScreen = false;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_windowChannel, (call) async {
          if (call.method == 'isFullScreen') return fullScreen;
          if (call.method == 'setFullScreen') window.add(call);
          return null;
        });
  });

  tearDown(() {
    fullScreenModeActive.value = false;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_windowChannel, null);
    removeEngineMocks();
  });

  String? focused() => FocusManager.instance.primaryFocus?.debugLabel;

  bool focusInBars(WidgetTester tester) =>
      filmControls(tester).focus.onBars != null;

  /// A film a minute in, its bars hidden and the focus parked on the key sink.
  /// [also] is what the engine reports besides.
  Future<void> hideBars(
    WidgetTester tester, {
    int position = 60000,
    Map<String, Object?> also = const <String, Object?>{},
  }) async {
    await sendEvent(tester, <String, Object?>{
      ...snapshot(position: position, duration: 300000),
      ...also,
    });
    await tester.pump(const Duration(seconds: 4));
    expect(chromeShown(tester), isFalse);
    expect(focused(), PlayerKeys.keySinkFocus);
    forgetCalls();
  }

  // Remote, bars hidden.

  testWidgets(
    'TV, bars hidden: Left and Right seek by the seek step and bring up the '
    'seek bar alone',
    variant: texturePlatform,
    (tester) async {
      await pumpPlayer(tester);
      await hideBars(tester);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pump(seekHeard);
      expect(placesSought(), <int>[70000]);
      // Never two at a time: the next one waits for this one to arrive.
      await sendEvent(tester, snapshot(position: 70000, duration: 300000));
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.pump(seekHeard);
      expect(placesSought(), <int>[70000, 60000]);
      expect(filmControls(tester).mode.value, ChromeMode.seekBar);
      await sendEvent(
        tester,
        snapshot(state: 'paused', position: 60000, duration: 300000),
      );
    },
  );

  testWidgets(
    'TV, bars hidden: the seek bar stays for as long as the film waits at the '
    'place it was sent to',
    variant: texturePlatform,
    (tester) async {
      await pumpPlayer(tester);
      await hideBars(tester);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pump(seekHeard);
      await sendEvent(
        tester,
        snapshot(state: 'buffering', position: 70000, duration: 300000),
      );
      // Shorter than what the player gives a server before it tries again.
      for (var second = 0; second < 6; second++) {
        await tester.pump(const Duration(seconds: 1));
        expect(filmControls(tester).mode.value, ChromeMode.seekBar);
      }
      await sendEvent(tester, snapshot(position: 71000, duration: 300000));
      await tester.pump(const Duration(seconds: 3));
      await tester.pump(const Duration(seconds: 1));
      expect(filmControls(tester).mode.value, ChromeMode.hidden);
      await sendEvent(
        tester,
        snapshot(state: 'paused', position: 71000, duration: 300000),
      );
    },
  );

  testWidgets(
    'TV, bars hidden: OK pauses and shows the bars on play/pause',
    variant: texturePlatform,
    (tester) async {
      await pumpPlayer(tester);
      await hideBars(tester);
      // Only Android's table in flutter_test has a remote's OK.
      await tester.sendKeyEvent(LogicalKeyboardKey.select, platform: 'android');
      await tester.pump();
      await tester.pump();
      expect(chromeShown(tester), isTrue);
      expect(focused(), PlayerKeys.playPauseFocus);
      expect((playsAsked(), pausesAsked()), (0, 1));
      await sendEvent(
        tester,
        snapshot(state: 'paused', position: 60000, duration: 300000),
      );
    },
  );

  testWidgets(
    'TV: media play/pause toggles and L seeks forward at any time',
    variant: texturePlatform,
    (tester) async {
      await pumpPlayer(tester);
      await hideBars(tester);
      await tester.sendKeyEvent(LogicalKeyboardKey.mediaPlayPause);
      await tester.pump();
      expect(pausesAsked(), 1);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyL);
      await tester.pump(seekHeard);
      expect(placesSought(), <int>[70000]);
      expect(
        chromeShown(tester),
        isTrue,
        reason: 'what pauses brings the bars, and L leaves them',
      );
      await sendEvent(
        tester,
        snapshot(state: 'paused', position: 70000, duration: 300000),
      );
    },
  );

  // Keyboard, bars up.

  testWidgets(
    'desktop: bare arrows seek by 10 s and step volume by 5 with the bars up; '
    'M mutes and M again restores',
    variant: texturePlatform,
    (tester) async {
      await pumpPlayer(tester, isTv: false, profile: _desktop);
      await sendEvent(tester, snapshot(position: 60000, duration: 300000));
      forgetCalls();
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pump(seekHeard);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyM);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyM);
      await tester.pump();
      expect(placesSought(), <int>[70000]);
      expect(volumesAsked(), <int>[105, 0, 105]);
      expect(chromeShown(tester), isTrue);
      await sendEvent(
        tester,
        snapshot(state: 'paused', position: 70000, duration: 300000),
      );
    },
  );

  testWidgets(
    'desktop: a tapped Space toggles on release; a held Space plays at 2x '
    'until release',
    variant: texturePlatform,
    (tester) async {
      await pumpPlayer(tester, isTv: false, profile: _desktop);
      await sendEvent(tester, snapshot(position: 60000, duration: 300000));
      forgetCalls();
      await tester.sendKeyDownEvent(LogicalKeyboardKey.space);
      expect(pausesAsked(), 0, reason: 'the down press only claims the key');
      await tester.sendKeyUpEvent(LogicalKeyboardKey.space);
      await tester.pump();
      expect(pausesAsked(), 1);
      await sendEvent(tester, snapshot(position: 61000, duration: 300000));
      forgetCalls();
      await tester.sendKeyDownEvent(LogicalKeyboardKey.space);
      await tester.sendKeyRepeatEvent(LogicalKeyboardKey.space);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.space);
      await tester.pump();
      expect(speedsAsked(), <double>[2.0, 1.0]);
      expect(pausesAsked(), 0);
      await sendEvent(
        tester,
        snapshot(state: 'paused', position: 61000, duration: 300000),
      );
    },
  );

  // Every key by itself: a table of key and effect for each state.

  /// Each call to the engine and the window since they were last cleared, as
  /// its name and its values. Questions to the engine are left out.
  String told() => [
    ...playbackEffects(),
    for (final call in [...film.deviceCalls, ...window])
      if (!call.method.startsWith('get'))
        [
          call.method,
          for (final MapEntry(:key, :value)
              in (call.arguments as Map<Object?, Object?>).entries)
            if (key != 'viewId')
              value is double ? double.parse(value.toStringAsFixed(3)) : value,
        ].join(' '),
  ].join(', ');

  /// What [key] does when it is pressed, held for [repeats] repeats and let go:
  ///  * what the engine and the window were [told];
  ///  * `bars hidden`, if they are so afterwards;
  ///  * `not taken`, if the press went back to the system. Arrows and Tab never
  ///    do: the focus system takes those the player leaves.
  ///
  /// `nothing` is a press that did none of these.
  ///
  /// The repeats are a second apart, and the film has arrived before each: it is
  /// then a step of its own to the engine, and a hold of three outlasts the
  /// bars. [system] is whose volume keys these are.
  Future<String> press(
    WidgetTester tester,
    LogicalKeyboardKey key, {
    int repeats = 0,
    TargetPlatform system = TargetPlatform.windows,
  }) async {
    forgetCalls();
    film.deviceCalls.clear();
    window.clear();

    // [system] only while the key is on its way: the rest of the screen is
    // built for the variant's Windows.
    Future<bool> send(Future<bool> Function() event) async {
      debugDefaultTargetPlatformOverride = system;
      final taken = await event();
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      return taken;
    }

    // Android's key tables for every device: only they have a remote's keys,
    // and the player reads nothing but the key itself.
    final taken = await send(
      () => tester.sendKeyDownEvent(key, platform: 'android'),
    );
    for (var i = 0; i < repeats; i++) {
      await tester.pump(const Duration(seconds: 1));
      await seekLands(tester);
      await send(() => tester.sendKeyRepeatEvent(key, platform: 'android'));
    }
    await tester.pump(const Duration(milliseconds: 100));
    await tester.sendKeyUpEvent(key, platform: 'android');
    // Seeks are merged for 400 ms, and the seek bar sends its own after 500.
    await tester.pump(const Duration(milliseconds: 600));

    final effects = [
      if (told().isNotEmpty) told(),
      if (find.byKey(PlayerKeys.controls).evaluate().isNotEmpty &&
          !chromeShown(tester))
        'bars hidden',
      if (!taken) 'not taken',
    ];
    return effects.isEmpty ? 'nothing' : effects.join(', ');
  }

  /// Whose the volume keys are, the player takes from the system as it opens.
  /// It is built for the variant's Windows, so [system] is told before the
  /// controls come up.
  void tellSystem(WidgetTester tester, TargetPlatform system) {
    final session = playerHooks(tester).debugSession;
    session.onDevice(
      PlayerCapabilities.resolve(
        platform: system,
        form: session.capabilities.form,
        obeysOrientationRequests: false,
      ),
    );
  }

  /// A test for each key of [effects], on [device] and in a [state] of its own:
  /// [given] runs before the player opens, [item] is what it plays, and [from]
  /// runs once there is a picture. Without [from] the bars hide.
  ///
  /// The focus is checked as well. Hidden bars leave it on the sink. Bars that
  /// come up take it to play/pause on a television, and leave it on the sink
  /// elsewhere. A press on a control ends on a control. A locked screen has the
  /// one that unlocks it.
  void table(
    String state,
    DeviceProfile device,
    Map<LogicalKeyboardKey, String> effects, {
    void Function()? given,
    MultimediaItem? item,
    PlayerSettings settings = const PlayerSettings(),
    Future<void> Function(WidgetTester tester)? from,
    int repeats = 0,
    TargetPlatform? system,
  }) => group(state, () {
    effects.forEach((key, effect) {
      testWidgets('${key.debugName}: $effect', variant: texturePlatform, (
        tester,
      ) async {
        given?.call();
        final on =
            system ??
            (device.isDesktopOS
                ? TargetPlatform.windows
                : TargetPlatform.android);
        await pumpPlayer(
          tester,
          profile: device,
          item: item,
          videoUrl: item?.url,
          settings: settings,
        );
        tellSystem(tester, on);
        await sendFirstFrame(tester);
        // Until then an OK of a remote was meant for what the picture replaced.
        await tester.pump(StartupModel.settles);
        await (from ?? hideBars)(tester);
        final onControl = focusInBars(tester);

        expect(await press(tester, key, repeats: repeats, system: on), effect);
        final locked = find.byKey(PlayerKeys.unlockChip).evaluate().isNotEmpty;
        if (onControl && chromeShown(tester)) {
          expect(focusInBars(tester), isTrue);
        } else if (!locked) {
          final remote = device.isTv || fullScreenModeActive.value;
          expect(
            focused(),
            remote && chromeShown(tester)
                ? PlayerKeys.playPauseFocus
                : PlayerKeys.keySinkFocus,
          );
        }

        // A playing controller keeps a timer going.
        await tester.pumpWidget(const SizedBox());
      });
    });
  });

  /// The bars up, and the focus on the control labelled [label].
  Future<void> Function(WidgetTester tester) on(String label) =>
      (tester) async {
        await sendEvent(tester, snapshot(position: 60000, duration: 300000));
        FocusManager.instance.rootScope.descendants
            .firstWhere((node) => node.debugLabel == label)
            .requestFocus();
        await tester.pump();
        expect(focused(), label);
      };

  /// What a hold of three repeats seeks to, a step of ten seconds each.
  const ahead = 'seekTo 70000, seekTo 80000, seekTo 90000, seekTo 100000';
  const back = 'seekTo 50000, seekTo 40000, seekTo 30000, seekTo 20000';

  // Left, Right and OK are in the first two tests. Beside the seek bar alone the
  // bars are hidden still.
  table('TV, bars hidden', _tv, {
    LogicalKeyboardKey.arrowUp: 'nothing',
    LogicalKeyboardKey.arrowDown: 'nothing',
    LogicalKeyboardKey.mediaPlayPause: 'pause',
    LogicalKeyboardKey.mediaPlay: 'play',
    LogicalKeyboardKey.mediaPause: 'pause',
    LogicalKeyboardKey.space: 'pause',
    LogicalKeyboardKey.keyK: 'pause',
    LogicalKeyboardKey.keyJ: 'seekTo 50000, bars hidden',
    LogicalKeyboardKey.keyL: 'seekTo 70000, bars hidden',
    LogicalKeyboardKey.mediaRewind: 'seekTo 50000, bars hidden',
    LogicalKeyboardKey.mediaFastForward: 'seekTo 70000, bars hidden',
    LogicalKeyboardKey.gameButtonLeft1: 'seekTo 50000',
    LogicalKeyboardKey.gameButtonRight1: 'seekTo 70000',
    // No mute: a television's volume is the set's, and the player's doesn't go
    // under 100.
    LogicalKeyboardKey.keyM: 'setVolume 100, bars hidden',
  });
  table('TV, bars hidden, held for three repeats', _tv, {
    LogicalKeyboardKey.arrowRight: '$ahead, bars hidden',
    LogicalKeyboardKey.gameButtonLeft1: back,
    LogicalKeyboardKey.gameButtonRight1: ahead,
    // A pill says it, so that the picture stays free.
    LogicalKeyboardKey.space:
        'setPlaybackSpeed 2.0, setPlaybackSpeed 1.0, bars hidden',
    LogicalKeyboardKey.mediaPlayPause: 'pause',
    LogicalKeyboardKey.mediaFastForward: '$ahead, bars hidden',
  }, repeats: 3);

  table('desktop, bars hidden', _desktop, {
    LogicalKeyboardKey.arrowLeft: 'seekTo 50000',
    LogicalKeyboardKey.arrowRight: 'seekTo 70000',
    // What changes something else says so, and leaves the bars.
    LogicalKeyboardKey.arrowUp: 'setVolume 105, bars hidden',
    LogicalKeyboardKey.arrowDown: 'setVolume 95, bars hidden',
    LogicalKeyboardKey.audioVolumeUp: 'setVolume 105, bars hidden',
    LogicalKeyboardKey.audioVolumeDown: 'setVolume 95, bars hidden',
    LogicalKeyboardKey.audioVolumeMute: 'setVolume 0, bars hidden',
    LogicalKeyboardKey.bracketRight: 'setPlaybackSpeed 1.1, bars hidden',
    LogicalKeyboardKey.bracketLeft: 'setPlaybackSpeed 0.9, bars hidden',
    LogicalKeyboardKey.equal: 'setPlaybackSpeed 1.0, bars hidden',
    LogicalKeyboardKey.select: 'pause',
    LogicalKeyboardKey.enter: 'pause',
    LogicalKeyboardKey.numpadEnter: 'pause',
    LogicalKeyboardKey.gameButtonA: 'pause',
    LogicalKeyboardKey.mediaPlayPause: 'pause',
    LogicalKeyboardKey.space: 'pause',
    LogicalKeyboardKey.keyK: 'pause',
    LogicalKeyboardKey.keyJ: 'seekTo 50000',
    LogicalKeyboardKey.keyL: 'seekTo 70000',
    LogicalKeyboardKey.keyM: 'setVolume 0, bars hidden',
    LogicalKeyboardKey.keyF: 'setFullScreen true, bars hidden',
    LogicalKeyboardKey.f11: 'setFullScreen true, bars hidden',
  });
  table('desktop, bars hidden, held for three repeats', _desktop, {
    LogicalKeyboardKey.arrowLeft: back,
    LogicalKeyboardKey.arrowRight: ahead,
    LogicalKeyboardKey.arrowUp:
        'setVolume 105, setVolume 110, setVolume 115, setVolume 120, '
        'bars hidden',
    LogicalKeyboardKey.audioVolumeDown:
        'setVolume 95, setVolume 90, setVolume 85, setVolume 80, '
        'bars hidden',
    LogicalKeyboardKey.keyJ: back,
    LogicalKeyboardKey.keyL: ahead,
    LogicalKeyboardKey.keyK: 'pause',
    LogicalKeyboardKey.keyM: 'setVolume 0, bars hidden',
    LogicalKeyboardKey.keyF: 'setFullScreen true, bars hidden',
  }, repeats: 3);
  for (final system in [TargetPlatform.linux, TargetPlatform.macOS]) {
    table('desktop, bars hidden, ${system.name}', _desktop, {
      LogicalKeyboardKey.audioVolumeUp: 'setVolume 105, bars hidden',
    }, system: system);
  }
  // M ends a silence it didn't make at 100.
  table('desktop, at a volume of 0', _desktop, {
    LogicalKeyboardKey.keyM: 'setVolume 100, bars hidden',
  }, from: (tester) => hideBars(tester, also: {'volume': 0}));
  table(
    'desktop, at a volume of 110 where that is the most',
    _desktop,
    {LogicalKeyboardKey.arrowUp: 'setVolume 110, bars hidden'},
    settings: const PlayerSettings(maxVolumePercent: 110),
    from: (tester) => hideBars(tester, also: {'volume': 110}),
  );
  // Shift with an arrow is a shorter seek and Ctrl a longer one. Everything else
  // with a key held beside it is the system's.
  for (final (modifier, right, mute) in const [
    (LogicalKeyboardKey.shiftLeft, 'seekTo 65000', 'setVolume 0, bars hidden'),
    (LogicalKeyboardKey.controlLeft, 'seekTo 120000', 'bars hidden, not taken'),
    (
      LogicalKeyboardKey.altLeft,
      'bars hidden, not taken',
      'bars hidden, not taken',
    ),
    (
      LogicalKeyboardKey.metaLeft,
      'bars hidden, not taken',
      'bars hidden, not taken',
    ),
  ]) {
    table(
      'desktop, bars hidden, ${modifier.debugName} down',
      _desktop,
      {LogicalKeyboardKey.arrowRight: right, LogicalKeyboardKey.keyM: mute},
      from: (tester) async {
        await hideBars(tester);
        await tester.sendKeyDownEvent(modifier, platform: 'android');
      },
    );
  }

  table('desktop, a full-screen window', _desktop, {
    LogicalKeyboardKey.keyF: 'setFullScreen false, bars hidden',
    LogicalKeyboardKey.escape: 'setFullScreen false, bars hidden',
  }, given: () => fullScreen = true);
  // The ten-foot mode of a desktop: a television's arrows, a desktop's volume
  // keys.
  table('desktop, full screen mode', _desktop, {
    LogicalKeyboardKey.arrowRight: 'seekTo 70000, bars hidden',
    LogicalKeyboardKey.arrowUp: 'nothing',
    LogicalKeyboardKey.audioVolumeUp: 'setVolume 105, bars hidden',
    LogicalKeyboardKey.keyF: 'setFullScreen true, bars hidden',
  }, given: () => fullScreenModeActive.value = true);

  // The lock leaves a headset's keys and the system's, and a keyboard's only
  // bring up what unlocks it.
  for (final (state, locked, effects) in [
    (
      'a phone, bars hidden',
      false,
      {
        LogicalKeyboardKey.arrowRight: 'seekTo 70000',
        // The device's own volume, a step of 5 from its half.
        LogicalKeyboardKey.arrowUp:
            'setVolume 100, setSystemVolume 0.55, bars hidden',
        LogicalKeyboardKey.space: 'pause',
        LogicalKeyboardKey.mediaPlayPause: 'pause',
        LogicalKeyboardKey.keyL: 'seekTo 70000',
        LogicalKeyboardKey.keyM:
            'setVolume 100, setSystemVolume 0.0, bars hidden',
        LogicalKeyboardKey.audioVolumeUp: 'bars hidden, not taken',
      },
    ),
    (
      'a locked phone',
      true,
      {
        LogicalKeyboardKey.arrowRight: 'nothing',
        LogicalKeyboardKey.arrowUp: 'nothing',
        LogicalKeyboardKey.space: 'nothing',
        LogicalKeyboardKey.mediaPlayPause: 'pause',
        LogicalKeyboardKey.keyL: 'nothing',
        LogicalKeyboardKey.keyM: 'nothing',
        LogicalKeyboardKey.audioVolumeUp: 'bars hidden, not taken',
      },
    ),
  ]) {
    table(
      state,
      _phone,
      effects,
      given: () => film.systemVolume = 0.5,
      from: (tester) async {
        if (locked) {
          await tester.tap(playerButton(PlayerStop.lock));
          await settle(tester);
          expect(find.byKey(PlayerKeys.unlockChip), findsOneWidget);
        }
        await hideBars(tester);
      },
    );
  }

  // From there on the player makes it louder itself.
  table('a phone at its full volume', _phone, {
    LogicalKeyboardKey.arrowUp:
        'setVolume 105, setSystemVolume 1.0, bars hidden',
  }, given: () => film.systemVolume = 1);

  for (final (name, device) in [('TV', _tv), ('desktop', _desktop)]) {
    table('$name, on play/pause', device, {
      LogicalKeyboardKey.select: 'pause',
      LogicalKeyboardKey.enter: 'pause',
      LogicalKeyboardKey.numpadEnter: 'pause',
      LogicalKeyboardKey.space: 'pause',
      LogicalKeyboardKey.gameButtonA: 'pause',
      LogicalKeyboardKey.mediaPlayPause: 'pause',
      LogicalKeyboardKey.mediaPlay: 'play',
      LogicalKeyboardKey.mediaPause: 'pause',
      LogicalKeyboardKey.keyK: 'pause',
      LogicalKeyboardKey.keyJ: 'seekTo 50000',
      LogicalKeyboardKey.keyL: 'seekTo 70000',
    }, from: on(PlayerKeys.playPauseFocus));
    // Pressed or held, an arrow only moves the focus, and what presses a button
    // presses it once.
    table(
      '$name, on play/pause, held for two repeats',
      device,
      {
        LogicalKeyboardKey.arrowLeft: 'nothing',
        LogicalKeyboardKey.arrowRight: 'nothing',
        LogicalKeyboardKey.arrowUp: 'nothing',
        LogicalKeyboardKey.arrowDown: 'nothing',
        LogicalKeyboardKey.select: 'pause',
        LogicalKeyboardKey.enter: 'pause',
        LogicalKeyboardKey.numpadEnter: 'pause',
        LogicalKeyboardKey.space: 'pause',
        LogicalKeyboardKey.gameButtonA: 'pause',
      },
      from: on(PlayerKeys.playPauseFocus),
      repeats: 2,
    );
    table('$name, on the seek bar', device, {
      LogicalKeyboardKey.arrowLeft: 'seekTo 50000',
      LogicalKeyboardKey.arrowRight: 'seekTo 70000',
      LogicalKeyboardKey.arrowUp: 'nothing',
      LogicalKeyboardKey.arrowDown: 'nothing',
      LogicalKeyboardKey.select: 'pause',
      LogicalKeyboardKey.space: 'pause',
      LogicalKeyboardKey.mediaPlayPause: 'pause',
      LogicalKeyboardKey.keyL: 'seekTo 70000',
    }, from: on(PlayerKeys.seekBarFocus));
    table(
      '$name, on the seek bar, held for three repeats',
      device,
      {LogicalKeyboardKey.arrowRight: ahead, LogicalKeyboardKey.space: 'pause'},
      from: on(PlayerKeys.seekBarFocus),
      repeats: 3,
    );
  }

  // An arrow held down on a button keeps the bars up, past their three seconds.
  for (final (name, device) in [('TV', _tv), ('desktop', _desktop)]) {
    table(
      '$name, on play/pause, held for five repeats',
      device,
      {
        LogicalKeyboardKey.arrowRight: 'nothing',
        LogicalKeyboardKey.arrowUp: 'nothing',
      },
      from: on(PlayerKeys.playPauseFocus),
      repeats: 5,
    );
  }

  // What is playing has a say in it.

  MultimediaItem channel(String url) => MultimediaItem(
    title: 'Channel',
    url: url,
    posterUrl: '',
    provider: 'Remote',
    contentType: MultimediaContentType.livestream,
  );
  final live = channel('https://example.com/live.ts');
  Future<void> onLive(WidgetTester tester) => hideBars(
    tester,
    also: {'duration': 0, 'isSeekable': false, 'isLive': true},
  );
  table(
    'TV, live',
    _tv,
    {
      LogicalKeyboardKey.arrowRight: 'bars hidden',
      LogicalKeyboardKey.keyL: 'bars hidden',
      LogicalKeyboardKey.space: 'pause',
    },
    item: live,
    from: onLive,
  );
  table(
    'desktop, live',
    _desktop,
    {LogicalKeyboardKey.arrowRight: 'nothing'},
    item: live,
    from: onLive,
  );
  // No double speed towards the live edge, and letting go pauses nothing.
  table(
    'TV, live, held for three repeats',
    _tv,
    {LogicalKeyboardKey.space: 'bars hidden'},
    item: live,
    from: onLive,
    repeats: 3,
  );
  table(
    'TV, halfway through a live window of two minutes',
    _tv,
    {
      LogicalKeyboardKey.keyJ: 'seekTo 3990000, bars hidden',
      LogicalKeyboardKey.gameButtonRight1: 'seekTo 4010000',
    },
    item: channel('https://example.com/live/index.m3u8'),
    from: (tester) => hideBars(
      tester,
      position: 4000000,
      also: {'duration': 120000, 'positionFraction': 0.5},
    ),
  );
  table('TV, a film that cannot seek', _tv, {
    LogicalKeyboardKey.keyL: 'bars hidden',
  }, from: (tester) => hideBars(tester, also: {'isSeekable': false}));
  table('TV, near the start', _tv, {
    LogicalKeyboardKey.keyJ: 'seekTo 0, bars hidden',
  }, from: (tester) => hideBars(tester, position: 4000));
  table('TV, near the end', _tv, {
    LogicalKeyboardKey.keyL: 'seekTo 300000, bars hidden',
  }, from: (tester) => hideBars(tester, position: 295000));
  table('TV, a seek step of 30 seconds', _tv, {
    LogicalKeyboardKey.keyL: 'seekTo 90000, bars hidden',
  }, settings: const PlayerSettings(seekDuration: 30));

  Future<void> paused(WidgetTester tester) async {
    await pausePlayback(tester);
    await sendEvent(
      tester,
      snapshot(state: 'paused', position: 60000, duration: 300000),
    );
  }

  table('desktop, paused', _desktop, {
    LogicalKeyboardKey.mediaPlayPause: 'play',
    LogicalKeyboardKey.mediaPlay: 'play',
    LogicalKeyboardKey.mediaPause: 'pause',
    LogicalKeyboardKey.space: 'play',
    LogicalKeyboardKey.keyK: 'play',
  }, from: paused);
  table(
    'desktop, paused, held for three repeats',
    _desktop,
    {LogicalKeyboardKey.space: 'play'},
    from: paused,
    repeats: 3,
  );
  table(
    'desktop, buffering',
    _desktop,
    {LogicalKeyboardKey.space: 'pause', LogicalKeyboardKey.keyK: 'pause'},
    from: (tester) async {
      await sendEvent(tester, snapshot(position: 60000, duration: 300000));
      await sendEvent(
        tester,
        snapshot(state: 'buffering', position: 60000, duration: 300000),
      );
    },
  );
  table(
    'desktop, at a speed of 1.25, held for three repeats',
    _desktop,
    {
      LogicalKeyboardKey.space:
          'setPlaybackSpeed 2.0, setPlaybackSpeed 1.25, bars hidden',
    },
    from: (tester) => hideBars(tester, also: {'playbackSpeed': 1.25}),
    repeats: 3,
  );

  // One key after another.

  for (final (device, description, presses) in [
    (
      _tv,
      'TV, bars hidden: Space toggles, and Space again presses play/pause once',
      [
        (LogicalKeyboardKey.space, 'pause'),
        (LogicalKeyboardKey.space, 'pause'),
      ],
    ),
    // A key without a use changes nothing for the next one.
    (
      _tv,
      'TV, bars hidden: after a 5, Right still seeks',
      [
        (LogicalKeyboardKey.digit5, 'bars hidden, not taken'),
        (LogicalKeyboardKey.arrowRight, 'seekTo 70000, bars hidden'),
      ],
    ),
    (
      _desktop,
      'desktop, bars hidden: after a 5, Right still seeks',
      [
        (LogicalKeyboardKey.digit5, 'bars hidden, not taken'),
        (LogicalKeyboardKey.arrowRight, 'seekTo 70000'),
      ],
    ),
    (
      _tv,
      'TV, bars hidden: after an Up, Right walks the bars',
      [
        (LogicalKeyboardKey.arrowUp, 'nothing'),
        (LogicalKeyboardKey.arrowRight, 'nothing'),
      ],
    ),
  ]) {
    testWidgets(description, variant: texturePlatform, (tester) async {
      await pumpPlayer(tester, profile: device);
      await sendFirstFrame(tester);
      await hideBars(tester);
      var paused = false;
      for (final (key, effect) in presses) {
        // As above: an engine of the port is paused by now.
        expect(await press(tester, key), paused ? 'play' : effect);
        paused = effect == 'pause';
      }
      await tester.pumpWidget(const SizedBox());
    });
  }

  // A TV has no Back button in its bars.
  for (final (name, device, first) in [
    ('TV', _tv, PlayerStop.seekBar),
    ('desktop', _desktop, PlayerStop.back),
  ]) {
    testWidgets(
      '$name, bars hidden: Tab brings the bars up, with the focus on the first '
      'thing in them, and then on the next',
      variant: texturePlatform,
      (tester) async {
        await pumpPlayer(tester, profile: device);
        await sendFirstFrame(tester);
        await hideBars(tester);
        expect(await press(tester, LogicalKeyboardKey.tab), 'nothing');
        expect(filmControls(tester).focus.at, first);
        expect(await press(tester, LogicalKeyboardKey.tab), 'nothing');
        expect(focusInBars(tester), isTrue);
        expect(filmControls(tester).focus.at, isNot(first));
        await tester.pumpWidget(const SizedBox());
      },
    );
  }

  // A remote always starts on play/pause, and a keyboard with the film: only Tab
  // brings the focus into the bars.
  for (final (name, device, control) in [
    ('TV', _tv, PlayerKeys.playPauseFocus),
    ('desktop', _desktop, PlayerKeys.keySinkFocus),
  ]) {
    testWidgets(
      '$name: bars that went with the focus on the seek bar come back with it '
      'on $control',
      variant: texturePlatform,
      (tester) async {
        await pumpPlayer(tester, profile: device);
        await sendFirstFrame(tester);
        await on(PlayerKeys.seekBarFocus)(tester);
        await hideBars(tester, position: 61000);
        expect(await press(tester, LogicalKeyboardKey.keyK), 'pause');
        expect(focused(), control);
        await tester.pumpWidget(const SizedBox());
      },
    );
  }

  testWidgets(
    'desktop: L while Space is held seeks and leaves the double speed on',
    variant: texturePlatform,
    (tester) async {
      await pumpPlayer(tester, profile: _desktop);
      await sendFirstFrame(tester);
      await hideBars(tester);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.space);
      await tester.sendKeyRepeatEvent(LogicalKeyboardKey.space);
      expect(told(), 'setPlaybackSpeed 2.0');
      expect(await press(tester, LogicalKeyboardKey.keyL), 'seekTo 70000');
      forgetCalls();
      await tester.sendKeyUpEvent(LogicalKeyboardKey.space);
      await tester.pump();
      expect(told(), 'setPlaybackSpeed 1.0');
      await tester.pumpWidget(const SizedBox());
    },
  );

  // Keys the player has no use for, or doesn't get.

  /// Presses [keys] one after another, each after [before]. Every press goes
  /// back to the system, and neither the engine nor the window hears of it.
  Future<void> expectUnused(
    WidgetTester tester,
    List<LogicalKeyboardKey> keys, {
    String effect = 'not taken',
    TargetPlatform system = TargetPlatform.windows,
    Future<void> Function()? before,
  }) async {
    final effects = <String?, String>{};
    for (final key in keys) {
      await before?.call();
      effects[key.debugName] = await press(tester, key, system: system);
    }
    expect(effects, {for (final key in keys) key.debugName: effect});
  }

  const unused = [
    // A remote's.
    LogicalKeyboardKey.channelUp,
    LogicalKeyboardKey.channelDown,
    LogicalKeyboardKey.info,
    LogicalKeyboardKey.contextMenu,
    LogicalKeyboardKey.closedCaptionToggle,
    LogicalKeyboardKey.digit0,
    LogicalKeyboardKey.digit5,
    // A game controller's.
    LogicalKeyboardKey.gameButtonB,
    LogicalKeyboardKey.gameButtonX,
    LogicalKeyboardKey.gameButtonY,
    LogicalKeyboardKey.gameButtonLeft2,
    LogicalKeyboardKey.gameButtonRight2,
    LogicalKeyboardKey.gameButtonStart,
    // A keyboard's.
    LogicalKeyboardKey.pageUp,
    LogicalKeyboardKey.pageDown,
    LogicalKeyboardKey.home,
    LogicalKeyboardKey.end,
    LogicalKeyboardKey.numpad2,
    LogicalKeyboardKey.numpad4,
    LogicalKeyboardKey.numpad5,
    LogicalKeyboardKey.numpad6,
    LogicalKeyboardKey.numpad8,
    LogicalKeyboardKey.numpadAdd,
    LogicalKeyboardKey.numpadSubtract,
    LogicalKeyboardKey.keyC,
    LogicalKeyboardKey.keyS,
    LogicalKeyboardKey.shiftLeft,
    LogicalKeyboardKey.controlLeft,
    LogicalKeyboardKey.altLeft,
    LogicalKeyboardKey.metaLeft,
  ];
  for (final (name, device, system, keys) in [
    (
      'TV',
      _tv,
      TargetPlatform.android,
      [
        ...unused,
        LogicalKeyboardKey.audioVolumeUp,
        LogicalKeyboardKey.audioVolumeDown,
        LogicalKeyboardKey.audioVolumeMute,
      ],
    ),
    ('desktop', _desktop, TargetPlatform.windows, unused),
  ]) {
    testWidgets(
      '$name, bars hidden: a key without a use brings nothing up and goes back '
      'to the system',
      variant: texturePlatform,
      (tester) async {
        await pumpPlayer(tester, profile: device);
        tellSystem(tester, system);
        await sendFirstFrame(tester);
        var position = 60000;
        await expectUnused(
          tester,
          keys,
          effect: 'bars hidden, not taken',
          system: system,
          before: () => hideBars(tester, position: position += 1000),
        );
        await tester.pumpWidget(const SizedBox());
      },
    );
  }

  /// What the keys do that work from every control while the remote is in
  /// [place], outside the controls.
  void outside(
    String description,
    Key place,
    Future<void> Function(WidgetTester tester) arrange,
    Map<LogicalKeyboardKey, String> effects,
  ) => testWidgets(
    'TV, $description: what the transport keys do',
    variant: texturePlatform,
    (tester) async {
      await arrange(tester);
      expect(focusedWithin(place), isNotNull);
      for (final MapEntry(:key, value: effect) in effects.entries) {
        expect(await press(tester, key), effect, reason: key.debugName);
        expect(focusedWithin(place), isNotNull);
      }
      await tester.pumpWidget(const SizedBox());
    },
  );

  final nothingToPlay = {
    LogicalKeyboardKey.mediaPlayPause: 'not taken',
    LogicalKeyboardKey.mediaPause: 'not taken',
    LogicalKeyboardKey.keyK: 'not taken',
    LogicalKeyboardKey.keyL: 'not taken',
  };

  outside(
    'before the picture',
    PlayerKeys.startupView,
    pumpPlayer,
    nothingToPlay,
  );
  outside(
    'in the panel',
    PlayerKeys.panel,
    (tester) async {
      await pumpPlayer(tester);
      await sendFirstFrame(tester);
      await sendEvent(tester, snapshot(position: 60000, duration: 300000));
      await tester.tap(playerButton(PlayerStop.options));
      await settle(tester);
    },
    {
      LogicalKeyboardKey.mediaPlayPause: 'pause',
      LogicalKeyboardKey.mediaPause: 'pause',
      LogicalKeyboardKey.mediaFastForward: 'seekTo 70000',
      // The letters are the panel's: it may have a field to type in.
      LogicalKeyboardKey.keyK: 'not taken',
      LogicalKeyboardKey.keyL: 'not taken',
    },
  );
  // The episode plays on under it.
  outside(
    'on the up-next card',
    PlayerKeys.upNextCard,
    (tester) async {
      final episodes = [
        for (final number in [1, 2])
          Episode(
            name: 'Episode $number',
            url: 'https://example.com/$number.mp4',
            season: 1,
            episode: number,
          ),
      ];
      await pumpPlayer(
        tester,
        item: MultimediaItem(
          title: 'Show',
          url: 'https://example.com/show',
          posterUrl: '',
          contentType: MultimediaContentType.series,
          episodes: episodes,
          provider: 'Remote',
        ),
        episode: episodes.first,
        videoUrl: episodes.first.url,
      );
      await sendFirstFrame(tester);
      await sendEvent(tester, snapshot(position: 1196000, duration: 1200000));
      await tester.pump(const Duration(seconds: 4));
    },
    {
      LogicalKeyboardKey.mediaPlayPause: 'pause',
      LogicalKeyboardKey.mediaPause: 'pause',
      // Ten seconds back, where it still stands. Any further, and it goes.
      LogicalKeyboardKey.keyJ: 'seekTo 1186000',
    },
  );
  Future<void> toTheEnd(WidgetTester tester, {bool justNow = false}) async {
    await pumpPlayer(tester);
    await sendFirstFrame(tester);
    await sendEvent(tester, snapshot(position: 299500, duration: 300000));
    await sendEvent(
      tester,
      snapshot(state: 'ended', position: 300000, duration: 300000),
    );
    if (!justNow) await settle(tester);
  }

  // Play has something to do there: the next test.
  outside(
    'on the card after the end',
    PlayerKeys.endedCard,
    toTheEnd,
    {...nothingToPlay}..remove(LogicalKeyboardKey.mediaPlayPause),
  );
  testWidgets(
    'TV, on the card after the end: Play begins the film again, but not where '
    'it was pressed as the card came',
    variant: texturePlatform,
    (tester) async {
      await toTheEnd(tester, justNow: true);
      expect(await press(tester, LogicalKeyboardKey.mediaPlayPause), 'nothing');
      expect(focusedWithin(PlayerKeys.endedCard), isNotNull);
      final effect = await press(tester, LogicalKeyboardKey.mediaPlayPause);
      expect(effect, isNot(contains('not taken')));
      expect(find.byKey(PlayerKeys.endedCard), findsNothing);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
