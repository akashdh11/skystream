part of '../player_session.dart';

/// The device around the player: its window, its orientation, its life.
extension PlayerSessionSurroundings on PlayerSession {
  /// Wires the PiP window's transport buttons to the playback.
  ///
  /// The buttons Android draws under the shrunken video are broadcasts into
  /// `MainActivity`, forwarded over the channel; without a listener here they
  /// do nothing.
  ///
  /// Both callbacks arrive from the platform, whenever it likes, hence the
  /// guard.
  void _attachPip() {
    system.attachPip(
      onAction: (action) => switch (action) {
        PipAction.play => play(),
        PipAction.pause => pause(),
        PipAction.seekForward => seekRelative(system.pipSeekStep),
        PipAction.seekBackward => seekRelative(-system.pipSeekStep),
      },
      onModeChanged: _onPip,
    );
  }

  /// The picture went into its small window, or came back from it. [beside]: that
  /// window is the engine's, and the app's page stays where it is.
  void _onPip(bool inPip, {bool beside = false}) {
    if (_disposed || inPip == _inPip) return;
    // The viewer can pause it in there, so nothing is known of a later one.
    if (inPip) _playedAsLeft = false;
    _inPip = inPip;
    _pipBeside = inPip && beside;
    _changed();
    // It can open or close while the app is away.
    if (!_foreground) _syncAttended();
  }

  Future<void> enterPip() async {
    if (engine.capabilities.pip) {
      // Nothing gives way to a window beside the app, so nothing is said before
      // it is there.
      if (await engine.enterPictureInPicture()) _onPip(true, beside: true);
      return;
    }
    // Set here as well as from onModeChanged, so the watchdog stands down and
    // the chrome comes off in the same frame the request is made rather than a
    // platform round trip later. A PiP surface the user has walked away from
    // should not be reopening sources on its own.
    _inPip = true;
    _changed();
    final entered = await system.enterPip(
      playback.value.isPlaying,
      // Shapes the window to the film. Read at the moment of the request
      // rather than remembered, because a failover or a next-episode
      // start can have changed it since the last size event.
      videoSize: playback.value.videoSize,
    );
    // Android answers false - not an error - when the user has PiP disabled
    // for the app, and then never sends onPictureInPictureModeChanged. Without
    // this the optimism above is permanent and the chrome never comes back.
    if (entered || _disposed || !_inPip) return;
    _inPip = false;
    _changed();
  }

  /// The rotate button: turns the handset the other way until the player is
  /// left, whatever plays in it by then.
  void flipOrientation() {
    if (_handedBack) return;
    // Sound alone never has a shape that would end this.
    _awaitsShape = false;
    system.flipOrientation(form);
    _changed();
  }

  /// The screen knows more of the device it is on.
  void onDevice(PlayerCapabilities capabilities) {
    _capabilities = capabilities;
    _expectFilm();
    _changed();
  }

  /// Turns a handset sideways as the player opens, so that the film begins that
  /// way. What stands over the player meanwhile (a site's check, an extension's
  /// own screen) is held as the viewer likes, and the first picture's shape has
  /// the say from then on ([_syncOrientation]).
  void _expectFilm() {
    if (_handedBack || !_awaitsShape) return;
    _covered
        ? system.restoreOrientation(forNow: true)
        : system.expectFilm(form);
  }

  /// Full screen, or out of it: the window that the film is in.
  void toggleFullscreen() {
    final film = _filmInFront;
    unawaited(
      film == null
          ? system.toggleFullscreen()
          : film.setFullscreen(!film.isFullscreen),
    );
  }

  /// The window went in or out of full screen, as the screen hears it: after a
  /// press of the button, but as well after F11, the green button and the
  /// Window menu.
  void onFullscreen({required bool full}) {
    _isFullscreen = full;
    _changed();
  }

  /// The app comes or goes, as the screen hears it: first of all, before the
  /// engine does.
  ///
  /// Pausing and resuming playback is deliberately not here: the engine does
  /// that by itself (`PlayerEngine.setBackgroundPlayback`). What is left is the
  /// last chance to write progress, and the watchdog's clock.
  void onAppLifecycle(AppLifecycleState state) {
    if (_disposed) return;
    qoe.lifecycle(state);
    // Only a foreground player is worth watching for stalls; off screen the
    // position freezes for reasons that are nobody's fault. `inactive` is
    // deliberately still foreground - on desktop it only means the window lost
    // focus, and on Android it is what entering PiP looks like. Playback
    // carries on through both.
    _foreground =
        state != AppLifecycleState.paused &&
        state != AppLifecycleState.hidden &&
        state != AppLifecycleState.detached;
    if (!_foreground) _dropHeldPicture();
    _isLeaving = state == AppLifecycleState.inactive && !_away;
    // `inactive` comes before the engine's own pause, which can come before
    // `hidden`.
    if (state == AppLifecycleState.inactive && !_away) {
      _playedAsLeft =
          !_inPip &&
          !playback.value.paused &&
          (defaultTargetPlatform == TargetPlatform.android ||
              defaultTargetPlatform == TargetPlatform.iOS);
    }
    if (state == AppLifecycleState.hidden ||
        state == AppLifecycleState.paused) {
      if (!_away) {
        _away = true;
        // The notification shade and Control Centre are `inactive` too, for
        // as long as they lie over the film, and have a pause button. The
        // engine's own pause comes together with `hidden`: one that is older
        // is the viewer's.
        final pausedAt = _pausedAt;
        if (pausedAt != null &&
            clock.now().difference(pausedAt) >= _kEnginesOwnPause) {
          _playedAsLeft = false;
        }
      }
    }
    _syncAttended();
    if (state == AppLifecycleState.resumed) {
      // Up to Android 10 a window of the system that takes the focus, such as
      // the one of the power button, brings the bars back to stay.
      if (!_handedBack) system.hideSystemUi();
      // However long the app was away is not time this source spent stalled,
      // and the engine needs a moment to get its position moving again. The
      // stall's line goes with its count, or nothing would ever take it away.
      if (_lastStallAction != StallAction.none &&
          _policy.phase == RecoveryPhase.watching) {
        _setStatus(null);
      }
      _resetStallClock();
      // A backstop behind `pipModeChanged`: returning to the foreground is
      // what ending PiP looks like, and the chrome must come back with it
      // whether or not the activity got round to telling us. A window beside
      // the app stays when the viewer has opened it, and says itself that it
      // has gone.
      if (_inPip && !_pipBeside) {
        _inPip = false;
        _changed();
      }
      _away = false;
      viewerIsThere();
      // It doesn't go on by itself after so long, and says so.
      if (_playedAsLeft && _longPaused) _host.showControls();
    }
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive) {
      // The process may not come back. This is the last guaranteed chance.
      history.flush();
    }
    _runNews.tell();
  }

  /// Tells recovery whether anybody watches or listens. It checks nothing for
  /// nobody, and checks at once when somebody is back (spec 2, *Background*).
  /// Picture-in-picture is on screen: `inactive`.
  void _syncAttended() {
    if (_disposed) return;
    _run(_policy.foreground(visible: _attended));
    // Links that came meanwhile have waited for the viewer.
    _settleLinkAsk();
    _mindSpareLink();
    // An engine that had put the film down is at it again.
    if (_foreground) viewerIsThere();
  }

  /// Gives the device back as the rest of the app wants it: the handset's
  /// rotation, the system bars, a desktop window's full screen. Before
  /// that it stores the last position, which the page underneath is about to
  /// show, and gives up a resolve in flight.
  ///
  /// From Back, before the pop, so all of it starts with the route's exit
  /// transition (300 to 500 ms) rather than after it; and from
  /// [PlayerSession.dispose], for a route that went any other way. Once only.
  void handBack() {
    if (_handedBack) return;
    _handedBack = true;
    // The page underneath is no film to take along.
    _syncPlayingState(playback.value);
    history.end();
    _abandonPendingResolve();
    _endLoadWatch();
    // Nobody is offered anything any more.
    _late = null;
    final appIsBack = _leaveFilmWindow();
    // Its window stays away, and nobody looks at the device any more.
    if (_closesApp) return;
    // A window left full screen after the video closes traps the user in a
    // chrome-less shell. Not gated on what the screen knows of it: that is
    // wrong whenever the OS window control was used instead - which is exactly
    // when this matters. While it is hidden behind the film's own window it
    // can't be told, so then once it is back.
    unawaited(
      appIsBack == null
          ? system.restoreFullscreen()
          : appIsBack.then((_) => system.restoreFullscreen()),
    );
    // Hands orientation back to the system: outside the player the app
    // follows the device, the user's rotation lock included.
    system.restoreOrientation();
    system.restoreSystemUi();
  }
}
