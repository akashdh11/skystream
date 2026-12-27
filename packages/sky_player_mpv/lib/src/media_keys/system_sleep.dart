import 'dart:io';

import 'logind_sleep.dart';
import 'windows_sleep.dart';

/// [onSleep] says when it is done: the system waits a moment for it.
typedef SystemSleepFactory = SystemSleep? Function({
  required String appName,
  required Future<void> Function() onSleep,
  required void Function(String line) log,
});

/// Hears that this computer goes to sleep, right before it does.
///
/// A film that a sleeping computer cuts off goes on by itself when somebody
/// opens the lid, loud and in whatever room that is. So the engine pauses it
/// first.
abstract interface class SystemSleep {
  /// That of this system, or null on a Mac, where the app plays with another
  /// engine.
  static SystemSleep? ofThisSystem({
    required String appName,
    required Future<void> Function() onSleep,
    required void Function(String line) log,
  }) => Platform.isWindows
      ? WindowsSleep(onSleep: onSleep, log: log)
      : Platform.isLinux
      ? LogindSleep(appName: appName, onSleep: onSleep, log: log)
      : null;

  /// There is a film from now on. Nothing happens when there was one already.
  void begin();

  /// There is none any more.
  void end();
}
