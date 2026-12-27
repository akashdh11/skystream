import 'dart:async';
import 'dart:ui' show Rect;

import 'package:flutter/foundation.dart';

import '../../skip/skip.dart' show SkipSegment;
import '../domain/playback_value.dart';
import '../domain/subtitle_style.dart' show SubtitlesOn;
import 'input/film_focus.dart';
import 'input/player_input.dart' show PlayerInput;
import 'up_next_countdown.dart';
import 'view_models/player_metrics.dart' show DeviceClass;
import 'view_models/player_prompts.dart';
import 'view_models/player_stops.dart';

/// What the player asks just now, and the way of the answers: the focus that
/// comes to a card, the countdown of the next episode, and that nothing is
/// answered twice.
///
/// It tells whenever there is something else to draw. The seconds of the
/// [countdown] tell for themselves.
final class FilmPrompts extends ChangeNotifier {
  FilmPrompts({
    required ValueListenable<PlaybackValue> playback,
    required FilmFocus focus,
    required DeviceClass Function() device,
    required void Function(PlayerStop answer) onAnswer,
    required VoidCallback onChip,
    void Function(PlayerStop? from, {required bool takesFocus})? onCard,
  }) : _playback = playback,
       _focus = focus,
       _device = device,
       _onAnswer = onAnswer,
       _onChip = onChip,
       _onCard = onCard {
    _playback.addListener(_onPlayback);
  }

  final ValueListenable<PlaybackValue> _playback;
  final FilmFocus _focus;
  final DeviceClass Function() _device;
  final void Function(PlayerStop answer) _onAnswer;

  /// The chip that skips has just taken the focus, where it can.
  final VoidCallback _onChip;

  /// A card has just come, while the focus was on this button. On most devices
  /// it leaves it there.
  final void Function(PlayerStop? from, {required bool takesFocus})? _onCard;

  /// What is asked, as far as it shows ([_shows]).
  PlayerPrompt? get prompt => _prompt;
  PlayerPrompt? _prompt;

  /// What there is to ask, whether it shows or not.
  PlayerPrompt? _asked;

  /// The part of the film that can be skipped now.
  SkipSegment? get part => _part;
  SkipSegment? _part;

  /// How long the button that skips a [part] shows by itself. After that it comes
  /// and goes with the controls.
  static const skipShows = 10;

  /// Counts those seconds, while the button can be seen and the film plays. Null
  /// outside a part, and once they are over.
  UpNextCountdown? _firstSeconds;
  bool get _areOver => _part != null && _firstSeconds == null;

  /// Whether all of the controls are up. The seek bar alone is none of them.
  bool _controls = false;

  /// Whether a screen reader is to say what shows. Of a part it does as its button
  /// comes for the first time, and not each time the controls bring it back.
  bool get isNews => _prompt is! SkipPrompt || !_wasSeen;
  bool _wasSeen = false;

  /// Whether the pointer is on the button that skips. It doesn't go from under it.
  set hovered(bool hovered) {
    if (hovered == _hovered) return;
    _hovered = hovered;
    if (!hovered) _show(_hint, _subtitles);
  }

  bool _hovered = false;

  /// So it stays while somebody is at it. On a TV it took the focus by itself, and
  /// where a remote brought it the controls are up.
  bool get _isHeld =>
      _prompt is SkipPrompt &&
      (_hovered || _device() != DeviceClass.tv && _focus.at == PlayerStop.skip);

  bool get _shows => _asked is! SkipPrompt || !_areOver || _controls || _isHeld;

  /// Stands beside the clock, whatever the [prompt] is.
  PlaceHint? get hint => _hint;
  PlaceHint? _hint;

  /// What is asked keeps clear of these. Null while none are on.
  SubtitlesOn? get subtitles => _subtitles;
  SubtitlesOn? _subtitles;

  /// The seconds until the next episode starts by itself, while it does.
  ValueListenable<int>? get countdown => _countdown;
  UpNextCountdown? _countdown;

  /// Where the chip that skips stands, or the card of the next episode, while one
  /// of them does: at the end of the seek bar.
  ValueListenable<Rect?> get cornerAt => _cornerAt;
  final _cornerAt = ValueNotifier<Rect?>(null);

  /// Whether the thumb of the seek bar is dragged. Nothing is asked over the
  /// pictures somebody looks for a place by, and nothing starts by itself
  /// meanwhile.
  bool get dragged => _dragged;
  bool _dragged = false;
  set dragged(bool dragged) {
    if (dragged == _dragged) return;
    _dragged = dragged;
    _countdown?.waits = _waits;
    _firstSeconds?.waits = _firstSecondsWait;
    notifyListeners();
  }

  /// The next episode must not start twice: that would leave one out.
  bool _answered = false;

  /// Whether the offer of another device's place has come so lately that a press
  /// on it was still meant for "Start over", which stood there. It counts
  /// neither for that nor for the film.
  bool get hintSettles => _hintSettles != null;
  Timer? _hintSettles;

  /// Whether something that is asked has been answered so lately that a second
  /// press there was still meant for that. It may be gone, and behind it is the
  /// seek bar, which would jump.
  bool get answerSettles => _answerSettles != null;
  Timer? _answerSettles;

  bool get _waits =>
      _dragged || !_playback.value.isPlaying || _playback.value.stalled;

  /// Takes what is to be asked now, over these [subtitles], while the film is in
  /// this [part] and the [controls] are up or not.
  void ask(
    PlayerPrompt? prompt,
    PlaceHint? hint, {
    SubtitlesOn? subtitles,
    SkipSegment? part,
    bool controls = false,
  }) {
    _asked = prompt;
    _controls = controls;
    if (part?.startTime != _part?.startTime ||
        part?.endTime != _part?.endTime) {
      _begin(part);
    }
    _show(hint, subtitles);
    _firstSeconds?.waits = _firstSecondsWait;
  }

  /// The film has come into [part], or out of one.
  void _begin(SkipSegment? part) {
    _part = part;
    _wasSeen = false;
    _firstSeconds?.dispose();
    _firstSeconds = part == null
        ? null
        : UpNextCountdown(
            skipShows,
            waits: true,
            onEnd: () {
              _firstSeconds?.dispose();
              _firstSeconds = null;
              _show(_hint, _subtitles);
            },
          );
  }

  void _show(PlaceHint? hint, SubtitlesOn? subtitles) {
    final before = _prompt;
    final prompt = _shows ? _asked : null;
    final moves = subtitles != _subtitles;
    _subtitles = subtitles;
    if (prompt == before && hint == _hint) {
      if (moves && (prompt != null || hint != null)) notifyListeners();
      return;
    }
    final comes = prompt != null && !prompt.goesOnFrom(before);
    final hintComes = hint != null && hint.runtimeType != _hint?.runtimeType;
    // Somebody is at the hint that goes. A press now is meant for that one.
    final leavesHint =
        hintComes && _hint != null && _focus.at == PlayerStop.startOver;
    _prompt = prompt;
    _hint = hint;
    if (prompt is! SkipPrompt) {
      _wasSeen = _wasSeen || before is SkipPrompt;
      _hovered = false;
    }

    if (comes) _answered = false;
    final counts = prompt is UpNextPrompt && prompt.counts;
    if (comes || counts != (before is UpNextPrompt && before.counts)) {
      _count(counts && !_answered);
    }
    if (hintComes && hint is GoOnHint) _settleHint();
    if (comes || prompt == null) _cornerAt.value = null;

    if (leavesHint) {
      _focus
        ..park()
        ..enter(WayIn.ok);
    }
    final from = _focus.at;
    _presentStops();
    if (comes) {
      if (prompt is ChipPrompt) {
        if (_isByItself) {
          _focus.enter(WayIn.appearing);
          _onChip();
        }
      } else {
        final takesFocus = prompt.takesFocus(_device());
        if (takesFocus) _focus.enter(WayIn.asked);
        _onCard?.call(from, takesFocus: takesFocus);
      }
    }
    notifyListeners();
  }

  /// The controls have gone: the chip that was there beside them is all there is
  /// now, and has the focus as if it had just come.
  void takeFocus() {
    if (_prompt is! ChipPrompt ||
        !_isByItself ||
        _focus.at == PlayerStop.skip) {
      return;
    }
    _focus.enter(WayIn.appearing);
    _onChip();
  }

  /// Whether the chip shows whatever the controls do.
  bool get _isByItself => _prompt is! SkipPrompt || !_areOver;

  bool get _firstSecondsWait => _waits || _prompt is! SkipPrompt;

  void _settleHint() {
    _hintSettles?.cancel();
    _hintSettles = Timer(PlayerInput.chipSettles, () {
      _hintSettles = null;
      notifyListeners();
    });
  }

  /// The viewer has pressed [answer].
  void answer(PlayerStop answer) {
    if (hintSettles && answer == PlayerStop.startOver) return;
    _answerSettles?.cancel();
    _answerSettles = Timer(
      PlayerInput.chipSettles,
      () => _answerSettles = null,
    );
    if (_prompt is UpNextPrompt && answer.onCard) {
      if (_answered) return;
      _answered = true;
      _countdown?.stop();
    }
    _onAnswer(answer);
  }

  /// Where what is asked has come to stand in its corner.
  void placed(Rect? at) => _cornerAt.value = switch (_prompt) {
    ChipPrompt() || UpNextPrompt() => at,
    _ => null,
  };

  /// Where the [hint] stands, the bars know.
  void _presentStops() => _focus.present(
    startOver: _hint == null ? false : null,
    skip: _prompt is ChipPrompt,
    answers: _prompt?.answers ?? const [],
  );

  void _count(bool counts) {
    _countdown?.dispose();
    _countdown = counts
        ? UpNextCountdown(
            UpNextPrompt.seconds,
            waits: _waits,
            onEnd: () => answer(PlayerStop.playNext),
          )
        : null;
  }

  /// Where the film was last.
  Duration _at = Duration.zero;

  /// It waits while the film does, and whoever goes back before its end has all
  /// of it once more.
  void _onPlayback() {
    final at = _playback.value.position;
    // An engine isn't sure of its place to a few tenths of a second.
    if (at < _at - const Duration(seconds: 1)) {
      _countdown?.begin(UpNextPrompt.seconds);
    }
    _at = at;
    _countdown?.waits = _waits;
    _firstSeconds?.waits = _firstSecondsWait;
  }

  @override
  void dispose() {
    _playback.removeListener(_onPlayback);
    _hintSettles?.cancel();
    _answerSettles?.cancel();
    _countdown?.dispose();
    _firstSeconds?.dispose();
    _cornerAt.dispose();
    super.dispose();
  }
}
