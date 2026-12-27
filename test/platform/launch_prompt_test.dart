import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Nobody is asked for a permission before the app has shown anything.
///
/// v2 asked for notifications during its launch, on iOS from Dart and a second
/// time from `AppDelegate`: the first thing a new user saw was a system question
/// about notifications the app had nothing to send yet, and a "no" there is
/// final. It is asked when the first download starts, where it means something.
void main() {
  test('iOS does not ask for notifications from AppDelegate', () {
    // The native half, and the only place a Dart test can see it:
    // `requestAuthorization` in `didFinishLaunchingWithOptions` fires before the
    // engine has drawn anything at all.
    final appDelegate = File('ios/Runner/AppDelegate.swift');
    expect(
      appDelegate.existsSync(),
      isTrue,
      reason: 'run this from the package root',
    );
    expect(
      appDelegate.readAsStringSync(),
      isNot(contains('requestAuthorization')),
      reason:
          'the launch sequence only installs the UNUserNotificationCenter '
          'delegate; whoever starts a download asks for the permission',
    );
  });
}
