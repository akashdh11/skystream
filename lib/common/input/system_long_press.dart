import 'dart:io' show Platform;

import 'package:flutter/services.dart' show MethodChannel;

/// How long Android's own setting says a touch is held before it is a long
/// press, or null when the answer is not Android's to give.
///
/// Android lets the person choose this time (Accessibility, Touch and hold
/// delay), and every app is expected to follow it. The Android runner
/// (`MainActivity.kt`) answers over the `skystream/input` channel: its method
/// `longPressTimeoutMs` takes nothing and answers an int, the milliseconds of
/// `ViewConfiguration.getLongPressTimeout()`.
///
/// The answer is null off Android, which is [isAndroid] unless a test says
/// otherwise, and whenever the channel gives no usable answer: it is not there,
/// it fails, it answers something other than a number of milliseconds, or the
/// number is zero or less. The caller then keeps the platform's default, which
/// is what an `InputModalityScope` with no `longPressTimeout` uses. Nothing here
/// throws.
///
/// The app asks once, before its first frame, and gives the answer to
/// `InputModalityScope(longPressTimeout:)`. A test gives its own [channel].
Future<Duration?> readSystemLongPressTimeout({
  bool? isAndroid,
  MethodChannel channel = const MethodChannel('skystream/input'),
}) async {
  if (!(isAndroid ?? Platform.isAndroid)) return null;
  try {
    final milliseconds = await channel.invokeMethod<int>('longPressTimeoutMs');
    // A long press that takes no time would be every touch.
    if (milliseconds == null || milliseconds <= 0) return null;
    return Duration(milliseconds: milliseconds);
  } on Object {
    // Not there (a runner without the channel), failing, or a reply of another
    // type. The platform's default is all that is left.
    return null;
  }
}
