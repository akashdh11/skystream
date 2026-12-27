import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

// `MainActivity.kt` answers.
final Future<String?> _word = const MethodChannel(
  'dev.akash.skyplayer.example/device',
).invokeMethod<String>('word');

/// Asks `tool/accept.sh` for [what], through the device's log. On a real phone
/// other apps have a say in what a test prints, as with a request of theirs to
/// the test origin. So the script tells this app a word when it starts it, and
/// listens to nothing without that.
Future<void> askScript(String kind, String what) async {
  final word = await _word ?? '';
  debugPrint([kind, if (word.isNotEmpty) word, what].join(' '));
}
