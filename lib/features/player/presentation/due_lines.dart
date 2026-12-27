import 'dart:async' show Timer;

import 'package:flutter/foundation.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart'
    show CuePlacement, CueSpan, TextCue;

import '../application/playback_notifier.dart';
import '../domain/side_car_subtitles.dart';
import '../domain/subtitle_cues.dart' show SubtitleCue, SubtitlePlacement;

/// The lines that are due now of the subtitle that the app draws: those of a
/// file that it reads itself, else those that the engine leaves to it
/// (`CuesChanged`).
///
/// A file goes by the playback's clock and by the subtitles' delay. One timer
/// waits for the next line to come or go, so nobody hears of anything between two
/// changes, and a line is there at its moment however seldom the engine reports.
final class DueLines extends ChangeNotifier
    implements ValueListenable<List<TextCue>> {
  DueLines(this._playback, this._files) {
    _playback
      ..addListener(_onPlayback)
      ..cueClock.addListener(_look)
      ..cues.addListener(_look);
    _files.addListener(_look);
    _look();
  }

  final PlaybackNotifier _playback;
  final SideCarSubtitles _files;

  /// Waits for the next line of a file to come or go.
  Timer? _next;
  Duration _delay = Duration.zero;

  @override
  List<TextCue> get value => _value;
  List<TextCue> _value = const [];

  /// It tells several times a second. Only the delay is of any concern here.
  void _onPlayback() {
    if (_playback.value.subtitleDelay != _delay) _look();
  }

  /// Looks up what is due now, and when that changes.
  void _look() {
    _next?.cancel();
    _next = null;
    _delay = _playback.value.subtitleDelay;
    // A file is on, or a track of the film. While a file is, the engine may
    // still send the last lines of its own.
    if (_files.active == null) return _tell(_playback.cues.value);
    final timeline = _files.timeline;
    final clock = _playback.cueClock;
    final at = clock.position - _delay;
    _tell([for (final cue in timeline.at(at)) _read(cue)]);
    final change = timeline.nextChange(at);
    // Null while the film stands. The clock tells when it goes on.
    final wait = change == null ? null : clock.timeUntil(change + _delay);
    if (wait == null) return;
    // A moment later, so that it is in the new line and not at its edge.
    _next = Timer(wait + const Duration(milliseconds: 1), _look);
  }

  void _tell(List<TextCue> due) {
    if (listEquals(due, _value)) return;
    _value = due;
    notifyListeners();
  }

  static TextCue _read(SubtitleCue cue) => TextCue(
    [
      for (final span in cue.spans)
        CueSpan(span.text, bold: span.bold, italic: span.italic),
    ],
    placement: switch (cue.placement) {
      SubtitlePlacement.bottom => CuePlacement.bottom,
      SubtitlePlacement.middle => CuePlacement.middle,
      SubtitlePlacement.top => CuePlacement.top,
    },
  );

  @override
  void dispose() {
    _next?.cancel();
    _playback
      ..removeListener(_onPlayback)
      ..cueClock.removeListener(_look)
      ..cues.removeListener(_look);
    _files.removeListener(_look);
    super.dispose();
  }
}
