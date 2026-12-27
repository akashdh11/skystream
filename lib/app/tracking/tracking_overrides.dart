import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:skystream/common/tmdb_account/tmdb_account.dart'
    show tmdbAccountProvider;
import 'package:skystream/common/tracking/tracker.dart'
    show TitleAccount, Tracker;
import 'package:skystream/common/tracking/tracker_sessions.dart'
    show trackerOwnerAskProvider, trackerReportsDropProvider;
import 'package:skystream/common/tracking/watch_tracker.dart'
    show watchTrackerProvider;
import 'package:skystream/features/accounts/accounts.dart'
    show accountsWatchTrackerProvider, trackerReportsProvider;

/// The overrides that join the trackers to the rest of the app:
/// - `watchTrackerProvider`, what the player tells of a play and asks for the
///   places of other devices, answers with the accounts' own;
/// - `trackerReportsDropProvider`, what a sign-out calls, takes that service off
///   every report that still waits, and at TMDB the films that do;
/// - `trackerOwnerAskProvider`, what a sign-in and the round call, has the queue
///   of those reports learn whose the sign-in is, or TMDB's account does.
///
/// The root `ProviderScope` takes them before the first frame, and so does the
/// test harness. A scope accepts one override of a provider, so a test of the
/// player gives its own tracker instead of these.
List<Override> trackingOverrides() => [
  watchTrackerProvider.overrideWith(
    (ref) => ref.watch(accountsWatchTrackerProvider),
  ),
  trackerReportsDropProvider.overrideWith(
    (ref) =>
        (service) => switch (service) {
          Tracker() => ref.read(trackerReportsProvider).drop(service),
          TitleAccount.tmdb => ref.read(tmdbAccountProvider).forgetWaiting(),
        },
  ),
  trackerOwnerAskProvider.overrideWith(
    (ref) =>
        (service) => switch (service) {
          Tracker() => ref.read(trackerReportsProvider).learnOwner(service),
          TitleAccount.tmdb => ref.read(tmdbAccountProvider).learnOwner(),
        },
  ),
];
