import 'dart:async' show unawaited;

import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter_riverpod/flutter_riverpod.dart'
    show ProviderListenableSelect;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_data/sky_data.dart' show PrefKeys;
import 'package:skystream/app/bootstrap/app_startup.dart'
    show appStartupProvider;
import 'package:skystream/app/bootstrap/startup_phase.dart' show StartupReady;
import 'package:skystream/app/shell/desktop_platform.dart'
    show isDesktopPlatform;
import 'package:skystream/common/data/data_providers.dart'
    show preferencesProvider;
import 'package:skystream/common/desktop/full_screen_window.dart'
    show fullScreenWindow;
import 'package:skystream/core/logger/app_logger.dart' show talker;
import 'package:skystream/features/player/player.dart'
    show fullScreenModeActive;

part 'full_screen_mode.g.dart';

/// Takes the app's window out of full screen for an Esc that had nothing left to
/// close, on the three desktops. Not where Full screen mode is on: a computer at a
/// television would fall out of it by one Back too many, and F11 is there.
///
/// It never fails: a window manager that doesn't answer leaves the window as it is.
Future<void> leaveFullScreenByEsc() async {
  if (!isDesktopPlatform(defaultTargetPlatform) || fullScreenModeActive.value) {
    return;
  }
  try {
    if (await fullScreenWindow.stands()) {
      await fullScreenWindow.put(fullScreen: false);
    }
  } on Object catch (error) {
    talker.warning(
      'Full screen: the window did not say how it stands (${error.runtimeType})',
    );
  }
}

/// Lets a change of Full screen mode ([PrefKeys.fullScreenMode]) take effect
/// while the app runs, whoever makes it: the player gets its TV layout
/// ([fullScreenModeActive]) or loses it, and the window goes into full screen or
/// out of it. Desktops only; elsewhere it follows nothing. The app's root
/// listens to it for as long as it stands.
///
/// **The launch is start-up's.** `configureDesktopWindow` puts the flag and the
/// window to what is saved, and `AppStartup` does so again once an import has
/// brought the setting. So this waits until start-up is ready, compares the
/// setting with the flag, and finds nothing to do, unless the window's set-up
/// failed before it came to the flag: then it does both here. It goes by
/// start-up's phase and not by the data layer, which it would open before the
/// first frame.
///
/// **The window stays the person's.** Who leaves full screen by F11 or by the
/// system's own button keeps the window as it is, and the setting as it is: it
/// says how the player looks and how the next launch starts, and nothing here
/// listens to the window to correct one by the other.
@Riverpod(keepAlive: true)
void fullScreenModeFollower(Ref ref) {
  if (!isDesktopPlatform(defaultTargetPlatform)) return;
  final started = ref.watch(
    appStartupProvider.select((phase) => phase is StartupReady),
  );
  if (!started) return;

  final changes = ref
      .watch(preferencesProvider)
      .watch(PrefKeys.fullScreenMode)
      .listen((saved) {
        final on = saved ?? false;
        if (fullScreenModeActive.value == on) return;
        // The player first: the window may take a while, or refuse.
        fullScreenModeActive.value = on;
        unawaited(fullScreenWindow.put(fullScreen: on));
      });
  ref.onDispose(changes.cancel);
}
