// A Wi-Fi that wants a sign-in, as a test gives it, for whatever asks
// `signInProbeProvider`.
import 'dart:async';

import 'package:flutter/widgets.dart' show AppLifecycleState;
import 'package:flutter_test/flutter_test.dart' show WidgetTester;
import 'package:skystream/common/net/sign_in_probe.dart' show SignInProbe;

/// A device whose Wi-Fi [wanted] a sign-in or not, or whose answers wait until
/// [land]. Give it to a test with
/// `signInProbeProvider.overrideWithValue(FakeSignInProbe())`.
final class FakeSignInProbe implements SignInProbe {
  FakeSignInProbe({
    this.wanted = false,
    this.opens = true,
    this.asksTheNetwork = false,
  });

  @override
  bool asksTheNetwork;

  /// Whether the Wi-Fi wants a sign-in.
  bool wanted;

  /// Whether the system opens the page.
  bool opens;

  /// Whether an ask from now on waits until [land].
  bool holds = false;

  /// How often it was asked.
  int asks = 0;

  /// How often the page was to be opened.
  int opened = 0;

  final _held = <Completer<bool>>[];

  @override
  Future<bool> isWanted() {
    asks++;
    if (!holds) return Future.value(wanted);
    _held.add(Completer());
    return _held.last.future;
  }

  /// The oldest answer that waits lands.
  void land({required bool wanted}) => _held.removeAt(0).complete(wanted);

  @override
  Future<bool> open() {
    opened++;
    return Future.value(opens);
  }
}

/// The person has signed in to [wifi] and comes back to the app, which asks
/// again.
void comeBackSignedIn(WidgetTester tester, FakeSignInProbe wifi) {
  wifi.wanted = false;
  tester.binding
    ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
    ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
}
