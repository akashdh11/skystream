import 'package:meta/meta.dart';

/// What start-up does about extensions on this launch.
///
/// A launch that follows several that never finished starting leaves extensions
/// out, so that the app can come up, and show what went wrong, even if an
/// extension is what stopped it. The app decides once, early in start-up, and
/// whatever loads extensions reads the decision.
@immutable
final class SafeStartDecision {
  const SafeStartDecision({
    required this.skipExtensions,
    required this.failedStarts,
  });

  /// The decision of a launch that follows no failed start: extensions load as
  /// usual.
  static const SafeStartDecision normal = SafeStartDecision(
    skipExtensions: false,
    failedStarts: 0,
  );

  /// Whether this launch leaves extensions out.
  final bool skipExtensions;

  /// How many launches in a row did not finish starting before this one began.
  /// It is 0 for a first launch, and after a launch that did finish.
  final int failedStarts;
}
