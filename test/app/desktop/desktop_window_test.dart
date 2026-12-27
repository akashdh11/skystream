// The desktop window set-up (task 1G-7): the options the window starts with,
// the player's full screen flag, the saved state restored once the window
// shows, and the second launch's request to come forward.
//
// window_manager is answered at its channel, and the whole of
// `waitUntilReadyToShow` runs against it, because `configureDesktopWindow`
// starts it without waiting and a call that arrives after a test ends is an
// error. So the mock answers what that function asks (window_manager 0.5.2):
//   - its getters with the type they are awaited as: `isFullScreen`,
//     `isMaximized` and `isMinimized` with a bool (window_manager.dart:136-138);
//   - the window's bounds with numbers, and the screens with maps, because
//     `center: true` makes it align the window (`setAlignment`), which reads
//     both: `getBounds` here, and screen_retriever's channel for the displays
//     and the cursor (window_manager.dart:340-346, calc_window_position.dart).
// An answer of null to any of these is an async TypeError that nothing awaits.
import 'dart:async'
    show Completer, StreamSubscription, runZonedGuarded, unawaited;
import 'dart:io' show Directory, FileSystemEvent;
import 'dart:ui' show AppExitResponse;

import 'package:flutter/foundation.dart' show TargetPlatform;
import 'package:material_ui/material_ui.dart' show Colors;
import 'package:flutter/services.dart'
    show
        MethodCall,
        MethodChannel,
        MissingPluginException,
        PlatformException,
        StandardMethodCodec;
import 'package:flutter/widgets.dart' show WidgetsBindingObserver;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show AppChannel;
import 'package:skystream/app/desktop/desktop_window.dart';
import 'package:skystream/app/desktop/foreground.dart' show foregroundChannel;
import 'package:skystream/app/desktop/single_instance.dart' show SingleInstance;
import 'package:skystream/app/shell/desktop_platform.dart'
    show debugWaylandSession;
import 'package:skystream/features/player/data/player_platform_service.dart'
    show fullScreenModeActive;
import 'package:talker/talker.dart' as talker_api show LogLevel;
import 'package:window_manager/window_manager.dart' show TitleBarStyle;

import '../../support/test_logging.dart';

const _window = MethodChannel('window_manager');
const _screens = MethodChannel('dev.leanflutter.plugins/screen_retriever');

/// A 1920 x 1080 display with nothing taken from it, as screen_retriever
/// reports one.
const _display = {
  'id': 'main',
  'size': {'width': 1920.0, 'height': 1080.0},
  'visiblePosition': {'dx': 0.0, 'dy': 0.0},
  'visibleSize': {'width': 1920.0, 'height': 1080.0},
  'scaleFactor': 1.0,
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  /// Every call the window manager got, in order.
  final calls = <MethodCall>[];

  /// What `isMinimized` answers. A window is not minimised unless a test says so.
  var minimized = false;

  /// What `fullScreenModeActive` held when each method was last called.
  final flagAt = <String, bool>{};

  /// Called with each call the window manager gets, before it answers.
  void Function(MethodCall call)? onCall;

  setUp(() {
    calls.clear();
    minimized = false;
    flagAt.clear();
    onCall = null;
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(_window, (call) async {
      calls.add(call);
      flagAt[call.method] = fullScreenModeActive.value;
      onCall?.call(call);
      switch (call.method) {
        case 'isMinimized':
          return minimized;
        case 'isFullScreen' || 'isMaximized':
          return false;
        case 'getBounds':
          return {'x': 0.0, 'y': 0.0, 'width': 1280.0, 'height': 720.0};
      }
      return null;
    });
    messenger.setMockMethodCallHandler(
      _screens,
      (call) async => switch (call.method) {
        'getPrimaryDisplay' => _display,
        'getAllDisplays' => {
          'displays': [_display],
        },
        'getCursorScreenPoint' => {'dx': 0.0, 'dy': 0.0},
        _ => null,
      },
    );
  });

  tearDown(() {
    fullScreenModeActive.value = false;
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(_window, null);
    messenger.setMockMethodCallHandler(_screens, null);
  });

  Iterable<String> methods() => calls.map((c) => c.method);

  test('the window starts at 1280 x 720, no smaller than 360 x 640, black and centred', () {
    for (final p in [
      TargetPlatform.windows,
      TargetPlatform.linux,
      TargetPlatform.macOS,
    ]) {
      final o = desktopWindowOptions(p);
      expect(
        [
          o.size,
          o.minimumSize,
          o.center,
          o.backgroundColor,
          o.skipTaskbar,
          o.title,
        ],
        [
          kInitialWindowSize,
          kMinimumWindowSize,
          true,
          Colors.black,
          false,
          AppChannel.current.displayName,
        ],
        reason: '$p',
      );
      expect(
        o.titleBarStyle,
        p == TargetPlatform.macOS ? TitleBarStyle.normal : TitleBarStyle.hidden,
        reason: '$p',
      );
    }
  });

  testWidgets(
    'full screen mode is marked for the player before the window shows',
    (tester) async {
      await configureDesktopWindow(
        platform: TargetPlatform.windows,
        current: () => (alwaysOnTop: false, fullScreenMode: true),
      );
      expect(fullScreenModeActive.value, isTrue);
      expect(calls.first.method, 'ensureInitialized');

      // The window shows after this function has returned. The flag was set
      // when it began to, and not only by the time the test looks.
      await tester.pump();
      expect(flagAt['waitUntilReadyToShow'], isTrue);
      expect(flagAt['show'], isTrue);
    },
  );

  testWidgets('a saved Stay on Top and Full screen mode are restored', (
    tester,
  ) async {
    await restoreWindowState(alwaysOnTop: true, fullScreenMode: true);
    expect(
      calls,
      containsAll([
        isMethodCall('setAlwaysOnTop', arguments: {'isAlwaysOnTop': true}),
        isMethodCall('setFullScreen', arguments: {'isFullScreen': true}),
      ]),
    );
  });

  // Plan 1G's final wave, W3's D4: in a Wayland session nothing can keep the
  // window on top, so start-up does not try, and keeps the setting for X11.
  group('in a Wayland session', () {
    tearDown(() => debugWaylandSession = null);

    testWidgets('Linux puts back no Stay on Top, and full screen still', (
      tester,
    ) async {
      debugWaylandSession = true;
      await restoreWindowState(
        alwaysOnTop: true,
        fullScreenMode: true,
        platform: TargetPlatform.linux,
      );
      expect(methods(), isNot(contains('setAlwaysOnTop')));
      expect(
        calls,
        contains(
          isMethodCall('setFullScreen', arguments: {'isFullScreen': true}),
        ),
      );
    });

    testWidgets('the window set-up on Linux leaves Stay on Top out', (
      tester,
    ) async {
      debugWaylandSession = true;
      await configureDesktopWindow(
        platform: TargetPlatform.linux,
        current: () => (alwaysOnTop: true, fullScreenMode: false),
      );
      await tester.pump();
      expect(methods(), containsAllInOrder(['show', 'focus']));
      expect(methods(), isNot(contains('setAlwaysOnTop')));
    });

    testWidgets('Linux under X11, and Windows, put Stay on Top back', (
      tester,
    ) async {
      for (final (platform, wayland) in [
        (TargetPlatform.linux, false),
        (TargetPlatform.windows, true),
      ]) {
        debugWaylandSession = wayland;
        calls.clear();
        await restoreWindowState(
          alwaysOnTop: true,
          fullScreenMode: false,
          platform: platform,
        );
        expect(
          calls,
          contains(
            isMethodCall('setAlwaysOnTop', arguments: {'isAlwaysOnTop': true}),
          ),
          reason: '$platform, Wayland $wayland',
        );
      }
    });
  });

  testWidgets('the window shows and takes focus, and then its saved state is '
      'restored', (tester) async {
    await configureDesktopWindow(
      platform: TargetPlatform.linux,
      current: () => (alwaysOnTop: true, fullScreenMode: false),
    );
    await tester.pump();

    expect(
      methods(),
      containsAllInOrder([
        'ensureInitialized',
        'waitUntilReadyToShow',
        'show',
        'focus',
        'setAlwaysOnTop',
      ]),
    );
    expect(
      calls,
      contains(
        isMethodCall('setAlwaysOnTop', arguments: {'isAlwaysOnTop': true}),
      ),
    );
    // Only Full screen mode asks the window for full screen: a window that is
    // not in the mode is left as the user has it.
    expect(methods(), isNot(contains('setFullScreen')));
  });

  testWidgets('and Full screen mode then puts the window in full screen', (
    tester,
  ) async {
    await configureDesktopWindow(
      platform: TargetPlatform.windows,
      current: () => (alwaysOnTop: false, fullScreenMode: true),
    );
    await tester.pump();

    expect(
      methods(),
      containsAllInOrder(['show', 'focus', 'setAlwaysOnTop', 'setFullScreen']),
    );
    // Stay on Top is sent as saved, off as well as on.
    expect(
      calls,
      containsAll([
        isMethodCall('setAlwaysOnTop', arguments: {'isAlwaysOnTop': false}),
        isMethodCall('setFullScreen', arguments: {'isFullScreen': true}),
      ]),
    );
  });

  group('an app that has started itself again', () {
    Future<void> setUpWith(
      Future<bool> Function()? show, {
      bool fullScreenMode = false,
      SingleInstance? claim,
      Future<void>? firstPicture,
    }) => configureDesktopWindow(
      platform: TargetPlatform.windows,
      current: () => (alwaysOnTop: false, fullScreenMode: fullScreenMode),
      claim: claim,
      show: show,
      firstPicture: () => firstPicture ?? Future.value(),
    );

    /// What was done with the window from the moment it was ready, without what
    /// was asked about it.
    List<String> done() {
      final all = methods().toList();
      return [
        for (final method in all.skip(all.indexOf('setTitle') + 1))
          if (!method.startsWith('is')) method,
      ];
    }

    testWidgets('shows its window itself, and all else follows', (
      tester,
    ) async {
      await setUpWith(null, fullScreenMode: true);
      await tester.pump();
      final ordinary = done();
      expect(ordinary, ['show', 'focus', 'setAlwaysOnTop', 'setFullScreen']);

      calls.clear();
      await setUpWith(() async {
        calls.add(const MethodCall('own'));
        return false;
      }, fullScreenMode: true);
      await tester.pump();
      expect(done(), ['own', ...ordinary.skip(1)]);
    });

    testWidgets('has the ordinary show where its own fails or hangs', (
      tester,
    ) async {
      final claim = _RecordingClaim(onWatch: () {});
      await setUpWith(() async => throw StateError('no'), claim: claim);
      await tester.pump();
      expect(done(), ['show', 'focus', 'setAlwaysOnTop']);
      expect(claim.onRequest, isNotNull);

      calls.clear();
      await setUpWith(() => Completer<bool>().future);
      await tester.pump(const Duration(milliseconds: 999));
      expect(done(), isEmpty);
      await tester.pump(const Duration(milliseconds: 1));
      expect(done(), ['show', 'focus', 'setAlwaysOnTop']);
    });

    testWidgets('is minimised at the very end, once it has drawn', (
      tester,
    ) async {
      final claim = _RecordingClaim(onWatch: () {});
      final picture = Completer<void>();
      await setUpWith(
        () async => true,
        claim: claim,
        firstPicture: picture.future,
      );
      await tester.pump();
      expect(done(), ['focus', 'setAlwaysOnTop']);
      expect(claim.onRequest, isNotNull, reason: 'it waits for no picture');

      // Windows loses the wish while the window is still coming up.
      onCall = (call) {
        if (call.method == 'minimize') minimized = done().length == 4;
      };
      picture.complete();
      await tester.pump();
      expect(done(), ['focus', 'setAlwaysOnTop', 'minimize']);
      await tester.pump(const Duration(milliseconds: 100));
      expect(done().skip(2), ['minimize', 'minimize']);
      await tester.pump(const Duration(seconds: 3));
      expect(done().skip(2), hasLength(2));
    });
  });

  testWidgets('the window is put to what is saved when it shows, so a value '
      'written before the show wins', (tester) async {
    // What start-up read before the first frame: not on top, not full screen.
    var saved = (alwaysOnTop: false, fullScreenMode: false);
    // An import that lands while the window gets ready writes both (1G-13).
    onCall = (call) {
      if (call.method == 'waitUntilReadyToShow') {
        saved = (alwaysOnTop: true, fullScreenMode: true);
      }
    };
    await configureDesktopWindow(
      platform: TargetPlatform.linux,
      current: () => saved,
    );
    await tester.pump();

    expect(
      calls,
      containsAll([
        isMethodCall('setAlwaysOnTop', arguments: {'isAlwaysOnTop': true}),
        isMethodCall('setFullScreen', arguments: {'isFullScreen': true}),
      ]),
    );
  });

  testWidgets("a second launch's requests are watched once the window has "
      'shown and its saved state is restored', (tester) async {
    final claim = _RecordingClaim(
      onWatch: () => calls.add(const MethodCall('watchFocusRequests')),
    );
    await configureDesktopWindow(
      platform: TargetPlatform.windows,
      current: () => (alwaysOnTop: false, fullScreenMode: false),
      claim: claim,
    );
    // A request left by a crash is served as soon as the watch begins, and
    // must not show a window that is still being sized.
    expect(claim.onRequest, isNull, reason: 'not before the window shows');
    await tester.pump();

    expect(
      methods(),
      containsAllInOrder([
        'waitUntilReadyToShow',
        'show',
        'focus',
        'setAlwaysOnTop',
        'watchFocusRequests',
      ]),
    );
    expect(methods().where((m) => m == 'watchFocusRequests'), hasLength(1));

    // A request brings the window forward.
    calls.clear();
    await claim.onRequest!(null);
    expect(methods(), containsAllInOrder(['show', 'focus']));
  });

  testWidgets('the watch begins even when restoring the saved state fails', (
    tester,
  ) async {
    onCall = (call) {
      if (call.method == 'setAlwaysOnTop') {
        throw PlatformException(code: 'refused');
      }
    };
    final claim = _RecordingClaim(onWatch: () {});
    // Nothing waits for the window to show, so the refusal is an error nobody
    // handles: in the app it reaches the error capture, and here this zone.
    final unhandled = <Object>[];
    runZonedGuarded(
      () => unawaited(
        configureDesktopWindow(
          platform: TargetPlatform.linux,
          current: () => (alwaysOnTop: true, fullScreenMode: false),
          claim: claim,
        ),
      ),
      (error, _) => unhandled.add(error),
    );
    await tester.pump();

    expect(unhandled.single, isA<PlatformException>());
    // A second launch can still bring this window forward.
    expect(claim.onRequest, isNotNull);
  });

  testWidgets('off the desktops the window manager is left alone', (
    tester,
  ) async {
    for (final p in [TargetPlatform.android, TargetPlatform.iOS]) {
      await configureDesktopWindow(
        platform: p,
        current: () => (alwaysOnTop: true, fullScreenMode: true),
      );
      await tester.pump();
      expect(calls, isEmpty, reason: '$p');
      expect(fullScreenModeActive.value, isFalse, reason: '$p');
    }
  });

  group('a second launch asks the first window to come forward', () {
    /// Lets [answer] stand for what the runner does with a second launch.
    void runnerAnswers(
      WidgetTester tester,
      Future<Object?>? Function(MethodCall call) answer,
    ) {
      final messenger = tester.binding.defaultBinaryMessenger
        ..setMockMethodCallHandler(foregroundChannel, answer);
      addTearDown(
        () => messenger.setMockMethodCallHandler(foregroundChannel, null),
      );
    }

    // window_manager 0.5.2's own show() calls isMinimized and restore itself
    // (window_manager.dart:209-217), so these assert the order of what matters,
    // not the calls inside show().
    testWidgets('and a minimised window is brought back and focused', (
      tester,
    ) async {
      minimized = true;
      await focusRunningWindow();
      final order = methods().toList();
      expect(order, contains('restore'));
      expect(order.indexOf('restore'), lessThan(order.lastIndexOf('focus')));
      expect(order.lastIndexOf('show'), lessThan(order.lastIndexOf('focus')));
    });

    testWidgets('and a window that is not minimised is not restored', (
      tester,
    ) async {
      // On Windows restore() also un-maximises, so a maximised window that
      // was only behind others would come back smaller.
      await focusRunningWindow();
      final order = methods().toList();
      expect(order, isNot(contains('restore')));
      expect(order.lastIndexOf('show'), lessThan(order.lastIndexOf('focus')));
    });

    testWidgets("with the desktop's token the runner presents it, and "
        'window_manager is asked for nothing', (tester) async {
      minimized = true;
      final presented = <Object?>[];
      runnerAnswers(tester, (call) async {
        presented.add((call.method, call.arguments));
        return null;
      });
      await focusRunningWindow('token-1');
      expect(presented, [('present', 'token-1')]);
      expect(calls, isEmpty);
    });

    testWidgets('and where the runner cannot, it comes forward as it does '
        'without a token', (tester) async {
      // A channel nobody answers at all would leave the call open for ever.
      runnerAnswers(tester, (_) => throw MissingPluginException());
      await focusRunningWindow('token-1');
      expect(methods().toList(), containsAllInOrder(['show', 'focus']));
    });

    testWidgets("not over a film in the player's own window, which comes "
        'forward instead, whatever the desktop gave', (tester) async {
      var forward = 0;
      windowInFrontOfApp = () async {
        forward++;
        return true;
      };
      addTearDown(() => windowInFrontOfApp = null);
      final presented = <Object?>[];
      runnerAnswers(tester, (call) async {
        presented.add(call.method);
        return null;
      });
      await focusRunningWindow('token-1');
      await focusRunningWindow();
      expect(forward, 2);
      expect(presented, isEmpty);
      expect(calls, isEmpty);
    });
  });

  // Plan 1G's final wave, W3: on Linux window_manager 0.5.2 takes the window's
  // delete-event from the engine (window_manager_plugin.cc:1097-1105), so a
  // close, by the title bar's button or by the desktop, never came to the app
  // as an exit request: its exit hooks did not run, the unclean-exit marker
  // stayed armed, and the next launch recorded an unclean exit.
  // On Windows the engine asks the app only as the last window of the process is
  // closed, and one of a film is another, also while it is hidden.
  group('a close of the window', () {
    /// How many times the app was asked to exit.
    var exits = 0;
    Future<AppExitResponse> requestExit() async {
      exits++;
      return AppExitResponse.exit;
    }

    setUp(() => exits = 0);

    /// What window_manager sends when the window is asked to close.
    Future<void> close(WidgetTester tester) async {
      await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
        'window_manager',
        const StandardMethodCodec().encodeMethodCall(
          const MethodCall('onEvent', {'eventName': 'close'}),
        ),
        (_) {},
      );
      await tester.pump();
    }

    const both = {TargetPlatform.windows, TargetPlatform.linux};
    for (final platform in both) {
      testWidgets(
        'on ${platform.name} is kept by the window and asked of the app '
        'as an exit',
        (tester) async {
          await configureDesktopWindow(
            platform: platform,
            current: () => (alwaysOnTop: false, fullScreenMode: false),
            requestExit: requestExit,
          );
          await tester.pump();
          expect(
            calls,
            contains(
              isMethodCall(
                'setPreventClose',
                arguments: {'isPreventClose': true},
              ),
            ),
          );
          expect(exits, 0, reason: 'not before a close');
          await close(tester);
          expect(exits, 1);
        },
      );
    }

    testWidgets('on Linux is asked once, however many times the window was set '
        'up', (tester) async {
      for (var i = 0; i < 2; i++) {
        await configureDesktopWindow(
          platform: TargetPlatform.linux,
          current: () => (alwaysOnTop: false, fullScreenMode: false),
          requestExit: requestExit,
        );
      }
      await tester.pump();
      await close(tester);
      expect(exits, 1);
    });

    // A second click of the title bar's close, or the desktop's close on top of
    // the app's own, came while the first exit request was still asked.
    testWidgets('on Linux, two closes make one request, and a close after it '
        'has ended makes another', (tester) async {
      final asked = Completer<void>();
      addTearDown(() {
        if (!asked.isCompleted) asked.complete();
      });
      Future<AppExitResponse> heldExit() async {
        exits++;
        await asked.future;
        return AppExitResponse.exit;
      }

      await configureDesktopWindow(
        platform: TargetPlatform.linux,
        current: () => (alwaysOnTop: false, fullScreenMode: false),
        requestExit: heldExit,
      );
      await tester.pump();
      await close(tester);
      await close(tester);
      expect(exits, 1, reason: 'one request while it is asked');
      asked.complete();
      await tester.pump();
      await close(tester);
      expect(exits, 2);
    });

    testLogging('on Linux, a window that cannot keep it still shows, and the '
        'set-up says so', (tester) async {
      onCall = (call) {
        if (call.method == 'setPreventClose') {
          throw PlatformException(code: 'refused');
        }
      };
      await configureDesktopWindow(
        platform: TargetPlatform.linux,
        current: () => (alwaysOnTop: false, fullScreenMode: false),
        requestExit: requestExit,
      );
      await tester.pump();
      expect(methods(), containsAllInOrder(['show', 'focus']));
      expect(
        loggedMessages(talker_api.LogLevel.warning).single,
        contains('a close of the window cannot reach the exit hooks'),
      );
    });

    testWidgets('on macOS is left to the engine, which asks the app itself', (
      tester,
    ) async {
      await configureDesktopWindow(
        platform: TargetPlatform.macOS,
        current: () => (alwaysOnTop: false, fullScreenMode: false),
        requestExit: requestExit,
      );
      await tester.pump();
      expect(methods(), isNot(contains('setPreventClose')));
    });

    testWidgets(
      'is asked of the app as an exit it may cancel, which the engine '
      'passes on as an exit request',
      (tester) async {
        // The test binding answers a cancelable exit with "cancel", and throws for
        // a required one, which would end the app without asking it.
        expect(await requestCancelableExit(), AppExitResponse.cancel);
      },
    );

    // Its engine answers "cancel" to such a request before it has asked the app, and
    // whoever closed the window would take that for the app's answer.
    testWidgets(
      'is asked of the app itself on Windows, and the engine then ends it',
      variant: TargetPlatformVariant.only(TargetPlatform.windows),
      (tester) async {
        final app = _Answers();
        tester.binding.addObserver(app);
        addTearDown(() => tester.binding.removeObserver(app));
        expect(await requestCancelableExit(), AppExitResponse.cancel);
        expect(app.asks, 1);

        app.answer = AppExitResponse.exit;
        // The test binding throws for the one that would end it.
        await expectLater(requestCancelableExit(), throwsFlutterError);
        expect(app.asks, 2);
      },
    );
  });
}

/// An app that gives [answer] when it is asked whether it ends.
class _Answers with WidgetsBindingObserver {
  AppExitResponse answer = AppExitResponse.cancel;
  int asks = 0;

  @override
  Future<AppExitResponse> didRequestAppExit() async {
    asks++;
    return answer;
  }
}

/// A claim that takes no lock and keeps what it is asked to watch with.
class _RecordingClaim implements SingleInstance {
  _RecordingClaim({required this.onWatch});

  /// Called when the watch is asked for.
  final void Function() onWatch;

  /// What the watch was asked to call for each request, once it was asked.
  Future<void> Function(String? activationToken)? onRequest;

  @override
  Directory get support => Directory('unused');

  @override
  StreamSubscription<FileSystemEvent> watchFocusRequests(
    Future<void> Function(String? activationToken) onRequest,
  ) {
    this.onRequest = onRequest;
    onWatch();
    return const Stream<FileSystemEvent>.empty().listen(null);
  }

  @override
  Future<void> release() async {}
}
