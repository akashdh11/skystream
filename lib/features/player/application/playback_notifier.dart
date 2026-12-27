import 'dart:async';

import 'package:clock/clock.dart';
import 'package:collection/collection.dart';
import 'package:flutter/foundation.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import '../domain/playback_value.dart';
import 'cue_clock.dart';
import 'engine_report_tap.dart';
import 'engine_subtitles.dart';

/// Every report of one engine as one value, and what the player's widgets
/// need beside it: the engine for commands and the clock for drawn subtitles.
/// `PlayerSession` owns the one for its engine.
///
/// The app plays, pauses, seeks and sets the speed and the delays through this,
/// never on [engine] itself, or its asks would not be counted or remembered.
final class PlaybackNotifier extends ChangeNotifier
    implements ValueListenable<PlaybackValue> {
  PlaybackNotifier(this.engine) {
    _subscriptions = [
      engine.snapshots.listen(_onSnapshot),
      engine.events.listen(_onEvent),
    ];
  }

  /// How long a wait for data lasts before it shows.
  static const _stallDelay = Duration(seconds: 1);

  /// How long after its picture an engine may say that it can seek for a place
  /// that was asked for before. By then the viewer has seen where the film went
  /// on, and can ask again.
  static const _lateSeek = Duration(seconds: 10);

  final PlayerEngine engine;

  late final List<StreamSubscription<Object>> _subscriptions;

  /// What the engine has said.
  PlaybackValue _said = const PlaybackValue();

  /// The same, and over it what a film had that opens again: see [_withLetGo].
  PlaybackValue _value = const PlaybackValue();
  Timer? _stallTimer;
  Timer? _secondTimer;

  /// The first clock that said the position the engine still says.
  PlaybackClock _since = PlaybackClock.zero;
  final _cues = ValueNotifier<List<TextCue>>(const []);
  final _secondCues = ValueNotifier<List<TextCue>>(const []);
  final _clock = SnapshotCueClock();
  int _seeks = 0;

  /// Counts what [seekTo] was asked for: a place that waits for [canGoTo]'s
  /// answer is out of date once there is another.
  int _seekAsks = 0;
  bool _disposed = false;
  int _pauses = 0;

  /// Whether the pause that the engine is about to report is [hush]'s.
  bool _hushed = false;

  /// What the film had that opens again under the bars: see [opensAgain].
  _LetGo? _letGo;

  /// Where the last seek goes, until there is a picture. What fails on the way
  /// there may say the place it has come from.
  Duration? _goesTo;

  /// Whether the engine had failed by then. It goes nowhere, but the film does
  /// once it opens again.
  bool _failedBefore = false;

  /// A place that was asked for meanwhile, for an engine that can't seek yet,
  /// and until when it counts.
  ({Duration place, DateTime until})? _late;

  @override
  PlaybackValue get value => _value;
  CueClock get cueClock => _clock;

  /// Whether what played is opened again by the app under the bars, and has no
  /// picture yet.
  bool get opensAgain =>
      _letGo != null && !(_letGo!.isHandedOver && _value.pictured);

  /// What plays is let go, to be opened again at its place, [paused] or not.
  /// Until it has a picture the bars go by what it had: its place, and its
  /// length. What [isLive] has no place to keep.
  ///
  /// Nothing is open meanwhile that could go to a place, or play: a [seekTo]
  /// moves that place, and [play] and [pause] are kept for the open. Once
  /// [handsOver] was called they go to the engine, a place as soon as it can
  /// seek.
  void letGo({required bool isLive, required bool paused}) {
    final before = _letGo ??= _LetGo(
      place: _value.position,
      length: isLive ? Duration.zero : _value.duration,
      isSeekable: _value.seekable,
    )..isAsked = _failedBefore;
    before
      ..isHandedOver = false
      ..isPaused = paused;
    _show(_said);
  }

  /// The engine is about to get what opens, again or for the first time, and
  /// opens it at [startAt].
  void handsOver({required Duration startAt}) {
    unawaited(nudge(1));
    final before = _letGo;
    if (before == null) return;
    before.isHandedOver = true;
    if (before.place == startAt) before.isAsked = false;
  }

  /// It has a picture again, or something else opens.
  void hasAgain() {
    // With its picture there is nothing over what the engine says any more, and
    // nothing to tell: this can be called while somebody hears of it.
    final changes = opensAgain;
    _letGo = null;
    if (changes) _show(_said);
  }

  /// Shows what the engine has [said].
  void _show(PlaybackValue said) {
    _said = said;
    _value = _withLetGo(said);
    notifyListeners();
  }

  /// What the engine has [said], and while the film opens again what it had,
  /// where the engine doesn't know that yet.
  PlaybackValue _withLetGo(PlaybackValue said) {
    final before = _letGo;
    if (before == null) return said;
    var value = said;
    if (!before.isHandedOver) {
      // What it says is about what it was let go for.
      value = said.copyWith(
        phase: before.isPaused ? PlaybackPhase.paused : PlaybackPhase.opening,
        paused: before.isPaused,
      );
    } else if (said.pictured) {
      return said;
    }
    if (!before.keepsPlace) return value;
    if (before.isHandedOver) {
      final opens = said.phase == PlaybackPhase.opening || said.isBuffering;
      if (opens && !before.isAsked) before.place = said.position;
    }
    return value.copyWith(
      position: before.place,
      duration: value.duration > Duration.zero ? null : before.length,
      seekable: value.seekable || before.isSeekable,
    );
  }

  /// Sends the engine to the place that was asked for before it could go there.
  void _goToAsked() {
    final PlaybackValue(:phase, :pictured, :seekable, :live) = _said;
    final isOpen = switch (phase) {
      PlaybackPhase.playing ||
      PlaybackPhase.paused ||
      PlaybackPhase.buffering => true,
      _ => false,
    };
    final before = _letGo;
    if (before != null &&
        before.isAsked &&
        before.isHandedOver &&
        isOpen &&
        (pictured || seekable)) {
      before.isAsked = false;
      _late = (place: before.place, until: clock.now().add(_lateSeek));
    }
    final late = _late;
    if (late == null) return;
    // It has failed, something else opens, or it has no such place.
    final isOver = !isOpen || live || clock.now().isAfter(late.until);
    if (!isOver && !seekable) return;
    _late = null;
    if (isOver) return;
    _goesTo = late.place;
    _clock.seeking();
    unawaited(engine.seekTo(late.place));
  }

  /// The lines of a text track inside the media that are due now, from an
  /// engine that leaves drawing them to the app.
  ValueListenable<List<TextCue>> get cues => _cues;

  /// The same of a second subtitle, while one shows beside the first.
  ValueListenable<List<TextCue>> get secondCues => _secondCues;
  EngineCapabilities get capabilities => engine.capabilities;

  /// What it is told of the lines that it draws itself.
  late final EngineSubtitles engineSubtitles = EngineSubtitles(engine);

  /// Whether SkyStream reads and draws subtitle files itself. An engine that
  /// takes files has those of the link from its source, and lists them with the
  /// video's own tracks.
  bool get appDrawsFiles => !capabilities.externalSubtitles;

  /// How many pictures a second the film has, where the engine says so: in the
  /// quality that plays, or else in the first that tells.
  double? get filmFrameRate {
    double? first;
    for (final track in engine.tracks) {
      final rate = track.ref.type == TrackType.video ? track.frameRate : null;
      if (rate == null) continue;
      if (track.selected) return rate;
      first ??= rate;
    }
    return first;
  }

  /// How often a seek and a pause were asked for, whoever asked: the app, the
  /// system's controls, another app that takes the sound. Compare two readings:
  /// one press may count twice.
  int get seekRequests => _seeks;
  int get pauseRequests => _pauses;

  Future<void> play() => _playsLater(true) ? Future.value() : engine.play();

  Future<void> pause() {
    _pauses++;
    return _playsLater(false) ? Future.value() : engine.pause();
  }

  /// Keeps for the open that comes whether it [plays]. False while the engine
  /// has something that can be played and paused.
  bool _playsLater(bool plays) {
    final before = _letGo;
    if (before == null || before.isHandedOver) return false;
    before.isPaused = !plays;
    _show(_said);
    return true;
  }

  /// Silences what plays until another source opens. Nobody has asked for that
  /// pause, so it doesn't count: what opens next plays.
  Future<void> hush() async {
    if (_value.paused) return;
    _hushed = true;
    await engine.pause();
  }

  /// The speed that the viewer has set, and what [nudge] makes of it.
  double _rate = 1;
  double _nudge = 1;

  /// Whether the engine's speed may still be one that nobody has set.
  bool _isNudged = false;

  /// The speed as the viewer sets and sees it.
  Future<void> setRate(double rate) {
    _rate = rate;
    return engine.setRate(rate * _nudge);
  }

  /// Runs a little faster or slower than the viewer's speed, by [factor], and
  /// shows nothing of it. 1 ends it, and so does the next open.
  Future<void> nudge(double factor) {
    final can = capabilities;
    if (factor == _nudge || can.maxRate <= can.minRate) return Future.value();
    if (!_isNudged) _rate = _said.rate;
    _isNudged = true;
    _nudge = factor;
    return engine.setRate((_rate * factor).clamp(can.minRate, can.maxRate));
  }

  /// The speed to show for the engine's.
  double _shownRate(double engines) {
    if (!_isNudged) return engines;
    // It has heard of the end.
    if (_nudge == 1 && (engines - _rate).abs() < 0.001) _isNudged = false;
    return _rate;
  }

  /// Hears the volume that the viewer sets, 1.0 being the recording's own.
  void Function(double volume)? onVolumeSet;

  Future<void> setVolume(double volume) {
    onVolumeSet?.call(volume);
    return engine.setVolume(volume);
  }

  /// Whether the source playing can go to a place. It may have to ask the
  /// server first. Null: to every place.
  ///
  /// The seeks of the app ask here. One of the system's controls is the
  /// engine's own, and is over before the app hears of it.
  FutureOr<bool> Function(Duration position, SeekMode mode)? canGoTo;

  /// Hears that the source had to be asked, and can't go to the place that was
  /// asked for last. Of one that somebody has left for another it hears nothing.
  VoidCallback? onRefused;

  /// Goes to [position], and says whether it does: not where the source can't
  /// ([canGoTo]), nor where another place was asked for before that was known.
  Future<bool> seekTo(Duration position, {SeekMode mode = SeekMode.exact}) {
    final ask = ++_seekAsks;
    Future<bool> go() {
      _seeks++;
      final before = _letGo;
      if (before != null && before.keepsPlace && !before.canSeek(engine)) {
        before
          ..place = position
          ..isAsked = true;
        _show(_said);
        return Future.value(true);
      }
      _late = null;
      _goesTo = position;
      if (_said.phase == PlaybackPhase.error) {
        _failedBefore = true;
        _show(_said.copyWith(position: position));
        return Future.value(true);
      }
      _clock.seeking();
      return engine.seekTo(position, mode: mode).then((_) => true);
    }

    return switch (canGoTo?.call(position, mode) ?? true) {
      true => go(),
      false => Future.value(false),
      final Future<bool> answer => answer.then((can) {
        if (ask != _seekAsks || _disposed) return false;
        if (can) return go();
        onRefused?.call();
        return false;
      }),
    };
  }

  /// Goes to the edge of a live stream, on an engine with
  /// `EngineCapabilities.liveEdgeSeek`.
  Future<void> seekToLiveEdge() {
    _seeks++;
    return engine.seekToLiveEdge();
  }

  /// Sets the delays. One that isn't named keeps its value. Remembered here,
  /// since no snapshot carries them.
  Future<void> setDelays({Duration? audio, Duration? subtitles}) {
    var a = audio ?? value.audioDelay, s = subtitles ?? value.subtitleDelay;
    // An engine that has lost one of the two, as on another route inside it,
    // would refuse the one that is named as well.
    if (audio == null && !capabilities.audioDelay) a = Duration.zero;
    if (subtitles == null && !capabilities.subtitleDelay) s = Duration.zero;
    _show(_said.copyWith(audioDelay: a, subtitleDelay: s));
    return engine.setDelays(audio: a, subtitles: s);
  }

  void _onSnapshot(PlayerSnapshot s) {
    debugEngineReportTap?.call(engineReportOf(s));
    // Opened paused by the app: nobody has paused it.
    final justOpened =
        s.state == PlaybackState.opening &&
        _said.phase != PlaybackPhase.opening;
    final pausesNow = s.paused && !_said.paused && !justOpened;
    // Nor when nobody is there.
    if (pausesNow && !s.isDormant && !_hushed) {
      _pauses++;
      // The system's controls reach an engine that has nothing to play as well.
      if (_letGo case final before? when !before.isHandedOver) {
        before.isPaused = true;
      }
    }
    if (pausesNow || justOpened) _hushed = false;

    final fresh =
        s.state == PlaybackState.opening || s.state == PlaybackState.idle;
    final pictured =
        s.state == PlaybackState.ready || (!fresh && _said.pictured);
    final waits = s.state == PlaybackState.buffering && pictured && !s.paused;
    if (waits) {
      // One timer to a wait. It stays here once it has fired.
      _stallTimer ??= Timer(_stallDelay, _onStalled);
    } else {
      _stallTimer?.cancel();
      _stallTimer = null;
    }

    // It says that it plays, and a second later it is still where it was. Taken
    // at its word the position would run on over a picture that stands, and
    // nobody would notice the stall.
    final clock = s.clock;
    if (!clock.playing || !_since.playing || clock.anchor != _since.anchor) {
      _since = clock;
    }
    final stuck =
        clock.anchorMicros - _since.anchorMicros >=
        Duration.microsecondsPerSecond;

    // A source is opened or let go: the tracks of the one before went with it,
    // without an event, and so did what was said of its failure.
    final carried = fresh
        ? PlaybackValue(
            audioDelay: _said.audioDelay,
            subtitleDelay: _said.subtitleDelay,
            trackRevision: _said.trackRevision,
            paused: _said.paused,
            activeAudioId: _selected(engine.tracks, TrackType.audio),
            activeTextId: _selected(engine.tracks, TrackType.text),
          )
        : _said;
    if (fresh) _cues.value = _secondCues.value = const [];
    var said = PlaybackValue.fromSnapshot(
      s,
      carried: carried,
      stalled: waits && _said.stalled,
      pictured: pictured,
    );
    if (stuck) said = said.copyWith(moving: false);
    if (_isNudged) said = said.copyWith(rate: _shownRate(clock.rate));
    // Nothing goes anywhere in what has failed. The film still could, and can
    // again once it is open: the bar and the seek keys are for that.
    if (s.state == PlaybackState.failed) {
      said = said.copyWith(seekable: _said.seekable, position: _goesTo);
    } else if (s.state != PlaybackState.buffering) {
      _goesTo = null;
      _failedBefore = false;
    }
    _said = said;
    _value = _withLetGo(said);
    _goToAsked();
    _clock.take(clock);
    _awaitSecond(said);
    notifyListeners();
  }

  /// While it plays, the position is told as each of its seconds turns. An
  /// engine says nothing as long as nothing changes, and a clock that runs on
  /// is no change.
  void _awaitSecond(PlaybackValue said) {
    _secondTimer?.cancel();
    _secondTimer = null;
    if (!said.moving) return;
    final wait = _clock.timeUntil(
      Duration(seconds: _clock.position.inSeconds + 1),
    );
    // A little later, so that it has turned by then.
    if (wait == null) return;
    _secondTimer = Timer(wait + const Duration(milliseconds: 20), _onSecond);
  }

  void _onSecond() {
    var position = _clock.position;
    final length = _said.duration;
    if (!_said.live && length > Duration.zero && position > length) {
      position = length;
    }
    final said = _said.copyWith(position: position);
    _awaitSecond(said);
    _show(said);
  }

  /// The wait has lasted long enough to show: a seek that lands sooner, or a
  /// gap between two segments, never does.
  void _onStalled() {
    _show(_said.copyWith(stalled: true));
  }

  void _onEvent(PlayerEvent event) {
    switch (event) {
      case TracksChanged(:final tracks):
        _show(
          _said.withNoActiveAudio().withNoActiveText().copyWith(
            activeAudioId: _selected(tracks, TrackType.audio),
            activeTextId: _selected(tracks, TrackType.text),
            trackRevision: _said.trackRevision + 1,
          ),
        );
      case Failed(:final message):
        _show(_said.copyWith(errorDescription: message));
      case RemoteCommand(
        handled: true,
        action: RemoteAction.seekTo ||
            RemoteAction.seekForward ||
            RemoteAction.seekBackward,
      ):
        _seeks++; // The engine's own pauses show in the snapshots.
        _seekAsks++;
      case CuesChanged(:final cues, :final secondaryCues):
        _cues.value = cues;
        _secondCues.value = secondaryCues;
      case CapabilitiesChanged():
        notifyListeners(); // For what is drawn from [capabilities].
      case Ended() ||
          VideoSizeChanged() ||
          DecoderSelected() ||
          SoundMissing() ||
          PipChanged() ||
          RemoteCommand():
        break;
    }
  }

  static String? _selected(List<TrackInfo> tracks, TrackType type) => tracks
      .firstWhereOrNull((track) => track.ref.type == type && track.selected)
      ?.ref
      .id;

  @override
  void dispose() {
    _disposed = true;
    _stallTimer?.cancel();
    _secondTimer?.cancel();
    for (final subscription in _subscriptions) {
      unawaited(subscription.cancel());
    }
    _cues.dispose();
    _secondCues.dispose();
    _clock.dispose();
    super.dispose();
  }
}

/// What a film had as it was let go, to be opened again.
class _LetGo {
  _LetGo({required this.place, required this.length, required this.isSeekable});

  /// Where it stands, or goes: a seek moves it.
  Duration place;

  /// Zero for what has no place to keep.
  final Duration length;
  final bool isSeekable;

  bool get keepsPlace => length > Duration.zero;

  /// Whether the engine has it again, or gets it now.
  bool isHandedOver = false;

  /// Whether it is paused, or opens so.
  bool isPaused = false;

  /// Whether [place] was asked for, and the engine hasn't heard of it.
  bool isAsked = false;

  /// Whether [engine] has it again and can go to a place in it.
  bool canSeek(PlayerEngine engine) =>
      isHandedOver && engine.current.isSeekable;
}
