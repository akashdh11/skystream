import 'package:sky_data/sky_data.dart'
    show
        TrackerBlocked,
        TrackerFailure,
        TrackerOffline,
        TrackerRateLimited,
        TrackerWrongApp;

/// Why a sign-in came to nothing (plan 6E, Ruling 6E-R8). Somebody who leaves it
/// has no problem.
enum SignInProblem {
  /// Nobody allowed the code in time.
  expired,

  /// Somebody said no at the service.
  declined,

  /// Somebody allowed reading alone, so nothing could be written there.
  readOnly,

  /// The service doesn't take this version of the app.
  wrongApp,

  /// A web page came where data belongs: a bot check, or a network's own page.
  blocked,

  /// Nothing came.
  noAnswer,

  /// The service wants to be left alone for longer than somebody waits.
  tooOften,

  /// What came makes no sense.
  unreadable,

  /// The device couldn't store the sign-in.
  notKept,

  /// The app's own browser can't start.
  noBrowser,
}

/// What [failure] means for a sign-in.
SignInProblem problemOf(TrackerFailure failure) => switch (failure) {
  TrackerWrongApp() => SignInProblem.wrongApp,
  TrackerBlocked() => SignInProblem.blocked,
  TrackerOffline() => SignInProblem.noAnswer,
  TrackerRateLimited() => SignInProblem.tooOften,
  _ => SignInProblem.unreadable,
};
