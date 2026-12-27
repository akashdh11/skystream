import 'dart:async';

import 'package:collection/collection.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import '../client/mpv_client.dart';
import '../client/mpv_error.dart';
import '../client/mpv_event.dart';
import 'ask_pace.dart';
import 'call_queue.dart';
import 'connection_doubt.dart';
import 'film_judge.dart';
import 'film_quality.dart';
import 'film_tracks.dart';
import 'host_info.dart';
import 'line_speed.dart';
import 'memory_share.dart';
import 'mpv_cache_plan.dart';
import 'mpv_errors.dart';
import 'mpv_options.dart';
import 'mpv_quality.dart';
import 'mpv_screen.dart';
import 'mpv_session.dart';
import 'mpv_cache_state.dart';
import 'mpv_state.dart';
import 'mpv_stats.dart';
import 'mpv_values.dart';
import 'opened_ahead.dart';
import 'running_mpv.dart';
import 'screen_sizes.dart';
import 'sound_return.dart';

/// What is open, and every way in, through and out of it.
///
/// What the app asks for takes a turn of one queue. What mpv tells goes to the
/// film's [MpvState], and whenever mpv has nothing more to say the snapshot that
/// comes out of it is shown.
///
/// A film also gets a look a few times a second, whether it moves or not: of a
/// connection that has died mpv says nothing at all.
final class MpvPlayback {
  /// [start] starts an mpv, and [onStarted] gets each one that is up. While
  /// [isUnsure], nobody knows yet what a jump of mpv means. [line] is what is
  /// known of the way to the films, and learns from them.
  MpvPlayback({
    required Future<MpvClient> Function() start,
    required this._host,
    required this._line,
    required this._reports,
    required this._screen,
    required this._isUnsure,
    required void Function(RunningMpv mpv) onStarted,
    required this._onSubtitle,
    required this._log,
    required void Function(Object error, StackTrace stack) onError,
  }) : _queue = CallQueue(onError: onError) {
    _session = MpvSession(
      start: start,
      watched: const [...MpvState.watched, ...SoundReturn.watched],
      onStarted: (mpv) {
        _sound.begin();
        _screen?.attach(mpv.client);
        onStarted(mpv);
      },
      onEvent: _receive,
      onLost: _lose,
      log: _log,
    );
  }

  final MpvHostInfo _host;
  final LineSpeed _line;
  final EngineReports _reports;
  final MpvScreen? _screen;
  final bool Function() _isUnsure;

  /// Told what kind of subtitle shows, null for none, and that also when it is the
  /// same as before.
  final void Function(String? codec) _onSubtitle;
  final void Function(String line) _log;
  final CallQueue _queue;
  late final MpvSession _session;
  final _values = MpvValues();
  late final _screens = ScreenSizes(_host);
  final _sound = SoundReturn();

  /// Is told when mpv was lost, once for each. When that is silent another one
  /// takes its place at once, and the app hears nothing.
  void Function({required bool isSilent})? onLost;

  /// What is open. Nothing more comes of the tracks of the one before.
  _Film? get _film => _openFilm;
  set _film(_Film? film) {
    _openFilm?.tracks.close();
    _openFilm = film;
  }

  _Film? _openFilm;
  bool _isDisposed = false;

  /// The encoding the viewer wants external subtitles to be read with.
  String? _subtitleEncoding;

  /// What was pressed in the system's media controls, until the snapshot shows
  /// what came of it.
  final List<RemoteCommand> _commands = [];
  final _pictures = PictureCounter();
  final _lost = LostPictures();

  /// Counts the times the app has hidden the window.
  int _hides = 0;

  Timer? _ticker;

  /// Runs while the line has to be known better than the ticks show it.
  Timer? _measurer;
  bool _isMeasuring = false;

  /// Whether the tick has asked for a look that hasn't come in yet.
  bool _isLookDue = false;
  bool _isLooking = false;

  /// Whether it has come in, so that everything new may be shown.
  bool _mayShowAll = false;

  // What the app asks for.

  /// Has mpv follow [settings] from now on. They outlive the film.
  Future<void> keep(Map<String, Object> settings) => _queue.run(
    (turn) => turn(_session.keep(settings)),
    counts: () => !_isDisposed,
  );

  /// Whether mpv has refused the start-up option [name]: the one that runs, or the
  /// one before it.
  bool lacksOption(String name) {
    if (_session.running case final mpv?) {
      _refused = {...mpv.client.refusedOptions.keys};
    }
    return _refused.contains(name);
  }

  Set<String> _refused = const {};

  /// How much the films may hold.
  final MemoryShare _memory = MemoryShare();

  /// The film that mpv opens ahead, or null.
  OpenedAhead? _ahead;
  int _timesAhead = 0;

  /// What it is to open ahead as soon as the film can do without.
  MpvOpenPlan? _aheadLater;

  /// The film that one of the two is for the time after. As long as that is only
  /// opened again, they stay.
  _Film? _aheadOf;

  /// Whether mpv is to go on with what it has opened ahead, and hasn't said yet
  /// that it does. Until then nothing else would end that.
  bool _isAheadDue = false;

  /// Has mpv open [source] beside the film. An [open] of the same takes it over.
  /// Where nothing plays there is no "beside", and nothing happens.
  ///
  /// The film comes first: this waits until all of it is there. It may have a
  /// server that allows a viewer one connection, or a line that is just enough
  /// for it. Where the two have servers of their own, a full buffer will do.
  Future<void> preload(PlaybackSource source, {required BufferBudget budget}) =>
      _turnForOpen((turn, film) async {
        final plan = openPlan(
          source,
          _host,
          start: Duration.zero,
          budget: OpenedAhead.budgetOf(budget),
        );
        if (film.mpv == null || plan is! MpvOpenPlan) return _closeAhead();
        if ((_aheadLater?.reads ?? _ahead?.reads) == plan.reads) return;
        if (_mayOpenAhead(film, plan)) return turn(_openAhead(film, plan));
        _closeAhead();
        _aheadLater = plan;
        _aheadOf = film;
      });

  bool _mayOpenAhead(_Film film, MpvOpenPlan plan) {
    if (film.state.isAlone) return false;
    final MpvState(:hasReadAll, :rests) = film.state;
    if (hasReadAll) return true;
    final server = switch (film.source) {
      RemoteSource(:final uri) => uri.host,
      _ => null,
    };
    return rests && server != Uri.tryParse(plan.address)?.host;
  }

  Future<void> _openAhead(_Film film, MpvOpenPlan plan) async {
    _aheadLater = null;
    final memory = _host.memory();
    if (memory != null && MemoryShare.isShort(memory)) return _closeAhead();
    final ahead = _ahead = OpenedAhead(
      'ahead${++_timesAhead}',
      reads: plan.reads,
    );
    _aheadOf = film;
    await film.mpv?.openAhead(ahead.name, plan.address, plan.options);
  }

  /// It isn't wanted any more, or it might take something from the film.
  void _closeAhead() {
    _aheadLater = _aheadOf = null;
    if (_ahead == null && !_isAheadDue) return;
    _ahead = null;
    _isAheadDue = false;
    unawaited(_session.running?.closeAhead());
  }

  Future<void> open(
    PlaybackSource source, {
    required Duration? start,
    required bool autoPlay,
    required BufferBudget budget,
    required TrackPreferences preferences,
    required bool keepPicture,
  }) {
    final before = _film;
    final film = _film = _Film(
      source: source,
      budget: budget,
      preferences: preferences,
      keepsPicture: keepPicture,
      state: MpvState(
        _values,
        start: start,
        paused: !autoPlay,
        isLive: source is RemoteSource ? source.isLiveHint : false,
        isKnownFilm: source is RemoteSource && source.isKnownFilm,
      ),
      quality: FilmQuality(
        _values,
        maxHeight: preferences.maxVideoHeight,
        line: source is RemoteSource ? _line : LineSpeed.local(),
        screens: () => _screens.all,
      ),
    );
    film.tracks = FilmTracks(
      subtitles: source.subtitles,
      preferences: preferences,
      state: film.state,
      values: _values,
      quality: film.quality,
      encoding: () => _subtitleEncoding,
      inTurn: (work) => _turnFor(film, work),
      onChanged: () => _tellTracks(film),
      onReadAgain: (turn) => _expectShortWait(turn, film),
      onFarOff: (time) {
        film.lacksTrack = true;
        // The viewer's own seek does as well, and leads elsewhere.
        if (film.seek?.isSent ?? true) unawaited(_goOnAt(film, time));
      },
    );
    film.hasOldPicture = keepPicture && (before?.showsPicture ?? false);
    _reports.opening(start: start, autoPlay: autoPlay);
    return _load(film, start);
  }

  /// Opens the film again inside the same `open`, to go on [at] this position: a
  /// live stream goes on at its edge. What the viewer set since then stays. The
  /// newest call counts.
  Future<void> reopen(Duration at) {
    final film = _film;
    if (film == null || film.failure != null) return Future.value();
    film.hasLostMpv = false;
    return _loadAgain(film, at);
  }

  /// Lets go of the film.
  Future<void> stop() {
    if (_film != null) _cut();
    return _letGo(unload);
  }

  /// Has the film go, and says so once [work] is done. A newer film ends that.
  Future<void> _letGo(Future<void> Function() work) {
    _film = null;
    _closeAhead();
    _keepTicking();
    return _queue.run((turn) async {
      await turn(work());
      _show(_reports.current.stopped());
    }, counts: () => _film == null && !_isDisposed);
  }

  /// Has mpv leave its film, whatever waits for a turn.
  Future<void> unload() async => _session.running?.unload();

  Future<void> setPaused(bool paused) => _turnForOpen((turn, film) async {
    final hasStepped = film.state.steppedAt != null;
    film.state.steppedAt = null;
    if (film.state.pauseWish == null) {
      // A step ends with a pause of mpv's own, whatever it was told meanwhile. A
      // pause of ours ends it here. Both go out at once: a turn can end while it
      // waits, and that pause alone would stop the film.
      if (hasStepped && !paused) unawaited(film.mpv!.set('pause', true));
      if (await turn(film.mpv!.set('pause', paused))) {
        // mpv is silent when this is what it told last, before the film's own
        // wish changed it.
        _values['pause'] = paused;
      }
    } else {
      // mpv may still be at the film before this one. It is told with the file.
      film.state.pauseWish = paused;
    }
  });

  Future<void> seek(Duration position, {required bool isExact}) {
    final film = _film;
    final current = _reports.current;
    if (film == null || !current.isSeekable) return Future.value();
    var target = MpvState.reachable(current, position);
    final now = current.clock.now;
    // Of a film in the making there is no more than up to its last part. From
    // there a step on would go back.
    final isInTheMaking = !current.isLive && current.seekableEnd != null;
    if (isInTheMaking && position > target && target <= now) {
      return Future.value();
    }
    film.farTarget = null;
    if (!film.state.canReach(target)) {
      final held = film.state.lastHeldBefore(target);
      if (held != null && (target < now || held > now)) {
        target = held;
      } else {
        // The server would send all of a film in the making up to there.
        return isInTheMaking ? Future.value() : _goFar(film, target);
      }
    }
    if (film.isScrubbing) film.scrubbedTo = target;
    return _seekTo(film, target, isExact: isExact && !film.isScrubbing);
  }

  /// Goes to a [target] that mpv doesn't hold, in a film that has come as a whole:
  /// opened again it begins there, if the server does send parts when it is asked
  /// for one. Once it has answered nobody asks again, and the newest target counts.
  Future<void> _goFar(_Film film, Duration target) async {
    film.farTarget = target;
    final file = film.state.file;
    final asked = film.partsAsked ??= _askForPart(film);
    final sendsParts = await asked;
    if (sendsParts == null && film.partsAsked == asked) film.partsAsked = null;
    if (!identical(film, _film) ||
        film.failure != null ||
        !identical(film.state.file, file) ||
        film.farTarget != target) {
      return;
    }
    film.farTarget = null;
    if (film.isScrubbing) {
      if (sendsParts ?? false) film.scrubbedTo = target;
      return;
    }
    final Duration to;
    if (sendsParts ?? false) {
      to = target;
      // Now it is mpv that has to go there. If it can't, that is the last word.
      film.partsAsked = Future.value(false);
    } else if (target < _reports.current.clock.now) {
      // The film's start is all that the server sends at once.
      to = Duration.zero;
    } else {
      // It would send the whole film up to there. If it was to begin there, that is
      // for the judge.
      return _judge();
    }
    // Else an earlier seek that is on its way would count.
    film.state.seek(to);
    return reopen(to);
  }

  /// Whether the server sends a part of the film. Null when nobody knows: it says
  /// nothing, or mpv can't ask.
  Future<bool?> _askForPart(_Film film) async {
    if (film.source is! RemoteSource || !film.state.isLoaded) return null;
    final answer = film.partAnswer = Completer<bool?>();
    final asked = film.mpv!.command(const ['curl-ask', 'part']);
    if (!(await asked).isDone) return null;
    return answer.future.timeout(_partTime, onTimeout: () => null);
  }

  /// For how long a jump waits for that.
  static const _partTime = Duration(seconds: 3);

  /// A live stream is opened again for it, unless mpv holds it up to there: that
  /// takes no time, and asks the server for nothing.
  Future<void> seekToLiveEdge() {
    final (film, current) = (_film, _reports.current);
    if (!current.isLive) return seek(Duration.zero, isExact: true);
    final now = current.clock.now;
    final held = current.isSeekable
        ? film?.state.heldEdge(now, skyMonotonicMicros())
        : null;
    return held == null ? reopen(now) : seek(held, isExact: true);
  }

  /// Stands for the file that mpv is at. Null while it goes from one to another,
  /// or has none.
  Object? get fileNow => switch (_film?.state) {
    final state? when state.isOpen => state.file,
    _ => null,
  };

  /// Goes back to mpv's [time], from where a button of the system has moved the
  /// film by the way. A film that is over stays so.
  Future<void> goBack(Duration time) async {
    final film = _film;
    if (film == null) return;
    if (_reports.current.state != PlaybackState.ended) {
      return _seekTo(film, film.state.positionOf(time), isExact: true);
    }
    final seconds = time.inMicroseconds / Duration.microsecondsPerSecond;
    await _turnFor(
      film,
      (turn) => turn(film.mpv!.command(['seek', seconds, 'absolute+exact'])),
    );
  }

  /// Sends [command], whose position is mpv's, behind the snapshot that shows
  /// what it did.
  void tell(RemoteCommand command) {
    final RemoteCommand(:action, position: time, :handled) = command;
    final film = _film;
    if (film == null || time == null) return _commands.add(command);
    final position = film.state.positionOf(time);
    film.state.jump(position, now: skyMonotonicMicros());
    _reports.show(_reports.current.seeking(position));
    _keepTicking();
    _commands.add(RemoteCommand(action, position: position, handled: handled));
    film.quality.seeking();
    unawaited(_turnFor(film, (turn) => _changeQuality(turn, film)));
  }

  /// While it is [active] seeks go to keyframes, and the quality stays: pictures
  /// have to come quickly. Afterwards the last one goes where it was to go.
  Future<void> setScrubbing(bool active) {
    final film = _film;
    if (film == null) return Future.value();
    film.isScrubbing = active;
    if (active) return Future.value();
    final last = film.scrubbedTo;
    film.scrubbedTo = null;
    return last == null
        ? _turnFor(film, (turn) => _changeQuality(turn, film))
        : seek(last, isExact: true);
  }

  /// Sets mpv's properties in [picks] for this film only. A [reopen] keeps them.
  Future<void> pick(Map<String, Object> picks) {
    _film?.picks.addAll(picks);
    return _turnForOpen((turn, film) => _sendPicks(turn, film, picks));
  }

  Future<void> selectTrack(TrackRef track) => _turnForOpen((turn, film) async {
    await film.tracks.select(turn, track);
    if (track.type == TrackType.audio) {
      film.judge.soundChanged(number: film.state.count);
    }
    await _changeQuality(turn, film);
    if (track.isOff) film.judge.trackOff(number: film.state.count);
  });

  Future<void> selectSecondarySubtitle(TrackRef? track) =>
      _turnForOpen((turn, film) async {
        await film.tracks.selectSecond(turn, track);
        if (track?.isOff ?? true) {
          film.judge.trackOff(number: film.state.count);
        }
      });

  Future<bool> addSubtitle(ExternalSubtitle subtitle) async {
    Future<bool>? isThere;
    // The turn doesn't wait for it: that would take as long as the download.
    await _turnForOpen((_, film) async {
      isThere = film.tracks.add(subtitle);
    });
    return await isThere ?? false;
  }

  /// Null means that mpv finds it out. It outlives the film.
  Future<void> setSubtitleEncoding(String? charset) {
    final isSet = _queue.run(
      (_) async => _subtitleEncoding = charset,
      counts: () => !_isDisposed,
    );
    return Future.wait([
      isSet,
      _turnForOpen((turn, film) => film.tracks.readAgain(turn)),
    ]);
  }

  /// Shows the next picture, or the one before, and pauses there. mpv sets its
  /// `pause` by itself for that. This is the one place that asks for it.
  Future<void> frameStep({required bool isBack}) =>
      _turnForOpen((turn, film) async {
        final hasPicture = film.state.hasPicture && film.state.isLoaded;
        if (!hasPicture || _reports.current.state == PlaybackState.ended) {
          return;
        }
        film.state.steppedAt = skyMonotonicMicros();
        final step = isBack ? 'frame-back-step' : 'frame-step';
        await turn(film.mpv!.command([step]));
      });

  /// mpv's numbers. They wait for nothing, and nothing waits for them.
  Future<PlaybackStats> stats() async {
    final values = await _session.running?.readAll(statsProperties) ?? const {};
    // Where the picture stands, only what is drawn over it is new.
    final isMoving = _reports.current.clock.playing;
    final shown = _pictures.add(values['vo-passes'], paused: !isMoving);
    return playbackStats(
      values,
      renderedFrames: shown,
      lostFrames: _lost.add(values, shown: shown),
      fromNetwork: _film?.comesIn.bytesPerSecond,
      isInParts: _film?.state.isInParts ?? false,
    );
  }

  /// Carries out [work] when it is its turn, whatever is open. It should end soon
  /// by itself.
  Future<void> inTurn(Future<void> Function() work) =>
      _queue.run((turn) => turn(work()), counts: () => !_isDisposed);

  /// Brings the window up without a film, and starts an mpv for it if there is
  /// none. One that doesn't start has no window to show, and the next [open] says
  /// why.
  Future<void> showWindow() {
    final hides = _hides;
    final window = _screen!.window;
    return _queue.run((turn) async {
      // Before the wait for an mpv: a newer call ends that, but the window still
      // has to come.
      unawaited(window.show());
      try {
        await turn(_session.mpv());
      } on MpvStartException {
        return window.callOff();
      }
      await turn(window.show());
    }, counts: () => hides == _hides && !_isDisposed);
  }

  /// Hides the window, and lets go of the film as [stop] does. Whatever waits for
  /// its turn, the window begins to go at once, and nothing that was asked for
  /// before brings it back.
  Future<void> hide() {
    if (_isDisposed) return Future.value();
    _hides++;
    _cut();
    final hidden = _screen!.window.hide();
    return _letGo(() => hidden);
  }

  /// The window has gone by itself, and so what is open has failed.
  void failWithWindow() {
    final film = _film;
    if (film == null || film.failure != null) return;
    _fail(film, _unknown("The player's window went away."));
  }

  /// Ends mpv. One that was lost is left alone.
  Future<void> dispose() {
    _isDisposed = true;
    _film = null;
    _keepTicking();
    _cut();
    _screen?.dispose();
    return _session.end();
  }

  // Turns.

  /// Ends the turn under way. The window goes on with what it was asked for, but
  /// nobody waits for that any more.
  void _cut() {
    _queue.cut();
    _screen?.endWaits();
  }

  /// A turn for [film]. It is over when the film is.
  Future<void> _turnFor(
    _Film film,
    Future<void> Function(Turn turn) work, {
    bool Function()? isWanted,
  }) => _queue.run(
    work,
    counts: () =>
        identical(film, _film) &&
        film.failure == null &&
        (isWanted?.call() ?? true),
  );

  /// A turn for the film that is open now, if there is one.
  Future<void> _turnForOpen(
    Future<void> Function(Turn turn, _Film film) work,
  ) async {
    final film = _film;
    if (film != null) await _turnFor(film, (turn) => work(turn, film));
  }

  /// Has mpv open the film's file, and waits until it begins with it. One that
  /// still waits for an older file gives way.
  Future<void> _load(_Film film, Duration? start) {
    film.isLoading = true;
    _cut();
    _keepTicking();
    final file = film.state.file;
    return _turnFor(
      film,
      (turn) => _sendFile(turn, film, start),
      isWanted: () => identical(file, film.state.file),
    );
  }

  Future<void> _loadAgain(_Film film, Duration at) {
    film.tracks.leave();
    final start = film.state.reload(at);
    film
      ..seek = null
      ..farTarget = null
      ..lacksTrack = false;
    final next = film.state.next(
      _reports.current,
      skyMonotonicMicros(),
      const FilmGoesOn(),
    );
    if (!_waitsForScreen(next)) _show(next);
    return _load(film, start);
  }

  Future<void> _sendFile(Turn turn, _Film film, Duration? start) async {
    final RunningMpv mpv;
    try {
      mpv = await turn(_session.mpv());
    } on MpvStartException catch (failure) {
      // It was to bring back the window of the one before.
      _screen?.detach(isSilent: false);
      return _fail(film, _unknown(failure.message));
    }
    // Not before mpv is up: by then it is known how fast the line was last time.
    _memory.begin(
      _host.memory(),
      skyMonotonicMicros(),
      held: MpvCacheState.of(_values['demuxer-cache-state']).bytes,
      isAgain: film.mpv != null,
    );
    final MpvOpenPlan plan;
    switch (openPlan(
      film.source,
      _host,
      start: start,
      budget: _memory.of(film.budget),
      preferences: film.preferences,
      openAs: film.openAs,
      startBitrate: film.quality.open(start),
      limit: lacksOption(QualityLimit.option) ? null : film.quality.limit,
    )) {
      case MpvOpenRefused(:final kind, :final message):
        return _fail(film, Failed(kind: kind, message: message));
      case final MpvOpenPlan it:
        plan = it;
    }
    if (_screen case final screen?) await turn(screen.window.comeWithPicture());
    if (mpv.holdsPicture) {
      film.hasOldPicture = film.keepsPicture;
      if (!film.keepsPicture) await turn(mpv.unload());
    }
    film
      ..mpv = mpv
      ..cache = plan.cache
      ..wait = plan.cache.startWait;
    final ahead = _ahead;
    final isTaken = ahead?.reads == plan.reads;
    film.ahead = isTaken ? ahead!.name : null;
    final loaded = mpv.load(plan.address, {
      ...plan.options,
      if (isTaken) 'open-ahead': ahead!.name,
    });
    if (isTaken) {
      _ahead = _aheadOf = null;
      _isAheadDue = true;
    } else if (!identical(_aheadOf, film)) {
      _closeAhead();
    }
    final entry = await turn(loaded);
    if (entry == null) {
      return _fail(film, _unknown('The player could not open it.'));
    }
    film.state.follow(entry.id);
    // Not before, or the film that was open would play on for a moment.
    final wish = film.state.pauseWish;
    if (wish != null && await turn(mpv.set('pause', wish))) {
      _values['pause'] = wish;
      film.state.pauseWish = null;
    }
    if (await turn(entry.hasStarted)) film.isLoading = _isAheadDue = false;
  }

  Future<void> _seekTo(_Film film, Duration target, {required bool isExact}) {
    final seek = film.seek = _SeekOrder(target, isExact: isExact);
    film.state.seek(target);
    film.quality.seeking();
    _reports.show(_reports.current.seeking(target));
    _keepTicking();
    return _turnForSeek(film, seek);
  }

  /// Of several that wait only the newest goes out. A better quality goes right
  /// before it, where the wait for it doesn't show. That has a turn of its own,
  /// since a newer seek ends this one, but must not leave half a change behind.
  Future<void> _turnForSeek(_Film film, _SeekOrder seek) {
    unawaited(_turnFor(film, (turn) => _changeQuality(turn, film)));
    return _turnFor(
      film,
      (turn) => _sendSeek(turn, film, seek),
      isWanted: () => identical(seek, film.seek) && !seek.isSent,
    );
  }

  /// Has the quality play that the engine wants by now, if that is another one.
  Future<void> _changeQuality(Turn turn, _Film film) async {
    final change = film.isScrubbing ? null : film.quality.take();
    switch (change) {
      case null:
        return;
      case QualityChange(reopen: true):
        // This turn ends with it.
        await turn(reopen(_reports.current.clock.now));
      case QualityChange(:final id, :final leaves):
        final quality = TrackRef(TrackType.video, id);
        await film.tracks.changeQuality(turn, quality, leaves: leaves);
    }
  }

  /// Has mpv go on at this second of its own time: behind a hole in the film, or
  /// without the track it waits for. It holds that place, so nothing shows.
  Future<void> _push(_Film film, double to) {
    film.state.push(to, now: skyMonotonicMicros());
    return _goOnAt(film, to);
  }

  /// Has mpv seek to this second of its own time, unless a seek or another file
  /// does it first.
  Future<void> _goOnAt(_Film film, double time) {
    final (file, seek) = (film.state.file, film.seek);
    return _turnFor(
      film,
      (turn) {
        _dropWhatLacksTrack(film);
        return turn(film.mpv!.command(['seek', time, 'absolute+exact']));
      },
      isWanted: () =>
          identical(file, film.state.file) && identical(seek, film.seek),
    );
  }

  /// Right before a seek: mpv would find the place in what it holds, which has
  /// nothing of the track that was picked last.
  void _dropWhatLacksTrack(_Film film) {
    if (!film.lacksTrack) return;
    film
      ..lacksTrack = false
      ..state.drop(now: skyMonotonicMicros())
      ..mpv!.command(const ['drop-buffers']).ignore();
  }

  Future<void> _sendSeek(Turn turn, _Film film, _SeekOrder seek) async {
    // Else it goes out once that is so. Before the file is loaded mpv would
    // refuse it.
    if (!film.state.knowsTime) return;
    await _setWait(turn, film, film.cache!.startWait);
    _dropWhatLacksTrack(film);
    final answer = film.mpv!.command([
      'seek',
      film.state.timeOf(seek.target),
      seek.isExact ? 'absolute+exact' : 'absolute+keyframes',
    ]);
    film.state.seekAnswered(
      isDone: (await turn(answer)).isDone,
      now: skyMonotonicMicros(),
    );
    seek.isSent = true;
  }

  /// Sends [picks] when the file is loaded. Else they go out once it is.
  Future<void> _sendPicks(
    Turn turn,
    _Film film,
    Map<String, Object> picks,
  ) async {
    if (film.state.isLoaded) await _setAll(turn, film, picks);
  }

  /// How much of the film has to be there before mpv plays on.
  Future<void> _setWait(Turn turn, _Film film, String wait) async {
    if (film.wait == wait) return;
    film.wait = wait;
    await turn(film.mpv!.set('cache-pause-wait', wait));
  }

  /// mpv is about to read the film again from where it is. As after a seek, it
  /// plays on with no more than a film needs to begin: this is no stall that the
  /// line has brought about.
  Future<void> _expectShortWait(Turn turn, _Film film) {
    film.readsAgainSince = skyMonotonicMicros();
    return _setWait(turn, film, film.cache!.startWait);
  }

  Future<void> _setAll(
    Turn turn,
    _Film film,
    Map<String, Object> settings,
  ) async {
    for (final MapEntry(key: name, :value) in settings.entries) {
      await turn(film.mpv!.set(name, value));
    }
  }

  // What mpv tells.

  void _receive(MpvEvent event) {
    if (event case MpvPropertyChange(:final name, :final value)) {
      _values[name] = value;
      _screens.hear(name, value);
      final hadOutput = !_sound.wantsDevices;
      _sound.hear(name, value, skyMonotonicMicros());
      if (hadOutput && _sound.wantsDevices) {
        _session.running?.observe(const [SoundReturn.devices]);
      }
    }
    final film = _film;
    film?.state.receive(event);
    switch (event) {
      case final MpvLogMessage line:
        final MpvLogMessage(:prefix, :level, :text) = line;
        _log('[$prefix] $level: $text');
        final ahead = OpenedAhead.nameIn(line);
        // What cannot be opened that way is opened as any other film, and only
        // what is said then counts.
        final isOwn = ahead == film?.ahead && (film?.state.isLoaded ?? false);
        if (ahead != null && !isOwn) return;
        // Before the film has begun it is about the one that was open. That is this
        // one, too, when it was a list and its first entry is yet to begin.
        if (film != null &&
            (film.state.isOpen ||
                film.state.end != null ||
                film.state.isFromList)) {
          final own = ahead == null ? line : OpenedAhead.unnamed(line);
          film.judge.read(
            own,
            number: film.state.count,
            file: film.state.fileNumber,
          );
          switch (own.prefix == 'curl' ? signOf(own) : null) {
            case MpvSign.sendsParts:
              film.answersPart(true);
            case MpvSign.sendsNoParts:
              film.answersPart(false);
            case MpvSign.triesAgain || MpvSign.goesOnAnew:
              break;
            default:
              // A server that refuses the film, or is gone, gets no second viewer.
              if (own.prefix == 'curl') _closeAhead();
          }
        }
      case MpvFileLoaded() when film != null && film.state.isLoaded:
        unawaited(_takeOn(film));
      case MpvEndFile(:final replacedBy?)
          when film != null && film.state.entry == replacedBy:
        // The address was a list. Only its first entry is wanted, and mpv would
        // begin with the next one by itself.
        unawaited(
          _turnFor(
            film,
            (turn) => turn(film.mpv!.command(const ['playlist-clear'])),
          ),
        );
      case MpvSettled():
        _judge();
      default:
    }
    if (_film?.state.wantsLook ?? false) unawaited(_look());
  }

  /// The film's file is loaded: reads what it is, and sends what waited for it.
  Future<void> _takeOn(_Film film) async {
    final file = film.state.file;
    film.state.know(file, await film.mpv!.readAll(MpvState.askedOnce));
    if (film.state.missedStart case final start? when film.seek == null) {
      unawaited(_goFar(film, start));
    }
    if (film.openAs == OpenAs.hls) {
      // Not when the film is opened again meanwhile: that file needs it, too.
      await _turnFor(
        film,
        (turn) => turn(film.mpv!.set(lavfFormat, '')),
        isWanted: () => identical(file, film.state.file),
      );
    }
    if (film.picks.isNotEmpty) {
      await _turnFor(film, (turn) => _sendPicks(turn, film, {...film.picks}));
    }
    await _turnFor(
      film,
      (turn) => film.tracks.take(turn, film.mpv!),
      isWanted: () => identical(file, film.state.file),
    );
    if (film.seek case final seek?) await _turnForSeek(film, seek);
  }

  /// Asks mpv for all that moves. One look at a time: while mpv is slow they
  /// would pile up.
  Future<void> _look() async {
    final film = _film;
    if (_isLooking || film == null || !film.state.isOpen) return;
    _isLooking = true;
    final look = film.state.askLook();
    final values = await film.mpv!.readAll(MpvState.askedOften);
    _isLooking = false;
    film.state.look(look, values, at: skyMonotonicMicros());
    if (_isLookDue) _mayShowAll = true;
    _isLookDue = false;
    if (_film?.state.wantsLook ?? false) unawaited(_look());
  }

  /// Asks mpv only for what is loaded, between two looks. Not while one of them
  /// is under way or waits to be judged: what loads would seem to go back then,
  /// and come a second time.
  Future<void> _measure() async {
    final film = _film;
    if (film == null || !film.state.isOpen) return;
    if (_isMeasuring || _isLooking || _mayShowAll) return;
    _isMeasuring = true;
    final state = await film.mpv!.read(FilmQuality.cacheState);
    _isMeasuring = false;
    if (state != null) film.quality.measure(state);
  }

  void _lose(RunningMpv mpv) {
    // The next one tells everything anew.
    _values.clear();
    _ahead = _aheadLater = _aheadOf = null;
    _isAheadDue = false;
    final film = _film;
    final hasFilm = film != null && film.failure == null;
    // An `open` that meets it goes on with another one.
    final goesOn = hasFilm && film.isLoading && !film.hasLostMpv;
    final isOver = hasFilm && _reports.current.state == PlaybackState.ended;
    // Nobody else takes over at once, and so the app has to know that the window
    // is gone, whatever it showed.
    _screen?.detach(isSilent: goesOn);
    onLost?.call(isSilent: goesOn);
    if (goesOn) {
      film.hasLostMpv = true;
      film.state.pauseWish ??= _reports.current.paused;
      unawaited(_loadAgain(film, _reports.current.clock.now));
      unawaited(_bringBackWindow());
    } else if (isOver) {
      // It needs none until it is opened again.
      final entry = film.state.entry!;
      film.state.receive(
        MpvEndFile(entryId: entry, reason: MpvEndFileReason.quit),
      );
      _judge();
    } else if (hasFilm) {
      _fail(film, _unknown('The player stopped working.'));
    }
  }

  /// Another mpv is on its way, and brings the window back. If none comes the app
  /// has to hear that, even when it wants no film from it any more.
  Future<void> _bringBackWindow() async {
    try {
      await _session.mpv();
    } on MpvStartException {
      // Behind the turn that waits for it, which says why the film has failed.
      // Somebody else may have started one by then, and that has the window.
      await _queue.run((_) async {
        if (_session.running == null) _screen?.detach(isSilent: false);
      }, counts: () => !_isDisposed);
    }
  }

  // What comes of it.

  void _tick() {
    _isLookDue = true;
    judgeSoon();
    unawaited(_look());
  }

  /// While mpv is in the middle of something, the end of that comes soon.
  void judgeSoon() {
    if (!(_film?.mpv?.isTelling ?? false)) _judge();
  }

  /// Only when mpv has nothing more to say: the line that explains an end comes
  /// behind it.
  void _judge() {
    if (_isUnsure()) return;
    _findOut();
    _commands
      ..forEach(_reports.send)
      ..clear();
  }

  /// Works out how things stand, and shows what is new.
  void _findOut() {
    final last = _reports.current;
    final film = _film;
    if (film == null) {
      // A film that mpv has yet to leave still shows.
      if (last.state == PlaybackState.idle) _show(MpvState.idle(last, _values));
      return;
    }
    if (film.isAskedForStart) return;
    final now = skyMonotonicMicros();
    final knewTime = film.state.knowsTime;
    film.state.settle(last, now, isWell: film.judge.isWell);
    if (film.seek case final seek? when !knewTime && film.state.knowsTime) {
      unawaited(_turnForSeek(film, seek));
    }
    if (film.failure == null &&
        last.state != PlaybackState.ended &&
        (film.state.leavesItsStart() || film.state.startsBehindIt())) {
      unawaited(_loadAgain(film, last.clock.positionAt(now)));
      return;
    }
    final verdict = switch (film.failure) {
      final failure? => FilmHasFailed(failure),
      // Only the viewer leads away from the end, and that shows before this. mpv
      // may go over the last of the film again, for a setting that has changed.
      null when last.state == PlaybackState.ended => const FilmIsOver(),
      null => film.judge.judge(film.state.reading(last, now), now),
    };
    film.state.standsAt = verdict is FilmIsOver ? null : film.judge.lostAt;
    switch (verdict) {
      case FilmHasFailed(:final failure) when film.failure == null:
        return _fail(film, failure);
      case FilmOpensAgain(:final at, :final openAs):
        film.openAs = openAs;
        unawaited(_loadAgain(film, at));
        return;
      case FilmNeedsPush(:final to):
        unawaited(_push(film, to));
      case FilmIsSoughtBehind(:final to):
        unawaited(_push(film, film.state.timeOf(to)));
      case FilmReadsTooFar():
        unawaited(pick(const {_readAhead: '1'}));
      case FilmIsSilent():
        if (film.tracks.soundLost() case (final lost, final other)?) {
          // Not before that is done: until then more of the old one is refused.
          unawaited(
            _turnFor(
              film,
              (turn) => film.tracks.replaceSound(turn, lost: lost, by: other),
            ).whenComplete(
              () => film.judge.soundChanged(number: film.state.count),
            ),
          );
        } else if (!film.isSoundMissing) {
          film.isSoundMissing = true;
          _reports.send(const SoundMissing());
        }
      default:
    }
    final hasStopped = film.state.end?.reason == MpvEndFileReason.stop;
    if (hasStopped && film.failure == null) {
      // Somebody else had mpv let go of it.
      _film = null;
      _keepTicking();
      return _show(last.stopped());
    }

    final next = film.state.next(last, now, verdict);
    if (_waitsForScreen(next)) return _comeUp(film, _screen!);
    final hasLooked = _mayShowAll;
    final showsAll = hasLooked || _ticker == null;
    _mayShowAll = false;
    if (last.state == PlaybackState.ready &&
        next.state == PlaybackState.buffering &&
        film.expectsStall) {
      film.stalls.add(now);
    }
    if (showsAll || _isUrgent(last, next)) _show(next);
    if (verdict case FilmIsInTrouble(:final failure)) _reports.send(failure);
    _tellMore(film);
    _askNetwork(film, now);
    _askServer(film, now, isPaused: next.paused);
    if (_sound.isDue(now)) {
      unawaited(
        _turnFor(film, (turn) => turn(film.mpv!.command(const ['ao-reload']))),
      );
    }
    if (_memory.isDue(now)) {
      final memory = _host.memory();
      if (memory != null && MemoryShare.isShort(memory)) _closeAhead();
      _memory.look(memory, now, held: film.state.heldBytes);
    }
    if (_aheadLater case final plan? when _mayOpenAhead(film, plan)) {
      unawaited(_openAhead(film, plan));
    }
    if (hasLooked) {
      film.comesIn.saw(film.state.bytesPerSecond, now);
      if (!_leaveServer(film, now)) _suitQuality(film);
    }
    final isStill =
        film.state.isStill &&
        !film.quality.mayGoUp &&
        !_sound.isTrying &&
        _aheadLater == null;
    _keepTicking(isStill: showsAll && next == last && isStill);
    // Not with the first picture yet: its first buffer still fills.
    if (last.state == PlaybackState.ready &&
        next.state == PlaybackState.ready) {
      _suitCache(film);
    }
  }

  /// Whether the window has to be there before the app hears of [next]. With a
  /// picture it is by then: mpv brings it up by itself.
  bool _waitsForScreen(PlayerSnapshot next) {
    if (_screen?.isUp ?? true) return false;
    return switch (next.state) {
      PlaybackState.idle ||
      PlaybackState.opening ||
      PlaybackState.failed => false,
      // While another mpv takes over it may be gone for a moment.
      PlaybackState.buffering =>
        _reports.current.state == PlaybackState.opening,
      PlaybackState.ready => true,
      // Once that is told, the window may go with its mpv: the film is over.
      PlaybackState.ended => _reports.current.state != PlaybackState.ended,
    };
  }

  /// Has the window come up for [film]. The next look at the film says what came
  /// of it: a tick at the latest.
  void _comeUp(_Film film, MpvScreen screen) {
    if (film.isComingUp) return;
    film.isComingUp = true;
    unawaited(
      _turnFor(film, (turn) async {
        await turn(screen.comeUp());
        film.isComingUp = false;
        if (screen.window.isVisible) return;
        _fail(film, _unknown("The player's window did not open."));
      }).whenComplete(() {
        film.isComingUp = false;
        // Something else came first.
        screen.window.callOff();
      }),
    );
  }

  /// Whether the change is one that the port wants to be shown at once.
  static bool _isUrgent(PlayerSnapshot last, PlayerSnapshot next) =>
      next.state != last.state ||
      next.paused != last.paused ||
      next.volume != last.volume ||
      next.clock.playing != last.clock.playing ||
      next.clock.rate != last.clock.rate;

  void _show(PlayerSnapshot next) {
    if (next != _reports.current) _reports.show(next);
  }

  /// The events that belong to the snapshot, once that has been shown.
  void _tellMore(_Film film) {
    final PlayerSnapshot(videoWidth: width, videoHeight: height) =
        _reports.current;
    if (width != null && height != null && film.size != (width, height)) {
      film.size = (width, height);
      _reports.send(VideoSizeChanged(width, height));
    }
    _tellTracks(film);
    // While it is opened again nothing is known of them.
    final decoders = film.state.decoders;
    if (decoders.isEmpty) return;
    for (final decoder in decoders) {
      if (!film.decoders.contains(decoder)) _reports.send(decoder);
    }
    film.decoders = decoders;
  }

  void _tellTracks(_Film film) {
    final tracks = film.tracks.look();
    if (tracks == null) return;
    _onSubtitle(film.tracks.subtitleCodec);
    const isSame = ListEquality<TrackInfo>();
    if (isSame.equals(tracks, _reports.tracks)) return;
    _reports.send(TracksChanged(tracks));
  }

  /// While an outage is on, or before the film leaves its server: whether this
  /// computer is online. If it isn't, nobody can blame the server.
  void _askNetwork(_Film film, int now) {
    final judge = film.judge;
    if (!judge.isOut && !judge.isOffline && !judge.needsOtherServer) return;
    if (now < film.asksNetworkAt) return;
    film.asksNetworkAt = now + _networkTime.inMicroseconds;
    unawaited(
      _host.hasNetwork().then((has) {
        judge.isOffline = !has;
        if (has) film.onlineAt = now;
      }),
    );
  }

  /// Has mpv ask a server again when it is time for it, and on new connections
  /// where the old ones may be dead.
  void _askServer(_Film film, int now, {required bool isPaused}) {
    // A torrent comes from this computer.
    final isRemote = film.source is RemoteSource;
    // This first: a server that is to be asked now is asked once, and not on an
    // old connection.
    if (isRemote && film.doubt.look(isPaused: isPaused, now: _host.time())) {
      _order(film, AskOrder.anew);
    }
    if (film.judge.askOrder case final order?) _order(film, order);
    if (!isRemote || now < film.asksAddressesAt) return;
    film.asksAddressesAt = now + _networkTime.inMicroseconds;
    unawaited(
      _host.addresses().then((addresses) {
        if (addresses != null && film.doubt.see(addresses)) {
          _order(film, AskOrder.anew);
        }
      }),
    );
  }

  void _order(_Film film, AskOrder order) => unawaited(
    _turnFor(
      film,
      (turn) => turn(film.mpv!.command(['curl-ask', order.name])),
      isWanted: () => film.state.isLoaded,
    ),
  );

  /// Gives up on [film], and has mpv let go of whatever it is at. Its last picture
  /// stays: whoever opens it again can go on from there.
  void _fail(_Film film, Failed failure) {
    film.failure = failure;
    film.tracks.close();
    if (film.isComingUp) _cut();
    _reports
      ..show(
        film.state.next(
          _reports.current,
          skyMonotonicMicros(),
          FilmHasFailed(failure),
        ),
      )
      ..send(failure);
    _keepTicking();
    unawaited(
      _queue.run((turn) async {
        final mpv = _session.running;
        if (mpv == null) return;
        final isSeen = film.showsPicture && (_screen?.isUp ?? true);
        if (isSeen && await turn(mpv.leavePicture())) return;
        await turn(mpv.unload());
      }, counts: () => identical(film, _film)),
    );
  }

  static Failed _unknown(String message) =>
      Failed(kind: FailureKind.unknown, message: withoutAddresses(message));

  /// Looks after the film a few times a second for as long as it can go on. One
  /// in which nothing moves needs that no more.
  void _keepTicking({bool isStill = false}) {
    final film = _film;
    final canGoOn =
        film != null &&
        film.failure == null &&
        _reports.current.state != PlaybackState.ended;
    if (canGoOn && !isStill) {
      _ticker ??= Timer.periodic(_tickTime, (_) => _tick());
    } else {
      _ticker?.cancel();
      _ticker = null;
    }
    if (_ticker != null && film!.quality.wantsCloserLooks) {
      _measurer ??= Timer.periodic(_measureTime, (_) => unawaited(_measure()));
    } else {
      _measurer?.cancel();
      _measurer = null;
    }
  }

  /// What is loaded is all but over, and no more comes from the film's server. If
  /// another one has it, too, the film goes on from there.
  bool _leaveServer(_Film film, int now) {
    if (!film.judge.needsOtherServer || film.isScrubbing) return false;
    // The next one gets some time to answer.
    if (film.leftServerAt case final at? when now - at < _timeForServer) {
      return false;
    }
    final onlineAt = film.onlineAt;
    if (onlineAt == null || now - onlineAt > _networkTime.inMicroseconds) {
      return false;
    }
    final sound = film.tracks.lostSound;
    final canLeave = sound == null
        ? film.quality.serverLost()
        : film.tracks.isElsewhere(sound);
    if (!canLeave) return false;
    film.leftServerAt = now;
    unawaited(
      _turnFor(film, (turn) async {
        await (sound == null
            ? _changeQuality(turn, film)
            : film.tracks.takeSoundElsewhere(turn, sound));
        film.judge.serverLeft(number: film.state.count);
      }),
    );
    return true;
  }

  static const _timeForServer = 8 * Duration.microsecondsPerSecond;

  /// Another quality plays when the line asks for it.
  void _suitQuality(_Film film) {
    final now = _reports.current;
    final playing = film.tracks.picture;
    // A live stream comes no faster than it is made, however fast the line is.
    final awaited = film.state.knowsTime && !film.state.mayBeLive
        ? film.state.timeOf(now.clock.now + film.cache!.startBuffer)
        : null;
    final isWanted = film.quality.look(
      now,
      playing: playing,
      isInOneList: film.tracks.isInOneList,
      isOpenEnded: film.state.isOpenEnded,
      isAtEdge: film.state.isAtEdge(now.clock.now, skyMonotonicMicros()),
      awaited: awaited,
      goesUnseen: film.mpv?.goesOver ?? false,
      budget: film.cache?.budget,
    );
    if (!isWanted) return;
    final start = now.clock.now;
    if (film.quality.isBeforePicture && start > Duration.zero) {
      // By itself mpv would load the film anew from a while before this, and that
      // can be a whole segment.
      unawaited(_seekTo(film, start, isExact: true));
      return;
    }
    unawaited(_turnFor(film, (turn) => _changeQuality(turn, film)));
  }

  /// Once it plays, less has to be there after a stall than at the start. And only
  /// now it may show that the stream is a live one or DASH, which mpv has to read
  /// differently. When memory gets short it has to hold less.
  void _suitCache(_Film film) {
    final isDash = film.state.isDash;
    final isLive = film.state.isOpenEnded;
    final before = film.cache!;
    final mayGrow = film.state.mayGrow;
    final budget = _memory.of(film.budget);
    final isAnother =
        before.budget != budget ||
        before.isDash != isDash ||
        before.isLive != isLive ||
        before.mayGrow != mayGrow;
    final stalls = film.stalls.countAt(skyMonotonicMicros());
    final isAsItWas = film.wait == before.stallWait(stalls) || film.isReadAgain;
    if (film.isSuiting || !isAnother && isAsItWas) return;
    film.isSuiting = true;
    final cache = MpvCachePlan(
      budget,
      isDash: isDash,
      isLive: isLive,
      mayGrow: mayGrow,
    );
    final news = {
      for (final MapEntry(key: name, :value) in cache.readAhead.entries)
        if (before.readAhead[name] != value &&
            !film.picks.containsKey('$_ofFile$name'))
          '$_ofFile$name': value,
    };
    unawaited(
      _turnFor(film, (turn) async {
        film.cache = cache;
        await _setAll(turn, film, news);
        final plays = _reports.current.state == PlaybackState.ready;
        if (!plays || film.isReadAgain) return;
        await _setWait(turn, film, cache.stallWait(stalls));
      }).whenComplete(() => film.isSuiting = false),
    );
  }

  static const _tickTime = Duration(milliseconds: 250);
  static const _measureTime = Duration(milliseconds: 50);
  static const _networkTime = Duration(seconds: 2);

  /// mpv's name for an option that goes with the file.
  static const _ofFile = 'file-local-options/';
  static const _readAhead = '${_ofFile}cache-secs';
}

/// What one `open` asked for, and how far it has come.
final class _Film {
  _Film({
    required this.source,
    required this.budget,
    required this.preferences,
    required this.keepsPicture,
    required this.state,
    required this.quality,
  }) : judge = FilmJudge(source);

  final PlaybackSource source;
  final BufferBudget budget;
  final TrackPreferences preferences;

  /// Whether the last picture of a film that failed before it may stay until it
  /// has one.
  final bool keepsPicture;

  /// Whether that one stood there when this film was opened.
  bool hasOldPicture = false;

  /// Whether mpv shows a picture, its own or that one.
  bool get showsPicture => state.isOpen && (state.hasPicture || hasOldPicture);
  final MpvState state;
  final FilmQuality quality;
  final FilmJudge judge;
  late final FilmTracks tracks;

  /// What it has turned out to be.
  OpenAs openAs = OpenAs.said;

  /// How often the line was too slow for it.
  final RecentStalls stalls = RecentStalls();

  /// How fast it comes in.
  final RecentRate comesIn = RecentRate();

  /// Whether the app was told that there is no more of its sound.
  bool isSoundMissing = false;

  /// When it last went on from another server, because its own one was lost.
  int? leftServerAt;

  /// The next time to ask whether the computer is online, and when it last was.
  int asksNetworkAt = 0;
  int? onlineAt;

  /// Whether its connections are still good, and when to look at that again.
  final ConnectionDoubt doubt = ConnectionDoubt();
  int asksAddressesAt = 0;

  /// The mpv it is in.
  RunningMpv? mpv;

  /// Its name in mpv's log, if it was opened ahead.
  String? ahead;

  /// Whether mpv has yet to begin with its file.
  bool isLoading = true;

  /// Whether the window is on its way for it.
  bool isComingUp = false;

  /// Whether that has cost an mpv already. The next one costs the film.
  bool hasLostMpv = false;

  /// Why it was given up.
  Failed? failure;

  /// How mpv reads ahead in it, and how much has to be there before it plays on.
  MpvCachePlan? cache;
  String? wait;
  bool isSuiting = false;

  /// Whether mpv plays it and was told how much has to be there after a stall. If
  /// not, it still fills the first buffer, or that of a seek or another track.
  bool get expectsStall => wait != null && wait != cache?.startWait;

  /// When mpv was last told to read it again for another track.
  int? readsAgainSince;

  /// Whether that may be yet to show: the picture stands a moment later.
  bool get isReadAgain => switch (readsAgainSince) {
    final since? => skyMonotonicMicros() - since < _readTime.inMicroseconds,
    null => false,
  };

  static const _readTime = Duration(seconds: 2);

  /// What was picked for it since, by mpv's property.
  final Map<String, Object> picks = {};

  _SeekOrder? seek;

  /// Where it is to go, though mpv doesn't hold that place.
  Duration? farTarget;

  /// Whether that is where it was to begin. mpv has begun at zero, and that says
  /// nothing until the server has answered.
  bool get isAskedForStart =>
      farTarget != null && farTarget == state.missedStart;

  /// What its server has said when it was asked for a part, and the wait for that.
  Future<bool?>? partsAsked;
  Completer<bool?>? partAnswer;

  /// The server's answer is there.
  void answersPart(bool sendsIt) {
    final answer = partAnswer;
    if (answer != null && !answer.isCompleted) answer.complete(sendsIt);
  }

  /// Whether mpv holds nothing of a track that was picked since. It has to read
  /// the film again with the next seek.
  bool lacksTrack = false;
  bool isScrubbing = false;
  Duration? scrubbedTo;

  /// What the app was told last.
  (int, int)? size;
  List<DecoderSelected> decoders = const [];
}

/// A seek on its way to mpv.
final class _SeekOrder {
  _SeekOrder(this.target, {required this.isExact});

  final Duration target;
  final bool isExact;
  bool isSent = false;
}
