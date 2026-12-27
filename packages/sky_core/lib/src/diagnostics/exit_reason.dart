import 'package:meta/meta.dart';

/// Why a run of the app ended.
enum ExitReasonKind {
  /// The system ended the process to get its memory back.
  lowMemory,

  /// The app stopped responding, and the system ended it: an "Application Not
  /// Responding".
  anr,

  /// The process died of a crash in native code.
  nativeCrash,

  /// The process ended with an exception that nothing caught.
  crash,

  /// The run left the unclean-exit marker armed, so it ended while the app was
  /// in the foreground, and the marker cannot say how.
  unclean,

  /// Any other end, such as the user closing the app or the app exiting by
  /// itself.
  other,
}

/// How a run of the app ended: what the system said of it or, where it says
/// nothing, that the unclean-exit marker was left armed.
///
/// A reason holds what the source knows and no more. Whether the end counts as
/// a crash is [isAbnormal].
@immutable
final class ExitReason {
  const ExitReason({
    required this.kind,
    required this.time,
    this.description,
    this.foreground = true,
    this.onScreen = true,
    this.pssKb,
    this.rssKb,
    this.trace,
  });

  /// Why the run ended.
  final ExitReasonKind kind;

  /// When the run ended, as far as the source can tell.
  final DateTime time;

  /// The system's own words for why the run ended, or null when it gave none.
  final String? description;

  /// Whether the app was in front of the user, or as good as, when the run
  /// ended. Only a low-memory kill depends on it: see [isAbnormal].
  ///
  /// It is true unless the source says otherwise. The unclean-exit marker is
  /// armed only while the app is in the foreground, so an
  /// [ExitReasonKind.unclean] run always was.
  final bool foreground;

  /// Whether the app was on the screen when the run ended, so that somebody saw
  /// it go. It is narrower than [foreground], which a download that runs on
  /// long after the app was left has too.
  ///
  /// It is true unless the source says otherwise, as [foreground] is.
  final bool onScreen;

  /// The memory the process held when it ended, as its proportional set size
  /// in kilobytes, or null when that is not known.
  final int? pssKb;

  /// The memory the process held when it ended, as its resident set size in
  /// kilobytes, or null when that is not known.
  final int? rssKb;

  /// For an ANR, the start of the trace the system took of the app, or null.
  final String? trace;

  /// Whether the run ended badly enough to count as a crash.
  ///
  /// An ANR, a native crash, a crash and an unclean exit do, whether or not the
  /// app was in front. A low-memory kill does only when it was [foreground]:
  /// the system reclaims an app in the background as a matter of course, and
  /// that is not the app failing. Every other end does not.
  bool get isAbnormal => switch (kind) {
    ExitReasonKind.anr ||
    ExitReasonKind.nativeCrash ||
    ExitReasonKind.crash ||
    ExitReasonKind.unclean => true,
    ExitReasonKind.lowMemory => foreground,
    ExitReasonKind.other => false,
  };
}
