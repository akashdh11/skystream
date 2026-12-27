import 'dart:async' show unawaited;
import 'dart:ui' show AppExitResponse, AppExitType;

import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform;
import 'package:material_ui/material_ui.dart' show Colors;
import 'package:flutter/painting.dart' show Size;
import 'package:flutter/services.dart' show ServicesBinding;
import 'package:flutter/widgets.dart' show WidgetsBinding;
import 'package:sky_core/sky_core.dart' show AppChannel;
import 'package:skystream/app/desktop/foreground.dart' show presentWithToken;
import 'package:skystream/app/desktop/single_instance.dart' show SingleInstance;
import 'package:skystream/app/shell/desktop_platform.dart';
import 'package:skystream/core/logger/app_logger.dart' show talker;
import 'package:skystream/features/player/player.dart'
    show fullScreenModeActive;
import 'package:window_manager/window_manager.dart'
    show TitleBarStyle, WindowListener, WindowOptions, windowManager;

/// The size the window opens at.
const Size kInitialWindowSize = Size(1280, 720);

/// The smallest the window can be made.
const Size kMinimumWindowSize = Size(360, 640);

/// How long a `show` of [configureDesktopWindow] may take.
const Duration _showLimit = Duration(seconds: 1);

/// The options the window opens with, on [platform], one of the three desktops.
///
/// - **Size.** [kInitialWindowSize], no smaller than [kMinimumWindowSize], and
///   centred.
/// - **Black.** The window is black until the first frame and during the
///   full screen transition, so that nothing transparent or white shows.
/// - **Title.** The channel's display name, so that a preview build reads
///   "SkyStream Preview" in the taskbar.
/// - **Title bar.** macOS keeps its own. Windows and Linux hide theirs, because
///   the app draws one (`DesktopTitleBar`).
///
/// Stay on Top and Full screen mode are not options: they are restored once
/// the window shows, by [restoreWindowState].
WindowOptions desktopWindowOptions(TargetPlatform platform) {
  assert(
    isDesktopPlatform(platform),
    'a window is for a desktop, and $platform is not one',
  );
  return WindowOptions(
    size: kInitialWindowSize,
    minimumSize: kMinimumWindowSize,
    center: true,
    backgroundColor: Colors.black,
    skipTaskbar: false,
    title: AppChannel.current.displayName,
    titleBarStyle: platform == TargetPlatform.macOS
        ? TitleBarStyle.normal
        : TitleBarStyle.hidden,
  );
}

/// Sets the window up, on [platform]. Start-up calls it once, before the first
/// frame.
///
/// It waits for the window manager to start, marks Full screen mode for the
/// player as [current] has it now ([fullScreenModeActive], which the player
/// reads to lay itself out for ten feet), and returns. The window shows after
/// that, without anyone waiting for it, so the first frame never waits for a
/// window. Once it is sized and ready it shows and takes focus, and then:
///
/// - **Its saved state is restored** ([restoreWindowState]) as [current] has
///   it when the window shows, not as it was when start-up began. [current]
///   reads Stay on Top and Full screen mode from the saved settings, and the v2
///   import writes them after the first frame: an import that lands before the
///   window shows would otherwise have them undone (1G-13's report).
/// - **A second launch's requests are watched** when [claim] is given: each one
///   brings this window forward ([focusRunningWindow]). The watch begins only
///   now, after the window has been sized, shown and restored, because a
///   request a crash left behind is served as soon as it begins, and must not
///   show a window that is still being sized (1G-7's review). It begins even
///   when the restore fails, so a second launch can still bring the window
///   forward.
/// - **On Windows and Linux a close of the window asks the app to exit**
///   ([requestExit], [requestCancelableExit] unless a test gives another), so that
///   its exit hooks run: the engine doesn't always ask by itself there (plan 1G's
///   final wave, W3; see [requestCancelableExit]).
///
/// An app that has started itself again gives a [show], which takes the place of
/// the window manager's (`showWindowAgain` in `graphics_loss.dart`): the window
/// then comes up where it was. One that fails, or takes longer than a second, is
/// followed by the ordinary one. It answers whether the window is to be
/// minimised, which comes last, since the focus would bring it up again, and
/// only once the app has drawn ([firstPicture], the binding's unless a test
/// gives another): a minimised window draws nothing, and the rest of the start
/// waits for the first picture.
///
/// An error while the window shows is not caught here: nothing waits for it, so
/// it reaches the error capture as an unhandled one. Off the desktops this does
/// nothing, since there is no window manager there.
Future<void> configureDesktopWindow({
  required TargetPlatform platform,
  required ({bool alwaysOnTop, bool fullScreenMode}) Function() current,
  SingleInstance? claim,
  Future<void> Function() requestExit = requestCancelableExit,
  Future<bool> Function()? show,
  Future<void> Function() firstPicture = _firstPicture,
}) async {
  if (!isDesktopPlatform(platform)) return;
  // This also starts window_manager's own forwarding of window events. On
  // macOS its window observer sends each one ("resized", "moved", "blur", ...)
  // on the `window_manager` channel, with no reply wanted. When the app quits,
  // the engine shuts down on NSApplicationWillTerminateNotification, and AppKit
  // then closes the window, which can post one last "resized". That send finds
  // no engine, which logs "'FlutterPlatformMessageCreateResponseHandle'
  // returned 'kInvalidArguments'" and "Failed to create a
  // FlutterPlatformMessageResponseHandle (2)", then drops it. It is benign:
  // Dart has already answered the exit and is gone, and nothing reads window
  // sizes. The app sends nothing then, so it has nothing to stop (plan 1G,
  // g35).
  await windowManager.ensureInitialized();
  if (platform != TargetPlatform.macOS) await _closeAsExitRequest(requestExit);
  // Before the window moves, as the settings switch does: the window is asked
  // to move after the flag is set, and it may take a while, or refuse.
  fullScreenModeActive.value = current().fullScreenMode;
  unawaited(
    windowManager.waitUntilReadyToShow(
      desktopWindowOptions(platform),
      () async {
        var isToBeMinimized = false;
        try {
          if (show == null) {
            await windowManager.show();
          } else {
            isToBeMinimized = await _showBy(show);
          }
          await windowManager.focus();
          final saved = current();
          await restoreWindowState(
            alwaysOnTop: saved.alwaysOnTop,
            fullScreenMode: saved.fullScreenMode,
            platform: platform,
          );
        } finally {
          // The watch lives as long as the process: its subscription is never
          // cancelled, and the claim keeps the lock (single_instance.dart).
          claim?.watchFocusRequests(focusRunningWindow);
        }
        if (isToBeMinimized) {
          await firstPicture();
          await _minimize();
        }
      },
    ),
  );
}

Future<void> _firstPicture() =>
    WidgetsBinding.instance.waitUntilFirstFrameRasterized;

/// Windows only hears such a wish, and loses it while the window comes up.
Future<void> _minimize() async {
  for (var i = 0; i < 20 && !await windowManager.isMinimized(); i++) {
    await windowManager.minimize();
    await Future<void>.delayed(const Duration(milliseconds: 100));
  }
}

/// Has [show] show the window, or the window manager where it doesn't: on
/// Windows nothing else does. Answers whether the window is to be minimised.
Future<bool> _showBy(Future<bool> Function() show) async {
  try {
    return await show().timeout(_showLimit);
  } on Object catch (error) {
    talker.warning(
      'Desktop window: it does not come up where it was (${error.runtimeType})',
    );
  }
  await windowManager.show();
  return false;
}

/// Puts the window back as the person left it: Stay on Top as it was saved, and
/// full screen when Full screen mode is on.
///
/// It runs when the window shows, and again on the first launch after updating
/// from v2, once the import has finished: the import is what writes the saved
/// settings, so the reads before the first frame saw defaults. A window that
/// is not to be full screen is not touched, so that one the person has put in
/// full screen by hand stays there.
///
/// Stay on Top is left alone where the desktop cannot keep a window on top,
/// which is Linux in a Wayland session ([staysOnTopWorks], on [platform],
/// `defaultTargetPlatform` unless given): the saved setting is kept for an X11
/// session (W3's D4).
///
/// It does not mark Full screen mode for the player: that is
/// [fullScreenModeActive], which [configureDesktopWindow] sets at start-up and
/// a caller restoring after the import sets itself. Whatever the window manager
/// throws is thrown to the caller.
Future<void> restoreWindowState({
  required bool alwaysOnTop,
  required bool fullScreenMode,
  TargetPlatform? platform,
}) async {
  if (staysOnTopWorks(platform ?? defaultTargetPlatform)) {
    await windowManager.setAlwaysOnTop(alwaysOnTop);
  }
  if (fullScreenMode) await windowManager.setFullScreen(true);
}

/// Asks the app to exit, as a request it may cancel: the engine asks the app
/// (`System.requestAppExit`, which runs its exit hooks) and ends the process
/// once the app agrees. A close of the window does this on Windows and Linux
/// ([configureDesktopWindow]), and so does one of the film's own window. It answers
/// what the app said.
///
/// **Why Linux needs it.** window_manager 0.5.2 takes the window's
/// `delete-event` from the engine there (`window_manager_plugin.cc:1097-1105`):
/// it disconnects the engine's own handler, the one that asks the app, and
/// answers the event itself, so GTK closes the window and the process ends. A
/// close by the title bar's button or by the desktop (Alt+F4) then never came to
/// the app: the exit hooks did not run, the unclean-exit marker stayed armed,
/// and the next launch recorded an unclean exit. So on Linux the window keeps a
/// close (window_manager still tells of it), and the app answers it with this.
///
/// **Why Windows needs it.** The engine asks the app there only when the last
/// window of the process is closed (`windows_lifecycle_manager.cc`,
/// `IsLastWindowOfProcess`, which counts hidden ones). A film's window is another.
/// And to a request that may be cancelled it answers "cancel" at once, before it has
/// asked the app (`platform_handler.cc`, `SystemExitApplication`). So the app is
/// asked here, and the engine then told to end the process.
///
/// macOS keeps the engine's own handling, which asks the app already.
Future<AppExitResponse> requestCancelableExit() async {
  final binding = ServicesBinding.instance;
  if (defaultTargetPlatform != TargetPlatform.windows) {
    return binding.exitApplication(AppExitType.cancelable);
  }
  final answer = await binding.handleRequestAppExit();
  if (answer == AppExitResponse.exit) {
    await binding.exitApplication(AppExitType.required);
  }
  return answer;
}

/// Has the window keep a close, and answer it with [requestExit].
///
/// A window that cannot keep a close is logged as a warning and closes as
/// before: start-up goes on, and only the exit hooks are lost.
Future<void> _closeAsExitRequest(Future<void> Function() requestExit) async {
  try {
    await windowManager.setPreventClose(true);
  } on Object catch (error) {
    talker.warning(
      'Desktop window: a close of the window cannot reach the exit hooks '
      '($error)',
    );
    return;
  }
  _exitOnClose.request = requestExit;
  // The listener lives as long as the process and is added once: the window is
  // set up again on a Retry from the start-up failure screen.
  if (!windowManager.listeners.contains(_exitOnClose)) {
    windowManager.addListener(_exitOnClose);
  }
}

final _ExitOnClose _exitOnClose = _ExitOnClose();

/// Answers a close of the window with [request] ([_closeAsExitRequest]), one
/// at a time.
final class _ExitOnClose with WindowListener {
  Future<void> Function() request = requestCancelableExit;

  /// Whether a request is being asked. A close that comes meanwhile, a second
  /// click on the title bar's close or the desktop's own close, asks nothing
  /// more: the app is asked once, and its exit hooks run once.
  bool _asking = false;

  @override
  void onWindowClose() {
    if (_asking) return;
    _asking = true;
    unawaited(request().whenComplete(() => _asking = false));
  }
}

/// Brings another window forward, while the app's is hidden behind it: the
/// player's, where the film shows in a window of its own. False when that isn't
/// there. The guard of the two sets it (`player_window_guard.dart`), and it is
/// null while the app's is the one to show.
Future<bool> Function()? windowInFrontOfApp;

/// Brings the window forward: shows it, restores it if it is minimised, and
/// focuses it. A second launch asks for it (`SingleInstance.watchFocusRequests`).
///
/// While a film plays in a window of its own, that one comes forward instead
/// ([windowInFrontOfApp]), and the app's stays hidden.
///
/// `restore` is called only for a minimised window, because on Windows it also
/// un-maximises: a maximised window that was only behind others must come back
/// as it was. window_manager 0.5.2's own `show` restores a minimised window
/// too; asking here keeps that so for a window manager whose `show` does not.
///
/// [activationToken] is what the desktop gave the second launch (Linux). The
/// window is then presented with it, and nothing else is asked first: each of
/// window_manager's calls would ask the desktop without the token, which GNOME
/// answers with a notification.
Future<void> focusRunningWindow([String? activationToken]) async {
  if (await windowInFrontOfApp?.call() ?? false) return;
  if (activationToken != null && await presentWithToken(activationToken)) {
    return;
  }
  await windowManager.show();
  if (await windowManager.isMinimized()) await windowManager.restore();
  await windowManager.focus();
}
