import 'package:skystream/common/accounts/service_check.dart';

/// Why a source of the subtitle search has no answer: it couldn't be asked, or
/// it said no. "Nothing found" is an answer, and no fault.
///
/// It holds no address, no key and no word of the service's answer, so it can
/// be logged, and shown to a person in the words of `service_answer_text.dart`.
final class SubtitleSourceFault implements Exception {
  /// [source] couldn't answer because of [why].
  const SubtitleSourceFault(this.source, this.why) : lacksEpisode = false;

  /// [source] gave a file that has other episodes, and not the one asked for.
  const SubtitleSourceFault.withoutEpisode(this.source)
    : why = const ServiceNotChecked(ServiceSilence.unreadable),
      lacksEpisode = true;

  /// The source's own name: `SubDL`.
  final String source;

  /// What it said, or why it said nothing.
  final ServiceCheck why;

  /// Whether what it gave can be read, and is for other episodes only.
  final bool lacksEpisode;

  /// Whether a person can do something about it that a new search can't: a key
  /// that is refused, a number of requests that is used up. That is worth a
  /// word even where another source found something.
  bool get needsPerson => switch (why) {
    ServiceRefused() => true,
    ServiceNotChecked(why: ServiceSilence.tooOften) => true,
    _ => false,
  };

  /// Whether it answered, and couldn't be read. Another question may get an
  /// answer that can.
  bool get hasAnswered => switch (why) {
    ServiceNotChecked(why: ServiceSilence.unreadable) => true,
    _ => false,
  };

  @override
  String toString() => lacksEpisode
      ? 'SubtitleSourceFault($source, without the episode)'
      : 'SubtitleSourceFault($source, $why)';
}
