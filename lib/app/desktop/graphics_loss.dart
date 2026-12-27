/// What the app does when Windows takes the graphics device away: it starts
/// itself again.
///
/// That happens when a driver starts anew, after a sleep, or to a virtual
/// machine that was suspended. Flutter makes no new device then
/// (flutter/flutter#124194), so the window stays black for as long as the app
/// runs. The runner notices it (`windows/runner/graphics_loss.cpp`) and gives
/// this two seconds. Then it starts the new process and closes this one as the X
/// does. The new one waits for the claim (`claimAfterPredecessor`) and goes on
/// where this one was ([ComeBack]).
library;

import 'dart:async';
import 'dart:typed_data' show Int32List;

import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform;
import 'package:flutter/services.dart'
    show MethodCall, MethodChannel, MissingPluginException;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sky_core/sky_core.dart' show MultimediaItem;
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart'
    show WindowFrame;
import 'package:skystream/app/bootstrap/app_startup.dart'
    show appStartupProvider;
import 'package:skystream/app/bootstrap/startup_phase.dart' show StartupReady;
import 'package:skystream/app/desktop/come_back.dart';
import 'package:skystream/app/desktop/flutter_window.dart' show FlutterWindow;
import 'package:skystream/app/desktop/player_window_guard.dart'
    show playerWindowGuardProvider;
import 'package:skystream/app/router/app_router.dart' show appRouterProvider;
import 'package:skystream/app/router/come_back_location.dart'
    show comeBackLocation;
import 'package:skystream/common/browse/saved_title_target.dart'
    show SavedTitle, savedTitleTarget;
import 'package:skystream/common/data/data_providers.dart'
    show
        appSupportDirectoryProvider,
        historyStoreProvider,
        openProfileIdProvider;
import 'package:skystream/common/desktop/full_screen_window.dart'
    show fullScreenWindow;
import 'package:skystream/common/lifecycle/app_lifecycle_controller.dart'
    show appLifecycleControllerProvider;
import 'package:skystream/common/playback/running_film.dart'
    show runningFilmProvider;
import 'package:skystream/common/profiles/profile_choice.dart'
    show profileChoiceProvider;
import 'package:skystream/core/logger/app_logger.dart' show flushAppLog, talker;
import 'package:skystream/features/player/player.dart'
    show filmWindowProvider, fullScreenModeActive;
import 'package:window_manager/window_manager.dart' show windowManager;

/// Between this and the Windows runner.
const MethodChannel graphicsLossChannel = MethodChannel(
  'skystream/graphics_loss',
);

/// An app that started itself again stays as it is when the device is taken away
/// once more within this time: something is wrong then that no start mends, and
/// it would go round in circles. The runner has the same rule for an app that
/// doesn't answer it.
const Duration kLossAgainWithin = Duration(minutes: 10);

/// The runner waits two seconds for the answer to "lost".
const Duration _limit = Duration(milliseconds: 1700);

/// Whether the runner started this process in place of one that had lost the
/// graphics device. An answer that doesn't come is a no.
Future<bool> wasStartedAgain() async {
  try {
    final answer = await graphicsLossChannel
        .invokeMethod<bool>('wasStartedAgain')
        .timeout(const Duration(seconds: 1));
    return answer ?? false;
  } on Object catch (error) {
    talker.warning('Graphics: the runner does not answer', error.runtimeType);
    return false;
  }
}

/// Hears the runner for as long as the app's root stands, on Windows. While none
/// does, as on the page of a start that failed, the runner gets no answer in its
/// two seconds, and does it all by itself.
final graphicsLossProvider = Provider<void>((ref) {
  if (defaultTargetPlatform != TargetPlatform.windows) return;
  graphicsLossChannel.setMethodCallHandler(_GraphicsLoss(ref).hear);
  ref.onDispose(() => graphicsLossChannel.setMethodCallHandler(null));
});

final class _GraphicsLoss {
  _GraphicsLoss(this._ref);

  final Ref _ref;

  /// "lost" comes with the milliseconds since the app started itself again last,
  /// or null where somebody has started it. The answer is whether it is to do so
  /// now.
  Future<bool> hear(MethodCall call) async {
    if (call.method != 'lost') throw MissingPluginException();
    if (call.arguments case final int sinceLast
        when sinceLast < kLossAgainWithin.inMilliseconds) {
      talker.error(
        'Graphics: Windows took the device away again, '
        '${sinceLast ~/ 1000} s after the app had started itself again for it. '
        'It stays as it is',
      );
      await _step('the log', flushAppLog, _limit);
      return false;
    }
    talker.warning(
      'Graphics: Windows took the device away. The app starts itself again',
    );
    await _putAway().timeout(_limit, onTimeout: () {});
    return true;
  }

  /// What would be lost otherwise. Each step has its own limit, since mpv and the
  /// window can hang on a card that is gone, and none keeps the next from its
  /// turn.
  Future<void> _putAway() async {
    final film = _ref.read(runningFilmProvider).value;
    final page = _page(film?.now.value.item);
    final filmWindow = _ref.read(filmWindowProvider)?.value;
    // It writes the film's place at once, as Back does.
    await _step('the film', () async => film?.leave(), _limit);
    ComeBackWindow? window;
    await _step('the window', () async {
      // The film had a window of its own, and the app's comes back where that
      // was.
      if (film != null) await filmWindow?.settle();
      window = await _window();
    }, const Duration(milliseconds: 800));
    await _step(
      'the page',
      () => ComeBack(
        page: page,
        profile: _profile(),
        window: window,
      ).leaveIn(_ref.read(appSupportDirectoryProvider)),
      _limit,
    );
    await Future.wait([
      if (film != null)
        _step('the history', _ref.read(historyStoreProvider).settled, _limit),
      _ref.read(appLifecycleControllerProvider).runExitHooks(),
    ]);
  }

  static Future<void> _step(
    String what,
    Future<void> Function() work,
    Duration limit,
  ) async {
    try {
      await work().timeout(limit);
    } on Object catch (error) {
      talker.warning(
        'Graphics: $what could not be put away (${error.runtimeType})',
      );
    }
  }

  /// Null as long as the app shows none of its pages.
  Uri? _page(MultimediaItem? film) {
    try {
      if (_ref.read(appStartupProvider) is! StartupReady) return null;
      return comeBackLocation(
        _ref.read(appRouterProvider).routerDelegate.currentConfiguration,
        film: film == null ? null : savedTitleTarget(SavedTitle.ofItem(film)),
      );
    } on Object catch (error) {
      talker.warning('Graphics: no page to go back to (${error.runtimeType})');
      return null;
    }
  }

  String? _profile() {
    final id = _ref.read(openProfileIdProvider);
    return _ref.read(profileChoiceProvider).isMade(id) ? id : null;
  }

  Future<ComeBackWindow?> _window() async {
    final guard = _ref.read(playerWindowGuardProvider);
    if (guard == null) return null;
    return (
      stand: await guard.stand(),
      isMinimized: await windowManager.isMinimized(),
    );
  }
}

/// Shows the app's window as [window] says, in place of the start's ordinary way
/// (`configureDesktopWindow`), which brings it up in the middle of the first
/// screen. Answers whether it was minimised.
///
/// Its place is told while nobody sees it, and so is that it is maximised. Full
/// screen has to follow: window_manager keeps the window's style as it goes
/// there, and one that was hidden then would be so again on the way out. In Full
/// screen mode the start goes there by itself, on the screen the window is on.
Future<bool> showWindowAgain(ComeBackWindow window) async {
  final (:stand, :isMinimized) = window;
  final frame = stand.frame;
  final isInMode = fullScreenModeActive.value;
  final app = FlutterWindow();
  try {
    await app.show((
      frame: frame != null && await _isInReach(frame) ? frame : null,
      fullscreen: false,
      maximized: stand.maximized && !isInMode,
    ), isNew: true);
  } finally {
    app.dispose();
  }
  if (stand.fullscreen && !isInMode) {
    await fullScreenWindow.put(fullScreen: true);
  }
  return isMinimized;
}

/// Whether the title bar of a window at [frame] is on a screen. The one it was
/// on may have gone with the graphics card.
Future<bool> _isInReach(WindowFrame frame) async =>
    await graphicsLossChannel.invokeMethod<bool>(
      'isOnScreen',
      Int32List.fromList([frame.x + frame.width ~/ 2, frame.y + 20]),
    ) ??
    false;
