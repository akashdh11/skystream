import 'dart:io';

import 'device.dart';
import 'harness.dart';
import 'origin.dart';
import 'script.dart';

const app = 'dev.akash.skyplayer.example';

/// Where `tool/accept.sh` puts what a command said. On a real phone that is this
/// app's own folder on the shared storage, which the shell can write into and
/// from Android 11 on no other app can read: they have no business with what the
/// system knows. The app's private folder is open to the shell in a debug build
/// alone, and the suite also runs as the app ships.
final _said = File(
  isRealPhone
      ? '/sdcard/Android/data/$app/files/sky-shell.txt'
      : '/data/local/tmp/sky-shell.txt',
);

/// Has `tool/accept.sh` run [command] in the device's shell, and gives what it
/// said. The shell may do what an app may not: press keys, switch the screen
/// off, and read what the system knows.
Future<String> shell(String command) async {
  final id = '${DateTime.now().microsecondsSinceEpoch}';
  // The shell must not be the first there: the folder would be its own then.
  if (isRealPhone) await sharedFolder();
  var asked = 0;
  await waitUntil(
    () async {
      // Again now and then: the script may have read half a line.
      if (asked++ % 100 == 0) await askScript('SHELL', '$id $command LLEHS');
      final done = await Process.run('getprop', ['debug.sky.shell']);
      return '${done.stdout}'.trim() == id;
    },
    orSay: () => 'nobody ran $command',
    limit: const Duration(seconds: 90),
  );
  final said = await _said.readAsString();
  if (isRealPhone) await _said.delete();
  return said;
}

/// What this app has written into Android's log, or only what came [since] then:
/// an earlier run's lines may still be there. Every app may read its own lines
/// there; those of a real phone's other apps nobody has to see.
Future<String> ownLog({DateTime? since}) async {
  final from = [
    if (since != null) ...['-T', '$since'.substring(5, 23)],
  ];
  return (await Process.run('logcat', ['-d', ...from])).stdout as String;
}

/// Presses a media [key], as a headset or the lock screen does: `play`, `pause`.
Future<void> pressMediaKey(String key) async {
  final said = await shell('cmd media_session dispatch $key');
  // Android 9 doesn't know that. Its own program for it names no sender, and
  // Media3 1.11.1 throws at that. Android 12 knows it, but names no sender
  // either, and its media service hands on no such key. No headset does so.
  if (said.contains('No shell command') ||
      said.contains('packageName may not be empty')) {
    final code = key.toUpperCase().replaceAll('-', '_');
    await shell('input keyevent KEYCODE_MEDIA_$code');
  }
}

/// What the system knows of this app's media session, or null without one.
Future<SystemSession?> systemSession() async {
  final all = await shell('dumpsys media_session');
  // Each begins with a line of its own, less far to the right than the rest.
  final at = all.indexOf('package=$app\n');
  if (at < 0) return null;
  final end = all.indexOf('metadata:', at);
  final line = all.indexOf('\n', end);
  return SystemSession._(all.substring(at, line < 0 ? null : line));
}

/// A session's part of `dumpsys media_session`.
extension type SystemSession._(String text) {
  /// `PLAYING`, `PAUSED`, `BUFFERING`, `STOPPED` or `NONE`.
  String? get state {
    final said = RegExp(r'state=PlaybackState \{state=(\w+)')
        .firstMatch(text)?[1];
    // Older versions of Android have the number alone.
    return const {
          '0': 'NONE',
          '1': 'STOPPED',
          '2': 'PAUSED',
          '3': 'PLAYING',
          '6': 'BUFFERING',
        }[said] ??
        said;
  }

  Duration get position => Duration(
    milliseconds: int.parse(
      RegExp(r'[{ ]position=(-?\d+)').firstMatch(text)![1]!,
    ),
  );

  /// Android's bits for what it offers.
  int get actions => int.parse(RegExp(r' actions=(\d+)').firstMatch(text)![1]!);
}

/// Whether the engine keeps the processor awake.
Future<bool> isKeptAwake() async {
  final all = await shell('dumpsys power');
  // Further down it has a list of all that were ever taken.
  final now = all.substring(all.indexOf('\nWake Locks: size='));
  return now.substring(0, now.indexOf('\n\n')).contains('SkyPlayer:');
}

/// Whether the engine's service runs in the foreground, or null without it.
Future<bool?> serviceInForeground() async {
  final all = await shell('dumpsys activity services $app');
  final at = all.indexOf('SkyPlaybackService');
  if (at < 0) return null;
  return all.substring(at).contains('isForeground=true');
}

/// What the notification service has of this app, or null when that is nothing.
Future<String?> notification() async {
  final all = await shell('dumpsys notification --noredact');
  final at = all.indexOf(RegExp('NotificationRecord\\(.*pkg=$app'));
  if (at < 0) return null;
  final next = all.indexOf('NotificationRecord(', at + 1);
  return all.substring(at, next < 0 ? null : next);
}
