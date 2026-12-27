import '../domain/playback_progress.dart';

/// Where one session picks up, as it becomes known: this device's place at
/// once, and another device's as soon as the trackers have answered.
///
/// Nobody waits for them. What is known as the film opens counts; what comes
/// later the viewer can only be offered.
final class ResumeLookup {
  /// [answer] says where the session picks up by all there is to know. It never
  /// fails.
  ResumeLookup({ResumePoint? here, required Future<ResumePoint?> answer})
    : _point = here {
    answer.then((point) {
      _point = point;
      _isAnswered = true;
    }).ignore();
  }

  /// Where it picks up by what is known now, or null for the start.
  ResumePoint? get point => _point;
  ResumePoint? _point;

  bool get isAnswered => _isAnswered;
  bool _isAnswered = false;

  /// Where the film's first picture was, once it has shown one.
  Duration? began;
}
