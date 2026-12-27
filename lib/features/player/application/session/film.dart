part of '../player_session.dart';

/// An engine that shows the film in a window of its own, beside the app's: on
/// Windows and Linux. With any other engine nothing here does anything.
///
/// The film's window comes up by itself with the first picture. Here is when it
/// gives way to the app's: when nothing plays any more, while something stands
/// over the player, and as the viewer leaves. Who minds the app's window
/// ([FilmWindow.keeper]) does the rest.
extension PlayerSessionFilm on PlayerSession {
  /// The player is open: tells of its engine's window, if it has one.
  void _openFilmWindow() {
    final window = engine.window;
    final openFilm = window == null ? null : _read(filmWindowProvider);
    if (window == null || openFilm == null) return;
    final film = _film = FilmWindow(engine);
    _filmEvents = window.events.listen(_onFilmWindow);
    _openFilm = openFilm;
    openFilm.value = film;
  }

  /// The film's window, while the viewer has it in front of them.
  EngineWindow? get _filmInFront => switch (_film) {
    final film? when film.isInFront => film.window,
    _ => null,
  };

  /// Whether the app's window is hidden behind the film's, and the screen with
  /// it. Null where that never happens: with an engine that has no window, and
  /// where nobody minds it.
  ValueListenable<bool>? get isAppAway => _film?.keeper?.isAppAway;

  void _onFilmWindow(EngineWindowEvent event) {
    if (_disposed) return;
    switch (event) {
      case WindowCloseRequested():
        closeApp();
      case WindowFullscreenChanged() || WindowLost():
        // What was open has failed with a lost one, which recovery hears of
        // itself.
        _changed();
      case WindowMaximizedChanged():
        break;
    }
  }

  /// Whether the film's window stays above the others, or null where nothing can
  /// hold it there.
  ValueListenable<bool>? get staysOnTop => _film?.keeper?.staysOnTop;

  void toggleStayOnTop() {
    if (_film?.keeper case final keeper?) {
      unawaited(_try(keeper.toggleStayOnTop));
    }
  }

  /// The viewer closes the film's window, which to them is the app's: the app ends
  /// as by that one's own button. Where nobody minds the app's window it is there
  /// beside the film's, and only the player goes.
  void closeApp() {
    if (_disposed || _closesApp) return;
    final keeper = _film?.keeper;
    if (keeper == null) {
      // As Back does, but not only once the page is on its way out: that waits
      // for whatever stands over it.
      handBack();
      return _host.leaveQuietly();
    }
    _closesApp = true;
    // Before the film's window goes, for the app's not to come in its place. What
    // plays stops with it, but not before the place is written.
    final closes = keeper.closeApp();
    handBack();
    unawaited(
      closes.then((closes) {
        if (closes || _disposed) return;
        _closesApp = false;
        _host.leaveQuietly();
      }),
    );
  }

  /// What the film's window is called: the film, and which part of it.
  String? get _filmTitle => switch (_metadata) {
    final metadata? => [metadata.title, ?metadata.subtitle].join(' - '),
    null => null,
  };

  /// The title is another one now: the next episode's, or in another language.
  void _tellFilmTitle() {
    final film = _filmInFront;
    if (film == null) return;
    unawaited(_try(() => film.place(title: _filmTitle)));
  }

  /// Something of the app's stands over the player and waits for the viewer, or
  /// has gone again: a site's check, an extension's dialog or its own screen.
  /// The player's own panel is none of them.
  void onCovered({required bool covered}) {
    if (covered == _covered) return;
    _covered = covered;
    _expectFilm();
    _syncPlayingState(playback.value);
    (_linkAsk ?? _spareLink)?.rest(covered);
    unawaited(_mindHold());
  }

  /// The viewer has to do something in the app's window that the player itself
  /// shows there, such as to let a site see them before it gives the next
  /// episode's links. The film's window comes up again with the next picture.
  void bringAppBack() {
    if (!_disposed) _takeFilmAway();
  }

  /// Lets the viewer answer [ask], a dialog of the system's such as the one to
  /// choose a file, in front of the app's window. The film waits for it, and is
  /// open again when this ends.
  ///
  /// With an engine that has no window of its own it is [ask] and nothing else.
  Future<T> withPerson<T>(Future<T> Function() ask) async {
    final film = _film;
    if (film == null) return ask();
    _asking++;
    unawaited(_mindHold());
    try {
      // The dialog comes in front of the app's window, so that is first.
      await film.settle();
      return await ask();
    } finally {
      _asking--;
      await _mindHold();
    }
  }

  /// Whether the film waits while something stands over the player.
  bool get isHeld => _hold != null;

  /// The film waits while something stands over the player, and goes on after
  /// it from its place.
  Future<void> _mindHold() async {
    final isNeeded = _covered || _asking > 0;
    if (_disposed || _film == null || isNeeded == (_hold != null)) return;
    if (isNeeded) return _holdFilm();

    final hold = _hold!;
    _hold = null;
    hold.complete();
    // The film was over, and its card went with its window. The app's own shows
    // nothing of a film.
    if (_ended != null && !_handedBack) return _host.leaveQuietly();
    // The viewer may just have let a new link through its site's check, and an
    // open now would drop the ask for it. If none comes and nobody else opens
    // anything, what was stopped goes on after all.
    final ask = _linkAsk ??= _takeSpare();
    if (ask == null) return _openHeld();
    if (ask.answer == null) _setStatus(const ReconnectingNotice());
    final otherwise = ask.withoutHelp;
    ask.withoutHelp = () {
      otherwise();
      unawaited(_openHeld());
    };
    _settleLinkAsk();
  }

  /// Opens what was stopped for the viewer again, unless something else has
  /// been opened or given up on since.
  Future<void> _openHeld() async {
    if (_heldAttempt != _generation || !_parked) return;
    await _openAttempt(
      _attemptIndex,
      startAt: _reopenTarget(),
      reason: 'person',
      autoPlay: _playsAfterFailure,
    );
  }

  void _holdFilm() {
    _hold = Completer<void>();
    // What the engine has is let go and opened again afterwards. An open that
    // is only on its way there waits by itself ([_filmMayOpen]), and so does
    // whatever comes after a source that has failed or a link that ran out.
    final plays =
        _handedToEngine &&
        !_sawEnded &&
        !_sawError &&
        (_linkAsk?.stillOpening ?? true);
    if (plays) {
      _heldAttempt = _generation;
      _notePauseAtFailure();
      _park(stillPlays: true);
      // It hasn't failed: the start-up view has nothing to say of it.
      _failReason = null;
    }
    // What the engine says from here on is of a film that was stopped. Behind
    // the ended card it would read as the viewer going back into the film.
    _handedToEngine = false;
    _takeFilmAway();
    _changed();
  }

  /// Whether the film of this [attempt] may open now: its window knows where to
  /// come up, and nothing of the app's stands over the player, which that would
  /// cover. False when the attempt is over or the viewer has left: its window
  /// is the only one that a film of this engine could show in.
  Future<bool> _filmMayOpen(int attempt) async {
    bool counts() => !_disposed && !_handedBack && attempt == _generation;
    while (counts()) {
      final film = _film;
      final hold = _hold;
      if (film == null) return true; // Nobody minds its window.
      if (hold != null) {
        await hold.future;
      } else if (await film.begin(title: _filmTitle) && _hold == null) {
        return counts();
      }
    }
    return false;
  }

  /// The viewer is needed in the app's window, or nothing plays any more. What
  /// is open stops as the film's goes. Nobody waits for that.
  void _takeFilmAway() {
    if (_film case final film?) unawaited(_try(film.leave));
  }

  /// The viewer leaves. [_filmLeft] ends when the film's window has gone, and
  /// this when the app's is there again. Null with an engine that has no window.
  Future<void>? _leaveFilmWindow() {
    final film = _film;
    if (film == null) return null;
    _film = null;
    unawaited(_filmEvents?.cancel());
    if (identical(_openFilm?.value, film)) _openFilm?.value = null;
    _filmLeft = _try(film.leave).timeout(_kFilmLeaves, onTimeout: () {});
    return film.settle();
  }

  /// By the port no call to a window fails. If one does all the same, the player
  /// goes on.
  Future<void> _try(Future<void> Function() call) async {
    try {
      await call();
    } on Object catch (error) {
      talker.warning(
        'Player: its window did not follow (${error.runtimeType})',
      );
    }
  }
}

/// How long the engine is kept for its window to go in good order: after the
/// app's is back, or Windows would bring another program's to the front. With
/// the engine the window goes in any case.
const Duration _kFilmLeaves = Duration(seconds: 8);
