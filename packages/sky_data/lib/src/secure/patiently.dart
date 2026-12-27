import 'dart:async';

/// How long a platform has to answer a call for a secret.
const Duration secretsPatience = Duration(seconds: 10);

/// What [answer] comes to, or what [giveUp] says once the app has waited
/// [secretsPatience] for it.
///
/// It waits in ten steps, each begun when the app has noticed that the one
/// before is over, so a time in which it stood still counts as one step. On
/// Linux the plugin asks on the app's only thread, which stands while the
/// password window of a locked key ring is open, and a phone stops an app that
/// has left the screen. An app that goes on looks at the clock before it finds
/// the answer.
///
/// The `then` makes it a future of just [T]: a timeout refuses to be answered
/// with anything else than what its future was made for, and one that only ever
/// throws was made for nothing at all.
Future<T> patiently<T>(
  Future<T> answer,
  FutureOr<T> Function() giveUp, [
  int steps = 10,
]) => answer
    .then<T>((value) => value)
    .timeout(
      secretsPatience ~/ 10,
      onTimeout: () =>
          steps > 1 ? patiently(answer, giveUp, steps - 1) : giveUp(),
    );
