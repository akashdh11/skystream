import 'dart:io';

import 'package:flutter/services.dart' show MethodChannel;
import 'package:skystream/core/logger/app_logger.dart' show talker;

/// What the Windows and the Linux runner do for a second launch of the app, and
/// the Linux one for the player's window (`windows/runner/flutter_window.cpp`,
/// `linux/runner/my_application.cc`).
const MethodChannel foregroundChannel = MethodChannel('skystream/foreground');

/// Lets the instance that is already running come forward, from a second
/// launch, on Windows. Elsewhere it does nothing.
///
/// Windows gives the foreground only to a process the person has just started or
/// used, which is this one. It may pass that on (`AllowSetForegroundWindow`),
/// to the process whose window is the app's. Without it the running window only
/// flashes in the taskbar.
///
/// It never throws: the request to come forward is worth making without it.
Future<void> passForegroundOn({bool? onWindows}) async {
  if (!(onWindows ?? Platform.isWindows)) return;
  try {
    await foregroundChannel.invokeMethod<bool>('passOn');
  } on Object catch (error, stack) {
    talker.warning(
      'Single instance: the right to come forward was not passed on',
      error,
      stack,
    );
  }
}

/// Brings this window forward with [activationToken], which the desktop gave to
/// a second launch, on Linux. Answers whether the desktop was asked.
///
/// Under Wayland a window cannot take the focus by itself: GNOME says "is
/// ready" in a notification instead. With the token of a start that the person
/// asked for, it comes forward, out of its minimised state and from another
/// workspace as well.
Future<bool> presentWithToken(String activationToken) async {
  try {
    await foregroundChannel.invokeMethod<void>('present', activationToken);
    return true;
  } on Object catch (error, stack) {
    talker.warning(
      'Single instance: the window was not presented with its token',
      error,
      stack,
    );
    return false;
  }
}

/// Gives the player's window with this number the app's picture, under X11.
///
/// Some desktops, XFCE and MATE among them, show the picture that a window
/// carries, and the player's comes with mpv's. It never throws: a film plays
/// under the wrong picture too.
Future<void> giveAppIconTo(int window) async {
  try {
    await foregroundChannel.invokeMethod<void>('icon', window);
  } on Object catch (error, stack) {
    talker.warning(
      'Desktop: the player\'s window kept its own icon',
      error,
      stack,
    );
  }
}
