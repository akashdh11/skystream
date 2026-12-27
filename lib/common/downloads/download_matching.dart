/// What the manager does when it compares a row with what the executor says of
/// the same download (plan 5B, R2).
///
/// **The row says what the person wants, the executor what is going on.**
library;

import 'package:sky_core/sky_core.dart' show DownloadPhase, DownloadProblem;
import 'package:sky_downloads/sky_downloads.dart';

/// What the person wants of a download, by its row.
enum DownloadWish {
  /// It is to go on: queued, starting, running, or waiting.
  goesOn,
  paused,
  failed,
  done,

  /// It is being removed: its row is marked, and no list shows it.
  removed,

  /// There is no row.
  none,

  /// Its row isn't the manager's to judge: v2's downloader has the task still,
  /// or nobody has said yet how the download stands.
  notOurs;

  /// The wish of a row in [phase].
  factory DownloadWish.of(DownloadPhase? phase) => switch (phase) {
    null => notOurs,
    DownloadPhase.queued ||
    DownloadPhase.starting ||
    DownloadPhase.running ||
    DownloadPhase.waiting => goesOn,
    DownloadPhase.paused => paused,
    DownloadPhase.failed => failed,
    DownloadPhase.done => done,
  };
}

/// Whether "Resume all" is about a download that stands in [phase] for
/// [problem]: a paused one, and one that stopped for want of room, access, a
/// line, a first link or what only debrid has. An evening without internet, or
/// with a provider that was down, stops ten in a row, and nobody wants to start
/// each by hand. Those whose link is dead stay: a new one can be poorer, and
/// that is asked for one by one.
bool isForResumeAll(DownloadPhase? phase, DownloadProblem? problem) =>
    switch (phase) {
      DownloadPhase.paused => true,
      DownloadPhase.failed => switch (problem) {
        DownloadProblem.noSpace ||
        DownloadProblem.noPermission ||
        DownloadProblem.noNetwork ||
        DownloadProblem.siteBusy ||
        DownloadProblem.noLink ||
        DownloadProblem.debridSignIn ||
        DownloadProblem.debridFetches ||
        DownloadProblem.debridAccount => true,
        _ => false,
      },
      _ => false,
    };

/// What is to be done.
enum DownloadStep {
  nothing,

  /// The row says what the executor says.
  follow,

  /// The row is paused.
  pause,

  /// It is handed over again: it stopped, and nobody wanted that, or the
  /// executor doesn't know it. A film that lies at its place then is somebody
  /// else's: of its own the executor keeps its word until it is told to forget
  /// it.
  goOn,

  /// The executor says that the film is there: the file is looked at.
  lookAtFile,

  /// The row has failed, for the executor's reason.
  fail,

  /// It is stopped at the executor, and its part stays.
  stopThere,

  /// It is stopped, its files are deleted, then its row goes.
  finishRemoval,

  /// It is stopped at the executor, and its part goes.
  removeThere,

  /// The executor forgets it: the row is done, or there is none. The film stays.
  forgetThere,
}

/// What is to be done for a download that the person wants [wish] of, and that
/// the executor has in [state], or doesn't know (null).
///
/// - [wasAsked]: the executor stands still because this app has just told it to.
///   What happens then has a reason, and whoever told it does the rest.
/// - [isFromBefore]: the executor has said it before this start of the app, and
///   the row has been ordered to begin since. A kill came before the order.
/// - [isOutdated]: the executor has said it before it was last ordered to go on,
///   and hasn't heard of that order yet: there was no engine.
/// - [isOurs]: the executor only has what this app has given it. It only counts
///   without a row. Where v2's own downloader goes on (iOS), one of v2's that has
///   none is left alone, since an import that failed must never cost somebody all
///   their downloads.
DownloadStep stepFor(
  DownloadWish wish,
  ExecutorState? state, {
  bool wasAsked = false,
  bool isFromBefore = false,
  bool isOutdated = false,
  required bool isOurs,
}) {
  switch (wish) {
    case DownloadWish.notOurs:
      return DownloadStep.nothing;
    case DownloadWish.removed:
      return DownloadStep.finishRemoval;
    case DownloadWish.none:
      return switch (state) {
        null => DownloadStep.nothing,
        _ when !isOurs => DownloadStep.nothing,
        StateDone() => DownloadStep.forgetThere,
        _ => DownloadStep.removeThere,
      };
    case DownloadWish.goesOn:
      return switch (state) {
        StateQueued() ||
        StateStarting() ||
        StateRunning() ||
        StateWaiting() => DownloadStep.follow,
        StatePaused() || StateCancelled() when wasAsked => DownloadStep.nothing,
        // A person's Cancel in the system's progress and the system's own end
        // look the same. Neither may take away what has arrived. And the button
        // of Android's notification was pressed while no app listened. But a
        // Resume that came after it counts more.
        StatePaused(by: PausedBy.systemProgress || PausedBy.notification)
            when !isOutdated =>
          DownloadStep.pause,
        // iOS does that after a swipe, and a kill between the row and the order
        // leaves it.
        null || StatePaused() || StateCancelled() => DownloadStep.goOn,
        StateDone() => DownloadStep.lookAtFile,
        // The person has pressed Retry or chosen another link since.
        StateStopped() when isFromBefore || isOutdated => DownloadStep.goOn,
        StateStopped() => DownloadStep.fail,
      };
    case DownloadWish.paused || DownloadWish.failed:
      return switch (state) {
        StateQueued() ||
        StateStarting() ||
        StateRunning() ||
        StateWaiting() => DownloadStep.stopThere,
        // One that failed can be there by now: its card was only out.
        StateDone() => DownloadStep.lookAtFile,
        null ||
        StatePaused() ||
        StateCancelled() ||
        StateStopped() => DownloadStep.nothing,
      };
    case DownloadWish.done:
      return switch (state) {
        null => DownloadStep.nothing,
        StateDone() => DownloadStep.forgetThere,
        // The film is there, so nobody needs a part of it.
        _ => DownloadStep.removeThere,
      };
  }
}
