/// Who knows whether the Wi-Fi first wants a sign-in ([SignInSource]).
///
/// It stands apart from `sign_in_probe.dart`, which every screen takes, because
/// `test/flutter_test_config.dart` needs it for every test and nothing else of it.
library;

import 'package:flutter/foundation.dart' show visibleForTesting;

/// One system's way to tell whether the Wi-Fi first wants a sign-in on a page,
/// and to lead there.
///
/// It may fail, which `SignInProbe` bears, but it answers in time.
abstract interface class SignInSource {
  /// Whether [isWanted] sends a request, where the system doesn't tell.
  bool get asksTheNetwork;

  /// Whether a sign-in is wanted. True only where it is known.
  Future<bool> isWanted();

  /// Opens the page to sign in at, or what leads to it, and gives back whether
  /// something has opened.
  Future<bool> open();
}

/// Nobody knows of a sign-in: a system that doesn't tell, and every test.
final class NoSignIn implements SignInSource {
  const NoSignIn();

  @override
  bool get asksTheNetwork => false;

  @override
  Future<bool> isWanted() async => false;

  @override
  Future<bool> open() async => false;
}

/// Who answers in the app's tests in place of the system, set for every test in
/// `test/flutter_test_config.dart`. Null asks the system.
@visibleForTesting
SignInSource? debugSignInSource;

/// Who [make]s it for this device, or who answers for it in a test
/// ([debugSignInSource]).
SignInSource signInSourceOr(SignInSource Function() make) =>
    debugSignInSource ?? make();
